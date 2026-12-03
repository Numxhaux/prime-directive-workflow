---
name: feedback-commit-mr-title-format
description: "Every commit subject and MR/PR title is type(KEY-n): lowercase subject, type matching the branch prefix"
metadata:
  type: feedback
---

Format: `type(<TICKET>): <subject>`. Type matches the branch prefix (`feature/` → `feat`). Subject starts lowercase, says what changed in behaviour, no trailing period. The MR/PR title equals its main commit's title. Follow-up commits keep the same scope; never "address review" or "wip".

**Why:** consistent history that tools and people can scan by ticket.

**How to apply:** build the subject from the template before every commit; the `commit-msg` hook rejects anything else. Related: [[feedback-no-coauthor-trailer]].
