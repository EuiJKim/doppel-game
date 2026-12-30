# asset-studio/image — 이미지 생성·편집 도구

OpenAI 이미지 API(`gpt-image-2.6-flare`, `gpt-image-2.6-sunburst`)로 게임 에셋 그림을 만들고 다듬는다.
API 에 대해 알아낸 것과 요령은 `knowledge/imagegen/` 에 있다. 여기는 쓰는 법만 적는다.

모든 그림은 AI 가 만든 것이다. 그림마다 곁에 `<이름>.json` 매니페스트가 생기고 `"ai_generated": true` 가 들어간다.

## 파일

| 파일 | 하는 일 |
|---|---|
| `imagegen.py` | `generate` / `edit` 함수와 CLI. 캐시, 호출 장부, 재시도, 병렬, 스타일·키트 |
| `batch.py` | 작업 목록(JSON/YAML)을 병렬로 실행하고 매니페스트를 모은다 |
| `post.py` | 후처리: 투명 정리, 여백 자르기, 크기 맞추기, 시트 자르기·아틀라스, 타일 이음매, 팔레트, 외곽선 |
| `styles/*.json` | 스타일 프리셋(프롬프트 앞뒤 문구 + 기본 매개변수 + 기본 후처리) |
| `examples/` | 작업 파일 예제, 스타일 키트 예제, 이음매 수리·GIF 스크립트 |
| `mosaic.py` | 그림을 색 사각형 모자이크(Luau)로 바꾼다. 그림을 올리지 않고 게임에 넣을 때 쓴다. 형식은 `MOSAIC_FORMAT.md` |
| `tests/test_offline.py` | 네트워크 없이 도는 시험 39개 |
| `tests/test_mosaic.py` | `mosaic.py` 의 시험 24개(네트워크 안 씀) |
| `.cache/` | 캐시와 호출 장부 `calls.jsonl` (git 에 안 들어간다) |
| `out/` | 결과물 (git 에 안 들어간다) |

## 준비

```bash
cd asset-studio/image
PY=../.venv/bin/python          # pillow, numpy 가 들어 있다. YAML 작업 파일을 쓰려면 pyyaml 도.
$PY -W ignore -m unittest discover -s tests     # 시험(네트워크 안 씀)
```

키: 이 환경은 프록시가 인증을 넣는다. 그래서 기본 키는 가짜 값 `sk-dummy` 다.
다른 곳에서는 환경 변수 `OPENAI_API_KEY` 를 준다. 요청은 `api.openai.com` 으로만 간다.

## 돈을 아끼는 장치

- **캐시**: 모델·프롬프트·매개변수·입력 그림이 같으면 다시 호출하지 않는다. 일부러 다시 뽑으려면 `--variant 2` 나 `--force`.
- **장부**: 호출마다 토큰과 걸린 시간을 `.cache/calls.jsonl` 에 적는다. `python imagegen.py usage` 로 합계를 본다.
- **상한**은 둘이다. 둘 다 주면 먼저 닿는 쪽이 새 호출을 막는다. 캐시는 계속 된다.

  | 기준 | 명령줄 | 작업 파일·파이썬 | 환경 변수 |
  |---|---|---|---|
  | 이번 실행에서 새로 성공한 호출 | `--max-calls N` | `max_calls` | `IMAGEGEN_MAX_CALLS` |
  | 장부(`calls.jsonl`)에 쌓인 성공 호출 전체 | `--max-total-calls N` | `max_total_calls` | `IMAGEGEN_MAX_TOTAL_CALLS` |

  전에는 `max_calls` 가 장부 전체 기준이었다. 돈을 통틀어 막으려면 이제 `max_total_calls` 를 쓴다.
  `imagegen.py` 는 한 번에 요청 하나만 보내므로 거기서 `--max-calls` 는 0(호출 금지)일 때만 뜻이 있다.
- **미리 보기**: `batch.py --dry-run` 은 호출 없이 실제로 보낼 프롬프트와 매개변수, 캐시에 있는지를 보여 준다.
- 기본값은 가장 싼 쪽이다: 품질 `low`. 좋은 것만 골라 `medium` 으로 다시 만든다.
- 실패한 요청(4xx)은 그림이 안 만들어진다. 재시도는 429/5xx/연결 오류에만 한다. 시간 초과는 한 번만 다시 한다(서버에서 이미 만들어졌을 수 있어서).

## 한 장 만들기

```bash
# 스타일 프리셋으로 아이콘 하나. 후처리는 --post 로.
$PY imagegen.py generate --style ui-icon --model flare \
    --prompt "a round glass health potion with glowing red liquid" \
    --post "clean_alpha,trim:pad=16,pad_square,fit:size=256" --out out/demo/potion

# 그림을 넣어 고치기(첫 --image 가 고칠 대상, 나머지는 참조)
$PY imagegen.py edit --model sunburst --style character-sheet \
    --image out/demo/hero.png --prompt "Exactly this character." --out out/demo/hero_sheet

# 그림체 참조를 붙여 새 그림 만들기(내부에서 edits 로 간다)
$PY imagegen.py generate --style ui-icon --ref out/demo/potion.raw.png \
    --prompt "a wooden lumberjack axe" --out out/demo/axe

$PY imagegen.py styles      # 프리셋 목록
$PY imagegen.py usage       # 지금까지 쓴 호출·토큰
```

