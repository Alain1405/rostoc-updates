# AGENTS.md

## Purpose

This repository is the public workflow runner for Rostoc desktop builds. The
private `rostoc` repo dispatches CI and release events here so macOS and Windows
builds can run on public GitHub runners, publish compatibility manifests, and
keep the backend latest/download API authoritative.

Reusable workflows live in `.agents/skills/`. Project hooks live in
`.codex/hooks.json`.

## Workspace Structure

- `../rostoc/` - product code and shared scripts checked out by workflows.
- `./` - CI pipelines, workflows, release scripts, manifests, and Pages output.
- `../rostoc-backend/` - Django backend for update publishing and analytics.

## Skills

Use these Codex skills from `.agents/skills/` when relevant:

| Skill | Use |
| --- | --- |
| `rostoc-updates-linting` | Shell, YAML, actionlint, workflow path validation |
| `rostoc-updates-loki` | Grafana Loki log search and CI build log triage |
| `rostoc-updates-tmate` | Interactive CI debugging with tmate |
| `rostoc-updates-version` | Build context, GitHub SHA, and Rostoc version lookup |
| `ci-debugging` | GitHub Actions failure investigation workflow |

## Workflow Architecture

- `ci-dispatch.yml`: private repo push or PR dispatches non-release builds.
- `release-dispatch.yml`: private repo tag dispatches release builds.
- `build-and-publish.yml`: reusable workflow for platform builds, tests, and
  artifacts.
- Stapler workflows poll Apple notarization, staple accepted DMGs, update the
  compatibility manifest, and self-disable when the queue is empty.
- The Rostoc backend public latest/download API is authoritative for smoke
  checks and update consumers.

## Workflow Permissions

Dispatcher workflows must declare:

```yaml
permissions:
  contents: write
  pages: write
  id-token: write
  actions: write
```

## Validation

This repo has no test-box lanes yet (no `.testbox.ini`): `./scripts/ai-test` runs here under `lease`. The test-box rules for the other rostoc repos are in `~/code/agent-leases/AGENTS-tb.md` (the one copy).

Run the local CI checks before committing workflow or script changes:

```bash
make format
make lint
make validate-paths
make test-env
```

Common pitfalls:

1. Missing `actions: write` for enabling or disabling workflows.
2. Querying a stale Pages URL instead of cloning the Pages branch.
3. Unquoted shell variables.
4. Relative script paths broken by `working-directory`.
5. Using `${VAR:?}` for variables that may intentionally be empty.

## LLM Asset Validation

Run this before committing Codex instruction, skill, agent, hook, or MCP changes:

```bash
make llm-validate
```

## Commit queue (all agent sessions)

Parallel sessions in this repo and its worktrees serialize commits through
`./commit-queue` (repo root). It is enforced by a pre-commit hook — you do not
need to remember it, but you do need to react correctly:

- A commit with a free queue auto-joins and auto-releases after the commit.
  Nothing to do.
- A blocked commit fails with a holder report (who, since when, which files,
  what they're doing) and the exact commands to queue up. Follow them:
  `./commit-queue join --label "<what you are committing>"` — exit 75 means
  still waiting with your place kept (re-run to keep waiting); exit 0 means
  the queue is yours: commit, push, then `./commit-queue release`.
- Never stash, checkout, or reset paths another session is carrying
  (`./commit-queue status` lists each session's files).
- Holder hung past its 10-minute lease? `./commit-queue check` reports on it;
  dead sessions are reclaimed automatically; evicting a live one requires an
  explicit `./commit-queue evict <session> --force`. A live holder may
  simply not know it is holding (its commit failed after the gate, or it
  forgot to release): auto-join holds expire on their own at the lease;
  for explicit holds, notify that session (session message or operator)
  before considering eviction.
- Hooks live in the shared `.git/hooks` and cover every worktree. If a hook
  manager (pre-commit, husky) reinstalls its own hook, re-run
  `./commit-queue install-hook` — it chains the existing hook after the gate.

`./commit-queue` is a wrapper over `lease` (`~/code/agent-leases`), the same
machinery for every shared resource on this machine. Queue state lives under
`~/.local/state/leases/index/<repo>/`; `lease status` shows every repo's holder
together with the machine's load, and `./commit-queue log` the audit trail. The
same system runs in rostoc, rostoc-updates, rostoc-backend, and rostoc-kb; each
repo has its own queue.

### The guard (destructive commands)

`git commit` is serialized by the pre-commit gate. The commands that actually
destroy other sessions' work are not commits, and git has no hook for them, so
a Claude Code PreToolUse hook refuses them:

| refused | do this instead |
|---|---|
| `git stash` (mutating forms) | `git add <your paths> && git commit`, or `git stash push -- <your paths>` |
| `git add -A` / `git add .` / `git add -u` | `git add <the exact paths you changed>` |
| `git reset --hard`, bare `git reset` | `git checkout HEAD -- <your path>` / `git restore --staged <your path>` |
| `git clean -f` | `rm` the specific files you created |
| whole-tree `git checkout .` / `git restore .` | `git checkout -- <the one path>` |
| `git checkout -- <path another session is carrying>` | leave it alone; `./commit-queue status` shows who has it |
| `git commit --no-verify` | commit normally; fix the hook rather than bypass the queue |

Read-only forms (`git stash list`, `git status`, `git log`) are never touched.
The refusal explains itself and names the alternative — follow it rather than
working around it. `COMMIT_QUEUE_BYPASS=1` exists for genuine emergencies.

