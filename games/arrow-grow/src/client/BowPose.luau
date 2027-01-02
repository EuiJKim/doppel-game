--!strict
-- 활: 쏠 때마다 시위가 당겨졌다 튕기고 어깨가 따라간다. 시위에는 지금 화살이 얹혀 있고,
-- 환생하면 시위가 빛나고 활대에 금띠가 하나씩 는다(다섯까지). 활대는 빛의 단계를 따라 나무, 쇠, 금, 수정, 별로 자란다(Gear).
-- 모두 내 화면에서만 바꾼다. 남의 활도 같은 모습이고, 시위만 당겨지지 않는다.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Theme = require(Shared:WaitForChild("Theme"))

local Bodies = require(script.Parent:WaitForChild("Bodies"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local Gear = require(script.Parent:WaitForChild("Gear"))

local BowPose = {}

local STRING_Z = 0.8 -- 손잡이에서 시위까지
local TIP = 2.35 -- 시위가 걸린 끝의 높이(나무 활)
local PULL = 0.5 -- 시위를 당기는 길이
local HOLD, BACK = 0.06, 0.12 -- 당겼다 놓는 시간, 돌아오는 시간
local FAST = 8 -- 1초에 이보다 많이 쏘면 한 발마다가 아니라 떨림으로 보인다
local BUZZ = 0.15
local ARM = math.rad(6)
local ARROW_LONG = 2.2
local BANDS = 5
local CHECK = 0.25

local PLAIN = Color3.fromRGB(236, 232, 220)
local GOLD = Color3.fromRGB(255, 206, 104)

type Dress = {
	tool: Tool,
	top: Weld?,
	low: Weld?,
	strings: { BasePart },
	arrow: { { part: Part, weld: Weld, piece: Bodies.Piece } },
	scale: number,
	tier: number,
	rebirths: number,
	bands: { Part },
	bow: Gear.Bow?, -- 지금 입힌 활
	finish: number, -- 도감에서 고른 재질 활. 색은 RareFx 가 입힌다
	crests: { Part },
}

local dresses: { [Player]: Dress } = {}
local clock = 0
local shotAt = -math.huge
local rate = 1
local timer = 0
local still = true -- 시위가 제자리에 있는가

-- 지금 시위를 당긴 만큼(0~1).
local function pulled(): number
	local since = clock - shotAt
	if since >= HOLD + BACK then
		return 0
	end
	if rate > FAST then
		return BUZZ / PULL * (0.5 + 0.5 * math.sin(clock * FAST * math.pi * 2))
	end
	return if since < HOLD then since / HOLD else 1 - (since - HOLD) / BACK
end

-- 시위의 위쪽 반(side 1)과 아래쪽 반(-1)이 놓일 자리.
local function stringAt(side: number, pull: number, long: number): CFrame
	local lean = math.atan2(pull * PULL, TIP * long)
	return CFrame.new(0, side * TIP * long / 2, STRING_Z + pull * PULL / 2) * CFrame.Angles(-side * lean, 0, 0)
end

local function bend(dress: Dress, pull: number)
	local long = if dress.bow then dress.bow.long else 1
	if dress.top then
		dress.top.C0 = stringAt(1, pull, long)
	end
	if dress.low then
		dress.low.C0 = stringAt(-1, pull, long)
	end
	-- 화살의 뒤끝이 시위에 걸린다.
	local nock = CFrame.new(0, 0, STRING_Z + pull * PULL - ARROW_LONG / 2)
	for _, item in dress.arrow do
		item.weld.C0 = Bodies.place(nock, item.piece, dress.scale, 0)
	end
end

local function weldTo(handle: BasePart, part: Part, parent: Instance): Weld
	part.Anchored = false
	part.Massless = true
	local weld = Instance.new("Weld")
	weld.Part0 = handle
	weld.Part1 = part
	weld.Parent = part
	part.Parent = parent
	return weld
end

local function dressArrow(dress: Dress, handle: BasePart, tier: number)
	for _, item in dress.arrow do
		item.part:Destroy()
	end
	table.clear(dress.arrow)
	dress.tier = tier
	local pieces = Bodies.small(tier)
	-- 가장 긴 쪽이 활에 맞는 길이가 되게.
	local long = 0.1
	for _, piece in pieces do
		long = math.max(long, piece.size.X, piece.size.Y, piece.size.Z)
	end
	dress.scale = ARROW_LONG / long
	for index, piece in pieces do
		local part = DebrisPool.newPart("Nocked")
		Bodies.paint(part, piece, dress.scale, index)
		dress.arrow[index] = { part = part, weld = weldTo(handle, part, dress.tool), piece = piece }
	end
end

local function dressRebirth(dress: Dress, handle: BasePart, rebirths: number)
	dress.rebirths = rebirths
	for _, band in dress.bands do
		band:Destroy()
	end
	table.clear(dress.bands)
	for index = 1, math.min(rebirths, BANDS) do
		local band = DebrisPool.newPart("Band")
		local thick = (if dress.bow then dress.bow.thick else 0.26) + 0.1
		band.Size = Vector3.new(thick, 0.14, thick)
		band.Color = GOLD
		band.Material = Enum.Material.Metal
		local side = if index % 2 == 1 then 1 else -1
		local long = if dress.bow then dress.bow.long else 1
		local up = 0.72 + (index - 1) // 2 * 0.4
		weldTo(handle, band, dress.tool).C0 = CFrame.new(0, side * up * long, 0.16 + (up - 1.12) * 0.29)
			* CFrame.Angles(side * math.rad(16), 0, 0)
		dress.bands[index] = band
	end
	local color = if rebirths >= 5 then Color3.fromRGB(255, 150, 196) elseif rebirths >= 3 then Color3.fromRGB(130, 214, 255) else GOLD
	for _, part in dress.strings do
		part.Color = if rebirths > 0 then color else PLAIN
		part.Material = if rebirths > 0 then Enum.Material.Neon else Enum.Material.SmoothPlastic
	end
end

-- 활대를 그 단계의 활로 바꾼다: 굵기, 길이, 재질, 양 끝의 장식. 도감의 재질 활을 들었으면 색은 그대로 둔다.
-- from 과 to 는 이어지는 두 끝의 { 높이, 시위 쪽으로 물러난 정도 }. 높이에는 활의 길이를 곱한다(손잡이 끝만 그대로).
local LIMBS = {
	{ name = "UpperLimb", side = 1, tip = false },
	{ name = "LowerLimb", side = -1, tip = false },
	{ name = "UpperTip", side = 1, tip = true },
	{ name = "LowerTip", side = -1, tip = true },
}
local ROOT, ELBOW, END = Vector2.new(0.48, -0.02), Vector2.new(1.72, 0.32), Vector2.new(2.42, 0.81)

local function dressBow(dress: Dress, handle: BasePart, bow: Gear.Bow, finish: number)
	dress.bow, dress.finish = bow, finish
	local look = Theme.finishes[finish]
	for _, limb in LIMBS do
		local part = dress.tool:FindFirstChild(limb.name)
		local weld = part and part:FindFirstChildOfClass("Weld")
		if part and part:IsA("BasePart") and weld then
			local thick = bow.thick * (if limb.tip then 0.77 else 1)
			local long = Vector2.new(bow.long, 1)
			local from, to = if limb.tip then ELBOW * long else ROOT, if limb.tip then END * long else ELBOW * long
			local way, middle = to - from, (from + to) / 2
			part.Size = Vector3.new(thick, way.Magnitude + thick * 0.3, thick)
			weld.C0 = CFrame.new(0, limb.side * middle.X, middle.Y) * CFrame.Angles(limb.side * math.atan2(way.Y, way.X), 0, 0)
			if not look then
				part.Color, part.Material = if limb.tip then bow.tip else bow.limb, if limb.tip then bow.tipMaterial else bow.material
				part.Transparency = 0
			end
		end
	end
	if not look then
		handle.Color = bow.grip
	end
	for _, half in dress.strings do
		half.Size = Vector3.new(0.06, TIP * bow.long, 0.06)
	end
	for _, crest in dress.crests do
		crest:Destroy()
	end
	table.clear(dress.crests)
	local cloth = bow.cloth
	if cloth then
		-- 손잡이 아래에 늘어진 두 가닥의 천
		for n, side in { -1, 1 } do
			local strip = DebrisPool.newPart("BowCloth")
			strip.Color = if n == 1 then cloth else cloth:Lerp(Color3.new(1, 1, 1), 0.25)
			strip.Material = Enum.Material.Fabric
			strip.Size = Vector3.new(0.5, 2 - n * 0.35, 0.1)
			weldTo(handle, strip, dress.tool).C0 = CFrame.new(side * 0.3, -1.4, 0.4) * CFrame.Angles(-0.22, 0, side * 0.2)
			table.insert(dress.crests, strip)
		end
	end
	local kind = bow.crest
	if not kind then
		return
	end
	for _, side in { 1, -1 } do
		-- 이름이 Tip 으로 끝나면 재질 활을 입힐 때(RareFx) 활 끝과 같은 색이 된다.
		local crest = DebrisPool.newPart("CrestTip")
		crest.Color = if look then look.light else bow.tip
		crest.Material = if look then look.lightMaterial else bow.tipMaterial
		local at = CFrame.new(0, side * 2.45 * bow.long, 0.84) * CFrame.Angles(side * math.rad(40), 0, 0)
		if kind == "ember" then
			crest.Shape = Enum.PartType.Ball
			crest.Size = Vector3.one * 0.62
			crest.Material = Enum.Material.Neon
			crest.Color = Color3.fromRGB(255, 138, 40)
		elseif kind == "blade" then
			crest.Size = Vector3.new(0.16, 0.9, 0.42)
		elseif kind == "orb" then
			crest.Shape = Enum.PartType.Ball
			crest.Size = Vector3.one * 0.62
		elseif kind == "shard" then
			crest.Size = Vector3.new(0.34, 1.15, 0.34)
			at *= CFrame.Angles(0, math.pi / 4, 0)
		else
			-- 네모를 돌려 세운 별
			crest.Size = Vector3.new(0.3, 0.8, 0.8)
			at *= CFrame.Angles(math.pi / 4, 0, 0)
		end
		weldTo(handle, crest, dress.tool).C0 = at
		table.insert(dress.crests, crest)
	end
end

-- 재질 활을 벗기면 RareFx 가 처음의 나무 색으로 돌려놓는다. 그때는 다시 입힌다.
local function faded(dress: Dress, bow: Gear.Bow): boolean
	local part = dress.tool:FindFirstChild("UpperLimb")
	return part ~= nil and part:IsA("BasePart") and (part.Color ~= bow.limb or part.Material ~= bow.material)
end

local function halfWeld(tool: Tool, name: string): (Weld?, BasePart?)
	local part = tool:FindFirstChild(name)
	if part and part:IsA("BasePart") then
		return part:FindFirstChildOfClass("Weld"), part
	end
	return nil, nil
end

-- 들고 있는 활을 찾아 지금 화살과 환생에 맞춘다.
local function check(player: Player)
	local character = player.Character
	local tool = character and character:FindFirstChildOfClass("Tool")
	local handle = tool and tool:FindFirstChild("Handle")
	local dress = dresses[player]
	if dress and dress.tool ~= tool then
		dresses[player] = nil -- 옛 활은 몸과 함께 사라졌다
		dress = nil :: any
	end
	if not tool or not handle or not handle:IsA("BasePart") then
		return
	end
	local tier: any, rebirths: any = nil, nil
	local state = if player == Players.LocalPlayer then ClientState.get() else nil
	if state then
		tier, rebirths = state.profile.equipped, state.profile.rebirths
	else
		tier, rebirths = player:GetAttribute("ArrowTier"), player:GetAttribute("Rebirths")
	end
	if type(tier) ~= "number" or type(rebirths) ~= "number" or tier < 1 or tier > Config.MAX_STAGE then
		return
	end
	if not dress then
		local top, high = halfWeld(tool, "StringTop")
		local low, under = halfWeld(tool, "StringLow")
		local made: Dress = {
			tool = tool,
			top = top,
			low = low,
			strings = {},
			arrow = {},
			scale = 1,
			tier = 0,
			rebirths = -1,
			bands = {},
			bow = nil,
			finish = 0,
			crests = {},
		}
		if high then
			table.insert(made.strings, high)
		end
		if under then
			table.insert(made.strings, under)
		end
		dresses[player] = made
		dress = made
	end
	local bow = Gear.bow(Gear.levelOf(player))
	local finish: any = player:GetAttribute("BowFinish")
	if type(finish) ~= "number" or not Theme.finishes[finish] then
		finish = 0
	end
	if dress.bow ~= bow or dress.finish ~= finish or (finish == 0 and faded(dress, bow)) then
		dressBow(dress, handle, bow, finish)
		dress.rebirths = -1 -- 금띠도 굵어진 활대에 다시 감는다
		bend(dress, 0)
	end
	if dress.tier ~= tier then
		dressArrow(dress, handle, tier)
		bend(dress, 0)
	end
	if dress.rebirths ~= rebirths then
		dressRebirth(dress, handle, rebirths)
	end
end

-- 방금 한 발 쐈다. perSecond 는 1초에 쏘는 수.
function BowPose.shot(perSecond: number)
	shotAt = clock
	rate = perSecond
end

function BowPose.step(dt: number)
	clock += dt
	timer -= dt
	if timer <= 0 then
		timer = CHECK
		for player in dresses do
			if player.Parent == nil then
				dresses[player] = nil
			end
		end
		for _, player in Players:GetPlayers() do
			check(player)
		end
	end
	local mine = dresses[Players.LocalPlayer]
	if not mine then
		return
	end
	if mine.rebirths >= 10 and not ClientState.reduced() then
		for index, part in mine.strings do
			part.Color = Theme.Rainbow[(math.floor(clock * 2) + index) % #Theme.Rainbow + 1] -- 1초에 두 칸
		end
	end
	local pull = if ClientState.reduced() then 0 else pulled()
	if pull > 0 or not still then
		still = pull <= 0
		bend(mine, pull)
	end
end

-- 캐릭터의 관절. 옛 캐릭터는 Motor6D, 새로 만든 장소의 캐릭터는 AnimationConstraint 다(AvatarJointUpgrade).
-- 둘 다 Transform 을 가지고 있고, 걷는 동작이 매 프레임 그것을 새로 적는다.
type Joint = Motor6D | AnimationConstraint
local joints: { [string]: Joint } = {}
local jointsOf: Model? = nil

-- 동작은 관절을 거의 매 프레임 새로 적지만, 쉬거나 건너뛰는 프레임도 있다(Animator.EvaluationThrottled).
-- 그때 곱하기만 하면 회전이 쌓인다. 그래서 내가 적은 값이 그대로 남아 있으면 더하기 전의 자세에서 다시 셈한다.
type Mine = { rest: CFrame, wrote: CFrame }
local mineOf: { [Instance]: Mine } = {}

local function turnJoint(item: Joint?, turn: CFrame?)
	if not item then
		return
	end
	local key: Instance = item
	local target: any = item
	local mine = mineOf[key]
	if not turn and not mine then
		return
	end
	local now: CFrame = target.Transform
	local rest = if mine and now == mine.wrote then mine.rest else now
	if turn then
		target.Transform = rest * turn
		mineOf[key] = { rest = rest, wrote = target.Transform }
	elseif mine then
		mineOf[key] = nil
		if rest ~= now then
			target.Transform = rest
		end
	end
end

local jointsAt = -math.huge

local function joint(name: string): Joint?
	local found = joints[name]
	return if found and found.Parent then found else nil
end

-- 관절은 몸이 생긴 뒤에 나타나기도 하므로 잠깐씩 다시 찾는다.
local function findJoints(character: Model)
	if jointsOf == character and (joint("Waist") or joint("Right Shoulder") or clock - jointsAt < CHECK) then
		return
	end
	jointsOf, jointsAt = character, clock
	table.clear(joints)
	for item in mineOf do
		if not item:IsDescendantOf(character) then
			mineOf[item] = nil
		end
	end
	for _, item in character:GetDescendants() do
		if item:IsA("Motor6D") or item:IsA("AnimationConstraint") then
			joints[item.Name] = item
		end
	end
end

-- 어깨와 허리. 걷는 동작이 정해진 뒤, 움직임을 셈하기 앞에 조금 더한다.
local function stepBody()
	local character = Players.LocalPlayer.Character
	if not character then
		return
	end
	findJoints(character)
	local calm = ClientState.reduced()
	local pull = if calm then 0 else pulled()
	turnJoint(joint("RightShoulder") or joint("Right Shoulder"), if pull > 0 then CFrame.Angles(ARM * pull, 0, 0) else nil)
	local _, left = ClientState.storm()
	-- 쏟아지는 힘에 몸이 뒤로 젖는다
	turnJoint(joint("Waist"), if not calm and left > 0 and clock - shotAt < 0.5 then CFrame.Angles(math.rad(4), 0, 0) else nil)
end

function BowPose.start()
	RunService.Heartbeat:Connect(BowPose.step)
	RunService.PreSimulation:Connect(stepBody)
end

return BowPose
