# 상점/재화 백엔드 (Cloudflare Workers + D1)

**배포 상태**: Worker와 D1은 이미 배포·연동돼 있음(`https://mosaic-shop.chzzkdevsel.workers.dev`).
무료 일일 보상(`/reward-token`, `/claim-reward`)과 잔액 조회(`/balance`,
`/entitlements`)는 실제로 동작한다. 유료 결제(`/verify-purchase`)와 광고 보상
(`/admob-ssv`)은 **Play Console/AdMob 계정이 없어서 아직 실사용 불가** — 아래
"아직 안 된 것" 참고.

세 가지 재화 출처:

1. **유료 픽 구매** — Play Billing 영수증을 Google Play Developer API로 검증한
   뒤에만 지급(`POST /verify-purchase`). sku당 첫 구매는 2배 지급.
2. **무료 일일 보상** — 데일리 챌린지/일반모드 완료 시 하루 한 번
   (`GET /reward-token` → `POST /claim-reward`). 계정 시스템이 없어서 서명된
   1회용 토큰으로 "서버를 안 거친 조작"만 막는다 — leaderboard 백엔드의 제출
   토큰과 같은 설계(backend/leaderboard/README.md).

   > **보안 수정(중요)**: 예전엔 `date`를 `/^\d{8}$/`로만 검증해서, 하루 한 번
   > 제한이 사실상 "날짜당 한 번"일 뿐이었다. `date=19700101`, `19700102`, ...
   > 로 바꿔가며 호출하면 300만 개가 넘는 서로 다른 날짜로 **픽을 무한 발급**받을
   > 수 있었다(유료 재화라 경제가 통째로 무너지는 수준). 지금은
   > `withinDateSlop()`으로 오늘 ±1일만 허용하고, 토큰에 nonce를 넣어
   > `used_reward_tokens`에 지급 쓰기와 같은 D1 batch(트랜잭션)로 소비한다 —
   > 캡처한 토큰을 재사용해도 batch가 롤백되어 재지급되지 않는다.
   >
   > 아직 **rate limit은 없다**(TODO). uid는 클라이언트가 정하는 값이라
   > 마음대로 새로 만들 수 있지만, 잔액은 uid별로 분리돼 있어 다른 uid를
   > 파밍해도 자기 잔액은 늘지 않는다.
3. **광고 시청 보상** — AdMob SSV(서버 사이드 검증) 콜백에서만 지급
   (`GET /admob-ssv`). Google이 서명하므로 위 두 가지보다 훨씬 안전함.

## 아직 안 된 것 (사람이 직접 해야 하는 부분)

- **유료 결제**: ① Godot Android Export에 Play Billing 플러그인 설치
  (`scripts/autoload/IAPManager.gd` — 지금은 항상 "이용 불가" 스텁)
  ② Play Console에 앱 등록 + 상품 등록 — 아래 "Play Console 결제 상품" 참고
  ③ 아래 "Google 서비스 계정 연결"
- **광고 보상**: ① Android Export에 AdMob 플러그인 설치
  (`scripts/autoload/AdManager.gd` — 마찬가지로 스텁) ② AdMob 계정 생성,
  보상형 광고 단위 생성, SSV 콜백 URL을 `.../admob-ssv`로 등록,
  `custom_data`에 `SettingsManager.uid`가 실리도록 설정 ③ **AdMob 콘솔의 SSV
  테스트 기능으로 `handleAdmobSsv`(src/index.js) 서명 검증을 반드시 재검증**
  — Google 공식 문서대로 작성했지만 실제 서명된 콜백으로 테스트해본 적은 없음.

## Play Console 결제 상품

앱 패키지명은 **`com.devsel.dailymosaic`** (`export_presets.cfg`와 이 폴더의
`wrangler.toml` `PACKAGE_NAME`이 같은 값이어야 한다 — 결제 검증이 이 값으로
패키지를 확인한다).

### 등록할 상품 5개

**전부 "인앱 상품(관리형 상품)"으로 만든다. 정기 결제(구독)가 아니다** — 서버가
`purchases/products/{sku}/tokens/{token}` 엔드포인트로 검증하기 때문이다
(`verifyWithGoogle` 참고). 구독으로 만들면 검증이 통과하지 않는다.

| 상품 ID | 이름(예시) | 가격(부가세 포함) | 지급 |
|---|---|---|---|
| `pix_100` | 픽 100개 | 1,100원 | 픽 100 |
| `pix_400` | 픽 400개 | 3,300원 | 픽 400 |
| `pix_800` | 픽 800개 | 5,500원 | 픽 800 |
| `pix_2000` | 픽 2,000개 | 10,000원 | 픽 2,000 |
| `ad_removal_30d` | 광고 제거 30일 | 3,000원 | 전면광고 30일 차단 |

