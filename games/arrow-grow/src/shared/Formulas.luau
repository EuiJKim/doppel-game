--!strict
-- 숫자 계산만 모아 둔 곳. 서버와 클라이언트가 같은 식을 쓴다.

local Beyond = require(script.Parent:WaitForChild("Beyond"))
local Codex = require(script.Parent:WaitForChild("Codex"))
local Config = require(script.Parent:WaitForChild("Config"))
local Skills = require(script.Parent:WaitForChild("Skills"))
local Types = require(script.Parent:WaitForChild("Types"))

local Formulas = {}

local LEVEL_MAX = 1000 -- 끝이 없는 강화도 수가 유한하게 남도록 여기서 멈춘다(실제로는 닿지 않는다)

-- n번 화살의 몸통(1~20)과 재질(0은 본래 모습, 1~6은 Config.Deep.finishes). 차례는 Beyond 가 정한다.
function Formulas.look(n: number): (number, number)
	return Beyond.look(n)
end

-- 재질이 있으면 앞에 붙이고, 같은 짝이 다시 나오면 뒤에 번호를 붙인다: "얼음 기차", "얼음 기차 2".
local function called(n: number, finish: number, name: string): string
	local round = Beyond.lap(n)
	return (if finish > 0 then Config.Deep.finishes[finish] .. " " else "") .. name .. (if round > 0 then " " .. (round + 1) else "")
end

local arrowCache: { [number]: Types.ArrowDef } = {}
local stageCache: { [number]: Types.StageDef } = {}

-- n번 화살(1~120)의 이름과 수치. 없는 번호면 nil. 돌려준 표는 함께 쓰므로 고치지 않는다.
function Formulas.findArrow(n: number): Types.ArrowDef?
	if n <= Config.TIERS then
		return Config.Arrows[n]
	elseif n > Config.MAX_STAGE or n % 1 ~= 0 then
		return nil
	end
	local cached = arrowCache[n]
	if cached then
		return cached
	end
	local body, finish = Formulas.look(n)
	local new = Beyond.def(body)
	local found: Types.ArrowDef = table.clone(Config.Arrows[math.min(body, Config.TIERS)])
	if new then
		found.short, found.body = new.short, new.body
	end
	local name = called(n, finish, found.short)
	if new and finish == 0 then
		found.name = new.name
		found.matName = new.matName
	else
		found.name = name
		found.matName = name .. " 조각"
	end
	found.short = name
	found.damage = Config.Arrows[Config.TIERS].damage * Config.Deep.damageGrowth ^ (n - Config.TIERS)
	found.forks = Config.Arrows[Config.TIERS].forks
	arrowCache[n] = found
	return found
end

function Formulas.arrowDef(n: number): Types.ArrowDef
	return Formulas.findArrow(n) or Config.Arrows[1]
end

-- n번 성(1~120)의 이름과 수치. 이름과 보스의 모습은 몸통 번호의 성을 따르고, 크기는 10번 성과 같다. 없는 번호면 nil.
function Formulas.findStage(n: number): Types.StageDef?
	if n <= Config.TIERS then
		return Config.Stages[n]
	elseif n > Config.MAX_STAGE or n % 1 ~= 0 then
		return nil
	end
	local cached = stageCache[n]
	if cached then
		return cached
	end
	local last = Config.Stages[Config.TIERS]
	local body, finish = Formulas.look(n)
	local over = n - Config.TIERS
	local found: Types.StageDef = table.clone(last)
	local names = Beyond.def(body) or Config.Stages[body]
	found.gateName = called(n, finish, names.gateName)
	found.bossName = called(n, finish, names.bossName)
	found.gateHp = last.gateHp * Config.Deep.hpGrowth ^ over
	found.bossHp = last.bossHp * Config.Deep.hpGrowth ^ over
	found.gold = last.gold * Config.Deep.goldGrowth ^ over
	found.dropChance = Config.Deep.dropChance
	found.pity = Config.Deep.pity
	found.armorCells = Config.Deep.armorCells
	stageCache[n] = found
	return found
end

function Formulas.stageDef(n: number): Types.StageDef
	return Formulas.findStage(n) or Config.Stages[1]
end

-- n번 화살의 강화 단계와 가진 재료. 10번을 넘으면 지금 번호의 것만 있다.
function Formulas.enhOf(profile: Types.Profile, n: number): number
	if n <= Config.TIERS then
		return profile.enh[n] or 0
	end
	return if n == profile.tier then profile.tierEnh else 0
