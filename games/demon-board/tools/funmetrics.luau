-- 재미의 대리 지표 표를 낸다: lune run tools/funmetrics.luau [씨앗 수=200] [--write]
-- --write 를 붙이면 docs/funmetrics.md 에도 적는다.

local fs = require("@lune/fs")
local process = require("@lune/process")
local stdio = require("@lune/stdio")

local Fun = require("../tests/harness/Fun")
local Pure = require("../tests/harness/Pure")

local seeds = 200
local write = false
for _, arg in process.args do
	if arg == "--write" then
		write = true
	elseif tonumber(arg) then
		seeds = math.max(2, math.floor(tonumber(arg) :: number))
	end
end

local P = Pure.load()
local started = os.clock()
local rows, raw = Fun.measure(P, seeds, function(text)
	stdio.ewrite("  … " .. text .. "\n")
end)

local failed = 0
for _, row in rows do
	if not row.pass then
		failed += 1
	end
end

local out = {}
table.insert(
	out,
	string.format("씨앗 %d개씩. 빠른 판(16×9, 습격 5번). 따로 적지 않은 줄은 혼자 하는 판이다.", seeds)
)
table.insert(out, "")
table.insert(out, "읽는 법")
table.insert(
	out,
	"- 시간은 **판의 시계**다. 판은 첫 화면이 준비됐다고 알린 순간(Ready)에 0초에서 시작한다. 그 전의 로딩 시간은 들어 있지 않다."
)
table.insert(
	out,
	"- 견줌(읽기, 무시, 여럿, 미로)은 봐주기가 끝난 넷째 판에서 강화 없이 한다. 첫 판 줄은 처음 온 사람의 판이다."
)
table.insert(
	out,
	"- 보통·느긋·계산·느린 사람 로봇은 모두 게임의 추천(금빛 칸)을 누른다. 다른 것은 빠르기와 카드 고르는 법이다. 추천을 안 따르는 사람은 이 표에 없다(무시·반대로·미로 로봇만 다르게 둔다)."
)
table.insert(out, "")
table.insert(out, Fun.table(rows))
table.insert(out, "")
table.insert(out, string.format("- 합격 %d줄, 미달 %d줄(기준이 없는 줄은 합격으로 센다).", #rows - failed, failed))
table.insert(out, "")
table.insert(out, "조심해서 읽을 것")
table.insert(
	out,
	"- **빈틈(누름을 뺀 값)은 지금 규칙으로는 8초를 못 맞춘다.** 카드 고르기, 선언(2초), 준비(10초) 동안에는 판에 적이 없다. 그 사이에 생기는 보상은 사람이 단추를 눌러 얻는 것(놓기, 강화, 카드, 일찍 부름)뿐이다. 느긋·느린 사람 로봇은 준비 시간을 거의 다 쓰므로 판마다 13~19초의 빈틈이 생긴다. 가짜 사건을 넣지 않고 줄이려면 준비 시간을 줄이거나 준비 중에도 적이 걷게 해야 한다(설계 변경)."
)
table.insert(
	out,
	'- **"읽기가 살아 있나"의 다섯째 습격 비교는 살아남은 판끼리의 비교다.** 선언을 못 본 로봇은 다섯째 습격에 닿기 전에 더 많이 진다. 닿은 판은 운 좋게 잘 지어진 판이라 그 판끼리의 승률은 선언을 본 로봇과 비슷하거나 더 높게 나올 수 있다. 읽기의 값은 판 전체 승률과 번 골드·샌 적 줄에서 본다.'
)
table.insert(
	out,
	"- 계산 로봇은 준비 때마다 벽부터 짓는다. 벽에 골드를 먼저 써서 보통 로봇보다 승률이 낮게 나온다. 탑이 덮는 길을 보고 짓는 미로 로봇과는 다르다."
)
table.insert(
	out,
	"- 여럿일 때의 줄은 모두가 똑같이 잘 두는 로봇이다. 가만히 있는 짝이 섞인 판은 재지 않았다."
)
local text = table.concat(out, "\n")
print(text)
stdio.ewrite(string.format("  (%.1f초)\n", os.clock() - started))

if write then
	local head =
		"# 재미의 대리 지표: 잰 값\n\n이 파일은 `bash tools/funmetrics.sh --write` 가 만든다. 손으로 고치지 않는다.\n로봇이 규칙 코드(src/shared/Sim, Director)를 직접 돌려 잰 값이다. 실제 엔진이나 사람으로 잰 것이 아니다.\n\n"
	fs.writeFile("docs/funmetrics.md", head .. text .. "\n")
end
