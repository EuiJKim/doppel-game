--!strict
-- 맵을 코드로 만든다: 땅, 길, 성 다섯 채, 나무와 산, 안내판, 조명.
-- 성문 문짝과 보스는 여기서 만들지 않는다. 플레이어마다 진행이 다르므로 각자 화면(클라이언트)에서 그린다.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Layout = require(Shared:WaitForChild("Layout"))
local Theme = require(Shared:WaitForChild("Theme"))

local WorldBuilder = {}

local WALL_Z = Layout.WALL_Z
local WALL_THICK = Layout.WALL_THICK
local ALCOVE_DEPTH = Layout.ALCOVE_DEPTH

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- 가운데 좌표와 크기로 네모 블록 하나를 만든다.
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

local function buildGround(world: Instance)
	local ground = folder(world, "Ground")
	local minX, maxX = Layout.ISLAND_MIN_X, Layout.ISLAND_MAX_X
	local minZ, maxZ = Layout.ISLAND_MIN_Z, Layout.ISLAND_MAX_Z
	local midX, midZ = (minX + maxX) / 2, (minZ + maxZ) / 2
	local width, depth = maxX - minX, maxZ - minZ

	block(ground, "Grass", midX, -8, midZ, width, 16, depth, rgb(92, 150, 76), Enum.Material.Grass)

	-- 파트 한 변은 2048을 넘을 수 없다.
	local waterW = math.min(2048, width + 1400)
	local waterD = math.min(2048, depth + 1400)
	local water = block(ground, "Water", midX, -14, midZ, waterW, 2, waterD, rgb(58, 128, 190), Enum.Material.SmoothPlastic)
	water.Transparency = 0.15
	water.CanCollide = false
	water.CanQuery = false

	block(ground, "Road", midX, 0.05, Layout.ROAD_Z, width - 30, 0.3, Layout.ROAD_WIDTH, rgb(156, 130, 94), Enum.Material.Ground)

	for i, def in Config.Stages do
		local plazaDepth = Layout.PLAZA_Z - WALL_Z
		block(
			ground,
			"Plaza" .. i,
			Layout.stageX(i),
			0.05,
			WALL_Z + plazaDepth / 2,
			def.castleW,
			0.3,
			plazaDepth,
			Theme.Stages[i].plaza,
			Enum.Material.Cobblestone
		)
	end

	-- 섬 밖으로 떨어지지 않게 보이지 않는 벽을 두른다.
	local function barrier(name: string, cx: number, cz: number, sx: number, sz: number)
		local wall = block(ground, name, cx, 40, cz, sx, 96, sz, rgb(255, 255, 255), Enum.Material.SmoothPlastic)
		wall.Transparency = 1
		wall.CanQuery = false
		wall.CastShadow = false
	end
	barrier("BarrierSouth", midX, maxZ - 1, width, 2)
	barrier("BarrierNorth", midX, WALL_Z - ALCOVE_DEPTH - 4, width, 2)
	barrier("BarrierWest", minX + 1, midZ, 2, depth)
	barrier("BarrierEast", maxX - 1, midZ, 2, depth)
end

local function buildTower(parent: Instance, look: Theme.StageLook, cx: number, towerW: number, towerH: number)
	local depth = towerW + 2
	local front = WALL_Z + 3
	local cz = front - depth / 2

	block(parent, "Tower", cx, towerH / 2, cz, towerW, towerH, depth, look.wall, look.wallMaterial)
	block(parent, "TowerCap", cx, towerH + 1.25, cz, towerW + 3, 2.5, depth + 3, look.trim, look.wallMaterial)

	local capTop = towerH + 2.5
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			block(parent, "TowerMerlon", cx + sx * towerW / 2, capTop + 1.5, cz + sz * depth / 2, 3, 3, 3, look.wall, look.wallMaterial)
		end
	end

	-- 지붕: 점점 작아지는 블록을 세 층 쌓는다.
	local roofTop = capTop
	for layer = 0, 2 do
		local shrink = 1 + layer * 3.5
		local sx = math.max(2, towerW - shrink)
		local sz = math.max(2, depth - shrink)
		block(parent, "Roof", cx, capTop + 2 + layer * 4, cz, sx, 4, sz, look.roof, Enum.Material.Slate)
		roofTop = capTop + 4 + layer * 4
	end

	block(parent, "FlagPole", cx, roofTop + 4.5, cz, 0.5, 9, 0.5, rgb(60, 60, 64), Enum.Material.Metal)
	block(parent, "Flag", cx + 2.75, roofTop + 7, cz, 5, 3, 0.3, look.flag, Enum.Material.Fabric)

	for _, ratio in { 0.45, 0.72 } do
		block(parent, "Window", cx, towerH * ratio, front + 0.05, 2, 4.5, 0.4, look.dark, Enum.Material.SmoothPlastic)
	end
