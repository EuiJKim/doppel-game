-- 풀이 따라가기(계산만): 한 사람(또는 장치를 잡아 주는 친구가 있는 여러 사람)이 쪽 자료의 solution 을
-- 순서대로 따라갈 수 있는지를, 서버와 같은 규칙(Rules)과 실제 걸리는 시간으로 따져 본다.
--   걷기: 발판 그래프의 "조심스러운" 뜀 한도로 한 칸씩. 걸은 거리 / 걷는 속도만큼 시간이 흐른다.
--   장치: 서버와 같은 함수(Rules.grab, letGo, mechValue)로 값이 오르내린다. 손을 떼면 되돌아가는 것도 그대로다.

local Solver = {}
Solver.__index = Solver

local JUMP_COST = 0.35 -- 발판을 옮겨 탈 때 더 드는 시간(초)
local STEP = 0.05

-- m: { Rules, Pages, Config } (빌드된 장소 파일에서 읽은 모듈)
function Solver.new(m, pageIndex, options)
	options = options or {}
	local page = m.Pages.get(pageIndex)
	local self = setmetatable({}, Solver)
	self.m = m
	self.page = page
	self.profile = options.profile or m.Config.Jump.careful
	self.friend = options.friend == true -- 장치를 대신 잡아 주는 친구가 있는가
	self.t = 100
	self.book = {
		mechs = {},
		night = page.night,
		nightAt = -100,
		dragon = { phase = "none", tabs = 0 },
	}
	for _, def in page.mechs do
		self.book.mechs[def.id] = m.Rules.newMechState(def, self.t)
	end
	self.x, self.z = page.start[1], page.start[2]
	self.zone = m.Rules.startPlatform(page, self:snap())
	self.found = {}
	self.log = {}
	self.friendHolds = {} -- 친구가 잡고 있는 장치
	return self
end

function Solver:snap()
	return self.m.Rules.snap(self.page, self.book, self.t)
end

function Solver:value(id)
	return self:snap().v[id] or 0
end

local function note(self, text)
	table.insert(self.log, string.format("%6.1f초  %s", self.t - 100, text))
end

-- 시간이 흐른다. 움직이는 발판 위에 있으면 함께 움직인다.
function Solver:advance(seconds)
	local Rules = self.m.Rules
	local left = seconds
	while left > 1e-6 do
		local dt = math.min(STEP, left)
		left -= dt
		local platform = self.zone and Rules.findPlatform(self.page, self.zone)
		local bx, bz = 0, 0
		if platform and platform.drive then
			bx, _, bz = Rules.slide(platform.drive, self:snap())
		end
		self.t += dt
		local snap = self:snap()
		if platform and platform.drive then
			local ax, _, az = Rules.slide(platform.drive, snap)
			self.x += ax - bx
			self.z += az - bz
		end
		-- 잡고 있는 장치의 한도가 풀렸는지 다시 본다(서버와 같다).
		for _, def in self.page.mechs do
			Rules.recap(def, self.book.mechs[def.id], snap, self.t)
		end
		-- 서 있던 발판이 사라졌으면 떨어진 것이다.
		if platform and not Rules.platformBox(platform, snap) then
			return false, "발판 " .. self.zone .. " 이 발밑에서 사라졌다"
		end
	end
	return true
end

local function clampInto(box, x, z, inset)
	local ix = math.min(inset, (box.x1 - box.x0) / 2)
	local iz = math.min(inset, (box.z1 - box.z0) / 2)
	return math.clamp(x, box.x0 + ix, box.x1 - ix), math.clamp(z, box.z0 + iz, box.z1 - iz)
end

