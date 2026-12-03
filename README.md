# Agent workflow kit

A portable package of the way of working I use with a coding agent in a multi-repo workspace: one ticket per chat, branches in every touched repo, checks on the running system instead of trust in green unit tests, independent review, merge-request follow-up, and a memory that survives between sessions.

It is generic. Nothing in it names a company, a product or a host. Everything specific lives in one file, `workflow.env`, plus a few sections the agent writes itself after looking at your repos.

## Quick start (let the agent do it)

Open Claude Code (or any agent that reads `AGENTS.md`) in the folder that holds your repos and say:

> Read `<path to this repo>/BOOTSTRAP.md` and set up this workspace.

The agent asks a few questions, writes `workflow.env`, installs the files, fills in the repo map, and runs `bin/doctor.sh`.

## Quick start (by hand)

```bash
cp workflow.env.example workflow.env   # edit it
bin/install.sh                         # dry run: shows what would change
bin/install.sh --apply                 # writes files, installs git hooks, seeds memory
bin/doctor.sh                          # checks that nothing is left unfilled
```

Then let the agent fill the `<!-- AGENT:FILL ... -->` blocks (see `BOOTSTRAP.md`, step 5).

## What gets installed

| Installed to | From | What it does |
|---|---|---|
| `<workspace>/AGENTS.md` (+ `CLAUDE.md` that imports it) | `templates/AGENTS.md` | Workspace rules: repo map, where to edit what, git and ticket conventions, testing habits, reply style |
| `<workspace>/.claude/agents/` | `templates/agents/` | Subagents: `implementer` (scoped change in one repo), `repo-scout` (read-only cross-repo search), `reviewer` (independent review) |
| `<workspace>/.claude/skills/` | `templates/skills/` | `ticket` (ticket flow from tracker to merge request), `mr-babysit` (drive a merge request to green), `explain-the-number` (checklist before stating a figure), `worktree-cleanup` |
| `<workspace>/agent-docs/` | `scripts/`, `workflow.env` | `commit-msg` hook, `mr-status.sh` (GitLab or GitHub), `worktree-audit.sh`, the config the scripts read |
| each repo in `REPOS` | `scripts/commit-msg` | Hook symlink and `branch.autoSetupMerge=false` |
| `~/.claude/projects/<workspace-slug>/memory/` | `memory-seed/` | Feedback memories with the habits behind the workflow; only files that do not exist yet |
| `~/.claude/settings.json` (only with `--user-settings`) | `settings/user-settings.json` | Turns off the co-author trailer on commits and PRs |

The installer never overwrites a file that differs. It writes `<file>.new` next to it and lists it, so you or the agent can merge.

## Principles behind it

1. **Evidence over confidence.** Every claim is measured (with the command), inferred, or a guess. Numbers go through `explain-the-number`.
2. **Verify on the real surface.** A running API, a browser, real data. Compiling and unit tests are not proof of behaviour.
3. **Cross-repo by default** when a contract changes.
4. **Rules become guardrails.** An instruction written twice becomes a hook, a script or a setting.
5. **Memory is maintained.** One state file per long ticket, updated at each milestone, archived after merge.
6. **The human owns irreversible steps.** No merge, push, worktree or data deletion without asking.

## Not included

- Third-party skills such as `desloppify` or general engineering skill libraries: install them from their own source so licences and updates stay with the authors.
- Sandbox and container setup: depends too much on the host.
- Personal memory content (ticket states, references): it is specific to one project.

## Layout

```
BOOTSTRAP.md            agent entry point
workflow.env.example    all variables, with comments
templates/              AGENTS.md, subagents, skills ({{VAR}} placeholders + AGENT:FILL blocks)
agent-docs/             lib.sh, git-hooks/ (commit-msg, install-hooks.sh), scripts/ (mr-status.sh, worktree-audit.sh)
memory-seed/            generic feedback memories + MEMORY.md lines
settings/               user settings fragment
bin/                    render.sh, install.sh, doctor.sh
```
