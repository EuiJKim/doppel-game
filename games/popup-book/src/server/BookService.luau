--!strict
-- 책 상태의 단일 진실: 몇 쪽인지, 장치마다의 상태, 낮밤, 용, 넘김 탭 투표, 책장 넘기기, 스티커.
-- 화면이 보내는 것은 "이 장치를 잡았다/놓았다/눌렀다"뿐이다. 거리·조건·빈도는 여기서 다시 확인한다.
-- 사람의 자리는 캐릭터의 위치로 읽는다. "길을 열지 않고 온 사람"은 발판 그래프(Rules)로 가려낸다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Body = require(Shared:WaitForChild("Body"))
local Config = require(Shared:WaitForChild("Config"))
local Dragon = require(Shared:WaitForChild("Dragon"))
local Net = require(Shared:WaitForChild("Net"))
local Pages = require(Shared:WaitForChild("Pages"))
local Profile = require(Shared:WaitForChild("Profile"))
local Rules = require(Shared:WaitForChild("Rules"))
local Types = require(Shared:WaitForChild("Types"))

local PlayerService = require(script.Parent:WaitForChild("PlayerService"))

type Page = Types.Page
type MechDef = Types.MechDef
type Snap = Types.Snap

-- 한 사람의 놀이 상태(저장하지 않는다).
export type Seat = {
	player: Player,
	zone: string?, -- 마지막으로 제대로 서 있던 발판
	zoneBox: Rules.Box?,
	legit: boolean, -- 길을 따라 온 자리에 있는가
	strayAt: number, -- 길이 아닌 곳에 있기 시작한 때(0 이면 아님)
	lowTicks: number, -- 발이 쪽 아래로 내려가 있던 판정 횟수(이어서)
	holding: string?, -- 잡고 있는 장치
	tokens: number,
	tokenAt: number,
	crumpleAt: number,
	wheelAt: number,
}

local BookService = {}

local GENEROUS = Config.Jump.generous
local STICKERS = Profile.STICKERS

local seats: { [Player]: Seat } = {}
local holders: { [string]: { [Player]: boolean } } = {}
local book: Types.BookState
local changed = false
local resultUntil = 0
local fresh = true -- 아무도 손대지 않은 새 판인가

local function now(): number
	return Workspace:GetServerTimeNow()
end

function BookService.state(): Types.BookState
	return book
end

function BookService.seat(player: Player): Seat?
	return seats[player]
end

local function currentPage(): Page?
	return Pages.get(book.page)
end

local function resetPage(index: number, at: number)
	local page = Pages.get(index)
	book.mechs = {}
	table.clear(holders)
	if page then
		for _, def in page.mechs do
			book.mechs[def.id] = Rules.newMechState(def, at)
		end
		book.night = page.night
	else
		book.night = false
	end
	book.nightAt = at - 100
	book.voteCount = 0
	book.voteEnds = 0
	book.dragon = Dragon.new(at, index == Config.PAGES)
	for _, seat in seats do
		seat.zone = nil
		seat.zoneBox = nil
		seat.legit = true
		seat.strayAt = 0
		seat.holding = nil
	end
end

local function newBook(at: number)
	book = {
		run = 1,
		page = 1,
		prev = 0,
		phase = "play",
		flipAt = at - 100,
		riseAt = at,
		playAt = at,
		night = false,
		nightAt = at - 100,
		mechs = {},
		found = table.create(STICKERS, false),
		voteCount = 0,
		voteNeed = 1,
		voteEnds = 0,
		dragon = Dragon.new(at, false),
		startedAt = at,
		seconds = 0,
		players = 0,
	}
	resetPage(1, at)
	fresh = true
end

local function send(player: Player)
	Net.Book:FireClient(player, book)
end

local function broadcast()
	changed = false
	for player, entry in PlayerService.all() do
		if entry.ready then
			send(player)
		end
	end
end

local function event(name: string, a: any, b: any)
	for player, entry in PlayerService.all() do
		if entry.ready then
			Net.Event:FireClient(player, name, a, b)
		end
	end
end

local function orderOf(player: Player): number
	-- 지금 있는 사람들 가운데 들어온 순서로 몇 번째인가.
	local mine = PlayerService.get(player)
	local order = 1
	if mine then
		for _, entry in PlayerService.all() do
			if entry.order < mine.order then
				order += 1
			end
		end
	end
	return order
