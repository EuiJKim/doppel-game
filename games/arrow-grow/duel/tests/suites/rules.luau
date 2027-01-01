-- 규칙만: 수치, 차례, 피할 길, 판정, 구르기, 무기, 폭풍, 목숨.
local Bot = require("../harness/DuelBot")
local Check = require("../harness/Check")
local rules = require("../harness/Rules")

local test = Check.test
local Config, Hazard, Path, Rules = rules.Config, rules.Hazard, rules.Path, rules.Rules
local A = Config.Attack

Check.group("규칙")

local function familiar()
	return { train = 9, boulder = 9, arm = 9, steam = 9 }
end

-- 규칙 걸음으로 seconds 초. x, z 는 내 자리(생략하면 서 있는다).
local function run(state, seconds, fire, watch)
	for _ = 1, math.floor(seconds / 0.02 + 0.5) do
		if state.over then
			return
		end
		Rules.step(state, 0.02, state.x, state.z, fire or 0, nil)
		for _, event in Rules.drain(state) do
			if watch then
				watch(event, state)
			end
		end
	end
end

local function hazard(kind, extra)
	local item = {
		id = 999,
		kind = kind,
		wave = 999,
		x = 0,
		z = 18,
		dir = 1,
		warnAt = 0,
		from = 1,
		till = 2,
		hp = 0.35,
		gone = false,
		cancelled = false,
		landed = false,
	}
	for key, value in extra or {} do
		item[key] = value
	end
	return item
end

test("수치가 numbers.md 5절과 같다", function(t)
	local a = Config.Arena
	t.eq({ a.width, a.depth, a.lanes, a.laneWidth, a.startX, a.startZ }, { 50, 36, 5, 10, 0, 22 }, "경기장")
	t.eq({ Config.laneX(1), Config.laneX(2), Config.laneX(3), Config.laneX(4), Config.laneX(5) }, { -20, -10, 0, 10, 20 }, "선로")
	local c = Config.Camera
	t.eq({ c.fov, c.follow, c.height, c.z, c.pitch, c.lag }, { 50, 0.3, 33, 66, 26, 0.15 }, "카메라")
	t.eq({ A.train.warn, A.train.halfWidth * 2, A.train.length, A.train.speed }, { 1.1, 7.6, 24, 120 }, "열차")
	t.eq(A.train.count, { 1, 2, 3 }, "열차 줄")
	t.eq(
		{ A.boulder.warn, A.boulder.radius, A.boulder.last, A.boulder.gap, A.boulder.hp, A.boulder.apart },
		{ 1.3, 6, 0.12, 0.12, 0.35, 16 },
		"바위"
	)
	t.eq(A.boulder.count, { 3, 4, 5 }, "바위 수")
	t.eq({ A.arm.warn, A.arm.halfWidth * 2, A.arm.speed, A.arm.nextBefore }, { 1.0, 4, 45, 0.4 }, "팔")
	t.eq({ A.steam.warn, A.steam.radius, A.steam.last, A.steam.gap }, { 1.1, 6, 0.3, 0.7 }, "증기")
	t.eq(A.steam.count, { 2, 3, 3 }, "증기 수")
	local o = Config.Order
	t.eq(o.gap, { 2.5, 1.4, 1.1 }, "공격 사이")
	t.eq(o.pairChance, { 0, 0.5, 0.7 }, "겹침")
	t.eq(o.first, { "train", "boulder", "steam", "arm" }, "처음 네 공격")
	t.eq({ o.pairApart, o.waves, o.retry, o.slow, o.slowUntil }, { 0.85, 2, 0.1, 1.5, 2 }, "차례")
	local b = Config.Boss
	t.eq({ b.hp, b.plates, b.arms, b.armHp, b.chimneys, b.chimneyHp, b.stagger, b.staggerMul }, { 120, 60, 2, 3.5, 1, 3, 3, 2 }, "보스")
	t.eq({ b.phase2, b.phase3, b.phaseRest, b.z, b.height, b.bleed }, { 0.65, 0.3, 1.8, -9, 24, 0.5 }, "단계")
	local s = Config.Storm
	t.eq({ s.charge, s.start, s.seconds, s.mul, s.finale, s.perBoulder, s.perSlip }, { 20, 0.5, 5, 2, 3, 0.1, 0.25 }, "폭풍")
	local p = Config.Player
	t.eq({ p.walk, p.rollSeconds, p.rollDistance, p.rollSafe, p.rollEvery, p.slipWindow }, { 16, 0.45, 14, 0.35, 1, 0.3 }, "구르기")
	t.eq({ p.lives, p.maxLives, p.hitSafe, p.pushSeconds }, { 3, 6, 1.5, 0.3 }, "목숨")
	t.eq(
		{ Config.livesFor(0), Config.livesFor(2), Config.livesFor(3), Config.livesFor(4), Config.livesFor(9) },
		{ 3, 3, 4, 5, 6 },
		"도움"
	)
end)

