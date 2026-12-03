#!/usr/bin/env bash
# Installs the rendered kit into WORKSPACE_ROOT for the agents in AGENT_TARGETS. Dry run by default.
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
build="$kit/build/workspace"
settings="$claude_home/settings.json"

# --user-settings edits a JSON file with jq. Refuse a file jq cannot parse (comments, trailing
# commas) before anything is written, instead of failing halfway.
if (( user_settings )) && wf_has_target claude && [[ -e "$settings" ]] && ! jq -e 'type == "object"' "$settings" >/dev/null 2>&1; then
  echo "install: $settings is not a plain JSON object (comments or trailing commas?), so --user-settings cannot edit it." >&2
  echo "  Nothing was written. Fix the file, or set \"attribution\": {\"commit\": \"\", \"pr\": \"\"} by hand and rerun without --user-settings." >&2
  exit 1
fi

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

# seed_memory <dir>: copy memory seeds that do not exist yet, plus their index lines.
seed_memory() {
  local mem="$1" f name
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
}

echo "Workspace: $ws"
echo "Agent targets: $AGENT_TARGETS"
echo "Files:"
while IFS= read -r -d '' f; do
  rel="${f#"$build/"}"
  mode=644
  [[ "$rel" == agent-docs/hooks/* || "$rel" == agent-docs/scripts/* ]] && mode=755
  place "$f" "$ws/$rel" "$mode"
done < <(find "$build" -type f -print0 | sort -z)
if wf_has_target claude && [[ ! -e "$ws/CLAUDE.md" ]]; then
  echo "  create  $ws/CLAUDE.md (imports AGENTS.md)"
  if (( apply )); then printf '@AGENTS.md\n' >"$ws/CLAUDE.md"; fi
fi

echo "Git hooks and branch.autoSetupMerge=false in:"
wf_repos | cut -f1 | sed 's/^/  /'
if (( apply )); then "$ws/agent-docs/hooks/install-hooks.sh"; fi

if wf_has_target claude; then seed_memory "$(wf_memory_dir "$ws")"; fi
if [[ "$AGENT_TARGETS" != claude ]]; then seed_memory "$ws/agent-docs/memory"; fi

if (( user_settings )) && ! wf_has_target claude; then
  echo "User settings: skipped, --user-settings only applies to Claude Code (not in AGENT_TARGETS)"
  user_settings=0
fi
if (( user_settings )); then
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
      tmp_settings="$(mktemp "$settings.tmp.XXXXXX")"
      cp -p "$settings" "$tmp_settings"   # keeps the file mode; the content is replaced below
      if jq -s '.[0] * .[1]' "$backup" "$kit/settings/user-settings.json" >"$tmp_settings" && jq -e 'type == "object"' "$tmp_settings" >/dev/null; then
        mv "$tmp_settings" "$settings"
        echo "  backup: $backup"
      else
        rm -f "$tmp_settings" "$backup"
        echo "install: could not merge the attribution keys into $settings; it was left unchanged" >&2
        exit 1
      fi
    fi
  fi
fi

if wf_has_target hermes; then
  echo
  echo "Hermes Agent: the kit never edits your ~/.hermes config. Skills are in $ws/.hermes/skills."
  echo "  Start hermes from $ws (it reads AGENTS.md from the working directory)."
  echo "  Hermes loads project skills only from a git checkout you trusted: if $ws is one, run"
  echo "    hermes skills trust $ws"
  echo "  Otherwise (the usual case: the workspace folder is not a repo) add this to ~/.hermes/config.yaml yourself:"
  echo "    skills:"
  echo "      external_dirs:"
  echo "        - $ws/.hermes/skills"
  echo "  Hermes refuses an AGENTS.md that still has an AGENT:FILL comment with words like \"system\" in it,"
  echo "  so fill the blocks (docs/BOOTSTRAP.md step 5) before the first Hermes session."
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
