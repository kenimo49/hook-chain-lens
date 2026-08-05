---
description: Show Claude Code hooks that will fire in the current cwd, grouped by event and annotated with source scope (user/project/local/plugin).
argument-hint: "[--event EVENT] [--cwd DIR] [--json]"
allowed-tools: Bash
---

Run the bundled `hook-chain-lens` CLI to show the merged hook chain for the current environment.

!`"${CLAUDE_PLUGIN_ROOT}/bin/hook-chain-lens" list $ARGUMENTS`

After the CLI output, briefly summarize what is notable:

- events with multiple handlers (order matters, all fire)
- wide or empty matchers (fire on every trigger)
- mixed scopes on the same event (user + plugin, etc.)

Do not restate the full table. Only call out anything the user should verify or fix.
