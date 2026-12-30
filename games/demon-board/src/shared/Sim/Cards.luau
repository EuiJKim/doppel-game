--!strict
-- 강화 카드 15장(1단계): 탑마다 3장, 벽 2장, 마왕 대응 1장. 효과는 모두 수정자다.
-- 습격을 막을 때마다 사람마다 3장을 받아 1장을 고른다. 고른 카드는 판 전체에 붙는다.
-- 뽑기 규칙(docs/design-review.md 3.3): 3장 중 1장은 지금 지은 탑의 카드, 희귀도마다 확률, 같은 카드는 판에서 한 번만.

local Mods = require(script.Parent:WaitForChild("Mods"))
local Rng = require(script.Parent:WaitForChild("Rng"))

local Cards = {}

export type Card = {
	id: string,
	name: string,
	rarity: string, -- "common" | "rare" | "epic"
	about: string, -- 붙는 곳: 탑 종류, "wall", "demon"
	text: string, -- 설명(짧게)
	mods: { Mods.Mod },
	gold: number?, -- 고르면 바로 받는 골드(채움용 카드)
}

local function tower(kind: string, stat: string, op: string, value: number): Mods.Mod
	return { target = "tower", kind = kind, stat = stat, op = op, value = value }
end
local function flag(stat: string, value: number): Mods.Mod
	return { target = "flag", stat = stat, op = "add", value = value }
end

Cards.RARITY_NAME = { common = "일반", rare = "희귀", epic = "영웅" }
-- 희귀도별 확률(백분율)과 습격 번호마다 영웅이 느는 양.
Cards.WEIGHT = { common = 58, rare = 30, epic = 12 }
Cards.EPIC_PER_WAVE = 2

Cards.LIST = {
	{
		id = "split",
		name = "갈래 화살",
		rarity = "common",
		about = "arrow",
		text = "화살이 옆의 적 둘에게도 날아간다",
		mods = { flag("arrowMulti", 2) },
	},
	{
		id = "quick",
		name = "달아오른 활",
		rarity = "rare",
		about = "arrow",
		text = "화살탑이 25% 더 빨리 쏜다",
		mods = { tower("arrow", "cooldown", "mul", 0.8) },
	},
	{
		id = "pierce",
		name = "꿰는 살",
		rarity = "epic",
		about = "arrow",
		text = "화살이 철갑을 뚫는다. 철갑병의 상성 탑이 된다",
		mods = { { target = "resist", kind = "armor/arrow", stat = "x", op = "set", value = 1.25 } },
	},
	{
		id = "powder",
		name = "큰 화약",
		rarity = "common",
		about = "cannon",
		text = "폭발 범위 +30%",
		mods = { tower("cannon", "splash", "mul", 1.3) },
	},
	{
		id = "shrapnel",
		name = "파편탄",
		rarity = "rare",
		about = "cannon",
		text = "폭발로 죽은 적이 작은 폭발을 낸다",
		mods = { flag("shrapnel", 0.5) },
	},
	{
		id = "quake",
		name = "지진포",
		rarity = "epic",
		about = "cannon",
		text = "포탄이 두 배 빠르고, 맞은 적이 잠깐 멈춘다. 질주병의 상성 탑이 된다",
		mods = {
			tower("cannon", "shell", "mul", 0.5),
			flag("stun", 0.6),
			{ target = "resist", kind = "runner/cannon", stat = "x", op = "set", value = 1.25 },
		},
	},
	{
		id = "frost",
		name = "서리 겹침",
		rarity = "common",
		about = "magic",
		text = "마법탑이 적을 더 느리게 만든다",
		mods = { tower("magic", "slow", "mul", 0.7), tower("magic", "slowMax", "mul", 0.7) },
	},
	{
		id = "curse",
		name = "저주 표식",
		rarity = "rare",
		about = "magic",
		text = "마법에 맞은 적은 피해를 25% 더 받는다",
		mods = { flag("curse", 0.25) },
	},
	{
		id = "chain",
		name = "번개 사슬",
		rarity = "epic",
		about = "magic",
		text = "마법이 적 셋에게 더 튄다",
		mods = { flag("chain", 3) },
	},
	{
		id = "crit",
		name = "급소",
		rarity = "common",
		about = "sniper",
		text = "저격탑이 세 발째마다 세 배로 쏜다",
		mods = { flag("crit", 3) },
	},
	{
		id = "bounty",
		name = "현상금",
		rarity = "rare",
		about = "sniper",
		text = "저격탑으로 잡으면 골드 세 배",
		mods = { flag("sniperBounty", 2) },
	},
	{
		id = "execute",
		name = "처형",
		rarity = "epic",
		about = "sniper",
		text = "저격탑에 맞고 체력이 30% 아래면 죽는다",
		mods = { flag("execute", 0.3) },
	},
	{
		id = "spikes",
		name = "가시 벽",
		rarity = "common",
		about = "wall",
		text = "벽 옆을 지나는 적이 피해를 받는다",
		mods = { flag("spikes", 4) },
	},
	{
		id = "mazelord",
		name = "미로의 주인",
		rarity = "rare",
		about = "wall",
		text = "길이 열 칸 길어질 때마다 모든 탑 피해 +6%",
		mods = { flag("mazeLord", 0.06) },
	},
	{
		id = "backfire",
		name = "맞불",
		rarity = "epic",
		about = "demon",
		text = "선언된 유닛에게 모든 탑 피해 +35%",
		mods = { flag("vsDeclared", 0.35) },
	},
} :: { Card }

