--!strict
-- 접속한 플레이어마다 진행 자료를 들고 있고, 불러오기/저장/화면 동기화를 맡는다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Codex = require(Shared:WaitForChild("Codex"))
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Korean = require(Shared:WaitForChild("Korean"))
local Layout = require(Shared:WaitForChild("Layout"))
local Net = require(Shared:WaitForChild("Net"))
local Profile = require(Shared:WaitForChild("Profile"))
local Rain = require(Shared:WaitForChild("Rain"))
local Return = require(Shared:WaitForChild("Return"))
local Rules = require(Shared:WaitForChild("Rules"))
local Shop = require(Shared:WaitForChild("Shop"))
local Skills = require(Shared:WaitForChild("Skills"))
local Types = require(Shared:WaitForChild("Types"))

local DataService = require(script.Parent:WaitForChild("DataService"))

export type Entry = {
	player: Player,
	profile: Types.Profile,
	session: Types.Session,
	paidSkins: { [string]: boolean }, -- 가진 게임 패스(꼬리와 상점의 꾸미기). 저장하지 않는다: 로블록스가 기억한다
	unknownSkins: { [string]: boolean }, -- 샀는지 확인하지 못한 스킨(로블록스가 답을 주지 않음)
	pendingSkins: { [string]: boolean }, -- 샀다는데 아직 확인되지 않은 것
	shopAt: number, -- 산 것을 마지막으로 다시 물어본 때
	loaded: boolean, -- 자료를 다 불러왔는가
	ready: boolean, -- 클라이언트가 상태를 달라고 했는가
	readyAt: number, -- 마지막으로 상태를 달라고 한 때
	saveOk: boolean, -- 저장소에서 제대로 읽었는가(아니면 저장하지 않는다)
	dirty: boolean, -- 저장할 변화가 있는가
	saving: boolean,
	ticket: DataService.Ticket?, -- 저장소에 붙여 둔 내 이름표
	leaving: boolean, -- 나가는 중이다. 이제부터의 저장은 모두 잠금을 푼다
	released: boolean, -- 잠금을 풀었는가
	tokens: number, -- 화살 발사 허용량
	tokenAt: number,
	actionTokens: number, -- 강화 같은 요청 허용량
	actionAt: number,
	firing: boolean,
	storming: boolean, -- 다른 사람에게 "폭풍 중"으로 보이고 있는가
	starts: number, -- 성 앞에 세워 준 횟수(화면이 시점을 맞추는 데 쓴다)
	lastShotAt: number,
	lastAimAt: number,
	clockAt: number, -- 플레이 시간을 마지막으로 더한 때
	seat: number, -- 거인의 섬에서 서는 자리
	goAt: number, -- 성을 마지막으로 옮긴 때
	movingUntil: number, -- 이때까지는 몸이 앞의 자리에 있어도 옮기는 중으로 본다
	syncAt: number, -- 상태 전체를 마지막으로 보낸 때
	syncDue: boolean, -- 잠깐 모아 두었다가 보낼 상태가 있는가
	arrowStat: IntValue?,
	rebirthStat: IntValue?,
	levelStat: IntValue?,
	tagged: Humanoid?, -- 이름표를 적어 둔 몸과 그 글
	tag: string,
	firstPlant: boolean, -- 들어올 때까지 꽂아 둔 화살을 받은 적이 없었다. 내일 이야기를 한마디 한다
	plantSince: number, -- 뽑은 뒤 가장 높은 성 앞에 서 있기 시작한 때. 아니면 0
}

local PlayerService = {}

local LOOKS: { [string]: string } = { blast = "LookBlast", bow = "LookBow", floor = "LookFloor", cape = "LookCape" }

local entries: { [Player]: Entry } = {}

