--!strict
-- 꾸미기 상점의 물건과 규칙(docs/design-shop.md). 꾸미기와 편의뿐이다. 세기, 골드, 재료, 확률은 하나도 바뀌지 않는다.
-- 게임 패스 번호는 Config.Passes 에 적는다. 값은 적지 않는다: 로블록스에 등록한 값을 그때그때 읽는다.

local Codex = require(script.Parent:WaitForChild("Codex"))
local Config = require(script.Parent:WaitForChild("Config"))
local Daily = require(script.Parent:WaitForChild("Daily"))
local Types = require(script.Parent:WaitForChild("Types"))

local Shop = {}

export type Item = {
	id: string,
	slot: string, -- "tail"(화살 꼬리) "blast"(큰 한 방의 불꽃 모양) "bow" "floor" "cape" "stand" "slots"(저장 칸)
	name: string,
	desc: string,
	drawn: boolean, -- 그림이 있는가. 없으면 팔지도 입어 보지도 못한다
}

type Owned = { [string]: boolean }

Shop.TRY_SECONDS = 10 -- 입어 보는 시간
Shop.FREE_LOOKS = 1 -- 누구나 쓰는 저장 칸
Shop.MOST_LOOKS = 5 -- 저장 칸을 산 사람
Shop.LOOKS = "slots" -- 저장 칸을 늘려 주는 물건
Shop.TROPHIES = 3

-- 입고 벗는 자리. 꼬리는 전부터 있던 profile.skin 을 쓴다.
Shop.WORN = { "blast", "bow", "floor", "cape", "stand" }

-- drawn 은 ShopFx 에 그림이 있다는 뜻이다. 새 물건은 그림이 다 된 뒤에 true 로 적는다.
Shop.Items = {
	{ id = "sky", slot = "tail", name = "하늘빛 꼬리", desc = "맑은 하늘색 빛이 화살을 따라갑니다", drawn = true },
	{ id = "rose", slot = "tail", name = "장미 꼬리", desc = "분홍빛이 화살을 따라갑니다", drawn = true },
	{ id = "rainbow", slot = "tail", name = "색동 꼬리", desc = "여러 빛깔이 화살을 따라갑니다", drawn = true },
	{ id = "blast_flower", slot = "blast", name = "꽃 불꽃", desc = "큰 한 방이 꽃 모양으로 터집니다", drawn = true },
	{ id = "blast_star", slot = "blast", name = "별 불꽃", desc = "큰 한 방이 별 모양으로 터집니다", drawn = true },
	{ id = "floor_petal", slot = "floor", name = "꽃잎 발자국", desc = "걸은 자리에 꽃잎이 핍니다", drawn = true },
	{
		id = "bow_wing",
		slot = "bow",
		name = "날개 활",
		desc = "활에 날개가 돋습니다. 재질은 그대로입니다",
		drawn = true,
	},
	{
		id = "bow_moon",
		slot = "bow",
		name = "초승달 활",
		desc = "활이 초승달이 됩니다. 재질은 그대로입니다",
		drawn = true,
	},
	{ id = "cape_wave", slot = "cape", name = "물결 망토", desc = "망토에 물결 무늬가 흐릅니다", drawn = true },
	{ id = "cape_star", slot = "cape", name = "별자리 망토", desc = "망토에 별자리가 떠오릅니다", drawn = true },
	{
		id = "stand",
		slot = "stand",
		name = "보물 진열대",
		desc = "내가 얻은 가장 귀한 화살 셋이 등 뒤에 뜹니다",
		drawn = true,
	},
	{
		id = "slots",
		slot = "slots",
		name = "꾸미기 저장 칸",
		desc = "저장 칸이 하나에서 다섯으로 늘어납니다",
		drawn = true,
	},
} :: { Item }

local byId: { [string]: Item } = {}
for _, item in Shop.Items do
	byId[item.id] = item
end

function Shop.item(id: any): Item?
	return if type(id) == "string" then byId[id] else nil
end

