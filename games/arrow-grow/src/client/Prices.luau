--!strict
-- 게임 패스의 값. 로블록스에 등록한 값을 읽어 온다(사람마다 값이 다를 수 있어 화면 쪽에서 묻는다).
-- 우리가 적어 둔 값은 없다. 읽지 못하면 "값 보기"이고, 누르면 로블록스의 구매 창이 값을 알려 준다.

local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Shop = require(Shared:WaitForChild("Shop"))
local Signal = require(Shared:WaitForChild("Signal"))

local Prices = {}

Prices.changed = Signal.new()

local known: { [string]: number } = {}
local closed: { [string]: boolean } = {} -- 로블록스에서 팔기를 꺼 둔 것
local asking: { [string]: boolean } = {}

-- 아직 모르는 값을 묻는다. 실패한 것은 다음에 상점을 열 때 다시 묻는다.
function Prices.ask()
	for _, item in Shop.Items do
		local pass = Shop.pass(item.id)
		if pass == 0 or known[item.id] or asking[item.id] then
			continue
		end
		asking[item.id] = true
		task.spawn(function()
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfoAsync(pass, Enum.InfoType.GamePass)
			end)
			asking[item.id] = nil
			if not ok or type(info) ~= "table" then
				return
			end
			closed[item.id] = info.IsForSale == false
			if type(info.PriceInRobux) == "number" then
				known[item.id] = info.PriceInRobux
			end
			Prices.changed:Fire()
		end)
	end
end

-- 살 수 있는가(번호가 있고, 그림이 있고, 로블록스에서 팔고 있다).
function Prices.onSale(id: string): boolean
	return Shop.pass(id) > 0 and not closed[id]
end

-- 사는 단추에 적을 글.
function Prices.text(id: string): string
	if not Prices.onSale(id) then
		return "준비 중"
	end
	local price = known[id]
	return if price then string.format("R$ %d", price) else "값 보기"
end

return Prices
