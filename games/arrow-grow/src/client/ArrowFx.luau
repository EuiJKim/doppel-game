--!strict
-- 눈에 보이는 화살, 맞았을 때 튀는 빛, 피해 숫자. 모두 보이기만 하는 것이고 판정은 서버가 한다.
--   화살은 미리 만든 파트를 돌려 쓰고, 물리 없이 계산한 자리로 한꺼번에 옮긴다.
--   한도(Config.Draw)를 넘으면 그림만 줄인다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Layout = require(Shared:WaitForChild("Layout"))
local Theme = require(Shared:WaitForChild("Theme"))

local Aura = require(script.Parent:WaitForChild("Aura"))
local BeyondBodies = require(script.Parent:WaitForChild("BeyondBodies"))
local Bodies = require(script.Parent:WaitForChild("Bodies"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Rubble = require(script.Parent:WaitForChild("Rubble"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local ArrowFx = {}

local MAX_SMALL = 84 -- 작은 화살을 그리는 자리 수(내 것과 남의 것을 합쳐서)
local MAX_BODIES = 6 -- 큰 몸통 모형 수
local FULL_ARROWS_PER_SECOND = 4 -- 1~4번 화살은 큰 몸통 대신 깃 달린 화살을 이만큼 그린다
local OTHER_BODIES_PER_SECOND = 0.5 -- 남의 큰 몸통은 모두 합쳐 이만큼
local OTHERS_RANGE = 240 -- 이보다 멀리 있는 사람의 화살은 그리지 않는다
local BURST_POOL = 10 -- 미리 만들어 두는 "빛 조각 내뿜는 자리" 수
local DUST_POOL = 6
local NUMBER_POOL = 10
local SPARKS_PER_SECOND = 14

local TAILS, TAILS_TOUCH = 30, 12 -- 꼬리 띠를 다는 작은 화살 수(내 것과 남의 것을 합쳐서)

local FIELD_FINALE = 26 -- 낮은 마차에도 큰 한 방은 이만한 키의 상대처럼 크게 떨어진다
local FINALE_FALL = 0.5 -- 큰 한 방이 떨어지는 시간. 그 앞은 발밑의 예고다
local MIN_FLIGHT = 0.18 -- 아무리 가까워도 화살이 보이게 이만큼은 난다
local STORM_FLIGHT = 0.3 -- 폭풍: 하늘에서 쏟아지는 것이 보이게
local HEAVY_FLIGHT = 0.34 -- 5번부터: 무엇이 날아가는지 알아볼 만큼
local LAND_SPREAD = 0.035 -- 한 번에 나간 갈래가 닿는 때의 차이. 결과는 가운데에 맞춘다
local WAVE_SECONDS = 0.4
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
	big: number, -- 보통 때의 몇 배로 그리는가
	parts: { Part },
	tail: Trail?, -- 빛의 단계나 산 꼬리. 몇 개에만 단다
	own: boolean,
	busy: boolean,
	landed: boolean,
	age: number, -- 음수면 아직 나가지 않았다(한꺼번에 나가지 않게 조금씩 늦춘다)
	duration: number,
	stick: number,
	path: Path,
	frame: CFrame, -- 닿았을 때의 자리
	bounce: Vector3,
	color: Color3,
	wall: number, -- 옆 성벽에 꽂히는 화살이면 성 번호, 아니면 0
	extra: boolean, -- 분신이나 구름이 쏜 것. 휴대전화에서는 두 프레임에 한 번 옮긴다
}

-- 큰 한 방이 떨어지는 곳: 상대의 키, 발 앞의 z, 땅의 색.
type Ground = { height: number, z: number, color: Color3 }

type Body = {
	tier: number,
	shape: Bodies.Shape,
	parts: { Part },
	trail: Trail,
	light: PointLight?,
	spark: ParticleEmitter?, -- 재질이 있는 몸통에서 흩날리는 것
	tailed: boolean,
	shown: boolean, -- 꼬리와 빛을 켰는가
	busy: boolean,
	own: boolean,
	finale: Ground?, -- 큰 한 방이면 떨어지는 곳
	age: number,
	duration: number,
	from: number, -- 나올 때 지름
	size: number, -- 닿을 때 지름
	painted: number, -- 지금 입혀 둔 지름
	path: Path,
	hit: Vector3, -- 앞머리가 닿는 자리
	color: Color3,
	wall: number, -- 성벽에 꽂히는 화살이면 성 번호, 아니면 0
}

type NumberSlot = { anchor: Part, board: BillboardGui, label: TextLabel, scale: UIScale }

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
type Tail = { trail: Trail, owner: Small?, freeAt: number }
local tails: { Tail } = {} -- 작은 화살들이 돌려 쓰는 꼬리 띠
local otherTimers: { [Player]: number } = {}

local clock = 0
local beat = 0 -- 몇 번째 프레임인가
local moveParts: { BasePart } = {}
local moveFrames: { CFrame } = {}

-- 1초에 몇 번까지만 하도록 세는 것. left 가 1 이상이면 한 번 쓸 수 있다.
type Meter = { left: number }
local ownMeter: Meter = { left = 0 }
local sideMeter: Meter = { left = 0 } -- 분신의 몫. 본 화살이 다 써 버려도 분신은 쏜다
local otherMeter: Meter = { left = 0 }
local bodyMeter: Meter = { left = 1 }
local otherBodyMeter: Meter = { left = 0 }
local numberMeter: Meter = { left = 1 }
local sparkMeter: Meter = { left = 0 }
local awayMeter: Meter = { left = 0 } -- 남이 다른 곳에서 맞힌 자리에 튀는 것
local awaySparks: { { at: number, point: Vector3, place: string } } = {}

-- 분신이 있으면 내 화살의 한도에서 1초에 이만큼을 떼어 둔다. 안 쓰고 찬 것은 본 화살에 돌려주므로 합은 늘 한도 안이다.
local SIDE = { touch = 6, desktop = 12 }
local OWN_MOST, SIDE_MOST = 12, 3 -- 한꺼번에 모아 둘 수 있는 수
ArrowFx.drawn = 0 -- 지금까지 그린 내 작은 화살(시험용)
ArrowFx.clones = 0 -- 지금 내 분신의 수(SkillFx 가 적는다)

local SWELL = 1.6 -- 강화를 산 바로 뒤의 한 발은 이만큼 굵다
local swelling = false

local pendingDamage = 0
local pendingCrit = false
local pendingFinale = false
local pendingAt: Vector3? = nil

local wave: Part? = nil
local flash: Part? = nil
local mark: Part? = nil
local waveAge = math.huge
local waveSize = 1
local markAge = math.huge
local markSize = 1
local markSeconds = 1
local shakeAge = math.huge
local shakePower = 0
local shaking = false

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
	table.clear(tails)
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

-- 화면을 짧게 흔든다. 번쩍임과 흔들림을 끈 사람에게는 하지 않는다.
function ArrowFx.shake(power: number)
	if ClientState.reduced() then
		return
	end
	shakeAge = 0
	shakePower = power
end

local function stepShake(dt: number)
	if shakeAge >= SHAKE_SECONDS and not shaking then
		return
	end
	shakeAge += dt
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local left = math.max(0, 1 - shakeAge / SHAKE_SECONDS) * shakePower
	shaking = left > 0
	humanoid.CameraOffset = if shaking then Vector3.new(math.sin(clock * 71) * 0.7, math.sin(clock * 97) * 0.55, 0) * left else Vector3.zero
end

----------------------------------------------------------------------------------------------------
-- 꼬리 띠

local function newTrail(carrier: Part): Trail
	local a0 = Instance.new("Attachment")
	a0.Parent = carrier
	local a1 = Instance.new("Attachment")
	a1.Parent = carrier
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.24
	trail.LightEmission = 0.7
	trail.Transparency = NumberSequence.new(0.4, 1)
	trail.WidthScale = NumberSequence.new(1, 0.2)
	trail.FaceCamera = true -- 납작한 띠라서, 쏜 사람 뒤에서도 보이도록 늘 카메라를 보게 한다
	trail.Enabled = false
	trail.Parent = carrier
	return trail
end

local function spreadTrail(trail: Trail, half: number)
	local first, second = trail.Attachment0, trail.Attachment1
	if first and second then
		first.Position = Vector3.new(0, half, 0)
		second.Position = Vector3.new(0, -half, 0)
	end
end

-- 꼬리를 끄고 돌려준다. 그려진 띠가 다 사라질 때까지는 옮기지 않는다.
local function dropTail(small: Small)
	local trail = small.tail
	if not trail then
		return
	end
	trail.Enabled = false
	small.tail = nil
	for _, tail in tails do
		if tail.trail == trail then
			tail.owner = nil
			tail.freeAt = clock + trail.Lifetime
		end
	end
end

-- 작은 화살에 꼬리를 단다. 정해 둔 수까지만 만들고 돌려 쓴다. 남은 것이 없으면 꼬리 없이 난다.
local function wearTail(small: Small, color: ColorSequence?, wide: number)
	dropTail(small)
	if not color then
		return
	end
	local carrier = small.parts[1]
	local chosen: Tail? = nil
	for _, tail in tails do
		if not tail.owner and tail.freeAt <= clock then
			chosen = tail
			break
		end
	end
	if not chosen then
		if #tails >= (if DebrisPool.limits().debris >= 100 then TAILS else TAILS_TOUCH) then
			return
		end
		local made: Tail = { trail = newTrail(carrier), owner = nil, freeAt = 0 }
		table.insert(tails, made)
		chosen = made
	end
	local tail = chosen :: Tail
	local trail = tail.trail
	local first, second = trail.Attachment0, trail.Attachment1
	if trail.Parent ~= carrier and first and second then
		first.Parent = carrier
		second.Parent = carrier
		trail.Parent = carrier
	end
	tail.owner = small
	small.tail = trail
	trail.Color = color
	local size = carrier.Size
	spreadTrail(trail, math.clamp(math.min(size.X, size.Y, size.Z) * 0.5 * wide, 0.22, 0.6))
end

----------------------------------------------------------------------------------------------------
-- 작은 화살

local function paintSmall(small: Small, tier: number, turn: number)
	small.tier = tier
	for index, piece in Bodies.small(tier) do
		Bodies.paint(small.parts[index], piece, Bodies.smallScale(tier) * small.big, turn)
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
			big = 1,
			parts = parts,
			tail = nil,
			own = true,
			busy = false,
			landed = false,
			age = 0,
			duration = 0,
			stick = 0,
			path = makePath(Vector3.zero, Vector3.zero, Vector3.zero),
			frame = CFrame.identity,
			bounce = Vector3.zero,
			color = Color3.new(1, 1, 1),
			wall = 0,
			extra = false,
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

local function launchSmall(
	tier: number,
	path: Path,
	duration: number,
	delay: number,
	color: Color3,
	wall: number,
	own: boolean,
	tail: ColorSequence?,
	wide: number,
	extra: boolean?
)
	local small = freeSmall(tier)
	if not small then
		return
	end
	local big = if own and swelling then SWELL else 1
	if small.big ~= big then
		small.big = big
		paintSmall(small, tier, math.random(1, 12))
	end
	small.busy = true
	small.landed = false
	small.age = -delay
	small.duration = duration
	small.stick = DebrisPool.limits().stick
	small.path = path
	small.color = color
	small.wall = wall
	small.own = own
	small.extra = extra == true
	wearTail(small, tail, wide)
	if own then
		ArrowFx.drawn += 1
	end
end

local BURIED = -2.5 -- 이보다 아래면 땅속이다

local function placeSmall(small: Small, base: CFrame)
	local scale = Bodies.smallScale(small.tier) * small.big
	for index, piece in Bodies.small(small.tier) do
		push(small.parts[index], Bodies.place(base, piece, scale, clock))
	end
end

local function stepSmalls(dt: number)
	beat += 1
	local touch = InputMode.get() == "touch"
	for index, small in smalls do
		if not small.busy then
			continue
		end
		small.age += dt
		if small.age < 0 then
			continue
		end
		local after = small.age - small.duration
		if after < 0 then
			if touch and small.extra and (beat + index) % 2 == 0 then
				continue
			end
			local frame = frameOn(small.path, small.age / small.duration)
			placeSmall(small, frame)
			-- 옮겨 온 자리까지 줄이 그어지지 않게, 꼬리는 한 프레임 뒤에 켠다.
			if small.tail and small.age > dt and not Aura.hushed() then
				small.tail.Enabled = true
			end
			if small.own then
				Aura.spark(frame.Position)
			end
		elseif not small.landed then
			small.landed = true
			dropTail(small)
			local path = small.path
			small.frame = frameOn(path, 1)
			small.bounce = Vector3.new(math.random(-12, 12), math.random(6, 20), math.random(8, 20))
			placeSmall(small, small.frame)
			local point = Vector3.new(path.tx, path.ty, path.tz)
			if small.wall > 0 then
				Rubble.stray(small.wall, point, Vector3.new(path.tx - path.fx, path.ty - path.fy, path.tz - path.fz))
			end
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
			if small.frame.Position.Y + drop.Y < BURIED then
				-- 땅속으로 들어가 보이지 않는다. 더 옮기지 않고 거둔다.
				small.busy = false
				for _, part in small.parts do
					push(part, DebrisPool.PARK)
				end
				continue
			end
			if touch and (beat + index) % 3 ~= 0 then
				continue -- 튕겨 나온 작은 것은 세 프레임에 한 번 옮긴다. 날아가는 화살은 매 프레임 옮긴다
			end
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
	spreadTrail(body.trail, math.min(half * 0.4, 1.1)) -- 넓으면 따라가는 눈에 보스가 가린다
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
	local trail = newTrail(carrier)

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

	local spark: ParticleEmitter? = nil
	if shape.spark then
		local made = Instance.new("ParticleEmitter")
		made.Enabled = false
		made.Rate = 16
		made.Color = ColorSequence.new(shape.spark)
		made.Lifetime = NumberRange.new(0.25, 0.5)
		made.Speed = NumberRange.new(2, 8)
		made.SpreadAngle = Vector2.new(180, 180)
		made.LightEmission = 0.8
		made.Parent = carrier
		spark = made
	end

	local body: Body = {
		tier = tier,
		shape = shape,
		parts = parts,
		trail = trail,
		light = light,
		spark = spark,
		tailed = true,
		shown = false,
		busy = false,
		own = true,
		finale = nil,
		age = 0,
		duration = 1,
		from = 1,
		size = 1,
		painted = 1,
		path = makePath(Vector3.zero, Vector3.zero, Vector3.zero),
		hit = Vector3.zero,
		color = Color3.new(1, 1, 1),
		wall = 0,
		extra = false,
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
		if shape.lean then
			base *= shape.lean
		end
		if shape.roll then
			base *= CFrame.Angles(0, 0, body.age * shape.roll) -- 관람차와 별 소용돌이는 바퀴처럼 돈다
		end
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
	own: boolean,
	skinId: string,
	hit: Vector3,
	finale: Ground?,
	wall: number,
	tail: ColorSequence?
): boolean
	local body = freeBody(tier)
	if not body then
		return false
	end
	local skin = Theme.skin(skinId)
	body.busy = true
	body.own = own
	body.finale = finale
	body.age = -delay
	body.duration = duration
	body.from = startSize
	body.size = size
	body.path = path
	body.color = skin.burst
	body.hit = hit
	body.wall = wall
	resizeBody(body, startSize)
	body.tailed = tail ~= nil
	if tail then
		body.trail.Color = tail
	end
	if body.spark then
		body.spark.Size = NumberSequence.new(math.clamp(size * 0.16, 0.5, 3), 0)
	end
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

-- 깊은 화살(21번부터)은 재질의 빛으로 깨진다.
local function impactLook(tier: number): (Color3, Enum.Material)
	local body, finish = Theme.lookOf(tier)
	if finish then
		return finish.base:Lerp(finish.glow, 0.35), finish.material
	elseif BeyondBodies.breaks(body) then
		return Ui.arrowColor(tier), Enum.Material.SmoothPlastic
	end
	return IMPACT[tier] or Color3.new(1, 1, 1), Enum.Material.SmoothPlastic
end

-- 11~20번 몸통은 저마다 다르게 부서진다. 그랬으면 true.
local function breakApart(tier: number, point: Vector3, count: number, size: number, force: number): boolean
	local body, finish = Theme.lookOf(tier)
	if not BeyondBodies.breaks(body) then
		return false
	end
	local tint, skin: Enum.Material? = nil, nil
	if finish then
		local color, material = impactLook(tier)
		tint, skin = color, material
	end
	BeyondBodies.shatter(body, point, count, size, force, tint, skin)
	return true
end

local function finish(body: Body)
	body.busy = false
	body.shown = false
	body.trail.Enabled = false
	if body.spark then
		body.spark.Enabled = false
	end
	if body.light then
		body.light.Enabled = false
	end
	for _, part in body.parts do
		push(part, DebrisPool.PARK)
	end
end

local function impactFinale(body: Body, ground: Ground, point: Vector3)
	local height, footZ = ground.height, ground.z
	local color, material = impactLook(body.tier)
	waveAge = 0
	waveSize = height * 3.4
	if wave then
		wave.Color = color:Lerp(Color3.new(1, 1, 1), 0.45)
		wave.Position = Vector3.new(point.X, 0.5, footZ + 2)
	end
	if flash then
		flash.Color = color:Lerp(Color3.new(1, 1, 1), 0.6)
		flash.Position = point
	end
	ArrowFx.burst(point, body.color, 40)
	ArrowFx.dust(Vector3.new(point.X, 2, footZ + 4), 36, height * 0.35)
	-- 충격파를 따라 돌과 몸통 조각이 둥글게 퍼진다.
	local amount = if DebrisPool.limits().debris >= 100 then 26 else 14
	local mine = math.floor(amount * 0.65)
	if breakApart(body.tier, Vector3.new(point.X, math.max(3, point.Y * 0.5), footZ + 3), mine, height * 0.1, height / 17) then
		amount -= mine -- 나머지만 땅의 돌로 퍼진다. 모두 합친 수는 같다
	end
	for index = 1, amount do
		local angle = index / amount * math.pi * 2
		local size = height * (0.04 + math.random() * 0.05)
		local speed = height * (1 + math.random() * 0.9)
		DebrisPool.spawn(
			CFrame.new(point.X + math.cos(angle) * 3, math.max(2, point.Y * 0.4), footZ + 3 + math.sin(angle) * 3),
			Vector3.new(size, size * 0.8, size * 1.2),
			if index % 2 == 0 then color else ground.color,
			if index % 2 == 0 then material else Enum.Material.Slate,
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
			if body.age > dt and not body.shown then
				body.shown = true
				body.trail.Enabled = body.tailed
				if body.light then
					body.light.Enabled = true
				end
				if body.spark then
					body.spark.Enabled = not ClientState.reduced()
				end
			end
			continue
		end
		local path = body.path
		local point = body.hit
		if body.wall > 0 then
			Rubble.stray(body.wall, point, Vector3.new(path.tx - path.fx, path.ty - path.fy, path.tz - path.fz))
		end
		if body.finale then
			impactFinale(body, body.finale, point)
		elseif body.tier >= 5 then
			-- 닿으면 바로 부서진다. 몸통이 보스를 가리고 서 있지 않는다.
			local color, material = impactLook(body.tier)
			ArrowFx.burst(point, color, 16)
			ArrowFx.dust(point, 5, body.size * 0.5)
			if not breakApart(body.tier, point, if body.own then 6 else 2, body.size * 0.13, 1) then
				DebrisPool.shower(point, if body.own then 5 else 2, body.size * 0.2, color, material, 22)
			end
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
	local scale = Instance.new("UIScale")
	scale.Parent = label
	anchor.Parent = home

	local made: NumberSlot = { anchor = anchor, board = board, label = label, scale = scale }
	numbers[numberIndex] = made
	return made
end

-- 피해 숫자가 떠오른다.
function ArrowFx.number(position: Vector3, text: string, color: Color3, big: boolean, huge: boolean?)
	local slot = numberSlot()
	local board, label = slot.board, slot.label
	slot.anchor.Position = position
	label.Text = text
	label.TextSize = if huge then 52 elseif big then 34 else 24
	label.TextColor3 = color
	label.TextTransparency = 0
	label.TextStrokeTransparency = 0.3
	local start = Vector3.new(math.random(-20, 20) / 10, 0, 0)
	board.StudsOffset = start
	local aside = 0
	slot.scale.Scale = 1
	if (big or huge) and not ClientState.reduced() then
		-- 치명타는 크게 튀었다가 옆으로 떠오른다.
		aside = if start.X < 0 then -2.5 else 2.5
		slot.scale.Scale = 1.6
		TweenService:Create(slot.scale, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end

	local info = TweenInfo.new(if huge then 1.2 else 0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(board, info, { StudsOffset = start + Vector3.new(aside, 5, 0) }):Play()
	TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
end

local function showPending()
	local at = pendingAt
	if not at or not take(numberMeter) then
		return
	end
	local text = Formulas.formatNumber(pendingDamage)
	local color = if pendingCrit then Theme.Ui.crit else Color3.new(1, 1, 1)
	ArrowFx.number(at, if pendingCrit then text .. "!" else text, if pendingFinale then Theme.Gold else color, pendingCrit, pendingFinale)
	pendingAt = nil
	pendingDamage = 0
	pendingCrit = false
	pendingFinale = false
end

-- 서버가 알려 준 한 번의 결과를 숫자와 빛으로 보여 준다. 숫자가 한도보다 잦으면 모아서 한 번에 띄운다.
function ArrowFx.showHit(position: Vector3, damage: number, crit: boolean, blocked: boolean, skinId: string, finale: boolean?)
	if blocked then
		if take(numberMeter) then
			ArrowFx.number(position, "튕김", Theme.Ui.textDim, false)
		end
		return
	end
	pendingDamage += damage
	pendingCrit = pendingCrit or crit
	pendingFinale = pendingFinale or finale == true
	pendingAt = position
	showPending()
	ArrowFx.burst(position, Aura.burstColor(skinId), if crit then 14 else 7)
end

----------------------------------------------------------------------------------------------------
-- 쏘기

-- 다음 한 발을 굵게 그린다.
function ArrowFx.swell()
	swelling = true
end

-- 마차나 수정이 벽을 가리는 자리. 그 뒤로는 화살을 흘리지 않는다.
local function coverOf(place: string): Layout.Box?
	local state = ClientState.get()
	local fields = state and state.session.fields
	local target = fields and (if place == "wagon" then fields.wagon else fields.rock)
	return if target then Layout.fieldBox(place :: any, target, Workspace:GetServerTimeNow()) else nil
end

-- 화살 한 번을 그린다. 갈래가 부채꼴로 벌어졌다가 목표로 모인다.
local function draw(
	from: Vector3,
	to: Vector3,
	tier: number,
	skinId: string,
	forks: number,
	storm: boolean,
	stage: number?,
	own: boolean,
	light: number,
	least: number?,
	place: string?
): number
	local distance = (to - from).Magnitude
	if distance < 0.5 then
		return 0
	end
	local def = Formulas.arrowDef(tier)
	local heavy = def.body > 0
	-- 이번에 나간 것은 모두 이 시간에 닿는다. 결과(숫자, 부서짐)도 이때 보인다.
	local slowest = if heavy then HEAVY_FLIGHT elseif storm then STORM_FLIGHT else MIN_FLIGHT
	local duration = math.max(math.clamp(distance / Config.Combat.arrowSpeed, slowest, 0.7), least or 0)
	local meter = if own then ownMeter else otherMeter
	local color = if own then Aura.burstColor(skinId) else Theme.skin(skinId).burst
	local tail, wide = Aura.tail(light, skinId)
	if not own then
		wide *= 0.5
	end
	local right, up = sideways(from, to)
	local spread = math.clamp(distance * 0.13, 1, 11)

	-- 목표를 빗나가 성벽에 꽂히는 화살이면, 갈래 모두가 쏜 자리의 성벽을 부순다.
	local missed = 0
	local slot = if stage then Layout.slot(stage) elseif place and own then Rubble.FIELDS[place] else nil -- 벽은 자리 번호로 센다
	local cover = if place and slot then coverOf(place) else nil
	if slot then
		local state = ClientState.get()
		if Rubble.onWall(slot, to, state ~= nil and state.profile.gates[slot] == true) then
			missed = slot
		end
	end

	-- 하나는 제대로 된 몸통으로. 5번부터는 1초 1.5발뿐이라 나머지는 작은 것으로 쏟는다.
	local lead = take(if own then bodyMeter else otherBodyMeter)
	if lead then
		local size = Bodies.diameter(tier)
		local offset = Vector3.zero
		if heavy then
			local side = if math.random() < 0.5 then -1 else 1
			offset = right * (side * (spread * 0.9 + size * 0.5)) + up * (spread * 0.5 + size * 0.45)
		end
		-- 가운데가 아니라 앞머리가 맞은 자리에 닿도록 조금 덜 간다.
		local reach = math.min(size * Bodies.shape(tier).length * 0.45, distance * 0.5)
		local stop = to - (to - from).Unit * reach
		lead = launchBody(
			tier,
			makePath(from, stop, offset),
			duration,
			0,
			if heavy then 0.5 else size,
			size,
			own,
			skinId,
			to,
			nil,
			missed,
			tail
		)
	end

	local count = if lead and not heavy then forks - 1 else forks
	for index = 1, count do
		if not take(meter) then
			break
		end
		-- 부채꼴: 벌어지는 각을 고르게 나누고 조금 흔든다.
		local fan = if count > 1 then (index - 0.5) / count * 2 - 1 else 0
		local offset = right * (fan * spread) + up * ((1 - fan * fan) * spread * 0.55 + (math.random() - 0.5) * spread * 0.4)
		local start = from
		local land = to
		local wall = missed
		if slot and missed == 0 and forks > 1 and index > 1 and math.random() < Config.Wall.strayShare then
			local spot = Rubble.strayPoint(slot, to, cover)
			if spot then
				land = spot
				wall = slot
			end
		elseif index > 1 or lead then
			local loose = math.min(3.2, 0.5 + forks * 0.3)
			land = to + right * ((math.random() * 2 - 1) * loose) + up * ((math.random() * 2 - 1) * loose)
		end
		local landing = duration + (math.random() * 2 - 1) * LAND_SPREAD
		local delay = math.min((index - 1) * 0.014, landing * 0.4)
		if storm and index % 2 == 0 then
			-- 폭풍: 절반은 하늘에서 비스듬히 쏟아진다.
			start = land + Vector3.new((math.random() * 2 - 1) * 34, 62 + math.random() * 24, 22 + math.random() * 34)
			offset = Vector3.zero
			delay = math.random() * landing * 0.25
		end
		launchSmall(
			tier,
			makePath(start, land, offset),
			landing - delay,
			delay,
			color,
			wall,
			own,
			if tail then (Aura.tail(light, skinId, index)) else nil,
			wide
		)
	end
	return duration
end

-- 내 화살 한 번. 본 화살이 닿기까지의 초를 돌려준다.
-- place 가 "wagon" 이나 "rock" 이면 성벽 대신 그 섬의 바위벽을 부순다.
-- least 를 주면 적어도 그만큼은 난다(앞 화살을 앞지르지 않게). stage 를 주면 갈래 일부가 옆 성벽에 꽂히고, 그 자리의 성벽이 내 화면에서 부서진다.
function ArrowFx.volley(
	from: Vector3,
	to: Vector3,
	tier: number,
	skinId: string,
	forks: number,
	storm: boolean,
	stage: number?,
	least: number?,
	place: string?
): number
	local field = if place and Rubble.FIELDS[place] then place else nil
	local seconds = draw(from, to, tier, skinId, forks, storm, if field then nil else stage, true, Aura.level(), least, field)
	swelling = false
	return seconds
end

-- 분신(clone)이나 구름이 쏜 화살 하나. 내 분신은 떼어 둔 몫을, 구름은 본 화살의 몫을 쓴다. 그렸으면 true.
function ArrowFx.side(from: Vector3, to: Vector3, tier: number, skinId: string, seconds: number, own: boolean, clone: boolean?): boolean
	local meter = if not own then otherMeter elseif clone then sideMeter else ownMeter
	if (to - from).Magnitude < 0.5 or not take(meter) then
		return false
	end
	local right, up = sideways(from, to)
	local land = to + right * ((math.random() * 2 - 1) * 2) + up * ((math.random() * 2 - 1) * 2)
	local color = if own then Aura.burstColor(skinId) else Theme.skin(skinId).burst
	launchSmall(tier, makePath(from, land, up * 2.5), seconds, 0, color, 0, own, nil, 1, true)
	return true
end

-- 남의 화살을 그릴 때마다 부른다(SkillFx 가 분신의 화살을 더한다).
ArrowFx.onOther = nil :: ((Player, Vector3, number, string, number) -> ())?

-- 폭풍 끝의 큰 한 방: 발밑의 예고 -> 하늘에서 떨어짐 -> 충격파. seconds 초 뒤에 닿는다. 그 초를 돌려준다.
function ArrowFx.finale(from: Vector3, to: Vector3, tier: number, skinId: string, stage: number?, seconds: number?, place: string?): number
	local area = if place then Layout.Fields[place] else nil
	local ground: Ground
	if place and area then
		local _, tall, deep = Layout.fieldSize(place :: any)
		ground = {
			height = math.max(FIELD_FINALE, tall),
			z = area.targetZ + deep / 2,
			color = Theme.FieldSky[place].haze,
		}
	else
		local at = stage or tier
		local _, _, footZ = Layout.bossFeet(at)
		ground = { height = Formulas.stageDef(at).bossH, z = footZ, color = Theme.stageLook(at).plaza }
	end
	local height = ground.height
	local size = Bodies.finaleDiameter(tier, height)
	local side = if from.X < to.X then -1 else 1
	-- 옆 하늘에서 비스듬히 들어와야 무엇이 떨어지는지 옆모습으로 보인다.
	local sky = to + Vector3.new(side * height * 2.1, height * 1.5 + 12, height * 0.55)
	local stop = to + (sky - to).Unit * (size * Bodies.shape(tier).length * 0.35)

	local total = math.max(FINALE_FALL, seconds or Config.Storm.finaleDelay)
	markAge = 0
	markSeconds = total
	markSize = size * 1.15
	if mark then
		mark.Color = impactLook(tier)
		mark.Position = Vector3.new(to.X, 0.45, ground.z + 2)
	end
	launchBody(
		tier,
		makePath(sky, stop, Vector3.zero),
		FINALE_FALL,
		total - FINALE_FALL,
		size * 0.55,
		size,
		true,
		skinId,
		to,
		ground,
		0,
		(Aura.tail(Aura.level(), skinId))
	)
	return total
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
			flash.Transparency = if ClientState.reduced() then 1 else math.min(1, 0.3 + 1.1 * ratio)
		end
	end
end

-- 남이 마차 길이나 채석장에서 쏘면 닿은 자리에서 작은 동전이나 수정이 튄다. 남이 부수는 것은 내 화면에 없다.
local function stepAway()
	for index = #awaySparks, 1, -1 do
		local spark = awaySparks[index]
		if clock >= spark.at then
			table.remove(awaySparks, index)
			if take(awayMeter) then
				if spark.place == "wagon" then
					DebrisPool.shower(spark.point, 1, 0.9, Theme.Gold, Enum.Material.Foil, 14, Enum.PartType.Cylinder)
				else
					DebrisPool.shower(spark.point, 1, 0.8, Theme.Gems[1], Enum.Material.Glass, 14)
				end
			end
		end
	end
end

-- 다른 사람의 화살: 서버가 붙여 둔 표시(쏘는 중인지, 겨눈 곳, 빠르기, 갈래)를 보고 여기서 흉내 내어 그린다.
local function stepOthers(dt: number)
	local localPlayer = Players.LocalPlayer
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	for _, player in Players:GetPlayers() do
		if player == localPlayer then
			continue
		end
		local firing = player:GetAttribute("ArrowFiring") == true
		local aim = player:GetAttribute("ArrowAim")
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not firing or typeof(aim) ~= "Vector3" or not root or not root:IsA("BasePart") then
			otherTimers[player] = nil
			continue
		end
		local rate = player:GetAttribute("ArrowRate")
		local timer = (otherTimers[player] or 0) + dt * (if type(rate) == "number" then rate else Config.Speed.base)
		timer = math.min(timer, 1.5) -- 게임이 잠깐 멈췄다 돌아와도 밀린 화살이 몰려 나오지 않게
		if timer >= 1 then
			timer -= 1
			local from = root.Position + Vector3.new(0, 1.5, 0)
			if (from - eye).Magnitude < OTHERS_RANGE then
				local tier = player:GetAttribute("ArrowTier")
				local skin = player:GetAttribute("ArrowSkin")
				local forks = player:GetAttribute("ArrowForks")
				local where = player:GetAttribute("Place")
				local away = if type(where) == "string" and Rubble.FIELDS[where] then where else nil
				local seconds = draw(
					from,
					aim,
					if type(tier) == "number" then math.clamp(tier, 1, Config.MAX_STAGE) else 1,
					if type(skin) == "string" then skin else "default",
					if type(forks) == "number" then math.clamp(forks, 1, 12) else 1,
					player:GetAttribute("ArrowStorm") == true,
					nil,
					false,
					Aura.levelOf(player)
				)
				local more = ArrowFx.onOther
				if more and type(tier) == "number" then
					more(player, aim, math.clamp(tier, 1, Config.MAX_STAGE), if type(skin) == "string" then skin else "default", seconds)
				end
				if away and #awaySparks < 12 then
					table.insert(awaySparks, { at = clock + seconds, point = aim, place = away })
				end
			end
		end
		otherTimers[player] = timer
	end
end

----------------------------------------------------------------------------------------------------

-- 지금 그리고 있는 수(시험과 지표용). made 는 작은 화살용으로 만들어 둔 파트 수.
function ArrowFx.stats(): { arrows: number, bodies: number, made: number, flying: number }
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
	return { arrows = arrows, bodies = big, made = #smalls * 2, flying = flying + big }
end

function ArrowFx.step(dt: number)
	clock += dt
	local limits = DebrisPool.limits()
	local state = ClientState.get()
	local def = Formulas.arrowDef(if state then state.profile.equipped else 1)
	local _, stormLeft = ClientState.storm()
	local perSecond, most = if stormLeft > 0 then limits.storm else limits.own, OWN_MOST
	if ArrowFx.clones > 0 then
		local share = if InputMode.get() == "touch" then SIDE.touch else SIDE.desktop
		local given = math.min(share * dt, SIDE_MOST - sideMeter.left)
		sideMeter.left += given
		most -= SIDE_MOST
		ownMeter.left = math.min(most, ownMeter.left + perSecond * dt - given)
	else
		sideMeter.left = 0
		fill(ownMeter, perSecond, most, dt)
	end
	fill(otherMeter, limits.others, 6, dt)
	fill(bodyMeter, if def.body > 0 then Config.Draw.bodiesPerSecond else FULL_ARROWS_PER_SECOND, 1, dt)
	fill(otherBodyMeter, OTHER_BODIES_PER_SECOND, 1, dt)
	fill(numberMeter, limits.numbers, 1, dt)
	fill(sparkMeter, SPARKS_PER_SECOND, 4, dt)

	fill(awayMeter, 5, 2, dt)
	stepOthers(dt)
	stepAway()
	stepSmalls(dt)
	stepBodies(dt)
	stepWave(dt)
	stepShake(dt)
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
	RunService.RenderStepped:Connect(ArrowFx.step)
	Players.PlayerRemoving:Connect(function(player: Player)
		otherTimers[player] = nil
	end)
end

return ArrowFx
