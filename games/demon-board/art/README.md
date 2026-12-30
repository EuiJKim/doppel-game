# 마왕의 판 — 그림 만들기

이 폴더는 게임의 모든 그림을 만든다. 그림은 올리지(업로드) 않는다. 2D 는 색 사각형 목록, 3D 는 파트 목록으로 게임에 들어간다.
생성 그림은 모두 AI 가 만든 것이다(OpenAI 이미지 API `gpt-image-2.6-sunburst`, 일부 `gpt-image-2.6-flare`).

## 무엇이 어디에

| 결과 | 자리 | 만드는 것 |
|---|---|---|
| 2D 그림 82종 (mosaic v1) | `src/shared/Sprites/<이름>.luau` | `build_sprites.py` |
| 그림 목록 | `art/sprites.json` | 〃 |
| 3D 조각 22종 (partkit) | `src/shared/Pieces/<이름>.luau`, `art/pieces.json` | `pieces.py` |
| 3D 마왕 골격 | `src/shared/Pieces/DemonRig.luau`, `art/demon_rig.json` | `demon.py` |
| 3D 마왕 동작 7종 (doppel-anim v1) | `src/shared/DemonAnims/<이름>.luau`, `art/demon_lint.json` | 〃 |
| 미리보기 | `docs/preview/` | 아래 표 |
| 콘셉트 그림 | `docs/concept/board.jpg, demon.jpg, throne.jpg` | `gen_anchor.py`, `gen_store.py` |
| 상점 그림 | `art/store/thumbnail.jpg`(1920×1080), `icon.png`(512×512) | `gen_store.py` |
| 그림체 양식 | `art/kits/demon-kit.json`, `anchor.jpg` | 손으로 씀, `gen_anchor.py` |
| 생성 시트(줄인 사본) | `art/sheets_src/*.png` | `gen_sheets.py` → `shrink_sheets.py` |

## 다시 만들기

저장소 뿌리에서 한다. `PY=asset-studio/.venv/bin/python`

```bash
# 2D: 시트(sheets_src) -> 모자이크. 이미지 호출 없음
$PY games/demon-board/art/build_sprites.py            # 전부. 이름을 주면 그것만 16배로 art/out/view.png 에 그린다
$PY games/demon-board/art/check_sprites.py            # 이름·크기·한도·색·겹침 검사
$PY games/demon-board/art/make_draft_board.py         # 임시 장면 3개(16×9)
$PY games/demon-board/art/render_board.py games/demon-board/docs/scenes        # 게임 쪽 장면 6개 -> docs/preview/<name>.png
$PY games/demon-board/art/make_flow.py                # 흐름 GIF docs/preview/flow.gif (근사 미리보기)

# 3D
export PYTHONPATH=asset-studio
$PY games/demon-board/art/pieces.py                   # 조각
$PY games/demon-board/art/check_pieces.py             # 원점·크기·겹친 면·이름 검사
$PY games/demon-board/art/demon.py --still --gif      # 골격, 동작, 검사 점수, 자세 그림, GIF (Blender 모듈 bpy 필요, 몇 분)
$PY games/demon-board/art/throne_scene.py             # 왕좌의 방 한 장

# 생성 그림을 새로 뽑을 때만(호출이 든다. 같은 요청은 캐시에서 나온다)
$PY games/demon-board/art/gen_anchor.py               # 1회
$PY games/demon-board/art/gen_sheets.py [시트이름]    # 시트마다 1회. 프롬프트는 sheets.json
$PY games/demon-board/art/shrink_sheets.py [시트이름] # art/out/sheets -> art/sheets_src (반 크기, 64색)
$PY games/demon-board/art/gen_flinch.py               # 1회
$PY games/demon-board/art/gen_store.py                # 4회
```

