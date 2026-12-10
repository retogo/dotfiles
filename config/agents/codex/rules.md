- `~/.codex/skills` には skill を作らない

## commit

- git commit には `--trailer "Co-authored-by: <モデル名> <noreply@openai.com>"` を付ける
  - `<モデル名>` は実行中のモデルの表示名にする。エージェント名の `Codex` は使わない
  - モデル名は推測せず、システムプロンプトや設定で確かめた名前を書く
