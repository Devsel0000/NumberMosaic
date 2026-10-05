# 상점/재화 백엔드 (Cloudflare Workers + D1)

**배포 상태**: Worker와 D1은 이미 배포·연동돼 있음(`https://mosaic-shop.chzzkdevsel.workers.dev`).
무료 일일 보상(`/reward-token`, `/claim-reward`)과 잔액 조회(`/balance`,
`/entitlements`)는 실제로 동작한다. 유료 결제(`/verify-purchase`)와 광고 보상
(`/admob-ssv`)은 클라이언트 쪽 연동은 끝났고(2026-09-08 `IAPManager`/`AdManager`),
**Play Console 결제 프로필·상품 등록과 실기 확인이 남았다** — 아래 "아직 안 된 것" 참고.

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
   > rate limit은 `59ed6bb`에서 붙었다(IP 기준, `wrangler.toml`의 `[[ratelimits]]`).
   > uid는 클라이언트가 정하는 값이라 마음대로 새로 만들 수 있지만, 잔액은 uid별로
   > 분리돼 있어 다른 uid를 파밍해도 자기 잔액은 늘지 않는다.
3. **광고 시청 보상** — AdMob SSV(서버 사이드 검증) 콜백에서만 지급
   (`GET /admob-ssv`). Google이 서명하므로 위 두 가지보다 훨씬 안전함.

## 아직 안 된 것 (사람이 직접 해야 하는 부분)

플러그인 설치와 클라이언트 코드는 2026-09-08에 끝났다(`IAPManager`/`AdManager`가
더 이상 스텁이 아니다). 남은 건 전부 콘솔 작업과 실기 확인이다.

- **유료 결제**: ① Play Console **결제 프로필** 등록(심사 며칠~몇 주)
  ② 상품 5개 등록 — 아래 "Play Console 결제 상품" 참고
  ③ 아래 "Google 서비스 계정 연결" ④ 릴리스 서명 AAB를 내부 테스트 트랙에 업로드
  (트랙에 올린 빌드에서만 결제창이 뜬다).
- **광고 보상**: ① AdMob SSV 콜백 URL이 `.../admob-ssv`로 등록돼 있는지 확인
  ② ⚠️ `AdManager.TEST_DEVICE_IDS`에 개발 기기 등록 — 비워두고 자기 광고를 누르면
  무효 트래픽으로 계정이 정지될 수 있다 ③ **실제 광고에서 온 콜백으로
  `handleAdmobSsv`(src/index.js) 서명 검증을 확인** — AdMob 콘솔의 SSV 테스트로는
  2026-08-29에 확인했지만, 실제 광고 요청으로는 아직이다(테스트 요청에는
  `custom_data`가 실리지 않아 경로가 다르다).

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
| `pix_100` | 픽 100개 | 1,000원 | 픽 100 |
| `pix_400` | 픽 400개 | 3,000원 | 픽 400 |
| `pix_800` | 픽 800개 | 5,000원 | 픽 800 |
| `pix_2000` | 픽 2,000개 | 10,000원 | 픽 2,000 |
| `ad_removal_30d` | 광고 제거 90일 | 3,000원 | 전면광고 90일 차단 — ID의 `30d`는 옛 기간이 남은 것. **ID는 바꾸지 말 것** |

- **상품 ID는 위 문자열과 정확히 같아야 한다.** 클라이언트
  (`scripts/ui/shop.gd`의 `PIX_PACKS` / `AD_REMOVAL_SKU`)와 서버
  (`src/index.js`의 `PIX_AMOUNTS` / `AD_REMOVAL_SKU`) 양쪽이 이 값으로 매칭한다.
  Play Console에서 한 번 만든 상품 ID는 **삭제해도 재사용할 수 없다** — 오타에 주의.
- 가격은 2026-10-06 소유자가 Play Console에 등록한 값이다(`docs/pricing.xlsx`보다 우선 — 시트는
  1,100/3,300/5,500원, 광고 제거 5,500원·30일). 앱 상점 화면의 표시 가격은 `scripts/ui/shop.gd`의
  `PIX_PACKS`에 손으로 적혀 있으니 **콘솔에서 가격을 바꾸면 거기도 같이** 고칠 것.
- **`ad_removal_30d`도 소모성(consumable)으로 다룬다.** 30일짜리지만 정기 결제가
  아니라 "살 때마다 만료 시점부터 30일 연장"이라(`handleVerifyPurchase` 참고)
  반복 구매가 가능해야 한다. 비소모성으로 두면 두 번째부터 못 산다.

### 구매 확인(acknowledge) / 소비(consume) — 클라이언트에서 처리한다

