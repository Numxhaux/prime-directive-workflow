#!/usr/bin/env bash
# Shared helpers for the workflow scripts. Source it, then call wf_load <dir holding workflow.env>.

# Requires bash >= 4, git and jq. Scripts also use GNU-style `readlink -f` (Linux, macOS >= 12.3).
if (( BASH_VERSINFO[0] < 4 )); then
  echo "workflow: bash >= 4 is required (found ${BASH_VERSION}). On macOS: brew install bash" >&2
  exit 2
fi

# ---- workflow.env loader ------------------------------------------------------------------
# workflow.env is NOT sourced. It is read by the small parser below, so nothing in it can run
# code. Accepted lines (nothing else):
#   blank lines and `# comments`
#   [export ]KEY=value          KEY must be one of the keys the kit knows (WF_ENV_SCALARS)
#   REPOS=( "a" "b" ... )       the one array key (WF_ENV_ARRAYS), items may span lines
# A value is one or more adjacent pieces: 'single quoted' (literal, no escapes; write an embedded
# quote as '\''), "double quoted" (only $NAME and ${NAME} expand, where NAME is an environment
# variable or a key defined earlier in the file; \$ \" \\ \` escape; any other $, and backticks,
# are errors), or a bare word of letters, digits and _ . / : @ % + , = -. After a value only
# whitespace and a ` #` comment may follow. Unknown keys (PATH, IFS, BASH_ENV, ...) are errors.
WF_ENV_SCALARS=" AGENT_TARGETS WORKSPACE_NAME WORKSPACE_ROOT DEFAULT_BRANCH TICKET_KEY COMMIT_TYPES TRACKER_NAME TRACKER_HOWTO FORGE FORGE_HOST CHANGE_REQUEST VERIFY_SURFACE REVIEW_FOCUS CONTRACT_IDENTIFIERS CACHE_DIR "
WF_ENV_ARRAYS=" REPOS "

# _wf_env_value <name>: sets _wf_v to the value of an env var or an earlier key; fails if unset.
_wf_env_value() {
  local name="$1"
  if [[ "$_wf_seen" == *" $name "* ]]; then _wf_v="${!name-}"; return 0; fi
  if printenv "$name" >/dev/null 2>&1; then _wf_v="$(printenv "$name")"; return 0; fi
  _wf_err="\$$name is not defined (use an environment variable such as \$HOME, or a key defined earlier in the file)"
  return 1
}

