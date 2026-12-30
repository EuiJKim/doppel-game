#!/usr/bin/env bash
# asset-studio 의 공용 라이브러리를 이 게임 안으로 복사한다(폴더 격리: 게임은 복사본만 쓴다).
#   bash tools/sync_kit.sh
# 복사본은 저장소에 넣는다. 원본이 바뀌면 다시 돌리고 시험한다.
set -euo pipefail
cd "$(dirname "$0")/.."
STUDIO="../../asset-studio"
copy_kit() { # 원본 폴더, 복사본 이름
	local from="$1" name="$2" to="src/shared/vendor/$2"
	if [ ! -d "$from" ]; then
		echo "$name: 원본이 없어 건너뜀 ($from)"
		return 0
	fi
	rm -rf "$to"
	mkdir -p "$to"
	cp "$from"/*.luau "$to"/
	{
		echo "이 폴더는 복사본이다. 직접 고치지 않는다."
		echo "원본: asset-studio/${from#"$STUDIO"/}"
		echo "복사: bash tools/sync_kit.sh"
		echo "원본 내용 지문(sha256, 파일 이름 순서로 이어 붙인 것): $(cat "$from"/*.luau | sha256sum | cut -d' ' -f1)"
	} >"$to/SOURCE.txt"
	echo "$name: $(ls "$to"/*.luau | wc -l)개 파일"
}
copy_kit "$STUDIO/roblox-runtime/src" AssetKit
copy_kit "$STUDIO/roblox-runtime-anim/src" AnimKit
