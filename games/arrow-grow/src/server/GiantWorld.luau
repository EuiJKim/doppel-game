--!strict
-- 거인의 섬. 채석장보다 더 서쪽에 따로 떨어져 있고, 거인이 올 때만 단추로 간다.
-- 거인은 여기서 만들지 않는다. 각자 화면(GiantView)에서 그린다.
-- 거인이 산만 해 보이도록, 발밑에 견줄 것을 둔다: 작은 집과 나무, 거인의 허리보다 낮은 산.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Layout = require(Shared:WaitForChild("Layout"))

local GiantWorld = {}

local NEON, PLASTIC, WOOD = Enum.Material.Neon, Enum.Material.SmoothPlastic, Enum.Material.Wood
local GRASS, SLATE = Enum.Material.Grass, Enum.Material.Slate

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function block(parent: Instance, name: string, at: CFrame, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = at
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanTouch = false
	part.Parent = parent
	return part
end

-- 사람이 못 가는 곳의 꾸밈. 부딪힘을 셈하지 않는다.
local function prop(parent: Instance, name: string, at: CFrame, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = block(parent, name, at, size, color, material)
	part.CanCollide = false
	part.CanQuery = false
	return part
end

local function egg(parent: Instance, name: string, at: CFrame, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = prop(parent, name, at, size, color, material)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

local function tree(parent: Instance, x: number, z: number, tall: number, tint: number)
	local green = rgb(64, 128, 66):Lerp(rgb(146, 190, 84), tint)
	prop(parent, "Trunk", CFrame.new(x, tall * 0.18, z), Vector3.new(tall * 0.1, tall * 0.36, tall * 0.1), rgb(104, 76, 52), WOOD)
	egg(parent, "Leaf", CFrame.new(x, tall * 0.5, z), Vector3.new(tall * 0.6, tall * 0.6, tall * 0.6), green, GRASS)
	egg(
		parent,
		"Leaf",
		CFrame.new(x, tall * 0.84, z),
		Vector3.new(tall * 0.38, tall * 0.46, tall * 0.38),
		green:Lerp(rgb(190, 222, 120), 0.3),
		GRASS
	)
end

local function house(parent: Instance, x: number, z: number, turn: number, size: number, roof: Color3)
	local at = CFrame.new(x, 0, z) * CFrame.Angles(0, turn, 0)
	prop(parent, "House", at * CFrame.new(0, size * 0.35, 0), Vector3.new(size, size * 0.7, size * 0.8), rgb(244, 230, 200), PLASTIC)
	local lid = Vector3.new(size * 0.76, size * 0.76, size * 0.92)
	prop(parent, "Roof", at * CFrame.new(0, size * 0.72, 0) * CFrame.Angles(0, 0, math.pi / 4), lid, roof, PLASTIC)
	prop(
		parent,
		"Window",
		at * CFrame.new(size * 0.22, size * 0.36, size * 0.41),
		Vector3.new(size * 0.2, size * 0.24, 0.3),
		rgb(255, 214, 120),
		NEON
	)
	prop(
		parent,
		"Door",
		at * CFrame.new(-size * 0.2, size * 0.22, size * 0.41),
		Vector3.new(size * 0.22, size * 0.44, 0.3),
		rgb(120, 82, 56),
		WOOD
	)
end

local function buildLand(parent: Instance)
	local area = Layout.Giant
	local midZ = (area.minZ + area.maxZ) / 2
	local width, depth = area.maxX - area.minX, area.maxZ - area.minZ
	block(parent, "Land", CFrame.new(area.x, -1.5, midZ), Vector3.new(width, 3, depth), rgb(126, 168, 92), GRASS)
	block(parent, "Cliff", CFrame.new(area.x, -9.5, midZ), Vector3.new(width - 8, 13, depth - 8), rgb(112, 96, 80), SLATE)

	local function barrier(x: number, z: number, sx: number, sz: number)
		local wall = block(parent, "Barrier", CFrame.new(x, 40, z), Vector3.new(sx, 96, sz), rgb(255, 255, 255), PLASTIC)
		wall.Transparency = 1
		wall.CanQuery = false
		wall.CastShadow = false
	end
	local stand = 72 -- 사람이 다니는 곳의 반너비
	barrier(area.x, area.maxZ - 1, width, 2)
	barrier(area.x, area.frontZ, width, 2)
	barrier(area.x - stand, midZ, 2, depth)
	barrier(area.x + stand, midZ, 2, depth)
end

-- 모두가 서는 돌마당. 앞에 낮은 돌담과 횃불이 있다.
local function buildYard(parent: Instance)
	local area = Layout.Giant
	local z = (area.frontZ + area.maxZ) / 2
	block(
		parent,
		"Yard",
		CFrame.new(area.x, 0.05, z),
		Vector3.new(144, 0.3, area.maxZ - area.frontZ),
		rgb(172, 164, 146),
		Enum.Material.Cobblestone
	)
	-- 가운데로 뻗은 무늬. 거인 쪽으로 눈이 간다.
	for n = -2, 2 do
		prop(
			parent,
			"Stripe",
			CFrame.new(area.x + n * 15, 0.22, z) * CFrame.Angles(0, -n * 0.09, 0),
			Vector3.new(1.4, 0.1, area.maxZ - area.frontZ - 10),
			rgb(214, 190, 130),
			PLASTIC
		)
	end
	for n = -6, 6 do
		if n ~= 0 then
			block(
				parent,
				"LowWall",
				CFrame.new(area.x + n * 11, 1.2, area.frontZ - 2),
				Vector3.new(10, 2.4 + (n % 2) * 0.8, 3),
				rgb(150, 142, 128),
				SLATE
			)
		end
	end
	for _, n in { -5, -2, 2, 5 } do
		local x = area.x + n * 13
		prop(parent, "TorchPost", CFrame.new(x, 4, area.frontZ - 2), Vector3.new(1, 8, 1), rgb(104, 76, 52), WOOD)
		local fire = egg(parent, "TorchFire", CFrame.new(x, 9, area.frontZ - 2), Vector3.new(2, 3.4, 2), rgb(255, 176, 66), NEON)
		local light = Instance.new("PointLight")
		light.Color = rgb(255, 176, 96)
		light.Range = 22
		light.Brightness = 1.2
		light.Parent = fire
	end
	for _, side in { -1, 1 } do
		-- 마당 양옆의 깃대
		for n = 0, 2 do
			local x, far = area.x + side * 68, area.frontZ + 20 + n * 34
			prop(parent, "FlagPole", CFrame.new(x, 11, far), Vector3.new(0.8, 22, 0.8), rgb(230, 220, 196), WOOD)
			prop(
				parent,
				"Flag",
				CFrame.new(x - side * 4.4, 18, far),
				Vector3.new(8, 5, 0.3),
				if n % 2 == 0 then rgb(226, 78, 66) else rgb(72, 124, 214),
				Enum.Material.Fabric
			)
		end
	end
end

-- 거인의 발밑: 갈라진 땅, 작은 마을, 숲. 뒤로는 허리 높이의 산이 둘러선다.
local function buildValley(parent: Instance)
	local area = Layout.Giant
	local rng = Random.new(41)
	-- 몸이 나오는 자리. 흙이 둥글게 일어나 있다.
	egg(parent, "Soil", CFrame.new(area.x, -1, area.targetZ), Vector3.new(128, 5, 84), rgb(132, 104, 74), Enum.Material.Ground)
	for n = 0, 15 do
		local angle = n / 16 * math.pi * 2 + rng:NextNumber(-0.1, 0.1)
		local size = rng:NextNumber(7, 13)
		prop(
			parent,
			"Clod",
			CFrame.new(area.x + math.cos(angle) * 66, size * 0.2, area.targetZ + math.sin(angle) * 44)
				* CFrame.Angles(0, -angle, 0)
				* CFrame.Angles(0, 0, -rng:NextNumber(0.3, 0.7)),
			Vector3.new(size * 0.7, size, size * 1.1),
			rgb(118, 96, 74):Lerp(rgb(150, 128, 100), rng:NextNumber()),
			SLATE
		)
	end
	local roofs = { rgb(214, 84, 62), rgb(76, 126, 196), rgb(226, 160, 60), rgb(150, 92, 176) }
	for index, spot in
		{
			{ -84, 46, 8 },
			{ -98, 34, 10 },
			{ -74, 30, 7 },
			{ -112, 50, 8 },
			{ -96, 12, 9 },
			{ 82, 44, 9 },
			{ 98, 30, 8 },
			{ 76, 26, 7 },
			{ 114, 46, 10 },
			{ 94, 6, 8 },
			{ -30, 52, 6 },
			{ 34, 54, 6 },
		}
	do
		house(parent, area.x + spot[1], area.targetZ + spot[2], rng:NextNumber(-0.5, 0.5), spot[3], roofs[index % #roofs + 1])
	end
	for n = 1, 34 do
		local side = if n % 2 == 0 then 1 else -1
		local x = area.x + side * rng:NextNumber(70, 146)
		local z = area.targetZ + rng:NextNumber(-60, 58)
		tree(parent, x, z, rng:NextNumber(7, 13), rng:NextNumber())
	end
	for _, x in { -52, -44, -14, 12, 20, 50, 58 } do
		tree(parent, area.x + x, area.targetZ + rng:NextNumber(49, 56), rng:NextNumber(5, 8), rng:NextNumber())
	end
	-- 마을에서 마당으로 오는 오솔길
	for _, side in { -1, 1 } do
		local path = prop(
			parent,
			"Path",
			CFrame.new(area.x + side * 66, 0.06, area.targetZ + 50) * CFrame.Angles(0, side * 0.9, 0),
			Vector3.new(5, 0.2, 58),
			rgb(206, 178, 126),
			Enum.Material.Ground
		)
		path.CastShadow = false
	end
	-- 산: 높이 46~70. 거인은 150
	for n = -4, 4 do
		local tall = rng:NextNumber(46, 70) * (if math.abs(n) < 2 then 0.8 else 1)
		local x, z = area.x + n * 37 + rng:NextNumber(-5, 5), area.minZ + 24 + math.abs(n) * 5
		local stone = rgb(104, 128, 112):Lerp(rgb(132, 148, 150), rng:NextNumber())
		prop(parent, "Hill", CFrame.new(x, tall * 0.25, z), Vector3.new(50, tall * 0.5, 34), stone, SLATE)
		prop(
			parent,
			"Hill",
			CFrame.new(x + 2, tall * 0.62, z),
			Vector3.new(33, tall * 0.34, 25),
			stone:Lerp(rgb(255, 255, 255), 0.06),
			SLATE
		)
		prop(parent, "HillTop", CFrame.new(x, tall * 0.88, z), Vector3.new(17, tall * 0.24, 15), rgb(236, 240, 246), SLATE)
	end
end

function GiantWorld.build(world: Instance)
	local parent = Instance.new("Folder")
	parent.Name = "Giant_island"
	parent.Parent = world
	buildLand(parent)
	buildYard(parent)
	buildValley(parent)
end

return GiantWorld
