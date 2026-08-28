# 리더보드 백엔드 (Cloudflare Workers + D1)

데일리 퍼즐 완료 기록을 제출/조회하는 API. 계정 시스템이 없으므로 `SettingsManager.uid`
(기기별 랜덤 생성 ID)를 그대로 식별자로 쓴다. 서버는 상식적인 범위 검증 + 서명된
데일리 토큰(아래 "부정 제출 방지" 참고) 검증만 하고, 완전한 부정 제출 방지는 하지
않는다(계정 시스템이 생기기 전까진 구조적으로 불가능).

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

`LEADERBOARD_HMAC_SECRET`은 데일리 토큰 서명용 비밀키다. 아무 값이나 상관없지만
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

## 부정 제출 방지 (데일리 토큰)

계정이 없어서 완전한 방지는 불가능하지만, 최소한 "서버를 한 번도 안 거치고 curl
한 줄로 순위 조작"하는 수준은 막는다. 흐름:

1. 클라이언트가 데일리 퍼즐을 시작할 때 `GET /daily-token`으로 서명된 토큰을 미리 받아둔다.
2. 퍼즐을 다 풀면 `POST /scores`에 그 토큰을 같이 보낸다.
3. 서버는 토큰의 서명·유효기간(24시간)·토큰에 박힌 `(uid, puzzle_date, difficulty)`가
   제출 내용과 일치하는지 검증하고, 하나라도 안 맞으면 `401 invalid_or_missing_token`.

진짜로 퍼즐을 풀었다는 증거는 아니고(elapsed_seconds/mistake_count 자체는 여전히
클라이언트 자기 신고), 네트워크 트래픽을 들여다보고 토큰을 재사용하면 뚫릴 수 있다 —
"완전 차단"이 아니라 "장벽을 올리는" 용도로 설계함.

또한 예전엔 제출할 때마다 닉네임을 무조건 덮어써서, 남의 `uid`(리더보드 응답에 그대로
노출됨)만 알면 그 사람보다 빠른 시간을 만들 필요도 없이 이름만 바꿔치기할 수 있었다
(닉네임 스푸핑). 지금은 **점수가 실제로 개선될 때만** 닉네임도 같이 갱신한다.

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

### `GET /daily-token?uid=...&puzzle_date=YYYYMMDD&difficulty=0-3`

```json
{ "token": "eyJ1aWQiOi..." }
```

### `POST /scores`

```json
{
  "uid": "1234-5678",
  "nickname": "플레이어",
  "puzzle_date": "20260828",
  "difficulty": 1,
  "elapsed_seconds": 245.3,
  "mistake_count": 1,
  "token": "daily-token에서 받은 값"
}
```

같은 `(uid, puzzle_date, difficulty)` 조합은 최고기록(가장 빠른 시간)만 유지된다.
닉네임은 그 제출로 기록이 실제로 갱신될 때만 같이 갱신된다.

### `GET /scores?date=YYYYMMDD&difficulty=0-3&uid=...&limit=50`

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

### `POST /report`

```json
{ "reporter_uid": "1234-5678", "target_uid": "9999-0000", "puzzle_date": "20260828", "difficulty": 1, "reason": "선택 사항" }
```

토큰 불필요 — 신고는 남에게 손해를 끼치는 액션이 아니라 제보라서 누구나 보낼 수 있다.

## 무료 플랜 한도

Workers 요청 10만/일, D1 읽기 500만행/일·쓰기 10만행/일(플랜에 따라 다를 수 있음).
이 규모의 인디 게임 리더보드로는 충분히 여유 있음. 초과 시 Cloudflare 대시보드에서
사용량 확인 후 유료 전환 검토.
