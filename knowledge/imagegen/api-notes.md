# OpenAI 이미지 API 실측 노트

대상 모델: `gpt-image-2.6-flare`, `gpt-image-2.6-sunburst`. 측정일 2026-12-30.
도구: `asset-studio/image/imagegen.py`. 호출 기록 전체: [`calls-log.json`](calls-log.json).

근거 표시: 「확인·실행」 = 직접 호출한 결과. 「확인·오류」 = 일부러 틀린 값을 보내 받은 오류 문구.
「확인·문서」 = `raw.githubusercontent.com/openai/openai-python/main/src/openai/resources/images.py` 와 `types/image_*.py` 의 설명문. 「미확인」 = 해 보지 않았다.

## 한눈에

- 끝점은 두 개다. `POST /v1/images/generations`(JSON) 와 `POST /v1/images/edits`(multipart). 「확인·실행」
- 그림은 항상 `data[i].b64_json` 으로 온다. URL 로는 안 온다(`response_format` 은 모르는 매개변수라고 거절). 「확인·오류」
- 응답에 `usage`(입력/출력 토큰)가 온다. 응답 머리의 `x-request-id` 가 요청 번호다. 「확인·실행」
- 응답 `data[i]` 에 `encrypted_edit_state`(약 90만 글자)와 `generation_id` 가 같이 온다. 그래서 응답이 크다(그림 1장에 2MB 넘음). 「확인·실행」
- 두 모델이 받는 매개변수는 시험한 범위에서 **완전히 같았다**. 오류 문구도 같았다. 「확인·실행/오류」
- 틀린 값으로 400 을 받은 요청은 그림이 만들어지지 않는다(usage 없음). 과금되지 않는 것으로 보이지만 청구서로 확인한 것은 아니다. 「미확인」

## 매개변수 표 — generations

두 모델 모두 같은 결과다.

| 매개변수 | 값 | 결과 | 근거 |
|---|---|---|---|
| `model` | 두 모델 이름 | 됨. 응답의 `model` 도 같은 이름 | 확인·실행 |
| `prompt` | 글 | 됨. 최대 32000자 | 실행 / 길이는 확인·문서 |
| `size` | `1024x1024`, `1536x1024`, `1024x640`, `816x816`, `1536x864` | 됨 | 확인·실행 |
| `size` | `512x512`, `16x16` | 거절: "below the current minimum pixel budget" | 확인·오류 |
| `size` | `1x1` | 거절: 가로·세로가 16 의 배수여야 함 | 확인·오류 |
| `size` | `3840x1024` | 거절: 비율은 3:1 까지 | 확인·오류 |
| `size` | `4096x4096` | 거절: 긴 변 3840 까지 | 확인·오류 |
| `size` | 화소 수 범위 655,360 ~ 8,294,400, `auto` | 문서 값. 가장 작게 통과한 것은 `1024x640`(655,360) | 확인·문서 + 실행 |
| `quality` | `low`, `medium`, `high` | 됨 | 확인·실행 |
| `quality` | `xhigh` | flare 에서 됨(응답 `quality: xhigh`). sunburst 는 값 검사만 통과 | 확인·실행 / 일부 미확인 |
| `quality` | `max` | 값 검사는 통과. 실제 생성은 안 해 봄 | 미확인 |
| `quality` | 틀린 값 | 오류 문구는 `low, medium, high, auto` 만 알려 준다(xhigh, max 가 빠져 있다) | 확인·오류 |
| `background` | `transparent` | 됨. PNG 에 알파가 온다(아래 "투명 배경" 참고) | 확인·실행 |
| `background` | `opaque`, `auto` | 받는 값 | 확인·오류 |
| `output_format` | `png`, `webp`, `jpeg` | 됨 | 확인·실행 |
| `output_format` | `gif` (+ `frame_count` 2~16, `frame_duration_ms`) | **됨.** 움직이는 GIF 가 온다 | 확인·실행 |
| `output_format` | `svg` | 거절: "SVG generation requires 'svg.model'". 쓸 모델 이름을 모른다 | 확인·오류 / 미확인 |
| `output_compression` | 0~100 | 됨(webp 85 로 실행). 100 초과는 거절 | 확인·실행/오류 |
| `n` | 1~10 | 됨(n=2 실행). 토큰은 장수만큼 곱해진다 | 확인·실행 |
| `complexity` | `low`, `medium`, `high` | 됨. low 와 high 의 토큰·시간 차이는 안 보였다(450토큰, 3.9초 대 4.1초) | 확인·실행(flare 1쌍) |
| `moderation` | `auto`, `low` | 받는 값. 효과는 안 봄 | 확인·오류 / 미확인 |
| `partial_images` | 0~3 | 받는 값. 스트리밍은 안 해 봄 | 확인·오류 / 미확인 |
| `style`, `response_format`, `seed`, `prompt_rewriter`, `input_fidelity` | — | 거절: "Unknown parameter" | 확인·오류 |

