--!strict
-- AnimPlayer: 구운 애니메이션 자료를 여러 개 섞어 재생한다.
--
-- 이 파일은 엔진을 직접 부르지 않는다. 관절에 값을 쓰는 일은 "어댑터"가 한다.
--   실제 게임: AnimPlayer.forModel(model, options)  → RobloxAdapter 를 쓴다
--   시험:      AnimPlayer.new(가짜 어댑터)
--
-- 섞는 순서(관절마다)
--   1) 우선순위가 높은 트랙부터 가중치만큼 차지한다. 남은 몫은 낮은 우선순위로 내려간다.
--   2) 끝까지 남은 몫은 "바탕 자세"가 채운다. 바탕은 회전 없음(단독 재생) 또는 Animator 가 쓴 값(얹기).
--   3) 덧입히기(additive) 트랙을 그 위에 곱한다.
--   4) 스프링이 걸린 관절은 결과 회전을 스프링으로 따라가게 한다(2차 동작).

local ClipEval = if script then require(script.Parent.ClipEval) else require("./ClipEval")
local Quat = if script then require(script.Parent.Quat) else require("./Quat")
local Signal = if script then require(script.Parent.Signal) else require("./Signal")
local Spring = if script then require(script.Parent.Spring) else require("./Spring")

export type Adapter = {
	-- 관절 이름(또는 파트 이름)으로 관절을 찾아 손잡이를 돌려준다. 없으면 nil.
	Resolve: (self: any, jointName: string, partName: string) -> any?,
	-- 바탕 자세를 읽는다(얹기 모드에서만 불린다). px,py,pz,qx,qy,qz,qw
	ReadBase: (self: any, handle: any) -> (number, number, number, number, number, number, number),
	Write: (self: any, handle: any, px: number, py: number, pz: number, qx: number, qy: number, qz: number, qw: number) -> (),
	WriteSize: (self: any, handle: any, sx: number, sy: number, sz: number) -> (),
	-- 더는 이 관절을 움직이지 않는다.
	Release: (self: any, handle: any) -> (),
	-- 한 프레임의 쓰기가 끝났다.
	Flush: (self: any) -> (),
	-- 이번 프레임은 쓰지 말아야 하는가(Animator 가 평가를 건너뛴 프레임).
	ShouldSkip: (self: any) -> boolean,
	-- 매 프레임 fn(dt) 을 부르게 잇는다. 끊는 함수를 돌려준다.
	Bind: (self: any, fn: (number) -> ()) -> () -> (),
	LayerOnAnimator: boolean,
	Destroy: (self: any) -> (),
}

local AnimPlayer = {}
AnimPlayer.__index = AnimPlayer

local Track = {}
Track.__index = Track

AnimPlayer.Priority = ClipEval.Priority
AnimPlayer.DefaultFade = 0.1

type Binding = { joint: number, track: ClipEval.Track }

-- ---------------------------------------------------------------- 트랙
local function newTrack(player: any, clip: ClipEval.Clip, bindings: { Binding }, options: any)
	local self = setmetatable({}, Track)
	self.Name = clip.name
	self.Clip = clip
	self.Length = clip.length
	self.Looped = if options.looped ~= nil then options.looped else clip.loop
	self.Priority = if options.priority ~= nil then options.priority else clip.priority
	self.Additive = if options.additive ~= nil then options.additive else clip.additive
	self.HoldLast = if options.holdLast ~= nil then options.holdLast else clip.holdLast
	self.IsPlaying = false
	self.Speed = 1
	self.TimePosition = 0
	self.WeightCurrent = 0
	self.WeightTarget = 0
	self.Stopped = Signal.new() -- 완전히 꺼졌을 때(가중치 0)
	self.Ended = Signal.new() -- 반복하지 않는 트랙이 끝에 닿았을 때
	self.DidLoop = Signal.new() -- 반복 트랙이 한 바퀴 돌았을 때
	self._player = player
	self._bindings = bindings
	self._fadeRate = 0
	self._lastEventTime = -1e-9
	self._ended = false
	self._markerSignals = {} :: { [string]: any }
	self._order = 0
	return self