# _wf_env_word <text> <index> <in_array>: reads one value starting at <index>. Sets _wf_val (the
# value) and _wf_pos (index after it). Fails with _wf_err set.
# shellcheck disable=SC1003  # the lone backslashes are literal characters being matched
_wf_env_word() {
  local LC_ALL=C
  local s="$1" i="$2" in_array="$3" n=${#1} c nx name rest piece q="'" started=0
  _wf_val=""
  while (( i < n )); do
    c="${s:i:1}"
    case "$c" in
      "'")
        rest="${s:i+1}"
        [[ "$rest" == *"$q"* ]] || { _wf_err="unterminated single quote"; return 1; }
        piece="${rest%%"$q"*}"; _wf_val+="$piece"; i=$((i + ${#piece} + 2)); started=1 ;;
      '"')
        i=$((i + 1)); started=1
        while :; do
          (( i < n )) || { _wf_err="unterminated double quote"; return 1; }
          c="${s:i:1}"
          case "$c" in
            '"') i=$((i + 1)); break ;;
            '\')
              nx="${s:i+1:1}"
              case "$nx" in
                '$'|'"'|'\'|'`') _wf_val+="$nx" ;;
                '') _wf_err="dangling backslash"; return 1 ;;
                *) _wf_val+="\\$nx" ;;
              esac
              i=$((i + 2)) ;;
            '`') _wf_err="backticks (command substitution) are not allowed; single-quote the value"; return 1 ;;
            '$')
              rest="${s:i+1}"
              if [[ "$rest" =~ ^\{([A-Za-z_][A-Za-z0-9_]*)\} ]]; then
                name="${BASH_REMATCH[1]}"; i=$((i + ${#name} + 3))
              elif [[ "$rest" =~ ^([A-Za-z_][A-Za-z0-9_]*) ]]; then
                name="${BASH_REMATCH[1]}"; i=$((i + ${#name} + 1))
              else
                _wf_err="only \$NAME and \${NAME} are allowed in double quotes (no \$(...), \${...} operators, \$1 or \$\$); single-quote the value or escape the dollar as \\\$"
                return 1
              fi
              _wf_env_value "$name" || return 1
              _wf_val+="$_wf_v" ;;
            *) _wf_val+="$c"; i=$((i + 1)) ;;
          esac
        done ;;
      [A-Za-z0-9_./:@%+,=-]) _wf_val+="$c"; i=$((i + 1)); started=1 ;;
      '\')
        # only the `'\''` idiom: a backslash directly before a single quote, outside quotes
        [[ "${s:i+1:1}" == "$q" ]] || { _wf_err="unquoted backslash is not allowed (put the value in quotes)"; return 1; }
        _wf_val+="$q"; i=$((i + 2)); started=1 ;;
      ' '|$'\t') break ;;
      ')') if [[ "$in_array" == 1 ]]; then break; fi
           _wf_err="unquoted ')' is not allowed here"; return 1 ;;
      *) _wf_err="unquoted '$c' is not allowed (put the value in quotes)"; return 1 ;;
    esac
  done
  (( started )) || { _wf_err="expected a value"; return 1; }
  _wf_pos=$i
}

# _wf_env_skip <text> <index>: sets _wf_pos after spaces/tabs; sets _wf_end=1 at the end of the
# line or at a comment that starts after whitespace.
_wf_env_skip() {
  local s="$1" i="$2" n=${#1}
  while (( i < n )) && [[ "${s:i:1}" == ' ' || "${s:i:1}" == $'\t' ]]; do i=$((i + 1)); done
  _wf_pos=$i; _wf_end=0
  if (( i >= n )) || [[ "${s:i:1}" == '#' ]]; then _wf_end=1; fi
}

# wf_parse_env <file>: loads workflow.env as described above into global variables.
# Prints "workflow: <file>:<line>: <problem>" and returns 1 on the first error.
wf_parse_env() {
  local LC_ALL=C
  local file="$1" line n=0 i key in_array=0 exp
  _wf_seen=" "
  REPOS=()
  _wf_elems=()
  _wf_fail() { echo "workflow: $file:$n: $_wf_err: $line" >&2; return 1; }
  while IFS= read -r line || [[ -n "$line" ]]; do
    n=$((n + 1))
    line="${line%$'\r'}"
    i=0
    if (( in_array )); then
      :
    else
      _wf_env_skip "$line" 0; i=$_wf_pos
      (( _wf_end )) && continue
      exp=0
      if [[ "${line:i}" =~ ^export[[:space:]]+ ]]; then exp=1; i=$((i + ${#BASH_REMATCH[0]})); fi
      if [[ "${line:i}" =~ ^([A-Za-z_][A-Za-z0-9_]*)= ]]; then
        key="${BASH_REMATCH[1]}"; i=$((i + ${#key} + 1))
      else
        _wf_err="only KEY=value lines, comments and the REPOS=( ... ) array are allowed in workflow.env"; _wf_fail; return 1
      fi
      if [[ "$WF_ENV_ARRAYS" == *" $key "* ]]; then
        if [[ "${line:i:1}" != '(' ]]; then _wf_err="$key must be an array: $key=( \"...\" )"; _wf_fail; return 1; fi
        i=$((i + 1)); in_array=1; _wf_elems=()
      elif [[ "$WF_ENV_SCALARS" == *" $key "* ]]; then
        if (( i >= ${#line} )) || [[ "${line:i:1}" == ' ' || "${line:i:1}" == $'\t' ]]; then
          _wf_val=""; _wf_pos=$i
        else
          _wf_env_word "$line" "$i" 0 || { _wf_fail; return 1; }
        fi
        _wf_env_skip "$line" "$_wf_pos"
        (( _wf_end )) || { _wf_err="unexpected text after the value (quote values that contain spaces or special characters)"; _wf_fail; return 1; }
        printf -v "$key" '%s' "$_wf_val"
        (( exp )) && export "${key?}"
        _wf_seen+="$key "
        continue
      else
        _wf_err="unknown key '$key' (workflow.env may only set:${WF_ENV_SCALARS}${WF_ENV_ARRAYS})"; _wf_fail; return 1
      fi
    fi
    # inside REPOS=( ... ): words until ")" or the end of the line
    while :; do
      _wf_env_skip "$line" "$i"; i=$_wf_pos
      (( _wf_end )) && break
      if [[ "${line:i:1}" == ')' ]]; then
        _wf_env_skip "$line" $((i + 1))
        (( _wf_end )) || { _wf_err="unexpected text after ')'"; _wf_fail; return 1; }
        REPOS=("${_wf_elems[@]+"${_wf_elems[@]}"}")
        in_array=0; _wf_seen+="REPOS "
        break
      fi
      _wf_env_word "$line" "$i" 1 || { _wf_fail; return 1; }
      _wf_elems+=("$_wf_val"); i=$_wf_pos
    done
  done <"$file"
  if (( in_array )); then n=$((n + 1)); line=""; _wf_err="the REPOS array is not closed"; _wf_fail; return 1; fi
  unset -f _wf_fail
  return 0
}

wf_load() {
  local cfg="$1/workflow.env"
  if [[ ! -f "$cfg" ]]; then
    echo "workflow: missing $cfg (copy workflow.env.example and edit it)" >&2
    exit 2
  fi
  wf_parse_env "$cfg" || { echo "workflow: refusing to load $cfg (see SECURITY.md and docs/BOOTSTRAP.md)" >&2; exit 2; }
  # Older configs have no AGENT_TARGETS: they get Claude Code only, as before.
  AGENT_TARGETS="${AGENT_TARGETS:-claude}"
  wf_validate
}

# Agents the kit can generate files for. See docs/agents.md.
WF_ALL_TARGETS="claude,codex,opencode,grok,hermes"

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

# Example line for a key, used in the "missing key" message. Keep in step with workflow.env.example.
# shellcheck disable=SC2016  # the $HOME in two examples is literal text
_wf_key_example() {
  case "$1" in
    WORKSPACE_NAME)       printf '%s' 'WORKSPACE_NAME="My Product"' ;;
    WORKSPACE_ROOT)       printf '%s' 'WORKSPACE_ROOT="$HOME/development/my-product"' ;;
    DEFAULT_BRANCH)       printf '%s' 'DEFAULT_BRANCH="main"' ;;
    TICKET_KEY)           printf '%s' 'TICKET_KEY="GH"' ;;
    COMMIT_TYPES)         printf '%s' 'COMMIT_TYPES="feat|fix|refactor|test|docs|chore|ci"' ;;
    TRACKER_NAME)         printf '%s' 'TRACKER_NAME="GitHub Issues"' ;;
    TRACKER_HOWTO)        printf '%s' 'TRACKER_HOWTO="gh issue view <n> --repo <owner/name>"' ;;
    FORGE)                printf '%s' 'FORGE="github"' ;;
    FORGE_HOST)           printf '%s' 'FORGE_HOST="github.com"' ;;
    CHANGE_REQUEST)       printf '%s' 'CHANGE_REQUEST="PR"' ;;
    VERIFY_SURFACE)       printf '%s' 'VERIFY_SURFACE="the local API and a browser on the web app"' ;;
    REVIEW_FOCUS)         printf '%s' 'REVIEW_FOCUS="authorization and data migrations"' ;;
    CONTRACT_IDENTIFIERS) printf '%s' 'CONTRACT_IDENTIFIERS="endpoint path, DTO field, enum value"' ;;
    CACHE_DIR)            printf '%s' 'CACHE_DIR="$HOME/.cache"' ;;
    REPOS)                printf '%s' 'REPOS=( "backend|backend|my-org/backend" )' ;;
    *)                    printf '%s' "$1=\"...\"" ;;
  esac
}

