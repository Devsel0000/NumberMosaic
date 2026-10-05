extends Control

# main.gd/settings.gd와 같은 방식(코드로 전체 조립)으로 새로 작성.
# docs/design/Game.dc.html 목업 기준 + 아래는 목업에 없어서 이번에 새로 추가한 것:
#   - 격자 확대/축소: 두 손가락 핀치(모바일) / Ctrl+휠·트랙패드 확대제스처(데스크톱,
#     여기서는 Godot 에디터로 직접 렌더링을 못 봐서 데스크톱에서도 테스트 가능하게).
#   - "한 칸 공개"/"틀린 곳 확인" 힌트 트레이는 목업처럼 미구현 placeholder로 둠.
#
# "완료확인" 버튼(목업엔 있었음)은 제거했다: 이미 매 수마다 자동으로 정답 여부를
# 확인하므로(GameManager.set_cell_state) 새 정보를 주지 않았고, 메모만 해둔
# 칸까지 "안 채움"으로 세어서 메모를 많이 쓸수록 오히려 낮은 숫자가 나와
# 혼란스러웠다. 자리는 나중에 "한 칸 공개"/"틀린 곳 확인" 힌트가 실제로
# 구현되면 그쪽에 쓴다.

const GAME_OVER_SCENE := "res://scenes/GameOver.tscn"
const PUZZLE_COMPLETE_SCENE := "res://scenes/PuzzleComplete.tscn"
const MAIN_SCENE := "res://scenes/Main.tscn"
const SHOP_SCENE := "res://scenes/Shop.tscn"

# 하한이 22인 이유: 이보다 작으면 칸 안에 여백(CELL_TEXT_PADDING)과 읽을 수 있는
# 글자를 같이 넣을 수 없다. 22는 16x16이 자연스럽게 갖는 칸 크기이기도 해서,
# 20x20도 **16x16과 완전히 같은 규격**(칸 22 / 글자 8 / 여백 6)으로 그려진다.
#
# 그 결과 20x20은 격자 폭이 440으로 뷰포트(384)보다 넓다. **이건 의도된 것이다** —
# 칸을 더 줄여서 화면에 우겨넣는 대신, 처음 표시할 때 줌을 낮춰서 맞춘다
# (_fit_zoom_for 참고). 사용자가 핀치로 확대하면 조작 가능한 크기가 된다.
const CELL_MIN_SIZE := 22
const CELL_MAX_SIZE := 46
# 칸 안쪽 여백(논리px = dp). 클루 숫자가 칸 모서리에 닿지 않게 하는 고정 여백이다.
# 칸 크기는 격자 크기와 화면에 따라 변하지만 이 여백은 변하지 않는다 — 20x20처럼
# 칸이 가장 작을 때도 글자와 테두리 사이가 눈에 보이게 하려는 것.
const CELL_TEXT_PADDING := 5
# 글자 크기 상한/하한. 상한이 없으면 5x5에서 숫자가 칸을 가득 채워 우스꽝스럽고,
# 하한이 없으면 20x20에서 읽을 수 없게 된다(격자는 핀치 줌으로 확대할 수 있다).
const CELL_FONT_MIN := 8
const CELL_FONT_MAX := 24
# 격자에 세로로 내줄 뷰포트 비율. TopBar/힌트 트레이/툴바가 실제로 차지하는
# 고정 픽셀 높이는 예전 기준 해상도(540x960)에서 약 203px이고, 이 값은
# 화면 폭과 무관하다 — 즉 "그릴 수 있는 실제 최대 세로 공간"은 항상
# (뷰포트 높이 - 203)이고, 그 비율은 뷰포트가 960일 때 약 0.79다.
#
# 예전 값(0.42)은 이보다 한참 낮아서, 가로 폭(540 - 여백32 = 508)이 실제
# 병목인데도 세로 쪽이 먼저 칸 크기를 깎아버렸다 — 12x12에서 칸이 33px에
# 그치고, 20x20은 계산값이 CELL_MIN_SIZE(24)보다 작아져서 강제로 24로
# 올려치기까지 됐다(격자가 표시 영역보다 커져서 살짝 잘리는 원인).
#
# 0.6이면 세로 예산이 항상 폭 예산(508px)보다 넉넉해서 실질적으로 폭이 병목이
# 되고(칸이 실제로 커짐: 12x12 기준 33px → 42px, 약 +27%), 그러면서도 하드
# 리밋(0.79)까지 24%p 여유를 남겨 세로가 더 짧은 기기에서도 잘리지 않는다.
const GRID_HEIGHT_RATIO := 0.6
const WRONG_FLASH_SECONDS := 0.4
# 6개가 한 줄에 들어가야 해서 44(UIKit.MIN_TOUCH)까지는 못 키우지만,
# 34는 실제 폰에서 약 4.3mm라 너무 작았다. 6×42 + 간격 5×10 + 여백 36 = 338.
# 기준 해상도가 384로 내려간 뒤에도 338 < 384라 여전히 한 줄에 들어간다(여유 46px).
# 이 값을 키우거나 기준 폭을 더 낮추면 6개가 줄바꿈된다 — 둘 다 하지 말 것.
const MEMO_SWATCH_SIZE := 42
const TOAST_SECONDS := 1.6

