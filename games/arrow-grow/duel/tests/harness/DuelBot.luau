-- 사람 모형: tools/sim_duel.py 의 사람을 그대로 옮겼다. 공격을 알아챈 뒤(반응) 걸어서 피할 길을 찾고, 없으면 구른다.
-- 자리와 때에 오차가 있고, 공격을 볼수록 실수와 오차와 반응이 준다.
-- 로봇은 규칙(DuelRules)의 상태를 읽기만 하고, 돌려주는 것은 "어느 쪽으로 걷나 / 지금 구르나" 뿐이다.

local DuelBot = {}
DuelBot.__index = DuelBot

-- rt 반응, rs 반응의 흩어짐, m 남는 실수, m0 처음의 실수, mk 배우는 빠르기, pos 자리 오차, jit 구르기 때 오차, acc 맞힘
DuelBot.KINDS = {
	fast = { rt = 0.27, rs = 0.15, m = 0.02, m0 = 0.30, mk = 10, pos = 0.5, jit = 0.05, acc = 0.88 },
	normal = { rt = 0.40, rs = 0.2, m = 0.05, m0 = 0.40, mk = 16, pos = 0.8, jit = 0.08, acc = 0.85 },
	slow = { rt = 0.55, rs = 0.25, m = 0.09, m0 = 0.50, mk = 24, pos = 1.1, jit = 0.11, acc = 0.80 },
	perfect = { rt = 0.5, rs = 0, m = 0, m0 = 0, mk = 0.01, pos = 0, jit = 0, acc = 0.85 },
	still = { rt = 9, rs = 0, m = 1, m0 = 0, mk = 1, pos = 0, jit = 0, acc = 0.85, still = true },
	wander = { rt = 9, rs = 0, m = 1, m0 = 0, mk = 1, pos = 0, jit = 0, acc = 0.85, wander = true },
}

local exp, log, sqrt, cos, sin, pi, abs, min, max = math.exp, math.log, math.sqrt, math.cos, math.sin, math.pi, math.abs, math.min, math.max
local DIRS = {}
for a = 0, 15 do
	DIRS[a + 1] = { cos(a * pi / 8), sin(a * pi / 8) }
end
local WALKS = { 0.25, 0.5, 0.8, 1.2 }

function DuelBot.new(rules, kind, seed)
	local self = setmetatable({}, DuelBot)
	self.rules = rules -- { Config, Hazard }
	self.h = if type(kind) == "table" then kind else DuelBot.KINDS[kind]
	self.seed = math.floor(seed) * 104729 % 2147483646 + 1
	self.known = {} -- [공격 번호] = { at, ex, ez }
	self.nextDecide = 0
	self.vx, self.vz = 0, 0
	self.planAt = nil
	self.rx, self.rz = 0, 0
	self.wanderLeft = 0
	return self
end

function DuelBot:rand()
	self.seed = self.seed * 48271 % 2147483647
	return (self.seed - 1) / 2147483646
end

function DuelBot:gauss()
	return sqrt(-2 * log(1 - self:rand())) * cos(2 * pi * self:rand())
end

-- 새로 알려진 공격을 언제 알아채는지 정한다.
function DuelBot:notice(state)
	local h = self.h
	local wave, lost, base, firstAt = nil, false, 0, 0
	for _, hazard in state.hazards do
		if self.known[hazard.id] then
			continue
		end
		local seen = state.seen[hazard.kind] - 1
		if wave ~= hazard.wave then
			wave = hazard.wave
			local chain = hazard.kind == "steam"
				and self.steamAt ~= nil
				and abs(hazard.warnAt - self.steamAt - self.rules.Config.Attack.steam.gap) < 0.45
			if hazard.kind == "steam" then
				self.steamAt = hazard.warnAt
			end
			lost = not chain and self:rand() < h.m + h.m0 * exp(-seen / h.mk)
			base = h.rt * (1 + 0.5 * exp(-seen / h.mk)) * exp(h.rs * self:gauss())
			for _, other in state.hazards do
				if other.wave ~= hazard.wave and not other.gone and other.from > state.t and state.t - other.warnAt < 0.6 then
					base += 0.12
					break
				end
			end
			if chain then
				base *= 0.5
			end
			firstAt = if lost then hazard.from + (self:rand() - 0.5) * 0.7 else hazard.warnAt + base
		end
		local blur = h.pos * (0.6 + 0.9 * exp(-seen / h.mk))
		local own = if lost then hazard.from + (self:rand() - 0.5) * 0.7 else firstAt
		self.known[hazard.id] = { at = max(firstAt, own), ex = self:gauss() * blur, ez = self:gauss() * blur }
	end
end

