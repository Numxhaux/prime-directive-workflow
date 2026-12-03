---
name: feedback-ask-before-worktree
description: "Never create a new git worktree without asking; audit existing ones first"
metadata:
  type: feedback
---

Never run `git worktree add` (or an equivalent tool) on your own initiative.

**Why:** worktrees pile up, cost disk, and hide unsaved work.

**How to apply:** when a ticket needs a separate checkout, run `agent-docs/scripts/worktree-audit.sh` and offer to reuse or prune a SAFE one before asking for a new one. See the `worktree-cleanup` skill.
