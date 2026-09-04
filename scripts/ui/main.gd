extends Control

# 화면 전체를 코드로 조립한다 (game.gd가 이미 쓰던 "Button + StyleBoxFlat override"
# 패턴과 동일한 방식). docs/design/Main.dc.html 목업 기준, 단 격자 크기 표기는
# 목업의 예시값이 아니라 SettingsManager.PRESETS의 실제 값(8×8/12×12/16×16)을 씀.
#
# 목업의 상단 컨텐츠 영역은 overflow:hidden(스크롤 없음) + 가운데 flex spacer로
# "새 게임/이어하기"를 탭바 바로 위까지 밀어내는 구조라, 여기서도 ScrollContainer를
# 안 쓰고 SIZE_EXPAND_FILL 스페이서로 똑같이 구현한다.

const GAME_SCENE := "res://scenes/Game.tscn"
const SETTINGS_SCENE := "res://scenes/Settings.tscn"
const LEADERBOARD_SCENE := "res://scenes/Leaderboard.tscn"
const CUSTOMIZE_SCENE := "res://scenes/Customize.tscn"

# 데일리 퍼즐 "DAY n" 배지는 순전히 장식용 카운터다(백엔드/리더보드와 무관).
# 이 기준일 이후 경과 일수 + 1로 계산한다.
const DAILY_COUNTER_EPOCH := "2026-01-01T00:00:00"

const DIFFICULTY_INFO := {
	SettingsManager.Difficulty.EASY: {"label": "쉬움", "desc": "8×8 · 여유로운 클루"},
	SettingsManager.Difficulty.NORMAL: {"label": "보통", "desc": "12×12 · 표준"},
	SettingsManager.Difficulty.HARD: {"label": "어려움", "desc": "16×16 · 도전적"},
	SettingsManager.Difficulty.CUSTOM: {"label": "커스텀", "desc": "직접 설정"},
}

var _colors: Dictionary
var _new_game_expanded: bool = false
var _profile_open: bool = false
var _profile_editing: bool = false
var _nickname_draft: String = ""
# 데일리 시드를 서버에서 받아오는 중 — 버튼을 잠그고 표시를 바꾼다.
var _daily_loading: bool = false
# 화면을 통째로 다시 그려도 살아남아야 하는 토스트 전용 레이어.
var _toast_layer: CanvasLayer
# 픽 잔액. -1이면 아직 못 받아옴(칩에 숫자 대신 —가 나온다).
var _pix_balance: int = -1

func _ready() -> void:
	_toast_layer = CanvasLayer.new()
	add_child(_toast_layer)
	LeaderboardClient.daily_fetched.connect(_on_daily_fetched)
	LeaderboardClient.daily_fetch_failed.connect(_on_daily_fetch_failed)
	ShopClient.balance_fetched.connect(_on_balance_fetched)
	ShopClient.fetch_balance(SettingsManager.uid)
	_refresh()

func _refresh() -> void:
	UIKit.clear_children(self, _toast_layer)
	_colors = Palette.current()
	_build_ui()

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

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 20)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 16)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(margin)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 18)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(content)

	content.add_child(_build_header())
	content.add_child(_build_daily_card())
	content.add_child(UIKit.spacer())
	content.add_child(_build_bottom_actions())

	root.add_child(UIKit.build_bottom_tab_bar(_colors, "home", _on_customize_pressed, Callable(), _on_settings_pressed))

	# 프로필은 화면 이동이 아니라 목업처럼 모달로 뜬다 — 항상 최상단(다른 모든
	# 자식보다 나중에 add_child)에 있어야 탭바 위까지 덮을 수 있다.
	if _profile_open:
		add_child(_build_profile_modal())

