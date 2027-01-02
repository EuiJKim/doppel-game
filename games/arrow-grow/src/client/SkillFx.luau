--!strict
-- 스킬의 큰 칸이 바꾸는 모습과, 폭풍이 차는 것을 보여 주는 먹구름.
--   먹구름: 맞힐수록 내 머리 위에 커지고, 반을 넘으면 화살촉이 하나씩 삐져나온다. 다 차면 그 화살이 쏟아진다.
--   분신(연사), 늘 따라다니는 구름과 번개(폭풍), 네 잎 클로버(행운). 서버가 붙인 SkillLook 을 보고 남의 것도 그린다.
--   한 번씩 터지는 것: 쌍둥이 한 방, 옆 성까지, 황금 쌍둥이, 보물 비(아래쪽의 "한 번씩 터지는 것").
-- 그림일 뿐이다. 피해는 서버가 그대로 센다. 보스를 가리지 않게 구름은 머리 옆으로 비켜 뜬다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Layout = require(Shared:WaitForChild("Layout"))
local Rules = require(Shared:WaitForChild("Rules"))
local Skills = require(Shared:WaitForChild("Skills"))
local Theme = require(Shared:WaitForChild("Theme"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Rubble = require(script.Parent:WaitForChild("Rubble"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local SkillFx = {}

SkillFx.OTHERS = { desktop = 4, touch = 2 } -- 나 말고 몇 사람까지 그리는가
SkillFx.PARTS = 40 -- 한 사람에게 더하는 파트의 한도: 분신 셋 21, 구름 5와 얼굴 3과 화살촉 6, 클로버 5
local RANGE = 110
local CHECK = 0.3
local FIRE, STORM, LUCK = 1, 2, 4 -- Config.Skills 의 차례

local GHOST = Color3.fromRGB(150, 220, 255)
local PALE, DARK, RAGE = Color3.fromRGB(226, 234, 246), Color3.fromRGB(58, 64, 104), Color3.fromRGB(118, 48, 176) -- 빈 구름, 다 찬 구름, 폭풍이 부른 폭풍
local LEAF = Color3.fromRGB(70, 200, 96)
local HIDDEN = CFrame.new(0, -80, 0)
local CLONES = { Vector3.new(-4.6, 0, 1.2), Vector3.new(4.6, 0, 1.2), Vector3.new(-8.6, 0, 2.6) }
-- 나와 같은 자세로 활을 든 빛의 몸. 활은 위아래 두 조각이 벌어진 꼴이다.
local BODY = {
	{ size = Vector3.new(1.7, 1.9, 0.8), at = CFrame.new(0, 0, 0), clear = 0.5 },
	{ size = Vector3.new(1.25, 1.25, 1.25), at = CFrame.new(0, 1.65, 0), clear = 0.3 },
	{ size = Vector3.new(0.75, 1.9, 0.8), at = CFrame.new(-0.46, -1.95, 0), clear = 0.6 },
	{ size = Vector3.new(0.75, 1.9, 0.8), at = CFrame.new(0.46, -1.95, 0), clear = 0.6 },
	{ size = Vector3.new(0.65, 0.65, 2), at = CFrame.new(1.2, 0.55, -0.9), clear = 0.5 },
	{ size = Vector3.new(0.22, 2.3, 0.3), at = CFrame.new(1.2, 1.55, -1.75) * CFrame.Angles(0.35, 0, 0), clear = 0 },
	{ size = Vector3.new(0.22, 2.3, 0.3), at = CFrame.new(1.2, -0.45, -1.75) * CFrame.Angles(-0.35, 0, 0), clear = 0 },
}
local MUZZLE = Vector3.new(1.2, 0.55, -2.2)
local PUFFS = {
	{ size = 3, at = Vector3.new(0, 0, 0) },
	{ size = 2.2, at = Vector3.new(-1.9, -0.3, 0.2) },
	{ size = 2.3, at = Vector3.new(1.9, -0.35, 0) },
	{ size = 2, at = Vector3.new(-0.9, 1, 0.3) },
	{ size = 1.7, at = Vector3.new(0.9, 0.9, 0.3) },
}
-- 구름 친구의 얼굴(카메라 쪽): 두 눈과 입
local FACE = {
	{ size = Vector3.new(0.34, 0.55, 0.3), at = Vector3.new(-0.55, 0.15, 1.5) },
	{ size = Vector3.new(0.34, 0.55, 0.3), at = Vector3.new(0.55, 0.15, 1.5) },
	{ size = Vector3.new(0.7, 0.24, 0.3), at = Vector3.new(0, -0.45, 1.5) },
}
local TIPS = 6
-- 구름이 뜨는 자리(카메라에서 본 오른쪽, 위). 시작 자리에서 성문의 오른쪽 기둥보다 바깥이라 보스도 성문도 안 가린다.
local ASIDE, ABOVE = 7.4, 6.1
local POUR_GAP = 0.12 -- 폭풍 동안 구름에서 화살이 나오는 사이

type Kit = {
	look: number,
	clones: { { Part } },
	puffs: { Part },
	tips: { Part },
	leaves: { Part },
	face: { Part },
	size: number, -- 지금 그려진 구름의 크기(0~1). 천천히 따라간다
	hue: number, -- 지금 그려진 구름의 짙기(0~1, 폭풍이 부른 폭풍이면 2)
	recoil: number, -- 분신이 쏜 뒤의 되튐(0~1)
	lead: number, -- 다음에 먼저 쏠 분신. 몫이 모자라도 돌아가며 쏜다
	stale: number, -- 분신을 더 옮겨야 하는 프레임 수
	stood: CFrame?, -- 마지막으로 그린 자리. 서 있으면 다시 옮기지 않는다
	hung: Vector3?,
}

local kits: { [Player]: Kit } = {}
local folder: Folder
local clock = 0
local timer = 0
local moving: { BasePart } = {}
local frames: { CFrame } = {}
local target: Vector3? = nil -- 마지막으로 쏜 자리(번개가 친다)
local held, tail = 1, "default" -- 마지막으로 쏜 화살
local raging = false -- 폭풍이 폭풍을 불렀다
local pourWait = 0
local tick = 0

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function push(part: BasePart, frame: CFrame)
	table.insert(moving, part)
	table.insert(frames, frame)
end

local function make(name: string, color: Color3, material: Enum.Material, clear: number, size: Vector3, round: boolean?): Part
	local part = DebrisPool.newPart(name)
	part.Color = color
	part.Material = material
	part.Transparency = clear
	part.Size = size
	if round then
		part.Shape = Enum.PartType.Ball
	end
	part.CFrame = HIDDEN
	part.Parent = folder
	return part
end

local function drop(player: Player)
	local kit = kits[player]
	if not kit then
		return
	end
	kits[player] = nil
	for _, body in kit.clones do
		for _, part in body do
			part:Destroy()
		end
	end
	for _, list in { kit.puffs, kit.tips, kit.leaves, kit.face } do
		for _, part in list do
			part:Destroy()
		end
	end
end

-- 그 사람의 분신 수: 큰 칸 "분신"에 하나, "분신 셋"에 셋.
function SkillFx.clones(look: any): number
	local big = Skills.bigIn(look, FIRE)
	return if big >= 3 then 3 elseif big >= 2 then 1 else 0
end

local function dress(player: Player, look: number, cloud: boolean)
	drop(player)
	local kit: Kit = {
		look = look,
		clones = {},
		puffs = {},
		tips = {},
		leaves = {},
		face = {},
		size = 0,
		hue = 0,
		recoil = 0,
		lead = 1,
		stale = 4,
		stood = nil,
		hung = nil,
	}
	for index = 1, SkillFx.clones(look) do
		local body: { Part } = {}
		for n, piece in BODY do
			body[n] = make("Clone", GHOST, Enum.Material.Neon, piece.clear, piece.size, n == 2)
		end
		kit.clones[index] = body
	end
	if cloud then
		for n, puff in PUFFS do
			kit.puffs[n] = make("StormCloud", PALE, Enum.Material.SmoothPlastic, 0.08, Vector3.one * puff.size, true)
		end
		if Skills.bigIn(look, STORM) >= 2 then
			for n, piece in FACE do
				kit.face[n] = make("CloudFace", Color3.fromRGB(24, 26, 44), Enum.Material.SmoothPlastic, 0, piece.size, n < 3)
				kit.face[n].Shape = Enum.PartType.Block
			end
		end
		if player == Players.LocalPlayer then
			for n = 1, TIPS do
				kit.tips[n] = make("CloudTip", Theme.Ui.accent, Enum.Material.Neon, 0, Vector3.new(0.34, 1.5, 0.34))
			end
		end
	end
	if Skills.bigIn(look, LUCK) >= 2 then
		for n = 1, 4 do
			kit.leaves[n] = make("Clover", LEAF, Enum.Material.Neon, 0.1, Vector3.one * 0.5, true)
		end
		kit.leaves[5] = make("CloverStem", LEAF, Enum.Material.SmoothPlastic, 0, Vector3.new(0.1, 0.7, 0.1))
	end
	kits[player] = kit
	if player == Players.LocalPlayer then
		ArrowFx.clones = #kit.clones
	end
end

local function lookOf(player: Player): number
	local state = ClientState.get()
	if player == Players.LocalPlayer and state then
		return Skills.look(state.profile)
	end
	local value = player:GetAttribute("SkillLook")
	return if type(value) == "number" then value else 0
end

-- 누구를 그릴지 고르고, 스킬이 바뀐 사람은 다시 입힌다.
local function choose()
	local me = Players.LocalPlayer
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	local near: { { player: Player, away: number } } = {}
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root and player ~= me and lookOf(player) > 0 then
			local away = (root.Position - eye).Magnitude
			if away < RANGE then
				table.insert(near, { player = player, away = away })
			end
		end
	end
	table.sort(near, function(a, b): boolean
		return a.away < b.away
	end)
	local wanted: { [Player]: boolean } = {}
	if rootOf(me) then
		wanted[me] = true
	end
	for index = 1, math.min(#near, if InputMode.get() == "touch" then SkillFx.OTHERS.touch else SkillFx.OTHERS.desktop) do
		wanted[near[index].player] = true
	end
	for player in kits do
		if not wanted[player] then
			drop(player)
		end
	end
	local state = ClientState.get()
	for player in wanted do
		local look = lookOf(player)
		local kit = kits[player]
		local cloud = if player == me then state ~= nil and Rules.stormUnlocked(state.profile) else Skills.bigIn(look, STORM) >= 2
		if not kit or kit.look ~= look or (#kit.puffs > 0) ~= cloud then
			dress(player, look, cloud)
		end
	end
end

local function placeCloud(player: Player, kit: Kit, root: BasePart, right: Vector3, dt: number)
	local friend = Skills.bigIn(kit.look, STORM) >= 2
	local mine = player == Players.LocalPlayer
	local calm = ClientState.reduced()
	local goal, tips, dark, tense = 0, 0, 0, 0
	local raining = false
	if mine then
		local charge, left = ClientState.storm()
		if left > 0 or ClientState.finaleReady() then
			goal, dark, raining = 1.25, 1, left > 0 -- 쏟아지는 동안에는 가장 크다
		else
			goal = if charge < 0.04 then 0 else 0.4 + 0.65 * charge
			dark = charge
			tips = math.clamp(math.ceil((charge - 0.5) / 0.5 * TIPS), 0, TIPS)
			tense = math.clamp((charge - 0.85) / 0.15, 0, 1) -- 곧 쏟아진다: 부르르 떨고 화살이 길게 삐져나온다
		end
		if raging then
			goal, dark = 1.5, 2
		end
	else
		local storm = player:GetAttribute("ArrowStorm") == true
		goal, dark = if storm then 1.1 else 0.7, if storm then 1 else 0.3
	end
	if friend then
		goal = math.max(goal, 0.6)
	end
	local quiet = math.abs(goal - kit.size) < 0.01 and math.abs(dark - kit.hue) < 0.02
	kit.size += (goal - kit.size) * math.min(1, dt * 6)
	kit.hue += (dark - kit.hue) * math.min(1, dt * 5)
	local size = kit.size
	-- 휴대전화에서는 둥실거리지 않는다. 달라진 것이 없으면 옮기지 않는다.
	local still = calm or InputMode.get() == "touch"
	local sway = if still then 0 else math.sin(clock * 1.6) * 0.25
	local shake = if calm then 0 else math.sin(clock * 47) * 0.14 * tense
	local at = root.Position + right * (ASIDE + shake) + Vector3.new(0, ABOVE + sway, 0)
	if raining and mine and target then
		pourWait -= dt
		if pourWait <= 0 then
			pourWait = POUR_GAP
			local from = at + right * ((math.random() - 0.5) * 3.4 * size) - Vector3.new(0, 1.3 * size, 0)
			ArrowFx.side(from, target, held, tail, 0.28, true)
		end
	end
	if quiet and kit.hung and (kit.hung - at).Magnitude < 0.01 then
		return
	end
	kit.hung = at
	local color = if kit.hue <= 1 then PALE:Lerp(DARK, kit.hue) else DARK:Lerp(RAGE, kit.hue - 1)
	local back = right:Cross(Vector3.yAxis) -- 카메라 쪽
	local hidden = size < 0.1
	for n, puff in PUFFS do
		local part = kit.puffs[n]
		if hidden then
			push(part, HIDDEN)
		else
			part.Size = Vector3.one * puff.size * size
			part.Color = if n > 3 then color:Lerp(Color3.new(1, 1, 1), 0.12) else color
			push(part, CFrame.new(at + (right * puff.at.X + Vector3.new(0, puff.at.Y, 0) + back * puff.at.Z) * size))
		end
	end
	for n, piece in FACE do
		local part = kit.face[n]
		if part then
			part.Size = piece.size * size
			part.Color = if kit.hue > 0.6 then Theme.Ui.accent else Color3.fromRGB(24, 26, 44)
			push(
				part,
				CFrame.fromMatrix(
					at + (right * piece.at.X + Vector3.new(0, piece.at.Y, 0) + back * piece.at.Z) * size,
					right,
					Vector3.yAxis
				)
			)
		end
	end
	for n, tip in kit.tips do
		if n > tips then
			push(tip, HIDDEN)
		else
			local x = ((n - 0.5) / TIPS * 2 - 1) * 2.3 * size
			local long = 1.1 + 0.9 * tense + (if n % 2 == 0 then 0.3 else 0)
			tip.Size = Vector3.new(0.34, long, 0.34)
			push(tip, CFrame.new(at + right * x - Vector3.new(0, 0.95 * size + long / 2, 0)))
		end
	end
end

local function place(player: Player, kit: Kit, root: BasePart, right: Vector3, dt: number)
	local still = ClientState.reduced() or InputMode.get() == "touch"
	local stood = kit.stood
	local moved = not stood or (stood.Position - root.Position).Magnitude > 0.01 or stood.LookVector:Dot(root.CFrame.LookVector) < 0.9999
	if moved then
		kit.stood = root.CFrame
	end
	-- 휴대전화에서는 분신과 구름을 네 프레임에 나누어 하나씩 옮긴다.
	local phone = InputMode.get() == "touch"
	if moved then
		kit.stale = 4 -- 네 프레임 동안 하나씩 따라온다
	end
	if #kit.clones > 0 and (kit.stale > 0 or not still) then
		kit.stale -= 1
		kit.recoil = math.max(0, kit.recoil - dt * 7)
		for index, body in kit.clones do
			if phone and tick % 4 ~= index then
				continue
			end
			-- 저마다 조금 어긋나게 떠 있고, 쏠 때마다 뒤로 튄다.
			local float = if still then 0 else math.sin(clock * 2.4 + index * 2) * 0.16 + 0.16
			local base = root.CFrame * CFrame.new(CLONES[index] + Vector3.new(0, float, if still then 0 else kit.recoil * 0.55))
			for n, piece in BODY do
				push(body[n], base * piece.at)
			end
		end
	end
	if #kit.puffs > 0 and (not phone or tick % 4 == 0) then
		placeCloud(player, kit, root, right, if phone then dt * 4 else dt)
	end
	if #kit.leaves > 0 and (moved or not still) then
		local sway = if still then 0 else clock * 1.2
		local at = CFrame.new(root.Position - right * 2.4 + Vector3.new(0, 3.2, 0)) * CFrame.Angles(0, sway, 0)
		for n = 1, 4 do
			local angle = (n - 0.5) * math.pi / 2
			push(kit.leaves[n], at * CFrame.new(math.cos(angle) * 0.34, math.sin(angle) * 0.34, 0))
		end
		push(kit.leaves[5], at * CFrame.new(0.08, -0.65, 0))
	end
end

----------------------------------------------------------------------------------------------------
-- 번개: 폭풍 동안 쏘는 자리에 내리친다. 1초에 한 번이라 번쩍임의 한도 안이다.

local BOLT_GAP, BOLT_SECONDS = 1, 0.2
local SOFT, SOFT_SECONDS = 0.5, 0.4 -- 번쩍임을 껐으면 흐리게 나와 천천히 사라진다
local JOINTS, TWIGS = 5, 2 -- 줄기와 곁가지
local bolts: { Part } = {}
local boltAge = math.huge
local boltWait = 0

local function stroke(part: Part, from: Vector3, to: Vector3, wide: number)
	part.Size = Vector3.new(wide, wide, (to - from).Magnitude + wide * 0.5)
	part.CFrame = CFrame.lookAt((from + to) / 2, to)
end

local function strike(at: Vector3, tall: number)
	if #bolts == 0 then
		for index = 1, JOINTS + TWIGS do
			bolts[index] = make("Lightning", Theme.Ui.accent:Lerp(Color3.new(1, 1, 1), 0.5), Enum.Material.Neon, 0, Vector3.one)
		end
	end
	boltAge = 0
	for _, part in bolts do
		part.Transparency = if ClientState.reduced() then SOFT else 0
	end
	local from = at + Vector3.new((math.random() - 0.5) * 16, tall, 6)
	for index = 1, JOINTS do
		local share = 1 - index / JOINTS
		local to = at
			+ Vector3.new(0, tall * share, 6 * share)
			+ (if index < JOINTS then Vector3.new((math.random() - 0.5) * 11, 0, 0) else Vector3.zero)
		stroke(bolts[index], from, to, 0.5 + 0.6 * share)
		if index >= 2 and index < 2 + TWIGS then
			local way = if index % 2 == 0 then 1 else -1
			stroke(bolts[JOINTS + index - 1], to, to + Vector3.new(way * (6 + math.random() * 4), -tall * 0.16, 1), 0.35)
		end
		from = to
	end
	ArrowFx.burst(at, Theme.Ui.accent, 18)
	ArrowFx.dust(at, 4, 4)
end

local function stepBolt(dt: number)
	local calm = ClientState.reduced()
	local life = if calm then SOFT_SECONDS else BOLT_SECONDS
	if #bolts > 0 and boltAge < SOFT_SECONDS then
		boltAge += dt
		for _, part in bolts do
			if boltAge >= life then
				part.CFrame = HIDDEN
			elseif calm then
				part.Transparency = SOFT + (1 - SOFT) * boltAge / life
			end
		end
	end
	local _, left = ClientState.storm()
	local state = ClientState.get()
	local at = target
	if left <= 0 or not state or not at or Skills.big(state.profile, "storm") < 1 then
		boltWait = 0.3
		return
	end
	boltWait -= dt
	if boltWait <= 0 then
		boltWait = if ClientState.reduced() then BOLT_GAP * 2 else BOLT_GAP
		strike(at, 46)
	end
end

----------------------------------------------------------------------------------------------------

-- 내가(또는 남이) 한 발을 쐈다: 분신도 같은 곳을 쏜다.
function SkillFx.shot(player: Player, to: Vector3, tier: number, skinId: string, seconds: number)
	if player == Players.LocalPlayer then
		target, held, tail = to, tier, skinId
	end
	local kit, root = kits[player], rootOf(player)
	if not kit or not root then
		return
	end
	kit.recoil = 1
	local first, count = kit.lead, #kit.clones
	for step = 0, count - 1 do
		local index = (first - 1 + step) % count + 1
		local from = (root.CFrame * CFrame.new(CLONES[index] + MUZZLE)).Position
		if not ArrowFx.side(from, to, tier, skinId, seconds, player == Players.LocalPlayer, true) then
			break
		end
		kit.lead = index % count + 1
	end
end

-- 지금 그리는 파트 수(시험용).
function SkillFx.count(player: Player): number
	local kit = kits[player]
	if not kit then
		return 0
	end
	return #kit.clones * #BODY + #kit.puffs + #kit.tips + #kit.leaves + #kit.face
end

-- 지금 내 구름의 크기와 삐져나온 화살촉 수(시험용).
function SkillFx.cloud(): (number, number)
	local kit = kits[Players.LocalPlayer]
	local tips = 0
	if kit then
		for _, tip in kit.tips do
			tips += if tip.Position.Y > 0 then 1 else 0
		end
	end
	return if kit then kit.size else 0, tips
end

-- 폭풍이 폭풍을 불렀다: 구름이 보랏빛으로 부풀고 번개를 맞는다. 다음 폭풍이 끝나면 돌아온다.
function SkillFx.rage(on: boolean)
	if on and not raging then
		local kit, root = kits[Players.LocalPlayer], rootOf(Players.LocalPlayer)
		if kit and kit.hung and root then
			strike(kit.hung + Vector3.new(0, 1, 0), 16)
		end
	end
	raging = on
end

----------------------------------------------------------------------------------------------------
-- 한 번씩 터지는 것. 파트를 만들어 몇 초 움직이고 모두 지운다.

type Act = { parts: { Part }, age: number, life: number, step: (number, number) -> () }
local acts: { Act } = {}
local COIN = Enum.PartType.Cylinder

local function act(parts: { Part }, life: number, step: (number, number) -> ())
	table.insert(acts, { parts = parts, age = 0, life = life, step = step })
end

local function dropAct(index: number)
	for _, part in acts[index].parts do
		part:Destroy()
	end
	acts[index] = acts[#acts]
	table.remove(acts)
end

local function stepActs(dt: number)
	for index = #acts, 1, -1 do
		local one = acts[index]
		one.age += dt
		if one.age >= one.life then
			dropAct(index)
		else
			one.step(one.age, dt)
		end
	end
end

local twin = false -- 쌍둥이 한 방의 첫째가 닿았고 둘째를 기다린다

-- 모두 치운다(환생 연출을 시작할 때).
function SkillFx.clear()
	raging = false
	twin = false
	for index = #acts, 1, -1 do
		dropAct(index)
	end
end

-- 지금 움직이는 것의 파트 수(시험용).
function SkillFx.acting(): number
	local count = 0
	for _, one in acts do
		count += #one.parts
	end
	return count
end

-- 성문의 바깥쪽에서 비어 있는 자리. 보스도 성문도 가리지 않는다. side 는 -1(왼쪽), 1(오른쪽).
local function beside(stage: number, side: number, out: number): Vector3
	local slot = Layout.slot(stage)
	return Vector3.new(Layout.stageX(slot) + side * (Config.Stages[slot].gateW / 2 + out), 0, Layout.WALL_Z + 9)
end

-- 큰 한 방이 닿았다. again 이면 쌍둥이의 첫째: 닿은 자리에서 금빛 살이 하늘로 되솟아 둘째를 부른다. 둘째는 땅을 가르는 고리로 끝난다.
local SPOKES = 10
function SkillFx.finale(point: Vector3, again: boolean)
	local second = twin and not again
	twin = again
	if (not again and not second) or ClientState.reduced() then
		if second then
			ArrowFx.number(point + Vector3.new(0, 8, 0), "두 번째!", Theme.Gold, true, true)
		end
		return
	end
	local parts: { Part } = {}
	local count = if InputMode.get() == "touch" then 6 else SPOKES
	for index = 1, count do
		parts[index] = make("TwinSpoke", Theme.Gold, Enum.Material.Neon, 0.2, Vector3.new(0.7, 4, 0.7))
	end
	if again then
		ArrowFx.number(point + Vector3.new(0, 8, 0), "한 번 더!", Theme.Gold, true, true)
		Sfx.note(1.5, 0.6)
		act(parts, 0.45, function(age)
			local t = age / 0.45
			for index, part in parts do
				local angle = index / count * math.pi * 2
				local wide = 9 * (1 - t) + 2
				part.Size = Vector3.new(0.7, 4 + 12 * t, 0.7) * (1 - t * 0.5)
				push(part, CFrame.new(point + Vector3.new(math.cos(angle) * wide, 2 + 22 * t * t, math.sin(angle) * wide * 0.5 + 3)))
			end
		end)
	else
		-- 둘째가 첫째보다 작은 피해여도 끝은 더 시원하게: 살이 부채처럼 퍼진다.
		ArrowFx.number(point + Vector3.new(0, 8, 0), "두 번째!", Theme.Gold, true, true)
		ArrowFx.shake(1)
		Sfx.note(2, 0.6)
		act(parts, 0.5, function(age)
			local t = age / 0.5
			local open = 1 - (1 - t) ^ 3
			for index, part in parts do
				local angle = (index - 0.5) / count * math.pi * 2
				local way = Vector3.new(math.cos(angle), math.sin(angle), 0)
				part.Size = Vector3.new(1.8 * (1 - t), 4 + 12 * open, 0.3)
				part.Transparency = 0.2 + 0.7 * t
				push(
					part,
					CFrame.fromMatrix(point + way * (4 + 15 * open) + Vector3.new(0, 0, 4), way:Cross(Vector3.new(0, 0, -1)).Unit, way)
				)
			end
		end)
	end
end

-- 무너지며 옆 성까지 덮쳤다: 탑 쪽에서 큰 돌이 줄지어 구르고, 옆 성의 벽이 함께 떨어진다.
local ROCKS = 6
function SkillFx.domino(stage: number, side: number)
	local slot = Layout.slot(stage)
	local near = slot + side
	local def = Config.Stages[slot]
	local look = Theme.stageLook(stage)
	local from = Layout.stageX(slot) + side * def.castleW * 0.28
	local to = Layout.stageX(slot) + side * (def.castleW / 2 + Layout.CASTLE_GAP + 8)
	if Config.Stages[near] and Rubble.count(near) > 0 then
		local hit =
			Vector3.new(Layout.stageX(near) - side * Config.Stages[near].castleW * 0.3, Config.Stages[near].wallH * 0.6, Layout.WALL_Z)
		task.delay(0.75, function()
			Rubble.strike(near, hit, Vector3.new(side, 0, 0), 4)
			ArrowFx.shake(0.6)
		end)
	end
	if ClientState.reduced() then
		return
	end
	local parts: { Part }, size: { number } = {}, {}
	for index = 1, if InputMode.get() == "touch" then 4 else ROCKS do
		size[index] = math.clamp(def.wallH * 0.2, 5, 11) * (0.7 + math.random() * 0.5)
		parts[index] =
			make("DominoRock", look.wall:Lerp(Color3.new(0, 0, 0), math.random() * 0.2), look.wallMaterial, 0, Vector3.one * size[index])
	end
	local dusted = 0
	act(parts, 1.5, function(age)
		for index, part in parts do
			local t = math.clamp((age - index * 0.09) / 0.85, 0, 1)
			local high = size[index] * 0.45
			if t <= 0 then
				push(part, HIDDEN)
				continue
			end
			local above = math.max(0, 1 - t * 2.4) -- 먼저 벽 위에서 떨어지고
			local hop = math.abs(math.sin(t * math.pi * 3)) * 5 * (1 - t) -- 통통 튀며 굴러간다
			local sink = math.max(0, age - 1.15) * 30
			push(
				part,
				CFrame.new(
					from + (to - from) * t,
					high + def.wallH * 0.7 * above * above + (if above > 0 then 0 else hop) - sink,
					Layout.WALL_Z + 9 + index % 3 * 4
				) * CFrame.Angles(0.4 * index, index, -side * t * 9)
			)
		end
		if age > dusted * 0.2 then
			dusted += 1
			ArrowFx.dust(Vector3.new(from + (to - from) * math.min(1, age / 0.9), 2, Layout.WALL_Z + 11), 8, 8)
		end
	end)
end

-- 황금 쌍둥이: 쓰러진 황금 보스에서 금빛 덩이 둘이 솟아 서로 돌다가, 성문 안으로 꽂히며 다음 황금 보스를 부른다.
local GOLD_RAYS = 10
function SkillFx.goldTwin(stage: number)
	local x, y, z = Layout.bossFeet(stage)
	local tall = Formulas.stageDef(stage).bossH
	local middle = Vector3.new(x, y + tall * 0.55, z)
	Sfx.note(1.5, 0.5)
	Sfx.note(2, 0.5)
	if ClientState.reduced() then
		return
	end
	local parts: { Part } = {}
	for index = 1, 2 do
		parts[index] = make("GoldTwin", Theme.Gold, Enum.Material.Neon, 0, Vector3.one * tall * 0.22, true)
	end
	local rays = if InputMode.get() == "touch" then 6 else GOLD_RAYS
	for index = 1, rays do
		parts[2 + index] = make("GoldRay", Theme.Gold, Enum.Material.Neon, 1, Vector3.one)
	end
	local landed = false
	act(parts, 1.35, function(age)
		local t = math.min(1, age / 0.75)
		local wide = tall * (0.25 + 0.75 * math.sin(t * math.pi))
		for index = 1, 2 do
			local angle = t * t * 11 + index * math.pi
			local at = middle
				+ Vector3.new(
					math.cos(angle) * wide,
					math.sin(angle) * wide * 0.35 + tall * 0.3 * math.sin(t * math.pi),
					math.sin(angle) * 3 + 4 * (1 - t)
				)
			push(parts[index], if t < 1 then CFrame.new(at) else HIDDEN)
		end
		if t >= 1 then
			if not landed then
				landed = true
				ArrowFx.burst(middle, Theme.Gold, 40)
				ArrowFx.shake(0.5)
				Sfx.note(2.52, 0.6)
			end
			-- 새 황금 보스의 등 뒤로 햇살이 퍼진다.
			local open = (age - 0.75) / 0.6
			for index = 1, rays do
				local part = parts[2 + index]
				local angle = (index - 0.5) / rays * math.pi * 2 + open * 0.5
				local way = Vector3.new(math.cos(angle), math.sin(angle), 0)
				local long = tall * (0.5 + 0.9 * math.min(1, open * 3))
				part.Size = Vector3.new(tall * 0.07, long, 0.1)
				part.Transparency = 0.3 + 0.7 * open
				push(
					part,
					CFrame.fromMatrix(
						middle + way * (long / 2 + tall * 0.3) - Vector3.new(0, 0, 3),
						way:Cross(Vector3.new(0, 0, -1)).Unit,
						way
					)
				)
			end
		end
	end)
end

-- 보물 비: 커다란 보물 상자가 성문 옆에 쿵 떨어져 튀고, 뚜껑이 열리며 금화와 보석이 샘처럼 솟는다.
type Bit = { size: Vector3, at: CFrame, color: Color3?, material: Enum.Material?, gold: boolean?, glow: boolean? }
local CHEST: { Bit } = {
	{
		size = Vector3.new(7, 3.6, 4.6),
		at = CFrame.new(0, 1.8, 0),
		color = Color3.fromRGB(140, 78, 36),
		material = Enum.Material.WoodPlanks,
	},
	{ size = Vector3.new(0.8, 3.8, 4.9), at = CFrame.new(-2.2, 1.8, 0), gold = true },
	{ size = Vector3.new(0.8, 3.8, 4.9), at = CFrame.new(2.2, 1.8, 0), gold = true },
	{ size = Vector3.new(1.5, 1.7, 0.5), at = CFrame.new(0, 2.9, 2.5), gold = true },
	{ size = Vector3.new(6, 0.8, 3.8), at = CFrame.new(0, 3.5, 0), glow = true },
}
local LID: { Bit } = {
	{
		size = Vector3.new(7.3, 1.6, 4.8),
		at = CFrame.new(0, 0.8, 2.4),
		color = Color3.fromRGB(160, 92, 44),
		material = Enum.Material.WoodPlanks,
	},
	{ size = Vector3.new(0.9, 1.8, 5), at = CFrame.new(-2.2, 0.8, 2.4), gold = true },
	{ size = Vector3.new(0.9, 1.8, 5), at = CFrame.new(2.2, 0.8, 2.4), gold = true },
}
local DROP, OPEN, CLOSE = 0.42, 0.7, 2.9
function SkillFx.treasure(stage: number)
	local parts: { Part } = {}
	local scale = math.clamp(Formulas.stageDef(stage).bossH / 16, 0.8, 2)
	for _, list in { CHEST, LID } do
		for _, piece in list do
			local metal = if piece.glow
				then Enum.Material.Neon
				elseif piece.gold then Enum.Material.Metal
				else piece.material or Enum.Material.WoodPlanks
			table.insert(parts, make("Treasure", piece.color or Theme.Gold, metal, 0, piece.size * scale))
		end
	end
	local home = CFrame.new(beside(stage, 1, 6 * scale)) * CFrame.Angles(0, -0.35, 0)
	local gems = Theme.Gems
	local landed, poured = false, 0
	act(parts, 3.5, function(age)
		local high, squash = 0, 1
		if age < DROP then
			high = 46 * (1 - (age / DROP) ^ 2)
		elseif age < OPEN then
			local t = (age - DROP) / (OPEN - DROP)
			high = 2.2 * math.sin(t * math.pi)
			squash = 1 - 0.25 * math.max(0, 1 - t * 4)
		end
		if age >= DROP and not landed then
			landed = true
			Sfx.play("noteLow")
			ArrowFx.dust(home.Position + Vector3.new(0, 1, 0), 18, 8)
			ArrowFx.shake(0.6)
		end
		local lift = math.clamp((age - OPEN) / 0.16, 0, 1)
		local sink = math.max(0, age - CLOSE) * 16 * scale
		local base = home * CFrame.new(0, high - sink, 0)
		for index, piece in CHEST do
			parts[index].Size = piece.size * scale * Vector3.new(1, squash, 1)
			push(parts[index], base * CFrame.new(piece.at.Position * scale * Vector3.new(1, squash, 1)))
		end
		-- 뚜껑은 뒤쪽 모서리를 축으로 젖혀진다.
		local hinge = base * CFrame.new(Vector3.new(0, 3.6 * squash, -2.4) * scale) * CFrame.Angles(-1.9 * lift, 0, 0)
		for index, piece in LID do
			push(parts[#CHEST + index], hinge * CFrame.new(piece.at.Position * scale))
		end
		if age >= OPEN and age < CLOSE - 0.3 and age - OPEN >= poured * 0.13 then
			poured += 1
			local mouth = (base * CFrame.new(0, 4.5 * scale, 0)).Position
			DebrisPool.shower(mouth, 3, 1.5 * scale, Theme.Gold, Enum.Material.Foil, 30, COIN)
			if poured % 2 == 0 then
				DebrisPool.shower(mouth, 1, 1.6 * scale, gems[poured // 2 % #gems + 1], Enum.Material.Glass, 32)
			end
			if poured % 4 == 1 then
				ArrowFx.burst(mouth, Theme.Gold, 16)
			end
			Sfx.note(1 + poured % 8 * 0.14, 0.3)
		end
	end)
end

function SkillFx.step(dt: number)
	clock += dt
	tick += 1
	timer -= dt
	if timer <= 0 then
		timer = CHECK
		choose()
	end
	local camera = Workspace.CurrentCamera
	local right = if camera then camera.CFrame.RightVector else Vector3.new(1, 0, 0)
	for player, kit in kits do
		local root = rootOf(player)
		if root then
			place(player, kit, root, right, dt)
		end
	end
	stepActs(dt)
	if #moving > 0 then
		Workspace:BulkMoveTo(moving, frames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(moving)
		table.clear(frames)
	end
	stepBolt(dt)
end

function SkillFx.start()
	folder = Instance.new("Folder")
	folder.Name = "SkillFx"
	folder.Parent = ArrowFx.folder()
	ArrowFx.onOther = SkillFx.shot
	RunService.RenderStepped:Connect(SkillFx.step)
	Players.PlayerRemoving:Connect(drop)
end

return SkillFx
