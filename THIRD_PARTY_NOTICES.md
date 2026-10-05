# 서드파티 라이선스 고지

> 이 파일은 **개발자용 기록**이다(출처·판단 근거·리스크 메모). 앱 사용자에게 보여주는
> 고지는 [assets/legal/open_source_licenses.txt](./assets/legal/open_source_licenses.txt)이고
> 설정 → 오픈소스 라이선스 화면(`scripts/ui/licenses.gd`)이 그걸 띄운다. Godot 엔진과
> 엔진 내장 구성요소의 고지는 그 화면이 `Engine` API로 직접 읽는다.
> **서드파티를 추가하면 두 파일을 같이 고칠 것.**

## Simon Tatham's Portable Puzzle Collection — Mosaic

이 프로젝트의 퍼즐 생성 로직은 Simon Tatham's Portable Puzzle Collection에
포함된 **Mosaic** 퍼즐(다른 이름: Fill-a-Pix, Mosaico, Mozaiek 등)의 규칙을 참고하여
Godot(GDScript)로 새로 구현(포팅)한 것입니다.

- 원본 프로젝트: https://www.chiark.greenend.org.uk/~sgtatham/puzzles/
- 원본 소스(`mosaic.c`) 주석에 따르면 이 퍼즐 자체는 https://github.com/mordechaim/Mosaic 구현을
  느슨하게 참고했다고 명시되어 있음 — 상위 출처로 함께 남겨둠
- 원본 라이선스: MIT License

### 원본 LICENCE 원문

아래 텍스트는 Simon Tatham's Portable Puzzle Collection의 활성 GitHub 미러
(`https://github.com/x-sheep/puzzles`, 원본 개발자 사이트 `chiark.greenend.org.uk`가
자동 조회에서 라이선스 파일 경로에 한해 응답하지 않아 미러에서 확보)의 `LICENCE` 파일을
그대로 인용한 것입니다. **2026-09-11 원본 사이트의 매뉴얼 부록 A
(`https://www.chiark.greenend.org.uk/~sgtatham/puzzles/doc/licence.html`)와 단어 단위로
대조해 동일함을 확인했다** — 차이는 `(c)` 유무, 따옴표 모양, "Didi Kohen, and"의 쉼표
하나뿐이다(git.tartarus.org는 자동 조회에 403을 준다).

