#!/bin/sh
# 런타임 점검: 모양(stylua) · 정적 검사(selene) · 시험(lune) · 빌드(rojo). roblox-runtime-anim 폴더에서 실행한다.
set -e
cd "$(dirname "$0")"
stylua --check src tests
selene src tests/run.luau
lune run tests/run.luau
rojo build -o "${TMPDIR:-/tmp}/animkit-check.rbxm"
echo "모두 통과"
