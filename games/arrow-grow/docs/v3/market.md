# 화살 키우기: 몇 달 가는 게임이 되려면 (시장 조사)

조사일 2027-01-01. `knowledge/design/`의 두 문서에 이미 있는 것은 되풀이하지 않았다.

## 읽는 법: 근거의 세기

- 「확인」: 원문을 직접 읽었다. 로블록스 공식 문서(creator-docs)와 우리 저장소뿐이다. `[문서:○○]` 는 맨 아래 목록에 주소가 있다.
- 「미확인·검색」: 검색 결과에 나온 요약만 봤다. **원문 사이트(위키, 공략, 기사)는 이 환경에서 모두 막혀 있었다.** 값은 지역 가격과 갱신으로 달라질 수 있다. 공략 사이트에는 계정·상품권을 파는 곳도 섞여 있다.
  검색 요약이 문장마다 출처를 밝히지 않은 것도 있다. 그때는 가장 가까운 기사를 달았으므로, **링크를 열면 그 값이 없을 수도 있다.** 큰 결정 전에 원문을 본다.
- 「미확인·추정」: 근거 없이 우리가 생각한 것이다.

**가격은 게임 안 상점에서 사람이 다시 봐야 한다.** 이 문서의 외부 가격은 모두 「미확인·검색」이다.

## 먼저 결론

1. **가장 급한 문제는 상점이 아니라 길이다.** 지금은 보통 사람이 1시간 19분이면 마지막 화살(달)을 얻는다. 「확인: games/arrow-grow/docs/v2/metrics.md, 우리 모형의 계산값」 몇 달은커녕 이틀째 할 일이 없다.
2. 오래 사는 게임은 **새 콘텐츠보다 같은 콘텐츠를 다시 쓰는 장치**를 겹친다: 환생, 겉모습 변이와 도감, 나뉜 파밍, 몇십 분 시간표, 주간 겨루기.
3. 조사한 12개 게임에서 가장 흔한 상품은 **행운, 자동·속도, 배수**다. 그런데 행운과 "더 많이 떨어짐"은 유료 확률형 규칙에 걸린다. 우리는 **꾸미기, 편의, 시즌권**으로 간다.
4. 돈을 파는 순간 경제 전체가 묶인다. **골드·재료·행운을 Robux로 팔지 않는 것**이 가장 싸고 안전한 길이다.

---

## 1. 게임 12개의 지속 장치

모두 「미확인·검색」. 빈칸은 **못 찾음**이다.

| 게임 | 환생 | 재화·나뉜 파밍 | 도감·변이 | 비운 동안 | 시간표·함께 |
|---|---|---|---|---|---|
| Steal a Brainrot | 첫 환생에 게임 돈 50만~100만과 정해진 캐릭터 2종. 17~19단계까지 있다는 자료. 단계마다 기지 잠금 +10초, 배수. 게임 돈은 지워짐 ([1][sab1], [2][sab2]) | 게임 돈 중심 | 골드 1.25배, 다이아 1.5배, 무지개 10배. **변이마다 도감이 따로** 있고, 채우면 배수 +0.5와 그 색 기지 ([3][sab3]) | 못 찾음 | 매시 정각 행사(2025년 자료), 운영자가 직접 여는 행사 ([4][sab4]) |
| Grow a Garden | 못 찾음 | 씨앗·도구·알 가게가 따로. 5분, 5분, 30분마다 새 물건 ([5][gag1]) | 날씨가 변이를 준다. 2배부터 150배까지 ([6][gag2]) | 접속 안 해도 자란다 ([7][gag3]) | 밤에 33% 확률로 붉은 달 등. 날씨가 수십 가지 ([6][gag2]) |
| Steal An Egg | 게임 돈과 점프력을 지우고 영구 돈 배수 | 게임 돈, 이동 장비 | 변이 5종, 일부는 행사 때만 | **접속 안 해도 번다** ([8][sae1]) | 계절 행사. 몇 분마다인지는 못 찾음 |
| Pet Simulator 99 | 25번 구역에서 첫 환생(75만 코인이라는 옛 자료). 코인과 구역을 지우고 펫·다이아는 남김. **환생마다 새 기능**: 2번째에 길드·자동 부화 ([9][ps1]) | 코인, 다이아, 세계별 코인 | 금·무지개·빛나는 펫 | 못 찾음 | **길드전 보통 1주**, 등수별 보상은 길드 전원 ([10][ps2]) |
| Arise Crossover | 못 찾음 (등급제) | 현금, 보석, **티켓**. 던전 E~SS 등급이 재료를 가른다: C·B는 희귀 가루, A 이상은 전설 가루 ([11][ar1]) | 그림자 수집 | 못 찾음 | 던전 문이 **30분마다 열려 15분 유지** ([11][ar1]) |
| Anime Eternal | 못 찾음 | 월드와 레이드가 갈린다. 레이드는 **열쇠**로 들어가 토큰을 얻는다. 하루 1개만 파는 열쇠도 있다 ([12][ae1]) | 힘·칭호 수집 | 못 찾음 | 1,000단계 파도 레이드 ([12][ae1]) |
| Sol's RNG | 못 찾음 | 물약, 장비 제작 | 희귀 오라. **특정 환경(바이옴)일 때 확률이 몇 배** ([13][sol1]) | 접속한 채 자동 굴림. 20분마다 다시 접속 ([14][sol2]) | 환경 변화가 시간표 노릇 |
| Plants vs Brainrots | 돈과 보스 단계를 지우고 식물·장비는 남김. 환생마다 새 보스, 행운, 벌이 ([15][pvb1]) | 식물, 알, 장비 | 골드, 다이아, 무지개, 은하 | 못 찾음 | 날씨 행사. 갱신 1시간 전 운영자 행사 ([16][pvb2]) |
| Bubble Gum Simulator Infinity | 못 찾음 | 코인, 티켓, 진주 ([17][bg1]) | 펫 수집 | 못 찾음 | 15단계 시즌권 ([18][bg2]) |
| The Forge | 못 찾음 | 광석 → 제작, 골드 | 광석 종류, 종족 | 못 찾음 | 못 찾음 |
| Fisch | 못 찾음 | 물고기, 낚싯대 | 도감·변이가 있다고 알려짐. 이번 검색으로는 못 확인 | 못 찾음 | 못 찾음 |
| Bee Swarm Simulator | 못 찾음 | 꽃밭, 꿀, 제작 재료 | 벌 종류 | 못 찾음 | 갱신이 드문데도 오래 산다. 2026년 11월 편의 갱신이 긴 공백을 끝냄 ([19][bee1]) |

