extends Node

enum GameMode { NORMAL, CHALLENGE }
# EMPTY: 아직 손대지 않은 기본(미결정) 상태. WHITE: "하얀색" 도구로 명시적으로
# 확정한 상태. 둘 다 정답 판정상 "검지 않음"으로 취급되지만 화면에서는 구분해서
# 보여준다 (기본 회색 vs 확정 흰색).
enum CellState { EMPTY, FILLED, MARKED, WHITE }

signal puzzle_completed(elapsed_seconds: float)
signal game_over(mistake_count: int)
signal mistake_made(mistake_count: int, x: int, y: int)

var current_puzzle: PuzzleModel
var current_mode: GameMode = GameMode.NORMAL
var mistake_count: int = 0
var mistake_limit: int = 5
var elapsed_seconds: float = 0.0
var is_daily_puzzle: bool = false

func start_new_game(grid_size: int, density: float, mode: GameMode, seed_value: int = -1) -> void:
	SaveManager.clear_saved_game()
	current_mode = mode
	mistake_count = 0
	elapsed_seconds = 0.0
	var actual_seed := seed_value if seed_value != -1 else randi()
	current_puzzle = PuzzleGenerator.generate(actual_seed, grid_size, density)

func start_daily_puzzle() -> void:
	is_daily_puzzle = true
	var today_seed := _seed_from_date()
	start_new_game(SettingsManager.grid_size, SettingsManager.density, GameMode.CHALLENGE, today_seed)

func set_cell_state(x: int, y: int, state: CellState, memo_color: int = -1) -> void:
	if current_puzzle == null:
		return
	current_puzzle.set_cell_state(x, y, state, memo_color)
	# 오답 판정은 "채우기"로 확정할 때만 한다 (AC-03). 비우기/메모는 실수로 세지 않는다.
	if current_mode == GameMode.CHALLENGE and state == CellState.FILLED and not current_puzzle.is_cell_correct(x, y):
		_register_mistake(x, y)
	if current_puzzle.is_solved():
		puzzle_completed.emit(elapsed_seconds)

func _register_mistake(x: int, y: int) -> void:
	mistake_count += 1
	mistake_made.emit(mistake_count, x, y)
	if mistake_count >= mistake_limit:
		game_over.emit(mistake_count)

func _seed_from_date() -> int:
	var date := Time.get_date_dict_from_system(true)
	return date.year * 10000 + date.month * 100 + date.day
