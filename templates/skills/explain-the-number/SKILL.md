---
name: explain-the-number
description: Checklist before measuring, trusting, reporting or acting on a number in the {{WORKSPACE_NAME}} workspace (speedup, latency, APM p95, test pass/fail counts, coverage %, A/B parity rate, data agreement %). Use whenever a reply or {{CHANGE_REQUEST}} will state a measured figure or a before/after comparison.
license: MIT
compatibility: No special tools needed. A checklist for the prime-directive-workflow kit; any agent that reads Agent Skills can use it.
metadata:
  author: dcbert
  version: "1.0"
---

# Explain the number

A number goes into a reply or {{CHANGE_REQUEST}} only after these checks. Write the answers next to the number, briefly.

## Before measuring

1. **Name the question.** What decision does the number feed, and what result would change it?
2. **Same conditions on both sides.** Same data snapshot, same build configuration, same machine and load. Never compare a local run with a CI run if they use different data.
3. **Warm vs cold.** Decide whether you measure with caches warm or cold, and discard the first run unless cold start is the question.
4. **Repeat.** At least 5 runs per side for timings. Report median and spread (min–max or p95), not one run or a mean alone.

## Before trusting

5. **What limits it?** Find the dominant cost (profiler, trace span breakdown, SQL log). A speedup is explained only when you can say which cost shrank and why.
6. **Did it measure the work?** Rule out the obvious fakes: a cache hit, an early return, an error path that answers fast, a skipped test, a filter that matched nothing, a smaller input.
7. **Behaviour unchanged.** A faster path must give identical output. Run the A/B or golden replay and report the parity count alongside the timing.
8. **Counts compare by identity.** Test results: diff the sets of failing test names against the baseline, not the totals. Coverage: name the files that moved. Data agreement: state the denominator and how duplicates are handled.

## Production metrics

9. State the window, service, resource, percentile and sample size. A p95 on a few dozen requests is noise. Before/after a deploy, use equal windows on the same weekdays and hours.

## Reporting

10. Label each number **measured** (with the command or query that produced it), **inferred** or **guess**. Give the before, the after, the run count and the conditions in the same sentence or table row.
