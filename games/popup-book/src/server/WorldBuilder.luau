--!strict
-- 책상과 책(표지, 쪽 종이)을 만든다. 쪽 위의 종이 조각은 화면 쪽(PageView)이 쪽 자료로 만든다.
-- 좌표: 쪽의 윗면이 y = 0, 쪽의 가운데가 원점.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Pages = require(Shared:WaitForChild("Pages"))
local PieceFactory = require(Shared:WaitForChild("PieceFactory"))
local PieceInfo = require(Shared:WaitForChild("PieceInfo"))

local WorldBuilder = {}

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- 딛는 상자. visible 이 거짓이면 보이지 않는다(겉모습은 조각이 맡는다).
local function floor(name: string, size: Vector3, center: Vector3, color: Color3, visible: boolean, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = CFrame.new(center)
	part.Anchored = true
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Transparency = if visible then 0 else 1
	part.Parent = parent
	return part
end

local function scenery(name: string, cf: CFrame, parent: Instance)
	local model = PieceFactory.build(name)
	model:PivotTo(cf)
	model.Parent = parent
end

function WorldBuilder.build()
	local folder = Instance.new("Folder")
	folder.Name = "BookWorld"

	local page = Config.Page
	local margin = page.coverMargin
	local sheet = PieceInfo.get("PageSheet")
	local cover = PieceInfo.get("BookCover")
	local desk = PieceInfo.get("Desk")

	-- 조각 자료가 있으면 겉모습은 조각으로, 없으면 딛는 상자를 그대로 보여 준다.
	local sheetArt = not PieceFactory.isStandIn("PageSheet")
	local coverArt = not PieceFactory.isStandIn("BookCover")
	local deskArt = not PieceFactory.isStandIn("Desk")

	floor("PageFloor", Vector3.new(page.width, 1, page.depth), Vector3.new(0, -0.5, 0), rgb(sheet.color), not sheetArt, folder)
	floor(
		"CoverFloor",
		Vector3.new(page.width + margin * 2, cover.size[2], page.depth + margin * 2),
		Vector3.new(0, -1 - cover.size[2] / 2, 0),
		rgb(cover.color),
		not coverArt,
		folder
	)
	local deskTop = -1 - cover.size[2]
	floor(
		"DeskFloor",
		Vector3.new(desk.size[1], desk.size[2], desk.size[3]),
		Vector3.new(0, deskTop - desk.size[2] / 2, 0),
		rgb(desk.color),
		not deskArt,
		folder
	)

	if sheetArt then
		scenery("PageSheet", CFrame.new(0, -sheet.size[2], 0), folder)
	end
	if coverArt then
		scenery("BookCover", CFrame.new(0, deskTop, 0), folder)
	end
	if deskArt then
		scenery("Desk", CFrame.new(0, deskTop - desk.size[2], 0), folder)
	end
	scenery("DeskLamp", CFrame.new(-150, deskTop, -105) * CFrame.Angles(0, math.rad(35), 0), folder)

	-- 처음 나타나는 자리(1쪽의 시작점). 그 뒤에는 서버가 지금 쪽의 시작점으로 옮긴다.
	local first = Pages.list[1]
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Size = Vector3.new(8, 0.2, 8)
	spawn.CFrame = CFrame.new(first.start[1], 0.1, first.start[2])
	spawn.Anchored = true
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.CanTouch = false
	spawn.CanQuery = false
	spawn.Neutral = true
	spawn.Duration = 0 -- 0 이 아니면 태어날 때마다 보호막(ForceField)이 이 시간만큼 붙는다(기본 10초)
	spawn.Parent = folder

	folder.Parent = Workspace

	Lighting.ClockTime = 14
	Lighting.Brightness = 2.2
	Lighting.GeographicLatitude = 35
	Lighting.Ambient = Color3.fromRGB(110, 104, 96)
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 146, 140)
	Lighting.GlobalShadows = true

	Players.RespawnTime = 2
end

return WorldBuilder
