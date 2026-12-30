--!strict
-- 규칙(순수 계산). 서버의 판정, 화면의 표시, 시험의 풀이 증명이 모두 이 모듈을 쓴다.
--   장치 값: 서버가 적어 둔 상태와 시각으로 지금 값을 계산한다(서버와 화면이 같은 식을 쓴다).
--   걸을 수 있는 곳: 발판(사각형과 높이)들을 점으로, "걸어서 또는 뛰어서 건널 수 있음"을 선으로 하는 그래프.

local Config = require(script.Parent:WaitForChild("Config"))
local Types = require(script.Parent:WaitForChild("Types"))

type Cond = Types.Cond
type Drive = Types.Drive
type MechDef = Types.MechDef
type MechState = Types.MechState
type Page = Types.Page
type Platform = Types.Platform
type Snap = Types.Snap
type BookState = Types.BookState

export type Box = { x0: number, z0: number, x1: number, z1: number, y: number }
export type JumpProfile = { reach: number, up: number, overlap: number, diagonal: boolean }

local Rules = {}

local EPS = 1e-6

----------------------------------------------------------------------------------------------------
-- 장치

function Rules.isHoldKind(kind: string): boolean
	return kind == "pull" or kind == "string"
end

function Rules.newMechState(_def: MechDef, now: number): MechState
	return { v = 0, t = now, held = false, cap = 1, on = false }
end

-- 장치의 지금 값(0~1).
function Rules.mechValue(def: MechDef, state: MechState?, now: number): number
	if not state then
		return 0
	end
	if not Rules.isHoldKind(def.kind) then
		if not state.on then
			return 0
		end
		return math.clamp((now - state.t) / Config.Interact.latchTime, 0, 1)
	end
	local elapsed = math.max(0, now - state.t)
	if state.held then
		return math.clamp(state.v + elapsed / (def.rise or 1), 0, math.max(state.cap, state.v))
	end
	-- 끝까지 당겼으면 잠시 걸려 있고(latch), 아니면 grace 뒤부터 돌아간다.
	local wait = def.grace or 0
	if state.v >= 1 - 1e-3 and def.latch then
		wait = def.latch
	end
	return math.clamp(state.v - math.max(0, elapsed - wait) / (def.fall or 1), 0, 1)
end

-- 잡은 장치가 지금 갈 수 있는 한도. 막는 조건(gate)이 풀리지 않았으면 cap 에서 멈춘다.
function Rules.capFor(def: MechDef, value: number, snap: Snap): number
	if def.cap and def.gate and not Rules.holds(def.gate, snap) and value <= def.cap + 1e-3 then
		return def.cap
	end
	return 1
end

-- 장치를 잡는다(이미 잡혀 있으면 그대로). 바뀌었으면 true.
function Rules.grab(def: MechDef, state: MechState, snap: Snap, now: number): boolean
	if state.held then
		return false
	end
	local value = Rules.mechValue(def, state, now)
	state.v = value
	state.t = now
	state.held = true
	state.cap = Rules.capFor(def, value, snap)
	return true
end

-- 장치를 놓는다. 바뀌었으면 true.
function Rules.letGo(def: MechDef, state: MechState, now: number): boolean
	if not state.held then
		return false
	end
	state.v = Rules.mechValue(def, state, now)
	state.t = now
	state.held = false
	return true
end

-- 잡고 있는 동안 한도가 바뀌었으면(막는 조건이 풀림) 다시 잡는다. 바뀌었으면 true.
function Rules.recap(def: MechDef, state: MechState, snap: Snap, now: number): boolean
	if not state.held then
		return false
	end
	local value = Rules.mechValue(def, state, now)
	local cap = Rules.capFor(def, value, snap)
	if cap == state.cap then
		return false
	end
	state.v = value
	state.t = now
	state.cap = cap
	return true
end

-- 낮(0)에서 밤(1)으로 가는 정도. 바뀐 뒤 nightTime 초 동안 서서히 변한다.
function Rules.nightMix(night: boolean, nightAt: number, now: number): number
	local k = math.clamp((now - nightAt) / Config.Interact.nightTime, 0, 1)
	return if night then k else 1 - k
end

