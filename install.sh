#!/bin/bash
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "$0")" && pwd)"
readonly JQ_VERSION=1.8.2

export PATH="$HOME/.local/bin:$PATH"

# mise のインストール (未インストール時のみ)。~/.local/bin に入る。
# 他の方法で入れた mise が PATH にあっても、mise self-update で更新できるこちらを使う
if [ ! -x "$HOME/.local/bin/mise" ]; then
  curl -fsSL https://mise.run | sh
fi

cd "$DOTFILES_DIR"

# コンテナ（devcontainer）では最小構成、それ以外では mise.workstation.toml を重ねる
MISE_ENV="$(bash scripts/bootstrap-env.sh)"
export MISE_ENV

mise trust

# symlink を張る先にある実ファイルは apply が置き換えないため、先に .backup へ退避する。
# 新しいマシンには jq がまだ無いので、mise x でその場で使う
mise dotfiles status --json \
  | mise x "jq@$JQ_VERSION" -- jq -r '.files[] | select(.state | startswith("differs")) | .target' \
  | bash scripts/backup-conflicting-dotfiles.sh

# ~/.config/mise/ のツールの宣言を先に配り、bootstrap がツールを入れる段で読めるようにする
mise dotfiles apply --yes
mise bootstrap --yes
