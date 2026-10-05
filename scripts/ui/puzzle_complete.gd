extends Control

# 퍼즐 완료 화면. 두 장을 옆으로 넘기는 구조다(docs/design/end-screens 시안 B + C, 2026-09-14).
#
#   0장(보드) — 방금 완성한 판과 완료 시간, 이번 판 요약. **버튼이 없다** — 결과를 보는 장이다.
#   1장(기록) — 시간을 크게, 내 최고·평균과 비교, 데일리 순위 기록 결과, 받은 픽, "메인으로".
#
# 0장이 뜨고 AUTO_ADVANCE_SECONDS 뒤 저절로 1장으로 넘어간다. 그 전에 사용자가 화면을 만지면
# 저절로 넘기지 않는다(보고 있는 걸 빼앗지 않기 위함). 양쪽으로 스와이프해서 오갈 수 있다.
#
# 예전엔 카드 한 장에 모든 걸 넣고 픽 획득·순위 기록은 토스트로 잠깐 띄웠다. 토스트는
# 금방 사라져서 놓치기 쉬워 1장 안에 고정된 줄로 옮겼다.
#
# ⚠️ 판 그림은 BoardPreview가 _draw() 한 번에 그린다. 칸마다 노드를 만들지 말 것(20×20이면
# 400개라 화면이 뜰 때 끊긴다).

const MAIN_SCENE := "res://scenes/Main.tscn"
const LEADERBOARD_SCENE := "res://scenes/Leaderboard.tscn"
const AUTO_ADVANCE_SECONDS := 3.0
# 페이지 폭의 이 비율 이상 끌면 넘긴다.
const SWIPE_THRESHOLD_RATIO := 0.2
const SNAP_SECONDS := 0.28
const PAGE_SIDE_MARGIN := 20
const PAGE_COUNT := 2

var _colors: Dictionary
var _pages_clip: Control
var _pages_row: Control
var _pages: Array[Control] = []
var _dots: Array[Panel] = []
var _page := 0
var _user_interacted := false
var _dragging := false
var _drag_start_x := 0.0
var _row_start_x := 0.0
var _snap_tween: Tween

var _reward_pending := false
var _reward_chip: PanelContainer
var _reward_chip_label: Label
var _reward_value_label: Label
var _rank_label: Label

func _ready() -> void:
	_colors = Palette.current()
	_build()
	# game.gd가 화면을 넘기기 직전에 보상 청구와 순위 제출을 보내놨다 — 응답은 이 화면에서 받는다.
	ShopClient.reward_claimed.connect(_on_reward_claimed)
	ShopClient.request_failed.connect(_on_reward_request_failed)
	LeaderboardClient.submit_finished.connect(_on_submit_finished)
	get_viewport().size_changed.connect(_layout_pages)
	call_deferred("_layout_pages")
	call_deferred("_play_intro")
	get_tree().create_timer(AUTO_ADVANCE_SECONDS).timeout.connect(_on_auto_advance)

func _build() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0

	var background := ColorRect.new()
	background.color = _colors.bg_base
	background.anchor_right = 1.0
	background.anchor_bottom = 1.0
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	_pages_clip = Control.new()
	_pages_clip.anchor_right = 1.0
	_pages_clip.anchor_bottom = 1.0
	_pages_clip.clip_contents = true
	_pages_clip.mouse_filter = Control.MOUSE_FILTER_STOP
	_pages_clip.gui_input.connect(_on_pages_input)
	add_child(_pages_clip)

	_pages_row = Control.new()
	_pages_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pages_clip.add_child(_pages_row)

	_pages.append(_build_board_page())
	_pages.append(_build_record_page())
	for page: Control in _pages:
		_pages_row.add_child(page)
		_ignore_mouse_except_buttons(page)

	# 페이지 점. 두 장 공통이라 페이지 밖 위쪽에 고정한다.
	var dots_margin := MarginContainer.new()
	dots_margin.anchor_right = 1.0
	dots_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.apply_safe_top_margin(dots_margin, self)
	add_child(dots_margin)
	var dots_row := HBoxContainer.new()
	dots_row.alignment = BoxContainer.ALIGNMENT_CENTER
	dots_row.add_theme_constant_override("separation", 8)
	dots_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dots_margin.add_child(dots_row)
	for i in PAGE_COUNT:
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(8, 8)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dots_row.add_child(dot)
		_dots.append(dot)
	_update_dots()