func _build_header() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var title := UIKit.styled_label("데일리모자이크", _colors.text_primary, 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)

	row.add_child(UIKit.build_pix_chip(_colors, _pix_balance, 13))

	var leaderboard_button := Button.new()
	leaderboard_button.text = "리더보드"
	leaderboard_button.custom_minimum_size = Vector2(96, 36)
	leaderboard_button.focus_mode = Control.FOCUS_NONE
	UIKit.apply_flat_button(leaderboard_button, _colors.bg_surface, _colors.text_secondary, 999)
	leaderboard_button.pressed.connect(_on_leaderboard_pressed)
	row.add_child(leaderboard_button)

	row.add_child(_build_avatar_button(36, 14))

	return row

# 이미지 에셋이 없어서, 기본은 닉네임 첫 글자 + 꾸미기에서 고른 아바타 색을
# 원형으로 보여준다(이미지 업로드 대신 프리셋만 고르게 해서 서버 부담이 없다).
# 픽으로 아바타 아이콘(이모지)을 사서 골랐으면 그 이모지가 첫 글자 대신
# 나온다 — 둘을 겹쳐 보여주지 않고 하나만.
func _build_avatar_button(size: int, font_size: int) -> Button:
	var preset := CustomizePresets.find(CustomizePresets.AVATAR_COLORS, SettingsManager.avatar_color_id)
	var button := Button.new()
	button.text = _avatar_display()
	button.custom_minimum_size = Vector2(size, size)
	button.focus_mode = Control.FOCUS_NONE
	UIKit.apply_flat_button(button, Color(preset["color"]), Color(preset["font"]), 999)
	button.add_theme_font_size_override("font_size", font_size)
	if _has_avatar_icon():
		# 이모지는 커스텀 폰트(꾸미기)에 없는 경우가 많아 항상 엔진 기본 폰트로.
		UIKit.pin_default_font(button)
	button.pressed.connect(_on_profile_toggled)
	return button

# id 문자열만 보고 판단하지 않는다 — 손상된 세이브 등으로 존재하지 않는
# id가 들어있으면 CustomizePresets.find()가 "none"(빈 아이콘)으로 대신 돌려주는데,
# 그때 "none이 아니니까 아이콘이 있다"고 잘못 판단하면 빈 문자열이 그대로
# 아바타에 표시돼(닉네임 첫 글자도 아이콘도 아닌 완전히 빈 원) 버린다. 실제로
# 보여줄 이모지가 있는지로 판단해야 이런 경우에도 첫 글자로 안전하게 되돌아간다.
func _has_avatar_icon() -> bool:
	if SettingsManager.avatar_icon_id == "none":
		return false
	var preset := CustomizePresets.find(CustomizePresets.AVATAR_ICONS, SettingsManager.avatar_icon_id)
	return String(preset.get("icon", "")) != ""

func _avatar_display() -> String:
	if _has_avatar_icon():
		var icon_preset := CustomizePresets.find(CustomizePresets.AVATAR_ICONS, SettingsManager.avatar_icon_id)
		return String(icon_preset.get("icon", ""))
	return _avatar_initial()

func _avatar_initial() -> String:
	var name := SettingsManager.nickname.strip_edges()
	return name.substr(0, 1) if name != "" else "?"