end

-- 재생을 시작한다. startOffset(초)을 주면 그 시각부터 시작한다(서버가 알려 준 시작 시각에 맞출 때 쓴다).
function Track:Play(fadeTime: number?, weight: number?, speed: number?, startOffset: number?)
	local player = self._player
	local fade = fadeTime or AnimPlayer.DefaultFade
	self.WeightTarget = weight or 1
	self.Speed = speed or 1
	self.TimePosition = startOffset or 0
	if self.Looped and self.Length > 0 then
		self.TimePosition %= self.Length
	end
	self._lastEventTime = self.TimePosition - 1e-9
	self._ended = false
	self._stopping = false
	self.IsPlaying = true
	if fade <= 0 then
		self.WeightCurrent = self.WeightTarget
		self._fadeRate = 0
	else
		self._fadeRate = 1 / fade
	end
	player._order += 1
	self._order = player._order
	if not table.find(player._active, self) then
		table.insert(player._active, self)
	end
end

function Track:Stop(fadeTime: number?)
	if not self.IsPlaying then
		return
	end
	local fade = fadeTime or AnimPlayer.DefaultFade
	self.WeightTarget = 0
	self._stopping = true
	if fade <= 0 then
		self.WeightCurrent = 0
		self._fadeRate = 0
	else
		self._fadeRate = 1 / fade
	end
end

function Track:AdjustWeight(weight: number, fadeTime: number?)
	local fade = fadeTime or AnimPlayer.DefaultFade
	self.WeightTarget = weight
	if fade <= 0 then
		self.WeightCurrent = weight
		self._fadeRate = 0
	else
		self._fadeRate = 1 / fade
	end
end

function Track:AdjustSpeed(speed: number)
	self.Speed = speed
end

-- 이름이 같은 마커를 지날 때마다 값(문자열)과 함께 불리는 신호.
function Track:GetMarkerReachedSignal(name: string)
	local s = self._markerSignals[name]
	if not s then
		s = Signal.new()
		self._markerSignals[name] = s
	end
	return s
end

function Track:GetTimeOfMarker(name: string): number?
	for _, m in self.Clip.markers do
		if m.name == name then
			return m.t
		end
	end
	return nil
end

-- 구간(windup / active / recovery …)의 시작·끝 시각.
function Track:GetPhase(name: string): (number?, number?)
	for _, p in self.Clip.phases do
		if p.name == name then
			return p.t0, p.t1
		end
	end
	return nil, nil
end

-- 지금 어느 구간에 있는가(없으면 nil).
function Track:GetCurrentPhase(): string?
	local t = self.TimePosition
	for _, p in self.Clip.phases do
		if t >= p.t0 and t < p.t1 then
			return p.name
		end
	end
	return nil
end

local function fireMarkers(self: any, from: number, to: number)
	for _, m in self.Clip.markers do
		if m.t > from and m.t <= to then
			local s = self._markerSignals[m.name]
			if s then
				s:Fire(m.value)
			end
			self._player.MarkerReached:Fire(self, m.name, m.value)
		end
	end
end

local function advance(self: any, dt: number, timeDt: number)
	-- 가중치 페이드는 실제 시간 dt 로(히트스톱 중에도 진행), 재생 위치는 조절된 시간 timeDt 로
	if self.WeightCurrent ~= self.WeightTarget then
		if self._fadeRate <= 0 then
			self.WeightCurrent = self.WeightTarget
		else
			local step = self._fadeRate * dt
			local d = self.WeightTarget - self.WeightCurrent
			if math.abs(d) <= step then
				self.WeightCurrent = self.WeightTarget
			else
				self.WeightCurrent += if d > 0 then step else -step
			end
		end
	end
	if self._stopping and self.WeightCurrent <= 0 then
		self.IsPlaying = false
		self._stopping = false
		self.Stopped:Fire()
		return
	end
	local length = self.Length
	local t = self.TimePosition + timeDt * self.Speed
	local prev = self._lastEventTime
	if self.Looped and length > 0 then
		while t >= length do
			fireMarkers(self, prev, length)
			self.DidLoop:Fire()
			t -= length
			prev = -1e-9
		end
		fireMarkers(self, prev, t)
	else
		if t >= length then
			t = length
			fireMarkers(self, prev, length)
			if not self._ended then
				self._ended = true
				self.Ended:Fire()
				if not self.HoldLast then
					self:Stop(0.15)
				end
			end
		else
			fireMarkers(self, prev, t)
		end
	end
	self.TimePosition = math.max(0, t)
	self._lastEventTime = self.TimePosition
