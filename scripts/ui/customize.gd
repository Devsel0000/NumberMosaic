extends Control

# 꾸미기 화면. 고정 뼈대(_build_shell)를 한 번만 만들고, 선택이 바뀌면
# 미리보기·타일·팝업만 갈아끼운다(main.gd/settings.gd처럼 화면을 통째로 다시
# 그리지 않는다 — 그러면 스크롤 위치가 매번 0으로 리셋된다).
#
# 구조: 카테고리마다 타일 하나 → 탭하면 팝업(바텀 시트)에서 고른다.
# 예전엔 카테고리 8개를 "제목 + 가로 스크롤 스와치 줄"로 세로로 쌓았는데,
# 세로 스크롤 안에 가로 스크롤이 8줄 들어가는 구조라 터치에서 제스처가
# 충돌했고 각 줄의 3번째 항목부터는 사실상 발견되지 않았다. 지금은 카테고리가
# 전부 한 화면에 들어오고, 선택지는 팝업에서 이름·가격과 함께 3열로 보인다.
#
# "테마"는 배경/채우기/비우기/글자색 4개를 한 번에 세팅하는 묶음이라 나머지
# 색 타일들보다 위에 전체 폭으로 둔다. 기본 제공 테마(CustomizePresets.THEMES)와
# 사용자가 저장한 스킨(SettingsManager.saved_skins)이 필드가 같아서 같은
# 팝업에서 한 목록으로 다룬다.
#
# 폰트/배경음악은 진짜 선택 항목이다 — 다만 res://assets/fonts,
# res://assets/sounds에 실제 파일이 없으면(SettingsManager.apply_font()/
# MusicManager.refresh() 참고) 골라도 조용히 아무 효과가 없다.

const MAIN_SCENE := "res://scenes/Main.tscn"
const SETTINGS_SCENE := "res://scenes/Settings.tscn"
const SHOP_SCENE := "res://scenes/Shop.tscn"
const LEADERBOARD_SCENE := "res://scenes/Leaderboard.tscn"

# 미리보기 카드용 고정 패턴(5x5) — 실제 퍼즐이 아니라 "칸 세 종류가 이렇게
# 보인다"를 보여주기 위한 장식용 무늬.
const CELL_DEFAULT := 0
const CELL_FILLED := 1
const CELL_EMPTY := 2
const PREVIEW_PATTERN := [
	[1, 0, 2, 1, 0],
	[0, 1, 0, 2, 1],
	[2, 0, 1, 0, 2],
	[1, 2, 0, 1, 0],
	[0, 1, 2, 0, 1],
]

# 미리보기 칸 몇 개에 클루 숫자를 얹어서 3가지 상태(game.gd의 ClueStatus와
# 동일 — 일반/모순/다 씀)를 같이 보여준다. key는 Vector2i(col, row)이고,
# 일부러 칸 종류가 서로 다른 자리를 골랐다(기본/비우기/채우기 각 하나씩) —
# 같은 클루 상태라도 어느 칸 위에 있느냐에 따라 글자색 규칙이 다르기 때문.
const CLUE_OVERLAY := {
	Vector2i(1, 0): {"text": "2", "status": "normal"},
	Vector2i(3, 1): {"text": "5", "status": "danger"},
	Vector2i(0, 3): {"text": "1", "status": "used"},
}

var _colors: Dictionary
var _saving_skin: bool = false
var _skin_name_draft: String = ""
# 시트를 다시 그릴 때 스크롤 위치를 넘겨받는 그릇. 시트는 잔액/소유목록 응답이
# 올 때마다 통째로 다시 만들어지는데, 그때마다 ScrollContainer도 새로 생겨
# 스크롤이 맨 위로 튀었다(테마 목록이 길어서 특히 눈에 띄었다).
var _sheet_scroll: ScrollContainer = null
var _sheet_scroll_offset: int = 0
# "내 스킨" 삭제 모드. 켜져 있으면 스킨을 탭했을 때 적용 대신 삭제한다
# (SettingsManager.delete_saved_skin()은 예전엔 호출부가 아예 없어서, 한 번
# 저장한 스킨을 지울 방법이 없었다).
var _deleting_skins: bool = false
# 픽으로 산 코스메틱(개별 색상/아바타 아이콘/테마) id 목록. 서버(owned_items
# 테이블)가 유일한 기준이고, 화면 진입 시 매번 새로 받아온다(로컬 캐시 없음 —
# 다른 기기로 이미 산 걸 이 기기에서도 바로 보여줄 수 있게).
var _owned_items: Array = []
# 픽 잔액. -1이면 아직 못 받아옴(칩에 숫자 대신 —가 나온다).
# 초기값은 ShopClient의 마지막 확인값. -1(모름)로 시작하면 화면을 넘길 때마다
# 잔액이 "—"로 깜빡였다가 응답이 와서 채워진다.
var _pix_balance: int = ShopClient.balance

