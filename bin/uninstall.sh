#!/usr/bin/env bash
# Removes what install.sh put into WORKSPACE_ROOT, for every agent target the kit knows (not only
# the ones in AGENT_TARGETS, so switching targets leaves nothing behind). Dry run by default.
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
# AGENTS.md has one of three shapes (Claude only, others only, Claude plus others); collect each.
variants="$(mktemp -d)"
trap 'rm -rf "$variants"' EXIT
for v in claude codex claude,codex; do
  "$kit/bin/render.sh" --targets "$v" >/dev/null
  cp "$kit/build/workspace/AGENTS.md" "$variants/AGENTS.$v.md"
done
"$kit/bin/render.sh" --targets "$WF_ALL_TARGETS" >/dev/null
ws="$WORKSPACE_ROOT"
docs="$ws/agent-docs"
build="$kit/build/workspace"
kept=()
removed_dirs=()

remove_if_same() {
  local src="$1" dst="$2"
  if [[ ! -e "$dst" ]]; then return 0; fi
  if cmp -s "$src" "$dst"; then
    echo "  remove  $dst"
    removed_dirs+=("$(dirname "$dst")")
    if (( apply )); then rm -f "$dst"; fi
  else
    echo "  KEEP    $dst (modified)"
    kept+=("$dst")
  fi
}

echo "Workspace: $ws"
echo "Files:"
while IFS= read -r -d '' f; do
  rel="${f#"$build/"}"
  # The hook symlinks point at agent-docs/hooks/commit-msg; unlink them first (below).
  [[ "$rel" == agent-docs/hooks/commit-msg || "$rel" == AGENTS.md ]] && continue
  remove_if_same "$f" "$ws/$rel"
done < <(find "$build" -type f -print0 | sort -z)
agents_gone=1
if [[ -e "$ws/AGENTS.md" ]]; then
  agents_gone=0
  for v in "$variants"/AGENTS.*.md; do
    if cmp -s "$v" "$ws/AGENTS.md"; then agents_gone=1; remove_if_same "$v" "$ws/AGENTS.md"; break; fi
  done
  (( agents_gone )) || remove_if_same "$build/AGENTS.md" "$ws/AGENTS.md"
fi
if [[ -f "$ws/CLAUDE.md" && "$(cat "$ws/CLAUDE.md")" == "@AGENTS.md" ]] && (( agents_gone )); then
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

remove_if_same "$build/agent-docs/hooks/commit-msg" "$docs/hooks/commit-msg"

for mem in "$(wf_memory_dir "$ws")" "$docs/memory"; do
  [[ -d "$mem" ]] || continue
  echo "Memory seeds in $mem:"
  for f in "$kit"/memory-seeds/*.md; do
    name=$(basename "$f")
    [[ "$name" == MEMORY.md ]] && continue
    remove_if_same "$f" "$mem/$name"
  done
  # The index goes too, but only if it still holds exactly the seed lines install.sh wrote.
  index="$variants/MEMORY.$(basename "$(dirname "$mem")").md"
  for f in "$kit"/memory-seeds/*.md; do
    name=$(basename "$f")
    [[ "$name" == MEMORY.md ]] && continue
    grep -F "($name)" "$kit/memory-seeds/MEMORY.md" || true
  done >"$index"
  remove_if_same "$index" "$mem/MEMORY.md"
done

# Remove directories the removed files leave empty, deepest first, never WORKSPACE_ROOT itself.
if (( apply )); then
  printf '%s\n' "${removed_dirs[@]}" | sort -u | while IFS= read -r d; do
    while [[ "$d" == "$ws"/* ]] && rmdir "$d" 2>/dev/null; do d="$(dirname "$d")"; done
  done
fi

echo
if (( ${#kept[@]} )); then
  echo "Kept (edited by you or the agent), delete by hand if you want them gone:"
  printf '  %s\n' "${kept[@]}"
fi
if (( apply )); then echo "Done."; else echo "Dry run. Rerun with --apply to remove."; fi
