--!strict
-- 빛의 단계마다 활과 몸이 자란다: 나무 활에서 별 활까지, 화살통, 어깨, 망토, 날개, 발자국.
--   사람이 입은 아바타 옷은 건드리지 않고 그 위에 덧붙인다. 한 사람에게 더하는 파트는 PARTS 개까지다.
--   서버가 붙인 LightLevel 표시를 보고 저마다 제 화면에 그리므로 남에게도 보인다. 가까운 사람부터 몇 명만 그린다.
--   활대의 모양은 BowPose 가 이 파일의 BOWS 를 보고 바꾼다.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Theme = require(Shared:WaitForChild("Theme"))

local Aura = require(script.Parent:WaitForChild("Aura"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Look = require(script.Parent:WaitForChild("Look"))

local Gear = {}

Gear.PARTS = 14 -- 한 사람에게 더하는 파트(활 끝 장식과 발자국까지)
Gear.OTHERS = { desktop = 6, touch = 3 } -- 나 말고 몇 사람까지 그리는가

local RANGE = 130 -- 카메라에서 이보다 먼 사람은 그리지 않는다
local CHECK = 0.3
local PRINTS = 3
local SHORT_CAPE = 1.35
local PRINT_GAP = 3.2 -- 발자국 사이
local PRINT_SECONDS = 1.3
local PRINT_LOW = 2.85 -- 몸 가운데에서 땅까지
local FAR = CFrame.new(0, -60, 0)

local NEON, METAL, FOIL = Enum.Material.Neon, Enum.Material.Metal, Enum.Material.Foil
local WOOD, GLASS, CLOTH = Enum.Material.Wood, Enum.Material.Glass, Enum.Material.Fabric
local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- 활 다섯: 나무, 쇠, 금, 수정, 별. thick 은 활대의 굵기, long 은 길이(나무 활의 몇 배).
export type Bow = {
	name: string,
	thick: number,
	long: number,
	limb: Color3,
	material: Enum.Material,
	tip: Color3,
	tipMaterial: Enum.Material,
	grip: Color3,
	crest: string?, -- 양 끝의 장식
	cloth: Color3?, -- 손잡이 아래에 매단 천
}
Gear.BOWS = {
	{
		name = "나무",
		thick = 0.26,
		long = 1,
		limb = rgb(140, 96, 58),
		material = WOOD,
		tip = rgb(140, 96, 58),
		tipMaterial = WOOD,
		grip = rgb(70, 50, 36),
	},
	{
		name = "쇠",
		thick = 0.36,
		long = 1.12,
		limb = rgb(112, 124, 146),
		material = METAL,
		tip = rgb(206, 214, 230),
		tipMaterial = METAL,
		grip = rgb(120, 40, 36),
		crest = "blade",
	},
	{
		name = "금",
		thick = 0.42,
		long = 1.22,
		limb = rgb(250, 190, 54),
		material = FOIL,
		tip = rgb(255, 232, 140),
		tipMaterial = FOIL,
		grip = rgb(150, 34, 60),
		crest = "orb",
	},
	{
		name = "수정",
		thick = 0.48,
		long = 1.3,
		limb = rgb(96, 206, 255),
		material = GLASS,
		tip = rgb(214, 246, 255),
		tipMaterial = NEON,
		grip = rgb(40, 60, 130),
		crest = "shard",
	},
	{
		name = "별",
		thick = 0.54,
		long = 1.4,
		limb = rgb(112, 86, 232),
		material = NEON,
		tip = rgb(255, 240, 170),
		tipMaterial = NEON,
		grip = rgb(34, 28, 84),
		crest = "star",
	},
} :: { Bow }

-- 단계마다 몸에 붙는 것. 한 단계에 하나씩 는다.
type Worn = {
	bow: number,
	crest: string?,
	cloth: boolean?,
	quiver: boolean?,
	prints: boolean?,
	pads: number?,
	cape: number?,
	wings: number?,
	span: number?,
}
Gear.LEVELS = {
	{ bow = 1 },
	{ bow = 1, quiver = true, crest = "ember" }, -- 나무 활 끝에 불씨가 붙는다
	{ bow = 2, quiver = true, prints = true, cloth = true },
	{ bow = 2, quiver = true, prints = true, cloth = true, pads = 1.12 },
	{ bow = 3, quiver = true, prints = true, cloth = true, pads = 1.12 },
	{ bow = 3, quiver = true, prints = true, cloth = true, pads = 1.12, cape = 1.5 },
	{ bow = 4, quiver = true, prints = true, cloth = true, pads = 1.12, cape = 1.9 },
	{ bow = 4, quiver = true, prints = true, cloth = true, pads = 1.12, cape = 2.5 },
	{ bow = 5, quiver = true, prints = true, cloth = true, pads = 1.12, cape = 2.5 },
	{ bow = 5, quiver = true, prints = true, cloth = true, pads = 1.12, cape = 2.8, wings = 1, span = 2.1 },
	{ bow = 5, quiver = true, prints = true, pads = 1.12, cape = 2.8, wings = 2, span = 2.4 },
	{ bow = 5, quiver = true, prints = true, pads = 1.12, cape = 2.8, wings = 2, span = 2.4 },
} :: { Worn }

-- 단계의 색. 흰 단계(7 무지개, 10 달무리)는 덧붙는 것에 제 색이 있다.
local CLOTHS: { Color3 } = {
	rgb(150, 100, 60),
	rgb(196, 110, 44),
	rgb(206, 50, 34),
	rgb(236, 186, 40),
	rgb(70, 160, 224),
	rgb(238, 104, 164),
	rgb(150, 84, 230),
	rgb(28, 168, 124),
	rgb(40, 82, 210),
	rgb(176, 190, 236),
	rgb(112, 46, 190),
	rgb(228, 76, 36),
}

-- 단계마다의 활. 활의 모양에 그 단계의 불씨와 천을 더한 것이다.
local bows: { Bow } = {}
for level, def in Gear.LEVELS do
	local bow = table.clone(Gear.BOWS[def.bow])
	bow.crest = def.crest or bow.crest
	bow.cloth = if def.cloth then CLOTHS[level] else nil
	bows[level] = bow
end

function Gear.bow(level: number): Bow
	return bows[math.clamp(level, 1, #bows)]
end

-- 그 사람의 빛의 단계. 내 것은 오르는 연출이 끝나야 바뀐다.
function Gear.levelOf(player: Player): number
	if player == Players.LocalPlayer then
		return Aura.level()
	end
	local at = player:GetAttribute("LightLevel")
	return if type(at) == "number" then math.clamp(math.floor(at), 1, #Gear.LEVELS) else 1
end

type Moving = { weld: Weld, rest: CFrame, kind: string, side: number, hang: number }
type Print = { part: Part, age: number, at: CFrame }
type Outfit = {
	character: Model,
	torso: BasePart,
	root: BasePart,
	level: number,
	cape: boolean, -- 산 망토 무늬를 입었는가
	stand: boolean, -- 진열대를 입었는가
	size: Vector3, -- 입힐 때의 몸통 크기. 아바타의 모습이 늦게 오면 달라진다
	folder: Folder,
	moving: { Moving },
	prints: { Print },
	turn: number, -- 다음 발자국
	last: Vector3, -- 마지막 발자국을 찍은 곳
	lean: number, -- 망토가 들린 정도
	before: Vector3,
}

local outfits: { [Player]: Outfit } = {}
local clock = 0
local timer = 0

-- R15 는 UpperTorso, R6 는 Torso 다. 둘 다 없으면(아직 덜 왔으면) 기다린다.
local function torsoOf(character: Model): BasePart?
	for _, name in { "UpperTorso", "Torso" } do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			return part
		end
	end
	return nil
end

local function takeOff(player: Player)
	local outfit = outfits[player]
	if outfit then
		outfits[player] = nil
		outfit.folder:Destroy()
		for _, print in outfit.prints do
			print.part:Destroy()
		end
	end
end

local function wear(player: Player, character: Model, torso: BasePart, root: BasePart, level: number, cape: boolean, stand: boolean)
	takeOff(player)
	local def = Gear.LEVELS[level]
	local bow = Gear.bow(level)
	local cloth = CLOTHS[level]
	local glow = Theme.light(level).color
	local folder = Instance.new("Folder")
	folder.Name = "ArrowGear"
	local outfit: Outfit = {
		character = character,
		torso = torso,
		root = root,
		level = level,
		cape = cape,
		stand = stand,
		size = torso.Size,
		folder = folder,
		moving = {},
		prints = {},
		turn = 0,
		last = root.Position,
		lean = 0,
		before = root.Position,
	}
	-- 몸집이 다른 아바타에도 맞게 몸통 크기를 잰다.
	local w, h, d = torso.Size.X, torso.Size.Y, torso.Size.Z
	local unit = math.clamp(w / 2, 0.5, 1.6)

	local function put(name: string, box: Vector3, at: CFrame, color: Color3, material: Enum.Material, round: boolean?): (Part, Weld)
		local part = DebrisPool.newPart(name)
		part.Anchored = false
		part.Massless = true
		part.Size = box * unit
		part.Color = color
		part.Material = material
		if round then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = part
		end
		local weld = Instance.new("Weld")
		weld.Part0 = torso
		weld.Part1 = part
		weld.C0 = at
		weld.Parent = part
		part.CFrame = torso.CFrame * at
		part.Parent = folder
		return part, weld
	end

	local back = d / 2 -- 등의 z
	-- 망토가 아직 없는 단계에서 망토 무늬를 입으면 짧은 등받이 천을 댄다.
	local drop = def.cape or (if cape then SHORT_CAPE else nil)
	if drop then
		-- 어깨에서 늘어져 걸으면 뒤로 날린다. 아래로 갈수록 넓은 쐐기가 아니라 얇은 천 한 장이다.
		local rest = CFrame.new(0, h / 2, back + 0.14 * unit)
		local _, weld = put("Cape", Vector3.new(2 + drop * 0.08, drop, 0.14), rest, cloth, CLOTH)
		table.insert(outfit.moving, { weld = weld, rest = rest, kind = "cape", side = 0, hang = drop * unit })
	end
	-- 진열대를 입으면 화살통의 자리에 얻은 화살 셋이 뜬다.
	if def.quiver and not stand then
		-- 등에 비스듬히 멘 화살통과, 위로 나온 화살 깃
		local at = CFrame.new(0.2 * unit, h * 0.02, back + 0.5 * unit) * CFrame.Angles(0, 0, math.rad(-28))
		local tube =
			put("Quiver", Vector3.new(1.9, 0.66, 0.66), at * CFrame.Angles(0, 0, math.pi / 2), bow.limb:Lerp(BLACK, 0.25), bow.material)
		tube.Shape = Enum.PartType.Cylinder
		put("Fletching", Vector3.new(0.5, 0.6, 0.5), at * CFrame.new(0, 1.2 * unit, 0), glow, if level >= 3 then NEON else CLOTH)
	end
	local pads = def.pads
	if pads then
		for _, side in { -1, 1 } do
			put(
				"Shoulder",
				Vector3.new(1.12, 0.66, 1.25) * pads,
				CFrame.new(side * (w / 2 + 0.3 * unit), h / 2 - 0.1 * unit, 0) * CFrame.Angles(0, 0, side * -0.42),
				if level <= 7 then cloth else bow.limb:Lerp(WHITE, 0.12), -- 처음 다는 어깨는 그 단계의 색으로 또렷하게
				bow.material,
				true
			)
		end
	end
	local span = def.span or 0
	for pair = 1, def.wings or 0 do
		-- 접은 날개처럼 아래로 드리운다. 위로 펴면 보스가 그만큼 가려진다.
		for _, side in { -1, 1 } do
			local lift = if pair == 1 then -0.86 else -1.25
			local rest = CFrame.new(side * 0.35 * unit, h * (if pair == 1 then 0.3 else 0.12), back + 0.72 * unit)
				* CFrame.Angles(0, side * -0.3, side * lift)
			local long = span * (if pair == 1 then 1 else 0.9)
			local part, weld =
				put("Wing", Vector3.new(long, 0.85 - pair * 0.12, 0.16), rest, if level == 12 then rgb(255, 206, 84) else glow, NEON, true)
			part.Transparency = 0.12
			table.insert(outfit.moving, { weld = weld, rest = rest, kind = "wing", side = side, hang = long * unit })
		end
	end
	if def.prints then
		-- 파트를 다 쓴 단계(날개)에서는 진열대의 화살 셋이 화살통 둘과 발자국 하나의 몫을 쓴다.
		for index = 1, if stand and def.wings then PRINTS - 1 else PRINTS do
			local part = DebrisPool.newPart("Footprint")
			part.Size = Vector3.new(0.85, 0.1, 1.5) * unit
			part.Color = if level == 7 then Theme.Rainbow[index * 2 - 1] else glow
			part.Material = NEON
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = part
			part.Parent = Aura.folder()
			outfit.prints[index] = { part = part, age = math.huge, at = FAR }
		end
	end
	folder.Parent = character
	outfits[player] = outfit
end

-- 흔들리는 것을 지금 자리에 놓는다. 움직임을 줄인 사람에게는 가만히 늘어져 있다.
local function sway(outfit: Outfit, still: boolean)
	local time = if still then 0 else clock
	for _, item in outfit.moving do
		if item.kind == "cape" then
			local lift = 0.1 + outfit.lean * 0.75 + (if still then 0 else 0.05 * math.sin(time * 2.1))
			item.weld.C0 = item.rest * CFrame.Angles(-lift, 0, 0) * CFrame.new(0, -item.hang / 2, 0)
		else
			local flap = if still then 0 else 0.05 * math.sin(time * 2.6)
			item.weld.C0 = item.rest * CFrame.Angles(0, 0, item.side * flap) * CFrame.new(item.side * item.hang / 2, 0, 0)
		end
	end
end

local function stepPrints(outfit: Outfit, dt: number)
	local count = #outfit.prints
	if count == 0 then
		return
	end
	local here = outfit.root.Position
	local way = Vector3.new(here.X - outfit.last.X, 0, here.Z - outfit.last.Z)
	if way.Magnitude > 20 then
		outfit.last = here -- 다른 곳으로 옮겨졌다
	elseif way.Magnitude > PRINT_GAP then
		outfit.last = here
		-- 뛰어오른 동안에는 찍지 않는다. 땅은 어디서나 y 0 언저리다.
		if here.Y < PRINT_LOW + 1.4 then
			outfit.turn = outfit.turn % count + 1
			local print = outfit.prints[outfit.turn]
			local side = if outfit.turn % 2 == 0 then 0.5 else -0.5
			print.age = 0
			print.at = CFrame.lookAt(here, here + way) * CFrame.new(side, 0, 0.6)
			print.at = CFrame.new(print.at.X, 0.42, print.at.Z) * print.at.Rotation
			print.part.CFrame = print.at
		end
	end
	for _, print in outfit.prints do
		if print.age < math.huge then
			print.age += dt
			if print.age >= PRINT_SECONDS then
				print.age = math.huge
				print.part.CFrame = FAR
			else
				print.part.Transparency = 0.15 + 0.85 * (print.age / PRINT_SECONDS)
			end
		end
	end
end

-- 나와 가까운 몇 사람을 고르고, 단계나 몸이 바뀌었으면 새로 입힌다.
local function choose()
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	local list: { { player: Player, gap: number } } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local gap = if player == Players.LocalPlayer then -1 else (root.Position - eye).Magnitude
			if gap < RANGE then
				table.insert(list, { player = player, gap = gap })
			end
		end
	end
	table.sort(list, function(a, b): boolean
		return a.gap < b.gap
	end)
	local most = 1 + (if InputMode.get() == "touch" then Gear.OTHERS.touch else Gear.OTHERS.desktop)
	local chosen: { [Player]: boolean } = {}
	for index = 1, math.min(#list, most) do
		local player = list[index].player
		chosen[player] = true
		local character = player.Character :: Model
		local torso = torsoOf(character)
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart
		local outfit = outfits[player]
		local level = Gear.levelOf(player)
		local cape, stand = Look.of(player, "cape") ~= "", Look.of(player, "stand") ~= ""
		if not torso then
			continue
		end
		if
			not outfit
			or outfit.level ~= level
			or outfit.cape ~= cape
			or outfit.stand ~= stand
			or outfit.character ~= character
			or outfit.torso ~= torso
			or (outfit.size - torso.Size).Magnitude > 0.01
			or outfit.folder.Parent ~= character
		then
			wear(player, character, torso, root, level, cape, stand)
		end
	end
	for player in outfits do
		if not chosen[player] then
			takeOff(player)
		end
	end
end

function Gear.step(dt: number)
	clock += dt
	timer -= dt
	if timer <= 0 then
		timer = CHECK
		choose()
	end
	local still = ClientState.reduced()
	for _, outfit in outfits do
		local now = outfit.root.Position
		local speed = Vector3.new(now.X - outfit.before.X, 0, now.Z - outfit.before.Z).Magnitude / math.max(dt, 1e-3)
		outfit.before = now
		local want = if still then 0 else math.clamp(speed / 20, 0, 1)
		outfit.lean += (want - outfit.lean) * math.min(1, dt * 5)
		sway(outfit, still)
		stepPrints(outfit, dt)
	end
end

-- 그 사람에게 지금 붙인 파트 수(시험용). 활 끝 장식은 BowPose 가 센다.
function Gear.count(player: Player): number
	local outfit = outfits[player]
	return if outfit then #outfit.folder:GetChildren() + #outfit.prints else 0
end

function Gear.start()
	RunService.RenderStepped:Connect(Gear.step)
	Players.PlayerRemoving:Connect(takeOff)
end

return Gear
