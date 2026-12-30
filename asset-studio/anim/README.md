# anim — 원칙으로 만드는 애니메이션

동작을 손으로 찍지 않고 **규칙으로** 만든다. 만든 동작을 검사하고, 작은 Luau 자료로 구워, 업로드 없이 로블록스에서 재생한다
(재생기는 `../roblox-runtime-anim`). FBX·BVH 로도 낸다.

표시: 「확인」= 직접 실행해 확인함. 「미확인」= 확인하지 못함.

## 빨리 써 보기 (`asset-studio` 폴더에서)

```
.venv/bin/python -m anim list
.venv/bin/python -m anim make melee --rig r15 -o anim/out/melee --gif --sheet --bvh --json
.venv/bin/python -m anim make walk --rig biped-creature --speed 9 -o anim/out/boss --gif        # -o 는 폴더. 파일 이름은 <골격>_<동작>.*
.venv/bin/python -m anim lint anim/out/melee/r15_melee.luau --rig r15
.venv/bin/python -m anim samples        # samples/ 와 런타임 교차 시험 자료를 다시 만든다
.venv/bin/python -m pytest anim/tests -q   # 시험 64개(1분 반쯤)
```

## 구조

| 파일 | 하는 일 |
|---|---|
| `curves.py` | 이징 27종, 큐빅 베지어, 에르미트, 캣멀-롬, squad, 감쇠 스프링(정확한 풀이) |
| `clip.py` | `Pose`(의미 회전으로 자세 잡기), `KeyClip`(키프레임), `Clip`(프레임 표본: 회전·위치·크기, 마커, 구간) |
| `principles.py` | 디즈니 12원칙 연산자 |
| `game.py` | 게임 규칙: 공격 구간·마커, 히트스톱, 반복 이음매, 발 미끄러짐, 땅 뚫림 막기 |
| `generators.py` | 절차적 생성기(걷기·달리기·대기·점프·피격·사망·근접·활·내려찍기·포효·네 발 걸음·소품) |
| `lint.py` | 검사기: 점수와 지적 목록 |
| `bake.py` | 굽기: Luau 모듈로 쓰기·읽기·평가 |
| `runtime_ref.py` | 런타임 섞기 계산의 파이썬 기준 구현(교차 시험용) |
| `export.py`, `preview.py` | BVH·FBX·JSON 내보내기, 장면표 PNG·GIF |

## 12원칙을 어떻게 옮겼나

| 원칙 | 도구 | 하는 일 |
|---|---|---|
| 예비 동작 | `principles.anticipation(kc, key, amount, duration)` | 본 동작 앞에 반대 방향 키를 끼운다 |
| 따라가기·겹침 | `follow_through`, `drag`, `overlap` | 끝 관절(머리·손·꼬리)이 스프링으로 늦게 따라오고 넘쳤다 돌아온다 / 자식 관절을 몇 프레임 늦춘다 |
| 슬로 인·아웃 | `slow_in_out`, `retime`, 키마다 이징 | 등속을 없앤다 |
| 호 | `arcs`, `arc_path` | 손·발 끝의 길을 부풀린다(IK 목표용) |
| 스쿼시·스트레치 | `squash_stretch`, `squash_from_motion` | 한 축을 늘리면 나머지를 1/√ 로 줄여 부피를 지킨다. 결과는 **파트 크기 트랙** |
| 2차 동작 | `secondary_breath`, 런타임 스프링 | 숨쉬기, 흔들림. 골격에 역할 `chest` 가 없으면 경고가 나온다. `chest="관절 이름"`(또는 목록)으로 대신 쓸 관절을 준다 |
| 타이밍 | `timing(kc, size_ratio=…)`, `generators.time_scale` | 클수록 느리게: 시간 ∝ √(다리 길이) |
| 과장 | `exaggerate(kc, factor)` | 기준 자세와의 차이를 늘린다 |
| 연출·매력·입체감 | 검사 규칙 `staging`, `twinning` | 실루엣 점수, 좌우가 똑같은 구간 찾기 |
| 포즈 투 포즈 | `KeyClip` | 키를 먼저 잡고 사이를 채운다 |

「확인」 연산자마다 시험이 있다(예비 동작이 먼저 반대로 감, 꼬리가 늦게 멈춤, 부피 곱이 1, …).