-- 게임 패스 번호. 0이면 아직 팔지 않는다. 그림이 없는 것도 팔지 않는다.
function Shop.pass(id: string): number
	local item = byId[id]
	local pass = Config.Passes[id]
	return if item and item.drawn and type(pass) == "number" and pass > 0 then pass else 0
end

-- 그 번호의 물건.
function Shop.byPass(pass: number): Item?
	for _, item in Shop.Items do
		if pass > 0 and Shop.pass(item.id) == pass then
			return item
		end
	end
	return nil
end

-- 입어 볼 수 있는가. 저장 칸은 보이는 것이 없다.
function Shop.canTry(id: string): boolean
	local item = byId[id]
	return item ~= nil and item.drawn and item.slot ~= "slots"
end

local function isWorn(slot: string): boolean
	return table.find(Shop.WORN, slot) ~= nil
end

-- 지금 그 자리에 입은 것. 없으면 "".
function Shop.worn(profile: Types.Profile, slot: string): string
	if slot == "tail" then
		return profile.skin
	end
	return profile.shop[slot] or ""
end

-- 입는다. 산 것만 된다.
function Shop.wear(profile: Types.Profile, owned: Owned, id: any): (boolean, string)
	local item = Shop.item(id)
	if not item or item.slot == "slots" then
		return false, "없는 꾸미기입니다"
	end
	if owned[item.id] ~= true then
		return false, "아직 가지지 않은 꾸미기입니다"
	end
	if item.slot == "tail" then
		profile.skin = item.id
	else
		profile.shop[item.slot] = item.id
	end
	return true, ""
end

-- 벗는다.
function Shop.takeOff(profile: Types.Profile, slot: any): boolean
	if type(slot) ~= "string" or not isWorn(slot) or not profile.shop[slot] then
		return false
	end
	profile.shop[slot] = nil
	return true
end

-- 더는 가지지 않은 것을 벗긴다(되돌려받았거나, 체험이 끝났거나, 꾸며 낸 저장). 꼬리는 기본으로 돌린다.
-- 로블록스가 답을 주지 않아 모르는 것(unknown)은 그대로 둔다. 잠깐의 장애로 산 것을 빼앗지 않는다.
function Shop.tidy(profile: Types.Profile, owned: Owned, unknown: Owned): boolean
	local changed = false
	local tail = byId[profile.skin]
	if tail and not owned[tail.id] and not unknown[tail.id] then
		profile.skin = "default"
		changed = true
	end
	for slot, id in table.clone(profile.shop) do
		if not owned[id] and not unknown[id] then
			profile.shop[slot] = nil
			changed = true
		end
	end
	return changed
end

-- 저장에서 읽은 입은 것. 모르는 것과 자리가 안 맞는 것은 버린다.
function Shop.cleanWorn(raw: any): { [string]: string }
	local worn: { [string]: string } = {}
	if type(raw) == "table" then
		for _, slot in Shop.WORN do
			local item = Shop.item(raw[slot])
			if item and item.slot == slot then
				worn[slot] = item.id
			end
		end
	end
	return worn
end

----------------------------------------------------------------------------------------------------
-- 저장 칸: 꾸미기 한 벌(꼬리, 산 것, 도감의 상, 불꽃 색)

function Shop.looksOpen(owned: Owned): number
	return if owned[Shop.LOOKS] == true then Shop.MOST_LOOKS else Shop.FREE_LOOKS
end

-- 칸 번호를 저장의 이름으로. 빈 칸이 섞인 목록은 저장소를 그대로 오가지 못하므로 이름을 붙여 둔다.
local function nameOf(index: any, owned: Owned): string?
	if type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > Shop.looksOpen(owned) then
		return nil
	end
	return "L" .. index
end

function Shop.look(profile: Types.Profile, index: number): Types.Look?
	return profile.looks["L" .. index]
end

function Shop.saveLook(profile: Types.Profile, owned: Owned, index: any): (boolean, string)
	local name = nameOf(index, owned)
	if not name then
		return false, "쓸 수 없는 저장 칸입니다"
	end
	profile.looks[name] = {
		skin = profile.skin,
		shop = table.clone(profile.shop),
		wear = table.clone(profile.codex.wear),
		flame = profile.daily.flame,
	}
	return true, ""
