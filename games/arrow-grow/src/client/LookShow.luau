--!strict
-- 산 불꽃 모양을 터뜨린다: 내 큰 한 방, 가까운 사람의 큰 한 방, 입어 볼 때. 그림은 ShopFx 가 그린다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Layout = require(Shared:WaitForChild("Layout"))
local Shop = require(Shared:WaitForChild("Shop"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))
local Look = require(script.Parent:WaitForChild("Look"))
local RareFx = require(script.Parent:WaitForChild("RareFx"))
local ShopFx = require(script.Parent:WaitForChild("ShopFx"))

local LookShow = {}

local SIZE = 30
local NEAR = 160 -- 이보다 먼 사람의 불꽃은 그리지 않는다
local PLAIN, PLAIN_INNER = Color3.fromRGB(236, 232, 220), Color3.new(1, 1, 1) -- 불꽃 색을 아직 얻지 않은 사람
local SHOW_AT = { 0.6, 3.8, 7 } -- 입어 볼 때 터뜨려 보이는 때(초). 폭풍이 끝나기를 기다리지 않는다
local CHECK = 0.25

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- 그 사람이 선 성에서 불꽃이 터질 자리.
local function ahead(root: BasePart): Vector3?
	local slot = Layout.zoneOf(root.Position.X, root.Position.Z)
	if not slot then
		return nil
	end
	return Vector3.new(Layout.targetCenter(slot, false)) + Vector3.new(0, 4, 6)
end

-- 모양은 산 것, 색은 놀이로 얻은 것이다.
local function burst(point: Vector3, id: string, color: number)
	local outer, inner = PLAIN, PLAIN_INNER
	if color > 0 then
		outer, inner = RareFx.flame(color)
	end
	ShopFx.blast(point, id, outer, inner, SIZE)
end

-- 내 큰 한 방이 닿았다.
function LookShow.finale(point: Vector3)
	local id = Look.of(Players.LocalPlayer, "blast")
	local state = ClientState.get()
	if id ~= "" and state then
		burst(point, id, state.profile.daily.flame)
	end
end

local seen: { [Player]: number } = {}
local function watch()
	local me = rootOf(Players.LocalPlayer)
	for _, player in Players:GetPlayers() do
		local value = player:GetAttribute("BlastShow")
		local now = if type(value) == "number" then value else 0
		local last = seen[player]
		seen[player] = now
		if last == nil or now == last or player == Players.LocalPlayer then
			continue -- 처음 본 값은 내가 오기 전의 일이다
		end
		local id, root = Look.of(player, "blast"), rootOf(player)
		local point = if root then ahead(root) else nil
		if id ~= "" and me and point and (point - me.Position).Magnitude <= NEAR then
			burst(point, id, now % 1000)
		end
	end
	for player in seen do
		if not player:IsDescendantOf(Players) then
			seen[player] = nil
		end
	end
end

function LookShow.start()
	Look.start()
	ShopFx.start()
	local turn = 0
	Look.began:Connect(function(item: Shop.Item)
		turn += 1
		local mine = turn
		if item.slot ~= "blast" then
			return
		end
		for _, at in SHOW_AT do
			task.delay(at, function()
				local root = rootOf(Players.LocalPlayer)
				if mine == turn and Look.trying() == item and root then
					LookShow.finale(ahead(root) or root.Position + root.CFrame.LookVector * 20 + Vector3.new(0, 8, 0))
				end
			end)
		end
	end)
	local wait = 0
	RunService.Heartbeat:Connect(function(dt: number)
		wait -= dt
		if wait <= 0 then
			wait = CHECK
			watch()
		end
	end)
end

return LookShow
