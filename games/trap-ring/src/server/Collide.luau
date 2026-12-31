--!strict
-- 캐릭터끼리 부딪히지 않게 한다(충돌 그룹).

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")

local Collide = {}

local GROUP = "Runners"

local function mark(item: Instance)
	if item:IsA("BasePart") then
		item.CollisionGroup = GROUP
	end
end

local function onCharacter(character: Model)
	for _, item in character:GetDescendants() do
		mark(item)
	end
	character.DescendantAdded:Connect(mark)
end

function Collide.start()
	PhysicsService:RegisterCollisionGroup(GROUP)
	PhysicsService:CollisionGroupSetCollidable(GROUP, GROUP, false)
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(onCharacter)
		local character = player.Character
		if character then
			onCharacter(character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

return Collide
