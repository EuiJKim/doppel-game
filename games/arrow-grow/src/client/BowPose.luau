--!strict
-- 활: 쏠 때마다 시위가 당겨졌다 튕기고 어깨가 따라간다. 시위에는 지금 화살이 얹혀 있고,
-- 환생하면 시위가 빛나고 활대에 금띠가 하나씩 는다(다섯까지). 활은 늘 같은 활이다.
-- 모두 내 화면에서만 바꾼다. 남의 활은 화살과 금띠만 단다.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Theme = require(Shared:WaitForChild("Theme"))

local Bodies = require(script.Parent:WaitForChild("Bodies"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))

local BowPose = {}

local STRING_Z = 0.8 -- 손잡이에서 시위까지
local TIP = 2.35 -- 시위가 걸린 끝의 높이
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
local function stringAt(side: number, pull: number): CFrame
	local lean = math.atan2(pull * PULL, TIP)
	return CFrame.new(0, side * TIP / 2, STRING_Z + pull * PULL / 2) * CFrame.Angles(-side * lean, 0, 0)
end

local function bend(dress: Dress, pull: number)
	if dress.top then
		dress.top.C0 = stringAt(1, pull)
	end
	if dress.low then
		dress.low.C0 = stringAt(-1, pull)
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
		band.Size = Vector3.new(0.36, 0.14, 0.36)
		band.Color = GOLD
		band.Material = Enum.Material.Metal
		local side = if index % 2 == 1 then 1 else -1
		local up = 0.72 + (index - 1) // 2 * 0.4
		weldTo(handle, band, dress.tool).C0 = CFrame.new(0, side * up, 0.16 + (up - 1.12) * 0.29) * CFrame.Angles(side * math.rad(16), 0, 0)
		dress.bands[index] = band
	end
	local color = if rebirths >= 5 then Color3.fromRGB(255, 150, 196) elseif rebirths >= 3 then Color3.fromRGB(130, 214, 255) else GOLD
	for _, part in dress.strings do
		part.Color = if rebirths > 0 then color else PLAIN
		part.Material = if rebirths > 0 then Enum.Material.Neon else Enum.Material.SmoothPlastic
	end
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
	for _, item in character:GetDescendants() do
		if item:IsA("Motor6D") or item:IsA("AnimationConstraint") then
			joints[item.Name] = item
		end
	end
end

-- 어깨와 허리. 걷는 동작이 정해진 뒤, 움직임을 셈하기 앞에 조금 더한다.
local function stepBody()
	local character = Players.LocalPlayer.Character
	if not character or ClientState.reduced() then
		return
	end
	findJoints(character)
	local pull = pulled()
	if pull > 0 then
		local arm = joint("RightShoulder") or joint("Right Shoulder")
		if arm then
			arm.Transform *= CFrame.Angles(ARM * pull, 0, 0)
		end
	end
	local _, left = ClientState.storm()
	if left > 0 and clock - shotAt < 0.5 then
		local waist = joint("Waist")
		if waist then
			waist.Transform *= CFrame.Angles(math.rad(4), 0, 0) -- 쏟아지는 힘에 몸이 뒤로 젖는다
		end
	end
end

function BowPose.start()
	RunService.Heartbeat:Connect(BowPose.step)
	RunService.PreSimulation:Connect(stepBody)
end

return BowPose
