// Run: node --test scripts/doc-cleanup/scanner.test.mjs
import { afterEach, beforeEach, describe, it } from 'node:test'
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { mkdtemp, mkdir, writeFile, rm } from 'node:fs/promises'
import { join } from 'node:path'
import { tmpdir } from 'node:os'
import { scan } from './scanner.mjs'

const DAY_MS = 24 * 60 * 60 * 1000

// A git hook sets GIT_DIR, which would point these commands at the real repo.
const gitEnv = Object.fromEntries(
  Object.entries(process.env).filter(([key]) => !key.startsWith('GIT_')),
)

function git(cwd, args, date) {
  execFileSync(
    'git',
    ['-c', 'user.name=Test', '-c', 'user.email=test@example.com', ...args],
    {
      cwd,
      stdio: 'ignore',
      env: date
        ? { ...gitEnv, GIT_AUTHOR_DATE: date, GIT_COMMITTER_DATE: date }
        : gitEnv,
    },
  )
}

async function commitFile(repo, relPath, daysAgo) {
  await writeFile(join(repo, relPath), `# ${relPath}`)
  git(repo, ['add', relPath])
  const date = new Date(Date.now() - daysAgo * DAY_MS).toISOString()
  git(repo, ['commit', '-q', '--no-verify', '-m', relPath], date)
}

describe('scan() in a fresh git checkout', () => {
  let repo

  beforeEach(async () => {
    repo = await mkdtemp(join(tmpdir(), 'scanner-git-'))
    git(repo, ['init', '-q'])
    await mkdir(join(repo, 'planning'))
  })

  afterEach(async () => {
    await rm(repo, { recursive: true, force: true })
  })

  it('uses the last commit date, not the checkout time', async () => {
    await commitFile(repo, 'planning/old.md', 60)
    await commitFile(repo, 'planning/new.md', 1)

    const manifest = await scan(repo, 'test-repo')

    assert.deepEqual(manifest.review, ['planning/old.md'])
  })

  it('uses the newest commit when a file changed more than once', async () => {
    await commitFile(repo, 'planning/revised.md', 60)
    await writeFile(join(repo, 'planning/revised.md'), '# Revised')
    git(repo, ['add', 'planning/revised.md'])
    const yesterday = new Date(Date.now() - DAY_MS).toISOString()
    git(repo, ['commit', '-q', '--no-verify', '-m', 'revise'], yesterday)

    const manifest = await scan(repo, 'test-repo')

    assert.deepEqual(manifest.review, [])
  })

  it('leaves uncommitted work alone', async () => {
    await commitFile(repo, 'planning/edited.md', 60)
    await writeFile(join(repo, 'planning/edited.md'), '# Being edited')
    await writeFile(join(repo, 'planning/HANDOFF_untracked.md'), '# New')

    const manifest = await scan(repo, 'test-repo')

    assert.deepEqual(manifest.review, [])
    assert.deepEqual(manifest.autoDelete, [])
  })
})
