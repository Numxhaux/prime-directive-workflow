#!/usr/bin/env bash
# End-to-end test: installs the kit into a scratch workspace with a fake $HOME and checks the result.
# Touches nothing outside a temp dir. Usage: tests/e2e.sh   (exit 0 = all passed)
set -uo pipefail
src="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export HOME="$tmp/home"
unset CLAUDE_CONFIG_DIR
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
mkdir -p "$HOME"

pass=0 fail=0
check() { # check <description> <command...>
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then pass=$((pass + 1)); echo "  ok    $desc"
  else fail=$((fail + 1)); echo "  FAIL  $desc"; fi
}
check_not() { local desc="$1"; shift; if "$@" >/dev/null 2>&1; then fail=$((fail + 1)); echo "  FAIL  $desc"; else pass=$((pass + 1)); echo "  ok    $desc"; fi; }
contains() { grep -qF -- "$1" <<<"$2"; }
lacks() { ! grep -qF -- "$1" <<<"$2"; }

# Scratch kit (the repo copy gets workflow.env and build/, keep the real checkout clean).
kit="$tmp/kit"
mkdir -p "$kit"
(cd "$src" && tar --exclude=.git --exclude=build --exclude=workflow.env -cf - .) | tar -xf - -C "$kit"

ws="$tmp/ws"
mkdir -p "$ws"
for r in backend web legacy hooked; do
  git -C "$ws" init -q -b main "$r"
  git -C "$ws/$r" commit -q --allow-empty -m init
done
# 'hooked' already has its own commit-msg hook, to test chaining.
printf '#!/bin/sh\necho previous-hook-ran >&2\nexit 1\n' >"$ws/hooked/.git/hooks/commit-msg"
chmod +x "$ws/hooked/.git/hooks/commit-msg"
# 'legacy' uses core.hooksPath.
mkdir -p "$ws/legacy-hooks"
git -C "$ws/legacy" config core.hooksPath "$ws/legacy-hooks"

cp "$kit/workflow.env.example" "$kit/workflow.env"
sed -i "s#^WORKSPACE_ROOT=.*#WORKSPACE_ROOT=\"$ws\"#" "$kit/workflow.env"
sed -i 's#^TRACKER_NAME=.*#TRACKER_NAME="Tom \& Jerry"#' "$kit/workflow.env"
sed -i 's#^  "web|web|my-org/web"#  "web|web|my-org/web"\n  "legacy|legacy|my-org/legacy"\n  "hooked|hooked|my-org/hooked"#' "$kit/workflow.env"
mem="$HOME/.claude/projects/$(printf '%s' "$ws" | sed 's/[^A-Za-z0-9]/-/g')/memory"

echo "Config and help"
check "root example equals examples/workflow.env.github" cmp "$src/workflow.env.example" "$src/examples/workflow.env.github"
check "example github defaults to PR" grep -q '^CHANGE_REQUEST="PR"' "$src/workflow.env.example"
for s in bin/install.sh bin/doctor.sh bin/render.sh bin/uninstall.sh hooks/install-hooks.sh scripts/mr-status.sh scripts/worktree-audit.sh; do
  check "$s --help" bash -c "'$kit/$s' --help | grep -qi usage"
done
check_not "install.sh rejects unknown option" "$kit/bin/install.sh" --nope

echo "Dry run"
out="$("$kit/bin/install.sh" 2>&1)"; rc=$?
check "dry run exits 0" test "$rc" -eq 0
check "dry run prints plan" contains "Dry run. Rerun with --apply" "$out"
check_not "dry run writes no AGENTS.md" test -e "$ws/AGENTS.md"
check_not "dry run writes no memory" test -e "$mem"
check_not "dry run links no hook" test -L "$ws/backend/.git/hooks/commit-msg"

