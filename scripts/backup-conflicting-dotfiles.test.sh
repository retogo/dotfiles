#!/usr/bin/env bash
# backup-conflicting-dotfiles.sh のテスト。`bash scripts/backup-conflicting-dotfiles.test.sh` で実行する
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")" && pwd)/backup-conflicting-dotfiles.sh"
failures=0

fail() {
  echo "FAIL: $1"
  failures=$((failures + 1))
}

test_moves_regular_file_to_backup() {
  local home
  home="$(mktemp -d)"
  echo original > "$home/.zshrc"
  echo "$home/.zshrc" | HOME="$home" bash "$SCRIPT"
  [ ! -e "$home/.zshrc" ] || fail "regular file is still in place"
  [ "$(cat "$home/.zshrc.backup" 2>/dev/null)" = original ] || fail "backup does not hold the original content"
  rm -rf "$home"
}

test_leaves_symlink_in_place() {
  local home
  home="$(mktemp -d)"
  ln -s /nonexistent "$home/.zshrc"
  echo "$home/.zshrc" | HOME="$home" bash "$SCRIPT"
  [ -L "$home/.zshrc" ] || fail "symlink was moved"
  [ ! -e "$home/.zshrc.backup" ] && [ ! -L "$home/.zshrc.backup" ] || fail "symlink was backed up"
  rm -rf "$home"
}

test_ignores_missing_target() {
  local home
  home="$(mktemp -d)"
  echo "$home/.zshrc" | HOME="$home" bash "$SCRIPT" || fail "missing target makes the script fail"
  [ ! -e "$home/.zshrc.backup" ] || fail "backup was created for a missing target"
  rm -rf "$home"
}

test_moves_directory_to_backup() {
  local home
  home="$(mktemp -d)"
  mkdir -p "$home/plugin"
  echo original > "$home/plugin/main.ts"
  echo "$home/plugin" | HOME="$home" bash "$SCRIPT"
  [ ! -e "$home/plugin" ] || fail "directory is still in place"
  [ "$(cat "$home/plugin.backup/main.ts" 2>/dev/null)" = original ] || fail "directory backup does not hold the original files"
  rm -rf "$home"
}

test_expands_tilde_to_home() {
  local home
  home="$(mktemp -d)"
  echo original > "$home/.gitconfig"
  # shellcheck disable=SC2088 # mise dot status は ~ のまま返すため、展開前の文字列を渡す
  echo '~/.gitconfig' | HOME="$home" bash "$SCRIPT"
  [ "$(cat "$home/.gitconfig.backup" 2>/dev/null)" = original ] || fail "~ was not expanded to HOME"
  rm -rf "$home"
}

test_fails_without_touching_target_when_backup_exists() {
  local home
  home="$(mktemp -d)"
  echo current > "$home/.zshrc"
  echo older > "$home/.zshrc.backup"
  if echo "$home/.zshrc" | HOME="$home" bash "$SCRIPT" 2>/dev/null; then
    fail "existing backup did not make the script fail"
  fi
  [ "$(cat "$home/.zshrc")" = current ] || fail "target was changed"
  [ "$(cat "$home/.zshrc.backup")" = older ] || fail "existing backup was overwritten"
  rm -rf "$home"
}

test_moves_nothing_when_a_later_backup_exists() {
  local home
  home="$(mktemp -d)"
  echo current > "$home/.zshrc"
  echo current > "$home/.gitconfig"
  echo older > "$home/.gitconfig.backup"
  if printf '%s\n' "$home/.zshrc" "$home/.gitconfig" | HOME="$home" bash "$SCRIPT" >/dev/null 2>&1; then
    fail "existing backup of a later target did not make the script fail"
  fi
  [ "$(cat "$home/.zshrc" 2>/dev/null)" = current ] || fail "an earlier target was moved before the failure"
  [ ! -e "$home/.zshrc.backup" ] || fail "an earlier target was backed up before the failure"
  rm -rf "$home"
}

test_moves_regular_file_to_backup
test_leaves_symlink_in_place
test_ignores_missing_target
test_moves_directory_to_backup
test_expands_tilde_to_home
test_fails_without_touching_target_when_backup_exists
test_moves_nothing_when_a_later_backup_exists

if [ "$failures" -gt 0 ]; then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