**첫 환생까지의 시간: 믿을 만한 값을 찾지 못했다.** 검색을 두 번 했지만 비용만 나오고 분 단위 시간은 없었다. 우리 값은 직접 시험해서 정해야 한다.

### 여기서 읽히는 것 (우리 해석)

- **환생은 숫자만 주지 않는다.** PS99와 Plants vs Brainrots는 환생마다 새 기능이나 새 보스를 준다. 모은 것은 남긴다.
- **변이는 가장 싼 콘텐츠다.** 같은 물건의 색을 바꿔 도감이 몇 배가 된다. 공식 문서도 색만 조금 바꾼 변형을 꾸준한 갱신의 이상적인 예로 든다. 「확인 [문서:content-updates]」
- **나뉜 파밍은 세 방식이다**: 장소, 등급, 입장권. 정해진 시간에만 열리는 문은 "지금 무엇을 할까"를 바꿔 준다.
- 비운 동안의 벌이는 두 게임에서만 나왔다. 모두가 하는 장치라고 말할 수 없다.

---

## 2. 사람들은 무엇에 돈을 쓰나

### 게임별 상품과 가격 (Robux, 모두 「미확인·검색」)

| 게임 | 상품 |
|---|---|
| Pet Simulator 99 | Auto Farm 175, Auto Tap 350, +15 펫 375, VIP 400, +15 부화 625, 보육원 칸 625, Ultra Lucky 800, Magic Eggs 1,200, 빛나는 펫 확률 1,600, Huge Hunter 3,250 ([a][p1], [b][p2], [c][p3]) |
| Steal a Brainrot | 2배 돈 299(옛 자료 119), VIP 375~499, 운영자 명령 4,999~7,999, 서버 행운 2배 249 ([d][p4], [e][p5]) |
| Steal An Egg | 2배 돈 239~399, 성장 속도 2배 340~467, 모두 자라게 하기 약 160 ([f][p6], [g][p7]) |
| Grow a Garden | 가게 바로 채우기 79(알 90), 시즌권 749 ([h][gag1], [i][p8]) |
| The Forge | 빠른 제작 299, 어디서나 팔기 349, 후원자(경험치·행운 +10%, 칭호) 379, 더 좋은 제작 449~499, 어디서나 제작 549, 행운 토템 75, 돈 묶음 49부터 ([j][p9], [k][p10]) |
| Fisch | 감정 행운 399, 어디서나 팔기 399, 경험치 2배 199~239, 감정 표현 99 ([l][p11]) |
| Sol's RNG | 빠른 굴림 100, VIP 249~299, VIP+ 350, 상인 순간이동 40. **자동 굴림은 무료**(그룹 가입) ([m][sol2], [n][p12]) |
| Blox Fruits | 200~3,000 범위. 돈 2배 450, 보스 드롭 2배 350, Dark Blade 1,200 ([o][p13], [p][p14]) |
| Arise Crossover | 경험치 2배 349. 그 밖에 현금 2배, 보석 2배, 자동 공격, 큰 창고. **놀아서 번 티켓으로도 살 수 있다** ([q][p15], [r][p16]) |
| Bubble Gum Simulator Infinity | 무한 껌 319, VIP 껌 119, 시즌권 249. 3개 부화, 빠른 부화, 행운 2배 ([s][bg1], [t][bg2], [u][p17]) |
| Anime Vanguards | 시즌권 799, 10단계 건너뛰기 999, 빛나는 유닛 확률 1,299, 창고 149 ([v][p18], [w][p19]) |
| Bee Swarm Simulator | 꽃가루 2배와 꿀 속도 2배 패스가 있다 「확인 [문서:contextual-purchases]」. 곰 벌 800 「미확인·검색 [x][p20]」 |

