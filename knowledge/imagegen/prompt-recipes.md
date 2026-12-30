# 게임 에셋 종류별 프롬프트 틀

모두 실제로 돌려 본 것이다(2026-12-30, `gpt-image-2.6-flare` / `-sunburst`). 그림은 `samples/`, 프롬프트 원문은 `samples/manifest.json` 에 있다.
틀은 `asset-studio/image/styles/*.json` 에 프리셋으로 들어 있다. 프롬프트는 영어로 썼다(한글 프롬프트는 시험하지 않았다. 「미확인」).

## 공통 요령 「확인·실행」

1. **세 덩어리로 쓴다**: 무엇인가(한 문장) → 어떤 그림체인가 → 하지 말 것. 프리셋이 앞뒤를 붙이므로 본문에는 "무엇"만 쓴다.
2. **"하지 말 것"을 꼭 적는다**: `no text, no ground shadow, no background elements, no border`. 안 적으면 바닥 그림자나 장식이 붙는다.
3. **글자는 따옴표로 정확히**: `reading exactly "CRYSTAL DEPTHS"`. 위치도 적는다(`Top left:`, `Bottom right:`).
4. **수를 적는다**: `Exactly 4 columns by 2 rows, 8 frames`, `three gems (red, green, blue)`. 적은 수는 잘 지켰다.
5. **적지 않은 것은 모델이 채운다**: sunburst 가 썸네일의 로봇에 모자와 가방을 더했다. 싫으면 `no hat, no extra accessories` 처럼 막는다.
6. **작게 만들 수 없다**(최소 약 66만 화소). 1024 로 만들고 `post.py` 로 줄인다.
7. **먼저 low**. low 로도 글자와 세부가 맞았다. 마음에 드는 것만 medium 으로 다시.

## 1. UI 아이콘 — 프리셋 `ui-icon`

```
A single game UI icon.
{무엇: a round wooden shield with an iron rim and boss}
Chunky stylized hand-painted look, thick dark outline, bright saturated colors, soft top-left highlight.
One object only, centered, filling about 80% of the frame, fully visible with nothing cropped.
No text, no letters, no frame, no ground shadow, no background elements.
```
매개변수: flare, 1024x1024, low, `background=transparent`, png. 후처리: `clean_alpha, trim:pad=16, pad_square, fit:size=256`.

- 잘 된 예: `iconset_contact.jpg` — 8개(동전, 보석, 하트, 열쇠, 방패, 칼, 폭탄, 지도)가 같은 문구만으로 한 세트처럼 나왔다. 8개 모두 한 번에 통과.
- 주의: 투명 PNG 의 불투명부 알파가 252~253 이다. `clean_alpha` 를 꼭 거친다.
- 안 된 예: `styleref_alpha_ref_fail.jpg` — 투명한 아이콘을 참조로 넣으니 배경이 투명하지 않게 나왔다. 참조는 회색에 깔아 보낸다(`styleref_flat_ref_ok.jpg`).

## 2. 타일 텍스처 — 프리셋 `lowpoly-texture`

```
Seamless tileable game texture, flat top-down orthographic view.
{무엇: worn wooden floor planks running left to right, with nails and knots}
Hand-painted stylized look with broad brush strokes and soft color variation, suited to low-poly 3D models.
Even flat lighting, no cast shadows, no perspective, no vignette, no border, no text.
Pattern detail is evenly distributed and the edges wrap so the image repeats without visible seams.
```
매개변수: flare, 1024x1024, low, png.

- 잘 된 예: `tileset_grass_2x2.jpg`, `tileset_sand_2x2.jpg`, `tileset_lava_2x2.jpg` — 2x2 로 이어 붙여도 눈에 띄는 선이 거의 없다.
- 그래도 수치로는 완전하지 않다. `post.py seam` 의 비율(가장자리 차이 ÷ 안쪽 이웃 차이): 풀 2.22, 모래 2.25, 용암 2.82, 널빤지 3.21. 1.5 이하를 목표로 한다.
- **고치는 법 A — 마스크 편집** (`examples/seam_repair.py`, 호출 1회): 반 칸 밀어 이음매를 가운데로 → 십자 띠 마스크 → 편집 → 되돌림. 널빤지 3.21 → 0.73, 용암 2.82 → 1.13 (`planks_repair_full_2x2.jpg`).
- 안 된 예: `planks_repair_composite_fail_2x2.jpg` — 편집 결과에서 띠만 잘라 원본에 붙였더니 널빤지 선이 띠 경계에서 어긋났다. 모델이 마스크 밖도 조금 다시 그리기 때문이다. 선이 뚜렷한 무늬는 **결과 전체**를 쓴다.
- **고치는 법 B — 섞기** (`post.make_seamless`, 호출 0회): 가장자리 띠를 반대쪽과 섞는다. 비율은 1.0~1.4 로 내려가지만 돌바닥에서는 띠 안이 흐릿하게 겹쳐 보였다. 풀·모래 같은 잔무늬에만 쓴다.
- 방향 있는 무늬는 방향을 적는다(`running left to right`).

