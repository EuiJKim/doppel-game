-- 환생과 끝없는 성의 진행 표를 찍는다(docs/v3/metrics.md 의 숫자): lune run tests/journey.luau [사람 수] [부분]
-- (먼저 장소 파일을 빌드해야 한다. tools/journey.sh 가 대신 해 준다.)

local process = require("@lune/process")

local Journey = require("./harness/Journey")
local Sim = require("./harness/Sim")

local people = tonumber(process.args[1]) or 24
local part = process.args[2]

local sim = Sim.new({})
local world = sim.engine:createWorld("server", sim.placeBytes)
local m = {}
for _, name in { "Config", "Formulas", "Rules", "Profile", "Layout", "Skills", "Giant" } do
	m[name] = sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
end

local function median(list)
	return Journey.percentile(list, 0.5) or 0
end

local function clock(seconds)
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function crowd(count, options, run)
	local list = {}
	for seed = 1, count do
		local me = Journey.new(m, seed, options)
		me.out = run(me)
		table.insert(list, me)
	end
	return list
end

local function pick(list, read)
	local out = {}
	for _, me in list do
		local value = read(me)
		if value then
			table.insert(out, value)
		end
	end
	return out
end

local function days(list, marks)
	local line = {}
	for _, day in marks do
		local rebirths = median(pick(list, function(me)
			return me.out[day].rebirths
		end))
		local best = median(pick(list, function(me)
			return me.out[day].best
		end))
		table.insert(line, string.format("%d일 %d번/%d", day, rebirths, best))
	end
	return table.concat(line, ", ")
end

local function section(name)
	return part == nil or part == name
end

if section("exact") then
	for _, mode in { "빠른 모의", "한 발씩" } do
		local started = os.clock()
		local list = crowd(people, { exact = mode == "한 발씩" }, function(me)
			return Journey.days(me, 60, 1)
		end)
		local first = median(pick(list, function(me)
			return me.runs[1].time
		end))
		print(string.format("%s: 첫 환생 %s, %s (%.1f초)", mode, clock(first), days(list, { 1 }), os.clock() - started))
	end
end

if section("first") then
	local list = crowd(people * 4, { rebirth = "never" }, function(me)
		while not me.first[10] do
			Journey.play(me, me.time + 60)
		end
	end)
	local line = {}
	for n = 2, 10 do
		table.insert(
			line,
			clock(median(pick(list, function(me)
				return me.first[n]
			end)))
		)
	end
	print("첫 판에 2~10번 화살을 얻는 때: " .. table.concat(line, " "))
end

