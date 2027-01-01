--!strict
-- 한 판의 규칙: 공격 차례, 판정, 내구, 폭풍, 목숨. 화면도 로블록스 서비스도 모르는 순수 계산이다.
-- 화면은 매 프레임 step()에 내 자리와 "쏘고 있는가"만 넣고, state.events 에 쌓인 일을 그린다.
-- 시험 로봇도 같은 함수를 쓴다.

local DuelConfig = require(script.Parent:WaitForChild("DuelConfig"))
local DuelHazard = require(script.Parent:WaitForChild("DuelHazard"))
local DuelPath = require(script.Parent:WaitForChild("DuelPath"))

local DuelRules = {}

type Kind = DuelConfig.Kind
type Hazard = DuelHazard.Hazard

export type Target = { kind: "boulder" | "arm" | "chimney" | "body", id: number }

export type Event = {
	kind: string,
	hazard: Hazard?,
	attack: Kind?,
	count: number?,
	practice: boolean?,
	first: boolean?, -- 아직 낯선 공격(말로 답을 알려 준다)
}

-- follow: 뒤따를 증기의 수. chain: 앞 증기에 이어지는 것(새 공격으로 세지 않는다)
type Pending = { at: number, kind: Kind, slow: number, follow: number, chain: boolean }

-- 구르기와 밀려남. 시작한 자리와 방향이 정해지면 그 뒤의 자리는 시각만으로 정해진다.
type Dash = { at: number, x: number, z: number, dx: number, dz: number, far: number, seconds: number }

export type State = {
	t: number,
	left: number, -- 아직 한 걸음이 안 된 시간
	over: string?, -- "win" | "lose"
	x: number,
	z: number,
	lives: number,
	maxLives: number,
	hp: number,
	phase: number,
	practice: boolean,
	hazards: { Hazard },
	events: { Event },
	seen: { [Kind]: number }, -- 접속한 동안 본 횟수(판이 바뀌어도 이어진다)
	safeUntil: number, -- 맞은 뒤 이때까지 안 맞는다
	roll: Dash?,
	push: Dash?,
	landing: { x: number, z: number }?, -- 구르기나 밀려남이 이 프레임에 끝났을 때의 끝자리
	rollReady: number,
	wantRoll: { dx: number, dz: number, till: number }?,
	arms: number,
	armHp: number,
	chimneys: number,
	chimneyHp: number,
	stagger: number, -- 주저앉아 있을 남은 시간
	charge: number,
	storm: number, -- 폭풍의 남은 시간
	attacks: number, -- 지금까지 꺼낸 공격 수
	nextAt: number,
	bag: { Kind },
	bagAt: number,
	last: Kind?,
	pending: { Pending },
	nextId: number,
	wave: number,
	plates: number, -- 남은 철판
	seed: number,
	stats: {
		rolls: number,
		slips: number,
		boulders: number,
		weapons: number,
		storms: number,
		plates: number,
		delays: number, -- 길이 없어서 미룬 횟수
		hits: { [Kind]: number },
		breakAt: number, -- 마지막으로 무언가 부서진 때
		quiet: number, -- 부서짐 사이 가장 긴 빈틈
		firstHit: number?,
	},
}

local TICK = DuelConfig.TICK
local P, A, O, B, S = DuelConfig.Player, DuelConfig.Attack, DuelConfig.Order, DuelConfig.Boss, DuelConfig.Storm
local arena = DuelConfig.Arena
local PLATE_HP = B.hp / B.plates

-- 씨앗으로 정해지는 난수(0 이상 1 미만). 어느 기기에서나 같은 수열이 나온다.
local function roll(state: State): number
	state.seed = state.seed * 48271 % 2147483647
	return (state.seed - 1) / 2147483646
end

local function pick(state: State, n: number): number
	return math.min(n, math.floor(roll(state) * n) + 1)
end

local function emit(state: State, event: Event)
	table.insert(state.events, event)
end

local function broke(state: State)
	local stats = state.stats
	stats.quiet = math.max(stats.quiet, state.t - stats.breakAt)
	stats.breakAt = state.t
