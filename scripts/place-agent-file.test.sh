#!/usr/bin/env bash
# place-agent-file.sh のテスト。`bash scripts/place-agent-file.test.sh` で実行する
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")" && pwd)/place-agent-file.sh"
failures=0

fail() {
  echo "FAIL: $1"
  failures=$((failures + 1))
}

new_workspace() {
  local dir
  dir="$(mktemp -d)"
  printf 'rules from dotfiles\n' >"$dir/src.md"
  echo "$dir"
}

test_copies_when_destination_is_absent() {
  local dir
  dir="$(new_workspace)"
  bash "$SCRIPT" "$dir/home/.agent/RULES.md" "$dir/src.md" >/dev/null
  cmp -s "$dir/src.md" "$dir/home/.agent/RULES.md" || fail "absent destination is not copied"
  rm -rf "$dir"
}

test_copied_file_is_writable_even_if_source_is_read_only() {
  local dir
  dir="$(new_workspace)"
  chmod 444 "$dir/src.md"
  bash "$SCRIPT" "$dir/RULES.md" "$dir/src.md" >/dev/null
  [ -w "$dir/RULES.md" ] || fail "copied file is not writable"
  chmod 644 "$dir/src.md"
  rm -rf "$dir"
}

test_does_nothing_when_destination_is_identical() {
  local dir output
  dir="$(new_workspace)"
  cp "$dir/src.md" "$dir/RULES.md"
  chmod 600 "$dir/RULES.md"
  output="$(bash "$SCRIPT" "$dir/RULES.md" "$dir/src.md")"
  [ -z "$output" ] || fail "identical destination produces output: $output"
  [ -n "$(find "$dir/RULES.md" -perm 600)" ] || fail "identical destination is rewritten"
  rm -rf "$dir"
}

test_keeps_and_shows_diff_when_destination_differs() {
  local dir output status
  dir="$(new_workspace)"
  printf 'local only rule\n' >"$dir/RULES.md"
  status=0
  output="$(bash "$SCRIPT" "$dir/RULES.md" "$dir/src.md")" || status=$?
  [ "$status" -eq 0 ] || fail "differing destination exits with $status"
  [ "$(cat "$dir/RULES.md")" = "local only rule" ] || fail "differing destination is overwritten"
  case "$output" in
    *"-local only rule"*"+rules from dotfiles"*) ;;
    *) fail "diff is not shown: $output" ;;
  esac
  rm -rf "$dir"
}

test_joins_sources_with_a_newline_between() {
  local dir
  dir="$(new_workspace)"
  printf 'agent specific rules\n' >"$dir/agent.md"
  bash "$SCRIPT" "$dir/RULES.md" "$dir/src.md" "$dir/agent.md" >/dev/null
  [ "$(cat "$dir/RULES.md")" = $'rules from dotfiles\n\nagent specific rules' ] \
    || fail "sources are not joined with a newline: $(cat "$dir/RULES.md")"
  rm -rf "$dir"
}

test_copies_when_destination_is_absent
test_joins_sources_with_a_newline_between
test_copied_file_is_writable_even_if_source_is_read_only
test_does_nothing_when_destination_is_identical
test_keeps_and_shows_diff_when_destination_differs

if [ "$failures" -gt 0 ]; then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