const MIN_ZOOM := 0.6
const MAX_ZOOM := 2.2
const WHEEL_ZOOM_STEP := 0.1

# 채우기/비우기 칸은 테마와 무관하게 항상 "어두운 칸=밝은 글자" /
# "밝은 칸=어두운 글자" 조합을 유지해야 하므로(Palette.cell_filled/cell_white가
# 다크 테마에서도 각각 어둡게/밝게 고정돼 있음), 테마별 text_primary/oninverse를
# 쓰지 않고 고정값(Palette.CELL_FILLED_FONT/CELL_WHITE_FONT)을 쓴다 — customize.gd
# 미리보기도 같은 상수를 참조하므로 여기 지역 상수로 중복해서 들고 있지 않는다.

# 메모 색상은 튜토리얼 화면도 같이 쓰므로 Palette.MEMO_COLORS 하나로 둔다.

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
# _build_grid()가 계산한 격자 실폭. _capture_grid_home()이 맞춤 줌을 걸고 0으로 되돌린다.
var _pending_fit_width := 0.0
var _pinch_start_midpoint := Vector2.ZERO
var _pan_start_position := Vector2.ZERO
var _grid_home_position := Vector2.ZERO

# ---------- 힌트 ----------
# -1이면 아직 안 받아옴(잔액 표시/힌트 버튼 활성화 여부를 섣불리 정하지 않기 위함).
# 초기값은 ShopClient의 마지막 확인값. -1(모름)로 시작하면 화면을 넘길 때마다
# 잔액이 "—"로 깜빡였다가 응답이 와서 채워진다.
var _pix_balance: int = ShopClient.balance
var _hint_buttons: Dictionary = {}  # hint_id -> Button
# 힌트 트레이 안의 픽 잔액 칩 자리(데일리 퍼즐에서는 트레이 자체가 없어 null).
var _pix_chip_slot: HBoxContainer
# 지금 "이 힌트를 쓸 칸을 골라주세요" 상태인 힌트 id, 없으면 "".
var _pending_hint: String = ""
# 힌트 대상 칸을 고른 뒤 서버에 픽 차감을 확인받는 동안의 좌표. 이 동안은
# 격자 입력을 전부 막는다(중복 요청 방지 — 자세한 이유는 _on_cell_touched 참고).
var _hint_target := Vector2i(-1, -1)
# 로딩 오버레이의 점 깜빡임. 생성 실패 화면으로 바꿀 때 멈춰야 해서 들고 있는다.
var _loading_tween: Tween

