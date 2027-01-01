--!strict
-- 저장되는 진행 자료를 만들고, 불러온 자료가 망가져 있어도 안전한 모양으로 고친다.

local Config = require(script.Parent:WaitForChild("Config"))
local Types = require(script.Parent:WaitForChild("Types"))

type Profile = Types.Profile

local Profile = {}

local MAX_NUMBER = 1e15 -- 이보다 큰 값은 잘못된 자료로 보고 자른다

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
	return {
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
	}
end

local function cleanInt(value: any, min: number, max: number, fallback: number): number
	if type(value) ~= "number" or value ~= value then
		return fallback
	end
	return math.clamp(math.floor(value), min, max)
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

-- 가장 높은 등급의 가진 화살 번호.
function Profile.bestOwned(profile: Profile): number
	local best = 1
	for i = 1, Config.TIERS do
		if profile.owned[i] then
			best = i
		end
	end
	return best
end

function Profile.hasEarnedSkin(profile: Profile, id: string): boolean
	return table.find(profile.skins, id) ~= nil
end

-- 저장한 판이 지금 서버의 판보다 높은가. 높으면 모르는 내용이 들어 있을 수 있으므로 덮어쓰면 안 된다.
function Profile.isNewer(raw: any): boolean
	return type(raw) == "table" and type(raw.v) == "number" and raw.v > Config.SAVE_VERSION
end

-- 1판(v = 1) 저장도 그대로 읽힌다: 화살과 성이 늘어난 칸은 비어 있고, 없던 강화는 0이다.
-- 저장소에서 읽은 값을 받아 올바른 자료로 돌려준다. nil이거나 모양이 이상하면 새 자료를 준다.
function Profile.sanitize(raw: any): Profile
	local profile = Profile.new()
	if type(raw) ~= "table" then
		return profile
	end

	profile.gold = cleanInt(raw.gold, 0, MAX_NUMBER, 0)
	profile.mats = cleanIntArray(raw.mats, 0, MAX_NUMBER)
	profile.owned = cleanBoolArray(raw.owned)
	profile.owned[1] = true
	profile.enh = cleanIntArray(raw.enh, 0, Config.Enhance.maxLevel)
	profile.speedLv = cleanInt(raw.speedLv, 0, Config.Speed.maxLevel, 0)
	profile.critLv = cleanInt(raw.critLv, 0, Config.Crit.maxLevel, 0)
	profile.stormLv = cleanInt(raw.stormLv, 0, Config.Storm.maxLevel, 0)
	profile.gates = cleanBoolArray(raw.gates)
	profile.kills = cleanIntArray(raw.kills, 0, MAX_NUMBER)
	profile.pity = cleanIntArray(raw.pity, 0, MAX_NUMBER)
	profile.seconds = cleanInt(raw.seconds, 0, MAX_NUMBER, 0)
	profile.calm = raw.calm == true
	profile.goldenSeen = raw.goldenSeen == true

	local equipped = cleanInt(raw.equipped, 1, Config.TIERS, 1)
	if not profile.owned[equipped] then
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
	}
end

function Profile.totalKills(profile: Profile): number
	local total = 0
	for i = 1, Config.TIERS do
		total += profile.kills[i]
	end
	return total
end

return Profile
