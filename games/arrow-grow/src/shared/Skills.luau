--!strict
-- 레벨과 네 갈래 스킬. 칸의 이름과 내용은 모두 Config.Skills 표에 있고, 여기서는 세고 더하기만 한다.
-- 저장하는 것은 갈래마다 준 점수뿐이다. 칸은 위에서 아래로 차례로 찬다. 그래서 표를 바꿔도 저장이 깨지지 않는다.

local Config = require(script.Parent:WaitForChild("Config"))
local Types = require(script.Parent:WaitForChild("Types"))

local Skills = {}

-- 갈래 하나를 모두 채우는 점수.
function Skills.size(branch: Types.SkillBranch): number
	local total = 0
	for _, cell in branch.cells do
		total += cell.ranks
	end
	return total
end

-- 네 갈래를 모두 채우는 점수.
Skills.ALL = 0
for _, branch in Config.Skills do
	Skills.ALL += Skills.size(branch)
end

function Skills.find(id: any): Types.SkillBranch?
	for _, branch in Config.Skills do
		if branch.id == id then
			return branch
		end
	end
	return nil
end

-- 그 갈래에 준 점수.
function Skills.spent(profile: Types.Profile, id: string): number
	return profile.skills[id] or 0
end

function Skills.total(profile: Types.Profile): number
	local total = 0
	for _, branch in Config.Skills do
		total += Skills.spent(profile, branch.id)
	end
	return total
end

-- 아직 안 쓴 점수. 레벨마다 하나씩이고, 네 갈래를 다 채울 만큼까지만 준다.
function Skills.points(profile: Types.Profile): number
	return math.max(0, math.min(Skills.ALL, profile.level - 1) - Skills.total(profile))
end

-- 점수를 spent 만큼 줬을 때 index 번째 칸이 찬 단계.
function Skills.rankAt(branch: Types.SkillBranch, index: number, spent: number): number
	for before = 1, index - 1 do
		spent -= branch.cells[before].ranks
	end
	return math.clamp(spent, 0, branch.cells[index].ranks)
end

-- 다음 점수가 들어갈 칸의 차례. 다 찼으면 nil.
function Skills.nextCell(profile: Types.Profile, branch: Types.SkillBranch): number?
	local spent = Skills.spent(profile, branch.id)
	for index, cell in branch.cells do
		if Skills.rankAt(branch, index, spent) < cell.ranks then
			return index
		end
	end
	return nil
end

-- 그 갈래에서 켜진 큰 칸의 수(0~3). 눈에 보이는 것을 정한다.
function Skills.big(profile: Types.Profile, id: string): number
	local branch = Skills.find(id)
	local count = 0
	if branch then
		local spent = Skills.spent(profile, id)
		for index, cell in branch.cells do
			if cell.big and Skills.rankAt(branch, index, spent) > 0 then
				count += 1
			end
		end
	end
	return count
end

-- 켜진 큰 칸을 숫자 하나로: 연사 + 폭풍 x 10 + 파괴 x 100 + 행운 x 1000. 다른 사람에게 보이는 데 쓴다.
function Skills.look(profile: Types.Profile): number
	local look = 0
	for index, branch in Config.Skills do
		look += Skills.big(profile, branch.id) * 10 ^ (index - 1)
	end
	return look
end

-- 그 숫자에서 index 번째 갈래의 켜진 큰 칸 수.
function Skills.bigIn(look: any, index: number): number
	return if type(look) == "number" then look // 10 ^ (index - 1) % 10 else 0
end

-- 그 효과의 합. 안 찍었으면 0.
function Skills.sum(profile: Types.Profile, key: string): number
	local total = 0
	for _, branch in Config.Skills do
		local spent = Skills.spent(profile, branch.id)
		for _, cell in branch.cells do
			if spent <= 0 then
				break
			end
			local per = cell.give[key]
			if per then
				total += per * math.min(spent, cell.ranks)
			end
			spent -= cell.ranks
		end
	end
	return total
end

-- 그 레벨에서 다음 레벨까지 드는 경험치.
function Skills.need(level: number): number
	return math.floor(Config.Level.base * level ^ Config.Level.power / 10 + 0.5) * 10
end

-- 경험치를 더한다. 오른 레벨 수를 돌려준다. 점수가 더 나오지 않는 레벨부터는 별 조각을 준다.
function Skills.gain(profile: Types.Profile, xp: number): number
	local ups = 0
	profile.xp += math.max(0, xp)
	while profile.level < Config.Level.max and profile.xp >= Skills.need(profile.level) do
		profile.xp -= Skills.need(profile.level)
		profile.level += 1
		ups += 1
		if profile.level - 1 > Skills.ALL then
			profile.frag += Config.Level.frag
		end
	end
	if profile.level >= Config.Level.max then
		profile.xp = 0
	end
	return ups
end

-- 점수 하나를 준다. nth 는 그 갈래의 몇 번째 점수인가: 화면이 본 것과 다르면(두 번 누름, 늦게 온 요청) 아무 일도 없다.
function Skills.take(profile: Types.Profile, id: any, nth: any): boolean
	local branch = Skills.find(id)
	if not branch or type(nth) ~= "number" or nth ~= Skills.spent(profile, branch.id) + 1 then
		return false
	end
	if Skills.points(profile) < 1 or nth > Skills.size(branch) then
		return false
	end
	profile.skills[branch.id] = nth
	return true
end

-- 모두 되돌린다. 무료이고 언제든 된다.
function Skills.reset(profile: Types.Profile): boolean
	if Skills.total(profile) == 0 then
		return false
	end
	table.clear(profile.skills)
	return true
end

-- 저장에서 읽은 점수를 올바른 모양으로. 레벨보다 많이 준 것은 모두 되돌린다(다시 찍으면 된다).
function Skills.clean(raw: any, level: number): { [string]: number }
	local out: { [string]: number } = {}
	local total = 0
	if type(raw) == "table" then
		for _, branch in Config.Skills do
			local value = raw[branch.id]
			if type(value) == "number" and value == value and value >= 1 then
				local spent = math.min(Skills.size(branch), math.floor(value))
				out[branch.id] = spent
				total += spent
			end
		end
	end
	return if total > level - 1 then {} else out
end

return Skills
