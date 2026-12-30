--!strict
-- 색 사각형 모자이크("mosaic" 1판) 그림을 Frame 묶음으로 그린다. 그림 올리기(심사)가 필요 없다.
--   - 그림 자료는 Shared/Sprites/<이름>.luau. 없거나 깨졌으면 색 상자(대역)로 그린다.
--   - 한 번 만든 묶음은 틀로 두고 복제한다(같은 그림을 다시 조립하지 않는다).
--   - 움직이는 것은 묶음의 Position 만 옮긴다. 프레임 바꿈은 두 묶음의 Visible 만 바꾼다.
--   - 사각형 수의 한도(maxRects)를 주면 큰 사각형부터 그만큼만 그린다(작은 점은 빠진다).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Theme = require(Shared:WaitForChild("Theme"))

local MosaicView = {}

export type Sprite = {
	format: string,
	version: number,
	name: string,
	w: number,
	h: number,
	palette: { { number } },
	frames: { { number } },
	fps: number?,
}

local sprites: { [string]: Sprite | false } = {}
local templates: { [string]: Frame } = {}
local standIns: { [string]: boolean } = {}

-- 그림 자료가 올바른 모양인가.
function MosaicView.valid(data: any): boolean
	if type(data) ~= "table" or data.format ~= "mosaic" or data.version ~= 1 then
		return false
	end
	if type(data.w) ~= "number" or type(data.h) ~= "number" or data.w < 1 or data.h < 1 or data.w > 128 or data.h > 128 then
		return false
	end
	if type(data.palette) ~= "table" or type(data.frames) ~= "table" or #data.frames < 1 then
		return false
	end
	for _, frame in data.frames do
		if type(frame) ~= "table" or #frame % 5 ~= 0 then
			return false
		end
		for index = 5, #frame, 5 do
			if not data.palette[frame[index]] then
				return false
			end
		end
	end
	return true
end

