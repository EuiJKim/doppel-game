-- 시험용 작은 세계: 서버 하나와 클라이언트 여럿을 세우고, 플레이어·캐릭터·입력·저장소를 흉내 낸다.

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local Engine = require("./Engine")

local R = Engine.R
local Vector3, CFrame, Enum = R.Vector3, R.CFrame, R.Enum

local Sim = {}
Sim.__index = Sim

local Client = {}
Client.__index = Client

local placeCache = {}
local function readPlace(path)
	local bytes = placeCache[path]
	if not bytes then
		bytes = fs.readFile(path)
		placeCache[path] = bytes
	end
	return bytes
end

export type Options = Engine.Options & { place: string? }

function Sim.new(options)
	options = options or {}
	local self = setmetatable({}, Sim)
	self.engine = Engine.new(options)
	self.sched = self.engine.sched
	self.placeBytes = readPlace(options.place or "build/ArrowGrow.rbxl")
	self.clients = {}
	self.dt = 1 / 60
	self.moveLag = 0 -- 서버가 옮긴 사람의 자리가 화면에 늦게 오는 시간(초). 소식(latency)과 차례가 뒤바뀌는 경우를 시험한다
	self.attributeLag = 0 -- 플레이어에 붙은 표시가 화면에 늦게 오는 시간(초)
	self.patch = options.patch -- function(Config, shared) : 서버와 클라이언트의 Config 를 같은 식으로 고친다
	local sim = self
	self.engine.preFrame = {
		function()
			sim:replicate()
		end,
	}
	return self
end

-- 저장소 흉내. mode: "ok" 정상, "noaccess" 저장소를 열 수 없음, "failing" 요청이 늘 실패.
function Sim.newStore(mode)
	-- meta: 키에 붙은 메타데이터. claims: 내용은 그대로 두고 메타데이터만 쓴 횟수(읽으면서 잠그기, 잠금 풀기).
	return {
		mode = mode or "ok",
		data = {},
		meta = {},
		gets = 0,
		sets = 0,
		claims = 0,
		failNext = 0,
		lastSetAt = {},
		minInterval = math.huge,
		delay = 0.1,
	}
end

