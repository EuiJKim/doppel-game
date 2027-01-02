--!strict
-- 한 번에 여러 단계를 뛴 순간: 화살이 눈앞에 멈췄다가 한 단계마다 몸통이 깨지고 더 큰 다음 화살이 튀어나온다.
-- 마지막 것이 활에 꽂히며 터지고, 지나친 성이 줄줄이 무너진다.
-- 그 뒤의 폭주(한 방에 무너지기)는 서버가 정하고(Rules.rampaging), 여기서는 한 번마다 음을 올린다.
-- 쏘기는 멈추지 않는다. 다른 사람이 뛴 것은 하늘의 한 줄과 글로, 3단계면 성 옆의 빛기둥으로도 알린다.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Korean = require(Shared:WaitForChild("Korean"))
local Layout = require(Shared:WaitForChild("Layout"))
local Profile = require(Shared:WaitForChild("Profile"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local Banner = require(script.Parent:WaitForChild("Banner"))
local Bodies = require(script.Parent:WaitForChild("Bodies"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Pulse = require(script.Parent:WaitForChild("Pulse"))
local RareFx = require(script.Parent:WaitForChild("RareFx"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local StageView = require(script.Parent:WaitForChild("StageView"))
local Trophy = require(script.Parent:WaitForChild("Trophy"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local LeapFx = {}

-- 때(초). 2단계는 셋째가 없고 빛도 소리도 절반이다.
--   3단계: 첫 화살이 떠서 멈춤 → 뚫음 → 둘째가 떨며 숨을 참음(설마…) → 셋째가 가장 크게 → 활로 꽂히며 터짐.
--   밝아지는 순간은 모두 0.5초 넘게 떨어져 있다.
type Plan = { beats: { number }, finish: number, long: { number }, rays: { number } }
local PLANS: { [number]: Plan } = {
	[2] = { beats = { 0.5, 1.05 }, finish = 1.75, long = { 6, 9 }, rays = { 0, 6 } },
	[3] = { beats = { 0.7, 1.3, 2.35 }, finish = 3.35, long = { 7, 11, 17 }, rays = { 8, 8, 16 } },
}
local COME = 0.32 -- 보스 자리에서 날아오는 시간
local DIVE = 0.22 -- 활로 꽂히는 시간
local GROW = 0.16 -- 깨진 자리에서 다음 화살이 튀어나와 커지는 시간
local AHEAD, HIGH = 8, 8 -- 내 앞쪽, 몸 위로. 화면 가운데의 위쪽이다
local FALL = 0.45 -- 지나친 성이 하나씩 무너지는 사이
local NOTES = { 1, 1.33, 1.78 }
local GOLD_FLAME = 3
local CHECK = 0.25
local WHITE = Color3.new(1, 1, 1)
local SILVER = Color3.fromRGB(150, 226, 255) -- 2단계의 빛. 금빛은 3단계만 쓴다
local RAINBOW = {
	Color3.fromRGB(255, 82, 82),
	Color3.fromRGB(255, 170, 46),
	Color3.fromRGB(255, 232, 74),
	Color3.fromRGB(84, 226, 120),
	Color3.fromRGB(92, 196, 255),
	Color3.fromRGB(190, 112, 255),
}
local EDGE = 1 -- 성벽 앞에서 화면 가로의 반이 거리의 1.24배(568x320)이니 그보다 조금 안쪽
local BEACON_SECONDS = 4.5 -- 남이 3단계를 뛰면 내 성 옆에 서는 빛기둥

LeapFx.SECONDS = PLANS[3].finish

-- 그만큼 뛰었을 때의 연출 길이(초). 서버의 첫 폭주가 이만큼 기다린다(Config.Leap.show).
function LeapFx.seconds(leap: number): number
	return PLANS[if leap >= 3 then 3 else 2].finish
end

local turn = 0 -- 바뀌면 걸어 둔 차례를 버린다
local falls = 0 -- 이번 폭주에서 무너진 수

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function touch(): boolean
	return InputMode.get() == "touch"
end

local moving: { BasePart } = {}
local frames: { CFrame } = {}
local function push(part: BasePart, frame: CFrame)
	table.insert(moving, part)
	table.insert(frames, frame)
end

local function glow(name: string, color: Color3, clear: number, shape: Enum.PartType?): Part
	local part = DebrisPool.newPart(name)
	part.Shape = shape or Enum.PartType.Block
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = clear
	part.CFrame = DebrisPool.PARK
	part.Parent = ArrowFx.folder()
	return part
end

----------------------------------------------------------------------------------------------------
-- 화살의 몸통

type Body = { n: number, parts: { Part }, shape: Bodies.Shape, scale: number }

-- n번 화살의 몸통을 가장 긴 쪽이 long 이 되게 만든다. 둥근 것은 그 0.7배까지만 커진다.
local function build(n: number, long: number, name: string): Body
	local shape = Bodies.shape(n)
	local body: Body = { n = n, parts = {}, shape = shape, scale = math.min(long * 0.7, long / math.max(0.1, shape.length)) }
	for index, piece in shape.pieces do
		local part = DebrisPool.newPart(name)
		Bodies.paint(part, piece, body.scale * 0.4, index)
		part.Size = piece.size * body.scale
		part.CFrame = DebrisPool.PARK
		part.Parent = ArrowFx.folder()
		body.parts[index] = part
	end
	return body
end

local function place(body: Body, base: CFrame, size: number, age: number)
	local scale = body.scale * size
	for index, piece in body.shape.pieces do
		body.parts[index].Size = piece.size * scale
		local anchor = if piece.lag then base * CFrame.new(0, 0, piece.lag * scale) else base
		push(body.parts[index], Bodies.place(anchor, piece, scale, age))
	end
end

----------------------------------------------------------------------------------------------------
-- 깨진 조각과 반짝이

type Shard = {
	part: Part,
	at: Vector3,
	speed: Vector3,
	turn: CFrame,
	axis: Vector3,
	spin: number,
	size: Vector3,
	age: number,
	life: number,
	fall: number,
}
local shards: { Shard } = {}

local function fling(part: Part, at: CFrame, speed: Vector3, life: number, fall: number)
	table.insert(shards, {
		part = part,
		at = at.Position,
		speed = speed,
		turn = at.Rotation,
		axis = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5 + 0.01).Unit,
		spin = 5 + math.random() * 9,
		size = part.Size,
		age = 0,
		life = life,
		fall = fall,
	})
end

-- 휴대전화에서는 조각을 반씩 번갈아 옮긴다.
local beat = 0
local function stepShards(dt: number)
	beat += 1
	local half = touch()
	for index = #shards, 1, -1 do
		local shard = shards[index]
		shard.age += dt
		local t = shard.age / shard.life
		if t >= 1 then
			shard.part:Destroy()
			shards[index] = shards[#shards]
			table.remove(shards)
			continue
		end
		if half and (beat + index) % 2 == 0 then
			continue
		end
		local a = shard.age
		shard.part.Size = shard.size * (1 - t * t)
		push(
			shard.part,
			CFrame.new(shard.at + shard.speed * a - Vector3.new(0, shard.fall * a * a / 2, 0))
				* CFrame.fromAxisAngle(shard.axis, shard.spin * a)
				* shard.turn
		)
	end
end

local function dropShards()
	for _, shard in shards do
		shard.part:Destroy()
	end
	table.clear(shards)
end

-- 카메라에서 본 오른쪽과, 성 쪽으로 누운 앞.
local function view(): (Vector3, Vector3)
	local camera = Workspace.CurrentCamera
	local look = if camera then camera.CFrame.LookVector else Vector3.new(0, 0, -1)
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = if flat.Magnitude > 0.05 then flat.Unit else Vector3.new(0, 0, -1)
	return flat:Cross(Vector3.yAxis).Unit, flat
end

-- 몸통이 제 조각 그대로 깨져 사방으로 날아간다.
local function smash(body: Body, middle: Vector3, power: number)
	local right, flat = view()
	local calm = ClientState.reduced()
	for index, part in body.parts do
		if calm then
			part:Destroy()
			continue
		end
		local angle = (index + math.random() * 0.7) / #body.parts * math.pi * 2
		local way = right * math.cos(angle) + Vector3.new(0, math.sin(angle), 0) - flat * (0.2 + math.random() * 0.3)
		fling(part, part.CFrame, way * (15 + math.random() * 9) * power + (part.CFrame.Position - middle) * 2, 0.75 + 0.15 * power, 46)
	end
	table.clear(body.parts)
end

-- 반짝이가 둥글게 터져 나간다.
local function sparkle(middle: Vector3, colors: { Color3 }, count: number, power: number)
	if ClientState.reduced() then
		return
	end
	local right, flat = view()
	count = if touch() then count // 2 else count
	for index = 1, count do
		local angle = (index + math.random() * 0.5) / count * math.pi * 2
		local part = glow("LeapSpark", colors[index % #colors + 1], 0)
		local long = 0.8 + math.random() * 0.8 * power
		part.Size = Vector3.new(0.35, long, 0.35) * power
		local way = right * math.cos(angle) + Vector3.new(0, math.sin(angle), 0) - flat * math.random() * 0.25
		fling(
			part,
			CFrame.fromMatrix(middle, flat:Cross(way).Unit, way.Unit),
			way * (20 + math.random() * 14) * power,
			0.6 + 0.2 * power,
			20
		)
	end
end

----------------------------------------------------------------------------------------------------
-- 내가 뛰었을 때

type Show = {
	leap: number,
	start: number,
	from: Vector3,
	age: number,
	step: number, -- 지금까지 뚫은 수
	body: Body,
	rays: { Part },
	bright: number, -- 햇살이 켜진 뒤 지난 시간
	heart: number, -- 숨을 참는 동안 두근거린 수
}
local show: Show? = nil
local shade: ColorCorrectionEffect? = nil

-- 숨을 참는 동안 둘레가 어두워지고 색이 빠진다. 번쩍이지 않게 천천히 바뀐다.
local function dim(depth: number, seconds: number)
	local effect = shade
	if not effect or not effect.Parent then
		local made = Instance.new("ColorCorrectionEffect")
		made.Name = "LeapShade"
		made.Parent = Lighting
		shade = made
		effect = made
	end
	TweenService:Create(effect :: ColorCorrectionEffect, TweenInfo.new(seconds), {
		Brightness = -0.16 * depth,
		Saturation = -0.55 * depth,
		Contrast = 0.12 * depth,
	}):Play()
end

local function dropRays(current: Show)
	for _, part in current.rays do
		part:Destroy()
	end
	table.clear(current.rays)
end

local function close()
	local current = show
	show = nil
	if current then
		dropRays(current)
		for _, part in current.body.parts do
			part:Destroy()
		end
		if shade then
			dim(0, 0.2)
		end
	end
end

local function lightOf(current: Show, step: number): Color3
	return if current.leap < 3 then SILVER elseif step >= 3 then Theme.Gold else Ui.arrowColor(current.start + step):Lerp(WHITE, 0.3)
end

-- 한 단계를 뚫었다: 들고 있던 것이 깨지고 다음 것이 튀어나온다.
local function pierce(current: Show, middle: Vector3)
	current.step += 1
	local step = current.step
	local plan = PLANS[current.leap]
	local n = current.start + step
	local color = lightOf(current, step)
	local best = step >= 3
	if step > 1 then
		smash(current.body, middle, if best then 1.6 else 1)
		current.body = build(n, plan.long[step], "LeapBody")
	end
	dropRays(current)
	local rays = if touch() then plan.rays[step] // 4 * 3 else plan.rays[step]
	for index = 1, rays do
		current.rays[index] = glow("LeapRay", if best then RAINBOW[(index - 1) % #RAINBOW + 1]:Lerp(Theme.Gold, 0.45) else color, 1)
	end
	current.bright = 0
	sparkle(
		middle,
		if best then RAINBOW else { color, WHITE, Ui.arrowColor(n) },
		if best then 30 else 6 + 5 * step,
		if best then 1.5 else 0.7 + 0.15 * step
	)
	ArrowFx.burst(middle, color, if best then 60 else 14 * step)
	ArrowFx.number(
		middle + Vector3.new(0, if best then 5.5 else 3.5, 0),
		string.format("%d단계!", step),
		color:Lerp(WHITE, 0.35),
		true,
		true
	)
	ArrowFx.shake(if best then 1.1 else 0.2 * step)
	Pulse.ring(color, 4, if best then 46 else 8 + 7 * step, if best then 0.7 else 0.45)
	Sfx.note(NOTES[step], 0.55 + 0.12 * step)
	if best then
		dim(0, 0.12)
		Sfx.play("giantBurst", 0.62, 0.9)
		Sfx.note(NOTES[step] * 1.26, 0.6)
		Sfx.note(NOTES[step] * 1.5, 0.6)
	elseif step == 2 then
		Sfx.play("noteLow")
	end
	if current.leap >= 3 and step == 2 then
		dim(1, 0.35) -- 설마…
	end
end

type Beam = { part: Part, at: Vector3, wide: number, age: number }
local beam: Beam? = nil
local BEAM_SECONDS = 0.55

local function dropColumn()
	if beam then
		beam.part:Destroy()
		beam = nil
	end
end

local function stepColumn(dt: number)
	local now = beam
	if not now then
		return
	end
	now.age += dt
	local t = now.age / BEAM_SECONDS
	if t >= 1 then
		dropColumn()
		return
	end
	local wide = now.wide * (1 - t) ^ 1.5
	now.part.Size = Vector3.new(90, wide, wide)
	now.part.Transparency = 0.3 + 0.5 * t
	push(now.part, CFrame.new(now.at + Vector3.new(0, 42, 0)) * CFrame.Angles(0, 0, math.pi / 2))
end

-- 마지막 화살이 활에 꽂히며 터진다. 빛기둥이 솟고, 지나친 성이 줄줄이 무너진다.
local function column(at: Vector3, color: Color3, wide: number)
	if ClientState.reduced() then
		return
	end
	dropColumn()
	beam = { part = glow("LeapColumn", color, 0.3, Enum.PartType.Cylinder), at = at, wide = wide, age = 0 }
end

-- 지금 선 성이 폭주로 무너질 성인가(Rules.rampaging 과 같은 눈). 아니면 새 성으로 가라고 말한다.
local function aimed(root: BasePart?): boolean
	local state = ClientState.get()
	local slot = if root then Layout.zoneOf(root.Position.X, root.Position.Z) else nil
	if not state or not slot then
		return false
	end
	-- 10번 자리에는 11번 넘는 성도 선다. 자리가 아니라 지금 선 성의 번호로 견준다.
	return ClientState.stageAt(slot) == Profile.bestOwned(state.profile) or (state.session.climb == true and slot == Config.TIERS)
end

local function finish(leap: number, arrow: number, start: number, mine: number)
	local root = rootOf(Players.LocalPlayer)
	local color = Ui.arrowColor(arrow)
	local _, flat = view()
	if root then
		local bow = root.Position + Vector3.new(0, 1, 0)
		sparkle(bow + Vector3.new(0, 1, 0), if leap >= 3 then RAINBOW else { SILVER, color, WHITE }, 9 * (leap - 1), leap * 0.45)
		ArrowFx.burst(bow, color, 20 * leap)
		-- 이 순간 성은 비어 있다. 기둥은 내 앞에 곧게 섰다가 가늘어지며 사라진다.
		column(root.Position + flat * 4, if leap >= 3 then Theme.Gold else SILVER, if leap >= 3 then 5 else 2)
	end
	Pulse.ring(if leap >= 3 then Theme.Gold else SILVER, 5, 18 * leap, 0.6)
	ArrowFx.shake(0.4 * leap)
	Sfx.fanfare(true)
	local left = ClientState.rampage()
	local sub = "지나친 성의 골드도 모두 받았습니다"
	if left > 0 then
		sub = string.format(
			if aimed(root)
				then "폭주! 앞으로 %d번은 한 방에 무너집니다"
				elseif root then "다음 성으로 가면 %d번은 한 방에 무너집니다"
				else "폭주! 새 성에서 %d번은 한 방에 무너집니다", -- 다시 태어나는 중이라 어디에 설지 모른다
			left
		)
	end
	Hud.banner(
		string.format("%d단계 뛰었다! %d. %s", leap, arrow, Formulas.arrowDef(arrow).name),
		sub,
		color:Lerp(WHITE, 0.3),
		Banner.LEAP
	)
	if leap >= 3 then
		-- 번쩍임 사이를 둔다. 휴대전화에서는 성이 다 무너진 뒤에 타오른다(한꺼번에 많이 움직이지 않게).
		task.delay(if touch() then 1.9 else 0.5, function()
			if mine == turn then
				RareFx.flames(Players.LocalPlayer, GOLD_FLAME)
			end
		end)
	end
	-- 길가의 성이면 지나친 성이 눈앞에서 차례로 무너진다. 10번 자리의 성은 서버의 차례대로 서고 무너진다.
	for n = start + 1, math.min(arrow, Config.TIERS) - 1 do
		task.delay((n - start) * FALL, function()
			if mine == turn then
				StageView.collapse(n)
				ArrowFx.shake(0.7 + 0.2 * (n - start))
				Sfx.note(NOTES[math.min(3, n - start)] * 0.5, 0.6)
			end
		end)
	end
end

local function stepShow(dt: number)
	local current = show
	if not current then
		return
	end
	local root = rootOf(Players.LocalPlayer)
	if not root then
		-- 몸이 사라졌다. 오르는 그림은 접어도 큰 글씨와 폭주의 안내는 꼭 보인다.
		close()
		finish(current.leap, current.start + current.leap, current.start, turn)
		return
	end
	current.age += dt
	local age, plan = current.age, PLANS[current.leap]
	local right, flat = view()
	local calm = ClientState.reduced()
	local middle = root.Position + flat * AHEAD + Vector3.new(0, HIGH, 0)
	if age >= plan.finish then
		local leap, start, mine = current.leap, current.start, turn
		close()
		finish(leap, start + leap, start, mine)
		return
	end
	while current.step < #plan.beats and age >= plan.beats[current.step + 1] do
		pierce(current, middle)
	end
	local step = current.step
	local since = age - (if step > 0 then plan.beats[step] else 0)
	local nextAt = plan.beats[step + 1] or plan.finish
	local spot, size = middle, 1
	if age < COME then
		-- 보스 자리에서 튀어 올라 온다.
		local t = 1 - (1 - age / COME) ^ 2
		spot = current.from:Lerp(middle, t) + Vector3.new(0, math.sin(t * math.pi) * 4, 0)
		size = 0.35 + 0.65 * t
	elseif step > 1 and since < GROW then
		-- 깨진 자리에서 튀어나온다. 조금 넘치게 커졌다가 돌아온다.
		local t = since / GROW
		size = 0.3 + 0.9 * t * (2 - t)
	elseif step > 1 and since < GROW * 2 then
		size = 1.2 - 0.2 * (since - GROW) / GROW
	end
	-- 다음을 뚫기 직전에는 떨린다. 셋째 앞에서는 더 오래, 더 세게.
	local left = nextAt - age
	local hold = if step == 2 and current.leap >= 3 then 0.8 else 0.25
	if left < hold and step < current.leap then
		local strain = 1 - left / hold
		if not calm then
			spot += right * math.sin(age * 73) * 0.28 * strain + Vector3.new(0, math.sin(age * 91) * 0.2 * strain, 0)
		end
		size *= 1 - 0.12 * strain
		if step == 2 then
			-- 두근, 두근, 두근. 점점 빨라진다.
			local beats = math.floor(strain * strain * 2 + strain * 2 + 0.01)
			if beats > current.heart then
				current.heart = beats
				Sfx.play("noteLow", 0.5 + 0.12 * beats, 0.5)
				Sfx.note(NOTES[2] * (1 + 0.06 * beats), 0.3)
			end
		end
	end
	if step == current.leap and left < DIVE then
		local t = 1 - left / DIVE
		spot = middle:Lerp(root.Position + Vector3.new(0, 1, 0), t * t)
		size = 1 - 0.85 * t
	end
	-- 긴 것은 오른쪽 위로 치켜들고, 서는 것은 세운 채 돌린다.
	local base: CFrame
	if current.body.shape.upright then
		base = CFrame.lookAt(spot, spot + flat) * CFrame.Angles(0, math.pi + (if calm then 0.4 else 0.4 + age * 1.6), 0)
	else
		local rise = 0.3 + 0.12 * step
		base = CFrame.lookAt(spot, spot + right * math.cos(rise) + Vector3.new(0, math.sin(rise), 0))
			* CFrame.Angles(0, 0, if calm then 0 else since * 2.5)
	end
	place(current.body, base, size, age)
	-- 등 뒤의 햇살. 셋째 단계에서만 가득 돈다.
	current.bright += dt
	local best = step >= 3
	local long = (if best then 30 elseif step == 2 then 11 else 8) * math.min(1, current.bright / 0.14)
	local faint = math.clamp((current.bright - (if best then 0.55 else 0.15)) / 0.4, 0, 1)
	local behind = middle + flat * 3
	-- 숨을 참는 동안 금빛이 몸통 사이로 가늘게 새어 나온다.
	local leak = if step == 2 and current.leap >= 3 and left < hold then 1 - left / hold else 0
	for index, part in current.rays do
		if touch() and (beat + index) % 2 == 0 then
			continue
		end
		local angle = (index - 0.5) / #current.rays * math.pi * 2 + (if calm then 0 else age * (if best then 0.7 else 0.3))
		local way = right * math.cos(angle) + Vector3.new(0, math.sin(angle), 0)
		local reach = long * (if index % 2 == 0 then 1 else 0.72)
		if leak > 0 then
			part.Color = Theme.Gold
			part.Size = Vector3.new(0.25 + 0.35 * leak, 3 + 9 * leak * leak, 0.1)
			part.Transparency = 0.6 - 0.35 * leak
			push(part, CFrame.fromMatrix(behind + way * (part.Size.Y / 2 + 1), way:Cross(flat).Unit, way))
			continue
		end
		part.Size = Vector3.new(if best then 1.5 else 0.8, reach, 0.1)
		part.Transparency = math.min(1, (if best then 0.45 else 0.5) + 0.5 * faint)
		push(part, CFrame.fromMatrix(behind + way * (reach / 2 + 1.5), way:Cross(flat).Unit, way))
	end
end

-- 여러 단계를 뛰었다. from 은 보스가 쓰러진 자리.
function LeapFx.play(loot: Types.Loot, from: Vector3)
	turn += 1
	falls = 0
	close()
	dropShards()
	Trophy.clear()
	local leap = if loot.leap >= 3 then 3 else 2
	local start = loot.arrow - loot.leap
	show = {
		leap = leap,
		start = start,
		from = from,
		age = 0,
		step = 0,
		body = build(start + 1, PLANS[leap].long[1], "LeapBody"),
		rays = {},
		bright = 0,
		heart = 0,
	}
	Sfx.note(0.5, 0.7) -- 낮은 음 하나, 그리고 잠깐의 고요
	if leap >= 3 then
		dim(0.45, 0.3)
	end
end

-- 지금 남아 있는 파트 수(시험용).
function LeapFx.count(): number
	local current = show
	return #shards + (if current then #current.body.parts + #current.rays else 0)
end

-- 폭주로 하나가 무너졌다. left 는 앞으로 남은 수. 무너질 때마다 음이 오른다.
function LeapFx.fall(left: number, point: Vector3)
	falls += 1
	Sfx.note(math.min(3, 0.8 + falls * 0.12), 0.5)
	ArrowFx.shake(0.3)
	ArrowFx.dust(point, 8, 4)
	ArrowFx.number(
		point + Vector3.new(0, 5, 0),
		if left > 0 then string.format("한 방! %d", left) else "마지막 한 방!",
		Theme.Gold,
		true,
		left == 0
	)
end

-- 환생 연출을 시작할 때: 걸어 둔 것을 버린다.
function LeapFx.clear()
	turn += 1
	close()
	dropColumn()
	dropShards()
	LeapFx.rest()
end

----------------------------------------------------------------------------------------------------
-- 남이 3단계를 뛰었을 때: 내 성과 옆 성 사이, 그 사람이 있는 쪽에 금빛 기둥이 서고 그 안에서 그 화살이 돈다.
-- 성벽 위는 시작 자리의 화면 밖이라 하늘에 그리면 안 보인다. 성과 성 사이는 비어 있고 보스도 성문도 가리지 않는다.

type Beacon = { pole: Part, body: Body, at: Vector3, high: number, age: number }
local beacon: Beacon? = nil

local function dropBeacon()
	local now = beacon
	beacon = nil
	if now then
		now.pole:Destroy()
		for _, part in now.body.parts do
			part:Destroy()
		end
	end
end

function LeapFx.beacon(player: Player, arrow: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local slot = Layout.zoneOf(eye.X, math.min(eye.Z, Layout.WALL_Z + Layout.ZONE_DEPTH))
	if not slot then
		return -- 성 앞이 아니면 하늘의 한 줄만 본다
	end
	dropBeacon()
	local root = rootOf(player)
	local def = Config.Stages[slot]
	local side = if root and root.Position.X < Layout.stageX(slot) - 1 then -1 else 1
	-- 앞쪽 성은 시작 자리가 가까워 성과 성 사이가 화면 밖이다. 그때는 화면 가장자리 안쪽, 탑 앞에 세운다.
	local _, startZ = Layout.startPoint(slot)
	local edge = (startZ + Layout.CAMERA_ZOOM - Layout.WALL_Z - 12) * EDGE
	local out = math.max(def.gateW / 2 + 9, math.min(def.castleW / 2 + 5, edge))
	local at = Vector3.new(Layout.stageX(slot) + side * out, 0, Layout.WALL_Z + 6)
	local pole = glow("LeapBeacon", Theme.Gold, 1, Enum.PartType.Cylinder)
	beacon = { pole = pole, body = build(arrow, 12 + def.wallH * 0.12, "LeapBeaconArrow"), at = at, high = def.wallH * 0.55, age = 0 }
	Sfx.play("noteLow")
	Sfx.note(2, 0.3)
end

local function stepBeacon(dt: number)
	local now = beacon
	if not now then
		return
	end
	now.age += dt
	local t = now.age
	if t >= BEACON_SECONDS then
		dropBeacon()
		return
	end
	local rise = math.min(1, t / 0.35)
	local fade = math.clamp((t - BEACON_SECONDS + 0.8) / 0.8, 0, 1)
	local wide = 7 * (1 - 0.9 * fade)
	now.pole.Size = Vector3.new(110 * rise, wide, wide)
	now.pole.Transparency = 0.45 + 0.55 * fade
	push(now.pole, CFrame.new(now.at + Vector3.new(0, 55 * rise, 0)) * CFrame.Angles(0, 0, math.pi / 2))
	local spin = if ClientState.reduced() then 0.6 else t * 2.2
	local base = CFrame.new(now.at + Vector3.new(0, now.high * (0.2 + 0.8 * rise), 6)) * CFrame.Angles(0, spin, 0)
	if not now.body.shape.upright then
		base *= CFrame.Angles(0.35, 0, 0)
	end
	place(now.body, base, rise * (1 - 0.9 * fade), t)
end

-- 모두 치운다.
function LeapFx.rest()
	dropBeacon()
	if shade then
		dim(0, 0.1)
	end
end

local seen: { [Player]: number } = {}
local function watch()
	for _, player in Players:GetPlayers() do
		local value = player:GetAttribute("LeapShow")
		local now = if type(value) == "number" then value else 0
		local last = seen[player]
		seen[player] = now
		if last == nil or now == last or player == Players.LocalPlayer then
			continue -- 처음 본 값은 내가 오기 전의 일이다
		end
		local leap, arrow = now % 1000 // 200, now % 1000 % 200
		if leap < 2 or not Formulas.findStage(arrow) then
			continue
		end
		RareFx.streak(if leap >= 3 then 3 else 2)
		if leap >= 3 then
			RareFx.flames(player, GOLD_FLAME)
			LeapFx.beacon(player, arrow)
		end
		if Hud.hushLeft() <= 0 then
			Hud.toast(
				string.format(
					"%s님이 %d단계를 한 번에 뛰어 %d번 화살 %s 얻었습니다!",
					player.DisplayName,
					leap,
					arrow,
					Korean.object(Formulas.arrowDef(arrow).name)
				),
				Theme.Gold
			)
		end
	end
	for player in seen do
		if not player:IsDescendantOf(Players) then
			seen[player] = nil
		end
	end
end

function LeapFx.start()
	local wait = 0
	RunService.Heartbeat:Connect(function(dt: number)
		wait -= dt
		if wait <= 0 then
			wait = CHECK
			watch()
		end
	end)
	RunService.RenderStepped:Connect(function(dt: number)
		stepShow(dt)
		stepShards(dt)
		stepColumn(dt)
		stepBeacon(dt)
		if #moving > 0 then
			Workspace:BulkMoveTo(moving, frames, Enum.BulkMoveMode.FireCFrameChanged)
			table.clear(moving)
			table.clear(frames)
		end
	end)
end

return LeapFx
