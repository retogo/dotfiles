# ghq + fzf でリポジトリ移動
function cdp() {
  local selected_dir=$(ghq list -p | fzf --reverse)
  if [[ -n "$selected_dir" ]]; then
    cd "$selected_dir"
  fi
}

# ghq 配下リポジトリの追加 worktree 限定で fzf 移動（メイン worktree は除外）
function cdw() {
  local selected_dir
  selected_dir=$(ghq list -p | while IFS= read -r repo; do
    git -C "$repo" worktree list --porcelain 2>/dev/null \
      | awk '/^worktree / {print $2}' \
      | tail -n +2
  done | sort -u | fzf --reverse)
  if [[ -n "$selected_dir" ]]; then
    cd "$selected_dir"
  fi
}

# メモ関数
m(){
  local ts
  ts="$(date '+%F %H:%M')"
  __MEMO_MD+="## ${ts}"$'\n'
  __MEMO_MD+="$(cat)"$'\n\n'
}
m1(){
  local ts
  ts="$(date '+%F %H:%M')"
  __MEMO_MD+="## ${ts}"$'\n'
  __MEMO_MD+="$*"$'\n\n'
}
ml(){ printf "%s" "$__MEMO_MD"; }
mc(){ __MEMO_MD=""; }
ms(){ printf "%s" "$__MEMO_MD" >> "${1:-$HOME/memo.md}"; }
msc(){ ms "$1"; mc; }

# コーディングエージェント CLI の管理（update / version）
function ai() {
  local -ra default_tools=(claude agy codex)
  local subcmd="${1:-}"
  shift 2>/dev/null || true

  case "$subcmd" in
    update)
      local -a targets
      if (( $# == 0 )); then
        targets=("${default_tools[@]}")
      else
        targets=("$@")
      fi

      local -a failed=()
      local cmd
      for cmd in "${targets[@]}"; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
          print -P "%F{yellow}==> ${cmd}: skipped (not installed)%f"
          continue
        fi
        print -P "%F{cyan}==> ${cmd} update%f"
        if ! "$cmd" update; then
          failed+=("$cmd")
        fi
      done

      if (( ${#failed[@]} > 0 )); then
        print -P "%F{red}Failed: ${failed[*]}%f" >&2
        return 1
      fi
      ;;
    version)
      local cmd
      for cmd in "${default_tools[@]}"; do
        command -v "$cmd" >/dev/null 2>&1 || continue
        printf "%-8s %s\n" "$cmd" "$("$cmd" --version 2>&1 | head -n 1)"
      done
      ;;
    *)
      echo "Usage: ai <update [tool...]|version>" >&2
      return 1
      ;;
  esac
}
