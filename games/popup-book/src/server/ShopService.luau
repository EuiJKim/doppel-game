--!strict
-- 꾸미기 판매. 목도리 색과 종이 모자를 "게임 패스"로 팔고, 누가 샀는지는 로블록스가 기억한다.
-- Config.Cosmetics 의 passId 가 0 인 것은 아직 팔지 않는 것("준비 중")으로 본다.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Profile = require(Shared:WaitForChild("Profile"))
local Types = require(Shared:WaitForChild("Types"))

local PlayerService = require(script.Parent:WaitForChild("PlayerService"))

local ShopService = {}

local CHECK_TRIES = 3
local CHECK_WAIT = 0.5
local CONFIRM_WAITS = { 2, 4 } -- 구매 직후 "안 가졌다"는 답이 오면 이만큼씩 쉬고 다시 물어본다(초)

-- 게임 패스를 가졌는지 물어본다. 답을 받지 못하면 nil(모름).
local function ownsPass(userId: number, passId: number): boolean?
	for attempt = 1, CHECK_TRIES do
		local ok, owns = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(userId, passId)
		end)
		if ok then
			return owns == true
		end
		if attempt == CHECK_TRIES then
			warn("[팝업북] 게임 패스 확인 실패: " .. tostring(owns))
		else
			task.wait(CHECK_WAIT * attempt)
		end
	end
	return nil
end

-- 접속할 때 이미 산 꾸미기를 확인한다. 답을 받지 못한 것은 "모름"으로 적어 둔다(쓰던 것을 빼앗지 않도록).
local function loadOwned(entry: PlayerService.Entry)
	for _, def in Config.Cosmetics do
		if def.source == "pass" and def.passId > 0 then
			local owns = ownsPass(entry.player.UserId, def.passId)
			if owns then
				entry.passes[def.id] = true
			elseif owns == nil then
				entry.unknown[def.id] = true
			end
		end
	end
end

local function setSlot(profile: Types.Profile, def: Types.CosmeticDef)
	if def.slot == "scarf" then
		profile.scarf = def.id
	else
		profile.hat = def.id
	end
end

-- 가진 꾸미기를 쓴다.
function ShopService.equip(player: Player, id: any)
	local entry = PlayerService.get(player)
	local def = Profile.cosmetic(id)
	if not entry or not entry.loaded or not def then
		return
	end
	if not Profile.canUse(entry.passes, def.id) then
		PlayerService.notice(player, "아직 가지지 않은 꾸미기입니다.")
		return
	end
	setSlot(entry.profile, def)
	PlayerService.changed(entry)
end

-- 구매 창을 띄운다.
function ShopService.prompt(player: Player, id: any)
	local entry = PlayerService.get(player)
	local def = Profile.cosmetic(id)
	if not entry or not entry.loaded or not def or def.source ~= "pass" then
		return
	end
	if entry.passes[def.id] then
		PlayerService.notice(player, "이미 가진 꾸미기입니다.")
		return
	end
	if def.passId <= 0 then
		PlayerService.notice(player, "아직 판매 준비 중입니다.")
		return
	end
	MarketplaceService:PromptGamePassPurchase(player, def.passId)
end

function ShopService.start()
	PlayerService.onLoaded(loadOwned)

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
		if not purchased then
			return
		end
		local bought: Types.CosmeticDef? = nil
		for _, def in Config.Cosmetics do
			if def.source == "pass" and def.passId == passId and def.passId > 0 then
				bought = def
			end
		end
		if not bought then
			return
		end

		-- "샀다"는 신호만 믿지 않고 로블록스에 정말 가졌는지 물어본다(신호를 꾸며 보내는 경우에 대비).
		-- 분명히 "안 가졌다"는 답이 거듭 오면 주지 않는다. 답을 받지 못했을 때는 신호를 믿는다.
		-- 스튜디오의 시험 구매는 실제로 사는 것이 아니어서 묻지 않는다.
		local owns: boolean? = true
		if not RunService:IsStudio() then
			owns = ownsPass(player.UserId, passId)
			for _, seconds in CONFIRM_WAITS do
				if owns ~= false then
					break
				end
				task.wait(seconds)
				owns = ownsPass(player.UserId, passId)
			end
		end

		local entry = PlayerService.get(player)
		if not entry or not entry.loaded or not player:IsDescendantOf(Players) then
			return
		end
		if owns == false then
			PlayerService.notice(player, "구매를 확인하지 못했습니다. 다시 접속하면 반영됩니다.")
			return
		end
		entry.passes[bought.id] = true
		entry.unknown[bought.id] = nil
		setSlot(entry.profile, bought)
		PlayerService.changed(entry)
		PlayerService.notice(player, bought.name .. " 얻었습니다!")
	end)
end

return ShopService
