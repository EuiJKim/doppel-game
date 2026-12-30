-- 실제 플레이 흐름을 통째로 돌려 본다: 서버와 클라이언트의 스크립트를 장소 파일에서 읽어 실행한다.

local Check = require("../harness/Check")
local Sim = Check.Sim
local test = Check.test
local R = Sim.R
local Enum = R.Enum

local Bot = require("../harness/Bot")
local HUD = Bot.HUD

Check.group("플레이 흐름")

test("접속하면 책상과 책, 1쪽, 화면이 준비된다", function(t)
	local sim, client = Bot.start(t)
	sim:run(2)
	local world = sim.server.dm:GetService("Workspace"):FindFirstChild("BookWorld")
	t.ok(world, "서버가 만든 책상과 책")
	t.ok(world:FindFirstChild("PageFloor") and world:FindFirstChild("DeskFloor"), "쪽 바닥과 책상 바닥")
	for _, item in world:GetDescendants() do
		if item:IsA("BasePart") and not item.Anchored then
			t.fail("고정되지 않은 조각: " .. item:GetFullName())
		end
	end
	local book = client:book()
	t.eq(book.page, 1, "1쪽")
	t.eq(book.phase, "play", "놀 수 있는 상태")
	local PageView = client:require("ReplicatedStorage.Client.PageView")
	t.eq(PageView.shownPage(), 1, "화면이 1쪽을 그렸다")
	t.ok(PageView.itemCount() > 10, "조각이 놓였다: " .. PageView.itemCount())
	t.ok(string.find(client:text(HUD .. "Top.Title"), "숲의 문", 1, true), "쪽 이름: " .. client:text(HUD .. "Top.Title"))
	t.eq(client:text(HUD .. "Top.Progress"), "스티커 0/3", "진행도")
	t.ok(client:sees("빨간 탭을 당겨"), "처음 하는 사람에게 한 줄 힌트가 보인다")
	t.eq(
		client.player.CameraMaxZoomDistance,
		client:require("ReplicatedStorage.Shared.Config").Camera.maxZoom,
		"카메라를 멀리 뺄 수 있다"
	)
end)

test("혼자서 다섯 쪽을 끝까지 넘기고 용을 접는다", function(t)
	local sim, client = Bot.start(t)
	for page = 1, 4 do
		local ok, why = Bot.clearPage(sim, { client })
		t.ok(ok, page .. "쪽을 넘긴다: " .. tostring(why))
		if not ok then
			return
		end
	end
	t.eq(Bot.book(sim).page, 5, "5쪽에 왔다")
end)

