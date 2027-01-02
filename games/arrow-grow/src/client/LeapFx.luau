--!strict
-- 한 번에 여러 단계를 뛴 순간: 성이 쾅 무너진 뒤로 소리가 뚝 끊기고, 한 단계마다 몸통이 깨지고 더 큰 다음 화살이 튀어나온다.
-- 2단계를 뚫고는 아무 소리 없이 쉰다. 셋째가 있는지는 터질 때에야 안다. 그 순간 소리가 돌아오고 성이 줄줄이 무너진다.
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
local Lens = require(script.Parent:WaitForChild("Lens"))
local Pulse = require(script.Parent:WaitForChild("Pulse"))
local RareFx = require(script.Parent:WaitForChild("RareFx"))
local Rubble = require(script.Parent:WaitForChild("Rubble"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local StageView = require(script.Parent:WaitForChild("StageView"))
local Trophy = require(script.Parent:WaitForChild("Trophy"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local LeapFx = {}

-- 때(초). 서버는 BOOM 에 폭주를 시작한다(Rules.leapOver). 그때까지 2단계와 3단계는 보이는 것도 들리는 것도 똑같다.
--   첫 화살이 떠서 멈춤 → 뚫음 → 둘째 → 숨을 참음(설마…) → 둘 다 터짐. 3단계면 그때 셋째가 튀어나온다.
--   밝아지는 순간은 모두 0.5초 넘게 떨어져 있다.
local BOOM = Config.Leap.hush
local BEATS = { 0.55, 1.05, BOOM }
local LONG = { 7, 11, 17 } -- 단계마다의 몸통 길이
local SWELL = 1.4 -- 2단계로 끝나면 둘째가 터질 때 이만큼 부푼다
local RAYS = { 8, 8, 16 }
local SPARKS = 40 -- 터질 때의 조각
local HOLD = 0.6 -- 터진 뒤 들고 있는 시간
local COME = 0.32 -- 보스 자리에서 날아오는 시간
local DIVE = 0.22 -- 활로 꽂히는 시간
local GROW = 0.16 -- 깨진 자리에서 다음 화살이 튀어나와 커지는 시간
local AHEAD, HIGH = 8, 8 -- 내 앞쪽, 몸 위로. 화면 가운데의 위쪽이다
local FALL = 0.45 -- 지나친 성이 하나씩 무너지는 사이
local SECOND = 0.6 -- 휴대전화에서 10번 자리의 둘째 탑이 첫 탑보다 늦는 시간
local CROWD = 5.5 -- 터진 뒤 이만큼은 휴대전화에서 곁가지를 번갈아 옮긴다. 타오르는 불꽃까지 겹치는 동안이다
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
local SPREAD_PC, SPREAD_TOUCH = 7.5, 11 -- 단계 글을 가운데에서 좌우로 이만큼씩 벌린다. 글이 흩어져도 겹치지 않는 폭
local TALK = 3.2 -- 큰 글씨가 떠 있는 시간(Banner 의 STAY 와 FADE)
local EDGE = 1 -- 성벽 앞에서 화면 가로의 반이 거리의 1.24배(568x320)이니 그보다 조금 안쪽
local BEACON_SECONDS = 4.5 -- 남이 3단계를 뛰면 내 성 옆에 서는 빛기둥

LeapFx.SECONDS = BOOM + HOLD + DIVE

local turn = 0 -- 바뀌면 걸어 둔 차례를 버린다
local falls = 0 -- 이번 폭주에서 무너진 수
local talkEnds = -math.huge -- 이번 뛰기의 큰 글씨까지 끝나는 때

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

-- 휴대전화에서는 조각과 햇살을 반씩, 성이 무너지는 동안은 셋에 하나씩 번갈아 옮긴다.
local beat = 0
local function myTurn(index: number): boolean
	return not touch() or (beat + index) % (if DebrisPool.busy() then 3 else 2) == 0
end

local function stepShards(dt: number)
	beat += 1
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
		if not myTurn(index) then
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
	born: number,
	age: number,
	step: number, -- 지금까지 뚫은 수
	body: Body,
	rays: { Part },
	bright: number, -- 햇살이 켜진 뒤 지난 시간
	boomed: boolean,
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

-- 터질 때까지 화면의 다른 곳(화살 카드, 쏘는 화살, 폭주 게이지)이 결과를 먼저 말하지 않게 한다.
-- 내 화면의 사본에서 든 화살을 지금 뚫은 단계로, 폭주를 0으로 적어 두었다가 터질 때 돌려놓는다. 셈은 서버가 그대로 한다.
type Veil = { arrow: number, shown: number, rampage: number }
local veil: Veil? = nil

local function cover(state: Types.PublicState)
	local now, profile = veil, state.profile
	if now then
		if profile.equipped == now.arrow then
			profile.equipped = now.shown
		end
		now.rampage = math.max(now.rampage, profile.rampage)
		profile.rampage = 0
	end
end
ClientState.changed:Connect(cover) -- 화면의 다른 곳보다 먼저 이어 둔다

local function mask(arrow: number, shown: number)
	local state, last = ClientState.get(), veil
	veil = { arrow = arrow, shown = shown, rampage = if last then last.rampage else 0 }
	if state then
		if last and state.profile.equipped == last.shown then
			state.profile.equipped = arrow
		end
		cover(state)
	end
	Hud.hold(true) -- 화살 카드를 다시 적는다. 안내 글과 "다음 성으로"는 그동안 뺀다
end

local function unveil()
	local now, state = veil, ClientState.get()
	veil = nil
	Banner.hold(0)
	if not now then
		return
	end
	if state then
		local profile = state.profile
		if profile.equipped == now.shown then
			profile.equipped = now.arrow
		end
		if profile.rampage == 0 then
			profile.rampage = now.rampage
		end
	end
	Hud.hold(false)
end

local function close()
	local current = show
	show = nil
	if current then
		if not current.boomed then
			unveil()
			Sfx.free()
		end
		dropRays(current)
		for _, part in current.body.parts do
			part:Destroy()
		end
		if shade then
			dim(0, 0.2)
		end
	end
end

-- 쉬는 동안 나는 음. 다른 가락은 모두 막혀 있다(Sfx.duck).
local function beep(ratio: number, volume: number)
	Sfx.note(ratio, volume, true)
end

local function light(current: Show, step: number, color: Color3)
	dropRays(current)
	for index = 1, if touch() then RAYS[step] // 4 * 3 else RAYS[step] do
		local tint = if step < 3
			then color
			elseif current.leap >= 3 then RAINBOW[(index - 1) % #RAINBOW + 1]:Lerp(Theme.Gold, 0.45)
			else SILVER
		current.rays[index] = glow("LeapRay", tint, 1)
	end
	current.bright = 0
end

-- 한 단계를 뚫었다: 들고 있던 것이 깨지고 다음 것이 튀어나온다.
local function pierce(current: Show, middle: Vector3)
	current.step += 1
	local step = current.step
	local n = current.start + step
	local color = if step >= 3 then Theme.Gold else Ui.arrowColor(n):Lerp(WHITE, 0.3)
	if step > 1 then
		smash(current.body, middle, if step >= 3 then 1.6 else 1)
		current.body = build(n, LONG[step], "LeapBody")
	end
	-- 글은 왼쪽, 오른쪽, 왼쪽으로 오가며 오른다. 앞의 글이 사라지기 전이라도 겹치지 않고, 가운데의 몸통이 보인다.
	local right = view()
	local side = if step == 2 then 1 else -1
	ArrowFx.number(
		middle + right * side * (if touch() then SPREAD_TOUCH else SPREAD_PC) + Vector3.new(0, 1 + (if touch() then 1.2 else 2) * step, 0),
		string.format("%d단계!", step),
		color:Lerp(WHITE, 0.35),
		true,
		true
	)
	if step >= 3 then
		return -- 나머지는 2단계와 함께 터진다(boom)
	end
	light(current, step, color)
	sparkle(middle, { color, WHITE, Ui.arrowColor(n) }, 6 + 5 * step, 0.7 + 0.15 * step)
	ArrowFx.burst(middle, color, 14 * step)
	ArrowFx.shake(0.2 * step)
	Pulse.ring(color, 4, 8 + 7 * step, 0.45)
	beep(NOTES[step], 0.55 + 0.12 * step)
	if step == 2 then
		dim(1, 0.35) -- 설마…
		if veil then
			mask(veil.arrow, n)
		end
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

-- 터질 때 내 앞에 솟는 빛기둥.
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

-- 발밑의 폐허가 한 번 더 솟구친다. 길가에서는 지나친 성이 화면 가장자리라, 눈앞에서도 터져야 한다.
-- big 이면 지나친 성도 없다: 이것 하나로 더 크게 터진다.
local function erupt(slot: number, big: boolean)
	local def, look = Config.Stages[slot], Theme.Stages[slot]
	local x = Layout.stageX(slot)
	for side = -1, 1 do
		ArrowFx.dust(Vector3.new(x + side * def.castleW * 0.3, 6, Layout.WALL_Z + 6), 14, if big then 18 else 12)
	end
	if ClientState.reduced() then
		return
	end
	local count = if touch() then (if big then 10 else 6) else (if big then 26 else 16)
	local more = if big then 1.7 else 1
	for index = 1, count do
		local across = (index - 0.5) / count * 2 - 1
		local long = (3.5 + math.random() * 3.5) * more
		DebrisPool.spawn(
			CFrame.new(x + across * def.castleW * 0.4, 4 + math.random() * 5, Layout.WALL_Z + 5),
			Vector3.new(long, long * 0.7, long * 0.8),
			if index % 3 == 0 then look.trim elseif big and index % 3 == 1 then look.accent else look.wall,
			Enum.Material.SmoothPlastic,
			Vector3.new(across * 26 * more, (55 + math.random() * 25) * (if big then 2.3 else 1), math.random() * 10)
		)
	end
end

-- 터지는 순간 눈앞에서 무너지는 것. 길가의 성이면 발밑의 폐허가 솟구치고 지나친 성이 차례로 무너진다.
-- 9번에서는 지나친 성이 없고 10번 자리는 화면 밖이다: 발밑이 두 번, 더 크게 솟구친다.
-- 10번 자리에는 지나친 성이 없다: 막 선 새 성의 두 탑이 함께 넘어간다. 피해는 없고, 그 성은 서버의 차례대로 무너진다.
local function crumble(start: number, arrow: number, mine: number)
	local last = math.min(arrow, Config.TIERS) - 1
	for n = start + 1, last do
		local function run()
			if mine == turn then
				StageView.collapse(n)
				ArrowFx.shake(0.7 + 0.2 * (n - start))
				Sfx.note(NOTES[math.min(3, n - start)] * 0.5, 0.6)
			end
		end
		if n == start + 1 then
			run()
		else
			task.delay((n - start - 1) * FALL, run)
		end
	end
	if start < Config.TIERS then
		local alone = last <= start
		erupt(start, alone)
		if alone then
			Sfx.play("collapse")
			task.delay(FALL, function()
				if mine == turn then
					erupt(start, true)
					ArrowFx.shake(0.9)
					Sfx.note(NOTES[2] * 0.5, 0.6)
				end
			end)
		end
		return
	end
	local slot = Config.TIERS
	local def = Config.Stages[slot]
	for _, side in { -1, 1 } do
		local function fell()
			if mine ~= turn then
				return
			end
			if not ClientState.reduced() then
				Rubble.topple(slot, side)
			end
			ArrowFx.dust(
				Vector3.new(Layout.stageX(slot) + side * (def.castleW - def.towerW) / 2, def.wallH * 0.5, Layout.WALL_Z + 5),
				16,
				def.towerW * 0.4
			)
		end
		-- 휴대전화에서는 첫 탑이 다 기운 뒤에 둘째가 넘어간다: 하나, 둘. 한꺼번에 옮기는 것도 반이 된다.
		if side > 0 and touch() then
			task.delay(SECOND, fell)
		else
			fell()
		end
	end
	Sfx.play("collapse")
end

-- 쉼이 끝났다. 2단계도 3단계도 똑같이 터진다.
local function boom(current: Show, middle: Vector3)
	current.boomed = true
	Rubble.crowd(CROWD)
	local leap, start, mine = current.leap, current.start, turn
	local arrow = start + leap
	local best = leap >= 3
	local root = rootOf(Players.LocalPlayer)
	local color = Ui.arrowColor(arrow)
	local glint = if best then Theme.Gold else SILVER
	unveil()
	Sfx.free()
	dim(0, 0.12)
	if best then
		pierce(current, middle)
	end
	light(current, 3, glint)
	sparkle(middle, if best then RAINBOW else { SILVER, color, WHITE }, if touch() then SPARKS * 0.7 // 1 else SPARKS, 1.5)
	ArrowFx.burst(middle, glint, 60)
	if root then
		local _, flat = view()
		ArrowFx.burst(root.Position + Vector3.new(0, 1, 0), color, 40)
		column(root.Position + flat * 4, glint, 5)
	end
	Pulse.ring(glint, 5, 50, 0.7)
	ArrowFx.shake(1.2)
	Lens.pull(true)
	Sfx.play("giantBurst", 0.62, 0.9)
	Sfx.fanfare(true)
	crumble(start, arrow, mine)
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
	if best then
		-- 번쩍임 사이를 둔다. 휴대전화에서는 성이 다 무너진 뒤에 타오른다(한꺼번에 많이 움직이지 않게).
		task.delay(HOLD + DIVE + (if touch() then 1.1 else 0), function()
			if mine == turn then
				RareFx.flames(Players.LocalPlayer, GOLD_FLAME)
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
		if not current.boomed then
			boom(current, current.from)
		end
		close()
		return
	end
	current.age = os.clock() - current.born -- 서버의 쉼과 어긋나지 않게 프레임이 아니라 시계로 센다
	local age = current.age
	local right, flat = view()
	local calm = ClientState.reduced()
	local middle = root.Position + flat * AHEAD + Vector3.new(0, HIGH, 0)
	if age >= LeapFx.SECONDS then
		ArrowFx.burst(root.Position + Vector3.new(0, 1, 0), Ui.arrowColor(current.start + current.leap), 30)
		Sfx.note(2, 0.45)
		close()
		return
	end
	while current.step < 2 and age >= BEATS[current.step + 1] do
		pierce(current, middle)
	end
	if not current.boomed and age >= BOOM then
		boom(current, middle)
	end
	local step = current.step
	local lit = current.boomed
	local since = age - (if lit then BOOM elseif step > 0 then BEATS[step] else 0)
	local spot, size = middle, if lit and step < 3 then SWELL else 1
	if age < COME then
		-- 보스 자리에서 튀어 올라 온다.
		local t = 1 - (1 - age / COME) ^ 2
		spot = current.from:Lerp(middle, t) + Vector3.new(0, math.sin(t * math.pi) * 4, 0)
		size = 0.35 + 0.65 * t
	elseif step > 1 and since < GROW * 2 then
		-- 깨진 자리에서 튀어나온다. 조금 넘치게 커졌다가 돌아온다. 2단계로 끝나면 들고 있던 것이 부푼다.
		local t = since / GROW
		local from = if lit and step < 3 then 1 else 0.3
		size = if t < 1 then from + (size * 1.2 - from) * t * (2 - t) else size * (1.2 - 0.2 * (t - 1))
	end
	-- 뚫기 직전에는 떨린다. 둘째 뒤의 쉼에서는 더 오래, 더 세게.
	local hold = if step == 2 then BOOM - BEATS[2] else 0.25
	local left = (BEATS[step + 1] or BOOM) - age
	local strain = if not lit and left < hold then 1 - left / hold else 0
	if strain > 0 then
		if not calm then
			spot += right * math.sin(age * 73) * 0.28 * strain + Vector3.new(0, math.sin(age * 91) * 0.2 * strain, 0)
		end
		size *= 1 - 0.12 * strain
	end
	local dive = 1 - (LeapFx.SECONDS - age) / DIVE
	if dive > 0 then
		spot = middle:Lerp(root.Position + Vector3.new(0, 1, 0), dive * dive)
		size *= 1 - 0.85 * dive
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
	-- 등 뒤의 햇살. 터진 뒤에만 가득 돈다.
	current.bright += dt
	local best = lit
	local long = (if best then 30 elseif step == 2 then 11 else 8) * math.min(1, current.bright / 0.14)
	local faint = math.clamp((current.bright - (if best then 0.55 else 0.15)) / 0.4, 0, 1)
	local behind = middle + flat * 3
	-- 숨을 참는 동안 금빛이 몸통 사이로 가늘게 새어 나온다.
	local leak = if step == 2 then strain else 0
	for index, part in current.rays do
		if not myTurn(index) then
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
		born = os.clock(),
		age = 0,
		step = 0,
		body = build(start + 1, LONG[1], "LeapBody"),
		rays = {},
		bright = 0,
		boomed = false,
	}
	talkEnds = os.clock() + BOOM + TALK
	Banner.hold(BOOM + 1) -- 터질 때 푼다(unveil). 그사이 온 큰 글씨는 그 뒤에 나온다
	mask(loot.arrow, start + 1)
	dim(0.45, 0.3)
	Sfx.duck(BOOM)
	beep(0.5, 0.7) -- 낮은 음 하나, 그리고 고요. 성이 무너지는 소리는 바로 앞에 났다(LootFx)
end

-- 뛰기의 큰 글씨까지 끝나려면 남은 초. 다른 축하(열린 길, 빛의 단계, 별난 화살)는 그 뒤로 미룬다.
function LeapFx.left(): number
	return math.max(0, talkEnds - os.clock())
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
	local lift = 5
	local camera = Workspace.CurrentCamera
	if camera and not touch() and os.clock() < talkEnds then
		-- 큰 글씨가 떠 있는 동안에는 그 아래, 보스의 발치에 적는다. 다 떠올라도 화면 가운데를 넘지 않는다.
		lift = math.min(lift, -6 - camera.CFrame:PointToObjectSpace(point).Y)
		lift = math.max(lift, 1 - point.Y)
	end
	ArrowFx.number(
		point + Vector3.new(0, lift, 0),
		if left > 0 then string.format("한 방! %d", left) else "마지막 한 방!",
		Theme.Gold,
		true,
		left == 0
	)
end

-- 환생 연출을 시작할 때: 걸어 둔 것을 버린다.
function LeapFx.clear()
	turn += 1
	talkEnds = -math.huge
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