Google Play는 **구매 후 3일 안에 acknowledge 하지 않으면 자동 환불**하고, 소모성
상품은 consume 해야 다시 살 수 있다. 서버(`/verify-purchase`)는 검증만 하고
acknowledge/consume은 하지 않는다 — **2026-09-08부터 클라이언트
(`scripts/autoload/IAPManager.gd`)가 `consume_purchase()`로 처리한다**(소비는 확인을
겸한다). 다섯 상품 모두 소모성이라 전부 소비 대상이다.

⚠️ **순서를 바꾸지 말 것.** 소비는 **서버 검증이 성공한 뒤에만** 한다.

- 검증 **전에** 소비하면 → 서버엔 기록이 없는데 구매만 사라진다(돈 받고 안 준 것).
- 검증 **후에도** 소비 안 하면 → 3일 뒤 자동 환불(지급한 재화만큼 손해).
- 검증에 **실패하면 일부러 소비하지 않는다** — 다음 실행의 `query_purchases`가 다시
  집어와 재검증한다. 서버는 같은 `purchase_token`을 `already_processed`로 처리하므로
  중복 지급도 없다.

서버에서 `androidpublisher`의 `...:consume`을 부르는 방식으로 바꾸려면 서비스 계정에
권한을 더 줘야 하고, 클라이언트 쪽 처리와 **동시에 쓰면 안 된다**(이중 소비).