2D 과정: 시트를 칸으로 자른다 → 두꺼운 외곽선을 벗긴다 → 양식의 팔레트로 칸마다 다수결 → 1칸 외곽선을 다시 두른다 → 사각형으로 합친다.
도구는 `asset-studio/image/mosaic.py` 다. 칸 단위 손질은 `patches.py` 에 있다(카드 틀의 창을 반듯하게, 움찔 초상의 얼룩 지우기).
바닥 3종, 길(`TilePath`), 방패병(`EnemyShield`)은 생성 그림을 쓰지 않고 `patches.py` 에서 칸 단위로 직접 그렸다.
게임은 바닥을 색 판 하나로 깔고 `TileGround2·3` 을 장식으로 드문드문 얹는다. 그래서 바닥 타일은 가장자리에 금이 없고 바탕색이 `violet_deep` 하나다. 길은 `TilePath` 의 바탕색(`violet`) 사각형으로 그린다.

## 게임 쪽이 알아야 할 것

- 2D 형식은 `asset-studio/image/MOSAIC_FORMAT.md`. 색번호는 1부터고, 팔레트는 그림마다 쓰는 색만 들어 있다. 사각형은 겹치지 않는다.
- `sprites.json` 의 `rects` 는 프레임 가운데 가장 많은 수다.
- 적, 부관, 탄은 **오른쪽**을 본다(문이 왼쪽, 성이 오른쪽). 걷는 그림은 2프레임, fps 4.
- 탑·적은 칸 안에 1칸 여백이 있다. `Gate`, `Castle`, `Lightning`(16×32)은 아래에 붙어 있고 위는 비어 있을 수 있다.
- `Shot*` 은 8×8 이다. `Coin`, `Spark` 도 8×8.
- 카드 틀(32×44)의 `tags` 에 그림 창과 글자 칸의 자리가 있다: `"picture=x,y,w,h"`, `"text=x,y,w,h"` (칸 단위). 16×16 아이콘은 그림 창 가운데에 놓는다.
- 카드 아이콘 01~15: 갈래 화살, 연사, 관통, 산탄, 큰 포탄, 화염, 얼음, 연쇄 번개, 저주, 치명타, 긴 사거리, 철갑탄, 가시 벽, 튼튼한 벽, 마왕의 눈가리개.
- 강화 나무 아이콘 01~12: 시작 골드, 성 체력, 탑 할인, 화살·대포·마법·저격 피해, 카드 다시 뽑기, 조각 보너스, 벽 값, 준비 시간, 받아침 보너스.
- 3D 는 모두 **-Z 가 앞**이다. 조각의 원점은 바닥 가운데다(마왕 몸 조각은 원점이 관절).
- 파트 이름: `Glow`(불빛), `Eye`·`Mouth`(마왕 눈과 입 안)는 Neon 으로 바꾸면 좋다. 이름이 `Solid` 로 시작하는 파트만 충돌한다.
- `BoardFrame` 의 안쪽 구멍은 48×28 스터드(x −24~24, y 2~30)다. 판 크기에 맞춰 늘린다.
- 방의 배치 예는 `art/scenes_draft/throne_room.json` 이다(조각 이름, 자리, 마왕 자리, 카메라).
- 마왕 골격은 관절 21개다. `asset-studio/rig/builtin/biped-creature.json` 에서 꼬리 세 마디(`Tail1~3`)를 등 뒤 망토로 옮겼다(부모가 `Chest`). 관절 이름은 그대로다.
- `DemonRig.luau` 의 관절마다 `piece`(붙는 조각 이름), `pieceCFrame`(자리 3 + 회전 9), `pieceScale` 이 있다. 양팔·양다리는 같은 조각을 쓴다.
- 동작 마커: `Declare` 의 `Roar`, `Rage` 의 `Stomp`(값 R, L), `Defeated` 의 `Kneel`, `Slam` 의 `Hit`(값은 주먹 자리 "x,y,z"), `Flinch` 의 `Flinch`. `Defeated` 는 끝 자세에서 멈춘다. `Idle` 만 반복한다.

## 2D 그림 표

「확인」 `check_sprites.py` 통과. 합계: 그림 82종, 사각형 4658개(프레임 최대 기준), 103409 바이트.
한도: 8×8·16×16 은 60, 24×24·16×32·32×16 은 120, 32×44 는 200, 48×48 은 300.

