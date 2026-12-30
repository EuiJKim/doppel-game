--!strict
-- 여러 모듈이 같이 쓰는 자료 모양.

-- 조건. 적은 칸이 모두 맞아야 참이다. 빈 표는 늘 참.
export type Cond = {
	night: boolean?, -- 밤이어야(true) / 낮이어야(false)
	min: { [string]: number }?, -- 장치 값이 이 이상
	max: { [string]: number }?, -- 장치 값이 이 이하
	rest: number?, -- 용이 쉬는 중이고, 이 번호의 탭 차례일 때
	tabs: number?, -- 용의 탭이 이만큼 이상 당겨졌을 때
}

-- 장치 값(0~1)에 따라 조각이나 발판을 움직이는 방법.
export type Drive = {
	mech: string, -- 장치 id. "@night" 는 낮(0)·밤(1)
	kind: string, -- "slide" 밀기, "hinge" 한 점을 축으로 돌리기, "fold" 접는 선을 축으로 눕히기
	from: { number }?, -- slide: 값 0 일 때의 이동량 {x, y, z}
	to: { number }?, -- slide: 값 1 일 때의 이동량
	pivot: { number }?, -- hinge: 축이 지나는 점
	axis: string?, -- hinge: "x" | "y" | "z"
	a0: number?, -- hinge/fold: 값 0 일 때의 각도(도)
	a1: number?, -- hinge/fold: 값 1 일 때의 각도
}

export type PieceDef = {
	id: string?,
	piece: string, -- 조각 이름(PieceInfo, Pieces 폴더)
	at: { number }, -- 접는 선 가운데가 놓일 곳 {x, y, z}
	yaw: number?, -- 위에서 볼 때 도는 각도(도)
	scale: number?,
	flat: boolean?, -- 쪽에 누워 있는 조각(접히지 않는다)
	when: Cond?, -- 참일 때만 서 있다
	drive: Drive?,
	spin: number?, -- 초당 도는 각도(도). 자기 Z 축 둘레(풍차 날개)
	spinWhen: Cond?,
	sticker: number?, -- 스티커 번호(1~3). 찾으면 사라진다
	layer: number?, -- 누웠을 때의 층 번호(Pose.assignLayers 가 매긴다). 포개지는 조각끼리 다르다
	vanish: boolean?, -- 다 누우면 아예 감춘다(주운 열쇠, 꺼진 등불 등). 공중에 뜬 조각은 늘 그렇게 한다
}

export type Platform = {
	id: string,
	rect: { number }, -- {x0, z0, x1, z1}
	y: number, -- 윗면 높이
	base: number?, -- 충돌 상자의 밑면 높이(없으면 윗면에서 1 아래)
	when: Cond?,
	drive: Drive?, -- slide 만 쓴다
	ground: boolean?, -- 쪽 종이 자체(충돌 상자를 따로 만들지 않는다)
}

export type Barrier = {
	rect: { number },
	when: Cond?,
}

export type Hazard = {
	rect: { number },
	kind: string, -- "water" | "gap"
}

export type MechDef = {
	id: string,
	kind: string, -- "pull" 당김 탭, "string" 줄, "flap" 들춤, "lamp" 등불 덮개, "wheel" 돌림판, "pickup" 줍기
	at: { number }, -- {x, y, z}
	on: string?, -- 이 발판 위에 달려 있다(발판과 함께 움직인다)
	when: Cond?,
	label: string, -- 안내 글에 쓰는 이름
	rise: number?, -- 누르고 있을 때 0→1 에 걸리는 시간
	fall: number?, -- 놓았을 때 1→0 에 걸리는 시간
	grace: number?, -- 놓은 뒤 줄어들기 시작할 때까지
	latch: number?, -- 끝까지 당겼을 때 걸려 있는 시간
	cap: number?, -- gate 조건이 거짓이면 이 값에서 멈춘다
	gate: Cond?,
	yaw: number?, -- 손잡이 조각의 방향
	scale: number?, -- 손잡이 조각의 배율
	piece: string?, -- 손잡이 조각 이름(없으면 종류에 따라 고른다)
}

export type StickerDef = {
	at: { number },
	when: Cond?,
	from: string?, -- 이 발판에 서 있어야 닿는다(없으면 위치로 찾는다)
}

