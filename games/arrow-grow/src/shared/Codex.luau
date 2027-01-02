--!strict
-- 도감: 다섯 판, 102칸, 열다섯 줄. 한 줄을 채우면 작은 영구 힘과, 눈에 보이는 상 하나를 준다.
--   깊은 화살 여섯 줄(11번부터 여섯 개씩. 상은 재질 활) / 별난 화살 세 줄(반짝·무지개·은하 × 몸통 열)
--   / 보스 두 줄(만남, 50마리 × 몸통 열) / 빛 세 줄(네 단계씩) / 거인 한 줄(거인의 돌)
-- 재질·보스·빛은 이미 적혀 있는 기록에서 셈하므로 저장하지 않는다. 팔지 않는다. 놀이로만 채운다.
-- Formulas 가 이 모듈을 쓰므로 여기서는 Formulas 를 부르지 않는다.

local Beyond = require(script.Parent:WaitForChild("Beyond"))
local Config = require(script.Parent:WaitForChild("Config"))
local Types = require(script.Parent:WaitForChild("Types"))

local Codex = {}

Codex.PER_LINE = 0.03 -- 한 줄이 주는 힘과 골드. 열다섯 줄이면 저마다 +45%
Codex.FINISHES = #Config.Deep.finishes
Codex.BOSS_MANY = 50 -- 보스 판의 둘째 줄: 이만큼 잡는다
Codex.LIGHTS = 4 -- 빛 한 줄의 칸 수
Codex.LIGHT_LINES = Config.LIGHT_MAX // Codex.LIGHTS
Codex.STONES = { 1, 5, 15, 40 } -- 거인 줄: 거인의 돌을 이만큼 모은다. 작은 거인상이 그때마다 자란다
Codex.OFF = -1 -- 상을 꺼 둔 것. 0은 "가장 좋은 것을 저절로"

-- 별난 화살. chance 는 보스 한 마리마다의 확률, most 는 "많아야 이만큼 안에"다. 둘 다 도감에 그대로 적는다.
export type RareDef = { name: string, chance: number, most: number }
Codex.Rare = {
	{ name = "반짝", chance = 1 / 150, most = 300 },
	{ name = "무지개", chance = 1 / 1000, most = 2000 },
	{ name = "은하", chance = 1 / 8000, most = 12000 },
} :: { RareDef }

-- 눈에 보이는 상. 요청 이름이자 저장하는 이름이다. 값은 몇 번째 것까지 고를 수 있는가.
Codex.SLOTS = {
	bow = Codex.FINISHES, -- 활의 재질
	glow = #Codex.Rare, -- 쏘는 화살의 빛
	sky = #Codex.Rare, -- 섬의 하늘
	heads = 1, -- 보스 머리 조각상
	floor = Codex.LIGHT_LINES, -- 발밑 무늬
	statue = 1, -- 작은 거인상
} :: { [string]: number }

local FIRST, BODIES = Config.Deep.firstBody, Config.TIERS
local PER_FINISH = BODIES - FIRST + 1
local FULL = 2 ^ BODIES - 1
local MAX_COUNT = 9007199254740991

export type Cell = { name: string, done: boolean }
export type Line = {
	id: number, -- 1~15
	board: string, -- "finish" | "rare" | "boss" | "light" | "giant"
	index: number, -- 그 판에서 몇 번째 줄인가
	title: string,
	cells: { Cell },
	have: number,
	slot: string, -- 이 줄의 상을 켜고 끄는 자리
	reward: string,
}

----------------------------------------------------------------------------------------------------
-- 저장하는 것