### 상품 종류의 순위

**판매액 순위는 못 찾았다.** 로블록스는 상품별 매출을 공개하지 않는다. 아래는 위 표의 12개 게임 가운데 **몇 곳이 파는지를 우리가 센 것**이다. 많이 판다는 뜻이지 많이 팔린다는 뜻이 아니다. 검색에서 빠진 상품이 있을 수 있다.

| 순위 | 종류 | 게임 수 | 우리에게 |
|---|---|---|---|
| 1 | 행운·희귀 확률 | 8 | **팔지 않는다.** 유료 확률형이다 |
| 1 | 자동·속도·건너뛰기 | 8 | 자동은 무료로. 건너뛰기는 안 판다 |
| 3 | 돈·경험치 배수 | 7 | 강해지는 상품이다. 팔지 않는다 |
| 4 | VIP·후원자 묶음 | 5 | 꾸미기와 칭호만 묶으면 가능 |
| 5 | 추가 칸 | 4 | 도감·장식 칸이면 가능 |
| 6 | 시즌권 | 3 | 꾸미기 보상이면 가능 |
| 7 | 어디서나 하기 | 3 | 편의. 가능 |
| 8 | 재화 묶음 | 2 | 팔지 않는다 |
| 9 | 순수 꾸미기 | 1~2 | **우리 중심 상품** |

이어 하기(부활)는 키우기 게임 12개에서 나오지 않았다. 공식 문서의 예는 공포 게임 Doors다. 「확인 [문서:monetization-foundations]」 결투장에는 어울리지만 겨루기를 해친다.

### 매출에 관해 나온 말

- 한 통계 사이트는 "상위 게임 매출 대부분은 여러 번 사는 상품"이라 한다. 많이 버는 종류로 재화 묶음, 알·상자, 시간제 강화, 칸을 꼽는다. 「미확인·검색 [가][m1]」 근거 자료는 못 봤다.
- 2026년 1월 매출 상위가 총 게임 스킨 쪽으로 옮겨 갔다는 기사들이 있다. RIVALS는 무기 스킨, Dress to Impress는 옷, Brookhaven은 집이다. 「미확인·검색 [나][m2], [다][m3]」 **꾸미기만으로도 크게 벌 수 있다는 가장 강한 예**다.
- 둘러보는 사람은 **바로 눈에 띄는 것**을, 눌러앉은 사람은 **시즌권처럼 오래 가는 것**을 더 좋아한다. 「확인 [문서:monetization]」

---

## 3. 로블록스 정책

이미 아는 것(확률 공개, 구독 단가, 지역 가격 범위)은 `roblox-market.md`에 있다. 새로 중요한 것만 적는다.

### 확률형 「확인 [문서:paid-random-items]」

- **확률을 바꾸는 것도 확률형이다.** 문서의 목록에 행운 강화, 천장, **"Enhanced resource drops"(늘어난 재료 드롭)**, 확률 올리기 두루마리가 들어 있다.
  → 보스 화살 확률 강화를 팔면 확실히 걸린다. "재료 2배"도 걸린다고 보고 피한다(해석).
- 막힌 이용자에게는 여섯 가지 처리 가운데 하나를 한다. **돈 없이 얻는 길을 주거나, 기댓값만큼의 값에 바로 팔기**도 된다. 예: 10 Robux 상자에서 5%인 칼은 200 Robux.
- 놀이로만 얻는 무작위는 확률 공개 의무가 없다. 우리 보스 드롭이 여기에 든다. **그래도 보여 준다**(믿음을 얻는다).

### 나라 제한

- 나라마다 코드에 적지 않는다. 나라·나이·기기를 보고 `PolicyService`가 답한다. 「확인 [문서:monetization]」 나라 목록은 공식 문서에서 못 찾았다.
- 벨기에는 2018년부터 막힘, 확률 공개의 세계 적용은 한국 법이 계기라는 기사. 「미확인·검색 [라][g1], [마][g2]」
- 호주는 2024년 9월부터 돈으로 사는 무작위가 있으면 M 등급(15세 미만에게 권하지 않음, 권고)이다. 「미확인·검색 [바][g3]」
- 브라질, 네덜란드, 영국은 못 찾았다.

### 거래

- `IsPaidItemTradingAllowed`가 거짓이면 산 물건의 교환을 막는다. 「확인 [문서:paid-random-items]」
- 지역 가격 때문에 싼 나라에서 사서 비싼 나라에 넘기는 일이 생긴다. 막으려면 `GetUsersPriceLevelsAsync`로 두 사람의 가격 수준을 비교한다. 「확인 [문서:regional-pricing]」
- → **처음에는 거래를 넣지 않는다.** 사기, 물가, 정책 세 가지를 한꺼번에 떠안는다(해석).

### 미성년