| 이름 | 크기 | 프레임 | 사각형 | 바이트 |
|---|---|---|---|---|
| `TowerArrow1` | 16×16 | 1 | 23 | 765 |
| `TowerArrow3` | 16×16 | 1 | 26 | 800 |
| `TowerArrow5` | 16×16 | 1 | 29 | 865 |
| `TowerCannon1` | 16×16 | 1 | 30 | 830 |
| `TowerCannon3` | 16×16 | 1 | 29 | 833 |
| `TowerCannon5` | 16×16 | 1 | 30 | 860 |
| `TowerMagic1` | 16×16 | 1 | 23 | 784 |
| `TowerMagic3` | 16×16 | 1 | 30 | 880 |
| `TowerMagic5` | 16×16 | 1 | 33 | 931 |
| `TowerSniper1` | 16×16 | 1 | 25 | 803 |
| `TowerSniper3` | 16×16 | 1 | 29 | 831 |
| `TowerSniper5` | 16×16 | 1 | 32 | 879 |
| `Wall` | 16×16 | 1 | 30 | 797 |
| `WallBroken` | 16×16 | 1 | 34 | 856 |
| `EnemyGrunt` | 16×16 | 2 | 56 | 1647 |
| `EnemyArmor` | 16×16 | 2 | 52 | 1685 |
| `EnemyRunner` | 16×16 | 2 | 49 | 1565 |
| `EnemyShield` | 16×16 | 2 | 50 | 1621 |
| `EnemyBreaker` | 16×16 | 2 | 47 | 1561 |
| `EnemyDemonKing` | 24×24 | 2 | 110 | 3186 |
| `TileGround1` | 16×16 | 1 | 9 | 547 |
| `TileGround2` | 16×16 | 1 | 26 | 757 |
| `TileGround3` | 16×16 | 1 | 24 | 770 |
| `TilePath` | 16×16 | 1 | 20 | 694 |
| `Gate` | 16×32 | 1 | 80 | 1471 |
| `Castle` | 16×32 | 1 | 69 | 1349 |
| `ShotArrow` | 8×8 | 1 | 5 | 493 |
| `ShotBall` | 8×8 | 1 | 12 | 585 |
| `ShotMagic` | 8×8 | 1 | 12 | 604 |
| `ShotSnipe` | 8×8 | 1 | 5 | 493 |
| `Boom` | 16×16 | 3 | 59 | 2219 |
| `Target` | 16×16 | 1 | 55 | 1079 |
| `Eye` | 16×16 | 1 | 38 | 931 |
| `IconGold` | 16×16 | 1 | 42 | 983 |
| `IconHeart` | 16×16 | 1 | 47 | 1025 |
| `IconWave` | 16×16 | 1 | 56 | 1122 |
| `IconSell` | 16×16 | 1 | 46 | 1022 |
| `IconUpgrade` | 16×16 | 1 | 27 | 770 |
| `IconReady` | 16×16 | 1 | 56 | 1111 |
| `DemonCalm` | 48×48 | 1 | 273 | 3967 |
| `DemonSmirk` | 48×48 | 1 | 290 | 4190 |
| `DemonAngry` | 48×48 | 1 | 296 | 4282 |
| `DemonDefeated` | 48×48 | 1 | 280 | 4072 |
| `Coin` | 8×8 | 2 | 15 | 807 |
| `Spark` | 8×8 | 3 | 13 | 681 |
| `Parry` | 16×16 | 1 | 57 | 1120 |
| `Shard` | 16×16 | 1 | 41 | 953 |
| `Lightning` | 16×32 | 2 | 80 | 2097 |
| `PerfectStamp` | 32×16 | 1 | 91 | 1599 |
| `EnemyLieutenant` | 24×24 | 2 | 113 | 3275 |
| `CardCommon` | 32×44 | 1 | 41 | 1048 |
| `CardRare` | 32×44 | 1 | 45 | 1075 |
| `CardEpic` | 32×44 | 1 | 68 | 1350 |
| `CardLegend` | 32×44 | 1 | 71 | 1410 |
| `CardIcon01` | 16×16 | 1 | 46 | 991 |
| `CardIcon02` | 16×16 | 1 | 33 | 848 |
| `CardIcon03` | 16×16 | 1 | 52 | 1076 |
| `CardIcon04` | 16×16 | 1 | 39 | 923 |
| `CardIcon05` | 16×16 | 1 | 17 | 653 |
| `CardIcon06` | 16×16 | 1 | 43 | 973 |
| `CardIcon07` | 16×16 | 1 | 48 | 1022 |
| `CardIcon08` | 16×16 | 1 | 29 | 784 |
| `CardIcon09` | 16×16 | 1 | 37 | 886 |
| `CardIcon10` | 16×16 | 1 | 53 | 1082 |
| `CardIcon11` | 16×16 | 1 | 52 | 1108 |
| `CardIcon12` | 16×16 | 1 | 29 | 852 |
| `CardIcon13` | 16×16 | 1 | 34 | 867 |
| `CardIcon14` | 16×16 | 1 | 42 | 990 |
| `CardIcon15` | 16×16 | 1 | 33 | 879 |
| `TreeIcon01` | 16×16 | 1 | 40 | 938 |
| `TreeIcon02` | 16×16 | 1 | 55 | 1154 |
| `TreeIcon03` | 16×16 | 1 | 55 | 1135 |
| `TreeIcon04` | 16×16 | 1 | 57 | 1179 |
| `TreeIcon05` | 16×16 | 1 | 42 | 998 |
| `TreeIcon06` | 16×16 | 1 | 35 | 889 |
| `TreeIcon07` | 16×16 | 1 | 58 | 1160 |
| `TreeIcon08` | 16×16 | 1 | 40 | 958 |
| `TreeIcon09` | 16×16 | 1 | 60 | 1217 |
| `TreeIcon10` | 16×16 | 1 | 28 | 797 |
| `TreeIcon11` | 16×16 | 1 | 40 | 961 |
| `TreeIcon12` | 16×16 | 1 | 55 | 1119 |
| `DemonFlinch` | 48×48 | 1 | 277 | 4040 |

