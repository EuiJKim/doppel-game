--!nonstrict
--# selene: allow(incorrect_standard_library_use)
-- Lune 으로 도는 단위 시험.  roblox-runtime 폴더에서:  lune run tests/run.luau
-- 범위: 순수 계산(디코더, 좌표 변환, 조립 계획)과, 흉내 엔진 위에서의 호출 순서·대체 경로.
-- 범위 밖: 실제 엔진에서 그림이 어떻게 보이는지. 그것은 스튜디오에서만 확인할 수 있다.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Engine = require("../src/Engine")
local Mock = require("./MockEngine")
Mock.install(Engine)

local Codec = require("../src/Codec")
local ImageKit = require("../src/ImageKit")
local MeshKit = require("../src/MeshKit")
local PartKit = require("../src/PartKit")
local Xform = require("../src/Xform")

local expected = serde.decode("json", fs.readFile("tests/fixtures/expected.json"))
local RockMesh = require("./fixtures/RockMesh")
local CrateParts = require("./fixtures/CrateParts")
local PineParts = require("./fixtures/PineParts")
local NoiseImage = require("./fixtures/NoiseImage")

local passed, failed = 0, 0

local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
		print("  ok   " .. name)
	else
		failed += 1
		print("  FAIL " .. name .. "\n       " .. tostring(err))
	end
end

local function near(a: number, b: number, tolerance: number?): boolean
	return math.abs(a - b) <= (tolerance or 1e-5)
end

