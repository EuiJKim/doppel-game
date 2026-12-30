# 로블록스에서 2D 게임 만들기

조사일 2026-12-30. 「확인」은 공식 문서나 직접 실행으로 확인한 것, 「미확인」은 경험칙·추정이다.
출처 경로는 [creator-docs](https://github.com/Roblox/creator-docs/tree/main/content/en-us)의 `content/en-us/` 아래 경로다(확인한 커밋 `5446682`).
로블록스 스튜디오에서 실행해 본 것은 없다.

## 먼저 고르기

| 만들 것 | 추천 방식 | 이유 |
|---|---|---|
| 플랫포머, 벨트스크롤, 물리 퍼즐, 여럿이 뛰는 2D | **B. 3D 엔진을 2D처럼** | 충돌·캐릭터·복제를 엔진이 한다 |
| 2D 캐릭터 + 3D 배경(2.5D) RPG | **B + BillboardGui 스프라이트** | 조명과 깊이를 3D가 만들어 준다 |
| 카드, 오토배틀러, 매치 퍼즐, 단어, 방치형 | **A. ScreenGui** | 움직이는 물체가 적고 글자·버튼이 많다 |
| 리듬 | **A. ScreenGui** + 새 오디오 API | 노트 수가 적고 시간만 정확하면 된다 |
| 탄막, 파티클 수백 개 | **B**, 또는 시험 후 C | ImageLabel 수백 개를 매 프레임 옮기는 것은 위험하다 「미확인」 |
| 파괴되는 지형, 그림 판, 안개 지도, 픽셀 연출 | **C. EditableImage** 를 A나 B 위에 얹기 | 픽셀 단위로 바꿀 수 있는 것은 이것뿐이다 |
| 게임 속 오락기·간판·책 | **D. SurfaceGui** | 3D 세계 안에 2D 화면을 붙인다 |

**기본값은 B다.** 로블록스 공식 영상도 순수 UI로 2D 엔진을 만들어 본 뒤, 3D 엔진을 쓰고 보이는 것만 2D로 만드는 쪽이 훨씬 쉽다고 말한다. 「확인: videos/how-to-make-a-2-5d-game-on-roblox.md」

## 지금 출시에 쓸 수 있는 것과 없는 것 (2026-12-30)

| 기능 | 상태 | 할 일 |
|---|---|---|
| 직교 카메라 `Camera.ProjectionType = Orthographic` | 스튜디오 베타. **공개 게임에서는 못 쓴다** | 낮은 시야각으로 대신한다. 전환은 한 함수에 모아 둔다 |
| `AnimatedImage` 에셋 + `AnimationPlayer` (Aseprite·GIF 가져오기) | 베타. **이것을 쓰는 게임은 공개할 수 없다** | 스프라이트 시트 + `ImageRectOffset` 으로 만든다 |
| `EditableImage` | 공개 게임에서는 기본으로 막혀 있다 | 게임 설정에서 Mesh / Image APIs 를 켜고 약관을 읽는다 |
| `PlaneConstraint` 로 2D 물리 | 공식 안내서가 있다. 베타 표시 없음 | 바로 쓴다 |

「확인: workspace/camera/index.md, ui/animated-images.md, reference/engine/classes/EditableImage.yaml, physics/2d-physics.md」
출시 전에 두 베타의 상태를 다시 확인한다. 풀리면 이 문서의 답이 바뀐다.

---

## A. ScreenGui + ImageLabel

### 스프라이트 시트
- `ImageRectOffset`(왼쪽 위에서 몇 픽셀)과 `ImageRectSize`(칸 크기)로 시트의 한 칸만 보인다. `ImageRectSize` 의 한쪽이 0이면 그림 전체가 나온다. 「확인: ImageLabel.yaml」
- 픽셀 아트는 `ResampleMode = Pixelated`. 기본값은 부드럽게 번진다. 「확인: ImageLabel.yaml」
- 시트는 1024×1024 이하로 만든다. 공식 문서끼리 최대치가 다르게 적혀 있다(4096과 1024가 함께 나온다). 어느 쪽이든 안전한 크기를 쓴다. 「확인: art/modeling/texture-specifications.md」
- 메모리는 파일 크기가 아니라 **픽셀 수**로 정해진다. 「확인: performance-optimization/improve.md」
- 칸 사이에 1~2픽셀 여백을 두고 가장자리 색을 번지게 칠한다. 옆 칸이 새어 보이는 일을 막는다. 「미확인: 일반 2D 관행」
- 첫 화면에 쓰는 시트는 `ContentProvider:PreloadAsync` 로 먼저 받는다. 안 하면 첫 동작에서 빈칸이 보일 수 있다. 「API 존재 확인 / 빈칸 현상 미확인」

### 그리는 순서
- `ZIndex` 가 큰 것이 위에 그려진다. 0, 100, 200처럼 띄어 쓰라고 공식 문서가 권한다. 「확인: GuiObject.yaml」
- `ZIndexBehavior = Sibling` 으로 두고 레이어마다 Frame을 나눈다: 배경 → 지형 → 물체 → 캐릭터 → 효과 → HUD.
- 위에서 보는 게임은 발 위치 y를 `ZIndex` 로 쓴다.

### 해상도 대응
1. 게임 화면은 **가상 해상도**(예: 640×360)로 계산한다. 규칙은 픽셀이 아니라 가상 좌표만 안다.
2. 게임 틀 Frame에 `UIAspectRatioConstraint` 16:9. 남는 곳은 배경 그림으로 채운다.
3. 틀 안의 배율은 `UIScale` 하나로 맞춘다. 픽셀 아트는 정수배일 때만 고르게 보인다.
4. 배경용 ScreenGui 만 `ScreenInsets = None`. 버튼이 있는 것은 기본값(CoreUISafeInsets)을 둔다. 기본값이 로블록스 상단 버튼과 카메라 홈을 피한다. 「확인: ScreenGui.yaml」
5. 넓은 화면에서 더 멀리 보이면 대전 게임은 불공평해진다. 보이는 가상 넓이를 고정한다.

### CanvasGroup
- 자식 전체를 한 장으로 합쳐 색·투명도를 준다. 창 전환, 카드 뒤집기, 기절 표시에 좋다.
- 추가 텍스처 메모리를 쓴다. 한도를 넘으면 **빈 텍스처**로 나온다. 크기가 계속 바뀌면 텍스처를 새로 만든다. 「확인: CanvasGroup.yaml」
- 그래서 캐릭터마다 붙이지 않는다. 화면에 몇 개만, 크기를 고정해 쓴다.

**장점**: 글자·버튼·배치 도구가 좋다. 3D를 거의 안 쓴다.
**단점**: 충돌·물리·복제를 모두 직접 만든다. 아바타가 화면에 없으니 로블록스다운 맛이 줄어든다.

## B. 3D 엔진을 2D처럼

### 카메라
`CameraType = Scriptable` 로 두고 매 프레임 `CFrame` 과 `Focus` 를 바꾼다. 「확인: workspace/camera/index.md」
시야각(`FieldOfView`)은 1~120도이고 세로 기준이 기본이다. 「확인: Camera.yaml, 같은 문서」

거리 = (보일 세로 길이 ÷ 2) ÷ tan(시야각 ÷ 2). 세로 40스터드를 담을 때 「계산」:

| 시야각 | 카메라 거리 | 10스터드 뒤 물체의 크기 |
|---|---|---|
| 70 | 29 | 74% |
| 30 | 75 | 88% |
| 10 | 229 | 96% |
| 5 | 458 | 98% |
| 2 | 1,146 | 99% |

**추천 시작값은 10도다.** 가장 낮은 그래픽 단계에서 보장되는 그리기 거리는 최소 500스터드다. 「확인: performance-optimization/design.md」 2도로 낮추면 약한 휴대전화에서 화면이 비어 버릴 수 있다. 「계산에서 나온 추정, 기기 시험 필요」

함께 볼 것:
- 안개(Atmosphere)는 거리에 따라 짙어진다. 카메라가 멀어지면 끄거나 줄인다.
- `SurfaceGui.MaxDistance` 기본값은 1000이다. 「확인: SurfaceGui.yaml」
- 스트리밍 기준은 카메라가 아니라 캐릭터(복제 중심)다. 「확인: workspace/streaming/index.md」 캐릭터 없이 카메라만 움직이면 `ReplicationFocus` 를 옮긴다.
- 소리는 듣는 위치가 카메라면 너무 작게 들린다. 듣는 위치를 캐릭터로 바꾼다. 「미확인」

### 2D 물리: `PlaneConstraint`
- 한 부착점(PlaneNormal)을 세우고 모든 물체를 그 평면에 묶는다. 중력·마찰·관절·캐릭터가 그대로 작동한다.
- 옆모습: PlaneNormal 방향 `0, -90, 0`. 위에서 보기: `0, 0, 90`.
- 상자처럼 구르는 물체는 `AlignOrientation`(PrimaryAxisParallel, RigidityEnabled)도 붙인다. **아바타에는 붙이지 않는다.** 좌우로 돌 수 없게 된다.
- 아바타는 `CharacterAdded` 때마다 서버에서 다시 묶는다.
- 그림은 투명한 파트에 붙이고, 파트 모양을 그림 윤곽에 가깝게 둔다.

「확인: physics/2d-physics.md」

### 2.5D 스프라이트
캐릭터는 투명하게 두고 `HumanoidRootPart` 에 `BillboardGui` + `ImageLabel` 을 붙인다. 걷기·뛰기·충돌은 투명한 캐릭터가 한다. 「확인: videos/how-to-make-a-2-5d-game-on-roblox.md」
`BillboardGui` 크기는 스터드 단위(Scale)로 준다. 픽셀(Offset)로 주면 카메라 거리와 상관없이 같은 크기로 보인다.

**장점**: 멀티플레이와 물리가 거의 공짜다. 아바타를 그대로 쓸 수 있다.
**단점**: 픽셀이 딱 맞지 않는다. 기본 캐릭터는 정밀 플랫포머에 둔하다(코요테 시간 등을 따로 넣어야 한다).

## C. EditableImage

「확인: EditableImage.yaml, AssetService.yaml」
- 최대 1024×1024, 기본 512×512. 만든 뒤 크기를 못 바꾼다.
- 픽셀은 RGBA 4바이트다. 1024×1024 한 장은 4MB, 256×144는 약 0.14MB다(계산).
- **화면에는 한 프레임에 한 장만 갱신된다.** 세 장을 바꾸면 세 프레임이 걸린다. 그래서 움직이는 그림은 한 장에 모은다.
- 기기마다 메모리 예산이 있고, 넘으면 만들기가 `nil` 을 돌려준다. **`nil` 일 때 보여 줄 대체 화면을 반드시 만든다.**
- 다 그린 그림은 `CreateDataModelContentAsync` 로 굳히고 원본은 `Destroy` 한다.
- 불러올 수 있는 그림은 게임 주인이 소유하거나 공유받은 것 등으로 제한된다.
- `WritePixelsBuffer` 로 바뀐 사각형만 보낸다. 매 프레임 전체를 쓰지 않는다.

**등급 함정**: 이용자가 자유롭게 그린 그림을 다른 사람이 볼 수 있으면 "자유 창작"이다. 잠깐 보여도 해당한다. 그러면 **만 16세 이상만** 들어올 수 있다. 「확인: production/promotion/content-ratings.md」 정해진 3D 부품을 조립하는 것은 해당하지 않는다. 그림 놀이는 도장·조각 맞추기로 바꾼다.

**어울리는 것**: 지형 파기, 안개 지도, 절차적 무늬, 화면 전환. **안 어울리는 것**: 게임 전체를 직접 그리기.

## D. SurfaceGui
- 파트 한 면에 2D 화면을 붙인다. `PixelsPerStud` 가 높고 면이 크면 느려진다. 「확인: SurfaceGui.yaml」
- 여러 사람이 같은 화면을 볼 수 있다. 서버는 상태만 보내고, 화면은 각자 그린다.
- 버튼을 쓸 때는 멀리서 눌렀는지 서버가 거리를 다시 잰다.

---

## 입력

- 새로 만들면 **Input Action System**(`InputContext` → `InputAction` → `InputBinding`)을 쓴다. 키보드·터치·게임패드를 한 동작에 묶는다. 서버 권위 모드에서는 필수다. 「확인: input/input-action-system.md, projects/server-authority/index.md」
- 규칙은 `MoveX(-1~1)`, `JumpPressed`, `Aim(가상 좌표)`만 받게 한다. 기기 종류를 몰라야 한다.
- 옆모습 2D의 휴대전화 기본: 왼쪽 엄지 좌우, 오른쪽 엄지 점프·행동 하나. 버튼이 셋을 넘으면 설계를 줄인다.
- 메뉴를 열면 놀이용 컨텍스트를 끈다.

## 충돌을 직접 계산할 때

방식 A에서 쓰는 최소 상자 충돌이다. 고정 간격, 축 분리, 뚫림 방지, 코요테 시간, 점프 미리 누르기가 들어 있다.
「확인: Lune 0.11.2로 실행. 착지, 벽, 초속 24,000픽셀에서도 얇은 벽을 뚫지 않기, 코요테(3프레임 뒤 됨, 8프레임 뒤 안 됨), 미리 누르기, 시트 칸 계산을 통과」

```luau
--!strict
-- 화면 좌표(y가 아래로 커짐). 상자는 왼쪽 위 (x, y) 와 너비 w, 높이 h.
export type Box = { x: number, y: number, w: number, h: number }
export type Body = Box & { vx: number, vy: number, grounded: boolean, coyote: number, buffer: number }

local Body2D = {}

Body2D.STEP = 1 / 60
Body2D.GRAVITY = 2400 -- 픽셀/초²
Body2D.JUMP = 900 -- 픽셀/초
Body2D.MAX_FALL = 1500
Body2D.COYOTE = 0.08 -- 발판을 떠난 뒤에도 뛸 수 있는 시간
Body2D.BUFFER = 0.10 -- 땅에 닿기 전에 누른 점프를 기억하는 시간

local function overlaps(a: Box, b: Box): boolean
	return a.x < b.x + b.w and a.x + a.w > b.x and a.y < b.y + b.h and a.y + a.h > b.y
end

-- 한 축씩 옮기고 밀어낸다. 한 번에 옮기는 거리를 상자 절반보다 작게 쪼개 뚫림을 막는다.
local function moveAxis(body: Body, solids: { Box }, dx: number, dy: number): boolean
	local distance = math.abs(dx) + math.abs(dy)
	local pieces = math.max(1, math.ceil(distance / (math.min(body.w, body.h) / 2)))
	for _ = 1, pieces do
		body.x += dx / pieces
		body.y += dy / pieces
		for _, solid in solids do
			if overlaps(body, solid) then
				if dx > 0 then
					body.x = solid.x - body.w
				elseif dx < 0 then
					body.x = solid.x + solid.w
				elseif dy > 0 then
					body.y = solid.y - body.h
				else
					body.y = solid.y + solid.h
				end
				return true
			end
		end
	end
	return false
end

function Body2D.step(body: Body, solids: { Box }, moveX: number, jumpPressed: boolean)
	local dt = Body2D.STEP
	body.vx = moveX
	body.coyote = if body.grounded then Body2D.COYOTE else math.max(0, body.coyote - dt)
	body.buffer = if jumpPressed then Body2D.BUFFER else math.max(0, body.buffer - dt)
	if body.buffer > 0 and body.coyote > 0 then
		body.vy = -Body2D.JUMP
		body.buffer, body.coyote = 0, 0
	end
	body.vy = math.min(Body2D.MAX_FALL, body.vy + Body2D.GRAVITY * dt)
	if moveAxis(body, solids, body.vx * dt, 0) then
		body.vx = 0
	end
	local falling = body.vy > 0
	local hit = moveAxis(body, solids, 0, body.vy * dt)
	body.grounded = hit and falling
	if hit then
		body.vy = 0
	end
end

-- 시트의 n번째 칸(0부터)의 왼쪽 위 좌표. ImageRectOffset 에 넣는다.
function Body2D.frameOffset(index: number, columns: number, cellW: number, cellH: number): (number, number)
	return (index % columns) * cellW, (index // columns) * cellH
end

return Body2D
```

- 매 프레임 `dt` 를 모아 `STEP` 만큼씩 돌리고, 남은 시간으로 이전 위치와 현재 위치 사이를 그린다. 한 프레임에 최대 5번까지만 돌린다(느린 기기가 더 느려지는 것을 막는다).
- 물체 100개 × 상자 500개를 전부 비교하면 이 개발용 컴퓨터의 Lune에서 한 프레임 약 2.8ms였다. 60FPS 예산은 16.7ms다. 휴대전화는 이보다 느리다. 격자(예: 64픽셀 칸)로 나눠 가까운 것만 비교한다.
- 한쪽에서만 막는 발판: 떨어지는 중이고 **직전 발 위치가 발판 위**였을 때만 막는다.

## 여럿이 할 때 (방식 A)

| 게임 | 방법 |
|---|---|
| 카드, 퍼즐, 턴제 | 고른 것만 `RemoteEvent` 로 보내고 서버가 결과를 계산한다 |
| 협동 실시간 | 자기 몸은 즉시 움직이고, 위치를 초당 10~20번 `UnreliableRemoteEvent` 로 보낸다. 서버가 속도와 벽을 검사한다 |
| 대전 실시간 | 방식 B + 서버 권위 모드로 바꾼다. UI로 직접 만들지 않는다 |

## 성능: 알려진 숫자와 재는 법

ImageLabel을 몇 개까지 써도 되는지는 공식 숫자를 찾지 못했다. 「미확인」 아래처럼 **직접 잰다**.

1. 기준 기기를 정한다. 일반적인 게임 이용자의 약 65%가 안드로이드이고, 그중 약 60%는 램이 2~4GB다. 「확인: performance-optimization/test-on-hardware.md」
2. 움직이는 ImageLabel을 50 → 100 → 200 → 400개로 늘리며 프레임 시간을 적는다.
3. 같은 장면을 방식 B로도 만들어 비교한다.
4. 공식 예시 한도는 그리기 호출 1,000회, 삼각형 100만 개다. 모든 기기의 보장이 아니라 예시다. 「확인: performance-optimization/design.md」

항상 지킬 것:
- [ ] 라벨을 매번 만들고 지우지 않는다. 미리 만들어 돌려쓴다.
- [ ] 화면 밖 물체는 `Visible = false`.
- [ ] 반투명을 겹치지 않는다(공식 문서도 0과 1 사이 투명도를 피하라고 한다).
- [ ] 값이 바뀐 것만 속성을 쓴다.
- [ ] 시트를 합쳐 텍스처 수를 줄인다.

## 시작 전 점검표

- [ ] 방식 A와 B 중 무엇인지, 왜인지 한 줄로 썼다
- [ ] 베타 기능에 기대지 않는다
- [ ] 게임 규칙이 화면 코드와 나뉘어 Lune에서 시험된다
- [ ] 휴대전화 세로가 아닌 **가로** 화면에서 엄지가 중요한 것을 가리지 않는다
- [ ] 다른 사람이 화면에 보인다(아바타 얼굴이라도 넣는다)
- [ ] EditableImage 실패 시 대체 화면이 있다
