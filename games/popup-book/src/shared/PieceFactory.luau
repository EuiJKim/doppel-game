--!strict
-- 조각 이름으로 모델을 만든다.
-- Pieces 폴더에 그 이름의 partkit 자료가 있으면 PartKit 으로 조립하고, 없거나 깨졌으면 PieceInfo 의 크기로 만든
-- 상자("대역")를 대신 쓴다. 한 번 만든 것은 틀로 두고 복제한다.
-- 조각은 보이기만 한다(충돌 없음). 딛는 면과 벽의 충돌은 쪽 자료의 발판·벽으로 따로 만든다.

local Config = require(script.Parent:WaitForChild("Config"))
local PieceInfo = require(script.Parent:WaitForChild("PieceInfo"))

local vendor = script.Parent:WaitForChild("vendor")
local PartKit = require(vendor:WaitForChild("AssetKit"):WaitForChild("PartKit")) :: any

local PieceFactory = {}

local templates: { [string]: Model } = {}
local standIn: { [string]: boolean } = {}
local warned: { [string]: boolean } = {}

local function loadData(name: string): any
	if Config.FORCE_STAND_IN then
		return nil
	end
	local folder = script.Parent:FindFirstChild("Pieces")
	local module = folder and folder:FindFirstChild(name)
	if not module or not module:IsA("ModuleScript") then
		return nil
	end
	local ok, data = pcall(require, module)
	if not ok then
		if not warned[name] then
			warned[name] = true
			warn("[팝업북] 조각 자료를 읽지 못했습니다: " .. name .. " (" .. tostring(data) .. ")")
		end
		return nil
	end
	local valid, reason = PartKit.validate(data)
	if not valid then
		if not warned[name] then
			warned[name] = true
			warn("[팝업북] 조각 자료가 올바르지 않습니다: " .. name .. " (" .. tostring(reason) .. ")")
		end
		return nil
	end
	return data
end

local function finish(model: Model)
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanTouch = false
			item.CanQuery = false
		end
	end
end

local function buildStandIn(name: string, scale: number): Model
	local info = PieceInfo.get(name)
	local model = Instance.new("Model")
	model.Name = name
	local part = Instance.new("Part")
	part.Name = "StandIn"
	part.Size = Vector3.new(info.size[1] * scale, info.size[2] * scale, info.size[3] * scale)
	part.CFrame = if info.center then CFrame.new() else CFrame.new(0, info.size[2] * scale / 2, 0)
	part.Color = Color3.fromRGB(info.color[1], info.color[2], info.color[3])
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.PivotOffset = part.CFrame:Inverse()
	part.Parent = model
	model.PrimaryPart = part
	return model
end

local function buildFromData(name: string, data: any, scale: number, raw: boolean?): Model
	local info = PieceInfo.get(name)
	local model = PartKit.build(data, { scale = scale, anchored = true, canCollide = false, name = name }) :: Model
	if raw then
		return model
	end
	-- 누워 있는 조각과 덩어리는 원점이 어디인지 약속이 흐릿하다. 경계 상자의 바닥 가운데를 원점으로 다시 잡는다.
	local lo, hi = data.boundsMin, data.boundsMax
	local root = model.PrimaryPart
	if root and (info.flat or info.size[3] >= 6) and type(lo) == "table" and type(hi) == "table" then
		local origin = CFrame.new((lo[1] + hi[1]) / 2 * scale, lo[2] * scale, (lo[3] + hi[3]) / 2 * scale)
		root.PivotOffset = root.CFrame:ToObjectSpace(origin)
	end
	return model
end

local function template(name: string, scale: number, raw: boolean?): Model
	local key = name .. (if raw then "#" else "@") .. tostring(scale)
	local existing = templates[key]
	if existing then
		return existing
	end
	local model: Model? = nil
	local data = loadData(name)
	if data then
		local ok, result = pcall(buildFromData, name, data, scale, raw)
		if ok then
			model = result
		elseif not warned[name] then
			warned[name] = true
			warn("[팝업북] 조각을 조립하지 못했습니다: " .. name .. " (" .. tostring(result) .. ")")
		end
	end
	if not model then
		model = buildStandIn(name, scale)
		standIn[name] = true
	end
	local built = model :: Model
	finish(built)
	templates[key] = built
	return built
end

-- 조각 모델을 하나 만든다. model:PivotTo(cf) 로 접는 선 가운데를 cf 에 놓는다.
function PieceFactory.build(name: string, scale: number?): Model
	return template(name, scale or 1):Clone()
end

-- 조각 자료의 원점이 build() 로 만든 모델의 기준점에서 어디에 있는가.
-- (누운 조각과 덩어리는 기준점을 경계 상자의 바닥 가운데로 다시 잡기 때문에 둘이 다를 수 있다.)
function PieceFactory.originOffset(name: string, scale: number?): CFrame
	local model = template(name, scale or 1)
	local root = model.PrimaryPart
	if not root or standIn[name] then
		return CFrame.new()
	end
	local data = loadData(name)
	if not data then
		return CFrame.new()
	end
	-- PartKit 은 조각 자료의 원점을 세계 원점에 두고 조립한다.
	return (root.CFrame * root.PivotOffset):Inverse()
end

-- 원점을 손대지 않은 조각(자료에 적힌 원점 그대로). 용의 골격에 붙일 때 쓴다.
function PieceFactory.buildRaw(name: string, scale: number?): Model
	return template(name, scale or 1, true):Clone()
end

-- 대역 상자로 그려진 조각 이름들(조각 자료가 아직 없는 것).
function PieceFactory.standIns(): { string }
	local names: { string } = {}
	for name in standIn do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

function PieceFactory.isStandIn(name: string): boolean
	template(name, 1)
	return standIn[name] == true
end

return PieceFactory
