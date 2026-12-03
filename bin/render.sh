#!/usr/bin/env bash
# Renders templates/ into build/ by replacing {{VAR}} with values from workflow.env.
# AGENT:FILL blocks are left for the agent to write.
set -euo pipefail
kit="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=../agent-docs/lib.sh
source "$kit/agent-docs/lib.sh"
wf_load "$kit"

# Bash 5.2 treats '&' in a replacement string as the matched text; values may contain '&'.
shopt -u patsub_replacement 2>/dev/null || true

REPO_PATHS=$(wf_repos | cut -f1 | sed 's/.*/`&`/' | paste -sd, - | sed 's/,/, /g')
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
