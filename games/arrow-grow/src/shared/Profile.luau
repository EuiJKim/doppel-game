--!strict
-- 저장되는 진행 자료를 만들고, 불러온 자료가 망가져 있어도 안전한 모양으로 고친다.

local Codex = require(script.Parent:WaitForChild("Codex"))
local Config = require(script.Parent:WaitForChild("Config"))
local Daily = require(script.Parent:WaitForChild("Daily"))
local Formulas = require(script.Parent:WaitForChild("Formulas"))
local Pace = require(script.Parent:WaitForChild("Pace"))
local Shop = require(script.Parent:WaitForChild("Shop"))
local Skills = require(script.Parent:WaitForChild("Skills"))
local Types = require(script.Parent:WaitForChild("Types"))

type Profile = Types.Profile

local Profile = {}

Profile.MAX_NUMBER = 1e200 -- 골드와 힘의 끝. 무한대가 되지 않게 여기서 멈춘다
local MAX_COUNT = 9007199254740991 -- 횟수의 끝(2^53 - 1). 이 안에서는 1씩 정확히 센다
local MAX_LEVEL = 1000 -- 끝이 없는 강화의 끝
local MAX_LEAP = 1e30 -- 한 판에 뛰어넘어 얻는 힘의 끝. 실제로는 닿지 않는다
local MAX_DAY = 1e7 -- 이보다 뒤의 날짜는 망가진 값이다(Daily 와 같다)
local MAX_AWAY = 1e9 -- 비운 시간의 끝(초)
Profile.MAX_RAMPAGE = 1 + 2 * 2 + Config.Leap.bosses[3] -- 한 방에 무너뜨리기로 남을 수 있는 가장 큰 수

local function numberArray(value: number): { number }
	local list = table.create(Config.TIERS, value)
	return list
end

local function boolArray(value: boolean): { boolean }
	local list = table.create(Config.TIERS, value)
	return list
end

function Profile.new(): Profile
	local owned = boolArray(false)
	owned[1] = true
	local profile: Profile = {
		v = Config.SAVE_VERSION,
		gold = 0,
		mats = numberArray(0),
		owned = owned,
		enh = numberArray(0),
		equipped = 1,
		speedLv = 0,
		critLv = 0,
		stormLv = 0,
		gates = boolArray(false),
		kills = numberArray(0),
		pity = numberArray(0),
		skins = { "default" },
		skin = "default",
		seconds = 0,
		calm = false,
		goldenSeen = false,
		tier = 0,
		tierEnh = 0,
		tierMats = 0,
		tierPity = 0,
		tierAt = 0,
		tierGate = 0,
		deepKills = 0,
		tailPity = 0,
		powerLv = 0,
		magnetLv = 0,
		rebirths = 0,
		record = Config.Rebirth.startRecord,
		best = 1,
		stars = 0,
		starLv = {},
		wear = 0,
		peak = 0,
		autoFire = false,
		pace = Pace.new(),
		paceNow = Pace.new(),
		frag = 0,
		crystals = 0,
		blastLv = 0,
		eyeLv = 0,
		finaleLv = 0,
		load = { wagon = Config.Field.wagon.load, rock = Config.Field.rock.load }, -- 처음에는 가득 차 있다
		loadAt = 0,
		codex = Codex.new(),
		daily = Daily.new(),
		giant = { stones = 0, id = 0, paid = 0, done = false },
		shop = {},
		looks = {},
		level = 1,
		xp = 0,
		skills = {},
		leapWait = { 0, 0 },
		leaps = { 0, 0 },
		leapt = 0,
		lead = 0,
		leapPower = 1,
		rampage = 0,
		plant = 0,
		plantDay = 0,
		away = 0,
		rushLeft = 0,
		gift = 0,
	}
	profile.peak = Formulas.dps(profile)
	return profile
end

-- 아주 커질 수 있는 수(골드, 힘). 저장할 때는 글자로 적으므로 글자도 읽는다. 무한대와 숫자가 아닌 것은 거른다.
local function cleanBig(value: any): number
	local n = if type(value) == "string" then tonumber(value) else value
	if type(n) ~= "number" or n ~= n or n == math.huge or n < 0 then
		return 0
	end
	return math.min(n, Profile.MAX_NUMBER)
end

local function cleanInt(value: any, min: number, max: number, fallback: number): number
	if type(value) ~= "number" or value ~= value then
		return fallback
	end
	return math.clamp(math.floor(value), min, max)
end

local function cleanReal(value: any, max: number, fallback: number): number
	if type(value) ~= "number" or value ~= value then
		return fallback
	end
	return math.clamp(value, 0, max)
end