func _build_daily_card() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_inverse, 22))

	var inner_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inner_margin.add_theme_constant_override(side, 20)
	panel.add_child(inner_margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	inner_margin.add_child(vbox)

	var header := HBoxContainer.new()
	var title := UIKit.styled_label("오늘의 데일리 퍼즐", _colors.text_oninverse, 17)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(UIKit.styled_label("DAY %d" % _daily_day_number(), _colors.text_oninverse, 11))
	vbox.add_child(header)

	# 목업은 이 자리에 "전 세계 N명 도전 중" 문구도 있지만, 리더보드 백엔드가
	# 없어서 실제 숫자가 아닌 걸 있는 것처럼 보이면 오해를 줄 수 있어 뺐다.
	var content_row := HBoxContainer.new()
	content_row.add_theme_constant_override("separation", 14)
	vbox.add_child(content_row)

	# 데일리 퍼즐의 실제 시드/난이도/격자는 서버가 정한다(GET /daily). 여기 표시값은
	# 요청 없이 미리 보여주기 위한 로컬 사본이고(서버와 같은 요일 규칙),
	# 실제로 시작할 때는 항상 서버 응답을 쓴다 — GameManager.begin_daily_puzzle 참고.
	var daily := GameManager.today_daily_preset()
	var daily_label: String = DIFFICULTY_INFO[daily["difficulty"]]["label"]
	var desc := "%d×%d(%s) · 실수 %d회 제한" % [daily["grid_size"], daily["grid_size"], daily_label, GameManager.mistake_limit]
	var desc_label := UIKit.styled_label(desc, _colors.text_oninverse, 13)
	desc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content_row.add_child(desc_label)

	var challenge_button := _build_pill_button(
		"불러오는 중" if _daily_loading else "도전하기", _colors.accent, _colors.text_oninverse
	)
	challenge_button.custom_minimum_size = Vector2(112, 46)
	challenge_button.disabled = _daily_loading
	challenge_button.pressed.connect(_on_daily_puzzle_pressed)
	content_row.add_child(challenge_button)

	return panel

# 탭바 바로 위 하단 액션 블록: "새 게임"을 누르면 그 위로 난이도 카드 그리드가
# 펼쳐지고(아코디언), 저장된 판이 있으면 "이어하기"가 그 아래 항상 보인다.
func _build_bottom_actions() -> VBoxContainer:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)

	if _new_game_expanded:
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 10)
		for difficulty in [SettingsManager.Difficulty.EASY, SettingsManager.Difficulty.NORMAL, SettingsManager.Difficulty.HARD, SettingsManager.Difficulty.CUSTOM]:
			grid.add_child(_build_difficulty_card(difficulty))
		vbox.add_child(grid)

	var chevron := "▾" if _new_game_expanded else "▸"
	var new_game_button := _build_pill_button("%s  새 게임" % chevron, _colors.accent, _colors.text_oninverse)
	# ▾▸ 글리프는 커스텀 폰트(꾸미기)에 없을 수 있어서, 이 버튼은 항상 엔진
	# 기본 폰트로 고정한다("새 게임" 텍스트도 같이 기본 폰트가 되지만, 안
	# 깨지는 쪽이 낫다).
	UIKit.pin_default_font(new_game_button)
	new_game_button.pressed.connect(_on_new_game_toggle_pressed)
	vbox.add_child(new_game_button)

	if SaveManager.has_saved_game():
		var continue_button := _build_pill_button("이어하기", _colors.bg_surface, _colors.text_primary, _colors.grid_line, 1)
		continue_button.pressed.connect(_on_continue_pressed)
		vbox.add_child(continue_button)

	return vbox

func _build_difficulty_card(difficulty: SettingsManager.Difficulty) -> Button:
	var info: Dictionary = DIFFICULTY_INFO[difficulty]
	var selected := difficulty == SettingsManager.difficulty
	var bg: Color = _colors.accent if selected else _colors.bg_surface
	var title_color: Color = _colors.text_oninverse if selected else _colors.text_primary
	var subtitle_color: Color = _colors.text_oninverse if selected else _colors.text_secondary
	var border_color: Color = Color(0, 0, 0, 0) if selected else _colors.grid_line
	var border_width := 0 if selected else 1
	var button := _build_card_button(info.label, info.desc, bg, title_color, subtitle_color, border_color, border_width)
	button.pressed.connect(_on_difficulty_card_pressed.bind(difficulty))
	return button

