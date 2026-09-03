extends Control

# main.gd/settings.gd와 같은 방식(코드로 전체 조립)으로 새로 작성.
# docs/design/Game.dc.html 목업 기준 + 아래는 목업에 없어서 이번에 새로 추가한 것:
#   - 격자 확대/축소: 두 손가락 핀치(모바일) / Ctrl+휠·트랙패드 확대제스처(데스크톱,
#     여기서는 Godot 에디터로 직접 렌더링을 못 봐서 데스크톱에서도 테스트 가능하게).
#   - "완료확인" 버튼: 이미 매 수마다 자동으로 정답 여부를 확인하므로(뒷단), 이
#     버튼은 정답과 몇 칸 일치하는지 개수만 토스트로 보여준다(어느 칸이 틀렸는지는
#     안 알려줌 — 힌트가 아니라 진행 상황 확인용).
#   - "한 칸 공개"/"틀린 곳 확인" 힌트 트레이는 목업처럼 미구현 placeholder로 둠.

const GAME_OVER_SCENE := "res://scenes/GameOver.tscn"
const PUZZLE_COMPLETE_SCENE := "res://scenes/PuzzleComplete.tscn"
const MAIN_SCENE := "res://scenes/Main.tscn"

const CELL_MIN_SIZE := 24
const CELL_MAX_SIZE := 64
const GRID_HEIGHT_RATIO := 0.42  # TopBar/힌트 트레이/툴바 등에 내줄 여유를 감안한 세로 사용 비율
const WRONG_FLASH_SECONDS := 0.4
const MEMO_SWATCH_SIZE := 34
const TOAST_SECONDS := 1.6

const MIN_ZOOM := 0.6
const MAX_ZOOM := 2.2
const WHEEL_ZOOM_STEP := 0.1

# 채우기/비우기 칸은 테마와 무관하게 항상 "어두운 칸=밝은 글자" /
# "밝은 칸=어두운 글자" 조합을 유지해야 하므로(Palette.cell_filled/cell_white가
# 다크 테마에서도 각각 어둡게/밝게 고정돼 있음), 테마별 text_primary/oninverse를
# 쓰지 않고 고정값을 쓴다.
const CELL_FILLED_FONT := Color("#FAFAFA")
const CELL_WHITE_FONT := Color("#202020")

# 목업의 메모 색상 팔레트(6종) 그대로 사용 — 인덱스가 PuzzleModel.memo_colors에
# 그대로 저장된다.
const MEMO_COLORS: Array[Color] = [
	Color("#E06666"),
	Color("#E0954D"),
	Color("#E0C34D"),
	Color("#7FB37F"),
	Color("#6699CC"),
	Color("#9B7FBF"),
]

const DIFFICULTY_LABELS := {
	SettingsManager.Difficulty.EASY: "쉬움",
	SettingsManager.Difficulty.NORMAL: "보통",
	SettingsManager.Difficulty.HARD: "어려움",
	SettingsManager.Difficulty.CUSTOM: "커스텀",
}

enum ToolMode { FILL, CLEAR, MEMO }
enum ClueStatus { NORMAL, CONTRADICTED, FULLY_USED }

var _colors: Dictionary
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

var _fill_button: Button
var _clear_button: Button
var _memo_tool_button: Button
var _undo_button: Button
var _check_button: Button
var _difficulty_label: Label
var _time_label: Label
var _mistake_dots: Array = []
var _grid_viewport: CenterContainer
var grid_container: GridContainer
var _memo_row: Control

var _zoom := 1.0
var _touch_points: Dictionary = {}
var _pinch_start_distance := 0.0
var _pinch_start_zoom := 1.0
var _pinch_start_midpoint := Vector2.ZERO
var _pan_start_position := Vector2.ZERO
var _grid_home_position := Vector2.ZERO

