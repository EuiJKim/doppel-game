--!strict
-- 그림자를 드리울 것을 고른다. 그림자는 파트마다 값이 들므로 눈에 띄는 큰 것만 켠다:
-- 성의 벽과 탑과 그 꼭대기, 나무. 보스는 화면(BossBuilder)이 켠다. 작은 장식과 먼 섬은 모두 끈다.

local Shade = {}

local LONG, WIDE = 12, 6 -- 가장 긴 변과 둘째로 긴 변이 이보다 커야 켠다(스터드)
local OFF = { "^Tunnel", "^Sign$", "^Frame", "^Lintel$", "^Plinth$", "^Course$", "^TowerFoot$", "^Window", "Glow" } -- 커도 벽에 붙은 것

local function big(part: BasePart): boolean
	local size = part.Size
	local long = math.max(size.X, size.Y, size.Z)
	local short = math.min(size.X, size.Y, size.Z)
	return long >= LONG and size.X + size.Y + size.Z - long - short >= WIDE
end

local function keeps(group: string, part: BasePart): boolean
	if part.Material == Enum.Material.Neon or part.Transparency >= 0.5 then
		return false
	elseif group == "Decor" then
		return part.Name == "Leaves"
	elseif string.find(group, "^Castle%d") or string.find(group, "^Scene%d") then
		for _, pattern in OFF do
			if string.find(part.Name, pattern) then
				return false
			end
		end
		return big(part)
	end
	return false
end

-- 맵을 다 만든 뒤에 한 번 부른다.
function Shade.apply(world: Instance)
	for _, group in world:GetChildren() do
		if group:IsA("BasePart") then
			group.CastShadow = false
		end
		for _, item in group:GetDescendants() do
			if item:IsA("BasePart") then
				item.CastShadow = keeps(group.Name, item)
			end
		end
	end
end

return Shade
