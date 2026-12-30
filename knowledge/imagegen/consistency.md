# 그림체와 캐릭터를 일관되게 만드는 절차

한 게임 안의 그림이 한 사람이 그린 것처럼 보이게 하는 방법이다. 실측은 2026-12-30, 도구는 `asset-studio/image/`.

## 왜 따로 절차가 필요한가 「확인·실행」

- API 에 `seed` 가 없다(보내면 "Unknown parameter"). 같은 프롬프트를 다시 보내면 다른 그림이 온다.
- 같은 프롬프트로 n=2 를 뽑으면 "같은 종류"의 캐릭터가 오지만 세부가 다르다. 로봇 예에서 가슴 무늬, 허리띠, 발 모양이 장마다 달랐다(`samples/char_*_a.jpg`, `_b.jpg`). 두 모델 모두 그랬다.
- `input_fidelity` 는 두 모델 모두 지원하지 않는다.

그래서 일관성은 세 가지로 만든다: **글을 고정한다, 그림을 참조로 넣는다, 이어서 고친다.**

## 1단계. 스타일 문구를 고정한다 (그림체)

같은 스타일 프리셋을 모든 에셋에 붙인다. 본문에는 "무엇"만 쓴다.

- 결과: 아이콘 8개를 `ui-icon` 프리셋만으로(참조 그림 없이) 병렬로 만들었는데 외곽선 굵기, 광택, 색감이 한 세트처럼 맞았다(`samples/iconset_contact.jpg`). 「확인·실행」
- 같은 종류의 에셋(아이콘끼리, 타일끼리)은 이것만으로 충분했다.

게임마다 **키트** 파일을 하나 만든다(`asset-studio/image/examples/kits/robo-kit.json` 참고).

```json
{
  "name": "my-game",
  "style_text": "Art direction: stylized toy-like low-poly 3D render look, faceted surfaces, soft studio lighting…",
  "palette_text": "Color palette: warm white, dark gray, golden yellow accents, cyan glow, saddle brown leather.",
  "references": ["ref-hero.jpg"],
  "defaults": {"model": "gpt-image-2.6-flare", "quality": "low"}
}
```

- `style_text`: 화풍을 한두 문장으로. 재질, 빛, 형태의 성격.
- `palette_text`: 색 이름 5개 안팎. 색을 글로 고정한다.
- 키트 문구와 스타일 프리셋 문구가 서로 다른 말을 하지 않게 한다(예: 키트는 "3D render", 프리셋은 "painterly"). 부딪히면 프리셋을 바꾸거나 키트용 프리셋을 따로 만든다.
- 키트를 쓴 그림은 매니페스트의 `kit` 에 이름이 남는다.

## 2단계. 기준 그림을 정하고 참조로 넣는다 (그림체 + 캐릭터)

1. flare low 로 여러 장 뽑아 **기준 그림**(앵커)을 한 장 고른다. 캐릭터라면 정면, A 자세, 단색 배경.
2. 그 그림을 키트의 `references` 에 넣거나, 작업마다 `refs` 로 준다. 그러면 도구가 edits 로 보낸다.
3. 참조의 쓰임을 글로 밝힌다.
   - 그림체만 따올 때: `Use the attached image only as an art style reference … Draw the new subject described below, not the reference subject.` (도구 기본 문구)
   - 같은 캐릭터를 다시 그릴 때: `exactly this character` + 지켜야 할 특징을 괄호로 나열.

실측 「확인·실행」:
- 동전 아이콘을 참조로 넣고 도끼 아이콘을 청함 → 같은 외곽선·광택의 도끼(`samples/styleref_flat_ref_ok.jpg`).
- 정면 로봇 한 장 → 정면·옆·뒤 시트. 목도리, 배낭, 안테나, 눈 색이 세 면에 유지됨(`samples/turnaround_*.jpg`).
- 로봇 + 물약 두 장 → 로봇이 물약을 든 그림. 두 디자인 유지(`samples/multiref_*.jpg`).
- 로봇 한 장 → 손 흔드는 GIF 6프레임. 디자인 유지(`samples/gif_robot_wave_edit_flare.gif`).

