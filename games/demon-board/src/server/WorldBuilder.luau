--!strict
-- 왕좌의 방을 만든다(3D 배경). 조각 자료가 있으면 조각으로, 없으면 같은 크기의 상자로 선다.
-- 사람들은 발코니에 서서 방을 내려다본다. 판 자체는 화면 위(2D)에 그려지므로 여기에는 없다.
-- 서버가 만든 것은 모두 고정(Anchored)이고 서버의 것이다. 화면 쪽은 이것들을 옮기지 않는다.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local PieceFactory = require(Shared:WaitForChild("PieceFactory"))

local WorldBuilder = {}

local Room = Config.Room

-- 자리 번호에 맞는 발코니 위의 자리(발바닥).
function WorldBuilder.seatPosition(slot: number?): Vector3
	local b = Room.balcony
	local x = Room.seats[math.clamp(slot or 1, 1, #Room.seats)] or 0
	return Vector3.new(b[1] + x, b[2] + Room.deckTop, b[3])
end

-- 캐릭터를 자리에 세운다. 방 안쪽(왕좌)을 보게 한다.
local function place(player: Player, character: Model)
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid then
		return
	end
	local slot = player:GetAttribute("Seat")
	local feet = WorldBuilder.seatPosition(if type(slot) == "number" then slot else nil)
	-- 발바닥에서 몸통 가운데까지. R6 은 HipHeight 가 0 이고 다리 길이(2)가 따로 있다.
	local legs = if humanoid.RigType == Enum.HumanoidRigType.R6 then 2 else humanoid.HipHeight
	local height = legs + root.Size.Y / 2
	character:PivotTo(CFrame.lookAt(feet + Vector3.new(0, height, 0), feet + Vector3.new(0, height, 10)))
	-- 1단계에서는 발코니에서 걸어 다니지 않는다(판은 화면에서 만진다).
	humanoid.WalkSpeed = 0
	humanoid.JumpHeight = 0
end

local function watch(player: Player)
	local function onCharacter(character: Model)
		-- CharacterAdded 는 캐릭터가 세계에 놓이기 "전에" 불린다. 놓일 때까지 기다리고, 엔진이 시작 자리로 옮긴 뒤에 손댄다.
		local deadline = os.clock() + 10
		while not character:IsDescendantOf(Workspace) do
			if os.clock() > deadline or player.Character ~= character then
				return
			end
			task.wait()
		end
		task.wait()
		if player.Character == character then
			place(player, character)
		end
	end
	player.CharacterAdded:Connect(onCharacter)
	player:GetAttributeChangedSignal("Seat"):Connect(function()
		local character = player.Character
		if character and character:IsDescendantOf(Workspace) then
			place(player, character)
		end
	end)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
end

function WorldBuilder.build()
	local folder = Instance.new("Folder")
	folder.Name = "ThroneRoom"

	for index, item in Room.items do
		local model = PieceFactory.build(item[1])
		model.Name = item[1] .. tostring(index)
		model:PivotTo(CFrame.new(item[2], item[3], item[4]))
		model.Parent = folder
	end

	-- 딛는 면(보이지 않는다. 겉모습은 발코니 조각이 맡는다).
	local b = Room.balcony
	local deck = Instance.new("Part")
	deck.Name = "BalconyFloor"
	deck.Size = Vector3.new(Room.deckSize[1], 1, Room.deckSize[2])
	deck.CFrame = CFrame.new(b[1], b[2] + Room.deckTop - 0.5, b[3])
	deck.Anchored = true
	deck.Transparency = 1
	deck.Parent = folder

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Size = Vector3.new(8, 0.2, 8)
	spawn.CFrame = CFrame.new(b[1], b[2] + Room.deckTop + 0.1, b[3])
	spawn.Anchored = true
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.CanTouch = false
	spawn.CanQuery = false
	spawn.Neutral = true
	spawn.Duration = 0 -- 0 이 아니면 태어날 때마다 보호막(ForceField)이 이 시간만큼 붙는다(기본 10초)
	spawn.Parent = folder

	folder.Parent = Workspace

	Lighting.ClockTime = 0
	Lighting.Brightness = 1.2
	Lighting.Ambient = Color3.fromRGB(96, 80, 110)
	Lighting.OutdoorAmbient = Color3.fromRGB(70, 60, 90)
	Lighting.GlobalShadows = true

	-- 화로의 불빛.
	for _, item in folder:GetDescendants() do
		if item:IsA("BasePart") and item.Name == "Glow" then
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 170, 90)
			light.Range = 28
			light.Brightness = 1.6
			light.Parent = item
		end
	end

	Players.RespawnTime = 2
	Workspace.FallenPartsDestroyHeight = Room.fallY
end

function WorldBuilder.start()
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		task.spawn(watch, player)
	end
end

return WorldBuilder
