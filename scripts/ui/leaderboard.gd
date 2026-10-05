extends Control

# 코드로 전체를 조립하는 화면. LeaderboardClient(backend/leaderboard/README.md)가 백엔드
# 미배포 상태면 아무 요청도 안 보내므로, 그 경우엔 "아직 순위가 없어요" 안내로 자연히
# 대체된다(고장난 것처럼 보이지 않게).
#
# 데일리 퍼즐은 요일로 난이도가 고정돼 있어서(GameManager.daily_difficulty_for_weekday
# — 전 세계가 같은 판을 풀어야 리더보드 비교가 의미 있음) 여기서 난이도를 따로
# 고를 필요가 없다. 대신 최근 7일 중 어느 날짜를 볼지 탭으로 고른다.
#
# ⚠️ 뼈대(_build_shell)는 한 번만 만든다. 날짜 탭을 누르거나 응답이 오면 탭 버튼
# 모양과 목록 자리(_content_slot)의 자식만 바꾼다. 예전엔 로딩 → 결과가 올 때마다
# 화면을 통째로 다시 그려서, 날짜 탭 줄의 가로 스크롤과 목록의 세로 스크롤이 매번
# 처음으로 튀었다. 통째로 다시 그리는 구조로 되돌리지 말 것.

const MAIN_SCENE := "res://scenes/Main.tscn"
const CUSTOMIZE_SCENE := "res://scenes/Customize.tscn"
const SHOP_SCENE := "res://scenes/Shop.tscn"
const SETTINGS_SCENE := "res://scenes/Settings.tscn"
const DAILY_SCENE := "res://scenes/Daily.tscn"
# 서버는 점수를 8일치 보관한다(backend/leaderboard의 SCORE_RETENTION_DAYS). 탭을
# 늘리면 오래된 날짜는 늘 비어 보이니 서버 쪽 보관 기간도 같이 늘릴 것.
const DATE_TAB_COUNT := 7

enum LoadState { LOADING, LOADED, FAILED, UNCONFIGURED }

var _colors: Dictionary
var _date_tabs: Array = []
var _selected_index: int = 0
var _state: LoadState = LoadState.UNCONFIGURED
var _result: Dictionary = {}
# 토스트 전용 레이어. 목록을 갈아끼워도 토스트가 휩쓸려 사라지지 않게 따로 둔다.
var _toast_layer: CanvasLayer

var _tab_buttons: Array[Button] = []
var _difficulty_label: Label
var _scroll: ScrollContainer
var _content_slot: MarginContainer

func _ready() -> void:
	_toast_layer = CanvasLayer.new()
	add_child(_toast_layer)
	_colors = Palette.current()
	_date_tabs = _build_date_tabs()
	_build_shell()
	LeaderboardClient.scores_fetched.connect(_on_scores_fetched)
	LeaderboardClient.fetch_failed.connect(_on_fetch_failed)
	LeaderboardClient.report_finished.connect(_on_report_finished)
	_update_tab_styles()
	_refresh_data()

# 오늘부터 6일 전까지, 날짜별로 그날의 고정 난이도까지 미리 계산해둔다
# (StatsManager._date_string()과 같은 방식으로 day_offset을 unix time에 적용).
func _build_date_tabs() -> Array:
	var tabs := []
	var today_unix := Time.get_unix_time_from_datetime_dict(Time.get_date_dict_from_system(true))
	for i in DATE_TAB_COUNT:
		var d := Time.get_date_dict_from_unix_time(today_unix - i * 86400)
		var date_str := "%04d%02d%02d" % [d.year, d.month, d.day]
		var difficulty := GameManager.daily_difficulty_for_weekday(d.weekday)
		var label: String
		if i == 0:
			label = "오늘"
		elif i == 1:
			label = "어제"
		else:
			label = "%d/%d" % [d.month, d.day]
		tabs.append({"date": date_str, "difficulty": difficulty, "label": label})
	return tabs

func _selected_tab() -> Dictionary:
	return _date_tabs[_selected_index]

func _refresh_data() -> void:
	if not LeaderboardClient.is_configured():
		_state = LoadState.UNCONFIGURED
		_refresh_content()
		return
	_state = LoadState.LOADING
	_refresh_content()
	var tab := _selected_tab()
	# 난이도는 서버가 날짜에서 유도하므로 날짜만 보낸다.
	LeaderboardClient.fetch_scores(tab["date"])

func _on_scores_fetched(result: Dictionary) -> void:
	var tab := _selected_tab()
	if result.get("difficulty", -1) != tab["difficulty"] or String(result.get("date", "")) != tab["date"]:
		return  # 탭을 빠르게 바꿔서 이전 요청 응답이 늦게 온 경우 — 지금 탭과 안 맞으면 버린다.
	_result = result
	_state = LoadState.LOADED
	_refresh_content()

func _on_fetch_failed() -> void:
	_state = LoadState.FAILED
	_refresh_content()

