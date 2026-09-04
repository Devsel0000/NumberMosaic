extends Control

# main.gd/settings.gd/shop.gd와 같은 방식(코드로 전체 조립 + 상태 바뀌면 통째로
# 다시 그림)으로 작성. docs/design/Customize.dc.html 목업 기준이었지만, 상점
# 화면(단품 탭)과 구성을 통일해달라는 요청에 따라 UIKit.build_swatch_category
# 계열 헬퍼(shop.gd와 공유)를 그대로 재사용한다.
#
# 폰트/배경음악은 이제 진짜 선택 항목이다 — 다만 res://assets/fonts,
# res://assets/sounds에 실제 파일이 없으면(SettingsManager.apply_font()/
# MusicManager.refresh() 참고) 골라도 조용히 아무 효과가 없다.

const MAIN_SCENE := "res://scenes/Main.tscn"
const SETTINGS_SCENE := "res://scenes/Settings.tscn"
const SHOP_SCENE := "res://scenes/Shop.tscn"

# 미리보기 카드용 고정 패턴(5x5) — 실제 퍼즐이 아니라 "채우기/비우기색이 이렇게
# 보인다"를 보여주기 위한 장식용 체크무늬.
const PREVIEW_PATTERN := [
	[true, false, false, true, false],
	[false, true, false, false, true],
	[false, false, true, false, false],
	[true, false, false, true, false],
	[false, true, false, false, true],
]

# 미리보기 칸 몇 개에 클루 숫자를 얹어서 3가지 상태(game.gd의 ClueStatus와
# 동일 — 일반/모순/다 씀)를 같이 보여준다. key는 Vector2i(col, row).
# "모순"은 채우기색이 틀렸다는 뜻이 아니라 이웃 칸 조합이 클루 숫자와 안 맞는다는
# 뜻이라 채워진 칸 위에도 얹었다 — 실제 게임에서도 칸 상태와 무관하게 뜨는 색이다.
const CLUE_OVERLAY := {
	Vector2i(1, 0): {"text": "2", "status": "normal"},
	Vector2i(2, 2): {"text": "5", "status": "danger"},
	Vector2i(4, 4): {"text": "1", "status": "used"},
}

var _colors: Dictionary
var _saving_skin: bool = false
var _skin_name_draft: String = ""
# 픽으로 산 코스메틱(개별 색상/아바타 아이콘) id 목록. 서버(owned_items 테이블)가
# 유일한 기준이고, 화면 진입 시 매번 새로 받아온다(로컬 캐시 없음 — 다른 기기로
# 이미 산 걸 이 기기에서도 바로 보여줄 수 있게).
var _owned_items: Array = []
# 픽 잔액. -1이면 아직 못 받아옴(칩에 숫자 대신 —가 나온다). 이 화면에서
# 프리미엄 색상/아이콘을 픽으로 사므로 얼마 갖고 있는지 항상 보여준다.
var _pix_balance: int = -1

# 미리보기 자리(스크롤 밖, 고정)와 스크롤 내용물(카테고리들) — 설정이 바뀔 때마다
# 이 둘의 자식만 갈아끼운다. ScrollContainer 자체나 상단바/탭바는 다시 만들지
# 않아서 스크롤 위치가 저절로 유지된다(전엔 화면 전체를 통째로 부수고 다시
# 그려서 매번 스크롤이 0으로 리셋됐었음).
var _preview_slot: MarginContainer
var _content: VBoxContainer
# 상단바의 픽 잔액 칩이 들어가는 자리. 상단바 자체는 한 번만 만들어지므로
# 잔액이 바뀌면 이 안의 자식만 갈아끼운다.
var _pix_chip_slot: HBoxContainer

