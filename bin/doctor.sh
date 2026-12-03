#!/usr/bin/env bash
# Checks an installed workspace. Read-only. Ends with OK, or the number of problems and exit code 1.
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

echo "Tools"
for t in git jq; do
  if command -v "$t" >/dev/null; then ok "$t"; else bad "$t not on PATH"; fi
done
cli=$([[ "$FORGE" == gitlab ]] && echo glab || echo gh)
if command -v "$cli" >/dev/null; then ok "$cli"; else warn "$cli not on PATH (mr-status.sh will not work)"; fi

echo "Files"
files=("$ws/AGENTS.md" "$docs/workflow.env" "$docs/lib/lib.sh"
       "$docs/hooks/commit-msg" "$docs/hooks/install-hooks.sh" "$docs/scripts/mr-status.sh" "$docs/scripts/worktree-audit.sh")
for a in implementer repo-scout reviewer; do files+=("$ws/.claude/agents/$a.md"); done
for s in ticket mr-babysit explain-the-number worktree-cleanup; do files+=("$ws/.claude/skills/$s/SKILL.md"); done
for f in "${files[@]}"; do
  if [[ -f "$f" ]]; then ok "${f#"$ws"/}"; else bad "missing ${f#"$ws"/}"; fi
done
cmp -s "$kit/workflow.env" "$docs/workflow.env" || warn "agent-docs/workflow.env differs from the kit's workflow.env"

echo "Unfinished content"
left=$(grep -rlE '\{\{[A-Z_]+\}\}|AGENT:FILL' "$ws/AGENTS.md" "$ws/.claude/agents" "$ws/.claude/skills" 2>/dev/null || true)
if [[ -z "$left" ]]; then
  ok "no placeholders or AGENT:FILL blocks"
else
  while read -r f; do bad "unfilled: ${f#"$ws"/}"; done <<<"$left"
fi
pending=$( { [[ -e "$ws/AGENTS.md.new" ]] && echo "$ws/AGENTS.md.new"; find "$ws/.claude" "$docs" -name '*.new' 2>/dev/null; } || true )
if [[ -z "$pending" ]]; then
  ok "no .new files waiting"
else
  while read -r f; do bad "merge and delete: ${f#"$ws"/}"; done <<<"$pending"
fi

echo "Repos"
while IFS=$'\t' read -r path _alias _proj; do
  dir="$ws/$path"
  git -C "$dir" rev-parse --git-dir >/dev/null 2>&1 || { bad "$path is not a git repo"; continue; }
  hook="$(wf_hooks_dir "$dir")/commit-msg"
  if [[ "$(readlink -f "$hook" 2>/dev/null)" == "$(readlink -f "$docs/hooks/commit-msg")" ]]; then
    ok "$path hook"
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
mem="$(wf_memory_dir "$ws")"
if [[ -f "$mem/MEMORY.md" ]]; then ok "$mem/MEMORY.md"; else warn "no memory index yet at $mem"; fi

echo
if (( problems == 0 )); then echo "OK"; else echo "$problems problem(s)"; exit 1; fi
