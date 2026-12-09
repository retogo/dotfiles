#!/usr/bin/env bash
# bootstrap-env.sh のテスト。`bash scripts/bootstrap-env.test.sh` で実行する
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")" && pwd)/bootstrap-env.sh"
failures=0

fail() {
  echo "FAIL: $1"
  failures=$((failures + 1))
}

test_selects_workstation_outside_containers() {
  local root output
  root="$(mktemp -d)"
  output="$(bash "$SCRIPT" "$root")"
  [ "$output" = "workstation" ] || fail "outside containers prints [$output]"
  rm -rf "$root"
}

test_selects_nothing_in_docker() {
  local root output
  root="$(mktemp -d)"
  touch "$root/.dockerenv"
  output="$(bash "$SCRIPT" "$root")"
  [ -z "$output" ] || fail "in docker prints [$output]"
  rm -rf "$root"
}

test_selects_nothing_in_podman() {
  local root output
  root="$(mktemp -d)"
  mkdir -p "$root/run"
  touch "$root/run/.containerenv"
  output="$(bash "$SCRIPT" "$root")"
  [ -z "$output" ] || fail "in podman prints [$output]"
  rm -rf "$root"
}

test_selects_workstation_outside_containers
test_selects_nothing_in_docker
test_selects_nothing_in_podman

if [ "$failures" -gt 0 ]; then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
