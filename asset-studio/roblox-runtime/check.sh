#!/usr/bin/env bash
# 형식(StyLua), 린트(Selene), 단위 시험(Lune), 그리고 Rojo 로 견본 장소가 빌드되는지 본다.
#   bash check.sh
set -u -o pipefail
cd "$(dirname "$0")"
fail=0
echo "== stylua"
stylua --check src tests/run.luau tests/MockEngine.luau example || fail=1
echo "== selene"
selene src tests/run.luau tests/MockEngine.luau example 2>&1 | tail -5 || fail=1
echo "== lune"
lune run tests/run.luau | tail -3 || fail=1
echo "== rojo build"
mkdir -p out
rojo build default.project.json -o out/AssetKit.rbxm || fail=1
rojo build example.project.json -o out/AssetKitDemo.rbxl || fail=1
if [ $fail -eq 0 ]; then echo "CHECK OK"; else echo "CHECK FAILED"; fi
exit $fail