## 게임 규칙

- `game.mark_phases(clip, windup_end, active_end)`: 구간 `windup`·`active`·`recovery` 와 마커 `ActiveStart`·`ActiveEnd`·`Cancel`. 판정은 서버가 이 시각으로 한다.
- `game.hitstop(clip, t, frames)`: 맞는 순간 몇 프레임을 멈춘다(구운 자료에 들어간다). 런타임의 `player:Hitstop()` 으로 실시간에 걸 수도 있다.
- `game.make_loop` / `loop_seam`: 반복의 끝과 처음을 맞춘다 / 어긋남을 잰다.
- `game.foot_slide`: 발이 땅에 닿아 있는 동안 미끄러진 거리.
- `game.keep_above_ground`: 상자가 땅을 뚫으면 몸을 그만큼 올린다(쓰러짐, 발끝 딛기).

## 생성기

모두 `generators.GENERATORS[이름](skel, …)` 꼴이고 `Clip` 을 돌려준다. 관절 이름이 아니라 역할 꼬리표를 보므로 어느 골격에나 돈다.
「확인」 r15·biped-creature·smplx 세 골격 × 10종 모두 오류 지적 없이 80점 이상.

| 이름 | 주요 인자 | 메모 |
|---|---|---|
| `walk`, `run` | `speed`(스터드/초), `fps` | 발을 IK 로 땅에 고정한다. 미끄러짐 0. `meta.speed`·`stride`, `Footstep` 마커(값 L·R) |
| `quadruped_walk`, `quadruped_trot` | `speed` | 네 발 |
| `idle` | `hunch` | 숨쉬기·무게 옮기기. 반복 |
| `jump` | | 웅크림 → 도약 → 착지. 마커 `Jump`·`Land` |
| `hit`, `death` | `forward` | 피격 반응, 쓰러짐(끝 자세 유지 `holdLast`) |
| `melee`, `bow_shot` | | 공격 구간 포함. 활은 `Nock`·`Release` 마커 |
| `slam`, `roar` | | 보스용. 예고 시간이 길다. `Impact` 마커 |
| `prop_open` | | 문·상자·레버 |

걷기·달리기 속도 맞추기: 클립은 `speed` 로 만든 속도에서 발이 안 미끄러진다. 게임에서 캐릭터 속도가 다르면
재생 속도를 `실제 속도 / speed` 로 준다(구운 자료의 `speed` 칸). R15 는 걷기 약 6 스터드/초 아래, 그 위는 달리기 클립이 자연스럽다.

## 검사기 (`lint.py`)

`lint.lint(clip)` → `{score, issues[], metrics}`. 100점에서 오류 −25, 경고 −12, 참고 −3.
기준값은 knowledge/character/animation-principles.md 끝의 자동 점검표를 따랐다.

| 규칙 | 보는 것 | 기준 |
|---|---|---|
| `loop_seam` | 반복의 끝·처음 차이 | 자세 0.1°, 위치 0.001 스터드 |
| `joint_limit` | 관절 한계 | 골격 파일의 `limits` |
| `foot_slide` | 접지 중 미끄러짐 | 0.05 스터드 |
| `pop` | 이웃 프레임 사이 회전 | 30fps 기준 40°(공격의 활성 구간은 90°) |
| `constant_speed` | 등속 구간 | 이동량의 70% 이상이 같은 빠르기 |
| `no_anticipation` | 반대 방향 움직임 비율 | 본 동작의 8% 미만이면 지적(권장 10~40%) |
| `telegraph` | 적 공격의 예고 시간, 구간 표시 | 0.5초 이상 |
| `twinning` | 두 팔이 거울처럼 같은 시간 | 0.3초 |
| `no_follow`, `straight_path` | 끝 관절이 늦게 멈추는가, 손끝 길이 호인가 | 호/현 비 1.005 |
| `staging` | 가장 큰 자세의 실루엣 점수 | 낮으면 참고 |

「확인」 일부러 나쁘게 만든 클립(직선 보간, 좌우 대칭, 예비 동작 없음, 예고 0.1초)에서 네 규칙이 모두 잡힌다.
점수는 "눈에 띄는 실수가 없다"는 뜻이지 "멋지다"는 뜻이 아니다. 장면표 그림을 사람이 한 번은 봐야 한다.

