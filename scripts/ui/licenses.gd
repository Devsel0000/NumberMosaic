extends Control

# 오픈소스 라이선스 고지 화면(설정 → 오픈소스 라이선스).
#
# MIT·OFL은 "배포물에 저작권 표시와 라이선스 전문을 포함할 것"을 조건으로 한다.
# THIRD_PARTY_NOTICES.md는 개발자용 메모(리스크 판단 등)가 섞여 있고 .md는 내보내기에
# 들어가지도 않아서, 사용자에게 보여줄 고지는 따로 둔다:
#   - 우리가 넣은 것(퍼즐 규칙 출처·플러그인·글꼴·음원)은
#     res://assets/legal/open_source_licenses.txt
#     ⚠️ .txt는 Godot 리소스가 아니라 기본 내보내기에서 빠진다. export_presets.cfg의
#     include_filter에 "assets/legal/*"가 있어야 한다 — 지우면 APK에서 이 화면이 빈다.
#   - Godot 엔진과 엔진에 들어 있는 서드파티(FreeType 등)는 Engine API로 읽는다.
#     엔진을 올리면 목록도 저절로 따라가므로 손으로 옮겨 적지 않는다.
#
# 섹션은 접힌 채로 시작하고, 펼칠 때 처음 한 번만 본문 Label을 만든다. 엔진 쪽
# 전문을 다 합치면 수천 줄이라 처음부터 전부 그리면 화면 진입이 느려진다.
# 펼치고 접을 때 화면을 다시 조립하지 않는다(스크롤 위치 유지 — CLAUDE.md).

const SETTINGS_SCENE := "res://scenes/Settings.tscn"
const NOTICE_PATH := "res://assets/legal/open_source_licenses.txt"
const SECTION_MARK := "==="

var _colors: Dictionary

func _ready() -> void:
	_colors = Palette.current()
	_build_shell()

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

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UIKit.hide_scrollbars(scroll)
	root.add_child(scroll)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 20)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 20)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(content)

	var intro := UIKit.styled_label("이 앱은 아래 오픈소스 소프트웨어와 자료를 사용합니다. 항목을 누르면 저작권 표시와 라이선스 전문을 볼 수 있습니다.", _colors.text_secondary, 12)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(intro)

	var notices := _read_notice_sections()
	if notices.is_empty():
		# 파일이 APK에 안 들어갔을 때(include_filter 누락). 빈 화면 대신 사실을 적는다.
		var missing := UIKit.styled_label("고지 파일을 읽지 못했습니다.", _colors.danger, 12)
		content.add_child(missing)
	for section: Dictionary in notices:
		content.add_child(_build_section(section["title"], _reflow.bind(String(section["body"]))))

	content.add_child(_build_section("Godot Engine (MIT)", _godot_license_text))
	content.add_child(_build_section("Godot Engine에 포함된 구성요소", _godot_components_text))
	var license_info: Dictionary = Engine.get_license_info()
	var license_names: Array = license_info.keys()
	license_names.sort()
	for license_name: String in license_names:
		var text: String = license_info[license_name]
		content.add_child(_build_section("라이선스 전문 — %s" % license_name, _reflow.bind(text)))

func _build_top_bar() -> MarginContainer:
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 12)
	UIKit.apply_safe_top_margin(margin, self)
	margin.add_theme_constant_override("margin_bottom", 8)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	margin.add_child(row)

	var back_button := Button.new()
	back_button.text = "←"
	back_button.flat = true
	back_button.custom_minimum_size = Vector2(UIKit.MIN_TOUCH, UIKit.MIN_TOUCH)
	back_button.focus_mode = Control.FOCUS_NONE
	back_button.add_theme_color_override("font_color", _colors.text_primary)
	back_button.add_theme_color_override("font_hover_color", _colors.accent)
	back_button.add_theme_font_size_override("font_size", 20)
	UIKit.pin_default_font(back_button)
	back_button.pressed.connect(_on_back_pressed)
	row.add_child(back_button)

	var title := UIKit.styled_label("오픈소스 라이선스", _colors.text_primary, 20)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(title)

	return margin

