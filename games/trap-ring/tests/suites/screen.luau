-- 화면: 겹침(실제 픽셀), 글자 크기, 맞은편 칸이 시야에 들어오는가, 얼굴 딱지, 게임패드.

local Check = require("../harness/Check")
local Sim = require("../harness/Sim")
local test = Check.test

Check.group("화면")

local V2 = Sim.R.Vector2

local function start(t, client)
	local sim = t.sim({})
	sim.dt = 1 / 30
	sim:startServer()
	local c = sim:addClient(client or {})
	sim:runUntil(function()
		return c:state().phase == "run"
	end, 3)
	sim:run(1.2)
	return sim, c
end

local function overlap(a, b)
	local w = math.min(a.x + a.w, b.x + b.w) - math.max(a.x, b.x)
	local h = math.min(a.y + a.h, b.y + b.h) - math.max(a.y, b.y)
	return if w > 0.5 and h > 0.5 then w * h else 0
end

local function rectOf(sim, client, path)
	local object = client:find("RingHud.Root." .. path)
	assert(object, "화면에 없다: " .. path)
	local size, pos, k = sim.engine:absolute(object)
	return { x = pos.X, y = pos.Y, w = size.X, h = size.Y, k = k, object = object }
end

local SCREENS = {
	{ 1920, 1080 },
	{ 1280, 720 },
	{ 1366, 768 },
	{ 1024, 768 },
	{ 667, 375, true },
	{ 740, 360, true },
	{ 844, 390, true },
	{ 932, 430, true },
}

test(
	"표시는 서로, 로블록스 단추·채팅·터치 단추와 겹치지 않고 화면 안에 있다(PC 넷, 휴대전화 가로 넷)",
	function(t)
		for _, s in SCREENS do
			local sim, client = start(t, { viewport = V2.new(s[1], s[2]), touch = s[3] })
			local name = s[1] .. "x" .. s[2]
			client:click("RingHud.Root.Debug")
			local Hud = client:require("ReplicatedStorage.Client.Hud")
			Hud.showBanner("걸렸다!", "번개 +2", nil, 9)
			Hud.hint("건널까, 더 채울까", 9)
			sim:run(0.5)
			local core = sim.engine:coreRects(client.world)
			local rects = {}
			for _, path in { "Timer", "Hint", "Score", "Feed", "Jar", "Banner", "BannerSub", "Debug", "DebugPanel" } do
				local r = rectOf(sim, client, path)
				rects[path] = r
				t.ok(r.object.Visible, name .. " " .. path .. " 이 보인다")
				t.ok(r.x >= -1 and r.x + r.w <= s[1] + 1, string.format("%s %s 가 좌우 안(%.0f..%.0f)", name, path, r.x, r.x + r.w))
				t.ok(r.y >= -1 and r.y + r.h <= s[2] + 1, string.format("%s %s 가 위아래 안(%.0f..%.0f)", name, path, r.y, r.y + r.h))
				t.eq(overlap(r, core.topbar), 0, name .. " " .. path .. " 과 로블록스 단추")
				if core.chat and path ~= "Banner" and path ~= "BannerSub" and path ~= "Hint" then
					t.eq(overlap(r, core.chat), 0, name .. " " .. path .. " 과 채팅 창")
				end
				if s[3] then
					-- 뛰기 단추: 오른쪽 아래 70픽셀
					t.eq(overlap(r, { x = s[1] - 95, y = s[2] - 90, w = 70, h = 70 }), 0, name .. " " .. path .. " 과 뛰기 단추")
				end
			end
			-- 배율 때문에 왼쪽 위에 몰리지 않는다
			t.near(rects.Hint.x + rects.Hint.w / 2, s[1] / 2, 2, name .. " 안내가 가운데")
			t.ok(rects.Hint.y > s[2] * 0.75, name .. " 안내가 아래쪽")
			-- 내 함정 앞에 섰을 때 세계 속 항아리가 뜨는 자리(위 가운데)는 비어 있다(큰 글자만 잠깐 지난다)
			local jarZone = { x = s[1] * 0.4, y = 58, w = s[1] * 0.2, h = s[2] * 0.2 }
			for _, path in { "Timer", "Score", "Feed", "Hint", "Debug", "DebugPanel" } do
				t.eq(overlap(rects[path], jarZone), 0, name .. " " .. path .. " 과 세계 속 항아리")
			end
			t.ok(rects.Score.x + rects.Score.w > s[1] * 0.96, name .. " 점수가 오른쪽 끝")
			local pairsToCheck = { "Timer", "Hint", "Score", "Feed", "Jar", "Debug", "DebugPanel" }
			for i = 1, #pairsToCheck do
				for j = i + 1, #pairsToCheck do
					local a, b = pairsToCheck[i], pairsToCheck[j]
					t.eq(overlap(rects[a], rects[b]), 0, name .. " " .. a .. " 과 " .. b)
				end
			end
			t.eq(overlap(rects.Banner, rects.Jar), 0, name .. " 큰 글자와 항아리")
			-- 글자 크기: 휴대전화에서도 11픽셀 위
			for _, path in { "Hint", "Score", "Jar.Info" } do
				local r = rectOf(sim, client, path)
				t.ok(r.object.TextSize * r.k >= 11, string.format("%s %s 글자 %.1f픽셀", name, path, r.object.TextSize * r.k))
			end
		end
	end
)