local function checkStorable(value, path)
	local kind = type(value)
	if kind == "number" then
		assert(value == value and math.abs(value) ~= math.huge, "저장할 수 없는 수(NaN/무한대): " .. path)
	elseif kind == "table" then
		assert(getmetatable(value) == nil, "저장할 수 없는 표: " .. path)
		local count, strings = 0, 0
		for key in value do
			count += 1
			if type(key) == "string" then
				strings += 1
			else
				assert(type(key) == "number", "저장할 수 없는 키: " .. path)
			end
		end
		assert(strings == 0 or strings == count, "숫자 키와 글자 키가 섞인 표는 저장하면 깨진다: " .. path)
		if strings == 0 then
			assert(count == #value, "빈 칸이 있는 배열은 저장하면 깨진다: " .. path)
		end
		for key, item in value do
			checkStorable(item, path .. "." .. tostring(key))
		end
	elseif kind ~= "string" and kind ~= "boolean" and kind ~= "nil" then
		error("저장할 수 없는 값 종류(" .. kind .. "): " .. path)
	end
end

-- 메타데이터는 열쇠 50자, 값 250자, 모두 합쳐 300자까지다.
local function checkMetadata(metadata)
	assert(type(metadata) == "table", "메타데이터는 표여야 한다")
	for key, value in metadata do
		assert(type(key) == "string" and #key <= 50, "메타데이터의 열쇠")
		assert(#tostring(value) <= 250, "메타데이터의 값이 길다: " .. key)
	end
	assert(#serde.encode("json", metadata) <= 300, "메타데이터가 300자를 넘는다")
end

-- 서버마다 손잡이를 따로 준다. 같은 저장소를 서버 둘이 함께 쓸 수 있다.
function Sim:attachStore(world, store)
	local sched = self.sched
	local handle = {}
	local function request(seconds)
		sched:wait(seconds)
		if world.crashed then
			sched:wait(1e9) -- 죽은 서버의 요청은 끝나지 않는다
		end
	end
	local function maybeFail()
		if store.mode == "failing" then
			error("DataStore 요청 실패(흉내)")
		end
		if store.failNext > 0 then
			store.failNext -= 1
			error("DataStore 요청 실패(흉내)")
		end
	end
	-- 지금 값과, 그 값의 정보(DataStoreKeyInfo). 키가 없으면 둘 다 nil.
	local function current(key)
		local raw = store.data[key]
		if raw == nil then
			return nil, nil
		end
		local held = store.meta[key] or {}
		return serde.decode("json", raw),
			{
				GetMetadata = function()
					return table.clone(held.metadata or {})
				end,
				GetUserIds = function()
					return table.clone(held.userIds or {})
				end,
			}
	end
	local function write(key, encoded)
		local last = store.lastSetAt[key]
		if last then
			store.minInterval = math.min(store.minInterval, sched.now - last)
		end
		store.lastSetAt[key] = sched.now
		store.data[key] = encoded
	end
	function handle.GetAsync(_self, key)
		assert(type(key) == "string", "GetAsync(키)")
		request(store.getDelay or store.delay)
		store.gets += 1
		maybeFail()
		return current(key)
	end
	-- 옛 판의 서버가 쓰던 것. 메타데이터를 주지 않으면 있던 것이 지워진다.
	function handle.SetAsync(_self, key, value)
		assert(type(key) == "string", "SetAsync(키, 값)")
		checkStorable(value, key)
		request(store.setDelay or store.delay)
		store.sets += 1
		maybeFail()
		write(key, serde.encode("json", value))
		store.meta[key] = nil
	end
	-- 읽고 고쳐 쓰기. 다른 서버와 겹치면 고치는 함수를 다시 부르므로, 늘 두 번 불러 본다.
	-- 내용을 바꾸는 것은 쓰기(sets)로, 내용을 그대로 두거나 그만두는 것은 읽기(gets)로 센다.
	function handle.UpdateAsync(_self, key, transform)
		assert(type(key) == "string" and type(transform) == "function", "UpdateAsync(키, 함수)")
		if store.failUpdates then
			request(store.delay)
			store.gets += 1
			error("DataStore 쓰기 실패(흉내)")
		end
		local value = transform(current(key))
		local changes = value ~= nil and store.data[key] ~= nil and serde.encode("json", value) ~= serde.encode("json", (current(key)))
		request(if changes then store.setDelay or store.delay else store.getDelay or store.delay)
		if changes then
			store.sets += 1
		else
			store.gets += 1
		end
		maybeFail()
		local result, userIds, metadata = transform(current(key))
		if result == nil then
			return nil
		end
		checkStorable(result, key)
		if changes then
			write(key, serde.encode("json", result))
		else
			store.claims += 1
			store.data[key] = serde.encode("json", result)
		end
		if metadata then
			checkMetadata(metadata)
		end
		store.meta[key] = { metadata = metadata, userIds = userIds }
		if store.loseReply and store.loseReply > 0 then
			store.loseReply -= 1
			error("DataStore 답을 받지 못했다(흉내. 쓰기는 됐다)")
		end
		return current(key)
	end
	store.lastSetAt = {} -- 서버가 바뀌면 시계도 새로 시작한다
	world.datastore = setmetatable({ handle = handle }, { __index = store, __newindex = store })
end

-- 서버가 갑자기 죽는다: 나가는 사람의 저장도, 닫힐 때의 저장도 하지 못한다.
function Sim:crashServer()
	local server = self.server
	server.crashed = true
	server.running = false
	for _, client in self.clients do
		if client.world.server == server then
			client.world.connected = false
			client.world.running = false
		end
	end
end

-- 시험은 게임 패스 번호가 없는 상태에서 시작한다. 기획자가 번호를 넣어도 시험이 달라지지 않는다.
local function patchConfig(self, world)
	local function shared(name)
		return self.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	local Config = shared("Config")
	for id in Config.Passes do
		Config.Passes[id] = 0
	end
	if self.patch then
		self.patch(Config, shared)
	end
end

function Sim:startServer(options)
	options = options or {}
	local engine = self.engine
	local world = engine:createWorld("server", self.placeBytes)
	self.server = world
	if options.store then
		self:attachStore(world, options.store)
	end
	patchConfig(self, world)
	for _, item in world.dm:GetService("ServerScriptService"):GetDescendants() do
		if item.ClassName == "Script" then
			engine:runScript(world, item)
		end
	end
	world.running = true
	return world
end

local function buildCharacter(name, position)
	local model = R.Instance.new("Model")
	model.Name = name

	local root = R.Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Transparency = 1
	-- 캐릭터는 +X(성이 늘어선 쪽)를 보고 선다.
	root.CFrame = CFrame.new(position) * CFrame.Angles(0, -math.pi / 2, 0)
	root.Parent = model
	model.PrimaryPart = root

	local hand = R.Instance.new("Part")
	hand.Name = "RightHand"
	hand.Size = Vector3.new(1, 1, 1)
	hand.CFrame = root.CFrame * CFrame.new(1.5, 0, -1)
	hand.Parent = model

	local humanoid = R.Instance.new("Humanoid")
	humanoid.MaxHealth = 100
	humanoid.Health = 100
	humanoid.Parent = model
	return model
end

function Sim:addClient(options)
	options = options or {}
	local engine = self.engine
	local server = self.server
	local userId = options.userId or (1000 + #self.clients + 1)
	local name = options.name or ("Tester" .. (#self.clients + 1))

	local serverPlayer = R.Instance.new("Player")
	serverPlayer.Name = name
	serverPlayer.DisplayName = name
	serverPlayer.UserId = userId

	local world = engine:createWorld("client", self.placeBytes)
	world.server = server
	world.serverPlayer = serverPlayer
	server.clientOfPlayer[serverPlayer] = world
	if options.touch then
		world.input = { TouchEnabled = true, MouseEnabled = false, KeyboardEnabled = false, GamepadEnabled = false }
	end
	if options.input then
		world.input = options.input -- 달린 장치를 직접 정한다(예: 터치 화면이 달린 노트북)
	end
	if options.noPreferredInput then
		world.preferredInputMissing = true -- "주로 쓰는 조작 장치" 값을 읽을 수 없는 경우
	end
	if options.viewport then
		world.viewport = options.viewport
	end

	local players = world.dm:GetService("Players")
	local localPlayer = R.Instance.new("Player")
	localPlayer.Name = name
	localPlayer.DisplayName = name
	localPlayer.UserId = userId
	localPlayer.Parent = players
	players.LocalPlayer = localPlayer

	local playerGui = R.Instance.new("PlayerGui")
	playerGui.Parent = localPlayer
	local playerScripts = R.Instance.new("PlayerScripts")
	playerScripts.Parent = localPlayer

	local camera = R.Instance.new("Camera")
	camera.Parent = world.dm:GetService("Workspace")
	world.dm:GetService("Workspace").CurrentCamera = camera

	local client = setmetatable({
		sim = self,
		engine = engine,
		world = world,
		player = localPlayer,
		serverPlayer = serverPlayer,
		name = name,
		userId = userId,
		mirrors = {}, -- 다른 플레이어의 서버 Player -> 이 클라이언트 쪽 Player
		inputs = {},
	}, Client)
	world.client = client
	table.insert(self.clients, client)
	if options.touch and not options.lateTouchGui then
		client:addTouchGui()
	end

	patchConfig(self, world)

	-- 서버가 만든 맵이 클라이언트에도 보인다.
	local arrowWorld = server.dm:GetService("Workspace"):FindFirstChild("ArrowWorld")
	if arrowWorld then
		arrowWorld:Clone().Parent = world.dm:GetService("Workspace")
		-- 조명과 하늘도 서버 것이 전해진다
		local from, to = server.dm:GetService("Lighting"), world.dm:GetService("Lighting")
		to.ClockTime = from.ClockTime
		for _, key in { "Ambient", "OutdoorAmbient", "Brightness" } do
			local ok, value = pcall(function()
				return from[key]
			end)
			if ok and value ~= nil then
				to[key] = value
			end
		end
		for _, child in from:GetChildren() do
			child:Clone().Parent = to
		end
	end

	-- 접속
	serverPlayer.Parent = server.dm:GetService("Players")
	engine:fire(server.dm:GetService("Players"), "PlayerAdded", engine:wrap(serverPlayer))
	self.sched:flushDeferred()

	if options.character ~= false then
		client:spawnCharacter(options.position)
	end

	if options.scripts ~= false then
		client:startScripts()
	end
	return client
end

-- 서버 쪽 자료를 클라이언트 쪽으로 옮긴다(실제 로블록스의 복제를 흉내).
function Sim:replicate()
	local server = self.server
	if not server then
		return
	end
	for _, owner in self.clients do
		if not owner.world.connected then
			continue
		end
		-- 자기 캐릭터의 위치는 클라이언트가 정하고 서버가 받는다.
		if owner.character and owner.serverCharacter then
			local root = owner.character:FindFirstChild("HumanoidRootPart")
			local serverRoot = owner.serverCharacter:FindFirstChild("HumanoidRootPart")
			if root and serverRoot then
				if owner.pushedCFrame and serverRoot.CFrame ~= owner.pushedCFrame then
					-- 서버가 캐릭터를 옮겼다(성 앞에 세워 주기). 그 자리를 따른다(moveLag 만큼 늦게)
					owner.moveAt = owner.moveAt or self.sched.now + self.moveLag
					if self.sched.now >= owner.moveAt then
						root.CFrame = serverRoot.CFrame
						owner.pushedCFrame = serverRoot.CFrame
						owner.moveAt = nil
					end
				else
					serverRoot.CFrame = root.CFrame
					owner.pushedCFrame = serverRoot.CFrame
					owner.moveAt = nil
				end
			end
			-- 서버가 캐릭터에 쥐여 준 도구(활)가 클라이언트에도 보인다.
			local tool = owner.serverCharacter:FindFirstChildOfClass("Tool")
			if tool and not owner.character:FindFirstChildOfClass("Tool") then
				tool:Clone().Parent = owner.character
			end
			local localTool = owner.character:FindFirstChildOfClass("Tool")
			local handle = localTool and localTool:FindFirstChild("Handle")
			if handle and root then
				handle.CFrame = root.CFrame * CFrame.new(1.5, 0.5, -1.5)
			end
		end
		-- 플레이어에 붙은 표시(attribute)는 모든 클라이언트에 보인다.
		for _, viewer in self.clients do
			if not viewer.world.connected then
				continue
			end
			local target
			if viewer == owner then
				target = viewer.player
			else
				target = viewer.mirrors[owner.serverPlayer]
				if not target then
					target = R.Instance.new("Player")
					target.Name = owner.name
					target.UserId = owner.userId
					target.DisplayName = owner.name
					target.Parent = viewer.world.dm:GetService("Players")
					viewer.mirrors[owner.serverPlayer] = target
					self.engine:fire(viewer.world.dm:GetService("Players"), "PlayerAdded", self.engine:wrap(target))
				end
				-- 다른 사람의 캐릭터도 보인다.
				if owner.serverCharacter then
					local mirrorCharacter = target.Character
					if not mirrorCharacter then
						mirrorCharacter = buildCharacter(owner.name, Vector3.new(0, 3, 0))
						mirrorCharacter.Parent = viewer.world.dm:GetService("Workspace")
						target.Character = mirrorCharacter
					end
					local from = owner.serverCharacter:FindFirstChild("HumanoidRootPart")
					local to = mirrorCharacter:FindFirstChild("HumanoidRootPart")
					if from and to then
						to.CFrame = from.CFrame
					end
					local held = owner.serverCharacter:FindFirstChildOfClass("Tool")
					if held and not mirrorCharacter:FindFirstChildOfClass("Tool") then
						held:Clone().Parent = mirrorCharacter
					end
				end
			end
			for key, value in owner.serverPlayer:GetAttributes() do
				if target:GetAttribute(key) ~= value then
					if self.attributeLag > 0 then
						self.engine:send(self.attributeLag, function()
							target:SetAttribute(key, value)
						end)
					else
						target:SetAttribute(key, value)
					end
				end
			end
		end
	end
end

function Sim:run(seconds)
	local frames = math.max(1, math.floor(seconds / self.dt + 0.5))
	for _ = 1, frames do
		self.sched:step(self.dt)
	end
end

-- 조건이 참이 될 때까지 돌린다. 시간 안에 참이 되지 않으면 false.
function Sim:runUntil(predicate, timeout)
	local deadline = self.sched.now + (timeout or 30)
	while self.sched.now < deadline do
		if predicate() then
			return true
		end
		self.sched:step(self.dt)
	end
	return predicate()
end

function Sim:removeClient(client)
	local engine = self.engine
	local server = client.world.server -- 서버를 둘 세웠을 때도 그 사람이 있던 서버에서 나간다
	engine:fire(server.dm:GetService("Players"), "PlayerRemoving", engine:wrap(client.serverPlayer))
	self.sched:flushDeferred()
	client.serverPlayer.Parent = nil
	if client.serverCharacter then
		client.serverCharacter.Parent = nil
	end
	client.world.connected = false
	client.world.running = false
	server.clientOfPlayer[client.serverPlayer] = nil
end

-- 서버 종료: 남은 플레이어가 나가고, BindToClose 로 걸어 둔 함수가 끝날 때까지 기다린다.
function Sim:shutdownServer()
	local server = self.server
	for _, client in self.clients do
		if client.world.connected then
			self:removeClient(client)
		end
	end
	local pending = #server.closeCallbacks
	for _, callback in server.closeCallbacks do
		self.sched:spawn(function()
			callback()
			pending -= 1
		end)
	end
	local finished = self:runUntil(function()
		return pending == 0
	end, 35)
	server.running = false
	return finished
end

function Sim:errors()
	return self.sched.errors
end

----------------------------------------------------------------------------------------------------
-- 클라이언트 한 명

-- 로블록스가 터치 기기에서 만들어 주는 조작 화면(점프 버튼)을 흉내 낸다.
-- 실제로는 캐릭터가 생긴 뒤에 나타나므로, 늦게 나타나는 경우도 시험할 수 있게 따로 부를 수 있다.
function Client:addTouchGui()
	local playerGui = self:gui()
	local touchGui = R.Instance.new("ScreenGui")
	touchGui.Name = "TouchGui"
	local frame = R.Instance.new("Frame")
	frame.Name = "TouchControlFrame"
	frame.Size = R.UDim2.fromScale(1, 1)
	frame.Parent = touchGui
	local jump = R.Instance.new("ImageButton")
	jump.Name = "JumpButton"
	jump.Size = R.UDim2.fromOffset(70, 70)
	jump.Position = R.UDim2.new(1, -95, 1, -90)
	jump.Parent = frame
	touchGui.Parent = playerGui
	self.engine:fire(playerGui, "ChildAdded", self.engine:wrap(touchGui))
	self.sim.sched:flushDeferred()
	return jump
end

function Client:spawnCharacter(position)
	local engine = self.engine
	local server = self.sim.server
	position = position or Vector3.new(0, 3, 22)

	if self.serverCharacter then
		self.serverCharacter.Parent = nil
	end
	if self.character then
		self.character.Parent = nil
	end

	-- 실제 로블록스의 순서를 따른다: Character 지정 -> CharacterAdded -> (그 뒤에) Workspace 에 놓임.
	-- 그래서 서버의 CharacterAdded 처리기가 돌 때 캐릭터는 아직 세계 밖에 있다.
	self.pushedCFrame = nil
	self.moveAt = nil
	self.serverCharacter = buildCharacter(self.name, position)
	self.serverPlayer.Character = self.serverCharacter
	engine:fire(self.serverPlayer, "CharacterAdded", engine:wrap(self.serverCharacter))
	self.sim.sched:flushDeferred()
	self.serverCharacter.Parent = server.dm:GetService("Workspace")

	self.character = buildCharacter(self.name, position)
	self.character.Parent = self.world.dm:GetService("Workspace")
	self.player.Character = self.character
	engine:fire(self.player, "CharacterAdded", engine:wrap(self.character))
	self.sim.sched:flushDeferred()
end

function Client:startScripts()
	local engine = self.engine
	local world = self.world
	local starter = world.dm:GetService("StarterPlayer"):FindFirstChild("StarterPlayerScripts")
	local playerScripts = self.player:FindFirstChildOfClass("PlayerScripts")
	if starter then
		for _, item in starter:GetChildren() do
			item:Clone().Parent = playerScripts
		end
	end
	world.running = true
	for _, item in playerScripts:GetDescendants() do
		if item.ClassName == "LocalScript" then
			engine:runScript(world, item)
		end
	end
end

function Client:require(path)
	return self.engine:requirePath(self.world, path)
end

function Client:state()
	return self:require("ReplicatedStorage.Client.ClientState").get()
end

function Client:root()
	return self.character:FindFirstChild("HumanoidRootPart")
end

function Client:position()
	return self:root().CFrame.Position
end

-- 캐릭터를 옮긴다(걸어가는 과정은 흉내 내지 않는다).
function Client:moveTo(x, z)
	self.sim:replicate() -- 서버가 막 옮긴 것이 있으면 먼저 받아 둔다
	local root = self:root()
	local cf = root.CFrame
	root.CFrame = CFrame.new(x, 3, z) * (cf - cf.Position)
end

-- 마우스가 가리키는 곳을 정한다. 카메라는 캐릭터 뒤쪽 위에 둔다.
function Client:aimAt(target)
	self.world.aimTarget = target
	local position = self:position()
	local back = Vector3.new(position.X - target.X, 0, position.Z - target.Z)
	if back.Magnitude < 0.01 then
		back = Vector3.new(0, 0, 1)
	end
	local camera = self.world.dm:GetService("Workspace").CurrentCamera
	local from = position + back.Unit * 12 + Vector3.new(0, 7, 0)
	camera.CFrame = CFrame.lookAt(from, target)
end

-- 키가 아닌 입력(마우스, 터치)의 KeyCode. 로블록스에서는 값이 0인 항목이다.
local NO_KEY
for _, item in Enum.KeyCode:GetEnumItems() do
	if item.Value == 0 then
		NO_KEY = item
	end
end

function Client:input(userInputType, keyCode, state)
	local input = R.Instance.new("InputObject")
	input.UserInputType = userInputType
	input.KeyCode = keyCode or NO_KEY
	input.UserInputState = state or Enum.UserInputState.Begin
	return input
end

function Client:fireInput(name, input, processed)
	local service = self.world.dm:GetService("UserInputService")
	self.engine:fire(service, name, self.engine:wrap(input), processed == true)
	self.sim.sched:flushDeferred()
end

function Client:mouseDown(processed)
	self.inputs.mouse = self:input(Enum.UserInputType.MouseButton1)
	self:fireInput("InputBegan", self.inputs.mouse, processed)
end

function Client:mouseUp()
	local input = self.inputs.mouse or self:input(Enum.UserInputType.MouseButton1)
	self.inputs.mouse = nil
	self:fireInput("InputEnded", input, false)
end

function Client:keyPress(keyCode, processed)
	local userInputType = if string.sub(keyCode.Name, 1, 6) == "Button" then Enum.UserInputType.Gamepad1 else Enum.UserInputType.Keyboard
	local input = self:input(userInputType, keyCode)
	self:fireInput("InputBegan", input, processed)
	self:fireInput("InputEnded", input, false)
end

function Client:keyDown(keyCode)
	local userInputType = if string.sub(keyCode.Name, 1, 6) == "Button" then Enum.UserInputType.Gamepad1 else Enum.UserInputType.Keyboard
	local input = self:input(userInputType, keyCode)
	self.inputs[keyCode.Name] = input
	self:fireInput("InputBegan", input, false)
end

function Client:keyUp(keyCode)
	local input = self.inputs[keyCode.Name]
	self.inputs[keyCode.Name] = nil
	if input then
		self:fireInput("InputEnded", input, false)
	end
end

-- 화면의 빈 곳을 손가락 하나로 누른다. 돌려준 것을 fingerUp 에 넘겨 뗀다. target 은 그 손가락 아래에 있는 것의 자리.
function Client:fingerDown(target, processed)
	self.world.tapTarget = target
	local input = self:input(Enum.UserInputType.Touch)
	input.Position = Vector3.new(400, 200, 0)
	self:fireInput("InputBegan", input, processed)
	return input
end

function Client:fingerMove(input, pixels)
	input.UserInputState = Enum.UserInputState.Change
	input.Position = input.Position + Vector3.new(pixels, 0, 0)
	self:fireInput("InputChanged", input, false)
end

function Client:fingerUp(input)
	input.UserInputState = Enum.UserInputState.End
	self:fireInput("InputEnded", input, false)
	self:fireInput("TouchEnded", input, false)
end

-- 화면의 버튼을 손가락으로 누른다/뗀다.
function Client:touchDown(button)
	local input = self:input(Enum.UserInputType.Touch)
	self.inputs.touch = input
	self.engine:fire(button, "InputBegan", self.engine:wrap(input))
	self:fireInput("InputBegan", input, true)
end

function Client:touchUp()
	local input = self.inputs.touch
	self.inputs.touch = nil
	if input then
		input.UserInputState = Enum.UserInputState.End
		self:fireInput("InputEnded", input, true)
		self:fireInput("TouchEnded", input, true)
	end
end

-- 다른 곳에서 누르기 시작한 손가락이 버튼 위로 미끄러져 들어온다(화면을 돌리던 손가락 등).
-- 실제 로블록스는 이때도 그 버튼의 InputBegan 을 울린다. 다만 입력 상태가 "시작"이 아니라 "바뀜"이다.
function Client:touchSlideOnto(button)
	local input = self:input(Enum.UserInputType.Touch, nil, Enum.UserInputState.Change)
	self.inputs.slide = input
	self.engine:fire(button, "InputBegan", self.engine:wrap(input))
	self.sim.sched:flushDeferred()
	return input
end

function Client:touchSlideUp()
	local input = self.inputs.slide
	self.inputs.slide = nil
	if input then
		input.UserInputState = Enum.UserInputState.End
		self:fireInput("InputEnded", input, false)
		self:fireInput("TouchEnded", input, false)
	end
end

-- 게임패드의 버튼을 누르고 있다/뗀다. 누름 신호는 울리지 않는다(물어봐야만 알 수 있는 경우).
function Client:padHold(keyCode, down)
	self.world.input.GamepadEnabled = true
	self.world.padDown[keyCode.Name] = down or nil
end

-- 로블록스가 골라 주는 "주로 쓰는 조작 장치"가 바뀐다.
function Client:setPreferredInput(item)
	self.world.preferredInput = item
	local service = self.world.dm:GetService("UserInputService")
	self.engine:fire(service, "Changed:PreferredInput")
	self.sim.sched:flushDeferred()
end

-- 로블록스 메뉴(Esc)를 연다.
function Client:openRobloxMenu()
	self.world.menuOpen = true
	local service = self.world.dm:GetService("GuiService")
	self.engine:fire(service, "MenuOpened")
	self.sim.sched:flushDeferred()
end

function Client:closeRobloxMenu()
	self.world.menuOpen = false
end

function Client:gui()
	return self.player:FindFirstChildOfClass("PlayerGui")
end

-- "ArrowHud.Root.Target.Title" 같은 경로로 화면 요소를 찾는다.
function Client:find(path)
	local current = self:gui()
	for _, name in string.split(path, ".") do
		current = current and current:FindFirstChild(name)
		if not current then
			return nil
		end
	end
	return current
end

function Client:text(path)
	local item = self:find(path)
	assert(item, "화면에 없는 요소: " .. path)
	return item.Text
end

-- 지금 눌러질 수 있는 상태인가(자신과 조상이 모두 보이고, 버튼이 켜져 있다).
function Client:clickable(button)
	if not button.Active then
		return false
	end
	local current = button
	while current do
		if Engine.isA(current.ClassName, "GuiObject") and not current.Visible then
			return false
		end
		if Engine.isA(current.ClassName, "LayerCollector") and not current.Enabled then
			return false
		end
		current = current.Parent
	end
	return true
end

-- 버튼을 누른다. 눌러질 수 없는 상태면 아무 일도 없고 false 를 돌려준다.
function Client:click(pathOrButton)
	local button = if type(pathOrButton) == "string" then self:find(pathOrButton) else pathOrButton
	assert(button, "화면에 없는 버튼: " .. tostring(pathOrButton))
	if not self:clickable(button) then
		return false
	end
	local input = self:input(Enum.UserInputType.MouseButton1)
	self.engine:fire(button, "Activated", self.engine:wrap(input), 1)
	self.sim.sched:flushDeferred()
	return true
end

-- 화면에 보이는(조상까지 모두 Visible) 글자들을 모은다. 시험에서 "이 글자가 떠 있는가"를 볼 때 쓴다.
function Client:visibleTexts()
	local texts = {}
	for _, item in self:gui():GetDescendants() do
		if (item.ClassName == "TextLabel" or item.ClassName == "TextButton") and item.Text ~= "" then
			local shown = true
			local current = item
			while current and shown do
				if Engine.isA(current.ClassName, "GuiObject") and not current.Visible then
					shown = false
				end
				current = current.Parent
			end
			if shown then
				table.insert(texts, item.Text)
			end
		end
	end
	return texts
end

function Client:sees(fragment)
	for _, text in self:visibleTexts() do
		if string.find(text, fragment, 1, true) then
			return true
		end
	end
	return false
end

Sim.Engine = Engine
Sim.R = R

return Sim