func _ready() -> void:
	_colors = Palette.current()
	_apply_customization()
	_build_styles()

	# 오래 들여다보며 생각하는 화면이라 여기서만 화면을 켜둔다. 앱 전역 설정은
	# project.godot에서 꺼놨다(메뉴/상점에서까지 켜두면 배터리만 먹는다).
	DisplayServer.screen_set_keep_on(true)

	GameManager.puzzle_completed.connect(_on_puzzle_completed)
	GameManager.game_over.connect(_on_game_over)
	GameManager.mistake_made.connect(_on_mistake_made)
	get_viewport().size_changed.connect(_on_viewport_resized)

	# 힌트 버튼 활성화 여부에 쓸 잔액. 데일리 퍼즐은 힌트 자체를 안 보여주므로
	# (아래 _build_item_tray 참고) 정말로 필요한 건 일반 게임뿐이지만, 어차피
	# 가벼운 조회라 매번 받아둔다.
	ShopClient.balance_fetched.connect(_on_pix_balance_fetched)
	ShopClient.pix_spent.connect(_on_pix_spent)
	ShopClient.fetch_balance(SettingsManager.uid)

	# 타이머는 판이 준비된 뒤부터 돈다 — 생성을 기다리는 동안 시간이 흐르면
	# 리더보드 기록이 기기 성능에 따라 달라진다.
	set_process(false)
	if not await _ensure_puzzle_ready():
		return

	# 완료 보상 청구용 토큰을 미리 받아둔다 — 풀이가 끝날 때 요청하면 그만큼
	# 늦어지니 시작하자마자 캐시해둔다. 데일리 퍼즐 제출용 토큰은 이제 시드와
	# 함께 GET /daily에서 같이 받아온다(LeaderboardClient.fetch_daily 참고).
	if GameManager.is_daily_puzzle:
		ShopClient.request_reward_token("daily_challenge", GameManager.current_difficulty, GameManager.daily_date)
	elif GameManager.current_mode == GameManager.GameMode.NORMAL:
		ShopClient.request_reward_token("normal_mode", GameManager.current_difficulty)

	_build_ui()
	_build_grid()
	_update_top_bar()
	_set_tool(ToolMode.FILL, -1)
	set_process(true)

# 이 화면을 벗어나면 화면 켜두기를 반드시 되돌린다 — 씬을 바꿔 나가든
# 앱이 내려가든 여기를 지난다.
func _exit_tree() -> void:
	DisplayServer.screen_set_keep_on(false)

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
	# 논리만으로 풀리는 판을 끝내 못 만들었다(데일리는 시드를 바꿀 수 없어 재시도도
	# 안 한다 — GameManager._generate_in_thread). 빈 화면에 멈춰 두지 않고 사실대로
	# 알린 뒤 홈으로 돌려보낸다.
	if GameManager.current_puzzle == null:
		_show_generation_failure(overlay)
		return false
	_loading_tween.kill()
	overlay.queue_free()
	return true

func _show_generation_failure(overlay: Control) -> void:
	if _loading_tween != null:
		_loading_tween.kill()
	UIKit.clear_children(overlay)

	var center := CenterContainer.new()
	center.anchor_right = 1.0
	center.anchor_bottom = 1.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 12)
	vbox.custom_minimum_size = Vector2(280, 0)
	center.add_child(vbox)

	var title := UIKit.styled_label("퍼즐을 만들지 못했어요", _colors.text_primary, 16)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var body := UIKit.styled_label("논리만으로 풀리는 판이 나오지 않았어요.\n홈으로 돌아가 다른 판을 시작해 주세요.", _colors.text_secondary, 13)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(body)

	var home_button := Button.new()
	home_button.text = "홈으로"
	home_button.custom_minimum_size = Vector2(0, 48)
	home_button.focus_mode = Control.FOCUS_NONE
	UIKit.apply_flat_button(home_button, _colors.accent, _colors.text_oninverse, 999)
	home_button.pressed.connect(func() -> void: get_tree().change_scene_to_file(MAIN_SCENE))
	vbox.add_child(home_button)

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

	_loading_tween = create_tween().set_loops()
	_loading_tween.tween_property(dots, "modulate:a", 0.25, 0.55).set_trans(Tween.TRANS_SINE)
	_loading_tween.tween_property(dots, "modulate:a", 1.0, 0.55).set_trans(Tween.TRANS_SINE)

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
	# 미확정 칸 색도 배경 프리셋을 따라간다. 안 그러면 어두운 배경 프리셋에서
	# text_primary만 밝아지고 칸은 크림색(#EAE3D3)으로 남아서, 미확정 칸의 클루
	# 숫자가 대비 1.16으로 사실상 안 보였다(CustomizePresets 주석 참고).
	_colors.cell_default = Color(bg_preset["cell_default"])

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
	for color in Palette.MEMO_COLORS:
		_memo_styles.append(_make_cell_style(color))