func _ready() -> void:
	_colors = Palette.current()
	_apply_customization()
	_build_styles()

	GameManager.puzzle_completed.connect(_on_puzzle_completed)
	GameManager.game_over.connect(_on_game_over)
	GameManager.mistake_made.connect(_on_mistake_made)
	get_viewport().size_changed.connect(_on_viewport_resized)

	# 타이머는 판이 준비된 뒤부터 돈다 — 생성을 기다리는 동안 시간이 흐르면
	# 리더보드 기록이 기기 성능에 따라 달라진다.
	set_process(false)
	if not await _ensure_puzzle_ready():
		return

	# 완료 보상 청구용 토큰을 미리 받아둔다 — 풀이가 끝날 때 요청하면 그만큼
	# 늦어지니 시작하자마자 캐시해둔다. 데일리 퍼즐 제출용 토큰은 이제 시드와
	# 함께 GET /daily에서 같이 받아온다(LeaderboardClient.fetch_daily 참고).
	if GameManager.is_daily_puzzle:
		ShopClient.request_reward_token("daily_challenge", GameManager.current_difficulty)
	elif GameManager.current_mode == GameManager.GameMode.NORMAL:
		ShopClient.request_reward_token("normal_mode", GameManager.current_difficulty)

	_build_ui()
	_build_grid()
	_update_top_bar()
	_set_tool(ToolMode.FILL, -1)
	set_process(true)

# 화면을 그리기 전에 current_puzzle이 준비되도록 보장한다. 생성이 백그라운드
# 스레드에서 돌고 있으면 로딩 오버레이를 띄우고 기다린다.
# 기다리는 동안 씬을 벗어났으면(뒤로가기 등) false를 돌려주고 아무 것도 안 한다.
func _ensure_puzzle_ready() -> bool:
	if not GameManager.is_generating() and GameManager.current_puzzle == null:
		# 앱을 껐다 켠 경우: 저장된 판을 복원하고, 없으면 설정값으로 새로 만든다.
		if not SaveManager.load_saved_game():
			GameManager.begin_new_game(
				SettingsManager.grid_size,
				SettingsManager.clue_reveal_ratio,
				GameManager.GameMode.NORMAL,
				SettingsManager.difficulty
			)
	if not GameManager.is_generating():
		return true

	var overlay := _build_loading_overlay()
	await GameManager.generation_finished
	if not is_inside_tree():
		return false
	overlay.queue_free()
	return true

# 생성이 끝날 때까지 덮어두는 화면. 입력을 막고(mouse_filter STOP), 점 세 개가
# 천천히 깜빡여서 "멈춘 게 아니라 계산 중"이라는 걸 보여준다.
func _build_loading_overlay() -> Control:
	var overlay := ColorRect.new()
	overlay.color = _colors.bg_base
	overlay.anchor_right = 1.0
	overlay.anchor_bottom = 1.0
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)

	var center := CenterContainer.new()
	center.anchor_right = 1.0
	center.anchor_bottom = 1.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 10)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(vbox)

	var title := UIKit.styled_label("퍼즐을 만드는 중", _colors.text_primary, 16)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var dots := UIKit.styled_label("● ● ●", _colors.accent, 14)
	dots.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.pin_default_font(dots)
	vbox.add_child(dots)

	var tween := create_tween().set_loops()
	tween.tween_property(dots, "modulate:a", 0.25, 0.55).set_trans(Tween.TRANS_SINE)
	tween.tween_property(dots, "modulate:a", 1.0, 0.55).set_trans(Tween.TRANS_SINE)

	return overlay

