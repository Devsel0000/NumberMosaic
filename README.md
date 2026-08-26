# Mosaic Challenge (모자이크 챌린지)

무한 생성되는 모자이크(Mosaic) 논리 퍼즐을 자신에게 맞는 난이도로 즐기고, 데일리
챌린지로 전 세계와 경쟁하는 Android 모바일 퍼즐 게임. 상세 요구사항은 [기획안.md](./기획안.md)
참고.

- 엔진: Godot 4.5.1 (Mobile 렌더러)
- 언어: GDScript
- 대상 플랫폼: Android 8.0 (API 26) 이상
- 원본 퍼즐 규칙 출처: [Simon Tatham's Portable Puzzle Collection](https://www.chiark.greenend.org.uk/~sgtatham/puzzles/)의 **Mosaic**(다른 이름: Fill-a-Pix) — MIT License ([THIRD_PARTY_NOTICES.md](./THIRD_PARTY_NOTICES.md) 참고)

## 현재 상태

핵심 게임 루프는 실제로 플레이 가능합니다: 퍼즐 생성(유일해 검증 포함)·그리드
렌더링·채우기/하얀색/메모(6색)·자동저장/이어하기·데일리 시드·오답 피드백까지
동작합니다. 아직 없는 것: 클루 밀도(FR-04, 지금은 모든 클루가 항상 노출됨),
리더보드/Firebase 연동, 튜토리얼 실제 내용, 상점/꾸미기 화면 내용.

## 프로젝트 구조

```
scenes/            SC-01~SC-08 화면 씬 (.tscn)
scripts/autoload/  전역 싱글톤: GameManager, SettingsManager, SaveManager
scripts/puzzle/    퍼즐 데이터 모델·생성기·솔버 (PuzzleModel, PuzzleGenerator, PuzzleSolver)
scripts/ui/        각 씬에 연결된 UI 스크립트
assets/            아이콘, 테마, 폰트, 사운드
docs/              기획/설계 문서
```

## 화면 ↔ 스크립트 매핑

| 화면 ID | 화면 | 씬 | 스크립트 |
|---|---|---|---|
| SC-01 | 스플래시 | `scenes/Splash.tscn` | `scripts/ui/splash.gd` |
| SC-02 | 튜토리얼 | `scenes/Tutorial.tscn` | `scripts/ui/tutorial.gd` |
| SC-03 | 메인 | `scenes/Main.tscn` | `scripts/ui/main.gd` |
| SC-04 | 게임(퍼즐 보드) | `scenes/Game.tscn` | `scripts/ui/game.gd` |
| SC-05 | 설정 | `scenes/Settings.tscn` | `scripts/ui/settings.gd` |
| SC-06 | 리더보드 | `scenes/Leaderboard.tscn` | `scripts/ui/leaderboard.gd` |
| SC-07 | 게임 오버 | `scenes/GameOver.tscn` | `scripts/ui/game_over.gd` |
| SC-08 | 퍼즐 완료 | `scenes/PuzzleComplete.tscn` | `scripts/ui/puzzle_complete.gd` |

## 원본 알고리즘(mosaic.c) 조사 결과 — 설계에 반영 필요

원본 `mosaic.c` 소스(GitHub 활성 미러 `x-sheep/puzzles`로 확인)를 확인한 결과, 실제
생성 파이프라인은 다음과 같습니다:

1. 각 셀을 50/50 확률로 랜덤하게 검정/흰색으로 채움 (`generate_image`)
2. 모든 셀의 3x3 이웃 클루 숫자 계산
3. 추측·백트래킹 없는 제약 전파 solver(`solve_check`)로 전체 보드가 논리적으로
   유일하게 복원되는지 검증 — 실패하면 1번부터 **전체 재생성** (Pattern/Dominosa와
   같은 brute-force 재시도 방식)
4. `hide_clues`: 다른 클루로 추론 가능한("필요 없는") 클루부터 화면에서 숨김.
   `aggressive`(하드) 모드에서는 "필요한" 클루도 하나씩 숨겨보고 그래도 풀리면 유지

**주의 — 기획안 FR-04의 "단서 밀도" 슬라이더는 원본에 없는 개념입니다.** 원본
`game_params`는 `width`, `height`, `aggressive`(bool, 난이도 프리셋 6종 중 5종만
하드)만 가지며, 사용자가 임의로 조절하는 연속적인 클루 밀도 파라미터는 없습니다.
이식 시 다음 방식을 제안합니다: 위 3~4단계까지 원본 로직대로 돌려 "최소 필요 클루
집합"을 구한 뒤, 숨겨둔 클루 중 일부를 무작위로 다시 노출해 목표 density 비율에
맞춥니다(클루를 더 보여주는 것은 유일해를 절대 깨지 않으므로 안전). **개발 착수
전에 이 설계가 기획 의도와 맞는지, 혹은 FR-04를 "쉬움/보통/어려움" 같은 이산 값으로
바꿀지 확인이 필요합니다 (Q-05로 미결정 목록에 추가 권장).**

이 조사 내용은 [scripts/puzzle/PuzzleGenerator.gd](scripts/puzzle/PuzzleGenerator.gd),
[scripts/puzzle/PuzzleSolver.gd](scripts/puzzle/PuzzleSolver.gd) 상단 주석에도 반영해뒀습니다.

## 다음 작업 (1주차, 기획안 12절 일정 기준)

1. ~~`PuzzleSolver`: 제약 전파 solver 실제 구현.~~ 완료 — `PuzzleGenerator.generate()`가
   `PuzzleSolver.solve()`로 "추측 없이 논리만으로 전체 보드가 풀리는지" 검증하고,
   실패하면 최대 200회까지 전체 재생성한다. 자명한 클루(0 또는 이웃 전부 검정)를
   최소 2개 이상 요구하는 사전 필터도 함께 적용 중.
2. `PuzzleGenerator`: `hide_clues`/density 재노출 단계 구현 (지금은 모든 클루를
   항상 노출 — FR-04 "단서 밀도"가 아직 실제로 반영되지 않음).
3. ~~`Game.tscn` 그리드 동적 렌더링.~~ 완료.
4. 미결정 사항(기획안 11절) 해소: Q-01(리더보드 백엔드), Q-02(모드 전환 시 초기화
   여부), Q-03(자동 저장 주기 — 현재는 매 턴), Q-04(데일리 퍼즐 시간 기준), Q-05(단서
   밀도 정의).
5. `THIRD_PARTY_NOTICES.md`의 라이선스 원문을 원본 사이트에서 한 번 더 대조 확인.
6. 성능 확인: 20x20 + 재시도 루프가 실제 모바일 기기에서도 2초 이내인지 실측
   (지금은 논리적 추정만 했음).

## 열기

Godot 4.5.1 에디터에서 이 폴더(`project.godot`)를 프로젝트로 임포트합니다.
