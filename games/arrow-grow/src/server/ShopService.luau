--!strict
-- 꾸미기 판매. 물건은 "게임 패스"로 팔고, 누가 샀는지는 로블록스가 기억한다. 우리는 산 목록을 저장하지 않는다:
-- 되돌려받거나 무료 체험이 끝나면 더는 가진 것이 아니므로, 접속할 때와 상점을 열 때 다시 묻는다.
-- 물건은 Shop.Items, 게임 패스 번호는 Config.Passes 에 있다. 번호가 0이면 아직 팔지 않는 것이다.
--
-- 로블록스가 "가졌다"고 답한 것만 준다. 답이 없으면 "확인하는 중"으로 두고 다시 묻는다.
-- 묻는 일은 사람과 물건마다 하나뿐이다: 신호를 아무리 많이 보내도 물음이 늘지 않는다(물음의 한도는 서버의 모두가 함께 쓴다).

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Korean = require(Shared:WaitForChild("Korean"))
local Shop = require(Shared:WaitForChild("Shop"))

local PlayerService = require(script.Parent:WaitForChild("PlayerService"))

local ShopService = {}

local LOAD_WAIT = 3 -- 접속할 때 답을 기다리는 한도(초). 늦은 답은 게임을 시작한 뒤에 반영한다
local FIRST_TRIES = 3 -- 이만큼 거듭 답이 없으면 접속을 더 붙잡지 않고, 출력 창에 남긴다
local NO_ANSWER = { 0.5, 1, 10, 20, 30, 60 } -- 답이 없을 때 다시 묻기까지(초). 마지막 것을 되풀이한다
local BUYING = { 2, 4, 10, 20, 30 } -- 방금 샀다는데 "안 가졌다"는 답이 올 때
local BUY_LIMIT = 300 -- 산 것이 이만큼 지나도 안 보이면 그만 묻는다
local OPENED = { 60, 120, 120 } -- 상점을 연 사람: 웹에서 산 것은 몇 분 늦게 보일 수 있어 다섯 분 동안 세 번 더 본다
local RECHECK_GAP = 20 -- 상점을 여닫아도 이보다 자주 다시 묻지 않는다(초)
local POLL = 0.25

type Ask = {
	why: "load" | "open" | "buy",
	failed: number, -- 답이 없었던 횟수(이어서)
	denied: number, -- "안 가졌다"는 답의 횟수
	nextAt: number,
	since: number,
}
local asks: { [Player]: { [string]: Ask } } = {} -- 지금 묻고 있는 것
local bought: { [Player]: { [string]: boolean } } = {} -- 이번 접속에서 사서 확인까지 된 것. 로블록스의 답이 잠깐 뒤집혀도 빼앗지 않는다

-- 얻은 것을 적고 바로 입힌다.
local function give(entry: PlayerService.Entry, item: Shop.Item)
	entry.paidSkins[item.id] = true
	entry.unknownSkins[item.id] = nil
	entry.pendingSkins[item.id] = nil
	local mine = bought[entry.player] or {}
	mine[item.id] = true
	bought[entry.player] = mine
	Shop.wear(entry.profile, entry.paidSkins, item.id)
	PlayerService.changed(entry)
	PlayerService.notice(entry.player, Korean.object(item.name) .. " 얻었습니다!")
end

-- 가졌다는 답.
local function confirmed(entry: PlayerService.Entry, item: Shop.Item, ask: Ask)
	if ask.why == "buy" then
		give(entry, item)
		return
	end
	local new = not entry.paidSkins[item.id]
	entry.paidSkins[item.id] = true
	entry.unknownSkins[item.id] = nil
	if new and entry.loaded then
		PlayerService.sync(entry)
		if ask.why == "open" then
			PlayerService.notice(entry.player, Korean.object(item.name) .. " 이제 쓸 수 있습니다")
		end
	end
end

