--!strict
-- 화살 자료와 그리는 한도. 본 게임 src/shared/Config.luau 에서 이 시험판이 쓰는 것만 옮긴 대역이다.
-- 본 게임으로 옮길 때는 이 파일을 버리고 본 게임의 Config 를 쓴다(모양이 같다).

local Config = {}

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

Config.TIERS = 10

Config.Arrows = {
	{
		name = "나무 화살",
		short = "나무",
		damage = 10,
		matName = "나무 조각",
		length = 3.4,
		thickness = 0.22,
		forks = 1,
		body = 0,
	},
	{
		name = "강철 화살",
		short = "강철",
		damage = 40,
		matName = "강철 조각",
		length = 4.0,
		thickness = 0.28,
		forks = 2,
		body = 0,
	},
	{
		name = "금 화살",
		short = "금",
		damage = 160,
		matName = "금 조각",
		length = 4.8,
		thickness = 0.36,
		forks = 2,
		body = 0,
	},
	{
		name = "다이아몬드 화살",
		short = "다이아",
		damage = 640,
		matName = "다이아 조각",
		length = 6.0,
		thickness = 0.48,
		forks = 3,
		body = 0,
	},
	{
		name = "거대 통나무",
		short = "통나무",
		damage = 2560,
		matName = "거목 조각",
		length = 15,
		thickness = 1.5,
		forks = 3,
		body = 3.3,
	},
	{
		name = "기차",
		short = "기차",
		damage = 10240,
		matName = "쇳조각",
		length = 18,
		thickness = 1.2,
		forks = 4,
		body = 6,
	},
	{
		name = "고래",
		short = "고래",
		damage = 40960,
		matName = "진주",
		length = 18,
		thickness = 1.2,
		forks = 4,
		body = 8,
	},
	{
		name = "성",
		short = "성",
		damage = 163840,
		matName = "성돌",
		length = 16,
		thickness = 1.2,
		forks = 5,
		body = 10,
	},
	{
		name = "화산",
		short = "화산",
		damage = 655360,
		matName = "용암석",
		length = 16,
		thickness = 1.2,
		forks = 5,
		body = 12,
	},
	{
		name = "달",
		short = "달",
		damage = 2621440,
		matName = "달돌",
		length = 14,
		thickness = 1.2,
		forks = 6,
		body = 14,
	},
} :: { ArrowDef }

-- 1초에 그리는 수의 한도. own 은 작은 화살, debris 는 파편.
Config.Draw = {
	desktop = { own = 64, others = 0, debris = 150, numbers = 6, hitSounds = 10, stick = 0.35 },
	touch = { own = 34, others = 0, debris = 80, numbers = 4, hitSounds = 8, stick = 0.25 },
	bodiesPerSecond = 0.5, -- 결투장에서는 큰 몸통이 앞을 가리지 않게 줄인다
}

-- 시험판에서 바꿔 볼 수 있는 화살
Config.Trial = { 5, 6, 10 }
Config.Pour = {
	perSecond = 7, -- 1초에 몇 번 쏘는가
	least = 18, -- 보이는 화살은 1초에 적어도 이만큼
	storm = 1.7, -- 폭풍과 주저앉음 때 몇 배로 쏟는가
}

local function trimZero(text: string): string
	local trimmed = string.gsub(text, "%.0$", "")
	return trimmed
end

function Config.formatNumber(value: number): string
	local n = math.floor(value + 0.5)
	if n < 0 then
		return "-" .. Config.formatNumber(-n)
	end
	if n >= 1000000000000 then
		return trimZero(string.format("%.1f", math.floor(n / 100000000000) / 10)) .. "조"
	end
	if n >= 100000000 then
		return trimZero(string.format("%.1f", math.floor(n / 10000000) / 10)) .. "억"
	end
	if n >= 10000 then
		return trimZero(string.format("%.1f", math.floor(n / 1000) / 10)) .. "만"
	end
	local text = tostring(n)
	if n >= 1000 then
		text = string.sub(text, 1, #text - 3) .. "," .. string.sub(text, #text - 2)
	end
	return text
end

return Config
