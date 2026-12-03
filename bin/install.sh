#!/usr/bin/env bash
# Installs the rendered kit into WORKSPACE_ROOT. Dry run by default.
#
# Usage:
#   bin/install.sh                           show the plan, change nothing
#   bin/install.sh --apply                   write files, install git hooks, seed memory
#   bin/install.sh --apply --user-settings   also turn off the co-author trailer in ~/.claude/settings.json
#   bin/install.sh --help
#
# A target that exists and differs is never overwritten: the new version goes to <target>.new.
# --user-settings keeps a timestamped backup of settings.json and is a no-op when already applied.
set -euo pipefail
kit="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
apply=0 user_settings=0
for a in "$@"; do
  case "$a" in
    --apply) apply=1 ;;
    --user-settings) user_settings=1 ;;
    -h|--help) sed -n '2,/^set /p' "${BASH_SOURCE[0]}" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $a (try --help)" >&2; exit 2 ;;
  esac
done

# shellcheck source=../lib/lib.sh
source "$kit/lib/lib.sh"
wf_load "$kit"
"$kit/bin/render.sh" >/dev/null
ws="$WORKSPACE_ROOT"
claude_home="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
mem="$(wf_memory_dir "$ws")"
docs="$ws/agent-docs"

new_files=()
place() {
  local src="$1" dst="$2" mode="${3:-644}"
  if [[ ! -e "$dst" ]]; then
    echo "  create  $dst"
    if (( apply )); then mkdir -p "$(dirname "$dst")"; install -m "$mode" "$src" "$dst"; fi
  elif cmp -s "$src" "$dst"; then
    echo "  same    $dst"
  else
    echo "  DIFFERS $dst  -> writing $dst.new"
    new_files+=("$dst.new")
    if (( apply )); then install -m "$mode" "$src" "$dst.new"; fi
  fi
  return 0
}

echo "Workspace: $ws"
echo "Files:"
place "$kit/build/AGENTS.md" "$ws/AGENTS.md"
if [[ ! -e "$ws/CLAUDE.md" ]]; then
  echo "  create  $ws/CLAUDE.md (imports AGENTS.md)"
  if (( apply )); then printf '@AGENTS.md\n' >"$ws/CLAUDE.md"; fi
fi
for f in "$kit"/build/agents/*.md; do place "$f" "$ws/.claude/agents/$(basename "$f")"; done
while IFS= read -r -d '' f; do
  place "$f" "$ws/.claude/skills/${f#"$kit/build/skills/"}"
done < <(find "$kit/build/skills" -type f -print0)
place "$kit/workflow.env" "$docs/workflow.env"
place "$kit/lib/lib.sh" "$docs/lib/lib.sh"
place "$kit/hooks/commit-msg" "$docs/hooks/commit-msg" 755
place "$kit/hooks/install-hooks.sh" "$docs/hooks/install-hooks.sh" 755
place "$kit/scripts/mr-status.sh" "$docs/scripts/mr-status.sh" 755
place "$kit/scripts/worktree-audit.sh" "$docs/scripts/worktree-audit.sh" 755

echo "Git hooks and branch.autoSetupMerge=false in:"
wf_repos | cut -f1 | sed 's/^/  /'
if (( apply )); then "$docs/hooks/install-hooks.sh"; fi

echo "Memory seeds in $mem:"
for f in "$kit"/memory-seeds/*.md; do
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
    grep -F "($name)" "$kit/memory-seeds/MEMORY.md" >>"$mem/MEMORY.md" || true
  fi
done

if (( user_settings )); then
  settings="$claude_home/settings.json"
  if [[ -f "$settings" ]] && jq -e '.attribution.commit == "" and .attribution.pr == ""' "$settings" >/dev/null 2>&1; then
    echo "User settings: attribution already off in $settings"
  else
    echo "User settings: attribution off in $settings"
    if (( apply )); then
      mkdir -p "$claude_home"
      [[ -f "$settings" ]] || echo '{}' >"$settings"
      backup="$settings.bak-workflow-$(date +%Y%m%d-%H%M%S)"
      n=1
      while [[ -e "$backup" ]]; do backup="$settings.bak-workflow-$(date +%Y%m%d-%H%M%S)-$n"; n=$((n + 1)); done
      cp -p "$settings" "$backup"
      jq -s '.[0] * .[1]' "$backup" "$kit/settings/user-settings.json" >"$settings.tmp" && mv "$settings.tmp" "$settings"
      echo "  backup: $backup"
    fi
  fi
fi

echo
if (( ${#new_files[@]} )); then
  echo "Merge these by hand or let the agent do it (docs/BOOTSTRAP.md step 5):"
  printf '  %s\n' "${new_files[@]}"
fi
if (( apply )); then
  echo "Done. Next: fill the AGENT:FILL blocks in $ws/AGENTS.md, then run bin/doctor.sh."
else
  echo "Dry run. Rerun with --apply to write."
fi