func _make_cell_style(bg_color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg_color
	style.set_corner_radius_all(4)
	style.set_border_width_all(1)
	style.border_color = _colors.grid_line
	# content_margin을 명시하지 않으면 -1(자동)이라, 테두리 두께와 모서리 반경에서
	# 값을 유도한다. 그 값이 버튼의 최소 크기에 더해져 칸이 custom_minimum_size보다
	# 커지고(정사각형이 깨짐), 좌우가 미세하게 어긋나면 글자도 중앙에서 밀린다.
	# 칸은 글자를 정확히 가운데 두는 게 전부라 네 방향 모두 0으로 고정한다.
	style.content_margin_left = 0
	style.content_margin_right = 0
	style.content_margin_top = 0
	style.content_margin_bottom = 0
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

	# 배경 프리셋에 텍스처(나무/물/메탈)가 있으면 사진을, 없으면 평면 색을 깐다.
	add_child(UIKit.build_background(
		_colors, CustomizePresets.find(CustomizePresets.BACKGROUNDS, SettingsManager.board_background_id)
	))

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
	UIKit.apply_safe_top_margin(margin, self)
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
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)

	_hint_buttons.clear()
	# 데일리 퍼즐은 힌트를 아예 안 보여준다 — 정답을 픽(실질적으로 결제와
	# 이어지는 재화)으로 사는 게 가능해지면 "다들 처음 보는 판을 처음부터
	# 스스로 푼다"는 데일리 리더보드의 전제(dcee7c1의 재도전 정책과 같은 이유)
	# 가 깨진다. 일반 게임에서는 얼마든지 써도 아무 것도 걸려 있지 않다.
	if GameManager.is_daily_puzzle:
		row.add_child(_build_hint_disabled_notice("데일리 퍼즐에서는\n힌트를 쓸 수 없어요"))
	else:
		# 힌트 가격 바로 옆에 지금 가진 픽을 같이 보여준다 — 살 수 있는지
		# 없는지를 다른 화면까지 가서 확인할 필요가 없게. 잔액이 바뀌면
		# _refresh_hint_buttons()가 이 자리도 같이 갈아끼운다.
		_pix_chip_slot = HBoxContainer.new()
		_pix_chip_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(_pix_chip_slot)
		_refresh_pix_chip()

		for hint in CustomizePresets.HINTS:
			var button := _build_hint_button(hint)
			_hint_buttons[hint["id"]] = button
			row.add_child(button)

	return margin

func _refresh_pix_chip() -> void:
	if _pix_chip_slot == null:
		return
	UIKit.clear_children(_pix_chip_slot)
	# 이 화면에는 하단 탭바가 없어서, 힌트를 쓰다 픽이 떨어지면 상점으로 갈 길이
	# 없었다(홈 → 상점 탭으로 세 번 이동). 칩을 누르면 바로 상점으로 간다 —
	# 진행 상황은 매 수마다 자동저장되므로 나갔다 와도 그대로다.
	_pix_chip_slot.add_child(UIKit.build_pix_chip(_colors, _pix_balance, 12, _on_pix_chip_pressed))

func _build_hint_disabled_notice(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.disabled = true
	button.custom_minimum_size = Vector2(0, 44)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 11)
	button.add_theme_color_override("font_disabled_color", _colors.text_secondary)
	var style := UIKit.panel_style(_colors.bg_base, 14, _colors.grid_line, 1)
	for key in ["normal", "disabled"]:
		button.add_theme_stylebox_override(key, style)
	return button

# 힌트 버튼 하나. 평소엔 이름+가격을, 지금 이 힌트가 "칸을 골라주세요" 상태면
# 눌린 채로 강조해서 보여준다(같은 버튼을 다시 누르면 취소).
func _build_hint_button(hint: Dictionary) -> Button:
	var button := Button.new()
	button.toggle_mode = true
	button.custom_minimum_size = Vector2(0, 44)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = hint["desc"]
	button.pressed.connect(_on_hint_button_pressed.bind(hint["id"]))

	var inner_margin := MarginContainer.new()
	inner_margin.anchor_right = 1.0
	inner_margin.anchor_bottom = 1.0
	inner_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["margin_left", "margin_right"]:
		inner_margin.add_theme_constant_override(side, 6)
	button.add_child(inner_margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 2)
	inner_margin.add_child(vbox)

	var title_label := UIKit.styled_label(hint["name"], _colors.text_primary, 11)
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(title_label)
	var price_label := UIKit.styled_label("%d픽" % hint["price"], _colors.accent, 10)
	price_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(price_label)

	_style_hint_button(button, hint["id"])
	return button

