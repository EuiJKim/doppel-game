--!strict
-- 저장되는 자료를 만들고, 불러온 자료가 망가져 있어도 안전한 모양으로 고친다.

local Config = require(script.Parent:WaitForChild("Config"))
local Types = require(script.Parent:WaitForChild("Types"))

type Profile = Types.Profile

local Profile = {}

local MAX_NUMBER = 1e12
Profile.STICKERS = Config.PAGES * Config.STICKERS_PER_PAGE

function Profile.new(): Profile
	return {
		v = Config.SAVE_VERSION,
		stickers = table.create(Profile.STICKERS, false),
		scarf = Config.DEFAULT_SCARF,
		hat = Config.DEFAULT_HAT,
		clears = 0,
		best = 0,
		seconds = 0,
	}
end

local function cleanInt(value: any, min: number, max: number, fallback: number): number
	if type(value) ~= "number" or value ~= value then
		return fallback
	end
	return math.clamp(math.floor(value), min, max)
end

function Profile.cosmetic(id: any): Types.CosmeticDef?
	for _, def in Config.Cosmetics do
		if def.id == id then
			return def
		end
	end
	return nil
end

-- 저장소에서 읽은 값을 받아 올바른 자료로 돌려준다. nil 이거나 모양이 이상하면 새 자료를 준다.
function Profile.sanitize(raw: any): Profile
	local profile = Profile.new()
	if type(raw) ~= "table" then
		return profile
	end
	if type(raw.stickers) == "table" then
		for i = 1, Profile.STICKERS do
			profile.stickers[i] = raw.stickers[i] == true
		end
	end
	local scarf = Profile.cosmetic(raw.scarf)
	if scarf and scarf.slot == "scarf" then
		profile.scarf = scarf.id
	end
	local hat = Profile.cosmetic(raw.hat)
	if hat and hat.slot == "hat" then
		profile.hat = hat.id
	end
	profile.clears = cleanInt(raw.clears, 0, MAX_NUMBER, 0)
	profile.best = cleanInt(raw.best, 0, MAX_NUMBER, 0)
	profile.seconds = cleanInt(raw.seconds, 0, MAX_NUMBER, 0)
	return profile
end

function Profile.copy(profile: Profile): Profile
	return {
		v = profile.v,
		stickers = table.clone(profile.stickers),
		scarf = profile.scarf,
		hat = profile.hat,
		clears = profile.clears,
		best = profile.best,
		seconds = profile.seconds,
	}
end

function Profile.stickerCount(profile: Profile): number
	local count = 0
	for _, has in profile.stickers do
		if has then
			count += 1
		end
	end
	return count
end

-- 이 꾸미기를 쓸 수 있는가(기본 지급이거나, 게임 패스를 가졌거나).
function Profile.canUse(passes: { [string]: boolean }, id: string): boolean
	local def = Profile.cosmetic(id)
	if not def then
		return false
	end
	return def.source == "free" or passes[id] == true
end

return Profile