- "지금 사라", "마지막 기회" 대신 "물건 보기", "상점 열기"를 쓴다. 시계가 다시 도는 가짜 마감은 안 된다. 「확인 [문서:monetization]」
- 보호자는 18세까지 자녀의 지출을 볼 수 있다. 「확인 [문서:kids-and-select]」
- 시드니 대학의 2026년 조사는 인기 게임 15개 중 14개에서 속이는 구매 설계를 봤다고 한다. 진 뒤에 사게 하기, "거의 될 뻔" 그림, 가짜 마감이 들어 있다. 「미확인·검색 [사][g4]」 → **보스에게 놓친 직후 상점을 띄우지 않는다.**
- 슬롯머신, 룰렛 모양은 돌릴 수 없어도 13세 이상 등급이 된다. 돌릴 수 있는 도박은 금지다. 「확인 [문서:content-ratings]」 → 보상 연출을 슬롯 모양으로 만들지 않는다.

### 보상형 광고

- 보상은 **상점에서 Robux로도 파는 상품**이어야 한다. 무작위가 아니고, **재화를 부풀리거나 경제를 깨지 않아야** 한다. 진행을 막는 문으로 쓰면 안 된다. 「확인 [문서:rewarded-video-ads]」
- 이용자 423명 조사(2026년 2월): 원하는 보상은 진행 81%, 꾸미기 48%, 접근권 22%. 「확인 [문서:rewarded-video-playbook]」
- 한 접속에 2~3번 보여 주라는 권장이 있다. 돈을 쓸 것 같은 사람에게는 숨길 수 있다. 「확인, 같은 문서」
- → **우리와 부딪친다.** 진행 보상을 광고로 주려면 그것을 Robux로도 팔아야 한다. 처음에는 광고를 넣지 않는다. 넣는다면 "꼬리 빛 30분 빌리기" 같은 꾸미기다.

### 가격

- 가격 자동 시험은 한 달 거래 6만 건쯤부터 쓸모가 있다. 「확인 [문서:price-optimization]」 처음에는 못 쓴다.

### "돈으로 안 강해진다"와 "편의를 판다"의 예

| 방식 | 예 | 반응 |
|---|---|---|
| 꾸미기만 | RIVALS: 스킨 상자 249, 시즌권 | 실력이 순위를 정하니 공정하다는 평. 평 하나에 근거함. 「미확인·검색 [아][m4]」 상자는 확률형이라 우리는 따라 하지 않는다 |
| 편의 | The Forge: 어디서나 팔기·제작 | 반응 자료 못 찾음 |
| 자동은 무료, 속도만 팜 | Sol's RNG | 반응 자료 못 찾음 |
| 놀아서도 살 수 있는 패스 | Arise Crossover의 티켓 | 티켓으로 패스부터 사라는 공략이 있다 「미확인·검색 [r][p16]」 |
| 힘을 팖 | Anime Defenders: 소환 재화 1개 249 | 2024년 큰 반발. 개발사가 잘못을 인정하고 무료 경로를 늘림 「미확인·검색 [자][f1]」 |
| 힘을 팖 | Grow a Garden | Robux 판매가 지나치다는 불만 「미확인·검색 [차][f2]」. 그래도 크게 벌었다 |

공식 문서도 마음에 안 드는 방식이면 이용자가 **싫어요를 누르기 쉽다**고 적는다. 「확인 [문서:monetization]」
"돈으로 이기는 게임은 이용자가 30%쯤 빠진다"는 말도 나왔지만 출처 자료가 없어 쓰지 않는다. 「미확인·검색 [가][m1]」

---

## 4. 점점 화려해지는 것

### 잘한 예

- **Vampire Survivors**: 처음엔 조금, 끝에는 화면을 덮는다. "빛나는 시각 과부하"가 칭찬의 이유다. 「미확인·검색 [카][v1]」 상자를 열 때는 **모든 것을 멈추고** 빛이 돈다. 만든 이는 도박 앱 경험이 상자 열기에만 영향을 주었다고 말했다. 「미확인·검색 [타][v2]」
- **PS99, Steal a Brainrot**: 희귀할수록 색이 바뀌고, 도감을 채우면 **기지 전체**의 모습이 바뀐다. 「미확인·검색 [3][sab3]」 성장이 남에게도 보인다.

### 지나친 예

- **Vampire Survivors 후반**: 어떤 무기는 10분이면 화면을 까맣게 덮는다는 불만, 무기별로 흐리게 해 달라는 요청, 끝에서 너무 느려지고 효과가 사라진다는 글이 있다. 「미확인·검색 [파][v3], [하][v4]」 번쩍임 끄기가 있어도 후반은 여전히 어지럽다는 평. 「미확인·검색 [거][v5]」
- **Bee Swarm**: 한 꽃밭에 20명의 벌이 모이면 약한 기기에서 느려진다는 평. 「미확인·검색 [너][v6]」 → **남의 효과가 진짜 문제다.**

### 로블록스의 벽 「확인」