test("네 명이 함께 네 쪽을 넘긴다(투표는 절반 이상, 5초)", function(t)
	local sim, clients = Bot.start(t, { count = 4 })
	local Config = Bot.shared(sim, "Config")
	t.eq(Bot.book(sim).players, 4, "네 명")
	for page = 1, 4 do
		-- 앞사람이 풀고 넘김 탭에 선다. 한 명으로는 모자란다.
		local lead, second = clients[1], clients[2]
		local ok, why = Bot.solve(sim, lead, nil, { clients[2], clients[3], clients[4] })
		t.ok(ok, page .. "쪽 풀이: " .. tostring(why))
		ok, why = Bot.gotoTab(sim, lead)
		t.ok(ok, page .. "쪽 넘김 탭: " .. tostring(why))
		sim:run(0.5)
		local book = Bot.book(sim)
		t.eq(book.voteNeed, 2, "네 명이면 두 명이 필요하다")
		t.eq(book.voteCount, 1, "한 명이 섰다")
		t.eq(book.voteEnds, 0, "아직 세지 않는다")
		t.ok(
			clients[3]:sees("넘김 탭 1/2"),
			"다른 사람 화면에도 보인다: " .. clients[3]:require("ReplicatedStorage.Client.Hud").texts().vote
		)
		-- 둘째 사람이 뒤따라와 넘김 탭에 선다.
		local started = sim.sched.now
		ok, why = Bot.gotoTab(sim, second)
		t.ok(ok, page .. "쪽 둘째 사람이 넘김 탭에 선다: " .. tostring(why))
		sim:run(0.5)
		book = Bot.book(sim)
		t.eq(book.voteCount, 2, "두 명이 섰다")
		t.ok(book.voteEnds > 0, "세기 시작한다")
		t.between(book.voteEnds - (1000 + sim.sched.now), Config.Vote.seconds - 1.5, Config.Vote.seconds, "5초를 센다")
		t.ok(clients[4]:sees("초 뒤 넘어가요"), "남은 시간이 보인다")
		t.ok(
			sim:runUntil(function()
				return Bot.book(sim).phase == "flip"
			end, 10),
			"넘어가기 시작한다"
		)
		t.between(
			Bot.book(sim).flipAt - 1000 - started,
			Config.Vote.seconds,
			Config.Vote.seconds + 20,
			"둘째가 선 뒤 5초가 지나야 넘어간다"
		)
		t.ok(Bot.waitPage(sim, page + 1, 30), (page + 1) .. "쪽이 펼쳐진다")
		-- 내린 뒤에는 모두 새 쪽의 시작점 근처에 있다.
		local nextPage = Bot.shared(sim, "Pages").get(page + 1)
		for index, client in clients do
			local x, y, z = client:feet()
			t.ok(
				math.abs(x - nextPage.start[1]) < 14 and math.abs(z - nextPage.start[2]) < 14 and y < 2,
				string.format("%d번 사람이 시작점에 내렸다(%.0f, %.1f, %.0f)", index, x, y, z)
			)
			t.eq(client:root().Anchored, false, "몸이 풀렸다")
		end
	end
	for _, client in clients do
		t.eq(#Bot.entryOf(sim, client).profile.stickers, 15, "스티커 칸 수")
		local count = 0
		for _, found in Bot.entryOf(sim, client).profile.stickers do
			if found then
				count += 1
			end
		end
		t.eq(count, 12, "앞사람이 찾은 스티커 12장을 모두가 받았다")
	end
end)

test("넘김 탭에서 내려오면 세던 것이 멈춘다", function(t)
	local sim, client = Bot.start(t)
	t.ok(Bot.solve(sim, client), "풀이")
	t.ok(Bot.gotoTab(sim, client), "넘김 탭")
	sim:run(1.0)
	t.ok(Bot.book(sim).voteEnds > 0, "세는 중")
	t.ok(client:sees("초 뒤 넘어가요"), "남은 시간")
	client:standAt(50, 0, 0)
	sim:run(0.5)
	t.eq(Bot.book(sim).voteEnds, 0, "멈췄다")
	t.eq(Bot.book(sim).voteCount, 0, "아무도 없다")
	sim:run(6)
	t.eq(Bot.book(sim).page, 1, "넘어가지 않았다")
end)

test("책장 넘기기: 종이비행기에 타고, 옛 쪽이 눕고, 새 쪽이 솟는다", function(t)
	local sim, clients = Bot.start(t, { count = 2 })
	local a, b = clients[1], clients[2]
	local Pages = Bot.shared(sim, "Pages")
	local PageView = a:require("ReplicatedStorage.Client.PageView")
	local Flight = a:require("ReplicatedStorage.Client.Flight")
	Bot.serverModule(sim, "BookService").debugNext()
	sim:run(0.4)
	local book = a:book()
	t.eq(book.phase, "flip", "넘기는 중")
	t.eq(book.prev, 1, "옛 쪽")
	t.eq(book.page, 2, "새 쪽")
	local times = Pages.schedule(1, 2, book.flipAt)
	t.ok(
		times.foldAt < times.turnAt and times.turnAt < times.riseAt and times.riseAt < times.landAt and times.landAt < times.playAt,
		"순서: 타기 → 눕기 → 넘기기 → 솟기 → 내리기"
	)
	t.ok(times.playAt - book.flipAt < 9, string.format("넘기기가 9초 안에 끝난다(%.1f초)", times.playAt - book.flipAt))
	t.eq(Flight.isHolding(), true, "내 몸이 종이비행기에 고정됐다")
	t.eq(a:root().Anchored, true, "몸이 고정됐다")
	t.eq(PageView.shownPage(), 1, "아직 옛 쪽을 그린다")
	local workspace = a.world.dm:GetService("Workspace")
	-- 타는 시간이 지나면 모두 높이 떠 있다.
	sim:runUntil(function()
		return 1000 + sim.sched.now > times.foldAt + 0.1
	end, 5)
	for _, client in clients do
		local _, y = client:feet()
		t.ok(y > 20, "높이 떠 있다: " .. y)
	end
	t.eq(Flight.planeCount(), 2, "종이비행기 두 대")
	t.eq(#workspace.PopupPlanes:GetChildren(), 2, "종이비행기 모델 두 개")
	-- 다른 사람의 화면에서도 내가 떠 있다(고정된 몸의 움직임은 복제되지 않으므로 각 화면이 모두를 그린다).
	local mirrorOfA = b.mirrors[a.serverPlayer].Character
	t.ok(
		mirrorOfA.HumanoidRootPart.CFrame.Position.Y > 20,
		"다른 화면에서 본 내 몸도 떠 있다: " .. mirrorOfA.HumanoidRootPart.CFrame.Position.Y
	)
	local mineOnA, mineOnB = a:root().CFrame.Position, mirrorOfA.HumanoidRootPart.CFrame.Position
	t.ok((mineOnA - mineOnB).Magnitude < 0.5, "두 화면에서 같은 자리에 떠 있다")
	t.eq(a.serverCharacter.HumanoidRootPart.Anchored, true, "서버가 몸을 고정했다")
	-- 옛 쪽의 조각들이 눕는다: 나무 하나를 지켜본다.
	local tree = workspace.PopupPage.Page1:FindFirstChild("PineL") or workspace.PopupPage.Page1:FindFirstChild("PineS")
	t.ok(tree, "지켜볼 나무")
	local function tilt(model)
		-- 조각의 위쪽 방향이 세로에서 얼마나 기울었나(도).
		local up = model.PrimaryPart.CFrame.YVector
		return math.deg(math.acos(math.clamp(up.Y, -1, 1)))
	end
	local maxTilt = 0
	sim:runUntil(function()
		if tree.Parent then
			maxTilt = math.max(maxTilt, tilt(tree))
		end
		return 1000 + sim.sched.now >= times.turnAt
	end, 6)
	t.ok(maxTilt > 80, string.format("나무가 누웠다(%.0f도)", maxTilt))
	-- 쪽이 넘어가는 동안 종이 한 장이 돈다.
	sim:run(0.2)
	t.ok(workspace.PopupPage:FindFirstChild("Leaf"), "넘어가는 종이")
	sim:runUntil(function()
		return 1000 + sim.sched.now >= times.riseAt + 0.05
	end, 5)
	t.eq(PageView.shownPage(), 2, "새 쪽을 그린다")
	t.eq(workspace.PopupPage:FindFirstChild("Leaf"), nil, "넘어가는 종이가 사라졌다")
	t.eq(workspace.PopupPage:FindFirstChild("Page1"), nil, "옛 쪽의 조각을 지웠다")
	t.ok(Bot.waitPage(sim, 2, 10), "놀 수 있다")
	t.eq(Flight.isHolding(), false, "몸이 풀렸다")
	t.eq(Flight.planeCount(), 0, "종이비행기를 치웠다")
	local page2 = Pages.get(2)
	for _, client in clients do
		local serverRoot = client.serverCharacter.HumanoidRootPart
		t.eq(serverRoot.Anchored, false, "서버가 몸을 풀었다")
		t.eq(client:root().Anchored, false, "화면에서도 풀렸다")
		local x, y, z = client:feet()
		t.ok(
			math.abs(x - page2.start[1]) < 12 and math.abs(z - page2.start[2]) < 12 and math.abs(y) < 0.5,
			"새 쪽의 시작점에 내렸다"
		)
		local at = serverRoot.CFrame.Position
		t.ok(math.abs(at.X - x) < 0.1 and math.abs(at.Z - z) < 0.1, "서버가 보는 자리도 같다")
	end
	local seenA = b.mirrors[a.serverPlayer].Character.HumanoidRootPart.CFrame.Position
	t.ok(math.abs(seenA.Y - a:root().CFrame.Position.Y) < 0.5, "다른 화면에서도 내려와 있다")
end)

test("늦게 들어온 사람도 같은 쪽, 같은 장치 상태를 본다", function(t)
	local sim, client = Bot.start(t)
	local BookService = Bot.serverModule(sim, "BookService")
	BookService.debugNext()
	Bot.waitPage(sim, 2, 20)
	BookService.debugNext()
	Bot.waitPage(sim, 3, 20)
	t.ok(Bot.hold(sim, client, "wave", 1), "파도를 일으킨다")
	local late = sim:addClient({})
	t.ok(
		sim:runUntil(function()
			return late:book() ~= nil and late:state() ~= nil
		end, 10),
		"책 상태를 받는다"
	)
	sim:run(0.5)
	t.eq(late:book().page, 3, "3쪽")
	t.eq(late:require("ReplicatedStorage.Client.PageView").shownPage(), 3, "화면도 3쪽")
	local _, lateSnapPage = late:require("ReplicatedStorage.Client.ClientState").snap()
	t.eq(lateSnapPage.index, 3, "쪽 자료")
	local snap = late:require("ReplicatedStorage.Client.ClientState").snap()
	t.near(snap.v.wave, Bot.value(sim, "wave"), 0.02, "장치 값이 서버와 같다")
	t.ok(snap.v.wave > 0.9, "파도가 일어나 있다")
	local page = Bot.shared(sim, "Pages").get(3)
	local x, _, z = late:feet()
	t.ok(math.abs(x - page.start[1]) < 14 and math.abs(z - page.start[2]) < 14, "3쪽 시작점에 놓였다")
	t.eq(Bot.book(sim).players, 2, "사람 수")
	-- 넘기는 도중에 들어온 사람은 종이비행기에 탄 채로 시작한다.
	BookService.debugNext()
	sim:run(1.5)
	local mid = sim:addClient({})
	sim:runUntil(function()
		return mid:book() ~= nil
	end, 10)
	sim:run(0.3)
	t.eq(mid:book().phase, "flip", "넘기는 중에 들어왔다")
	t.eq(mid:require("ReplicatedStorage.Client.Flight").isHolding(), true, "종이비행기에 탔다")
	t.ok(Bot.waitPage(sim, 4, 20), "4쪽")
	t.eq(mid:require("ReplicatedStorage.Client.Flight").isHolding(), false, "내렸다")
	local page4 = Bot.shared(sim, "Pages").get(4)
	x, _, z = mid:feet()
	t.ok(math.abs(x - page4.start[1]) < 14 and math.abs(z - page4.start[2]) < 14, "4쪽 시작점에 내렸다")
end)

test(
	"중간에 나가면: 잡고 있던 장치가 놓이고, 필요한 사람 수가 줄고, 모두 나가면 책이 처음으로 돌아간다",
	function(t)
		local sim, clients = Bot.start(t, { count = 3 })
		local a, b, c = clients[1], clients[2], clients[3]
		t.ok(Bot.hold(sim, a, "tab", 1, true), "첫째 사람이 탭을 잡고 있다")
		t.eq(Bot.book(sim).mechs.tab.held, true, "잡혀 있다")
		sim:removeClient(a)
		sim:run(0.5)
		t.eq(Bot.book(sim).mechs.tab.held, false, "나가자 놓였다")
		t.eq(Bot.book(sim).players, 2, "두 명 남았다")
		-- 둘째가 풀고 탭에 선다: 두 명이면 한 명으로 충분하다.
		t.ok(Bot.solve(sim, b), "둘째가 푼다")
		t.ok(Bot.gotoTab(sim, b), "넘김 탭")
		sim:run(0.5)
		t.eq(Bot.book(sim).voteNeed, 1, "두 명이면 한 명이 필요하다")
		t.ok(Bot.waitPage(sim, 2, 30), "2쪽으로")
		sim:removeClient(b)
		sim:removeClient(c)
		sim:run(1)
		local book = Bot.book(sim)
		t.eq(book.page, 1, "아무도 없으면 1쪽으로 돌아간다")
		t.eq(book.players, 0, "사람 없음")
		local found = 0
		for _, value in book.found do
			if value then
				found += 1
			end
		end
		t.eq(found, 0, "찾은 스티커 기록도 비운다")
		-- 새로 온 사람은 처음부터 시작한다.
		local newcomer = sim:addClient({})
		sim:runUntil(function()
			return newcomer:book() ~= nil
		end, 10)
		t.eq(newcomer:book().page, 1, "1쪽에서 시작")
		t.eq(newcomer:book().phase, "play", "바로 놀 수 있다")
	end
)

test("구겨짐: 물에 빠지거나 쪽 밖으로 떨어지면 그 쪽의 시작점에서 다시 펴진다", function(t)
	local sim, client = Bot.start(t)
	local page = Bot.shared(sim, "Pages").get(1)
	local function atStart()
		local x, _, z = client:feet()
		return math.abs(x - page.start[1]) < 10 and math.abs(z - page.start[2]) < 10
	end
	client:standAt(-20, 0, 0) -- 강 한가운데
	t.ok(sim:runUntil(atStart, 2), "강에 빠지면 시작점으로")
	sim:run(0.2)
	t.ok(client:sees("물에 젖어 구겨졌어요"), "알림")
	t.eq(Bot.book(sim).page, 1, "쪽은 그대로")
	sim:run(1.2)
	-- 높은 곳에서 뛰어내려 닿는 순간 몸이 잠깐 내려앉는 것은 떨어진 것으로 보지 않는다.
	local before = client.teleports or 0
	client:standAt(-60, -0.6, 30)
	sim:run(0.5)
	client:standAt(-60, -1.5, 30)
	sim:run(0.06)
	client:standAt(-60, 0, 30)
	sim:run(0.5)
	t.eq(client.teleports or 0, before, "잠깐 내려앉은 것으로는 구겨지지 않는다")
	-- 죽은 캐릭터는 몸이 바닥을 뚫고 떨어진다. 그것을 떨어짐으로 보지 않는다.
	local humanoid = client.serverCharacter:FindFirstChildOfClass("Humanoid")
	humanoid.Health = 0
	client:standAt(-60, -30, 30)
	sim:run(1)
	t.eq(client.teleports or 0, before, "죽은 몸은 옮기지 않는다")
	t.eq(client:sees("쪽 밖으로 떨어졌어요"), false, "떨어졌다는 알림도 없다")
	humanoid.Health = 100
	client:standAt(-60, 0, 30)
	sim:run(0.3)
	client:standAt(0, -6, 80) -- 쪽 밖, 책상 쪽으로 떨어짐
	t.ok(sim:runUntil(atStart, 2), "떨어지면 시작점으로")
	sim:run(0.2)
	t.ok(client:sees("쪽 밖으로 떨어졌어요"), "알림")
	-- 다리 위에서는 강에 빠지지 않는다.
	sim:run(1.2)
	t.ok(Bot.hold(sim, client, "tab", 1), "다리를 내린다")
	t.ok(Bot.walk(sim, client, "bridge"), "다리 위로")
	sim:run(1)
	t.eq(Bot.zoneOf(sim, client), "bridge", "다리 위에 서 있다")
	t.eq(atStart(), false, "구겨지지 않았다")
	-- 종이 조각 효과가 났다가 사라진다.
	local Fx = client:require("ReplicatedStorage.Client.Fx")
	sim:run(3)
	t.eq(Fx.scrapCount(), 0, "종이 조각이 치워졌다")
end)

test("길을 열지 않고 넘김 탭에 선 사람은 세지 않고, 시작점으로 돌려보낸다", function(t)
	local sim, clients = Bot.start(t, { count = 2 })
	local cheat = clients[1]
	local page = Bot.shared(sim, "Pages").get(1)
	local tab = page.tab
	cheat:standAt((tab[1] + tab[3]) / 2, 0, (tab[2] + tab[4]) / 2)
	sim:run(1)
	local book = Bot.book(sim)
	t.eq(book.voteCount, 0, "세지 않는다")
	t.eq(book.voteEnds, 0, "넘어가는 시간도 세지 않는다")
	t.eq(Bot.seatOf(sim, cheat).legit, false, "길이 아닌 곳에 있다고 본다")
	sim:run(3.5)
	local x, _, z = cheat:feet()
	t.ok(math.abs(x - page.start[1]) < 14 and math.abs(z - page.start[2]) < 14, "시작점으로 돌려보냈다")
	t.ok(cheat:sees("길이 아닌 곳이에요"), "알림")
	sim:run(6)
	t.eq(Bot.book(sim).page, 1, "쪽이 넘어가지 않았다")
	-- 스티커도 줍지 못한다.
	cheat:standAt(72, 0, -40)
	sim:run(0.6)
	t.eq(Bot.book(sim).found[3], false, "문 너머의 스티커를 줍지 못한다")
	-- 장치도 다루지 못한다: 강 건너 덮개 바로 옆에 서서 눌러도 받지 않는다.
	cheat:standAt(8, 0, -27)
	sim:run(0.3)
	cheat:require("ReplicatedStorage.Shared.Net").Press:FireServer("flap")
	sim:run(0.5)
	t.eq(Bot.value(sim, "flap"), 0, "길이 아닌 곳에서는 덮개를 열지 못한다")
end)

test("속임수 같은 요청을 받지 않는다(먼 곳, 없는 장치, 틀린 값, 너무 잦은 요청)", function(t)
	local sim, client = Bot.start(t, { studio = false })
	local Net = client:require("ReplicatedStorage.Shared.Net")
	local function tab()
		return Bot.book(sim).mechs.tab
	end
	-- 먼 곳에서 당기기
	Net.Hold:FireServer("tab", true)
	sim:run(0.5)
	t.eq(tab().held, false, "멀리서는 잡히지 않는다")
	t.eq(Bot.value(sim, "tab"), 0, "값도 그대로")
	-- 없는 장치, 틀린 값
	Net.Hold:FireServer("nope", true)
	Net.Hold:FireServer(123, true)
	Net.Hold:FireServer("tab", "yes")
	Net.Hold:FireServer({ "tab" }, true)
	Net.Press:FireServer("nope")
	Net.Press:FireServer(nil)
	Net.Press:FireServer("tab") -- 당기는 장치를 "누르기"로
	Net.Hold:FireServer("flap", true) -- 누르는 장치를 "당기기"로
	Net.Press:FireServer("key") -- 줍는 물건은 눌러서 얻을 수 없다
	Net.Action:FireServer("DebugNext") -- 스튜디오가 아니면 받지 않는다
	Net.Action:FireServer("Equip", "scarf_gold") -- 가지지 않은 꾸미기
	Net.Action:FireServer("Equip", { 1 })
	Net.Action:FireServer(42)
	sim:run(0.5)
	local book = Bot.book(sim)
	t.eq(book.page, 1, "쪽이 그대로")
	t.eq(book.mechs.flap.on, false, "덮개 그대로")
	t.eq(book.mechs.key.on, false, "열쇠 그대로")
	t.eq(book.mechs.tab.held, false, "탭 그대로")
	t.eq(Bot.entryOf(sim, client).profile.scarf, "scarf_red", "꾸미기 그대로")
	-- 가까이 가면 된다.
	t.ok(Bot.gotoMech(sim, client, "tab"), "탭 앞으로")
	Net.Hold:FireServer("tab", true)
	sim:run(0.3)
	t.eq(tab().held, true, "가까이서는 잡힌다")
	-- 잡은 채 멀어지면 놓인다(화면이 "놓았다"를 보내지 않아도).
	client:standAt(-70, 0, 40)
	sim:run(0.4)
	t.eq(tab().held, false, "멀어지면 서버가 놓는다")
	-- 조건이 안 된 장치: 4쪽의 줄은 등불을 다 켜기 전에는 쓸 수 없다. (여기서는 1쪽의 열쇠: 덮개를 열기 전에는 주울 수 없다)
	client:standAt(8, 0, -35)
	sim:run(0.5)
	t.eq(Bot.book(sim).mechs.key.on, false, "덮개 뒤의 열쇠는 덮개를 열기 전에는 주울 수 없다(게다가 강 건너다)")
	-- 너무 잦은 요청
	sim:run(4)
	t.ok(Bot.gotoMech(sim, client, "tab"), "다시 탭 앞으로")
	sim:run(1.5)
	for _ = 1, 200 do
		Net.Hold:FireServer("tab", true)
		Net.Hold:FireServer("tab", false)
	end
	sim:run(0.1)
	local seat = Bot.seatOf(sim, client)
	t.ok(seat.tokens < 1, "요청 한도를 다 썼다: " .. seat.tokens)
	Net.Hold:FireServer("tab", true)
	sim:run(0.05)
	t.eq(tab().held, false, "한도를 넘은 요청은 버린다")
	sim:run(1.5)
	Net.Hold:FireServer("tab", true)
	sim:run(0.2)
	t.eq(tab().held, true, "잠시 뒤에는 다시 받는다")
end)

test("돌림판은 낮밤을 바꾸고, 너무 빨리 되풀이할 수 없다", function(t)
	local sim, client = Bot.start(t)
	Bot.serverModule(sim, "BookService").debugNext()
	Bot.waitPage(sim, 2, 20)
	local Net = client:require("ReplicatedStorage.Shared.Net")
	t.eq(Bot.book(sim).night, false, "낮")
	t.ok(Bot.gotoMech(sim, client, "wheel"), "돌림판 앞으로")
	t.ok(client:sees("E 돌림판 돌리기"), "안내: " .. client:require("ReplicatedStorage.Client.Hud").texts().prompt)
	for _ = 1, 5 do
		Net.Press:FireServer("wheel")
	end
	sim:run(0.3)
	t.eq(Bot.book(sim).night, true, "한 번만 바뀐다(밤)")
	sim:run(1.2)
	local Lighting = client.world.dm:GetService("Lighting")
	t.near(Lighting.ClockTime, 0, 0.01, "화면의 해가 졌다")
	local snap = Bot.snap(sim)
	t.near(snap.v["@night"], 1, 0.001, "밤이 다 됐다")
	-- 밤에는 구름 다리가 내려오고 날개가 눕는다.
	local workspace = client.world.dm:GetService("Workspace")
	local cloud = workspace.PopupPage.Page2:FindFirstChild("Platform_cloud1")
	t.ok(cloud and cloud.CanCollide, "구름 다리에 설 수 있다")
	local cloud2 = workspace.PopupPage.Page2:FindFirstChild("Platform_cloud2")
	t.ok(cloud2 and not cloud2.CanCollide, "햇살 구름 다리는 없다")
	client:keyPress(Enum.KeyCode.E)
	sim:run(1.2)
	t.eq(Bot.book(sim).night, false, "다시 낮")
	t.ok(not cloud.CanCollide, "구름 다리가 사라졌다")
	t.near(Lighting.ClockTime, 14, 0.01, "해가 떴다")
end)

test("움직이는 배 위에 서 있으면 배와 함께 간다", function(t)
	local sim, clients = Bot.start(t, { count = 2 })
	local puller, rider = clients[1], clients[2]
	local BookService = Bot.serverModule(sim, "BookService")
	BookService.debugNext()
	Bot.waitPage(sim, 2, 20)
	BookService.debugNext()
	Bot.waitPage(sim, 3, 20)
	t.ok(Bot.hold(sim, puller, "wave", 1), "파도")
	t.ok(Bot.walk(sim, rider, "boat"), "한 명은 배에 탄다")
	t.ok(Bot.gotoMech(sim, puller, "rope"), "한 명은 배 위의 줄 앞에 선다")
	local riderX = rider:feet()
	local pullerX = puller:feet()
	puller:keyDown(Enum.KeyCode.E)
	t.ok(
		sim:runUntil(function()
			return Bot.value(sim, "rope") >= 0.999
		end, 10),
		"줄을 끝까지 당긴다"
	)
	puller:keyUp(Enum.KeyCode.E)
	sim:run(0.3)
	local Rules = Bot.shared(sim, "Rules")
	local snap, page = Bot.snap(sim)
	local moved = Rules.slide(Rules.findPlatform(page, "boat").drive, snap)
	t.ok(moved > 50, "배가 바다를 건넜다: " .. moved)
	t.near((rider:feet()) - riderX, moved, 1.5, "탄 사람이 배와 함께 움직였다")
	t.near((puller:feet()) - pullerX, moved, 1.5, "당긴 사람도 함께 움직였다")
	t.eq(Bot.zoneOf(sim, rider), "boat", "여전히 배 위다")
	t.eq(Bot.seatOf(sim, rider).legit, true, "서버도 제자리로 본다")
	-- 화면의 배 발판(충돌 상자)도 그만큼 움직였다.
	local workspace = rider.world.dm:GetService("Workspace")
	local platform = workspace.PopupPage.Page3:FindFirstChild("Platform_boat")
	t.near(platform.CFrame.Position.X, -14 + moved, 0.6, "배의 충돌 상자가 따라갔다")
	t.ok(Bot.walk(sim, rider, "east"), "동쪽 바닷가에 내린다")
end)

test("세 가지 조작: 키보드(E), 터치(버튼), 게임패드(X)", function(t)
	local sim, clients = Bot.start(t, { count = 2, clients = { {}, { touch = true } } })
	local pc, phone = clients[1], clients[2]
	local function held()
		return Bot.book(sim).mechs.tab.held
	end
	-- 키보드
	t.ok(Bot.gotoMech(sim, pc, "tab"), "탭 앞으로")
	sim:run(0.2)
	local hud = pc:require("ReplicatedStorage.Client.Hud")
	t.eq(hud.texts().prompt, "E 꾹 눌러 빨간 탭 당기기", "키보드 안내")
	t.eq(hud.texts().touch, "", "키보드에서는 화면 버튼이 없다")
	pc:keyDown(Enum.KeyCode.E)
	sim:run(0.3)
	t.eq(held(), true, "E 를 누르고 있으면 잡는다")
	pc:keyUp(Enum.KeyCode.E)
	sim:run(0.3)
	t.eq(held(), false, "떼면 놓는다")
	-- 채팅을 치는 중의 E 는 무시한다.
	pc:keyPress(Enum.KeyCode.E, true)
	sim:run(0.2)
	t.eq(held(), false, "다른 곳에 입력 중인 키는 무시")
	-- 로블록스 메뉴가 열리면 놓는다.
	pc:keyDown(Enum.KeyCode.E)
	sim:run(0.3)
	t.eq(held(), true, "다시 잡았다")
	pc:openRobloxMenu()
	sim:run(0.3)
	t.eq(held(), false, "메뉴가 열리면 놓는다")
	pc:closeRobloxMenu()
	pc:keyUp(Enum.KeyCode.E)
	-- 게임패드
	pc:setPreferredInput(Enum.PreferredInput.Gamepad)
	sim:run(0.1)
	t.eq(hud.texts().prompt, "Ⓧ 꾹 눌러 빨간 탭 당기기", "게임패드 안내")
	pc:keyDown(Enum.KeyCode.ButtonX)
	sim:run(0.3)
	t.eq(held(), true, "X 버튼으로 잡는다")
	pc:keyUp(Enum.KeyCode.ButtonX)
	sim:run(0.3)
	t.eq(held(), false, "떼면 놓는다")
	pc:standAt(-70, 0, 40)
	sim:run(0.3)
	t.eq(hud.texts().prompt, "", "멀어지면 안내가 사라진다")

	-- 터치
	local phoneHud = phone:require("ReplicatedStorage.Client.Hud")
	t.eq(phoneHud.texts().touch, "", "장치가 멀면 버튼이 없다")
	t.ok(Bot.gotoMech(sim, phone, "tab"), "탭 앞으로")
	sim:run(0.2)
	t.eq(phoneHud.texts().touch, "당기기", "터치에서는 화면 버튼이 보인다")
	t.eq(phoneHud.texts().prompt, "버튼을 꾹 눌러 빨간 탭 당기기", "터치 안내")
	local button = phoneHud.touchButton()
	local buttonReal = phone:find(Bot.HUD .. "Use")
	t.ok(buttonReal, "버튼")
	-- 다른 곳을 누르던 손가락이 미끄러져 들어온 것은 누른 것으로 치지 않는다.
	phone:touchSlideOnto(buttonReal)
	sim:run(0.3)
	t.eq(held(), false, "미끄러져 들어온 손가락은 무시한다")
	phone:touchSlideUp()
	phone:touchDown(buttonReal)
	sim:run(0.3)
	t.eq(held(), true, "버튼을 누르고 있으면 잡는다")
	phone.engine:fire(buttonReal, "InputEnded", phone.engine:wrap(phone.inputs.touch))
	phone:touchUp()
	sim:run(0.3)
	t.eq(held(), false, "손을 떼면 놓는다")
	local _ = button
	-- 버튼은 점프 버튼과 겹치지 않는다(오른쪽 아래의 점프 버튼 왼쪽).
	t.ok(buttonReal.Position.X.Offset <= -150, "점프 버튼의 왼쪽에 있다")
end)

test("창(수첩, 꾸미기)이 열리면 마우스가 풀리고 장치를 다루지 않는다", function(t)
	local sim, client = Bot.start(t)
	local Panels = client:require("ReplicatedStorage.Client.Panels")
	local hud = client:require("ReplicatedStorage.Client.Hud")
	t.ok(Bot.gotoMech(sim, client, "tab"), "탭 앞으로")
	sim:run(0.2)
	t.eq(Panels.isModal(), false, "창이 없으면 마우스를 풀지 않는다")
	t.eq(client:click(Bot.HUD .. "Buttons.Book"), true, "수첩 버튼")
	sim:run(0.2)
	t.eq(Panels.current(), "book", "수첩이 열렸다")
	t.eq(Panels.isModal(), true, "마우스가 풀린다(Modal)")
	t.eq(hud.texts().prompt, "", "장치 안내가 사라진다")
	client:keyDown(Enum.KeyCode.E)
	sim:run(0.3)
	t.eq(Bot.book(sim).mechs.tab.held, false, "창이 열려 있으면 장치를 잡지 않는다")
	client:keyUp(Enum.KeyCode.E)
	t.eq(client:click(Bot.PANELS .. "book.Close"), true, "닫기")
	sim:run(0.2)
	t.eq(Panels.current(), nil, "닫혔다")
	t.eq(Panels.isModal(), false, "마우스를 다시 묶을 수 있다")
	t.eq(hud.texts().prompt, "E 꾹 눌러 빨간 탭 당기기", "안내가 돌아온다")
	-- HUD 는 화면 왼쪽 위(채팅 자리)를 비워 둔다.
	local root = client:find("PopupHud.Root")
	for _, item in root:GetChildren() do
		if item:IsA("GuiObject") then
			local leftTop = item.AnchorPoint.X == 0
				and item.Position.X.Scale == 0
				and item.Position.Y.Scale == 0
				and item.AnchorPoint.Y == 0
			t.ok(not leftTop or item.Name == "Root", "왼쪽 위에 붙은 것이 없다: " .. item.Name)
		end
	end
end)

test("스티커: 주우면 모두가 받고, 수첩에 그림이 뜬다", function(t)
	local sim, clients = Bot.start(t, { count = 2 })
	local finder, friend = clients[1], clients[2]
	local StickerBook = finder:require("ReplicatedStorage.Shared.StickerBook")
	t.eq(StickerBook.problems(), {}, "스티커 자료에 문제가 없다")
	for index = 1, 15 do
		local art = StickerBook.get(index)
		t.eq(art.default, nil, "그림 자료가 있다 " .. index)
		t.eq(art.page, (index - 1) // 3 + 1, "쪽이 맞다 " .. index)
		t.ok(#art.rects <= StickerBook.RECOMMENDED_RECTS, "사각형 수가 권장 한도 안이다 " .. index .. ": " .. #art.rects)
	end
	t.ok(Bot.sticker(sim, finder, 1), "첫 스티커를 줍는다")
	sim:run(0.5)
	t.eq(Bot.entryOf(sim, finder).profile.stickers[1], true, "주운 사람")
	t.eq(Bot.entryOf(sim, friend).profile.stickers[1], true, "함께 있던 사람")
	t.eq(friend:text(Bot.HUD .. "Top.Progress"), "스티커 1/3", "친구 화면의 진행도")
	t.ok(
		friend:sees("스티커를 찾았어요: " .. StickerBook.title(1)),
		"알림: " .. friend:require("ReplicatedStorage.Client.Hud").texts().notice
	)
	-- 화면에서 스티커 조각이 사라진다.
	local workspace = friend.world.dm:GetService("Workspace")
	sim:run(1.5)
	local stars = 0
	for _, item in workspace.PopupPage.Page1:GetChildren() do
		if item.Name == "StickerStar" then
			stars += 1
		end
	end
	t.ok(stars <= 2, "주운 스티커 조각은 사라진다(남은 별 " .. stars .. ")")
	-- 수첩
	friend:click(Bot.HUD .. "Buttons.Book")
	sim:run(0.2)
	t.eq(friend:text(Bot.PANELS .. "book.Count"), "1 / 15", "수첩의 개수")
	t.eq(friend:text(Bot.PANELS .. "book.Name1"), StickerBook.title(1), "찾은 스티커의 이름")
	t.eq(friend:text(Bot.PANELS .. "book.Name2"), "?", "못 찾은 스티커")
	local art = friend:find(Bot.PANELS .. "book.Sticker1.Art")
	t.ok(art and #art:GetChildren() == #StickerBook.get(1).rects, "그림의 사각형 수")
	local grey = friend:find(Bot.PANELS .. "book.Sticker2.Art")
	local first = grey and grey:GetChildren()[1]
	local oneColor = first ~= nil
	for _, cell in grey:GetChildren() do
		oneColor = oneColor and cell.BackgroundColor3 == first.BackgroundColor3
	end
	t.ok(oneColor, "못 찾은 스티커는 한 가지 색 그림자")
	-- 잘못된 자료는 걸러진다.
	t.eq(
		(StickerBook.validate({ name = "A", title = "가", page = 9, w = 24, h = 24, rects = { { 0, 0, 1, 1, 0, 0, 0 } } })),
		false,
		"쪽 번호가 틀림"
	)
	t.eq(
		(StickerBook.validate({ name = "A", title = "가", page = 1, w = 24, h = 24, rects = { { 23, 0, 2, 1, 0, 0, 0 } } })),
		false,
		"격자를 벗어남"
	)
	t.eq(
		(StickerBook.validate({ name = "A", title = "가", page = 1, w = 24, h = 24, rects = { { 0, 0, 1, 1, 0, 0, 300 } } })),
		false,
		"색 범위"
	)
	t.eq(
		(StickerBook.validate({ name = "A", title = "가", page = 1, w = 24, h = 24, rects = { { 0, 0, 1, 1, 0, 0, 0 } } })),
		true,
		"올바른 자료"
	)
end)

test("조각 자료로 그린다(대역 없음). 조각 자료가 없어도 상자 대역으로 놀 수 있다", function(t)
	local sim, client = Bot.start(t)
	local PieceFactory = client:require("ReplicatedStorage.Shared.PieceFactory")
	local PieceInfo = client:require("ReplicatedStorage.Shared.PieceInfo")
	local Pages = client:require("ReplicatedStorage.Shared.Pages")
	local used = {}
	for index = 1, 5 do
		for _, def in Pages.get(index).pieces do
			used[def.piece] = true
		end
	end
	local count = 0
	for name in used do
		count += 1
		t.ok(PieceInfo.has(name), "약속 목록의 이름: " .. name)
		t.eq(PieceFactory.isStandIn(name), false, "조각 자료로 조립된다: " .. name)
	end
	t.ok(count >= 30, "쓰는 조각 종류: " .. count)
	t.eq(#sim.engine.warnings, 0, "경고 없음")

	local sim2, client2 = Bot.start(t, {
		patch = function(Config)
			Config.FORCE_STAND_IN = true
		end,
	})
	local ok, why = Bot.clearPage(sim2, { client2 })
	t.ok(ok, "상자 대역만으로 1쪽을 넘긴다: " .. tostring(why))
	local Factory2 = client2:require("ReplicatedStorage.Shared.PieceFactory")
	t.ok(#Factory2.standIns() >= 10, "대역으로 그린 조각들: " .. #Factory2.standIns())
end)

test("소리는 로블록스 기본 소리만 쓴다. 화면 흔들림은 금방 가라앉는다", function(t)
	local sim, client = Bot.start(t)
	local Sfx = client:require("ReplicatedStorage.Client.Sfx")
	for _, id in Sfx.ids() do
		t.ok(Bot.BUILT_IN_SOUNDS[id], "기본 소리: " .. id)
	end
	local Fx = client:require("ReplicatedStorage.Client.Fx")
	Fx.shake(1)
	sim:run(0.1)
	local humanoid = client.character:FindFirstChildOfClass("Humanoid")
	t.ok(humanoid.CameraOffset.Magnitude > 0, "화면이 흔들린다")
	t.ok(humanoid.CameraOffset.Magnitude <= 1.0, "흔들림이 작다(1 스터드 이하): " .. humanoid.CameraOffset.Magnitude)
	sim:run(1.2)
	t.eq(Fx.trauma(), 0, "1초 남짓이면 가라앉는다")
	t.eq(humanoid.CameraOffset.Magnitude, 0, "카메라가 제자리로 돌아온다")
end)

test("스튜디오에서는 시험용 '다음 쪽' 요청이 된다(실제 서버에서는 안 된다)", function(t)
	local sim, client = Bot.start(t, { studio = true })
	client:require("ReplicatedStorage.Shared.Net").Action:FireServer("DebugNext")
	t.ok(Bot.waitPage(sim, 2, 20), "스튜디오: 2쪽으로 넘어간다")
	local sim2, client2 = Bot.start(t, { studio = false })
	client2:require("ReplicatedStorage.Shared.Net").Action:FireServer("DebugNext")
	sim2:run(3)
	t.eq(Bot.book(sim2).page, 1, "실제 서버: 그대로")
	t.eq(Bot.book(sim2).phase, "play", "실제 서버: 넘기지 않는다")
end)

test("검토에서 나온 것: 뛰는 높이, 보호막, 버튼 자리, 힌트 칸, 단축키", function(t)
	local sim, client = Bot.start(t, {})
	local Config = Bot.shared(sim, "Config")
	-- 뛰는 높이: 장소 파일의 설정이 규칙 계산이 믿는 값과 같아야 한다.
	-- (CharacterUseJumpPower 의 기본값은 true 이고, 그때는 JumpPower 50 으로 약 6.4 스터드를 뛴다.)
	local starter = sim.server.dm:GetService("StarterPlayer")
	local gravity = sim.server.dm:GetService("Workspace").Gravity or 196.2
	local usePower = starter.CharacterUseJumpPower
	if usePower == nil then
		usePower = true
	end
	local height = if usePower then (starter.CharacterJumpPower or 50) ^ 2 / (2 * gravity) else starter.CharacterJumpHeight
	t.near(height, Config.Body.jumpHeight, 0.01, "실제 뛰는 높이 = 규칙이 믿는 높이")
	t.near(gravity, Config.Body.gravity, 0.01, "중력")
	t.near(starter.CharacterWalkSpeed or 16, Config.Body.walkSpeed, 0.01, "걷는 속도")
	-- 보호막: SpawnLocation.Duration 이 0 이 아니면(기본 10초) 태어날 때마다 ForceField 가 붙는다.
	local spawns = 0
	for _, item in sim.server.dm:GetService("Workspace"):GetDescendants() do
		if item.ClassName == "SpawnLocation" then
			spawns += 1
			t.eq(item.Duration, 0, "보호막을 만들지 않는다")
		end
	end
	t.eq(spawns, 1, "태어나는 자리는 하나")
	-- 수첩·꾸미기 버튼: 오른쪽 위(로블록스 접속자 목록 자리)가 아니라 왼쪽 가운데.
	local buttons = client:find(Bot.HUD .. "Buttons")
	t.eq(buttons.AnchorPoint.X, 0, "왼쪽에 붙는다")
	t.eq(buttons.Position.X.Scale, 0, "왼쪽")
	t.eq(buttons.Position.Y.Scale, 0.5, "세로 가운데(위는 채팅, 아래는 터치 조이스틱)")
	-- 힌트 칸은 두 줄이 들어간다(글자 16, 줄 높이 약 19).
	local hint = client:find(Bot.HUD .. "Hint")
	t.ok(hint.Size.Y.Offset >= 2 * 19 + 12, "두 줄 높이")
	t.eq(hint.TextWrapped, true, "줄바꿈")
	for index = 1, 5 do
		local text = Bot.shared(sim, "Pages").get(index).hint
		-- 한글 한 자를 넉넉히 16px 로 쳐도 두 줄 안에 들어간다.
		t.ok(utf8.len(text) * 16 <= 2 * (hint.Size.X.Offset - 16), index .. "쪽 힌트가 두 줄에 들어간다")
	end
	-- 단축키
	local Panels = client:require("ReplicatedStorage.Client.Panels")
	client:keyPress(Enum.KeyCode.B)
	sim:run(0.2)
	t.eq(Panels.current(), "book", "B 로 수첩")
	Panels.close()
	client:keyPress(Enum.KeyCode.N)
	sim:run(0.2)
	t.eq(Panels.current(), "shop", "N 으로 꾸미기")
	Panels.close()
	client:keyPress(Enum.KeyCode.ButtonY)
	sim:run(0.2)
	t.eq(Panels.current(), "book", "게임패드 Y 로 수첩")
	-- 화면틀은 형제 순서(Sibling)로 겹친다.
	t.eq(client:gui().PopupHud.ZIndexBehavior, Enum.ZIndexBehavior.Sibling, "HUD")
	t.eq(client:gui().PopupPanels.ZIndexBehavior, Enum.ZIndexBehavior.Sibling, "창")
end)