-- 안 가졌다는 답. 더 물어야 하면 쉴 시간을, 끝났으면 nil 을 돌려준다.
local function denied(entry: PlayerService.Entry, item: Shop.Item, ask: Ask): number?
	local id, player = item.id, entry.player
	local mine = bought[player]
	local had = entry.paidSkins[id] == true
	local was = entry.unknownSkins[id] == true
	entry.unknownSkins[id] = nil
	if had and not (mine and mine[id]) then
		entry.paidSkins[id] = nil -- 되돌려받았거나 체험이 끝났다
	end
	if entry.loaded then
		if Shop.tidy(entry.profile, entry.paidSkins, entry.unknownSkins) then
			PlayerService.changed(entry)
		elseif was or had then
			PlayerService.sync(entry)
		end
	end
	ask.denied += 1
	if ask.why == "buy" then
		if os.clock() - ask.since < BUY_LIMIT then
			return BUYING[math.min(ask.denied, #BUYING)]
		end
		entry.pendingSkins[id] = nil
		PlayerService.sync(entry)
		PlayerService.notice(player, "구매를 확인하지 못했습니다. 다시 접속하면 반영됩니다.")
		return nil
	end
	return if ask.why == "open" and not had then OPENED[ask.denied] else nil
end

-- 답을 받을 때까지 한 물건을 묻는다.
local function work(entry: PlayerService.Entry, item: Shop.Item, ask: Ask)
	local player = entry.player
	local pass = Shop.pass(item.id)
	while true do
		while os.clock() < ask.nextAt do
			task.wait(math.min(POLL, math.max(0, ask.nextAt - os.clock())))
		end
		local mine = asks[player]
		if not mine or mine[item.id] ~= ask then
			return -- 나갔다
		end
		local why = ask.why
		local ok, owns = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass)
		end)
		if asks[player] ~= mine or PlayerService.get(player) ~= entry then
			return
		end
		local gap: number?
		if ok and owns == true then
			confirmed(entry, item, ask)
		elseif ok then
			ask.failed = 0
			if why ~= ask.why then
				gap = 0 -- 묻는 사이에 샀다. 이 답은 사기 전의 것이다
			else
				gap = denied(entry, item, ask)
			end
		else
			ask.failed += 1
			if ask.failed == FIRST_TRIES then
				warn("[화살 키우기] 게임패스 확인 실패: " .. tostring(owns))
			end
			if not entry.paidSkins[item.id] and not entry.unknownSkins[item.id] then
				entry.unknownSkins[item.id] = true
				PlayerService.sync(entry)
			end
			gap = NO_ANSWER[math.min(ask.failed, #NO_ANSWER)]
		end
		if ask.why == "buy" and gap and gap > 0 and not entry.pendingSkins[item.id] then
			entry.pendingSkins[item.id] = true
			PlayerService.sync(entry)
			PlayerService.notice(player, "구매를 확인하는 중입니다. 확인되면 바로 드립니다.")
		end
		if not gap then
			mine[item.id] = nil
			return
		end
		ask.nextAt = os.clock() + gap
	end
end

-- 묻기 시작한다. 이미 묻고 있으면 새로 시작하지 않고, 쉬고 있었으면 곧바로 묻게만 한다.
local function askFor(entry: PlayerService.Entry, item: Shop.Item, why: "load" | "open" | "buy")
	local mine = asks[entry.player]
	if not mine then
		mine = {}
		asks[entry.player] = mine
	end
	local now = os.clock()
	local ask = mine[item.id]
	if ask then
		if ask.why == "buy" then
			return -- 산 것을 확인하는 중이다. 신호가 또 와도 서두르지 않는다
		end
		ask.why = why
		ask.failed, ask.denied, ask.since = 0, 0, now
		ask.nextAt = math.min(ask.nextAt, now)
		return
	end
	local fresh: Ask = { why = why, failed = 0, denied = 0, nextAt = now, since = now }
	mine[item.id] = fresh
	task.spawn(work, entry, item, fresh)
end

-- 접속할 때 이미 산 것을 확인한다. 답이 오기 전의 것은 "안 샀다"가 아니라 "모름"이다(쓰던 것을 빼앗지 않도록).
-- 오래 걸리면 모르는 채로 시작하고, 답이 오는 대로 반영한다.
local function loadOwned(entry: PlayerService.Entry)
	local player = entry.player
	entry.shopAt = os.clock()
	local mine: { [string]: Ask } = {}
	asks[player] = mine
	for _, item in Shop.Items do
		if Shop.pass(item.id) > 0 then
			entry.unknownSkins[item.id] = true
			askFor(entry, item, "load")
		end
	end
	local deadline = os.clock() + LOAD_WAIT
	while os.clock() < deadline do
		local waiting = false
		for _, ask in mine do
			waiting = waiting or ask.failed < FIRST_TRIES
		end
		if not waiting then
			return
		end
		task.wait()
	end
end

-- 상점을 열었다. 웹이나 다른 서버에서 산 것을 찾고, 더는 가지지 않은 것은 벗긴다.
function ShopService.recheck(entry: PlayerService.Entry)
	if os.clock() - entry.shopAt < RECHECK_GAP then
		return
	end
	entry.shopAt = os.clock()
	for _, item in Shop.Items do
		if Shop.pass(item.id) > 0 then
			askFor(entry, item, "open")
		end
	end
end

-- 스튜디오에서만: 게임 패스를 만들기 전에 켜 본다. 다시 누르면 끈다.
function ShopService.test(entry: PlayerService.Entry, id: any): boolean
	local item = Shop.item(id)
	if not RunService:IsStudio() or not item or not item.drawn then
		return false
	end
	if entry.paidSkins[item.id] then
		entry.paidSkins[item.id] = nil
		Shop.tidy(entry.profile, entry.paidSkins, entry.unknownSkins)
	else
		give(entry, item)
	end
	return true
end

-- 구매 창을 띄운다. 값을 알리고 한 번 더 묻는 것은 로블록스의 창이 한다.
function ShopService.prompt(player: Player, id: any)
	local item = Shop.item(id)
	if not item then
		return
	end
	local entry = PlayerService.get(player)
	if not entry or not entry.loaded then
		return
	end
	if entry.paidSkins[item.id] then
		PlayerService.notice(player, "이미 가진 꾸미기입니다.")
		return
	end
	local pass = Shop.pass(item.id)
	if pass <= 0 then
		PlayerService.notice(player, "아직 판매 준비 중인 꾸미기입니다.")
		return
	end
	if entry.unknownSkins[item.id] or entry.pendingSkins[item.id] then
		PlayerService.notice(player, "이미 가졌는지 확인하는 중입니다.")
		return
	end
	MarketplaceService:PromptGamePassPurchase(player, pass)
end

function ShopService.start()
	PlayerService.onLoaded(loadOwned)
	Players.PlayerRemoving:Connect(function(player: Player)
		asks[player] = nil
		bought[player] = nil
	end)

	-- "샀다"는 신호만으로는 주지 않는다(꾸며 보낼 수 있다). 로블록스에 정말 가졌는지 묻고, 가졌다는 답이 오면 준다.
	-- 스튜디오의 시험 구매는 실제로 사는 것이 아니어서 물어보면 "안 가졌다"고 나올 수 있으므로 묻지 않는다.
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
		local item = Shop.byPass(passId)
		local entry = PlayerService.get(player)
		if not purchased or not item or not entry or not entry.loaded or entry.paidSkins[item.id] then
			return
		end
		if RunService:IsStudio() then
			give(entry, item)
		else
			askFor(entry, item, "buy")
		end
	end)
end

return ShopService
