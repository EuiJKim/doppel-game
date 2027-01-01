--!strict
-- 누가 어떤 꾸미기를 입었는가. 입어 보기도 여기서 한다: 10초 동안 나에게만 보이고, 저장되지 않고, 서버는 모른다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Shop = require(Shared:WaitForChild("Shop"))
local Signal = require(Shared:WaitForChild("Signal"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))

local Look = {}

Look.began = Signal.new() -- (Shop.Item) 입어 보기 시작했다
Look.ended = Signal.new() -- (boolean: 그것을 이미 입고 있다. 입어 보는 중에 샀거나 입던 것을 입어 봤다) 입어 보기가 끝나 원래 모습으로 돌아왔다

local ATTRIBUTE = { blast = "LookBlast", bow = "LookBow", floor = "LookFloor", cape = "LookCape", stand = "LookStand" }
local trying: Shop.Item? = nil
local tryEnds = 0

-- 그 사람이 그 자리에 입은 것. 없으면 "". 내가 입어 보는 중이면 그것이다.
-- "stand" 는 물건 이름이 아니라 놓을 화살이다(Shop.readTrophies 로 읽는다).
function Look.of(player: Player, slot: string): string
	if player == Players.LocalPlayer and trying and trying.slot == slot then
		local state = ClientState.get()
		if slot == "stand" then
			return if state then Shop.trophies(state.profile) else ""
		end
		return trying.id
	end
	local name = ATTRIBUTE[slot]
	local value = if name then player:GetAttribute(name) else nil
	return if type(value) == "string" then value else ""
end

-- 내 화살의 꼬리.
function Look.tail(): string
	if trying and trying.slot == "tail" then
		return trying.id
	end
	local state = ClientState.get()
	return if state then state.profile.skin else "default"
end

function Look.trying(): Shop.Item?
	return trying
end

function Look.stop()
	if trying then
		local state = ClientState.get()
		local kept = state ~= nil and Shop.worn(state.profile, trying.slot) == trying.id
		trying = nil
		Look.ended:Fire(kept)
	end
end

-- 입어 본다. 몇 번이든 된다.
function Look.try(id: string): boolean
	local item = Shop.item(id)
	if not item or not Shop.canTry(id) then
		return false
	end
	trying = item
	tryEnds = os.clock() + Shop.TRY_SECONDS
	Look.began:Fire(item)
	return true
end

function Look.start()
	local had = false -- 입어 보기 전부터 입고 있었는가
	Look.began:Connect(function(item: Shop.Item)
		local state = ClientState.get()
		had = state ~= nil and Shop.worn(state.profile, item.slot) == item.id
	end)
	ClientState.changed:Connect(function()
		local state = ClientState.get()
		if trying and not had and state and Shop.worn(state.profile, trying.slot) == trying.id then
			Look.stop() -- 입어 보는 중에 샀다. 이제 내 것이다
		end
	end)
	RunService.Heartbeat:Connect(function()
		if trying and os.clock() >= tryEnds then
			Look.stop()
		end
	end)
end

return Look
