# Security policy

## Read this before you run anything

- **`workflow.env` is sourced as bash. That is code execution.** Anything in it runs with your privileges every time a kit script runs. Only use a `workflow.env` you wrote or read line by line, and never take one from someone else without reading it. The scripts validate the values they use in regexes, git refs and API paths, and refuse to source a file that is more than plain `KEY="value"` lines: command substitution (`$(...)`, backticks), unquoted `;`, `|`, `&`, `<`, `>`, and values that run over a line break are rejected before anything is sourced. That is a seatbelt against a careless or prompt-injected agent, not a sandbox, so it does not make a file you did not read safe. Write free-text values in single quotes (escape an embedded `'` as `'\''`) and never paste text from a repo, ticket or web page into a value as is.
- **The installer writes into your workspace and, with `--user-settings`, into `~/.claude/settings.json`.** It is a dry run unless you pass `--apply`, never overwrites a file that differs (it writes `<file>.new`), and keeps a timestamped backup of `settings.json`. Read the dry-run plan.
- **Git hooks run on every commit** in the repos you list. The `commit-msg` hook only reads the message and your config, but you should still read `hooks/commit-msg`.
- **The kit never reads or stores tokens.** `mr-status.sh` uses the login of `gh` or `glab`. Do not put credentials in `workflow.env`.
- **Project trust in Codex and Grok Build.** Codex loads `.codex/agents/` and Grok Build loads project instructions and skills only after you trust the folder. The kit never marks a folder as trusted for you; read the generated files before you do.
- **Templates are instructions for an AI agent.** Review `templates/` and `memory-seeds/` before installing: they change how your agent behaves, including what it may do without asking.

## Reporting a vulnerability

Please do not open a public issue. Use GitHub's private vulnerability reporting: **Security → Report a vulnerability** on <https://github.com/dcbert/prime-directive-workflow>. If that is not available, open an issue that says only that you have a security report, and no details, and I will contact you.

I aim to answer within a week. This is a hobby-scale project, so there is no bounty and no SLA, but I will credit you if you want.

## Supported versions

Only the latest release.