파이썬에서:

```python
import imagegen as ig
c = ig.ImageClient(max_concurrency=6, max_calls=40)   # 이 클라이언트로 새 호출 40번까지
r = c.generate("a red apple game icon", "flare", size="1024x1024", quality="low", background="transparent")
r.save("out/demo/apple")            # apple.png + apple.json
jobs = [lambda p=p: c.generate(p, "flare", quality="low") for p in ("a coin", "a gem", "a key")]
results = c.run_many(jobs)          # 병렬. 실패한 것은 예외 객체로 돌아온다
```

## 여러 장 한꺼번에 (`batch.py`)

```bash
cd examples
$PY ../batch.py icons.yaml --dry-run     # 먼저 본다
$PY ../batch.py icons.yaml               # 8개 병렬. 결과: ../out/icons/*.png, manifest.json, contact.jpg
```

작업 파일 키는 `batch.py` 맨 위 설명에 있다. 중요한 것:

- `refs: ["@다른작업이름"]` — 그 작업 결과를 그림체 참조로 쓴다. 그 작업이 먼저 끝난 뒤 돈다.
- `images: [...]` — 편집 작업이 된다.
- `post: [...]` — 없으면 스타일의 기본 후처리. `[]` 로 끈다. 후처리 전 원본은 `<이름>.raw.png` 로 남는다.
- `kit: 파일` — 게임별 스타일 키트(공통 문구 + 참조 그림)를 모든 작업에 붙인다.

## 스타일과 키트 (그림체를 맞추는 방법)

- **스타일 프리셋** `styles/*.json`: 에셋 종류별 문구. `ui-icon`, `lowpoly-texture`, `sprite-cel`, `sprite-pixel`, `sprite-sheet`, `concept-art`, `character-sheet`, `thumbnail`.
- **키트** (예: `examples/kits/robo-kit.json`): 한 게임에서 쓰는 화풍 문구(`style_text`), 색 문구(`palette_text`), 참조 그림(`references`). 게임마다 하나 만들어 고정한다.
- 최종 프롬프트 순서: 스타일 앞문구 → 키트 화풍 → 키트 색 → 본문 → 스타일 뒷문구.
- 참조 그림이 있으면 edits 로 보낸다. 참조는 1024 이하로 줄이고, 투명한 참조는 회색 위에 깔아 보낸다(이유는 `knowledge/imagegen/consistency.md`).

## 후처리 (`post.py`)

```bash
$PY post.py run in.png --steps "clean_alpha,trim:pad=8,fit:size=512" --out out.png
$PY post.py seam tile.png                      # 타일 이음매 수치(ratio 1.5 이하면 좋음)
$PY post.py sheet sheet.png --cols 4 --rows 2 --out out/run   # run.png(아틀라스) run.atlas.json run.gif
$PY post.py info x.png
```

| 단계/함수 | 하는 일 |
|---|---|
| `clean_alpha` | 옅은 알파는 0, 거의 불투명은 255 로. 투명 화소에 이웃 색을 채워 테두리 얼룩을 막는다 |
| `chroma_key` | 단색 배경을 투명으로(테두리에서 이어진 곳만) |
| `despeckle` | 떨어진 작은 조각 지우기 |
| `trim`, `pad_square`, `fit` | 여백 자르기, 정사각형 만들기, 크기 맞추기(상한 1024) |
| `slice_grid`, `slice_auto`, `align_frames`, `pack_atlas`, `frames_to_gif` | 시트 자르기 → 발 위치 맞추기 → 아틀라스 + 좌표 JSON → GIF |
| `seam_score`, `make_seamless`, `tile_preview` | 타일 이음매 재기, 섞어서 없애기, 이어 붙여 보기 |
| `reduce_palette`, `outline` | 색 수 줄이기(픽셀 아트), 아이콘 외곽선 |

아틀라스 좌표 JSON 의 `x, y, w, h` 는 로블록스 `ImageRectOffset` / `ImageRectSize` 에 그대로 넣는 값이다.
「미확인」 로블록스가 1024 를 넘는 그림을 줄인다는 것과 이 좌표가 엔진에서 맞게 보이는지는 스튜디오가 없어 확인하지 못했다.

## 모자이크 (`mosaic.py`)

그림을 `w×h` 칸의 색 사각형 목록으로 바꾼다. 결과는 Luau 모듈 하나다(형식: `MOSAIC_FORMAT.md`).
`games/popup-book/art/mosaic.py` 를 여러 게임이 쓰게 다듬어 옮긴 것이다. 그쪽 파일은 그대로 있다.

