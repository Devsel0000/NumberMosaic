extends Control

# 데일리 탭(2026-10-05, 예전 "순위" 탭 자리). 오늘의 데일리 카드 + 이번 달 달력 +
# 연속 기록 + 월간 보너스(이번 달 데일리 7/14/21/28회).
#
# 기록의 기준은 서버다(backend/shop의 GET /daily-progress — 데일리 보상을 받은 날 =
# 데일리를 깬 날). 못 받아오면 숫자를 0이 아니라 —로 보여준다(CLAUDE.md).
# 날짜는 데일리 퍼즐 날짜(UTC)라 한국에선 오전 9시에 하루가 바뀐다.
#
# ⚠️ 뼈대(_build_shell)는 한 번만 만들고 응답이 오면 _content_slot의 자식만 바꾼다
# (통째로 다시 그리면 스크롤이 위로 튄다 — CLAUDE.md "UI 작성 방식").

const MAIN_SCENE := "res://scenes/Main.tscn"
const GAME_SCENE := "res://scenes/Game.tscn"
const CUSTOMIZE_SCENE := "res://scenes/Customize.tscn"
const SHOP_SCENE := "res://scenes/Shop.tscn"
const SETTINGS_SCENE := "res://scenes/Settings.tscn"

# 표시용 사본. 실제 지급액은 backend/shop/src/index.js의 MONTHLY_MILESTONE_PIX가 정한다 —
# 양쪽을 같이 고칠 것(tools/backend_check/price_parity_test.mjs가 검사한다).
const MONTHLY_MILESTONE_PIX := {
	7: 50,
	14: 50,
	21: 100,
	28: 200,
}
const WEEKDAY_LABELS := ["일", "월", "화", "수", "목", "금", "토"]

var _colors: Dictionary
var _toast_layer: CanvasLayer
var _content_slot: VBoxContainer
var _daily_loading := false
# 서버 응답. 비어 있으면 아직 모르거나 못 받아온 것.
var _progress: Dictionary = {}
var _progress_failed := false
var _today := Time.get_date_dict_from_system(true)
# 달력은 이번 달과 지난달만 넘겨 본다 — 서버가 지난달까지만 보관한다(2026-10-05 소유자 결정).
var _viewing_last_month := false

func _ready() -> void:
	_toast_layer = CanvasLayer.new()
	add_child(_toast_layer)
	_colors = Palette.current()
	_build_shell()
	LeaderboardClient.daily_fetched.connect(_on_daily_fetched)
	LeaderboardClient.daily_fetch_failed.connect(_on_daily_fetch_failed)
	ShopClient.daily_progress_fetched.connect(_on_progress_fetched)
	_refresh_dynamic()
	ShopClient.fetch_daily_progress(_view_month_key())

# 보고 있는 달 {year, month}.
func _view_month() -> Dictionary:
	if not _viewing_last_month:
		return {"year": _today.year, "month": _today.month}
	if _today.month == 1:
		return {"year": _today.year - 1, "month": 12}
	return {"year": _today.year, "month": _today.month - 1}

func _view_month_key() -> String:
	var m := _view_month()
	return "%04d%02d" % [m.year, m.month]

func _month_word() -> String:
	return "지난달" if _viewing_last_month else "이번 달"

func _build_shell() -> void:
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

	var top := MarginContainer.new()
	for side: String in ["margin_left", "margin_right"]:
		top.add_theme_constant_override(side, 20)
	UIKit.apply_safe_top_margin(top, self)
	top.add_theme_constant_override("margin_bottom", 8)
	root.add_child(top)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	top.add_child(row)
	var back_button := Button.new()
	back_button.text = "←"
	back_button.flat = true
	back_button.focus_mode = Control.FOCUS_NONE
	back_button.add_theme_color_override("font_color", _colors.text_primary)
	back_button.add_theme_color_override("font_hover_color", _colors.accent)
	back_button.add_theme_font_size_override("font_size", 20)
	UIKit.pin_default_font(back_button)
	back_button.pressed.connect(_on_back_pressed)
	row.add_child(back_button)
	row.add_child(UIKit.styled_label("데일리 퍼즐", _colors.text_primary, 20))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UIKit.hide_scrollbars(scroll)
	root.add_child(scroll)

	var margin := MarginContainer.new()
	for side: String in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)

	_content_slot = VBoxContainer.new()
	_content_slot.add_theme_constant_override("separation", 16)
	margin.add_child(_content_slot)

	root.add_child(UIKit.build_bottom_tab_bar(_colors, "daily", _on_customize_pressed, _on_shop_pressed, _on_back_pressed, Callable(), _on_settings_pressed))

