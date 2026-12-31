-- 시험용 조종사: 사람 대신 캐릭터를 움직인다. 흉내 엔진에는 물리가 없으므로, 걷기 16 · 뛰는 높이 7.2 의
-- 운동 모델(Motion)로 자리를 계산해 캐릭터의 CFrame 을 직접 옮긴다. 맞았는지는 게임의 화면 코드(Runner)가 판정한다.
local Sim = require("./Sim")
local R = Sim.R

local Pilot = {}
Pilot.__index = Pilot

-- options:
--   policy: "safe"(길을 찾아 건넌다) | "blind"(뛰지 않고 달린다)
--   ride: 내 함정 앞에서 옆길을 타는 횟수(기본 0)
--   door: 고르는 문(1..3, 기본 2)
--   decide: function(trap, own) -> "safe" | "blind" | "ride" | nil (정책을 칸마다 바꾼다)
function Pilot.new(sim, client, options)
	local self = setmetatable({}, Pilot)
	self.sim = sim
	self.client = client
	self.options = options or {}
	local function req(name)
		return client:require("ReplicatedStorage.Shared." .. name)
	end
	self.Config, self.Track, self.Motion, self.Rules = req("Config"), req("Track"), req("Motion"), req("Rules")
	self.Runner = client:require("ReplicatedStorage.Client.Runner")
	self.State = client:require("ReplicatedStorage.Client.ClientState")
	self.serial = -1
	self.cell = nil
	self.x = 0
	self.z = 0
	self.plan = nil
	self.active = true
	self.stats = { cells = 0, expectedHits = 0, missedHits = 0, surpriseHits = 0, voids = 0, flings = 0, rides = 0, clears = 0 }
	self.Runner.listen(function(what, info)
		if what == "fling" then
			self.stats.flings += 1
			local plan = self.plan
			if info.cause == "hit" and not (plan and plan.expectHit) then
				self.stats.surpriseHits += 1
			end
			if plan then
				plan.flung = true
			end
		elseif what == "ride" then
			self.stats.rides += 1
		elseif what == "clear" then
			self.stats.clears += 1
		end
	end)
	table.insert(sim.engine.preFrame, function()
		if self.active and client.world.connected then
			self:step()
		end
	end)
	return self
end

function Pilot:now()
	return 1000 + self.sim.sched.now
end

function Pilot:place(y)
	local Config, Track = self.Config, self.Track
	local wx, wz, heading = Track.along(self.cell, self.x, self.z)
	local root = self.client:root()
	root.CFrame = R.CFrame.new(wx, Config.TOP_Y + 3 + y, wz) * R.CFrame.Angles(0, -heading - math.pi / 2, 0)
end

function Pilot:enter(cell, t0)
	local Config, Motion, Rules = self.Config, self.Motion, self.Rules
	local state = self.State.get()
	local me = self.State.me()
	self.stats.cells += 1
	local trap = state.traps[cell]
	local plan = { t0 = t0, text = "", side = false, z0 = self.z, z = 0 }
	plan.motion = trap and trap.motion
	if trap and not Rules.immuneAt(trap.motion.born, t0) then
		local own = trap.owner == me.id
		local choice = self.options.decide and self.options.decide(trap, own)
		if not choice then
			if own and trap.rides < (self.options.ride or 0) and Rules.rideOpen(trap.rides, me.noRide, state.endT - t0) then
				choice = "ride"
			else
				choice = self.options.policy or "safe"
			end
		end
		if choice == "ride" then
			plan.side = true
		else
			plan.z = if trap.motion.kind == "bar" or trap.motion.kind == "hammer" then 3.2 else 0.4
			if choice == "safe" then
				plan.text = Motion.solve(trap.motion, t0, plan.z, 160, 0.4) or Motion.solve(trap.motion, t0, plan.z, 160, 0) or ""
			end
			local trace = Motion.trace(trap.motion, t0, plan.text, plan.z)
			if trace.fell then
				plan.fallAt = t0 + trace.tick * Motion.DT
				plan.cause = trace.cause
				plan.expectHit = trace.cause == "hit"
				if plan.expectHit then
					self.stats.expectedHits += 1
				else
					self.stats.voids += 1
				end
			end
		end
	end
	plan.path = Motion.path(plan.text, #plan.text + 160)
	self.plan = plan
	local _ = Config
end

local function smooth(a)
	a = math.clamp(a, 0, 1)
	return a * a * (3 - 2 * a)
end

function Pilot:step()
	local Config, Track, Motion = self.Config, self.Track, self.Motion
	local state = self.State.get()
	local me = self.State.me()
	local now = self:now()
	local dt = self.sim.dt
	if state.phase ~= "run" or not me or not self.client.character then
		self.cell = nil
		return
	end
	if state.matchSerial ~= self.serial then
		-- 새 판: 내 문 앞 들어오는 길에서 시작한다.
		self.serial = state.matchSerial
		self.cell = me.gate
		self.x = -Config.RUNWAY + 6
		self.z = ((self.options.door or 2) - 2) * Config.DOOR_W
		self.plan = nil
		self:place(0)
		return
	end
	local root = self.client:root()
	if self.Runner.mode() ~= "run" then
		self.resync = true
		return
	end
	if root.Anchored then
		return -- 짧은 멈춤
	end
	if self.cell == nil then
		return
	end
	if self.resync then
		-- 떨어졌다가 발판에 다시 섰다.
		self.resync = false
		local plan = self.plan
		if plan and plan.expectHit and not plan.flung then
			self.stats.missedHits += 1
		end
		self.cell = self.Runner.cell() or me.gate
		self.x = Config.CELL_LEN - Config.PAD / 2
		self.z = 0
		self.plan = nil
	end

	local plan = self.plan
	local y = 0
	if plan then
		local since = now - plan.t0
		if plan.fallAt and plan.cause == "void" and now >= plan.fallAt then
			-- 바닥이 없는 곳에 섰다: 아래로 떨어진다(게임 쪽이 알아채고 붙잡는다).
			y = -45 * (now - plan.fallAt) - 1
			self.x, _ = Motion.sample(plan.path, plan.fallAt - plan.t0)
		else
			self.x, y = Motion.sample(plan.path, since)
			if plan.fallAt and plan.expectHit and now > plan.fallAt + 0.25 and not plan.flung and not plan.counted then
				plan.counted = true
				-- 그 사이에 주인이 거뒀거나 단계를 올렸으면 안 맞는 것이 맞다
				local trap = state.traps[self.cell]
				if trap and trap.motion == plan.motion then
					self.stats.missedHits += 1
				end
			end
		end
		self.z = plan.z0 + (plan.z - plan.z0) * smooth(self.x / 5)
		if plan.side then
			self.z += (Config.SIDE_Z - plan.z) * (smooth(self.x / Config.SIDE_RAMP) - smooth(
				(self.x - Config.CELL_LEN + Config.SIDE_RAMP) / Config.SIDE_RAMP
			))
		end
	else
		self.x += Config.WALK * dt
	end
	local length = Config.CELL_LEN
	if self.cell % Config.SIDE_CELLS == Config.SIDE_CELLS - 1 then
		length += Track.TURN_LEN
	end
	if self.x >= length then
		local over = self.x - length
		self.cell = Track.nextCell(self.cell)
		self.x = over
		self:enter(self.cell, now - over / Config.WALK)
	elseif not plan and self.x >= 0 and self.x - Config.WALK * dt < 0 then
		-- 들어오는 길에서 문을 지났다.
		self:enter(self.cell, now - self.x / Config.WALK)
	end
	self:place(y)
end

return Pilot
