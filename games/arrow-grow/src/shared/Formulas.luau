--!strict
-- 숫자 계산만 모아 둔 곳. 서버와 클라이언트가 같은 식을 쓴다.

local Config = require(script.Parent:WaitForChild("Config"))
local Types = require(script.Parent:WaitForChild("Types"))

local Formulas = {}

-- 화살 한 발의 기본 피해(치명타 전).
function Formulas.arrowDamage(tier: number, enhLevel: number): number
	local def = Config.Arrows[tier]
	if not def then
		return 0
	end
	return math.floor(def.damage * (1 + Config.Enhance.damagePerLevel * enhLevel) + 0.5)
end

-- 1초에 나가는 화살 수.
function Formulas.attackSpeed(speedLv: number): number
	return Config.Speed.base + Config.Speed.perLevel * speedLv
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

-- n번 성은 n번 화살 이상으로만 피해를 줄 수 있다.
function Formulas.canDamageStage(arrowTier: number, stage: number): boolean
	return arrowTier >= stage
end

-- 한 번에 나가는 화살 수. 폭풍 동안에는 늘어난다.
function Formulas.forks(tier: number, storm: boolean?): number
	local def = Config.Arrows[tier]
	local forks = if def then def.forks else 1
	return if storm then forks * Config.Storm.multiplier else forks
end

-- 폭풍이 이어지는 시간(초).
function Formulas.stormSeconds(stormLv: number): number
	return Config.Storm.baseSeconds + Config.Storm.perLevel * stormLv
end

-- 맞힌 한 번이 폭풍 게이지를 채우는 정도(0~1). 공격 속도와 상관없이 맞히는 시간만큼 찬다.
function Formulas.stormCharge(speedLv: number): number
	return 1 / Formulas.attackSpeed(speedLv) / Config.Storm.fillSeconds
end

-- 다음 폭풍 단계에 드는 골드. 더 올릴 수 없으면 nil.
function Formulas.stormCost(level: number): number?
	if level >= Config.Storm.maxLevel then
		return nil
	end
	return growthCost(Config.Storm.costBase, Config.Storm.costGrowth, level)
end

-- 폭풍 끝의 큰 한 방 피해: 정한 시간만큼 쏜 것과 같다.
function Formulas.finaleDamage(tier: number, enhLevel: number, speedLv: number): number
	local perSecond = Formulas.arrowDamage(tier, enhLevel) * Formulas.forks(tier) * Formulas.attackSpeed(speedLv)
	return math.floor(perSecond * Config.Storm.finaleSeconds + 0.5)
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

-- 보스 한 마리의 체력과 골드(황금 보스면 달라진다).
function Formulas.bossHp(stage: number, golden: boolean): number
	local hp = Config.Stages[stage].bossHp
	return if golden then math.ceil(hp * Config.Golden.hpScale) else hp
end

function Formulas.bossGold(stage: number, golden: boolean): number
	local gold = Config.Stages[stage].gold
	return if golden then gold * Config.Golden.goldScale else gold
end

-- 1초 동안 기대되는 피해(치명타 평균 포함, 폭풍은 빼고).
function Formulas.dps(profile: Types.Profile): number
	local damage = Formulas.arrowDamage(profile.equipped, profile.enh[profile.equipped] or 0)
	local crit = Formulas.critChance(profile.critLv)
	return damage * Formulas.forks(profile.equipped) * Formulas.attackSpeed(profile.speedLv) * (1 + crit * (Config.Crit.multiplier - 1))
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

-- 큰 수를 읽기 쉽게: 1,234 / 1.2만 / 3.4억 / 5.6조
function Formulas.formatNumber(value: number): string
	local n = math.floor(value + 0.5)
	if n < 0 then
		return "-" .. Formulas.formatNumber(-n)
	end
	if n >= 1000000000000 then
		return trimZero(string.format("%.1f", math.floor(n / 100000000000) / 10)) .. "조"
	end
	if n >= 100000000 then
		return trimZero(string.format("%.1f", math.floor(n / 10000000) / 10)) .. "억"
	end
	if n >= 10000 then
		return trimZero(string.format("%.1f", math.floor(n / 1000) / 10)) .. "만"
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
