--!strict
-- 서버와 화면이 주고받는 통신 창구. 실제 RemoteEvent 는 ReplicatedStorage.Remotes 폴더에 미리 만들어져 있다.
--   화면 -> 서버: Ready(준비됐다), Hold(장치를 잡았다/놓았다), Press(장치를 한 번 눌렀다), Action(꾸미기 등)
--   서버 -> 화면: Sync(내 저장 자료), Book(책 상태 전체), Event(구겨짐·스티커 같은 한 번의 사건), Notice(알림 글)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = ReplicatedStorage:WaitForChild("Remotes")

local function event(name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

return {
	Ready = event("Ready"),
	Hold = event("Hold"),
	Press = event("Press"),
	Action = event("Action"),
	Sync = event("Sync"),
	Book = event("Book"),
	Event = event("Event"),
	Notice = event("Notice"),
}
