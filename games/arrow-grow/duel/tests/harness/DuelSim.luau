-- 결투 시험판을 돌리는 작은 세계: 서버 하나, 클라이언트 여럿.
-- Engine.luau(본 게임의 흉내 엔진 사본)에 없는 것을 여기서 더한다: 그리기 단계에 걸기, 키를 먼저 받는 조작,
-- 진짜 카메라 셈, 걷는 캐릭터, 창 전환, 기본 점프 버튼.

local fs = require("@lune/fs")

local Engine = require("./Engine")

local R = Engine.R
local Vector3, Vector2, CFrame, Enum = R.Vector3, R.Vector2, R.CFrame, R.Enum

local DuelSim = {}
DuelSim.__index = DuelSim
local Client = {}
Client.__index = Client

local place
local function bytes()
	place = place or fs.readFile("build/ArrowDuelTest.rbxl")
	return place
end

-- 경기장 벽(몸 가운데가 갈 수 있는 곳). 서버가 만든 벽과 같은지는 시험이 따로 본다.
local WALL = { x = 24, z0 = 901, z1 = 935 }

local function project(world, camera, point)
	local view = world.viewport
	local at = camera.CFrame:PointToObjectSpace(point)
	local tall = math.tan(math.rad(camera.FieldOfView) / 2)
	local depth = -at.Z
	local x = at.X / depth / (tall * view.X / view.Y)
	local y = at.Y / depth / tall
	return Vector3.new((x + 1) / 2 * view.X, (1 - y) / 2 * view.Y, depth)
end
DuelSim.project = project

local function extend(engine)
	local function method(class, name, fn)
		engine.methods[name] = nil
		engine:method(class, name, fn)
	end
	local function getter(class, name, fn)
		engine.getters[name] = nil
		engine:getter(class, name, fn)
	end
	local function worldOf(proxy)
		return engine:worldOf(engine.realOf[proxy])
	end

	method("RunService", "BindToRenderStep", function(proxy, name, priority, fn)
		assert(type(name) == "string" and type(priority) == "number" and type(fn) == "function", "BindToRenderStep(이름, 숫자, 함수)")
		local world = worldOf(proxy)
		assert(world.kind == "client", "BindToRenderStep 은 클라이언트에서만")
		table.insert(world.steps, { name = name, priority = priority, fn = fn })
		table.sort(world.steps, function(a, b)
			return a.priority < b.priority
		end)
	end)
	method("RunService", "UnbindFromRenderStep", function(proxy, name)
		local steps = worldOf(proxy).steps
		for index = #steps, 1, -1 do
			if steps[index].name == name then
				table.remove(steps, index)
			end
		end
	end)
	method("ContextActionService", "BindActionAtPriority", function(proxy, name, fn, touch, priority, ...)
		assert(
			type(name) == "string" and type(fn) == "function" and type(touch) == "boolean" and type(priority) == "number",
			"BindActionAtPriority"
		)
		local keys = {}
		for _, key in { ... } do
			assert(typeof(key) == "EnumItem", "BindActionAtPriority: 키")
			keys[key.Name] = true
		end
		table.insert(worldOf(proxy).actions, { name = name, fn = fn, priority = priority, keys = keys })
		table.sort(worldOf(proxy).actions, function(a, b)
			return a.priority > b.priority
		end)
	end)
	method("PhysicsService", "RegisterCollisionGroup", function(proxy, name)
		worldOf(proxy).groups[name] = {}
	end)
	method("PhysicsService", "CollisionGroupSetCollidable", function(proxy, a, b, on)
		local groups = worldOf(proxy).groups
		assert(groups[a] and groups[b], "없는 충돌 무리")
		groups[a][b] = on
	end)
	engine:event("UserInputService", "WindowFocused")
	engine:event("GuiService", "MenuClosed")
	engine:event("Instance", "DescendantAdded")

	getter("GuiService", "ReducedMotionEnabled", function(_proxy, real)
		return engine:worldOf(real).calm == true
	end)
	getter("Camera", "ViewportSize", function(_proxy, real)
		return engine:worldOf(real).viewport
	end)
	method("Camera", "WorldToViewportPoint", function(proxy, point)
		local real = engine.realOf[proxy]
		local world = worldOf(proxy)
		local seen = project(world, real, point)
		return seen, seen.Z > 0 and seen.X >= 0 and seen.Y >= 0 and seen.X <= world.viewport.X and seen.Y <= world.viewport.Y
	end)
	method("Camera", "ViewportPointToRay", function(proxy, x, y)
		local real = engine.realOf[proxy]
		local view = worldOf(proxy).viewport
		local tall = math.tan(math.rad(real.FieldOfView) / 2)
		local way = Vector3.new((x / view.X * 2 - 1) * tall * view.X / view.Y, (1 - y / view.Y * 2) * tall, -1)
		return R.Ray.new(real.CFrame.Position, real.CFrame:VectorToWorldSpace(way.Unit))
	end)
	method("UserInputService", "GetMouseLocation", function(proxy)
		return worldOf(proxy).mouse or Vector2.new(640, 360)
	end)

	-- 사람: 걷는 방향은 시험이 정하고(기본 조작이 하는 일), 상태 켜고 끄기를 적어 둔다.
	getter("Humanoid", "MoveDirection", function(_proxy, real)
		return engine:stateFor(real).move or Vector3.zero
	end)
	method("Humanoid", "SetStateEnabled", function(proxy, kind, on)
		assert(typeof(kind) == "EnumItem" and type(on) == "boolean", "SetStateEnabled(상태, 켤지)")
		local state = engine:stateFor(engine.realOf[proxy])
		state.states = state.states or {}
		state.states[kind.Name] = on
	end)
	getter("BasePart", "AssemblyLinearVelocity", function(_proxy, real)
		return engine:stateFor(real).velocity or Vector3.zero
	end)
	engine.setters.AssemblyLinearVelocity = nil
	engine:setter("BasePart", "AssemblyLinearVelocity", function(_proxy, real, value)
		assert(typeof(value) == "Vector3", "AssemblyLinearVelocity 에는 Vector3")
		engine:stateFor(real).velocity = value
	end)
	getter("BasePart", "LocalTransparencyModifier", function(_proxy, real)
		return engine:stateFor(real).localClear or 0
	end)
	engine.setters.LocalTransparencyModifier = nil
	engine:setter("BasePart", "LocalTransparencyModifier", function(_proxy, real, value)
		engine:stateFor(real).localClear = value
	end)
