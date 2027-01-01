--!strict
-- 경기장: 선로 다섯 줄의 역 마당. 바닥, 완충벽, 북쪽의 굴 다섯, 보이지 않는 벽, 태어나는 자리, 조명.
-- 카메라가 남쪽 위에서 북쪽을 보므로 남쪽은 낮게 두어 아무것도 가리지 않는다.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DuelConfig = require(Shared:WaitForChild("DuelConfig"))
local Theme = require(Shared:WaitForChild("Theme"))

local ArenaBuilder = {}

local C, ARENA = Theme.Duel, DuelConfig.Arena
local BLOCK, CYLINDER = Enum.PartType.Block, Enum.PartType.Cylinder

local function block(
	parent: Instance,
	name: string,
	x: number,
	y: number,
	z: number,
	size: Vector3,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = BLOCK
	part.Anchored = true
	part.Size = size
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CFrame = CFrame.new(DuelConfig.world(x, y, z))
	part.Parent = parent
	return part
end

local function decor(part: Part): Part
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	return part
end

local function setupLighting()
	pcall(function()
		Lighting.LightingStyle = Enum.LightingStyle.Realistic
		Lighting.PrioritizeLightingQuality = true
	end)
	-- 해 질 녘의 역. 바닥의 알림(붉은빛, 주황, 노랑, 흰빛)이 또렷하게 보이도록 바닥은 어둡고 차분하게.
	Lighting.ClockTime = 16.6
	Lighting.GeographicLatitude = -25
	Lighting.Brightness = 2.2
	Lighting.Ambient = Color3.fromRGB(104, 98, 116)
	Lighting.OutdoorAmbient = Color3.fromRGB(142, 134, 152)
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.4

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.22
	atmosphere.Color = Color3.fromRGB(226, 190, 168)
	atmosphere.Decay = Color3.fromRGB(120, 96, 120)
	atmosphere.Haze = 1.2
	atmosphere.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.45
	bloom.Size = 20
	bloom.Threshold = 1.35
	bloom.Parent = Lighting

	local color = Instance.new("ColorCorrectionEffect")
	color.Saturation = 0.14
	color.Contrast = 0.08
	color.Parent = Lighting
end

function ArenaBuilder.build()
	if Workspace:FindFirstChild("DuelArena") then
		return
	end
	local home = Instance.new("Folder")
	home.Name = "DuelArena"

	local w, d = ARENA.width, ARENA.depth
	local concrete, slate, wood, metal = Enum.Material.Concrete, Enum.Material.Slate, Enum.Material.Wood, Enum.Material.Metal
	-- 바닥과 둘레
	block(home, "Floor", 0, -1, d / 2, Vector3.new(w, 2, d), C.floor, slate)
	block(home, "NorthYard", 0, -1.05, -18, Vector3.new(w + 260, 2, 36), C.floor:Lerp(C.dark, 0.35), slate)
	block(home, "SouthYard", 0, -3, d + 22, Vector3.new(w + 260, 2, 44), C.floor:Lerp(C.dark, 0.5), slate)
	for side = -1, 1, 2 do
		block(home, "Platform", side * (w / 2 + 65), -0.4, d / 2, Vector3.new(130, 2, d), C.wall:Lerp(C.steel, 0.25), concrete)
		decor(block(home, "PlatformLine", side * (w / 2 + 1.2), 0.66, d / 2, Vector3.new(1, 0.1, d), C.brass, Enum.Material.SmoothPlastic))
	end
	-- 선로 다섯 줄: 침목과 쇠줄. 북쪽 굴까지 이어진다.
	for lane = 1, ARENA.lanes do
		local x = DuelConfig.laneX(lane)
		for index = 0, 15 do
			decor(block(home, "Tie", x, 0.02, -13 + index * 3.2, Vector3.new(6.6, 0.08, 1), C.tie, wood))
		end
		for side = -1, 1, 2 do
			decor(block(home, "Rail", x + side * 2.3, 0.05, 11.5, Vector3.new(0.35, 0.12, 49), C.rail, metal))
		end
		-- 끝의 완충벽: 낮아서 카메라를 가리지 않는다
		block(home, "Buffer", x, 0.6, d + 1.3, Vector3.new(7, 2, 2), C.red, metal)
		decor(block(home, "BufferStripe", x, 1.7, d + 1.3, Vector3.new(7, 0.25, 2.1), C.brass, metal))
		-- 북쪽 굴
		decor(block(home, "Tunnel", x, 4.4, -15.2, Vector3.new(8.2, 8.8, 0.6), C.dark, Enum.Material.SmoothPlastic))
		decor(block(home, "TunnelTop", x, 9.2, -14.9, Vector3.new(9.4, 1, 1.4), C.brass, metal))
	end
	for index = 0, ARENA.lanes do
		block(home, "TunnelPost", -25 + index * 10, 4.6, -15, Vector3.new(1.6, 9.4, 1.8), C.wall, Enum.Material.Brick)
	end
	block(home, "Station", 0, 24, -19, Vector3.new(w + 260, 48, 6), C.wall, Enum.Material.Brick)
	-- 역 벽의 불 켜진 창과 시계
	for index = -9, 9 do
		if math.abs(index) >= 2 then
			decor(block(home, "Window", index * 9, 17, -15.9, Vector3.new(3.6, 6, 0.3), Color3.fromRGB(255, 206, 128), Enum.Material.Neon)).Transparency =
				0.35
		end
	end
	for side = -1, 1, 2 do
		for index = 0, 2 do
			local x, z = side * (w / 2 + 6), 4 + index * 14
			block(home, "LampPost", x, 5, z, Vector3.new(0.6, 9, 0.6), C.iron, metal)
			local lamp = decor(block(home, "Lamp", x, 10, z, Vector3.new(1.8, 1.8, 1.8), Color3.fromRGB(255, 220, 150), Enum.Material.Neon))
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 206, 140)
			light.Range = 26
			light.Brightness = 1.1
			light.Parent = lamp
		end
		local barrel = block(home, "Barrel", side * (w / 2 + 12), 2.4, 28, Vector3.new(4, 3.4, 3.4), C.red, metal)
		barrel.Shape = CYLINDER
		barrel.CFrame *= CFrame.Angles(0, 0, math.pi / 2)
	end

	-- 보이지 않는 벽: 몸 가운데가 벽에서 1스터드 안쪽까지만 간다
	for _, wall in
		{
			{ 0, -1, w + 8, 2 },
			{ 0, d + 1, w + 8, 2 },
			{ -w / 2 - 1, d / 2, 2, d + 8 },
			{ w / 2 + 1, d / 2, 2, d + 8 },
		}
	do
		local part = block(home, "Wall", wall[1], 15, wall[2], Vector3.new(wall[3], 34, wall[4]), C.dark, metal)
		part.Transparency = 1
		part.CanQuery = false
		part.CastShadow = false
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Start"
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.CanQuery = false
	spawn.CanTouch = false
	spawn.Transparency = 1
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(4, 0.2, 4)
	spawn.CFrame = CFrame.new(DuelConfig.world(ARENA.startX, 0.1, ARENA.startZ))
	spawn.Parent = home

	home.Parent = Workspace
	setupLighting()
end

return ArenaBuilder