test("결과 화면: 여덟 줄과 '다시'가 어느 화면에서나 화면 안에 들어온다", function(t)
	for _, s in SCREENS do
		local sim, client = start(t, { viewport = V2.new(s[1], s[2]), touch = s[3] })
		local m = sim.engine:requirePath(sim.server, "ServerScriptService.Server.MatchService").debug()
		m.endT = sim.sched.now + 1000 + 0.2
		sim:run(1)
		t.eq(client:state().phase, "result", "결과")
		local panel = rectOf(sim, client, "Result")
		t.ok(
			panel.y >= 58 - 1 and panel.y + panel.h <= s[2] + 1,
			string.format("%dx%d 결과 창 %.0f..%.0f", s[1], s[2], panel.y, panel.y + panel.h)
		)
		local again = rectOf(sim, client, "Result.Again")
		local rows = client:find("RingHud.Root.Result.Rows")
		t.eq(#rows:GetChildren(), 8, "여덟 줄")
		t.ok(again.h >= 36, string.format("'다시' 단추 높이 %.0f픽셀", again.h))
		t.eq(overlap(again, rectOf(sim, client, "Result.Awards")), 0, "단추와 상 줄")
		t.eq(overlap(rectOf(sim, client, "Result.Rows"), rectOf(sim, client, "Result.Awards")), 0, "순위와 상 줄")
	end
end)

-- 달리는 사람의 등 뒤 카메라에서 점 하나가 화면 어디에 오는가(-1..1). 기본 카메라: 머리 위 뒤로 12.5스터드, 15도 내려다봄, 시야각 70.
local function project(camX, camY, camZ, dirX, pitch, aspect, fov, px, py, pz)
	local dx, dy, dz = px - camX, py - camY, pz - camZ
	local fx = dx * dirX -- 앞
	local rx = dz * dirX -- 오른쪽(달리는 방향이 +X 이면 +Z)
	local c, s = math.cos(pitch), math.sin(pitch)
	local depth = fx * c - dy * s
	local up = fx * s + dy * c
	if depth <= 0 then
		return nil
	end
	local h = math.tan(math.rad(fov) / 2)
	return rx / depth / (h * aspect), up / depth / h, depth
end

test(
	"맞은편 내 칸: 문에서 달리기 시작할 때 카메라를 돌리지 않아도 항아리와 솟는 함정이 화면에 들어온다",
	function(t)
		local sim = t.sim({})
		local world = sim.engine:createWorld("server", sim.placeBytes)
		local function req(name)
			return sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
		end
		local Track, Config = req("Track"), req("Config")
		local lines = {}
		for _, gate in { 0, 5 } do
			for ahead = 5, 8 do
				local mine = (gate + ahead) % 10
				local dirX = Track.dir(gate)
				-- 문을 지난 뒤 0~2초(함정이 솟는 동안)
				for _, run in { 0, 16, 32 } do
					local bx, bz = Track.toWorld(gate, run, 0)
					local pitch = math.rad(15)
					local camX = bx - dirX * 12.5 * math.cos(pitch)
					local camY = Config.TOP_Y + 4.5 + 12.5 * math.sin(pitch)
					local jx, jz = Track.toWorld(mine, 24, 0)
					for _, aspect in { 16 / 9, 19.5 / 9 } do
						local sx, sy, depth = project(camX, camY, bz, dirX, pitch, aspect, 70, jx, Config.TOP_Y + 15, jz)
						local tx, ty = project(camX, camY, bz, dirX, pitch, aspect, 70, jx, Config.TOP_Y + 1, jz)
						local seen = sx ~= nil
							and math.abs(sx) < 0.95
							and math.abs(sy) < 0.95
							and math.abs(tx) < 0.95
							and math.abs(ty) < 0.95
						-- 문에서 8칸 앞(가장 가까운 자리)은 2초를 달리면 스쳐 지나간다. 솟기 시작하는 순간과 1초 뒤까지는 보여야 한다.
						if not (ahead == 8 and run == 32) then
							t.ok(
								seen,
								string.format(
									"문 %d, %d칸 앞, %d스터드 달린 뒤, 화면비 %.2f: 가로 %s",
									gate,
									ahead,
									run,
									aspect,
									tostring(sx)
								)
							)
						end
						if gate == 0 and run == 0 and aspect < 2 then
							local px = 3.8 / (depth * math.tan(math.rad(35))) * 360
							table.insert(lines, string.format("%d칸 앞: 가로 %.2f, 항아리 지름 %.0f픽셀(720p)", ahead, sx, px))
						end
					end
				end
			end
		end
		print("        " .. table.concat(lines, " / "))
	end
)

test("얼굴 딱지: 여러 번 걸려도 배치 도구가 살아 있고 여덟 개까지만, 새로 깔면 비운다", function(t)
	local sim, client = start(t)
	local State = client:require("ReplicatedStorage.Client.ClientState")
	local st = client:state()
	local badges = client:find("RingHud.Root.Jar.Badges")
	local function count()
		local n = 0
		for _, child in badges:GetChildren() do
			n += if child.ClassName == "Frame" then 1 else 0
		end
		return n
	end
	for index = 1, 12 do
		local victim = (st.you + index % 7) % 8 + 1
		State.applyEvents({ { e = "hit", victim = victim, owner = st.you, cell = 0, id = -1, pot = 4, add = 2 } })
		t.ok(client:sees("걸렸다!"), "걸렸다 글자")
		sim:run(0.2)
		if index == 1 then
			t.eq(count(), 0, "딱지는 날아오는 중이다")
			t.ok(client:find("RingHud.Coins.Flier") ~= nil, "날아오는 딱지")
			sim:run(0.8)
			t.eq(count(), 1, "항아리 옆에 붙었다")
		end
	end
	sim:run(1.5)
	t.eq(count(), 8, "여덟 개까지만")
	t.ok(badges:FindFirstChildOfClass("UIGridLayout") ~= nil, "배치 도구가 살아 있다")
	t.eq(client:find("RingHud.Coins.Flier"), nil, "날아오던 것은 지워졌다")
	local trap = { id = 99, owner = st.you, cell = st.seats[st.you].mine, pot = 2, rides = 0 }
	trap.motion = client:require("ReplicatedStorage.Shared.Traps").new("bar", 1, State.now())
	State.applyEvents({ { e = "lay", seat = st.you, trap = trap, offer = { "bar", "hammer", "bridge" } } })
	t.eq(count(), 0, "새 항아리에는 새 얼굴")
end)

test("조작: 게임패드로 '다시'가 골라지고, 새 판에서는 풀린다. 접속자 목록만 끈다", function(t)
	local sim, client = start(t, { input = { GamepadEnabled = true, TouchEnabled = false, MouseEnabled = false, KeyboardEnabled = false } })
	local gui = client.world.dm:GetService("GuiService")
	local m = sim.engine:requirePath(sim.server, "ServerScriptService.Server.MatchService").debug()
	m.endT = sim.sched.now + 1000 + 0.2
	sim:run(1)
	local function selected()
		return client.world.env.game:GetService("GuiService").SelectedObject
	end
	t.ok(selected() ~= nil, "'다시'가 골라져 있다")
	client:keyPress(Sim.R.Enum.KeyCode.ButtonX)
	sim:run(4)
	t.eq(client:state().phase, "run", "X 로도 다시")
	t.eq(selected(), nil, "숨은 단추가 골라져 있지 않다(뛰기가 먹히지 않는다)")
	t.eq(client.world.coreGui.PlayerList, false, "접속자 목록을 껐다")
	t.eq(client.world.coreGui.Chat, nil, "채팅은 건드리지 않는다")
	local _ = gui
end)