func _style_hint_button(button: Button, hint_id: String) -> void:
	var active: bool = _pending_hint == hint_id
	# 잔액을 아직 못 받아왔으면(-1) 일단 누를 수 있게 둔다 — 서버가 최종 판정을
	# 하므로 여기서 막는 건 "쓸데없이 눌러서 실패 응답 받는 것"을 미리 막아주는
	# 정도의 배려일 뿐, 이게 없다고 잔액을 조작할 수 있는 건 아니다.
	var price: int = 0
	for hint in CustomizePresets.HINTS:
		if hint["id"] == hint_id:
			price = hint["price"]
			break
	var affordable: bool = _pix_balance < 0 or _pix_balance >= price
	button.button_pressed = active
	button.disabled = _hint_target != Vector2i(-1, -1) or (not affordable and not active)
	var bg: Color = _colors.accent if active else (_colors.bg_base if affordable else Color(_colors.bg_base, 0.5))
	var border: Color = _colors.accent if active else _colors.grid_line
	var style := UIKit.panel_style(bg, 14, border, 1 if not active else 2)
	for key in ["normal", "pressed", "hover", "hover_pressed", "disabled"]:
		button.add_theme_stylebox_override(key, style)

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
	for i in Palette.MEMO_COLORS.size():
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
	# 툴바는 버튼 4개가 한 줄에 들어가야 한다. clip_text가 없으면 최소 폭이
	# 글자 폭을 따라가서, 폭 넓은 폰트에서 줄이 화면보다 길어지고 오른쪽 버튼이
	# 화면 밖으로 나간다. EXPAND_FILL은 남는 공간을 나눌 뿐 넘치는 걸 막지 못한다.
	button.clip_text = true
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

# 칸 크기에서 클루 숫자의 글자 크기를 유도한다. 예전엔 이 계산이 아예 없어서
# 칸이 17px이든 46px이든 엔진 기본값(16)으로 그려졌고, 20x20에서는 글자가 칸을
# 가득 채워 테두리에 붙었다.
# 1.2로 나누는 건 글자 한 줄이 차지하는 높이가 대략 font_size의 1.2배(ascent +
# descent)이기 때문이다 — font_size를 그대로 쓰면 위아래가 여백을 먹는다.
func _compute_cell_font_size(cell_size: int) -> int:
	var inner := cell_size - CELL_TEXT_PADDING * 2
	return clampi(int(inner / 1.2), CELL_FONT_MIN, CELL_FONT_MAX)

func _build_grid() -> void:
	var puzzle := GameManager.current_puzzle
	UIKit.clear_children(grid_container)
	cell_buttons.clear()

	grid_container.columns = puzzle.size
	var cell_size := _compute_cell_size(puzzle.size)
	var cell_font_size := _compute_cell_font_size(cell_size)

	for y in puzzle.size:
		var row: Array = []
		for x in puzzle.size:
			var button := Button.new()
			button.custom_minimum_size = Vector2(cell_size, cell_size)
			# clip_text가 없으면 Button의 최소 크기가 **글자 폭을 따라간다.**
			# 사용자가 폭이 넓은 폰트를 고르면 칸이 custom_minimum_size보다 커지고,
			# 격자 전체가 화면 밖으로 밀려 잘린다. 칸은 정사각형이 기준이므로
			# 글자가 넘치면 글자를 자르는 게 맞다. **빼지 말 것.**
			button.clip_text = true
			button.add_theme_font_size_override("font_size", cell_font_size)
			# 정사각형 강제: 최소 크기만 주면 GridContainer가 남는 폭을 나눠 가지며
			# 늘어날 수 있다. SHRINK_CENTER로 두면 준 크기 그대로 그려진다.
			button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			# 숫자를 칸 정중앙에. 엔진 기본값에 기대지 않고 가로/세로 모두 명시한다
			# (기본 테마의 h_separation이 남아 있으면 글자가 살짝 왼쪽으로 쏠린다).
			# ⚠️ Button에는 vertical_alignment가 없다(Label에만 있다). 한 번 넣었다가
			# 실행 중 오류로 격자 생성 루프가 통째로 멈춰 **칸이 하나도 안 그려졌다.**
			# 세로 중앙은 Button이 알아서 하므로 가로만 명시하면 된다.
			button.alignment = HORIZONTAL_ALIGNMENT_CENTER
			button.add_theme_constant_override("h_separation", 0)
			button.focus_mode = Control.FOCUS_NONE
			button.pressed.connect(_on_cell_touched.bind(x, y))
			grid_container.add_child(button)
			row.append(button)
		cell_buttons.append(row)

	_zoom = 1.0
	grid_container.scale = Vector2.ONE
	grid_container.position = Vector2.ZERO
	# 실제 맞춤 줌은 한 프레임 뒤에 건다. 지금은 grid_container의 크기가 아직
	# 0이라 _apply_zoom()이 pivot을 잡을 수 없다.
	_pending_fit_width = float(cell_size * puzzle.size)
	_touch_points.clear()
	_pinch_start_distance = 0.0
	# CenterContainer가 새 grid_container 크기를 반영해 가운데로 배치하는 건
	# 이번 프레임 정렬(sort) 이후라, 그 위치를 한 프레임 뒤에 "원위치"로 저장해둔다.
	call_deferred("_capture_grid_home")

	_refresh_all_cells()

