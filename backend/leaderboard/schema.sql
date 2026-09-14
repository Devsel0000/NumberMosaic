-- 데일리모자이크 리더보드 D1 스키마.
-- 적용: npx wrangler d1 execute mosaic-leaderboard --remote --file=./schema.sql
--
-- 전부 IF NOT EXISTS라 이미 배포된 DB에 다시 실행해도 안전하다(기존 데이터 유지).

CREATE TABLE IF NOT EXISTS scores (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  uid TEXT NOT NULL,
  nickname TEXT NOT NULL,
  puzzle_date TEXT NOT NULL,       -- "YYYYMMDD", 데일리 퍼즐 시드 날짜 (UTC 기준)
  difficulty INTEGER NOT NULL,     -- SettingsManager.Difficulty 값 (데일리는 1=보통 또는 2=어려움만)
  elapsed_seconds REAL NOT NULL,
  mistake_count INTEGER NOT NULL,
  submitted_at INTEGER NOT NULL    -- unix seconds
);

-- 한 유저는 (날짜 x 난이도)당 최고기록 한 줄만 유지한다.
CREATE UNIQUE INDEX IF NOT EXISTS idx_scores_uid_date_diff
  ON scores(uid, puzzle_date, difficulty);

-- 순위 조회(날짜+난이도로 필터 후 시간순 정렬)용 인덱스.
CREATE INDEX IF NOT EXISTS idx_scores_rank_lookup
  ON scores(puzzle_date, difficulty, elapsed_seconds);

-- 제출 토큰 1회용 처리. GET /daily가 발급한 토큰의 nonce를 여기 넣어보고,
-- 이미 있으면(PRIMARY KEY 충돌) 그 토큰으로는 다시 제출할 수 없다 —
-- 네트워크에서 토큰을 캡처해 더 빠른 시간으로 재제출하는 리플레이를 막는다.
--
-- 정리: 하루 한 번 cron이 48시간 지난 줄을 지운다(src/index.js의 runRetentionCleanup).
-- scores(8일)·처리 끝난 reports(30일)도 같은 작업이 정리한다.
CREATE TABLE IF NOT EXISTS used_daily_tokens (
  nonce TEXT PRIMARY KEY,
  uid TEXT NOT NULL,
  puzzle_date TEXT NOT NULL,
  used_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_used_daily_tokens_cleanup
  ON used_daily_tokens(used_at);

-- 불쾌한 닉네임 신고. 자동 조치는 없고 사람이 손으로 확인해서 처리한다
-- (README.md의 "신고 확인" 쿼리 참고).
CREATE TABLE IF NOT EXISTS reports (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  reporter_uid TEXT NOT NULL,
  target_uid TEXT NOT NULL,
  target_nickname TEXT NOT NULL,
  puzzle_date TEXT NOT NULL,
  difficulty INTEGER NOT NULL,
  reason TEXT NOT NULL DEFAULT '',
  created_at INTEGER NOT NULL,
  status TEXT NOT NULL DEFAULT 'open'
);

-- 같은 사람이 같은 대상을 같은 날짜로 반복 신고해도 한 줄만 남긴다(연타로 D1을
-- 채우는 걸 막고, 검수 큐도 깨끗하게 유지). handleReport의 ON CONFLICT가 이 인덱스를
-- 대상으로 한다.
CREATE UNIQUE INDEX IF NOT EXISTS idx_reports_dedup
  ON reports(reporter_uid, target_uid, puzzle_date);

CREATE INDEX IF NOT EXISTS idx_reports_status ON reports(status, created_at);

-- ---------- 계정 연결 (Google Play Games Services) ----------
--
-- 어떤 기기 uid가 어떤 계정(account_id)에 흡수됐는지. device_uid가 PRIMARY KEY라
-- 같은 기기를 두 번 연결해도 두 번 처리되지 않는다 — POST /link-account 멱등성의
-- 근거가 이 제약이다.
--
-- outcome:
--   'adopted'   — 계정에 데이터가 없어서 기기 uid의 행을 전부 account_id로 옮겼다.
--   'discarded' — 계정에 이미 데이터가 있어서 사용자가 "계정 데이터로 계속"을 골랐다.
--                 기기 행은 **지우지 않고** 원래 uid 아래 그대로 둔다(로그아웃하면
--                 기기 데이터가 그대로 다시 보인다). docs/account-plan.md 4-3절.
--
-- shop / leaderboard는 별개 D1이라 교차 트랜잭션이 안 된다. 그래서 양쪽에 같은
-- 표를 두고 각자 독립적으로 판단한다 — 한쪽이 'adopted'이고 다른 쪽이
-- 'discarded'인 상태가 정상적으로 존재할 수 있다(설계 4-2절).
--
-- 기존 테이블의 uid 컬럼은 이름도 구조도 그대로 둔다. 연결 후에는 그 자리에
-- account_id가 들어갈 뿐이라 스키마 변경 없이 배포된다.
CREATE TABLE IF NOT EXISTS linked_devices (
  device_uid TEXT PRIMARY KEY,
  account_id TEXT NOT NULL,
  linked_at  INTEGER NOT NULL,
  outcome    TEXT NOT NULL   -- 'adopted' | 'discarded'
);

CREATE INDEX IF NOT EXISTS idx_linked_devices_account
  ON linked_devices(account_id);

-- ---------- 닉네임 잠금 (신고 검수 결과) ----------
--
-- 검수해서 부적절하다고 판단한 uid. 여기 있는 uid(또는 이 uid를 흡수한 계정 —
-- linked_devices로 따라간다)가 점수를 제출하면 보낸 닉네임 대신
-- src/index.js의 LOCKED_NICKNAME이 들어간다.
--
-- 데일리 점수는 날짜마다 새 행이라, 기존 행의 닉네임만 UPDATE해서는 다음 날 같은
-- 닉네임이 다시 올라온다. 그걸 막기 위한 표다. 잠금 해제는 행을 지우면 된다.
-- 조치 방법은 README.md의 "신고 (수동 검수)" 절.
CREATE TABLE IF NOT EXISTS nickname_locks (
  uid       TEXT PRIMARY KEY,
  locked_at INTEGER NOT NULL,
  note      TEXT NOT NULL DEFAULT ''
);

-- ---------- 개인 기록 (2026-09-14) ----------
--
-- 난이도×모드별 완료 횟수·최고 기록·누적 시간과 연속 도전. JSON 한 덩어리(4KB 이하).
-- 합치는 규칙은 src/index.js의 mergeStats. 계정 연결 입양 때 uid를 같이 옮긴다.
-- ⚠️ 지우지 말 것(보관 기간 정리 대상 아님) — 기기를 바꿔도 남기려고 만든 표다.
CREATE TABLE IF NOT EXISTS player_stats (
  uid        TEXT PRIMARY KEY,
  stats      TEXT NOT NULL,
  updated_at INTEGER NOT NULL
);
