extends Control

const GAME_OVER_SCENE := "res://scenes/GameOver.tscn"
const PUZZLE_COMPLETE_SCENE := "res://scenes/PuzzleComplete.tscn"

const CELL_MIN_SIZE := 24
const CELL_MAX_SIZE := 56
const GRID_TARGET_PIXELS := 900.0

enum ToolMode { FILL, CLEAR, MARK }

var current_tool: ToolMode = ToolMode.FILL
var cell_buttons: Array = []
var _finished := false

@onready var grid_container: GridContainer = $GridContainer
@onready var difficulty_label: Label = $TopBar/DifficultyLabel
@onready var time_label: Label = $TopBar/TimeLabel
@onready var mistake_label: Label = $TopBar/MistakeLabel
@onready var fill_button: Button = $ToolBar/FillButton
@onready var clear_button: Button = $ToolBar/ClearButton
@onready var mark_button: Button = $ToolBar/MarkButton

func _ready() -> void:
	GameManager.puzzle_completed.connect(_on_puzzle_completed)
	GameManager.game_over.connect(_on_game_over)
	GameManager.mistake_made.connect(_on_mistake_made)

	for button in [fill_button, clear_button, mark_button]:
		button.toggle_mode = true
	fill_button.pressed.connect(_set_tool.bind(ToolMode.FILL))
	clear_button.pressed.connect(_set_tool.bind(ToolMode.CLEAR))
	mark_button.pressed.connect(_set_tool.bind(ToolMode.MARK))

	if GameManager.current_puzzle == null:
		if not SaveManager.load_saved_game():
			GameManager.start_new_game(SettingsManager.grid_size, SettingsManager.density, GameManager.GameMode.NORMAL)

	_build_grid()
	_update_top_bar()
	_set_tool(ToolMode.FILL)

func _process(delta: float) -> void:
	GameManager.elapsed_seconds += delta
	_update_time_label()

func _build_grid() -> void:
	var puzzle := GameManager.current_puzzle
	for child in grid_container.get_children():
		child.queue_free()
	cell_buttons.clear()

	grid_container.columns = puzzle.size
	var cell_size: int = clampi(int(GRID_TARGET_PIXELS / puzzle.size), CELL_MIN_SIZE, CELL_MAX_SIZE)

	for y in puzzle.size:
		var row: Array = []
		for x in puzzle.size:
			var button := Button.new()
			button.custom_minimum_size = Vector2(cell_size, cell_size)
			button.focus_mode = Control.FOCUS_NONE
			button.pressed.connect(_on_cell_touched.bind(x, y))
			grid_container.add_child(button)
			row.append(button)
		cell_buttons.append(row)

	_refresh_all_cells()

func _refresh_all_cells() -> void:
	var puzzle := GameManager.current_puzzle
	for y in puzzle.size:
		for x in puzzle.size:
			_refresh_cell(x, y)

func _refresh_cell(x: int, y: int) -> void:
	var puzzle := GameManager.current_puzzle
	var button: Button = cell_buttons[y][x]
	var state: GameManager.CellState = puzzle.cell_states[y][x]
	match state:
		GameManager.CellState.FILLED:
			button.text = "■"
		GameManager.CellState.MARKED:
			button.text = "?"
		_:
			button.text = str(puzzle.clues[y][x]) if puzzle.clues_shown[y][x] else ""

func _on_cell_touched(x: int, y: int) -> void:
	var state: GameManager.CellState = {
		ToolMode.FILL: GameManager.CellState.FILLED,
		ToolMode.CLEAR: GameManager.CellState.EMPTY,
		ToolMode.MARK: GameManager.CellState.MARKED,
	}[current_tool]
	GameManager.set_cell_state(x, y, state)
	_refresh_cell(x, y)
	_update_top_bar()
	if not _finished:
		SaveManager.save_current_game()

func _set_tool(tool_mode: ToolMode) -> void:
	current_tool = tool_mode
	fill_button.button_pressed = tool_mode == ToolMode.FILL
	clear_button.button_pressed = tool_mode == ToolMode.CLEAR
	mark_button.button_pressed = tool_mode == ToolMode.MARK

func _update_top_bar() -> void:
	var puzzle := GameManager.current_puzzle
	difficulty_label.text = "난이도: %dx%d" % [puzzle.size, puzzle.size]
	mistake_label.text = "실수: %d/%d" % [GameManager.mistake_count, GameManager.mistake_limit]
	_update_time_label()

func _update_time_label() -> void:
	var total_seconds := int(GameManager.elapsed_seconds)
	time_label.text = "%02d:%02d" % [total_seconds / 60, total_seconds % 60]

func _on_mistake_made(_mistake_count: int) -> void:
	_update_top_bar()

func _on_puzzle_completed(_elapsed_seconds: float) -> void:
	_finished = true
	set_process(false)
	SaveManager.clear_saved_game()
	get_tree().change_scene_to_file(PUZZLE_COMPLETE_SCENE)

func _on_game_over(_mistake_count: int) -> void:
	_finished = true
	set_process(false)
	SaveManager.clear_saved_game()
	get_tree().change_scene_to_file(GAME_OVER_SCENE)