## 3. 2D 스프라이트 한 장 — 프리셋 `sprite-cel`

```
2D game sprite.
{무엇}
Cel-shaded flat colors with two-tone shading, clean dark outline of even weight, side view unless stated otherwise.
Whole subject visible with empty margin around it. No text, no ground shadow, no background.
```
이 프리셋 문구 그대로는 돌려 보지 않았다. 「미확인」 같은 문구 조각(cel-shaded, dark outline)은 시트 실험에서 잘 통했다.

## 4. 픽셀 아트 — 프리셋 `sprite-pixel`

```
Pixel art game sprite in a 32x32 pixel style drawn with large, clearly visible square pixels.
{무엇: a green slime monster with two big eyes}
Limited palette of about 12 flat colors, hard edges, no anti-aliasing, no gradients, no blur, dark 1-pixel outline.
Whole subject visible and centered. No text, no background.
```
- 결과(`pixel_raw_flare.jpg`)는 1024 그림 안에 "큰 네모 화소처럼 보이게" 그린 것이다. 진짜 격자가 아니다.
- 후처리 `clean_alpha, trim, pad_square, fit:size=64;resample=nearest, reduce_palette:colors=16` 을 거치면 64x64, 15색이 된다(`pixel_post_64.png`, 확대본 `pixel_post_64_x4.png`).
- 한계: 모델의 화소 격자와 우리가 줄이는 격자가 딱 맞지 않아 외곽선 두께가 들쭉날쭉할 수 있다. 줄인 뒤 눈으로 본다.

## 5. 스프라이트 애니메이션

### 5-A. 한 장에 격자로 — 프리셋 `sprite-sheet`

```
Sprite sheet for a 2D game animation.
A small round orange fox character with a big tail, run cycle facing right.
Exactly 4 columns by 2 rows, 8 frames.
Frame 1: contact, front legs stretched forward, back legs stretched back.
Frame 2: body low, legs gathering under the body.
…(프레임마다 한 줄)…
The tail and ears bounce with the motion.
Equal-size cells in a strict grid, frames in reading order (left to right, top to bottom), the same character
at the same scale in every cell, feet on the same baseline in each row, clear empty gap between cells. …
```
매개변수: sunburst, 1024x640, low, transparent. 그 뒤 `post.py sheet --cols 4 --rows 2`.

- 잘 된 예: `sheet8_sunburst.jpg` → `sheet8_sliced_run.gif`. 4열 2행이 정확히 나왔고(투명 틈으로 자동 인식), 프레임마다 자세가 다르다.
- 안 된 예: `sheet16_flare.jpg`, `sheet16_sunburst.jpg` → `sheet16_flare_sliced.gif`. "run cycle, 4x4, 16 frames" 만 적었더니 칸 수는 맞지만 비슷한 자세가 되풀이되고 순서가 이어지지 않는다.
- 배운 것: **프레임별 자세를 글로 적어야 한다. 프레임은 8개 이하로.** 디즈니 12원칙의 말(anticipation, squash and stretch, follow-through)을 프레임 설명에 넣으면 된다(예: "body low" = 움츠림, "tail bounces" = 따라오는 움직임).
- 한계: 프레임 사이 캐릭터 크기와 위치가 조금씩 다르다. `align_frames` 가 발 위치를 맞춰 주지만 크기 떨림은 남는다. 반복 재생하면 미세하게 떨린다.

### 5-B. API 가 직접 GIF 를 — `examples/gif_animation.py`

```
A small round orange fox character running in place, side view facing right, cel-shaded flat colors,
plain background, looping run cycle.
```
매개변수: `output_format=gif`, `frame_count=4~8`, `frame_duration_ms=80~120`.

