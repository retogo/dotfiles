# 全ての zsh で使う PATH と環境変数。.zshenv（非ログイン）と .zprofile（ログイン）から読む

# .zshenv が子のシェルで読み直さないための目印
export DOTFILES_ENV_SOURCED=1

typeset -U path
path=(
  "$HOME/.local/bin"
  "$HOME/.npm-global/node_modules/.bin"
  # bun link した CLI (~/.bun/bin/<cmd>) を使う
  "$HOME/.bun/bin"
  # 非対話プロセスから mise 管理のツールを解決させる
  "$HOME/.local/share/mise/shims"
  $path
)

export EDITOR=fresh
export VISUAL=fresh
# Ghostty は Claude Code の OSC 8 ハイパーリンク自動検出に含まれないため強制有効化
export FORCE_HYPERLINK=1

if [[ $OSTYPE == linux* && $TERM != dumb ]]; then
  export TERM=xterm-256color
fi