## 구운 자료 형식 (`doppel-anim` 1판)

Luau 모듈 하나가 표 하나를 돌려준다(`return{ … }`). 머리에 `-- stylua: ignore` 가 한 번 들어간다. 런타임 `ClipEval.prepare` 가 읽는다.

| 칸 | 형 | 뜻 |
|---|---|---|
| `format`, `version` | `"doppel-anim"`, `1` | |
| `name`, `rig` | 문자열 | 클립 이름, 만든 골격 이름 |
| `fps`, `frames`, `length` | 수 | 표본 주파수, 프레임 수, 길이(초) = (frames−1)/fps |
| `loop` | 불 | 반복(마지막 프레임 = 첫 프레임) |
| `additive` | 불 | 덧입히기용(값이 "차이"다) |
| `priority` | `"Core"`·`"Idle"`·`"Movement"`·`"Action"`·`"Override"` | 기본 우선순위 |
| `holdLast` | 불(선택) | 끝나도 마지막 자세를 유지(사망) |
| `speed` | 수(선택) | 이동 클립을 만든 속도(스터드/초) |
| `hipHeight` | 수 | 만든 골격의 엉덩이 높이. 위치 트랙 배율 = 내 엉덩이 높이 / hipHeight |
| `rotScale`, `posScale`, `sizeScale` | 32767, 1000, 1000 | 정수 → 실수 나눗수 |
| `tracks[]` | | 관절별 트랙. 안 움직이는 관절은 없다 |
| `tracks[].joint` / `part` | 문자열 | 관절 이름(Motor6D 이름) / 움직이는 파트 이름 |
| `tracks[].rot` / `pos` / `size` | 채널(선택) | 회전 xyzw / 위치 xyz(스터드) / 크기 배율 xyz |
| 채널 `.v` | 정수 배열 | 값을 이어 붙인 것 |
| 채널 `.t` | 정수 배열(선택) | 키의 프레임 번호. 없으면 모든 프레임이 들어 있다. `{0}` 하나면 상수 |
| 채널 `.e` | 정수 배열(선택) | 구간마다 이징 번호(0부터, `curves.EASINGS` 순서). 없으면 직선 |
| `markers[]` | `{t, name, value}` | 이벤트 시각(초) |
| `phases[]` | `{name, t0, t1}` | 구간 |

평가: 프레임 f = t·fps (반복이면 나머지, 아니면 자름) → 키 사이를 찾아 u 를 구하고 이징을 먹인다 → 회전은 slerp, 나머지는 직선.

- `bake.bake(clip)`: 표본을 굽는다. 오차 한계 안에서 키를 줄인다(회전 0.25°, 위치 0.004, 크기 0.003). `reduce=False` 면 전부.
- `bake.bake_keys(keyclip)`: 키프레임과 이징을 그대로 굽는다(가장 작다. IK·스프링 같은 표본 단계 연산은 못 담는다).
- 「확인」 굽고 읽은 오차: 회전 0.26° 이하, 위치 0.0045 이하. 크기 4~16 KB(R15 대기 121프레임 4.4 KB).
- knowledge/character/animation-data.md 7절의 공용 중간 형식과는 다르다(정수·키 줄이기 때문). 그 형식은 `--json` 이나 `bake.to_interchange` 로 낸다.

## 견본 (`samples/`)

`samples/README.md` 에 표와 GIF 가 있다. R15 8종, 보스 5종, 늑대 걷기, 문 열기.
`samples/rigs/*.luau` 는 런타임용 골격 자료다.

## 한계 — 솔직하게

- 「미확인」 로블록스 엔진에서 재생해 본 적이 없다. 상자 인형 그림으로만 봤다.
- 동작은 "쓸 만한 기본"이다. 손으로 다듬은 애니메이션만큼 개성 있지는 않다.
- 보스 내려찍기에서 정강이 상자가 땅을 0.2 스터드쯤 파고드는 프레임이 있다(상자 몸이라 생기는 일).
- 활 쏘기는 활 소품 없이 팔만 움직인다. 활시위는 `Nock`·`Release` 마커로 게임이 맞춘다.
- FBX 는 bpy 로 다시 읽어 확인했지만 스튜디오 가져오기는 「미확인」.
