class_name UIKit
extends RefCounted

# 목업 카드/버튼 스타일(둥근 모서리 StyleBoxFlat)을 코드로 만들 때 반복되는 부분을
# 모아둔 헬퍼. game.gd가 이미 하던 "Button + StyleBoxFlat override" 패턴을 화면
# 전체로 재사용하기 위한 것.

# 누를 수 있는 요소의 최소 크기(논리 px).
#
# 안드로이드 권장치는 48dp. 기준 해상도가 384 폭이라 1 논리픽셀이 곧 1dp이므로 이 값이
# 그대로 44dp다 — 권장치보다 4dp 모자란다. 48로 올리면 게임 화면 툴바·힌트 줄이 세로로
# 넘칠 수 있어 실기에서 확인한 뒤에 올릴 것(CHANGELOG의 남은 일 C 참고).
# (예전 540 폭에서는 1px = 0.67dp라 44px가 29dp였다 — 되돌리지 말 것.)
const MIN_TOUCH := 44

static func panel_style(bg: Color, radius: int = 16, border_color: Color = Color(0, 0, 0, 0), border_width: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(radius)
	if border_width > 0:
		style.set_border_width_all(border_width)
		style.border_color = border_color
	return style

# h_padding은 버튼 글자 좌우에 넣을 여백이다. 폭이 내용에 딱 맞춰지는 버튼
# (옆 요소가 남는 폭을 다 가져가는 경우)에서 알약 테두리에 글자가 붙는 걸 막는다.
static func apply_flat_button(button: Button, bg: Color, font_color: Color, radius: int = 16, border_color: Color = Color(0, 0, 0, 0), border_width: int = 0, h_padding: int = 0) -> void:
	var style := panel_style(bg, radius, border_color, border_width)
	if h_padding > 0:
		style.content_margin_left = h_padding
		style.content_margin_right = h_padding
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

# ---------- 토스트 스택 ----------
#
# 예전엔 호출할 때마다 독립된 노드를 같은 자리에 만들어서, 1.6초 안에 두 개가
# 뜨면 **정확히 같은 사각형에 겹쳐** 둘 다 안 읽혔다(게임 화면은 호출부가 13곳인데
# 오프셋이 전부 같아서 늘 충돌했다 — "칸을 선택하세요" 안내를 읽고 바로 누르면
# 그 위에 "이미 확정된 칸이에요"가 겹치는 식).
#
# 지금은 아래에서 위로 쌓되 **최대 3줄**만 유지한다. 4번째가 오면 가장 오래된
# 것을 즉시 밀어낸다. 등장은 살짝 아래에서 올라오며 페이드인, 퇴장은 위로
# 올라가며 페이드아웃 — 방향이 같아서 "밀려 올라가 사라진다"로 읽힌다.
#
# show_toast()가 static이라 상태를 들 수 없어서, 살아 있는 토스트는 씬 그룹으로
# 추적한다. 그룹에서 빠지는 순간 "사라지는 중"으로 취급돼 자리 계산에서 제외된다.
const TOAST_GROUP := "ui_toast"
const TOAST_MAX_VISIBLE := 3
const TOAST_GAP := 8.0
const TOAST_ANIM := 0.22
# 퇴장할 때 위로 밀려나는 거리 / 등장할 때 아래에서 올라오는 거리.
const TOAST_EXIT_RISE := 16.0
const TOAST_ENTER_RISE := 12.0

static func show_toast(
	parent: Node,
	colors: Dictionary,
	text: String,
	seconds: float = 1.6,
	bottom_offset: float = 90.0,
	bg: Variant = null
) -> void:
	# SceneTree를 미리 잡아둔다. 아래에서 프레임을 기다리는 동안 씬이 바뀌면
	# parent가 해제돼 parent.get_tree()가 null이 되는데, 그 상태로 create_timer를
	# 부르면 "Cannot call method 'create_timer' on a null value"로 터진다.
	# (게임오버는 "틀렸어요!" 토스트를 띄운 직후 씬을 바꾸므로 항상 이 경로를 탄다.)
	# SceneTree 자체는 씬 교체와 무관하게 살아 있으므로 이걸 들고 쓰면 안전하다.
	var tree := parent.get_tree()
	if tree == null:
		return

	var toast := _build_toast(colors, text, bg)
	# 이 토스트가 스택의 바닥으로 삼을 위치. 화면마다 다르다(게임 화면은 하단
	# 툴바를 피하려고 160을 쓴다). 쌓을 때 이 값에서 위로 올라간다.
	toast.set_meta("base_offset", bottom_offset)
	# 나이 비교용. 그룹 순서에 기대지 않고 이 값으로 정렬한다.
	toast.set_meta("born", Time.get_ticks_usec())
	# 등장 시작 위치: 목표보다 조금 아래.
	toast.offset_top = -(bottom_offset - TOAST_ENTER_RISE)
	toast.offset_bottom = toast.offset_top
	toast.modulate.a = 0.0
	parent.add_child(toast)
	toast.add_to_group(TOAST_GROUP)

	# 3줄을 넘기면 가장 오래된 것부터 즉시 밀어낸다.
	var live := _live_toasts(parent)
	while live.size() > TOAST_MAX_VISIBLE:
		_dismiss_toast(live.pop_front())

	# 방금 붙인 노드의 크기는 다음 프레임에야 확정된다 — 높이를 알아야 위로
	# 얼마나 쌓을지 계산할 수 있으므로 한 프레임 기다린 뒤 배치한다.
	await tree.process_frame
	# 씬이 바뀌었으면 토스트도 부모와 함께 해제됐다 — 조용히 끝낸다.
	if not is_instance_valid(toast) or not is_instance_valid(parent):
		return
	_reflow_toasts(parent)
	var fade_in := toast.create_tween()
	fade_in.tween_property(toast, "modulate:a", 1.0, TOAST_ANIM)

	await tree.create_timer(seconds).timeout
	if not is_instance_valid(toast):
		return
	_dismiss_toast(toast)
	if is_instance_valid(parent):
		_reflow_toasts(parent)

# 살아 있는(사라지는 중이 아닌) 토스트를 오래된 순으로 돌려준다.
static func _live_toasts(parent: Node) -> Array:
	if not is_instance_valid(parent):
		return []
	var tree := parent.get_tree()
	if tree == null:
		return []
	var out := []
	for node in tree.get_nodes_in_group(TOAST_GROUP):
		if is_instance_valid(node):
			out.append(node)
	out.sort_custom(func(a: Node, b: Node) -> bool:
		return int(a.get_meta("born", 0)) < int(b.get_meta("born", 0))
	)
	return out

# 살아 있는 토스트들을 아래에서 위로 다시 쌓는다(최신이 맨 아래).
# 가장 오래된 것이 사라지면 남은 것들은 이미 제자리라 움직이지 않는다.
static func _reflow_toasts(parent: Node) -> void:
	var live := _live_toasts(parent)
	var stacked := 0.0
	for i in range(live.size() - 1, -1, -1):
		var toast: Control = live[i]
		var target := -(float(toast.get_meta("base_offset", 90.0)) + stacked)
		if not is_equal_approx(toast.offset_top, target):
			var tween := toast.create_tween()
			tween.set_parallel(true)
			tween.tween_property(toast, "offset_top", target, TOAST_ANIM).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tween.tween_property(toast, "offset_bottom", target, TOAST_ANIM).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		stacked += toast.size.y + TOAST_GAP

# 위로 밀려 올라가며 흐려지고 사라진다. 그룹에서 먼저 빼서, 애니메이션이 도는
# 동안에는 자리 계산에 끼지 않게 한다(그래야 남은 것들이 곧바로 정리된다).
# 그룹에 없으면 이미 사라지는 중이므로 두 번 호출돼도 안전하다.
static func _dismiss_toast(toast: Node) -> void:
	if not is_instance_valid(toast) or not toast.is_in_group(TOAST_GROUP):
		return
	toast.remove_from_group(TOAST_GROUP)
	var control := toast as Control
	var risen := control.offset_top - TOAST_EXIT_RISE
	var tween := control.create_tween()
	tween.set_parallel(true)
	tween.tween_property(control, "modulate:a", 0.0, TOAST_ANIM)
	tween.tween_property(control, "offset_top", risen, TOAST_ANIM).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_property(control, "offset_bottom", risen, TOAST_ANIM).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(control.queue_free)

# 토스트 노드 하나를 만든다(배치·애니메이션은 호출부가 담당).
static func _build_toast(colors: Dictionary, text: String, bg: Variant) -> PanelContainer:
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
	return toast

# 지금 갖고 있는 픽을 보여주는 작은 알약. 픽을 쓸 수 있는 화면(홈/꾸미기/
# 상점/게임)이 전부 같은 모양으로 쓴다.
#
# balance가 음수면 "아직 못 받아왔다"는 뜻이라 숫자 대신 —를 보여준다. 0으로
# 보여주면 "픽이 없다"는 거짓말이 되고(이 프로젝트 기조상 안 됨), 아예 숨기면
# 잔액이 도착할 때 옆 요소들이 밀리며 레이아웃이 튄다 — 자리는 잡아두되
# 값만 비워두는 쪽이 둘 다 피한다.
# on_pressed를 주면 누를 수 있는 칩이 된다(대개 상점으로 이동). 게임 화면처럼
# 하단 탭바가 없는 곳에서 픽을 충전하러 갈 유일한 통로다.
static func build_pix_chip(colors: Dictionary, balance: int, font_size: int = 14, on_pressed: Callable = Callable()) -> PanelContainer:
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

	if on_pressed.is_valid():
		# PanelContainer 자체는 클릭을 못 받으므로 같은 자리를 덮는 투명 버튼을 얹는다.
		# **반드시 마지막에 붙일 것** — 앞에 붙이면 그 위에 깔리는 MarginContainer가
		# (Container의 기본 mouse_filter가 STOP이라) 클릭을 먼저 삼켜서 버튼이
		# 아무 반응도 하지 않는다. flat 버튼이라 아무것도 그리지 않으므로 밑의
		# ◆와 숫자는 그대로 보인다.
		var hit := Button.new()
		hit.flat = true
		hit.focus_mode = Control.FOCUS_NONE
		hit.custom_minimum_size = Vector2(0, MIN_TOUCH)
		hit.pressed.connect(on_pressed)
		chip.add_child(hit)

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

# 픽 가격 표시. 항상 ◆를 앞에 붙여서 원화 가격("3,000원")과 헷갈리지 않게 한다.
static func format_pix(amount: int) -> String:
	return "◆ %s" % _format_thousands(amount)

# 초 → "MM:SS". 예전엔 main/game_over/puzzle_complete/leaderboard 네 파일이 똑같은
# 함수를 각자 들고 있었고 game.gd는 같은 식을 인라인으로 한 번 더 갖고 있었다.
#
# 100분을 넘겨도 잘리지 않는다 — "%02d"는 최소 너비라 100분은 "100:00"으로 한 칸
# 넓어질 뿐이다. 시(hour) 단위로 끊지 않는 건 대부분의 판이 10분 내외로 끝나서
# "01:23:45"보다 "83:45"가 비교하기 쉽기 때문이다(리더보드도 같은 표기를 쓴다).
static func format_seconds(seconds: float) -> String:
	var total := int(maxf(0.0, seconds))
	return "%02d:%02d" % [total / 60, total % 60]

# 기록이 없을 때(-1) "-"를 보여주는 변형. puzzle_complete.gd가 쓴다.
static func format_seconds_or_dash(seconds: float) -> String:
	return "-" if seconds < 0.0 else format_seconds(seconds)


# 화면 맨 위 상단바가 쓰는 기본 여백. 예전엔 화면마다 28/24/22로 제각각이었다.
const TOP_BAR_MARGIN := 24

# 노치·펀치홀·상태바에 가려지는 위쪽 높이(논리 픽셀). 상단바 여백에 더해서
# 제목과 타이머가 그 아래로 내려가게 한다 — 그 자리는 전체 화면 배경(ColorRect
# 또는 테마 텍스처)이 이미 덮고 있으므로 따로 칠할 필요가 없다.
#
# get_display_safe_area()는 실제 화면 픽셀 단위라, 논리 해상도에 맞춰
# 환산해야 한다. 데스크톱에서는 보통 안전영역이 화면 전체라 0이 나온다.
static func safe_area_top(node: Node) -> int:
	var window_size := DisplayServer.window_get_size()
	if window_size.y <= 0:
		return 0
	var safe := DisplayServer.get_display_safe_area()
	var inset_px: int = maxi(0, safe.position.y)
	if inset_px == 0:
		return 0
	var logical_height: float = node.get_viewport_rect().size.y
	return int(round(inset_px * (logical_height / float(window_size.y))))

# 상단바 MarginContainer의 위쪽 여백만 "기본값 + 안전영역"으로 잡아준다.
# 좌우/아래 여백은 화면마다 디자인이 달라서(게임 화면은 18, 나머지는 20) 건드리지
# 않는다 — 호출부가 계속 자기 값을 쓴다.
static func apply_safe_top_margin(margin: MarginContainer, node: Node, extra: int = 0) -> void:
	margin.add_theme_constant_override("margin_top", TOP_BAR_MARGIN + extra + safe_area_top(node))

static func spacer(min_height: float = 0.0, min_width: float = 0.0) -> Control:
	var control := Control.new()
	control.custom_minimum_size = Vector2(min_width, min_height)
	control.size_flags_vertical = Control.SIZE_EXPAND_FILL if min_height == 0.0 else 0
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL if min_width == 0.0 else 0
	return control

# ---------- 스와치(선택지 미리보기 조각) ----------
#
# 카테고리 타일과 선택 팝업 둘 다 "이 선택지가 어떻게 생겼는지"를 보여주는 작은
# Control을 하나씩 받는다. 카테고리마다 모양이 완전히 달라서(색 원 / 미니 보드 /
# 글자 / 이모지) 여기 팩토리로 나눠뒀다. 전부 mouse_filter를 IGNORE로 둬서 부모
# Button이 클릭을 그대로 받는다 — 안 그러면 스와치가 클릭을 삼켜서 타일이
# 안 눌린다.

# 배경 프리셋이 "texture"를 갖고 있으면 사진을, 아니면 평면 색을 까는 전체 화면
# 배경. 파일이 아직 임포트되지 않았거나 없으면 조용히 평면 색으로 남는다
# (폰트/BGM 에셋과 같은 태도 — 에셋이 없다고 화면이 깨지지 않게).
#
# 사진은 KEEP_ASPECT_COVERED로 깔아서 기기 화면비가 9:16과 달라도 여백이 생기지
# 않는다. 사진의 밝기 대역은 굽는 단계에서 이미 좁혀놨기 때문에(assets/themes의
# 이미지는 원본이 아니라 가공본이다) 그 위에 얹는 text_primary의 대비가 화면
# 어디서든 보장된다 — **원본 사진으로 갈아끼우지 말 것.** 그러면 뒤로가기 화살표와
# 타이머가 밝은 부분에서 묻힌다.
static func build_background(colors: Dictionary, bg_preset: Dictionary) -> Control:
	var path: String = bg_preset.get("texture", "")
	if path != "" and ResourceLoader.exists(path):
		var tex_rect := TextureRect.new()
		tex_rect.texture = load(path)
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tex_rect.anchor_right = 1.0
		tex_rect.anchor_bottom = 1.0
		tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return tex_rect
	var rect := ColorRect.new()
	rect.color = colors.bg_base
	rect.anchor_right = 1.0
	rect.anchor_bottom = 1.0
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect

# 텍스처가 있는 배경 프리셋용 스와치 — 색 원 대신 사진 축소본을 보여준다.
# 정사각 썸네일(160x160)을 정사각 칸에 그대로 넣으므로 잘림/왜곡이 없다.
# 모서리 반경을 6으로 작게 두는 이유: TextureRect는 둥근 모서리로 잘라내지
# 못해서, 반경이 크면 사진의 각진 모서리와 패널의 둥근 테두리가 어긋나 보인다.
static func texture_swatch(colors: Dictionary, path: String, size: int = 30) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(size, size)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", panel_style(colors.bg_surface, 6, colors.grid_line, 1))

	var tex_rect := TextureRect.new()
	tex_rect.texture = load(path)
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	tex_rect.custom_minimum_size = Vector2(size, size)
	tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(tex_rect)
	return panel

# 배경 프리셋 하나를 대표하는 스와치. 텍스처가 있으면 사진, 없으면 색 원.
static func background_swatch(colors: Dictionary, preset: Dictionary, size: int = 30) -> Control:
	var thumb: String = preset.get("thumb", "")
	if thumb != "" and ResourceLoader.exists(thumb):
		return texture_swatch(colors, thumb, size)
	return color_swatch(colors, preset["color"], size)

static func color_swatch(colors: Dictionary, hex: String, diameter: int = 30) -> Control:
	var dot := PanelContainer.new()
	dot.custom_minimum_size = Vector2(diameter, diameter)
	dot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.add_theme_stylebox_override("panel", panel_style(Color(hex), 999, colors.grid_line, 1))
	return dot

# 테마/저장된 스킨용 미니 보드 — 배경색 위에 채우기 칸과 비우기 칸을 하나씩
# 얹어서 세 색의 조합을 한눈에 보여준다. 테마는 색 하나가 아니라 조합이라서
# 색 원 한 개로는 서로 구분이 안 된다.
static func theme_swatch(colors: Dictionary, bg_hex: String, fill_hex: String, empty_hex: String, size: int = 34, bg_thumb: String = "") -> Control:
	var board := PanelContainer.new()
	board.custom_minimum_size = Vector2(size, size)
	board.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_theme_stylebox_override("panel", panel_style(Color(bg_hex), 8, colors.grid_line, 1))

	# 텍스처 테마는 평면 배경색 대신 사진 축소본을 깔아서, 미니 보드만 봐도
	# "나무/물/메탈"인 걸 알 수 있게 한다. 위에 얹는 채우기/비우기 칸은 그대로다.
	if bg_thumb != "" and ResourceLoader.exists(bg_thumb):
		var tex_rect := TextureRect.new()
		tex_rect.texture = load(bg_thumb)
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
		tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		board.add_child(tex_rect)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 6)
	board.add_child(margin)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 3)
	margin.add_child(row)

	for hex in [fill_hex, empty_hex]:
		var cell := PanelContainer.new()
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cell.add_theme_stylebox_override("panel", panel_style(Color(hex), 3))
		row.add_child(cell)

	return board

