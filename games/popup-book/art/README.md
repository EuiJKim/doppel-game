# 팝업북 원정대 — 미술 자료

색종이 팝업북 그림체의 조각, 종이 용, 스티커, 썸네일을 만드는 곳이다.
모든 모양은 로블록스 기본 파트(상자·쐐기·원기둥)의 조합이다. 올리는(업로드) 파일이 없다.

근거 표시: 「확인」은 이 폴더의 도구를 직접 돌려 본 것, 「미확인」은 확인하지 못한 것이다.
로블록스 스튜디오가 없어서 **엔진 안의 모습은 모두 「미확인」**이다. 미리보기 그림은 블렌더 Cycles 로 그린 어림이다.

## 다시 만드는 법

저장소 뿌리에서 실행한다.

```bash
export PYTHONPATH=asset-studio
PY=asset-studio/.venv/bin/python
A=games/popup-book/art

$PY $A/pieces.py            # 조각 53종 -> src/shared/Pieces/*.luau, art/pieces.json
$PY $A/check_pieces.py      # 크기·원점·파트 수·딛는 면·stylua 검사
$PY $A/preview_pieces.py    # docs/preview/pieces_*.jpg (약 40초)
$PY $A/dragon.py --gif      # 용 골격·동작 -> Pieces/DragonRig.luau, DragonAnims/*.luau, docs/preview/dragon_*.gif (약 3분)
$PY $A/mosaic.py            # 스티커 모자이크 -> src/shared/Stickers/*.luau, docs/preview/stickers.jpg
$PY $A/make_draft_scene.py  # 임시 장면 -> art/scenes_draft/*.json
$PY $A/render_scene.py $A/scenes_draft                 # 장면 그림 -> docs/preview/<이름>.jpg
$PY $A/render_scene.py games/popup-book/docs/scenes    # 게임 쪽이 내보낸 장면을 모두 그린다
```

그림을 새로 뽑을 때만(API 호출이 든다): `cd $A && ../../../asset-studio/.venv/bin/python ../../../asset-studio/image/batch.py stickers.yaml`

## 파일

| 파일 | 하는 일 |
|---|---|
| `pieces.py` | 조각 전부. 조각마다 함수 하나. `Paper` 가 색종이 그리기 도구다(사각형, 삼각형, 원판, 별, 띠) |
| `check_pieces.py` | 조각 검사 |
| `preview_pieces.py` | 조각 모아 보기 그림 |
| `render_scene.py` | 장면 JSON 을 그린다(접힌 각도가 든 cf 그대로) |
| `make_draft_scene.py`, `scenes_draft/` | 손으로 짠 1쪽 임시 장면(선 모습, 55도 접힌 모습) |
| `dragon.py`, `dragon_rig.json`, `dragon_lint.json` | 종이 용의 골격과 동작, 검사 결과 |
| `stickers.yaml`, `stickers_src/`, `mosaic.py`, `stickers.json` | 스티커 그림 주문서, 그림 사본(256 화소), 모자이크 도구, 숫자 |
| `store/` | 게임 썸네일(1920×1080)과 아이콘(512×512) |
| `concept.yaml`, `kits/popup-kit.json` | 컨셉 그림 주문서와 그림체 키트(이 작업 전에 있던 것) |
| `out/` | 생성 그림 원본. git 에 넣지 않는다 |

## 조각의 약속

- 원점은 접는 선의 가운데, y=0 이 쪽 표면, 앞면이 +Z. 「확인」 `check_pieces.py` 가 조각마다 본다.
- 예외 넷: `WindmillBlades` 는 가운데가 원점. `DragonWing` 은 x=0 이 뿌리(+X 로 뻗는다). `PaperPlane` 은 코가 -Z.
  `PageSheet`·`BookCover`·`Desk` 는 책 좌표 그대로다(셋을 같은 자리에 놓으면 쪽 윗면이 y=0, 표지와 책상이 그 아래 쌓인다).
- 재질은 모두 SmoothPlastic. CornerWedge 는 쓰지 않았다(엔진에서 방향을 확인하지 못한 도형이라서).
- 충돌: 딛는 조각에서 이름이 `Solid` 로 시작하는 파트만 `canCollide=true`. 나머지는 모두 false.
  얇은 종이(문, 성벽 등)로 길을 막으려면 게임 쪽에서 보이지 않는 벽을 따로 둔다.