# 접히는 섹션 하나. body_source는 펼칠 때 처음 한 번만 불러 본문을 만든다.
func _build_section(title: String, body_source: Callable) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 16))

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	panel.add_child(column)

	# 버튼 안의 내용물은 앵커로 붙여서 버튼 최소 크기에 반영되지 않는다(CLAUDE.md).
	# 그래서 제목은 한 줄로 두고(길면 말줄임) 버튼 높이 MIN_TOUCH 안에 들어가게 한다.
	var header := Button.new()
	header.focus_mode = Control.FOCUS_NONE
	header.custom_minimum_size = Vector2(0, UIKit.MIN_TOUCH)
	UIKit.apply_flat_button(header, Color(0, 0, 0, 0), _colors.text_primary, 16)
	column.add_child(header)

	var header_margin := MarginContainer.new()
	header_margin.anchor_right = 1.0
	header_margin.anchor_bottom = 1.0
	header_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["margin_left", "margin_right"]:
		header_margin.add_theme_constant_override(side, 16)
	header.add_child(header_margin)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 8)
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_margin.add_child(header_row)

	var title_label := UIKit.styled_label(title, _colors.text_primary, 13)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_child(title_label)

	var arrow := UIKit.styled_label("▶", _colors.text_secondary, 11)
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.pin_default_font(arrow)
	header_row.add_child(arrow)

	var body_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		body_margin.add_theme_constant_override(side, 16)
	body_margin.add_theme_constant_override("margin_bottom", 14)
	body_margin.visible = false
	column.add_child(body_margin)

	header.pressed.connect(func() -> void:
		if body_margin.get_child_count() == 0:
			var body := UIKit.styled_label(body_source.call(), _colors.text_secondary, 11)
			body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			body.custom_minimum_size = Vector2(200, 0)
			body_margin.add_child(body)
		body_margin.visible = not body_margin.visible
		arrow.text = "▼" if body_margin.visible else "▶"
	)
	return panel

# "=== 제목 ===" 줄로 나뉜 고지 파일을 [{title, body}]로 읽는다.
func _read_notice_sections() -> Array[Dictionary]:
	var sections: Array[Dictionary] = []
	var file := FileAccess.open(NOTICE_PATH, FileAccess.READ)
	if file == null:
		push_warning("licenses: %s를 열 수 없습니다 (%s)" % [NOTICE_PATH, error_string(FileAccess.get_open_error())])
		return sections
	var current: Dictionary = {}
	while not file.eof_reached():
		var line := file.get_line()
		if line.begins_with(SECTION_MARK) and line.ends_with(SECTION_MARK) and line.length() > SECTION_MARK.length() * 2:
			current = {"title": line.trim_prefix(SECTION_MARK).trim_suffix(SECTION_MARK).strip_edges(), "body": ""}
			sections.append(current)
		elif not current.is_empty():
			current["body"] = String(current["body"]) + line + "\n"
	file.close()
	return sections

# 라이선스 원문은 70자쯤에서 줄을 강제로 끊어 두어서, 폭 344짜리 화면에서는 줄마다
# 한 번씩 더 접혀 들쭉날쭉해진다. 문단(빈 줄) 안의 줄바꿈만 공백으로 이어 붙인다.
# 글자 자체는 바꾸지 않는다. "-----" 같은 장식 줄만 뺀다.
func _reflow(text: String) -> String:
	var paragraphs: PackedStringArray = []
	for paragraph: String in text.strip_edges().split("\n\n"):
		var words: PackedStringArray = []
		for line: String in paragraph.split("\n"):
			var stripped := line.strip_edges()
			if stripped == "" or stripped.replace("-", "") == "":
				continue
			words.append(stripped)
		if not words.is_empty():
			paragraphs.append(" ".join(words))
	return "\n\n".join(paragraphs)

func _godot_license_text() -> String:
	return "%s\n\nhttps://godotengine.org/license" % _reflow(Engine.get_license_text())

# Engine.get_copyright_info()는 [{name, parts: [{files, copyright, license}]}]다.
func _godot_components_text() -> String:
	var lines: PackedStringArray = []
	for component: Dictionary in Engine.get_copyright_info():
		var parts: Array = component.get("parts", [])
		for part: Dictionary in parts:
			var holders: PackedStringArray = []
			for holder: String in part.get("copyright", []):
				holders.append("© " + holder)
			lines.append("%s — %s\n%s" % [component.get("name", ""), part.get("license", ""), "\n".join(holders)])
	return "\n\n".join(lines)

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file(SETTINGS_SCENE)

# 안드로이드 하드웨어 뒤로가기(project.godot의 quit_on_go_back이 꺼져 있다).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_back_pressed()