# 페이지 안의 카드·라벨이 입력을 삼키면 스와이프가 안 된다. 버튼만 입력을 받게 한다.
func _ignore_mouse_except_buttons(node: Node) -> void:
	if node is Control and not (node is BaseButton):
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_mouse_except_buttons(child)

func _new_page() -> Array:
	var page := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		page.add_theme_constant_override(side, PAGE_SIDE_MARGIN)
	# 위쪽은 페이지 점 자리까지 비운다.
	UIKit.apply_safe_top_margin(page, self, 28)
	page.add_theme_constant_override("margin_bottom", 20)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	page.add_child(vbox)
	return [page, vbox]

func _context_text() -> String:
	var puzzle := GameManager.current_puzzle
	var difficulty_text: String = SettingsManager.difficulty_label(GameManager.current_difficulty)
	var size_text := "%d×%d" % [puzzle.size, puzzle.size] if puzzle != null else ""
	if GameManager.is_daily_puzzle:
		return "%s 데일리 · %s %s" % [_daily_date_text(), difficulty_text, size_text]
	var mode_text := "도전" if GameManager.current_mode == GameManager.GameMode.CHALLENGE else "일반"
	return "%s %s %s" % [difficulty_text, size_text, mode_text]

# ---------- 0장: 완성한 판 ----------

func _build_board_page() -> Control:
	var parts := _new_page()
	var page: MarginContainer = parts[0]
	var vbox: VBoxContainer = parts[1]

	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 4)
	vbox.add_child(header)
	var context := UIKit.styled_label(_context_text(), _colors.text_secondary, 12)
	context.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(context)
	var title := UIKit.styled_label("완성했어요", _colors.text_primary, 26)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(title)

	if GameManager.current_puzzle != null:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 22))
		card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var card_margin := MarginContainer.new()
		for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
			card_margin.add_theme_constant_override(side, 14)
		card.add_child(card_margin)
		var max_width := 384.0 - PAGE_SIDE_MARGIN * 2 - 28
		card_margin.add_child(BoardPreview.create(_colors, GameManager.current_puzzle, BoardPreview.Mode.SOLUTION, [], max_width))
		vbox.add_child(card)

	var time_block := VBoxContainer.new()
	time_block.add_theme_constant_override("separation", 0)
	vbox.add_child(time_block)
	var time_label := UIKit.styled_label(UIKit.format_seconds(GameManager.elapsed_seconds), _colors.text_primary, 44)
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	time_block.add_child(time_label)
	var time_caption := UIKit.styled_label("완료 시간", _colors.text_secondary, 12)
	time_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	time_block.add_child(time_caption)

	var chips := HFlowContainer.new()
	chips.alignment = FlowContainer.ALIGNMENT_CENTER
	chips.add_theme_constant_override("h_separation", 8)
	chips.add_theme_constant_override("v_separation", 8)
	vbox.add_child(chips)
	chips.add_child(_chip("실수 %d회" % GameManager.total_mistakes, false))
	var stats := StatsManager.get_stats(GameManager.current_difficulty, GameManager.current_mode)
	var best: float = stats["best_seconds"]
	if best >= 0.0:
		chips.add_child(_chip("최고 %s" % UIKit.format_seconds(best), false))
	if StatsManager.current_streak > 0:
		chips.add_child(_chip("연속 클리어 %d일" % StatsManager.current_streak, false))
	# 보상은 응답이 오면 채운다. 보상 청구를 안 보낸 판(일반 도전 모드)은 아예 없다.
	if _reward_requested():
		_reward_pending = true
		_reward_chip = _chip("", true)
		_reward_chip_label = _reward_chip.get_meta("label")
		_reward_chip.visible = false
		chips.add_child(_reward_chip)

	return page

func _chip(text: String, accent: bool) -> PanelContainer:
	var panel := PanelContainer.new()
	var style: StyleBoxFlat
	if accent:
		style = UIKit.panel_style(_colors.accent, 999)
	else:
		style = UIKit.panel_style(_colors.bg_surface, 999, _colors.grid_line, 1)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)
	var label := UIKit.styled_label(text, _colors.text_oninverse if accent else _colors.text_primary, 12)
	UIKit.pin_default_font(label)  # 픽 표시에 ◆가 들어간다
	panel.add_child(label)
	panel.set_meta("label", label)
	return panel

