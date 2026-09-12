class_name PuzzleModel
extends RefCounted

var size: int
var seed_value: int
var clue_reveal_ratio: float
var clues: Array = []          # clues[y][x] = 0..9, 채워진 이웃(3x3, 자기 자신 포함) 수
var clues_shown: Array = []    # clues_shown[y][x] = 이 셀의 숫자를 화면에 노출할지 여부
var solution: Array = []       # solution[y][x] = true(검정)/false(흰색)
var cell_states: Array = []    # cell_states[y][x] = GameManager.CellState
var memo_colors: Array = []    # memo_colors[y][x] = 0..5 (MARKED일 때만 유효), 그 외 -1

func _init(p_size: int = 0, p_seed: int = 0, p_clue_reveal_ratio: float = 0.0) -> void:
	size = p_size
	seed_value = p_seed
	clue_reveal_ratio = p_clue_reveal_ratio

func set_cell_state(x: int, y: int, state, memo_color: int = -1) -> void:
	cell_states[y][x] = state
	memo_colors[y][x] = memo_color if state == GameManager.CellState.MARKED else -1

func is_cell_correct(x: int, y: int) -> bool:
	var is_filled: bool = cell_states[y][x] == GameManager.CellState.FILLED
	return is_filled == solution[y][x]

func is_solved() -> bool:
	for y in size:
		for x in size:
			var expected_filled: bool = solution[y][x]
			var actual_filled: bool = cell_states[y][x] == GameManager.CellState.FILLED
			if expected_filled != actual_filled:
				return false
	return true

func to_dict() -> Dictionary:
	return {
		"size": size,
		"seed_value": seed_value,
		"clue_reveal_ratio": clue_reveal_ratio,
		"clues": clues,
		"clues_shown": clues_shown,
		"solution": solution,
		"cell_states": cell_states,
		"memo_colors": memo_colors,
	}

# seed_value / memo_colors는 SaveManager의 필수 키가 아니다(둘 다 나중에 생긴 필드).
#
# ⚠️ memo_colors가 없는 옛 세이브를 예전엔 빈 배열로 올려서, 칸을 하나만 눌러도
# set_cell_state()의 memo_colors[y][x]에서 범위 밖 접근으로 터졌다. 세이브를
# 버리는 대신 "메모 없음"(-1) 격자로 채워서 진행 상황을 살린다 — 이미 메모한 칸은
# 첫 번째 메모색으로 보인다(game.gd의 _refresh_cell이 -1을 0번 색으로 그린다).
static func from_dict(data: Dictionary) -> PuzzleModel:
	var size: int = data["size"]
	var model := PuzzleModel.new(size, data.get("seed_value", 0), data.get("clue_reveal_ratio", 0.55))
	model.clues = data["clues"]
	model.clues_shown = data["clues_shown"]
	model.solution = data["solution"]
	model.cell_states = data["cell_states"]
	var memo: Variant = data.get("memo_colors", [])
	model.memo_colors = memo if _is_grid(memo, size) else _blank_memo_colors(size)
	return model

static func _is_grid(value: Variant, size: int) -> bool:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != size:
		return false
	for row: Variant in value:
		if typeof(row) != TYPE_ARRAY or (row as Array).size() != size:
			return false
	return true

static func _blank_memo_colors(size: int) -> Array:
	var colors := []
	for _y in size:
		var row := []
		for _x in size:
			row.append(-1)
		colors.append(row)
	return colors
