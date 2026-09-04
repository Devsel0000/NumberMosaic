class_name UIKit
extends RefCounted

# 목업 카드/버튼 스타일(둥근 모서리 StyleBoxFlat)을 코드로 만들 때 반복되는 부분을
# 모아둔 헬퍼. game.gd가 이미 하던 "Button + StyleBoxFlat override" 패턴을 화면
# 전체로 재사용하기 위한 것.

static func panel_style(bg: Color, radius: int = 16, border_color: Color = Color(0, 0, 0, 0), border_width: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(radius)
	if border_width > 0:
		style.set_border_width_all(border_width)
		style.border_color = border_color
	return style

static func apply_flat_button(button: Button, bg: Color, font_color: Color, radius: int = 16, border_color: Color = Color(0, 0, 0, 0), border_width: int = 0) -> void:
	var style := panel_style(bg, radius, border_color, border_width)
	# "hover_pressed"가 빠지면 이미 선택된(toggle pressed) 버튼에 마우스를 올렸을 때
	# 엔진 기본 테마의 스타일이 잠깐 비쳐 보인다(데스크톱 마우스에서만 눈에 띔).
	for style_key in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(style_key, style)
	for color_key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		button.add_theme_color_override(color_key, font_color)

static func styled_label(text: String, color: Color, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	return label

# 화살표/연필/x 같은 "아이콘 대용 글자"는 사용자가 고른 커스텀 폰트(꾸미기)에
# 없는 경우가 많아서(예: 세리프/필기체 폰트엔 ▸▾✎✕ 글리프가 아예 없음) 빈
# 네모(tofu)로 깨진다. 이 글자들을 쓰는 Control은 항상 엔진 기본 폰트로
# 고정해서, 사용자가 어떤 폰트를 고르든 아이콘만큼은 깨지지 않게 한다.
static func pin_default_font(control: Control) -> void:
	control.add_theme_font_override("font", ThemeDB.fallback_font)

# 상태가 바뀔 때마다 화면을 통째로 다시 그리는 패턴에서 옛 자식들을 치운다.
#
# queue_free()만 부르면 실제 삭제가 프레임 끝으로 미뤄져서, 그 사이 새로 만든
# UI와 옛 UI가 한 프레임 동안 겹쳐 그려진다(전부 전체 화면 앵커라 깜빡임으로
# 보였다). remove_child()로 트리에서 먼저 떼고 나서 free를 예약하면 그 프레임에
# 이미 안 그려진다.
#
# keep에 넘긴 노드는 남긴다 — 토스트 레이어처럼 다시 그리기와 무관하게 살아
# 있어야 하는 것들.
static func clear_children(node: Node, keep: Node = null) -> void:
	for child in node.get_children():
		if child == keep:
			continue
		node.remove_child(child)
		child.queue_free()

# 화면 하단에 잠깐 떠올랐다 사라지는 알림.
#
# 주의: 상태가 바뀔 때마다 자식을 전부 지우고 다시 그리는 화면에서는 토스트를
# 그 화면에 직접 붙이면 안 된다 — 띄우자마자 다시 그리기에 휩쓸려 사라진다.
# 그런 화면은 CanvasLayer를 하나 만들어 두고(clear_children의 keep으로 보호)
# 그걸 parent로 넘긴다.
# 짧은 문구(대부분의 토스트)는 알약처럼 내용에 딱 맞게 좁고, 화면 폭을 넘어갈
# 만큼 긴 문구만 이 폭에서 줄바꿈한다.
const TOAST_MAX_WIDTH := 320.0

static func show_toast(
	parent: Node,
	colors: Dictionary,
	text: String,
	seconds: float = 1.6,
	bottom_offset: float = 90.0,
	bg: Variant = null
) -> void:
	var toast := PanelContainer.new()
	var bg_color: Color = bg if bg != null else colors.bg_inverse
	toast.add_theme_stylebox_override("panel", panel_style(bg_color, 999))
	toast.anchor_left = 0.5
	toast.anchor_right = 0.5
	toast.anchor_top = 1.0
	toast.anchor_bottom = 1.0
	# top/bottom을 같은 값으로 둬서(높이 0인 앵커) grow_vertical이 실제 내용
	# 높이만큼 위로 자라게 한다 — 예전엔 top/bottom을 서로 다른 값(50px 차이)으로
	# 고정해서 높이가 항상 정확히 50px이었다. 한 줄일 땐 우연히 맞았지만, 줄바꿈이
	# 켜지는 긴 문구는 그 안에 안 들어가고 위아래로 잘렸을 것이다.
	toast.offset_top = -bottom_offset
	toast.offset_bottom = -bottom_offset
	toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 16)
	for side in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 10)
	toast.add_child(margin)

	var label := styled_label(text, colors.text_oninverse, 12)
	# 자동 줄바꿈 Label의 최소 폭은 사실상 0이다(얼마든지 좁게 접을 수 있다는
	# 뜻이라서) — 위 앵커 설정(가로 폭을 label의 최소 크기에 맞춰 좌우로 자라게
	# 함)과 만나면 "잡아줄 가로 폭이 없다"는 이유로 짧은 문구까지 한 글자씩
	# 세로로 쌓여 나온다("픽 10개 획득!"이 세로로 깨져 보인 원인). 그래서 항상
	# 켜두는 대신, 실제로 화면 폭을 넘어갈 만큼 긴 문구일 때만 켜고 그때는
	# custom_minimum_size로 폭을 직접 못박아 자동 줄바꿈이 기댈 기준을 준다.
	var natural_width: float = ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	if natural_width > TOAST_MAX_WIDTH:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.custom_minimum_size = Vector2(TOAST_MAX_WIDTH, 0)
	margin.add_child(label)

	parent.add_child(toast)
	await parent.get_tree().create_timer(seconds).timeout
	if is_instance_valid(toast):
		toast.queue_free()

