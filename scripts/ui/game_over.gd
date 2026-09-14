extends Control

# 게임 오버 화면(docs/design/end-screens 시안 B, 2026-09-14). 어디까지 풀었고 어디서 틀렸는지를
# 판 그대로 보여준다. 예전엔 카드에 난이도·진행 시간 두 줄만 있어서, 이어하기를 할지 판단할
# 근거(얼마나 남았는지)가 없었다.
#
# 판 그림은 BoardPreview(PROGRESS 모드)가 그린다 — 확정한 칸은 채움/비움 색, 아직 안 건드린
# 칸은 기본 칸 색, 틀렸던 칸(GameManager.mistake_cells)은 danger.
#
# 버튼은 BUTTON_DELAY_SECONDS 뒤에 눌린다(실수 5번째 탭이 그대로 버튼을 누르는 걸 막는다).

const GAME_SCENE := "res://scenes/Game.tscn"
const MAIN_SCENE := "res://scenes/Main.tscn"
const BUTTON_DELAY_SECONDS := 1.0
const TOAST_SECONDS := 1.6
# "광고 보고 이어하기" 성공 시 되돌려줄 실수 횟수(도전 모드 제한 5회 중 3회 —
# pricing.xlsx "정오 3/5 상태로 되살리기" 기준). 새 퍼즐이 아니라 방금 실패한
# 판 그대로(GameManager.current_puzzle) 이어가되, 실수만 완전히 0으로 돌려주면
# 너무 관대해서 2번의 기회만 더 준다.
const CONTINUE_MISTAKE_COUNT := 3
const SIDE_MARGIN := 20

var _colors: Dictionary
var _content: Control
var _watch_ad_button: Button
var _retry_button: Button
var _give_up_button: Button
var _button_col: VBoxContainer

func _ready() -> void:
	_colors = Palette.current()
	AdManager.ad_watch_finished.connect(_on_ad_watch_finished)
	AdManager.ad_watch_failed.connect(_on_ad_watch_failed)
	_build_ui()
	call_deferred("_play_intro")

func _build_ui() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0

	var background := ColorRect.new()
	background.color = _colors.bg_base
	background.anchor_right = 1.0
	background.anchor_bottom = 1.0
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margin := MarginContainer.new()
	margin.anchor_right = 1.0
	margin.anchor_bottom = 1.0
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, SIDE_MARGIN)
	UIKit.apply_safe_top_margin(margin, self, 8)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)
	_content = margin

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	margin.add_child(vbox)

	var puzzle := GameManager.current_puzzle

	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 4)
	vbox.add_child(header)
	var context := UIKit.styled_label(_context_text(), _colors.text_secondary, 12)
	context.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(context)
	var title := UIKit.styled_label("실수 %d번째에서 멈췄어요" % GameManager.mistake_limit, _colors.text_primary, 24)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(title)

	if puzzle != null:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 22))
		card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var card_margin := MarginContainer.new()
		for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
			card_margin.add_theme_constant_override(side, 14)
		card.add_child(card_margin)
		var max_width := 384.0 - SIDE_MARGIN * 2 - 28
		card_margin.add_child(BoardPreview.create(_colors, puzzle, BoardPreview.Mode.PROGRESS, GameManager.mistake_cells, max_width))
		vbox.add_child(card)
		vbox.add_child(_build_progress_block(puzzle))

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	_button_col = VBoxContainer.new()
	_button_col.add_theme_constant_override("separation", 8)
	vbox.add_child(_button_col)

	# 이어하기가 실제로 무엇을 하는지(실수가 몇으로 돌아가는지)를 버튼에 적는다.
	_watch_ad_button = Button.new()
	_watch_ad_button.text = "광고 보고 이어하기 · 실수 %d/%d" % [CONTINUE_MISTAKE_COUNT, GameManager.mistake_limit]
	_watch_ad_button.custom_minimum_size = Vector2(0, 48)
	_watch_ad_button.focus_mode = Control.FOCUS_NONE
	_watch_ad_button.disabled = true
	UIKit.apply_flat_button(_watch_ad_button, _colors.accent, _colors.text_oninverse, 999)
	_watch_ad_button.pressed.connect(_on_watch_ad_pressed)
	_button_col.add_child(_watch_ad_button)

	var button_row := HBoxContainer.new()
	button_row.add_theme_constant_override("separation", 8)
	_button_col.add_child(button_row)

	_give_up_button = Button.new()
	_give_up_button.text = "포기하기"
	_give_up_button.custom_minimum_size = Vector2(0, UIKit.MIN_TOUCH)
	_give_up_button.focus_mode = Control.FOCUS_NONE
	_give_up_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_give_up_button.disabled = true
	UIKit.apply_flat_button(_give_up_button, _colors.bg_surface, _colors.text_primary, 999, _colors.grid_line, 1)
	_give_up_button.pressed.connect(_on_give_up_pressed)
	button_row.add_child(_give_up_button)

	_retry_button = Button.new()
	_retry_button.text = "재시도"
	_retry_button.custom_minimum_size = Vector2(0, UIKit.MIN_TOUCH)
	_retry_button.focus_mode = Control.FOCUS_NONE
	_retry_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_retry_button.disabled = true
	UIKit.apply_flat_button(_retry_button, _colors.bg_surface, _colors.text_primary, 999, _colors.grid_line, 1)
	_retry_button.pressed.connect(_on_retry_pressed)
	button_row.add_child(_retry_button)