- 입자 방출기 하나는 1초에 400개까지, **모바일은 100개까지**다. [문서:particle-emitters]
- 값을 정하는 것은 개수만이 아니라 **화면을 덮는 넓이와 반투명이 겹친 층수**다. [문서:particle-emitters]
- 입자와 그림은 묶어 그리기가 어렵다. 입자 설정을 자주 바꾸면 크게 느려진다. [문서:improve]
- 로블록스 설정의 "움직임 줄이기"는 `GuiService.ReducedMotionEnabled`로 읽는다. [문서:accessibility] **지금 우리 게임은 이 값을 읽지 않는다.** 「확인: src 검색」 우리 번쩍임 단추의 첫 값으로 쓰면 좋다.

### 우리 규칙 (해석)

화려함은 **양이 아니라 종류**로 키운다. 우리는 이미 10번 성에서 초당 51.5발이 보인다. 「확인: metrics.md」 더 늘릴 자리가 없다.
성장 순서: 색 → 꼬리 → 맞는 자국 → 소리의 낮은 층 → 하늘과 성의 변화 → 한 번뿐인 큰 연출. 한 단계가 오르면 옛 효과 하나는 **줄인다**.

---

## 5. 오래 누르기와 자동 사격

### 다른 게임

| 방식 | 예 (「미확인·검색」) |
|---|---|
| 자동 무료 | Sol's RNG 자동 굴림 ([m][sol2]) |
| 자동 판매 | PS99 Auto Farm 175·Auto Tap 350, Arm Wrestle Simulator 자동 누르기 800 ([a][p1], [너2][h1]) |
| 자동이 수동보다 약함 | RIVALS 자동 사격은 순위전에서 크게 느려진다 ([더][h2]) |

### 접근성 지침

- 마이크로소프트 지침 107: 오래 누르는 조작에는 켜고 끄기나 자동 누름을 준다. **자동 사격이 예로 나온다.** 「미확인·검색 [러][h3]」
- Game Accessibility Guidelines: 게임 내내 누르고 있어야 하면 켜고 끄기를 준다. 「미확인·검색 [머][h4]」
- 그래서 **자동 사격을 돈 받고 팔지 않는다.** 손이 아픈 사람에게 돈을 받는 꼴이다(해석).

### 자동으로 두면 잃는 것

- 재는 자료는 못 찾았다. 방치와 가벼운 게임의 참여 차이가 뚜렷하지 않다는 예비 연구가 하나 나왔다. 「미확인·검색 [버][h5]」
- 개발자들의 권고: **직접 하는 쪽이 늘 더 벌어야** 하지만, 방치가 벌처럼 느껴지면 안 된다. 「미확인·검색 [서][h6], [어][h7]」
- 우리 추정: 성문을 부수는 손맛, 황금 보스에 반응하는 긴장이 사라진다.

### 로블록스의 벽 「확인 [문서:Player.Idled]」

조작이 없으면 2분쯤 뒤 `Idled` 신호가 오고, **20분이 넘으면 자동으로 끊긴다.** 켜 둔 채 자리를 비우는 키우기는 오래 못 간다. 그러니 "비운 동안 벌이"는 접속이 끊긴 시간을 재서 준다. 끊김을 피하는 꼼수는 넣지 않는다.

### 추천

- 기본은 지금처럼 누르고 있기. 설정에 **"한 번 누르면 계속 쏘기"를 무료로** 둔다.
- 계속 쏘기의 피해는 같게 한다. 대신 **손을 대면 더 얻는 것**을 둔다: 금 간 자리 겨누기, 황금 보스, 폭풍 때 방향 고르기.

---

## 6. 오래 못 가는 까닭

| 까닭 | 근거 | 우리에게 나타나는 모습 |
|---|---|---|
| **끝 콘텐츠 고갈** | 도전과 콘텐츠를 다 쓰면 열심인 사람도 지루해한다 「확인 [문서:liveops-essentials]」 | 1시간 19분에 끝. **지금 바로 걸린다** |
| **갱신 부담** | 로블록스는 매주를 이상, 매달을 최소라 한다 「확인 [문서:monetization]」. 그러나 PS99는 매주 갱신을 되살렸다가 그만뒀다. Grow a Garden도 주간 행사를 새롭게 유지하기가 너무 어렵다고 했다 「미확인·검색 [저][f3], [처][f4]」 | 큰 팀도 못 지킨 약속이다. 매주 새 성은 안 된다 |
| **물가 상승** | 행사로 골드가 넘치면 살 까닭이 사라지고, 끝난 뒤 매출도 준다. **행사 재화를 따로 두는 것이 가장 안전하다** 「확인 [문서:balance-virtual-economies]」 | "돈 전용 파밍"을 쓸 곳 없이 넣으면 바로 생긴다 |
| **숫자만 커짐** | 새 어려운 콘텐츠의 보상이 옛것보다 약해 얻을 까닭이 없다는 불만(Anime Defenders 2024년 8월) 「미확인·검색 [커][f5]」 | 피해와 체력이 같이 오르면 느낌은 그대로다 |
| **거칠게 한 큰 갱신** | 긴 공백, 긴 점검, 서두른 갱신에 실망(Anime Last Stand 2026년 1월, 의견 글) 「미확인·검색 [터][f6]」 | 환생을 넣을 때 기존 진행을 지우면 같은 일이 난다 |
| 돈 냄새 | 3절의 Anime Defenders, Grow a Garden | |