end

export type Options = { seed: number, seen: { [Kind]: number }?, lost: number? }

function DuelRules.new(options: Options): State
	local seen: { [Kind]: number } = options.seen or {}
	local total = 0
	for _, kind in DuelConfig.KINDS do
		seen[kind] = seen[kind] or 0
		total += seen[kind]
	end
	local lives = DuelConfig.livesFor(options.lost or 0)
	local state: State = {
		t = 0,
		left = 0,
		over = nil,
		x = arena.startX,
		z = arena.startZ,
		lives = lives,
		maxLives = lives,
		hp = B.hp,
		phase = 1,
		practice = total == 0,
		hazards = {},
		events = {},
		seen = seen,
		safeUntil = -1,
		roll = nil,
		push = nil,
		landing = nil,
		rollReady = 0,
		wantRoll = nil,
		arms = B.arms,
		armHp = B.armHp,
		chimneys = B.chimneys,
		chimneyHp = B.chimneyHp,
		stagger = 0,
		charge = S.start,
		storm = 0,
		attacks = 0,
		nextAt = O.opening,
		bag = {},
		bagAt = 1,
		last = nil,
		pending = {},
		nextId = 1,
		wave = 0,
		plates = B.plates,
		seed = math.floor(options.seed) * 7919 % 2147483646 + 1,
		stats = {
			rolls = 0,
			slips = 0,
			boulders = 0,
			weapons = 0,
			storms = 0,
			plates = 0,
			delays = 0,
			hits = { train = 0, boulder = 0, arm = 0, steam = 0 },
			breakAt = 0,
			quiet = 0,
			firstHit = nil,
		},
	}
	for _ = 1, 3 do
		roll(state)
	end
	return state
end

----------------------------------------------------------------------------------------------------
-- 공격 꺼내기

local function usable(state: State, kind: Kind): boolean
	return not (kind == "arm" and state.arms <= 0) and not (kind == "steam" and state.chimneys <= 0)
end

