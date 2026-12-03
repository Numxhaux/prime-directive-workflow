#!/usr/bin/env bash
# Renders templates/ into build/ by replacing {{VAR}} with values from workflow.env.
# AGENT:FILL blocks are left for the agent to write.
# Usage: bin/render.sh [--help]
set -euo pipefail
kit="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
case "${1:-}" in
  -h|--help) sed -n '2,/^set /p' "${BASH_SOURCE[0]}" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
  "") ;;
  *) echo "unknown option: $1" >&2; exit 2 ;;
esac
# shellcheck source=../lib/lib.sh
source "$kit/lib/lib.sh"
wf_load "$kit"

# Bash 5.2 treats '&' in a replacement string as the matched text; values may contain '&'.
shopt -u patsub_replacement 2>/dev/null || true

# shellcheck disable=SC2034,SC2016  # read back through ${!v}; the backticks are literal markdown
REPO_PATHS=$(wf_repos | cut -f1 | sed 's/.*/`&`/' | paste -sd, - | sed 's/,/, /g')
# shellcheck disable=SC2034,SC2016  # same as above
REPO_ALIASES=$(wf_repos | cut -f2 | sed 's/.*/`&`/' | paste -sd, - | sed 's/,/, /g')
vars=(WORKSPACE_NAME WORKSPACE_ROOT DEFAULT_BRANCH TICKET_KEY COMMIT_TYPES TRACKER_NAME TRACKER_HOWTO
      FORGE FORGE_HOST CHANGE_REQUEST VERIFY_SURFACE REVIEW_FOCUS CONTRACT_IDENTIFIERS CACHE_DIR
      REPO_PATHS REPO_ALIASES)

out="$kit/build"
rm -rf "$out"
mkdir -p "$out"
while IFS= read -r -d '' f; do
  rel="${f#"$kit/templates/"}"
  mkdir -p "$out/$(dirname "$rel")"
  content="$(cat "$f"; printf x)"
  content="${content%x}"
  for v in "${vars[@]}"; do
    content="${content//"{{$v}}"/${!v}}"
  done
  printf '%s' "$content" >"$out/$rel"
done < <(find "$kit/templates" -type f -print0)

if grep -rnoE '\{\{[A-Z_]+\}\}' "$out"; then
  echo "render: unresolved placeholders above" >&2
  exit 1
fi
echo "rendered into $out"
