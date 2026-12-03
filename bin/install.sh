#!/usr/bin/env bash
# Installs the rendered kit into WORKSPACE_ROOT. Dry run by default.
#   bin/install.sh                    show the plan
#   bin/install.sh --apply            write files, install git hooks, seed memory
#   bin/install.sh --apply --user-settings   also turn off the co-author trailer in ~/.claude/settings.json
# A target that exists and differs is never overwritten: the new version goes to <target>.new.
set -euo pipefail
kit="$(cd "$(dirname "$0")/.." && pwd)"
apply=0 user_settings=0
for a in "$@"; do
  case "$a" in
    --apply) apply=1 ;;
    --user-settings) user_settings=1 ;;
    *) echo "unknown option: $a" >&2; exit 2 ;;
  esac
done

"$kit/bin/render.sh" >/dev/null
# shellcheck source=../agent-docs/lib.sh
source "$kit/agent-docs/lib.sh"
wf_load "$kit"
ws="$WORKSPACE_ROOT"
claude_home="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
# Claude Code names a project's folder after its path with every non-alphanumeric character as '-'.
slug=$(printf '%s' "$ws" | sed 's/[^A-Za-z0-9]/-/g')
mem="$claude_home/projects/$slug/memory"

new_files=()
place() {
  local src="$1" dst="$2" mode="${3:-644}"
  if [[ ! -e "$dst" ]]; then
    echo "  create  $dst"
    (( apply )) && { mkdir -p "$(dirname "$dst")"; install -m "$mode" "$src" "$dst"; }
  elif cmp -s "$src" "$dst"; then
    echo "  same    $dst"
  else
    echo "  DIFFERS $dst  -> writing $dst.new"
    new_files+=("$dst.new")
    (( apply )) && install -m "$mode" "$src" "$dst.new"
  fi
  return 0
}

echo "Workspace: $ws"
echo "Files:"
place "$kit/build/AGENTS.md" "$ws/AGENTS.md"
if [[ ! -e "$ws/CLAUDE.md" ]]; then
  echo "  create  $ws/CLAUDE.md (imports AGENTS.md)"
  (( apply )) && printf '@AGENTS.md\n' >"$ws/CLAUDE.md"
fi
for f in "$kit"/build/agents/*.md; do place "$f" "$ws/.claude/agents/$(basename "$f")"; done
while IFS= read -r -d '' f; do
  place "$f" "$ws/.claude/skills/${f#"$kit/build/skills/"}"
done < <(find "$kit/build/skills" -type f -print0)
place "$kit/workflow.env" "$ws/agent-docs/workflow.env"
place "$kit/agent-docs/lib.sh" "$ws/agent-docs/lib.sh"
place "$kit/agent-docs/git-hooks/commit-msg" "$ws/agent-docs/git-hooks/commit-msg" 755
place "$kit/agent-docs/git-hooks/install-hooks.sh" "$ws/agent-docs/git-hooks/install-hooks.sh" 755
place "$kit/agent-docs/scripts/mr-status.sh" "$ws/agent-docs/scripts/mr-status.sh" 755
place "$kit/agent-docs/scripts/worktree-audit.sh" "$ws/agent-docs/scripts/worktree-audit.sh" 755

echo "Git hooks and branch.autoSetupMerge=false in:"
wf_repos | cut -f1 | sed 's/^/  /'
(( apply )) && "$ws/agent-docs/git-hooks/install-hooks.sh"

echo "Memory seeds in $mem:"
for f in "$kit"/memory-seed/*.md; do
  name=$(basename "$f")
  [[ "$name" == MEMORY.md ]] && continue
  if [[ -e "$mem/$name" ]]; then
    echo "  exists  $name"
    continue
  fi
  echo "  create  $name"
  if (( apply )); then
    mkdir -p "$mem"
    install -m 644 "$f" "$mem/$name"
    grep -F "($name)" "$kit/memory-seed/MEMORY.md" >>"$mem/MEMORY.md" || true
  fi
done

if (( user_settings )); then
  settings="$claude_home/settings.json"
  echo "User settings: attribution off in $settings"
  if (( apply )); then
    [[ -f "$settings" ]] || echo '{}' >"$settings"
    cp "$settings" "$settings.bak-workflow"
    jq -s '.[0] * .[1]' "$settings.bak-workflow" "$kit/settings/user-settings.json" >"$settings"
    echo "  backup: $settings.bak-workflow"
  fi
fi

echo
if (( ${#new_files[@]} )); then
  echo "Merge these by hand or let the agent do it (BOOTSTRAP.md step 5):"
  printf '  %s\n' "${new_files[@]}"
fi
if (( apply )); then
  echo "Done. Next: fill the AGENT:FILL blocks in $ws/AGENTS.md, then run bin/doctor.sh."
else
  echo "Dry run. Rerun with --apply to write."
fi
