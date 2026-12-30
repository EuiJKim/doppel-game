--!nonstrict
-- 엔진 전역을 한곳에 모은다. 다른 모듈은 Instance, CFrame 같은 전역을 직접 쓰지 않고 이 표를 거친다.
-- 까닭: Lune 시험에서 이 표의 칸을 흉내 엔진으로 바꿔 끼울 수 있다. 실제 게임에서는 진짜 전역이 그대로 들어간다.

local Engine = {
	Instance = Instance,
	CFrame = CFrame,
	Vector3 = Vector3,
	Vector2 = Vector2,
	Color3 = Color3,
	Enum = Enum,
	Content = Content,
	AssetService = nil :: any,
	RunService = nil :: any,
}

if game then
	Engine.AssetService = game:GetService("AssetService")
	Engine.RunService = game:GetService("RunService")
end

return Engine
