#!/usr/bin/env bash
# Links the commit-msg hook into every repo in REPOS and sets branch.autoSetupMerge=false,
# so a branch cut from origin/<default> never tracks it. Safe to rerun.
#
# Respects core.hooksPath and the shared hooks dir of worktrees (only main checkouts need this).
# Exception: a core.hooksPath that comes from your global or system git config and points outside
# the repo is a directory shared by every repo on the machine. The hook is NOT linked there (it
# would run for unrelated repos). Set a repo-local hooksPath, or call the workspace hook from yours.
# A stale link to the workspace hook (the workspace was moved) is replaced; rerun this script
# after moving a workspace.
# A hook that is already there is kept as commit-msg.before-workflow and runs after ours, so
# nothing is lost. A hooks folder inside the working tree (core.hooksPath = .githooks, .husky/_)
# is left alone with a warning, tracked or not: a link there would show up as an untracked file
# and could be committed. Call the workspace hook from yours instead.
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
  if foreign="$(wf_foreign_hooks_path "$dir")"; then
    echo "skipped hook: $path: core.hooksPath comes from ${foreign%% *} git config and points to ${foreign#* }, shared outside this repo." >&2
    echo "  set a repo-local hooksPath (git -C $dir config core.hooksPath <dir>) and rerun, or call $hook from your own hook" >&2
    wf_set_auto_setup_merge "$dir"
    continue
  fi
  if intree="$(wf_worktree_hooks_path "$dir")"; then
    echo "skipped hook: $path: core.hooksPath points into the working tree ($intree). A link there would show up as an untracked file and could be committed." >&2
    echo "  call $hook from your own hook there (for example from .githooks/commit-msg or .husky/commit-msg)" >&2
    wf_set_auto_setup_merge "$dir"
    continue
  fi
  hooks_dir="$(wf_hooks_dir "$dir")"
  mkdir -p "$hooks_dir"
  target="$hooks_dir/commit-msg"
  if [[ -L "$target" && "$(readlink -f "$target")" == "$(readlink -f "$hook")" ]]; then
    : # already ours
  elif [[ -L "$target" && ! -e "$target" && "$(readlink "$target")" == */agent-docs/hooks/commit-msg ]]; then
    # Dangling link to a workspace hook that is gone (workspace moved or reinstalled elsewhere).
    stale="$(readlink "$target")"
    ln -sfn "$hook" "$target"
    echo "relinked stale workspace hook in $path (it pointed to missing $stale)"
  elif [[ -e "$target" || -L "$target" ]]; then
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
  wf_set_auto_setup_merge "$dir"
  echo "installed: $path"
done < <(wf_repos)
