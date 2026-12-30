--!strict
-- 접속한 사람마다 저장 자료를 들고 있고, 불러오기/저장/화면 동기화를 맡는다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Profile = require(Shared:WaitForChild("Profile"))
local Types = require(Shared:WaitForChild("Types"))

local DataService = require(script.Parent:WaitForChild("DataService"))

export type Entry = {
	player: Player,
	profile: Types.Profile,
	passes: { [string]: boolean }, -- 가진 게임 패스 꾸미기
	unknown: { [string]: boolean }, -- 가졌는지 확인하지 못한 꾸미기(로블록스가 답을 주지 않음)
	loaded: boolean, -- 자료를 다 불러왔는가
	ready: boolean, -- 화면이 상태를 달라고 했는가
	readyAt: number,
	saveOk: boolean, -- 저장소에서 제대로 읽었는가(아니면 저장하지 않는다)
	dirty: boolean,
	saving: boolean,
	clockAt: number,
	order: number, -- 들어온 순서(자리 배정에 쓴다)
	stickerStat: IntValue?,
}

local PlayerService = {}

local entries: { [Player]: Entry } = {}
local orderCounter = 0

-- 나가면서 저장하고 있는 사람(userId -> 진행 중인 수). 같은 사람이 곧바로 이 서버로 돌아오면
-- 그 저장이 끝난 뒤에 불러와야 옛 자료를 읽지 않는다.
local leaving: { [number]: number } = {}
local REJOIN_WAIT = 15
local READY_COOLDOWN = 2

local loadHooks: { (Entry) -> () } = {}
local readyHooks: { (Entry) -> () } = {}

-- 자료를 불러온 뒤 할 일(게임 패스 확인 등).
function PlayerService.onLoaded(hook: (Entry) -> ())
	table.insert(loadHooks, hook)
end

-- 화면이 준비됐다고 알려 왔을 때 할 일(책 상태 보내기 등).
function PlayerService.onReady(hook: (Entry) -> ())
	table.insert(readyHooks, hook)
end

function PlayerService.get(player: Player): Entry?
	return entries[player]
end

function PlayerService.all(): { [Player]: Entry }
	return entries
end

function PlayerService.count(): number
	local count = 0
	for _ in entries do
		count += 1
	end
	return count
end

-- 순위표와 다른 사람에게 보이는 값을 맞춘다.
function PlayerService.refresh(entry: Entry)
	if entry.stickerStat then
		entry.stickerStat.Value = Profile.stickerCount(entry.profile)
	end
	entry.player:SetAttribute("Scarf", entry.profile.scarf)
	entry.player:SetAttribute("Hat", entry.profile.hat)
end

function PlayerService.sync(entry: Entry)
	if not (entry.loaded and entry.ready) then
		return
	end
	local state: Types.PublicState = {
		profile = Profile.copy(entry.profile),
		passes = table.clone(entry.passes),
		saveOk = entry.saveOk,
		studio = RunService:IsStudio(),
	}
	Net.Sync:FireClient(entry.player, state)
end

-- 자료가 바뀌었을 때 부른다: 저장 표시, 겉으로 보이는 값 갱신, 화면 동기화.
function PlayerService.changed(entry: Entry)
	entry.dirty = true
	PlayerService.refresh(entry)
	PlayerService.sync(entry)
end

function PlayerService.notice(player: Player, text: string)
	Net.Notice:FireClient(player, text)
end

local function addPlayTime(entry: Entry)
	local now = os.clock()
	entry.profile.seconds += math.max(0, math.floor(now - entry.clockAt))
	entry.clockAt = now
end

-- 바뀐 것이 있으면 저장한다. 저장소에서 읽지 못한 접속은 기존 자료를 덮어쓰지 않도록 저장하지 않는다.
function PlayerService.save(entry: Entry): boolean
	if not entry.loaded or not entry.saveOk then
		return false
	end
	while entry.saving do
		task.wait(0.1)
	end
	if not entry.dirty then
		return true
	end
	entry.saving = true
	addPlayTime(entry)
	entry.dirty = false
	local ok = DataService.save(entry.player.UserId, Profile.copy(entry.profile))
	if not ok then
		entry.dirty = true
	end
	entry.saving = false
	return ok
