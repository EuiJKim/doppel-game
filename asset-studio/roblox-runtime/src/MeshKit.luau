--!nonstrict
-- MeshKit: meshkit 자료(buffer 로 구운 삼각형 메시)를 EditableMesh 로 만들어 MeshPart 로 보여 준다.
-- 어디서든 실패하면 오류를 내지 않고, 자료에 함께 든 대체물(partkit)을 PartKit 으로 조립해 돌려준다.
--
-- 쓸 수 있는 조건 (자세한 것과 출처는 asset-studio/roblox-runtime/README.md):
--   * 게시된 게임에서는 "Allow Mesh / Image APIs" 설정을 켜야 한다. 꺼져 있으면 실패한다.
--   * 삼각형 20,000개, 꼭짓점 60,000개까지.
--   * 클라이언트에는 기기별 메모리 예산이 있다. 넘으면 CreateEditableMesh 가 nil 을 돌려준다.
--   * build() 는 기다릴 수 있다(CreateMeshPartAsync). task.spawn 안이나 기다려도 되는 곳에서 부른다.
--   * 서버에서 만들어 붙인 EditableMesh 는 클라이언트로 복제되지 않는다 (청록·자홍 체크무늬로 보인다).
--     그래서 서버에서 부르면 바로 대체물을 쓴다. 서버 안에서만 쓸 것이라면 allowServer = true 를 준다.

local Engine = if script then require(script.Parent.Engine) else require("./Engine")
local Codec = if script then require(script.Parent.Codec) else require("./Codec")
local ImageKit = if script then require(script.Parent.ImageKit) else require("./ImageKit")
local PartKit = if script then require(script.Parent.PartKit) else require("./PartKit")

local MeshKit = {}

MeshKit.MAX_TRIANGLES = 20000 -- creator-docs EditableMesh.yaml "Limitations"
MeshKit.MAX_VERTICES = 60000
MeshKit.lastError = nil :: string?
-- false 로 두면 EditableMesh 를 아예 시도하지 않고 바로 대체물을 쓴다 (가장 안전한 길).
MeshKit.enabled = true

export type BuildOptions = {
	cframe: any?, -- 모델 원점이 놓일 CFrame
	scale: number?,
	anchored: boolean?, -- 기본 true
	canCollide: boolean?, -- 기본 true
	material: any?, -- Enum.Material (기본 SmoothPlastic)
	color: any?, -- Color3. 꼭짓점 색에 곱해진다 (기본 흰색)
	doubleSided: boolean?,
	castShadow: boolean?,
	collisionGroup: string?,
	name: string?,
	parent: any?,
	forceFallback: boolean?, -- true 면 EditableMesh 를 건너뛴다
	allowServer: boolean?, -- true 면 서버에서도 EditableMesh 를 만든다 (클라이언트에는 보이지 않는다)
	onFallback: ((reason: string) -> ())?, -- 대체물로 넘어갈 때 까닭을 알려 준다
	pool: boolean?, -- 대체물 조립 때 PartKit 창고를 쓴다
}

local decoded: { [any]: Codec.MeshArrays } = setmetatable({}, { __mode = "k" }) :: any
-- 자료 하나에 EditableMesh 하나. 여러 MeshPart 가 같이 가리킨다 (문서가 권하는 메모리 절약법).
local shared: { [any]: { mesh: any, content: any, texture: any? } } = {}

-- 지금 서버에서 돌고 있는가. (스튜디오의 Run 모드도 서버로 본다.)
function MeshKit.isServer(): boolean
	local runService = Engine.RunService
	if not runService then
		return false
	end
	return runService:IsServer() and not runService:IsClient()
end

-- 자료를 숫자 배열로 푼다. 순수 계산이다.
function MeshKit.decode(data): Codec.MeshArrays
	local hit = decoded[data]
	if hit then
		return hit
	end
	if type(data) ~= "table" or data.format ~= "meshkit" or data.version ~= 1 then
		error("MeshKit: meshkit 자료가 아니다", 2)
	end
	local arrays = Codec.decodeMesh(Codec.payload(data))
	if arrays.triangleCount ~= data.triangles then
		error("MeshKit: 머리말의 삼각형 수와 자료가 다르다", 2)
	end
	decoded[data] = arrays
	return arrays
end

