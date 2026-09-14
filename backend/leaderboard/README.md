# 리더보드 백엔드 (Cloudflare Workers + D1)

데일리 퍼즐의 **시드를 발급**하고 완료 기록을 제출/조회하는 API + 개인 기록 저장소.
식별자는 `SettingsManager.uid`(기기별 랜덤 ID, 구글 계정에 연결하면 계정 id)이고, uid를
받는 요청은 그 uid의 인증 키가 있어야 한다(아래 "요청 인증"). 서버는
상식적인 범위 검증 + 1회용 서명 토큰 검증만 하고(아래 "부정 제출 방지" 참고),
완전한 부정 제출 방지는 하지 않는다(계정 시스템이 생기기 전까진 구조적으로 불가능).

## 최초 배포

```bash
cd backend/leaderboard
npm install
npx wrangler login          # 기존 Cloudflare 계정으로 로그인
npx wrangler d1 create mosaic-leaderboard
```

`d1 create` 출력에 나오는 `database_id`를 `wrangler.toml`의
`database_id = "REPLACE_WITH_D1_DATABASE_ID"` 자리에 채워넣는다.

```bash
npm run db:init             # schema.sql 적용
npx wrangler secret put LEADERBOARD_HMAC_SECRET   # 아래 무작위 값 아무거나 붙여넣기
npx wrangler secret put AUTH_HMAC_SECRET          # 요청 인증 키용 — 상점 워커와 **같은 값**
npm run deploy               # Worker 배포 → https://mosaic-leaderboard.<계정서브도메인>.workers.dev
```

`LEADERBOARD_HMAC_SECRET`은 **데일리 시드 유도 + 제출 토큰 서명**에 쓰는 비밀키다. 아무 값이나 상관없지만
충분히 무작위해야 한다 — 예: `python3 -c "import secrets; print(secrets.token_urlsafe(32))"`.
**절대 커밋하지 않는다**(`.dev.vars`로 로컬 테스트 시 `.gitignore`에 이미 걸려있음).

배포 후 나온 URL을 `scripts/autoload/LeaderboardClient.gd`의 `BASE_URL` 상수에
채워넣어야 클라이언트가 실제로 연동된다.

## 로컬 개발

```bash
npm run dev
```

`wrangler dev`는 로컬 SQLite로 D1을 에뮬레이트한다(`--remote` 없이 실행 시).
`scripts/autoload/LeaderboardClient.gd`의 `BASE_URL`을 `http://127.0.0.1:8787`로
잠깐 바꿔서 에디터에서 테스트 가능.

## 요청 인증 (2026-09-14)

`GET /daily` · `POST /scores` · `POST /report`(신고자) · `GET/POST /stats` ·
`POST /link-account`(기기 uid)는 `Authorization: Bearer <그 uid의 인증 키>`가 있어야 한다.
키는 **상점 워커의 `POST /register`**(기기)나 `/link-account` 성공 응답(계정)으로 받는다.
두 워커가 같은 `AUTH_HMAC_SECRET`으로 키를 만들기 때문에 상점에서 받은 키가 여기서도
통한다 — 규칙·배포 순서·주의사항 전문은 [상점 README "요청 인증"](../shop/README.md).

`GET /scores`만 키 없이도 된다(순위는 공개 정보). 키가 맞을 때만 `me`와 `is_me`가 채워진다.

⚠️ **순위 응답에 uid를 싣지 않는다.** 항목마다 `entry_id` = `HMAC(LEADERBOARD_HMAC_SECRET,
"entry:v1:<날짜>:<uid>")` 앞 22자를 준다. 날짜마다 달라서 여러 날을 모아도 같은 사람인지
알 수 없다. 신고는 이 값으로 받고 서버가 원래 uid를 찾는다. **uid를 다시 싣지 말 것.**

## 데일리 시드 (서버가 정한다)

데일리 퍼즐의 **시드·난이도·격자 크기는 전부 서버가 내려준다**(`GET /daily`).
클라이언트는 받은 시드를 `PuzzleGenerator`에 그대로 넣어 결정론적으로 같은 판을
만든다 — 보드 데이터를 네트워크로 주고받을 필요가 없다.