func _refresh_dynamic() -> void:
	UIKit.clear_children(_content_slot)
	_content_slot.add_child(UIKit.build_daily_card(_colors, _daily_loading, _on_challenge_pressed))
	_content_slot.add_child(_build_summary_row())
	_content_slot.add_child(_build_calendar())
	_content_slot.add_child(_build_milestones())
	var note := UIKit.styled_label(
		"데일리 퍼즐을 깬 날이 표시돼요. 날짜는 데일리 퍼즐 기준이라 한국 시간 오전 9시에 바뀌어요. 기록은 지난달까지만 보관해요.",
		_colors.text_secondary, 11)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content_slot.add_child(note)

func _known() -> bool:
	return not _progress.is_empty()

func _build_summary_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var streak := "%d일" % int(_progress.get("streak", 0)) if _known() else "—"
	var count := "%d회" % int(_progress.get("count", 0)) if _known() else "—"
	# "연속 데일리" — 프로필의 "연속 클리어"(아무 판이나, 기기 날짜)와 다른 값이라 이름을 구분한다.
	row.add_child(_stat_tile(streak, "연속 데일리"))
	row.add_child(_stat_tile(count, "%s 데일리" % _month_word()))
	return row

func _stat_tile(value: String, caption: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 16, _colors.grid_line, 1))
	var margin := MarginContainer.new()
	for side: String in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 12)
	panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	margin.add_child(vbox)
	var value_label := UIKit.styled_label(value, _colors.text_primary, 20)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(value_label)
	var caption_label := UIKit.styled_label(caption, _colors.text_secondary, 11)
	caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(caption_label)
	return panel

func _build_calendar() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 20, _colors.grid_line, 1))
	var margin := MarginContainer.new()
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 14)
	panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var view := _view_month()
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	header.add_child(_month_nav_button("◀", not _viewing_last_month, true))
	var title := UIKit.styled_label("%d년 %d월" % [view.year, view.month], _colors.text_primary, 15)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(title)
	header.add_child(_month_nav_button("▶", _viewing_last_month, false))
	vbox.add_child(header)
	if _progress_failed:
		vbox.add_child(UIKit.styled_label("기록을 불러오지 못했어요", _colors.text_secondary, 11))

	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	vbox.add_child(grid)
	for label: String in WEEKDAY_LABELS:
		var head := UIKit.styled_label(label, _colors.text_secondary, 11)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(head)

	var played := {}
	for d: Variant in _progress.get("days", []):
		played[String(d)] = true
	var first_unix := Time.get_unix_time_from_datetime_dict({"year": view.year, "month": view.month, "day": 1})
	var first_weekday: int = Time.get_date_dict_from_unix_time(first_unix).weekday
	for _i in first_weekday:
		grid.add_child(Control.new())
	for day in range(1, _days_in_month(first_unix) + 1):
		var key := "%04d%02d%02d" % [view.year, view.month, day]
		grid.add_child(_day_cell(day, played.has(key), not _viewing_last_month and day == _today.day))
	return panel

