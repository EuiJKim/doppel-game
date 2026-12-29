--!strict
-- 스킨 판매. 스킨은 "게임패스"로 팔고, 누가 샀는지는 로블록스가 기억한다.
-- Config.Skins의 passId가 0인 스킨은 아직 팔지 않는 것으로 본다.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Profile = require(Shared:WaitForChild("Profile"))

local PlayerService = require(script.Parent:WaitForChild("PlayerService"))

local ShopService = {}

-- 접속할 때 이미 산 스킨을 확인한다.
local function loadOwned(entry: PlayerService.Entry)
	for _, def in Config.Skins do
		if def.source == "pass" and def.passId > 0 then
			local ok, owns = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(entry.player.UserId, def.passId)
			end)
			if ok and owns then
				entry.paidSkins[def.id] = true
			elseif not ok then
				warn("[화살 키우기] 게임패스 확인 실패: " .. tostring(owns))
			end
		end
	end
end

-- 구매 창을 띄운다.
function ShopService.prompt(player: Player, skinId: any)
	if type(skinId) ~= "string" then
		return
	end
	local def = Profile.skinDef(skinId)
	if not def or def.source ~= "pass" then
		return
	end
	local entry = PlayerService.get(player)
	if not entry or not entry.loaded then
		return
	end
	if entry.paidSkins[def.id] then
		PlayerService.notice(player, "이미 가진 스킨입니다.")
		return
	end
	if def.passId <= 0 then
		PlayerService.notice(player, "아직 판매 준비 중인 스킨입니다.")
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
		if not player:IsDescendantOf(Players) then
			return
		end
		local entry = PlayerService.get(player)
		if not entry then
			return
		end
		for _, def in Config.Skins do
			if def.source == "pass" and def.passId == passId and def.passId > 0 then
				entry.paidSkins[def.id] = true
				entry.profile.skin = def.id
				PlayerService.changed(entry)
				PlayerService.notice(player, def.name .. " 스킨을 얻었습니다!")
			end
		end
	end)
end

return ShopService