- **상품 ID는 위 문자열과 정확히 같아야 한다.** 클라이언트
  (`scripts/ui/shop.gd`의 `PIX_PACKS` / `AD_REMOVAL_SKU`)와 서버
  (`src/index.js`의 `PIX_AMOUNTS` / `AD_REMOVAL_SKU`) 양쪽이 이 값으로 매칭한다.
  Play Console에서 한 번 만든 상품 ID는 **삭제해도 재사용할 수 없다** — 오타에 주의.
- 가격은 `docs/pricing.xlsx` 기준이되 광고 제거만 3,000원(사업자 확정값)이다.
  시트의 5,500원이 아니다.
- **`ad_removal_30d`도 소모성(consumable)으로 다룬다.** 30일짜리지만 정기 결제가
  아니라 "살 때마다 만료 시점부터 30일 연장"이라(`handleVerifyPurchase` 참고)
  반복 구매가 가능해야 한다. 비소모성으로 두면 두 번째부터 못 산다.

### ⚠️ 아직 코드에 없는 것: 구매 확인(acknowledge) / 소비(consume)

Google Play는 **구매 후 3일 안에 acknowledge 하지 않으면 자동 환불**한다. 그리고
소모성 상품은 consume 해야 다시 살 수 있다. 지금 서버는 검증만 하고
acknowledge도 consume도 하지 않는다 — **이대로 출시하면 모든 결제가 3일 뒤
환불되고, 픽팩은 한 번만 살 수 있다.**

둘 중 하나로 처리한다:

- **클라이언트에서**: Play Billing 라이브러리의 `consumeAsync()`를 호출한다.
  소비는 확인을 겸하므로 이것만으로 둘 다 해결된다. 다섯 상품 모두 소모성이므로
  전부 `consumeAsync()` 대상이다. 서버 검증(`/verify-purchase`)이 성공한
  **뒤에** 소비해야 안전하다.
- **서버에서**: `androidpublisher` API의
  `purchases/products/{sku}/tokens/{token}:consume`을 `verifyWithGoogle` 성공
  직후 호출한다. 서비스 계정에 권한이 필요하다.

어느 쪽이든 실제 결제 테스트 전에 반드시 붙여야 한다.

### 테스트

- Play Console > 설정 > 라이선스 테스트에 테스트 계정을 등록하면 실제 청구 없이
  결제 흐름을 돌려볼 수 있다.
- 내부 테스트 트랙에 올린 빌드여야 상품이 조회된다(로컬 디버그 APK로는 결제
  흐름이 동작하지 않는다).

## 배포 (이미 완료 — 재배포/재현 시 참고용)

```bash
cd backend/shop
npm install
npx wrangler login
npx wrangler d1 create mosaic-shop   # database_id를 wrangler.toml에 반영
npm run db:init
npx wrangler secret put SHOP_HMAC_SECRET   # 일일 보상 토큰 서명용, 무작위 문자열
npm run deploy
```

`wrangler.toml`의 `PACKAGE_NAME`은 아직 `REPLACE_WITH_ANDROID_PACKAGE_NAME`
그대로다 — 실제 Android 패키지명이 정해지면 채워넣고 재배포.

### Google 서비스 계정 연결 (유료 결제 검증에 필요)

1. Google Cloud Console에서 서비스 계정을 만들고 JSON 키를 발급
2. Play Console > 설정 > API 액세스에서 그 서비스 계정을 연결하고
   "재무 데이터 보기/결제 관리" 권한 부여(구매 검증에 필요한 최소 권한)
3. 시크릿 등록:

```bash
npx wrangler secret put GOOGLE_SERVICE_ACCOUNT_EMAIL
npx wrangler secret put GOOGLE_SERVICE_ACCOUNT_PRIVATE_KEY
```

(`PRIVATE_KEY`는 JSON 키 파일의 `private_key` 값 전체를
`-----BEGIN PRIVATE KEY-----`부터 그대로 붙여넣는다.)

## API

### `POST /verify-purchase`

```json
{ "uid": "1234-5678", "sku": "pix_400", "purchase_token": "..." }
```

- 같은 `purchase_token`이 이미 처리됐으면 재지급 없이 현재 잔액만 반환(`already_processed: true`).
- `sku`가 `pix_*`(src/index.js의 `PIX_AMOUNTS`)면 검증 후 지급 — **그 uid가 이
  sku를 처음 사는 거면 2배** 지급(pricing.xlsx "첫 구매 시 두배").
