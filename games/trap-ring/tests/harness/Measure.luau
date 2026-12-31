-- 함정 하나를 여러 시작 시각에서 재는 도구(시험과 조정 도구가 함께 쓴다).
local Measure = {}

-- 단계 level 의 함정을 만든다(단계가 오른 지 한참 지난 상태).
function Measure.make(Traps, kind, level, seed)
	local trap = Traps.new(kind, seed, 0)
	for step = 1, level do
		trap = Traps.levelUp(trap, 3 + step * 7.3)
	end
	return trap
end

-- 여유가 가장 큰 길(뛰는 때가 틈의 가운데에 오는 길)을 찾는다.
function Measure.robust(Motion, trap, tEnter, z)
	for _, margin in { 1.6, 1.2, 0.9, 0.6, 0.3 } do
		local plan = Motion.solve(trap, tEnter, z, 200, margin)
		if plan then
			return plan, margin
		end
	end
	return nil, 0
end

function Measure.laneFor(kind, rng)
	if kind == "stones" then
		return rng:range(-1.5, 1.5)
	end
	return rng:range(-5, 5)
end

function Measure.trap(Traps, Motion, Rng, kind, level, n)
	local rng = Rng.new(1000 + level * 17 + #kind)
	local out = { n = n, solved = 0, maxWait = 0, blind = 0, noisy1 = 0, noisy2 = 0, jumps = 0, unsolved = {} }
	local n1, n2 = 0, 0
	for i = 1, n do
		local trap = Measure.make(Traps, kind, level, i * 7919)
		local tEnter = 40 + rng:range(0, 20)
		-- 눈 감고 똑바로: 옆 자리도 아무 데나
		local zBlind = Measure.laneFor(kind, rng)
		if Motion.trace(trap, tEnter, Motion.BLIND, zBlind).fell then
			out.blind += 1
		end
		-- 길 찾기: 가운데 쪽 세 줄 가운데 가장 빠른 것
		local best
		for _, z in (if kind == "bar" then { -3.5, 3.5, -2.5 } else { 0, -1.5, 1.5 }) do
			local plan = Motion.solve(trap, tEnter, z, 160, 0)
			if plan and (not best or #plan < #best.plan) then
				best = { plan = plan, z = z }
			end
		end
		if best then
			out.solved += 1
			out.maxWait = math.max(out.maxWait, #best.plan * Motion.DT - 42 / 16)
			local robust = Measure.robust(Motion, trap, tEnter, best.z) or best.plan
			out.jumps += Motion.trace(trap, tEnter, robust, best.z).jumps
			for _, spread in { 2, 4 } do
				for _ = 1, 5 do
					local noisy = Motion.jitter(robust, function()
						return rng:int(2 * spread + 1) - spread - 1
					end)
					local fell = Motion.trace(trap, tEnter, noisy, best.z).fell
					if spread == 2 then
						n1 += 1
						out.noisy1 += fell and 1 or 0
					else
						n2 += 1
						out.noisy2 += fell and 1 or 0
					end
				end
			end
		else
			table.insert(out.unsolved, { seed = i * 7919, tEnter = tEnter })
		end
	end
	out.blind /= n
	out.noisy1 /= math.max(1, n1)
	out.noisy2 /= math.max(1, n2)
	out.jumps /= math.max(1, out.solved)
	return out
end

return Measure