-- 나가면서 저장하고 있거나 불러오고 있는 사람(userId -> 진행 중인 수). 같은 사람이 곧바로 이 서버로 돌아오면
-- 그 일이 끝난 뒤에 불러와야 옛 자료를 읽지 않고, 앞선 접속이 늦게 붙인 이름표에 밀려나지 않는다.
local leaving: { [number]: number } = {}
local REJOIN_WAIT = 15 -- 기다리는 한도(초)
local PLACE_WAIT = 0.5 -- 환생한 사람을 세우는 동안 상태를 미루는 한도(초)
local ENTER_WAIT = 15 -- 캐릭터가 세계에 들어오기를 기다리는 한도(초)
local STREAM_WAIT = 3 -- 옮길 곳의 땅이 오기를 기다리는 한도(초)
local START_SIDE = 5 -- 성 앞에 세울 때 가운데에서 비켜서는 거리(스터드)
local START_SPREAD = 3 -- 거기서 더 흩어지는 폭
local WALKED_AWAY = 20 -- 시작점에서 이보다 멀면 스스로 걸어간 것으로 본다
local RECORD_FROM = 30 -- 이 번호부터 열 번째마다, 기록을 세우면 서버 모두에게 알린다
local MOVE_SECONDS = 1 -- 다른 곳으로 옮겨 달라고 한 뒤 몸이 옮겨지기를 기다려 주는 시간
local PLANT_WORD = 3 -- 폭주가 끝나고, 작은 화살이 다시 꽂힌 성 앞에 선 뒤 한마디 하기까지(초)
local PLANT_FROM = 4 -- 꽂아 둔 화살을 받은 적이 없는 사람에게는 이 성부터 말한다
local READY_COOLDOWN = 2 -- "상태를 달라"는 요청을 다시 받아 주기까지의 시간(초)

-- 다른 모듈이 "자료를 불러온 뒤 할 일"을 걸어 둘 수 있다(게임패스 확인 등).
local loadHooks: { (Entry) -> () } = {}

function PlayerService.onLoaded(hook: (Entry) -> ())
	table.insert(loadHooks, hook)
end

function PlayerService.get(player: Player): Entry?
	return entries[player]
end

function PlayerService.all(): { [Player]: Entry }
	return entries
end

-- 다른 사람에게 보이는 폭풍 표시와 갈래 수를 맞춘다.
function PlayerService.refreshStorm(entry: Entry)
	entry.storming = Rules.inStorm(entry.session, Workspace:GetServerTimeNow())
	entry.player:SetAttribute("ArrowStorm", entry.storming)
	entry.player:SetAttribute("ArrowForks", Formulas.drawnForks(entry.profile, entry.storming))
end

-- 머리 위 이름에 레벨과, 3단계를 뛴 적이 있으면 그 횟수를 붙인다.
local function nameTag(entry: Entry)
	local character = entry.player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		local profile = entry.profile
		local text = string.format("%s · 레벨 %d", entry.player.DisplayName, profile.level)
		if profile.leaps[2] > 0 then
			text ..= string.format(" · 3단계 %d번", profile.leaps[2])
		end
		if entry.tagged ~= humanoid or entry.tag ~= text then
			entry.tagged, entry.tag = humanoid, text
			humanoid.DisplayName = text
		end
	end
end

-- 순위표와 다른 사람에게 보이는 값(화살 종류, 스킨, 발사 빠르기, 갈래 수)을 맞춘다.
function PlayerService.refresh(entry: Entry)
	local profile = entry.profile
	local player = entry.player
	if entry.arrowStat then
		entry.arrowStat.Value = profile.best
	end
	if entry.rebirthStat then
		entry.rebirthStat.Value = profile.rebirths
	end
	if entry.levelStat then
		entry.levelStat.Value = profile.level
	end
	nameTag(entry)
	player:SetAttribute("SkillLook", Skills.look(profile))
	player:SetAttribute("Place", entry.session.place)
	player:SetAttribute("LightLevel", Rules.touchPeak(profile))
	player:SetAttribute("Rebirths", profile.rebirths)
	player:SetAttribute("BestArrow", profile.best)
	player:SetAttribute("ArrowTier", profile.equipped)
	player:SetAttribute("ArrowSkin", profile.skin)
	for slot, name in LOOKS do
		player:SetAttribute(name, profile.shop[slot] or "")
	end
	player:SetAttribute("LookStand", if profile.shop.stand then Shop.trophies(profile) else "") -- 무엇을 놓을지까지 적는다
	player:SetAttribute("BowFinish", Codex.shown(profile, "bow"))
	player:SetAttribute("FloorMark", Codex.shown(profile, "floor"))
	player:SetAttribute("ArrowGlow", Codex.glowOf(profile, (Formulas.look(profile.equipped))))
	player:SetAttribute("ArrowRate", Formulas.rate(profile))
	PlayerService.refreshStorm(entry)
end