echo "Apply"
out="$("$kit/bin/install.sh" --apply --user-settings 2>&1)"; rc=$?
check "apply exits 0" test "$rc" -eq 0
check "AGENTS.md written" test -f "$ws/AGENTS.md"
check "CLAUDE.md imports AGENTS.md" grep -q '^@AGENTS.md' "$ws/CLAUDE.md"
check "'&' survives rendering" grep -qF 'Tom & Jerry' "$ws/AGENTS.md"
check "no unresolved placeholders" bash -c "! grep -rqE '\{\{[A-Z_]+\}\}' '$ws/AGENTS.md' '$ws/.claude'"
check "skills installed" test -f "$ws/.claude/skills/ticket/SKILL.md"
check "installed layout: lib" test -f "$ws/agent-docs/lib/lib.sh"
check "installed layout: hook" test -x "$ws/agent-docs/hooks/commit-msg"
check "installed layout: scripts" test -x "$ws/agent-docs/scripts/worktree-audit.sh"
check "hook linked in backend" test -L "$ws/backend/.git/hooks/commit-msg"
check "hook linked in core.hooksPath dir" test -L "$ws/legacy-hooks/commit-msg"
check_not "nothing written to default hooks dir when core.hooksPath is set" test -e "$ws/legacy/.git/hooks/commit-msg"
check "old hook kept for chaining" test -x "$ws/hooked/.git/hooks/commit-msg.before-workflow"
check "autoSetupMerge=false" test "$(git -C "$ws/backend" config branch.autoSetupMerge)" = false
check "memory seeds written" test -f "$mem/feedback_no_coauthor_trailer.md"
check "memory index written" grep -q 'Destructive commands' "$mem/MEMORY.md"
check "settings.json attribution off" jq -e '.attribution.commit == "" and .attribution.pr == ""' "$HOME/.claude/settings.json"
check "one timestamped settings backup" test "$(find "$HOME/.claude" -name 'settings.json.bak-workflow-*' | wc -l)" -eq 1

echo "Idempotency"
out="$("$kit/bin/install.sh" --apply --user-settings 2>&1)"; rc=$?
check "second apply exits 0" test "$rc" -eq 0
check "second apply has no DIFFERS" lacks "DIFFERS" "$out"
check "second apply creates nothing" lacks "  create " "$out"
check "no second settings backup" test "$(find "$HOME/.claude" -name 'settings.json.bak-workflow-*' | wc -l)" -eq 1
check "hook still a symlink, no double backup" bash -c "test -L '$ws/backend/.git/hooks/commit-msg' && ! test -e '$ws/backend/.git/hooks/commit-msg.before-workflow'"
echo '{"theme":"dark"}' >"$HOME/.claude/settings.json"
"$kit/bin/install.sh" --apply --user-settings >/dev/null 2>&1
check "settings merge keeps other keys" jq -e '.theme == "dark" and .attribution.commit == ""' "$HOME/.claude/settings.json"
check "backup holds the original settings" bash -c "grep -l '\"theme\"' '$HOME'/.claude/settings.json.bak-workflow-* | head -1 | xargs jq -e '.attribution == null'"

echo "Existing file is never overwritten"
echo "mine" >>"$ws/AGENTS.md"
out="$("$kit/bin/install.sh" --apply 2>&1)"
check "differing AGENTS.md reported" contains "DIFFERS $ws/AGENTS.md" "$out"
check "AGENTS.md.new written" test -f "$ws/AGENTS.md.new"
check "user edit preserved" grep -q '^mine$' "$ws/AGENTS.md"

