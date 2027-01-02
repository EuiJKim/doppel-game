--!strict
-- 마차 길과 채석장에서 부수는 것을 내 화면에 그린다: 마차, 황금 기차, 큰 수정.
--   자리는 Layout.fieldX 하나로 정한다. 서버의 판정도 같은 함수를 쓰므로 여기서 따로 움직이지 않는다.
--   마차와 기차는 조각이 하나씩 떨어지고, 수정은 금이 가다가 마지막에 한꺼번에 무너진다.
--   밤새 밀린 마차를 부수는 30초(rush)에는 길 끝까지 막힌 줄이 보이고, 쓰러질 때마다 뒤에서 밀려 들어온다.
--   내가 그곳에 없으면 아무것도 그리지 않는다. 한 번 만든 모형은 치워 두었다가 다시 쓴다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Layout = require(Shared:WaitForChild("Layout"))
local Signal = require(Shared:WaitForChild("Signal"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local Aura = require(script.Parent:WaitForChild("Aura"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local Rubble = require(script.Parent:WaitForChild("Rubble"))

local FieldView = {}

-- kind: "cells" 조각이 떨어짐, "wagon" 마차가 부서짐, "train" 황금 기차가 부서짐, "rock" 수정이 무너짐
FieldView.broke = Signal.new() :: Signal.Signal<string, string, Vector3, number>

FieldView.TRAVEL_SECONDS = 0.7 -- 막 도착했을 때의 연출

local HOP_SECONDS = 0.35 -- 마차가 길에 내려앉는 시간
local GROW_SECONDS = 0.7 -- 수정이 땅에서 솟는 시간
local FLEE_SECONDS = 1.1 -- 마차가 부서지면 말은 다치지 않고 달아난다
local FLEE_SPEED = 34
local CAR_GAP = 0.09 -- 기차가 칸마다 터지는 간격
local CARS = 5
local CAR_LENGTH = 14.4
local WHEEL_ROLL = 2.7 -- 바퀴 반지름
local LINE_GAP = 23 -- 밀린 줄에서 마차와 마차 사이
local LINE_SPOTS = { -1, 1, -2, 2 } -- 밀린 줄이 서는 자리(가운데에서 몇 칸). 음수가 들어오는 쪽
local SHOVE_SECONDS = 0.16 -- 뒤의 마차가 밀려 들어오는 시간
local RUSH_GRACE = 2.5 -- 30초가 지나고 큰 한 방을 기다리는 한도

type Kind = "wagon" | "train" | "rock"

type Piece = {
	part: Part,
	home: CFrame, -- 대상의 가운데 발밑을 기준으로 한 자리
	color: Color3,
	cell: boolean, -- 조각이면 하나씩 떨어진다
	up: boolean,
	car: number, -- 기차의 몇 번째 칸
	rolls: boolean, -- 바퀴처럼 구른다
}

type Fall = { from: CFrame, to: CFrame, delay: number, land: number, gravity: number }

type Rig = {
	kind: Kind,
	loaded: boolean,
	pieces: { Piece },
	cells: { Piece },
	strips: { Part }, -- 수정에 가는 금
	box: Part, -- 화살이 닿는 자리. 보이지 않는다
	light: PointLight?,
	shine: ParticleEmitter?,
	smoke: ParticleEmitter?,
	falls: { Fall }, -- 무너지는 중인 수정 조각(cells 와 같은 차례)
	fallAge: number,
	settled: boolean, -- 움직이지 않는 것은 다시 옮기지 않는다
}

type Horse = { parts: { Part }, homes: { CFrame }, age: number, x: number, z: number }

type Scene = {
	target: Types.FieldTarget?,
	rig: Rig?,
	shown: boolean,
	age: number, -- 나타난 뒤 흐른 시간
	jolt: number,
	lean: number, -- 맞아서 기우는 쪽
}

-- 밀린 줄에 선 마차 하나. 그림일 뿐이라 파트 8개로 줄인 것이다.
type Waiting = { parts: { Part }, homes: { CFrame }, spot: number, up: boolean }

local function newScene(): Scene
	return { target = nil, rig = nil, shown = false, age = 0, jolt = 0, lean = 1 }
end

local scenes: { [string]: Scene } = { wagon = newScene(), rock = newScene() }
local active: string = "castle" -- 지금 그리고 있는 곳
local rigs: { [string]: Rig } = {}
local horses: { Horse } = {}
local horseTurn = 1
local home: Folder? = nil
local clock = 0
local parts: { BasePart } = {}
local frames: { CFrame } = {}
-- 기차가 칸마다 차례로 터지는 일
local bursts: { { at: number, run: () -> () } } = {}
local ring: Part? = nil
local ringAge = math.huge
local ringSpot = Vector3.zero
local baseFov = 0 -- 연출 전의 시야각. 0이면 연출 중이 아니다

local rushEnds = 0 -- 밀린 마차를 부수는 시간이 끝나는 서버 시각. 0이면 아니다
local line: { Waiting } = {}
local lineShown = false
local shove = math.huge -- 밀려 들어오기 시작한 뒤 흐른 시간
local felledAt = -math.huge
local felledWait = 0 -- 아직 그림으로 보이지 않은, 쓰러진 마차 수
local felledSpot = Vector3.zero
local felledFull = true
local leftLoad = math.huge -- 남은 짐. 줄은 이보다 많아 보이지 않는다

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local NEON, WOOD, PLANKS = Enum.Material.Neon, Enum.Material.Wood, Enum.Material.WoodPlanks
local FOIL, METAL, GLASS, PLASTIC = Enum.Material.Foil, Enum.Material.Metal, Enum.Material.Glass, Enum.Material.SmoothPlastic
local BLOCK, BALL, CYLINDER = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
local BLACK, WHITE = Color3.new(0, 0, 0), Color3.new(1, 1, 1)
local GOLD, BRIGHT = Theme.Gold, rgb(255, 232, 130)
local BOARD, FRAME = rgb(186, 110, 52), rgb(116, 66, 36)
local COAT, MANE = rgb(150, 92, 54), rgb(70, 44, 34)
local FACING = CFrame.Angles(0, math.pi / 2, 0) -- 앞(+Z)을 보는 바퀴
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

-- 만든 것을 모아 두는 곳.
function FieldView.folder(): Folder
	local current = home
	if current and current.Parent then
		return current
	end
	local made = Instance.new("Folder")
	made.Name = "ArrowFields"
	made.Parent = Workspace
	home = made
	return made
end

local function push(part: BasePart, frame: CFrame)
	table.insert(parts, part)
	table.insert(frames, frame)
end

local function flush()
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(parts)
		table.clear(frames)
	end
end

local function newPart(name: string, shape: Enum.PartType, size: Vector3, color: Color3, material: Enum.Material, round: boolean?): Part
	local part = DebrisPool.newPart(name)
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = material
	part.CastShadow = false
	if round then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	end
	part.Parent = FieldView.folder()
	return part
end

----------------------------------------------------------------------------------------------------
-- 모형

type Spec = {
	shape: Enum.PartType?,
	round: boolean?,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	cell: boolean?,
	rolls: boolean?,
	clear: number?,
}

local function add(rig: Rig, spec: Spec, car: number): Piece
	local part = newPart(if spec.cell then "Cell" else "Body", spec.shape or BLOCK, spec.size, spec.color, spec.material, spec.round)
	part.Transparency = spec.clear or 0
	local piece: Piece = {
		part = part,
		home = spec.cf,
		color = spec.color,
		cell = spec.cell == true,
		up = true,
		car = car,
		rolls = spec.rolls == true,
	}
	table.insert(rig.pieces, piece)
	if spec.cell then
		table.insert(rig.cells, piece)
	end
	return piece
end

local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

local function shineOn(part: Part, color: Color3, rate: number, size: number): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color)
	emitter.Size = NumberSequence.new(size, 0)
	emitter.Lifetime = NumberRange.new(0.5, 1)
	emitter.Speed = NumberRange.new(2, 6)
	emitter.SpreadAngle = Vector2.new(70, 70)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.LightEmission = 1
	emitter.Rate = rate
	emitter.Enabled = false
	emitter.Parent = part
	return emitter
end

local function glowOn(part: Part, color: Color3, range: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = 2
	light.Enabled = false
	light.Parent = part
	return light
end

-- 마차: 파트 17개(조각 8개). 짐이 찬 것은 금더미와 등불, 빈 것은 빛바랜 회색 나무.
local function buildWagon(rig: Rig)
	local full = rig.loaded
	local board = if full then BOARD else rgb(142, 138, 132)
	local frame = if full then FRAME else rgb(104, 100, 98)
	local bed = add(rig, { size = Vector3.new(13, 1.2, 8), cf = at(-3.5, 4.2, 0), color = frame, material = WOOD }, 0)
	for _, x in { -7.6, 0.6 } do
		for _, z in { -4.5, 4.5 } do
			add(rig, {
				shape = CYLINDER,
				size = Vector3.new(0.9, WHEEL_ROLL * 2, WHEEL_ROLL * 2),
				cf = at(x, WHEEL_ROLL, z) * FACING,
				color = frame:Lerp(BLACK, 0.25),
				material = WOOD,
			}, 0)
		end
		-- 바큇살: 구르는 것이 보이게 한다.
		add(rig, {
			size = Vector3.new(WHEEL_ROLL * 1.8, 0.7, 0.3),
			cf = at(x, WHEEL_ROLL, 5.1),
			color = if full then GOLD else rgb(176, 172, 166),
			material = if full then FOIL else WOOD,
			rolls = true,
		}, 0)
	end
	add(rig, { size = Vector3.new(5, 0.6, 0.7), cf = at(4.6, 4.4, 0), color = frame, material = WOOD }, 0) -- 끌채
	for _, x in { -6.8, -0.3 } do
		for _, y in { 5.7, 7.5 } do
			add(rig, {
				size = Vector3.new(6.4, 1.65, 0.8),
				cf = at(x, y, 4),
				color = if y > 6 then board:Lerp(WHITE, 0.12) else board,
				material = PLANKS,
				cell = true,
			}, 0)
		end
	end
	if full then
		local heaps =
			{ { -6.6, 8.3, 0, 7, 5.2, 7 }, { -0.4, 8.3, 0, 7, 5.2, 7 }, { -3.5, 10.3, 0, 7.4, 5.4, 6.4 }, { -3.5, 12.6, 0, 3.4, 2.8, 3.4 } }
		for index, h in heaps do
			add(rig, {
				round = true,
				size = Vector3.new(h[4], h[5], h[6]),
				cf = at(h[1], h[2], h[3]),
				color = if index % 2 == 0 then GOLD else rgb(255, 186, 40),
				material = if index == 4 then NEON else FOIL,
				cell = true,
			}, 0)
		end
	else
		for index, h in { { -6.4, 5.8, -1, 4 }, { -1.2, 5.4, 0, 3 }, { -7, 6.4, -4, 6 }, { -0.4, 6.4, -4, 6 } } do
			add(rig, {
				size = Vector3.new(h[4], if index > 2 then 3 else h[4] * 0.8, if index > 2 then 0.7 else 3),
				cf = at(h[1], h[2], h[3]),
				color = board:Lerp(BLACK, 0.1 * (index % 2)),
				material = PLANKS,
				cell = true,
			}, 0)
		end
	end
	local lamp = add(rig, {
		shape = BALL,
		size = Vector3.one * 1.7,
		cf = at(3.6, 8.2, 3.4),
		color = if full then rgb(255, 226, 130) else rgb(90, 88, 86),
		material = if full then NEON else PLASTIC,
	}, 0)
	if full then
		rig.light = glowOn(lamp.part, rgb(255, 206, 90), 24)
		rig.shine = shineOn(bed.part, BRIGHT, 7, 0.8)
	end
end

-- 황금 기차: 다섯 칸, 조각 20개, 파트 52개.
local function buildTrain(rig: Rig)
	local deep = rgb(186, 116, 24)
	for car = 1, CARS do
		local x = (car - (CARS + 1) / 2) * CAR_LENGTH
		local engine = car == CARS
		add(rig, { size = Vector3.new(13.2, 1.8, 10), cf = at(x, 3.8, 0), color = deep, material = METAL }, car)
		for n = -1, 1 do
			add(rig, {
				shape = CYLINDER,
				size = Vector3.new(1, 4.4, 4.4),
				cf = at(x + n * 4.3, 2.2, 5.2) * FACING,
				color = if engine then rgb(176, 40, 36) else rgb(84, 52, 30),
				material = METAL,
			}, car)
		end
		if engine then
			local red = rgb(206, 44, 38)
			add(rig, {
				shape = CYLINDER,
				size = Vector3.new(9, 7, 7),
				cf = at(x + 1.4, 8.1, 0),
				color = GOLD,
				material = FOIL,
				cell = true,
			}, car)
			add(rig, { size = Vector3.new(5, 9, 9), cf = at(x - 4.4, 9, 0), color = red, material = PLASTIC, cell = true }, car)
			add(rig, {
				shape = CYLINDER,
				size = Vector3.new(5, 2.6, 2.6),
				cf = at(x + 3.6, 13.2, 0) * UPRIGHT,
				color = red,
				material = METAL,
				cell = true,
			}, car)
			add(rig, {
				shape = CYLINDER,
				size = Vector3.new(1, 7.6, 7.6),
				cf = at(x + 6, 8.1, 0),
				color = rgb(150, 30, 30),
				material = METAL,
				cell = true,
			}, car)
			add(rig, { size = Vector3.new(6.2, 1, 10.4), cf = at(x - 4.4, 14, 0), color = GOLD, material = FOIL }, car)
			add(rig, { size = Vector3.new(3.4, 2.6, 0.4), cf = at(x - 4.4, 10.8, 4.6), color = rgb(255, 244, 190), material = NEON }, car)
			local lamp = add(rig, { shape = BALL, size = Vector3.one * 2.2, cf = at(x + 6.6, 11, 0), color = BRIGHT, material = NEON }, car)
			rig.light = glowOn(lamp.part, rgb(255, 210, 100), 40)
			local smoke = shineOn(lamp.part, rgb(255, 240, 200), 9, 3.4)
			smoke.Lifetime = NumberRange.new(0.9, 1.5)
			smoke.Speed = NumberRange.new(9, 14)
			smoke.SpreadAngle = Vector2.new(12, 12)
			smoke.LightEmission = 0.3
			smoke.Transparency = NumberSequence.new(0.4, 1)
			rig.smoke = smoke
		else
			for _, side in { -1, 1 } do
				add(rig, {
					size = Vector3.new(6.4, 3.8, 0.9),
					cf = at(x + side * 3.3, 6.5, 4.8),
					color = if side < 0 then rgb(255, 196, 50) else rgb(244, 178, 38),
					material = FOIL,
					cell = true,
				}, car)
			end
			for _, side in { -1, 1 } do
				add(rig, {
					round = true,
					size = Vector3.new(7.6, 8.4 + side * 0.8, 8.6),
					cf = at(x + side * 3.1, 9.2, 0),
					color = if (car + side) % 4 < 2 then rgb(255, 214, 84) else rgb(255, 188, 44),
					material = FOIL,
					cell = true,
				}, car)
			end
			local strip = add(rig, { size = Vector3.new(13.2, 0.5, 0.5), cf = at(x, 4.9, 5.3), color = BRIGHT, material = NEON }, car)
			add(rig, { size = Vector3.new(2, 0.8, 1.4), cf = at(x + 7.2, 3.6, 0), color = rgb(84, 52, 30), material = METAL }, car)
			if car == 3 then
				local shine = shineOn(strip.part, BRIGHT, 14, 1.1)
				shine.SpreadAngle = Vector2.new(180, 60)
				shine.Speed = NumberRange.new(8, 20)
				rig.shine = shine
			end
		end
	end
end

-- 수정 덩어리: 기둥 아홉을 서른여섯 조각으로 나눈다. { x, z, 굵기, 키, 기우는 각, 조각 수 }
local SPIRES: { { number } } = {
	{ 0, -0.5, 8.4, 33, 0.02, 6 },
	{ -7.6, 1, 6.2, 23, 0.17, 5 },
	{ 7.6, 0.5, 6.4, 26, -0.15, 5 },
	{ -3.6, 5.6, 4.6, 14, 0.1, 4 },
	{ 4.4, 6, 4.8, 17, -0.08, 4 },
	{ -11, 3, 4.2, 13, 0.4, 3 },
	{ 11, 3, 4.2, 14, -0.38, 3 },
	{ -5, -5, 6, 19, 0.24, 3 },
	{ 6, -5, 6, 21, -0.2, 3 },
}
local POINT = CFrame.Angles(-0.6155, 0, 0) * CFrame.Angles(0, 0, math.pi / 4) -- 꼭짓점이 위로 선 정육면체
local STRIPS = 8
local HEART = 5 -- 가운데 빛기둥이 몇 번째 파트인가(바위 넷 다음)

local function buildRock(rig: Rig)
	local scale = if rig.loaded then 1 else 0.55 -- 빈 것은 잔 수정이다
	for _, x in { -12, -4.5, 5, 12 } do
		add(rig, {
			round = true,
			size = Vector3.new(10, 4.4, 9) * math.sqrt(scale),
			cf = at(x * scale, 0.8, 2 + (x % 3)),
			color = rgb(92, 86, 124),
			material = Enum.Material.Slate,
		}, 0)
	end
	local heart = add(rig, {
		size = Vector3.new(3.6, 22, 3.6) * scale,
		cf = at(0, 11 * scale, -0.5),
		color = WHITE,
		material = NEON,
	}, 0)
	for index, s in SPIRES do
		local thick, tall, count = s[3] * scale, s[4] * scale, s[6]
		local stand = at(s[1] * math.sqrt(scale) * (if rig.loaded then 1 else 1.3), 0, s[2] * scale)
			* CFrame.Angles(s[2] * 0.012, 0, s[5])
			* CFrame.Angles(0, math.pi / 4 + index * 0.35, 0)
		local point = thick * 0.64
		local each = (tall - point * 0.85) / (count - 1)
		for n = 1, count do
			local last = n == count
			local wide = thick * (1 - 0.05 * n)
			add(rig, {
				size = if last then Vector3.one * point else Vector3.new(wide, each + 0.05, wide),
				cf = if last then stand * at(0, each * (n - 1), 0) * POINT else stand * at(0, each * (n - 0.5), 0),
				color = WHITE, -- 색은 나올 때마다 번호에 맞춰 칠한다
				material = GLASS,
				clear = if rig.loaded then 0.12 else 0.05,
				cell = true,
			}, 0)
		end
	end
	for index = 1, STRIPS do
		rig.strips[index] = newPart("Crack", BLOCK, Vector3.one, WHITE, NEON)
	end
	if rig.loaded then
		rig.light = glowOn(heart.part, WHITE, 46)
		rig.shine = shineOn(heart.part, WHITE, 9, 0.9)
	end
end

local function rigFor(kind: Kind, loaded: boolean): Rig
	local key = kind .. tostring(loaded)
	local ready = rigs[key]
	if ready and ready.box.Parent then
		return ready
	end
	local w, h, d = Layout.fieldSize(if kind == "rock" then "rock" else "wagon", kind == "train")
	-- 화살이 눈으로 닿는 자리. 조각 사이의 구멍으로 빠져나가지 않게 보이지 않는 상자 하나로 받는다.
	local box = newPart("HitBox", BLOCK, Vector3.new(w, h, d * 0.72), WHITE, PLASTIC)
	box.Transparency = 1
	box.CastShadow = false
	local rig: Rig = {
		kind = kind,
		loaded = loaded,
		pieces = {},
		cells = {},
		strips = {},
		box = box,
		light = nil,
		shine = nil,
		smoke = nil,
		falls = {},
		fallAge = math.huge,
		settled = false,
	}
	rigs[key] = rig
	if kind == "wagon" then
		buildWagon(rig)
	elseif kind == "train" then
		buildTrain(rig)
	else
		buildRock(rig)
	end
	return rig
end

----------------------------------------------------------------------------------------------------
-- 말. 마차와 따로 만든다. 마차가 부서지면 혼자 달려 나간다.

local function newHorse(): Horse
	local list: { { any } } = {
		{ Vector3.new(6.4, 3.8, 3.2), at(5.6, 5.7, 0), COAT, true },
		{ Vector3.new(2, 4.6, 1.7), at(8, 7.5, 0) * CFrame.Angles(0, 0, -0.42), COAT, false },
		{ Vector3.new(3.4, 1.7, 1.5), at(9.7, 8.9, 0) * CFrame.Angles(0, 0, -0.62), COAT, false },
		{ Vector3.new(0.9, 4.6, 2.2), at(7.3, 2.2, 0), MANE, false },
		{ Vector3.new(0.9, 4.6, 2.2), at(3.8, 2.2, 0), MANE, false },
		{ Vector3.new(0.9, 5.6, 0.8), at(7.4, 8.4, 0) * CFrame.Angles(0, 0, -0.42), MANE, false },
	}
	local horse: Horse = { parts = {}, homes = {}, age = math.huge, x = 0, z = 0 }
	for index, item in list do
		horse.parts[index] = newPart("Horse", BLOCK, item[1], item[3], PLASTIC, item[4])
		horse.homes[index] = item[2]
	end
	return horse
end

local function parkAll(list: { Part })
	for _, part in list do
		push(part, DebrisPool.PARK)
	end
end

local function placeHorse(horse: Horse, base: CFrame, pace: number)
	for index, part in horse.parts do
		local cf = horse.homes[index]
		if index == 4 or index == 5 then
			-- 다리는 엉덩이를 축으로 앞뒤로 흔든다.
			local swing = math.sin(pace + (if index == 4 then 0 else math.pi * 0.8)) * 0.5
			cf = cf * CFrame.new(0, 2.2, 0) * CFrame.Angles(0, 0, swing) * CFrame.new(0, -2.2, 0)
		end
		push(part, base * CFrame.new(0, math.abs(math.sin(pace)) * 0.35, 0) * cf)
	end
end

----------------------------------------------------------------------------------------------------
-- 세우고 치우기

local function setGlow(rig: Rig, on: boolean)
	if rig.light then
		rig.light.Enabled = on
	end
	local lively = on and not ClientState.reduced()
	if rig.shine then
		rig.shine.Enabled = lively
	end
	if rig.smoke then
		rig.smoke.Enabled = lively
	end
end

local function dropBox(rig: Rig)
	rig.box.CanQuery = false
	push(rig.box, DebrisPool.PARK)
	setGlow(rig, false)
end

local function parkRig(rig: Rig)
	for _, piece in rig.pieces do
		push(piece.part, DebrisPool.PARK)
	end
	parkAll(rig.strips)
	dropBox(rig)
	table.clear(rig.falls)
	rig.fallAge = math.huge
	rig.settled = false
end

local function gemOf(target: Types.FieldTarget): Color3
	local gem = Theme.Gems[(target.stage - 1) % #Theme.Gems + 1]
	return if target.loaded then gem else gem:Lerp(rgb(128, 126, 146), 0.6)
end

-- 새로 나온 것을 입힌다. 이미 부서진 만큼은 조용히 떼어 둔다(떠났다 돌아왔을 때).
local function dress(rig: Rig, target: Types.FieldTarget)
	local gone = math.clamp(Formulas.cellsGone(target.cells, target.hp, target.maxHp), 0, #rig.cells)
	for _, piece in rig.pieces do
		piece.up = true
	end
	table.clear(rig.falls)
	rig.fallAge = math.huge
	rig.settled = false
	if rig.kind == "rock" then
		local gem = gemOf(target)
		for index, piece in rig.cells do
			piece.color = gem:Lerp(WHITE, ((index * 7) % 5) * 0.07):Lerp(BLACK, ((index * 3) % 4) * 0.06)
			piece.part.Color = piece.color
		end
		rig.pieces[HEART].part.Color = gem:Lerp(WHITE, 0.35)
		if rig.light then
			rig.light.Color = gem
		end
		if rig.shine then
			rig.shine.Color = ColorSequence.new(gem:Lerp(WHITE, 0.5))
		end
	end
	for index = #rig.cells, #rig.cells - gone + 1, -1 do
		local piece = rig.cells[index]
		piece.up = false
		if rig.kind == "rock" then
			piece.part.Color = piece.color:Lerp(WHITE, 0.45)
		else
			push(piece.part, DebrisPool.PARK)
		end
	end
end

local function goneOf(rig: Rig): number
	local count = 0
	for _, piece in rig.cells do
		if not piece.up then
			count += 1
		end
	end
	return count
end

local function baseOf(place: string, target: Types.FieldTarget): CFrame
	local x = Layout.fieldX(place :: Types.Place, target, Workspace:GetServerTimeNow())
	return CFrame.new(x, Layout.Fields[place].top, Layout.Fields[place].targetZ)
end

local function hide(scene: Scene)
	if scene.rig and scene.shown then
		parkRig(scene.rig)
	end
	scene.shown = false
end

local function mount(scene: Scene, target: Types.FieldTarget)
	local kind: Kind = if scene == scenes.rock then "rock" elseif target.train then "train" else "wagon"
	local rig = rigFor(kind, target.loaded or target.train)
	local old = scene.rig
	if old and old ~= rig and not (old.kind == "train" and #bursts > 0) then
		parkRig(old) -- 터지는 중인 기차는 제 차례대로 치워진다
	end
	scene.rig = rig
	scene.shown = false
	scene.jolt = 0
	if #rig.falls == 0 then
		dress(rig, target) -- 무너지는 중이면 새로 솟을 때 입힌다
	end
end

----------------------------------------------------------------------------------------------------
-- 부서지기

local function roomy(): boolean
	return DebrisPool.limits().debris >= 100
end

-- 동전은 언덕 앞으로 쏟아져 내 발 앞에 흩어진다.
local function coins(point: Vector3, count: number, speed: number)
	for index = 1, if roomy() then count else math.ceil(count / 2) do
		local size = 1.1 + math.random() * 0.8
		DebrisPool.spawn(
			CFrame.new(point) * CFrame.Angles(0, index, 1),
			Vector3.new(size * 0.25, size, size),
			if index % 3 == 0 then BRIGHT else GOLD,
			FOIL,
			Vector3.new((math.random() * 2 - 1) * speed, (0.3 + math.random() * 0.8) * speed, 11 + math.random() * 20),
			CYLINDER
		)
	end
end

-- 동전이 기둥처럼 곧게 솟았다가 쏟아진다.
local function fountain(point: Vector3, count: number, height: number)
	for index = 1, if roomy() then count else math.ceil(count / 2) do
		local size = 1.3 + math.random() * 0.8
		DebrisPool.spawn(
			CFrame.new(point + Vector3.new((math.random() - 0.5) * 3, 0, (math.random() - 0.5) * 3)) * CFrame.Angles(0, index, 1),
			Vector3.new(size * 0.25, size, size),
			if index % 3 == 0 then BRIGHT else GOLD,
			FOIL,
			Vector3.new((math.random() - 0.5) * 12, height * (0.5 + 0.9 * index / count), 9 + math.random() * 13),
			CYLINDER
		)
	end
end

-- 맞은 자리에서 가장 가까운 것.
local function nearest(rig: Rig, base: CFrame, point: Vector3): Piece?
	local best: Piece? = nil
	local bestGap = math.huge
	for _, piece in rig.cells do
		if piece.up then
			local gap = ((base * piece.home).Position - point).Magnitude
			if gap < bestGap then
				best, bestGap = piece, gap
			end
		end
	end
	return best
end

local AWAY = Vector3.new(0, 0, -1) -- 화살이 날아온 쪽

-- 조각 하나: 마차와 기차는 떨어져 나가고, 수정은 금이 간다. quiet 면 파편 없이 치우기만 한다.
local function breakCell(rig: Rig, piece: Piece, base: CFrame, point: Vector3, quiet: boolean)
	piece.up = false
	rig.settled = false
	local cf = base * piece.home
	if rig.kind == "rock" then
		piece.part.Color = piece.color:Lerp(WHITE, 0.45)
		if not quiet then
			local front = Vector3.new(cf.X, cf.Y, math.max(cf.Z, point.Z - 2))
			DebrisPool.shower(front, if roomy() then 3 else 2, 1.1, piece.color, GLASS, 20)
		end
		return
	end
	if not quiet then
		Rubble.shatter(cf, piece.part.Size, piece.color, piece.part.Material, point, AWAY, 2)
		if rig.loaded then
			coins(cf.Position, if rig.kind == "train" then 5 else 4, 24)
		end
	end
	push(piece.part, DebrisPool.PARK)
end

local function shatterBody(rig: Rig, base: CFrame, car: number, quiet: boolean)
	for _, piece in rig.pieces do
		if piece.car == car then
			if piece.up and not quiet and piece.part.Size.Magnitude > 3 then
				Rubble.shatter(base * piece.home, piece.part.Size, piece.color, piece.part.Material, base.Position, AWAY, 1)
			end
			piece.up = false
			push(piece.part, DebrisPool.PARK)
		end
	end
end

-- 수정이 한꺼번에 무너진다: 아래부터 주저앉고, 조각은 둥글게 쏟아진다.
local function crumble(rig: Rig, base: CFrame)
	table.clear(rig.falls)
	rig.fallAge = 0
	local _, tall = Layout.fieldSize("rock")
	local top = base.Position.Y
	for index, piece in rig.cells do
		local from = piece.part.CFrame
		local spot = from.Position
		local out = spot - base.Position
		local size = piece.part.Size
		local toX = spot.X + out.X * 0.6 + (math.random() - 0.5) * 8
		local toZ = spot.Z + math.random() * 14 + 1
		-- 받침 위에 쌓이고, 바깥으로 나간 것은 땅까지 굴러 내린다.
		local outside = Vector3.new(toX - base.X, 0, toZ - base.Z).Magnitude > 18
		local floor = (if outside then 0 else top) + math.min(size.X, size.Y) * 0.35 + math.random() * 2
		local gravity, land = DebrisPool.arc(math.max(spot.Y, floor), 0, floor)
		table.insert(rig.falls, {
			from = from,
			to = CFrame.new(toX, floor, toZ) * CFrame.Angles(math.random() * 3, math.random() * 6, 1 + math.random()),
			delay = 0.22 * math.clamp((spot.Y - top) / tall, 0, 1) + (index % 3) * 0.02,
			land = math.max(0.15, land),
			gravity = gravity,
		})
		piece.part.Color = piece.color:Lerp(WHITE, 0.25)
	end
	parkAll(rig.strips)
	push(rig.pieces[HEART].part, DebrisPool.PARK) -- 가운데 빛은 터져 나오고 사라진다
	dropBox(rig)
	local count = if roomy() then 30 else 14
	for index = 1, count do
		local angle = index / count * math.pi * 2
		local size = 0.8 + math.random() * 1.9
		DebrisPool.spawn(
			base * CFrame.new(math.cos(angle) * 5, 4 + math.random() * 22, math.sin(angle) * 5),
			Vector3.new(size, size * 2.2, size),
			rig.cells[(index * 5) % #rig.cells + 1].color:Lerp(WHITE, 0.2),
			if index % 3 == 0 then NEON else GLASS,
			Vector3.new(math.cos(angle) * (18 + math.random() * 16), 14 + math.random() * 24, math.abs(math.sin(angle)) * 24 + 14)
		)
	end
end

local function rushing(): boolean
	return rushEnds > 0
end

-- 쓰러진 마차들의 그림: 그사이 쓰러진 것을 한 번에 크게 그린다.
local function boom()
	local many = felledWait
	felledAt = clock
	felledWait = 0
	local middle = felledSpot + Vector3.new(-3.5, 9, 2)
	if felledFull then
		if rushing() then
			fountain(middle, math.min(26, 14 + many * 4), 58)
		else
			coins(middle, 18, 34)
		end
		ArrowFx.burst(middle + Vector3.new(0, 0, 3), BRIGHT, 24)
		ArrowFx.shake(if rushing() then 0.5 else 0.35)
	end
	ArrowFx.dust(felledSpot + Vector3.new(-3.5, 2, 5), 10, 6)
	local horse = horses[horseTurn]
	horse.age, horse.x, horse.z = 0, felledSpot.X, felledSpot.Z
	horseTurn = horseTurn % #horses + 1
	FieldView.broke:Fire("wagon", "wagon", middle, many)
end

-- 마차가 쓰러졌다. 1초에 여러 대면 BATCH_SECONDS 마다 한 번만 그리고, 그사이 것은 세어 두었다가 얹는다.
local function wreck(rig: Rig, base: CFrame)
	local loud = clock - felledAt >= Config.BATCH_SECONDS
	shatterBody(rig, base, 0, not loud)
	dropBox(rig)
	shove = 0
	felledWait += 1
	felledSpot = base.Position
	felledFull = rig.loaded
	if loud then
		boom()
	end
end

local function fell(scene: Scene, rig: Rig, place: string, base: CFrame, point: Vector3)
	scene.shown = false
	if rig.kind == "wagon" then
		wreck(rig, base)
		return
	elseif rig.kind == "rock" then
		crumble(rig, base)
		ArrowFx.dust(base.Position + Vector3.new(0, 3, 10), 30, 11)
		ArrowFx.burst(base.Position + Vector3.new(0, 14, 8), rig.cells[1].color:Lerp(WHITE, 0.4), 40)
		ArrowFx.shake(if rig.loaded then 1 else 0.4)
	else
		dropBox(rig)
		-- 밝은 빛은 첫 칸, 가운데 칸, 끝 칸에서만 난다(1초에 세 번까지). 움직임을 줄였으면 다섯 칸이 한꺼번에 터지고 빛은 한 번이다.
		local calm = ClientState.reduced()
		for car = 1, CARS do
			local bright = if calm then car == (CARS + 1) // 2 else car % 2 == 1
			local middle = (base * CFrame.new((car - (CARS + 1) / 2) * CAR_LENGTH, 8, 0)).Position
			table.insert(bursts, {
				at = clock + (if calm then 0 else (car - 1) * CAR_GAP),
				run = function()
					shatterBody(rig, base, car, false)
					fountain(middle, 16, 52)
					if bright then
						ArrowFx.burst(middle + Vector3.new(0, 0, 6), BRIGHT, 40)
					end
					ArrowFx.dust(middle + Vector3.new(0, -5, 6), 8, 7)
					ArrowFx.shake(0.6)
				end,
			})
		end
	end
	FieldView.broke:Fire(rig.kind, place, point, #rig.cells)
end

-- 남은 체력에 맞게 조각을 떼어 낸다. 떨어진 수를 돌려준다.
local function chip(rig: Rig, base: CFrame, gone: number, point: Vector3, quiet: boolean): number
	local done = 0
	for _ = goneOf(rig) + 1, math.min(gone, #rig.cells) do
		local piece = nearest(rig, base, point)
		if not piece then
			break
		end
		breakCell(rig, piece, base, point, quiet)
		done += 1
	end
	return done
end

----------------------------------------------------------------------------------------------------
-- 밤새 밀린 줄

local function newWaiting(spot: number): Waiting
	local list: { { any } } = {
		{ Vector3.new(13, 1.2, 8), at(-3.5, 4.2, 0), FRAME, WOOD, BLOCK, false },
		{ Vector3.new(0.9, 5.4, 5.4), at(-7.6, 2.7, 4.5) * FACING, FRAME:Lerp(BLACK, 0.25), WOOD, CYLINDER, false },
		{ Vector3.new(0.9, 5.4, 5.4), at(0.6, 2.7, 4.5) * FACING, FRAME:Lerp(BLACK, 0.25), WOOD, CYLINDER, false },
		{ Vector3.new(13, 3.6, 0.8), at(-3.5, 6.6, 4), BOARD, PLANKS, BLOCK, false },
		{ Vector3.new(12.5, 6, 7), at(-3.5, 8.6, 0), GOLD, FOIL, BLOCK, true },
		{ Vector3.new(7, 5, 6), at(-3.5, 11, 0), rgb(255, 186, 40), FOIL, BLOCK, true },
		{ Vector3.new(5.6, 5, 2.6), at(5.9, 4.6, 0), COAT, PLASTIC, BLOCK, true },
		{ Vector3.new(4.4, 1.9, 1.7), at(8.1, 7.7, 0) * CFrame.Angles(0, 0, 0.75), COAT, PLASTIC, BLOCK, false },
	}
	local waiting: Waiting = { parts = {}, homes = {}, spot = spot, up = false }
	for index, item in list do
		waiting.parts[index] = newPart("Waiting", item[5], item[1], item[3], item[4], item[6])
		waiting.homes[index] = item[2]
	end
	return waiting
end

local function parkLine()
	for _, waiting in line do
		if waiting.up then
			waiting.up = false
			parkAll(waiting.parts)
		end
	end
	lineShown = false
end

-- 줄을 그 자리에 세운다. 앞이 비면 들어오는 쪽(왼쪽) 줄이 한 칸씩 밀려 온다.
local function stepLine(dt: number, train: boolean)
	if not rushing() then
		return
	end
	local over = Workspace:GetServerTimeNow() - rushEnds
	if over > RUSH_GRACE then
		FieldView.endRush()
		return
	end
	if shove < math.huge then
		shove += dt
	end
	local moving = shove < SHOVE_SECONDS * 2
	if lineShown and not moving and not train then
		return
	end
	lineShown = not train
	local area = Layout.Fields.wagon
	for index, waiting in line do
		local want = not train and index <= leftLoad - 1 -- 가운데 것 하나를 뺀 나머지
		if want then
			waiting.up = true
			local slide = if waiting.spot < 0 and not ClientState.reduced() then math.max(0, 1 - shove / SHOVE_SECONDS) else 0
			-- 부딪쳐 들썩인다. 뒤로 갈수록 늦다.
			local bumpAge = shove - SHOVE_SECONDS * (1 + 0.2 * math.abs(waiting.spot))
			local bump = if bumpAge > 0 and bumpAge < 0.12 and not ClientState.reduced() then math.sin(bumpAge / 0.12 * math.pi) else 0
			local base = CFrame.new(area.x + (waiting.spot - slide) * LINE_GAP, area.top + bump * 0.9, area.targetZ)
				* CFrame.Angles(0, 0, -bump * 0.05)
			for n, part in waiting.parts do
				push(part, base * waiting.homes[n])
			end
		elseif waiting.up then
			waiting.up = false
			parkAll(waiting.parts)
		end
	end
end

-- 밀린 마차를 부수는 시간을 연다. endsAt 은 끝나는 서버 시각.
function FieldView.rush(endsAt: number)
	rushEnds = endsAt
	shove = math.huge
	lineShown = false
	local state = ClientState.get()
	local load = state and state.profile.load
	leftLoad = if load then load.wagon else math.huge
	if #line == 0 then
		for index, spot in LINE_SPOTS do
			line[index] = newWaiting(spot)
		end
	end
end

-- 끝의 큰 한 방: 남은 줄이 한꺼번에 튄다.
function FieldView.endRush()
	if not rushing() then
		return
	end
	rushEnds = 0
	local area = Layout.Fields.wagon
	for _, waiting in line do
		if waiting.up and active == "wagon" then
			local base = CFrame.new(area.x + waiting.spot * LINE_GAP, area.top, area.targetZ)
			fountain(base.Position + Vector3.new(-3.5, 9, 2), 14, 62)
			for index = 1, 4 do
				local part = waiting.parts[index]
				Rubble.shatter(base * waiting.homes[index], part.Size, part.Color, part.Material, base.Position, AWAY, 2)
			end
			ArrowFx.burst(base.Position + Vector3.new(-3.5, 9, 6), BRIGHT, 24)
		end
	end
	parkLine()
end

----------------------------------------------------------------------------------------------------
-- 바깥에서 부르는 것

local function here(): string
	local place = Players.LocalPlayer:GetAttribute("Place")
	return if type(place) == "string" and scenes[place] then place else "castle"
end

-- 그곳에 지금 서 있는 것을 알린다. id 가 같으면 체력만 맞추고, nil 이면 치운다.
function FieldView.set(place: Types.Place, target: Types.FieldTarget?)
	local scene = scenes[place]
	if not scene then
		return
	end
	local was = scene.target
	scene.target = target
	if active ~= place then
		return -- 그곳에 갈 때 세운다
	end
	if not target then
		hide(scene)
		flush()
		return
	end
	local rig = scene.rig
	if not rig or not was or was.id ~= target.id or was.train ~= target.train or was.loaded ~= target.loaded then
		mount(scene, target)
	elseif was.bornAt ~= target.bornAt then
		scene.shown = false
		dress(rig, target)
	elseif #rig.falls == 0 then
		local base = baseOf(place, target)
		chip(rig, base, Formulas.cellsGone(target.cells, target.hp, target.maxHp), base.Position, false)
	end
	flush()
end

-- 한 번 쏜 결과를 보인다.
function FieldView.onHit(result: Types.ShotResult, point: Vector3)
	local hit = result.field
	local scene = hit and scenes[hit.place]
	if not hit or not scene then
		return
	end
	if hit.place == "wagon" then
		leftLoad = hit.load
	end
	local target, rig = scene.target, scene.rig
	if active == hit.place and target and rig and target.id == hit.id and scene.shown and #rig.falls == 0 then
		local base = baseOf(hit.place, target)
		local gone = if result.flag then #rig.cells else Formulas.cellsGone(#rig.cells, result.hp, result.maxHp)
		-- 쓰러지는 그림을 곧 모아서 보일 것이면 조각은 조용히 치운다.
		local quiet = result.flag and rig.kind == "wagon" and clock - felledAt < Config.BATCH_SECONDS
		local done = chip(rig, base, gone, point, quiet)
		scene.jolt = 1
		scene.lean = if point.X >= base.X then -1 else 1
		rig.settled = false
		Aura.mark(point, result.stage, false, base.X)
		if done > 0 and not result.flag then
			FieldView.broke:Fire("cells", hit.place, point, done)
		end
		if result.flag then
			fell(scene, rig, hit.place, base, point)
		end
	end
	if result.finale and active == hit.place then
		Rubble.strike(Rubble.FIELDS[hit.place], point, AWAY, Config.Wall.finaleCells)
		if hit.place == "wagon" and rushing() and Workspace:GetServerTimeNow() >= rushEnds then
			FieldView.endRush()
		end
	end
	FieldView.set(hit.place, hit.target)
end

-- 자동 조준이 겨눌 자리. 아직 안 나왔으면 나올 자리를 겨눈다.
function FieldView.aimPoint(place: Types.Place, spread: number): Vector3
	local area = Layout.Fields[place]
	local scene = scenes[place]
	local target = if scene then scene.target else nil
	local train = target ~= nil and target.train
	local w, h, d = Layout.fieldSize(place, train)
	local x = area.x
	if target then
		-- 나오기 전이거나 지나가고 비어 있는 동안에는 나올 자리
		local now = Workspace:GetServerTimeNow()
		local up = Layout.fieldUp(place, target, now)
		x = Layout.fieldX(place, target, if up or train then now else target.bornAt)
	end
	return Vector3.new(
		x + w * 0.3 * spread * (math.random() * 2 - 1),
		area.top + h * (0.45 + 0.25 * spread * (math.random() * 2 - 1)),
		area.targetZ + d * 0.36
	)
end

-- 그곳에 막 섰다: 발밑에서 빛이 퍼지고 시야가 잠깐 넓어졌다 돌아온다. 쏘기는 막지 않는다.
function FieldView.travel(place: Types.Place)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local color = if place == "wagon" then BRIGHT elseif place == "rock" then Theme.Gems[1] else rgb(255, 250, 230)
	ringSpot = root.Position - Vector3.new(0, 2.6, 0)
	ringAge = 0
	local disc = ring or newPart("Arrive", CYLINDER, Vector3.one, color, NEON)
	disc.Color = color
	ring = disc
	ArrowFx.burst(root.Position, color, 24)
	ArrowFx.dust(ringSpot, 8, 4)
	local camera = Workspace.CurrentCamera
	if camera and baseFov == 0 and not ClientState.reduced() then
		baseFov = camera.FieldOfView
	end
end

----------------------------------------------------------------------------------------------------
-- 매 프레임

local function stepTravel(dt: number)
	if ringAge == math.huge then
		return
	end
	ringAge += dt
	local ratio = math.min(1, ringAge / FieldView.TRAVEL_SECONDS)
	local open = 1 - (1 - ratio) * (1 - ratio)
	local disc = ring
	local camera = Workspace.CurrentCamera
	if disc then
		local wide = if ClientState.reduced() then 10 else 4 + 30 * open
		disc.Size = Vector3.new(0.15, wide, wide)
		disc.Transparency = 0.5 + 0.5 * ratio
		push(disc, if ratio < 1 then CFrame.new(ringSpot) * UPRIGHT else DebrisPool.PARK)
	end
	if camera and baseFov > 0 then
		camera.FieldOfView = baseFov + 14 * (1 - open)
	end
	if ratio >= 1 then
		ringAge = math.huge
		baseFov = 0
	end
end

local function stepFalls(rig: Rig, dt: number)
	if rig.fallAge == math.huge then
		return
	end
	local before = rig.fallAge
	rig.fallAge += dt
	for index, fall in rig.falls do
		local t = rig.fallAge - fall.delay
		if t <= 0 or before - fall.delay >= fall.land then
			continue
		end
		local part = rig.cells[index].part
		if t >= fall.land then
			push(part, fall.to)
		else
			local along = t / fall.land
			local from, to = fall.from.Position, fall.to.Position
			push(
				part,
				CFrame.new(from.X + (to.X - from.X) * along, from.Y - fall.gravity * t * t / 2, from.Z + (to.Z - from.Z) * along)
					* fall.from.Rotation:Lerp(fall.to.Rotation, along)
			)
		end
	end
end

local function placeRock(scene: Scene, rig: Rig, base: CFrame)
	local grow = math.min(1, scene.age / GROW_SECONDS)
	local sink = (1 - grow) ^ 3 * 46
	local shake = if ClientState.reduced() then 0 else scene.jolt * 0.16 * math.sin(clock * 70)
	local root = base * CFrame.new(shake, -sink, 0)
	local strip = 0
	local cracked = 0
	for index, piece in rig.pieces do
		local cf = root * piece.home
		if piece.cell and not piece.up then
			-- 금이 간 조각은 어긋나 있다. 몇 조각마다 빛나는 금이 하나씩 보인다.
			local off = (index % 3 - 1) * 0.05
			cf = cf * CFrame.new(off * 5, 0, 0.35) * CFrame.Angles(off, 0.05, off)
			cracked += 1
			if cracked % 4 == 1 and strip < #rig.strips then
				strip += 1
				local part = rig.strips[strip]
				local size = piece.part.Size
				part.Size = Vector3.new(0.28, size.Y * 0.95, 0.28)
				push(part, CFrame.new(cf.X + off * 4, cf.Y, cf.Z + size.X * 0.68) * CFrame.Angles(0, 0, 0.5 + off * 8))
			end
		end
		push(piece.part, cf)
	end
	push(rig.box, base * CFrame.new(0, rig.box.Size.Y / 2 - sink, 0))
	rig.settled = grow >= 1 and scene.jolt <= 0
end

-- 마차가 길에 내려앉는 높이. 밀린 줄에서 들어올 때는 옆에서 밀려 온다.
local function arriving(scene: Scene): CFrame
	if rushing() then
		if ClientState.reduced() then
			return CFrame.identity
		end
		return CFrame.new(-LINE_GAP * math.max(0, 1 - scene.age / SHOVE_SECONDS), 0, 0)
	end
	local left = math.max(0, 1 - scene.age / HOP_SECONDS)
	return CFrame.new(0, left * left * 7, 0)
end

local function placeCart(scene: Scene, rig: Rig, base: CFrame)
	local jolt = if ClientState.reduced() then 0 else scene.jolt -- 맞아도 들썩이지 않는다
	local train = rig.kind == "train"
	local root = base
	if not train then
		root = base * arriving(scene)
		if not ClientState.reduced() then
			root *= CFrame.new(0, math.abs(math.sin(clock * 9)) * 0.14, 0)
		end
	end
	root = root * CFrame.new(0, 0, -jolt * 0.5) * CFrame.Angles(-jolt * 0.05, 0, scene.lean * jolt * (if train then 0.004 else 0.03))
	for _, piece in rig.pieces do
		if piece.up then
			local cf = root * piece.home
			push(piece.part, if piece.rolls then cf * CFrame.Angles(0, 0, -base.X / WHEEL_ROLL) else cf)
		end
	end
	push(rig.box, base * CFrame.new(0, rig.box.Size.Y / 2, 0))
	rig.settled = train and scene.age > Layout.TRAIN_ENTER + 0.1 and jolt <= 0
end

local function stepHorses(dt: number, base: CFrame?)
	for _, horse in horses do
		if horse.age < math.huge then
			horse.age += dt
			if horse.age >= FLEE_SECONDS then
				horse.age = math.huge
				parkAll(horse.parts)
			else
				local x = horse.x + FLEE_SPEED * horse.age * (0.5 + 0.5 * math.min(1, horse.age * 2))
				-- 밀린 줄이 앞을 막고 있으면 앞쪽(+Z)으로 비켜 달아난다.
				local z = horse.z + (if rushing() then 5 * math.min(1, horse.age * 4) else 0)
				placeHorse(horse, CFrame.new(x, Layout.Fields.wagon.top, z), horse.age * 24)
			end
		end
	end
	local walking = horses[horseTurn]
	if base and walking and walking.age == math.huge then
		placeHorse(walking, base, if ClientState.reduced() or rushing() then 0 else clock * 9)
	end
end

local function leave()
	for _, scene in scenes do
		scene.shown = false
		scene.rig = nil
	end
	for _, rig in rigs do
		parkRig(rig)
	end
	for _, horse in horses do
		horse.age = math.huge
		parkAll(horse.parts)
	end
	parkLine()
	rushEnds = 0
	felledWait = 0
	table.clear(bursts)
end

function FieldView.step(dt: number)
	clock += dt
	stepTravel(dt)
	local place = here()
	if place ~= active then
		local keep = if place == "wagon" then rushEnds else 0 -- 옮겨 가는 사이에 연 것은 그대로 둔다
		leave()
		rushEnds = keep
		active = place
		local arrived = scenes[place]
		if arrived and arrived.target then
			mount(arrived, arrived.target)
		end
	end
	local scene = scenes[active]
	if not scene then
		flush()
		return
	end
	while bursts[1] and clock >= bursts[1].at do
		local burst = table.remove(bursts, 1)
		if burst then
			burst.run()
		end
	end

	local target, rig = scene.target, scene.rig
	local walking: CFrame? = nil
	if target and rig then
		stepFalls(rig, dt)
		if Layout.fieldUp(active :: Types.Place, target, Workspace:GetServerTimeNow()) then
			local base = baseOf(active, target)
			if not scene.shown then
				if #rig.falls > 0 then
					dress(rig, target) -- 폐허를 밀어내고 새 수정이 솟는다
				end
				scene.shown = true
				scene.age = 0
				rig.settled = false
				rig.box.CanQuery = true
				setGlow(rig, true)
				if not rushing() then
					ArrowFx.dust(base.Position + Vector3.new(0, 1, 6), if rig.kind == "wagon" then 6 else 18, 6)
				end
			end
			scene.age += dt
			scene.jolt = math.max(0, scene.jolt - dt * 7)
			if not rig.settled then
				if rig.kind == "rock" then
					placeRock(scene, rig, base)
				else
					placeCart(scene, rig, base)
				end
			end
			if rig.kind == "wagon" then
				walking = base * arriving(scene)
			end
		elseif scene.shown then
			-- 다 지나갔다. 부서진 그대로 잠시 뒤 다시 온다.
			hide(scene)
			if active == "wagon" then
				parkAll(horses[horseTurn].parts)
			end
		end
	end
	if active == "wagon" then
		if felledWait > 0 and clock - felledAt >= Config.BATCH_SECONDS then
			boom()
		end
		stepHorses(dt, walking)
		stepLine(dt, target ~= nil and target.train)
	end
	flush()
end

-- 지금 보이는 파트 수와 이제까지 만든 파트 수(시험과 지표용).
function FieldView.stats(): { shown: number, made: number, active: string, gone: number, waiting: number }
	local shown, made, waiting = 0, 0, 0
	for _, item in FieldView.folder():GetChildren() do
		if item:IsA("BasePart") then
			made += 1
			if item.Position.Y > DebrisPool.PARK.Position.Y + 5 and item.Transparency < 1 then
				shown += 1
			end
		end
	end
	for _, item in line do
		if item.up then
			waiting += 1
		end
	end
	local rig = scenes[active] and scenes[active].rig
	return { shown = shown, made = made, active = active, gone = if rig then goneOf(rig) else 0, waiting = waiting }
end

function FieldView.start()
	horses[1], horses[2] = newHorse(), newHorse()
	RunService.Heartbeat:Connect(FieldView.step)
end

return FieldView
