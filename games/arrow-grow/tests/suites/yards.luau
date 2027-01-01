-- 6~10번 성의 앞마당과 길 남쪽 풀밭: 파트 수, 문과 쏘는 선과 걸음을 막지 않는지, 8번 성의 색

local Check = require("../harness/Check")
local Sim = require("../harness/Sim")

local test = Check.test
local Vector3 = Sim.R.Vector3

Check.group("앞마당과 풀밭")

local function setup()
	local sim = Sim.new({})
	sim:startServer({ store = Sim.newStore("ok") })
	local client = sim:addClient({})
	sim:runUntil(function()
		return client:state() ~= nil
	end, 20)
	local world = client.world.dm:GetService("Workspace").ArrowWorld
	return {
		world = world,
		Config = client:require("ReplicatedStorage.Shared.Config"),
		Layout = client:require("ReplicatedStorage.Shared.Layout"),
		Theme = client:require("ReplicatedStorage.Shared.Theme"),
	}
end

local function partsOf(root)
	local found = {}
	for _, item in root:GetDescendants() do
		if item:IsA("BasePart") then
			table.insert(found, item)
		end
	end
	return found
end

-- 돌려 놓은 파트까지 감싸는 상자의 반 크기
local function reach(part)
	local cf, size = part.CFrame, part.Size
	local a, b, c = cf.RightVector, cf.UpVector, cf.LookVector
	return Vector3.new(
		(math.abs(a.X) * size.X + math.abs(b.X) * size.Y + math.abs(c.X) * size.Z) / 2,
		(math.abs(a.Y) * size.X + math.abs(b.Y) * size.Y + math.abs(c.Y) * size.Z) / 2,
		(math.abs(a.Z) * size.X + math.abs(b.Z) * size.Y + math.abs(c.Z) * size.Z) / 2
	)
end

test("앞마당: 더한 파트는 150 안, 세계 전체는 2,050 안", function(t)
	local s = setup()
	local mine, all = #partsOf(s.world.Yards), #partsOf(s.world)
	t.between(mine, 100, 150, "앞마당 파트")
	t.ok(all <= 2050, "세계 파트 " .. all)
	for index = 6, 10 do
		t.ok(#partsOf(s.world.Yards["Yard" .. index]) >= 18, index .. "번 앞마당")
	end
	print("        앞마당 " .. mine .. ", 세계 " .. all)
end)

test("앞마당: 걸음도 화살도 막지 않는다", function(t)
	local s = setup()
	for _, part in partsOf(s.world.Yards) do
		t.ok(part.Anchored and not part.CanCollide and not part.CanQuery and not part.CanTouch, part.Name)
	end
end)

test("앞마당: 문 앞 가운데는 비고, 앞쪽은 낮다", function(t)
	local s = setup()
	for index = 6, 10 do
		local x, half = s.Layout.stageX(index), s.Config.Stages[index].gateW / 2
		for _, part in partsOf(s.world.Yards["Yard" .. index]) do
			local at, far = part.CFrame.Position, reach(part)
			local name = index .. "번 " .. part.Name
			t.ok(math.abs(at.X - x) - far.X > half + 2, name .. " 이 문 앞에 있다")
			t.ok(at.Z + far.Z < s.Layout.PLAZA_Z, name .. " 이 길로 나온다")
			t.ok(at.Z - far.Z > s.Layout.WALL_Z, name .. " 이 성벽에 묻힌다")
			t.ok(at.Y + far.Y < (if at.Z > -12 then 12 else 24), name .. " 이 너무 높다")
		end
	end
	for _, part in partsOf(s.world.Yards.Meadows) do
		t.ok(part.CFrame.Position.Z - reach(part).Z > s.Layout.ROAD_Z + s.Layout.ROAD_WIDTH / 2, "길을 덮는다: " .. part.Name)
	end
end)

test("앞마당: 길에서 문과 보스를 겨누는 선에 아무것도 걸리지 않는다", function(t)
	local s = setup()
	for index = 6, 10 do
		local def, x = s.Config.Stages[index], s.Layout.stageX(index)
		local parts = partsOf(s.world.Yards["Yard" .. index])
		for _, fromX in { -20, 0, 20 } do
			local from = Vector3.new(x + fromX, 10, s.Layout.ROAD_Z + 12)
			for _, toX in { -def.gateW / 2, 0, def.gateW / 2 } do
				for _, toY in { 3, def.gateH / 2, def.gateH } do
					local way = Vector3.new(x + toX, toY, s.Layout.WALL_Z) - from
					for n = 0, 60 do
						local at = from + way * (n / 60)
						for _, part in parts do
							local off, far = at - part.CFrame.Position, reach(part)
							if math.abs(off.X) < far.X and math.abs(off.Y) < far.Y and math.abs(off.Z) < far.Z then
								t.fail(index .. "번 쏘는 선을 가린다: " .. part.Name)
							end
						end
					end
				end
			end
		end
	end
end)

test("8번 성: 벽은 하얗지 않고 지붕과 벽과 안개가 서로 다르다", function(t)
	local s = setup()
	local look, sky = s.Theme.Stages[8], s.Theme.skyLook(8)
	local function light(c)
		return c.R * 0.3 + c.G * 0.59 + c.B * 0.11
	end
	t.ok(light(look.wall) < light(sky.haze) - 0.08, "벽이 하늘보다 어둡다")
	t.ok(light(look.dark) < light(look.wall) - 0.3, "문틀과 벽")
	t.ok(look.roof.R > look.wall.R + 0.2 and look.roof.B < look.wall.B - 0.2, "따뜻한 지붕과 차가운 벽")
end)
