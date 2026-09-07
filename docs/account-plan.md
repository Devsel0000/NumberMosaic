# 계정 시스템 계획 (Google Play Games Services)

**상태: 계획만 세운 단계. 코드는 아직 없다.**
[CHANGELOG.md](../CHANGELOG.md)의 "남은 일" A절 🔴 항목 "계정 시스템이 없다"에 대한 설계다.

## 1. 왜 필요한가

`uid`는 [SettingsManager.gd](../scripts/autoload/SettingsManager.gd)의 `_generate_uid()`가
만드는 128비트 난수이고 `user://settings.cfg`에만 있다. **기기 로컬 값이다.**

픽과 구매 기록은 이미 D1에 안전하게 있는데, **그 행에 접근할 열쇠가 로컬 파일 하나뿐**이다.
재설치하거나 폰을 바꾸면 서버 데이터는 그대로 남은 채 주인만 사라진다.
픽을 현금으로 파는 이상 이건 환불 분쟁 사유다.

즉 **문제는 "클라우드 세이브가 없다"가 아니라 "신원이 기기에 묶여 있다"**이다.
클라우드 세이브는 그다음 문제다.

## 2. 지금 데이터가 어디에 있나

| 위치 | 내용 | 재설치하면 |
|---|---|---|
| `user://settings.cfg` | uid, 닉네임, 꾸미기 선택, 저장한 스킨, 볼륨 | 소실 |
| `user://stats.cfg` | 클리어 수, 최고 기록, 연속 도전 | 소실 |
| `user://game_state.save` | 진행 중인 퍼즐 | 소실 |
| `user://ad_pacing.cfg` | 광고 카운터, 이용권 만료 캐시 | 소실(재생성됨) |
| D1 `mosaic-shop` | 픽 잔액, 소유 항목, 이용권, 결제·보상 원장 | 남지만 **접근 불가** |
| D1 `mosaic-leaderboard` | 순위 기록, 신고 | 남지만 **접근 불가** |

## 3. 원칙 — 무엇을 어디에 둘 것인가

- **돈이 걸린 것은 서버 권위를 유지한다.** 픽 잔액·소유 항목·이용권·순위는 D1에 그대로 둔다.
- ⚠️ **픽이나 소유 항목을 PGS Snapshot에 넣지 말 것.** Snapshot은 **클라이언트가 쓰고
  사용자 Drive에 사는** 데이터다. 파일 하나 고치면 무한 재화가 된다.
  이 프로젝트는 `a3e1d45`(재화/순위 조작 구멍 차단)와 "가격은 서버가 기준"
  ([CLAUDE.md](../CLAUDE.md)) 규칙으로 이미 반대 방향을 잡아뒀다.
- **위조돼도 손해가 없는 것만 Snapshot으로.** 설정·꾸미기 선택·저장한 스킨·통계·
  진행 중 퍼즐. 서버 작업이 필요 없어 싸다.
  - 단, **통계를 나중에 자랑거리(업적 등)로 쓸 생각이면** 그때 D1로 올려야 한다.
    지금은 순수 개인 기록이라 Snapshot으로 충분하다.

## 4. 서버 설계

### 4-1. 신원 검증 — 여기가 제일 중요하다

⚠️ **클라이언트가 보낸 player ID를 그대로 믿으면 안 된다.** 그러면 아무나 남의
ID를 적어 보내서 그 계정의 픽을 쓸 수 있다.

올바른 흐름:

1. 클라이언트가 PGS 플러그인의 **server-side access(auth code)** 를 요청한다.
2. 그 auth code를 서버로 보낸다.
3. 서버가 Google과 직접 교환해 **검증된 player ID**를 얻는다.
   (`oauth2.googleapis.com/token` → `games.googleapis.com/games/v1/players/me`)
4. 서버는 **자기가 얻은 player ID만** 신뢰한다.

이 교환에 쓸 클라이언트 시크릿은 `wrangler secret put`으로 넣는다
(`backend/shop/wrangler.toml`의 다른 시크릿과 같은 방식, 평문 vars 금지).

### 4-2. 계정 테이블

두 D1(shop / leaderboard)이 **별개 데이터베이스라 교차 트랜잭션이 안 된다.**
그래서 양쪽에 같은 표를 두고 **각자 독립적으로** 처리한다.

```sql
-- 어떤 기기 uid가 어떤 계정에 흡수됐는지. device_uid가 PK라 같은 기기를
-- 두 번 연결해도 두 번 처리되지 않는다(멱등성의 근거).
CREATE TABLE IF NOT EXISTS linked_devices (
  device_uid TEXT PRIMARY KEY,
  account_id TEXT NOT NULL,
  linked_at  INTEGER NOT NULL,
  outcome    TEXT NOT NULL   -- 'adopted' | 'discarded' (아래 4-3)
);

CREATE INDEX IF NOT EXISTS idx_linked_devices_account
  ON linked_devices(account_id);
```

기존 테이블의 `uid` 컬럼은 **이름도 구조도 그대로 둔다.** 연결 후에는 그 자리에
`account_id`가 들어갈 뿐이다. 스키마 변경이 없어서 배포가 안전하다.

### 4-3. 연결 정책 — 병합하지 않는다

`POST /link-account { device_uid, auth_code }`

| 상황 | 처리 |
|---|---|
| 이 `device_uid`가 이미 `linked_devices`에 있음 | **아무것도 안 함**(멱등). 기록된 `account_id`를 돌려준다 |
| 계정에 데이터가 **없음** | **입양(adopt)** — 기기 uid의 행을 전부 `account_id`로 바꾼다 |
| 계정에 데이터가 **있음** | **기기 데이터를 버린다(discard)** — 계정 것을 그대로 쓴다 |