end

function DuelSim.new(options)
	options = options or {}
	local self = setmetatable({}, DuelSim)
	self.engine = Engine.new(options)
	extend(self.engine)
	self.sched = self.engine.sched
	self.dt = options.dt or 1 / 60
	self.clients = {}
	local engine = self.engine
	-- 한 프레임: 조작과 카메라(그리기 단계, 번호 순서) -> 물리(걷기)
	self.sched.frameHooks[1] = function(dt)
		engine:deliverNetwork()
		for _, world in engine.worlds do
			if not world.running then
				continue
			end
			engine.currentWorld = world
			if world.kind == "client" then
				for _, step in table.clone(world.steps) do
					self.sched:spawn(step.fn, dt)
					self.sched:flushDeferred()
				end
				engine:fire(world.dm:GetService("RunService"), "RenderStepped", dt)
				world.client:physics(dt)
			end
			engine:fire(world.dm:GetService("RunService"), "Heartbeat", dt)
			self.sched:flushDeferred()
		end
	end
	return self
end

function DuelSim:world(kind)
	local world = self.engine:createWorld(kind, bytes())
	world.steps, world.actions, world.groups = {}, {}, {}
	return world
end

function DuelSim:startServer()
	local world = self:world("server")
	self.server = world
	for _, item in world.dm:GetService("ServerScriptService"):GetDescendants() do
		if item.ClassName == "Script" then
			self.engine:runScript(world, item)
		end
	end
	world.running = true
	self.sched:flushDeferred()
	return world
end

