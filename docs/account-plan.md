# 계정 시스템 계획 (Google Play Games Services)

**상태(2026-09-12): A단계(서버)와 B단계 6~8번(클라이언트 로그인·신원 분리·설정 화면)은
구현됐다. B단계 9번 — 충돌 선택 화면 — 이 남아서, 이미 데이터가 있는 계정으로 로그인하면
`CONFLICT` 상태로 멈춘다. C단계(클라우드 세이브)는 계획뿐이다. 실기에서 실제로 로그인·연결을
해본 적은 아직 없다.**

[CHANGELOG.md](../CHANGELOG.md)의 "남은 일" A절 항목 "계정 시스템"에 대한 설계다.
구현하며 설계와 달라진 점은 8절 각 단계 밑에, 변경 경위는 [CHANGELOG.md](../CHANGELOG.md),
서버 동작은 [backend/shop/README.md](../backend/shop/README.md)의 "계정 연결" 절 참고.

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

### 4-3. 연결 정책 — 병합하지 않고, 충돌하면 **사용자가 고른다**

`POST /link-account { device_uid, auth_code, choice? }`

| 상황 | 처리 |
|---|---|
| 이 `device_uid`가 이미 `linked_devices`에 있음 | **아무것도 안 함**(멱등). 기록된 `account_id`를 돌려준다 |
| 계정에 데이터가 **없음** | **입양(adopt)** — 기기 uid의 행을 전부 `account_id`로 바꾼다 |
| 계정에 데이터가 **있음** | **서버가 양쪽 요약을 돌려주고 멈춘다.** 사용자가 고르기 전에는 아무것도 바꾸지 않는다 |

**왜 병합하지 않나:**
- 병합은 테이블마다 규칙이 다르다(잔액은 합, 소유 항목은 합집합, 순위는 더 좋은 기록,
  일일 보상은 중복 제거…). 규칙이 하나만 틀려도 **재화가 새거나 사라진다.**
- 그리고 **어뷰징 경로가 열린다** — 기기 N대에서 무료 일일 보상을 모은 뒤 한 계정으로
  합치면 픽이 N배가 된다.

#### 충돌 시 사용자에게 무엇을 보여주나

`choice` 없이 호출하면 서버는 **`conflict`와 양쪽 요약만** 돌려주고 **아무것도 쓰지 않는다.**

```json
{ "status": "conflict",
  "device":  { "pix": 320, "owned_items": 4, "clears": 51, "best_seconds": 214 },
  "account": { "pix":  80, "owned_items": 1, "clears":  7, "best_seconds": 402 } }
```

화면은 **두 쪽을 나란히** 보여주고 사용자가 고른다. 숫자를 보여주지 않고 묻는 건
"둘 중 뭘 버릴래?"를 눈 감고 시키는 것과 같다.

#### ⚠️ 어느 쪽을 골라도 **아무것도 지우지 않는다**

이게 이 설계에서 가장 중요한 안전장치다. "버린다"는 건 **삭제가 아니라 가리키지
않는 것**이다. 진 쪽의 행은 원래 uid 아래 **그대로 남는다.**

| 사용자 선택 | 서버가 하는 일 | 되돌릴 수 있나 |
|---|---|---|
| **계정 데이터로 계속** | `linked_devices`에 연결만 기록. 기기 행은 **건드리지 않는다** | 로그아웃하면 기기 데이터가 그대로 다시 보인다 |
| **로그인하지 않고 이 기기로 계속** | 아무것도 안 함 | 언제든 다시 로그인할 수 있다 |

- **"기기 데이터로 계정을 덮어쓰기"는 넣지 않는다.** 계정 쪽에 실제 결제로 산 것이
  있으면 **돈을 지우는 조작**이 되기 때문이다. 되돌릴 수 없는 파괴적 선택은
  사용자에게 물어서도 안 된다.
- 선택은 기록해두고 매번 다시 묻지 않되, **설정 화면에서 언제든 바꿀 수 있게** 한다.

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

## 6. 구글 쪽으로 넘겨서 비용을 줄일 수 있나

결론부터: **줄일 비용이 사실상 없다. 지금 무료 한도 안에 한참 못 미친다.**

### 지금 비용

