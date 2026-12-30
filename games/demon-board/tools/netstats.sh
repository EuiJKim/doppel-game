#!/usr/bin/env bash
# 서버가 화면으로 보내는 소식(RemoteEvent)의 크기와 빈도를 흉내 엔진에서 잰다.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
rojo build default.project.json -o build/DemonBoard.rbxl >/dev/null
lune run tools/netstats.luau