func _refresh_content() -> void:
	UIKit.clear_children(_content_slot)
	_content_slot.add_child(_build_content())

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

	root.add_child(_build_top_bar())
	root.add_child(_build_date_tab_bar())

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UIKit.hide_scrollbars(_scroll)
	root.add_child(_scroll)

	_content_slot = MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		_content_slot.add_theme_constant_override(side, 20)
	_content_slot.add_theme_constant_override("margin_bottom", 20)
	_content_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_content_slot)

	# 하단 탭바는 root의 마지막 자식. 위의 ScrollContainer가 SIZE_EXPAND_FILL이라
	# 남는 높이를 다 먹고, 탭바는 자기 높이만큼만 차지하며 바닥에 붙는다.
	# 리더보드는 2026-10-05부터 탭이 아니라 홈 🏆 버튼으로 들어오는 화면이라 켜진 탭이 없다.
	root.add_child(UIKit.build_bottom_tab_bar(_colors, "", _on_customize_pressed, _on_shop_pressed, _on_back_pressed, _on_daily_pressed, _on_settings_pressed))

func _build_top_bar() -> MarginContainer:
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 20)
	UIKit.apply_safe_top_margin(margin, self)
	margin.add_theme_constant_override("margin_bottom", 8)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	margin.add_child(row)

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

	row.add_child(UIKit.styled_label("리더보드", _colors.text_primary, 20))

	return margin

func _build_date_tab_bar() -> VBoxContainer:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 6)

	var outer_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		outer_margin.add_theme_constant_override(side, 20)
	block.add_child(outer_margin)

	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UIKit.hide_scrollbars(scroll)
	scroll.custom_minimum_size = Vector2(0, UIKit.MIN_TOUCH)
	outer_margin.add_child(scroll)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	scroll.add_child(row)

	_tab_buttons.clear()
	for i in _date_tabs.size():
		var tab: Dictionary = _date_tabs[i]
		var button := Button.new()
		button.text = tab["label"]
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(52, UIKit.MIN_TOUCH)
		button.pressed.connect(_on_date_tab_selected.bind(i))
		row.add_child(button)
		_tab_buttons.append(button)

	var subtitle_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		subtitle_margin.add_theme_constant_override(side, 20)
	subtitle_margin.add_theme_constant_override("margin_bottom", 10)
	block.add_child(subtitle_margin)

	_difficulty_label = UIKit.styled_label("", _colors.text_secondary, 11)
	subtitle_margin.add_child(_difficulty_label)

	return block

# 선택된 탭만 강조색으로, 난이도 안내 줄도 선택된 날짜에 맞춘다.
func _update_tab_styles() -> void:
	for i in _tab_buttons.size():
		var active: bool = i == _selected_index
		var bg: Color = _colors.accent if active else _colors.bg_surface
		var font_color: Color = _colors.text_oninverse if active else _colors.text_secondary
		UIKit.apply_flat_button(_tab_buttons[i], bg, font_color, 999, Color(0, 0, 0, 0) if active else _colors.grid_line, 0 if active else 1)
	var difficulty_label: String = SettingsManager.difficulty_label(_selected_tab()["difficulty"])
	_difficulty_label.text = "이 날의 난이도: %s" % difficulty_label

func _build_content() -> Control:
	match _state:
		LoadState.LOADING:
			return _build_message("불러오는 중...", "")
		LoadState.FAILED:
			return _build_message("리더보드를 불러오지 못했어요", "네트워크 상태를 확인하고 다시 시도해주세요.")
		LoadState.UNCONFIGURED:
			return _build_message("아직 순위가 없어요", "리더보드 서버가 준비되면 여기서 전 세계 기록을 볼 수 있어요.")
		_:
			var entries: Array = _result.get("entries", [])
			if entries.is_empty():
				return _build_message("아직 기록이 없어요", "오늘의 데일리 퍼즐에 도전해서 첫 기록을 남겨보세요!")
			return _build_entry_list(entries)

func _build_message(title_text: String, desc_text: String) -> CenterContainer:
	var center := CenterContainer.new()
	center.custom_minimum_size = Vector2(0, 320)
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 8)
	center.add_child(vbox)

	var title := UIKit.styled_label(title_text, _colors.text_primary, 15)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	if desc_text != "":
		var desc := UIKit.styled_label(desc_text, _colors.text_secondary, 12)
		desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size = Vector2(240, 0)
		vbox.add_child(desc)

	return center

func _build_entry_list(entries: Array) -> VBoxContainer:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)

	# 서버는 다른 사람의 uid를 보내지 않는다(entry_id와 is_me만). 내 기록인지도 서버가 판단한다.
	var me_in_top := false
	for entry in entries:
		var is_me: bool = bool(entry.get("is_me", false))
		if is_me:
			me_in_top = true
		vbox.add_child(_build_entry_row(entry, is_me))

	var me: Variant = _result.get("me")
	if me != null and not me_in_top:
		vbox.add_child(_build_divider())
		vbox.add_child(_build_entry_row({
			"rank": me.get("rank", 0),
			"nickname": SettingsManager.nickname,
			"elapsed_seconds": me.get("elapsed_seconds", 0.0),
			"mistake_count": me.get("mistake_count", 0),
		}, true))

	return vbox

