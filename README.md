# Mosaic Challenge (모자이크 챌린지)

무한 생성되는 모자이크(Mosaic) 논리 퍼즐을 자신에게 맞는 난이도로 즐기고, 데일리
챌린지로 전 세계와 경쟁하는 Android 모바일 퍼즐 게임. 상세 요구사항은 [기획안.md](./기획안.md)
참고.

- 엔진: Godot 4.5.1 (Mobile 렌더러)
- 언어: GDScript
- 대상 플랫폼: Android 8.0 (API 26) 이상
- 원본 퍼즐 규칙 출처: [Simon Tatham's Portable Puzzle Collection](https://www.chiark.greenend.org.uk/~sgtatham/puzzles/)의 **Mosaic**(다른 이름: Fill-a-Pix) — MIT License ([THIRD_PARTY_NOTICES.md](./THIRD_PARTY_NOTICES.md) 참고)

## 현재 상태

핵심 게임 루프는 실제로 플레이 가능합니다: 퍼즐 생성(유일해 검증 + 클루 숨기기)·
그리드 렌더링·채우기/하얀색/메모(6색, 아이콘 포함)·실행취소·자동저장/이어하기·
데일리 시드·오답 피드백·난이도 프리셋(쉬움/보통/어려움/커스텀)·난이도별 개인 기록까지
동작합니다. 아직 없는 것: 리더보드/Firebase 연동, 튜토리얼 실제 내용(의도적으로 런치
직전으로 보류), 상점/꾸미기 화면 내용, 사운드/이펙트(핵심 기능 완료 후로 보류).

## 프로젝트 구조

```
scenes/            SC-01~SC-08 화면 씬 (.tscn)
scripts/autoload/  전역 싱글톤: GameManager, SettingsManager, SaveManager, StatsManager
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

**기획안 FR-04의 "단서 밀도" 슬라이더는 원본에 없는 개념**이었기 때문에(원본
`game_params`는 `width`, `height`, `aggressive` bool뿐), Q-05로 남겨뒀던 재정의를
다음과 같이 확정했습니다: 연속값 "단서 밀도" 대신 **난이도 프리셋(쉬움/보통/어려움
+ 커스텀)**으로 바꿨습니다. 프리셋은 격자 크기와 `clue_reveal_ratio`(클루 노출
최소 비율, 낮을수록 어려움)를 함께 결정하고, 커스텀은 두 값을 슬라이더로 직접
조절합니다 — [SettingsManager.gd](scripts/autoload/SettingsManager.gd)의 `PRESETS`
참고. `PuzzleGenerator._hide_clues()`가 `PuzzleSolver`로 "이 클루를 숨겨도 여전히
논리로 풀리는지" 검증하며 무작위 순서로 최대한 숨기고, `clue_reveal_ratio`로 정한
최소 노출 개수에서 멈춥니다.

이 조사 내용은 [scripts/puzzle/PuzzleGenerator.gd](scripts/puzzle/PuzzleGenerator.gd),
[scripts/puzzle/PuzzleSolver.gd](scripts/puzzle/PuzzleSolver.gd) 상단 주석에도 반영해뒀습니다.

## 다음 작업

1. ~~`PuzzleSolver` 구현.~~ 완료 — 제약 전파, 추측 없음, 유일해 검증까지 됨.
2. ~~`hide_clues`/난이도 프리셋 구현.~~ 완료.
3. ~~`Game.tscn` 그리드 동적 렌더링.~~ 완료.
4. ~~실행취소, 메모 색상 아이콘, 로컬 개인 기록.~~ 완료.
5. 미결정 사항(기획안 11절) 해소: Q-01(리더보드 백엔드), Q-02(모드 전환 시 초기화
   여부 — 지금은 설정에서 바꿔도 진행 중 퍼즐엔 영향 없음), Q-03(자동 저장 주기 —
   결정됨: 매 턴), Q-04(데일리 퍼즐 시간 기준 — 결정됨: 기기 로컬 시간).
6. `THIRD_PARTY_NOTICES.md`의 라이선스 원문을 원본 사이트에서 한 번 더 대조 확인.
7. 성능 확인: `_hide_clues`가 셀 하나당 solver를 통째로 재실행하므로, 특히 "어려움"
   프리셋(16x16)에서 실제 기기 기준 체감 지연이 없는지 실측 필요 (지금은 논리적
   추정만 했음).
8. 튜토리얼 실제 내용 — 정식 런치 직전으로 의도적으로 보류 중.
9. 사운드/진동 피드백 — 핵심 기능 구현이 끝난 뒤 추가하기로 보류 중.

## 열기

Godot 4.5.1 에디터에서 이 폴더(`project.godot`)를 프로젝트로 임포트합니다.
