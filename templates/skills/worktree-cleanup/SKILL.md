---
name: worktree-cleanup
description: Audit and prune git worktrees in the {{WORKSPACE_NAME}} workspace safely. Use for "clean up worktrees", "what's using my disk", "which worktrees can go", or before asking to create a new worktree.
license: MIT
compatibility: Needs git and bash. Expects the prime-directive-workflow kit to be installed in the workspace (agent-docs/scripts/worktree-audit.sh).
metadata:
  author: dcbert
  version: "1.0"
---

# Worktree cleanup

1. **Audit.** Run `agent-docs/scripts/worktree-audit.sh` (read-only). It classifies each worktree:
   - `SAFE`: branch merged into `origin/{{DEFAULT_BRANCH}}`, nothing modified, every untracked file byte-identical to `{{DEFAULT_BRANCH}}`.
   - `REVIEW`: merged, but some untracked files are not on `{{DEFAULT_BRANCH}}`.
   - `KEEP`: unmerged commits or modified files, or the comparison failed (when in doubt, keep). A branch that was squash-merged also shows as `KEEP`, because `git cherry` cannot match a squash commit to the branch commits; that is expected, check it by hand before removing anything.
   - `UNKNOWN`: `origin/{{DEFAULT_BRANCH}}` does not exist in that repo (never fetched, or `DEFAULT_BRANCH` is wrong), so nothing could be compared. Treat every worktree of that repo as KEEP: fetch or fix `DEFAULT_BRANCH`, then audit again.
   - `MAIN`: a main checkout, never pruned.
   The check uses the local `origin/{{DEFAULT_BRANCH}}`; say how old the last fetch is (`stat -c %y <repo>/.git/FETCH_HEAD`).
2. **REVIEW rows.** For each file that differs, show whether it is missing from `{{DEFAULT_BRANCH}}` or how many lines differ. Real test files that never landed are unsaved work. Offer to move them onto a branch; never drop them silently.
3. **Ask before removing.** List the SAFE worktrees with sizes and get an explicit yes. Removal is irreversible for anything the audit missed.
4. **Remove** with `git -C <main repo> worktree remove <path>` (no `--force`), then `git worktree prune`. Delete the local branch only if it is merged (`git branch -d`, never `-D`).
5. **Memory.** Drop or archive any memory that names a removed worktree as a resume location.

**Reply:** the audit table (SAFE / REVIEW / KEEP / UNKNOWN with sizes), what was removed, space reclaimed, and any unsaved work found in REVIEW rows.
