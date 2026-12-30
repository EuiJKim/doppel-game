--!strict
-- 스킨 판매. 스킨은 "게임패스"로 팔고, 누가 샀는지는 로블록스가 기억한다.
-- Config.Skins의 passId가 0인 스킨은 아직 팔지 않는 것으로 본다.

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
local CHECK_WAIT = 0.5 -- 다시 물어보기 전에 쉬는 시간(초). 두 번째는 그 두 배
local CONFIRM_WAITS = { 2, 4 } -- 구매 직후 "안 가졌다"는 답이 오면 이만큼씩 쉬고 다시 물어본다(초)

-- 게임패스를 가졌는지 물어본다. 답을 받지 못하면 nil(모름)을 돌려준다.
local function ownsPass(userId: number, passId: number): boolean?
	for attempt = 1, CHECK_TRIES do
		local ok, owns = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(userId, passId)
		end)
		if ok then
			return owns == true
		end
		if attempt == CHECK_TRIES then
			warn("[화살 키우기] 게임패스 확인 실패: " .. tostring(owns))
		else
			task.wait(CHECK_WAIT * attempt)
		end
	end
	return nil
end

-- 접속할 때 이미 산 스킨을 확인한다.
-- 로블록스가 답을 주지 않은 스킨은 "안 샀다"가 아니라 "모름"으로 적어 둔다(쓰던 스킨을 빼앗지 않도록).
local function loadOwned(entry: PlayerService.Entry)
	for _, def in Config.Skins do
		if def.source == "pass" and def.passId > 0 then
			local owns = ownsPass(entry.player.UserId, def.passId)
			if owns then
				entry.paidSkins[def.id] = true
			elseif owns == nil then
				entry.unknownSkins[def.id] = true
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
		local skin: Types.SkinDef? = nil
		for _, def in Config.Skins do
			if def.source == "pass" and def.passId == passId and def.passId > 0 then
				skin = def
			end
		end
		if not skin then
			return
		end

		-- "샀다"는 신호만 믿지 않고 로블록스에 정말 가졌는지 물어본다(신호를 꾸며 보내는 경우에 대비).
		-- 분명히 "안 가졌다"는 답이 거듭 오면 주지 않는다. 답을 받지 못했을 때는 신호를 믿는다.
		-- 스튜디오의 시험 구매는 실제로 사는 것이 아니어서 물어보면 "안 가졌다"고 나올 수 있으므로 묻지 않는다.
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
		entry.paidSkins[skin.id] = true
		entry.unknownSkins[skin.id] = nil
		entry.profile.skin = skin.id
		PlayerService.changed(entry)
		PlayerService.notice(player, skin.name .. " 스킨을 얻었습니다!")
	end)
end

return ShopService
