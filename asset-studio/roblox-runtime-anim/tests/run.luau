--!strict
-- 단위 시험 + 파이썬과의 교차 시험.  실행: lune run tests/run.luau  (roblox-runtime-anim 폴더에서)
-- expected.json 과 fixtures/ 는 `python -m anim samples` 가 만든다.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local AnimPlayer = require("../src/AnimPlayer")
local ClipEval = require("../src/ClipEval")
local Easing = require("../src/Easing")
local Quat = require("../src/Quat")
local RobloxAdapter = require("../src/RobloxAdapter")
local Signal = require("../src/Signal")
local Spring = require("../src/Spring")

local expected = serde.decode("json", fs.readFile("tests/expected.json"))

local fixtures: { [string]: any } = {
	r15_walk = require("./fixtures/r15_walk"),
	r15_melee = require("./fixtures/r15_melee"),
	r15_jump = require("./fixtures/r15_jump"),
	r15_hit = require("./fixtures/r15_hit"),
	boss_slam = require("./fixtures/boss_slam"),
	key_wave = require("./fixtures/key_wave"),
}

local passed, failed = 0, 0
local current = ""

local function check(cond: boolean, message: string)
	if cond then
		passed += 1
	else
		failed += 1
		print(`  실패 [{current}] {message}`)
	end
end

local function near(a: number, b: number, tol: number?): boolean
	return math.abs(a - b) <= (tol or 1e-9)
end

local function suite(name: string, fn: () -> ())
	current = name
	local before = failed
	local ok, err = pcall(fn)
	if not ok then
		failed += 1
		print(`  오류 [{name}] {err}`)
	end
	print(`{if failed == before then "통과" else "실패"}  {name}`)
end

-- 가짜 어댑터: 쓴 값을 표에 모은다
local function mockAdapter(base: { [string]: { number } }?)
	local a = {
		LayerOnAnimator = base ~= nil,
		writes = {} :: { [string]: { number } },
		sizes = {} :: { [string]: { number } },
		released = {} :: { string },
		missing = {} :: { [string]: boolean },
		flushes = 0,
		skip = false,
		bound = nil :: ((number) -> ())?,
	}
	function a.Resolve(self: any, jointName: string, _partName: string): any?
		if self.missing[jointName] then
			return nil
		end
		return jointName
	end
	function a.ReadBase(_self: any, handle: any)
		local b = (base and base[handle]) or { 0, 0, 0, 0, 0, 0, 1 }
		return b[1], b[2], b[3], b[4], b[5], b[6], b[7]
	end
	function a.Write(self: any, handle: any, px, py, pz, qx, qy, qz, qw)
		self.writes[handle] = { px, py, pz, qx, qy, qz, qw }
	end
	function a.WriteSize(self: any, handle: any, sx, sy, sz)
		self.sizes[handle] = { sx, sy, sz }
	end
	function a.Release(self: any, handle: any)
		table.insert(self.released, handle)
		self.writes[handle] = nil
	end
	function a.Flush(self: any)
		self.flushes += 1
	end
	function a.ShouldSkip(self: any): boolean
		return self.skip
	end
	function a.Bind(self: any, fn: (number) -> ())
		self.bound = fn
		return function()
			self.bound = nil
		end
	end
	function a.Destroy(_self: any) end
	return a
end

