--!strict
-- 쪽을 그린다: 종이 조각(겉모습), 발판과 벽(보이지 않는 충돌 상자), 물과 골짜기(바닥 그림).
-- 서버가 알려 준 책 상태와 시각만으로 모든 조각의 자리를 계산한다. 그래서 늦게 들어와도 같은 장면이 된다.
--   책장 넘기기: 옛 쪽이 눕는다(Fold.fallAngle) → 쪽이 넘어간다 → 새 쪽이 솟는다(Fold.riseAngle)
--   장치: 장치 값에 따라 조각이 밀리거나 돌고(Pose), 조건이 바뀐 조각은 그 자리에서 서거나 눕는다

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Fold = require(Shared:WaitForChild("Fold"))
local Pages = require(Shared:WaitForChild("Pages"))
local PieceFactory = require(Shared:WaitForChild("PieceFactory"))
local Pose = require(Shared:WaitForChild("Pose"))
local Rules = require(Shared:WaitForChild("Rules"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))

local PageView = {}

type Item = {
	def: Types.PieceDef,
	model: Model,
	height: number,
	u: number,
	flat: boolean,
	floating: boolean,
	standing: boolean, -- 조건에 따른 지금 모습(서 있음/누움)
	toggledAt: number,
	spin: number,
	shown: boolean,
	key: number, -- 마지막으로 그린 자세의 지문(같으면 다시 옮기지 않는다)
}

type Solid = { part: Part, platform: Types.Platform?, barrier: Types.Barrier?, key: number }

local WALL_HEIGHT = 60
local EDGE_EXTRA = 10 -- 쪽 끝에 닿은 벽은 이만큼 더 내민다(쪽 밖으로 돌아가지 못하게)

local folder: Folder
local leaf: Part
local closedCover: Part

local builtIndex = -1
local items: { Item } = {}
local solids: { Solid } = {}
local pageFolder: Folder? = nil
local frozen: Types.Snap? = nil -- 넘기기 직전의 장치 값(옛 쪽이 눕는 동안 그대로 쓴다)
local frozenPage = 0
local lastNight = -1
local scheduleKey = 0
local schedule: Pages.Schedule? = nil

function PageView.shownPage(): number
	return builtIndex
end

function PageView.itemCount(): number
	return #items
end

local function teardown()
	if pageFolder then
		pageFolder:Destroy()
		pageFolder = nil
	end
	table.clear(items)
	table.clear(solids)
end

-- 지금 없는 발판을 치워 두는 자리. 책상 밑이다(너무 낮은 곳의 파트는 엔진이 지울 수 있어 깊이 두지 않는다).
local HIDDEN = CFrame.new(0, -60, 0)

