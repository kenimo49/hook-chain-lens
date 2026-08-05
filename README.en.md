# hook-chain-lens

[日本語 README](./README.md)

[![Part of kenimoto Claude Code Kit](https://img.shields.io/badge/Part_of-kenimoto_Claude_Code_Kit-1E3A5F?style=flat-square)](https://github.com/kenimo49#kenimoto-claude-code-kit)
[![GitHub Sponsors](https://img.shields.io/github/sponsors/kenimo49?logo=githubsponsors&label=Sponsor)](https://github.com/sponsors/kenimo49)
[![Ko-fi](https://img.shields.io/badge/Ko--fi-tip-FF5E5B?logo=kofi&logoColor=white)](https://ko-fi.com/kenimo49)

![hook-chain-lens hero](./docs/assets/hero.png)

A read-only CLI that reads every Claude Code hook scope (user / project / local / plugin) and prints **what will actually fire in this cwd, in what order, from where**.

## What it solves

Claude Code hooks are defined across multiple places:

- `~/.claude/settings.json` (user scope)
- `<cwd>/.claude/settings.json` (project scope)
- `<cwd>/.claude/settings.local.json` (local scope)
- Each enabled plugin's `hooks/hooks.json` (plugin scope)

Per spec, **all hooks fire additively** — same event registered in multiple scopes runs them all in order. But there is no built-in way to see the merged view for your current environment.

Once you have 3-4 plugins installed and a few of your own hooks, these become hard to answer:

- Who touches `SessionStart`?
- Does the matcher I added to `PostToolUse` actually cover what I meant?
- Is the file behind `bash "${CLAUDE_PLUGIN_ROOT}/hooks/foo.sh"` really there?
- Are two handlers accidentally sharing an empty matcher (= fires every time)?

`hook-chain-lens` is the lens.

## Install

### A. As a standalone CLI

```bash
git clone https://github.com/kenimo49/hook-chain-lens.git
ln -s "$(pwd)/hook-chain-lens/bin/hook-chain-lens" ~/.local/bin/hook-chain-lens
```

### B. As a Claude Code plugin

If you want `/hook-chain-lens:list`, `/hook-chain-lens:doctor`, `/hook-chain-lens:events` available inside a Claude Code session, install via the bundled local marketplace:

```bash
git clone https://github.com/kenimo49/hook-chain-lens.git
```

Then, inside Claude Code:

```
/plugin marketplace add /absolute/path/to/hook-chain-lens
/plugin install hook-chain-lens@hook-chain-lens-local
```

The plugin invokes the bundled `bin/hook-chain-lens` via `${CLAUDE_PLUGIN_ROOT}/bin/hook-chain-lens` — no extra symlink or `PATH` setup is needed.

### Requirements

`bash 4+`, `jq`, `coreutils`. Linux and macOS.

## Usage

### `list` — merged hook chain, grouped by event

```bash
$ hook-chain-lens list
PreCompact:
  1. [plugin:compact-ops]
     type:    command
     command: bash "${CLAUDE_PLUGIN_ROOT}/hooks/precompact-backup.sh"
     matcher: (none — fires on every PreCompact)
     timeout: 30s
     from:    /home/you/.claude/plugins/cache/compact-ops-local/compact-ops/0.2.0/hooks/hooks.json
  2. [plugin:compact-ops]
     ...

SessionStart:
  1. [user]                matcher: startup
  2. [plugin:compact-ops]  matcher: compact|resume
```

Flags:

- `--event <NAME>` — filter to a single event
- `--cwd <DIR>` — read project/local scope from a different directory
- `--json` — machine-readable output for piping into `jq`

### `doctor` — diagnose common issues

```bash
$ hook-chain-lens doctor
⚠ [W1] "PreCompact" has 2 handlers with empty matcher
     all fire on every PreCompact trigger (order-preserved). Confirm this is intended.

0 error(s), 1 warning(s), 0 info
```

Rules:

| Code | Severity | Meaning |
|---|---|---|
| W1 | warn  | Two or more handlers with empty matcher on the same event (all fire every time) |
| W2 | warn  | Two or more handlers sharing the same non-empty matcher |
| W3 | error | The `command` references a file that does not exist (after `${CLAUDE_PLUGIN_ROOT}` expansion) |
| W4 | warn  | The file exists but is not executable/readable |
| W5 | warn  | `timeout` unreasonably low (< 1 s) |
| I1 | info  | `timeout` very high (> 300 s) |
| W6 | error | Unknown event name (likely a typo) |
| W7 | warn  | `matcher` set on an event that does not accept it (dead field) |

`doctor` exits with code 1 if any errors are present — usable in CI or `pre-commit`.

### `events` — reference for all hook events

```bash
$ hook-chain-lens events
Matcher-supporting events (support the `matcher` field):
  PreToolUse
  PostToolUse
  ...

Matcher-less events (matcher field is ignored):
  UserPromptSubmit
  Stop
  ...
```

## What it does NOT do

- **Never writes**: pure read-only, does not modify any settings.
- **Does not execute hooks**: static analysis only, not a dry-run runtime.
- **Does not aggregate failure logs**: fail-open swallowed failures land in plugin-specific log paths that cannot be standardized. Deferred to v0.2+.
- **Does not modify plugin state**: the plugin form is a thin slash-command wrapper around the same read-only CLI. It never installs, enables, or edits other plugins.

## Scope precedence

Per Claude Code spec, hooks are **merged additively** — higher-precedence scopes do not overwrite lower ones; all handlers fire, in scope order. `list` follows the same order:

1. **user** (`~/.claude/settings.json`)
2. **project** (`<cwd>/.claude/settings.json`)
3. **local** (`<cwd>/.claude/settings.local.json`)
4. **plugin** (enabled plugins, `installed_plugins.json` order)

Managed (Enterprise) scope is deferred to v0.2.

## Plugin enablement

A plugin's hooks are read only when both are true:

- listed in `~/.claude/plugins/installed_plugins.json`
- `enabledPlugins["<key>"]` in `~/.claude/settings.json` is `true`

Installed-but-disabled plugins are skipped (matches Claude Code's runtime behavior).

## Roadmap

- v0.2: Managed scope, `failures` (aggregate fail-open swallowed errors)
- v0.3: `dry-run` (matcher simulation against sample tool calls), `--watch`

## Related

Part of a small set of tools for keeping long Claude Code sessions coherent. Siblings: [compact-ops](https://github.com/kenimo49/compact-ops) (state preservation across compaction) and [claude-shift](https://github.com/kenimo49/claude-shift) (multi-account switch + usage observer), all grouped under [kenimoto Claude Code Kit](https://github.com/kenimo49#kenimoto-claude-code-kit).

## License

MIT.

---

If this saved you time, you can [sponsor its continued maintenance](https://github.com/sponsors/kenimo49) or [tip on Ko-fi](https://ko-fi.com/kenimo49).
