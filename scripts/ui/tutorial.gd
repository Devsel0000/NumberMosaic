extends Control

# main.gd/customize.gd와 같은 방식(코드로 전체 조립 + 상태 바뀌면 통째로 다시
# 그림)으로 작성. 예전엔 "시작하기" 버튼 하나만 덩그러니 있는 씬이라 규칙을
# 아무 것도 안 알려줬고, 팔레트도 안 입혀져서 Godot 기본 회색 배경이 그대로
# 보였다.
#
# 각 페이지는 "작은 격자 그림 + 제목 + 설명" 한 장이다. 실제 게임 화면과 같은
# 색(Palette)과 같은 칸 모양을 써서, 여기서 본 그림이 게임에서 그대로 나오게 한다.

const MAIN_SCENE := "res://scenes/Main.tscn"

const CELL := 30
const CELL_GAP := 4

# 미니 격자 한 칸을 어떻게 그릴지. 문자열 하나로 적어서 페이지 정의가 한눈에
# 들어오게 했다:
#   "."  기본(아직 안 건드린) 칸      "#"  칠한 칸        "_"  지운(하얀) 칸
#   "0".."5"  메모 색(Palette.MEMO_COLORS 인덱스)
# 숫자 단서는 따로 clues 딕셔너리로 얹는다(Vector2i(col, row) -> {text, status}).
const PAGES := [
	{
		"title": "단서 숫자 읽기",
		"body": "단서는 [b]자기 자신을 포함한 주변 9칸[/b] 중 몇 칸을 칠해야 하는지 알려줍니다.",
		"note": "가장자리 칸은 이웃이 적어서 6칸(모서리)이나 4칸(꼭짓점)만 셉니다.",
		"grid": [
			"###",
			".3.",
			"...",
		],
		"clues": {Vector2i(1, 1): {"text": "3", "status": "normal"}},
	},
	{
		"title": "칠하기와 지우기",
		"body": "[b]칠하기[/b]로 정답 칸을 칠하고, [b]지우기[/b]로 정답이 아닌 칸을 지웁니다.",
		"note": "지운 칸은 하얗게 남아서, 이미 확인한 칸과 아직 안 본 칸을 구분할 수 있어요.\n[b]같은 도구로 그 칸을 한 번 더 누르면[/b] 원래 상태로 돌아갑니다 — 따로 지우개 도구가 없어요.",
		"grid": [
			"#_.",
			"_#_",
			".#.",
		],
		"clues": {},
	},
	{
		"title": "메모로 가능성 표시",
		"body": "확실하지 않은 칸은 [b]메모[/b]로 색을 칠해두세요.",
		"note": "6가지 색으로 \"여기 아니면 저기\" 같은 후보를 표시해두면 생각의 폭이 넓어집니다.\n메모도 마찬가지로 [b]같은 색을 다시 누르면 지워집니다.[/b] 메모는 정답 판정에 들어가지 않아요.",
		"grid": [
			"0.1",
			".#.",
			"3.4",
		],
		"clues": {},
	},
	{
		"title": "숫자 색이 알려주는 것",
		"body": "단서 숫자는 상황에 따라 [b]색이 바뀌어[/b] 힌트를 줍니다.",
		"note": "빨간 숫자는 주변 칸이 그 단서와 어긋났다는 뜻이고, 흐린 숫자는 그 단서를 이미 다 활용했다는 뜻이에요.\n도전 모드에서는 실수 5번이면 게임이 끝납니다.",
		"grid": [
			"#3#",
			".2.",
			"#_#",
		],
		"clues": {
			Vector2i(1, 0): {"text": "3", "status": "danger"},
			Vector2i(1, 1): {"text": "2", "status": "used"},
		},
	},
	# 핀치 줌·팬은 구현돼 있었지만 어디에도 안내가 없어서 아무도 몰랐다. 20x20은
	# 기본 배율에서 칸이 작아 이걸 모르면 조작이 힘들다. 되돌리는 방법은
	# game.gd의 _input(최소 배율에서 손을 떼면 1배율·원위치로 스냅)과 맞춰 적었다 —
	# 그쪽 동작을 바꾸면 이 문구도 같이 고칠 것.
	{
		"title": "확대와 이동",
		"body": "큰 판은 [b]두 손가락으로 벌려[/b] 확대하고, 두 손가락을 댄 채 움직여 옮길 수 있어요.",
		"note": "[b]끝까지 오므렸다가 손을 떼면[/b] 원래 크기와 위치로 돌아옵니다.",
		"grid": [
			"#.#",
			".#.",
			"#.#",
		],
		"clues": {},
	},
	# 힌트 3종은 게임 화면에서 버튼의 툴팁으로만 설명돼 있었는데, 안드로이드
	# 터치 환경에서는 툴팁이 아예 뜨지 않아 사실상 아무 설명이 없었다. 가격은
	# 여기 적지 않는다 — 버튼에 이미 적혀 있고, CustomizePresets.HINTS와 서버
	# 가격표가 바뀔 때 이 문구까지 같이 고쳐야 하는 중복을 만들지 않기 위함.
	{
		"title": "막히면 힌트",
		"body": "풀다 막히면 게임 화면의 [b]힌트[/b] 버튼으로 픽을 써서 도움을 받을 수 있어요.",
		"note": "[b]한 칸 보기[/b]는 고른 칸 하나를, [b]단서 하나 보기[/b]는 고른 단서의 주변 9칸을 정답대로 채웁니다. [b]단서 추가[/b]는 숨어 있던 단서 숫자를 보여줘요.\n가격은 버튼에 적혀 있고, 데일리 퍼즐에서는 힌트를 쓸 수 없습니다.",
		"grid": [
			"#_#",
			"_#_",
			"#_#",
		],
		"clues": {Vector2i(1, 1): {"text": "5", "status": "normal"}},
	},
]

