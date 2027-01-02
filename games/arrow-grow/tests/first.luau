-- 첫 환생까지를 한 발씩 쏘며 잰다(docs/v3/numbers.md "3-1 손질"의 숫자): lune run tests/first.luau [사람 수] [장소 파일] [castle: 두 섬에 가지 않는 사람] [찍는 갈래]
-- 새 성에 간 뒤 첫 보스까지, 첫 환생, 새 일(화살, 빛, 성문, 황금 보스, 조각 비, 레벨) 사이의 빈틈, 받은 골드와 재료의 합.

local process = require("@lune/process")

local First = require("./harness/First")
local Journey = require("./harness/Journey")
local Sim = require("./harness/Sim")

local people = tonumber(process.args[1]) or 200
local sim = Sim.new({ place = process.args[2] })
local world = sim.engine:createWorld("server", sim.placeBytes)
local m = {}
for _, name in { "Config", "Formulas", "Rules", "Profile", "Layout", "Skills" } do
	m[name] = sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
end

local function clock(seconds)
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local lives = {}
for seed = 1, people do
	lives[seed] = First.life(m, seed, process.args[3] == "castle", process.args[4])
end
local function spread(read)
	local list = {}
	for _, one in lives do
		local value = read(one)
		if value then
			table.insert(list, value)
		end
	end
	local function q(p)
		return Journey.percentile(list, p)
	end
	return q(0.1), q(0.5), q(0.9), q(1)
end
local a, b, c, d = spread(function(one)
	return one.time
end)
print(
	string.format(
		"첫 환생할 수 있는 때 (%d명): 10%% %s, 가운데 %s, 90%% %s, 가장 늦은 %s",
		people,
		clock(a),
		clock(b),
		clock(c),
		clock(d)
	)
)
for stage = 2, 5 do
	local _, g = spread(function(one)
		return one.gate[stage]
	end)
	local _, k, k90, most = spread(function(one)
		return one.first[stage]
	end)
	print(
		string.format(
			"%d번 성에 간 뒤: 성문 %.0f초, 첫 보스 가운데 %.0f초, 90%% %.0f초, 가장 긴 %.0f초",
			stage,
			g,
			k,
			k90,
			most
		)
	)
end
local _, gap, gap90, most = spread(function(one)
	return one.gap
end)
print(string.format("새 일 사이의 가장 긴 빈틈: 가운데 %.0f초, 90%% %.0f초, 가장 긴 %.0f초", gap, gap90, most))
for _, key in { "long", "gold", "mats", "rains", "golden", "field", "trips" } do
	local low, mid, high = spread(function(one)
		return one[key]
	end)
	local sum = 0
	for _, one in lives do
		sum += one[key]
	end
	print(string.format("%s: 10%% %.0f, 가운데 %.0f, 90%% %.0f, 평균 %.1f", key, low, mid, high, sum / people))
end
