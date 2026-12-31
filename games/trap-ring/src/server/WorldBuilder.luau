--!strict
-- 움직이지 않는 길을 만든다: 칸의 바닥과 안전 발판, 끝을 도는 발판, 문, 들어오는 길, 기다리는 발판.
-- 함정과 항아리, 옆길은 화면마다 따로 만든다(src/client/TrapView).

local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Track = require(Shared:WaitForChild("Track"))

local WorldBuilder = {}

local THICK = 2

local function color(rgb: { number }): Color3
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function slab(parent: Instance, name: string, cf: CFrame, size: Vector3, rgb: { number }): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cf
	part.Color = color(rgb)
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- 칸 좌표의 상자(x0..x1, z0..z1)를 월드에 놓는다. 윗면이 길 윗면에서 top 만큼 위.
local function cellBox(parent: Instance, name: string, cell: number, x0: number, x1: number, z0: number, z1: number, rgb: { number }): Part
	local wx, wz = Track.toWorld(cell, (x0 + x1) / 2, (z0 + z1) / 2)
	local size = Vector3.new(x1 - x0, THICK, z1 - z0)
	return slab(parent, name, CFrame.new(wx, Config.TOP_Y - THICK / 2, wz), size, rgb)
end

function WorldBuilder.build(): Folder
	local world = Instance.new("Folder")
	world.Name = "RingWorld"

	local half = Config.LANE_HALF
	local doorSpan = Config.DOOR_W * 1.5
	for cell = 0, Config.CELLS - 1 do
		local gate = cell % Config.SIDE_CELLS == 0
		local startHalf = if gate then doorSpan else half
		cellBox(world, "PadA" .. cell, cell, 0, Config.PAD, -startHalf, startHalf, Config.COLOR_SAFE)
		cellBox(world, "Zone" .. cell, cell, Config.PAD, Config.CELL_LEN - Config.PAD, -half, half, Config.COLOR_LANE)
		cellBox(world, "PadB" .. cell, cell, Config.CELL_LEN - Config.PAD, Config.CELL_LEN, -half, half, Config.COLOR_SAFE)
		if gate then
			-- 문 셋의 틀(기둥 넷과 들보). 문에 걸리는 함정 이름은 화면마다 다르게 붙인다.
			for post = 0, 3 do
				local z = -doorSpan + post * Config.DOOR_W
				local wx, wz = Track.toWorld(cell, 0.5, z)
				slab(world, "GatePost", CFrame.new(wx, Config.TOP_Y + 5, wz), Vector3.new(0.8, 10, 0.8), { 60, 62, 70 })
			end
			local wx, wz = Track.toWorld(cell, 0.5, 0)
			slab(world, "GateBeam" .. cell, CFrame.new(wx, Config.TOP_Y + 10.5, wz), Vector3.new(1, 1, doorSpan * 2 + 0.8), { 60, 62, 70 })
			-- 들어오는 길
			cellBox(world, "Runway" .. cell, cell, -Config.RUNWAY, -14, -doorSpan, doorSpan, { 120, 124, 136 })
		end
	end
	-- 끝을 도는 발판(양쪽)
	for _, sign in { 1, -1 } do
		local x0 = Track.HALF
		local span = Config.LANE_Z + doorSpan
		slab(
			world,
			if sign > 0 then "TurnEast" else "TurnWest",
			CFrame.new(sign * (x0 + 7), Config.TOP_Y - THICK / 2, 0),
			Vector3.new(14, THICK, span * 2),
			{ 120, 124, 136 }
		)
	end
	-- 기다리는 발판(처음 생기는 곳, 구경하는 곳). 고리의 가운데 위.
	local wait = slab(world, "WaitPad", CFrame.new(0, Config.TOP_Y + Config.WAIT_Y - 1, 0), Vector3.new(28, 1, 14), { 200, 200, 210 })
	wait.Transparency = 0.3
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.CFrame = CFrame.new(0, Config.TOP_Y + Config.WAIT_Y, 0)
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Parent = world

	world.Parent = Workspace
	return world
end

return WorldBuilder