if section("days") then
	for _, minutes in { 30, 60, 120 } do
		local list = crowd(people, {}, function(me)
			return Journey.days(me, minutes, 30)
		end)
		print(string.format("\n하루 %d분 환생/최고 화살: %s", minutes, days(list, { 1, 3, 7, 14, 30 })))
		print(string.format(
			"  첫 환생 %s, 별 %d개",
			clock(median(pick(list, function(me)
				return me.runs[1].time
			end))),
			median(pick(list, function(me)
				return me.runs[1].stars
			end))
		))
		local line = {}
		for _, index in { 1, 2, 3, 5, 10, 20, 30, 50, 80, 100 } do
			local found = pick(list, function(me)
				return me.runs[index] and me.runs[index].seconds
			end)
			if #found > people / 2 then
				table.insert(line, string.format("%d:%.0f분", index, median(found) / 60))
			end
		end
		print("  환생 한 판의 길이 " .. table.concat(line, " "))
		line = {}
		for _, index in { 1, 2, 3, 5, 10, 20, 40, 80 } do
			local found = pick(list, function(me)
				return Journey.burst(me, index, 180)
			end)
			if #found > people / 2 then
				table.insert(line, string.format("%d:%d개(적어도 %d)", index, median(found), found[1]))
			end
		end
		print("  환생 뒤 3분의 화살 " .. table.concat(line, " "))
		for _, span in { { 0, 1 }, { 1, 7 }, { 7, 30 } } do
			local all = {}
			for _, me in list do
				for _, gap in Journey.gaps(me.big, span[1] * minutes * 60, span[2] * minutes * 60) do
					table.insert(all, gap)
				end
			end
			local p99 = Journey.percentile(all, 0.99)
			print(
				string.format(
					"  새 화살·환생의 빈틈 %d~%d일: 99%% %s, 가장 긴 것 %s",
					span[1],
					span[2],
					clock(p99),
					clock(all[#all])
				)
			)
		end
		line = {}
		for level = 2, m.Config.LIGHT_MAX do
			table.insert(
				line,
				string.format(
					"%d:%s",
					level,
					clock(median(pick(list, function(me)
						return me.lights[level]
					end)))
				)
			)
		end
		local share = {}
		for _, place in { "castle", "wagon", "rock" } do
			table.insert(
				share,
				string.format("%.0f%%", 100 * median(pick(list, function(me)
					return me.spent[place] / (me.spent.castle + me.spent.wagon + me.spent.rock)
				end)))
			)
		end
		print(
			string.format(
				"  시간 몫 성·마차·채석 %s, 옮기는 간격 %.1f분",
				table.concat(share, " "),
				minutes * 30 / median(pick(list, function(me)
					return #me.visits
				end))
			)
		)
		print("  빛의 단계가 오르는 때 " .. table.concat(line, " "))
	end
end

if section("choice") then
	for _, mode in { "castle", "wagon", "rock", "all" } do
		local list = crowd(people, { mode = mode }, function(me)
			return Journey.days(me, 60, 30)
		end)
		print("가는 곳 " .. mode .. ": " .. days(list, { 1, 7, 30 }))
	end
end

if section("rebirth") then
	for _, mode in { "early", "rate", "late", "never" } do
		local list = crowd(people, { rebirth = mode }, function(me)
			return Journey.days(me, 60, 30)
		end)
		print("환생 " .. mode .. ": " .. days(list, { 1, 7, 30 }))
	end
	for _, efficiency in { 0.6, 0.85, 0.92 } do
		local list = crowd(people, { efficiency = efficiency }, function(me)
			return Journey.days(me, 60, 30)
		end)
		local total = 0
		for _, me in list do
			total += me.out[30].best
		end
		print(string.format("맞힘 %d%%: 30일 최고 화살 평균 %.1f", efficiency * 100, total / #list))
	end
end

if section("flow") then
	print(
		"| 곳 | 환생 | 초당 화살 | 분당 부서짐 | 부서짐 빈틈 중앙/90% | 보상 간격 | 보상 빈틈 중앙/90% | 분당 쓰러뜨림 |"
	)
	for index = 0, 11 do
		local rebirths = ({ 0, 5, 20, 60 })[index % 4 + 1]
		local place = ({ "castle", "wagon", "rock" })[index // 4 + 1]
		local rows = {}
		for seed = 1, people do
			local me = Journey.new(m, seed, {})
			while me.profile.rebirths < rebirths or not m.Rules.placeOpen(me.profile, "rock") do
				Journey.play(me, me.time + 1)
			end
			-- 그 힘으로 한 판을 하는 동안 2분마다 90초씩 잰다
			local from = me.time
			while me.time < from + 900 do
				Journey.play(me, me.time + 120)
				if not me.stay then
					table.insert(rows, Journey.sample(me, 90, if place ~= "castle" then place else nil))
				end
			end
		end
		local function q(key, p)
			local out = {}
			for _, row in rows do
				table.insert(out, row[key])
			end
			return Journey.percentile(out, p)
		end
		print(
			string.format(
				"| %s | %d번 | %.1f | %.0f | %.1f / %.1f | %.2f | %.1f / %.1f | %.0f |",
				place,
				rebirths,
				q("arrows", 0.5),
				q("breaks", 0.5),
				q("breakGap", 0.5),
				q("breakGap", 0.9),
				q("rewardEvery", 0.5),
				q("rewardGap", 0.5),
				q("rewardGap", 0.9),
				q("kills", 0.5)
			)
		)
	end
end

-- 하룻밤 비우고 돌아온 아침의 밀린 마차 30초.
if section("morning") then
	for _, minutes in { 30, 60 } do
		for _, day in { 1, 2, 3, 7, 14, 30, 60 } do
			local list = crowd(people, {}, function(me)
				Journey.days(me, minutes, day)
				return Journey.morning(me, 24 - minutes / 60)
			end)
			local function of(key)
				return median(pick(list, function(me)
					return me.out and me.out[key]
				end))
			end
			local broken = pick(list, function(me)
				return me.out and me.out.broken
			end)
			print(
				string.format(
					"| %d분 | %d일 | %d (%d~%d) | %d | %d | %.1f초 | %d번 |",
					minutes,
					day,
					median(broken),
					Journey.percentile(broken, 0),
					Journey.percentile(broken, 1),
					of("trains"),
					of("frag"),
					of("gap"),
					of("bought")
				)
			)
		end
	end
end
