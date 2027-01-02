-- 1판과 2판을 같은 사람 모형으로 재서 견준다: lune run tests/metrics.luau <1판 장소 파일> <2판 장소 파일> [판 수]
-- (tools/metrics.sh 가 두 판을 깃에서 꺼내 빌드하고 이 파일을 돌린다.)

local process = require("@lune/process")

local Balance = require("./harness/Balance")
local Sim = require("./harness/Sim")

local function load(place)
	local sim = Sim.new({ place = place })
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local m = {}
	for _, name in { "Config", "Formulas", "Rules", "Profile", "Skills" } do
		m[name] = sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	return m
end

local function clock(seconds)
	seconds = math.floor(seconds + 0.5)
	if seconds >= 3600 then
		return string.format("%d:%02d:%02d", seconds // 3600, seconds % 3600 // 60, seconds % 60)
	end
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local runs = tonumber(process.args[3]) or 2000
local one = load(assert(process.args[1], "1판 장소 파일"))
local two = load(assert(process.args[2], "2판 장소 파일"))
local a = Balance.summary(one, runs, { efficiency = 0.85 })
local b = Balance.summary(two, runs, { efficiency = 0.85 })

local function table1(title, config, s)
	print(string.format("\n### %s\n", title))
	print(
		"| 성 | 초당 화살 | 분당 부서짐 | 부서짐 가장 긴 빈틈(초) | 보상 간격 평균(초) | 보상 가장 긴 빈틈(초) | 보스 수 | 이 성을 끝낸 때 (빠른 10% / 보통 / 느린 10%) |"
	)
	print("|---|---|---|---|---|---|---|---|")
	for i, stage in s.stages do
		local finish = if i < #s.stages then s.stages[i + 1].start else s.total
		print(
			string.format(
				"| %d. %s | %.1f | %.0f | %.1f | %.1f | %.1f | %d | %s / %s / %s |",
				i,
				config.Arrows[i].short,
				stage.arrows.p50,
				stage.breaks.p50,
				stage.breakGap.p50,
				stage.rewardEvery.p50,
				stage.rewardGap.p50,
				stage.kills.p50,
				clock(finish.p10),
				clock(finish.p50),
				clock(finish.p90)
			)
		)
	end
	print(string.format("\n첫 부서짐: 시작하고 %.1f초(걷기 8초 포함)", s.firstBreak.p50))
end

print(string.format("%d판, 맞히는 비율 85%%, 중앙값", runs))
table1("1판", one.Config, a)
table1("2판", two.Config, b)
print(string.format("\n황금 보스를 놓친 비율: %.1f%% (잡음 %d, 놓침 %d)", b.fledShare * 100, b.golden, b.fled))
for _, item in { { "휴대전화 자동 조준(92%)", 0.92 }, { "서툰 사람(60%)", 0.6 } } do
	local s = Balance.summary(two, math.max(100, runs // 4), { efficiency = item[2] })
	local worst, reward = 0, 0
	for _, stage in s.stages do
		worst = math.max(worst, stage.breakGap.p50)
		reward = math.max(reward, stage.rewardGap.p50)
	end
	print(
		string.format(
			"%s: 달 %s / %s / %s, 부서짐 가장 긴 빈틈 %.1f초, 보상 가장 긴 빈틈 %.1f초, 황금 놓침 %.1f%%",
			item[1],
			clock(s.allArrows.p10),
			clock(s.allArrows.p50),
			clock(s.allArrows.p90),
			worst,
			reward,
			s.fledShare * 100
		)
	)
end
