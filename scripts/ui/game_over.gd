extends Control

# main.gd/puzzle_complete.gd와 같은 방식(코드로 전체 조립 + 진입 애니메이션)으로
# 작성. 카드가 튕기듯 등장한 뒤 살짝 좌우로 흔들리고(실패 피드백), 통계 줄이
# 순서대로 나타나고, 마지막에 버튼 두 개가 1초 뒤 페이드인한다.

const GAME_SCENE := "res://scenes/Game.tscn"
const MAIN_SCENE := "res://scenes/Main.tscn"
const BUTTON_DELAY_SECONDS := 1.0
const TOAST_SECONDS := 1.6
# "광고 보고 이어하기" 성공 시 되돌려줄 실수 횟수(도전 모드 제한 5회 중 3회 —
# pricing.xlsx "정오 3/5 상태로 되살리기" 기준). 새 퍼즐이 아니라 방금 실패한
# 판 그대로(GameManager.current_puzzle) 이어가되, 실수만 완전히 0으로 돌려주면
# 너무 관대해서 2번의 기회만 더 준다.
const CONTINUE_MISTAKE_COUNT := 3

var _colors: Dictionary
var _background: ColorRect
var _card: PanelContainer
var _stagger_items: Array = []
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

	_background = ColorRect.new()
	_background.color = _colors.bg_base
	_background.anchor_right = 1.0
	_background.anchor_bottom = 1.0
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background.modulate.a = 0.0
	add_child(_background)

	var center := CenterContainer.new()
	center.anchor_right = 1.0
	center.anchor_bottom = 1.0
	add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(280, 0)
	_card.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 22))
	_card.modulate.a = 0.0
	_card.scale = Vector2(0.85, 0.85)
	center.add_child(_card)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 28)
	_card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 18)
	margin.add_child(vbox)

	var title := UIKit.styled_label("게임 오버", _colors.danger, 24)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var subtitle := UIKit.styled_label("실수를 %d회 넘었어요" % GameManager.mistake_limit, _colors.text_secondary, 13)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(subtitle)
	_stagger_items.append(subtitle)

	var difficulty_text: String = SettingsManager.difficulty_label(GameManager.current_difficulty)
	var info_row := _build_stat_row("난이도", "%s · %dx%d" % [difficulty_text, GameManager.current_puzzle.size, GameManager.current_puzzle.size])
	vbox.add_child(info_row)
	_stagger_items.append(info_row)

	var time_row := _build_stat_row("진행 시간", UIKit.format_seconds(GameManager.elapsed_seconds))
	vbox.add_child(time_row)
	_stagger_items.append(time_row)

	var button_col := VBoxContainer.new()
	button_col.add_theme_constant_override("separation", 10)

	# "광고 보고 이어하기"가 주된 선택지라 강조색으로 위에 크게, 재시도/포기하기는
	# 보조 선택지로 아래 한 줄에 나란히.
	_watch_ad_button = Button.new()
	_watch_ad_button.text = "광고 보고 이어하기"
	_watch_ad_button.custom_minimum_size = Vector2(0, 48)
	_watch_ad_button.focus_mode = Control.FOCUS_NONE
	_watch_ad_button.disabled = true
	UIKit.apply_flat_button(_watch_ad_button, _colors.accent, _colors.text_oninverse, 999)
	_watch_ad_button.pressed.connect(_on_watch_ad_pressed)
	button_col.add_child(_watch_ad_button)

	var button_row := HBoxContainer.new()
	button_row.add_theme_constant_override("separation", 10)

	_give_up_button = Button.new()
	_give_up_button.text = "포기하기"
	_give_up_button.custom_minimum_size = Vector2(0, 44)
	_give_up_button.focus_mode = Control.FOCUS_NONE
	_give_up_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_give_up_button.disabled = true
	UIKit.apply_flat_button(_give_up_button, _colors.bg_base, _colors.text_primary, 999, _colors.grid_line, 1)
	_give_up_button.pressed.connect(_on_give_up_pressed)
	button_row.add_child(_give_up_button)

	_retry_button = Button.new()
	_retry_button.text = "재시도"
	_retry_button.custom_minimum_size = Vector2(0, 44)
	_retry_button.focus_mode = Control.FOCUS_NONE
	_retry_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_retry_button.disabled = true
	UIKit.apply_flat_button(_retry_button, _colors.bg_base, _colors.text_primary, 999, _colors.grid_line, 1)
	_retry_button.pressed.connect(_on_retry_pressed)
	button_row.add_child(_retry_button)

	button_col.add_child(button_row)

	button_col.modulate.a = 0.0
	vbox.add_child(button_col)
	_button_col = button_col

func _build_stat_row(label_text: String, value_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	var label := UIKit.styled_label(label_text, _colors.text_secondary, 13)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 라벨이 늘어나는 쪽이므로 여기서 줄여야 오른쪽 값이 카드 밖으로 안 밀린다.
	# clip_text가 없으면 Label의 최소 폭이 글자 폭이라, 폭 넓은 폰트에서는
	# 라벨+값 합이 카드보다 길어지고 값이 잘려 보인다.
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true
	row.add_child(label)
	row.add_child(UIKit.styled_label(value_text, _colors.text_primary, 15))
	return row


func _play_intro() -> void:
	_card.pivot_offset = _card.size / 2.0
	var card_home_x := _card.position.x

	var bg_tween := create_tween()
	bg_tween.tween_property(_background, "modulate:a", 1.0, 0.2)

	var card_tween := create_tween()
	card_tween.set_parallel(true)
	card_tween.tween_property(_card, "modulate:a", 1.0, 0.3)
	card_tween.tween_property(_card, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# 살짝 좌우로 흔들리는 "실패" 피드백. 진폭이 점점 줄어들며 원위치로 돌아온다.
	var shake_tween := create_tween()
	shake_tween.tween_interval(0.32)
	for offset in [8.0, -6.0, 4.0, -2.0, 0.0]:
		shake_tween.tween_property(_card, "position:x", card_home_x + offset, 0.06)

	for i in _stagger_items.size():
		var item: Control = _stagger_items[i]
		var target_y := item.position.y
		item.modulate.a = 0.0
		item.position.y = target_y + 12.0
		var item_tween := create_tween()
		item_tween.set_parallel(true)
		item_tween.tween_property(item, "modulate:a", 1.0, 0.25).set_delay(0.35 + i * 0.08)
		item_tween.tween_property(item, "position:y", target_y, 0.25).set_delay(0.35 + i * 0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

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

# 목숨(mistake_count)만 되돌린다. 누적 실수(total_mistakes)는 그대로 둬서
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