function PlayerService.sync(entry: Entry)
	if not (entry.loaded and entry.ready) then
		return
	end
	Rules.fillLoad(entry.profile, entry.session.place, Workspace:GetServerTimeNow())
	Rules.turnDaily(entry.profile, Workspace:GetServerTimeNow()) -- 저장할 까닭은 아니다. 다시 접속해도 같은 카드가 놓인다
	local waiting = table.clone(entry.unknownSkins)
	for id in entry.pendingSkins do
		waiting[id] = true
	end
	local state: Types.PublicState = {
		profile = Profile.copy(entry.profile),
		session = Rules.copySession(entry.session),
		paidSkins = table.clone(entry.paidSkins),
		waitSkins = waiting,
		saveOk = entry.saveOk,
		studio = RunService:IsStudio(),
	}
	entry.syncAt = os.clock()
	entry.syncDue = false
	Net.Sync:FireClient(entry.player, state)
end

-- 자료가 바뀌었을 때 부른다: 저장 표시, 겉으로 보이는 값 갱신, 화면 동기화.
function PlayerService.changed(entry: Entry)
	entry.dirty = true
	PlayerService.refresh(entry)
	PlayerService.sync(entry)
end

-- 보스가 쓰러질 때마다 부른다. 1초에 여러 마리가 쓰러져도 상태 전체는 정한 간격으로 모아 보낸다.
-- 맞을 때마다의 골드와 체력은 Hit 에 실려 가므로 화면은 늦지 않는다.
function PlayerService.changedOften(entry: Entry)
	if os.clock() - entry.syncAt >= Config.BATCH_SECONDS then
		PlayerService.changed(entry)
		return
	end
	entry.dirty = true
	entry.syncDue = true
	PlayerService.refresh(entry)
end

-- 접속마다 한 번, 처음 받은 날까지만. 아직 받은 적이 없으면 꽂아 둔 것이 내일 커진다고 말한다.
-- 첫 몇 분은 바쁘므로 그때는 4번 성부터 말한다.
-- 잇달아 무너지는 것이 끝나고, 작은 화살이 꽂힌 가장 높은 성 앞에 와서 섰을 때 말한다.
-- 마지막 보스가 새 화살을 주면 작은 화살은 다음 성 앞으로 간다. 옛 성 앞에서 말하면 무엇을 말하는지 모른다.
local function plantWord(entry: Entry)
	local character = entry.player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if
		entry.profile.plant > 0
		or entry.profile.rampage > 0
		or (entry.profile.plantDay == 0 and Profile.bestOwned(entry.profile) < PLANT_FROM)
		or not root
		or not root:IsA("BasePart")
		or Layout.zoneOf(root.Position.X, root.Position.Z) ~= Layout.slot(Profile.bestOwned(entry.profile))
	then
		entry.plantSince = 0
		return
	end
	if entry.plantSince == 0 then
		entry.plantSince = os.clock()
	elseif os.clock() - entry.plantSince >= PLANT_WORD then
		entry.firstPlant = false
		PlayerService.notice(
			entry.player,
			if entry.profile.plantDay == 0
				then "내 화살을 꽂아 뒀어요. 내일 오면 커져 있어요"
				else "꽂아 둔 화살, 내일은 더 커져 있어요"
		)
	end
end

-- 모아 둔 상태를 때가 되면 보낸다(CombatService 가 매 프레임 부른다).
function PlayerService.flush(entry: Entry)
	if entry.firstPlant then
		plantWord(entry)
	end
	if entry.syncDue and os.clock() - entry.syncAt >= Config.BATCH_SECONDS then
		PlayerService.sync(entry)
	end
end

-- 큰 기록(30번, 40번 … 화살)은 모두에게 알린다. 그보다 작은 일은 시끄러우므로 알리지 않는다.
-- 여러 단계를 뛴 것은 모두의 화면이 따로 알리므로(LeapShow) 여기서는 말하지 않는다.
function PlayerService.tellRecord(entry: Entry, before: number, loot: Types.Loot?)
	local best = entry.profile.best
	if best < RECORD_FROM or best // 10 <= before // 10 or (loot and loot.leap > 1) then
		return
	end
	local text = string.format(
		"%s님이 %d번 화살 %s 얻었습니다!",
		entry.player.DisplayName,
		best,
		Korean.object(Formulas.arrowDef(best).name)
	)
	for player in entries do
		PlayerService.notice(player, text)
	end
