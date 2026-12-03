#!/usr/bin/env bash
# Removes what install.sh put into WORKSPACE_ROOT. Dry run by default.
#
# Usage:
#   bin/uninstall.sh            show the plan, change nothing
#   bin/uninstall.sh --apply    do it
#   bin/uninstall.sh --help
#
# Only files that are still identical to what the kit installs are removed. Anything you or the
# agent edited (a filled-in AGENTS.md, a tuned skill) is kept and listed. Git hooks are unlinked
# and a hook that was there before is put back. branch.autoSetupMerge is unset. Memory seeds that
# were not edited are removed; MEMORY.md and ~/.claude/settings.json are left alone (restore
# settings from the newest settings.json.bak-workflow-* backup if you want the trailer back).
set -euo pipefail
kit="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
apply=0
for a in "$@"; do
  case "$a" in
    --apply) apply=1 ;;
    -h|--help) sed -n '2,/^set /p' "${BASH_SOURCE[0]}" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $a (try --help)" >&2; exit 2 ;;
  esac
done

# shellcheck source=../lib/lib.sh
source "$kit/lib/lib.sh"
wf_load "$kit"
"$kit/bin/render.sh" >/dev/null
ws="$WORKSPACE_ROOT"
docs="$ws/agent-docs"
mem="$(wf_memory_dir "$ws")"
kept=()

remove_if_same() {
  local src="$1" dst="$2"
  if [[ ! -e "$dst" ]]; then return 0; fi
  if cmp -s "$src" "$dst"; then
    echo "  remove  $dst"
    if (( apply )); then rm -f "$dst"; fi
  else
    echo "  KEEP    $dst (modified)"
    kept+=("$dst")
  fi
}

echo "Workspace: $ws"
echo "Files:"
remove_if_same "$kit/build/AGENTS.md" "$ws/AGENTS.md"
for f in "$kit"/build/agents/*.md; do remove_if_same "$f" "$ws/.claude/agents/$(basename "$f")"; done
while IFS= read -r -d '' f; do
  remove_if_same "$f" "$ws/.claude/skills/${f#"$kit/build/skills/"}"
done < <(find "$kit/build/skills" -type f -print0)
remove_if_same "$kit/workflow.env" "$docs/workflow.env"
remove_if_same "$kit/lib/lib.sh" "$docs/lib/lib.sh"
remove_if_same "$kit/hooks/commit-msg" "$docs/hooks/commit-msg"
remove_if_same "$kit/hooks/install-hooks.sh" "$docs/hooks/install-hooks.sh"
remove_if_same "$kit/scripts/mr-status.sh" "$docs/scripts/mr-status.sh"
remove_if_same "$kit/scripts/worktree-audit.sh" "$docs/scripts/worktree-audit.sh"
if [[ -f "$ws/CLAUDE.md" && "$(cat "$ws/CLAUDE.md")" == "@AGENTS.md" && ! -e "$ws/AGENTS.md" ]]; then
  echo "  remove  $ws/CLAUDE.md"
  if (( apply )); then rm -f "$ws/CLAUDE.md"; fi
fi

echo "Git hooks:"
while IFS=$'\t' read -r path _alias _proj; do
  dir="$ws/$path"
  git -C "$dir" rev-parse --git-dir >/dev/null 2>&1 || { echo "  skipped (not a git repo): $path"; continue; }
  target="$(wf_hooks_dir "$dir")/commit-msg"
  if [[ -L "$target" && "$(readlink -f "$target")" == "$(readlink -f "$docs/hooks/commit-msg" 2>/dev/null)" ]]; then
    echo "  unlink  $path"
    if (( apply )); then
      rm -f "$target"
      if [[ -e "$target.before-workflow" ]]; then
        mv "$target.before-workflow" "$target"
        echo "  restored previous hook in $path"
      fi
    fi
  else
    echo "  none    $path (workspace hook not linked)"
  fi
  if [[ "$(git -C "$dir" config branch.autoSetupMerge || true)" == false ]]; then
    echo "  unset   $path branch.autoSetupMerge"
    if (( apply )); then git -C "$dir" config --unset branch.autoSetupMerge; fi
  fi
done < <(wf_repos)

echo "Memory seeds in $mem:"
for f in "$kit"/memory-seeds/*.md; do
  name=$(basename "$f")
  [[ "$name" == MEMORY.md ]] && continue
  if [[ -e "$mem/$name" ]]; then remove_if_same "$f" "$mem/$name"; fi
done

if (( apply )); then
  for d in "$docs/hooks" "$docs/lib" "$docs/scripts" "$docs" \
           "$ws/.claude/agents" "$ws/.claude/skills"/*/ "$ws/.claude/skills"; do
    rmdir "$d" 2>/dev/null || true
  done
fi

echo
if (( ${#kept[@]} )); then
  echo "Kept (edited by you or the agent), delete by hand if you want them gone:"
  printf '  %s\n' "${kept[@]}"
fi
if (( apply )); then echo "Done."; else echo "Dry run. Rerun with --apply to remove."; fi
