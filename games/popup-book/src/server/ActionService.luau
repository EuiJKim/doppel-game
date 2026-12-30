--!strict
-- 꾸미기 고르기·사기 같은 요청을 받는다. 가능한지는 모두 서버에서 다시 확인한다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local BookService = require(script.Parent:WaitForChild("BookService"))
local PlayerService = require(script.Parent:WaitForChild("PlayerService"))
local ShopService = require(script.Parent:WaitForChild("ShopService"))

local ActionService = {}

local PER_SECOND = 5
local buckets: { [Player]: { tokens: number, at: number } } = setmetatable({} :: any, { __mode = "k" })

local function onAction(player: Player, name: any, arg: any)
	local entry = PlayerService.get(player)
	if not entry or not entry.loaded or type(name) ~= "string" then
		return
	end
	local now = os.clock()
	local bucket = buckets[player]
	if not bucket then
		bucket = { tokens = PER_SECOND, at = now }
		buckets[player] = bucket
	end
	bucket.tokens = math.min(PER_SECOND, bucket.tokens + (now - bucket.at) * PER_SECOND)
	bucket.at = now
	if bucket.tokens < 1 then
		return
	end
	bucket.tokens -= 1

	if name == "Equip" then
		ShopService.equip(player, arg)
	elseif name == "Buy" then
		ShopService.prompt(player, arg)
	elseif name == "DebugNext" and RunService:IsStudio() then
		-- 스튜디오에서 시험할 때만: 다음 쪽으로 넘긴다. 실제 서버에서는 받지 않는다.
		BookService.debugNext()
	end
end

function ActionService.start()
	Net.Action.OnServerEvent:Connect(onAction)
end

return ActionService
