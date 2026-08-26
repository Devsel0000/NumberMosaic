extends Control

const GAME_OVER_SCENE := "res://scenes/GameOver.tscn"
const PUZZLE_COMPLETE_SCENE := "res://scenes/PuzzleComplete.tscn"
const MAIN_SCENE := "res://scenes/Main.tscn"

const CELL_MIN_SIZE := 24
const CELL_MAX_SIZE := 64
const GRID_SIDE_PADDING := 32.0
const GRID_HEIGHT_RATIO := 0.5  # TopBar/ToolBar 등에 내줄 여유를 감안한 세로 사용 비율
const WRONG_FLASH_SECONDS := 0.4
const MEMO_SWATCH_SIZE := 36

const COLOR_EMPTY_BG := Color("#adaba2")   # 회색 - 아직 손대지 않은 기본 상태
const COLOR_EMPTY_FONT := Color("#202020")
const COLOR_WHITE_BG := Color("#fcfcf8")   # 하얀색 - "하얀색" 도구로 명시적으로 확정한 상태
const COLOR_WHITE_FONT := Color("#202020")
const COLOR_FILLED_BG := Color("#1a1a1a")
const COLOR_FILLED_FONT := Color("#fafafa")
const COLOR_MARKED_FONT := Color("#202020")
const COLOR_WRONG_BG := Color("#e53e3e")
const COLOR_WRONG_FONT := Color("#ffffff")
const CELL_BORDER_COLOR := Color(0, 0, 0, 0.15)

# 클루 숫자 글자색 오버라이드: 이웃 상태만으로 판단하는 "자체 모순 검사"라서
# 도전 모드 여부와 무관하게 항상 적용된다 (오답 시 배경이 잠깐 빨갛게 깜빡이는
# 기존 피드백과는 별개 — 그건 정답과 비교, 이건 클루 숫자와의 논리적 정합성만 확인).
const COLOR_CLUE_CONTRADICTED := Color("#d32f2f")  # 이웃 상태가 클루 숫자와 모순
const COLOR_CLUE_FULLY_USED := Color("#8a8a8a")    # 이웃이 전부 확정돼 이 클루를 다 썼음

# 메모 색상 팔레트(6종)와 각 색에 대응하는 아이콘. 색맹 등으로 색만으로 구분하기
# 어려운 사용자를 위해 스와치 버튼에 아이콘을 함께 표시한다. 인덱스가
# PuzzleModel.memo_colors에 그대로 저장된다.
const MEMO_COLORS: Array[Color] = [
	Color("#f5b301"),  # 노랑
	Color("#3d8bd4"),  # 파랑
	Color("#4caf50"),  # 초록
	Color("#e0559a"),  # 분홍
	Color("#8e44ad"),  # 보라
	Color("#e67e22"),  # 주황
]
const MEMO_ICONS: Array[String] = ["☀️", "🌙", "🍃", "🍑", "🍇", "🍊"]

const DIFFICULTY_LABELS := {
	SettingsManager.Difficulty.EASY: "쉬움",
	SettingsManager.Difficulty.NORMAL: "보통",
	SettingsManager.Difficulty.HARD: "어려움",
	SettingsManager.Difficulty.CUSTOM: "커스텀",
}

enum ToolMode { FILL, CLEAR, MEMO }
enum ClueStatus { NORMAL, CONTRADICTED, FULLY_USED }

var current_tool: ToolMode = ToolMode.FILL
var current_memo_color: int = 0
var cell_buttons: Array = []
var _finished := false

var _style_empty: StyleBoxFlat
var _style_white: StyleBoxFlat
var _style_filled: StyleBoxFlat
var _style_wrong: StyleBoxFlat
var _memo_styles: Array[StyleBoxFlat] = []
var _memo_buttons: Array[Button] = []