end

local function buildTorch(parent: Instance, x: number, y: number)
	-- 성벽 앞면(WALL_Z)에 붙여 단다.
	block(parent, "TorchHolder", x, y, WALL_Z + 0.45, 0.6, 2.4, 0.9, rgb(70, 50, 36), Enum.Material.Wood)
	local flame = ball(parent, "TorchFlame", x, y + 1.9, WALL_Z + 0.75, 1.5, rgb(255, 160, 60), Enum.Material.Neon)
	flame.CanCollide = false
	flame.CastShadow = false
	local light = Instance.new("PointLight")
	light.Color = rgb(255, 170, 90)
	light.Range = 24
	light.Brightness = 1.4
	light.Parent = flame
end

local function buildSign(parent: Instance, index: number, look: Theme.StageLook)
	local def = Config.Stages[index]
	local x = Layout.stageX(index)
	local width = math.min(def.gateW + 10, def.castleW - 2 * def.towerW - 2)
	local board = block(parent, "Sign", x, def.gateH + 4.6, WALL_Z + 0.5, width, 5, 0.6, look.band, Enum.Material.Wood)

	local gui = Instance.new("SurfaceGui")
	gui.Name = "SignGui"
	gui.Face = Enum.NormalId.Back -- +Z 쪽, 플레이어가 바라보는 면
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 24
	gui.LightInfluence = 0
	gui.Parent = board

	local reward: string
	if index < Config.TIERS then
		reward = Config.Arrows[index + 1].name
	else
		local skinName = "스킨"
		for _, skin in Config.Skins do
			if skin.id == Config.BOSS_SKIN then
				skinName = skin.name .. " 스킨"
			end
		end
		reward = skinName
	end

	label(gui, string.format("%d. %s", index, def.gateName), 0.04, 0.5, rgb(255, 255, 255), Enum.Font.GothamBlack)
	label(
		gui,
		string.format(
			"%s 이상 필요 · %s: %s %s",
			Config.Arrows[index].name,
			def.bossName,
			reward,
			Formulas.formatPercent(def.dropChance)
		),
		0.58,
		0.34,
		rgb(255, 226, 150),
		Enum.Font.GothamBold
	)
end

local function buildCastle(world: Instance, index: number)
	local def = Config.Stages[index]
	local look = Theme.Stages[index]
	local castle = folder(world, "Castle" .. index)
	local x = Layout.stageX(index)
	local halfW = def.castleW / 2
	local wallZ = WALL_Z - WALL_THICK / 2

	-- 성문 양옆의 벽과 문 위의 벽
	local wingW = halfW - def.towerW - def.gateW / 2
	for _, side in { -1, 1 } do
		local cx = x + side * (def.gateW / 2 + wingW / 2)
		block(castle, "Wall", cx, def.wallH / 2, wallZ, wingW, def.wallH, WALL_THICK, look.wall, look.wallMaterial)
	end
	local lintelH = def.wallH - def.gateH
	block(castle, "Lintel", x, def.gateH + lintelH / 2, wallZ, def.gateW, lintelH, WALL_THICK, look.wall, look.wallMaterial)

	-- 성벽 위 요철
	local first = x - halfW + def.towerW + 1.5
	local lastX = x + halfW - def.towerW - 1.5
	local count = math.max(1, math.floor((lastX - first) / 6))
	for n = 0, count do
		local cx = first + (lastX - first) * n / count
		block(castle, "Merlon", cx, def.wallH + 1.5, wallZ, 3, 3, WALL_THICK, look.wall, look.wallMaterial)
	end

	-- 문틀
	for _, side in { -1, 1 } do
		block(
			castle,
			"Frame",
			x + side * (def.gateW / 2 + 1),
			(def.gateH + 2) / 2,
			WALL_Z + 0.4,
			2,
			def.gateH + 2,
			0.8,
			look.trim,
			look.wallMaterial
		)
	end
	block(castle, "FrameTop", x, def.gateH + 1, WALL_Z + 0.4, def.gateW + 4, 2, 0.8, look.trim, look.wallMaterial)

	-- 성문 안쪽의 어두운 통로. 보스가 여기서 걸어 나온다.
	local tunnelDepth = ALCOVE_DEPTH - WALL_THICK
	local tunnelZ = WALL_Z - WALL_THICK - tunnelDepth / 2
	for _, side in { -1, 1 } do
		block(
			castle,
			"TunnelSide",
			x + side * (def.gateW / 2 + 1),
			(def.gateH + 2) / 2,
			tunnelZ,
			2,
			def.gateH + 2,
			tunnelDepth,
			look.dark,
			Enum.Material.Slate
		)
	end
	block(castle, "TunnelRoof", x, def.gateH + 1, tunnelZ, def.gateW + 4, 2, tunnelDepth, look.dark, Enum.Material.Slate)
	block(
		castle,
		"TunnelBack",
		x,
		(def.gateH + 2) / 2,
		WALL_Z - ALCOVE_DEPTH - 1,
		def.gateW + 4,
		def.gateH + 2,
		2,
		look.dark,
		Enum.Material.Slate
	)
	block(castle, "TunnelFloor", x, 0.05, WALL_Z - ALCOVE_DEPTH / 2, def.gateW, 0.3, ALCOVE_DEPTH, look.dark, Enum.Material.Slate)

	-- 양 끝의 탑
	for _, side in { -1, 1 } do
		buildTower(castle, look, x + side * (halfW - def.towerW / 2), def.towerW, def.towerH)
	end

	-- 횃불과 안내판
	local torchY = math.min(def.gateH * 0.55, 11)
	for _, side in { -1, 1 } do
		buildTorch(castle, x + side * (def.gateW / 2 + 4), torchY)
	end
	buildSign(castle, index, look)
