#!/usr/bin/env bash
# Links the commit-msg hook into every repo in REPOS and sets branch.autoSetupMerge=false,
# so a branch cut from origin/<default> never tracks it. Safe to rerun.
#
# Respects core.hooksPath and the shared hooks dir of worktrees (only main checkouts need this).
# A hook that is already there is kept as commit-msg.before-workflow and runs after ours, so
# nothing is lost. A hook that is tracked by git (husky and friends) is left alone with a warning:
# call the workspace hook from yours instead.
#
# Usage: install-hooks.sh [--help]
set -euo pipefail
here="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# shellcheck source=../lib/lib.sh
source "$here/../lib/lib.sh"

case "${1:-}" in
  -h|--help) sed -n '2,/^set /p' "${BASH_SOURCE[0]}" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
  "") ;;
  *) echo "unknown option: $1" >&2; exit 2 ;;
esac

wf_load "$here/.."

hook="$here/commit-msg"
chmod +x "$hook"

while IFS=$'\t' read -r path _alias _proj; do
  dir="$WORKSPACE_ROOT/$path"
  if ! git -C "$dir" rev-parse --git-dir >/dev/null 2>&1; then
    echo "skipped (not a git repo): $path" >&2
    continue
  fi
  hooks_dir="$(wf_hooks_dir "$dir")"
  mkdir -p "$hooks_dir"
  target="$hooks_dir/commit-msg"
  if [[ -L "$target" && "$(readlink -f "$target")" == "$(readlink -f "$hook")" ]]; then
    : # already ours
  elif [[ -e "$target" || -L "$target" ]]; then
    if git -C "$dir" ls-files --error-unmatch "$target" >/dev/null 2>&1; then
      echo "skipped: $path has a commit-msg hook tracked by git ($target); call $hook from it" >&2
      continue
    fi
    if [[ -e "$target.before-workflow" ]]; then
      echo "skipped: $target.before-workflow already exists; resolve by hand" >&2
      continue
    fi
    mv "$target" "$target.before-workflow"
    echo "kept old hook as $target.before-workflow (it runs after the workspace checks)"
    ln -s "$hook" "$target"
  else
    ln -s "$hook" "$target"
  fi
  git -C "$dir" config branch.autoSetupMerge false
  echo "installed: $path"
done < <(wf_repos)
