--!strict
-- 성벽에 사슬로 매달린 다음 화살. 못 얻은 횟수가 차면 사슬이 하나씩 끊기고, 얻는 순간 남은 사슬이 터져 내게 날아온다.
--   끊긴 수는 화면에 이미 온 값으로만 정한다. 한 줄만 남았으면 다음 보스가 꼭 준다. 그 밖에는 두 줄 아래로 내려가지 않는다.
--   지금 선 자리의 성 하나에만, 늘 왼쪽 날개벽에 단다. 오래 머문 성에서만 나온다(Prize.WAIT).
--   파트는 들보 1, 사슬 4, 몸통 8까지다. 사슬의 고리는 파트를 늘리지 않고 빛줄기(Beam)의 마디로 그린다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Layout = require(Shared:WaitForChild("Layout"))
local Pace = require(Shared:WaitForChild("Pace"))
local Rules = require(Shared:WaitForChild("Rules"))
local Types = require(Shared:WaitForChild("Types"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local Bodies = require(script.Parent:WaitForChild("Bodies"))
local CastleToy = require(script.Parent:WaitForChild("CastleToy"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local Rubble = require(script.Parent:WaitForChild("Rubble"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local StageView = require(script.Parent:WaitForChild("StageView"))
local ToyLook = require(script.Parent:WaitForChild("ToyLook"))

local Prize = {}

Prize.WAIT = 6 -- 그 성 앞에 선 지 이만큼 지나야 단다(초)
Prize.FIRST_WAIT = 0.8 -- 처음 온 사람의 1번 성
Prize.LIFT_SECONDS = 0.3 -- 장치를 피해 끌어 올리는 시간
local LOOK_EVERY = 0.1 -- 상태를 다시 읽는 사이
local CHAINS = 4
local HOOKS = { -0.38, -0.13, 0.13, 0.38 } -- 사슬이 걸린 자리. 오른쪽(보스 쪽) 끝부터 끊긴다
local LEAN = { 0, 15, 30, 52 } -- 끊긴 수마다 기운 각(도). 한 줄이면 대롱대롱 매달린다
local LEAN_UP = { 0, 12, 24, 40 } -- 서 있는 것은 덜 기운다
local FLOAT = 4 -- 가장 낮은 끝이 땅에서 이만큼은 뜬다. 모자라면 남은 사슬을 그만큼 짧게 감는다
local FLOATS: { [number]: number } = { [1] = 6, [9] = 10, [10] = 11.5 } -- 아래에 화약통, 대장간, 천문대가 있는 자리
Prize.TURN = 0.3 -- 한 줄에 매달려 도는 폭(라디안). 벽과 탑에 안 닿을 만큼만
local HEAVY = 8 -- 장치가 한 프레임에 이보다 많이 옮기면 비켜 올라간 화살은 쉰다
local BED_LEAST = 4 -- 화면이 좁아도 이만큼은 띄운다
local BED_GAP, BED_SPEED = 1, 14 -- 장치가 부순 무더기 위로 이만큼 띄우고, 이 빠르기로 오르내린다
local DIP = 3 -- 흔들릴 때도 거기서 이만큼까지만 내려간다
local SPARKS = 6

local IRON, IRON_LIGHT = Color3.fromRGB(96, 100, 114), Color3.fromRGB(178, 184, 198)
local HOT, HOT_LIGHT = Color3.fromRGB(255, 112, 32), Color3.fromRGB(255, 206, 96)
local WOOD = Color3.fromRGB(92, 60, 38)

type Chain = { part: Part, links: { Beam }, pins: { Attachment }, cut: boolean, hot: boolean, long: number }
type Hung = {
	stage: number,
	slot: number,
	shape: Bodies.Shape,
	scale: number,
	middle: Vector3, -- 몸통의 한가운데(지름 1 기준)
	wide: number, -- 매단 긴 쪽의 길이
	tall: number,
	top: number, -- 사슬이 걸리는 높이(몸통 한가운데에서)
	home: Vector3, -- 쉬는 자리
	tip: Vector3, -- 들보의 끝. 사슬이 모두 여기에 걸린다
	high: number, -- 끌어 올리는 높이
	thick: number,
	rises: { number }, -- 끊긴 수마다 사슬을 감아 올린 높이
	bar: Part,
	body: { Part },
	chains: { Chain },
	cut: number,
	hot: boolean,
	lean: number, -- 지금 기운 각(라디안)과 그 빠르기
	leanSpeed: number,
	sway: number, -- 옆으로 흔들린 각
	swaySpeed: number,
	drop: number, -- 위아래로 출렁인 높이
	dropSpeed: number,
	lift: number, -- 끌어 올린 정도(0~1)
	bed: number, -- 아래에 쌓인 무더기를 피해 들보째 올린 높이
	bedGoal: number,
	leaving: boolean, -- 끌어 올린 뒤 치운다
	age: number,
	at: CFrame, -- 마지막으로 그린 몸통의 자리
}

local hung: Hung? = nil
local home: Folder? = nil
local standing = 0 -- 지금 선 성의 번호
local stoodFor = 0 -- 거기 선 지 지난 시간
local lookWait = 0
local beat = 0
local clankAt = -math.huge
local side = 1
local parts: { BasePart } = {}
local frames: { CFrame } = {}
local places: { CFrame } = {}

local function folder(): Folder
	local current = home
	if current and current.Parent then
		return current
	end
	local made = Instance.new("Folder")
	made.Name = "ArrowPrize"
	made.Parent = Workspace
	home = made
	return made
end

----------------------------------------------------------------------------------------------------
-- 셈

-- 끊긴 사슬의 수(0~3)와, 다음에 끊길 줄에 금이 갔는가. 매달 것이 없으면 nil.
function Prize.cuts(profile: Types.Profile, stage: number): (number?, boolean)
	local special = Rules.specialDrop(profile, stage)
	if not special or special.arrow == 0 then
		return nil, false
	end
	if Rules.sureNext(profile, stage) then
		return CHAINS - 1, true
	end
	local ratio = Rules.pityOf(profile, stage) / math.max(1, special.pity - 1)
	if stage > Config.TIERS then
		ratio = math.max(ratio, (Pace.seconds(profile) - profile.tierAt) / Rules.patience(profile))
	end
	local along = ratio * (CHAINS - 1) + 1e-6
	local cut = math.clamp(math.floor(along), 0, CHAINS - 2)
	return cut, along - cut >= 0.5
end

-- 매단 몸통의 상자(지름 1 기준): 한가운데와 크기. 기차의 객차까지 친다.
local function bounds(shape: Bodies.Shape): (Vector3, Vector3)
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, piece in shape.pieces do
		local cf = (shape.lean or CFrame.identity) * CFrame.new(0, 0, piece.lag or 0) * piece.cf
		local half = piece.size / 2
		local right, up, back = cf.RightVector * half.X, cf.UpVector * half.Y, cf.LookVector * half.Z
		local reach = Vector3.new(
			math.abs(right.X) + math.abs(up.X) + math.abs(back.X),
			math.abs(right.Y) + math.abs(up.Y) + math.abs(back.Y),
			math.abs(right.Z) + math.abs(up.Z) + math.abs(back.Z)
		)
		low, high = low:Min(cf.Position - reach), high:Max(cf.Position + reach)
	end
	return (low + high) / 2, high - low
end

-- 시작 자리의 화면(16:9)에서 차지할 자리와 크기. 가로세로 0~1, 왼쪽 위가 0이다.
--   이름 띠는 0.34부터, 보스는 0.41부터다. 4:3 태블릿에서도 왼쪽이 잘리지 않는다.
local SEEN_X, SEEN_Y, SEEN_LONG = 0.24, 0.34, 0.215
local TALL_Y, TALL_LONG = 0.3, 0.2 -- 서 있는 것(달, 성)
local THIN_LONG = 0.24 -- 가는 화살(2~4번)은 더 길게
local WIDE_SCREEN = 16 / 9
local FACE = 6 -- 탑과 벽의 앞면에서 이만큼은 떨어진다

type Spot = { at: Vector3, scale: number, middle: Vector3, size: Vector3, unit: number }

-- 그 성에 매달 자리: 몸통의 한가운데, 배율(Bodies 의 지름), 몸통의 상자(스터드), 화면 가로 전체의 길이(스터드).
--   벽에 바짝 붙이면 시작 화면에서 손톱만 하다. 그래서 들보를 앞으로 길게 빼고, 화면에서 보이는 크기로 정한다.
function Prize.spot(stage: number): Spot
	local shape = Bodies.shape(stage + 1)
	local middle, size = bounds(shape)
	local long = math.max(size.X, size.Y, size.Z)
	local _, startZ = Layout.startPoint(stage)
	local pitch = Layout.startPitch(stage)
	local eyeY, eyeZ = Layout.startCamera(startZ, pitch)
	local half = math.tan(math.rad(Layout.CAMERA_FOV / 2))
	local share = if shape.upright then TALL_LONG elseif stage < 4 then THIN_LONG else SEEN_LONG
	local deep = (if shape.upright then size.Z else size.X) / long * share * WIDE_SCREEN * 2 * half * (eyeZ - Layout.WALL_Z)
	local z = Layout.WALL_Z + FACE + deep / 2
	local away = eyeZ - z
	local y = eyeY + away * math.tan(pitch + math.atan((0.5 - (if shape.upright then TALL_Y else SEEN_Y)) * 2 * half))
	local unit = (away * math.cos(pitch) + (y - eyeY) * math.sin(pitch)) * 2 * half * WIDE_SCREEN
	local scale = unit * share / long
	return {
		at = Vector3.new(Layout.stageX(stage) - (0.5 - SEEN_X) * unit, y, z),
		scale = scale,
		middle = middle * scale,
		size = size * scale,
		unit = unit,
	}
end

-- 그 성에 매단 화살의 배율. 머리 위로 날아올 때 이 크기에서 시작한다.
function Prize.scale(stage: number): number
	return Prize.spot(stage).scale
end

-- 덩이가 제 한가운데에서 아래(위)로 뻗은 길이.
local function tallOf(round: boolean, shape: Enum.PartType, cf: CFrame, size: Vector3): number
	local x = math.abs(cf.RightVector.Y) * size.X / 2
	local y = math.abs(cf.UpVector.Y) * size.Y / 2
	local z = math.abs(cf.LookVector.Y) * size.Z / 2
	if round or shape == Enum.PartType.Ball then
		return math.sqrt(x * x + y * y + z * z)
	elseif shape == Enum.PartType.Cylinder then
		return x + math.sqrt(y * y + z * z)
	end
	return x + y + z
end

-- 몸통(hull)이 그렇게 놓였을 때 조각마다의 자리를 out 에 담고, 가장 낮은 높이를 돌려준다.
--   긴 것은 눕혀 앞머리를 보스 쪽으로, 서는 것은 얼굴을 사람 쪽으로 둔다.
local function lay(shape: Bodies.Shape, middle: Vector3, scale: number, hull: CFrame, time: number, out: { CFrame }): number
	local base = hull
		* (if shape.upright then CFrame.identity else CFrame.Angles(0, -math.pi / 2, 0))
		* CFrame.new(-middle)
		* (shape.lean or CFrame.identity)
	local low = math.huge
	for index, piece in shape.pieces do
		local anchor = if piece.lag then base * CFrame.new(0, 0, piece.lag * scale) else base
		local cf = Bodies.place(anchor, piece, scale, time)
		out[index] = cf
		low = math.min(low, cf.Position.Y - tallOf(piece.round == true, piece.shape, cf, piece.size * scale))
	end
	return low
end

-- 들보 끝(tip)에서 본 몸통의 자리. 두 줄이 끊길 때까지는 들보 아래에서 기울고, 한 줄만 남으면 그 줄에 매달린다.
--   long 은 들보 끝에서 몸통의 고리까지, pin 은 마지막 줄이 걸린 고리.
local function slung(upright: boolean, lean: number, long: number, pin: Vector3, wide: number): CFrame
	local leans = if upright then LEAN_UP else LEAN
	local tilt = CFrame.Angles(0, 0, -lean)
	local share = math.clamp((math.deg(lean) - leans[3]) / (leans[4] - leans[3]), 0, 1)
	local level = Vector3.new(0, -long - pin.Y - wide * 0.1 * math.sin(lean), 0)
	return CFrame.new(level:Lerp(Vector3.new(0, -long, 0) - tilt * pin, share)) * tilt
end

-- 사슬이 걸리는 높이(몸통 한가운데에서).
local function hookHeight(spot: Spot, upright: boolean): number
	return spot.size.Y * (if upright then 0.3 else 0.22)
end

local function floatOf(stage: number): number
	return FLOATS[Layout.slot(stage)] or FLOAT
end

-- 줄이 cut 개 끊긴 채 가만히 매달린 모습: 몸통의 자리, 감아 올린 높이, 조각마다의 자리, 가장 낮은 높이.
function Prize.rest(stage: number, cut: number): (CFrame, number, { CFrame }, number)
	local shape, spot = Bodies.shape(stage + 1), Prize.spot(stage)
	local wide = if shape.upright then spot.size.X else spot.size.Z
	local pin = Vector3.new(HOOKS[1] * wide, hookHeight(spot, shape.upright), 0)
	local lean = math.rad((if shape.upright then LEAN_UP else LEAN)[cut + 1])
	local hull = CFrame.new(spot.at + Vector3.new(0, pin.Y, 0)) * slung(shape.upright, lean, 0, pin, wide)
	local out: { CFrame } = {}
	local rise = math.max(0, floatOf(stage) - lay(shape, spot.middle, spot.scale, hull, 0, out))
	hull += Vector3.new(0, rise, 0)
	return hull, rise, out, lay(shape, spot.middle, spot.scale, hull, 0, out)
end

-- 덩이의 가로(X)나 깊이(Z)의 절반. 둥근 것도 상자로 친다.
local function wideOf(cf: CFrame, size: Vector3, axis: "X" | "Z"): number
	local right, up, back = cf.RightVector, cf.UpVector, cf.LookVector
	if axis == "X" then
		return (math.abs(right.X) * size.X + math.abs(up.X) * size.Y + math.abs(back.X) * size.Z) / 2
	end
	return (math.abs(right.Z) * size.X + math.abs(up.Z) * size.Y + math.abs(back.Z) * size.Z) / 2
end

-- 시작 자리의 화면에서 그 깊이에 보이는 가장 높은 곳.
local function ceiling(stage: number, z: number): number
	local _, startZ = Layout.startPoint(stage)
	local pitch = Layout.startPitch(stage)
	local eyeY, eyeZ = Layout.startCamera(startZ, pitch)
	return eyeY + (eyeZ - z) * math.tan(pitch + math.rad(Layout.CAMERA_FOV / 2))
end

-- 장치가 터져 쌓인 무더기에 몸통이 파묻히지 않으려면 얼마나 더 떠야 하는가. 화면 위로 잘려 나가지는 않게 한다.
local function bedOf(now: Hung): number
	local heap = ToyLook.lying(now.slot)
	if #heap == 0 then
		return 0
	end
	local _, _, spots = Prize.rest(now.stage, now.cut)
	local need, high = 0, 0
	for index, piece in now.shape.pieces do
		local own = spots[index]
		high = math.max(high, own.Position.Y + tallOf(piece.round == true, piece.shape, own, piece.size * now.scale))
	end
	for _, item in heap do
		local cf, size = item.part.CFrame, item.part.Size
		local at = cf.Position
		local top = at.Y + tallOf(item.egg, item.part.Shape, cf, size)
		local wide, deep = wideOf(cf, size, "X"), wideOf(cf, size, "Z")
		for index, piece in now.shape.pieces do
			local own, long = spots[index], piece.size * now.scale
			if
				math.abs(at.X - own.Position.X) < wide + wideOf(own, long, "X") + BED_GAP
				and math.abs(at.Z - own.Position.Z) < deep + wideOf(own, long, "Z") + BED_GAP
			then
				need = math.max(need, top + BED_GAP - own.Position.Y + tallOf(piece.round == true, piece.shape, own, long))
			end
		end
	end
	return math.min(need, math.max(BED_LEAST, ceiling(now.stage, now.home.Z) - high))
end

----------------------------------------------------------------------------------------------------
-- 만들기

-- 고리 여섯 마디가 보이게 하는 투명도.
local LINKS: NumberSequence
do
	local keys: { NumberSequenceKeypoint } = {}
	for link = 0, 5 do
		table.insert(keys, NumberSequenceKeypoint.new(link / 6, 1))
		table.insert(keys, NumberSequenceKeypoint.new((link + 0.14) / 6, 0))
		table.insert(keys, NumberSequenceKeypoint.new((link + 0.78) / 6, 0))
	end
	table.insert(keys, NumberSequenceKeypoint.new(1, 1))
	LINKS = NumberSequence.new(keys)
end

local function paintChain(chain: Chain, hot: boolean)
	chain.hot = hot
	chain.part.Color = if hot then HOT else IRON
	chain.part.Material = if hot then Enum.Material.Neon else Enum.Material.Metal
	for _, links in chain.links do
		links.Color = ColorSequence.new(if hot then HOT_LIGHT else IRON_LIGHT)
		links.LightInfluence = if hot then 0 else 1
	end
end

local function newChain(where: Folder, thick: number): Chain
	local part = DebrisPool.newPart("PrizeChain")
	local pins: { Attachment }, links: { Beam } = {}, {}
	for index = 1, 3 do
		local pin = Instance.new("Attachment") -- 위 끝, 한가운데, 아래 끝
		pin.Parent = part
		pins[index] = pin
	end
	for index = 1, 2 do
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = pins[index], pins[index + 1]
		beam.Width0, beam.Width1 = thick * 1.3, thick * 1.3
		beam.CurveSize0, beam.CurveSize1 = 0, 0
		beam.FaceCamera = true
		beam.Segments = 36
		beam.Transparency = LINKS
		beam.ZOffset = 0.3
		beam.Enabled = true
		beam.Parent = part
		links[index] = beam
	end
	local chain: Chain = { part = part, links = links, pins = pins, cut = false, hot = false, long = 0 }
	paintChain(chain, false)
	part.Parent = where
	return chain
end

local function clear()
	local now = hung
	hung = nil
	if now then
		now.bar:Destroy()
		for _, part in now.body do
			part:Destroy()
		end
		for _, chain in now.chains do
			chain.part:Destroy()
		end
	end
end

local function leanOf(now: Hung): number
	return math.rad((if now.shape.upright then LEAN_UP else LEAN)[now.cut + 1])
end

local function hang(stage: number, cut: number, hot: boolean)
	clear()
	local shape = Bodies.shape(stage + 1)
	local spot = Prize.spot(stage)
	local wall = Config.Stages[Layout.slot(stage)].wallH
	local where = folder()
	local thick = spot.unit * 0.015
	local bar = DebrisPool.newPart("PrizeBar")
	local reach = spot.at.Z - Layout.WALL_Z
	bar.Size = Vector3.new(thick * 1.7, thick * 1.7, reach + 5)
	bar.Color = WOOD
	bar.Material = Enum.Material.Wood
	bar.Parent = where
	-- 밤의 성에서도 보이게 앞에서 비춘다. 들보는 거의 안 움직이므로 빛도 가만히 있다.
	local front = Instance.new("Attachment")
	front.CFrame = CFrame.new(0, -spot.unit * 0.05, bar.Size.Z / 2 + spot.unit * 0.12)
	front.Parent = bar
	local lamp = Instance.new("PointLight")
	lamp.Color = Color3.fromRGB(255, 236, 200)
	lamp.Brightness = 1.6
	lamp.Range = math.min(60, spot.unit * 0.3)
	lamp.Shadows = false
	lamp.Parent = front
	local wide = if shape.upright then spot.size.X else spot.size.Z
	local now: Hung = {
		stage = stage,
		slot = Layout.slot(stage),
		shape = shape,
		scale = spot.scale,
		middle = spot.middle,
		wide = wide,
		top = hookHeight(spot, shape.upright),
		tall = spot.size.Y,
		home = spot.at,
		tip = Vector3.new(spot.at.X, math.max(wall, spot.at.Y + spot.size.Y * 0.5 + thick * 2), spot.at.Z),
		high = wall * 0.3 + spot.unit * 0.32,
		thick = thick,
		rises = {},
		bar = bar,
		body = {},
		chains = {},
		cut = cut,
		hot = hot,
		lean = 0,
		leanSpeed = 0,
		sway = 0,
		swaySpeed = 0,
		drop = 0,
		dropSpeed = 0,
		lift = 1, -- 벽 위에서 내려온다
		bed = 0,
		bedGoal = 0,
		leaving = false,
		age = 0,
		at = CFrame.new(spot.at),
	}
	for index = 1, CHAINS do
		local _, rise = Prize.rest(stage, index - 1)
		now.rises[index] = rise
	end
	for index, piece in shape.pieces do
		local part = DebrisPool.newPart("PrizeBody")
		Bodies.paint(part, piece, spot.scale, index)
		part.Parent = where
		now.body[index] = part
	end
	for index = 1, CHAINS do
		local chain = newChain(where, thick)
		chain.cut = index > CHAINS - cut
		now.chains[index] = chain
	end
	if hot then
		paintChain(now.chains[CHAINS - cut], true)
	end
	now.lean = leanOf(now)
	hung = now
end

----------------------------------------------------------------------------------------------------
-- 움직임

local function push(part: BasePart, frame: CFrame)
	table.insert(parts, part)
	table.insert(frames, frame)
end

-- 사슬 한 줄을 위(top)에서 아래(low)까지 건다.
local function string(now: Hung, chain: Chain, top: Vector3, low: Vector3)
	local way = top - low
	local long = math.max(0.5, way.Magnitude)
	if math.abs(long - chain.long) > 0.2 then
		chain.long = long
		chain.part.Size = Vector3.new(now.thick * 0.5, long, now.thick * 0.5)
		for index, pin in chain.pins do
			pin.CFrame = CFrame.new(0, long * (2 - index) / 2, 0)
		end
	end
	local up = if way.Magnitude > 0.01 then way.Unit else Vector3.yAxis
	push(chain.part, CFrame.fromMatrix((top + low) / 2, up:Cross(Vector3.zAxis).Unit, up))
end

local function draw(now: Hung)
	local eased = now.lift * now.lift * (3 - 2 * now.lift)
	local tip = now.tip + Vector3.new(0, now.high * eased + now.bed, 0)
	local reach = now.bar.Size.Z
	push(now.bar, CFrame.new(tip + Vector3.new(0, now.thick * 0.6, now.thick - reach / 2)))

	-- 기운 각을 따라 사슬을 감는다. 한 줄만 남으면 천천히 돈다.
	local leans = if now.shape.upright then LEAN_UP else LEAN
	local rise = now.rises[1]
	for index = 2, CHAINS do
		local along = math.clamp((math.deg(now.lean) - leans[index - 1]) / (leans[index] - leans[index - 1]), 0, 1)
		rise += (now.rises[index] - now.rises[index - 1]) * along
	end
	local long = now.tip.Y - now.home.Y - now.top - rise
	local dangling = now.cut >= CHAINS - 1 and not ClientState.reduced()
	local turn = if dangling then math.sin(now.age * 1.1) * Prize.TURN else 0
	local hull = CFrame.new(tip + Vector3.new(0, now.drop, 0))
		* CFrame.Angles(0, turn, 0)
		* CFrame.Angles(0, 0, now.sway)
		* slung(now.shape.upright, now.lean, long, Vector3.new(HOOKS[1] * now.wide, now.top, 0), now.wide)
	local low = lay(now.shape, now.middle, now.scale, hull, now.age * 0.25, places)
	local lift = Vector3.new(0, math.max(0, floatOf(now.stage) + now.bed - DIP - low), 0) -- 크게 흔들려도 땅에 안 닿는다
	hull += lift
	now.at = hull
	for index, part in now.body do
		push(part, places[index] + lift)
	end

	for index, chain in now.chains do
		local top = tip + Vector3.new(HOOKS[index] * now.thick * 3, 0, 0)
		if chain.cut then
			-- 끊긴 줄은 반만 남아 늘어진다.
			local angle = 0.35 * (if index > CHAINS / 2 then 1 else -1) * (1 - 0.3 * index / CHAINS) - now.sway * 2
			local left = long * (if index % 2 == 0 then 0.55 else 0.4)
			string(now, chain, top, top + Vector3.new(math.sin(angle) * left, -math.cos(angle) * left, 0))
		else
			string(now, chain, top, (hull * CFrame.new(HOOKS[index] * now.wide, now.top, 0)).Position)
		end
	end
end

-- 용수철 하나. 목표로 출렁이며 간다.
local function spring(value: number, speed: number, goal: number, stiff: number, damp: number, dt: number): (number, number)
	speed += ((goal - value) * stiff - speed * damp) * dt
	return value + speed * dt, speed
end

local function jolt(now: Hung, power: number)
	side = -side
	now.swaySpeed += 1.5 * power * side
	now.leanSpeed += 2.2 * power
	now.dropSpeed -= 11 * power
end

-- 사슬 한 줄이 끊긴다: 불똥과 튀는 고리.
local function snap(now: Hung, chain: Chain)
	local at = chain.part.Position
	ArrowFx.burst(at, HOT_LIGHT, SPARKS)
	DebrisPool.shower(at, 3, now.thick * 1.1, IRON_LIGHT, Enum.Material.Metal, 16)
end

-- 새로 끊길 줄과 금 간 줄을 맞춘다.
local function settle(now: Hung, cut: number, hot: boolean)
	if cut ~= now.cut then
		for index = CHAINS - cut + 1, CHAINS - now.cut do
			snap(now, now.chains[index])
		end
		if cut > now.cut then
			Sfx.play("toyClang", 0.75 + 0.12 * cut, 0.8)
			jolt(now, 1)
		end
		now.cut = cut
		for index, chain in now.chains do
			chain.cut = index > CHAINS - cut
			paintChain(chain, false)
		end
		now.hot = false
	end
	if hot ~= now.hot then
		now.hot = hot
		paintChain(now.chains[CHAINS - cut], hot)
	end
end

-- 지금 선 성에 매달 것이 있는지 본다.
local function look(passed: number)
	local state = ClientState.get()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local slot = nil
	if state and root and root:IsA("BasePart") and Layout.placeOf(root.Position.X, root.Position.Z) == "castle" then
		slot = Layout.zoneOf(root.Position.X, root.Position.Z)
	end
	local stage = if slot then ClientState.stageAt(slot) else 0
	if stage ~= standing then
		standing, stoodFor = stage, 0
	end
	if not state or stage == 0 or not StageView.ready(stage) then
		clear()
		return
	end
	stoodFor += passed
	local profile = state.profile
	local now = hung
	if now and now.stage ~= stage then
		clear()
		now = nil
	end
	local cut: number?, hot: boolean = nil, false
	if profile.rampage == 0 and profile.plant == 0 then
		cut, hot = Prize.cuts(profile, stage)
	end
	if not cut then
		if now then
			now.leaving = true
		end
	elseif now then
		now.leaving = false
		settle(now, cut, hot)
		now.bedGoal = bedOf(now)
	elseif
		stoodFor >= (if stage == 1 and Rules.isFirst(profile) then Prize.FIRST_WAIT else Prize.WAIT)
		and CastleToy.busySide(Layout.slot(stage)) >= 0
	then
		hang(stage, cut, hot)
	end
end

local function step(dt: number)
	beat += 1
	lookWait += dt
	if lookWait >= LOOK_EVERY then
		look(lookWait)
		lookWait = 0
	end
	local now = hung
	if not now then
		return
	end
	now.age += dt
	local calm = ClientState.reduced()
	local goal = if now.leaving or CastleToy.busySide(now.slot) < 0 or Rubble.toppling(now.slot) then 1 else 0
	local before = now.lift
	if before > 0 and ToyLook.airborne(now.slot, -1) then
		goal = 1 -- 터진 덩이가 다 떨어진 뒤에 내려온다
	end
	if goal == 1 and before >= 1 and not now.leaving and CastleToy.moved > HEAVY then
		now.age -= dt
		return -- 다 올라가 비켜 있는 동안 장치가 많이 옮기면 잠깐 멈춘다(한 프레임에 옮기는 파트를 아낀다)
	end
	local bed = now.bed
	now.bed = if before >= 1 then now.bedGoal else math.clamp(now.bedGoal, bed - BED_SPEED * dt, bed + BED_SPEED * dt)
	now.lift = if goal > before
		then math.min(1, before + dt / Prize.LIFT_SECONDS)
		else math.max(goal, before - dt / (Prize.LIFT_SECONDS * 1.6))
	if now.leaving and now.lift >= 1 then
		clear()
		return
	end
	if before > 0 and now.lift <= 0 and not calm then
		jolt(now, 0.7) -- 내려와 덜컹 걸린다
	end
	local lean = leanOf(now)
	if calm then
		now.lean, now.sway, now.drop = lean, 0, 0
		now.leanSpeed, now.swaySpeed, now.dropSpeed = 0, 0, 0
	else
		-- 느린 프레임에서 용수철이 튀지 않게 잘게 나눈다.
		local pieces = math.clamp(math.ceil(dt * 60), 1, 6)
		local part = math.min(dt, 0.1) / pieces
		for _ = 1, pieces do
			now.lean, now.leanSpeed = spring(now.lean, now.leanSpeed, lean, 70, 3.4, part)
			now.sway, now.swaySpeed = spring(now.sway, now.swaySpeed, 0, 30, 1.6, part)
			now.drop, now.dropSpeed = spring(now.drop, now.dropSpeed, 0, 190, 7, part)
		end
	end
	local lively = before ~= now.lift
		or bed ~= now.bed
		or math.abs(now.leanSpeed) + math.abs(now.swaySpeed) + math.abs(now.dropSpeed) * 0.2 > 0.5
	if lively or beat % 2 == 0 then
		draw(now)
		Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(parts)
		table.clear(frames)
	end
end

----------------------------------------------------------------------------------------------------

-- 그 성의 보스가 쓰러졌다: 덜컹 흔들린다.
function Prize.jolt(stage: number)
	local now = hung
	if not now or now.stage ~= stage or ClientState.reduced() then
		return
	end
	jolt(now, 0.8)
	local clock = os.clock()
	if clock - clankAt > 1.2 then
		clankAt = clock
		Sfx.play("toyClang", 1.1, 0.25)
	end
end

-- 눈에서 나간 선이 매단 것을 가리키는가. 그렇다면 그 성의 번호(보스를 겨누게 한다)를 돌려주고 흔든다.
function Prize.pick(origin: Vector3, direction: Vector3): number?
	local now = hung
	if not now or now.lift > 0 or direction.Magnitude < 1e-6 then
		return nil
	end
	local middle, lean = now.at.Position, math.abs(now.lean)
	local x = (math.cos(lean) * now.wide + math.sin(lean) * now.tall) / 2
	local y = (math.sin(lean) * now.wide + math.cos(lean) * now.tall) / 2
	local box: Layout.Box =
		{ minX = middle.X - x, maxX = middle.X + x, minY = middle.Y - y, maxY = middle.Y + y, minZ = middle.Z - 2, maxZ = middle.Z + 2 }
	local way = direction.Unit
	local state = ClientState.get()
	local front = Layout.targetBox(now.stage, state ~= nil and state.profile.gates[now.slot] == true)
	if
		Layout.rayBox(origin.X, origin.Y, origin.Z, way.X, way.Y, way.Z, front, 0)
		or not Layout.rayBox(origin.X, origin.Y, origin.Z, way.X, way.Y, way.Z, box, 0.5)
	then
		return nil
	end
	if CastleToy.ready(now.slot) then
		for _, toy in Layout.toyBoxes(now.slot) do
			if Layout.rayBox(origin.X, origin.Y, origin.Z, way.X, way.Y, way.Z, toy, 0) then
				return nil -- 같은 선에 터뜨릴 장치가 있으면 그것이 먼저다
			end
		end
	end
	if math.abs(now.swaySpeed) + math.abs(now.sway) < 0.25 and not ClientState.reduced() then
		jolt(now, 0.4)
	end
	return now.stage
end

-- 그 성에서 새 화살을 얻었다: 남은 사슬을 터뜨리고 치운 뒤, 매달려 있던 자리를 돌려준다. 없었으면 nil.
function Prize.take(stage: number): Vector3?
	local now = hung
	if not now or now.stage ~= stage then
		return nil
	end
	for _, chain in now.chains do
		if not chain.cut then
			snap(now, chain)
		end
	end
	Sfx.play("toyClang", 0.5, 1)
	local at = now.at.Position
	standing, stoodFor = 0, 0
	clear()
	return at
end

-- 지금 매단 것(시험이 본다). 없으면 nil.
function Prize.now(): { stage: number, cut: number, hot: boolean, lift: number, lean: number, parts: number, at: Vector3 }?
	local now = hung
	return if now
		then {
			stage = now.stage,
			cut = now.cut,
			hot = now.hot,
			lift = now.lift,
			lean = now.lean,
			parts = 1 + #now.chains + #now.body,
			at = now.at.Position,
		}
		else nil
end

function Prize.start()
	RunService.RenderStepped:Connect(step)
end

-- 환생 연출을 시작할 때: 바로 치운다.
function Prize.clear()
	standing, stoodFor = 0, 0
	clear()
end

return Prize
