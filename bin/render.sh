#!/usr/bin/env bash
# Renders the kit into build/ for the agents in AGENT_TARGETS (default: claude).
#   build/rendered/    templates with {{VAR}} replaced (AGENT:FILL blocks are left for the agent)
#   build/workspace/   every file install.sh places under WORKSPACE_ROOT, at its final path,
#                      converted to each agent's native format (see docs/agents.md)
#
# Usage: bin/render.sh [--targets claude,codex,opencode,grok] [--help]
#   --targets   override AGENT_TARGETS for this run (uninstall.sh uses it to see every target)
set -euo pipefail
kit="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
targets_override=""
while (( $# )); do
  case "$1" in
    -h|--help) sed -n '2,/^set /p' "${BASH_SOURCE[0]}" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
    --targets) targets_override="${2:?--targets needs a value}"; shift 2 ;;
    --targets=*) targets_override="${1#--targets=}"; shift ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done
# shellcheck source=../lib/lib.sh
source "$kit/lib/lib.sh"
wf_load "$kit"
if [[ -n "$targets_override" ]]; then
  AGENT_TARGETS="$targets_override"
  wf_validate_targets || exit 2
fi

# Bash 5.2 treats '&' in a replacement string as the matched text; values may contain '&'.
shopt -u patsub_replacement 2>/dev/null || true

# shellcheck disable=SC2034,SC2016  # read back through ${!v}; the backticks are literal markdown
REPO_PATHS=$(wf_repos | cut -f1 | sed 's/.*/`&`/' | paste -sd, - | sed 's/,/, /g')
# shellcheck disable=SC2034,SC2016  # same as above
REPO_ALIASES=$(wf_repos | cut -f2 | sed 's/.*/`&`/' | paste -sd, - | sed 's/,/, /g')
# Agents other than Claude Code get the memory seeds in agent-docs/memory/ (see docs/agents.md).
MEMORY_NOTE=""
if [[ "$AGENT_TARGETS" != claude ]]; then
  # shellcheck disable=SC2034  # read back through ${!v}
  MEMORY_NOTE=$'\n\n## Memory\n\nLasting lessons live in `agent-docs/memory/`: one file per lesson and one line per file in `agent-docs/memory/MEMORY.md`. Read the index at the start of a session. When you learn a habit worth keeping, add a file and an index line there. (Claude Code also keeps its own copy in its project memory folder.)'
  wf_has_target claude || MEMORY_NOTE="${MEMORY_NOTE% (Claude Code*}"
fi
vars=(WORKSPACE_NAME WORKSPACE_ROOT DEFAULT_BRANCH TICKET_KEY COMMIT_TYPES TRACKER_NAME TRACKER_HOWTO
      FORGE FORGE_HOST CHANGE_REQUEST VERIFY_SURFACE REVIEW_FOCUS CONTRACT_IDENTIFIERS CACHE_DIR
      REPO_PATHS REPO_ALIASES MEMORY_NOTE)

out="$kit/build"
rendered="$out/rendered"
ws="$out/workspace"
rm -rf "$out"
mkdir -p "$rendered" "$ws"

while IFS= read -r -d '' f; do
  rel="${f#"$kit/templates/"}"
  mkdir -p "$rendered/$(dirname "$rel")"
  content="$(cat "$f"; printf x)"
  content="${content%x}"
  for v in "${vars[@]}"; do
    content="${content//"{{$v}}"/${!v}}"
  done
  printf '%s' "$content" >"$rendered/$rel"
done < <(find "$kit/templates" -type f -print0)

if grep -rnoE '\{\{[A-Z_]+\}\}' "$rendered"; then
  echo "render: unresolved placeholders above" >&2
  exit 1
fi

# --- helpers for format conversion -------------------------------------------------------

# fm_get <file> <key>: value of a one-line `key: value` in the YAML frontmatter (unquoted).
fm_get() {
  awk -v k="$2" '
    NR == 1 && $0 != "---" { exit }
    NR > 1 && $0 == "---" { exit }
    NR > 1 && index($0, k ": ") == 1 { v = substr($0, length(k) + 3); print v; exit }
  ' "$1" | sed -E 's/^"(.*)"$/\1/'
}

# body <file>: everything after the frontmatter.
body() {
  awk 'NR == 1 && $0 == "---" { fm = 1; next } fm && $0 == "---" { fm = 0; next } !fm' "$1"
}

# q <text>: a double-quoted string that is valid in both YAML and TOML (JSON escaping).
q() { jq -Rn --arg s "$1" '$s'; }

copy() { mkdir -p "$(dirname "$2")"; cp "$1" "$2"; }

# fm_metadata <file>: the `key: value` lines indented under `metadata:` in the frontmatter, one per
# line as `key<TAB>value` (quotes stripped). The Agent Skills format allows string values only.
fm_metadata() {
  awk '
    NR == 1 && $0 != "---" { exit }
    NR > 1 && $0 == "---" { exit }
    $0 == "metadata:" { m = 1; next }
    m && /^  [A-Za-z0-9_.-]+: / { sub(/^  /, ""); i = index($0, ": "); print substr($0, 1, i - 1) "\t" substr($0, i + 2); next }
    m { m = 0 }
  ' "$1" | sed -E 's/\t"(.*)"$/\t\1/'
}

