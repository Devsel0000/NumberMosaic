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
# 이 포팅에서는 원본의 "aggressive" bool 대신 SettingsManager.clue_reveal_ratio
# (연속값, 난이도 프리셋 쉬움/보통/어려움이 각각 다른 값으로 설정)를 사용한다.
# 검정 칸 비율은 원본처럼 항상 고정 50/50이고, 이 비율은 오직 "클루를 얼마나
# 공격적으로 숨길지"에만 쓰인다 — 두 축(검정 비율 vs 클루 노출 비율)을 섞지 않는다.
#
# 채택 조건 (둘 다 만족해야 함):
#  1. "자명한 클루" 최소 개수: 원본의 start_point_check()는 클루만으로 추론 없이
#     바로 확정되는 칸(이웃 전부 검정 = 중앙 9/모서리 6/꼭짓점 4, 또는 이웃 전부
#     흰색 = 0)이 최소 1개는 있는지만 확인한다. 여기서는 플레이어가 시작 지점을
#     여러 곳에서 잡을 수 있도록 그보다 넉넉하게 요구한다.
#  2. PuzzleSolver.solve()로 실제 검증: 노출된 클루만으로 추측 없이 보드 전체를
#     끝까지 확정할 수 있어야 한다. 조건 1은 이 solver가 애초에 첫 수를 둘 수
#     있는지(부트스트랩 가능 여부)를 빠르게 걸러내는 저비용 사전 필터일 뿐이고,
#     실제 정답 여부는 항상 이 solver가 최종 판정한다.
const FILL_PROBABILITY := 0.5
const MIN_TRIVIAL_CLUES := 2
const MAX_GENERATION_ATTEMPTS := 200

# 논리만으로 풀리는 판을 MAX_GENERATION_ATTEMPTS번 안에 못 찾으면 null을 돌려준다.
#
# ⚠️ 예전엔 실패해도 마지막 시도를 그대로 반환했는데, 그 판은 _hide_clues()를
# 건너뛰어 단서가 전부 보이는 데다 PuzzleSolver 검증도 통과 못 한 판이었다
# (두 겹의 실패). 경고만 남기고 그 판을 내보내도록 되돌리지 말 것 — 호출부가
# null을 보고 다른 시드로 다시 만들거나(일반 판) 실패를 알린다(데일리).
# GameManager._generate_in_thread 참고.
static func generate(seed_value: int, size: int, clue_reveal_ratio: float) -> PuzzleModel:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	var model := PuzzleModel.new(size, seed_value, clue_reveal_ratio)
	model.clues_shown = _all_clues_shown(size)

	var solved := false
	for _attempt in MAX_GENERATION_ATTEMPTS:
		model.solution = _generate_random_solution(rng, size)
		model.clues = _compute_clues(model.solution, size)
		if _count_trivial_clues(model.clues, size) < MIN_TRIVIAL_CLUES:
			continue
		if PuzzleSolver.solve(model).solved:
			solved = true
			break

	if not solved:
		push_warning("PuzzleGenerator: %d번 시도해도 논리만으로 풀리는 퍼즐을 찾지 못했습니다 (seed=%d, size=%d)." % [MAX_GENERATION_ATTEMPTS, seed_value, size])
		return null

	_hide_clues(model, rng, clue_reveal_ratio)

	model.cell_states = _empty_cell_states(size)
	model.memo_colors = _empty_memo_colors(size)
	return model

# 클루를 무작위 순서로 하나씩 숨겨보면서, 숨긴 뒤에도 PuzzleSolver가 여전히 보드
# 전체를 풀어낼 수 있으면 그대로 숨긴 채 두고, 못 풀면 되돌린다. 최소한
# ceil(전체 칸 수 * clue_reveal_ratio)개는 남기는 선에서 멈춘다(성능/난이도 상한).
# solve()를 매번 처음부터 다시 돌리므로 원본보다 단순하지만, "지금 노출된 클루만
# 으로 유일해가 유지되는가"라는 결과는 동일하게 보장한다.
static func _hide_clues(model: PuzzleModel, rng: RandomNumberGenerator, clue_reveal_ratio: float) -> void:
	var size := model.size
	var total := size * size
	var min_shown: int = ceili(total * clamp(clue_reveal_ratio, 0.0, 1.0))
	var shown_count := total
	var coords := _shuffled_coords(size, rng)

	for coord in coords:
		if shown_count <= min_shown:
			break
		model.clues_shown[coord.y][coord.x] = false
		if PuzzleSolver.solve(model).solved:
			shown_count -= 1
		else:
			model.clues_shown[coord.y][coord.x] = true

static func _shuffled_coords(size: int, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var coords: Array[Vector2i] = []
	for y in size:
		for x in size:
			coords.append(Vector2i(x, y))
	for i in range(coords.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := coords[i]
		coords[i] = coords[j]
		coords[j] = tmp
	return coords

static func _generate_random_solution(rng: RandomNumberGenerator, size: int) -> Array:
	var solution := []
	for _y in size:
		var row := []
		for _x in size:
			row.append(rng.randf() < FILL_PROBABILITY)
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
