extends Control

const GAME_OVER_SCENE := "res://scenes/GameOver.tscn"
const PUZZLE_COMPLETE_SCENE := "res://scenes/PuzzleComplete.tscn"
const MAIN_SCENE := "res://scenes/Main.tscn"

const CELL_MIN_SIZE := 24
const CELL_MAX_SIZE := 64
const GRID_SIDE_PADDING := 32.0
const GRID_HEIGHT_RATIO := 0.55  # TopBar/ToolBar 등에 내줄 여유를 감안한 세로 사용 비율
const WRONG_FLASH_SECONDS := 0.4

const COLOR_EMPTY_BG := Color("#adaba2")   # 회색 - 아직 손대지 않은 기본 상태
const COLOR_EMPTY_FONT := Color("#202020")
const COLOR_WHITE_BG := Color("#fcfcf8")   # 하얀색 - "하얀색" 도구로 명시적으로 확정한 상태
const COLOR_WHITE_FONT := Color("#202020")
const COLOR_FILLED_BG := Color("#1a1a1a")
const COLOR_FILLED_FONT := Color("#fafafa")
const COLOR_MARKED_BG := Color("#f5b301")
const COLOR_MARKED_FONT := Color("#202020")
const COLOR_WRONG_BG := Color("#e53e3e")
const COLOR_WRONG_FONT := Color("#ffffff")
const CELL_BORDER_COLOR := Color(0, 0, 0, 0.15)

enum ToolMode { FILL, CLEAR, MARK }

var current_tool: ToolMode = ToolMode.FILL
var cell_buttons: Array = []
var _finished := false

var _style_empty: StyleBoxFlat
var _style_white: StyleBoxFlat
var _style_filled: StyleBoxFlat
var _style_marked: StyleBoxFlat
var _style_wrong: StyleBoxFlat

@onready var grid_container: GridContainer = $GridContainer
@onready var back_button: Button = $TopBar/BackButton
@onready var difficulty_label: Label = $TopBar/DifficultyLabel
@onready var time_label: Label = $TopBar/TimeLabel
@onready var mistake_label: Label = $TopBar/MistakeLabel
@onready var fill_button: Button = $ToolBar/FillButton
@onready var clear_button: Button = $ToolBar/ClearButton
@onready var mark_button: Button = $ToolBar/MarkButton

func _ready() -> void:
	_style_empty = _make_cell_style(COLOR_EMPTY_BG)
	_style_white = _make_cell_style(COLOR_WHITE_BG)
	_style_filled = _make_cell_style(COLOR_FILLED_BG)
	_style_marked = _make_cell_style(COLOR_MARKED_BG)
	_style_wrong = _make_cell_style(COLOR_WRONG_BG)

	GameManager.puzzle_completed.connect(_on_puzzle_completed)
	GameManager.game_over.connect(_on_game_over)
	GameManager.mistake_made.connect(_on_mistake_made)
	get_viewport().size_changed.connect(_on_viewport_resized)
	back_button.pressed.connect(_on_back_pressed)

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

func _on_viewport_resized() -> void:
	if GameManager.current_puzzle != null and not _finished:
		_build_grid()

func _make_cell_style(bg_color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg_color
	style.set_corner_radius_all(4)
	style.set_border_width_all(1)
	style.border_color = CELL_BORDER_COLOR
	return style

func _compute_cell_size(grid_size: int) -> int:
	var viewport_size := get_viewport_rect().size
	var usable_width := viewport_size.x - GRID_SIDE_PADDING
	var usable_height := viewport_size.y * GRID_HEIGHT_RATIO
	var available := minf(usable_width, usable_height)
	return clampi(int(available / grid_size), CELL_MIN_SIZE, CELL_MAX_SIZE)

func _build_grid() -> void:
	var puzzle := GameManager.current_puzzle
	for child in grid_container.get_children():
		child.queue_free()
	cell_buttons.clear()

	grid_container.columns = puzzle.size
	var cell_size := _compute_cell_size(puzzle.size)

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
	var style: StyleBoxFlat
	var font_color: Color
	match state:
		GameManager.CellState.FILLED:
			style = _style_filled
			font_color = COLOR_FILLED_FONT
		GameManager.CellState.MARKED:
			style = _style_marked
			font_color = COLOR_MARKED_FONT
		GameManager.CellState.WHITE:
			style = _style_white
			font_color = COLOR_WHITE_FONT
		_:
			style = _style_empty
			font_color = COLOR_EMPTY_FONT
	_apply_cell_look(button, style, font_color)
	button.text = str(puzzle.clues[y][x]) if puzzle.clues_shown[y][x] else ""

func _apply_cell_look(button: Button, style: StyleBoxFlat, font_color: Color) -> void:
	for theme_key in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(theme_key, style)
	for font_key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(font_key, font_color)

func _on_cell_touched(x: int, y: int) -> void:
	var state: GameManager.CellState = {
		ToolMode.FILL: GameManager.CellState.FILLED,
		ToolMode.CLEAR: GameManager.CellState.WHITE,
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
	var mode_text := "도전" if GameManager.current_mode == GameManager.GameMode.CHALLENGE else "일반"
	difficulty_label.text = "난이도: %dx%d (%s)" % [puzzle.size, puzzle.size, mode_text]
	mistake_label.text = "실수: %d/%d" % [GameManager.mistake_count, GameManager.mistake_limit]
	_update_time_label()

func _update_time_label() -> void:
	var total_seconds := int(GameManager.elapsed_seconds)
	time_label.text = "%02d:%02d" % [total_seconds / 60, total_seconds % 60]

func _on_mistake_made(_mistake_count: int, x: int, y: int) -> void:
	_update_top_bar()
	_flash_wrong_cell(x, y)

func _flash_wrong_cell(x: int, y: int) -> void:
	var button: Button = cell_buttons[y][x]
	_apply_cell_look(button, _style_wrong, COLOR_WRONG_FONT)
	await get_tree().create_timer(WRONG_FLASH_SECONDS).timeout
	if is_instance_valid(button) and not _finished:
		_refresh_cell(x, y)

func _on_back_pressed() -> void:
	# 진행 상황은 매 턴 자동저장되므로 확인 없이 바로 메인으로 나간다.
	get_tree().change_scene_to_file(MAIN_SCENE)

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
