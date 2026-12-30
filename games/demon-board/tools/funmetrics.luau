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
table.insert(out, string.format("씨앗 %d개씩. 빠른 판(16×9, 습격 5번), 혼자.", seeds))
table.insert(out, "")
table.insert(out, Fun.table(rows))
table.insert(out, "")
table.insert(out, string.format("- 합격 %d줄, 미달 %d줄.", #rows - failed, failed))
table.insert(
	out,
	string.format(
		"- 곁들여 잰 값: 계산 로봇 승률 %.1f%%, 선언 무시 로봇 승률 %.1f%%, 판이 끝났을 때 살 칸이 있던 판 %.0f%%.",
		raw.calcWin,
		raw.ignoreWin,
		raw.buyable
	)
)
local text = table.concat(out, "\n")
print(text)
stdio.ewrite(string.format("  (%.1f초)\n", os.clock() - started))

if write then
	local head =
		"# 재미의 대리 지표: 잰 값\n\n이 파일은 `bash tools/funmetrics.sh --write` 가 만든다. 손으로 고치지 않는다.\n로봇이 규칙 코드(src/shared/Sim, Director)를 직접 돌려 잰 값이다. 실제 엔진이나 사람으로 잰 것이 아니다.\n\n"
	fs.writeFile("docs/funmetrics.md", head .. text .. "\n")
end