# 지금 열려 있는 팝업의 카테고리 키("" = 닫힘).
var _open_category: String = ""
# 구매 확인 대기 중인 상품({"id","name","price"}). 비어 있으면 확인 바를 안 띄운다.
# 잠긴 항목을 탭하면 곧바로 결제하지 않고 여기에 담아서 확인 바만 띄운다 —
# 예전엔 탭 한 번에 바로 차감됐고, 가격은 툴팁(터치 기기에선 안 뜸)에만 있었다.
var _pending_purchase: Dictionary = {}

# 미리보기 자리(스크롤 밖, 고정)와 스크롤 내용물(타일들) — 선택이 바뀔 때마다
# 이 둘의 자식만 갈아끼운다. ScrollContainer 자체나 상단바/탭바는 다시 만들지
# 않아서 스크롤 위치가 저절로 유지된다.
var _preview_slot: MarginContainer
var _theme_slot: MarginContainer
var _grid: GridContainer
# 상단바의 픽 잔액 칩이 들어가는 자리.
var _pix_chip_slot: HBoxContainer
# 팝업 전용 레이어. 뼈대 위에 항상 떠 있고, 팝업이 닫혀 있을 땐 비어 있다.
var _sheet_layer: Control

func _ready() -> void:
	_colors = Palette.current()
	ShopClient.owned_items_fetched.connect(_on_owned_items_fetched)
	ShopClient.item_purchased.connect(_on_item_purchased)
	ShopClient.balance_fetched.connect(_on_balance_fetched)
	ShopClient.fetch_owned_items(SettingsManager.uid)
	ShopClient.fetch_balance(SettingsManager.uid)
	_build_shell()
	_refresh_dynamic()

# 고정 뼈대(배경/상단바/미리보기 자리/스크롤 컨테이너/하단 탭바/팝업 레이어)는
# 딱 한 번만 만든다. 색상표(Palette)는 이 앱에서 사용자마다 바뀌는 값이 아니라서
# (라이트 팔레트 하나로 고정 — palette.gd 참고) 다시 계산할 필요도 없다.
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

	# 미리보기: 스크롤 밖에 고정 — 타일을 고르는 동안에도, 팝업이 떠 있는
	# 동안에도(팝업 시트는 화면 아래 60%만 덮는다) 계속 보인다.
	_preview_slot = MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		_preview_slot.add_theme_constant_override(side, 20)
	_preview_slot.add_theme_constant_override("margin_bottom", 12)
	root.add_child(_preview_slot)

	# 화면이 9:16 비율을 꽉 채우도록, 스크롤 영역이 남는 세로 공간을 전부 먹게
	# size_flags_vertical을 EXPAND_FILL로 둔다.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UIKit.hide_scrollbars(scroll)
	root.add_child(scroll)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 20)
	margin.add_theme_constant_override("margin_bottom", 24)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(column)

	# 테마 타일은 나머지 8개보다 상위 개념(색 4개를 한 번에 바꾼다)이라
	# 그리드 밖에 전체 폭으로 둔다. GridContainer에는 열 병합이 없어서
	# 그리드 안에 넣으면 반 칸짜리로만 나온다.
	_theme_slot = MarginContainer.new()
	column.add_child(_theme_slot)

	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(_grid)

	root.add_child(UIKit.build_bottom_tab_bar(_colors, "customize", Callable(), _on_shop_pressed, _on_back_pressed, _on_leaderboard_pressed, _on_settings_pressed))

	# 팝업 레이어는 root 다음에 붙여서 항상 위에 그려지게 한다. 팝업이 닫혀
	# 있을 땐 자식이 없고, mouse_filter가 IGNORE라 아래 타일 클릭을 막지 않는다.
	_sheet_layer = Control.new()
	_sheet_layer.anchor_right = 1.0
	_sheet_layer.anchor_bottom = 1.0
	_sheet_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sheet_layer)

# 선택/잔액/소유목록이 바뀔 때마다 이것만 다시 부른다 — 미리보기와 타일,
# 그리고 열려 있는 팝업만 갈아끼우고 뼈대는 그대로 둔다.
func _refresh_dynamic() -> void:
	UIKit.clear_children(_pix_chip_slot)
	_pix_chip_slot.add_child(UIKit.build_pix_chip(_colors, _pix_balance))

	UIKit.clear_children(_preview_slot)
	_preview_slot.add_child(_build_preview_card())

	UIKit.clear_children(_theme_slot)
	_theme_slot.add_child(_build_theme_tile())

	UIKit.clear_children(_grid)
	for tile in _build_tiles():
		_grid.add_child(tile)

	_refresh_sheet()

func _build_top_bar() -> MarginContainer:
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 20)
	UIKit.apply_safe_top_margin(margin, self)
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
	shop_button.text = "픽 충전"
	shop_button.flat = true
	shop_button.focus_mode = Control.FOCUS_NONE
	shop_button.add_theme_color_override("font_color", _colors.accent)
	shop_button.add_theme_color_override("font_hover_color", _colors.accent)
	shop_button.add_theme_font_size_override("font_size", 14)
	shop_button.pressed.connect(_on_shop_pressed)
	row.add_child(shop_button)

	return margin

# ---------- 미리보기 ----------

