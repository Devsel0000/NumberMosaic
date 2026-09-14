class_name PuzzleGenerator
extends RefCounted

# Simon Tatham's Mosaic(mosaic.c) 규칙을 GDScript로 옮긴 생성기.
#
# ---------- 방식: "만들고 검증"이 아니라 "검증 조건대로 만든다" ----------
#
# 예전(2026-09-14까지)엔 원본 파이프라인을 그대로 따랐다:
#   무작위 판 → 단서 전부 공개로 풀리나 확인 → 단서를 하나씩 숨겨보며 **매번 판 전체를
#   처음부터 다시 풀어** 여전히 풀리면 숨긴 채 둠.
# 마지막 단계가 단서 수(최대 400)만큼 풀이를 반복해서 20×20에서 PC 기준 2.2초가
# 걸렸다(폰은 몇 배). 풀리는 판을 찾는 단계는 평균 6회 시도·24ms로 문제가 아니었다.
#
# 지금은 풀이 과정 자체를 따라가며 단서를 고른다:
#   1. 무작위 판(50/50)과 모든 칸의 단서 숫자를 만든다.
#   2. 빈 풀이 상태에서 시작해, **지금 이 순간 확실한 결론을 내는 단서**(= 이웃 중
#      이미 검정인 수가 단서와 같거나, 검정 + 미정이 단서와 같은 단서)만 골라 공개하고
#      그 결론을 전파한다. 풀이 상태를 버리지 않으므로 "다시 풀기"가 없다.
#      후보가 여럿이면 **미정 칸을 가장 많이 확정하는 단서**를 고른다(동점은 무작위) —
#      아무거나 고르면 나중에 쓸모없어지는 단서가 섞여 공개 수가 3할쯤 늘어 판이 쉬워졌다.
#   3. 결론을 내는 단서가 하나도 없는데 미정 칸이 남으면 = 이 풀이 규칙으로는 못 푸는
#      판이다(단서를 전부 공개해도 마찬가지다 — 규칙이 "단서 하나씩"이라 고정점이 같다).
#      → 1로 돌아가 새 판.
#   4. 난이도 목표(clue_reveal_ratio)보다 적게 공개됐으면 남은 단서를 무작위로 더 공개한다
#      (공개는 정보를 늘리기만 하므로 항상 안전). 많으면 공개한 단서를 몇 개만 숨겨본다
#      (PRUNE_TRIALS번까지, 숨길 때마다 PuzzleSolver로 확인).
#
# 2번이 곧 PuzzleSolver.solve()가 하는 일의 부분집합이라, 여기서 보드가 다 확정됐다면
# 최종 공개 단서로 solve()를 돌려도 반드시 풀린다(solve()의 고정점은 여기서 낸 결론을
# 모두 포함한다). tools/godot_check/puzzle_tests.gd가 생성된 판마다 solve()로 다시 확인한다.
#
# 실측(PC, 5회 평균): 20×20 어려움 2,206ms → 수십 ms, 공개 단서 수는 예전과 비슷하다.
#
# ⚠️ **알고리즘을 바꾸면 같은 시드라도 판 모양이 달라진다.** 데일리는 서버가 준 시드로
# 모든 기기가 같은 판을 만들어야 순위 비교가 성립하므로, 이 파일을 바꾼 빌드와 옛 빌드가
# 같은 날 섞이면 서로 다른 판을 푼다. 출시 후에 바꿀 때는 UTC 자정 직후에 강제 업데이트하거나
# 서버의 시드 버전(daily-seed:v1)을 같이 올릴 것.
#
# 검정 칸 비율은 원본처럼 항상 50/50이고, clue_reveal_ratio는 "단서를 얼마나 남길지"에만
# 쓴다 — 두 축을 섞지 않는다.
const FILL_PROBABILITY := 0.5
# 플레이어가 여러 곳에서 시작할 수 있도록 요구하는 "자명한 단서"(0 또는 이웃 전부 검정)
# 최소 개수. 원본 start_point_check()는 1개만 요구한다.
const MIN_TRIVIAL_CLUES := 2
const MAX_GENERATION_ATTEMPTS := 200
# 핵심 단서가 난이도 목표보다 많을 때 더 숨겨볼 횟수. 한 번이 solve() 1회라 크게 두면
# 예전처럼 느려진다.
const PRUNE_TRIALS := 24