end

-- 책장이 넘어가는 동안과 책이 덮인 동안에는 모두 종이비행기에 타고 있다.
local function isFlying(): boolean
	return book.phase == "flip" or book.page == 0
end

-- 몸을 고정하거나 푼다. 고정된 몸은 서버의 것이 되어, 각 화면이 같은 식으로 옮겨 그릴 수 있다.
local function setHeld(player: Player, held: boolean)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") and root.Anchored ~= held then
		root.Anchored = held
	end
end

local function placeAtStart(player: Player)
	local page = currentPage()
	local character = player.Character
	if not page or not character or not character:IsDescendantOf(Workspace) then
		return
	end
	local x, z = Pages.spot(page, orderOf(player))
	character:PivotTo(Body.standAt(character, x, 0, z))
	local seat = seats[player]
	if seat then
		seat.zone = nil
		seat.zoneBox = nil
		seat.legit = true
		seat.strayAt = 0
	end
end

----------------------------------------------------------------------------------------------------
-- 장치

local function release(def: MechDef, player: Player?, at: number)
	local set = holders[def.id]
	if set and player then
		set[player] = nil
	elseif set then
		table.clear(set)
	end
	if player then
		local seat = seats[player]
		if seat and seat.holding == def.id then
			seat.holding = nil
		end
	end
	local state = book.mechs[def.id]
	if not state or not state.held then
		return
	end
	if set and next(set) ~= nil then
		return -- 다른 사람이 아직 잡고 있다
	end
	if Rules.letGo(def, state, at) then
		changed = true
	end
end

-- 이 사람이 이 장치를 만질 수 있는 자리에 있는가.
local function canTouch(seat: Seat, page: Page, def: MechDef, snap: Snap, slack: number): boolean
	if not seat.legit or not Rules.holds(def.when, snap) then
		return false
	end
	local x, feet, z = Body.feet(seat.player.Character)
	if not x then
		return false
	end
	local mx, my, mz = Rules.mechPos(page, def, snap)
	local dx, dz = x - mx, z - mz
	local reach = Config.Interact.reach + slack
	return dx * dx + dz * dz <= reach * reach and math.abs(feet - my) <= Config.Interact.reachY
end

-- 너무 잦은 요청은 버린다.
local function allow(seat: Seat): boolean
	local at = os.clock()
	local limit = Config.Interact.requestsPerSecond
	seat.tokens = math.min(limit, seat.tokens + (at - seat.tokenAt) * limit)
	seat.tokenAt = at
	if seat.tokens < 1 then
		return false
	end
	seat.tokens -= 1
	return true
end

local function onHold(player: Player, id: any, down: any)
	local seat = seats[player]
	local page = currentPage()
	if not seat or not page or type(id) ~= "string" or type(down) ~= "boolean" or not allow(seat) then
		return
	end
	local def = Rules.findMech(page, id)
	if not def or not Rules.isHoldKind(def.kind) then
		return
	end
	local at = now()
	if not down then
		release(def, player, at)
		return
	end
	if book.phase ~= "play" then
		return
	end
	local snap = Rules.snap(page, book, at)
	if not canTouch(seat, page, def, snap, 0) then
		return
	end
	if seat.holding and seat.holding ~= id then
		local other = Rules.findMech(page, seat.holding)
		if other then
			release(other, player, at)
		end
	end
	seat.holding = id
	local set = holders[id]
	if not set then
		set = {}
		holders[id] = set
	end
	set[player] = true
	if Rules.grab(def, book.mechs[id], snap, at) then
		changed = true
		fresh = false
	end
end

local function onPress(player: Player, id: any)
	local seat = seats[player]
	local page = currentPage()
	if not seat or not page or type(id) ~= "string" or not allow(seat) or book.phase ~= "play" then
		return
	end
	local def = Rules.findMech(page, id)
	if not def or Rules.isHoldKind(def.kind) or def.kind == "pickup" then
		return
	end
	local at = now()
	local snap = Rules.snap(page, book, at)
	if not canTouch(seat, page, def, snap, 0) then
		return
	end
	if def.kind == "wheel" then
		-- 돌림판은 누를 때마다 낮밤이 바뀐다. 너무 빨리 되풀이하지 못하게 한다.
		if at - book.nightAt < Config.Interact.wheelCooldown then
			return
		end
		book.night = not book.night
		book.nightAt = at
	else
		local state = book.mechs[id]
		if state.on then
			return
		end
		state.on = true
		state.t = at
	end
	changed = true
	fresh = false