# 지금 갖고 있는 픽을 보여주는 작은 알약. 픽을 쓸 수 있는 화면(홈/꾸미기/
# 상점/게임)이 전부 같은 모양으로 쓴다.
#
# balance가 음수면 "아직 못 받아왔다"는 뜻이라 숫자 대신 —를 보여준다. 0으로
# 보여주면 "픽이 없다"는 거짓말이 되고(이 프로젝트 기조상 안 됨), 아예 숨기면
# 잔액이 도착할 때 옆 요소들이 밀리며 레이아웃이 튄다 — 자리는 잡아두되
# 값만 비워두는 쪽이 둘 다 피한다.
static func build_pix_chip(colors: Dictionary, balance: int, font_size: int = 14) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", panel_style(colors.bg_surface, 999, colors.grid_line, 1))
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 10)
	for side in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 5)
	chip.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	margin.add_child(row)

	# ◆는 사용자가 고른 커스텀 폰트(꾸미기)에 없을 수 있어 항상 엔진 기본 폰트로
	# 고정한다 — pin_default_font를 안 걸면 폰트에 따라 빈 네모로 깨진다.
	var icon := styled_label("◆", colors.accent, font_size)
	pin_default_font(icon)
	row.add_child(icon)

	row.add_child(styled_label("—" if balance < 0 else _format_thousands(balance), colors.text_primary, font_size))
	return chip

# 1234 -> "1,234". 픽 개수가 네 자리를 넘어가면 한눈에 안 읽혀서 끊어준다.
static func _format_thousands(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	var count := 0
	for i in range(digits.length() - 1, -1, -1):
		out = digits[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return ("-" if value < 0 else "") + out

static func spacer(min_height: float = 0.0, min_width: float = 0.0) -> Control:
	var control := Control.new()
	control.custom_minimum_size = Vector2(min_width, min_height)
	control.size_flags_vertical = Control.SIZE_EXPAND_FILL if min_height == 0.0 else 0
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL if min_width == 0.0 else 0
	return control

# 아직 못 산 프리미엄 스와치 위에 얹는 반투명 막 + 자물쇠. 스와치/아이콘
# 카테고리 둘 다에서 재사용한다.
static func _add_lock_overlay(button: Button) -> void:
	var lock_overlay := PanelContainer.new()
	lock_overlay.anchor_right = 1.0
	lock_overlay.anchor_bottom = 1.0
	lock_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock_overlay.add_theme_stylebox_override("panel", panel_style(Color(0, 0, 0, 0.45), 999))
	var lock_center := CenterContainer.new()
	lock_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock_overlay.add_child(lock_center)
	var lock_label := styled_label("🔒", Color(1, 1, 1, 0.9), 13)
	lock_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pin_default_font(lock_label)
	lock_center.add_child(lock_label)
	button.add_child(lock_overlay)

# 상점/꾸미기 화면이 같이 쓰는 "카테고리 이름 + 가로 스크롤 스와치 + 구분선" 한
# 묶음. on_select(preset_id: String)는 무료 스와치(또는 이미 산 프리미엄
# 스와치)를 탭했을 때, on_purchase(preset_id: String, price: int)는 아직 못 산
# 프리미엄 스와치를 탭했을 때 호출된다 — 값을 안 넘기면(price 필드가 없거나 0)
# 전부 무료 취급이라 예전 호출부(꾸미기 이전 화면들)도 그대로 동작한다.
static func build_swatch_category(
	colors: Dictionary, title: String, presets: Array, current_id: String, on_select: Callable,
	swatch_size: int = 44, owned_items: Array = [], on_purchase: Callable = Callable()
) -> VBoxContainer:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 10)

	block.add_child(styled_label(title, colors.text_primary, 14))

	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, swatch_size + 4)
	block.add_child(scroll)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	scroll.add_child(row)
	for preset in presets:
		var price: int = preset.get("price", 0)
		var locked: bool = price > 0 and not owned_items.has(preset["id"])

		var button := Button.new()
		button.custom_minimum_size = Vector2(swatch_size, swatch_size)
		button.focus_mode = Control.FOCUS_NONE
		var selected: bool = preset["id"] == current_id
		apply_flat_button(button, Color(preset["color"]), Color(0, 0, 0, 0), 999, colors.accent if selected else colors.grid_line, 2 if selected else 1)

		if locked:
			# 스와치 색 자체는 그대로 보여준다(어떤 색인지는 미리 알아야 사고
			# 싶은지 판단할 수 있으니) — 그 위에 자물쇠만 얹어서 "아직 못 씀"을
			# 표시하고, 탭하면 선택이 아니라 구매를 시도한다.
			button.tooltip_text = "%s — %d픽으로 구매" % [preset["name"], price]
			_add_lock_overlay(button)
			if on_purchase.is_valid():
				button.pressed.connect(on_purchase.bind(preset["id"], price))
		else:
			button.tooltip_text = preset["name"]
			button.pressed.connect(on_select.bind(preset["id"]))

		row.add_child(button)

	var divider := ColorRect.new()
	divider.color = colors.grid_line
	divider.custom_minimum_size = Vector2(0, 1)
	block.add_child(divider)
	block.add_child(spacer(14))
	return block

