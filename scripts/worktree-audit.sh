#!/usr/bin/env bash
# Read-only audit of every git worktree of the repos in REPOS. Prunes nothing.
# Verdict per worktree:
#   SAFE    branch merged into origin/<default> (ancestor or every commit patch-equivalent), no modified
#           files, and every untracked file is byte-identical to its origin/<default> version
#   REVIEW  merged, but has untracked files not on origin/<default>; look at them before pruning
#   KEEP    unmerged commits or modified tracked files, or `git cherry` failed for this worktree
#           (when in doubt, keep). A squash-merged branch also shows as KEEP: `git cherry` cannot
#           match a squash commit to its branch commits. That is expected.
#   UNKNOWN origin/<default> does not exist in the repo (wrong DEFAULT_BRANCH, or never fetched), so
#           nothing can be compared. Every non-main worktree of that repo gets UNKNOWN, never SAFE.
#           Fetch, or check DEFAULT_BRANCH in workflow.env, and run the audit again.
#   MAIN    the main checkout, never pruned
# Usage: worktree-audit.sh [--help]
set -uo pipefail
here="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# shellcheck source=../lib/lib.sh
source "$here/../lib/lib.sh"
case "${1:-}" in -h|--help) sed -n '2,/^set /p' "${BASH_SOURCE[0]}" | sed '$d; s/^# \{0,1\}//'; exit 0 ;; esac
wf_load "$here/.."
base="origin/$DEFAULT_BRANCH"

printf '%-7s %-45s %-36s %-10s %6s %5s %5s %s\n' VERDICT WORKTREE BRANCH LAST_COMMIT AHEAD MOD UNTR SIZE
while IFS=$'\t' read -r repo _alias _proj; do
  main="$WORKSPACE_ROOT/$repo"
  git -C "$main" rev-parse --git-dir >/dev/null 2>&1 || { echo "skipped (not a git repo): $repo" >&2; continue; }
  base_ok=1
  if ! git -C "$main" rev-parse -q --verify "$base^{commit}" >/dev/null 2>&1; then
    base_ok=0
    echo "UNKNOWN: $repo has no $base (fetch, or check DEFAULT_BRANCH in workflow.env); its worktrees cannot be judged" >&2
  fi
  git -C "$main" worktree list --porcelain | awk '/^worktree /{p=substr($0,10)} /^branch /{print p "\t" substr($0,19)} /^detached/{print p "\t(detached)"}' |
  while IFS=$'\t' read -r path branch; do
    [[ -d "$path" ]] || { printf '%-7s %s (missing on disk: git worktree prune)\n' STALE "$path"; continue; }
    mod=$(git -C "$path" status --porcelain 2>/dev/null | grep -vc '^??')
    # Untracked files byte-identical to the default branch landed through another branch; only the rest count.
    untr=0
    while IFS= read -r f; do
      [[ "$(git -C "$path" rev-parse -q "$base:$f" 2>/dev/null)" == "$(git -C "$path" hash-object "$f")" ]] || untr=$((untr + 1))
    done < <(git -C "$path" status --porcelain -uall 2>/dev/null | sed -n 's/^?? //p')
    last=$(git -C "$path" log -1 --format=%cs 2>/dev/null)
    cherry_ok=1
    if cherry=$(git -C "$path" cherry "$base" HEAD 2>/dev/null); then
      ahead=$(grep -c '^+' <<<"$cherry" || true)
    else
      cherry_ok=0; ahead='?'
    fi
    size=$(du -sh "$path" 2>/dev/null | cut -f1)
    if [[ "$path" == "$main" ]]; then verdict=MAIN
    elif (( ! base_ok )); then verdict=UNKNOWN
    elif (( ! cherry_ok )) || (( ahead > 0 || mod > 0 )); then verdict=KEEP
    elif (( untr > 0 )); then verdict=REVIEW
    else verdict=SAFE; fi
    printf '%-7s %-45s %-36s %-10s %6s %5s %5s %s\n' "$verdict" "${path#"$WORKSPACE_ROOT"/}" "$branch" "$last" "$ahead" "$mod" "$untr" "$size"
  done
done < <(wf_repos)
echo
echo "Prune a SAFE worktree with: git -C <main repo> worktree remove <path>   (ask the user first)"