# 글자 하나가 보이는 스와치(폰트 미리보기 "가", 아바타 이모지, ♪/✕ 같은 기호).
# font를 안 넘기면 엔진 기본 폰트로 고정한다 — 이모지·기호는 사용자가 고른
# 커스텀 폰트에 없어서 빈 네모로 깨지는 경우가 많다.
static func text_swatch(text: String, color: Color, font_size: int, font: Font = null) -> Control:
	var label := styled_label(text, color, font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if font != null:
		label.add_theme_font_override("font", font)
	else:
		pin_default_font(label)
	return label

# "기본" 프리셋(file == "")에서 null을 돌려주면 그 스와치엔 폰트 오버라이드가
# 안 걸려서, 지금 앱 전체에 적용 중인 폰트를 그대로 상속해버린다(즉 "기본"
# 미리보기가 항상 "현재 선택된 폰트"처럼 보이는 버그로 이어짐). ThemeDB.fallback_font
# (엔진 진짜 기본 폰트)를 명시적으로 돌려줘서 항상 진짜 "기본"을 보여주게 한다.
# 파일이 지정돼 있는데 실제로 없으면 null — 호출부가 기본 폰트로 대체한다.
static func preset_font(preset: Dictionary) -> Font:
	var file: String = preset["file"]
	if file == "":
		return ThemeDB.fallback_font
	var path := "res://assets/fonts/%s" % file
	if not ResourceLoader.exists(path):
		return null
	return load(path)

# ---------- 카테고리 타일 (꾸미기 2열 그리드) ----------
#
# 예전엔 카테고리마다 "제목 + 가로 스크롤 스와치 줄"을 세로로 8개 쌓았다. 세로
# 스크롤 안에 가로 스크롤이 8줄 들어가는 구조라 터치에서 제스처가 충돌했고, 각
# 줄의 3번째 항목부터는 화면 밖인데 스크롤이 된다는 신호조차 없었다. 지금은
# 카테고리당 타일 하나만 두고(지금 고른 게 뭔지만 보여준다) 실제 선택은
# 탭했을 때 뜨는 팝업(build_sheet)에서 한다 — 카테고리 8개가 한 화면에 들어온다.
static func build_category_tile(colors: Dictionary, title: String, value_text: String, swatch: Control, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(0, 104)
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 꾸미기 화면은 이 타일이 세로를 거의 다 채운다. 기본값 STOP이면 타일이 터치를
	# 통째로 삼켜서 타일 위에서 손가락을 끌어도 스크롤이 안 되고, 타일 사이 빈 틈을
	# 정확히 잡아야만 스크롤됐다. PASS면 버튼도 눌리고 드래그는 부모까지 간다.
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	apply_flat_button(button, colors.bg_surface, colors.text_primary, 16, colors.grid_line, 1)
	button.pressed.connect(on_pressed)

	var margin := MarginContainer.new()
	margin.anchor_right = 1.0
	margin.anchor_bottom = 1.0
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 10)
	for side in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 12)
	button.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	var title_label := styled_label(title, colors.text_secondary, 11)
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title_label)

	var swatch_center := CenterContainer.new()
	swatch_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swatch_center.add_child(swatch)
	vbox.add_child(swatch_center)

	var value_label := styled_label(value_text, colors.text_primary, 12)
	value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	value_label.clip_text = true
	vbox.add_child(value_label)

	return button

