-- 가상 시간 스케줄러. 로블록스의 task 라이브러리와 os.clock 을 흉내 낸다.
-- 실제 시간을 기다리지 않고 시계를 직접 돌리므로, 몇 분짜리 플레이도 순식간에 시험할 수 있다.

local Scheduler = {}
Scheduler.__index = Scheduler

export type Scheduler = typeof(setmetatable({} :: any, Scheduler))

function Scheduler.new()
	local self = setmetatable({}, Scheduler)
	self.now = 0
	self.seq = 0
	self.timers = {} -- { at, seq, thread?, fn?, args }
	self.deferred = {} -- { fn or thread, args }
	self.errors = {} -- 스크립트에서 난 오류(시험이 끝날 때 0개여야 한다)
	self.cancelled = setmetatable({}, { __mode = "k" })
	self.frameHooks = {} -- 프레임마다 부르는 함수들(엔진 쪽에서 등록)
	return self
end

function Scheduler:reportError(thread, err)
	local trace = debug.traceback(thread, tostring(err))
	table.insert(self.errors, trace)
end

function Scheduler:resume(thread, ...)
	if self.cancelled[thread] or coroutine.status(thread) ~= "suspended" then
		return
	end
	local ok, err = coroutine.resume(thread, ...)
	if not ok then
		self:reportError(thread, err)
	end
end

function Scheduler:spawn(fnOrThread, ...)
	local thread = if type(fnOrThread) == "thread" then fnOrThread else coroutine.create(fnOrThread)
	self:resume(thread, ...)
	return thread
end

function Scheduler:defer(fnOrThread, ...)
	local thread = if type(fnOrThread) == "thread" then fnOrThread else coroutine.create(fnOrThread)
	table.insert(self.deferred, { thread = thread, args = table.pack(...) })
	return thread
end

function Scheduler:addTimer(seconds, thread, args)
	self.seq += 1
	table.insert(self.timers, { at = self.now + math.max(0, seconds or 0), seq = self.seq, thread = thread, args = args, start = self.now })
end

function Scheduler:delay(seconds, fnOrThread, ...)
	local thread = if type(fnOrThread) == "thread" then fnOrThread else coroutine.create(fnOrThread)
	self:addTimer(seconds, thread, table.pack(...))
	return thread
end

-- 지금 돌고 있는 코루틴을 멈췄다가 seconds 뒤(빨라도 다음 프레임)에 다시 깨운다.
function Scheduler:wait(seconds)
	local thread = coroutine.running()
	local start = self.now
	self:addTimer(seconds, thread, nil)
	coroutine.yield()
	return self.now - start
end

function Scheduler:cancel(thread)
	self.cancelled[thread] = true
	if coroutine.status(thread) == "suspended" then
		coroutine.close(thread)
	end
end

function Scheduler:flushDeferred()
	local guard = 0
	while #self.deferred > 0 do
		guard += 1
		assert(guard < 10000, "deferred 큐가 끝나지 않는다")
		local batch = self.deferred
		self.deferred = {}
		for _, item in batch do
			self:resume(item.thread, table.unpack(item.args, 1, item.args.n))
		end
	end
end

function Scheduler:runTimers()
	-- 깨울 시간이 된 것들을 시간 순서대로 깨운다. 깨어난 코루틴이 새 타이머를 걸 수 있으므로 먼저 골라낸다.
	local due = {}
	local rest = {}
	for _, timer in self.timers do
		if timer.at <= self.now + 1e-9 then
			table.insert(due, timer)
		else
			table.insert(rest, timer)
		end
	end
	self.timers = rest
	table.sort(due, function(a, b)
		if a.at ~= b.at then
			return a.at < b.at
		end
		return a.seq < b.seq
	end)
	for _, timer in due do
		if timer.args then
			self:resume(timer.thread, table.unpack(timer.args, 1, timer.args.n))
		else
			self:resume(timer.thread)
		end
		self:flushDeferred()
	end
end

-- 한 프레임을 진행한다.
function Scheduler:step(dt)
	self.now += dt
	self:runTimers()
	for _, hook in self.frameHooks do
		hook(dt)
		self:flushDeferred()
	end
end

-- 스크립트에 넘겨 줄 task 라이브러리.
function Scheduler:taskLibrary()
	local sched = self
	return {
		spawn = function(f, ...)
			return sched:spawn(f, ...)
		end,
		defer = function(f, ...)
			return sched:defer(f, ...)
		end,
		delay = function(seconds, f, ...)
			return sched:delay(seconds, f, ...)
		end,
		wait = function(seconds)
			return sched:wait(seconds)
		end,
		cancel = function(thread)
			sched:cancel(thread)
		end,
	}
end

return Scheduler