시드는 D1에 저장하지 않고 `HMAC(LEADERBOARD_HMAC_SECRET, "daily-seed:v1:<날짜>")`
에서 유도한다:

- 서버가 상태를 하나도 안 들고도 항상 같은 답을 준다(재배포/장애와 무관).
- 비밀키를 모르면 **내일 시드를 미리 계산할 수 없다** — 미리 풀어두고 0초에
  제출하는 걸 막는다. (예전엔 클라이언트가 `YYYYMMDD`를 그대로 시드로 썼다.)

난이도도 날짜(요일)에서 서버가 직접 계산한다(월~목=보통, 금~일=어려움).
`POST /scores`는 클라이언트가 보낸 난이도를 아예 받지 않는다 — 예전엔 0~3 아무
값이나 받아줘서 데일리에 존재하지도 않는 난이도 칸에 쓰레기 순위표를 만들 수 있었다.

> ⚠️ `LEADERBOARD_HMAC_SECRET`을 교체하면 그 날부터 시드가 전부 바뀐다. 진행 중인
> 데일리 판이 무효가 되므로 로테이션은 **UTC 자정 직후**에만 한다.

## 데일리 재도전 정책 (처음 성공한 한 번만 반영)

그 날의 데일리는 **처음 성공한 한 번만 리더보드에 반영**된다.
`INSERT ... ON CONFLICT(uid, puzzle_date, difficulty) DO NOTHING` — 이미 그 조합의
점수가 있으면 이후 제출은 전부 조용히 무시하고 `{"ok":true,"already_submitted":true}`를
돌려준다(예전엔 "더 빠른 시간이면 갱신"이었다).

이렇게 정한 이유: 데일리는 전 세계가 같은 판을 풀어야 순위 비교가 의미 있는데,
실패(또는 완료) 후 판을 다시 시작할 수 있게 두면(재시도, 혹은 메인 화면에서
데일리를 다시 눌러도 같은 시드로 새 판이 시작됨) 정답을 이미 부분적으로/완전히
알고 있는 채로 다시 풀 수 있다 — "연습해서 외운 뒤 깨끗한 판에서 블리츠"가
가능해져서 "다들 처음 보는 판을 푼다"는 전제가 깨진다.

**재시도 자체는 막지 않는다.** 실패해도, 심지어 이미 성공했어도 계속 그 날의
퍼즐을 다시 풀 수 있다 — 다만 그 결과가 리더보드에 올라가는 건 그 날 처음
성공했을 때 한 번뿐이다. 클라이언트는 완료할 때마다 그냥 `POST /scores`를
부르면 되고(재시도로 완료한 것도 포함), 서버가 알아서 걸러준다.

## 부정 제출 방지 (1회용 제출 토큰)

계정이 없어서 완전한 방지는 불가능하지만, 최소한의 장벽은 둔다. 흐름:

1. 데일리를 시작할 때 `GET /daily`가 시드와 함께 서명된 토큰을 준다.
   토큰에는 `(uid, 날짜, 난이도, 시드, nonce, 발급시각)`이 박혀 있다.
2. 퍼즐을 다 풀면 `POST /scores`에 그 토큰을 같이 보낸다.
3. 서버는 서명·유효기간(24시간)·바인딩된 값을 검증하고, **nonce를 점수 기록과
   같은 D1 batch(트랜잭션)에서 소비한다**. 이미 쓴 nonce면 batch 전체가 롤백되고
   `{"ok":true,"already_submitted":true}`가 돌아온다.

nonce 덕분에 네트워크에서 토큰을 캡처해 재사용하는 리플레이가 막히고, 위
"처음 성공한 한 번만" 정책 덕분에 새 토큰으로 다시 완료해도(연습 후 블리츠)
점수는 안 바뀐다. 다만:

- `elapsed_seconds`/`mistake_count` 자체는 여전히 클라이언트 자기 신고다.
- `GET /daily`를 다시 호출하면 새 토큰을 받을 수 있다(재시도에 필요 — 단, 위
  정책 때문에 재시도로 완료해도 이미 오늘 기록이 있으면 반영되지 않는다).

즉 "완전 차단"이 아니라 "장벽을 올리는" 용도다 — 진짜 방지는 계정 시스템 +
서버 측 풀이 검증이 있어야 가능하다.

또한 예전엔 제출할 때마다 닉네임을 무조건 덮어써서, 남의 `uid`(당시엔 리더보드 응답에
그대로 노출됐다 — 지금은 싣지 않고 제출에 인증 키도 필요하다)만 알면 그 사람보다 빠른 시간을 만들 필요도 없이 이름만 바꿔치기할 수 있었다
(닉네임 스푸핑). 지금은 **그 날의 첫 기록을 세울 때 딱 한 번만** 닉네임이 저장되고,
이후 제출은 스코어와 마찬가지로 무시되므로 닉네임도 바뀌지 않는다.

## 요청 한도 (rate limit)

Cloudflare Workers Rate Limiting API 바인딩(`wrangler.toml`의 `[[ratelimits]]`)을
쓴다. 계정이 없어서 `uid`는 클라이언트가 마음대로 새로 만들 수 있어 신뢰할 수
있는 식별자가 아니므로, 실제 요청을 보낸 `cf-connecting-ip`(Cloudflare가
검증해서 넣어주는 헤더 — 스푸핑 불가)를 키로 쓴다.

| 바인딩 | 한도 | 적용 라우트 |
|---|---|---|
| `RATE_LIMITER_STRICT` | IP당 10회/60초 | `POST /scores`, `POST /report`, `POST /stats`, `POST /link-account` |
| `RATE_LIMITER_LENIENT` | IP당 30회/60초 | `GET /daily`, `GET /scores`, `GET /stats` |

한도를 넘으면 `429 {"error":"rate_limited"}`. 바인딩이 없는 환경(예: 이 기능을
지원 안 하는 구버전 wrangler)에서는 조용히 통과시킨다 — 한도 체크는 가용성을
지키는 부가 방어이지, 없다고 API 자체를 막을 이유는 아니기 때문이다.

IP 기반이라 CGNAT(여러 사용자가 같은 공인 IP를 공유하는 환경)에서는 정상
사용자끼리 한도를 나눠 쓰게 될 수 있다 — 계정 시스템이 없어 그보다 나은
식별자가 없는 채로 감수한 트레이드오프다. 이 프로젝트 규모의 정상 트래픽량
에서는 위 한도로 충분히 여유 있다.

## 신고 (수동 검수)

불쾌한 닉네임은 자동 필터링하지 않는다 — `POST /report`로 신고만 `reports` 테이블에
쌓이고, 실제 조치(닉네임 초기화 등)는 사람이 직접 확인해서 처리한다.

앱은 다른 사람의 uid를 모른다(순위 응답에 없음). 신고는 `entry_id`로 오고 **서버가 그
날짜의 점수에서 원래 uid를 찾아 `target_uid`에 그대로 기록한다** — 그래서 아래 조치
쿼리는 예전과 똑같이 uid 단위로 쓴다(소유자 결정 2026-09-14: uid는 올리되 앱엔 안 보인다).