- 불빛 파트의 이름은 `Glow` 다(Lantern, Lighthouse, 성의 창문, DeskLamp). 게임이 켜고 끌 때 이 이름으로 찾는다.
- 같은 겹의 종이는 z 를 0.004 씩 밀어 두었다. 면이 정확히 겹치면 깜빡거리기 때문이다. 「확인」 미리보기에서 검은 얼룩이 사라졌다.
- Luau 모듈은 파트 하나를 한 줄에 두려고 `-- stylua: ignore` 를 달았다. 「확인」 `stylua --check` 통과.

### 조각 표 (53종, 파트 698개)

| 이름 | 크기 X × Y × Z | 파트 | 딛는가 | 비고 |
|---|---|---|---|---|
| PullTab | 6 × 1 × 8 | 6 |  | 쪽에 누운 손잡이. 화살표가 +Z(당기는 쪽)를 본다 |
| TurnTab | 16 × 1 × 12 | 6 |  | 쪽 귀퉁이의 넘김 탭. 화살표가 +X 를 본다 |
| FlapLid | 6 × 7.4 × 1.67 | 7 |  | 들추는 덮개 |
| StringHandle | 3 × 8 × 0.82 | 6 |  | 당기는 줄 |
| StickerStar | 3 × 3 × 1.2 | 13 |  | 숨은 스티커 |
| PaperPlane | 10 × 3.09 × 12 | 9 | 예 | 코가 -Z. 윗면에 선다 |
| Signpost | 4 × 7 × 1.62 | 9 |  | 길잡이 팻말 |
| PineS | 8 × 14 × 1.31 | 10 |  |  |
| PineL | 12 × 22 × 1.32 | 12 |  |  |
| RoundTree | 12 × 16 × 1.68 | 14 |  | 산호색 잎의 둥근 나무 |
| Bush | 8 × 5 × 1.84 | 11 |  |  |
| Rock | 8 × 6 × 1.33 | 14 |  |  |
| Flower | 2.83 × 4.01 × 1.67 | 8 |  |  |
| LogBridge | 8 × 1 × 22 | 8 | 예 | 통나무 다리. 길이가 Z |
| Gate | 20 × 18 × 1.75 | 37 |  | 문 구멍 8×12 (x -4~4, y 0~12) |
| GateDoor | 8 × 12 × 1.88 | 9 |  | Gate 의 구멍에 맞는 문 |
| Key | 2 × 4 × 1.18 | 6 |  |  |
| Hill | 44 × 12 × 24.36 | 21 | 예 | 계단식 언덕. 단 높이 4, 뒤쪽(-Z)이 맞춰져 앞에서 오른다 |
| WindmillBody | 14 × 30 × 1.69 | 19 |  | 날개 축 자리는 (0, 21.5, +1) |
| WindmillBlades | 26 × 26 × 1.65 | 30 |  | 가운데가 원점. z 축으로 돌린다 |
| Cloud | 16 × 7 × 0.88 | 9 |  |  |
| CloudBridge | 20 × 2 × 8 | 8 | 예 | 구름 다리. 윗면 y=2 |
| Sheep | 5 × 4 × 1.63 | 8 |  |  |
| Fence | 12 × 4 × 1.29 | 14 |  |  |
| DayNightWheel | 18 × 1.07 × 18 | 34 |  | 쪽에 누운 돌림판. y 축으로 돌린다. 왼쪽(-X)이 낮, 오른쪽이 밤 |
| Sun | 8 × 8 × 1.62 | 7 |  |  |
| Moon | 8 × 8 × 1.62 | 6 |  | 남색 원판 위의 초승달 |
| WaveStrip | 44 × 5.5 × 1.76 | 29 |  | 옆으로 미는 파도 띠 |
| Lighthouse | 12 × 38 × 1.69 | 21 |  |  |
| Boat | 12 × 9 × 8.21 | 14 | 예 | 갑판 윗면 y=2.9 |
| Seagull | 3.96 × 2.91 × 1.6 | 11 |  | 철사 끝의 갈매기 |
| RockIsland | 20 × 8 × 16.35 | 18 | 예 | 아래 단 윗면 y=4(앞쪽), 위 단 윗면 y=8(뒤쪽) |
| Pier | 18 × 3 × 8 | 13 | 예 | 부두. 윗면 y=3 |
| CastleWall | 32 × 18 × 1.57 | 24 |  |  |
| CastleTower | 10 × 30 × 1.54 | 18 |  |  |
| CastleGate | 16 × 18 × 1.36 | 19 |  | 문 구멍 8×12 (x -4~4, y 0~12) |
| Drawbridge | 8 × 1 × 20 | 8 | 예 | 도개교. 길이가 Z. 줄 고리는 +Z 끝 |
| Lantern | 3 × 5 × 1.61 | 9 |  | 불빛 파트 이름은 Glow |
| HangingStar | 3.01 × 2.86 × 0.8 | 12 |  | 실에 매달린 별 |
| WindowFlap | 5 × 6 × 1.27 | 7 |  | 들추는 창문 덮개 |
| Banner | 4.2 × 10 × 1.62 | 9 |  |  |
| CrenelStep | 16 × 8 × 8.23 | 10 | 예 | 성벽 발판. 윗면 y=8 |
| DragonHead | 14 × 12 × 15.8 | 38 |  | 코가 +Z. 목 관절 자리는 (0, 1, -3.5) |
| DragonNeck | 7.6 × 8 × 8 | 9 |  | 주름 마디. 아래가 관절, 위(0,8,0)에 다음 마디 |
| DragonBody | 12 × 12 × 12 | 13 |  | 주름 몸통. 붙임점 Neck, WingL, WingR, Tail |
| DragonWing | 22.3 × 16.07 × 0.74 | 16 |  | 오른쪽 날개. x=0 이 뿌리, +X 로 뻗는다. 앞뒤가 같아서 y 축으로 180도 돌리면 왼쪽 날개 |
| DragonTail | 6 × 6.05 × 14 | 13 |  | 꼬리 끝 마디. 앞(+Z 끝)이 관절, -Z 로 가늘어진다 |
| DragonTab | 6 × 1.01 × 7 | 6 |  | 용 몸에 달린 당김 탭. 눕힌 모양, 화살표가 +Z |
| SlamShadow | 14 × 0.21 × 14 | 2 |  | 내려찍기 예고 그림자 |
| PageSheet | 160 × 1 × 110 | 5 | 예 | 윗면 y=0. 책등은 x=0 |
| BookCover | 174 × 2.08 × 124 | 10 | 예 | 윗면 y=-1 (쪽 종이 바로 아래) |
| Desk | 400 × 4.04 × 300 | 6 | 예 | 윗면 y=-3 (표지 바로 아래) |
| DeskLamp | 30 × 60 × 30 | 17 |  | 책상 위의 등불. 불빛 파트 이름은 Glow |