씨앗값(`seed`)이 없다. 같은 그림을 다시 얻을 방법은 API 에 없다. 그래서 캐시가 중요하다.

## 매개변수 표 — edits

두 모델 모두 같은 결과다. generations 의 매개변수는 여기서도 같다(품질·배경 값 검사 문구가 같음).

| 매개변수 | 결과 | 근거 |
|---|---|---|
| `image[]` 한 장 | 됨 | 확인·실행 |
| `image[]` 여러 장 | 2장으로 됨. 16장까지라고 문서에 있다 | 확인·실행 / 확인·문서 |
| `mask` (PNG, 알파 0 인 곳을 고침) | 됨. **단, 마스크 밖도 바뀐다**(아래) | 확인·실행 |
| `input_fidelity` | 거절: "The model … does not support the 'input_fidelity' parameter" | 확인·오류 |
| `background=transparent` | 참조가 불투명하면 됨. 참조에 투명이 있으면 실패(아래) | 확인·실행 |
| `output_format=gif` | 됨. 넣은 그림 속 캐릭터가 움직인다 | 확인·실행(flare) |
| `encrypted_edit_state` | 됨. 앞 결과 그림 + 그 상태값을 보내면 나머지를 거의 그대로 두고 고친다 | 확인·실행(sunburst) |
| `markup`, `previous_request_id`, `store`, JSON 본문의 `images`(URL·파일 ID) | 해 보지 않음 | 미확인(문서에만 있음) |

## 토큰(비용) 실측

출력 토큰은 **크기와 품질로 정해지고, 모델과 프롬프트와는 무관**했다. 두 모델의 숫자가 같다. 「확인·실행」

| 크기 | low | medium | high | xhigh |
|---|---|---|---|---|
| 1024x1024 | 824 | 1449 | 1757 | — |
| 816x816 | 719 | — | — | — |
| 1024x640 | 450 | — | — | 1700 |
| 1536x1024 | 664 | — | — | — |
| 1536x864 | — | 924 | — | — |

- 화소 수와 비례하지 않는다. 1536x1024 가 1024x1024 보다 싸게 나왔다. 정사각형이 비싼 쪽이다.
- 품질을 올려도 토큰은 2배 안팎이다(1024x1024: low 824 → high 1757).
- GIF: 1024x640 이 1584토큰(4프레임과 8프레임이 같음), 816x816 6프레임이 987토큰. 프레임 수와 무관해 보인다(표본 3개).
- 입력 그림: **한 장에 1024토큰**(816x816 도 1024x1024 도 같음). 두 장이면 2048.
- `encrypted_edit_state` 를 같이 보내면 입력이 늘어난다(그림 2747 + 글 1378 = 4125토큰).
- 프롬프트 글은 50~210토큰 정도였다.
- 토큰당 값(달러)은 모델마다 다를 수 있다. 값은 확인하지 못했다. 「미확인」

## 걸린 시간 실측 (초, 한 요청)

| | flare | sunburst |
|---|---|---|
| 생성 low | 3.9 ~ 7.0 (중앙 5.0, 21회) | 12.7 ~ 25.2 (중앙 17.7, 7회) |
| 생성 medium | 6.2, 7.4 | 21.2, 21.9 |
| 생성 high | 8.1 | 39.9 |
| 생성 xhigh | 12.2 | — |
| 편집 low | 5.9 ~ 8.3 (8회) | 16.0 ~ 20.2 (4회) |
| GIF low | 10.1 ~ 12.2 (3회) | 19.4 |

- 동시에 8~10개를 보내도 느려지지 않았고 429 도 없었다. 아이콘 8개가 7.9초, 섞인 10개가 22.5초에 끝났다. 「확인·실행」
- 더 많은 동시 호출의 한도는 모른다. 「미확인」