var _colors: Dictionary
var _page: int = 0

func _ready() -> void:
	_colors = Palette.current()
	_refresh()

func _refresh() -> void:
	UIKit.clear_children(self)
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
		margin.add_theme_constant_override(side, 24)
	UIKit.apply_safe_top_margin(margin, self)
	margin.add_theme_constant_override("margin_bottom", 24)
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(margin)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 16)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(content)

	# 마지막 장을 빼고는 "건너뛰기"를 둔다 — 이미 규칙을 아는 사람이 매번
	# 전부 넘길 필요는 없다.
	var skip_row := HBoxContainer.new()
	skip_row.alignment = BoxContainer.ALIGNMENT_END
	var skip_button := Button.new()
	skip_button.text = "건너뛰기"
	skip_button.flat = true
	skip_button.focus_mode = Control.FOCUS_NONE
	skip_button.add_theme_color_override("font_color", _colors.text_secondary)
	skip_button.add_theme_color_override("font_hover_color", _colors.accent)
	skip_button.add_theme_font_size_override("font_size", 13)
	skip_button.visible = _page < PAGES.size() - 1
	skip_button.pressed.connect(_on_finish_pressed)
	skip_row.add_child(skip_button)
	content.add_child(skip_row)

	content.add_child(UIKit.spacer())

	var page: Dictionary = PAGES[_page]

	var grid_center := CenterContainer.new()
	grid_center.add_child(_build_mini_grid(page))
	content.add_child(grid_center)

	content.add_child(UIKit.spacer(8))

	var title := UIKit.styled_label(page["title"], _colors.text_primary, 20)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)

	# 본문은 [b] 강조를 쓰려고 RichTextLabel을 쓴다. 자동 줄바꿈 라벨은 폭을
	# 명시해줘야 세로로 접히지 않는다(UIKit.show_toast의 주석과 같은 이유).
	content.add_child(_build_body_text(page["body"], _colors.text_primary, 14))
	content.add_child(_build_body_text(page["note"], _colors.text_secondary, 12))

	content.add_child(UIKit.spacer())

	content.add_child(_build_page_dots())

	var next_button := Button.new()
	next_button.text = "시작하기" if _page == PAGES.size() - 1 else "다음"
	next_button.custom_minimum_size = Vector2(0, 48)
	next_button.focus_mode = Control.FOCUS_NONE
	UIKit.apply_flat_button(next_button, _colors.accent, _colors.text_oninverse, 999)
	next_button.pressed.connect(_on_next_pressed)
	content.add_child(next_button)

