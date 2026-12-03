#!/usr/bin/env bash
# Checks an installed workspace for the agents in AGENT_TARGETS. Changes nothing in the workspace
# (it re-renders build/ in the kit to know what to expect). Ends with OK, or the number of
# problems and exit code 1.
#
# Usage: bin/doctor.sh [--help]
set -uo pipefail
kit="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
case "${1:-}" in
  -h|--help) sed -n '2,/^set /p' "${BASH_SOURCE[0]}" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
  "") ;;
  *) echo "unknown option: $1 (try --help)" >&2; exit 2 ;;
esac
# shellcheck source=../lib/lib.sh
source "$kit/lib/lib.sh"
wf_load "$kit"
ws="$WORKSPACE_ROOT"
docs="$ws/agent-docs"
problems=0
ok()   { echo "  ok    $*"; }
bad()  { echo "  FAIL  $*"; problems=$((problems + 1)); }
warn() { echo "  warn  $*"; }

"$kit/bin/render.sh" >/dev/null || { bad "bin/render.sh failed"; exit 1; }
build="$kit/build/workspace"
expected=()
while IFS= read -r -d '' f; do expected+=("${f#"$build/"}"); done < <(find "$build" -type f -print0 | sort -z)
wf_has_target claude && expected+=("CLAUDE.md")

echo "Agent targets: $AGENT_TARGETS"
echo "Tools"
for t in git jq; do
  if command -v "$t" >/dev/null; then ok "$t"; else bad "$t not on PATH"; fi
done
cli=$([[ "$FORGE" == gitlab ]] && echo glab || echo gh)
if command -v "$cli" >/dev/null; then ok "$cli"; else warn "$cli not on PATH (mr-status.sh will not work)"; fi
for t in $(wf_targets); do
  case "$t" in claude) bin=claude ;; codex) bin=codex ;; opencode) bin=opencode ;; grok) bin=grok ;; esac
  if command -v "$bin" >/dev/null; then ok "$bin ($t)"; else warn "$bin not on PATH (files for $t are installed anyway)"; fi
done

echo "Files"
for rel in ${expected[@]+"${expected[@]}"}; do
  if [[ -f "$ws/$rel" ]]; then ok "$rel"; else bad "missing $rel"; fi
done
cmp -s "$kit/workflow.env" "$docs/workflow.env" || warn "agent-docs/workflow.env differs from the kit's workflow.env"

echo "Unfinished content"
left=""
for rel in ${expected[@]+"${expected[@]}"}; do
  [[ -f "$ws/$rel" ]] && grep -qE '\{\{[A-Z_]+\}\}|AGENT:FILL' "$ws/$rel" && left+="$rel"$'\n'
done
if [[ -z "$left" ]]; then
  ok "no placeholders or AGENT:FILL blocks"
else
  while read -r f; do [[ -n "$f" ]] && bad "unfilled: $f"; done <<<"$left"
fi
pending=""
for rel in ${expected[@]+"${expected[@]}"}; do [[ -e "$ws/$rel.new" ]] && pending+="$rel.new"$'\n'; done
if [[ -z "$pending" ]]; then
  ok "no .new files waiting"
else
  while read -r f; do [[ -n "$f" ]] && bad "merge and delete: $f"; done <<<"$pending"
fi

echo "Repos"
while IFS=$'\t' read -r path _alias _proj; do
  dir="$ws/$path"
  git -C "$dir" rev-parse --git-dir >/dev/null 2>&1 || { bad "$path is not a git repo"; continue; }
  hook="$(wf_hooks_dir "$dir")/commit-msg"
  if foreign="$(wf_foreign_hooks_path "$dir")"; then
    warn "$path has no workspace hook on purpose: core.hooksPath comes from ${foreign%% *} git config (${foreign#* }). Set a repo-local hooksPath and rerun agent-docs/hooks/install-hooks.sh, or call agent-docs/hooks/commit-msg from your hook"
  elif intree="$(wf_worktree_hooks_path "$dir")"; then
    warn "$path has no workspace hook on purpose: core.hooksPath points into the working tree ($intree). Call agent-docs/hooks/commit-msg from your own hook there"
  elif [[ "$(readlink -f "$hook" 2>/dev/null)" == "$(readlink -f "$docs/hooks/commit-msg")" ]]; then
    ok "$path hook"
  elif [[ -L "$hook" && ! -e "$hook" ]]; then
    bad "$path hook is a dangling link to $(readlink "$hook") (workspace moved?). Rerun agent-docs/hooks/install-hooks.sh from the new location"
  else
    bad "$path hook not linked (run agent-docs/hooks/install-hooks.sh)"
  fi
  if [[ "$(git -C "$dir" config branch.autoSetupMerge)" == false ]]; then
    ok "$path autoSetupMerge=false"
  else
    bad "$path autoSetupMerge not false"
  fi
  if git -C "$dir" rev-parse -q --verify "origin/$DEFAULT_BRANCH" >/dev/null; then
    ok "$path origin/$DEFAULT_BRANCH"
  else
    warn "$path has no origin/$DEFAULT_BRANCH (fetch, or check DEFAULT_BRANCH)"
  fi
done < <(wf_repos)

echo "Memory"
if wf_has_target claude; then
  mem="$(wf_memory_dir "$ws")"
  if [[ -f "$mem/MEMORY.md" ]]; then ok "$mem/MEMORY.md"; else warn "no Claude Code memory index yet at $mem"; fi
fi
if [[ "$AGENT_TARGETS" != claude ]]; then
  if [[ -f "$docs/memory/MEMORY.md" ]]; then ok "agent-docs/memory/MEMORY.md"; else bad "missing agent-docs/memory/MEMORY.md"; fi
fi

echo
if (( problems == 0 )); then echo "OK"; else echo "$problems problem(s)"; exit 1; fi
