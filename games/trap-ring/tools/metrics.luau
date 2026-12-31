-- 회색 상자의 지표를 잰다: 로봇만의 판(실제 규칙 코드), 함정마다의 통과·걸림, 첫 판의 첫 60초.
--   bash tools/metrics.sh [판 수] [--write]     --write 면 docs/greybox-metrics.md 에 적는다

local fs = require("@lune/fs")
local process = require("@lune/process")

local Measure = require("../tests/harness/Measure")
local Metrics = require("../tests/harness/Metrics")
local Pilot = require("../tests/harness/Pilot")
local Sim = require("../tests/harness/Sim")

local games, write = 100, false
for _, arg in process.args do
	if arg == "--write" then
		write = true
	elseif tonumber(arg) then
		games = tonumber(arg) :: number
	end
end

local sim = Sim.new({})
local world = sim.engine:createWorld("server", sim.placeBytes)
local function req(name)
	return sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
end
local Config, Traps, Motion, Rng, Track = req("Config"), req("Traps"), req("Motion"), req("Rng"), req("Track")

local out = {}
local function line(format, ...)
	table.insert(out, if select("#", ...) > 0 then string.format(format, ...) else format)
end
local function pct(value)
	return string.format("%.0f%%", value * 100)
end

-- 1. 로봇만의 판
local runs = {}
for ride = 0, 2 do
	runs[ride] = Metrics.run(req, games, ride)
end
local mixed = Metrics.run(req, games, nil)

line("## 항아리와 점수 (로봇만의 판 %d번씩)", games)
line("")
line(
	'고수/보통/최약(실력 0.4 / 1.0 / 2.0) 순서. "모의"는 `docs/ring-sim.txt` 의 첫 묶음, "모의(한 바퀴를 맞춤)"은 같은 `ring_sim.py` 를 한 칸 3.45초(한 바퀴 34.5초)로 다시 돌린 것이다.'
)
line("")
line("| | 항아리 평균 | 씨앗만 | 8점 이상 | 깖 | 거둠 | 자폭 | 걸렸다 | 떨어짐 |")
line("|---|---|---|---|---|---|---|---|---|")
local SIM = {
	[0] = {
		"| 모의 | 4.0 | 35% | 7% | 4.1/3.8/3.5 | 3.7/3.0/1.9 | 0.4/0.8/1.5 | 4.0/3.8/3.5 | 2.2/5.2/9.1 |",
		"| 모의(한 바퀴를 맞춤) | 4.0 | 35% | 7% | 3.5/3.3/3.0 | 3.2/2.6/1.7 | 0.3/0.7/1.3 | 3.6/3.3/3.0 | 1.9/4.4/8.0 |",
	},
	[1] = {
		"| 모의 | 8.6 | 7% | 66% | 2.1/2.1/2.0 | 1.8/1.3/0.6 | 0.4/0.8/1.3 | 7.6/6.8/5.7 | 3.5/7.9/13.8 |",
		"| 모의(한 바퀴를 맞춤) | 7.4 | 15% | 51% | 2.1/2.1/1.8 | 1.8/1.4/0.6 | 0.3/0.7/1.2 | 6.2/5.4/4.8 | 2.8/6.4/11.5 |",
	},
	[2] = {
		"| 모의 | 13.4 | 11% | 70% | 1.9/1.5/1.1 | 1.6/0.8/0.1 | 0.3/0.7/0.9 | 8.6/8.5/8.2 | 4.5/9.7/14.7 |",
		"| 모의(한 바퀴를 맞춤) | 15.8 | 4% | 89% | 1.4/1.1/1.0 | 1.1/0.4/0.1 | 0.3/0.6/0.9 | 8.1/7.8/7.0 | 3.9/8.9/13.7 |",
	},
}
local function row(name, r)
	line(
		"| %s | **%.1f** | %s | %s | %s | %s | %s | %s | %s |",
		name,
		r.potMean,
		pct(r.seedOnly),
		pct(r.big),
		Metrics.triple(r, "lays"),
		Metrics.triple(r, "collects"),
		Metrics.triple(r, "booms"),
		Metrics.triple(r, "hits"),
		Metrics.triple(r, "falls")
	)
