class_name PuzzleSolver
extends RefCounted

enum SolveState { UNKNOWN, WHITE, BLACK }

# 원본(mosaic.c solve_check) 방식: 추측/백트래킹 없는 순수 제약 전파.
#
# 노출된 클루 셀들을 반복해서 훑으며, 각 클루의 3x3 이웃(자기 자신 포함) 중
# "이미 검정으로 확정된 개수"와 "아직 미정인 칸들"을 클루 숫자와 비교한다.
#   - 확정된 검정 개수 == 클루  →  남은 미정 칸은 전부 흰색으로 확정
#   - 확정된 검정 개수 + 미정 칸 수 == 클루  →  남은 미정 칸은 전부 검정으로 확정
# 한 바퀴(모든 클루 셀 순회) 동안 하나라도 새로 확정되면 처음부터 다시 반복하고,
# 더 이상 진전이 없으면 멈춘다. 이 방식만으로 보드 전체 칸이 확정되면 "추측 없이
# 논리만으로 풀 수 있는" 퍼즐이라는 뜻이다 — 각 확정은 그 순간 유일하게 가능한
# 값이었으므로, 끝까지 전부 확정됐다면 그 해는 유일해이기도 하다.
#
# clues_shown이 false인 칸의 클루는 (플레이어에게 보이지 않으므로) 사용하지 않는다.
static func solve(model: PuzzleModel) -> Dictionary:
	var size := model.size
	var state := _initial_state(size)
	var made_progress := true
	while made_progress:
		made_progress = false
		for y in size:
			for x in size:
				if model.clues_shown[y][x] and _apply_clue(model, state, x, y):
					made_progress = true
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

# (cx, cy) 클루로 새로 확정할 수 있는 이웃 칸이 있으면 확정하고 true를 반환한다.
static func _apply_clue(model: PuzzleModel, state: Array, cx: int, cy: int) -> bool:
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
		return false

	if known_black == clue:
		for cell in unknown_cells:
			state[cell.y][cell.x] = SolveState.WHITE
		return true
	if known_black + unknown_cells.size() == clue:
		for cell in unknown_cells:
			state[cell.y][cell.x] = SolveState.BLACK
		return true
	return false

static func _is_fully_determined(state: Array, size: int) -> bool:
	for y in size:
		for x in size:
			if state[y][x] == SolveState.UNKNOWN:
				return false
	return true