@onready var grid_container: GridContainer = $GridContainer
@onready var back_button: Button = $TopBar/BackButton
@onready var undo_button: Button = $TopBar/UndoButton
@onready var difficulty_label: Label = $TopBar/DifficultyLabel
@onready var time_label: Label = $TopBar/TimeLabel
@onready var mistake_label: Label = $TopBar/MistakeLabel
@onready var fill_button: Button = $ToolBar/PrimaryRow/FillButton
@onready var clear_button: Button = $ToolBar/PrimaryRow/ClearButton
@onready var memo_row: HBoxContainer = $ToolBar/MemoRow

func _ready() -> void:
	_style_empty = _make_cell_style(COLOR_EMPTY_BG)
	_style_white = _make_cell_style(COLOR_WHITE_BG)
	_style_filled = _make_cell_style(COLOR_FILLED_BG)
	_style_wrong = _make_cell_style(COLOR_WRONG_BG)
	for color in MEMO_COLORS:
		_memo_styles.append(_make_cell_style(color))

	GameManager.puzzle_completed.connect(_on_puzzle_completed)
	GameManager.game_over.connect(_on_game_over)
	GameManager.mistake_made.connect(_on_mistake_made)
	get_viewport().size_changed.connect(_on_viewport_resized)
	back_button.pressed.connect(_on_back_pressed)
	undo_button.pressed.connect(_on_undo_pressed)

	fill_button.toggle_mode = true
	clear_button.toggle_mode = true
	fill_button.pressed.connect(_set_tool.bind(ToolMode.FILL, -1))
	clear_button.pressed.connect(_set_tool.bind(ToolMode.CLEAR, -1))
	_build_memo_buttons()

	if GameManager.current_puzzle == null:
		if not SaveManager.load_saved_game():
			GameManager.start_new_game(
				SettingsManager.grid_size,
				SettingsManager.clue_reveal_ratio,
				GameManager.GameMode.NORMAL,
				SettingsManager.difficulty
			)

	_build_grid()
	_update_top_bar()
	_set_tool(ToolMode.FILL, -1)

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

func _build_memo_buttons() -> void:
	for i in MEMO_COLORS.size():
		var button := Button.new()
		button.custom_minimum_size = Vector2(MEMO_SWATCH_SIZE, MEMO_SWATCH_SIZE)
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.text = MEMO_ICONS[i]
		button.tooltip_text = "메모 색상 %d. 같은 색으로 표시된 칸을 다시 누르면 지워집니다." % (i + 1)
		_apply_cell_look(button, _memo_styles[i], COLOR_MARKED_FONT)
		button.pressed.connect(_set_tool.bind(ToolMode.MEMO, i))
		memo_row.add_child(button)
		_memo_buttons.append(button)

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

# (x, y)가 바뀌면 그 칸을 클루로 삼는 3x3 이웃 전부의 모순/완료 표시도 다시
# 계산해야 하므로, 단일 칸이 아니라 그 3x3 범위를 통째로 갱신한다.
func _refresh_neighborhood(x: int, y: int) -> void:
	var puzzle := GameManager.current_puzzle
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var nx := x + dx
			var ny := y + dy
			if nx >= 0 and nx < puzzle.size and ny >= 0 and ny < puzzle.size:
				_refresh_cell(nx, ny)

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
			var memo_index: int = puzzle.memo_colors[y][x]
			if memo_index < 0 or memo_index >= _memo_styles.size():
				memo_index = 0
			style = _memo_styles[memo_index]
			font_color = COLOR_MARKED_FONT
		GameManager.CellState.WHITE:
			style = _style_white
			font_color = COLOR_WHITE_FONT
		_:
			style = _style_empty
			font_color = COLOR_EMPTY_FONT
	if puzzle.clues_shown[y][x]:
		match _clue_status(x, y):
			ClueStatus.CONTRADICTED:
				font_color = COLOR_CLUE_CONTRADICTED
			ClueStatus.FULLY_USED:
				font_color = COLOR_CLUE_FULLY_USED
	_apply_cell_look(button, style, font_color)
	button.text = str(puzzle.clues[y][x]) if puzzle.clues_shown[y][x] else ""

