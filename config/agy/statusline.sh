#!/bin/bash

# 定数
readonly CACHE_MAX_AGE=5
readonly BAR_WIDTH=10
readonly PERCENT_MAX=100
readonly DEFAULT_TERMINAL_WIDTH=999
readonly TERMINAL_RIGHT_MARGIN=1
readonly BRACKET_WIDTH=2          # "[]"
readonly PROJECT_PREFIX_WIDTH=4   # " 📁 " (絵文字は 2 幅概算)
readonly CWD_PREFIX_WIDTH=3       # " → "
readonly BRANCH_PREFIX_WIDTH=6    # " | 🌿 " (絵文字は 2 幅概算)
readonly SPACE_WIDTH=1
readonly CTX_DEEP_GREEN_MAX=40
readonly CTX_GREEN_MAX=50
readonly CTX_YELLOW_MAX=60
readonly CTX_ORANGE_MAX=70
readonly FIVE_HOUR_WINDOW_SECONDS=18000
readonly WEEKLY_WINDOW_SECONDS=604800
readonly ONE_DAY_SECONDS=86400
readonly PACE_EXCEED_THRESHOLD=20

# ANSI カラーコード
readonly RESET="\033[0m"
readonly GREEN="\033[32m"
readonly YELLOW="\033[33m"
readonly RED="\033[31m"
readonly MAGENTA="\033[35m"
readonly CYAN="\033[36m"
readonly COLOR_DEEP_GREEN="38;5;28"
readonly COLOR_GREEN="38;5;46"
readonly COLOR_YELLOW="38;5;220"
readonly COLOR_ORANGE="38;5;208"
readonly COLOR_RED="38;5;196"
readonly PACE_GREEN_CODE="32"
readonly PACE_RED_CODE="31"

