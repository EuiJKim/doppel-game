-- 함께 잡는 거인의 그림 시험: 일어서고, 층이 벗겨지고, 무너지고, 걸어 나간다.
-- 서버 규칙은 아직 없다. 상태를 꾸며 넣고 그리는 쪽만 본다.

local Check = require("../harness/Check")
local Sim = require("../harness/Sim")

local R = Sim.R
local Vector3 = R.Vector3
local test = Check.test

Check.group("그림: 함께 잡는 거인")

local function now(s)
	return 1798500000 + s.sim.engine.sched.now
end

-- 거인의 섬(at 을 주면 그 성 앞)에 선다.
local function setup(t, touch, at, calm)
	local sim = t.sim()
	local server = sim.engine:createWorld("server", sim.placeBytes)
	sim.server = server
	local client = sim:addClient({ scripts = false, position = Vector3.new(0, 3, 0), touch = touch })
	local s = { sim = sim, client = client, server = server }
	for _, name in { "ArrowFx", "ClientState", "DebrisPool", "GiantView" } do
		s[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	for _, name in { "Config", "Layout", "Theme" } do
		s[name] = client:require("ReplicatedStorage.Shared." .. name)
	end
	s.workspace = client.world.dm:GetService("Workspace")
	local x, z
	if at then
		x, z = s.Layout.startPoint(at)
	else
		x, z = s.Layout.giantStart(1)
	end
	client:moveTo(x, z)
	s.workspace.CurrentCamera.CFrame = R.CFrame.lookAt(Vector3.new(x, 2, z + 12), Vector3.new(x, 40, z - 100))
	s.ClientState.setCalm(calm == true)
	s.ArrowFx.start()
	s.GiantView.start()
	client.world.running = true
	s.told = {}
	s.GiantView.broke:Connect(function(kind, _point, count)
		s.told[kind] = (s.told[kind] or 0) + 1
		if kind == "layer" then
			s.newest = count
		end
	end)
	s.limit = if touch then s.GiantView.LIMITS.touch else s.GiantView.LIMITS.desktop
	s.most = { body = 0, fly = 0, bolts = 0, rain = 0 }
	return s
end

local function giant(s, extra)
	local out = { id = 1, startsAt = now(s) - 20, folks = 20, gone = 0, storm = false, result = "fight", resultAt = 0 }
	for key, value in extra or {} do
		out[key] = value
	end
	s.giant = out
	s.GiantView.set(out)
end

local function change(s, extra)
	local next = table.clone(s.giant)
	for key, value in extra do
		next[key] = value
	end
	s.giant = next
	s.GiantView.set(next)
end

-- 시간을 보내면서 가장 많이 그린 수를 적는다.
local function watch(s, seconds, each)
	for _ = 1, math.ceil(seconds * 10) do
		if each then
			each()
		end
		s.sim:run(0.1)
		local stats = s.GiantView.stats()
		for key, value in s.most do
			s.most[key] = math.max(value, stats[key])
		end
	end
end

local function visible(s)
	local count = 0
	for _, item in s.GiantView.folder():GetChildren() do
		if item.Position.Y > -55 and item.Transparency < 1 then
			count += 1
		end
	end
	return count
end

local function named(s, name)
	local list = {}
	for _, item in s.GiantView.folder():GetChildren() do
		if item.Name == name and item.Position.Y > -55 then
			table.insert(list, item)
		end
	end
	return list
end

test("섬은 다른 섬과 겹치지 않고, 스무 자리 모두에서 화살이 닿고, 거인은 보스의 세 배다", function(t)
	local s = setup(t)
	local L = s.Layout
	local area = L.Giant
	for place, other in L.Fields do
		t.ok(area.maxX < other.minX - 50 or area.minX > other.maxX + 50, place .. " 섬과 떨어져 있다")
	end
	t.ok(area.maxX < L.ISLAND_MIN_X, "성의 섬과 떨어져 있다")
	local box = L.giantBox()
	for index = 1, 40 do
		local x, z = L.giantStart(index)
		t.ok(
			L.inGiant(x, z) and z > area.frontZ + 4 and z < area.maxZ - 4 and math.abs(x - area.x) < 70,
			index .. "번째 자리는 마당 안"
		)
		local away = Vector3.new(box.minX - x, 110, box.maxZ - z).Magnitude
		t.ok(away < s.Config.Combat.range, "화살이 닿는다 " .. away)
		for other = 1, index - 1 do
			local ox, oz = L.giantStart(other)
			t.ok(math.abs(ox - x) + math.abs(oz - z) > 4, "자리가 겹치지 않는다")
			-- 뒤쪽 카메라와 나 사이에 남이 서지 않는다
			t.ok(math.abs(ox - x) > 3 or oz < z or oz > z + 14, index .. "번의 카메라 앞이 비어 있다")
		end
	end
	for _, def in s.Config.Stages do
		t.ok(area.height >= def.bossH * 3, "보스의 세 배")
	end
	-- 시작 화면에 머리 꼭대기(뿔 빼고)까지 들어온다
	local _, z = L.giantStart(1)
	local pitch = L.giantPitch()
	local y, far = L.startCamera(z, pitch)
	t.ok(y > 0.5, "카메라가 땅에 묻히지 않는다 " .. y)
	local top = math.atan((area.height + 8 - y) / (far - area.targetZ)) - pitch
	t.ok(math.deg(top) < L.CAMERA_FOV / 2 - 2, "머리가 화면 안: " .. math.deg(top))
end)

test("거인의 섬: 세워지고, 파트 수가 적고, 거인의 몸 자리는 비어 있다", function(t)
	local s = setup(t)
	s.sim.engine:requirePath(s.server, "ServerScriptService.Server.GiantWorld").build(s.server.dm:GetService("Workspace"))
	local island = s.server.dm:GetService("Workspace"):FindFirstChild("Giant_island")
	local area, count = s.Layout.Giant, 0
	for _, item in island:GetDescendants() do
		if item:IsA("BasePart") then
			count += 1
			t.ok(item.Anchored, "고정되어 있다")
			local p, half = item.CFrame.Position, item.Size / 2
			t.ok(p.X >= area.minX and p.X <= area.maxX and p.Z >= area.minZ and p.Z <= area.maxZ, item.Name .. " 은 섬 안")
			if item.Transparency < 1 and math.abs(p.X - area.x) < 30 and math.abs(p.Z - area.targetZ) < 20 then
				t.ok(p.Y + half.Y < 4, "거인이 선 자리에는 높은 것이 없다: " .. item.Name)
			end
		end
	end
	t.ok(count > 100 and count <= 330, "파트 " .. count)
end)

test("스무 명이 쏟아부어도 파트 한도 안이고, 두 번째 거인은 새로 만드는 것이 거의 없다", function(t)
	for _, touch in { false, true } do
		local s = setup(t, touch)
		local function play(id)
			giant(s, { id = id, startsAt = now(s) + 3 })
			watch(s, 3.5)
			local gone = 0
			watch(s, 15, function()
				gone = math.min(239, gone + 1.6)
				change(s, { gone = math.floor(gone), storm = gone > 200 })
				s.GiantView.pulse(40)
				s.GiantView.hit(s.GiantView.aimPoint(1))
			end)
			change(s, { gone = 240, result = "down", resultAt = now(s) })
			watch(s, 19)
		end
		play(1)
		local made = s.GiantView.stats().made
		for key, value in s.most do
			t.ok(value <= s.limit[key], string.format("%s %d / %d", key, value, s.limit[key]))
			t.ok(value > s.limit[key] * 0.3, key .. " 은 실제로 그렸다 " .. value)
		end
		print(
			string.format(
				"        %s: 몸 %d, 조각 %d, 화살 %d, 비 %d",
				if touch then "전화" else "PC",
				s.most.body,
				s.most.fly,
				s.most.bolts,
				s.most.rain
			)
		)
		t.eq(s.told.layer, 5, "층이 다섯 번 벗겨졌다")
		t.eq(s.newest, 6, "마지막 층까지")
		for _, kind in { "rise", "storm", "fall", "rain" } do
			t.eq(s.told[kind], 1, kind .. " 은 한 번")
		end
		t.ok(not s.GiantView.stats().active, "끝나면 치운다")
		t.eq(visible(s), 0, "남은 것이 없다")
		play(2)
		t.ok(s.GiantView.stats().made <= made * 1.1 + 4, string.format("만든 파트 %d -> %d", made, s.GiantView.stats().made))
	end
end)

test("층마다 재질과 표정이 다르고, 떨어진 자리로 다음 층이 보인다", function(t)
	local s = setup(t)
	local seen = {}
	for layer = 1, 6 do
		giant(s, { id = layer, gone = (layer - 1) * 40 })
		s.sim:run(1.2)
		t.eq(s.GiantView.stats().layer, layer, "층 번호")
		local look = {}
		for _, item in named(s, "GiantFace") do
			table.insert(look, string.format("%.1f", item.Size.Y))
		end
		local cell = named(s, "GiantCell")
		t.eq(#cell, if layer < 6 then 80 else 40, "바깥과 그 아래 층")
		local key = s.GiantView.layerName(layer) .. table.concat(look, ",")
		t.ok(not seen[key], "다른 표정")
		seen[key] = true
	end
	-- 층의 마지막 몇 조각은 버티다가 한꺼번에 떨어진다
	giant(s, { id = 9, gone = 0 })
	s.sim:run(0.2)
	change(s, { gone = 39 })
	s.sim:run(1)
	t.eq(s.GiantView.stats().outer, 6, "끝까지 버티는 조각")
	t.eq(s.GiantView.stats().layer, 1, "아직 첫 층")
	change(s, { gone = 40 })
	s.sim:run(0.2)
	t.eq(s.GiantView.stats().layer, 2, "벗겨졌다")
	t.eq(s.GiantView.stats().outer, 40, "새 층은 온전하다")
	t.ok(s.GiantView.stats().fly > 15, "껍질이 쏟아진다")
end)

test("내 화살이 닿은 곳에서 가까운 조각이 떨어진다", function(t)
	local s = setup(t)
	giant(s)
	s.sim:run(0.5)
	local area = s.Layout.Giant
	local point = Vector3.new(area.x + 50, 96, area.targetZ + 16) -- 오른쪽 어깨
	local before = {}
	for _, item in named(s, "GiantCell") do
		before[item] = item.Position
	end
	s.GiantView.hit(point)
	change(s, { gone = 1 })
	s.sim:run(0.05)
	local found = false
	for _, item in named(s, "GiantChunk") do
		if before[item] then
			found = true
			t.ok((before[item] - point).Magnitude < 32, "가까운 조각 " .. (before[item] - point).Magnitude)
		end
	end
	t.ok(found, "조각이 떨어졌다")
end)

test("늦게 온 사람도 지금 모습으로 본다. 섬을 떠나면 치운다", function(t)
	local s = setup(t)
	giant(s, { gone = 130 })
	s.sim:run(0.3)
	t.eq(s.GiantView.stats().layer, 4, "네 번째 층")
	t.eq(s.GiantView.stats().outer, 30, "열 조각이 비어 있다")
	t.eq(s.told.layer, nil, "지나간 연출은 다시 하지 않는다")
	s.client:moveTo(s.Layout.stageX(3), 8)
	s.sim:run(0.2)
	t.ok(not s.GiantView.stats().active, "섬을 떠났다")
	t.eq(visible(s), 0, "치웠다")
	s.client:moveTo(s.Layout.giantStart(1))
	s.sim:run(0.2)
	t.ok(s.GiantView.stats().active, "돌아오면 다시 선다")
	giant(s, { id = 5, gone = 240, result = "down", resultAt = now(s) - 5 })
	s.sim:run(0.3)
	t.eq(s.GiantView.stats().outer, 0, "무너진 뒤에 온 사람에게는 비만 보인다")
	t.ok(s.GiantView.stats().rain > 0, "금화 비")
	s.GiantView.set(nil)
	s.sim:run(0.1)
	t.eq(visible(s), 0, "거인이 없으면 아무것도 없다")
end)

test("못 쓰러뜨리면 손을 흔들고 뒤로 걸어 나간다", function(t)
	local s = setup(t)
	giant(s, { gone = 90 })
	s.sim:run(1)
	local function middle()
		local sum, list = Vector3.zero, named(s, "GiantCell")
		for _, item in list do
			sum += item.Position
		end
		return sum / math.max(1, #list)
	end
	local before = middle()
	change(s, { result = "leave", resultAt = now(s) })
	s.sim:run(2)
	t.near(middle().Z, before.Z, 8, "먼저 손을 흔든다")
	s.sim:run(6)
	t.ok(middle().Z < before.Z - 60, "뒤로 걸어간다")
	t.eq(s.told.leave, 1, "떠난다고 한 번 알린다")
	t.eq(s.told.fall, nil, "무너지지 않는다")
	s.sim:run(4)
	t.eq(visible(s), 0, "다 가고 나면 비어 있다")
end)

test(
	"성에서는 1분 전부터 성벽 너머로 산이 계속 일어선다. 손가락은 없고 보스와 쏘기를 가리지 않는다",
	function(t)
		for stage = 1, 10 do
			local s = setup(t, false, stage)
			local wallBack = s.Layout.WALL_Z - s.Layout.ALCOVE_DEPTH
			local def = s.Config.Stages[stage]
			giant(s, { startsAt = now(s) + 70 })
			s.sim:run(1)
			t.eq(s.GiantView.stats().peek, 0, "아직 이르다")
			-- 화면 위쪽의 하늘에 보이는 조각들
			local function look(left: number)
				change(s, { startsAt = now(s) + left + 3 })
				s.sim:run(3)
				local house, mouth, birds, top = false, false, 0, 0
				for _, item in named(s, "GiantPeek") do
					t.ok(not item.CanQuery and not item.CanCollide, "화살이 걸리지 않는다")
					local p, half = item.Position, item.Size / 2
					t.ok(p.Z + half.Z < s.Layout.WALL_Z - s.Layout.WALL_THICK, "모두 성벽 뒤에 있다")
					if math.abs(p.X - s.Layout.stageX(stage)) < def.gateW / 2 then
						t.ok(p.Z + half.Z < wallBack, "성문 안의 보스 자리까지 나오지 않는다")
					end
					top = math.max(top, p.Y)
					local screen = s.Layout.startScreen(stage, p.Y, p.Z)
					local wall = s.Layout.startScreen(stage, def.wallH, s.Layout.WALL_Z)
					local seen = screen > wall and screen < 1.01
					local c = item.Color
					if seen and c.R > 0.8 and c.G < 0.4 and c.B < 0.35 then
						house = true
					elseif seen and math.abs(c.G - 128 / 255) < 0.01 and c.R > 0.99 then
						birds += 1
					elseif screen > wall and c.R > 0.85 and math.abs(c.G - c.B) < 0.02 and c.G < 0.6 then
						mouth = true
					end
				end
				return house, mouth, birds, top
			end
			local house, mouth, birds, low = look(44)
			t.ok(house and not mouth, stage .. "번 성: 먼저 숲과 집이 보인다")
			t.ok(birds >= 4, "새 떼가 날아오른다 " .. birds)
			local _, yawning, _, middle = look(12.4)
			t.ok(yawning, stage .. "번 성: 하품하는 입이 보인다")
			local _, _, _, high = look(0.3)
			t.ok(middle > low + 8 and high > middle + 8, "멈추지 않고 일어선다")
			t.ok(s.GiantView.stats().peek <= 64 and not s.GiantView.stats().active, "먼 산만 보인다 " .. s.GiantView.stats().peek)
			s.sim:run(8)
			t.eq(visible(s), 0, "시작하면 섬으로 가고 사라진다")
		end
	end
)

test("무너질 때: 씨앗 몸은 한 덩이고, 마지막 표정이 0.6초 넘게 아무것에도 가리지 않는다", function(t)
	for _, touch in { false, true } do
		local s = setup(t, touch)
		giant(s, { gone = 225, storm = true })
		for _ = 1, 10 do
			s.GiantView.pulse(40)
			s.sim:run(0.1)
		end
		-- 마디로 겹치지 않는다: 금화가 아닌 몸 조각은 몸 하나, 팔 둘, 다리 둘, 잎 받침뿐이다
		local lumps, area = 0, s.Layout.Giant
		for _, item in named(s, "GiantCell") do
			if item:GetAttribute("Kind") ~= "Cylinder" then
				lumps += 1
			end
		end
		t.eq(lumps, 6, "한 덩이 여섯")
		change(s, { gone = 240, result = "down", resultAt = now(s) })
		local eye = s.workspace.CurrentCamera.CFrame.Position
		local clear, best = 0, 0
		s.sim:run(0.4) -- 이때부터 눈을 ^^ 로 감고 웃는다
		for _ = 1, 40 do
			s.sim:run(0.05)
			local parts = named(s, "GiantFace")
			local open = #parts >= 6
			-- 카메라에서 얼굴 조각마다 줄을 긋고, 그 앞을 지나는 것이 있는지 본다
			for _, mark in parts do
				local ray = mark.Position - eye
				for _, item in s.GiantView.folder():GetChildren() do
					if
						item.Name ~= "GiantFace"
						and item.Name ~= "GiantCell"
						and item.Name ~= "GiantTrim"
						and item.Name ~= "GiantCore"
						and item.Name ~= "GiantHit"
						and item.Name ~= "GiantCloud"
						and item.Position.Y > -55
						and item.Transparency < 1
					then
						local off = item.Position - eye
						local along = off:Dot(ray.Unit)
						if along > 0 and along < ray.Magnitude - 1 then
							local size = item.Size
							local reach = if item.Name == "GiantBolt" then 4 else math.max(size.X, size.Y, size.Z) / 2
							if (off - ray.Unit * along).Magnitude < reach then
								open = false
							end
						end
					end
				end
			end
			clear = if open then clear + 0.05 else 0
			best = math.max(best, clear)
		end
		print(string.format("        %s: 마지막 표정이 또렷한 시간 %.2f초", if touch then "전화" else "PC", best))
		t.ok(best >= 0.6, "또렷한 시간 " .. best)
		t.eq(#named(s, "GiantFace"), 0, "그리고 터진다")
		t.ok(s.GiantView.stats().rain > 0 and area ~= nil, "금화 비")
	end
end)

test("움직임 줄이기: 몸이 흔들리지 않는다. 퍼지는 고리는 1초에 두 번까지", function(t)
	local s = setup(t, false, nil, true)
	giant(s, { gone = 120 })
	s.sim:run(2)
	local before = {}
	for _, item in named(s, "GiantCell") do
		before[item] = item.Position
	end
	s.sim:run(1.3)
	for item, at in before do
		t.near((item.Position - at).Magnitude, 0, 0.05, "멈춰 있다")
	end
	s = setup(t)
	giant(s)
	s.sim:run(1)
	local rings, was = 0, math.huge
	for n = 1, 50 do
		if n % 3 == 0 then
			change(s, { gone = math.min(239, s.giant.gone + 40), storm = n % 2 == 0 })
		end
		s.sim:run(0.04)
		local wave = named(s, "GiantWave")[1]
		local size = if wave then wave.Size.Y else math.huge
		if size < was - 1 then
			rings += 1
		end
		was = size
	end
	t.ok(rings >= 1 and rings <= 4, "2초에 고리 " .. rings)
end)

test(
	"거인의 섬에서는 하늘의 빛(8단계 장막)이 거인 둘레에 선다. 장소 이름이 giant 여도 멈추지 않는다",
	function(t)
		for _, renamed in { false, true } do
			local s = setup(t)
			local old = s.Layout.placeOf
			if renamed then
				-- 서버 규칙이 붙으면 placeOf 가 이렇게 돌려준다
				s.Layout.placeOf = function(x, z)
					return if s.Layout.inGiant(x, z) then "giant" else old(x, z)
				end
			end
			local aura = s.client:require("ReplicatedStorage.Client.Aura")
			s.ClientState.storm = function()
				return 0, 5
			end
			aura.start()
			aura.set(8, true)
			giant(s, { gone = 60 })
			local x, z = s.Layout.giantStart(1)
			for _ = 1, 20 do
				local count = s.ArrowFx.volley(Vector3.new(x, 3, z), s.GiantView.aimPoint(1), 10, "basic", 3, true, nil, 0, "giant")
				t.ok(count > 0, "내 화살이 나간다")
				s.sim:run(0.1)
			end
			t.ok(s.GiantView.stats().active, "거인을 끝까지 그린다")
			-- Aura.stand 의 거인 자리 줄을 지나야만 장막이 여기에 선다
			local count, area = 0, s.Layout.Giant
			local sky = aura.folder():FindFirstChild("StormSky")
			t.ok(sky ~= nil, "장막이 있다")
			for _, item in sky:GetDescendants() do
				if item:IsA("Attachment") then
					count += 1
					local p = item.CFrame.Position
					t.ok(math.abs(p.X - area.x) < 130 and math.abs(p.X - area.x) > 30, "거인의 양옆 " .. p.X - area.x)
					t.ok(p.Z < area.targetZ, "거인의 등 뒤 " .. p.Z)
				end
			end
			t.ok(count >= 2, "장막의 줄기 " .. count)
			s.Layout.placeOf = old
		end
	end
)