-- 책 상태에서 한 시각의 값들을 계산해 둔다.
function Rules.snap(page: Page, book: BookState, now: number): Snap
	local values: { [string]: number } = {}
	for _, def in page.mechs do
		values[def.id] = Rules.mechValue(def, book.mechs[def.id], now)
	end
	values["@night"] = Rules.nightMix(book.night, book.nightAt, now)
	local dragon = book.dragon
	return {
		now = now,
		night = book.night,
		v = values,
		rest = if dragon.phase == "rest" then dragon.tabs + 1 else 0,
		tabs = dragon.tabs,
	}
end

-- 시험과 도구용: 값을 직접 정한 상태.
function Rules.staticSnap(page: Page, values: { [string]: number }, night: boolean, rest: number?, tabs: number?): Snap
	local v: { [string]: number } = {}
	for _, def in page.mechs do
		v[def.id] = values[def.id] or 0
	end
	v["@night"] = if night then 1 else 0
	return { now = 0, night = night, v = v, rest = rest or 0, tabs = tabs or 0 }
end

function Rules.holds(cond: Cond?, snap: Snap): boolean
	if not cond then
		return true
	end
	if cond.night ~= nil and cond.night ~= snap.night then
		return false
	end
	if cond.min then
		for id, value in cond.min do
			if (snap.v[id] or 0) < value - EPS then
				return false
			end
		end
	end
	if cond.max then
		for id, value in cond.max do
			if (snap.v[id] or 0) > value + EPS then
				return false
			end
		end
	end
	if cond.rest ~= nil and cond.rest ~= snap.rest then
		return false
	end
	if cond.tabs ~= nil and snap.tabs < cond.tabs then
		return false
	end
	return true
end

function Rules.driveValue(drive: Drive, snap: Snap): number
	return math.clamp(snap.v[drive.mech] or 0, 0, 1)
end

-- slide 의 이동량.
function Rules.slide(drive: Drive?, snap: Snap): (number, number, number)
	if not drive or drive.kind ~= "slide" then
		return 0, 0, 0
	end
	local k = Rules.driveValue(drive, snap)
	local from = drive.from or { 0, 0, 0 }
	local to = drive.to or { 0, 0, 0 }
	return from[1] + (to[1] - from[1]) * k, from[2] + (to[2] - from[2]) * k, from[3] + (to[3] - from[3]) * k
end

----------------------------------------------------------------------------------------------------
-- 발판

function Rules.findPlatform(page: Page, id: string): Platform?
	for _, platform in page.platforms do
		if platform.id == id then
			return platform
		end
	end
	return nil
end

function Rules.findMech(page: Page, id: string): MechDef?
	for _, def in page.mechs do
		if def.id == id then
			return def
		end
	end
	return nil
end

-- 발판의 지금 자리. 조건이 거짓이면 nil(없는 발판).
function Rules.platformBox(platform: Platform, snap: Snap): Box?
	if not Rules.holds(platform.when, snap) then
		return nil
	end
	local dx, dy, dz = Rules.slide(platform.drive, snap)
	local r = platform.rect
	return { x0 = r[1] + dx, z0 = r[2] + dz, x1 = r[3] + dx, z1 = r[4] + dz, y = platform.y + dy }
end

-- 장치의 지금 자리(발판에 달려 있으면 발판과 함께 움직인다).
function Rules.mechPos(page: Page, def: MechDef, snap: Snap): (number, number, number)
	local x, y, z = def.at[1], def.at[2], def.at[3]
	if def.on then
		local platform = Rules.findPlatform(page, def.on)
		if platform then
			local dx, dy, dz = Rules.slide(platform.drive, snap)
			return x + dx, y + dy, z + dz
		end
	end
	return x, y, z
end

function Rules.inRect(rect: { number }, x: number, z: number, margin: number): boolean
	return x >= rect[1] - margin and x <= rect[3] + margin and z >= rect[2] - margin and z <= rect[4] + margin
end

function Rules.hazardAt(page: Page, x: number, z: number): string?
	for _, hazard in page.hazards do
		if Rules.inRect(hazard.rect, x, z, -0.5) then
			return hazard.kind
		end
	end
	return nil
end

-- 이 자리에 서 있다면 어느 발판인가. 발바닥 높이가 윗면과 비슷해야 한다.
function Rules.locate(page: Page, snap: Snap, x: number, feetY: number, z: number): string?
	local best: string? = nil
	local bestY = -math.huge
	for _, platform in page.platforms do
		local box = Rules.platformBox(platform, snap)
		if box and x >= box.x0 - 1 and x <= box.x1 + 1 and z >= box.z0 - 1 and z <= box.z1 + 1 then
			if math.abs(feetY - box.y) <= 2.2 and box.y > bestY then
				best = platform.id
				bestY = box.y
			end
		end
	end
	return best