test("첫 네 공격은 하나씩, 낯선 공격은 알림이 길고 목숨을 안 깎는다", function(t)
	local state = Rules.new({ seed = 3 })
	local calls, warns = {}, {}
	run(state, 24, 0, function(event)
		if event.kind == "call" and #calls < 6 then
			table.insert(calls, event)
		elseif event.kind == "warn" and #warns < 8 then
			table.insert(warns, event.hazard)
		elseif event.kind == "hit" and #calls <= 4 then
			t.ok(event.practice, "첫 네 공격은 연습")
		end
	end)
	t.eq({ calls[1].attack, calls[2].attack, calls[3].attack }, { "train", "boulder", "steam" }, "차례")
	t.ok(calls[1].first and calls[2].first, "답을 말로 알려 준다")
	t.near(warns[1].from - warns[1].warnAt, 1.1 * 1.5, 0.001, "첫 열차 알림")
	-- 한 번 본 사람에게는 연습이 아니다
	local again = Rules.new({ seed = 3, seen = familiar() })
	t.ok(not again.practice, "두 번째 판은 연습이 아니다")
end)

test("같은 공격이 잇따르지 않고, 팔은 혼자, 물결은 둘까지, 열차는 내 줄에 붙지 않게", function(t)
	local pairsSeen, trains = 0, 0
	for seed = 1, 12 do
		local last, drawn = nil, 0
		Bot.fight(rules, "perfect", {
			seed = seed,
			seen = familiar(),
			limit = 90,
			watch = function(state)
				-- 차례로 뽑힌 것(겹쳐 나온 둘째는 빼고)이 잇따라 같지 않다
				if state.attacks ~= drawn then
					drawn = state.attacks
					if state.last == last then
						t.fail("같은 공격이 잇따라 뽑혔다: " .. last)
					end
					last = state.last
				end
				local alive, wave, arm = 0, -1, false
				for _, item in state.hazards do
					if not item.cancelled and item.till > state.t and item.wave ~= wave then
						wave = item.wave
						alive += 1
					end
				end
				if alive > 2 then
					t.fail("물결이 셋")
				end
				pairsSeen += if alive == 2 then 1 else 0
				for _, event in state.events do
					if event.kind == "call" then
						if event.attack == "train" then
							local hot = {}
							local mine = false
							for _, item in state.hazards do
								if item.kind == "train" and state.t - item.warnAt < 0.03 then
									table.insert(hot, item.x)
									mine = mine or math.abs(item.x - state.x) <= 5.01
								end
							end
							trains += 1
							t.ok(mine, "내가 선 줄이 들어간다")
							table.sort(hot)
							for index = 2, #hot do
								t.ok(hot[index] - hot[index - 1] >= 20, "붉은 줄끼리 붙지 않는다")
							end
						end
					elseif event.kind == "warn" and event.attack == "arm" then
						for _, item in state.hazards do
							if item ~= event.hazard and not item.gone and item.till > state.t + 0.01 then
								arm = true
							end
						end
					end
				end
				if arm then
					t.fail("팔이 다른 공격과 함께 나왔다")
				end
			end,
		})
	end
	t.ok(pairsSeen > 100, "겹침이 실제로 있다")
	t.ok(trains > 30, "열차를 충분히 봤다")
end, 9)

for part = 1, 4 do
	test("씨앗 750개: 알린 공격마다 피할 길이 있고, 그 길을 따라가면 안 맞는다 (" .. part .. ")", function(t)
		local seeds, alarms, worst = 0, 0, 0
		-- 아무렇게나 걷는 사람: 어느 자리에서든 길이 있어야 한다
		for seed = part, 3000, 4 do
			seeds += 1
			Bot.fight(rules, "wander", {
				seed = seed * 7,
				seen = familiar(),
				limit = 16,
				immortal = true,
				fire = 0.85,
				watch = function(state)
					if state.over then
						return
					end
					if state.t < 0.03 then
						state.hp = ({ 120, 76, 34 })[seed % 3 + 1] -- 세 단계를 고루 본다
					end
					local fresh = false
					for _, event in state.events do
						fresh = fresh or event.kind == "warn"
					end
					if not fresh then
						return
					end
					alarms += 1
					-- 지금 막 맞아 밀려나는 중이면 1.5초 안 맞으므로 본다 해도 쉽다. 그대로 함께 본다.
					local now = state.t - Config.TICK -- 알린 그 걸음
					local plan = Path.find(state.hazards, now, state.x, state.z, math.max(0, state.rollReady - now), 0)
					if not plan then
						worst += 1
						return
					end
					for step = 0, 120 do
						local later = step * 0.02
						local px, pz = Path.at(plan, state.x, state.z, later)
						-- 방금 맞아 안 맞는 동안이거나, 구르는 앞부분
						local safe = now + later < state.safeUntil
							or plan.roll and later >= plan.wait and later <= plan.wait + Config.Player.rollSafe
						if not safe then
							for _, item in state.hazards do
								if Hazard.hits(item, now + later, px, pz, Config.Player.radius) then
									worst += 1
									return
								end
							end
						end
					end
				end,
			})
		end
		t.ok(alarms > 3000, "알림을 충분히 봤다: " .. alarms)
		t.eq(worst, 0, "피할 길이 없는 알림")
	end, 24)
