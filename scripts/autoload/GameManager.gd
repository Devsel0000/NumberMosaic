extends Node

enum GameMode { NORMAL, CHALLENGE }
# EMPTY: 아직 손대지 않은 기본(미결정) 상태. WHITE: "하얀색" 도구로 명시적으로
# 확정한 상태. 둘 다 정답 판정상 "검지 않음"으로 취급되지만 화면에서는 구분해서
# 보여준다 (기본 회색 vs 확정 흰색).
enum CellState { EMPTY, FILLED, MARKED, WHITE }

const UNDO_STACK_LIMIT := 50

signal puzzle_completed(elapsed_seconds: float)
signal game_over(mistake_count: int)
signal mistake_made(mistake_count: int, x: int, y: int)

var current_puzzle: PuzzleModel
var current_mode: GameMode = GameMode.NORMAL
var current_difficulty: SettingsManager.Difficulty = SettingsManager.Difficulty.NORMAL
var mistake_count: int = 0
var mistake_limit: int = 5
var elapsed_seconds: float = 0.0
var is_daily_puzzle: bool = false

var _undo_stack: Array[Dictionary] = []

func start_new_game(grid_size: int, clue_reveal_ratio: float, mode: GameMode, difficulty: SettingsManager.Difficulty, seed_value: int = -1) -> void:
	SaveManager.clear_saved_game()
	current_mode = mode
	current_difficulty = difficulty
	mistake_count = 0
	elapsed_seconds = 0.0
	_undo_stack.clear()
	var actual_seed := seed_value if seed_value != -1 else randi()
	current_puzzle = PuzzleGenerator.generate(actual_seed, grid_size, clue_reveal_ratio)


# 데일리 퍼즐은 전 세계가 같은 판을 풀어야 리더보드 비교가 의미 있어서, 사용자
# 개인 난이도 설정과 무관하게 요일로 난이도를 고정한다: 월~목=보통, 금~일=어려움.
# (예전엔 SettingsManager.difficulty를 그대로 써서, 시드는 같아도 그리드
# 크기·클루 비율이 사람마다 달라 사실상 다른 퍼즐이었다 — 리더보드 비교 자체가
# 무의미했던 버그.) Time.get_date_dict_from_system()의 weekday는 0=일요일.
static func daily_difficulty_for_weekday(weekday: int) -> SettingsManager.Difficulty:
	match weekday:
		1, 2, 3, 4:
			return SettingsManager.Difficulty.NORMAL
		_:
			return SettingsManager.Difficulty.HARD

# 메인 화면 카드가 퍼즐을 시작하지 않고도 "오늘은 몇x몇인지" 미리 보여줄 때 쓴다.
static func today_daily_preset() -> Dictionary:
	var weekday: int = Time.get_date_dict_from_system(true).weekday
	var difficulty := daily_difficulty_for_weekday(weekday)
	var preset: Dictionary = SettingsManager.PRESETS[difficulty]
	return {
		"difficulty": difficulty,
		"grid_size": preset["grid_size"],
		"clue_reveal_ratio": preset["clue_reveal_ratio"],
	}

func start_daily_puzzle() -> void:
	is_daily_puzzle = true
	var daily := today_daily_preset()
	var today_seed := _seed_from_date()
	start_new_game(daily["grid_size"], daily["clue_reveal_ratio"], GameMode.CHALLENGE, daily["difficulty"], today_seed)

func set_cell_state(x: int, y: int, state: CellState, memo_color: int = -1) -> void:
	if current_puzzle == null:
		return
	var prev_state: CellState = current_puzzle.cell_states[y][x]
	var prev_memo: int = current_puzzle.memo_colors[y][x]
	current_puzzle.set_cell_state(x, y, state, memo_color)
	_push_undo(x, y, prev_state, prev_memo)
	# 오답 판정은 "채우기"로 확정할 때만 한다 (AC-03). 비우기/메모는 실수로 세지 않는다.
	if current_mode == GameMode.CHALLENGE and state == CellState.FILLED and not current_puzzle.is_cell_correct(x, y):
		_register_mistake(x, y)
	if current_puzzle.is_solved():
		puzzle_completed.emit(elapsed_seconds)

func _push_undo(x: int, y: int, prev_state: CellState, prev_memo: int) -> void:
	_undo_stack.append({"x": x, "y": y, "state": prev_state, "memo": prev_memo})
	if _undo_stack.size() > UNDO_STACK_LIMIT:
		_undo_stack.pop_front()

func can_undo() -> bool:
	return not _undo_stack.is_empty()

# 실행취소는 칸 상태만 되돌린다. 이미 카운트된 실수는 그대로 유지한다 — 그렇지 않으면
# 도전 모드의 "5회 실수 제한"을 실행취소로 우회할 수 있게 되기 때문이다.
func undo() -> Vector2i:
	if current_puzzle == null or _undo_stack.is_empty():
		return Vector2i(-1, -1)
	var entry: Dictionary = _undo_stack.pop_back()
	current_puzzle.set_cell_state(entry.x, entry.y, entry.state, entry.memo)
	return Vector2i(entry.x, entry.y)

func _register_mistake(x: int, y: int) -> void:
	mistake_count += 1
	mistake_made.emit(mistake_count, x, y)
	if mistake_count >= mistake_limit:
		game_over.emit(mistake_count)

func _seed_from_date() -> int:
	var date := Time.get_date_dict_from_system(true)
	return date.year * 10000 + date.month * 100 + date.day
