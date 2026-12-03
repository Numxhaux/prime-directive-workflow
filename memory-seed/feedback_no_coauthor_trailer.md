---
name: feedback-no-coauthor-trailer
description: "Never add a Co-Authored-By trailer to commits or PR/MR descriptions"
metadata:
  type: feedback
---

Commit messages are subject + optional body, with no `Co-Authored-By` footer.

**Why:** removing a trailer later needs a force-push on shared branches. The user does not want it.

**How to apply:** enforced by `attribution` in user settings and the `commit-msg` hook. Related: [[feedback-commit-mr-title-format]].