# 풀이 규칙으로 풀리는 판을 MAX_GENERATION_ATTEMPTS번 안에 못 만들면 null을 돌려준다.
#
# ⚠️ 예전엔 실패해도 마지막 시도를 그대로 반환했는데, 그 판은 단서가 전부 보이는 데다
# 풀이 검증도 통과 못 한 판이었다. 그 판을 내보내도록 되돌리지 말 것 — 호출부가 null을
# 보고 다른 시드로 다시 만들거나(일반 판) 실패를 알린다(데일리).
# GameManager._generate_in_thread 참고.
static func generate(seed_value: int, size: int, clue_reveal_ratio: float) -> PuzzleModel:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var target_shown: int = ceili(size * size * clampf(clue_reveal_ratio, 0.0, 1.0))

	for _attempt in MAX_GENERATION_ATTEMPTS:
		var model := PuzzleModel.new(size, seed_value, clue_reveal_ratio)
		model.solution = _generate_random_solution(rng, size)
		model.clues = _compute_clues(model.solution, size)
		if _count_trivial_clues(model.clues, size) < MIN_TRIVIAL_CLUES:
			continue
		model.clues_shown = _no_clues_shown(size)
		if not _reveal_forcing_clues(model, rng):
			continue

		var shown := _count_shown(model)
		if shown < target_shown:
			_reveal_random_clues(model, rng, target_shown - shown)
		elif shown > target_shown:
			_prune_clues(model, rng, shown - target_shown)

		model.cell_states = _empty_cell_states(size)
		model.memo_colors = _empty_memo_colors(size)
		return model

	push_warning("PuzzleGenerator: %d번 시도해도 논리만으로 풀리는 퍼즐을 찾지 못했습니다 (seed=%d, size=%d)." % [MAX_GENERATION_ATTEMPTS, seed_value, size])
	return null

# 2~3단계. 풀이를 따라가며 결론을 내는 단서만 공개한다. 보드가 다 확정되면 true.
static func _reveal_forcing_clues(model: PuzzleModel, rng: RandomNumberGenerator) -> bool:
	var size := model.size
	var state := PuzzleSolver._initial_state(size)
	var unknown := size * size

	# 상태가 바뀐 칸 주변만 다시 살핀다. 처음엔 전부.
	var dirty := {}
	for y in size:
		for x in size:
			dirty[Vector2i(x, y)] = true
	var candidates: Array[Vector2i] = []
	var in_candidates := {}

	while unknown > 0:
		# Dictionary는 넣은 순서대로 돈다 — 같은 시드면 항상 같은 순서라 결정적이다.
		for c: Vector2i in dirty.keys():
			if not in_candidates.has(c) and not model.clues_shown[c.y][c.x] and _is_forcing(model, state, c):
				candidates.append(c)
				in_candidates[c] = true
		dirty.clear()

		# 후보는 그 사이 다른 단서의 전파로 이미 결론이 없어졌을 수 있어 다시 확인한다.
		var kept: Array[Vector2i] = []
		var ties: Array[Vector2i] = []
		var best_gain := 0
		for c: Vector2i in candidates:
			if model.clues_shown[c.y][c.x] or not _is_forcing(model, state, c):
				in_candidates.erase(c)
				continue
			kept.append(c)
			var gain := _unknown_neighbors(state, c, size)
			if gain > best_gain:
				best_gain = gain
				ties.clear()
				ties.append(c)
			elif gain == best_gain:
				ties.append(c)
		candidates = kept
		if ties.is_empty():
			return false

		var picked: Vector2i = ties[rng.randi_range(0, ties.size() - 1)]
		candidates.erase(picked)
		in_candidates.erase(picked)
		model.clues_shown[picked.y][picked.x] = true
		var changed := _propagate(model, state, picked)
		unknown -= changed.size()
		for cell: Vector2i in changed:
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var nx := cell.x + dx
					var ny := cell.y + dy
					if nx >= 0 and nx < size and ny >= 0 and ny < size:
						dirty[Vector2i(nx, ny)] = true
	return true

