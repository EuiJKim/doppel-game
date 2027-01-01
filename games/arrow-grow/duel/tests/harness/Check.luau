-- 아주 작은 시험 틀. test(이름, 함수)로 등록하고 run()으로 돌린다.

local process = require("@lune/process")
local stdio = require("@lune/stdio")

local Sim = require("./DuelSim")

local Check = {}

local tests = {}
local currentGroup = ""

function Check.group(name)
	currentGroup = name
end

-- seconds 는 혼자 돌 때 걸리는 어림 시간. 나란히 돌릴 때 긴 것부터 시작하려고 적는다(없으면 짧은 것).
function Check.test(name, fn, seconds)
	table.insert(tests, { name = name, group = currentGroup, fn = fn, seconds = seconds or 1 })
end

local function show(value, depth)
	depth = depth or 0
	if type(value) == "table" and depth < 3 then
		local parts = {}
		local count = 0
		for key, item in value do
			count += 1
			if count > 12 then
				table.insert(parts, "...")
				break
			end
			if type(key) == "number" then
				table.insert(parts, show(item, depth + 1))
			else
				table.insert(parts, tostring(key) .. "=" .. show(item, depth + 1))
			end
		end
		return "{" .. table.concat(parts, ", ") .. "}"
	elseif type(value) == "string" then
		return string.format("%q", value)
	end
	return tostring(value)
end

local function deepEqual(a, b)
	if a == b then
		return true
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for key, value in a do
		if not deepEqual(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

local function newContext()
	local t = { failures = {}, sims = {}, checks = 0, allowErrors = false, allowWarnings = false }

	local function fail(message)
		local where = debug.info(3, "sl")
		table.insert(t.failures, string.format("%s  (%s)", message, tostring(where)))
	end

	function t.ok(condition, label)
		t.checks += 1
		if not condition then
			fail("거짓: " .. tostring(label or "조건"))
		end
		return condition
	end

	function t.eq(actual, expected, label)
		t.checks += 1
		if not deepEqual(actual, expected) then
			fail(string.format("%s: 기대 %s, 실제 %s", tostring(label or "값"), show(expected), show(actual)))
			return false
		end
		return true
	end

	function t.near(actual, expected, tolerance, label)
		t.checks += 1
		if type(actual) ~= "number" or math.abs(actual - expected) > tolerance then
			fail(
				string.format(
					"%s: 기대 %s ±%s, 실제 %s",
					tostring(label or "값"),
					tostring(expected),
					tostring(tolerance),
					tostring(actual)
				)
			)
			return false
		end
		return true
	end

	function t.between(actual, low, high, label)
		t.checks += 1
		if type(actual) ~= "number" or actual < low or actual > high then
			fail(
				string.format(
					"%s: %s ~ %s 사이여야 하는데 %s",
					tostring(label or "값"),
					tostring(low),
					tostring(high),
					tostring(actual)
				)
			)
			return false
		end
		return true
	end

	function t.fail(message)
		fail(message)
	end

	-- 시험이 끝날 때 스크립트 오류가 없었는지 자동으로 확인하는 Sim 을 만든다.
	function t.sim(options)
		local sim = Sim.new(options)
		table.insert(t.sims, sim)
		return sim
	end

	return t
end

-- 시험 번호를 긴 것부터 한 줄에 하나씩 찍는다(tools/test.sh 가 나눠 돌린다).
function Check.list(filter)
	local order = {}
	for index, case in tests do
		if not filter or string.find(case.group .. " / " .. case.name, filter, 1, true) then
			table.insert(order, index)
		end
	end
	table.sort(order, function(a, b)
		if tests[a].seconds ~= tests[b].seconds then
			return tests[a].seconds > tests[b].seconds
		end
		return a < b
	end)
	for _, index in order do
		print(index)
	end
end

function Check.run()
	local filter = process.args[1]
	if process.env.DUEL_LIST == "1" then
		return Check.list(filter)
	end
	local only = tonumber(process.env.DUEL_ONLY or "")
	local passed, failed, checks = 0, 0, 0
	local started = os.clock()
	local lastGroup = nil
	for index, case in tests do
		if only and index ~= only then
			continue
		end
		local fullName = case.group .. " / " .. case.name
		if filter and not string.find(fullName, filter, 1, true) then
			continue
		end
		if case.group ~= lastGroup then
			lastGroup = case.group
			print("\n[" .. case.group .. "]")
		end
		local t = newContext()
		local caseStarted = os.clock()
		local ok, err = xpcall(case.fn, function(message)
			return debug.traceback(tostring(message), 2)
		end, t)
		if not ok then
			table.insert(t.failures, "시험 코드가 멈춤: " .. tostring(err))
		end
		for _, sim in t.sims do
			if not t.allowErrors then
				for index, message in sim:errors() do
					if index <= 3 then
						table.insert(t.failures, "스크립트 오류: " .. message)
					end
				end
				if #sim:errors() > 3 then
					table.insert(t.failures, string.format("... 그 밖의 스크립트 오류 %d개", #sim:errors() - 3))
				end
			end
			if not t.allowWarnings then
				for index, message in sim.engine.warnings do
					if index <= 3 then
						table.insert(t.failures, "예상하지 못한 경고: " .. message)
					end
				end
			end
		end
		checks += t.checks
		if #t.failures == 0 then
			passed += 1
			local took = os.clock() - caseStarted
			local slow = if took >= 2 then string.format(", %.1f초", took) else ""
			print(string.format("  ok    %s (%d%s)", case.name, t.checks, slow))
		else
			failed += 1
			print(string.format("  FAIL  %s", case.name))
			for _, message in t.failures do
				print("        - " .. string.gsub(message, "\n", "\n          "))
			end
		end
	end
	print(string.format("\n%d개 통과, %d개 실패, 확인 %d가지, %.1f초", passed, failed, checks, os.clock() - started))
	stdio.write("")
	if failed > 0 then
		process.exit(1)
	end
end

Check.Sim = Sim

return Check
