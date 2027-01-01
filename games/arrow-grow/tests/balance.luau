-- 밸런스 표를 찍는다: lune run tests/balance.luau [판 수]
-- (먼저 장소 파일을 빌드해야 한다. tools/balance.sh 가 대신 해 준다.)

local process = require("@lune/process")

local Balance = require("./harness/Balance")
local Sim = require("./harness/Sim")

local runs = tonumber(process.args[1]) or 2000

local sim = Sim.new({})
local world = sim.engine:createWorld("server", sim.placeBytes)
local function load(name)
	return sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
end
local m = { Config = load("Config"), Formulas = load("Formulas"), Rules = load("Rules"), Profile = load("Profile") }

local function clock(seconds)
	if seconds >= 3600 then
		return string.format("%d시간 %02d분", seconds // 3600, seconds % 3600 // 60)
	end
	return string.format("%d분 %02d초", seconds // 60, seconds % 60)
end

local function report(title, options, fewer)
	local s = Balance.summary(m, fewer or runs, options)
	print("\n== " .. title .. " ==")
	print(
		"단계  목표                걸린 시간(빠른 10% / 보통 / 느린 10%)      보스 수(보통, 최대)  성문   끝날 때 강화·속도·치명타  1초 피해"
	)
	for i, stage in s.stages do
		local goal = if i < m.Config.TIERS then m.Config.Arrows[i + 1].name else "별똥별 꼬리 스킨"
		print(
			string.format(
				"%d     %-16s  %9s / %9s / %9s      %3d, %3d           %4.0f초  +%d · Lv%d · Lv%d            %s",
				i,
				goal,
				clock(stage.time.p10),
				clock(stage.time.p50),
				clock(stage.time.p90),
				stage.kills.p50,
				stage.kills.max,
				stage.gate.p50,
				stage.enh.p50,
				stage.speedLv.p50,
				stage.critLv.p50,
				m.Formulas.formatNumber(stage.dps.p50)
			)
		)
	end
	print(
		string.format(
			"화살 10종을 모두 모으기까지: %s / %s / %s",
			clock(s.allArrows.p10),
			clock(s.allArrows.p50),
			clock(s.allArrows.p90)
		)
	)
	print(
		string.format(
			"마지막 스킨까지:           %s / %s / %s (가장 오래 걸린 판 %s)",
			clock(s.total.p10),
			clock(s.total.p50),
			clock(s.total.p90),
			clock(s.total.max)
		)
	)
	return s
end

print(string.format("%d판씩 돌린 결과", runs))
report("보통 사람(맞히는 비율 85%, 강화를 그때그때 산다)", { efficiency = 0.85 })
report("서툰 사람(맞히는 비율 60%)", { efficiency = 0.6 })
-- 한 판이 아주 길어서 판 수를 줄인다
local few = math.max(10, runs // 100)
report(string.format("강화를 하나도 사지 않는 사람(%d판)", few), { efficiency = 0.85, upgrades = false }, few)