# ---------- 선택 팝업(바텀 시트) ----------
#
# 화면 아래 60%를 덮는 시트 + 그 위 반투명 막. 시트가 화면을 다 덮지 않는 건
# 위쪽 미리보기 카드가 계속 보여야 하기 때문이다 — 색을 고르는 동안 실제 보드에
# 어떻게 보이는지 바로 확인할 수 있어야 한다.
#
# 막(dim)은 Button이라 클릭을 삼킨다(뒤쪽 타일이 눌리지 않음) + 탭하면 닫힌다.
#
# 돌려주는 Dictionary의 "body"(VBoxContainer)에 호출부가 항목을 채우고,
# "footer"에는 구매 확인 바처럼 스크롤 밖에 고정돼야 하는 것을 넣는다 —
# 카테고리마다 항목 모양이 너무 달라서 UIKit이 전부 그리려 하면 오히려 복잡해진다.
static func build_sheet(colors: Dictionary, title: String, on_close: Callable) -> Dictionary:
	var root := Control.new()
	root.anchor_right = 1.0
	root.anchor_bottom = 1.0
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var dim := Button.new()
	dim.focus_mode = Control.FOCUS_NONE
	dim.anchor_right = 1.0
	dim.anchor_bottom = 1.0
	apply_flat_button(dim, Color(0, 0, 0, 0.45), colors.text_oninverse, 0)
	dim.pressed.connect(on_close)
	root.add_child(dim)

	var sheet := PanelContainer.new()
	sheet.anchor_left = 0.0
	sheet.anchor_right = 1.0
	sheet.anchor_top = 0.40
	sheet.anchor_bottom = 1.0
	var sheet_style := panel_style(colors.bg_base, 24)
	sheet_style.corner_radius_bottom_left = 0
	sheet_style.corner_radius_bottom_right = 0
	sheet_style.border_width_top = 1
	sheet_style.border_color = colors.grid_line
	sheet.add_theme_stylebox_override("panel", sheet_style)
	root.add_child(sheet)

	var sheet_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		sheet_margin.add_theme_constant_override(side, 20)
	sheet_margin.add_theme_constant_override("margin_top", 16)
	sheet_margin.add_theme_constant_override("margin_bottom", 20)
	sheet.add_child(sheet_margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	sheet_margin.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)

	var title_label := styled_label(title, colors.text_primary, 16)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(title_label)

	var close_button := Button.new()
	close_button.text = "✕"
	close_button.custom_minimum_size = Vector2(MIN_TOUCH, MIN_TOUCH)
	close_button.focus_mode = Control.FOCUS_NONE
	pin_default_font(close_button)
	apply_flat_button(close_button, colors.bg_surface, colors.text_secondary, 999, colors.grid_line, 1)
	close_button.pressed.connect(on_close)
	header.add_child(close_button)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hide_scrollbars(scroll)
	column.add_child(scroll)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)

	var footer := VBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	column.add_child(footer)

	# scroll을 같이 돌려주는 이유: 호출부가 시트를 다시 그릴 때 스크롤 위치를
	# 저장했다 복원해야 하기 때문이다(안 그러면 내용이 바뀔 때마다 맨 위로 튄다).
	return {"root": root, "body": body, "footer": footer, "scroll": scroll}