- `sku`가 `ad_removal_30d`면 픽 대신 `ad_removal` 테이블의 만료 시각을 30일
  연장한다(이미 활성 상태면 지금부터가 아니라 만료 시점부터 +30일).
- 응답: `{ ok: true, pix_granted, balance }` 또는 `{ error: "..." }`
  (`missing_fields` / `unknown_sku` / `purchase_not_valid` / `verification_request_failed`)

### `GET /balance?uid=...`

```json
{ "uid": "1234-5678", "balance": 300 }
```

### `GET /entitlements?uid=...`

```json
{ "uid": "1234-5678", "balance": 300, "ad_removed": true, "ad_removed_until": 1782800000 }
```

### `GET /reward-token?uid=&date=YYYYMMDD&reward_type=daily_challenge|normal_mode&difficulty=0-2`

```json
{ "token": "eyJ1aWQiOi..." }
```

`difficulty`는 SettingsManager.Difficulty의 EASY(0)/NORMAL(1)/HARD(2)만 허용
(CUSTOM은 사람마다 난이도가 달라 보상 대상 아님).

### `POST /claim-reward`

```json
{ "uid": "1234-5678", "date": "20260828", "reward_type": "daily_challenge", "difficulty": 1, "token": "..." }
```

- `daily_challenge`: 하루 1회, 10픽. 두 번째부터는 `already_claimed: true`, `pix_granted: 0`.
- `normal_mode`: 하루 그날 깬 **최고 난이도** 기준(쉬움=2, 보통=5, 어려움=10,
  전부 누적값). 이미 쉬움으로 받은 뒤 어려움도 깨면 차액(8픽)만 추가 지급 —
  같거나 낮은 난이도로 다시 청구하면 `already_claimed: true`.
- 응답: `{ ok: true, pix_granted, balance }`. 토큰이 안 맞으면
  `401 invalid_or_missing_token`.

### `GET /admob-ssv`

AdMob이 보상형 광고 시청 완료 시 **직접** 호출하는 콜백. 사람이나 게임
클라이언트가 호출하는 API가 아니다. `signature`/`key_id`를 Google이 공개한
검증 키로 확인한 뒤, `custom_data`(uid)에 50픽을 지급한다(하루 최대 2회,
`ad_rewards` 테이블로 집계). 서명 검증 실패 시 `401`.

## 픽으로 코스메틱/힌트 사기

실제 결제(Play Billing) 없이도 **이미 갖고 있는 픽 잔액**으로 살 수 있는
것들 — 개별 색상·아바타 아이콘(한 번 사면 계속 소유)과 게임 내 힌트(반복
소비). 가격은 전부 `src/index.js`의 `PIX_ITEM_PRICES`/`HINT_PRICES`가 유일한
기준이다 — 클라이언트가 요청에 가격을 실어 보내도 서버는 무시하고 항상 이
표를 찾아본다.

### `POST /purchase-item`

```json
{ "uid": "1234-5678", "item_id": "color_fill_forest" }
```

- 이미 소유했으면 재차감 없이 `{ ok: true, already_owned: true, balance }`.
- 잔액이 모자라면 `402 insufficient_balance`(아무 것도 안 바뀜).
- `item_id`가 `PIX_ITEM_PRICES`에 없으면 `400 unknown_item`.
- 성공하면 `{ ok: true, item_id, balance }`.

### `GET /owned-items?uid=...`

```json
{ "uid": "1234-5678", "items": ["color_fill_forest", "avatar_icon_cat"] }
```

### `POST /spend-pix`

```json
{ "uid": "1234-5678", "reason": "hint_reveal_cell", "nonce": "클라이언트가 매번 새로 만드는 값" }
```

- `reason`은 `HINT_PRICES`의 키(`hint_reveal_cell`/`hint_reveal_clue`/`hint_add_clue`) 중 하나.
- `nonce`는 요청마다 클라이언트가 새로 발급한다(예: UUID) — 네트워크 재시도로
  같은 요청이 두 번 오면 `{ ok: true, already_spent: true, ... }`로 응답하고
  다시 차감하지 않는다. **owned_items와 달리 반복 구매가 정상**이라(힌트는
  여러 번 쓴다) 이 nonce는 "그 힌트를 또 사지 못하게" 막는 게 아니라 "같은
  네트워크 요청을 두 번 처리하지 않게"만 막는다.
- 잔액이 모자라면 `402 insufficient_balance`.
- 성공하면 `{ ok: true, amount_spent, balance }`.

## 요청 한도 (rate limit)

backend/leaderboard/README.md의 "요청 한도" 절과 같은 설계(Cloudflare Workers
Rate Limiting API, `cf-connecting-ip` 기준).