end

-- 잡고 있던 사람이 떠났거나 조건이 바뀐 장치를 놓고, 값이 걸리는 한도를 다시 본다.
local function tickMechs(page: Page, snap: Snap, at: number)
	for _, def in page.mechs do
		local state = book.mechs[def.id]
		if not Rules.isHoldKind(def.kind) then
			continue
		end
		local set = holders[def.id]
		if set then
			for player in set do
				local seat = seats[player]
				if not seat or seat.holding ~= def.id or not canTouch(seat, page, def, snap, Config.Interact.slack) then
					release(def, player, at)
				end
			end
		end
		if not Rules.holds(def.when, snap) and (state.held or state.v > 0) then
			-- 조건이 사라진 장치(용의 탭 등)는 처음으로 돌아간다.
			release(def, nil, at)
			state.v = 0
			state.t = at
			changed = true
		elseif state.held then
			if Rules.recap(def, state, snap, at) then
				changed = true
			end
			local value = Rules.mechValue(def, state, at)
			-- 용의 탭: 쉬는 동안 끝까지 당기면 몸 한 마디가 접힌다.
			if def.when and def.when.rest and value >= 1 - 1e-3 and Dragon.pullTab(book.dragon, at) then
				release(def, nil, at)
				state.v = 0
				state.t = at
				changed = true
				event("dragon", "tab", book.dragon.tabs)
			end
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 사람

-- 구겨짐: 그 쪽의 시작점에서 다시 펴진다.
function BookService.crumple(player: Player, reason: string)
	local seat = seats[player]
	if not seat then
		return
	end
	local at = os.clock()
	if at - seat.crumpleAt < Config.Server.crumpleCooldown then
		return
	end
	seat.crumpleAt = at
	local page = currentPage()
	if page and seat.holding then
		local def = Rules.findMech(page, seat.holding)
		if def then
			release(def, player, now())
		end
	end
	placeAtStart(player)
	event("crumple", player.UserId, reason)
end

local function award(index: number, finder: Player)
	if book.found[index] then
		return
	end
	book.found[index] = true
	changed = true
	fresh = false
	-- 한 사람이 찾으면 지금 함께 있는 모두가 받는다. 저장은 사람마다 따로 한다.
	for _, entry in PlayerService.all() do
		if not entry.profile.stickers[index] then
			entry.profile.stickers[index] = true
			PlayerService.changed(entry)
		end
	end
	event("sticker", index, finder.UserId)
end

local function tickSeat(seat: Seat, page: Page, snap: Snap, at: number)
	local player = seat.player
	if not Body.alive(player.Character) then
		return -- 죽은 캐릭터는 몸이 바닥을 뚫고 떨어진다. 다시 태어날 때까지 판정하지 않는다
	end
	local x, feet, z = Body.feet(player.Character)
	if not x then
		return
	end
	-- 높은 곳에서 뛰어내려 닿는 순간 몸이 잠깐 내려앉을 수 있다. 두 번 이어서 낮을 때만 떨어진 것으로 본다.
	if feet < Config.Server.fallY then
		seat.lowTicks += 1
		if seat.lowTicks >= 2 then
			seat.lowTicks = 0
			BookService.crumple(player, "fall")
		end
		return
	end
	seat.lowTicks = 0
	local id = Rules.locate(page, snap, x, feet, z)
	local platform = if id then Rules.findPlatform(page, id) else nil
	local hazard = Rules.hazardAt(page, x, z)
	if hazard and feet < 0.6 and (not platform or platform.ground) then
		BookService.crumple(player, hazard)
		return
	end

	if id and platform then
		local box = Rules.platformBox(platform, snap) :: Rules.Box
		if seat.zone == id then
			seat.zoneBox = box
			seat.legit = true
		else
			-- 새 발판: 마지막으로 서 있던 곳(처음이면 시작점)에서 올 수 있는 곳인가.
			local from = seat.zoneBox
			if not from then
				local startId = Rules.startPlatform(page, snap)
				local startPlatform = if startId then Rules.findPlatform(page, startId) else nil
				from = if startPlatform then Rules.platformBox(startPlatform, snap) else nil
			end
			if from and (Rules.canStep(page, snap, from, box, GENEROUS) or Rules.reachFromBox(page, snap, from, GENEROUS)[id] ~= nil) then
				seat.zone = id
				seat.zoneBox = box
				seat.legit = true
			else
				seat.legit = false
			end
		end
	end
	if seat.legit then
		seat.strayAt = 0
	elseif seat.strayAt == 0 then
		seat.strayAt = at
	elseif at - seat.strayAt > Config.Server.strayGrace then
		PlayerService.notice(player, "길이 아닌 곳이에요. 시작점으로 돌아갑니다.")
		BookService.crumple(player, "stray")
		return
	end
	if not seat.legit then
		return
	end

	-- 스티커와 줍는 물건
	local pickup = Config.Interact.pickup
	for slot, sticker in page.stickers do
		local index = Rules.stickerIndex(page.index, slot)
		if not book.found[index] and Rules.holds(sticker.when, snap) and (not sticker.from or sticker.from == seat.zone) then
			local dx, dz = x - sticker.at[1], z - sticker.at[3]
			if dx * dx + dz * dz <= pickup * pickup and math.abs(feet - sticker.at[2]) <= 6 then
				award(index, player)
			end
		end
	end
	for _, def in page.mechs do
		local state = book.mechs[def.id]
		if def.kind == "pickup" and not state.on and Rules.holds(def.when, snap) then
			local dx, dz = x - def.at[1], z - def.at[3]
			if dx * dx + dz * dz <= pickup * pickup then
				state.on = true
				state.t = at
				changed = true
				event("pickup", def.id, player.UserId)
			end
		end
	end
