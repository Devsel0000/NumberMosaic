# 서드파티 라이선스 고지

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
그대로 인용한 것입니다. **정식 출시 전, 가능하면 원본 사이트 또는 공식 저장소
(`git.tartarus.org/simon/puzzles.git`)에서 한 번 더 대조 확인을 권장합니다.**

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
원본 알고리즘/규칙에서 파생된 부분은 원본 저작자의 저작권을 존중하며, 게임 내
"크레딧" 화면(SC-03 메인 또는 설정 하위)에 위 출처와 라이선스 전문을 반드시 노출합니다.
(리스크 R-06: MIT 라이선스 고지 누락 대응)

## Godot Engine

- https://godotengine.org/license (MIT License)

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