end

local function buildSpawn(world: Instance)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(12, 1, 12)
	-- 캐릭터가 +X(성이 늘어선 쪽)를 보고 나타나게 돌려 놓는다.
	spawn.CFrame = CFrame.new(Layout.SPAWN_X, 0.5, Layout.SPAWN_Z) * CFrame.Angles(0, -math.pi / 2, 0)
	spawn.Color = rgb(214, 196, 150)
	spawn.Material = Enum.Material.Cobblestone
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.BottomSurface = Enum.SurfaceType.Smooth
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.CanTouch = false
	spawn.Parent = world

	-- 시작 안내판
	local post = block(world, "GuidePost", Layout.SPAWN_X + 16, 3, Layout.SPAWN_Z - 14, 0.8, 6, 0.8, rgb(110, 80, 52), Enum.Material.Wood)
	local board = Instance.new("BillboardGui")
	board.Name = "Guide"
	board.Size = UDim2.fromScale(20, 9)
	board.StudsOffset = Vector3.new(0, 8, 0)
	board.MaxDistance = 150
	board.LightInfluence = 0
	board.Parent = post

	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = rgb(40, 30, 22)
	back.BackgroundTransparency = 0.15
	back.BorderSizePixel = 0
	back.Parent = board
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.06, 0)
	corner.Parent = back

	label(back, "화살 키우기", 0.05, 0.26, rgb(255, 214, 110), Enum.Font.GothamBlack)
	-- 세 줄의 글자 수를 비슷하게 맞춰야 글자 크기가 고르게 나온다(칸에 맞춰 저절로 커지는 글자라서).
	label(back, "누르고 있으면 화살이 계속 나갑니다", 0.36, 0.17, rgb(255, 255, 255), Enum.Font.GothamBold)
	label(back, "성문을 부수면 보스가 나옵니다", 0.55, 0.17, rgb(255, 255, 255), Enum.Font.GothamBold)
	label(back, "보스는 확률로 다음 화살을 줍니다", 0.74, 0.17, rgb(255, 255, 255), Enum.Font.GothamBold)
end

local function buildTree(parent: Instance, rng: Random, x: number, z: number)
	local height = rng:NextNumber(6, 11)
	local crown = rng:NextNumber(7, 11)
	local green = rgb(rng:NextInteger(54, 84), rng:NextInteger(128, 160), rng:NextInteger(58, 84))
	block(parent, "Trunk", x, height / 2, z, 1.6, height, 1.6, rgb(112, 82, 54), Enum.Material.Wood)
	ball(parent, "Leaves", x, height + crown * 0.3, z, crown, green, Enum.Material.Grass)
	ball(
		parent,
		"Leaves",
		x + rng:NextNumber(-2, 2),
		height + crown * 0.75,
		z + rng:NextNumber(-2, 2),
		crown * 0.65,
		green,
		Enum.Material.Grass
	)
end