func _capture_grid_home() -> void:
	if _pending_fit_width > 0.0:
		_apply_zoom(_fit_zoom_for(_pending_fit_width))
		_pending_fit_width = 0.0
	_grid_home_position = grid_container.position

# 격자가 화면보다 넓으면(20x20) 처음부터 화면에 맞게 줄여서 보여준다.
# 칸을 더 작게 만드는 대신 줌으로 맞추는 이유: 칸 크기를 22로 유지해야 여백과
# 글자 규격이 다른 격자와 같아지고, 확대했을 때 실제로 누를 만한 크기가 된다.
# 1.0을 넘겨 확대하지는 않는다 — 작은 격자를 억지로 키우면 칸만 커 보인다.
func _fit_zoom_for(grid_pixel_width: float) -> float:
	var usable := get_viewport_rect().size.x - 32.0
	if grid_pixel_width <= usable:
		return 1.0
	return clampf(usable / grid_pixel_width, MIN_ZOOM, 1.0)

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
			font_color = Palette.CELL_FILLED_FONT
		GameManager.CellState.MARKED:
			var memo_index: int = puzzle.memo_colors[y][x]
			if memo_index < 0 or memo_index >= _memo_styles.size():
				memo_index = 0
			style = _memo_styles[memo_index]
			font_color = Palette.CELL_WHITE_FONT
		GameManager.CellState.WHITE:
			style = _style_white
			font_color = Palette.CELL_WHITE_FONT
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
	# 판이 끝났으면(완료/게임오버) 더 받지 않는다. 결과 화면으로 넘어가는
	# change_scene_to_file()은 프레임 끝으로 미뤄지므로, 그 사이에 들어온 탭이
	# 이미 끝난 판의 상태를 또 바꾸는 걸 막는다.
	if _finished:
		return
	# 힌트 대상 칸을 고르고 서버 확인을 기다리는 동안은 입력을 전부 막는다 —
	# 안 막으면 응답이 오기 전에 같은 칸(또는 다른 칸)을 또 눌러서 요청이
	# 겹칠 수 있다. 응답은 보통 1초 안에 오므로 체감상 크게 안 걸린다.
	if _hint_target != Vector2i(-1, -1):
		return
	if _pending_hint != "":
		_handle_hint_target(x, y)
		return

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

	SfxManager.play_tap()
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

# ---------- 힌트 ----------

func _on_hint_button_pressed(hint_id: String) -> void:
	if _hint_target != Vector2i(-1, -1):
		return
	if _pending_hint == hint_id:
		# 같은 버튼을 다시 누르면 취소.
		_pending_hint = ""
		_refresh_hint_buttons()
		return
	var hint: Dictionary = CustomizePresets.find(CustomizePresets.HINTS, hint_id)
	if _pix_balance >= 0 and _pix_balance < int(hint["price"]):
		_show_toast("픽이 부족해요 (%d픽 필요). 픽 잔액을 누르면 충전할 수 있어요." % int(hint["price"]))
		_refresh_hint_buttons()  # toggle_mode 버튼이라 눌린 채로 남는 걸 되돌림
		return
	_pending_hint = hint_id
	_refresh_hint_buttons()
	match hint_id:
		"hint_reveal_cell":
			_show_toast("정답을 확인할 칸을 선택하세요")
		"hint_reveal_clue":
			_show_toast("이웃을 채울 단서(숫자가 보이는 칸)를 선택하세요")
		"hint_add_clue":
			_show_toast("단서를 보여줄 칸(숫자가 없는 칸)을 선택하세요")