func _context_text() -> String:
	var puzzle := GameManager.current_puzzle
	var difficulty_text: String = SettingsManager.difficulty_label(GameManager.current_difficulty)
	var size_text := "%d×%d" % [puzzle.size, puzzle.size] if puzzle != null else ""
	var mode_text := "데일리" if GameManager.is_daily_puzzle else ("도전" if GameManager.current_mode == GameManager.GameMode.CHALLENGE else "일반")
	return "%s %s %s · %s" % [difficulty_text, size_text, mode_text, UIKit.format_seconds(GameManager.elapsed_seconds)]

# 확정한 칸 수(채움·비움으로 정한 칸) + 막대 + "틀렸던 칸" 범례.
func _build_progress_block(puzzle: PuzzleModel) -> VBoxContainer:
	var total := puzzle.size * puzzle.size
	var decided := 0
	for y in puzzle.size:
		for x in puzzle.size:
			var state: int = puzzle.cell_states[y][x]
			if state == GameManager.CellState.FILLED or state == GameManager.CellState.WHITE:
				decided += 1

	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 8)

	var row := HBoxContainer.new()
	block.add_child(row)
	var label := UIKit.styled_label("확정한 칸", _colors.text_secondary, 13)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(UIKit.styled_label("%d / %d" % [decided, total], _colors.text_primary, 13))

	var track := PanelContainer.new()
	track.custom_minimum_size = Vector2(0, 8)
	track.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.grid_line, 999))
	block.add_child(track)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 0)
	track.add_child(bar)
	var ratio := clampf(float(decided) / float(total), 0.0, 1.0)
	if ratio > 0.0:
		var filled := Panel.new()
		filled.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.text_primary, 999))
		filled.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		filled.size_flags_stretch_ratio = ratio
		bar.add_child(filled)
	var rest := Control.new()
	rest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rest.size_flags_stretch_ratio = maxf(1.0 - ratio, 0.0001)
	bar.add_child(rest)

	if not GameManager.mistake_cells.is_empty():
		var legend := HBoxContainer.new()
		legend.add_theme_constant_override("separation", 6)
		block.add_child(legend)
		var swatch := Panel.new()
		swatch.custom_minimum_size = Vector2(10, 10)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		swatch.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.danger, 3))
		legend.add_child(swatch)
		legend.add_child(UIKit.styled_label("틀렸던 칸", _colors.text_secondary, 12))

	return block