# 꾸미기(Customize)에서 고른 배경/채우기색/비우기색을 현재 테마 팔레트 위에
# 덮어쓴다. 배경은 어두운 프리셋("미드나잇")을 고를 수도 있어서, 그 위에 얹는
# text_primary/text_secondary도 프리셋에 같이 저장된 값으로 같이 바꿔야 글자가
# 묻히지 않는다 — 그 외(accent/danger/grid_line/bg_surface 등)는 라이트/다크
# 테마 값을 그대로 쓴다.
func _apply_customization() -> void:
	var bg_preset := CustomizePresets.find(CustomizePresets.BACKGROUNDS, SettingsManager.board_background_id)
	_colors.bg_base = Color(bg_preset["color"])
	_colors.text_primary = Color(bg_preset["text_primary"])
	_colors.text_secondary = Color(bg_preset["text_secondary"])
	_colors.clue_fully_used = Color(bg_preset["clue_fully_used"])

	var fill_preset := CustomizePresets.find(CustomizePresets.FILL_COLORS, SettingsManager.fill_color_id)
	_colors.cell_filled = Color(fill_preset["color"])

	var empty_preset := CustomizePresets.find(CustomizePresets.EMPTY_COLORS, SettingsManager.empty_color_id)
	_colors.cell_white = Color(empty_preset["color"])

	# "글자색"을 따로 골랐으면(기본=배경에 맞춤이 아니면) 기본(미확정) 칸의 클루
	# 숫자 색만 덮어쓴다. 채우기/비우기 칸은 항상 고정된 대비색(CELL_FILLED_FONT/
	# CELL_WHITE_FONT)을 쓰므로 여긴 영향 없음 — 가독성이 깨질 일이 없다.
	if SettingsManager.font_color_id != "auto":
		var font_color_preset := CustomizePresets.find(CustomizePresets.FONT_COLORS, SettingsManager.font_color_id)
		_colors.text_primary = Color(font_color_preset["color"])

func _build_styles() -> void:
	_style_empty = _make_cell_style(_colors.cell_default)
	_style_white = _make_cell_style(_colors.cell_white)
	_style_filled = _make_cell_style(_colors.cell_filled)
	_style_wrong = _make_cell_style(_colors.danger)
	_memo_styles.clear()
	for color in MEMO_COLORS:
		_memo_styles.append(_make_cell_style(color))