end

-- ---------------------------------------------------------------- 재생기
function AnimPlayer.new(adapter: Adapter)
	local self = setmetatable({}, AnimPlayer)
	self.Adapter = adapter
	self.TimeScale = 1
	self.PositionScale = 1 -- 위치 트랙에 곱한다(골격 크기가 다를 때: 내 엉덩이 높이 / clip.hipHeight)
	self.MarkerReached = Signal.new() -- (track, name, value)
	self._order = 0
	self._active = {} :: { any }
	self._jointNames = {} :: { string }
	self._jointIndex = {} :: { [string]: number }
	self._handles = {} :: { any }
	self._driven = {} :: { boolean } -- 지난 프레임에 값을 쓴 관절
	self._sized = {} :: { boolean } -- 크기 트랙이 있는 관절
	self._springs = {} :: { [number]: any }
	self._hitstop = 0
	self._unbind = nil :: (() -> ())?
	-- 관절별 누산기(프레임마다 다시 쓴다)
	self._acc = {} :: { number }
	self._touched = {} :: { number }
	self._touchedSet = {} :: { boolean }
	return self
end

-- 모델에 붙여 쓰는 편의 생성자. options 는 RobloxAdapter.new 에 그대로 넘긴다.
function AnimPlayer.forModel(model: any, options: any?)
	local RobloxAdapter = if script then require(script.Parent.RobloxAdapter) else require("./RobloxAdapter")
	return AnimPlayer.new(RobloxAdapter.new(model, options))
end

local function jointIndex(self: any, jointName: string, partName: string): number?
	local i = self._jointIndex[jointName]
	if i then
		return i
	end
	local handle = self.Adapter:Resolve(jointName, partName)
	if handle == nil then
		return nil
	end
	i = #self._jointNames + 1
	self._jointNames[i] = jointName
	self._jointIndex[jointName] = i
	self._handles[i] = handle
	return i
end

-- 구운 자료(ModuleScript 가 돌려준 표, 또는 ClipEval.prepare 를 거친 클립)를 트랙으로 만든다.
-- options: { priority: number?, looped: boolean?, additive: boolean?, holdLast: boolean?, joints: {string}? (이 관절만 움직인다) }
function AnimPlayer:LoadAnimation(data: any, options: any?)
	local opts = options or {}
	local clip: ClipEval.Clip = if data.format then ClipEval.prepare(data) else data
	local only: { [string]: boolean }? = nil
	if opts.joints then
		only = {}
		for _, n in opts.joints do
			(only :: any)[n] = true
		end
	end
	local bindings = {}
	local missing = {}
	for _, tr in clip.tracks do
		if only == nil or only[tr.joint] then
			local i = jointIndex(self, tr.joint, tr.part)
			if i then
				table.insert(bindings, { joint = i, track = tr })
				if tr.size then
					self._sized[i] = true
				end
			else
				table.insert(missing, tr.joint)
			end
		end
	end
	local track = newTrack(self, clip, bindings, opts)
	track.MissingJoints = missing
	return track
end

function AnimPlayer:GetPlayingTracks(): { any }
	local out = {}
	for _, t in self._active do
		if t.IsPlaying then
			table.insert(out, t)
		end
	end
	return out
end

function AnimPlayer:StopAll(fadeTime: number?)
	for _, t in self._active do
		t:Stop(fadeTime)
	end
end