end

test("맞음은 초당 60, 30, 15프레임에서 같다", function(t)
	local function play(seed, rate)
		local state = Rules.new({ seed = seed, seen = familiar() })
		local log = {}
		local x, z, vx, vz = 0, 22, 0, 0
		for frame = 0, 40 * rate - 1 do
			-- 0.4초마다 방향을 바꾼다(세 빠르기 모두 같은 때). 점은 프레임 사이에서 곧은 줄이다.
			if frame % (rate * 2 / 5) == 0 then
				local turn = frame / (rate * 2 / 5)
				local angle = turn * 2.4 + seed
				vx, vz = math.cos(angle) * 8, math.sin(angle) * 6
			end
			if state.roll or state.push then
				x, z = state.x, state.z
			else
				x, z = x + vx / rate, z + vz / rate
			end
			Rules.step(state, 1 / rate, math.clamp(x, -24, 24), math.clamp(z, 1, 35), 0.85, nil)
			for _, event in Rules.drain(state) do
				if event.kind == "hit" then
					table.insert(log, event.attack)
					state.lives = 99
				end
			end
			if #log >= 1 then
				break -- 밀려난 뒤에는 자리가 프레임 경계에 따라 조금 달라진다. 첫 맞음만 견준다
			end
		end
		return log[1], state.stats.firstHit
	end
	local hits = 0
	for seed = 1, 20 do
		local kind, at = play(seed, 60)
		for _, rate in { 30, 15 } do
			local other, when = play(seed, rate)
			t.eq(other, kind, "맞은 것, 씨앗 " .. seed)
			if kind then
				t.near(when, at, 0.021, "맞은 때")
			end
		end
		hits += if kind then 1 else 0
	end
	t.ok(hits >= 12, "실제로 맞은 판이 많다: " .. hits)
end, 3)

test("구르기: 거리, 안 맞는 동안, 기다림, 아슬", function(t)
	local state = Rules.new({ seed = 1, seen = familiar() })
	state.nextAt = 1e9
	run(state, 0.2)
	t.ok(Rules.pressRoll(state, 1, 0), "구른다")
	t.ok(not Rules.pressRoll(state, 1, 0), "바로 또 못 구른다")
	run(state, 0.5)
	t.near(state.x, 14, 0.01, "14스터드")
	run(state, 0.5)
	state.hazards = { hazard("arm", { warnAt = state.t - 1, from = state.t, till = state.t + 9, x = 0 }) }
	t.ok(Rules.pressRoll(state, -1, 0), "1초 뒤에는 된다")
	-- 막대를 안 밀었으면 카메라 쪽
	local other = Rules.new({ seed = 1, seen = familiar() })
	other.nextAt = 1e9
	Rules.pressRoll(other, 0, 0)
	run(other, 0.5)
	t.ok(other.z > 30 and math.abs(other.x) < 0.01, "뒤쪽으로 구른다")
	-- 조금 일찍 누르면 기억했다가
	run(other, 0.4)
	t.ok(not Rules.pressRoll(other, 0, -1), "0.1초 이르다")
	run(other, 0.3)
	t.eq(other.stats.rolls, 2, "기억했다가 구른다")

	-- 아슬: 그대로 있었으면 0.3초 안에 맞을 때만
	for _, case in { { 0.2, 1 }, { 0.5, 0 } } do
		local s = Rules.new({ seed = 1, seen = familiar() })
		s.nextAt = 1e9
		local charge = s.charge
		table.insert(s.hazards, hazard("steam", { x = 0, z = 22, from = s.t + case[1], till = s.t + case[1] + 0.3 }))
		Rules.pressRoll(s, 1, 0)
		t.eq(s.stats.slips, case[2], "아슬 " .. case[1])
		t.near(s.charge - charge, case[2] * 0.25, 0.001, "폭풍 게이지")
		run(s, 1)
		t.eq(s.lives, 3, "안 맞았다")
	end
end)

