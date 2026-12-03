# Agent compatibility

Set `AGENT_TARGETS` in `workflow.env` to any comma-separated mix of `claude`, `codex`, `opencode` and `grok` (missing = `claude`, the 0.1.0 behaviour). Every target gets the shared parts. Each one also gets the kit's skills and subagents in its own native format and location.

**Shared by every target:** `AGENTS.md` at the workspace root, the `commit-msg` git hook (git runs it, whichever agent made the commit), `agent-docs/scripts/`, `agent-docs/workflow.env`.

Research done on 2026-12-03 from each agent's official docs and repo (sources below). Verified with `tests/agents-load.sh` against **Grok Build 1.0.100, Codex CLI 0.173.0 and opencode 1.19.6**: each CLI's own introspection command confirms it discovers the generated instructions, skills and subagents. CI runs this check with those pinned versions. Nothing here was checked by a model actually *using* a skill in a live session, because that needs a login.

## Matrix

| Feature | Claude Code (`claude`) | OpenAI Codex CLI (`codex`) | opencode (`opencode`) | Grok Build (`grok`) |
|---|---|---|---|---|
| **Project instructions** | `CLAUDE.md` containing `@AGENTS.md` (kit writes it) | `AGENTS.md`, native [C1] | `AGENTS.md`, native [O1] | `AGENTS.md`, native [G1] |
| **Skills** | `.claude/skills/<name>/SKILL.md` | `.agents/skills/<name>/SKILL.md` [C2] | `.opencode/skills/<name>/SKILL.md` [O3] | `.grok/skills/<name>/SKILL.md` [G1][G2] |
| **Subagents** | `.claude/agents/<name>.md` | `.codex/agents/<name>.toml` with `name`, `description`, `developer_instructions` [C3] | `.opencode/agents/<name>.md`, `mode: subagent` [O2] | `.grok/agents/<name>.md`, Claude-style frontmatter [G1][G3] |
| **Inspection-only subagents** (`repo-scout`, `reviewer`) | `tools: Read, Grep, Glob, Bash`: edit tools denied, **Bash can still write** | Not enforceable: a custom agent cannot override the parent's sandbox [C3]. **Degraded:** the instructions start with an inspection-only rule. Bash writes are limited only by the parent's sandbox | `permission: edit: deny`: edit tools denied (`edit` and `write` are `false` in `opencode debug agent`), **`bash` is still `true`, so Bash can still write** [O2] | `tools:` list kept as is, Bash included (Grok documents Claude agent compatibility [G1]). That Grok maps the tool names is not verified, and Bash can still write |
| **Model per subagent** | `model: sonnet/haiku/opus` | **Dropped:** Claude aliases are not Codex models; the subagent inherits the parent's model | **Dropped**, same reason | **Dropped**, same reason (Grok would pin an unknown model name [G3]) |
| **Memory** | Seeds go to `~/.claude/projects/<slug>/memory/` (observed folder naming, may drift) | **Fallback:** `agent-docs/memory/` plus a section in `AGENTS.md`. Codex memories are generated state, off by default, not meant to be edited by hand [C5] | **Fallback:** `agent-docs/memory/`. No built-in memory, only plugins [O5] | **Fallback:** `agent-docs/memory/`. Grok memory is experimental, and its folder name includes a hash of the git remote URL [G1]. The workspace root has no remote and the hash is not documented |
| **Agent hooks** | Not targeted | Not targeted: `hooks.json` / `[hooks]`, project layer trusted only [C4] | Not targeted: hooks are JS plugins [O5] | Not targeted: `.grok/hooks/`, needs project trust [G1] |
| **Settings / permissions** | Opt-in `--user-settings`: co-author trailer off in `~/.claude/settings.json` | Not touched: `~/.codex/config.toml`, `.codex/config.toml` [C4] | Not touched: `opencode.json(c)`, `~/.config/opencode/` [O4] | Not touched: `~/.grok/config.toml`, `.grok/config.toml` [G1] |
| **Custom commands** | Skills double as `/name` | Skills via `/skills` or `$name` [C2] | Kit installs none: skills cover it (opencode also has `.opencode/commands/` [O4]) | Skills appear as `/name` [G1] |

"Inspection-only" is a convention, not a sandbox. The scout and the reviewer have no edit tools where an agent lets the kit say so, but they keep Bash for `git diff`, `git grep` and similar, and a shell can write files (`sed -i`, redirects). The instructions tell them not to. If you need a hard guarantee, run the agent in a read-only sandbox or drop `Bash` from the `tools:` line in `templates/agents/*.md` (that works for Claude Code and Grok; opencode gets only `edit: deny` from the kit, so tighten its `permission:` map by hand).

