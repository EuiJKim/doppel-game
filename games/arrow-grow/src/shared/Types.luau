--!strict
-- 여러 모듈이 같이 쓰는 자료 모양을 한곳에 적는다.

export type ArrowDef = {
	name: string, -- 화면에 보이는 이름
	short: string, -- 순위표처럼 좁은 곳에 쓰는 짧은 이름
	damage: number, -- 강화 0일 때 한 발의 피해
	matName: string, -- 이 화살을 강화할 때 쓰는 재료 이름
	length: number, -- 화살 길이(스터드)
	thickness: number, -- 화살 굵기(스터드)
	forks: number, -- 한 번에 나가는 화살 수. 한 발마다 제 피해를 다 준다
	body: number, -- 큰 몸통의 지름(스터드). 0이면 큰 몸통이 없다
}

export type StageDef = {
	gateName: string,
	bossName: string,
	gateHp: number,
	bossHp: number,
	gold: number, -- 보스 한 마리가 주는 골드
	matMin: number, -- 보스 한 마리가 주는 재료 최소 개수
	matMax: number, -- 보스 한 마리가 주는 재료 최대 개수
	dropChance: number, -- 다음 화살이 나올 확률, 0~1(마지막 성은 안내용, 실제 값은 BossSkins)
	pity: number, -- 이만큼 잡아도 안 나오면 그다음에는 반드시 나온다. 0이면 끈다
	gateCells: number, -- 성문이 나뉘는 조각 수
	armorCells: number, -- 보스 갑옷 조각 수
	-- 아래는 성과 보스의 크기(스터드)
	gateW: number,
	gateH: number,
	bossH: number,
	castleW: number,
	wallH: number,
	towerH: number,
	towerW: number,
}

-- 별 강화 하나. 다음 단계의 값은 base + step * 지금 단계.
export type StarDef = { id: string, name: string, base: number, step: number, perLevel: number }

export type SkinDef = {
	id: string,
	name: string,
	desc: string,
	source: string, -- "free" 기본 지급, "boss" 보스가 떨어뜨림(Config.BossSkins), "pass" 게임패스로 판매
}

-- 꾸미기 한 벌(저장 칸 하나).
export type Look = {
	skin: string, -- 화살 꼬리
	shop: { [string]: string }, -- 상점에서 산 것. 자리 -> 물건
	wear: { [string]: number }, -- 도감의 상
	flame: number, -- 불꽃 색
}

