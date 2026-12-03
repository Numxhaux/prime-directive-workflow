---
name: worktree-cleanup
description: Audit and prune git worktrees in the {{WORKSPACE_NAME}} workspace safely. Use for "clean up worktrees", "what's using my disk", "which worktrees can go", or before asking to create a new worktree.
---

# Worktree cleanup

1. **Audit.** Run `agent-docs/scripts/worktree-audit.sh` (read-only). It classifies each worktree:
   - `SAFE`: branch merged into `origin/{{DEFAULT_BRANCH}}`, nothing modified, every untracked file byte-identical to `{{DEFAULT_BRANCH}}`.
   - `REVIEW`: merged, but some untracked files are not on `{{DEFAULT_BRANCH}}`.
   - `KEEP`: unmerged commits or modified files.
   - `MAIN`: a main checkout, never pruned.
   The check uses the local `origin/{{DEFAULT_BRANCH}}`; say how old the last fetch is (`stat -c %y <repo>/.git/FETCH_HEAD`).
2. **REVIEW rows.** For each file that differs, show whether it is missing from `{{DEFAULT_BRANCH}}` or how many lines differ. Real test files that never landed are unsaved work. Offer to move them onto a branch; never drop them silently.
3. **Ask before removing.** List the SAFE worktrees with sizes and get an explicit yes. Removal is irreversible for anything the audit missed.
4. **Remove** with `git -C <main repo> worktree remove <path>` (no `--force`), then `git worktree prune`. Delete the local branch only if it is merged (`git branch -d`, never `-D`).
5. **Memory.** Drop or archive any memory that names a removed worktree as a resume location.

**Reply:** the audit table (SAFE / REVIEW / KEEP with sizes), what was removed, space reclaimed, and any unsaved work found in REVIEW rows.