- 반대 예: Bee Swarm은 갱신이 드물어도 산다. 「미확인·검색 [19][bee1]」 까닭은 확인하지 못했다. 제작, 임무, 수집이 겹쳐 있어서라고 추정한다.
- 공식 권장: 꾸준한 갱신 하나에 드는 일은 **3주 아래**로 묶고, 간격은 2주~한 달. 내용은 바로 다 먹지 못하게 벌어서 얻게 한다. 「확인 [문서:content-updates]」
- 시즌권은 한 달, 10단계쯤에서 시작하고 시즌 사이에 **1주 이상 쉰다**. 마지막 주는 경험치 2배로 뒤처진 사람을 돕는다. 「확인 [문서:season-pass-design]」

---

## 화살 키우기에 바로 쓸 것 열 가지

숫자는 모두 **시작값(추정)** 이다. Lune 모형으로 돌려 본 뒤 고친다.

1. **환생을 가장 먼저 만든다.** 달까지 1시간 19분이면 끝나기 때문이다(6절).
   지우는 것: 골드, 강화, 화살 단계. 남기는 것: 도감, 스킨, 환생 나무. 첫 환생은 달까지 기다리지 말고 **5번 성(보통 18분) 뒤**에 연다. 환생마다 숫자와 함께 **새 쏘는 법이나 새 성 규칙 하나**를 준다. 근거: PS99, Plants vs Brainrots.

2. **파밍을 세 길로 나눈다.** 기획자의 생각이 맞다. Arise의 등급 던전, Anime Eternal의 열쇠 레이드가 같은 꼴이다.
   - 금고 성: 골드만. 조각이 아주 많고 보스가 없다.
   - 재료 광산: 재료만. 오늘의 재료 하나가 2배.
   - 본 성: 다음 화살. 여기서만 화살이 나온다.

   나누기만 하면 정답은 하나가 된다. **지금 막힌 것에 따라 갈 곳이 달라지게** 비용을 짠다.

3. **쓸 곳을 먼저 정하고 벌 곳을 늘린다.** 골드는 강화와 환생 준비, 재료는 화살 벼리기, 행사 조각은 행사 상점에만. 행사 재화는 섞지 않는다. 근거: 공식 경제 문서. 재화는 셋을 넘기지 않는다(추정).

4. **변이 화살과 도감.** 화살 10종 × 보통·반짝·무지개·밤하늘 = 40칸. 새 모형 없이 색과 꼬리만 바꾼다. 보상은 작은 영구 보너스와 **성·하늘의 색**이다. 놀이로만 얻고 확률과 천장을 보여 준다. 근거: Steal a Brainrot의 변이별 도감, 공식 문서의 색 변형 권장.

5. **30분 시간표.** 정각과 30분에 서버 모두가 쏘는 거인이 온다. 15분 안에 아무 때나 도우면 된다. 사이에는 날씨(금비, 재료비, 별비)가 바뀐다. 근거: Arise의 30분·15분, Grow a Garden의 날씨. 놓쳐도 30분 뒤 또 온다. 정해진 시각에만 오라는 압박이 아니다.

6. **쉬는 동안의 벌이.** 세워 둔 작은 활이 골드를 모은다. 최대 8시간, 직접 할 때의 10~15%. 재료와 화살은 주지 않는다. 다시 오면 큰 상자 하나로 터뜨린다. 근거: 20분 자동 끊김, Steal An Egg·Grow a Garden, "직접 하는 쪽이 더 벌어야 한다".

7. **계속 쏘기는 무료.** 설정의 켜고 끄기로 둔다. 손을 대는 사람에게는 금 간 자리 보너스를 준다. 근거: 접근성 지침, Sol's RNG.

8. **화려함은 종류로 키우고 남의 것은 줄인다.** 환생 단계마다 꼬리·자국·소리·하늘이 하나씩 바뀐다. 초당 화살 수는 지금에서 멈춘다. 남의 화살은 줄여 그리는 설정을 두고, `ReducedMotionEnabled`를 읽는다. 큰 순간 앞에서는 잠깐 멈춘다. 근거: 4절의 모바일 입자 한도와 Vampire Survivors 후반 불만.

9. **상품은 이 순서로.** 가격은 표의 범위에서 고른 추정이다.

   | 차례 | 상품 | 시작 가격 |
   |---|---|---|
   | 처음 | 꼬리·맞는 효과·활 모양 (고른 것을 바로 삼) | 79~299 |
   | 처음 | 후원자: 칭호, 이름 색, 접속 효과 | 249 |
   | 유지율 확인 뒤 | 한 달 꾸미기 시즌권. 무료 줄 포함 | 249~499 |
   | 그다음 | 성 꾸미기, 서버에 터뜨리는 불꽃놀이 (여러 번 삼) | 29~99 |

   안 파는 것: 골드, 재료, 2배, 행운, 자동, 건너뛰기, 환생 단축.
   **솔직한 대가**: 흔한 상품 1~3위를 모두 포기한다. 이용자 한 명당 매출은 낮을 수 있다. 대신 확률형 규제와 반발을 피한다. 편의 상품(어디서나 강화하기)은 진행 속도를 바꾸지 않는 것만 나중에 실험한다.