func _make_cell_style(bg_color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg_color
	style.set_corner_radius_all(4)
	style.set_border_width_all(1)
	style.border_color = _colors.grid_line
	return style

func _process(delta: float) -> void:
	GameManager.elapsed_seconds += delta
	_update_time_label()

func _on_viewport_resized() -> void:
	# 로딩 중에는 grid_container가 아직 없다 — 그때 회전/리사이즈가 오면 크래시한다.
	if grid_container != null and GameManager.current_puzzle != null and not _finished:
		_build_grid()

# ---------- 두 손가락 핀치 / Ctrl+휠 / 트랙패드 확대 제스처로 격자 확대·축소 ----------

func _input(event: InputEvent) -> void:
	if _finished:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_points[event.index] = event.position
		else:
			_touch_points.erase(event.index)
		_reset_pinch_baseline()
		# 손가락을 다 떼고 거의 원래 배율이면, 이동(팬)했던 위치도 함께 원위치로
		# 스냅한다 — 확대 후 이동 기능에 정밀한 경계 clamp를 두는 대신, 손을 뗐을
		# 때 "축소해서 다시 모으면 가운데로 돌아온다"는 손쉬운 리셋 동작을 제공.
		if _touch_points.is_empty() and _zoom <= MIN_ZOOM + 0.02:
			_apply_zoom(1.0)
			grid_container.position = _grid_home_position
	elif event is InputEventScreenDrag:
		if _touch_points.has(event.index):
			_touch_points[event.index] = event.position
			_update_pinch_zoom()
	elif event is InputEventMagnifyGesture:
		_apply_zoom(_zoom * event.factor)
	elif event is InputEventMouseButton and event.pressed and event.ctrl_pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_apply_zoom(_zoom + WHEEL_ZOOM_STEP)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_apply_zoom(_zoom - WHEEL_ZOOM_STEP)

func _reset_pinch_baseline() -> void:
	if _touch_points.size() == 2:
		var points := _touch_points.values()
		var a: Vector2 = points[0]
		var b: Vector2 = points[1]
		_pinch_start_distance = a.distance_to(b)
		_pinch_start_zoom = _zoom
		_pinch_start_midpoint = (a + b) / 2.0
		_pan_start_position = grid_container.position
	else:
		_pinch_start_distance = 0.0

# 두 손가락 거리 변화 = 확대/축소, 두 손가락 중점의 이동 = 화면 이동(팬). 핀치와
# 팬을 한 번의 두 손가락 제스처로 동시에 처리한다(표준 핀치줌 UI 관례).
func _update_pinch_zoom() -> void:
	if _touch_points.size() != 2 or _pinch_start_distance <= 0.0:
		return
	var points := _touch_points.values()
	var a: Vector2 = points[0]
	var b: Vector2 = points[1]
	var ratio := a.distance_to(b) / _pinch_start_distance
	_apply_zoom(_pinch_start_zoom * ratio)

	var current_midpoint := (a + b) / 2.0
	grid_container.position = _pan_start_position + (current_midpoint - _pinch_start_midpoint)

func _apply_zoom(new_zoom: float) -> void:
	_zoom = clampf(new_zoom, MIN_ZOOM, MAX_ZOOM)
	grid_container.pivot_offset = grid_container.size / 2.0
	grid_container.scale = Vector2(_zoom, _zoom)

# ---------- UI 조립 ----------

func _build_ui() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0

	var background := ColorRect.new()
	background.color = _colors.bg_base
	background.anchor_right = 1.0
	background.anchor_bottom = 1.0
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var root := VBoxContainer.new()
	root.anchor_right = 1.0
	root.anchor_bottom = 1.0
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	root.add_child(_build_top_bar())
	root.add_child(_build_item_tray())

	_grid_viewport = CenterContainer.new()
	_grid_viewport.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_grid_viewport.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_viewport.clip_contents = true
	root.add_child(_grid_viewport)

	grid_container = GridContainer.new()
	_grid_viewport.add_child(grid_container)

	_memo_row = _build_memo_row()
	_memo_row.visible = false
	root.add_child(_memo_row)

	root.add_child(_build_toolbar())

func _build_top_bar() -> MarginContainer:
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 18)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 6)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)

	# 좌/우 그룹을 둘 다 SIZE_EXPAND_FILL로 동일하게 늘려서, 가운데 타이머가 좌/우
	# 그룹의 폭 차이와 무관하게 항상 줄 한가운데 오도록 한다(3분할 정렬 기법).
	var left_group := HBoxContainer.new()
	left_group.add_theme_constant_override("separation", 10)
	left_group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_group.alignment = BoxContainer.ALIGNMENT_BEGIN
	row.add_child(left_group)

	var back_button := Button.new()
	back_button.text = "←"
	back_button.flat = true
	back_button.focus_mode = Control.FOCUS_NONE
	back_button.add_theme_color_override("font_color", _colors.text_primary)
	back_button.add_theme_color_override("font_hover_color", _colors.accent)
	back_button.add_theme_font_size_override("font_size", 20)
	UIKit.pin_default_font(back_button)
	back_button.pressed.connect(_on_back_pressed)
	left_group.add_child(back_button)

	var difficulty_pill := PanelContainer.new()
	difficulty_pill.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 999))
	var pill_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		pill_margin.add_theme_constant_override(side, 12)
	for side in ["margin_top", "margin_bottom"]:
		pill_margin.add_theme_constant_override(side, 6)
	difficulty_pill.add_child(pill_margin)
	_difficulty_label = UIKit.styled_label("", _colors.text_secondary, 12)
	pill_margin.add_child(_difficulty_label)
	left_group.add_child(difficulty_pill)

	_time_label = UIKit.styled_label("00:00", _colors.text_primary, 18)
	row.add_child(_time_label)

	var right_group := HBoxContainer.new()
	right_group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_group.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(right_group)

	var dots_row := HBoxContainer.new()
	dots_row.add_theme_constant_override("separation", 4)
	_mistake_dots.clear()
	for i in GameManager.mistake_limit:
		var dot := PanelContainer.new()
		dot.custom_minimum_size = Vector2(8, 8)
		# 이 값이 없으면 HBoxContainer가 세로로 꽉 채워서 점이 아니라 막대로 보인다.
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		dot.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.grid_line, 999))
		dots_row.add_child(dot)
		_mistake_dots.append(dot)
	right_group.add_child(dots_row)

	return margin

func _build_item_tray() -> MarginContainer:
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 18)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 2)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)
	row.add_child(_build_hint_placeholder("한 칸 공개"))
	row.add_child(_build_hint_placeholder("틀린 곳 확인"))

	return margin