```bash
$PY mosaic.py convert hero.png --name Hero --w 16 --h 16 --palette kit.json --outline 0 --out Hero.luau
$PY mosaic.py convert walk.png --name Walk --sheet 2x1 --fps 4 --colors 6 --out Walk.luau   # 칸마다 프레임
$PY mosaic.py render Hero.luau --scale 16 --out hero_x16.png     # 다시 그려서 눈으로 확인
$PY mosaic.py bench 그림폴더                                      # 합치기 방법별 사각형 수
```

| 단계 | 함수 | 메모 |
|---|---|---|
| 시트 자르기 | `slice_sheet` | 투명 틈으로 칸을 찾는다. 타일처럼 꽉 찬 시트는 `auto=False` |
| 두꺼운 외곽선 벗기기 | `strip_outline` → 나중에 `add_outline` | 생성 그림의 외곽선은 2~3칸 두께가 되기 쉽다. 벗기고 1칸으로 다시 두른다 |
| 자리 잡기 | `place`, `cell_size` | 여러 그림(탑 1·3·5단계, 걷는 프레임)을 같은 배율로 줄일 때 `cell_size` |
| 칸으로 줄이기 | `to_grid(method=, palette=, bias=)` | 방법 `vote`(기본), `median`, `nearest`, `average` |
| 다듬기 | `despeckle`, `add_outline`, `flip_h`, `remap` | 칸 단위 손질은 번호 배열을 직접 고친다 |
| 사각형으로 합치기 | `merge_rects(method=)` | `best`(기본, 안 겹침), `chord`, `greedy`, `strips`, `layered`(겹침, 순서대로 그려야 함) |
| 쓰기·읽기·그리기 | `Sprite.write`, `parse_luau`, `render` | 프레임 여럿과 `fps`, `tags` |

고른 까닭(모두 「확인」, `tests/test_mosaic.py --numbers` 와 `mosaic.py bench` 로 쟀다):

- **줄이는 방법은 `vote`**. 도트 그림 12장을 일부러 망가뜨려(번짐 7화소, 0.2칸 어긋남, 잡음) 16×16 으로 되돌렸을 때 원래와 같은 칸의 비율:
  vote 98.1%, median 97.3%, nearest 96.3%, average 95.6%. 깨끗한 그림에서는 넷 다 100% 다.
  `vote` 는 화소를 먼저 팔레트 색으로 바꾼 뒤 칸마다 다수결을 한다. 그래서 경계에 중간색이 생기지 않는다.
- **합치는 방법은 `best`**. 색마다, 이어진 덩어리마다 세 방법 가운데 가장 적은 것을 쓴다.
  핵심은 `chord`(오목한 꼭짓점을 잇는 선 가운데 서로 안 만나는 것을 가장 많이 고른 뒤 나머지를 자른다. 구멍 없는 모양에서는 최소 개수다).

  | 재료 | greedy(예전) | strips | chord | best | layered |
  |---|---|---|---|---|---|
  | popup-book 스티커 15장(24×24, 6색) | 858 | 829 | 744 | **744 (−13%)** | 566 (−34%) |
  | demon-board 그림 95프레임 | 5633 | 5646 | 5259 | **5259 (−7%)** | 3695 (−34%) |

  `layered` 는 큰 색을 먼저 칠하고 그 위에 작은 색을 덮는다. 가장 적지만 그리는 순서를 지켜야 한다. 게임 자료는 `best` 로 만든다.
- 「미확인」 로블록스 엔진에서 `Frame` 수천 개의 성능은 재지 못했다(스튜디오 없음).

## 예제

| 파일 | 내용 | 호출 수 |
|---|---|---|
| `examples/icons.yaml` | UI 아이콘 8개 병렬 | 8 |
| `examples/tiles.yaml` | 바닥 타일 4종 | 4 |
| `examples/seam_repair.py` | 타일 이음매를 마스크 편집으로 고침 | 타일당 1 |
| `examples/character_sheet.yaml` | 컨셉 → 정면·옆·뒤 시트 | 2 |
| `examples/sprite_sheet.yaml` | 달리기 8프레임 시트 | 1 |
| `examples/gif_animation.py` | API 가 직접 GIF 를 만듦. 프레임을 아틀라스로 | 1 |
| `examples/kits/robo-kit.json` | 스타일 키트 예제 | — |

## 확인한 것과 못 한 것

- 「확인」 시험 63개 통과(`test_offline.py` 39개 + `test_mosaic.py` 24개). CLI(generate, styles, usage), `batch.py`(실행·미리 보기·캐시 재사용), `post.py`(run, seam, sheet, info), 예제 스크립트를 실제 API 와 캐시로 돌려 봤다.
- 「확인」 병렬: 아이콘 8개를 동시 8로 7.9초에 만들었다(한 장씩이면 약 40초).
- 「미확인」 429 재시도는 가짜 서버로만 시험했다. 실제 한도에 걸려 본 적은 없다.
- 「미확인」 `examples/character_sheet.yaml`, `sprite_sheet.yaml` 은 같은 프롬프트를 스크립트로 먼저 돌려 결과를 확인했고, 이 YAML 파일 자체는 미리 보기(`--dry-run`)만 했다.
- 「미확인」 로블록스 엔진 안에서의 모습.
