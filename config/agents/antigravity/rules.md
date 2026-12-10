- `~/.gemini/antigravity-cli/skills` には skill を作らない

## commit

- git commit には `--trailer "Co-authored-by: <モデル名> <antigravity@google.com>"` を付ける
  - `<モデル名>` は実行中のモデルの表示名にする（例: `Gemini 4 Neon`）。エージェント名の `Antigravity` は使わない
  - モデル名は推測せず、システムプロンプトや設定で確かめた名前を書く