# 이 클루(x, y)의 3x3 이웃(자기 자신 포함) 중 확정된 칸들이 클루 숫자와 모순되는지,
# 혹은 남은 미정 칸이 없어 이 클루의 정보를 이미 다 썼는지 판단한다.
# FILLED/WHITE만 "확정"으로 치고, EMPTY/MARKED(메모)는 아직 미정으로 취급한다.
func _clue_status(x: int, y: int) -> ClueStatus:
	var puzzle := GameManager.current_puzzle
	var clue: int = puzzle.clues[y][x]
	var known_black := 0
	var unknown_count := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var nx := x + dx
			var ny := y + dy
			if nx < 0 or nx >= puzzle.size or ny < 0 or ny >= puzzle.size:
				continue
			match puzzle.cell_states[ny][nx]:
				GameManager.CellState.FILLED:
					known_black += 1
				GameManager.CellState.WHITE:
					pass
				_:
					unknown_count += 1
	if known_black > clue or known_black + unknown_count < clue:
		return ClueStatus.CONTRADICTED
	if unknown_count == 0:
		return ClueStatus.FULLY_USED
	return ClueStatus.NORMAL

func _apply_cell_look(button: Button, style: StyleBoxFlat, font_color: Color) -> void:
	for theme_key in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(theme_key, style)
	for font_key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(font_key, font_color)

func _on_cell_touched(x: int, y: int) -> void:
	var target_state: GameManager.CellState
	var target_memo_color := -1
	match current_tool:
		ToolMode.FILL:
			target_state = GameManager.CellState.FILLED
		ToolMode.CLEAR:
			target_state = GameManager.CellState.WHITE
		ToolMode.MEMO:
			target_state = GameManager.CellState.MARKED
			target_memo_color = current_memo_color

	# 같은 도구(같은 메모 색 포함)로 이미 확정된 칸을 다시 누르면 지운다.
	var puzzle := GameManager.current_puzzle
	var already_same: bool = puzzle.cell_states[y][x] == target_state
	if already_same and target_state == GameManager.CellState.MARKED:
		already_same = puzzle.memo_colors[y][x] == target_memo_color

	if already_same:
		GameManager.set_cell_state(x, y, GameManager.CellState.EMPTY)
	else:
		GameManager.set_cell_state(x, y, target_state, target_memo_color)

	_refresh_neighborhood(x, y)
	_update_top_bar()
	if not _finished:
		SaveManager.save_current_game()

func _on_undo_pressed() -> void:
	var cell := GameManager.undo()
	if cell.x < 0:
		return
	_refresh_neighborhood(cell.x, cell.y)
	_update_top_bar()
	if not _finished:
		SaveManager.save_current_game()

func _set_tool(tool_mode: ToolMode, memo_color: int) -> void:
	current_tool = tool_mode
	if tool_mode == ToolMode.MEMO:
		current_memo_color = memo_color
	fill_button.button_pressed = tool_mode == ToolMode.FILL
	clear_button.button_pressed = tool_mode == ToolMode.CLEAR
	for i in _memo_buttons.size():
		_memo_buttons[i].button_pressed = tool_mode == ToolMode.MEMO and i == current_memo_color

func _update_top_bar() -> void:
	var puzzle := GameManager.current_puzzle
	var mode_text := "도전" if GameManager.current_mode == GameManager.GameMode.CHALLENGE else "일반"
	var difficulty_text: String = DIFFICULTY_LABELS.get(GameManager.current_difficulty, "?")
	difficulty_label.text = "%s %dx%d (%s)" % [difficulty_text, puzzle.size, puzzle.size, mode_text]
	mistake_label.text = "실수: %d/%d" % [GameManager.mistake_count, GameManager.mistake_limit]
	undo_button.disabled = not GameManager.can_undo()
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
	StatsManager.record_completion(GameManager.current_difficulty, GameManager.current_mode, GameManager.elapsed_seconds)
	SaveManager.clear_saved_game()
	get_tree().change_scene_to_file(PUZZLE_COMPLETE_SCENE)

func _on_game_over(_mistake_count: int) -> void:
	_finished = true
	set_process(false)
	SaveManager.clear_saved_game()
	get_tree().change_scene_to_file(GAME_OVER_SCENE)