# 오버레이(Button)가 배경 클릭을 받아서 닫고, 그 위에 얹힌 카드(PanelContainer,
# 기본 mouse_filter=STOP)는 클릭이 오버레이까지 전달되지 않게 자연히 막아준다 —
# 목업의 stopPropagation()과 같은 효과를 별도 처리 없이 얻는다.
func _build_profile_modal() -> Button:
	var overlay := Button.new()
	overlay.focus_mode = Control.FOCUS_NONE
	overlay.anchor_right = 1.0
	overlay.anchor_bottom = 1.0
	UIKit.apply_flat_button(overlay, Color(0, 0, 0, 0.55), Color(0, 0, 0, 0), 0)
	overlay.pressed.connect(_on_profile_toggled)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 24))
	card.custom_minimum_size = Vector2(280, 0)
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 0.5
	card.anchor_bottom = 0.5
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	overlay.add_child(card)

	var inner_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inner_margin.add_theme_constant_override(side, 24)
	card.add_child(inner_margin)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 14)
	inner_margin.add_child(vbox)

	var avatar_preset := CustomizePresets.find(CustomizePresets.AVATAR_COLORS, SettingsManager.avatar_color_id)
	var avatar := PanelContainer.new()
	avatar.custom_minimum_size = Vector2(64, 64)
	avatar.add_theme_stylebox_override("panel", UIKit.panel_style(Color(avatar_preset["color"]), 999))
	var avatar_center := CenterContainer.new()
	avatar.add_child(avatar_center)
	var avatar_label := UIKit.styled_label(_avatar_display(), Color(avatar_preset["font"]), 26)
	if _has_avatar_icon():
		UIKit.pin_default_font(avatar_label)
	avatar_center.add_child(avatar_label)
	var avatar_wrap := CenterContainer.new()
	avatar_wrap.add_child(avatar)
	vbox.add_child(avatar_wrap)

	var avatar_hint := UIKit.styled_label("아바타 색·아이콘은 꾸미기에서 바꿀 수 있어요", _colors.text_secondary, 10)
	avatar_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(avatar_hint)

	if _profile_editing:
		vbox.add_child(_build_nickname_editor())
	else:
		var name_row := HBoxContainer.new()
		name_row.alignment = BoxContainer.ALIGNMENT_CENTER
		name_row.add_theme_constant_override("separation", 8)
		name_row.add_child(UIKit.styled_label(SettingsManager.nickname, _colors.text_primary, 17))
		var edit_button := Button.new()
		edit_button.text = "✎"
		edit_button.custom_minimum_size = Vector2(26, 26)
		edit_button.focus_mode = Control.FOCUS_NONE
		UIKit.apply_flat_button(edit_button, _colors.bg_base, _colors.text_secondary, 999)
		UIKit.pin_default_font(edit_button)
		edit_button.pressed.connect(_on_nickname_edit_pressed)
		name_row.add_child(edit_button)
		vbox.add_child(name_row)

	vbox.add_child(UIKit.styled_label("UID %s" % SettingsManager.uid, _colors.text_secondary, 12))

	var divider := ColorRect.new()
	divider.color = _colors.grid_line
	divider.custom_minimum_size = Vector2(0, 1)
	divider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(divider)

	var stats_row := HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 8)
	var best_seconds := StatsManager.get_best_overall_seconds()
	stats_row.add_child(_build_stat_tile("%d" % StatsManager.get_total_completions(), "총 클리어"))
	stats_row.add_child(_build_stat_tile("%d일" % StatsManager.current_streak, "연속 도전"))
	stats_row.add_child(_build_stat_tile(_format_seconds(best_seconds) if best_seconds >= 0.0 else "-", "베스트 기록"))
	vbox.add_child(stats_row)

	var confirm_button := Button.new()
	confirm_button.text = "확인"
	confirm_button.custom_minimum_size = Vector2(0, 48)
	confirm_button.focus_mode = Control.FOCUS_NONE
	confirm_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.apply_flat_button(confirm_button, _colors.accent, _colors.text_oninverse, 999)
	confirm_button.pressed.connect(_on_profile_toggled)
	vbox.add_child(confirm_button)

	return overlay