# 지금 고른 조합이 실제 게임 보드에서 어떻게 보이는지 바로 확인할 수 있는 작은
# 미리보기. 카드 배경 자체를 고른 배경색으로 칠하고, 칸 세 종류(기본/채우기/
# 비우기)를 전부 보여준다.
func _build_preview_card() -> PanelContainer:
	var bg_preset := CustomizePresets.find(CustomizePresets.BACKGROUNDS, SettingsManager.board_background_id)
	var fill_preset := CustomizePresets.find(CustomizePresets.FILL_COLORS, SettingsManager.fill_color_id)
	var empty_preset := CustomizePresets.find(CustomizePresets.EMPTY_COLORS, SettingsManager.empty_color_id)
	# 범례 글자는 카드 배경(고른 배경색) 위에 얹히므로 text_secondary가 아니라
	# text_primary를 쓴다. text_secondary는 "항상 흰색인 앱 크롬(게임 화면 하단
	# 툴바·난이도 알약) 위의 보조 글자"용이라 어두운 배경 프리셋에서는 여기서
	# 읽히지 않는다 — 두 색의 용도가 다르다.
	var preview_text_secondary := Color(bg_preset["text_primary"])

	var cell_colors := {
		CELL_DEFAULT: Color(bg_preset["cell_default"]),
		CELL_FILLED: Color(fill_preset["color"]),
		CELL_EMPTY: Color(empty_preset["color"]),
	}

	# game.gd의 _refresh_cell()과 같은 규칙: 칸 종류가 기본 글자색을 정하고,
	# 클루 상태(모순/다 씀)가 그 위를 덮어쓴다.
	var default_clue_color: Color = _default_cell_clue_color(bg_preset)
	var base_font := {
		CELL_DEFAULT: default_clue_color,
		CELL_FILLED: Palette.CELL_FILLED_FONT,
		CELL_EMPTY: Palette.CELL_WHITE_FONT,
	}
	var used_clue_color: Color = Color(bg_preset["clue_fully_used"])

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(Color(bg_preset["color"]), 22, _colors.grid_line, 1))

	var inner_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		inner_margin.add_theme_constant_override(side, 18)
	for side in ["margin_top", "margin_bottom"]:
		inner_margin.add_theme_constant_override(side, 14)
	panel.add_child(inner_margin)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 10)
	inner_margin.add_child(vbox)

	# 텍스처 테마(나무/물/메탈)는 실제 게임에서 격자 뒤에 사진이 깔리므로
	# 미리보기에서도 격자 뒤에 같은 사진을 깐다. 모서리 반경을 작게(8) 두는 이유는
	# UIKit.texture_swatch와 같다 — TextureRect는 둥근 모서리로 잘리지 않아서,
	# 반경이 크면 사진의 각진 모서리가 패널 테두리와 어긋나 보인다.
	var board_panel := PanelContainer.new()
	board_panel.clip_contents = true
	board_panel.add_theme_stylebox_override("panel", UIKit.panel_style(Color(bg_preset["color"]), 8, _colors.grid_line, 1))
	var bg_thumb: String = bg_preset.get("thumb", "")
	if bg_thumb != "" and ResourceLoader.exists(bg_thumb):
		var board_texture := TextureRect.new()
		board_texture.texture = load(bg_thumb)
		board_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		board_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		board_texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		board_panel.add_child(board_texture)
	vbox.add_child(board_panel)

	var board_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		board_margin.add_theme_constant_override(side, 10)
	board_panel.add_child(board_margin)

	var center := CenterContainer.new()
	board_margin.add_child(center)

	var grid := GridContainer.new()
	grid.columns = PREVIEW_PATTERN[0].size()
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	center.add_child(grid)

	for row_index in PREVIEW_PATTERN.size():
		var row: Array = PREVIEW_PATTERN[row_index]
		for col_index in row.size():
			var kind: int = row[col_index]
			var cell := PanelContainer.new()
			cell.custom_minimum_size = Vector2(28, 28)
			cell.add_theme_stylebox_override("panel", UIKit.panel_style(cell_colors[kind], 6, _colors.grid_line, 1))

			var overlay: Dictionary = CLUE_OVERLAY.get(Vector2i(col_index, row_index), {})
			if not overlay.is_empty():
				var font_color: Color = base_font[kind]
				match overlay["status"]:
					"danger":
						font_color = _colors.danger
					"used":
						font_color = used_clue_color
				var clue_label := UIKit.styled_label(overlay["text"], font_color, 13)
				clue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				clue_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				clue_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
				cell.add_child(clue_label)

			grid.add_child(cell)

	# 클루 색 규칙 3가지를 기본(미확정) 칸 위에서 나란히 보여준다. 채우기/비우기
	# 칸 위 글자색은 Palette.CELL_FILLED_FONT/CELL_WHITE_FONT로 고정이라
	# 꾸미기로 바꿀 수 없지만, 기본 칸 위 "일반" 색은 여기서 고른 글자색이
	# 그대로 쓰이므로 — 즉 이 줄이 "글자색" 선택의 진짜 미리보기다.
	var legend := HBoxContainer.new()
	legend.alignment = BoxContainer.ALIGNMENT_CENTER
	legend.add_theme_constant_override("separation", 12)
	var legend_specs := [
		{"label": "일반", "text": "2", "color": default_clue_color},
		{"label": "모순", "text": "5", "color": _colors.danger},
		{"label": "다 씀", "text": "1", "color": used_clue_color},
	]
	for spec in legend_specs:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 5)
		item.add_child(_build_clue_legend_swatch(spec["text"], spec["color"], cell_colors[CELL_DEFAULT]))
		var label := UIKit.styled_label(spec["label"], preview_text_secondary, 10)
		label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		item.add_child(label)
		legend.add_child(item)
	vbox.add_child(legend)

	return panel