# 팝업 그리드 안의 항목 하나. status_text는 상태 줄("적용 중"/"보유"/"◆ 800").
#
# 잠긴 항목에 예전처럼 반투명 막 + 자물쇠를 통째로 덮지 않는 이유: 그러면 이름과
# 가격까지 같이 가려진다. 대신 스와치만 흐리게(modulate) 하고 상태 줄에 🔒와
# 가격을 글자로 적는다 — 툴팁은 터치 기기에서 아예 안 뜨기 때문에 가격은 반드시
# 화면에 글자로 있어야 한다.
static func build_picker_item(
	colors: Dictionary, label_text: String, status_text: String, status_color: Color,
	swatch: Control, selected: bool, locked: bool, on_pressed: Callable
) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(0, 98)
	button.focus_mode = Control.FOCUS_NONE
	# MOUSE_FILTER_PASS: 버튼이 입력을 받되 부모(ScrollContainer)에게도 넘긴다.
	# 기본값 STOP이면 버튼이 터치를 통째로 삼켜서, 타일 위에서 손가락을 끌면
	# 스크롤이 안 되고 타일 바깥의 빈 곳에서만 스크롤됐다.
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	apply_flat_button(
		button, colors.bg_surface, colors.text_primary, 14,
		colors.accent if selected else colors.grid_line, 2 if selected else 1
	)
	button.pressed.connect(on_pressed)

	if locked:
		swatch.modulate = Color(1, 1, 1, 0.4)

	var margin := MarginContainer.new()
	margin.anchor_right = 1.0
	margin.anchor_bottom = 1.0
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 6)
	for side in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 10)
	button.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 5)
	margin.add_child(vbox)

	var swatch_center := CenterContainer.new()
	swatch_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swatch_center.add_child(swatch)
	vbox.add_child(swatch_center)

	var name_label := styled_label(label_text, colors.text_primary, 11)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.clip_text = true
	vbox.add_child(name_label)

	var status_label := styled_label(status_text, status_color, 10)
	status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# ◆와 🔒는 커스텀 폰트에 없을 수 있어 항상 엔진 기본 폰트로.
	pin_default_font(status_label)
	vbox.add_child(status_label)

	return button