# wf_require_keys <check> <KEY>...: <check> is "nonempty" (a key must be set and not empty) or "set"
# (set is enough). Prints one message that names every missing key, with an example line for each,
# and fails. Without it a missing key shows up later as a format error or "unbound variable".
wf_require_keys() {
  local mode="$1" k missing=()
  shift
  for k in "$@"; do
    if [[ "$mode" == nonempty ]]; then [[ -n "${!k:-}" ]] || missing+=("$k")
    else [[ -v $k ]] || missing+=("$k"); fi
  done
  (( ${#missing[@]} )) || return 0
  echo "workflow: workflow.env is missing ${#missing[@]} required key(s): ${missing[*]}" >&2
  echo "  Add each one as a line in workflow.env (the full list is in workflow.env.example), for example:" >&2
  for k in "${missing[@]}"; do echo "    $(_wf_key_example "$k")" >&2; done
  return 1
}

# Config values end up in regexes, git refs and API paths; reject anything that could
# change the meaning of those (injection into a regex, a ref name or a URL path).
wf_validate() {
  local bad=0
  wf_require_keys nonempty TICKET_KEY DEFAULT_BRANCH COMMIT_TYPES FORGE FORGE_HOST WORKSPACE_ROOT || exit 2
  [[ "${TICKET_KEY:-}" =~ ^[A-Z][A-Z0-9]*$ ]]            || { echo "workflow: TICKET_KEY must be uppercase letters/digits" >&2; bad=1; }
  [[ "${DEFAULT_BRANCH:-}" =~ ^[A-Za-z0-9._/-]+$ ]]      || { echo "workflow: DEFAULT_BRANCH has unexpected characters" >&2; bad=1; }
  [[ "${COMMIT_TYPES:-}" =~ ^[a-z]+(\|[a-z]+)*$ ]]       || { echo "workflow: COMMIT_TYPES must look like feat|fix|docs" >&2; bad=1; }
  [[ "${FORGE:-}" == gitlab || "${FORGE:-}" == github ]] || { echo "workflow: FORGE must be gitlab or github" >&2; bad=1; }
  [[ "${FORGE_HOST:-}" =~ ^[A-Za-z0-9.-]+(:[0-9]+)?$ ]]  || { echo "workflow: FORGE_HOST must be a bare host name" >&2; bad=1; }
  [[ -d "${WORKSPACE_ROOT:-/nonexistent}" ]]             || { echo "workflow: WORKSPACE_ROOT does not exist: ${WORKSPACE_ROOT:-}" >&2; bad=1; }
  local entry path alias proj
  for entry in ${REPOS[@]+"${REPOS[@]}"}; do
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
  for entry in ${REPOS[@]+"${REPOS[@]}"}; do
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

# wf_worktree_hooks_path <repo dir>: succeeds, and prints the directory, when core.hooksPath (from
# any config) resolves inside the working tree but not inside the git dir (.githooks, .husky/_).
# Those folders are checked-out files: a symlink with an absolute path into this workspace would
# show up as an untracked file and `git add -A` would commit it. The installer links nothing there.
# A hooks dir inside .git, or a repo-local hooksPath outside the working tree, is fine.
wf_worktree_hooks_path() {
  local dir="$1" hooks top common
  git -C "$dir" config --get core.hooksPath >/dev/null 2>&1 || return 1
  hooks="$(readlink -m "$(wf_hooks_dir "$dir")")"
  top="$(readlink -m "$(git -C "$dir" rev-parse --show-toplevel)")"
  common="$(readlink -m "$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir)")"
  [[ "$hooks" == "$common" || "$hooks" == "$common"/* ]] && return 1
  [[ "$hooks" == "$top" || "$hooks" == "$top"/* ]] || return 1
  printf '%s\n' "$hooks"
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