# 기본(미확정) 칸 위 "일반" 클루 숫자의 색. game.gd의 _apply_customization()과
# 같은 규칙 — "배경에 맞춤"이면 배경 프리셋에 짝지어진 글자색, 아니면 고른 글자색.
func _default_cell_clue_color(bg_preset: Dictionary) -> Color:
	if SettingsManager.font_color_id == "auto":
		return Color(bg_preset["text_primary"])
	return Color(CustomizePresets.find(CustomizePresets.FONT_COLORS, SettingsManager.font_color_id)["color"])

# 작은 칸 미리보기 하나 — 실제 게임 칸과 같은 조합(칸 배경색 + 그 위 클루 글자색).
func _build_clue_legend_swatch(text: String, font_color: Color, bg_color: Color) -> PanelContainer:
	var swatch := PanelContainer.new()
	swatch.custom_minimum_size = Vector2(24, 24)
	swatch.add_theme_stylebox_override("panel", UIKit.panel_style(bg_color, 6, _colors.grid_line, 1))
	var label := UIKit.styled_label(text, font_color, 12)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	swatch.add_child(label)
	return swatch

# ---------- 타일 ----------

# 지금 적용된 조합의 이름. 기본 제공 테마와 정확히 같으면 그 테마 이름,
# 저장해둔 스킨과 같으면 그 스킨 이름, 둘 다 아니면 "직접 조합".
func _current_combo_name() -> String:
	var theme_id := CustomizePresets.current_theme_id()
	if theme_id != "":
		return CustomizePresets.find(CustomizePresets.THEMES, theme_id)["name"]
	for entry in SettingsManager.saved_skins:
		if _skin_matches_current(entry):
			return entry["name"]
	return "직접 조합"

func _skin_matches_current(entry: Dictionary) -> bool:
	return entry["board_background_id"] == SettingsManager.board_background_id \
		and entry["fill_color_id"] == SettingsManager.fill_color_id \
		and entry["empty_color_id"] == SettingsManager.empty_color_id \
		and entry.get("font_color_id", "auto") == SettingsManager.font_color_id

func _build_theme_tile() -> Button:
	var tile := UIKit.build_category_tile(
		_colors, "테마", _current_combo_name(),
		_combo_swatch(SettingsManager.board_background_id, SettingsManager.fill_color_id, SettingsManager.empty_color_id, 40),
		_on_category_pressed.bind("theme")
	)
	# 색 4개를 한 번에 바꾸는 상위 개념이라 전체 폭 + 더 큰 스와치로 나머지
	# 타일들과 구분한다. 높이(108)는 안쪽 내용에 맞춘 값이다 — 타일 내용물은
	# 앵커로 붙어 있어서 버튼의 최소 크기에 반영되지 않으므로, 여기가 내용보다
	# 낮으면 이름 줄이 잘린다(여백 24 + 제목 15 + 간격 6 + 스와치 40 + 간격 6 +
	# 이름 16 = 107).
	tile.custom_minimum_size = Vector2(0, 108)
	return tile

func _combo_swatch(bg_id: String, fill_id: String, empty_id: String, size: int = 34) -> Control:
	var bg_preset := CustomizePresets.find(CustomizePresets.BACKGROUNDS, bg_id)
	return UIKit.theme_swatch(
		_colors,
		bg_preset["color"],
		CustomizePresets.find(CustomizePresets.FILL_COLORS, fill_id)["color"],
		CustomizePresets.find(CustomizePresets.EMPTY_COLORS, empty_id)["color"],
		size,
		bg_preset.get("thumb", "")
	)