func _play_intro() -> void:
	_content.modulate.a = 0.0
	_button_col.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(_content, "modulate:a", 1.0, 0.25)

	var button_tween := create_tween()
	button_tween.tween_interval(BUTTON_DELAY_SECONDS)
	button_tween.tween_callback(func() -> void:
		_watch_ad_button.disabled = false
		_retry_button.disabled = false
		_give_up_button.disabled = false
	)
	button_tween.tween_property(_button_col, "modulate:a", 1.0, 0.3)

# 데일리는 반드시 "같은 판"을 다시 푼다. 예전엔 여기서 무작위 시드로 새 판을
# 만들었는데, is_daily_puzzle이 켜진 채로 남아 있어서 그 새 판의 기록이 오늘의
# 데일리 순위로 제출됐다 — 쉬운 판이 나올 때까지 리트라이하면 1위도 가능했다.
# 지금은 GameManager.restart_current_puzzle()이 데일리/일반을 구분해서 처리한다.
func _on_retry_pressed() -> void:
	var difficulty := GameManager.current_difficulty
	GameManager.restart_current_puzzle()
	AdManager.add_ad_count_for_difficulty(difficulty)
	get_tree().change_scene_to_file(GAME_SCENE)

func _on_give_up_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)

# 새 퍼즐이 아니라 방금 실패한 판(GameManager.current_puzzle)을 그대로 이어간다
# — game.gd의 _ready()는 current_puzzle이 이미 있으면 새로 만들지 않고 그대로
# 이어서 그리므로, 여기선 실수 횟수만 되돌리고 씬만 다시 불러오면 된다.
func _on_watch_ad_pressed() -> void:
	_watch_ad_button.disabled = true
	# 여기서 AdManager.add_ad_count()를 부르지 않는다. 전면광고 페이싱 카운트는
	# "게임을 플레이했다"는 행동만 쌓아야 한다 — 광고를 보러 들어온 순간에 또
	# 쌓으면, 적립량(30)이 임계값(30)과 같아서 전면광고가 먼저 뜨고 곧이어
	# 보상형 광고가 뜬다(광고 두 개 연속). AdManager.add_ad_count 주석 참고.
	AdManager.show_rewarded_ad()

# 목숨(mistake_count)만 되돌린다. 누적 실수(total_mistakes)와 틀렸던 칸 기록은 그대로 둬서
# 리더보드에는 실제로 틀린 횟수가 정직하게 올라가게 한다.
func _on_ad_watch_finished() -> void:
	GameManager.mistake_count = CONTINUE_MISTAKE_COUNT
	get_tree().change_scene_to_file(GAME_SCENE)

# 광고 실패 사유를 사람 말로 바꾼다. 예전엔 어떤 실패든 "준비 중"이라고 했는데,
# 플러그인을 붙인 뒤로는 그게 거짓말이 된다 — 광고가 준비돼 있는데 아직 안
# 불러와졌을 뿐인 경우와, 정말로 기능이 없는 경우를 사용자가 구분할 수 없다.
func _ad_failure_message(reason: String) -> String:
	match reason:
		"ads_unavailable":
			return "광고 기능은 아직 준비 중이에요."
		"not_ready":
			return "광고를 아직 불러오지 못했어요. 잠시 후 다시 시도해 주세요."
		_:
			return "광고를 재생하지 못했어요. 잠시 후 다시 시도해 주세요."

func _on_ad_watch_failed(reason: String) -> void:
	_watch_ad_button.disabled = false
	_show_toast(_ad_failure_message(reason))

func _show_toast(text: String) -> void:
	UIKit.show_toast(self, _colors, text, TOAST_SECONDS)

# 안드로이드 하드웨어 뒤로가기. project.godot의 quit_on_go_back을 껐기 때문에
# 화면마다 직접 받아야 한다(안 받으면 버튼이 먹통이 된다).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# 게임오버에서 뒤로가기는 "포기하기"와 같다.
		_on_give_up_pressed()
