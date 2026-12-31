--!strict
-- 서버와 화면이 주고받는 통신 창구. 실제 RemoteEvent 는 ReplicatedStorage.Remotes 폴더에 미리 만들어져 있다.
--   화면 -> 서버: Ready(화면이 준비됐다), Report("cell", 칸, 문) / Report("trap", 칸, 결과), Again(다시)
--   서버 -> 화면: State(판 전체), Event(사건 묶음)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = ReplicatedStorage:WaitForChild("Remotes")

local function event(name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

return {
	Ready = event("Ready"),
	Report = event("Report"),
	Again = event("Again"),
	State = event("State"),
	Event = event("Event"),
}