end

function Formulas.matsOf(profile: Types.Profile, n: number): number
	if n <= Config.TIERS then
		return profile.mats[n] or 0
	end
	return if n == profile.tier then profile.tierMats else 0
end

-- 화살 한 발의 기본 피해(치명타, 화살 힘, 별 빼고).
function Formulas.arrowDamage(tier: number, enhLevel: number): number
	local def = Formulas.findArrow(tier)
	if not def then
		return 0
	end
	return math.floor(def.damage * (1 + Config.Enhance.damagePerLevel * enhLevel) + 0.5)
end

function Formulas.starLevel(profile: Types.Profile, id: string): number
	return profile.starLv[id] or 0
end

-- 모든 화살에 곱하는 힘: 화살 힘 강화, 폭발, 별의 힘, 도감의 줄, 이번 판에 뛰어넘은 힘, 연사 스킬.
function Formulas.powerScale(profile: Types.Profile): number
	return Config.Power.perLevel ^ profile.powerLv
		* (1 + Config.Blast.perLevel * profile.blastLv)
		* Config.Stars[1].perLevel ^ Formulas.starLevel(profile, "power")
		* Codex.scale(profile)
		* profile.leapPower
		* (1 + Skills.sum(profile, "damage"))
		* (1 + Skills.sum(profile, "clone"))
end

-- 모든 골드에 곱하는 배수: 골드 자석, 황금 별, 도감의 줄, 금손.
function Formulas.goldScale(profile: Types.Profile): number
	return (1 + Config.Magnet.perLevel * profile.magnetLv)
		* (1 + Config.Stars[2].perLevel * Formulas.starLevel(profile, "gold"))
		* Codex.scale(profile)
		* (1 + Skills.sum(profile, "gold"))
end

-- 모든 재료와 수정에 곱하는 배수: 재료 눈썰미와 수정 별.
function Formulas.matScale(profile: Types.Profile): number
	return (1 + Config.Eye.perLevel * profile.eyeLv) * (1 + Config.Stars[3].perLevel * Formulas.starLevel(profile, "crystal"))
end

-- 지금 든 화살 한 발의 피해(치명타 전).
function Formulas.shotDamage(profile: Types.Profile): number
	local base = Formulas.arrowDamage(profile.equipped, Formulas.enhOf(profile, profile.equipped))
	return math.floor(base * Formulas.powerScale(profile) + 0.5)
end

-- 공격 속도 강화만 친 1초의 화살 수. 그 사람의 진짜 빠르기는 Formulas.rate 다.
function Formulas.attackSpeed(speedLv: number): number
	return Config.Speed.base + Config.Speed.perLevel * speedLv
end

-- 그 사람이 1초에 쏘는 화살 수.
function Formulas.rate(profile: Types.Profile): number
	return Formulas.attackSpeed(profile.speedLv) * (1 + Skills.sum(profile, "rate"))
end

-- 화면에 그리는 갈래 수. 연사의 "한 갈래 더"를 찍으면 하나 더 나간다(그 몫의 피해는 powerScale 에 있다).
function Formulas.drawnForks(profile: Types.Profile, storming: boolean): number
	return Formulas.forks(profile.equipped, storming, profile.rebirths) + (if Skills.big(profile, "fire") > 0 then 1 else 0)
end

-- 치명타가 곱하는 배수.
function Formulas.critPower(profile: Types.Profile): number
	return Config.Crit.multiplier + Skills.sum(profile, "critPower")
end

function Formulas.critChance(critLv: number): number
	return Config.Crit.base + Config.Crit.perLevel * critLv
end

-- 다음 강화에 드는 재료 수. 더 올릴 수 없으면 nil.
function Formulas.enhanceCost(level: number): number?
	if level >= Config.Enhance.maxLevel then
		return nil
	end
	return Config.Enhance.costBase + Config.Enhance.costStep * level
end

local function growthCost(base: number, growth: number, level: number): number
	return math.floor(base * growth ^ level + 0.5)
end

-- 다음 공격 속도 단계에 드는 골드. 더 올릴 수 없으면 nil.
function Formulas.speedCost(level: number): number?
	if level >= Config.Speed.maxLevel then
		return nil
	end
	return growthCost(Config.Speed.costBase, Config.Speed.costGrowth, level)
end

