--!strict
-- 2D 판을 화면(ScreenGui) 위에 그린다. 그림은 MosaicView 의 Frame 묶음이다.
-- 성능을 위해 지키는 것:
--   - 바닥은 판을 만들 때 한 번만 그린다. 놓인 것은 그 칸이 바뀔 때만 다시 그린다.
--   - 적·탄·동전은 묶음을 미리 만들어 두고 돌려쓴다(풀). 프레임마다 바꾸는 것은 묶음의 Position 뿐이다.
--   - 그림마다 사각형 수의 한도(CAPS)가 있다. 화면 전체의 Frame 수 한도는 시험이 잰다(README 참고).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Profile = require(Shared:WaitForChild("Profile"))
local Signal = require(Shared:WaitForChild("Signal"))
local Theme = require(Shared:WaitForChild("Theme"))
local SimFolder = Shared:WaitForChild("Sim")
local Grid = require(SimFolder:WaitForChild("Grid"))
local Motion = require(SimFolder:WaitForChild("Motion"))

local Client = script.Parent
local ClientState = require(Client:WaitForChild("ClientState"))
local Layout = require(Client:WaitForChild("Layout"))
local MosaicView = require(Client:WaitForChild("MosaicView"))
local Ui = require(Client:WaitForChild("Ui"))

local BoardView = {}

-- 그림 하나에 그리는 사각형의 한도.
BoardView.CAPS = { ground = 5, tower = 40, wall = 12, post = 40, enemy = 24, boss = 60, shot = 8, fx = 16 }
-- 한꺼번에 날아다니는 것의 한도.
-- 바닥 장식 타일은 이만큼의 칸마다 둘쯤 놓는다.
BoardView.DECOR_EVERY = 6
BoardView.STONE_EVERY = 4 -- 길 칸 넷에 하나꼴로 가운데에 디딤돌을 그린다
local STONE = Color3.fromRGB(107, 82, 144)
local EDGE = Color3.fromRGB(18, 12, 28) -- 판 가장자리의 테두리
BoardView.POOL = { shot = 24, boom = 8, coin = 14, text = 14 }

BoardView.cellClicked = Signal.new() :: Signal.Signal<number>
BoardView.cellHovered = Signal.new() :: Signal.Signal<number>
BoardView.rebuilt = Signal.new() :: Signal.Signal<> -- 판을 다시 그렸다(배치가 바뀌었을 수 있다)

local TOWER_SPRITE = { arrow = "TowerArrow", cannon = "TowerCannon", magic = "TowerMagic", sniper = "TowerSniper" }
local LEVEL_SPRITE = { "1", "3", "5" }
local ENEMY_SPRITE = {
	grunt = "EnemyGrunt",
	armor = "EnemyArmor",
	runner = "EnemyRunner",
	shield = "EnemyShield",
	breaker = "EnemyBreaker",
	lieutenant = "EnemyLieutenant",
	king = "EnemyDemonKing",
}
local SHOT_SPRITE = { arrow = "ShotArrow", cannon = "ShotBall", magic = "ShotMagic", sniper = "ShotSnipe" }

BoardView.TOWER_SPRITE = TOWER_SPRITE
BoardView.ENEMY_SPRITE = ENEMY_SPRITE

function BoardView.towerSprite(kind: string, level: number): string
	if kind == "wall" then
		return "Wall"
	end
	return (TOWER_SPRITE[kind] or "TowerArrow") .. (LEVEL_SPRITE[math.clamp(level, 1, 3)] or "1")
end

type EnemyView = { bundle: Frame, fill: Frame, kind: string, hp: number, w: number, h: number }
type Flying = {
	bundle: GuiObject,
	fromX: number,
	fromY: number,
	toX: number,
	toY: number,
	t0: number,
	t1: number,
	kind: string,
	frames: number?,
}

local gui: ScreenGui = nil :: any
local area: ScrollingFrame = nil :: any
local board: Frame = nil :: any
local layers: { [string]: Frame } = {}
local layout: Layout.Result = nil :: any
local touchMode = false
local built = false

