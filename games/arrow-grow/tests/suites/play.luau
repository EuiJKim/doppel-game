-- 실제 플레이 흐름을 통째로 돌려 본다: 서버와 클라이언트의 스크립트를 장소 파일에서 읽어 실행하고,
-- 가짜 마우스/터치/키 입력을 넣어 화면과 서버 자료가 기대대로 바뀌는지 본다.

local Check = require("../harness/Check")
local Sim = Check.Sim
local test = Check.test
local R = Sim.R
local Vector3, Enum = R.Vector3, R.Enum

local Bot = require("../harness/Bot")
local HUD = Bot.HUD
local BUILT_IN_SOUNDS = Bot.BUILT_IN_SOUNDS
local serverModule, entryOf, start = Bot.serverModule, Bot.entryOf, Bot.start
local layoutOf, faceStage, targetsFolder = Bot.layoutOf, Bot.faceStage, Bot.targetsFolder
local countChildren, buyUpgrades, shrink = Bot.countChildren, Bot.buyUpgrades, Bot.shrink

Check.group("플레이 흐름")

test("접속하면 맵, 활, 화면이 준비된다", function(t)
	local sim, client = start(t)
	sim:run(3)
	local Config = client:require("ReplicatedStorage.Shared.Config")

	-- 서버가 만든 맵
	local world = sim.server.dm:GetService("Workspace"):FindFirstChild("ArrowWorld")
	t.ok(world, "맵이 있다")
	for i = 1, Config.TIERS do
		local castle = world:FindFirstChild("Castle" .. i)
		t.ok(castle, "성 " .. i)
		local sign = castle and castle:FindFirstChild("Sign")
		local gui = sign and sign:FindFirstChild("SignGui")
		t.ok(gui and #gui:GetChildren() == 2, "성 안내판 " .. i)
	end
	t.ok(world:FindFirstChild("Spawn"), "시작 지점")
	t.ok(world:FindFirstChild("Ground") and world.Ground:FindFirstChild("Grass"), "땅")
	local lighting = sim.server.dm:GetService("Lighting")
	t.ok(lighting:FindFirstChildOfClass("Atmosphere"), "하늘 분위기")
	t.eq(lighting.LightingStyle, Enum.LightingStyle.Realistic, "또렷한 그림자를 쓰는 조명 방식")
	t.eq(lighting.PrioritizeLightingQuality, true, "조명 품질 우선")
	local partCount, torches = 0, 0
	local wallZ = layoutOf(client).WALL_Z
	for _, item in world:GetDescendants() do
		if item:IsA("BasePart") then
			partCount += 1
			if not item.Anchored then
				t.fail("고정되지 않은 맵 조각: " .. item:GetFullName())
			end
			local size = item.Size
			if math.max(size.X, size.Y, size.Z) > 2048 then
				t.fail("한 변이 2048을 넘는 맵 조각: " .. item:GetFullName())
			end
			if item.Name == "TorchHolder" then
				torches += 1
				t.near(item.CFrame.Position.Z - size.Z / 2, wallZ, 1e-3, "횃불 받침은 성벽 앞면에 붙어 있다")
			end
		end
	end
	t.between(partCount, 300, 2050, "맵 조각 수(세 섬까지)")
	t.eq(torches, Config.TIERS * 2, "횃불은 성문 양옆에 하나씩")

	-- 순위표, 다른 사람에게 보이는 표시, 활
	local stats = client.serverPlayer:FindFirstChild("leaderstats")
	t.ok(stats, "순위표")
	t.eq(stats and stats["화살"].Value, 1, "가장 높은 화살 번호")
	t.eq(stats and stats["환생"].Value, 0, "환생 횟수")
	t.eq(client.serverPlayer:GetAttribute("ArrowTier"), 1, "화살 등급 표시")
	t.eq(client.serverPlayer:GetAttribute("ArrowSkin"), "default", "스킨 표시")
	t.eq(client.serverPlayer:GetAttribute("ArrowRate"), 2, "발사 빠르기 표시")
	local bow = client.serverCharacter:FindFirstChildOfClass("Tool")
	t.ok(bow and bow:FindFirstChild("Handle"), "캐릭터가 활을 들고 있다")
	t.eq(bow and bow.Name, "활", "활 이름")
	t.eq(countChildren(client.serverCharacter, "활"), 1, "활은 하나만")

	-- 클라이언트 화면
	t.eq(client:text(HUD .. "Resources.Gold"), "0", "골드")
	t.eq(client:text(HUD .. "ArrowCard.ArrowName"), "1. 나무 화살", "든 화살 이름")
	t.ok(string.find(client:text(HUD .. "ArrowCard.ArrowStats"), "피해 10", 1, true), "피해 표시")
	t.eq(client:text(HUD .. "Hint"), "1번 성문을 겨누고 마우스 왼쪽 버튼을 누르고 있으세요", "첫 안내")
	t.eq(client:find(HUD .. "Target").Visible, true, "1번 성 앞에서 시작하므로 목표 체력이 바로 보인다")
	t.near(client:position().X, layoutOf(client).stageX(1), 9, "1번 성 앞에서 시작한다")
	client:moveTo(0, 60)
	sim:run(0.3)
	t.eq(client:find(HUD .. "Target").Visible, false, "성 앞이 아니면 목표 체력은 숨긴다")
	t.eq(client:find(HUD .. "UpgradePanel").Visible, false, "강화 창은 닫혀 있다")
	t.eq(client:find(HUD .. "SkinPanel").Visible, false, "스킨 창은 닫혀 있다")
	t.eq(client:find(HUD .. "StudioTools").Visible, true, "스튜디오에서는 시험 도구가 보인다")
	t.eq(client:find("ArrowHud.FireButton").Visible, false, "마우스 기기에서는 발사 버튼이 없다")
	t.eq(client:find(HUD .. "Toasts.SaveWarning").Visible, false, "저장 경고 없음")
	t.eq(client.world.coreGui.Backpack, false, "도구 칸 화면을 껐다")

	-- 내 화면에만 있는 성문 문짝: 다섯 성 모두 닫혀 있고 보스는 없다
	local targets = targetsFolder(client)
	t.ok(targets, "목표 폴더")
	for i = 1, Config.TIERS do
		local door = targets and targets:FindFirstChild("Door" .. i)
		t.ok(door, "문짝 " .. i)
		t.ok(door and countChildren(door, "Cell") >= 6, "문짝 조각 " .. i)
		t.eq(door and countChildren(door, "Band"), 2, "쇠띠 " .. i)
		t.eq(targets and targets:FindFirstChild("Boss" .. i), nil, "보스는 아직 없다 " .. i)
	end
	t.eq(sim.server.dm:GetService("Workspace"):FindFirstChild("ArrowTargets"), nil, "문짝과 보스는 서버에 만들지 않는다")
end)

-- 첫 보스를 이미 잡아 본 사람으로 바꾼다. 처음 온 사람의 선물(첫 명중 폭풍, 깔린 보스)은 audit2 에서 따로 본다.
local function notFirst(entry)
	entry.profile.kills[1] = 1
	entry.session.greeted = 1
end

test("누르고 있으면 공격 속도대로 화살이 나가고 성문이 깎인다", function(t)
	local sim, client = start(t)
	local Layout = layoutOf(client)
	local entry = entryOf(sim, client)
	notFirst(entry)
	faceStage(client, 1)
	sim:run(0.3)
	t.eq(client:find(HUD .. "Target").Visible, true, "성 앞에 서면 목표 체력이 보인다")
	t.eq(client:text(HUD .. "Target.Title"), "1. 나무 성문", "목표 이름")
	t.eq(client:text(HUD .. "Target.Hp"), "300 / 300", "목표 체력")
	t.eq(client:text(HUD .. "Target.Sub"), "성문을 부수면 보스가 나옵니다", "목표 설명")

	client:mouseDown()
	sim:run(5)
	local sent = client.world.stats.sent.Shoot or 0
	t.between(sent, 10, 11, "5초 동안 쏜 화살(1초에 2발)")
	t.eq(client.serverPlayer:GetAttribute("ArrowFiring"), true, "쏘는 중 표시")
	t.ok(typeof(client.serverPlayer:GetAttribute("ArrowAim")) == "Vector3", "조준점 표시")

	-- 겨눈 쪽을 바라본다
	local look = client:root().CFrame.LookVector
	local toGate = (Vector3.new(Layout.stageX(1), 3, Layout.WALL_Z) - client:position()).Unit
	t.ok(look:Dot(Vector3.new(toGate.X, 0, toGate.Z).Unit) > 0.99, "캐릭터가 성문 쪽을 본다")
	t.eq(client.character:FindFirstChildOfClass("Humanoid").AutoRotate, false, "쏘는 동안은 조준 방향을 유지")

	-- 떼면 멈춘다
	client:mouseUp()
	local before = client.world.stats.sent.Shoot
	sim:run(2)
	t.eq(client.world.stats.sent.Shoot, before, "버튼을 떼면 더 나가지 않는다")
	t.eq(client.serverPlayer:GetAttribute("ArrowFiring"), false, "쏘는 중 표시가 꺼진다")
	t.eq(client.character:FindFirstChildOfClass("Humanoid").AutoRotate, true, "자동 회전을 되돌린다")
	t.ok((client.world.stats.sounds["rbxasset://sounds/action_jump.mp3"] or 0) >= 10, "발사 소리")

	local hits = client.world.stats.received.Hit or 0
	t.eq(hits, client.world.stats.sent.Shoot, "쏜 화살마다 결과가 돌아온다")
	local gateHp = entry.session.gateHp[1]
	t.between(gateHp, 300 - hits * 20, 300 - hits * 10, "서버의 성문 체력(치명타는 2배)")
	local hp, maxHp, isBoss = client:require("ReplicatedStorage.Client.ClientState").target(1)
	t.eq(hp, gateHp, "화면이 아는 체력 = 서버의 체력")
	t.eq(maxHp, 300, "최대 체력")
	t.eq(isBoss, false, "아직 성문")
	t.eq(client:text(HUD .. "Target.Hp"), string.format("%d / 300", gateHp), "화면의 체력 글자")
	t.eq(client:text(HUD .. "Resources.Gold"), tostring(entry.profile.gold), "조각 골드가 전체 상태 없이도 바로 보인다")
	t.eq(client.world.stats.received.Sync, 1, "성문을 깎는 동안에는 전체 상태를 다시 보내지 않는다")

	-- 조각이 체력에 맞게 떨어져 나갔다
	local door = targetsFolder(client):FindFirstChild("Door1")
	local planks = countChildren(door, "Cell")
	local Formulas = client:require("ReplicatedStorage.Shared.Formulas")
	t.eq(planks, 18 - Formulas.cellsGone(18, gateHp, 300), "남은 조각 수")
end)

test("성문을 부수면 보스가 나오고, 보스는 잡히면 바로 다시 나온다", function(t)
	local sim, client = start(t)
	local Config = client:require("ReplicatedStorage.Shared.Config")
	local ClientState = client:require("ReplicatedStorage.Client.ClientState")
	local entry = entryOf(sim, client)
	faceStage(client, 1)
	client:mouseDown()

	t.ok(
		sim:runUntil(function()
			return client:state().profile.gates[1] == true
		end, 30),
		"성문이 부서진다"
	)
	local targets = targetsFolder(client)
	t.eq(targets:FindFirstChild("Door1"), nil, "문짝이 사라진다")
	t.ok(targets:FindFirstChild("Boss1"), "보스가 나온다")
	t.ok(client:sees("나무 성문 돌파!"), "돌파 알림")
	t.eq(entry.profile.gates[1], true, "서버 기록")
	t.eq(entry.dirty, true, "저장할 것이 생겼다")
	local _, _, isBoss = ClientState.target(1)
	t.eq(isBoss, true, "이제 목표는 보스")
	t.eq(client:text(HUD .. "Hint"), "성문에서 나온 보스를 쓰러뜨리세요", "안내가 바뀐다")

	-- 보스를 겨눠 잡는다
	faceStage(client, 1)
	sim:run(0.2)
	t.eq(client:text(HUD .. "Target.Title"), "1. 통나무 대장", "목표 이름이 보스로")
	-- 처음 온 사람의 첫 보스는 꼭 준다(그 전에는 25%, 8마리였다)
	t.eq(client:text(HUD .. "Target.Sub"), "첫 보스가 꼭 강철 화살을 줍니다!", "드롭 안내가 참말이다")
	local firstBoss = targets:FindFirstChild("Boss1")

	t.ok(
		sim:runUntil(function()
			return client:state().profile.kills[1] >= 1
		end, 40),
		"보스를 잡는다"
	)
	local profile = client:state().profile
	t.ok(profile.gold >= Config.Stages[1].gold, "골드를 받는다")
	t.ok(profile.mats[1] >= 1, "재료를 받는다")
	t.ok((client.world.stats.received.Loot or 0) >= 1, "전리품 소식이 온다")
	t.ok(client:find(HUD .. "Gain").Visible, "얻은 것을 보여 준다")
	t.ok(string.find(client:text(HUD .. "Gain"), "나무 조각 +", 1, true), "얻은 재료 글자")
	sim:run(6) -- 첫 보스가 꼭 새 화살을 주므로 성이 무너지고, 새 보스는 그 뒤에 선다
	local hp, maxHp = ClientState.target(1)
	t.ok(hp > 0 and hp <= maxHp, "보스가 바로 다시 나와 있다(체력이 다시 찼다)")
	t.ok(entry.session.bossHp[1] > 0, "서버의 보스 체력도 다시 찼다")
	local newBoss = targets:FindFirstChild("Boss1")
	t.ok(newBoss and newBoss ~= firstBoss, "새 보스 모형이 선다")
	t.eq(countChildren(targets, "Boss1"), 1, "보스 모형은 하나만")

	-- 계속 잡으면 늦어도 천장(8마리)에서 강철 화살이 나온다
	t.ok(
		sim:runUntil(function()
			return client:state().profile.owned[2] == true
		end, 200),
		"강철 화살을 얻는다"
	)
	profile = client:state().profile
	t.ok(profile.kills[1] <= Config.Stages[1].pity, "천장 안에 얻는다")
	t.eq(profile.equipped, 2, "새 화살을 바로 든다")
	t.eq(client:text(HUD .. "ArrowCard.ArrowName"), "2. 강철 화살", "화면의 화살 이름")
	t.ok(client:sees("2. 강철 화살!"), "획득 알림")
	t.eq(client.serverPlayer:GetAttribute("ArrowTier"), 2, "다른 사람에게 보이는 화살 등급")
	t.eq(client.serverPlayer.leaderstats["화살"].Value, 2, "순위표의 화살")
	client:mouseUp()
	entry.profile.gold, entry.profile.mats[1], entry.profile.mats[2] = 0, 0, 0 -- 살 것이 없을 때의 안내를 본다
	client:require("ReplicatedStorage.Shared.Net").Ready:FireServer()
	sim:run(1)
	t.eq(client:text(HUD .. "Hint"), "강철 화살로 2번 성문을 부술 수 있습니다", "다음 목표 안내")

	-- 클라이언트가 아는 자료와 서버 자료가 같다
	sim:run(0.5)
	Bot.sameProfile(t, client, entry, "양쪽 자료 일치")
end, 20)

test("화살 등급이 낮으면 튕기고, 빗나가면 아무 일도 없다", function(t)
	local sim, client = start(t)
	local Layout = layoutOf(client)
	local entry = entryOf(sim, client)

	-- 나무 화살로 2번 성문
	faceStage(client, 2)
	sim:run(0.3)
	t.eq(client:text(HUD .. "Target.Sub"), "강철 화살 이상이 있어야 피해를 줄 수 있습니다", "등급 부족 안내")
	client:mouseDown()
	sim:run(3)
	client:mouseUp()
	sim:run(0.3)
	t.eq(entry.session.gateHp[2], 3900, "피해가 들어가지 않는다")
	t.ok((client.world.stats.received.Hit or 0) >= 5, "튕겼다는 결과는 온다")
	t.ok(client:sees("강철 화살 이상이 필요합니다"), "튕김 알림")
	t.ok((client.world.stats.sounds["rbxasset://sounds/action_jump_land.mp3"] or 0) >= 5, "튕기는 소리")
	t.eq(
		client.world.stats.sounds["rbxasset://sounds/action_footsteps_plastic.mp3"],
		nil,
		"발소리(이어지는 긴 소리)는 쓰지 않는다"
	)
	local toasts = 0
	for _, text in client:visibleTexts() do
		if string.find(text, "튕겨 나갑니다", 1, true) then
			toasts += 1
		end
	end
	t.eq(toasts, 1, "같은 알림을 쏟아 내지 않는다")

	-- 하늘로 쏘기
	local received = client.world.stats.received.Hit
	client:moveTo(Layout.stageX(1), 0)
	client:aimAt(Vector3.new(Layout.stageX(1), 300, 0))
	client:mouseDown()
	sim:run(2)
	client:mouseUp()
	sim:run(0.3)
	t.eq(client.world.stats.received.Hit, received, "빗나간 화살에는 결과가 없다")
	t.eq(entry.session.gateHp[1], 300, "성문은 멀쩡하다")
	t.eq(entry.profile.gold, 0, "받은 것도 없다")
	t.near(entry.profile.wear, 5, 1, "빗나가도 쏜 만큼 활시위는 닳는다")
end)

test("서버는 너무 빠른 화살과 잘못된 요청을 버린다", function(t)
	local sim, client = start(t)
	local Layout = layoutOf(client)
	local Net = client:require("ReplicatedStorage.Shared.Net")
	local entry = entryOf(sim, client)
	notFirst(entry)
	client:moveTo(Layout.stageX(1), 0)
	sim:run(0.2)
	local x, y, z = Layout.targetCenter(1, false)
	local aim = Vector3.new(x, y, z)

	-- 1초 동안 300발을 보낸다(정상은 2발)
	for frame = 1, 60 do
		for n = 1, 5 do
			Net.Shoot:FireServer(frame * 10 + n, aim)
		end
		sim:run(1 / 60)
	end
	sim:run(0.5)
	local hits = client.world.stats.received.Hit or 0
	t.between(hits, 3, 7, "받아들인 화살 수(처음 여유 3발 + 1초에 2.3발)")
	t.ok(entry.session.gateHp[1] >= 300 - 7 * 20, "성문 피해도 그만큼만")

	-- 잘못된 값들: 오류 없이 무시한다
	local hpBefore = entry.session.gateHp[1]
	sim:run(3)
	Net.Shoot:FireServer("abc", aim)
	Net.Shoot:FireServer(1, "not a vector")
	Net.Shoot:FireServer(1, nil)
	Net.Shoot:FireServer(nil, nil)
	Net.Shoot:FireServer(1, Vector3.new(0 / 0, 0, 0))
	Net.Shoot:FireServer(1, Vector3.new(1e9, 0, 0))
	Net.Shoot:FireServer(0 / 0, aim)
	Net.Shoot:FireServer({}, {})
	Net.Action:FireServer(nil)
	Net.Action:FireServer(123)
	Net.Action:FireServer("Enhance", "x")
	Net.Action:FireServer("Enhance", 99)
	Net.Action:FireServer("Enhance", { 1 })
	Net.Action:FireServer("Equip", 5)
	Net.Action:FireServer("Skin", "rainbow")
	Net.Action:FireServer("Skin", 5)
	Net.Action:FireServer("BuySkin", 5)
	Net.Action:FireServer("BuySkin", "ember")
	Net.Action:FireServer("NoSuchAction")
	Net.Action:FireServer("Storm")
	Net.Action:FireServer("Storm", 10)
	Net.Action:FireServer("Equip", 11)
	Net.Action:FireServer("Enhance", 0 / 0)
	Net.Shoot:FireServer(7, aim, true, { storm = true, damage = 1e9 }) -- 덧붙인 주장은 읽지 않는다
	Net.Ready:FireServer("extra", 1, 2)
	sim:run(0.5)
	t.ok(entry.session.gateHp[1] >= hpBefore - 20, "제대로 된 한 발만 제 피해를 주고, 잘못된 화살은 피해가 없다")
	t.eq(entry.session.stormEnd, 0, "폭풍을 주장할 수 없다")
	t.eq(entry.profile.stormLv, 0, "잠긴 폭풍 강화는 살 수 없다")

	-- "상태를 달라"는 요청을 마구 보내도 전체 상태는 잠깐에 한 번만 보내 준다
	sim:run(3)
	local syncBefore = client.world.stats.received.Sync or 0
	for _ = 1, 300 do
		Net.Ready:FireServer()
	end
	sim:run(0.5)
	t.between((client.world.stats.received.Sync or 0) - syncBefore, 0, 1, "되풀이 요청에는 상태를 한 번만 보낸다")
	t.eq(entry.profile.equipped, 1, "가지지 않은 화살을 들 수 없다")
	t.eq(entry.profile.skin, "default", "가지지 않은 스킨을 쓸 수 없다")
	t.eq(entry.profile.enh[1], 0, "재료 없이 강화할 수 없다")

	-- 강화 요청을 한꺼번에 500번 보내도 재료만큼만 된다
	entry.profile.mats[1] = 6 -- 2 + 4: 2강까지
	for _ = 1, 500 do
		Net.Action:FireServer("Enhance", 1)
	end
	sim:run(1)
	t.eq(entry.profile.enh[1], 2, "재료만큼만 강화된다")
	t.eq(entry.profile.mats[1], 0, "재료가 음수가 되지 않는다")
end)

test("강화 창과 스킨 창", function(t)
	local sim, client = start(t)
	local entry = entryOf(sim, client)
	local panel = HUD .. "UpgradePanel."
	local list = panel .. "List."

	-- 성 구역 안에 서 있으면 목표 체력이 보인다
	faceStage(client, 1)
	sim:run(0.5)
	t.eq(client:find(HUD .. "Hint").Visible, true, "창이 닫혀 있으면 아래 안내 글이 보인다")
	t.eq(client:find(HUD .. "Resources").Visible, true, "가진 것이 보인다")
	t.eq(client:find(HUD .. "Target").Visible, true, "목표 체력이 보인다")
	client:keyPress(Enum.KeyCode.E)
	sim:run(0.5)
	t.eq(client:find(HUD .. "UpgradePanel").Visible, true, "E 키로 강화 창이 열린다")
	t.eq(client:find(HUD .. "Hint").Visible, false, "창이 열려 있는 동안에는 아래 안내 글을 감춘다(겹치지 않게)")
	t.eq(client:find(HUD .. "Resources").Visible, false, "창과 겹치는 '가진 것' 표시도 감춘다")
	t.eq(client:find(HUD .. "Target").Visible, false, "창과 겹치는 목표 체력도 감춘다")
	t.eq(client:text(panel .. "Gold"), "가진 골드 0", "가진 골드는 창 머리에 나온다")
	t.eq(client:click(panel .. "Close"), true, "닫기 버튼")
	sim:run(0.5)
	t.eq(client:find(HUD .. "UpgradePanel").Visible, false, "닫기 버튼으로 닫힌다")
	t.eq(client:find(HUD .. "Hint").Visible, true, "닫으면 안내 글이 다시 보인다")
	t.eq(client:find(HUD .. "Resources").Visible, true, "가진 것도 다시 보인다")
	t.eq(client:find(HUD .. "Target").Visible, true, "목표 체력도 다시 보인다")
	client:keyPress(Enum.KeyCode.E)
	t.eq(client:text(list .. "Arrow1.Title"), "나무 화살", "가진 화살")
	t.eq(client:text(list .. "Arrow1.Info"), "피해 10 → 12 (×1갈래)", "강화 효과")
	t.eq(client:text(list .. "Arrow1.Cost"), "나무 조각 0/2", "강화 비용")
	t.eq(client:text(list .. "Arrow1.Secondary"), "장착 중", "든 화살 표시")
	t.eq(client:text(list .. "Arrow2.Title"), "강철 화살 (아직 없음)", "없는 화살")
	t.eq(client:text(list .. "Arrow2.Info"), "1번 성의 통나무 대장이 처음에는 꼭 떨어뜨립니다", "얻는 곳 안내")
	t.eq(client:find(list .. "Arrow2.Primary").Visible, false, "없는 화살은 강화 버튼이 없다")
	t.eq(client:text(list .. "Speed.Title"), "공격 속도 Lv 0/24", "공격 속도")
	t.eq(client:text(list .. "Speed.Info"), "1초에 2.00발 → 2.25발", "공격 속도 효과")
	t.eq(client:text(list .. "Speed.Cost"), "골드 30", "공격 속도 비용")
	t.eq(client:text(list .. "Crit.Info"), "확률 5% → 8% (맞으면 피해 2배)", "치명타 효과")
	t.eq(client:click(list .. "Arrow1.Primary"), false, "재료가 없으면 눌러지지 않는다")
	t.eq(client:click(list .. "Speed.Primary"), false, "골드가 없으면 눌러지지 않는다")
	t.eq(client:text(list .. "Storm.Title"), "폭풍 길이 Lv 0/10", "폭풍 길이")
	t.eq(client:text(list .. "Storm.Info"), "3번 성문을 부수면 열립니다 (지금 5.0초)", "잠긴 폭풍 강화")
	t.eq(client:find(list .. "Storm.Primary").Visible, false, "잠겨 있으면 버튼이 없다")
	local rows = {}
	for _, row in client:find(panel .. "List"):GetChildren() do
		if row:IsA("Frame") then
			table.insert(rows, row)
		end
	end
	table.sort(rows, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	t.eq(#rows, 19, "화살 열, 10번 너머 하나, 골드 강화 다섯, 수정 강화 셋")
	t.eq(client:find(list .. "Arrow11").Visible, false, "10번 너머의 줄은 얻은 뒤에 보인다")
	t.eq(
		{ rows[1].Name, rows[2].Name, rows[3].Name, rows[4].Name, rows[5].Name },
		{ "Arrow1", "Speed", "Crit", "Power", "Magnet" },
		"지금 쓰는 것이 위에"
	)
	t.eq(client:find(panel .. "List").CanvasSize.Y.Offset, 19 * 62, "굴리면 끝까지 볼 수 있다")
	t.eq(client:text(HUD .. "ArrowCard.UpgradeButton"), "강화 (E)", "살 것이 없을 때의 버튼 글자")

	-- 스튜디오 시험 도구로 골드와 재료를 받는다
	t.eq(client:click(HUD .. "StudioTools.DebugGold"), true, "시험 도구 버튼")
	sim:run(0.6) -- 화면의 골드는 0.25초 동안 세어 오른다
	t.eq(entry.profile.gold, 100000, "골드를 받았다")
	t.eq(client:text(HUD .. "Resources.Gold"), "10만", "화면의 골드")
	t.eq(client:text(panel .. "Gold"), "가진 골드 10만", "창 머리의 골드도 바뀐다")
	t.eq(client:text(HUD .. "Resources.Mat1.Count"), "100", "화면의 재료")
	t.eq(client:text(HUD .. "ArrowCard.UpgradeButton"), "강화 가능! (E)", "살 것이 있을 때의 버튼 글자")
	t.eq(client:text(list .. "Arrow1.Cost"), "나무 조각 100/2", "비용 표시가 바뀐다")

	t.eq(client:click(list .. "Arrow1.Primary"), true, "강화 버튼")
	sim:run(0.3)
	t.eq(entry.profile.enh[1], 1, "서버에서 강화됨")
	t.eq(entry.profile.mats[1], 98, "재료가 줄었다")
	t.eq(client:text(list .. "Arrow1.Title"), "나무 화살 +1", "강화 표시")
	t.eq(client:text(list .. "Arrow1.Info"), "피해 12 → 14 (×1갈래)", "다음 강화 효과")
	t.eq(client:text(HUD .. "ArrowCard.ArrowName"), "1. 나무 화살 +1", "아래 카드에도 반영")
	t.ok(string.find(client:text(HUD .. "ArrowCard.ArrowStats"), "피해 12", 1, true), "피해 표시 갱신")

	t.eq(client:click(list .. "Speed.Primary"), true, "공격 속도 버튼")
	t.eq(client:click(list .. "Crit.Primary"), true, "치명타 버튼")
	sim:run(0.3)
	t.eq(entry.profile.speedLv, 1, "공격 속도 1단계")
	t.eq(entry.profile.critLv, 1, "치명타 1단계")
	t.eq(entry.profile.gold, 100000 - 30 - 40, "골드가 줄었다")
	t.eq(client.serverPlayer:GetAttribute("ArrowRate"), 2.25, "다른 사람에게 보이는 발사 빠르기")

	-- 끝까지 올리면 '최고' (0강 -> 10강에는 재료가 110개 든다)
	client:click(HUD .. "StudioTools.DebugGold")
	sim:run(0.3)
	for _ = 1, 12 do
		client:click(list .. "Arrow1.Primary")
		sim:run(0.2)
	end
	t.eq(entry.profile.enh[1], 10, "10강")
	t.eq(client:text(list .. "Arrow1.Primary"), "최고", "더 올릴 수 없을 때")
	t.eq(client:text(list .. "Arrow1.Info"), "피해 30 (최고 강화)", "최고 강화 표시")
	t.eq(client:click(list .. "Arrow1.Primary"), false, "최고면 눌러지지 않는다")

	-- 다음 화살을 받아 장착을 바꿔 본다
	client:click(HUD .. "StudioTools.DebugArrow")
	sim:run(0.3)
	t.eq(entry.profile.equipped, 2, "새 화살을 든다")
	t.eq(client:text(list .. "Arrow2.Title"), "강철 화살", "이제 가진 화살")
	t.eq(client:text(list .. "Arrow2.Secondary"), "장착 중", "장착 표시")
	t.eq(client:click(list .. "Arrow2.Secondary"), false, "이미 든 화살은 눌러지지 않는다")
	t.eq(client:click(list .. "Arrow1.Secondary"), true, "예전 화살로 바꾼다")
	sim:run(0.3)
	t.eq(entry.profile.equipped, 1, "서버에서 바뀜")
	t.eq(client:text(HUD .. "ArrowCard.ArrowName"), "1. 나무 화살 +10", "화면 반영")

	-- 닫기, 스킨 창
	t.eq(client:click(panel .. "Close"), true, "닫기 버튼")
	t.eq(client:find(HUD .. "UpgradePanel").Visible, false, "닫힌다")
	t.eq(client:click(HUD .. "ArrowCard.SkinButton"), true, "스킨 버튼")
	t.eq(client:find(HUD .. "SkinPanel").Visible, true, "스킨 창이 열린다")
	local skins = HUD .. "SkinPanel.List."
	t.eq(client:text(skins .. "Skin_default.Button"), "사용 중", "기본 스킨")
	t.eq(client:text(skins .. "Skin_ember.Button"), "보스 보상", "보스 스킨")
	t.eq(client:text(skins .. "Skin_sky.Button"), "준비 중", "아직 팔지 않는 스킨")
	t.eq(client:click(skins .. "Skin_sky.Button"), false, "준비 중이면 눌러지지 않는다")
	t.eq(client:click(skins .. "Skin_ember.Button"), false, "보스 스킨은 살 수 없다")
	client:keyPress(Enum.KeyCode.E)
	t.eq(client:find(HUD .. "SkinPanel").Visible, false, "강화 창을 열면 스킨 창은 닫힌다")
	t.eq(client:find(HUD .. "UpgradePanel").Visible, true, "강화 창이 열린다")
	client:keyPress(Enum.KeyCode.K)
	t.eq(client:find(HUD .. "UpgradePanel").Visible, false, "K 키로 스킨 창으로 바뀐다")
	t.eq(client:find(HUD .. "SkinPanel").Visible, true, "스킨 창")
	client:keyPress(Enum.KeyCode.K)
	t.eq(client:find(HUD .. "SkinPanel").Visible, false, "K 키로 닫는다")

	-- 채팅을 치는 중(게임이 이미 쓴 입력)에는 단축키가 듣지 않는다
	client:keyPress(Enum.KeyCode.E, true)
	t.eq(client:find(HUD .. "UpgradePanel").Visible, false, "이미 쓰인 입력은 무시")

	-- 창이나 버튼 위를 누를 때는 화살이 나가지 않는다
	local before = client.world.stats.sent.Shoot or 0
	client:mouseDown(true)
	sim:run(1.5)
	client:mouseUp()
	t.eq(client.world.stats.sent.Shoot or 0, before, "화면 요소를 누를 때는 쏘지 않는다")

	-- 처음부터 다시
	client:click(HUD .. "StudioTools.DebugReset")
	sim:run(0.3)
	t.eq(entry.profile.gold, 0, "초기화")
	t.eq(client:text(HUD .. "ArrowCard.ArrowName"), "1. 나무 화살", "화면도 초기화")
end)

test("처음부터 끝까지: 열 성을 차례로 깨고 꼬리 스킨 둘까지 얻는다(체력을 줄인 설정)", function(t)
	local less = shrink(40)
	local sim, client = start(t, {
		patch = function(config)
			less(config)
			config.Stages[10].dropChance, config.Stages[10].pity = 0, 0 -- 10번에서 멈춘다(그 너머는 환생 시험에서 본다)
			config.Leap.two, config.Leap.three = 0, 0 -- 하나씩 오르는 차례를 본다. 운으로 뛰면 차례가 어긋난다
		end,
	})
	local _, Config = layoutOf(client)
	local Profile = client:require("ReplicatedStorage.Shared.Profile")
	local entry = entryOf(sim, client)
	for _, world in { sim.server, client.world } do
		sim.engine:requirePath(world, "ReplicatedStorage.Shared.Codex").PER_LINE = 0 -- 받을 골드를 손으로 셀 수 있게 도감의 배수는 뺀다
	end
	t.eq(entry.session.gateHp[1], 8, "줄인 체력이 서버에 적용됐다")

	-- 얻어야 할 특별한 것: 성마다 다음 화살, 5번 성에서는 이어서 불씨 꼬리, 마지막은 별똥별 꼬리.
	local goals = {}
	for stage = 1, Config.TIERS do
		if stage < Config.TIERS then
			table.insert(goals, { stage = stage, arrow = stage + 1, skin = "", pity = if stage == 1 then 1 else Config.Stages[stage].pity }) -- 첫 보스는 꼭 준다
		end
		for _, def in Config.BossSkins do
			if def.stage == stage then
				table.insert(goals, { stage = stage, arrow = 0, skin = def.id, pity = def.pity })
			end
		end
	end
	t.eq(#goals, 11, "화살 아홉과 꼬리 둘")

	-- 서버가 보내는 소식에서 특별한 것과 골드를 모아 둔다.
	local special = {}
	local lootCount, earned, finales, fledGold, daily = 0, 0, 0, 0, 0
	local standing, goldenUp = {}, {}
	local function normalHp(stage)
		return client:require("ReplicatedStorage.Shared.Formulas").bossHp(stage, false)
	end
	local goldenKills = table.create(Config.TIERS, 0)
	goldenKills.total = 0
	sim.engine:signalFor(client.world.remotes.Loot, "OnClientEvent"):Connect(function(loot)
		lootCount += 1
		earned += loot.gold
		if loot.golden then
			goldenKills[loot.stage] += 1
			goldenKills.total += 1
		end
		if loot.arrow > 0 or loot.skin ~= "" then
			table.insert(special, loot)
		end
	end)
	sim.engine:signalFor(client.world.remotes.Hit, "OnClientEvent"):Connect(function(result)
		earned += result.gold
		daily += result.daily or 0
		if result.finale then
			finales += 1
		end
		-- 지금 선 보스에게서 떼어 낸 갑옷 몫. 황금 보스가 달아나도 떼어 낸 몫은 그대로 가진다.
		if result.kind == 2 then
			local stage = result.stage
			if goldenUp[stage] and result.maxHp == normalHp(stage) then
				fledGold += standing[stage]
				standing[stage] = 0
			end
			standing[stage] = if result.flag then 0 else (standing[stage] or 0) + result.gold
			goldenUp[stage] = result.golden
		end
	end)

	-- 큰 알림은 몇 초 뒤 사라지고, 강화하는 사이에 뜰 수도 있다. 뜨는 그 순간에 화면에 보이는지 적어 둔다.
	local Hud = client:require("ReplicatedStorage.Client.Hud")
	local banner = Hud.banner
	local bannerSeen = {}
	Hud.banner = function(title, sub, color, rank)
		banner(title, sub, color, rank)
		bannerSeen[title] = client:sees(title)
	end

	local upgrades = 0
	local lastStage = 0
	for index, goal in goals do
		local stage = goal.stage
		client:mouseUp()
		sim:run(1) -- 날아가던 화살이 닿을 때까지
		faceStage(client, stage)
		sim:run(0.3)
		if stage ~= lastStage then
			t.eq(
				client:text(HUD .. "Target.Title"),
				string.format("%d. %s", stage, Config.Stages[stage].gateName),
				"성문 이름 " .. stage
			)
		end
		lastStage = stage
		client:mouseDown()
		local started = sim.sched.now
		local function done()
			local profile = client:state().profile
			if goal.arrow > 0 then
				return profile.owned[goal.arrow] == true
			end
			return Profile.hasEarnedSkin(profile, goal.skin)
		end
		local guard = 0
		while not done() and guard < 400 do
			guard += 1
			faceStage(client, stage)
			sim:runUntil(done, 2)
			if guard % 3 == 0 and not done() then
				upgrades += buyUpgrades(sim, client, true)
			end
		end
		t.ok(done(), string.format("%d번 성의 보상을 얻는다(%.0f초)", stage, sim.sched.now - started))
		local profile = client:state().profile
		t.eq(profile.gates[stage], true, "성문 부서짐 " .. stage)
		local loot = special[index]
		if t.ok(loot ~= nil, "특별 전리품 소식 " .. index) then
			t.eq({ loot.stage, loot.arrow, loot.skin }, { stage, goal.arrow, goal.skin }, "무엇이 나왔는지 " .. index)
			t.ok(loot.kills >= 1, "잡은 수 " .. index)
			if stage ~= lastStage then
				t.ok(loot.kills <= goal.pity, "천장 안에서 얻는다 " .. index)
			end
			if goal.skin ~= "meteor" then -- 별똥별 꼬리는 화살과 따로 굴리고, 소식에는 화살의 천장이 실린다
				t.eq(loot.pityMax, goal.pity, "천장 한도 " .. index)
			else
				t.eq(profile.tailPity, 0, "꼬리의 천장")
			end
			t.eq(if goal.skin == "meteor" then 0 else loot.pity, 0, "얻으면 천장 기록이 0으로 " .. index)
		end
		if goal.arrow > 0 then
			t.eq(profile.equipped, goal.arrow, "새 화살을 든다 " .. stage)
			t.ok(bannerSeen[string.format("%d. %s!", goal.arrow, Config.Arrows[goal.arrow].name)], "획득 알림 " .. stage)
			-- 얻은 뒤의 목표 안내
			client:mouseUp()
			sim:run(1)
			sim:runUntil(function()
				return not (client:require("ReplicatedStorage.Client.ClientState").golden(stage))
			end, 25)
			sim:run(0.3)
			t.ok(
				string.find(
					client:text(HUD .. "Target.Sub"),
					if stage == 5 then "불씨 꼬리 스킨 확률 2.5%" else "특별 보상은 이미 얻음",
					1,
					true
				),
				"이미 얻은 뒤 안내 " .. stage .. ": " .. client:text(HUD .. "Target.Sub")
			)
		end
	end
	client:mouseUp()
	sim:run(1)

	local profile = entry.profile
	t.eq(#special, #goals, "특별 전리품은 한 번씩만")
	t.eq(lootCount, Profile.totalKills(profile), "보스를 잡을 때마다 전리품 소식이 온다")
	t.eq(profile.magnetLv, 0, "골드 자석은 사지 않았다(합을 세기 쉽게)")
	t.ok(upgrades >= 5, "중간중간 강화를 샀다(" .. upgrades .. "번)")
	t.eq(table.find(profile.owned, false), nil, "화살을 모두 모았다")
	t.eq(table.find(profile.gates, false), nil, "성문을 모두 부쉈다")
	t.eq(profile.equipped, 10, "달 화살을 들고 있다")
	t.eq(profile.skins, { "default", "ember", "meteor" }, "꼬리 스킨 둘을 얻었다")
	Bot.sameProfile(t, client, entry, "화면이 아는 자료 = 서버 자료")
	t.ok(string.find(client:text(HUD .. "ArrowCard.ArrowName"), Config.Arrows[10].name, 1, true), "화면의 화살")
	t.ok(bannerSeen["별똥별 꼬리 스킨 획득!"], "스킨 획득 알림")
	-- 골드: 성문 열 개 몫 + 보스 몫(황금은 10배)이 정확히 들어왔고, 그 가운데 쓴 만큼만 줄었다
	local Formulas = client:require("ReplicatedStorage.Shared.Formulas")
	local should, spent = 0, 0
	for i = 1, Config.TIERS do
		should += Config.Stages[i].gold * (1 + profile.kills[i] + goldenKills[i] * (Config.Golden.goldScale - 1))
	end
	for level = 0, profile.speedLv - 1 do
		spent += Formulas.speedCost(level)
	end
	for level = 0, profile.critLv - 1 do
		spent += Formulas.critCost(level)
	end
	for level = 0, profile.stormLv - 1 do
		spent += Formulas.stormCost(level)
	end
	for level = 0, profile.powerLv - 1 do
		spent += Formulas.powerCost(level)
	end
	should += fledGold
	for _, part in standing do
		should += part -- 아직 서 있는 보스에게서 떼어 낸 몫
	end
	should -= entry.session.rain.gold -- 조각 비 주머니에 모아 둔 몫
	t.eq(earned, should, "조각과 전리품으로 받은 골드의 합")
	t.eq(daily, 0, "첫 환생 전에는 오늘의 일이 없다")
	t.eq(profile.gold, should + daily - spent, "남은 골드 = 번 것 - 쓴 것")
	t.ok(goldenKills.total >= 1, "황금 보스도 잡았다")
	t.ok(finales >= 1, "큰 한 방도 나갔다")

	-- 얻은 스킨을 써 본다
	client:keyPress(Enum.KeyCode.K)
	t.eq(client:text(HUD .. "SkinPanel.List.Skin_ember.Button"), "사용", "얻은 스킨은 쓸 수 있다")
	t.eq(client:click(HUD .. "SkinPanel.List.Skin_ember.Button"), true, "스킨 사용 버튼")
	sim:run(0.3)
	t.eq(entry.profile.skin, "ember", "서버에서 스킨이 바뀜")
	t.eq(client:text(HUD .. "SkinPanel.List.Skin_ember.Button"), "사용 중", "화면 반영")
	t.eq(client.serverPlayer:GetAttribute("ArrowSkin"), "ember", "다른 사람에게 보이는 스킨")

	-- 다섯 성 모두 보스가 서 있고 문짝은 없다
	local targets = targetsFolder(client)
	for i = 1, Config.TIERS do
		t.eq(targets:FindFirstChild("Door" .. i), nil, "문짝 없음 " .. i)
		t.eq(countChildren(targets, "Boss" .. i), 1, "보스 하나 " .. i)
	end

	-- 쓰인 소리는 모두 로블록스 기본 파일이다
	for soundId in client.world.stats.sounds do
		t.ok(BUILT_IN_SOUNDS[soundId], "기본 소리 파일: " .. soundId)
	end
	t.ok(client.world.stats.particles > 0, "맞은 자리에 빛 조각이 튄다")
	t.eq(
		client.world.stats.lostParticles,
		0,
		"방금 만든 것에서 내뿜지 않는다(실제 화면에서 보이지 않을 수 있다)"
	)

	-- 화면에 쌓인 것이 없다(화살, 숫자가 제때 지워진다). 빛 조각을 내뿜는 자리 10개만 남아 다시 쓰인다.
	sim:run(4)
	local fx = client.world.dm:GetService("Workspace"):FindFirstChild("ArrowFx")
	t.eq(
		fx and #fx:GetChildren(),
		12,
		"효과가 남아 쌓이지 않는다(돌려 쓰는 자리 10개, 화살 보관함, 스킬의 자리뿐)"
	)
	t.eq(fx and countChildren(fx, "Burst"), 10, "남은 것은 모두 돌려 쓰는 자리")
	t.ok(countChildren(client:find(HUD .. "Toasts"), "Toast") <= 5, "알림이 쌓이지 않는다")
	t.eq(
		countChildren(targets, "Cell") + countChildren(targets, "Band") + countChildren(targets, "Part"),
		0,
		"부서진 조각이 남지 않는다"
	)
end, 95)

Check.group("기기와 여러 사람")

test("터치: 발사 버튼을 누르고 있으면 서 있는 성의 목표를 자동으로 겨눈다", function(t)
	local sim, client = start(t, { client = { touch = true, viewport = R.Vector2.new(844, 390) } })
	local Layout = layoutOf(client)
	local entry = entryOf(sim, client)
	sim:run(7) -- 발사 버튼이 점프 버튼 옆으로 자리를 잡을 때까지
	local fire = client:find("ArrowHud.FireButton")
	local guiHeight = 390 - Sim.Engine.TOPBAR_INSET -- 위쪽 메뉴 줄을 뺀 높이
	t.eq(fire.Visible, true, "터치 기기에서는 발사 버튼이 보인다")
	t.eq(client:text(HUD .. "Hint"), "1번 성문 앞에서 발사 버튼을 누르고 있으세요", "터치용 안내")
	t.eq(client:text(HUD .. "ArrowCard.UpgradeButton"), "강화", "키보드가 없으면 단축키를 적지 않는다")
	t.eq(client:text(HUD .. "ArrowCard.SkinButton"), "스킨·설정", "키보드가 없으면 단축키를 적지 않는다")
	-- 작은 화면에서는 기준(1280x720)보다 조금 크게 그린다: 글자가 너무 작아지지 않게
	local scale = client:find("ArrowHud.Root"):FindFirstChildOfClass("UIScale").Scale
	t.near(scale, math.min(844 / 900, guiHeight / 540), 1e-6, "작은 화면의 배율")
	t.ok(844 / scale >= 900 and guiHeight / scale >= 540 - 0.01, "그래도 모든 창이 화면 안에 들어간다")
	-- 점프 버튼(70x70, 오른쪽 아래) 바로 왼쪽에 같은 크기로
	t.eq(fire.Size, R.UDim2.fromOffset(70, 70), "버튼 크기")
	t.eq(fire.Position, R.UDim2.fromOffset(844 - 95 - 70 - 18, guiHeight - 90), "버튼 위치")

	client:moveTo(Layout.stageX(1), 5)
	sim:run(0.2)
	client:touchDown(fire)
	sim:run(4)
	t.between(client.world.stats.sent.Shoot or 0, 8, 9, "누르고 있는 동안 쏜 화살")
	client:touchUp()
	local sent = client.world.stats.sent.Shoot
	sim:run(1)
	t.eq(client.world.stats.sent.Shoot, sent, "떼면 멈춘다")
	t.ok(entry.session.gateHp[1] <= 300 - 8 * 10, "자동 조준으로 성문에 맞는다")
	t.eq(client.world.stats.received.Hit, sent, "모든 화살이 맞았다")

	-- 화면의 다른 곳을 건드리는 것(카메라 돌리기)으로는 쏘지 않는다
	local other = client:input(Enum.UserInputType.Touch)
	client:fireInput("InputBegan", other, false)
	sim:run(1)
	client:fireInput("InputEnded", other, false)
	t.eq(client.world.stats.sent.Shoot, sent, "버튼 밖을 눌러서는 쏘지 않는다")

	-- 성 구역 밖에서는 바라보는 쪽으로 쏜다(오류 없이)
	client:moveTo(0, 22)
	client:touchDown(fire)
	sim:run(1)
	client:touchUp()
	t.ok(client.world.stats.sent.Shoot > sent, "구역 밖에서도 쏠 수는 있다")
end)

test("게임패드: 오른쪽 트리거(R2)를 누르고 있으면 쏜다", function(t)
	local sim, client = start(t)
	local Layout = layoutOf(client)
	local entry = entryOf(sim, client)
	client:moveTo(Layout.stageX(1), 5)
	sim:run(0.2)
	client:keyDown(Enum.KeyCode.ButtonR2)
	sim:run(3)
	client:keyUp(Enum.KeyCode.ButtonR2)
	sim:run(0.5)
	local sent = client.world.stats.sent.Shoot or 0
	t.between(sent, 6, 7, "쏜 화살")
	t.ok(entry.session.gateHp[1] <= 300 - 6 * 10, "자동 조준으로 맞는다")
	sim:run(1)
	t.eq(client.world.stats.sent.Shoot, sent, "떼면 멈춘다")
end)

test("게임패드: 누름 신호가 오지 않아도 트리거를 누르고 있으면 쏜다", function(t)
	local sim, client = start(t)
	local Layout = layoutOf(client)
	local entry = entryOf(sim, client)
	client:moveTo(Layout.stageX(1), 5)
	sim:run(0.2)
	-- 로블록스 기본 조작이 트리거를 "도구 쓰기"로 먼저 가져가면 누름 신호가 게임에 오지 않을 수 있다.
	-- 그래도 "지금 눌려 있는가"를 물어보면 알 수 있다.
	client:padHold(Enum.KeyCode.ButtonR2, true)
	sim:run(3)
	client:padHold(Enum.KeyCode.ButtonR2, false)
	sim:run(0.5)
	local sent = client.world.stats.sent.Shoot or 0
	t.between(sent, 6, 7, "쏜 화살")
	t.ok(entry.session.gateHp[1] <= 300 - 6 * 10, "자동 조준으로 맞는다")
	sim:run(1)
	t.eq(client.world.stats.sent.Shoot, sent, "떼면 멈춘다")

	-- 로블록스 메뉴가 열려 있는 동안에는 트리거를 누르고 있어도 쏘지 않는다
	client:openRobloxMenu()
	client:padHold(Enum.KeyCode.ButtonR2, true)
	sim:run(1.5)
	t.eq(client.world.stats.sent.Shoot, sent, "메뉴가 열려 있으면 쏘지 않는다")
	client:padHold(Enum.KeyCode.ButtonR2, false)
	client:closeRobloxMenu()

	-- 마우스가 엉뚱한 곳(하늘)을 가리키고 있어도 트리거로 쏠 때는 자동으로 겨눈다
	local hp = entry.session.gateHp[1]
	client:aimAt(R.Vector3.new(Layout.stageX(1), 400, 5))
	client:padHold(Enum.KeyCode.ButtonR2, true)
	sim:run(2)
	client:padHold(Enum.KeyCode.ButtonR2, false)
	sim:run(0.5)
	t.ok(entry.session.gateHp[1] < hp, "트리거로 쏜 화살은 성문에 맞는다")
end)

test("터치: 다른 곳에서 미끄러져 들어온 손가락은 발사 버튼을 누른 것으로 치지 않는다", function(t)
	local sim, client = start(t, { client = { touch = true, viewport = R.Vector2.new(844, 390) } })
	local Layout = layoutOf(client)
	local fire = client:find("ArrowHud.FireButton")
	client:moveTo(Layout.stageX(1), 5)
	sim:run(0.2)

	-- 화면을 돌리던 손가락이 버튼 위로 지나간다
	client:touchSlideOnto(fire)
	sim:run(1.5)
	t.eq(client.world.stats.sent.Shoot or 0, 0, "쏘지 않는다")
	client:touchSlideUp()

	-- 버튼을 누르고 있는 동안 다른 손가락이 버튼 위로 들어왔다가 떼어져도 계속 쏜다
	client:touchDown(fire)
	sim:run(1)
	local before = client.world.stats.sent.Shoot or 0
	t.ok(before >= 2, "누르면 쏜다")
	client:touchSlideOnto(fire)
	sim:run(0.5)
	client:touchSlideUp()
	sim:run(1.5)
	t.ok(client.world.stats.sent.Shoot >= before + 3, "다른 손가락이 떼어져도 계속 쏜다")
	client:touchUp()
	local sent = client.world.stats.sent.Shoot
	sim:run(1)
	t.eq(client.world.stats.sent.Shoot, sent, "누르던 손가락을 떼면 멈춘다")

	-- 누르고 있다가 로블록스 메뉴를 열면 멈춘다(손가락을 뗐다는 신호가 오지 않아도)
	client:touchDown(fire)
	sim:run(1)
	t.ok(client.world.stats.sent.Shoot > sent, "다시 누르면 다시 쏜다")
	client:openRobloxMenu()
	sent = client.world.stats.sent.Shoot
	sim:run(1.5)
	t.eq(client.world.stats.sent.Shoot, sent, "메뉴를 열면 멈춘다")
	client:closeRobloxMenu()
	client:touchUp()

	-- 그 뒤에 다시 누르면 다시 쏜다(막힌 채로 남지 않는다)
	client:touchDown(fire)
	sim:run(1)
	t.ok(client.world.stats.sent.Shoot > sent, "메뉴를 닫고 다시 누르면 쏜다")

	-- 손가락을 뗐다는 신호가 오지 않아도(놓쳐도) 멈추고, 다음에 누르면 다시 쏜다
	client.inputs.touch.UserInputState = Enum.UserInputState.End
	client.inputs.touch = nil
	sim:run(0.2)
	sent = client.world.stats.sent.Shoot
	sim:run(1.5)
	t.eq(client.world.stats.sent.Shoot, sent, "뗀 신호를 놓쳐도 멈춘다")
	client:touchDown(fire)
	sim:run(1)
	t.ok(client.world.stats.sent.Shoot > sent, "버튼이 먹통이 되지 않는다")
	client:touchUp()
end)

test("터치: 조작 화면이 늦게 나타나거나 옮겨져도 발사 버튼이 점프 버튼 옆에 있다", function(t)
	local sim, client = start(t, { client = { touch = true, lateTouchGui = true, viewport = R.Vector2.new(844, 390) } })
	local guiHeight = 390 - Sim.Engine.TOPBAR_INSET
	sim:run(7)
	local fire = client:find("ArrowHud.FireButton")
	t.eq(fire.Visible, true, "점프 버튼이 아직 없어도 발사 버튼은 보인다")
	t.ok(fire.Size.X.Offset >= 60, "어림한 크기")

	-- 로블록스의 조작 화면이 뒤늦게 생긴다
	local jump = client:addTouchGui()
	sim:run(1)
	t.eq(fire.Size, R.UDim2.fromOffset(70, 70), "점프 버튼과 같은 크기")
	t.eq(fire.Position, R.UDim2.fromOffset(844 - 95 - 70 - 18, guiHeight - 90), "점프 버튼 바로 왼쪽")

	-- 화면을 돌리거나 해서 점프 버튼이 옮겨지면 따라간다
	jump.Position = R.UDim2.new(1, -140, 1, -120)
	sim.engine:fire(jump, "Changed:AbsolutePosition")
	sim:run(0.1)
	t.eq(fire.Position, R.UDim2.fromOffset(844 - 140 - 70 - 18, guiHeight - 120), "옮겨진 점프 버튼을 따라간다")
end)

test("조작 장치가 바뀌면 발사 버튼, 안내 글, 화면 배치가 따라 바뀐다", function(t)
	local sim, client = start(t)
	local fire = client:find("ArrowHud.FireButton")
	local resources = client:find(HUD .. "Resources")
	local toasts = client:find(HUD .. "Toasts")
	local gain = client:find(HUD .. "Gain")
	local target = client:find(HUD .. "Target")
	local card = client:find(HUD .. "ArrowCard")

	local function checkDesktop(label)
		t.eq(fire.Visible, false, label .. ": 화면의 발사 버튼이 없다")
		-- 왼쪽 위에는 로블록스 채팅 창이 뜨므로 비워 둔다
		t.eq(resources.AnchorPoint, R.Vector2.new(0.5, 1), label .. ": 가진 것은 아래 가운데")
		t.eq(resources.Position, R.UDim2.new(0.5, 0, 1, -(14 + 104 + 6)), label .. ": 화살 카드 바로 위")
		t.eq(card.Size.X.Offset, resources.Size.X.Offset, label .. ": 화살 카드와 너비가 같다")
		t.ok(toasts.Position.Y.Scale >= 0.35, label .. ": 알림은 채팅 창보다 아래에서 시작한다")
		t.ok(gain.Position.Y.Scale >= 0.35, label .. ": 얻은 것 표시도 채팅 창보다 아래")
		t.eq(target.Position, R.UDim2.new(0.5, 0, 0, 12), label .. ": 목표 체력은 위 가운데")
	end

	checkDesktop("PC")
	t.eq(client:text(HUD .. "Hint"), "1번 성문을 겨누고 마우스 왼쪽 버튼을 누르고 있으세요", "마우스용 안내")
	t.eq(client:text(HUD .. "ArrowCard.UpgradeButton"), "강화 (E)", "단축키를 적는다")
	t.eq(client:text(HUD .. "ArrowCard.SkinButton"), "스킨·설정 (K)", "단축키를 적는다")

	-- 터치로 바뀐다(터치 화면이 달린 노트북에서 화면을 만졌을 때 등)
	client:setPreferredInput(Enum.PreferredInput.Touch)
	t.eq(fire.Visible, true, "터치: 발사 버튼이 나타난다")
	t.eq(client:text(HUD .. "Hint"), "1번 성문 앞에서 발사 버튼을 누르고 있으세요", "터치용 안내")
	t.eq(client:text(HUD .. "ArrowCard.UpgradeButton"), "강화", "터치: 단축키를 적지 않는다")
	t.eq(resources.AnchorPoint, R.Vector2.new(0, 0), "터치: 가진 것은 왼쪽 위")
	t.eq(resources.Position, R.UDim2.fromOffset(16, 8), "터치: 가진 것은 왼쪽 위")
	t.eq(target.Position.Y, R.UDim.new(0, 2), "터치: 목표 체력은 맨 위의 얇은 띠(보스를 가리지 않는다)")
	t.ok(toasts.Position.Y.Offset > 2 + target.Size.Y.Offset, "터치: 알림은 그 아래")
	t.eq(card.Size.X.Offset, 430, "터치: 화살 카드는 좁게(조작할 자리를 남긴다)")

	-- 게임패드로 바뀐다
	client:setPreferredInput(Enum.PreferredInput.Gamepad)
	checkDesktop("게임패드")
	t.eq(client:text(HUD .. "Hint"), "1번 성문 앞에서 오른쪽 트리거(R2)를 누르고 있으세요", "게임패드용 안내")
	t.eq(client:text(HUD .. "ArrowCard.UpgradeButton"), "강화", "게임패드: 키보드 단축키를 적지 않는다")

	-- 다시 마우스·키보드
	client:setPreferredInput(Enum.PreferredInput.KeyboardAndMouse)
	checkDesktop("다시 PC")
	t.eq(
		client:text(HUD .. "Hint"),
		"1번 성문을 겨누고 마우스 왼쪽 버튼을 누르고 있으세요",
		"마우스용 안내로 돌아온다"
	)
	t.eq(client:text(HUD .. "ArrowCard.UpgradeButton"), "강화 (E)", "단축키도 돌아온다")
	t.eq(#sim:errors(), 0, "오류 없음")
end)

test("터치 화면이 달린 노트북: 마우스를 쓰는 동안에는 마우스로 쏘고 발사 버튼은 없다", function(t)
	local input = { TouchEnabled = true, MouseEnabled = true, KeyboardEnabled = true, GamepadEnabled = false }
	local sim, client = start(t, { client = { input = input } })
	local entry = entryOf(sim, client)
	t.eq(client:find("ArrowHud.FireButton").Visible, false, "발사 버튼 없음")
	t.eq(client:text(HUD .. "Hint"), "1번 성문을 겨누고 마우스 왼쪽 버튼을 누르고 있으세요", "마우스용 안내")
	t.eq(client:text(HUD .. "ArrowCard.UpgradeButton"), "강화 (E)", "단축키를 적는다")
	faceStage(client, 1)
	client:mouseDown()
	sim:run(2)
	client:mouseUp()
	sim:run(0.3)
	t.ok((client.world.stats.sent.Shoot or 0) >= 4, "마우스로 쏜다")
	t.ok(entry.session.gateHp[1] < 300, "성문에 맞는다")
end)

test("'주로 쓰는 조작 장치' 값을 읽을 수 없으면 달린 장치로 어림한다", function(t)
	local _sim, phone = start(t, { client = { touch = true, noPreferredInput = true, viewport = R.Vector2.new(844, 390) } })
	t.eq(phone:find("ArrowHud.FireButton").Visible, true, "터치만 있는 기기: 발사 버튼")
	t.eq(phone:text(HUD .. "Hint"), "1번 성문 앞에서 발사 버튼을 누르고 있으세요", "터치용 안내")

	local _sim2, desktop = start(t, { client = { noPreferredInput = true } })
	t.eq(desktop:find("ArrowHud.FireButton").Visible, false, "PC: 발사 버튼 없음")
	t.eq(desktop:text(HUD .. "Hint"), "1번 성문을 겨누고 마우스 왼쪽 버튼을 누르고 있으세요", "마우스용 안내")
end)

test(
	"창이 열려 있는 동안에는 묶인 마우스를 풀어 준다(1인칭·시프트 고정에서도 버튼을 누를 수 있게)",
	function(t)
		local _sim, client = start(t)
		local upgradeClose = client:find(HUD .. "UpgradePanel.Close")
		local skinClose = client:find(HUD .. "SkinPanel.Close")
		t.eq(upgradeClose.Modal, false, "닫혀 있을 때는 풀지 않는다")
		t.eq(skinClose.Modal, false, "닫혀 있을 때는 풀지 않는다")
		client:keyPress(Enum.KeyCode.E)
		t.eq(upgradeClose.Modal, true, "강화 창이 열리면 푼다")
		client:keyPress(Enum.KeyCode.K)
		t.eq(upgradeClose.Modal, false, "스킨 창으로 바꾸면 강화 창 쪽은 끈다")
		t.eq(skinClose.Modal, true, "스킨 창 쪽을 켠다")
		client:click(HUD .. "SkinPanel.Close")
		t.eq(skinClose.Modal, false, "닫으면 다시 묶일 수 있다")
		client:keyPress(Enum.KeyCode.E)
		client:keyPress(Enum.KeyCode.E)
		t.eq(upgradeClose.Modal, false, "단축키로 닫아도 끈다")
	end
)

test("긴 알림은 줄을 바꿔 다 보여 준다", function(t)
	local sim, client = start(t)
	local Hud = client:require("ReplicatedStorage.Client.Hud")
	sim.sched:spawn(function()
		Hud.toast("짧은 알림")
		Hud.toast("저장 서버에 연결하지 못했습니다. 이번 접속의 진행은 저장되지 않습니다.")
	end)
	local short, long
	for _, child in client:find(HUD .. "Toasts"):GetChildren() do
		if child.Name == "Toast" and child.Text == "짧은 알림" then
			short = child
		elseif child.Name == "Toast" then
			long = child
		end
	end
	t.ok(short and long, "알림 두 개")
	t.eq(short.Size.Y.Offset, 34, "짧은 알림은 한 줄 높이")
	t.ok(long.Size.Y.Offset >= 54, "긴 알림은 두 줄 높이(" .. long.Size.Y.Offset .. ")")
	t.eq(long.TextWrapped, true, "줄바꿈")
	-- 화면 크기별 배율
	local scale = client:find("ArrowHud.Root"):FindFirstChildOfClass("UIScale").Scale
	t.near(
		scale,
		(720 - Sim.Engine.TOPBAR_INSET) / 720,
		1e-6,
		"1280x720 창에서는 기준 크기에 가깝게(위쪽 메뉴 줄만큼만 줄어든다)"
	)
end)

test("1인칭·시프트 고정에서는 캐릭터 방향을 건드리지 않는다(카메라가 맡는다)", function(t)
	local sim, client = start(t)
	local entry = entryOf(sim, client)
	faceStage(client, 1)
	local humanoid = client.character:FindFirstChildOfClass("Humanoid")
	local before = client:root().CFrame
	client.world.mouseBehavior = Enum.MouseBehavior.LockCenter
	client:mouseDown()
	sim:run(3)
	t.eq(humanoid.AutoRotate, true, "자동 회전을 끄지 않는다")
	t.eq(client:root().CFrame, before, "캐릭터를 돌리지 않는다")
	t.ok(entry.session.gateHp[1] < 300, "화살은 그대로 나간다")
	-- 고정을 풀면 다시 겨눈 쪽을 본다
	client.world.mouseBehavior = Enum.MouseBehavior.Default
	sim:run(0.5)
	t.eq(humanoid.AutoRotate, false, "보통 때는 쏘는 동안 겨눈 쪽을 본다")
	-- 쏘는 도중에 다시 고정으로 바꾸면 꺼 둔 자동 회전을 돌려줘야 한다(안 그러면 카메라를 따라 돌지 못한다)
	client.world.mouseBehavior = Enum.MouseBehavior.LockCenter
	sim:run(0.2)
	t.eq(humanoid.AutoRotate, true, "쏘는 도중에 고정으로 바꾸면 자동 회전을 돌려준다")
	client.world.mouseBehavior = Enum.MouseBehavior.Default
	sim:run(0.2)
	t.eq(humanoid.AutoRotate, false, "고정을 풀면 다시 겨눈 쪽을 본다")
	client:mouseUp()
	sim:run(0.2)
	t.eq(humanoid.AutoRotate, true, "떼면 되돌린다")
end)

test("창이 포커스를 잃으면 발사가 멈춘다", function(t)
	local sim, client = start(t)
	faceStage(client, 1)
	client:mouseDown()
	sim:run(1)
	sim.engine:fire(client.world.dm:GetService("UserInputService"), "WindowFocusReleased")
	local sent = client.world.stats.sent.Shoot
	sim:run(2)
	t.eq(client.world.stats.sent.Shoot, sent, "포커스를 잃으면 멈춘다")

	-- 누르고 있다가 로블록스 메뉴(Esc)를 열어도 멈춘다
	client:mouseUp()
	client:mouseDown()
	sim:run(1)
	t.ok(client.world.stats.sent.Shoot > sent, "다시 누르면 다시 쏜다")
	client:openRobloxMenu()
	sent = client.world.stats.sent.Shoot
	sim:run(2)
	t.eq(client.world.stats.sent.Shoot, sent, "메뉴를 열면 멈춘다")
end)

test("두 사람: 진행은 따로이고, 서로의 화살은 보인다", function(t)
	local sim, alice = start(t)
	local bob = sim:addClient({ position = Vector3.new(10, 3, 22) })
	t.ok(
		sim:runUntil(function()
			return bob:state() ~= nil
		end, 20),
		"둘째 사람도 상태를 받는다"
	)
	local Layout = layoutOf(alice)
	local aliceEntry, bobEntry = entryOf(sim, alice), entryOf(sim, bob)

	faceStage(alice, 1)
	bob:moveTo(Layout.stageX(1) + 6, 30)
	alice:mouseDown()
	t.ok(
		sim:runUntil(function()
			return alice:state().profile.kills[1] >= 1
		end, 120),
		"첫째 사람이 성문을 부수고 보스를 잡는다"
	)
	sim:run(6) -- 첫 보스가 꼭 새 화살을 주므로 성이 무너졌다가 다시 선다

	t.eq(bobEntry.session.gateHp[1], 300, "둘째 사람의 성문은 그대로다")
	t.eq(bobEntry.profile.gates[1], false, "둘째 사람의 진행은 그대로다")
	t.eq(bobEntry.profile.gold, 0, "둘째 사람은 골드를 받지 않는다")
	t.ok(targetsFolder(bob):FindFirstChild("Door1"), "둘째 사람 화면에는 문짝이 닫혀 있다")
	t.eq(targetsFolder(bob):FindFirstChild("Boss1"), nil, "둘째 사람 화면에는 보스가 없다")
	t.ok(targetsFolder(alice):FindFirstChild("Boss1"), "첫째 사람 화면에는 보스가 있다")
	t.eq(bob.world.stats.received.Hit, nil, "남의 화살 결과는 받지 않는다")
	t.eq(bob.world.stats.received.Loot, nil, "남의 전리품 소식도 받지 않는다")

	-- 둘째 사람 화면에 첫째 사람의 화살이 날아간다
	local mirror = bob.mirrors[alice.serverPlayer]
	t.ok(mirror, "둘째 사람 화면에 첫째 사람이 있다")
	t.eq(mirror and mirror:GetAttribute("ArrowFiring"), true, "쏘는 중 표시가 전해진다")
	local function flying()
		local stats = bob:require("ReplicatedStorage.Client.ArrowFx").stats()
		return stats.arrows + stats.bodies
	end
	local seen = 0
	for _ = 1, 120 do
		sim:run(1 / 60)
		seen = math.max(seen, flying())
	end
	t.ok(seen >= 1, "남의 화살이 보인다")
	t.eq(bob.world.stats.sent.Shoot, nil, "둘째 사람은 쏜 적이 없다")

	-- 첫째 사람이 멈추면 둘째 사람 화면의 화살도 멈춘다
	alice:mouseUp()
	sim:run(2)
	t.eq(flying(), 0, "멈추면 화살도 사라진다")

	-- 둘째 사람도 자기 성문을 친다
	faceStage(bob, 1)
	bob:mouseDown()
	sim:run(3)
	bob:mouseUp()
	sim:run(0.3)
	t.ok(bobEntry.session.gateHp[1] < 300, "둘째 사람의 성문이 깎인다")
	t.ok(aliceEntry.profile.kills[1] >= 1, "첫째 사람의 기록은 그대로")

	-- 한 사람이 나가도 다른 사람은 계속한다
	sim:removeClient(alice)
	sim:run(1)
	faceStage(bob, 1)
	bob:mouseDown()
	t.ok(
		sim:runUntil(function()
			return bob:state().profile.gates[1] == true
		end, 60),
		"남은 사람은 계속 진행한다"
	)
	bob:mouseUp()
end, 7)

test("'쏘는 중' 표시는 화살 간격보다 넉넉히 기다렸다가 꺼진다", function(t)
	local sim, client = start(t)
	local entry = entryOf(sim, client)
	faceStage(client, 1)
	client:mouseDown()
	sim:run(1.2)
	client:mouseUp()
	t.eq(client.serverPlayer:GetAttribute("ArrowFiring"), true, "쏘는 동안 켜져 있다")
	-- 기본 공격 속도는 1초에 2발(간격 0.5초)이다. 마지막 화살 뒤 0.8초까지는 다음 화살을 기다려 준다:
	-- 통신이 고르지 않아 화살이 조금 늦게 와도 표시가 깜박이지 않아야 한다.
	local sinceShot = sim.sched.now - entry.lastShotAt
	t.ok(sinceShot < 0.6, "방금 쐈다")
	sim:run(0.7 - sinceShot)
	t.eq(client.serverPlayer:GetAttribute("ArrowFiring"), true, "0.7초 뒤에도 켜져 있다")
	sim:run(0.2)
	t.eq(client.serverPlayer:GetAttribute("ArrowFiring"), false, "0.9초 뒤에는 꺼진다")
end)

test("신호를 미뤄 부르는 방식(Deferred)에서도 똑같이 동작한다", function(t)
	local sim, client = start(t, { deferred = true, patch = shrink(10) })
	local entry = entryOf(sim, client)
	faceStage(client, 1)
	client:mouseDown()
	t.ok(
		sim:runUntil(function()
			return client:state().profile.owned[2] == true
		end, 200),
		"강철 화살까지 얻는다"
	)
	client:mouseUp()
	sim:run(2.7) -- 이긴 자리는 2.5초 비어 있다
	Bot.sameProfile(t, client, entry, "양쪽 자료 일치")
	t.ok(targetsFolder(client):FindFirstChild("Boss1"), "보스 모형")
	client:keyPress(Enum.KeyCode.E)
	t.eq(client:find(HUD .. "UpgradePanel").Visible, true, "강화 창")
	local bought = buyUpgrades(sim, client)
	t.ok(bought >= 1, "강화를 산다")
end)

test("다시 태어나면 활을 다시 받는다", function(t)
	local sim, client = start(t)
	sim:run(1)
	local first = client.serverCharacter
	client:spawnCharacter(Vector3.new(0, 3, 22))
	sim:run(1)
	t.ok(client.serverCharacter ~= first, "새 캐릭터")
	t.eq(countChildren(client.serverCharacter, "활"), 1, "새 캐릭터도 활을 든다")
	faceStage(client, 1)
	client:mouseDown()
	sim:run(2)
	client:mouseUp()
	sim:run(0.3)
	t.ok(entryOf(sim, client).session.gateHp[1] < 300, "다시 태어난 뒤에도 쏠 수 있다")
end)

test("쓰러져 있는 동안에는 쏠 수 없다", function(t)
	local sim, client = start(t)
	local entry = entryOf(sim, client)
	faceStage(client, 1)
	client.character:FindFirstChildOfClass("Humanoid").Health = 0
	client.serverCharacter:FindFirstChildOfClass("Humanoid").Health = 0
	client:mouseDown()
	sim:run(2)
	t.eq(client.world.stats.sent.Shoot, nil, "클라이언트가 쏘지 않는다")
	-- 클라이언트를 속여 보내도 서버가 받지 않는다
	local Layout = layoutOf(client)
	local x, y, z = Layout.targetCenter(1, false)
	client:require("ReplicatedStorage.Shared.Net").Shoot:FireServer(1, Vector3.new(x, y, z))
	sim:run(0.5)
	t.eq(entry.session.gateHp[1], 300, "서버도 받지 않는다")
	client:mouseUp()
end)

test("스튜디오가 아니면 시험 도구가 없고 시험용 요청도 듣지 않는다", function(t)
	local sim, client = start(t, { studio = false })
	local entry = entryOf(sim, client)
	sim:run(1)
	t.eq(client:state().studio, false, "스튜디오 아님")
	t.eq(client:find(HUD .. "StudioTools").Visible, false, "시험 도구가 보이지 않는다")
	t.eq(client:click(HUD .. "StudioTools.DebugGold"), false, "보이지 않는 버튼은 눌러지지 않는다")
	local Net = client:require("ReplicatedStorage.Shared.Net")
	Net.Action:FireServer("DebugGold")
	Net.Action:FireServer("DebugArrow")
	Net.Action:FireServer("DebugReset")
	Net.Action:FireServer("DebugStorm")
	sim:run(0.5)
	t.eq(entry.profile.gold, 0, "골드를 받지 못한다")
	t.eq(entry.profile.owned[2], false, "화살도 받지 못한다")
	t.eq(entry.session.charge, 0.5, "폭풍 게이지도 그대로다")
end)

Check.group("2판: 쏟아지고 부서지는 맛")

-- 시험에서 서버 자료를 직접 고친 뒤 화면에 다시 보낸다.
local function resync(sim, entry)
	sim.sched:spawn(function()
		serverModule(sim, "PlayerService").sync(entry)
	end)
	sim:run(0.5)
end

-- 끝까지 강화한 사람으로 바꾼다(서버 자료를 직접 고치고 화면에 다시 보낸다).
local function makeStrong(sim, client, tier, options)
	local entry = entryOf(sim, client)
	local p = entry.profile
	for i = 1, tier do
		p.owned[i] = true
		p.gates[i] = options == nil or options.gates ~= false
	end
	p.equipped = tier
	p.enh[tier] = 10
	p.speedLv, p.critLv, p.stormLv = 24, 15, 10
	resync(sim, entry)
	return entry
end

test("폭풍: 게이지가 차면 저절로 시작하고, 남은 시간이 보이고, 큰 한 방으로 끝난다", function(t)
	local sim, client = start(t)
	local entry = entryOf(sim, client)
	local ClientState = client:require("ReplicatedStorage.Client.ClientState")
	faceStage(client, 1)
	sim:run(0.3)
	t.eq(client:text(HUD .. "Storm.Label"), "폭풍 50%", "절반 찬 채로 시작")
	t.near(client:find(HUD .. "Storm.Fill").Size.X.Scale, 0.5, 1e-6, "막대도 절반")
	t.eq(client.serverPlayer:GetAttribute("ArrowStorm"), false, "폭풍 아님")
	t.eq(client.serverPlayer:GetAttribute("ArrowForks"), 1, "한 갈래")
	entry.session.gateHp[1] = 1e9 -- 폭풍 동안 첫 보스까지 쓰러지면 강철 화살(늘 두 갈래)로 바뀐다

	local finale
	sim.engine:signalFor(client.world.remotes.Hit, "OnClientEvent"):Connect(function(result)
		if result.finale then
			finale = result
		end
	end)
	client:mouseDown()
	t.ok(
		sim:runUntil(function()
			local _, left = ClientState.storm()
			return left > 0
		end, 14),
		"10초쯤 맞히면 폭풍이 온다"
	)
	sim:run(0.5)
	t.ok(string.find(client:text(HUD .. "Storm.Label"), "화살 폭풍! %d%.%d초"), "남은 시간이 보인다")
	t.eq(client.serverPlayer:GetAttribute("ArrowStorm"), true, "다른 사람에게도 보인다")
	t.eq(client.serverPlayer:GetAttribute("ArrowForks"), 2, "화살이 2배")
	t.ok(string.find(client:text(HUD .. "ArrowCard.ArrowStats"), "× 2갈래", 1, true), "카드에도 2배")
	local _, left = ClientState.storm()
	sim:run(left - 0.1)
	client:mouseUp()
	sim:run(1)
	t.eq(client:text(HUD .. "Storm.Label"), "큰 한 방!", "끝나면 다음 화살을 기다린다")
	t.eq(client.serverPlayer:GetAttribute("ArrowStorm"), false, "폭풍 표시가 꺼진다")
	t.eq(client.serverPlayer:GetAttribute("ArrowForks"), 1, "갈래도 돌아온다")
	t.eq(finale, nil, "맞히기 전에는 나가지 않는다")
	faceStage(client, 1)
	client:mouseDown()
	sim:run(1.5)
	client:mouseUp()
	sim:run(1)
	t.ok(finale ~= nil, "다시 쏘면 큰 한 방이 나간다")
	t.eq(entry.session.stormEnd, 0, "폭풍이 끝났다")
	t.ok(string.find(client:text(HUD .. "Storm.Label"), "^폭풍 %d+%%$"), "게이지가 다시 찬다")
end, 3)

test("황금 보스: 나타나면 알리고, 남은 초가 보이고, 놓치면 보통 보스가 선다", function(t)
	local sim, client = start(t)
	local entry = makeStrong(sim, client, 1)
	local ClientState = client:require("ReplicatedStorage.Client.ClientState")
	entry.profile.owned[2] = true
	entry.session.charge = -1e9
	t.eq(client:click(HUD .. "StudioTools.DebugStorm"), true, "시험 도구: 폭풍·황금 보스")
	sim:run(0.3)
	t.eq(entry.session.charge, 1, "게이지가 가득")
	entry.session.bossHp[1] = 1
	faceStage(client, 1)
	client:mouseDown()
	t.ok(
		sim:runUntil(function()
			return (ClientState.golden(1))
		end, 5),
		"황금 보스가 나온다"
	)
	client:mouseUp()
	t.ok(client:sees("황금 보스가 나왔습니다! 20초 안에 잡으세요"), "알림")
	sim:run(1)
	if ClientState.golden(1) then
		t.eq(client:text(HUD .. "Target.Title"), "황금 보스! 통나무 대장", "이름")
		t.ok(string.find(client:text(HUD .. "Target.Sub"), "%d+초 뒤 달아납니다 · 골드 10배"), "남은 초")
		local _, maxHp = ClientState.target(1)
		t.eq(maxHp, 216, "체력 60%")
		entry.session.bossHp[1] = 200 -- 아직 살아 있다
	end
	-- 쏘지 않고 기다리면 달아난다
	sim:run(21)
	t.eq((ClientState.golden(1)), false, "20초가 지나면 없다")
	t.eq(client:text(HUD .. "Target.Title"), "1. 통나무 대장", "보통 보스 이름")
	t.eq(client:text(HUD .. "Target.Hp"), "360 / 360", "보통 보스가 가득 찬 체력으로")
	entry.profile.equipped, entry.profile.enh[1] = 1, 0
	entry.session.charge, entry.session.stormEnd = 0, 0
	local kills = entry.profile.kills[1]
	client:mouseDown()
	sim:run(0.3)
	client:mouseUp()
	sim:run(1)
	t.ok(client:sees("황금 보스가 달아났습니다"), "달아났다고 알린다")
	t.eq(entry.profile.kills[1], kills, "잡은 것으로 치지 않는다")
	local hp = ClientState.target(1)
	t.eq(hp, entry.session.bossHp[1], "화면 = 서버")
end)

test("결과는 화살이 닿을 때 차례대로 보이고, 전체 상태가 앞지르지 않는다", function(t)
	local sim, client = start(t)
	local ClientState = client:require("ReplicatedStorage.Client.ClientState")
	local FireControl = client:require("ReplicatedStorage.Client.FireControl")
	local entry = entryOf(sim, client)
	faceStage(client, 1, 20)
	sim:run(0.3)

	-- 첫 화살: 결과는 먼저 오지만 화살이 닿을 때까지 체력이 그대로다
	local arrived, due
	sim.engine:signalFor(client.world.remotes.Hit, "OnClientEvent"):Connect(function(result)
		if not arrived then
			arrived = sim.sched.now
			due = FireControl.shot(result.shotId).at
		end
	end)
	client:mouseDown()
	sim:runUntil(function()
		return arrived ~= nil
	end, 2)
	client:mouseUp()
	t.ok(due - arrived > 0.05, "결과가 화살보다 먼저 온다")
	t.eq((ClientState.target(1)), 300, "아직 닿지 않았다")
	sim:run(due - sim.sched.now + 0.05)
	t.eq((ClientState.target(1)), entry.session.gateHp[1], "닿으면 깎인다")

	-- 가장 빠르게 쏘아 성문을 부수고 보스를 여러 번 잡는 동안, 화면의 일은 서버가 정한 차례와 같다
	makeStrong(sim, client, 1, { gates = false })
	entry.profile.enh[1] = 0
	entry.profile.gates[1] = false
	entry.session.gateHp[1] = 300
	resync(sim, entry)
	local serverOrder, screenOrder = {}, {}
	sim.engine:signalFor(client.world.remotes.Hit, "OnClientEvent"):Connect(function(result)
		if result.hp > 0 or result.flag then
			table.insert(serverOrder, string.format("%d:%s", result.shotId, result.hp))
		end
	end)
	local StageView = client:require("ReplicatedStorage.Client.StageView")
	local original = StageView.onHit
	StageView.onHit = function(result, point)
		table.insert(screenOrder, string.format("%d:%s", result.shotId, result.hp))
		t.ok(FireControl.shot(result.shotId).at <= sim.sched.now + 1 / 30, "닿기 전에 보이지 않는다")
		return original(result, point)
	end
	faceStage(client, 1, 20)
	client:mouseDown()
	sim:run(15)
	client:mouseUp()
	sim:run(2)
	t.ok(#serverOrder > 60, "많이 쐈다(" .. #serverOrder .. ")")
	t.eq(screenOrder, serverOrder, "같은 차례, 빠진 것 없이")
	t.ok(entry.profile.kills[1] >= 2, "그동안 보스도 잡았다")
	Bot.sameProfile(t, client, entry, "끝나면 양쪽 자료가 같다")
	t.eq((ClientState.target(1)), entry.session.bossHp[1], "체력도 같다")
end, 4)

test("재료 칸은 셋까지만, 지금 쓰는 것 위주로 보인다", function(t)
	local sim, client = start(t)
	local entry = entryOf(sim, client)
	for i = 1, 10 do
		entry.profile.owned[i] = true
		entry.profile.mats[i] = i * 100000000000
	end
	entry.profile.gold = 1e15
	entry.profile.equipped = 7
	resync(sim, entry)
	local function shown()
		local out = {}
		for i = 1, 10 do
			if client:find(HUD .. "Resources.Mat" .. i).Visible then
				table.insert(out, i)
			end
		end
		return out
	end
	faceStage(client, 3)
	sim:run(0.5)
	t.eq(shown(), { 3, 7, 10 }, "서 있는 성, 든 화살, 가장 좋은 화살")
	faceStage(client, 10)
	sim:run(0.5)
	t.eq(shown(), { 7, 10 }, "겹치면 한 번만")
	t.eq(client:text(HUD .. "Resources.Gold"), "1000조", "큰 골드")
	t.eq(client:text(HUD .. "Resources.Mat10.Count"), "1조", "큰 재료")
end)

-- 화면 바탕(Root) 안에서 차지하는 네모: 왼쪽, 위, 오른쪽, 아래(배율을 나눈 값).
local function rectOf(item, width, height)
	local w = item.Size.X.Scale * width + item.Size.X.Offset
	local h = item.Size.Y.Scale * height + item.Size.Y.Offset
	local x = item.Position.X.Scale * width + item.Position.X.Offset - item.AnchorPoint.X * w
	local y = item.Position.Y.Scale * height + item.Position.Y.Offset - item.AnchorPoint.Y * h
	return { x, y, x + w, y + h }
end

test("화면 요소가 서로, 그리고 로블록스 기본 화면과 겹치지 않는다(PC와 휴대전화 가로)", function(t)
	for _, case in
		{
			{ name = "PC 1280x720", size = R.Vector2.new(1280, 720) },
			{ name = "휴대전화 844x390", size = R.Vector2.new(844, 390), touch = true },
			{ name = "작은 휴대전화 667x375", size = R.Vector2.new(667, 375), touch = true },
		}
	do
		local sim, client = start(t, { studio = false, client = { touch = case.touch, viewport = case.size } })
		sim:run(7)
		-- 단추가 가장 많이 보이는 때로 만든다: 앞뒤로 갈 성이 있고, 살 것이 있다
		local strong = makeStrong(sim, client, 6)
		strong.profile.gold, strong.profile.best = 1e6, 6
		strong.profile.rebirths, strong.profile.codex.rare[1] = 1, 1 -- 도감과 오늘의 일 단추까지
		strong.profile.level = 9 -- 스킬 단추까지
		-- 환생한 사람의 안내 글은 막혔을 때만 나온다
		strong.profile.wear, strong.profile.enh[6], strong.profile.speedLv = 1e9, 0, 0
		resync(sim, strong)
		faceStage(client, 3)
		serverModule(sim, "GiantService").summon() -- 거인의 단추까지 떠 있는 때
		sim:run(0.5)
		local scale = client:find("ArrowHud.Root"):FindFirstChildOfClass("UIScale").Scale
		local width, height = case.size.X / scale, (case.size.Y - Sim.Engine.TOPBAR_INSET) / scale
		local rects = {}
		local shown = { "Target", "Storm", "ArrowCard", "Resources", "Hint" }
		for _, name in
			{
				"AutoButton",
				"BuyAllButton",
				"NextButton",
				"BackButton",
				"RebirthButton",
				"WagonButton",
				"RockButton",
				"CodexButton",
				"DailyButton",
				"GiantButton",
				"SkillButton",
			}
		do
			table.insert(shown, name)
		end
		for _, name in shown do
			local item = client:find(HUD .. name)
			t.eq(item.Visible, true, case.name .. ": 보인다 " .. name)
			rects[name] = rectOf(item, width, height)
		end
		if case.touch then
			local fire = client:find("ArrowHud.FireButton")
			local x, y = fire.Position.X.Offset / scale, fire.Position.Y.Offset / scale
			rects.FireButton = { x, y, x + fire.Size.X.Offset / scale, y + fire.Size.Y.Offset / scale }
			-- 점프 버튼(로블록스 기본 자리: 오른쪽 아래 70x70)
			rects.Jump = { width - 95 / scale, height - 90 / scale, width - 25 / scale, height - 20 / scale }
		else
			rects.Chat = { 0, 0, 380 / scale, 240 / scale } -- 왼쪽 위의 채팅 창(어림)
		end
		local names = {}
		for name in rects do
			table.insert(names, name)
		end
		table.sort(names)
		for i, a in names do
			local ra = rects[a]
			t.ok(ra[1] >= -0.5 and ra[2] >= -0.5 and ra[3] <= width + 0.5 and ra[4] <= height + 0.5, case.name .. ": 화면 안 " .. a)
			for j = i + 1, #names do
				local rb = rects[names[j]]
				local apart = ra[3] <= rb[1] + 0.5 or rb[3] <= ra[1] + 0.5 or ra[4] <= rb[2] + 0.5 or rb[4] <= ra[2] + 0.5
				t.ok(apart, string.format("%s: %s 와 %s 가 겹친다", case.name, a, names[j]))
			end
		end
		local used = 0
		for _, chip in client:find(HUD .. "Resources"):GetChildren() do
			if chip:IsA("GuiObject") and string.find(chip.Name, "^Mat%d") then
				used = math.max(used, chip.Size.X.Offset)
			end
		end
		t.ok(used > 0, "재료 칸의 너비를 안다")
		client:keyPress(Enum.KeyCode.R)
		local window = rectOf(client:find(HUD .. "RebirthPanel"), width, height)
		t.ok(
			window[1] >= 0 and window[2] >= 0 and window[3] <= width and window[4] <= height,
			case.name .. ": 환생 창이 화면 안에 다 들어간다"
		)
	end
end)

test("번쩍임은 스킨·설정 창에서 끄고 켠다. 화면에는 단추가 없다", function(t)
	local sim, client = start(t)
	local ClientState = client:require("ReplicatedStorage.Client.ClientState")
	local calm = HUD .. "SkinPanel.List.Setting_Calm.EffectsButton"
	t.eq(client:find(HUD .. "EffectsButton"), nil, "화면에는 없다")
	client:keyPress(Enum.KeyCode.K)
	t.eq(client:text(calm), "번쩍임 켬", "처음에는 켜져 있다")
	t.eq(client:click(calm), true, "누른다")
	t.eq(client:text(calm), "번쩍임 끔", "꺼졌다")
	t.eq(ClientState.calm(), true, "그리는 쪽도 안다")
	t.eq(client:click(calm), true, "다시 켠다")
	t.eq(ClientState.calm(), false, "켜졌다")
	sim:run(0.2)
end)

test("소리는 모아서 낸다: 종류마다 1초에 정한 수까지", function(t)
	local sim, client = start(t)
	local _, Config = layoutOf(client)
	local Sfx = client:require("ReplicatedStorage.Client.Sfx")
	local sounds = client.world.stats.sounds
	local function total()
		local sum = 0
		for _, count in sounds do
			sum += count
		end
		return sum
	end
	sim:run(1)
	local service = client.world.dm:GetService("SoundService")
	local instances = #service:GetDescendants()
	local before = total()
	for _ = 1, 120 do
		sim.sched:spawn(function()
			for _ = 1, 5 do
				Sfx.play("hit")
				Sfx.play("crit")
			end
		end)
		sim:run(1 / 60)
	end
	t.between(total() - before, 2, Config.Draw.desktop.hitSounds * 2 + 1, "2초 동안 맞는 소리")
	before = total()
	for _ = 1, 120 do
		sim.sched:spawn(function()
			Sfx.breaking()
			Sfx.breaking()
		end)
		sim:run(1 / 60)
	end
	t.between(total() - before, 6, 13, "2초 동안 부서지는 소리")
	sim:run(3)
	t.ok(#service:GetDescendants() <= instances + 16, "소리 물건이 쌓이지 않는다")
end)

test("가장 센 사람이 폭풍으로 오래 쏴도 화면의 물건이 늘지 않는다", function(t)
	local sim, client = start(t)
	local entry = makeStrong(sim, client, 10)
	local workspace = client.world.dm:GetService("Workspace")
	local function count()
		return #workspace:GetDescendants() + #client:gui():GetDescendants() + #client.world.dm:GetService("SoundService"):GetDescendants()
	end
	faceStage(client, 10)
	client:mouseDown()
	local early, late = 0, 0
	for second = 1, 90 do
		if second % 15 == 0 then
			entry.session.charge = 1 -- 폭풍을 자주 부른다
		end
		sim:run(1)
		if second <= 45 then
			early = math.max(early, count())
		else
			late = math.max(late, count())
		end
	end
	client:mouseUp()
	t.ok(late <= early * 1.05 + 20, string.format("앞 45초 최대 %d개, 뒤 45초 최대 %d개", early, late))
	t.ok((client.world.stats.received.Hit or 0) > 500, "그동안 쏜 화살")
	t.ok((client.world.stats.received.Sync or 0) < 120, "전체 상태는 보스를 잡을 때만 온다")
	sim:run(5)
	Bot.sameProfile(t, client, entry, "양쪽 자료 일치")
end, 28)

test("빗나가서 성벽에 꽂힌 화살도 그 자리를 부수고, 골드는 주지 않는다", function(t)
	local sim, client = start(t)
	local Layout, Config = layoutOf(client)
	local entry = entryOf(sim, client)
	local StageView = client:require("ReplicatedStorage.Client.StageView")
	local walls, others = 0, 0
	StageView.broke:Connect(function(kind)
		if kind == "wall" then
			walls += 1
		else
			others += 1
		end
	end)
	faceStage(client, 1)
	sim:run(1)
	local def = Config.Stages[1]
	client:aimAt(Vector3.new(Layout.stageX(1) + def.castleW * 0.22, def.wallH * 0.6, Layout.WALL_Z))
	client:mouseDown()
	sim:run(10)
	client:mouseUp()
	sim:run(1)
	-- 나무 화살 20발: 두 발에 한 칸, 적어도 1.2초 간격
	t.between(walls, 5, 9, "10초 동안 부서진 성벽 칸")
	t.eq(others, 0, "성문은 그대로다")
	t.eq(client.world.stats.received.Hit, nil, "서버에는 맞힌 것이 없다")
	t.eq({ entry.profile.gold, entry.session.charge }, { 0, 0.5 }, "골드도 폭풍 게이지도 없다")
end)