-- ---------------------------------------------------------------- 교차 시험(파이썬과 같은 값인가)
suite("교차: 이징", function()
	check(#Easing.names == #expected.easing.names, "이징 개수가 다르다")
	for i, name in expected.easing.names do
		check(Easing.names[i] == name, `이징 {i} 이름: {Easing.names[i]} ~= {name}`)
		for k, u in expected.easing.u do
			local got = Easing.ease(i - 1, u)
			check(near(got, expected.easing.values[i][k], 1e-9), `{name}({u}) = {got}, 기대 {expected.easing.values[i][k]}`)
		end
	end
end)

suite("교차: slerp", function()
	for i, c in expected.slerp do
		local x, y, z, w = Quat.slerp(c.a[1], c.a[2], c.a[3], c.a[4], c.b[1], c.b[2], c.b[3], c.b[4], c.t)
		check(near(x, c.out[1]) and near(y, c.out[2]) and near(z, c.out[3]) and near(w, c.out[4]), `slerp {i}`)
	end
end)

suite("교차: 스프링", function()
	for i, c in expected.spring do
		local x, v = c.x, c.v
		for k, s in c.steps do
			x, v = Spring.step(x, v, c.goal, c.freq, c.damping, c.dt)
			check(near(x, s[1], 1e-9) and near(v, s[2], 1e-8), `스프링 {i} 걸음 {k}: {x}, {v}`)
		end
	end
end)

suite("교차: 클립 평가", function()
	local count = 0
	for _, c in expected.clips do
		local clip = ClipEval.prepare(fixtures[c.file])
		for ti, t in c.times do
			local got = ClipEval.evaluate(clip, t)
			for joint, want in c.poses[ti] do
				local g = got[joint]
				check(g ~= nil, `{c.file}: 관절 {joint} 가 없다`)
				for _, key in { "rot", "pos", "size" } do
					local wv = want[key]
					if wv then
						for k, x in wv do
							count += 1
							if not near(g[key][k], x, 1e-9) then
								check(false, `{c.file} t={t} {joint}.{key}[{k}] = {g[key][k]}, 기대 {x}`)
							end
						end
					end
				end
			end
		end
	end
	check(count > 3000, `비교한 값이 너무 적다: {count}`)
	print(`    비교한 값 {count}개`)
end)

suite("교차: 섞기(우선순위·가중치·덧입히기·바탕)", function()
	for mi, m in expected.mix do
		local adapter = mockAdapter(m.base)
		local player = AnimPlayer.new(adapter :: any)
		player.PositionScale = m.positionScale or 1
		for _, layer in m.layers do
			local track =
				player:LoadAnimation(fixtures[layer.file], { priority = layer.priority, additive = layer.additive, looped = false })
			track:Play(0, layer.weight, 1, layer.time)
		end
		player:Step(0)
		local n = 0
		for joint, want in m.result do
			local w = adapter.writes[joint]
			check(w ~= nil, `섞기 {mi}: {joint} 에 쓰지 않았다`)
			if w then
				local s = adapter.sizes[joint] or { 1, 1, 1 }
				local got = { w[1], w[2], w[3], w[4], w[5], w[6], w[7], s[1], s[2], s[3] }
				-- 쿼터니언은 부호가 반대여도 같은 회전이다
				local sign = if got[4] * want[4] + got[5] * want[5] + got[6] * want[6] + got[7] * want[7] < 0 then -1 else 1
				for k = 1, 10 do
					local gv = if k >= 4 and k <= 7 then got[k] * sign else got[k]
					if not near(gv, want[k], 1e-9) then
						check(false, `섞기 {mi} {joint}[{k}] = {gv}, 기대 {want[k]}`)
					end
				end
				n += 1
			end
		end
		check(n > 0, `섞기 {mi}: 비교한 관절이 없다`)
	end
end)

-- ---------------------------------------------------------------- 동작 시험
suite("신호", function()
	local s = Signal.new()
	local log = {}
	local c1 = s:Connect(function(v)
		table.insert(log, "a" .. v)
	end)
	s:Once(function(v)
		table.insert(log, "b" .. v)
	end)
	s:Fire("1")
	s:Fire("2")
	c1:Disconnect()
	s:Fire("3")
	check(table.concat(log, ",") == "a1,b1,a2", table.concat(log, ","))
end)

suite("쿼터니언", function()
	local x, y, z, w = Quat.fromRotVec(0, math.pi / 2, 0)
	check(near(y, math.sin(math.pi / 4)) and near(w, math.cos(math.pi / 4)) and x == 0 and z == 0, "fromRotVec")
	local ax, ay, az, aw = Quat.mul(x, y, z, w, x, y, z, w)
	check(near(Quat.angle(ax, ay, az, aw, 0, 1, 0, 0), 0, 1e-6), "90° 두 번 = 180°")
	local hx, hy, hz, hw = Quat.scale(ax, ay, az, aw, 0.5)
	check(near(Quat.angle(hx, hy, hz, hw, x, y, z, w), 0, 1e-6), "scale 0.5")
end)

suite("자료 검사", function()
	check(not pcall(ClipEval.prepare, { format = "other" }), "다른 형식을 받아들였다")
	check(not pcall(ClipEval.prepare, { format = "doppel-anim", version = 99, tracks = {} }), "모르는 판을 받아들였다")
	local clip = ClipEval.prepare(fixtures.r15_melee)
	check(clip.priority == ClipEval.Priority.Action, "우선순위 이름 → 숫자")
	check(#clip.phases == 3 and clip.phases[2].name == "active", "구간")
end)

suite("페이드·정지·놓아주기", function()
	local adapter = mockAdapter()
	local player = AnimPlayer.new(adapter :: any)
	local track = player:LoadAnimation(fixtures.r15_walk)
	local stopped = 0
	track.Stopped:Connect(function()
		stopped += 1
	end)
	track:Play(0.2)
	player:Step(0.1)
	check(near(track.WeightCurrent, 0.5, 1e-9), `0.1초 뒤 가중치 {track.WeightCurrent}`)
	check(adapter.writes.LeftHip ~= nil, "관절에 쓰지 않았다")
	player:Step(0.1)
	player:Step(0.1)
	check(track.WeightCurrent == 1, "가중치가 1 이 아니다")
	local full = adapter.writes.LeftHip
	local want = ClipEval.evaluate(track.Clip, track.TimePosition).LeftHip.rot
	check(
		near(math.abs(full[4] * want[1] + full[5] * want[2] + full[6] * want[3] + full[7] * want[4]), 1, 1e-9),
		"가중치 1 일 때 클립 값과 같아야 한다"
	)
	track:Stop(0.1)
	player:Step(0.05)
	check(track.IsPlaying and near(track.WeightCurrent, 0.5, 1e-9), "멈추는 중")
	player:Step(0.06)
	check(not track.IsPlaying and stopped == 1, "멈춤 신호")
	check(#player:GetPlayingTracks() == 0, "재생 목록이 비어야 한다")
	check(table.find(adapter.released, "LeftHip") ~= nil and adapter.writes.LeftHip == nil, "관절을 놓아주지 않았다")
	check(adapter.flushes >= 5, "Flush")
end)

suite("반복·마커", function()
	local adapter = mockAdapter()
	local player = AnimPlayer.new(adapter :: any)
	local track = player:LoadAnimation(fixtures.r15_walk)
	local steps, loops = {}, 0
	track:GetMarkerReachedSignal("Footstep"):Connect(function(v)
		table.insert(steps, v)
	end)
	track.DidLoop:Connect(function()
		loops += 1
	end)
	local all = 0
	player.MarkerReached:Connect(function(_t, name)
		if name == "Footstep" then
			all += 1
		end
	end)
	track:Play(0)
	local dt = track.Length / 16
	for _ = 1, 39 do -- 2.4 바퀴
		player:Step(dt)
	end
	check(loops == 2, `돈 횟수 {loops}`)
	check(table.concat(steps, "") == "RLRLR", `발소리 순서 {table.concat(steps, "")}`)
	check(all == 5, "player.MarkerReached")
	check(track.TimePosition >= 0 and track.TimePosition < track.Length, "재생 위치가 범위 밖")
	check(track:GetTimeOfMarker("Footstep") == 0, "GetTimeOfMarker")
end)

suite("한 번 재생·끝·구간", function()
	local adapter = mockAdapter()
	local player = AnimPlayer.new(adapter :: any)
	local track = player:LoadAnimation(fixtures.r15_melee)
	local log = {}
	for _, name in { "ActiveStart", "ActiveEnd", "Cancel" } do
		track:GetMarkerReachedSignal(name):Connect(function()
			table.insert(log, name)
		end)
	end
	local ended = 0
	track.Ended:Connect(function()
		ended += 1
	end)
	track:Play(0)
	local t0, t1 = track:GetPhase("active")
	check(t0 ~= nil and t1 ~= nil and (t1 :: number) > (t0 :: number), "active 구간")
	local seen = {}
	for _ = 1, 80 do
		player:Step(1 / 60)
		local ph = track:GetCurrentPhase()
		if ph and seen[#seen] ~= ph then
			table.insert(seen, ph)
		end
	end
	check(table.concat(log, ",") == "ActiveStart,ActiveEnd,Cancel", table.concat(log, ","))
	check(table.concat(seen, ",") == "windup,active,recovery", table.concat(seen, ","))
	check(ended == 1 and not track.IsPlaying, "끝나면 저절로 멈춰야 한다")
	-- holdLast: 끝 자세를 붙든다
	local hold = player:LoadAnimation(fixtures.r15_melee, { holdLast = true })
	hold:Play(0)
	for _ = 1, 80 do
		player:Step(1 / 60)
	end
	check(hold.IsPlaying and hold.TimePosition == hold.Length, "holdLast")
	-- 시작 위치를 주고 재생(서버가 알려 준 시각에 맞추기)
	local late = player:LoadAnimation(fixtures.r15_melee)
	local fired = 0
	late:GetMarkerReachedSignal("ActiveStart"):Connect(function()
		fired += 1
	end)
	late:Play(0, 1, 1, (t1 :: number) + 0.01)
	player:Step(1 / 60)
	check(fired == 0, "지나간 마커는 울리지 않는다")
end)

suite("히트스톱·속도", function()
	local adapter = mockAdapter()
	local player = AnimPlayer.new(adapter :: any)
	local track = player:LoadAnimation(fixtures.r15_melee)
	track:Play(0)
	player:Step(0.1)
	check(near(track.TimePosition, 0.1), "0.1초")
	player:Hitstop(0.05)
	player:Step(0.03)
	player:Step(0.02)
	check(near(track.TimePosition, 0.1), `히트스톱 중에는 멈춘다: {track.TimePosition}`)
	player:Step(0.1)
	check(near(track.TimePosition, 0.2), "히트스톱 뒤 다시 간다")
	track:AdjustSpeed(0.5)
	player.TimeScale = 2
	player:Step(0.1)
	check(near(track.TimePosition, 0.3), "속도 0.5 × 시간 배율 2")
end)

suite("없는 관절·관절 고르기", function()
	local adapter = mockAdapter()
	adapter.missing.Neck = true
	local player = AnimPlayer.new(adapter :: any)
	local track = player:LoadAnimation(fixtures.r15_walk)
	check(table.find(track.MissingJoints, "Neck") ~= nil, "없는 관절 목록")
	local arms = player:LoadAnimation(fixtures.r15_melee, { joints = { "RightShoulder", "RightElbow" } })
	arms:Play(0)
	player:Step(0.1)
	local n = 0
	for _ in adapter.writes do
		n += 1
	end
	check(n == 2 and adapter.writes.RightShoulder ~= nil, `고른 관절만 써야 한다: {n}`)
end)

suite("스프링(2차 동작)", function()
	local adapter = mockAdapter()
	local player = AnimPlayer.new(adapter :: any)
	local track = player:LoadAnimation(fixtures.r15_melee, { holdLast = true })
	check(player:SetSpring("Neck", { frequency = 3, damping = 0.5 }), "SetSpring")
	track:Play(0)
	player:Step(1 / 60)
	local lagMax = 0
	for _ = 1, 50 do
		player:Step(1 / 60)
		local w = adapter.writes.Neck
		local c = ClipEval.evaluate(track.Clip, track.TimePosition).Neck.rot
		lagMax = math.max(lagMax, Quat.angle(w[4], w[5], w[6], w[7], c[1], c[2], c[3], c[4]))
	end
	check(lagMax > math.rad(0.5), `스프링이 늦게 따라와야 한다: {math.deg(lagMax)}°`)
	for _ = 1, 240 do
		player:Step(1 / 60)
	end
	local w = adapter.writes.Neck
	local c = ClipEval.evaluate(track.Clip, track.Length).Neck.rot
	check(Quat.angle(w[4], w[5], w[6], w[7], c[1], c[2], c[3], c[4]) < math.rad(0.05), "멈추면 목표에 닿아야 한다")
	player:Impulse("Neck", 6, 0, 0)
	player:Step(1 / 60)
	w = adapter.writes.Neck
	check(Quat.angle(w[4], w[5], w[6], w[7], c[1], c[2], c[3], c[4]) > math.rad(1), "Impulse 로 흔들려야 한다")
end)

suite("크기 트랙·건너뛰기·Start", function()
	local adapter = mockAdapter()
	local player = AnimPlayer.new(adapter :: any)
	local track = player:LoadAnimation(fixtures.r15_jump)
	track:Play(0)
	player:Start()
	check(adapter.bound ~= nil, "Bind");
	(adapter.bound :: any)(0.2)
	local s = adapter.sizes.Waist
	check(s ~= nil and s[2] < 0.95 and near(s[1] * s[2] * s[3], 1, 0.01), "웅크릴 때 가슴이 눌리고 부피는 그대로")
	adapter.skip = true
	local before = adapter.flushes;
	(adapter.bound :: any)(0.1)
	check(adapter.flushes == before and near(track.TimePosition, 0.3), "건너뛰는 프레임: 시간은 가고 쓰지는 않는다")
	player:Destroy()
	check(adapter.bound == nil, "Destroy 가 연결을 끊어야 한다")
end)

-- ---------------------------------------------------------------- 엔진 호출부(가짜 엔진으로 오류 없이 도는지만)
suite("RobloxAdapter(가짜 엔진, joint 모드)", function()
	local function fakeCF(px, py, pz, qx, qy, qz, qw)
		return { p = { px or 0, py or 0, pz or 0 }, q = { qx or 0, qy or 0, qz or 0, qw or 1 } }
	end
	local function inst(class: string, name: string, props: any?)
		local o = props or {}
		o.ClassName, o.Name = class, name
		function o.IsA(self: any, c: string)
			return self.ClassName == c
		end
		return o
	end
	local size = setmetatable({ 1, 2, 1 }, {
		__mul = function(a, b)
			return { a[1] * b[1], a[2] * b[2], a[3] * b[3] }
		end,
	})
	local upper = inst("Part", "UpperTorso", { Size = size })
	local arm = inst("MeshPart", "RightUpperArm", { Size = size })
	local joints = {
		inst("Motor6D", "Waist", { Part1 = upper, Transform = fakeCF() }),
		inst("AnimationConstraint", "RightShoulder", { Attachment1 = { Parent = arm }, Transform = fakeCF() }),
		inst("Motor6D", "RightShoulder", { Part1 = arm, Transform = fakeCF() }),
		inst("Bone", "Tail1", { Transform = fakeCF() }),
		inst("Animator", "Animator", { EvaluationThrottled = false }),
	}
	local model = {
		GetDescendants = function()
			return joints
		end,
	}
	local connected = 0
	local env = {
		CFrame = { new = fakeCF },
		Vector3 = {
			new = function(x, y, z)
				return { x, y, z }
			end,
		},
		RunService = {
			PreSimulation = {
				Connect = function(_self, _fn)
					connected += 1
					return {
						Disconnect = function()
							connected -= 1
						end,
					}
				end,
			},
		},
		workspace = {},
	}
	local adapter = RobloxAdapter.new(model, { env = env, layerOnAnimator = false })
	local h = adapter:Resolve("RightShoulder", "RightUpperArm")
	check(h ~= nil and h.joint.ClassName == "AnimationConstraint", "AnimationConstraint 를 먼저 골라야 한다")
	check(adapter:Resolve("Nope", "UpperTorso").joint.Name == "Waist", "파트 이름으로도 찾는다")
	check(h.part == arm, "AnimationConstraint 의 파트는 Attachment1 의 부모")
	check(
		adapter:Resolve("Nope", "RightUpperArm").joint.ClassName == "AnimationConstraint",
		"파트 이름으로 찾을 때도 AnimationConstraint 가 먼저"
	)
	check(adapter:Resolve("Tail1", "TailA").joint.ClassName == "Bone", "Bone 도 받는다")
	check(adapter:Resolve("Nope", "Nope") == nil, "없는 관절은 nil")
	local player = AnimPlayer.new(adapter :: any)
	local track = player:LoadAnimation(fixtures.r15_jump, { joints = { "RightShoulder", "Waist" } })
	track:Play(0)
	player:Start()
	check(connected == 1, "PreSimulation 에 이어야 한다")
	player:Step(0.2)
	check(joints[2].Transform.q[4] < 0.9999, "Transform 을 써야 한다")
	check(upper.Size[2] < 2, "파트 Size 를 바꿔야 한다")
	track:Stop(0)
	player:Step(0.01)
	check(joints[2].Transform.q[4] == 1 and upper.Size[2] == 2, "놓아주면 원래대로")
	player:Destroy()
	check(connected == 0, "연결을 끊어야 한다")
	local layered = RobloxAdapter.new(model, { env = env })
	check(layered.LayerOnAnimator == true, "Animator 가 있으면 얹기 모드가 기본")
	-- 얹기 모드: Animator 가 이 관절을 안 쓰는 동안에도 덧입히기가 프레임마다 쌓이지 않는다
	local baseCF = fakeCF(0, 0, 0, 0, math.sin(0.25), 0, math.cos(0.25))
	function baseCF.ToAxisAngle(_self: any)
		return { X = 0, Y = 1, Z = 0 }, 0.5
	end
	baseCF.Position = { X = 0, Y = 0, Z = 0 }
	joints[1].Transform = baseCF
	local p2 = AnimPlayer.new(layered :: any)
	local add = p2:LoadAnimation(fixtures.r15_hit, { additive = true, holdLast = true, joints = { "Waist" } })
	add:Play(0, 1, 1, 0.1)
	add:AdjustSpeed(0)
	p2:Step(0.01)
	local first = joints[1].Transform.q
	p2:Step(0.01)
	p2:Step(0.01)
	local third = joints[1].Transform.q
	check(
		Quat.angle(first[1], first[2], first[3], first[4], third[1], third[2], third[3], third[4]) < 1e-9,
		"덧입히기가 쌓이면 안 된다"
	)
	check(Quat.angle(first[1], first[2], first[3], first[4], 0, math.sin(0.25), 0, math.cos(0.25)) > 0.01, "바탕 위에 얹혀야 한다")
	add:Stop(0)
	p2:Step(0.01)
	local back = joints[1].Transform.q
	check(
		Quat.angle(back[1], back[2], back[3], back[4], 0, math.sin(0.25), 0, math.cos(0.25)) < 1e-6,
		"멈추면 바탕으로 돌아간다"
	)
	joints[5].EvaluationThrottled = true
	check(layered:ShouldSkip() == true, "EvaluationThrottled 면 건너뛴다")
end)

suite("RobloxAdapter(가짜 엔진, cframe 모드) — 파이썬 FK 와 교차", function()
	-- 위치 + 쿼터니언으로 만든 작은 CFrame 흉내
	local CF = {}
	CF.__index = CF
	local function rotate(q, v)
		local x, y, z, w = q[1], q[2], q[3], q[4]
		local tx, ty, tz = 2 * (y * v[3] - z * v[2]), 2 * (z * v[1] - x * v[3]), 2 * (x * v[2] - y * v[1])
		return { v[1] + w * tx + (y * tz - z * ty), v[2] + w * ty + (z * tx - x * tz), v[3] + w * tz + (x * ty - y * tx) }
	end
	function CF.new(px, py, pz, qx, qy, qz, qw)
		return setmetatable({ p = { px or 0, py or 0, pz or 0 }, q = { qx or 0, qy or 0, qz or 0, qw or 1 } }, CF)
	end
	CF.__mul = function(a, b)
		local r = rotate(a.q, b.p)
		local x, y, z, w = Quat.mul(a.q[1], a.q[2], a.q[3], a.q[4], b.q[1], b.q[2], b.q[3], b.q[4])
		return CF.new(a.p[1] + r[1], a.p[2] + r[2], a.p[3] + r[3], x, y, z, w)
	end
	local V3 = {}
	V3.__index = V3
	function V3.new(x, y, z)
		return setmetatable({ X = x, Y = y, Z = z }, V3)
	end
	V3.__mul = function(a, b)
		return V3.new(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
	end
	local rigData = require("./fixtures/boss_rig")
	for _, case in expected.cframe do
		local parts = {}
		for _, j in rigData.joints do
			local size = j.size or { 0.2, 0.2, 0.2 }
			parts[j.part] = { Name = j.part, Size = V3.new(size[1], size[2], size[3]) }
		end
		local moved = {} :: { [string]: any }
		local model = {
			FindFirstChild = function(_self, name)
				return parts[name]
			end,
			GetPivot = function()
				return CF.new(case.origin[1], case.origin[2], case.origin[3])
			end,
		}
		local env = {
			CFrame = CF,
			Vector3 = V3,
			RunService = {},
			BulkMoveMode = false,
			workspace = {
				BulkMoveTo = function(_self, list, cfs, _mode)
					for i, p in list do
						moved[p.Name] = cfs[i]
					end
				end,
			},
		}
		local adapter = RobloxAdapter.new(model, { mode = "cframe", rig = rigData, env = env })
		local player = AnimPlayer.new(adapter :: any)
		local track = player:LoadAnimation(fixtures[case.file], { looped = false })
		check(#track.MissingJoints == 0, "관절을 모두 찾아야 한다")
		track:Play(0, 1, 1, case.time)
		player:Step(0)
		local n = 0
		for name, want in case.parts do
			local got = moved[name]
			check(got ~= nil, `{name} 를 옮기지 않았다`)
			if got then
				n += 1
				local o = case.origin
				local dp = math.max(
					math.abs(got.p[1] - o[1] - want.p[1]),
					math.abs(got.p[2] - o[2] - want.p[2]),
					math.abs(got.p[3] - o[3] - want.p[3])
				)
				local da = Quat.angle(got.q[1], got.q[2], got.q[3], got.q[4], want.q[1], want.q[2], want.q[3], want.q[4])
				check(dp < 2e-4 and da < 1e-5, `t={case.time} {name}: 위치 차 {dp}, 각 차 {da}`)
				local sz = parts[name].Size
				local base = nil
				for _, j in rigData.joints do
					if j.part == name then
						base = j.size or { 0.2, 0.2, 0.2 }
					end
				end
				check(near(sz.X, base[1] * want.s[1], 1e-6) and near(sz.Y, base[2] * want.s[2], 1e-6), `{name} 크기`)
			end
		end
		check(n == #rigData.joints, "모든 파트를 비교해야 한다")
	end
end)

print(`\n{passed}개 통과, {failed}개 실패`)
if failed > 0 then
	process.exit(1)
end
