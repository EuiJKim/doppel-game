--!strict
-- 도감과 오늘의 일이 눈에 보이는 곳을 모두 그린다.
--   별난 화살을 얻는 순간 / 재질 활 / 쏘는 화살의 빛 / 섬의 하늘 / 보스 머리 조각상 / 발밑 무늬 / 불꽃
-- 활, 빛, 발밑 무늬는 서버가 붙인 표시(BowFinish, ArrowGlow, FloorMark)로 그리므로 남에게도 보인다.
-- 하늘과 조각상은 내 화면에만 있다.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Codex = require(Shared:WaitForChild("Codex"))
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Korean = require(Shared:WaitForChild("Korean"))
local Layout = require(Shared:WaitForChild("Layout"))
local Signal = require(Shared:WaitForChild("Signal"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local Banner = require(script.Parent:WaitForChild("Banner"))
local Bodies = require(script.Parent:WaitForChild("Bodies"))
local BossBuilder = require(script.Parent:WaitForChild("BossBuilder"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local FireControl = require(script.Parent:WaitForChild("FireControl"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Trophy = require(script.Parent:WaitForChild("Trophy"))

local RareFx = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
local NEON, STONE = Enum.Material.Neon, Enum.Material.Slate

-- 종류마다의 대표 색과, 몸통이 차례로 입는 색.
RareFx.COLORS = { rgb(255, 232, 120), rgb(255, 96, 150), rgb(150, 110, 255) }
local GALAXY = { rgb(66, 44, 128), rgb(150, 110, 255), rgb(104, 220, 255), rgb(240, 236, 255) }
local SPARKLE = { rgb(255, 246, 200), rgb(255, 232, 120), WHITE }
local WEARS = { SPARKLE, Theme.Rainbow, GALAXY } :: { { Color3 } }

-- 얻은 화살이 도감 칸에 꽂힌 순간. 값: 종류, 몸통.
RareFx.landed = Signal.new() :: Signal.Signal<number, number>

local folder: Folder? = nil
local clock = 0
local moveParts: { BasePart } = {}
local moveFrames: { CFrame } = {}

local function home(): Folder
	local now = folder
	if now and now.Parent then
		return now
	end
	local made = Instance.new("Folder")
	made.Name = "ArrowCodex"
	made.Parent = Workspace
	folder = made
	return made
end

local function touch(): boolean
	return InputMode.get() == "touch"
end

local function push(part: BasePart, frame: CFrame)
	table.insert(moveParts, part)
	table.insert(moveFrames, frame)
end

local function glowPart(name: string, color: Color3, size: Vector3): Part
	local part = DebrisPool.newPart(name)
	part.Material = NEON
	part.Color = color
	part.Size = size
	part.Parent = home()
	return part
end

local function destroy(list: { Part })
	for _, part in list do
		part:Destroy()
	end
	table.clear(list)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function number(player: Player, name: string): number
	local value = player:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

function RareFx.name(kind: number, body: number): string
	return Codex.Rare[kind].name .. " " .. Formulas.arrowDef(body).short
end

-- 도감 어느 칸이 찼는지. 11번부터는 짝의 칸이 차고, 그 빛을 함께 쓴다.
function RareFx.note(body: number): string
	local cell = Codex.cellOf(body)
	if cell == body then
		return "도감에 새 칸이 찼습니다"
	end
	return string.format(
		"도감의 %s 칸이 찼습니다 · %s도 함께 빛납니다",
		Config.Arrows[cell].short,
		Formulas.arrowDef(body).short
	)
end

----------------------------------------------------------------------------------------------------
-- 불꽃: 한 점에서 공 모양으로 퍼졌다가 떨어진다.

local SPARK_LIFE = 1.3
type Spark = { part: Part, from: Vector3, velocity: Vector3, age: number, size: number }
local sparks: { Spark } = {}
local sparkTurn = 0

local HUES = {
	rgb(255, 64, 64),
	rgb(255, 148, 40),
	rgb(255, 226, 64),
	rgb(72, 220, 104),
	rgb(104, 214, 255),
	rgb(72, 116, 255),
	rgb(178, 88, 255),
}

-- 오늘의 불꽃 1~28번의 두 색(겉과 속). Daily.colorName 의 차례와 같다.
function RareFx.flame(color: number): (Color3, Color3)
	local hue = HUES[(color - 1) % #HUES + 1]
	local tone = (color - 1) // #HUES
	if tone == 1 then
		return hue:Lerp(WHITE, 0.5), WHITE
	elseif tone == 2 then
		return hue:Lerp(BLACK, 0.35), hue
	elseif tone == 3 then
		return hue, Theme.Gold
	end
	return hue, hue:Lerp(WHITE, 0.3)
end

local function firework(at: Vector3, color: Color3, second: Color3, speed: number)
	local count = if touch() then 10 else 18
	local limit = count * 5
	for index = 1, count do
		sparkTurn = sparkTurn % limit + 1
		local spark = sparks[sparkTurn]
		if not spark then
			spark = {
				part = glowPart("Firework", color, Vector3.one),
				from = at,
				velocity = Vector3.zero,
				age = 0,
				size = 1,
			}
			sparks[sparkTurn] = spark
		end
		-- 공 위에 고르게 놓인 방향
		local y = 1 - 2 * (index - 0.5) / count
		local turn = index * 2.4
		local flat = math.sqrt(1 - y * y)
		spark.from = at
		spark.velocity = Vector3.new(math.cos(turn) * flat, y, math.sin(turn) * flat) * speed
		spark.age = 0
		spark.size = speed * 0.055
		spark.part.Color = if index % 3 == 0 then second else color
		spark.part.Shape = Enum.PartType.Ball
	end
	if not ClientState.reduced() then
		ArrowFx.burst(at, second, 24)
	end
end

local function stepSparks(dt: number)
	local live = 0
	for _, spark in sparks do
		live += if spark.age < SPARK_LIFE then 1 else 0
	end
	DebrisPool.sparkling = live > 20
	for index, spark in sparks do
		if spark.age >= SPARK_LIFE then
			continue
		end
		spark.age += dt
		if spark.age >= SPARK_LIFE then
			push(spark.part, DebrisPool.PARK)
			continue
		end
		if not DebrisPool.turn(index) then
			continue
		end
		local t = spark.age
		local spread = (1 - math.exp(-3.2 * t)) / 2.2 -- 확 퍼지고 천천히 멈춘다
		local size = spark.size * (1 - t / SPARK_LIFE)
		spark.part.Size = Vector3.one * math.max(0.1, size)
		push(spark.part, CFrame.new(spark.from + spark.velocity * spread - Vector3.new(0, 9 * t * t, 0)))
	end
end

-- 그 자리에 선 사람의 화면에서 위쪽 끝이 되는 높이. 카메라가 성벽 위까지만 담으므로 그보다 높으면 안 보인다.
local function skyline(x: number, z: number): number
	local slot = Layout.zoneOf(x, z)
	return if slot then Config.Stages[slot].wallH else 30
end

-- 오늘의 불꽃: 그 사람이 선 성 앞에서 다섯 번 터진다. 성이 없는 곳(마차 길, 채석장, 거인의 섬)에서는 그 사람이 바라보는 앞에서 터진다.
function RareFx.flames(player: Player, color: number)
	local root = rootOf(player)
	if not root then
		return
	end
	local outer, inner = RareFx.flame(color)
	local x = root.Position.X
	local top = skyline(x, root.Position.Z)
	local place = player:GetAttribute("Place")
	local field = place ~= nil and place ~= "castle"
	local flat = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local way = if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(0, 0, -1)
	local front = CFrame.lookAt(root.Position, root.Position + way)
	for index = 1, if ClientState.reduced() then 2 else 5 do
		task.delay((index - 1) * 0.5, function() -- 1초에 두 번까지
			local high = top * (if index % 2 == 0 then 0.9 else 0.74)
			local at = Vector3.new(x + (index - 3) * 13, high, Layout.WALL_Z + 9)
			if field then
				at = (front * CFrame.new((index - 3) * 9, if index % 2 == 0 then 20 else 15, -34)).Position
			end
			firework(at, outer, inner, 30)
			if player == Players.LocalPlayer then
				Sfx.play("break" .. (index % 3 + 1))
			end
		end)
	end
end

-- 일 하나를 끝냈을 때의 작은 불꽃.
function RareFx.smallFlame()
	local root = rootOf(Players.LocalPlayer)
	if root then
		firework(root.Position + Vector3.new(0, 13, -8), Theme.Gold, WHITE, 12)
	end
end

-- 폭풍 끝의 큰 한 방이 닿은 자리. 얻은 불꽃 색을 켜 두었으면 그 색으로 한 번 더 터진다.
function RareFx.finale(point: Vector3)
	local state = ClientState.get()
	local color = if state then state.profile.daily.flame else 0
	if color > 0 then
		local outer, inner = RareFx.flame(color)
		firework(point + Vector3.new(0, 4, 6), outer, inner, 30)
	end
end

----------------------------------------------------------------------------------------------------
-- 별난 화살을 얻는 순간

local LATE = 0.5 -- 보스가 무너지고 이만큼 뒤에야 다른 빛이 눈에 띈다
local PEEK = 0.4 -- 조각 사이에서 반짝인다
local STAY = 0.65 -- 머리 위에서 제 모습을 드러낸다
local SEND = 0.6 -- 도감 단추로 날아간다
RareFx.SECONDS = PEEK + Trophy.COME + STAY + SEND

type Prize = {
	kind: number,
	body: number,
	glow: Part, -- 조각 사이의 작은 빛
	from: Vector3,
	age: number,
	shown: boolean, -- 머리 위로 떠올랐는가(그때부터는 Trophy 가 움직인다)
}
local prize: Prize? = nil

-- 몸통을 그 종류의 색으로 입힌다.
local function wear(part: Part, piece: Bodies.Piece, scale: number, kind: number, index: number)
	Bodies.paint(part, piece, scale, index)
	local colors = WEARS[kind]
	local color = colors[(index - 1) % #colors + 1]
	part.Color = if kind == 1 then piece.color:Lerp(color, 0.65) else color
	part.Material = if kind == 1 then Enum.Material.Foil elseif index % 2 == 0 then NEON else Enum.Material.Glass
end
RareFx.wear = wear -- 진열대(ShopFx)의 별난 화살도 같은 빛을 입는다

-- 도감에 꽂는다. 날고 있던 것도 바로 꽂는다.
local function endPrize()
	local now = prize
	if not now then
		return
	end
	if now.shown and Trophy.busy() then
		Trophy.clear() -- 끝났다는 소식(done)이 이 함수를 다시 부른다
		return
	end
	prize = nil
	now.glow:Destroy()
	RareFx.landed:Fire(now.kind, now.body)
end

-- 아직 도감에 꽂히지 않은 것이 있는가.
function RareFx.busy(): boolean
	return prize ~= nil
end

-- 서버 모두의 하늘에 한 줄이 지나간다.
type Streak = { part: Part, x: number, y: number, age: number, kind: number }
local streaks: { Streak } = {}
local STREAK_SECONDS = 1.8

function RareFx.streak(kind: number)
	local camera = Workspace.CurrentCamera
	local part = glowPart("Streak", RareFx.COLORS[kind], Vector3.new(7, 2.4, 2.4))
	local low, high = Instance.new("Attachment"), Instance.new("Attachment")
	low.Position, high.Position = Vector3.new(0, -2.6, 0), Vector3.new(0, 2.6, 0)
	low.Parent, high.Parent = part, part
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = low, high
	trail.Lifetime = 1.3
	trail.LightEmission = 1
	trail.FaceCamera = true
	local colors = WEARS[kind]
	local keys: { ColorSequenceKeypoint } = {}
	for index, color in colors do
		keys[index] = ColorSequenceKeypoint.new((index - 1) / (#colors - 1), color)
	end
	trail.Color = ColorSequence.new(keys)
	trail.Transparency = NumberSequence.new(0, 1)
	trail.Parent = part
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	table.insert(streaks, { part = part, x = eye.X, y = skyline(eye.X, eye.Z), age = 0, kind = kind })
end

local function stepStreaks(dt: number)
	for index = #streaks, 1, -1 do
		local streak = streaks[index]
		streak.age += dt
		local t = streak.age / STREAK_SECONDS
		if t >= 1.8 then -- 꼬리가 다 사라진 뒤에 치운다
			streak.part:Destroy()
			table.remove(streaks, index)
		elseif t < 1 then
			-- 하늘은 성에 가리므로 성벽 바로 앞을 가로지른다
			local x, y = -85 + 170 * t, streak.y * (0.72 + 0.2 * math.sin(t * math.pi))
			push(streak.part, CFrame.new(streak.x + x, y, Layout.WALL_Z + 6) * CFrame.Angles(0, 0, 0.5 - t))
		end
	end
end

-- 별난 화살을 보여 준다. from 은 보스가 쓰러진 자리. 쏘기는 멈추지 않는다. later 초 뒤에 시작한다(뛰기가 먼저다).
function RareFx.show(kind: number, body: number, from: Vector3, later: number?)
	endPrize()
	local glow = glowPart("PrizeGlow", RareFx.COLORS[kind], Vector3.one * 0.6)
	glow.Shape = Enum.PartType.Ball
	local light = Instance.new("PointLight")
	light.Color = RareFx.COLORS[kind]
	light.Range = 12 + 6 * kind
	light.Brightness = 3
	light.Parent = glow
	prize = {
		kind = kind,
		body = body,
		glow = glow,
		-- 무너진 조각이 깔리는 앞쪽 바닥. 내 몸에 가리지 않게 오른쪽으로 비킨다
		from = Vector3.new(from.X + 13, 1.6, from.Z + 9),
		age = -math.max(LATE, later or 0),
		shown = false,
	}
end

-- 오르는 가락: 반짝은 세 음, 무지개와 은하는 새 화살만큼 크게.
local function sing(kind: number)
	if kind >= 2 then
		Sfx.fanfare(true)
		return
	end
	for index, ratio in { 1.5, 2, 2.52 } do
		task.delay((index - 1) * 0.1, function()
			Sfx.note(ratio)
		end)
	end
end

local function stepPrize(dt: number)
	local now = prize
	if not now or now.shown then
		return
	end
	now.age += dt
	local age = now.age
	if age < 0 then
		return
	end
	if not rootOf(Players.LocalPlayer) then
		endPrize()
		return
	end
	if age < PEEK or Trophy.busy() then
		-- 조각 사이의 작은 빛. 커졌다 작아졌다 한다. 새 화살이 머리 위에 있으면 그것이 끝날 때까지 기다린다.
		now.glow.Size = Vector3.one * (1.8 + 0.9 * math.sin(age / PEEK * math.pi * 3))
		push(now.glow, CFrame.new(now.from))
		return
	end
	now.shown = true
	push(now.glow, DebrisPool.PARK)
	ArrowFx.burst(now.from, RareFx.COLORS[now.kind], 30)
	sing(now.kind)
	Hud.banner(RareFx.name(now.kind, now.body) .. "!", RareFx.note(now.body), RareFx.COLORS[now.kind]:Lerp(WHITE, 0.25), Banner.RARE)
	if now.kind >= 2 then
		RareFx.streak(now.kind)
	end
	Trophy.show(now.body, now.from, RareFx.COLORS[now.kind], {
		stay = STAY,
		go = SEND,
		dress = function(part: Part, piece: Bodies.Piece, scale: number, index: number)
			wear(part, piece, scale, now.kind, index)
		end,
		to = function(): Vector3
			-- 화면 오른쪽의 도감 단추 쪽
			local camera = Workspace.CurrentCamera
			return if camera then (camera.CFrame * CFrame.new(11, if touch() then 6 else -4, -13)).Position else now.from
		end,
		done = endPrize,
	})
end

-- 환생 연출이 시작될 때: 날고 있던 것은 바로 꽂고 하늘을 비운다. 칸은 이미 서버에 적혀 있다.
function RareFx.clear()
	endPrize()
	for _, streak in streaks do
		streak.part:Destroy()
	end
	table.clear(streaks)
end

----------------------------------------------------------------------------------------------------
-- 재질 활: 서버가 쥐여 준 활을 내 화면에서 갈아입힌다.

type Look = { color: Color3, material: Enum.Material, clear: number }
type Worn = { finish: number, parts: { [BasePart]: Look } }
local bows: { [Instance]: Worn } = {}

local function paintBow(player: Player)
	local character = player.Character
	local bow = character and character:FindFirstChildOfClass("Tool")
	if not bow then
		return
	end
	local finish = number(player, "BowFinish")
	local worn = bows[bow]
	if (if worn then worn.finish else 0) == finish then
		return
	end
	local made: Worn = if worn then worn else { finish = 0, parts = {} }
	if not worn then
		bows[bow] = made
		for _, part in bow:GetDescendants() do
			if part:IsA("BasePart") then
				made.parts[part] = { color = part.Color, material = part.Material, clear = part.Transparency }
			end
		end
	end
	made.finish = finish
	local look = Theme.finishes[finish]
	for part, old in made.parts do
		local name = part.Name
		if not look then
			part.Color, part.Material, part.Transparency = old.color, old.material, old.clear
		elseif string.find(name, "^String") then
			part.Color, part.Material = look.glow, NEON
		elseif string.find(name, "Tip$") then
			part.Color, part.Material = look.light, look.lightMaterial
		elseif string.find(name, "Limb$") then
			part.Color, part.Material, part.Transparency = look.base, look.material, look.clear
			if look.id == "rainbow" then
				part.Color = Theme.Rainbow[if string.find(name, "^Upper") then 1 else 5]
			end
		else
			part.Color, part.Material = look.dark, look.darkMaterial
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 쏘는 화살의 빛: 화살을 따라 몇 개의 빛이 감돌며 날아간다.

local MOTES = 18
local MOTE_SECONDS = 0.38
local GLOW_RANGE = 90
type Mote = { part: Part, trail: Trail, from: Vector3, to: Vector3, age: number, turn: number, wide: number }
local motes: { Mote } = {}
local moteTurn = 0
local moteTimers: { [Player]: number } = {}

local function launchMote(from: Vector3, to: Vector3, color: Color3, turn: number, wide: number)
	moteTurn = moteTurn % (if touch() then MOTES // 2 else MOTES) + 1
	local mote = motes[moteTurn]
	if not mote then
		local part = glowPart("Glow", color, Vector3.one * 0.9)
		part.Shape = Enum.PartType.Ball
		local low, high = Instance.new("Attachment"), Instance.new("Attachment")
		low.Position, high.Position = Vector3.new(0, -0.5, 0), Vector3.new(0, 0.5, 0)
		low.Parent, high.Parent = part, part
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = low, high
		trail.Lifetime = 0.22
		trail.LightEmission = 1
		trail.FaceCamera = true
		trail.Transparency = NumberSequence.new(0.1, 1)
		trail.Parent = part
		mote = { part = part, trail = trail, from = from, to = to, age = 0, turn = 0, wide = 0 }
		motes[moteTurn] = mote
	end
	mote.trail.Enabled = false -- 옮겨 온 자리까지 줄이 그어지지 않게 한 프레임 뒤에 켠다
	mote.trail.Color = ColorSequence.new(color)
	mote.part.Color = color
	mote.from, mote.to, mote.age, mote.turn, mote.wide = from, to, 0, turn, wide
end

local function stepMotes(dt: number)
	for _, mote in motes do
		if mote.age >= MOTE_SECONDS then
			continue
		end
		local fresh = mote.age == 0
		mote.age += dt
		if mote.age >= MOTE_SECONDS then
			mote.trail.Enabled = false
			push(mote.part, DebrisPool.PARK)
			continue
		end
		mote.trail.Enabled = not fresh
		local t = mote.age / MOTE_SECONDS
		local angle = mote.turn + t * 9
		local off = Vector3.new(math.cos(angle), math.sin(angle), 0) * mote.wide * math.sin(t * math.pi)
		push(mote.part, CFrame.new(mote.from:Lerp(mote.to, t) + off))
	end
end

local function stepGlow(dt: number)
	local mine = Players.LocalPlayer
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	for _, player in Players:GetPlayers() do
		local kind = number(player, "ArrowGlow")
		local aim = player:GetAttribute("ArrowAim")
		local root = rootOf(player)
		if
			kind == 0
			or not WEARS[kind]
			or player:GetAttribute("ArrowFiring") ~= true
			or typeof(aim) ~= "Vector3"
			or not root
			or (player ~= mine and (root.Position - eye).Magnitude > GLOW_RANGE)
		then
			moteTimers[player] = nil
			continue
		end
		local timer = (moteTimers[player] or 0) - dt
		if timer <= 0 then
			timer = if player == mine then 0.26 else 0.6
			local from = (if player == mine then FireControl.muzzle() else nil) or root.Position + Vector3.new(0, 1.5, 0)
			local colors = WEARS[kind]
			local count = if player == mine and not touch() then 3 elseif player == mine then 2 else 1
			for index = 1, count do
				launchMote(from, aim, colors[math.random(1, #colors)], index / count * math.pi * 2, 1.4 + 0.5 * kind)
			end
		end
		moteTimers[player] = timer
	end
end

----------------------------------------------------------------------------------------------------
-- 발밑 무늬

local FLOOR_RANGE = 70
local FLOOR_OTHERS = 3
type Floor = { kind: number, parts: { Part }, spots: { CFrame }, at: Vector3? }
local floors: { [Player]: Floor } = {}

local function floorSpots(kind: number): { { cf: CFrame, size: Vector3, color: Color3 } }
	local out = {}
	local function ring(count: number, radius: number, size: Vector3, color: Color3, lean: number)
		for index = 1, count do
			local turn = index / count * math.pi * 2
			table.insert(out, {
				cf = CFrame.Angles(0, turn, 0) * CFrame.new(0, 0, radius) * CFrame.Angles(0, lean, 0),
				size = size,
				color = color,
			})
		end
	end
	if kind == 1 then
		ring(8, 3.4, Vector3.new(1.7, 0.08, 0.3), rgb(255, 190, 90), 0) -- 끊어진 고리
	elseif kind == 2 then
		ring(6, 1.9, Vector3.new(6.4, 0.08, 0.26), rgb(150, 132, 255), 0) -- 여섯 뿔 별
		ring(4, 4.5, Vector3.new(0.9, 0.08, 0.9), rgb(120, 236, 226), math.pi / 4)
	else
		ring(10, 4.2, Vector3.new(0.3, 0.08, 2.6), rgb(255, 224, 130), 0) -- 해의 빛살
		ring(6, 2.3, Vector3.new(2.5, 0.08, 0.3), WHITE, 0)
	end
	return out
end

local function setFloor(player: Player, kind: number)
	local now = floors[player]
	if (if now then now.kind else 0) == kind then
		return
	end
	if now then
		destroy(now.parts)
		floors[player] = nil
	end
	if kind < 1 or kind > Codex.SLOTS.floor then
		return
	end
	local made: Floor = { kind = kind, parts = {}, spots = {} }
	for index, spot in floorSpots(kind) do
		local part = glowPart("Floor", spot.color, spot.size)
		part.Transparency = 0.35
		made.parts[index] = part
		made.spots[index] = spot.cf
	end
	floors[player] = made
end

local function chooseFloors()
	local mine = rootOf(Players.LocalPlayer)
	local near: { { player: Player, away: number } } = {}
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if player == Players.LocalPlayer then
			setFloor(player, number(player, "FloorMark"))
		elseif root and mine and number(player, "FloorMark") > 0 then
			local away = (root.Position - mine.Position).Magnitude
			if away < FLOOR_RANGE then
				table.insert(near, { player = player, away = away })
				continue
			end
			setFloor(player, 0)
		else
			setFloor(player, 0)
		end
	end
	table.sort(near, function(a, b)
		return a.away < b.away
	end)
	for index, item in near do
		setFloor(item.player, if index <= (if touch() then 1 else FLOOR_OTHERS) then number(item.player, "FloorMark") else 0)
	end
end

local beat = 0 -- 몇 번째 프레임인가

local function stepFloors()
	beat += 1
	local spin = if ClientState.reduced() then 0 else clock * 0.5
	for player, floor in floors do
		local root = rootOf(player)
		if root then
			local base = CFrame.new(root.Position.X, 0.5, root.Position.Z) * CFrame.Angles(0, spin, 0)
			-- 휴대전화: 가만히 서 있으면 천천히 돌기만 하므로 반씩 번갈아 옮긴다. 걸으면 모두 따라온다.
			local still = touch() and floor.at ~= nil and (floor.at - root.Position).Magnitude < 0.01
			floor.at = root.Position
			for index, part in floor.parts do
				if not still or (beat + index) % 2 == 0 then
					push(part, base * floor.spots[index])
				end
			end
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 보스 머리 조각상: 지금 싸우는 성의 성문 양옆에 다섯씩 선다.
-- (시작 자리는 접속하자마자 성 앞으로 옮겨져 볼 일이 없어서, 늘 보이는 이 자리에 둔다.)

local HEAD_FROM = 0.74 -- 보스 키의 이 높이부터가 머리
local HEAD_LOW = { [7] = 0.64 } -- 몸이 곧 얼굴인 왕은 더 아래까지
local HEAD_TALL = 4.8
local HEAD_WIDE = 4
local HEAD_SIDE = 0.17 -- 가운데에서 보스 키의 이만큼까지가 머리
type Head = { state: number, parts: { Part }, spots: { CFrame } }
local heads: { Head } = {}
local headSlot = 0
local headTouch = false

-- state: 1 돌, 2 금
local function buildHead(body: number, state: number, size: number): Head
	local model, _, rig = BossBuilder.build(body, state == 2)
	local height = Config.Stages[body].bossH
	local picked: { { part: Part, cf: CFrame } } = {}
	for pass = 1, 2 do
		for index, piece in rig.parts do
			local at = piece.cf.Position
			local onHead = at.Y >= (HEAD_LOW[body] or HEAD_FROM) * height and math.abs(at.X) <= HEAD_SIDE * height -- 어깨와 팔은 뺀다
			if index > 1 and not piece.orbit and (pass == 2 or onHead) then
				table.insert(picked, { part = piece.part, cf = piece.cf })
			end
		end
		if #picked >= 3 then
			break
		end
		table.clear(picked) -- 머리가 따로 없는 몸이면 온몸을 작게 세운다
	end
	table.sort(picked, function(a, b)
		local sa, sb = a.part.Size, b.part.Size
		return sa.X * sa.Y * sa.Z > sb.X * sb.Y * sb.Z
	end)
	local most = if touch() then 6 else 11
	local low, high, wide = math.huge, -math.huge, 0
	for index, item in picked do
		if index <= most then
			local reach = item.part.Size.Magnitude / 2
			low = math.min(low, item.cf.Position.Y - reach * 0.6)
			high = math.max(high, item.cf.Position.Y + reach * 0.6)
			wide = math.max(wide, math.abs(item.cf.Position.X) + reach * 0.6)
		end
	end
	local scale = size * math.min(HEAD_TALL / math.max(high - low, 0.1), HEAD_WIDE / math.max(wide * 2, 0.1))
	local made: Head = { state = state, parts = {}, spots = {} }
	local base = glowPart("Pedestal", rgb(150, 146, 140), Vector3.new(3.2, 1.5, 3.2) * size)
	base.Material = STONE
	if state == 2 then
		base.Color = rgb(92, 74, 52)
	end
	table.insert(made.parts, base)
	table.insert(made.spots, CFrame.new(0, 0.75 * size, 0))
	for index, item in picked do
		if index > most then
			break
		end
		local part = item.part
		for _, child in part:GetChildren() do
			if not child:IsA("SpecialMesh") then
				child:Destroy()
			end
		end
		part.Size *= scale
		part.CanQuery = false
		part.CastShadow = false
		if state == 1 then
			local shade = (part.Color.R + part.Color.G + part.Color.B) / 3
			part.Color = rgb(120, 122, 128):Lerp(WHITE, 0.45 * shade)
			part.Material = STONE
			part.Transparency = 0
		end
		part.Name = "Head"
		part.Parent = home()
		local p = item.cf.Position
		table.insert(made.parts, part)
		table.insert(made.spots, CFrame.new(p.X * scale, (p.Y - low) * scale + 1.5 * size, p.Z * scale) * item.cf.Rotation)
	end
	model:Destroy()
	return made
end

-- 조각상 몸통 번호의 자리(성 가운데 기준). 1~5번은 왼쪽, 6~10번은 오른쪽.
function RareFx.headSpot(slot: number, body: number): (Vector3, number)
	local def = Config.Stages[slot]
	local size = math.clamp(def.bossH / 14, 1, 1.8)
	local index = (body - 1) % 5
	local x = def.gateW / 2 + 3 * size + index * 4.2 * size
	return Vector3.new(Layout.stageX(slot) + (if body <= 5 then -x else x), 0, Layout.WALL_Z + 3.5 + 1.7 * size), size
end

local function refreshHeads(profile: Types.Profile)
	local slot = FireControl.zone() or headSlot
	if slot == 0 then
		return
	end
	local on = Codex.shown(profile, "heads") > 0
	local fresh = slot ~= headSlot or headTouch ~= touch()
	headSlot, headTouch = slot, touch()
	for body = 1, Config.TIERS do
		local kills = if on then Codex.bossKills(profile, body) else 0
		local state = if kills >= Codex.BOSS_MANY then 2 elseif kills > 0 then 1 else 0
		local head = heads[body]
		if head and (fresh or head.state ~= state) then
			destroy(head.parts)
			heads[body] = { state = 0, parts = {}, spots = {} }
			head = heads[body]
		end
		if state > 0 and (not head or head.state ~= state) then
			local at, size = RareFx.headSpot(slot, body)
			local made = buildHead(body, state, size)
			for index, part in made.parts do
				part.CFrame = CFrame.new(at) * made.spots[index]
			end
			heads[body] = made
			return -- 한 번에 하나씩 세워 화면이 끊기지 않게 한다
		end
	end
end

-- 작은 거인상: 거인의 돌을 모은 만큼 자란다. 보스 머리들의 오른쪽 끝, 지금 싸우는 성 앞에 선다.
-- 발을 벌리고 두 팔을 든 통통한 몸. 네 번째는 금빛 아이다.
local STATUE: { { at: Vector3, size: Vector3, tint: number } } = {
	{ at = Vector3.new(0, 0.3, 0), size = Vector3.new(4.4, 0.6, 4), tint = -0.35 },
	{ at = Vector3.new(-0.9, 1.2, 0), size = Vector3.new(1.3, 1.6, 1.5), tint = -0.12 },
	{ at = Vector3.new(0.9, 1.2, 0), size = Vector3.new(1.3, 1.6, 1.5), tint = -0.12 },
	{ at = Vector3.new(0, 3, 0), size = Vector3.new(3.4, 2.5, 2.4), tint = 0 },
	{ at = Vector3.new(0, 5, 0.2), size = Vector3.new(2.5, 2, 2.2), tint = 0.14 },
	{ at = Vector3.new(-2.2, 4.5, 0), size = Vector3.new(1, 2.4, 1.2), tint = -0.06 },
	{ at = Vector3.new(2.2, 4.5, 0), size = Vector3.new(1, 2.4, 1.2), tint = -0.06 },
	{ at = Vector3.new(-0.55, 5.1, 1.35), size = Vector3.new(0.5, 0.5, 0.15), tint = 1 },
	{ at = Vector3.new(0.55, 5.1, 1.35), size = Vector3.new(0.5, 0.5, 0.15), tint = 1 },
}
local STATUE_LOOKS = {
	{ color = rgb(128, 176, 98), material = Enum.Material.Grass, scale = 0.6 },
	{ color = rgb(176, 170, 156), material = STONE, scale = 0.85 },
	{ color = rgb(126, 214, 246), material = Enum.Material.Glass, scale = 1.1 },
	{ color = rgb(255, 206, 74), material = Enum.Material.Foil, scale = 1.4 },
}
local statue: { Part } = {}
local statueKey = ""

local function refreshStatue(profile: Types.Profile)
	local grown = if Codex.shown(profile, "statue") > 0 then Codex.statue(profile) else 0
	local key = if headSlot > 0 then headSlot .. ":" .. grown else ""
	if key == statueKey then
		return
	end
	statueKey = key
	destroy(statue)
	local look = STATUE_LOOKS[grown]
	if not look or headSlot == 0 then
		return
	end
	local last, size = RareFx.headSpot(headSlot, Config.TIERS)
	local scale = look.scale * size
	local origin = CFrame.new(last + Vector3.new(2.6 * size + 2.2 * scale, 0, 0))
	for _, piece in STATUE do
		local part = glowPart("GiantStatue", look.color, piece.size * scale)
		if piece.tint == 1 then
			part.Color = rgb(255, 250, 220) -- 눈
		else
			part.Material = look.material
			part.Color = look.color:Lerp(if piece.tint < 0 then rgb(40, 36, 44) else WHITE, math.abs(piece.tint))
		end
		part.CFrame = origin * CFrame.new(piece.at * scale)
		table.insert(statue, part)
	end
end

----------------------------------------------------------------------------------------------------
-- 섬의 하늘

local SKY_FAR = -190
local SKY_TINT = { rgb(255, 250, 232), rgb(255, 244, 250), rgb(236, 230, 255) }
type Star = { part: Part, spot: CFrame, phase: number, near: boolean }
local skyKind = 0
local skyTouch = false
local skySlot = 0
local stars: { Star } = {}
local skyX = 0
local skyPlaced = math.huge
local tint: ColorCorrectionEffect? = nil

local function addStar(name: string, color: Color3, size: Vector3, spot: CFrame, clear: number, near: boolean?)
	local part = glowPart(name, color, size)
	part.Transparency = clear
	table.insert(stars, { part = part, spot = spot, phase = #stars * 1.7, near = near == true })
end

-- 먼 하늘은 성에 가려 섬을 돌아다닐 때나 보인다. 그래서 싸우는 성의 벽 앞에도 같은 하늘을 조금 내려 놓는다.
-- 성문과 보스는 가리지 않는다.
local function buildNear(kind: number, slot: number)
	local def = Config.Stages[slot]
	if not def or kind == 0 then
		return
	end
	local small = touch()
	local origin = CFrame.new(Layout.stageX(slot), 0, Layout.WALL_Z + 3)
	local half, tall, top = def.gateW / 2, def.gateH, def.wallH
	if kind == 1 then
		for index = 1, if small then 8 else 16 do
			local side = if index % 2 == 0 then 1 else -1
			local x = side * (half + 4 + index * 7 % 19)
			local size = 0.9 + index % 3 * 0.45
			addStar(
				"SkyNear",
				SPARKLE[index % 3 + 1],
				Vector3.new(size, size, 0.3),
				origin * CFrame.new(x, top * (0.5 + 0.45 * (index * 5 % 16) / 16), 0) * CFrame.Angles(0, 0, math.pi / 4),
				0,
				true
			)
		end
	elseif kind == 2 then
		local pieces = if small then 9 else 14
		for band, color in Theme.Rainbow do
			local wide, high = half + 10 - band * 0.8, top - band * 0.8
			for index = 1, pieces do
				local a, b = (index - 1) / pieces * math.pi, index / pieces * math.pi
				local from = Vector3.new(math.cos(a) * wide, math.sin(a) * high, 0)
				local to = Vector3.new(math.cos(b) * wide, math.sin(b) * high, 0)
				local way = to - from
				addStar(
					"SkyNear",
					color,
					Vector3.new(0.8, way.Magnitude + 0.2, 0.3),
					origin * CFrame.new((from + to) / 2) * CFrame.Angles(0, 0, math.atan2(way.Y, way.X) - math.pi / 2),
					0.3,
					true
				)
			end
		end
	else
		local center = Vector3.new(0, (tall + top) / 2 + 2, 1)
		local count = if small then 22 else 44
		addStar("SkyNear", rgb(255, 244, 220), Vector3.one * 4.5, origin * CFrame.new(center), 0.1, true)
		for index = 1, count do
			local t = index / count
			local turn = t * 6.5 + index % 2 * math.pi
			local radius = 3 + (half + 9) * t
			addStar(
				"SkyNear",
				GALAXY[index % 3 + 2],
				Vector3.one * (1 + index * 7 % 5 * 0.35),
				origin * CFrame.new(center + Vector3.new(math.cos(turn) * radius, math.sin(turn) * radius * 0.34, 0)),
				0.1 + 0.3 * t,
				true
			)
		end
	end
end

local function buildSky(kind: number, slot: number)
	for _, star in stars do
		star.part:Destroy()
	end
	table.clear(stars)
	skyKind, skyTouch, skySlot, skyPlaced = kind, touch(), slot, math.huge
	if not tint then
		local made = Instance.new("ColorCorrectionEffect")
		made.Name = "CodexSky"
		made.Parent = Lighting
		tint = made
	end
	if tint then
		tint.Enabled = kind > 0
		tint.TintColor = SKY_TINT[kind] or WHITE
	end
	local many = if touch() then 0.5 else 1
	if kind == 1 then
		-- 금빛 별이 총총하다.
		for index = 1, math.floor(36 * many) do
			local x = (index * 61 % 400) - 200
			local y = 48 + index * 37 % 110
			local size = 1.6 + index % 4 * 0.8
			addStar(
				"SkyStar",
				SPARKLE[index % 3 + 1],
				Vector3.new(size, size, 0.4),
				CFrame.new(x, y, SKY_FAR) * CFrame.Angles(0, 0, math.pi / 4),
				0
			)
		end
	elseif kind == 2 then
		-- 성 뒤로 큰 무지개가 선다.
		local pieces = if touch() then 8 else 12
		for band, color in Theme.Rainbow do
			local radius = 150 - band * 6
			local long = math.pi * radius / pieces * 1.08
			for index = 1, pieces do
				local turn = (index - 0.5) / pieces * math.pi
				addStar(
					"SkyBow",
					color,
					Vector3.new(6, long, 1),
					CFrame.new(math.cos(turn) * radius, math.sin(turn) * radius - 12, SKY_FAR) * CFrame.Angles(0, 0, turn),
					0.45
				)
			end
		end
	elseif kind == 3 then
		-- 두 팔로 도는 은하.
		addStar("SkyCore", rgb(255, 244, 220), Vector3.one * 15, CFrame.new(0, 0, 0), 0.1)
		local count = math.floor(48 * many)
		for index = 1, count do
			local t = index / count
			local turn = t * 7 + index % 2 * math.pi
			local radius = 12 + 76 * t
			local size = 2.2 + index * 7 % 5
			addStar(
				"SkyStar",
				GALAXY[index % 3 + 2],
				Vector3.one * size,
				CFrame.new(math.cos(turn) * radius, math.sin(turn) * radius * 0.42, 0),
				0.1 + 0.35 * t
			)
		end
	end
	buildNear(kind, slot)
	for _, star in stars do
		star.part.Shape = if kind == 3 then Enum.PartType.Ball else Enum.PartType.Block
	end
end

local function stepSky()
	if skyKind == 0 then
		return
	end
	local camera = Workspace.CurrentCamera
	local x = if camera then camera.CFrame.Position.X else 0
	if math.abs(x - skyX) > 60 or skyPlaced == math.huge then
		skyX = x
		skyPlaced = math.huge
	end
	-- 은하는 천천히 돌고, 별은 깜박인다. 움직임을 줄인 사람에게는 가만히 떠 있다.
	local still = ClientState.reduced() or skyKind == 2
	if still and skyPlaced ~= math.huge then
		return
	end
	if clock - (if skyPlaced == math.huge then -1 else skyPlaced) < 0.1 then
		return
	end
	skyPlaced = clock
	if skyKind == 3 then
		local base = CFrame.new(skyX + 70, 104, SKY_FAR) * CFrame.Angles(0, 0, if still then 0 else clock * 0.03)
		for _, star in stars do
			push(star.part, if star.near then star.spot else base * star.spot)
		end
		return
	end
	for _, star in stars do
		push(star.part, if star.near then star.spot else CFrame.new(skyX, 0, 0) * star.spot)
		if skyKind == 1 and not still then
			star.part.Transparency = 0.45 + 0.45 * math.sin(clock * 1.6 + star.phase)
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 모두가 보는 소식

local seen: { [string]: { [Player]: number } } = { RareShow = {}, FlameShow = {} }

local function news(player: Player, name: string): number
	local value = number(player, name)
	local last = seen[name][player]
	seen[name][player] = value
	return if last ~= nil and value ~= last then value % 1000 else 0 -- 처음 본 값은 내가 오기 전의 일이다
end

local function watch()
	for _, player in Players:GetPlayers() do
		local rare = news(player, "RareShow")
		if rare > 0 and player ~= Players.LocalPlayer then
			local kind, body = rare // 100, rare % 100
			if Codex.Rare[kind] and Formulas.findArrow(body) then
				RareFx.streak(kind)
				if Hud.hushLeft() > 0 then
					continue
				end
				Hud.toast(
					string.format("%s님이 %s 얻었습니다!", player.DisplayName, Korean.object(RareFx.name(kind, body))),
					RareFx.COLORS[kind]
				)
			end
		end
		local color = news(player, "FlameShow")
		if color > 0 then
			RareFx.flames(player, color)
		end
		paintBow(player)
	end
	for bow in bows do
		if not bow:IsDescendantOf(Workspace) then
			bows[bow] = nil
		end
	end
end

----------------------------------------------------------------------------------------------------

local CHECK = 0.25
local checkTimer = 0

function RareFx.step(dt: number)
	clock += dt
	checkTimer -= dt
	if checkTimer <= 0 then
		checkTimer = CHECK
		watch()
		chooseFloors()
		local state = ClientState.get()
		if state then
			refreshHeads(state.profile)
			refreshStatue(state.profile)
			local kind = Codex.shown(state.profile, "sky")
			if kind ~= skyKind or (kind > 0 and (skyTouch ~= touch() or skySlot ~= headSlot)) then
				buildSky(kind, headSlot)
			end
		end
	end
	stepPrize(dt)
	stepStreaks(dt)
	stepSparks(dt)
	stepGlow(dt)
	stepMotes(dt)
	stepFloors()
	stepSky()
	if #moveParts > 0 then
		Workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(moveParts)
		table.clear(moveFrames)
	end
end

function RareFx.start()
	RunService.RenderStepped:Connect(RareFx.step)
	Players.PlayerRemoving:Connect(function(player: Player)
		setFloor(player, 0)
		moteTimers[player] = nil
		for _, list in seen do
			list[player] = nil
		end
	end)
end

return RareFx
