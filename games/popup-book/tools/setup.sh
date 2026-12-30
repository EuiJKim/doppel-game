#!/usr/bin/env bash
# 검사 도구를 준비한다(처음 한 번). 결과물은 tools/.cache 에 두고 깃에는 올리지 않는다.
#   1) rojo, stylua, selene, lune 을 cargo 로 설치한다(이미 있으면 건너뛴다).
#   2) Roblox 타입 정의(globalTypes.d.luau)를 받는다.
#   3) Luau 공식 분석기 소스를 받아 타입 검사기(rbxcheck)를 빌드한다. C++ 컴파일러와 cmake 가 필요하다.
# Luau 소스를 이미 가지고 있으면 LUAU_DIR=<폴더> 를 주면 내려받지 않는다.
set -euo pipefail
cd "$(dirname "$0")"
CACHE="$(pwd)/.cache"
RAW="https://raw.githubusercontent.com"
LUAU="${LUAU_DIR:-$CACHE/luau}"
mkdir -p "$CACHE/build"

echo "== 명령줄 도구"
install_tool() { # 이름, 버전, 추가 옵션...
	local name="$1" version="$2"
	shift 2
	if command -v "$name" >/dev/null 2>&1; then
		echo "$name: 이미 있음"
	else
		cargo install --locked "$name" --version "$version" "$@"
	fi
}
install_tool rojo 7.8.1
install_tool stylua 2.7.0 --features luau
install_tool selene 0.33.0
install_tool lune 0.11.2

echo "== Roblox 타입 정의"
if [ ! -s "$CACHE/globalTypes.d.luau" ]; then
	curl -fsSL --retry 3 -o "$CACHE/globalTypes.d.luau" "$RAW/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau"
fi

echo "== Luau 소스"
fetch() { # 저장소 안 경로 하나를 받는다. 없는 파일이면 조용히 실패한다.
	local path="$1"
	[ -s "$LUAU/$path" ] && return 0
	mkdir -p "$LUAU/$(dirname "$path")"
	curl -fsSL --retry 2 -o "$LUAU/$path" "$RAW/luau-lang/luau/master/$path" 2>/dev/null || { rm -f "$LUAU/$path"; return 1; }
}
MODULES="Ast Common Bytecode Compiler Config Analysis VM CLI Require"
if [ -z "${LUAU_DIR:-}" ]; then
	mkdir -p "$LUAU"
	fetch Sources.cmake
	fetch LICENSE.txt
	# Sources.cmake 에 적힌 파일 가운데 검사기에 필요한 모듈의 것만 받는다.
	for path in $(grep -oE "(${MODULES// /|})/(include|src)/[A-Za-z0-9_/.]+\.(h|cpp)" "$LUAU/Sources.cmake" | sort -u); do
		fetch "$path" || echo "받지 못함: $path"
	done
	# Sources.cmake 에 빠져 있는 헤더는 #include 를 따라가며 마저 받는다(검사기가 쓰지 않는 모듈의 것은 없어도 된다).
	for _round in 1 2 3; do
		got=0
		for header in $(grep -rhoE '#include "Luau/[A-Za-z0-9_]+\.h"' "$LUAU" | sed -E 's/.*"Luau\/(.*)"/\1/' | sort -u); do
			ls "$LUAU"/*/include/Luau/"$header" >/dev/null 2>&1 && continue
			for module in $MODULES; do
				if fetch "$module/include/Luau/$header"; then
					got=1
					break
				fi
			done
		done
		for module in $MODULES; do
			[ -d "$LUAU/$module/src" ] || continue
			for header in $(grep -hoE '#include "[A-Za-z0-9_]+\.h"' "$LUAU/$module/src"/* | sed -E 's/.*"(.*)"/\1/' | sort -u); do
				[ -s "$LUAU/$module/src/$header" ] && continue
				ls "$LUAU"/*/include/"$header" "$LUAU"/VM/src/"$header" >/dev/null 2>&1 && continue
				fetch "$module/src/$header" && got=1
			done
		done
		[ "$got" -eq 0 ] && break
	done
fi

echo "== rbxcheck 빌드"
cmake -S rbxcheck -B "$CACHE/build" -DLUAU_DIR="$LUAU" -DCMAKE_BUILD_TYPE=Release >/dev/null
cmake --build "$CACHE/build" -j "$(nproc 2>/dev/null || echo 2)" | tail -3
cp "$CACHE/build/rbxcheck" "$CACHE/rbxcheck"
echo "준비 끝: $CACHE/rbxcheck"
