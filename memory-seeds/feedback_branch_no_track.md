---
name: feedback-branch-no-track
description: "Create ticket branches with --no-track from origin/<default>; also enforced by branch.autoSetupMerge=false"
metadata:
  type: feedback
---

Create branches with `git switch -c <type>/<ticket> --no-track origin/<default>`.

**Why:** git's default makes a branch cut from a remote-tracking ref track that ref, so a later push or sync can target the default branch instead of the ticket branch.

**How to apply:** `install-hooks.sh` sets `branch.autoSetupMerge=false` in each repo; still pass `--no-track`. The first `git push -u origin HEAD` sets the right upstream.