# build_swatch_category와 같은 뼈대인데, 스와치가 색 원이 아니라 글자/이모지
# 하나가 보이는 버전(아바타 아이콘 선택용). preset은 "icon"(이모지 문자, 빈
# 문자열이면 이름 첫 글자로 대체) 필드를 쓴다.
static func build_icon_category(
	colors: Dictionary, title: String, presets: Array, current_id: String, on_select: Callable,
	owned_items: Array = [], on_purchase: Callable = Callable()
) -> VBoxContainer:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 10)
	block.add_child(styled_label(title, colors.text_primary, 14))

	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 52)
	block.add_child(scroll)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	scroll.add_child(row)
	for preset in presets:
		var price: int = preset.get("price", 0)
		var locked: bool = price > 0 and not owned_items.has(preset["id"])
		var selected: bool = preset["id"] == current_id

		var button := Button.new()
		var icon_text: String = preset.get("icon", "")
		button.text = icon_text if icon_text != "" else String(preset["name"]).substr(0, 1)
		button.custom_minimum_size = Vector2(48, 48)
		button.focus_mode = Control.FOCUS_NONE
		# 이모지는 커스텀 폰트(꾸미기)에 없는 경우가 많아 항상 엔진 기본 폰트로.
		pin_default_font(button)
		apply_flat_button(button, colors.bg_surface, colors.text_primary, 14, colors.accent if selected else colors.grid_line, 2 if selected else 1)

		if locked:
			button.tooltip_text = "%s — %d픽으로 구매" % [preset["name"], price]
			_add_lock_overlay(button)
			if on_purchase.is_valid():
				button.pressed.connect(on_purchase.bind(preset["id"], price))
		else:
			button.tooltip_text = preset["name"]
			button.pressed.connect(on_select.bind(preset["id"]))

		row.add_child(button)

	var divider := ColorRect.new()
	divider.color = colors.grid_line
	divider.custom_minimum_size = Vector2(0, 1)
	block.add_child(divider)
	block.add_child(spacer(14))
	return block

# 메인/설정/꾸미기/상점이 전부 같이 쓰는 하단 탭바(꾸미기/홈/설정). active_tab은
# "customize"/"home"/"settings" 중 하나 — 상점처럼 탭에 없는 화면은 자기가
# 속한 흐름(꾸미기)을 active로 표시한다. 각 on_* 콜백은 Callable()(무효)이면
# 그 탭은 눌러도 아무 일 없다(자기 자신 탭).
static func build_bottom_tab_bar(colors: Dictionary, active_tab: String, on_customize: Callable, on_home: Callable, on_settings: Callable) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := panel_style(colors.bg_surface, 0)
	style.border_width_top = 1
	style.border_color = colors.grid_line
	panel.add_theme_stylebox_override("panel", style)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 22)
	panel.add_child(margin)

	var row := HBoxContainer.new()
	margin.add_child(row)
	row.add_child(_build_tab_item(colors, "꾸미기", active_tab == "customize", on_customize))
	row.add_child(_build_tab_item(colors, "홈", active_tab == "home", on_home))
	row.add_child(_build_tab_item(colors, "설정", active_tab == "settings", on_settings))

	return panel

