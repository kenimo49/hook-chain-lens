---
description: Run 8 diagnostic rules against the merged Claude Code hook chain to catch common misconfigurations (missing command files, dead matchers, extreme timeouts, unknown events, etc.).
argument-hint: "[--cwd DIR]"
allowed-tools: Bash
---

Run the bundled `hook-chain-lens doctor` to diagnose the current hook chain.

!`"${CLAUDE_PLUGIN_ROOT}/bin/hook-chain-lens" doctor $ARGUMENTS`

Interpret the results:

- For each **error** (W3 missing command file, W6 unknown event name), explain what breaks and the concrete fix (which settings file, which key).
- For each **warning** (W1/W2 duplicate handlers, W4 unreadable file, W5 sub-1s timeout, W7 dead matcher field), explain whether it is likely intended or a bug, and suggest the change.
- For **I1** (timeout above 300s), note it is only informational unless the user did not intend a long-running hook.

If the output shows `0 error(s), 0 warning(s), 0 info`, say so in one line and stop.
