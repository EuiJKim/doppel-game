--!strict
-- 맵을 코드로 만든다: 땅, 길, 성 열 채, 나무와 산, 안내판, 조명.
-- 6~10번 성은 저마다 다른 곳이다: 기차역, 바닷속, 구름, 불의 산, 밤하늘.
-- 성문 문짝과 보스는 여기서 만들지 않는다. 플레이어마다 진행이 다르므로 각자 화면(클라이언트)에서 그린다.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Layout = require(Shared:WaitForChild("Layout"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local CastleDetail = require(script.Parent:WaitForChild("CastleDetail"))
local FieldWorld = require(script.Parent:WaitForChild("FieldWorld"))
local GiantWorld = require(script.Parent:WaitForChild("GiantWorld"))
local Shade = require(script.Parent:WaitForChild("Shade"))
local Yards = require(script.Parent:WaitForChild("Yards"))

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

-- 늘어나는 둥근 모양(돔, 구름, 조개).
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

-- 위로 선 원기둥.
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

-- 앞(+Z)을 보는 둥근 판.
local function disc(
	parent: Instance,
	name: string,
	x: number,
	y: number,
	z: number,
	diameter: number,
	thick: number,
	color: Color3,
	material: Enum.Material
): Part
	local part = block(parent, name, x, y, z, thick, diameter, diameter, color, material)
	part.Shape = Enum.PartType.Cylinder
	part.CFrame = CFrame.new(x, y, z) * CFrame.Angles(0, math.pi / 2, 0)
	return part
end

-- 화면 안에서 시계 방향으로 기울인다(도).
local function tilt(part: Part, degrees: number): Part
	part.CFrame *= CFrame.Angles(0, 0, -math.rad(degrees))
	return part
end

-- 보이기만 하고 부딪히지 않는 것.
local function ghost(part: Part): Part
	part.CanCollide = false
	part.CanQuery = false
	part.CastShadow = false
	return part
end

-- 연기, 물방울, 불티를 계속 피워 올린다.
local function plume(part: Part, color: Color3, size: number, rate: number, speed: number, seconds: number, glow: number)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color)
	emitter.Size = NumberSequence.new(size * 0.5, size)
	emitter.Transparency = NumberSequence.new(0.35, 1)
	emitter.Rate = rate
	emitter.Speed = NumberRange.new(speed * 0.7, speed)
	emitter.Lifetime = NumberRange.new(seconds * 0.7, seconds)
	emitter.SpreadAngle = Vector2.new(14, 14)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.LightEmission = glow
	emitter.Parent = part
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

	-- 파트 한 변은 2048을 넘을 수 없으므로 바다를 두 장으로 나눈다.
	local waterW = (width + 1400) / 2
	local waterD = math.min(2048, depth + 1400)
	for _, side in { -1, 1 } do
		local water =
			block(ground, "Water", midX + side * waterW / 2, -14, midZ, waterW, 2, waterD, rgb(58, 128, 190), Enum.Material.SmoothPlastic)
		water.Transparency = 0.15
		water.CanCollide = false
		water.CanQuery = false
	end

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

local NEON, PLASTIC = Enum.Material.Neon, Enum.Material.SmoothPlastic

-- 6~10번 탑 꼭대기에 올리는 것. 성마다 다르다(1~5번은 CastleDetail 에 있다). side 는 왼쪽 -1, 오른쪽 1.
local TOPS: { [number]: (parent: Instance, look: Theme.StageLook, cx: number, cz: number, towerW: number, y: number, side: number) -> () } =
	{
		-- 기차역: 왼쪽은 시계탑, 오른쪽은 연기 나는 큰 굴뚝
		[6] = function(parent, look, cx, cz, towerW, y, side)
			if side < 0 then
				local front = cz + towerW / 2 + 1
				block(parent, "ClockHouse", cx, y + 9, cz, towerW + 2, 18, towerW + 2, look.trim, Enum.Material.Brick)
				disc(parent, "ClockRim", cx, y + 9, front + 0.2, 16, 0.8, look.band, Enum.Material.Metal)
				disc(parent, "ClockFace", cx, y + 9, front + 0.5, 13.5, 0.8, rgb(255, 250, 232), NEON)
				tilt(block(parent, "HandLong", cx + 1.7, y + 11.1, front + 1.1, 0.8, 6, 0.3, rgb(30, 30, 36), PLASTIC), 38)
				tilt(block(parent, "HandShort", cx - 1.5, y + 9.9, front + 1.1, 1, 4, 0.3, rgb(30, 30, 36), PLASTIC), -60)
				block(parent, "Roof", cx, y + 20, cz, towerW + 5, 4, towerW + 5, look.roof, Enum.Material.Slate)
				block(parent, "Roof", cx, y + 24, cz, towerW - 4, 5, towerW - 4, look.roof, Enum.Material.Slate)
				block(parent, "FlagPole", cx, y + 31, cz, 0.8, 10, 0.8, look.band, Enum.Material.Metal)
			else
				post(parent, "Stack", cx, y + 15, cz, towerW * 0.62, 30, rgb(74, 60, 58), Enum.Material.Brick)
				post(parent, "StackRing", cx, y + 20, cz, towerW * 0.68, 2, look.band, Enum.Material.Metal)
				local rim = post(parent, "StackRim", cx, y + 31, cz, towerW * 0.8, 3, look.band, Enum.Material.Metal)
				rim.CanQuery = false
				local mouth = ghost(block(parent, "Smoke", cx, y + 33, cz, 4, 0.4, 4, rgb(60, 60, 64), PLASTIC))
				plume(mouth, rgb(236, 236, 240), 14, 7, 16, 4, 0)
			end
		end,
		-- 바닷속: 분홍 조개 돔과 진주, 산호 가지
		[7] = function(parent, look, cx, cz, towerW, y, side)
			egg(parent, "Dome", cx, y + 2, cz, towerW + 5, 26, towerW + 5, look.roof, PLASTIC)
			ball(parent, "Pearl", cx, y + 17.5, cz, 7, rgb(255, 246, 250), NEON)
			for n = -1, 1 do
				tilt(
					post(
						parent,
						"Coral",
						cx + side * (towerW / 2 + 2) + n * 3.4,
						y - 12,
						cz + towerW / 2,
						2.6,
						16,
						if n == 0 then rgb(255, 196, 92) else rgb(255, 110, 140),
						PLASTIC
					),
					-n * 24
				)
			end
			plume(
				ghost(block(parent, "Bubbles", cx, y - 20, cz + towerW / 2 + 3, 8, 0.4, 2, look.wall, PLASTIC)),
				rgb(220, 250, 255),
				2,
				6,
				14,
				3.4,
				0.5
			)
		end,
		-- 구름: 뭉게구름에 얹힌 금빛 돔과 피뢰침
		[8] = function(parent, look, cx, cz, towerW, y, side)
			egg(parent, "Puff", cx - 6, y + 1, cz + 5, 19, 10, 16, rgb(255, 255, 255), PLASTIC)
			egg(parent, "Puff", cx + 7, y, cz + 5, 20, 11, 17, rgb(244, 248, 255), PLASTIC)
			egg(parent, "Dome", cx, y + 7, cz, towerW - 2, 24, towerW - 2, look.trim, Enum.Material.Foil)
			block(parent, "Rod", cx, y + 23, cz, 0.9, 12, 0.9, look.trim, Enum.Material.Metal)
			tilt(block(parent, "Bolt", cx + 0.9, y + 33.5, cz, 1.8, 8, 1, rgb(255, 232, 70), NEON), 28 * side)
			tilt(block(parent, "Bolt", cx + 0.9, y + 28, cz, 1.8, 8, 1, rgb(255, 232, 70), NEON), -28 * side)
		end,
		-- 불의 산: 바깥으로 휜 검은 뿔과 그 끝의 불
		[9] = function(parent, look, cx, cz, towerW, y, side)
			tilt(block(parent, "Horn", cx + side * 1, y + 6, cz, towerW * 0.66, 16, towerW * 0.66, look.roof, look.wallMaterial), side * 8)
			tilt(
				block(parent, "Horn", cx + side * 4.4, y + 18, cz, towerW * 0.42, 14, towerW * 0.42, look.roof, look.wallMaterial),
				side * 20
			)
			tilt(
				block(parent, "Horn", cx + side * 9.6, y + 28, cz, towerW * 0.2, 12, towerW * 0.2, look.roof, look.wallMaterial),
				side * 32
			)
			local fire = ball(parent, "Fire", cx + side * 13, y + 35, cz, 6, rgb(255, 176, 50), NEON)
			fire.CastShadow = false
			plume(fire, rgb(255, 130, 40), 4, 9, 9, 1.2, 1)
			block(parent, "LavaBand", cx, y - 1.2, cz, towerW + 3.4, 1.4, towerW + 5.4, rgb(255, 104, 24), NEON)
		end,
		-- 밤하늘: 뾰족한 보랏빛 첨탑, 왼쪽은 초승달, 오른쪽은 큰 별
		[10] = function(parent, look, cx, cz, towerW, y, side)
			for layer = 0, 3 do
				local w = towerW * (0.82 - layer * 0.2)
				block(
					parent,
					"Spire",
					cx,
					y + 4 + layer * 8,
					cz,
					w,
					8,
					w,
					look.roof:Lerp(rgb(190, 170, 255), layer * 0.13),
					Enum.Material.Slate
				)
			end
			local top = y + 44
			if side < 0 then
				for n = 0, 4 do
					local angle = math.rad(-150 + n * 60)
					local part = block(
						parent,
						"Crescent",
						cx + math.cos(angle) * 6,
						top + math.sin(angle) * 6,
						cz,
						if n == 2 then 3.4 else 2.4,
						7,
						2,
						rgb(255, 240, 180),
						NEON
					)
					part.CFrame = CFrame.new(part.Position) * CFrame.Angles(0, 0, angle)
				end
			else
				for n = 0, 1 do
					tilt(block(parent, "BigStar", cx, top, cz, 2.6, 15, 2, rgb(255, 250, 220), NEON), n * 90)
					tilt(block(parent, "BigStar", cx, top, cz, 2, 9, 2, rgb(190, 200, 255), NEON), 45 + n * 90)
				end
			end
		end,
	}

local function buildTower(parent: Instance, index: number, look: Theme.StageLook, cx: number, towerW: number, towerH: number, side: number)
	local depth = towerW + 2
	local front = WALL_Z + 3
	local cz = front - depth / 2

	local own = CastleDetail.Towers[index]
	local color, material = if own then own.color else look.wall, if own then own.material else look.wallMaterial
	if own and own.round then
		post(parent, "Tower", cx, towerH / 2, cz, depth, towerH, color, material)
		post(parent, "TowerCap", cx, towerH + 1.25, cz, depth + 2, 2.5, own.cap, material)
	else
		block(parent, "Tower", cx, towerH / 2, cz, towerW, towerH, depth, color, material)
		block(parent, "TowerCap", cx, towerH + 1.25, cz, towerW + 3, 2.5, depth + 3, if own then own.cap else look.trim, material)
	end
	local top = TOPS[index]
	if top then
		top(parent, look, cx, cz, towerW, towerH + 2.5, side)
	else
		CastleDetail.Tops[index](parent, look, cx, cz, towerW, towerH + 2.5, side)
	end

	-- 밤하늘과 불의 산은 창에서 빛이 새어 나온다.
	local lit = index >= 9
	for _, ratio in { 0.45, 0.72 } do
		block(
			parent,
			"Window",
			cx,
			towerH * ratio,
			front + 0.05,
			if index > 5 then 4 else 2,
			if index > 5 then 9 else 4.5,
			0.4,
			if lit then look.flag else look.dark,
			if lit then NEON else PLASTIC
		)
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

	-- 달을 얻은 뒤의 10번 성은 11번 화살을 준다. 꼬리 스킨은 확률이 달라서 따로 적는다.
	local reward = Formulas.arrowDef(index + 1).name
	local chance = Formulas.formatPercent(def.dropChance) .. (if index == 1 then " (첫 보스는 꼭)" else "")
	for _, drop in Config.BossSkins do
		for _, skin in Config.Skins do
			if index == Config.TIERS and drop.stage == index and skin.id == drop.id then
				chance ..= string.format(" · %s %s", skin.name, Formulas.formatPercent(drop.chance))
			end
		end
	end

	label(gui, string.format("%d. %s", index, def.gateName), 0.04, 0.5, rgb(255, 255, 255), Enum.Font.GothamBlack)
	label(
		gui,
		string.format("%s 이상 필요 · %s: %s %s", Config.Arrows[index].name, def.bossName, reward, chance),
		0.58,
		0.34,
		rgb(255, 226, 150),
		Enum.Font.GothamBold
	)
end

-- 성 앞과 뒤를 꾸민다. castle 에 넣은 것은 성과 함께 무너지고, scene 에 넣은 것(뒤 배경, 바닥)은 남는다.
local DRESS: { [number]: (castle: Instance, scene: Instance, look: Theme.StageLook, x: number, halfGate: number, def: Types.StageDef) -> () } =
	{
		-- 기차역: 뒤에는 둥근 유리 지붕, 앞에는 문으로 들어가는 철길과 신호등
		[6] = function(castle, scene, look, x, halfGate, def)
			local radius = def.castleW * 0.42
			for n = 0, 8 do
				local angle = math.rad(12 + n * 19.5)
				local part = block(
					scene,
					"StationArch",
					x + math.cos(angle) * radius,
					def.wallH * 0.62 + math.sin(angle) * radius,
					WALL_Z - 30,
					5,
					18,
					14,
					if n % 2 == 0 then look.band else rgb(150, 206, 214),
					if n % 2 == 0 then Enum.Material.Metal else Enum.Material.Glass
				)
				part.CFrame = CFrame.new(part.Position) * CFrame.Angles(0, 0, angle)
			end
			local length = Layout.PLAZA_Z - WALL_Z
			for _, side in { -1, 1 } do
				block(scene, "Rail", x + side * 4, 0.55, WALL_Z + length / 2, 0.7, 0.7, length, rgb(150, 154, 164), Enum.Material.Metal)
				block(castle, "SignalPost", x + side * (halfGate + 9), 9, WALL_Z + 8, 1, 18, 1, rgb(40, 42, 48), Enum.Material.Metal)
				ball(
					castle,
					"SignalLamp",
					x + side * (halfGate + 9),
					19,
					WALL_Z + 8.4,
					4,
					if side < 0 then rgb(255, 70, 60) else rgb(80, 240, 130),
					NEON
				)
				tilt(
					block(castle, "SignalArm", x + side * (halfGate + 12.5), 15.5, WALL_Z + 8.4, 8, 1.6, 0.5, rgb(240, 240, 236), PLASTIC),
					side * 18
				)
			end
			for n = 0, 9 do
				block(scene, "Sleeper", x, 0.28, WALL_Z + (n + 0.5) * length / 10, 13, 0.4, 2, rgb(96, 70, 50), Enum.Material.Wood)
			end
		end,
		-- 바닷속: 문 위에 부채꼴 큰 조개와 진주, 양옆에 물풀, 뒤에는 거대한 산호 숲
		[7] = function(castle, scene, _look, x, halfGate, def)
			for n = -3, 3 do
				local part = block(
					castle,
					"Shell",
					x,
					def.wallH + 9,
					WALL_Z - 1,
					8,
					22,
					3,
					if n % 2 == 0 then rgb(255, 176, 160) else rgb(255, 222, 204),
					PLASTIC
				)
				part.CFrame = CFrame.new(x, def.wallH + 2, WALL_Z - 1 - math.abs(n) * 0.2)
					* CFrame.Angles(0, 0, -n * math.rad(25))
					* CFrame.new(0, 11, 0)
			end
			ball(castle, "GreatPearl", x, def.wallH + 6, WALL_Z + 3, 11, rgb(255, 250, 252), NEON)
			for _, side in { -1, 1 } do
				for n = 0, 2 do
					tilt(
						block(
							castle,
							"Kelp",
							x + side * (halfGate + 6 + n * 3),
							8 + n * 2.5,
							WALL_Z + 5,
							1.6,
							16 + n * 5,
							0.6,
							rgb(50, 168, 96),
							PLASTIC
						),
						side * (n * 9 - 8)
					)
				end
			end
			for n = 0, 5 do
				local cx = x + (n - 2.5) * 21
				local height = 58 + (n * 37 % 30)
				local color = ({ rgb(255, 120, 140), rgb(255, 184, 84), rgb(196, 110, 214) })[n % 3 + 1]
				post(scene, "CoralTrunk", cx, height / 2, WALL_Z - 46, 9, height, color, PLASTIC)
				tilt(post(scene, "CoralArm", cx + 9, height * 0.72, WALL_Z - 46, 6, height * 0.5, color, PLASTIC), 34)
				tilt(post(scene, "CoralArm", cx - 9, height * 0.82, WALL_Z - 46, 6, height * 0.5, color, PLASTIC), -34)
			end
		end,
		-- 구름: 성 밑과 뒤의 구름바다, 문 위에 걸린 무지개
		[8] = function(castle, scene, _look, x, _halfGate, def)
			local colors = { rgb(255, 96, 96), rgb(255, 206, 70), rgb(96, 210, 130), rgb(90, 160, 255) }
			for ring, color in colors do
				local radius = def.castleW * 0.47 - ring * 4.2
				for n = 0, 8 do
					local angle = math.rad(10 + n * 20)
					local part = ghost(
						block(
							scene,
							"Rainbow",
							x + math.cos(angle) * radius,
							def.wallH * 0.75 + math.sin(angle) * radius,
							WALL_Z - 24,
							4.2,
							radius * 0.37,
							2,
							color,
							NEON
						)
					)
					part.Transparency = 0.25
					part.CFrame = CFrame.new(part.Position) * CFrame.Angles(0, 0, angle)
				end
			end
			for n = 0, 8 do
				local cx = x + (n - 4) * 15
				local big = 26 + (n * 13 % 12)
				ghost(egg(scene, "CloudSea", cx, 3, WALL_Z - 34, big, 20, 26, rgb(246, 250, 255), PLASTIC))
				if n ~= 4 and n ~= 3 and n ~= 5 then
					ghost(egg(castle, "CloudFoot", cx, 2, WALL_Z + 5, big * 0.66, 10, 12, rgb(255, 255, 255), PLASTIC))
				end
			end
			for _, side in { -1, 1 } do
				ghost(egg(scene, "CloudIsle", x + side * 44, def.towerH + 30, WALL_Z - 20, 40, 13, 22, rgb(255, 255, 255), PLASTIC))
			end
		end,
		-- 불의 산: 성 뒤에 솟은 화산, 흘러내리는 용암, 문 앞의 용암 강
		[9] = function(castle, scene, _look, x, halfGate, def)
			local backZ = WALL_Z - 76
			for layer = 0, 5 do
				local w = 120 - layer * 18
				local shade = rgb(70 - layer * 3, 54 - layer * 2, 54)
				post(scene, "Volcano", x, 12 + layer * 24, backZ, w, 24, shade, Enum.Material.Basalt)
				-- 층마다 앞면에 용암 세 줄기. 산 둘레를 따라 놓아 비탈을 타고 흐르는 것처럼 보인다.
				for n = -1, 1 do
					local angle = n * 0.62 + layer * 0.05
					ghost(
						block(
							scene,
							"LavaFall",
							x + math.sin(angle) * w / 2,
							12 + layer * 24,
							backZ + math.cos(angle) * w / 2,
							9 - layer,
							24.4,
							2.4,
							rgb(255, 104, 24),
							NEON
						)
					)
				end
			end
			post(scene, "Crater", x, 145.5, backZ, 27, 3, rgb(255, 190, 70), NEON)
			local eruption = ghost(block(scene, "Eruption", x, 148, backZ, 10, 0.4, 10, rgb(255, 190, 70), NEON))
			plume(eruption, rgb(110, 84, 80), 30, 8, 26, 5, 0)
			for _, side in { -1, 1 } do
				block(
					castle,
					"WallLava",
					x + side * (halfGate + 7),
					def.wallH / 2,
					WALL_Z + 0.3,
					2.4,
					def.wallH,
					0.7,
					rgb(255, 120, 30),
					NEON
				)
				ghost(block(scene, "LavaRiver", x + side * (def.castleW / 2 - 12), 0.35, WALL_Z + 32, 9, 0.3, 58, rgb(255, 116, 30), NEON))
			end
		end,
		-- 밤하늘: 성 뒤에 걸린 커다란 달, 공중의 별과 별자리, 바닥의 별빛 길
		[10] = function(_castle, scene, _look, x, halfGate, def)
			ghost(disc(scene, "MoonHalo", x, def.wallH + 34, WALL_Z - 44, 112, 2, rgb(120, 116, 214), NEON)).Transparency = 0.55
			ghost(disc(scene, "GreatMoon", x, def.wallH + 34, WALL_Z - 42, 92, 2, rgb(255, 244, 204), NEON))
			for _, spot in { { -20, 14, 20 }, { 16, 22, 13 }, { 24, -4, 17 }, { -4, 30, 9 }, { -30, -8, 11 } } do
				ghost(disc(scene, "MoonSpot", x + spot[1], def.wallH + 34 + spot[2], WALL_Z - 40.8, spot[3], 0.6, rgb(232, 214, 160), NEON))
			end
			-- 별자리 둘: 왼쪽은 국자, 오른쪽은 화살. 이웃한 별끼리 가는 빛줄로 잇는다.
			local charts = {
				{ { -100, 128 }, { -90, 138 }, { -79, 137 }, { -69, 128 }, { -53, 130 }, { -51, 117 }, { -66, 114 }, { -69, 128 } },
				{ { 46, 120 }, { 60, 129 }, { 74, 138 }, { 88, 147 }, { 77, 148 }, { 88, 147 }, { 86, 136 } },
			}
			for _, chart in charts do
				local last: Vector3? = nil
				for n, spot in chart do
					local at = Vector3.new(x + spot[1], spot[2], WALL_Z - 46)
					local size = 2.6 + n % 3 * 0.7
					local star = ghost(block(scene, "SkyStar", at.X, at.Y, at.Z, size, size, 1, rgb(255, 252, 226), NEON))
					star.CFrame *= CFrame.Angles(0, 0, math.pi / 4)
					if last then
						local link = ghost(block(scene, "StarLink", 0, 0, 0, 0.45, 0.45, (at - last).Magnitude, rgb(150, 160, 255), NEON))
						link.CFrame = CFrame.lookAt((at + last) / 2, at)
						link.Transparency = 0.4
					end
					last = at
				end
			end
			for _, side in { -1, 1 } do
				block(scene, "StarRoad", x + side * (halfGate + 1), 0.3, WALL_Z + 32, 1, 0.3, 60, rgb(190, 190, 255), NEON)
			end
		end,
	}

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

	-- 화면 쪽이 성벽을 칸으로 바꾸기 전에, 벽 조각이 다 왔는지 견주는 수
	castle:SetAttribute("WallPieces", 2 + 1 + count + 1)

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
	block(castle, "FrameTop", x, def.gateH + 1, WALL_Z + 0.5, def.gateW + 4, 2, 1.1, look.trim, look.wallMaterial)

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
		buildTower(castle, index, look, x + side * (halfW - def.towerW / 2), def.towerW, def.towerH, side)
	end

	-- 횃불과 안내판
	local torchY = math.min(def.gateH * 0.55, 11)
	for _, side in { -1, 1 } do
		buildTorch(castle, x + side * (def.gateW / 2 + 4), torchY)
	end
	buildSign(castle, index, look)
	CastleDetail.castle(castle, index)
	local dress = DRESS[index]
	if dress then
		local scene = folder(world, "Scene" .. index)
		dress(castle, scene, look, x, def.gateW / 2, def)
		-- 성벽 앞에 선 장식은 화살과 사람을 막지 않는다.
		for _, group in { castle, scene } do
			for _, item in group:GetChildren() do
				if item:IsA("BasePart") and item.Position.Z > WALL_Z + 3.2 then
					item.CanCollide = false
					item.CanQuery = false
				end
			end
		end
	end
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
	local pole = block(world, "GuidePost", Layout.SPAWN_X + 16, 3, Layout.SPAWN_Z - 14, 0.8, 6, 0.8, rgb(110, 80, 52), Enum.Material.Wood)
	local board = Instance.new("BillboardGui")
	board.Name = "Guide"
	board.Size = UDim2.fromScale(20, 9)
	board.StudsOffset = Vector3.new(0, 8, 0)
	board.MaxDistance = 150
	board.LightInfluence = 0
	board.Parent = pole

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
	if rng:NextNumber() < 0.35 then
		-- 키 크고 짙은 침엽수
		local pine = green:Lerp(rgb(30, 84, 62), 0.6)
		block(parent, "Trunk", x, 2.5, z, 1.4, 5, 1.4, rgb(98, 72, 50), Enum.Material.Wood)
		egg(parent, "Leaves", x, height * 0.9, z, crown * 0.85, height * 1.2, crown * 0.85, pine, Enum.Material.Grass)
		egg(parent, "Leaves", x, height * 1.45, z, crown * 0.55, height * 1.1, crown * 0.55, pine, Enum.Material.Grass)
		return
	end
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
	for _ = 1, 66 do
		local x, z = rng:NextNumber(minX, maxX), rng:NextNumber(roadEdge + 8, Layout.ISLAND_MAX_Z - 8)
		if not CastleDetail.taken(x, z) then
			buildTree(decor, rng, x, z)
		end
	end
	for _ = 1, 30 do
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

	-- 성 뒤의 산. 6번 성부터는 성마다 제 배경이 있으므로 세우지 않는다.
	local x = Layout.ISLAND_MIN_X + 20
	local lastMountain = Layout.stageX(6) - Config.Stages[6].castleW / 2 - 20
	while x < lastMountain do
		local height = rng:NextNumber(70, 130)
		local z = rng:NextNumber(-108, -98)
		local stone = rgb(rng:NextInteger(84, 100), rng:NextInteger(96, 112), rng:NextInteger(88, 104))
		CastleDetail.mountain(decor, x, z, height, stone)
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
	FieldWorld.build(world)
	GiantWorld.build(world)
	buildSpawn(world)
	buildDecor(world)
	CastleDetail.island(world)
	Yards.build(world)
	Shade.apply(world)

	world.Parent = Workspace
	setupLighting()
end

return WorldBuilder
