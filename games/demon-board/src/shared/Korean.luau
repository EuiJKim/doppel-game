--!strict
-- 한글 조사 붙이기. 낱말의 마지막 글자에 받침이 있는지에 따라 "을/를", "이/가" 같은 조사를 골라 붙인다.
-- 이름을 Config에서 바꿔도 문장이 어색해지지 않게 하려고 쓴다.

local Korean = {}

local HANGUL_FIRST = 0xAC00
local HANGUL_LAST = 0xD7A3
local RIEUL = 8 -- 받침 'ㄹ'의 번호

-- 마지막 글자의 받침 번호. 받침이 없으면 0, 한글이 아니면 nil.
local function lastFinal(word: string): number?
	local last: number? = nil
	for _, code in utf8.codes(word) do
		last = code
	end
	if not last or last < HANGUL_FIRST or last > HANGUL_LAST then
		return nil
	end
	return (last - HANGUL_FIRST) % 28
end

-- 받침이 있으면 withFinal, 없으면 withoutFinal을 붙인다. 예: with("금 화살", "을", "를") -> "금 화살을"
function Korean.with(word: string, withFinal: string, withoutFinal: string): string
	local final = lastFinal(word)
	if final == nil then
		-- 한글로 끝나지 않으면 "을(를)"처럼 둘 다 적는다.
		return string.format("%s%s(%s)", word, withFinal, withoutFinal)
	end
	return word .. (if final ~= 0 then withFinal else withoutFinal)
end

function Korean.object(word: string): string -- 을/를
	return Korean.with(word, "을", "를")
end

function Korean.subject(word: string): string -- 이/가
	return Korean.with(word, "이", "가")
end

function Korean.conjunction(word: string): string -- 과/와
	return Korean.with(word, "과", "와")
end

-- 으로/로: 받침이 없거나 'ㄹ' 받침이면 "로".
function Korean.by(word: string): string
	local final = lastFinal(word)
	if final == nil then
		return word .. "(으)로"
	end
	return word .. (if final == 0 or final == RIEUL then "로" else "으로")
end

-- 이다/다 꼴: "다섯이라", "하나라"
function Korean.being(word: string, withFinal: string, withoutFinal: string): string
	return Korean.with(word, withFinal, withoutFinal)
end

local ONES = { "하나", "둘", "셋", "넷", "다섯", "여섯", "일곱", "여덟", "아홉" }
local TENS = { "열", "스물", "서른", "마흔", "쉰", "예순", "일흔", "여든", "아흔" }

-- 우리말 수(1~99): 하나, 둘, … 열하나, … 스물. 범위 밖이면 숫자 그대로.
function Korean.number(n: number): string
	if n ~= math.floor(n) or n < 1 or n > 99 then
		return tostring(n)
	end
	local tens, ones = n // 10, n % 10
	return (if tens > 0 then TENS[tens] else "") .. (if ones > 0 then ONES[ones] else "")
end

return Korean
