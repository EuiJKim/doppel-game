--!strict
-- 서버 시작점. 경기장을 만들고, 사람끼리 부딪히지 않게 한다. 결투는 모두 각자 화면에서 돈다(보상이 없으므로 속여도 얻는 것이 없다).

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")

local ArenaBuilder = require(script.Parent:WaitForChild("ArenaBuilder"))

local GROUP = "Duelists"

PhysicsService:RegisterCollisionGroup(GROUP)
PhysicsService:CollisionGroupSetCollidable(GROUP, GROUP, false)
Players.RespawnTime = 1

local function onCharacter(character: Model)
	local function join(item: Instance)
		if item:IsA("BasePart") then
			item.CollisionGroup = GROUP
		end
	end
	for _, item in character:GetDescendants() do
		join(item)
	end
	character.DescendantAdded:Connect(join)
end

local function onPlayer(player: Player)
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		onCharacter(player.Character)
	end
end

ArenaBuilder.build()
Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	onPlayer(player)
end