| 바인딩 | 한도 | 적용 라우트 |
|---|---|---|
| `RATE_LIMITER_STRICT` | IP당 10회/60초 | `POST /verify-purchase`, `POST /claim-reward`, `POST /purchase-item`, `POST /spend-pix` |
| `RATE_LIMITER_LENIENT` | IP당 30회/60초 | `GET /balance`, `GET /entitlements`, `GET /reward-token`, `GET /owned-items` |

`GET /admob-ssv`는 한도를 걸지 않는다 — 우리 쪽으로 오는 요청이 아니라 Google
서버가 직접 호출하는 콜백이고, 서명 검증(`verifyAdmobSignature`)이 이미
"Google만 호출 가능"을 보장하므로 IP 기준 한도가 의미가 없다.

`/verify-purchase`를 가장 낮은 한도로 둔 이유: 캐시 미스(새 `purchase_token`)면
Google OAuth 토큰 교환 + Developer API 호출까지 나가는 경로라, 이 엔드포인트를
연타하면 우리 Worker 요청 한도뿐 아니라 Google API 쿼터까지 같이 소모된다.

## 로컬 개발

```bash
npm run dev
```

서비스 계정 시크릿 없이도 대부분의 경로(`/balance`, `/entitlements`,
`/reward-token`, `/claim-reward`, `/verify-purchase`의 유효성 검사 부분)는
로컬(`--local`, D1 로컬 에뮬레이션)에서 바로 테스트 가능. 실제 Google Play
검증과 AdMob SSV 서명 검증은 각각 서비스 계정 연결 / 실제 AdMob 콜백이 있어야
테스트할 수 있다.

## 개발 중 픽 잔액·소유 항목 손대기

픽 잔액은 **서버가 유일한 기준**이다. 클라이언트(`ShopClient`)는 표시만 하므로,
테스트하려고 클라이언트 값을 건드리면 화면만 거짓말하고 실제 구매는 서버에서
`insufficient_balance`로 막힌다 — 반드시 아래처럼 D1을 직접 고친다.

UID는 앱의 **홈 → 아바타 탭 → 프로필 모달**에 표시된다. 파일에서 직접 볼 수도 있다:

```
%APPDATA%\Godot\app_userdata\데일리모자이크\settings.cfg   (uid="...")
```

### 픽 채우기

`backend/shop/`에서 실행. `<UID>`를 실제 값으로 바꾼다.

```bash
npx wrangler d1 execute mosaic-shop --remote --command "INSERT INTO pix_balances (uid, balance) VALUES ('<UID>', 100000) ON CONFLICT(uid) DO UPDATE SET balance = 100000"
```

확인:

```bash
npx wrangler d1 execute mosaic-shop --remote --command "SELECT * FROM pix_balances WHERE uid = '<UID>'"
```

앱에서는 화면을 나갔다 들어오면(잔액을 다시 조회하는 시점) 반영된다.

### 테마를 사지 않고 바로 열기

구매 흐름까지 같이 시험하려면 픽을 채우고 앱에서 사는 편이 낫다. 소유 상태만
필요하면 직접 넣어도 된다(`item_id`는 `CustomizePresets.THEMES`의 id).

```bash
npx wrangler d1 execute mosaic-shop --remote --command "INSERT OR IGNORE INTO owned_items (uid, item_id, purchased_at) VALUES ('<UID>', 'theme_wood', strftime('%s','now'))"
```

### 되돌리기

```bash
npx wrangler d1 execute mosaic-shop --remote --command "DELETE FROM owned_items WHERE uid = '<UID>'"
npx wrangler d1 execute mosaic-shop --remote --command "UPDATE pix_balances SET balance = 0 WHERE uid = '<UID>'"
```

> ⚠️ `--remote`는 **실제 배포된 D1**을 고친다. 자기 테스트 uid만 건드릴 것.

## 계정 연결 (Google Play Games Services)

설계 전문은 [docs/account-plan.md](../../docs/account-plan.md). 여기는 서버가 실제로
무엇을 하는지만 적는다.

**아직 클라이언트가 없다.** PGS 플러그인·Gradle 빌드가 안 돼 있어서 A단계(서버)만
만들어 뒀고, `PGS_OAUTH_CLIENT_ID` / `PGS_OAUTH_CLIENT_SECRET` 시크릿도 아직 비어
있다. 그 상태에서 부르면 `503 account_linking_unconfigured`로 정직하게 거절한다.

### 왜 auth code인가