static func _build_tab_item(colors: Dictionary, label_text: String, active: bool, callback: Callable) -> Button:
	var button := Button.new()
	button.text = label_text
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var color: Color = colors.accent if active else colors.text_secondary
	for color_key in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(color_key, color)
	if callback.is_valid():
		button.pressed.connect(callback)
	return button

# "기본" 프리셋(file == "")에서 null을 돌려주면 그 스와치엔 폰트 오버라이드가
# 안 걸려서, 지금 앱 전체에 적용 중인 폰트를 그대로 상속해버린다(즉 "기본"
# 미리보기가 항상 "현재 선택된 폰트"처럼 보이는 버그로 이어짐). ThemeDB.fallback_font
# (엔진 진짜 기본 폰트)를 명시적으로 돌려줘서 항상 진짜 "기본"을 보여주게 한다.
static func _load_preset_font(preset: Dictionary) -> Font:
	var file: String = preset["file"]
	if file == "":
		return ThemeDB.fallback_font
	var path := "res://assets/fonts/%s" % file
	if not ResourceLoader.exists(path):
		return null
	return load(path)

# build_swatch_category와 같은 뼈대(제목 + 가로 스크롤 + 구분선)인데, 스와치가
# 색상 원이 아니라 "가나다" 글자 미리보기 사각형인 버전(폰트 선택용).
static func build_font_category(colors: Dictionary, title: String, presets: Array, current_id: String, on_select: Callable) -> VBoxContainer:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 10)
	block.add_child(styled_label(title, colors.text_primary, 14))

	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 52)
	block.add_child(scroll)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	scroll.add_child(row)
	for preset in presets:
		var selected: bool = preset["id"] == current_id
		var button := Button.new()
		button.custom_minimum_size = Vector2(66, 48)
		button.focus_mode = Control.FOCUS_NONE
		button.text = "가나다"
		button.tooltip_text = preset["name"]
		apply_flat_button(button, colors.bg_surface, colors.text_primary, 12, colors.accent if selected else colors.grid_line, 2 if selected else 1)
		# 스와치마다 실제 그 폰트로 미리보기를 그려야 의미가 있다 — 안 그러면
		# 전부 지금 적용 중인 폰트로만 보여서 뭘 고르는지 알 수 없다. 파일이
		# 있을 때만 오버라이드하고, 없으면(예: "기본") 엔진 기본 폰트 그대로.
		var font := _load_preset_font(preset)
		if font != null:
			button.add_theme_font_override("font", font)
		button.pressed.connect(on_select.bind(preset["id"]))
		row.add_child(button)

	var divider := ColorRect.new()
	divider.color = colors.grid_line
	divider.custom_minimum_size = Vector2(0, 1)
	block.add_child(divider)
	block.add_child(spacer(14))
	return block

# build_swatch_category와 같은 뼈대인데, 스와치가 원형 아이콘 버튼 대신 곡
# 제목이 보이는 가로 카드 한 줄씩인 버전(배경음악 선택용). 예전엔 44x44 원형
# 아이콘만 있어서 곡 이름이 하나도 안 보였다 — 지금은 세로로 쌓는 카드 목록으로
# 바꿔서 이름이 항상 보인다. "끄기" 항목은 ✕ 아이콘으로 구분한다.
static func build_bgm_category(colors: Dictionary, title: String, presets: Array, current_id: String, on_select: Callable) -> VBoxContainer:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 10)
	block.add_child(styled_label(title, colors.text_primary, 14))

	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	block.add_child(list)

	for preset in presets:
		var selected: bool = preset["id"] == current_id
		var button := Button.new()
		button.custom_minimum_size = Vector2(0, 52)
		button.focus_mode = Control.FOCUS_NONE
		apply_flat_button(button, colors.bg_surface, colors.text_primary, 14, colors.accent if selected else colors.grid_line, 2 if selected else 1)
		button.pressed.connect(on_select.bind(preset["id"]))

		var inner_margin := MarginContainer.new()
		inner_margin.anchor_right = 1.0
		inner_margin.anchor_bottom = 1.0
		inner_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for side in ["margin_left", "margin_right"]:
			inner_margin.add_theme_constant_override(side, 14)
		button.add_child(inner_margin)

		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 10)
		inner_margin.add_child(row)

		var icon_label := styled_label("✕" if preset["id"] == "none" else "♪", colors.accent if selected else colors.text_secondary, 15)
		icon_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pin_default_font(icon_label)
		row.add_child(icon_label)

		var name_label := styled_label(preset["name"], colors.text_primary, 13)
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.clip_text = true
		row.add_child(name_label)

		list.add_child(button)

	var divider := ColorRect.new()
	divider.color = colors.grid_line
	divider.custom_minimum_size = Vector2(0, 1)
	block.add_child(divider)
	block.add_child(spacer(14))
	return block