- 잘 된 예: `gif_run_sunburst_8f.gif`(8프레임), `gif_run_flare_4f.gif`, `gif_coin_transparent_flare.gif`(동전 회전, 투명 배경).
- **기존 그림을 움직이기**: edits 에 캐릭터 그림을 넣고 `Animate exactly this robot character waving hello … looping` → `gif_robot_wave_edit_flare.gif`. 디자인이 유지된 채 손을 흔든다.
- 격자 시트보다 프레임 사이가 더 잘 이어졌다(같은 자리에 같은 크기로 나온다). 토큰은 1024x640 에서 1584(프레임 수와 무관해 보임).
- 한계: GIF 는 256색이다. 프레임을 꺼내 아틀라스로 묶을 수 있지만(`--atlas`) 색 띠가 생길 수 있다. 게임에 넣을 최종본은 눈으로 확인한다.

## 6. 캐릭터 컨셉과 3면 시트 — 프리셋 `concept-art`, `character-sheet`

컨셉(글 → 그림):
```
Full body character concept of a young explorer robot with a round white head, one big cyan eye, yellow scarf,
small backpack with an antenna, short legs. Stylized low-poly-friendly toy look, front view, neutral A-pose,
plain light gray background.
```
3면 시트(컨셉 그림을 edits 에 넣고):
```
Create a character turnaround sheet of exactly this character: three full-body views side by side on a plain
light gray background — front view, left side profile view, back view. Same proportions, same colors, same outfit
details (yellow scarf, backpack with antenna, cyan eye) in every view. Neutral A-pose, feet on the same baseline,
evenly spaced, no text, no labels.
```
- 잘 된 예: `turnaround_sunburst.jpg`. 지켜야 할 특징을 괄호 안에 다시 적은 것이 도움이 됐다고 본다(비교 실험은 안 함. 「미확인」).
- `front view, neutral A-pose, plain background` 는 3D 모델링 참고용으로 꼭 넣는다.
- 한계: 진짜 직교 투영이 아니다. 세 면의 키와 폭이 화소 단위로 맞지는 않는다. 모델링의 "참고 그림"이지 "도면"이 아니다.

## 7. 썸네일·로고 — 프리셋 `thumbnail`

```
Eye-catching game thumbnail, 16:9.
{장면 묘사}. Top left: big chunky yellow title text "ROBO RUSH". Bottom right: a red starburst badge with white text "NEW!".
Bold dynamic composition with one clear focal point, bright saturated colors, strong contrast, readable at small size.
Any text must be large, chunky and spelled exactly as given.
```
매개변수: sunburst, 1536x864, medium.
- 잘 된 예: `thumb_sunburst.jpg`, `thumb_flare.jpg`, `text_*.jpg`(한글 "시즌 2 업데이트" 포함).
- 「미확인」 로블록스 썸네일·아이콘의 정확한 규격은 여기서 확인하지 않았다. 올리기 전에 규격에 맞춰 `post.fit` 으로 맞춘다.

## 8. 여러 그림 합치기 (edits, 참조 2장 이상)

```
The robot character from the first image proudly holding up the red potion from the second image in its right hand.
Keep the robot's design and the potion's design exactly. Full body, plain light gray background.
```
- 잘 된 예: `multiref_flare.jpg`, `multiref_sunburst.jpg`. "first image", "second image" 로 가리키면 된다.
- 비용: 참조 한 장마다 입력 1024토큰.

## 안 통한 것 모음

| 한 것 | 결과 | 대신 |
|---|---|---|
| 시트에 "run cycle" 만 적음 | 비슷한 자세 반복 | 프레임별 자세를 적는다 |
| 투명한 참조 + 투명 배경 요청 | 어두운 배경이 칠해짐 | 참조를 회색에 깔아 보낸다(도구가 자동으로 함) |
| 마스크 편집 결과에서 마스크 부분만 합성 | 선이 어긋남 | 결과 전체를 쓴다 |
| `make_seamless` 를 큰 무늬에 씀 | 겹쳐 흐릿함 | 마스크 편집으로 고친다 |
| `seed` 로 같은 그림 다시 얻기 | 매개변수가 없음 | 캐시와 참조 그림을 쓴다 |
| `input_fidelity=high` | 모델이 지원 안 함 | 프롬프트에 "exactly this character" + edit_state |
| 512x512 로 싸게 만들기 | 최소 화소 미달로 거절 | 1024x640 이 가장 작다(450토큰) |
