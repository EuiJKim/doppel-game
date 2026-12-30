--!strict
-- 구운 애니메이션 자료("doppel-anim" v1)를 읽어 시각 t 의 관절 값을 구한다. 엔진을 쓰지 않는다.
-- 식은 asset-studio/anim/bake.py 의 evaluate 와 같다(교차 시험으로 확인).

local Easing = if script then require(script.Parent.Easing) else require("./Easing")
local Quat = if script then require(script.Parent.Quat) else require("./Quat")

local ClipEval = {}

export type Channel = {
	count: number, -- 키 수
	width: number, -- 값 하나의 숫자 개수(회전 4, 위치·크기 3)
	t: { number }?, -- 키의 프레임 번호(없으면 0, 1, 2 …)
	e: { number }?, -- 구간 이징 번호(0부터. 없으면 선형)
	v: { number }, -- 풀어 놓은 값
}

export type Track = { joint: string, part: string, rot: Channel?, pos: Channel?, size: Channel? }

export type Marker = { t: number, name: string, value: string }

export type Clip = {
	name: string,
	rig: string,
	fps: number,
	frames: number,
	length: number,
	loop: boolean,
	additive: boolean,
	priority: number,
	holdLast: boolean,
	hipHeight: number,
	speed: number?,
	tracks: { Track },
	markers: { Marker },
	phases: { { name: string, t0: number, t1: number } },
}

ClipEval.Priority = { Core = 0, Idle = 1, Movement = 2, Action = 3, Override = 4 }

local function decode(raw: any, width: number, scale: number, isRot: boolean): Channel
	local src = raw.v
	local v = table.create(#src)
	for i, x in src do
		v[i] = x / scale
	end
	local count = #src // width
	if isRot then
		for k = 0, count - 1 do
			local o = k * 4
			v[o + 1], v[o + 2], v[o + 3], v[o + 4] = Quat.normalize(v[o + 1], v[o + 2], v[o + 3], v[o + 4])
		end
	end
	return { count = count, width = width, t = raw.t, e = raw.e, v = v }
end

-- 자료 모듈을 재생하기 좋은 꼴로 푼다(정수 → 실수, 회전 정규화). 한 번만 하면 된다.
function ClipEval.prepare(data: any): Clip
	if type(data) ~= "table" or data.format ~= "doppel-anim" then
		error("doppel-anim 형식의 자료가 아니다")
	end
	if data.version ~= 1 then
		error(`지원하지 않는 자료 판: {data.version}`)
	end
	local tracks = {}
	for i, tr in data.tracks do
		tracks[i] = {
			joint = tr.joint,
			part = tr.part or tr.joint,
			rot = if tr.rot then decode(tr.rot, 4, data.rotScale, true) else nil,
			pos = if tr.pos then decode(tr.pos, 3, data.posScale, false) else nil,
			size = if tr.size then decode(tr.size, 3, data.sizeScale, false) else nil,
		}
	end
	local priority = data.priority
	if type(priority) == "string" then
		priority = ClipEval.Priority[priority] or 3
	end
	return {
		name = data.name or "",
		rig = data.rig or "",
		fps = data.fps,
		frames = data.frames,
		length = data.length,
		loop = data.loop == true,
		additive = data.additive == true,
		priority = priority or 3,
		holdLast = data.holdLast == true,
		hipHeight = data.hipHeight or 0,
		speed = data.speed,
		tracks = tracks,
		markers = data.markers or {},
		phases = data.phases or {},
	}
end

-- 시각 t(초) → 프레임 위치(실수). 반복이면 감고, 아니면 끝에서 멈춘다.
function ClipEval.frameAt(clip: Clip, t: number): number
	local length = clip.length
	if clip.loop and length > 0 then
		t = t % length
	end
	return math.clamp(t, 0, length) * clip.fps
end

-- 채널에서 프레임 위치 f 를 낀 두 키의 자리(0부터)와 그 사이 비율 u 를 찾는다.
local function locate(ch: Channel, f: number): (number, number)
	local count = ch.count
	local t = ch.t
	local i, u
	if not t then
		f = math.clamp(f, 0, count - 1)
		i = math.min(math.floor(f), count - 2)
		u = f - i
	else
		if f <= t[1] then
			return 0, 0
		elseif f >= t[count] then
			return count - 2, 1
		end
		local lo, hi = 1, count
		while hi - lo > 1 do
			local mid = (lo + hi) // 2
			if t[mid] <= f then
				lo = mid
			else
				hi = mid
			end
		end
		i = lo - 1
		u = (f - t[lo]) / (t[lo + 1] - t[lo])
	end
	local e = ch.e
	if e and u >= 0 and u <= 1 then
		u = Easing.byId[e[i + 1] + 1](u)
	end
	return i, u
end

-- 회전 채널 → x, y, z, w
function ClipEval.sampleRot(ch: Channel, f: number): (number, number, number, number)
	local v = ch.v
	if ch.count == 1 then
		return v[1], v[2], v[3], v[4]
	end
	local i, u = locate(ch, f)
	local a = i * 4
	return Quat.slerp(v[a + 1], v[a + 2], v[a + 3], v[a + 4], v[a + 5], v[a + 6], v[a + 7], v[a + 8], u)
end

-- 위치·크기 채널 → x, y, z
function ClipEval.sampleVec(ch: Channel, f: number): (number, number, number)
	local v = ch.v
	if ch.count == 1 then
		return v[1], v[2], v[3]
	end
	local i, u = locate(ch, f)
	local a = i * 3
	return v[a + 1] + (v[a + 4] - v[a + 1]) * u, v[a + 2] + (v[a + 5] - v[a + 2]) * u, v[a + 3] + (v[a + 6] - v[a + 3]) * u
end

-- 시험·디버그용: 시각 t 의 모든 관절 값을 표로 돌려준다. { [관절] = { rot = {x,y,z,w}?, pos = {x,y,z}?, size = {x,y,z}? } }
function ClipEval.evaluate(clip: Clip, t: number): { [string]: any }
	local f = ClipEval.frameAt(clip, t)
	local out = {}
	for _, tr in clip.tracks do
		local o = {}
		if tr.rot then
			o.rot = { ClipEval.sampleRot(tr.rot, f) }
		end
		if tr.pos then
			o.pos = { ClipEval.sampleVec(tr.pos, f) }
		end
		if tr.size then
			o.size = { ClipEval.sampleVec(tr.size, f) }
		end
		out[tr.joint] = o
	end
	return out
end

return ClipEval
