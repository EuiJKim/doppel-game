# mosaic v1 — 색 사각형 모자이크 형식

그림을 올리지(업로드) 않고 게임에 넣는 방법이다. 그림 한 장을 색 사각형 목록으로 적는다.
게임은 사각형마다 `Frame` 하나를 놓으면 된다. 만드는 도구는 `mosaic.py` 다.

## 모양

```lua
-- stylua: ignore
return {
	format = "mosaic",
	version = 1,
	name = "EnemyGrunt",
	w = 16,                          -- 칸 수(가로)
	h = 16,                          -- 칸 수(세로)
	palette = { { 18, 12, 28 }, { 196, 38, 58 } },   -- 색(r, g, b 0~255). 번호는 1부터
	frames = {                       -- 프레임마다 정수 목록 하나
		{ 3,0,2,1,1, 2,1,4,2,2 },    -- 다섯 개씩: x, y, w, h, 색번호
		{ 3,1,2,1,1, 2,2,4,2,2 },
	},
	fps = 4,                         -- 프레임이 둘 이상일 때만 있다
	tags = { "enemy" },              -- 없을 수 있다
}
```

## 규칙

- 좌표는 칸 단위다. 왼쪽 위가 (0, 0), y 는 아래로 간다.
- 사각형은 그림 안에 있다: `0 <= x`, `x + w <= 그림의 w` (y 도 같다). `w, h >= 1`.
- 투명한 칸에는 사각형이 없다.
- `palette` 에는 그 그림이 실제로 쓰는 색만 있다. 그래서 색번호는 그림마다 다르다.
- 기본 방법(`best`)으로 만든 사각형은 서로 겹치지 않는다. 그리는 순서가 상관없다.
- `layered` 로 만든 것은 겹친다. **적힌 순서대로** 그려야 한다(뒤의 것이 위). 사각형 수는 더 적다.
  어느 쪽으로 만들었든, 적힌 순서대로 그리면 항상 맞다.
- 머리의 `-- stylua: ignore` 는 지우지 않는다. 형식 도구가 긴 줄을 펼치면 파일이 몇 배로 커진다.
- 파일은 도구가 만든다. 손으로 고치지 않는다.

## 게임에서 그리기 (Luau 어림)

```lua
local function draw(sprite, frameIndex, parent, cell)   -- cell: 한 칸의 화면 크기(px)
	local f = sprite.frames[frameIndex]
	for i = 1, #f, 5 do
		local c = sprite.palette[f[i + 4]]
		local r = Instance.new("Frame")
		r.BorderSizePixel = 0
		r.BackgroundColor3 = Color3.fromRGB(c[1], c[2], c[3])
		r.Position = UDim2.fromOffset(f[i] * cell, f[i + 1] * cell)
		r.Size = UDim2.fromOffset(f[i + 2] * cell, f[i + 3] * cell)
		r.Parent = parent
	end
end
```

「미확인」 이 Luau 는 로블록스 스튜디오에서 돌려 보지 못했다. 같은 계산을 파이썬(`mosaic.render`)으로 해서 그림이 맞는 것은 확인했다.

## 크기 어림

- 사각형 하나가 `Frame` 하나다. 화면에 한 번에 놓이는 수는 "프레임 가운데 가장 많은 사각형 수"다(`Sprite.rect_count()`).
- 「확인」 실제 예(게임 한 편의 그림 82종, 프레임 95장): 16×16 은 5~60개, 24×24 는 110개쯤, 48×48 초상은 270~300개.