# ---------- 1장: 기록 ----------

func _build_record_page() -> Control:
	var parts := _new_page()
	var page: MarginContainer = parts[0]
	var vbox: VBoxContainer = parts[1]
	vbox.add_theme_constant_override("separation", 16)

	var info: Dictionary = StatsManager.last_completion
	var elapsed := GameManager.elapsed_seconds

	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 4)
	vbox.add_child(head)
	head.add_child(UIKit.styled_label("퍼즐 완성 · %s" % _context_text(), _colors.text_secondary, 13))
	head.add_child(UIKit.styled_label(UIKit.format_seconds(elapsed), _colors.text_primary, 64))

	var badge_row := HBoxContainer.new()
	badge_row.add_theme_constant_override("separation", 8)
	head.add_child(badge_row)
	var badge_text := _best_badge_text(info, elapsed)
	if badge_text != "":
		var badge := PanelContainer.new()
		var badge_style := UIKit.panel_style(Color(_colors.accent, 0.16), 999)
		badge_style.content_margin_left = 10
		badge_style.content_margin_right = 10
		badge_style.content_margin_top = 4
		badge_style.content_margin_bottom = 4
		badge.add_theme_stylebox_override("panel", badge_style)
		# 강조색 글자는 흰/크림 바탕 대비가 모자라서 기본 글자색으로 쓴다.
		badge.add_child(UIKit.styled_label(badge_text, _colors.text_primary, 12))
		badge_row.add_child(badge)
	badge_row.add_child(UIKit.styled_label("실수 %d회" % GameManager.total_mistakes, _colors.text_secondary, 12))

	vbox.add_child(_build_comparison_card(elapsed))

	if GameManager.is_daily_puzzle:
		var rank_row := _info_row("순위 기록 중…")
		_rank_label = rank_row.get_meta("label")
		var view_button := Button.new()
		view_button.text = "보기"
		view_button.flat = true
		view_button.focus_mode = Control.FOCUS_NONE
		view_button.custom_minimum_size = Vector2(UIKit.MIN_TOUCH, UIKit.MIN_TOUCH)
		view_button.add_theme_color_override("font_color", _colors.text_primary)
		view_button.add_theme_font_size_override("font_size", 13)
		view_button.pressed.connect(_on_view_leaderboard_pressed)
		(rank_row.get_meta("row") as HBoxContainer).add_child(view_button)
		vbox.add_child(rank_row)

	if _reward_requested():
		var reward_row := _info_row("데일리 보상" if GameManager.is_daily_puzzle else "완료 보상")
		_reward_value_label = UIKit.styled_label("확인 중…", _colors.text_primary, 13)
		UIKit.pin_default_font(_reward_value_label)
		(reward_row.get_meta("row") as HBoxContainer).add_child(_reward_value_label)
		vbox.add_child(reward_row)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	var back_button := Button.new()
	back_button.text = "메인으로"
	back_button.custom_minimum_size = Vector2(0, 48)
	back_button.focus_mode = Control.FOCUS_NONE
	UIKit.apply_flat_button(back_button, _colors.accent, _colors.text_oninverse, 999)
	back_button.pressed.connect(_on_back_to_main_pressed)
	vbox.add_child(back_button)

	return page

func _best_badge_text(info: Dictionary, elapsed: float) -> String:
	if info.is_empty():
		return ""
	var previous_best: float = info.get("previous_best", -1.0)
	if previous_best < 0.0:
		return "첫 완료 기록"
	if bool(info.get("is_new_best", false)):
		return "새 최고 기록!"
	return "최고 기록까지 %d초" % ceili(elapsed - previous_best)

