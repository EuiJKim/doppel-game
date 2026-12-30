--!strict
-- 여러 모듈이 같이 쓰는 자료 모양을 한곳에 적는다.

export type ArrowDef = {
	name: string, -- 화면에 보이는 이름
	short: string, -- 순위표처럼 좁은 곳에 쓰는 짧은 이름
	damage: number, -- 강화 0일 때 한 발의 피해
	matName: string, -- 이 화살을 강화할 때 쓰는 재료 이름
	length: number, -- 화살 길이(스터드)
	thickness: number, -- 화살 굵기(스터드)
}

export type StageDef = {
	gateName: string,
	bossName: string,
	gateHp: number,
	bossHp: number,
	gold: number, -- 보스 한 마리가 주는 골드
	matMin: number, -- 보스 한 마리가 주는 재료 최소 개수
	matMax: number, -- 보스 한 마리가 주는 재료 최대 개수
	dropChance: number, -- 다음 화살(마지막 성은 스킨)이 나올 확률, 0~1
	pity: number, -- 이만큼 잡아도 안 나오면 그다음에는 반드시 나온다. 0이면 끈다
	-- 아래는 성과 보스의 크기(스터드)
	gateW: number,
	gateH: number,
	bossH: number,
	castleW: number,
	wallH: number,
	towerH: number,
	towerW: number,
}

export type SkinDef = {
	id: string,
	name: string,
	desc: string,
	source: string, -- "free" 기본 지급, "boss" 마지막 보스가 떨어뜨림, "pass" 게임패스로 판매
	passId: number, -- source가 "pass"일 때 쓰는 게임패스 번호. 0이면 아직 판매하지 않는다
	price: number, -- 가게에 보여 줄 로벅스 값(실제 값은 로블록스에 등록한 값이 기준)
}

-- 저장되는 진행 자료. 배열은 모두 화살/성 번호(1~5) 순서다.
export type Profile = {
	v: number,
	gold: number,
	mats: { number },
	owned: { boolean },
	enh: { number },
	equipped: number,
	speedLv: number,
	critLv: number,
	gates: { boolean },
	kills: { number },
	pity: { number },
	skins: { string },
	skin: string,
	seconds: number,
}

-- 저장하지 않는, 접속해 있는 동안만 쓰는 자료.
export type Session = {
	gateHp: { number },
	bossHp: { number },
}

-- 화살 한 발의 결과. kind: 0 빗나감, 1 성문, 2 보스, 3 튕김(화살 등급 부족)
export type ShotResult = {
	kind: number,
	stage: number,
	damage: number,
	crit: boolean,
	hp: number,
	maxHp: number,
	flag: boolean, -- 성문이 부서졌거나 보스가 쓰러졌으면 true
}

-- 보스를 잡았을 때 받은 것.
export type Loot = {
	stage: number,
	gold: number,
	mats: number,
	matTier: number,
	arrow: number, -- 새로 얻은 화살 번호. 없으면 0
	skin: string, -- 새로 얻은 스킨. 없으면 ""
	pity: number, -- 지금까지 연속으로 못 얻은 횟수
	pityMax: number,
	kills: number,
	guaranteed: boolean, -- 확률이 아니라 천장으로 얻었으면 true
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
