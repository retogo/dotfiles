#!/usr/bin/env bash
# エージェントの rules や設定のファイルを、ソースを改行 1 つで区切ってつなげた内容で配置する。
# 手元のファイルは上書きしない
# 使い方: place-agent-file.sh <配置先> <ソース>...
set -euo pipefail

# ソースの権限を引き継がず、エージェントやツールが書き換えられるようにする
readonly PLACED_FILE_MODE=644

dst="$1"
shift

rules="$(mktemp)"
trap 'rm -f "$rules"' EXIT

separator=""
for src in "$@"; do
  printf '%s' "$separator" >>"$rules"
  cat "$src" >>"$rules"
  separator=$'\n'
done

if [ -e "$dst" ]; then
  cmp -s "$rules" "$dst" && exit 0
  echo "$dst は dotfiles の内容と異なるため上書きしない。差分（- 手元 / + dotfiles）:"
  diff -u "$dst" "$rules" || true
  exit 0
fi

mkdir -p "$(dirname "$dst")"
install -m "$PLACED_FILE_MODE" "$rules" "$dst"
