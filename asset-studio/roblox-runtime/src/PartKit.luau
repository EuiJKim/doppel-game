--!nonstrict
-- PartKit: partkit 자료(파트 조합)를 Model 로 조립한다.
-- 업로드도, 권한도, 실험 설정도 필요 없다. 서버·클라이언트 어디서든 쓴다.
--
-- 자료 형식은 asset-studio/mesh/README.md 의 "partkit 형식" 을 본다.
-- plan() 은 순수 계산이라 Lune 에서 시험한다. build() 는 엔진을 부른다.

local Engine = if script then require(script.Parent.Engine) else require("./Engine")
local Xform = if script then require(script.Parent.Xform) else require("./Xform")

local PartKit = {}

PartKit.config = {
	-- CornerWedgePart 의 꼭대기가 어느 모서리 위에 있는지에 대한 보정값(도). 자료는 꼭대기가 (+X, -Z) 라고 본다.
	-- 스튜디오에서 확인해 보고 다르면 여기만 바꾼다:  (-X,-Z) 이면 90, (-X,+Z) 이면 180, (+X,+Z) 이면 270.
	cornerWedgeYaw = 0,
}

export type PartSpec = {
	name: string,
	className: string, -- "Part" | "WedgePart" | "CornerWedgePart"
	shape: string?, -- Part 일 때 Enum.PartType 의 이름
	size: { number },
	cframe: { number }, -- 숫자 12개 (모델 원점 기준)
	color: { number }, -- 0~255
	material: string,
	transparency: number,
	canCollide: boolean,
}

export type BuildOptions = {
	cframe: any?, -- 모델 원점이 놓일 CFrame (기본: 원점)
	scale: number?, -- 전체 배율 (기본 1)
	anchored: boolean?, -- 기본 true
	weld: boolean?, -- 기본: anchored 가 아니면 true
	canCollide: boolean?, -- 주면 모든 파트에 덮어쓴다
	castShadow: boolean?,
	massless: boolean?, -- 뿌리 파트 말고 나머지를 무게 없게
	collisionGroup: string?,
	name: string?,
	parent: any?,
	pool: boolean?, -- true 면 release() 로 돌려받은 파트를 다시 쓴다
}

local CLASS_OF = { Block = "Part", Cylinder = "Part", Ball = "Part", Wedge = "WedgePart", CornerWedge = "CornerWedgePart" }

-- 자료가 올바른지 가볍게 본다. 틀리면 (false, 까닭).
function PartKit.validate(data): (boolean, string?)
	if type(data) ~= "table" or data.format ~= "partkit" then
		return false, "partkit 자료가 아니다"
	end
	if data.version ~= 1 then
		return false, "모르는 version: " .. tostring(data.version)
	end
	if type(data.parts) ~= "table" or #data.parts == 0 then
		return false, "parts 가 비었다"
	end
	for i, part in data.parts do
		if not CLASS_OF[part.shape] then
			return false, `parts[{i}]: 모르는 shape {tostring(part.shape)}`
		end
		if type(part.size) ~= "table" or #part.size ~= 3 or type(part.cframe) ~= "table" or #part.cframe ~= 12 then
			return false, `parts[{i}]: size 는 3개, cframe 은 12개 숫자여야 한다`
		end
	end
	return true, nil
end

-- 자료를 "만들 파트 목록" 으로 바꾼다. 배율과 CornerWedge 보정을 여기서 끝낸다. 엔진을 부르지 않는다.
function PartKit.plan(data, scale: number?): { PartSpec }
	local ok, reason = PartKit.validate(data)
	if not ok then
		error("PartKit: " .. tostring(reason), 2)
	end
	local s = scale or 1
	local fix = PartKit.config.cornerWedgeYaw % 360
	local specs = table.create(#data.parts)
	for i, part in data.parts do
		local cf = Xform.scalePosition(part.cframe, s)
		local sx, sy, sz = part.size[1] * s, part.size[2] * s, part.size[3] * s
		if part.shape == "CornerWedge" and fix ~= 0 then
			cf = Xform.mul(cf, Xform.yaw(-fix))
			if fix % 180 ~= 0 then
				sx, sz = sz, sx
			end
		end
		specs[i] = {
			name = part.name or (part.shape .. i),
			className = CLASS_OF[part.shape],
			shape = if CLASS_OF[part.shape] == "Part" then part.shape else nil,
			size = { sx, sy, sz },
			cframe = cf,
			color = part.color or { 163, 162, 165 },
			material = part.material or "Plastic",
			transparency = part.transparency or 0,
			canCollide = part.canCollide ~= false,
		}
	end
	return specs
end

function PartKit.count(data): number
	return #data.parts
end

-- 재사용 창고: 클래스 이름 -> 쉬고 있는 파트 목록
local pools: { [string]: { any } } = {}

local function acquire(className: string, usePool: boolean?)
	if usePool then
		local list = pools[className]
		if list and #list > 0 then
			return table.remove(list)
		end
	end
	return Engine.Instance.new(className)
end

local function toCFrame(c: { number })
	return Engine.CFrame.new(c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], c[9], c[10], c[11], c[12])