# 상위 목록과 "내 기록" 사이의 구분. 예전엔 이름만 divider고 실제로는 4px짜리
# 투명 여백이라, 순위가 #5에서 #127로 갑자기 튀는 게 그냥 다음 줄처럼 보였다.
# 실선과 라벨을 넣어 "여기서부터는 따로"라는 걸 눈으로 알 수 있게 한다.
func _build_divider() -> Control:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.add_child(UIKit.spacer(6))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vbox.add_child(row)

	var left := ColorRect.new()
	left.color = _colors.grid_line
	left.custom_minimum_size = Vector2(0, 1)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(left)

	var caption := UIKit.styled_label("내 기록", _colors.text_secondary, 10)
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(caption)

	var right := ColorRect.new()
	right.color = _colors.grid_line
	right.custom_minimum_size = Vector2(0, 1)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(right)

	return vbox

func _build_entry_row(entry: Dictionary, is_me: bool) -> PanelContainer:
	var panel := PanelContainer.new()
	var bg: Color = _colors.accent if is_me else _colors.bg_surface
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(Color(bg.r, bg.g, bg.b, 0.16 if is_me else 1.0), 16))

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 14)
	for side in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 10)
	panel.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	margin.add_child(row)

	var rank_color: Color = _colors.accent if is_me else _colors.text_secondary
	var rank_label := UIKit.styled_label("#%d" % int(entry.get("rank", 0)), rank_color, 13)
	rank_label.custom_minimum_size = Vector2(36, 0)
	row.add_child(rank_label)

	var name_color: Color = _colors.accent if is_me else _colors.text_primary
	var nickname_text: String = entry.get("nickname", "")
	var name_label := UIKit.styled_label(nickname_text, name_color, 14)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	row.add_child(name_label)

	var mistake_count := int(entry.get("mistake_count", 0))
	if mistake_count > 0:
		row.add_child(UIKit.styled_label("실수 %d" % mistake_count, _colors.text_secondary, 11))

	row.add_child(UIKit.styled_label(UIKit.format_seconds(float(entry.get("elapsed_seconds", 0.0))), name_color, 14))

	# 내 기록엔 신고 버튼이 필요 없다. 자동 필터/조치는 없고 사람이 직접 확인하는
	# 신고 큐에 쌓이기만 한다(backend/leaderboard/README.md 참고).
	if not is_me:
		var report_button := Button.new()
		report_button.text = "신고"
		report_button.flat = true
		report_button.focus_mode = Control.FOCUS_NONE
		report_button.add_theme_color_override("font_color", _colors.text_secondary)
		report_button.add_theme_color_override("font_hover_color", _colors.danger)
		report_button.add_theme_font_size_override("font_size", 11)
		# 크기를 안 주면 글자(11px)에 딱 붙어 손끝으로 누르기 어렵다.
		report_button.custom_minimum_size = Vector2(UIKit.MIN_TOUCH, UIKit.MIN_TOUCH)
		report_button.pressed.connect(_on_report_pressed.bind(String(entry.get("entry_id", ""))))
		row.add_child(report_button)

	return panel

func _on_date_tab_selected(index: int) -> void:
	# 다른 날짜로 넘어갈 때만 목록을 맨 위로 올린다(새 목록이라 이전 위치는 의미가 없다).
	# 같은 탭을 다시 누르면 새로고침만 하고 보고 있던 위치는 그대로 둔다.
	if index != _selected_index:
		_selected_index = index
		_scroll.scroll_vertical = 0
		_update_tab_styles()
	_refresh_data()

# 신고는 entry_id로 보낸다. 앱은 상대의 uid를 모르지만 서버가 원래 uid를 찾아 기록하므로
# 제재(닉네임 잠금)는 예전과 똑같이 uid 단위로 할 수 있다.
func _on_report_pressed(entry_id: String) -> void:
	if entry_id == "":
		return
	var tab := _selected_tab()
	LeaderboardClient.report_nickname(entry_id, tab["date"])

func _on_report_finished(success: bool) -> void:
	_show_toast("신고했어요. 확인 후 조치할게요." if success else "신고에 실패했어요. 다시 시도해주세요.")

func _show_toast(text: String) -> void:
	UIKit.show_toast(_toast_layer, _colors, text)

func _on_daily_pressed() -> void:
	get_tree().change_scene_to_file(DAILY_SCENE)

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)

func _on_customize_pressed() -> void:
	get_tree().change_scene_to_file(CUSTOMIZE_SCENE)

func _on_shop_pressed() -> void:
	get_tree().change_scene_to_file(SHOP_SCENE)

func _on_settings_pressed() -> void:
	get_tree().change_scene_to_file(SETTINGS_SCENE)

# 안드로이드 하드웨어 뒤로가기. project.godot의 quit_on_go_back을 껐기 때문에
# 화면마다 직접 받아야 한다(안 받으면 버튼이 먹통이 된다).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_back_pressed()
