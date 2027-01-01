--!strict
-- 눈에 보이는 화살, 맞았을 때 튀는 빛, 피해 숫자. 본 게임 src/client/ArrowFx.luau 를 결투장에 맞게 줄인 사본이다.
--   뺀 것: 남의 화살, 성벽에 꽂히는 화살, 스킨. 바꾼 것: 흔들림은 카메라에 값으로 넘긴다(고정 카메라에서는
--   Humanoid.CameraOffset 이 듣지 않는다). 번쩍임은 Comfort 에 물어본다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local DuelConfig = require(Shared:WaitForChild("DuelConfig"))
local Theme = require(Shared:WaitForChild("Theme"))

local Bodies = require(script.Parent:WaitForChild("Bodies"))
local Comfort = require(script.Parent:WaitForChild("Comfort"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))

local ArrowFx = {}

local MAX_SMALL = 84 -- 작은 화살을 그리는 자리 수
local MAX_BODIES = 6 -- 큰 몸통 모형 수
local FULL_ARROWS_PER_SECOND = 4 -- 1~4번 화살은 큰 몸통 대신 깃 달린 화살을 이만큼 그린다
local BURST_POOL = 10 -- 미리 만들어 두는 "빛 조각 내뿜는 자리" 수
local DUST_POOL = 6
local NUMBER_POOL = 10
local SPARKS_PER_SECOND = 14

local FINALE_FALL = 0.5 -- 큰 한 방이 떨어지는 시간. 그 앞은 발밑의 예고다
local MIN_FLIGHT = 0.18 -- 아무리 가까워도 화살이 보이게 이만큼은 난다
local STORM_FLIGHT = 0.3 -- 폭풍: 하늘에서 쏟아지는 것이 보이게
local HEAVY_FLIGHT = 0.3 -- 5번부터: 무엇이 날아가는지 알아볼 만큼
local LAND_SPREAD = 0.035 -- 한 번에 나간 갈래가 닿는 때의 차이. 결과는 가운데에 맞춘다
local WAVE_SECONDS = 0.4
local MAX_DIAMETER = 7 -- 날아가는 큰 몸통은 이보다 굵게 그리지 않는다(달이 앞을 가리지 않게)
local SHAKE_SECONDS = 0.35

type Path = {
	fx: number,
	fy: number,
	fz: number,
	tx: number,
	ty: number,
	tz: number,
	-- 가장 크게 벌어지는 만큼(부채꼴)
	ox: number,
	oy: number,
	oz: number,
}

type Small = {
	tier: number,
	parts: { Part },
	busy: boolean,
	landed: boolean,
	age: number, -- 음수면 아직 나가지 않았다(한꺼번에 나가지 않게 조금씩 늦춘다)
	duration: number,
	stick: number,
	path: Path,
	frame: CFrame, -- 닿았을 때의 자리
	bounce: Vector3,
	color: Color3,
}

type Body = {
	tier: number,
	shape: Bodies.Shape,
	parts: { Part },
	trail: Trail,
	light: PointLight?,
	busy: boolean,
	finale: boolean, -- 폭풍 끝의 큰 한 방
	age: number,
	duration: number,
	from: number, -- 나올 때 지름
	size: number, -- 닿을 때 지름
	painted: number, -- 지금 입혀 둔 지름
	path: Path,
	hit: Vector3, -- 앞머리가 닿는 자리
	color: Color3,
}

type NumberSlot = { anchor: Part, board: BillboardGui, label: TextLabel }

local smalls: { Small } = {}
local bodies: { Body } = {}
local numbers: { NumberSlot } = {}
local fxFolder: Folder? = nil
local poolFolder: Folder? = nil
local burstAnchors: { Part } = {}
local burstEmitters: { ParticleEmitter } = {}
local burstIndex = 0
local dustAnchors: { Part } = {}
local dustEmitters: { ParticleEmitter } = {}
local dustIndex = 0
local numberIndex = 0

local clock = 0
local moveParts: { BasePart } = {}
local moveFrames: { CFrame } = {}