## 팔레트 (23색)

적은 진홍·금, 우리 편은 청록·크림, 바탕은 어두운 보라다. `blue` 는 희귀 카드 틀에만 쓴다.

| 번호 | 이름 | r, g, b |
|---|---|---|
| 1 | `ink` | 18, 12, 28 |
| 2 | `violet_deep` | 42, 27, 61 |
| 3 | `violet` | 68, 48, 94 |
| 4 | `lavender` | 107, 82, 144 |
| 5 | `navy` | 27, 36, 64 |
| 6 | `slate` | 51, 69, 110 |
| 7 | `crimson_dark` | 122, 22, 38 |
| 8 | `crimson` | 196, 38, 58 |
| 9 | `ember` | 240, 86, 63 |
| 10 | `gold` | 242, 179, 61 |
| 11 | `gold_pale` | 253, 230, 138 |
| 12 | `teal_dark` | 20, 112, 110 |
| 13 | `teal` | 37, 176, 165 |
| 14 | `mint` | 127, 227, 210 |
| 15 | `cream` | 243, 233, 207 |
| 16 | `parchment` | 203, 185, 148 |
| 17 | `stone_dark` | 93, 90, 110 |
| 18 | `stone` | 151, 148, 166 |
| 19 | `wood_dark` | 107, 74, 52 |
| 20 | `wood` | 168, 118, 62 |
| 21 | `magic` | 176, 79, 216 |
| 22 | `white` | 255, 255, 255 |
| 23 | `blue` | 64, 128, 214 |

## 3D 마왕 동작

