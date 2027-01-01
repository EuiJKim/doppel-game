--!strict
-- 활. 서버는 처음의 나무 활만 쥐여 준다. 강해질수록 달라지는 굵기와 재질은 저마다의 화면에서 입힌다(client/BowPose).
-- 로블록스의 "도구(Tool)"로 만들어 캐릭터가 손에 들게 한다.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local BowTool = {}

local ENTER_WAIT = 15 -- 캐릭터가 세계에 들어오기를 기다리는 한도(초)

local WOOD = Color3.fromRGB(140, 96, 58)
local GRIP = Color3.fromRGB(70, 50, 36)
local STRING = Color3.fromRGB(236, 232, 220)

local function piece(name: string, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

-- 손잡이(Handle)에 다른 조각을 붙인다. offset은 손잡이 기준 위치와 기울기.
local function attach(handle: Part, part: Part, offset: CFrame)
	part.CFrame = handle.CFrame * offset
	-- 화면 쪽에서 활대를 늘일 수 있게 자리(C0)를 가진 Weld 로 붙인다.
	local weld = Instance.new("Weld")
	weld.Part0 = handle
	weld.Part1 = part
	weld.C0 = offset
	weld.Parent = part
	part.Parent = handle.Parent
end

local function build(): Tool
	local tool = Instance.new("Tool")
	tool.Name = "활"
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ManualActivationOnly = true
	tool.ToolTip = "활"

	-- 손잡이 기준: 위가 +Y, 앞(화살이 나가는 쪽)이 -Z, 시위는 +Z 쪽.
	local handle = piece("Handle", Vector3.new(0.34, 1.1, 0.34), GRIP, Enum.Material.Fabric)
	handle.Parent = tool

	local lean = math.rad(16)
	local tipLean = math.rad(34)
	attach(
		handle,
		piece("UpperLimb", Vector3.new(0.26, 1.3, 0.26), WOOD, Enum.Material.Wood),
		CFrame.new(0, 1.12, 0.16) * CFrame.Angles(lean, 0, 0)
	)
	attach(
		handle,
		piece("LowerLimb", Vector3.new(0.26, 1.3, 0.26), WOOD, Enum.Material.Wood),
		CFrame.new(0, -1.12, 0.16) * CFrame.Angles(-lean, 0, 0)
	)
	attach(
		handle,
		piece("UpperTip", Vector3.new(0.2, 0.9, 0.2), WOOD, Enum.Material.Wood),
		CFrame.new(0, 2.05, 0.56) * CFrame.Angles(tipLean, 0, 0)
	)
	attach(
		handle,
		piece("LowerTip", Vector3.new(0.2, 0.9, 0.2), WOOD, Enum.Material.Wood),
		CFrame.new(0, -2.05, 0.56) * CFrame.Angles(-tipLean, 0, 0)
	)
	-- 시위는 위아래 반 토막이고, 쏠 때 화면에서 당겨 보일 수 있게(client/BowPose) Weld 로 붙인다.
	for _, side in { 1, -1 } do
		local name = if side > 0 then "StringTop" else "StringLow"
		local half = piece(name, Vector3.new(0.06, 2.35, 0.06), STRING, Enum.Material.SmoothPlastic)
		local weld = Instance.new("Weld")
		weld.Part0 = handle
		weld.Part1 = half
		weld.C0 = CFrame.new(0, side * 2.35 / 2, 0.8)
		weld.Parent = half
		half.CFrame = handle.CFrame * weld.C0
		half.Parent = tool
	end

	return tool
end

local template: Tool? = nil

local function give(character: Model)
	-- CharacterAdded 는 캐릭터가 세계(Workspace)에 놓이기 "전에" 불린다. 놓일 때까지 기다린다.
	-- (기다리지 않으면 아직 세계 밖이라 활을 쥐여 줄 수 없다.)
	local deadline = os.clock() + ENTER_WAIT
	while not character:IsDescendantOf(Workspace) do
		if os.clock() > deadline then
			return -- 놓이기 전에 나갔거나 다른 캐릭터로 바뀌었다
		end
		task.wait()
	end

	-- 손이 생길 때까지 잠깐 기다린다(R15는 RightHand, R6는 Right Arm).
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end
	if not character:FindFirstChild("RightHand") and not character:FindFirstChild("Right Arm") then
		character:WaitForChild("RightHand", 3)
	end
	if not character:IsDescendantOf(Workspace) or character:FindFirstChildOfClass("Tool") then
		return
	end
	if not template then
		template = build()
	end
	local bow = (template :: Tool):Clone()
	bow.Parent = character -- 캐릭터 밑에 두면 바로 손에 든다
end

function BowTool.start()
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(give)
		if player.Character then
			task.spawn(give, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

return BowTool