모아 보기: `docs/preview/pieces_common_forest.jpg`, `pieces_windmill.jpg`, `pieces_sea_castle.jpg`, `pieces_dragon_env.jpg`.
「확인」 네 장과 임시 장면 두 장을 직접 열어 컨셉 그림과 견주었다.

## 종이 용

- 골격 `paper-dragon` (doppel-rig v1). 용은 +Z 를 본다. 원점은 몸통 바닥 가운데.
- 관절 9개: `Body` → `Neck1` → `Neck2` → `Neck3` → `Head`, `Body` → `WingR`·`WingL`, `Body` → `Tail1` → `Tail2`.
- 파트 이름: DragonBody, DragonNeck1~3, DragonHead, DragonWingR, DragonWingL, DragonTail1, DragonTail2.
- `src/shared/Pieces/DragonRig.luau` 는 "doppel-rig-rt" 표에 세 가지를 더했다.
  - 관절마다 `piece`(조각 이름), `pieceCFrame`(관절 틀에서 본 조각 원점, 숫자 12개), `pieceScale`.
    목 마디 셋과 `Tail1` 은 `DragonNeck` 을, 두 날개는 `DragonWing`(1.5배)을 쓴다. 왼쪽 날개는 관절의 휴지 회전이 y 축 180도다.
  - `fold = { order = {"Neck3","Neck2","Neck1"}, collapsed = 0.15, segmentLength = 8 }`: 탭을 당길 때마다 접히는 마디와 배율.
  - `anims`: 동작 이름 목록.
