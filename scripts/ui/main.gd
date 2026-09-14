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
const SHOP_SCENE := "res://scenes/Shop.tscn"

# 데일리 퍼즐 "DAY n" 배지는 순전히 장식용 카운터다(백엔드/리더보드와 무관).
# 이 기준일 이후 경과 일수 + 1로 계산한다.
const DAILY_COUNTER_EPOCH := "2026-01-01T00:00:00"

# 난이도 카드의 설명 문구만 여기서 들고 있다. 이름("쉬움"/"보통"/...)은
# SettingsManager.DIFFICULTY_LABELS 하나만 쓴다 — 예전엔 label을 여기에도 적어둬서
# 이름 하나 바꾸려면 다섯 파일을 고쳐야 했다.
const DIFFICULTY_DESC := {
	SettingsManager.Difficulty.EASY: "8×8 · 여유로운 클루",
	SettingsManager.Difficulty.NORMAL: "12×12 · 표준",
	SettingsManager.Difficulty.HARD: "16×16 · 도전적",
	SettingsManager.Difficulty.CUSTOM: "크기·단서를 직접",
}

var _colors: Dictionary
var _new_game_expanded: bool = false
var _profile_open: bool = false
var _profile_editing: bool = false
var _nickname_draft: String = ""
# 데일리 시드를 서버에서 받아오는 중 — 버튼을 잠그고 표시를 바꾼다.
var _daily_loading: bool = false
# 커스텀 난이도 모달. 예전엔 "커스텀" 카드를 누르면 설명("직접 설정")과 달리
# 설정 화면을 거치지 않고 곧바로 마지막 값으로 게임이 시작돼서, 무엇이 시작되는지
# 모른 채 누르게 됐다. 이제 여기서 값을 정하고 시작한다.
# 초안은 SettingsManager에 바로 쓰지 않고 여기 들고 있다가 "시작하기"에서 반영한다
# (모달을 취소하면 원래 설정이 그대로 남아야 하므로).
var _custom_open: bool = false
var _custom_grid_draft: int = 12
var _custom_ratio_draft: float = 0.55
# 화면을 통째로 다시 그려도 살아남아야 하는 토스트 전용 레이어.
var _toast_layer: CanvasLayer
# 픽 잔액. -1이면 아직 못 받아옴(칩에 숫자 대신 —가 나온다).
# 초기값은 ShopClient의 마지막 확인값. -1(모름)로 시작하면 화면을 넘길 때마다
# 잔액이 "—"로 깜빡였다가 응답이 와서 채워진다.
var _pix_balance: int = ShopClient.balance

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
	UIKit.apply_safe_top_margin(margin, self)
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

	root.add_child(UIKit.build_bottom_tab_bar(_colors, "home", _on_customize_pressed, _on_shop_pressed, Callable(), _on_leaderboard_pressed, _on_settings_pressed))

	# 프로필은 화면 이동이 아니라 목업처럼 모달로 뜬다 — 항상 최상단(다른 모든
	# 자식보다 나중에 add_child)에 있어야 탭바 위까지 덮을 수 있다.
	if _profile_open:
		add_child(_build_profile_modal())
	if _custom_open:
		add_child(_build_custom_modal())

func _build_header() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var title := UIKit.styled_label("데일리모자이크", _colors.text_primary, 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)

	row.add_child(UIKit.build_pix_chip(_colors, _pix_balance, 13))

	# 리더보드 버튼은 **일부러 없앴다.** 하단 탭바에 "순위" 탭이 생겨 중복인 데다,
	# 이 줄(제목 + 픽칩 + 버튼 + 아바타)이 기준 해상도 384에서 가용폭 344를 넘겨
	# (실측 366) 폭 넓은 폰트를 고르면 아바타가 화면 밖으로 밀려났다.
	# 버튼을 빼면 262로 줄어 여유가 생긴다. **다시 넣지 말 것.**
	row.add_child(_build_avatar_button(UIKit.MIN_TOUCH, 15))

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
	var daily_label: String = SettingsManager.difficulty_label(daily["difficulty"])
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

	# 예전엔 "이어하기" 네 글자뿐이라 무슨 판을 이어가는지 누르기 전엔 알 수 없었다.
	# peek_saved_game()으로 파일만 훑어서(GameManager는 안 건드림) 난이도/크기/
	# 경과 시간을 부제로 보여준다.
	var saved := SaveManager.peek_saved_game()
	if not saved.is_empty():
		var continue_button := _build_card_button(
			"이어하기", _continue_subtitle(saved),
			_colors.bg_surface, _colors.text_primary, _colors.text_secondary,
			# 알약(999)이 아니라 둥근 네모(16). 두 줄(제목 + 부제)이 들어가는 카드라
			# 완전한 알약으로 두면 높이에 비해 모서리가 과하게 둥글어 보인다.
			_colors.grid_line, 1, 16
		)
		continue_button.pressed.connect(_on_continue_pressed)
		vbox.add_child(continue_button)

	return vbox

