--!strict
-- 한 판의 그림: 보스와 네 공격의 알림, 지나가는 모습, 부서지는 모습.
-- 규칙(DuelRules)의 상태를 읽어 그리기만 하고 바꾸지 않는다. 알림은 모두 바닥에 그린다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DuelConfig = require(Shared:WaitForChild("DuelConfig"))
local DuelHazard = require(Shared:WaitForChild("DuelHazard"))
local DuelRules = require(Shared:WaitForChild("DuelRules"))
local Theme = require(Shared:WaitForChild("Theme"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local BossModel = require(script.Parent:WaitForChild("BossModel"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local DuelView = {}

type Hazard = DuelHazard.Hazard

local C = Theme.Duel
local A, ARENA, BOSS = DuelConfig.Attack, DuelConfig.Arena, DuelConfig.Boss
local METAL, NEON, SLATE = Enum.Material.Metal, Enum.Material.Neon, Enum.Material.Slate
local PARK = DebrisPool.PARK
local ALONG_Y = CFrame.Angles(0, 0, math.pi / 2)
local ALONG_Z = CFrame.Angles(0, math.pi / 2, 0)

-- 바닥 그림의 높이. 서로 겹쳐 깜빡이지 않게 조금씩 띄운다.
local Y_EDGE, Y_LANE, Y_STEAM, Y_SHADE, Y_CORE = 0.1, 0.13, 0.17, 0.21, 0.26

local CARS = 3 -- 열차 한 대 = 기관차와 두 칸
local CAR_LENGTH = A.train.length / CARS

type Car = { parts: { { part: Part, cf: CFrame } }, crashed: boolean }
type Train = { hazard: Hazard?, lane: Part, lamp: Part, cars: { Car } }
type Rock = { hazard: Hazard?, shade: Part, core: Part, ball: Part, cracks: { Part } }
type Steam = { hazard: Hazard?, disc: Part, core: Part, column: { Part }, burstAt: number }

local root: Folder? = nil
local model: BossModel.Model? = nil
local trains: { Train } = {}
local rocks: { Rock } = {}
local steams: { Steam } = {}
local edges: { Part } = {}
local sweep: Part? = nil

local parts: { BasePart } = {}
local frames: { CFrame } = {}
local clock = 0
local frame = CFrame.new(BossModel.FOOT)
local kneel = 0
local flinch = 0
local lastHit = Vector3.zero
local armHazard: Hazard? = nil
local armIndex = 0
local winAt: number? = nil
local winStep = 0
local gone = false

local function push(part: BasePart, cf: CFrame)
	table.insert(parts, part)
	table.insert(frames, cf)
end

local function flat(name: string, shape: Enum.PartType, color: Color3): Part
	local part = DebrisPool.newPart(name)
	part.Shape = shape
	part.Color = color
	part.Material = NEON
	part.Transparency = 1
	part.Parent = root
	return part
end

local function world(x: number, y: number, z: number): Vector3
	return DuelConfig.world(x, y, z)
end

----------------------------------------------------------------------------------------------------
-- 미리 만들어 두기

local function buildTrain(home: Instance): Train
	local lane = flat("Lane", Enum.PartType.Block, C.train)
	lane.Size = Vector3.new(A.train.halfWidth * 2, 0.08, ARENA.depth)
	local lamp = flat("TunnelLamp", Enum.PartType.Ball, Color3.fromRGB(255, 236, 170))
	lamp.Size = Vector3.one * 3
	local cars: { Car } = {}
	for index = 1, CARS do
		local car: Car = { parts = {}, crashed = false }
		local function add(shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material)
			local part = DebrisPool.newPart("Train")
			part.Shape = shape
			part.Size = size
			part.Color = color
			part.Material = material
			part.CastShadow = true
			part.Parent = home
			table.insert(car.parts, { part = part, cf = cf })
		end
		local w = A.train.halfWidth * 2
		if index == 1 then
			-- 기관차: 앞(+Z)이 부딪히는 쪽
			add(Enum.PartType.Cylinder, Vector3.new(6, 5.4, 5.4), CFrame.new(0, 3.9, 0.9) * ALONG_Z, C.iron, METAL)
			add(Enum.PartType.Block, Vector3.new(w, 1.6, 7.8), CFrame.new(0, 1.1, 0), C.red, METAL)
			add(Enum.PartType.Block, Vector3.new(w * 0.92, 6, 2.2), CFrame.new(0, 4.4, -2.8), C.red, METAL)
			add(Enum.PartType.Cylinder, Vector3.new(2.2, 1.6, 1.6), CFrame.new(0, 7.3, 2.2) * ALONG_Y, C.brass, METAL)
			add(Enum.PartType.Cylinder, Vector3.new(0.5, 2.4, 2.4), CFrame.new(0, 4.4, 4) * ALONG_Z, Color3.fromRGB(255, 236, 170), NEON)
			add(Enum.PartType.Block, Vector3.new(w * 0.9, 2, 1.2), CFrame.new(0, 1, 3.9) * CFrame.Angles(-0.6, 0, 0), C.brass, METAL)
		else
			local color = if index == 2 then Color3.fromRGB(246, 214, 150) else Color3.fromRGB(44, 120, 104)
			add(
				Enum.PartType.Block,
				Vector3.new(w * 0.94, 4.6, CAR_LENGTH - 0.6),
				CFrame.new(0, 3.6, 0),
				color,
				Enum.Material.SmoothPlastic
			)
			add(Enum.PartType.Block, Vector3.new(w, 1.2, CAR_LENGTH - 0.4), CFrame.new(0, 0.9, 0), C.iron, METAL)
			add(Enum.PartType.Block, Vector3.new(w * 0.98, 0.5, CAR_LENGTH - 0.4), CFrame.new(0, 6.1, 0), C.red, METAL)
		end
		cars[index] = car
	end
	return { hazard = nil, lane = lane, lamp = lamp, cars = cars }
end

local function buildRock(home: Instance): Rock
	local shade = flat("RockShade", Enum.PartType.Cylinder, C.boulder)
	local core = flat("RockCore", Enum.PartType.Cylinder, C.dark)
	core.Material = Enum.Material.SmoothPlastic
	local ball = DebrisPool.newPart("Rock")
	ball.Shape = Enum.PartType.Ball
	ball.Color = C.coal
	ball.Material = SLATE
	ball.CastShadow = true
	ball.Parent = home
	local cracks: { Part } = {}
	for index = 1, 3 do
		local crack = DebrisPool.newPart("Crack")
		crack.Shape = Enum.PartType.Cylinder
		crack.Color = C.fire
		crack.Material = NEON
		crack.Parent = home
		cracks[index] = crack
	end
	return { hazard = nil, shade = shade, core = core, ball = ball, cracks = cracks }
end

local function buildSteam(home: Instance): Steam
	local column: { Part } = {}
	for index = 1, 3 do
		local puff = DebrisPool.newPart("Puff")
		puff.Shape = Enum.PartType.Cylinder
		puff.Color = C.steam
		puff.Material = Enum.Material.SmoothPlastic
		puff.Transparency = 1
		puff.Parent = home
		column[index] = puff
	end
	return {
		hazard = nil,
		disc = flat("SteamDisc", Enum.PartType.Cylinder, C.steam),
		core = flat("SteamCore", Enum.PartType.Cylinder, C.steam),
		column = column,
		burstAt = -1,
	}
end

function DuelView.start()
	if root then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "DuelView"
	folder.Parent = Workspace
	root = folder
	model = BossModel.build(folder)
	for index = 1, 5 do
		trains[index] = buildTrain(folder)
	end
	for index = 1, 10 do
		rocks[index] = buildRock(folder)
	end
	for index = 1, 7 do
		steams[index] = buildSteam(folder)
	end
	for index = 1, 2 do
		local edge = flat("ArmEdge", Enum.PartType.Block, C.arm)
		edge.Size = Vector3.new(4, 0.08, ARENA.depth)
		edges[index] = edge
	end
	local line = flat("ArmSweep", Enum.PartType.Block, C.arm)
	line.Size = Vector3.new(A.arm.halfWidth * 2, 0.08, ARENA.depth)
	sweep = line
end

----------------------------------------------------------------------------------------------------
-- 공격 하나하나

local function freeTrain(train: Train)
	train.hazard = nil
	train.lane.Transparency = 1
	train.lamp.Transparency = 1
	push(train.lane, PARK)
	push(train.lamp, PARK)
	for _, car in train.cars do
		for _, item in car.parts do
			push(item.part, PARK)
		end
	end
end

local function freeRock(rock: Rock)
	rock.hazard = nil
	push(rock.shade, PARK)
	push(rock.core, PARK)
	push(rock.ball, PARK)
	for _, crack in rock.cracks do
		push(crack, PARK)
	end
end

local function freeSteam(steam: Steam)
	steam.hazard = nil
	steam.burstAt = -1
	push(steam.disc, PARK)
	push(steam.core, PARK)
	for _, puff in steam.column do
		push(puff, PARK)
	end
end

local function disc(part: Part, x: number, y: number, z: number, radius: number, clear: number)
	part.Size = Vector3.new(0.08, radius * 2, radius * 2)
	part.Transparency = clear
	push(part, CFrame.new(world(x, y, z)) * ALONG_Y)
end

local function drawTrain(train: Train, hazard: Hazard, now: number)
	local ready = math.clamp((now - hazard.warnAt) / (hazard.from - hazard.warnAt), 0, 1)
	if now > hazard.till then
		freeTrain(train)
		return
	end
	train.lane.Transparency = 0.72 - 0.34 * ready
	push(train.lane, CFrame.new(world(hazard.x, Y_LANE, ARENA.depth / 2)))
	local head = DuelHazard.trainHead(hazard, now)
	if now < hazard.from then
		-- 굴속에서 앞 등이 다가온다
		train.lamp.Transparency = 0.5 - 0.5 * ready
		train.lamp.Size = Vector3.one * (1.2 + 2.4 * ready)
		push(train.lamp, CFrame.new(world(hazard.x, 4.4, -14.5 + 1.5 * ready)))
		return
	end
	train.lamp.Transparency = 1
	for index, car in train.cars do
		local front = head - (index - 1) * CAR_LENGTH
		if front >= ARENA.depth then
			if not car.crashed then
				car.crashed = true
				DuelView.crash(hazard, index)
			end
			for _, item in car.parts do
				push(item.part, PARK)
			end
		else
			local at = CFrame.new(world(hazard.x, 0, front - CAR_LENGTH / 2))
			for _, item in car.parts do
				push(item.part, at * item.cf)
			end
		end
	end
end

-- 바위가 지금 있는 자리(경기장 좌표의 세계 자리). 보스의 입에서 나와 높이 솟았다가 떨어진다.
function DuelView.rockAt(hazard: Hazard, now: number): Vector3
	local a = math.clamp((now - hazard.warnAt) / (hazard.from - hazard.warnAt), 0, 1)
	local from = world(0, 13, -4)
	local to = world(hazard.x, 3, hazard.z)
	local flatPart = from:Lerp(to, 1 - (1 - a) * (1 - a)) -- 먼저 내 위로 날아와서 떨어진다
	return Vector3.new(flatPart.X, from.Y + (to.Y - from.Y) * a * a + 4 * a * (1 - a) * 9, flatPart.Z)
end

local function drawRock(rock: Rock, hazard: Hazard, now: number)
	if hazard.gone or now > hazard.from then
		freeRock(rock)
		return
	end
	local a = math.clamp((now - hazard.warnAt) / (hazard.from - hazard.warnAt), 0, 1)
	local radius = A.boulder.radius
	disc(rock.shade, hazard.x, Y_SHADE, hazard.z, radius, 0.66 - 0.26 * a)
	disc(rock.core, hazard.x, Y_CORE, hazard.z, radius * (1 - 0.72 * a), 0.45 - 0.2 * a)
	local size = 6.4 * math.min(1, 0.3 + a * 3)
	local at = CFrame.new(DuelView.rockAt(hazard, now)) * CFrame.Angles(now * 4 + hazard.id, now * 3, hazard.id)
	rock.ball.Size = Vector3.one * size
	push(rock.ball, at)
	for index, crack in rock.cracks do
		crack.Size = Vector3.new(size * 0.12, size * 1.03, size * 1.03)
		push(crack, at * CFrame.Angles(index * 1.1, index * 2.3, 0))
	end
end

local function drawSteam(steam: Steam, hazard: Hazard, now: number)
	local after = now - hazard.from
	if after > A.steam.last + 0.25 or (hazard.gone and after < 0) then
		freeSteam(steam)
		return
	end
	local radius = A.steam.radius
	if after < 0 then
		local a = math.clamp((now - hazard.warnAt) / (hazard.from - hazard.warnAt), 0, 1)
		disc(steam.disc, hazard.x, Y_STEAM, hazard.z, radius, 0.74 - 0.2 * a)
		disc(steam.core, hazard.x, Y_SHADE, hazard.z, math.max(0.3, radius * a), 0.5)
		return
	end
	if steam.burstAt < 0 then
		steam.burstAt = now
		ArrowFx.dust(world(hazard.x, 3, hazard.z), 14, 7)
	end
	push(steam.disc, PARK)
	push(steam.core, PARK)
	local open = math.min(1, after / 0.08)
	local fade = math.clamp((after - A.steam.last) / 0.25, 0, 1)
	for index, puff in steam.column do
		local height = (6 + index * 4) * open
		local wide = radius * 2 * (1 - (index - 1) * 0.22)
		puff.Size = Vector3.new(height, wide, wide)
		puff.Transparency = 0.45 + 0.55 * fade
		push(puff, CFrame.new(world(hazard.x, height / 2 + 0.2, hazard.z)) * ALONG_Y)
	end
end

-- 열차의 한 칸이 끝벽에 박혀 부서진다.
function DuelView.crash(hazard: Hazard, car: number)
	local point = world(hazard.x, 3, ARENA.depth - 0.5)
	local colors = { C.iron, Color3.fromRGB(246, 214, 150), Color3.fromRGB(44, 120, 104) }
	local amount = if DebrisPool.limits().debris >= 100 then 7 else 4
	for index = 1, amount do
		local size = 0.9 + math.random() * 1.5
		-- 벽 위와 옆으로 튄다. 카메라 앞을 가리지 않게 낮게.
		DebrisPool.spawn(
			CFrame.new(point + Vector3.new((math.random() - 0.5) * 6, math.random() * 2, 0)),
			Vector3.new(size, size * 0.7, size * 1.2),
			if index % 3 == 0 then C.red else colors[car],
			METAL,
			Vector3.new((math.random() - 0.5) * 34, 12 + math.random() * 12, -4 - math.random() * 14)
		)
	end
	if car == 1 then
		ArrowFx.burst(point, C.fire, 18)
		ArrowFx.dust(point, 8, 6)
		ArrowFx.shake(0.55)
		Sfx.play("crash")
	end
end

----------------------------------------------------------------------------------------------------
-- 일어난 일

local function onWarn(hazard: Hazard)
	if hazard.kind == "train" then
		for _, train in trains do
			if not train.hazard then
				train.hazard = hazard
				for _, car in train.cars do
					car.crashed = false
				end
				break
			end
		end
	elseif hazard.kind == "boulder" then
		for _, rock in rocks do
			if not rock.hazard then
				rock.hazard = hazard
				break
			end
		end
	elseif hazard.kind == "steam" then
		for _, steam in steams do
			if not steam.hazard then
				steam.hazard = hazard
				break
			end
		end
		if model and model.chimneyAlive then
			BossModel.glowChimney(model, true)
		end
	elseif model then
		armHazard = hazard
		-- 팔이 오는 쪽의 팔을 쓴다. 그 팔이 부서졌으면 남은 팔.
		armIndex = if hazard.dir > 0 then 1 else 2
		if not model.arms[armIndex].alive then
			armIndex = 3 - armIndex
		end
		BossModel.glowArm(model.arms[armIndex], true)
	end
end

local function shatter(hazard: Hazard)
	local at = DuelView.rockAt(hazard, hazard.warnAt + (hazard.from - hazard.warnAt) * 0.5)
	for _, rock in rocks do
		if rock.hazard == hazard then
			at = rock.ball.Position
			freeRock(rock)
		end
	end
	local many = DebrisPool.limits().debris >= 100
	for index = 1, if many then 14 else 8 do
		local size = 0.8 + math.random() * 1.5
		DebrisPool.spawn(
			CFrame.new(at + Vector3.new((math.random() - 0.5) * 4, (math.random() - 0.5) * 4, (math.random() - 0.5) * 4)),
			Vector3.new(size, size * 0.8, size * 1.1),
			if index % 4 == 0 then C.fire else C.coal,
			if index % 4 == 0 then NEON else SLATE,
			Vector3.new((math.random() - 0.5) * 40, 4 + math.random() * 14, (math.random() - 0.3) * 30)
		)
	end
	ArrowFx.burst(at, C.fire, 24)
	ArrowFx.dust(at, 6, 6)
	ArrowFx.shake(0.3)
	Sfx.play("shatter")
end

-- 철판 한 장이 떨어진다. 맞은 자리에서 가장 가까운 것.
local function dropPlate(loud: boolean)
	local boss = model
	if not boss then
		return
	end
	local plate = BossModel.nearestPlate(boss, frame, lastHit)
	if not plate then
		return
	end
	plate.on = false
	push(plate.part, PARK)
	local at = frame * plate.cf
	local out = at.LookVector * -1 -- 철판의 바깥쪽
	local speed = Vector3.new(out.X * 10 + (math.random() - 0.5) * 16, 12 + math.random() * 10, 16 + math.random() * 14)
	DebrisPool.spawn(at, plate.part.Size * 0.95, plate.part.Color, METAL, speed)
	for _ = 1, if DebrisPool.limits().debris >= 100 then 4 else 2 do
		local size = 0.35 + math.random() * 0.5
		DebrisPool.spawn(
			at,
			Vector3.new(size, size * 0.5, size * 1.4),
			C.brass,
			METAL,
			speed + Vector3.new((math.random() - 0.5) * 22, math.random() * 12, (math.random() - 0.5) * 12)
		)
	end
	if loud then
		ArrowFx.burst(at.Position, C.fire, 9)
		Sfx.breaking()
		flinch = math.min(1, flinch + 0.35)
	end
end

local function poleChunks(arm: BossModel.Arm, share: number)
	local count = BossModel.POLE_PARTS
	local each = arm.length / count
	for index = 1, count do
		if index / count > 1 - share then
			local at = arm.base + arm.way * ((index - 0.5) * each)
			DebrisPool.spawn(
				CFrame.lookAt(at, at + arm.way),
				Vector3.new(1.7, 1.7, math.min(5, each)),
				if index % 2 == 0 then Color3.fromRGB(244, 240, 232) else C.red,
				Enum.Material.SmoothPlastic,
				Vector3.new((math.random() - 0.5) * 34, 20 + math.random() * 16, (math.random() - 0.35) * 26)
			)
			ArrowFx.burst(at, C.arm, 8)
		end
	end
end

local function breakWeapon(kind: string)
	local boss = model
	if not boss then
		return
	end
	local point
	if kind == "arm" then
		local arm = boss.arms[math.max(1, armIndex)]
		arm.alive = false
		point = arm.base
		poleChunks(arm, 1)
		DebrisPool.shower(arm.base, 10, 1.6, C.steel, METAL, 30)
		BossModel.glowArm(arm, false)
		armHazard = nil
	else
		boss.chimneyAlive = false
		point = frame:PointToWorldSpace(BossModel.CHIMNEY)
		for _, piece in boss.chimney do
			DebrisPool.spawn(
				frame * piece.cf,
				piece.part.Size,
				piece.part.Color,
				METAL,
				Vector3.new(-14 + math.random() * 8, 22 + math.random() * 10, 16 + math.random() * 14),
				Enum.PartType.Cylinder
			)
			push(piece.part, PARK)
		end
		BossModel.glowChimney(boss, false)
		DebrisPool.shower(point, 12, 1.4, C.brass, METAL, 28)
	end
	ArrowFx.wave(Vector3.new(BossModel.FOOT.X, 0.5, BossModel.FOOT.Z + 4), C.gold, 44)
	ArrowFx.burst(point, C.gold, 40)
	ArrowFx.dust(frame:PointToWorldSpace(Vector3.new(0, 1, 5)), 24, 8)
	ArrowFx.shake(1)
	Sfx.play("weapon")
	Sfx.play("weapon2")
end

local function regrow()
	local boss = model
	if not boss then
		return
	end
	boss.chimneyAlive = true
	for _, arm in boss.arms do
		arm.alive = true
		-- 어깨에서 솟아 나온다
		arm.base = frame:PointToWorldSpace(Vector3.new(arm.side * 8.4, 17.5, 0))
		arm.length = 2
		BossModel.glowArm(arm, false)
	end
	ArrowFx.burst(frame:PointToWorldSpace(BossModel.CHEST), C.fire, 40)
	ArrowFx.dust(frame:PointToWorldSpace(Vector3.new(0, 20, 0)), 20, 9)
	ArrowFx.shake(0.7)
	Sfx.play("phase")
end

function DuelView.event(event: DuelRules.Event)
	local hazard = event.hazard
	local kind = event.kind
	if kind == "warn" and hazard then
		onWarn(hazard)
	elseif kind == "shatter" and hazard then
		shatter(hazard)
	elseif kind == "land" and hazard and hazard.kind == "boulder" then
		local at = world(hazard.x, 1, hazard.z)
		DebrisPool.shower(at, 8, 1.3, C.coal, SLATE, 20)
		ArrowFx.dust(at, 12, 7)
		ArrowFx.shake(0.35)
		Sfx.play("land")
	elseif kind == "plate" then
		dropPlate(true)
	elseif kind == "chip" and model then
		if event.attack == "arm" then
			poleChunks(model.arms[math.max(1, armIndex)], 0.34)
		else
			DebrisPool.shower(frame:PointToWorldSpace(BossModel.CHIMNEY), 8, 1.1, C.brass, METAL, 24)
		end
		ArrowFx.burst(DuelView.pointOf({ kind = if event.attack == "arm" then "arm" else "chimney", id = 0 }), C.gold, 16)
		Sfx.breaking()
	elseif kind == "weapon" then
		breakWeapon(event.attack or "")
	elseif kind == "phase" then
		regrow()
	elseif kind == "win" then
		winAt = clock
		winStep = 0
	end
end

-- 화살이 닿은 자리를 적어 둔다. 철판은 여기서 떨어진다.
function DuelView.struck(point: Vector3)
	lastHit = point
end

-- 겨눈 것이 지금 있는 자리.
function DuelView.pointOf(target: DuelRules.Target, state: DuelRules.State?): Vector3
	local boss = model
	if target.kind == "boulder" and state then
		for _, hazard in state.hazards do
			if hazard.id == target.id then
				return DuelView.rockAt(hazard, math.min(hazard.from, DuelRules.now(state) + 0.2))
			end
		end
	elseif target.kind == "arm" and boss and armIndex > 0 then
		local arm = boss.arms[armIndex]
		return arm.base + arm.way * math.min(7, arm.length * 0.3)
	elseif target.kind == "chimney" then
		return frame:PointToWorldSpace(BossModel.CHIMNEY)
	end
	return frame:PointToWorldSpace(BossModel.CHEST)
end

-- 보스 몸에 닿을 자리를 흩뿌린다. center 는 마우스가 가리킨 곳(없으면 가슴).
function DuelView.bodySpot(center: Vector3?, spread: number): Vector3
	local chest = frame:PointToWorldSpace(BossModel.CHEST)
	local at = center or chest
	local x = math.clamp(at.X - chest.X + (math.random() - 0.5) * spread, -7.5, 7.5)
	local y = math.clamp(at.Y - chest.Y + (math.random() - 0.5) * spread, -8, 8)
	return Vector3.new(chest.X + x, chest.Y + y, chest.Z + 0.4)
end

----------------------------------------------------------------------------------------------------

local function drawArm(boss: BossModel.Model, now: number, dt: number)
	local hazard = armHazard
	if hazard and (hazard.gone or now > hazard.till) then
		if armIndex > 0 then
			BossModel.glowArm(boss.arms[armIndex], false)
		end
		armHazard = nil
		hazard = nil
	end
	for index, arm in boss.arms do
		if not arm.alive then
			BossModel.hideArm(arm, push)
			continue
		end
		if hazard and index == armIndex then
			local far = ARENA.depth + 5
			if now >= hazard.from then
				-- 지나가는 그림 그대로 판정한다: 막대의 x 는 규칙의 x 와 같다.
				arm.base = world(DuelHazard.armX(hazard, now), 2.6, -5)
				arm.way = Vector3.zAxis
				arm.length = far
			else
				local ready = (now - hazard.warnAt) / (hazard.from - hazard.warnAt)
				local to = world(DuelHazard.armX(hazard, hazard.from), 2.6 + 9 * math.max(0, 1 - ready * 1.5), -5)
				local move = 1 - math.exp(-9 * dt)
				arm.base = arm.base:Lerp(to, move)
				arm.way = arm.way:Lerp(Vector3.zAxis, move).Unit
				arm.length += (far - arm.length) * move
			end
		else
			local base, way, length = BossModel.rest(frame, arm.side)
			local move = 1 - math.exp(-7 * dt)
			arm.base = arm.base:Lerp(base, move)
			local lean = arm.way:Lerp(way, move)
			arm.way = if lean.Magnitude > 0.05 then lean.Unit else way
			arm.length += (length - arm.length) * move
		end
		BossModel.poseArm(arm, frame, push)
	end

	-- 올 쪽 가장자리가 물들고, 지나가는 막대 밑에 줄이 따라간다.
	local line = sweep
	for index, edge in edges do
		local mine = hazard ~= nil and now < hazard.from and index == 1
		if mine and hazard then
			local ready = (now - hazard.warnAt) / (hazard.from - hazard.warnAt)
			local wide = 4 + 8 * ready
			edge.Size = Vector3.new(wide, 0.08, ARENA.depth)
			edge.Transparency = 0.62 - 0.27 * ready
			push(edge, CFrame.new(world(-hazard.dir * (ARENA.width / 2 - wide / 2), Y_EDGE, ARENA.depth / 2)))
		elseif edge.Transparency < 1 then
			edge.Transparency = 1
			push(edge, PARK)
		end
	end
	if line then
		if hazard and now >= hazard.from then
			line.Transparency = 0.45
			push(line, CFrame.new(world(DuelHazard.armX(hazard, now), Y_EDGE, ARENA.depth / 2)))
		elseif line.Transparency < 1 then
			line.Transparency = 1
			push(line, PARK)
		end
	end
end

-- 마지막: 몸 곳곳이 터지다가 기관차가 통째로 폭발한다.
local function stepWin(boss: BossModel.Model)
	local started = winAt
	if not started or gone then
		return
	end
	local after = clock - started
	local step = math.floor(after / 0.22)
	while winStep <= step and winStep < 7 do
		winStep += 1
		lastHit = frame:PointToWorldSpace(Vector3.new((math.random() - 0.5) * 14, 6 + math.random() * 15, 5))
		ArrowFx.burst(lastHit, C.fire, 26)
		ArrowFx.dust(lastHit, 8, 7)
		ArrowFx.shake(0.4)
		Sfx.play("shatter")
		for _ = 1, 4 do
			dropPlate(false)
		end
	end
	if after < 1.55 then
		return
	end
	gone = true
	local many = DebrisPool.limits().debris >= 100
	local chest = frame:PointToWorldSpace(Vector3.new(0, 12, 2))
	for index, piece in boss.body do
		if many or index % 2 == 0 then
			local at = frame * piece.cf
			local away = (at.Position - chest) * 2.2
			DebrisPool.spawn(
				at,
				piece.part.Size:Min(Vector3.one * 5),
				piece.part.Color,
				piece.part.Material,
				Vector3.new(away.X + (math.random() - 0.5) * 24, 18 + math.random() * 22, 12 + math.random() * 30),
				piece.part.Shape
			)
		end
	end
	DebrisPool.shower(chest, if many then 40 else 20, 1.6, C.fire, NEON, 46)
	for _ = 1, 3 do
		ArrowFx.burst(chest + Vector3.new((math.random() - 0.5) * 12, (math.random() - 0.5) * 10, 3), C.fire, 50)
	end
	ArrowFx.dust(chest, 40, 9)
	ArrowFx.wave(Vector3.new(chest.X, 0.5, chest.Z), C.fire, 80)
	ArrowFx.shake(1.6)
	Sfx.play("win")
	Sfx.fanfare()
end

function DuelView.step(dt: number, state: DuelRules.State)
	local boss = model
	if not boss then
		return
	end
	clock += dt
	local now = DuelRules.now(state)

	-- 보스의 몸: 숨 쉬고, 맞으면 움찔하고, 무기를 잃으면 무릎 꿇는다.
	kneel += ((if state.stagger > 0 then 1 else 0) - kneel) * (1 - math.exp(-10 * dt))
	flinch = math.max(0, flinch - dt * 3)
	local fury = (state.phase - 1) * 0.5
	local bob = math.sin(clock * (2.2 + fury * 2)) * 0.35
	local shiver = if winAt and not gone then math.sin(clock * 60) * 0.35 else math.sin(clock * 53) * 0.12 * flinch
	frame = CFrame.new(BossModel.FOOT + Vector3.new(shiver, bob - 3.4 * kneel + 0.1, 1.2 * kneel))
		* CFrame.Angles(0.24 * kneel - 0.05 * flinch, math.sin(clock * 1.3) * 0.03, 0)

	stepWin(boss)
	for _, piece in boss.body do
		push(piece.part, if gone then PARK else frame * piece.cf)
	end
	for _, plate in boss.plates do
		if plate.on then
			push(plate.part, if gone then PARK else frame * plate.cf)
		end
	end
	if boss.chimneyAlive and not gone then
		for _, piece in boss.chimney do
			push(piece.part, frame * piece.cf)
		end
	elseif gone then
		for _, piece in boss.chimney do
			push(piece.part, PARK)
		end
	end
	if gone then
		for _, arm in boss.arms do
			arm.alive = false
		end
	end
	drawArm(boss, now, dt)

	local steaming = false
	for _, train in trains do
		local hazard = train.hazard
		if hazard then
			if hazard.cancelled then
				freeTrain(train)
			else
				drawTrain(train, hazard, now)
			end
		end
	end
	for _, rock in rocks do
		local hazard = rock.hazard
		if hazard then
			if hazard.cancelled then
				shatter(hazard) -- 보스가 주저앉으면 떠 있던 바위도 함께 깨진다
			else
				drawRock(rock, hazard, now)
			end
		end
	end
	for _, steam in steams do
		local hazard = steam.hazard
		if hazard then
			if hazard.cancelled then
				freeSteam(steam)
			else
				steaming = steaming or now < hazard.till
				drawSteam(steam, hazard, now)
			end
		end
	end
	if not steaming and boss.chimneyAlive and boss.chimney[1].part.Material == NEON then
		BossModel.glowChimney(boss, false)
	end

	if #parts > 0 then
		Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(parts)
		table.clear(frames)
	end
end

-- 새 판: 보스를 처음 모습으로, 떠 있던 것은 모두 치운다.
function DuelView.reset()
	for _, train in trains do
		freeTrain(train)
	end
	for _, rock in rocks do
		freeRock(rock)
	end
	for _, steam in steams do
		freeSteam(steam)
	end
	armHazard = nil
	armIndex = 0
	winAt = nil
	gone = false
	kneel = 0
	flinch = 0
	lastHit = frame:PointToWorldSpace(BossModel.CHEST)
	local boss = model
	if boss then
		BossModel.restore(boss)
		frame = CFrame.new(BossModel.FOOT)
		for _, arm in boss.arms do
			arm.base, arm.way, arm.length = BossModel.rest(frame, arm.side)
		end
	end
end

-- 지금 붙어 있는 철판 수(시험용).
function DuelView.platesOn(): number
	local count = 0
	if model then
		for _, plate in model.plates do
			if plate.on then
				count += 1
			end
		end
	end
	return count
end

-- 피해 숫자가 뜨는 자리: 보스 가슴 위로만.
function DuelView.numberSpot(): Vector3
	return frame:PointToWorldSpace(Vector3.new((math.random() - 0.5) * 8, 23.5, 3))
end

DuelView.BOSS_HEIGHT = BOSS.height

return DuelView
