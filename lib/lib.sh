#!/usr/bin/env bash
# Shared helpers for the workflow scripts. Source it, then call wf_load <dir holding workflow.env>.

# Requires bash >= 4, git and jq. Scripts also use GNU-style `readlink -f` (Linux, macOS >= 12.3).
if (( BASH_VERSINFO[0] < 4 )); then
  echo "workflow: bash >= 4 is required (found ${BASH_VERSION}). On macOS: brew install bash" >&2
  exit 2
fi

wf_load() {
  local cfg="$1/workflow.env"
  if [[ ! -f "$cfg" ]]; then
    echo "workflow: missing $cfg (copy workflow.env.example and edit it)" >&2
    exit 2
  fi
  # shellcheck source=/dev/null
  source "$cfg"
  # Older configs have no AGENT_TARGETS: they get Claude Code only, as before.
  AGENT_TARGETS="${AGENT_TARGETS:-claude}"
  wf_validate
}

# Agents the kit can generate files for. See docs/agents.md.
WF_ALL_TARGETS="claude,codex,opencode,grok"

wf_validate_targets() {
  local t bad=0
  [[ "${AGENT_TARGETS:-}" =~ ^[a-z]+(,[a-z]+)*$ ]] || { echo "workflow: AGENT_TARGETS must look like claude,codex (no spaces)" >&2; return 1; }
  for t in ${AGENT_TARGETS//,/ }; do
    [[ ",$WF_ALL_TARGETS," == *",$t,"* ]] || { echo "workflow: unknown AGENT_TARGETS entry '$t' (use: $WF_ALL_TARGETS)" >&2; bad=1; }
  done
  return "$bad"
}

# Prints one target per line.
wf_targets() {
  local t
  for t in ${AGENT_TARGETS//,/ }; do printf '%s\n' "$t"; done
}

# wf_has_target <name>: true when <name> is in AGENT_TARGETS.
wf_has_target() {
  [[ ",$AGENT_TARGETS," == *",$1,"* ]]
}

# Config values end up in regexes, git refs and API paths; reject anything that could
# change the meaning of those (injection into a regex, a ref name or a URL path).
wf_validate() {
  local bad=0
  [[ "${TICKET_KEY:-}" =~ ^[A-Z][A-Z0-9]*$ ]]            || { echo "workflow: TICKET_KEY must be uppercase letters/digits" >&2; bad=1; }
  [[ "${DEFAULT_BRANCH:-}" =~ ^[A-Za-z0-9._/-]+$ ]]      || { echo "workflow: DEFAULT_BRANCH has unexpected characters" >&2; bad=1; }
  [[ "${COMMIT_TYPES:-}" =~ ^[a-z]+(\|[a-z]+)*$ ]]       || { echo "workflow: COMMIT_TYPES must look like feat|fix|docs" >&2; bad=1; }
  [[ "${FORGE:-}" == gitlab || "${FORGE:-}" == github ]] || { echo "workflow: FORGE must be gitlab or github" >&2; bad=1; }
  [[ "${FORGE_HOST:-}" =~ ^[A-Za-z0-9.-]+(:[0-9]+)?$ ]]  || { echo "workflow: FORGE_HOST must be a bare host name" >&2; bad=1; }
  [[ -d "${WORKSPACE_ROOT:-/nonexistent}" ]]             || { echo "workflow: WORKSPACE_ROOT does not exist: ${WORKSPACE_ROOT:-}" >&2; bad=1; }
  local entry path alias proj
  for entry in "${REPOS[@]}"; do
    IFS='|' read -r path alias proj <<<"$entry"
    [[ -n "$path" && "$path" != /* && "$path" != *..* ]] || { echo "workflow: REPOS path must be relative to WORKSPACE_ROOT: $entry" >&2; bad=1; }
    [[ "$alias" =~ ^[a-z0-9-]+$ ]]                       || { echo "workflow: REPOS alias must be lowercase: $entry" >&2; bad=1; }
    [[ "$proj" =~ ^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)+$ && "$proj" != *..* ]] ||{ echo "workflow: REPOS project must be group/name: $entry" >&2; bad=1; }
  done
  wf_validate_targets || bad=1
  (( bad == 0 )) || exit 2
}

# Prints "path<TAB>alias<TAB>project" per repo.
wf_repos() {
  local entry path alias proj
  for entry in "${REPOS[@]}"; do
    IFS='|' read -r path alias proj <<<"$entry"
    printf '%s\t%s\t%s\n' "$path" "$alias" "$proj"
  done
}

# Prints the absolute hooks directory git uses for the repo in $1 (honours core.hooksPath,
# and is shared by all worktrees of that repo).
wf_hooks_dir() {
  local dir="$1" p
  p="$(git -C "$dir" rev-parse --git-path hooks)"
  [[ "$p" = /* ]] || p="$dir/$p"
  printf '%s\n' "$p"
}

# Claude Code keeps per-project data in a folder named after the project path with every
# non-alphanumeric character replaced by '-'. This is observed behaviour, not a documented API,
# and may change.
wf_memory_dir() {
  local slug
  slug="$(printf '%s' "$1" | sed 's/[^A-Za-z0-9]/-/g')"
  printf '%s\n' "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects/$slug/memory"
}
