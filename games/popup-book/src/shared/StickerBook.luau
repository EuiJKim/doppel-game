--!strict
-- 스티커 그림 자료를 번호(1~15)로 찾아 준다. 형식은 tools/STICKER_FORMAT.md.
-- 자료가 없거나 틀린 칸은 기본 별 그림으로 대신한다.

local Config = require(script.Parent:WaitForChild("Config"))

local StickerBook = {}

export type Art = {
	name: string,
	title: string,
	page: number,
	w: number,
	h: number,
	rects: { { number } },
	default: boolean?,
}

StickerBook.MAX_RECTS = 400
StickerBook.RECOMMENDED_RECTS = 120

local STAR: Art = {
	name = "Star",
	title = "별",
	page = 0,
	w = 12,
	h = 12,
	default = true,
	rects = {
		{ 5, 0, 2, 3, 240, 185, 60 },
		{ 4, 3, 4, 2, 240, 185, 60 },
		{ 0, 4, 12, 2, 240, 185, 60 },
		{ 1, 6, 10, 1, 240, 185, 60 },
		{ 2, 7, 8, 2, 240, 185, 60 },
		{ 2, 9, 3, 2, 240, 185, 60 },
		{ 7, 9, 3, 2, 240, 185, 60 },
		{ 1, 11, 2, 1, 240, 185, 60 },
		{ 9, 11, 2, 1, 240, 185, 60 },
		{ 5, 5, 2, 2, 252, 248, 240 },
	},
}

-- 형식이 맞는지 본다. 틀리면 까닭을 돌려준다.
function StickerBook.validate(data: any): (boolean, string?)
	if type(data) ~= "table" then
		return false, "표가 아니다"
	end
	if type(data.name) ~= "string" or type(data.title) ~= "string" then
		return false, "name, title 이 없다"
	end
	if type(data.page) ~= "number" or data.page < 1 or data.page > Config.PAGES or data.page % 1 ~= 0 then
		return false, "page 가 1~" .. Config.PAGES .. " 이 아니다"
	end
	for _, key in { "w", "h" } do
		local value = data[key]
		if type(value) ~= "number" or value < 4 or value > 32 or value % 1 ~= 0 then
			return false, key .. " 가 4~32 의 정수가 아니다"
		end
	end
	if type(data.rects) ~= "table" or #data.rects == 0 then
		return false, "rects 가 비었다"
	end
	for index, rect in data.rects do
		if type(rect) ~= "table" or #rect ~= 7 then
			return false, "rects[" .. index .. "] 의 숫자가 7개가 아니다"
		end
		for _, value in rect do
			if type(value) ~= "number" then
				return false, "rects[" .. index .. "] 에 숫자가 아닌 것이 있다"
			end
		end
		if rect[1] < 0 or rect[2] < 0 or rect[3] < 1 or rect[4] < 1 or rect[1] + rect[3] > data.w or rect[2] + rect[4] > data.h then
			return false, "rects[" .. index .. "] 가 격자를 벗어난다"
		end
		for channel = 5, 7 do
			if rect[channel] < 0 or rect[channel] > 255 then
				return false, "rects[" .. index .. "] 의 색이 0~255 가 아니다"
			end
		end
	end
	return true, nil
end

local loaded: { [number]: Art }? = nil
local problems: { string } = {}

local function load(): { [number]: Art }
	local result: { [number]: Art } = {}
	table.clear(problems)
	local folder = script.Parent:FindFirstChild("Stickers")
	if not folder then
		return result
	end
	local byPage: { [number]: { Art } } = {}
	for _, module in folder:GetChildren() do
		if module:IsA("ModuleScript") then
			local ok, data = pcall(require, module)
			local valid, why = false, "읽지 못했다" :: string?
			if ok then
				valid, why = StickerBook.validate(data)
			end
			if valid then
				local list = byPage[data.page]
				if not list then
					list = {}
					byPage[data.page] = list
				end
				table.insert(list, data)
			else
				table.insert(problems, module.Name .. ": " .. tostring(why))
			end
		end
	end
	for page, list in byPage do
		table.sort(list, function(a, b)
			return a.name < b.name
		end)
		for slot, art in list do
			if slot <= Config.STICKERS_PER_PAGE then
				result[(page - 1) * Config.STICKERS_PER_PAGE + slot] = art
			else
				table.insert(problems, art.name .. ": " .. page .. "쪽에 스티커가 너무 많다")
			end
		end
	end
	return result
end

-- 번호(1~15)의 그림. 없으면 기본 별.
function StickerBook.get(index: number): Art
	local all: { [number]: Art } = loaded or load()
	loaded = all
	return all[index] or STAR
end

function StickerBook.title(index: number): string
	local art = StickerBook.get(index)
	return if art.default then "스티커 " .. index else art.title
end

function StickerBook.problems(): { string }
	StickerBook.get(1)
	return problems
end

function StickerBook.star(): Art
	return STAR
end

return StickerBook