# "데일리 · 12×12 · 03:24 진행 중" 같은 한 줄. 데일리는 난이도 이름 대신
# "데일리"로 적는다 — 그 판의 난이도는 요일이 정하는 거라 사용자가 고른 게 아니다.
func _continue_subtitle(saved: Dictionary) -> String:
	var size: int = saved["size"]
	var label: String = "데일리" if saved["is_daily_puzzle"] else SettingsManager.difficulty_label(saved["difficulty"])
	return "%s · %d×%d · %s 진행 중" % [label, size, size, UIKit.format_seconds(saved["elapsed_seconds"])]

func _build_difficulty_card(difficulty: SettingsManager.Difficulty) -> Button:
	var selected := difficulty == SettingsManager.difficulty
	var bg: Color = _colors.accent if selected else _colors.bg_surface
	var title_color: Color = _colors.text_oninverse if selected else _colors.text_primary
	var subtitle_color: Color = _colors.text_oninverse if selected else _colors.text_secondary
	var border_color: Color = Color(0, 0, 0, 0) if selected else _colors.grid_line
	var border_width := 0 if selected else 1
	var button := _build_card_button(
		SettingsManager.difficulty_label(difficulty), String(DIFFICULTY_DESC[difficulty]),
		bg, title_color, subtitle_color, border_color, border_width
	)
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
		edit_button.custom_minimum_size = Vector2(UIKit.MIN_TOUCH, UIKit.MIN_TOUCH)
		edit_button.focus_mode = Control.FOCUS_NONE
		UIKit.apply_flat_button(edit_button, _colors.bg_base, _colors.text_secondary, 999)
		UIKit.pin_default_font(edit_button)
		edit_button.pressed.connect(_on_nickname_edit_pressed)
		name_row.add_child(edit_button)
		vbox.add_child(name_row)

	# UID는 눌러서 복사할 수 있다. 기기 로컬 uid가 유일한 신원이라(계정 시스템이
	# 아직 없다) 문의·기기 이전 때 사용자가 이 값을 옮길 방법이 필요하다.
	var uid_button := Button.new()
	uid_button.text = "UID %s" % SettingsManager.uid
	uid_button.tooltip_text = "탭하면 복사"
	uid_button.focus_mode = Control.FOCUS_NONE
	uid_button.clip_text = true
	uid_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	uid_button.custom_minimum_size = Vector2(0, UIKit.MIN_TOUCH)
	uid_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.apply_flat_button(uid_button, _colors.bg_base, _colors.text_secondary, 8)
	uid_button.add_theme_font_size_override("font_size", 12)
	uid_button.pressed.connect(_on_uid_copy_pressed)
	vbox.add_child(uid_button)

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
	stats_row.add_child(_build_stat_tile(UIKit.format_seconds(best_seconds) if best_seconds >= 0.0 else "-", "베스트 기록"))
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

# 커스텀 난이도 모달. 프로필 모달과 같은 구조(오버레이 Button + 가운데 카드)를
# 쓴다 — 오버레이를 탭하면 닫히고, 카드 위 클릭은 카드가 먹는다.
func _build_custom_modal() -> Button:
	var overlay := Button.new()
	overlay.focus_mode = Control.FOCUS_NONE
	overlay.anchor_right = 1.0
	overlay.anchor_bottom = 1.0
	UIKit.apply_flat_button(overlay, Color(0, 0, 0, 0.55), Color(0, 0, 0, 0), 0)
	overlay.pressed.connect(_on_custom_cancelled)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 24))
	card.custom_minimum_size = Vector2(300, 0)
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
	vbox.add_theme_constant_override("separation", 16)
	inner_margin.add_child(vbox)

	vbox.add_child(UIKit.styled_label("커스텀 난이도", _colors.text_primary, 18))

	vbox.add_child(_build_modal_slider(
		"격자 크기", SettingsManager.MIN_GRID_SIZE, SettingsManager.MAX_GRID_SIZE, 1, _custom_grid_draft,
		func(v: float) -> void: _custom_grid_draft = int(v),
		func(v: float) -> String: return "%d×%d" % [int(v), int(v)]
	))
	vbox.add_child(_build_modal_slider(
		"단서 공개 비율", 0.0, 1.0, 0.05, _custom_ratio_draft,
		func(v: float) -> void: _custom_ratio_draft = v,
		func(v: float) -> String: return "%d%%" % int(round(v * 100.0))
	))

	var hint := UIKit.styled_label("단서를 적게 공개할수록 어려워요. 큰 격자는 만드는 데 시간이 걸립니다.", _colors.text_secondary, 11)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(240, 0)
	vbox.add_child(hint)

	var button_row := HBoxContainer.new()
	button_row.add_theme_constant_override("separation", 10)
	vbox.add_child(button_row)

	var cancel_button := Button.new()
	cancel_button.text = "취소"
	cancel_button.custom_minimum_size = Vector2(0, UIKit.MIN_TOUCH)
	cancel_button.focus_mode = Control.FOCUS_NONE
	cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.apply_flat_button(cancel_button, _colors.bg_base, _colors.text_primary, 999, _colors.grid_line, 1)
	cancel_button.pressed.connect(_on_custom_cancelled)
	button_row.add_child(cancel_button)

	var start_button := Button.new()
	start_button.text = "시작하기"
	start_button.custom_minimum_size = Vector2(0, UIKit.MIN_TOUCH)
	start_button.focus_mode = Control.FOCUS_NONE
	start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.apply_flat_button(start_button, _colors.accent, _colors.text_oninverse, 999)
	start_button.pressed.connect(_on_custom_start_pressed)
	button_row.add_child(start_button)

	return overlay