func _build_comparison_card(elapsed: float) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 22))
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 20)
	card.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	var difficulty := GameManager.current_difficulty
	var mode := GameManager.current_mode
	var mode_text := "도전" if mode == GameManager.GameMode.CHALLENGE else "일반"
	vbox.add_child(UIKit.styled_label("내 %s·%s 기록과 비교" % [SettingsManager.difficulty_label(difficulty), mode_text], _colors.text_primary, 13))

	var stats := StatsManager.get_stats(difficulty, mode)
	var completions: int = int(stats["completions"])
	if completions <= 1:
		var first := UIKit.styled_label("첫 기록이라 아직 비교할 기록이 없어요.", _colors.text_secondary, 12)
		first.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(first)
		return card

	var best: float = stats["best_seconds"]
	var average := StatsManager.get_average_seconds(difficulty, mode)
	var longest := maxf(elapsed, maxf(best, average))
	vbox.add_child(_bar_row("이번 판", elapsed, longest, _colors.accent, true))
	vbox.add_child(_bar_row("최고", best, longest, _colors.text_primary, false))
	vbox.add_child(_bar_row("평균 (%d회)" % completions, average, longest, _colors.grid_line, false))
	return card

func _bar_row(label_text: String, seconds: float, longest: float, fill: Color, emphasize: bool) -> VBoxContainer:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var header := HBoxContainer.new()
	row.add_child(header)
	var text_color: Color = _colors.text_primary if emphasize else _colors.text_secondary
	var name_label := UIKit.styled_label(label_text, text_color, 12)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(name_label)
	header.add_child(UIKit.styled_label(UIKit.format_seconds(seconds), text_color, 12))

	var track := PanelContainer.new()
	track.custom_minimum_size = Vector2(0, 10)
	track.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_base, 999))
	row.add_child(track)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 0)
	track.add_child(bar)
	var ratio := clampf(seconds / longest, 0.04, 1.0) if longest > 0.0 else 0.04
	var filled := Panel.new()
	filled.add_theme_stylebox_override("panel", UIKit.panel_style(fill, 999))
	filled.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	filled.size_flags_stretch_ratio = ratio
	bar.add_child(filled)
	var rest := Control.new()
	rest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rest.size_flags_stretch_ratio = maxf(1.0 - ratio, 0.0001)
	bar.add_child(rest)
	return row

# 흰 카드 한 줄: 왼쪽 설명 + 오른쪽 자리(호출부가 채움).
func _info_row(text: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 16))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	panel.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.custom_minimum_size = Vector2(0, UIKit.MIN_TOUCH)
	margin.add_child(row)
	var label := UIKit.styled_label(text, _colors.text_primary, 13)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	panel.set_meta("label", label)
	panel.set_meta("row", row)
	return panel

func _reward_requested() -> bool:
	# game.gd가 보상 청구를 보내는 조건과 같다(데일리 또는 일반 모드).
	return GameManager.is_daily_puzzle or GameManager.current_mode == GameManager.GameMode.NORMAL

# ---------- 서버 응답 ----------

func _on_reward_claimed(pix_granted: int, _balance: int) -> void:
	_reward_pending = false
	if _reward_value_label != null:
		_reward_value_label.text = "픽 +%d" % pix_granted if pix_granted > 0 else "오늘은 이미 받았어요"
		# 데일리 월간 보너스(이번 달 7/14/21/28회째)를 같이 받았으면 따로 적는다.
		if ShopClient.last_milestone_bonus > 0:
			_reward_value_label.text += " · %d회 보너스 +%d" % [ShopClient.last_month_count, ShopClient.last_milestone_bonus]
	var total := pix_granted + ShopClient.last_milestone_bonus
	if _reward_chip != null and total > 0:
		_reward_chip_label.text = "픽 +%d" % total
		_reward_chip.visible = true

# ShopClient의 실패 신호는 요청을 가리지 않는다. 보상을 기다리는 중일 때만 보상 실패로 본다.
func _on_reward_request_failed() -> void:
	if not _reward_pending:
		return
	_reward_pending = false
	if _reward_value_label != null:
		# 네트워크 문제면 ShopClient가 적어뒀다가 다음 실행 때 다시 청구한다.
		_reward_value_label.text = "연결되면 다시 받아요" if ShopClient.last_claim_queued else "받지 못했어요"