local function cleanIntArray(value: any, min: number, max: number): { number }
	local list = numberArray(min)
	if type(value) == "table" then
		for i = 1, Config.TIERS do
			list[i] = cleanInt(value[i], min, max, min)
		end
	end
	return list
end

local function cleanBoolArray(value: any): { boolean }
	local list = boolArray(false)
	if type(value) == "table" then
		for i = 1, Config.TIERS do
			list[i] = value[i] == true
		end
	end
	return list
end

function Profile.skinDef(id: string): Types.SkinDef?
	for _, def in Config.Skins do
		if def.id == id then
			return def
		end
	end
	return nil
end

-- 이번 판에 가진 가장 높은 화살 번호.
function Profile.bestOwned(profile: Profile): number
	if profile.tier > Config.TIERS then
		return profile.tier
	end
	local best = 1
	for i = 1, Config.TIERS do
		if profile.owned[i] then
			best = i
		end
	end
	return best
end

-- n번 화살을 들 수 있는가. 10번을 넘으면 지금 번호만 남아 있다.
function Profile.owns(profile: Profile, n: number): boolean
	if n <= Config.TIERS then
		return profile.owned[n] == true
	end
	return n == profile.tier
end

function Profile.hasEarnedSkin(profile: Profile, id: string): boolean
	return table.find(profile.skins, id) ~= nil
end

-- 저장한 판이 지금 서버의 판보다 높은가. 높으면 모르는 내용이 들어 있을 수 있으므로 덮어쓰면 안 된다.
function Profile.isNewer(raw: any): boolean
	return type(raw) == "table" and type(raw.v) == "number" and raw.v > Config.SAVE_VERSION
end