end

-- 한 벌을 통째로 갈아입는다. 지금은 가지지 않은 것이 섞여 있으면 그것만 빠진다.
-- ownsSkin 은 놀이로 얻은 꼬리까지 아는 쪽(Rules)이 준다.
function Shop.wearLook(profile: Types.Profile, owned: Owned, index: any, ownsSkin: (string) -> boolean): (boolean, string)
	local name = nameOf(index, owned)
	local look = if name then profile.looks[name] else nil
	if not look then
		return false, "비어 있는 저장 칸입니다"
	end
	profile.skin = if ownsSkin(look.skin) then look.skin else "default"
	table.clear(profile.shop)
	for slot, id in look.shop do
		if owned[id] then
			profile.shop[slot] = id
		end
	end
	table.clear(profile.codex.wear)
	for slot, value in look.wear do
		Codex.wear(profile, slot, value)
	end
	if not Daily.pickFlame(profile, look.flame) then
		Daily.pickFlame(profile, Daily.OFF)
	end
	return true, ""
end

function Shop.cleanLooks(raw: any): { [string]: Types.Look }
	local looks: { [string]: Types.Look } = {}
	if type(raw) ~= "table" then
		return looks
	end
	for index = 1, Shop.MOST_LOOKS do
		local look = raw["L" .. index]
		if type(look) ~= "table" then
			continue
		end
		local wear: { [string]: number } = {}
		if type(look.wear) == "table" then
			for slot in Codex.SLOTS do
				local value = look.wear[slot]
				if type(value) == "number" and value % 1 == 0 then
					wear[slot] = value -- 가졌는지는 입을 때 본다
				end
			end
		end
		looks["L" .. index] = {
			skin = if type(look.skin) == "string" and #look.skin <= 30 then look.skin else "default",
			shop = Shop.cleanWorn(look.shop),
			wear = wear,
			flame = if type(look.flame) == "number" and look.flame % 1 == 0 then look.flame else 0,
		}
	end
	return looks
end

function Shop.copyLooks(looks: { [string]: Types.Look }): { [string]: Types.Look }
	local copy: { [string]: Types.Look } = {}
	for name, look in looks do
		copy[name] = { skin = look.skin, shop = table.clone(look.shop), wear = table.clone(look.wear), flame = look.flame }
	end
	return copy
end

----------------------------------------------------------------------------------------------------
-- 진열대에 놓이는 것

export type Trophy = { arrow: number, rare: number } -- arrow 화살 번호(1~120), rare 별난 빛(0 없음, 1 반짝, 2 무지개, 3 은하)

-- 내가 얻은 가장 귀한 화살 셋: 별난 화살(은하부터, 큰 몸통부터), 모자라면 최고 기록의 화살부터.
-- 다른 사람의 화면도 읽게 글자 하나로 적는다. 예: "4r3,10r1,27r0"
function Shop.trophies(profile: Types.Profile): string
	local list: { string } = {}
	for kind = #Codex.Rare, 1, -1 do
		for body = Config.TIERS, 1, -1 do
			if #list < Shop.TROPHIES and Codex.hasRare(profile, kind, body) then
				table.insert(list, string.format("%dr%d", body, kind))
			end
		end
	end
	local number = profile.best
	while #list < Shop.TROPHIES and number >= 1 do
		table.insert(list, number .. "r0")
		number -= 1
	end
	return table.concat(list, ",")
end

function Shop.readTrophies(text: any): { Trophy }
	local list: { Trophy } = {}
	if type(text) == "string" then
		for arrow, rare in string.gmatch(text, "(%d+)r(%d)") do
			if #list < Shop.TROPHIES then
				table.insert(list, {
					arrow = math.clamp(tonumber(arrow) or 1, 1, Config.MAX_STAGE),
					rare = math.clamp(tonumber(rare) or 0, 0, #Codex.Rare),
				})
			end
		end
	end
	return list
end

return Shop