-- 시험이나 도구가 그림을 직접 넣는다(같은 이름의 자료보다 앞선다). nil 을 주면 지운다.
function MosaicView.register(name: string, data: any)
	if data ~= nil and MosaicView.valid(data) then
		sprites[name] = data
	else
		sprites[name] = nil
	end
	for key in templates do
		if string.sub(key, 1, #name + 1) == name .. "|" then
			templates[key]:Destroy()
			templates[key] = nil
		end
	end
	standIns[name] = nil
end

function MosaicView.sprite(name: string): Sprite?
	local cached = sprites[name]
	if cached then
		return cached :: Sprite
	elseif cached == false then
		return nil
	end
	local result: Sprite | false = false
	if not Config.FORCE_STAND_IN then
		local folder = Shared:FindFirstChild("Sprites")
		local module = folder and folder:FindFirstChild(name)
		if module and module:IsA("ModuleScript") then
			local ok, data = pcall(require, module)
			if ok and MosaicView.valid(data) then
				result = data
			end
		end
	end
	sprites[name] = result
	return result or nil
end

-- 그림의 크기(그림 칸 단위)와 프레임 수. 자료가 없으면 fallback 크기와 1.
function MosaicView.size(name: string, fallbackW: number?, fallbackH: number?): (number, number, number)
	local sprite = MosaicView.sprite(name)
	if sprite then
		return sprite.w, sprite.h, #sprite.frames
	end
	return fallbackW or 16, fallbackH or 16, 1
end

-- 그림에서 가장 넓은 사각형의 색(바닥처럼 한 색 판으로 대신 그릴 때 쓴다). 자료가 없으면 fallback.
function MosaicView.mainColor(name: string, fallback: Color3): Color3
	local sprite = MosaicView.sprite(name)
	if not sprite then
		return fallback
	end
	local frame = sprite.frames[1]
	local best, bestArea = 0, 0
	for at = 1, #frame, 5 do
		local area = frame[at + 2] * frame[at + 3]
		if area > bestArea then
			best, bestArea = frame[at + 4], area
		end
	end
	local c = sprite.palette[best]
	if not c then
		return fallback
	end
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function standInColor(name: string): Color3
	for prefix, color in Theme.StandIn :: { [string]: Color3 } do
		if string.sub(name, 1, #prefix) == prefix then
			return color
		end
	end
	return Theme.StandIn.other
end

local function rectFrame(x: number, y: number, w: number, h: number, color: Color3, px: number, parent: Instance)
	local rect = Instance.new("Frame")
	rect.BorderSizePixel = 0
	rect.BackgroundColor3 = color
	rect.Position = UDim2.fromOffset(x * px, y * px)
	rect.Size = UDim2.fromOffset(w * px, h * px)
	rect.Parent = parent
end

-- 한 프레임의 사각형을 parent 에 그린다. 그린 수를 돌려준다.
local function drawFrame(sprite: Sprite, index: number, px: number, maxRects: number?, parent: Instance): number
	local frame = sprite.frames[index]
	local total = #frame // 5
	local order: { number } = table.create(total)
	for i = 1, total do
		order[i] = i
	end
	if maxRects and total > maxRects then
		-- 큰 사각형부터 남긴다. 그린 순서(겹침)는 원래대로 둔다.
		table.sort(order, function(a, b)
			local areaA = frame[a * 5 - 2] * frame[a * 5 - 1]
			local areaB = frame[b * 5 - 2] * frame[b * 5 - 1]
			if areaA ~= areaB then
				return areaA > areaB
			end
			return a < b
		end)
		for i = total, maxRects + 1, -1 do
			order[i] = nil
		end
		table.sort(order)
	end
	local colors: { [number]: Color3 } = {}
	for _, i in order do
		local at = i * 5 - 4
		local c = frame[at + 4]
		local color = colors[c]
		if not color then
			local rgb = sprite.palette[c]
			color = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
			colors[c] = color
		end
		rectFrame(frame[at], frame[at + 1], frame[at + 2], frame[at + 3], color, px, parent)
	end
	return #order
end

export type Options = {
	px: number?, -- 그림 한 칸의 화면 픽셀 수(기본 1)
	maxRects: number?, -- 한 프레임에 그릴 사각형의 한도
	frames: boolean?, -- 참이면 모든 프레임을 "F1", "F2" … 묶음으로 만든다(setFrame 으로 바꾼다)
	frame: number?, -- 한 프레임만 그릴 때 그 번호(기본 1)
	w: number?, -- 자료가 없을 때의 크기(그림 칸)
	h: number?,
}

local function buildTemplate(name: string, options: Options): Frame
	local px = options.px or 1
	local sprite = MosaicView.sprite(name)
	local bundle = Instance.new("Frame")
	bundle.Name = name
	bundle.BackgroundTransparency = 1
	bundle.BorderSizePixel = 0
	if not sprite then
		-- 대역: 테두리가 있는 색 상자.
		standIns[name] = true
		local w, h = options.w or 16, options.h or 16
		bundle.Size = UDim2.fromOffset(w * px, h * px)
		local color = standInColor(name)
		rectFrame(1, 1, w - 2, h - 2, color:Lerp(Color3.new(0, 0, 0), 0.45), px, bundle)
		rectFrame(2, 2, math.max(1, w - 4), math.max(1, h - 4), color, px, bundle)
		bundle:SetAttribute("StandIn", true)
		return bundle
	end
	bundle.Size = UDim2.fromOffset(sprite.w * px, sprite.h * px)
	if options.frames and #sprite.frames > 1 then
		for index = 1, #sprite.frames do
			local sub = Instance.new("Frame")
			sub.Name = "F" .. index
			sub.BackgroundTransparency = 1
			sub.BorderSizePixel = 0
			sub.Size = UDim2.fromScale(1, 1)
			sub.Visible = index == 1
			drawFrame(sprite, index, px, options.maxRects, sub)
			sub.Parent = bundle
		end
		bundle:SetAttribute("Frames", #sprite.frames)
	else
		drawFrame(sprite, math.clamp(options.frame or 1, 1, #sprite.frames), px, options.maxRects, bundle)
	end
	return bundle
end

-- 그림 묶음을 하나 만든다(틀을 복제한다). 부모는 부르는 쪽이 정한다.
function MosaicView.create(name: string, options: Options?): Frame
	local o: Options = options or {}
	local key = string.format(
		"%s|%d|%d|%s|%d|%d|%d",
		name,
		o.px or 1,
		o.maxRects or 0,
		tostring(o.frames == true),
		o.frame or 1,
		o.w or 0,
		o.h or 0
	)
	local template = templates[key]
	if not template then
		template = buildTemplate(name, o)
		templates[key] = template
	end
	return template:Clone()
end

-- frames 로 만든 묶음의 보이는 프레임을 바꾼다.
function MosaicView.setFrame(bundle: Frame, index: number)
	local count = bundle:GetAttribute("Frames")
	if type(count) ~= "number" then
		return
	end
	local show = (index - 1) % count + 1
	for i = 1, count do
		local sub = bundle:FindFirstChild("F" .. i)
		if sub and sub:IsA("Frame") then
			sub.Visible = i == show
		end
	end
end

-- 대역으로 그려진 그림 이름들.
function MosaicView.standIns(): { string }
	local names = {}
	for name in standIns do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

return MosaicView
