# 변경 이력 + 남은 일 (CHANGELOG)

이 프로젝트가 **어떻게 바뀌어 왔고 무엇이 남았는지**를 모아둔 파일입니다.
"지금 무엇이 동작하는가"(현재 상태)는 [README.md](./README.md)가 갖습니다.

이 파일은 세 부분입니다:

| 절 | 내용 |
|---|---|
| **남은 일** (바로 아래) | 앞으로 할 일. 심각도순 A~G. **이어받을 때 여기부터.** |
| **미출시** | 아직 커밋 안 했거나 커밋 후 정리 전인 변경 |
| **출시 이력** | 커밋별 변경 내용 (날짜·해시 + 주요 커밋의 상세 절) |

새 작업을 할 때마다 **미출시** 절에 항목을 추가하고, 커밋한 뒤에는 날짜와
커밋 해시를 붙여 **출시 이력**으로 내립니다. 이 규칙은 [CLAUDE.md](./CLAUDE.md)에도
적어뒀습니다.

⚠️ **할 일은 "남은 일" 절 한 곳에만 적습니다.** 예전에 README에도 같은 목록이 있다가
양쪽이 서로 어긋난 채로 남았습니다(이미 끝난 항목이 계속 "보류"로 적혀 있는 식).

기록 원칙:

- **파일 단위로 적는다.** 어떤 파일의 무엇이 바뀌었는지 바로 찾을 수 있어야 합니다.
- **왜 바꿨는지를 같이 적는다.** 특히 버그 수정은 "무엇이 잘못돼 있었는지"를 남깁니다.
- **되돌리면 안 되는 결정은 명시한다.** 나중에 "이거 왜 이렇게 돼 있지?" 하고
  원상복구하는 일을 막기 위함입니다.

---

## 남은 일 (지금 해야 하는 것)

다른 컴퓨터에서 이어받을 때는 여기부터 보면 됩니다.
**A → B → C 순서로 보는 걸 권합니다.** A를 건너뛰고 출시하면 돈과 사용자 데이터가
실제로 사라집니다.

`[확인 2026-09-07]`이 붙은 항목은 그날 코드를 다시 읽어 **아직 사실임을 검증**한 것입니다.

---

### 현황 스냅샷 (2026-10-20)

**코드는 출시 가능한 상태다. 남은 건 소유자가 콘솔·실기에서 해야 하는 일과 서버 재배포다.**
마지막 점검(2026-10-19, 커밋 `785a8b3`): `tools/godot-check.sh`·`tools/backend-check.sh` 전부 통과.
작업 브랜치는 `ui-redesign-and-customization`(원격과 같음). `master`보다 앞서 있다 — PR로 합칠 것.

| 영역 | 상태 |
|---|---|
| 퍼즐 생성·풀이·저장·도전 모드·힌트·통계 | ✅ 동작, 데스크톱 헤드리스 검증 |
| 데일리 탭(달력·연속 데일리·월간 보너스 50/50/100/200) | 🟡 코드 완료. **shop 서버 재배포 전엔 "—"로 나온다** |
| 서버(상점·리더보드) | 🟡 배포돼 있지만 **2026-10-05 이후 변경이 미배포**(아래 "지금 할 일" ①) |
| 결제(Play Billing) | 🟡 코드 완료, 가격 1,000/3,000/5,000/10,000원·광고 제거 90일. **사업자등록번호 대기** → 결제 프로필·상품 미등록 |
| 광고(AdMob) | 🟡 코드 완료, 테스트 기기 등록(버전 2~), 내용 등급 상한 T(버전 3). "Test Ad" 표시 미확인 |
| Play 업로드 | 🟡 내부 테스트에 버전 2까지 올라감. **버전 3 AAB는 만들어져 있고 아직 안 올림** |
| 구글 로그인·계정 충돌 / 알림 | 🟡 코드 완료. 실기에서 플러그인 초기화만 확인(2026-10-06), 동작은 미확인 |
| 테마 | ✅ 사진 테마 11종(전부 1000픽), 앱 아이콘 교체. 실기 화면 미확인 |
| 개인정보처리방침 | 🔴 초안만 있음 — URL 없음(스토어 등록 필수) |
| 스토어 자산(피처 그래픽·스크린샷·설명) | 🔴 없음(아이콘은 `assets/icon/store_512.png`) |

**지금 할 일(순서대로):**
① 서버 재배포 — `cd backend/shop && npm run db:init && npm run deploy`, `cd backend/leaderboard && npm run deploy`
(데일리 탭·월간 보너스·테마 7종 가격·광고 제거 90일·서비스 계정 키 파싱·동시 구매 처리·순위 limit 제한이 전부 여기 걸려 있다)
② AdMob 콘솔 광고 콘텐츠 등급 T → ③ 버전 3 AAB 업로드 → 폰에서 광고 "Test Ad" 확인
④ 사업자등록번호 → 결제 프로필 → 상품 5개 등록 → 테스트 계정으로 결제 확인
⑤ 개인정보처리방침 게시 → ⑥ 스토어 자산. 키스토어 폴더(`C:/Users/Devsel/keystores/`) 백업도 아직이다.

### A. 출시 차단 — 고치기 전엔 스토어에 올리면 안 되는 것

`[2026-09-11]` 코드로 할 수 있는 건 전부 끝났다. 남은 건 전부 사람이 콘솔·문서에서
해야 하는 일이다.

- [x] ~~구매 확인(acknowledge)/소비(consume)가 코드에 없다~~ → 2026-09-08
      `IAPManager`가 서버 검증 성공 뒤 `consume_purchase()`(확인 겸함). 실결제 미검증.
- [x] ~~계정 시스템 — 충돌 선택 화면이 없다~~ → 2026-09-14 설정 화면에 충돌 카드 추가
      (양쪽 요약 표 + "구글 계정 기록으로 계속"(확인 한 번 더) / "이 기기 기록으로 계속").
      "이 기기로 계속"은 기억해서 다음 실행의 자동 로그인이 다시 묻지 않는다. 연결 흐름은
      이걸로 다 갖춰졌지만 **실기 로그인은 아직 한 번도 안 해봤다.**
- [x] ~~설정 화면에 법적 필수 항목이 없다~~ → 2026-09-11 오픈소스 라이선스 화면 추가,
      개인정보처리방침 줄 추가. **단 방침은 초안([docs/privacy-policy.md](./docs/privacy-policy.md))만
      있다** — 채워서 웹에 올리고 `settings.gd`의 `PRIVACY_POLICY_URL`에 넣어야 끝난다.
- [ ] 🔴 **개인정보처리방침 게시.** 위 초안의 `[대괄호]`·"확인 필요"를 채우고 공개 URL로
      올린 뒤 `PRIVACY_POLICY_URL`과 Play Console 두 곳에 넣는다. 그 전까지 설정 화면은
      "준비 중"이다.
- [x] ~~KOTRA 손글씨체(`handwriting.ttf`) 이용 조건 확인~~ → 2026-09-12 **상업적 사용
      가능 확인됨**(소유자 확인). 저작권 표시는 앱 고지에 유지한다.
- [x] ~~닉네임 신고를 처리할 경로가 없다~~ → 2026-09-11 `nickname_locks` + 검수 절차
      (`backend/leaderboard/README.md`). **2026-09-12 배포 완료.** 여전히 수동 검수다 —
      PGS 표시 이름을 빌려 쓰면 검수 자체가 없어진다(account-plan 6절).
