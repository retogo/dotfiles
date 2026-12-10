#!/usr/bin/env bash
# statusline.sh のテスト。`bash config/agents/antigravity/statusline.test.sh` で実行する
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")" && pwd)/statusline.sh"
failures=0

fail() {
  echo "FAIL: $1"
  failures=$((failures + 1))
}

# ANSI エスケープシーケンスと OSC 8 リンクを除去してプレーンテキストにする
strip_ansi() {
  sed -E $'s/\x1b\\]8;;[^\x07]*\x07//g; s/\x1b\\[[0-9;]*m//g'
}

assert_contains() {
  local haystack="$1" needle="$2" label="$3"
  case "$haystack" in
    *"$needle"*) ;;
    *) fail "$label: expected to contain [$needle], got [$haystack]" ;;
  esac
}

assert_not_contains() {
  local haystack="$1" needle="$2" label="$3"
  case "$haystack" in
    *"$needle"*) fail "$label: expected NOT to contain [$needle], got [$haystack]" ;;
    *) ;;
  esac
}

test_basic_output_with_model_project_and_context() {
  local dir output plain line1 line2
  dir="$(mktemp -d)"
  mkdir -p "$dir/my-project"
  output="$(
    printf '%s' '{
      "model": {"id": "gemini-4-neon", "display_name": "Gemini 4 Neon (High)", "effort": "high"},
      "workspace": {"current_dir": "'"$dir/my-project"'", "project_dir": "'"$dir/my-project"'"},
      "context_window": {"used_percentage": 35.4},
      "terminal_width": 120
    }' | bash "$SCRIPT"
  )"
  plain="$(printf '%s\n' "$output" | strip_ansi)"
  line1="$(printf '%s\n' "$plain" | sed -n '1p')"
  line2="$(printf '%s\n' "$plain" | sed -n '2p')"

  assert_contains "$line1" "[Gemini 4 Neon (High)]" "line1 model"
  assert_contains "$line1" "📁 my-project" "line1 project"
  assert_contains "$line2" "Context: ▓▓▓░░░░░░░ 35%" "line2 context bar and pct"
  rm -rf "$dir"
}

test_null_model_and_context_before_first_response() {
  local output plain line1 line2
  output="$(
    printf '%s' '{
      "model": null,
      "workspace": {"current_dir": "", "project_dir": ""},
      "context_window": {"used_percentage": null},
      "terminal_width": 120
    }' | bash "$SCRIPT"
  )"
  plain="$(printf '%s\n' "$output" | strip_ansi)"
  line1="$(printf '%s\n' "$plain" | sed -n '1p')"
  line2="$(printf '%s\n' "$plain" | sed -n '2p')"

  [ "$line1" = "[--]" ] || fail "null model line1: got [$line1]"
  [ "$line2" = "Context: --" ] || fail "null context line2: got [$line2]"
}

test_cwd_suffix_and_width_truncation() {
  local dir output plain line1
  dir="$(mktemp -d)"
  mkdir -p "$dir/my-project/packages/subdir"

  # 十分な幅があれば project と cwd suffix の両方を表示
  output="$(
    printf '%s' '{
      "model": {"display_name": "Gemini 4 Neon (High)"},
      "workspace": {"current_dir": "'"$dir/my-project/packages/subdir"'", "project_dir": "'"$dir/my-project"'"},
      "context_window": {"used_percentage": 10},
      "terminal_width": 120
    }' | bash "$SCRIPT"
  )"
  line1="$(printf '%s\n' "$output" | strip_ansi | sed -n '1p')"
  assert_contains "$line1" "📁 my-project → subdir" "wide shows project and cwd suffix"

  # 幅が中程度なら cwd suffix だけ落とす（"[Gemini 4 Neon (High)] 📁 my-project" = 22 + 4 + 10 = 36）
  output="$(
    printf '%s' '{
      "model": {"display_name": "Gemini 4 Neon (High)"},
      "workspace": {"current_dir": "'"$dir/my-project/packages/subdir"'", "project_dir": "'"$dir/my-project"'"},
      "context_window": {"used_percentage": 10},
      "terminal_width": 40
    }' | bash "$SCRIPT"
  )"
  line1="$(printf '%s\n' "$output" | strip_ansi | sed -n '1p')"
  assert_contains "$line1" "📁 my-project" "medium keeps project"
  assert_not_contains "$line1" "→ subdir" "medium drops cwd suffix"

  # 幅が狭ければ project も落とし、モデル名末尾の (High) も落とす
  output="$(
    printf '%s' '{
      "model": {"display_name": "Gemini 4 Neon (High)"},
      "workspace": {"current_dir": "'"$dir/my-project/packages/subdir"'", "project_dir": "'"$dir/my-project"'"},
      "context_window": {"used_percentage": 10},
      "terminal_width": 18
    }' | bash "$SCRIPT"
  )"
  line1="$(printf '%s\n' "$output" | strip_ansi | sed -n '1p')"
  [ "$line1" = "[Gemini 4 Neon]" ] || fail "narrow trims effort suffix: got [$line1]"

  # さらに狭ければ先頭語だけにする
  output="$(
    printf '%s' '{
      "model": {"display_name": "Gemini 4 Neon (High)"},
      "workspace": {"current_dir": "'"$dir/my-project"'", "project_dir": "'"$dir/my-project"'"},
      "context_window": {"used_percentage": 10},
      "terminal_width": 12
    }' | bash "$SCRIPT"
  )"
  line1="$(printf '%s\n' "$output" | strip_ansi | sed -n '1p')"
  [ "$line1" = "[Gemini]" ] || fail "very narrow trims to first word: got [$line1]"

  rm -rf "$dir"
}

