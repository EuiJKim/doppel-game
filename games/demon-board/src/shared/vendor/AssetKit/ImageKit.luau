--!nonstrict
-- ImageKit: imagekit 자료(buffer 로 구운 그림)를 EditableImage 로 만든다.
-- 실패하면 오류를 내지 않고 nil 을 돌려준다. apply() 는 그때 단색으로 대신한다.
--
-- 쓸 수 있는 조건은 asset-studio/roblox-runtime/README.md 의 "EditableMesh / EditableImage 조건" 을 본다.
-- 요점: 게시된 게임에서는 "Allow Mesh / Image APIs" 설정을 켜야 하고, EditableImage 는 서버에서 클라이언트로
-- 복제되지 않는다(청록·자홍 체크무늬로 보인다). 그러니 클라이언트(LocalScript)에서 만든다.

local Engine = if script then require(script.Parent.Engine) else require("./Engine")
local Codec = if script then require(script.Parent.Codec) else require("./Codec")

local ImageKit = {}

ImageKit.MAX_SIZE = 1024 -- EditableImage 의 최대 크기 (creator-docs EditableImage.yaml)
ImageKit.lastError = nil :: string?

local decoded: { [any]: { width: number, height: number, pixels: buffer } } = setmetatable({}, { __mode = "k" }) :: any

-- 자료를 (너비, 높이, RGBA buffer) 로 푼다. 순수 계산이다. 같은 자료는 한 번만 푼다.
function ImageKit.decode(data): (number, number, buffer)
	local hit = decoded[data]
	if hit then
		return hit.width, hit.height, hit.pixels
	end
	if type(data) ~= "table" or data.format ~= "imagekit" or data.version ~= 1 then
		error("ImageKit: imagekit 자료가 아니다", 2)
	end
	local width, height, pixels = Codec.decodeImage(Codec.payload(data))
	if width ~= data.width or height ~= data.height then
		error("ImageKit: 머리말의 크기와 자료의 크기가 다르다", 2)
	end
	decoded[data] = { width = width, height = height, pixels = pixels }
	return width, height, pixels
end

-- 평균 색 (0~255 세 숫자). 텍스처를 못 쓸 때 대신 칠할 색이다.
function ImageKit.averageColor(data): (number, number, number)
	local _, _, pixels = ImageKit.decode(data)
	return Codec.averageColor(pixels)
end

-- EditableImage 를 만든다. 실패하면 nil (까닭은 ImageKit.lastError).
function ImageKit.create(data)
	local ok, result = pcall(function()
		local width, height, pixels = ImageKit.decode(data)
		if width > ImageKit.MAX_SIZE or height > ImageKit.MAX_SIZE then
			error(`그림이 너무 크다 ({width}x{height})`)
		end
		local service = Engine.AssetService
		if not service then
			error("AssetService 가 없다")
		end
		local size = Engine.Vector2.new(width, height)
		local image = service:CreateEditableImage({ Size = size })
		if not image then
			error("CreateEditableImage 가 nil 을 돌려줬다 (메모리 예산 초과)")
		end
		image:WritePixelsBuffer(Engine.Vector2.new(0, 0), size, pixels)
		return image
	end)
	if ok then
		return result
	end
	ImageKit.lastError = tostring(result)
	return nil
end

local CONTENT_PROPERTY = {
	MeshPart = "TextureContent",
	ImageLabel = "ImageContent",
	ImageButton = "ImageContent",
	Decal = "TextureContent",
	Texture = "TextureContent",
}

-- target 에 그림을 입힌다. 되면 true. 안 되면 단색으로 대신하고 false.
-- target: MeshPart, ImageLabel, ImageButton, Decal, Texture
-- fallback: { color = Color3?, material = Enum.Material? } — 안 주면 그림의 평균 색을 쓴다.
function ImageKit.apply(target, data, fallback): boolean
	local property = CONTENT_PROPERTY[target.ClassName]
	local image = if property then ImageKit.create(data) else nil
	if image then
		local ok, reason = pcall(function()
			target[property] = Engine.Content.fromObject(image)
		end)
		if ok then
			return true
		end
		ImageKit.lastError = tostring(reason)
		pcall(function()
			image:Destroy()
		end)
	end
	local color = fallback and fallback.color
	if not color then
		local okColor, r, g, b = pcall(ImageKit.averageColor, data)
		if okColor then
			color = Engine.Color3.fromRGB(r, g, b)
		end
	end
	pcall(function()
		if target.ClassName == "ImageLabel" or target.ClassName == "ImageButton" then
			if color then
				target.BackgroundColor3 = color
				target.BackgroundTransparency = 0
			end
		elseif target.ClassName == "MeshPart" then
			if color then
				target.Color = color
			end
			if fallback and fallback.material then
				target.Material = fallback.material
			end
		elseif color then
			target.Color3 = color
		end
	end)
	return false
end

return ImageKit
