#!/usr/bin/env bash
# Links the commit-msg hook into every repo in REPOS and sets branch.autoSetupMerge=false,
# so a branch cut from origin/<default> never tracks it. Worktrees share their main repo's
# hooks and config, so only main checkouts need it. Safe to rerun.
set -euo pipefail
here="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# shellcheck source=../lib.sh
source "$here/../lib.sh"
wf_load "$here/.."

hook="$here/commit-msg"
chmod +x "$hook"

while IFS=$'\t' read -r path _alias _proj; do
  dir="$WORKSPACE_ROOT/$path"
  if ! git -C "$dir" rev-parse --git-dir >/dev/null 2>&1; then
    echo "skipped (not a git repo): $path" >&2
    continue
  fi
  hooks_dir="$(git -C "$dir" rev-parse --git-common-dir)/hooks"
  [[ "$hooks_dir" = /* ]] || hooks_dir="$dir/$hooks_dir"
  existing="$hooks_dir/commit-msg"
  if [[ -e "$existing" && ! -L "$existing" ]]; then
    mv "$existing" "$existing.before-workflow"
    echo "kept old hook as $existing.before-workflow"
  fi
  ln -sf "$hook" "$existing"
  git -C "$dir" config branch.autoSetupMerge false
  echo "installed: $path"
done < <(wf_repos)