-- 다음 치명타 단계에 드는 골드. 더 올릴 수 없으면 nil.
function Formulas.critCost(level: number): number?
	if level >= Config.Crit.maxLevel then
		return nil
	end
	return growthCost(Config.Crit.costBase, Config.Crit.costGrowth, level)
end

function Formulas.powerCost(level: number): number?
	return if level >= LEVEL_MAX then nil else growthCost(Config.Power.costBase, Config.Power.costGrowth, level)
end

function Formulas.magnetCost(level: number): number?
	return if level >= LEVEL_MAX then nil else growthCost(Config.Magnet.costBase, Config.Magnet.costGrowth, level)
end

function Formulas.blastCost(level: number): number?
	return if level >= LEVEL_MAX then nil else Config.Blast.costBase + Config.Blast.costStep * level
end

function Formulas.eyeCost(level: number): number?
	return if level >= LEVEL_MAX then nil else growthCost(Config.Eye.costBase, Config.Eye.costGrowth, level)
end

function Formulas.finaleCost(level: number): number?
	return if level >= Config.Finale.maxLevel then nil else growthCost(Config.Finale.costBase, Config.Finale.costGrowth, level)
end

-- 큰 한 방이 담는 시간(초).
function Formulas.finaleSeconds(finaleLv: number): number
	return Config.Storm.finaleSeconds + Config.Finale.perLevel * finaleLv
end

-- n번 성은 n번 화살 이상으로만 피해를 줄 수 있다.
function Formulas.canDamageStage(arrowTier: number, stage: number): boolean
	return arrowTier >= stage
end

-- 한 번에 나가는 화살 수. 폭풍 동안에는 늘어난다. 환생한 사람은 약한 화살도 여러 갈래다.
function Formulas.forks(tier: number, storm: boolean?, rebirths: number?): number
	local forks = Formulas.arrowDef(tier).forks
	if rebirths and rebirths > 0 then
		forks = math.max(forks, math.min(Config.Rebirth.forksMax, Config.Rebirth.forksBase + rebirths))
	end
	return if storm then forks * Config.Storm.multiplier else forks
end

-- 폭풍이 이어지는 시간(초).
function Formulas.stormSeconds(stormLv: number): number
	return Config.Storm.baseSeconds + Config.Storm.perLevel * stormLv
end

-- 그 사람의 폭풍이 이어지는 시간(초).
function Formulas.stormLength(profile: Types.Profile): number
	return Formulas.stormSeconds(profile.stormLv) + Skills.sum(profile, "length")
end

-- 맞힌 한 번이 폭풍 게이지를 채우는 정도(0~1). 공격 속도와 상관없이 맞히는 시간만큼 찬다.
function Formulas.stormCharge(profile: Types.Profile): number
	return (1 + Skills.sum(profile, "fill")) / Formulas.rate(profile) / Config.Storm.fillSeconds
end

-- 다음 폭풍 단계에 드는 골드. 더 올릴 수 없으면 nil.
function Formulas.stormCost(level: number): number?
	if level >= Config.Storm.maxLevel then
		return nil
	end
	return growthCost(Config.Storm.costBase, Config.Storm.costGrowth, level)
end

-- 폭풍 끝의 큰 한 방 피해: 정한 시간만큼 쏜 것과 같다.
function Formulas.finaleDamage(profile: Types.Profile): number
	local perSecond = Formulas.shotDamage(profile) * Formulas.forks(profile.equipped, false, profile.rebirths) * Formulas.rate(profile)
	return math.floor(perSecond * Formulas.finaleSeconds(profile.finaleLv) * (1 + Skills.sum(profile, "finale")) + 0.5)
end

-- 체력에 맞는 "떨어진 조각 수". 체력이 0이면 모두, 가득이면 0.
function Formulas.cellsGone(cells: number, hp: number, maxHp: number): number
	if hp <= 0 or maxHp <= 0 then
		return cells
	end
	return math.clamp(math.floor(cells * (1 - hp / maxHp) + 1e-9), 0, cells - 1)
end

-- 조각이 gone개 떨어질 때까지 주는 골드의 합. 합으로 정해서, 어떻게 나눠 떨어져도 모두 더하면 꼭 total 이다.
function Formulas.goldForCells(total: number, cells: number, gone: number): number
	return math.floor(total * gone / cells)
end

-- 재료 눈썰미처럼 재료에 섞어 줄 때, 수정은 재료와 다른 조각에서 떨어지도록 반 칸 늦춘다. 합은 꼭 total 이다.
function Formulas.crystalsForCells(total: number, cells: number, gone: number): number
	return if gone <= 0 then 0 else math.floor((total * gone + cells / 2) / cells)
