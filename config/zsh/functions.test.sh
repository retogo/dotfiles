#!/usr/bin/env bash
# functions.zsh の ai 関数のテスト。`bash config/zsh/functions.test.sh` で実行する
set -euo pipefail

ZSH_DIR="$(cd "$(dirname "$0")" && pwd)"
readonly SYSTEM_PATH=/usr/bin:/bin
failures=0

fail() {
  echo "FAIL: $1"
  failures=$((failures + 1))
}

make_stub() {
  local dir="$1" name="$2" body="$3"
  cat >"$dir/$name" <<EOF
#!/bin/sh
$body
EOF
  chmod +x "$dir/$name"
}

run_ai() {
  local bin_dir="$1"
  shift
  env -i PATH="$bin_dir:$SYSTEM_PATH" zsh -f -c 'source "$1/functions.zsh"; shift; ai "$@"' _ "$ZSH_DIR" "$@"
}

test_update_runs_all_default_tools_in_order() {
  local tmp log
  tmp="$(mktemp -d)"
  log="$tmp/calls.log"
  make_stub "$tmp" claude "echo \"claude \$*\" >> \"$log\""
  make_stub "$tmp" agy "echo \"agy \$*\" >> \"$log\""
  make_stub "$tmp" codex "echo \"codex \$*\" >> \"$log\""

  if ! run_ai "$tmp" update >/dev/null 2>&1; then
    fail "ai update exited non-zero when all tools succeed"
  fi

  local expected actual
  expected=$'claude update\nagy update\ncodex update'
  actual="$(cat "$log" 2>/dev/null || true)"
  [ "$actual" = "$expected" ] || fail "expected [$expected], got [$actual]"
  rm -rf "$tmp"
}

test_update_accepts_specific_tools() {
  local tmp log
  tmp="$(mktemp -d)"
  log="$tmp/calls.log"
  make_stub "$tmp" claude "echo \"claude \$*\" >> \"$log\""
  make_stub "$tmp" agy "echo \"agy \$*\" >> \"$log\""
  make_stub "$tmp" codex "echo \"codex \$*\" >> \"$log\""

  if ! run_ai "$tmp" update claude codex >/dev/null 2>&1; then
    fail "ai update claude codex exited non-zero"
  fi

  local expected actual
  expected=$'claude update\ncodex update'
  actual="$(cat "$log" 2>/dev/null || true)"
  [ "$actual" = "$expected" ] || fail "expected [$expected], got [$actual]"
  rm -rf "$tmp"
}

test_update_skips_missing_tools() {
  local tmp log
  tmp="$(mktemp -d)"
  log="$tmp/calls.log"
  make_stub "$tmp" claude "echo \"claude \$*\" >> \"$log\""
  make_stub "$tmp" codex "echo \"codex \$*\" >> \"$log\""

  if ! run_ai "$tmp" update >/dev/null 2>&1; then
    fail "ai update should succeed when some tools are not installed"
  fi

  local expected actual
  expected=$'claude update\ncodex update'
  actual="$(cat "$log" 2>/dev/null || true)"
  [ "$actual" = "$expected" ] || fail "expected [$expected], got [$actual]"
  rm -rf "$tmp"
}

test_update_continues_on_failure_and_returns_nonzero() {
  local tmp log stderr_file status
  tmp="$(mktemp -d)"
  log="$tmp/calls.log"
  stderr_file="$tmp/stderr.log"
  make_stub "$tmp" claude "echo \"claude \$*\" >> \"$log\"; exit 1"
  make_stub "$tmp" agy "echo \"agy \$*\" >> \"$log\""
  make_stub "$tmp" codex "echo \"codex \$*\" >> \"$log\""

  status=0
  run_ai "$tmp" update >/dev/null 2>"$stderr_file" || status=$?
  [ "$status" -ne 0 ] || fail "ai update should return non-zero when a tool fails"

  local expected actual
  expected=$'claude update\nagy update\ncodex update'
  actual="$(cat "$log" 2>/dev/null || true)"
  [ "$actual" = "$expected" ] || fail "expected remaining tools to run, got [$actual]"

  grep -q "claude" "$stderr_file" || fail "stderr should report failed tool name"
  rm -rf "$tmp"
}

test_version_prints_installed_tools() {
  local tmp out
  tmp="$(mktemp -d)"
  make_stub "$tmp" claude 'echo "claude 1.2.3"'
  make_stub "$tmp" codex 'echo "codex 4.5.6"'

  out="$(run_ai "$tmp" version)"
  echo "$out" | grep -q "claude 1.2.3" || fail "version output missing claude: [$out]"
  echo "$out" | grep -q "codex 4.5.6" || fail "version output missing codex: [$out]"
  rm -rf "$tmp"
}

test_invalid_subcommand_prints_usage_and_fails() {
  local tmp stderr_file status
  tmp="$(mktemp -d)"
  stderr_file="$tmp/stderr.log"

  status=0
  run_ai "$tmp" unknown >/dev/null 2>"$stderr_file" || status=$?
  [ "$status" -ne 0 ] || fail "ai unknown should return non-zero"
  grep -qi "usage:" "$stderr_file" || fail "stderr should contain usage"
  rm -rf "$tmp"
}

test_update_runs_all_default_tools_in_order
test_update_accepts_specific_tools
test_update_skips_missing_tools
test_update_continues_on_failure_and_returns_nonzero
test_version_prints_installed_tools
test_invalid_subcommand_prints_usage_and_fails

if [ "$failures" -gt 0 ]; then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
