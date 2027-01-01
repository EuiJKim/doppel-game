--!strict
-- 오늘의 일: 하루 셋(짧은 것 둘, 조금 긴 것 하나).
-- 놓쳐도 벌이 없고, 이어서 온 날을 세지 않는다. 못 한 카드는 사흘치까지 기다린다. 남은 시간을 보이거나 재촉하지 않는다.
-- 날짜는 늘 서버 시각으로 잰다(한국 시각 자정에 바뀐다).

local Types = require(script.Parent:WaitForChild("Types"))

local Daily = {}

Daily.KEEP = 3 -- 쌓이는 카드 수
Daily.COLORS = 28 -- 불꽃 색이 한 바퀴 도는 날 수
Daily.EASY_FROM = 7 -- 이만큼 카드를 받은 뒤(둘째 주)부터 긴 일이 가벼워진다
Daily.EASY = 2 / 3
Daily.OFF = -1 -- 불꽃을 꺼 둔 것
local SHIFT = 9 * 3600
local DAY = 86400
local BROKEN = 30 -- 적힌 날이 이보다 앞서 있으면 시계가 뒤로 간 것이 아니라 망가진 값으로 본다
local MAX_DAY = 1e7 -- 이보다 큰 날짜는 망가진 값이다

-- 일의 종류. 저장에는 번호를 적으므로 차례를 바꾸지 않는다.
export type JobDef = { id: string, text: string, need: number, long: boolean, place: string? }
Daily.Jobs = {
	{ id = "train", text = "황금 기차 %d대", need = 2, long = false, place = "wagon" },
	{ id = "rock", text = "수정 덩어리 %d개", need = 2, long = false, place = "rock" },
	{ id = "wagon", text = "마차 %d대", need = 10, long = false, place = "wagon" },
	{ id = "finale", text = "폭풍 끝의 큰 한 방 %d번", need = 3, long = false },
	{ id = "boss", text = "보스 %d마리", need = 15, long = false },
	{ id = "golden", text = "황금 보스 %d마리", need = 3, long = true },
	{ id = "gate", text = "성문 %d개", need = 5, long = true },
	{ id = "arrow", text = "새 화살 %d개", need = 5, long = true },
	{ id = "boss", text = "보스 %d마리", need = 50, long = true },
	-- 거인은 시각에 묶이므로 보스로도 채울 수 있다. 거인을 한 번 도우면 한꺼번에 찬다.
	{ id = "giant", text = "거인 돕기, 또는 보스 %d마리", need = 50, long = true },
} :: { JobDef }

local HUES = { "빨강", "주황", "노랑", "초록", "하늘", "파랑", "보라" }
local TONES = { "", "연한 ", "짙은 ", "금빛 " }

-- 이번에 끝난 일 하나. all 이면 그 카드의 셋을 다 했다.
export type Done = { text: string, all: boolean, color: number }

function Daily.new(): Types.Daily
	return { day = 0, count = 0, cards = {}, colors = 0, flame = 0 }
end

local function int(value: any, min: number, max: number, fallback: number): number
	if type(value) ~= "number" or value ~= value then
		return fallback
	end
	return math.clamp(math.floor(value), min, max)
end