local function buildCharacter(name, rig)
	local model = R.Instance.new("Model")
	model.Name = name
	local root = R.Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Transparency = 1
	root.CFrame = CFrame.new(0, 3, 922)
	root.Parent = model
	model.PrimaryPart = root
	local torso = R.Instance.new("Part")
	torso.Name = if rig == "R6" then "Torso" else "LowerTorso"
	torso.Size = Vector3.new(2, 2, 1)
	torso.CFrame = root.CFrame
	torso.Parent = model
	if rig == "constraint" then
		-- 새로 만든 장소의 캐릭터: Motor6D 가 없고 두 붙임점을 AnimationConstraint 가 잇는다
		local first, second = R.Instance.new("Attachment"), R.Instance.new("Attachment")
		first.Name, second.Name = "RootRigAttachment", "RootRigAttachment"
		first.CFrame = CFrame.new(0, -0.2, 0)
		first.Parent, second.Parent = root, torso
		local hinge = R.Instance.new("AnimationConstraint")
		hinge.Name = "Root"
		hinge.Attachment0, hinge.Attachment1 = first, second
		hinge.Parent = torso
	elseif rig ~= "plain" then
		local motor = R.Instance.new("Motor6D")
		motor.Name = if rig == "R6" then "RootJoint" else "Root"
		motor.C0 = CFrame.new(0, -0.2, 0)
		motor.Part0, motor.Part1 = root, torso
		motor.Parent = if rig == "R6" then root else torso
	end
	local humanoid = R.Instance.new("Humanoid")
	humanoid.MaxHealth = 100
	humanoid.Health = 100
	humanoid.Parent = model
	return model
end