The git `commit-msg` hook also rejects `Co-Authored-By` trailers, so that rule holds for every agent, not only for Claude Code with `--user-settings`.

## Things to know per agent

**Codex.** Launch it in the workspace root. That folder is not a git repo, so Codex reads only the `AGENTS.md` in the current directory and stops there [C1]. Custom agents in `.codex/agents/` load **only when the project is trusted**. Codex asks on first run, or you can set `[projects."<path>"] trust_level = "trusted"` in `~/.codex/config.toml`. This was verified: without trust, the agents do not appear [C4].

**Grok Build.** At startup, project instructions and skills load **only in a trusted folder**: answer the trust prompt, or run with `--trust` [G4]. Agents load either way (observed with `grok inspect`). Grok also reads `.claude/skills`, `.claude/agents` and `CLAUDE.md` [G1]. With both `claude` and `grok` targets, `grok inspect` shows the `.grok/` copy winning for skills and agents, and `CLAUDE.md` (`@AGENTS.md`) adds one harmless line of context.

**opencode.** It also reads `.claude/skills` and `.agents/skills` [O3], so with several targets it sees the same skill in more than one place. `opencode debug skill` lists each name once (observed). The kit uses the `permission:` frontmatter map. The current docs call it the older format but still read it [O2], and opencode 1.19.6 needs it: the newer `permissions:` list was ignored there (observed).

**Claude Code.** Unchanged from 0.1.0. A claude-only render is byte-identical to 0.1.0 for `AGENTS.md`, agents and skills.

## Format conversion done by `bin/render.sh`

- Templates are written once, in Claude Code format (`templates/`).
- **Skills, non-Claude targets:** the frontmatter is reduced to `name` and `description`, the two fields the Agent Skills format requires [C2][O3][G1]. Both are written as double-quoted strings, so a value with `:` or `"` still parses. The body and any extra files in the skill folder are copied unchanged.
- **Codex agents:** TOML with `name`, `description` and `developer_instructions` (the Markdown body) as escaped strings.
- **opencode agents:** `description`, `mode: subagent`, and `permission: edit: deny` when the Claude `tools:` list has no Edit/Write (bash stays allowed).
- **Grok agents:** `name`, `description`, `tools`. `model` is dropped.

## Sources

- [C1] Codex, AGENTS.md discovery: <https://learn.chatgpt.com/docs/agent-configuration/agents-md>
- [C2] Codex, skills (`.agents/skills`, `~/.agents/skills`): <https://learn.chatgpt.com/docs/build-skills.md>
- [C3] Codex, subagents and custom agent TOML files: <https://learn.chatgpt.com/docs/agent-configuration/subagents>
- [C4] Codex, config layers and trust: <https://learn.chatgpt.com/docs/config-file/config-basic>; hooks: <https://learn.chatgpt.com/docs/hooks>
- [C5] Codex, memories: <https://learn.chatgpt.com/docs/customization/memories>
- [O1] opencode, instructions (AGENTS.md, CLAUDE.md fallback): <https://opencode.ai/docs/instructions>
- [O2] opencode, agents: <https://opencode.ai/docs/agents/>
- [O3] opencode, skills: <https://opencode.ai/docs/skills/>
- [O4] opencode, commands and config: <https://opencode.ai/docs/commands/>, <https://opencode.ai/docs/config/>
- [O5] opencode, plugins (hooks, storage): <https://opencode.ai/docs/build/plugins/server/>
- [G1] Grok Build CLI README (AGENTS.md, Skills, Agent Profiles, Hooks, Memory, Claude Code Compatibility, File Locations): <https://github.com/xai-org/grok-build/blob/main/crates/codegen/xai-grok-shell/README.md>
- [G2] Grok Build, skills: <https://docs.x.ai/build/features/skills-plugins-marketplaces>
- [G3] Grok Build, subagents: <https://docs.grok.com/build/features/subagents> and <https://github.com/xai-org/grok-build/blob/main/crates/codegen/xai-grok-pager/docs/user-guide/16-subagents.md>
- [G4] Grok Build, project rules and folder trust: <https://github.com/xai-org/grok-build/blob/main/crates/codegen/xai-grok-pager/docs/user-guide/12-project-rules.md>
