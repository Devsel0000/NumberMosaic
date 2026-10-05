-- 데일리모자이크 상점 결제 검증/재화 원장 D1 스키마.
-- 적용: npx wrangler d1 execute mosaic-shop --remote --file=./schema.sql

CREATE TABLE IF NOT EXISTS purchases (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  uid TEXT NOT NULL,
  sku TEXT NOT NULL,
  purchase_token TEXT NOT NULL,
  verified_at INTEGER NOT NULL
);

-- 같은 purchase_token이 두 번 처리되지 않게(재전송/리플레이로 재화 중복 지급 방지).
CREATE UNIQUE INDEX IF NOT EXISTS idx_purchases_token ON purchases(purchase_token);

CREATE TABLE IF NOT EXISTS pix_balances (
  uid TEXT PRIMARY KEY,
  balance INTEGER NOT NULL DEFAULT 0
);

-- 일일 보상(데일리 챌린지 완료 / 일반모드 완료) 지급 이력 — 하루 한 종류당
-- 한 번만 지급하기 위한 dedup. normal_mode는 그날 깬 최고 난이도로 "업그레이드"
-- 가능하다(쉬움 깨서 2픽 받은 뒤 같은 날 어려움도 깨면 차액 8픽만 추가 지급).
CREATE TABLE IF NOT EXISTS daily_rewards (
  uid TEXT NOT NULL,
  reward_date TEXT NOT NULL,
  reward_type TEXT NOT NULL, -- 'daily_challenge' | 'normal_mode'
  tier INTEGER NOT NULL DEFAULT 0, -- normal_mode: 지급 기준이 된 난이도(0=쉬움,1=보통,2=어려움)
  pix_granted INTEGER NOT NULL,
  claimed_at INTEGER NOT NULL,
  PRIMARY KEY (uid, reward_date, reward_type)
);

-- 보상 토큰 1회용 처리. GET /reward-token이 발급한 토큰의 nonce를 지급 쓰기와
-- 같은 batch에 넣어보고, 이미 있으면(PRIMARY KEY 충돌) batch 전체가 롤백돼
-- 재지급되지 않는다 — 네트워크에서 토큰을 캡처해 재사용하는 리플레이를 막는다.
--
-- 정리: 하루 한 번 cron이 48시간 지난 줄을 지운다(src/index.js의 runRetentionCleanup).
-- daily_rewards·ad_rewards도 3일 지난 날짜를 같은 작업이 정리한다. purchases·pix_spends는 지우지 않는다.
CREATE TABLE IF NOT EXISTS used_reward_tokens (
  nonce TEXT PRIMARY KEY,
  uid TEXT NOT NULL,
  reward_date TEXT NOT NULL,
  reward_type TEXT NOT NULL,
  used_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_used_reward_tokens_cleanup
  ON used_reward_tokens(used_at);

-- 광고 시청 보상(AdMob SSV 콜백으로만 지급 — 클라이언트가 직접 요청 못 함).
-- 하루 최대 지급 횟수 집계용.
CREATE TABLE IF NOT EXISTS ad_rewards (
  uid TEXT NOT NULL,
  reward_date TEXT NOT NULL,
  count INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (uid, reward_date)
);

-- 광고 제거(유료, 30일 시한부) 만료 시각. 이미 활성 상태에서 또 사면 만료
-- 시점부터 30일 연장(구매 시점부터가 아니라).
CREATE TABLE IF NOT EXISTS ad_removal (
  uid TEXT PRIMARY KEY,
  expires_at INTEGER NOT NULL
);

-- 픽으로 사는, 한 번 사면 계속 소유하는 코스메틱(개별 색상, 아바타 아이콘 등).
-- item_id -> 가격(픽) 매핑은 src/index.js의 PIX_ITEM_PRICES가 유일한 기준이다
-- (클라이언트 CustomizePresets는 같은 id로 표시만 함 — 실제 차감 금액은
-- 클라이언트가 보낸 값이 아니라 항상 이 서버 쪽 표를 봄).
CREATE TABLE IF NOT EXISTS owned_items (
  uid TEXT NOT NULL,
  item_id TEXT NOT NULL,
  purchased_at INTEGER NOT NULL,
  PRIMARY KEY (uid, item_id)
);

-- 반복 소비되는 픽 지출(게임 내 힌트 등) 원장. nonce는 "같은 요청을 두 번
-- 처리하지 않기"(네트워크 재시도) 용도일 뿐 — 힌트는 여러 번 사는 게 정상이라
-- owned_items처럼 (uid, reason)을 유일하게 두지 않는다.
CREATE TABLE IF NOT EXISTS pix_spends (
  nonce TEXT PRIMARY KEY,
  uid TEXT NOT NULL,
  reason TEXT NOT NULL,
  amount INTEGER NOT NULL,
  spent_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_pix_spends_uid ON pix_spends(uid, spent_at);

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

-- ---------- 요청 인증: 기기 uid 등록 (2026-09-14) ----------
--
-- POST /register가 기기 uid의 인증 키를 **처음 한 번만** 발급하기 위한 표.
-- 키 자체는 저장하지 않는다(HMAC이라 매번 계산) — "이미 발급했는가"만 기록한다.
-- ⚠️ 지우지 말 것(보관 기간 정리 대상 아님). 지우면 uid를 아는 누구나 그 uid의 키를
-- 다시 받아갈 수 있다. tools/backend-check.sh가 정리 작업이 이 표를 건드리면 실패한다.
CREATE TABLE IF NOT EXISTS registered_uids (
  uid           TEXT PRIMARY KEY,
  registered_at INTEGER NOT NULL
);

-- 월간 데일리 출석 보너스 지급 기록(2026-10-05). 한 달(month = "YYYYMM", UTC)에 기준(7/14/21/28)마다
-- 한 번만. PK가 중복 지급을 막는다. 돈이 걸린 기록이라 보관 기간 정리 대상이 아니다.
CREATE TABLE IF NOT EXISTS monthly_milestones (
  uid TEXT NOT NULL,
  month TEXT NOT NULL,
  milestone INTEGER NOT NULL,
  pix_granted INTEGER NOT NULL,
  claimed_at INTEGER NOT NULL,
  PRIMARY KEY (uid, month, milestone)
);

-- 연속 데일리 일수(2026-10-05). daily_rewards의 daily_challenge 행은 지난달까지만 남기므로
-- 행을 세서는 긴 연속 기록을 알 수 없어 따로 둔다. last_date = 마지막으로 깬 데일리 날짜(UTC).
CREATE TABLE IF NOT EXISTS daily_streaks (
  uid TEXT PRIMARY KEY,
  last_date TEXT NOT NULL,
  streak INTEGER NOT NULL
);
