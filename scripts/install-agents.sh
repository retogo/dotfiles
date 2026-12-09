#!/usr/bin/env bash
# コーディングエージェントは更新が速く各自の auto update に任せるため、mise 管理外で
# 公式のネイティブインストーラーから ~/.local/bin に入れる (未インストール時のみ)。
# ~/.zshrc は dotfiles への symlink なので、インストーラーに PATH を追記させない
set -euo pipefail

# ~/.local/bin を先に PATH に入れ、インストーラーが PATH の追記を試みないようにする
export PATH="$HOME/.local/bin:$PATH"
mkdir -p "$HOME/.local/bin"

# Claude Code
if ! command -v claude &>/dev/null; then
  curl -fsSL https://claude.ai/install.sh | bash
fi

# Codex CLI (CODEX_NON_INTERACTIVE: インストール後の "Start Codex now?" を出さない)
if ! command -v codex &>/dev/null; then
  curl -fsSL https://chatgpt.com/codex/install.sh | CODEX_NON_INTERACTIVE=1 sh
fi

# Antigravity CLI (コマンド名: agy)。インストーラーは PATH の有無によらずシェル設定に追記し、
# それを止めるフラグも渡せないため、捨てる HOME で実行してバイナリだけを ~/.local/bin に置く
if ! command -v agy &>/dev/null; then
  (
    agy_home="$(mktemp -d)"
    trap 'rm -rf "$agy_home"' EXIT
    curl -fsSL https://antigravity.google/cli/install.sh | HOME="$agy_home" bash -s -- --dir "$HOME/.local/bin"
  )
fi

# grokbuild（コマンド名: grok）。SHELL を sh にして .zshrc への追記を防ぐ
if ! command -v grok &>/dev/null; then
  curl -fsSL https://x.ai/cli/install.sh | SHELL=/bin/sh bash
fi

# musecode（コマンド名: muse）
if ! command -v muse &>/dev/null; then
  curl -fsSL https://dev.meta.ai/install.sh | MUSE_NO_MODIFY_PATH=1 bash
fi
