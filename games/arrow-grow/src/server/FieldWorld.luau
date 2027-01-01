--!strict
-- 마차 길과 채석장의 섬을 만든다. 성이 있는 섬의 서쪽에 따로 떨어져 있고, 단추로만 오간다.
-- 마차와 수정은 사람마다 다르므로 여기서 만들지 않는다. 각자 화면(FieldView)에서 그린다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Layout = require(Shared:WaitForChild("Layout"))
local Theme = require(Shared:WaitForChild("Theme"))

local FieldWorld = {}

local NEON, PLASTIC = Enum.Material.Neon, Enum.Material.SmoothPlastic

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function block(
	parent: Instance,
	name: string,
	cx: number,
	cy: number,
	cz: number,
	sx: number,
	sy: number,
	sz: number,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = Vector3.new(sx, sy, sz)
	part.Position = Vector3.new(cx, cy, cz)
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanTouch = false
	part.Parent = parent
	return part
end

local function ball(
	parent: Instance,
	name: string,
	cx: number,
	cy: number,
	cz: number,
	diameter: number,
	color: Color3,
	material: Enum.Material
): Part
	local part = block(parent, name, cx, cy, cz, diameter, diameter, diameter, color, material)
	part.Shape = Enum.PartType.Ball
	return part
end

local function egg(
	parent: Instance,
	name: string,
	x: number,
	y: number,
	z: number,
	sx: number,
	sy: number,
	sz: number,
	color: Color3,
	material: Enum.Material
): Part
	local part = block(parent, name, x, y, z, sx, sy, sz, color, material)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

local function post(
	parent: Instance,
	name: string,
	x: number,
	y: number,
	z: number,
	diameter: number,
	height: number,
	color: Color3,
	material: Enum.Material
): Part
	local part = block(parent, name, x, y, z, height, diameter, diameter, color, material)
	part.Shape = Enum.PartType.Cylinder
	part.CFrame = CFrame.new(x, y, z) * CFrame.Angles(0, 0, math.pi / 2)
	return part
end

local function tilt(part: Part, degrees: number): Part
	part.CFrame *= CFrame.Angles(0, 0, -math.rad(degrees))
	return part
end

local function folder(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function label(parent: Instance, text: string, y: number, height: number, color: Color3, font: Enum.Font): TextLabel
	local item = Instance.new("TextLabel")
	item.BackgroundTransparency = 1
	item.Position = UDim2.fromScale(0.04, y)
	item.Size = UDim2.fromScale(0.92, height)
	item.Font = font
	item.Text = text
	item.TextColor3 = color
	item.TextScaled = true
	item.TextStrokeTransparency = 0.6
	item.Parent = parent
	return item
end

local GOLDEN = rgb(255, 206, 74)

-- 섬 하나의 땅, 물, 보이지 않는 벽, 울타리. front 는 사람이 더 못 가는 앞쪽 z.
local function buildIsland(
	parent: Instance,
	area: Layout.FieldArea,
	top: Color3,
	topMaterial: Enum.Material,
	cliff: Color3,
	front: number,
	wood: Color3
)
	local midZ = (area.minZ + area.maxZ) / 2
	local width, depth = area.maxX - area.minX, area.maxZ - area.minZ
	block(parent, "Land", area.x, -1.5, midZ, width, 3, depth, top, topMaterial)
	block(parent, "Cliff", area.x, -9.5, midZ, width - 6, 13, depth - 6, cliff, Enum.Material.Slate)

	local function barrier(cx: number, cz: number, sx: number, sz: number)
		local wall = block(parent, "Barrier", cx, 40, cz, sx, 96, sz, rgb(255, 255, 255), PLASTIC)
		wall.Transparency = 1
		wall.CanQuery = false
		wall.CastShadow = false
	end
	barrier(area.x, area.maxZ - 1, width, 2)
	barrier(area.x, front, width, 2)
	barrier(area.minX + 1, midZ, 2, depth)
	barrier(area.maxX - 1, midZ, 2, depth)

	-- 울타리: 기둥과 두 줄의 가로대
	local sideZ, sideDepth = (front + area.maxZ) / 2, area.maxZ - front
	local function rail(cx: number, cz: number, sx: number, sz: number)
		for _, y in { 1.6, 3.2 } do
			block(parent, "FenceRail", cx, y, cz, sx, 0.5, sz, wood, Enum.Material.Wood)
		end
	end
	rail(area.minX + 3, sideZ, 0.4, sideDepth)
	rail(area.maxX - 3, sideZ, 0.4, sideDepth)
	rail(area.x, area.maxZ - 3, width - 6, 0.4)
	for step = 0, 5 do
		for _, x in { area.minX + 3, area.maxX - 3 } do
			block(parent, "FencePost", x, 2, front + 2 + (sideDepth - 5) * step / 5, 1, 4, 1, wood, Enum.Material.Wood)
		end
		if step > 0 and step < 5 then
			block(parent, "FencePost", area.minX + 3 + (width - 6) * step / 5, 2, area.maxZ - 3, 1, 4, 1, wood, Enum.Material.Wood)
		end
	end
end

-- 선로: 침목과 두 줄의 쇠
local function buildRails(parent: Instance, x: number, y: number, z: number, half: number, gauge: number, wood: Color3)
	local count = math.floor(half * 2 / 4)
	for n = 0, count do
		block(parent, "Sleeper", x - half + n * 4, y + 0.15, z, 1.6, 0.3, gauge + 4, wood, Enum.Material.Wood)
	end
	for _, side in { -1, 1 } do
		block(parent, "Rail", x, y + 0.5, z + side * gauge / 2, half * 2, 0.5, 0.6, rgb(168, 160, 150), Enum.Material.Metal)
	end
end

-- 길 양쪽 끝의 바위산. 길은 그 안의 굴로 들어간다. inner 는 굴 입구까지의 거리.
local function buildBluffs(parent: Instance, area: Layout.FieldArea, inner: number, color: Color3, rng: Random)
	for _, side in { -1, 1 } do
		local edge = area.x + side * inner
		local outer = if side < 0 then area.minX + 2 else area.maxX - 2
		local width, middle = math.abs(outer - edge), (outer + edge) / 2
		local z, top = area.targetZ, area.top
		block(parent, "Bluff", middle, 15 + top / 2, z + 1, width, 30 + top, 24, color, Enum.Material.Sandstone)
		block(
			parent,
			"Bluff",
			middle + side * 3,
			35 + top,
			z - 4,
			width * 0.8,
			14,
			18,
			color:Lerp(rgb(255, 224, 176), 0.25),
			Enum.Material.Sandstone
		)
		block(
			parent,
			"Bluff",
			middle - side * 2,
			22 + top,
			z + 15,
			width * 0.6,
			7,
			8,
			color:Lerp(rgb(0, 0, 0), 0.12),
			Enum.Material.Sandstone
		)
		-- 굴 입구: 검은 구멍과 나무 문틀
		block(parent, "TunnelMouth", edge - side * 0.2, 9 + top, z, 0.8, 18, 15, rgb(28, 20, 18), PLASTIC)
		for _, end_ in { -1, 1 } do
			block(parent, "TunnelPost", edge - side * 1, 9.5 + top, z + end_ * 8.2, 2.4, 19, 2, rgb(122, 84, 52), Enum.Material.Wood)
		end
		block(parent, "TunnelBeam", edge - side * 1, 19.6 + top, z, 2.8, 2.4, 20, rgb(140, 98, 60), Enum.Material.Wood)
		local lamp = ball(parent, "Lamp", edge - side * 2.8, 17 + top, z + 9.4, 1.8, rgb(255, 214, 120), NEON)
		lamp.CastShadow = false
		for _ = 1, 3 do
			local size = rng:NextNumber(3, 7)
			ball(
				parent,
				"Boulder",
				edge + side * rng:NextNumber(4, width - 6),
				size * 0.3,
				z + rng:NextNumber(17, 24),
				size,
				color,
				Enum.Material.Sandstone
			)
		end
	end
end

local function buildRockWall(parent: Instance, x: number, z: number, width: number, height: number, color: Color3, material: Enum.Material)
	block(parent, "RockWall", x, height / 2, z, width, height, 8, color, material)
end

local function signBoard(parent: Instance, x: number, z: number, title: string, line: string, color: Color3)
	block(parent, "SignPost", x, 4, z, 1, 8, 1, rgb(110, 80, 52), Enum.Material.Wood)
	local face = block(parent, "SignFace", x, 9, z + 0.3, 15, 6, 0.8, rgb(66, 46, 34), Enum.Material.WoodPlanks)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back -- 사람이 서는 남쪽(+Z)
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.Parent = face
	label(gui, title, 0.08, 0.5, color, Enum.Font.GothamBlack)
	label(gui, line, 0.62, 0.28, rgb(255, 255, 255), Enum.Font.GothamBold)
end

-- 금화 더미
local function coinPile(parent: Instance, x: number, z: number, size: number)
	egg(parent, "CoinPile", x, size * 0.12, z, size * 1.5, size * 0.75, size * 1.3, GOLDEN, Enum.Material.Foil)
	-- 매끈한 금 덩어리로 보이지 않게 비스듬히 꽂힌 동전과 금괴를 얹는다.
	for n = 1, 4 do
		local angle = n * 2.1
		local out = if n % 2 == 0 then 0.2 else 0.46
		local y = size * (0.12 + 0.375 * math.sqrt(1 - (out / 0.75) ^ 2))
		local spot = Vector3.new(x + math.cos(angle) * size * out, y, z + math.sin(angle) * size * out * 0.86)
		local part = block(
			parent,
			"PileCoin",
			spot.X,
			spot.Y,
			spot.Z,
			size * (if n % 3 == 0 then 0.42 else 0.09),
			size * (if n % 3 == 0 then 0.14 else 0.3),
			size * (if n % 3 == 0 then 0.18 else 0.3),
			if n % 2 == 0 then rgb(255, 232, 130) else rgb(232, 164, 30),
			Enum.Material.Foil
		)
		if n % 3 ~= 0 then
			part.Shape = Enum.PartType.Cylinder
		end
		part.CFrame *= CFrame.Angles(0.3, angle, 0.5)
		part.CanCollide = false
		part.CanQuery = false
	end
	for n = 1, 4 do
		local angle = n * 1.7
		local coin = post(
			parent,
			"Coin",
			x + math.cos(angle) * size * 0.8,
			0.25,
			z + math.sin(angle) * size * 0.7,
			size * 0.34,
			0.4,
			rgb(255, 222, 110),
			Enum.Material.Foil
		)
		coin.CanCollide = false
	end
end

-- 바닥에 놓인 작은 것. 걸을 때 걸리지 않는다.
local function loose(part: Part): Part
	part.CanCollide = false
	part.CanQuery = false
	return part
end

-- 마차 길의 앞마당: 바퀴 자국, 쏟아진 동전과 금 조각, 돌, 빠진 바퀴
local function strewGold(parent: Instance, area: Layout.FieldArea, rng: Random)
	local rut = rgb(190, 148, 90)
	for _, line in { { -13, 12, 0.5 }, { -6, 12, 0.5 }, { 15, 6, -0.35 }, { 22, 6, -0.35 } } do
		local part = loose(block(parent, "Rut", area.x + line[1], 0.03, line[2], 1.3, 0.12, 58, rut, Enum.Material.Ground))
		part.CFrame *= CFrame.Angles(0, line[3], 0)
		part.CastShadow = false
	end
	for n = 1, 14 do
		-- 언덕 아래에 많고, 나에게 올수록 드문드문하다.
		local near = (n / 14) ^ 2
		local size = rng:NextNumber(0.8, 1.3) * (1 - near * 0.35)
		loose(
			post(
				parent,
				"FallenCoin",
				area.x + (if n % 2 == 0 then 1 else -1) * rng:NextNumber(4, 22),
				0.14,
				area.targetZ + 13 + near * 26 + rng:NextNumber(0, 3),
				size,
				0.24,
				if n % 3 == 0 then rgb(255, 232, 130) else GOLDEN,
				Enum.Material.Foil
			)
		)
	end
	for _, spot in { { -15, 16, 2.6 }, { -18, 19, 1.7 }, { 11, 15, 2.1 }, { 17, 24, 1.6 }, { -9, 27, 1.5 } } do
		local nugget = loose(
			block(
				parent,
				"Nugget",
				area.x + spot[1],
				spot[3] * 0.3,
				area.targetZ + spot[2],
				spot[3] * 1.3,
				spot[3],
				spot[3],
				GOLDEN,
				Enum.Material.Foil
			)
		)
		nugget.CFrame *= CFrame.Angles(0.5, spot[1], 0.4)
	end
	for _, spot in { { -30, 30, 4 }, { -33, 33, 2.6 }, { 27, 31, 3.2 }, { 8, 21, 1.6 }, { -20, 41, 2.2 } } do
		local stone = egg(
			parent,
			"Stone",
			area.x + spot[1],
			spot[3] * 0.25,
			area.targetZ + spot[2],
			spot[3] * 1.5,
			spot[3],
			spot[3] * 1.2,
			rgb(196, 142, 98),
			Enum.Material.Sandstone
		)
		loose(stone)
	end
	-- 언덕에 기대 놓은 빠진 바퀴와 부러진 널빤지
	local wheel = block(parent, "LostWheel", area.x - 12, 2.5, area.targetZ + 11.4, 0.9, 5.4, 5.4, rgb(96, 58, 36), Enum.Material.Wood)
	wheel.Shape = Enum.PartType.Cylinder
	wheel.CFrame *= CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(0, 0, 0.25)
	local hub = block(parent, "LostWheel", area.x - 12, 2.5, area.targetZ + 11.9, 1, 1.5, 1.5, GOLDEN, Enum.Material.Foil)
	hub.Shape = Enum.PartType.Cylinder
	hub.CFrame *= CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(0, 0, 0.25)
	local plank =
		loose(block(parent, "Plank", area.x + 18, 0.3, area.targetZ + 17, 6, 0.4, 1.3, rgb(168, 110, 62), Enum.Material.WoodPlanks))
	plank.CFrame *= CFrame.Angles(0, 0.6, 0)
end

-- 채석장의 앞마당: 받침으로 이어지는 작은 선로와 수정을 실은 광차, 수정 조각, 돌
local function strewShards(parent: Instance, area: Layout.FieldArea, rng: Random)
	local track = CFrame.new(area.x - 19, 0, area.targetZ + 37) * CFrame.Angles(0, 0.32, 0)
	local function onTrack(part: Part, cf: CFrame): Part
		part.CFrame = track * cf
		return loose(part)
	end
	for n = -3, 3 do
		onTrack(block(parent, "Sleeper", 0, 0, 0, 5.4, 0.25, 1.1, rgb(96, 74, 66), Enum.Material.Wood), CFrame.new(0, 0.1, n * 4.6))
	end
	for _, side in { -1, 1 } do
		onTrack(block(parent, "Rail", 0, 0, 0, 0.4, 0.4, 32, rgb(150, 152, 170), Enum.Material.Metal), CFrame.new(side * 1.7, 0.4, 0))
	end
	-- 광차
	local iron = rgb(92, 92, 112)
	onTrack(block(parent, "CartBody", 0, 0, 0, 4.4, 2.8, 5.8, iron, Enum.Material.Metal), CFrame.new(0, 2.8, 3))
	onTrack(block(parent, "CartRim", 0, 0, 0, 5, 0.6, 6.4, rgb(214, 156, 84), Enum.Material.Metal), CFrame.new(0, 4.3, 3))
	for _, z in { 1.1, 4.9 } do
		local wheels =
			onTrack(block(parent, "CartWheel", 0, 0, 0, 4.4, 1.7, 1.7, rgb(50, 50, 62), Enum.Material.Metal), CFrame.new(0, 1.1, z))
		wheels.Shape = Enum.PartType.Cylinder
	end
	for n = 1, 3 do
		onTrack(
			block(parent, "CartGem", 0, 0, 0, 1.6, 3.4 - n * 0.3, 1.6, Theme.Gems[n], if n == 2 then NEON else Enum.Material.Glass),
			CFrame.new((n - 2) * 1.1, 5, 1.4 + n * 0.9) * CFrame.Angles(0.3 * (n - 2), n, 0.35 * (2 - n))
		)
	end
	-- 받침에서 내 쪽으로 갈라져 나온 금. 틈으로 수정 빛이 비친다.
	local crack = { { 9, 19 }, { 11, 25 }, { 7.5, 30 }, { 10, 36 }, { 8, 41 } }
	for n = 1, #crack - 1 do
		local from = Vector3.new(area.x + crack[n][1], 0.03, area.targetZ + crack[n][2])
		local to = Vector3.new(area.x + crack[n + 1][1], 0.03, area.targetZ + crack[n + 1][2])
		local long = (to - from).Magnitude
		local part = loose(block(parent, "Vein", 0, 0, 0, 0.95 - n * 0.18, 0.12, long + 0.3, Theme.Gems[2], NEON))
		part.CFrame = CFrame.lookAt((from + to) / 2, to)
		part.CastShadow = false
	end
	-- 튀어 나온 수정 조각
	for n = 1, 13 do
		local size = rng:NextNumber(0.7, 1.7)
		local angle = rng:NextNumber(-1.25, 1.25)
		local far = 23 + 20 * (n / 13) ^ 1.6
		local color = Theme.Gems[n % 3 + 1]
		local shard = loose(
			block(
				parent,
				"Splinter",
				area.x + math.sin(angle) * far,
				size * 0.35,
				area.targetZ + math.cos(angle) * far,
				size * 0.7,
				size * 1.9,
				size * 0.7,
				color,
				if n % 3 == 0 then NEON else Enum.Material.Glass
			)
		)
		shard.CFrame *= CFrame.Angles(1.2 + angle * 0.3, n, 0.3)
	end
	for _, spot in { { 20, 27, 3.4 }, { 24, 31, 2.2 }, { 11, 38, 1.8 }, { -8, 30, 1.5 }, { 27, 44, 4 } } do
		loose(
			egg(
				parent,
				"Stone",
				area.x + spot[1],
				spot[3] * 0.25,
				area.targetZ + spot[2],
				spot[3] * 1.5,
				spot[3],
				spot[3] * 1.2,
				rgb(124, 116, 158),
				Enum.Material.Slate
			)
		)
	end
end

-- 부서진 채 버려진 마차 한 대: 기운 짐칸, 바퀴, 쏟아진 금.
local function wreck(parent: Instance, x: number, z: number, turn: number, lean: number)
	local wood, dark = rgb(158, 100, 56), rgb(92, 56, 36)
	local base = CFrame.new(x, 1.9, z) * CFrame.Angles(0, turn, 0) * CFrame.Angles(0, 0, lean)
	local function put(name: string, at: CFrame, size: Vector3, color: Color3, material: Enum.Material): Part
		local part = loose(block(parent, name, 0, 0, 0, size.X, size.Y, size.Z, color, material))
		part.CFrame = base * at
		return part
	end
	put("WreckBed", CFrame.new(0, 0, 0), Vector3.new(8, 0.6, 4.6), dark, Enum.Material.Wood)
	put("WreckSide", CFrame.new(0, 1.3, -2.1), Vector3.new(8, 2, 0.4), wood, Enum.Material.WoodPlanks)
	put("WreckSide", CFrame.new(-0.9, 1.1, 2.1), Vector3.new(6, 1.5, 0.4), wood, Enum.Material.WoodPlanks)
	put("WreckEnd", CFrame.new(-3.9, 1.3, 0), Vector3.new(0.4, 2, 4.4), wood, Enum.Material.WoodPlanks)
	for _, spot in { { -2.4, 2.7 }, { 2.4, -2.7 } } do
		local wheel = put(
			"WreckWheel",
			CFrame.new(spot[1], -0.1, spot[2]) * CFrame.Angles(0, math.pi / 2, 0),
			Vector3.new(0.6, 3.6, 3.6),
			dark,
			Enum.Material.Wood
		)
		wheel.Shape = Enum.PartType.Cylinder
	end
	local pile = loose(egg(parent, "WreckGold", 0, 0, 0, 5, 2.4, 3.6, GOLDEN, Enum.Material.Foil))
	pile.CFrame = base * CFrame.new(1, 0.9, 0)
	put(
		"WreckBar",
		CFrame.new(1.4, 2, 0.5) * CFrame.Angles(0.3, 0.5, 0.2),
		Vector3.new(1.9, 0.8, 0.9),
		rgb(255, 232, 130),
		Enum.Material.Foil
	)
	put("WreckBar", CFrame.new(4.8, 0.2, 1.3) * CFrame.Angles(0.1, 1.1, -lean), Vector3.new(1.9, 0.8, 0.9), GOLDEN, Enum.Material.Foil)
end

-- 길가에 쌓아 둔 짐: 자루 둘, 통 하나, 금이 든 궤
local function cargo(parent: Instance, x: number, z: number, flip: number)
	local sack = rgb(220, 196, 150)
	loose(egg(parent, "Sack", x, 1.3, z, 3, 3, 2.8, sack, Enum.Material.Fabric))
	loose(egg(parent, "Sack", x + flip * 2.5, 1.1, z + 0.8, 2.8, 2.5, 2.6, sack:Lerp(rgb(120, 80, 50), 0.2), Enum.Material.Fabric))
	loose(post(parent, "Barrel", x - flip * 3, 1.9, z - 0.6, 2.9, 3.8, rgb(134, 84, 50), Enum.Material.WoodPlanks))
	loose(post(parent, "BarrelBand", x - flip * 3, 1.9, z - 0.6, 3.05, 0.5, rgb(74, 74, 84), Enum.Material.Metal))
	local chest = loose(block(parent, "Chest", x + flip * 0.4, 1, z + 3, 3.6, 2, 2.4, rgb(150, 60, 44), Enum.Material.WoodPlanks))
	chest.CFrame *= CFrame.Angles(0, flip * 0.4, 0)
	local gold = loose(egg(parent, "ChestGold", x + flip * 0.4, 2, z + 3, 3, 1.5, 1.9, GOLDEN, Enum.Material.Foil))
	gold.CFrame *= CFrame.Angles(0, flip * 0.4, 0)
end

local function buildWagonRoad(world: Instance)
	local area = Layout.Fields.wagon
	local parent = folder(world, "Field_wagon")
	local rng = Random.new(33)
	local wood = rgb(126, 88, 54)
	local clay = rgb(206, 138, 82)
	buildIsland(parent, area, rgb(226, 190, 122), Enum.Material.Sand, rgb(176, 112, 70), area.targetZ + 12, wood)
	-- 선로는 언덕 위를 지난다. 앞은 두 층으로 깎여 내려온다.
	local top = area.top
	block(parent, "Bank", area.x, top / 2, area.targetZ - 4.5, 94, top, 24, clay, Enum.Material.Sandstone)
	block(parent, "BankStep", area.x, top / 4, area.targetZ + 9, 94, top / 2, 3, clay:Lerp(rgb(110, 64, 44), 0.25), Enum.Material.Sandstone)
	block(parent, "Track", area.x, top + 0.02, area.targetZ - 1, 92, 0.2, 17, rgb(176, 132, 84), Enum.Material.Ground)
	buildRails(parent, area.x, top, area.targetZ, 46, 9, rgb(110, 76, 48))
	buildRockWall(parent, area.x, area.targetZ - 20, 104, 42, clay, Enum.Material.Sandstone)
	for step = -2, 2 do
		-- 벽 뒤로 층층이 물러나는 붉은 바위산
		local tall = 52 + ((step * 7) % 5) * 5
		block(
			parent,
			"Mesa",
			area.x + step * 29,
			tall / 2,
			area.minZ + 20,
			27,
			tall,
			22,
			clay:Lerp(rgb(150, 78, 60), 0.4),
			Enum.Material.Sandstone
		)
		block(parent, "MesaTop", area.x + step * 29, tall + 2, area.minZ + 20, 23, 4, 18, rgb(240, 198, 136), Enum.Material.Sandstone)
	end
	buildBluffs(parent, area, 46, clay, rng)
	signBoard(parent, area.x - 34, area.targetZ + 15, "마차 길", "골드가 쏟아지는 곳", GOLDEN)
	coinPile(parent, area.x + 30, area.targetZ + 17, 6)
	coinPile(parent, area.x + 39, area.targetZ + 21, 4)
	coinPile(parent, area.x - 22, area.targetZ + 16, 3.5)
	strewGold(parent, area, rng)
	-- 짐과 부서진 마차는 길의 양옆에만 둔다. 쏘는 선 위에는 아무것도 없다.
	wreck(parent, area.x - 29, area.targetZ + 20, 0.5, -0.24)
	wreck(parent, area.x + 27, area.targetZ + 25, -0.7, 0.2)
	cargo(parent, area.x - 23, area.targetZ + 33, 1)
	cargo(parent, area.x + 18, area.targetZ + 15, -1)
	-- 궤짝, 통, 선인장
	for _, spot in { { 52, 2 }, { 58, 6 }, { -54, 4 }, { -60, 0 }, { 56, 30 } } do
		block(parent, "Crate", area.x + spot[1], 2.2, spot[2], 4.4, 4.4, 4.4, rgb(168, 118, 70), Enum.Material.WoodPlanks)
		block(parent, "CrateBand", area.x + spot[1], 2.2, spot[2], 4.6, 0.8, 4.6, rgb(104, 70, 44), Enum.Material.Wood)
	end
	for _ = 1, 9 do
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local x, z = area.x + side * rng:NextNumber(36, 66), rng:NextNumber(12, 42)
		local tall = rng:NextNumber(6, 11)
		local green = rgb(96, 156, 84)
		post(parent, "Cactus", x, tall / 2, z, 2, tall, green, PLASTIC)
		ball(parent, "Cactus", x, tall, z, 2, green, PLASTIC)
		post(parent, "Cactus", x + side * 2, tall * 0.62, z, 1.4, tall * 0.4, green, PLASTIC)
	end
end

local function buildQuarry(world: Instance)
	local area = Layout.Fields.rock
	local parent = folder(world, "Field_rock")
	local rng = Random.new(77)
	local wood = rgb(104, 82, 78)
	local stone = rgb(104, 98, 138)
	buildIsland(parent, area, rgb(112, 110, 142), Enum.Material.Slate, rgb(70, 64, 98), area.targetZ + 22, wood)
	buildRockWall(parent, area.x, area.targetZ - 22, 132, 58, stone, Enum.Material.Slate)
	for step = -3, 3 do
		local tall = 68 + ((step * 5) % 7) * 5
		block(
			parent,
			"Ridge",
			area.x + step * 20,
			tall / 2,
			area.minZ + 13,
			20,
			tall,
			18,
			stone:Lerp(rgb(40, 34, 74), 0.45),
			Enum.Material.Slate
		)
	end
	-- 수정이 올라선 둥근 받침
	local top = area.top
	post(parent, "DaisStep", area.x, top / 4, area.targetZ, 41, top / 2, rgb(66, 60, 98), Enum.Material.Basalt)
	post(parent, "Dais", area.x, top / 2, area.targetZ, 37, top, rgb(86, 80, 124), Enum.Material.Basalt)
	post(parent, "DaisGlow", area.x, top + 0.1, area.targetZ, 33, 0.3, rgb(112, 150, 230), NEON).Transparency = 0.55
	-- 양옆의 바위와 작은 수정
	for _, side in { -1, 1 } do
		for n = 1, 4 do
			local size = rng:NextNumber(13, 20)
			egg(
				parent,
				"Boulder",
				area.x + side * (40 + n * 6),
				size * 0.28,
				area.targetZ + 12 - n * 9,
				size * 1.3,
				size,
				size,
				stone:Lerp(rgb(150, 142, 190), rng:NextNumber() * 0.4),
				Enum.Material.Slate
			)
		end
		for n = 1, 7 do
			local x, z = area.x + side * rng:NextNumber(30, 64), rng:NextNumber(area.targetZ - 6, 30)
			local tall = rng:NextNumber(3, 9)
			local color = Theme.Gems[(n + (if side > 0 then 2 else 0)) % #Theme.Gems + 1]
			for bend = -1, 1 do
				local shard = block(
					parent,
					"Shard",
					x + bend * 1.3,
					tall * (0.4 - 0.12 * math.abs(bend)),
					z + bend * 0.6,
					1.3,
					tall * (1 - 0.3 * math.abs(bend)),
					1.3,
					color,
					if bend == 0 then NEON else Enum.Material.Glass
				)
				shard.CFrame *= CFrame.Angles(0, 0.6, -bend * 0.38)
				shard.CanCollide = false
			end
		end
		-- 등불 기둥과 나무 발판
		local lampX = area.x + side * 27
		block(parent, "LampPost", lampX, 5, area.targetZ + 20, 0.9, 10, 0.9, wood, Enum.Material.Wood)
		block(parent, "LampArm", lampX - side * 1.4, 9.6, area.targetZ + 20, 3.6, 0.6, 0.6, wood, Enum.Material.Wood)
		local lamp = ball(parent, "Lamp", lampX - side * 2.8, 8.4, area.targetZ + 20, 2, rgb(255, 200, 110), NEON)
		lamp.CastShadow = false
		local light = Instance.new("PointLight")
		light.Color = rgb(255, 196, 110)
		light.Range = 26
		light.Brightness = 1.4
		light.Parent = lamp
		for level = 0, 2 do
			block(
				parent,
				"Scaffold",
				area.x + side * 55,
				8 + level * 11,
				area.targetZ - 12,
				18,
				0.8,
				7,
				rgb(140, 104, 76),
				Enum.Material.WoodPlanks
			)
			block(parent, "ScaffoldPost", area.x + side * (47 + 16 * (level % 2)), 16, area.targetZ - 9, 1, 32, 1, wood, Enum.Material.Wood)
		end
	end
	signBoard(parent, area.x - 42, area.targetZ + 20, "채석장", "수정이 무너지는 곳", rgb(150, 226, 255))
	strewShards(parent, area, rng)
	-- 곡괭이 꽂힌 돌무더기
	local pick = block(parent, "PickHandle", area.x + 36, 4, area.targetZ + 24, 0.7, 7, 0.7, wood, Enum.Material.Wood)
	tilt(pick, 24)
	tilt(block(parent, "PickHead", area.x + 37.4, 7, area.targetZ + 24, 6, 0.9, 0.9, rgb(176, 180, 196), Enum.Material.Metal), 24)
	egg(parent, "Boulder", area.x + 35, 0.6, area.targetZ + 24, 7, 4, 6, stone, Enum.Material.Slate)
end

-- 바다는 성이 있는 섬에 맞춰 깔려 있다. 두 섬의 서쪽 끝 너머까지 잇는다.
local function buildWestSea(world: Instance)
	local edge = (Layout.ISLAND_MIN_X + Layout.ISLAND_MAX_X) / 2 - (Layout.ISLAND_MAX_X - Layout.ISLAND_MIN_X + 1400) / 2
	local west = Layout.Fields.rock.minX - 800
	local midZ = (Layout.ISLAND_MIN_Z + Layout.ISLAND_MAX_Z) / 2
	local depth = math.min(2048, Layout.ISLAND_MAX_Z - Layout.ISLAND_MIN_Z + 1400)
	local water = block(world, "Water", (edge + west) / 2, -14, midZ, edge - west, 2, depth, rgb(58, 128, 190), PLASTIC)
	water.Transparency = 0.15
	water.CanCollide = false
	water.CanQuery = false
end

function FieldWorld.build(world: Instance)
	buildWagonRoad(world)
	buildQuarry(world)
	buildWestSea(world)
end

return FieldWorld