test_git_status_markers_links_and_ahead_behind() {
  local dir remote repo output plain line1
  dir="$(mktemp -d)"
  remote="$dir/remote.git"
  repo="$dir/demo-repo"

  git init --bare -q "$remote"
  git init -q -b main "$repo"
  git -C "$repo" config user.email "test@example.com"
  git -C "$repo" config user.name "Test User"
  printf 'hello\n' >"$repo/a.txt"
  printf 'world\n' >"$repo/b.txt"
  git -C "$repo" add a.txt b.txt
  git -C "$repo" commit -q -m "init"
  git -C "$repo" remote add origin "$remote"
  git -C "$repo" push -q -u origin main
  # リモート URL を SSH 形式に差し替えて OSC 8 リンク変換を検証（tracking ref は残る）
  git -C "$repo" remote set-url origin "git@github.com:example/demo-repo.git"

  # 1) clean 状態: 緑ブランチ + OSC 8 リンク
  output="$(
    printf '%s' '{
      "model": {"display_name": "Gemini 4 Neon"},
      "workspace": {"current_dir": "'"$repo"'", "project_dir": "'"$repo"'"},
      "context_window": {"used_percentage": 20},
      "terminal_width": 120
    }' | bash "$SCRIPT"
  )"
  line1="$(printf '%s\n' "$output" | sed -n '1p')"
  assert_contains "$line1" $'\e]8;;https://github.com/example/demo-repo\ademo-repo\e]8;;\a' "project OSC 8 link"
  assert_contains "$line1" $'\e]8;;https://github.com/example/demo-repo/tree/main\amain\e]8;;\a' "branch OSC 8 link"
  assert_contains "$line1" $'\033[32m' "clean branch is green"

  # キャッシュを削除して dirty + ahead 状態を作成
  local cache_id
  cache_id="$(printf '%s\n' "$repo" | md5sum | cut -d' ' -f1)"
  rm -f "/tmp/statusline-git-cache-${cache_id}"

  # ahead +1 コミット、staged +1、modified +1、untracked +1 を作る
  printf 'committed\n' >>"$repo/a.txt"
  git -C "$repo" commit -q -am "ahead"
  printf 'staged\n' >"$repo/staged.txt"
  git -C "$repo" add staged.txt
  printf 'modified\n' >>"$repo/b.txt"
  printf 'untracked\n' >"$repo/new.txt"

  output="$(
    printf '%s' '{
      "model": {"display_name": "Gemini 4 Neon"},
      "workspace": {"current_dir": "'"$repo"'", "project_dir": "'"$repo"'"},
      "context_window": {"used_percentage": 20},
      "terminal_width": 120
    }' | bash "$SCRIPT"
  )"
  line1="$(printf '%s\n' "$output" | sed -n '1p')"
  plain="$(printf '%s\n' "$line1" | strip_ansi)"
  assert_contains "$line1" $'\033[33m' "dirty branch is yellow"
  assert_contains "$plain" "🌿 main +1 ~1 ?1 ↑1" "dirty markers and ahead count"

  rm -f "/tmp/statusline-git-cache-${cache_id}"
  rm -rf "$dir"
}