**왜 병합하지 않나:**
- 병합은 테이블마다 규칙이 다르다(잔액은 합, 소유 항목은 합집합, 순위는 더 좋은 기록,
  일일 보상은 중복 제거…). 규칙이 하나만 틀려도 **재화가 새거나 사라진다.**
- 그리고 **어뷰징 경로가 열린다** — 기기 N대에서 무료 일일 보상을 모은 뒤 한 계정으로
  합치면 픽이 N배가 된다.
- 실제로 흔한 경우는 "쓰던 사람이 처음 로그인" 하나뿐이고, 그건 **입양**으로 완전히 해결된다.
- ⚠️ 대신 **"이미 데이터가 있는 계정에 다른 기기를 연결하면 그 기기 진행이 사라진다"**는
  걸 로그인 전에 화면에 분명히 알려야 한다. 조용히 버리면 안 된다.

입양 시 바꿔야 하는 자리(전부 `uid` 컬럼):

- shop: `pix_balances`, `owned_items`, `ad_removal`, `daily_rewards`, `ad_rewards`,
  `purchases`, `pix_spends`, `used_reward_tokens`
- leaderboard: `scores`, `used_daily_tokens`, `reports`(`reporter_uid`/`target_uid`)

`scores`에는 `UNIQUE(uid, puzzle_date, difficulty)`가 걸려 있어 입양 시 충돌할 수 있다.
**입양은 계정에 데이터가 없을 때만 하므로 충돌이 날 수 없지만**, 방어적으로
`INSERT OR IGNORE` + 남은 행 삭제 순서로 쓴다.

### 4-4. 요청 한도

`/link-account`는 재화가 걸린 쓰기라 **STRICT**(10회/60초)를 건다.

## 5. 클라이언트 흐름

1. 앱 시작 시 **자동 로그인 시도**(PGS v2는 조용히 처리된다). 실패해도 게임은 그대로 된다 —
   로그인은 **선택이지 관문이 아니다.**
2. 로그인 성공 → auth code 받아 `POST /link-account` → 돌려받은 `account_id`를
   `SettingsManager.uid` **대신** 쓴다.
   - 기존 `uid`는 `device_uid`로 이름을 바꿔 계속 보관한다(연결 이력 추적용).
3. 이후 모든 서버 호출은 `account_id`를 보낸다. 서버 코드는 **바뀔 게 없다** —
   같은 `uid` 파라미터에 값만 계정 것이 들어간다.
4. Snapshot 저장/복원은 설정 화면의 명시적 버튼으로 시작하고, 자동 저장은
   **판이 끝났을 때만** 한다(매 수마다 하면 Drive 호출이 과하다).

**로그인하지 않은 사용자는 지금과 똑같이 동작한다.** 기기 uid로 계속 쓴다.

## 6. 전제 조건

- [ ] `export_presets.cfg`의 `gradle_build/use_gradle_build`를 **`true`로** + 안드로이드
      빌드 템플릿 설치. 플러그인은 Gradle 빌드에서만 동작한다.
- [ ] **JDK 17 설치.** 지금 이 PC에는 JBR 21과 JDK 18뿐이다. Gradle 빌드는 17을 요구한다.
- [ ] Play Console에서 PGS 구성 + **서명 키 SHA-1 등록**(디버그/릴리스 각각).
- [ ] 플러그인: [godot-play-game-services](https://github.com/godot-sdk-integrations/godot-play-game-services)
      (Godot 4.x, 로그인·Snapshot 지원)
- AdMob·Play Billing도 같은 Gradle 빌드를 요구하므로 **셋을 한 번에 붙이는 게 효율적이다.**

## 7. 작업 순서

**A. 서버 (플러그인 없이도 가능 — 여기부터)**
1. `linked_devices` 표를 양쪽 `schema.sql`에 추가
2. auth code → player ID 검증 함수 (Google 토큰 교환)
3. `POST /link-account` — 멱등 처리 + 입양/폐기 분기
4. `wrangler d1 execute`로 로컬 DB에 시나리오 3종 수동 검증
   (미연결 / 빈 계정 입양 / 데이터 있는 계정 폐기)

**B. 클라이언트 (플러그인 필요)**
5. Gradle 빌드 전환 + JDK 17 + 플러그인 설치
6. 자동 로그인 + auth code 요청 → `/link-account` 호출
7. `SettingsManager`에 `device_uid` / `account_id` 분리
8. 설정 화면에 로그인 상태·수동 로그인 버튼, **폐기 경고 문구**

**C. 클라우드 세이브**
9. Snapshot 저장/복원(설정·통계·진행 중 퍼즐). 충돌 시 **더 최근 것 우선** +
   사용자에게 선택권

## 8. 미결정 / 위험

- **Snapshot 충돌 해결 규칙**을 아직 안 정했다. 두 기기에서 번갈아 플레이하면 반드시 생긴다.
- **계정 데이터가 있는 기기를 연결할 때 버린다는 정책**은 사용자에게 손해다.
  화면 문구를 어떻게 쓸지, 되돌릴 방법을 줄지 정해야 한다.
- **PGS를 지원하지 않는 기기/지역**이 있다. 로그인을 관문으로 만들지 않기로 한 이유다.
- 계정 삭제 요청(GDPR/Play 정책) 처리 경로가 없다. `linked_devices`까지 같이 지워야 한다.
