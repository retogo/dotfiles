#!/bin/bash
# macOS / Linux の入口。clone したディレクトリで ./install.sh として実行するか、clone せずに
#   curl -fsSL https://raw.githubusercontent.com/retogo/dotfiles/main/install.sh | bash
# で実行する。後者は ghq と同じ場所に clone してから、その install.sh を実行し直す
set -euo pipefail

readonly JQ_VERSION=1.8.2
# config/git/gitconfig の ghq.root（~/git）の下に、ghq get と同じ並びで置く
readonly CLONE_DIR="$HOME/git/github.com/retogo/dotfiles"
readonly DOTFILES_REPO="${DOTFILES_REPO:-https://github.com/retogo/dotfiles.git}"

export PATH="$HOME/.local/bin:$PATH"

# clone が無ければ作り、その install.sh を実行し直す。手元の clone は作り直さない
run_from_clone() {
  if [ ! -d "$CLONE_DIR" ]; then
    mkdir -p "$(dirname "$CLONE_DIR")"
    git clone "$DOTFILES_REPO" "$CLONE_DIR"
  fi
  # clone が強制終了などで途中のまま残っていると、git が後片付けできていない。
  # 手元の変更を消さないよう自分では消さず、消し方を示して止まる
  if [ ! -d "$CLONE_DIR/.git" ] || [ ! -f "$CLONE_DIR/install.sh" ]; then
    echo "$CLONE_DIR は clone が途中のまま残っている。消してからもう一度実行する:" >&2
    echo "  rm -rf $CLONE_DIR" >&2
    exit 1
  fi
  # stdin は読み終えたスクリプトのパイプなので、端末があればそちらから読ませる
  if (exec </dev/tty) 2>/dev/null; then
    exec bash "$CLONE_DIR/install.sh" "$@" </dev/tty
  fi
  exec bash "$CLONE_DIR/install.sh" "$@"
}

main() {
  # パイプで渡されたときは BASH_SOURCE が実在するファイルを指さない
  if [ -z "${BASH_SOURCE[0]:-}" ] || [ ! -f "${BASH_SOURCE[0]}" ]; then
    run_from_clone "$@"
  fi

  local dotfiles_dir
  dotfiles_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

  # mise のインストール (未インストール時のみ)。~/.local/bin に入る。
  # 他の方法で入れた mise が PATH にあっても、mise self-update で更新できるこちらを使う
  if [ ! -x "$HOME/.local/bin/mise" ]; then
    curl -fsSL https://mise.run | sh
  fi

  cd "$dotfiles_dir"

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
}

# パイプで渡されたとき、bash は stdin から少しずつ読みながら実行する。
# 全体を関数に包み、実行を始める前に最後まで読ませる
main "$@"
