class_name PuzzleSolver
extends RefCounted

# 원본(mosaic.c solve_check) 방식: 추측/백트래킹 없는 순수 제약 전파(constraint
# propagation) 반복 루프.
#   - "노출된" 클루 셀들을 모아 순서를 섞고(순서 의존성 방지), 각 클루에 대해
#     solve_cell()로 "이 클루 주변 3x3에서 확정 가능한 셀이 있는가"를 추론한다.
#     (예: 클루=0이면 이웃 전부 흰색 확정, 클루=이웃 미확정 칸 수와 같으면 전부 검정 확정,
#     이미 확정된 이웃 수를 빼서 남은 미확정 칸에 대해 추가로 확정 가능한지 판단)
#   - 한 바퀴 돌며 하나라도 새로 확정되면(made_progress) 다시 처음부터 반복.
#   - 더 이상 진전이 없으면 종료하고, 보드 전체가 확정됐는지 검사한다.
# 이 solver가 보드를 끝까지 채우지 못하면 "유일해가 아니거나 사람이 풀기엔 모호한
# 퍼즐"로 간주해 PuzzleGenerator가 처음부터 재생성한다.
#
# TODO: solve_cell(단일 클루 기준 국소 추론) + 위 반복 루프를 실제 구현.
# 반환값은 (풀렸는지 여부, 추론된 solution 격자)를 함께 주는 편이
# PuzzleGenerator의 hide_clues 단계에서 재사용하기 좋다.
static func has_unique_solution(_model: PuzzleModel) -> bool:
	return false