```
This software is copyright (c) 2004-2024 Simon Tatham.

Portions copyright Richard Boulton, James Harvey, Mike Pinna, Jonas
Kölker, Dariusz Olszewski, Michael Schierl, Lambros Lambrou, Bernd
Schmidt, Steffen Bauer, Lennard Sprong, Rogier Goossens, Michael
Quevillon, Asher Gordon, Didi Kohen and Ben Harris.

Permission is hereby granted, free of charge, to any person
obtaining a copy of this software and associated documentation files
(the "Software"), to deal in the Software without restriction,
including without limitation the rights to use, copy, modify, merge,
publish, distribute, sublicense, and/or sell copies of the Software,
and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be
included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS
BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN
ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

이 프로젝트 자체의 코드는 [LICENSE](./LICENSE)에 명시된 MIT License를 따릅니다.
원본 알고리즘/규칙에서 파생된 부분은 원본 저작자의 저작권을 존중하며, 설정 →
오픈소스 라이선스 화면에 위 출처와 라이선스 전문을 노출한다.
(리스크 R-06: MIT 라이선스 고지 누락 대응 — 2026-09-11 앱 화면으로 해소)

## Godot Engine

- https://godotengine.org/license (MIT License)
- 엔진 안에 들어 있는 서드파티(FreeType, mbedTLS 등)는 `Engine.get_copyright_info()` /
  `Engine.get_license_info()`로 앱 화면에 그대로 띄운다. 엔진을 올리면 목록도 따라간다.

## Android 플러그인 (`addons/`)

| 플러그인 | 버전 | 라이선스 | 원문 |
|---|---|---|---|
| godot-play-game-services | v3.4.0 | MIT (© 2023 Jacob Ibáñez Sánchez) | `addons/GodotPlayGameServices/LICENSE` |
| godot-admob-plugin (Poing Studios) | v5.0.0 | MIT (© 2023-present Poing Studios) | `addons/admob/LICENSE` |
| godot-google-play-billing | v3.3.0 | MIT (© 2020 Godot Engine contributors) | 애드온 폴더에 LICENSE가 없어서 GitHub 저장소의 LICENSE를 앱 고지 파일에 옮겨 적었다 |
| godot-notification-scheduler-plugin | v6.0 | MIT (© 2025 Godot Mobile Plugins) | 배포 zip에 들어 있던 LICENSE를 앱 고지 파일에 옮겨 적었다. `addons/GMPShared/`는 같은 제작자의 공용 스크립트(같은 zip) |

플러그인이 끌어오는 Google SDK(Play Services, AdMob SDK, Play Billing Library)는
Android SDK 약관을 따르는 바이너리 의존성이라 위 표에 넣지 않았다. 전부 고지하려면
Google의 `oss-licenses-plugin`을 Gradle에 붙이는 방법이 있다 — 필수는 아니다.

## 글꼴 (`assets/fonts/`)

폰트 파일의 name 테이블을 읽어 확인한 값이다(파일 이름만으로는 알 수 없다).

- `sans.ttf` — **Noto Sans KR** (© 2014-2021 Adobe, Reserved Font Name 'Source'),
  SIL Open Font License 1.1. 한자를 뺀 서브셋.
- `serif.ttf` — **Noto Serif KR** (© 2017-2023 Adobe), SIL OFL 1.1. 한자를 뺀 서브셋.
  - OFL은 서브셋(수정본)을 허용하되 **라이선스 전문을 같이 배포**할 것과 **Reserved
    Font Name을 수정본 이름으로 쓰지 말 것**을 요구한다. 전문은 앱 고지 파일에 넣었고,
    예약명은 'Source'라 'Noto Sans KR'이라는 이름은 문제되지 않는다.
  - 전문은 github.com/notofonts/noto-cjk 의 `Sans/LICENSE`를 그대로 옮겼다.
- `handwriting.ttf` — **KOTRA 손글씨체**(KOTRA_SONGEULSSI, "Copyright 2020 KOTRA.
  All right reserved."). **Noto가 아니다** — README가 "Noto 계열 서브셋"이라고
  적어뒀던 건 이 파일에 한해 틀렸다. OFL이 아니라 KOTRA 자체 이용 조건을 따르며,
  **상업적 사용이 가능함을 2026-09-12에 확인했다**(프로젝트 소유자 확인).
  앱 고지에는 KOTRA 저작권 표시를 넣는다 — 이건 계속 유지할 것.

## 배경음악 (assets/sounds/nocturne.mp3, moonlight.mp3)

- 출처: Classicals.de (https://www.classicals.de) — The Musopen Kickstarter
  Project가 녹음·제작해 퍼블릭 도메인으로 공개한 클래식 음원
- 라이선스: Creative Commons Public Domain Mark 1.0 Universal
  (https://creativecommons.org/publicdomain/mark/1.0/) — 저작권 제약 없음,
  상업적 이용 포함 자유롭게 복제·수정·배포·공연 가능
- 법적 의무는 아니지만 배포자가 크레딧 표기를 요청함: "www.classicals.de"
- 원본 라이선스 파일: `assets/sounds/Classicals.de - Licensing Information - CC PDM 1.0 - MO.rtf`
- 수록곡:
  - `nocturne.mp3` — 쇼팽 녹턴 Op.9 No.2 (4:37). 원본 그대로(재인코딩 없음).
  - `moonlight.mp3` — 베토벤 피아노 소나타 14번 "월광" 3악장 Presto agitato (8:13).
    256kbps → LAME VBR V2로 재인코딩했다(15.8MB → 9.6MB, 평균 155kbps).
- ⚠️ **곡을 추가할 땐 작곡가가 아니라 녹음의 권리를 확인할 것.** 클래식은 악보가
  퍼블릭 도메인이어도 **연주 녹음에는 별도의 저작인접권**이 붙는다. 작곡가가 1800년대
  사람이라는 사실만으로는 배포 근거가 되지 않는다.
- 저작인접권의 **보호 기간은 관할마다 다르다.** 음반은 대체로 발행 후 50~70년인데,
  EU·한국은 50년에서 70년으로 늘릴 때 **이미 만료된 것을 되살리지 않았고**, 미국은
  1972년 이전 녹음을 2067-02-15까지 보호한다(Music Modernization Act, 2018).
  같은 음원이라도 **어느 나라에 배포하느냐에 따라 결론이 달라진다.**
- 가장 안전한 선택은 지금처럼 **녹음 자체가 자유롭게 공개된 음원**(Musopen,
  Classicals.de 등)을 쓰는 것이다. 위 두 곡이 그렇다.

## 테마 배경 사진 (`assets/themes/` — 나무·물·메탈 제외)

- 나뭇잎: Eugene Golovesov, https://unsplash.com/photos/-_VkKpSNpuk
- 대리석: Brandon Stecz, https://unsplash.com/photos/8LT2mY6gxLY
- 벚꽃: Mak, https://unsplash.com/photos/RlxP6WGmfP0
- 하늘: Sonny Mauricio, https://unsplash.com/photos/kIr8e-01eAw
- 모래: mae black, https://unsplash.com/photos/70jt7XnbOxE
- 설원: John Feng, https://unsplash.com/photos/rZzl0_iM9zo
- 밤하늘: Tengyart, https://unsplash.com/photos/xFNqNE6Lnn4
- 슬레이트: Sebastian Schuster, https://unsplash.com/photos/Iy9IxIJ9WvM
- 라이선스: Unsplash License (https://unsplash.com/license) — 상업적 사용·수정 가능, 출처 표기
  의무 없음. 단 **크게 바꾸지 않은 사진 자체를 파는 것**과 비슷한 사진 서비스를 만드는 것은
  금지. 앱에서는 9:16 크롭 + 밝기 대역 압축(`tools/bake_theme.py`)해 퍼즐 배경으로만 쓴다.
- 나무·물·메탈 사진은 프로젝트 소유자가 넣어준 원본이다.
