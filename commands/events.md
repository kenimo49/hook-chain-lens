---
description: List all Claude Code hook event names supported by hook-chain-lens, grouped by whether they accept a matcher field.
allowed-tools: Bash
---

Show every hook event name the tool recognizes, split into matcher-supporting and matcher-less groups.

!`"${CLAUDE_PLUGIN_ROOT}/bin/hook-chain-lens" events`

Use this as a reference for the `--event` flag on `/hook-chain-lens:list` and when writing new hook entries in `settings.json` (unknown names are flagged as W6 errors by `/hook-chain-lens:doctor`).