# 모달 안에서 쓰는 슬라이더 한 줄. 값 라벨은 드래그하는 동안 제자리에서 갱신하고,
# 초안 변수만 바꾼다(화면을 다시 그리지 않는다 — 그리면 드래그가 끊긴다).
func _build_modal_slider(label_text: String, min_v: float, max_v: float, step_v: float, value: float, on_change: Callable, formatter: Callable) -> VBoxContainer:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)

	var header := HBoxContainer.new()
	var label := UIKit.styled_label(label_text, _colors.text_secondary, 12)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(label)
	var value_label := UIKit.styled_label(formatter.call(value), _colors.text_primary, 13)
	header.add_child(value_label)
	vbox.add_child(header)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = value
	slider.custom_minimum_size = Vector2(0, UIKit.MIN_TOUCH)
	slider.value_changed.connect(func(new_value: float) -> void:
		value_label.text = formatter.call(new_value)
		on_change.call(new_value)
	)
	vbox.add_child(slider)
	return vbox

func _on_custom_cancelled() -> void:
	_custom_open = false
	_refresh()

func _on_custom_start_pressed() -> void:
	SettingsManager.difficulty = SettingsManager.Difficulty.CUSTOM
	SettingsManager.grid_size = _custom_grid_draft
	SettingsManager.clue_reveal_ratio = _custom_ratio_draft
	SettingsManager.save_settings()
	_custom_open = false
	var mode := GameManager.GameMode.CHALLENGE if SettingsManager.challenge_mode_default else GameManager.GameMode.NORMAL
	GameManager.begin_new_game(SettingsManager.grid_size, SettingsManager.clue_reveal_ratio, mode, SettingsManager.Difficulty.CUSTOM)
	AdManager.add_ad_count_for_difficulty(SettingsManager.Difficulty.CUSTOM)
	get_tree().change_scene_to_file(GAME_SCENE)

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
	save_button.custom_minimum_size = Vector2(64, UIKit.MIN_TOUCH)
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
func _build_card_button(title: String, subtitle: String, bg: Color, title_color: Color, subtitle_color: Color, border_color: Color = Color(0, 0, 0, 0), border_width: int = 0, radius: int = 16) -> Button:
	var button := Button.new()
	button.text = ""
	button.custom_minimum_size = Vector2(0, 62)
	button.focus_mode = Control.FOCUS_NONE
	# GridContainer/HBoxContainer 안에서 이 값이 없으면 라벨의 최소 폭만큼만
	# 차지해서 카드 크기가 제각각으로 찌그러진다 — 항상 칸을 꽉 채우도록 강제한다.
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.apply_flat_button(button, bg, title_color, radius, border_color, border_width)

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
	# 커스텀만 예외 — 바로 시작하지 않고 값을 정하는 모달을 띄운다.
	if difficulty == SettingsManager.Difficulty.CUSTOM:
		_custom_grid_draft = SettingsManager.grid_size
		_custom_ratio_draft = SettingsManager.clue_reveal_ratio
		_custom_open = true
		_refresh()
		return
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

func _on_uid_copy_pressed() -> void:
	DisplayServer.clipboard_set(SettingsManager.uid)
	UIKit.show_toast(_toast_layer, _colors, "UID를 복사했어요")

func _on_leaderboard_pressed() -> void:
	get_tree().change_scene_to_file(LEADERBOARD_SCENE)

func _on_shop_pressed() -> void:
	get_tree().change_scene_to_file(SHOP_SCENE)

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

# 안드로이드 하드웨어 뒤로가기. 메인은 앱의 최상위 화면이라 여기서만 종료를
# 다룬다 — 다만 한 번에 꺼지면 실수로 눌렀을 때 판을 저장할 새도 없이 나가므로,
# 2초 안에 두 번 눌러야 종료한다(안드로이드 앱들의 관례).
# 프로필 모달이 떠 있으면 종료가 아니라 모달만 닫는다.
const BACK_TO_QUIT_SECONDS := 2.0
var _last_back_press: float = -100.0

func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST:
		return
	if _custom_open:
		_on_custom_cancelled()
		return
	if _profile_open:
		_on_profile_toggled()
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_back_press <= BACK_TO_QUIT_SECONDS:
		SettingsManager.flush_pending_save()
		get_tree().quit()
		return
	_last_back_press = now
	UIKit.show_toast(_toast_layer, _colors, "한 번 더 누르면 종료돼요")

func _on_nickname_save_pressed(new_name: String) -> void:
	var trimmed := new_name.strip_edges()
	if trimmed != "":
		SettingsManager.nickname = trimmed.substr(0, 12)
		SettingsManager.save_settings()
	_profile_editing = false
	_refresh()
