# 로블록스 게임 구조

조사일 2026-12-30. 출처 경로는 [creator-docs](https://github.com/Roblox/creator-docs/tree/main/content/en-us)의 `content/en-us/` 아래다(커밋 `5446682`). 경로가 붙은 문장은 「확인」이다. 숫자 한도는 바뀔 수 있으니 출시 전에 다시 본다.

## 한 장 요약

1. 서버가 진실이다. 클라이언트는 **하고 싶은 것**만 말한다. "적을 맞혔다"가 아니라 "이쪽으로 쐈다"를 보낸다.
2. 규칙은 로블록스 API가 없는 순수 모듈로 쓴다. 그러면 스튜디오 없이 시험할 수 있다.
3. 데이터는 접속 때 한 번 읽고, 메모리에서 쓰고, 가끔 저장한다. 세션 잠금은 처음부터 넣는다.
4. 받은 값은 모두 검사한다: 권한 → 형식 → 범위(NaN 포함) → 횟수.
5. 스트리밍은 켜 둔다. 클라이언트 코드는 "아직 없을 수 있다"를 전제로 쓴다.

## 1. 서버 권위: 두 가지 길

| | 보통 방식 | 서버 권위 모드 (`Workspace.AuthorityMode = Server`) |
|---|---|---|
| 이동 | 캐릭터는 클라이언트가 움직이고 서버가 검사 | 클라이언트가 예측, 서버가 확정, 틀리면 되감기 |
| 어울림 | 방치형, 타이쿤, 타워 디펜스, 오비, 소셜 | 슈팅, 격투, 레이싱, 스포츠 |
| 대가 | 순간이동·속도 핵을 직접 막아야 함 | 모든 핵심 규칙을 `RunService:BindToSimulation` 안에 써야 함 |

서버 권위 모드의 조건 「확인: projects/server-authority/index.md」
- `NextGenerationReplication`, `PlayerScriptsUseInputActionSystem`, `UseFixedSimulation`, `StreamingEnabled`, `SignalBehavior = Deferred` 가 함께 켜진다.
- 규칙에 영향을 주는 입력은 `InputAction` 으로만 받는다. `UserInputService.InputBegan` 을 쓰지 않는다.
- 시간은 `time()` 을 쓴다. `tick()`, `os.time()`, `os.clock()` 은 되감기지 않는다.
- 상태는 속성(Attribute)에 둔다. 인스턴스당 앞의 64개, 이름 50자, 문자열 값 50자까지만 복제된다.
- `Tool` 은 아직 온전히 지원되지 않는다. 무기는 모델을 붙여 직접 만든다.
- 소리·효과는 규칙 밖에서 틀고, 예측이 틀렸을 때 거둘 수 있어야 한다.

**결정 기준**: 이용자끼리 0.2초 안의 반응으로 승패가 갈리면 서버 권위 모드, 아니면 보통 방식. 나중에 바꾸면 규칙 코드를 거의 다시 쓴다. 「뒷문장은 미확인: 추정」

## 2. 통신

| 종류 | 도착 | 순서 | 쓰는 곳 |
|---|---|---|---|
| `RemoteEvent` | 보장 | 보장(서로 다른 RemoteEvent끼리도) | 구매, 피해, 획득, 상태 변화 |
| `UnreliableRemoteEvent` | 보장 안 함 | 보장 안 함 | 조준 방향, 위치, 효과 |
| `RemoteFunction` | 보장, 답을 기다림 | RemoteEvent와의 순서는 보장 안 함 | 상점처럼 답이 필요한 요청 |

「확인: scripting/events/remote.md」
- 클라이언트 → 서버는 **한 사람당 초당 약 500회**이고 같은 종류의 이벤트가 나눠 쓴다. 넘으면 RemoteEvent는 밀리고 Unreliable은 버려진다. 「확인: RemoteEvent.yaml 외」 실제 설계 목표는 초당 20회 아래로 잡는다(우리 기준).
- Unreliable은 **1,000바이트를 넘으면 버려진다.** 번호를 붙여 오래된 것은 무시한다.
- **서버가 `InvokeClient` 를 부르지 않는다.** 클라이언트가 답하지 않으면 서버가 영원히 기다린다.
- 표(table)는 복사되어 간다. 함수는 `nil` 이 된다. 서버 전용 물체도 `nil` 이 된다.
- 속성 변경과 RemoteEvent의 도착 순서는 믿지 않는다. 함께 필요하면 한 메시지에 담는다. 「확인: projects/server-authority/index.md」

이름 규칙: 클라이언트 → 서버는 `Request…`, 서버 → 클라이언트는 `…Changed`. 이름만 보고 검사 대상인지 알 수 있다.

## 3. 치트 방지

「확인: scripting/security/client-server-boundary.md」 서버가 받는 모든 요청에 네 가지를 한다.

- [ ] **권한**: 살아 있나, 가까이 있나, 가졌나, 지금 할 수 있는 상태인가
- [ ] **형식**: `typeof` 검사. 인스턴스를 받으면 정해진 폴더의 자식인지까지 본다. 가능하면 인스턴스 대신 **아이디 문자열**을 받아 서버 표에서 찾는다. 문자열은 길이도 제한한다
- [ ] **범위**: `math.isfinite`. NaN은 모든 비교를 거짓으로 만들어 `if 금액 > 가진돈 then 거절` 을 통과한다. 음수·소수도 막는다
- [ ] **횟수**: 이용자별 토큰 버킷. 나가면 표에서 지운다

자주 놓치는 것:
- `ProximityPrompt`, `ClickDetector` 는 리모트와 같다. ClickDetector는 서버 검사가 전혀 없고, ProximityPrompt는 `Triggered` 만 거리를 본다. 길게 누르기 시간도 속일 수 있다.
- 고정하지 않은 파트에 붙은 프롬프트는 이용자가 끌고 갈 수 있다. 중요한 것은 고정(Anchored)한다.
- 받은 값을 그대로 `FireAllClients` 하지 않는다. 서버는 전달자가 아니라 문지기다.
- 클라이언트로 복제된 모듈의 내용은 이용자가 볼 수 있다고 본다. 비밀 확률·정답은 `ServerStorage` / `ServerScriptService` 에 둔다.
- 자동 추방은 신중히. 지연 때문에 정상 이용자도 이상해 보인다. 먼저 **무효 처리와 기록**, 반복되면 조치한다. 「미확인: 운영 관행」

## 4. 저장 (DataStore)

### 한도 「확인: cloud-services/data-stores/error-codes-and-limits.md」

| 항목 | 값 |
|---|---|
| 값 하나 | 4,194,304자 |
| 저장소·키·스코프 이름 | 각 50자 |
| 읽기 / 쓰기 | 게임 전체에서 분당 300 + 동시 접속자 × 40 / × 20 |
| 목록 (정렬 저장소의 `GetSortedAsync` 포함) | 분당 300 + 동시 접속자 × 2 |
| 키 하나 | 분당 읽기 25MB, 쓰기 4MB |
| 대기열 | 종류별 30개. 넘으면 요청이 버려진다 |
| 저장 공간 | 500MB + 누적 이용자 × 1MB |

- `UpdateAsync` 는 읽기와 쓰기 한도를 **둘 다** 쓴다.
- 게임 서버와 Open Cloud가 한도를 나눠 쓴다.
- 미리 압축하지 않는다. 저장소가 압축하고, 압축된 크기로 용량을 센다.

### 규칙
1. **이용자 한 명 = 키 하나** (`PlayerData` 저장소의 `User_123`). 함께 바뀌어야 하는 값이 함께 저장된다. 「확인: best-practices.md」
2. **세션 잠금**: `UpdateAsync` 안에서 읽기와 잠금 쓰기를 한 번에 한다. 잠금에는 서버 고유값과 시각을 넣는다. 다른 서버의 살아 있는 잠금이 있으면 기다린다. 만료된 잠금은 가져온다. 공식 예제의 자동 저장 간격은 180초이고, 간격은 잠금 만료보다 짧아야 한다. 「확인: player-data-purchasing.md, best-practices.md」
3. **못 읽었으면 저장하지 않는다.** 읽기 실패 → 기본값으로 시작 → 저장하면 진짜 기록이 지워진다. 실패한 세션에는 `저장 금지` 표시를 하고 이용자에게 알린다.
4. 재시도는 점점 길게 + 무작위 간격. **같은 키의 요청은 순서대로** 처리한다. 순서가 바뀌면 옛 값이 새 값을 덮는다.
5. 저장 시점: 주기, 나갈 때(잠금 해제 포함), `BindToClose`, 구매 직후. `BindToClose` 는 30초만 기다려 준다. 「확인: DataModel.yaml」 모든 이용자를 동시에(병렬로) 저장한다.
6. 데이터에 `version` 숫자를 넣고, 한 단계씩 올리는 변환 함수를 둔다. 변환 함수도 시험한다.
7. 이전 버전은 새 값으로 덮인 뒤 30일간 남는다. 「확인: versioning-listing-and-caching.md」 복구 절차를 출시 전에 한 번 해 본다.
8. 스튜디오에서 저장소를 켜면 실제 게임과 같은 데이터를 건드린다. 시험용 게임을 따로 만든다. 「확인: cloud-services/data-stores/index.md」

직접 만들지 말지: 공식 문서도 검증된 외부 모듈을 권할 만하다고 한다. DataStore2는 새 게임에 쓰지 말라고 한다. 「확인: best-practices.md」

### 구매
- `ProcessReceipt` 는 서버에 하나만 둔다.
- 순서: 데이터가 불러와졌나 → `PurchaseId` 를 이미 처리했나 → 물건 지급과 `PurchaseId` 기록을 **같은 표에** → 저장 성공 확인 → `PurchaseGranted`. 실패하면 `NotProcessedYet`. 「확인: player-data-purchasing.md」

## 5. 서버끼리

| 필요 | 도구 | 알아 둘 한도 |
|---|---|---|
| 영구 보관 | DataStore | 위 표 |
| 실시간 순위, 짝짓기, 잠깐 쓰는 공유 상태 | MemoryStore | 용량 64KB + 1.2KB × 이용자. 요청 분당 1000 + 120 × 동시 접속자. 기본 만료 45일, 되도록 짧게 준다 |
| "지금 이벤트 시작" 알림 | MessagingService | 1KB, 보통 1~2초, **도착 보장 없음** |
| 값 조정, 기능 켜고 끄기 | ConfigService | 서버 재시작 없이 바뀐다 |

「확인: cloud-services/memory-stores/index.md, MessagingService.yaml, production/configs.md」
- 정렬이 필요하면 sorted map, 차례 처리면 queue, 나머지는 hash map. sorted map과 queue는 한 구역에 몰려 분당 약 30,000단위에서 막힌다.
- `GetRangeAsync` 는 돌려받은 개수만큼 요청을 쓴다. 상위 100명을 매초 읽지 않는다. 서버마다 30~60초에 한 번 읽어 둔다.
- MemoryStore는 사라져도 되는 것만. 메시지는 "빨리 알려 주는 힌트"로만 쓰고 진실은 저장소에서 읽는다.

## 6. 장소 나누기와 텔레포트

「확인: projects/teleport.md, projects/teleport-private-servers.md, TeleportService.yaml」
- `TeleportAsync` 는 서버에서 부른다. 한 번에 최대 50명.
- 협동 한 판은 **예약 서버**로: GUID를 만들어 `TeleportOptions.ReservedServerId` 에 넣는다. 처음 쓰면 서버가 생기고, 같은 값을 쓰면 같은 서버로 간다.
- `SetTeleportData` 는 이용자가 볼 수 있다. 돈·장비·보상은 저장소로 넘긴다.
- 로비 → 던전 구조면 접근 설정을 `Secure within universe only` 로 둔다.
- 출발 서버가 **저장하고 잠금을 푼 뒤** 보낸다. 도착 서버는 잠금이 풀릴 때까지 기다린다.
- `TeleportInitFailed` 를 받아 다시 시도하고, 끝내 안 되면 로비에 남긴다.
- 이동은 로딩이다. 첫 5분 안에는 넣지 않는다(우리 기준). 첫 판은 로비와 같은 장소에서 시작한다.

## 7. 스트리밍

「확인: workspace/streaming/index.md」
- 새 장소는 기본으로 켜져 있다. 스크립트로 바꿀 수 없다. 최소 반경 64, 목표 반경 1024스터드가 기본이다.
- 권장: `ModelStreamingBehavior = Improved`, `StreamingIntegrityMode = PauseOutsideLoadedArea`.
- 클라이언트에서 `workspace.어떤파트` 를 바로 읽지 않는다. 태그(CollectionService)의 추가/제거 신호로 붙이고 뗀다.
- 스트리밍으로 나간 물체는 파괴된 것이 아니라 부모가 `nil` 이 된 것이다. 제거 신호는 온다. 정리 코드를 두 번 돌리지 않게 한다.
- 한꺼번에 있어야 하는 모델은 `Atomic`, 항상 필요한 것(목표 표시 등)은 `Persistent`. Persistent를 남용하면 스트리밍의 뜻이 없다.
- 먼 곳으로 옮기기 전에 `RequestStreamAroundAsync`.
- 공용 데이터는 `ReplicatedStorage` 에 두지만, **거기 있는 것은 모두 내려받는다.** 서버만 쓰는 것은 `ServerStorage`. 「확인: performance-optimization/design.md」

## 8. 서버 크기

- 공식 소개는 서버당 최대 100명을 말한다. 「확인: get-started/why-build-on-roblox.md」 음성 채팅은 최대 인원이 100명 이하인 장소에서만 된다. 「확인: chat/voice-chat.md」 그보다 큰 한도는 「미확인」.
- 크기는 게임이 정한다. 아래는 우리 시작값이다. 「미확인: 설계 추정」

| 게임 | 서버 인원 | 왜 |
|---|---|---|
| 협동 공포·던전 | 4~6 (예약 서버) | 서로 이름을 안다 |
| 타워 디펜스 | 1~4 | 적 수가 부담이다 |
| 격투·슈팅 | 8~16 | 늘 싸움이 난다 |
| 타이쿤 | 6~8 | 땅이 사람 수만큼 필요하다 |
| 소셜, 시뮬레이터 | 20~40 | 북적여야 산다 |

- 인원을 늘리면 복제량은 대략 사람 수의 제곱으로 는다. 「계산: 모두가 모두를 볼 때」
- 최대 인원보다 **한산할 때의 재미**를 먼저 설계한다. 새 게임은 대부분의 시간에 한산하다.
- 자동 짝짓기는 언어·나이·지연 등의 점수로 서버를 고르고, 가중치를 바꾸거나 자기 신호를 넣을 수 있다. 「확인: matchmaking/index.md」

## 9. 모듈 구성

```
src/
  shared/          규칙과 표. 로블록스 API 없음 → Lune으로 시험
    Config.luau        숫자만
    Rules/…            순수 함수: (상태, 행동) → 새 상태, 사건 목록
    Net.luau           리모트 이름과 형식 검사
  server/
    Main.server.luau   켜는 순서만
    Services/…         데이터, 구매, 라운드, 적
  client/
    Main.client.luau
    Controllers/…      입력, 카메라, 소리
    Views/…            화면
```

- 진입 스크립트는 양쪽에 하나씩. 모듈을 부를 때는 만들기 → 시작 두 단계로 나눠 순서 문제를 없앤다.
- 모듈끼리 서로 부르면 오류가 난다. 「확인: scripting/module.md」 공통 부분을 아래로 내린다.
- 무작위는 `Random.new(seed)` 를 규칙에 넘겨 준다. 같은 씨앗이면 같은 결과가 나와 시험과 재현이 쉽다.
- 이벤트 연결은 물체와 함께 정리한다. `PlayerRemoving` 때 이용자별 표를 비운다. 안 비우면 서버 메모리가 계속 는다. 「확인: performance-optimization/improve.md」
- 이 저장소의 [`games/arrow-grow`](../../games/arrow-grow/README.md)에 스튜디오 없는 시험의 실제 예가 있다.

## 10. 출시 전 점검표

- [ ] 두 계정으로 빠르게 나갔다 들어와도 물건이 늘거나 사라지지 않는다
- [ ] 저장소가 실패하게 만들어도(가짜 저장소) 진짜 기록이 안 지워진다
- [ ] 모든 리모트에 NaN, 음수, 긴 문자열, 표, 초당 100회를 보내는 시험을 통과한다
- [ ] 같은 영수증을 두 번 처리해도 한 번만 지급된다
- [ ] 서버를 1시간 돌리고 LuaHeap이 계속 늘지 않는다
- [ ] 램 2~4GB 안드로이드에서 돌려 봤다
- [ ] 중간에 들어온 사람, 중간에 나간 사람이 있는 판이 끝난다
- [ ] 첫 5분 단계가 `AnalyticsService:LogOnboardingFunnelStepEvent` 로 기록된다
- [ ] 조정할 숫자는 ConfigService로 바꿀 수 있다
