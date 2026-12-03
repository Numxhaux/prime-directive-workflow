#!/usr/bin/env bash
# Loads the generated files in the real agent CLIs and checks that each one discovers them.
# Uses each CLI's own introspection, so no login or model call is needed:
#   grok --trust inspect --json          Grok Build
#   codex debug prompt-input             OpenAI Codex CLI (project marked trusted in a fake CODEX_HOME)
#   opencode debug skill / debug agent   opencode
# A CLI that is not on PATH is skipped, unless REQUIRE_AGENT_CLIS=1 (CI sets it).
# Touches nothing outside a temp dir. Usage: tests/agents-load.sh
set -uo pipefail
src="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/home/.config" XDG_DATA_HOME="$tmp/home/.local/share"
export XDG_CACHE_HOME="$tmp/home/.cache" XDG_STATE_HOME="$tmp/home/.local/state"
unset CLAUDE_CONFIG_DIR CODEX_HOME GROK_HOME
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
mkdir -p "$HOME"

pass=0 fail=0 skip=0
check() { local desc="$1"; shift; if "$@" >/dev/null 2>&1; then pass=$((pass + 1)); echo "  ok    $desc"; else fail=$((fail + 1)); echo "  FAIL  $desc"; fi; }
has() { grep -qF -- "$1" <<<"$2"; }
need() { # need <cli>: true when present; counts a skip or a failure otherwise
  command -v "$1" >/dev/null && return 0
  if [[ "${REQUIRE_AGENT_CLIS:-0}" == 1 ]]; then fail=$((fail + 1)); echo "  FAIL  $1 not on PATH"; else skip=$((skip + 1)); echo "  skip  $1 not on PATH"; fi
  return 1
}

kit="$tmp/kit"
mkdir -p "$kit"
(cd "$src" && tar --exclude=.git --exclude=build --exclude=workflow.env -cf - .) | tar -xf - -C "$kit"
ws="$tmp/ws"
mkdir -p "$ws"
for r in backend web; do git -C "$ws" init -q -b main "$r"; done
cp "$kit/workflow.env.example" "$kit/workflow.env"
sed -i "s#^WORKSPACE_ROOT=.*#WORKSPACE_ROOT=\"$ws\"#; s#^AGENT_TARGETS=.*#AGENT_TARGETS=\"claude,codex,opencode,grok\"#" "$kit/workflow.env"
"$kit/bin/install.sh" --apply >/dev/null || { echo "install failed"; exit 1; }
cd "$ws" || exit 1

skills=(explain-the-number mr-babysit ticket worktree-cleanup)
agents=(implementer repo-scout reviewer)

echo "Grok Build"
if need grok; then
  echo "  $(grok --version 2>&1 | head -1)"
  j="$(grok --trust inspect --json 2>/dev/null)"
  check "AGENTS.md loaded" has "$ws/AGENTS.md" "$(jq -r '.projectInstructions[]?.path' <<<"$j")"
  for s in "${skills[@]}"; do
    check "skill $s from .grok/skills" has "$ws/.grok/skills/$s/SKILL.md" "$(jq -r '.skills[]?.source.path' <<<"$j")"
  done
  for a in "${agents[@]}"; do
    check "agent $a from .grok/agents" has "$ws/.grok/agents/$a.md" "$(jq -r '.agents[]?.source.path // empty' <<<"$j")"
  done
fi

echo "OpenAI Codex CLI"
if need codex; then
  echo "  $(codex --version 2>&1 | grep -v WARNING | head -1)"
  mkdir -p "$HOME/.codex"
  printf '[projects."%s"]\ntrust_level = "trusted"\n' "$ws" >"$HOME/.codex/config.toml"
  p="$(codex debug prompt-input 2>/dev/null)"
  check "AGENTS.md loaded" has "My Product — multi-repo workspace" "$p"
  for s in "${skills[@]}"; do
    check "skill $s from .agents/skills" has "- $s: " "$(jq -r '.. | strings' <<<"$p" 2>/dev/null)"
  done
  for a in "${agents[@]}"; do
    check "custom agent $a from .codex/agents" has "$a: {" "$(jq -r '.. | strings' <<<"$p" 2>/dev/null)"
  done
fi

echo "opencode"
if need opencode; then
  echo "  opencode $(opencode --version 2>&1 | head -1)"
  # opencode also reads .claude/skills and .agents/skills; hide them so only .opencode/skills counts.
  mv .claude "$tmp/claude.hidden" && mv .agents "$tmp/agents.hidden"
  sk="$(opencode debug skill 2>/dev/null | jq -r '.[].location')"
  for s in "${skills[@]}"; do check "skill $s from .opencode/skills" has "$ws/.opencode/skills/$s/SKILL.md" "$sk"; done
  mv "$tmp/claude.hidden" .claude && mv "$tmp/agents.hidden" .agents
  for a in "${agents[@]}"; do
    j="$(opencode debug agent "$a" 2>/dev/null)"
    check "agent $a is a subagent" test "$(jq -r .mode <<<"$j")" = subagent
    if [[ "$a" == implementer ]]; then
      check "agent $a may edit" test "$(jq '[.permission[] | select(.permission == "edit" and .action == "deny")] | length' <<<"$j")" = 0
    else
      check "agent $a has edit tools denied" test "$(jq '[.permission[] | select(.permission == "edit" and .action == "deny")] | length' <<<"$j")" -ge 1
    fi
  done
fi

echo
echo "passed: $pass, failed: $fail, skipped: $skip"
(( fail == 0 ))
