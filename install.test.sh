#!/usr/bin/env bash
# install.sh を clone の外から実行したときのテスト。`bash install.test.sh` で実行する。
# mise は動かさず、clone した先の install.sh を印を残すだけの stub にして確かめる
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")" && pwd)/install.sh"
readonly CLONE_PATH="git/github.com/retogo/dotfiles"
failures=0

fail() {
  echo "FAIL: $1"
  failures=$((failures + 1))
}

# 実行された install.sh の場所を $HOME/ran に書く stub を持つ、clone 元のリポジトリを作る
new_workspace() {
  local dir
  dir="$(mktemp -d)"
  mkdir -p "$dir/home" "$dir/origin"
  cat >"$dir/origin/install.sh" <<'EOF'
#!/bin/bash
cd "$(dirname "$0")" && pwd >"$HOME/ran"
EOF
  chmod +x "$dir/origin/install.sh"
  git -C "$dir/origin" init -q
  git -C "$dir/origin" add install.sh
  git -C "$dir/origin" -c user.name=test -c user.email=test@example.com commit -q -m init
  echo "$dir"
}

# パイプで渡して実行し、stdout と stderr をまとめて返す。clone より先に mise を入れに行かないよう、
# curl は失敗させる。作業ディレクトリは空のフォルダにして、このリポジトリに触れさせない
run_piped_output() {
  local dir="$1"
  mkdir -p "$dir/bin" "$dir/cwd"
  printf '#!/bin/sh\nexit 1\n' >"$dir/bin/curl"
  chmod +x "$dir/bin/curl"
  (cd "$dir/cwd" &&
    HOME="$dir/home" PATH="$dir/bin:$PATH" DOTFILES_REPO="$dir/origin" bash <"$SCRIPT" 2>&1)
}

run_piped() {
  run_piped_output "$1" >/dev/null
}

test_clones_into_ghq_path_when_piped() {
  local dir
  dir="$(new_workspace)"
  run_piped "$dir" || fail "piped install exits non-zero"
  [ -d "$dir/home/$CLONE_PATH/.git" ] || fail "repository is not cloned into ~/$CLONE_PATH"
  rm -rf "$dir"
}

test_runs_install_sh_of_the_clone_when_piped() {
  local dir
  dir="$(new_workspace)"
  run_piped "$dir" || true
  if [ -f "$dir/home/ran" ] && [ -d "$dir/home/$CLONE_PATH" ]; then
    [ "$(cat "$dir/home/ran")" = "$(cd "$dir/home/$CLONE_PATH" && pwd)" ] ||
      fail "install.sh is run outside the clone"
  else
    fail "install.sh of the clone is not run"
  fi
  rm -rf "$dir"
}

test_uses_existing_clone_when_piped() {
  local dir
  dir="$(new_workspace)"
  git clone -q "$dir/origin" "$dir/home/$CLONE_PATH"
  printf '\n# local change\n' >>"$dir/home/$CLONE_PATH/install.sh"
  run_piped "$dir" || fail "piped install with an existing clone exits non-zero"
  grep -q '# local change' "$dir/home/$CLONE_PATH/install.sh" || fail "existing clone is replaced"
  [ -f "$dir/home/ran" ] || fail "install.sh of the existing clone is not run"
  rm -rf "$dir"
}

test_stops_with_guidance_on_incomplete_clone() {
  local dir output
  dir="$(new_workspace)"
  mkdir -p "$dir/home/$CLONE_PATH"
  touch "$dir/home/$CLONE_PATH/leftover"
  if output="$(run_piped_output "$dir")"; then
    fail "incomplete clone exits zero"
  fi
  [[ "$output" == *"rm -rf $dir/home/$CLONE_PATH"* ]] || fail "guidance does not tell how to remove it: [$output]"
  [ -f "$dir/home/$CLONE_PATH/leftover" ] || fail "incomplete clone is removed"
  [ ! -f "$dir/home/ran" ] || fail "install.sh runs despite the incomplete clone"
  rm -rf "$dir"
}

test_clones_into_ghq_path_when_piped
test_runs_install_sh_of_the_clone_when_piped
test_uses_existing_clone_when_piped
test_stops_with_guidance_on_incomplete_clone

if [ "$failures" -gt 0 ]; then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