주의:
- **투명한 그림을 참조로 넣지 않는다.** 투명 참조 + `background=transparent` 는 어두운 배경이 칠해져 나왔다(2번 중 2번). 회색에 깔아 보내면 됐다. `imagegen.shrink_reference` 가 자동으로 깐다.
- 참조 한 장은 입력 1024토큰이다. 출력(low 1024x1024 = 824)보다 크다. 참조는 꼭 필요한 1~2장만.
- `batch.py` 에서는 `refs: ["@anchor"]` 로 "먼저 만든 작업 결과"를 참조로 쓸 수 있다.

## 3단계. 이어서 고친다 (같은 그림의 변형)

응답의 `encrypted_edit_state` 를 다음 편집에 같이 보내면, 바꾸라고 한 것 외에는 거의 그대로 남는다.

```python
sheet = client.edit("…turnaround sheet of exactly this character…", [concept], "sunburst", size="1536x1024", quality="low")
red = client.edit("Change the scarf color from yellow to bright red in all three views. Keep everything else exactly identical.",
                  [sheet.images[0]], "sunburst", edit_state=sheet.edit_states[0], size="1536x1024", quality="low")
```

- 결과: 세 면 모두 목도리만 빨강으로 바뀌고 자세·비율·배낭은 그대로였다(`samples/turnaround_sunburst.jpg` → `turnaround_state_edit_red_scarf.jpg`). 「확인·실행」(sunburst 1회)
- 쓰임: 색 바꾼 스킨, 장비 추가, 표정 바꾸기, 등급별(일반/희귀/전설) 변형.
- 비용: 입력이 4125토큰으로 늘었다(그림 2747 + 글 1378).
- `edit_state` 없이 같은 편집을 한 것과의 비교는 하지 않았다. 「미확인」
- 상태값은 약 90만 글자다. 도구는 캐시 폴더에 따로 둔다(`Result.edit_states`).

## 캐릭터 시트 만드는 순서 (정리)

| 순서 | 하는 일 | 모델·품질 | 호출 |
|---|---|---|---|
| 1 | 컨셉 여러 장 뽑기(n=2~4), 한 장 고르기 | flare low | 1 |
| 2 | 고른 그림으로 3면 시트 | sunburst low | 1 |
| 3 | 마음에 들면 같은 입력으로 medium 다시 | sunburst medium | 1 |
| 4 | 변형(색·장비)은 edit_state 로 이어서 | sunburst low | 변형당 1 |
| 5 | 동작이 필요하면 컨셉 그림으로 GIF 또는 시트 | flare low | 동작당 1 |
| 6 | 고른 컨셉을 키트 `references` 에 넣어 나머지 에셋의 기준으로 | — | — |

예제: `asset-studio/image/examples/character_sheet.yaml` (1~2 단계).

## 일관성을 확인하는 법

- `batch.py` 가 만드는 `contact.jpg` 로 한 화면에 모아 본다. 튀는 것만 `variant` 를 바꿔 다시 뽑는다.
- 스프라이트 프레임은 `post.frame_differences` 로 이웃 프레임 차이를 본다. 값이 유난히 큰 프레임은 캐릭터가 튄 것이다.
- 색을 꼭 맞춰야 하면 `post.reduce_palette(im, palette=[…])` 로 게임 공통 팔레트에 붙인다(픽셀 아트용).

## 한계

- 참조를 넣어도 화소 단위로 같은 캐릭터는 아니다. 무늬의 줄 수, 손가락 같은 작은 것이 바뀔 수 있다.
- 3면 시트는 직교 도면이 아니다. 모델링 참고용이다.
- 이 문서의 결과는 대부분 한 번씩만 해 본 것이다. 다른 그림체(사실적, 어두운 분위기)에서는 다를 수 있다.