end

PartKit.toCFrame = toCFrame

-- 자료를 Model 로 조립한다. 첫 파트가 PrimaryPart 가 되고, 모델의 피벗은 자료의 원점에 놓인다.
-- 그래서 model:PivotTo(cf) 로 옮기면 자료의 원점(보통 바닥 가운데)이 cf 에 온다.
function PartKit.build(data, options: BuildOptions?)
	local opt: BuildOptions = options or {}
	local specs = PartKit.plan(data, opt.scale)
	local origin = opt.cframe or Engine.CFrame.new()
	local anchored = opt.anchored ~= false
	local weld = if opt.weld ~= nil then opt.weld else not anchored
	local model = Engine.Instance.new("Model")
	model.Name = opt.name or data.name or "PartKitModel"
	local root = nil
	for _, spec in specs do
		local part = acquire(spec.className, opt.pool)
		part.Name = spec.name
		if spec.shape then
			part.Shape = Engine.Enum.PartType[spec.shape]
		end
		part.Size = Engine.Vector3.new(spec.size[1], spec.size[2], spec.size[3])
		part.CFrame = origin * toCFrame(spec.cframe)
		part.Color = Engine.Color3.fromRGB(spec.color[1], spec.color[2], spec.color[3])
		part.Material = Engine.Enum.Material[spec.material]
		part.Transparency = spec.transparency
		part.CanCollide = if opt.canCollide ~= nil then opt.canCollide else spec.canCollide
		part.Anchored = anchored
		part.Massless = if opt.massless and root ~= nil then true else false
		part.TopSurface = Engine.Enum.SurfaceType.Smooth
		part.BottomSurface = Engine.Enum.SurfaceType.Smooth
		if opt.castShadow ~= nil then
			part.CastShadow = opt.castShadow
		end
		if opt.collisionGroup then
			part.CollisionGroup = opt.collisionGroup
		end
		if root == nil then
			root = part
		elseif weld then
			local joint = Engine.Instance.new("WeldConstraint")
			joint.Part0 = root
			joint.Part1 = part
			joint.Parent = part
		end
		part.Parent = model
	end
	root.PivotOffset = root.CFrame:ToObjectSpace(origin)
	model.PrimaryPart = root
	if data.attachments then
		local s = opt.scale or 1
		for _, item in data.attachments do
			local attachment = Engine.Instance.new("Attachment")
			attachment.Name = item.name
			attachment.CFrame = root.CFrame:ToObjectSpace(origin * toCFrame(Xform.scalePosition(item.cframe, s)))
			attachment.Parent = root
		end
	end
	if opt.parent then
		model.Parent = opt.parent
	end
	return model
end

-- build() 로 만든 모델을 해체해 파트를 창고에 넣는다. 다음 build(…, { pool = true }) 가 꺼내 쓴다.
-- 적·탄환·부서지는 소품처럼 자주 만들고 없애는 것에 쓴다.
function PartKit.release(model)
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") then
			for _, sub in child:GetChildren() do
				sub:Destroy()
			end
			child.Parent = nil
			local list = pools[child.ClassName]
			if not list then
				list = {}
				pools[child.ClassName] = list
			end
			table.insert(list, child)
		end
	end
	model:Destroy()
end

function PartKit.poolSize(): number
	local n = 0
	for _, list in pools do
		n += #list
	end
	return n
end

function PartKit.clearPool()
	for _, list in pools do
		for _, part in list do
			part:Destroy()
		end
	end
	table.clear(pools)
end

-- 같은 모델을 많이 찍어 낼 때: 한 번만 조립해 두고 Clone 한다. 돌려받은 함수가 (cframe) -> Model 이다.
function PartKit.stamper(data, options: BuildOptions?)
	local base: BuildOptions = table.clone(options or {})
	local parent = base.parent
	base.parent = nil
	base.cframe = nil
	base.pool = false
	local template = PartKit.build(data, base)
	return function(cframe, parentOverride)
		local copy = template:Clone()
		if cframe then
			copy:PivotTo(cframe)
		end
		copy.Parent = parentOverride or parent
		return copy
	end
end

return PartKit