echo "commit-msg hook"
hook_try() { # hook_try <repo> <branch> <message>
  git -C "$ws/$1" switch -q -C "$2" 2>/dev/null
  printf '%s\n' "$3" >"$tmp/msg"
  (cd "$ws/$1" && .git/hooks/commit-msg "$tmp/msg")
}
check "accepts valid subject" hook_try backend feature/GH-12 'feat(GH-12): add thing'
check "accepts merge commits" hook_try backend feature/GH-12 'Merge branch x'
check_not "rejects trailing period" hook_try backend feature/GH-12 'feat(GH-12): add thing.'
check_not "rejects uppercase subject" hook_try backend feature/GH-12 'feat(GH-12): Add thing'
check_not "rejects unknown type" hook_try backend feature/GH-12 'wibble(GH-12): add thing'
check_not "rejects wrong scope for branch" hook_try backend feature/GH-12 'feat(GH-99): add thing'
check_not "rejects type that differs from branch prefix" hook_try backend fix/GH-13 'feat(GH-13): add thing'
check_not "rejects missing scope on ticket branch" hook_try backend feature/GH-12 'feat: add thing'
check_not "rejects Co-Authored-By trailer" hook_try backend feature/GH-12 $'feat(GH-12): add thing\n\nCo-Authored-By: x <x@y.z>'
check "accepts scope-less subject on plain branch" hook_try backend main 'docs: update readme'
check_not "chained previous hook can still reject" hook_try hooked main 'docs: fine'
check "chained previous hook ran" bash -c "printf 'docs: fine\n' >'$tmp/msg'; cd '$ws/hooked' && .git/hooks/commit-msg '$tmp/msg' 2>&1 | grep -q previous-hook-ran"
check_not "chain is not reached when ours rejects" bash -c "printf 'Bad.\n' >'$tmp/msg'; cd '$ws/hooked' && .git/hooks/commit-msg '$tmp/msg' 2>&1 | grep -q previous-hook-ran"
git -C "$ws/backend" switch -q main

echo "Scripts"
out="$("$ws/agent-docs/scripts/worktree-audit.sh" 2>&1)"
check "worktree-audit lists main checkout" contains "MAIN" "$out"

echo "Doctor"
out="$("$kit/bin/doctor.sh" 2>&1)"; rc=$?
check "doctor fails while AGENT:FILL blocks remain" test "$rc" -ne 0
check "doctor names the unfilled file" contains "unfilled: AGENTS.md" "$out"
check "doctor flags pending .new file" contains "AGENTS.md.new" "$out"
rm -f "$ws/AGENTS.md.new"
sed -i 's/<!-- AGENT:FILL[^>]*-->/filled/' "$ws/AGENTS.md"
out="$("$kit/bin/doctor.sh" 2>&1)"; rc=$?
check "doctor exits 0 once filled" test "$rc" -eq 0
check "doctor last line is OK" test "$(tail -n1 <<<"$out")" = OK
mkdir -p "$ws/.claude/skills/ticket" && touch "$ws/.claude/skills/ticket/SKILL.md.new"
check_not "doctor finds nested .new files" "$kit/bin/doctor.sh"
rm -f "$ws/.claude/skills/ticket/SKILL.md.new"

echo "Validation"
cp "$kit/workflow.env" "$tmp/good.env"
sed -i 's#^TICKET_KEY=.*#TICKET_KEY="a|b"#' "$kit/workflow.env"
check_not "bad TICKET_KEY is rejected" "$kit/bin/render.sh"
cp "$tmp/good.env" "$kit/workflow.env"

echo "Uninstall"
out="$("$kit/bin/uninstall.sh" 2>&1)"; rc=$?
check "uninstall dry run exits 0" test "$rc" -eq 0
check "uninstall dry run removes nothing" test -L "$ws/backend/.git/hooks/commit-msg"
out="$("$kit/bin/uninstall.sh" --apply 2>&1)"; rc=$?
check "uninstall --apply exits 0" test "$rc" -eq 0
check "hook unlinked" bash -c "! test -e '$ws/backend/.git/hooks/commit-msg'"
check "hook unlinked in core.hooksPath dir" bash -c "! test -e '$ws/legacy-hooks/commit-msg'"
check "previous hook restored" bash -c "grep -q previous-hook-ran '$ws/hooked/.git/hooks/commit-msg'"
check "autoSetupMerge unset" bash -c "! git -C '$ws/backend' config branch.autoSetupMerge"
check "agent-docs removed" bash -c "! test -e '$ws/agent-docs'"
check "unmodified skill removed" bash -c "! test -e '$ws/.claude/skills/ticket/SKILL.md'"
check "edited AGENTS.md kept" test -f "$ws/AGENTS.md"
check "uninstall lists kept files" contains "AGENTS.md" "$out"
check "memory seed removed" bash -c "! test -e '$mem/feedback_no_coauthor_trailer.md'"

echo
echo "passed: $pass, failed: $fail"
(( fail == 0 ))
