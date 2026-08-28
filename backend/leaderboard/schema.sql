-- 데일리모자이크 리더보드 D1 스키마.
-- 적용: npx wrangler d1 execute mosaic-leaderboard --remote --file=./schema.sql

CREATE TABLE IF NOT EXISTS scores (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  uid TEXT NOT NULL,
  nickname TEXT NOT NULL,
  puzzle_date TEXT NOT NULL,       -- "YYYYMMDD", 데일리 퍼즐 시드 날짜 (기기 로컬 기준)
  difficulty INTEGER NOT NULL,     -- SettingsManager.Difficulty 값과 동일 (0=쉬움,1=보통,2=어려움,3=커스텀)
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

CREATE INDEX IF NOT EXISTS idx_reports_status ON reports(status, created_at);
