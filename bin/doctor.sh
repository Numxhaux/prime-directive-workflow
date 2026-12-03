#!/usr/bin/env bash
# Checks an installed workspace. Read-only. Ends with OK or the number of problems.
set -uo pipefail
kit="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=../agent-docs/lib.sh
source "$kit/agent-docs/lib.sh"
wf_load "$kit"
ws="$WORKSPACE_ROOT"
problems=0
ok()   { echo "  ok    $*"; }
bad()  { echo "  FAIL  $*"; problems=$((problems + 1)); }
warn() { echo "  warn  $*"; }

echo "Tools"
for t in git jq; do command -v "$t" >/dev/null && ok "$t" || bad "$t not on PATH"; done
cli=$([[ "$FORGE" == gitlab ]] && echo glab || echo gh)
command -v "$cli" >/dev/null && ok "$cli" || warn "$cli not on PATH (mr-status.sh will not work)"

echo "Files"
files=("$ws/AGENTS.md" "$ws/agent-docs/workflow.env" "$ws/agent-docs/lib.sh"
       "$ws/agent-docs/git-hooks/commit-msg" "$ws/agent-docs/scripts/mr-status.sh" "$ws/agent-docs/scripts/worktree-audit.sh")
for a in implementer repo-scout reviewer; do files+=("$ws/.claude/agents/$a.md"); done
for s in ticket mr-babysit explain-the-number worktree-cleanup; do files+=("$ws/.claude/skills/$s/SKILL.md"); done
for f in "${files[@]}"; do [[ -f "$f" ]] && ok "${f#"$ws"/}" || bad "missing ${f#"$ws"/}"; done
cmp -s "$kit/workflow.env" "$ws/agent-docs/workflow.env" || warn "agent-docs/workflow.env differs from the kit's workflow.env"

echo "Unfinished content"
left=$(grep -rlE '\{\{[A-Z_]+\}\}|AGENT:FILL' "$ws/AGENTS.md" "$ws/.claude/agents" "$ws/.claude/skills" 2>/dev/null)
[[ -z "$left" ]] && ok "no placeholders or AGENT:FILL blocks" || { while read -r f; do bad "unfilled: ${f#"$ws"/}"; done <<<"$left"; }
pending=$(find "$ws" -maxdepth 4 -name '*.new' -path '*' \( -path "$ws/AGENTS.md.new" -o -path "$ws/.claude/*" -o -path "$ws/agent-docs/*" \) 2>/dev/null)
[[ -z "$pending" ]] && ok "no .new files waiting" || { while read -r f; do bad "merge and delete: ${f#"$ws"/}"; done <<<"$pending"; }

echo "Repos"
while IFS=$'\t' read -r path _alias _proj; do
  dir="$ws/$path"
  git -C "$dir" rev-parse --git-dir >/dev/null 2>&1 || { bad "$path is not a git repo"; continue; }
  hook="$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir)/hooks/commit-msg"
  [[ "$(readlink -f "$hook" 2>/dev/null)" == "$(readlink -f "$ws/agent-docs/git-hooks/commit-msg")" ]] \
    && ok "$path hook" || bad "$path hook not linked (run agent-docs/git-hooks/install-hooks.sh)"
  [[ "$(git -C "$dir" config branch.autoSetupMerge)" == false ]] && ok "$path autoSetupMerge=false" || bad "$path autoSetupMerge not false"
  git -C "$dir" rev-parse -q --verify "origin/$DEFAULT_BRANCH" >/dev/null \
    && ok "$path origin/$DEFAULT_BRANCH" || warn "$path has no origin/$DEFAULT_BRANCH (fetch, or check DEFAULT_BRANCH)"
done < <(wf_repos)

echo "Memory"
slug=$(printf '%s' "$ws" | sed 's/[^A-Za-z0-9]/-/g')
mem="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects/$slug/memory"
[[ -f "$mem/MEMORY.md" ]] && ok "$mem/MEMORY.md" || warn "no memory index yet at $mem"

echo
if (( problems == 0 )); then echo "OK"; else echo "$problems problem(s)"; exit 1; fi
