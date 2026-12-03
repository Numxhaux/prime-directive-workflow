# Customizing

**Change a rule for everyone in the workspace:** edit `templates/AGENTS.md` (or a skill or agent under `templates/`), then run `bin/install.sh --apply`. The installer will not overwrite the installed file; it writes `AGENTS.md.new`. Merge and delete it, or run `bin/uninstall.sh` first if you have not edited the installed copy.

**Change the commit format:** `COMMIT_TYPES` in `workflow.env` changes the allowed types. The shape `type(KEY-n): lowercase subject` lives in `hooks/commit-msg`; edit `validate()` there and add a case to `tests/e2e.sh`.

**Add a skill:** drop `templates/skills/<name>/SKILL.md` in the kit and add the name to the skill list in `bin/doctor.sh`. `render.sh` and `install.sh` pick up every file under `templates/skills/`.

**Use your own memory seeds:** edit or add files in `memory-seeds/` and one line per file in `memory-seeds/MEMORY.md`. They are written only when a file with that name does not exist yet, so they never clobber memory the agent has written.

**Variables available in templates:** `WORKSPACE_NAME WORKSPACE_ROOT DEFAULT_BRANCH TICKET_KEY COMMIT_TYPES TRACKER_NAME TRACKER_HOWTO FORGE FORGE_HOST CHANGE_REQUEST VERIFY_SURFACE REVIEW_FOCUS CONTRACT_IDENTIFIERS CACHE_DIR REPO_PATHS REPO_ALIASES`. Adding a new one means adding it to `workflow.env.example` and to the `vars` list in `bin/render.sh`.

**Other agents:** the kit targets Claude Code first (`.claude/`, `CLAUDE.md`, the memory folder). `AGENTS.md` itself is plain markdown that other agents read. Ports for Cursor and Codex are on the roadmap.