10. **갱신은 2주에 하나, 데이터만으로.** 새 성 대신 새 변이, 날씨, 주간 규칙("이번 주는 성벽이 얼음")을 낸다. 한 주 단위 길드전은 환생과 결투장이 자리 잡은 뒤에 넣는다. 큰 갱신은 2~3달에 한 번. 근거: PS99와 Grow a Garden도 매주를 못 지켰다.

### 만드는 순서

환생 → 금고 성·재료 광산 → 변이 도감 → 쉬는 벌이·계속 쏘기 → 30분 거인·날씨 → 꾸미기 상점 → 시즌권·길드.
앞의 넷이 없이는 상점을 열어도 살 사람이 남지 않는다(해석).

### 검사할 숫자 (Lune 모형, 시작 목표)

- 첫 환생: 접속 뒤 20~30분
- 환생 한 바퀴: 첫 바퀴보다 짧게 시작해 서서히 길어짐
- 하루 30분 하는 사람이 **30일째에도** 도감이나 환생 목표가 남음
- 세 파밍 가운데 어느 하나가 쓰인 시간의 70%를 넘지 않음

---

## 찾지 못한 것

- 첫 환생까지의 실제 시간
- 상품 종류별 판매액과 구매율
- 화면 효과를 줄였을 때 유지율이 달라지는지
- 자동 사격을 넣은 뒤 이탈의 변화
- 나라별로 `ArePaidRandomItemsRestricted`가 참인 곳의 목록
- 유료 재화 몇 %가 적정한지, 재화는 몇 개가 알맞은지

**사람이 할 일 (1시간)**: Steal An Egg, Pet Simulator 99, Arise Crossover를 20분씩 한다. 첫 환생까지 몇 분인지 재고, 상점 화면을 찍어 가격을 2절 표와 맞춘다.

## 출처

공식 문서 「확인」. 앞부분은 `https://raw.githubusercontent.com/Roblox/creator-docs/main/content/en-us/` 이다.

| 이름 | 경로 |
|---|---|
| monetization | production/monetization/index.md |
| paid-random-items | production/monetization/paid-random-items.md |
| regional-pricing | production/monetization/regional-pricing.md |
| price-optimization | production/monetization/price-optimization.md |
| rewarded-video-ads | production/promotion/rewarded-video-ads.md |
| rewarded-video-playbook | production/promotion/rewarded-video-playbook.md |
| content-ratings | production/promotion/content-ratings.md |
| kids-and-select | production/publishing/kids-and-select.md |
| accessibility | production/publishing/accessibility.md |
| monetization-foundations | production/game-design/monetization-foundations.md |
| contextual-purchases | production/game-design/contextual-purchases.md |
| balance-virtual-economies | production/game-design/balance-virtual-economies.md |
| season-pass-design | production/game-design/season-pass-design.md |
| content-updates | production/game-design/content-updates.md |
| liveops-essentials | production/game-design/liveops-essentials.md |
| particle-emitters | effects/particle-emitters.md |
| improve | performance-optimization/improve.md |
| Player.Idled | reference/engine/classes/Player.yaml |

그 밖의 링크는 모두 「미확인·검색」이다. 본문에서 바로 열 수 있다.

