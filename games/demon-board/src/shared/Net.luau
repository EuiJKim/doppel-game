--!strict
-- 서버와 화면이 주고받는 통신 창구. 실제 RemoteEvent 는 ReplicatedStorage.Remotes 폴더에 미리 만들어져 있다.
--   화면 -> 서버
--     Ready()                 화면이 준비됐다. 서버가 Sync 와 Snapshot 을 보내 준다
--     Cmd(이름, a, b)          "place" 종류 칸 / "upgrade" 칸 / "sell" 칸 / "ready" / "card" 몇째 / "again"
--                             "cursor" 칸 / "tree" 칸id / "equip" 꾸미기id / "buy" 꾸미기id / "guide"
--   서버 -> 화면
--     Sync(내 저장 자료)        기억 조각, 강화 나무, 판 수 …
--     Snapshot(판 전체)        들어왔을 때, 새 판이 시작할 때 한 번
--     Tick(틱, 사건들, 내 골드)  바뀐 것만. 한 틱(0.1초)에 많아야 한 번
--     Notice(글)               알림

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = ReplicatedStorage:WaitForChild("Remotes")

local function event(name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

return {
	Ready = event("Ready"),
	Cmd = event("Cmd"),
	Sync = event("Sync"),
	Snapshot = event("Snapshot"),
	Tick = event("Tick"),
	Notice = event("Notice"),
}