# 갈 수 없는 쪽(이번 달에서 ▶, 지난달에서 ◀)은 숨기지 않고 비활성으로 둔다 — 제목이 옆으로 흔들리지 않게.
func _month_nav_button(text: String, enabled: bool, to_last_month: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(UIKit.MIN_TOUCH, UIKit.MIN_TOUCH)
	button.focus_mode = Control.FOCUS_NONE
	button.disabled = not enabled
	UIKit.apply_flat_button(button, Color(0, 0, 0, 0), _colors.text_primary if enabled else _colors.grid_line, 999)
	UIKit.pin_default_font(button)
	button.pressed.connect(_on_month_nav_pressed.bind(to_last_month))
	return button

func _on_month_nav_pressed(to_last_month: bool) -> void:
	if to_last_month == _viewing_last_month:
		return
	_viewing_last_month = to_last_month
	_progress = {}
	_progress_failed = false
	_refresh_dynamic()
	ShopClient.fetch_daily_progress(_view_month_key())

static func _days_in_month(first_unix: int) -> int:
	var month: int = Time.get_date_dict_from_unix_time(first_unix).month
	var n := 28
	while Time.get_date_dict_from_unix_time(first_unix + n * 86400).month == month:
		n += 1
	return n

# 깬 날은 진한 원(bg_inverse 위 text_oninverse — 대비가 충분하다. accent 위 흰 글자는
# 4.5:1에 못 미쳐서 쓰지 않았다), 오늘은 강조색 테두리.
func _day_cell(day: int, played: bool, is_today: bool) -> PanelContainer:
	var cell := PanelContainer.new()
	cell.custom_minimum_size = Vector2(0, 38)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg: Color = _colors.bg_inverse if played else Color(0, 0, 0, 0)
	cell.add_theme_stylebox_override("panel", UIKit.panel_style(bg, 999, _colors.accent if is_today else Color(0, 0, 0, 0), 2 if is_today else 0))
	var label := UIKit.styled_label(str(day), _colors.text_oninverse if played else _colors.text_primary, 13)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cell.add_child(label)
	return cell

func _build_milestones() -> VBoxContainer:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	vbox.add_child(UIKit.styled_label("%s 출석 보너스" % _month_word(), _colors.text_primary, 15))
	var count := int(_progress.get("count", 0))
	var claimed: Array = _progress.get("claimed", [])
	for threshold: int in MONTHLY_MILESTONE_PIX:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 14, _colors.grid_line, 1))
		var margin := MarginContainer.new()
		for side: String in ["margin_left", "margin_right"]:
			margin.add_theme_constant_override(side, 14)
		for side: String in ["margin_top", "margin_bottom"]:
			margin.add_theme_constant_override(side, 10)
		panel.add_child(margin)
		margin.add_child(row)
		var name_label := UIKit.styled_label("%d회 플레이" % threshold, _colors.text_primary, 13)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		row.add_child(UIKit.styled_label("픽 +%d" % MONTHLY_MILESTONE_PIX[threshold], _colors.text_primary, 13))
		var status: String
		if not _known():
			status = "—"
		elif claimed.has(threshold) or claimed.has(float(threshold)):
			status = "✓ 받음"
		else:
			status = ("%d회 부족" if _viewing_last_month else "%d회 남음") % maxi(threshold - count, 0)
		var status_label := UIKit.styled_label(status, _colors.text_secondary, 12)
		status_label.custom_minimum_size = Vector2(64, 0)
		status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UIKit.pin_default_font(status_label)
		row.add_child(status_label)
		vbox.add_child(panel)
	return vbox

func _on_progress_fetched(progress: Dictionary) -> void:
	# 달을 빠르게 넘기면 이전 달 응답이 늦게 올 수 있다 — 지금 보는 달 것이 아니면 버린다.
	if not progress.is_empty() and String(progress.get("month", "")) != _view_month_key():
		return
	_progress = progress
	_progress_failed = progress.is_empty()
	_refresh_dynamic()

# 홈 카드와 같은 흐름 — 서버 시드로만 시작한다(main.gd _on_daily_puzzle_pressed 참고).
func _on_challenge_pressed() -> void:
	if _daily_loading:
		return
	_daily_loading = true
	_refresh_dynamic()
	LeaderboardClient.fetch_daily()

func _on_daily_fetched(info: Dictionary) -> void:
	_daily_loading = false
	GameManager.begin_daily_puzzle(info)
	AdManager.add_ad_count_for_difficulty(info["difficulty"])
	get_tree().change_scene_to_file(GAME_SCENE)

func _on_daily_fetch_failed() -> void:
	_daily_loading = false
	_refresh_dynamic()
	UIKit.show_toast(_toast_layer, _colors, "오늘의 데일리 퍼즐을 불러오지 못했어요. 네트워크 상태를 확인해주세요.", 2.4)

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)

func _on_customize_pressed() -> void:
	get_tree().change_scene_to_file(CUSTOMIZE_SCENE)

func _on_shop_pressed() -> void:
	get_tree().change_scene_to_file(SHOP_SCENE)

func _on_settings_pressed() -> void:
	get_tree().change_scene_to_file(SETTINGS_SCENE)

# 안드로이드 하드웨어 뒤로가기(quit_on_go_back이 꺼져 있어 화면마다 받는다).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_back_pressed()