func _ready() -> void:
	_colors = Palette.current()
	ShopClient.owned_items_fetched.connect(_on_owned_items_fetched)
	ShopClient.item_purchased.connect(_on_item_purchased)
	ShopClient.balance_fetched.connect(_on_balance_fetched)
	ShopClient.fetch_owned_items(SettingsManager.uid)
	ShopClient.fetch_balance(SettingsManager.uid)
	_build_shell()
	_refresh_dynamic()

# 고정 뼈대(배경/상단바/미리보기 자리/스크롤 컨테이너/하단 탭바)는 딱 한 번만
# 만든다. 색상표(Palette)는 이 앱에서 사용자마다 바뀌는 값이 아니라서(라이트
# 팔레트 하나로 고정 — palette.gd 참고) 다시 계산할 필요도 없다.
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

	# 미리보기: 스크롤 밖에 고정 — 스와치를 고르는 동안에도 계속 보이고, 색이
	# 바뀔 때마다 이 자리만 다시 그리면 돼서 스크롤 쪽은 안 건드린다.
	_preview_slot = MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		_preview_slot.add_theme_constant_override(side, 20)
	_preview_slot.add_theme_constant_override("margin_top", 8)
	_preview_slot.add_theme_constant_override("margin_bottom", 12)
	root.add_child(_preview_slot)

	# 화면이 9:16 비율을 꽉 채우도록, 스크롤 영역이 남는 세로 공간을 전부 먹게
	# size_flags_vertical을 EXPAND_FILL로 둔다.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 20)
	margin.add_theme_constant_override("margin_bottom", 24)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)

	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 22)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(_content)

	# 뒤로가기 버튼 대신, 다른 화면과 같은 하단 탭바를 둔다(항상 떠 있는 내비게이션).
	root.add_child(UIKit.build_bottom_tab_bar(_colors, "customize", Callable(), _on_back_pressed, _on_settings_pressed))

# 설정이 바뀔 때마다 이것만 다시 부른다 — 미리보기 자리와 스크롤 내용물만
# 갈아끼우고 뼈대는 그대로 둔다.
func _refresh_dynamic() -> void:
	UIKit.clear_children(_pix_chip_slot)
	_pix_chip_slot.add_child(UIKit.build_pix_chip(_colors, _pix_balance))

	UIKit.clear_children(_preview_slot)
	_preview_slot.add_child(_build_preview_card())

	UIKit.clear_children(_content)

	_content.add_child(_build_saved_skins_section())

	_content.add_child(UIKit.build_swatch_category(
		_colors, "배경", CustomizePresets.BACKGROUNDS, SettingsManager.board_background_id, _on_background_selected, 48,
		_owned_items, _on_swatch_purchase_requested
	))
	_content.add_child(UIKit.build_swatch_category(
		_colors, "채우기색", CustomizePresets.FILL_COLORS, SettingsManager.fill_color_id, _on_fill_selected, 48,
		_owned_items, _on_swatch_purchase_requested
	))
	_content.add_child(UIKit.build_swatch_category(
		_colors, "비우기색", CustomizePresets.EMPTY_COLORS, SettingsManager.empty_color_id, _on_empty_selected, 48,
		_owned_items, _on_swatch_purchase_requested
	))
	_content.add_child(UIKit.build_swatch_category(
		_colors, "글자색", CustomizePresets.FONT_COLORS, SettingsManager.font_color_id, _on_font_color_selected, 44,
		_owned_items, _on_swatch_purchase_requested
	))
	_content.add_child(UIKit.build_swatch_category(
		_colors, "아바타 색", CustomizePresets.AVATAR_COLORS, SettingsManager.avatar_color_id, _on_avatar_selected, 44
	))
	_content.add_child(UIKit.build_icon_category(
		_colors, "아바타 아이콘", CustomizePresets.AVATAR_ICONS, SettingsManager.avatar_icon_id, _on_avatar_icon_selected,
		_owned_items, _on_swatch_purchase_requested
	))
	_content.add_child(UIKit.build_font_category(
		_colors, "폰트", CustomizePresets.FONTS, SettingsManager.font_id, _on_font_selected
	))
	_content.add_child(UIKit.build_bgm_category(
		_colors, "배경음악", CustomizePresets.BGM_TRACKS, SettingsManager.bgm_id, _on_bgm_selected
	))