# 팝업 하단에 뜨는 구매 확인 바. 잠긴 항목을 탭하면 바로 결제되던 예전 동작을
# 대체한다 — 예전엔 가격이 툴팁에만 있어서(터치 기기에선 안 보임) 스크롤하다
# 손가락이 스친 것만으로 80픽이 빠졌고, 되돌릴 방법도 없었다. 이제 탭은 "무엇을
# 얼마에 사는지"를 이 바에 띄우기만 하고, 실제 차감은 여기서 한 번 더 눌러야 한다.
static func build_purchase_confirm_bar(
	colors: Dictionary, item_name: String, price: int, balance: int,
	on_confirm: Callable, on_cancel: Callable
) -> PanelContainer:
	var affordable: bool = balance < 0 or balance >= price

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", panel_style(colors.bg_surface, 16, colors.accent, 2))

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 14)
	for side in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 12)
	panel.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)

	var text_vbox := VBoxContainer.new()
	text_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_vbox.add_theme_constant_override("separation", 3)
	row.add_child(text_vbox)

	var name_label := styled_label(item_name, colors.text_primary, 13)
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.clip_text = true
	text_vbox.add_child(name_label)

	var price_text := format_pix(price)
	if not affordable:
		price_text += " · 픽이 %s 부족해요" % _format_thousands(price - balance)
	var price_label := styled_label(price_text, colors.accent if affordable else colors.danger, 11)
	pin_default_font(price_label)
	text_vbox.add_child(price_label)

	var cancel_button := Button.new()
	cancel_button.text = "취소"
	cancel_button.custom_minimum_size = Vector2(60, MIN_TOUCH)
	cancel_button.focus_mode = Control.FOCUS_NONE
	cancel_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	apply_flat_button(cancel_button, colors.bg_base, colors.text_secondary, 999, colors.grid_line, 1)
	cancel_button.pressed.connect(on_cancel)
	row.add_child(cancel_button)

	var confirm_button := Button.new()
	confirm_button.text = "구매" if affordable else "픽 부족"
	confirm_button.custom_minimum_size = Vector2(76, MIN_TOUCH)
	confirm_button.focus_mode = Control.FOCUS_NONE
	confirm_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	confirm_button.disabled = not affordable
	apply_flat_button(
		confirm_button,
		colors.accent if affordable else colors.grid_line,
		colors.text_oninverse if affordable else colors.text_secondary,
		999
	)
	if affordable:
		confirm_button.pressed.connect(on_confirm)
	row.add_child(confirm_button)

	return panel