-- 한도 안인지 본다. (true) 또는 (false, 까닭)
function MeshKit.checkLimits(arrays: Codec.MeshArrays): (boolean, string?)
	if arrays.triangleCount > MeshKit.MAX_TRIANGLES then
		return false, `삼각형 {arrays.triangleCount}개 > {MeshKit.MAX_TRIANGLES}`
	end
	if arrays.positionCount > MeshKit.MAX_VERTICES then
		return false, `꼭짓점 {arrays.positionCount}개 > {MeshKit.MAX_VERTICES}`
	end
	return true, nil
end

-- 숫자 배열을 EditableMesh 에 채운다. 엔진을 부른다 (Lune 에서는 흉내 엔진으로만 순서를 시험한다).
function MeshKit.fill(mesh, arrays: Codec.MeshArrays)
	local Vector3, Vector2, Color3 = Engine.Vector3, Engine.Vector2, Engine.Color3
	local p = arrays.positions
	local vertexIds = table.create(arrays.positionCount)
	for i = 1, arrays.positionCount do
		vertexIds[i] = mesh:AddVertex(Vector3.new(p[i * 3 - 2], p[i * 3 - 1], p[i * 3]))
	end
	local normalIds, colorIds, uvIds = nil, nil, nil
	if arrays.normals then
		local n = arrays.normals
		normalIds = table.create(#n // 3)
		for i = 1, #n // 3 do
			normalIds[i] = mesh:AddNormal(Vector3.new(n[i * 3 - 2], n[i * 3 - 1], n[i * 3]))
		end
	end
	if arrays.colors then
		local c = arrays.colors
		colorIds = table.create(#c // 4)
		for i = 1, #c // 4 do
			colorIds[i] = mesh:AddColor(Color3.fromRGB(c[i * 4 - 3], c[i * 4 - 2], c[i * 4 - 1]), c[i * 4] / 255)
		end
	end
	if arrays.uvs then
		local u = arrays.uvs
		uvIds = table.create(#u // 2)
		for i = 1, #u // 2 do
			uvIds[i] = mesh:AddUV(Vector2.new(u[i * 2 - 1], u[i * 2]))
		end
	end
	local tp, tn, tc, tu = arrays.triPositions, arrays.triNormals, arrays.triColors, arrays.triUVs
	for t = 0, arrays.triangleCount - 1 do
		local a, b, c = t * 3 + 1, t * 3 + 2, t * 3 + 3
		local face = mesh:AddTriangle(vertexIds[tp[a]], vertexIds[tp[b]], vertexIds[tp[c]])
		if tn and normalIds then
			mesh:SetFaceNormals(face, { normalIds[tn[a]], normalIds[tn[b]], normalIds[tn[c]] })
		end
		if tc and colorIds then
			mesh:SetFaceColors(face, { colorIds[tc[a]], colorIds[tc[b]], colorIds[tc[c]] })
		end
		if tu and uvIds then
			mesh:SetFaceUVs(face, { uvIds[tu[a]], uvIds[tu[b]], uvIds[tu[c]] })
		end
	end
end

local function acquireShared(data)
	local entry = shared[data]
	if entry then
		return entry
	end
	local arrays = MeshKit.decode(data)
	local ok, reason = MeshKit.checkLimits(arrays)
	if not ok then
		error(reason)
	end
	local service = Engine.AssetService
	if not service then
		error("AssetService 가 없다")
	end
	local mesh = service:CreateEditableMesh()
	if not mesh then
		error("CreateEditableMesh 가 nil 을 돌려줬다 (메모리 예산 초과)")
	end
	local filled, fillError = pcall(MeshKit.fill, mesh, arrays)
	if not filled then
		pcall(function()
			mesh:Destroy()
		end)
		error(fillError)
	end
	entry = { mesh = mesh, content = Engine.Content.fromObject(mesh), texture = nil }
	if data.texture then
		local image = ImageKit.create(data.texture)
		if image then
			entry.texture = Engine.Content.fromObject(image)
		end
	end
	shared[data] = entry
	return entry
end

local function buildMeshPart(data, opt: BuildOptions)
	local entry = acquireShared(data)
	local fidelity = Engine.Enum.CollisionFidelity[data.collision or "Hull"]
	local part = Engine.AssetService:CreateMeshPartAsync(entry.content, { CollisionFidelity = fidelity })
	local scale = opt.scale or 1
	local lo, hi = data.boundsMin, data.boundsMax
	-- 「미확인」MeshPart 의 중심이 메시 경계 상자의 가운데라고 보고 자리를 잡는다 (업로드한 메시는 그렇다).
	local center = Engine.CFrame.new((lo[1] + hi[1]) / 2 * scale, (lo[2] + hi[2]) / 2 * scale, (lo[3] + hi[3]) / 2 * scale)
	local origin = opt.cframe or Engine.CFrame.new()
	part.Name = opt.name or data.name or "MeshKitPart"
	if scale ~= 1 then
		part.Size = part.Size * scale
	end
	part.CFrame = origin * center
	part.PivotOffset = part.CFrame:ToObjectSpace(origin)
	part.Anchored = opt.anchored ~= false
	part.CanCollide = opt.canCollide ~= false
	part.Material = opt.material or Engine.Enum.Material.SmoothPlastic
	part.Color = opt.color or Engine.Color3.fromRGB(255, 255, 255)
	if opt.doubleSided ~= nil then
		part.DoubleSided = opt.doubleSided
	end
	if opt.castShadow ~= nil then
		part.CastShadow = opt.castShadow
	end
	if opt.collisionGroup then
		part.CollisionGroup = opt.collisionGroup
	end
	if entry.texture then
		part.TextureContent = entry.texture
	elseif data.texture and not opt.color then
		-- 텍스처를 못 만들었다: 평균 색으로 대신한다
		local ok, r, g, b = pcall(ImageKit.averageColor, data.texture)
		if ok then
			part.Color = Engine.Color3.fromRGB(r, g, b)
		end
	end
	if opt.parent then
		part.Parent = opt.parent
	end
	return part
end

-- 자료를 보여 줄 인스턴스를 만든다.
-- 돌려주는 값: (인스턴스, 종류)   종류는 "mesh"(MeshPart) | "parts"(Model, 대체물) | "none"(nil, 대체물도 없음)
-- 두 경우 모두 인스턴스:PivotTo(cf) 로 옮기면 자료의 원점이 cf 에 온다.
function MeshKit.build(data, options: BuildOptions?): (any, string)
	local opt: BuildOptions = options or {}
	local reason = nil
	if opt.forceFallback or not MeshKit.enabled then
		reason = "EditableMesh 를 쓰지 않도록 설정됨"
	elseif MeshKit.isServer() and not opt.allowServer then
		reason = "서버에서 만든 EditableMesh 는 클라이언트로 복제되지 않는다"
	else
		-- 자료 자체의 문제(깨짐, 한도 초과)는 그 자료만의 문제다. 엔진 쪽 실패와 나눠서 다룬다.
		local readable, arrays = pcall(MeshKit.decode, data)
		local within, why = false, nil
		if readable then
			within, why = MeshKit.checkLimits(arrays)
		end
		if not readable then
			reason = tostring(arrays)
		elseif not within then
			reason = tostring(why)
		else
			local ok, result = pcall(buildMeshPart, data, opt)
			if ok and result then
				return result, "mesh"
			end
			reason = tostring(result)
			-- 엔진이 거절하면(설정이 꺼져 있거나 메모리 부족) 같은 까닭으로 계속 실패한다. 다시 시도하지 않는다.
			MeshKit.enabled = false
		end
	end
	MeshKit.lastError = reason
	if opt.onFallback then
		opt.onFallback(reason)
	end
	if type(data) == "table" and data.fallback then
		local ok, model = pcall(PartKit.build, data.fallback, {
			cframe = opt.cframe,
			scale = opt.scale,
			anchored = opt.anchored,
			canCollide = opt.canCollide,
			castShadow = opt.castShadow,
			collisionGroup = opt.collisionGroup,
			name = opt.name,
			parent = opt.parent,
			pool = opt.pool,
		})
		if ok then
			return model, "parts"
		end
		MeshKit.lastError = reason .. " / 대체물 조립도 실패: " .. tostring(model)
	end
	return nil, "none"
end

-- 실패 뒤에 다시 시도하게 한다 (예: 설정을 켠 뒤).
function MeshKit.reset()
	MeshKit.enabled = true
	MeshKit.lastError = nil
end

-- 자료에 묶인 EditableMesh 를 놓아 준다. 그 자료로 만든 MeshPart 가 더 필요 없을 때 부른다.
function MeshKit.unload(data)
	local entry = shared[data]
	if entry then
		shared[data] = nil
		pcall(function()
			entry.mesh:Destroy()
		end)
	end
end

return MeshKit
