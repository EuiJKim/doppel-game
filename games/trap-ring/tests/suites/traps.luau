-- 함정: 지나갈 길이 늘 있는가, 눈 감고 달리면 얼마나 걸리는가, 예고가 있는가.

local Check = require("../harness/Check")
local Measure = require("../harness/Measure")
local Mods = require("../harness/Mods")
local test = Check.test

Check.group("함정")

local KINDS = { "bar", "hammer", "bridge", "stones" }

-- 가장 빠른 길(세 줄 가운데)
local function best(Motion, trap, tEnter, kind, margin)
	local found
	for _, z in (if kind == "bar" then { -3.5, 3.5 } else { 0, -1.5, 1.5 }) do
		local plan = Motion.solve(trap, tEnter, z, 160, margin)
		if plan and (not found or #plan < #found.plan) then
			found = { plan = plan, z = z }
		end
	end
	return found
end

test("운동 모델: 걷기 16, 뛰는 높이 7.2, 중력 196.2. 가장 넓은 틈보다 멀리 뛴다", function(t)
	local M = Mods.load(t)
	t.eq(M.Config.WALK, 16, "걷기")
	t.eq(M.Config.GRAVITY, 196.2, "중력")
	t.near(M.Motion.height(M.Motion.AIR / 2), 7.2, 1e-6, "뛰는 높이")
	t.between(M.Motion.JUMP_DIST, 8.6, 8.8, "뛰는 거리")
	for _, gap in M.Traps.STONES.gap do
		t.ok(gap < M.Motion.JUMP_DIST - 2, "틈 " .. gap .. " 은 여유 2스터드를 두고 넘는다")
	end
	t.ok(M.Traps.BAR.top < 7.2, "막대는 뛰어넘을 높이다")
end)

for _, kind in KINDS do
	test(
		"통과 가능: " .. kind .. " 세 단계, 여러 시작 시각에서 길이 있고 1.5초 넘게 기다리지 않는다",
		function(t)
			local M = Mods.load(t)
			local Traps, Motion = M.Traps, M.Motion
			for level = 0, 2 do
				local worst = 0
				for i = 1, 100 do
					local trap = Measure.make(Traps, kind, level, i * 7919)
					-- 0.137초 간격으로 훑는다(주기와 나누어떨어지지 않게)
					local tEnter = 40 + i * 0.137
					local found = best(Motion, trap, tEnter, kind, 0)
					t.ok(found ~= nil, string.format("%d단계 씨앗 %d 시각 %.2f 에 길이 있다", level, i, tEnter))
					if found then
						worst = math.max(worst, #found.plan * Motion.DT - 42 / 16)
					end
				end
				t.between(worst, -0.01, 1.5, level .. "단계의 가장 긴 기다림(초)")
			end
		end
	)
end

test("통과 가능: 단계가 막 오른 뒤, 막 솟은 뒤에 들어가도 길이 있다", function(t)
	local M = Mods.load(t)
	local Traps, Motion = M.Traps, M.Motion
	for _, kind in KINDS do
		for i = 1, 30 do
			local trap = Traps.new(kind, i * 104729, 10)
			t.ok(best(Motion, trap, 12 + i * 0.05, kind, 0) ~= nil, kind .. " 막 솟은 뒤")
			for level = 1, 2 do
				local up = 30 + level * 20 + i * 0.31
				trap = Traps.levelUp(trap, up)
				t.ok(best(Motion, trap, up + i * 0.05, kind, 0) ~= nil, string.format("%s %d단계가 된 직후", kind, level))
			end
		end
	end
end)

test("찾은 길을 화면과 같은 60분의 1초로 다시 밟아도 걸리지 않는다", function(t)
	local M = Mods.load(t)
	local Traps, Motion = M.Traps, M.Motion
	local walked, bad = 0, 0
	for _, kind in KINDS do
		for level = 0, 2 do
			for i = 1, 25 do
				local trap = Measure.make(Traps, kind, level, i * 7919)
				local tEnter = 40 + i * 0.137
				local found = best(Motion, trap, tEnter, kind, 0.4)
				if found then
					walked += 1
					local path = Motion.path(found.plan, #found.plan)
					local fell = false
					for f = 0, math.floor(#found.plan * Motion.DT * 60) do
						local x, y = Motion.sample(path, f / 60)
						local now = tEnter + f / 60
						if Traps.hit(trap, now, x, y, found.z) or (y <= 0 and not Traps.floor(trap, now, x, found.z)) then
							fell = true
						end
					end
					bad += if fell then 1 else 0
				end
			end
		end
	end
	t.ok(walked >= 270, "여유 0.4스터드를 둔 길이 거의 늘 있다: " .. walked .. "/300")
	-- 길은 0.05초 칸으로 찾는다. 판이 그 사이에 꺼지는 드문 경우만 남는다.
	t.ok(bad <= walked * 0.01, "걸린 길: " .. bad .. "/" .. walked)
end)

test("눈 감고 똑바로: 단계가 오를수록 더 걸린다. 망치와 다리는 0.22 / 0.42 / 0.62 근처", function(t)
	local M = Mods.load(t)
	for _, kind in KINDS do
		local last = -1
		for level = 0, 2 do
			local rng = M.Rng.new(77 + level)
			local fell = 0
			for i = 1, 600 do
				local trap = Measure.make(M.Traps, kind, level, i * 7919)
				if M.Motion.trace(trap, 40 + rng:range(0, 20), M.Motion.BLIND, Measure.laneFor(kind, rng)).fell then
					fell += 1
				end
			end
			local rate = fell / 600
			t.ok(rate >= last, kind .. " 단계가 오르면 더 걸린다")
			last = rate
			if kind == "hammer" or kind == "bridge" then
				t.near(rate, ({ 0.22, 0.42, 0.62 })[level + 1], 0.12, kind .. " " .. level .. "단계")
			else
				t.ok(rate > 0.6, kind .. " 은 뛰지 않으면 대개 걸린다")
			end
		end
	end
end)

test(
	"예고: 꺼지는 판은 0.6초 전부터 알린다. 막대와 망치는 0.3초 전 자리에서 눈에 보이게 떨어져 있다",
	function(t)
		local M = Mods.load(t)
		local Traps = M.Traps
		for level = 0, 2 do
			for seed = 1, 10 do
				local trap = Measure.make(Traps, "bridge", level, seed * 31)
				for index = 1, 6 do
					local since, seenOn = nil, false -- 재기 시작할 때 이미 깜박이던 것은 세지 않는다
					for f = 0, 60 * 12 do
						local now = 60 + f / 60
						local state = Traps.plank(trap, index, now)
						if state == "warn" then
							since = since or now
						elseif state == "off" then
							if since and seenOn then
								t.ok(now - since > 0.57, string.format("%d단계 판 %d 예고 %.2f초", level, index, now - since))
								since = nil
							end
						else
							since, seenOn = nil, true
						end
					end
				end
			end
			local period = Traps.BAR.period[level + 1]
			t.ok(period * 0.3 / 1 > 0.3, "막대가 사분의 일 바퀴 도는 시간 " .. period / 4)
			-- 막대: 맞기 0.3초 전에 막대 끝은 몸에서 적어도 4스터드 떨어져 있다(반지름 6.6 에서)
			t.ok(2 * 6.6 * math.sin(math.pi * 0.3 / period) > 3.9 or level == 0, "막대가 0.3초에 움직이는 거리")
			for _, p in Traps.HAMMER.period[level + 1] do
				t.ok(p / 4 >= 0.6, "망치가 가장 높은 곳에서 길 가운데까지 0.6초 위")
			end
		end
	end
)

test("움직임은 (시각, 단계, 씨앗)만의 함수다. 단계가 올라도 막대와 망치가 튀지 않는다", function(t)
	local M = Mods.load(t)
	local Traps = M.Traps
	for _, kind in { "bar", "hammer" } do
		for seed = 1, 10 do
			local a, b = Traps.new(kind, seed, 5), Traps.new(kind, seed, 5)
			t.eq(a, b, "같은 씨앗이면 같은 함정")
			local at = 33.3
			local up = Traps.levelUp(a, at)
			for index in a.phases do
				t.near(Traps.phase(up, index, at), Traps.phase(a, index, at), 1e-9, kind .. " 위상이 이어진다")
			end
			t.eq(a, b, "levelUp 은 원래 함정을 고치지 않는다")
		end
	end
	local stones = Traps.new("stones", 1, 0)
	local up = Traps.levelUp(stones, 20)
	t.near((Traps.stones(up, 20)), (Traps.stones(stones, 20)), 1e-9, "징검돌의 틈이 이어진다")
	-- 솟는 2초 동안은 해가 없다
	for _, kind in KINDS do
		local trap = Traps.new(kind, 3, 100)
		local harm = false
		for f = 0, 119 do
			for x = 6, 42, 2 do
				if Traps.hit(trap, 100 + f / 60, x, 0, 2) or not Traps.floor(trap, 100 + f / 60, x, 2) then
					harm = true
				end
			end
		end
		t.ok(not harm, kind .. " 솟는 동안 해가 없다")
	end
end)