end

-- 점에서 상자까지의 수평 거리.
function Rules.distanceToBox(box: Box, x: number, z: number): number
	local dx = math.max(box.x0 - x, 0, x - box.x1)
	local dz = math.max(box.z0 - z, 0, z - box.z1)
	return math.sqrt(dx * dx + dz * dz)
end

----------------------------------------------------------------------------------------------------
-- 뛰어넘기

-- 높이 차 dh(올라가면 양수)인 곳으로 뛸 때 닿는 수평 거리.
function Rules.jumpGap(profile: JumpProfile, dh: number): number
	local body = Config.Body
	local v0sq = 2 * body.gravity * body.jumpHeight
	local disc = v0sq - 2 * body.gravity * dh
	if disc < 0 then
		return 0
	end
	local airTime = (math.sqrt(v0sq) + math.sqrt(disc)) / body.gravity
	return body.walkSpeed * airTime * profile.reach
end

local function freeLength(lo: number, hi: number, blocks: { { number } }): number
	if hi - lo <= 0 then
		return hi - lo
	end
	table.sort(blocks, function(a, b)
		return a[1] < b[1]
	end)
	local best = 0
	local cursor = lo
	for _, block in blocks do
		if block[1] > cursor then
			best = math.max(best, math.min(block[1], hi) - cursor)
		end
		cursor = math.max(cursor, block[2])
		if cursor >= hi then
			break
		end
	end
	if cursor < hi then
		best = math.max(best, hi - cursor)
	end
	return best
end

local function segmentHitsRect(ax: number, az: number, bx: number, bz: number, r: { number }): boolean
	-- 선분과 축에 나란한 사각형이 만나는가(슬래브 방법).
	local t0, t1 = 0, 1
	local dx, dz = bx - ax, bz - az
	local function clip(p: number, q: number): boolean
		if math.abs(p) < EPS then
			return q >= 0
		end
		local t = q / p
		if p < 0 then
			if t > t1 then
				return false
			end
			t0 = math.max(t0, t)
		else
			if t < t0 then
				return false
			end
			t1 = math.min(t1, t)
		end
		return true
	end
	return clip(-dx, ax - r[1]) and clip(dx, r[3] - ax) and clip(-dz, az - r[2]) and clip(dz, r[4] - az) and t0 <= t1
end

-- a 에서 b 로 한 번에(걷거나 뛰어서) 건널 수 있는가.
function Rules.canStep(page: Page, snap: Snap, a: Box, b: Box, profile: JumpProfile): boolean
	local dh = b.y - a.y
	if dh > profile.up then
		return false
	end
	local limit = Rules.jumpGap(profile, dh)
	local ox = math.min(a.x1, b.x1) - math.max(a.x0, b.x0) -- 겹친 폭(음수면 틈)
	local oz = math.min(a.z1, b.z1) - math.max(a.z0, b.z0)

	if ox < 0 and oz < 0 then
		-- 모서리끼리 비스듬히 마주 본다.
		if not profile.diagonal or math.sqrt(ox * ox + oz * oz) > limit then
			return false
		end
		local ax = if a.x1 < b.x0 then a.x1 else a.x0
		local bx = if a.x1 < b.x0 then b.x0 else b.x1
		local az = if a.z1 < b.z0 then a.z1 else a.z0
		local bz = if a.z1 < b.z0 then b.z0 else b.z1
		for _, barrier in page.barriers do
			if Rules.holds(barrier.when, snap) and segmentHitsRect(ax, az, bx, bz, barrier.rect) then
				return false
			end
		end
		return true
	end

	-- 한 축으로 건넌다. 건너는 축은 겹친 폭이 좁은 쪽(틈이 있으면 그 축).
	local alongX = ox < oz
	local gap = math.max(0, if alongX then -ox else -oz)
	if gap > limit then
		return false
	end
	local c0: number, c1: number -- 건너는 축에서 지나가는 구간
	local lo: number, hi: number -- 다른 축에서 지나갈 수 있는 폭
	if alongX then
		c0, c1 = math.min(a.x1, b.x1), math.max(a.x0, b.x0)
		lo, hi = math.max(a.z0, b.z0), math.min(a.z1, b.z1)
	else
		c0, c1 = math.min(a.z1, b.z1), math.max(a.z0, b.z0)
		lo, hi = math.max(a.x0, b.x0), math.min(a.x1, b.x1)
	end
	if c0 > c1 then
		c0, c1 = c1, c0
	end
	local blocks: { { number } } = {}
	for _, barrier in page.barriers do
		if Rules.holds(barrier.when, snap) then
			local r = barrier.rect
			local r0, r1 = if alongX then r[1] else r[2], if alongX then r[3] else r[4]
			if r0 <= c1 + 0.01 and r1 >= c0 - 0.01 then
				table.insert(blocks, if alongX then { r[2], r[4] } else { r[1], r[3] })
			end
		end
	end
	return freeLength(lo, hi, blocks) >= profile.overlap - EPS
