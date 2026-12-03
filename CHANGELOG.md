# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.3.0] - 2026-12-03

### Changed
- **Renamed from `agent-workflow` to `prime-directive-workflow`.** Same project, same history up to 0.2.0; the repo is now `dcbert/prime-directive-workflow`. Nothing you installed needs to change: workspace folders (`agent-docs/`, `.claude/`, ...) and `workflow.env` keep their names, so an existing install keeps working. Only URLs and clone commands changed.
- README intro reworked around the new name.
- CI uses `actions/checkout@v7` and `actions/setup-node@v7` (Node 24 runtime), so the Node 20 deprecation warning is gone.

### Added
- Logo (`assets/logo.png`, `assets/logo-512.png`, transparent background so it reads on light and dark GitHub themes) and a 1280x640 social preview (`assets/social-preview.png`).

## [0.2.0] - 2026-12-03

### Added
- `AGENT_TARGETS` in `workflow.env`: any mix of `claude`, `codex`, `opencode`, `grok`. Each agent gets the kit's skills and subagents in its native format and location: `.agents/skills` + `.codex/agents/*.toml` for OpenAI Codex CLI, `.opencode/skills` + `.opencode/agents` for opencode, `.grok/skills` + `.grok/agents` for Grok Build. See `docs/agents.md` for the full matrix and sources.
- Portable memory: for non-Claude agents, the memory seeds go to `agent-docs/memory/` and `AGENTS.md` gets a short section pointing at it.
- `tests/agents-load.sh`: checks with each CLI's own introspection (`grok inspect`, `codex debug prompt-input`, `opencode debug skill/agent`) that the generated files are discovered. A new CI job runs it against pinned Grok Build 1.0.100, Codex CLI 0.173.0 and opencode 1.19.6.
- `bin/render.sh --targets` to render for a given list of agents.

### Changed
- `build/` now holds `rendered/` and `workspace/`. Install, doctor and uninstall work from the `build/workspace/` tree, so a new skill or agent template needs no list update.
- `bin/uninstall.sh` considers every agent target, so it also cleans up after a target you have dropped, and removes the folders it leaves empty and an untouched memory index.
- `bin/doctor.sh` checks the files of every configured target and warns when an agent CLI is missing.
- `--user-settings` is skipped, with a message, when `claude` is not a target.

### Compatibility
- Configs without `AGENT_TARGETS` behave as before (`claude`). A Claude-only render is byte-identical to 0.1.0 for `AGENTS.md`, agents and skills. `lib/lib.sh` changed, so an existing install gets `agent-docs/lib/lib.sh.new` on the next `--apply`: merge it, or delete the old file and re-run.

## [0.1.0] - 2026-12-03

First release.

### Added
- Workspace kit: `AGENTS.md` template, three subagents (`implementer`, `repo-scout`, `reviewer`) and four skills (`ticket`, `mr-babysit`, `explain-the-number`, `worktree-cleanup`).
- `bin/install.sh` (dry run by default, never overwrites, writes `.new` files), `bin/doctor.sh`, `bin/render.sh`, `bin/uninstall.sh`.
- `commit-msg` hook (`type(KEY-n): lowercase subject`, branch prefix match, no co-author trailer) that respects `core.hooksPath` and chains to a hook that was already there.
- `scripts/mr-status.sh` (GitHub or GitLab) and `scripts/worktree-audit.sh`.
- Memory seeds for Claude Code and an opt-in `--user-settings` switch that turns off the co-author trailer, with a timestamped backup.
- Example configs for GitHub and GitLab, `--help` on every entry script.
- End-to-end test (`tests/e2e.sh`) and CI (shellcheck + e2e on Ubuntu).

### Changed
- Layout reorganised into `bin/`, `lib/`, `hooks/`, `scripts/`, `templates/`, `memory-seeds/`, `examples/`, `docs/`, `tests/`. Installed workspaces mirror it under `agent-docs/` (`lib/`, `hooks/`, `scripts/`). A workspace set up with a pre-release layout (`agent-docs/lib.sh`, `agent-docs/git-hooks/`) needs one `bin/install.sh --apply` plus a look at the old files; nothing is deleted for you.
- `workflow.env.example` defaults to GitHub and `PR`; the GitLab version lives in `examples/workflow.env.gitlab`.

[0.3.0]: https://github.com/dcbert/prime-directive-workflow/releases/tag/v0.3.0
[0.2.0]: https://github.com/dcbert/prime-directive-workflow/releases/tag/v0.2.0
[0.1.0]: https://github.com/dcbert/prime-directive-workflow/releases/tag/v0.1.0