-- 1초에 몇 번까지만 하도록 세는 것. left 가 1 이상이면 한 번 쓸 수 있다.
type Meter = { left: number }
local ownMeter: Meter = { left = 0 }
local bodyMeter: Meter = { left = 1 }
local numberMeter: Meter = { left = 1 }
local sparkMeter: Meter = { left = 0 }

local pendingDamage = 0
local pendingCrit = false
local pendingAt: Vector3? = nil

local wave: Part? = nil
local flash: Part? = nil
local mark: Part? = nil
local waveAge = math.huge
local waveSize = 1
local flashing = false
local markAge = math.huge
local markSize = 1
local markSeconds = 1
local shakeAge = math.huge
local shakePower = 0
local launched = 0 -- 지금까지 그린 작은 화살 수(지표용)

local function fill(meter: Meter, perSecond: number, most: number, dt: number)
	meter.left = math.min(most, meter.left + perSecond * dt)
end

local function take(meter: Meter): boolean
	if meter.left < 1 then
		return false
	end
	meter.left -= 1
	return true
end

function ArrowFx.folder(): Folder
	if fxFolder and fxFolder.Parent then
		return fxFolder
	end
	local folder = Instance.new("Folder")
	folder.Name = "ArrowFx"
	folder.Parent = Workspace
	fxFolder = folder
	return folder
end

-- 돌려 쓰는 파트는 모두 이 안에 있다. 쉬는 동안에는 섬 아래에 내려가 있다.
local function pool(): Folder
	local current = poolFolder
	if current and current.Parent then
		return current
	end
	local folder = Instance.new("Folder")
	folder.Name = "Pool"
	folder.Parent = ArrowFx.folder()
	poolFolder = folder
	table.clear(smalls)
	table.clear(bodies)
	table.clear(numbers)
	return folder
end

----------------------------------------------------------------------------------------------------
-- 날아가는 길

local function makePath(from: Vector3, to: Vector3, offset: Vector3): Path
	return {
		fx = from.X,
		fy = from.Y,
		fz = from.Z,
		tx = to.X,
		ty = to.Y,
		tz = to.Z,
		ox = offset.X,
		oy = offset.Y,
		oz = offset.Z,
	}
end

-- 앞쪽에서 먼저 벌어졌다가 목표로 모인다.
local function onPath(path: Path, a: number): (number, number, number)
	local s = math.sqrt(a)
	local open = 4 * s * (1 - s)
	return path.fx + (path.tx - path.fx) * a + path.ox * open,
		path.fy + (path.ty - path.fy) * a + path.oy * open,
		path.fz + (path.tz - path.fz) * a + path.oz * open
end

local function frameOn(path: Path, alpha: number): CFrame
	local a = math.clamp(alpha, 0, 1)
	local x, y, z = onPath(path, a)
	local x0, y0, z0 = onPath(path, math.max(0, a - 0.05))
	local x1, y1, z1 = onPath(path, math.min(1, a + 0.05))
	local position = Vector3.new(x, y, z)
	local direction = Vector3.new(x1 - x0, y1 - y0, z1 - z0)
	if direction.Magnitude < 1e-3 then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, position + direction)
end

-- 쏘는 쪽에서 본 오른쪽과 위쪽.
local function sideways(from: Vector3, to: Vector3): (Vector3, Vector3)
	local direction = (to - from).Unit
	local right = direction:Cross(Vector3.yAxis)
	right = if right.Magnitude < 0.05 then Vector3.xAxis else right.Unit
	return right, right:Cross(direction)
end

local function push(part: BasePart, frame: CFrame)
	table.insert(moveParts, part)
	table.insert(moveFrames, frame)
end

----------------------------------------------------------------------------------------------------
-- 빛 조각과 먼지

local function emitterOn(anchor: Part): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Rate = 0
	emitter.Parent = anchor
	return emitter
end

