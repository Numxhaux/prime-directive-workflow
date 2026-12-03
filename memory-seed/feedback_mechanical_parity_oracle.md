---
name: feedback-mechanical-parity-oracle
description: "When replacing code with data or a rewrite, derive the old-behaviour oracle mechanically from git, never from your own reading"
metadata:
  type: feedback
---

For a parity test, take the "old" behaviour from `git show <base>:<file>` mechanically, or keep the old code as the oracle.

**Why:** an oracle written from your own reading shares your misreading, so a wrong seed and a wrong oracle agree and the parity test passes.

**How to apply:** watch for files with several classes or overrides; record the enclosing class from source. Always add an independent end-to-end replay as a second check.