func _build_tiles() -> Array:
	var bg_preset := CustomizePresets.find(CustomizePresets.BACKGROUNDS, SettingsManager.board_background_id)
	var fill_preset := CustomizePresets.find(CustomizePresets.FILL_COLORS, SettingsManager.fill_color_id)
	var empty_preset := CustomizePresets.find(CustomizePresets.EMPTY_COLORS, SettingsManager.empty_color_id)
	var font_color_preset := CustomizePresets.find(CustomizePresets.FONT_COLORS, SettingsManager.font_color_id)
	var avatar_preset := CustomizePresets.find(CustomizePresets.AVATAR_COLORS, SettingsManager.avatar_color_id)
	var avatar_icon_preset := CustomizePresets.find(CustomizePresets.AVATAR_ICONS, SettingsManager.avatar_icon_id)
	var font_preset := CustomizePresets.find(CustomizePresets.FONTS, SettingsManager.font_id)
	var bgm_preset := CustomizePresets.find(CustomizePresets.BGM_TRACKS, SettingsManager.bgm_id)

	return [
		UIKit.build_category_tile(_colors, "배경", bg_preset["name"],
			UIKit.background_swatch(_colors, bg_preset), _on_category_pressed.bind("background")),
		UIKit.build_category_tile(_colors, "채우기색", fill_preset["name"],
			UIKit.color_swatch(_colors, fill_preset["color"]), _on_category_pressed.bind("fill")),
		UIKit.build_category_tile(_colors, "비우기색", empty_preset["name"],
			UIKit.color_swatch(_colors, empty_preset["color"]), _on_category_pressed.bind("empty")),
		UIKit.build_category_tile(_colors, "글자색", font_color_preset["name"],
			UIKit.color_swatch(_colors, font_color_preset["color"]), _on_category_pressed.bind("font_color")),
		UIKit.build_category_tile(_colors, "아바타 색", avatar_preset["name"],
			UIKit.color_swatch(_colors, avatar_preset["color"]), _on_category_pressed.bind("avatar_color")),
		UIKit.build_category_tile(_colors, "아바타 아이콘", avatar_icon_preset["name"],
			_avatar_icon_swatch(avatar_icon_preset), _on_category_pressed.bind("avatar_icon")),
		UIKit.build_category_tile(_colors, "폰트", font_preset["name"],
			_font_swatch(font_preset), _on_category_pressed.bind("font")),
		UIKit.build_category_tile(_colors, "배경음악", bgm_preset["name"],
			_bgm_swatch(bgm_preset), _on_category_pressed.bind("bgm")),
	]

func _avatar_icon_swatch(preset: Dictionary) -> Control:
	var icon: String = preset.get("icon", "")
	return UIKit.text_swatch(icon if icon != "" else "가", _colors.text_primary, 22)

func _font_swatch(preset: Dictionary) -> Control:
	return UIKit.text_swatch("가", _colors.text_primary, 22, UIKit.preset_font(preset))

func _bgm_swatch(preset: Dictionary) -> Control:
	return UIKit.text_swatch("✕" if preset["id"] == "none" else "♪", _colors.accent, 20)

# ---------- 선택 팝업 ----------

func _refresh_sheet() -> void:
	# 지우기 전에 현재 스크롤을 기억해둔다.
	if is_instance_valid(_sheet_scroll):
		_sheet_scroll_offset = _sheet_scroll.scroll_vertical
	_sheet_scroll = null
	UIKit.clear_children(_sheet_layer)
	if _open_category == "":
		_sheet_scroll_offset = 0
		return
	_sheet_layer.add_child(_build_sheet())
	if _saving_skin:
		_sheet_layer.add_child(_build_skin_name_modal())
	# 복원은 한 프레임 뒤에. 방금 붙인 내용은 아직 크기가 0이라 지금 값을 넣으면
	# ScrollContainer가 최대 스크롤 범위(=0)로 잘라버린다.
	call_deferred("_restore_sheet_scroll")

func _restore_sheet_scroll() -> void:
	if is_instance_valid(_sheet_scroll):
		_sheet_scroll.scroll_vertical = _sheet_scroll_offset

func _build_sheet() -> Control:
	var spec := _category_spec(_open_category)
	var sheet := UIKit.build_sheet(_colors, spec["title"], _on_sheet_closed)
	var body: VBoxContainer = sheet["body"]
	var footer: VBoxContainer = sheet["footer"]
	_sheet_scroll = sheet["scroll"]

	if _open_category == "theme":
		_fill_theme_body(body)
	else:
		body.add_child(_build_preset_grid(spec["presets"], spec["current_id"], spec["make_swatch"], spec["on_select"]))

	if not _pending_purchase.is_empty():
		footer.add_child(UIKit.build_purchase_confirm_bar(
			_colors, _pending_purchase["name"], int(_pending_purchase["price"]), _pix_balance,
			_on_purchase_confirmed, _on_purchase_cancelled
		))

	return sheet["root"]