test_quota_display_pace_coloring_and_disabled_filter() {
  local output plain line2

  # 1) weekly / disabled バケットは除外し、正常ペースの 5h バケットは緑表示
  output="$(
    TZ=UTC bash "$SCRIPT" <<'EOF'
{
  "model": {"display_name": "Gemini 4 Neon"},
  "workspace": {"current_dir": "", "project_dir": ""},
  "context_window": {"used_percentage": 15},
  "quota": {
    "gemini-5h": {
      "remaining_fraction": 0.80,
      "reset_time": "2026-07-06T12:00:00Z",
      "reset_in_seconds": 9000
    },
    "gemini-weekly": {
      "remaining_fraction": 0.94,
      "reset_time": "2026-07-06T07:50:32Z",
      "reset_in_seconds": 560580
    },
    "3p-weekly": {
      "remaining_fraction": 0.90,
      "reset_time": "2026-07-06T07:50:32Z",
      "reset_in_seconds": 560580
    },
    "legacy-bucket": {
      "remaining_fraction": 0.10,
      "reset_time": "2026-07-06T07:50:32Z",
      "reset_in_seconds": 1000,
      "disabled": true
    }
  },
  "terminal_width": 120
}
EOF
  )"
  line2="$(printf '%s\n' "$output" | sed -n '2p')"
  plain="$(printf '%s\n' "$line2" | strip_ansi)"
  assert_contains "$plain" "5h: ▓▓░░░░░░░░ 20% →12:00" "5h quota within pace"
  assert_contains "$line2" $'\033[32m' "5h quota within pace is green"
  assert_not_contains "$plain" "weekly" "weekly buckets are hidden"
  assert_not_contains "$plain" "7d:" "7d label is hidden"
  assert_not_contains "$plain" "legacy-bucket" "disabled bucket is hidden"

  # 2) 5h バケット（ペース超過: 経過 20% に対して使用率 60% → diff 40 > 20 で赤、24h 以内 → HH:MM）
  output="$(
    TZ=UTC bash "$SCRIPT" <<'EOF'
{
  "model": {"display_name": "Gemini 4 Neon"},
  "workspace": {"current_dir": "", "project_dir": ""},
  "context_window": {"used_percentage": 15},
  "quota": {
    "gemini-5h": {
      "remaining_fraction": 0.40,
      "reset_time": "2026-07-06T14:30:00Z",
      "reset_in_seconds": 14400
    }
  },
  "terminal_width": 120
}
EOF
  )"
  line2="$(printf '%s\n' "$output" | sed -n '2p')"
  plain="$(printf '%s\n' "$line2" | strip_ansi)"
  assert_contains "$plain" "5h: ▓▓▓▓▓▓░░░░ 60% →14:30" "5h quota label, bar, pct, reset time"
  assert_contains "$line2" $'\033[31m' "over-pace quota is red"
}

test_agy_specific_badges_shown_only_when_active() {
  local output plain line2

  # 1) デフォルト状態: 固有バッジは一切表示しない
  output="$(
    bash "$SCRIPT" <<'EOF'
{
  "model": {"display_name": "Gemini 4 Neon"},
  "workspace": {"current_dir": "", "project_dir": ""},
  "context_window": {"used_percentage": 20},
  "sandbox": {"enabled": false},
  "subagents": [{"name": "research", "role": "Researcher", "status": "completed"}],
  "task_count": 0,
  "pending_input_count": 0,
  "tool_confirmation_pending": false,
  "terminal_width": 120
}
EOF
  )"
  line2="$(printf '%s\n' "$output" | strip_ansi | sed -n '2p')"
  [ "$line2" = "Context: ▓▓░░░░░░░░ 20%" ] || fail "default state should show no extra badges: got [$line2]"

  # 2) アクティブ状態: 必要なバッジだけ表示
  output="$(
    bash "$SCRIPT" <<'EOF'
{
  "model": {"display_name": "Gemini 4 Neon"},
  "workspace": {"current_dir": "", "project_dir": ""},
  "context_window": {"used_percentage": 20},
  "cycle_mode": "plan",
  "sandbox": {"enabled": true},
  "subagents": [
    {"name": "r1", "role": "Researcher", "status": "running"},
    {"name": "r2", "role": "Reviewer", "status": "running"},
    {"name": "r3", "role": "Done", "status": "completed"}
  ],
  "task_count": 1,
  "pending_input_count": 2,
  "tool_confirmation_pending": true,
  "terminal_width": 140
}
EOF
  )"
  line2="$(printf '%s\n' "$output" | strip_ansi | sed -n '2p')"
  assert_contains "$line2" "[plan]" "shows cycle_mode plan"
  assert_contains "$line2" "[sandbox]" "shows sandbox when enabled"
  assert_contains "$line2" "sub:2" "counts only running subagents"
  assert_contains "$line2" "task:1" "shows running task count"
  assert_contains "$line2" "queued:2" "shows pending input count"
  assert_contains "$line2" "⚠ confirm" "shows tool confirmation pending"
}