func _build_top_bar() -> MarginContainer:
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 20)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 8)

	var row := HBoxContainer.new()
	margin.add_child(row)

	var title := UIKit.styled_label("꾸미기", _colors.text_primary, 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)

	# 상단바는 _build_shell()에서 딱 한 번만 만들어지므로, 잔액이 나중에
	# 도착하면 이 자리(_pix_chip_slot)의 자식만 갈아끼운다.
	_pix_chip_slot = HBoxContainer.new()
	_pix_chip_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_pix_chip_slot)
	row.add_child(UIKit.spacer(0, 10))

	var shop_button := Button.new()
	shop_button.text = "상점"
	shop_button.flat = true
	shop_button.focus_mode = Control.FOCUS_NONE
	shop_button.add_theme_color_override("font_color", _colors.accent)
	shop_button.add_theme_color_override("font_hover_color", _colors.accent)
	shop_button.add_theme_font_size_override("font_size", 14)
	shop_button.pressed.connect(_on_shop_pressed)
	row.add_child(shop_button)

	return margin

# 지금 고른 배경/채우기색/비우기색이 실제 게임 보드에서 어떻게 보이는지 바로
# 확인할 수 있는 작은 미리보기. "스킨이 실제로 적용된다"는 걸 눈으로 바로
# 보여주는 목적 — 카드 배경 자체를 고른 배경색으로 칠한다.
func _build_preview_card() -> PanelContainer:
	var bg_preset := CustomizePresets.find(CustomizePresets.BACKGROUNDS, SettingsManager.board_background_id)
	var fill_preset := CustomizePresets.find(CustomizePresets.FILL_COLORS, SettingsManager.fill_color_id)
	var empty_preset := CustomizePresets.find(CustomizePresets.EMPTY_COLORS, SettingsManager.empty_color_id)
	var preview_text_secondary := Color(bg_preset["text_secondary"])

	# game.gd의 _refresh_cell/_clue_status와 같은 색 규칙: "일반"은 지금 고른
	# 글자색(글자색을 "자동"으로 두면 배경 프리셋에 짝지어진 기본색), "모순"은
	# 배경과 무관하게 항상 고정된 danger색, "다 씀"은 배경 프리셋에 짝지어진 색.
	var normal_clue_color: Color
	if SettingsManager.font_color_id == "auto":
		normal_clue_color = Color(bg_preset["text_primary"])
	else:
		var font_color_preset := CustomizePresets.find(CustomizePresets.FONT_COLORS, SettingsManager.font_color_id)
		normal_clue_color = Color(font_color_preset["color"])
	var danger_clue_color: Color = _colors.danger
	var used_clue_color: Color = Color(bg_preset["clue_fully_used"])
	var clue_colors := {
		"normal": normal_clue_color,
		"danger": danger_clue_color,
		"used": used_clue_color,
	}

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(Color(bg_preset["color"]), 22, _colors.grid_line, 1))

	var inner_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inner_margin.add_theme_constant_override(side, 18)
	panel.add_child(inner_margin)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 12)
	inner_margin.add_child(vbox)

	vbox.add_child(UIKit.styled_label("미리보기", preview_text_secondary, 11))

	var center := CenterContainer.new()
	vbox.add_child(center)

	var grid := GridContainer.new()
	grid.columns = PREVIEW_PATTERN[0].size()
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	center.add_child(grid)

	for row_index in PREVIEW_PATTERN.size():
		var row: Array = PREVIEW_PATTERN[row_index]
		for col_index in row.size():
			var filled: bool = row[col_index]
			var cell := PanelContainer.new()
			cell.custom_minimum_size = Vector2(34, 34)
			var cell_color: Color = Color(fill_preset["color"]) if filled else Color(empty_preset["color"])
			cell.add_theme_stylebox_override("panel", UIKit.panel_style(cell_color, 6, _colors.grid_line, 1))

			var overlay: Dictionary = CLUE_OVERLAY.get(Vector2i(col_index, row_index), {})
			if not overlay.is_empty():
				var clue_label := UIKit.styled_label(overlay["text"], clue_colors[overlay["status"]], 14)
				clue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				clue_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				clue_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
				cell.add_child(clue_label)

			grid.add_child(cell)

	# 일반/모순/다씀 각각을 채우기색(검은칸) 위·비우기색(흰칸) 위에 하나씩,
	# 총 6개 보여준다. "모순"/"다 씀"은 game.gd의 _refresh_cell()에서 칸 상태와
	# 무관하게 항상 같은 색(danger/clue_fully_used)으로 덮어쓰지만, 그 색이
	# 검은칸·흰칸 각각에서 실제로 얼마나 잘 읽히는지는 배경마다 다르므로 둘 다
	# 보여줄 값어치가 있다. "일반"은 반대로 색 자체가 칸 상태에 따라 달라진다 —
	# 채우기 칸은 항상 Palette.CELL_FILLED_FONT(고정 밝은색), 비우기 칸은 항상
	# Palette.CELL_WHITE_FONT(고정 어두운색)를 쓴다(꾸미기의 "글자색" 선택은
	# 채우기/비우기 칸에는 적용되지 않고 기본/미확정 칸에만 적용되므로 — 위
	# _apply_customization 주석 참고 — 이 두 칸에서는 굳이 보여줄 필요가 없다).
	var legend := GridContainer.new()
	legend.columns = 3
	legend.add_theme_constant_override("h_separation", 14)
	legend.add_theme_constant_override("v_separation", 6)
	var legend_specs := [
		{"label": "일반", "text": "2", "filled_color": Palette.CELL_FILLED_FONT, "empty_color": Palette.CELL_WHITE_FONT},
		{"label": "모순", "text": "5", "filled_color": danger_clue_color, "empty_color": danger_clue_color},
		{"label": "다 씀", "text": "1", "filled_color": used_clue_color, "empty_color": used_clue_color},
	]
	for spec in legend_specs:
		legend.add_child(UIKit.styled_label(spec["label"], preview_text_secondary, 10))
	for spec in legend_specs:
		legend.add_child(_build_clue_legend_swatch(spec["text"], spec["filled_color"], Color(fill_preset["color"])))
	for spec in legend_specs:
		legend.add_child(_build_clue_legend_swatch(spec["text"], spec["empty_color"], Color(empty_preset["color"])))
	vbox.add_child(legend)

	return panel