# 카테고리 키 하나가 필요로 하는 것들(제목/목록/현재값/스와치 만드는 법/선택
# 콜백)을 한 곳에 모아둔다. 타일과 팝업이 같은 정의를 보게 해서 둘이 어긋나지
# 않게 하는 목적.
func _category_spec(key: String) -> Dictionary:
	match key:
		"background":
			return {"title": "배경", "presets": CustomizePresets.BACKGROUNDS,
				"current_id": SettingsManager.board_background_id,
				"make_swatch": _make_background_swatch, "on_select": _on_background_selected}
		"fill":
			return {"title": "채우기색", "presets": CustomizePresets.FILL_COLORS,
				"current_id": SettingsManager.fill_color_id,
				"make_swatch": _make_color_swatch, "on_select": _on_fill_selected}
		"empty":
			return {"title": "비우기색", "presets": CustomizePresets.EMPTY_COLORS,
				"current_id": SettingsManager.empty_color_id,
				"make_swatch": _make_color_swatch, "on_select": _on_empty_selected}
		"font_color":
			return {"title": "글자색", "presets": CustomizePresets.FONT_COLORS,
				"current_id": SettingsManager.font_color_id,
				"make_swatch": _make_color_swatch, "on_select": _on_font_color_selected}
		"avatar_color":
			return {"title": "아바타 색", "presets": CustomizePresets.AVATAR_COLORS,
				"current_id": SettingsManager.avatar_color_id,
				"make_swatch": _make_color_swatch, "on_select": _on_avatar_selected}
		"avatar_icon":
			return {"title": "아바타 아이콘", "presets": CustomizePresets.AVATAR_ICONS,
				"current_id": SettingsManager.avatar_icon_id,
				"make_swatch": _avatar_icon_swatch, "on_select": _on_avatar_icon_selected}
		"font":
			return {"title": "폰트", "presets": CustomizePresets.FONTS,
				"current_id": SettingsManager.font_id,
				"make_swatch": _font_swatch, "on_select": _on_font_selected}
		"bgm":
			return {"title": "배경음악", "presets": CustomizePresets.BGM_TRACKS,
				"current_id": SettingsManager.bgm_id,
				"make_swatch": _bgm_swatch, "on_select": _on_bgm_selected}
		_:
			return {"title": "테마", "presets": CustomizePresets.THEMES,
				"current_id": CustomizePresets.current_theme_id(),
				"make_swatch": _make_color_swatch, "on_select": Callable()}

func _make_color_swatch(preset: Dictionary) -> Control:
	return UIKit.color_swatch(_colors, preset["color"], 32)

# 배경 카테고리 전용 — 텍스처가 있는 프리셋은 색 원 대신 사진 축소본을 보여준다.
func _make_background_swatch(preset: Dictionary) -> Control:
	return UIKit.background_swatch(_colors, preset, 32)

# 카테고리 하나의 선택지 전부를 3열 그리드로. 잠긴 항목도 색과 이름은 그대로
# 보여준다(어떤 색인지 알아야 사고 싶은지 판단할 수 있으니) — 다만 스와치를
# 흐리게 하고 상태 줄에 자물쇠와 가격을 글자로 적는다.
func _build_preset_grid(presets: Array, current_id: String, make_swatch: Callable, on_select: Callable) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	for preset in presets:
		var selected: bool = preset["id"] == current_id
		var unlocked: bool = CustomizePresets.is_unlocked(preset, _owned_items)
		var status := _preset_status(preset, selected, unlocked)
		grid.add_child(UIKit.build_picker_item(
			_colors, preset["name"], status["text"], status["color"],
			make_swatch.call(preset), selected, not unlocked,
			_on_preset_pressed.bind(preset, on_select)
		))

	return grid

# 항목 아래 상태 줄. 무료 항목은 아무것도 안 적는다(전부 "보유"라고 적으면
# 정작 눈에 띄어야 할 잠금/가격이 묻힌다).
func _preset_status(preset: Dictionary, selected: bool, unlocked: bool) -> Dictionary:
	if selected:
		return {"text": "적용 중", "color": _colors.accent}
	var target := CustomizePresets.purchase_target(preset)
	if int(target["price"]) <= 0:
		return {"text": "", "color": _colors.text_secondary}
	if unlocked:
		return {"text": "보유", "color": _colors.text_secondary}
	return {"text": "🔒 " + UIKit.format_pix(int(target["price"])), "color": _colors.accent}

# ---------- 테마 팝업 ----------

func _fill_theme_body(body: VBoxContainer) -> void:
	body.add_child(UIKit.styled_label("기본 테마", _colors.text_primary, 13))

	var theme_grid := GridContainer.new()
	theme_grid.columns = 3
	theme_grid.add_theme_constant_override("h_separation", 10)
	theme_grid.add_theme_constant_override("v_separation", 10)
	theme_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var current_theme := CustomizePresets.current_theme_id()
	for theme in CustomizePresets.THEMES:
		var selected: bool = theme["id"] == current_theme
		var unlocked: bool = CustomizePresets.is_unlocked(theme, _owned_items)
		var status := _preset_status(theme, selected, unlocked)
		theme_grid.add_child(UIKit.build_picker_item(
			_colors, theme["name"], status["text"], status["color"],
			_combo_swatch(theme["board_background_id"], theme["fill_color_id"], theme["empty_color_id"]),
			selected, not unlocked, _on_theme_pressed.bind(theme)
		))
	body.add_child(theme_grid)

	body.add_child(_build_saved_skins_block())

