--!strict
-- 빛의 단계: 강해질수록 달라지는 꼬리, 맞은 자국, 발밑.
--   한 단계에 굵은 것 하나만 바뀌고, 옛 그림은 뺀다. 더하는 파트와 입자의 수는 Config.Light 의 상한을 넘지 않는다.
--   꼬리의 색은 ArrowFx 가 Aura.tail 로 물어 가서 화살에 단다.
--   남의 빛은 꼬리와 발밑만, 절반 크기로, 가까운 네 사람까지만 그린다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Layout = require(Shared:WaitForChild("Layout"))
local Theme = require(Shared:WaitForChild("Theme"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))

local Aura = {}

Aura.LEVEL_SECONDS = 1.5 -- 단계가 오르는 연출
Aura.FACE = 0.7 -- 보스 키의 이만큼보다 위에는 자국을 그리지 않는다(얼굴과 갑옷 테두리가 보이게)
Aura.OTHERS = 4 -- 남의 빛은 가까운 네 사람까지

local HUSH = 0.3 -- 단계가 오르기 전에 비우는 시간
local OTHERS_RANGE = 120
local OTHERS_CHECK = 0.5
local PETALS_OTHER = 4 -- 남의 발밑 꽃잎 수
local RISE_PARTS = 8 -- 단계가 오를 때 솟는 빛기둥 수
local FOOT = 2.85 -- 몸 가운데에서 발바닥까지
local TOP = #Theme.Light

-- 자국 한 벌에 쓰는 파트 수, 보이는 시간, 다음 자국까지의 간격
type MarkKind = { parts: number, touchParts: number, seconds: number, gap: number }
local MARKS: { [string]: MarkKind } = {
	scorch = { parts = 2, touchParts = 2, seconds = 0.7, gap = 0.36 },
	bolt = { parts = 6, touchParts = 3, seconds = 0.24, gap = 0.42 },
	frost = { parts = 4, touchParts = 4, seconds = 0.9, gap = 0.46 },
	meteor = { parts = 1, touchParts = 1, seconds = 0.5, gap = 0.2 },
}

local RAINBOW_TAILS: { ColorSequence } = {}
for index, color in Theme.Rainbow do
	RAINBOW_TAILS[index] = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.15), color)
end

type Mark = { kind: string, first: number, count: number, age: number, at: Vector3, from: Vector3, turn: number, size: number }
type Ring = { parts: { Part }, halo: Halo?, scale: number, level: number }

-- 고리 둘. 얇은 고리 모양 파트는 없으므로 반원으로 휜 빛줄기(Beam)를 둘씩 이어 만든다.
type Halo = { anchor: Part, beams: { Beam } }

-- 폭풍 하늘. 시작 자리에서는 성이 하늘을 거의 다 가리므로, 성벽 앞 공중에 비치는 빛으로 건다.
-- 카메라를 따라다니고, 보스가 서는 가운데는 비워 둔다.
type Streak = { beam: Beam, a: Attachment, b: Attachment }
type Sky = { kind: string, anchor: Part, streaks: { Streak }, orb: Part?, shown: number }

-- 하늘과 발밑이 쓰는 수. 남는 것이 자국의 몫이다.
type Share = { sky: number, feet: number }
local SHARES: { [number]: { desktop: Share, touch: Share } } = {
	[8] = { desktop = { sky = 9, feet = 0 }, touch = { sky = 5, feet = 0 } },
	[9] = { desktop = { sky = 9, feet = 0 }, touch = { sky = 4, feet = 0 } },
	[10] = { desktop = { sky = 7, feet = 4 }, touch = { sky = 3, feet = 2 } },
	[11] = { desktop = { sky = 7, feet = 4 }, touch = { sky = 3, feet = 2 } },
	[12] = { desktop = { sky = 9, feet = 4 }, touch = { sky = 4, feet = 2 } },
}
local SKY_NEAR = 46 -- 카메라에서 하늘 그림까지의 거리. 성벽보다 가깝다
local SKY_UNIT = 190 -- 하늘 그림의 치수는 이만큼 떨어져 있을 때를 기준으로 적었다
local DAWN_SECONDS = 4 -- 성이 무너진 뒤 해가 떠 있는 시간