# 入力 JSON を 1 パスで抽出（固定フィールドの後に quota エントリをタブ区切りで続ける）
input=$(cat)
quota_lines=()
{
    IFS= read -r model_name
    IFS= read -r model_effort
    IFS= read -r used_percentage
    IFS= read -r cwd
    IFS= read -r project_dir
    IFS= read -r terminal_width
    IFS= read -r cycle_mode
    IFS= read -r sandbox_enabled
    IFS= read -r running_subagents
    IFS= read -r task_count
    IFS= read -r pending_input_count
    IFS= read -r tool_confirmation_pending
    while IFS= read -r q_line; do
        [ -n "$q_line" ] && quota_lines+=("$q_line")
    done
} <<< "$(
    printf '%s' "$input" | jq -r '
        (.model.display_name // "" | tostring | gsub("\n"; " ")),
        (.model.effort // "" | tostring | gsub("\n"; " ")),
        (.context_window.used_percentage // "" | tostring),
        (.workspace.current_dir // .cwd // "" | tostring | gsub("\n"; " ")),
        (.workspace.project_dir // "" | tostring | gsub("\n"; " ")),
        (.terminal_width // "" | tostring),
        (.cycle_mode // "" | tostring | gsub("\n"; " ")),
        (.sandbox.enabled // false | tostring),
        ([(.subagents // [])[] | select(.status == "running")] | length | tostring),
        (.task_count // 0 | tostring),
        (.pending_input_count // 0 | tostring),
        (.tool_confirmation_pending // false | tostring),
        (
            (.quota // {})
            | to_entries
            | map(select((.value.disabled // false) == false and .value.remaining_fraction != null))
            | .[]
            | [
                (.key | tostring | gsub("[\t\n]"; " ")),
                ((((1 - .value.remaining_fraction) * 100) | round | if . < 0 then 0 elif . > 100 then 100 else . end) | tostring),
                (.value.reset_in_seconds // "" | tostring),
                (.value.reset_time // "" | tostring)
            ]
            | join("\t")
        )
    ' 2>/dev/null
)"

project_name=""
if [ -n "$project_dir" ]; then
    project_name=$(basename "$project_dir")
fi

# キャッシュ設定
cache_id=$(printf '%s\n' "$cwd" | md5 -q 2>/dev/null || printf '%s\n' "$cwd" | md5sum 2>/dev/null | cut -d' ' -f1)
CACHE_FILE="/tmp/statusline-git-cache-${cache_id}"

cache_is_stale() {
    if [ ! -f "$CACHE_FILE" ]; then
        return 0
    fi
    local now file_age age
    now=$(date +%s)
    # GNU stat は -f を「ファイルシステム情報」と解釈して成功してしまうため、GNU 形式を先に試す
    file_age=$(stat -c %Y "$CACHE_FILE" 2>/dev/null || stat -f %m "$CACHE_FILE" 2>/dev/null)
    age=$(( now - file_age ))
    [ "$age" -ge "$CACHE_MAX_AGE" ]
}

# git 情報を取得（git リポジトリの場合のみ）
git_branch=""
git_remote_url=""
git_staged=""
git_modified=""
git_untracked=""
git_ahead=""
git_behind=""

if [ -n "$cwd" ] && git -C "$cwd" rev-parse --git-dir > /dev/null 2>&1; then
    remote_url=$(git -C "$cwd" --no-optional-locks remote get-url origin 2>/dev/null)
    if [ -n "$remote_url" ]; then
        if echo "$remote_url" | grep -q "^git@"; then
            git_remote_url=$(echo "$remote_url" | sed 's|git@\([^:]*\):\(.*\)\.git|https://\1/\2|' | sed 's|git@\([^:]*\):\(.*\)|https://\1/\2|')
        else
            git_remote_url=$(echo "$remote_url" | sed 's|\.git$||')
        fi
    fi

    if cache_is_stale; then
        git_branch=$(git -C "$cwd" --no-optional-locks branch --show-current 2>/dev/null)
        cached_staged=$(git -C "$cwd" --no-optional-locks diff --cached --numstat 2>/dev/null | wc -l | tr -d ' ')
        cached_modified=$(git -C "$cwd" --no-optional-locks diff --numstat 2>/dev/null | wc -l | tr -d ' ')
        cached_untracked=$(git -C "$cwd" --no-optional-locks ls-files --others --exclude-standard 2>/dev/null | wc -l | tr -d ' ')
        cached_ahead=""
        cached_behind=""
        ahead_behind=$(git -C "$cwd" --no-optional-locks rev-list --left-right --count '@{u}...HEAD' 2>/dev/null)
        if [ -n "$ahead_behind" ]; then
            cached_behind=$(echo "$ahead_behind" | cut -f1)
            cached_ahead=$(echo "$ahead_behind" | cut -f2)
        fi
        echo "${git_branch}|${cached_staged}|${cached_modified}|${cached_untracked}|${cached_ahead}|${cached_behind}" > "$CACHE_FILE"
    fi

    if [ -f "$CACHE_FILE" ]; then
        IFS='|' read -r git_branch git_staged git_modified git_untracked git_ahead git_behind < "$CACHE_FILE"
    fi
fi

# 文字を n 回繰り返す。GNU tr はバイト単位で置換するため ▓ などのマルチバイト文字に使えない
repeat_char() {
    local i out=""
    for (( i = 0; i < $2; i++ )); do out+="$1"; done
    printf '%s' "$out"
}

# プログレスバーを構築（10文字、▓=使用済み、░=残り）
build_progress_bar() {
    local pct=${1:-0}
    local color_override=${2:-}
    local filled=$(( pct * BAR_WIDTH / PERCENT_MAX ))
    [ "$filled" -gt "$BAR_WIDTH" ] && filled=$BAR_WIDTH
    local empty=$(( BAR_WIDTH - filled ))

    local bar_color="$color_override"
    if [ -z "$bar_color" ]; then
        if [ "$pct" -le "$CTX_DEEP_GREEN_MAX" ]; then
            bar_color="$COLOR_DEEP_GREEN"
        elif [ "$pct" -le "$CTX_GREEN_MAX" ]; then
            bar_color="$COLOR_GREEN"
        elif [ "$pct" -le "$CTX_YELLOW_MAX" ]; then
            bar_color="$COLOR_YELLOW"
        elif [ "$pct" -le "$CTX_ORANGE_MAX" ]; then
            bar_color="$COLOR_ORANGE"
        else
            bar_color="$COLOR_RED"
        fi
    fi

    local bar="\033[${bar_color}m"
    [ "$filled" -gt 0 ] && bar="${bar}$(repeat_char "▓" "$filled")"
    [ "$empty" -gt 0 ] && bar="${bar}${RESET}$(repeat_char "░" "$empty")"
    bar="${bar}${RESET}"
    printf "%b" "$bar"
}

# OSC 8 クリッカブルリンクを構築
make_link() {
    local url=$1
    local text=$2
    printf '\e]8;;%s\a%s\e]8;;\a' "$url" "$text"
}

# ISO 8601 UTC 文字列を epoch 秒に変換（GNU / BSD 両対応）
parse_iso_epoch() {
    local iso=$1
    date -d "$iso" +%s 2>/dev/null \
        || date -j -u -f "%Y-%m-%dT%H:%M:%SZ" "${iso%.*Z}Z" +%s 2>/dev/null
}

# epoch 秒を指定フォーマットのローカル時刻文字列に変換（GNU / BSD 両対応）
format_epoch() {
    local epoch=$1 fmt=$2
    date -d "@$epoch" "+$fmt" 2>/dev/null \
        || date -r "$epoch" "+$fmt" 2>/dev/null
}

# quota バケット ID を短い表示ラベルへ変換
short_quota_label() {
    local bucket_id=$1
    case "$bucket_id" in
        *weekly*|*7d*) printf '7d' ;;
        *5h*|*five_hour*) printf '5h' ;;
        *) printf '%s' "$bucket_id" ;;
    esac
}

# ---- 1行目: [model effort] 📁 {project} → {cwd} | 🌿 {branch} {push} ----
avail=$(( ${terminal_width:-${COLUMNS:-$DEFAULT_TERMINAL_WIDTH}} - TERMINAL_RIGHT_MARGIN ))

model_disp="${model_name:-"--"}"
model_disp="${model_disp/ (1M context)/ 1M}"

# display_name に effort が含まれていない場合だけ末尾に添える
effort_suffix=""
if [ -n "$model_effort" ]; then
    model_lower=$(printf '%s' "$model_disp" | tr '[:upper:]' '[:lower:]')
    effort_lower=$(printf '%s' "$model_effort" | tr '[:upper:]' '[:lower:]')
    case "$model_lower" in
        *"(${effort_lower})"*) ;;
        *) effort_suffix=" ${model_effort}" ;;
    esac
fi

push_plain=""
[ "$git_ahead" -gt 0 ] 2>/dev/null && push_plain="↑${git_ahead}"
[ "$git_behind" -gt 0 ] 2>/dev/null && push_plain="${push_plain}↓${git_behind}"

git_marker=""
[ "$git_staged" -gt 0 ] 2>/dev/null && git_marker="${git_marker} +${git_staged}"
[ "$git_modified" -gt 0 ] 2>/dev/null && git_marker="${git_marker} ~${git_modified}"
[ "$git_untracked" -gt 0 ] 2>/dev/null && git_marker="${git_marker} ?${git_untracked}"

cwd_name=""
if [ -n "$cwd" ] && [ "$cwd" != "$project_dir" ]; then
    cwd_name=$(basename "$cwd")
fi

branch_w=0
if [ -n "$git_branch" ]; then
    branch_w=$(( BRANCH_PREFIX_WIDTH + ${#git_branch} ))
    [ -n "$git_marker" ] && branch_w=$(( branch_w + ${#git_marker} ))
    [ -n "$push_plain" ] && branch_w=$(( branch_w + SPACE_WIDTH + ${#push_plain} ))
fi

used=$(( BRACKET_WIDTH + ${#model_disp} + ${#effort_suffix} + branch_w ))
# 必須要素が溢れるなら末尾の " (...)" を落とし、まだ溢れるなら先頭語だけに短縮
if [ "$used" -gt "$avail" ]; then
    model_disp="${model_disp% (*}"
    used=$(( BRACKET_WIDTH + ${#model_disp} + ${#effort_suffix} + branch_w ))
fi
if [ "$used" -gt "$avail" ]; then
    model_disp="${model_disp%% *}"
    used=$(( BRACKET_WIDTH + ${#model_disp} + ${#effort_suffix} + branch_w ))
fi

show_project=0
show_cwd=0
if [ -n "$project_name" ] && [ $(( used + PROJECT_PREFIX_WIDTH + ${#project_name} )) -le "$avail" ]; then
    show_project=1
    used=$(( used + PROJECT_PREFIX_WIDTH + ${#project_name} ))
fi
if [ -n "$cwd_name" ] && [ "$show_project" -eq 1 ] && [ $(( used + CWD_PREFIX_WIDTH + ${#cwd_name} )) -le "$avail" ]; then
    show_cwd=1
fi

line1="[${model_disp}${effort_suffix}]"
if [ "$show_project" -eq 1 ]; then
    if [ -n "$git_remote_url" ]; then
        project_display=$(make_link "$git_remote_url" "$project_name")
    else
        project_display="$project_name"
    fi
    line1="${line1} 📁 ${project_display}"
    if [ "$show_cwd" -eq 1 ]; then
        line1="${line1} → ${YELLOW}${cwd_name}${RESET}"
    fi
fi

if [ -n "$git_branch" ]; then
    if [ "$git_staged" -gt 0 ] 2>/dev/null || [ "$git_modified" -gt 0 ] 2>/dev/null || [ "$git_untracked" -gt 0 ] 2>/dev/null; then
        branch_color="$YELLOW"
    else
        branch_color="$GREEN"
    fi

    if [ -n "$git_remote_url" ]; then
        branch_text=$(make_link "${git_remote_url}/tree/${git_branch}" "$git_branch")
    else
        branch_text="$git_branch"
    fi
    line1="${line1} | 🌿 ${branch_color}${branch_text}${git_marker}${RESET}"

    push_status=""
    [ "$git_ahead" -gt 0 ] 2>/dev/null && push_status="${CYAN}↑${git_ahead}${RESET}"
    [ "$git_behind" -gt 0 ] 2>/dev/null && push_status="${push_status}${RED}↓${git_behind}${RESET}"
    [ -n "$push_status" ] && line1="${line1} ${push_status}"
fi

# ---- 2行目: Context window usage プログレスバー + Quota ----
pct="${used_percentage%%.*}"
if [ -n "$pct" ] && [ "$pct" -ge 0 ] 2>/dev/null; then
    bar=$(build_progress_bar "$pct")
    line2="Context: ${bar} ${pct}%"
else
    line2="Context: --"
fi

# Quota 表示を追加（複数の短縮ラベルが衝突する場合だけ元のバケット ID を使う）
if [ "${#quota_lines[@]}" -gt 0 ]; then
    q_ids=()
    q_useds=()
    q_rems=()
    q_times=()
    q_short_labels=()
    for q_entry in "${quota_lines[@]}"; do
        IFS=$'\t' read -r q_id q_used q_rem q_time <<< "$q_entry"
        q_ids+=("$q_id")
        q_useds+=("$q_used")
        q_rems+=("$q_rem")
        q_times+=("$q_time")
        q_short_labels+=("$(short_quota_label "$q_id")")
    done

    now_epoch=$(date +%s)
    for (( idx = 0; idx < ${#q_ids[@]}; idx++ )); do
        q_id="${q_ids[$idx]}"
        q_used="${q_useds[$idx]}"
        q_rem="${q_rems[$idx]}"
        q_time="${q_times[$idx]}"
        q_label="${q_short_labels[$idx]}"

        # 短縮ラベルの重複チェック（bash 3.2 互換のため連想配列を使わない）
        dup_count=0
        for other_label in "${q_short_labels[@]}"; do
            [ "$other_label" = "$q_label" ] && dup_count=$(( dup_count + 1 ))
        done
        [ "$dup_count" -gt 1 ] && q_label="$q_id"

        q_rem_int="${q_rem%%.*}"
        pace_color=""
        if [ -n "$q_rem_int" ] && [ "$q_rem_int" -gt 0 ] 2>/dev/null; then
            window_seconds="$FIVE_HOUR_WINDOW_SECONDS"
            case "$q_id" in
                *weekly*|*7d*) window_seconds="$WEEKLY_WINDOW_SECONDS" ;;
                *)
                    if [ "$q_rem_int" -gt "$FIVE_HOUR_WINDOW_SECONDS" ]; then
                        window_seconds="$WEEKLY_WINDOW_SECONDS"
                    fi
                    ;;
            esac
            if [ "$q_rem_int" -le "$window_seconds" ]; then
                elapsed=$(( window_seconds - q_rem_int ))
                ideal_pct=$(( elapsed * PERCENT_MAX / window_seconds ))
                diff_pct=$(( q_used - ideal_pct ))
                if [ "$diff_pct" -gt "$PACE_EXCEED_THRESHOLD" ]; then
                    pace_color="$PACE_RED_CODE"
                else
                    pace_color="$PACE_GREEN_CODE"
                fi
            fi
        fi

        q_bar=$(build_progress_bar "$q_used" "$pace_color")
        q_display="${q_label}: ${q_bar} ${q_used}%"

        reset_epoch=""
        if [ -n "$q_time" ]; then
            reset_epoch=$(parse_iso_epoch "$q_time")
        fi
        if [ -z "$reset_epoch" ] && [ -n "$q_rem_int" ] && [ "$q_rem_int" -gt 0 ] 2>/dev/null; then
            reset_epoch=$(( now_epoch + q_rem_int ))
        fi
        if [ -n "$reset_epoch" ]; then
            reset_fmt='%H:%M'
            if [ -n "$q_rem_int" ] && [ "$q_rem_int" -gt "$ONE_DAY_SECONDS" ] 2>/dev/null; then
                reset_fmt='%m/%d %H:%M'
            fi
            reset_str=$(format_epoch "$reset_epoch" "$reset_fmt")
            [ -n "$reset_str" ] && q_display="${q_display} →${reset_str}"
        fi

        line2="${line2}  ${q_display}"
    done
fi

# agy 固有ステータス（デフォルトでないアクティブ状態のみ表示）
badges=()
if [ -n "$cycle_mode" ]; then
    case "$cycle_mode" in
        plan)         badges+=("${CYAN}[plan]${RESET}") ;;
        accept-edits) badges+=("${MAGENTA}[accept-edits]${RESET}") ;;
        auto)         badges+=("${YELLOW}[auto]${RESET}") ;;
        *)            badges+=("[${cycle_mode}]") ;;
    esac
fi
[ "$sandbox_enabled" = "true" ] && badges+=("${GREEN}[sandbox]${RESET}")
[ "$running_subagents" -gt 0 ] 2>/dev/null && badges+=("${CYAN}sub:${running_subagents}${RESET}")
[ "$task_count" -gt 0 ] 2>/dev/null && badges+=("${CYAN}task:${task_count}${RESET}")
[ "$pending_input_count" -gt 0 ] 2>/dev/null && badges+=("${YELLOW}queued:${pending_input_count}${RESET}")
[ "$tool_confirmation_pending" = "true" ] && badges+=("${RED}⚠ confirm${RESET}")

if [ "${#badges[@]}" -gt 0 ]; then
    badge_str="${badges[0]}"
    for (( idx = 1; idx < ${#badges[@]}; idx++ )); do
        badge_str="${badge_str} ${badges[$idx]}"
    done
    line2="${line2}  ${badge_str}"
fi

printf "%b\n%b\n" "$line1" "$line2"