local structures: { [number]: Frame } = {}
local enemyViews: { [number]: EnemyView } = {}
local enemyPool: { [string]: { EnemyView } } = {}
local enemyIdle = 0 -- 풀에서 쉬고 있는 적 그림 묶음의 수(모든 종류를 합쳐)
-- 쉬는 묶음은 이만큼만 둔다. 넘치면 가장 많이 쌓인 종류의 것부터 없앤다.
-- (한도가 없으면 판마다 다른 유닛이 몰려올 때마다 종류별 풀이 그 판의 최대치만큼 남아, 오래 켜 둔 화면의 Frame 이 계속 는다.)
local ENEMY_IDLE_MAX = 24
local enemyMade = 0 -- 지금까지 새로 만든 적 그림 묶음의 수(시험이 본다)
local flying: { Flying } = {}
local pools: { [string]: { GuiObject } } = {}
local poolCount: { [string]: number } = {}
local pathTiles: { Frame } = {}
local pathVersion = -1
local cursor: Frame = nil :: any
local pending: Frame = nil :: any
local hint: Frame = nil :: any
local range: Frame = nil :: any
local target: Frame? = nil
local eye: Frame? = nil
local eyeFrom = 0
local otherCursors: { [number]: Frame } = {}
local flip = 0
local castleFlash: Frame = nil :: any
local castleFlashUntil = 0

local function cellPos(cell: number): (number, number)
	local col, row = Grid.colRow(ClientState.get().g, cell)
	return (col - 1) * layout.cell, (row - 1) * layout.cell
end

-- 칸 가운데의 화면 자리(화면 픽셀). 위쪽 표시가 글자를 띄울 때 쓴다.
function BoardView.cellCenter(cell: number): Vector2
	local x, y = cellPos(cell)
	local origin = board.AbsolutePosition
	return Vector2.new(origin.X + x + layout.cell / 2, origin.Y + y + layout.cell / 2)
end

-- 시험이 본다: 풀에서 쉬는 적 그림 묶음의 수, 적 층에 실제로 있는 묶음의 수, 지금까지 새로 만든 묶음의 수.
function BoardView.enemyIdle(): (number, number, number)
	local layer = layers.Enemies
	return enemyIdle, if layer then #layer:GetChildren() else 0, enemyMade
end

function BoardView.layout(): Layout.Result?
	return layout
end

function BoardView.gui(): ScreenGui
	return gui
end