# 데일리 순위 제출 결과. 세 경우를 모두 적는다 — 성공만 말하면 침묵이 "실패"와 "아직 응답
# 안 옴"을 둘 다 뜻하게 되어 헷갈린다. already_submitted는 오늘 이 데일리 점수가 이미 다른
# 시도로 기록돼 있어 이번 판은 반영되지 않았다는 뜻이다(서버가 처음 성공한 한 번만 남긴다).
func _on_submit_finished(success: bool, already_submitted: bool) -> void:
	if _rank_label == null:
		return
	if not success:
		_rank_label.text = "순위 제출에 실패했어요. 기록은 저장됐어요."
	elif already_submitted:
		_rank_label.text = "오늘 순위는 이미 기록돼 있어요"
	else:
		_rank_label.text = "오늘의 순위에 기록됐어요"

# GameManager.daily_date는 "YYYYMMDD"(UTC 기준). 화면에는 "9월 5일"처럼 보여준다.
func _daily_date_text() -> String:
	var raw := GameManager.daily_date
	if raw.length() != 8 or not raw.is_valid_int():
		return "오늘"
	return "%d월 %d일" % [int(raw.substr(4, 2)), int(raw.substr(6, 2))]

# ---------- 페이지 넘기기 ----------

func _layout_pages() -> void:
	if _pages_clip == null:
		return
	var page_size := _pages_clip.size
	for i in _pages.size():
		_pages[i].position = Vector2(page_size.x * i, 0)
		_pages[i].size = page_size
	if _snap_tween == null or not _snap_tween.is_running():
		_pages_row.position.x = -page_size.x * _page

func _on_auto_advance() -> void:
	if not _user_interacted and _page == 0 and is_inside_tree():
		_go_to_page(1)

func go_to_page(index: int) -> void:
	_go_to_page(index)

func _go_to_page(index: int) -> void:
	_page = clampi(index, 0, PAGE_COUNT - 1)
	if _snap_tween != null:
		_snap_tween.kill()
	_snap_tween = create_tween()
	_snap_tween.tween_property(_pages_row, "position:x", -_pages_clip.size.x * _page, SNAP_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_update_dots()

func _update_dots() -> void:
	for i in _dots.size():
		_dots[i].add_theme_stylebox_override("panel", UIKit.panel_style(_colors.accent if i == _page else _colors.grid_line, 999))

# 터치와 마우스를 모두 받되, 한쪽이 다른 쪽을 흉내 낸 이벤트(DEVICE_ID_EMULATION)는 버린다 —
# 안드로이드에서 터치 한 번이 마우스 이벤트로도 한 번 더 들어와 두 번 처리된다.
func _on_pages_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var press_x := 0.0
	var is_press := false
	var is_release := false
	if event is InputEventScreenTouch:
		is_press = (event as InputEventScreenTouch).pressed
		is_release = not is_press
		press_x = (event as InputEventScreenTouch).position.x
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		is_press = (event as InputEventMouseButton).pressed
		is_release = not is_press
		press_x = (event as InputEventMouseButton).position.x
	elif event is InputEventScreenDrag or (event is InputEventMouseMotion and _dragging):
		if _dragging:
			var x: float = (event as InputEventScreenDrag).position.x if event is InputEventScreenDrag else (event as InputEventMouseMotion).position.x
			var width := _pages_clip.size.x
			_pages_row.position.x = clampf(_row_start_x + (x - _drag_start_x), -width * (PAGE_COUNT - 1), 0.0)
		return

	if is_press:
		_user_interacted = true
		_dragging = true
		_drag_start_x = press_x
		if _snap_tween != null:
			_snap_tween.kill()
		_row_start_x = _pages_row.position.x
	elif is_release and _dragging:
		_dragging = false
		var dx := press_x - _drag_start_x
		var threshold := _pages_clip.size.x * SWIPE_THRESHOLD_RATIO
		var target := _page
		if dx <= -threshold:
			target = _page + 1
		elif dx >= threshold:
			target = _page - 1
		_go_to_page(target)

# ---------- 진입 애니메이션 · 이동 ----------

func _play_intro() -> void:
	_pages_clip.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(_pages_clip, "modulate:a", 1.0, 0.25)

func _on_view_leaderboard_pressed() -> void:
	get_tree().change_scene_to_file(LEADERBOARD_SCENE)

func _on_back_to_main_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)

# 안드로이드 하드웨어 뒤로가기. project.godot의 quit_on_go_back을 껐기 때문에
# 화면마다 직접 받아야 한다(안 받으면 버튼이 먹통이 된다).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_back_to_main_pressed()
