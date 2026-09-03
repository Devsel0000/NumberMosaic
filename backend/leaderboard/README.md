# 리더보드 백엔드 (Cloudflare Workers + D1)

데일리 퍼즐의 **시드를 발급**하고 완료 기록을 제출/조회하는 API. 계정 시스템이
없으므로 `SettingsManager.uid`(기기별 랜덤 생성 ID)를 그대로 식별자로 쓴다. 서버는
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

또한 예전엔 제출할 때마다 닉네임을 무조건 덮어써서, 남의 `uid`(리더보드 응답에 그대로
노출됨)만 알면 그 사람보다 빠른 시간을 만들 필요도 없이 이름만 바꿔치기할 수 있었다
(닉네임 스푸핑). 지금은 **그 날의 첫 기록을 세울 때 딱 한 번만** 닉네임이 저장되고,
이후 제출은 스코어와 마찬가지로 무시되므로 닉네임도 바뀌지 않는다.

## 요청 한도 (rate limit)

Cloudflare Workers Rate Limiting API 바인딩(`wrangler.toml`의 `[[ratelimits]]`)을
쓴다. 계정이 없어서 `uid`는 클라이언트가 마음대로 새로 만들 수 있어 신뢰할 수
있는 식별자가 아니므로, 실제 요청을 보낸 `cf-connecting-ip`(Cloudflare가
검증해서 넣어주는 헤더 — 스푸핑 불가)를 키로 쓴다.

| 바인딩 | 한도 | 적용 라우트 |
|---|---|---|
| `RATE_LIMITER_STRICT` | IP당 10회/60초 | `POST /scores`, `POST /report` |
| `RATE_LIMITER_LENIENT` | IP당 30회/60초 | `GET /daily`, `GET /scores` |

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

```bash
# 처리 안 된 신고 확인
npx wrangler d1 execute mosaic-leaderboard --remote \
  --command="SELECT id, target_uid, target_nickname, reason, puzzle_date, difficulty FROM reports WHERE status = 'open' ORDER BY created_at DESC"

# 확인 후 처리 표시(예: 닉네임을 강제로 바꾸고 처리 완료로 표시)
npx wrangler d1 execute mosaic-leaderboard --remote \
  --command="UPDATE scores SET nickname = '(닉네임 변경됨)' WHERE uid = '<target_uid>'"
npx wrangler d1 execute mosaic-leaderboard --remote \
  --command="UPDATE reports SET status = 'resolved' WHERE id = <id>"
```

## API

### `GET /daily?uid=...&date=YYYYMMDD`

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

### `POST /scores`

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
    { "rank": 1, "uid": "...", "nickname": "...", "elapsed_seconds": 123.4, "mistake_count": 0 }
  ],
  "me": { "rank": 57, "elapsed_seconds": 245.3, "mistake_count": 1, "in_top": false }
}
```

`uid`를 안 넘기면 `me`는 `null`. `date`를 생략하면 서버 UTC 기준 오늘 날짜.
난이도는 날짜에서 유도하므로 따로 넘기지 않는다(응답에는 들어있다).

### `POST /report`

```json
{ "reporter_uid": "1234-5678", "target_uid": "9999-0000", "puzzle_date": "20260903", "reason": "선택 사항" }
```

토큰 불필요 — 신고는 남에게 손해를 끼치는 액션이 아니라 제보라서 누구나 보낼 수 있다.
같은 `(reporter_uid, target_uid, puzzle_date)` 조합은 한 줄만 쌓인다(연타 방지).

## 무료 플랜 한도

Workers 요청 10만/일, D1 읽기 500만행/일·쓰기 10만행/일(플랜에 따라 다를 수 있음).
이 규모의 인디 게임 리더보드로는 충분히 여유 있음. 초과 시 Cloudflare 대시보드에서
사용량 확인 후 유료 전환 검토.
