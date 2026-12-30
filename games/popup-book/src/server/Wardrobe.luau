--!strict
-- 꾸미기를 캐릭터에 입힌다: 목도리(몸통에 두른 띠)와 종이 모자. 모두 기본 파트로 만든다.
-- 서버가 만들어 붙이므로 모든 사람에게 보인다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Profile = require(Shared:WaitForChild("Profile"))

local Wardrobe = {}

local FOLDER = "PopupWear"

local function piece(className: string, name: string, size: Vector3, color: Color3): BasePart
	local part = Instance.new(className) :: BasePart
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

local function attach(part: BasePart, to: BasePart, offset: CFrame, parent: Instance)
	part.CFrame = to.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = to
	weld.Part1 = part
	weld.Parent = part
	part.Parent = parent
end

local function colorOf(id: string): Color3
	local def = Profile.cosmetic(id)
	local c = if def then def.color else { 232, 90, 70 }
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- 캐릭터의 꾸미기를 지금 자료에 맞게 다시 만든다.
function Wardrobe.apply(character: Model, scarf: string, hat: string)
	local old = character:FindFirstChild(FOLDER)
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER

	local torso = (
		character:FindFirstChild("UpperTorso")
		or character:FindFirstChild("Torso")
		or character:FindFirstChild("HumanoidRootPart")
	) :: BasePart?
	if torso and torso:IsA("BasePart") then
		local color = colorOf(scarf)
		local top = torso.Size.Y / 2
		attach(
			piece("Part", "Scarf", Vector3.new(torso.Size.X + 0.3, 0.45, torso.Size.Z + 0.3), color),
			torso,
			CFrame.new(0, top - 0.1, 0),
			folder
		)
		attach(
			piece("Part", "ScarfTail", Vector3.new(0.5, 1.3, 0.15), color),
			torso,
			CFrame.new(0.5, top - 0.8, torso.Size.Z / 2 + 0.2),
			folder
		)
	end

	local head = character:FindFirstChild("Head") :: BasePart?
	if head and head:IsA("BasePart") then
		local color = colorOf(hat)
		local top = head.Size.Y / 2
		if hat == "hat_boat" then
			-- 종이배: 쐐기 두 개를 등지게 놓는다.
			attach(piece("WedgePart", "HatA", Vector3.new(0.4, 1.0, 1.1), color), head, CFrame.new(0, top + 0.5, -0.55), folder)
			attach(
				piece("WedgePart", "HatB", Vector3.new(0.4, 1.0, 1.1), color),
				head,
				CFrame.new(0, top + 0.5, 0.55) * CFrame.Angles(0, math.pi, 0),
				folder
			)
			attach(piece("Part", "HatBrim", Vector3.new(0.5, 0.25, 2.6), color), head, CFrame.new(0, top + 0.12, 0), folder)
		elseif hat == "hat_crown" then
			attach(piece("Part", "HatBand", Vector3.new(1.5, 0.4, 1.5), color), head, CFrame.new(0, top + 0.2, 0), folder)
			for index, x in { -0.5, 0, 0.5 } do
				attach(
					piece("WedgePart", "HatPoint" .. index, Vector3.new(1.4, 0.6, 0.4), color),
					head,
					CFrame.new(x, top + 0.7, 0) * CFrame.Angles(0, math.pi / 2, 0),
					folder
				)
			end
		end
	end
	folder.Parent = character
end

local function refresh(player: Player)
	local character = player.Character
	if not character or not character:IsDescendantOf(Workspace) then
		return
	end
	local scarf = player:GetAttribute("Scarf")
	local hat = player:GetAttribute("Hat")
	if type(scarf) == "string" and type(hat) == "string" then
		Wardrobe.apply(character, scarf, hat)
	end
end

local function watch(player: Player)
	player:GetAttributeChangedSignal("Scarf"):Connect(function()
		refresh(player)
	end)
	player:GetAttributeChangedSignal("Hat"):Connect(function()
		refresh(player)
	end)
	player.CharacterAdded:Connect(function(character: Model)
		-- CharacterAdded 는 캐릭터가 세계(Workspace)에 놓이기 "전에" 불린다. 놓일 때까지 기다린다.
		local deadline = os.clock() + 10
		while not character:IsDescendantOf(Workspace) do
			if os.clock() > deadline or player.Character ~= character then
				return
			end
			task.wait()
		end
		-- 세계에 놓인 바로 뒤에 엔진이 몸 크기(배율)를 맞추고 시작 자리로 옮긴다. 그 뒤에 손대도록 한 박자 더 기다린다.
		task.wait()
		if player.Character ~= character then
			return
		end
		refresh(player)
	end)
	refresh(player)
end

function Wardrobe.start()
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		task.spawn(watch, player)
	end
end

return Wardrobe