function Codex.new(): Types.Codex
	return {
		deep = table.create(BODIES, 0),
		rare = table.create(#Codex.Rare, 0),
		left = { Codex.Rare[1].most, Codex.Rare[2].most, Codex.Rare[3].most },
		wear = {},
		far = table.create(Beyond.LAST - BODIES, 0),
	}
end

local function int(value: any, min: number, max: number, fallback: number): number
	if type(value) ~= "number" or value ~= value then
		return fallback
	end
	return math.clamp(math.floor(value), min, max)
end

-- 저장소에서 읽은 것을 올바른 모양으로 고친다. 도감이 없던 때의 저장이면 11번 이상에서 잡은 보스를 여섯 몸통에 고루 나눠 준다.
function Codex.clean(raw: any, deepKills: number): Types.Codex
	local codex = Codex.new()
	if type(raw) ~= "table" then
		for body = FIRST, BODIES do
			codex.deep[body] = deepKills // PER_FINISH
		end
		return codex
	end
	local deep = if type(raw.deep) == "table" then raw.deep else {}
	for body = FIRST, BODIES do
		codex.deep[body] = int(deep[body], 0, MAX_COUNT, 0)
	end
	local far = if type(raw.far) == "table" then raw.far else {}
	for index in codex.far do
		codex.far[index] = int(far[index], 0, MAX_COUNT, 0)
	end
	local rare = if type(raw.rare) == "table" then raw.rare else {}
	local left = if type(raw.left) == "table" then raw.left else {}
	for kind, def in Codex.Rare do
		codex.rare[kind] = int(rare[kind], 0, FULL, 0)
		codex.left[kind] = int(left[kind], 1, def.most, def.most)
	end
	if type(raw.wear) == "table" then
		for slot, most in Codex.SLOTS do
			local value = int(raw.wear[slot], Codex.OFF, most, 0)
			if value ~= 0 then
				codex.wear[slot] = value
			end
		end
	end
	return codex
end

function Codex.copy(codex: Types.Codex): Types.Codex
	return {
		deep = table.clone(codex.deep),
		rare = table.clone(codex.rare),
		left = table.clone(codex.left),
		wear = table.clone(codex.wear),
		far = table.clone(codex.far),
	}
end

----------------------------------------------------------------------------------------------------
-- 칸과 줄

-- 그 칸의 보스를 이제까지 잡은 수. 짝인 새 보스(11번은 1번 칸, 20번은 10번 칸)도 함께 센다.
function Codex.bossKills(profile: Types.Profile, body: number): number
	return profile.kills[body] + profile.codex.deep[body] + profile.codex.far[body]
end

-- 별난 화살과 보스의 칸은 몸통 열 가지다. 11~20번 몸통은 열을 뺀 번호와 짝이 되어 그 칸을 함께 쓴다.
function Codex.cellOf(body: number): number
	return if body > BODIES then body - BODIES else body
end

function Codex.hasRare(profile: Types.Profile, kind: number, body: number): boolean
	return bit32.btest(profile.codex.rare[kind] or 0, 2 ^ (Codex.cellOf(body) - 1))
end

-- 도감은 첫 별난 화살을 얻은 때부터 보인다. 그 전의 칸은 조용히 찬다.
function Codex.open(profile: Types.Profile): boolean
	for kind in Codex.Rare do
		if profile.codex.rare[kind] > 0 then
			return true
		end
	end
	return false
end

-- 그 줄이 다 찼는가.
function Codex.finishFull(profile: Types.Profile, finish: number): boolean
	return profile.best >= Config.TIERS + PER_FINISH * finish
end

function Codex.rareFull(profile: Types.Profile, kind: number): boolean
	return profile.codex.rare[kind] == FULL
end

function Codex.bossFull(profile: Types.Profile, index: number): boolean
	local need = if index == 1 then 1 else Codex.BOSS_MANY
	for body = 1, BODIES do
		if Codex.bossKills(profile, body) < need then
			return false
		end
	end
	return true
end

function Codex.lightFull(profile: Types.Profile, index: number): boolean
	return profile.peak >= Config.Light[index * Codex.LIGHTS].need
end

-- 작은 거인상이 얼마나 자랐는가(0~4).
function Codex.statue(profile: Types.Profile): number
	local size = 0
	for index, need in Codex.STONES do
		if profile.giant.stones >= need then
			size = index
		end
	end
	return size
end

-- 다 채운 줄의 수(0~15).
function Codex.full(profile: Types.Profile): number
	local count = 0
	for finish = 1, Codex.FINISHES do
		count += if Codex.finishFull(profile, finish) then 1 else 0
	end
	for kind in Codex.Rare do
		count += if Codex.rareFull(profile, kind) then 1 else 0
	end
	for index = 1, 2 do
		count += if Codex.bossFull(profile, index) then 1 else 0
	end
	for index = 1, Codex.LIGHT_LINES do
		count += if Codex.lightFull(profile, index) then 1 else 0
	end
	count += if Codex.statue(profile) == #Codex.STONES then 1 else 0
	return count
end

-- 도감이 힘과 골드에 곱하는 배수. 어림없이 1.5배 아래다(모두 채워도 1.45).
function Codex.scale(profile: Types.Profile): number
	return 1 + Codex.PER_LINE * Codex.full(profile)
end

local function reward(text: string): string
	return string.format("%s · 힘과 골드 +%d%%", text, Codex.PER_LINE * 100 + 0.5)
end

-- 도감 창에 그릴 열다섯 줄.
function Codex.lines(profile: Types.Profile): { Line }
	local lines: { Line } = {}
	local function add(board: string, index: number, title: string, slot: string, prize: string, cells: { Cell })
		local have = 0
		for _, cell in cells do
			have += if cell.done then 1 else 0
		end
		table.insert(lines, {
			id = #lines + 1,
			board = board,
			index = index,
			title = title,
			cells = cells,
			have = have,
			slot = slot,
			reward = reward(prize),
		})
	end
	for finish, name in Config.Deep.finishes do
		local cells: { Cell } = {}
		for i = 1, PER_FINISH do
			local number = Config.TIERS + (finish - 1) * PER_FINISH + i
			local body, kind = Beyond.look(number)
			local new = Beyond.def(body)
			local short = if new then new.short else Config.Arrows[body].short
			cells[i] = {
				name = if kind > 0 then Config.Deep.finishes[kind] .. " " .. short else short,
				done = profile.best >= number,
			}
		end
		local from = Config.TIERS + (finish - 1) * PER_FINISH
		add("finish", finish, string.format("%d~%d번 화살", from + 1, from + PER_FINISH), "bow", name .. " 활", cells)
	end
	for kind, def in Codex.Rare do
		local cells: { Cell } = {}
		for body = 1, BODIES do
			cells[body] = { name = Config.Arrows[body].short, done = Codex.hasRare(profile, kind, body) }
		end
		add("rare", kind, def.name .. " 별난 화살", "sky", def.name .. " 하늘", cells)
	end
	for index, title in { "보스 만나기", string.format("보스 %d마리씩", Codex.BOSS_MANY) } do
		local need = if index == 1 then 1 else Codex.BOSS_MANY
		local cells: { Cell } = {}
		for body = 1, BODIES do
			cells[body] = { name = Config.Stages[body].bossName, done = Codex.bossKills(profile, body) >= need }
		end
		add("boss", index, title, "heads", if index == 1 then "보스 머리 조각상" else "황금 머리 조각상", cells)
	end
	for index = 1, Codex.LIGHT_LINES do
		local cells: { Cell } = {}
		for i = 1, Codex.LIGHTS do
			local light = Config.Light[(index - 1) * Codex.LIGHTS + i]
			cells[i] = { name = light.name, done = profile.peak >= light.need }
		end
		add(
			"light",
			index,
			string.format("빛 %d~%d", (index - 1) * Codex.LIGHTS + 1, index * Codex.LIGHTS),
			"floor",
			"발밑 무늬",
			cells
		)
	end
	local stones: { Cell } = {}
	for index, need in Codex.STONES do
		stones[index] = { name = string.format("돌 %d개", need), done = profile.giant.stones >= need }
	end
	add("giant", 1, "거인의 돌", "statue", "작은 거인상", stones)
	return lines
end

-- 채운 칸과 모든 칸.
function Codex.count(lines: { Line }): (number, number)
	local have, all = 0, 0
	for _, line in lines do
		have += line.have
		all += #line.cells
	end
	return have, all
end

-- 거의 찬 줄이 맨 위다. 다 찬 줄은 맨 아래로 간다.
function Codex.order(lines: { Line }): { Line }
	local sorted = table.clone(lines)
	local function rate(line: Line): number
		return if line.have >= #line.cells then -1 else line.have / #line.cells
	end
	table.sort(sorted, function(a: Line, b: Line): boolean
		local ra, rb = rate(a), rate(b)
		return if ra ~= rb then ra > rb else a.id < b.id
	end)
	return sorted
end

----------------------------------------------------------------------------------------------------
-- 보스를 잡았을 때

-- 아직 없는 몸통 하나를 고른다. 지금 잡은 보스의 몸통이 비어 있으면 그것이다(들고 있는 화살에 바로 빛이 붙는다).
local function missing(mask: number, body: number, roll: () -> number): number
	if not bit32.btest(mask, 2 ^ (body - 1)) then
		return body
	end
	local empty: { number } = {}
	for other = 1, BODIES do
		if not bit32.btest(mask, 2 ^ (other - 1)) then
			table.insert(empty, other)
		end
	end
	return empty[math.min(#empty, math.floor(roll() * #empty) + 1)]
end

-- 잡은 보스를 적고 별난 화살을 굴린다. front 는 맨 앞(가진 가장 좋은 화살)의 성인가. 낮은 성에서는 나오지 않는다.
-- 얻은 것의 종류(없으면 0)와 몸통을 돌려준다. 한 마리가 둘을 주지는 않고, 겹치면 나머지는 다음 보스가 꼭 준다.
function Codex.kill(
	profile: Types.Profile,
	body: number,
	deep: boolean,
	front: boolean,
	roll: () -> number,
	luck: number?
): (number, number)
	local codex = profile.codex
	if body > BODIES then
		codex.far[body - BODIES] += 1 -- 새 보스는 따로 적고, 셀 때 짝인 칸에 더한다(bossKills)
	elseif deep then
		codex.deep[body] += 1
	end
	if not front then
		return 0, 0
	end
	local got, gotBody = 0, 0
	local dice = roll() / (luck or 1) -- luck 은 확률에 곱하는 배수(별난 눈). 한 번만 굴려 은하, 무지개, 반짝의 몫을 차례로 나눈다
	for kind = #Codex.Rare, 1, -1 do
		local def = Codex.Rare[kind]
		if codex.rare[kind] ~= FULL then
			codex.left[kind] -= 1
			if codex.left[kind] <= 0 or (dice >= 0 and dice < def.chance) then
				if got == 0 then
					got, gotBody = kind, missing(codex.rare[kind], Codex.cellOf(body), roll)
					codex.rare[kind] += 2 ^ (gotBody - 1)
					codex.left[kind] = def.most
				else
					codex.left[kind] = 1
				end
			end
		end
		dice -= def.chance
	end
	return got, gotBody
end

----------------------------------------------------------------------------------------------------
-- 눈에 보이는 상

-- 그 자리의 value 번째 상을 가졌는가. 빛은 한 칸만 있어도 켤 수 있다.
function Codex.earned(profile: Types.Profile, slot: string, value: number): boolean
	if slot == "bow" then
		return Codex.finishFull(profile, value)
	elseif slot == "glow" then
		return profile.codex.rare[value] > 0
	elseif slot == "sky" then
		return Codex.rareFull(profile, value)
	elseif slot == "floor" then
		return Codex.lightFull(profile, value)
	elseif slot == "statue" then
		return profile.giant.stones > 0
	end
	return slot == "heads"
end

-- 지금 보이는 상(0이면 없음). 고르지 않았으면 가진 것 가운데 가장 좋은 것.
function Codex.shown(profile: Types.Profile, slot: string): number
	local chosen = profile.codex.wear[slot] or 0
	if chosen == Codex.OFF then
		return 0
	elseif chosen > 0 and Codex.earned(profile, slot, chosen) then
		return chosen
	end
	for value = Codex.SLOTS[slot], 1, -1 do
		if Codex.earned(profile, slot, value) then
			return value
		end
	end
	return 0
end

-- 그 몸통의 화살을 쏠 때 나는 빛(0이면 없음). 가진 몸통에만 붙는다.
function Codex.glowOf(profile: Types.Profile, body: number): number
	local chosen = profile.codex.wear.glow or 0
	if chosen == Codex.OFF then
		return 0
	elseif chosen > 0 then
		return if Codex.hasRare(profile, chosen, body) then chosen else 0
	end
	for kind = #Codex.Rare, 1, -1 do
		if Codex.hasRare(profile, kind, body) then
			return kind
		end
	end
	return 0
end

-- 상을 고른다. 0은 저절로, OFF 는 끄기.
function Codex.wear(profile: Types.Profile, slot: any, value: any): boolean
	local most = if type(slot) == "string" then Codex.SLOTS[slot] else nil
	if not most or type(value) ~= "number" or value % 1 ~= 0 or value < Codex.OFF or value > most then
		return false
	end
	if value > 0 and not Codex.earned(profile, slot, value) then
		return false
	end
	if value == 0 then
		profile.codex.wear[slot] = nil
	else
		profile.codex.wear[slot] = value
	end
	return true
end

return Codex