-- 2판(v = 2)까지의 저장에는 환생이 없다. 가진 것은 그대로 두고, 기차 이상을 가진 사람은 바로 환생할 수 있게 한다.
-- 1판(v = 1) 저장도 그대로 읽힌다: 화살과 성이 늘어난 칸은 비어 있고, 없던 강화는 0이다.
-- 저장소에서 읽은 값을 받아 올바른 자료로 돌려준다. nil이거나 모양이 이상하면 새 자료를 준다.
function Profile.sanitize(raw: any): Profile
	local profile = Profile.new()
	if type(raw) ~= "table" then
		return profile
	end

	profile.gold = math.floor(cleanBig(raw.gold))
	profile.mats = cleanIntArray(raw.mats, 0, MAX_COUNT)
	profile.owned = cleanBoolArray(raw.owned)
	profile.owned[1] = true
	profile.enh = cleanIntArray(raw.enh, 0, Config.Enhance.maxLevel)
	profile.speedLv = cleanInt(raw.speedLv, 0, Config.Speed.maxLevel, 0)
	profile.critLv = cleanInt(raw.critLv, 0, Config.Crit.maxLevel, 0)
	profile.stormLv = cleanInt(raw.stormLv, 0, Config.Storm.maxLevel, 0)
	profile.gates = cleanBoolArray(raw.gates)
	profile.kills = cleanIntArray(raw.kills, 0, MAX_COUNT)
	profile.pity = cleanIntArray(raw.pity, 0, MAX_COUNT)
	profile.seconds = cleanInt(raw.seconds, 0, MAX_COUNT, 0)
	profile.calm = raw.calm == true
	profile.goldenSeen = raw.goldenSeen == true

	local tier = cleanInt(raw.tier, 0, Config.MAX_STAGE, 0)
	profile.tier = if tier > Config.TIERS then tier else 0
	if profile.tier > 0 then
		profile.tierEnh = cleanInt(raw.tierEnh, 0, Config.Enhance.maxLevel, 0)
		profile.tierMats = cleanInt(raw.tierMats, 0, MAX_COUNT, 0)
		profile.tierPity = cleanInt(raw.tierPity, 0, MAX_COUNT, 0)
	end
	local top = math.max(Config.TIERS, profile.tier)
	profile.tierGate = cleanInt(raw.tierGate, 0, top, 0)
	profile.deepKills = cleanInt(raw.deepKills, 0, MAX_COUNT, 0)
	profile.tailPity = cleanInt(raw.tailPity, 0, MAX_COUNT, 0)
	profile.codex = Codex.clean(raw.codex, profile.deepKills)
	profile.daily = Daily.clean(raw.daily)
	if type(raw.giant) == "table" then
		profile.giant.stones = cleanInt(raw.giant.stones, 0, MAX_COUNT, 0)
		profile.giant.id = cleanReal(raw.giant.id, MAX_COUNT, 0)
		profile.giant.paid = cleanReal(raw.giant.paid, 1, 0)
		profile.giant.done = raw.giant.done == true
	end
	profile.powerLv = cleanInt(raw.powerLv, 0, MAX_LEVEL, 0)
	profile.magnetLv = cleanInt(raw.magnetLv, 0, MAX_LEVEL, 0)
	profile.rebirths = cleanInt(raw.rebirths, 0, MAX_COUNT, 0)
	profile.record = cleanInt(raw.record, Config.Rebirth.startRecord, Config.MAX_STAGE, Config.Rebirth.startRecord)
	profile.best = math.max(cleanInt(raw.best, 1, Config.MAX_STAGE, 1), Profile.bestOwned(profile))
	profile.stars = cleanInt(raw.stars, 0, MAX_COUNT, 0)
	if type(raw.starLv) == "table" then
		for _, def in Config.Stars do
			local level = cleanInt(raw.starLv[def.id], 0, MAX_LEVEL, 0)
			if level > 0 then
				profile.starLv[def.id] = level
			end
		end
	end
	profile.autoFire = raw.autoFire == true
	profile.pace = Pace.clean(raw.pace)
	profile.paceNow = Pace.clean(raw.paceNow)
	-- 옛 저장에는 없다: 지금부터 센다. 이번 판보다 뒤일 수는 없다.
	local played = Pace.seconds(profile)
	profile.tierAt = cleanInt(raw.tierAt, 0, played, played)
	profile.frag = cleanInt(raw.frag, 0, MAX_COUNT, 0)
	profile.crystals = cleanInt(raw.crystals, 0, MAX_COUNT, 0)
	profile.blastLv = cleanInt(raw.blastLv, 0, MAX_LEVEL, 0)
	profile.eyeLv = cleanInt(raw.eyeLv, 0, MAX_LEVEL, 0)
	profile.finaleLv = cleanInt(raw.finaleLv, 0, Config.Finale.maxLevel, 0)
	if type(raw.load) == "table" then
		profile.load.wagon = cleanReal(raw.load.wagon, Config.Field.wagon.awayLoad, Config.Field.wagon.load)
		profile.load.rock = cleanReal(raw.load.rock, Config.Field.rock.load, Config.Field.rock.load)
	end
	profile.loadAt = cleanReal(raw.loadAt, MAX_COUNT, 0)

	local old = type(raw.v) ~= "number" or raw.v < 3
	if old then
		-- 2판에서는 10번 성의 횟수가 별똥별 꼬리의 것이었다. 3판에서 그 칸은 11번 화살의 것이다.
		profile.tailPity = profile.pity[Config.TIERS]
		profile.pity[Config.TIERS] = 0
	end
	local need = Formulas.wearNeed(profile.rebirths)
	profile.wear = cleanInt(raw.wear, 0, need, 0)
	if old and Profile.bestOwned(profile) >= Config.Rebirth.tier then
		profile.wear = need
	end

	local equipped = cleanInt(raw.equipped, 1, Config.MAX_STAGE, 1)
	if not Profile.owns(profile, equipped) then
		equipped = Profile.bestOwned(profile)
	end
	profile.equipped = equipped

	-- 스킨은 설정에 있는 것 가운데 게임 안에서 얻는 것만 저장 자료로 인정한다.
	local skins = { "default" }
	if type(raw.skins) == "table" then
		for _, id in raw.skins do
			if type(id) == "string" and id ~= "default" and not table.find(skins, id) then
				local def = Profile.skinDef(id)
				if def and def.source == "boss" then
					table.insert(skins, id)
				end
			end
		end
	end
	profile.skins = skins

	local skin = raw.skin
	if type(skin) == "string" and Profile.skinDef(skin) then
		profile.skin = skin
	end
	profile.shop = Shop.cleanWorn(raw.shop)
	profile.looks = Shop.cleanLooks(raw.looks)

	-- 5판부터 있다. 그 앞의 저장은 1레벨에서 시작한다.
	profile.level = cleanInt(raw.level, 1, Config.Level.max, 1)
	profile.xp = cleanInt(raw.xp, 0, Skills.need(profile.level) - 1, 0)
	profile.skills = Skills.clean(raw.skills, profile.level)
	for index = 1, 2 do
		profile.leapWait[index] = cleanInt(type(raw.leapWait) == "table" and raw.leapWait[index], 0, MAX_COUNT, 0)
		profile.leaps[index] = cleanInt(type(raw.leaps) == "table" and raw.leaps[index], 0, MAX_COUNT, 0)
	end
	profile.leapt = cleanInt(raw.leapt, 0, Config.MAX_STAGE, 0)
	profile.lead = cleanInt(raw.lead, 0, math.max(0, profile.best - 1), 0)
	profile.leapPower = math.max(1, cleanReal(raw.leapPower, MAX_LEAP, 1))
	profile.rampage = cleanInt(raw.rampage, 0, Profile.MAX_RAMPAGE, 0)
	-- 꽂아 둔 화살과, 부수다 만 밀린 마차. 없던 저장은 0이다.
	profile.plant = cleanInt(raw.plant, 0, 4, 0)
	profile.plantDay = cleanInt(raw.plantDay, 0, MAX_DAY, 0)
	profile.gift = if profile.rampage > 0 then cleanInt(raw.gift, 0, 1, 0) else 0
	profile.away = cleanReal(raw.away, MAX_AWAY, 0)
	profile.rushLeft = if profile.away > 0 then cleanReal(raw.rushLeft, Config.Field.wagon.rushSeconds, 0) else 0
	if profile.away == 1 and profile.rushLeft < 1 then
		profile.away, profile.rushLeft = 0, 0 -- 부수다 만 것이 1초도 안 남았다. 그대로 두면 30초가 새로 온다
	end
	-- 지금 힘보다 낮게 적혀 있으면(옛 판에는 없다) 지금 힘으로 맞춘다.
	profile.peak = math.max(cleanBig(raw.peak), Formulas.dps(profile))
	profile.peak = math.max(profile.peak, Formulas.dps(profile)) -- 빛 한 줄이 이제 찼으면 그 힘까지

	return profile