- 동작 자료는 doppel-anim v1 (`asset-studio/anim/README.md` 의 "구운 자료 형식"). 회전·위치·크기 트랙, `markers`, `phases` 가 있다.

| 동작 | 길이(초) | 검사 점수 | 바이트 | 마커 | 지적 |
|---|---|---|---|---|---|
| Idle | 4.0 | 100 | 3242 | - | 없음 |
| Slam | 2.7 | 97 | 6888 | Telegraph@0.0, ActiveStart@1.13, Hit@1.2, Impact@1.2, ActiveEnd@1.33, Cancel@1.75 | twinning |
| Wind | 3.1 | 100 | 9507 | InhaleStart@0.0, Blow@1.13, BlowStart@1.13, BlowEnd@2.33 | 없음 |
| FoldSegment1 | 1.0 | 100 | 4754 | FoldStart@0.1, Folded@0.3 | 없음 |
| FoldSegment2 | 1.0 | 100 | 4841 | FoldStart@0.1, Folded@0.3 | 없음 |
| FoldSegment3 | 1.0 | 100 | 4927 | FoldStart@0.1, Folded@0.3 | 없음 |
| FoldAway | 2.6 | 100 | 10540 | Tuck@0.3, Flat@1.75, Hidden@2.45 | 없음 |

- `Slam`: 타격 마커 `Hit` 가 1.2초다(`Impact` 도 같은 시각). 값은 머리가 닿는 자리(용 좌표 "x,y,z")다. 쉬는 구간은 phases 의 `recovery`.
- `Wind`: 내뿜기 시작이 `Blow`(= `BlowStart`), 끝이 `BlowEnd`. 바람은 +Z 로 분다. 쉬는 구간은 `recovery`.
- `FoldSegment1~3`: n 번째 탭을 당겼을 때. 목 마디 하나가 납작해지고 끝 자세를 유지한다(`holdLast`).
  접힘은 **크기 트랙**(관절 틀의 축별 배율)과 그 위 관절의 **위치 트랙**으로 담았다.
  `DragonNeck`·`DragonBody` 는 축에 맞춘 상자뿐이라 파트의 위치와 크기에 배율을 곱하면 된다(`dragon.py` 의 `posed_kit` 이 같은 계산을 한다).
- `FoldAway`: 목이 모두 접힌 모습에서 시작해 책등을 축으로 뒤로 눕고 쪽 아래로 가라앉는다. `Hidden` 마커에서 숨기면 된다.
- `Idle`: 4초 반복. 값이 쉬는 자세로부터의 차이뿐이라 접힌 자세 위에 덧입혀(additive) 틀 수 있다. 「미확인」 런타임에서 그렇게 틀어 보지는 않았다.
- 쓴 원칙 연산자: `anticipation`(Slam 의 움찔), `overlap`(왼쪽 날개를 늦춤), `follow_through`(날개), `drag`(꼬리), `squash_stretch`(Wind 의 몸통), `blend_pose` 로 지나침.
- 「확인」 구운 파일을 다시 읽어 원래 표본과 견주었다(오차 0.25도 이하). 「확인」 GIF 의 프레임을 뽑아 직접 보았다.
- 「미확인」 게임의 재생기(AnimPlayer cframe 모드)가 크기 트랙을 조각 묶음에 적용하는지는 게임 쪽 코드에 달렸다.
  적용하지 않으면 접힌 마디에 머리가 겹쳐 보인다.

## 스티커: 생성 그림을 올리지 않고 게임에 넣기

1. `stickers.yaml` 로 그림 15장을 만든다(gpt-image-2.6-flare, low, 1024×1024, 투명 배경, 키트 `popup-kit.json`). 호출 15회, 약 19초(8개 병렬). 「확인」
2. 후처리(투명 정리, 여백 자르기, 256 화소)한 것을 `stickers_src/` 에 옮겨 둔다(15장, 약 760KB).
3. `mosaic.py` 가 24×24 칸으로 줄이고, 색을 6개 이하로 줄이고, 같은 색 이웃을 큰 사각형으로 합친다. 사각형이 120개를 넘으면 색을 하나씩 줄인다.
4. 결과는 Luau 표다. 게임은 사각형마다 Frame 하나(또는 파트 하나)를 놓으면 된다.