end

-- 보스 한 마리의 체력과 골드(황금 보스면 달라진다).
function Formulas.bossHp(stage: number, golden: boolean): number
	local hp = Formulas.stageDef(stage).bossHp
	return if golden then math.ceil(hp * Config.Golden.hpScale) else hp
end

-- scale 은 그 사람의 골드 배수(Formulas.goldScale).
function Formulas.bossGold(stage: number, golden: boolean, scale: number?): number
	local gold = Formulas.stageDef(stage).gold
	return math.floor((if golden then gold * Config.Golden.goldScale else gold) * (scale or 1) + 1e-6)
end

function Formulas.gateGold(stage: number, scale: number?): number
	return math.floor(Formulas.stageDef(stage).gold * (scale or 1) + 1e-6)
end

-- 1초 동안 기대되는 피해(치명타 평균 포함, 폭풍은 빼고).
function Formulas.dps(profile: Types.Profile): number
	local crit = Formulas.critChance(profile.critLv)
	return Formulas.shotDamage(profile)
		* Formulas.forks(profile.equipped, false, profile.rebirths)
		* Formulas.rate(profile)
		* (1 + crit * (Formulas.critPower(profile) - 1))
end

-- 밀린 마차 하나의 체력: 가진 가장 좋은 화살로 쏠 때 30초에 정한 수(짐이 적으면 그 짐만큼)가 쓰러지게.
-- 들어간 때에 한 번 정한다. 그사이 강화를 사면 그만큼 더 빨리 터진다.
function Formulas.rushHp(profile: Types.Profile, best: number, load: number): number
	local wagon = Config.Field.wagon
	local able = table.clone(profile)
	able.equipped = best
	local crit = 1 + Formulas.critChance(profile.critLv) * (Formulas.critPower(profile) - 1)
	local perHit = Formulas.shotDamage(able) * Formulas.forks(best, true, profile.rebirths) * crit * (1 + Skills.sum(profile, "stormPower"))
	local rate = Formulas.rate(profile) * wagon.rushAim
	local count = math.clamp(load, 1, wagon.rushCount)
	local trains = math.max(0, (count - wagon.rushTrain) / wagon.trainEvery + 1)
	-- 다음 것을 기다리는 동안과, 쓰러뜨리고 남아 버려지는 반 발을 뺀다.
	local hits = rate * (wagon.rushSeconds - count * wagon.rushGap) - count * 0.5
	local each = math.max(0.5, hits / (count + trains * (wagon.rushTrainHp - 1)))
	return perHit * each
end

-- 빛의 단계(1부터). 이제까지 가장 높았던 1초 피해로 정한다.
function Formulas.lightLevel(peak: number): number
	local level = 1
	for i = 2, Config.LIGHT_MAX do
		if peak >= Config.Light[i].need then
			level = i
		end
	end
	return level
end

-- 활시위가 다 닳기까지 쏘아야 하는 시간(초).
function Formulas.wearNeed(rebirths: number): number
	if rebirths <= 0 then
		return Config.Rebirth.wearFirst
	end
	return math.min(Config.Rebirth.wearMax, Config.Rebirth.wearBase + Config.Rebirth.wearStep * rebirths)
end

-- 지금 환생하면 받는 별: 닿은 화살 번호 + 지난 기록을 넘은 화살마다 더 + 별 조각.
-- own 은 제 힘으로 닿은 번호(Formulas.ownReach). 기록을 넘은 덤은 그것으로 센다.
function Formulas.rebirthStars(reached: number, own: number, record: number, frag: number): number
	return reached + Config.Rebirth.recordStars * math.max(0, own - record) + frag
end

-- 이번 판에 제 힘으로 닿은 번호: 뛰기와 폭주로 오른 만큼을 뺀다.
-- 그것까지 별의 기록에 적으면, 힘은 그대로인데 기록만 높아져 다음 여러 판이 기록을 못 넘는다.
function Formulas.ownReach(profile: Types.Profile, reached: number): number
	return math.max(1, reached - profile.leapt)
end

-- 별 강화 하나의 정의.
function Formulas.starDef(id: string): Types.StarDef?
	for _, def in Config.Stars do
		if def.id == id then
			return def
		end
	end
	return nil
end