# 저장해둔 조합. 기본 테마와 필드가 같아서 같은 팝업에 이어 붙인다 — 사용자
# 입장에선 "내가 만든 테마"라 따로 있을 이유가 없다.
func _build_saved_skins_block() -> VBoxContainer:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 10)

	var header := HBoxContainer.new()
	var header_label := UIKit.styled_label("내 스킨", _colors.text_primary, 13)
	header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(header_label)

	if not SettingsManager.saved_skins.is_empty():
		var edit_button := Button.new()
		edit_button.text = "완료" if _deleting_skins else "편집"
		edit_button.flat = true
		edit_button.focus_mode = Control.FOCUS_NONE
		edit_button.add_theme_font_size_override("font_size", 12)
		var edit_color: Color = _colors.danger if _deleting_skins else _colors.text_secondary
		for color_key in ["font_color", "font_hover_color", "font_pressed_color"]:
			edit_button.add_theme_color_override(color_key, edit_color)
		edit_button.pressed.connect(_on_toggle_skin_edit_pressed)
		header.add_child(edit_button)
	block.add_child(header)

	if SettingsManager.saved_skins.is_empty():
		block.add_child(UIKit.styled_label("아직 저장한 조합이 없어요.", _colors.text_secondary, 11))
	else:
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 10)
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for i in SettingsManager.saved_skins.size():
			var entry: Dictionary = SettingsManager.saved_skins[i]
			var selected: bool = _skin_matches_current(entry) and not _deleting_skins
			var status_text := "삭제하려면 탭" if _deleting_skins else ("적용 중" if selected else "")
			var status_color: Color = _colors.danger if _deleting_skins else _colors.accent
			grid.add_child(UIKit.build_picker_item(
				_colors, entry["name"], status_text, status_color,
				_combo_swatch(entry["board_background_id"], entry["fill_color_id"], entry["empty_color_id"]),
				selected, false, _on_skin_pressed.bind(i)
			))
		block.add_child(grid)

	# 이름 입력은 여기(시트 하단)가 아니라 화면 위쪽 모달에서 받는다.
	# 시트는 화면 아래 60%를 덮는데, 안드로이드 키보드가 올라오면 그 영역을 통째로
	# 가려서 **자기가 무엇을 입력하는지 볼 수 없었다.** _build_skin_name_modal() 참고.
	var save_button := Button.new()
	save_button.text = "+ 지금 조합 저장"
	save_button.custom_minimum_size = Vector2(0, UIKit.MIN_TOUCH)
	save_button.focus_mode = Control.FOCUS_NONE
	UIKit.apply_flat_button(save_button, _colors.bg_surface, _colors.text_primary, 12, _colors.grid_line, 1)
	save_button.pressed.connect(_on_save_skin_pressed)
	block.add_child(save_button)

	return block

# 스킨 이름 입력 모달. 화면 **위에서부터 1/3 지점**에 띄운다.
# 안드로이드 키보드는 화면 아래 절반쯤을 덮으므로, 입력창이 그보다 위에 있어야
# 타이핑하는 내용이 보인다. **이 위치를 아래로 내리지 말 것.**
func _build_skin_name_modal() -> Control:
	var root := Control.new()
	root.anchor_right = 1.0
	root.anchor_bottom = 1.0

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.anchor_right = 1.0
	dim.anchor_bottom = 1.0
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)

	# 위쪽 여백을 화면 높이의 1/3로 준 컨테이너 안에 패널을 넣는다. 앵커를 직접
	# 만지는 것보다 이쪽이 높이를 내용에 맡기기 쉽다(SHRINK_BEGIN).
	var holder := MarginContainer.new()
	holder.anchor_right = 1.0
	holder.anchor_bottom = 1.0
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["margin_left", "margin_right"]:
		holder.add_theme_constant_override(side, 20)
	holder.add_theme_constant_override("margin_top", int(get_viewport_rect().size.y / 3.0))
	root.add_child(holder)

	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 16))
	holder.add_child(panel)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 16)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)
	vbox.add_child(UIKit.styled_label("스킨 이름", _colors.text_primary, 15))
	vbox.add_child(_build_skin_name_editor())
	return root

func _build_skin_name_editor() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var line_edit := LineEdit.new()
	line_edit.text = _skin_name_draft
	line_edit.placeholder_text = "스킨 이름"
	line_edit.max_length = 10
	line_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.apply_line_edit_style(line_edit, _colors)
	# 입력 중에 잔액/소유목록 응답이 도착하면 팝업이 통째로 다시 그려지면서 이
	# LineEdit도 새로 만들어진다. 타이핑한 내용을 그때마다 _skin_name_draft에
	# 흘려두지 않으면 그 순간 입력이 통째로 날아간다(다시 그리기 자체는 유발하지
	# 않는다 — 그러면 한 글자 칠 때마다 위젯이 파괴돼서 입력이 아예 안 된다).
	line_edit.text_changed.connect(func(new_text: String) -> void: _skin_name_draft = new_text)
	line_edit.text_submitted.connect(func(_t: String) -> void: _on_confirm_save_skin_pressed(line_edit.text))
	row.add_child(line_edit)
	line_edit.call_deferred("grab_focus")

	var save_button := Button.new()
	save_button.text = "저장"
	save_button.custom_minimum_size = Vector2(64, UIKit.MIN_TOUCH)
	save_button.focus_mode = Control.FOCUS_NONE
	UIKit.apply_flat_button(save_button, _colors.accent, _colors.text_oninverse, 999)
	# .bind(line_edit.text)로 연결하면 "지금 이 순간의 텍스트"가 캡처되는데, 그건
	# 항상 빈 문자열(_skin_name_draft의 초기값)이라 저장 버튼을 눌러도 이름이 빈
	# 값으로 넘어가 스킨이 전혀 저장되지 않았다(엔터로 제출할 때만 정상 동작).
	# 눌린 시점에 읽도록 람다로 감싼다.
	save_button.pressed.connect(func() -> void: _on_confirm_save_skin_pressed(line_edit.text))
	row.add_child(save_button)

	return row

