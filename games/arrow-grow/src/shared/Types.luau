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
	passId: number, -- source가 "pass"일 때 쓰는 게임패스 번호. 0이면 아직 판매하지 않는다
	price: number, -- 가게에 보여 줄 로벅스 값(실제 값은 로블록스에 등록한 값이 기준)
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

	-- 아래는 3-2(마차 길, 채석장)에서 쓴다. 자리만 만들어 두어 저장을 다시 옮기지 않게 한다.
	frag: number,
	crystals: number,
	blastLv: number,
	eyeLv: number,
	finaleLv: number,
	load: { wagon: number, rock: number },
	loadAt: number,
}

-- 저장하지 않는, 접속해 있는 동안만 쓰는 자료. 배열은 성의 자리(1~10) 순서다.
export type Session = {
	deep: number, -- 10번 자리에 지금 선 성의 번호(10 이상)
	gateHp: { number },
	bossHp: { number },
	charge: number, -- 폭풍 게이지 0~1
	stormEnd: number, -- 폭풍이 끝나는 서버 시각. 0이면 폭풍이 아니다. 시각이 지났는데 0이 아니면 큰 한 방이 남아 있다
	goldenEnd: { number }, -- 자리마다: 황금 보스가 달아나는 서버 시각. 0이면 보통 보스
	goldenStreak: number, -- 황금 보스 없이 연달아 잡은 보스 수
	finale: Finale?, -- 날아가고 있는 큰 한 방
	left: { [number]: LeftStage }, -- 10번 자리에서 두고 온 성(번호 -> 남은 체력). 서버만 쓴다
	greeted: number, -- 이번 판에 첫 명중으로 폭풍을 터뜨려 준 가장 높은 성
	rain: Rain, -- 조각 비 주머니
}

-- 조각 비. at 은 다음 비가 올 수 있는 서버 시각(0이면 아직 세지 않는다), 나머지는 그 성에서 모아 둔 것.
export type Rain = { at: number, stage: number, gold: number, mats: number }

-- 두고 온 성의 모습. 갔다 와도 깎던 것이 그대로 있다.
export type LeftStage = { gate: number, boss: number, goldenEnd: number }

-- 떨어지고 있는 큰 한 방. 서버가 이 시각이 되면 그 자리의 목표에 피해를 준다.
export type Finale = { at: number, slot: number, damage: number, shotId: number }

-- 한 번 쏜 것(갈래 모두)의 결과. 서버가 Hit으로 그대로 보낸다. kind: 0 빗나감, 1 성문, 2 보스, 3 튕김(화살 등급 부족)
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
	flag: boolean, -- 성문이 부서졌거나 보스가 쓰러졌으면 true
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
}

-- 서버가 클라이언트에 보내는 내 상태 전체.
export type PublicState = {
	profile: Profile,
	session: Session,
	paidSkins: { [string]: boolean },
	saveOk: boolean,
	studio: boolean,
}

return {}