Cloudflare 무료 플랜은 **Workers 요청 10만/일, D1 읽기 500만행/일·쓰기 10만행/일**
([backend/leaderboard/README.md](../backend/leaderboard/README.md)에도 적혀 있다).

캐시를 넣은 뒤 한 사용자의 하루 요청은 대략:

| 행동 | 요청 |
|---|---|
| 앱 실행(잔액) | 1 (10분 캐시라 세션당 1회) |
| 데일리 1판 | 4 (`/daily` + 토큰 + 제출 + 보상) |
| 일반 게임 1판 | 2 (토큰 + 보상) |
| 리더보드 열람 | 1~2 (날짜 캐시로 탭 전환은 0) |

하루 3세션이면 **25~35 요청** 정도다. 10만 ÷ 30 ≈ **일일 활성 사용자 3,300명**까지
무료다. 인디 게임이 그 선을 넘으면 이미 성공한 것이고, 그때는 유료로 넘어갈 여력도 생긴다.

### 그래도 넘길 만한 것 / 넘기면 안 되는 것

- ✅ **Saved Games (Snapshots)** — 설정·통계·진행 중 퍼즐. 구글이 사용자 Drive에
  무료로 보관한다. **이건 이미 이 계획에 들어 있다**(3절). 우리 서버에 올릴 생각이
  없던 데이터라 순수 이득이다.
- ✅ **업적(Achievements)** — 무료. 다만 비용 절감이 아니라 **없던 기능을 새로 만드는 것**이다.
- ❌ **PGS 리더보드로 교체 — 권하지 않는다.** 두 가지 이유가 있다:
  - **구조가 안 맞는다.** 이 게임은 **UTC 날짜별 판**을 최근 7일까지 넘겨보는 구조인데,
    PGS 리더보드는 Play Console에 미리 만들어두는 고정 목록이고 기간도
    일/주/전체로 정해져 있다. 날짜마다 리더보드를 만들 수 없다.
  - **조작 방지를 통째로 버리게 된다.** 지금은 서버가 발급한 1회용 토큰
    (`used_daily_tokens`)과 서버 발급 시드로 재제출·시간 위조를 막고 있다
    (`a3e1d45`, `dcee7c1`). PGS 리더보드는 클라이언트가 점수를 올리는 구조라
    이 방어가 사라진다.
  - 다만 **부수 효과 하나는 아깝다** — PGS를 쓰면 이름이 Play Games 표시 이름이라
    **닉네임 검수를 구글이 대신한다.** 2026-09-11에 자체 검수 경로(`nickname_locks` +
    수동 조치)를 만들어 당장 막힌 곳은 없지만, 신고가 올 때마다 사람이 봐야 하는 건
    그대로다. 리더보드는 그대로 두되 **표시 이름만 PGS 것을 쓰는 절충**은 여전히
    검토할 만하다(대신 사용자가 게임 안에서 이름을 못 바꾸게 된다).
- ❌ **픽·소유 항목·이용권** — 구글이 이런 걸 대신 들어주는 무료 서비스는 없다.
  Snapshot에 넣으면 위조된다(3절). D1에 남는다.

## 7. 전제 조건

- [x] `export_presets.cfg`의 `gradle_build/use_gradle_build`를 **`true`로** + 안드로이드
      빌드 템플릿 설치(`android/`). 플러그인은 Gradle 빌드에서만 동작한다. 2026-09-08 완료.
- [x] ~~**JDK 17 설치.**~~ **필요 없었다.** Android Studio가 번들한 **JBR 21**로 Gradle
      빌드가 그대로 됐다(2026-09-08, `android_debug.apk` 생성 확인). 에디터 설정의
      `export/android/java_sdk_path`가 `C:/Program Files/Android/Android Studio/jbr`을
      가리키고 있어서다. **JDK 18은 LTS가 아니라 AGP가 안 받으니 그쪽으로 바꾸지 말 것.**
- [x] Play Console에서 PGS 구성 + **서명 키 SHA-1 등록**(디버그/릴리스 각각).
      2026-09-07 완료 — 등록된 내용은 아래 7-1절.
