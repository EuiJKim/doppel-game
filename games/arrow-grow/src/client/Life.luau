--!strict
-- 살아 움직이는 섬: 깃발의 물결, 새 떼, 구름, 풍차 날개, 모닥불, 길가의 양. 내 화면에만 그린다.
--   파트는 모두 60개까지 미리 만들어 돌려 쓰고, 한 프레임에 한 번 모아서 옮긴다.
--   멀어서 안 보이는 것은 멈추고, 움직임을 줄여 달라는 사람에게는 모두 가만히 둔다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Layout = require(Shared:WaitForChild("Layout"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Rubble = require(script.Parent:WaitForChild("Rubble"))

local Life = {}

Life.MAX_PARTS = 60
Life.FLOCK_EVERY = 40 -- 새 떼가 지나가는 간격(초)

local FLAG_RANGE = 150 -- 이 안의 깃발만 물결친다
local FLAGS = 4 -- 물결치는 깃발 수(가까운 두 성의 탑 둘씩)
local STRIPS = 3 -- 깃발 하나의 토막
local BIRDS = 8
local BIRD_SECONDS = 11 -- 떼가 지나가는 시간
local BURST_SECONDS = 5 -- 성이 무너져 놀란 떼가 흩어지는 시간
local CLOUDS = 6
local CLOUD_SPAN = 760 -- 구름은 카메라를 가운데 두고 이 폭 안에서 돈다
local CLOUD_STEP = 0.1 -- 구름은 멀어서 1초에 10번만 옮겨도 매끄럽다
local SIGHT_RANGE = 170 -- 풍차와 모닥불과 양은 이 안에서만 움직인다
local SHEEP = 3

type Flag = { strips: { Part }, source: BasePart? }

local home: Folder? = nil
local clock = 0
local beat = 0 -- 몇 번째 프레임인가
local drift = 0 -- 구름이 흐른 시간. 움직임을 줄이면 멈춘다
local parts: { BasePart } = {}
local frames: { CFrame } = {}
local flags: { Flag } = {}
local wings: { Part } = {}
local clouds: { Part } = {}
local sails: { Part } = {}
local flames: { Part } = {}
local flock: { Part } = {}
local cloudTimer = 0
local flagTimer = 0
local nextPass = 8 -- 접속하고 처음 지나가는 때
local flying = 0 -- 날기 시작한 뒤의 시간. 0이면 쉬는 중
local flySeconds = BIRD_SECONDS
local burstFrom: Vector3? = nil
local passX = 0
local stillPlaced = false
local ruined: { [number]: boolean } = {}

local function push(part: BasePart, cf: CFrame)
	table.insert(parts, part)
	table.insert(frames, cf)
end

local function make(name: string, size: Vector3, color: Color3, material: Enum.Material, round: boolean?): Part
	local part = DebrisPool.newPart(name)
	part.Size = size
	part.Color = color
	part.Material = material
	if round then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	end
	part.Parent = home
	return part
end

local function build()
	local folder = Instance.new("Folder")
	folder.Name = "ArrowLife"
	folder.Parent = Workspace
	home = folder
	local plastic, neon = Enum.Material.SmoothPlastic, Enum.Material.Neon
	local white = Color3.fromRGB(250, 252, 255)
	for n = 1, FLAGS do
		local strips: { Part } = {}
		for k = 1, STRIPS do
			strips[k] = make("FlagStrip", Vector3.new(1.8, 3, 0.25), white, Enum.Material.Fabric)
		end
		flags[n] = { strips = strips, source = nil }
	end
	for n = 1, BIRDS * 2 do
		wings[n] = make("Wing", Vector3.new(2.6, 0.25, 1.1), white, plastic)
	end
	for n = 1, CLOUDS * 3 do
		local big = if n % 3 == 1 then 1 else 0.62
		clouds[n] = make("Cloud", Vector3.new(50, 24, 30) * big, white, plastic, true)
		clouds[n].Transparency = 0.12
	end
	for n = 1, 2 do
		sails[n] = make("Sail", Vector3.new(3, 27, 0.4), Color3.fromRGB(250, 244, 226), Enum.Material.Fabric)
	end
	for n = 1, 2 do
		flames[n] = make(
			"CampFlame",
			Vector3.new(1.9, 3.4, 1.9) * (if n == 1 then 1 else 0.62),
			if n == 1 then Color3.fromRGB(255, 138, 40) else Color3.fromRGB(255, 226, 110),
			neon,
			true
		)
	end
	for n = 1, SHEEP * 2 do
		local body = n % 2 == 1
		flock[n] = make(
			"Sheep",
			if body then Vector3.new(4.4, 3.4, 3.2) else Vector3.new(1.7, 1.9, 1.6),
			if body then Color3.fromRGB(248, 244, 234) else Color3.fromRGB(62, 54, 56),
			if body then Enum.Material.Fabric else plastic,
			true
		)
	end
end

function Life.folder(): Folder
	if not home or not home.Parent then
		flags, wings, clouds, sails, flames, flock = {}, {}, {}, {}, {}, {}
		stillPlaced = false
		build()
	end
	return home :: Folder
end

-- 성마다 하늘의 것들도 빛깔이 다르다: 새는 갈매기, 까마귀, 금빛 새 ... 바닷속에서는 물고기, 불의 산에서는 재 빛 박쥐.
local BIRD_COLORS = {
	Color3.fromRGB(250, 252, 255),
	Color3.fromRGB(44, 48, 60),
	Color3.fromRGB(255, 214, 96),
	Color3.fromRGB(150, 232, 255),
	Color3.fromRGB(140, 214, 110),
	Color3.fromRGB(240, 240, 244),
	Color3.fromRGB(255, 150, 70),
	Color3.fromRGB(255, 255, 255),
	Color3.fromRGB(70, 48, 50),
	Color3.fromRGB(206, 200, 255),
}
local CLOUD_COLORS = {
	Color3.fromRGB(252, 254, 255),
	Color3.fromRGB(206, 212, 222),
	Color3.fromRGB(255, 218, 186),
	Color3.fromRGB(226, 244, 255),
	Color3.fromRGB(236, 250, 232),
	Color3.fromRGB(244, 232, 218),
	Color3.fromRGB(150, 224, 232),
	Color3.fromRGB(255, 255, 255),
	Color3.fromRGB(126, 92, 88),
	Color3.fromRGB(84, 84, 146),
}

function Life.sky(stage: number)
	Life.folder()
	local body = Layout.slot(stage)
	for _, wing in wings do
		wing.Color = BIRD_COLORS[body]
	end
	for _, cloud in clouds do
		cloud.Color = CLOUD_COLORS[body]
	end
end

----------------------------------------------------------------------------------------------------

-- 가까운 두 성의 깃발을 찾아 토막으로 바꾼다. 서버의 깃발은 내 화면에서만 숨긴다.
local function findFlags(cameraX: number)
	local world = Workspace:FindFirstChild("ArrowWorld")
	local near: { { stage: number, gap: number } } = {}
	for stage = 1, Config.TIERS do
		table.insert(near, { stage = stage, gap = math.abs(cameraX - Layout.stageX(stage)) })
	end
	table.sort(near, function(a, b): boolean
		return a.gap < b.gap
	end)
	local found: { BasePart } = {}
	for n = 1, 2 do
		local castle = world and world:FindFirstChild("Castle" .. near[n].stage)
		if castle and near[n].gap < FLAG_RANGE and not Rubble.isRuined(near[n].stage) then
			for _, item in castle:GetChildren() do
				if item.Name == "Flag" and item:IsA("BasePart") and #found < FLAGS then
					table.insert(found, item)
				end
			end
		end
	end
	for n, flag in flags do
		local source = found[n]
		if flag.source ~= source then
			local old = flag.source
			if old and not table.find(found, old) then
				old.LocalTransparencyModifier = 0
			end
			flag.source = source
			for _, strip in flag.strips do
				if source then
					strip.Size = Vector3.new(source.Size.X / STRIPS + 0.1, source.Size.Y, source.Size.Z)
				else
					push(strip, DebrisPool.PARK)
				end
			end
		end
		if source then
			source.LocalTransparencyModifier = 1
			for k, strip in flag.strips do
				strip.Color = source.Color:Lerp(Color3.new(0, 0, 0), (k - 1) * 0.07)
			end
		end
	end
end

local function stepFlags(still: boolean)
	for n, flag in flags do
		local source = flag.source
		if not source then
			continue
		end
		-- 깃대 쪽 끝에서 시작해 토막마다 조금씩 늦게 꺾인다(6도에서 커진다).
		local joint = source.CFrame * CFrame.new(-source.Size.X / 2, 0, 0)
		local long = source.Size.X / STRIPS
		for k, strip in flag.strips do
			local turn = if still then 0 else math.sin(clock * math.pi * 1.6 - k * 1.1 + n) * (0.08 + k * 0.1)
			joint *= CFrame.Angles(0, turn, turn * 0.12)
			push(strip, joint * CFrame.new(long / 2, 0, 0))
			joint *= CFrame.new(long, 0, 0)
		end
	end
end

local function startFlight(x: number, from: Vector3?)
	flying = 1e-3
	passX = x
	burstFrom = from
	flySeconds = if from then BURST_SECONDS else BIRD_SECONDS
end

local function stepBirds(dt: number, cameraX: number)
	if flying == 0 then
		nextPass -= dt
		if nextPass <= 0 then
			nextPass = Life.FLOCK_EVERY
			startFlight(cameraX, nil)
		end
		return
	end
	flying += dt
	local done = flying >= flySeconds
	local touch = InputMode.get() == "touch"
	local share = if DebrisPool.crowded then 4 else 2
	for bird = 1, BIRDS do
		if touch and not done and (beat + bird) % share ~= 0 then
			continue -- 먼 하늘의 새는 반씩, 탑이 무너지는 동안은 넷에 하나씩 번갈아 옮긴다
		end
		local at, ahead
		if burstFrom then
			-- 놀란 떼: 성 꼭대기에서 부챗살로 치솟아 멀어진다.
			local angle = (bird - 0.5) / BIRDS * math.pi
			local way = Vector3.new(math.cos(angle) * 1.2, 0.75 + math.sin(bird * 3) * 0.2, -0.35 - math.sin(angle) * 0.5)
			at = burstFrom + Vector3.new(math.cos(angle) * 14, bird % 3 * 2, 0) + way * (flying * 26)
			ahead = way
		else
			-- 지나가는 떼: 성 뒤 하늘을 V 자로 가로지른다.
			local along = flying / flySeconds
			local row = (bird // 2)
			local side = if bird % 2 == 0 then 1 else -1
			at = Vector3.new(
				passX + (along - 0.5) * 520 - row * 7,
				84 + math.sin(along * 6 + bird) * 3 + row * 1.5,
				Layout.WALL_Z - 34 + side * row * 5
			)
			ahead = Vector3.new(1, 0.04, 0)
		end
		local flap = math.sin(clock * 11 + bird * 1.7) * 0.65
		local body = CFrame.lookAt(at, at + ahead)
		for side = -1, 1, 2 do
			local wing = wings[bird * 2 - (if side < 0 then 1 else 0)]
			push(wing, if done then DebrisPool.PARK else body * CFrame.Angles(0, 0, side * flap) * CFrame.new(side * wing.Size.X / 2, 0, 0))
		end
	end
	if done then
		flying = 0
	end
end

-- only 를 주면 그 덩이 하나만 옮긴다.
local function placeClouds(cameraX: number, only: number?)
	for n, cloud in clouds do
		local group = (n - 1) // 3
		if only and group ~= only then
			continue
		end
		local part = (n - 1) % 3
		local start = group * CLOUD_SPAN / CLOUDS + drift * (1.6 + group % 3 * 0.5)
		local x = (start - cameraX) % CLOUD_SPAN - CLOUD_SPAN / 2 + cameraX
		local y = 138 + group * 37 % 46
		local z = if group % 2 == 0 then -210 - group * 53 % 90 else 280 + group * 53 % 90 -- 성 뒤와 바다 위에 번갈아
		local side = if part == 0 then 0 elseif part == 1 then -24 else 25
		push(cloud, CFrame.new(x + side, y - (if part == 0 then 0 else 4.5), z + part * 4))
	end
end

-- 볼거리는 서버가 세운 것의 자리를 그대로 찾아 쓴다.
local spots: { [string]: Vector3 } = {}
local function spotOf(name: string): Vector3?
	if spots[name] then
		return spots[name]
	end
	local world = Workspace:FindFirstChild("ArrowWorld")
	local sights = world and world:FindFirstChild("Sights")
	local part = sights and sights:FindFirstChild(name)
	if part and part:IsA("BasePart") then
		spots[name] = part.Position
	end
	return spots[name]
end

local function stepSights(cameraX: number, still: boolean)
	local hub = spotOf("MillHub")
	if hub and math.abs(hub.X - cameraX) < SIGHT_RANGE then
		for n, sail in sails do
			push(
				sail,
				CFrame.new(hub.X, hub.Y, hub.Z - 1.8 - n * 0.2)
					* CFrame.Angles(0, 0, (if still then 0.5 else clock * 0.5) + n * math.pi / 2)
			)
		end
	end
	local fire = spotOf("FireRing")
	if fire and math.abs(fire.X - cameraX) < SIGHT_RANGE then
		for n, flame in flames do
			local lick = if still then 0 else math.sin(clock * 5 + n * 2) -- 모양만 흔들리고 밝기는 그대로다
			push(flame, CFrame.new(fire.X + lick * 0.1, fire.Y + 2 + lick * 0.14, fire.Z) * CFrame.Angles(lick * 0.1, 0, lick * 0.14))
		end
	end
	for n = 1, SHEEP do
		local post = Vector3.new(Layout.stageX(1) + 16 + n * 12, 0, 46 + n * 11 % 16)
		if math.abs(post.X - cameraX) < SIGHT_RANGE then
			-- 몇 걸음 걷고 쉬기를 되풀이한다.
			local t = if still then 0 else clock + n * 5
			local walk = math.sin(t * 0.25)
			local hop = math.abs(math.sin(t * 3)) * 0.35 * math.max(0, math.cos(t * 0.5))
			local facing = if math.cos(t * 0.25) >= 0 then 1 else -1
			local at = post + Vector3.new(walk * 7, 1.9 + hop, 0)
			push(flock[n * 2 - 1], CFrame.new(at))
			push(flock[n * 2], CFrame.new(at + Vector3.new(facing * 2.3, 0.5 - math.max(0, -math.cos(t * 0.5)) * 1.3, 0)))
		end
	end
end

-- 성이 무너지면 새 떼가 놀라 날아오른다.
local function watchRuins(cameraX: number)
	for stage = 1, Config.TIERS do
		local now = Rubble.isRuined(stage)
		if now and not ruined[stage] and math.abs(cameraX - Layout.stageX(stage)) < Rubble.FAR and not ClientState.reduced() then
			startFlight(Layout.stageX(stage), Vector3.new(Layout.stageX(stage), Config.Stages[stage].wallH + 8, Layout.WALL_Z - 12))
		end
		ruined[stage] = now
	end
end

function Life.step(dt: number, cameraX: number)
	clock += dt
	Life.folder()
	beat += 1
	local touch = InputMode.get() == "touch"
	local still = ClientState.reduced()
	drift += if still then 0 else dt
	watchRuins(cameraX)
	flagTimer -= dt
	if flagTimer <= 0 then
		flagTimer = 0.25
		findFlags(cameraX)
		if still then
			stillPlaced = false -- 가만히 있어도 깃발이 바뀌었으면 제자리에 놓는다
		end
	end
	if not still or not stillPlaced then
		stepFlags(still)
		stepSights(cameraX, still)
		cloudTimer -= dt
		if touch and not still then
			-- 휴대전화: 한 프레임에 한 덩이씩 돌아가며 옮긴다. 저마다 옮기는 때는 1초에 10번 그대로다.
			placeClouds(cameraX, beat % CLOUDS)
		elseif cloudTimer <= 0 or still then
			cloudTimer = CLOUD_STEP
			placeClouds(cameraX)
		end
		stillPlaced = still
	end
	if not still or flying > 0 then
		stepBirds(dt, cameraX)
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(parts)
		table.clear(frames)
	end
end

return Life