local level = 1
local clock = 0
local home: Folder? = nil
local markParts: { Part } = {}
local marks: { Mark } = {}
local markIndex = 0
local markWait = 0
local mine: Ring = { parts = {}, halo = nil, scale = 1, level = 1 }
local heaven: Sky? = nil
local dawnAge = math.huge
local others: { [Player]: Ring } = {}
local nearby: { [Player]: boolean } = {}
local othersTimer = 0
local spare: { Part } = {} -- 돌려받은 꽃잎
local sparkAnchor: Part? = nil
local sparkEmitter: ParticleEmitter? = nil
local sparkLeft = 0
local sparked = 0 -- 이제까지 흘린 빛의 수(시험용)
local riseAge = math.huge
local riseParts: { Part } = {}
local riseRing: Part? = nil
local riseLevel = 1
local moveParts: { BasePart } = {}
local moveFrames: { CFrame } = {}

local function touch(): boolean
	return InputMode.get() == "touch"
end

-- 이 단계에서 더할 수 있는 파트 수와 초당 입자 수.
local function caps(at: number): (number, number)
	local def = Config.Light[at]
	return if touch() then def.parts.touch else def.parts.desktop, if touch() then def.rate.touch else def.rate.desktop
end

local function shareOf(at: number): Share
	local row = SHARES[at]
	if not row then
		return { sky = 0, feet = 0 }
	end
	return if touch() then row.touch else row.desktop
end

local function push(part: BasePart, frame: CFrame)
	table.insert(moveParts, part)
	table.insert(moveFrames, frame)
end

function Aura.folder(): Folder
	local current = home
	if current and current.Parent then
		return current
	end
	local made = Instance.new("Folder")
	made.Name = "ArrowAura"
	made.Parent = Workspace
	home = made
	return made
end

local function glowPart(name: string, color: Color3): Part
	local part = DebrisPool.newPart(name)
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Parent = Aura.folder()
	return part
end

local function park(list: { Part })
	for _, part in list do
		part.CFrame = DebrisPool.PARK
	end
end

local function clear(list: { Part })
	for _, part in list do
		part:Destroy()
	end
	table.clear(list)
end

----------------------------------------------------------------------------------------------------
-- 꼬리와 흩날리는 빛

