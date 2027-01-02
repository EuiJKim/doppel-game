--!strict
-- 화살의 길을 찾는 광선. 조준(마우스가 가리키는 곳)과 화살이 닿는 곳은 모두 이 광선으로 본다.
--   로블록스에서는 CanCollide 가 켜진 파트에는 CanQuery = false 가 듣지 않는다(문서 BasePart.CanQuery).
--   그래서 사람은 막고 화살은 지나가야 하는 것(투명 벽, 섬의 볼거리, 무너진 성)은 여기서 광선의 목록에서 뺀다.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local ArrowRay = {}

local REFRESH = 0.5 -- 누르고 있는 동안 매 프레임 쓰이므로, 캐릭터 목록은 이만큼씩만 다시 만든다(초)
local RESCAN = 30 -- 맵은 거의 바뀌지 않는다. 늦게 온 조각이 있을 때를 위해 가끔만 다시 훑는다(초)

local skipped: { [Instance]: boolean } = {} -- 잠깐 빼 둔 것(무너진 성)
local ghosts: { Instance } = {} -- 맵에서 찾은 것: 사람은 막지만 화살은 지나간다
local scannedAt = -math.huge
local params: RaycastParams? = nil
local madeAt = 0
local madeFor: Model? = nil

-- 이것과 그 아래 모두를 화살이 지나가게 한다.
function ArrowRay.skip(item: Instance)
	skipped[item] = true
	params = nil
end

-- 다시 맞게 한다.
function ArrowRay.heed(item: Instance)
	skipped[item] = nil
	params = nil
end

local function scan()
	local world = Workspace:FindFirstChild("ArrowWorld")
	if not world then
		return
	end
	scannedAt = os.clock()
	table.clear(ghosts)
	for _, item in world:GetDescendants() do
		if item:IsA("BasePart") and item.CanCollide and not item.CanQuery then
			table.insert(ghosts, item)
		end
	end
end

local function paramsFor(character: Model): RaycastParams
	local now = os.clock()
	if params and madeFor == character and now - madeAt < REFRESH then
		return params
	end
	if now - scannedAt >= RESCAN then
		scan()
	end
	local ignore = table.clone(ghosts)
	for item in skipped do
		table.insert(ignore, item)
	end
	local shots = Workspace:FindFirstChild("ArrowFx")
	if shots then
		table.insert(ignore, shots) -- 날아가는 화살
	end
	table.insert(ignore, character)
	for _, player in Players:GetPlayers() do
		local other = player.Character
		if other and other ~= character then
			table.insert(ignore, other)
		end
	end
	local fresh = RaycastParams.new()
	fresh.FilterType = Enum.RaycastFilterType.Exclude
	fresh.FilterDescendantsInstances = ignore
	params, madeAt, madeFor = fresh, now, character
	return fresh
end

-- 닿은 자리. 아무것도 없으면 nil.
function ArrowRay.cast(character: Model, origin: Vector3, reach: Vector3): Vector3?
	local result = Workspace:Raycast(origin, reach, paramsFor(character))
	return if result then result.Position else nil
end

return ArrowRay