-- 관절 회전에 스프링을 건다(2차 동작: 늦게 따라오고 넘쳤다 돌아온다). params = nil 이면 푼다.
-- params: { frequency: number? (Hz, 기본 4), damping: number? (기본 1 = 임계 감쇠) }
function AnimPlayer:SetSpring(jointName: string, params: { frequency: number?, damping: number? }?, partName: string?)
	local i = jointIndex(self, jointName, partName or jointName)
	if not i then
		return false
	end
	if params == nil then
		self._springs[i] = nil
	else
		self._springs[i] = {
			frequency = params.frequency or 4,
			damping = params.damping or 1,
			x = { 0, 0, 0, 1 },
			v = { 0, 0, 0, 0 },
			started = false,
		}
	end
	return true
end

-- 스프링이 걸린 관절을 툭 친다(회전벡터 속도, 라디안/초). 맞았을 때 머리가 젖혀지는 효과 등에 쓴다.
function AnimPlayer:Impulse(jointName: string, rx: number, ry: number, rz: number)
	local i = self._jointIndex[jointName]
	local s = i and self._springs[i]
	if not s then
		return
	end
	-- 쿼터니언 미분: q' = 0.5 * ω * q
	local x = s.x
	local dx, dy, dz, dw = Quat.mul(rx * 0.5, ry * 0.5, rz * 0.5, 0, x[1], x[2], x[3], x[4])
	s.v[1] += dx
	s.v[2] += dy
	s.v[3] += dz
	s.v[4] += dw
end

-- 히트스톱: seconds 동안 모든 트랙의 시간이 멈춘다(페이드는 계속된다).
function AnimPlayer:Hitstop(seconds: number)
	self._hitstop = math.max(self._hitstop, seconds)
end

local STRIDE = 11 -- qx qy qz qw px py pz sx sy sz remaining

local function touch(self: any, j: number): number
	local o = (j - 1) * STRIDE
	if not self._touchedSet[j] then
		self._touchedSet[j] = true
		table.insert(self._touched, j)
		local acc = self._acc
		for k = 1, 10 do
			acc[o + k] = 0
		end
		acc[o + 11] = 1
	end
	return o
end