end

-- 넘김 탭 위에 제대로 서 있는 사람 수.
local function countVotes(page: Page, snap: Snap): number
	local tab = page.tab
	if not tab then
		return 0
	end
	local tabPlatform = Rules.tabPlatform(page, snap)
	local count = 0
	for _, seat in seats do
		if seat.legit and seat.zone ~= nil and seat.zone == tabPlatform then
			local x, _, z = Body.feet(seat.player.Character)
			if x and Rules.inRect(tab, x, z, 1) then
				count += 1
			end
		end
	end
	return count
end

----------------------------------------------------------------------------------------------------
-- 책장 넘기기

local function startFlip(to: number, at: number)
	local times = Pages.schedule(book.page, to, at)
	book.prev = book.page
	book.page = to
	book.phase = "flip"
	book.flipAt = at
	book.riseAt = times.riseAt
	book.playAt = times.playAt
	resetPage(to, times.playAt)
	if to == 1 then
		book.startedAt = times.playAt
	end
	for player in seats do
		setHeld(player, true)
	end
	changed = true
end

local function endFlip(at: number)
	if book.page == 0 then
		-- 책이 덮였다: 결과를 보여 준다.
		book.phase = "result"
		resultUntil = at + Config.Result.seconds
		for _, entry in PlayerService.all() do
			local profile = entry.profile
			profile.clears += 1
			if profile.best == 0 or book.seconds < profile.best then
				profile.best = book.seconds
			end
			PlayerService.changed(entry)
		end
	else
		book.phase = "play"
		book.dragon = Dragon.new(at, book.page == Config.PAGES)
		for player in seats do
			-- 각 화면이 그려 준 내리는 자리와 같은 곳(시작점)에 서버가 놓고, 고정을 푼다.
			placeAtStart(player)
			setHeld(player, false)
		end
	end
	changed = true
end

-- 스튜디오에서 시험할 때: 다음 쪽으로 바로 넘긴다.
function BookService.debugNext()
	if book.phase == "play" then
		if book.page >= Config.PAGES then
			book.seconds = math.floor(now() - book.startedAt)
			startFlip(0, now())
		else
			startFlip(book.page + 1, now())
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 주기 처리

