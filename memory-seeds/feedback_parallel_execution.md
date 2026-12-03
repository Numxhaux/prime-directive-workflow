---
name: feedback-parallel-execution
description: "Standing approval to work in parallel: batched independent calls, background long jobs, one search agent per repo"
metadata:
  type: feedback
---

1. The first message of a task fires every independent call at once: greps across repos, `git status` per repo, doc and memory reads.
2. For cross-repo questions, one inspection-only search agent per repo, all launched together.
3. Long jobs (full test suite, builds, compose up) run in the background; a narrow test filter runs first.
4. When a ticket names an identifier, grep every repo for it in the same batch.
5. Trust memory with one spot-check; do not re-derive.
6. No re-read of a just-edited file; no full suite for a one-line change.

**Why:** most latency in serial work is round-trips, not compute.

**Guardrails:** no parallel writes to the same file; no agent for a lookup whose file is already known.