-- 내뿜는 자리 몇 개를 미리 만들어 두고 돌려 쓴다.
-- (방금 만든 것은 그 프레임에 내뿜어도 보이지 않는 일이 있고, 매번 만들고 지우는 것보다 가볍다.)
local function buildEmitters()
	table.clear(burstAnchors)
	table.clear(burstEmitters)
	table.clear(dustAnchors)
	table.clear(dustEmitters)
	for index = 1, BURST_POOL + DUST_POOL do
		local forBurst = index <= BURST_POOL
		local anchor = DebrisPool.newPart(if forBurst then "Burst" else "Dust")
		anchor.Size = Vector3.new(0.2, 0.2, 0.2)
		anchor.Transparency = 1
		anchor.Parent = if forBurst then ArrowFx.folder() else pool()
		local emitter = emitterOn(anchor)
		if forBurst then
			emitter.Size = NumberSequence.new(0.9, 0)
			emitter.Lifetime = NumberRange.new(0.25, 0.5)
			emitter.Speed = NumberRange.new(12, 30)
			emitter.SpreadAngle = Vector2.new(180, 180)
			emitter.Drag = 3
			emitter.Acceleration = Vector3.new(0, -30, 0)
			emitter.LightEmission = 0.8
			table.insert(burstAnchors, anchor)
			table.insert(burstEmitters, emitter)
		else
			emitter.Color = ColorSequence.new(Color3.fromRGB(206, 196, 180))
			emitter.Transparency = NumberSequence.new(0.45, 1)
			emitter.Lifetime = NumberRange.new(0.5, 1)
			emitter.Speed = NumberRange.new(6, 18)
			emitter.SpreadAngle = Vector2.new(180, 60)
			emitter.Drag = 4
			emitter.Acceleration = Vector3.new(0, 4, 0)
			table.insert(dustAnchors, anchor)
			table.insert(dustEmitters, emitter)
		end
	end
end

-- 맞은 자리에서 빛 조각이 튄다.
function ArrowFx.burst(position: Vector3, color: Color3, amount: number)
	burstIndex = burstIndex % BURST_POOL + 1
	local anchor = burstAnchors[burstIndex]
	if not anchor or not anchor:IsDescendantOf(Workspace) then
		buildEmitters() -- 처음이거나, 누가 지웠다면 다시 만든다
		anchor = burstAnchors[burstIndex]
	end
	local emitter = burstEmitters[burstIndex]
	anchor.Position = position
	emitter.Color = ColorSequence.new(color)
	emitter:Emit(amount)
end

-- 돌먼지가 인다. size 는 먼지 한 덩이의 크기(스터드).
function ArrowFx.dust(position: Vector3, amount: number, size: number)
	dustIndex = dustIndex % DUST_POOL + 1
	local anchor = dustAnchors[dustIndex]
	if not anchor or not anchor:IsDescendantOf(Workspace) then
		buildEmitters()
		anchor = dustAnchors[dustIndex]
	end
	local emitter = dustEmitters[dustIndex]
	anchor.Position = position
	emitter.Size = NumberSequence.new(math.min(9, size * 0.4), math.min(10, size))
	emitter:Emit(amount)
end

-- 화면을 짧게 흔든다. 움직임 줄이기를 켠 사람에게는 하지 않는다.
function ArrowFx.shake(power: number)
	if Comfort.calm() then
		return
	end
	shakeAge = 0
	shakePower = power
end

-- 지금 카메라를 얼마나 비켜 놓을까(스터드). 카메라가 매 프레임 물어본다.
function ArrowFx.shakeOffset(): Vector3
	local left = math.max(0, 1 - shakeAge / SHAKE_SECONDS) * shakePower
	if left <= 0 or Comfort.calm() then
		return Vector3.zero
	end
	return Vector3.new(math.sin(clock * 71) * 0.7, math.sin(clock * 97) * 0.55, 0) * left
end

----------------------------------------------------------------------------------------------------
-- 작은 화살

local function paintSmall(small: Small, tier: number, turn: number)
	small.tier = tier
	for index, piece in Bodies.small(tier) do
		Bodies.paint(small.parts[index], piece, Bodies.smallScale(tier), turn)
	end
end