end

-- 상자 from 에서 갈 수 있는 발판들. 돌려주는 표: [발판 id] = 바로 앞 발판 id("" 는 출발점에서 바로).
function Rules.reachFromBox(page: Page, snap: Snap, from: Box, profile: JumpProfile): { [string]: string }
	local boxes: { [string]: Box } = {}
	for _, platform in page.platforms do
		local box = Rules.platformBox(platform, snap)
		if box then
			boxes[platform.id] = box
		end
	end
	local came: { [string]: string } = {}
	local queue: { string } = {}
	for _, platform in page.platforms do
		local box = boxes[platform.id]
		if box and Rules.canStep(page, snap, from, box, profile) then
			came[platform.id] = ""
			table.insert(queue, platform.id)
		end
	end
	local head = 1
	while head <= #queue do
		local id = queue[head]
		head += 1
		local here = boxes[id]
		for _, platform in page.platforms do
			local box = boxes[platform.id]
			if box and came[platform.id] == nil and Rules.canStep(page, snap, here, box, profile) then
				came[platform.id] = id
				table.insert(queue, platform.id)
			end
		end
	end
	return came
end

-- 발판 fromId 에서 갈 수 있는 발판들(자기 자신 포함).
function Rules.reach(page: Page, snap: Snap, fromId: string, profile: JumpProfile): { [string]: string }
	local platform = Rules.findPlatform(page, fromId)
	local box = platform and Rules.platformBox(platform, snap)
	if not box then
		return {}
	end
	local came = Rules.reachFromBox(page, snap, box, profile)
	came[fromId] = ""
	return came
end

-- fromId 에서 toId 까지 지나가는 발판 목록(fromId 는 빼고 toId 는 넣는다). 길이 없으면 nil.
function Rules.path(page: Page, snap: Snap, fromId: string, toId: string, profile: JumpProfile): { string }?
	if fromId == toId then
		return {}
	end
	local came = Rules.reach(page, snap, fromId, profile)
	if came[toId] == nil then
		return nil
	end
	local list: { string } = {}
	local cursor = toId
	while cursor ~= "" and cursor ~= fromId do
		table.insert(list, 1, cursor)
		cursor = came[cursor]
	end
	return list
end

-- 시작점이 놓인 발판.
function Rules.startPlatform(page: Page, snap: Snap): string?
	return Rules.locate(page, snap, page.start[1], 0, page.start[2])
end

-- 넘김 탭이 놓인 발판.
function Rules.tabPlatform(page: Page, snap: Snap): string?
	local tab = page.tab
	if not tab then
		return nil
	end
	return Rules.locate(page, snap, (tab[1] + tab[3]) / 2, 0, (tab[2] + tab[4]) / 2)
end

----------------------------------------------------------------------------------------------------
-- 그 밖의 규칙

-- 넘김 탭에 필요한 사람 수: 접속한 사람의 절반 이상.
function Rules.votesNeeded(players: number): number
	return math.max(1, math.ceil(players / 2))
end

-- 용이 쉬는 시간: 사람이 많을수록 조금 짧다.
function Rules.dragonRest(players: number): number
	local d = Config.Dragon
	return math.max(d.restMin, d.rest - d.restPerPlayer * math.max(0, players - 1))
end

function Rules.stickerIndex(page: number, slot: number): number
	return (page - 1) * Config.STICKERS_PER_PAGE + slot
end

return Rules
