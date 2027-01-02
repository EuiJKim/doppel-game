--!strict
-- 환생 연출. 이 게임에서 가장 큰 순간이다. 내 화면에만 그리고, 끝나면 아무것도 남기지 않는다.
--   시위가 끊어진다 -> 지금까지 쏜 화살이 모두 하늘로 올라가 별이 된다 -> 별이 활과 화살 모양 별자리로 선다
--   -> 별이 쏟아져 활에 새 시위로 감긴다 -> 해가 뜨고 활이 손으로 돌아온다.
--   움직임을 줄인 사람에게는 카메라와 하늘을 건드리지 않고, 제자리에서 밝아졌다 사라지는 잔잔한 판을 보인다.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Layout = require(Shared:WaitForChild("Layout"))
local Theme = require(Shared:WaitForChild("Theme"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local Bodies = require(script.Parent:WaitForChild("Bodies"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local RebirthSound = require(script.Parent:WaitForChild("RebirthSound"))

local Rebirth = {}

Rebirth.SECONDS = 12.6 -- 다 보는 데 걸리는 시간
Rebirth.CALM_SECONDS = 6 -- 잔잔한 판

export type Hooks = {
	snap: () -> (), -- 시위가 끊어지는 순간
	rebuild: () -> (), -- 새 시위가 감기기 시작할 때
	done: () -> (), -- 끝났거나 건너뛰었을 때(꼭 한 번)
}

-- 장면이 바뀌는 때(초)
local SNAP = 1.15
local RISE_FROM, RISE_GAP, RISE_TIME = 1.25, 0.22, 2.2
local GATHER = 5.5 -- 별자리가 다 서는 때
local RAIN = 7.5 -- 별이 쏟아지기 시작하는 때
local WIND = 8.5 -- 시위가 감기기 시작하는 때
local WOUND = 11.1 -- 다 감긴 때
local RETURN = 11.7 -- 활이 손으로 돌아가기 시작하는 때

local BOW_R = 10 -- 커다란 빛의 활
local BOW_HALF = 1.1 -- 활대가 벌어진 각(라디안)
local BOW_SEGMENTS = 10
local STAR_Y, STAR_BACK = 128, 46 -- 별자리가 걸리는 높이와, 사람에게서 물러난 거리(산과 성에 가리지 않게 높이)
local STAR_TILT = math.atan2(STAR_Y, STAR_BACK + 22) -- 올려다보는 눈을 마주 보게 눕힌 각
local SWARM, SWARM_TOUCH = 24, 10 -- 큰 몸통과 함께 올라가는 작은 화살 수

local GOLD = Color3.fromRGB(255, 206, 104)
local STRING = Color3.fromRGB(255, 250, 220)
local STAR = Color3.fromRGB(255, 248, 206)

type Arrow = {
	pieces: { Bodies.Piece },
	parts: { Part },
	scale: number,
	delay: number,
	angle: number,
	radius: number,
	star: number,
	upright: boolean,
}
type Mote = { part: Part, delay: number, angle: number, radius: number, star: number }
type Star = { part: Part, at: Vector3, lit: number, fall: number, side: number }

type Show = {
	folder: Folder,
	hooks: Hooks,
	calm: boolean,
	age: number,
	snapped: boolean,
	rebuilt: boolean,
	flashed: boolean,
	origin: Vector3, -- 연출이 시작될 때 사람이 선 자리
	bow: { Part },
	strings: { Part },
	arrows: { Arrow },
	stars: { Star },
	motes: { Mote }, -- 함께 올라가는 작은 화살
	links: { { part: Part, from: number, to: number } }, -- 별자리를 잇는 선
	ring: Part,
	camera: Camera?,
	cameraType: Enum.CameraType,
	cameraFrom: CFrame, -- 시작할 때의 카메라. 끝날 때는 적어 둔 것이 아니라 지금 몸의 자리로 세운다
	light: { [string]: any },
	connection: RBXScriptConnection?,
}

local show: Show? = nil
local parts: { BasePart } = {}
local frames: { CFrame } = {}

local parked: { [BasePart]: boolean } = {} -- 벌써 치워 둔 것은 또 치우지 않는다

local function push(part: BasePart, frame: CFrame)
	local away = frame == DebrisPool.PARK
	if away and parked[part] then
		return
	end
	parked[part] = away
	table.insert(parts, part)
	table.insert(frames, frame)
end

local function smooth(t: number): number
	local a = math.clamp(t, 0, 1)
	return a * a * (3 - 2 * a)
end

-- from 초에서 to 초 사이를 0~1 로.
local function phase(age: number, from: number, to: number): number
	return math.clamp((age - from) / (to - from), 0, 1)
end

local function glow(folder: Folder, name: string, color: Color3): Part
	local part = DebrisPool.newPart(name)
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = 1
	part.Parent = folder
	return part
end

-- 두 점을 잇는 막대.
local function bar(part: Part, a: Vector3, b: Vector3, thick: number)
	local length = (b - a).Magnitude
	part.Size = Vector3.new(thick, thick, math.max(0.05, length))
	push(part, if length > 0.01 then CFrame.lookAt((a + b) / 2, b) else CFrame.new(a))
end

-- 활대 위의 점. s 는 -1(아래 끝)에서 1(위 끝).
local function onBow(s: number, scale: number): Vector3
	local angle = s * BOW_HALF
	return Vector3.new((math.cos(angle) - math.cos(BOW_HALF)) * BOW_R * 1.15, math.sin(angle) * BOW_R, 0) * scale
end

-- 별자리: 활 하나와 그 위에 메긴 화살 하나. 크기는 가로 80쯤.
local function constellation(): { Vector3 }
	local out: { Vector3 } = {}
	for index = 0, 12 do
		table.insert(out, onBow(index / 6 - 1, 3.1))
	end
	for index = 1, 3 do
		table.insert(out, Vector3.new(-index * 4, 27.6 - index * 6.8, 0)) -- 위쪽 시위
	end
	table.insert(out, Vector3.new(-16, 0, 0))
	for index = 3, 1, -1 do
		table.insert(out, Vector3.new(-index * 4, -27.6 + index * 6.8, 0)) -- 아래쪽 시위
	end
	for index = 1, 7 do
		table.insert(out, Vector3.new(-16 + index * 7, 0, 0))
	end
	table.insert(out, Vector3.new(27, 5, 0))
	table.insert(out, Vector3.new(27, -5, 0))
	return out
end

-- 하늘로 올라갈 화살의 번호: 첫 화살부터 마지막 화살까지 고르게 뽑는다.
local function lineup(top: number, most: number): { number }
	local out: { number } = {}
	local count = math.min(top, most)
	for index = 1, count do
		out[index] = if count == 1 then top else math.floor(1 + (top - 1) * (index - 1) / (count - 1) + 0.5)
	end
	return out
end

local function build(top: number, hooks: Hooks): Show?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local calm = ClientState.reduced()
	local rich = DebrisPool.limits().debris >= 100
	local folder = Instance.new("Folder")
	folder.Name = "ArrowRebirth"

	local made: Show = {
		folder = folder,
		hooks = hooks,
		calm = calm,
		age = 0,
		snapped = false,
		rebuilt = false,
		flashed = false,
		origin = root.Position,
		bow = {},
		strings = {},
		arrows = {},
		stars = {},
		motes = {},
		links = {},
		ring = glow(folder, "Ring", STRING),
		camera = nil,
		cameraType = Enum.CameraType.Custom,
		cameraFrom = CFrame.identity,
		light = {},

		connection = nil,
	}
	made.ring.Shape = Enum.PartType.Cylinder
	for index = 1, BOW_SEGMENTS do
		made.bow[index] = glow(folder, "Bow", GOLD)
	end
	for index = 1, 2 do
		made.strings[index] = glow(folder, "String", STRING)
	end

	local spots = constellation()
	local skip = if rich then 1 else 2
	for index = 1, #spots, skip do
		table.insert(made.stars, {
			part = glow(folder, "Star", STAR),
			at = spots[index],
			lit = math.huge,
			fall = 0,
			side = if index % 2 == 0 then 1 else -1,
		})
	end
	-- 앞의 몇은 화살이 닿을 때 켜지고, 나머지는 그 사이사이에 켜진다.
	for index, star in made.stars do
		star.lit = RISE_FROM + RISE_TIME * 0.75 + (index * 7 % #made.stars) / #made.stars * (GATHER - RISE_FROM - RISE_TIME * 0.75)
		star.fall = RAIN + (index * 5 % #made.stars) / #made.stars * (WOUND - RAIN - 1.3)
	end

	local list = lineup(math.max(1, top), if rich then 10 else 6)
	for index, number in list do
		local shape = Bodies.shape(number)
		local held: Arrow = {
			pieces = shape.pieces,
			parts = {},
			-- 뒤에 얻은 것일수록 크게. 긴 것은 길이로 맞춘다.
			scale = (4 + 5 * index / #list) / math.max(1.15, shape.length),
			delay = RISE_FROM + (index - 1) * RISE_GAP * (if rich then 1 else 1.6),
			angle = index * 2.4,
			radius = 9 + index % 3 * 4,
			star = (index * 3 - 1) % #made.stars + 1,
			upright = shape.upright,
		}
		for n, piece in shape.pieces do
			local part = DebrisPool.newPart("Arrow")
			Bodies.paint(part, piece, held.scale, index + n)
			part.Parent = folder
			held.parts[n] = part
		end
		table.insert(made.arrows, held)
	end
	for index = 1, if rich then SWARM else SWARM_TOUCH do
		local number = list[(index - 1) % #list + 1]
		local piece = Bodies.small(number)[1]
		local part = DebrisPool.newPart("Mote")
		Bodies.paint(part, piece, 1.5, index)
		part.Parent = folder
		made.motes[index] = {
			part = part,
			delay = RISE_FROM + index * 0.09,
			angle = index * 2.4,
			radius = 7 + index % 5 * 4,
			star = (index * 5 - 1) % #made.stars + 1,
		}
	end
	for index = 2, #made.stars do
		-- 가까이 이웃한 별끼리만 잇는다. 활대, 시위, 화살이 저절로 이어진다.
		local a, b = made.stars[index - 1].at, made.stars[index].at
		if (a - b).Magnitude < 9 * skip then
			table.insert(made.links, { part = glow(folder, "Link", STAR), from = index - 1, to = index })
		end
	end
	if rich then
		for _, pair in { { 20, 1 }, { 27, 29 } } do -- 활대 아래 끝과 시위, 화살촉의 아래쪽
			table.insert(made.links, { part = glow(folder, "Link", STAR), from = pair[1], to = pair[2] })
		end
	end
	folder.Parent = Workspace

	local camera = Workspace.CurrentCamera
	if camera and not calm then
		made.camera = camera
		made.cameraType = camera.CameraType
		made.cameraFrom = camera.CFrame
		for _, name in { "ClockTime", "Ambient", "OutdoorAmbient", "Brightness" } do
			made.light[name] = (Lighting :: any)[name]
		end
		camera.CameraType = Enum.CameraType.Scriptable
	end
	return made
end

-- 지금 몸의 등 뒤에서 성을 보는 자리. 연출 중에 걷거나 다시 태어났어도 맞다.
local function homeView(current: Show): CFrame
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return Layout.startView(if root and root:IsA("BasePart") then root.Position else current.origin)
end

local function finish()
	local current = show
	if not current then
		return
	end
	show = nil
	RebirthSound.stop()
	if current.connection then
		current.connection:Disconnect()
	end
	for name, value in current.light do
		(Lighting :: any)[name] = value
	end
	local camera = current.camera
	if camera then
		camera.CFrame = homeView(current)
		camera.CameraType = current.cameraType
	end
	current.folder:Destroy()
	table.clear(parked)
	table.clear(parts)
	table.clear(frames)
	current.hooks.done()
end

----------------------------------------------------------------------------------------------------
-- 카메라와 하늘

-- { 때, 눈의 자리, 바라보는 자리 } 모두 사람에게서 잰다.
local SHOTS: { { at: number, eye: Vector3, look: Vector3 } } = {
	{ at = 0.75, eye = Vector3.new(-9, 2, 15), look = Vector3.new(0, 8, -12) },
	{ at = 1.5, eye = Vector3.new(-9, 2, 16), look = Vector3.new(0, 9, -12) },
	{ at = 3.2, eye = Vector3.new(-5, 2.5, 22), look = Vector3.new(0, 30, -28) },
	{ at = 5.2, eye = Vector3.new(-1, 3, 24), look = Vector3.new(4, STAR_Y - 2, -STAR_BACK) },
	{ at = 7.6, eye = Vector3.new(1, 3, 22), look = Vector3.new(4, STAR_Y, -STAR_BACK) },
	{ at = 9.1, eye = Vector3.new(8, 2, 17), look = Vector3.new(0, 12, -12) },
	{ at = 11.6, eye = Vector3.new(6, 3, 15), look = Vector3.new(0, 8, -12) },
}

local function moveCamera(current: Show)
	local camera = current.camera
	if not camera then
		return
	end
	local age = current.age
	local from = current.cameraFrom
	local eye, look, at = from.Position, from.Position + from.LookVector * 30, 0
	for _, shot in SHOTS do
		local seconds, goalEye, goalLook = shot.at, current.origin + shot.eye, current.origin + shot.look
		if age <= seconds then
			local t = smooth((age - at) / (seconds - at))
			camera.CFrame = CFrame.lookAt(eye:Lerp(goalEye, t), look:Lerp(goalLook, t))
			return
		end
		eye, look, at = goalEye, goalLook, seconds
	end
	local t = smooth((age - at) / (Rebirth.SECONDS - at))
	local home = homeView(current)
	camera.CFrame = CFrame.lookAt(eye:Lerp(home.Position, t), look:Lerp(home.Position + home.LookVector * 30, t))
end

-- 끊어지면 밤이 되고, 새 시위가 감기는 동안 해가 뜬다.
local function moveSky(current: Show)
	local light = current.light
	if light.ClockTime == nil then
		return
	end
	local start = light.ClockTime :: number
	local night = smooth(phase(current.age, SNAP, 3.4))
	local dawn = smooth(phase(current.age, 9, Rebirth.SECONDS - 0.2))
	local midnight = 24.3 + (if start < 1 then -24 else 0)
	local clock = start + (midnight - start) * night
	if dawn > 0 then
		clock = midnight + (24 + start - midnight) % 24 * dawn
	end
	Lighting.ClockTime = clock % 24
	local dark = night * (1 - dawn)
	Lighting.Ambient = (light.Ambient :: Color3):Lerp(Color3.fromRGB(86, 86, 140), dark)
	Lighting.OutdoorAmbient = (light.OutdoorAmbient :: Color3):Lerp(Color3.fromRGB(92, 96, 160), dark)
	Lighting.Brightness = (light.Brightness :: number) + (1.4 - (light.Brightness :: number)) * dark
end

----------------------------------------------------------------------------------------------------
-- 활과 시위

local function stepBow(current: Show)
	local age = current.age
	local center = current.origin + Vector3.new(0, 8, -12)
	local scale = 0.35 + 0.65 * smooth(phase(age, 0.1, 0.8))
	local back = smooth(phase(age, RETURN, Rebirth.SECONDS - 0.15))
	if back > 0 then
		-- 활이 작아지며 손으로 돌아온다.
		center = center:Lerp(current.origin + Vector3.new(1.2, 0.5, -1), back)
		scale = 1 - 0.9 * back
	end
	local wound = phase(age, WIND, WOUND)
	local shown = smooth(phase(age, 0.1, 0.6)) * (if back >= 1 then 0 else 1)
	-- 끊어진 뒤에는 빛을 잃었다가, 시위가 감기면 다시 빛난다.
	local dim = smooth(phase(age, SNAP, SNAP + 0.5)) * (1 - smooth(wound))
	-- 당기면 휘고, 끊어지면 튕겨 펴진다.
	local pull = if age < SNAP then smooth(phase(age, 0.45, SNAP)) else 0
	local recoil = if age >= SNAP then math.exp(-(age - SNAP) * 5) * math.sin((age - SNAP) * 34) * 0.05 else 0
	local bend = 1 + 0.16 * pull + recoil
	local function point(s: number): Vector3
		local p = onBow(s, scale)
		return center + Vector3.new(p.X * bend, p.Y * (1 - 0.06 * pull), 0)
	end
	for index, part in current.bow do
		local a, b = (index - 1) / BOW_SEGMENTS * 2 - 1, index / BOW_SEGMENTS * 2 - 1
		local middle = 1 - math.abs(a + b) / 2
		part.Transparency = 1 - shown * (1 - 0.55 * dim)
		part.Color = GOLD:Lerp(Color3.fromRGB(120, 84, 60), dim)
		bar(part, point(a), point(b), (0.45 + 0.55 * middle) * scale)
	end

	local low, high = point(-1), point(1)
	local first, second = current.strings[1], current.strings[2]
	if age < SNAP then
		-- 팽팽하게 당겨져 떨린다.
		local tremble = pull * pull * 0.25 * math.sin(age * 90)
		local nock = (low + high) / 2 + Vector3.new(-7 * pull + tremble, tremble, 0)
		for _, item in current.strings do
			item.Transparency = 1 - shown
			item.Color = STRING:Lerp(Color3.fromRGB(255, 90, 60), pull)
		end
		bar(first, low, nock, 0.3 * scale)
		bar(second, high, nock, 0.3 * scale)
	elseif wound <= 0 then
		-- 끊어진 두 가닥이 채찍처럼 휘돌며 사라진다.
		local since = age - SNAP
		local long = 8.5 * math.max(0, 1 - since / 0.9)
		local swing = 2.6 * since * 5
		first.Transparency = math.min(1, since / 0.9)
		second.Transparency = first.Transparency
		bar(first, low, low + Vector3.new(-math.sin(swing), math.cos(swing), 0) * long, 0.3)
		bar(second, high, high + Vector3.new(-math.sin(swing), -math.cos(swing), 0) * long, 0.3)
	else
		-- 별이 닿는 만큼 위아래 끝에서 가운데로 새 시위가 이어진다.
		local reach = smooth(wound) * 0.5
		local pulse = if wound >= 1 then math.exp(-(age - WOUND) * 4) else 0.25
		for _, item in current.strings do
			item.Transparency = 1 - shown
			item.Color = STRING
		end
		bar(first, low, low:Lerp(high, reach), (0.3 + 0.8 * pulse) * scale)
		bar(second, high, high:Lerp(low, reach), (0.3 + 0.8 * pulse) * scale)
	end

	-- 끊어질 때와 다 감겼을 때 둥근 빛이 한 번 퍼진다.
	local since = if age >= WOUND then age - WOUND else age - SNAP
	local ring = current.ring
	if since >= 0 and since < 0.8 and age < RETURN + 0.3 then
		local open = 1 - (1 - since / 0.8) ^ 2
		ring.Size = Vector3.new(0.15, 6 + 62 * open, 6 + 62 * open)
		ring.Transparency = 0.72 + 0.28 * since / 0.8
		push(ring, CFrame.new(center.X, 0.6, center.Z) * CFrame.Angles(0, 0, math.pi / 2))
	else
		ring.Transparency = 1
	end
end

----------------------------------------------------------------------------------------------------
-- 올라가는 화살, 별, 쏟아지는 별

local function skyPoint(current: Show, star: Star): Vector3
	local tilted = CFrame.Angles(STAR_TILT, 0, 0) * (star.at * 1.35)
	return current.origin + Vector3.new(0, STAR_Y, -STAR_BACK) + tilted
end

local function stepArrows(current: Show)
	local age = current.age
	for index, arrow in current.arrows do
		local t = phase(age, arrow.delay, arrow.delay + RISE_TIME)
		if t <= 0 or t >= 1 then
			for _, part in arrow.parts do
				push(part, DebrisPool.PARK)
			end
			continue
		end
		-- 바닥에서 떠올라 활 둘레를 감아 돌다가, 점점 빨라지며 자기 별자리로 빨려 올라간다.
		local goal = skyPoint(current, current.stars[arrow.star])
		local function spot(a: number): Vector3
			local lift = a * a * (1.6 - 0.6 * a)
			local angle = arrow.angle + a * 5
			local wide = arrow.radius * (1 - a * 0.8)
			local axis = current.origin + Vector3.new(0, 0, -14)
			local low = axis + Vector3.new(math.cos(angle) * wide, 1 + 12 * a, math.sin(angle) * wide * 0.6)
			return low:Lerp(goal, lift)
		end
		local here, ahead = spot(t), spot(math.min(1, t + 0.02))
		local base = CFrame.lookAt(here, if (ahead - here).Magnitude > 1e-3 then ahead else here + Vector3.yAxis)
		if arrow.upright then
			base = CFrame.new(here) * CFrame.Angles(0, math.pi + index + age * 2, 0.15)
		end
		-- 나올 때 쑥 커지고, 별이 될 때 한 점으로 줄어든다.
		local scale = arrow.scale * math.min(1, t * 6) * (1 - smooth((t - 0.72) / 0.28) * 0.9)
		for n, piece in arrow.pieces do
			local part = arrow.parts[n]
			part.Size = piece.size * scale
			local anchor = if piece.lag then base * CFrame.new(0, 0, piece.lag * scale) else base
			push(part, Bodies.place(anchor, piece, scale, age))
		end
	end
end

local function stepMotes(current: Show)
	local age = current.age
	for _, mote in current.motes do
		local t = phase(age, mote.delay, mote.delay + RISE_TIME)
		if t <= 0 or t >= 1 then
			push(mote.part, DebrisPool.PARK)
			continue
		end
		local goal = skyPoint(current, current.stars[mote.star])
		local function spot(a: number): Vector3
			local angle = mote.angle - a * 7
			local wide = mote.radius * (1 - a * 0.7)
			local low = current.origin + Vector3.new(math.cos(angle) * wide, 20 * a, -14 + math.sin(angle) * wide * 0.6)
			return low:Lerp(goal, a * a)
		end
		push(mote.part, CFrame.lookAt(spot(t), spot(t + 0.02)))
	end
end

local function stepLinks(current: Show)
	local shown = smooth(phase(current.age, GATHER, GATHER + 0.7)) * (1 - smooth(phase(current.age, RAIN - 0.4, RAIN)))
	for _, link in current.links do
		link.part.Transparency = 1 - 0.5 * shown
		if shown > 0 then
			bar(link.part, skyPoint(current, current.stars[link.from]), skyPoint(current, current.stars[link.to]), 0.4)
		end
	end
end

local function stepStars(current: Show)
	local age = current.age
	local center = current.origin + Vector3.new(0, 8, -12)
	for index, star in current.stars do
		local part = star.part
		local from = skyPoint(current, star)
		if age < star.lit then
			part.Transparency = 1
			push(part, DebrisPool.PARK)
		elseif age < star.fall then
			-- 켜질 때 크게 번쩍였다가 은은하게 반짝인다.
			local fresh = math.exp(-(age - star.lit) * 4)
			local size = 2.6 + 4 * fresh + 0.35 * math.sin(age * 5 + index * 1.7)
			part.Size = Vector3.new(size, size, 0.6)
			part.Transparency = 0
			push(part, CFrame.new(from) * CFrame.Angles(STAR_TILT, 0, math.pi / 4))
		else
			-- 길게 늘어나며 쏟아져, 시위 둘레를 감아 돌다 빨려 든다.
			local t = (age - star.fall) / 1.3
			if t >= 1 then
				part.Transparency = 1
				push(part, DebrisPool.PARK)
				continue
			end
			local function spot(a: number): Vector3
				local along = star.side * (BOW_R * 0.88) * (1 - a * 0.75)
				local turn = index * 1.3 + a * 13
				local wide = 9 * (1 - a) ^ 0.8
				local round = center + Vector3.new(math.cos(turn) * wide, along, math.sin(turn) * wide)
				return from:Lerp(round, smooth(math.min(1, a * 1.55)))
			end
			local here, ahead = spot(t), spot(math.min(1, t + 0.03))
			local way = ahead - here
			part.Size = Vector3.new(0.55, 0.55, math.clamp(way.Magnitude * 1.8, 1, 16)) * (1 - 0.5 * t)
			part.Transparency = 0.05
			part.Color = Theme.Rainbow[index % #Theme.Rainbow + 1]:Lerp(STAR, 0.55)
			push(part, if way.Magnitude > 1e-3 then CFrame.lookAt(here, ahead) else CFrame.new(here))
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 잔잔한 판: 자리도 크기도 거의 그대로 두고, 밝기만 천천히 바뀐다.

local function stepCalm(current: Show)
	local t = current.age / Rebirth.CALM_SECONDS
	local center = current.origin + Vector3.new(0, 8, -12)
	local shown = math.min(1, t * 8) * math.min(1, (1 - t) * 8)
	for index, part in current.bow do
		local a, b = (index - 1) / BOW_SEGMENTS * 2 - 1, index / BOW_SEGMENTS * 2 - 1
		part.Transparency = 1 - 0.85 * shown
		bar(part, center + onBow(a, 1), center + onBow(b, 1), 0.7)
	end
	-- 옛 시위는 흐려지고, 나중에 새 시위가 밝아진다.
	local old = 1 - smooth(phase(t, 0.12, 0.3))
	local new = smooth(phase(t, 0.7, 0.85))
	for index, part in current.strings do
		part.Transparency = 1 - math.max(old, new) * shown
		part.Color = if new > 0 then STRING else Color3.fromRGB(190, 160, 130)
		bar(part, center + onBow(if index == 1 then -1 else 1, 1), center, 0.3 + 0.2 * new)
	end
	-- 화살은 활 둘레에 잠깐 떠 있다가 흐려진다.
	local there = smooth(phase(t, 0.15, 0.3)) * (1 - smooth(phase(t, 0.42, 0.55)))
	for index, arrow in current.arrows do
		local angle = (index - 0.5) / #current.arrows * math.pi * 2
		local base = CFrame.new(center + Vector3.new(math.cos(angle) * 15, math.sin(angle) * 9, -3))
			* (if arrow.upright then CFrame.Angles(0, math.pi, 0) else CFrame.Angles(0, math.pi / 2, 0))
		for n, piece in arrow.pieces do
			local part = arrow.parts[n]
			part.Transparency = 1 - there * (1 - (piece.clear or 0))
			part.Size = piece.size * arrow.scale * 0.8
			local anchor = if piece.lag then base * CFrame.new(0, 0, piece.lag * arrow.scale * 0.8) else base
			push(part, if there > 0 then Bodies.place(anchor, piece, arrow.scale * 0.8, 0) else DebrisPool.PARK)
		end
	end
	-- 그 자리에 별이 켜졌다가 새 시위와 함께 사라진다.
	local bright = smooth(phase(t, 0.42, 0.58)) * (1 - smooth(phase(t, 0.72, 0.9)))
	for _, star in current.stars do
		star.part.Transparency = 1 - bright
		star.part.Size = Vector3.new(0.7, 0.7, 0.3)
		push(star.part, CFrame.new(center + star.at * 0.5 + Vector3.new(0, 1, -4)) * CFrame.Angles(0, 0, math.pi / 4))
	end
end

----------------------------------------------------------------------------------------------------

function Rebirth.active(): boolean
	return show ~= nil
end

function Rebirth.step(dt: number)
	local current = show
	if not current then
		return
	end
	current.age += dt
	if current.age >= (if current.calm then Rebirth.CALM_SECONDS else Rebirth.SECONDS) then
		finish()
		return
	end
	if current.calm then
		stepCalm(current)
	else
		local center = current.origin + Vector3.new(0, 8, -12)
		if current.age >= SNAP and not current.snapped then
			current.snapped = true
			ArrowFx.burst(center + Vector3.new(-7, 0, 0), STRING, 40)
			ArrowFx.shake(1)
			current.hooks.snap()
		end
		if current.age >= WIND and not current.rebuilt then
			current.rebuilt = true
			current.hooks.rebuild()
		end
		if current.age >= WOUND and not current.flashed then
			current.flashed = true
			ArrowFx.burst(center, STAR, 40)
		end
		stepBow(current)
		stepArrows(current)
		stepMotes(current)
		stepLinks(current)
		stepStars(current)
		moveSky(current)
		moveCamera(current)
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(parts)
		table.clear(frames)
	end
end

-- 연출을 시작한다. top 은 하늘로 올라갈 가장 높은 화살 번호. 보여 줄 수 없으면(캐릭터가 없으면) 바로 끝난 것으로 친다.
function Rebirth.play(top: number, hooks: Hooks)
	finish()
	local made = build(top, hooks)
	if not made then
		hooks.done()
		return
	end
	show = made
	local stars: { number } = {}
	for index, arrow in made.arrows do
		stars[index] = arrow.delay + RISE_TIME
	end
	RebirthSound.start(made.calm, { rise = RISE_FROM, gather = GATHER, rain = RAIN, wound = WOUND, back = RETURN }, stars)
	made.connection = RunService.RenderStepped:Connect(Rebirth.step)
end

-- 건너뛴다. 연출 중이 아니면 아무 일도 하지 않는다.
function Rebirth.skip()
	finish()
end

return Rebirth