func _refresh_hint_buttons() -> void:
	_refresh_pix_chip()
	for hint_id in _hint_buttons:
		_style_hint_button(_hint_buttons[hint_id], hint_id)

# 힌트 타겟팅 모드에서 칸을 골랐을 때. 대상이 이 힌트에 맞지 않으면(이미
# 확정된 칸에 "한 칸 보기"를 쓰려는 등) 픽을 쓰지 않고 안내만 한다 — 서버에
# 물어보나 마나 뻔한 실패라 굳이 네트워크를 타지 않는다.
func _handle_hint_target(x: int, y: int) -> void:
	var puzzle := GameManager.current_puzzle
	var hint_id := _pending_hint

	match hint_id:
		"hint_reveal_cell":
			if _is_cell_resolved(x, y):
				_show_toast("이미 확정된 칸이에요")
				return
		"hint_reveal_clue":
			if not puzzle.clues_shown[y][x]:
				_show_toast("숫자가 보이는 단서 칸을 선택하세요")
				return
			# 이웃 9칸이 이미 전부 정답대로 확정돼 있으면 이 힌트는 보드를
			# 하나도 바꾸지 못한다 — 그대로 진행하면 픽만 빠지고 아무 일도
			# 일어나지 않는다("단서가 보이는가"만 확인하던 예전 동작).
			if not _clue_has_unresolved_neighbor(x, y):
				_show_toast("이 단서의 이웃은 이미 다 확정됐어요")
				return
		"hint_add_clue":
			if puzzle.clues_shown[y][x]:
				_show_toast("이미 보이는 단서예요")
				return
		_:
			return

	_pending_hint = ""
	_hint_target = Vector2i(x, y)
	_refresh_hint_buttons()
	ShopClient.spend_pix(hint_id)

# 이 칸이 "정답대로 확정된" 상태인가. 채우기/비우기로 명시적으로 확정했고 그게
# 정답과 맞아야 한다 — 기본(EMPTY)이나 메모(MARKED)는 아직 미확정으로 본다.
# 힌트 두 종("한 칸 보기"/"단서 하나 보기")이 같은 기준을 써야 해서 하나로 뺐다.
func _is_cell_resolved(x: int, y: int) -> bool:
	var puzzle := GameManager.current_puzzle
	var state: GameManager.CellState = puzzle.cell_states[y][x]
	if state != GameManager.CellState.FILLED and state != GameManager.CellState.WHITE:
		return false
	return puzzle.is_cell_correct(x, y)

# 이 단서의 3x3 이웃(자기 자신 포함) 중 아직 정답대로 확정되지 않은 칸이
# 하나라도 있는지 — 즉 "단서 하나 보기"가 실제로 바꿀 게 있는지.
func _clue_has_unresolved_neighbor(cx: int, cy: int) -> bool:
	var puzzle := GameManager.current_puzzle
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var nx := cx + dx
			var ny := cy + dy
			if nx < 0 or nx >= puzzle.size or ny < 0 or ny >= puzzle.size:
				continue
			if not _is_cell_resolved(nx, ny):
				return true
	return false

func _on_pix_balance_fetched(balance: int) -> void:
	_pix_balance = balance
	_refresh_hint_buttons()