func _build_body_text(text: String, color: Color, font_size: int) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.text = "[center]%s[/center]" % text
	label.fit_content = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(260, 0)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_color_override("default_color", color)
	label.add_theme_font_size_override("normal_font_size", font_size)
	label.add_theme_font_size_override("bold_font_size", font_size)
	return label

# 실제 게임 화면(game.gd의 _refresh_cell)과 같은 규칙으로 칸과 숫자를 그린다.
func _build_mini_grid(page: Dictionary) -> GridContainer:
	var rows: Array = page["grid"]
	var clues: Dictionary = page["clues"]

	var grid := GridContainer.new()
	grid.columns = String(rows[0]).length()
	grid.add_theme_constant_override("h_separation", CELL_GAP)
	grid.add_theme_constant_override("v_separation", CELL_GAP)

	for row_index in rows.size():
		var row: String = rows[row_index]
		for col_index in row.length():
			grid.add_child(_build_mini_cell(row[col_index], clues.get(Vector2i(col_index, row_index), {})))
	return grid

func _build_mini_cell(symbol: String, clue: Dictionary) -> PanelContainer:
	var cell_color: Color = _colors.cell_default
	var font_color: Color = _colors.text_primary
	match symbol:
		"#":
			cell_color = _colors.cell_filled
			font_color = Palette.CELL_FILLED_FONT
		"_":
			cell_color = _colors.cell_white
			font_color = Palette.CELL_WHITE_FONT
		_:
			# 숫자면 메모 색 인덱스로 취급한다("."는 기본 칸).
			if symbol.is_valid_int():
				cell_color = Palette.MEMO_COLORS[int(symbol) % Palette.MEMO_COLORS.size()]
				font_color = Palette.CELL_WHITE_FONT

	var cell := PanelContainer.new()
	cell.custom_minimum_size = Vector2(CELL, CELL)
	cell.add_theme_stylebox_override("panel", UIKit.panel_style(cell_color, 4, _colors.grid_line, 1))

	if not clue.is_empty():
		match clue.get("status", "normal"):
			"danger":
				font_color = _colors.danger
			"used":
				font_color = _colors.clue_fully_used
		var label := UIKit.styled_label(String(clue["text"]), font_color, 14)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(label)

	return cell

func _build_page_dots() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	for i in PAGES.size():
		var dot := PanelContainer.new()
		dot.custom_minimum_size = Vector2(7, 7)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var color: Color = _colors.accent if i == _page else _colors.grid_line
		dot.add_theme_stylebox_override("panel", UIKit.panel_style(color, 999))
		row.add_child(dot)
	return row

func _on_next_pressed() -> void:
	if _page < PAGES.size() - 1:
		_page += 1
		_refresh()
	else:
		_on_finish_pressed()

func _on_finish_pressed() -> void:
	SettingsManager.tutorial_completed = true
	SettingsManager.save_settings()
	get_tree().change_scene_to_file(MAIN_SCENE)

# 안드로이드 하드웨어 뒤로가기. project.godot의 quit_on_go_back을 껐기 때문에
# 화면마다 직접 받아야 한다(안 받으면 버튼이 먹통이 된다).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _page > 0:
			_page -= 1
			_refresh()
		else:
			_on_finish_pressed()