-- 저장되는 진행 자료. 배열은 모두 화살/성 번호(1~10) 순서다.
export type Profile = {
	v: number,
	gold: number,
	mats: { number },
	owned: { boolean },
	enh: { number },
	equipped: number, -- 들고 있는 화살. 10번까지는 가진 것 아무거나, 그 위는 지금 번호(tier)만
	speedLv: number, -- 공격 속도. 환생해도 남는다
	critLv: number,
	stormLv: number, -- 폭풍 길이 강화
	gates: { boolean },
	kills: { number },
	pity: { number },
	skins: { string },
	skin: string,
	seconds: number,
	calm: boolean, -- 번쩍임과 화면 흔들림을 껐는가
	goldenSeen: boolean, -- 황금 보스를 한 번이라도 만났는가(첫 번째는 일찍 나온다)

	-- 10번을 넘는 화살은 지금 번호 하나만 적는다. 위의 배열들은 1~10번뿐이다.
	-- gates[10]은 "10번 자리에 지금 선 성"의 문이다(11번 성을 치고 있으면 11번 성의 문).
	tier: number, -- 10번을 넘긴 사람이 가진 가장 높은 화살. 아직이면 0
	tierEnh: number,
	tierMats: number,
	tierPity: number,
	tierAt: number, -- 그 화살을 얻었을 때, 이번 판에 쏜 시간(초)
	tierGate: number, -- 10번 자리에서 이번 판에 문을 부순 가장 높은 성 번호. 없으면 0
	deepKills: number, -- 11번 이상 성에서 잡은 보스 수
	tailPity: number, -- 화살과 따로 굴리는 꼬리를 못 얻은 횟수. 꼬리처럼 환생해도 남는다

	powerLv: number, -- 화살 힘
	magnetLv: number, -- 골드 자석
	rebirths: number,
	record: number, -- 지난 환생들에서 닿은 가장 높은 화살
	best: number, -- 이제까지 얻은 가장 높은 화살
	stars: number,
	starLv: { [string]: number },
	wear: number, -- 이번 판에 활시위가 닳은 시간(쏘고 있던 초)
	peak: number, -- 이제까지 가장 높았던 1초 피해. 빛의 단계를 정한다
	autoFire: boolean, -- 계속 쏘기를 켜 두었는가
	pace: { number }, -- 지난 판의 빠르기(Pace 모듈의 칸)
	paceNow: { number }, -- 이번 판의 빠르기

	frag: number, -- 황금 기차에서 모은 별 조각. 환생하면 별이 된다
	crystals: number, -- 수정. 아래 세 강화에 쓴다. 모두 환생해도 남는다
	blastLv: number, -- 폭발
	eyeLv: number, -- 재료 눈썰미
	finaleLv: number, -- 큰 한 방
	load: { wagon: number, rock: number }, -- 쌓인 짐(소수). 조각을 뗀 만큼 줄어든다
	loadAt: number, -- 짐을 마지막으로 센 서버 시각
	codex: Codex,
	daily: Daily,
	giant: GiantRecord,
	shop: { [string]: string }, -- 상점에서 산 것 가운데 입은 것. 자리 -> 물건
	looks: { [string]: Look }, -- 꾸미기 저장 칸. "L1" ~ "L5"

	level: number, -- 환생해도 남는다
	xp: number, -- 이 레벨에서 모은 경험치
	skills: { [string]: number }, -- 갈래마다 준 점수(Skills)
	leapWait: { number }, -- 2단계, 3단계를 뛰지 못하고 얻은 새 화살 수(꼭 주는 때)
	leaps: { number }, -- 이제까지 2단계, 3단계를 뛴 횟수
	leapt: number, -- 이번 판에 제 힘이 아니라 뛰기와 폭주로 오른 단계 수
	lead: number, -- 최고 기록 가운데 뛰어서 앞선 만큼. 시작 화살의 한도에서는 뺀다(Formulas.startMost)
	leapPower: number, -- 이번 판에 뛰어넘은 만큼 세진 힘. 뛴 적이 없으면 1
	rampage: number, -- 폭주: 앞으로 한 방에 무너질 것의 수

	plant: number, -- 성 앞에 꽂아 둔 화살의 크기(0~4). 쏘면 0이 된다
	plantDay: number, -- 그 화살이 마지막으로 자란 날
	away: number, -- 나갈 때 밀린 마차가 남아 있었으면 0보다 크다(비운 초, 부수던 중이면 1)
	rushLeft: number, -- 나갈 때 밀린 마차를 부수던 남은 시간(초)
	gift: number, -- 꽂아 둔 화살의 폭주가 아직 새 화살을 안 주었으면 1. 그 첫 화살은 leapt 에 안 센다
}

-- 스킬의 칸과 갈래(Config.Skills).
export type SkillCell = { name: string, text: string, ranks: number, big: boolean, give: { [string]: number } }
export type SkillBranch = { id: string, name: string, say: string, cells: { SkillCell } }

-- 함께 잡는 거인에게서 받은 것.
export type GiantRecord = {
	stones: number, -- 거인의 돌
	id: number, -- 마지막으로 상을 받은 거인
	paid: number, -- 그 거인의 골드 가운데 이미 받은 몫(0~1)
	done: boolean, -- 끝의 상까지 받았는가
}

-- 서버가 보내는 거인의 소식. 앞의 일곱은 GiantView.State 와 같다.
export type GiantNews = {
	id: number,
	startsAt: number,
	folks: number,
	gone: number,
	storm: boolean,
	rush: boolean, -- 끝까지 쏜 사람을 돕는 마지막 30초: 두 배로 부서진다
	result: "fight" | "down" | "leave",
	resultAt: number,
	hits: number, -- 그사이 남들이 맞힌 수
	cells: number, -- 내 화살이 부순 조각
	gold: number, -- 그사이 받은 골드
	totalGold: number, -- 지금 가진 골드(금화 비가 내릴 때까지는 0: 아직 말하지 않는다)
	prize: boolean, -- 끝의 상을 이번에 받았다
	stone: boolean, -- 거인의 돌도 받았다
}

