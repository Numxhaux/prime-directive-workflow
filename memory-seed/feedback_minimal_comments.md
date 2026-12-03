---
name: feedback-minimal-comments
description: "Write far fewer code comments; only when the WHY is not obvious, never ticket references"
metadata:
  type: feedback
---

Default to no comments. Add one only when the WHY is not obvious: a hidden constraint, a subtle invariant, a workaround for a specific bug, behaviour that would surprise a reader.

**Why:** comments that narrate what changed, or tag the ticket, duplicate the diff and commit message and rot as the code evolves.

**How to apply:** never explain WHAT clear identifiers already say; never put a ticket ID in a comment as a reason to write one. A real trap ("two groups share one key, so toggling must merge, not replace") is worth one line.
