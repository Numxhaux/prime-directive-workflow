# How it works

```
workflow.env ──► bin/render.sh ──► build/workspace/ ──► bin/install.sh ──► your workspace
 (your values,   {{VAR}} filled,    (one tree with      (dry run first)    + hooks in each repo
  AGENT_TARGETS) converted per      every file at                          + memory seeds
                 agent target       its final path)
```

## The pieces

| Piece | Where | Notes |
|---|---|---|
| Config | `workflow.env` (copy of `workflow.env.example` or `examples/*`) | Plain `KEY="value"` lines plus one `REPOS` array. Sourced as bash, see [SECURITY.md](../SECURITY.md) |
| Templates | `templates/` | `AGENTS.md`, subagents, skills. `{{VAR}}` is replaced by `render.sh`; `<!-- AGENT:FILL name ... -->` blocks are left for the agent to write after reading your repos |
| Render | `bin/render.sh` | Writes `build/rendered/` (templates filled in) and `build/workspace/` (every file to install, converted for each agent in `AGENT_TARGETS`, see [agents.md](agents.md)). Fails on any `{{VAR}}` left unresolved. Safe with `&` in values |
| Install | `bin/install.sh` | Dry run by default. Places every file of `build/workspace/`. A target that exists and differs gets a `<file>.new` next to it |
| Doctor | `bin/doctor.sh` | Read-only. Checks tools, files, unfilled placeholders, pending `.new` files, hooks, `autoSetupMerge`, memory |
| Uninstall | `bin/uninstall.sh` | Dry run by default. Looks at every agent target, not only the configured ones. Removes only files that are still identical to what the kit installs, then the folders that leaves empty |
| Hook | `hooks/commit-msg` | Enforces `type(KEY-n): subject`. Chains to a hook that was there before |
| Scripts | `scripts/` | `mr-status.sh` (GitHub or GitLab), `worktree-audit.sh` |
| Memory seeds | `memory-seeds/` | Copied to Claude Code's per-project memory folder and, for any other agent, to `agent-docs/memory/`; only files that do not exist yet |

## What the installer writes

In your workspace (`WORKSPACE_ROOT`):

```
AGENTS.md                                        all targets
agent-docs/       workflow.env  lib/lib.sh  hooks/  scripts/   all targets
agent-docs/memory/                               codex, opencode, grok
CLAUDE.md (@AGENTS.md)  .claude/agents/  .claude/skills/       claude
.codex/agents/*.toml    .agents/skills/                        codex
.opencode/agents/       .opencode/skills/                      opencode
.grok/agents/           .grok/skills/                          grok
```

In each repo listed in `REPOS`: a symlink `commit-msg` in the hooks directory git uses (`core.hooksPath` is respected) and `branch.autoSetupMerge=false`.

In `~/.claude/projects/<workspace-slug>/memory/`: the memory seeds. The slug is the workspace path with every non-alphanumeric character turned into `-`. That is how Claude Code names the folder today; it is observed behaviour, not a documented interface, so it may change. `doctor.sh` warns when the folder is missing.

With `--user-settings` only: `~/.claude/settings.json` gets `attribution.commit` and `attribution.pr` set to empty strings (no co-author trailer), after a timestamped backup.

## Existing hooks

If a repo already has a `commit-msg` hook, `install-hooks.sh` renames it to `commit-msg.before-workflow` and installs ours. Ours runs first; when it passes, the old one runs with the same arguments and decides the exit code. A hook that git tracks (husky, lefthook config in the repo) is not touched: the installer warns and you call `agent-docs/hooks/commit-msg` from your own hook.

## Requirements

bash >= 4, git, jq. Optional: `gh` (GitHub) or `glab` (GitLab) for `mr-status.sh`. `tests/agents-load.sh` additionally needs `grok`, `codex` and `opencode` to check what each CLI discovers. The scripts use `readlink -f`, which needs GNU coreutils or macOS >= 12.3. CI runs on Ubuntu; macOS is not tested. On Windows, use WSL.