-- 그 단계의 꼬리 색과 폭(화살 굵기의 몇 배). 산 꼬리가 있으면 꼬리 자리는 산 것을 쓴다. 없으면 nil.
-- index 는 한 번에 나가는 화살 가운데 몇 번째인가. 무지개 단계에서는 화살마다 꼬리 색이 다르다.
function Aura.tail(at: number, skinId: string, index: number?): (ColorSequence?, number)
	if skinId ~= "default" and Theme.Skins[skinId] then
		return Theme.skin(skinId).trail, 2
	end
	local look = Theme.light(at)
	if look.many and index then
		return RAINBOW_TAILS[(index - 1) % #RAINBOW_TAILS + 1], look.wide
	end
	return look.trail, look.wide
end

function Aura.level(): number
	return level
end

-- 지금 비어 있는 때인가(단계가 오르기 바로 앞 0.3초). 그동안은 꼬리도 자국도 그리지 않는다.
function Aura.hushed(): boolean
	return riseAge < HUSH
end

-- 맞은 자리에서 튀는 빛의 색. 산 꼬리가 없을 때 단계의 색을 쓴다.
function Aura.burstColor(skinId: string): Color3
	local look = Theme.light(level)
	return if skinId == "default" and look.spark then look.spark else Theme.skin(skinId).burst
end

local function buildSpark()
	local anchor = DebrisPool.newPart("Spark")
	anchor.Size = Vector3.one * 0.4
	anchor.Transparency = 1
	anchor.Parent = Aura.folder()
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Rate = 0
	emitter.Lifetime = NumberRange.new(0.3, 0.6)
	emitter.Speed = NumberRange.new(2, 7)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Size = NumberSequence.new(0.7, 0)
	emitter.LightEmission = 0.9
	emitter.Parent = anchor
	sparkAnchor = anchor
	sparkEmitter = emitter
end

-- 날아가는 화살 곁에서 빛을 하나 흘린다. 초당 수를 넘으면 그리지 않는다.
function Aura.spark(position: Vector3)
	local color = Theme.light(level).spark
	local anchor, emitter = sparkAnchor, sparkEmitter
	if not color or not anchor or not emitter or sparkLeft < 1 or Aura.hushed() then
		return
	end
	sparkLeft -= 1
	sparked += 1
	anchor.Position = position
	emitter.Color = ColorSequence.new(color)
	emitter:Emit(1)
end

----------------------------------------------------------------------------------------------------
-- 맞은 자국

-- 자국에 쓸 파트를 단계에 맞게 갖춘다. 발밑에 쓰는 단계에서는 자국이 없다.
local function buildMarks()
	table.clear(marks)
	markIndex = 0
	local look = Theme.light(level)
	local kind = look.mark
	if not kind then
		clear(markParts)
		return
	end
	local share = shareOf(level)
	local want = (caps(level)) - share.sky - share.feet
	clear(markParts)
	while #markParts < want do
		table.insert(markParts, glowPart("Mark", look.color))
	end
	park(markParts)
	for index, part in markParts do
		part.Transparency = 0
		part.Material = Enum.Material.Neon
		part.Color = look.color
		if kind == "meteor" then
			-- 양 끝이 뾰족한 별똥
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = part
		elseif kind == "frost" then
			part.Material = Enum.Material.Glass
			part.Color = if index % 2 == 0 then Color3.fromRGB(236, 252, 255) else Color3.fromRGB(120, 214, 255)
		end
	end
	local form = MARKS[kind]
	local each = math.min(if touch() then form.touchParts else form.parts, want)
	for first = 1, want - each + 1, each do
		table.insert(marks, {
			kind = kind,
			first = first,
			count = each,
			age = math.huge,
			at = Vector3.zero,
			from = Vector3.zero,
			turn = 0,
			size = 1,
		})
	end
end

-- 화살이 닿은 자리에 자국을 남긴다. 보스의 얼굴에는 그리지 않고 가슴 아래로 내린다.
-- 성이 아닌 곳에서는 centerX 에 부술 것의 가운데 x 를 준다.
function Aura.mark(point: Vector3, stage: number, boss: boolean, centerX: number?)
	if #marks == 0 or markWait > 0 or Aura.hushed() then
		return
	end
	local kind = marks[1].kind
	local form = MARKS[kind]
	local height = Formulas.stageDef(stage).bossH
	local size = math.clamp(height * 0.32, 5, 16)
	local x, y = point.X, math.max(point.Y, size * 0.5)
	if boss then
		y = math.min(y, height * Aura.FACE - size * 0.5)
	end
	markWait = if ClientState.reduced() then form.gap * 2 else form.gap
	markIndex = markIndex % #marks + 1
	local mark = marks[markIndex]
	mark.age = 0
	mark.size = size
	mark.at = Vector3.new(x, y, point.Z + 0.6)
	mark.turn = math.random() * math.pi
	if kind == "meteor" then
		-- 별똥은 옆 하늘에서 비스듬히 내려온다. 얼굴 앞을 지나지 않게 맞은 자리보다 바깥에서 온다.
		local side = if x >= (centerX or Layout.stageX(stage)) then 1 else -1
		mark.from = mark.at + Vector3.new(side * size * 3.2, size * 2.1, 1)
	elseif kind == "bolt" then
		-- 번개는 옆 하늘에서 들어온다. 위에서 곧장 내려오면 얼굴을 지난다.
		local side = if x >= (centerX or Layout.stageX(stage)) then 1 else -1
		mark.from = mark.at + Vector3.new(side * height * 0.62, height * 0.42, 1)
	end
end

local function shapeMark(mark: Mark)
	local form = MARKS[mark.kind]
	local ratio = mark.age / form.seconds
	if mark.kind == "scorch" then
		-- 그을린 네모 별: 주황으로 확 피었다가 숯빛으로 식는다.
		local open = math.min(1, 0.45 + ratio * 4)
		local cold = math.clamp((ratio - 0.2) / 0.6, 0, 1)
		for index = 1, mark.count do
			local part = markParts[mark.first + index - 1]
			local long = mark.size * open * (if index == 1 then 1 else 0.72)
			part.Size = Vector3.new(long, long * 0.2, 0.25)
			part.Color = Color3.fromRGB(255, 150, 40):Lerp(Color3.fromRGB(70, 26, 18), cold)
			part.Transparency = math.max(0, ratio * 2 - 1)
			push(part, CFrame.new(mark.at) * CFrame.Angles(0, 0, mark.turn + (index - 1) * math.pi / 2))
		end
	elseif mark.kind == "bolt" then
		-- 꺾인 번개 한 줄. 꺾이는 자리는 한 번 정하면 그대로다(떨리지 않는다).
		local last = mark.from
		local across = (mark.at - mark.from).Unit:Cross(Vector3.zAxis)
		for index = 1, mark.count do
			local part = markParts[mark.first + index - 1]
			local goal = mark.from:Lerp(mark.at, index / mark.count)
			if index < mark.count then
				local bend = (if index % 2 == 0 then 1 else -1) * mark.size * (0.24 + 0.16 * math.sin(mark.turn * 7 + index * 2.3))
				goal += across * bend
			end
			local length = (goal - last).Magnitude
			local thick = mark.size * 0.11 * (0.7 + 0.5 * index / mark.count)
			part.Size = Vector3.new(thick, thick, length + thick * 0.6)
			part.Transparency = if ClientState.reduced() then 0.5 + ratio * 0.5 else math.max(0, ratio * 1.6 - 0.6)
			push(part, CFrame.lookAt((last + goal) / 2, goal))
			last = goal
		end
	elseif mark.kind == "meteor" then
		-- 별똥: 반은 떨어지고, 반은 그 줄이 가늘어지며 사라진다.
		local head = math.min(1, ratio * 2.4)
		local tail = math.clamp(ratio * 2.4 - 0.75, 0, 1)
		local from, to = mark.from:Lerp(mark.at, tail), mark.from:Lerp(mark.at, head)
		local part = markParts[mark.first]
		local thick = mark.size * 0.2 * (1 - 0.7 * ratio)
		part.Size = Vector3.new(thick, thick, math.max(0.1, (to - from).Magnitude))
		part.Transparency = math.max(0, ratio * 1.5 - 0.5)
		push(part, CFrame.lookAt((from + to) / 2, mark.at + (mark.at - mark.from).Unit))
	else
		-- 얼음 가시: 맞은 자리에서 사방으로 쑥 자랐다가 사라진다.
		local grow = math.min(1, ratio * 7)
		for index = 1, mark.count do
			local part = markParts[mark.first + index - 1]
			local long = mark.size * (0.42 + 0.4 * ((index * 7) % 4) / 3) * grow
			part.Size = Vector3.new(mark.size * 0.1, math.max(0.1, long), mark.size * 0.1)
			part.Transparency = math.max(0.05, ratio * 2.2 - 1.2)
			local angle = mark.turn + (index + 0.3 * (index % 2)) / mark.count * math.pi * 2
			push(
				part,
				CFrame.new(mark.at)
					* CFrame.Angles(0, 0, angle)
					* CFrame.Angles(0.45, 0, 0)
					* CFrame.new(0, long / 2, 0)
					* CFrame.Angles(0, math.pi / 4, 0)
			)
		end
	end
end

local function stepMarks(dt: number)
	markWait = math.max(0, markWait - dt)
	for _, mark in marks do
		if mark.age == math.huge then
			continue
		end
		mark.age += dt
		if mark.age >= MARKS[mark.kind].seconds then
			mark.age = math.huge
			for index = mark.first, mark.first + mark.count - 1 do
				push(markParts[index], DebrisPool.PARK)
			end
		else
			shapeMark(mark)
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 발밑

local PINK = { Color3.fromRGB(255, 150, 196), Color3.fromRGB(255, 214, 232) }

local function newPetal(): Part
	local ready = table.remove(spare)
	if ready then
		return ready
	end
	local part = glowPart("Petal", PINK[1])
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

-- 반원으로 휜 빛줄기 하나. 어느 쪽에서 봐도 같은 굵기로 보이게 카메라를 본다.
local function newBeam(anchor: Part): (Beam, Attachment, Attachment)
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Parent, b.Parent = anchor, anchor
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = a, b
	beam.FaceCamera = true
	beam.LightInfluence = 0
	beam.LightEmission = 0.8
	beam.Segments = 12
	beam.Parent = anchor
	return beam, a, b
end

local function skyAnchor(name: string): Part
	local anchor = DebrisPool.newPart(name)
	anchor.Size = Vector3.one * 0.2
	anchor.Transparency = 1
	anchor.Parent = Aura.folder()
	return anchor
end

local function newHalo(at: number, scale: number, count: number): Halo
	local look = Theme.light(at)
	local anchor = skyAnchor("Halo")
	local beams: { Beam } = {}
	for index = 1, count do
		local radius = (if index <= 2 then 3.4 else 4.6) * scale
		local side = if index % 2 == 0 then 1 else -1
		local beam, a, b = newBeam(anchor)
		a.CFrame = CFrame.new(-radius, 0, 0) * CFrame.Angles(0, side * math.pi / 2, 0)
		b.CFrame = CFrame.new(radius, 0, 0) * CFrame.Angles(0, -side * math.pi / 2, 0)
		beam.CurveSize0, beam.CurveSize1 = radius * 4 / 3, radius * 4 / 3
		local width = (if index <= 2 then 0.34 else 0.2) * math.sqrt(scale)
		beam.Width0, beam.Width1 = width, width
		beam.Color = ColorSequence.new(look.color:Lerp(Color3.new(1, 1, 1), if index <= 2 then 0.5 else 0.1))
		beam.Transparency = NumberSequence.new(0.15)
		beams[index] = beam
	end
	return { anchor = anchor, beams = beams }
end

local function dressRing(ring: Ring, at: number, count: number)
	if ring.halo then
		ring.halo.anchor:Destroy()
		ring.halo = nil
	end
	for _, part in ring.parts do
		part.CFrame = DebrisPool.PARK
		table.insert(spare, part)
	end
	table.clear(ring.parts)
	ring.level = at
	local feet = Theme.light(at).feet
	if feet == "halo" then
		ring.halo = newHalo(at, ring.scale, if count > 0 then count else shareOf(at).feet)
	end
	if feet ~= "petals" then
		return
	end
	for index = 1, count do
		local part = newPetal()
		part.Size = Vector3.new(1.05, 0.22, 2.1) * ring.scale
		part.Color = if at >= 7 then Theme.Rainbow[(index - 1) % #Theme.Rainbow + 1] else PINK[index % 2 + 1]
		ring.parts[index] = part
	end
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function stepRing(ring: Ring, root: BasePart?)
	local count = #ring.parts
	local time = if ClientState.reduced() then 0 else clock
	local halo = ring.halo
	if halo then
		-- 살짝 기울어 돌면서 천천히 오르내린다.
		local spot = if root then CFrame.new(root.Position - Vector3.new(0, FOOT - 0.95 * ring.scale, 0)) else DebrisPool.PARK
		push(
			halo.anchor,
			spot * CFrame.Angles(0, time * 0.9, 0) * CFrame.Angles(0.07, 0, 0.05) * CFrame.new(0, 0.25 * math.sin(time * 1.7), 0)
		)
	end
	-- 움직임을 줄인 사람에게는 멈춘 그림으로
	for index, part in ring.parts do
		if not root then
			push(part, DebrisPool.PARK)
			continue
		end
		local center = root.Position - Vector3.new(0, FOOT, 0)
		local radius = 4.1 * ring.scale
		local angle = time * 1.1 + index / count * math.pi * 2
		local lift = 0.35 + 0.3 * math.sin(time * 2.2 + index * 1.9)
		push(
			part,
			CFrame.new(center + Vector3.new(math.cos(angle) * radius, lift * ring.scale, math.sin(angle) * radius))
				* CFrame.Angles(0, -angle + 0.5, 0)
				* CFrame.Angles(0.25, 0, 0.35)
		)
	end
end

-- 남의 빛의 단계. 가까운 네 사람이 아니면 1(맨 화살)로 본다.
function Aura.levelOf(player: Player): number
	if not nearby[player] then
		return 1
	end
	local at = player:GetAttribute("LightLevel")
	return if type(at) == "number" then math.clamp(at, 1, TOP) else 1
end

-- 가까운 네 사람을 고르고, 그들의 단계가 바뀌었으면 꽃잎을 맞춘다.
local function chooseOthers()
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	local list: { { player: Player, gap: number } } = {}
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if player ~= Players.LocalPlayer and root then
			local gap = (root.Position - eye).Magnitude
			if gap < OTHERS_RANGE then
				table.insert(list, { player = player, gap = gap })
			end
		end
	end
	table.sort(list, function(a, b): boolean
		return a.gap < b.gap
	end)
	table.clear(nearby)
	for index = 1, math.min(#list, Aura.OTHERS) do
		nearby[list[index].player] = true
	end
	for player, ring in others do
		if not nearby[player] then
			dressRing(ring, 1, 0)
			others[player] = nil
		end
	end
	for player in nearby do
		local ring = others[player] or { parts = {}, halo = nil, scale = 0.5, level = 1 }
		others[player] = ring
		local at = Aura.levelOf(player)
		if ring.level ~= at then
			dressRing(ring, at, if Theme.light(at).feet == "halo" then 2 else PETALS_OTHER) -- 남의 고리는 하나만
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 폭풍 하늘

local function newStreak(sky: Sky): Streak
	local beam, a, b = newBeam(sky.anchor)
	local streak = { beam = beam, a = a, b = b }
	table.insert(sky.streaks, streak)
	return streak
end

local AURORA = { Color3.fromRGB(70, 255, 160), Color3.fromRGB(60, 226, 220), Color3.fromRGB(150, 255, 110) }

-- 빛줄기의 투명도는 길이를 따라 fade 로 정하고, 나타나고 사라질 때는 show(0~1)를 곱한다.
local function veil(beam: Beam, keys: { { number } }, show: number)
	local out = {}
	for index, key in keys do
		out[index] = NumberSequenceKeypoint.new(key[1], 1 - (1 - key[2]) * show)
	end
	beam.Transparency = NumberSequence.new(out)
end

local AURORA_FADE = { { 0, 1 }, { 0.12, 0.35 }, { 0.45, 0.62 }, { 1, 1 } }
local ARM_FADE = { { 0, 0.1 }, { 0.5, 0.45 }, { 1, 1 } }
local RAY_FADE = { { 0, 0.3 }, { 0.4, 0.7 }, { 1, 1 } }

local function clearSky()
	if heaven then
		heaven.anchor:Destroy()
		if heaven.orb then
			heaven.orb:Destroy()
		end
		heaven = nil
	end
end

local function buildSky()
	clearSky()
	local kind = Theme.light(level).sky
	local count = shareOf(level).sky
	if not kind or count <= 0 then
		return
	end
	local sky: Sky = { kind = kind, anchor = skyAnchor("StormSky"), streaks = {}, orb = nil, shown = 0 }
	heaven = sky
	if kind == "aurora" then
		for index = 1, count do
			local streak = newStreak(sky)
			local color = AURORA[(index - 1) % 3 + 1]
			streak.beam.Color = ColorSequence.new(color, Color3.fromRGB(150, 90, 255))
		end
	else
		-- 은하의 밝은 가운데, 또는 해
		local orb = glowPart("SkyOrb", if kind == "galaxy" then Color3.fromRGB(255, 240, 214) else Color3.fromRGB(255, 226, 120))
		orb.Shape = Enum.PartType.Ball
		orb.Size = Vector3.one * (if kind == "galaxy" then 13 else 34)
		orb.Transparency = 1
		sky.orb = orb
		for index = 1, count - 1 do
			local streak = newStreak(sky)
			if kind == "galaxy" then
				local tint = if index % 2 == 0 then Color3.fromRGB(120, 170, 255) else Color3.fromRGB(220, 120, 255)
				streak.beam.Color = ColorSequence.new(Color3.fromRGB(255, 236, 220), tint)
			else
				streak.beam.Color = ColorSequence.new(Color3.fromRGB(255, 240, 170), Color3.fromRGB(255, 150, 60))
			end
		end
	end
	for _, streak in sky.streaks do
		streak.beam.Enabled = false
	end
end

-- 은하의 팔과 해의 빛살: 가운데에서 뻗는 줄기.
local function spread(sky: Sky, time: number, k: number)
	local galaxy = sky.kind == "galaxy"
	local count = #sky.streaks
	for index, streak in sky.streaks do
		local angle = index / count * math.pi * 2 + time * (if galaxy then 0.16 else 0.05)
		local out = Vector3.new(math.cos(angle), math.sin(angle), 0)
		local side = Vector3.new(-math.sin(angle), math.cos(angle), 0)
		local near, far = if galaxy then 3 else 18, if galaxy then 46 + 12 * (index % 2) else 52 + 16 * (index % 2)
		local from = out * near
		local to = if galaxy then out * far * 0.45 + side * far * 0.9 else out * far
		-- 줄기가 나가는 방향은 붙인 자리의 X축이다. 은하의 팔은 끝으로 갈수록 휜다.
		from *= k
		to *= k
		streak.a.CFrame = CFrame.fromMatrix(from, out, side)
		streak.b.CFrame = if galaxy
			then CFrame.fromMatrix(to, (side * 0.5 - out).Unit, (-side - out * 0.5).Unit)
			else CFrame.fromMatrix(to, out, side)
		local bend = if galaxy then far * 0.75 * k else 0
		streak.beam.CurveSize0, streak.beam.CurveSize1 = bend, bend * 0.6
		streak.beam.Width0, streak.beam.Width1 = (if galaxy then 11 else 7) * k, (if galaxy then 4 else 20) * k
	end
end

local function stepSky(dt: number)
	dawnAge += dt
	local sky = heaven
	local camera = Workspace.CurrentCamera
	if not sky or not camera then
		return
	end
	local _, storm = ClientState.storm()
	local rising = sky.kind == "dawn" and dawnAge < DAWN_SECONDS
	local want = if (storm > 0 or rising) and not Aura.hushed() then 1 else 0
	local was = sky.shown
	sky.shown = if want > was then math.min(want, was + dt / 0.5) else math.max(want, was - dt / 1.2)
	if sky.shown <= 0 then
		if was > 0 then
			push(sky.anchor, DebrisPool.PARK)
			if sky.orb then
				push(sky.orb, DebrisPool.PARK)
			end
			for _, streak in sky.streaks do
				streak.beam.Enabled = false
			end
		end
		return
	end
	local calm = ClientState.reduced()
	local time = if calm then 0 else clock
	local eye = camera.CFrame.Position
	local away = SKY_NEAR
	local x, height = 0, 0
	if sky.kind == "dawn" and rising then
		-- 무너진 성 바로 뒤, 산 앞에서 해가 떠오른다.
		local up = if calm then 1 else math.min(1, dawnAge / 2)
		away = math.max(SKY_NEAR, eye.Z - (Layout.WALL_Z - Layout.ALCOVE_DEPTH - 6))
		height = 4 + 112 * (1 - (1 - up) * (1 - up))
	elseif sky.kind ~= "aurora" then
		x, height = 96, 70 -- 보스 옆 위쪽
	end
	local k = away / SKY_UNIT
	local base = CFrame.new(eye + Vector3.new(x * k, height * k, -away))
	if sky.kind == "aurora" then
		local each = math.max(1, #sky.streaks / 3)
		for index, streak in sky.streaks do
			local curtain = (index - 1) % 3
			local place = (index - 1) // 3 + 0.5 - each / 2
			local wave = math.sin(time * 0.5 + place * 1.3 + curtain * 2)
			-- 둘은 보스의 양옆에, 하나는 왕관보다 높은 곳에 건다. 얼굴 앞은 늘 비어 있다.
			local high = curtain == 2
			local spot = (if high then 0 elseif curtain == 0 then -118 else 118) + place * 21 + wave * 5
			local low = (if high then 122 else 34) + 9 * math.sin(place * 1.4 + curtain * 2 + time * 0.3)
			local long = (if high then 46 else 92) + 14 * math.sin(time * 0.8 + index * 1.7)
			streak.a.CFrame = CFrame.new(spot * k, low * k, 0)
			streak.b.CFrame = CFrame.new((spot + 6 + wave * 6) * k, (low + long) * k, 0)
			streak.beam.Width0, streak.beam.Width1 = 23 * k, 21 * k
			veil(streak.beam, AURORA_FADE, sky.shown)
		end
	else
		spread(sky, time, k)
		for _, streak in sky.streaks do
			veil(streak.beam, if sky.kind == "galaxy" then ARM_FADE else RAY_FADE, sky.shown)
		end
		if sky.kind == "galaxy" then
			base *= CFrame.Angles(0.5, 0, 0.25) -- 비스듬히 누운 원반
		end
	end
	push(sky.anchor, base)
	if sky.orb then
		sky.orb.Size = Vector3.one * ((if sky.kind == "galaxy" then 13 else 34) * k)
		sky.orb.Transparency = 1 - sky.shown
		push(sky.orb, base)
	end
	for _, streak in sky.streaks do
		streak.beam.Enabled = true
	end
end

-- 12단계: 성이 무너지면 그 뒤에서 해가 뜬다.
function Aura.sunrise()
	if heaven and heaven.kind == "dawn" then
		dawnAge = 0
	end
end

----------------------------------------------------------------------------------------------------
-- 단계가 오른다

local function endRise()
	clear(riseParts)
	if riseRing then
		riseRing:Destroy()
		riseRing = nil
	end
	riseAge = math.huge
end

-- 1.5초: 0.3초 비우고 -> 발밑에서 고리가 퍼지고 빛기둥이 나선으로 솟는다 -> 새 그림이 켜진다. 화살은 멈추지 않는다.
function Aura.levelUp(at: number)
	endRise()
	riseLevel = math.clamp(at, 1, TOP)
	riseAge = 0
	park(markParts)
	for _, mark in marks do
		mark.age = math.huge
	end
	dressRing(mine, 1, 0)
	local color = Theme.light(riseLevel).color
	for index = 1, if touch() then RISE_PARTS // 2 else RISE_PARTS do
		local tint = if riseLevel == 7 then Theme.Rainbow[(index - 1) % #Theme.Rainbow + 1] else color
		riseParts[index] = glowPart("Rise", tint)
	end
	local ring = glowPart("RiseRing", color)
	ring.Shape = Enum.PartType.Cylinder
	riseRing = ring
end

local function stepRise(dt: number)
	if riseAge == math.huge then
		return
	end
	riseAge += dt
	local root = rootOf(Players.LocalPlayer)
	if riseAge >= Aura.LEVEL_SECONDS or not root then
		endRise()
		Aura.set(riseLevel, true)
		return
	end
	if riseAge < HUSH then
		return
	end
	local ratio = (riseAge - HUSH) / (Aura.LEVEL_SECONDS - HUSH)
	local calm = ClientState.reduced()
	local foot = root.Position - Vector3.new(0, FOOT - 0.1, 0)
	local ring = riseRing
	if ring then
		local wide = if calm then 9 else 4 + 30 * (1 - (1 - ratio) * (1 - ratio))
		ring.Size = Vector3.new(0.14, wide, wide)
		ring.Transparency = 0.72 + 0.28 * ratio
		push(ring, CFrame.new(foot) * CFrame.Angles(0, 0, math.pi / 2))
	end
	for index, part in riseParts do
		-- 몸 둘레를 돌며 솟는다. 보스는 그 사이로 그대로 보인다.
		local lag = math.clamp(ratio * 1.35 - index * 0.04, 0, 1)
		local angle = index / #riseParts * math.pi * 2 + (if calm then 0 else lag * 5)
		local long = 5.5 * math.sin(lag * math.pi) + 0.1
		local up = if calm then 0 else lag * 9
		part.Size = Vector3.new(0.24, long, 0.24)
		part.Transparency = 0.1 + 0.9 * lag * lag
		push(
			part,
			CFrame.new(foot + Vector3.new(math.cos(angle) * 3.4, up + long / 2, math.sin(angle) * 3.4))
				* CFrame.Angles(0, -angle, if calm then 0 else 0.3)
		)
	end
end

----------------------------------------------------------------------------------------------------

-- 내 빛의 단계를 정한다. 연출 없이 바로 바뀐다(접속했을 때). force 면 같은 단계라도 다시 갖춘다.
function Aura.set(at: number, force: boolean?)
	local goal = math.clamp(at, 1, TOP)
	if riseAge < math.huge then
		riseLevel = math.max(riseLevel, goal) -- 오르는 중에 온 것은 끝날 때 입힌다
		return
	end
	if goal == level and not force then
		return
	end
	level = goal
	buildMarks()
	dressRing(mine, level, if Theme.light(level).feet == "halo" then shareOf(level).feet else (caps(level)))
	buildSky()
end

-- 지금 내 빛 때문에 더 그리는 파트 수(시험용). 남의 것과 1.5초 연출은 따로 센다.
function Aura.stats(): { parts: number, others: number, rising: number, sparked: number }
	local shared = 0
	for _, ring in others do
		shared += #ring.parts + (if ring.halo then #ring.halo.beams else 0)
	end
	local sky = heaven
	return {
		parts = #markParts + #mine.parts + (if mine.halo then #mine.halo.beams else 0) + (if sky
			then #sky.streaks + (if sky.orb then 1 else 0)
			else 0),
		others = shared,
		rising = #riseParts + (if riseRing then 1 else 0),
		sparked = sparked,
	}
end

function Aura.step(dt: number)
	clock += dt
	local _, perSecond = caps(level)
	sparkLeft = math.min(1, sparkLeft + perSecond * dt)
	othersTimer -= dt
	if othersTimer <= 0 then
		othersTimer = OTHERS_CHECK
		chooseOthers()
	end
	stepRise(dt)
	stepMarks(dt)
	stepSky(dt)
	local root = rootOf(Players.LocalPlayer)
	stepRing(mine, root)
	for player, ring in others do
		stepRing(ring, rootOf(player))
	end
	-- 꽃잎이 도는 동안에는 발밑에서도 빛이 흩날린다.
	if (#mine.parts > 0 or mine.halo) and root and not ClientState.reduced() then
		local angle = clock * 2.7
		Aura.spark(root.Position + Vector3.new(math.cos(angle) * 4, -2.2, math.sin(angle) * 4))
	end
	if #moveParts > 0 then
		Workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(moveParts)
		table.clear(moveFrames)
	end
end

function Aura.start()
	buildSpark()
	InputMode.changed:Connect(function()
		Aura.set(level, true) -- 조작 방법이 바뀌면 상한도 바뀐다
	end)
	RunService.RenderStepped:Connect(Aura.step)
	Players.PlayerRemoving:Connect(function(player: Player)
		local ring = others[player]
		if ring then
			dressRing(ring, 1, 0)
			others[player] = nil
		end
		nearby[player] = nil
	end)
end

return Aura
