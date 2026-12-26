import test from 'node:test'
import assert from 'node:assert/strict'
import { chmodSync, readdirSync, copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, dirname } from 'node:path'
import { execFileSync, spawnSync } from 'node:child_process'

test('offline source checks, explicit override and selective lock updates', t => {
  const root = mkdtempSync(join(tmpdir(), 'dsh-lock-'))
  t.after(() => {
    assert.equal(dirname(root), tmpdir())
    // Git objects may be read-only on Windows.
    for (const entry of readdirSync(root, { recursive: true, withFileTypes: true })) {
      if (entry.isFile()) chmodSync(join(entry.parentPath, entry.name), 0o600)
    }
    rmSync(root, { recursive: true, force: true, maxRetries: 4 })
  })
  const source = join(root, 'local tree')
  const file = join(source, 'apps/desktop/package.json')
  mkdirSync(dirname(file), { recursive: true })
  mkdirSync(join(root, 'scripts'))
  writeFileSync(file, '{}')
  const lock = join(root, 'sources.lock.json')
  copyFileSync(new URL('../sources.lock.json', import.meta.url), lock)
  copyFileSync(new URL('./sources.mjs', import.meta.url), join(root, 'scripts/sources.mjs'))
  const original = JSON.parse(readFileSync(lock))
  const git = (...args) => execFileSync(process.env.DSH_SOURCE_GIT || 'git', args, { cwd: source, encoding: 'utf8' }).trim()
  function run(action, local = '0') {
    const result = spawnSync(process.execPath, ['scripts/sources.mjs', action, 'harness'], {
      cwd: root, encoding: 'utf8', env: { ...process.env, DSH_SOURCE_ROOT: source, DSH_ALLOW_LOCAL_SOURCES: local },
    })
    return result.status === 0 ? 'ok' : result.stderr
  }
  assert.match(run('--check'), /no Git metadata/)
  assert.equal(run('--check', '1'), 'ok')
  git('init', '-q')
  git('add', '.')
  git('-c', 'user.name=Test', '-c', 'user.email=test@example.org', '-c', 'commit.gpgsign=false', 'commit', '-qm', 'test')
  assert.match(run('--check'), /expected/)
  assert.equal(run('--update'), 'ok')
  original.commits.harness = git('rev-parse', 'HEAD')
  assert.deepEqual(JSON.parse(readFileSync(lock)), original)
  assert.equal(run('--check'), 'ok')
  writeFileSync(file, '{"dirty":true}')
  assert.match(run('--check'), /tracked changes/)
  assert.equal(run('--check', '1'), 'ok')
  assert.match(run('--update', '1'), /tracked changes/)
  writeFileSync(file, '{}')
  writeFileSync(join(source, 'extra.js'), '')
  assert.match(run('--check'), /untracked/)
  assert.deepEqual(JSON.parse(readFileSync(lock)), original)
})
