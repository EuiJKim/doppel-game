--!strict
-- 저장되는 자료를 만들고, 불러온 자료가 망가져 있어도 안전한 모양으로 고친다.
-- 칸을 늘릴 때는 new, sanitize, copy 세 곳에 함께 넣는다(모르는 칸은 버려진다).

local Config = require(script.Parent:WaitForChild("Config"))
local SimFolder = script.Parent:WaitForChild("Sim")
local Data = require(SimFolder:WaitForChild("Data"))
local Meta = require(SimFolder:WaitForChild("Meta"))

local Profile = {}

export type Profile = {
	v: number,
	runs: number, -- 끝까지 한 판 수(마왕이 "회귀 몇 번째"로 센다)
	wins: number,
	shards: number, -- 기억 조각(안 쓴 것)
	earned: number, -- 지금까지 받은 조각
	tree: { [string]: number }, -- 기억의 나무: 칸 id -> 단계
	openers: { string }, -- 최근 판들의 첫 탑
	mains: { string }, -- 최근 판들의 주력 탑
	guide: boolean, -- 처음 안내를 다 봤는가
	frame: string, -- 판 테두리 꾸미기
	seconds: number,
}

local MAX_NUMBER = 1e12

function Profile.new(): Profile
	return {
		v = Config.SAVE_VERSION,
		runs = 0,
		wins = 0,
		shards = 0,
		earned = 0,
		tree = {},
		openers = {},
		mains = {},
		guide = false,
		frame = Config.DEFAULT_FRAME,
		seconds = 0,
	}
end

local function cleanInt(value: any, min: number, max: number, fallback: number): number
	if type(value) ~= "number" or value ~= value then
		return fallback
	end
	return math.clamp(math.floor(value), min, max)
end

local function cleanTowers(raw: any): { string }
	local out: { string } = {}
	if type(raw) == "table" then
		for index = 1, #raw do
			local kind = raw[index]
			if type(kind) == "string" and Data.Towers[kind] and kind ~= "wall" then
				table.insert(out, kind)
			end
		end
	end
	while #out > Config.MEMORY do
		table.remove(out, 1)
	end
	return out
end

function Profile.cosmetic(id: any): Config.CosmeticDef?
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
	profile.runs = cleanInt(raw.runs, 0, MAX_NUMBER, 0)
	profile.wins = cleanInt(raw.wins, 0, profile.runs, 0)
	profile.shards = cleanInt(raw.shards, 0, MAX_NUMBER, 0)
	profile.earned = cleanInt(raw.earned, 0, MAX_NUMBER, 0)
	if type(raw.tree) == "table" then
		for _, node in Meta.NODES do
			local level = cleanInt(raw.tree[node.id], 0, node.levels, 0)
			if level > 0 then
				profile.tree[node.id] = level
			end
		end
	end
	profile.openers = cleanTowers(raw.openers)
	profile.mains = cleanTowers(raw.mains)
	profile.guide = raw.guide == true
	if Profile.cosmetic(raw.frame) then
		profile.frame = raw.frame
	end
	profile.seconds = cleanInt(raw.seconds, 0, MAX_NUMBER, 0)
	return profile
end

function Profile.copy(profile: Profile): Profile
	return {
		v = profile.v,
		runs = profile.runs,
		wins = profile.wins,
		shards = profile.shards,
		earned = profile.earned,
		tree = table.clone(profile.tree),
		openers = table.clone(profile.openers),
		mains = table.clone(profile.mains),
		guide = profile.guide,
		frame = profile.frame,
		seconds = profile.seconds,
	}
end

-- 이 꾸미기를 쓸 수 있는가(기본 지급이거나, 게임 패스를 가졌거나).
function Profile.canUse(passes: { [string]: boolean }, id: string): boolean
	local def = Profile.cosmetic(id)
	if not def then
		return false
	end
	return def.source == "free" or passes[id] == true
end

-- 한 판이 끝났다: 판 수, 조각, 회귀 기억을 적는다.
function Profile.record(profile: Profile, won: boolean, shards: number, first: string?, main: string?)
	profile.runs += 1
	if won then
		profile.wins += 1
	end
	profile.shards += shards
	profile.earned += shards
	if first and Data.Towers[first] then
		table.insert(profile.openers, first)
	end
	if main and Data.Towers[main] then
		table.insert(profile.mains, main)
	end
	while #profile.openers > Config.MEMORY do
		table.remove(profile.openers, 1)
	end
	while #profile.mains > Config.MEMORY do
		table.remove(profile.mains, 1)
	end
end

-- 기억의 나무에서 한 칸을 산다. 됐는가, 안 됐으면 까닭("node" "max" "shards").
function Profile.buyNode(profile: Profile, id: any): (boolean, string?)
	local node = Meta.node(id)
	if not node then
		return false, "node"
	end
	local cost = Meta.cost(profile.tree, node.id)
	if not cost then
		return false, "max"
	end
	if profile.shards < cost then
		return false, "shards"
	end
	profile.shards -= cost
	profile.tree[node.id] = Meta.level(profile.tree, node.id) + 1
	return true, nil
end

return Profile
