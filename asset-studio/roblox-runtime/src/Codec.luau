--!strict
-- 자료 풀기 (순수 Luau). base64 글자 -> buffer, 그리고 meshkit / imagekit 이진 덩어리 읽기.
-- 형식은 asset-studio/mesh/export.py 머리말에 적혀 있다. 두 파일이 같은 형식을 써야 한다.

local Codec = {}

export type MeshArrays = {
	triangleCount: number,
	positionCount: number,
	boundsMin: { number },
	boundsSize: { number },
	positions: { number }, -- x, y, z 가 이어진 배열
	normals: { number }?, -- x, y, z (길이 1)
	colors: { number }?, -- r, g, b, a (0~255)
	uvs: { number }?, -- u, v (0~1, 원점은 왼쪽 위)
	triPositions: { number }, -- 삼각형마다 색인 3개 (1 부터)
	triNormals: { number }?,
	triColors: { number }?,
	triUVs: { number }?,
}

local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local LOOKUP: { [number]: number } = {}
for i = 1, #ALPHABET do
	LOOKUP[string.byte(ALPHABET, i)] = i - 1
end

-- base64 글자를 buffer 로 푼다. 채움 글자(=)는 있어도 되고 없어도 된다.
function Codec.base64Decode(text: string): buffer
	local n = #text
	while n > 0 and string.byte(text, n) == 61 do
		n -= 1
	end
	local size = (n * 3) // 4
	local out = buffer.create(size)
	local o = 0
	local i = 1
	while i + 3 <= n do
		local a, b, c, d = string.byte(text, i, i + 3)
		local va, vb, vc, vd = LOOKUP[a], LOOKUP[b], LOOKUP[c], LOOKUP[d]
		if not (va and vb and vc and vd) then
			error("base64: 잘못된 글자가 있다 (위치 " .. i .. ")", 2)
		end
		local v = va * 262144 + vb * 4096 + vc * 64 + vd
		buffer.writeu8(out, o, v // 65536)
		buffer.writeu8(out, o + 1, (v // 256) % 256)
		buffer.writeu8(out, o + 2, v % 256)
		o += 3
		i += 4
	end
	local rest = n - i + 1
	if rest == 1 then
		error("base64: 길이가 맞지 않는다", 2)
	elseif rest >= 2 then
		local va, vb = LOOKUP[string.byte(text, i)], LOOKUP[string.byte(text, i + 1)]
		local vc = if rest == 3 then LOOKUP[string.byte(text, i + 2)] else 0
		if not (va and vb and vc) then
			error("base64: 잘못된 글자가 있다 (끝부분)", 2)
		end
		local v = va * 262144 + vb * 4096 + vc * 64
		buffer.writeu8(out, o, v // 65536)
		if rest == 3 then
			buffer.writeu8(out, o + 1, (v // 256) % 256)
		end
	end
	return out
end

-- 자료 표({ encoding = "base64", data = "..." })에서 buffer 를 꺼낸다.
function Codec.payload(data: { [string]: any }): buffer
	if data.encoding ~= "base64" then
		error("모르는 encoding: " .. tostring(data.encoding), 2)
	end
	return Codec.base64Decode(data.data)
end

local function magic(buf: buffer): string
	if buffer.len(buf) < 4 then
		return ""
	end
	return buffer.readstring(buf, 0, 4)
end

-- "MKB1" 덩어리를 숫자 배열들로 푼다.
function Codec.decodeMesh(buf: buffer): MeshArrays
	if magic(buf) ~= "MKB1" or buffer.len(buf) < 52 then
		error("meshkit: MKB1 덩어리가 아니다", 2)
	end
	local flags = buffer.readu8(buf, 4)
	local nPos = buffer.readu32(buf, 8)
	local nNrm = buffer.readu32(buf, 12)
	local nCol = buffer.readu32(buf, 16)
	local nUV = buffer.readu32(buf, 20)
	local nTri = buffer.readu32(buf, 24)
	local hasN, hasC, hasUV = bit32.band(flags, 1) ~= 0, bit32.band(flags, 2) ~= 0, bit32.band(flags, 4) ~= 0
	local streams = 1 + (if hasN then 1 else 0) + (if hasC then 1 else 0) + (if hasUV then 1 else 0)
	local expect = 52
		+ nPos * 6
		+ (if hasN then nNrm * 3 else 0)
		+ (if hasC then nCol * 4 else 0)
		+ (if hasUV then nUV * 4 else 0)
		+ nTri * 6 * streams
	if buffer.len(buf) ~= expect then
		error(`meshkit: 길이가 맞지 않는다 (있는 것 {buffer.len(buf)}, 있어야 할 것 {expect})`, 2)
	end
	local minX, minY, minZ = buffer.readf32(buf, 28), buffer.readf32(buf, 32), buffer.readf32(buf, 36)
	local sx, sy, sz = buffer.readf32(buf, 40) / 65535, buffer.readf32(buf, 44) / 65535, buffer.readf32(buf, 48) / 65535
	local o = 52
	local positions = table.create(nPos * 3)
	for i = 0, nPos - 1 do
		positions[i * 3 + 1] = minX + buffer.readu16(buf, o) * sx
		positions[i * 3 + 2] = minY + buffer.readu16(buf, o + 2) * sy
		positions[i * 3 + 3] = minZ + buffer.readu16(buf, o + 4) * sz
		o += 6
	end
	local normals: { number }? = nil
	if hasN then
		local list = table.create(nNrm * 3)
		for i = 0, nNrm - 1 do
			local x, y, z = buffer.readi8(buf, o), buffer.readi8(buf, o + 1), buffer.readi8(buf, o + 2)
			local len = math.sqrt(x * x + y * y + z * z)
			if len < 1e-9 then
				x, y, z, len = 0, 1, 0, 1
			end
			list[i * 3 + 1], list[i * 3 + 2], list[i * 3 + 3] = x / len, y / len, z / len
			o += 3
		end
		normals = list
	end
	local colors: { number }? = nil
	if hasC then
		local list = table.create(nCol * 4)
		for i = 1, nCol * 4 do
			list[i] = buffer.readu8(buf, o)
			o += 1
		end
		colors = list
	end
	local uvs: { number }? = nil
	if hasUV then
		local list = table.create(nUV * 2)
		for i = 1, nUV * 2 do
			list[i] = buffer.readu16(buf, o) / 65535
			o += 2
		end
		uvs = list
	end
	local columns: { { number } } = {}
	for s = 1, streams do
		columns[s] = table.create(nTri * 3)
	end
	local limits = { nPos }
	if hasN then
		table.insert(limits, nNrm)
	end
	if hasC then
		table.insert(limits, nCol)
	end
	if hasUV then
		table.insert(limits, nUV)
	end
	for t = 0, nTri - 1 do
		for s = 1, streams do
			local column, limit = columns[s], limits[s]
			for k = 1, 3 do
				local index = buffer.readu16(buf, o)
				if index >= limit then
					error("meshkit: 색인이 범위를 벗어난다", 2)
				end
				column[t * 3 + k] = index + 1
				o += 2
			end
		end
	end
	local nextColumn = 2
	local function take(has: boolean): { number }?
		if not has then
			return nil
		end
		local column = columns[nextColumn]
		nextColumn += 1
		return column
	end
	return {
		triangleCount = nTri,
		positionCount = nPos,
		boundsMin = { minX, minY, minZ },
		boundsSize = { sx * 65535, sy * 65535, sz * 65535 },
		positions = positions,
		normals = normals,
		colors = colors,
		uvs = uvs,
		triPositions = columns[1],
		triNormals = take(hasN),
		triColors = take(hasC),
		triUVs = take(hasUV),
	}
end

-- "IKB1" 덩어리를 (너비, 높이, RGBA buffer) 로 푼다. buffer 는 EditableImage:WritePixelsBuffer 에 그대로 넣을 수 있다.
function Codec.decodeImage(buf: buffer): (number, number, buffer)
	if magic(buf) ~= "IKB1" or buffer.len(buf) < 12 then
		error("imagekit: IKB1 덩어리가 아니다", 2)
	end
	local width, height = buffer.readu16(buf, 4), buffer.readu16(buf, 6)
	local mode = buffer.readu8(buf, 8)
	local paletteCount = buffer.readu16(buf, 10)
	local total = width * height * 4
	local out = buffer.create(total)
	if mode == 0 then
		if buffer.len(buf) ~= 12 + total then
			error("imagekit: 길이가 맞지 않는다", 2)
		end
		buffer.copy(out, 0, buf, 12, total)
	elseif mode == 1 then
		local paletteAt = 12
		local o = paletteAt + paletteCount * 4
		local w = 0
		local len = buffer.len(buf)
		while o + 1 < len do
			local run = buffer.readu8(buf, o) + 1
			local index = buffer.readu8(buf, o + 1)
			o += 2
			if index >= paletteCount or w + run * 4 > total then
				error("imagekit: 압축 자료가 깨졌다", 2)
			end
			local pixel = buffer.readu32(buf, paletteAt + index * 4)
			for _ = 1, run do
				buffer.writeu32(out, w, pixel)
				w += 4
			end
		end
		if w ~= total then
			error("imagekit: 픽셀 수가 맞지 않는다", 2)
		end
	else
		error("imagekit: 모르는 mode " .. mode, 2)
	end
	return width, height, out
end

-- RGBA buffer 의 평균 색 (0~255). 알파가 0 인 픽셀은 빼고 센다. 텍스처를 못 쓸 때의 단색 대체에 쓴다.
function Codec.averageColor(pixels: buffer): (number, number, number)
	local r, g, b, n = 0, 0, 0, 0
	for o = 0, buffer.len(pixels) - 4, 4 do
		if buffer.readu8(pixels, o + 3) > 0 then
			r += buffer.readu8(pixels, o)
			g += buffer.readu8(pixels, o + 1)
			b += buffer.readu8(pixels, o + 2)
			n += 1
		end
	end
	if n == 0 then
		return 128, 128, 128
	end
	return math.round(r / n), math.round(g / n), math.round(b / n)
end

return Codec
