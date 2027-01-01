--!strict
-- 서버와 클라이언트가 주고받는 통신 창구. 실제 RemoteEvent는 ReplicatedStorage.Remotes 폴더에 미리 만들어져 있다.
--   클라이언트 -> 서버: Ready(준비됐다), Shoot(화살 한 발), Action(강화/장착/구매 요청)
--   서버 -> 클라이언트: Sync(내 상태 전체), Hit(한 번 쏜 결과 표, Types.ShotResult), Loot(보스가 떨어뜨린 것), Notice(알림 글), Giant(거인의 소식, Types.GiantNews)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = ReplicatedStorage:WaitForChild("Remotes")

local function event(name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

return {
	Ready = event("Ready"),
	Shoot = event("Shoot"),
	Action = event("Action"),
	Sync = event("Sync"),
	Hit = event("Hit"),
	Loot = event("Loot"),
	Notice = event("Notice"),
	Giant = event("Giant"),
}