# ---------- 입력 처리 ----------

func _on_category_pressed(key: String) -> void:
	_open_category = key
	_pending_purchase = {}
	_deleting_skins = false
	_refresh_sheet()

func _on_sheet_closed() -> void:
	_open_category = ""
	_pending_purchase = {}
	_saving_skin = false
	_deleting_skins = false
	_refresh_sheet()

# 잠긴 항목이면 곧바로 결제하지 않고 확인 바만 띄운다. 열려 있으면 그대로 적용.
func _on_preset_pressed(preset: Dictionary, on_select: Callable) -> void:
	if CustomizePresets.is_unlocked(preset, _owned_items):
		_pending_purchase = {}
		if on_select.is_valid():
			on_select.call(preset["id"])
		return
	_pending_purchase = CustomizePresets.purchase_target(preset)
	_refresh_sheet()

func _on_theme_pressed(theme: Dictionary) -> void:
	if CustomizePresets.is_unlocked(theme, _owned_items):
		_pending_purchase = {}
		CustomizePresets.apply_theme(theme["id"])
		_refresh_dynamic()
		return
	_pending_purchase = CustomizePresets.purchase_target(theme)
	_refresh_sheet()

func _on_purchase_confirmed() -> void:
	var item_id: String = _pending_purchase["id"]
	_pending_purchase = {}
	_refresh_sheet()
	ShopClient.purchase_item(item_id)

func _on_purchase_cancelled() -> void:
	_pending_purchase = {}
	_refresh_sheet()

func _on_skin_pressed(index: int) -> void:
	if _deleting_skins:
		SettingsManager.delete_saved_skin(index)
		if SettingsManager.saved_skins.is_empty():
			_deleting_skins = false
	else:
		SettingsManager.apply_saved_skin(index)
	_refresh_dynamic()

func _on_toggle_skin_edit_pressed() -> void:
	_deleting_skins = not _deleting_skins
	_refresh_sheet()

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

func _on_font_color_selected(id: String) -> void:
	SettingsManager.font_color_id = id
	SettingsManager.save_settings()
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
	_refresh_sheet()

func _on_confirm_save_skin_pressed(skin_name: String) -> void:
	var trimmed := skin_name.strip_edges()
	if trimmed != "":
		SettingsManager.save_current_skin(trimmed)
	_saving_skin = false
	_refresh_dynamic()

# ---------- 서버 응답 ----------

func _on_owned_items_fetched(items: Array) -> void:
	_owned_items = items
	_refresh_dynamic()

func _on_balance_fetched(balance: int) -> void:
	_pix_balance = balance
	_refresh_dynamic()

func _on_item_purchased(success: bool, item_id: String, already_owned: bool, balance: int, error_code: String) -> void:
	if not success:
		# 잔액 부족과 통신 실패를 구분해서 알려준다 — 예전엔 둘 다 "픽이
		# 부족하거나 구매에 실패했어요"라는 한 문장이라, 다시 시도해야 할지
		# 픽을 충전해야 할지 알 수 없었다.
		UIKit.show_toast(self, _colors, _purchase_error_message(error_code))
		return
	_pix_balance = balance
	if already_owned:
		# 정상 상황(예: 다른 기기에서 이미 샀거나, 네트워크 재시도) — 굳이
		# 실패처럼 보이지 않게 조용히 목록만 최신화한다. 이미 갖고 있던
		# 거라 자동 적용도 하지 않는다(사용자가 지금 딴 색으로 바꿔놨을
		# 수도 있는데 되돌리면 안 되므로).
		if not _owned_items.has(item_id):
			_owned_items.append(item_id)
	elif not _owned_items.has(item_id):
		_owned_items.append(item_id)
		CustomizePresets.apply_purchased_item(item_id)
		UIKit.show_toast(self, _colors, "구매했어요!")
	_refresh_dynamic()

func _purchase_error_message(error_code: String) -> String:
	match error_code:
		"insufficient_balance":
			return "픽이 부족해요. 상점에서 충전할 수 있어요."
		"unknown_item":
			return "지금은 살 수 없는 항목이에요."
		_:
			return "구매에 실패했어요. 잠시 후 다시 시도해주세요."

# ---------- 화면 이동 ----------

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)

func _on_settings_pressed() -> void:
	get_tree().change_scene_to_file(SETTINGS_SCENE)

func _on_shop_pressed() -> void:
	get_tree().change_scene_to_file(SHOP_SCENE)

func _on_leaderboard_pressed() -> void:
	get_tree().change_scene_to_file(LEADERBOARD_SCENE)

# 안드로이드 하드웨어 뒤로가기. project.godot의 quit_on_go_back을 껐기 때문에
# 화면마다 직접 받아야 한다(안 받으면 버튼이 먹통이 된다).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _open_category != "":
			_on_sheet_closed()
		else:
			_on_back_pressed()