⚠️ **클라이언트가 보낸 player ID를 그대로 믿으면 안 된다.** 믿으면 아무나 남의
player ID를 적어 보내서 그 계정의 픽을 쓸 수 있다. 그래서 클라이언트는 PGS의
server-side access로 받은 **auth code만** 보내고, 서버가 직접 교환해서 얻은
player ID만 신뢰한다:

1. `POST https://oauth2.googleapis.com/token` — auth code → access token
2. `GET https://games.googleapis.com/games/v1/players/me` — access token → `playerId`

계정 id는 `g:` + playerId 형태로 기존 `uid` 컬럼에 그대로 들어간다. **이 접두사는
저장되는 값의 일부라 바꾸면 기존 연결이 전부 깨진다.** shop / leaderboard 양쪽이
같은 값을 써야 클라이언트가 하나의 uid로 두 워커를 부를 수 있다.

### `POST /link-account`

```json
{ "device_uid": "…", "auth_code": "…", "choice": "account" }
```

`choice`는 선택. 응답은 세 가지다:

| 상황 | 응답 |
|---|---|
| 이 `device_uid`가 이미 `linked_devices`에 있음 | `{"status":"linked","already_linked":true,"account_id":…,"outcome":…}` — **아무것도 쓰지 않는다**(멱등) |
| 계정에 데이터가 **없음** | 입양(adopt). 기기 uid의 행을 전부 `account_id`로 옮기고 `{"status":"linked","outcome":"adopted",…}` |
| 계정에 데이터가 **있음** + `choice` 없음 | `{"status":"conflict","account_id":…,"device":{…},"account":{…}}` — **아무것도 쓰지 않는다** |
| 계정에 데이터가 **있음** + `choice:"account"` | 연결만 기록. `{"status":"linked","outcome":"discarded",…}` |

⚠️ **어느 쪽을 골라도 행을 지우지 않는다.** "버린다"는 건 삭제가 아니라 가리키지
않는 것이다 — 진 쪽 행은 원래 uid 아래 그대로 남아서, 로그아웃하면 기기 데이터가
다시 보인다.

⚠️ **"기기 데이터로 계정 덮어쓰기"(`choice:"device"`)는 일부러 만들지 않았다.**
계정 쪽에 실제 결제로 산 것이 있으면 그건 돈을 지우는 조작이고, 되돌릴 수 없는
파괴적 선택은 사용자에게 물어서도 안 된다. `400 unsupported_choice`로 거절한다.
**되살리지 말 것.**

### 두 워커를 따로 부른다

shop / leaderboard는 별개 D1이라 **교차 트랜잭션이 안 된다.** 그래서 같은
`linked_devices` 표를 양쪽에 두고 각자 독립적으로 판단한다:

- 충돌 요약도 각자 자기 것만 돌려준다 — shop은 `{pix, owned_items}`,
  leaderboard는 `{clears, best_seconds}`. **충돌 화면은 두 응답을 합쳐서 보여준다.**
- 한쪽이 `adopted`이고 다른 쪽이 `discarded`인 상태가 정상적으로 존재할 수 있다.
  그래도 아무것도 잃지 않는다 — 입양은 그 DB의 계정 쪽이 비었을 때만 하기 때문이다.
- **auth code는 1회용이라 워커마다 새 코드가 필요하다.** 충돌 화면에서 사용자가
  고른 뒤 `choice`를 실어 다시 부를 때도 마찬가지다 —
  `requestServerSideAccess`를 그때 다시 부르면 된다.

### 오류

| 응답 | 뜻 |
|---|---|
| `400 invalid_device_uid` / `invalid_auth_code` | 비었거나 너무 길거나, `device_uid`가 `g:`로 시작함 |
| `400 unsupported_choice` | `choice`가 `"account"`가 아님(위 참고) |
| `401 invalid_auth_code` | Google이 코드를 거절 — 이미 썼거나 만료됨. 새 코드로 재시도 |
| `409 device_linked_to_other_account` | 이 기기가 이미 **다른** 계정에 연결돼 있다. 연결 해제 경로는 아직 없다(설계 9절) |
| `502 token_exchange_failed` / `player_lookup_failed` | Google 쪽 호출 실패 |
| `503 account_linking_unconfigured` | PGS 시크릿이 아직 안 들어감 |

한도는 **STRICT**(10회/60초) — 재화가 걸린 쓰기이고 Google 호출까지 나간다.

### 알려진 한계

- 같은 기기에서 **다른 구글 계정으로 갈아타면** `409`로 막힌다. 연결 해제(로그아웃
  후 재연결) 경로가 아직 없다.
- 계정 삭제 요청(GDPR/Play 정책) 처리 경로도 없다. 만들 때 `linked_devices`까지
  같이 지워야 한다.
