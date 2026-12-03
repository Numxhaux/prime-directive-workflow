# Contributing to prime-directive-workflow

Bug reports, fixes and sharp opinions are welcome. This is a small bash-and-markdown project, so the bar for a PR is low and the bar for a *clear* PR is the one that matters.

## Before you open a PR

1. **Open an issue first** for anything bigger than a typo or a small fix, so we agree on the direction before you write code.
2. **Run the checks locally.** CI runs exactly these:
   ```bash
   shellcheck -S style bin/*.sh hooks/* lib/lib.sh scripts/*.sh tests/*.sh
   tests/e2e.sh
   ```
   `tests/e2e.sh` installs the kit into a scratch workspace with a fake `$HOME`, so it never touches your real `~/.claude`.
   If you have `grok`, `codex`, `opencode` or `hermes` installed, also run `tests/agents-load.sh`: it checks that each CLI really discovers the generated files (CI runs it with pinned versions of all four). Hermes is installed with its own installer into a scratch `HOME`, e.g. `HOME=$PWD/h bash install.sh --non-interactive --skip-browser --skip-computer-use --commit <sha>`; the test uses a temporary `HERMES_HOME`, never `~/.hermes`. Skills are also checked with `skills-ref` (`pip install skills-ref` in a venv; `tests/e2e.sh` looks for `agentskills` on PATH, in `$SKILLS_REF_BIN` or in `/tmp/sr`).
3. **Add a test** for behaviour you change. The e2e script is plain bash with a `check` helper; copy a neighbouring line.

## Ground rules

- **bash >= 4, git, jq.** No other hard dependencies. `gh` and `glab` stay optional.
- **Agent targets follow the agent's docs.** A new target or path needs a source link in `docs/agents.md`. If an agent does not document something, degrade to `AGENTS.md` and say so; never guess a path.
- **Nothing in the kit names a company, product or host.** Everything specific goes in `workflow.env`.
- **Never overwrite a user's file.** The installer writes `<file>.new` instead. Keep it that way.
- **Dry run by default** for anything that writes outside the kit.
- **No tokens or credentials** in scripts or config. Scripts use the CLI's own login.
- **Templates are prompts.** Keep them short, concrete and testable. A rule that is written twice should become a hook or a script.
- **Plain international English** in docs and templates. Readers may not be native speakers.

## Commits

`type(scope): lowercase subject`, no trailing period, no `Co-Authored-By` trailer. Types: `feat`, `fix`, `refactor`, `test`, `docs`, `chore`, `ci`. This is the format the kit's own `commit-msg` hook enforces.

## Layout

See the [README](README.md#layout) and [docs/how-it-works.md](docs/how-it-works.md).

By contributing you agree that your work is released under the [MIT license](LICENSE).