-- 도감에서 따로 적는 것. 재질·빛은 best 와 peak, 1~10번 성의 보스는 kills 에서 셈한다.
export type Codex = {
	deep: { number }, -- 11번 이상 성에서 몸통마다 잡은 보스 수
	rare: { number }, -- 별난 화살: 종류(반짝, 무지개, 은하)마다 가진 몸통을 비트로 적는다
	left: { number }, -- 종류마다 "많아야 이만큼 안에". 환생해도 이어진다
	wear: { [string]: number }, -- 고른 상(Codex.SLOTS). 없으면 저절로, -1 이면 끔
	far: { number }, -- 11~20번의 새 보스를 잡은 수(첫째가 11번 몸통)
}

-- 오늘의 일.
export type DailyJob = { kind: number, need: number, have: number }
export type DailyCard = { day: number, jobs: { DailyJob } }
export type Daily = {
	day: number, -- 마지막으로 카드를 놓은 날
	count: number, -- 이제까지 받은 카드 수
	cards: { DailyCard }, -- 오래된 것부터 셋까지
	colors: number, -- 얻은 불꽃 색을 비트로 적는다
	flame: number, -- 큰 한 방에 켠 색. -1 이면 끔
}

-- 사람이 있는 곳: 성, 마차 길, 채석장, 거인의 섬.
export type Place = "castle" | "wagon" | "rock" | "giant"

-- 마차 길이나 채석장에서 지금 부수고 있는 것. 그 사람에게만 있다.
-- 줄 것은 나올 때 정해 두고 조각마다 나눠 준다. 자리는 Layout.fieldX 가 bornAt 으로 셈한다.
export type FieldTarget = {
	id: number, -- 몇 번째로 나온 것인지
	stage: number, -- 체력과 골드를 정한 화살 번호
	train: boolean, -- 황금 기차
	loaded: boolean, -- 짐이 찬 것
	jam: boolean, -- 앞이 밀려 가운데 서 있는 마차
	hp: number,
	maxHp: number,
	cells: number,
	gold: number, -- 아래 넷은 다 부쉈을 때 받는 양
	mats: number,
	crystals: number,
	frag: number,
	bornAt: number, -- 나타나는 서버 시각
}

