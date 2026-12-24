# hook-chain-lens

[English README](./README.en.md)

[![Part of kenimoto Claude Code Kit](https://img.shields.io/badge/Part_of-kenimoto_Claude_Code_Kit-1E3A5F?style=flat-square)](https://github.com/kenimo49#kenimoto-claude-code-kit)
[![GitHub Sponsors](https://img.shields.io/github/sponsors/kenimo49?logo=githubsponsors&label=Sponsor)](https://github.com/sponsors/kenimo49)
[![Ko-fi](https://img.shields.io/badge/Ko--fi-tip-FF5E5B?logo=kofi&logoColor=white)](https://ko-fi.com/kenimo49)

![hook-chain-lens hero](./docs/assets/hero.png)

**hook が実際にどの順で発火するかの見本と、マージの規則は紹介ページに: [kenimoto.dev/ja/products/hook-chain-lens/](https://kenimoto.dev/ja/products/hook-chain-lens/?utm_source=github&utm_medium=readme&utm_campaign=hook-chain-lens)**

Claude Code の hook 群 (user / project / local / plugin) を全部読んで、**今この cwd で実際にどう発火するか**を出す読み取り専用の CLI。

## 何を解いているか

Claude Code の hook は複数の場所に分散して定義される。

- `~/.claude/settings.json` (user scope)
- `<cwd>/.claude/settings.json` (project scope)
- `<cwd>/.claude/settings.local.json` (local scope)
- 有効化された plugin ごとの `hooks/hooks.json` (plugin scope)

そして仕様上は **マージ後の全 hook が発火する** (加算型、同じ event に複数登録すれば全部順に走る)。だが「今この環境でマージ後にどうなっているか」を確認する公式コマンドは存在しない。

plugin を 3-4 個入れ、自作 hook も足すと、以下が読めなくなる:

- 誰が SessionStart を触っている?
- PostToolUse に登録した matcher が意図した組み合わせで発火する?
- `bash "${CLAUDE_PLUGIN_ROOT}/hooks/foo.sh"` の実体、そこにある?
- 空 matcher (=毎回発火) の handler、重複していない?

`hook-chain-lens` はそこを覗くための lens です。

## Install

### A. スタンドアロン CLI として

```bash
git clone https://github.com/kenimo49/hook-chain-lens.git
ln -s "$(pwd)/hook-chain-lens/bin/hook-chain-lens" ~/.local/bin/hook-chain-lens
```

`~/.local/bin` に PATH が通っていれば以降 `hook-chain-lens` で呼べる。

### B. Claude Code plugin として

Claude Code セッション内で `/hook-chain-lens:list` `/hook-chain-lens:doctor` `/hook-chain-lens:events` を打てるようにしたい場合はローカル marketplace 経由でインストール:

```bash
git clone https://github.com/kenimo49/hook-chain-lens.git
```

Claude Code 内で:

```
/plugin marketplace add /absolute/path/to/hook-chain-lens
/plugin install hook-chain-lens@hook-chain-lens-local
```

plugin は同梱の `bin/hook-chain-lens` を `${CLAUDE_PLUGIN_ROOT}/bin/hook-chain-lens` として呼ぶ。追加のシンボリックリンクや PATH 設定は不要。

### 依存

`bash 4+`, `jq`, `coreutils`。Linux / macOS 対応。

## 使い方

### `list` — マージ後の hook chain を event 別に表示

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
  1. [user]        matcher: startup
  2. [plugin:compact-ops]  matcher: compact|resume
```

- `--event <NAME>` で特定 event だけ表示 (例: `--event PostToolUse`)
- `--cwd <DIR>` で project/local scope の読み込み元を切り替え
- `--json` で機械可読 (パイプ後段で jq 加工向け)

### `doctor` — 診断

```bash
$ hook-chain-lens doctor
⚠ [W1] "PreCompact" has 2 handlers with empty matcher
     all fire on every PreCompact trigger (order-preserved). Confirm this is intended.

0 error(s), 1 warning(s), 0 info
```

検出ルール:

| コード | 深刻度 | 内容 |
|---|---|---|
| W1 | warn | 同一 event に空 matcher の handler が 2 つ以上 (全部毎回発火) |
| W2 | warn | 同一 event で同じ matcher を 2 つ以上の handler が共有 |
| W3 | error | `command` が参照するファイルが存在しない (`${CLAUDE_PLUGIN_ROOT}` 展開後) |
| W4 | warn | ファイルは存在するが実行/読み取り不可 |
| W5 | warn | timeout が異常に低い (1秒未満) |
| I1 | info | timeout が異常に高い (300秒超) |
| W6 | error | 未知の event 名 (typo 疑い) |
| W7 | warn | matcher を受け付けない event に matcher を書いている (dead field) |

`doctor` はエラーがあれば exit code 1 を返す (CI や pre-commit で使える)。

### `events` — hook event の全一覧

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

## 何をしないか

- **書き込みしない**: 一切の settings.json 変更をしない、純粋な read-only
- **hook を実行しない**: dry-run 実行ではなく静的解析。実行時挙動は再現しない
- **ログ集計しない**: fail-open で消えた失敗の集計は v0.2 以降 (plugin ごとに log 出力先が違うため標準化不能)
- **他 plugin の状態を変えない**: plugin 形式でも中身は同じ read-only CLI を slash command で包んだだけ。他 plugin を install / enable / 編集は一切しない

## Scope precedence の扱い

Claude Code の公式仕様では、hook は **加算型**でマージされる (上位 scope が下位を上書きするのではなく、全部発火する)。`hook-chain-lens list` はこの仕様に沿って全 scope の全 handler を表示する。表示順は:

1. **user** (`~/.claude/settings.json`)
2. **project** (`<cwd>/.claude/settings.json`)
3. **local** (`<cwd>/.claude/settings.local.json`)
4. **plugin** (enabled plugin の `hooks/hooks.json`、`installed_plugins.json` 順)

Managed (Enterprise) scope の読み取りは v0.2 以降で対応予定。

## Plugin の「有効化」判定

以下の両方を満たす plugin のみ hook 読み取り対象:

- `~/.claude/plugins/installed_plugins.json` にエントリが存在
- `~/.claude/settings.json` の `enabledPlugins["<key>"]` が `true`

install 済みだが disable されている plugin は除外される (Claude Code の実挙動と一致)。

## Roadmap

- v0.2: Managed scope 対応、`failures` (fail-open で消えた失敗の集計)
- v0.3: `dry-run` (matcher 適用シミュレーション)、`--watch` (ファイル変更検知で自動再表示)

## 関連

Claude Code の長時間セッション運用向けに作った小さいツール群のひとつ。姉妹に [compact-ops](https://github.com/kenimo49/compact-ops) (compact 前後の状態保存) と [claude-shift](https://github.com/kenimo49/claude-shift) (複数アカウント切替+使用量計測)、まとめ先は [kenimoto Claude Code Kit](https://github.com/kenimo49#kenimoto-claude-code-kit)。

## License

MIT.

---

もし役に立ったら、[GitHub Sponsors](https://github.com/sponsors/kenimo49) か [Ko-fi](https://ko-fi.com/kenimo49) で開発の継続を支援できます。
