-- 로블록스 엔진 흉내. Lune 의 roblox 라이브러리가 주는 진짜 인스턴스(속성 이름과 값 종류를 검사해 준다) 위에
-- 얇은 대리 객체를 씌워서, Lune 에 없는 것(신호, WaitForChild, 통신, 광선 판정 등)을 채운다.
-- 게임 스크립트는 빌드된 장소 파일(.rbxl) 안의 소스를 그대로 읽어 실행한다.

local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local Scheduler = require("./Scheduler")

local R = roblox :: any
local db = R.getReflectionDatabase()

local Engine = {}
Engine.__index = Engine

----------------------------------------------------------------------------------------------------
-- 클래스 계보

local ancestorCache = {}
local function ancestors(className)
	local set = ancestorCache[className]
	if not set then
		set = {}
		local name = className
		while name do
			set[name] = true
			local class = db:GetClass(name)
			name = class and class.Superclass
		end
		ancestorCache[className] = set
	end
	return set
end

local function isA(className, target)
	return ancestors(className)[target] == true
end

local function hasProperty(className, property)
	local name = className
	while name do
		local class = db:GetClass(name)
		if not class then
			return false
		end
		if class.Properties[property] then
			return true
		end
		name = class.Superclass
	end
	return false
end

----------------------------------------------------------------------------------------------------
-- 흉내 자료형

local function typed(typeName, methods)
	local meta = { __type = typeName }
	meta.__index = methods or {}
	meta.__tostring = function()
		return typeName
	end
	return meta
end

local SignalMeta = typed("RBXScriptSignal", {})
local ConnectionMeta = typed("RBXScriptConnection", {})
local RaycastParamsMeta = typed("RaycastParams")
local TweenInfoMeta = typed("TweenInfo")
local RandomMeta = typed("Random", {})
local RaycastResultMeta = typed("RaycastResult")

function ConnectionMeta.__index.Disconnect(conn)
	if conn.Connected then
		conn.Connected = false
		local list = conn.signal.connections
		local index = table.find(list, conn)
		if index then
			table.remove(list, index)
		end
	end
end

function SignalMeta.__index.Connect(signal, fn)
	assert(type(fn) == "function", "Connect: 함수가 필요하다")
	local conn = setmetatable({ Connected = true, fn = fn, signal = signal }, ConnectionMeta)
	table.insert(signal.connections, conn)
	-- 듣는 쪽이 생기기 전에 도착해 쌓여 있던 것(RemoteEvent)을 넘겨준다.
	local pending = signal.pending
	if pending and #pending > 0 then
		signal.pending = {}
		for _, args in pending do
			signal.defer(fn, table.unpack(args, 1, args.n))
		end
	end
	return conn
end

function SignalMeta.__index.Once(signal, fn)
	local conn
	conn = signal:Connect(function(...)
		conn:Disconnect()
		fn(...)
	end)
	return conn
end

function SignalMeta.__index.Wait(signal)
	local thread = coroutine.running()
	table.insert(signal.waiting, thread)
	return coroutine.yield()
end

-- 결정적 난수(xorshift32). 로블록스의 Random 과 수열은 다르지만 쓰임새는 같다.
local function newRandom(seed)
	local state = bit32.bxor(math.floor(seed or 0) % 4294967296, 0x9E3779B9)
	if state == 0 then
		state = 0x1234567
	end
	local self = setmetatable({}, RandomMeta)
	local function nextRaw()
		state = bit32.bxor(state, bit32.lshift(state, 13))
		state = bit32.bxor(state, bit32.rshift(state, 17))
		state = bit32.bxor(state, bit32.lshift(state, 5))
		return state
	end
	self._next = nextRaw
	return self
end

function RandomMeta.__index.NextNumber(self, min, max)
	local unit = self._next() / 4294967296
	if min == nil then
		return unit
	end
	assert(type(min) == "number" and type(max) == "number", "NextNumber(min, max)")
	return min + (max - min) * unit
end

function RandomMeta.__index.NextInteger(self, min, max)
	assert(type(min) == "number" and type(max) == "number", "NextInteger(min, max)")
	assert(min % 1 == 0 and max % 1 == 0 and min <= max, "NextInteger: 정수 범위가 필요하다")
	return min + self._next() % (max - min + 1)
end

----------------------------------------------------------------------------------------------------
-- 엔진

export type Options = {
	studio: boolean?,
	deferred: boolean?, -- 신호를 미뤄서 부르는 방식(로블록스의 Deferred)으로 시험할지
	latency: number?, -- 통신이 한쪽으로 가는 데 걸리는 시간(초)
	seed: number?,
}

function Engine.new(options: Options?)
	local self = setmetatable({}, Engine)
	self.options = options or {}
	self.studio = self.options.studio ~= false
	self.deferred = self.options.deferred == true
	self.latency = self.options.latency or 0.05
	self.sched = Scheduler.new()
	self.seedCounter = self.options.seed or 1

	self.realOf = setmetatable({}, { __mode = "k" }) -- 대리 -> 진짜
	self.proxyOf = setmetatable({}, { __mode = "v" }) -- 진짜 -> 대리
	self.classOf = setmetatable({}, { __mode = "k" }) -- 대리 -> 클래스 이름
	self.state = {} -- 진짜 -> 인스턴스별 상태(신호 등)
	self.destroyed = {} -- 없앤 인스턴스(로블록스처럼 없앤 뒤에도 값을 읽을 수는 있게 한다)
	self.worlds = {}
	self.worldOfDm = {}
	self.worldCache = {}
	self.network = {} -- 가는 중인 통신
	self.prompts = {} -- 구매 창 요청 기록
	self.ownedPasses = {} -- [userId][passId] = true
	self.passPrices = {} -- [passId] = 로벅스 가격
	self.marketFails = false
	self.bornAt = setmetatable({}, { __mode = "k" }) -- [인스턴스] = 만든 시각
	self.marketFailCount = 0 -- 앞으로 이만큼의 "가지고 있는지" 확인이 실패한다(잠깐의 장애)
	self.passChecks = 0 -- "가지고 있는지"를 물어본 횟수
	self.passLag = 0 -- 앞으로 이만큼의 확인은 "안 가졌다"고 답한다(구매가 아직 반영되지 않은 경우)
	self.coreGuiFailures = 1 -- SetCoreGuiEnabled 가 처음 몇 번 실패할지(실제로도 준비 전에는 실패한다)
	self.warnings = {}
	self.prints = {}

	self.getters = {}
	self.setters = {}
	self.methods = {}
	self.nativeWrappers = {}

	local engine = self
	self.proxyMeta = {
		__index = function(proxy, key)
			return engine:index(proxy, key)
		end,
		__newindex = function(proxy, key, value)
			engine:newindex(proxy, key, value)
		end,
		__tostring = function(proxy)
			local real = engine.realOf[proxy]
			return real and real.Name or "Instance"
		end,
	}

	self:installOverrides()
	self.sched.frameHooks[1] = function(dt)
		engine:frame(dt)
	end
	return self
end

