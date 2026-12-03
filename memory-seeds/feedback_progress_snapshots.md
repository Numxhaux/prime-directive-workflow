---
name: feedback-progress-snapshots
description: "On large tasks keep one state file in memory (done / missing / resume commands), updated at each milestone, archived after merge"
metadata:
  type: feedback
---

On multi-step work, create `project_<ticket>_state.md` as soon as the plan is clear: branches and worktrees, done, verified, missing, decisions, exact resume commands. Update it after each milestone, not only at the end.

**Why:** a new session without a snapshot re-derives everything, which costs time and uncached tokens.

**Lifecycle:** MEMORY.md is loaded into every session, so each active state file gets exactly one short index line. Once the branches are merged and no checkout holds uncommitted work for it, move the file to `memory/archive/` and drop the line.