자료 형식 (게임 쪽의 `tools/STICKER_FORMAT.md` 가 없어서 과제에 적힌 기본 형식을 썼다):

```lua
return { name = "Acorn", title = "도토리", page = 1, w = 24, h = 24, colors = 2,
  rects = { { x, y, w, h, r, g, b }, ... } }   -- 칸 단위, 왼쪽 위가 (0,0), y 는 아래로. 색은 0~255
```

| 쪽 | 이름 | 한글 이름 | 사각형 | 색 | 바이트 |
|---|---|---|---|---|---|
| 1 | Acorn | 도토리 | 25 | 2 | 1152 |
| 1 | Mushroom | 버섯 | 57 | 6 | 2209 |
| 1 | Fox | 여우 | 61 | 5 | 2373 |
| 2 | Sheep | 양 | 29 | 3 | 1308 |
| 2 | Sunflower | 해바라기 | 48 | 6 | 1941 |
| 2 | Windmill | 풍차 | 59 | 5 | 2315 |
| 3 | Shell | 조개 | 118 | 6 | 4302 |
| 3 | Anchor | 닻 | 49 | 4 | 1905 |
| 3 | Seagull | 갈매기 | 35 | 5 | 1525 |
| 4 | Crown | 왕관 | 43 | 4 | 1782 |
| 4 | Lantern | 등불 | 55 | 6 | 2134 |
| 4 | Shield | 방패 | 80 | 5 | 2945 |
| 5 | DragonScale | 용 비늘 | 82 | 6 | 3039 |
| 5 | Flame | 불꽃 | 72 | 5 | 2735 |
| 5 | PaperCrane | 종이학 | 59 | 6 | 2322 |

합계: 사각형 872개(평균 58개), Luau 33987 바이트. 「확인」 `mosaic.py` 출력.
비교 그림 `docs/preview/stickers.jpg`(왼쪽 원본, 오른쪽 모자이크)를 직접 보았다. 15종 모두 무엇인지 알아볼 수 있다.
색 경계의 칸에는 두 색이 섞인 중간색이 남는다(등불, 방패에서 보인다).

## 썸네일과 아이콘

- `store/thumbnail_1920x1080.jpg`: `out/concept/thumbnail.png` 을 편집 API(gpt-image-2.6-sunburst, medium, 호출 1회)로 고쳐 그린 `thumbnail_v2.png`(1536×1024)의 가운데를 16:9 로 잘라 키웠다. 처음 그림에는 게임에 없는 칼과 활이 있어서, 무기를 없애고 탐험가가 당김 탭을 당기는 모습으로 바꿨다.
  컨셉 그림이라 게임에 없는 것(칼, 활)이 보인다. 올리기 전에 사람이 판단해야 한다.
- `store/icon_512.jpg`: 새로 만든 그림(gpt-image-2.6-sunburst, medium, 1024×1024, 참조 `out/concept/key.png`, 호출 1회)을 줄였다.
- 「미확인」 로블록스의 썸네일·아이콘 규격은 과제에 적힌 숫자(1920×1080, 512×512)를 따랐다. 문서로 확인하지는 않았다.

## 생성 그림의 내력

모든 그림은 이미지 생성 모델이 만들었다. 그림마다 `out/**/<이름>.json` 매니페스트(프롬프트, 모델, 매개변수)가 남는다.

| 그림 | 모델·품질 | 호출 | 쓰인 곳 |
|---|---|---|---|
| 컨셉 9장(`concept.yaml`) | sunburst 3장, flare 6장 (주문서 기준) | 9 (이 작업 전에 만들어져 있었다) | `docs/concept/`, 썸네일, 조각을 만들 때 눈으로 본 기준 |
| 스티커 15장(`stickers.yaml`) | flare low | 15 | `stickers_src/` → `src/shared/Stickers/` |
| 아이콘 1장 | sunburst medium | 1 | `store/icon_512.jpg` |

바깥에서 가져온 자료는 없다. 조각과 동작은 모두 이 폴더의 코드가 만든다.