local function buildDecor(world: Instance)
	local decor = folder(world, "Decor")
	local rng = Random.new(20261229)
	local minX, maxX = Layout.ISLAND_MIN_X + 10, Layout.ISLAND_MAX_X - 10

	-- 길 남쪽의 나무와 바위
	local roadEdge = Layout.ROAD_Z + Layout.ROAD_WIDTH / 2
	for _ = 1, 56 do
		buildTree(decor, rng, rng:NextNumber(minX, maxX), rng:NextNumber(roadEdge + 8, Layout.ISLAND_MAX_Z - 8))
	end
	for _ = 1, 24 do
		local size = rng:NextNumber(2, 5)
		local shade = rng:NextInteger(110, 150)
		ball(
			decor,
			"Rock",
			rng:NextNumber(minX, maxX),
			size * 0.3,
			rng:NextNumber(roadEdge + 5, Layout.ISLAND_MAX_Z - 6),
			size,
			rgb(shade, shade, shade + 6),
			Enum.Material.Slate
		)
	end

	-- 성과 성 사이의 나무
	for i = 1, Config.TIERS - 1 do
		local a = Layout.stageX(i) + Config.Stages[i].castleW / 2
		local b = Layout.stageX(i + 1) - Config.Stages[i + 1].castleW / 2
		local mid = (a + b) / 2
		buildTree(decor, rng, mid + rng:NextNumber(-5, 5), WALL_Z + rng:NextNumber(4, 14))
		buildTree(decor, rng, mid + rng:NextNumber(-5, 5), WALL_Z + rng:NextNumber(26, 44))
	end

	-- 성 뒤의 산
	local x = Layout.ISLAND_MIN_X + 20
	while x < Layout.ISLAND_MAX_X - 10 do
		local height = rng:NextNumber(70, 130)
		local z = rng:NextNumber(-108, -98)
		local stone = rgb(rng:NextInteger(84, 100), rng:NextInteger(96, 112), rng:NextInteger(88, 104))
		block(decor, "Mountain", x, height * 0.225, z, 52, height * 0.45, 26, stone, Enum.Material.Slate)
		block(decor, "Mountain", x, height * 0.6, z, 36, height * 0.3, 20, stone, Enum.Material.Slate)
		local peak = if height > 104 then rgb(236, 240, 246) else stone
		block(decor, "Mountain", x, height * 0.875, z, 19, height * 0.25, 14, peak, Enum.Material.Slate)
		x += rng:NextNumber(36, 48)
	end
end

-- 해가 성 앞쪽(+Z, 플레이어가 서는 쪽)에서 비추는 시각과 위도를 고른다.
-- 성 정면이 그늘지면 성문과 보스가 어둡게 보이기 때문이다. 해의 방향은 엔진에 물어봐서 정한다.
local function aimSun()
	local candidates = { { 14.5, 35 }, { 14.5, -35 }, { 9.5, 35 }, { 9.5, -35 } }
	local best = candidates[1]
	local bestZ = -math.huge
	for _, candidate in candidates do
		Lighting.ClockTime = candidate[1]
		Lighting.GeographicLatitude = candidate[2]
		local z = Lighting:GetSunDirection().Z
		if z > bestZ then
			best = candidate
			bestZ = z
		end
	end
	Lighting.ClockTime = best[1]
	Lighting.GeographicLatitude = best[2]
end

local function setupLighting()
	-- 또렷한 그림자를 쓰는 조명 방식으로 맞춘다. 이 설정은 게임 파일(default.project.json)에도 넣어 두었고,
	-- 여기서는 파일을 거치지 않고 실행된 경우를 위해 한 번 더 맞춘다. 실패해도 세계 만들기는 계속한다.
	pcall(function()
		Lighting.LightingStyle = Enum.LightingStyle.Realistic
		Lighting.PrioritizeLightingQuality = true
	end)
	aimSun()
	Lighting.Brightness = 2.4
	Lighting.Ambient = rgb(92, 96, 110)
	Lighting.OutdoorAmbient = rgb(150, 156, 170)
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.3

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.26
	atmosphere.Offset = 0.2
	atmosphere.Color = rgb(206, 220, 236)
	atmosphere.Decay = rgb(120, 140, 170)
	atmosphere.Glare = 0
	atmosphere.Haze = 1.4
	atmosphere.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.5
	bloom.Size = 22
	bloom.Threshold = 1.3
	bloom.Parent = Lighting

	local color = Instance.new("ColorCorrectionEffect")
	color.Saturation = 0.12
	color.Contrast = 0.05
	color.Parent = Lighting
end

function WorldBuilder.build()
	if Workspace:FindFirstChild("ArrowWorld") then
		return
	end
	local world = Instance.new("Folder")
	world.Name = "ArrowWorld"

	buildGround(world)
	for i = 1, Config.TIERS do
		buildCastle(world, i)
	end
	buildSpawn(world)
	buildDecor(world)

	world.Parent = Workspace
	setupLighting()
end

return WorldBuilder