-- 카드가 모자랄 때 나오는 채움 카드(늘 쓸모가 있다).
Cards.FILLER =
	{ id = "purse", name = "골드 주머니", rarity = "common", about = "gold", text = "골드 +40", mods = {}, gold = 40 } :: Card

-- 처음 하는 사람의 첫 카드 석 장(각본).
Cards.FIRST = { "split", "shrapnel", "chain" }

local byId: { [string]: Card } = { purse = Cards.FILLER }
for _, card in Cards.LIST do
	byId[card.id] = card
end

function Cards.get(id: any): Card?
	return if type(id) == "string" then byId[id] else nil
end

-- 지금 판에서 이 카드가 쓸모 있는가(붙을 탑이나 벽이 하나라도 있는가).
function Cards.useful(card: Card, counts: { [string]: number }): boolean
	if card.about == "demon" or card.about == "gold" then
		return true
	end
	return (counts[card.about] or 0) > 0
end

local function rarityRoll(rng: Rng.Rng, wave: number): string
	local epic = Cards.WEIGHT.epic + Cards.EPIC_PER_WAVE * wave
	local rare = Cards.WEIGHT.rare
	local roll = Rng.unit(rng) * (Cards.WEIGHT.common + rare + epic)
	if roll < epic then
		return "epic"
	elseif roll < epic + rare then
		return "rare"
	end
	return "common"
end

-- 석 장을 뽑는다. taken[id] = 이미 고른 카드. counts = 탑 종류별 지은 수(벽 포함).
-- 첫 장은 지은 탑의 카드에서 뽑는다. 뽑을 것이 모자라면 채움 카드가 나온다.
function Cards.draw(rng: Rng.Rng, wave: number, taken: { [string]: boolean }, counts: { [string]: number }): { string }
	local out: { string } = {}
	local used: { [string]: boolean } = {}
	local function candidates(rarity: string?, usefulOnly: boolean): { Card }
		local list = {}
		for _, card in Cards.LIST do
			if taken[card.id] or used[card.id] then
				continue
			end
			if rarity and card.rarity ~= rarity then
				continue
			end
			if usefulOnly and not (Cards.useful(card, counts) and card.about ~= "demon") then
				continue
			end
			table.insert(list, card)
		end
		return list
	end
	local function take(usefulOnly: boolean)
		local rarity = rarityRoll(rng, wave)
		local list = candidates(rarity, usefulOnly)
		if #list == 0 then
			list = candidates(nil, usefulOnly)
		end
		if #list == 0 and usefulOnly then
			list = candidates(nil, false)
		end
		if #list == 0 then
			table.insert(out, Cards.FILLER.id)
			return
		end
		local card = Rng.pick(rng, list)
		used[card.id] = true
		table.insert(out, card.id)
	end
	take(true)
	take(false)
	take(false)
	return out
end

return Cards
