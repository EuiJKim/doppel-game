--!strict
-- 강화, 장착, 스킨 같은 요청을 받는다. 가능한지는 모두 서버에서 다시 확인한다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Profile = require(Shared:WaitForChild("Profile"))
local Rules = require(Shared:WaitForChild("Rules"))

local PlayerService = require(script.Parent:WaitForChild("PlayerService"))
local ShopService = require(script.Parent:WaitForChild("ShopService"))

local ActionService = {}

-- 스튜디오에서 시험할 때만 쓰는 요청. 실제 서버에서는 무시한다.
local function debugAction(entry: PlayerService.Entry, name: string): boolean
	local profile = entry.profile
	if name == "DebugGold" then
		profile.gold += 100000
		for i = 1, Config.TIERS do
			profile.mats[i] += 100
		end
		return true
	elseif name == "DebugArrow" then
		local nextArrow = Profile.bestOwned(profile) + 1
		if nextArrow <= Config.TIERS then
			profile.owned[nextArrow] = true
			profile.equipped = nextArrow
		end
		return true
	elseif name == "DebugStorm" then
		-- 다음에 맞히면 폭풍이 시작하고, 다음에 나오는 보스는 황금 보스다.
		entry.session.charge = 1
		entry.session.goldenStreak = Config.Golden.pity
		return true
	elseif name == "DebugReset" then
		local calm = entry.profile.calm
		entry.profile = Profile.new()
		entry.profile.calm = calm -- 눈을 위한 설정은 진행이 아니다
		entry.session = Rules.newSession(entry.profile)
		return true
	end
	return false
end

local function onAction(player: Player, name: any, arg: any)
	local entry = PlayerService.get(player)
	if not entry or not entry.loaded then
		return
	end
	if type(name) ~= "string" then
		return
	end

	-- 너무 잦은 요청은 버린다.
	local now = os.clock()
	local limit = Config.Combat.actionsPerSecond
	entry.actionTokens = math.min(limit, entry.actionTokens + (now - entry.actionAt) * limit)
	entry.actionAt = now
	if entry.actionTokens < 1 then
		return
	end
	entry.actionTokens -= 1

	local profile = entry.profile
	local ok, message = false, ""
	if name == "Enhance" then
		ok, message = Rules.enhance(profile, arg)
	elseif name == "Speed" then
		ok, message = Rules.upgradeSpeed(profile)
	elseif name == "Crit" then
		ok, message = Rules.upgradeCrit(profile)
	elseif name == "Storm" then
		ok, message = Rules.upgradeStorm(profile)
	elseif name == "Equip" then
		ok, message = Rules.equipArrow(profile, arg)
	elseif name == "Skin" then
		ok, message = Rules.equipSkin(profile, entry.paidSkins, arg)
	elseif name == "Calm" then
		-- 번쩍임 끄기. 화면은 이미 바뀌어 있으므로 저장할 것만 적어 둔다.
		if type(arg) == "boolean" and profile.calm ~= arg then
			profile.calm = arg
			entry.dirty = true
		end
		return
	elseif name == "BuySkin" then
		ShopService.prompt(player, arg)
		return
	elseif RunService:IsStudio() then
		ok = debugAction(entry, name)
	end

	if ok then
		PlayerService.changed(entry)
	elseif message ~= "" then
		PlayerService.notice(player, message)
	end
end

function ActionService.start()
	Net.Action.OnServerEvent:Connect(onAction)
end

return ActionService