-- 발판 targetId 의 (tx, tz) 가까이로 걸어간다.
function Solver:walk(targetId, tx, tz)
	local Rules, Config = self.m.Rules, self.m.Config
	for _ = 1, 40 do
		if self.zone == targetId then
			break
		end
		local snap = self:snap()
		local path = Rules.path(self.page, snap, self.zone, targetId, self.profile)
		if not path then
			return false, string.format("%s 에서 %s 로 가는 길이 없다", tostring(self.zone), targetId)
		end
		local nextId = path[1]
		local platform = Rules.findPlatform(self.page, nextId)
		local box = Rules.platformBox(platform, snap)
		-- 먼저 지금 발판의 끝(다음 발판에 가장 가까운 곳)까지 걷는다.
		local here = Rules.platformBox(Rules.findPlatform(self.page, self.zone), snap)
		local ex, ez = clampInto(here, math.clamp(self.x, box.x0, box.x1), math.clamp(self.z, box.z0, box.z1), 0)
		local toEdge = math.sqrt((ex - self.x) ^ 2 + (ez - self.z) ^ 2)
		self.x, self.z = ex, ez
		local ok, why = self:advance(toEdge / Config.Body.walkSpeed)
		if not ok then
			return false, why
		end
		-- 가장자리에 닿은 지금도 건널 수 있는가.
		snap = self:snap()
		here = Rules.platformBox(Rules.findPlatform(self.page, self.zone), snap)
		box = Rules.platformBox(platform, snap)
		if not here or not box or not Rules.canStep(self.page, snap, here, box, self.profile) then
			return false, string.format("%s 에서 %s 로 건너려는 순간 길이 끊겼다", self.zone, nextId)
		end
		local lx, lz = clampInto(box, self.x, self.z, 1.5)
		local hop = math.sqrt((lx - self.x) ^ 2 + (lz - self.z) ^ 2)
		self.x, self.z = lx, lz
		self.zone = nextId
		note(self, "→ " .. nextId)
		ok, why = self:advance(hop / Config.Body.walkSpeed + JUMP_COST)
		if not ok then
			return false, why
		end
	end
	if self.zone ~= targetId then
		return false, "길이 너무 길다"
	end
	if tx then
		local snap = self:snap()
		local box = Rules.platformBox(Rules.findPlatform(self.page, self.zone), snap)
		local lx, lz = clampInto(box, tx, tz, 1)
		local distance = math.sqrt((lx - self.x) ^ 2 + (lz - self.z) ^ 2)
		self.x, self.z = lx, lz
		return self:advance(distance / Config.Body.walkSpeed)
	end
	return true
end

-- 장치가 놓인 발판.
function Solver:mechZone(def)
	local Rules = self.m.Rules
	if def.on then
		return def.on
	end
	return Rules.locate(self.page, self:snap(), def.at[1], def.at[2], def.at[3])
end

function Solver:gotoMech(def)
	local Rules, Config = self.m.Rules, self.m.Config
	local zone = self:mechZone(def)
	if not zone then
		return false, "장치 " .. def.id .. " 가 어느 발판에도 놓여 있지 않다"
	end
	local mx, _, mz = Rules.mechPos(self.page, def, self:snap())
	local ok, why = self:walk(zone, mx, mz)
	if not ok then
		return false, why
	end
	local snap = self:snap()
	if not Rules.holds(def.when, snap) then
		return false, "장치 " .. def.id .. " 를 아직 쓸 수 없다(조건)"
	end
	mx, _, mz = Rules.mechPos(self.page, def, snap)
	local distance = math.sqrt((self.x - mx) ^ 2 + (self.z - mz) ^ 2)
	if distance > Config.Interact.reach then
		return false, string.format("장치 %s 에 손이 닿지 않는다(%.1f)", def.id, distance)
	end
	return true
end

