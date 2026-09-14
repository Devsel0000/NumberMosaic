class_name PuzzleSolver
extends RefCounted

enum SolveState { UNKNOWN, WHITE, BLACK }

# 원본(mosaic.c solve_check) 방식: 추측/백트래킹 없는 순수 제약 전파.
#
# 노출된 클루 셀들을 훑으며, 각 클루의 3x3 이웃(자기 자신 포함) 중 "이미 검정으로
# 확정된 개수"와 "아직 미정인 칸들"을 클루 숫자와 비교한다.
#   - 확정된 검정 개수 == 클루  →  남은 미정 칸은 전부 흰색으로 확정
#   - 확정된 검정 개수 + 미정 칸 수 == 클루  →  남은 미정 칸은 전부 검정으로 확정
# worklist(큐) 기반 전파: 클루는 "자신의 이웃 중 하나가 방금 새로 확정됐을 때"만
# 다시 검사하면 충분하므로, 매번 보드 전체를 재스캔하지 않고 영향받은 클루만 큐에
# 다시 넣는다. 큐가 비면(더 이상 새로 확정되는 칸이 없으면) 종료. 결과는 "보드
# 전체를 매 라운드 재스캔"하던 이전 방식과 수학적으로 동일한 고정점에 도달하지만,
# 매번 바뀐 부분만 재검사하므로 훨씬 빠르다(칸 하나는 UNKNOWN → WHITE/BLACK으로
# 최대 한 번만 바뀌므로 전체 재검사 횟수가 칸 수·클루 수에 선형으로 bound됨).
# 이 방식만으로 보드 전체 칸이 확정되면 "추측 없이 논리만으로 풀 수 있는" 퍼즐이라는
# 뜻이다 — 각 확정은 그 순간 유일하게 가능한 값이었으므로, 끝까지 전부 확정됐다면
# 그 해는 유일해이기도 하다.
#
# clues_shown이 false인 칸의 클루는 (플레이어에게 보이지 않으므로) 사용하지 않는다.
static func solve(model: PuzzleModel) -> Dictionary:
	var size := model.size
	var state := _initial_state(size)

	var queue: Array[Vector2i] = []
	var queued := {}
	for y in size:
		for x in size:
			if model.clues_shown[y][x]:
				queue.append(Vector2i(x, y))
				queued[Vector2i(x, y)] = true

	var head := 0
	while head < queue.size():
		var clue_coord := queue[head]
		head += 1
		queued.erase(clue_coord)
		var changed_cells := _apply_clue(model, state, clue_coord.x, clue_coord.y)
		for cell in changed_cells:
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var nx := cell.x + dx
					var ny := cell.y + dy
					if nx < 0 or nx >= size or ny < 0 or ny >= size:
						continue
					if not model.clues_shown[ny][nx]:
						continue
					var neighbor_clue := Vector2i(nx, ny)
					if not queued.has(neighbor_clue):
						queued[neighbor_clue] = true
						queue.append(neighbor_clue)

	return {
		"solved": _is_fully_determined(state, size),
		"state": state,
	}

static func _initial_state(size: int) -> Array:
	var state := []
	for _y in size:
		var row := []
		for _x in size:
			row.append(SolveState.UNKNOWN)
		state.append(row)
	return state

# (cx, cy) 클루로 새로 확정할 수 있는 이웃 칸들을 확정하고, 그 칸들의 좌표를 반환한다
# (하나도 새로 확정하지 못했으면 빈 배열).
static func _apply_clue(model: PuzzleModel, state: Array, cx: int, cy: int) -> Array[Vector2i]:
	var clue: int = model.clues[cy][cx]
	var unknown_cells: Array[Vector2i] = []
	var known_black := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var nx := cx + dx
			var ny := cy + dy
			if nx < 0 or nx >= model.size or ny < 0 or ny >= model.size:
				continue
			match state[ny][nx]:
				SolveState.BLACK:
					known_black += 1
				SolveState.UNKNOWN:
					unknown_cells.append(Vector2i(nx, ny))

	if unknown_cells.is_empty():
		return []

	if known_black == clue:
		for cell in unknown_cells:
			state[cell.y][cell.x] = SolveState.WHITE
		return unknown_cells
	if known_black + unknown_cells.size() == clue:
		for cell in unknown_cells:
			state[cell.y][cell.x] = SolveState.BLACK
		return unknown_cells
	return []

static func _is_fully_determined(state: Array, size: int) -> bool:
	for y in size:
		for x in size:
			if state[y][x] == SolveState.UNKNOWN:
				return false
	return true
