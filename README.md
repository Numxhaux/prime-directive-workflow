# agent-workflow

> **Your coding agent forgets the rules by Tuesday.** This kit turns them into files, hooks and scripts that stick. Drop it into a multi-repo workspace and the agent opens one branch per ticket, writes commits the hook accepts, checks against the real system, hands review to an independent subagent, and remembers what you taught it.

[![CI](https://github.com/dcbert/agent-workflow/actions/workflows/ci.yml/badge.svg)](https://github.com/dcbert/agent-workflow/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Built for [Claude Code](https://claude.com/claude-code) first. The workspace rules live in a plain `AGENTS.md`, so other agents can read them too.

## Why

- **Agents forget instructions.** A rule you typed three times should be a hook, a script or a setting. This kit makes it one.
- **Green tests are not proof.** The workflow pushes the agent to check behaviour on the running API, in a browser, on real data, and to say whether each claim was measured, inferred or guessed.
- **Cross-repo contracts break quietly.** When an endpoint, DTO or flag changes, every consumer gets checked before "done".

It is opinionated. It is my way of working with an agent in a workspace of several repos, extracted and made configurable. If you disagree with a rule, change the template; that is the point.

## What you get

| Installed to | What it does |
|---|---|
| `AGENTS.md` (+ `CLAUDE.md` that imports it) | Workspace rules: repo map, where to edit what, git and ticket conventions, testing habits, reply style |
| `.claude/agents/` | `implementer` (scoped change in one repo), `repo-scout` (read-only cross-repo search), `reviewer` (independent review) |
| `.claude/skills/` | `ticket` (tracker to merge request), `mr-babysit` (drive a PR/MR to green), `explain-the-number` (checklist before stating a figure), `worktree-cleanup` |
| `agent-docs/` | `commit-msg` hook, `mr-status.sh` (GitHub or GitLab), `worktree-audit.sh`, and the config the scripts read |
| each repo you list | The hook, symlinked, and `branch.autoSetupMerge=false` so a new branch never tracks `origin/main` by accident |
| `~/.claude/projects/<slug>/memory/` | Eleven feedback memories with the habits behind the workflow; only files that do not exist yet |
| `~/.claude/settings.json` (only with `--user-settings`) | Turns off the co-author trailer on commits and PRs, after a timestamped backup |

The installer never overwrites a file that differs. It writes `<file>.new` next to it and lists it.

## Quick start

Requirements: bash 4+, git, jq. Optional: `gh` or `glab` for `mr-status.sh`. See [Requirements](#requirements).

```bash
git clone https://github.com/dcbert/agent-workflow
cd agent-workflow
```

**Let the agent do it.** Open Claude Code (or any agent that follows instructions) in the folder that holds your repos and say:

> Read `<path to agent-workflow>/docs/BOOTSTRAP.md` and set up this workspace.

It reads your repos, asks at most four questions, writes `workflow.env`, installs, fills in the repo map, and runs `bin/doctor.sh`.

**Or by hand.**

```bash
cp workflow.env.example workflow.env   # GitHub flavour. GitLab: examples/workflow.env.gitlab
$EDITOR workflow.env                   # name, workspace path, repos, ticket key
bin/install.sh                         # dry run: shows exactly what would change
bin/install.sh --apply                 # writes files, links hooks, seeds memory
bin/doctor.sh                          # tells you what is still unfilled
```

Then let the agent fill the `<!-- AGENT:FILL ... -->` blocks (repo map, where-to-edit, verify recipes). `doctor.sh` stays red until they are gone.

Changed your mind? `bin/uninstall.sh` (dry run) then `bin/uninstall.sh --apply`. It only removes files you have not edited.

## Example

```text
$ git switch -c feature/GH-12 --no-track origin/main
$ git commit -m "Add thing."
commit-msg: subject does not match the format
  subject:  Add thing.
  expected: type(GH-<n>): lowercase subject   (type: feat|fix|refactor|test|docs|chore|ci)

$ git commit -m "feat(GH-12): add thing"
[feature/GH-12 3f2a1c9] feat(GH-12): add thing

$ agent-docs/scripts/mr-status.sh mine          # sample output, hash and numbers made up
backend #41  CLEAN  feat(GH-12): add thing
```

## How it works

```mermaid
flowchart LR
    env["workflow.env<br/>your values"] --> render["bin/render.sh"]
    tpl["templates/<br/>AGENTS.md, agents, skills"] --> render
    render --> build["build/<br/>(git-ignored)"]
    build --> install["bin/install.sh<br/>dry run first"]
    seeds["memory-seeds/"] --> install
    hooks["hooks/ + scripts/ + lib/"] --> install
    install --> ws["workspace<br/>AGENTS.md, .claude/, agent-docs/"]
    install --> repos["each repo<br/>commit-msg hook"]
    install --> mem["~/.claude/projects/.../memory"]
    ws --> agent(("agent"))
    mem --> agent
    agent -. "AGENT:FILL blocks" .-> ws
    ws --> doctor["bin/doctor.sh"]
```

Everything specific to your project lives in `workflow.env`, plus a few sections the agent writes itself after reading your repos. More in [docs/how-it-works.md](docs/how-it-works.md).

## Principles

1. **Evidence over confidence.** Every claim is measured (with the command), inferred, or a guess. Numbers go through `explain-the-number`.
2. **Verify on the real surface.** A running API, a browser, real data. Compiling and unit tests are not proof of behaviour.
3. **Cross-repo by default** when a contract changes.
4. **Rules become guardrails.** An instruction written twice becomes a hook, a script or a setting.
5. **Memory is maintained.** One state file per long ticket, updated at each milestone, archived after merge.
6. **The human owns irreversible steps.** No merge, push, worktree or data deletion without asking.

## Compared to

| | What you get | Where this kit goes further |
|---|---|---|
| A single `AGENTS.md` / `CLAUDE.md` | One file of prose the agent may or may not follow | Adds a hook that rejects bad commits, scripts, subagents, skills and seeded memory, plus an installer and a doctor |
| `.cursorrules` and editor rules | Per-editor rules, usually per repo | Workspace-wide, many repos, one config; not tied to an editor |
| Hand-rolled `.claude/` folder | Works, until you set up the next workspace | Same idea, parameterised: one `workflow.env`, dry-run install, `doctor`, `uninstall`, tests in CI |
| General skill libraries | Broad engineering skills | Complementary. This is workspace wiring (branches, tickets, MRs, review), not a skill collection. Install those from their own source |

It is **not** a sandbox, an agent framework or a CI replacement, and it does not ship third-party skills.

## Safety

- Dry run by default. `--apply` is explicit.
- Never overwrites a file that differs: you get `<file>.new`.
- `--user-settings` is opt-in, backs up `settings.json` with a timestamp, and does nothing if already applied.
- An existing `commit-msg` hook is kept and chained, not replaced. Hooks tracked by git are left alone.
- No tokens: scripts use the login of `gh` or `glab`. Do not put secrets in `workflow.env`.
- **`workflow.env` is sourced as bash, which is code execution.** Only use one you wrote or read. See [SECURITY.md](SECURITY.md).
- The templates are instructions to an AI. Read `templates/` and `memory-seeds/` before you install them.

## Requirements

- bash 4 or newer (macOS ships 3.2: `brew install bash`), git, jq
- Optional: `gh` for GitHub or `glab` for GitLab (only `mr-status.sh` needs them)
- GNU-style `readlink -f`: Linux, or macOS 12.3 or newer
- Tested in CI on Ubuntu. macOS is untested; Windows works through WSL, untested
- Claude Code for the `.claude/` parts and memory. The memory folder name is derived from the workspace path the way Claude Code does it today. That is observed behaviour, not a documented interface, and may drift; `doctor.sh` warns if the folder is not where it expects

## Layout

```
bin/            install.sh  doctor.sh  render.sh  uninstall.sh
lib/            lib.sh            shared helpers and config validation
hooks/          commit-msg  install-hooks.sh
scripts/        mr-status.sh  worktree-audit.sh
templates/      AGENTS.md  agents/  skills/   ({{VAR}} placeholders + AGENT:FILL blocks)
memory-seeds/   generic feedback memories + MEMORY.md lines
settings/       user-settings fragment
examples/       workflow.env.github  workflow.env.gitlab
docs/           how-it-works.md  customizing.md  BOOTSTRAP.md (agent-facing)
tests/          e2e.sh
```

## Roadmap

- Ports for Cursor and Codex (today `.claude/` and the memory folder are Claude Code only)
- macOS in CI
- `bin/upgrade.sh` that merges `.new` files instead of leaving them to you
- `uninstall.sh` that can also restore `settings.json` from the backup
- More hooks: branch name check, protected-branch push guard

Ideas and objections are welcome in issues. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE) © 2026 Davide Bert