function Engine:wrap(value)
	if typeof(value) == "Instance" then
		local proxy = self.proxyOf[value]
		if not proxy then
			proxy = setmetatable({}, self.proxyMeta)
			self.proxyOf[value] = proxy
			self.realOf[proxy] = value
			self.classOf[proxy] = value.ClassName
		end
		return proxy
	end
	return value
end

function Engine:wrapList(list)
	local out = table.create(#list)
	for index, value in list do
		out[index] = self:wrap(value)
	end
	return out
end

function Engine:unwrap(value)
	if type(value) == "table" then
		local real = self.realOf[value]
		if real then
			return real
		end
	end
	return value
end

function Engine:isProxy(value)
	return type(value) == "table" and self.realOf[value] ~= nil
end

function Engine:typeof(value)
	if type(value) == "table" then
		if self.realOf[value] then
			return "Instance"
		end
		local meta = getmetatable(value)
		if type(meta) == "table" and rawget(meta, "__type") then
			return meta.__type
		end
	end
	return typeof(value)
end

function Engine:stateFor(real)
	local state = self.state[real]
	if not state then
		state = { signals = {} }
		self.state[real] = state
	end
	return state
end

function Engine:signalFor(real, name)
	local state = self:stateFor(real)
	local signal = state.signals[name]
	if not signal then
		local sched = self.sched
		signal = setmetatable({
			connections = {},
			waiting = {},
			name = name,
			defer = function(fn, ...)
				sched:defer(fn, ...)
			end,
		}, SignalMeta)
		state.signals[name] = signal
	end
	return signal
end

function Engine:hasListeners(real, name)
	local state = self.state[real]
	local signal = state and state.signals[name]
	return signal ~= nil and (#signal.connections > 0 or #signal.waiting > 0)
end

-- 신호를 울린다. 연결된 함수마다 새 코루틴에서 부른다.
function Engine:fire(real, name, ...)
	local state = self.state[real]
	local signal = state and state.signals[name]
	if not signal then
		return 0
	end
	local count = 0
	for _, conn in table.clone(signal.connections) do
		if conn.Connected then
			count += 1
			if self.deferred then
				self.sched:defer(conn.fn, ...)
			else
				self.sched:spawn(conn.fn, ...)
			end
		end
	end
	local waiting = signal.waiting
	if #waiting > 0 then
		signal.waiting = {}
		for _, thread in waiting do
			self.sched:defer(thread, ...)
		end
	end
	return count
end

-- RemoteEvent 처럼, 듣는 쪽이 아직 없으면 쌓아 뒀다가 연결될 때 넘겨주는 신호.
function Engine:fireQueued(real, name, ...)
	local signal = self:signalFor(real, name)
	if #signal.connections == 0 and #signal.waiting == 0 then
		signal.pending = signal.pending or {}
		if #signal.pending < 256 then
			table.insert(signal.pending, table.pack(...))
		end
		return 0
	end
	return self:fire(real, name, ...)
end

function Engine:destroy(real)
	if self.destroyed[real] then
		return
	end
	for _, item in real:GetDescendants() do
		self.destroyed[item] = true
	end
	self.destroyed[real] = true
	real.Parent = nil
end

function Engine:worldOf(real)
	local cached = self.worldCache[real]
	if cached then
		return cached
	end
	local top = real
	local parent = top.Parent
	while parent do
		top = parent
		parent = top.Parent
	end
	local world = self.worldOfDm[top]
	if world then
		self.worldCache[real] = world
	end
	return world
end

function Engine:getter(className, name, fn)
	self.getters[name] = self.getters[name] or {}
	table.insert(self.getters[name], { class = className, fn = fn })
end

function Engine:setter(className, name, fn)
	self.setters[name] = self.setters[name] or {}
	table.insert(self.setters[name], { class = className, fn = fn })
end

function Engine:method(className, name, fn)
	self.methods[name] = self.methods[name] or {}
	table.insert(self.methods[name], { class = className, fn = fn })
end

function Engine:event(className, name)
	local engine = self
	self:getter(className, name, function(_proxy, real)
		return engine:signalFor(real, name)
	end)
end

function Engine:nativeMethod(key)
	local wrapper = self.nativeWrappers[key]
	if not wrapper then
		local engine = self
		wrapper = function(selfProxy, ...)
			local real = engine.realOf[selfProxy]
			if not real then
				error(string.format("%s 는 ':' 로 불러야 한다(자기 자신이 인스턴스가 아니다)", key), 2)
			end
			local args = table.pack(...)
			for i = 1, args.n do
				args[i] = engine:unwrap(args[i])
			end
			local results = table.pack(real[key](real, table.unpack(args, 1, args.n)))
			for i = 1, results.n do
				local value = results[i]
				if typeof(value) == "Instance" then
					results[i] = engine:wrap(value)
				elseif type(value) == "table" then
					results[i] = engine:wrapList(value)
				end
			end
			return table.unpack(results, 1, results.n)
		end
		self.nativeWrappers[key] = wrapper
	end
	return wrapper
end

function Engine:index(proxy, key)
	local real = self.realOf[proxy]
	local class = self.classOf[proxy]
	if key == "Parent" and self.destroyed[real] then
		return nil
	end
	local list = self.getters[key]
	if list then
		for _, item in list do
			if isA(class, item.class) then
				return item.fn(proxy, real)
			end
		end
	end
	list = self.methods[key]
	if list then
		for _, item in list do
			if isA(class, item.class) then
				return item.fn
			end
		end
	end
	local value = real[key]
	if type(value) == "function" then
		return self:nativeMethod(key)
	end
	return self:wrap(value)
end

function Engine:newindex(proxy, key, value)
	local real = self.realOf[proxy]
	local class = self.classOf[proxy]
	if key == "Parent" and self.destroyed[real] then
		error(string.format("%s 의 Parent 는 잠겨 있다(이미 없앤 인스턴스)", real.Name), 2)
	end
	local list = self.setters[key]
	local handled = false
	if list then
		for _, item in list do
			if isA(class, item.class) then
				item.fn(proxy, real, value)
				handled = true
				break
			end
		end
	end
	if not handled then
		real[key] = self:unwrap(value)
	end
	local state = self.state[real]
	if state and state.signals["Changed:" .. key] then
		self:fire(real, "Changed:" .. key)
	end
end

----------------------------------------------------------------------------------------------------
-- 통신으로 보내는 값은 복사한다(실제로도 표는 복사되어 간다). 보낼 수 없는 모양이면 오류로 알린다.

function Engine:networkCopy(value, path)
	local kind = type(value)
	if kind == "table" then
		if self.realOf[value] then
			error("harness: 인스턴스를 통신으로 보내는 경우는 흉내 내지 않는다 (" .. path .. ")")
		end
		if getmetatable(value) ~= nil then
			error("통신으로 보낼 수 없는 값(메타테이블이 있는 표): " .. path)
		end
		local count = 0
		local strings = 0
		for key in value do
			count += 1
			if type(key) == "string" then
				strings += 1
			elseif type(key) ~= "number" then
				error("통신으로 보낼 수 없는 키 종류: " .. path)
			end
		end
		local out = {}
		if strings == 0 then
			if count ~= #value then
				error("통신으로 보내면 깨지는 배열(중간에 빈 칸이 있다): " .. path)
			end
			for index, item in ipairs(value) do
				out[index] = self:networkCopy(item, path .. "[" .. index .. "]")
			end
		elseif strings == count then
			for key, item in value do
				out[key] = self:networkCopy(item, path .. "." .. key)
			end
		else
			error("통신으로 보내면 깨지는 표(숫자 키와 글자 키가 섞였다): " .. path)
		end
		return out
	elseif kind == "function" or kind == "thread" then
		error("통신으로 보낼 수 없는 값(" .. kind .. "): " .. path)
	end
	return value
end

function Engine:send(delay, fn)
	table.insert(self.network, { at = self.sched.now + delay, fn = fn })
end

function Engine:deliverNetwork()
	if #self.network == 0 then
		return
	end
	local due = {}
	local rest = {}
	for _, message in self.network do
		if message.at <= self.sched.now + 1e-9 then
			table.insert(due, message)
		else
			table.insert(rest, message)
		end
	end
	self.network = rest
	for _, message in due do -- 보낸 순서대로 도착한다
		message.fn()
		self.sched:flushDeferred()
	end
end

----------------------------------------------------------------------------------------------------
-- 광선 판정

local function rayOrientedBox(cf, size, origin, unit)
	local o = cf:PointToObjectSpace(origin)
	local d = cf:VectorToObjectSpace(unit)
	local half = size / 2
	local tMin, tMax = 0, math.huge
	local axisHit = 0
	local function slab(oc, dc, h, axis)
		if math.abs(dc) < 1e-9 then
			return oc >= -h and oc <= h
		end
		local t1, t2 = (-h - oc) / dc, (h - oc) / dc
		local sign = -1
		if t1 > t2 then
			t1, t2 = t2, t1
			sign = 1
		end
		if t1 > tMin then
			tMin = t1
			axisHit = axis * sign
		end
		if t2 < tMax then
			tMax = t2
		end
		return tMin <= tMax
	end
	if not slab(o.X, d.X, half.X, 1) or not slab(o.Y, d.Y, half.Y, 2) or not slab(o.Z, d.Z, half.Z, 3) then
		return nil
	end
	local normal = R.Vector3.new(0, 1, 0)
	local a = math.abs(axisHit)
	if a == 1 then
		normal = R.Vector3.new(axisHit, 0, 0)
	elseif a == 2 then
		normal = R.Vector3.new(0, axisHit / 2, 0)
	elseif a == 3 then
		normal = R.Vector3.new(0, 0, axisHit / 3)
	end
	return tMin, cf:VectorToWorldSpace(normal)
end

-- 축에 나란한 상자와 광선. 닿으면 거리와 닿은 면의 축 번호(1=x, 2=y, 3=z).
local function alignedBox(ox, oy, oz, dx, dy, dz, box)
	local tMin, tMax, axis = 0, math.huge, 2
	local function slab(o, d, lo, hi, which)
		if math.abs(d) < 1e-9 then
			return o >= lo and o <= hi
		end
		local t1, t2 = (lo - o) / d, (hi - o) / d
		if t1 > t2 then
			t1, t2 = t2, t1
		end
		if t1 > tMin then
			tMin = t1
			axis = which
		end
		if t2 < tMax then
			tMax = t2
		end
		return tMin <= tMax
	end
	if slab(ox, dx, box[1], box[4], 1) and slab(oy, dy, box[2], box[5], 2) and slab(oz, dz, box[3], box[6], 3) then
		return tMin, axis
	end
	return nil, 0
end

function Engine:raycast(world, workspaceReal, origin, direction, params)
	local length = direction.Magnitude
	if length < 1e-9 then
		return nil
	end
	local unit = direction / length
	local exclude = {}
	if params ~= nil then
		assert(self:typeof(params) == "RaycastParams", "Raycast: 셋째 인자는 RaycastParams 여야 한다")
		assert(params.FilterType == R.Enum.RaycastFilterType.Exclude, "harness: Exclude 필터만 흉내 낸다")
		for _, item in params.FilterDescendantsInstances do
			local real = self.realOf[item]
			assert(real, "FilterDescendantsInstances 에는 인스턴스만 넣는다")
			table.insert(exclude, real)
		end
	end

	local function excluded(real)
		for _, item in exclude do
			if real == item or real:IsDescendantOf(item) then
				return true
			end
		end
		return false
	end

	local best, bestT, bestNormal = nil, length, nil
	local function consider(real, cf, size)
		local t, normal = rayOrientedBox(cf, size, origin, unit)
		if t and t <= bestT then
			best, bestT, bestNormal = real, t, normal
		end
	end

	for _, child in workspaceReal:GetChildren() do
		if excluded(child) then
			continue
		end
		if child.Name == "ArrowWorld" then
			-- 만들어진 뒤로 바뀌지 않는 맵은 한 번만 읽어 둔다.
			local cache = world.staticParts
			if not cache then
				cache = {}
				for _, item in child:GetDescendants() do
					if item:IsA("BasePart") and item.CanQuery then
						local cf, size = item.CFrame, item.Size
						local entry = { real = item, cf = cf, size = size }
						-- 돌려 놓지 않은 블록은 숫자만으로 빠르게 판정한다.
						if cf.XVector == R.Vector3.new(1, 0, 0) and cf.YVector == R.Vector3.new(0, 1, 0) then
							local p = cf.Position
							entry.box = {
								p.X - size.X / 2,
								p.Y - size.Y / 2,
								p.Z - size.Z / 2,
								p.X + size.X / 2,
								p.Y + size.Y / 2,
								p.Z + size.Z / 2,
							}
						end
						table.insert(cache, entry)
					end
				end
				world.staticParts = cache
			end
			local ox, oy, oz = origin.X, origin.Y, origin.Z
			local dx, dy, dz = unit.X, unit.Y, unit.Z
			for _, entry in cache do
				local box = entry.box
				if box then
					local t, axis = alignedBox(ox, oy, oz, dx, dy, dz, box)
					if t and t <= bestT then
						best, bestT = entry.real, t
						bestNormal = if axis == 1
							then R.Vector3.new(-math.sign(dx), 0, 0)
							elseif axis == 2 then R.Vector3.new(0, -math.sign(dy), 0)
							else R.Vector3.new(0, 0, -math.sign(dz))
					end
				else
					consider(entry.real, entry.cf, entry.size)
				end
			end
		else
			local items = child:GetDescendants()
			table.insert(items, child)
			for _, item in items do
				if item:IsA("BasePart") and item.CanQuery and not (#exclude > 0 and excluded(item)) then
					consider(item, item.CFrame, item.Size)
				end
			end
		end
	end

	if not best then
		return nil
	end
	return setmetatable({
		Instance = self:wrap(best),
		Position = origin + unit * bestT,
		Distance = bestT,
		Normal = bestNormal,
		Material = best.Material,
	}, RaycastResultMeta)
end

----------------------------------------------------------------------------------------------------
-- 화면 배치(아주 단순하게): 크기와 위치를 부모 기준으로 계산하고 UIScale 을 곱한다. 목록 배치는 반영하지 않는다.

Engine.TOPBAR_INSET = 58
Engine.TOPBAR_LEFT = 150 -- 왼쪽 로블록스 단추들이 차지하는 너비로 본다(실제 값은 기기마다 다르다)

-- 이 화면에서 코어 UI 가 차지하는 사각형들(화면 픽셀): 위쪽 단추 줄의 단추 자리, 열린 채팅 창.
function Engine:coreRects(world)
	local view = world.viewport or R.Vector2.new(1280, 720)
	local rects = {
		topbar = { x = 0, y = 0, w = Engine.TOPBAR_LEFT, h = Engine.TOPBAR_INSET },
	}
	if not (world.input and world.input.TouchEnabled) then
		-- 채팅 창: 왼쪽 위, 단추 줄 바로 아래. 크기는 어림이다.
		rects.chat = { x = 8, y = Engine.TOPBAR_INSET + 4, w = math.floor(view.X * 0.4), h = math.floor(view.Y * 0.3) }
	end
	return rects
end

-- 돌려주는 값: 크기, 자리, 자손에게 곱해지는 배율(UIScale 의 곱).
function Engine:absolute(real)
	local state = self.state[real]
	if state and state.absSize then
		return state.absSize, state.absPosition, 1
	end
	if isA(real.ClassName, "LayerCollector") then
		local world = self:worldOf(real)
		local view = world and world.viewport or R.Vector2.new(1280, 720)
		local safe = world and world.safe or { left = 0, top = 0, right = 0, bottom = 0 }
		local insets = "CoreUISafeInsets"
		if real.ClassName == "ScreenGui" then
			local okInsets, value = pcall(function()
				return real.ScreenInsets.Name
			end)
			local okIgnore, ignore = pcall(function()
				return real.IgnoreGuiInset
			end)
			if okInsets then
				insets = value
			end
			if okIgnore and ignore == true then
				insets = "None"
			end
		end
		if insets == "None" then
			return R.Vector2.new(view.X, view.Y), R.Vector2.new(0, 0), 1
		end
		-- 기기의 홈(노치)을 빼고, 기본값이면 위쪽 단추 줄(높이 58로 본다)도 뺀다. 좌표는 그 영역 기준이다.
		local top = safe.top
		if insets == "CoreUISafeInsets" then
			top = math.max(top, Engine.TOPBAR_INSET)
		end
		return R.Vector2.new(view.X - safe.left - safe.right, view.Y - top - safe.bottom), R.Vector2.new(safe.left, top), 1
	end
	local parent = real.Parent
	local parentSize, parentPosition, parentScale = R.Vector2.new(1280, 720), R.Vector2.new(0, 0), 1
	if parent and isA(parent.ClassName, "GuiBase2d") then
		parentSize, parentPosition, parentScale = self:absolute(parent)
	end
	local own = 1
	for _, child in real:GetChildren() do
		if child.ClassName == "UIScale" then
			own *= child.Scale
		end
	end
	local size, position, anchor = real.Size, real.Position, real.AnchorPoint
	local abs = R.Vector2.new(
		(size.X.Scale * parentSize.X + size.X.Offset * parentScale) * own,
		(size.Y.Scale * parentSize.Y + size.Y.Offset * parentScale) * own
	)
	local pos = R.Vector2.new(
		parentPosition.X + position.X.Scale * parentSize.X + position.X.Offset * parentScale - anchor.X * abs.X,
		parentPosition.Y + position.Y.Scale * parentSize.Y + position.Y.Offset * parentScale - anchor.Y * abs.Y
	)
	return abs, pos, parentScale * own
end

----------------------------------------------------------------------------------------------------
-- 엔진 동작 흉내 등록

function Engine:installOverrides()
	local engine = self
	local sched = self.sched
	local Vector3, CFrame = R.Vector3, R.CFrame

	-- 위치와 방향은 CFrame 하나로 묶여 있다.
	self:getter("BasePart", "Position", function(_proxy, real)
		return real.CFrame.Position
	end)
	self:setter("BasePart", "Position", function(_proxy, real, value)
		assert(typeof(value) == "Vector3", "Position 에는 Vector3 를 넣는다")
		local cf = real.CFrame
		real.CFrame = CFrame.new(value) * (cf - cf.Position)
	end)
	self:getter("BasePart", "Orientation", function(_proxy, real)
		local x, y, z = real.CFrame:ToOrientation()
		return Vector3.new(math.deg(x), math.deg(y), math.deg(z))
	end)
	self:setter("BasePart", "Orientation", function(_proxy, real, value)
		assert(typeof(value) == "Vector3", "Orientation 에는 Vector3 를 넣는다")
		real.CFrame = CFrame.new(real.CFrame.Position) * CFrame.fromOrientation(math.rad(value.X), math.rad(value.Y), math.rad(value.Z))
	end)

	self:getter("GuiBase2d", "AbsoluteSize", function(_proxy, real)
		local size = engine:absolute(real)
		return size
	end)
	self:getter("GuiBase2d", "AbsolutePosition", function(_proxy, real)
		local _, position = engine:absolute(real)
		return position
	end)

	for _, name in { "TouchEnabled", "MouseEnabled", "KeyboardEnabled", "GamepadEnabled" } do
		self:getter("UserInputService", name, function(_proxy, real)
			local world = engine:worldOf(real)
			return world.input[name] == true
		end)
	end

	-- 로블록스가 골라 주는 "주로 쓰는 조작 장치". 시험에서 world.preferredInput 으로 바꿀 수 있다.
	self:getter("UserInputService", "PreferredInput", function(_proxy, real)
		local world = engine:worldOf(real)
		if world.preferredInputMissing then
			error("PreferredInput is not a valid member of UserInputService")
		end
		if world.preferredInput then
			return world.preferredInput
		end
		local input = world.input
		if input.TouchEnabled and not input.MouseEnabled then
			return R.Enum.PreferredInput.Touch
		elseif input.GamepadEnabled and not input.KeyboardEnabled then
			return R.Enum.PreferredInput.Gamepad
		end
		return R.Enum.PreferredInput.KeyboardAndMouse
	end)

	-- 로블록스 메뉴(Esc)가 열려 있는지. 시험에서 world.menuOpen 으로 바꿀 수 있다.
	self:getter("GuiService", "MenuIsOpen", function(_proxy, real)
		return engine:worldOf(real).menuOpen == true
	end)

	-- 게임패드 버튼이 눌려 있는지(누름 신호와 따로, 물어보면 답해 준다).
	self:method("UserInputService", "IsGamepadButtonDown", function(proxy, gamepad, keyCode)
		assert(typeof(gamepad) == "EnumItem" and gamepad.EnumType == R.Enum.UserInputType, "IsGamepadButtonDown(게임패드, 버튼)")
		assert(typeof(keyCode) == "EnumItem" and keyCode.EnumType == R.Enum.KeyCode, "IsGamepadButtonDown(게임패드, 버튼)")
		local world = engine:worldOf(engine.realOf[proxy])
		return world.padDown[keyCode.Name] == true
	end)

	-- 마우스가 화면 가운데에 묶였는지(1인칭, 시프트 고정). 시험에서 world.mouseBehavior 로 바꿀 수 있다.
	self:getter("UserInputService", "MouseBehavior", function(_proxy, real)
		local world = engine:worldOf(real)
		return world.mouseBehavior or R.Enum.MouseBehavior.Default
	end)

	-- 신호들
	self:event("RunService", "Heartbeat")
	self:event("RunService", "RenderStepped")
	self:event("RunService", "Stepped")
	self:event("RunService", "PreSimulation")
	self:event("Players", "PlayerAdded")
	self:event("Players", "PlayerRemoving")
	self:event("Player", "CharacterAdded")
	self:event("Player", "CharacterRemoving")
	self:event("GuiButton", "Activated")
	self:event("GuiButton", "MouseButton1Click")
	self:event("GuiObject", "InputBegan")
	self:event("GuiObject", "InputEnded")
	self:event("UserInputService", "InputBegan")
	self:event("UserInputService", "InputEnded")
	self:event("UserInputService", "InputChanged")
	self:event("UserInputService", "TouchEnded")
	self:event("UserInputService", "WindowFocusReleased")
	self:event("GuiService", "MenuOpened")
	self:event("Instance", "ChildAdded") -- 시험 코드가 직접 울린다(Sim 의 addTouchGui 참고)
	self:event("RemoteEvent", "OnServerEvent")
	self:event("RemoteEvent", "OnClientEvent")
	self:event("MarketplaceService", "PromptGamePassPurchaseFinished")
	self:event("Humanoid", "Died")
	self:event("Instance", "DescendantAdded") -- 울리지 않는다(연결만 받는다)
	self:getter("Camera", "ViewportSize", function(_proxy, real)
		return engine:worldOf(real).viewport
	end)

	-- 충돌 그룹: 이름과 "서로 부딪히는가"만 적어 둔다.
	self:method("PhysicsService", "RegisterCollisionGroup", function(proxy, name)
		assert(type(name) == "string", "RegisterCollisionGroup(이름)")
		local world = engine:worldOf(engine.realOf[proxy])
		world.collisionGroups = world.collisionGroups or {}
		assert(world.collisionGroups[name] == nil, "이미 있는 충돌 그룹: " .. name)
		world.collisionGroups[name] = {}
	end)
	self:method("PhysicsService", "CollisionGroupSetCollidable", function(proxy, a, b, collidable)
		assert(
			type(a) == "string" and type(b) == "string" and type(collidable) == "boolean",
			"CollisionGroupSetCollidable(이름, 이름, 부딪히는가)"
		)
		local world = engine:worldOf(engine.realOf[proxy])
		assert(world.collisionGroups and world.collisionGroups[a] and world.collisionGroups[b], "등록하지 않은 충돌 그룹")
		world.collisionGroups[a][b] = collidable
		world.collisionGroups[b][a] = collidable
	end)

	-- 얼굴 섬네일: 잠깐 기다렸다가 주소를 준다. 번호가 0 이하면 실패한다(실제로도 그렇다).
	self:method("Players", "GetUserThumbnailAsync", function(_proxy, userId, thumbnailType, thumbnailSize)
		assert(type(userId) == "number", "GetUserThumbnailAsync(번호, 종류, 크기)")
		assert(typeof(thumbnailType) == "EnumItem" and thumbnailType.EnumType == R.Enum.ThumbnailType, "GetUserThumbnailAsync: 종류")
		assert(typeof(thumbnailSize) == "EnumItem" and thumbnailSize.EnumType == R.Enum.ThumbnailSize, "GetUserThumbnailAsync: 크기")
		sched:wait(0.2)
		if userId <= 0 then
			error("GetUserThumbnailAsync: 없는 사용자(흉내)")
		end
		engine.thumbnails = (engine.thumbnails or 0) + 1
		return "rbxthumb://type=AvatarHeadShot&id=" .. userId .. "&w=100&h=100", true
	end)

	self:method("Instance", "WaitForChild", function(proxy, name, timeout)
		local real = engine.realOf[proxy]
		assert(real, "WaitForChild 는 ':' 로 부른다")
		assert(type(name) == "string", "WaitForChild: 이름은 글자여야 한다")
		local start = sched.now
		while true do
			local child = real:FindFirstChild(name)
			if child then
				return engine:wrap(child)
			end
			local waited = sched.now - start
			if timeout and waited >= timeout then
				return nil
			end
			if not timeout and waited > 5 then
				error(string.format("끝없이 기다림: %s:WaitForChild(%q)", real:GetFullName(), name))
			end
			sched:wait(0)
		end
	end)

	self:method("Instance", "Destroy", function(proxy)
		local real = engine.realOf[proxy]
		assert(real, "Destroy 는 ':' 로 부른다")
		engine:destroy(real)
	end)

	self:method("Instance", "GetPropertyChangedSignal", function(proxy, property)
		local real = engine.realOf[proxy]
		assert(
			hasProperty(real.ClassName, property),
			string.format("%s 는 %s 의 속성이 아니다", tostring(property), real.ClassName)
		)
		return engine:signalFor(real, "Changed:" .. property)
	end)

	self:method("RemoteEvent", "FireServer", function(proxy, ...)
		local real = engine.realOf[proxy]
		local world = engine:worldOf(real)
		assert(world and world.kind == "client", "FireServer 는 클라이언트에서만 부른다")
		local args = table.pack(...)
		for i = 1, args.n do
			args[i] = engine:networkCopy(args[i], real.Name .. " #" .. i)
		end
		world.stats.sent[real.Name] = (world.stats.sent[real.Name] or 0) + 1
		local server = world.server
		local target = server.remotes[real.Name]
		local playerProxy = engine:wrap(world.serverPlayer)
		engine:send(engine.latency, function()
			if world.connected then
				engine:fireQueued(target, "OnServerEvent", playerProxy, table.unpack(args, 1, args.n))
			end
		end)
	end)

	self:method("RemoteEvent", "FireClient", function(proxy, player, ...)
		local real = engine.realOf[proxy]
		local world = engine:worldOf(real)
		assert(world and world.kind == "server", "FireClient 는 서버에서만 부른다")
		local playerReal = engine.realOf[player]
		assert(playerReal and playerReal.ClassName == "Player", "FireClient 의 첫 인자는 Player 여야 한다")
		local args = table.pack(...)
		for i = 1, args.n do
			args[i] = engine:networkCopy(args[i], real.Name .. " #" .. i)
		end
		world.stats.sent[real.Name] = (world.stats.sent[real.Name] or 0) + 1
		local client = world.clientOfPlayer[playerReal]
		if not client then
			return -- 이미 나간 플레이어
		end
		local target = client.remotes[real.Name]
		engine:send(engine.latency, function()
			if client.connected then
				client.stats.received[real.Name] = (client.stats.received[real.Name] or 0) + 1
				engine:fireQueued(target, "OnClientEvent", table.unpack(args, 1, args.n))
			end
		end)
	end)

	self:method("Players", "GetPlayers", function(proxy)
		local real = engine.realOf[proxy]
		local list = {}
		for _, child in real:GetChildren() do
			if child.ClassName == "Player" then
				table.insert(list, engine:wrap(child))
			end
		end
		return list
	end)

	-- 기준점(pivot): 파트는 CFrame * PivotOffset, 모델은 PrimaryPart 의 기준점이다.
	local function pivotOf(real)
		if isA(real.ClassName, "BasePart") then
			return real.CFrame * real.PivotOffset
		end
		local primary = assert(real.PrimaryPart, "harness: PrimaryPart 가 없는 모델의 기준점은 흉내 내지 않는다")
		return primary.CFrame * primary.PivotOffset
	end

	self:method("PVInstance", "PivotTo", function(proxy, cf)
		local real = engine.realOf[proxy]
		assert(typeof(cf) == "CFrame", "PivotTo 에는 CFrame 을 넣는다")
		local delta = cf * pivotOf(real):Inverse()
		if isA(real.ClassName, "BasePart") then
			real.CFrame = delta * real.CFrame
		end
		for _, item in real:GetDescendants() do
			if item:IsA("BasePart") then
				item.CFrame = delta * item.CFrame
			end
		end
	end)

	self:method("PVInstance", "GetPivot", function(proxy)
		return pivotOf(engine.realOf[proxy])
	end)

	-- 모델 크기 바꾸기: 기준점을 중심으로 파트의 자리와 크기를 늘리고 줄인다.
	engine.modelScale = setmetatable({}, { __mode = "k" })
	self:method("Model", "ScaleTo", function(proxy, scale)
		local real = engine.realOf[proxy]
		assert(type(scale) == "number" and scale > 0, "ScaleTo 에는 0보다 큰 수를 넣는다")
		local before = engine.modelScale[real] or 1
		local factor = scale / before
		engine.modelScale[real] = scale
		if math.abs(factor - 1) < 1e-9 then
			return
		end
		local pivot = pivotOf(real)
		local primary = real.PrimaryPart
		local offset = primary.PivotOffset
		for _, item in real:GetDescendants() do
			if item:IsA("BasePart") then
				local l = pivot:ToObjectSpace(item.CFrame)
				item.Size = item.Size * factor
				item.CFrame = pivot * (l.Rotation + l.Position * factor)
			end
		end
		primary.PivotOffset = offset.Rotation + offset.Position * factor
	end)
	self:method("Model", "GetScale", function(proxy)
		return engine.modelScale[engine.realOf[proxy]] or 1
	end)

	-- 서버와 맞춘 시계. 서버와 클라이언트가 같은 값을 본다.
	self:method("Workspace", "GetServerTimeNow", function(_proxy)
		return 1000 + sched.now
	end)

	self:method("WorldRoot", "BulkMoveTo", function(proxy, parts, cframes, mode)
		assert(type(parts) == "table" and type(cframes) == "table", "BulkMoveTo(파트 목록, CFrame 목록, 방식)")
		assert(#parts == #cframes, "BulkMoveTo: 파트와 CFrame 의 수가 다르다")
		assert(
			mode == nil or (typeof(mode) == "EnumItem" and mode.EnumType == R.Enum.BulkMoveMode),
			"BulkMoveTo: 방식은 Enum.BulkMoveMode"
		)
		local world = engine:worldOf(engine.realOf[proxy])
		world.stats.bulkMoves = (world.stats.bulkMoves or 0) + 1
		for index, part in parts do
			local real = engine.realOf[part]
			assert(real and isA(real.ClassName, "BasePart"), "BulkMoveTo: 파트가 아닌 것이 들어 있다")
			assert(typeof(cframes[index]) == "CFrame", "BulkMoveTo: CFrame 이 아닌 것이 들어 있다")
			real.CFrame = cframes[index]
		end
	end)

	self:method("Players", "GetPlayerByUserId", function(proxy, userId)
		assert(type(userId) == "number", "GetPlayerByUserId(번호)")
		for _, child in engine.realOf[proxy]:GetChildren() do
			if child.ClassName == "Player" and child.UserId == userId then
				return engine:wrap(child)
			end
		end
		return nil
	end)

	-- 표시(attribute)가 바뀌면 신호가 울린다.
	self:method("Instance", "GetAttributeChangedSignal", function(proxy, name)
		assert(type(name) == "string", "GetAttributeChangedSignal(이름)")
		return engine:signalFor(engine.realOf[proxy], "Attribute:" .. name)
	end)
	self:method("Instance", "SetAttribute", function(proxy, name, value)
		local real = engine.realOf[proxy]
		assert(type(name) == "string", "SetAttribute(이름, 값)")
		local before = real:GetAttribute(name)
		real:SetAttribute(name, value)
		if before ~= value then
			engine:fire(real, "Attribute:" .. name)
		end
	end)

	self:method("WorldRoot", "Raycast", function(proxy, origin, direction, params)
		local real = engine.realOf[proxy]
		assert(typeof(origin) == "Vector3" and typeof(direction) == "Vector3", "Raycast(origin, direction, params)")
		local world = engine:worldOf(real)
		world.stats.raycasts += 1
		return engine:raycast(world, real, origin, direction, params)
	end)

	self:method("Camera", "ViewportPointToRay", function(proxy, x, y)
		local real = engine.realOf[proxy]
		assert(type(x) == "number" and type(y) == "number", "ViewportPointToRay(x, y)")
		local world = engine:worldOf(real)
		local from = real.CFrame.Position
		local target = world.aimTarget or (from + real.CFrame.LookVector * 100)
		return R.Ray.new(from, (target - from).Unit)
	end)

	self:method("UserInputService", "GetMouseLocation", function(_proxy)
		return R.Vector2.new(640, 360)
	end)

	self:method("SoundService", "PlayLocalSound", function(proxy, sound)
		local real = engine.realOf[proxy]
		local soundReal = engine.realOf[sound]
		assert(soundReal and soundReal.ClassName == "Sound", "PlayLocalSound 에는 Sound 를 넣는다")
		local world = engine:worldOf(real)
		world.stats.sounds[soundReal.SoundId] = (world.stats.sounds[soundReal.SoundId] or 0) + 1
	end)

	-- 글자 크기 재기(대강의 모형): 한글은 글자 크기의 0.93배, 그 밖의 글자는 0.55배 폭으로 본다.
	self:method("TextService", "GetTextSize", function(_proxy, text, size, font, frame)
		assert(type(text) == "string" and type(size) == "number", "GetTextSize(글, 크기, 글꼴, 칸)")
		assert(typeof(font) == "EnumItem" and typeof(frame) == "Vector2", "GetTextSize(글, 크기, 글꼴, 칸)")
		local width = 0
		for _, code in utf8.codes(text) do
			if code >= 0x1100 then
				width += size * 0.93
			elseif code == 32 then
				width += size * 0.28
			else
				width += size * 0.55
			end
		end
		local lines = math.max(1, math.ceil(width / frame.X))
		return R.Vector2.new(math.min(width, frame.X), lines * math.floor(size * 1.2 + 0.5))
	end)

	-- 해의 방향(대강의 모형): 동쪽(+X)에서 떠서 서쪽으로 지고, 위도만큼 -Z 쪽으로 기운다.
	self:method("Lighting", "GetSunDirection", function(proxy)
		local real = engine.realOf[proxy]
		local angle = (real.ClockTime - 6) / 24 * 2 * math.pi
		local tilt = math.rad(real.GeographicLatitude)
		local x, y = math.cos(angle), math.sin(angle)
		return R.Vector3.new(x, y * math.cos(tilt), -y * math.sin(tilt))
	end)

	self:method("RunService", "IsStudio", function(_proxy)
		return engine.studio
	end)
	self:method("RunService", "IsClient", function(proxy)
		return engine:worldOf(engine.realOf[proxy]).kind == "client"
	end)
	self:method("RunService", "IsServer", function(proxy)
		return engine:worldOf(engine.realOf[proxy]).kind == "server"
	end)

	self:method("MarketplaceService", "UserOwnsGamePassAsync", function(_proxy, userId, passId)
		assert(type(userId) == "number" and type(passId) == "number", "UserOwnsGamePassAsync(userId, passId)")
		sched:wait(0.05)
		engine.passChecks += 1
		if engine.marketFailCount > 0 then
			engine.marketFailCount -= 1
			error("MarketplaceService 요청 실패(흉내, 잠깐)")
		end
		if engine.marketFails then
			error("MarketplaceService 요청 실패(흉내)")
		end
		if engine.passLag > 0 then
			engine.passLag -= 1
			return false
		end
		local owned = engine.ownedPasses[userId]
		return owned ~= nil and owned[passId] == true
	end)

	self:method("MarketplaceService", "GetProductInfoAsync", function(_proxy, id, infoType)
		assert(type(id) == "number", "GetProductInfoAsync(번호, 종류)")
		assert(typeof(infoType) == "EnumItem" and infoType.Name == "GamePass", "게임패스는 Enum.InfoType.GamePass 로 묻는다")
		sched:wait(0.2)
		local price = engine.passPrices[id]
		if engine.marketFails or price == nil then
			error("MarketplaceService 요청 실패(흉내)")
		end
		return { PriceInRobux = price, IsForSale = true, Name = "pass" .. id, ProductType = "Game Pass" }
	end)

	self:method("MarketplaceService", "PromptGamePassPurchase", function(_proxy, player, passId)
		local playerReal = engine.realOf[player]
		assert(playerReal and playerReal.ClassName == "Player", "PromptGamePassPurchase(player, passId)")
		assert(type(passId) == "number", "PromptGamePassPurchase(player, passId)")
		table.insert(engine.prompts, { player = playerReal, passId = passId })
	end)

	self:method("StarterGui", "SetCoreGuiEnabled", function(proxy, coreType, enabled)
		assert(typeof(coreType) == "EnumItem" and type(enabled) == "boolean", "SetCoreGuiEnabled(종류, 켤지)")
		local world = engine:worldOf(engine.realOf[proxy])
		if world.coreGuiFailures > 0 then
			world.coreGuiFailures -= 1
			error("SetCoreGuiEnabled: 아직 준비되지 않았다(흉내)")
		end
		world.coreGui[coreType.Name] = enabled
	end)

	self:method("DataStoreService", "GetDataStore", function(proxy, name)
		assert(type(name) == "string", "GetDataStore(이름)")
		local world = engine:worldOf(engine.realOf[proxy])
		assert(world.kind == "server", "저장소는 서버에서만 쓴다")
		local store = world.datastore
		if not store or store.mode == "noaccess" then
			error("이 장소는 저장소(DataStore)를 쓸 수 없다(흉내)")
		end
		store.name = name
		return store.handle
	end)

	self:method("DataModel", "BindToClose", function(proxy, fn)
		assert(type(fn) == "function", "BindToClose(함수)")
		local world = engine:worldOf(engine.realOf[proxy])
		table.insert(world.closeCallbacks, fn)
	end)

	self:method("ParticleEmitter", "Emit", function(proxy, count)
		assert(count == nil or type(count) == "number", "Emit(개수)")
		local real = engine.realOf[proxy]
		local world = engine.currentWorld
		assert(real.Parent ~= nil, "부모가 없는 ParticleEmitter 는 아무것도 내뿜지 않는다")
		if world then
			-- 실제 로블록스에서는 방금 만들어 세계에 넣은 것을 같은 프레임에 내뿜으면 보이지 않는 일이 있다.
			if engine.bornAt[real] == sched.now then
				world.stats.lostParticles += count or 16
			else
				world.stats.particles += count or 16
			end
		end
	end)

	self:method("TweenService", "Create", function(_proxy, target, info, goals)
		local real = engine.realOf[target]
		assert(real, "TweenService:Create 의 첫 인자는 인스턴스여야 한다")
		assert(engine:typeof(info) == "TweenInfo", "TweenService:Create 의 둘째 인자는 TweenInfo 여야 한다")
		assert(type(goals) == "table", "TweenService:Create 의 셋째 인자는 표여야 한다")
		for key, value in goals do
			assert(hasProperty(real.ClassName, key), string.format("%s 는 %s 의 속성이 아니다", tostring(key), real.ClassName))
			local current = target[key]
			assert(
				typeof(current) == typeof(value),
				string.format("%s.%s 의 값 종류가 다르다(%s 자리에 %s)", real.ClassName, key, typeof(current), typeof(value))
			)
		end
		local tween = {}
		function tween.Play(_self)
			sched:delay(info.DelayTime + info.Time, function()
				for key, value in goals do
					target[key] = value
				end
			end)
		end
		function tween.Cancel(_self) end
		return tween
	end)

	self:method("Debris", "AddItem", function(_proxy, item, lifetime)
		local real = engine.realOf[item]
		assert(real, "Debris:AddItem 의 첫 인자는 인스턴스여야 한다")
		assert(lifetime == nil or type(lifetime) == "number", "Debris:AddItem(인스턴스, 초)")
		sched:delay(lifetime or 10, function()
			engine:destroy(real)
		end)
	end)
end

----------------------------------------------------------------------------------------------------
-- 세계(서버 하나, 클라이언트 여럿). 각자 장소 파일을 따로 읽어 들인 자기만의 DataModel 을 가진다.

function Engine:createWorld(kind, placeBytes)
	local dm = R.deserializePlace(placeBytes)
	local world = {
		kind = kind,
		engine = self,
		dm = dm,
		modules = {},
		viewport = R.Vector2.new(1280, 720),
		input = { MouseEnabled = true, KeyboardEnabled = true, TouchEnabled = false, GamepadEnabled = false },
		stats = { sent = {}, received = {}, sounds = {}, raycasts = 0, particles = 0, lostParticles = 0 },
		padDown = {}, -- [버튼 이름] = 눌려 있는가(게임패드)
		closeCallbacks = {},
		coreGui = {},
		coreGuiFailures = self.coreGuiFailures,
		clientOfPlayer = {},
		remotes = {},
		connected = true,
	}
	self.worldOfDm[dm] = world
	table.insert(self.worlds, world)

	local remotes = dm:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
	if remotes then
		for _, remote in remotes:GetChildren() do
			world.remotes[remote.Name] = remote
		end
	end
	world.env = self:baseEnv(world)
	return world
end

function Engine:baseEnv(world)
	local engine = self
	local sched = self.sched
	local env = {}

	for _, name in
		{
			"math",
			"string",
			"table",
			"utf8",
			"bit32",
			"buffer",
			"coroutine",
			"debug",
			"pcall",
			"xpcall",
			"error",
			"assert",
			"select",
			"pairs",
			"ipairs",
			"next",
			"tostring",
			"tonumber",
			"unpack",
			"rawget",
			"rawset",
			"rawequal",
			"rawlen",
			"setmetatable",
			"getmetatable",
			"newproxy",
			"type",
		}
	do
		env[name] = (getfenv() :: any)[name]
	end

	for _, name in
		{
			"Vector3",
			"Vector2",
			"CFrame",
			"Color3",
			"UDim",
			"UDim2",
			"NumberSequence",
			"NumberSequenceKeypoint",
			"ColorSequence",
			"ColorSequenceKeypoint",
			"NumberRange",
			"Rect",
			"Font",
			"BrickColor",
			"Ray",
			"Enum",
		}
	do
		env[name] = R[name]
	end

	env.game = self:wrap(world.dm)
	env.workspace = self:wrap(world.dm:GetService("Workspace"))
	env.task = sched:taskLibrary()
	env.os = {
		clock = function()
			return sched.now
		end,
		time = function()
			return 1798500000 + math.floor(sched.now)
		end,
		date = os.date,
		difftime = os.difftime,
	}
	env.tick = function()
		return 1798500000 + sched.now
	end
	env.time = function()
		return sched.now
	end
	env.wait = function(seconds)
		return sched:wait(seconds or 0.03)
	end
	env.typeof = function(value)
		return engine:typeof(value)
	end
	env.print = function(...)
		local parts = table.pack(...)
		for i = 1, parts.n do
			parts[i] = tostring(parts[i])
		end
		table.insert(engine.prints, table.concat(parts, " "))
	end
	env.warn = function(...)
		local parts = table.pack(...)
		for i = 1, parts.n do
			parts[i] = tostring(parts[i])
		end
		table.insert(engine.warnings, table.concat(parts, " "))
	end

	env.Instance = {
		new = function(className, parent)
			assert(type(className) == "string", "Instance.new(클래스 이름)")
			assert(parent == nil, "Instance.new 의 둘째 인자(부모)는 쓰지 않는다")
			local class = db:GetClass(className)
			assert(class, "없는 클래스: " .. className)
			local real = R.Instance.new(className)
			engine.bornAt[real] = sched.now -- 언제 만들었는지 적어 둔다(방금 만든 것의 동작을 흉내 낼 때 쓴다)
			return engine:wrap(real)
		end,
	}

	env.Random = {
		new = function(seed)
			if seed == nil then
				engine.seedCounter += 7919
				seed = engine.seedCounter
			end
			assert(type(seed) == "number", "Random.new(씨앗)")
			return newRandom(seed)
		end,
	}

	env.RaycastParams = {
		new = function()
			return setmetatable({ FilterType = R.Enum.RaycastFilterType.Exclude, FilterDescendantsInstances = {} }, RaycastParamsMeta)
		end,
	}

	env.TweenInfo = {
		new = function(time, style, direction, repeatCount, reverses, delayTime)
			assert(time == nil or type(time) == "number", "TweenInfo.new: 시간은 수여야 한다")
			assert(style == nil or (typeof(style) == "EnumItem" and style.EnumType == R.Enum.EasingStyle), "TweenInfo.new: EasingStyle")
			assert(
				direction == nil or (typeof(direction) == "EnumItem" and direction.EnumType == R.Enum.EasingDirection),
				"TweenInfo.new: EasingDirection"
			)
			assert(repeatCount == nil or type(repeatCount) == "number", "TweenInfo.new: 반복 횟수")
			assert(reverses == nil or type(reverses) == "boolean", "TweenInfo.new: 되돌아오기")
			assert(delayTime == nil or type(delayTime) == "number", "TweenInfo.new: 기다리는 시간")
			return setmetatable({
				Time = time or 1,
				EasingStyle = style or R.Enum.EasingStyle.Quad,
				EasingDirection = direction or R.Enum.EasingDirection.Out,
				RepeatCount = repeatCount or 0,
				Reverses = reverses or false,
				DelayTime = delayTime or 0,
			}, TweenInfoMeta)
		end,
	}

	env.require = function(target)
		local real = engine.realOf[target]
		assert(real and real.ClassName == "ModuleScript", "require 에는 ModuleScript 를 넣는다")
		return engine:requireModule(world, real)
	end

	return env
end

function Engine:loadScript(world, real)
	local env = table.clone(world.env)
	env.script = self:wrap(real)
	return luau.load(real.Source, { debugName = real:GetFullName(), environment = env, injectGlobals = false })
end

function Engine:requireModule(world, real)
	local entry = world.modules[real]
	if entry then
		if entry.loading then
			error("서로 물고 무는 require: " .. real:GetFullName())
		end
		return entry.value
	end
	entry = { loading = true }
	world.modules[real] = entry
	local previous = self.currentWorld
	self.currentWorld = world
	local results = table.pack(self:loadScript(world, real)())
	self.currentWorld = previous
	if results.n ~= 1 then
		error("모듈은 값 하나를 돌려줘야 한다: " .. real:GetFullName())
	end
	entry.loading = false
	entry.value = results[1]
	return entry.value
end

-- 시험 코드가 게임 모듈을 직접 불러 쓸 때.
function Engine:requirePath(world, path)
	local current = world.dm
	for _, name in string.split(path, ".") do
		local child = current:FindFirstChild(name)
		assert(child, "없는 경로: " .. path)
		current = child
	end
	return self:requireModule(world, current)
end

function Engine:runScript(world, real)
	local fn = self:loadScript(world, real)
	local engine = self
	return self.sched:spawn(function()
		engine.currentWorld = world
		fn()
	end)
end

-- 한 프레임: 통신 도착 -> 클라이언트 그리기 전 신호 -> 모든 세계의 Heartbeat.
function Engine:frame(dt)
	self:deliverNetwork()
	for _, hook in self.preFrame or {} do
		hook(dt)
	end
	for _, world in self.worlds do
		if world.running then
			self.currentWorld = world
			local runService = world.dm:GetService("RunService")
			if world.kind == "client" then
				self:fire(runService, "RenderStepped", dt)
				self.sched:flushDeferred()
			end
			self:fire(runService, "Stepped", self.sched.now, dt)
			self:fire(runService, "Heartbeat", dt)
			self.sched:flushDeferred()
		end
	end
end

Engine.isA = isA
Engine.hasProperty = hasProperty
Engine.R = R
Engine.serde = serde

return Engine
