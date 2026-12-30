--!strict
-- 마왕의 대사. 웹 게임(game/td/director.js)의 말투를 이어받았다.
-- 약속: 여기 적힌 글에는 숫자를 직접 쓰지 않는다. 수는 {n} 같은 자리에만 들어가고,
-- 들어간 수는 선언의 facts 에 함께 적혀 시험이 판의 실제 값과 견준다.

local Lines = {}

-- 읽기: 가장 투자가 많은 탑과 그 개수. {tower} = 탑 이름, {n} = 개수(우리말 수), {be} = "이라"/"라"
Lines.READ = {
	arrow = { "{tower}이 {n}{be}…", "{tower} {n}에 기대는군.", "{tower}, {n}. 세어 봤다." },
	cannon = { "{tower}가 {n}{be}…", "{tower} {n}. 넓게 때리는 걸 좋아하는군.", "{tower}의 범위는 봤다. {n}{be}." },
	magic = { "{tower}이 {n}{be}…", "느리게 만드는 {tower}이 {n}.", "{tower} {n}. 얼음은 봤다." },
	sniper = { "{tower}이 {n}{be}…", "큰 한 방을 믿는군. {tower} {n}.", "{tower} {n}. 정밀 사격이라." },
} :: { [string]: { string } }

-- 미로를 읽었을 때. {len} = 길의 걸음 수(숫자), {walls} = 벽의 수(우리말 수)
Lines.MAZE = {
	"벽을 {walls}이나 세워 길을 {len}칸으로 늘렸군.",
	"길이 {len}칸이라… 벽 {walls}, 다 세어 봤다.",
	"{len}칸짜리 미로. 벽은 {walls}.",
}

-- 실행: 무엇을 보내는가. {unit} = 유닛 이름. 유닛마다 따로 쓴다.
Lines.SEND = {
	armor = { "철갑병으로 밟아 주마.", "잔화살은 철갑병이 먹는다.", "철갑병을 뚫을 수 있나 보자." },
	runner = {
		"질주병은 포탄보다 빠르다.",
		"질주병을 하나씩 흩어 보내지.",
		"뭉쳐 줄 까닭이 없지. 질주병이 간다.",
	},
	shield = {
		"방패병에게 그런 건 통하지 않는다.",
		"방패병을 앞세우지.",
		"얼지 않는 것들이 있지. 방패병이다.",
	},
	grunt = {
		"잡졸을 무리로 풀어 주지. 한 발에 하나씩 잡아 보든가.",
		"작은 것이 잔뜩이면 어쩔 텐가. 잡졸이 간다.",
		"잡졸로 낭비하게 만들어 주지.",
	},
	breaker = {
		"파괴병이 벽을 길로 만든다.",
		"돌아갈 생각 없다. 파괴병이 뚫는다.",
		"파괴병에게 벽은 문이다.",
	},
} :: { [string]: { string } }

Lines.SWITCH = { "같은 수는 두 번 안 쓴다.", "이번엔 각도를 바꾸지.", "다음 장은 넘겨야지." }
Lines.DOUBLE = { "{unit} 통했지. 그래서 더 간다.", "{unit} 먹혔군. 또 간다." } -- {unit} 뒤에 이/가 가 붙어 들어온다
Lines.SCOUT = {
	"네 배치는 다 봤다. 오늘은 정찰이다. 잡졸이 간다.",
	"첫 수부터 패를 깔 수는 없지. 잡졸부터다.",
	"기억해 두지. 지금은 몸풀기다. 잡졸이 간다.",
}
Lines.EMPTY = { "탑이 없군. …잡졸만 보내지. 다음엔 봐주지 않는다.", "빈 판이라. 잡졸이면 충분하겠지." }
Lines.SPREAD = { "흩어져서 간다." }
Lines.RUSH = { "한꺼번에 간다." }
Lines.ANGRY = { "…다 잡았군.", "쳇. 지난번 건 잊어라." } -- 지난 습격의 주력이 하나도 못 뚫었을 때 앞에 붙는다

-- 마지막 습격. 우두머리마다 따로 쓴다. {escort} = 호위 유닛 이름(이/가 붙음)
Lines.BOSS = {
	lieutenant = {
		"여기까지 막았군. 부관을 보낸다. 다음엔 내가 간다.",
		"제법이군. 부관이 간다. 나는 뒤에서 보지.",
	},
	king = { "여기까지 막았군. …인정하지. 마지막은 내가, 마왕이 직접 간다." },
} :: { [string]: { string } }
Lines.BOSS_ESCORT_LEAKED = { "{escort} 앞장선다. 네게 통했던 놈이다." }
Lines.BOSS_ESCORT = { "{escort} 앞장선다." }

-- 사람 수. {n} = 사람 수(우리말 수)
Lines.PARTY = { "{n}이 덤비는군. 그만큼 더 데려왔다.", "{n}이라. 머릿수만큼 불러 주지." }

-- 회귀 기억. {name} = 표시 이름, {runs} = 이번이 몇 번째 판인가, {total}/{n} = 판 수(숫자), {tower} = 탑 이름(으로/로 붙음)
Lines.RETURN = { "{name}, 회귀 {runs}번째다." }
Lines.OPENER = { "넌 {total}판 중 {n}판을 {tower} 시작했지. 이번에도 그럴 건가?" }
Lines.FAVORITE = { "넌 {total}판 중 {n}판을 {tower} 버텼지. 버릇이다." }
Lines.NO_HABIT = { "이번 생의 너는 어떤 배치인지 보자." }
Lines.FIRST_MEET = { "처음 보는 얼굴이군." }
-- 회귀의 씨앗: 처음 하는 사람의 둘째 습격에 붙는다. {name}, {tower} = 그 사람이 처음 지은 탑 이름(이었다/였다 붙음)
Lines.SEED = { "{name}, 네 첫 수는 {tower}. 기억해 두지." }

function Lines.fill(template: string, values: { [string]: string }): string
	return (string.gsub(template, "{(%w+)}", function(key)
		return values[key] or ("{" .. key .. "}")
	end))
end

return Lines