# 메인/설정/꾸미기/상점/리더보드가 전부 같이 쓰는 하단 탭바
# (꾸미기 · 상점 · 홈 · 리더보드 · 설정). active_tab은 "customize"/"shop"/"home"/
# "leaderboard"/"settings" 중 하나. 각 on_* 콜백이 Callable()(무효)이면 그 탭은
# 눌러도 아무 일 없다(자기 자신 탭).
#
# 예전엔 탭이 셋(꾸미기/홈/설정)이라 상점이 자기 탭 없이 "꾸미기"를 활성으로
# 표시했다. 상점을 재화 전용으로 갈라낸 뒤로는 그게 거짓말이 됐고, 진입로도
# 꾸미기 안의 "픽 충전" 하나뿐이라 너무 깊었다.
# 리더보드도 같은 이유로 탭이 됐다 — 탭바가 아예 없어서 나가는 길이 "메인으로"
# 하나뿐이었다. 홀수 개가 되면서 "홈"이 정중앙에 오는 건 덤이다.
#
# ⚠️ **인자 순서는 화면에 보이는 탭 순서와 같게 유지할 것.** 전부 Callable이라
# 순서를 틀려도 파서가 못 잡고, 엉뚱한 탭으로 이동하는 버그가 조용히 생긴다.
# 기본값을 두지 않는 것도 같은 이유다 — 인자를 빠뜨리면 파서가 잡아준다.
# 화면 스크롤바를 감춘다. 게임 전체에서 스크롤바는 보이지 않게 하고, 스크롤은
# 손가락 드래그로만 한다 — 모바일에서 폭 6px짜리 막대는 조작 수단이 못 되고
# 자리만 먹는다.
#
# ⚠️ 설정 화면의 **배경음악/효과음 볼륨은 HSlider라 이 함수와 무관하다.** 그 둘은
# 사용자가 실제로 잡고 움직이는 조작기라 계속 보여야 한다(accent 색으로 칠한다).
# 여기서 감추는 건 ScrollContainer가 자동으로 붙이는 스크롤 막대뿐이다.
static func hide_scrollbars(scroll: ScrollContainer) -> void:
	# 막대를 그리지 않게 하되, 스크롤 자체는 살아 있어야 한다.
	# scroll_mode를 DISABLED로 두면 스크롤이 아예 죽으므로 쓰면 안 된다.
	scroll.get_v_scroll_bar().modulate = Color(0, 0, 0, 0)
	scroll.get_h_scroll_bar().modulate = Color(0, 0, 0, 0)
	# 폭까지 0으로 만들어야 내용이 막대 자리만큼 좁아지지 않는다.
	var empty := StyleBoxEmpty.new()
	for bar: ScrollBar in [scroll.get_v_scroll_bar(), scroll.get_h_scroll_bar()]:
		bar.add_theme_stylebox_override("scroll", empty)
		bar.add_theme_stylebox_override("grabber", empty)
		bar.add_theme_stylebox_override("grabber_highlight", empty)
		bar.add_theme_stylebox_override("grabber_pressed", empty)
		bar.custom_minimum_size = Vector2.ZERO