-- 섞은 주머니에서 하나. 같은 것이 잇따르지 않는다.
local function drawKind(state: State): Kind
	for _ = 1, 12 do
		if state.bagAt > #state.bag then
			local bag = table.clone(DuelConfig.KINDS)
			for index = #bag, 2, -1 do
				local other = pick(state, index)
				bag[index], bag[other] = bag[other], bag[index]
			end
			if bag[1] == state.last then
				bag[1], bag[#bag] = bag[#bag], bag[1]
			end
			state.bag = bag
			state.bagAt = 1
		end
		local kind = state.bag[state.bagAt]
		state.bagAt += 1
		if usable(state, kind) and kind ~= state.last then
			return kind
		end
	end
	return if state.last == "train" then "boulder" else "train"
end

local function make(state: State, kind: Kind, x: number, z: number, from: number, till: number): Hazard
	local hazard: Hazard = {
		id = state.nextId,
		kind = kind,
		wave = state.wave,
		x = x,
		z = z,
		dir = 1,
		warnAt = state.t,
		from = from,
		till = till,
		hp = if kind == "boulder" then A.boulder.hp else 0,
		gone = false,
		cancelled = false,
		landed = false,
	}
	state.nextId += 1
	return hazard
end

-- 지금 내 자리를 보고 공격 하나의 모양을 정한다.
local function shape(state: State, kind: Kind, slow: number, busy: boolean): { Hazard }
	local out: { Hazard } = {}
	local t, x, z = state.t, state.x, state.z
	if kind == "train" then
		local count = A.train.count[state.phase]
		if busy then
			count = math.min(count, A.train.mostWhenBusy)
		end
		-- 내가 선 줄은 꼭 들어가고, 붉은 줄끼리는 붙지 않는다.
		local mine = math.clamp(math.floor(x / arena.laneWidth + arena.lanes / 2) + 1, 1, arena.lanes)
		local hot: { [number]: boolean } = { [mine] = true }
		local got = 1
		for _ = 1, 40 do
			if got >= count then
				break
			end
			local lane = pick(state, arena.lanes)
			if not hot[lane] and not hot[lane - 1] and not hot[lane + 1] then
				hot[lane] = true
				got += 1
			end
		end
		local from = t + A.train.warn * slow
		for lane = 1, arena.lanes do
			if hot[lane] then
				table.insert(out, make(state, kind, DuelConfig.laneX(lane), 0, from, from + DuelHazard.TRAIN_SECONDS))
			end
		end
	elseif kind == "boulder" then
		local count = A.boulder.count[state.phase]
		if busy then
			count = math.min(count, A.boulder.mostWhenBusy)
		end
		local spots = { { x, z } }
		for _ = 2, count do
			local bx, bz = x, z
			for _ = 1, 20 do
				bx = x + (roll(state) * 2 - 1) * A.boulder.reach
				bz = z + (roll(state) * 2 - 1) * A.boulder.reach
				bx, bz = DuelConfig.clamp(bx, bz)
				local clear = true
				for _, spot in spots do
					local dx, dz = spot[1] - bx, spot[2] - bz
					if dx * dx + dz * dz < A.boulder.apart * A.boulder.apart then
						clear = false
					end
				end
				if clear then
					break
				end
			end
			table.insert(spots, { bx, bz })
		end
		-- 내 자리의 것이 마지막에 떨어진다.
		for index, spot in spots do
			local order = if index == 1 then count - 1 else index - 2
			local from = t + A.boulder.warn * slow + A.boulder.gap * order
			table.insert(out, make(state, kind, spot[1], spot[2], from, from + A.boulder.last))
		end
	elseif kind == "arm" then
		local from = t + A.arm.warn * slow
		local hazard = make(state, kind, 0, 0, from, from + DuelHazard.ARM_SECONDS)
		hazard.dir = if roll(state) < 0.5 then 1 else -1
		table.insert(out, hazard)
	else
		local from = t + A.steam.warn * slow
		table.insert(out, make(state, kind, x, z, from, from + A.steam.last))
	end
	return out
end

-- 다음 공격을 예약한다.
local function schedule(state: State)
	local t = state.t
	local intro = state.attacks < #O.first
	local kind: Kind
	local slow = 1
	if intro then
		kind = O.first[state.attacks + 1]
	else
		kind = drawKind(state)
	end
	if state.seen[kind] < O.slowUntil then
		slow = O.slow
	end
	if kind == "arm" then
		-- 팔은 혼자 나온다: 앞 공격이 다 끝나야 든다.
		local till = t
		for _, hazard in state.hazards do
			if not hazard.gone then
				till = math.max(till, hazard.till)
			end
		end
		for _, item in state.pending do
			till = math.max(till, item.at + 1.6)
		end
		if till > t then
			state.nextAt = till + 0.05
			if not intro then
				state.bagAt -= 1
			end
			return
		end
	end
	state.last = kind
	state.attacks += 1
	local follow = if kind == "steam" then A.steam.count[state.phase] - 1 else 0
	table.insert(state.pending, { at = t, kind = kind, slow = slow, follow = follow, chain = false })

	local gap = O.gap[state.phase]
	if kind == "arm" then
		gap = math.max(gap, A.arm.warn * slow + DuelHazard.ARM_SECONDS - A.arm.nextBefore)
	elseif state.attacks > #O.first and roll(state) < O.pairChance[state.phase] then
		-- 겹침: 열차, 바위, 증기 가운데 둘. 둘째는 첫째보다 늦게 닿는다.
		local others: { Kind } = {}
		for _, other in DuelConfig.KINDS do
			if other ~= kind and other ~= "arm" and usable(state, other) then
				table.insert(others, other)
			end
		end
		if #others > 0 then
			local second = others[pick(state, #others)]
			local later = math.max(0, A[kind].warn + O.pairApart - A[second].warn)
			local more = if second == "steam" then A.steam.count[state.phase] - 1 else 0
			table.insert(state.pending, { at = t + later, kind = second, slow = 1, follow = more, chain = false })
			gap += later * 0.6
		end
	end
	state.nextAt = t + gap * (if slow > 1 then 1.25 else 1)
end

-- 아직 닿지 않은 물결의 수.
local function waves(state: State): number
	local count, last = 0, -1
	for _, hazard in state.hazards do
		if not hazard.cancelled and hazard.till > state.t and hazard.wave ~= last then
			count += 1
			last = hazard.wave
		end
	end
	return count
end

-- 이 공격을 지금 알려도 피할 길이 있는가.
local function fair(state: State, fresh: { Hazard }): boolean
	local all = table.clone(state.hazards)
	for _, hazard in fresh do
		table.insert(all, hazard)
	end
	local x, z, wait = state.x, state.z, O.waitProof
	if DuelPath.hitWhileWaiting(state.hazards, state.t, x, z, wait) then
		wait = 0 -- 앞 공격을 지금 피해야 하는 때. 가만히 있을 수 없으므로 바로 움직이는 길만 본다
	end
	return DuelPath.find(all, state.t, x, z, math.max(0, state.rollReady - state.t), wait) ~= nil
end

-- 예약된 것 가운데 때가 된 것을 알린다.
local function announce(state: State)
	local index = 1
	while index <= #state.pending do
		local item = state.pending[index]
		if item.at > state.t + 1e-9 then
			index += 1
			continue
		end
		if waves(state) >= O.waves then
			item.at = state.t + O.retry
			index += 1
			continue
		end
		local busy = false
		for _, hazard in state.hazards do
			if not hazard.cancelled and hazard.till > state.t then
				busy = true
				break
			end
		end
		state.wave += 1
		local fresh = shape(state, item.kind, item.slow, busy)
		if not fair(state, fresh) then
			item.at = state.t + O.retry
			state.stats.delays += 1
			index += 1
			continue
		end
		table.remove(state.pending, index)
		local seen = state.seen[item.kind]
		if not item.chain then
			state.seen[item.kind] = seen + 1
		end
		for _, hazard in fresh do
			table.insert(state.hazards, hazard)
			emit(state, { kind = "warn", hazard = hazard, attack = item.kind })
		end
		emit(state, { kind = "call", attack = item.kind, first = not item.chain and seen < O.slowUntil })
		if item.follow > 0 then
			table.insert(state.pending, { at = state.t + A.steam.gap, kind = "steam", slow = 1, follow = item.follow - 1, chain = true })
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 나: 구르기, 맞음

local function dashAt(dash: Dash, t: number): (number, number)
	local far = dash.far * math.clamp((t - dash.at) / dash.seconds, 0, 1)
	return DuelConfig.clamp(dash.x + dash.dx * far, dash.z + dash.dz * far)
end

-- 규칙이 정한 내 자리. 구르거나 밀려나는 동안에는 화면이 몸을 여기로 옮긴다. 아니면 nil.
function DuelRules.forced(state: State): (number?, number?)
	local dash = state.roll or state.push
	if not dash then
		local landing = state.landing
		if landing then
			return landing.x, landing.z -- 프레임이 길어도 거리가 모자라지 않게 끝자리에 놓는다
		end
		return nil, nil
	end
	return dashAt(dash, state.t + state.left)
end

local function beginRoll(state: State, dx: number, dz: number)
	local length = math.sqrt(dx * dx + dz * dz)
	if length < 0.05 then
		dx, dz, length = 0, 1, 1 -- 막대를 안 밀었으면 뒤쪽(카메라 쪽)
	end
	state.wantRoll = nil
	state.stats.rolls += 1
	-- 그대로 서 있었으면 곧 맞았는가
	local slip = false
	if state.t >= state.safeUntil then
		for index = 0, math.floor(P.slipWindow / TICK + 0.5) do
			for _, hazard in state.hazards do
				if DuelHazard.hits(hazard, state.t + index * TICK, state.x, state.z, P.radius) then
					slip = true
				end
			end
			if slip then
				break
			end
		end
	end
	state.roll = {
		at = state.t,
		x = state.x,
		z = state.z,
		dx = dx / length,
		dz = dz / length,
		far = P.rollDistance,
		seconds = P.rollSeconds,
	}
	state.rollReady = state.t + P.rollEvery
	emit(state, { kind = "roll" })
	if slip then
		state.stats.slips += 1
		if state.storm <= 0 then
			state.charge += S.perSlip
		end
		emit(state, { kind = "slip" })
	end
end

-- 구르기 단추. 방향은 경기장 좌표. 구르면 true.
function DuelRules.pressRoll(state: State, dx: number, dz: number): boolean
	if state.over then
		return false
	end
	if state.push or state.t < state.rollReady then
		local wait = math.max(state.rollReady - state.t, if state.push then state.push.at + state.push.seconds - state.t else 0)
		if wait <= P.rollBuffer then
			state.wantRoll = { dx = dx, dz = dz, till = state.t + P.rollBuffer + TICK }
		end
		return false
	end
	beginRoll(state, dx, dz)
	return true
end

-- 맞은 쪽에서 멀어지게 민다.
local function pushFrom(state: State, hazard: Hazard)
	local dx, dz
	if hazard.kind == "arm" then
		dx, dz = hazard.dir, 0
	elseif hazard.kind == "train" then
		dx, dz = if state.x >= hazard.x then 1 else -1, 0
	else
		dx, dz = state.x - hazard.x, state.z - hazard.z
	end
	local length = math.sqrt(dx * dx + dz * dz)
	if length < 0.05 then
		dx, dz, length = 0, 1, 1
	end
	state.roll = nil
	state.wantRoll = nil
	state.push = {
		at = state.t,
		x = state.x,
		z = state.z,
		dx = dx / length,
		dz = dz / length,
		far = P.pushDistance,
		seconds = P.pushSeconds,
	}
end

local function checkHit(state: State)
	local t = state.t
	local dash = state.roll
	if t < state.safeUntil or (dash and t <= dash.at + P.rollSafe + 1e-9) then
		return
	end
	for _, hazard in state.hazards do
		if DuelHazard.hits(hazard, t, state.x, state.z, P.radius) then
			local stats = state.stats
			stats.hits[hazard.kind] += 1
			stats.firstHit = stats.firstHit or t
			local practice = state.practice and state.attacks <= #O.first
			if not practice then
				state.lives -= 1
			end
			state.safeUntil = t + P.hitSafe
			pushFrom(state, hazard)
			emit(state, { kind = "hit", hazard = hazard, attack = hazard.kind, practice = practice, count = state.lives })
			if state.lives <= 0 then
				state.over = "lose"
				emit(state, { kind = "lose", attack = hazard.kind })
			end
			return
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 쏘기

-- 저절로 겨누는 것: 먼저 떨어질 바위 -> 빛나는 무기 -> 몸.
function DuelRules.autoTarget(state: State): Target
	local t = state.t
	local best: Hazard? = nil
	local weapon: Target? = nil
	for _, hazard in state.hazards do
		if hazard.gone then
			continue
		end
		if hazard.kind == "boulder" then
			if t > hazard.warnAt + A.boulder.shootAfter and t < hazard.from and (not best or hazard.from < best.from) then
				best = hazard
			end
		elseif state.stagger <= 0 and t > hazard.warnAt and t < hazard.till then
			if hazard.kind == "arm" and state.arms > 0 then
				weapon = { kind = "arm", id = hazard.id }
			elseif hazard.kind == "steam" and state.chimneys > 0 and not weapon then
				weapon = { kind = "chimney", id = hazard.id }
			end
		end
	end
	if best then
		return { kind = "boulder", id = best.id }
	end
	return weapon or { kind = "body", id = 0 }
end

-- 마우스로 가리킨 것을 지금 쏠 수 있는가. 아니면 저절로 겨눈 것을 쓴다.
function DuelRules.resolve(state: State, wish: Target?): Target
	if wish then
		for _, hazard in state.hazards do
			if hazard.id ~= wish.id or hazard.gone then
				continue
			end
			if wish.kind == "boulder" and state.t > hazard.warnAt + A.boulder.shootAfter and state.t < hazard.from then
				return wish
			end
			local weapon = (wish.kind == "arm" and state.arms > 0) or (wish.kind == "chimney" and state.chimneys > 0)
			if weapon and state.stagger <= 0 and state.t > hazard.warnAt and state.t < hazard.till then
				return wish
			end
		end
	end
	return DuelRules.autoTarget(state)
end

-- 아직 닿지 않은 공격을 모두 지운다.
local function clearAttacks(state: State, alsoArm: boolean)
	table.clear(state.pending)
	for _, hazard in state.hazards do
		if not hazard.gone and (hazard.from > state.t or (alsoArm and hazard.kind == "arm")) then
			hazard.gone = true
			hazard.cancelled = true
			emit(state, { kind = "cancel", hazard = hazard, attack = hazard.kind })
		end
	end
end

local function breakWeapon(state: State, kind: "arm" | "chimney")
	if kind == "arm" then
		state.arms -= 1
		state.armHp = B.armHp
	else
		state.chimneys -= 1
		state.chimneyHp = B.chimneyHp
	end
	state.stagger = B.stagger
	state.stats.weapons += 1
	broke(state)
	emit(state, {
		kind = "weapon",
		attack = if kind == "arm" then "arm" else "steam",
		count = if kind == "arm" then state.arms else 0,
	})
	clearAttacks(state, true)
end

local function piecesLeft(hp: number, full: number): number
	return math.ceil(math.max(0, hp) / full * B.pieces - 1e-9)
end

local function damageWeapon(state: State, kind: "arm" | "chimney", amount: number)
	local full = if kind == "arm" then B.armHp else B.chimneyHp
	local before = if kind == "arm" then state.armHp else state.chimneyHp
	local after = before - amount
	if kind == "arm" then
		state.armHp = after
	else
		state.chimneyHp = after
	end
	state.hp -= amount * B.bleed
	if after <= 0 then
		breakWeapon(state, kind)
	elseif piecesLeft(after, full) < piecesLeft(before, full) then
		broke(state)
		emit(state, { kind = "chip", attack = if kind == "arm" then "arm" else "steam", count = piecesLeft(after, full) })
	end
end

local function shoot(state: State, fire: number, wish: Target?)
	local amount = TICK * fire
	if state.storm > 0 then
		amount *= S.mul
		state.storm -= TICK
		if state.storm <= 0 then
			state.storm = 0
			state.charge = 0
			state.hp -= S.finale * (if fire > 0 then fire else 1)
			state.stats.storms += 1
			broke(state)
			emit(state, { kind = "finale" })
		end
	else
		state.charge += amount / S.charge
		if state.charge >= 1 then
			state.charge = 1
			state.storm = S.seconds
			emit(state, { kind = "storm" })
		end
	end
	if amount > 0 then
		local target = DuelRules.resolve(state, wish)
		if target.kind == "boulder" then
			for _, hazard in state.hazards do
				if hazard.id == target.id then
					hazard.hp -= amount
					if hazard.hp <= 0 then
						hazard.gone = true
						state.stats.boulders += 1
						if state.storm <= 0 then
							state.charge += S.perBoulder
						end
						broke(state)
						emit(state, { kind = "shatter", hazard = hazard, attack = "boulder" })
					end
				end
			end
		elseif target.kind == "arm" or target.kind == "chimney" then
			damageWeapon(state, target.kind, amount)
		else
			state.hp -= amount * (if state.stagger > 0 then B.staggerMul else 1)
		end
	end
	while state.plates > 0 and state.hp <= (state.plates - 1) * PLATE_HP do
		state.plates -= 1
		state.stats.plates += 1
		broke(state)
		emit(state, { kind = "plate", count = state.plates })
	end
end

local function nextPhase(state: State)
	local ratio = state.hp / B.hp
	if (state.phase == 1 and ratio < B.phase2) or (state.phase == 2 and ratio < B.phase3) then
		state.phase += 1
		state.nextAt = math.max(state.nextAt, state.t + B.phaseRest)
		clearAttacks(state, false)
		state.arms, state.armHp = B.arms, B.armHp
		state.chimneys, state.chimneyHp = B.chimneys, B.chimneyHp
		broke(state)
		emit(state, { kind = "phase", count = state.phase })
	end
end

----------------------------------------------------------------------------------------------------

local function tick(state: State, x: number, z: number, fire: number, wish: Target?)
	local t = state.t
	if state.stagger > 0 then
		state.stagger -= TICK
		if state.stagger <= 0 then
			state.stagger = 0
			state.nextAt = math.max(state.nextAt, t + B.afterStagger)
			emit(state, { kind = "rise" })
		end
	elseif t >= state.nextAt then
		schedule(state)
	end

	-- 내 자리
	local push = state.push
	if push and t >= push.at + push.seconds then
		state.push = nil
		local x1, z1 = dashAt(push, t)
		state.landing = { x = x1, z = z1 }
	end
	local dash = state.roll
	if dash and t >= dash.at + dash.seconds then
		state.roll = nil
		local x1, z1 = dashAt(dash, t)
		state.landing = { x = x1, z = z1 }
	end
	local moving = state.roll or state.push
	if moving then
		state.x, state.z = dashAt(moving, t)
	elseif state.landing then
		state.x, state.z = state.landing.x, state.landing.z
	else
		state.x, state.z = DuelConfig.clamp(x, z)
	end
	local want = state.wantRoll
	if want then
		if t > want.till then
			state.wantRoll = nil
		elseif not state.push and t >= state.rollReady then
			beginRoll(state, want.dx, want.dz)
		end
	end

	announce(state)
	checkHit(state)
	if state.over then
		return
	end
	shoot(state, fire, wish)

	for index = #state.hazards, 1, -1 do
		local hazard = state.hazards[index]
		if not hazard.landed and not hazard.gone and t >= hazard.from then
			hazard.landed = true
			emit(state, { kind = "land", hazard = hazard, attack = hazard.kind })
		end
		if t > hazard.till + 0.05 then
			table.remove(state.hazards, index)
		end
	end
	nextPhase(state)
	if state.hp <= 0 then
		state.hp = 0
		state.over = "win"
		for _, hazard in state.hazards do
			hazard.gone = true
			hazard.cancelled = true
		end
		emit(state, { kind = "win" })
	end
	state.t = t + TICK
end

-- 한 프레임. (x, z)는 이 프레임이 끝날 때의 내 자리, fire 는 쏘는 정도(0 이면 안 쏜다).
-- 프레임이 길면 그 사이의 자리를 고르게 나눠서 걸음마다 본다.
function DuelRules.step(state: State, dt: number, x: number, z: number, fire: number, wish: Target?)
	if state.over then
		return
	end
	local span = math.min(dt, 0.25)
	local x0, z0 = state.x, state.z
	state.landing = nil
	local before = state.left
	state.left += span
	local done = 0
	while state.left >= TICK - 1e-9 and not state.over do
		state.left -= TICK
		done += 1
		local part = if span > 0 then math.clamp((done * TICK - before) / span, 0, 1) else 1
		tick(state, x0 + (x - x0) * part, z0 + (z - z0) * part, fire, wish)
	end
end

-- 쌓인 일을 꺼내고 비운다.
function DuelRules.drain(state: State): { Event }
	local events = state.events
	state.events = {}
	return events
end

-- 화면에 쓰는 시계(걸음 사이까지 부드럽게).
function DuelRules.now(state: State): number
	return state.t + state.left
end

-- 남은 체력(퍼센트). 이기지 않았으면 적어도 1.
function DuelRules.percent(state: State): number
	if state.hp <= 0 then
		return 0
	end
	return math.max(1, math.ceil(state.hp / B.hp * 100 - 1e-9))
end

return DuelRules