end

local function makeLeaderstats(entry: Entry)
	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"
	local stickers = Instance.new("IntValue")
	stickers.Name = "스티커"
	stickers.Parent = folder
	entry.stickerStat = stickers
	folder.Parent = entry.player
end

local function onPlayerAdded(player: Player)
	if entries[player] then
		return
	end
	orderCounter += 1
	local entry: Entry = {
		player = player,
		profile = Profile.new(),
		passes = {},
		unknown = {},
		loaded = false,
		ready = false,
		readyAt = 0,
		saveOk = false,
		dirty = false,
		saving = false,
		clockAt = os.clock(),
		order = orderCounter,
		stickerStat = nil,
	}
	entries[player] = entry
	makeLeaderstats(entry)
	PlayerService.refresh(entry)

	local waitUntil = os.clock() + REJOIN_WAIT
	while leaving[player.UserId] and os.clock() < waitUntil do
		task.wait(0.1)
	end
	if entries[player] ~= entry then
		return -- 기다리는 사이에 나갔다
	end

	local ok, raw = DataService.load(player.UserId)
	if entries[player] ~= entry then
		return -- 불러오는 사이에 나갔다
	end
	-- 불러오는 동안 이번 접속에서 이미 얻은 스티커가 있으면 합친다(늦게 끝난 불러오기가 지우지 않게).
	local earned = entry.profile.stickers
	entry.profile = Profile.sanitize(raw)
	for index, has in earned do
		if has and not entry.profile.stickers[index] then
			entry.profile.stickers[index] = true
			entry.dirty = true
		end
	end
	entry.saveOk = ok
	entry.clockAt = os.clock()

	for _, hook in loadHooks do
		hook(entry)
		if entries[player] ~= entry then
			return
		end
	end

	-- 쓰고 있던 꾸미기를 지금도 쓸 수 있는지 확인한다. 확인 자체를 하지 못한 것은 그대로 둔다.
	local profile = entry.profile
	if not Profile.canUse(entry.passes, profile.scarf) and not entry.unknown[profile.scarf] then
		profile.scarf = Config.DEFAULT_SCARF
	end
	if not Profile.canUse(entry.passes, profile.hat) and not entry.unknown[profile.hat] then
		profile.hat = Config.DEFAULT_HAT
	end

	entry.loaded = true
	PlayerService.refresh(entry)
	PlayerService.sync(entry)
	if not ok then
		if RunService:IsStudio() then
			PlayerService.notice(player, "스튜디오에서는 게임을 게시하고 'API 서비스 접근'을 켜야 저장됩니다.")
		else
			PlayerService.notice(player, "저장 서버에 연결하지 못했습니다. 다시 접속해 보세요.")
		end
	end
end

local function onPlayerRemoving(player: Player)
	local entry = entries[player]
	if not entry then
		return
	end
	local userId = player.UserId
	leaving[userId] = (leaving[userId] or 0) + 1
	PlayerService.save(entry)
	entries[player] = nil
	local left = (leaving[userId] or 1) - 1
	if left > 0 then
		leaving[userId] = left
	else
		leaving[userId] = nil
	end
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
		for _, hook in readyHooks do
			hook(entry)
		end
	end)

	-- 주기 저장
	task.spawn(function()
		while true do
			task.wait(Config.AUTOSAVE_SECONDS)
			for _, entry in entries do
				if entry.dirty then
					task.spawn(PlayerService.save, entry)
				end
			end
		end
	end)

	-- 서버가 닫힐 때 모두 저장하고 기다린다.
	game:BindToClose(function()
		local pending = 0
		for _, entry in entries do
			pending += 1
			task.spawn(function()
				PlayerService.save(entry)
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