# 볼륨 슬라이더처럼 "사용자가 잡고 움직이는" 조작기용. 엔진 기본 테마의 회색
# 대신 앱 accent(주황)로 칠한다. 스크롤바를 전부 감췄기 때문에, 화면에 남아
# 보이는 막대는 이것뿐이라 색이 곧 "이건 조작할 수 있다"는 신호가 된다.
static func style_slider(slider: HSlider, colors: Dictionary) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = colors.grid_line
	track.set_corner_radius_all(999)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	slider.add_theme_stylebox_override("slider", track)

	var filled := StyleBoxFlat.new()
	filled.bg_color = colors.accent
	filled.set_corner_radius_all(999)
	filled.content_margin_top = 3
	filled.content_margin_bottom = 3
	slider.add_theme_stylebox_override("grabber_area", filled)
	slider.add_theme_stylebox_override("grabber_area_highlight", filled)

	# 손잡이는 알약(캡슐) 모양. 세로로 길어서 줄을 덮지 않으면서 손가락으로 잡기 쉽다.
	var grabber := _pill_texture(colors.accent, 14, 24)
	slider.add_theme_icon_override("grabber", grabber)
	slider.add_theme_icon_override("grabber_highlight", grabber)
	slider.add_theme_icon_override("grabber_disabled", grabber)

# 알약(캡슐) 모양 텍스처. 이미지 에셋 없이 도형만 필요한 곳에 쓴다.
# width == height면 원이 된다.
#
# ⚠️ 픽셀을 켜고 끄는 식으로 그리면(경계에서 alpha가 0 아니면 1) 곡선이 계단처럼
# 우툴두툴하게 보인다. 실제로 그렇게 만들었다가 "원이 깨져 보인다"는 지적을 받았다.
# 경계에서 1px에 걸쳐 alpha를 갈아 끼워야(안티에일리어싱) 매끄럽다.
static func _pill_texture(color: Color, width: int, height: int) -> ImageTexture:
	var image := Image.create(width, height, false, Image.FORMAT_RGBA8)
	image.fill(Color(color.r, color.g, color.b, 0.0))
	var radius: float = minf(float(width), float(height)) / 2.0
	# 캡슐의 중심선. 원이면 두 점이 같은 자리가 된다.
	var a := Vector2(radius, radius)
	var b := Vector2(float(width) - radius, float(height) - radius)
	var ab := b - a
	var ab_len_sq := ab.length_squared()
	for y in height:
		for x in width:
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			var t := 0.0
			if ab_len_sq > 0.0:
				t = clampf((p - a).dot(ab) / ab_len_sq, 0.0, 1.0)
			var d: float = p.distance_to(a + ab * t) - radius
			var alpha := clampf(0.5 - d, 0.0, 1.0)
			if alpha > 0.0:
				image.set_pixel(x, y, Color(color.r, color.g, color.b, alpha))
	return ImageTexture.create_from_image(image)

# 입력창을 앱 팔레트에 맞춘다. 엔진 기본 테마는 어두운 회색 배경 + 각진 테두리라
# 이 앱(크림/흰 카드 + 둥근 모서리)에서 혼자 튄다.
#
# ⚠️ customize.gd(스킨 이름 입력창)가 쓴다. bc08ede에서 _circle_texture를 걷어낼 때
# 이 함수까지 같이 지워져서 customize.gd 전체가 파싱 오류로 로드되지 않았다.
static func apply_line_edit_style(line_edit: LineEdit, colors: Dictionary) -> void:
	line_edit.add_theme_color_override("font_color", colors.text_primary)
	line_edit.add_theme_color_override("font_placeholder_color", colors.text_secondary)
	line_edit.add_theme_color_override("caret_color", colors.accent)
	line_edit.add_theme_color_override("selection_color", Color(colors.accent.r, colors.accent.g, colors.accent.b, 0.28))
	line_edit.custom_minimum_size = Vector2(0, MIN_TOUCH)

	var normal := StyleBoxFlat.new()
	normal.bg_color = colors.bg_base
	normal.set_corner_radius_all(10)
	normal.set_border_width_all(1)
	normal.border_color = colors.grid_line
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	line_edit.add_theme_stylebox_override("normal", normal)
	line_edit.add_theme_stylebox_override("read_only", normal)

	# 포커스 상태는 테두리만 accent로 — 배경까지 바뀌면 입력 중에 글자가 튀어 보인다.
	var focus := normal.duplicate() as StyleBoxFlat
	focus.border_color = colors.accent
	focus.set_border_width_all(2)
	line_edit.add_theme_stylebox_override("focus", focus)

# 데일리 퍼즐 "DAY n" 배지는 순전히 장식용 카운터다(백엔드/리더보드와 무관).
# 이 기준일 이후 경과 일수 + 1로 계산한다.
const DAILY_COUNTER_EPOCH := "2026-01-01T00:00:00"