local function layer(name: string, z: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromScale(1, 1)
	frame.ZIndex = z
	frame.Parent = board
	layers[name] = frame
	return frame
end

local function outline(name: string, color: Color3, thickness: number, parent: Instance): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Visible = false
	local stroke = Ui.stroke(frame, color, thickness)
	stroke.Name = "Line"
	frame.Parent = parent
	return frame
end

local function drawStructure(cell: number)
	local old = structures[cell]
	if old then
		old:Destroy()
		structures[cell] = nil
	end
	local state = ClientState.get()
	local s = state.grid[cell]
	local name: string? = nil
	local cap = BoardView.CAPS.tower
	if s then
		name = BoardView.towerSprite(s.kind, s.level)
		if s.kind == "wall" then
			cap = BoardView.CAPS.wall
		end
	elseif state.rubble[cell] then
		name = "WallBroken"
		cap = BoardView.CAPS.wall
	end
	if not name then
		return
	end
	local bundle = MosaicView.create(name, { px = layout.k, maxRects = cap })
	local x, y = cellPos(cell)
	bundle.Position = UDim2.fromOffset(x, y)
	if s and s.owner > 0 and s.kind ~= "wall" then
		-- 누가 놓았는지: 자리 색의 작은 깃발.
		local flag = Instance.new("Frame")
		flag.Name = "Owner"
		flag.BorderSizePixel = 0
		flag.BackgroundColor3 = Theme.Seats[s.owner] or Theme.Seats[1]
		flag.Size = UDim2.fromOffset(layout.k * 3, layout.k * 3)
		flag.Position = UDim2.fromOffset(layout.k, layout.k)
		flag.Parent = bundle
	end
	bundle.Parent = layers.Structures
	structures[cell] = bundle
end

local function drawGround()
	local state = ClientState.get()
	local g = state.g
	local ground = layers.Ground
	local base = Instance.new("Frame")
	base.Name = "Base"
	base.BorderSizePixel = 0
	base.BackgroundColor3 = Theme.Board.ground
	base.Size = UDim2.fromScale(1, 1)
	base.Parent = ground
	-- 바닥은 큰 색 판 하나다. 칸마다 그리지 않고, 드문드문 장식 타일만 얹는다(Frame 수를 줄인다).
	base.BackgroundColor3 = MosaicView.mainColor("TileGround1", Theme.Board.ground)
	local edge = Instance.new("UIStroke")
	edge.Name = "Edge"
	edge.Color = EDGE
	edge.Thickness = layout.k
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Parent = base
	for cell = 1, g.cells do
		local col, row = Grid.colRow(g, cell)
		local pick = (col * 7 + row * 13) % BoardView.DECOR_EVERY
		if pick < 1 and not g.reserved[cell] then
			local tile = MosaicView.create("TileGround" .. (cell % 2 + 2), { px = layout.k, maxRects = BoardView.CAPS.ground })
			tile.Position = UDim2.fromOffset((col - 1) * layout.cell, (row - 1) * layout.cell)
			tile.Parent = ground
		end
	end
	-- 문과 성(16×32 그림: 그 칸과 바로 위 칸을 차지한다).
	for _, pair in { { "Gate", g.gate }, { "Castle", g.castle } } :: { { any } } do
		for _, cell in pair[2] do
			local post = MosaicView.create(pair[1], { px = layout.k, maxRects = BoardView.CAPS.post, w = 16, h = 32 })
			local x, y = cellPos(cell)
			post.Position = UDim2.fromOffset(x, y - layout.cell)
			post.Parent = ground
		end
	end
end

local function drawPath()
	local state = ClientState.get()
	if pathVersion == state.gridVersion then
		return
	end
	pathVersion = state.gridVersion
	local g = state.g
	local used = 0
	local seen: { [number]: boolean } = {}
	for _, gate in g.gate do
		for _, cell in Grid.path(g, state.ctx.field, gate, 0) do
			if seen[cell] or g.reserved[cell] then
				continue
			end
			seen[cell] = true
			used += 1
			local tile: Frame = pathTiles[used]
			if not tile then
				-- 길은 칸마다 색 판 하나다(만들어 두고 자리만 옮겨 다시 쓴다). 칸 사이에 가는 틈을 둬 돌길처럼 보인다.
				local made = Instance.new("Frame")
				made.Name = "Path"
				made.BorderSizePixel = 0
				made.BackgroundColor3 = MosaicView.mainColor("TilePath", Theme.Board.path)
				made.Size = UDim2.fromOffset(layout.cell - layout.k, layout.cell - layout.k)
				made.Parent = layers.Path
				pathTiles[used] = made
				tile = made
			end
			-- 디딤돌: 길 칸 넷에 하나꼴. 필요한 칸에서만 만든다(Frame 수를 아낀다).
			local col, row = Grid.colRow(g, cell)
			local wantStone = (col * 3 + row * 5) % BoardView.STONE_EVERY == 0
			local stone = tile:FindFirstChild("Stone")
			if wantStone and not stone then
				local made = Instance.new("Frame")
				made.Name = "Stone"
				made.BorderSizePixel = 0
				made.BackgroundColor3 = STONE
				made.AnchorPoint = Vector2.new(0.5, 0.5)
				made.Position = UDim2.fromScale(0.5, 0.5)
				made.Size = UDim2.fromOffset(layout.k * 3, layout.k * 3)
				made.Parent = tile
			elseif stone and stone:IsA("Frame") then
				stone.Visible = wantStone
			end
			local x, y = cellPos(cell)
			tile.Position = UDim2.fromOffset(x + layout.k // 2, y + layout.k // 2)
			tile.Visible = true
		end
	end
	for index = used + 1, #pathTiles do
		pathTiles[index].Visible = false
	end
end

local function clearAll()
	for _, child in board:GetChildren() do
		child:Destroy()
	end
	table.clear(layers)
	table.clear(structures)
	table.clear(enemyViews)
	table.clear(enemyPool)
	enemyIdle = 0
	table.clear(flying)
	table.clear(pools)
	table.clear(poolCount)
	table.clear(pathTiles)
	table.clear(otherCursors)
	pathVersion = -1
	target = nil
	eye = nil
end

-- 판 전체를 다시 그린다(새 판, 화면 크기가 바뀜).
function BoardView.rebuild()
	local state = ClientState.get()
	if not state.live then
		return
	end
	local size = gui.AbsoluteSize
	local g = state.g
	layout = Layout.compute(size.X, size.Y, g.cols, g.rows, touchMode)
	clearAll()
	area.Position = UDim2.fromOffset(layout.areaX, layout.areaY)
	area.Size = UDim2.fromOffset(layout.areaW, layout.areaH)
	area.CanvasSize = UDim2.fromOffset(layout.boardW, layout.boardH)
	area.ScrollingEnabled = layout.scroll
	area.ScrollBarThickness = if layout.scroll then 4 else 0
	board.Size = UDim2.fromOffset(layout.boardW, layout.boardH)

	layer("Ground", 1)
	layer("Path", 2)
	layer("Marks", 3)
	layer("Structures", 4)
	layer("Enemies", 5)
	layer("Shots", 6)
	layer("Fx", 7)
	layer("Buttons", 9)
	drawGround()
	for cell = 1, g.cells do
		if state.grid[cell] or state.rubble[cell] then
			drawStructure(cell)
		end
	end
	drawPath()

	local marks = layers.Marks
	range = Instance.new("Frame")
	range.Name = "Range"
	range.BorderSizePixel = 0
	range.BackgroundColor3 = Theme.Board.range
	range.BackgroundTransparency = 0.85
	range.Visible = false
	Ui.corner(range, 9999)
	Ui.stroke(range, Theme.Board.range, 2)
	range.Parent = marks
	hint = outline("Hint", Theme.Board.hint, math.max(2, layout.k * 2), layers.Fx)
	hint.Size = UDim2.fromOffset(layout.cell, layout.cell)
	pending = outline("Pending", Theme.Board.good, math.max(2, layout.k * 2), layers.Fx)
	pending.Size = UDim2.fromOffset(layout.cell, layout.cell)
	cursor = outline("Cursor", Theme.Ui.text, math.max(2, layout.k), layers.Fx)
	cursor.Size = UDim2.fromOffset(layout.cell, layout.cell)
	castleFlash = Instance.new("Frame")
	castleFlash.Name = "CastleFlash"
	castleFlash.BorderSizePixel = 0
	castleFlash.BackgroundColor3 = Theme.Board.bad
	castleFlash.BackgroundTransparency = 0.4
	castleFlash.Size = UDim2.fromOffset(layout.cell, layout.cell * 2)
	castleFlash.Visible = false
	local cx, cy = cellPos(g.castle[1])
	castleFlash.Position = UDim2.fromOffset(cx, cy - layout.cell)
	castleFlash.Parent = layers.Fx

	-- 칸마다 보이지 않는 단추(누른 칸을 좌표 계산 없이 안다).
	local buttons = layers.Buttons
	for cell = 1, g.cells do
		local button = Instance.new("TextButton")
		button.Name = "Cell" .. cell
		button.Text = ""
		button.BackgroundTransparency = 1
		button.BorderSizePixel = 0
		button.AutoButtonColor = false
		button.Selectable = false
		button.ZIndex = 9
		button.Size = UDim2.fromOffset(layout.cell, layout.cell)
		local x, y = cellPos(cell)
		button.Position = UDim2.fromOffset(x, y)
		button.Activated:Connect(function()
			BoardView.cellClicked:Fire(cell)
		end)
		button.MouseEnter:Connect(function()
			BoardView.cellHovered:Fire(cell)
		end)
		button.Parent = buttons
	end
	built = true
	BoardView.rebuilt:Fire()
end

----------------------------------------------------------------------------------------------------
-- 표시

local function showAt(frame: Frame, cell: number?)
	if not built then
		return
	end
	if not cell or cell < 1 or cell > ClientState.get().g.cells then
		frame.Visible = false
		return
	end
	local x, y = cellPos(cell)
	frame.Position = UDim2.fromOffset(x, y)
	frame.Visible = true
end

-- 지금 가리키는 칸. tone: "good"(놓을 수 있음) "bad"(못 놓음) nil(그냥 가리킴)
function BoardView.setCursor(cell: number?, tone: string?)
	if not built then
		return
	end
	showAt(cursor, cell)
	local line = cursor:FindFirstChild("Line")
	if line and line:IsA("UIStroke") then
		line.Color = if tone == "good" then Theme.Board.good elseif tone == "bad" then Theme.Board.bad else Theme.Ui.text
	end
end

-- 손가락으로 고른 칸(한 번 더 누르면 놓인다).
function BoardView.setPending(cell: number?)
	if built then
		showAt(pending, cell)
	end
end

-- 추천 칸(금빛).
function BoardView.setHint(cell: number?)
	if built then
		showAt(hint, cell)
	end
end

-- 사거리 원. radius 는 칸 단위.
function BoardView.setRange(cell: number?, radius: number?)
	if not built then
		return
	end
	if not cell or not radius or radius <= 0 then
		range.Visible = false
		return
	end
	local x, y = cellPos(cell)
	local r = radius * layout.cell
	range.Size = UDim2.fromOffset(r * 2, r * 2)
	range.Position = UDim2.fromOffset(x + layout.cell / 2 - r, y + layout.cell / 2 - r)
	range.Visible = true
end

-- 칸이 창 안에 보이도록 판을 민다(게임패드와 작은 화면).
function BoardView.reveal(cell: number)
	if not built or not layout.scroll then
		return
	end
	local x, y = cellPos(cell)
	local canvas = area.CanvasPosition
	local nx = math.clamp(canvas.X, x + layout.cell - layout.areaW, x)
	local ny = math.clamp(canvas.Y, y + layout.cell - layout.areaH, y)
	area.CanvasPosition = Vector2.new(math.max(0, nx), math.max(0, ny))
end

function BoardView.setVisible(visible: boolean)
	area.Visible = visible
end

function BoardView.setTouch(touch: boolean)
	if touchMode ~= touch then
		touchMode = touch
		BoardView.rebuild()
	end
end

----------------------------------------------------------------------------------------------------
-- 풀

local function borrow(kind: string, make: () -> GuiObject, limit: number): GuiObject?
	local pool = pools[kind]
	if not pool then
		pool = {}
		pools[kind] = pool
	end
	local item = table.remove(pool)
	if item then
		item.Visible = true
		return item
	end
	local count = poolCount[kind] or 0
	if count >= limit then
		return nil -- 한도를 넘는 연출은 건너뛴다
	end
	poolCount[kind] = count + 1
	return make()
end

local function giveBack(kind: string, item: GuiObject)
	item.Visible = false
	table.insert(pools[kind], item)
end

local function fly(kind: string, item: GuiObject, fromX: number, fromY: number, toX: number, toY: number, seconds: number, frames: number?)
	local now = os.clock()
	item.Position = UDim2.fromOffset(fromX, fromY)
	table.insert(
		flying,
		{ bundle = item, fromX = fromX, fromY = fromY, toX = toX, toY = toY, t0 = now, t1 = now + seconds, kind = kind, frames = frames }
	)
end

local function centerOf(cell: number): (number, number)
	local x, y = cellPos(cell)
	return x + layout.cell / 2, y + layout.cell / 2
end

local function enemyPx(enemy: ClientState.Enemy): (number, number)
	local x, y = Motion.position(ClientState.get().g, enemy)
	return x * layout.cell, y * layout.cell
end

local function popText(text: string, x: number, y: number, color: Color3, big: boolean?)
	local label = borrow("text", function()
		local made = Ui.label({
			Name = "Pop",
			Font = Ui.FONT_BLACK,
			TextStrokeTransparency = 0.3,
			Size = UDim2.fromOffset(120, 20),
			ZIndex = 8,
			Parent = layers.Fx,
		})
		return made
	end, BoardView.POOL.text)
	if label and label:IsA("TextLabel") then
		label.Text = text
		label.TextColor3 = color
		label.TextSize = if big then math.max(16, layout.k * 9) else math.max(12, layout.k * 6)
		fly("text", label, x - 60, y - 16, x - 60, y - 16 - layout.cell * 0.8, if big then 0.9 else 0.6)
	end
end

local function shotSprite(kind: string, tower: string?): GuiObject?
	local name = SHOT_SPRITE[tower or "arrow"] or "ShotArrow"
	return borrow(kind .. name, function()
		local made = MosaicView.create(name, { px = layout.k, maxRects = BoardView.CAPS.shot, w = 8, h = 8 })
		made.Parent = layers.Shots
		return made
	end, BoardView.POOL.shot)
end

local function onEvent(event: { any })
	if not built then
		return
	end
	local state = ClientState.get()
	local name = event[1]
	if name == "shot" then
		local tower = state.grid[event[2]]
		local enemy = state.enemies[event[3]]
		if tower and enemy then
			local item = shotSprite("shot", tower.kind)
			if item then
				local fx, fy = centerOf(event[2])
				local tx, ty = enemyPx(enemy)
				local half = layout.k * 4
				fly("shot" .. (SHOT_SPRITE[tower.kind] or "ShotArrow"), item, fx - half, fy - half, tx - half, ty - half, 0.12)
			end
			if event[5] == true then
				local tx, ty = enemyPx(enemy)
				popText("급소!", tx, ty, Theme.Ui.gold)
			end
		end
	elseif name == "shell" then
		local item = shotSprite("shot", "cannon")
		if item then
			local fx, fy = centerOf(event[2])
			local half = layout.k * 4
			fly(
				"shotShotBall",
				item,
				fx - half,
				fy - half,
				event[3] * layout.cell - half,
				event[4] * layout.cell - half,
				math.max(0.1, event[5] * 0.1)
			)
		end
	elseif name == "boom" then
		local item = borrow("boom", function()
			local made = MosaicView.create("Boom", { px = layout.k, maxRects = BoardView.CAPS.fx, frames = true })
			made.Parent = layers.Fx
			return made
		end, BoardView.POOL.boom)
		if item then
			local half = layout.cell / 2
			local x, y = event[3] * layout.cell - half, event[4] * layout.cell - half
			fly("boom", item, x, y, x, y, 0.3, 3)
		end
	elseif name == "kill" then
		local enemy = state.enemies[event[2]]
		if enemy then
			local x, y = enemyPx(enemy)
			local coin = borrow("coin", function()
				local made = MosaicView.create("Coin", { px = layout.k, maxRects = BoardView.CAPS.fx, w = 8, h = 8 })
				made.Parent = layers.Fx
				return made
			end, BoardView.POOL.coin)
			if coin then
				fly("coin", coin, x - layout.k * 4, y - layout.k * 4, x - layout.k * 4, y - layout.cell, 0.45)
			end
			if event[6] == true then
				local parry = borrow("parry", function()
					local made = MosaicView.create("Parry", { px = layout.k, maxRects = BoardView.CAPS.fx, w = 16, h = 16 })
					made.Parent = layers.Fx
					return made
				end, 4)
				if parry then
					fly("parry", parry, x - layout.cell / 2, y - layout.cell / 2, x - layout.cell / 2, y - layout.cell / 2, 0.35)
				end
				popText("받아침! +" .. tostring(math.floor(event[4] + 0.5)), x, y, Theme.Ui.gold, true)
			else
				popText("+" .. tostring(math.max(1, math.floor(event[4] + 0.5))), x, y, Theme.Ui.text)
			end
		end
	elseif name == "crack" then
		-- 튼튼한 적의 갑옷이 깨졌다: 불꽃이 튀고 골드가 조금 나온다.
		local enemy = state.enemies[event[2]]
		if enemy then
			local x, y = enemyPx(enemy)
			local spark = borrow("spark", function()
				local made = MosaicView.create("Spark", { px = layout.k, maxRects = BoardView.CAPS.fx })
				made.Parent = layers.Fx
				return made
			end, 6)
			if spark then
				fly("spark", spark, x - layout.cell / 2, y - layout.cell / 2, x - layout.cell / 2, y - layout.cell / 2, 0.25)
			end
			popText("갑옷 깨짐 +" .. tostring(math.max(1, math.floor(event[3] + 0.5))), x, y, Theme.Ui.accent)
		end
	elseif name == "leak" then
		castleFlash.Visible = true
		castleFlashUntil = os.clock() + 0.3
	elseif name == "multi" then
		local g = state.g
		local x, y = centerOf(g.castle[1])
		popText("×" .. tostring(event[2]) .. "!", x - layout.cell * (g.cols / 2), y - layout.cell * 2, Theme.Ui.accent, true)
	elseif name == "phase" then
		if event[2] == "declare" then
			eyeFrom = os.clock()
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 프레임마다

local function enemyView(enemy: ClientState.Enemy): EnemyView
	local pool = enemyPool[enemy.kind]
	local view = pool and table.remove(pool)
	if view then
		enemyIdle -= 1
		view.bundle.Visible = true
		view.hp = -1
		return view
	end
	enemyMade += 1
	local name = ENEMY_SPRITE[enemy.kind] or "EnemyGrunt"
	local boss = ClientState.get().rules.units[enemy.kind].boss == true
	local side = if boss then 24 else 16
	local bundle = MosaicView.create(
		name,
		{ px = layout.k, maxRects = if boss then BoardView.CAPS.boss else BoardView.CAPS.enemy, frames = true, w = side, h = side }
	)
	local w, h = bundle.Size.X.Offset, bundle.Size.Y.Offset
	local back = Instance.new("Frame")
	back.Name = "HpBack"
	back.BorderSizePixel = 0
	back.BackgroundColor3 = Theme.Board.hpBack
	back.Size = UDim2.fromOffset(w - layout.k * 4, layout.k * 2)
	back.Position = UDim2.fromOffset(layout.k * 2, -layout.k * 2)
	back.Parent = bundle
	local fill = Instance.new("Frame")
	fill.Name = "Hp"
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = if boss then Theme.Board.hpBoss else Theme.Board.hp
	fill.Size = UDim2.fromScale(1, 1)
	fill.Parent = back
	bundle.ZIndex = if boss then 2 else 1 -- 우두머리는 다른 적 위에 그린다(무리에 가려 안 보이지 않게)
	bundle.Parent = layers.Enemies
	return { bundle = bundle, fill = fill, kind = enemy.kind, hp = -1, w = w, h = h }
end

function BoardView.update(_dt: number)
	if not built then
		return
	end
	local state = ClientState.get()
	local now = os.clock()
	drawPath()

	-- 적: 자리만 옮긴다.
	local g = state.g
	local cellPx = layout.cell
	for id, enemy in state.enemies do
		local view = enemyViews[id]
		if not view then
			view = enemyView(enemy)
			enemyViews[id] = view
		end
		local x, y = Motion.position(g, enemy)
		view.bundle.Position = UDim2.fromOffset(x * cellPx - view.w / 2, y * cellPx - view.h / 2)
		if view.hp ~= enemy.hp then
			view.hp = enemy.hp
			view.fill.Size = UDim2.fromScale(math.clamp(enemy.hp / math.max(1, enemy.maxHp), 0, 1), 1)
		end
	end
	for id, view in enemyViews do
		if not state.enemies[id] then
			enemyViews[id] = nil
			view.bundle.Visible = false
			local pool = enemyPool[view.kind]
			if not pool then
				pool = {}
				enemyPool[view.kind] = pool
			end
			table.insert(pool, view)
			enemyIdle += 1
			if enemyIdle > ENEMY_IDLE_MAX then
				local most: { EnemyView } = pool
				for _, other in enemyPool do
					if #other > #most then
						most = other
					end
				end
				local extra = table.remove(most, 1)
				if extra then
					extra.bundle:Destroy()
					enemyIdle -= 1
				end
			end
		end
	end
	-- 걷는 그림: 1초에 네 번, 두 묶음의 Visible 만 바꾼다.
	local step = math.floor(now * 4) % 2
	if step ~= flip then
		flip = step
		for _, view in enemyViews do
			MosaicView.setFrame(view.bundle, step + 1)
		end
	end

	-- 날아가는 것.
	local index = 1
	while index <= #flying do
		local item = flying[index]
		local t = (now - item.t0) / (item.t1 - item.t0)
		if t >= 1 then
			giveBack(item.kind, item.bundle)
			flying[index] = flying[#flying]
			flying[#flying] = nil
		else
			item.bundle.Position = UDim2.fromOffset(item.fromX + (item.toX - item.fromX) * t, item.fromY + (item.toY - item.fromY) * t)
			if item.frames then
				MosaicView.setFrame(item.bundle :: Frame, math.floor(t * item.frames) + 1)
			end
			index += 1
		end
	end

	if castleFlash.Visible and now >= castleFlashUntil then
		castleFlash.Visible = false
	end

	-- 마왕의 눈이 판을 훑고, 가장 믿는 탑에 표적이 찍힌다.
	local scanning = state.phase == "declare"
	local plan = state.plan
	local showTarget = (state.phase == "declare" or state.phase == "prep") and plan and plan.focus and plan.focus > 0
	if scanning then
		if not eye then
			local newEye = MosaicView.create("Eye", { px = layout.k * 2, maxRects = BoardView.CAPS.fx })
			newEye.Parent = layers.Fx
			eye = newEye
		end
		local made = eye :: Frame
		local t = math.clamp((now - eyeFrom) / 1.5, 0, 1)
		made.Position = UDim2.fromOffset((layout.boardW - made.Size.X.Offset) * t, layout.boardH / 2 - made.Size.Y.Offset / 2)
		made.Visible = true
	elseif eye then
		eye.Visible = false
	end
	if showTarget then
		if not target then
			local newTarget = MosaicView.create("Target", { px = layout.k, maxRects = BoardView.CAPS.fx })
			newTarget.Parent = layers.Fx
			target = newTarget
		end
		showAt(target :: Frame, plan.focus)
	elseif target then
		target.Visible = false
	end

	-- 다른 사람의 손가락.
	for slot, cell in state.cursors do
		if slot ~= state.you then
			local mark: Frame = otherCursors[slot]
			if not mark then
				local made = outline("Other" .. slot, Theme.Seats[slot] or Theme.Seats[1], math.max(1, layout.k), layers.Fx)
				made.Size = UDim2.fromOffset(layout.cell, layout.cell)
				otherCursors[slot] = made
				mark = made
			end
			showAt(mark, if state.seats[slot] and cell > 0 then cell else nil)
		end
	end
end

function BoardView.start(playerGui: Instance)
	gui = Instance.new("ScreenGui")
	gui.Name = "DemonBoard"
	gui.ResetOnSpawn = false
	-- 여백은 기본값을 둔다(HUD 와 같은 좌표를 쓴다).
	gui.DisplayOrder = 1
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	area = Instance.new("ScrollingFrame")
	area.Name = "Area"
	area.BackgroundColor3 = Theme.Ui.stroke
	area.BorderSizePixel = 0
	area.ScrollBarImageColor3 = Theme.Ui.gold
	area.Parent = gui
	board = Instance.new("Frame")
	board.Name = "Board"
	board.BackgroundTransparency = 1
	board.BorderSizePixel = 0
	board.ClipsDescendants = true
	board.Parent = area
	gui.Parent = playerGui

	-- 판의 테두리(꾸미기). 겉모습만 바뀐다.
	local frameLine = Ui.stroke(area, Theme.Ui.stroke, 4)
	frameLine.Name = "FrameLine"
	local function refreshFrame()
		local profile = ClientState.get().profile
		local def = Profile.cosmetic(if profile then profile.frame else Config.DEFAULT_FRAME)
		if def then
			frameLine.Color = Color3.fromRGB(def.color[1], def.color[2], def.color[3])
		end
	end
	ClientState.profileChanged:Connect(refreshFrame)
	refreshFrame()

	ClientState.reset:Connect(BoardView.rebuild)
	ClientState.gridChanged:Connect(function(cell: number)
		if built then
			drawStructure(cell)
		end
	end)
	ClientState.event:Connect(onEvent)
	local last = gui.AbsoluteSize
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		local size = gui.AbsoluteSize
		if size ~= last then
			last = size
			BoardView.rebuild()
		end
	end)
end

return BoardView