end
for index, name in { "모두 바로 건넘", "모두 한 번 참음", "모두 두 번 참음" } do
	local ride = index - 1
	line("| **%s** | | | | | | | | |", name)
	row("실제 규칙 코드", runs[ride])
	for _, text in SIM[ride] do
		table.insert(out, text)
	end
end
line("| **로봇마다 성격대로(게임에 나오는 로봇)** | | | | | | | | |")
row("실제 규칙 코드", mixed)
line("")

line("## 보상의 빈도")
line("")
line(
	"| | 분당 보상(칸 동전까지) | 가장 긴 빈틈(평균) | 가장 긴 빈틈(최악) | 분당 순간(동전 빼고) | 순간의 가장 긴 빈틈(평균) |"
)
line("|---|---|---|---|---|---|")
for _, item in { { "바로 건넘", runs[0] }, { "한 번 참음", runs[1] }, { "두 번 참음", runs[2] }, { "성격대로", mixed } } do
	local r = item[2]
	line(
		"| %s | %s | %s초 | %.1f초 | %s | %s초 |",
		item[1],
		Metrics.triple(r, "perMin"),
		Metrics.triple(r, "gap"),
		r.maxGap,
		Metrics.triple(r, "moments"),
		Metrics.triple(r, "dull", "%.0f")
	)
end
line("")
line('"순간"은 내 함정에 남이 걸림, 남의 함정을 피함, 거둠, 자폭이다. 칸 동전(3초마다 0.25점)은 뺐다.')
line("")

-- 2. 참을지 말지가 고민인가
line("## 한 사람만 다르게 하면 (남은 모두 한 번 참음, 점수 평균, %d판씩)", games * 2)
line("")
line("| | 바로 | 한 번 | 두 번 | 모의(바로/한 번/두 번) |")
line("|---|---|---|---|---|")
for _, item in
	{
		{ "잘 뛰는 사람", 0.4, "26.6 / 28.7 / 29.9" },
		{ "보통 사람", 1.0, "23.0 / 23.3 / 22.5" },
		{ "가장 못 뛰는 사람", 2.0, "18.3 / 16.3 / 16.2" },
	}
do
	local cells = {}
	for ride = 0, 2 do
		local r = Metrics.run(req, games * 2, nil, function(seat)
			return if seat.skill == item[2] then ride else 1
		end)
		table.insert(cells, string.format("%.1f", r.bySkill[string.format("%.1f", item[2])].score))
	end
	line("| %s | %s | %s |", item[1], table.concat(cells, " | "), item[3])
end
line("")
line("보통 실력의 자리는 셋이고 셋이 함께 바꾼다(모의는 한 자리만 바꿨다).")
line("")

-- 3. 함정
line("## 함정마다 (시작 시각 150개씩)")
line("")
line(
	"| 함정 | 단계 | 길이 있음 | 가장 긴 기다림 | 눈 감고 똑바로 걸림 | 박자 ±0.1초 틀림 | 박자 ±0.2초 틀림 | 뛰는 횟수 |"
)
line("|---|---|---|---|---|---|---|---|")
for _, kind in Config.KINDS do
	for level = 0, 2 do
		local r = Measure.trap(Traps, Motion, Rng, kind, level, 150)
		line(
			"| %s | %d | %d/%d | %.2f초 | %s | %s | %s | %.1f |",
			Config.KIND_NAMES[kind],
			level,
			r.solved,
			r.n,
			math.max(0, r.maxWait),
			pct(r.blind),
			pct(r.noisy1),
			pct(r.noisy2),
			r.jumps
		)
	end
end
line("")
line(
	'길 찾기는 걷기 16, 뛰는 높이 7.2, 중력 196.2 의 운동 모델이다. "기다림"은 쉬지 않고 달렸을 때보다 늦은 시간이다.'
)
line(
	'"박자"는 가장 여유 있는 길에서 뛰는 때를 그만큼 아무렇게나 흔들었을 때 걸린 비율이다. 사람의 실수를 흉내 낸 것이지 사람이 아니다.'
)
line("")
line("예고 시간:")
line("")
line("| 함정 | 무엇이 예고인가 | 단계 0 / 1 / 2 |")
line("|---|---|---|")
local B, H = Traps.BAR, Traps.HAMMER
line(
	"| 도는 막대 | 늘 보인다. 막대가 4분의 1바퀴(옆에서 내 앞까지) 도는 시간 | %.2f / %.2f / %.2f초 |",
	B.period[1] / 4,
	B.period[2] / 4,
	B.period[3] / 4
)
local function shortest(list)
	return math.min(table.unpack(list))