# 작은 칸 미리보기 하나 — 실제 게임 칸과 같은 조합(배경색 + 그 위 클루 글자색)을
# 보여준다.
func _build_clue_legend_swatch(text: String, font_color: Color, bg_color: Color) -> PanelContainer:
	var swatch := PanelContainer.new()
	swatch.custom_minimum_size = Vector2(26, 26)
	swatch.add_theme_stylebox_override("panel", UIKit.panel_style(bg_color, 6, _colors.grid_line, 1))
	var label := UIKit.styled_label(text, font_color, 12)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	swatch.add_child(label)
	return swatch

# 지금 조합(배경/채우기/비우기)을 이름 붙여 저장해두고, 저장해둔 스킨들 사이를
# 빠르게 오갈 수 있는 영역.
func _build_saved_skins_section() -> VBoxContainer:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	vbox.add_child(UIKit.styled_label("내 스킨", _colors.text_primary, 14))

	if not SettingsManager.saved_skins.is_empty():
		var scroll := ScrollContainer.new()
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.custom_minimum_size = Vector2(0, 64)
		vbox.add_child(scroll)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		scroll.add_child(row)
		for i in SettingsManager.saved_skins.size():
			row.add_child(_build_skin_chip(i))

	if _saving_skin:
		vbox.add_child(_build_skin_name_editor())
	else:
		var save_button := Button.new()
		save_button.text = "+ 현재 조합 저장"
		save_button.custom_minimum_size = Vector2(0, 40)
		save_button.focus_mode = Control.FOCUS_NONE
		UIKit.apply_flat_button(save_button, _colors.bg_surface, _colors.text_primary, 12, _colors.grid_line, 1)
		save_button.pressed.connect(_on_save_skin_pressed)
		vbox.add_child(save_button)

	var divider := ColorRect.new()
	divider.color = _colors.grid_line
	divider.custom_minimum_size = Vector2(0, 1)
	vbox.add_child(divider)

	return vbox

