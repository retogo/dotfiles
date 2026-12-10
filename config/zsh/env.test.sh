#!/usr/bin/env bash
# zshenv・zprofile が env.zsh を読む条件のテスト。`bash config/zsh/env.test.sh` で実行する
set -euo pipefail

ZSH_DIR="$(cd "$(dirname "$0")" && pwd)"
readonly SYSTEM_PATH=/usr/bin:/bin
failures=0

fail() {
  echo "FAIL: $1"
  failures=$((failures + 1))
}

# 空の HOME に zshenv と zprofile だけを配り、親の環境を引き継がない zsh でコマンドを実行する
run_zsh() {
  local home="$1"
  shift
  env -i HOME="$home" PATH="$SYSTEM_PATH" zsh "$@"
}

make_home() {
  local home
  home="$(mktemp -d)"
  ln -s "$ZSH_DIR/zshenv" "$home/.zshenv"
  ln -s "$ZSH_DIR/zprofile" "$home/.zprofile"
  echo "$home"
}

test_first_shell_puts_local_bin_first() {
  local home first
  home="$(make_home)"
  first="$(run_zsh "$home" -c 'print -r -- $path[1]')"
  [ "$first" = "$home/.local/bin" ] || fail "first shell has [$first] at the front of PATH"
  rm -rf "$home"
}

test_child_shell_keeps_the_path_it_inherits() {
  local home first
  home="$(make_home)"
  # shellcheck disable=SC2016 # 内側の zsh に展開させる
  first="$(run_zsh "$home" -c 'PATH="/venv/bin:$PATH" zsh -c "print -r -- \$path[1]"')"
  [ "$first" = /venv/bin ] || fail "child shell moved [$first] ahead of the inherited front of PATH"
  rm -rf "$home"
}

test_login_shell_puts_local_bin_first_again() {
  local home first
  home="$(make_home)"
  # shellcheck disable=SC2016 # 内側の zsh に展開させる
  first="$(run_zsh "$home" -c 'PATH="/other/bin:$PATH" zsh -lc "print -r -- \$path[1]"')"
  [ "$first" = "$home/.local/bin" ] || fail "login shell has [$first] at the front of PATH"
  rm -rf "$home"
}

test_first_shell_puts_local_bin_first
test_child_shell_keeps_the_path_it_inherits
test_login_shell_puts_local_bin_first_again

if [ "$failures" -gt 0 ]; then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