[sab1]: https://allthings.how/steal-a-brainrot-rebirth-guide-first-rebirth-requirements-and-rewards/
[sab2]: https://beebom.com/steal-a-brainrot-rebirth-guide-levels-and-rewards/
[sab3]: https://www.sportskeeda.com/roblox-news/all-mutations-effects-steal-brainrot
[sab4]: https://www.sportskeeda.com/roblox-news/when-next-event-steal-brainrot
[gag1]: https://gameboost.com/blog/when-do-shops-restock-gag
[gag2]: https://www.ofzenandcomputing.com/roblox-grow-a-garden-weather-events/
[gag3]: https://tech.yahoo.com/gaming/articles/millions-flocking-grow-virtual-gardens-160456564.html
[sae1]: https://earnaldo.com/blog/steal-an-egg-beginner-guide
[ps1]: https://thenerdstash.com/how-to-rebirth-in-pet-simulator-99
[ps2]: https://pet-simulator.fandom.com/wiki/Clan_Battles_(Pet_Simulator_99)
[ar1]: https://sportskeeda.com/roblox-news/arise-crossover-dungeons-locations-spawn-details
[ae1]: https://www.sportskeeda.com/roblox-news/what-every-raid-anime-eternal
[sol1]: https://techwiser.com/sols-rng-beginner-guide/
[sol2]: https://allthings.how/sol-s-rng-how-to-get-auto-roll-and-quick-roll-in-roblox/
[pvb1]: https://beebom.com/plants-vs-brainrots-rebirth-guide/
[pvb2]: https://beebom.com/plants-vs-brainrots-mutation-guide
[bg1]: https://bloxodes.com/wiki/bubble-gum-simulator-infinity/gum
[bg2]: https://www.sportskeeda.com/roblox-news/bubble-gum-simulator-infinity-bubble-pass-all-rewards-premium-price
[bee1]: https://www.ofzenandcomputing.com/bee-swarm-simulator-new-quality-of-life-update/
[p1]: https://progameguides.com/roblox/all-pet-simulator-99-gamepasses-are-they-worth-it-roblox/
[p2]: https://pet-simulator.fandom.com/wiki/Gamepasses_(Pet_Simulator_99)
[p3]: https://www.u7buy.com/blog/pet-sim-99-vip-pass-is-it-worth-it-in-2025/
[p4]: https://buffget.com/news/steal-a-brainrot-game-pass-prices-robux-2026
[p5]: https://buffget.com/news/steal-a-brainrot-gamepasses-guide-vip-and-2x-money-2026
[p6]: https://bo3.gg/articles/steal-an-egg-gamepasses-guide
[p7]: https://allthings.how/steal-an-egg-how-to-get-gamepasses-in-roblox/
[p8]: https://beebom.com/grow-a-garden-season-pass-guide
[p9]: https://beebom.com/the-forge-gamepasses-and-how-to-get-them
[p10]: https://games.gg/news/the-forge-totem-prices-on-roblox/
[p11]: https://sportskeeda.com/roblox-news/roblox-fisch-all-official-links-gamepasses
[p12]: https://www.rosenberryrooms.com/sols-rng-codes/
[p13]: https://www.ggrecon.com/guides/best-blox-fruits-gamepasses-ranked-and-which-to-buy-first/
[p14]: https://blox-fruits.fandom.com/wiki/Shop
[p15]: https://www.kinguin.net/ingame/c/340630/arise-crossover-items
[p16]: https://www.destructoid.com/?p=1048202
[p17]: https://roonby.com/2025/04/10/bubblegum-simulator-infinity-bgsi-top-best-gamepasses-you-should-buy/
[p18]: https://www.sportskeeda.com/roblox-news/anime-vanguards-update-1-ice-fire-battlepass-all-rewards-premium-price
[p19]: https://www.u7buy.com/anime-vanguards/anime-vanguards-gamepass
[p20]: https://bee-swarm-simulator.fandom.com/wiki/Bear_Bee
[m1]: https://rowatcher.com/news/roblox-monetization-strategies-that-actually-work-in-2026
[m2]: https://www.pcgamesn.com/roblox/highest-revenue-jan-2026
[m3]: https://rowatcher.com/news/the-10-highest-earning-roblox-games-in-2026-and-what-they-mean-for-the-platform
[m4]: https://finalboss.io/rivals-on-roblox-a-classic-fps-is-winning
[g1]: https://aa.com.tr/en/science-technology/explainer-global-backlash-grows-against-roblox-over-risks-to-children/3827266
[g2]: https://www.techtimes.com/articles/319148/20260626/koreas-loot-box-rules-push-roblox-disclose-item-odds-worldwide.htm
[g3]: https://techradar.com/gaming/new-australian-video-game-classifications-aim-to-restrict-kids-exposure-to-loot-boxes
[g4]: https://www.sydney.edu.au/news-opinion/news/2026/05/17/inside-the-pay-to-play-world-of-roblox-targeting-children-.html
[f1]: https://progameguides.com/roblox/after-negative-fan-reactions-roblox-developer-promises-improved-f2p-experience
[f2]: https://www.mmoexp.com/News/grow-a-garden-2-is-losing-players-what-really-happened-to-the-roblox-hit.html
[f3]: https://allthings.how/pet-simulator-99-updates/
[f4]: https://roonby.com/2025/08/11/grow-a-garden-might-not-be-getting-weekly-updates-anymore/amp/
[f5]: https://progameguides.com/?p=884345
[f6]: https://roonby.com/2026/01/15/anime-last-stand-is-dead-again-2026/
[v1]: https://creativebloq.com/news/vampire-survivors
[v2]: https://gamedeveloper.com/design/vampire-survivors-development-sounds-like-an-open-source-fueled-fever-dream
[v3]: https://steamcommunity.com/app/1794680/discussions/0/4631482569784862180
[v4]: https://steamcommunity.com/app/1794680/discussions/0/3820781363199330417
[v5]: https://www.familygamingdatabase.com/accessibility/Vampire+Survivors
[v6]: https://earnaldo.com/blog/bee-garden-vs-bee-swarm-simulator
[h1]: https://progameguides.com/roblox/how-to-auto-click-in-arm-wrestle-simulator-roblox/
[h2]: https://robloxden.com/game-codes/rivals/guides/how-to-turn-auto-shoot-on-or-off-in-rivals-pc-and-mobile
[h3]: https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/107
[h4]: https://gameaccessibilityguidelines.com/avoid-provide-alternatives-to-requiring-buttons-to-be-held-down/
[h5]: https://escholarship.org/content/qt0b07v51w/qt0b07v51w_noSplash_5f2385afebb49ef3e458511f62e2af5f.pdf
[h6]: https://www.patreon.com/Subpixel/posts/10-rules-for-160530914
[h7]: https://fourda.itch.io/four-divine-abidings-full/devlog/981439/active-or-idle
