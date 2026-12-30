--!strict
-- 스티커 그림을 화면 틀(Frame)로 그린다. 자료 형식은 tools/STICKER_FORMAT.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local StickerBook = require(Shared:WaitForChild("StickerBook"))
local Theme = require(Shared:WaitForChild("Theme"))

local StickerArt = {}

local GREY = Color3.fromRGB(196, 190, 176)

-- parent 를 가득 채우는 그림을 만든다. found 가 false 면 회색 그림자만 그린다.
function StickerArt.draw(parent: GuiObject, index: number, found: boolean): Frame
	local art = StickerBook.get(index)
	local holder = Instance.new("Frame")
	holder.Name = "Art"
	holder.BackgroundColor3 = Theme.Ui.panelLight
	holder.BorderSizePixel = 0
	holder.ClipsDescendants = true
	holder.Size = UDim2.fromScale(1, 1)
	local count = math.min(#art.rects, StickerBook.MAX_RECTS)
	for number = 1, count do
		local rect = art.rects[number]
		local cell = Instance.new("Frame")
		cell.BorderSizePixel = 0
		cell.BackgroundColor3 = if found then Color3.fromRGB(rect[5], rect[6], rect[7]) else GREY
		cell.Position = UDim2.fromScale(rect[1] / art.w, rect[2] / art.h)
		-- 칸 사이에 실금이 보이지 않게 아주 조금 겹친다.
		cell.Size = UDim2.new(rect[3] / art.w, 1, rect[4] / art.h, 1)
		cell.ZIndex = number
		cell.Parent = holder
	end
	holder.Parent = parent
	return holder
end

return StickerArt
