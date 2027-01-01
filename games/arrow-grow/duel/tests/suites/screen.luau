-- 카메라에 무엇이 보이나, 화면 글자가 서로나 로블록스 기본 화면과 겹치지 않나.
local Check = require("../harness/Check")
local DuelSim = require("../harness/DuelSim")
local rules = require("../harness/Rules")

local test = Check.test
local R = DuelSim.R
local Enum, Vector2 = R.Enum, R.Vector2
Check.group("화면")

local VIEWS = {
	{ "컴퓨터 16:9", 1280, 720 },
	{ "큰 화면", 1920, 1080 },
	{ "작은 창 4:3", 1024, 768 },
	{ "휴대전화", 844, 390, true },
	{ "작은 휴대전화", 667, 375, true },
	{ "긴 휴대전화", 932, 430, true },
	{ "태블릿 4:3", 1024, 768, true },
}

local function overlap(a, b)
	return a.x0 < b.x1 - 0.5 and b.x0 < a.x1 - 0.5 and a.y0 < b.y1 - 0.5 and b.y0 < a.y1 - 0.5
end

for _, view in VIEWS do
	test(view[1] .. ": 어디에 서도 경기장 네 귀와 보스가 보인다", function(t)
		local sim = t.sim()
		sim:startServer()
		local c = sim:addClient({ viewport = Vector2.new(view[2], view[3]), touch = view[4] })
		sim:run(0.1)
		for _, x in { -24, 0, 24 } do
			for _ = 1, 40 do
				c:peek().state.lives = 9
				c:root().CFrame = R.CFrame.new(x, 3, 918)
				sim:run(1 / 30)
			end
			for _, corner in { { -25, 0 }, { 25, 0 }, { -25, 36 }, { 25, 36 } } do
				local sx, sy, front = c:seen(corner[1], 0, corner[2])
				t.ok(
					front and math.abs(sx) <= 1 and math.abs(sy) <= 1,
					string.format("x=%d 일 때 귀 (%d, %d): %.2f, %.2f", x, corner[1], corner[2], sx, sy)
				)
			end
			local _, top = c:seen(0, 24, -9)
			t.ok(top <= 1, "보스 머리까지: " .. top)
			local _, me = c:seen(x, 3, 35)
			t.ok(me > -0.9, "맨 앞에 서도 내가 보인다")
		end
	end, 2)

	test(view[1] .. ": 글자가 겹치지 않고 화면 안에 있다", function(t)
		local sim = t.sim()
		sim:startServer()
		local c = sim:addClient({ viewport = Vector2.new(view[2], view[3]), touch = view[4] })
		sim:run(0.1)
		local w, h = view[2], view[3] - DuelSim.Engine.TOPBAR_INSET -- 로블록스 위쪽 메뉴 줄 아래의 영역
		local function inside(name)
			local r = c:rect("DuelHud." .. name)
			t.ok(r.x0 >= -0.5 and r.x1 <= w + 0.5 and r.y0 >= 0 and r.y1 <= h + 0.5, name .. " 이 화면 안")
			return r
		end
		local function apart(list)
			for a = 1, #list do
				for b = a + 1, #list do
					t.ok(
						not overlap(c:rect("DuelHud." .. list[a]), c:rect("DuelHud." .. list[b])),
						list[a] .. " 과 " .. list[b] .. " 이 겹치지 않는다"
					)
				end
			end
		end
		c:click("DuelHud.Trial.Toggle")
		t.ok(c:visible(c:find("DuelHud.Numbers")), "시험용 숫자가 열린다")
		local fight = { "Trial", "Numbers", "BossHp", "Hearts", "Call", "Storm" }
		if view[4] then
			table.insert(fight, "Roll")
		end
		for _, name in fight do
			inside(name)
		end
		apart(fight)
		apart({ "Call", "Toast", "Hint", "Storm" })
		if view[4] then
			-- 왼쪽 아래(막대 자리)는 비어 있다
			for _, name in { "Storm", "Numbers", "Toast" } do
				local r = c:rect("DuelHud." .. name)
				t.ok(r.x0 >= w * 0.3 or r.y1 <= h * 0.66, name .. " 이 막대 자리를 가리지 않는다")
			end
			local roll = c:rect("DuelHud.Roll")
			t.ok(roll.x1 - roll.x0 >= 70, "구르기 단추가 크다")
		end
		c:peek().state.lives = 1
		sim:runUntil(function()
			return c:peek().screen == "lost"
		end, 60)
		sim:run(1)
		local lost = { "EndTitle", "EndBar", "EndNote", "Again", "AgainKey" }
		for _, name in lost do
			inside(name)
			t.ok(c:visible(c:find("DuelHud." .. name)), name .. " 이 보인다")
		end
		apart({ "EndTitle", "EndBar", "EndNote", "Again", "AgainKey", "Trial", "Numbers" })
	end, 4)
end

test("시험용 숫자가 도전, 승리, 맞은 원인, 판 길이를 적는다", function(t)
	local sim = t.sim()
	sim:startServer()
	local c = sim:addClient({})
	c:click("DuelHud.Trial.Toggle")
	sim:runUntil(function()
		return c:peek().screen == "lost"
	end, 90)
	sim:run(2)
	c:key(Enum.KeyCode.Space)
	local text = c:find("DuelHud.Numbers.Lines").Text
	local n = c:peek().numbers
	t.ok(string.find(text, "도전 2 · 승리 0", 1, true), "도전과 승리")
	t.ok(n.lastSeconds > 10, "판 길이")
	t.ok(n.hits.train + n.hits.boulder + n.hits.arm + n.hits.steam >= 3, "맞은 원인")
	t.ok(string.find(text, "마지막 2.0초", 1, true), "다시 누르기까지: " .. text)
	t.ok(string.find(text, "3초 안에 누름 1 / 1", 1, true), "3초 안")
	c:click("DuelHud.Trial.Toggle")
	t.ok(not c:visible(c:find("DuelHud.Numbers")), "다시 누르면 닫힌다")
end, 4)