func _on_pix_spent(success: bool, hint_reason: String, _already_spent: bool, balance: int, error_code: String) -> void:
	# 이 화면에서 보낸 요청이 아닐 수도 있으니(다른 화면이 동시에 픽을 쓸 일은
	# 지금 구조상 없지만 방어적으로) 대상 좌표가 없으면 무시한다.
	if _hint_target == Vector2i(-1, -1):
		return
	var target := _hint_target
	_hint_target = Vector2i(-1, -1)

	if not success:
		if error_code == "insufficient_balance":
			_show_toast("픽이 부족해요. 픽 잔액을 누르면 충전할 수 있어요.")
		else:
			_show_toast("힌트를 쓰지 못했어요. 잠시 후 다시 시도해주세요.")
		_refresh_hint_buttons()
		return

	_pix_balance = balance
	match hint_reason:
		"hint_reveal_cell":
			GameManager.hint_reveal_cell(target.x, target.y)
			_refresh_neighborhood(target.x, target.y)
		"hint_reveal_clue":
			GameManager.hint_reveal_clue(target.x, target.y)
			# 9칸(target의 3x3)이 한꺼번에 바뀌므로, target 하나의 3x3만
			# 새로고치면 그 바깥쪽(각 칸에서 한 칸씩 더 떨어진 클루)의 모순/
			# 완료 표시가 갱신 안 될 수 있다 — 바뀐 9칸 각각의 3x3을 전부 돈다.
			var puzzle := GameManager.current_puzzle
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var nx := target.x + dx
					var ny := target.y + dy
					if nx >= 0 and nx < puzzle.size and ny >= 0 and ny < puzzle.size:
						_refresh_neighborhood(nx, ny)
		"hint_add_clue":
			GameManager.hint_add_clue(target.x, target.y)
			_refresh_cell(target.x, target.y)

	_update_top_bar()
	_refresh_hint_buttons()
	if not _finished:
		SaveManager.save_current_game()

func _show_toast(text: String) -> void:
	UIKit.show_toast(self, _colors, text, TOAST_SECONDS, 160.0)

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
	var difficulty_text: String = SettingsManager.difficulty_label(GameManager.current_difficulty)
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
	SfxManager.play_mistake()
	_update_top_bar()
	_flash_wrong_cell(x, y)
	_show_toast("틀렸어요! (%d/%d)" % [mistake_count, GameManager.mistake_limit])

func _flash_wrong_cell(x: int, y: int) -> void:
	var button: Button = cell_buttons[y][x]
	_apply_cell_look(button, _style_wrong, _colors.text_oninverse)
	await get_tree().create_timer(WRONG_FLASH_SECONDS).timeout
	if is_instance_valid(button) and not _finished:
		_refresh_cell(x, y)

# 픽 충전하러 상점으로. 힌트 차감 응답을 기다리는 중이면 나가지 않는다
# (_on_back_pressed와 같은 이유 — 차감만 되고 결과를 못 받는다).
func _on_pix_chip_pressed() -> void:
	if _hint_target != Vector2i(-1, -1):
		return
	get_tree().change_scene_to_file(SHOP_SCENE)

func _on_back_pressed() -> void:
	# 힌트 픽 차감 확인을 기다리는 동안 나가면, 서버는 이미 차감했는데 그
	# 결과(칸 공개)를 반영할 화면이 사라져서 픽만 날아가 버린다. 응답은
	# 보통 1초 안에 오므로 잠깐만 막는다.
	if _hint_target != Vector2i(-1, -1):
		return
	# 진행 상황은 매 턴 자동저장되므로 확인 없이 바로 메인으로 나간다.
	get_tree().change_scene_to_file(MAIN_SCENE)

func _on_puzzle_completed(_elapsed_seconds: float) -> void:
	SfxManager.play_complete()
	_finished = true
	set_process(false)
	StatsManager.record_completion(GameManager.current_difficulty, GameManager.current_mode, GameManager.elapsed_seconds)
	if GameManager.is_daily_puzzle:
		# "지금 날짜"가 아니라 이 판이 속한 데일리 날짜로 제출한다 — UTC 자정을
		# 걸쳐서 푼 경우 지금 날짜는 이미 다음 날이라 토큰과 안 맞는다.
		LeaderboardClient.submit_score(GameManager.daily_date, GameManager.elapsed_seconds, GameManager.total_mistakes)
		ShopClient.claim_reward("daily_challenge", GameManager.current_difficulty, GameManager.daily_date)
	elif GameManager.current_mode == GameManager.GameMode.NORMAL:
		ShopClient.claim_reward("normal_mode", GameManager.current_difficulty)
	SaveManager.clear_saved_game()
	get_tree().change_scene_to_file(PUZZLE_COMPLETE_SCENE)

func _on_game_over(_mistake_count: int) -> void:
	_finished = true
	set_process(false)
	SaveManager.clear_saved_game()
	get_tree().change_scene_to_file(GAME_OVER_SCENE)

# 안드로이드 하드웨어 뒤로가기. project.godot의 quit_on_go_back을 껐기 때문에
# 화면마다 직접 받아야 한다(안 받으면 버튼이 먹통이 된다).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# 힌트 차감 응답을 기다리는 중이면 _on_back_pressed()가 알아서 무시한다.
		_on_back_pressed()
