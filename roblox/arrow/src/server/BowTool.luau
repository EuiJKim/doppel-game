--!strict
-- 활. 처음부터 끝까지 같은 활을 쓴다(바뀌는 것은 화살뿐).
-- 로블록스의 "도구(Tool)"로 만들어 캐릭터가 손에 들게 한다.

local Players = game:GetService("Players")

local BowTool = {}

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
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = part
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
	attach(handle, piece("String", Vector3.new(0.06, 4.7, 0.06), STRING, Enum.Material.SmoothPlastic), CFrame.new(0, 0, 0.8))

	return tool
end

local template: Tool? = nil

local function give(character: Model)
	-- 손이 생길 때까지 잠깐 기다린다(R15는 RightHand, R6는 Right Arm).
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end
	if not character:FindFirstChild("RightHand") and not character:FindFirstChild("Right Arm") then
		character:WaitForChild("RightHand", 3)
	end
	if not character.Parent or character:FindFirstChildOfClass("Tool") then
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
