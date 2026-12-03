#!/usr/bin/env bash
# Shared helpers for the workflow scripts. Source it, then call wf_load <dir holding workflow.env>.

# Requires bash >= 4, git and jq. Scripts also use GNU-style `readlink -f` (Linux, macOS >= 12.3).
if (( BASH_VERSINFO[0] < 4 )); then
  echo "workflow: bash >= 4 is required (found ${BASH_VERSION}). On macOS: brew install bash" >&2
  exit 2
fi

# wf_lint_env <file>: workflow.env is sourced as bash, so refuse anything that is not a plain
# `KEY="value"` line before it gets near `source`. Accepted: blank lines, comments, `KEY=value`
# assignments (optionally after `export`), and the elements of a `KEY=( ... )` array. Inside
# double quotes `$VAR` and `${VAR}` are fine; `$(...)`, backticks and a newline inside a value are
# not. Outside quotes only bare words are allowed (no `;`, `|`, `&`, `<`, `>`, `$`, and a `\` that is not part of `'\''`).
# Single-quoted text is literal and always accepted. Prints the problem and returns 1.
# shellcheck disable=SC1003  # the lone backslashes below are literal characters being matched
wf_lint_env() {
  local file="$1" line n=0 in_array=0 i c nx state rest
  while IFS= read -r line || [[ -n "$line" ]]; do
    n=$((n + 1))
    line="${line%$'\r'}"
    [[ "$line" =~ ^[[:space:]]*(#.*)?$ ]] && continue
    rest="$line"
    if (( in_array )); then
      if [[ "$line" =~ ^[[:space:]]*\)[[:space:]]*(#.*)?$ ]]; then in_array=0; continue; fi
    elif [[ "$line" =~ ^[[:space:]]*(export[[:space:]]+)?[A-Za-z_][A-Za-z0-9_]*=\([[:space:]]*(#.*)?$ ]]; then
      in_array=1; continue
    elif [[ "$line" =~ ^[[:space:]]*(export[[:space:]]+)?[A-Za-z_][A-Za-z0-9_]*=(.*)$ ]]; then
      rest="${BASH_REMATCH[2]}"
    else
      echo "workflow: $file:$n: only KEY=\"value\" lines are allowed in workflow.env: $line" >&2
      return 1
    fi
    state=none
    for (( i = 0; i < ${#rest}; i++ )); do
      c="${rest:i:1}"; nx="${rest:i+1:1}"
      case "$state" in
        single) [[ "$c" == "'" ]] && state=none ;;
        double)
          case "$c" in
            '"') state=none ;;
            '\') i=$((i + 1)) ;;
            '`') echo "workflow: $file:$n: backticks (command substitution) are not allowed in workflow.env; single-quote the value" >&2; return 1 ;;
            '$') if [[ "$nx" == "(" ]]; then echo "workflow: $file:$n: \$(...) (command substitution) is not allowed in workflow.env; single-quote the value" >&2; return 1; fi ;;
          esac ;;
        none)
          case "$c" in
            "'") state=single ;;
            '"') state=double ;;
            [A-Za-z0-9_./:@%+,=~-]|' '|$'\t') ;;
            '\') if [[ "$nx" == "'" ]]; then i=$((i + 1)); else echo "workflow: $file:$n: unquoted backslash is not allowed in workflow.env: $line" >&2; return 1; fi ;;
            '#') [[ "${rest:i-1:1}" == " " || "${rest:i-1:1}" == $'\t' ]] && break
                 echo "workflow: $file:$n: unexpected '#' in workflow.env: $line" >&2; return 1 ;;
            *) echo "workflow: $file:$n: unquoted '$c' is not allowed in workflow.env (put the value in quotes): $line" >&2; return 1 ;;
          esac ;;
      esac
    done
    if [[ "$state" != none ]]; then
      echo "workflow: $file:$n: unterminated quote; a value must stay on one line: $line" >&2
      return 1
    fi
  done <"$file"
  if (( in_array )); then echo "workflow: $file: REPOS array is not closed" >&2; return 1; fi
  return 0
}

wf_load() {
  local cfg="$1/workflow.env"
  if [[ ! -f "$cfg" ]]; then
    echo "workflow: missing $cfg (copy workflow.env.example and edit it)" >&2
    exit 2
  fi
  wf_lint_env "$cfg" || { echo "workflow: refusing to source $cfg (see docs/BOOTSTRAP.md and SECURITY.md)" >&2; exit 2; }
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

# wf_foreign_hooks_path <repo dir>: succeeds, and prints "<scope> <hooks dir>", when core.hooksPath
# comes from the global or system git config AND resolves outside the repo. Linking our hook
# there would put it into a directory shared with every other repo that uses that config, so the
# installer must not do it. A hooksPath set in the repo's own config (or worktree config) is fine.
wf_foreign_hooks_path() {
  local dir="$1" scope hooks top common
  scope="$(git -C "$dir" config --show-scope --get core.hooksPath 2>/dev/null | cut -f1)" || true
  [[ "$scope" == global || "$scope" == system ]] || return 1
  hooks="$(readlink -m "$(wf_hooks_dir "$dir")")"
  top="$(readlink -m "$(git -C "$dir" rev-parse --show-toplevel)")"
  common="$(readlink -m "$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir)")"
  [[ "$hooks" == "$top"/* || "$hooks" == "$common"/* ]] && return 1
  printf '%s %s\n' "$scope" "$hooks"
}

# wf_set_auto_setup_merge <repo dir>: sets branch.autoSetupMerge=false in the repo's own config and
# remembers (workflow.autoSetupMergeSetByKit, and workflow.previousAutoSetupMerge when there was a
# different value) that the kit did it, so uninstall.sh only reverts what the kit changed. A value
# that was already false is never marked as ours.
wf_set_auto_setup_merge() {
  local dir="$1" cur
  cur="$(git -C "$dir" config --local --get branch.autoSetupMerge || true)"
  [[ "$cur" == false ]] && return 0
  git -C "$dir" config --local workflow.autoSetupMergeSetByKit true
  if [[ -n "$cur" ]]; then git -C "$dir" config --local workflow.previousAutoSetupMerge "$cur"; fi
  git -C "$dir" config --local branch.autoSetupMerge false
}

# Claude Code keeps per-project data in a folder named after the project path with every
# non-alphanumeric character replaced by '-'. This is observed behaviour, not a documented API,
# and may change.
wf_memory_dir() {
  local slug
  slug="$(printf '%s' "$1" | sed 's/[^A-Za-z0-9]/-/g')"
  printf '%s\n' "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects/$slug/memory"
}