local function invisibleBox(name: string, size: Vector3, cf: CFrame, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cf
	part.Anchored = true
	part.Transparency = if Config.SHOW_PLATFORMS then 0.6 else 1
	part.Color = Theme.Paper.coral
	part.Material = Enum.Material.SmoothPlastic
	part.CanQuery = true
	part.CastShadow = false
	part.Parent = parent
	return part
end

local function build(index: number)
	teardown()
	builtIndex = index
	local page = Pages.get(index)
	if not page then
		return
	end
	local parent = Instance.new("Folder")
	parent.Name = "Page" .. index
	pageFolder = parent

	for _, def in page.pieces do
		local model = PieceFactory.build(def.piece, def.scale)
		model.Name = def.id or def.piece
		table.insert(items, {
			def = def,
			model = model,
			height = Pages.pieceHeight(def),
			u = Pages.pieceU(def),
			flat = Pages.isFlat(def),
			floating = def.at[2] > 0.5 or def.vanish == true,
			standing = true,
			toggledAt = -1e9,
			spin = 0,
			shown = false,
			key = -1,
		})
	end

	-- 발판: 딛는 면. 겉모습은 조각이 맡고, 충돌은 이 상자가 맡는다.
	for _, platform in page.platforms do
		if not platform.ground then
			local r = platform.rect
			local base = platform.base or (platform.y - 1)
			local size = Vector3.new(r[3] - r[1], platform.y - base, r[4] - r[2])
			local part = invisibleBox("Platform_" .. platform.id, size, HIDDEN, parent)
			table.insert(solids, { part = part, platform = platform, key = -1 })
		end
	end
	-- 벽
	local halfW, halfD = Config.Page.width / 2, Config.Page.depth / 2
	for number, barrier in page.barriers do
		local r = barrier.rect
		local x0, z0, x1, z1 = r[1], r[2], r[3], r[4]
		if x0 <= -halfW then
			x0 -= EDGE_EXTRA
		end
		if x1 >= halfW then
			x1 += EDGE_EXTRA
		end
		if z0 <= -halfD then
			z0 -= EDGE_EXTRA
		end
		if z1 >= halfD then
			z1 += EDGE_EXTRA
		end
		local size = Vector3.new(x1 - x0, WALL_HEIGHT, z1 - z0)
		local part = invisibleBox("Barrier" .. number, size, CFrame.new((x0 + x1) / 2, WALL_HEIGHT / 2, (z0 + z1) / 2), parent)
		table.insert(solids, { part = part, barrier = barrier, key = -1 })
	end
	-- 물과 골짜기는 바닥에 칠한 그림이다(밟으면 서버가 구겨짐으로 판정한다).
	for number, hazard in page.hazards do
		local r = hazard.rect
		local paint = Instance.new("Part")
		paint.Name = "Hazard" .. number
		paint.Size = Vector3.new(r[3] - r[1], 0.1, r[4] - r[2])
		paint.CFrame = CFrame.new((r[1] + r[3]) / 2, 0.05, (r[2] + r[4]) / 2)
		paint.Anchored = true
		paint.CanCollide = false
		paint.CanTouch = false
		paint.CanQuery = false
		paint.CastShadow = false
		paint.Material = Enum.Material.SmoothPlastic
		paint.Color = if hazard.kind == "water" then Theme.Ground.water else Theme.Ground.gap
		paint.Parent = parent
	end
	-- 바닥 색종이: 쪽에 붙어 있다(접히지 않는다). 보이기만 한다.
	local ground = Instance.new("Folder")
	ground.Name = "Ground"
	for number, shape in Pages.groundParts(index) do
		local part = Instance.new("Part")
		part.Name = "Paper" .. number
		if shape.disc then
			part.Shape = Enum.PartType.Cylinder
		end
		part.Size = Vector3.new(shape.size[1], shape.size[2], shape.size[3])
		local at = CFrame.new(shape.at[1], shape.at[2], shape.at[3])
		-- 원기둥은 축이 X 다. 세워서 원판으로 쓴다.
		part.CFrame = if shape.disc then at * CFrame.Angles(0, 0, math.pi / 2) else at * CFrame.Angles(0, math.rad(shape.yaw), 0)
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.Material = Enum.Material.SmoothPlastic
		part.Color = Color3.fromRGB(shape.color[1], shape.color[2], shape.color[3])
		part.Parent = ground
	end
	ground.Parent = parent
	parent.Parent = folder
end

local function setShown(item: Item, shown: boolean)
	if item.shown ~= shown then
		item.shown = shown
		item.model.Parent = if shown then pageFolder else nil
	end
end

-- 한 조각의 지금 각도(도).
local function angleOf(item: Item, snap: Types.Snap, book: Types.BookState, now: number, base: number): number
	local def = item.def
	local want = Rules.holds(def.when, snap)
	if def.sticker and book.found[Rules.stickerIndex(builtIndex, def.sticker)] then
		want = false
	end
	if want ~= item.standing then
		item.standing = want
		item.toggledAt = now
	end
	local toggle = Fold.toggleAngle(item.height, want, now - item.toggledAt)
	if toggle > 45 then
		return math.max(toggle, base)
	elseif base ~= 0 then
		return base
	end
	return toggle
end

local function updateItems(snap: Types.Snap, book: Types.BookState, now: number, dt: number, folding: boolean, foldT: number, riseT: number)
	for _, item in items do
		local def = item.def
		local base = 0
		if not item.flat then
			if folding then
				base = Fold.fallAngle(item.height, item.u, foldT)
			else
				base = Fold.riseAngle(item.height, item.u, riseT)
			end
		end
		local angle = angleOf(item, snap, book, now, base)
		if angle >= 89.9 and item.floating then
			setShown(item, false)
			continue
		end
		if def.spin and Rules.holds(def.spinWhen, snap) then
			item.spin = (item.spin + def.spin * dt) % 360
		end
		local drive = def.drive
		local k = if drive then Rules.driveValue(drive, snap) else 0
		-- 자세가 그대로면 다시 옮기지 않는다.
		local key = angle * 1000 + k * 7919 + item.spin * 131
		if key ~= item.key or not item.shown then
			item.key = key
			item.model:PivotTo(Pose.cframe(def, snap, angle, item.spin))
			setShown(item, true)
		end
	end
end

local function updateSolids(snap: Types.Snap, enabled: boolean)
	for _, solid in solids do
		local platform = solid.platform
		local barrier = solid.barrier
		if platform then
			local box = if enabled then Rules.platformBox(platform, snap) else nil
			local key = if box then box.x0 * 31 + box.z0 * 17 + box.y else -9999
			if key ~= solid.key then
				solid.key = key
				if box then
					local height = solid.part.Size.Y
					solid.part.CFrame = CFrame.new((box.x0 + box.x1) / 2, box.y - height / 2, (box.z0 + box.z1) / 2)
					solid.part.CanCollide = true
				else
					solid.part.CanCollide = false
					solid.part.CFrame = HIDDEN
				end
			end
		elseif barrier then
			local active = enabled and Rules.holds(barrier.when, snap)
			local key = if active then 1 else 0
			if key ~= solid.key then
				solid.key = key
				solid.part.CanCollide = active
			end
		end
	end
end

local function emptySnap(): Types.Snap
	return { now = 0, night = false, v = {}, rest = 0, tabs = 0 }
end

function PageView.update(dt: number)
	local book = ClientState.book()
	if not book then
		return
	end
	local now = ClientState.now()

	-- 지금 그릴 쪽: 넘기는 중에는 쪽이 반쯤 넘어갈 때까지 옛 쪽을 그린다.
	local showIndex = book.page
	local folding = false
	local foldT, riseT = 0, now - book.riseAt
	local leafAngle = -1
	if book.phase == "flip" then
		if scheduleKey ~= book.flipAt or not schedule then
			scheduleKey = book.flipAt
			schedule = Pages.schedule(book.prev, book.page, book.flipAt)
		end
		local times = schedule :: Pages.Schedule
		local half = times.turnAt + Config.Flip.turn / 2
		if now < half then
			showIndex = book.prev
			folding = true
			foldT = now - times.foldAt
		end
		if now >= times.turnAt and now < times.riseAt then
			leafAngle = 180 * (now - times.turnAt) / Config.Flip.turn
		end
	end
	if showIndex ~= builtIndex then
		build(showIndex)
	end

	-- 쪽이 넘어가는 종이 한 장.
	if leafAngle >= 0 then
		local smooth = leafAngle / 180
		smooth = smooth * smooth * (3 - 2 * smooth) * 180
		leaf.CFrame = CFrame.new(0, 0.3, 0) * CFrame.Angles(0, 0, math.rad(smooth)) * CFrame.new(Config.Page.width / 4, 0, 0)
		leaf.Parent = folder
	elseif leaf.Parent then
		leaf.Parent = nil
	end
	local closed = showIndex == 0 and not folding and book.phase ~= "flip"
	if closed ~= (closedCover.Parent ~= nil) then
		closedCover.Parent = if closed then folder else nil
	end

	local page = Pages.get(showIndex)
	if not page then
		return
	end
	local snap: Types.Snap
	if showIndex == book.page then
		snap = Rules.snap(page, book, now)
		if book.phase == "play" then
			frozen = snap
			frozenPage = showIndex
		end
	elseif frozen and frozenPage == showIndex then
		snap = frozen
	else
		snap = emptySnap()
	end
	updateItems(snap, book, now, dt, folding, foldT, riseT)
	updateSolids(snap, book.phase == "play" and showIndex == book.page)

	-- 낮과 밤: 해의 시각을 바꾼다(이 화면에서만).
	local mix = if showIndex == book.page then snap.v["@night"] or 0 else 0
	if mix ~= lastNight then
		lastNight = mix
		Lighting.ClockTime = (14 + 10 * mix) % 24
		Lighting.Brightness = 2.2 - 1.2 * mix
	end
end

function PageView.start()
	folder = Instance.new("Folder")
	folder.Name = "PopupPage"
	folder.Parent = Workspace

	leaf = Instance.new("Part")
	leaf.Name = "Leaf"
	leaf.Size = Vector3.new(Config.Page.width / 2, 0.3, Config.Page.depth)
	leaf.Anchored = true
	leaf.CanCollide = false
	leaf.CanTouch = false
	leaf.CanQuery = false
	leaf.Color = Theme.Paper.cream
	leaf.Material = Enum.Material.SmoothPlastic

	closedCover = Instance.new("Part")
	closedCover.Name = "ClosedCover"
	closedCover.Size = Vector3.new(Config.Page.width + 6, 0.6, Config.Page.depth + 6)
	closedCover.CFrame = CFrame.new(0, 0.3, 0)
	closedCover.Anchored = true
	closedCover.CanCollide = false
	closedCover.CanTouch = false
	closedCover.CanQuery = false
	closedCover.Color = Theme.Paper.coral
	closedCover.Material = Enum.Material.SmoothPlastic
end

return PageView