func _build_skin_chip(index: int) -> Button:
	var entry: Dictionary = SettingsManager.saved_skins[index]
	var bg_preset := CustomizePresets.find(CustomizePresets.BACKGROUNDS, entry["board_background_id"])
	var fill_preset := CustomizePresets.find(CustomizePresets.FILL_COLORS, entry["fill_color_id"])

	var applied : bool = (
		entry["board_background_id"] == SettingsManager.board_background_id \
		and entry["fill_color_id"] == SettingsManager.fill_color_id \
		and entry["empty_color_id"] == SettingsManager.empty_color_id
	)

	var button := Button.new()
	button.custom_minimum_size = Vector2(64, 64)
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = entry["name"]
	var border_color: Color = _colors.accent if applied else _colors.grid_line
	apply_skin_style(button, Color(bg_preset["color"]), border_color, applied)
	button.pressed.connect(_on_apply_skin_pressed.bind(index))

	var inner_margin := MarginContainer.new()
	inner_margin.anchor_right = 1.0
	inner_margin.anchor_bottom = 1.0
	inner_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inner_margin.add_theme_constant_override(side, 6)
	button.add_child(inner_margin)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 4)
	inner_margin.add_child(vbox)

	var dot := PanelContainer.new()
	dot.custom_minimum_size = Vector2(16, 16)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.add_theme_stylebox_override("panel", UIKit.panel_style(Color(fill_preset["color"]), 999))
	var dot_center := CenterContainer.new()
	dot_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot_center.add_child(dot)
	vbox.add_child(dot_center)

	var name_label := UIKit.styled_label(entry["name"], Color(bg_preset["text_primary"]), 9)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.custom_minimum_size = Vector2(52, 0)
	vbox.add_child(name_label)

	return button

func apply_skin_style(button: Button, bg: Color, border_color: Color, selected: bool) -> void:
	UIKit.apply_flat_button(button, bg, _colors.text_primary, 14, border_color, 2 if selected else 1)

func _build_skin_name_editor() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var line_edit := LineEdit.new()
	line_edit.text = _skin_name_draft
	line_edit.placeholder_text = "스킨 이름"
	line_edit.max_length = 10
	line_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line_edit.text_submitted.connect(func(_t: String) -> void: _on_confirm_save_skin_pressed(line_edit.text))
	row.add_child(line_edit)

	var save_button := Button.new()
	save_button.text = "저장"
	# 예전엔 크기를 안 정해줘서 텍스트("저장" 두 글자)에 딱 붙을 만큼만 좁고
	# 낮게 나와서 옆의 LineEdit(EXPAND_FILL)에 비해 유난히 작고 누르기 빡빡했다.
	save_button.custom_minimum_size = Vector2(64, 40)
	save_button.focus_mode = Control.FOCUS_NONE
	UIKit.apply_flat_button(save_button, _colors.accent, _colors.text_oninverse, 999)
	# .bind(line_edit.text)로 연결하면 "지금 이 순간의 텍스트"가 캡처되는데, 그건
	# 항상 빈 문자열(_skin_name_draft의 초기값)이라 저장 버튼을 눌러도 이름이 빈
	# 값으로 넘어가 스킨이 전혀 저장되지 않았다(엔터로 제출할 때만 정상 동작).
	# 눌린 시점에 읽도록 람다로 감싼다.
	save_button.pressed.connect(func() -> void: _on_confirm_save_skin_pressed(line_edit.text))
	row.add_child(save_button)

	return row

