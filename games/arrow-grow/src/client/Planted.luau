--!strict
-- 성 앞 왼쪽 땅에 꽂아 둔 내 화살. 비운 동안 자라 있고, 첫 발에 쑥 뽑혀 날아가 폭주를 연다.
-- 늘 가장 높은 성 앞에 선다. 선물이 없을 때도 작은 것이 꽂혀 있다: 내일 커져 있을 바로 그것이다.
-- 첫 보스를 잡기 전에는 없다.
-- 부딪히지 않고 조준선에도 걸리지 않는다. 서 있는 동안에는 아무것도 옮기지 않는다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Layout = require(Shared:WaitForChild("Layout"))
local Profile = require(Shared:WaitForChild("Profile"))
local Rules = require(Shared:WaitForChild("Rules"))
local Theme = require(Shared:WaitForChild("Theme"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local Bodies = require(script.Parent:WaitForChild("Bodies"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local FireControl = require(script.Parent:WaitForChild("FireControl"))
local Rubble = require(script.Parent:WaitForChild("Rubble"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local StageView = require(script.Parent:WaitForChild("StageView"))

local Planted = {}

local SMALL, SMALL_WALL = 5, 0.2 -- 선물이 없을 때의 키(스터드). 큰 성에서는 성벽의 이만큼
local WALLS = { 0.35, 0.65, 1.05 } -- 크기 1~3: 성벽 높이의 배
local TOWERS = 1.6 -- 크기 4: 탑 높이의 배
local OUT, NEAR = 11, 0.34 -- 성벽 앞면에서 나온 거리. 큰 성에서는 내가 선 곳까지의 이만큼: 멀리 선 나에게도 커 보인다
local SMALL_NEAR = 0.6 -- 작은 것은 돌무더기에 묻히지 않게 더 내 쪽으로 나온다
local BURIED = 0.07 -- 땅에 묻힌 몫
local LEAN = math.rad(7) -- 바깥쪽으로 기운 각

local WOOD = Color3.fromRGB(232, 196, 138)
local FEATHERS = { Color3.fromRGB(232, 62, 54), Color3.fromRGB(255, 210, 62), Color3.fromRGB(246, 246, 240), Color3.fromRGB(64, 132, 240) }
local RUBBLE = Color3.fromRGB(150, 150, 154) -- 뒤에 쌓인 돌
local SKEWER = 0.36 -- 꿴 몸통의 긴 쪽(화살 길이의 배)
local BIG_SKEWER, BIG_HIGH = 0.3, 0.29 -- 꼭대기가 화면 밖인 것(크기 3, 4)에서는 꿴 몸통의 크기와 높이가 성벽의 이만큼
local BIG_FLETCH = 0.46 -- 그 깃은 꼭대기가 아니라 성벽의 이 높이에 달린다. 화면에는 성벽의 0.8배까지 보인다
local BIG_THICK = 0.08 -- 그 굵기의 한도(성벽 높이의 배). 더 굵으면 나무 기둥으로 보인다
local VANE = math.rad(35) -- 깃이 벌어진 각. 앞에서 보면 V 자다

local SHAKE, FLY = 0.12, 0.33 -- 떨고, 날아간다(초)
local BURST = 0.3 -- 다 자라기 전에 쏘면 떠는 동안 마저 자란다. 그때는 이만큼 떤다
local GROW_AT, GROW = 0.45, 0.75 -- 들어와서 작은 것을 본 뒤, 눈앞에서 자란다(초)
local DIVE = Vector3.new(0.62, -0.72, -0.3).Unit -- 내리꽂히는 쪽
local CELLS = 5 -- 닿을 때 쏟아지는 벽 칸(크기만큼 더)
local LOOK = 2.5 -- 이만큼 서 있었으면 본 것이다
local AGAIN = 0.7 -- 날아간 뒤 작은 것이 다시 꽂히기까지
local AFTER_REBIRTH = 1.5 -- 환생 연출이 시작되기를 기다리는 시간

-- 길이 1인 화살의 조각. 앞은 -Z.
type Bit = { part: Part, piece: Bodies.Piece, scale: number, along: number }
type Stand = {
	bits: { Bit },
	slot: number,
	tier: number,
	size: number, -- 0~4
	tall: number, -- 다 자란 키
	now: number, -- 지금 키
	age: number, -- 선 지
	grows: boolean,
	done: boolean, -- 제 키로 섰다. 더 옮길 것이 없다
	foot: Vector3,
}
type Flight = { stand: Stand, age: number, to: Vector3, from: number, tall: number, shake: number }

local stand: Stand? = nil
local flight: Flight? = nil
local spent = false -- 뽑았는데 서버의 상태는 아직 안 왔다
local grown = false -- 이번 접속에서 자라는 것을 이미 보였다
local looked = 0 -- 큰 것이 눈앞에 서 있던 시간
local wait = 0 -- 이만큼 지난 뒤에 세운다

local home: Folder? = nil

-- 꽂힌 화살이 사는 곳.
function Planted.folder(): Folder
	local current = home
	if current and current.Parent then
		return current
	end
	local made = Instance.new("Folder")
	made.Name = "ArrowPlanted"
	made.Parent = Workspace
	home = made
	return made
end

-- 그 크기의 키(스터드).
function Planted.height(slot: number, size: number): number
	local def = Config.Stages[slot]
	if size <= 0 then
		return math.max(SMALL, def.wallH * SMALL_WALL)
	end
	return if size > #WALLS then def.towerH * TOWERS else def.wallH * WALLS[size]
end

-- 꽂히는 자리: 왼쪽 날개벽의 가운데 앞. 보스 머리 조각상과 앞마당의 볼거리를 비켜 앞으로 나온다.
function Planted.foot(slot: number, size: number): Vector3
	local def = Config.Stages[slot]
	local wing = def.castleW / 2 - def.towerW - def.gateW / 2
	local _, mine = Layout.startPoint(slot)
	local out = math.max(OUT, (mine - Layout.WALL_Z) * (if size == 0 then SMALL_NEAR else NEAR))
	-- 가까이 나온 작은 것은 화면 옆으로 밀려나지 않게 성문 쪽으로 당긴다.
	local aside = def.gateW / 2 + wing * (if size == 0 then 0.25 else 0.5)
	return Vector3.new(Layout.stageX(slot) - aside, 0, Layout.WALL_Z + out)
end

local function apart(a: Color3, b: Color3): number
	return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B)
end

-- 깃의 색: 그 성의 벽, 뒤의 돌무더기, 제 화살대에서 가장 잘 보이는 것. 화살과 성이 같은 색인 번호가 많다.
local function clearest(tier: number, shaft: Color3): Color3
	local wall = Theme.stageLook(tier).wall
	local best, far = FEATHERS[1], -1
	for _, color in FEATHERS do
		local away = math.min(apart(color, wall), apart(color, RUBBLE), apart(color, shaft))
		if away > far then
			best, far = color, away
		end
	end
	return best
end

local function build(slot: number, tier: number, size: number): Stand
	local own = Theme.Arrows[tier]
	local plain = tier <= 4 and own ~= nil -- 진짜 화살 모양인 것. 5번부터는 나무 화살대에 그 몸통을 꿴다
	local color = if plain then own.shaft else WOOD
	local tall, wall = Planted.height(slot, size), Config.Stages[slot].wallH
	local unit = wall * (1 - BURIED) / tall -- 성벽의 높이는 이 화살 길이의 몇 배인가
	local thick = if size == 0 then 0.09 else 0.055 -- 작은 것은 멀리서도 화살로 보이게 통통하고 깃이 크다
	-- 깃 한 쪽의 길이와 폭, 깃 밑의 자리
	local long, wide, low = 0.27, 0.1, 0.16
	if size == 0 then
		long, wide, low = 0.36, 0.18, 0.05
	elseif size > 2 then
		thick = math.min(thick, BIG_THICK * unit)
		long, wide, low = 0.29 * unit, 0.12 * unit, BURIED - 0.5 + BIG_FLETCH * unit
	end
	local bits: { Bit } = {}
	local function add(piece: Bodies.Piece, scale: number, along: number)
		local part = DebrisPool.newPart("Planted")
		Bodies.paint(part, piece, scale, #bits)
		part.Parent = Planted.folder()
		table.insert(bits, { part = part, piece = piece, scale = scale, along = along })
	end
	local function block(size3: Vector3, cf: CFrame, tint: Color3, material: Enum.Material)
		add({ shape = Enum.PartType.Block, size = size3, cf = cf, color = tint, material = material }, 1, 0)
	end
	block(Vector3.new(thick, thick, 1), CFrame.identity, color, if plain then own.material else Enum.Material.Wood)
	local feather = clearest(tier, color)
	for side = -1, 1, 2 do
		-- 밑은 화살대에 붙고 위로 벌어진다.
		local out = (long * math.sin(VANE) + wide * math.cos(VANE) + thick * 0.6) / 2
		local up = (long * math.cos(VANE) + wide * math.sin(VANE)) / 2
		block(
			Vector3.new(wide, thick * 0.5, long),
			CFrame.new(side * out, 0, low + up) * CFrame.Angles(0, side * VANE, 0),
			feather,
			Enum.Material.SmoothPlastic
		)
	end
	if tier > 4 and size > 0 then
		-- 통나무, 기차, 고래 …: 화살대에 꼬치처럼 꿰여 있다. 무엇의 화살인지 이것으로 안다.
		local pieces: { Bodies.Piece } = {}
		local longest = 0
		for index, piece in Bodies.small(tier) do
			if index == 1 or not piece.clear then -- 비치는 꼬리는 땅에 꽂힌 것에는 없다
				table.insert(pieces, piece)
				-- 공이나 상자처럼 뭉툭한 것은 조금 작게: 보스를 덮지 않는다.
				local size3 = piece.size
				longest = math.max(longest, size3.X, size3.Y, size3.Z, (size3.X + size3.Y + size3.Z) / 1.7)
			end
		end
		local high = if size > 2 then BIG_HIGH * unit else 0.42
		local share = if size > 2 then BIG_SKEWER * unit else SKEWER
		for _, piece in pieces do
			add(piece, share / longest, BURIED - 0.5 + high)
		end
	end
	return {
		bits = bits,
		slot = slot,
		tier = tier,
		size = size,
		tall = tall,
		now = 0,
		age = 0,
		grows = false,
		done = false,
		foot = Planted.foot(slot, size),
	}
end

local function drop(target: Stand)
	for _, bit in target.bits do
		bit.part:Destroy()
	end
end

-- 가운데가 base 이고 길이가 long 인 화살로 놓는다.
local function place(target: Stand, base: CFrame, long: number)
	local parts: { BasePart } = {}
	local frames: { CFrame } = {}
	for index, bit in target.bits do
		local scale = bit.scale * long
		bit.part.Size = bit.piece.size * scale
		parts[index] = bit.part
		-- 꿴 것은 넓은 옆면이 내 쪽을 보게 돌린다.
		local turn = if index > 3 then CFrame.Angles(0, 0, math.pi / 2) else CFrame.identity
		frames[index] = Bodies.place(base * turn * CFrame.new(0, 0, bit.along * long), bit.piece, scale, 0)
	end
	Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

-- 촉을 땅에 묻고 바깥으로 조금 기울여 세운 자리.
local function rooted(target: Stand, tall: number): (CFrame, number)
	local long = tall / (1 - BURIED)
	local up = Vector3.new(-math.sin(LEAN), math.cos(LEAN), 0)
	local middle = target.foot + up * (tall - long / 2)
	return CFrame.lookAt(middle, middle - up, Vector3.zAxis), long
end

-- 땅에서 흙이 튄다.
local function dirt(target: Stand, count: number, size: number)
	ArrowFx.dust(target.foot + Vector3.new(0, 1, 0), count, size)
end

local function settle(target: Stand, tall: number)
	target.now = tall
	local base, long = rooted(target, tall)
	place(target, base, long)
end

-- 땅에 선 것: 작은 것은 쏙 꽂히고, 큰 것은 처음 한 번 눈앞에서 자란다.
local function stepStand(current: Stand, dt: number)
	local before = current.age
	local here = current.size == 0 or FireControl.zone() == current.slot
	if here or not current.grows then
		current.age += dt -- 자라는 것은 내가 그 앞에 선 뒤에 시작한다
	end
	if here and current.size > 0 then
		looked += dt
	end
	if current.done then
		return
	end
	if not current.grows then
		current.done = true
		settle(current, current.tall)
		if current.size == 0 then
			dirt(current, 4, 2)
		end
		return
	end
	local t = math.clamp((current.age - GROW_AT) / GROW, 0, 1)
	if t <= 0 then
		if current.now == 0 then
			settle(current, math.min(Planted.height(current.slot, 0), current.tall))
		end
		return
	end
	for step = 0, 3 do
		local at = GROW_AT + GROW * step / 4
		if before < at and current.age >= at then
			Sfx.note(0.7 + step * 0.2, 0.4)
			dirt(current, 8, 3 + current.size * 1.5)
			ArrowFx.shake(0.12 + step * 0.05)
		end
	end
	-- 조금 지나쳤다가 제 키로 돌아온다.
	local back = t - 1
	local ease = 1 + 2.4 * back ^ 3 + 1.4 * back ^ 2
	local first = math.min(Planted.height(current.slot, 0), current.tall)
	settle(current, first + (current.tall - first) * ease)
	current.done = t >= 1
end

-- 닿았다: 화살이 산산이 부서지고 둘레의 벽이 쏟아진다. 사흘 넘게 자란 것은 왼쪽 탑까지 넘긴다(보이기만 한다).
-- 무너지는 보스와 숫자는 Main 이 미뤄 둔 결과가 그린다.
local function crash(current: Flight)
	local target, to = current.stand, current.to
	local def = Config.Stages[target.slot]
	local wood, feather = target.bits[1].piece, target.bits[2].piece
	local body = (target.bits[4] or target.bits[1]).piece
	local amount = math.floor(DebrisPool.limits().debris * 0.3)
	for index = 1, amount do
		local angle = index / amount * math.pi * 2
		local size = def.bossH * (0.045 + math.random() * 0.05)
		local speed = def.bossH * (0.9 + math.random() * 0.8)
		local piece = if index % 3 == 0 then feather elseif index % 3 == 1 then body else wood
		DebrisPool.spawn(
			CFrame.new(to + Vector3.new(math.cos(angle) * 2, math.sin(angle) * 2, 2)),
			if piece == wood then Vector3.new(size * 0.5, size * 0.5, size * 2.6) else Vector3.new(size, size * 0.8, size * 1.2),
			piece.color,
			piece.material,
			Vector3.new(math.cos(angle) * speed, 14 + math.random() * def.bossH * 0.7, math.abs(math.sin(angle)) * speed * 0.7 + 6)
		)
	end
	Rubble.chip(target.slot, to, Vector3.new(0.5, -0.4, -0.8).Unit, CELLS + target.size)
	if target.size > 2 then
		Rubble.topple(target.slot, -1)
	end
	ArrowFx.burst(to, body.color, 30)
	ArrowFx.dust(to, 20, def.bossH * 0.3)
	ArrowFx.shake(0.6 + target.size * 0.1)
	Sfx.play("toyBoom")
	drop(target)
end

local function stepFlight(current: Flight, dt: number)
	local target = current.stand
	local before = current.age
	current.age += dt
	local age = current.age
	local shake = current.shake
	local root, long = rooted(target, current.tall)
	if age >= shake + FLY then
		flight = nil
		wait = AGAIN
		crash(current)
		return
	end
	if age < shake then
		local t = age / shake
		-- 덜 자랐으면 제 키까지 쑥 자란다. 작은 것이 뽑히는 일은 없다.
		local tall = current.from + (current.tall - current.from) * math.min(1, 1.25 * t) ^ 0.5
		root, long = rooted(target, tall)
		local power = if ClientState.reduced() then 0 else math.clamp(tall * 0.02, 0.06, 0.6)
		local rise = tall * BURIED * t
		place(target, root + Vector3.new(math.sin(age * 190) * power, rise, math.cos(age * 230) * power), long)
		return
	end
	if before < shake then
		-- 쑥 뽑힌다.
		local count = math.floor(DebrisPool.limits().debris * 0.12)
		DebrisPool.shower(
			target.foot,
			count,
			math.clamp(current.tall * 0.05, 0.5, 2.2),
			Color3.fromRGB(122, 96, 70),
			Enum.Material.Slate,
			22
		)
		dirt(target, 14, 4 + target.size * 2)
		ArrowFx.shake(0.4)
		Sfx.play("stormStart", 0.8)
	end
	-- 솟구쳐 머리를 돌리고, 왼쪽 위에서 내리꽂힌다. 누워서 오면 큰 것의 꼬리가 내 눈을 가린다.
	-- 촉이 가는 길을 정하고 몸은 그 뒤를 따른다: 아무리 커도 촉은 늘 화면 안에 있다.
	local t = (age - shake) / FLY
	local wall = Config.Stages[target.slot].wallH
	local tip = target.foot
	local over = tip:Lerp(current.to, 0.3) + Vector3.new(0, math.min(current.tall * 0.5, wall * 0.3) + 4, 2)
	local eased = t ^ 1.4
	local at = tip:Lerp(over, eased):Lerp(over:Lerp(current.to, eased), eased)
	local turn = math.sin(math.clamp(t * 1.3, 0, 1) * math.pi) * 0.4
	local toward = (root.LookVector:Lerp(DIVE, math.min(1, t * 1.5)) + Vector3.new(turn, turn, 0)).Unit
	local length = long + (math.min(long, wall * 0.75) - long) * math.min(1, t * 1.6)
	place(target, CFrame.lookAt(at - toward * (length / 2), at, Vector3.zAxis), length)
end

-- 꽂힌 화살을 뽑아 point 로 날린다. 닿기까지의 초를 돌려준다. 그동안 결과를 미룬다(Main).
function Planted.launch(point: Vector3, _size: number): number
	spent = true
	local target = stand
	if not target or target.size == 0 then
		return 0 -- 성이 바뀌는 중이라 안 서 있다
	end
	stand = nil
	local from = math.max(target.now, math.min(Planted.height(target.slot, 0), target.tall))
	local shake = if from < target.tall * 0.95 then BURST else SHAKE
	flight = { stand = target, age = 0, to = point, from = from, tall = target.tall, shake = shake }
	Sfx.play("toyCreak", 1.2)
	if shake > SHAKE then
		Sfx.note(1.3, 0.5)
		dirt(target, 14, 3 + target.size * 2)
		ArrowFx.shake(0.3)
	end
	return shake + FLY
end

-- 꽂힌 것이 없거나, 사람이 볼 만큼 화면에 서 있었다. 계속 쏘기는 이때까지 기다린다(Main).
function Planted.seen(): boolean
	local state = ClientState.get()
	return spent or state == nil or state.profile.plant == 0 or looked >= LOOK
end

-- 지금 서 있는 것의 크기와 키(시험용). 없으면 -1.
function Planted.standing(): (number, number)
	local current = stand
	if not current then
		return -1, 0
	end
	return current.size, current.now
end

function Planted.step(dt: number)
	local flying = flight
	if flying then
		stepFlight(flying, dt)
		return
	end
	if wait > 0 then
		wait -= dt
		return
	end
	local state = ClientState.get()
	if not state then
		return
	end
	if state.profile.plant == 0 then
		spent = false
	end
	local size = if spent then 0 else state.profile.plant
	local tier = Profile.bestOwned(state.profile)
	local current = stand
	local up = StageView.ready(tier) and not Rules.isFirst(state.profile) -- 처음 온 사람의 첫 화면에는 보스만 있다
	if current and not (up and current.tier == tier and current.size == size) then
		drop(current)
		stand = nil
		current = nil
	end
	if not up then
		return
	end
	if not current then
		local made = build(Layout.slot(tier), tier, size)
		made.grows = size > 0 and not grown and not ClientState.reduced()
		grown = grown or size > 0
		stand = made
		current = made
	end
	stepStand(current :: Stand, dt)
end

function Planted.start()
	RunService.Heartbeat:Connect(Planted.step)
end

-- 환생 연출을 시작할 때: 바로 치운다. 새 판의 성이 서면 그 앞에 다시 선다.
function Planted.clear()
	if stand then
		drop(stand)
		stand = nil
	end
	if flight then
		drop(flight.stand)
		flight = nil
	end
	wait = AFTER_REBIRTH
end

return Planted
