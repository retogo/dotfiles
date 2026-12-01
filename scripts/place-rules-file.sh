#!/usr/bin/env bash
# エージェントの rules ファイルを配置する。手元のファイルは上書きしない
set -euo pipefail

# nix store の読み取り専用の権限を引き継がず、エージェントやツールが書き換えられるようにする
readonly PLACED_FILE_MODE=644

src="$1"
dst="$2"

if [ -e "$dst" ]; then
  cmp -s "$src" "$dst" && exit 0
  echo "$dst は dotfiles の内容と異なるため上書きしない。差分（- 手元 / + dotfiles）:"
  diff -u "$dst" "$src" || true
  exit 0
fi

mkdir -p "$(dirname "$dst")"
install -m "$PLACED_FILE_MODE" "$src" "$dst"