function Solver:step(step)
	local Rules, Config = self.m.Rules, self.m.Config
	local page = self.page
	if step.go then
		return self:walk(step.go)
	elseif step.wait then
		return self:advance(step.wait)
	elseif step.sticker then
		local sticker = page.stickers[step.sticker]
		local zone = sticker.from or Rules.locate(page, self:snap(), sticker.at[1], 0, sticker.at[3])
		if not zone then
			return false, "스티커 " .. step.sticker .. " 가 어느 발판에도 놓여 있지 않다"
		end
		local ok, why = self:walk(zone, sticker.at[1], sticker.at[3])
		if not ok then
			return false, why
		end
		if not Rules.holds(sticker.when, self:snap()) then
			return false, "스티커 " .. step.sticker .. " 가 아직 나타나지 않았다"
		end
		local distance = math.sqrt((self.x - sticker.at[1]) ^ 2 + (self.z - sticker.at[3]) ^ 2)
		if distance > Config.Interact.pickup then
			return false, string.format("스티커 %d 에 닿지 않는다(%.1f)", step.sticker, distance)
		end
		self.found[step.sticker] = true
		note(self, "스티커 " .. step.sticker)
		return true
	end
	local id = step.hold or step.press
	local def = Rules.findMech(page, id)
	if not def then
		return false, "없는 장치: " .. tostring(id)
	end
	local state = self.book.mechs[id]
	if def.kind == "pickup" then
		local ok, why = self:walk(self:mechZone(def), def.at[1], def.at[3])
		if not ok then
			return false, why
		end
		if not Rules.holds(def.when, self:snap()) then
			return false, id .. " 가 아직 나타나지 않았다"
		end
		state.on = true
		state.t = self.t
		note(self, "주움 " .. id)
		return self:advance(Config.Interact.latchTime)
	end
	local ok, why = self:gotoMech(def)
	if not ok then
		return false, why
	end
	if step.press then
		if def.kind == "wheel" then
			self.book.night = not self.book.night
			self.book.nightAt = self.t
			note(self, "돌림판 " .. id .. (if self.book.night then " → 밤" else " → 낮"))
			return self:advance(Config.Interact.nightTime + 0.1)
		end
		state.on = true
		state.t = self.t
		note(self, "누름 " .. id)
		return self:advance(Config.Interact.latchTime + 0.1)
	end
	-- 당기기
	local goal = step.untilValue or 1
	Rules.grab(def, state, self:snap(), self.t)
	local limit = (def.rise or 1) * 1.5 + 2
	local waited = 0
	while self:value(id) < goal - 1e-3 do
		ok, why = self:advance(STEP)
		if not ok then
			return false, why
		end
		waited += STEP
		if waited > limit then
			return false, string.format("%s 가 %.2f 에서 더 당겨지지 않는다", id, self:value(id))
		end
	end
	note(self, string.format("당김 %s = %.2f", id, self:value(id)))
	if self.friend and not step.untilValue then
		self.friendHolds[id] = true -- 친구가 이어서 잡고 있다
	else
		Rules.letGo(def, state, self.t)
	end
	return true
end

-- 풀이 전체를 따라간다. 돌려주는 것: 성공 여부, 실패 까닭.
function Solver:run(steps)
	for index, step in steps or self.page.solution do
		local ok, why = self:step(step)
		if not ok then
			return false, string.format("%d번째 걸음: %s", index, tostring(why))
		end
	end
	return true
end

-- 지금 넘김 탭까지 갈 수 있는가.
function Solver:canReachTab(profile)
	local Rules = self.m.Rules
	local snap = self:snap()
	local tab = Rules.tabPlatform(self.page, snap)
	if not tab then
		return false
	end
	return Rules.reach(self.page, snap, self.zone, profile or self.profile)[tab] ~= nil
end

function Solver:gotoTab()
	local Rules = self.m.Rules
	local tab = self.page.tab
	local zone = Rules.tabPlatform(self.page, self:snap())
	if not tab or not zone then
		return false, "넘김 탭이 없다"
	end
	local ok, why = self:walk(zone, (tab[1] + tab[3]) / 2, (tab[2] + tab[4]) / 2)
	if not ok then
		return false, why
	end
	return Rules.inRect(tab, self.x, self.z, 0), "넘김 탭 위에 서지 못했다"
end

return Solver
