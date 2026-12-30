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

-- 1초 동안 기대되는 피해(치명타 평균 포함).
function Formulas.dps(profile: Types.Profile): number
	local damage = Formulas.arrowDamage(profile.equipped, profile.enh[profile.equipped] or 0)
	local crit = Formulas.critChance(profile.critLv)
	return damage * Formulas.attackSpeed(profile.speedLv) * (1 + crit * (Config.Crit.multiplier - 1))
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

-- 큰 수를 읽기 쉽게: 1,234 / 1.2만 / 3.4억
function Formulas.formatNumber(value: number): string
	local n = math.floor(value + 0.5)
	if n < 0 then
		return "-" .. Formulas.formatNumber(-n)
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
