# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/).

## [Unreleased]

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

[0.1.0]: https://github.com/dcbert/agent-workflow/releases/tag/v0.1.0
