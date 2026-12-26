// Local verification only. Never fetch, checkout or modify any source tree.
import { spawnSync } from 'node:child_process'
import { existsSync, readFileSync, realpathSync, writeFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = fileURLToPath(new URL('../', import.meta.url))
const lockPath = resolve(root, 'sources.lock.json')
const sources = {
  harness: ['DSH_SOURCE_ROOT', existsSync(resolve(root, 'vendor/deepseek-harness/package.json'))
    ? 'vendor/deepseek-harness' : 'vendor/deepseek-harness-seam', 'apps/desktop/package.json'],
  'codex-cli': ['CODEX_CLI_SOURCE_ROOT', '../codex-cli', 'codex-rs/xmake.lua'],
  'dsh-bash-ucrt64': ['DSH_BASH_UCRT64_ROOT', 'plugins/dsh-bash-ucrt64', 'package.json'],
  'codex-plugin-dsh': ['CODEX_PLUGIN_DSH_ROOT', 'plugins/codex-plugin-dsh', 'package.json'],
}

function git(dir, args, allowDiff = false) {
  const r = spawnSync(process.env.DSH_SOURCE_GIT || 'git', ['-c', 'core.safecrlf=false', '-C', dir, ...args], { encoding: 'utf8', windowsHide: true, maxBuffer: 16 * 1024 * 1024 })
  if (r.error) throw r.error
  if (allowDiff && r.status === 1) return true
  if (r.status !== 0) throw new Error(r.stderr.trim() || 'git failed in ' + dir)
  return allowDiff ? false : r.stdout.trim()
}

function inspect(name, location, lock, update, local) {
  const [variable, fallback, marker] = sources[name]
  let path = location || process.env[variable] || resolve(root, fallback)
  if (process.platform === 'win32') path = path.replace(/^\/([a-z])\//i, '$1:/')
  if (!existsSync(resolve(path, marker))) throw new Error(name + ': source missing at ' + path + ' (set ' + variable + ')')
  const dir = realpathSync(path)
  const expected = lock.commits[name]
  const problems = []
  let head
  if (!existsSync(resolve(dir, '.git'))) {
    problems.push('no Git metadata')
  } else {
    head = git(dir, ['rev-parse', '--verify', 'HEAD'])
    if (!/^[0-9a-f]{40}$/.test(head)) throw new Error(name + ': invalid Git commit')
    if (!update && expected !== head) problems.push('expected ' + expected)
    if (git(dir, ['diff', '--quiet', '--ignore-cr-at-eol', 'HEAD', '--'], true)) problems.push('tracked changes')
    const others = ['ls-files', '--others', '--exclude-standard', '--directory', '--no-empty-directory', '--', '.']
    if (name === 'codex-cli') others.push(':(exclude)codex-rs/.xmake', ':(exclude)tmp/xmake-source')
    const extra = git(dir, others)
    if (extra) problems.push('untracked: ' + extra.split('\n')[0])
  }
  if (fallback.startsWith('plugins/') && existsSync(resolve(root, '.git'))) {
    const link = git(root, ['ls-files', '--stage', '--', fallback])
    if (!link.startsWith('160000 ' + (update ? head : expected) + ' 0\t')) {
      throw new Error(name + ': submodule index differs from lock. Stage the intended gitlink before --update.')
    }
  }
  const info = name + ' ' + (head || 'unverified') + ' ' + dir
  if (problems.length) {
    const detail = info + ' (' + problems.join(', ') + ')'
    if (!local) throw new Error(detail)
    console.warn('[sources] LOCAL OVERRIDE: ' + detail)
  } else console.log('[sources] ' + info)
  if (update) lock.commits[name] = head
}

function main([action = '--check', ...names]) {
  const update = action === '--update'
  const single = action === '--verify-path'
  if ((!single && !update && action !== '--check') || (single && names.length !== 2) || (update && !names.length)) {
    throw new Error('Usage: node scripts/sources.mjs --check [names...] | --update <names...>')
  }
  const path = single ? names.pop() : undefined
  const lock = JSON.parse(readFileSync(lockPath, 'utf8'))
  if (lock.version !== 1 || Object.keys(sources).some(k => !/^[0-9a-f]{40}$/.test(lock.commits?.[k]))) {
    throw new Error('Invalid sources.lock.json')
  }
  const local = !update && process.env.DSH_ALLOW_LOCAL_SOURCES === '1'
  for (const name of names.length ? names : Object.keys(sources)) {
    if (!Object.hasOwn(sources, name)) throw new Error('Unknown source: ' + name)
    inspect(name, path, lock, update, local)
  }
  if (update) writeFileSync(lockPath, JSON.stringify(lock, null, 2) + '\n')
}

try { main(process.argv.slice(2)) } catch (error) {
  console.error('[sources] ' + error.message)
  process.exitCode = 1
}