-- 매 걸음 부른다. 돌려주는 것: 걷는 방향 x, z(길이 0~1), 구를 방향 x, z 또는 nil
function DuelBot:act(state, dt)
	local h = self.h
	local Config, hits = self.rules.Config, self.rules.Hazard.hits
	local clamp = Config.clamp
	local t, x, z = state.t, state.x, state.z
	self:notice(state)
	if h.still then
		return 0, 0, nil, nil
	end
	if h.wander then
		self.wanderLeft -= dt
		if self.wanderLeft <= 0 then
			local a, s = self:rand() * 2 * pi, if self:rand() < 0.75 then 1 else 0
			self.vx, self.vz = cos(a) * s, sin(a) * s
			self.wanderLeft = 0.3 + self:rand() * 1.3
		end
		return self.vx, self.vz, nil, nil
	end
	local stunned = state.push ~= nil
	if stunned then
		self.planAt = nil
	end
	local cooldown = max(0, state.rollReady - t)
	if t >= self.nextDecide and not state.roll and not stunned then
		self.nextDecide = t + 0.1 - 1e-6
		local acting, blurs = {}, {}
		for _, hazard in state.hazards do
			local note = self.known[hazard.id]
			if not hazard.gone and note and note.at <= t and hazard.till >= t then
				table.insert(acting, hazard)
				table.insert(blurs, note)
			end
		end
		local count = #acting
		local hx, hz = 0, 36 * 0.62
		local best, bx, bz, cost = 1e9, 0, 0, 1e9
		for a = 0, 16 do
			for m = 1, 4 do
				if a == 0 and m > 1 then
					break
				end
				local dx, dz, walk = 0, 0, 0
				if a > 0 then
					dx, dz, walk = DIRS[a][1], DIRS[a][2], WALKS[m]
				end
				local ex, ez = clamp(x + dx * 16 * walk, z + dz * 16 * walk)
				local extra = 0.05 * sqrt((ex - hx) ^ 2 + (ez - hz) ^ 2) + (if a == 0 then 0 else 0.35 + 0.25 * walk)
				local c = 0
				if count > 0 and extra < best then
					local px, pz = x, z
					for s = 1, 45 do
						local later = s * 0.04
						if a > 0 and later <= walk + 0.02 then
							px, pz = clamp(px + dx * 0.64, pz + dz * 0.64)
						end
						for q = 1, count do
							if hits(acting[q], t + later, px - blurs[q].ex, pz - blurs[q].ez, 2.4) then
								c += 100
								break
							end
						end
						if c + extra >= best or c >= 400 then
							break
						end
					end
				end
				cost = min(c, 400) + extra
				if cost < best then
					best, bx, bz = cost, dx, dz
				end
			end
		end
		if best >= 90 and cooldown <= 0.35 and not self.planAt then
			local rb, at = 1e9, nil
			for a = 1, 16 do
				local dx, dz = DIRS[a][1], DIRS[a][2]
				local cw = {}
				for w = 0, 11 do
					local wait = cooldown + w * 0.08
					local c, px, pz = 0, x, z
					for s = 1, 45 do
						local later = s * 0.04
						if later > wait and later <= wait + 0.45 then
							px, pz = clamp(px + dx * 14 / 0.45 * 0.04, pz + dz * 14 / 0.45 * 0.04)
						end
						if later >= wait and later <= wait + 0.35 then
							continue
						end
						for q = 1, count do
							if hits(acting[q], t + later, px - blurs[q].ex, pz - blurs[q].ez, 1.3) then
								c += 100
								break
							end
						end
						if c >= 400 then
							break
						end
					end
					cw[w] = min(c, 400) + 0.03 * sqrt((px - hx) ^ 2 + (pz - hz) ^ 2) + 0.02 * w + 1
				end
				for w = 0, 10 do
					local c = cw[w] + 0.3 * (if w > 0 then cw[w - 1] else cw[w]) + 0.3 * cw[w + 1]
					if cw[w] < 100 and c < rb then
						rb, at = c, cooldown + w * 0.08
						self.rx, self.rz = dx, dz
					end
				end
			end
			if at then
				self.planAt = t + max(0, at + 0.03 + self:gauss() * h.jit * (0.7 + 0.9 * exp(-state.seen.arm / h.mk)))
			end
		end
		self.vx, self.vz = bx, bz
		if self.planAt then
			self.vx, self.vz = 0, 0
		end
	end
	if self.planAt and t >= self.planAt and cooldown <= 0 and not stunned then
		self.planAt = nil
		return 0, 0, self.rx, self.rz
	end
	return self.vx, self.vz, nil, nil
end

-- 규칙만 놓고 한 판을 돌린다. 걸음은 dt 초.
function DuelBot.fight(rules, kind, options)
	local DuelRules = rules.Rules
	local state = DuelRules.new(options)
	local bot = DuelBot.new(rules, kind, options.seed + 17)
	local dt = options.dt or 0.02
	local x, z = state.x, state.z
	local limit = options.limit or 300
	while not state.over and state.t < limit do
		local vx, vz, rx, rz = bot:act(state, dt)
		if rx then
			DuelRules.pressRoll(state, rx, rz)
		end
		if not state.roll and not state.push then
			x, z = rules.Config.clamp(state.x + vx * 16 * dt, state.z + vz * 16 * dt)
		else
			x, z = state.x, state.z
		end
		DuelRules.step(state, dt, x, z, if options.fire then options.fire else bot.h.acc)
		if options.immortal and state.lives < 50 then
			state.lives = 99
			if state.over == "lose" then
				state.over = nil
			end
		end
		if options.watch then
			options.watch(state)
		end
		table.clear(state.events)
	end
	return state
end

-- 한 사람이 이기고 지며 거듭 한다.
function DuelBot.career(rules, kind, seed, fights)
	local seen, lost, out = {}, 0, {}
	for index = 1, fights do
		local state = DuelBot.fight(rules, kind, { seed = seed * 1000 + index, seen = seen, lost = lost })
		local won = state.over == "win"
		if not won then
			lost += 1
		end
		out[index] = { won = won, seconds = state.t, left = state.hp / 120, stats = state.stats, lives = state.maxLives - state.lives }
	end
	return out
end

return DuelBot