-- 한 프레임 진행하고 관절에 쓴다. Start() 를 부르면 엔진이 매 프레임 불러 준다.
function AnimPlayer:Step(dt: number)
	local adapter = self.Adapter
	local active = self._active
	local sdt = dt * self.TimeScale
	if self._hitstop > 0 then
		local used = math.min(self._hitstop, dt)
		self._hitstop -= used
		if self._hitstop < 1e-9 then
			self._hitstop = 0
		end
		sdt = (dt - used) * self.TimeScale
		if sdt < 1e-9 then
			sdt = 0
		end
	end
	-- 1) 시간·가중치 진행
	for _, t in table.clone(active) do
		if t.IsPlaying then
			advance(t, dt, sdt)
		end
	end
	for i = #active, 1, -1 do
		if not active[i].IsPlaying then
			table.remove(active, i)
		end
	end
	if adapter:ShouldSkip() then
		return
	end
	-- 2) 우선순위 높은 것부터, 같은 우선순위는 한 묶음으로
	table.sort(active, function(a, b)
		if a.Priority ~= b.Priority then
			return a.Priority > b.Priority
		end
		return a._order < b._order
	end)
	local acc = self._acc
	local touched = self._touched
	local touchedSet = self._touchedSet
	table.clear(touched)
	table.clear(touchedSet)
	local group = {} :: { [number]: { number } } -- 관절 → {w, qx,qy,qz,qw, px,py,pz, sx,sy,sz}
	local n = #active
	local i = 1
	while i <= n do
		local pr = active[i].Priority
		table.clear(group)
		while i <= n and active[i].Priority == pr do
			local t = active[i]
			i += 1
			local w = t.WeightCurrent
			if w > 0 and not t.Additive then
				local f = ClipEval.frameAt(t.Clip, t.TimePosition)
				for _, b in t._bindings do
					local tr = b.track
					local g = group[b.joint]
					if not g then
						g = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
						group[b.joint] = g
					end
					local qx, qy, qz, qw = 0, 0, 0, 1
					if tr.rot then
						qx, qy, qz, qw = ClipEval.sampleRot(tr.rot, f)
					end
					if g[1] > 0 and g[2] * qx + g[3] * qy + g[4] * qz + g[5] * qw < 0 then
						qx, qy, qz, qw = -qx, -qy, -qz, -qw
					end
					g[2] += w * qx
					g[3] += w * qy
					g[4] += w * qz
					g[5] += w * qw
					if tr.pos then
						local px, py, pz = ClipEval.sampleVec(tr.pos, f)
						g[6] += w * px
						g[7] += w * py
						g[8] += w * pz
					end
					local sx, sy, sz = 1, 1, 1
					if tr.size then
						sx, sy, sz = ClipEval.sampleVec(tr.size, f)
					end
					g[9] += w * sx
					g[10] += w * sy
					g[11] += w * sz
					g[1] += w
				end
			end
		end
		for j, g in group do
			local o = touch(self, j)
			local remaining = acc[o + 11]
			if remaining > 1e-6 then
				local gw = g[1]
				local level = math.min(1, gw)
				local a = remaining * level
				local qx, qy, qz, qw = Quat.normalize(g[2], g[3], g[4], g[5])
				if acc[o + 1] * qx + acc[o + 2] * qy + acc[o + 3] * qz + acc[o + 4] * qw < 0 then
					qx, qy, qz, qw = -qx, -qy, -qz, -qw
				end
				acc[o + 1] += a * qx
				acc[o + 2] += a * qy
				acc[o + 3] += a * qz
				acc[o + 4] += a * qw
				acc[o + 5] += a * g[6] / gw
				acc[o + 6] += a * g[7] / gw
				acc[o + 7] += a * g[8] / gw
				acc[o + 8] += a * g[9] / gw
				acc[o + 9] += a * g[10] / gw
				acc[o + 10] += a * g[11] / gw
				acc[o + 11] = remaining * (1 - level)
			end
		end
	end
	-- 덧입히기 트랙이 건드리는 관절도 대상에 넣는다
	for _, t in active do
		if t.Additive and t.WeightCurrent > 0 then
			for _, b in t._bindings do
				touch(self, b.joint)
			end
		end
	end
	for j in self._springs do
		if self._driven[j] or touchedSet[j] then
			touch(self, j)
		end
	end
	-- 3) 남은 몫을 바탕 자세로 채운다
	local layer = adapter.LayerOnAnimator
	local handles = self._handles
	for _, j in touched do
		local o = (j - 1) * STRIDE
		local r = acc[o + 11]
		local bpx, bpy, bpz, bqx, bqy, bqz, bqw = 0, 0, 0, 0, 0, 0, 1
		if layer and r > 1e-6 then
			bpx, bpy, bpz, bqx, bqy, bqz, bqw = adapter:ReadBase(handles[j])
		end
		if acc[o + 1] * bqx + acc[o + 2] * bqy + acc[o + 3] * bqz + acc[o + 4] * bqw < 0 then
			bqx, bqy, bqz, bqw = -bqx, -bqy, -bqz, -bqw
		end
		acc[o + 1], acc[o + 2], acc[o + 3], acc[o + 4] =
			Quat.normalize(acc[o + 1] + r * bqx, acc[o + 2] + r * bqy, acc[o + 3] + r * bqz, acc[o + 4] + r * bqw)
		local ps = self.PositionScale
		acc[o + 5] = acc[o + 5] * ps + r * bpx
		acc[o + 6] = acc[o + 6] * ps + r * bpy
		acc[o + 7] = acc[o + 7] * ps + r * bpz
		acc[o + 8] += r
		acc[o + 9] += r
		acc[o + 10] += r
	end
	-- 4) 덧입히기
	for _, t in active do
		local w = t.WeightCurrent
		if t.Additive and w > 0 then
			local f = ClipEval.frameAt(t.Clip, t.TimePosition)
			local ps = self.PositionScale
			for _, b in t._bindings do
				local tr = b.track
				local o = (b.joint - 1) * STRIDE
				if tr.rot then
					local ax, ay, az, aw = ClipEval.sampleRot(tr.rot, f)
					ax, ay, az, aw = Quat.scale(ax, ay, az, aw, w)
					acc[o + 1], acc[o + 2], acc[o + 3], acc[o + 4] =
						Quat.mul(ax, ay, az, aw, acc[o + 1], acc[o + 2], acc[o + 3], acc[o + 4])
				end
				if tr.pos then
					local px, py, pz = ClipEval.sampleVec(tr.pos, f)
					acc[o + 5] += w * px * ps
					acc[o + 6] += w * py * ps
					acc[o + 7] += w * pz * ps
				end
				if tr.size then
					local sx, sy, sz = ClipEval.sampleVec(tr.size, f)
					acc[o + 8] *= 1 + (sx - 1) * w
					acc[o + 9] *= 1 + (sy - 1) * w
					acc[o + 10] *= 1 + (sz - 1) * w
				end
			end
		end
	end
	-- 5) 스프링, 6) 쓰기
	local driven = self._driven
	for _, j in touched do
		local o = (j - 1) * STRIDE
		local qx, qy, qz, qw = acc[o + 1], acc[o + 2], acc[o + 3], acc[o + 4]
		local s = self._springs[j]
		if s then
			local x, v = s.x, s.v
			if not s.started then
				s.started = true
				x[1], x[2], x[3], x[4] = qx, qy, qz, qw
			elseif dt > 0 then
				if x[1] * qx + x[2] * qy + x[3] * qz + x[4] * qw < 0 then
					qx, qy, qz, qw = -qx, -qy, -qz, -qw
				end
				x[1], v[1] = Spring.step(x[1], v[1], qx, s.frequency, s.damping, dt)
				x[2], v[2] = Spring.step(x[2], v[2], qy, s.frequency, s.damping, dt)
				x[3], v[3] = Spring.step(x[3], v[3], qz, s.frequency, s.damping, dt)
				x[4], v[4] = Spring.step(x[4], v[4], qw, s.frequency, s.damping, dt)
			end
			qx, qy, qz, qw = Quat.normalize(x[1], x[2], x[3], x[4])
			acc[o + 1], acc[o + 2], acc[o + 3], acc[o + 4] = qx, qy, qz, qw
		end
		local h = handles[j]
		adapter:Write(h, acc[o + 5], acc[o + 6], acc[o + 7], qx, qy, qz, qw)
		if self._sized[j] then
			adapter:WriteSize(h, acc[o + 8], acc[o + 9], acc[o + 10])
		end
		driven[j] = true
	end
	-- 이번 프레임에 빠진 관절은 놓아준다
	for j in driven do
		if not touchedSet[j] then
			driven[j] = nil
			adapter:Release(handles[j])
		end
	end
	adapter:Flush()