test_context_bar_color_thresholds() {
  local pct expected_color output line2
  for spec in "40:38;5;28" "50:38;5;46" "60:38;5;220" "70:38;5;208" "71:38;5;196"; do
    pct="${spec%%:*}"
    expected_color="${spec#*:}"
    output="$(
      printf '{"model":{"display_name":"M"},"workspace":{"current_dir":"","project_dir":""},"context_window":{"used_percentage":%s},"terminal_width":120}' "$pct" \
        | bash "$SCRIPT"
    )"
    line2="$(printf '%s\n' "$output" | sed -n '2p')"
    assert_contains "$line2" $'\033['"${expected_color}m" "context bar color at ${pct}%"
  done
}

test_duplicate_short_quota_labels_fall_back_to_bucket_ids() {
  local output plain line2
  output="$(
    TZ=UTC bash "$SCRIPT" <<'EOF'
{
  "model": {"display_name": "Gemini 4 Neon"},
  "workspace": {"current_dir": "", "project_dir": ""},
  "context_window": {"used_percentage": 10},
  "quota": {
    "3p-5h": {
      "remaining_fraction": 0.80,
      "reset_time": "2026-07-06T12:00:00Z",
      "reset_in_seconds": 9000
    },
    "gemini-5h": {
      "remaining_fraction": 0.90,
      "reset_time": "2026-07-06T12:00:00Z",
      "reset_in_seconds": 9000
    },
    "gemini-weekly": {
      "remaining_fraction": 0.70,
      "reset_time": "2026-07-06T07:50:32Z",
      "reset_in_seconds": 500000
    }
  },
  "terminal_width": 160
}
EOF
  )"
  line2="$(printf '%s\n' "$output" | strip_ansi | sed -n '2p')"
  assert_contains "$line2" "gemini-5h:" "keeps original id on collision (gemini-5h)"
  assert_contains "$line2" "3p-5h:" "keeps original id on collision (3p-5h)"
  assert_not_contains "$line2" "weekly" "weekly bucket is omitted"
  case "$line2" in
    *"gemini-5h:"*"3p-5h:"*) ;;
    *) fail "gemini quota should appear left of 3p quota: got [$line2]" ;;
  esac
}

test_model_effort_appended_only_when_not_in_display_name() {
  local output line1

  # display_name に effort が含まれていなければ末尾に添える
  output="$(
    bash "$SCRIPT" <<'EOF'
{
  "model": {"display_name": "Gemini 4 Pro", "effort": "high"},
  "workspace": {"current_dir": "", "project_dir": ""},
  "context_window": {"used_percentage": 10},
  "terminal_width": 120
}
EOF
  )"
  line1="$(printf '%s\n' "$output" | strip_ansi | sed -n '1p')"
  [ "$line1" = "[Gemini 4 Pro high]" ] || fail "effort should be appended: got [$line1]"

  # display_name に (High) 等が既にあれば重複させない
  output="$(
    bash "$SCRIPT" <<'EOF'
{
  "model": {"display_name": "Gemini 4 Neon (High)", "effort": "high"},
  "workspace": {"current_dir": "", "project_dir": ""},
  "context_window": {"used_percentage": 10},
  "terminal_width": 120
}
EOF
  )"
  line1="$(printf '%s\n' "$output" | strip_ansi | sed -n '1p')"
  [ "$line1" = "[Gemini 4 Neon (High)]" ] || fail "effort should not duplicate: got [$line1]"
}

test_basic_output_with_model_project_and_context
test_null_model_and_context_before_first_response
test_cwd_suffix_and_width_truncation
test_git_status_markers_links_and_ahead_behind
test_quota_display_pace_coloring_and_disabled_filter
test_agy_specific_badges_shown_only_when_active
test_context_bar_color_thresholds
test_duplicate_short_quota_labels_fall_back_to_bucket_ids
test_model_effort_appended_only_when_not_in_display_name

if [ "$failures" -gt 0 ]; then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