# skill_portable <src SKILL.md> <dst>: frontmatter rewritten with quoted values: name and description
# (required, read by every target), plus license, compatibility and metadata when the template has them.
skill_portable() {
  local name desc lic compat k v meta
  name="$(fm_get "$1" name)"; desc="$(fm_get "$1" description)"
  lic="$(fm_get "$1" license)"; compat="$(fm_get "$1" compatibility)"
  meta="$(fm_metadata "$1")"
  mkdir -p "$(dirname "$2")"
  {
    printf -- '---\nname: %s\ndescription: %s\n' "$(q "$name")" "$(q "$desc")"
    if [[ -n "$lic" ]]; then printf 'license: %s\n' "$(q "$lic")"; fi
    if [[ -n "$compat" ]]; then printf 'compatibility: %s\n' "$(q "$compat")"; fi
    if [[ -n "$meta" ]]; then
      printf 'metadata:\n'
      while IFS=$'\t' read -r k v; do printf '  %s: %s\n' "$k" "$(q "$v")"; done <<<"$meta"
    fi
    printf -- '---\n'
    body "$1"
  } >"$2"
}

# copy_skill_dir <src dir> <dst dir>: SKILL.md converted, other files copied as they are.
copy_skill_dir() {
  local src="$1" dst="$2" f rel
  while IFS= read -r -d '' f; do
    rel="${f#"$src/"}"
    if [[ "$rel" == SKILL.md ]]; then skill_portable "$f" "$dst/$rel"; else copy "$f" "$dst/$rel"; fi
  done < <(find "$src" -type f -print0)
}

# no_edit_tools <agent file>: true when the agent declares a tool list without Edit/Write.
# That removes the edit tools only; Bash (if listed) can still write files.
no_edit_tools() {
  local tools
  tools="$(fm_get "$1" tools)"
  [[ -n "$tools" && ! "$tools" =~ (^|[ ,])(Edit|Write|MultiEdit|NotebookEdit)([ ,]|$) ]]
}

# --- shared files ------------------------------------------------------------------------

copy "$rendered/AGENTS.md" "$ws/AGENTS.md"
copy "$kit/workflow.env" "$ws/agent-docs/workflow.env"
copy "$kit/lib/lib.sh" "$ws/agent-docs/lib/lib.sh"
copy "$kit/hooks/commit-msg" "$ws/agent-docs/hooks/commit-msg"
copy "$kit/hooks/install-hooks.sh" "$ws/agent-docs/hooks/install-hooks.sh"
copy "$kit/scripts/mr-status.sh" "$ws/agent-docs/scripts/mr-status.sh"
copy "$kit/scripts/worktree-audit.sh" "$ws/agent-docs/scripts/worktree-audit.sh"

# --- per target --------------------------------------------------------------------------

for t in $(wf_targets); do
  case "$t" in
    claude)
      # Native format: the templates are written for Claude Code.
      for f in "$rendered"/agents/*.md; do copy "$f" "$ws/.claude/agents/$(basename "$f")"; done
      (cd "$rendered/skills" && find . -type f -print0) | while IFS= read -r -d '' f; do
        copy "$rendered/skills/${f#./}" "$ws/.claude/skills/${f#./}"
      done
      ;;
    codex)
      # Skills: .agents/skills/<name>/SKILL.md. Custom agents: .codex/agents/<name>.toml with
      # name, description, developer_instructions. Claude model aliases and tool lists do not apply.
      for d in "$rendered"/skills/*/; do d="${d%/}"; copy_skill_dir "$d" "$ws/.agents/skills/$(basename "$d")"; done
      for f in "$rendered"/agents/*.md; do
        name="$(fm_get "$f" name)"
        instr="$(body "$f" | sed '/./,$!d')"
        if no_edit_tools "$f"; then instr="Inspection-only role (an instruction, not a sandbox): do not edit, create or delete files, with any tool."$'\n\n'"$instr"; fi
        mkdir -p "$ws/.codex/agents"
        printf 'name = %s\ndescription = %s\ndeveloper_instructions = %s\n' \
          "$(q "$name")" "$(q "$(fm_get "$f" description)")" "$(q "$instr")" >"$ws/.codex/agents/$name.toml"
      done
      ;;
    opencode)
      # Skills: .opencode/skills/<name>/SKILL.md. Agents: .opencode/agents/<name>.md with
      # mode: subagent; roles without edit tools get `permission: edit: deny` (bash stays allowed).
      for d in "$rendered"/skills/*/; do d="${d%/}"; copy_skill_dir "$d" "$ws/.opencode/skills/$(basename "$d")"; done
      for f in "$rendered"/agents/*.md; do
        name="$(fm_get "$f" name)"
        mkdir -p "$ws/.opencode/agents"
        {
          printf -- '---\ndescription: %s\nmode: subagent\n' "$(q "$(fm_get "$f" description)")"
          if no_edit_tools "$f"; then printf 'permission:\n  edit: deny\n'; fi
          printf -- '---\n'
          body "$f"
        } >"$ws/.opencode/agents/$name.md"
      done
      ;;
    grok)
      # Skills: .grok/skills/<name>/SKILL.md. Agents: .grok/agents/<name>.md, Claude-style
      # frontmatter (name, description, tools); the Claude `model` alias is dropped.
      for d in "$rendered"/skills/*/; do d="${d%/}"; copy_skill_dir "$d" "$ws/.grok/skills/$(basename "$d")"; done
      for f in "$rendered"/agents/*.md; do
        name="$(fm_get "$f" name)"; tools="$(fm_get "$f" tools)"
        mkdir -p "$ws/.grok/agents"
        {
          printf -- '---\nname: %s\ndescription: %s\n' "$(q "$name")" "$(q "$(fm_get "$f" description)")"
          if [[ -n "$tools" ]]; then printf 'tools: %s\n' "$tools"; fi
          printf -- '---\n'
          body "$f"
        } >"$ws/.grok/agents/$name.md"
      done
      ;;
  esac
done

echo "rendered into $out (targets: $AGENT_TARGETS)"