local function tickDragon(at: number)
	local dragon = book.dragon
	if dragon.phase == "none" then
		return
	end
	local targets: { Dragon.Target } = {}
	local byId: { [number]: Player } = {}
	for _, player in Players:GetPlayers() do
		if seats[player] and Body.alive(player.Character) then
			local x, _, z = Body.feet(player.Character)
			if x then
				table.insert(targets, { id = player.UserId, x = x, z = z })
				byId[player.UserId] = player
			end
		end
	end
	table.sort(targets, function(a, b)
		return a.id < b.id
	end)
	local hit, moved = Dragon.step(dragon, at, targets, Rules.dragonRest(#targets))
	if moved then
		changed = true
	end
	for _, userId in hit do
		local player = byId[userId]
		if player then
			BookService.crumple(player, if dragon.attack == "slam" then "slam" else "wind")
		end
	end
	if dragon.phase == "folded" and book.phase == "play" then
		book.seconds = math.max(0, math.floor(at - book.startedAt))
		startFlip(0, at)
	end
end

local function tick()
	local at = now()
	local count = PlayerService.count()
	if count ~= book.players then
		book.players = count
		changed = true
	end
	if count == 0 then
		-- 아무도 없으면 책을 처음으로 돌려 둔다.
		if not fresh then
			newBook(at)
		end
		return
	end

	if book.phase == "flip" then
		if at >= book.playAt then
			endFlip(at)
		end
	elseif book.phase == "result" then
		if at >= resultUntil then
			book.run += 1
			book.found = table.create(STICKERS, false)
			book.seconds = 0
			startFlip(1, at)
		end
	else
		local page = currentPage()
		if page then
			local snap = Rules.snap(page, book, at)
			for _, seat in seats do
				tickSeat(seat, page, snap, at)
			end
			tickMechs(page, snap, at)
			tickDragon(at)

			if book.phase == "play" and page.tab then
				local need = Rules.votesNeeded(count)
				local votes = countVotes(page, snap)
				if votes ~= book.voteCount or need ~= book.voteNeed then
					book.voteCount = votes
					book.voteNeed = need
					changed = true
				end
				if votes >= need then
					if book.voteEnds == 0 then
						book.voteEnds = at + Config.Vote.seconds
						changed = true
					elseif at >= book.voteEnds then
						fresh = false
						startFlip(page.index + 1, at)
					end
				elseif book.voteEnds ~= 0 then
					book.voteEnds = 0
					changed = true
				end
			end
		end
	end
	if changed then
		broadcast()
	end
end

local function addSeat(player: Player)
	if seats[player] then
		return
	end
	local at = os.clock()
	seats[player] = {
		player = player,
		zone = nil,
		zoneBox = nil,
		legit = true,
		strayAt = 0,
		lowTicks = 0,
		holding = nil,
		tokens = Config.Interact.requestsPerSecond,
		tokenAt = at,
		crumpleAt = -100,
		wheelAt = -100,
	}
	player.CharacterAdded:Connect(function(character: Model)
		-- CharacterAdded 는 캐릭터가 세계(Workspace)에 놓이기 "전에" 불린다. 놓일 때까지 기다린다.
		local deadline = os.clock() + 10
		while not character:IsDescendantOf(Workspace) do
			if os.clock() > deadline or player.Character ~= character then
				return
			end
			task.wait()
		end
		-- 세계에 놓인 바로 뒤에 엔진이 몸 크기(배율)를 맞추고 시작 자리로 옮긴다. 그 뒤에 손대도록 한 박자 더 기다린다.
		task.wait()
		if player.Character ~= character then
			return
		end
		if not seats[player] then
			return
		end
		if isFlying() then
			setHeld(player, true)
		else
			placeAtStart(player)
		end
	end)
	if player.Character then
		if isFlying() then
			setHeld(player, true)
		else
			placeAtStart(player)
		end
	end
end

local function removeSeat(player: Player)
	local seat = seats[player]
	if not seat then
		return
	end
	local page = currentPage()
	if page and seat.holding then
		local def = Rules.findMech(page, seat.holding)
		if def then
			release(def, player, now())
		end
	end
	for _, set in holders do
		set[player] = nil
	end
	seats[player] = nil
end

function BookService.start()
	newBook(now())

	Players.PlayerAdded:Connect(addSeat)
	Players.PlayerRemoving:Connect(removeSeat)
	for _, player in Players:GetPlayers() do
		task.spawn(addSeat, player)
	end
	PlayerService.onReady(function(entry: PlayerService.Entry)
		send(entry.player)
	end)

	Net.Hold.OnServerEvent:Connect(onHold)
	Net.Press.OnServerEvent:Connect(onPress)

	local waited = 0
	RunService.Heartbeat:Connect(function(dt: number)
		waited += dt
		if waited >= Config.Server.tick then
			waited = 0
			tick()
		end
	end)
end

return BookService
