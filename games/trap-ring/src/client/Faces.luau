--!strict
-- 얼굴 딱지. 사람은 아바타 얼굴 섬네일, 로봇은 자리 색의 원에 이름 첫 글자.

local Players = game:GetService("Players")

local Build = require(script.Parent:WaitForChild("Build"))

local Faces = {}

local cache: { [number]: string } = {}
local waiting: { [number]: { ImageLabel } } = {}

local function load(userId: number, image: ImageLabel)
	local known = cache[userId]
	if known then
		image.Image = known
		return
	end
	local list = waiting[userId]
	if list then
		table.insert(list, image)
		return
	end
	waiting[userId] = { image }
	task.spawn(function()
		local content: string? = nil
		pcall(function()
			content = Players:GetUserThumbnailAsync(userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
		end)
		if content then
			cache[userId] = content
			for _, item in waiting[userId] do
				if item.Parent then
					item.Image = content
				end
			end
		end
		waiting[userId] = nil
	end)
end

-- 둥근 딱지 하나를 만든다(크기와 자리는 부르는 쪽이 정한다).
function Faces.badge(parent: Instance, seat: { id: number, name: string, bot: boolean, userId: number }): Frame
	local frame = Instance.new("Frame")
	frame.Name = "Face"
	frame.BackgroundColor3 = Build.seatColor(seat.id)
	frame.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = Color3.fromRGB(20, 20, 26)
	stroke.Parent = frame
	local letter = Instance.new("TextLabel")
	letter.Name = "Letter"
	letter.Size = UDim2.fromScale(1, 1)
	letter.BackgroundTransparency = 1
	local second = utf8.offset(seat.name, 2)
	letter.Text = if seat.bot then "봇" elseif second then string.sub(seat.name, 1, second - 1) else seat.name
	letter.TextScaled = true
	letter.Font = Enum.Font.GothamBlack
	letter.TextColor3 = Color3.fromRGB(20, 20, 26)
	letter.Parent = frame
	if not seat.bot and seat.userId > 0 then
		local image = Instance.new("ImageLabel")
		image.Name = "Photo"
		image.Size = UDim2.fromScale(1, 1)
		image.BackgroundTransparency = 1
		image.Parent = frame
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.5, 0)
		round.Parent = image
		load(seat.userId, image)
	end
	frame.Parent = parent
	return frame
end

return Faces