test("맞으면 목숨 하나, 밀려나고, 1.5초 안 맞고, 셋이면 진다", function(t)
	local state = Rules.new({ seed = 1, seen = familiar() })
	state.nextAt = 1e9
	local function put()
		table.insert(state.hazards, hazard("steam", { x = state.x, z = state.z, from = state.t + 0.1, till = state.t + 0.4 }))
	end
	put()
	run(state, 0.5)
	t.eq(state.lives, 2, "하나 잃는다")
	t.near(state.z, 26, 0.1, "밀려났다")
	put()
	run(state, 0.5)
	t.eq(state.lives, 2, "방금 맞았으면 안 맞는다")
	run(state, 1.1)
	put()
	run(state, 2)
	put()
	run(state, 0.5)
	t.eq(state.over, "lose", "셋이면 진다")
	t.eq(state.stats.hits.steam, 3, "맞은 원인")
	t.ok(not Rules.pressRoll(state, 1, 0), "끝난 뒤에는 못 구른다")
end)

test("무기 부수기: 팔과 굴뚝, 주저앉음, 떠 있던 것이 지워짐", function(t)
	for _, kind in { "arm", "steam" } do
		local state = Rules.new({ seed = 1, seen = familiar() })
		state.nextAt = 1e9
		local weapon = hazard(kind, { id = 50, x = -40, z = 99, warnAt = 0, from = 90, till = 99, dir = 1 })
		local rock = hazard("boulder", { id = 51, x = 20, z = 5, warnAt = 9, from = 95, till = 96 })
		state.hazards = { weapon, rock }
		local seen = {}
		local hp = state.hp
		run(state, 1, 0)
		t.eq(Rules.autoTarget(state).kind, if kind == "arm" then "arm" else "chimney", "빛나는 무기를 저절로 겨눈다")
		run(state, 3.6, 1, function(event)
			seen[event.kind] = (seen[event.kind] or 0) + 1
		end)
		t.eq(seen.weapon, 1, kind .. " 부서짐")
		t.eq(seen.chip, 2, "그 전에 조각 둘")
		t.ok(seen.cancel == 2 or seen.cancel == 1, "떠 있던 것이 지워진다")
		t.ok(rock.cancelled, "바위도 함께")
		t.ok(state.stagger > 2, "3초 주저앉는다")
		t.ok(hp - state.hp > 1.4, "몸에도 피해가 들어간다")
		local before = state.hp
		run(state, 1, 1)
		t.near(before - state.hp, 2, 0.06, "주저앉으면 두 배")
	end
end)

test("바위는 알림 0.3초 뒤부터 쏠 수 있고, 먼저 떨어질 것부터", function(t)
	local state = Rules.new({ seed = 1, seen = familiar() })
	state.nextAt = 1e9
	local first = hazard("boulder", { id = 60, x = 20, z = 5, warnAt = state.t, from = state.t + 1.3, till = state.t + 1.42 })
	local second = hazard("boulder", { id = 61, x = -20, z = 5, warnAt = state.t, from = state.t + 1.5, till = state.t + 1.62 })
	state.hazards = { second, first }
	t.eq(Rules.autoTarget(state).kind, "body", "아직 못 쏜다")
	run(state, 0.34, 1)
	t.eq(Rules.autoTarget(state), { kind = "boulder", id = 60 }, "먼저 떨어질 것")
	t.eq(Rules.resolve(state, { kind = "boulder", id = 61 }), { kind = "boulder", id = 61 }, "일부러 겨눈 것이 먼저")
	run(state, 0.75, 1)
	t.eq(state.stats.boulders, 2, "둘 다 깨졌다")
	t.ok(first.gone and second.gone, "깨진 바위는 안 맞는다")
end)

test("철판은 2초마다 한 장, 폭풍은 두 배와 마지막 한 방, 단계가 바뀐다", function(t)
	local state = Rules.new({ seed = 1, seen = familiar() })
	state.nextAt = 1e9
	local count = {}
	local function watch(event)
		count[event.kind] = (count[event.kind] or 0) + 1
	end
	run(state, 9.9, 1, watch)
	t.eq(count.plate, 4, "9.9초에 네 장")
	t.near(state.hp, 120 - 9.9, 0.05, "체력")
	run(state, 0.3, 1, watch)
	t.eq(count.storm, 1, "10초에 폭풍(반 찬 채 시작)")
	local hp = state.hp
	run(state, 2, 1, watch)
	t.near(hp - state.hp, 4, 0.1, "폭풍은 두 배")
	run(state, 3.2, 1, watch)
	t.eq(count.finale, 1, "마지막 한 방")
	run(state, 120, 1, watch)
	t.eq(state.over, "win", "이긴다")
	t.eq(count.phase, 2, "단계가 두 번 바뀐다")
	t.eq(state.plates, 0, "철판이 모두 떨어졌다")
	t.eq(count.plate, 60, "철판 60장이 하나씩")
	t.eq(Rules.percent(state), 0, "0%")
end)