function Daily.clean(raw: any): Types.Daily
	local daily = Daily.new()
	if type(raw) ~= "table" then
		return daily
	end
	daily.day = int(raw.day, 0, MAX_DAY, 0)
	daily.count = int(raw.count, 0, MAX_DAY, 0)
	daily.colors = int(raw.colors, 0, 2 ^ Daily.COLORS - 1, 0)
	daily.flame = int(raw.flame, Daily.OFF, Daily.COLORS, 0)
	if type(raw.cards) ~= "table" then
		return daily
	end
	for i = 1, Daily.KEEP do
		local from = raw.cards[i]
		if type(from) ~= "table" or type(from.jobs) ~= "table" then
			continue
		end
		local jobs: { Types.DailyJob } = {}
		for j = 1, 3 do
			local job = from.jobs[j]
			local kind = if type(job) == "table" then int(job.kind, 0, #Daily.Jobs, 0) else 0
			if kind > 0 then
				local need = int(job.need, 1, Daily.Jobs[kind].need, Daily.Jobs[kind].need)
				table.insert(jobs, { kind = kind, need = need, have = int(job.have, 0, need, 0) })
			end
		end
		if #jobs == 3 then
			table.insert(daily.cards, { day = int(from.day, 0, MAX_DAY, 0), jobs = jobs })
		end
	end
	return daily
end

function Daily.copy(daily: Types.Daily): Types.Daily
	local cards: { Types.DailyCard } = {}
	for i, card in daily.cards do
		local jobs: { Types.DailyJob } = {}
		for j, job in card.jobs do
			jobs[j] = table.clone(job)
		end
		cards[i] = { day = card.day, jobs = jobs }
	end
	return { day = daily.day, count = daily.count, cards = cards, colors = daily.colors, flame = daily.flame }
end

-- 서버 시각이 며칠째인가.
function Daily.dayOf(now: number): number
	return (now + SHIFT) // DAY
end

-- 그날의 불꽃 색(1~28).
function Daily.colorOf(day: number): number
	return day % Daily.COLORS + 1
end

function Daily.colorName(color: number): string
	return TONES[(color - 1) // #HUES + 1] .. HUES[(color - 1) % #HUES + 1]
end

function Daily.finished(card: Types.DailyCard): boolean
	for _, job in card.jobs do
		if job.have < job.need then
			return false
		end
	end
	return true
end

function Daily.text(job: Types.DailyJob): string
	return string.format(Daily.Jobs[job.kind].text, job.need)
end

-- 날짜에서 나오는 수. 같은 날이면 같다(다시 접속해도 일이 바뀌지 않는다).
local function pick(day: number, salt: number, count: number): number
	return ((day * 7919 + salt * 104729) % 1009 * 31 + day) % count + 1
end

local function makeCard(day: number, count: number, open: (string) -> boolean): Types.DailyCard
	local short: { number }, long: { number } = {}, {}
	for kind, def in Daily.Jobs do
		if not def.place or open(def.place) then
			table.insert(if def.long then long else short, kind)
		end
	end
	local jobs: { Types.DailyJob } = {}
	local function add(kind: number, scale: number)
		table.insert(jobs, { kind = kind, need = math.ceil(Daily.Jobs[kind].need * scale), have = 0 })
	end
	local first = table.remove(short, pick(day, 1, #short)) :: number
	add(first, 1)
	add(short[pick(day, 2, #short)], 1)
	local big = long[pick(day, 3, #long)]
	local id = Daily.Jobs[big].id
	local a, b = Daily.Jobs[jobs[1].kind].id, Daily.Jobs[jobs[2].kind].id
	if id == a or id == b or (id == "giant" and (a == "boss" or b == "boss")) then
		big = long[big % #long + 1] -- 같은 일이 한 카드에 둘 있지 않게
	end
	add(big, if count > Daily.EASY_FROM then Daily.EASY else 1)
	return { day = day, jobs = jobs }
end

-- 날이 바뀌었으면 다 한 카드를 치우고 새 카드를 놓는다. 바뀐 것이 있으면 true.
-- 시계가 뒤로 가면 아무 일도 하지 않는다. 적힌 날이 터무니없이 앞서 있으면(망가진 값) 오늘로 고친다.
function Daily.turn(profile: Types.Profile, now: number, open: (string) -> boolean): boolean
	local daily = profile.daily
	local today = Daily.dayOf(now)
	if daily.day > today + BROKEN then
		daily.day = today
		return true
	elseif today <= daily.day then
		return false
	end
	local kept: { Types.DailyCard } = {}
	for _, card in daily.cards do
		if not Daily.finished(card) then
			table.insert(kept, card)
		end
	end
	local passed = if daily.day == 0 then 1 else today - daily.day
	for day = today - math.min(passed, Daily.KEEP - #kept) + 1, today do
		daily.count += 1
		table.insert(kept, makeCard(day, daily.count, open))
	end
	daily.cards = kept
	daily.day = today
	return true
end

-- 한 번 쏜 결과가 어떤 일에 얼마나 보태는가.
local function counts(result: Types.ShotResult, loot: Types.Loot?): { [string]: number }
	local out: { [string]: number } = {}
	if result.finale then
		out.finale = 1
	end
	local field = result.field
	if not result.flag then
		return out
	elseif field then
		out[if field.place == "rock" then "rock" else "wagon"] = 1
		if field.train then
			out.train = 1
		end
	elseif loot then
		out.boss = 1
		out.giant = 1
		out.golden = if loot.golden then 1 else 0
		out.arrow = if loot.arrow > 0 then 1 else 0
	else
		out.gate = 1
	end
	return out
end

-- 일 하나에 보탠다. 이번에 끝났으면 done 에 적는다.
local function add(daily: Types.Daily, card: Types.DailyCard, job: Types.DailyJob, amount: number, done: { Done })
	job.have = math.min(job.need, job.have + amount)
	if job.have < job.need then
		return
	end
	local all = Daily.finished(card)
	local color = Daily.colorOf(card.day)
	if all then
		daily.colors = bit32.bor(daily.colors, 2 ^ (color - 1))
		if daily.flame ~= Daily.OFF then
			daily.flame = color
		end
	end
	table.insert(done, { text = Daily.text(job), all = all, color = color })
end

-- 쏜 결과를 일에 더하고, 이번에 끝난 일들을 돌려준다. 같은 일이 여러 카드에 있으면 오래된 카드부터 채운다.
function Daily.note(profile: Types.Profile, result: Types.ShotResult, loot: Types.Loot?): { Done }
	local done: { Done } = {}
	local daily = profile.daily
	if not result.flag and not result.finale then
		return done
	end
	for id, amount in counts(result, loot) do
		for _, card in daily.cards do
			if amount <= 0 then
				break
			end
			for _, job in card.jobs do
				if Daily.Jobs[job.kind].id == id and job.have < job.need then
					amount -= 1
					add(daily, card, job, 1, done)
					break
				end
			end
		end
	end
	return done
end

-- 거인을 도왔다. 가장 오래된 "거인 돕기" 하나가 한꺼번에 찬다.
function Daily.noteGiant(profile: Types.Profile): { Done }
	local done: { Done } = {}
	for _, card in profile.daily.cards do
		for _, job in card.jobs do
			if Daily.Jobs[job.kind].id == "giant" and job.have < job.need then
				add(profile.daily, card, job, job.need, done)
				return done
			end
		end
	end
	return done
end

function Daily.hasColor(daily: Types.Daily, color: number): boolean
	return bit32.btest(daily.colors, 2 ^ (color - 1))
end

-- 큰 한 방에 켤 불꽃 색을 고른다. 0이나 OFF 면 끈다.
function Daily.pickFlame(profile: Types.Profile, color: any): boolean
	if type(color) ~= "number" or color % 1 ~= 0 or color < Daily.OFF or color > Daily.COLORS then
		return false
	end
	if color > 0 and not Daily.hasColor(profile.daily, color) then
		return false
	end
	profile.daily.flame = if color > 0 then color else Daily.OFF
	return true
end

return Daily
