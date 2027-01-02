--!strict
-- 성벽을 조각으로 나누어 내 화면에서만 부순다.
--   서버가 만든 성벽은 충돌과 조준을 위해 그대로 두고, 내 화면에서만 투명하게 한 뒤 그 자리에 40칸을 놓는다.
--   카메라 가까이에 있는 성만 칸을 갖는다. 멀어지면 칸을 거두고 서버 성벽을 다시 보인다.
--   성 번호는 여기서는 모두 자리 번호(1~10)다. 끝없는 성의 색은 SlotSkin 이 아는 번호를 따른다.
--   벽에 붙은 장식(Detail)은 그 자리의 칸과 함께 사라졌다가 돌아온다. 칸이 빠진 자리에는 벽 속이 드러난다.
--   마차 길과 채석장의 바위벽도 같은 방법으로 부순다. 자리 번호는 11과 12(Rubble.FIELDS)다.
--   새 화살을 얻으면 성 전체가 아래부터 무너지고, 그 성을 떠날 때까지 폐허로 남는다. 떠나면 잔해가 제자리로 솟아올라 다시 선다.
--   환생을 거듭한 사람의 큰 한 방은 벽을 줄째 날리고 탑을 넘어뜨린다(Might). 넘어진 탑은 얼마 뒤 다시 솟는다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Layout = require(Shared:WaitForChild("Layout"))
local Signal = require(Shared:WaitForChild("Signal"))
local Theme = require(Shared:WaitForChild("Theme"))