- [x] 플러그인: [godot-play-game-services](https://github.com/godot-sdk-integrations/godot-play-game-services)
      (Godot 4.x, 로그인·Snapshot 지원). **v3.4.0** 설치 완료(2026-09-08).
      게임 ID는 내보내기 옵션 `godot_play_game_services/game_id`에 넣는다 —
      플러그인이 그 값으로 `strings.xml`을 자동 생성하므로 손으로 만들지 말 것.
- AdMob·Play Billing도 같은 Gradle 빌드를 요구하므로 **셋을 한 번에 붙이는 게 효율적이다.**

### 7-1. Play Console PGS 구성 — 무엇이 어떻게 등록돼 있나 (2026-09-07 완료)

다음에 열었을 때 "이 값 어디서 나왔지"를 다시 파헤치지 않도록 남긴다.

| 항목 | 값 |
|---|---|
| PGS 프로젝트 | `daily-mosaic` (프로젝트 ID `797135415063`) |
| 패키지명 | `com.devsel.dailymosaic` |
| 상태 | **임시**(게시 안 함). 테스터로 등록된 계정만 로그인된다 — 개발 중엔 이게 맞다 |

**⚠️ Android 자격증명이 두 개인 이유.** GCP의 Android OAuth 클라이언트는
**패키지명 1개 + SHA-1 1개**만 갖는다. 그래서 서명 인증서가 둘이면 클라이언트도
둘이어야 한다. 하나로 합치려 하지 말 것:

| 용도 | SHA-1 출처 | 신규 설치에 사용 |
|---|---|---|
| 출시본 | Play Console이 채워준 값 | ✅ 체크 |
| **로컬 디버그 빌드** | 아래 Godot 디버그 키스토어 | ❌ 체크 안 함 |

**⚠️ Godot은 Android Studio의 디버그 키스토어를 쓰지 않는다.** 에디터 설정이
자기 것을 가리킨다:

```
export/android/debug_keystore = C:/Users/kts64/AppData/Roaming/Godot/keystores/debug.keystore
export/android/debug_keystore_pass = android
```

그래서 `~/.android/debug.keystore`의 지문을 등록하면 **디버그 빌드로 로그인이
안 된다.** 실제로 쓰이는 값은 이쪽이다:

```
SHA-1  77:68:56:45:B9:3C:47:81:C7:DF:A0:9C:A2:D2:E6:58:89:B7:E4:0A
       (소유자 CN=Godot, O=Stichting Godot — Godot이 만든 키가 맞다는 표시)
```

다시 뽑으려면:

```
keytool -list -v -keystore "%APPDATA%\Godot\keystores\debug.keystore" \
        -alias androiddebugkey -storepass android
```

⚠️ **이 키스토어 파일을 지우면 Godot이 새로 만들고 SHA-1이 바뀐다.** 그러면 PGS에
지문을 다시 등록해야 로그인이 된다. 백업해두는 게 좋다.

**테스터 목록이 두 군데다.** 둘 다 본인 계정이 들어가야 한다. 하나만 넣으면
로그인이 에러 메시지 없이 실패해서 원인 찾기가 고약하다:

- Play Console → PGS → **테스터**
- GCP → OAuth 동의 화면 → **테스트 사용자** (동의 화면이 "테스트 중" 상태인 동안)

**시크릿은 게임 서버(웹 애플리케이션) 클라이언트 값이다.** Android 클라이언트에는
시크릿이 아예 없어서 auth code 교환을 못 한다. 양쪽 워커에 각각 넣었다(총 4번) —
D1이 별개라 워커도 각자 시크릿을 갖는다.

**출시 전에 할 것:** OAuth 동의 화면이 "테스트 중"이면 테스트 사용자 100명 제한이
걸린다. 프로덕션으로 게시해야 일반 사용자가 로그인할 수 있다. PGS 프로젝트도
"게시"해야 한다.

## 8. 작업 순서

**A. 서버 (플러그인 없이도 가능 — 여기부터)** — ✅ 완료
1. ✅ `linked_devices` 표를 양쪽 `schema.sql`에 추가
2. ✅ auth code → player ID 검증 함수 (Google 토큰 교환).
   ⚠️ **토큰 교환 경로는 아직 실행해본 적이 없다** — PGS 구성이 없어 실제 auth code를
   만들 수 없다. B단계에서 실기로 재검증할 것.
3. ✅ `POST /link-account` — 멱등 처리 + 입양 / **충돌 시 양쪽 요약 반환(쓰기 없음)**
4. ✅ `wrangler d1 execute`로 로컬 DB에 시나리오 검증
   (미연결 / 빈 계정 입양 / 데이터 있는 계정 충돌 / choice 확정 / scores UNIQUE 충돌 방어)

구현하면서 이 문서와 달라진 점 셋:
- 입양에 "INSERT OR IGNORE + 남은 행 삭제" 대신 **`UPDATE OR IGNORE` + 남은 행 보존**을
  썼다. 그 '삭제'는 4-3절의 "아무것도 지우지 않는다"와 어긋난다. 못 옮긴 행은 기기 uid
  아래 그대로 두고 개수를 `leftover_device_rows`로 응답에 싣는다.
- 충돌 요약은 **워커마다 자기 것만** 돌려준다(shop: `pix`/`owned_items`,
  leaderboard: `clears`/`best_seconds`). 4-3절 예시처럼 넷을 한 응답에 담으려면
  교차 DB 조회가 필요한데 그게 안 되는 게 4-2절의 전제다. **화면에서 합친다.**
- auth code는 1회용이라 **워커마다 새 코드가 필요하다**(5절 2번 흐름에 반영할 것).

**B. 클라이언트 (플러그인 필요)** — 9번만 남음
5. ✅ Gradle 빌드 전환 + 플러그인 설치 (JDK 17은 필요 없었다 — 7절 참고)
6. ✅ 자동 로그인 + auth code 요청 → `/link-account` 호출 (`AccountManager.gd`)
7. ✅ `SettingsManager`에 `device_uid` / `account_id` 분리 —
   `uid`를 계산 속성으로 남겨서 서버를 부르는 20여 군데를 한 줄도 안 고쳤다.
8. ✅ 설정 화면에 로그인 상태·수동 로그인 버튼
9. ⬜ **충돌 선택 화면** — 양쪽 요약을 나란히 보여주고 고르게 한다(4-3절).
   양쪽 워커가 **자기 것만** 돌려주므로 합치는 건 화면 몫이다.
   ⚠️ 실패하면 `SIGNED_OUT`이 아니라 **`CONFLICT`로 되돌려야** 고르던 화면이 안 사라진다.

⚠️ **A단계 2번의 토큰 교환은 아직도 실행해본 적이 없다.** 클라이언트가 붙었어도
실기에서 로그인해본 적이 없어서다 — 첫 실기 로그인 때 반드시 확인할 것.

**C. 클라우드 세이브**
9. Snapshot 저장/복원(설정·통계·진행 중 퍼즐). 충돌 시 **더 최근 것 우선** +
   사용자에게 선택권

## 9. 미결정 / 위험

- **Snapshot 충돌 해결 규칙**을 아직 안 정했다. 두 기기에서 번갈아 플레이하면 반드시 생긴다.
- 충돌 화면에 **무엇을 얼마나 보여줄지** — 픽·소유 항목 수·클리어 수·최고 기록까지는
  정했지만, 그것만으로 사용자가 판단할 수 있는지는 실제로 만들어봐야 안다.
- **PGS 표시 이름만 빌려 쓰는 절충**(6절)을 할지. 하면 닉네임 검수 부담이 사라지지만
  사용자가 리더보드에 뜨는 이름을 게임 안에서 못 바꾸게 된다.
- **PGS를 지원하지 않는 기기/지역**이 있다. 로그인을 관문으로 만들지 않기로 한 이유다.
- 계정 삭제 요청(GDPR/Play 정책) 처리 경로가 없다. `linked_devices`까지 같이 지워야 한다.
- **연결 해제(로그아웃 후 다른 계정으로 재연결) 경로가 없다.** 지금은 이미 연결된 기기에
  다른 구글 계정으로 로그인하면 `409 device_linked_to_other_account`로 막는다 —
  기록된 account_id를 그냥 돌려주면 남의 폰에 자기 계정으로 로그인해 그 사람 픽을
  쓸 수 있어서 막아둔 것이다. 푸는 방법(해제 API? 기기 uid 재발급?)은 아직 안 정했다.
