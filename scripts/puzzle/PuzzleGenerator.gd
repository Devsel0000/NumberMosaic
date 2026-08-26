class_name PuzzleGenerator
extends RefCounted

# 1주차 작업: Simon Tatham's Mosaic(mosaic.c) 알고리즘을 GDScript로 포팅.
#
# 원본(mosaic.c) 실제 파이프라인 (devel 문서 6.2.1절 "brute force" 방식 + 후처리):
#   1. generate_image(): 각 셀을 50/50 확률로 검정/흰색 랜덤 채움 (밀도 조절 없음)
#   2. 모든 셀에 3x3 이웃 클루 숫자 계산
#   3. solve_check(): 논리적 추론만으로 전체 보드를 복원할 수 있는지 검증.
#      실패하면 1번부터 완전히 다시 생성(로컬 수정이 아니라 전체 재시도 — Pattern/
#      Dominosa와 같은 방식, devel 문서에서 말하는 "brute force" 전략).
#   4. hide_clues(): 논리적으로 "필요 없는"(다른 클루들로 추론 가능한) 클루부터 숨김.
#      aggressive(하드) 모드에서는 "필요한" 클루도 하나씩 숨겨보며 solve_check가
#      여전히 성공하는지 확인 — 실패하면 되돌림.
#
# 기획안 FR-04의 "단서 밀도" 슬라이더는 원본에 없는 개념(원본은 width/height +
# aggressive on/off 뿐, 연속값 density 파라미터가 없음)이라 그대로 이식 불가.
# 재현 아이디어: 3~4번까지 원본 로직대로 실행해 "최소 필요 클루 집합"을 구한 뒤,
# 숨겨진 클루 중 일부를 무작위로 다시 노출해 목표 density 비율에 맞춘다
# (클루를 더 보여주는 것은 유일해를 절대 깨지 않으므로 안전함).
#
# TODO: density 재노출 단계(hide_clues 대체안)를 구현할 것 — 지금은 모든 클루를
# 항상 노출하므로(clues_shown 전부 true) FR-04의 "단서 밀도"가 실제로는 반영되지
# 않는다. PuzzleGenerator.gd 상단 주석의 재현 아이디어 참고.
#
# 채택 조건 (둘 다 만족해야 함):
#  1. "자명한 클루" 최소 개수: 원본(mosaic.c)의 start_point_check()는 클루만으로
#     추론 없이 바로 확정되는 칸(이웃 전부 검정 = 중앙 9/모서리 6/꼭짓점 4, 또는
#     이웃 전부 흰색 = 0)이 최소 1개는 있는지만 확인한다. 여기서는 플레이어가
#     시작 지점을 여러 곳에서 잡을 수 있도록 그보다 넉넉하게 요구한다.
#  2. PuzzleSolver.solve()로 실제 검증: 노출된 클루만으로 추측 없이 보드 전체를
#     끝까지 확정할 수 있어야 한다. 조건 1은 이 solver가 애초에 첫 수를 둘 수
#     있는지(부트스트랩 가능 여부)를 빠르게 걸러내는 저비용 사전 필터일 뿐이고,
#     실제 정답 여부는 항상 이 solver가 최종 판정한다.
const MIN_TRIVIAL_CLUES := 2
const MAX_GENERATION_ATTEMPTS := 200

static func generate(seed_value: int, size: int, density: float) -> PuzzleModel:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	var model := PuzzleModel.new(size, seed_value, density)
	model.clues_shown = _all_clues_shown(size)

	var solved := false
	for _attempt in MAX_GENERATION_ATTEMPTS:
		model.solution = _generate_random_solution(rng, size, density)
		model.clues = _compute_clues(model.solution, size)
		if _count_trivial_clues(model.clues, size) < MIN_TRIVIAL_CLUES:
			continue
		if PuzzleSolver.solve(model).solved:
			solved = true
			break

	if not solved:
		push_warning("PuzzleGenerator: %d번 시도해도 논리만으로 풀리는 퍼즐을 찾지 못했습니다 (size=%d, density=%.2f). 마지막 시도로 대체합니다." % [MAX_GENERATION_ATTEMPTS, size, density])

	model.cell_states = _empty_cell_states(size)
	model.memo_colors = _empty_memo_colors(size)
	return model

static func _generate_random_solution(rng: RandomNumberGenerator, size: int, density: float) -> Array:
	var solution := []
	for _y in size:
		var row := []
		for _x in size:
			row.append(rng.randf() < density)
		solution.append(row)
	return solution

static func _compute_clues(solution: Array, size: int) -> Array:
	var clues := []
	for y in size:
		var row := []
		for x in size:
			row.append(_count_filled_neighbors(solution, size, x, y))
		clues.append(row)
	return clues

static func _count_filled_neighbors(solution: Array, size: int, cx: int, cy: int) -> int:
	var count := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var nx := cx + dx
			var ny := cy + dy
			if nx >= 0 and nx < size and ny >= 0 and ny < size and solution[ny][nx]:
				count += 1
	return count

static func _neighbor_count(size: int, cx: int, cy: int) -> int:
	var count := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var nx := cx + dx
			var ny := cy + dy
			if nx >= 0 and nx < size and ny >= 0 and ny < size:
				count += 1
	return count

# 클루가 0(이웃 전부 흰색)이거나 그 칸의 이웃 개수와 같으면(이웃 전부 검정) 논리적
# 추론 없이 바로 확정할 수 있는 "자명한" 클루다.
static func _count_trivial_clues(clues: Array, size: int) -> int:
	var count := 0
	for y in size:
		for x in size:
			var clue: int = clues[y][x]
			if clue == 0 or clue == _neighbor_count(size, x, y):
				count += 1
	return count

static func _all_clues_shown(size: int) -> Array:
	var shown := []
	for _y in size:
		var row := []
		for _x in size:
			row.append(true)
		shown.append(row)
	return shown

static func _empty_cell_states(size: int) -> Array:
	var states := []
	for _y in size:
		var row := []
		for _x in size:
			row.append(GameManager.CellState.EMPTY)
		states.append(row)
	return states

static func _empty_memo_colors(size: int) -> Array:
	var colors := []
	for _y in size:
		var row := []
		for _x in size:
			row.append(-1)
		colors.append(row)
	return colors
