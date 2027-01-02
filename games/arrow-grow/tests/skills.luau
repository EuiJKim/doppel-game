-- 스킬과 여러 단계 뛰기의 표(docs/design-skills.md 의 숫자): lune run tests/skills.luau [사람 수] [하루 몇 분] [찍는 법, 쉼표로]
-- 찍는 법: none(안 찍음), even(골고루), fire, storm, crush, luck(그 갈래부터)

local process = require("@lune/process")

local Journey = require("./harness/Journey")
local Sim = require("./harness/Sim")

local people = tonumber(process.args[1]) or 24
local minutes = tonumber(process.args[2]) or 60

local sim = Sim.new({})
local world = sim.engine:createWorld("server", sim.placeBytes)
local m = {}
for _, name in { "Config", "Formulas", "Rules", "Profile", "Layout", "Giant", "Skills" } do
	m[name] = sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
end

local MARKS = { 1, 3, 7, 14, 30 }

local function median(list)
	return Journey.percentile(list, 0.5) or 0
end

for _, pick in string.split(process.args[3] or "even", ",") do
	local at = {}
	for _, day in MARKS do
		at[day] = { rebirths = {}, best = {}, level = {} }
	end
	local first, up, gaps, firstThree = {}, {}, {}, {}
	local count = { {}, {} }
	local after = { { next = {}, arrows = {} }, { next = {}, arrows = {} } }
	for seed = 1, people do
		local me = Journey.new(m, seed, { pick = pick })
		Journey.days(me, minutes, 30, function(day)
			if at[day] then
				table.insert(at[day].rebirths, me.profile.rebirths)
				table.insert(at[day].best, me.profile.best)
				table.insert(at[day].level, me.profile.level)
			end
		end)
		table.insert(first, me.runs[1].time)
		table.insert(up, me.ups[1])
		for _, gap in Journey.gaps(me.big, 7 * minutes * 60, 30 * minutes * 60) do
			table.insert(gaps, gap)
		end
		local got = false
		for _, leap in me.leaps do
			if leap.steps == 3 and not got then
				got = true
				table.insert(firstThree, leap.time / 60 / minutes)
			end
			local wait, arrows = nil, 0
			for _, time in me.big do
				if time > leap.time then
					wait = wait or time - leap.time
				end
			end
			for _, time in me.arrows do
				arrows += if time > leap.time and time <= leap.time + 120 then 1 else 0
			end
			if wait then
				table.insert(after[leap.steps - 1].next, wait)
				table.insert(after[leap.steps - 1].arrows, arrows)
			end
		end
		for index = 1, 2 do
			table.insert(count[index], me.profile.leaps[index])
		end
	end
	local line = {}
	for _, day in MARKS do
		local row = at[day]
		table.insert(line, string.format("%d일 %d번/%d (레벨 %d)", day, median(row.rebirths), median(row.best), median(row.level)))
	end
	print(string.format("하루 %d분, %s: 환생/최고 화살 %s", minutes, pick, table.concat(line, ", ")))
	print(string.format("  첫 환생 %.1f분, 첫 레벨업 %.0f초", median(first) / 60, median(up)))
	print(string.format("  7일 뒤 빈틈: 99%% %.1f분, 가장 긴 것 %.1f분", Journey.percentile(gaps, 0.99) / 60, gaps[#gaps] / 60))
	print(
		string.format(
			"  30일에 2단계 %d번, 3단계 %d번. 첫 3단계는 %.1f일째",
			median(count[1]),
			median(count[2]),
			median(firstThree)
		)
	)
	for index = 1, 2 do
		local row = after[index]
		if #row.next > 0 then
			print(
				string.format(
					"  %d단계 뒤 다음 새 화살·환생: 가운데 %.0f초, 90%% %.0f초, 가장 긴 %.0f초. 2분 안 새 화살 %d개 (%d번)",
					index + 1,
					median(row.next),
					Journey.percentile(row.next, 0.9),
					row.next[#row.next],
					median(row.arrows),
					#row.next
				)
			)
		end
	end
end