-- 저장하지 않는, 접속해 있는 동안만 쓰는 자료. 배열은 성의 자리(1~10) 순서다.
export type Session = {
	deep: number, -- 10번 자리에 지금 선 성의 번호(10 이상)
	gateHp: { number },
	bossHp: { number },
	charge: number, -- 폭풍 게이지 0~1
	stormEnd: number, -- 폭풍이 끝나는 서버 시각. 0이면 폭풍이 아니다. 시각이 지났는데 0이 아니면 큰 한 방이 남아 있다
	goldenEnd: { number }, -- 자리마다: 황금 보스가 달아나는 서버 시각. 0이면 보통 보스
	held: { number }, -- 자리마다: 두고 온 황금 보스에게 남은 시간(초). 0이면 멈춰 있지 않다
	at: number, -- 마지막으로 싸운 자리(1~10). 성에 없으면 0
	goldenStreak: number, -- 황금 보스 없이 연달아 잡은 보스 수
	finale: Finale?, -- 날아가고 있는 큰 한 방
	left: { [number]: LeftStage }, -- 10번 자리에서 두고 온 성(번호 -> 남은 체력). 서버만 쓴다
	together: boolean, -- 같은 곳에서 쏘는 사람이 또 있는가
	cheerAt: number, -- 옆 사람 덕에 폭풍이 찬 서버 시각
	greeted: number, -- 이번 판에 첫 명중으로 폭풍을 터뜨려 준 가장 높은 성
	rain: Rain, -- 조각 비 주머니
	place: Place,
	fields: { wagon: FieldTarget?, rock: FieldTarget? }, -- 아직 안 가 본 곳은 nil
	away: number, -- 접속하기 전에 비운 시간(초). 밀린 마차를 부수러 가면 0이 된다
	rushEnd: number, -- 밀린 마차를 부수는 때가 끝나는 서버 시각. 아니면 0
	rushLeft: number, -- 밀린 마차를 부수다 떠났을 때 남은 시간(초). 다시 들어가면 이만큼 이어진다
	rushHp: number, -- 그때의 마차 하나의 체력. 들어간 때의 힘으로 정한다
	wagons: number, -- 이제까지 쓰러뜨린 마차 수(황금 기차의 차례를 센다)
	toys: { [number]: Toy }, -- 자리마다: 크게 부서지는 장치. 서버만 쓴다
	rampageAt: number, -- 폭주에서 다음 것이 무너질 수 있는 서버 시각
	climb: boolean, -- 10번 자리에서 뛰어넘은 성을 차례로 무너뜨리는 중인가
	topple: number, -- 옆 성이 덮쳐, 이 번호의 성에서 다음 보스가 한 방에 쓰러진다. 없으면 0
	twin: boolean, -- 다음에 나오는 보스가 황금 보스다
	chain: number, -- 잇따라 이어진 폭풍 수
	xpAt: number, -- 경험치를 마지막으로 센 서버 시각
	xpRoom: number, -- 경험치 주머니에 남은 자리
	xpPart: number, -- 아직 1이 안 된 경험치
	xpFront: boolean, -- 방금 맞힌 것이 조각까지 세는 곳인가: 맨 앞의 성, 짐이 있는 섬
	quiet: number, -- 여러 단계를 뛴 뒤의 쉼이 끝나는 서버 시각
	first: number, -- 처음 온 사람의 첫 큰 한 방이 떨어질 수 있는 서버 시각. 지킬 것이 없으면 0
}

-- 성의 장치 하나. 언제 서 있고 언제 터지는지는 서버가 정한다.
export type Toy = {
	fill: number, -- 터지기까지 찬 정도(0~1)
	hitAt: number, -- 이 성을 마지막으로 맞힌 서버 시각
	goneAt: number, -- 마지막으로 터진 서버 시각
	backAt: number, -- 다시 서는 서버 시각
	down: boolean, -- 성이 무너진 자리에 그대로 있다. 한동안 안 쏘면(옆에 다녀오면) 풀린다
}

-- 조각 비. at 은 다음 비가 올 수 있는 서버 시각(0이면 아직 세지 않는다), 나머지는 그 성에서 모아 둔 것.
export type Rain = { at: number, stage: number, gold: number, mats: number }

-- 두고 온 성의 모습. 갔다 와도 깎던 것이 그대로 있다.
export type LeftStage = { gate: number, boss: number, goldenEnd: number, held: number }

-- 떨어지고 있는 큰 한 방. 서버가 이 시각이 되면 그 자리의 목표에 피해를 준다.
export type Finale = { at: number, slot: number, damage: number, shotId: number, place: Place?, echo: number? } -- echo 는 뒤따라 한 번 더 떨어지는 몫

-- 마차 길이나 채석장에서 맞은 결과에 더 실리는 것.
export type FieldHit = {
	place: Place,
	id: number, -- 맞은 것의 번호
	train: boolean,
	loaded: boolean,
	mats: number, -- 이번에 떨어진 것(골드는 ShotResult.gold)
	matTier: number,
	crystals: number,
	frag: number,
	totalMats: number,
	totalCrystals: number,
	load: number, -- 그곳에 남은 짐
	target: FieldTarget, -- 맞은 뒤 서 있는 것. 쓰러졌으면 벌써 다음 것이다
}

