--!nonstrict
--# selene: allow(incorrect_standard_library_use)
-- 흉내 엔진. 진짜 로블록스 엔진이 아니다. PartKit / MeshKit / ImageKit 이 엔진을 "어떤 순서로, 어떤 값으로"
-- 부르는지만 Lune 에서 확인하려고 만든 최소한의 가짜다. 그림이 실제로 어떻게 보이는지는 여기서 알 수 없다.

local Xform = require("../src/Xform")

local Mock = {}

-- CFrame ----------------------------------------------------------------
local CFrameMeta = {}
CFrameMeta.__index = CFrameMeta

local function cf(c)
	return setmetatable({ c = c, X = c[1], Y = c[2], Z = c[3] }, CFrameMeta)
end

CFrameMeta.__mul = function(a, b)
	return cf(Xform.mul(a.c, b.c))
end

function CFrameMeta:ToObjectSpace(other)
	return cf(Xform.mul(Xform.inverse(self.c), other.c))
end

function CFrameMeta:GetComponents()
	return table.unpack(self.c)
end

Mock.CFrame = {
	new = function(...)
		local args = { ... }
		if #args == 0 then
			return cf(table.clone(Xform.IDENTITY))
		elseif #args == 3 then
			return cf(Xform.translation(args[1], args[2], args[3]))
		end
		assert(#args == 12, "흉내 CFrame.new 는 0, 3, 12개 인자만 받는다")
		return cf(args)
	end,
}

-- Vector / Color / Enum / Content ------------------------------------------
local Vector3Meta = {}
Vector3Meta.__index = Vector3Meta
Vector3Meta.__mul = function(a, b)
	return Mock.Vector3.new(a.X * b, a.Y * b, a.Z * b)
end
Mock.Vector3 = {
	new = function(x, y, z)
		return setmetatable({ X = x, Y = y, Z = z }, Vector3Meta)
	end,
}
Mock.Vector2 = {
	new = function(x, y)
		return { X = x, Y = y }
	end,
}
Mock.Color3 = {
	fromRGB = function(r, g, b)
		return { R = r / 255, G = g / 255, B = b / 255, r255 = r, g255 = g, b255 = b }
	end,
}
Mock.Enum = setmetatable({}, {
	__index = function(_, enumName)
		return setmetatable({}, {
			__index = function(_, item)
				return `Enum.{enumName}.{item}`
			end,
		})
	end,
})
Mock.Content = {
	fromObject = function(object)
		return { Object = object }
	end,
}

-- Instance ---------------------------------------------------------------
local BASE_PARTS = { Part = true, WedgePart = true, CornerWedgePart = true, MeshPart = true }
Mock.created = {} :: { [string]: number }

local InstanceMeta = {}

local methods = {}

function methods:GetChildren()
	return table.clone(self._children)
end

function methods:IsA(className)
	if className == "BasePart" then
		return BASE_PARTS[self.ClassName] == true
	end
	return self.ClassName == className
end

function methods:Destroy()
	self.Parent = nil
	self._destroyed = true
	for _, child in table.clone(self._children) do
		child:Destroy()
	end
end

function methods:Clone()
	local copy = Mock.Instance.new(self.ClassName)
	for key, value in self._props do
		if key ~= "Parent" and key ~= "PrimaryPart" then
			copy._props[key] = value
		end
	end
	for _, child in self._children do
		local childCopy = child:Clone()
		childCopy.Parent = copy
		if self._props.PrimaryPart == child then
			copy._props.PrimaryPart = childCopy
		end
	end
	return copy
end

function methods:GetPivot()
	if self.ClassName == "Model" then
		local root = self.PrimaryPart
		return root.CFrame * root.PivotOffset
	end
	return self.CFrame * (self.PivotOffset or Mock.CFrame.new())
end

function methods:PivotTo(target)
	local pivot = self:GetPivot()
	local move = function(part)
		part.CFrame = target * pivot:ToObjectSpace(part.CFrame)
	end
	if self.ClassName == "Model" then
		for _, child in self._children do
			if child:IsA("BasePart") then
				move(child)
			end
		end
	else
		move(self)
	end
end

InstanceMeta.__index = function(self, key)
	if methods[key] then
		return methods[key]
	end
	return rawget(self, "_props")[key]
end

InstanceMeta.__newindex = function(self, key, value)
	local props = rawget(self, "_props")
	if key == "Parent" then
		local old = props.Parent
		if old then
			local index = table.find(old._children, self)
			if index then
				table.remove(old._children, index)
			end
		end
		if value then
			table.insert(value._children, self)
		end
	end
	props[key] = value
end

Mock.Instance = {
	new = function(className)
		Mock.created[className] = (Mock.created[className] or 0) + 1
		return setmetatable({ _props = { ClassName = className, Name = className }, _children = {} }, InstanceMeta)
	end,
}

-- AssetService -----------------------------------------------------------
-- failure: nil(정상) | "disabled"(오류를 던진다: 설정이 꺼진 게임) | "memory"(nil 을 돌려준다: 메모리 예산 초과)
Mock.failure = nil :: string?
Mock.meshes = {}
Mock.images = {}

local function newEditableMesh()
	local mesh = { vertices = {}, normals = {}, colors = {}, uvs = {}, faces = {}, destroyed = false }
	function mesh:AddVertex(v)
		table.insert(self.vertices, v)
		return 1000 + #self.vertices
	end
	function mesh:AddNormal(v)
		table.insert(self.normals, v)
		return 2000 + #self.normals
	end
	function mesh:AddColor(c, alpha)
		table.insert(self.colors, { color = c, alpha = alpha })
		return 3000 + #self.colors
	end
	function mesh:AddUV(v)
		table.insert(self.uvs, v)
		return 4000 + #self.uvs
	end
	function mesh:AddTriangle(a, b, c)
		table.insert(self.faces, { v = { a, b, c } })
		return 5000 + #self.faces
	end
	function mesh:SetFaceNormals(face, ids)
		self.faces[face - 5000].n = ids
	end
	function mesh:SetFaceColors(face, ids)
		self.faces[face - 5000].c = ids
	end
	function mesh:SetFaceUVs(face, ids)
		self.faces[face - 5000].uv = ids
	end
	function mesh:Destroy()
		self.destroyed = true
	end
	return mesh
end

Mock.AssetService = {}

function Mock.AssetService:CreateEditableMesh()
	if Mock.failure == "disabled" then
		error("EditableMesh APIs are not enabled for this experience (흉내)")
	elseif Mock.failure == "memory" then
		return nil
	end
	local mesh = newEditableMesh()
	table.insert(Mock.meshes, mesh)
	return mesh
end

function Mock.AssetService:CreateMeshPartAsync(content, options)
	local mesh = content.Object
	local lo, hi = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
	for _, v in mesh.vertices do
		lo = { math.min(lo[1], v.X), math.min(lo[2], v.Y), math.min(lo[3], v.Z) }
		hi = { math.max(hi[1], v.X), math.max(hi[2], v.Y), math.max(hi[3], v.Z) }
	end
	local part = Mock.Instance.new("MeshPart")
	part.Size = Mock.Vector3.new(hi[1] - lo[1], hi[2] - lo[2], hi[3] - lo[3])
	part.CFrame = Mock.CFrame.new()
	part.MeshContent = content
	part.CollisionFidelity = options and options.CollisionFidelity
	return part
end

function Mock.AssetService:CreateEditableImage(options)
	if Mock.failure == "disabled" then
		error("EditableImage APIs are not enabled for this experience (흉내)")
	elseif Mock.failure == "memory" then
		return nil
	end
	local image = { Size = options.Size, destroyed = false }
	image.WritePixelsBuffer = function(target, position, size, pixels)
		target.written = { position = position, size = size, pixels = pixels }
	end
	image.Destroy = function(target)
		target.destroyed = true
	end
	table.insert(Mock.images, image)
	return image
end

-- src/Engine.luau 의 칸을 흉내로 채운다.
function Mock.install(engine)
	engine.Instance = Mock.Instance
	engine.CFrame = Mock.CFrame
	engine.Vector3 = Mock.Vector3
	engine.Vector2 = Mock.Vector2
	engine.Color3 = Mock.Color3
	engine.Enum = Mock.Enum
	engine.Content = Mock.Content
	engine.AssetService = Mock.AssetService
end

return Mock
