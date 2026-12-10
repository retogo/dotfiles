#!/usr/bin/env bash
# 標準入力の各行の配置先のうち、symlink でない既存のファイル・ディレクトリを <配置先>.backup に移す。
# mise dotfiles apply は symlink の配置先にある実ファイルを --force なしでは置き換えず、
# --force では退避せずに消すため、apply の前に退避しておく。先頭の ~ は $HOME に展開する。
# symlink は mise が張り替えるので触らない。退避先が 1 つでも既にあるときは何も変えずに失敗する
set -euo pipefail

readonly BACKUP_SUFFIX=.backup

targets=()
paths=()
while IFS= read -r target; do
  path="${target/#\~/$HOME}"
  if [ -L "$path" ] || [ ! -e "$path" ]; then
    continue
  fi
  backup="$path$BACKUP_SUFFIX"
  if [ -e "$backup" ] || [ -L "$backup" ]; then
    echo "backup already exists: $backup" >&2
    exit 1
  fi
  targets+=("$target")
  paths+=("$path")
done

for i in "${!paths[@]}"; do
  mv "${paths[$i]}" "${paths[$i]}$BACKUP_SUFFIX"
  echo "backed up: ${targets[$i]} -> ${targets[$i]}$BACKUP_SUFFIX"
done
