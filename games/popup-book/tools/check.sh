#!/usr/bin/env bash
# 소스 전체를 검사한다: 형식(StyLua), 린트(Selene), 타입(공식 Luau 분석기 + Roblox 타입 정의).
# 먼저 tools/setup.sh 를 한 번 돌려 도구를 준비한다. 다른 곳에 둔 도구를 쓰려면 환경 변수로 알려 준다.
#   RBXCHECK  타입 검사기 실행 파일 (기본: tools/.cache/rbxcheck)
#   RBXDEFS   Roblox 타입 정의 (기본: tools/.cache/globalTypes.d.luau)
set -u -o pipefail
cd "$(dirname "$0")/.."
RBXCHECK="${RBXCHECK:-$(pwd)/tools/.cache/rbxcheck}"
RBXDEFS="${RBXDEFS:-$(pwd)/tools/.cache/globalTypes.d.luau}"
OUT="$(pwd)/tools/.cache/check"
mkdir -p "$OUT"
fail=0

echo "== stylua"
stylua --check src tests tools 2>&1 | tail -20 || fail=1

echo "== selene"
selene src 2>&1 | tail -40 || fail=1

echo "== rojo sourcemap"
rojo sourcemap default.project.json -o "$OUT/sourcemap.json" || fail=1
python3 tools/make_map.py "$OUT/sourcemap.json" "$OUT/modules.tsv" "$(pwd)" || fail=1

echo "== type definitions"
python3 tools/patch_defs.py "$RBXDEFS" "$OUT/roblox.d.luau" src || fail=1

echo "== luau analyze (strict)"
# 복사해 온 모듈(vendor)과 도구가 만든 자료(Pieces, DragonAnims, Stickers)는 이 게임의 코드가 아니다.
# 형식·린트에서 빼고(.styluaignore, selene.toml), 타입 검사 결과에서도 그 폴더의 줄은 세지 않는다.
SKIP='^src/shared/(vendor|Pieces|DragonAnims|Stickers)/'
"$RBXCHECK" --defs="$OUT/roblox.d.luau" --map="$OUT/modules.tsv" --mode=strict --solver=old 2>&1 | sed "s#$(pwd)/##" >"$OUT/analyze.txt" || true
grep -E 'TypeError|SyntaxError|LintWarning|Error:' "$OUT/analyze.txt" | grep -vE "$SKIP" | sort -u >"$OUT/problems.txt" || true
cat "$OUT/problems.txt"
tail -1 "$OUT/analyze.txt"
skipped=$(grep -cE "$SKIP" "$OUT/analyze.txt" || true)
mine=$(wc -l <"$OUT/problems.txt")
echo "이 게임의 코드에서 나온 문제: $mine 개 (복사·생성 폴더의 $skipped 줄은 세지 않음)"
[ "$mine" -eq 0 ] || fail=1
grep -q 'module(s) checked' "$OUT/analyze.txt" || fail=1

if [ $fail -eq 0 ]; then echo "CHECK OK"; else echo "CHECK FAILED"; fi
exit $fail