-- 풀이의 한 걸음. 시험이 이 순서대로 따라가 본다.
export type Step = {
	go: string?, -- 이 발판으로 걸어간다
	hold: string?, -- 이 장치를 끝까지(untilValue 가 있으면 그 값까지) 당긴다
	untilValue: number?,
	press: string?, -- 이 장치를 한 번 누른다
	wait: number?, -- 기다린다(초)
	sticker: number?, -- 이 번호의 스티커를 줍는다
}

-- 바닥 색종이 한 장. 네모(w, d, yaw) 또는 원판(r). 겹(layer)이 높을수록 위에 놓인다.
export type GroundShape = {
	disc: boolean,
	x: number,
	z: number,
	w: number,
	d: number,
	yaw: number,
	layer: number,
	color: { number },
}

-- 바닥 색종이를 실제 파트로 풀어 쓴 것.
export type GroundPart = {
	disc: boolean,
	size: { number }, -- 네모: {w, 두께, d}. 원판: {두께, 지름, 지름}
	at: { number }, -- 가운데 {x, y, z}
	yaw: number,
	color: { number },
}

export type Page = {
	index: number,
	name: string,
	hint: string,
	start: { number }, -- {x, z}
	tab: { number }?, -- 넘김 탭의 사각형. 마지막 쪽은 없다
	night: boolean, -- 처음에 밤인가
	pieces: { PieceDef },
	platforms: { Platform },
	barriers: { Barrier },
	hazards: { Hazard },
	mechs: { MechDef },
	stickers: { StickerDef },
	solution: { Step },
	ground: { GroundShape }?, -- 바닥에 깐 색종이(보이기만 한다. 규칙과는 상관없다)
}

-- 서버가 들고 있는 장치 상태.
export type MechState = {
	v: number, -- t 때의 값
	t: number,
	held: boolean,
	cap: number,
	on: boolean, -- 들춤·등불·줍기가 켜졌는가
}

export type DragonState = {
	phase: string, -- "idle" | "warn" | "strike" | "rest" | "hurt" | "folded" | "none"
	at: number, -- 이 구간이 시작한 때
	untilAt: number,
	attack: string, -- "slam" | "windL" | "windR"
	tx: number,
	tz: number,
	tabs: number, -- 당겨진 탭 수
	count: number, -- 지금까지의 공격 횟수
}

-- 서버가 모든 화면에 보내는 책 상태.
export type BookState = {
	run: number,
	page: number, -- 0 이면 책이 덮여 있다
	prev: number,
	phase: string, -- "play" | "flip" | "result"
	flipAt: number, -- 넘기기가 시작한 때
	riseAt: number, -- 지금 쪽이 솟기 시작한 때
	playAt: number, -- 지금 쪽에서 놀이가 시작한 때
	night: boolean,
	nightAt: number,
	mechs: { [string]: MechState },
	found: { boolean }, -- 이번 판에서 찾은 스티커(15칸)
	voteCount: number,
	voteNeed: number,
	voteEnds: number, -- 0 이면 세는 중이 아니다
	dragon: DragonState,
	startedAt: number,
	seconds: number, -- 결과: 걸린 시간
	players: number,
}

-- 장치 값과 낮밤을 한 시각에 대해 계산해 둔 것.
export type Snap = {
	now: number,
	night: boolean,
	v: { [string]: number },
	rest: number, -- 용이 쉬는 중이면 다음 탭 번호, 아니면 0
	tabs: number,
}

export type CosmeticDef = {
	id: string,
	slot: string,
	name: string,
	source: string,
	passId: number,
	price: number,
	color: { number },
}

-- 저장되는 자료.
export type Profile = {
	v: number,
	stickers: { boolean }, -- 15칸
	scarf: string,
	hat: string,
	clears: number, -- 책을 끝까지 본 횟수
	best: number, -- 가장 빨랐던 시간(초). 0 이면 없음
	seconds: number,
}

-- 서버가 한 사람에게 보내는 자기 상태.
export type PublicState = {
	profile: Profile,
	passes: { [string]: boolean },
	saveOk: boolean,
	studio: boolean,
}

return {}