| 이름 | 길이(초) | 검사 점수 | 마커@초 | 바이트 |
|---|---|---|---|---|
| `Idle` | 4.0 | 100 | — | 4122 |
| `Declare` | 2.7667 | 97 | Inhale@0.0, Roar@0.78, RoarEnd@2.01 | 20149 |
| `Laugh` | 2.8333 | 100 | LaughStart@0.62, LaughEnd@2.12 | 15268 |
| `Rage` | 2.5 | 97 | Stomp@0.6, Stomp@1.4 | 19185 |
| `Defeated` | 2.6 | 100 | Defeat@0.0, Kneel@1.2 | 13660 |
| `Flinch` | 0.7 | 100 | Flinch@0.0 | 7613 |
| `Slam` | 1.8667 | 100 | Telegraph@0.0, Hit@0.88 | 13201 |

점수는 `asset-studio/anim/lint` 의 것이다(100점 만점). `Declare` 는 포효 때 턱이 한계를 14도 넘고, `Rage` 는 두 팔이 0.37초 같이 움직인다는 참고가 남았다.

## 생성 그림의 출처

모두 OpenAI 이미지 API 로 이 작업에서 새로 만들었다. 남의 그림을 받아 온 것은 없다. 호출 기록은 `asset-studio/image/.cache/calls.jsonl` 에 있다(「확인」 장부에서 세었다).

| 호출 | 모델·품질 | 무엇 |
|---|---|---|
| 1 | sunburst, medium | 기준 그림 `kits/anchor.jpg` (= `docs/concept/board.jpg`) |
| 7 | flare 6회 + sunburst 1회, low | 첫 시트: towers, enemies, structs, tiles, effects, icons, portraits |
| 3 | sunburst, low | 다시 뽑은 시트: towers2, enemies2, structs2 ("14×14 격자, 4~5색, 1칸 외곽선"으로 청해 16×16 에서 읽히게 함) |
| 5 | sunburst, low | 2판 시트: rewards, rewards2, cards, cardicons, treeicons |
| 1 | sunburst, low | 움찔 초상(기존 초상 시트를 참조로 넣음) |
| 4 | sunburst, medium | 콘셉트 2장(demon, throne), 썸네일, 아이콘. 게임 자료로 그린 미리보기를 참조로 넣음 |

합계 **21회**(한도 90회). 첫 시트의 towers, enemies 는 버렸고 쓰지 않는다.

## 확인한 것과 못 한 것

- 「확인」 `check_sprites.py`: 82종 모두 통과. `check_pieces.py`: 22종 267파트, 겹친 면 없음. `stylua --check` 통과(Sprites, Pieces, DemonAnims).
- 「확인」 8배·16배 그림을 눈으로 봤다. 탑은 1·3·5단계가 커지는 것이 보이고, 걷는 두 프레임은 다르다(검사에도 있다).
- 「확인」 동작 7종을 구워 다시 읽은 오차는 0.25도다. 자세 그림과 GIF 를 눈으로 봤다.
- 「확인」 2D 초상과 3D 마왕은 같은 색(진홍 피부, 금 뿔과 왕관, 보라 깃)과 같은 뿔 모양(위로 솟아 안으로 굽음)이다.
- 「확인」 썸네일과 아이콘에 글자가 없고, 게임에 있는 것(판, 벽, 탑, 문, 성, 병사, 붉은 눈, 표적, 마왕)만 있다. 눈으로 봤다.
- 「미확인」 로블록스 엔진 안에서의 모습과 성능 전부(스튜디오 없음). 3D 미리보기는 Blender 로 그린 것이다.
- 「확인」 `render_board.py` 는 `tools/BOARD_SCENE_FORMAT.md`(픽셀 단위, `rects` 와 `after`, `scale`, `align`)를 읽는다. 모양이 틀린 줄은 버리고 경고를 낸다. 게임 쪽 장면 6개를 그려 눈으로 봤다. 글자에는 어두운 테를 둘렀다(판 위에서 읽히게).
- 「확인」 `flow.gif`(20프레임, 10.6초, 91 KB)를 프레임으로 펼쳐 봤다. 눈의 움직임·빛줄기·받아침 표식의 자리는 이 폴더가 어림으로 얹은 것이다.
- 아쉬운 점: GIF 7개(마왕 동작)가 합쳐 2.3 MB 다.