```bash
# 처리 안 된 신고 확인
npx wrangler d1 execute mosaic-leaderboard --remote \
  --command="SELECT id, target_uid, target_nickname, reason, puzzle_date, difficulty FROM reports WHERE status = 'open' ORDER BY created_at DESC"

# 확인 후 조치 — 세 줄을 전부 실행한다.
# 1) 앞으로의 제출도 막는다(잠금). 이게 없으면 데일리는 날짜마다 새 행이라
#    다음 날 같은 닉네임이 다시 올라온다.
npx wrangler d1 execute mosaic-leaderboard --remote \
  --command="INSERT OR IGNORE INTO nickname_locks (uid, locked_at, note) VALUES ('<target_uid>', CAST(strftime('%s','now') AS INTEGER), '<신고 id>')"
# 2) 이미 올라가 있는 행을 바꾼다. 문자열은 src/index.js의 LOCKED_NICKNAME과 같게.
npx wrangler d1 execute mosaic-leaderboard --remote \
  --command="UPDATE scores SET nickname = '(닉네임 변경됨)' WHERE uid = '<target_uid>'"
# 3) 처리 완료 표시
npx wrangler d1 execute mosaic-leaderboard --remote \
  --command="UPDATE reports SET status = 'resolved' WHERE id = <id>"

# 잠금 해제(오판이었을 때). 이미 바뀐 기존 행의 닉네임은 되돌아가지 않는다 —
# 그 사람이 다음에 제출하는 행부터 원래 닉네임이 들어간다.
npx wrangler d1 execute mosaic-leaderboard --remote \
  --command="DELETE FROM nickname_locks WHERE uid = '<target_uid>'"
```

잠금은 계정 연결을 따라간다: 잠긴 기기 uid가 구글 계정에 연결되면(입양이든 기기
데이터를 버리든) 그 계정의 제출도 잠긴 것으로 본다(`linked_devices` 조회).

⚠️ `nickname_locks` 표는 2026-09-11에 추가됐다. 이미 배포된 DB에는 **`npm run db:init`을
한 번 더 실행해야** 생긴다(전부 `IF NOT EXISTS`라 기존 데이터는 그대로다). 표가 없는
상태로 Worker를 먼저 배포해도 제출은 정상 동작하지만(잠금 조회 실패 = 잠기지 않음),
잠금이 먹지 않는다.

## 보관 기간 정리 (cron)

하루 한 번(UTC 18:17 = 한국 03:17) `wrangler.toml`의 `[triggers]`가 `scheduled()`를 불러
오래된 행을 지운다(`src/index.js`의 `runRetentionCleanup`).

| 표 | 지우는 기준 | 근거 |
|---|---|---|
| `scores` | 퍼즐 날짜가 **8일** 지난 행 | 리더보드 화면이 최근 7일 탭을 보여준다 + 기기·UTC 날짜 경계 1일 |
| `used_daily_tokens` | **48시간** 지난 nonce | 토큰 유효기간이 24시간이라 그 뒤론 재사용 자체가 불가능 |
| `reports` | **처리 끝난(resolved)** 것 중 30일 지난 행 | 처리 안 된 신고는 절대 지우지 않는다 |

`nickname_locks`·`linked_devices`는 기간이 아니라 상태라 지우지 않는다.

⚠️ 점수를 8일만 두므로 **계정 충돌 요약의 `clears`/`best_seconds`도 최근 기록만** 센다
(화면에도 "최근"이라고 적었다). 리더보드 탭을 늘리면 `SCORE_RETENTION_DAYS`도 같이 늘릴 것.

- cron은 **배포해야** 등록된다(`npm run deploy`). 등록 확인은 Cloudflare 대시보드 →
  Workers → mosaic-leaderboard → Settings → Triggers.
- 실행 로그는 `npx wrangler tail`로 본다(`retention cleanup: scores=… …` 한 줄).
- 로컬에서 미리 돌려보려면 `npx wrangler dev --test-scheduled` 후
  `curl "http://127.0.0.1:8787/__scheduled?cron=17+18+*+*+*"`.
- 코드만 검사하려면 저장소 루트에서 `bash tools/backend-check.sh`(가짜 DB로 호출, 서버 무관).

## API

### `GET /daily?uid=...&date=YYYYMMDD` (인증 키 필요)

`date`를 생략하면 서버 UTC 기준 오늘. 오늘 ±1일 밖의 날짜는 `400 invalid_date`.

```json
{
  "date": "20260903",
  "difficulty": 1,
  "grid_size": 12,
  "clue_reveal_ratio": 0.55,
  "seed": 1111522028,
  "token": "eyJ1aWQiOi..."
}
```

### `POST /scores` (인증 키 필요)

