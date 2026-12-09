#!/usr/bin/env bash
# mise bootstrap に重ねる config environment の名前を出力する。
# コンテナ（devcontainer）では何も重ねず最小構成に、それ以外（macOS・VM）では
# mise.workstation.toml を重ねて開発環境の全部を揃える
# 使い方: bootstrap-env.sh [ルートディレクトリ]（既定は /。テストで差し替える）
set -euo pipefail

readonly WORKSTATION_ENV=workstation

root="${1:-/}"

if [ -e "$root/.dockerenv" ] || [ -e "$root/run/.containerenv" ]; then
  exit 0
fi

echo "$WORKSTATION_ENV"