func _build_hint_placeholder(title: String) -> Button:
	var button := Button.new()
	button.text = ""
	button.disabled = true
	button.custom_minimum_size = Vector2(0, 44)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.tooltip_text = "준비 중입니다."
	var style := UIKit.panel_style(_colors.bg_base, 14, _colors.grid_line, 1)
	for key in ["normal", "disabled"]:
		button.add_theme_stylebox_override(key, style)

	var inner_margin := MarginContainer.new()
	inner_margin.anchor_right = 1.0
	inner_margin.anchor_bottom = 1.0
	inner_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["margin_left", "margin_right"]:
		inner_margin.add_theme_constant_override(side, 10)
	button.add_child(inner_margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	inner_margin.add_child(vbox)

	var title_label := UIKit.styled_label(title, _colors.text_secondary, 12)
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(title_label)
	var sub_label := UIKit.styled_label("준비 중", _colors.text_secondary, 10)
	sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(sub_label)

	return button

func _build_memo_row() -> Control:
	# 바깥(마진/센터 영역)은 투명하게 두고, 스와치들을 감싼 둥근 알약 박스에만
	# 배경을 준다 — 이 박스 전체가 _set_tool()에서 위로 떠오르듯 슬라이드인/아웃
	# 애니메이션된다.
	var outer_margin := MarginContainer.new()
	outer_margin.add_theme_constant_override("margin_top", 4)
	outer_margin.add_theme_constant_override("margin_bottom", 12)

	var center := CenterContainer.new()
	outer_margin.add_child(center)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 999, _colors.grid_line, 1))
	center.add_child(card)

	var inner_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		inner_margin.add_theme_constant_override(side, 18)
	for side in ["margin_top", "margin_bottom"]:
		inner_margin.add_theme_constant_override(side, 10)
	card.add_child(inner_margin)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	_memo_buttons.clear()
	for i in MEMO_COLORS.size():
		var button := Button.new()
		button.custom_minimum_size = Vector2(MEMO_SWATCH_SIZE, MEMO_SWATCH_SIZE)
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.tooltip_text = "메모 색상 %d. 같은 색으로 표시된 칸을 다시 누르면 지워집니다." % (i + 1)
		var round_style := _memo_styles[i].duplicate() as StyleBoxFlat
		round_style.set_corner_radius_all(MEMO_SWATCH_SIZE)
		_apply_cell_look(button, round_style, _colors.text_primary)
		button.pressed.connect(_set_tool.bind(ToolMode.MEMO, i))
		row.add_child(button)
		_memo_buttons.append(button)
	inner_margin.add_child(row)

	return outer_margin

func _build_toolbar() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := UIKit.panel_style(_colors.bg_surface, 0)
	style.border_width_top = 1
	style.border_color = _colors.grid_line
	panel.add_theme_stylebox_override("panel", style)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 22)
	panel.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	margin.add_child(row)

	_fill_button = _build_tool_button("채우기", true, true)
	_fill_button.pressed.connect(_set_tool.bind(ToolMode.FILL, -1))
	row.add_child(_fill_button)

	_clear_button = _build_tool_button("비우기", true, false)
	_clear_button.pressed.connect(_set_tool.bind(ToolMode.CLEAR, -1))
	row.add_child(_clear_button)

	_memo_tool_button = _build_tool_button("메모", true, false)
	_memo_tool_button.pressed.connect(_set_tool.bind(ToolMode.MEMO, -1))
	row.add_child(_memo_tool_button)

	_undo_button = _build_tool_button("실행취소", false)
	_undo_button.pressed.connect(_on_undo_pressed)
	row.add_child(_undo_button)

	_check_button = _build_tool_button("완료확인", false)
	_check_button.pressed.connect(_on_check_pressed)
	row.add_child(_check_button)

	return panel

func _build_tool_button(label_text: String, toggle: bool, active: bool = false) -> Button:
	var button := Button.new()
	button.text = label_text
	button.toggle_mode = toggle
	if toggle:
		button.button_pressed = active
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0, 54)
	_style_tool_button(button, active)
	return button