```json
{
  "uid": "1234-5678",
  "nickname": "플레이어",
  "puzzle_date": "20260903",
  "elapsed_seconds": 245.3,
  "mistake_count": 1,
  "token": "/daily에서 받은 값"
}
```

`difficulty`는 보내지 않는다 — 서버가 `puzzle_date`에서 유도한다.
같은 `(uid, puzzle_date, difficulty)` 조합은 **처음 성공한 제출 한 번만** 기록되고
(위 "데일리 재도전 정책" 참고), 그 이후 제출은 새 토큰으로 보내도 무시되며
`{"ok":true,"already_submitted":true}`가 돌아온다. 같은 토큰(nonce)을 재사용해도
마찬가지로 `already_submitted:true`.

### `GET /scores?date=YYYYMMDD&uid=...&limit=50`

```json
{
  "date": "20260828",
  "difficulty": 1,
  "entries": [
    { "rank": 1, "entry_id": "Gp6FMOQtL9tvGonw_dfLpN", "is_me": false, "nickname": "...", "elapsed_seconds": 123.4, "mistake_count": 0 }
  ],
  "me": { "rank": 57, "elapsed_seconds": 245.3, "mistake_count": 1, "in_top": false }
}
```

`uid`를 안 넘기거나 **그 uid의 인증 키가 없으면** `me`는 `null`이고 `is_me`는 전부 `false`
(거절하지는 않는다). `date`를 생략하면 서버 UTC 기준 오늘 날짜.
난이도는 날짜에서 유도하므로 따로 넘기지 않는다(응답에는 들어있다).

### `POST /report`

```json
{ "reporter_uid": "1234-5678", "entry_id": "GET /scores의 entry_id", "puzzle_date": "20260903", "reason": "선택 사항" }
```

제출 토큰은 필요 없지만 **신고자 uid의 인증 키는 필요하다**(남의 이름으로 신고를 쌓지
못하게). 서버가 그 날짜의 점수에서 `entry_id`의 주인을 찾아 `target_uid`로 기록한다.
못 찾으면 `404 entry_not_found`(8일이 지나 점수가 지워진 날짜 포함), 자기 자신이면
`400 cannot_report_self`.
같은 `(reporter_uid, target_uid, puzzle_date)` 조합은 한 줄만 쌓인다(연타 방지).

### `GET /stats?uid=...` · `POST /stats` (인증 키 필요) — 개인 기록

```json
{ "uid": "…",
  "stats": {
    "entries": { "1_0": { "completions": 3, "best_seconds": 150.0, "total_seconds": 900.0 } },
    "streak": { "current": 5, "last_play_date": "20260912" } } }
```

- `entries`의 키는 `난이도_모드`(난이도 0~3, 모드 0=일반/1=도전). 최고 기록이 없으면 `-1`.
- `GET`은 `{ uid, stats }`(없으면 `stats: null`). `POST`는 받은 값을 **저장된 값과 합쳐서**
  저장하고 `{ ok: true, stats: 합친 결과 }`를 돌려준다. 합치는 규칙은 `src/index.js`의
  `mergeStats` 주석 — 클라이언트 `StatsManager.merge()`와 **같아야 한다.**
- JSON 4KB 넘으면 `413 too_large`, 모양이 틀리면 `400 invalid_stats`.
- 표는 `player_stats`(uid당 한 줄). 보관 기간 정리 대상이 아니고, 계정 입양 때 같이 옮긴다.

## 무료 플랜 한도

Workers 요청 10만/일, D1 읽기 500만행/일·쓰기 10만행/일(플랜에 따라 다를 수 있음).
이 규모의 인디 게임 리더보드로는 충분히 여유 있음. 초과 시 Cloudflare 대시보드에서
사용량 확인 후 유료 전환 검토.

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

**기기 uid의 인증 키**(`Authorization: Bearer`)가 필요하다 — 없으면 `401`. `status:"linked"`
응답에는 **계정 id의 인증 키 `auth_token`**이 같이 온다.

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
  leaderboard 요약은 `player_stats`(총 클리어·최고 기록)를 먼저 보고, 없으면 최근 8일 점수로 센다.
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