local function sameList(got: { number }, want: { number }, tolerance: number?, label: string?)
	assert(#got == #want, `{label or "list"}: 길이 {#got} ~= {#want}`)
	for i = 1, #want do
		if not near(got[i], want[i], tolerance) then
			error(`{label or "list"}[{i}]: {got[i]} ~= {want[i]}`)
		end
	end
end

local function bytes(buf: buffer): { number }
	local out = table.create(buffer.len(buf))
	for i = 0, buffer.len(buf) - 1 do
		out[i + 1] = buffer.readu8(buf, i)
	end
	return out
end

print("Codec")
test("base64: 파이썬이 만든 글자를 같은 바이트로 푼다 (채움 글자 유무 모두)", function()
	for _, case in expected.base64 do
		sameList(bytes(Codec.base64Decode(case.text)), case.bytes, 0, "base64 " .. case.text)
	end
end)
test("base64: 잘못된 글자는 오류", function()
	assert(not pcall(Codec.base64Decode, "AB*D"))
	assert(not pcall(Codec.base64Decode, "A"))
end)
test("decodeMesh: 위치·노멀·색·UV·색인이 파이썬 디코더와 같다", function()
	local arrays = MeshKit.decode(RockMesh)
	local want = expected.mesh
	assert(arrays.triangleCount == want.triangles)
	sameList(arrays.positions, want.positions, 1e-4, "positions")
	sameList(arrays.normals, want.normals, 1e-4, "normals")
	sameList(arrays.colors, want.colors, 0, "colors")
	sameList(arrays.uvs, want.uvs, 1e-4, "uvs")
	sameList(arrays.triPositions, want.triPositions, 0, "triPositions")
	sameList(arrays.triNormals, want.triNormals, 0, "triNormals")
	sameList(arrays.triColors, want.triColors, 0, "triColors")
	sameList(arrays.triUVs, want.triUVs, 0, "triUVs")
end)
test("decodeMesh: 위치가 머리말의 경계 상자 안에 있다", function()
	local arrays = MeshKit.decode(RockMesh)
	for i = 1, #arrays.positions do
		local axis = (i - 1) % 3 + 1
		local v = arrays.positions[i]
		assert(v >= RockMesh.boundsMin[axis] - 1e-3 and v <= RockMesh.boundsMax[axis] + 1e-3)
	end
end)
test("decodeMesh: 잘린 자료와 엉뚱한 자료는 오류", function()
	local good = Codec.payload(RockMesh)
	local cut = buffer.create(buffer.len(good) - 2)
	buffer.copy(cut, 0, good, 0, buffer.len(good) - 2)
	assert(not pcall(Codec.decodeMesh, cut))
	assert(not pcall(Codec.decodeMesh, buffer.fromstring("XXXX")))
end)
test("decodeImage: 팔레트 압축 그림(mode 1)을 원래 픽셀로 푼다", function()
	local width, height, pixels = ImageKit.decode(RockMesh.texture)
	assert(width == expected.atlas.width and height == expected.atlas.height)
	assert(buffer.readu8(Codec.payload(RockMesh.texture), 8) == 1, "이 견본은 mode 1 이어야 한다")
	sameList(bytes(pixels), expected.atlas.pixels, 0, "atlas")
end)
test("decodeImage: 압축 안 한 그림(mode 0)을 원래 픽셀로 푼다", function()
	local width, height, pixels = ImageKit.decode(NoiseImage)
	assert(width == 7 and height == 5)
	assert(buffer.readu8(Codec.payload(NoiseImage), 8) == 0, "이 견본은 mode 0 이어야 한다")
	sameList(bytes(pixels), expected.noise.pixels, 0, "noise")
end)
test("averageColor: 알파 0 픽셀은 빼고 평균한다", function()
	local buf = buffer.create(12)
	buffer.writeu32(buf, 0, 0xFF0000FF) -- r=255, a=255
	buffer.writeu32(buf, 4, 0xFF000001) -- r=1, a=255
	buffer.writeu32(buf, 8, 0x00FFFFFF) -- a=0 (세지 않는다)
	local r, g, b = Codec.averageColor(buf)
	assert(r == 128 and g == 0 and b == 0, `{r},{g},{b}`)
end)

print("Xform")
test("mul: 항등원과 역변환", function()
	local a = { 1, 2, 3, 0, 0, 1, 0, 1, 0, -1, 0, 0 }
	sameList(Xform.mul(a, Xform.IDENTITY), a)
	sameList(Xform.mul(Xform.IDENTITY, a), a)
	sameList(Xform.mul(a, Xform.inverse(a)), Xform.IDENTITY)
end)
test("yaw: 90도는 -Z 를 -X 로 보낸다 (CFrame.Angles(0, pi/2, 0) 과 같은 방향)", function()
	local x, y, z = Xform.apply(Xform.yaw(90), 0, 0, -1)
	assert(near(x, -1) and near(y, 0) and near(z, 0))
	sameList(Xform.mul(Xform.yaw(90), Xform.yaw(270)), Xform.IDENTITY)
	sameList(
		Xform.yaw(30),
		{ 0, 0, 0, math.cos(math.rad(30)), 0, math.sin(math.rad(30)), 0, 1, 0, -math.sin(math.rad(30)), 0, math.cos(math.rad(30)) }
	)
end)
test("mul: 옮기고 돌리는 순서 (a * b 는 b 를 a 의 좌표계에서 적용)", function()
	local m = Xform.mul(Xform.translation(10, 0, 0), Xform.yaw(90))
	local x, y, z = Xform.apply(m, 0, 0, -1)
	assert(near(x, 9) and near(y, 0) and near(z, 0))
end)

print("PartKit.plan (순수 계산)")
local function partBounds(specs)
	local lo, hi = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
	for _, spec in specs do
		for sx = -1, 1, 2 do
			for sy = -1, 1, 2 do
				for sz = -1, 1, 2 do
					local p = { Xform.apply(spec.cframe, sx * spec.size[1] / 2, sy * spec.size[2] / 2, sz * spec.size[3] / 2) }
					for k = 1, 3 do
						lo[k], hi[k] = math.min(lo[k], p[k]), math.max(hi[k], p[k])
					end
				end
			end
		end
	end
	return lo, hi
end
test("plan: 파트 수와 클래스 이름", function()
	local specs = PartKit.plan(CrateParts)
	assert(#specs == expected.crate.parts)
	for _, spec in specs do
		assert(spec.className == "Part" and spec.shape == "Block")
		assert(spec.canCollide == true and spec.transparency == 0)
	end
	local pine = PartKit.plan(PineParts)
	assert(pine[1].shape == "Cylinder" and pine[2].className == "CornerWedgePart" and pine[2].shape == nil)
end)
test("plan: 경계 상자가 파이썬이 계산한 값과 같다", function()
	local lo, hi = partBounds(PartKit.plan(PineParts))
	sameList(lo, expected.pine.boundsMin, 2e-3, "boundsMin")
	sameList(hi, expected.pine.boundsMax, 2e-3, "boundsMax")
end)
test("plan: scale 은 크기와 위치를 함께 늘린다", function()
	local lo, hi = partBounds(PartKit.plan(PineParts, 2.5))
	for k = 1, 3 do
		assert(near(lo[k], expected.pine.boundsMin[k] * 2.5, 5e-3) and near(hi[k], expected.pine.boundsMax[k] * 2.5, 5e-3))
	end
end)
test("plan: cornerWedgeYaw 보정 — 엔진의 꼭대기 모서리가 달라도 같은 자리에 꼭대기가 온다", function()
	-- 자료의 약속: 꼭대기는 파트 좌표 (+X/2, +Y/2, -Z/2).
	-- 엔진의 꼭대기가 Y 축으로 yaw 만큼 돌아간 모서리에 있다고 치고, 보정 뒤 세계 좌표가 같은지 본다.
	local base = PartKit.plan(PineParts)
	for _, yaw in { 90, 180, 270 } do
		PartKit.config.cornerWedgeYaw = yaw
		local fixed = PartKit.plan(PineParts)
		PartKit.config.cornerWedgeYaw = 0
		for i, spec in base do
			if spec.className == "CornerWedgePart" then
				local want = { Xform.apply(spec.cframe, spec.size[1] / 2, spec.size[2] / 2, -spec.size[3] / 2) }
				local f = fixed[i]
				-- 엔진 도형의 꼭대기: (+X/2, +Y/2, -Z/2) 를 yaw 만큼 돌린 모서리
				local ax, ay, az = Xform.apply(Xform.yaw(yaw), 1, 1, -1)
				local got = { Xform.apply(f.cframe, ax * f.size[1] / 2, ay * f.size[2] / 2, az * f.size[3] / 2) }
				sameList(got, want, 1e-4, `yaw {yaw} part {i}`)
			end
		end
	end
end)
test("validate: 잘못된 자료를 걸러 낸다", function()
	assert(PartKit.validate(CrateParts))
	assert(not PartKit.validate({ format = "meshkit" }))
	assert(not PartKit.validate({ format = "partkit", version = 1, parts = {} }))
	assert(not PartKit.validate({
		format = "partkit",
		version = 1,
		parts = { { shape = "Cone", size = { 1, 1, 1 }, cframe = Xform.IDENTITY } },
	}))
	assert(not pcall(PartKit.plan, { format = "partkit", version = 2, parts = {} }))
end)

print("PartKit.build (흉내 엔진)")
test("build: 모델·파트·용접·피벗", function()
	local origin = Mock.CFrame.new(100, 5, -20)
	local model = PartKit.build(PineParts, { cframe = origin, anchored = false })
	local children = model:GetChildren()
	assert(#children == expected.pine.parts)
	assert(model.PrimaryPart == children[1])
	local welds = 0
	for i, part in children do
		assert(part.Anchored == false)
		for _, sub in part:GetChildren() do
			if sub.ClassName == "WeldConstraint" then
				welds += 1
				assert(sub.Part0 == model.PrimaryPart and sub.Part1 == part)
			end
		end
		assert(i > 1 or #part:GetChildren() == 0)
	end
	assert(welds == expected.pine.parts - 1)
	sameList(model:GetPivot().c, origin.c, 1e-5, "pivot")
	assert(children[1].Shape == "Enum.PartType.Cylinder" and children[1].Material == "Enum.Material.Wood")
end)
test("build: 기본은 고정(anchored)이고 용접을 만들지 않는다", function()
	local model = PartKit.build(CrateParts)
	for _, part in model:GetChildren() do
		assert(part.Anchored == true and #part:GetChildren() == 0)
	end
end)
test("build: 붙임점(Attachment)이 모델 원점 기준 자리에 놓인다", function()
	local data = table.clone(CrateParts)
	data.attachments = { { name = "Top", cframe = { 0, 4, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 } } }
	local model = PartKit.build(data, { cframe = Mock.CFrame.new(1, 2, 3) })
	local root = model.PrimaryPart
	local attachment = root:GetChildren()[1]
	assert(attachment.ClassName == "Attachment" and attachment.Name == "Top")
	local world = root.CFrame * attachment.CFrame
	sameList({ world.X, world.Y, world.Z }, { 1, 6, 3 }, 1e-5, "attachment")
end)
test("release / pool: 파트를 다시 쓴다", function()
	PartKit.clearPool()
	local model = PartKit.build(CrateParts, { anchored = false })
	local before = Mock.created.Part
	PartKit.release(model)
	assert(PartKit.poolSize() == expected.crate.parts)
	local again = PartKit.build(CrateParts, { pool = true })
	assert(Mock.created.Part == before, "새 Part 를 만들지 않아야 한다")
	assert(PartKit.poolSize() == 0)
	for _, part in again:GetChildren() do
		assert(#part:GetChildren() == 0, "예전 용접이 남아 있으면 안 된다")
	end
end)
test("stamper: 한 번 조립하고 복제해서 옮긴다", function()
	local stamp = PartKit.stamper(PineParts)
	local before = Mock.created.CornerWedgePart
	local copy = stamp(Mock.CFrame.new(7, 0, 9))
	assert(#copy:GetChildren() == expected.pine.parts)
	sameList(copy:GetPivot().c, Mock.CFrame.new(7, 0, 9).c, 1e-5, "pivot")
	assert(Mock.created.CornerWedgePart > before)
end)

print("ImageKit / MeshKit (흉내 엔진)")
test("ImageKit.create: 크기와 픽셀을 그대로 넘긴다", function()
	Mock.failure = nil
	local image = ImageKit.create(NoiseImage)
	assert(image and image.Size.X == 7 and image.Size.Y == 5)
	assert(buffer.len(image.written.pixels) == 7 * 5 * 4)
end)
test("ImageKit.apply: 실패하면 평균 색으로 대신하고 false", function()
	Mock.failure = "disabled"
	local part = Mock.Instance.new("MeshPart")
	assert(ImageKit.apply(part, RockMesh.texture) == false)
	assert(part.Color ~= nil and part.TextureContent == nil)
	assert(ImageKit.lastError ~= nil)
	local label = Mock.Instance.new("ImageLabel")
	Mock.failure = "memory"
	assert(ImageKit.apply(label, NoiseImage) == false and label.BackgroundColor3 ~= nil)
	Mock.failure = nil
	assert(ImageKit.apply(label, NoiseImage) == true and label.ImageContent ~= nil)
end)
test("MeshKit.build: 성공 경로 — 꼭짓점·삼각형·속성 수, 텍스처, 피벗", function()
	Mock.failure = nil
	MeshKit.reset()
	local origin = Mock.CFrame.new(10, 0, 0)
	local part, kind = MeshKit.build(RockMesh, { cframe = origin })
	assert(kind == "mesh" and part.ClassName == "MeshPart", tostring(MeshKit.lastError))
	local mesh = part.MeshContent.Object
	local arrays = MeshKit.decode(RockMesh)
	assert(#mesh.vertices == arrays.positionCount and #mesh.faces == arrays.triangleCount)
	for _, face in mesh.faces do
		assert(#face.n == 3 and #face.c == 3 and #face.uv == 3)
	end
	assert(part.TextureContent ~= nil and part.CollisionFidelity == "Enum.CollisionFidelity.Hull")
	sameList(part:GetPivot().c, origin.c, 1e-4, "pivot")
	local again = MeshKit.build(RockMesh)
	assert(again.MeshContent == part.MeshContent, "같은 자료는 EditableMesh 하나를 같이 쓴다")
	MeshKit.unload(RockMesh)
	assert(mesh.destroyed)
end)
test("MeshKit.build: 설정이 꺼져 있으면 조용히 파트 대체물로 넘어간다", function()
	Mock.failure = "disabled"
	MeshKit.reset()
	local reasonSeen = nil
	local thing, kind = MeshKit.build(RockMesh, {
		cframe = Mock.CFrame.new(0, 3, 0),
		onFallback = function(reason)
			reasonSeen = reason
		end,
	})
	assert(kind == "parts" and thing.ClassName == "Model")
	assert(#thing:GetChildren() == #RockMesh.fallback.parts)
	assert(reasonSeen ~= nil and MeshKit.enabled == false)
	sameList(thing:GetPivot().c, Mock.CFrame.new(0, 3, 0).c, 1e-5, "pivot")
	-- 그 뒤로는 엔진을 다시 건드리지 않는다
	Mock.failure = nil
	local count = #Mock.meshes
	local _, kind2 = MeshKit.build(RockMesh)
	assert(kind2 == "parts" and #Mock.meshes == count)
end)
test("MeshKit.build: 서버에서는 엔진을 건드리지 않고 대체물로 (allowServer 로 풀 수 있다)", function()
	Mock.failure = nil
	MeshKit.reset()
	Engine.RunService = {
		IsServer = function()
			return true
		end,
		IsClient = function()
			return false
		end,
	}
	local count = #Mock.meshes
	local _, kind = MeshKit.build(RockMesh)
	assert(kind == "parts" and #Mock.meshes == count and MeshKit.enabled == true)
	local _, kind2 = MeshKit.build(RockMesh, { allowServer = true })
	assert(kind2 == "mesh")
	MeshKit.unload(RockMesh)
	Engine.RunService = nil
end)
test("MeshKit.build: 메모리 예산 초과(nil)도 대체물로", function()
	Mock.failure = "memory"
	MeshKit.reset()
	local _, kind = MeshKit.build(RockMesh)
	assert(kind == "parts")
end)
test("MeshKit.build: 자료가 깨졌으면 그 자료만 대체물로, 엔진 사용은 계속", function()
	Mock.failure = nil
	MeshKit.reset()
	local broken = table.clone(RockMesh)
	broken.data = "AAAA"
	local _, kind = MeshKit.build(broken)
	assert(kind == "parts" and MeshKit.enabled == true)
	local noFallback = table.clone(broken)
	noFallback.fallback = nil
	local nothing, kind2 = MeshKit.build(noFallback)
	assert(nothing == nil and kind2 == "none")
	local _, kind3 = MeshKit.build(RockMesh)
	assert(kind3 == "mesh")
end)

print("견본 자료 (asset-studio/mesh/samples/luau)")
local SAMPLE_DIR = "../mesh/samples/luau"
if fs.isDir(SAMPLE_DIR) then
	test("견본의 모든 *Mesh.luau 가 풀리고 한도 안이며 대체물 계획이 선다", function()
		local count = 0
		for _, file in fs.readDir(SAMPLE_DIR) do
			if string.sub(file, -9) == "Mesh.luau" then
				local data = require(`../{SAMPLE_DIR}/{string.sub(file, 1, -6)}`)
				local arrays = MeshKit.decode(data)
				assert(arrays.triangleCount == data.triangles and arrays.triangleCount > 0)
				assert(MeshKit.checkLimits(arrays))
				assert(#PartKit.plan(data.fallback) > 0)
				if data.texture then
					local width, height, pixels = ImageKit.decode(data.texture)
					assert(buffer.len(pixels) == width * height * 4)
				end
				count += 1
			end
		end
		assert(count >= 6, `견본이 {count}개뿐이다`)
	end)
	test("견본의 모든 *Parts.luau 가 계획으로 바뀐다", function()
		local count = 0
		for _, file in fs.readDir(SAMPLE_DIR) do
			if string.sub(file, -10) == "Parts.luau" then
				local data = require(`../{SAMPLE_DIR}/{string.sub(file, 1, -6)}`)
				assert(#PartKit.plan(data) == #data.parts)
				count += 1
			end
		end
		assert(count >= 6, `견본이 {count}개뿐이다`)
	end)
else
	print("  (견본 폴더가 없어 건너뜀)")
end

print(`\n통과 {passed}, 실패 {failed}`)
if failed > 0 then
	process.exit(1)
end