func _style_tool_button(button: Button, active: bool) -> void:
	var bg: Color = _colors.accent if active else Color(0, 0, 0, 0)
	var font_color: Color = _colors.text_oninverse if active else _colors.text_secondary
	UIKit.apply_flat_button(button, bg, font_color, 14)

# ---------- 격자 ----------

func _compute_cell_size(grid_size: int) -> int:
	var viewport_size := get_viewport_rect().size
	var usable_width := viewport_size.x - 32.0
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

	_zoom = 1.0
	grid_container.scale = Vector2.ONE
	grid_container.position = Vector2.ZERO
	_touch_points.clear()
	_pinch_start_distance = 0.0
	# CenterContainer가 새 grid_container 크기를 반영해 가운데로 배치하는 건
	# 이번 프레임 정렬(sort) 이후라, 그 위치를 한 프레임 뒤에 "원위치"로 저장해둔다.
	call_deferred("_capture_grid_home")

	_refresh_all_cells()

func _capture_grid_home() -> void:
	_grid_home_position = grid_container.position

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
			font_color = CELL_FILLED_FONT
		GameManager.CellState.MARKED:
			var memo_index: int = puzzle.memo_colors[y][x]
			if memo_index < 0 or memo_index >= _memo_styles.size():
				memo_index = 0
			style = _memo_styles[memo_index]
			font_color = CELL_WHITE_FONT
		GameManager.CellState.WHITE:
			style = _style_white
			font_color = CELL_WHITE_FONT
		_:
			style = _style_empty
			font_color = _colors.text_primary
	if puzzle.clues_shown[y][x]:
		match _clue_status(x, y):
			ClueStatus.CONTRADICTED:
				font_color = _colors.danger
			ClueStatus.FULLY_USED:
				font_color = _colors.clue_fully_used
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
	# "hover_pressed"를 빼먹으면, 이미 선택된(pressed) 토글 버튼에 마우스를 올렸을 때
	# 엔진 기본 테마의 회색 배경이 원 주위로 비쳐 보인다(메모 스와치에서 "아직 배경에
	# 색이 있다"고 보였던 원인) — 모든 상태를 다 덮어써야 한다.
	for theme_key in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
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

# 이미 매 수마다 자동으로 정답 여부를 확인하므로(GameManager.set_cell_state),
# 이 버튼은 몇 칸이 정답과 일치하는지 개수만 알려준다 — 어느 칸이 틀렸는지는
# 안 알려주므로 힌트가 아니라 진행 상황 확인용.
func _on_check_pressed() -> void:
	var puzzle := GameManager.current_puzzle
	if puzzle == null or _finished:
		return
	var correct := 0
	var total := puzzle.size * puzzle.size
	for y in puzzle.size:
		for x in puzzle.size:
			if puzzle.is_cell_correct(x, y):
				correct += 1
	_show_toast("%d / %d칸 일치 — 계속 풀어보세요" % [correct, total])

func _show_toast(text: String) -> void:
	var toast := PanelContainer.new()
	toast.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_inverse, 999))
	toast.anchor_left = 0.5
	toast.anchor_right = 0.5
	toast.anchor_top = 1.0
	toast.anchor_bottom = 1.0
	toast.offset_top = -160
	toast.offset_bottom = -110
	toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 16)
	for side in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 10)
	toast.add_child(margin)
	margin.add_child(UIKit.styled_label(text, _colors.text_oninverse, 12))
	add_child(toast)
	await get_tree().create_timer(TOAST_SECONDS).timeout
	if is_instance_valid(toast):
		toast.queue_free()

func _set_tool(tool_mode: ToolMode, memo_color: int) -> void:
	current_tool = tool_mode
	if tool_mode == ToolMode.MEMO and memo_color >= 0:
		current_memo_color = memo_color

	_fill_button.button_pressed = tool_mode == ToolMode.FILL
	_clear_button.button_pressed = tool_mode == ToolMode.CLEAR
	_memo_tool_button.button_pressed = tool_mode == ToolMode.MEMO
	_style_tool_button(_fill_button, tool_mode == ToolMode.FILL)
	_style_tool_button(_clear_button, tool_mode == ToolMode.CLEAR)
	_style_tool_button(_memo_tool_button, tool_mode == ToolMode.MEMO)

	_animate_memo_row(tool_mode == ToolMode.MEMO)
	for i in _memo_buttons.size():
		_memo_buttons[i].button_pressed = tool_mode == ToolMode.MEMO and i == current_memo_color