func _build_nickname_editor() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var line_edit := LineEdit.new()
	line_edit.text = _nickname_draft
	line_edit.custom_minimum_size = Vector2(140, 0)
	line_edit.max_length = 12
	line_edit.text_submitted.connect(func(_text: String) -> void: _on_nickname_save_pressed(line_edit.text))
	line_edit.text_changed.connect(func(new_text: String) -> void: _nickname_draft = new_text)
	row.add_child(line_edit)

	var save_button := Button.new()
	save_button.text = "저장"
	# 예전엔 크기를 안 정해줘서 텍스트("저장" 두 글자)에 딱 붙을 만큼만 좁고
	# 낮게 나와서 옆의 LineEdit(140px)에 비해 유난히 작고 누르기 빡빡했다.
	save_button.custom_minimum_size = Vector2(64, 40)
	save_button.focus_mode = Control.FOCUS_NONE
	UIKit.apply_flat_button(save_button, _colors.accent, _colors.text_oninverse, 999)
	# .bind(line_edit.text)로 연결하면 "지금 이 순간의 텍스트"(= 편집 시작 시점의
	# 원래 닉네임)가 캡처돼서, 사용자가 뭘 입력하든 저장 버튼은 항상 옛 값을
	# 저장했다(엔터로 제출할 때만 정상 동작). 눌린 시점에 읽도록 람다로 감싼다.
	save_button.pressed.connect(func() -> void: _on_nickname_save_pressed(line_edit.text))
	row.add_child(save_button)

	return row

func _build_stat_tile(value: String, label_text: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_base, 14))

	var inner_margin := MarginContainer.new()
	for side in ["margin_top", "margin_bottom"]:
		inner_margin.add_theme_constant_override(side, 12)
	for side in ["margin_left", "margin_right"]:
		inner_margin.add_theme_constant_override(side, 4)
	panel.add_child(inner_margin)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 3)
	inner_margin.add_child(vbox)

	var value_label := UIKit.styled_label(value, _colors.text_primary, 16)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(value_label)
	var caption_label := UIKit.styled_label(label_text, _colors.text_secondary, 10)
	caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(caption_label)

	return panel

func _format_seconds(seconds: float) -> String:
	var total := int(seconds)
	return "%02d:%02d" % [total / 60, total % 60]

func _build_pill_button(text: String, bg: Color, font_color: Color, border_color: Color = Color(0, 0, 0, 0), border_width: int = 0) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 46)
	button.focus_mode = Control.FOCUS_NONE
	UIKit.apply_flat_button(button, bg, font_color, 999, border_color, border_width)
	return button

# 두 줄(제목/설명)짜리 카드형 버튼. Button 자체 텍스트는 비워두고, 자식으로 라벨
# 두 개를 겹쳐서(overlay) 배치한다 — 자식의 mouse_filter를 IGNORE로 두어 클릭이
# Button까지 그대로 통과하게 한다.
func _build_card_button(title: String, subtitle: String, bg: Color, title_color: Color, subtitle_color: Color, border_color: Color = Color(0, 0, 0, 0), border_width: int = 0) -> Button:
	var button := Button.new()
	button.text = ""
	button.custom_minimum_size = Vector2(0, 62)
	button.focus_mode = Control.FOCUS_NONE
	# GridContainer/HBoxContainer 안에서 이 값이 없으면 라벨의 최소 폭만큼만
	# 차지해서 카드 크기가 제각각으로 찌그러진다 — 항상 칸을 꽉 채우도록 강제한다.
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.apply_flat_button(button, bg, title_color, 16, border_color, border_width)

	var inner_margin := MarginContainer.new()
	inner_margin.anchor_right = 1.0
	inner_margin.anchor_bottom = 1.0
	inner_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["margin_left", "margin_right"]:
		inner_margin.add_theme_constant_override(side, 14)
	inner_margin.add_theme_constant_override("margin_top", 12)
	inner_margin.add_theme_constant_override("margin_bottom", 12)
	button.add_child(inner_margin)

	var inner := VBoxContainer.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", 3)
	inner_margin.add_child(inner)

	var title_label := UIKit.styled_label(title, title_color, 14)
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(title_label)
	if subtitle != "":
		var subtitle_label := UIKit.styled_label(subtitle, subtitle_color, 11)
		subtitle_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inner.add_child(subtitle_label)

	return button