function DuelSim:addClient(options)
	options = options or {}
	local engine = self.engine
	local name = "Tester" .. (#self.clients + 1)
	local world = self:world("client")
	world.server = self.server
	if options.touch then
		world.input = { TouchEnabled = true, MouseEnabled = false, KeyboardEnabled = false, GamepadEnabled = false }
	elseif options.pad then
		world.input = { TouchEnabled = false, MouseEnabled = false, KeyboardEnabled = false, GamepadEnabled = true }
	end
	world.viewport = options.viewport or Vector2.new(1280, 720)
	world.calm = options.calm

	local serverPlayer = R.Instance.new("Player")
	serverPlayer.Name = name
	serverPlayer.Parent = self.server.dm:GetService("Players")
	engine:fire(self.server.dm:GetService("Players"), "PlayerAdded", engine:wrap(serverPlayer))

	local players = world.dm:GetService("Players")
	local player = R.Instance.new("Player")
	player.Name = name
	player.Parent = players
	players.LocalPlayer = player
	R.Instance.new("PlayerGui").Parent = player
	R.Instance.new("PlayerScripts").Parent = player
	local camera = R.Instance.new("Camera")
	camera.Parent = world.dm:GetService("Workspace")
	world.dm:GetService("Workspace").CurrentCamera = camera
	world.dm:GetService("Workspace"):SetAttribute("DuelSeed", options.seed or 4000)

	local arena = self.server.dm:GetService("Workspace"):FindFirstChild("DuelArena")
	if arena then
		arena:Clone().Parent = world.dm:GetService("Workspace")
	end

	local client = setmetatable({
		sim = self,
		engine = engine,
		world = world,
		player = player,
		serverPlayer = serverPlayer,
		camera = camera,
		inputs = {},
		options = options,
		jumps = 0,
	}, Client)
	world.client = client
	table.insert(self.clients, client)
	if options.touch then
		client:addTouchGui()
	end
	if options.character ~= false then
		client:spawn()
	end
	local starter = world.dm:GetService("StarterPlayer"):FindFirstChild("StarterPlayerScripts")
	world.running = true
	for _, item in starter:GetChildren() do
		if item.ClassName == "LocalScript" then
			engine:runScript(world, item)
		end
	end
	self.sched:flushDeferred()
	return client
end

function DuelSim:run(seconds)
	for _ = 1, math.max(1, math.floor(seconds / self.dt + 0.5)) do
		self.sched:step(self.dt)
	end
end

function DuelSim:runUntil(predicate, timeout)
	local deadline = self.sched.now + (timeout or 30)
	while self.sched.now < deadline do
		if predicate() then
			return true
		end
		self.sched:step(self.dt)
	end
	return predicate()
end

function DuelSim:errors()
	return self.sched.errors
end

----------------------------------------------------------------------------------------------------

function Client:require(name)
	return self.engine:requirePath(self.world, "ReplicatedStorage." .. name)
end

function Client:peek()
	return self:require("Client.Main").peek()
end

-- 새로 태어난다(처음, 또는 죽은 뒤).
function Client:spawn()
	if self.character then
		self.character.Parent = nil
	end
	local server = buildCharacter(self.player.Name, self.options.rig)
	self.serverPlayer.Character = server
	self.engine:fire(self.serverPlayer, "CharacterAdded", self.engine:wrap(server))
	server.Parent = self.sim.server.dm:GetService("Workspace")
	self.serverCharacter = server
	local character = buildCharacter(self.player.Name, self.options.rig)
	-- 실제 로블록스는 StarterPlayer 의 값으로 점프를 정한다. 여기서는 일부러 뛸 수 있는 몸으로 시작한다.
	character:FindFirstChildOfClass("Humanoid").JumpHeight = 7.2
	self.character = character
	self.player.Character = character
	character.Parent = self.world.dm:GetService("Workspace")
	self.engine:fire(self.player, "CharacterAdded", self.engine:wrap(character))
	-- 기본 카메라 스크립트는 새 몸이 생기면 카메라를 제 것으로 되돌린다.
	self.camera.CameraType = Enum.CameraType.Custom
	self.camera.FieldOfView = 70
	self.sim.sched:flushDeferred()
end

function Client:die()
	self.character:FindFirstChildOfClass("Humanoid").Health = 0
end

function Client:root()
	return self.character:FindFirstChild("HumanoidRootPart")
end

function Client:humanoid()
	return self.character:FindFirstChildOfClass("Humanoid")
end

-- 걷기: 속도가 단번에 오르지 않는다(실제 로블록스처럼 가속이 있다). 벽에서 멈춘다.
function Client:physics(dt)
	local character = self.character
	if not character or not character.Parent then
		return
	end
	local humanoid = self:humanoid()
	if humanoid.Health <= 0 then
		return
	end
	local root = self:root()
	local state = self.engine:stateFor(root)
	local velocity = state.velocity or Vector3.zero
	local want = (self.engine:stateFor(humanoid).move or Vector3.zero) * humanoid.WalkSpeed
	local gap = want - Vector3.new(velocity.X, 0, velocity.Z)
	local most = 200 * dt
	local change = if gap.Magnitude > most then gap.Unit * most else gap
	velocity = Vector3.new(velocity.X + change.X, 0, velocity.Z + change.Z)
	state.velocity = velocity
	local at = root.CFrame.Position + velocity * dt
	at = Vector3.new(math.clamp(at.X, -WALL.x, WALL.x), at.Y, math.clamp(at.Z, WALL.z0, WALL.z1))
	root.CFrame = CFrame.new(at) * root.CFrame.Rotation
end

-- WASD 나 막대로 걷는 방향(경기장 좌표. 카메라가 북쪽을 보므로 W = -Z).
function Client:move(x, z)
	local way = Vector3.new(x, 0, z)
	self.engine:stateFor(self:humanoid()).move = if way.Magnitude > 1 then way.Unit else way
end

local NO_KEY
for _, item in Enum.KeyCode:GetEnumItems() do
	if item.Value == 0 then
		NO_KEY = item
	end
end

function Client:input(kind, key, state)
	local input = R.Instance.new("InputObject")
	input.UserInputType = kind
	input.KeyCode = key or NO_KEY
	input.UserInputState = state or Enum.UserInputState.Begin
	return input
end

function Client:signal(service, name, ...)
	self.engine.currentWorld = self.world
	self.engine:fire(self.world.dm:GetService(service), name, ...)
	self.sim.sched:flushDeferred()
end

-- 키를 눌렀다 뗀다. 먼저 받는 조작이 삼키면 기본 점프까지 가지 않는다.
function Client:key(code)
	local kind = if string.sub(code.Name, 1, 6) == "Button" then Enum.UserInputType.Gamepad1 else Enum.UserInputType.Keyboard
	local input = self:input(kind, code)
	local sunk = false
	self.engine.currentWorld = self.world
	for _, action in self.world.actions do
		if action.keys[code.Name] then
			local result = action.fn(action.name, Enum.UserInputState.Begin, self.engine:wrap(input))
			if result ~= Enum.ContextActionResult.Pass then
				sunk = true
				break
			end
		end
	end
	if not sunk and (code == Enum.KeyCode.Space or code == Enum.KeyCode.ButtonA) then
		self.jumps += 1
	end
	self:signal("UserInputService", "InputBegan", self.engine:wrap(input), sunk)
	self:signal("UserInputService", "InputEnded", self.engine:wrap(input), sunk)
	return sunk
end

function Client:mouseDown(processed)
	self:signal("UserInputService", "InputBegan", self.engine:wrap(self:input(Enum.UserInputType.MouseButton1)), processed == true)
end

function Client:mouseUp()
	self:signal("UserInputService", "InputEnded", self.engine:wrap(self:input(Enum.UserInputType.MouseButton1)), false)
end

function Client:padHold(code, down)
	local input = self:input(Enum.UserInputType.Gamepad1, code)
	self.world.padDown[code.Name] = down or nil
	self:signal("UserInputService", if down then "InputBegan" else "InputEnded", self.engine:wrap(input), false)
end

-- stick: 기본 막대 조작이 먼저 받은 손가락(왼쪽 절반)
function Client:tap(button, x, y, stick)
	local input = self:input(Enum.UserInputType.Touch)
	input.Position = Vector3.new(x or 600, y or 200, 0)
	self.engine.currentWorld = self.world
	if button then
		self.engine:fire(button, "InputBegan", self.engine:wrap(input))
	end
	self:signal("UserInputService", "InputBegan", self.engine:wrap(input), button ~= nil or stick == true)
end

function Client:click(path)
	local button = self:find(path)
	assert(button, "화면에 없는 단추: " .. path)
	if not self:visible(button) then
		return false
	end
	self.engine:fire(button, "Activated", self.engine:wrap(self:input(Enum.UserInputType.MouseButton1)), 1)
	self.sim.sched:flushDeferred()
	return true
end

function Client:addTouchGui()
	local touchGui = R.Instance.new("ScreenGui")
	touchGui.Name = "TouchGui"
	local frame = R.Instance.new("Frame")
	frame.Name = "TouchControlFrame"
	frame.Size = R.UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Parent = touchGui
	local jump = R.Instance.new("ImageButton")
	jump.Name = "JumpButton"
	-- 로블록스 기본 조작의 작은 화면 값(기억: 70 크기, 오른쪽 아래에서 95, 90)
	jump.Size = R.UDim2.fromOffset(70, 70)
	jump.Position = R.UDim2.new(1, -95, 1, -90)
	jump.Parent = frame
	touchGui.Parent = self:gui()
	self.jumpButton = jump
end

function Client:gui()
	return self.player:FindFirstChildOfClass("PlayerGui")
end

function Client:find(path)
	local current = self:gui()
	for _, name in string.split(path, ".") do
		current = current and current:FindFirstChild(name)
	end
	return current
end

function Client:visible(object)
	local current = object
	while current do
		if Engine.isA(current.ClassName, "GuiObject") and not current.Visible then
			return false
		end
		current = current.Parent
	end
	return true
end

-- 화면 전체 좌표(위쪽 메뉴 줄까지 친)의 네모.
function Client:rect(path)
	local object = if type(path) == "string" then self:find(path) else path
	local size, at = self.engine:absolute(object)
	return { x0 = at.X, y0 = at.Y, x1 = at.X + size.X, y1 = at.Y + size.Y }
end

function Client:sees(fragment)
	for _, item in self:gui():GetDescendants() do
		if (item.ClassName == "TextLabel" or item.ClassName == "TextButton") and self:visible(item) then
			if string.find(item.Text, fragment, 1, true) then
				return true
			end
		end
	end
	return false
end

-- 경기장 좌표의 점이 화면의 어디에 보이나(-1 ~ 1). 셋째 값은 앞에 있는가.
function Client:seen(x, y, z)
	local view = self.world.viewport
	local at = project(self.world, self.camera, Vector3.new(x, y, 900 + z))
	return at.X / view.X * 2 - 1, 1 - at.Y / view.Y * 2, at.Z > 0
end

-- 사람 모형(DuelBot)이 실제 화면 코드를 조작한다: 걷는 방향과 구르기 키만 넣는다.
function Client:drive(bot)
	local state = self:peek().state
	if state ~= bot.match then
		return
	end
	if state.over then
		self:move(0, 0)
		return
	end
	local vx, vz, rx, rz = bot:act(state, self.sim.dt)
	if rx then
		self:move(rx, rz)
		if self.options.touch then
			self:tap(self:find("DuelHud.Roll"))
		else
			self:key(if self.options.pad then Enum.KeyCode.ButtonB else Enum.KeyCode.Space)
		end
	else
		self:move(vx, vz)
	end
end

DuelSim.R = R
DuelSim.Engine = Engine
return DuelSim