# 인스턴스 토글이 아니라, 박스가 아래에서 위로 떠오르며 나타나고(핀 위치를
# 박스 바닥에 둔 채 scale.y를 0→1로) 다시 아래로 꺼지듯 사라지는 애니메이션.
# 다른 영역(주변 마진)은 항상 투명이라 이 박스만 오르내리는 것처럼 보인다.
func _animate_memo_row(show: bool) -> void:
	if not show and not _memo_row.visible:
		return
	if show:
		_memo_row.visible = true
		_memo_row.modulate.a = 0.0
		_memo_row.scale = Vector2(1.0, 0.0)
		call_deferred("_start_memo_row_tween", true)
	else:
		_start_memo_row_tween(false)

func _start_memo_row_tween(show: bool) -> void:
	_memo_row.pivot_offset = Vector2(_memo_row.size.x / 2.0, _memo_row.size.y)
	var tween := create_tween()
	tween.set_parallel(true)
	if show:
		tween.tween_property(_memo_row, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_property(_memo_row, "scale:y", 1.0, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		tween.tween_property(_memo_row, "modulate:a", 0.0, 0.16)
		tween.tween_property(_memo_row, "scale:y", 0.0, 0.16)
		tween.chain().tween_callback(func() -> void: _memo_row.visible = false)

func _update_top_bar() -> void:
	var puzzle := GameManager.current_puzzle
	var mode_text := "도전" if GameManager.current_mode == GameManager.GameMode.CHALLENGE else "일반"
	var difficulty_text: String = DIFFICULTY_LABELS.get(GameManager.current_difficulty, "?")
	_difficulty_label.text = "%s %dx%d (%s)" % [difficulty_text, puzzle.size, puzzle.size, mode_text]
	for i in _mistake_dots.size():
		var used := i < GameManager.mistake_count
		var color: Color = _colors.danger if used else _colors.grid_line
		_mistake_dots[i].add_theme_stylebox_override("panel", UIKit.panel_style(color, 999))
	_undo_button.disabled = not GameManager.can_undo()
	_update_time_label()

func _update_time_label() -> void:
	var total_seconds := int(GameManager.elapsed_seconds)
	_time_label.text = "%02d:%02d" % [total_seconds / 60, total_seconds % 60]

func _on_mistake_made(mistake_count: int, x: int, y: int) -> void:
	_update_top_bar()
	_flash_wrong_cell(x, y)
	_show_toast("틀렸어요! (%d/%d)" % [mistake_count, GameManager.mistake_limit])

func _flash_wrong_cell(x: int, y: int) -> void:
	var button: Button = cell_buttons[y][x]
	_apply_cell_look(button, _style_wrong, _colors.text_oninverse)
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
	if GameManager.is_daily_puzzle:
		# "지금 날짜"가 아니라 이 판이 속한 데일리 날짜로 제출한다 — UTC 자정을
		# 걸쳐서 푼 경우 지금 날짜는 이미 다음 날이라 토큰과 안 맞는다.
		LeaderboardClient.submit_score(GameManager.daily_date, GameManager.elapsed_seconds, GameManager.mistake_count)
		ShopClient.claim_reward("daily_challenge", GameManager.current_difficulty)
	elif GameManager.current_mode == GameManager.GameMode.NORMAL:
		ShopClient.claim_reward("normal_mode", GameManager.current_difficulty)
	SaveManager.clear_saved_game()
	get_tree().change_scene_to_file(PUZZLE_COMPLETE_SCENE)

func _on_game_over(_mistake_count: int) -> void:
	_finished = true
	set_process(false)
	SaveManager.clear_saved_game()
	get_tree().change_scene_to_file(GAME_OVER_SCENE)
