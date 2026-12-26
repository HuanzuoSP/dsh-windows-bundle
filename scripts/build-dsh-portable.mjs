#!/usr/bin/env node
/**
 * Own portable packaging flow for the vendored DSH Desktop tree.
 *
 * Replaces upstream package-target.ts for the "unpacked Windows x64 directory"
 * use case: no NSIS installer or custom installer UI.
 *
 * Native artifacts:
 *   - shared-texture addons: compiled from source with the MSYS2 UCRT64/MINGW64
 *     g++ toolchain (see scripts/dsh-portable/win-delay-load.cc)
 *   - cua-windows helper: dotnet publish (net48)
 *   - cua-animator: built by upstream prepare:dsh via dotnet publish
 *   - app-cast helper: MSVC x64 source build or an installed prebuilt helper
 *
 * Run through the xmake launcher:
 *   bash scripts/xmake-dsh.sh dsh-portable
 */

import './optional-test-policy.mjs'
import { spawnSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { basename, dirname, join, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const SCRIPT = fileURLToPath(import.meta.url)
const SCRIPTS = dirname(SCRIPT)
const PROJECT_ROOT = resolve(SCRIPTS, '..')
const BUILD_ROOT = join(PROJECT_ROOT, 'build')
const DSH_OUTPUT_ROOT = join(BUILD_ROOT, 'dsh')
const argv = process.argv.slice(2)
const CHECK_ONLY = argv.includes('--check')
const SKIP_BUILD = argv.includes('--skip-build')

function log(message) { console.log(`[dsh-portable] ${message}`) }
function fail(message) { console.error(`[dsh-portable] ERROR: ${message}`); process.exit(1) }

/** Convert an MSYS path such as /c/work/x to C:/work/x for Node on Windows. */
function toWindowsPath(value) {
  if (process.platform !== 'win32') return value
  const match = /^\/([a-zA-Z])\/(.*)$/u.exec(value)
  if (match !== null) return `${match[1].toUpperCase()}:/${match[2]}`
  return value
}

const treeOverride = process.env.DSH_SOURCE_ROOT
const TREE = treeOverride !== undefined && treeOverride !== ''
  ? resolve(toWindowsPath(treeOverride))
  : resolve(PROJECT_ROOT, 'vendor', 'deepseek-harness')
const APP = join(TREE, 'apps', 'desktop')
if (!existsSync(join(TREE, 'package.json'))) fail(`DSH tree not found: ${TREE}`)

const PNPM_CLI = process.env.PNPM_CLI
if (PNPM_CLI === undefined || PNPM_CLI === '' || !existsSync(PNPM_CLI)) {
  fail('PNPM_CLI is not set or does not exist; run through scripts/xmake-dsh.sh')
}
const NODE = process.execPath

const toUrl = (file) => pathToFileURL(file).href

// Use local unsigned defaults unless a packaging file or preset was selected.
let releaseEnv
try {
  const pkgEnv = await import(toUrl(join(APP, 'scripts', 'desktop-package-environment.mjs')))
  releaseEnv = {
    ...(process.env.DSH_PACKAGING_PRESET !== undefined || existsSync(join(APP, '.env.windows'))
      ? pkgEnv.loadDesktopPackageEnvironment('win32', process.env, APP, { unsigned: true })
      : pkgEnv.localUnsignedPackageEnvironment(process.env)),
    DSH_DESKTOP_TARGET_PLATFORM: 'win32',
    DSH_DESKTOP_TARGET_ARCH: 'x64',
    DSH_DESKTOP_UNSIGNED: '1',
    DSH_DESKTOP_MACOS_SKIP_NOTARIZATION: '0',
    CSC_IDENTITY_AUTO_DISCOVERY: 'false',
    ELECTRON_BUILDER_7Z_FILTER: 'BCJ',
  }
  pkgEnv.validateDesktopPackageEnvironment(releaseEnv, { platform: 'win32', arch: 'x64' }, { unsigned: true })
} catch (error) {
  fail(`packaging environment is invalid: ${error instanceof Error ? error.message : String(error)}`)
}

// Spreading process.env loses Windows' case-insensitive Path lookup.
const childEnv = { ...releaseEnv }
const pathKey = Object.keys(childEnv).find(key => key.toUpperCase() === 'PATH')
if (pathKey && pathKey !== 'PATH') {
  childEnv.PATH = childEnv[pathKey]
  delete childEnv[pathKey]
}
const nodeDir = dirname(NODE)
// Upstream pack/prepare scripts call `tar` with absolute Windows archive paths;
// Windows' bsdtar (System32) accepts them while MSYS GNU tar reads `D:` as a
// remote host. Put System32's tar ahead of the MSYS bin directories.
const systemRoot = process.env.SystemRoot ?? 'C:\\Windows'
childEnv.PATH = `${nodeDir};${join(systemRoot, 'System32')};${childEnv.PATH ?? ''}`

const pathsModule = await import(toUrl(join(APP, 'scripts', 'desktop-build-paths.mjs')))
const buildPaths = pathsModule.desktopTargetBuildPaths('win-x64', releaseEnv)
const winUnpacked = join(DSH_OUTPUT_ROOT, 'win-unpacked')

// --- external tools -----------------------------------------------------------
function probeVersion(command, args = ['--version']) {
  const result = spawnSync(command, args, { env: childEnv, encoding: 'utf8', windowsHide: true })
  if (result.error || result.status !== 0) return undefined
  return (result.stdout ?? '').split(/\r?\n/u)[0].trim()
}

function findMingwPrefix() {
  const candidates = [process.env.DSH_MINGW_PREFIX, process.env.MSYSTEM_PREFIX, process.env.MINGW_PREFIX]
    .filter(Boolean).map(toWindowsPath)
  for (const entry of (childEnv.PATH ?? '').split(';').filter(Boolean)) {
    const bin = toWindowsPath(entry.trim().replace(/^"|"$/gu, ''))
    if (basename(bin).toLowerCase() === 'bin') candidates.push(dirname(bin))
  }
  // A system Node/pnpm installation need not share the compiler prefix.
  candidates.push(resolve(dirname(PNPM_CLI), '..', '..', '..', '..'))
  const seen = new Set()
  for (const candidate of candidates) {
    const key = candidate.toLowerCase()
    if (seen.has(key)) continue
    seen.add(key)
    if (existsSync(join(candidate, 'bin', 'g++.exe')) && existsSync(join(candidate, 'bin', 'dlltool.exe'))) return candidate
  }
  return undefined
}

const mingwPrefix = findMingwPrefix()
const gxx = mingwPrefix === undefined ? undefined : join(mingwPrefix, 'bin', 'g++.exe')
const dlltool = mingwPrefix === undefined ? undefined : join(mingwPrefix, 'bin', 'dlltool.exe')
// g++/cc1plus need the MSYS2 bin directory on PATH to load their runtime DLLs.
// Keep the pinned Node directory first: MSYS2 ships its own MinGW-built node.exe
// (which reports the gnu ABI and selects rolldown's missing win32-x64-gnu binding).
if (mingwPrefix !== undefined) childEnv.PATH = `${nodeDir};${join(mingwPrefix, 'bin')};${childEnv.PATH}`
const dotnetVersion = probeVersion('dotnet', ['--version'])
const gxxVersion = gxx === undefined ? undefined : probeVersion(gxx)
const dlltoolVersion = dlltool === undefined ? undefined : probeVersion(dlltool)
const toolchainProblem = !gxxVersion || !dlltoolVersion
  ? 'Need working g++.exe and dlltool.exe for shared-texture addons. Run bash scripts/xmake-dsh.sh dsh-toolchain --install in UCRT64, or set DSH_MINGW_PREFIX to the directory containing bin. Selected prefix: ' + (mingwPrefix ?? '<not found>')
  : undefined

// Keep vcvars64 local to app-cast so MSVC never replaces the UCRT64 tools.
const castRoot = join(TREE, 'packages', 'computer-use', 'app-cast')
const castTarget = join(castRoot, 'native', 'bin', 'win32-x64')
const castOnly = argv.includes('--app-cast-only')
const castMode = castOnly ? 'msvc' : process.env.DSH_APP_CAST_MODE || (process.env.DSH_PREBUILT_ROOT ? 'prebuilt' : 'auto')
if (!['msvc', 'prebuilt', 'auto'].includes(castMode)) fail('DSH_APP_CAST_MODE must be msvc, prebuilt or auto')
function runCastCompiler(check) {
  return spawnSync(join(systemRoot, 'System32', 'cmd.exe'), [
    '/d', '/s', '/c', 'call "%DSH_CAST_CMD%"' + (check ? ' --check' : ''),
  ], {
    cwd: castRoot, windowsVerbatimArguments: true, windowsHide: true,
    stdio: check ? 'pipe' : 'inherit', encoding: 'utf8',
    env: { ...childEnv, DSH_CAST_NODE: NODE, DSH_CAST_CMD: join(SCRIPTS, 'dsh-portable', 'app-cast-msvc.cmd') },
  })
}
const castProbe = castMode === 'prebuilt' ? undefined : runCastCompiler(true)
const compileCast = castProbe?.status === 0
if (!compileCast && castMode === 'msvc') fail(castProbe.error?.message || castProbe.stderr.trim() || 'MSVC x64 unavailable')

const prebuiltRoot = process.env.DSH_PREBUILT_ROOT
  ?? (process.env.USERPROFILE !== undefined
    ? join(process.env.USERPROFILE, 'AppData', 'Local', 'Programs', 'DeepSeek Harness', 'resources', 'app.asar.unpacked')
    : undefined)
const appCastVersion = (() => {
  try {
    const kit = JSON.parse(readFileSync(join(TREE, 'packages', 'computer-use', 'app-cast', 'node_modules', '@deepseek-ai', 'libreoffice-kit', 'package.json'), 'utf8'))
    return kit.version
  } catch {
    return undefined
  }
})()
const dshVersion = JSON.parse(readFileSync(join(TREE, 'package.json'), 'utf8')).version

function sha256(file) {
  return createHash('sha256').update(readFileSync(file)).digest('hex')
}

const appCastSource = prebuiltRoot === undefined
  ? undefined
  : join(prebuiltRoot, 'dsh', 'node_modules', '@deepseek-ai', 'dsh-app-cast', 'native', 'bin', 'win32-x64')

function prerequisiteProblems() {
  const problems = []
  if (!castOnly && toolchainProblem) problems.push(toolchainProblem)
  if (!castOnly && dotnetVersion === undefined) problems.push('dotnet SDK not found on PATH')
  if (compileCast) {
    for (const file of ['native/build.mjs', 'native/windows/Main.cpp']) {
      if (!existsSync(join(castRoot, file))) problems.push('Missing app-cast source: ' + file)
    }
  } else if (prebuiltRoot === undefined || appCastSource === undefined) {
    problems.push('Install MSVC x64 with Windows SDK or set DSH_PREBUILT_ROOT for app-cast')
  } else if (!existsSync(join(appCastSource, 'dsh-app-cast-helper.exe'))) {
    problems.push(`install MSVC x64 with Windows SDK or provide the missing app-cast helper ${join(appCastSource, 'dsh-app-cast-helper.exe')}`)
  }
  if (appCastVersion === undefined) problems.push('cannot read the workspace LibreOffice Kit version for the app-cast build record')
  return problems
}

if (CHECK_ONLY) {
  log(`tree: ${TREE}`)
  log(`dsh version: ${dshVersion}`)
  log(`MSYS2 prefix: ${mingwPrefix ?? '<not found>'}`)
  log(`g++: ${gxxVersion ?? '<not found>'}`)
  log(`dlltool: ${dlltoolVersion ?? '<not found>'}`)
  log(`dotnet: ${dotnetVersion ?? '<not found>'}`)
  log(compileCast ? 'app-cast: MSVC x64 source build' : `app-cast prebuilt root: ${prebuiltRoot ?? '<unset>'}`)
  log(`output directory: ${DSH_OUTPUT_ROOT}`)
  const problems = prerequisiteProblems()
  if (problems.length > 0) {
    for (const problem of problems) console.error(`  - ${problem}`)
    fail('prerequisites are incomplete')
  }
  log('prerequisites are available')
  log('packaging environment is valid (unsigned win32-x64)')
  process.exit(0)
}

if (!castOnly && toolchainProblem) fail(toolchainProblem)

// --- step helpers -------------------------------------------------------------
function run(command, args, env = childEnv, cwd = TREE) {
  const result = spawnSync(command, args, { cwd, env, stdio: 'inherit', windowsHide: true })
  if (result.error) fail(`${command} failed to start: ${result.error.message}`)
  if (result.status !== 0) fail(`${command} ${args.join(' ')} exited with ${String(result.status)}`)
}
const pnpm = (args, cwd = TREE) => run(NODE, [PNPM_CLI, ...args], childEnv, cwd)

// --- shared-texture addons via MSYS2 g++ --------------------------------------
function buildSharedTextureAddons() {
  log(`building shared-texture addons with MSYS2 g++ (${gxxVersion ?? 'unknown'})`)
  const headers = join(APP, 'node_modules', 'node-api-headers')
  const nodeInclude = join(headers, 'include')
  const nodeDef = join(headers, 'def', 'node_api.def')
  if (!existsSync(join(nodeInclude, 'node_api.h')) || !existsSync(nodeDef)) {
    fail(`node-api-headers are missing under ${headers}`)
  }
  const shared = join(APP, 'native', 'shared-texture')
  const forwarding = join(TREE, 'packages', 'shared-texture', 'frame-forwarding', 'native')
  const output = join(APP, 'lib', 'native', 'win32-x64')
  mkdirSync(output, { recursive: true })

  const transportHeader = readFileSync(join(forwarding, 'transport.h'), 'utf8')
  const protocolVersion = Number(/DSH_FRAME_FORWARDING_PROTOCOL_VERSION (\d+)/u.exec(transportHeader)?.[1])
  if (!Number.isInteger(protocolVersion)) fail('frame-forwarding protocol version is missing from transport.h')

  const addons = [
    {
      name: 'shared-texture-hop', module: 'dsh_shared_texture_hop',
      sources: [join(shared, 'hop.cc'), join(shared, 'hop-win32.cc')],
      includes: [shared], libs: [], extraFlags: [],
    },
    {
      name: 'shared-texture-ingress', module: 'dsh_shared_texture_ingress',
      sources: [join(shared, 'ingress.cc'), join(shared, 'ingress-win32.cc')],
      includes: [shared], libs: ['-ldxgi', '-lbcrypt'], extraFlags: [],
    },
    {
      name: 'frame-forwarding', module: 'dsh_frame_forwarding',
      sources: ['receiver.cc', 'transport.cc', 'desktop-bridge.cc'].map(name => join(forwarding, name)),
      includes: [shared, forwarding], libs: ['-ld3d11', '-ldxgi', '-ladvapi32', '-lbcrypt'],
      // MSVC's STL pulls <stdexcept> in transitively; GCC does not.
      extraFlags: ['-include', 'stdexcept'],
      record: { protocolVersion, capabilities: ['transferable-tx', 'producer-local-handles'] },
    },
  ]

  const scratch = mkdtempSync(join(tmpdir(), 'dsh-shared-texture-mingw-'))
  try {
    run(dlltool, ['-d', nodeDef, '-D', 'node.exe', '-y', join(scratch, 'libnode_delay.a')], childEnv, scratch)
    run(gxx, ['-std=c++17', '-O2', '-c', join(SCRIPTS, 'dsh-portable', 'win-delay-load.cc'), '-o', join(scratch, 'win-delay-load.o')], childEnv, scratch)
    for (const addon of addons) {
      const objects = []
      addon.sources.forEach((source, index) => {
        const object = join(scratch, `${addon.name}-${String(index)}.o`)
        run(gxx, [
          '-std=c++17', '-O2', '-c', '-D_WIN32_WINNT=0x0602', '-DNAPI_VERSION=8',
          `-DNODE_GYP_MODULE_NAME=${addon.module}`,
          '-I', nodeInclude,
          ...addon.includes.flatMap(dir => ['-I', dir]),
          ...addon.extraFlags, source, '-o', object,
        ], childEnv, scratch)
        objects.push(object)
      })
      const target = join(output, `${addon.name}.node`)
      run(gxx, [
        '-shared', '-o', target, ...objects, join(scratch, 'win-delay-load.o'), join(scratch, 'libnode_delay.a'),
        '-ldelayimp', ...addon.libs, '-static-libgcc', '-static-libstdc++',
        '-Wl,-Bstatic', '-lwinpthread', '-Wl,-Bdynamic', '-Wl,--enable-auto-import',
      ], childEnv, scratch)
      writeFileSync(join(output, `${addon.name}.json`), `${JSON.stringify({
        platform: 'win32-x64', ...(addon.record ?? {}), sha256: sha256(target),
      }, null, 2)}\n`)
      log(`built ${addon.name}.node`)
    }
    cpSync(join(forwarding, 'LICENSE'), join(output, 'frame-forwarding.LICENSE'))
  } finally {
    rmSync(scratch, { recursive: true, force: true })
  }
}

// --- cua-windows helper via dotnet publish -------------------------------------
function buildCuaWindows() {
  log('building cua-windows helper with dotnet publish')
  pnpm(['run', 'build:native:x64'], join(TREE, 'packages', 'computer-use', 'cua-windows'))
  const helper = join(TREE, 'packages', 'computer-use', 'cua-windows', 'native', 'bin', 'win-x64', 'dsh-cua-windows.exe')
  if (!existsSync(helper)) fail(`cua-windows helper is missing after publish: ${helper}`)
}

// --- app-cast helper ---------------------------------------------------------
function stageAppCastHelper() {
  if (compileCast) {
    log('building app-cast from source with MSVC x64')
    const result = runCastCompiler(false)
    if (result.status !== 0) fail(result.error?.message ?? 'app-cast MSVC build failed')
    const helper = join(castTarget, 'dsh-app-cast-helper')
    const record = JSON.parse(readFileSync(helper + '.json', 'utf8'))
    if (record.platform !== 'win32-x64' || !appCastVersion || record.sdk !== appCastVersion ||
        record.sha256 !== sha256(helper + '.exe') || !existsSync(helper + '.LICENSE')) {
      fail('app-cast build record or license does not match the compiled helper')
    }
    log('verified app-cast executable, SDK version and license')
    return
  }
  if (prebuiltRoot === undefined || appCastSource === undefined || !existsSync(join(appCastSource, 'dsh-app-cast-helper.exe'))) {
    fail('app-cast helper is missing; install the official app or set DSH_PREBUILT_ROOT to its resources/app.asar.unpacked directory')
  }
  if (appCastVersion === undefined) fail('cannot read the workspace LibreOffice Kit version for the app-cast build record')
  log('staging app-cast helper from the installed official app')
  rmSync(castTarget, { recursive: true, force: true })
  mkdirSync(castTarget, { recursive: true })
  cpSync(join(appCastSource, 'dsh-app-cast-helper.exe'), join(castTarget, 'dsh-app-cast-helper.exe'))
  writeFileSync(join(castTarget, 'dsh-app-cast-helper.json'), `${JSON.stringify({
    platform: 'win32-x64',
    sha256: sha256(join(castTarget, 'dsh-app-cast-helper.exe')),
    sdk: appCastVersion,
  })}\n`)
  for (const extra of ['dsh-app-cast-helper.LICENSE']) {
    if (existsSync(join(appCastSource, extra))) cpSync(join(appCastSource, extra), join(castTarget, extra))
  }
}

if (castOnly) {
  stageAppCastHelper()
  process.exit(0)
}

// --- 1. JS build --------------------------------------------------------------
// Same artifact build upstream runs for unsigned packages: the `local` client
// build profile is recorded in .dsh-build/client-build-environment.json, which
// pack-local-packages.ts requires. No native compiler is involved here.
if (!SKIP_BUILD) {
  log('building JS artifacts (build --profile local)')
  pnpm(['run', 'build', '--profile', 'local'])
} else {
  log('skipping JS build (--skip-build)')
}

// --- 2. native artifacts -------------------------------------------------------
buildSharedTextureAddons()
buildCuaWindows()
stageAppCastHelper()

// --- 3. pack + prepare runtime/dsh (upstream JS-only steps) --------------------
log('packing workspace packages')
pnpm(['exec', 'tsx', 'apps/desktop/scripts/pack-local-packages.ts', '--out', buildPaths.packedDsh, '--concurrency', '4'])
pnpm(['--dir', 'apps/desktop-host', 'pack', '--pack-destination', buildPaths.packedDsh])
pnpm(['run', 'release:pack', '--family', 'vendor', '--out', buildPaths.packedVendor, '--concurrency', '4'])
rmSync(buildPaths.packedLandlock, { recursive: true, force: true })
mkdirSync(buildPaths.packedLandlock, { recursive: true })
pnpm(['--dir', 'native/system', 'run', 'build:ts'])
pnpm(['--dir', 'native/system/packages/entry', 'pack', '--pack-destination', buildPaths.packedLandlock])

log('preparing primary runtime')
pnpm(['run', 'prepare:runtime'], APP)
log('preparing package set')
pnpm(['run', 'prepare:packages'], APP)
log('preparing dsh runtime')
pnpm(['run', 'prepare:dsh'], APP)

// --- 4. assemble with a generated electron-builder config ----------------------
log('assembling app directory with electron-builder --dir')
const configDir = join(APP, '.desktop-build')
mkdirSync(configDir, { recursive: true })
const configPath = join(configDir, 'portable-electron-builder.config.mjs')
writeFileSync(configPath, [
  '// Generated by dsh-windows-bundle/scripts/build-dsh-portable.mjs.',
  `import ${JSON.stringify(new URL('./optional-test-policy.mjs', import.meta.url).href)}`,
  "import { createElectronBuilderConfig } from '../scripts/electron-builder-config.mjs'",
  '',
  "const config = createElectronBuilderConfig(process.env, 'win32', 'x64')",
  '// Own portable flow: never compile the installer UI helper DLL (needs MSVC);',
  '// this build stops at the unpacked directory (electron-builder --dir).',
  'delete config.beforeBuild',
  `config.directories = { ...(config.directories ?? {}), output: ${JSON.stringify(DSH_OUTPUT_ROOT)} }`,
  'export default config',
  '',
].join('\n'))
pnpm(['exec', 'electron-builder', '--config', '.desktop-build/portable-electron-builder.config.mjs', '--win', '--x64', '--dir', '--publish', 'never'], APP)

const exe = join(winUnpacked, 'DeepSeek Harness.exe')
if (!existsSync(exe)) fail(`expected output is missing: ${exe}`)
log(`portable directory: ${winUnpacked}`)
log(`executable: ${exe}`)