- [x] ~~릴리스 키스토어 생성~~ → 2026-09-08 (`C:\Users\kts64\keystores\`, 비밀번호는
      환경 변수). 키스토어 파일은 **다른 곳에 백업**해 둘 것 — 잃어버리면 같은 앱으로
      업데이트를 못 올린다(Play 앱 서명을 쓰면 업로드 키 재설정은 가능).
- [ ] 🔴 **shop 서버 재배포** — 데일리 탭(달력·월간 보너스, 2026-10-05)용 새 표·경로.
      `cd backend/shop && npm run db:init && npm run deploy`. (일반 모드 10픽 통일·보너스 50/50/100/200·테마 1000픽·`daily_streaks`도 이때 반영.)
- [ ] **스토어 등록 자산** — 피처 그래픽, 스크린샷, 스토어 설명이 없다.
      (아이콘은 2026-10-05 `tools/make_icon.py`로 생성 — `assets/icon/store_512.png`를 콘솔에 올리면 된다.
      디자이너 아이콘으로 바꿀지는 소유자 판단.)
- [ ] **AdMob UMP 동의 화면(GDPR)** — EEA 사용자에게 필요. 코드 작업이지만 AdMob
      콘솔의 "개인정보 보호 및 메시지"에서 메시지를 먼저 만들어야 한다.
      `[2026-09-14]` **한국 먼저 출시로 결정 → EEA 배포(글로벌 출시) 때로 미룸.**

### B. 확인된 버그 — 재현 조건까지 아는 것

`[2026-09-11]` 아래 5건은 고쳤고 Godot 헤드리스로 실행 확인했다(상세는 위 2026-09-11 항목).

- [x] ~~퍼즐 생성 200회 실패 시 단서가 전부 보이는 판~~ → `null` 반환 + 일반 판 재시드 /
      데일리는 실패 화면.
- [x] ~~옛 세이브 크래시(`memo_colors` 없음)~~ → `from_dict()`가 빈 메모 격자로 복구
      (세이브를 버리는 대신).
- [x] ~~서버 닉네임 최대 길이 20~~ → 12. 2026-09-12 배포 완료. 이미 들어간 긴 닉네임은 남는다.
- [x] ~~생성 중 새 게임 시 메인 스레드 멈춤~~ → 이전 스레드를 기다리지 않고 나중에 거둔다.
- [x] ~~`_refetch_token_for()` 연결 누수~~ → 그리고 그 밑에 있던 **무한 대기**(람다 값
      캡처)까지 같이 고쳤다.
- [x] ~~낱개 "테라코타" 채우기색은 여전히 클루 글자 대비 **3.49**(기준 4.5 미달)~~ →
      2026-09-14 소유자 결정으로 `#CC6B49` → `#B05537`(대비 **4.78**). id는 그대로.
- [x] ~~🔴 **서버 재배포 — 인증이 붙은 서버를 올리기 전엔 새 앱이 온라인 기능을 못 쓴다.**~~
      → 2026-09-15 소유자 배포 완료. 실서버에서 키 없는 `/balance`·`/stats`가 `401`인 것 확인
      (쓰기 요청은 보내지 않았다). **실제 앱으로 등록 → 잔액·순위 흐름은 아직 미확인.**
- [x] ~~**Godot 4.7.2 템플릿 설치**~~ → 2026-09-15 내보내기 템플릿 4.7.2(소유자),
      AdMob `android-template-v4.7.2.zip`(poingstudios v5.0.0), 안드로이드 빌드 템플릿
      (`android/.build_version` = `4.7.2.stable`) 전부 설치.
      ⚠️ 빌드 템플릿은 `android/build`가 이미 있으면 **덮어쓰지 않고 조용히 넘어간다** —
      처음 설치 시도 때 그대로 4.6.1로 남았다. 엔진을 올릴 땐 `android/build`를 지우고 설치할 것.

### C. 실기에서만 확인 가능 — 데스크톱에서는 검증 불가

Gradle 빌드 전환까지 끝나서 `dailymosaic.apk`가 실제로 나오는 상태다(2026-09-08).
아래는 전부 "뽑아서 만져봐야 아는 것"이고, **화면 9개 중 라이선스 화면은 아예 실기에서
본 적이 없다**(2026-09-11 추가).

- [x] ~~JDK 17 + Android SDK 경로 지정~~ → 2026-09-08 JDK 17은 불필요(Android Studio 번들 JBR 21로 빌드됨)
- [ ] APK 뽑아서 실기 확인 — **뒤로가기 9화면 / 노치 안전영역 / 진동 / 터치 타깃 체감**.
      노치는 실기가 없으면 Android Studio 에뮬레이터의 Display cutout 설정으로 재현된다.
- [ ] **라이선스 화면이 APK에서도 내용을 읽는지**(설정 → 오픈소스 라이선스).
      `.txt`는 리소스가 아니라서 `export_presets.cfg`의 `include_filter="assets/legal/*"`가
      있어야 들어간다. 비어 있으면 화면에 "고지 파일을 읽지 못했습니다"가 뜬다.
- [ ] **배경음악 2곡이 실제로 임포트·재생되는지** — `nocturne.mp3` / `moonlight.mp3`의
      `.import` 파일은 Godot의 해시 규칙(소스 경로 md5)대로 **손으로 만든 것**이라
      에디터로 실제 임포트해본 적이 없다. 꾸미기 화면에서 두 곡 전환도 같이 확인.
- [ ] 화면 **아래쪽** 안전영역(제스처 바)은 아직 안 봤다. 위쪽 노치만 처리했다.
- [ ] **터치 타깃 44dp — 권장치 48dp보다 4dp 모자란다.** 기준 해상도를 384로 낮춘 뒤(1px=1dp)
      `UIKit.MIN_TOUCH`가 44dp다(예전 이 항목의 "29dp"·"360 폭으로 낮추기"는 이미 해결된
      옛 서술이라 고쳤다). 48로 올리면 게임 화면 툴바·힌트 줄이 세로로 넘칠 수 있으니 **실기
      레이아웃을 보고** 올릴 것(`game.gd`에 44 고정값이 따로 있다).

- [ ] **핀치 줌·팬 제스처가 실제 터치에서 자연스러운지.** 구현은 돼 있지만 마우스로만
      확인했다. (튜토리얼 안내는 2026-09-11에 붙였다.)
- [ ] **커스텀 폰트(세리프/필기체)를 골랐을 때 전체 화면 가독성.**
- [ ] **폰트 서브셋의 실기 로딩 속도** — `sans` 2.5MB / `serif` 8.4MB로 작지 않다.

### D. 외부 계정이 있어야 진행되는 것 (광고·결제)

`[2026-09-11]` 플러그인 연동(코드)은 전부 끝났다. 남은 건 콘솔 작업과 실기 확인이다.

- [ ] **결제 프로필**(Play Console → 설정) — 심사에 며칠~몇 주. 이게 없으면 상품을 못 판다.
- [x] ~~🔴 `[2026-10-06]` **Play 업로드 키 재설정 요청 중**~~ → 같은 날 해결: 앱 서명 화면에서 "Google이 앱 서명 키 관리(권장)"를
      고른 뒤 버전 2가 지금 키(`12:E1…`)로 그대로 통과했다. 재설정 요청은 하지 않았다. 아래는 당시 기록.
      — 버전 2 업로드가 "잘못된 키로 서명됨"으로 거절됐다.
      Play에 등록된 업로드 키는 SHA1 `33:CA:3B:29:5D:52:31:6F:80:64:65:46:E5:4D:E5:34:47:F1:0B:FC` — 9월에 다른 PC에서
      시도하다 만 업로드의 키(`C:/Users/kts64/keystores/`, 이 PC에 없음)로 보인다. 지금 키는 SHA1 `12:E1:6E:BE:…:7D:16:A5:D7`.
      소유자가 Play Console → 앱 무결성 → 앱 서명 → "업로드 키 재설정 요청"에
      `C:/Users/Devsel/keystores/upload_certificate.pem`(지금 키의 공개 인증서)을 올린다. **승인 전엔 AAB를 올릴 수 없다.**
      승인 뒤 `dailymosaic.aab`(버전 2, 이미 빌드됨)를 그대로 올리면 된다. 예전 키를 찾으면 재설정 없이 그 키로 서명해도 된다.
- [ ] `[2026-10-06]` **사업자등록번호 발급 대기 중** — 결제 쪽 진행 중 요구됨(소유자). 받을 때까지 유료 결제 테스트는 멈춤.
      광고·로그인·화면 등 결제가 아닌 실기 확인은 버전 2(테스트 기기 등록됨)로 계속할 수 있다.
- [ ] **Play Console 상품 5개 등록** — `backend/shop/README.md`의 "Play Console 결제
      상품" 절에 ID·가격·주의사항 정리해뒀다. 전부 **관리형 상품(소모성)**이고
      **구독이 아니다**(`ad_removal_30d`도 소모성).
- [ ] **릴리스 서명 AAB를 내부 테스트 트랙에 업로드** + **라이선스 테스트 계정 등록**.
      AAB는 2026-10-06부터 `bash tools/export-aab.sh`로 만든다(업로드 키는 아래 미출시 항목).
      `[2026-10-06]` 첫 업로드 완료(내부 테스트). 경고 2개 — 가독화 파일 없음 / 네이티브 디버그 기호 없음 — 는 무시.
- [ ] **실기 확인이 끝난 뒤** 앱 크기 줄이기 검토 — 지금 다운로드 ~73MB / Play 표시 ~130MB(2026-10-06 미출시 항목의 표).
      배경음악 비트레이트·세리프 폰트 서브셋이 먼저, 그다음 아래 R8.
- [ ] **실기 확인이 끝난 뒤** R8(코드 축소·난독화) 검토 — Play가 "DEX 최적화 낮음, 난독화 8%"로 권고. DEX 20.8MB가
      대부분 광고·결제 SDK다. Godot이 플러그인 Java 메서드를 이름으로 부르므로 플러그인별 keep 규칙 없이 켜면
      결제·광고·로그인이 조용히 깨진다 — 켜면 그 셋을 다시 실기 확인할 것. 출시 전엔 `android/build/build.gradle`의
      `debugSymbolLevel 'NONE'`도 `'SYMBOL_TABLE'`로 바꿔 크래시 분석이 되게 할 것.
      결제창은 트랙에 올린 빌드에서만 뜬다(로컬 디버그 APK로는 안 뜬다).
- [x] ~~Play Billing 플러그인 설치 + `IAPManager.gd` 스텁 교체~~ → 2026-09-08
- [x] ~~AdMob 플러그인 설치 + 광고 단위 생성~~ → 2026-09-08
- [x] ~~⚠️ **`AdManager.TEST_DEVICE_IDS`에 개발 기기 등록**~~ → 2026-10-06 소유자 폰 등록(버전 2). — 비어 있다. 이대로 자기 광고를
      보거나 누르면 무효 트래픽으로 AdMob 계정이 정지될 수 있다. 앱을 한 번 실행하면
      logcat에 기기 ID가 찍힌다.
- [ ] `handleAdmobSsv`의 서명 검증은 **실제 광고에서 온 콜백으로는 아직 안 봤다**(콘솔의
      SSV 테스트로만 확인). 첫 실기 광고 뒤 픽이 실제로 들어오는지 확인.
- [x] ~~`use_gradle_build` true + 빌드 템플릿~~ → 2026-09-08
- [ ] 광고 붙인 뒤 **광고 제거 이용권이 실제로 전면광고를 막는지** 실기 확인.

### E. 미완성 기능 — "되는 척"하고 있지는 않은 것들

- [x] ~~**알림이 실제로 발송되지 않는다.**~~ → 2026-09-14 NotificationScheduler 플러그인
      v6.0으로 매일 09:00 기기 예약 알림. **실기 미검증**(권한 요청·발송·아이콘).
      아래는 당시 기록. 설정의 "알림 받기"는 값만 저장한다 — 푸시
      인프라와 안드로이드 13+ `POST_NOTIFICATIONS` 권한 요청이 붙어야 동작한다.
      (화면 문구가 "준비 중"이라고 밝히고 있으므로 거짓말은 아니다.)
      `[2026-09-14]` 푸시 서버 없이 기기 자체 예약 알림으로도 되지만, Godot에 내장 API가
      없어 **안드로이드 알림 플러그인을 새로 골라 붙여야 한다** — 결정 필요.
- [x] ~~🔴 **나뭇잎 테마를 800픽에 팔고 있는데 이미지가 없다**(2026-10-01 점검).~~ → 2026-10-05
      Unsplash 사진을 구워 `bg_leaf`에 연결(아래 미출시 항목). 실기 화면은 미확인. 출시 전에 ⓐ 이미지를
      넣거나 ⓑ 이미지가 들어올 때까지 목록에서 뺄 것 — 지금 상태로 두면 "되는 척"이다.
      **id `theme_leaf`와 서버 가격은 바꾸지 말 것.** 아래는 당시 기록:
      **나뭇잎 테마 이미지가 없다** — `assets/themes/leaf.jpg`(1080×1920)와
      `thumb/leaf.jpg`(160×160)를 넣고 `bg_leaf`에 `texture`/`thumb` 두 필드만 추가하면
      바로 동작한다. **지금은 800픽을 받고 평면 색만 준다.**
      `[2026-09-14]` 규격은 [docs/asset-specs.md](./docs/asset-specs.md) 1절 — **밝은 사진
      (휘도 0.33 이상)**이어야 한다. 원본을 받으면 크롭·밝기 대역·검증은 코드 쪽에서.
- [ ] **효과음 3종이 임시 합성음이다.** `assets/sounds/sfx/*.wav`는 파이썬 `wave`
      모듈로 만든 단순 톤이다. 파일 이름만 유지하면 교체만 하면 된다.
      `[2026-09-14]` 규격은 [docs/asset-specs.md](./docs/asset-specs.md) 5절.
- [x] ~~핀치 줌이 있는데 아무도 모른다~~ → 2026-09-11 튜토리얼 5번째 장.

### F. 품질·기술 부채 — 급하지 않지만 쌓이는 것

- [~] **테스트** — `tools/godot-check.sh`(전 스크립트 컴파일 + 퍼즐 생성 결정성·풀림 보장 +
      옛 세이브 복구 + 생성 스레드, 2026-09-11) + `PuzzleSolver` 손으로 만든 판 6건·크기별
      생성 시간 + `tools/backend-check.sh`(워커 문법 + 정리 cron)(둘 다 2026-09-14).
      남은 것: CI에 붙이기 — 비공개 저장소라 GitHub Actions가 분 단위로 과금된다(월 무료분
      있음). `[2026-09-14]` **소유자 결정: 일단 보류.**
- [x] ~~D1 테이블 정리 작업이 없다~~ → 2026-09-14 두 워커에 하루 한 번 cron.
      점수 8일(리더보드 7일 탭 + 날짜 경계), 사용한 토큰 48시간, 처리 끝난 신고 30일,
      일일·광고 보상 흔적 3일. **`pix_spends`·`purchases` 등 돈이 걸린 기록은 지우지 않는다**
      (예전 이 항목엔 `pix_spends`도 적혀 있었지만 차감 원장이라 뺐다). **재배포해야 적용.**
- [ ] **다국어 대응이 없다.** 모든 문구가 GDScript에 한국어로 하드코딩돼 있다.
      `[2026-09-14]` **한국 먼저 출시로 결정 → 글로벌 출시 때 착수.**
- [x] ~~`leaderboard.gd` / `settings.gd`는 아직 화면을 통째로 다시 그려 스크롤이 위로 튄다~~
      → 2026-09-14 뼈대/내용 분리.
- [x] ~~목업 갱신~~ → 2026-09-14 목업은 당시 기록으로 두고 현재 화면을 `docs/design/screens/`에
      렌더링해 넣었다([docs/design/README.md](./docs/design/README.md)).
- [x] ~~**게임오버/퍼즐완료 화면 추가 다듬기**~~ → 2026-09-14 시안 8개 중 완료=B→C 두 장,
      게임오버=B로 재작성. **스와이프는 실제 터치로 미검증.**

- [x] ~~**`_hide_clues()` 성능**~~ → 2026-09-14 생성기를 "처음부터 풀리게" 새로 짜서 20×20
      152ms(데스크톱). 아래는 당시 기록. 2026-09-14 데스크톱 실측(단서 비율 0.25, 3회 평균):
      12×12 약 0.3~0.5초, 16×16 약 0.9~1.5초, **20×20 약 2.5~2.9초**. 폰은 이보다 몇 배
      느리므로 **20×20은 실기에서 수 초 이상 로딩이 걸릴 수 있다**(로딩 화면은 있다).
      실기에서 재볼 것. 느리면 이 함수가 먼저 의심 대상이다.
- [x] ~~원본 퍼즐(Simon Tatham) 라이선스 원문 재대조~~ → 2026-09-11 공식 사이트
      (chiark.greenend.org.uk 매뉴얼 부록 A)와 단어 단위로 대조해 **동일**. 표기 차이는
      `(c)` 유무, 따옴표 모양, "Didi Kohen, and"의 쉼표 하나뿐이다.

### G. 저장소·자산 관리

- [x] ~~`master` 브랜치가 뒤처져 있다~~ → 2026-09-14 PR #1을 **merge commit**으로 머지.
      이 파일 곳곳에 커밋 해시가 박혀 있어서 squash/rebase는 쓰지 않았다(쓰면 해시가 바뀐다).
- [ ] **원본 자산이 이 PC에만 있다.** `assets/themes/_source/`(59MB)와
      `assets/sounds/raw/`(98MB)는 의도적으로 `.gitignore` 대상이라 GitHub에 없다.
      텍스처·음원을 다시 굽는 데 필요한 파일이므로 **별도 백업**을 권한다.
      `[2026-09-14]` 어디에 둘지(외장 디스크·클라우드)는 사람이 정해야 한다.
      `[2026-09-14]` **소유자 결정: 백업하지 않는다.** 이 PC를 잃으면 원본에서 다시 굽는
      건 불가능하고, 저장소에 든 결과물(텍스처·mp3)만 남는다는 걸 감수한 결정.
- [ ] **`raw/`의 Solti 베토벤 교향곡 3번 4개를 쓸지 결정해야 한다.** 1959년 상용 음반
      (Wiener Philharmoniker) 리핑본이라 같은 폴더의 CC PDM 라이선스는 적용되지 않지만,
      **음반 저작인접권 자체는 EU·한국에서 이미 만료됐을 가능성이 높다**(미국은 2067년까지
      살아 있다). 즉 **배포 국가를 어떻게 잡느냐의 문제**다 — 판단 근거는 2026-09-07
      배경음악 교체 절에 정리해뒀다. 용량(4곡 39MB)도 같이 고려할 것.
      `[2026-09-14]` **한국 먼저 출시로 결정 → 글로벌 출시 때 판단.**
- [x] ~~`assets/themes/_source/`(58.5 MB)를 git에 넣을지 결정~~ → **`.gitignore`로 결정**
      ("작업 통합 시 결정" 절 참고).

---

## 미출시 (작업 중)

**2026-10-19 · 전체 코드 점검 — 버그 수정 + 중복 정리**

버그:
- `scripts/autoload/ShopClient.gd` — 요청을 보내는 것부터 실패하면(`HTTPRequest.request() != OK`) 응답 콜백을
  **아예 안 불렀다.** 힌트(`spend_pix`)는 응답을 기다리는 동안 격자·뒤로가기를 막아두므로 화면이 영영 잠겼고,
  구매·결제 검증도 응답 없이 멈췄다. 키가 없을 땐 반대로 `request_failed`가 두 번 나갔다. `_send_get`/`_send_post`를
  `_send()` 하나로 합치고 "어떤 실패든 콜백을 정확히 한 번" 부르게 했다(실패 신호는 콜백이 보낸다).
- `scripts/ui/game.gd` — "단서 하나 보기"는 칸 9개를 차례로 확정해서, 중간에 판이 풀리면 남은 칸마다 완료 신호가
  또 왔다 → 기록·점수 제출·보상 청구가 여러 번 나갔다. `_on_puzzle_completed`/`_on_game_over`에 `_finished` 가드.
- `scripts/ui/game.gd` — 퍼즐 생성 로딩 중 두 손가락으로 화면을 만지면 아직 없는 `grid_container`를 읽어 오류가 났다.
- `scripts/ui/main.gd`, `daily.gd` — `LeaderboardClient`가 이어 푼 데일리를 제출하려고 토큰을 다시 받을 때 쏘는
  `daily_fetched`를 홈/데일리 화면이 받아서 **누르지도 않은 데일리가 시작될 수 있었다.** 자기가 요청한 때만 반응한다.
- `scripts/autoload/SettingsManager.gd` — 설정 파일을 임시 파일에 쓰고 바꿔치기한다. 이 파일엔 다시 발급받을 수
  없는 기기 인증 키가 있어서, 쓰는 도중 앱이 죽어 깨지면 그 기기의 픽·구매에 영영 접근 못 했다. 바꿔치기가 안 되는
  환경이면 예전처럼 직접 쓴다.
- `backend/leaderboard/src/index.js` `handleQuery` — `limit`이 음수면 SQLite가 "제한 없음"으로 읽어 그 날 순위 전체를
  한 번에 가져갈 수 있었다. 1~100 정수로 자른다.
- `backend/shop/src/index.js` `handlePurchaseItem`/`handleSpendPix` — 같은 구매·같은 nonce가 동시에 두 번 오면
  늦은 쪽이 환불 후 500을 돌려줬다(돈은 안전했지만 앱엔 "실패"로 보였다). 다른 쪽이 기록했으면
  `already_owned`/`already_spent`로 성공 응답. **서버 재배포해야 적용.**

정리(동작 변화 없음):
- `scripts/ui/ui_kit.gd` — 하단 탭바가 탭 목록(`TABS`)과 씬 이동을 직접 맡는다. `build_bottom_tab_bar(colors, active, screen)`.
  탭바를 쓰는 6개 화면이 똑같은 `_on_customize/shop/settings/daily_pressed`와 씬 경로 상수를 각자 들고 있던 걸 지웠다.
- `UIKit.build_back_button()` — "←" 버튼 4벌(daily/game/leaderboard/licenses)을 하나로. 터치 타깃 44×44를 보장한다
  (licenses만 크기가 있었고 나머지 셋은 글자에 딱 붙어 있었다).
- `scripts/ui/game.gd` — 힌트 가격 찾는 반복문을 `CustomizePresets.find`로, "힌트는 미구현" 옛 주석 정정.
- `scripts/autoload/LeaderboardClient.gd` — 응답 파싱 중복을 `_parse_ok`로.

검증: `godot-check.sh`·`backend-check.sh` 통과. 게임은 실행하지 않았다(화면 확인 안 함).
설정·꾸미기·상점 화면 코드는 구조만 훑었고 줄 단위로 다 읽지는 않았다.

**2026-10-06 · 성인 광고 차단 → 버전 3**

- **버그: 광고 내용 등급 상한이 없어 성인 광고가 나왔다**(소유자 실기 확인). AdMob은 상한을 안 정하면 MA(성인)까지
  내보낸다. `scripts/autoload/AdManager.gd` — `RequestConfiguration.max_ad_content_rating = T`(청소년)를 **항상** 건다(예전엔
  테스트 기기가 있을 때만 설정 객체를 만들었다). 처음엔 PG로 했다가 소유자 결정으로 T. PG·G는 채움률·수익이 떨어진다.
- 앱 코드만으론 이미 받아둔 광고나 콘솔 설정이 우선하는 경우를 다 막지 못하므로, **AdMob 콘솔 → 차단 관리 →
  광고 콘텐츠 등급**도 T로(소유자). Play Console의 콘텐츠 등급 설문은 AdMob 광고 등급과 별개다 — 그것도 출시 전 필수.
- `export_presets.cfg` — `version/code` 2 → 3. AAB 다시 만듦.
- 소유자 폰에서 성인 광고가 떴을 때 "Test Ad" 표시가 **없었다** — 테스트 기기 등록 전 빌드(9월 시도본 또는 버전 1)가 깔려
  있었던 것으로 보인다. 누르지는 않았다. 버전 3을 깔고 "Test Ad" 표시가 나오는지 확인할 것(안 나오면 테스트 기기 등록이
  안 먹은 것 — logcat의 기기 ID를 다시 볼 것).

**2026-10-06 · 버전 2 업로드 완료 + 앱 크기 기록**

- 버전 2가 내부 테스트에 올라갔다(업로드 키 문제 해결 — 남은 일 참고). Play Console이 보여주는 크기가 **약 130MB**로
  9월 시도본의 두 배쯤이다. **Play가 뭘 넣은 게 아니다** — 압축 안 한 상태의 합이다. `dailymosaic.aab` 실측:

  | 구성 | 압축(다운로드에 가까움) | 원본(설치 후에 가까움) | 내용 |
  |---|---|---|---|
  | 엔진 `libgodot_android.so` | 24.5MB | 72.5MB | `compress_native_libraries=false`라 기기에 압축 안 된 채로 놓인다 |
  | 게임 에셋 | 40.5MB | 43.2MB | 배경음악 2곡 ~14MB(월광 9.6MB), 폰트(세리프 8.4MB 등), 테마 사진 11장, ICU 문자 데이터 4.8MB |
  | DEX | 8.0MB | 20.8MB | 대부분 AdMob·결제·PGS SDK |
  | 합계 | ~73MB | ~138MB | |

  9월 시도본은 광고·결제 SDK·테마 사진 등이 들어가기 전이라 작았을 것이다. Play 한도(기본 다운로드 200MB)에는 여유가 있다.
- 줄일 수 있는 곳(급하지 않음, 실기 확인 뒤): 배경음악 비트레이트, 세리프 폰트 서브셋, R8(DEX). 네이티브 라이브러리 압축
  (`compress_native_libraries=true`)은 설치 크기만 줄고 다운로드는 그대로이며, 안드로이드는 비압축을 권장(로딩이 빠름)하므로
  **켜지 않는다.**

**2026-10-06 · 첫 실기 실행 + 광고 테스트 기기 등록 → 버전 2**

- 내부 테스트로 Play에서 설치(Galaxy S25+, SM-S936N)해 처음 실행했다. logcat에서 플러그인 전부(결제·AdMob·PGS·알림)
  초기화 성공, Godot 오류 없음. 화면·결제·광고는 아직 안 눌러봤다.
- `scripts/autoload/AdManager.gd` — `TEST_DEVICE_IDS`에 그 기기 ID 등록(logcat의 `setTestDeviceIds` 줄). **이게 들어간
  빌드가 깔리기 전엔 그 폰에서 광고를 보거나 누르지 말 것**(무효 트래픽 → 계정 정지). 출시 빌드에 남아 있어도 된다 —
  등록된 기기에서만 테스트 광고가 나간다.
- `export_presets.cfg` — `version/code` 1 → 2(두 프리셋). AAB 다시 만듦.

**2026-10-06 · 픽 가격 1,000/3,000/5,000/10,000원, 광고 제거 90일 (소유자가 Play Console에 등록한 값)**

- `scripts/ui/shop.gd` — 픽 팩 표시 가격 1,100/3,300/5,500 → 1,000/3,000/5,000원(2,000픽은 10,000원 그대로).
  광고 제거 `AD_REMOVAL_DAYS` 30 → 90(문구 "90일간 전면광고가 뜨지 않아요"). 가격 3,000원 그대로.
- `backend/shop/src/index.js` — `AD_REMOVAL_DAYS` 30 → 90. **상품 ID `ad_removal_30d`는 그대로** — Play 상품 ID는
  지워도 재사용할 수 없어 바꿀 수 없다. 이름의 "30d"가 틀려 보여도 고치지 말 것.
- `tools/backend_check/price_parity_test.mjs` — 서버/앱 광고 제거 일수 일치 검사 추가.
- `backend/shop/README.md` — 상품 표 갱신, **서비스 계정 연결 절차를 현재 방식으로 다시 씀**: Play Console의
  "API 액세스"에서 Cloud 프로젝트를 연결하던 방식은 없어졌고, Cloud에서 서비스 계정 + JSON 키를 만든 뒤 Play Console
  "사용자 및 권한"에 그 이메일을 초대해 "재무 데이터 보기"를 준다. 소유자가 옛 안내대로 하다 막혔다.
- 앱 표시 가격은 여전히 손으로 적은 값이다(콘솔 가격과 자동으로 맞춰지지 않는다). 서버 재배포 필요(90일).
- **버그(배포 전에 잡음): 서비스 계정 키에 `
` 글자가 섞이면 결제 검증이 전부 실패했다** — `backend/shop/src/index.js`
  `importPrivateKey`. JSON 키 파일에서 `private_key` 값을 복사하면 줄바꿈이 실제 줄바꿈이 아니라 역슬래시+n 두 글자로
  들어가는데(소유자가 실제로 그렇게 등록함), 예전 코드는 공백만 지워서 `atob`이 역슬래시에서 터졌다 →
  `/verify-purchase`가 항상 `verification_request_failed`. 이제 `
` 글자와 따옴표도 지운다. 시크릿을 다시 넣을 필요는
  없고 재배포만 하면 된다. `cron_test.mjs`에 세 형태(실제 줄바꿈 / `
` 글자 / 따옴표)로 키를 읽는 검사 추가.

**2026-10-06 · Play 업로드용 서명 AAB — 업로드 키스토어 + 내보내기 설정 + 빌드 스크립트**

- **업로드 키스토어를 이 PC에서 새로 만들었다:** `C:/Users/Devsel/keystores/dailymosaic-upload.jks`(alias `upload`,
  RSA 2048, 10000일, SHA-256 `50:F3:5D:DD:…:7B:AD:82`). 비밀번호는 무작위 생성해 같은 폴더의
  `dailymosaic-upload-PASSWORD.txt`에 있다. **둘 다 저장소 밖이라 따로 백업해야 한다.** 2026-09-08 다른 PC
  (`C:/Users/kts64/keystores/`)에서 만든 키는 이 PC에 없다. **정정(같은 날): 그 키로 이미 올린 적이 있었다** —
  버전 2가 거절돼서 알았다. 업로드 키 재설정으로 해결한다(남은 일 맨 위). 버전 1 업로드가 된 것처럼 보였던 이유는 확인 못 함.
- `export_presets.cfg` — `[preset.1]` "Android AAB" 추가(`export_format=1`, `dailymosaic.aab`, 나머지는 APK와 동일).
  APK 프리셋은 기기 직접 설치용으로 그대로 둔다. **다시 올릴 땐 두 프리셋의 `version/code`를 같이 올릴 것**(지금 1).
- `tools/export-aab.sh` — 신규. 임시 복사본에서 서명 AAB를 내보내 루트 `dailymosaic.aab`(.gitignore 대상)로 복사한다.
  키는 환경 변수 또는 위 비밀번호 파일에서 읽는다(프리셋에 비밀번호를 넣지 않는다). Gradle 데몬을 끄고 출력을
  파일로 받는다 — 첫 빌드에서 데몬이 남아, AAB는 나왔는데 Godot이 15분 넘게 끝나지 않았다.
- 이 PC의 Godot 에디터 설정(저장소 밖) `android_sdk_path`가 빈 폴더 `F:/Program Files/Android/SDK`를 가리키고
  있어서 실제 SDK `F:/ProgramData/Android/SDK`로 고쳤다.
- 결과: `dailymosaic.aab` 74MB(arm64-v8a, targetSdk 36). 서명 인증서가 업로드 키와 일치하는 것과 라이선스 고지
  파일(`assets/legal`)이 들어간 것을 확인했다. **Play Console에 올려 보지는 않았다.**

**2026-10-05 · 앱 아이콘 교체**

- `tools/make_icon.py` — 신규. 3×3 모자이크(크림 `#F7F3EC` 바탕, 차콜 칸 4개 대각, 가운데 테라코타 — 앱 팔레트 색)를
  코드로 그려 `docs/asset-specs.md` 2절 규격을 전부 만든다. 가는 선·글자는 48px에서 뭉개져서 넣지 않았다.
- `icon.svg` — 128×128 임시 도형(검정 바탕 흰 네모 7개) → 같은 그림. `icon.svg.import`는 그대로.
- `assets/icon/` — 신규: `store_512.png`(Play 콘솔에 직접 업로드), `launcher_192.png`, 적응형 전경/배경/단색 432.
  적응형 전경은 가운데 288(안전 영역) 안에 격자를 둔다. `.import`는 검사용 임시 복사본에서 Godot이 만든 것.
- `export_presets.cfg` — `launcher_icons/*` 4개 연결. **예전엔 전부 비어 있어 APK가 Godot 기본 아이콘으로 나갔다.**
- 검증: `godot-check.sh` 통과, 미리보기 이미지로 48/72/96px·원형 마스크·단색을 눈으로 확인. **실기 런처에서는 미확인.**

**2026-10-05 · 데일리 보상 날짜·재시도 버그 수정, 기록은 지난달까지, 연속 표시 구분, 사진 테마 7종 추가**

소유자 요청: 지난번 점검의 1~6번 전부 진행. 데일리 기록은 지난달까지만 저장, 새 테마 이름은 임의, 가격은 전부 1000.
**게임 실행 없이 코드만**(헤드리스 검사만 돌렸다 — 화면은 이번에 렌더링해 보지 않았다).

- **버그: 데일리 보상이 "지금" 날짜로 청구됐다** — `scripts/autoload/ShopClient.gd`, `scripts/ui/game.gd`.
  순위 제출은 그 판의 데일리 날짜(`GameManager.daily_date`)를 쓰는데 보상은 `_today_string()`이었다.
  ① 한국 오전 9시(UTC 자정)를 걸쳐 풀면 시작 때 받은 토큰과 날짜가 어긋나 10픽이 사라졌고 ② 어제 데일리를
  이어서 오늘 깨면 오늘 데일리를 한 것으로 달력·연속·월간 횟수가 올랐다. 이제 `request_reward_token`/
  `claim_reward`가 날짜 인자를 받고 데일리는 `daily_date`를 넘긴다. 토큰이 캐시에 없으면 청구 직전에 받는다.
- **버그: 보상 청구 실패 시 재시도가 없었다** — `ShopClient.gd`. 실패한 청구를 `user://pending_reward_claims.json`에
  적고 앱 시작 때 `retry_pending_claims()`로 다시 보낸다(서버가 같은 날 중복 지급을 막아 안전). 400이 오면
  (날짜가 ±1일 밖) 버린다 — 무한히 쌓이지 않는다. 완료 화면은 이 경우 "연결되면 다시 받아요"
  (`puzzle_complete.gd`, `last_claim_queued`).
- **표시: "연속" 숫자 두 개 구분** — 프로필·완료 화면은 "연속 클리어"(아무 판, 기기 날짜, `StatsManager`),
  데일리 탭은 "연속 데일리"(데일리만, UTC, 서버). 계산 기준이 달라 값이 다를 수 있는데 같은 이름이라
  버그로 보였다. 합치지 않은 이유: 프로필 쪽은 오프라인에서도 동작해야 한다.
- **데일리 기록은 지난달 1일부터만 남긴다** — `backend/shop/src/index.js` `runRetentionCleanup`. 바로 앞 항목의
  "daily_challenge 행은 지우지 않는다"를 이걸로 바꿨다. 이번 달만 남기면 월초에 지난달 말일 판이 청구될 때
  지난달 횟수가 줄어 보너스 판정이 틀어지므로 **지난달까지는 남길 것.**
  행을 지우면 행을 세던 연속 일수가 두 달에서 잘리므로 **`daily_streaks` 표(신규, schema.sql)에 따로 저장**한다
  (`nextStreak`/`updateDailyStreak`). 순서가 뒤바뀐 청구(재시도로 어제 것이 늦게 옴)는 남은 행으로 다시 센다.
  `countStreak`(행을 세던 방식)는 지웠다. `daily_streaks`는 계정 입양 대상에 추가.
- **데일리 탭 지난달 보기** — `scripts/ui/daily.gd`. 달력 제목 양옆 ◀ ▶(이번 달 ↔ 지난달만). 지난달이면
  횟수·보너스 제목이 "지난달 …", 못 채운 단계는 "N회 부족". 늦게 온 다른 달 응답은 버린다.
- **사진 테마 7종 추가 + 테마 가격 전부 1000** — `customize_presets.gd`(배경·채우기·글자·비우기 색 28개 + 테마 7개),
  `backend/shop/src/index.js`(`PIX_ITEM_PRICES`), `assets/themes/{marble,cherry,sky,sand,snow,night,slate}.jpg`
  + 썸네일 + `.import`(검사용 임시 복사본에서 Godot이 만든 것). id: `theme_marble` 대리석 / `theme_cherry` 벚꽃 /
  `theme_sky` 하늘 / `theme_sand` 모래 / `theme_snow` 설원 / `theme_night` 밤하늘 / `theme_slate` 슬레이트.
  **id는 이제 저장되는 값이라 바꾸지 말 것**(이름은 임의로 지었으니 바꿔도 된다). 기존 4종도 800 → 1000(시트는 800).
  색 대비: 클루 글자/미확정 칸 7.7~12.8, 테마 글자색/칸 5.1~10.3, 채우기 칸 위 흰 글자 6.0~18.3, 비우기 칸 위
  검은 글자 10.5~15.7(전부 4.5 이상). 사진 저장본 최저 대비 4.97~5.28(`docs/asset-specs.md` 표).
- `tools/bake_theme.py` — JPEG을 4:4:4(크로마 서브샘플링 없음)로 저장. 대리석의 초록 결이 4:2:0에서 번져
  대역 밖으로 새서 25번 좁혀도 4.29였다. 재시도 상한 10 → 25. 나뭇잎은 다시 굽지 않았다(4.78 그대로).
- `tools/backend_check/cron_test.mjs` — 연속 일수 규칙(월 경계, 같은 날, 끊김, 순서 뒤바뀜), 지난달 1일 계산(연 경계),
  daily_challenge 보존 기준, daily_streaks 보존 검사.
- `THIRD_PARTY_NOTICES.md` + `assets/legal/open_source_licenses.txt` — 사진 7장 출처.
- `README.md`, `backend/shop/README.md`, `docs/asset-specs.md` — 테마 11종·1000픽, 보관 기준, 재시도.
- `scenes/Splash.tscn` — 에디터(4.7.2)가 다시 저장한 형식(uid, unique_id). 내용 변경 없음, 매번 다시 생겨서 커밋.
- 검증: `godot-check.sh`(컴파일·퍼즐·스레드) 0 실패, `backend-check.sh`(문법·cron·가격 일치 — 테마 11종 1000 포함) 전부 통과.
  **새 테마의 실제 화면과 데일리 탭 ◀ ▶는 실행해서 보지 않았다.**
- 🔴 서버 반영 필요: 같은 `npm run db:init && npm run deploy` (새 표 `daily_streaks`).

**2026-10-05 · 일반 모드 보상 난이도 무관 10픽 + 월간 보너스 50/50/100/200 (소유자 결정)**

- `backend/shop/src/index.js` — `NORMAL_MODE_PIX`를 난이도별 2/5/10(pricing.xlsx) → **하루 한 번 10픽**으로.
  "더 어려운 난이도를 깨면 차액 지급" 분기는 필요 없어져 지웠다. CUSTOM(3)도 `normal_mode`에 한해
  받는다(`daily_challenge`는 여전히 0~2). `MONTHLY_MILESTONE_PIX` 30/50/70/100 → **50/50/100/200**
  (월 최대 400). 위 항목의 "임시 금액"은 이걸로 확정.
- `scripts/autoload/ShopClient.gd` — CUSTOM 난이도도 일반 모드 보상을 청구한다. **버그였던 것:** 예전엔
  CUSTOM이면 조용히 요청을 건너뛰었는데 완료 화면(`puzzle_complete.gd`)은 일반 모드면 보상 줄을
  그려서, 커스텀 판을 깨면 "확인 중…"이 영영 안 바뀌었다.
- `scripts/ui/daily.gd` — 표시 금액 갱신(서버와 일치 검사 통과).
- `tools/backend_check/cron_test.mjs`, `README.md`, `backend/shop/README.md` — 금액 갱신.
- ⚠️ `docs/pricing.xlsx`의 일반 모드 2/5/10은 이제 코드와 다르다(코드가 최신 — CLAUDE.md의 광고 제거
  가격과 같은 경우). 서버 재배포 전엔 배포된 서버가 여전히 2/5/10을 주고 CUSTOM 청구는 400으로 거절한다.

**2026-10-05 · 데일리 탭(달력·연속 기록·월간 출석 보너스) + 리더보드를 홈 상단으로**

소유자 요청: 하단 탭 "순위" 자리를 데일리 퍼즐 화면으로 바꾸고, 리더보드는 홈 상단바에서 연다.
이번 달 데일리를 7·14·21·28번 깨면 픽을 더 준다. **금액(30/50/70/100픽, 월 최대 250)은
소유자가 안 정해서 임시로 잡은 값이다** — 바꾸려면 서버·앱 두 곳을 같이(검사가 막아준다).

- `backend/shop/src/index.js`
  - `MONTHLY_MILESTONE_PIX` + `grantMonthlyMilestones()` — `daily_challenge` 보상을 새로 받을 때
    그 달 횟수를 세서 넘긴 기준의 보너스를 준다. **"딱 N번째"가 아니라 "N 이상인데 안 받음"**으로
    판정한다(두 날짜를 거의 동시에 청구하면 둘 다 8을 세서 7이 영영 빠질 수 있다). 기준마다
    기록 insert + 지급을 한 batch로 묶어 PK 충돌이면 둘 다 롤백.
  - `GET /daily-progress` 신규 — 그 달 깬 날, 횟수, 받은 기준, 연속 일수.
  - **보관 기간 정리가 `daily_rewards`의 `daily_challenge` 행을 더는 지우지 않는다.** 예전엔
    3일 뒤 지웠는데, 이 행이 곧 "데일리를 깬 날" 기록이라 지우면 달력이 비고 그 달 횟수가 줄어
    보너스 판정이 틀어진다. `normal_mode` 행만 지운다. **되돌리지 말 것.** 사용자당 하루 1행이라 작다.
    ⚠️ 이 변경 전에 이미 지워진 날(10/2 이전)은 복구되지 않는다 — 출시 전이라 영향 없음.
  - `monthly_milestones`를 계정 입양 대상(`SHOP_UID_TABLES`)에 추가.
- `backend/shop/schema.sql` — `monthly_milestones` 표 신규.
- `tools/backend_check/cron_test.mjs` — `daily_challenge` 행 보존, 연속 일수 계산, 월간 보너스
  지급(기준 건너뛰어도 지급 / 두 번 안 줌 / 월 키 `YYYYMM`) 검사 추가.
  `price_parity_test.mjs` + `backend-check.sh` — 서버/앱 보너스 금액 일치 검사.
- `scripts/ui/daily.gd` + `scenes/Daily.tscn` — 신규 데일리 탭. 오늘 카드, 연속 플레이·이번 달
  횟수, 달력(깬 날 = 진한 원 — accent 위 흰 글자는 4.5:1 미달이라 bg_inverse를 썼다), 보너스 4단계.
  서버 기록을 못 받으면 숫자 대신 "—"와 "기록을 불러오지 못했어요".
- `scripts/ui/ui_kit.gd` — 홈의 데일리 카드를 `build_daily_card()`로 올렸다(홈·데일리 탭 공용).
  탭바 4번째를 "순위" → "데일리"(`active_tab` id `daily`, 인자 이름 `on_daily`).
- `scripts/ui/main.gd` — 상단바에 🏆(리더보드) 버튼. 예전 주석이 "버튼을 다시 넣지 말 것"이라
  했던 이유(폭 넓은 폰트에서 아바타가 화면 밖으로 밀림)는 **제목에 `clip_text`를 걸어** 해결했다 —
  이제 좁으면 제목이 "…"로 줄고 버튼은 남는다. 기본 폰트 384폭에서 실측 확인. 홈의 데일리 카드는 그대로 뒀다.
- `scripts/ui/leaderboard.gd` — 켜진 탭 없음(`""`), 탭바의 데일리로 이동 추가.
- `scripts/ui/customize.gd` / `settings.gd` / `shop.gd` — 탭 콜백을 리더보드 → 데일리로.
- `scripts/autoload/ShopClient.gd` — `fetch_daily_progress()` + `daily_progress_fetched` 신호,
  청구 응답의 `milestone_bonus`/`month_count`를 `last_milestone_bonus`/`last_month_count`에 보관
  (`reward_claimed` 신호 인자를 늘리면 기존 연결이 깨져서 변수로 뒀다).
- `scripts/ui/puzzle_complete.gd` — 보너스를 받은 판이면 "픽 +10 · 7회 보너스 +30".
- `README.md`, `backend/shop/README.md` — 탭 구성, 새 API, 정리 기준.
- 검증: `godot-check.sh`·`backend-check.sh` 전부 통과. 홈·데일리·리더보드를 창 모드로 띄워 384×683
  레이아웃 확인. **배포된 서버엔 아직 새 경로가 없어서** 데일리 탭은 지금 "—"로 나온다(정상 동작).
- 🔴 **서버 반영 필요(소유자):** `cd backend/shop && npm run db:init && npm run deploy`.
  `db:init`은 `IF NOT EXISTS`라 기존 데이터는 그대로다. 배포 전엔 보너스도 달력도 동작하지 않는다.

**2026-10-05 · 나뭇잎 테마에 사진 적용 — 800픽에 평면 색만 주던 문제 해결**

- `tools/bake_theme.py` — 신규. 9:16 중앙 크롭 → 1080×1920 → 휘도 대역 압축 → JPEG q82 저장 →
  **저장본을 다시 읽어** 글자색과의 최저 대비 측정(4.5 미만이면 실패, 4.9 못 넘으면 대역을 좁혀
  최대 25번 다시 굽는다). 썸네일 160×160도 같이. 2026-09-06에 손으로 하던 절차를 나머지 7종에
  다시 쓰려고 스크립트로 남겼다. 밝힐 때 넘치는 채널은 흰색과 섞어 휘도를 맞춘다(채널 클립만
  하면 진한 초록 잎이 목표 휘도에 못 미친다).
- `assets/themes/leaf.jpg`(208KB) + `thumb/leaf.jpg` + 두 `.import` — 신규. `.import`는 손으로
  만들지 않고 `godot-check.sh`의 임시 복사본에서 Godot이 실제로 만든 걸 가져왔다(설정은 wood와 동일).
  결과 `L=[0.311, 1.000]`, `#22301F` 최저 대비 **4.78** — 문서의 "5.0 여유"는 잎 가장자리
  JPEG 링잉 때문에 못 채웠지만 4.5는 넘는다. **대역을 넓히지 말 것.**
- `scripts/ui/customize_presets.gd` — `bg_leaf`에 `texture`/`thumb` 추가, "나뭇잎은 이미지 없음"
  주석을 굽기 스크립트 안내로 교체. id·가격은 그대로.
- `THIRD_PARTY_NOTICES.md` + `assets/legal/open_source_licenses.txt` — 사진 출처·Unsplash 라이선스 추가.
- `README.md`, `docs/asset-specs.md` — "나뭇잎은 평면 색상/이미지 없음" 서술 갱신, 굽기 명령 안내.
- 검증: `godot-check.sh` 전부 통과. **실기·에디터에서 화면은 아직 안 봤다.**

**2026-10-05 · 테마 배경 원본 사진 8종 확보 (아직 앱에 안 붙임)**

`assets/themes/_source/<이름>-source.jpg`에 원본 해상도로 받아뒀다(`.gitignore` 대상이라
GitHub엔 없다 — 그래서 출처를 여기 남긴다). 전부 **Unsplash 무료 사진**(Unsplash+ 아님 —
다운로드가 `images.unsplash.com/photo-…`로 떨어지는 것으로 확인). Unsplash 라이선스는 상업적
사용 가능·출처 표기 불필요지만 **"크게 바꾸지 않은 사진 자체를 파는 것"은 금지**다. 퍼즐판이
덮이고 밝기 대역으로 다시 굽는 배경이라 해당하지 않는다고 봤다(판단 근거로 남김).
Pixabay·Pexels는 자동 접근을 막아(403) 이번엔 못 썼다.

| 파일 | 원본 | 작가 | 크기 | 밝기 대역 |
|---|---|---|---|---|
| `leaf-source.jpg` | https://unsplash.com/photos/-_VkKpSNpuk | Eugene Golovesov | 2304×3072 | 밝게(L≥0.33) — **판매 중인 나뭇잎 테마용** |
| `marble-source.jpg` | https://unsplash.com/photos/8LT2mY6gxLY | Brandon Stecz | 2550×3300 | 밝게 |
| `cherry-source.jpg` | https://unsplash.com/photos/RlxP6WGmfP0 | Mak | 3541×5311 | 밝게 |
| `sky-source.jpg` | https://unsplash.com/photos/kIr8e-01eAw | Sonny Mauricio | 4160×6240 | 밝게 |
| `sand-source.jpg` | https://unsplash.com/photos/70jt7XnbOxE | mae black | 4000×6000 | 밝게 |
| `snow-source.jpg` | https://unsplash.com/photos/rZzl0_iM9zo | John Feng | 4672×6541 | 밝게 |
| `night-source.jpg` | https://unsplash.com/photos/xFNqNE6Lnn4 | Tengyart | 4495×6538 | 어둡게(L≤0.13) |
| `slate-source.jpg` | https://unsplash.com/photos/Iy9IxIJ9WvM | Sebastian Schuster | 3888×5184 | 어둡게 |

전부 세로이고 9:16으로 잘라도 짧은 변이 1080px 이상 남는다(`docs/asset-specs.md` 1절).
나뭇잎 외 7종은 아직 테마 id·가격·색 세트가 없다 — **정하기 전엔 상점에 올리지 말 것.**
앱에 넣을 때 `THIRD_PARTY_NOTICES.md` + `assets/legal/open_source_licenses.txt`에 출처를 같이 적는다.

**2026-10-01 · 전체 점검 — 가격 일치 자동 검사, 옛 서술 정리, 설정 보강**

점검 방법: 전 스크립트 컴파일·퍼즐·서버 검사 재실행 + 문서와 코드 대조. 코드 버그는 못 찾았고
**문서가 코드보다 뒤처진 곳**과 **사람 기억에 의존하던 규칙**을 고쳤다. 현황은 맨 위 "현황 스냅샷".

- **`tools/backend_check/price_parity_test.mjs` 신설 + [tools/backend-check.sh](./tools/backend-check.sh)** —
  서버 `PIX_ITEM_PRICES`·`HINT_PRICES`·`PIX_AMOUNTS`와 클라이언트 `customize_presets.gd`·`shop.gd`의
  표시 가격/지급량이 하나라도 다르면 실패한다. 예전엔 "양쪽을 같이 고친다"가 사람 기억뿐이었다
  (CLAUDE.md). 새 상품을 한쪽에만 넣어도 잡힌다. 가격표 형식(`const X = {…};`, `id: 숫자`)을
  바꾸면 이 검사의 정규식도 같이 고칠 것.
- **`.gitattributes` 신설** — `*.sh`를 LF로 고정. `core.autocrlf=true`인 Windows 체크아웃에서
  검사 스크립트가 CRLF가 되면 bash가 `set -euo pipefail
`에서 죽는다.
- **`export_presets.cfg`** — `gradle_build/min_sdk` `""` → `"26"`. README는 처음부터 "Android 8.0
  (API 26) 이상"이라 적었는데 설정이 비어 있어 엔진 기본값(24)으로 빌드되고 있었다.
  ⚠️ **다음 APK 빌드에서 Gradle이 통과하는지 확인할 것**(이 PC에서는 빌드 미실행).
- **[README.md](./README.md)** — 데일리 날짜 기준이 "기기 로컬 시간"이라 적혀 있었지만 코드는
  처음부터 **UTC**(`get_date_dict_from_system(true)`)였다. 본문·Q-04 둘 다 바로잡음. 한국에서는
  09:00에 바뀐다. 개인 기록 연속 일수만 로컬 날짜.
- **[scripts/autoload/GameManager.gd](./scripts/autoload/GameManager.gd) ·
  [SettingsManager.gd](./scripts/autoload/SettingsManager.gd)** — 주석이 이미 사라진
  `_hide_clues()`와 "폰에서 수 초"를 가리키고 있어 현재 생성기 기준으로 고침(동작 변화 없음).
- **[scripts/ui/ui_kit.gd](./scripts/ui/ui_kit.gd)** — `MIN_TOUCH` 주석이 옛 540 폭 기준("29dp")이라
  지금 값(44dp)과 어긋나 있어 고침. 값은 그대로 44.
- **CLAUDE.md** — `backend-check.sh` 설명에 가격 일치 검사 추가.
- **남은 일** — 터치 타깃 항목의 옛 수치 정정, 나뭇잎 테마 판매 문제(🔴) 추가.

**2026-09-15 · AdMob 플러그인 바이너리를 Godot 4.7.2용으로 교체**

- **`addons/admob/android/bin/`** — poingstudios/godot-admob-plugin v5.0.0 릴리스의
  `android-template-v4.7.2.zip`(357KB) 내용으로 덮어썼다. 플러그인 버전(5.0.0)은 같고
  엔진 버전에 맞춘 빌드만 바뀐다. 기존에 들어 있던 것은 4.6.1용이었다.
  ⚠️ 이 폴더는 `addons/admob/android/.gitignore`(`/bin`) 대상이라 **git에 안 들어간다** —
  다른 PC에서 받으면 같은 zip을 같은 자리에 다시 풀어야 한다. 엔진을 올릴 때마다 해당
  버전의 zip으로 바꿀 것(4.6.1용을 4.7.2 엔진에 쓰지 말 것).

**2026-09-14 · 요청 인증 + uid 숨김, 개인 기록 서버 저장, 알림, 종료 화면 재작성, 생성기 재작성**

결정(2026-09-14, 소유자): 보안 A(순위 응답에서 uid 숨김)+B(uid 요청에 인증 키) 진행 /
신고는 uid를 서버에 올리되 앱엔 안 보이게 / 개인 기록은 서버에 / 알림 플러그인 설치 /
Godot 4.7.2로 통일 / CI 보류 / 완료 화면 B→C, 게임오버 B / 테라코타 색 변경 / 생성기는
"만들고 검증"이 아니라 "처음부터 조건에 맞춰" / 원본 자산 백업 안 함.

- **[backend/shop/src/index.js](./backend/shop/src/index.js)** — ⚠️ **요청 인증.** 예전엔
  uid만 알면 누구 요청이든 통과했는데, 리더보드 응답이 순위에 오른 모두의 uid를 내보내서
  남의 픽을 쓸 수 있었다(`/purchase-item`, `/spend-pix`). uid를 받는 8개 라우트와
  `/link-account`(기기 uid)에 `Authorization: Bearer` 검사. 키는 무상태
  `HMAC(AUTH_HMAC_SECRET, "auth:v1:"+uid)`라 두 워커가 같은 비밀값만 가지면 된다.
  `POST /register`(uid당 한 번, 두 번째는 409 — 남의 uid로 키를 받아가지 못하게) 신설.
  `/link-account` 성공 응답에 계정 키 `auth_token`. 비밀값이 없으면 401이 아니라
  `503 auth_unconfigured`(설정 문제와 잘못된 키 구분). **키 없이 받도록 되돌리지 말 것.
  `AUTH_HMAC_SECRET`을 바꾸지 말 것**(등록된 기기가 키를 다시 받을 길이 없다).
- **`backend/shop/schema.sql`** — `registered_uids` 표. 지우면 누구나 남의 uid를 다시 등록할
  수 있으므로 정리 대상 아님(`cron_test.mjs`가 막는다).
- **[backend/leaderboard/src/index.js](./backend/leaderboard/src/index.js)**
  - 같은 인증을 `/daily` `POST /scores` `/report` `/stats` `/link-account`에.
  - ⚠️ **`GET /scores` 응답에서 uid 제거** → 날짜별 `entry_id`(HMAC 22자) + `is_me`. `me`는
    키가 맞을 때만. **uid를 다시 싣지 말 것.**
  - `/report`는 `target_uid` 대신 `entry_id`를 받고 서버가 그 날짜 점수에서 원래 uid를 찾아
    `reports.target_uid`에 기록한다 — 제재(`nickname_locks`)는 여전히 uid 단위로 된다.
    자기 자신 신고는 400, 못 찾으면 404.
  - **개인 기록 `GET/POST /stats`** + `player_stats` 표. POST는 저장값과 합쳐서 저장
    (`mergeStats`: 칸마다 완료 많은 쪽, 최고는 빠른 쪽, 연속은 늦은 날짜 쪽). 더하지 않는
    이유는 재시도·재설치로 같은 기록이 두 번 올라와도 부풀지 않게. 4KB 상한.
  - 충돌 요약(`clears`/`best_seconds`)이 `player_stats`를 먼저 본다(없으면 최근 점수).
    데이터 유무·입양에도 `player_stats` 포함.
  - 머리 주석의 라우트 목록 갱신(`/report`가 아직 `target_uid`로 적혀 있었다).
- **`backend/leaderboard/schema.sql`** — `player_stats` 표.
- **`tools/backend_check/cron_test.mjs`** — `registered_uids`·`player_stats`를 지우면 실패.
- **[scripts/autoload/ShopClient.gd](./scripts/autoload/ShopClient.gd)** — `ensure_auth()` /
  `ensure_device_auth()` / `auth_headers()`. 모든 요청이 키를 먼저 확보하고 헤더에 싣는다.
  등록 중복 호출은 신호로 한 번만. 계정에 연결됐는데 계정 키가 없으면 실패로 처리
  (기기 키로 계정 uid를 부르면 어차피 401이다).
- **[scripts/autoload/LeaderboardClient.gd](./scripts/autoload/LeaderboardClient.gd)** — 전
  요청에 인증 헤더, `report_nickname(entry_id, date)`, `fetch_stats()`/`upload_stats()`.
- **[scripts/autoload/SettingsManager.gd](./scripts/autoload/SettingsManager.gd)** —
  `device_auth_token`/`account_auth_token`([auth] 절 저장) + 계산 속성 `auth_token`.
- **[scripts/autoload/AccountManager.gd](./scripts/autoload/AccountManager.gd)** — 연결 전에
  기기 키 확보, `/link-account`에 기기 키, 성공 응답의 `auth_token` 저장(없으면 실패 처리 —
  계정 id로 갈아타고 키가 없으면 모든 요청이 401). 신원이 바뀌면 `StatsManager.on_identity_changed()`.
- **[scripts/autoload/StatsManager.gd](./scripts/autoload/StatsManager.gd)** — 서버 동기화.
  시작 시 받아 합치고, 완료마다 올린다. 신원이 바뀌면 서버에 기록이 있으면 받고 없으면 올린다.
  `merge()`는 서버 `mergeStats`와 **같은 규칙이어야 한다 — 한쪽만 바꾸지 말 것.**
  `record_completion()`이 완료 화면용 요약(이전 최고, 새 최고 여부 등)을 돌려준다.
- **[scripts/autoload/NotificationManager.gd](./scripts/autoload/NotificationManager.gd) 신설** +
  `addons/NotificationSchedulerPlugin/`·`addons/GMPShared/`(v6.0, MIT) +
  `assets/NotificationSchedulerPlugin/android/drawable/ic_default_notification.xml`(흰색 네모
  다섯 개 벡터 — 안드로이드 상태바 아이콘은 단색 실루엣이어야 한다). 매일 09:00 반복 예약,
  안드로이드 13+ 권한 요청, 거절 시 설정을 끈다. 푸시 서버는 쓰지 않는다.
- **[scripts/ui/settings.gd](./scripts/ui/settings.gd)** — 알림 토글이 실제로 예약/취소.
  플러그인이 없는 환경은 토글 대신 "이 기기에서는 알림을 보낼 수 없어요."(되는 척 안 함).
  충돌 카드 줄 이름을 "총 클리어"/"최고 기록"으로(이제 8일치가 아니라 누적).
- **[scripts/ui/leaderboard.gd](./scripts/ui/leaderboard.gd)** — `is_me`로 내 줄 표시, 신고는 `entry_id`.
- **[scripts/puzzle/PuzzleGenerator.gd](./scripts/puzzle/PuzzleGenerator.gd)** — ⚠️ **전면 재작성.**
  예전엔 단서를 전부 보인 뒤 하나 숨길 때마다 솔버를 처음부터 돌려 20×20이 데스크톱 2.5초
  이상이었다(폰은 몇 배). 이제 빈 판에서 "지금 칸을 확정시키는 단서" 중 모르는 이웃이 가장
  많은 것을 골라 공개하고, 확정된 칸만 이어서 전파한다 — 끝나면 이미 풀린 판이라 검증
  재실행이 없다. 목표 개수보다 적으면 무작위로 더 보이고, 많으면 최대 24번만 숨겨 본다.
  실측 12×12 49ms / 16×16 93ms / 20×20 152ms. 대신 **큰 판은 목표보다 단서가 조금 많을
  수 있다**(16×16 비율 0.4에서 목표 103 → 113~133). ⚠️ **같은 시드라도 판이 바뀐다** —
  데일리는 모두 새 앱이면 같은 판이지만, 옛 앱과 섞이면 다른 판을 푼다. 서버 배포와 앱
  배포를 같이 할 것. "만들고 나서 숨기며 검증"으로 되돌리지 말 것.
- **[scripts/ui/puzzle_complete.gd](./scripts/ui/puzzle_complete.gd)** — 재작성. 1장(요약,
  버튼 없음) → 3초 뒤 2장(기록 비교·순위·보상·메인으로). 좌우 스와이프로 오가고, 만지면
  자동 전환 중단. 에뮬레이트된 마우스 이벤트는 무시(터치와 이중으로 들어온다).
- **[scripts/ui/game_over.gd](./scripts/ui/game_over.gd)** — 재작성(B안). 멈춘 판 미리보기 +
  틀렸던 칸 + 확정 진행 막대 + 버튼 셋. 광고 이어하기 흐름은 그대로.
- **[scripts/ui/board_preview.gd](./scripts/ui/board_preview.gd) 신설** — 판 미리보기를
  `_draw`로 그림(칸 400개를 노드로 만들지 않으려고).
- **[scripts/autoload/GameManager.gd](./scripts/autoload/GameManager.gd) ·
  [SaveManager.gd](./scripts/autoload/SaveManager.gd)** — `mistake_cells`(틀렸던 칸) 기록·저장.
  이어하기 후 게임오버가 다시 나도 앞의 실수 칸이 보이게 세이브에 넣었다.
- **[scripts/ui/customize_presets.gd](./scripts/ui/customize_presets.gd)** — 테라코타 `#B05537`
  (채우기·아바타 둘 다). **id `terracotta`는 바꾸지 않았다.**
- **`project.godot`** — `config/features` 4.7, 알림 오토로드·에디터 플러그인.
- **`tools/godot_check/puzzle_tests.gd`** — 공개 단서 수 출력, 개인 기록 합치기 6건.
- **`docs/design/end-screens/` 신설** — 시안 8개(당시 기록).
- **README · CLAUDE.md(4.7.2) · 두 backend README(요청 인증·배포 순서·`/register`·`/stats`·
  신고 `entry_id`) · privacy-policy(개인 기록 서버 저장, 인증) · account-plan(통계를 D1로) ·
  THIRD_PARTY_NOTICES + open_source_licenses.txt(알림 플러그인 MIT 원문) · docs/design/README.**

⚠️ 검증: Godot 4.7.2 헤드리스(전 스크립트 컴파일 0건 실패, 퍼즐·솔버·합치기·스레드 테스트
통과) + backend-check + **로컬 wrangler 두 워커 통합 테스트 28건 통과**(등록/409, 키 없음·남의
키 401, 상점 키로 리더보드 통과, 순위 응답에 uid 없음, `entry_id` 신고가 D1에 원래 uid로
기록, 기록 합치기). **실서버 배포, 실기 알림, 터치 스와이프, 새 화면 실기 레이아웃은 미검증.**

**2026-09-14 · 출시 후 항목 일괄 처리 — 계정 충돌 화면, 보관 기간 정리, 스크롤 튐, 테스트, 에셋 규격**

결정(2026-09-14, 소유자): 계정 충돌은 설계대로 / 서버 순위 데이터는 1주일치 / 배포는
**한국 먼저**, 글로벌은 그 뒤. 그래서 다국어·UMP 동의 화면·Solti 음원 판단은 글로벌 출시
때로 미뤘다.

- **[scripts/ui/settings.gd](./scripts/ui/settings.gd)**
  - **계정 충돌 카드 신설**(`_build_conflict_card`). 설계 4-3절대로 양쪽 요약(픽·보유
    아이템·최근 데일리 완료·최근 최고 기록)을 나란히 보여주고 고르게 한다. 서버가 안 준
    값은 "—"(0으로 채우지 않음).
    - ⚠️ "구글 계정 기록으로 계속"은 **확인을 한 번 더** 받는다 — 기기 쪽 픽이 안 보이게
      되는, 돈이 걸린 선택이라서다(CLAUDE.md). 확인창에 기기 쪽 픽·아이템 수를 적고
      "지워지진 않지만 **지금은 다시 불러올 방법이 없다**"고 그대로 쓴다. 연결 해제 경로가
      없어서 설계 문서의 "로그아웃하면 다시 보인다"를 화면에 쓰면 거짓말이 된다.
    - ⚠️ "기기 기록으로 계정 덮어쓰기"는 넣지 않았다(설계 4-3절). 만들지 말 것.
  - ⚠️ **뼈대/내용 분리.** 예전엔 로그인 상태가 바뀌거나 도전 모드 확인창을 취소할 때마다
    화면을 통째로 다시 그려 스크롤이 맨 위로 튀었다. 이제 계정 줄 자리(`_account_slot`)만
    갈아끼우고, 도전 모드 토글은 모양만 되돌린다(`set_pressed_no_signal`). 렌더링 테스트에서
    계정 줄이 바뀌어도 스크롤 287→287 유지를 확인했다.
  - 확인창 버튼에 최소 높이(`MIN_TOUCH`)를 줬다. 예전엔 글자 높이만큼이라 누르기 빡빡했다.
- **[scripts/autoload/AccountManager.gd](./scripts/autoload/AccountManager.gd)** —
  `dismiss_conflict()` 추가. 자동 로그인은 `account_link_declined`가 켜져 있으면 연결을
  다시 시도하지 않고, 수동 `sign_in()`은 그 값을 푼다.
- **[scripts/autoload/SettingsManager.gd](./scripts/autoload/SettingsManager.gd)** —
  `account_link_declined` 저장/로드.
- **[scripts/ui/leaderboard.gd](./scripts/ui/leaderboard.gd)** — ⚠️ **뼈대/내용 분리.**
  로딩 → 결과가 올 때마다 화면 전체를 다시 그려 날짜 탭 줄의 가로 스크롤과 목록 세로
  스크롤이 매번 튀었다. 이제 탭 버튼 모양과 목록 자리(`_content_slot`)만 바꾼다. 다른
  날짜로 넘어갈 때만 목록을 맨 위로 올린다. 날짜 탭 줄 높이도 40 → `MIN_TOUCH`(버튼보다
  낮아 잘릴 수 있었다).
- **[backend/leaderboard/src/index.js](./backend/leaderboard/src/index.js) ·
  [backend/shop/src/index.js](./backend/shop/src/index.js) · 두 `wrangler.toml`** —
  **보관 기간 정리 cron**(`runRetentionCleanup`, 한국 새벽 3시대 하루 한 번).
  - 리더보드: 점수 8일(7일 탭 + 날짜 경계 1일), 사용한 토큰 48시간, **처리 끝난** 신고 30일.
    처리 전 신고·닉네임 잠금·계정 연결은 지우지 않는다.
  - 상점: 사용한 보상 토큰 48시간, 일일·광고 보상 흔적 3일.
  - ⚠️ **돈이 걸린 기록(`purchases`·`pix_spends`·잔액·보유 아이템·이용권)은 지우지 않는다.**
    `purchases`를 지우면 옛 영수증으로 픽을 다시 받을 수 있다. 남은 일에 적혀 있던
    `pix_spends` 정리는 이 이유로 뺐다. **여기 추가하지 말 것** — `tools/backend-check.sh`가 막는다.
  - 점수를 8일만 두므로 계정 충돌 요약의 클리어 수·최고 기록도 최근 것만 센다. 화면에
    "최근"을 붙였다.
  - ⚠️ **재배포해야 cron이 등록된다.** 스키마 변경은 없다.
- **`backend/*/schema.sql`** — "정리(선택)" 주석을 실제 cron 기준으로 교체.
- **[docs/privacy-policy.md](./docs/privacy-policy.md)** — 3절 보관 기간 빈칸을 실제 기간 표로 채웠다.
- **[tools/backend-check.sh](./tools/backend-check.sh) · `tools/backend_check/cron_test.mjs`
  신설** — 워커 문법 검사 + cron을 가짜 D1로 실제 호출해 날짜 기준과 "돈 표를 안 지운다"를
  확인한다(9건). 이 PC에 Node v24가 생겨서 가능해졌다.
- **[tools/godot_check/puzzle_tests.gd](./tools/godot_check/puzzle_tests.gd)**
  - `PuzzleSolver` 손으로 만든 판 6건. **풀리면 안 되는 판**(단서 없음, 숨긴 단서만, 2×2
    대각선처럼 추측이 필요한 판)도 넣었다 — 솔버가 관대해지면 추측이 필요한 판이 나간다.
  - 크기별 생성 시간(참고값, 실패로 치지 않음). 데스크톱 20×20이 약 2.5초 — 남은 일 F절.
  - ⚠️ `-s` 스크립트 → **씬으로 실행**(`puzzle_tests.tscn`). `-s`에선 PuzzleModel →
    GameManager → SaveManager를 오토로드 등록 전에 컴파일해 "Identifier not found:
    SaveManager"가 매번 섞였다. 테스트는 통과해도 진짜 오류를 가릴 수 있어서 옮겼다.
- **[docs/asset-specs.md](./docs/asset-specs.md) 신설** — 테마 사진·아이콘·스토어 그래픽·
  배경음악·효과음·글꼴 규격. 값은 코드가 실제로 읽는 방식에서 뽑았고, 테마 사진의
  **밝기 대역**(글자색 대비 5:1 — 나뭇잎은 휘도 0.33 이상)을 계산해 표로 넣었다.
- **[docs/design/README.md](./docs/design/README.md) · `docs/design/screens/*.png` 신설** —
  목업(`*.dc.html`)은 당시 기록으로 두고, 현재 화면 8개를 384×683으로 렌더링해 넣었다.
- **[README.md](./README.md) · [CLAUDE.md](./CLAUDE.md) ·
  [docs/account-plan.md](./docs/account-plan.md) · 두 backend README** — 위 내용 반영.

⚠️ 검증: Godot 헤드리스(컴파일 0건 실패, 퍼즐·솔버·스레드 테스트 통과) + 창 모드 렌더링으로
충돌 카드·확인창·"이 기기로 계속"·스크롤 유지·도전 모드 토글·리더보드 탭 전환 9건 +
서버 cron 가짜 DB 9건. **실기 로그인과 실제 D1에서의 cron 실행은 미검증.**


**2026-09-12 · 문서 정리 — 뒤처진 서술 수정, 할 일 목록을 맨 앞으로**

코드는 건드리지 않았다. 문서만 실제 코드·배포 상태와 맞췄다.

- **[CHANGELOG.md](./CHANGELOG.md)(이 파일)** — ⚠️ **"남은 일"을 맨 앞 최상위 절로 옮겼다.**
  2026-09-06 릴리스 항목 **안에** `###`로 묻혀 있어서(1,680번째 줄), "이어받을 때 여기부터
  보라"는 안내와 실제 위치가 어긋나 있었다. 내용은 그대로고 헤딩만 한 단계 올렸다
  (`#### A.` → `### A.`). 머리말에 세 절(남은 일 / 미출시 / 출시 이력) 표를 넣었다.
  **다시 이력 중간으로 내리지 말 것.**
- **[README.md](./README.md)**
  - 문서 목록 표에 `docs/`·`backend/`·`THIRD_PARTY_NOTICES`까지 넣어 **문서 지도**로 만들었다.
    예전엔 4개만 적혀 있어서 나머지는 폴더를 뒤져야 찾을 수 있었다.
  - **9-3절 "구글 계정 연결" 신설.** 코드에는 2026-09-08부터 있는데 README에만 없었다
    ("지금 무엇이 동작하는가"가 README의 역할인데 한 기능이 통째로 비어 있던 것).
  - 리더보드 서술 셋을 실제 서버 코드와 맞췄다: "최고기록 upsert" → **처음 성공한 한 줄만**,
    `GET /daily-token` → `GET /daily`(1회용 토큰 소비까지), 닉네임은 "점수 개선 시 갱신" →
    **첫 기록 때 한 번만 저장**. 전부 `dcee7c1` 이후로 사실과 달랐다.
  - 프로필 절의 "계정 시스템이 없는 지금은 사실상 유일한 식별자"를 지웠다.
  - 프로젝트 구조에 `assets/legal/`·`tools/`·`AccountManager`를 추가하고, **오토로드
    등록 순서 제약**을 적었다(IAPManager/AdManager는 ShopClient 뒤, AccountManager는
    GodotPlayGameServices 뒤).
  - "열기" 절에 `tools/godot-check.sh` 사용법과 ⚠️ 저장소에 직접 Godot을 돌리지 말라는
    경고를 넣었다.
- **[CLAUDE.md](./CLAUDE.md)** — 머리말을 "찾는 것 → 문서" 표로 바꿨다. 끝낸 일은
  지우지 말고 체크하라는 규칙, 기능을 바꾸면 그 기능 문서도 같이 보라는 규칙을 추가했다.
- **[backend/shop/README.md](./backend/shop/README.md)** — 네 군데가 뒤처져 있었다:
  "IAPManager/AdManager는 스텁"(2026-09-08에 실제 구현됨), "acknowledge/consume이 코드에
  없다"(클라이언트가 처리한다 — 순서 주의사항도 같이 옮겨 적음), "rate limit은 없다(TODO)"
  (`59ed6bb`에서 붙음), "`PACKAGE_NAME`이 아직 자리표시자"(`com.devsel.dailymosaic`로 채워짐).
- **[backend/leaderboard/README.md](./backend/leaderboard/README.md) / shop README** —
  두 파일에 똑같이 들어 있던 "계정 연결: **아직 클라이언트가 없다**"를 현재 상태로 바꿨다
  (클라이언트는 붙었고 충돌 선택 화면만 없음, 시크릿 확인법, 실기 미검증).
- **[docs/account-plan.md](./docs/account-plan.md)** — 상태 머리말과 8절 B단계 체크
  (6·7·8 완료, 9번만 남음). 6절의 "PGS 표시 이름을 쓰면 닉네임 검수 부담이 사라진다"에
  자체 검수 경로가 생겼다는 사실을 반영했다.
- **[기획안.md](./기획안.md)** — 맨 위에 **"2026-08-26 원본이고 사후 수정하지 않는다"**는
  안내와 이미 달라진 항목(Godot 4.5.1 → 4.6.1, 11절 미결정 Q-01~05는 전부 결론남)을
  덧붙였다. ⚠️ 본문 요구사항은 그대로 뒀다 — 당시 기록이라 고치면 이력이 사라진다.

**지우지 않은 것**: 버릴 만한 md는 없었다. `기획안.md`는 이력이라 남기고, 두 backend
README는 워커가 별개(D1도 별개)라 합치지 않았다. `THIRD_PARTY_NOTICES.md`와
`assets/legal/open_source_licenses.txt`도 역할이 다르다(개발자 판단 근거 vs 사용자 고지).


**2026-09-11 · 확인된 버그 일괄 수정 + 법적 고지 + Godot 헤드리스 검사 도입**

남은 일 B절 5건, A절 🔴 2건(법적 고지·닉네임 조치 경로), E절 1건(핀치 줌 안내)을
처리했다. 이번부터 이 PC에 있는 **Godot 4.7.2 헤드리스로 실제 컴파일·실행 검증**을
했다(`tools/godot-check.sh`, 아래). 그 과정에서 B절에 없던 버그 2건이 더 나왔다
(꾸미기 화면 파싱 실패, 데일리 제출 무한 대기).

⚠️ 검증은 데스크톱 헤드리스까지다. 터치 조작, 안드로이드 플러그인, 실기 레이아웃은
여전히 미검증.

- **[scripts/ui/ui_kit.gd](./scripts/ui/ui_kit.gd)** — [회귀 수정] ⚠️
  `apply_line_edit_style()` 복구. `bc08ede`에서 `_circle_texture`를 걷어낼 때 이
  함수까지 같이 지워졌는데 `customize.gd:708`이 여전히 부르고 있어서, **customize.gd
  전체가 파싱 오류로 로드되지 않았다**(= 꾸미기 탭이 열리지 않음). 정적 확인만 하던
  시기라 남은 일 목록에도 없던 문제다. 원본 그대로 되살렸다.

- **[scripts/puzzle/PuzzleGenerator.gd](./scripts/puzzle/PuzzleGenerator.gd)** —
  200회 다 실패하면 **`null`을 돌려준다.** 예전엔 마지막 시도를 그대로 반환했는데
  `_hide_clues()`를 건너뛰어 **단서가 전부 보이는 데다 논리 검증도 통과 못 한 판**이었다.
  ⚠️ 경고만 찍고 그 판을 내보내도록 되돌리지 말 것. 성공하는 시드는 전과 같은
  시도에서 멈추므로 **이미 나간 데일리 판의 모양은 바뀌지 않는다**(테스트로 확인).

- **[scripts/autoload/GameManager.gd](./scripts/autoload/GameManager.gd)**
  - ⚠️ **새 요청이 들어와도 이전 생성 스레드를 기다리지 않는다.** 예전엔
    `begin_new_game()`이 `wait_to_finish()`로 붙잡아서, 20x20 생성 중에 나갔다가 새
    게임을 누르면 그동안 메인 스레드가 멈췄다. 이제 스레드를 요청 id별로 들고 있다가
    끝난 뒤 거둔다(`_reap_generation_thread`). 낡은 결과는 원래 있던 `_generation_id`
    비교로 버린다. 테스트에서 연달아 세 번 요청해도 0ms에 반환, 낡은 20x20 스레드
    둘은 뒤에서 391프레임 동안 돌다 정리됐다.
  - 생성 실패(`null`) 처리: 일반 판은 원래 시드에서 결정적으로 뽑은 새 시드로 최대
    5번 더 만든다. 데일리는 전 세계가 같은 판이어야 하므로 **재시도하지 않고**
    `current_puzzle = null`로 `generation_finished`를 보낸다.

- **[scripts/ui/game.gd](./scripts/ui/game.gd)** — 생성 실패 시 로딩 오버레이를
  "퍼즐을 만들지 못했어요" + 홈으로 버튼으로 바꾼다(`_show_generation_failure`).
  빈 판이나 무한 로딩 대신 사실대로 알린다. 생성기를 강제로 실패시켜 화면에 뜨는
  것까지 확인했다.

- **[scripts/puzzle/PuzzleModel.gd](./scripts/puzzle/PuzzleModel.gd)** —
  `memo_colors`가 없거나 크기가 안 맞는 옛 세이브를 "메모 없음"(-1) 격자로 채운다.
  예전엔 빈 배열로 올려서 칸을 누르는 순간 `memo_colors[y][x]` 범위 밖 접근이 났다.
  남은 일에는 "SaveManager 필수 키에 추가"라고 적어뒀는데, 그러면 **진행 중이던 판을
  버리게 돼서** 대신 복구하는 쪽을 택했다. `seed_value`도 없으면 0으로 받는다.

- **[scripts/autoload/LeaderboardClient.gd](./scripts/autoload/LeaderboardClient.gd)** —
  `_refetch_token_for()` 두 가지.
  - ⚠️ **[새로 발견] 무한 대기.** GDScript 람다는 바깥 지역변수를 값으로 캡처해서,
    람다 안에서 `done = true`로 바꿔도 바깥 `while not done`에는 보이지 않았다.
    토큰이 없을 때(앱을 껐다 켜서 이어 푼 데일리) **제출이 영원히 끝나지 않고 순위에도
    안 올라갔다.** 결과를 Dictionary에 담게 고쳤다. 캡처 동작은 Godot으로 직접 확인.
  - 원래 알려져 있던 연결 누수: `CONNECT_ONE_SHOT` 둘 중 발화한 쪽만 풀리던 것을,
    끝난 뒤 둘 다 직접 끊도록 바꿨다.

- **[backend/leaderboard/src/index.js](./backend/leaderboard/src/index.js)**
  - `MAX_NICKNAME_LEN` 20 → **12**(클라이언트와 같게). API를 직접 치면 20자가 들어가
    순위 줄이 밀렸다. 이미 들어간 13자 이상 닉네임은 그대로 남는다.
  - **닉네임 잠금.** 신고를 검수해 SQL로 닉네임을 바꿔도, 데일리 점수는 날짜마다 새
    행이라 **다음 날 같은 닉네임이 다시 올라왔다.** `nickname_locks`에 있는 uid(또는 그
    uid를 흡수한 계정 — `linked_devices`)의 제출은 `LOCKED_NICKNAME`으로 저장한다.
    잠금 조회가 실패하면(표가 아직 없음) 잠기지 않은 것으로 보고 제출은 받는다.
  - ⚠️ **배포 전 `npm run db:init`을 먼저**(표 추가). 순서가 바뀌어도 제출은 되지만
    잠금이 먹지 않는다. Node가 없는 환경이라 **JS는 실행 검증하지 못했다.**
    → **2026-09-12 배포 완료**(소유자). 실제 제출로 12자 제한·잠금이 도는지는 아직
    확인 전이다.

- **[backend/leaderboard/schema.sql](./backend/leaderboard/schema.sql)** —
  `nickname_locks` 표 추가. **[backend/leaderboard/README.md](./backend/leaderboard/README.md)** —
  검수 절차에 잠금·해제 쿼리 추가.

- **[scripts/ui/settings.gd](./scripts/ui/settings.gd)** — 법적 고지 두 줄 추가
  (Play 심사 필수). 개인정보처리방침은 `PRIVACY_POLICY_URL`이 비어 있으면 "준비 중"만
  표시한다(버튼 없음 — 되는 척하지 않는다).

- **[scripts/ui/licenses.gd](./scripts/ui/licenses.gd) · [scenes/Licenses.tscn](./scenes/Licenses.tscn) 신설** —
  오픈소스 라이선스 화면. 우리가 넣은 것은 `assets/legal/open_source_licenses.txt`에서,
  Godot 엔진과 엔진 내장 서드파티는 `Engine.get_license_info()` 등으로 읽는다(엔진을
  올리면 목록이 저절로 따라간다). 섹션은 접힌 채 시작하고 펼칠 때 처음 한 번만 본문을
  만든다(엔진 쪽이 수천 줄). 라이선스 원문의 70자 강제 줄바꿈은 문단 안에서만 이어
  붙인다 — 글자는 바꾸지 않는다.

- **[assets/legal/open_source_licenses.txt](./assets/legal/open_source_licenses.txt) 신설** —
  라이선스 전문은 손으로 옮기지 않고 원본에서 가져왔다: 플러그인 둘은 `addons/*/LICENSE`,
  Billing은 GitHub 저장소의 LICENSE, OFL은 github.com/notofonts/noto-cjk 의 LICENSE.
  폰트 저작권 줄은 폰트 파일의 name 테이블에서 읽었다.

- **[export_presets.cfg](./export_presets.cfg)** — ⚠️ `include_filter="assets/legal/*"`.
  `.txt`는 Godot 리소스가 아니라 기본 내보내기에서 빠진다. **지우면 APK의 라이선스
  화면이 "고지 파일을 읽지 못했습니다"로 빈다.** (내보내기 템플릿으로 실제 APK를
  뽑아 확인하지는 못했다.)

- **[THIRD_PARTY_NOTICES.md](./THIRD_PARTY_NOTICES.md)** — 빠져 있던 플러그인 3종과
  글꼴을 추가하고, 앱 화면용 파일과의 역할 분담을 적었다. ⚠️ **`handwriting.ttf`는
  Noto가 아니라 KOTRA 손글씨체였다**(name 테이블 확인). README가 "Noto 계열"이라고
  적어둔 건 틀렸다. **상업적 사용 가능은 2026-09-12에 확인했다**(소유자 확인) — 저작권
  표시는 앱 고지에 유지한다.

- **[docs/privacy-policy.md](./docs/privacy-policy.md) 신설** — 개인정보처리방침 **초안**.
  `schema.sql`과 클라이언트 코드가 실제로 보내고 저장하는 값만 기준으로 적었다.
  운영자 정보·시행일·"확인 필요" 항목을 채워 웹에 올려야 쓸 수 있다. 법률 자문 아님.

- **[scripts/ui/tutorial.gd](./scripts/ui/tutorial.gd)** — 5번째 장 "확대와 이동" 추가
  (6장). 핀치 줌·팬이 구현돼 있었지만 어디에도 안내가 없었다. 되돌리는 방법 문구는
  `game.gd`의 동작(최소 배율에서 손을 떼면 1배율·원위치)에 맞췄다 — 한쪽을 바꾸면
  같이 고칠 것.

- **[tools/godot-check.sh](./tools/godot-check.sh) · `tools/godot_check/` 신설** —
  임시 복사본에서 Godot 헤드리스로 전 스크립트 컴파일 + 퍼즐 테스트 + 생성 스레드
  테스트. ⚠️ **저장소에 대고 Godot을 직접 돌리지 않는다** — 4.7로 열면
  `project.godot`의 `config/features`가 `"4.7"`로 다시 써지는 걸 확인했다.
  `tools/.gdignore`로 내보내기에서 뺐다. F절의 "테스트가 하나도 없다"의 첫걸음이다.

- **[CLAUDE.md](./CLAUDE.md)** — "Godot이 설치돼 있지 않다" → 검사 스크립트 사용법으로
  교체. GDScript 람다 캡처 함정 추가.

- **[README.md](./README.md)** — 생성 실패 처리, 핀치 줌 복귀 조건(예전 서술 "배율 ≈1배"는
  실제 코드와 달랐다 — 최소 배율 0.6에서 손을 뗄 때다), 법적 고지, 폰트 출처, 그리고
  플러그인 연동 뒤에도 "스텁"이라고 적혀 있던 곳들을 고쳤다.


**2026-09-08 · Play Billing 연동 — IAPManager 스텁을 실제 구현으로**

플러그인은 [godot-sdk-integrations/godot-google-play-billing](https://github.com/godot-sdk-integrations/godot-google-play-billing)
**v3.3.0**(`addons/GodotGooglePlayBilling/`). PGS와 같은 조직이고 Godot 4.6.1을
명시적으로 지원하며, 무엇보다 `consume_purchase()`가 있다 — 아래 3일 환불 문제를
클라이언트에서 닫을 수 있는 이유다.

- **[scripts/autoload/IAPManager.gd](./scripts/autoload/IAPManager.gd)** — 스텁을
  실제 구현으로 교체.
  - ⚠️ **재화는 여전히 서버 검증 뒤에만 지급된다.** 이 매니저는 구매 흐름을 띄우고
    `purchase_token`을 넘기는 것까지만 한다. 위조 영수증으로 무한 재화를 만들 수
    있어서다. **여기서 픽을 직접 더하도록 고치지 말 것.**
  - ⚠️ **소비(consume)는 서버 검증이 성공한 뒤에만 한다.** README가 경고한
    "3일 안에 acknowledge 안 하면 자동 환불" 문제를 여기서 닫았다.
    `consume_purchase()`가 확인을 겸하므로 하나로 둘 다 해결된다. 순서가 핵심이다:
    - 검증 **전에** 소비하면 → 서버엔 기록이 없는데 구매만 사라진다(돈 받고 안 준 것).
    - 검증 **후에도** 소비 안 하면 → 3일 뒤 자동 환불(준 재화만큼 손해).
    - 검증에 **실패하면 일부러 소비하지 않는다** — 다음 실행의 `query_purchases`가
      다시 집어와 재검증한다. 서버는 같은 `purchase_token`을 `already_processed`로
      처리하므로 중복 지급도 없다.
  - ⚠️ **끊긴 구매 복구.** 결제는 됐는데 검증/소비 전에 앱이 죽으면 그 구매는
    어디에도 반영되지 않은 채 3일 뒤 환불된다 — 사용자는 "돈은 나갔는데 픽이 없다"를
    겪는다. 연결될 때마다 `query_purchases(INAPP)`로 미처리 구매를 훑어 다시 검증에
    태운다. 이때는 상점 화면이 떠 있지 않으므로(`shop.gd`는 화면이 열려 있을 때만
    연결한다) `purchase_succeeded`를 emit하지 않고 **여기서 직접**
    `ShopClient.verify_purchase()`를 부른다.
  - ⚠️ **`PENDING` 구매는 처리하지 않는다.** 편의점 현금결제 등 아직 결제가 끝나지
    않은 상태다. 여기서 지급에 태우면 돈을 안 낸 구매로 재화가 나간다.
    `PURCHASED`만 처리한다.
  - `set_obfuscated_account_id(SettingsManager.uid)`를 구매 직전에 넣는다.
    구글의 사기 탐지에 쓰이는 값이다.

- **[project.godot](./project.godot)** — ⚠️ **`IAPManager`를 `ShopClient` 뒤로 옮겼다.**
  `_ready()`에서 `ShopClient.purchase_verified`에 연결하는데, 오토로드는 등록된
  순서대로 하나씩 올라오므로 앞에 있으면 그 시점에 `ShopClient` 노드가 아직 없어
  터진다(`AdManager`가 같은 이유로 이미 뒤에 있다). **다시 앞으로 옮기지 말 것.**

- **[scripts/ui/shop.gd](./scripts/ui/shop.gd)** — 결제 실패 문구를 사유별로 나눴다.
  예전엔 어떤 실패든 "준비 중"이라 사용자가 뭘 해야 할지 알 수 없었다.
  **`user_canceled`는 아무 말도 하지 않는다** — 사용자가 스스로 닫은 것이라 토스트를
  띄우면 실패를 통보받은 것처럼 느껴진다.

**아직 안 된 것 (이게 없으면 결제가 안 된다):**
1. **결제 프로필**(Play Console → 설정) — 심사에 며칠~몇 주 걸린다.
2. **인앱 상품 5개 등록.** 상품 ID는 `backend/shop/README.md`의 표와 정확히 같아야
   하고, `ad_removal_30d`도 **소모성**이어야 한다.
3. **릴리스 키스토어로 서명한 AAB를 내부 테스트 트랙에 업로드.** 상품 메뉴가 열리는
   조건이고, 결제 흐름도 트랙에 올린 빌드에서만 동작한다(로컬 디버그 APK로는 결제창이
   뜨지 않는다). 키스토어는 `C:\Users\kts64\keystores\`에 만들었고 비밀번호는
   `GODOT_ANDROID_KEYSTORE_RELEASE_*` 환경변수로 넣어 `export_presets.cfg`에 남지
   않게 했다.
4. Play Console → 설정 → **라이선스 테스트**에 테스트 계정 등록(실제 청구 없이 테스트).

⚠️ **런타임 미검증** — 이 환경에 Godot이 없다(CLAUDE.md). 정적으로 확인한 것은
`BillingClient`의 메서드·시그널·enum이 실제로 애드온에 존재하는지, 시그널이 넘기는
Dictionary 키(`response_code`/`purchases`/`purchase_token`/`product_ids`/
`purchase_state`)가 공식 문서와 맞는지, 오토로드 순서, 들여쓰기까지다.


**2026-09-08 · AdMob 연동 — 스텁을 실제 구현으로**

플러그인은 [poingstudios/godot-admob-plugin](https://github.com/poingstudios/godot-admob-plugin)
**v5.0.0**(`addons/admob/`). 고른 이유는 셋이다:

- Godot **4.6.1**용 안드로이드 템플릿이 릴리스에 있다.
- **SSV `custom_data`를 지원한다**(`ServerSideVerificationOptions`). 우리 서버가
  지급 대상을 아는 유일한 경로라 이게 없으면 후보에서 탈락이다.
- ⚠️ **순정 안드로이드 빌드 템플릿 위에 얹힌다.** 템플릿을 갈아끼우는 AdMob
  플러그인도 있는데, 그런 걸 쓰면 같은 템플릿을 쓰는 **PGS 플러그인이 깨진다.**
  플러그인을 바꿀 일이 생기면 이 조건을 먼저 확인할 것.

- **[scripts/autoload/AdManager.gd](./scripts/autoload/AdManager.gd)** — 스텁을
  실제 구현으로 교체. 페이싱(adcount)·이용권 캐시 로직은 그대로 두고 광고를
  띄우는 부분만 바꿨다.
  - ⚠️ **`on_user_earned_reward`에서 픽을 직접 더하지 않는다.** 클라이언트가 "광고
    봤다"고 보고하는 걸 믿으면 조작이 너무 쉬워서, 지급은 AdMob이 서버로 직접
    호출하는 SSV에서만 이뤄진다. 이 매니저는 "끝까지 봤다"는 신호만 올리고 잔액은
    `shop.gd`가 3초 뒤 서버에 다시 물어 반영한다. **여기서 픽을 더하도록 고치면
    `a3e1d45`에서 막아둔 재화 조작 구멍이 그대로 다시 열린다.**
  - ⚠️ **광고를 띄우기 직전 `custom_data`에 `SettingsManager.uid`를 싣는다.** 서버가
    지급 대상을 아는 방법이 이것뿐이다(`handleAdmobSsv`). 빠뜨리면 광고는 정상으로
    보이는데 픽만 안 들어오고 서버엔 `missing_custom_data`만 남는다. 계정에
    연결됐으면 이 값이 계정 id, 아니면 기기 uid다 — 계산 속성이라 자동으로 맞는다.
  - 닫힘/실패 콜백에서 반드시 `destroy()`를 부른다. 안 하면 네이티브 메모리가 샌다.
  - 광고는 **미리 받아둔다**(초기화 직후 + 닫힐 때마다). 버튼을 누른 뒤 로드하면
    몇 초를 기다려야 한다. 아직 안 받아졌으면 기다리게 하지 않고 `not_ready`로
    끝내고 다시 받아둔다 — 기다리게 하면 사용자는 버튼이 먹통이 된 걸로 본다.
  - ⚠️ `TEST_DEVICE_IDS`에 **개발 기기를 반드시 넣을 것.** 자기 앱의 실제 광고를
    보거나 누르면 무효 트래픽으로 **AdMob 계정이 정지될 수 있다.** 구글이 공개한
    테스트 *광고 단위*를 쓰는 방법도 있지만, 그 단위는 구글 것이라 **우리 SSV
    콜백 URL이 등록돼 있지 않아 픽이 지급되지 않는다** — 그래서 우리 광고 단위 +
    테스트 기기 등록 쪽을 쓴다.

- **[scripts/ui/shop.gd](./scripts/ui/shop.gd) /
  [scripts/ui/game_over.gd](./scripts/ui/game_over.gd)** — 광고 실패 문구를 사유별로
  나눴다(`_ad_failure_message`). 예전엔 어떤 실패든 "준비 중"이라고 했는데, 플러그인을
  붙인 뒤로는 그게 거짓말이 된다 — 광고가 아직 안 불러와진 것뿐인 경우와 정말로
  기능이 없는 경우를 사용자가 구분할 수 없다.

- **[project.godot](./project.godot)** — AdMob 플러그인 활성화.

광고 단위 ID 두 개(`AdManager`)와 앱 ID(`project.godot`의
`admob/general/android/app_id`)를 넣었다.
⚠️ **앱 ID를 안 넣으면 구글 테스트 앱 ID가 기본값으로 그대로 나간다** —
플러그인의 기본값이 `ca-app-pub-3940256099942544~3347511713`이라 비워두면
조용히 남의 테스트 ID로 빌드된다.

**아직 안 된 것:**
1. ⚠️ `AdManager.TEST_DEVICE_IDS`가 비어 있다. **자기 앱의 실제 광고를 보거나
   누르면 무효 트래픽으로 AdMob 계정이 정지될 수 있다.** 앱을 한 번 실행하면
   logcat에 기기 ID가 찍히니 그걸 넣고 테스트할 것.
2. EEA 사용자용 **UMP 동의 화면**(GDPR)이 없다. AdMob 정책상 필요하다.

⚠️ **런타임 미검증** — 이 환경에 Godot이 없다(CLAUDE.md). 정적으로 확인한 것은
플러그인 클래스 17개가 실제로 `addons/admob/gdscript/`에 존재하는지, 메서드
시그니처(`RewardedAdLoader.load`, `RewardedAd.set_server_side_verification_options`,
`InterstitialAd.show`, `RequestConfiguration.test_device_ids`)가 맞는지, 들여쓰기가
탭인지까지다.


**2026-09-08 · 계정 시스템 B단계 (1~3): 신원 분리 + 자동 로그인 + 설정 화면**

[docs/account-plan.md](./docs/account-plan.md) 8절 B의 6·7·8번. 충돌 선택 화면(9번)은
아직이다 — 무엇을 어떻게 보여줄지 정해야 해서 따로 뺐다.

⚠️ **런타임 미검증.** 이 환경에 Godot이 없어서 파서/실행으로 확인할 수 없었다
(CLAUDE.md). 정적으로 확인한 것은 참조 해석, 들여쓰기(탭), match 분기 전부 return,
플러그인 API 시그니처(`addons/GodotPlayGameServices/scripts/sign_in/sign_in_client.gd`
원문 대조)까지다. **실기에서 반드시 확인할 것.**

- **[scripts/autoload/SettingsManager.gd](./scripts/autoload/SettingsManager.gd)** —
  `uid` 하나를 `device_uid` / `account_id` 둘로 나눴다.
  - `uid`는 **계산 속성**으로 남겼다(`account_id`가 있으면 그것, 없으면 `device_uid`).
    덕분에 서버를 부르는 20여 군데(ShopClient/LeaderboardClient/AdManager/
    customize.gd)를 **한 줄도 고치지 않았다** — 설계 5절의 "서버 코드는 바뀔 게
    없다"를 클라이언트에도 그대로 적용한 것이다. setter가 없어 읽기 전용이다.
  - ⚠️ **옛 세이브 마이그레이션이 이 변경에서 제일 위험한 부분이다.** 계정 분리 전
    `profile/uid`가 곧 그 기기의 신원이고, 서버의 픽 잔액·구매 기록이 전부 거기
    묶여 있다. 새로 발급하면 **기존 사용자의 재화에 다시는 닿지 못한다.** 그래서
    `device_uid`가 비면 옛 `profile/uid`를 그대로 넘겨받는다.
  - 저장할 때 옛 키 `profile/uid`도 계속 같이 쓴다. 지우면 이 버전을 한 번 켠 뒤
    예전 빌드로 되돌렸을 때 uid를 못 찾아 새로 발급한다 — **지우지 말 것.**

- **[scripts/autoload/AccountManager.gd](./scripts/autoload/AccountManager.gd) 신설** —
  자동 로그인 → auth code → 양쪽 워커에 `POST /link-account`.
  - ⚠️ **클라이언트는 player ID를 서버에 보내지 않는다.** PGS가 준 auth code만
    보낸다(설계 4-1절). 지름길로 player ID를 읽어 보내게 고치면 남의 ID를 적어
    보내 그 계정의 픽을 쓸 수 있는 구멍이 열린다. **되살리지 말 것.**
  - **auth code는 1회용이라 워커마다 새로 받는다.** shop → leaderboard 순으로
    코드를 새로 요청해가며 순차 호출한다.
  - ⚠️ **양쪽이 모두 `linked`일 때만 `account_id`로 갈아탄다.** 한쪽만 연결된
    상태에서 갈아타면, 아직 연결 안 된 워커에는 계정 id로 물어보게 돼서 **사용자가
    동의한 적 없는 남의 계정 잔액·기록이 화면에 뜬다.**
  - 충돌 요약은 워커마다 자기 것만 온다(shop: `pix`/`owned_items`, leaderboard:
    `clears`/`best_seconds`). 교차 DB 조회가 안 되는 게 4-2절의 전제라, 합치는 건
    이쪽 몫이다.
  - `WEB_CLIENT_ID`가 비어 있으면 로그인을 **아예 시도하지 않는다**(`UNAVAILABLE`).
    BASE_URL이 비면 조용히 요청을 안 보내는 두 클라이언트와 같은 태도다.
  - 충돌 해소 중 실패하면 `SIGNED_OUT`이 아니라 **`CONFLICT`로 되돌린다.** `state`로
    판단하면 안 된다 — `_begin_link`가 이미 `WORKING`으로 바꿔놔서, 그러면 사용자가
    고르던 화면과 양쪽 요약이 통째로 사라진다.

- **[scripts/autoload/ShopClient.gd](./scripts/autoload/ShopClient.gd) /
  [scripts/autoload/LeaderboardClient.gd](./scripts/autoload/LeaderboardClient.gd)** —
  `invalidate_identity_caches()` 추가. 신원이 바뀌면 uid에 묶인 캐시를 전부 버린다.
  - ⚠️ **값만 지우고 타임스탬프를 안 지우면 더 나쁘다** — 캐시 창(10분)이 아직 살아
    있어서 다시 묻지 않고, 화면이 10분 동안 `—`로 남는다. 반드시 같이 지운다.
  - 보상/제출 토큰도 버린다. 서버가 **uid를 payload에 박아** 서명한 값이라, 기기
    uid로 받은 토큰은 계정 id로 쓰면 검증에 실패한다.

- **[project.godot](./project.godot)** — `AccountManager` autoload 등록.
  ⚠️ **`GodotPlayGameServices` 뒤에 둬야 한다** — `_ready()`에서 그 autoload와
  SettingsManager/ShopClient/LeaderboardClient를 바로 쓴다.

- **[scripts/ui/settings.gd](./scripts/ui/settings.gd)** — "구글 계정 연결" 줄 추가.
  상태별로 문구가 다르고, 미설정이면 **"준비 중"으로 정직하게** 끝낸다(버튼 없음).
  로그인은 선택이지 관문이 아니라 재촉하거나 겁주지 않는다. 상태는 툴팁이 아니라
  화면에 글자로 그린다(안드로이드에서 `tooltip_text`는 아예 안 뜬다).

`AccountManager.WEB_CLIENT_ID`에 Play Console의 **게임 서버(웹 애플리케이션)**
클라이언트 ID를 넣었다. 이 값은 비밀이 아니라 앱에 박히는 값이다 — 실제 교환에
쓰는 시크릿은 서버 `wrangler secret`(`PGS_OAUTH_CLIENT_SECRET`)에만 있다.
⚠️ **Android 클라이언트 ID가 아니라 웹 쪽이어야 한다.** 서버가 그 짝으로 교환한다.


**2026-09-08 · PGS 플러그인 설치 — B단계 전제조건 전부 완료**

- **`addons/GodotPlayGameServices/`** — [godot-play-game-services](https://github.com/godot-sdk-integrations/godot-play-game-services)
  **v3.4.0** 설치. `.aar` 바이너리 포함 383KB인데 **저장소에 커밋한다** — 특정
  릴리스 버전에 빌드가 묶여 있어서, 나중에 받으면 버전이 달라져 재현이 깨진다.
- **[project.godot](./project.godot)** — `editor_plugins`에 플러그인 활성화.
- **[export_presets.cfg](./export_presets.cfg)** — `godot_play_game_services/game_id`에
  PGS 프로젝트 ID `797135415063` 입력.

⚠️ **`android/build/res/values/strings.xml`을 손으로 만들지 말 것.** 플러그인의
`export_plugin.gd`가 내보내기할 때마다 위 `game_id`를 읽어서 자동 생성한다
(`_export_begin`). `android/build/`는 `.gitignore` 대상이라 추적되지 않지만, 매
내보내기마다 다시 만들어지므로 문제되지 않는다. 손으로 만들어두면 오히려 다음
내보내기 때 덮어써진다.

이걸로 [docs/account-plan.md](./docs/account-plan.md) **7절 전제조건 4개가 전부
끝났다** — Gradle 빌드 전환, (JDK 17은 불필요로 판명), PGS 구성 + SHA-1 등록,
플러그인 설치. **B단계(클라이언트) 시작 가능.**


**2026-09-08 · Gradle 빌드로 전환 (플러그인 사전작업)**

PGS·AdMob·Play Billing 플러그인은 전부 Gradle 빌드에서만 동작한다
([docs/account-plan.md](./docs/account-plan.md) 7절). B단계를 시작하려면 먼저 이걸
켜야 해서 전환했다.

- **[export_presets.cfg](./export_presets.cfg)** — `gradle_build/use_gradle_build`를
  `false` → **`true`**. 이제 미리 빌드된 APK 템플릿에 얹는 게 아니라 프로젝트 안
  `android/`에서 Gradle이 직접 빌드한다.
- **`android/`** — 안드로이드 빌드 템플릿 설치. `.gitignore`가 `android/build/`와
  `android/.gradle/`를 이미 제외하고 있어서 실제로 커밋되는 건 `.build_version`
  한 줄뿐이다(엔진/템플릿 버전 불일치 감지용이라 커밋해야 한다).
- **[docs/account-plan.md](./docs/account-plan.md) 7절 정정** — ⚠️ **JDK 17은 설치할
  필요가 없었다.** 문서에 "Gradle 빌드는 17을 요구한다"고 적어뒀지만, Android
  Studio가 번들한 **JBR 21**로 그대로 빌드된다(`android_debug.apk` 생성 확인).
  에디터 설정의 `export/android/java_sdk_path`가 이미 그 JBR을 가리키고 있어서다.
  **JDK 18로 바꾸지 말 것** — LTS가 아니라 AGP가 안 받는다.

참고로 이전까지 실기 테스트가 되던 건 **내보내기 템플릿**(미리 빌드된 엔진
바이너리) 덕분이고, 그 경로는 JDK를 아예 거치지 않는다. **안드로이드 빌드 템플릿**과는
다른 물건이다 — 이름이 비슷해서 헷갈린다.


---

## 2026-09-07 · 커밋 `ab687c8` ~ `38b8790` — 계정 시스템 설계

- **[docs/account-plan.md](./docs/account-plan.md) 신설.** 남은 일 A절의 🔴 "계정
  시스템이 없다"에 대한 설계다. (A단계 서버 구현은 위 항목 참고 — 이 글을 쓸 당시엔 코드가 없었다.)
- 핵심 판단 셋:
  - **문제는 클라우드 세이브가 아니라 신원이 기기에 묶여 있는 것.** 픽·구매 기록은
    이미 D1에 안전한데, 그 행에 접근할 열쇠(`uid`)가 `user://settings.cfg`에만 있다.
    재설치하면 데이터는 남고 주인만 사라진다.
  - **픽·소유 항목을 PGS Snapshot에 넣지 않는다.** Snapshot은 클라이언트가 쓰고
    사용자 Drive에 사는 데이터라 위조가 쉽다. 돈이 걸린 값은 D1 서버 권위를 유지하고,
    Snapshot에는 위조돼도 손해가 없는 것(설정·통계·진행 중 퍼즐)만 올린다.
    `a3e1d45`(재화/순위 조작 구멍 차단)와 같은 방향이다.
  - **계정 연결 시 병합하지 않고, 충돌하면 사용자가 고른다.** 병합은 테이블마다
    규칙이 달라(잔액은 합, 소유 항목은 합집합, 순위는 더 좋은 기록…) 하나만 틀려도
    재화가 새고, **기기 N대에서 무료 일일 보상을 모아 한 계정으로 합치는 어뷰징
    경로**가 열린다. 그래서 빈 계정이면 입양하고, 계정에 데이터가 있으면 **서버가
    양쪽 요약(픽/소유 항목 수/클리어 수/최고 기록)만 돌려주고 멈춘다** — 사용자가
    고르기 전에는 **아무것도 쓰지 않는다.**
  - ⚠️ **어느 쪽을 골라도 아무것도 지우지 않는다.** "버린다"는 건 삭제가 아니라
    가리키지 않는 것이고, 진 쪽의 행은 원래 uid 아래 그대로 남는다 — 로그아웃하면
    기기 데이터가 다시 보인다. 그리고 **"기기 데이터로 계정 덮어쓰기"는 아예 넣지
    않는다.** 계정 쪽에 실제 결제로 산 것이 있으면 돈을 지우는 조작이 되기 때문이다.
    되돌릴 수 없는 파괴적 선택은 사용자에게 물어서도 안 된다.
- ⚠️ **서버는 클라이언트가 보낸 player ID를 믿으면 안 된다.** auth code를 받아
  서버가 Google과 직접 교환해 검증한 ID만 쓴다. 그러지 않으면 남의 ID를 적어 보내
  그 계정의 픽을 쓸 수 있다.
- 기존 테이블의 `uid` 컬럼은 이름도 구조도 **그대로 둔다**(그 자리에 계정 id가 들어갈
  뿐). 스키마 변경이 없어 배포가 안전하다.
- **"구글 쪽으로 넘겨 서버 비용을 줄일 수 있나"도 같이 따져 6절에 적었다. 결론은
  줄일 비용이 없다** — 캐시를 넣은 뒤 사용자당 하루 25~35 요청이라 Cloudflare 무료
  한도(요청 10만/일) 기준 **일일 활성 사용자 3,300명까지 무료**다.
  - Snapshot(설정·통계·진행 중 퍼즐)은 어차피 구글이 무료로 들어주고, 이미 계획에 있다.
  - **PGS 리더보드로 교체는 권하지 않는다.** 이 게임은 UTC 날짜별 판을 7일까지
    넘겨보는 구조인데 PGS 리더보드는 Play Console에 미리 만드는 고정 목록이라
    **날짜마다 만들 수 없고**, 클라이언트가 점수를 올리는 구조라 서버 발급 1회용
    토큰으로 막아둔 조작 방지(`a3e1d45`, `dcee7c1`)를 통째로 버리게 된다.
  - 다만 **표시 이름만 PGS 것을 빌려 쓰는 절충**은 검토할 만하다 — 그러면 A절의
    🔴 "닉네임 신고를 처리할 경로가 없다"가 사라진다(검수를 구글이 한다).

## 2026-09-07 · 커밋 `e8e179e` — 계정 시스템 A단계(서버) 구현

[docs/account-plan.md](./docs/account-plan.md) 8절 A단계. **클라이언트(Godot)는
건드리지 않았다** — PGS 플러그인·Gradle 빌드·JDK 17이 아직 없어서 B단계는 시작
못 한다. 서버만 먼저 세워둔 것이다.

- **[backend/shop/schema.sql](./backend/shop/schema.sql) /
  [backend/leaderboard/schema.sql](./backend/leaderboard/schema.sql)** — `linked_devices`
  표와 `idx_linked_devices_account` 인덱스 추가(설계 4-2절).
  - `device_uid`가 PRIMARY KEY다. **이 제약이 `/link-account` 멱등성의 근거**라
    바꾸지 말 것 — 같은 기기를 두 번 연결해도 두 번 처리되지 않는다.
  - `outcome`은 `'adopted'`(계정이 비어서 기기 행을 옮김) 또는
    `'discarded'`(계정에 데이터가 있어 사용자가 계정 쪽을 골랐고, 기기 행은
    **그대로 남겨둠**) 둘 중 하나.
  - 두 D1은 별개라 교차 트랜잭션이 안 된다. 그래서 **같은 표를 양쪽에 두고 각자
    독립적으로 판단한다** — 한쪽이 `adopted`, 다른 쪽이 `discarded`인 상태가
    정상적으로 존재할 수 있다.
  - 기존 테이블의 `uid` 컬럼은 **이름도 구조도 그대로 뒀다.** 연결 후 그 자리에
    계정 id가 들어갈 뿐이라 스키마 변경 없이 배포된다.

- **[backend/shop/src/index.js](./backend/shop/src/index.js) /
  [backend/leaderboard/src/index.js](./backend/leaderboard/src/index.js)** —
  `verifiedAccountId()`와 `POST /link-account`(`handleLinkAccount`) 신설.
  - ⚠️ **클라이언트가 보낸 player ID는 어디서도 읽지 않는다**(설계 4-1절). 요청에는
    `auth_code`만 받고, 서버가 `oauth2.googleapis.com/token` →
    `games.googleapis.com/games/v1/players/me`로 직접 교환해 얻은 `playerId`만 쓴다.
    클라이언트 말을 믿으면 남의 ID를 적어 보내 그 계정의 픽을 쓸 수 있다.
    **이 검증을 우회하는 지름길(요청 본문의 player ID/account_id 사용)을 넣지 말 것.**
  - 계정 id는 `g:` + playerId 형태로 기존 `uid` 컬럼에 들어간다. **이 접두사는
    저장되는 값의 일부라 바꾸면 기존 연결이 전부 깨진다.** 양쪽 워커가 같은 값을
    써야 클라이언트가 하나의 uid로 두 워커를 부를 수 있다.
  - 시크릿은 `PGS_OAUTH_CLIENT_ID` / `PGS_OAUTH_CLIENT_SECRET` 둘 다
    `wrangler secret put`으로 넣는다(평문 vars 금지 —
    [backend/*/wrangler.toml](./backend/shop/wrangler.toml)에 주석으로 적어뒀다).
    client_id 자체는 비밀이 아니지만 **자리표시자를 커밋해두면 그대로 배포될 수
    있어서** 같이 시크릿으로 뒀다. 둘 중 하나라도 비면 `503
    account_linking_unconfigured`로 정직하게 거절한다(0이나 성공인 척하지 않는다).
  - 처리 순서: 검증 → `linked_devices` 조회(있으면 **쓰기 없이** 기록된 값 반환) →
    계정 데이터 유무 → 비었으면 입양 / 있으면 충돌.
  - ⚠️ **충돌 시에는 정말로 아무것도 쓰지 않는다.** `status:"conflict"`와 양쪽 요약만
    돌려준다. shop은 `{pix, owned_items}`, leaderboard는 `{clears, best_seconds}` —
    **각 워커가 자기 DB 것만 돌려주므로 충돌 화면은 두 응답을 합쳐서 보여줘야 한다.**
    기록이 없을 때 `best_seconds`는 0이 아니라 `null`이다(0으로 주면 "0초에 깼다"는
    거짓말이 된다).
  - ⚠️ **`choice`는 `"account"`만 받는다. "기기 데이터로 계정 덮어쓰기"는 일부러
    만들지 않았고(`400 unsupported_choice`), 되살리지 말 것** — 계정 쪽에 실제
    결제로 산 것이 있으면 돈을 지우는 조작이 된다(설계 4-3절).
  - ⚠️ **어느 쪽을 골라도 행을 지우지 않는다.** `choice:"account"`는
    `linked_devices`에 한 줄 쓰는 게 전부고 기기 행은 건드리지 않는다 — 진 쪽이
    원래 uid 아래 남아 있어야 로그아웃으로 되돌릴 수 있다.
  - 입양은 D1 `batch()`(단일 트랜잭션)로 UPDATE들과 `linked_devices` INSERT를 **같이**
    실행한다. "행은 옮겼는데 연결 기록이 없다"(또는 그 반대)를 만들지 않기 위해서다.
  - 입양에 `UPDATE OR IGNORE`를 쓴다. 설계 문서는 "`INSERT OR IGNORE` + **남은 행
    삭제**"를 적어뒀지만 **그 '삭제'는 쓰지 않았다** — 같은 문서 4-3절의 "아무것도
    지우지 않는다" 원칙과 정면으로 어긋나기 때문이다. `scores`의
    `UNIQUE(uid, puzzle_date, difficulty)`나 `owned_items`/`daily_rewards` 등의
    PK에 걸려 못 옮긴 행이 생기면 **기기 uid 아래 그대로 남기고**, 남은 행 수를
    응답의 `leftover_device_rows`로 올려보내 조용히 묻히지 않게 한다.
  - 멱등 조회를 **Google 검증 뒤에** 한다. 순서를 뒤집으면 남의 폰에 자기 구글
    계정으로 로그인해서 그 폰에 기록된 `account_id`를 받아갈 수 있다. 기록된 계정과
    방금 검증된 계정이 다르면 `409 device_linked_to_other_account`로 막는다.
    **이 순서를 바꾸지 말 것.**
  - 요청 한도는 양쪽 다 **STRICT**(10회/60초) — 재화가 걸린 쓰기이고 Google 호출까지
    나간다(설계 4-4절).

- **[backend/shop/README.md](./backend/shop/README.md) /
  [backend/leaderboard/README.md](./backend/leaderboard/README.md)** — "계정 연결" 절 추가.
  응답 4종, 오류 6종, **워커마다 새 auth code가 필요하다는 점**(auth code는 1회용이라
  충돌 후 `choice`를 실어 다시 부를 때도 새로 받아야 한다), 알려진 한계(계정 갈아타기
  `409`, 계정 삭제 경로 없음)를 적었다.

- **검증**: `wrangler d1 execute --local`로 양쪽 DB에 시나리오를 직접 돌렸다 —
  미연결 / 빈 계정 입양(shop 10행·leaderboard 5행이 전부 이동, leftover 0) /
  데이터 있는 계정 충돌(요약만 반환, census가 호출 전후 동일) / `choice:"account"`
  확정(기기 행 그대로 보존) / **`scores` UNIQUE 충돌 방어**(같은 (날짜, 난이도)
  기록이 양쪽에 있는 상태에서 `UPDATE OR IGNORE`가 에러 없이 통과하고, 계정 기록은
  보존되며 못 옮긴 기기 행이 지워지지 않음).
  ⚠️ **Google 토큰 교환 경로(`verifiedAccountId`)는 여전히 실행해본 적이 없다.**
  아래대로 PGS 구성과 시크릿은 들어갔지만, 실제 auth code는 클라이언트(B단계)가
  있어야 만들 수 있다. **B단계에서 실기로 반드시 재검증할 것.**

- **배포·구성 (2026-09-07, 같은 날 사람이 직접)** — 양쪽 D1에 스키마 적용, Play
  Console PGS 구성, `PGS_OAUTH_CLIENT_ID`/`PGS_OAUTH_CLIENT_SECRET`을 양쪽 워커에
  등록, 양쪽 배포까지 끝냈다. 등록된 내용(프로젝트 이름, Android 자격증명이 두 개인
  이유, 테스터 목록이 두 군데인 것)은 [docs/account-plan.md](./docs/account-plan.md)
  **7-1절**에 적어뒀다.
  - ⚠️ **Godot은 `~/.android/debug.keystore`를 쓰지 않는다.** 에디터 설정이
    `%APPDATA%/Godot/keystores/debug.keystore`를 가리킨다. 이걸 모르고 Android
    Studio 쪽 지문을 등록하면 **디버그 빌드로 로그인이 안 된다** — 실제로 한 번
    잘못 등록했다가 고쳤다. 그 키스토어 파일을 지우면 Godot이 새로 만들고 SHA-1이
    바뀌므로 PGS에 재등록해야 한다.
  - ⚠️ **Android OAuth 클라이언트는 패키지명 1개 + SHA-1 1개**라 출시본용과 디버그용
    **두 개**를 만들어야 한다. 하나로 합치려 하지 말 것.

## 2026-09-07 · 커밋 `33bfad9` ~ `156da85` — 실기 테스트 반영 (상세)

에뮬레이터가 아니라 실제 안드로이드 기기(1080×2340, density 450)에 올려가며
고친 것들이다. 아래 8개 묶음은 전부 커밋됐다.

**2026-09-07 · 서버 호출 전수 점검 — 요청 한도에 걸릴 수 있던 경로 정리**

잔액 캐시를 넣은 김에 **두 클라이언트의 요청 함수 12개와 호출부를 전부** 훑었다.

#### 먼저 확인한 사실 — 실제 병목은 요청 한도다

두 워커 모두 IP 기준 **STRICT 10회/60초, LENIENT 30회/60초**
(`backend/*/wrangler.toml`). 중요한 건 **같은 등급이 한 통을 나눠 쓴다**는 점이다:

- shop LENIENT: `/balance` + `/entitlements` + `/reward-token` + `/owned-items`
- leaderboard LENIENT: `/daily` + `GET /scores`

공용 와이파이·통신사 NAT면 여러 사용자가 같은 통을 쓰므로 더 빨리 찬다.
**한도를 넘으면 429가 떨어져 화면이 통째로 "불러오지 못했어요"가 된다.**

#### 🟠 리더보드 날짜 탭 — 429에 가장 가까웠던 곳

- 최근 7일을 탭으로 보여주는데 **탭을 옮길 때마다 조회가 나갔고 캐시가 없었다.**
  날짜를 비교하려고 탭을 오가는 건 아주 흔한 조작인데, 30회면 금방 닿는다.
- **날짜별 캐시.** 유효시간은 **그 날짜가 아직 바뀔 수 있는지**로 나눈다 —
  처음엔 전부 30초로 뒀는데 근거가 없는 값이었고, 서버 코드를 다시 보고 고쳤다.
  - 서버 `handleSubmit`이 `withinDateSlop`(±1일)으로 **오늘/어제만 제출을 받는다.**
    그러니 **그저께 이전 날짜의 순위는 아무도 더 올릴 수 없다 = 영원히 안 변한다.**
    그런 날짜를 30초마다 다시 묻는 건 순수한 낭비였다.
  - 오늘·어제 = **60초**, 그저께 이전 = **24시간**(앱이 켜져 있는 동안 사실상 한 번).
    탭 7개 중 **5개가 사실상 한 번만 조회**된다.
  - 판정은 읽을 때마다 다시 한다. 시간은 앞으로만 가므로 "바뀔 수 있음 → 없음"
    방향으로만 변하고, 한 번 캐시한 값이 나중에 틀려질 일이 없다.
  - ⚠️ `_scores_still_changing()`은 **서버의 `DATE_SLOP_DAYS`와 같은 규칙**이다.
    서버를 바꾸면 여기도 같이 고칠 것.
- **내 점수를 올리면 그 날짜 캐시만 버린다**(`_invalidate_scores_cache`) — 완료
  직후 리더보드를 열었을 때 옛 순위가 뜨면 안 된다. 다른 날짜 캐시는 그대로 둔다.

#### 🟠 소유 항목 / 이용권 — 구매할 때만 바뀌는데 매번 물었다

- `fetch_owned_items()`는 **꾸미기에 들어갈 때마다**, `fetch_entitlements()`는
  **상점에 들어갈 때마다** 조회가 나갔다. 둘 다 **구매했을 때만 바뀌는 값**이다.
- 각각 **10분** 캐시. 짧게 잡을 이유가 없다 — **계정 시스템이 없어서 uid가 기기
  로컬**이라 이 기기의 값을 바꿀 수 있는 주체는 이 앱 자신뿐이고, 바뀌는 순간을
  아래처럼 전부 잡고 있기 때문이다. (잔액도 같은 이유로 60초 → 10분으로 올렸다.
  유일한 예외인 광고 보상은 서버가 SSV로 직접 지급하는데, `_on_ad_watch_finished()`가
  `force = true`로 조회해 캐시를 건너뛴다.)
  - 아이템 구매 성공 → 산 항목을 `owned_items`에 **바로 추가**(다시 물을 이유가 없다)
  - 결제 검증 성공 → 이용권이 바뀌었을 수 있으므로 `_entitlements_known = false`

#### 점검 결과 — 손대지 않은 것들

| 호출 | 트리거 | 판단 |
|---|---|---|
| `request_reward_token` | 게임 시작마다 | **캐시하면 안 된다.** 판마다 새로 발급받는 일회용 토큰이다 |
| `claim_reward` · `submit_score` | 퍼즐 완료 | 쓰기. 판당 한 번 |
| `purchase_item` · `spend_pix` · `verify_purchase` | 사용자 조작 | 쓰기. 조작당 한 번 |
| `report_nickname` | 사용자 조작 | 서버가 중복 제거 |
| `fetch_daily` | 데일리 버튼 | `_daily_loading` 가드가 이미 연타를 막고 있다 |

- **자동 재시도로 폭주하는 경로는 없다** — `request_failed` 시그널에 구독자가
  하나도 없어서 실패해도 다시 쏘지 않는다. (뒤집어 말하면 실패가 조용히 묻힌다는
  뜻이라 그건 별개 문제로 남는다.)
- **요청 노드 누수도 없다** — `_send_get`/`_send_post`와 리더보드 쪽 네 경로 모두
  완료·즉시실패 양쪽에서 `queue_free()` 한다.
- `_process`에서 나가는 요청은 없다.
- ⚠️ `_refetch_token_for()`의 `CONNECT_ONE_SHOT` 누수는 여전히 남아 있다
  (남은 일 B절). 요청 수와는 무관한 별개 문제다.

#### 화면 전환당 요청 수 (캐시 창 안에서)

| 화면 | 전 | 후 |
|---|---|---|
| 홈 | 1 | **0** |
| 꾸미기 | 2 | **0** |
| 상점 | 2 | **0** |
| 게임 | 2 | **1** (일회용 토큰만) |
| 리더보드 진입 | 1 | **0** |
| 리더보드 탭 전환 | 1 (매번) | **0** (30초 내) |

---

**2026-09-07 · 실기 6차 — 픽 잔액 캐시, 손잡이 모양, 여백 5**

실기 확인에서 **타일 드래그 스크롤 / 스크롤바 숨김 / 스킨 이름 모달 위치는 정상**으로
확인됐다.

#### 🟠 화면을 넘길 때마다 서버에 잔액을 묻던 문제 — `ShopClient.gd`

- *증상*: 화면을 넘길 때마다 픽 잔액이 잠깐 `—`로 바뀌었다 돌아왔다.
- *원인*: **`ShopClient`에 잔액 캐시가 아예 없었다.** 홈·꾸미기·게임·상점 네 화면이
  각자 `_ready()`에서 `fetch_balance()`를 부르고, 각 화면의 `_pix_balance`는 `-1`
  (=모름, 화면에는 `—`)로 시작해 응답이 와야 채워졌다. **화면 전환 한 번에 요청 한 번**이라
  사용자가 늘면 그대로 비용이 된다.
- *고침*:
  - `ShopClient.balance` 신설(마지막으로 확인한 값, `-1`은 여전히 "모름").
    잔액이 실려 오는 **모든** 응답(잔액 조회 / 보상 / 결제 검증 / 아이템 구매 /
    힌트 사용)이 `_remember_balance()` 한 곳을 거치게 해서 캐시가 어긋나지 않게 했다.
  - 화면들의 `_pix_balance` 초기값을 `-1` → `ShopClient.balance`로. **깜빡임이 사라진다.**
  - `fetch_balance()`에 **60초 캐시**(`BALANCE_CACHE_MS`). 그 안이면 요청을 건너뛰고
    캐시값으로 신호만 보낸다. 잔액이 바뀌는 경로는 전부 응답에 새 잔액이 실려 와서
    그때 캐시를 갱신하므로, 낡은 값이 보일 수 있는 건 **화면 밖에서 잔액이 바뀐 경우뿐**이다.
  - 신호는 `call_deferred`로 한 프레임 뒤에 보낸다 — 같은 프레임에 쏘면 아직
    `connect` 하지 않은 호출부가 놓친다.
  - 구매 직후 새로고침은 `fetch_balance(uid, true)`로 **캐시를 건너뛴다**(`shop.gd`).

#### `ui_kit.gd` — 슬라이더 손잡이를 알약 모양 + 안티에일리어싱

- 직전 커밋의 손잡이는 픽셀을 켜고 끄는 식(경계 alpha가 0 아니면 1)으로 그려서
  **곡선이 계단처럼 우툴두툴해 보였다.**
- `_circle_texture()` → **`_pill_texture()`**로 교체. 캡슐 SDF로 경계에서 1px에 걸쳐
  alpha를 갈아 끼운다. `width == height`면 원이 된다.
- 모양도 원(22×22) → **세로 알약(14×24)**. 줄을 덜 덮으면서 잡기 쉽다.
- ⚠️ **도형을 코드로 그릴 땐 경계를 부드럽게 처리할 것.** 안 그러면 같은 증상이 난다.

#### `game.gd` — 칸 안쪽 여백 6 → 5

- 6은 실기에서 과했다. 5로 줄이면서 **작은 격자의 글자가 오히려 커졌다** —
  16×16·20×20이 8 → **10**, 12×12가 14 → **15**. 여백은 5.0~5.5로 고르게 유지된다.

  | 격자 | 칸 | 글자 | 한쪽 여백 | 격자 폭 | 초기 줌 |
  |---|---|---|---|---|---|
  | 5×5 | 46 | 24 | 8.6 | 230 | 1.00 |
  | 8×8 | 44 | 24 | 7.6 | 352 | 1.00 |
  | 12×12 | 29 | 15 | 5.5 | 348 | 1.00 |
  | 16×16 | 22 | 10 | 5.0 | 352 | 1.00 |
  | 20×20 | 22 | 10 | 5.0 | 440 | 0.80 |

#### `main.gd` — 이어하기 카드 모서리

- 알약(radius 999) → **둥근 네모(16)**. 제목 + 부제 두 줄이 들어가는 카드라
  완전한 알약은 높이에 비해 모서리가 과했다.

---

**2026-09-07 · 실기 5차 — 회귀 수정, 20×20 규격 통일, 설정 정리**

#### 🔴 [회귀] 게임 칸이 하나도 안 보이던 문제 — `game.gd`

- 직전 커밋(`e706f84`)에서 중앙 정렬을 명시하며 넣은
  **`button.vertical_alignment = VERTICAL_ALIGNMENT_CENTER`가 원인.**
  **`Button`에는 `vertical_alignment` 속성이 없다** — `Label`에만 있다.
  실행 중 오류가 나면서 `_build_grid()`의 칸 생성 루프가 통째로 멈춰
  **칸이 하나도 그려지지 않았다.**
- 세로 중앙은 Button이 기본으로 처리하므로 가로(`alignment`)만 명시하면 된다.
- ⚠️ **정적 점검으로는 못 잡는 종류다.** 참조·괄호·들여쓰기가 전부 정상이고
  존재하지 않는 속성에 대입하는 것뿐이라, Godot을 실제로 돌려야 나온다.
  프로젝트 전체에서 `Button`/`LineEdit`에 Label 전용 속성을 쓴 곳을 다시 훑었고
  나머지는 전부 `Label` 대상이었다.

#### 20×20을 16×16과 같은 규격으로 + 맞춤 줌 — `game.gd`

- `CELL_MIN_SIZE` 17 → **22**. 22는 16×16이 자연스럽게 갖는 칸 크기라,
  **20×20이 16×16과 완전히 같은 규격**(칸 22 / 글자 8 / 여백 6.2)으로 그려진다.
  직전까지 20×20만 칸 17 / 여백 3.7로 혼자 달랐다.
- 그 결과 20×20은 격자 폭이 **440**으로 뷰포트(384)보다 넓다. **의도된 것이다** —
  칸을 줄여 화면에 우겨넣는 대신 **처음 표시할 때 줌을 0.80으로 낮춰** 맞춘다
  (`_fit_zoom_for()`). 사용자가 핀치로 확대하면 실제로 누를 만한 크기가 된다.
- 맞춤 줌은 `_capture_grid_home()`에서 **한 프레임 뒤에** 건다. 격자를 막 만든
  시점에는 `grid_container.size`가 0이라 `_apply_zoom()`이 pivot을 잡지 못한다.
- 1.0을 넘겨 확대하지는 않는다 — 작은 격자를 억지로 키우면 칸만 커 보인다.

  | 격자 | 칸 | 글자 | 한쪽 여백 | 격자 폭 | 초기 줌 |
  |---|---|---|---|---|---|
  | 5×5 | 46 | 24 | 8.6 | 230 | 1.00 |
  | 8×8 | 44 | 24 | 7.6 | 352 | 1.00 |
  | 12×12 | 29 | 14 | 6.1 | 348 | 1.00 |
  | 16×16 | 22 | 8 | 6.2 | 352 | 1.00 |
  | 20×20 | 22 | 8 | 6.2 | 440 | **0.80** |

#### `settings.gd` — "커스텀 난이도 사용" 절 제거

- 토글 + 격자 크기/단서 비율 슬라이더 2개를 **통째로 없앴다.**
  홈 화면의 "커스텀" 카드가 모달에서 같은 값을 정하고 바로 시작하는 구조로
  바뀌면서(`36ae4cf` 이후) **완전한 중복**이 됐다. 설정에서 바꾼 값이 홈 모달의
  초안과 어긋나 보이는 혼란도 있었다.
- 같이 죽은 핸들러 3개도 제거: `_on_custom_toggle_pressed()`,
  `_on_grid_size_changed()`, `_on_clue_reveal_changed()`.
- ⚠️ **`_show_confirm()` / `_confirm_twice()` / `signal _confirm_resolved`는 남긴다.**
  도전 모드 토글(`_on_challenge_toggle_pressed`)이 여전히 쓴다 — 예전에도 한 번
  죽은 코드로 오인했던 자리다. **지우지 말 것.**

---

**2026-09-07 · 실기 4차 — 여백/스크롤/입력 개선 묶음**

#### `game.gd` — 칸 여백 6, 정사각형, 중앙 정렬

- `CELL_TEXT_PADDING` 2 → **6**, `CELL_FONT_MIN` 10 → 8.
- **`_make_cell_style()`의 `content_margin`을 네 방향 0으로 고정.** 명시하지 않으면
  `-1`(자동)이라 테두리 두께·모서리 반경에서 값을 유도하는데, 그게 버튼 최소 크기에
  더해져 **칸이 정사각형이 아니게 되고** 좌우가 어긋나면 글자도 중앙에서 밀린다.
- 칸 버튼에 `SIZE_SHRINK_CENTER`(GridContainer가 남는 폭을 나눠 늘리지 못하게),
  `alignment`/`vertical_alignment` 명시, `h_separation` 0.
  - 숫자가 **살짝 왼쪽으로 쏠려 보이던 원인**이 이 중 하나다. 엔진 기본 테마의
    `h_separation`은 아이콘이 없어도 자리를 잡는 경우가 있어 명시적으로 0으로 둔다.
- ⚠️ **여백 6은 12×12·16×16까지만 실제로 지켜진다.** 20×20은 칸이 17px이라 양쪽
  6px씩 빼면 글자에 5px밖에 안 남아 읽을 수 없다 — 글자 크기 하한(8)이 먼저 걸려
  실제 여백은 3.7px가 된다. **기하학적 한계이지 버그가 아니다.**

#### 스크롤바 — 전 화면에서 감춤 (`ui_kit.gd` + 5개 화면)

- **`UIKit.hide_scrollbars()` 신설**하고 `ScrollContainer` 6곳 전부에 적용.
  모바일에서 폭 6px짜리 막대는 조작 수단이 못 되고 자리만 먹는다.
- `scroll_mode`를 `DISABLED`로 두면 **스크롤 자체가 죽는다.** 막대만 투명하게 하고
  스타일박스를 비워 폭을 0으로 만든다. **DISABLED로 바꾸지 말 것.**
- **`UIKit.style_slider()` 신설** — 설정의 배경음악/효과음 볼륨만 accent(주황)로
  칠한다. 이 둘은 `HSlider`라 스크롤바와 무관하고, 사용자가 실제로 잡고 움직이는
  조작기라 계속 보여야 한다. 화면에 남은 유일한 막대라 색이 곧 "조작 가능" 신호다.

#### 꾸미기 — 타일 위에서도 스크롤 (`ui_kit.gd`)

- `build_category_tile()` / `build_picker_item()`의 `mouse_filter`를
  **`MOUSE_FILTER_PASS`**로. 기본값 `STOP`이면 버튼이 터치를 통째로 삼켜서, 타일
  위에서 손가락을 끌어도 스크롤이 안 되고 **타일 사이 빈 틈을 정확히 잡아야만**
  스크롤됐다. 꾸미기 화면은 타일이 세로를 거의 다 채워서 특히 심했다.

#### 꾸미기 — 시트 스크롤이 맨 위로 튀던 문제 (`customize.gd`)

- 시트는 잔액/소유목록 응답이 올 때마다 통째로 다시 그려지는데, 그때 `ScrollContainer`도
  새로 생겨 스크롤이 0으로 돌아갔다(테마 목록이 길어 특히 눈에 띔).
- `UIKit.build_sheet()`가 `scroll`도 돌려주게 하고, 다시 그리기 전에 위치를 저장했다가
  **한 프레임 뒤에** 복원한다. 즉시 넣으면 내용 크기가 아직 0이라 스크롤 범위가
  0으로 잘려 값이 버려진다.

#### 꾸미기 — 스킨 이름 입력을 화면 위 1/3 모달로 (`customize.gd`)

- 예전엔 시트(화면 아래 60%) 하단에 인라인으로 있었다. **안드로이드 키보드가 올라오면
  그 영역을 통째로 가려서 자기가 무엇을 입력하는지 볼 수 없었다.**
- 화면 위에서 1/3 지점에 별도 모달로 띄운다. **이 위치를 아래로 내리지 말 것.**
- **`UIKit.apply_line_edit_style()` 신설** — 엔진 기본 테마의 어두운 회색 배경 +
  각진 테두리가 이 앱(크림/흰 카드 + 둥근 모서리)에서 혼자 튀었다. 포커스는 테두리만
  accent로 바꾼다(배경까지 바꾸면 입력 중에 글자가 튀어 보인다).

#### `main.gd` — 홈 헤더 오버플로우, UID 복사

- **홈의 "리더보드" 버튼 제거.** 하단 탭에 "순위"가 생겨 중복인 데다, 이 줄
  (제목 132 + 픽칩 70 + 버튼 96 + 아바타 44 + 간격 24 = **366**)이 기준 해상도 384의
  가용폭 **344를 넘겨서**, 폭 넓은 폰트를 고르면 아바타가 화면 밖으로 밀려났다.
  버튼을 빼면 262로 줄어든다. **다시 넣지 말 것.**
- **UID를 탭하면 클립보드로 복사.** 계정 시스템이 없어 기기 로컬 uid가 유일한
  신원이라, 문의·기기 이전 때 사용자가 이 값을 옮길 방법이 필요하다.

**런타임 미검증.** 특히 `MOUSE_FILTER_PASS` 드래그 스크롤과 스크롤바 숨김은
실기에서 확인해야 한다.

---

**2026-09-07 · 실기 3차 — 칸 여백, 폰트 폭 때문에 잘리던 문제**

실기에서 나온 두 가지. (진동은 이번 확인에서 **정상 동작**했다.)

#### 🟠 [버그] 폰트를 바꾸면 화면 일부가 밖으로 밀려 잘렸다

- *원인*: `Button`/`Label`의 **최소 크기는 글자 폭을 포함한다.** 한 줄에 정해진
  개수가 들어가야 하는 행(탭바 5개, 툴바 4개, 격자 칸)에서, 사용자가 폭이 넓은
  폰트(세리프/필기체)를 고르면 **행 전체가 뷰포트보다 길어지고** 오른쪽 항목이
  화면 밖으로 나갔다.
- `size_flags_horizontal = SIZE_EXPAND_FILL`은 **남는 공간을 나눠줄 뿐, 넘치는 것을
  막지 못한다.** 최소 크기가 이미 화면보다 크면 아무 소용이 없다.
- *고침*: 해당 위젯에 **`clip_text = true`**. 이러면 최소 크기가 글자를 무시하므로
  행이 절대 뷰포트를 넘지 않고, 대신 글자가 잘린다. 칸·탭·툴바는 **자리가 고정인
  게 우선**이라 이쪽이 맞다. **빼지 말 것.**
  - `game.gd` 격자 칸, `game.gd` 툴바 버튼 4개, `ui_kit.gd` 하단 탭 5개
- "라벨 + 값"이 한 줄인 결과 화면 통계 행에도 안전장치를 넣었다
  (`game_over.gd` / `puzzle_complete.gd`의 `_build_stat_row`). 늘어나는 쪽인 라벨에
  말줄임을 걸어 **오른쪽 값이 카드 밖으로 밀리지 않게** 했다.

#### 🟠 [버그] 20×20에서 클루 숫자가 칸 모서리에 붙었다

- *원인*: **칸 버튼에 글자 크기 지정이 아예 없었다.** 칸이 17px이든 46px이든
  엔진 기본값(16)으로 그려져서, 칸이 작아질수록 글자가 칸을 꽉 채웠다.
- *고침*: 칸 크기에서 글자 크기를 유도하고 **고정 여백**을 뺀다.
  - `CELL_TEXT_PADDING := 2` — 칸 크기와 무관하게 항상 확보되는 안쪽 여백.
    화면 배율은 사용자가 핀치 줌으로 조절할 수 있으므로, 여백은 비율이 아니라
    **고정값**으로 두는 편이 낫다.
  - `CELL_FONT_MIN := 10` / `CELL_FONT_MAX := 24` — 상한이 없으면 5×5에서 숫자가
    칸을 가득 채우고, 하한이 없으면 20×20에서 읽을 수 없어진다.
  - 1.2로 나누는 건 글자 한 줄의 높이가 대략 `font_size × 1.2`(ascent + descent)라서다.
- 실측 결과(뷰포트 384×832 기준):

  | 격자 | 칸 | 글자 | 칸 안 상하 여백 | 격자 폭 |
  |---|---|---|---|---|
  | 5×5 | 46 | 24 | 17.2 | 230 |
  | 8×8 | 44 | 24 | 15.2 | 352 |
  | 12×12 | 29 | 20 | 5.0 | 348 |
  | 16×16 | 22 | 15 | 4.0 | 352 |
  | 20×20 | 17 | 10 | 5.0 | 340 |

  전부 뷰포트 384 이내다. 예전에는 20×20에서 글자 높이가 19.2인데 칸이 25라
  여백이 5.8px(≈4dp)뿐이었고, 지금은 같은 자리가 5.0px(=5dp)이면서 글자도
  칸에 비해 훨씬 작다.
- ⚠️ **20×20은 물리적 한계에 가깝다.** 384dp 폭에 칸 20개면 칸 하나가 약 3mm다.
  더 키우려면 격자를 화면보다 크게 그리고 핀치 줌/팬에 의존하는 수밖에 없다.

**런타임 미검증** — 산술만 확인했다. 실기에서 다시 볼 것.

---

**2026-09-07 · 실기 2차 — 기준 해상도를 540 → 384로 낮춤**

실기에서 "화면이 너무 작다"는 문제. 눈대중이 아니라 기기를 실측해서 원인을 특정했다.

- 기기: **1080×2340, density 450** → 논리적으로 **384×832 dp**.
- 기준 해상도가 540 폭이라 배율이 `1080/540 = 2.0`이고,
  **1 논리픽셀 = 0.711dp**였다. 코드에서 44px로 잡은 터치 타깃이 실제로는
  **31dp**로 나왔다(안드로이드 권장 48dp). 글자도 같은 비율로 작았다.
- 기준 폭을 **384**로 낮췄다. 이 폭에서 배율이 `1080/384 = 2.8125`가 되어
  **1 논리픽셀 = 정확히 1dp**가 된다. 코드를 하나도 안 고쳐도 화면 전체가
  **1.41배** 커지고, 앞으로는 px 값을 안드로이드 dp 가이드와 같은 단위로 읽으면 된다.
- 세로는 9:16을 유지해 **683**(384 × 16/9). ⚠️ **이 값을 다시 올리면 화면 전체가
  그만큼 작아진다.**

#### `project.godot`

- `viewport_width/height` 540×960 → **384×683**.
- **`window_width/height_override` 768×1366 신설.** 기준 해상도를 낮추면 에디터에서
  실행할 때 384×683짜리 손톱만 한 창이 뜬다. 이 설정은 **데스크톱 창 크기만** 2배로
  키우고 기준 해상도는 건드리지 않는다.
- ⚠️ Godot이 프로젝트 설정을 저장하면 이 파일의 주석은 사라질 수 있다. 판단 근거는
  이 CHANGELOG와 [CLAUDE.md](./CLAUDE.md)에 남겼다.

#### `scripts/ui/game.gd` — 격자 클램프를 같은 비율로 축소

- `CELL_MIN_SIZE` 24 → **17**, `CELL_MAX_SIZE` 64 → **46** (둘 다 ×0.711).
- **격자는 다른 UI와 달리 커지면 안 되는 유일한 부분이다.** 큰 격자는 이미 화면
  폭이 물리적 한계라서, 클램프를 24로 둔 채 기준 폭만 낮추면 20×20에서 계산값
  17이 최소값 24로 **올려쳐져** 격자가 뷰포트(384)보다 넓어지고 잘린다.
- 전 격자 크기 재검증(기기 실측값 기준): 5×5=230, 8×8=352, 12×12=348,
  16×16=352, 20×20=340 — **전부 384 이내.**
- 메모 스와치 6개 줄(338px)도 384 안에 들어간다(여유 46px). **`MEMO_SWATCH_SIZE`를
  키우거나 기준 폭을 더 낮추면 줄바꿈된다 — 둘 다 하지 말 것.**

#### `scripts/ui/ui_kit.gd` — 탭 라벨 "리더보드" → "순위"

- 기준 폭이 384로 줄면서 탭 하나가 약 **72px**뿐이다. "리더보드"(4글자×16px=64px)는
  버튼 안쪽 여백까지 감안하면 잘릴 위험이 있고, 다른 탭이 1~3글자라 길이 균형도
  맞지 않았다. "순위"는 32px로 여유가 크다.
- **화면 제목은 그대로 "리더보드"**이고 `active_tab` id도 `"leaderboard"` 그대로다.

**검증**: 기기 실측값으로 배율·dp 환산·격자 5종·메모 줄·탭 5개 라벨 폭을 전부
계산해 확인했다. **런타임 미검증** — 실기에서 다시 봐야 한다.

---

**2026-09-07 · 실기 1차 테스트에서 나온 수정**

실제 안드로이드 기기(삼성)에 처음 올려보고 나온 것들.

#### 🔴 [버그] 앱이 가로모드로 뜨고 회전도 안 됐다 — `project.godot`

- `window/handheld/orientation`이 **`"portrait"`(문자열)**로 적혀 있었다. 그건
  **Godot 3 문법**이다. Godot 4에서 이 설정은 `DisplayServer.ScreenOrientation`
  **정수 enum**이라, 문자열을 두면 파싱에 실패하고 **기본값 0 = 가로(LANDSCAPE)**로
  떨어진다. 세로로 적어놨는데 가로로 뜬 이유다.
- `window/handheld/orientation=1`(`SCREEN_PORTRAIT`)로 고쳤다. **따옴표를 붙이지 말 것.**
  같은 취지의 주석을 `project.godot`에 남겼다.
- 데스크톱에서는 창 크기가 540×960이라 **증상이 드러나지 않았다.** 이 설정은
  안드로이드에서만 효과가 있어서, 실기에 올리기 전엔 발견할 방법이 없었다.
- 세로 **고정**(180° 뒤집기도 불가)이다. 뒤집힌 세로까지 허용하려면 `5`
  (`SCREEN_SENSOR_PORTRAIT`)로 바꾸면 되지만, 가로는 어떤 값으로도 쓰지 않는다.

#### 🟠 [버그] 진동이 아예 동작하지 않았다 — `export_presets.cfg`

- `SfxManager.vibrate()`가 `Input.vibrate_handheld()`를 부르는데
  (`SfxManager.gd:76`), 안드로이드에서 이 API는 **`VIBRATE` 권한이 있어야** 한다.
  `permissions/vibrate=false`라 **권한 없이 호출돼 조용히 무시되고 있었다.**
- `permissions/vibrate=true`로 켰다.
- 실패해도 예외가 안 나고 그냥 아무 일도 안 일어나서, 로그만 봐서는 알 수 없는
  종류의 버그다. **진동이 안 되면 이 권한부터 확인할 것.**

---

**2026-09-07 · 리더보드를 하단 탭으로 승격 (탭 4개 → 5개)**

탭바가 `꾸미기 · 상점 · 홈 · 리더보드 · 설정`이 됐다. 리더보드는 왼쪽에서 4번째.

- *왜*: **리더보드 화면에는 탭바가 아예 없었다.** 나가는 길이 `_on_back_pressed()`
  → 메인 하나뿐이라, 순위를 보다 상점에 가려면 메인을 거쳐야 했다. 상점 탭을
  추가했을 때와 **똑같은 문제**다.
- 성격도 맞다 — 꾸미기·설정은 한 번 정하면 잘 안 들어가는 화면인데, 리더보드는
  데일리 퍼즐을 푼 뒤 **매일 확인하러 오는** 화면이다.
- 탭이 홀수가 되면서 **"홈"이 정중앙**에 온다(4개일 때는 3번째라 어긋나 있었다).
- 레이아웃 위험 없음: 탭 항목이 `SIZE_EXPAND_FILL` + 최소 너비 0이라
  5개면 516px을 나눠 약 103px씩이다. 높이 44는 그대로.

#### `scripts/ui/ui_kit.gd`

- `build_bottom_tab_bar()`에 **`on_leaderboard` 인자 추가**하고, 같은 김에
  **인자 순서를 화면에 보이는 탭 순서와 일치**시켰다
  (`on_customize, on_shop, on_home, on_leaderboard, on_settings`).
  - *왜*: 예전엔 `on_shop`만 나중에 기본값 인자로 끝에 붙어 있어서 인자 순서와
    화면 순서가 달랐다. 인자가 5개로 늘어난 마당에 그대로 두면 헷갈린다.
  - ⚠️ **인자 순서를 화면 탭 순서와 다르게 바꾸지 말 것.** 전부 `Callable`이라
    순서를 틀려도 **파서가 잡지 못하고**, 엉뚱한 탭으로 이동하는 버그가 조용히 생긴다.
  - **기본값을 두지 않은 것도 의도적이다** — 인자를 빠뜨리면 파서가 잡아준다.
    호출부 5곳을 전부 고쳐야 하는 건 그 대가지만, 조용한 오배선보다 낫다.

#### `scripts/ui/leaderboard.gd`

- 하단 탭바 추가(`active_tab = "leaderboard"`). `root`의 **마지막 자식**으로 붙인다 —
  위의 `ScrollContainer`가 `SIZE_EXPAND_FILL`이라 남는 높이를 다 먹고, 탭바는 자기
  높이만큼만 차지하며 바닥에 붙는다.
- 꾸미기/상점/설정으로 가는 핸들러와 씬 상수 3개 추가.

#### `main.gd` · `customize.gd` · `shop.gd` · `settings.gd`

- 탭바 호출을 새 인자 순서로 교체하고, `_on_leaderboard_pressed()`와
  `LEADERBOARD_SCENE` 상수를 각각 추가(`main.gd`은 이미 갖고 있었다).
- 메인 화면의 기존 "리더보드" 버튼은 **그대로 뒀다.** 홈에서의 주 진입로라
  탭과 중복돼도 문제가 되지 않는다.

**검증**: 5개 화면의 `active_tab`과 콜백 5개 위치를 전부 대조해 일치 확인
(자기 자신 탭은 `Callable()`, 나머지는 해당 핸들러가 그 파일에 정의됨).
**런타임 미검증** — Godot 미설치.

---

## 2026-09-07 · 커밋 `1c81ccd` — 문서 최신화

#### 저작권 서술 정정 (3개 파일)

- **"1959년 녹음은 아직 보호 기간 안이다"라는 단정을 고쳤다.** 부정확했다 —
  음반 저작인접권의 보호 기간은 **관할마다 다르고**, 1959년 녹음은 EU·한국에서는
  이미 만료됐을 가능성이 높고 미국에서는 2067년까지 살아 있다. 근거와 함께
  CHANGELOG(2026-09-07 배경음악 교체 절) / `THIRD_PARTY_NOTICES.md` /
  `CustomizePresets.BGM_TRACKS` 주석 세 곳을 같이 고쳤다.
- 남은 일의 Solti 항목도 "쓸 수 없다"에서 **"배포 국가를 어떻게 잡느냐의 문제"**로
  바꿨다. 판단은 아직 안 됐다.

#### `README.md` — 실제 코드와 어긋나 있던 것

- **하단 탭바가 3개(꾸미기/홈/설정)로 적혀 있었다** → 실제로는 상점이 추가된 4개다
  (`ui_kit.gd:776-779`). 하드웨어 뒤로가기 처리도 한 줄 추가.
- **"아직 없는 것"에 이미 끝난 항목 2건이 남아 있었다** — 튜토리얼 실제 내용(커밋
  `096f94f`에서 완료), 진동 피드백(`SfxManager`로 완료). 삭제.
- **`SfxManager`가 오토로드 목록에 빠져 있었다.** `assets/themes/`, `export_presets.cfg`,
  `CHANGELOG.md`, `CLAUDE.md`도 프로젝트 구조에 없었다. 전부 추가.
- **Q-04(데일리 시간 기준)가 "기기 로컬 시간"으로만 적혀 있었다** → 날짜는 기기가
  정하지만 서버가 UTC 기준으로 `DATE_SLOP_DAYS = 1`만큼 허용해 검증하고, 시드·난이도·
  격자 크기는 서버가 발급한다는 것까지 반영.
- **"12. 소리 & 진동" 절 신설.** 효과음 3종·진동·설정의 소리 항목이 **동작하는데
  README에 한 줄도 없었다.** README는 "지금 무엇이 동작하는가"인데 비어 있던 자리다.

#### `README.md` "다음 작업" 절 → CHANGELOG 포인터로 교체

- README와 CHANGELOG에 **할 일 목록이 양쪽에 있었고 서로 어긋나 있었다**(README 쪽은
  이미 끝난 튜토리얼·진동을 "보류"로 계속 적고 있었다). [CLAUDE.md](./CLAUDE.md)의
  문서 역할 분리 규칙("같은 내용을 양쪽에 복사하지 않는다")에 맞춰 **CHANGELOG의
  "남은 일" 한 곳으로 합쳤다.**
- README에만 있던 항목 6건은 버리지 않고 남은 일로 **이관**했다 — 핀치 줌 제스처
  체감, 커스텀 폰트 가독성, 폰트 서브셋 로딩 속도(C절), `_hide_clues` 성능 실측,
  원본 퍼즐 라이선스 원문 재대조, 게임오버/퍼즐완료 화면 다듬기(F절).
- **README에 할 일을 다시 적지 말 것.** 그 자리에 그렇게 적어뒀다.

---

## 2026-09-07 · 커밋 `e64fbf2` — 배경음악 교체

`assets/sounds/raw/`에 받아둔 음원으로 기존 `bgm.mp3`(36MB) 한 곡을 대체했다.

#### `assets/sounds/` — 음원 교체

| 파일 | 내용 |
|---|---|
| ~~`bgm.mp3`~~ | **삭제** (36MB) |
| `nocturne.mp3` | 쇼팽 녹턴 Op.9 No.2 (4:37, 4.4MB) — 원본 그대로 |
| `moonlight.mp3` | 베토벤 "월광" 3악장 (8:13, 9.6MB) — 256kbps → LAME VBR V2 |

- **녹턴은 재인코딩하지 않고 스트림 복사했다.** 원본이 **128kbps**라 다시 굽으면
  세대 손실만 생긴다. 192k로 올려 구우면 파일만 커지고 소리는 나빠진다 —
  **원본보다 좋아질 수는 없다.** 두 곡의 비트레이트가 다른 건 이 때문이다.
- **월광은 LAME VBR V2로 구웠다**(평균 155kbps). 처음엔 용량을 아끼려고 V6(약
  115kbps)로 잡았는데 게임 BGM치고도 과한 압축이라 되돌렸다.
  - V2가 이름값인 190kbps에 못 미치는 건 **VBR이 곡에 맞춰 배분하기 때문**이다.
    독주 피아노는 인코딩하기 쉬운 신호라 목표 품질을 155kbps에서 이미 만족한다.
    같은 품질 기준에서 CBR 192보다 파일이 작다 — 숫자가 낮다고 품질이 낮은 게 아니다.
  - 원본이 256kbps이므로 **V0(약 245kbps) 이상으로 올릴 이유는 없다.** 그래봐야
    원본에 없는 정보가 생기지 않고 용량만 늘어난다.
- **음량 정규화는 하지 않았다.** 두 곡을 실측하니 -20.8 / -20.9 LUFS로 이미 같아서,
  건드리면 손실만 생긴다. 곡을 **추가**할 때는 반드시 다시 재보고 -20 LUFS 근처로
  맞출 것 — 어긋나면 꾸미기에서 곡을 바꿀 때 음량이 튄다.
- 순수 결과: 배경음악이 **36MB → 14.0MB**(2곡)로 줄었다.

#### `assets/sounds/raw/` — `.gitignore`

- 받아둔 원본 6개가 **합계 98MB**다. 테마 텍스처 원본(`assets/themes/_source/`)과 같은
  정책으로 로컬에만 두고 저장소에는 넣지 않는다. 다시 인코딩할 때만 필요하다.

#### ⚠️ 반영하지 않은 음원 4개 — 저작권

`raw/`의 `CD1-0*-Beethoven-Symphony_No3-Solti1.mp3` 4개는 **넣지 않았다.**

- ID3 태그가 `Sir Georg Solti: Wiener Philharmoniker`, 1959년 녹음이라고 밝히고 있다.
  상용 음반(Decca)에서 리핑한 파일이고, 같은 폴더의 Classicals.de / Musopen
  라이선스(CC PDM)가 **적용되지 않는다.**
- **베토벤이 퍼블릭 도메인인 것과 무관하다.** 악보의 저작권과 별개로 **연주 녹음에는
  저작인접권**이 따로 붙는다. 다만 **보호 기간은 관할마다 다르고, 1959년 녹음은
  갈린다** — 아래 참고. (처음 이 절을 쓸 때 "아직 보호 기간 안"이라고 단정했는데
  부정확해서 2026-09-07에 고쳤다.)
  - **EU·영국: 이미 만료됐을 가능성이 높다.** 음반 저작인접권은 원래 발행 후 50년이었고,
    70년으로 늘린 지침(2011/77/EU)은 **2013-11-01에 아직 살아 있던 음반에만** 적용됐다
    (소급 부활 없음). 1959 + 50 = 2009년 말 만료.
  - **한국: 같은 구조라 만료됐을 가능성이 높다.** 50 → 70년 연장은 한미 FTA로 2013년에
    발효했고 이미 만료된 것을 되살리지 않았다.
  - **미국: 확실히 살아 있다.** 2018년 Music Modernization Act가 1972년 이전 녹음을
    연방법으로 흡수하면서 **1957년~1972년 2월 녹음을 2067-02-15까지** 보호한다.
  - → **한국 전용 배포면 실무상 문제가 적고, 미국을 포함한 전세계 배포면 걸린다.**
    Play 스토어는 국가별 배포 설정이 되므로 이건 선택의 문제다.
  - ⚠️ 남는 불확실성: 리핑한 음반이 원반인지 후대 리마스터반인지에 따라 또 달라지고
    (리마스터에 새 권리를 인정할지는 다툼이 있다), Decca/Universal은 권리를 적극적으로
    주장하는 쪽이다. **법률 자문이 아니다.**
- 용량 문제는 관할과 무관하게 남는다 — 4곡 합계 54분이라 192k로 구우면 약 39MB로,
  지금 앱의 오디오 전체(14MB)보다 훨씬 크다. 넣더라도 4악장 전부보다 1~2악장만
  고르는 쪽이 현실적이다.
- 같은 취지의 경고를 `CustomizePresets.BGM_TRACKS` 주석과
  [THIRD_PARTY_NOTICES.md](./THIRD_PARTY_NOTICES.md)에 남겼다. **곡을 추가할 땐
  작곡가가 아니라 녹음의 권리를 확인할 것.**

#### `scripts/ui/customize_presets.gd`

- `BGM_TRACKS`를 `끄기 / 녹턴 / 월광 3악장`으로 교체. 기존 `default`(bgm.mp3) 제거.

#### `scripts/autoload/SettingsManager.gd`

- **옛 세이브 마이그레이션 추가** — 저장된 `bgm_id == "default"`를 `"nocturne"`으로 옮긴다.
  - *왜*: `CustomizePresets.find()`는 못 찾으면 **목록 첫 항목**을 돌려주는데 그게
    `"끄기"`다. 마이그레이션이 없으면 음악을 켜뒀던 사용자가 업데이트 후 영문도 모른 채
    무음이 된다. (크래시는 나지 않아 조용히 지나갈 뻔한 문제다.)

#### 문서

- `THIRD_PARTY_NOTICES.md` — 절 제목을 두 파일로 바꾸고 수록곡·가공 내역 추가,
  "녹음의 권리를 확인할 것" 경고 추가.
- `README.md` — 배경음악 설명을 2곡 선택 구조로, 폴더 표에 `raw/` 제외 명시.

---

## 2026-09-06 · 커밋 `643590f` — 상세

**2026-09-04 ~ 09-05 작업 · 브랜치 `ui-redesign-and-customization` · 2026-09-06 커밋됨**

> 이 절은 커밋 후에도 **줄이지 않고 남겨둔다.** 아래 내용 대부분이 "왜 이렇게 했는지"와
> **"되돌리지 말 것"** 표시라, 압축해서 `git show`로 미루면 CHANGELOG를 두는 이유
> (원상복구 방지, [CLAUDE.md](./CLAUDE.md) 참고)가 사라진다.

상점/꾸미기 UI 재구성에서 시작해 테마 4종·모바일 마감·안드로이드 빌드 준비까지
이어진 작업입니다. 순서대로 보면:

1. **꾸미기/상점 재구성** — 세로 스크롤 목록 → 타일 + 팝업, 상점은 재화 전용으로 분리
2. **테마 4종** — 나무/나뭇잎/물/메탈, 실제 사진 텍스처 3장 가공
3. **전체 점검** — 코드를 통째로 훑어 버그·중복·누락 정리
4. **모바일 마감** — 뒤로가기·노치·효과음·진동·설정 항목
5. **UI 개선** — 터치 타깃, 상점 탭, 이어하기 정보, 커스텀 난이도 팝업, 토스트 스택
6. **실기 확인 수정** — 에디터에서 돌려보고 나온 크래시·레이아웃 4건
7. **빌드 준비** — export 설정, 패키지명 `com.devsel.dailymosaic`, 광고 제거 게이트

**검증 상태**: 데스크톱 에디터에서 홈·꾸미기·게임·게임오버·완료·토스트까지 확인됨.
안드로이드 실기(뒤로가기·노치·진동)와 광고·결제는 미검증.

### 요약

| 주제 | 내용 |
|---|---|
| 꾸미기 화면 | 세로 스크롤 목록 → 2열 타일 + 선택 팝업(바텀 시트) |
| 카테고리 통합 | "테마"(색 4개 묶음) 개념 도입, 기본 테마 + 내 스킨을 한 팝업으로 |
| 신규 상품 | 나무 / 나뭇잎 / 물 / 메탈 테마 4종, 각 800픽 |
| 결제 안전장치 | 잠긴 항목 탭 = 즉시 결제 → **2단계 확인**으로 변경 |
| 상점 화면 | 꾸미기와 중복되던 "단품" 탭 삭제, 상점은 재화 전용으로 |
| 실제 텍스처 | 나무/물/메탈에 사진 배경 적용 (58.5MB → 0.77MB로 가공) |
| 버그 수정 | 어두운 배경에서 미확정 칸 클루 숫자가 안 보이던 문제 |
| 버그 수정 | 어두운 테마에서 하단 툴바 글자가 안 읽히던 문제 |
| 버그 수정 | 보상형 광고 버튼이 전면광고를 먼저 띄우던 문제 |
| 버그 수정 | "단서 하나 보기"가 아무 효과 없이 픽만 쓰던 경우 |
| 튜토리얼 | 도구 토글 지우기·힌트 3종 설명 추가 (툴팁 대체) |
| 코드 정리 | 아무도 읽지 않던 StatsManager "최근 기록" 상태 제거 |
| 모바일 마감 | 하드웨어 뒤로가기, 노치 안전영역, 화면 꺼짐 정책 |
| 신규 | 효과음 3종(임시) + 진동, 설정에 소리·진동·알림 항목 |
| 코드 정리 | `_format_seconds` 4벌 / 난이도 이름 4벌 중복 제거 |
| UI 개선 | 터치 타깃 확대, 상점 탭 신설, 이어하기 정보 표시 |
| UI 개선 | 커스텀 난이도를 팝업에서 설정하고 시작 |
| UI 개선 | 토스트를 최대 3줄 스택으로 (겹침 해소) |

### 파일별 변경 사항

#### `scripts/ui/customize.gd` — 전면 재작성

- **레이아웃 교체.** 카테고리 8개를 "제목 + 가로 스크롤 스와치 줄"로 세로로 쌓던
  구조를 없애고, 카테고리당 타일 하나(전체 폭 "테마" 타일 + 2열 타일 8개)로 바꿨다.
  탭하면 화면 아래 60%를 덮는 바텀 시트가 올라오고 그 안에서 3열 그리드로 고른다.
  - *왜*: 세로 스크롤 안에 가로 스크롤이 8줄 들어가는 구조라 터치에서 제스처가
    충돌했고, 각 줄의 3번째 항목부터는 화면 밖인데 스크롤이 된다는 신호조차 없어
    사실상 발견되지 않았다. 이제 540×960 기준 스크롤 없이 한 화면에 들어온다.
  - *시트가 화면을 다 안 덮는 이유*: 위쪽 미리보기 카드가 계속 보여야 고르는 동안
    실제 보드에 어떻게 보이는지 확인할 수 있다. **이 비율(0.40)을 1.0으로 바꾸지 말 것.**
- **"내 스킨" 독립 섹션 제거.** 테마 팝업 안으로 흡수(기본 테마 → 내 스킨 →
  "+ 지금 조합 저장" 순서). 기본 테마와 저장된 스킨은 필드가 같아서 사용자
  입장에선 구분할 이유가 없다.
- **스킨 삭제 UI 추가.** "편집" 토글 → 탭하면 삭제. `SettingsManager.delete_saved_skin()`은
  이전까지 **호출부가 아예 없는 죽은 코드**였다(한 번 저장한 스킨을 지울 방법이 없었음).
- **구매 2단계화.** 잠긴 항목을 탭하면 `_pending_purchase`에 담고 시트 하단에 확인
  바만 띄운다. 실제 `ShopClient.purchase_item()` 호출은 확인 버튼에서만 일어난다.
- **구매 실패 문구 분기.** `_purchase_error_message()`가 잔액 부족 / 없는 항목 /
  통신 실패를 각각 다르게 안내한다.
- **미리보기 카드 개편.** 5×5 격자가 이제 칸 **세 종류**(기본/채우기/비우기)를 전부
  보여준다. 범례도 채우기·비우기 칸 위 6개(전부 고정색이라 꾸미기로 못 바꿈)에서,
  기본 칸 위 3개로 바꿨다 — 기본 칸이 "글자색" 선택이 실제로 적용되는 유일한 곳이라
  이쪽이 진짜 미리보기다.
- **텍스처 반영.** 배경 타일·배경 팝업 스와치는 `background_swatch()`로 사진 축소본을
  보여주고, 테마 스와치와 미리보기 카드의 격자 뒷면에도 같은 사진을 깐다.
- **미리보기 범례 글자색을 `text_secondary` → `text_primary`로 변경.** 범례는 카드 배경
  (고른 배경색) 위에 얹히는데, `text_secondary`는 흰 툴바용이라 어두운 배경 프리셋에서
  읽히지 않는다.
- **스킨 이름 입력 유실 방지.** 입력 중 서버 응답이 도착하면 팝업이 다시 그려지며
  LineEdit이 새로 만들어진다. `text_changed`로 초안을 `_skin_name_draft`에 흘려둔다.
- 상단바 "상점" 버튼 → **"픽 충전"**으로 문구 변경(상점의 역할이 바뀌었으므로).

#### `scripts/ui/customize_presets.gd`

- **`THEMES` 상수 신설.** 테마 = 배경/채우기색/비우기색/글자색 4개를 한 번에 세팅하는
  묶음. `SettingsManager.saved_skins`와 필드가 완전히 같다.
  - 무료 4종: 클래식 / 웜 베이지 / 민트 / 미드나잇 (기존 무료 색 조합)
  - 유료 4종: **나무 / 나뭇잎 / 물 / 메탈, 각 800픽**
    (`docs/pricing.xlsx`의 "특수 텍스쳐" 등급)
- **`unlocked_by` 필드 도입.** 테마 전용색은 낱개로 팔지 않고 테마를 사야 열린다.
  서버 `owned_items`에는 테마 id 하나만 기록되고 색 id는 따로 팔지 않는다.
  → 낱개 구매(`price`)와 소유 판정 방식이 다르므로 `is_unlocked()` / `purchase_target()`
  헬퍼를 통해서만 판단할 것.
- **모든 배경 프리셋에 `cell_default` 추가** — 아래 game.gd 버그 수정 참고.
- `apply_theme()`, `current_theme_id()`, `is_unlocked()`, `purchase_target()` 추가.
- `apply_purchased_item()`에 `theme_` 접두사 분기 추가.
- 신규 색 16종(테마 4종 × 배경/채우기/비우기/글자색) 추가. 전부 WCAG 대비를
  계산해서 골랐다 — `text_primary`/배경 8.99~11.64, `text_secondary`/배경 4.79~5.98,
  칸 위 고정 글자색 대비 5.97~15.85.
- **텍스처 3종 연결.** `bg_wood` / `bg_water` / `bg_metal`에 `texture`(게임 배경 전체)와
  `thumb`(꾸미기 스와치용 160×160) 필드 추가. **나뭇잎은 소스 이미지가 없어 평면 색상**이며,
  `assets/themes/leaf.jpg` + `thumb/leaf.jpg`를 넣고 `bg_leaf`에 두 필드만 추가하면
  바로 동작한다(폰트/BGM과 같이, 파일이 없으면 조용히 평면 색으로 남는다).
- **실제 사진에 맞춰 3개 테마 팔레트 전면 교체.** 소스 이미지가 다크 월넛·밝은 바다·
  체커 플레이트라, 처음 잡아둔 색(라이트 오크 등)과 어긋나서 사진에서 뽑은 평균색
  기준으로 다시 만들었다.
  - `bg_wood` 라이트 오크 `#EFE0CB` + 어두운 글자 → **다크 월넛 `#40261A` + 밝은 글자**
  - `bg_water` `#DCEAF2` → **`#9AB9C9`**(사진 평균), 어두운 글자 유지
  - `bg_metal` `#3A3E44` → **`#3E3E3E`**(사진 평균)
  - 딸린 채우기/비우기/글자색 12종도 같이 재조정
- **`text_secondary`의 의미를 확정하고 미드나잇/차콜 로즈를 수정.**
  - *왜*: `text_secondary`는 게임 화면 하단 툴바(`_build_toolbar()`가 **항상**
    `bg_surface`=`#FFFFFF` 패널을 쓴다)의 "채우기/비우기/메모/실행취소" 라벨과 난이도
    알약에 쓰인다. 그런데 미드나잇(`#A39C8C`)·차콜 로즈(`#B39CA8`)는 밝은 색이라
    **흰 툴바 위에서 대비 2.73 / 2.55 — 주 조작 버튼 글자가 안 읽혔다.**
    각각 `#6E6A60`(5.39) / `#6B5560`(6.79)으로 교체.
  - **`text_secondary`를 밝은 색으로 되돌리지 말 것.** 이 값은 "항상 흰색인 앱 크롬 위의
    보조 글자"용이다. 테마 배경 위에 얹는 글자는 `text_primary`를 쓴다.
- **`theme_warm`의 채우기색을 테라코타 → 브릭 레드로 교체.** 테라코타(`#CC6B49`) 위의
  고정 클루 글자색(`#FAFAFA`)이 대비 3.49로 미달이었다. 브릭 레드는 7.28.
  (테라코타 자체는 낱개 선택지로 그대로 남는다 — 이미 고른 사용자가 있을 수 있어
  색값은 건드리지 않았다. 다만 그 조합은 여전히 3.49다.)

#### `scripts/ui/ui_kit.gd` — 헬퍼 세대 교체

- **제거**: `build_swatch_category()`, `build_icon_category()`, `build_font_category()`,
  `build_bgm_category()`, `_add_lock_overlay()` (모두 옛 세로 목록 전용)
- **추가**:
  - `build_category_tile()` — 꾸미기 2열 그리드의 타일 하나
  - `build_sheet()` — 바텀 시트 뼈대. `{root, body, footer}`를 돌려주고 호출부가 채운다
  - `build_picker_item()` — 시트 그리드 안의 선택지 하나
  - `build_purchase_confirm_bar()` — 구매 2단계의 확인 바
  - `color_swatch()` / `theme_swatch()` / `text_swatch()` — 선택지 미리보기 조각
  - `build_background()` — 텍스처가 있으면 사진, 없으면 평면 색인 전체 화면 배경
  - `texture_swatch()` / `background_swatch()` — 사진 축소본 스와치. 반경을 6으로 작게
    두는데, `TextureRect`는 둥근 모서리로 잘리지 않아 반경이 크면 사진의 각진 모서리와
    패널 테두리가 어긋나 보이기 때문이다
  - `theme_swatch()`에 `bg_thumb` 인자 추가 — 미니 보드 배경에 사진을 깔아서
    스와치만 봐도 나무/물/메탈인 걸 알 수 있게
  - `format_pix()` — `◆ 800` 형식(원화 가격과 헷갈리지 않도록 항상 ◆를 붙인다)
- `_load_preset_font()` → **`preset_font()`로 이름 변경**(다른 파일에서 쓰게 됐으므로).
- 잠긴 항목 표시 방식 변경: 반투명 막 + 자물쇠로 통째로 덮는 대신, 스와치만 흐리게
  하고 상태 줄에 `🔒 ◆ 800`을 **글자로** 적는다.
  - *왜*: 예전엔 가격이 `tooltip_text`에만 있었는데 **툴팁은 터치 기기에서 아예 뜨지
    않는다.** 화면에는 🔒만 보였고, 그걸 탭하면 확인 없이 즉시 80픽이 빠졌다.
    가격은 반드시 화면에 글자로 있어야 한다. **툴팁으로 되돌리지 말 것.**

#### `scripts/ui/shop.gd` — 역할 축소 (518줄 → 약 340줄)

- **"단품" 탭 삭제.** 꾸미기 화면과 똑같은 스와치 목록을 똑같은 헬퍼로 그리는 완전한
  복제본이었다(하단 탭바도 두 화면 모두 "꾸미기"를 활성으로 표시해서 사용자
  입장에선 구분할 이유가 없었다). 코스메틱 구매는 꾸미기 화면에서만 한다.
  → **상점 = 픽을 얻는 곳, 꾸미기 = 픽을 쓰는 곳.**
- **탭바 자체 제거.** 남은 "패키지"(카드 1장) + "재화구매"를 한 페이지로 합쳤다.
  구성: 무료로 픽 받기 / 픽 충전 / 이용권.
- **뼈대·내용 분리**(`_build_shell()` + `_refresh_dynamic()`). 예전 `_refresh()`는
  탭바까지 포함해 화면 전체를 다시 만들어서, 항목을 하나 고를 때마다 **스크롤이
  맨 위로 튀었다**. customize.gd가 이미 같은 이유로 쓰던 방식을 적용.
- 코스메틱 관련 상태·핸들러(`_owned_items`, `item_purchased` 연결, 스와치 콜백 7종) 제거.

#### `scripts/ui/game.gd`

- 배경을 `ColorRect` 고정에서 `UIKit.build_background()` 호출로 교체 — 배경 프리셋에
  `texture`가 있으면 사진을, 없으면 예전처럼 평면 색을 깐다.
- `_apply_customization()`에 `_colors.cell_default` 덮어쓰기 한 줄 추가.
  - **버그 수정**: 미확정 칸의 클루 숫자는 `text_primary`로 그려지는데, 칸 색은
    `Palette`의 크림색 `#EAE3D3` **고정**이었다. 그래서 어두운 배경 프리셋
    (미드나잇 / 차콜 로즈)을 고르면 밝은 글자가 크림색 칸에 얹혀 **대비 1.16 —
    사실상 안 보였다.** 이제 배경 프리셋이 `cell_default`도 같이 들고 있어서
    대비가 5.64~8.38로 돌아온다. 메탈 테마(어두운 배경)가 성립하려면 필수인 수정.
- **"단서 하나 보기" 사전 검사 보강.** 이웃 9칸이 이미 전부 정답대로 확정돼 있으면
  픽을 쓰기 전에 막고 안내한다.
  - *왜*: 예전 검사는 "숫자가 보이는 단서 칸인가"만 봤다. 이웃이 이미 다 확정된
    단서를 고르면 **60픽이 빠지고 보드는 하나도 안 바뀌었다.**
- **`_is_cell_resolved()` / `_clue_has_unresolved_neighbor()` 헬퍼 추가.**
  "한 칸 보기"가 인라인으로 갖고 있던 확정 판정(`is_cell_correct` + EMPTY/MARKED
  제외)을 빼내서 두 힌트가 같은 기준을 보게 했다.
- **`_on_cell_touched()`에 `_finished` 가드 추가.** 결과 화면으로 넘어가는
  `change_scene_to_file()`은 프레임 끝으로 미뤄지므로, 그 사이 들어온 탭이 이미
  끝난 판의 상태를 또 바꿀 수 있었다.
- **화면 꺼짐 방지를 이 화면에서만 켠다.** `_ready()`에서
  `DisplayServer.screen_set_keep_on(true)`, `_exit_tree()`에서 되돌린다. 앱 전역
  설정은 `project.godot`에서 껐다 — 메뉴·상점에서까지 켜두면 배터리만 먹는다.
- **효과음 3곳 연결** — 칸 조작(`play_tap`), 실수(`play_mistake`, 진동 동반),
  퍼즐 완성(`play_complete`).

#### `scripts/autoload/ShopClient.gd`

- `item_purchased` 시그널에 **`error_code: String` 인자 추가** (5번째).
  - *왜*: 서버는 402 `insufficient_balance` / 500 `purchase_failed` / 400 `unknown_item`을
    구분해서 주는데 클라이언트가 그 값을 버려서, 화면이 "픽이 부족하거나 구매에
    실패했어요"라는 한 문장만 띄웠다. 사용자는 재시도해야 할지 충전해야 할지
    알 수 없었다.
  - 시그널을 구독하는 쪽(`customize.gd`)의 핸들러 시그니처도 같이 바꿔야 한다.
- 실패 시 `balance`를 `0`이 아니라 **`-1`**(아직 모름)로 보낸다. 실패 응답에는 잔액이
  없는데 0을 흘려보내면 화면이 "픽 0개"라고 거짓 표시를 한다.

#### `scripts/autoload/MusicManager.gd`

- 주석 한 줄 수정("꾸미기/상점 화면" → "꾸미기 화면"). 상점이 더는 BGM을 바꾸지 않음.

#### `scripts/autoload/AdManager.gd` · `scripts/ui/game_over.gd` · `scripts/ui/shop.gd`

- **보상형 광고 버튼에서 `add_ad_count(30)` 호출 제거** (game_over.gd의 "광고 보고
  이어하기", shop.gd의 "광고 보고 픽 받기"). 전면광고 페이싱 자체는 그대로 살아
  있고, "게임을 플레이했다"는 행동(`add_ad_count_for_difficulty`)만 카운트를 쌓는다.
  - *왜*: 적립량(30)이 임계값 `AD_COUNT_THRESHOLD`(30)와 같아서, 두 버튼은 누를
    때마다 **반드시** 전면광고를 먼저 띄우고 곧이어 보상형 광고를 띄웠다. 광고
    두 개가 연속으로 나오는 셈이라 사용자 경험이 나쁘고 AdMob이 권장하지 않는
    형태다. (지금은 광고가 전부 스텁이라 증상이 드러나지 않았다.)
  - `docs/pricing.xlsx`는 그 두 행동에도 adcount 30을 적립하라고 적어놨지만
    **의도적으로 따르지 않는다.** AdManager 주석에 이유를 남겨뒀다 — 시트를 보고
    되돌리지 말 것.

#### `scripts/ui/tutorial.gd`

- **"칠하기와 지우기" 페이지에 도구 토글 지우기 설명 추가** — "같은 도구로 한 번 더
  누르면 원래대로 돌아간다(지우개 도구 없음)".
- **"메모" 페이지에 같은 색 재탭 지우기 + 정답 판정 제외 설명 추가.**
- **"막히면 힌트" 페이지 신설**(5번째) — 힌트 3종이 각각 무엇을 하는지, 데일리
  퍼즐에서는 못 쓴다는 것.
  - *왜*: 이 정보들은 [game.gd](scripts/ui/game.gd)의 `tooltip_text`에만 있었는데,
    **안드로이드 터치 환경에서는 툴팁이 아예 뜨지 않는다** — 즉 설명이 없는 것과
    같았다. 게임 화면에 문구를 더 욱여넣는 대신 튜토리얼에서 짚기로 했다.
    (game.gd의 툴팁 자체는 데스크톱에서 여전히 쓸모가 있어 남겨뒀다.)
  - 가격은 튜토리얼에 적지 않는다 — 버튼에 이미 있고, `CustomizePresets.HINTS`와
    서버 가격표가 바뀔 때 같이 고쳐야 하는 중복을 만들지 않기 위함.

#### `project.godot` — 모바일 동작 3가지

- **`application/config/quit_on_go_back=false`.** 엔진 기본값(true)이면 안드로이드
  하드웨어 뒤로가기가 **어느 화면에서든 앱을 즉시 종료**한다 — 퍼즐 풀던 중에 눌러도
  그대로 꺼져서 사용자에겐 "앱이 죽었다"로 보였다. 이제 화면마다
  `NOTIFICATION_WM_GO_BACK_REQUEST`를 직접 받는다.
  - ⚠️ **이 값을 true로 되돌리면** 아래 화면별 처리가 전부 무시되고 다시 즉시 종료된다.
- **`display/window/energy_saving/keep_screen_on=false`.** 엔진 기본값은 true라 메뉴·
  상점에서까지 화면이 안 꺼져 배터리를 먹는다. 전역으로는 끄고, 실제로 오래
  들여다보는 게임 화면에서만 `game.gd`가 켰다가 나갈 때 되돌린다.
- `SfxManager` 오토로드 등록.

#### `scripts/autoload/SfxManager.gd` — 신규 (효과음 · 진동)

- **파서 오류 수정** (에디터에서 처음 열었을 때 발견): `for sfx_name in ["tap", ...]`의
  반복 변수가 Variant라 `var path := SFX_DIR + sfx_name + ".wav"`에서
  "Cannot infer the type of path variable"이 났다. `for sfx_name: String in [...]`으로
  반복 변수에 타입을 명시해 해결.
  - 이 종류는 **정적 검사로는 못 잡는다** — 참조·괄호·들여쓰기는 다 맞고 타입
    추론만 실패하므로 Godot 파서를 실제로 돌려야 나온다. 같은 형태를 전 파일에서
    다시 훑었고(`for ... in [배열 리터럴]` 65곳) 나머지는 전부 반복 변수를
    `add_theme_constant_override()` 인자로만 써서 추론이 필요 없었다.
  - 같은 김에 파일 내 중복 정의와 시그널↔핸들러 인자 수도 전수 대조했다(이상 없음).

- 효과음 재생과 진동을 담당. BGM(`MusicManager`)과 나눈 이유는 설정에서 볼륨을
  각각 조절해야 하기 때문이다.
- 플레이어를 4개 돌려 쓴다 — 하나면 칸을 빠르게 여러 개 칠할 때 앞 소리가 잘려
  뚝뚝 끊긴다. 탭 소리는 0.04초 최소 간격을 둬서 연타가 소음이 되지 않게 한다.
- 파일이 없으면 조용히 아무 것도 재생하지 않는다(폰트/BGM과 같은 태도).

#### `assets/sounds/sfx/` — 신규 (임시 효과음)

| 파일 | 언제 | 크기 |
|---|---|---|
| `tap.wav` | 칸을 칠하거나 지울 때 | 2 KB |
| `mistake.wav` | 도전 모드에서 틀렸을 때(진동 동반) | 10 KB |
| `complete.wav` | 퍼즐 완성 | 26 KB |

- ⚠️ **전부 자리표시자다.** 외부 에셋 라이선스 문제 없이 "일단 소리는 나게" 하려고
  파이썬 표준 `wave` 모듈로 합성한 단순 톤(22 kHz 모노)이다. 실제 음향 디자인으로
  교체해야 한다 — 파일 이름만 유지하면 바꿔 끼우기만 하면 된다. 남은 일에 넣어뒀다.

#### `scripts/autoload/SettingsManager.gd`

- **`DIFFICULTY_LABELS` + `difficulty_label()` 신설.** 난이도 이름이
  `game.gd`/`game_over.gd`/`puzzle_complete.gd`/`leaderboard.gd`에 **똑같이 4벌**
  복사돼 있었다. 난이도 enum을 소유한 여기 하나로 모았다.
- `bgm_volume` / `sfx_volume` / `vibration_enabled` / `notifications_enabled` 추가
  (설정 파일의 `[audio]` 절에 저장).
  - `notifications_enabled`는 **값을 저장만 하고 실제로 알림을 보내지 않는다** —
    푸시 인프라도 안드로이드 13+ `POST_NOTIFICATIONS` 권한 요청도 아직 없다.
    화면 문구도 "준비 중"임을 밝히고 있으니 같이 유지할 것.

#### `scripts/autoload/MusicManager.gd`

- **`apply_volume()`을 `refresh()`에서 분리.** 설정의 배경음악 슬라이더는 드래그하는
  동안 계속 호출되는데, 곡을 다시 로드하는 `refresh()`를 부르면 **슬라이더를 움직일
  때마다 음악이 처음부터 다시 재생된다.**

#### `scripts/ui/settings.gd`

- **"소리와 알림" 절 신설** — 배경음악 볼륨 / 효과음 볼륨 / 진동 / 알림 받기.
- `_build_slider_row()`에 `on_release` 인자 추가. 효과음 슬라이더는 **손을 뗐을 때만**
  한 번 미리듣기를 재생한다(드래그 내내 울리면 시끄럽다). `drag_ended` 사용.
- 볼륨 0은 "꺼짐"으로 표시한다.

#### 화면 8곳 — 하드웨어 뒤로가기 처리

| 화면 | 뒤로가기 동작 |
|---|---|
| 메인 | 프로필 모달이 떠 있으면 닫기, 아니면 **2초 안에 두 번 눌러야 종료** |
| 게임 | 상단 뒤로가기와 동일(힌트 차감 대기 중이면 무시) |
| 꾸미기 | 선택 팝업이 떠 있으면 팝업만 닫기, 아니면 메인으로 |
| 상점 · 설정 · 리더보드 | 메인으로 |
| 퍼즐 완료 | 메인으로 |
| 게임 오버 | "포기하기"와 동일 |
| 튜토리얼 | 앞 장으로, 첫 장이면 "건너뛰기"와 동일 |

#### 화면 7곳 — 노치/상태바 안전영역

- `UIKit.safe_area_top()` 신설. `DisplayServer.get_display_safe_area()`를 논리 해상도
  (540×960)로 환산해 상단바 여백에 더한다. 데스크톱에서는 0이라 아무 변화가 없다.
- 그 자리는 전체 화면 배경(ColorRect 또는 테마 텍스처)이 **이미 덮고 있어서** 따로
  칠하지 않는다 — 여백만 밀어내면 제목·타이머가 노치 아래로 내려간다.
- 상단 여백이 화면마다 28/24/22로 제각각이던 것도 `UIKit.TOP_BAR_MARGIN`(24) 하나로
  통일했다. 좌우 여백은 화면별 디자인이라 그대로 뒀다(게임 18, 나머지 20).

#### UI 개선 — 터치 타깃 (`ui_kit.gd` + 화면 6곳)

- **`UIKit.MIN_TOUCH := 44` 신설**하고 작은 버튼들을 전부 올렸다.
  - `main.gd` 닉네임 편집 `✎` **26×26 → 44×44**, 아바타 36 → 44, 리더보드 버튼 높이 36 → 44
  - `settings.gd` 토글·액션 버튼 58×32 → 64×44
  - `leaderboard.gd` 날짜 탭 높이 36 → 44, **"신고" 버튼은 크기 지정 자체가 없었다** → 44×44
  - `shop.gd` 구매 버튼 높이 36 → 44, `ui_kit` 팝업 닫기 36 → 44, 확인 바 버튼 40 → 44
  - `game.gd` 메모 스와치 **34 → 42**(6개가 한 줄에 들어가야 해서 44는 불가)
  - 하단 탭바 항목에 높이 44 지정
- *왜*: 기준 해상도가 540 폭이라 보통 폰(360dp)에서 **논리 1px ≈ 0.67dp**다.
  26px짜리 버튼은 실제로 약 17dp(3.3mm)로, 안드로이드 권장 48dp의 3분의 1이었다.
- ⚠️ **44도 권장치에는 못 미친다**(약 29dp). 72px로 올리면 툴바 4버튼·메모 6색·
  하단 탭바가 한 줄에 안 들어가서 레이아웃이 무너진다. 제대로 맞추려면 기준
  해상도를 360 폭으로 낮추고 모든 크기를 다시 잡아야 한다 — 남은 일에 넣었다.

#### UI 개선 — 상점 내비게이션 (`ui_kit.gd` + 화면 5곳)

- **하단 탭바에 "상점" 탭 추가** (꾸미기 / 상점 / 홈 / 설정).
- *왜*: 이번에 상점을 재화 전용으로 갈라놓고 내비게이션은 그대로 뒀더니, 상점
  화면이 **"꾸미기"를 활성 탭으로 표시**하는 거짓말이 남았고 진입로도 꾸미기 안의
  "픽 충전" 하나뿐이라 너무 깊었다.
- **게임 화면의 픽 잔액 칩을 누르면 상점으로 간다.** 이 화면만 하단 탭바가 없어서,
  힌트를 쓰다 픽이 떨어지면 나갈 길이 없었다(홈 → 상점으로 세 번 이동).
  진행 상황은 매 수마다 자동저장되므로 나갔다 와도 그대로다.
  - `build_pix_chip()`에 `on_pressed` 인자 추가. 투명 히트 버튼을 **마지막 자식으로**
    붙여야 한다 — 앞에 붙이면 위에 깔리는 `MarginContainer`가(Container 기본
    `mouse_filter`가 STOP) 클릭을 먼저 삼켜 버튼이 죽는다.
- 게임 화면의 픽 부족 안내를 꾸미기와 같이 충전 경로까지 알려주도록 통일했다.

#### UI 개선 — "이어하기" (`SaveManager.gd`, `main.gd`)

- **`SaveManager.peek_saved_game()` 신설.** 저장 파일에서 요약(크기·난이도·경과
  시간·데일리 여부)만 읽고 `GameManager`는 건드리지 않는다 — `load_saved_game()`은
  판을 실제로 올려버려서 이 용도로 쓸 수 없다. 조회가 세이브를 지우지도 않는다.
- 버튼이 `"이어하기"` 네 글자에서 **`이어하기` + `보통 12×12 · 03:24 진행 중`**
  두 줄로 바뀌었다. 무슨 판을 이어가는지 누르기 전에 알 수 있다.
- 데일리는 난이도 이름 대신 "데일리"로 적는다 — 그 난이도는 요일이 정하는 거라
  사용자가 고른 값이 아니다.

#### UI 개선 — 커스텀 난이도 팝업 (`main.gd`)

- **"커스텀" 카드를 누르면 이제 모달이 뜬다.** 격자 크기·단서 공개 비율을 그 자리에서
  정하고 "시작하기"로 진행한다.
- *왜*: 카드 설명은 "직접 설정"인데 누르면 **설정 화면을 거치지 않고 마지막 값으로
  곧바로 게임이 시작**됐다. 값은 설정 화면에서만 바꿀 수 있어서, 무엇이 시작되는지
  모른 채 누르게 됐다.
- 초안(`_custom_grid_draft` 등)을 따로 들고 있다가 "시작하기"에서만 반영한다 —
  취소하면 원래 설정이 그대로 남아야 한다.
- 하드웨어 뒤로가기는 이 모달을 먼저 닫는다.

#### UI 개선 — 토스트 겹침 (`ui_kit.gd`, `puzzle_complete.gd`)

- **최대 3줄 스택으로 교체.** 아래에서 위로 쌓고, 4번째가 오면 **가장 오래된 것을
  즉시 밀어낸다.** 등장은 살짝 아래에서 올라오며 페이드인, 퇴장은 위로 올라가며
  페이드아웃 — 방향이 같아서 "밀려 올라가 사라진다"로 읽힌다.
- *왜*: 예전엔 호출마다 독립된 노드를 **정확히 같은 사각형**에 만들어서, 1.6초 안에
  두 개가 뜨면 둘 다 안 읽혔다. 게임 화면은 호출부가 13곳인데 기준선이 전부 같아
  늘 충돌했다 — "칸을 선택하세요" 안내를 읽고 바로 누르면 그 위에 "이미 확정된
  칸이에요"가 겹치는 식으로, 가장 흔한 경로에서 터졌다.
- `show_toast()`가 static이라 상태를 못 들어서, 살아 있는 토스트는 **씬 그룹**
  (`ui_toast`)으로 추적한다. 그룹에서 빠지는 순간 "사라지는 중"이 되어 자리
  계산에서 제외되므로, `_dismiss_toast()`는 두 번 불려도 안전하다.
- 나이 비교는 그룹 순서가 아니라 `born`(마이크로초 타임스탬프)으로 한다 —
  그룹 순서에 의존하지 않기 위함.
- 배치는 **한 프레임 기다린 뒤** 한다. 방금 붙인 노드는 그 프레임에 크기가 0이라,
  높이를 모르면 위로 얼마나 쌓을지 계산할 수 없다.
- 기준선(`bottom_offset`)은 화면마다 다르게 유지한다(게임 160, 나머지 90) —
  게임 화면은 하단 툴바를 피해야 한다. **한 화면 안에서는 반드시 같은 값을 쓸 것.**
  서로 다르면 스택 간격이 어긋난다. `puzzle_complete.gd`가 겹침을 피하려고 쓰던
  150은 이제 필요 없어져서 90으로 되돌렸다.
- 게임 화면 기준 스택 전체 높이는 136px(3줄), 960 화면에서 상단 여유 624px.

#### 안드로이드 빌드 준비 (2026-09-05)

- **`export_presets.cfg` 신설** — 안드로이드 프리셋이 아예 없어서 APK를 만들 수
  없었다. 패키지명 `com.devsel.dailymosaic`, **INTERNET 권한 on**(없으면
  리더보드·상점이 통째로 죽는다), arm64-v8a 단일 아키텍처, 출력 `build/`.
  - `gradle_build/use_gradle_build=false`로 시작한다. 안드로이드 빌드 템플릿을
    설치하지 않고도 바로 테스트 APK를 뽑을 수 있게 하기 위함이다.
    **AdMob·Play Billing 플러그인을 붙일 때 반드시 `true`로 바꿔야 한다**
    (플러그인은 Gradle 빌드에서만 동작한다).
  - armeabi-v7a는 껐다. 테스트용이라 필요 없고 용량만 늘어난다 — Play에 올릴 때
    32비트 지원이 필요하면 그때 켠다.
- **`.gitignore`에서 `export_presets.cfg` 제외를 해제**했다.
  - *왜*: 이게 빠져 있으면 저장소를 새로 받은 사람이 안드로이드 빌드를 **아예 할 수
    없다**(패키지명·권한·아키텍처 정의가 전부 이 파일에 있다).
  - ⚠️ **대신 키스토어 비밀번호를 이 파일에 넣지 말 것.** Godot 내보내기 대화창에
    타이핑하면 평문으로 저장된다. 릴리스 서명은 `GODOT_ANDROID_KEYSTORE_RELEASE_*`
    환경 변수를 쓴다. 이유는 `.gitignore`에도 적어뒀다.
- **`backend/`와 `docs/`에 `.gdignore` 추가.** Godot이 프로젝트 폴더 전체를 스캔하는데
  `backend/*/node_modules`만 760MB라 에디터가 켜질 때마다 그걸 다 훑고 있었다.
  `.gdignore`가 있으면 스캔·임포트·내보내기에서 통째로 빠진다.
- **`backend/shop/wrangler.toml`의 `PACKAGE_NAME`**을 placeholder에서
  `com.devsel.dailymosaic`으로 채웠다. Play 결제 검증이 이 값으로 패키지를 확인한다.

#### 광고 제거 이용권을 실제로 적용 (`scripts/autoload/AdManager.gd`)

- **`show_interstitial_ad()`에 이용권 게이트 추가.** 예전엔 `AdManager`가
  `ShopClient`의 entitlement를 한 번도 조회하지 않아서, **3,000원을 내고 광고 제거를
  사도 전면광고가 그대로 나갔다.** 광고 플러그인을 붙이는 순간 가장 먼저 터질
  문제였다(지금은 광고가 스텁이라 증상이 안 보였을 뿐).
- `_ready()`에서 `ShopClient.fetch_entitlements()`를 부르고
  `entitlements_fetched`를 구독한다. 상점 화면도 같은 시그널을 쓰므로 거기서
  조회할 때마다 같이 최신화된다(오토로드 순서상 ShopClient가 먼저 올라온다).
- 만료 시각을 **로컬에도 캐시**한다(`user://ad_pacing.cfg`). 오프라인이라 조회가
  실패했다고 이미 돈을 낸 사용자에게 광고를 보여줄 순 없다. 로컬 값을 조작해봐야
  자기가 볼 광고를 줄이는 정도라 픽처럼 재화가 걸린 문제가 아니다.
- **보상형 광고는 막지 않는다.** 상품 설명이 "전면광고가 뜨지 않아요"이고, 보상형은
  사용자가 픽을 받으려고 스스로 고르는 것이라 제거 대상이 아니다.

#### 실기 확인에서 나온 수정 (2026-09-05)

에디터에서 실제로 돌려보고 나온 것들.

- **[크래시] 게임오버 시 `Cannot call method 'create_timer' on a null value`** —
  `ui_kit.gd`. 토스트를 스택으로 바꾸며 넣은 `await ...process_frame` 때문에
  **다음 프레임에 깨어났을 땐 씬이 이미 교체돼 `parent`가 해제된 상태**가 됐고,
  그 뒤 `parent.get_tree()`가 null이라 터졌다. 게임오버는 "틀렸어요! (5/5)"
  토스트 직후 씬을 바꾸므로 100% 재현됐다.
  - 고침: `SceneTree`를 함수 첫머리에 잡아두고 이후 `tree.process_frame` /
    `tree.create_timer()`로 쓴다. SceneTree는 씬 교체와 무관하게 살아 있다.
    각 await 뒤에 `is_instance_valid()` 가드도 넣었다.
  - ⚠️ **await 뒤에 `parent.get_tree()`를 다시 부르지 말 것.** 같은 크래시가 난다.
- **[레이아웃] 픽 400 카드만 세로 정렬이 어긋남** — `shop.gd`. "인기" 알약이
  VBox 안의 한 줄이라 그 높이만큼 아래 내용(◆·수량·가격)을 밀어냈다.
  앵커로 카드 우상단에 겹쳐 띄워 흐름에서 뺐다.
- **[레이아웃] 광고 제거 "구매" 버튼 글자가 알약 테두리에 붙음** — 옆 가격 라벨이
  남는 폭을 다 가져가서 버튼이 글자 크기만큼만 좁아진다. `apply_flat_button()`에
  `h_padding` 인자를 추가해 좌우 18px 여백을 줬다(StyleBox의 content_margin).
- **[누락] 데일리 퍼즐을 완성해도 아무 반응이 없음** — `puzzle_complete.gd`.
  원인이 둘 겹쳐 있었다.
  1. 완료 화면에 **데일리를 구분하는 요소가 하나도 없었다** — 일반 게임 완료와
     화면이 완전히 동일했다.
  2. 토스트 둘 다 **성공 경로에서 침묵**했다. 픽 보상은 `pix_granted > 0`일 때만,
     순위 제출은 `already_submitted`일 때만 말했다 — 즉 **데일리를 처음 깬 경우가
     정확히 그 침묵 구간**이었다.
  - 고침: 부제를 "오늘의 데일리 퍼즐을 완성했어요"로 바꾸고 날짜 줄을 추가.
    제출 결과는 **성공/이미 기록됨/실패 세 경우를 모두** 알린다.
  - 실패도 알리도록 바꾼 이유: 성공만 말하면 침묵이 "실패"와 "아직 응답 안 옴"
    둘 다를 뜻하게 되어 오히려 더 헷갈린다. 예전의 "실패는 조용히" 결정을
    의도적으로 뒤집은 것이다.

#### UI 개선 — 리더보드 구분선 (`leaderboard.gd`)

- `_build_divider()`가 이름만 divider고 **실제로는 4px 투명 여백**이었다. 상위
  목록 아래 내 기록이 붙을 때 순위가 `#5 → #127`로 튀는 게 그냥 다음 줄처럼 보였다.
  실선 + "내 기록" 라벨로 바꿔 눈에 보이는 경계를 만들었다.

#### UI 개선 — 설정 토글이 스크롤을 튕기던 문제 (`settings.gd`)

- 토글 콜백이 `_refresh()`로 화면을 통째로 다시 그려서, 켤 때마다 **스크롤이 맨 위로
  튀었다.** "소리와 알림" 4항목을 아래쪽에 추가하면서 눈에 띄게 된 문제다.
- 토글 버튼이 자기 모양만 제자리에서 갱신하도록 바꿨다(`_style_toggle_button`).
- 난이도 커스텀·도전 모드 토글은 슬라이더가 나타나거나 확인창을 취소했을 때
  되돌려야 해서 **여전히 `_refresh()`가 필요하다** — 그쪽 콜백이 직접 부른다.

#### `assets/themes/` — 신규 (텍스처 에셋)

사용자가 넣어준 원본 사진 3장을 게임에서 쓸 수 있게 가공했다.

| 파일 | 용도 |
|---|---|
| `wood.jpg` / `water.jpg` / `metal.jpg` | 게임 화면 배경 (1080×1920, 412/249/115 KB) |
| `thumb/*.jpg` | 꾸미기 스와치·미리보기용 정사각 축소본 (160×160, 각 5 KB) |
| `_source/*.jpg` | 원본 보관. `.gdignore`로 Godot 임포트에서 제외 |

- **원본을 그대로 쓰면 안 되는 이유**: 3장 합계 **58.5 MB**, 최대 **8918×5096**.
  APK가 그만큼 커지고, 8918px는 많은 모바일 GPU의 최대 텍스처 크기(4096/8192)를
  넘으며, 한 장을 펼치면 VRAM만 180 MB다. 9:16 중앙 크롭 + 1080×1920 + JPEG q82로
  가공해 **0.77 MB**(1/76)로 줄였다. 원본은 지우지 않고 `_source/`로 옮겨뒀다.
- **밝기 대역을 이미지에 구워넣었다.** 게임 화면의 뒤로가기 `←`와 타이머는 패널 없이
  배경 위에 바로 놓이므로([game.gd](scripts/ui/game.gd)의 `_build_top_bar()`), 사진을
  그대로 깔면 밝은 부분에서 글자가 사라진다. 그래서 각 사진의 휘도를 좁은 대역으로
  압축했고, `text_primary`가 **사진 어느 픽셀 위에서도** 4.5:1을 넘도록 맞췄다.
  - 나무 `L=[0.003, 0.127]` → 최저 대비 **5.11**
  - 물 `L=[0.284, 0.922]` → 최저 대비 **5.08**
  - 메탈 `L=[0.004, 0.133]` → 최저 대비 **4.98**
- 대역은 **저장된 JPEG를 다시 읽어서** 검증했다. 굽기 직전 메모리 값으로만 확인하면
  안 된다 — JPEG 링잉이 대역 밖 픽셀을 만들어내서, 나무는 메모리상 0.127이던 최대
  휘도가 저장 후 0.159로 올라가 대비가 4.33까지 떨어졌었다(대역을 좁혀 재생성).
- **원본 사진으로 갈아끼우거나 밝기 대역을 넓히지 말 것.** 상단바 글자가 묻힌다.
  다시 만들려면 같은 방식(중앙 크롭 → 1080×1920 → 휘도 대역 압축 → 저장본 실측)으로.

#### `backend/shop/README.md`

- **"개발 중 픽 잔액·소유 항목 손대기" 절 추가.** 테마 구매를 시험하려면 픽이
  필요한데, 픽 잔액은 서버가 유일한 기준이라 클라이언트를 고치면 화면만
  거짓말하고 실제 구매는 `insufficient_balance`로 막힌다. D1을 직접 고치는
  `wrangler d1 execute` 명령(채우기·소유항목 직접 추가·되돌리기)과 UID 찾는 법을
  적어뒀다.

#### `README.md`

- 상단에 "같이 보면 좋은 문서" 표 추가(README / CHANGELOG / CLAUDE / 기획안의 역할 구분).
- **9번 "꾸미기 & 상점" 절을 새 구조로 갱신** — 타일+팝업, 테마 8종(유료 4종 텍스처),
  스킨을 테마 팝업으로 흡수, 상점의 3탭 → 재화 전용 한 페이지, 구매 2단계 확인.
- **전면광고 페이싱 설명 갱신** — 난이도별 플레이만 카운트를 쌓는다는 것과,
  pricing.xlsx의 +30 두 항목을 의도적으로 따르지 않는 이유.
  - *왜*: CLAUDE.md가 README를 "지금 무엇이 동작하는가"로 정의했는데, 이번 변경으로
    설명이 실제와 어긋난 채 남아 있었다(없어진 "단품/패키지/재화구매" 3탭을 여전히
    설명하는 등).

#### 신규 파일

- **`CHANGELOG.md`** (이 파일) — 파일별 변경 이력. 앞으로 모든 작업이 여기 기록된다.
- **`CLAUDE.md`** — 이 저장소에서 코드를 고칠 때의 규칙. 변경 이력 기록 의무,
  "안 되는 걸 되는 척하지 않는다", 가격은 서버 기준, 프리셋 id 불변, UI 조립 방식
  (뼈대·내용 분리, `pin_default_font`, 툴팁 금지 등), 작업 환경 제약(Godot 미설치).

#### `backend/shop/src/index.js`

- `PIX_ITEM_PRICES`에 `theme_wood` / `theme_leaf` / `theme_water` / `theme_metal` = **800** 추가.
  - 테마 전용색 16종은 낱개로 팔지 않으므로 이 표에 넣지 않는다. 소유 판정은
    항상 테마 id 하나로 한다.

### 제거한 코드

지운 것은 전부 **호출부가 없는지 먼저 확인하고** 지웠다(프로젝트 전체를 문자열·주석
인식 스캐너로 훑어 참조 횟수가 정의 1회뿐인 심볼만 대상으로 삼음).

#### `scripts/autoload/StatsManager.gd` — "최근 기록"(`_recent`) 일체

지운 것 (7곳):

| 위치 | 지운 것 |
|---|---|
| 상수 | `const RECENT_SECTION := "recent"` |
| 필드 | `var _recent: Dictionary = {}` |
| `record_completion()` | `_recent = {...}` 갱신 한 줄 |
| 함수 | `get_recent()` |
| 함수 | `_is_valid_recent()` |
| `_save()` | `[recent]` 절 기록 2줄 |
| `_load()` | `[recent]` 절 복원 4줄 |

- **왜**: `get_recent()`를 읽는 유일한 곳이 메인 화면의 "최근 기록" 카드였는데,
  메인을 목업 기준으로 다시 만들면서(`2ce8acb`) 그 카드가 사라졌다. 그 뒤로는
  **쓰기만 하고 아무도 읽지 않는 상태**로 남아, 매 판 완료마다 계산·저장·검증만
  하고 있었다.
- **안전한가**: `_recent`를 읽던 곳이 `get_recent()`와 `_save()`뿐이었고, 통계
  본체(`_stats`)·연속 도전(`current_streak`)과는 완전히 분리된 값이라 다른 기능에
  영향이 없다. 이미 `[recent]` 절이 들어 있는 옛 `stats.cfg`는 그 절을 그냥
  무시한다(`ConfigFile`은 모르는 절이 있어도 정상적으로 읽는다). 파일을 새로 쓸
  때 그 절이 사라질 뿐이다.
- 같은 설명을 `StatsManager.gd` 파일 상단 주석에도 남겨뒀다.

#### 중복 제거 — `_format_seconds()` 4벌

| 지운 곳 | 대체 |
|---|---|
| `main.gd` / `game_over.gd` / `puzzle_complete.gd` / `leaderboard.gd`의 `func _format_seconds()` | `UIKit.format_seconds()` |
| `puzzle_complete.gd`의 `func _format_seconds_or_dash()` | `UIKit.format_seconds_or_dash()` |

- 네 파일의 본문이 **완전히 동일**했고, `game.gd`는 `_update_time_label()`에 같은 식을
  인라인으로 한 번 더 갖고 있었다. CLAUDE.md의 "두 화면이 같은 모양을 쓰면 UIKit으로"
  규칙에 해당한다.
- **100분을 넘겨도 안 깨진다**(확인함). `"%02d"`는 최소 너비라 잘리지 않고
  `100:39`처럼 한 칸 넓어질 뿐이다. 시(hour) 단위로 끊지 않는 건 대부분의 판이
  10분 내외라 `01:23:45`보다 `83:45`가 비교하기 쉽기 때문 — 리더보드도 같은 표기다.

#### 중복 제거 — 난이도 이름 4벌

| 지운 곳 | 대체 |
|---|---|
| `game.gd` / `game_over.gd` / `puzzle_complete.gd` / `leaderboard.gd`의 `const DIFFICULTY_LABELS` | `SettingsManager.difficulty_label()` |
| `main.gd`의 `DIFFICULTY_INFO`(label + desc) | `DIFFICULTY_DESC`(설명만) + 위 함수 |

- 이름 하나 바꾸려면 다섯 파일을 고쳐야 했다. 난이도 enum을 소유한 `SettingsManager`가
  이름도 갖는 게 맞다. `main.gd`만 설명 문구가 더 필요해서 그 부분만 남겼다.

#### 지우지 않은 것 (오탐이었음)

`settings.gd`의 `_show_confirm()` / `_confirm_twice()` / `signal _confirm_resolved`는
한때 죽은 코드로 의심했지만 **살아 있는 코드다** — `_on_challenge_toggle_pressed()`
(settings.gd:320)가 "진행 중인 퍼즐이 있을 때 도전 모드를 바꾸면 이중 확인" 흐름에서
쓴다. 처음 쓴 스캐너가 문자열 리터럴 안의 `#`(예: `"#%d" % rank`)을 주석으로 잘라
그 줄의 참조를 놓쳐서 생긴 오탐이었다. **지우지 말 것.**

### 검증 상태

- ✅ 정적 점검 통과 — 들여쓰기(탭) 일관성, 괄호 균형, self 메서드 호출 전부 정의됨,
  `CustomizePresets`/`UIKit`/`SettingsManager`/`ShopClient` 등 파일 간 참조 전부 해석됨.
- ✅ **대비 검증 전수 통과.** `customize_presets.gd`를 직접 파싱하고 굽힌 JPEG를 실측해서,
  배경 프리셋 11종 × (텍스처 위 / 미확정 칸 위 / 평면 bg 위 / 흰 툴바 위) + 테마 8종 ×
  (채움칸 글자 / 비움칸 글자)를 전부 검사 — 최저 4.98, 미달 0건.
- ❌ **런타임 미검증** — 작업 환경에 Godot이 설치돼 있지 않아 에디터 파서/실행으로
  확인하지 못했다. 레이아웃 높이는 폰트 크기·여백으로 계산해 맞췄지만
  실기 확인이 필요하다.
- ⚠️ JPEG는 Godot 에디터를 한 번 열어야 임포트된다(`.import` 생성). 그 전에는
  `ResourceLoader.exists()`가 false라 평면 색으로 뜬다 — 깨지지는 않는다.

### 작업 통합 시 결정 (2026-09-06)

다른 체크아웃(`new/`)에서 작업한 내용을 원본 저장소로 합치면서 내린 결정.
코드 변경은 **전부 그대로 가져왔고**, 아래 두 가지만 걸러냈다.

- **`assets/themes/_source/`를 `.gitignore`에 넣었다** (위 "남은 일"의 미결 항목 해소).
  - *왜*: 원본 사진 3장이 **59 MB**인데, 게임이 실제로 쓰는 건 가공본
    `assets/themes/*.jpg`(합계 0.77 MB)뿐이다. 원본은 텍스처를 **다시 구울 때만**
    필요하다. 저장소에 넣으면 클론 용량이 68배로 늘고, git은 바이너리를 델타
    압축하지 못해 한 번 들어가면 히스토리에서 빼기도 어렵다.
  - **파일은 로컬 디스크에 그대로 둔다** — 지우지 말 것. 다시 구우려면
    `.gitignore`와 위 `assets/themes/` 절에 적어둔 순서(중앙 9:16 크롭 →
    1080×1920 → 휘도 대역 압축 → 저장본 실측)를 따른다.
  - `_source/.gdignore`도 같이 유지한다. 없으면 Godot이 8918×5096 원본을
    임포트하려 들어 에디터가 느려진다.

- **`project.godot`의 `[animation] compatibility/default_parent_skeleton_in_mesh_instance_3d`
  줄을 제거했다.**
  - *왜*: Godot 4.6 에디터가 프로젝트를 열 때 자동으로 써넣은 3D 스켈레톤 호환
    플래그다. 이 게임에는 `MeshInstance3D`가 한 개도 없어서 아무 효과가 없고,
    CHANGELOG에도 기록이 없는 = 의도한 변경이 아닌 값이다.
  - ⚠️ **에디터를 다시 열면 또 써질 수 있다.** 그때도 같은 이유로 지우면 된다.

- **`config/features`를 `"4.5"` → `"4.6"`으로 올린 것은 그대로 둔다.** 개발에 쓰는
  Godot이 전부 **4.6.1**로 올라갔기 때문이다(확인함). 같이 어긋나 있던 문서 표기도
  맞췄다 — [README.md](./README.md)의 "엔진"·"임포트" 두 줄과 [CLAUDE.md](./CLAUDE.md)
  머리말을 `4.6.1`로 수정.
  - `기획안.md`의 `C-05 게임 엔진은 Godot 4.5.1로 고정`은 **일부러 안 고쳤다.**
    그 문서는 당시 요구사항을 남긴 기록이라 사후 수정하면 이력이 사라진다.
    현재 상태는 README가, 바뀐 경위는 이 줄이 갖는다.

- **`CLAUDE.md`의 `safe.directory=F:/MosaicGame` 안내를 지웠다.** 그 체크아웃에서만
  필요하던 우회책인데 현재 저장소 경로에서는 git이 그냥 동작한다 — 남겨두면 다음
  작업자가 불필요한 플래그를 붙이게 된다.

---

## 출시 이력

커밋 기준. 상세 내용은 `git show <해시>` 참고.

### 2026-09-07

| 커밋 | 내용 |
|---|---|
| `156da85` | 캐시 유효시간을 "값이 언제 바뀌는가"로 다시 잡음 (→ [상세](#2026-09-07--커밋-33bfad9--156da85--실기-테스트-반영-상세)) |
| `5f0f476` | 서버 호출 전수 점검 — 소유항목/이용권/리더보드 순위 캐시 추가 |
| `bc08ede` | 픽 잔액 캐시 신설, 슬라이더 손잡이 알약 모양, 칸 여백 5 |
| `d8ff6a1` | [회귀수정] 칸이 안 보이던 문제, 20×20 규격 통일, 설정 커스텀 난이도 제거 |
| `e706f84` | 칸 여백/정사각형/중앙정렬, 스크롤바 숨김, 꾸미기 입력 개선 |
| `7089505` | 칸 안쪽 여백 신설, 폰트 폭 때문에 행이 밀리던 문제 수정 |
| `d91e5a3` | 기준 해상도를 540 → 384로 낮춤 (화면 전체 1.41배) |
| `5dc15e0` | 실기 1차: 가로모드로 뜨던 문제와 진동 미동작 수정 |
| `33bfad9` | 리더보드를 하단 탭으로 승격 (탭 4개 → 5개) |
| `1c81ccd` | 문서 최신화 — 저작권 서술 정정, README를 실제 코드와 동기화 (→ [상세](#2026-09-07--커밋-1c81ccd--문서-최신화)) |
| `ceb67b2` | CHANGELOG 남은 일을 심각도순으로 재분류하고 5건 재검증 |
| `e64fbf2` | 배경음악을 녹턴·월광 2곡으로 교체, 36MB → 14MB (→ [상세](#2026-09-07--커밋-e64fbf2--배경음악-교체)) |

### 2026-09-06

| 커밋 | 내용 |
|---|---|
| `643590f` | 꾸미기/상점 재구성, 테마 4종, 모바일 마감, 안드로이드 빌드 준비 (→ [상세](#2026-09-06--커밋-643590f--상세)) |

### 2026-09-04

| 커밋 | 내용 |
|---|---|
| `096f94f` | 튜토리얼을 실제 내용이 있는 4장짜리 화면으로 교체 |
| `36ae4cf` | 픽 잔액을 홈/꾸미기/상점/게임 네 화면에 항상 보이게 |
| `654a2bf` | 픽으로 개별 색상/아바타 아이콘/게임 내 힌트 3종 구매 기능 추가 |
| `5110ea8` | 픽으로 코스메틱/힌트를 사는 서버 원장 추가 (POST /purchase-item, /spend-pix) |
| `14a0ba5` | 알약 토스트 세로깨짐 수정, 저장 버튼 크기 확보, 미리보기 클루 범례 6개로 확장 |
| `3ce51fb` | 픽 SKU/서버 지급량 불일치 수정, 쓸모없는 테마 번들 제거, 광고 제거 상품 추가 |
| `59ed6bb` | 리더보드·상점 Worker에 IP 기준 요청 한도(rate limit) 적용 |
| `dcee7c1` | 데일리 재도전 정책: 처음 성공한 한 번만 리더보드에 반영 |
| `992856a` | 클루 조작/실수 색약 대응 팔레트, 완료확인 제거, 격자 크기 확대, 통계 로직 정리 |

### 2026-09-03

| 커밋 | 내용 |
|---|---|
| `2464a77` | 이어하기해도 실수는 누적, 저장 디바운스, uid 128비트, 화면 깜빡임 제거 |
| `a3e1d45` | 데일리 시드를 서버에서 발급, 재화/순위 조작 구멍 차단, 퍼즐 생성 비동기화 |

### 2026-08-29

| 커밋 | 내용 |
|---|---|
| `55099f1` | 리더보드·상점(재화) 백엔드 추가, 데일리모자이크(픽)로 리브랜딩 |

### 2026-08-27 ~ 08-28

| 커밋 | 내용 |
|---|---|
| `2ce8acb` | 모든 화면을 Claude Design 목업에 맞춰 재구축, 꾸미기 시스템 추가 |
| `d105df9` | 메인/게임/설정 화면 Claude Design 목업 소스 추가 |
| `08f572f` | README 현재 상태 절을 세션 인수인계 요약으로 재작성 |
| `69b0a56` | 메모 스와치 아이콘 제거 |

### 2026-08-26 (초기 구축)

| 커밋 | 내용 |
|---|---|
| `a83a4be` | 클루 모순/다 씀 글자색, 아이보리 배경, 새 메모 아이콘 |
| `6c508cd` | 난이도 프리셋 + hide_clues, 실행취소 스택, 메모 아이콘, 로컬 통계 |
| `5541fb4` | 제약 전파 솔버 구현 및 퍼즐 생성에 연결 |
| `7dd692d` | 생성되는 모든 퍼즐에 자명하게 풀리는 클루 몇 개를 보장 |
| `4bf6882` | 탭-지우기 토글, 6색 메모 팔레트, 가운데 정렬 2줄 툴바 |
| `b8aea8e` | 미확정 칸과 확정된 흰 칸 구분, 메인/상점/꾸미기 내비게이션 추가 |
| `1732a7d` | 퍼즐 칸 색 재조정, 툴바 명확화, 실수 피드백 추가 |
| `000628f` | 퍼즐 격자 렌더링, 저장/실수 로직 버그 수정 |
| `cb5da3c` | 기획안.md 기반 Godot 프로젝트 스캐폴딩 |