func _on_background_selected(id: String) -> void:
	SettingsManager.board_background_id = id
	SettingsManager.save_settings()
	_refresh_dynamic()

func _on_fill_selected(id: String) -> void:
	SettingsManager.fill_color_id = id
	SettingsManager.save_settings()
	_refresh_dynamic()

func _on_empty_selected(id: String) -> void:
	SettingsManager.empty_color_id = id
	SettingsManager.save_settings()
	_refresh_dynamic()

func _on_avatar_selected(id: String) -> void:
	SettingsManager.avatar_color_id = id
	SettingsManager.save_settings()
	_refresh_dynamic()

func _on_avatar_icon_selected(id: String) -> void:
	SettingsManager.avatar_icon_id = id
	SettingsManager.save_settings()
	_refresh_dynamic()

# 아직 못 산 프리미엄 색상/아이콘 스와치를 탭했을 때. price는 토스트 문구용일
# 뿐 실제로 서버에 보내지 않는다 — 얼마를 깎을지는 항상 서버(PIX_ITEM_PRICES)
# 가 정한다.
func _on_swatch_purchase_requested(item_id: String, _price: int) -> void:
	ShopClient.purchase_item(item_id)

func _on_owned_items_fetched(items: Array) -> void:
	_owned_items = items
	_refresh_dynamic()

func _on_balance_fetched(balance: int) -> void:
	_pix_balance = balance
	_refresh_dynamic()

func _on_item_purchased(success: bool, item_id: String, already_owned: bool, balance: int) -> void:
	if not success:
		UIKit.show_toast(self, _colors, "픽이 부족하거나 구매에 실패했어요.")
		return
	_pix_balance = balance
	if already_owned:
		# 정상 상황(예: 다른 기기에서 이미 샀거나, 네트워크 재시도) — 굳이
		# 실패처럼 보이지 않게 조용히 목록만 최신화한다. 이미 갖고 있던
		# 거라 자동 적용도 하지 않는다(사용자가 지금 딴 색으로 바꿔놨을
		# 수도 있는데 되돌리면 안 되므로).
		pass
	elif not _owned_items.has(item_id):
		_owned_items.append(item_id)
		CustomizePresets.apply_purchased_item(item_id)
		UIKit.show_toast(self, _colors, "구매했어요!")
	_refresh_dynamic()

func _on_font_selected(id: String) -> void:
	SettingsManager.font_id = id
	SettingsManager.save_settings()
	SettingsManager.apply_font()
	_refresh_dynamic()

func _on_bgm_selected(id: String) -> void:
	SettingsManager.bgm_id = id
	SettingsManager.save_settings()
	MusicManager.refresh()
	_refresh_dynamic()

func _on_save_skin_pressed() -> void:
	_saving_skin = true
	_skin_name_draft = ""
	_refresh_dynamic()

func _on_confirm_save_skin_pressed(skin_name: String) -> void:
	var trimmed := skin_name.strip_edges()
	if trimmed != "":
		SettingsManager.save_current_skin(trimmed)
	_saving_skin = false
	_refresh_dynamic()

func _on_apply_skin_pressed(index: int) -> void:
	SettingsManager.apply_saved_skin(index)
	_refresh_dynamic()

func _on_font_color_selected(id: String) -> void:
	SettingsManager.font_color_id = id
	SettingsManager.save_settings()
	_refresh_dynamic()

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)

func _on_settings_pressed() -> void:
	get_tree().change_scene_to_file(SETTINGS_SCENE)

func _on_shop_pressed() -> void:
	get_tree().change_scene_to_file(SHOP_SCENE)