## 알아 둘 동작

### 투명 배경
- `background=transparent` 로 만든 PNG 는 물체 부분의 알파가 **255 가 아니라 252~253** 이다. 완전 불투명 화소가 0개였다. 바깥에는 알파 1~5 의 옅은 얼룩도 조금 있다. 「확인·실행」(아이콘 2장의 알파 분포)
- 그대로 쓰면 뒤가 살짝 비친다. `post.clean_alpha` 로 245 이상은 255, 12 이하는 0 으로 붙인다.
- edits 에 **투명한 그림을 참조로 넣고** `background=transparent` 를 청하면, 응답은 `background: transparent` 라고 하지만 그림은 어두운 배경이 칠해져 있고 알파가 전부 112~251 이었다. 2번 해서 2번 다 그랬다. 참조를 회색 위에 깔아 불투명하게 보내니 제대로 투명 배경이 나왔다(1번). 「확인·실행」 → 도구가 참조를 자동으로 회색에 깐다.
- GIF 도 `background=transparent` 가 된다(프레임 알파 최소 0). 「확인·실행」

### 마스크
- 마스크는 "여기만 고쳐라"는 **강한 힌트**다. 마스크 밖 화소도 다시 그려진다. 마스크 밖 평균 화소 차이(0~255): flare 4.8, 5.9, 9.4 / sunburst 17.8. 「확인·실행」
- 마스크를 넣은 응답은 불투명 그림인데도 RGBA 로 오고 알파가 237~251 이었다. RGB 로 바꿔 쓴다. 「확인·실행」
- 원본을 화소 단위로 지키려면 우리 쪽에서 합성해야 한다. 다만 선이 뚜렷한 무늬는 경계가 어긋난다(`prompt-recipes.md` 의 타일 항목).

### 그 밖
- 글자: 두 모델 모두 low 품질에서 영어("CRYSTAL DEPTHS", "PLAY", "LOOT", "ROBO RUSH", "NEW!")와 한글("시즌 2 업데이트")을 틀리지 않고 그렸다. 「확인·실행」(각 1~2장)
- 최소 크기가 약 66만 화소라서 작은 그림을 싸게 만들 수 없다. 작은 아이콘도 1024 로 만든 뒤 줄인다.
- 응답 본문이 크다. 긴 `encrypted_edit_state` 는 매니페스트에 넣지 말고 따로 둔다(도구는 `.cache/<키>.<번호>.state` 에 둔다).

## 오류 사례 모음

| 보낸 것 | 상태 | 문구 |
|---|---|---|
| `size: "512x512"` | 400 | Invalid size '512x512'. Requested resolution is below the current minimum pixel budget. |
| `size: "1x1"` | 400 | Invalid size '1x1'. Width and height must both be divisible by 16. |
| `size: "3840x1024"` | 400 | The maximum supported aspect ratio is 3:1. |
| `size: "4096x4096"` | 400 | The longest edge must be less than or equal to 3840. |
| `quality: "bogus"` | 400 | Supported values are: 'low', 'medium', 'high', and 'auto'. |
| `n: 99` | 400 | Expected a value <= 10, but got 99 instead. |
| `seed: 1` / `style` / `response_format` | 400 | Unknown parameter: 'seed'. |
| `frame_count` 인데 gif 가 아님 | 400 | 'frame_count' requires 'output_format' to be 'gif'. |
| `output_format: "svg"` | 400 | SVG generation requires 'svg.model'. |
| `svg: {"model": "bogus"}` | 404 | The model `bogus` does not exist or you do not have access to it. |
| edits `input_fidelity: "high"` | 400 | The model 'gpt-image-2.6-flare' does not support the 'input_fidelity' parameter. |

검사 순서도 알 수 있었다: 값 종류(quality 등) → 크기. 그래서 "틀린 크기 + 시험할 값"을 같이 보내면 그림을 만들지 않고도 그 값이 받아들여지는지 볼 수 있다. 이 방법으로 `xhigh`, `max` 를 돈 안 들이고 확인했다.

## 이번에 쓴 양

성공 호출 51회(flare 36, sunburst 15), 그림 53장. 입력 22,441 + 출력 46,308 = **68,749토큰**. 일부러 낸 오류 63회(그림 없음).
