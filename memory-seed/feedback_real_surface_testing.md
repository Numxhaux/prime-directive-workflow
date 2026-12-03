---
name: feedback-real-surface-testing
description: "Verify behaviour on the running system while developing; run the full unit suite once at the end"
metadata:
  type: feedback
---

While developing, check behaviour on the real surface (running API, MCP server, browser, real data). Run the full unit suite once at the end, in the background.

**Why:** the live system answers "what does it do now" in seconds, against real data. The unit suite is slow and uses its own fixtures, so it cannot confirm data-dependent behaviour.

**How to apply:** after a code change, rebuild and restart before checking (a cache reload does not pick up code). Say "inconclusive" when the surface could not be reached.
