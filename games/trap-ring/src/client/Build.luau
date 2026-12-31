--!strict
-- 화면 쪽에서 만드는 파트의 공통 도구. 여기서 만든 것은 서버에 없다(이 화면에만 있다).

local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Track = require(Shared:WaitForChild("Track"))

local Build = {}

local root: Folder? = nil

function Build.root(): Folder
	local existing = root
	if existing and existing.Parent then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "RingLocal"
	folder.Parent = Workspace
	root = folder
	return folder
end

function Build.folder(name: string): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = Build.root()
	return folder
end

function Build.color(rgb: { number }): Color3
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

function Build.seatColor(seat: number): Color3
	return Build.color(Config.SEAT_COLORS[(seat - 1) % #Config.SEAT_COLORS + 1])
end

-- 칸의 기준 CFrame: 칸 시작의 가운데, 길 윗면. +X 가 달리는 방향, +Z 가 오른쪽.
function Build.cellFrame(cell: number): CFrame
	local wx, wz = Track.toWorld(cell, 0, 0)
	return CFrame.new(wx, Config.TOP_Y, wz) * CFrame.Angles(0, if Track.dir(cell) > 0 then 0 else math.pi, 0)
end

-- 고정된 파트. 기본은 부딪히지 않는다(맞음은 위치 계산으로 판정한다).
function Build.part(parent: Instance, name: string, size: Vector3, color: Color3, collide: boolean?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = collide == true
	part.CanTouch = false
	part.CanQuery = collide == true
	part.CastShadow = false
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- 글자 팻말(늘 카메라를 본다). pixels 를 주면 거리에 상관없이 그 크기(화면 픽셀)로 보인다.
function Build.sign(parent: Instance, text: string, color: Color3, studs: Vector2, pixels: Vector2?): (BillboardGui, TextLabel)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Sign"
	gui.Size = if pixels then UDim2.fromOffset(pixels.X, pixels.Y) else UDim2.fromScale(studs.X, studs.Y)
	gui.LightInfluence = 0
	gui.MaxDistance = 400
	gui.Parent = parent
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = color
	label.TextScaled = true
	label.Font = Enum.Font.GothamBlack
	label.TextStrokeTransparency = 0
	label.TextStrokeColor3 = Color3.fromRGB(20, 20, 26)
	label.Parent = gui
	return gui, label
end

return Build