-- 쉬는 자리를 찾는다. 없으면 이미 꽂힌 것 가운데 가장 오래된 것을 쓴다.
local function freeSmall(tier: number): Small?
	local home = pool()
	local other: Small? = nil
	local oldest: Small? = nil
	local oldestAge = -1
	for _, small in smalls do
		if not small.busy then
			if small.tier == tier then
				return small
			end
			other = other or small
		elseif small.landed and small.age - small.duration > oldestAge then
			oldest = small
			oldestAge = small.age - small.duration
		end
	end
	if not other and #smalls < MAX_SMALL then
		local parts = {}
		for index = 1, 2 do
			local part = DebrisPool.newPart("Arrow")
			part.Parent = home
			parts[index] = part
		end
		local made: Small = {
			tier = 0,
			parts = parts,
			busy = false,
			landed = false,
			age = 0,
			duration = 0,
			stick = 0,
			path = makePath(Vector3.zero, Vector3.zero, Vector3.zero),
			frame = CFrame.identity,
			bounce = Vector3.zero,
			color = Color3.new(1, 1, 1),
		}
		table.insert(smalls, made)
		paintSmall(made, tier, #smalls)
		return made
	end
	local found = other or oldest
	if found and found.tier ~= tier then
		paintSmall(found, tier, math.random(1, 12))
	end
	return found
end

local function launchSmall(tier: number, path: Path, duration: number, delay: number, color: Color3)
	local small = freeSmall(tier)
	if not small then
		return
	end
	small.busy = true
	small.landed = false
	small.age = -delay
	small.duration = duration
	small.stick = DebrisPool.limits().stick
	small.path = path
	small.color = color
	launched += 1
end

local function placeSmall(small: Small, base: CFrame)
	local scale = Bodies.smallScale(small.tier)
	for index, piece in Bodies.small(small.tier) do
		push(small.parts[index], Bodies.place(base, piece, scale, clock))
	end
end

local function stepSmalls(dt: number)
	for _, small in smalls do
		if not small.busy then
			continue
		end
		small.age += dt
		if small.age < 0 then
			continue
		end
		local after = small.age - small.duration
		if after < 0 then
			placeSmall(small, frameOn(small.path, small.age / small.duration))
		elseif not small.landed then
			small.landed = true
			local path = small.path
			small.frame = frameOn(path, 1)
			small.bounce = Vector3.new(math.random(-12, 12), math.random(6, 20), math.random(8, 20))
			placeSmall(small, small.frame)
			local point = Vector3.new(path.tx, path.ty, path.tz)
			if take(sparkMeter) then
				ArrowFx.burst(point, small.color, 4)
			end
		elseif after >= small.stick then
			small.busy = false
			for _, part in small.parts do
				push(part, DebrisPool.PARK)
			end
		elseif small.tier >= 5 then
			-- 장작, 객차 조각, 물고기 ... 는 꽂히지 않고 튕겨 나와 굴러떨어진다.
			local drop = small.bounce * after - Vector3.new(0, 55 * after * after, 0)
			placeSmall(small, CFrame.new(drop) * small.frame * CFrame.Angles(after * 9, after * 4, 0))
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 큰 몸통

local function resizeBody(body: Body, diameter: number)
	body.painted = diameter
	for index, piece in body.shape.pieces do
		body.parts[index].Size = piece.size * diameter
	end
	local half = math.max(0.25, diameter * 0.4)
	local first, second = body.trail.Attachment0, body.trail.Attachment1
	if first and second then
		first.Position = Vector3.new(0, half, 0)
		second.Position = Vector3.new(0, -half, 0)
	end
end

local function freeBody(tier: number): Body?
	local home = pool()
	for _, body in bodies do
		if not body.busy and body.tier == tier then
			return body
		end
	end
	if #bodies >= MAX_BODIES then
		-- 화살을 바꿔 더 쓰지 않는 모형 하나를 버린다.
		for index, body in bodies do
			if not body.busy then
				for _, part in body.parts do
					part:Destroy()
				end
				table.remove(bodies, index)
				break
			end
		end
		if #bodies >= MAX_BODIES then
			return nil
		end
	end
	local shape = Bodies.shape(tier)
	local parts = {}
	for index, piece in shape.pieces do
		local part = DebrisPool.newPart("Body")
		Bodies.paint(part, piece, 1, index)
		part.Parent = home
		parts[index] = part
	end

	-- 꼬리 빛(스킨). 몸통마다 하나뿐이라 한 번에 하나만 빛난다.
	local carrier = parts[1]
	local a0 = Instance.new("Attachment")
	a0.Parent = carrier
	local a1 = Instance.new("Attachment")
	a1.Parent = carrier
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.22
	trail.LightEmission = 0.7
	trail.Transparency = NumberSequence.new(0.35, 1)
	trail.WidthScale = NumberSequence.new(1, 0.2)
	trail.FaceCamera = true -- 납작한 띠라서, 쏜 사람 뒤에서도 보이도록 늘 카메라를 보게 한다
	trail.Enabled = false
	trail.Parent = carrier

	local light: PointLight? = nil
	if shape.light then
		local made = Instance.new("PointLight")
		made.Color = shape.light
		made.Brightness = 3
		made.Range = 40
		made.Enabled = false
		made.Parent = carrier
		light = made
	end

	local body: Body = {
		tier = tier,
		shape = shape,
		parts = parts,
		trail = trail,
		light = light,
		busy = false,
		finale = false,
		age = 0,
		duration = 1,
		from = 1,
		size = 1,
		painted = 1,
		path = makePath(Vector3.zero, Vector3.zero, Vector3.zero),
		hit = Vector3.zero,
		color = Color3.new(1, 1, 1),
	}
	table.insert(bodies, body)
	return body
end

local function placeBody(body: Body, alpha: number)
	-- 작은 활에서 작게 나와 날아가며 커진다.
	local diameter = body.from + (body.size - body.from) * alpha ^ 1.5
	if math.abs(diameter - body.painted) > body.painted * 0.03 then
		resizeBody(body, diameter)
	end
	local path, shape = body.path, body.shape
	local base = frameOn(path, alpha)
	local flat = Vector3.new(path.tx - path.fx, 0, path.tz - path.fz)
	if shape.upright then
		-- 얼굴이 늘 쏜 사람 쪽을 보게 세우고, 살짝 기울여 돌린다.
		local position = base.Position
		base = CFrame.lookAt(position, position + (if flat.Magnitude > 0.1 then flat else -Vector3.zAxis))
			* CFrame.Angles(-0.22 + 0.44 * alpha, (alpha - 0.5) * shape.spin, 0.16 * math.sin(alpha * math.pi))
	elseif shape.spin ~= 0 then
		base *= CFrame.Angles(0, 0, body.age * shape.spin)
	end
	local distance = math.max(1, math.sqrt(flat.Magnitude ^ 2 + (path.ty - path.fy) ^ 2))
	for index, piece in shape.pieces do
		local anchor = base
		local lag = piece.lag
		if lag then
			-- 기차 칸은 앞 칸이 지나간 길을 그대로 따라온다. 아직 길에 오르지 못한 만큼은 뒤로 늘어선다.
			local behind = lag * diameter
			anchor = frameOn(path, alpha - behind / distance)
			if alpha * distance < behind then
				anchor *= CFrame.new(0, 0, behind - alpha * distance)
			end
		end
		push(body.parts[index], Bodies.place(anchor, piece, diameter, clock))
	end
end

local function launchBody(
	tier: number,
	path: Path,
	duration: number,
	delay: number,
	startSize: number,
	size: number,
	hit: Vector3,
	finale: boolean
): boolean
	local body = freeBody(tier)
	if not body then
		return false
	end
	body.busy = true
	body.finale = finale
	body.age = -delay
	body.duration = duration
	body.from = startSize
	body.size = size
	body.path = path
	body.color = Theme.Arrows[tier].head
	body.hit = hit
	resizeBody(body, startSize)
	return true
end

-- 부딪혀 깨질 때의 색
local IMPACT = {
	Theme.Arrows[1].shaft,
	Theme.Arrows[2].shaft,
	Theme.Arrows[3].shaft,
	Theme.Arrows[4].shaft,
	Color3.fromRGB(150, 104, 62),
	Color3.fromRGB(196, 52, 44),
	Color3.fromRGB(150, 210, 240),
	Color3.fromRGB(206, 198, 184),
	Color3.fromRGB(255, 120, 36),
	Color3.fromRGB(255, 240, 190),
}

local function finish(body: Body)
	body.busy = false
	body.trail.Enabled = false
	if body.light then
		body.light.Enabled = false
	end
	for _, part in body.parts do
		push(part, DebrisPool.PARK)
	end
end

-- 둥근 충격파. 번쩍이는 공은 Comfort 가 허락할 때만 보인다.
function ArrowFx.wave(point: Vector3, color: Color3, size: number)
	waveAge = 0
	waveSize = size
	flashing = Comfort.flash()
	if wave then
		wave.Color = color:Lerp(Color3.new(1, 1, 1), 0.45)
		wave.Position = Vector3.new(point.X, 0.5, point.Z)
	end
	if flash then
		flash.Color = color:Lerp(Color3.new(1, 1, 1), 0.6)
		flash.Position = point
	end
end

local function impactFinale(body: Body, point: Vector3)
	local height = DuelConfig.Boss.height
	local color = IMPACT[body.tier]
	local footZ = DuelConfig.Origin.Z + DuelConfig.Boss.z
	ArrowFx.wave(point, color, height * 2.4)
	ArrowFx.burst(point, body.color, 40)
	ArrowFx.dust(Vector3.new(point.X, 2, footZ + 4), 36, height * 0.35)
	-- 충격파를 따라 돌과 몸통 조각이 둥글게 퍼진다.
	local amount = if DebrisPool.limits().debris >= 100 then 26 else 14
	for index = 1, amount do
		local angle = index / amount * math.pi * 2
		local size = height * (0.04 + math.random() * 0.05)
		local speed = height * (1 + math.random() * 0.9)
		DebrisPool.spawn(
			CFrame.new(point.X + math.cos(angle) * 3, math.max(2, point.Y * 0.4), footZ + 3 + math.sin(angle) * 3),
			Vector3.new(size, size * 0.8, size * 1.2),
			if index % 2 == 0 then color else Theme.Duel.floor,
			Enum.Material.Slate,
			Vector3.new(math.cos(angle) * speed, 16 + math.random() * height * 0.7, math.sin(angle) * speed * 0.8 + 6)
		)
	end
	ArrowFx.shake(1)
end

local function stepBodies(dt: number)
	for _, body in bodies do
		if not body.busy then
			continue
		end
		body.age += dt
		if body.age < 0 then
			continue
		end
		if body.age < body.duration then
			placeBody(body, body.age / body.duration)
			-- 옮겨 온 자리까지 줄이 그어지지 않게, 꼬리 빛은 한 프레임 뒤에 켠다.
			if body.age > dt and not body.trail.Enabled then
				body.trail.Enabled = true
				if body.light then
					body.light.Enabled = true
				end
			end
			continue
		end
		local point = body.hit
		if body.finale then
			impactFinale(body, point)
		elseif body.tier >= 5 then
			-- 닿으면 바로 부서진다. 몸통이 보스를 가리고 서 있지 않는다.
			local color = IMPACT[body.tier]
			ArrowFx.burst(point, color, 16)
			ArrowFx.dust(point, 5, body.size * 0.5)
			DebrisPool.shower(point, 5, body.size * 0.2, color, Enum.Material.SmoothPlastic, 22)
		end
		finish(body)
	end
end

----------------------------------------------------------------------------------------------------
-- 피해 숫자

local function numberSlot(): NumberSlot
	local home = pool()
	numberIndex = numberIndex % NUMBER_POOL + 1
	local slot = numbers[numberIndex]
	if slot then
		return slot
	end
	local anchor = DebrisPool.newPart("Number")
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Transparency = 1

	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(220, 60)
	board.AlwaysOnTop = true
	board.LightInfluence = 0
	board.Parent = anchor

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.Text = ""
	label.Parent = board
	anchor.Parent = home

	local made: NumberSlot = { anchor = anchor, board = board, label = label }
	numbers[numberIndex] = made
	return made
end

-- 피해 숫자가 떠오른다.
function ArrowFx.number(position: Vector3, text: string, color: Color3, big: boolean)
	local slot = numberSlot()
	local board, label = slot.board, slot.label
	slot.anchor.Position = position
	label.Text = text
	label.TextSize = if big then 34 else 24
	label.TextColor3 = color
	label.TextTransparency = 0
	label.TextStrokeTransparency = 0.3
	local start = Vector3.new(math.random(-20, 20) / 10, 0, 0)
	board.StudsOffset = start

	local info = TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(board, info, { StudsOffset = start + Vector3.new(0, 5, 0) }):Play()
	TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
end

local function showPending()
	local at = pendingAt
	if not at or not take(numberMeter) then
		return
	end
	local text = Config.formatNumber(pendingDamage)
	local color = if pendingCrit then Theme.Ui.crit else Color3.new(1, 1, 1)
	ArrowFx.number(at, if pendingCrit then text .. "!" else text, color, pendingCrit)
	pendingAt = nil
	pendingDamage = 0
	pendingCrit = false
end

-- 한 발의 피해를 숫자로 띄운다. 숫자가 한도보다 잦으면 모아서 한 번에 띄운다.
function ArrowFx.showDamage(position: Vector3, damage: number, big: boolean)
	pendingDamage += damage
	pendingCrit = pendingCrit or big
	pendingAt = position
	showPending()
end

----------------------------------------------------------------------------------------------------
-- 쏘기

-- 화살 한 번을 그린다. 갈래가 부채꼴로 벌어졌다가 목표로 모인다.
--   aim(i) 는 i 번째 갈래가 닿을 자리, sky 는 그 가운데 하늘에서 쏟아지는 몫(0~1).
--   닿기까지의 초를 돌려준다.
function ArrowFx.volley(from: Vector3, aim: (index: number) -> Vector3, tier: number, forks: number, sky: number): number
	local to = aim(0)
	local distance = (to - from).Magnitude
	if distance < 0.5 then
		return 0
	end
	local def = Config.Arrows[tier] or Config.Arrows[1]
	local heavy = def.body > 0
	local slowest = if heavy then HEAVY_FLIGHT elseif sky > 0 then STORM_FLIGHT else MIN_FLIGHT
	local duration = math.clamp(distance / 150, slowest, 0.45)
	local color = Theme.Arrows[tier].head
	local right, up = sideways(from, to)
	local spread = math.clamp(distance * 0.13, 1, 6)

	-- 가끔 하나는 제대로 된 큰 몸통으로. 위쪽으로 크게 돌아가 내 앞 바닥을 가리지 않는다.
	if take(bodyMeter) then
		local size = math.min(Bodies.diameter(tier), MAX_DIAMETER)
		local offset = Vector3.zero
		if heavy then
			local side = if math.random() < 0.5 then -1 else 1
			offset = right * (side * (spread * 0.6 + size * 0.3)) + up * (spread * 0.7 + size * 0.6)
		end
		local reach = math.min(size * Bodies.shape(tier).length * 0.45, distance * 0.5)
		local stop = to - (to - from).Unit * reach
		launchBody(tier, makePath(from, stop, offset), duration, 0, if heavy then 0.5 else size, size, to, false)
	end

	for index = 1, forks do
		if not take(ownMeter) then
			break
		end
		-- 부채꼴: 벌어지는 각을 고르게 나누고 조금 흔든다.
		local fan = if forks > 1 then (index - 0.5) / forks * 2 - 1 else 0
		local offset = right * (fan * spread) + up * ((1 - fan * fan) * spread * 0.55 + (math.random() - 0.5) * spread * 0.4)
		local start = from
		local land = aim(index)
		local landing = duration + (math.random() * 2 - 1) * LAND_SPREAD
		local delay = math.min((index - 1) * 0.014, landing * 0.4)
		if index / forks <= sky then
			-- 폭풍: 하늘에서 비스듬히 쏟아진다.
			start = land + Vector3.new((math.random() * 2 - 1) * 26, 34 + math.random() * 14, 12 + math.random() * 22)
			offset = Vector3.zero
			delay = math.random() * landing * 0.25
		end
		launchSmall(tier, makePath(start, land, offset), landing - delay, delay, color)
	end
	return duration
end

-- 폭풍 끝의 큰 한 방: 발밑의 예고 -> 하늘에서 떨어짐 -> 충격파. seconds 초 뒤에 닿는다.
function ArrowFx.finale(from: Vector3, to: Vector3, tier: number, seconds: number)
	local height = DuelConfig.Boss.height
	local size = Bodies.finaleDiameter(tier, height)
	local side = if from.X < to.X then -1 else 1
	-- 옆 하늘에서 비스듬히 들어와야 무엇이 떨어지는지 옆모습으로 보인다.
	local sky = to + Vector3.new(side * height * 1.7, height * 1.1 + 8, height * 0.3)
	local stop = to + (sky - to).Unit * (size * Bodies.shape(tier).length * 0.35)
	local total = math.max(FINALE_FALL, seconds)
	markAge = 0
	markSeconds = total
	markSize = size * 1.15
	if mark then
		mark.Color = IMPACT[tier] or Color3.new(1, 1, 1)
		mark.Position = Vector3.new(to.X, 0.45, DuelConfig.Origin.Z + DuelConfig.Boss.z + 2)
	end
	launchBody(tier, makePath(sky, stop, Vector3.zero), FINALE_FALL, total - FINALE_FALL, size * 0.55, size, to, true)
end

-- 예고 동그라미, 충격파, 번쩍임에 쓰는 빛나는 판.
local function glowPart(name: string, shape: Enum.PartType): Part
	local part = DebrisPool.newPart(name)
	part.Shape = shape
	part.Material = Enum.Material.Neon
	part.Transparency = 1
	part.Orientation = if shape == Enum.PartType.Cylinder then Vector3.new(0, 0, 90) else Vector3.zero
	part.Parent = pool()
	return part
end

local function hide(part: Part)
	part.Transparency = 1
	part.Position = DebrisPool.PARK.Position
end

local function stepWave(dt: number)
	if mark and markAge < math.huge then
		markAge += dt
		local ratio = markAge / markSeconds
		if ratio >= 1 then
			markAge = math.huge
			hide(mark)
		else
			local size = markSize * (0.35 + 0.65 * math.min(1, ratio * 1.4))
			mark.Size = Vector3.new(0.3, size, size)
			mark.Transparency = 0.75 - 0.35 * ratio
		end
	end
	if wave and flash and waveAge < math.huge then
		waveAge += dt
		local ratio = waveAge / WAVE_SECONDS
		if ratio >= 1 then
			waveAge = math.huge
			hide(wave)
			hide(flash)
		else
			local open = 1 - (1 - ratio) * (1 - ratio)
			wave.Size = Vector3.new(0.5, waveSize * open, waveSize * open)
			wave.Transparency = 0.55 + 0.45 * ratio
			flash.Size = Vector3.one * (waveSize * (0.08 + 0.2 * open))
			flash.Transparency = if flashing then math.min(1, 0.45 + 1.1 * ratio) else 1
		end
	end
end

----------------------------------------------------------------------------------------------------

-- 지금 그리고 있는 수와 지금까지 그린 수(시험과 지표용).
function ArrowFx.stats(): { arrows: number, bodies: number, made: number, flying: number, launched: number }
	local arrows, big, flying = 0, 0, 0
	for _, small in smalls do
		if small.busy then
			arrows += 1
			if not small.landed then
				flying += 1
			end
		end
	end
	for _, body in bodies do
		if body.busy then
			big += 1
		end
	end
	return { arrows = arrows, bodies = big, made = #smalls * 2, flying = flying + big, launched = launched }
end

function ArrowFx.step(dt: number, tier: number)
	clock += dt
	shakeAge += dt
	local limits = DebrisPool.limits()
	local def = Config.Arrows[tier] or Config.Arrows[1]
	fill(ownMeter, limits.own, 12, dt)
	fill(bodyMeter, if def.body > 0 then Config.Draw.bodiesPerSecond else FULL_ARROWS_PER_SECOND, 1, dt)
	fill(numberMeter, limits.numbers, 1, dt)
	fill(sparkMeter, SPARKS_PER_SECOND, 4, dt)

	stepSmalls(dt)
	stepBodies(dt)
	stepWave(dt)
	showPending()
	if #moveParts > 0 then
		Workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(moveParts)
		table.clear(moveFrames)
	end
end

function ArrowFx.start()
	buildEmitters()
	wave = glowPart("Wave", Enum.PartType.Cylinder)
	flash = glowPart("Flash", Enum.PartType.Ball)
	mark = glowPart("Mark", Enum.PartType.Cylinder)
end

return ArrowFx