**아직 실제 결제로 확인하지 않았다** — 라이선스 테스트 계정으로 한 번은 돌려볼 것.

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
npx wrangler secret put AUTH_HMAC_SECRET   # 요청 인증 키용 — 리더보드 워커와 **같은 값**
npm run deploy
```

`wrangler.toml`의 `PACKAGE_NAME`은 `com.devsel.dailymosaic`로 채워져 있다
(`export_presets.cfg`와 같은 값이어야 한다 — 결제 검증이 이 값으로 패키지를 확인한다).

### Google 서비스 계정 연결 (유료 결제 검증에 필요)

⚠️ 예전 안내의 "Play Console > 설정 > API 액세스"에서 연결하는 방식은 **2024년에 없어졌다.**
지금은 Cloud 쪽에서 계정을 만들고, Play Console에는 **사용자로 초대**한다(2026-10-06 갱신).

1. **Google Cloud Console**(console.cloud.google.com) — 프로젝트 하나 선택(없으면 새로)
   - "API 및 서비스 > 라이브러리"에서 **Google Play Android Developer API**를 "사용"으로.
   - "IAM 및 관리자 > 서비스 계정 > 만들기". 이름만 넣고 역할은 **안 줘도 된다**(권한은 Play 쪽에서 준다).
   - 만든 계정 → "키 > 키 추가 > 새 키 만들기 > JSON" → 파일이 내려받아진다. **이 파일이 곧 비밀번호다**
     — 저장소에 넣지 말 것.
   - 조직 정책 때문에 "키 만들기"가 막혀 있으면(`iam.disableServiceAccountKeyCreation`) 그 정책을 프로젝트에서
     꺼야 한다(개인 계정이면 보통 없다).
2. **Play Console > 사용자 및 권한 > 새 사용자 초대**
   - 이메일: 서비스 계정 주소(`…@<프로젝트>.iam.gserviceaccount.com`)
   - 앱 권한에서 이 앱을 추가하고 **"재무 데이터 보기"**(구매 조회에 필요)를 켠다. 계정 전체 권한은 필요 없다.
   - 초대는 수락 절차 없이 바로 적용된다. **단 실제로 API가 통하기까지 최대 24~36시간** 걸린다는 보고가 많다 —
     그 사이 검증은 `401/403`으로 실패한다(앱에선 "결제 확인 실패", 구매는 소비 안 하고 남아 다음 실행에 재검증).
3. 시크릿 등록(JSON 파일의 `client_email`, `private_key` 값):

```bash
npx wrangler secret put GOOGLE_SERVICE_ACCOUNT_EMAIL
npx wrangler secret put GOOGLE_SERVICE_ACCOUNT_PRIVATE_KEY
```

(`PRIVATE_KEY`는 JSON 키 파일의 `private_key` 값을 `-----BEGIN PRIVATE KEY-----`부터 `END` 줄까지
붙여넣는다. JSON에서 복사해 줄바꿈이 `
` 글자로 들어가도, 앞뒤 따옴표가 붙어도 서버가 걸러 읽는다
(`importPrivateKey`, 2026-10-06 — 그 전엔 `
` 글자가 섞이면 모든 결제 검증이 실패했다).)

## 보관 기간 정리 (cron)

하루 한 번(UTC 18:27 = 한국 03:27) `wrangler.toml`의 `[triggers]`가 `scheduled()`를 불러
**중복 지급 방지용 흔적 표만** 정리한다(`src/index.js`의 `runRetentionCleanup`).

| 표 | 지우는 기준 | 근거 |
|---|---|---|
| `used_reward_tokens` | **48시간** 지난 nonce | 보상 토큰 유효기간 24시간 |
| `daily_rewards` | `normal_mode` 행: 보상 날짜가 **3일** 지난 행. `daily_challenge` 행: **지난달 1일 이전**(달력 기록, 2026-10-05) | 보상 날짜는 오늘 ±1일만 받는다(`withinDateSlop`) |
| `ad_rewards` | 보상 날짜가 **3일** 지난 행 | 광고 보상은 서버의 오늘(UTC) 날짜로만 센다 |

⚠️ **돈이 걸린 기록은 지우지 않는다** — `purchases`(지우면 옛 영수증으로 픽을 다시 받을
수 있다), `pix_spends`(환불 분쟁 근거), `pix_balances`·`owned_items`·`ad_removal`(현재 상태),
`linked_devices`, `monthly_milestones`, `daily_streaks`. `daily_challenge` 행을 **이번 달만 남기도록
좁히지 말 것** — 월초에 지난달 말일 판이 청구되면 지난달 월간 보너스 판정이 틀어진다. `tools/backend-check.sh`가 이 표들을 건드리면 실패하도록 막고 있다.

- cron은 **배포해야** 등록된다(`npm run deploy`). 로그는 `npx wrangler tail`.

## 요청 인증 (2026-09-14)

⚠️ 예전엔 uid만 알면 누구의 요청이든 통과했고, 리더보드 응답이 순위에 오른 모두의 uid를
내보내고 있었다 — 남의 uid로 그 사람의 픽을 쓸 수 있었다. 이제 **uid를 받는 모든 라우트**
(`/balance` `/entitlements` `/owned-items` `/reward-token` `/claim-reward` `/purchase-item`
`/spend-pix` `/verify-purchase`, `/link-account`의 `device_uid`)는
`Authorization: Bearer <그 uid의 인증 키>`가 있어야 한다. 없거나 틀리면 `401 unauthorized`,
서버에 비밀값이 없으면 `503 auth_unconfigured`. **키 없이 받도록 되돌리지 말 것.**
(`/admob-ssv`는 Google이 서명으로 부르는 콜백이라 예외.)

- 키 = `HMAC(AUTH_HMAC_SECRET, "auth:v1:" + uid)`. 상태를 저장하지 않아서 **두 워커에
  같은 `AUTH_HMAC_SECRET`만 넣으면** 한쪽이 발급한 키를 다른 쪽이 검증한다.
- ⚠️ `AUTH_HMAC_SECRET`을 바꾸면 모든 키가 무효가 된다. 기기는 이미 등록돼 있어 다시 받을
  수 없으므로 **바꾸지 말 것**(바꿔야 한다면 `registered_uids`를 비우는 절차까지 같이 설계).
- 발급 경로는 둘뿐이다: 기기 uid는 아래 `/register`(uid당 한 번), 계정 id는
  `/link-account` 성공 응답의 `auth_token`(구글 auth code로 본인 확인 뒤).

### 배포 순서

1. 두 워커에 같은 값으로 `npx wrangler secret put AUTH_HMAC_SECRET`.
2. 두 워커 모두 `npm run db:init`(새 표: shop `registered_uids`, leaderboard `player_stats`.
   전부 `IF NOT EXISTS`라 기존 데이터는 그대로).
3. 두 워커 `npm run deploy` → 그다음 새 앱을 배포.

⚠️ **옛 버전 앱은 키를 보내지 않으므로 서버 배포 순간부터 온라인 기능이 막힌다.** 아직
출시 전이라 감수했다. 출시 후 비슷한 변경을 할 땐 키 없는 요청을 한동안 받아주는 기간을 둘 것.

### `POST /register`

```json
{ "uid": "기기 uid (8~64자, 영문·숫자·_-)" }
```

- 처음이면 `{ ok: true, uid, auth_token }`. 클라이언트는 이 값을 설정 파일에 저장한다.
- 이미 등록된 uid면 `409 already_registered` — **키를 다시 주지 않는다.** 남의 uid로 키를
  받아가는 걸 막는 장치다. 대신 설정 파일을 잃은 기기는 그 uid의 키를 다시 받을 수 없다
  (재설치하면 uid도 새로 생기므로 실제로는 새 uid로 등록된다. 이어서 쓰려면 계정 연결).
- 옛 uid(이 기능 전에 이미 쓰던 기기)는 **처음 부른 쪽이 주인**이 된다. 출시 전이라 옛 uid는
  개발 기기뿐이다.
- `g:`로 시작하는 계정 id는 `400 invalid_uid` — 계정 키는 연결로만 받는다.
- 한도 STRICT.

## API

아래 uid를 받는 라우트는 전부 위 "요청 인증"의 키가 필요하다.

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

`difficulty`는 SettingsManager.Difficulty 값. `daily_challenge`는 0~2, `normal_mode`는
CUSTOM(3)까지 0~3(난이도 무관 보상이라 2026-10-05부터 CUSTOM도 받는다).

### `POST /claim-reward`

```json
{ "uid": "1234-5678", "date": "20260828", "reward_type": "daily_challenge", "difficulty": 1, "token": "..." }
```

- `daily_challenge`: 하루 1회, 10픽. 두 번째부터는 `already_claimed: true`, `pix_granted: 0`.
- `normal_mode`: 하루 1회, **난이도 무관 10픽**(CUSTOM=3 포함, 2026-10-05). 두 번째부터는
  `already_claimed: true`. (예전엔 그날 깬 최고 난이도 기준 2/5/10 + 차액 지급이었다.)
  `difficulty`는 `normal_mode`만 0~3, `daily_challenge`는 0~2.
- 응답: `{ ok: true, pix_granted, balance }`. 토큰이 안 맞으면
  `401 invalid_or_missing_token`.
- `daily_challenge`를 새로 받으면 **월간 출석 보너스**도 같이 판정한다(2026-10-05): 그 달
  (`date`의 `YYYYMM`) `daily_challenge` 행이 7/14/21/28개 이상인데 아직 안 받은 기준마다
  `MONTHLY_MILESTONE_PIX`(50/50/100/200픽, 월 최대 400)를 준다. `monthly_milestones`의 PK가 중복 지급을 막는다.
  응답에 `milestone_bonus`(이번에 준 보너스 합, 대개 0)와 `month_count`가 더 붙는다.
  `pix_granted`에는 보너스가 **안 들어 있다.** 금액은 앱 `scripts/ui/daily.gd`에도 표시용
  사본이 있다 — `tools/backend-check.sh`가 양쪽 일치를 검사한다.

### `GET /daily-progress?uid=&month=YYYYMM`

```json
{ "month": "202610", "days": ["20261001", "20261003"], "count": 2, "claimed": [], "milestones": {"7": 50, "14": 50, "21": 100, "28": 200}, "streak": 1 }
```

- 앱의 데일리 탭(달력·연속 기록·보너스 진행). `days`는 그 달 `daily_challenge`를 받은 날
  (= 데일리를 깬 날, UTC 날짜) — **지난달·이번 달만 남아 있다.** `streak`은 `daily_streaks` 표의
  연속 일수(마지막으로 깬 날이 오늘·어제가 아니면 0). 행을 지워도 연속 기록은 끊기지 않는다.
  순서가 뒤바뀐 청구(앱이 재시도로 어제 것을 늦게 보냄)는 남은 행으로 다시 센다.
  `month`를 빼면 이번 달(UTC). 한도 LENIENT.
- 서버에 기록이 남는 건 **보상을 청구한 판뿐**이다. 앱은 실패한 청구를 기기에 적어뒀다가 다음
  실행 때 다시 보낸다(`ShopClient.retry_pending_claims`) — 날짜가 ±1일 밖으로 지나면 400이라 버린다.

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

**클라이언트는 2026-09-08에 붙었다**(`scripts/autoload/AccountManager.gd` — 자동 로그인 →
auth code → 양쪽 워커에 `POST /link-account`). 계정에 이미 데이터가 있으면 설정 화면의
충돌 카드에서 사용자가 고른다(2026-09-14).

`PGS_OAUTH_CLIENT_ID` / `PGS_OAUTH_CLIENT_SECRET` 시크릿 중 하나라도 비어 있으면
`503 account_linking_unconfigured`로 정직하게 거절한다. 들어가 있는지는
`npx wrangler secret list`로 확인한다. **실기에서 실제로 연결해본 적은 아직 없다.**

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

**기기 uid의 인증 키**(`Authorization: Bearer`)가 필요하다 — 없으면 `401`. 안 그러면 남의
기기 uid를 내 구글 계정으로 입양해 그 픽을 가져갈 수 있다. `status:"linked"` 응답에는
**계정 id의 인증 키 `auth_token`**이 같이 온다(클라이언트는 이후 이 키를 쓴다).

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