# "오늘의 데일리 퍼즐" 카드. 홈과 데일리 탭이 같이 쓴다.
# 데일리 퍼즐의 실제 시드/난이도/격자는 서버가 정한다(GET /daily). 여기 표시값은
# 요청 없이 미리 보여주기 위한 로컬 사본이고(서버와 같은 요일 규칙),
# 실제로 시작할 때는 항상 서버 응답을 쓴다 — GameManager.begin_daily_puzzle 참고.
# 목업은 이 자리에 "전 세계 N명 도전 중" 문구도 있지만, 실제 숫자가 아닌 걸 있는 것처럼
# 보이면 오해를 줄 수 있어 뺐다.
static func build_daily_card(colors: Dictionary, loading: bool, on_challenge: Callable) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", panel_style(colors.bg_inverse, 22))

	var inner_margin := MarginContainer.new()
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inner_margin.add_theme_constant_override(side, 20)
	panel.add_child(inner_margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	inner_margin.add_child(vbox)

	var header := HBoxContainer.new()
	var title := styled_label("오늘의 데일리 퍼즐", colors.text_oninverse, 17)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(styled_label("DAY %d" % _daily_day_number(), colors.text_oninverse, 11))
	vbox.add_child(header)

	var content_row := HBoxContainer.new()
	content_row.add_theme_constant_override("separation", 14)
	vbox.add_child(content_row)

	var daily := GameManager.today_daily_preset()
	var daily_label: String = SettingsManager.difficulty_label(daily["difficulty"])
	var desc := "%d×%d(%s) · 실수 %d회 제한" % [daily["grid_size"], daily["grid_size"], daily_label, GameManager.mistake_limit]
	var desc_label := styled_label(desc, colors.text_oninverse, 13)
	desc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content_row.add_child(desc_label)

	var challenge_button := Button.new()
	challenge_button.text = "불러오는 중" if loading else "도전하기"
	challenge_button.custom_minimum_size = Vector2(112, 46)
	challenge_button.focus_mode = Control.FOCUS_NONE
	challenge_button.disabled = loading
	apply_flat_button(challenge_button, colors.accent, colors.text_oninverse, 999)
	challenge_button.pressed.connect(on_challenge)
	content_row.add_child(challenge_button)

	return panel

static func _daily_day_number() -> int:
	var today := Time.get_date_dict_from_system(true)
	var today_unix := Time.get_unix_time_from_datetime_dict(today)
	var epoch_unix := Time.get_unix_time_from_datetime_string(DAILY_COUNTER_EPOCH)
	return int((today_unix - epoch_unix) / 86400.0) + 1

# 화면 왼쪽 위 "←". 상단바에 패널 없이 얹히므로 글자색은 그 화면 배경에 맞춘 text_primary.
static func build_back_button(colors: Dictionary, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = "←"
	button.flat = true
	# 글자(20px)에 딱 붙으면 손끝으로 누르기 어렵다 — 터치 타깃 크기를 보장한다.
	button.custom_minimum_size = Vector2(MIN_TOUCH, MIN_TOUCH)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_color_override("font_color", colors.text_primary)
	button.add_theme_color_override("font_hover_color", colors.accent)
	button.add_theme_font_size_override("font_size", 20)
	pin_default_font(button)
	button.pressed.connect(on_pressed)
	return button

# 탭 순서·라벨·이동할 씬. 이동은 전부 여기서 한다 — 예전엔 탭바를 쓰는 화면 6개가 똑같은
# _on_xxx_pressed 함수 4~5개씩(씬 경로 상수까지)을 각자 들고 있었다.
# 2026-10-05 4번째 자리는 "순위"(리더보드)였다. 리더보드는 홈 상단 🏆 버튼으로 옮겼고,
# 여기는 데일리 퍼즐(달력·연속 기록·월간 보너스)이다. 탭 하나에 약 72px뿐이라 3글자.
const TABS := [
	["customize", "꾸미기", "res://scenes/Customize.tscn"],
	["shop", "상점", "res://scenes/Shop.tscn"],
	["home", "홈", "res://scenes/Main.tscn"],
	["daily", "데일리", "res://scenes/Daily.tscn"],
	["settings", "설정", "res://scenes/Settings.tscn"],
]

# active_tab: 지금 화면의 탭 id(누르면 아무 일 없음). 탭이 아닌 화면(리더보드)은 "".
static func build_bottom_tab_bar(colors: Dictionary, active_tab: String, screen: Node) -> PanelContainer:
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
	for tab: Array in TABS:
		var active: bool = tab[0] == active_tab
		var scene: String = tab[2]
		var callback := Callable() if active else func() -> void: screen.get_tree().change_scene_to_file(scene)
		row.add_child(_build_tab_item(colors, tab[1], active, callback))

	return panel

static func _build_tab_item(colors: Dictionary, label_text: String, active: bool, callback: Callable) -> Button:
	var button := Button.new()
	button.text = label_text
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0, MIN_TOUCH)
	# 탭 5개가 한 줄에 들어가야 한다. clip_text가 없으면 Button의 최소 폭이
	# 글자 폭을 따라가서, 사용자가 폭 넓은 폰트(세리프/필기체)를 고르면 탭바가
	# 화면보다 길어지고 "설정"이 화면 밖으로 밀린다. **빼지 말 것.**
	button.clip_text = true
	var color: Color = colors.accent if active else colors.text_secondary
	for color_key in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(color_key, color)
	if callback.is_valid():
		button.pressed.connect(callback)
	return button