-- 무너진 문에 깔린 보스가 잃은 체력의 몫. 1번 성에서는 처음 온 사람의 첫 보스만 깔린다.
function Formulas.crush(stage: number): number
	return if stage == 1 then Config.FIRST_CRUSH else Config.CRUSH
end

-- 다음 별 강화에 드는 별. 시작 화살은 최고 기록보다 정한 만큼 아래에서 멈춘다.
function Formulas.starCost(profile: Types.Profile, id: string): number?
	local def = Formulas.starDef(id)
	local level = Formulas.starLevel(profile, id)
	if not def or level >= LEVEL_MAX then
		return nil
	end
	if id == "start" and 1 + level >= Formulas.startMost(profile) then
		return nil
	end
	return def.base + def.step * level
end

-- 시작 화살의 한도. 뛰어서 앞선 만큼은 뺀다: 힘은 그대로인데 시작만 높아지면, 환생한 뒤 쏟아지는 새 화살이 준다.
function Formulas.startMost(profile: Types.Profile): number
	return math.max(1, profile.best - profile.lead - Config.Rebirth.startBack)
end

-- 환생하면 들고 시작하는 화살 번호.
function Formulas.startArrow(profile: Types.Profile): number
	return math.clamp(1 + Formulas.starLevel(profile, "start"), 1, Formulas.startMost(profile))
end

-- n번 성이 n번 화살에 얼마나 단단한가(보스를 쓰러뜨리는 발수). 견주는 데만 쓴다.
function Formulas.hardness(n: number, rebirths: number): number
	return Formulas.stageDef(n).bossHp / (Formulas.arrowDef(n).damage * Formulas.forks(n, false, rebirths))
end

-- from 번에서 to 번으로 뛰었을 때 얻는 힘: 새 성이 from + 1 번에 간 것만큼만 단단하게 느껴진다. 한 단계면 1.
function Formulas.leapPower(from: number, to: number, rebirths: number): number
	return math.max(1, Formulas.hardness(to, rebirths) / Formulas.hardness(from + 1, rebirths))
end

-- 그 사람이 새 화살을 얻을 때 2단계, 3단계를 뛸 확률.
function Formulas.leapChance(profile: Types.Profile): (number, number)
	local more = 1 + Skills.sum(profile, "leap")
	return Config.Leap.two * more, Config.Leap.three * more
end

-- 천장이 있을 때, 드롭 하나를 얻기까지 잡아야 하는 평균 마릿수.
function Formulas.expectedKills(chance: number, pity: number): number
	if chance <= 0 then
		return if pity > 0 then pity else math.huge
	end
	if pity <= 0 then
		return 1 / chance
	end
	return (1 - (1 - chance) ^ pity) / chance
end

local function trimZero(text: string): string
	local trimmed = string.gsub(text, "%.0$", "")
	return trimmed
end

-- 네 자리마다 바뀌는 이름. 억(10^8)부터 무량대수(10^68)까지.
local UNITS = {
	"만",
	"억",
	"조",
	"경",
	"해",
	"자",
	"양",
	"구",
	"간",
	"정",
	"재",
	"극",
	"항하사",
	"아승기",
	"나유타",
	"불가사의",
	"무량대수",
}

-- 큰 수를 읽기 쉽게: 1,234 / 1.2만 / 3.4억 / 5.6조 / 7.8경 … 이름이 끝나면 "10의 72제곱"
function Formulas.formatNumber(value: number): string
	local n = math.floor(value + 0.5)
	if n < 0 then
		return "-" .. Formulas.formatNumber(-n)
	end
	if n >= 10000 then
		local unit = 1
		while unit <= #UNITS and n >= 10 ^ (unit * 4 + 4) do
			unit += 1
		end
		if unit > #UNITS then
			return string.format("10의 %d제곱", math.floor(math.log10(n) + 1e-9))
		end
		return trimZero(string.format("%.1f", math.floor(n / 10 ^ (unit * 4 - 1) * (1 + 1e-14)) / 10)) .. UNITS[unit]
	end
	local text = tostring(n)
	if n >= 1000 then
		text = string.sub(text, 1, #text - 3) .. "," .. string.sub(text, #text - 2)
	end
	return text
end

-- 0.25 -> "25%", 0.025 -> "2.5%"
function Formulas.formatPercent(ratio: number): string
	local tenths = math.floor(ratio * 1000 + 0.5)
	if tenths % 10 == 0 then
		return tostring(tenths // 10) .. "%"
	end
	return string.format("%.1f%%", tenths / 10)
end

return Formulas