end

-- 디버그·시험용: 마지막 Step 에서 관절에 쓴 값. { px,py,pz, qx,qy,qz,qw, sx,sy,sz } 또는 nil
function AnimPlayer:GetPose(jointName: string): { number }?
	local j = self._jointIndex[jointName]
	if not j or not self._driven[j] then
		return nil
	end
	local o = (j - 1) * STRIDE
	local a = self._acc
	return { a[o + 5], a[o + 6], a[o + 7], a[o + 1], a[o + 2], a[o + 3], a[o + 4], a[o + 8], a[o + 9], a[o + 10] }
end

-- 엔진의 프레임 이벤트(RunService.PreSimulation)에 잇는다.
function AnimPlayer:Start()
	if self._unbind then
		return
	end
	self._unbind = self.Adapter:Bind(function(dt: number)
		self:Step(dt)
	end)
end

function AnimPlayer:Stop()
	if self._unbind then
		self._unbind()
		self._unbind = nil
	end
end

function AnimPlayer:Destroy()
	self:Stop()
	for j in self._driven do
		self.Adapter:Release(self._handles[j])
	end
	table.clear(self._driven)
	table.clear(self._active)
	self.MarkerReached:DisconnectAll()
	self.Adapter:Destroy()
end

return AnimPlayer