end
line(
	'| 흔들 망치 | 가장 높은 곳에서 "휙" 소리. 거기서 길 가운데까지 | %.2f / %.2f / %.2f초 |',
	shortest(H.period[1]) / 4,
	shortest(H.period[2]) / 4,
	shortest(H.period[3]) / 4
)
line(
	"| 깜박 다리 | 꺼지기 전 색이 바뀌고 깜박인다 | %.1f / %.1f / %.1f초 |",
	Traps.BRIDGE.warn,
	Traps.BRIDGE.warn,
	Traps.BRIDGE.warn
)
line("| 징검돌 | 움직이지 않는다. 돌이 그대로 보인다 | — |")
line("| 새로 솟는 함정 | 솟는 동안 해가 없다 | %.1f초 |", Config.RISE)
line("")

-- 4. 첫 판(서버와 화면을 함께, 흉내 엔진)
local lays, hits, faces, faceSum, faceCount = {}, {}, {}, 0, 0
for round = 1, 10 do
	local s = Sim.new({})
	s.dt = 1 / 20
	s.sched.now = round * 4.7
	s:startServer()
	local c = s:addClient({})
	Pilot.new(s, c, { policy = "safe", ride = 1, door = round % 3 + 1 })
	local first = {}
	c:require("ReplicatedStorage.Client.ClientState").listen(function(e)
		local st = c:state()
		local at = s.sched.now + 1000 - st.t0
		if e.e == "lay" and e.seat == st.you then
			first.lay = first.lay or at
		elseif e.e == "hit" and e.owner == st.you then
			first.hit = first.hit or at
		elseif e.e == "collect" and e.seat == st.you then
			first.face = first.face or at
		end
	end)
	s:run(152)
	local st = c:state()
	table.insert(lays, first.lay or 999)
	table.insert(hits, first.hit or 999)
	table.insert(faces, first.face or 999)
	faceSum += st.stats.faceSum
	faceCount += st.stats.faceCount
	assert(#s:errors() == 0, s:errors()[1])
end
local function span(list)
	table.sort(list)
	return string.format("%.1f ~ %.1f초(가운데 %.1f초)", list[1], list[#list], (list[5] + list[6]) / 2)
end
line("## 처음 온 사람의 첫 판 (흉내 엔진 위 서버+화면, 10판)")
line("")
line("늘 안전하게 건너는 조종사가 한 번씩 참으며 달렸다.")
line("")
line("| | 잰 값 | 설계 |")
line("|---|---|---|")
line("| 내 함정이 솟기 시작 | %s | 약 6초 |", span(lays))
line("| 첫 걸렸다 | %s | 8~18초 |", span(hits))
line("| 첫 내 함정(거둠) | %s | 약 20초 |", span(faces))
line("| 내 함정 앞에 섰을 때의 항아리(평균, 옆길로 간 때 포함) | %.1f점 | — |", faceSum / math.max(1, faceCount))
line("")

local all = 0
for _, r in { runs[0], runs[1], runs[2], mixed } do
	all += r.noSafe
end
line(
	"그 밖: 한 바퀴 %.1f초. 로봇이 길을 못 찾은 횟수 %d. 떨어지기로 했는데 떨어질 박자가 없어 건너 버린 비율 %.1f%%(한 번 참음). 달리는 도중 함정이 바뀌어 길을 다시 계산한 횟수 한 판에 %.1f번.",
	Track.LAP_TIME,
	all,
	runs[1].noFall / runs[1].planned * 100,
	mixed.replanned / games
)

local body = table.concat(out, "\n")
print(body)
if write then
	local path = "docs/greybox-metrics.md"
	local mark = "<!-- 여기부터 도구가 쓴다 -->"
	local head = if fs.isFile(path) then string.split(fs.readFile(path), mark)[1] else "# 회색 상자 지표\n\n"
	fs.writeFile(path, head .. mark .. "\n\n" .. body .. "\n")
end