local ArrowRay = require(script.Parent:WaitForChild("ArrowRay"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Might = require(script.Parent:WaitForChild("Might"))
local SlotSkin = require(script.Parent:WaitForChild("SlotSkin"))

local Rubble = {}

Rubble.NEAR = 170 -- 카메라에서 이 안에 있는 성만 칸을 갖는다
Rubble.FAR = 200 -- 이보다 멀어지면 거둔다

-- 성이 아닌 두 곳의 자리 번호. 벽의 크기는 WorldBuilder 가 만든 RockWall 파트에서 읽는다.
Rubble.FIELDS = { wagon = Config.TIERS + 1, rock = Config.TIERS + 2 } :: { [string]: number }
local LAST = Config.TIERS + 2

local FRONT = 4.5 -- 칸의 두께. 성벽의 나머지 두께는 어두운 속벽이 채운다
local RISE_SECONDS = 0.6 -- 칸 하나가 다시 솟는 시간
local REGROW_GAP = 0.12 -- 다시 쌓일 때 칸과 칸 사이
local MAX_CHUNKS = 96 -- 성이 무너질 때 떨어지는 덩이 수 한도
local CHUNK_HEIGHT = 13 -- 이보다 긴 탑은 잘라서 떨어뜨린다
local MAX_HOLES = 8 -- 벽 속을 꾸며 보이는 구멍 수 한도. 구멍 하나에 조각 여섯
local OLD_HOLE = 5 -- 한도에 닿으면 이보다 묵은 구멍의 속을 새 구멍에 내준다(초)
local TOWER_PIECES = 22 -- 넘어지는 탑 하나의 덩이 수 한도
local TOWER_ROOT = 0.2 -- 탑은 이 높이(키의 몇 배)에서 꺾인다
local TILT_SECONDS = 0.55 -- 탑이 기우는 시간
local TILT = math.rad(34) -- 이만큼 기울면 조각나 떨어진다
local AWAY_SECONDS = 3 -- 폐허가 된 성의 구역을 이만큼 떠나 있으면 다시 선다
local REBUILD_SECONDS = 1.1 -- 덩이 하나가 제자리로 솟는 시간
local DROP_SPREAD = 0.6 -- 아래와 위가 무너지기 시작하는 시간 차이

local STOOP_SECONDS = 0.45 -- 보스가 쓰러지는 동안. 덩이는 막 떨어지기 시작해 아직 느리다
local STOOP_ROOM, TIGHT_ROOM, FALL_ROOM = 14, 18, 24 -- 휴대전화에서 무너지는 덩이를 한 프레임에 옮기는 수: 그동안, 뛰기가 터진 뒤, 여느 때
local CROWD_SECONDS = 1.2 -- 무너지기 시작하면 이만큼은 휴대전화에서 곁가지를 번갈아 옮긴다

-- kind: "wall" 성벽 한 칸, "collapse" 성 전체
Rubble.broke = Signal.new() :: Signal.Signal<string, number, Vector3, number>

-- 성 전체가 무너지기 바로 앞에 자리 번호를 알린다. 성의 장치(CastleToy)가 자기 것을 거두거나 돌려놓는다.
Rubble.falling = Signal.new() :: Signal.Signal<number>

type Trim = { part: BasePart, clear: number, missing: number }

type Cell = {
	part: Part,
	home: CFrame,
	size: Vector3,
	color: Color3,
	up: boolean,
	cracked: boolean,
	backAt: number, -- 다시 쌓이는 때
	rise: number, -- 솟는 중이면 0~1, 다 솟았으면 1
	trims: { Trim }, -- 이 칸에 걸친 장식
	bare: boolean, -- 칸이 빠져 장식을 숨겼는가
	inside: { Part }?, -- 빠진 자리에 드러난 벽 속
}

type Chunk = {
	part: Part,
	from: CFrame,
	to: CFrame,
	delay: number,
	land: number,
	gravity: number,
	age: number,
	settled: boolean, -- 누운 자리에 놓았는가
}

-- 넘어진 탑 한 채. 조각들은 기울었다가 떨어져 눕고, 때가 되면 땅에서 다시 솟아 본래의 탑이 된다.
type TowerPiece = { part: Part, home: CFrame, from: CFrame, to: CFrame, gravity: number, land: number }
type Topple = {
	side: number,
	pivot: Vector3,
	pieces: { TowerPiece },
	stub: Part,
	saved: { Saved },
	age: number,
	fell: boolean, -- 다 기울어 떨어지기 시작했는가
	rise: number, -- 다시 솟는 정도(0~1). 솟기 전에는 -1
}

type Saved = { item: Instance, key: string, value: any }

-- 칸 뒤의 속벽. 앞의 칸이 하나도 안 남으면 낮은 폐허로 무너지고, 칸이 다시 차는 만큼 같이 올라온다.
-- drawn 은 마지막으로 그린 높이의 몫.
type Core = { part: Part, home: CFrame, size: Vector3, cells: { Cell }, stubs: { Part }, down: boolean, drawn: number? }

type Castle = {
	stage: number,
	cells: { Cell },
	cores: { Core },
	hidden: { Saved },
	strays: number,
	brokeAt: number,
	grewAt: number,
	ruined: boolean,
	away: number, -- 폐허가 된 뒤 카메라가 그 성의 구역을 떠나 있던 시간
	rebuild: number, -- 다시 서는 중이면 지난 시간, 아니면 -1
	lost: { number }, -- 무너질 때 이미 비어 있던 칸
	chunks: { Chunk },
	turn: number, -- 다음에 먼저 옮길 덩이
	topples: { Topple },
	garnish: { Part }, -- 밋밋한 탑에 덧붙인 창틀과 띠
	rowAt: number, -- 벽 한 줄이 마지막으로 날아간 때
}

local castles: { [number]: Castle } = {}
local veiled: { [BasePart]: number? } = {} -- 성의 장치가 감춘 파트와 본래의 투명도
local spared: { [number]: boolean? } = {} -- 벽 줄을 아껴 두는 자리
local spare: { Part } = {}
local home: Folder? = nil
local clock = 0

-- 휴대전화에서 곁가지(보스의 숨, 불티, 파편)를 seconds 초 동안 번갈아 옮기게 한다. 큰 것이 겹치는 때를 아는 쪽이 부른다.
local crowdUntil, tightUntil, stoopUntil = 0, 0, 0
function Rubble.crowd(seconds: number)
	crowdUntil = math.max(crowdUntil, clock + seconds)
	tightUntil = math.max(tightUntil, clock + seconds)
end

local parts: { BasePart } = {}
local frames: { CFrame } = {}

local function folder(): Folder
	local current = home
	if current and current.Parent then
		return current
	end
	local made = Instance.new("Folder")
	made.Name = "ArrowRubble"
	made.Parent = Workspace
	home = made
	table.clear(spare)
	table.clear(castles)
	return made
end

local function takePart(): Part
	local where = folder()
	local ready = table.remove(spare)
	if ready then
		return ready
	end
	local part = DebrisPool.newPart("Cell")
	part.CastShadow = false -- 부서지는 동안만 잠깐 보인다
	part.Parent = where
	return part
end

local function giveBack(part: Part)
	part.CFrame = DebrisPool.PARK
	table.insert(spare, part)
end

local function dress(part: Part, source: BasePart?, size: Vector3, color: Color3, material: Enum.Material)
	local round = source ~= nil and source:FindFirstChildOfClass("SpecialMesh") ~= nil
	part.Shape = if source and source:IsA("Part") then source.Shape else Enum.PartType.Block
	part.Size = size
	part.Color = color
	part.Material = material
	part.Transparency = if source then source.Transparency else 0
	local mesh = part:FindFirstChildOfClass("SpecialMesh")
	if round and not mesh then
		local made = Instance.new("SpecialMesh")
		made.MeshType = Enum.MeshType.Sphere
		made.Parent = part
	elseif mesh and not round then
		mesh:Destroy()
	end
end

-- w x h 벽을 count 칸으로 나눈다. 줄마다 칸 수가 달라 벽돌처럼 어긋난다. 왼쪽 아래가 (0, 0).
-- 돌려주는 것은 { 가운데 x, 가운데 y, 폭, 높이 } 이고 아래 줄부터 차례로 들어 있다.
function Rubble.grid(count: number, w: number, h: number): { { number } }
	local out: { { number } } = {}
	local rows = math.clamp(math.floor(h / math.sqrt(w * h / count) + 0.5), 1, count)
	local placed = 0
	for row = 1, rows do
		local goal = math.floor(count * row / rows + 0.5)
		local inRow = goal - placed
		placed = goal
		for column = 1, inRow do
			table.insert(out, { (column - 0.5) * w / inRow, (row - 0.5) * h / rows, w / inRow, h / rows })
		end
	end
	return out
end

local BIG_CHIP = 4.5 -- 이보다 큰 조각은 눈앞을 가릴 수 있다

-- 조각 하나가 파편 몇 개로 깨져 튄다. 맞은 자리에서 멀어지는 쪽, 그리고 화살이 튕겨 나오는 쪽으로 날아간다.
function Rubble.shatter(
	cf: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	point: Vector3,
	direction: Vector3,
	count: number,
	middle: number? -- 비워 둘 자리의 x. 큰 조각이 그 앞을 가리며 날지 않게 바깥으로 민다
)
	local unit = if direction.Magnitude > 0.01 then direction.Unit else Vector3.new(0, 0, -1)
	local wide = size.X >= size.Y
	local chip = if wide
		then Vector3.new(size.X / count * 0.9, size.Y * 0.8, math.min(size.Z, 2.2))
		else Vector3.new(size.X * 0.8, size.Y / count * 0.9, math.min(size.Z, 2.2))
	chip *= Might.look().chip
	local away = cf.Position - point
	local push = if away.Magnitude > 0.05 then away.Unit * 9 else Vector3.zero
	local function aside(x: number): number
		if not middle or math.max(chip.X, chip.Y) < BIG_CHIP then
			return 0
		end
		return (if x < middle then -1 else 1) * math.max(0, 40 - math.abs(x - middle))
	end
	for index = 1, count do
		local offset = (index - 0.5) / count - 0.5
		local start = cf * CFrame.new(if wide then offset * size.X else 0, if wide then 0 else offset * size.Y, size.Z * 0.4)
		DebrisPool.spawn(
			start,
			chip,
			color:Lerp(Color3.new(0, 0, 0), math.random() * 0.18),
			material,
			Vector3.new(
				push.X + unit.X * 18 + (math.random() * 2 - 1) * 6 + aside(start.Position.X),
				math.abs(push.Y) + 9 + math.random() * 13,
				-unit.Z * (13 + math.random() * 12)
			)
		)
	end
end

-- 그 자리 번호가 두 섬 가운데 어디인가. 성이면 nil.
local function fieldOf(slot: number): string?
	for place, number in Rubble.FIELDS do
		if number == slot then
			return place
		end
	end
	return nil
end

local function slotX(slot: number): number
	local place = fieldOf(slot)
	return if place then Layout.Fields[place].x else Layout.stageX(slot)
end

local function castleFolder(stage: number): Instance?
	local world = Workspace:FindFirstChild("ArrowWorld")
	local place = fieldOf(stage)
	if place then
		return world and world:FindFirstChild("Field_" .. place)
	end
	return world and world:FindFirstChild("Castle" .. stage)
end

-- 내 화면에서만 바꾸고, 되돌릴 수 있게 원래 값을 적어 둔다.
local function changeIn(list: { Saved }, item: Instance, key: string, value: any)
	local target = item :: any
	table.insert(list, { item = item, key = key, value = target[key] })
	target[key] = value
end

local function change(castle: Castle, item: Instance, key: string, value: any)
	changeIn(castle.hidden, item, key, value)
end

local function restore(list: { Saved })
	for index = #list, 1, -1 do
		local saved = list[index]
		local target = saved.item :: any
		target[saved.key] = saved.value
	end
	table.clear(list)
end

local function addBlock(castle: Castle, position: Vector3, size: Vector3, color: Color3, material: Enum.Material)
	local part = takePart()
	-- 칸마다 밝기와 튀어나온 정도가 조금씩 다르다.
	local turn = (#castle.cells * 7) % 5
	local shade = if turn == 4 then color:Lerp(Color3.new(1, 1, 1), 0.09) else color:Lerp(Color3.new(0, 0, 0), turn * 0.045)
	position += Vector3.new(0, 0, (#castle.cells * 3 % 4) * 0.09)
	dress(part, nil, size, shade, material)
	part.CFrame = CFrame.new(position)
	table.insert(castle.cells, {
		part = part,
		home = CFrame.new(position),
		size = size,
		color = shade,
		up = true,
		cracked = false,
		backAt = 0,
		rise = 1,
		trims = {},
		bare = false,
		inside = nil,
	})
end

local function addCell(castle: Castle, position: Vector3, size: Vector3, look: Theme.StageLook)
	addBlock(castle, position, size, look.wall, look.wallMaterial)
end

local function dropCore(core: Core)
	giveBack(core.part)
	for _, stub in core.stubs do
		giveBack(stub)
	end
	table.clear(core.stubs)
end

local function addCore(castle: Castle, x: number, y: number, w: number, h: number, look: Theme.StageLook)
	local part = takePart()
	dress(
		part,
		nil,
		Vector3.new(w, h, Layout.WALL_THICK - FRONT - 0.1),
		look.wall:Lerp(look.dark, 0.58):Lerp(Color3.new(0, 0, 0), 0.25),
		look.wallMaterial
	)
	part.CFrame = CFrame.new(x, y, Layout.WALL_Z - FRONT - (Layout.WALL_THICK - FRONT) / 2)
	local core: Core = { part = part, home = part.CFrame, size = part.Size, cells = {}, stubs = {}, down = false }
	for _, cell in castle.cells do
		local spot = cell.home.Position
		if math.abs(spot.X - x) < w / 2 and math.abs(spot.Y - y) < h / 2 then
			table.insert(core.cells, cell)
		end
	end
	table.insert(castle.cores, core)
end

-- 벽 속에서 나오는 것. 성마다 다르다: 들보, 쇠막대, 금괴, 수정, 뿌리, 철근, 산호, 구름, 용암, 별빛. 그 뒤의 둘은 마차 길(나무 뿌리)과 채석장(수정)이다.
local INSIDE: { { color: Color3, material: Enum.Material } } = {
	{ color = Color3.fromRGB(150, 104, 62), material = Enum.Material.Wood },
	{ color = Color3.fromRGB(150, 158, 176), material = Enum.Material.Metal },
	{ color = Color3.fromRGB(255, 206, 60), material = Enum.Material.Foil },
	{ color = Color3.fromRGB(120, 226, 255), material = Enum.Material.Neon },
	{ color = Color3.fromRGB(126, 88, 58), material = Enum.Material.Wood },
	{ color = Color3.fromRGB(214, 164, 66), material = Enum.Material.Metal },
	{ color = Color3.fromRGB(255, 120, 140), material = Enum.Material.SmoothPlastic },
	{ color = Color3.fromRGB(250, 210, 96), material = Enum.Material.Foil },
	{ color = Color3.fromRGB(255, 110, 30), material = Enum.Material.Neon },
	{ color = Color3.fromRGB(190, 190, 255), material = Enum.Material.Neon },
	{ color = Color3.fromRGB(122, 84, 52), material = Enum.Material.Wood },
	{ color = Color3.fromRGB(150, 120, 255), material = Enum.Material.Neon },
}

local function closeInside(cell: Cell)
	if cell.inside then
		for _, part in cell.inside do
			giveBack(part)
		end
		cell.inside = nil
	end
end

-- 빠진 칸에 벽 속을 드러낸다: 안쪽 돌 둘, 양옆의 깨진 벽돌 끝 둘, 비스듬한 들보 하나, 바닥의 부스러기 하나.
local function openInside(castle: Castle, cell: Cell)
	if cell.inside or cell.size.X < 4 then
		return
	end
	local holes = 0
	local oldest: Cell? = nil
	for _, other in castle.cells do
		if other.inside then
			holes += 1
			if not oldest or other.backAt < oldest.backAt then
				oldest = other
			end
		end
	end
	if holes >= MAX_HOLES then
		-- 방금 부순 자리를 먼저 꾸민다. 한꺼번에 부서질 때는 먼저 난 구멍을 뺏지 않는다.
		if not oldest or oldest.backAt > cell.backAt - OLD_HOLE then
			return
		end
		closeInside(oldest)
	end
	local rocky = fieldOf(castle.stage) ~= nil
	local look = Theme.stageLook(SlotSkin.stage(castle.stage))
	local stone = if rocky then cell.color else look.wall
	local stuff = if rocky then cell.part.Material else look.wallMaterial
	local depth = if rocky then 1 else 0 -- 바위벽은 칸 바로 뒤가 통벽이다. 벽 속이 묻히지 않게 조금 앞에 둔다
	local black = Color3.new(0, 0, 0)
	local w, h = cell.size.X, cell.size.Y
	local made: { Part } = {}
	local function put(x: number, y: number, z: number, size: Vector3, turn: number, color: Color3, material: Enum.Material)
		local part = takePart()
		dress(part, nil, size, color, material)
		part.CFrame = cell.home * CFrame.new(x * w, y * h, z + depth) * CFrame.Angles(0, turn * 0.5, turn)
		table.insert(made, part)
	end
	local flip = if math.floor(cell.home.Position.X * 1.7 + cell.home.Position.Y) % 2 == 0 then -1 else 1
	put(-0.24 * flip, 0.2, -1.9, Vector3.new(w * 0.5, h * 0.52, 1.1), 0, stone:Lerp(black, 0.34), stuff)
	put(0.24 * flip, -0.2, -1.7, Vector3.new(w * 0.46, h * 0.5, 1.5), 0, stone:Lerp(black, 0.42), stuff)
	put(-0.42 * flip, -0.28, -0.4, Vector3.new(w * 0.2, h * 0.36, 3), 0.08, stone:Lerp(black, 0.16), stuff)
	put(0.43 * flip, 0.27, -0.4, Vector3.new(w * 0.18, h * 0.32, 2.8), -0.1, stone:Lerp(black, 0.1), stuff)
	local special = INSIDE[castle.stage]
	local deep, _, glow = Theme.glowOf(SlotSkin.stage(castle.stage))
	put(
		0.02,
		0.02,
		-0.6,
		Vector3.new(math.min(1.1, h * 0.2), math.sqrt(w * w + h * h) * 0.8, 1.1),
		flip * (0.7 + cell.home.Position.Y % 3 * 0.2),
		if deep and not rocky then glow else special.color,
		special.material
	)
	put(0.1 * flip, -0.41, 0.5, Vector3.new(w * 0.24, h * 0.2, 1.8), 0.35, stone:Lerp(black, 0.22), stuff)
	cell.inside = made
end

-- 칸이 빠지면 거기 걸친 장식을 숨기고, 걸친 칸이 모두 돌아오면 다시 보인다.
local function bare(cell: Cell, on: boolean)
	if cell.bare == on then
		return
	end
	cell.bare = on
	for _, trim in cell.trims do
		trim.missing += if on then 1 else -1
		trim.part.Transparency = if trim.missing > 0 or veiled[trim.part] then 1 else trim.clear
	end
end

-- 벽 앞면에 붙은 장식을 그것이 걸친 칸들에 맡긴다.
local function shareTrims(castle: Castle, source: Instance)
	local stage = castle.stage
	local def = Config.Stages[stage]
	local x = Layout.stageX(stage)
	for _, item in source:GetChildren() do
		if item:IsA("BasePart") and item:GetAttribute("Detail") then
			local p, size = item.Position, item.Size
			if math.abs(p.X - x) < def.castleW / 2 - def.towerW and p.Y < def.wallH + 2 and p.Z > Layout.WALL_Z - 1 then
				local trim: Trim = { part = item, clear = veiled[item] or item.Transparency, missing = 0 }
				item.Transparency = trim.clear
				change(castle, item, "Transparency", if veiled[item] then 1 else trim.clear)
				for _, cell in castle.cells do
					local spot = cell.home.Position
					local across = math.min(p.X + size.X / 2, spot.X + cell.size.X / 2)
						- math.max(p.X - size.X / 2, spot.X - cell.size.X / 2)
					local up = math.min(p.Y + size.Y / 2, spot.Y + cell.size.Y / 2) - math.max(p.Y - size.Y / 2, spot.Y - cell.size.Y / 2)
					if across > 0 and up > 0 and across * up > 0.15 * size.X * size.Y then
						table.insert(cell.trims, trim)
					end
				end
			end
		end
	end
end

local STRATA = {
	Color3.fromRGB(150, 76, 58),
	Color3.fromRGB(226, 158, 98),
	Color3.fromRGB(178, 92, 62),
	Color3.fromRGB(240, 190, 128),
	Color3.fromRGB(196, 112, 72),
}

-- 바위벽: 통째로 선 벽(RockWall) 앞에 울퉁불퉁한 칸을 붙인다. 벽은 어둡게 물들여 칸이 빠진 구멍이 보이게 한다.
local function fillRock(castle: Castle, source: Instance)
	local wall = source:FindFirstChild("RockWall")
	if not wall or not wall:IsA("BasePart") then
		return
	end
	local size, middle = wall.Size, wall.Position
	local color, material = wall.Color, wall.Material
	change(castle, wall, "Color", color:Lerp(Color3.new(0, 0, 0), 0.6))
	for index, cell in Rubble.grid(Config.Wall.cells, size.X, size.Y) do
		-- 칸마다 튀어나온 정도가 달라 바위처럼 보인다. 마차 길의 붉은 벽은 줄마다 색이 다른 지층이다.
		local out = ((index * 5) % 4) * 0.7
		local layer = math.floor(cell[2] / cell[4])
		local tint = color
		if castle.stage == Rubble.FIELDS.wagon then
			tint = color:Lerp(STRATA[layer % #STRATA + 1], 0.55)
			out = 1.8 - layer * 0.55 + (index * 5 % 3) * 0.3 -- 아래 줄이 더 나와 비탈처럼 보인다
		end
		addBlock(
			castle,
			Vector3.new(middle.X - size.X / 2 + cell[1], middle.Y - size.Y / 2 + cell[2], middle.Z + size.Z / 2 + FRONT / 2 - 1 + out),
			Vector3.new(cell[3] + 0.3, cell[4] + 0.3, FRONT),
			tint,
			material
		)
	end
end

-- 6번부터의 탑은 창 둘뿐이라 밋밋하다. 창틀과 창턱, 허리띠를 덧붙인다(탑 하나에 여덟 조각). 가까운 성에만 있다.
local function dressTowers(castle: Castle)
	local stage = castle.stage
	if stage <= 5 then
		return -- 1~5번 탑의 장식은 서버가 만든다(CastleDetail)
	end
	local def = Config.Stages[stage]
	local look = Theme.stageLook(SlotSkin.stage(stage))
	local front = Layout.WALL_Z + 3
	local pale, deep = look.trim:Lerp(Color3.new(1, 1, 1), 0.12), look.wall:Lerp(Color3.new(0, 0, 0), 0.3)
	for _, side in { -1, 1 } do
		local x = Layout.stageX(stage) + side * (def.castleW / 2 - def.towerW / 2)
		local function put(y: number, z: number, size: Vector3, color: Color3)
			local part = takePart()
			dress(part, nil, size, color, look.wallMaterial)
			part.CFrame = CFrame.new(x, y, z)
			table.insert(castle.garnish, part)
		end
		for _, ratio in { 0.45, 0.72 } do
			local y = def.towerH * ratio
			put(y, front - 0.06, Vector3.new(5.8, 10.8, 0.3), deep)
			put(y - 5.4, front + 0.5, Vector3.new(7, 1, 1.6), pale)
			put(y + 5.5, front + 0.4, Vector3.new(6.6, 1.1, 1.3), pale)
		end
		put(def.towerH * 0.585, front - def.towerW / 2 - 0.5, Vector3.new(def.towerW + 1.4, 1.8, def.towerW + 3), pale)
		put(2.2, front - def.towerW / 2 - 0.5, Vector3.new(def.towerW + 2, 4.4, def.towerW + 3.6), deep)
	end
end

-- n번 성의 성벽을 칸으로 바꾼다. 이미 그렇게 되어 있으면 그대로 돌려준다.
function Rubble.ensure(stage: number): Castle?
	folder()
	local ready = castles[stage]
	if ready then
		return ready
	end
	local source = castleFolder(stage)
	if not source then
		return nil
	end
	-- 벽 조각이 덜 왔으면 기다린다. 먼저 바꾸면 늦게 온 벽이 구멍을 가린다.
	local expected = source:GetAttribute("WallPieces")
	if type(expected) == "number" then
		local arrived = 0
		for _, item in source:GetChildren() do
			if item.Name == "Wall" or item.Name == "Lintel" or item.Name == "Merlon" then
				arrived += 1
			end
		end
		if arrived < expected then
			return nil
		end
	end
	local castle: Castle = {
		stage = stage,
		cells = {},
		cores = {},
		hidden = {},
		strays = 0,
		brokeAt = -math.huge,
		grewAt = -math.huge,
		ruined = false,
		away = 0,
		rebuild = -1,
		lost = {},
		chunks = {},
		turn = 1,
		topples = {},
		garnish = {},
		rowAt = -math.huge,
	}
	castles[stage] = castle
	if fieldOf(stage) then
		fillRock(castle, source)
		return castle
	end

	local def = Config.Stages[stage]
	local look = Theme.stageLook(SlotSkin.stage(stage))
	local merlons = 0
	for _, item in source:GetChildren() do
		if item:IsA("BasePart") and (item.Name == "Wall" or item.Name == "Lintel" or item.Name == "Merlon") then
			if item.Name == "Merlon" then
				merlons += 1
				addCell(castle, item.Position, item.Size, look)
			end
			change(castle, item, "Transparency", 1)
		end
	end

	-- 남은 칸을 문 위와 양쪽 벽에 넓이대로 나눈다.
	local left = Config.Wall.cells - merlons
	local x = Layout.stageX(stage)
	local wingW = def.castleW / 2 - def.towerW - def.gateW / 2
	local lintelH = def.wallH - def.gateH
	local share = def.gateW * lintelH / (def.gateW * lintelH + 2 * wingW * def.wallH)
	local top = math.max(2, math.floor(left * share + 0.5))
	if (left - top) % 2 == 1 then
		top += 1
	end
	local z = Layout.WALL_Z - FRONT / 2
	local function fill(startX: number, startY: number, w: number, h: number, count: number)
		for _, cell in Rubble.grid(count, w, h) do
			addCell(castle, Vector3.new(startX + cell[1], startY + cell[2], z), Vector3.new(cell[3] - 0.14, cell[4] - 0.14, FRONT), look)
		end
		addCore(castle, startX + w / 2, startY + h / 2, w, h, look)
	end
	fill(x - def.gateW / 2, def.gateH, def.gateW, lintelH, top)
	fill(x - def.gateW / 2 - wingW, 0, wingW, def.wallH, (left - top) // 2)
	fill(x + def.gateW / 2, 0, wingW, def.wallH, (left - top) // 2)
	shareTrims(castle, source)
	dressTowers(castle)
	return castle
end

-- 원래대로 되돌린다: 칸을 거두고 서버 성을 다시 보인다.
function Rubble.release(stage: number)
	local castle = castles[stage]
	if not castle then
		return
	end
	castles[stage] = nil
	restore(castle.hidden)
	for part in veiled do
		part.Transparency = 1
	end
	local source = castleFolder(stage)
	if castle.ruined and source then
		ArrowRay.heed(source)
	end
	for _, topple in castle.topples do
		restore(topple.saved)
		giveBack(topple.stub)
		for _, piece in topple.pieces do
			giveBack(piece.part)
		end
	end
	for _, part in castle.garnish do
		giveBack(part)
	end
	for _, cell in castle.cells do
		closeInside(cell)
		giveBack(cell.part)
	end
	for _, core in castle.cores do
		dropCore(core)
	end
	for _, chunk in castle.chunks do
		giveBack(chunk.part)
	end
end

function Rubble.isRuined(stage: number): boolean
	local castle = castles[stage]
	return castle ~= nil and castle.ruined
end

-- 지금 서 있는 칸 수와 전체 칸 수(시험과 지표용).
function Rubble.count(stage: number): (number, number)
	local castle = castles[stage]
	if not castle then
		return 0, 0
	end
	local standing = 0
	for _, cell in castle.cells do
		if cell.up then
			standing += 1
		end
	end
	return standing, #castle.cells
end

-- 성벽이 바닥에서부터 차례로 솟아 선다(같은 자리에 다음 번호의 성이 설 때).
function Rubble.raise(stage: number)
	if fieldOf(stage) then
		return
	end
	local castle = Rubble.ensure(stage)
	if not castle or castle.ruined then
		return
	end
	local tallest = Config.Stages[stage].wallH + 3
	for _, cell in castle.cells do
		cell.up = true
		cell.cracked = false
		cell.rise = -1.2 * cell.home.Position.Y / tallest -- 위쪽 칸일수록 늦게 솟는다
		closeInside(cell)
		bare(cell, true)
		cell.part.CFrame = DebrisPool.PARK
	end
end

local function nearest(castle: Castle, point: Vector3): Cell?
	local best: Cell? = nil
	local bestGap = math.huge
	for _, cell in castle.cells do
		if cell.up and cell.rise >= 1 then
			local gap = (cell.home.Position - point).Magnitude
			if gap < bestGap then
				best = cell
				bestGap = gap
			end
		end
	end
	return best
end

-- 칸을 비운다. 파편은 부르는 쪽이 만든다.
local function empty(castle: Castle, cell: Cell)
	cell.up = false
	cell.cracked = false
	cell.backAt = clock + Config.Wall.regrowSeconds
	castle.brokeAt = clock
	cell.part.CFrame = DebrisPool.PARK
	cell.part.Color = cell.color
	bare(cell, true)
	openInside(castle, cell)
end

-- whole 이면 두 조각으로 깨지지 않고 칸 하나가 통째로 날아간다.
local function breakCell(castle: Castle, cell: Cell, point: Vector3, direction: Vector3, whole: boolean?)
	if whole then
		-- 한 줄이 나란히 밀려 나오며 뒤집힌다. 사람 쪽으로 곧장 오지 않게 멀리 날리지는 않는다.
		local spot = cell.home.Position
		local away = math.clamp((spot.X - point.X) * 0.35, -16, 16) + (math.random() * 2 - 1) * 3
		local rise, ahead = 16 + math.random() * 8, 15 + math.random() * 9
		-- 보스 앞에 떨어질 것은 바깥으로 밀어 낸다. 큰 돌이 카메라 바로 앞에 누우면 보스가 몇 초씩 안 보인다.
		local middle = slotX(castle.stage)
		local _, land = DebrisPool.arc(spot.Y, rise, 1)
		local room = Layout.bossSize(castle.stage) / 2 + cell.size.X / 2 + 3
		if math.abs(spot.X - middle) < room or math.abs(spot.X + away * land - middle) < room then
			local way = if spot.X == middle then (if math.random() < 0.5 then -1 else 1) else math.sign(spot.X - middle)
			away = (middle + way * (math.max(room, math.abs(spot.X - middle)) + math.random() * 4) - spot.X) / land
			ahead = math.min(ahead, 9 / land)
		end
		DebrisPool.spawn(cell.home * CFrame.new(0, 0, 1.5), cell.size, cell.color, cell.part.Material, Vector3.new(away, rise, ahead))
	else
		Rubble.shatter(cell.home, cell.size, cell.color, cell.part.Material, point, direction, 2, slotX(castle.stage))
	end
	empty(castle, cell)
	if not whole then
		Rubble.broke:Fire("wall", castle.stage, cell.home.Position, 1)
	end
end

-- 그 높이의 벽 한 줄을 통째로 날린다. 날린 칸 수를 돌려준다.
local function breakRow(castle: Castle, height: number, point: Vector3, direction: Vector3): number
	local row: { Cell } = {}
	for _, cell in castle.cells do
		if cell.up and cell.rise >= 1 and math.abs(cell.home.Position.Y - height) <= cell.size.Y / 2 + 0.1 then
			table.insert(row, cell)
		end
	end
	for _, cell in row do
		breakCell(castle, cell, point, direction, true)
	end
	if #row > 0 then
		castle.rowAt = clock
		Rubble.broke:Fire("wall", castle.stage, Vector3.new(slotX(castle.stage), height, row[1].home.Position.Z), #row)
	end
	return #row
end

-- 옆 성벽에서 화살이 꽂힐 자리. 목표에 가까운 칸을 고른다. 부술 칸이 없으면 nil.
-- 부술 것이 벽 앞에 서 있는 곳에서는 box 를 준다. 그 뒤에 가려진 칸은 고르지 않는다.
function Rubble.strayPoint(stage: number, near: Vector3, box: Layout.Box?): Vector3?
	local castle = castles[stage]
	if not castle or castle.ruined then
		return nil
	end
	local best: Cell? = nil
	local bestGap = math.huge
	for _ = 1, 7 do
		local cell = castle.cells[math.random(1, #castle.cells)]
		local gap = (cell.home.Position - near).Magnitude
		local spot = cell.home.Position
		local hidden = box ~= nil and spot.Y < box.maxY + 2 and spot.X > box.minX - 4 and spot.X < box.maxX + 4
		if cell.up and cell.rise >= 1 and gap < bestGap and not hidden then
			best = cell
			bestGap = gap
		end
	end
	if not best then
		return nil
	end
	return best.home * Vector3.new((math.random() - 0.5) * best.size.X * 0.7, (math.random() - 0.5) * best.size.Y * 0.7, best.size.Z / 2)
end

-- 그 자리가 n번 성의 성벽 앞면인가(성문과 보스 자리는 빼고).
function Rubble.onWall(stage: number, point: Vector3, gateBroken: boolean): boolean
	local place = fieldOf(stage)
	if place then
		return point.Z < Layout.Fields[place].targetZ - 13
	end
	local def = Config.Stages[stage]
	if math.abs(point.Z - Layout.WALL_Z) > 2 or point.Y > def.towerH then
		return false
	end
	if math.abs(point.X - Layout.stageX(stage)) > def.castleW / 2 then
		return false
	end
	local box = Layout.hitBox(stage, gateBroken)
	local pad = Config.Combat.hitPadding
	return point.X < box.minX - pad or point.X > box.maxX + pad or point.Y > box.maxY + pad
end

-- 화살이 성벽에 꽂혔다. 금이 가고, 몇 발 쌓이면 그 칸이 떨어진다.
function Rubble.stray(stage: number, point: Vector3, direction: Vector3)
	local castle = castles[stage]
	if not castle or castle.ruined then
		return
	end
	local cell = nearest(castle, point)
	if not cell then
		return
	end
	castle.strays += 1
	if castle.strays >= Config.Wall.straysPerCell and clock - castle.brokeAt >= Config.Wall.minGap then
		castle.strays = 0
		local gap = Might.look().gap
		if gap > 0 and not spared[stage] and clock - castle.rowAt >= gap and clock - castle.brokeAt < gap * 2 then
			breakRow(castle, cell.home.Position.Y, point, direction)
		else
			breakCell(castle, cell, point, direction)
		end
	elseif not cell.cracked then
		cell.cracked = true
		cell.part.Color = cell.color:Lerp(Color3.new(0, 0, 0), 0.28)
		cell.part.CFrame = cell.home * CFrame.new(0, 0, 0.35) * CFrame.Angles(0.03, 0.04, 0.05)
	end
end

-- 큰 한 방: 맞은 자리에서 가까운 칸부터 count 칸을 한꺼번에 떨군다. 떨군 수를 돌려준다.
function Rubble.strike(stage: number, point: Vector3, direction: Vector3, count: number): number
	local castle = Rubble.ensure(stage)
	if not castle or castle.ruined then
		return 0
	end
	local done = 0
	for _ = 1, count do
		local cell = nearest(castle, point)
		if not cell then
			break
		end
		breakCell(castle, cell, point, direction)
		done += 1
	end
	local look = Might.look()
	for _ = 1, look.rows do
		local cell = nearest(castle, point)
		if not cell then
			break
		end
		done += breakRow(castle, cell.home.Position.Y, point, direction)
	end
	if not ClientState.reduced() then
		for _ = 1, look.towers do
			Rubble.topple(stage, if point.X < slotX(stage) then -1 else 1)
		end
	end
	return done
end

-- 성의 장치가 부순 벽: 그 자리에서 가까운 칸부터 count 칸. 환생 수에 따른 큰 무너짐(Might)은 더하지 않는다.
function Rubble.chip(stage: number, point: Vector3, direction: Vector3, count: number): number
	local castle = castles[stage]
	if not castle or castle.ruined then
		return 0
	end
	local done = 0
	for _ = 1, count do
		local cell = nearest(castle, point)
		if not cell then
			break
		end
		breakCell(castle, cell, point, direction)
		done += 1
	end
	return done
end

-- 성의 장치가 벽 위를 쓸고 간 자리: 가로 fromX~toX 사이에서 low 보다 높은 칸을 통째로 날린다.
function Rubble.sweep(stage: number, fromX: number, toX: number, low: number): number
	local castle = castles[stage]
	if not castle or castle.ruined then
		return 0
	end
	local left, right = math.min(fromX, toX), math.max(fromX, toX)
	local point = Vector3.new(fromX, low, Layout.WALL_Z)
	local done = 0
	for _, cell in castle.cells do
		local spot = cell.home.Position
		if cell.up and cell.rise >= 1 and spot.Y > low and spot.X >= left and spot.X < right then
			breakCell(castle, cell, point, Vector3.new(0, 0, -1), true)
			done += 1
		end
	end
	if done > 0 then
		Rubble.broke:Fire("wall", stage, Vector3.new((left + right) / 2, low, Layout.WALL_Z), done)
	end
	return done
end

export type Taken = { cf: CFrame, size: Vector3, color: Color3, material: Enum.Material }

-- 성의 장치가 벽의 칸을 파편 없이 빼낸다: 가로 fromX~toX, 높이 low~high 에서 near 에 가까운 칸부터 most 칸.
-- 빼낸 칸의 모습을 가까운 차례로 돌려준다. 그것으로 무엇을 날릴지는 장치가 정한다.
function Rubble.take(stage: number, fromX: number, toX: number, low: number, high: number, near: Vector3, most: number): { Taken }
	local taken: { Taken } = {}
	local castle = castles[stage]
	if not castle or castle.ruined then
		return taken
	end
	local left, right = math.min(fromX, toX), math.max(fromX, toX)
	local found: { Cell } = {}
	for _, cell in castle.cells do
		local spot = cell.home.Position
		if cell.up and cell.rise >= 1 and spot.X >= left and spot.X <= right and spot.Y >= low and spot.Y <= high then
			table.insert(found, cell)
		end
	end
	table.sort(found, function(a, b): boolean
		return (a.home.Position - near).Magnitude < (b.home.Position - near).Magnitude
	end)
	for index = 1, math.min(most, #found) do
		local cell = found[index]
		table.insert(taken, { cf = cell.home, size = cell.size, color = cell.color, material = cell.part.Material })
		empty(castle, cell)
	end
	if #taken > 0 then
		Rubble.broke:Fire("wall", stage, taken[1].cf.Position, #taken)
	end
	return taken
end

local function trimOf(part: BasePart): Trim?
	for _, castle in castles do
		for _, cell in castle.cells do
			for _, trim in cell.trims do
				if trim.part == part then
					return trim
				end
			end
		end
	end
	return nil
end

-- 그 파트에 달린 빛을 끄거나 켠다. 안 보이는 파트의 빛도 둘레를 비춘다.
local function shine(part: BasePart, on: boolean)
	for _, item in part:GetChildren() do
		if item:IsA("Light") then
			item.Enabled = on
		end
	end
end

-- 성의 장치가 서 있는 동안 서버 파트 하나를 감춘다. 벽의 장식이면 그 칸이 다시 차도 감춘 채로 둔다.
function Rubble.veil(part: BasePart, on: boolean)
	local trim = trimOf(part)
	local clear = veiled[part]
	if on then
		veiled[part] = clear or (if trim then trim.clear else part.Transparency)
		part.Transparency = 1
		shine(part, false)
	elseif clear then
		veiled[part] = nil
		shine(part, true)
		if not trim or trim.missing == 0 then -- 걸친 칸이 비어 있으면 그 칸이 돌아올 때 보인다
			part.Transparency = clear
		end
	end
end

-- 빠진 칸을 아래부터 차례로 한꺼번에 세운다. 쉬지 않고 쏘면 벽은 1분도 안 되어 거의 비고 그대로 남는다.
-- 성의 장치가 다시 설 때 벽도 함께 서야 또 부술 것이 있다.
local MEND_SPREAD = 0.9 -- 맨 아래와 맨 위가 솟는 시간 차이(초)
function Rubble.mend(stage: number)
	local castle = castles[stage]
	if not castle or castle.ruined or castle.rebuild >= 0 then
		return
	end
	local top = Config.Stages[stage].wallH + 3
	for _, cell in castle.cells do
		if not cell.up then
			cell.up = true
			cell.rise = -MEND_SPREAD / RISE_SECONDS * math.clamp(cell.home.Position.Y / top, 0, 1)
		end
	end
end

-- 켜 두면 여느 화살이 벽을 한 줄씩 날리지 않는다(Might). 장치가 서 있는 동안 벽을 남겨 두려고 쓴다.
function Rubble.spare(stage: number, on: boolean)
	spared[stage] = on or nil
end

-- 벽이 얼마나 서 있는가(0~1). 칸이 없거나, 무너졌거나, 다시 서는 중이면 0.
function Rubble.standing(stage: number): number
	local castle = castles[stage]
	if not castle or castle.ruined or castle.rebuild >= 0 or #castle.cells == 0 then
		return 0
	end
	local up = 0
	for _, cell in castle.cells do
		up += if cell.up and cell.rise >= 1 then 1 else 0
	end
	return up / #castle.cells
end

-- 탑이 기울거나 떨어지는 중인가.
function Rubble.toppling(stage: number): boolean
	local castle = castles[stage]
	if castle then
		for _, topple in castle.topples do
			if not topple.fell or topple.age < 1.2 then
				return true
			end
		end
	end
	return false
end

-- 탑 하나가 꺾여 바깥으로 기울다가 조각나 떨어진다. side 쪽 탑이 이미 넘어졌으면 다른 쪽을 넘긴다. 넘겼으면 true.
function Rubble.topple(stage: number, side: number): boolean
	local castle = castles[stage]
	local source = castleFolder(stage)
	if not castle or castle.ruined or not source or fieldOf(stage) then
		return false
	end
	for _, topple in castle.topples do
		if topple.side == side then
			if #castle.topples > 1 then
				return false
			end
			side = -side
			break
		end
	end
	local def = Config.Stages[stage]
	local middle = slotX(stage) + side * (def.castleW / 2 - def.towerW / 2)
	local root = def.towerH * TOWER_ROOT
	local pivot = Vector3.new(middle + side * def.towerW / 2, root, Layout.WALL_Z + 3 - def.towerW / 2)
	local saved: { Saved } = {}
	local pieces: { TowerPiece } = {}
	local stub: Part? = nil

	local function addPiece(from: BasePart, rest: CFrame, size: Vector3)
		if #pieces >= TOWER_PIECES then
			return
		end
		local part = takePart()
		dress(part, from, size, from.Color, from.Material)
		part.CFrame = rest
		table.insert(pieces, { part = part, home = rest, from = rest, to = rest, gravity = 0, land = 0 })
	end

	local big: { BasePart } = {}
	for _, item in source:GetDescendants() do
		if item:IsA("BasePart") and item.Transparency < 1 then
			local spot = item.CFrame.Position
			local near = math.abs(spot.X - middle) < def.towerW / 2 + 10
				and math.abs(spot.X - slotX(stage)) > def.castleW / 2 - def.towerW - 1
			-- 성 뒤나 마당의 것, 성 전체를 덮는 것은 탑이 아니다.
			if near and spot.Y > root and math.abs(spot.Z - pivot.Z) < def.towerW and item.Size.X < def.towerW * 2 then
				if item:GetAttribute("Detail") or item.Size.Magnitude < 5 then
					changeIn(saved, item, "Transparency", 1) -- 작은 것은 덩이로 만들지 않는다
				else
					table.insert(big, item)
				end
			end
		end
	end
	table.sort(big, function(a, b): boolean
		return a.Size.Magnitude > b.Size.Magnitude
	end)
	for _, item in big do
		if item.Name == "Tower" then
			local high = item.Size.Y - root
			local low = takePart()
			dress(low, item, Vector3.new(item.Size.X, root, item.Size.Z), item.Color, item.Material)
			local turned = item.CFrame
			if item:IsA("Part") and item.Shape == Enum.PartType.Cylinder then
				-- 둥근 탑은 누운 원기둥이라 길이가 X 이다.
				high = item.Size.X - root
				low.Size = Vector3.new(root, item.Size.Y, item.Size.Z)
			end
			low.CFrame = CFrame.new(turned.X, root / 2, turned.Z) * turned.Rotation
			stub = low
			local cuts = math.max(2, math.ceil(high / CHUNK_HEIGHT))
			for cut = 1, cuts do
				local size = if low.Size.X == root and item.Size.X > item.Size.Y
					then Vector3.new(high / cuts, item.Size.Y, item.Size.Z)
					else Vector3.new(item.Size.X, high / cuts, item.Size.Z)
				addPiece(item, CFrame.new(turned.X, root + high * (cut - 0.5) / cuts, turned.Z) * turned.Rotation, size)
			end
		else
			addPiece(item, item.CFrame, item.Size)
		end
		changeIn(saved, item, "Transparency", 1)
	end
	if not stub then
		restore(saved)
		for _, piece in pieces do
			giveBack(piece.part)
		end
		return false -- 탑이 아직 안 왔다
	end
	for _, part in castle.garnish do
		if (part.Position.X - slotX(stage)) * side > 0 and part.Position.Y > root then
			changeIn(saved, part, "Transparency", 1)
		end
	end
	table.insert(castle.topples, {
		side = side,
		pivot = pivot,
		pieces = pieces,
		stub = stub,
		saved = saved,
		age = 0,
		fell = false,
		rise = -1,
	})
	return true
end

----------------------------------------------------------------------------------------------------
-- 성 전체가 무너진다

local function addChunk(castle: Castle, part: Part, from: CFrame, size: Vector3, tallest: number)
	local position = from.Position
	local flat = math.min(size.X, size.Y, size.Z)
	local x = position.X + (math.random() * 2 - 1) * 7 * Might.look().spread
	local z = math.clamp(position.Z, Layout.WALL_Z - 12, Layout.WALL_Z + 2) + (math.random() * 2 - 1) * 5
	local floor = flat * 0.3 + math.random() * 3
	local gravity, land = DebrisPool.arc(math.max(position.Y, floor), 0, floor)
	-- 길쭉한 것은 옆으로 눕고, 나머지는 비스듬히 박힌다.
	local lean = if size.Y > size.X * 1.4 then 1.4 else 0
	local turn = CFrame.Angles((math.random() - 0.5) * 1.1, math.random() * 6, (math.random() - 0.5) * 1.1 + lean)
	table.insert(castle.chunks, {
		part = part,
		from = from,
		to = CFrame.new(x, floor, z) * turn,
		delay = DROP_SPREAD * math.clamp(position.Y / tallest, 0, 1) + math.random() * 0.08,
		land = math.max(0.12, land),
		gravity = gravity,
		age = 0,
		settled = false,
	})
	part.CFrame = from
end

-- 새 화살을 얻은 순간: 탑과 성 전체가 아래부터 무너진다.
function Rubble.collapse(stage: number)
	if fieldOf(stage) then
		return -- 바위벽은 통째로 무너지지 않는다
	end
	local now = castles[stage]
	if now and now.rebuild >= 0 then
		Rubble.release(stage) -- 다시 서는 도중에 또 무너진다
	end
	local castle = Rubble.ensure(stage)
	local source = castleFolder(stage)
	if not castle or castle.ruined or not source then
		return
	end
	Rubble.falling:Fire(stage)
	crowdUntil = math.max(crowdUntil, clock + CROWD_SECONDS)
	stoopUntil = clock + STOOP_SECONDS
	castle.ruined = true
	ArrowRay.skip(source) -- 무너진 자리를 겨누면 화살이 허공에 꽂히지 않고 지나간다
	local def = Config.Stages[stage]
	local tallest = def.towerH + 12

	-- 성벽 칸은 지금 있는 것을 그대로 떨군다.
	for index, cell in castle.cells do
		closeInside(cell)
		if cell.up then
			addChunk(castle, cell.part, cell.part.CFrame, cell.size, tallest)
		else
			giveBack(cell.part)
			table.insert(castle.lost, index)
		end
	end
	table.clear(castle.cells)
	for _, core in castle.cores do
		dropCore(core)
	end
	table.clear(castle.cores)
	for _, part in castle.garnish do
		giveBack(part)
	end
	table.clear(castle.garnish)

	-- 탑, 지붕, 문틀, 장식은 같은 모양의 덩이로 바꿔 떨군다. 긴 것은 잘라서.
	for _, item in source:GetDescendants() do
		if item:IsA("BasePart") and item.Name ~= "TunnelFloor" then
			if item:GetAttribute("Detail") then
				change(castle, item, "Transparency", 1) -- 작은 장식은 덩이로 만들지 않는다
			elseif item.Transparency < 1 then
				local size = item.Size
				local upright = item.CFrame.YVector.Y > 0.99
				local cuts = if upright and size.Y > CHUNK_HEIGHT then math.ceil(size.Y / CHUNK_HEIGHT) else 1
				for cut = 1, cuts do
					if #castle.chunks >= MAX_CHUNKS then
						break
					end
					local part = takePart()
					local piece = Vector3.new(size.X, size.Y / cuts, size.Z)
					dress(part, item, piece, item.Color, item.Material)
					addChunk(castle, part, item.CFrame * CFrame.new(0, size.Y * ((cut - 0.5) / cuts - 0.5), 0), piece, tallest)
				end
				change(castle, item, "Transparency", 1)
			end
		elseif item:IsA("LayerCollector") or item:IsA("Light") or item:IsA("ParticleEmitter") then
			change(castle, item, "Enabled", false)
		end
	end

	-- 바닥에서 돌조각이 터져 나온다.
	local look = Theme.stageLook(SlotSkin.stage(stage))
	local x = Layout.stageX(stage)
	local burst = if DebrisPool.limits().debris >= 100 then 40 else 20
	for index = 1, burst do
		local size = (1.2 + math.random() * 2.6) * Might.look().chip
		DebrisPool.spawn(
			CFrame.new(x + (index / burst - 0.5) * def.castleW, 1 + math.random() * 8, Layout.WALL_Z + 2),
			Vector3.new(size, size * 0.7, size * 1.2),
			if index % 3 == 0 then look.trim else look.wall,
			look.wallMaterial,
			Vector3.new((math.random() * 2 - 1) * 16, 12 + math.random() * 26, 14 + math.random() * 26)
		)
	end
	Rubble.broke:Fire("collapse", stage, Vector3.new(x, def.wallH / 3, Layout.WALL_Z), #castle.chunks)
end

----------------------------------------------------------------------------------------------------

local function push(part: BasePart, frame: CFrame)
	table.insert(parts, part)
	table.insert(frames, frame)
end

-- 휴대전화에서 작은 것과 천천히 되살아나는 것은 번갈아 옮긴다. 큰 덩이가 떨어지는 것은 매 프레임 그대로다.
local MINOR = 7 -- 대각선이 이보다 짧으면 작은 것
local beat = 0
local function myTurn(index: number): boolean
	return (beat + index) % 2 == 0 or InputMode.get() ~= "touch"
end

-- 무너지는 덩이. 휴대전화에서는 한 프레임에 room 개까지만, 지난번에 밀린 것부터 돌아가며 옮긴다.
-- 떨어지는 덩이가 몇 안 되면 모두 매 프레임 옮겨진다.
local function stepChunks(castle: Castle, dt: number, room: number)
	local chunks = castle.chunks
	local first = castle.turn
	local held = false
	for step = 1, #chunks do
		local index = (first + step - 2) % #chunks + 1
		local chunk = chunks[index]
		if chunk.settled then
			continue -- 다 떨어진 덩이는 폐허로 가만히 있다
		end
		chunk.age += dt
		local t = chunk.age - chunk.delay
		if t <= 0 then
			continue
		end
		if room <= 0 then
			castle.turn = if held then castle.turn else index
			held = true
			continue
		end
		room -= 1
		if t >= chunk.land then
			chunk.settled = true
			push(chunk.part, chunk.to)
		else
			local along = t / chunk.land
			local from, to = chunk.from.Position, chunk.to.Position
			local turned = chunk.from.Rotation:Lerp(chunk.to.Rotation, along)
			local y = from.Y - chunk.gravity * t * t / 2
			push(chunk.part, CFrame.new(from.X + (to.X - from.X) * along, y, from.Z + (to.Z - from.Z) * along) * turned)
		end
	end
end

-- 떠난 성이 다시 선다: 누운 덩이들이 아래 것부터 제자리로 솟는다. 다 섰으면 true.
local function stepRebuild(castle: Castle, dt: number): boolean
	castle.rebuild += dt
	local tallest = Config.Stages[castle.stage].towerH + 12
	-- 옆 성이 서는 것은 멀리서 천천히 보이므로 휴대전화에서는 넷(다른 큰 것과 겹치면 여섯) 가운데 하나씩 옮긴다.
	local share = if InputMode.get() ~= "touch" then 1 elseif clock < crowdUntil then 6 else 4
	for index, chunk in castle.chunks do
		if index % share ~= beat % share then
			continue
		end
		local late = DROP_SPREAD * math.clamp(chunk.from.Position.Y / tallest, 0, 1)
		local along = math.clamp((castle.rebuild - late) / REBUILD_SECONDS, 0, 1)
		if along > 0 then
			push(chunk.part, chunk.to:Lerp(chunk.from, 1 - (1 - along) * (1 - along)))
		end
	end
	return castle.rebuild >= REBUILD_SECONDS + DROP_SPREAD + 0.1
end

-- 다 선 덩이를 거두고 처음의 성으로 바꾼다.
local function finishRebuild(castle: Castle)
	local stage, lost = castle.stage, castle.lost
	Rubble.release(stage)
	local fresh = Rubble.ensure(stage)
	if fresh then
		-- 무너질 때 이미 비어 있던 칸은 덩이가 없었다. 그 칸만 마저 쌓인다.
		for _, index in lost do
			local cell = fresh.cells[index]
			if cell then
				cell.rise = -0.01 * index
				bare(cell, true)
				cell.part.CFrame = DebrisPool.PARK
			end
		end
	end
end

-- 아래 칸이 비어 있으면 위 칸은 기다린다.
local function supported(castle: Castle, cell: Cell): boolean
	local position = cell.home.Position
	for _, other in castle.cells do
		if not other.up then
			local spot = other.home.Position
			if spot.Y < position.Y - 0.5 and math.abs(spot.X - position.X) < (other.size.X + cell.size.X) / 2 then
				return false
			end
		end
	end
	return true
end

-- 속벽을 앞의 칸에 맞춘다. 칸이 다 날아간 벽이 하늘에 네모난 판으로 남지 않게 한다.
local function stepCore(core: Core)
	local up = 0
	for _, cell in core.cells do
		up += if cell.up and cell.rise >= 1 then 1 else 0
	end
	local share = if #core.cells > 0 then up / #core.cells else 1
	if share <= 0 and not core.down then
		core.down = true
		for _, cell in core.cells do
			closeInside(cell)
		end
		local low = core.home.Position.Y - core.size.Y / 2
		if low < 1 then
			-- 땅에 선 벽은 높이가 들쭉날쭉한 밑동으로 남는다.
			for n, high in { 0.2, 0.34, 0.15, 0.26 } do
				local stub = takePart()
				local tall = core.size.Y * high
				local wide = core.size.X / 4
				dress(stub, nil, Vector3.new(wide * 1.04, tall, core.size.Z), core.part.Color, core.part.Material)
				stub.CFrame = CFrame.new(core.home.Position.X + (n - 2.5) * wide, low + tall / 2 - 0.4, core.home.Position.Z)
					* CFrame.Angles(0, 0, (n % 2 - 0.5) * 0.16)
				table.insert(core.stubs, stub)
			end
		end
	end
	if not core.down then
		return
	end
	if core.drawn == share then
		return -- 앞의 칸이 그대로면 속벽도 그대로다
	end
	core.drawn = share
	if share <= 0 then
		push(core.part, DebrisPool.PARK)
		return
	end
	local tall = core.size.Y * share
	core.part.Size = Vector3.new(core.size.X, tall, core.size.Z)
	push(core.part, core.home * CFrame.new(0, (tall - core.size.Y) / 2, 0))
	if share >= 1 then
		core.down = false
		for _, stub in core.stubs do
			giveBack(stub)
		end
		table.clear(core.stubs)
	end
end

local function stepCells(castle: Castle, dt: number)
	local share = if InputMode.get() ~= "touch" then 1 elseif clock < tightUntil then 4 elseif clock < crowdUntil then 3 else 2
	for _, core in castle.cores do
		stepCore(core)
	end
	for index, cell in castle.cells do
		if not cell.up and clock >= cell.backAt and clock - castle.grewAt >= REGROW_GAP and supported(castle, cell) then
			castle.grewAt = clock
			cell.up = true
			cell.rise = 0
		end
		if cell.up and cell.rise < 1 then
			cell.rise = math.min(1, cell.rise + dt / RISE_SECONDS)
			if cell.rise < 0 then
				continue
			end
			if cell.rise < 1 and (beat + index) % share ~= 0 then
				continue
			end
			local left = (1 - cell.rise) * (1 - cell.rise)
			local lift = CFrame.new(0, -left * (cell.home.Position.Y + 2), left * 5)
			push(cell.part, cell.home * lift * CFrame.Angles(left * 1.5, 0, 0))
			if cell.rise >= 1 then
				closeInside(cell)
				bare(cell, false)
			end
		end
	end
end

-- 넘어진 탑을 움직인다: 기울기, 떨어지기, 누워 있기, 다시 솟기.
local function stepTopples(castle: Castle, dt: number)
	local share = if InputMode.get() ~= "touch" then 1 elseif clock < tightUntil then 3 else 2
	for index = #castle.topples, 1, -1 do
		local topple = castle.topples[index]
		local before = topple.age
		topple.age += dt
		if not topple.fell then
			local along = math.min(1, topple.age / TILT_SECONDS)
			local turn = CFrame.new(topple.pivot) * CFrame.Angles(0, 0, -topple.side * TILT * along * along) * CFrame.new(-topple.pivot)
			for at, piece in topple.pieces do
				if along >= 1 or (beat + at) % share == 0 then
					push(piece.part, turn * piece.home)
				end
			end
			if along >= 1 then
				topple.fell = true
				topple.age = 0
				for _, piece in topple.pieces do
					local from = turn * piece.home
					local size = piece.part.Size
					local flat = math.min(size.X, size.Y, size.Z)
					local floor = flat * 0.28 + math.random() * 2
					piece.from = from
					piece.gravity, piece.land = DebrisPool.arc(math.max(from.Y, floor), 0, floor)
					piece.land = math.max(0.12, piece.land)
					piece.to = CFrame.new(
						from.X + topple.side * math.random() * 5,
						floor,
						math.clamp(from.Z, Layout.WALL_Z - 14, Layout.WALL_Z) + (math.random() * 2 - 1) * 5
					) * CFrame.Angles((math.random() - 0.5) * 1.2, math.random() * 6, (math.random() - 0.5) * 1.4)
				end
			end
		elseif topple.rise >= 0 then
			topple.rise = math.min(1, topple.rise + dt / 1.4)
			if topple.rise >= 1 and not castle.ruined then
				restore(topple.saved)
				giveBack(topple.stub)
				for _, piece in topple.pieces do
					giveBack(piece.part)
				end
				table.remove(castle.topples, index)
			else
				local sunk = (1 - topple.rise) * (1 - topple.rise) * Config.Stages[castle.stage].towerH * 1.5
				for at, piece in topple.pieces do
					if myTurn(at) then
						push(piece.part, CFrame.new(0, -sunk, 0) * piece.home)
					end
				end
			end
		elseif before < 1.5 then
			for at, piece in topple.pieces do
				local landing = topple.age >= piece.land
				if before <= piece.land and (landing or (piece.part.Size.Magnitude > MINOR and #castle.topples < 2) or myTurn(at)) then
					local t = math.min(topple.age, piece.land)
					local along = t / piece.land
					local from, to = piece.from.Position, piece.to.Position
					local y = if along >= 1 then to.Y else from.Y - piece.gravity * t * t / 2
					push(
						piece.part,
						CFrame.new(from.X + (to.X - from.X) * along, y, from.Z + (to.Z - from.Z) * along)
							* piece.from.Rotation:Lerp(piece.to.Rotation, along)
					)
				end
			end
		elseif castle.rebuild >= 0 or (topple.age >= Config.Wall.regrowSeconds and not castle.ruined) then
			topple.rise = 0
		end
	end
end

-- 매 프레임 한 번. 카메라에서 먼 성은 거두고, 가까운 성만 움직인다.
-- busy 는 환생 연출이 쓰는 성이다(없으면 0). 그 성은 연출이 세운다.
function Rubble.step(dt: number, cameraX: number, busy: number?)
	clock += dt
	beat += 1
	local touch = InputMode.get() == "touch"
	local quota = if not touch
		then math.huge
		elseif clock < stoopUntil then STOOP_ROOM
		elseif clock < tightUntil then TIGHT_ROOM
		else FALL_ROOM
	local built = false
	local risen: { Castle }, ruins: { Castle } = {}, {}
	local rebuilding = false
	for _, castle in castles do
		rebuilding = rebuilding or castle.rebuild >= 0
	end
	for stage = 1, LAST do
		local gap = math.abs(cameraX - slotX(stage))
		local castle = castles[stage]
		if castle then
			if gap > Rubble.FAR then
				Rubble.release(stage)
			else
				stepTopples(castle, dt)
				if castle.rebuild >= 0 then
					if stepRebuild(castle, dt) then
						table.insert(risen, castle)
					end
				elseif castle.ruined then
					table.insert(ruins, castle)
					local inside = gap < (Config.Stages[stage].castleW + Layout.CASTLE_GAP) / 2
					castle.away = if inside or stage == busy then 0 else castle.away + dt
					-- 여러 성이 함께 무너졌으면 한 채씩 차례로 선다. 휴대전화에서는 뛰기의 연출이 다 끝난 뒤에 선다.
					if castle.away >= AWAY_SECONDS and not rebuilding and not (touch and clock < tightUntil) then
						castle.rebuild = 0
						rebuilding = true
					end
				else
					stepCells(castle, dt)
				end
			end
		elseif gap < Rubble.NEAR and not built then
			built = Rubble.ensure(stage) ~= nil -- 한 프레임에 한 채씩만 만든다
		end
	end
	-- 무너지는 덩이는 다른 것을 다 옮기고 남은 몫으로 옮긴다. 두 채가 겹쳐도 함께 센다.
	for _, castle in ruins do
		stepChunks(castle, dt, math.max(quota // 3, quota - #parts))
	end
	DebrisPool.crowded = #parts > 12 or rebuilding or (touch and clock < crowdUntil)
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(parts)
		table.clear(frames)
	end
	-- 거둔 파트는 곧바로 다시 쓰이므로, 이번 프레임의 것을 다 옮긴 뒤에 바꾼다.
	for _, castle in risen do
		finishRebuild(castle)
	end
end

return Rubble