end

-- 모두의 화면에서 터질 일을 알린다. 같은 값이 이어져도 바뀐 것으로 보이게 앞자리에 차례를 센다(RareFx 가 읽는다).
function PlayerService.show(player: Player, name: string, value: number)
	local last = player:GetAttribute(name)
	player:SetAttribute(name, ((if type(last) == "number" then last else 0) // 1000 + 1) * 1000 + value)
end

function PlayerService.notice(player: Player, text: string)
	Net.Notice:FireClient(player, text)
end

local function addPlayTime(entry: Entry)
	local now = os.clock()
	entry.profile.seconds += math.max(0, math.floor(now - entry.clockAt))
	entry.clockAt = now
end

-- 저장소에서 늦게 온 자료로 갈아탄다. 성에 세우고 새로 시작한 것처럼 그린다.
local function adopt(entry: Entry, raw: any)
	entry.profile = Profile.sanitize(raw)
	entry.session = Rules.newSession(entry.profile)
	Return.restore(entry.profile, entry.session)
	entry.firstPlant = false
	entry.clockAt = os.clock()
	entry.dirty = false
	if entries[entry.player] == entry and entry.player.Parent then
		PlayerService.refresh(entry)
		PlayerService.bring(entry, Profile.bestOwned(entry.profile), true)
		PlayerService.sync(entry)
		PlayerService.notice(entry.player, "앞 서버의 마지막 저장을 찾아 이어서 합니다")
	end
end

-- 바뀐 것이 있으면 저장한다. 저장소에서 읽지 못한 접속은 기존 자료를 덮어쓰지 않도록 저장하지 않는다.
-- leave 면(나갈 때, 서버가 닫힐 때) 다른 서버가 바로 이어받게 잠금도 푼다.
function PlayerService.save(entry: Entry, leave: boolean?): boolean
	if leave then
		entry.leaving = true -- 이 저장이 실패하고 기다리던 자동 저장이 대신 쓰게 되더라도 잠금은 풀린다
	end
	if not entry.loaded or not entry.saveOk then
		return false
	end
	-- 다른 저장이 끝나기를 기다렸다가, 그 뒤에도 바뀐 것이 남아 있을 때만 다시 쓴다.
	while entry.saving do
		task.wait(0.1)
	end
	local ticket = entry.ticket
	if not entry.saveOk or not ticket then
		return false -- 기다리는 사이에 다른 서버가 이어받았다
	end
	local release = entry.leaving
	local dirty = entry.dirty
	if not dirty and (entry.released or not (release or DataService.stale(ticket))) then
		return true
	end
	entry.saving = true
	if dirty then
		addPlayTime(entry)
		-- 짐과 그것을 센 시각은 늘 함께 저장한다. 서 있던 곳의 짐이 "비운 동안"으로 셈해지지 않게 지금까지를 먼저 센다.
		local now = Workspace:GetServerTimeNow()
		Rules.fillLoad(entry.profile, entry.session.place, now)
		Return.keep(entry.profile, entry.session, now)
	end
	entry.dirty = false
	local status, late = DataService.save(entry.player.UserId, if dirty then Profile.pack(entry.profile) else nil, ticket, release)
	if status == "ok" then
		entry.released = release
	elseif status == "newer" then
		-- 앞 서버의 마지막 저장이 내가 들어온 뒤에 닿았다. 그쪽이 더 많이 논 자료이므로 그것으로 이어서 한다.
		entry.released = release
		adopt(entry, late)
	elseif dirty then
		entry.dirty = true
	end
	entry.saving = false
	if status == "lost" then
		entry.saveOk = false
		if entries[entry.player] == entry and not release then
			PlayerService.sync(entry)
			PlayerService.notice(entry.player, "다른 서버에서 이어서 하고 있습니다. 다시 접속해 보세요.")
		end
	end
	return status == "ok"
end

local function makeLeaderstats(entry: Entry)
	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"

	local arrow = Instance.new("IntValue")
	arrow.Name = "화살" -- 이제까지 얻은 가장 높은 화살 번호
	arrow.Parent = folder

	local rebirths = Instance.new("IntValue")
	rebirths.Name = "환생"
	rebirths.Parent = folder

	local level = Instance.new("IntValue")
	level.Name = "레벨"
	level.Parent = folder

	entry.levelStat = level
	entry.arrowStat = arrow
	entry.rebirthStat = rebirths
	folder.Parent = entry.player
end

-- 성 앞에 세운다. stage 가 없으면 가진 가장 좋은 화살로 부술 성이다(시작점에서 먼 성까지 매번 걷지 않게).
-- late 면 자료를 불러온 뒤다: 그사이 시작점을 떠나 걷고 있던 사람은 끌어오지 않는다.
local function placeAtFront(entry: Entry, character: Model, late: boolean, stage: number?, place: Types.Place?)
	local deadline = os.clock() + ENTER_WAIT
	while not character:IsDescendantOf(Workspace) do
		if os.clock() > deadline then
			return
		end
		task.wait()
	end
	local root = character:WaitForChild("HumanoidRootPart", 10)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not root or not root:IsA("BasePart") or not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	task.wait() -- 로블록스가 시작점에 놓는 일이 끝난 뒤에 옮긴다
	if entry.loaded and entry.player.Character == character then
		nameTag(entry)
	end
	if entries[entry.player] ~= entry or entry.player.Character ~= character then
		return
	end
	local away = Vector3.new(root.Position.X - Layout.SPAWN_X, 0, root.Position.Z - Layout.SPAWN_Z)
	if late and away.Magnitude > WALKED_AWAY then
		return
	end
	if (place or "castle") ~= entry.session.place then
		return -- 기다리는 사이에 다른 곳으로 가기로 했다
	end
	local x, z
	if place == "giant" then
		-- 거인을 둘러싸고 저마다의 자리에 서서 거인을 본다.
		x, z = Layout.giantStart(entry.seat)
	elseif place then
		x, z = Layout.fieldStart(place)
	else
		x, z = Layout.startPoint(stage or Profile.bestOwned(entry.profile))
	end
	local y = math.max(3, humanoid.HipHeight + root.Size.Y / 2) + 0.5
	-- 정면에서 조금 비켜선다: 내 등이 보스를 가리지 않고, 여러 사람이 한 점에 겹쳐 서지 않는다.
	local look = Vector3.new(Layout.Giant.x, y, Layout.Giant.targetZ)
	if place ~= "giant" then
		x += (START_SIDE + math.random() * START_SPREAD) * (if math.random() < 0.5 then -1 else 1)
		look = Vector3.new(x, y, Layout.WALL_Z)
	end
	if Workspace.StreamingEnabled then
		-- 지금은 꺼 두었다(default.project.json). 켜더라도 먼 섬의 바닥이 먼저 온 뒤에 세운다.
		pcall(function()
			entry.player:RequestStreamAroundAsync(Vector3.new(x, y, z), STREAM_WAIT)
		end)
		if entries[entry.player] ~= entry or entry.player.Character ~= character then
			return
		end
	end
	character:PivotTo(CFrame.lookAt(Vector3.new(x, y, z), look))
	entry.starts += 1
	entry.player:SetAttribute("ArrowStart", entry.starts)
end

-- 지금 몸을 옮길 수 있는가(쓰러져 있거나 아직 몸이 없으면 못 옮긴다).
function PlayerService.canMove(entry: Entry): boolean
	local character = entry.player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0 and character ~= nil and character:FindFirstChild("HumanoidRootPart") ~= nil
end

-- 마차 길, 채석장, 거인의 섬의 시작 자리로 옮긴다.
function PlayerService.bringField(entry: Entry, place: Types.Place)
	local character = entry.player.Character
	if character then
		entry.movingUntil = os.clock() + MOVE_SECONDS
		task.spawn(placeAtFront, entry, character, false, nil, place)
	end
end

-- 그 성 앞으로 옮긴다. 이미 그 자리 앞에 서 있으면(10번을 넘는 성끼리) 걷던 자리를 그대로 둔다.
function PlayerService.bring(entry: Entry, stage: number, always: boolean)
	local character = entry.player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not root or not root:IsA("BasePart") then
		return -- 다시 태어날 때 가장 좋은 화살의 성 앞에 선다
	end
	if not always and Layout.zoneOf(root.Position.X, root.Position.Z) == Layout.slot(stage) then
		return
	end
	entry.movingUntil = os.clock() + MOVE_SECONDS
	task.spawn(placeAtFront, entry, character, false, stage)
end

-- 환생: 먼저 성 앞에 세우고, 그 뒤에 상태를 보낸다. 화면은 상태를 받는 순간 연출을 시작하므로 차례가 중요하다.
-- 세우는 일이 늦어지면(다시 태어나는 중 등) 기다리지 않고 보낸다.
function PlayerService.bringThenSync(entry: Entry, stage: number)
	entry.dirty = true
	entry.movingUntil = os.clock() + MOVE_SECONDS -- 몸이 아직 마차 길에 있는 동안 쏜 화살이 그곳으로 되돌리지 않게 한다
	PlayerService.refresh(entry)
	local sent = false
	local function send()
		if not sent and entries[entry.player] == entry then
			sent = true
			PlayerService.sync(entry)
		end
	end
	task.delay(PLACE_WAIT, send)
	local character = entry.player.Character
	if character and character:FindFirstChild("HumanoidRootPart") then
		task.spawn(function()
			placeAtFront(entry, character, false, stage)
			send()
		end)
	else
		send()
	end
end

local function hold(userId: number)
	leaving[userId] = (leaving[userId] or 0) + 1
end

local function letGo(userId: number)
	local left = (leaving[userId] or 1) - 1
	if left > 0 then
		leaving[userId] = left
	else
		leaving[userId] = nil
	end
end

-- 읽었지만 아직 시작하지 않은 사람의 잠금을 푼다. 쓸 것은 없다.
local function unlock(entry: Entry)
	if entry.ticket and entry.saveOk and not entry.released then
		entry.released = true
		DataService.save(entry.player.UserId, nil, entry.ticket, true)
	end
end

local closing = false -- 서버가 닫히고 있다

local function onPlayerAdded(player: Player)
	if entries[player] then
		return
	end
	local now = os.clock()
	local profile = Profile.new()
	local entry: Entry = {
		player = player,
		profile = profile,
		session = Rules.newSession(profile),
		paidSkins = {},
		unknownSkins = {},
		pendingSkins = {},
		shopAt = -100,
		loaded = false,
		ready = false,
		readyAt = 0,
		saveOk = false,
		dirty = false,
		saving = false,
		ticket = nil,
		leaving = false,
		released = false,
		tokens = Config.Combat.bucketSize,
		tokenAt = now,
		actionTokens = Config.Combat.actionsPerSecond,
		actionAt = now,
		firing = false,
		storming = false,
		starts = 0,
		lastShotAt = 0,
		lastAimAt = 0,
		clockAt = now,
		seat = 1,
		goAt = -100,
		movingUntil = -100,
		syncAt = -100,
		syncDue = false,
		arrowStat = nil,
		rebirthStat = nil,
		levelStat = nil,
		tagged = nil,
		tag = "",
		firstPlant = false,
		plantSince = 0,
	}
	entries[player] = entry
	makeLeaderstats(entry)
	PlayerService.refresh(entry)
	player.CharacterAdded:Connect(function(character: Model)
		if entry.loaded then
			-- 다시 태어나면 성 앞이다. 마차 길에 있었더라도 그곳을 떠난 것으로 친다.
			if entry.session.place ~= "castle" then
				Rules.enterPlace(entry.profile, entry.session, "castle", Workspace:GetServerTimeNow())
				PlayerService.changed(entry)
			end
			placeAtFront(entry, character, false)
		end
	end)

	local userId = player.UserId
	local waitUntil = os.clock() + REJOIN_WAIT
	while leaving[userId] and os.clock() < waitUntil do
		task.wait(0.1)
	end
	if entries[player] ~= entry then
		return -- 기다리는 사이에 나갔다
	end

	hold(userId)
	local ok, raw, ticket = DataService.load(userId, function()
		return entries[player] == entry
	end)
	if entries[player] ~= entry or closing then
		if ticket then
			DataService.save(userId, nil, ticket, true) -- 불러오는 사이에 나갔다. 붙인 잠금을 푼다
		end
		letGo(userId)
		return
	end
	letGo(userId)
	entry.ticket = ticket
	entry.profile = Profile.sanitize(raw)
	entry.session = Rules.newSession(entry.profile)
	-- 접속하지 않은 동안 쌓인 짐과 자란 화살. 다른 서버가 적은 시각과 견주므로 서버 시각으로 잰다.
	local serverNow = Workspace:GetServerTimeNow()
	local plantedBefore = entry.profile.plantDay > 0
	Return.grant(entry.profile, serverNow) -- arrive 가 비운 시간을 지우기 앞에서
	entry.firstPlant = not plantedBefore
	Rules.arrive(entry.profile, entry.session, serverNow)
	Return.restore(entry.profile, entry.session)
	-- 더 새로운 판에서 저장한 자료는 이 서버가 모르는 내용이 있을 수 있다. 읽기만 하고 덮어쓰지 않는다.
	local newer = ok and Profile.isNewer(raw)
	entry.saveOk = ok and not newer
	entry.clockAt = os.clock()

	for _, hook in loadHooks do
		hook(entry)
		if entries[player] ~= entry then
			return -- 잠금은 onPlayerRemoving 이 푼다
		elseif closing then
			return -- 잠금은 BindToClose 가 풀었다
		end
	end

	-- 쓰고 있던 스킨을 지금도 가지고 있는지 확인한다(게임패스 확인이 끝난 뒤에야 알 수 있다).
	-- 확인 자체를 하지 못한 스킨은 그대로 둔다: 잠깐의 장애 때문에 산 스킨이 벗겨지면 안 된다.
	local skin = entry.profile.skin
	if not Rules.ownsSkin(entry.profile, entry.paidSkins, skin) and not entry.unknownSkins[skin] then
		entry.profile.skin = "default"
	end
	Shop.tidy(entry.profile, entry.paidSkins, entry.unknownSkins)

	entry.loaded = true
	PlayerService.refresh(entry)
	PlayerService.sync(entry)
	if player.Character then
		task.spawn(placeAtFront, entry, player.Character, true)
	end
	if newer then
		PlayerService.notice(player, "더 새로운 버전에서 저장한 진행입니다. 다시 접속해 보세요.")
	elseif not ok then
		if RunService:IsStudio() then
			PlayerService.notice(player, "스튜디오에서는 게임을 게시하고 'API 서비스 접근'을 켜야 저장됩니다.")
		else
			PlayerService.notice(player, "저장 서버에 연결하지 못했습니다. 다시 접속해 보세요.")
		end
	end
end

-- 나가기 전에 셈을 맞춘다. 조각 비로 모아 둔 것을 돌려주고(다음 접속에는 주머니가 비어 있다),
-- 마차 길이나 채석장에 가만히 서 있기만 했어도 짐을 센 시각은 적는다.
local function settle(entry: Entry)
	if not entry.loaded then
		return
	end
	if entry.session.place ~= "castle" then
		entry.dirty = true
	end
	if entry.session.rain.gold + entry.session.rain.mats > 0 then
		Rain.pour(entry.profile, entry.session.rain)
		entry.dirty = true
	end
end

local function onPlayerRemoving(player: Player)
	local entry = entries[player]
	if not entry then
		return
	end
	local userId = player.UserId
	hold(userId)
	settle(entry)
	if not entry.loaded then
		unlock(entry)
	else
		PlayerService.save(entry, true)
	end
	entries[player] = nil
	letGo(userId)
end

function PlayerService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	Net.Ready.OnServerEvent:Connect(function(player: Player)
		local entry = entries[player]
		if not entry then
			return
		end
		-- 되풀이해서 보내도 상태 전체를 다시 보내 주는 것은 잠깐에 한 번뿐이다.
		local now = os.clock()
		if entry.ready and now - entry.readyAt < READY_COOLDOWN then
			return
		end
		entry.ready = true
		entry.readyAt = now
		PlayerService.sync(entry)
	end)

	-- 주기 저장
	task.spawn(function()
		while true do
			task.wait(Config.AUTOSAVE_SECONDS)
			for _, entry in entries do
				task.spawn(PlayerService.save, entry) -- 쓸 것이 없으면 가끔 잠금만 새로 적는다
			end
		end
	end)

	-- 서버가 닫힐 때 모두 저장하고 기다린다.
	game:BindToClose(function()
		closing = true
		local pending = 0
		for _, entry in entries do
			pending += 1
			settle(entry)
			task.spawn(function()
				if entry.loaded then
					PlayerService.save(entry, true)
				else
					unlock(entry)
				end
				pending -= 1
			end)
		end
		local deadline = os.clock() + 20
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return PlayerService