end

-- 깊은 복사. 서버가 클라이언트에 보낼 때와 저장할 때 원본을 건드리지 않게 쓴다.
function Profile.copy(profile: Profile): Profile
	return {
		v = profile.v,
		gold = profile.gold,
		mats = table.clone(profile.mats),
		owned = table.clone(profile.owned),
		enh = table.clone(profile.enh),
		equipped = profile.equipped,
		speedLv = profile.speedLv,
		critLv = profile.critLv,
		stormLv = profile.stormLv,
		gates = table.clone(profile.gates),
		kills = table.clone(profile.kills),
		pity = table.clone(profile.pity),
		skins = table.clone(profile.skins),
		skin = profile.skin,
		seconds = profile.seconds,
		calm = profile.calm,
		goldenSeen = profile.goldenSeen,
		tier = profile.tier,
		tierEnh = profile.tierEnh,
		tierMats = profile.tierMats,
		tierPity = profile.tierPity,
		tierAt = math.floor(profile.tierAt),
		tierGate = profile.tierGate,
		deepKills = profile.deepKills,
		tailPity = profile.tailPity,
		powerLv = profile.powerLv,
		magnetLv = profile.magnetLv,
		rebirths = profile.rebirths,
		record = profile.record,
		best = profile.best,
		stars = profile.stars,
		starLv = table.clone(profile.starLv),
		wear = profile.wear,
		peak = profile.peak,
		autoFire = profile.autoFire,
		pace = table.clone(profile.pace),
		paceNow = table.clone(profile.paceNow),
		frag = profile.frag,
		crystals = profile.crystals,
		blastLv = profile.blastLv,
		eyeLv = profile.eyeLv,
		finaleLv = profile.finaleLv,
		load = table.clone(profile.load),
		loadAt = profile.loadAt,
		codex = Codex.copy(profile.codex),
		daily = Daily.copy(profile.daily),
		giant = table.clone(profile.giant),
		shop = table.clone(profile.shop),
		looks = Shop.copyLooks(profile.looks),
		level = profile.level,
		xp = profile.xp,
		skills = table.clone(profile.skills),
		leapWait = table.clone(profile.leapWait),
		leaps = table.clone(profile.leaps),
		leapt = profile.leapt,
		lead = profile.lead,
		leapPower = profile.leapPower,
		rampage = profile.rampage,
		plant = profile.plant,
		plantDay = profile.plantDay,
		away = profile.away,
		rushLeft = profile.rushLeft,
		gift = profile.gift,
	}
end

-- 저장소에 적을 모양. 아주 큰 소수가 저장소를 그대로 오가는지 확인하지 못해서, 커지는 둘은 글자로 적는다.
function Profile.pack(profile: Profile): { [string]: any }
	local packed = Profile.copy(profile) :: any
	packed.gold = string.format("%.17g", profile.gold)
	packed.peak = string.format("%.17g", profile.peak)
	packed.wear = math.floor(profile.wear)
	packed.paceNow = Pace.pack(profile.paceNow)
	return packed
end

function Profile.totalKills(profile: Profile): number
	local total = profile.deepKills
	for i = 1, Config.TIERS do
		total += profile.kills[i]
	end
	return total
end

return Profile