-- 한 번 쏜 것(갈래 모두)의 결과. 서버가 Hit으로 그대로 보낸다. kind: 0 빗나감, 1 성문, 2 보스, 3 튕김(화살 등급 부족), 4 마차, 5 수정
export type ShotResult = {
	shotId: number,
	forks: number, -- 이번에 나간 화살 수(폭풍이면 2배)
	cells: number, -- 이번에 떨어진 성문 조각/갑옷 조각 수
	crushed: number, -- 성문이 무너지며 나오는 보스에게서 벗겨진 갑옷 조각 수
	gold: number, -- 이번에 조각이 준 골드
	totalGold: number, -- 지금 가진 골드
	charge: number, -- 폭풍 게이지 0~1
	stormEnd: number, -- 폭풍이 끝나는 서버 시각(GetServerTimeNow). 폭풍이 아니면 0
	incoming: boolean, -- 이 화살과 함께 큰 한 방이 떨어지기 시작했으면 true(닿는 것은 따로 온다)
	finale: boolean, -- 큰 한 방이 닿은 결과면 true. shotId 는 함께 나간 화살의 번호
	golden: boolean, -- 지금 서 있는(쓰러졌다면 새로 나온) 보스가 황금 보스면 true
	goldenEnd: number, -- 황금 보스가 달아나는 서버 시각. 아니면 0
	kind: number,
	stage: number, -- 성 번호(1~120). 자리는 Layout.slot 으로 구한다
	damage: number,
	crit: boolean,
	hp: number,
	maxHp: number,
	flag: boolean, -- 성문이 부서졌거나 보스가(마차, 수정이) 쓰러졌으면 true
	field: FieldHit?,
	toy: number?, -- 성의 장치가 찬 정도(0~1). 1이면 이 화살로 터졌다. 장치가 없거나 쉬는 중이면 nil
	daily: number?, -- 이 화살로 오늘의 일이 끝나서 받은 골드
	level: number?, -- 지금 레벨과 경험치(경험치를 얻었을 때)
	xp: number?,
	rampage: number?, -- 폭주로 무너졌으면 그 뒤에 남은 수
	topple: boolean?, -- 무너지며 옆 성까지 덮쳤다
	nextHp: number?, -- 새로 선 보스의 체력(튀는 돌이 미리 깎는다)
	chain: boolean?, -- 폭풍이 끝나며 또 폭풍을 불렀다
	again: boolean?, -- 큰 한 방이 한 번 더 떨어지기 시작했다
	againAt: number?, -- 그 둘째가 닿을 서버 시각
	look: number?, -- 떨어지는 큰 한 방의 그림 번호(incoming 일 때). 피해는 든 화살의 것이다
	taste: boolean?, -- 그 그림이 아직 내 것이 아닌 맛보기다
	planted: number?, -- 이 화살이 꽂아 둔 화살을 뽑았으면 그 크기
}

-- 보스를 잡았을 때 받은 것.
export type Loot = {
	stage: number,
	gold: number, -- 쓰러질 때 준 골드(갑옷 조각이 준 것은 Hit 에 실린다)
	mats: number,
	matTier: number,
	arrow: number, -- 새로 얻은 화살 번호. 없으면 0
	skin: string, -- 새로 얻은 스킨. 없으면 ""
	nextStage: number, -- 이 보상으로 10번 자리에 새로 선 성의 번호. 그대로면 0
	pity: number, -- 지금까지 연속으로 못 얻은 횟수
	pityMax: number,
	kills: number,
	golden: boolean, -- 황금 보스였으면 true
	guaranteed: boolean, -- 확률이 아니라 천장으로 얻었으면 true
	rain: boolean, -- 이 보상에서 조각 비가 쏟아졌으면 true
	rare: number, -- 별난 화살의 종류(1 반짝, 2 무지개, 3 은하). 없으면 0
	rareBody: number, -- 보이는 몸통(1~20). 칸은 Codex.cellOf 로 찾는다
	leap: number, -- 새 화살이 몇 단계를 뛰었는가. 새 화살이 없으면 0, 보통은 1
	chest: number, -- 보물 비로 받은 골드
}

-- 서버가 클라이언트에 보내는 내 상태 전체.
export type PublicState = {
	profile: Profile,
	session: Session,
	paidSkins: { [string]: boolean },
	waitSkins: { [string]: boolean }, -- 가졌는지 로블록스에 묻고 있는 것. 그동안은 팔지 않는다
	saveOk: boolean,
	studio: boolean,
}

return {}