func _daily_day_number() -> int:
	var today := Time.get_date_dict_from_system(true)
	var today_unix := Time.get_unix_time_from_datetime_dict(today)
	var epoch_unix := Time.get_unix_time_from_datetime_string(DAILY_COUNTER_EPOCH)
	return int((today_unix - epoch_unix) / 86400.0) + 1

func _on_continue_pressed() -> void:
	get_tree().change_scene_to_file(GAME_SCENE)

func _on_new_game_toggle_pressed() -> void:
	_new_game_expanded = not _new_game_expanded
	_refresh()

func _on_difficulty_card_pressed(difficulty: SettingsManager.Difficulty) -> void:
	SettingsManager.apply_difficulty(difficulty)
	SettingsManager.save_settings()
	var mode := GameManager.GameMode.CHALLENGE if SettingsManager.challenge_mode_default else GameManager.GameMode.NORMAL
	# 생성은 백그라운드 스레드에서 돌고, Game 씬이 로딩 화면을 띄운 채 기다린다.
	# (예전엔 여기서 동기로 생성해서 큰 격자를 고르면 몇 초씩 화면이 멈췄다.)
	GameManager.begin_new_game(SettingsManager.grid_size, SettingsManager.clue_reveal_ratio, mode, SettingsManager.difficulty)
	AdManager.add_ad_count_for_difficulty(SettingsManager.difficulty)
	get_tree().change_scene_to_file(GAME_SCENE)

# 데일리는 서버가 내려주는 시드로만 시작한다. 로컬에서 시드를 만들어버리면 남들이
# 푼 판과 다른 판을 풀게 되어 순위 비교가 무의미해지므로, 못 받아오면 시작하지
# 않고 안내만 한다(일반 "새 게임"은 오프라인에서도 그대로 된다).
func _on_daily_puzzle_pressed() -> void:
	if _daily_loading:
		return
	_daily_loading = true
	_refresh()
	LeaderboardClient.fetch_daily()

func _on_daily_fetched(info: Dictionary) -> void:
	_daily_loading = false
	GameManager.begin_daily_puzzle(info)
	AdManager.add_ad_count_for_difficulty(info["difficulty"])
	get_tree().change_scene_to_file(GAME_SCENE)

func _on_daily_fetch_failed() -> void:
	_daily_loading = false
	_refresh()
	UIKit.show_toast(_toast_layer, _colors, "오늘의 데일리 퍼즐을 불러오지 못했어요. 네트워크 상태를 확인해주세요.", 2.4)

func _on_balance_fetched(balance: int) -> void:
	_pix_balance = balance
	_refresh()

func _on_settings_pressed() -> void:
	get_tree().change_scene_to_file(SETTINGS_SCENE)

func _on_leaderboard_pressed() -> void:
	get_tree().change_scene_to_file(LEADERBOARD_SCENE)

func _on_customize_pressed() -> void:
	get_tree().change_scene_to_file(CUSTOMIZE_SCENE)

func _on_profile_toggled() -> void:
	_profile_open = not _profile_open
	if not _profile_open:
		_profile_editing = false
	_refresh()

func _on_nickname_edit_pressed() -> void:
	_profile_editing = true
	_nickname_draft = SettingsManager.nickname
	_refresh()

func _on_nickname_save_pressed(new_name: String) -> void:
	var trimmed := new_name.strip_edges()
	if trimmed != "":
		SettingsManager.nickname = trimmed.substr(0, 12)
		SettingsManager.save_settings()
	_profile_editing = false
	_refresh()