# 이 단서가 지금 상태에서 미정 칸을 하나라도 확정할 수 있는가(PuzzleSolver._apply_clue와
# 같은 두 규칙을 상태를 바꾸지 않고 확인만 한다).
static func _is_forcing(model: PuzzleModel, state: Array, c: Vector2i) -> bool:
	var size := model.size
	var clue: int = model.clues[c.y][c.x]
	var black := 0
	var unknown := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var nx := c.x + dx
			var ny := c.y + dy
			if nx < 0 or nx >= size or ny < 0 or ny >= size:
				continue
			match state[ny][nx]:
				PuzzleSolver.SolveState.BLACK:
					black += 1
				PuzzleSolver.SolveState.UNKNOWN:
					unknown += 1
	return unknown > 0 and (black == clue or black + unknown == clue)

static func _unknown_neighbors(state: Array, c: Vector2i, size: int) -> int:
	var count := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var nx := c.x + dx
			var ny := c.y + dy
			if nx >= 0 and nx < size and ny >= 0 and ny < size and state[ny][nx] == PuzzleSolver.SolveState.UNKNOWN:
				count += 1
	return count

# 방금 공개한 단서에서 시작해 공개된 단서들로만 전파한다(PuzzleSolver.solve()의 큐와 같은
# 방식). 새로 확정된 칸을 돌려준다.
static func _propagate(model: PuzzleModel, state: Array, start: Vector2i) -> Array[Vector2i]:
	var size := model.size
	var queue: Array[Vector2i] = [start]
	var queued := {start: true}
	var all_changed: Array[Vector2i] = []
	var head := 0
	while head < queue.size():
		var clue_coord := queue[head]
		head += 1
		queued.erase(clue_coord)
		var changed := PuzzleSolver._apply_clue(model, state, clue_coord.x, clue_coord.y)
		for cell: Vector2i in changed:
			all_changed.append(cell)
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var nx := cell.x + dx
					var ny := cell.y + dy
					if nx < 0 or nx >= size or ny < 0 or ny >= size:
						continue
					if not model.clues_shown[ny][nx]:
						continue
					var neighbor := Vector2i(nx, ny)
					if not queued.has(neighbor):
						queued[neighbor] = true
						queue.append(neighbor)
	return all_changed

# 4단계(쉬운 쪽). 숨은 단서를 무작위로 count개 더 공개한다.
static func _reveal_random_clues(model: PuzzleModel, rng: RandomNumberGenerator, count: int) -> void:
	var hidden: Array[Vector2i] = []
	for coord: Vector2i in _shuffled_coords(model.size, rng):
		if not model.clues_shown[coord.y][coord.x]:
			hidden.append(coord)
	for i in mini(count, hidden.size()):
		model.clues_shown[hidden[i].y][hidden[i].x] = true

# 4단계(어려운 쪽). 공개한 단서를 무작위 순서로 숨겨보고, 여전히 풀리면 숨긴 채 둔다.
# PRUNE_TRIALS번까지만 시도한다 — 한 번이 solve() 1회다.
static func _prune_clues(model: PuzzleModel, rng: RandomNumberGenerator, excess: int) -> void:
	var removed := 0
	var trials := 0
	for coord: Vector2i in _shuffled_coords(model.size, rng):
		if removed >= excess or trials >= PRUNE_TRIALS:
			break
		if not model.clues_shown[coord.y][coord.x]:
			continue
		trials += 1
		model.clues_shown[coord.y][coord.x] = false
		if PuzzleSolver.solve(model).solved:
			removed += 1
		else:
			model.clues_shown[coord.y][coord.x] = true

static func _count_shown(model: PuzzleModel) -> int:
	var count := 0
	for y in model.size:
		for x in model.size:
			if model.clues_shown[y][x]:
				count += 1
	return count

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

static func _no_clues_shown(size: int) -> Array:
	var shown := []
	for _y in size:
		var row := []
		for _x in size:
			row.append(false)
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
