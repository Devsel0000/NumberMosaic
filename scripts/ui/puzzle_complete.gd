extends Control

# main.gd/settings.gd/game.gd와 같은 방식(코드로 전체 조립)으로 작성.
# 화면 진입 애니메이션: 배경이 살짝 페이드인 → 카드가 튕기듯 확대되며 등장 →
# 제목이 한 번 통통 튀고 → 통계 줄들이 순서대로 위로 슬라이드하며 나타나고 →
# 마지막에 "메인으로" 버튼이 1초 뒤 페이드인(그 전까지는 눌리지 않음).

const MAIN_SCENE := "res://scenes/Main.tscn"
const BUTTON_DELAY_SECONDS := 1.0

var _colors: Dictionary
var _background: ColorRect
var _card: PanelContainer
var _title: Label
var _stagger_items: Array = []
var _back_button: Button

func _ready() -> void:
	_colors = Palette.current()
	_build_ui()
	call_deferred("_play_intro")
	# game.gd가 완료 시점에 이미 보상 청구를 보내놨다(ShopClient.claim_reward) —
	# 응답은 이 화면이 뜬 뒤에 도착하므로 여기서 받아서 토스트로 보여준다.
	# pix_granted가 0이면(이미 오늘 받았거나 실패) 조용히 넘어간다.
	ShopClient.reward_claimed.connect(_on_reward_claimed)
	# 데일리 재도전 정책(처음 성공한 한 번만 리더보드 반영) 안내. game.gd가
	# 완료 시점에 이미 제출을 보내놨고, 응답은 이 화면에서 받는다.
	LeaderboardClient.submit_finished.connect(_on_submit_finished)

func _on_reward_claimed(pix_granted: int, _balance: int) -> void:
	if pix_granted > 0:
		_show_pix_toast(pix_granted)

# 데일리 순위 제출 결과. **세 경우를 모두 알린다.**
#
# 예전엔 already_submitted일 때만 말하고 정상 제출은 침묵했다. 그런데 데일리를
# 처음 깬 경우가 바로 그 침묵 경로라, 화면에도 데일리 표시가 없고 토스트도 없어서
# "완성했는데 아무 일도 안 일어난다"가 됐다. 성공을 말하기로 한 이상 실패도
# 말해야 한다 — 성공만 말하면 침묵이 "실패"와 "아직 응답 안 옴" 둘 다를 뜻하게
# 되어 더 헷갈린다.
#
# already_submitted는 "요청은 성공했지만 오늘 이 데일리 점수는 이미 다른 시도로
# 기록돼 있어서 반영되지 않았다"는 뜻이다(정상 완료는 매번 제출을 시도하고
# 서버가 처음 것만 남기므로, 두 번째 이후 완료마다 뜬다 — 스팸이 아니라 매번
# 정확한 사실이다).
#
# 기준선(오프셋)은 넘기지 않는다 — UIKit이 최대 3줄까지 알아서 쌓아주므로
# 같은 화면에서는 같은 기준선을 써야 간격이 맞는다.
func _on_submit_finished(success: bool, already_submitted: bool) -> void:
	if not success:
		UIKit.show_toast(self, _colors, "순위 제출에 실패했어요. 기록은 저장됐어요.", 2.4)
	elif already_submitted:
		UIKit.show_toast(self, _colors, "오늘 순위는 이미 기록돼 있어요 — 이번 판은 반영되지 않아요.", 2.4)
	else:
		UIKit.show_toast(self, _colors, "오늘의 순위에 기록됐어요!", 2.0)

func _show_pix_toast(pix: int) -> void:
	UIKit.show_toast(self, _colors, "픽 %d개 획득!" % pix, 2.0, 90.0, _colors.accent)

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

	_title = UIKit.styled_label("축하합니다!", _colors.text_primary, 24)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_title)

	# 데일리는 일반 게임과 다른 판이라는 걸 화면에서도 알 수 있어야 한다 —
	# 예전엔 완료 화면이 완전히 동일해서 무엇을 깬 건지 구분이 안 됐다.
	var subtitle_text := "오늘의 데일리 퍼즐을 완성했어요" if GameManager.is_daily_puzzle else "퍼즐을 완성했어요"
	var subtitle := UIKit.styled_label(subtitle_text, _colors.text_secondary, 13)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(subtitle)
	_stagger_items.append(subtitle)

	if GameManager.is_daily_puzzle:
		var daily_row := _build_stat_row("데일리", _daily_date_text())
		vbox.add_child(daily_row)
		_stagger_items.append(daily_row)

	var time_row := _build_stat_row("완료 시간", UIKit.format_seconds(GameManager.elapsed_seconds))
	vbox.add_child(time_row)
	_stagger_items.append(time_row)

	# 광고로 이어하기를 했어도 실제로 틀린 총 횟수를 보여준다(리더보드 제출값과 동일).
	var mistake_row := _build_stat_row("이번 판 실수", "%d회" % GameManager.total_mistakes)
	vbox.add_child(mistake_row)
	_stagger_items.append(mistake_row)

	var stats_label := UIKit.styled_label(_build_history_text(), _colors.text_secondary, 12)
	stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(stats_label)
	_stagger_items.append(stats_label)

	_back_button = Button.new()
	_back_button.text = "메인으로"
	_back_button.custom_minimum_size = Vector2(0, 48)
	_back_button.focus_mode = Control.FOCUS_NONE
	_back_button.disabled = true
	_back_button.modulate.a = 0.0
	UIKit.apply_flat_button(_back_button, _colors.accent, _colors.text_oninverse, 999)
	_back_button.pressed.connect(_on_back_to_main_pressed)
	vbox.add_child(_back_button)

	# 초반엔 안 보이는 상태에서 시작하니까, 뒤에 숨어있는 요소들 위로도 클릭이
	# 새지 않게 카드 전체를 우선 하나의 오버레이로 다룬다(별도 처리 불필요 —
	# 각 요소가 자기 rect 안에서만 클릭을 받으므로 자연히 안전).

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

# GameManager.daily_date는 "YYYYMMDD"(UTC 기준). 화면에는 "9월 5일"처럼 보여준다.
# 값이 비었거나 형식이 이상하면 "오늘"로 물러선다 — 여기서 깨질 이유가 없다.
func _daily_date_text() -> String:
	var raw := GameManager.daily_date
	if raw.length() != 8 or not raw.is_valid_int():
		return "오늘"
	return "%d월 %d일" % [int(raw.substr(4, 2)), int(raw.substr(6, 2))]

func _build_history_text() -> String:
	var difficulty := GameManager.current_difficulty
	var mode := GameManager.current_mode
	var stats := StatsManager.get_stats(difficulty, mode)
	var difficulty_text: String = SettingsManager.difficulty_label(difficulty)
	var mode_text := "도전" if mode == GameManager.GameMode.CHALLENGE else "일반"
	var best_seconds: float = stats["best_seconds"]
	var average_seconds := StatsManager.get_average_seconds(difficulty, mode)
	return "%s·%s 기록: %d회 완료 / 최고 %s / 평균 %s" % [
		difficulty_text,
		mode_text,
		stats["completions"],
		UIKit.format_seconds_or_dash(best_seconds),
		UIKit.format_seconds_or_dash(average_seconds),
	]

# 레이아웃이 한 프레임 정렬을 마친 뒤(call_deferred) 실행해야 카드/제목의 실제
# 크기를 기준으로 pivot_offset(확대 중심점)을 잡을 수 있다.
func _play_intro() -> void:
	_card.pivot_offset = _card.size / 2.0
	_title.pivot_offset = _title.size / 2.0

	var bg_tween := create_tween()
	bg_tween.tween_property(_background, "modulate:a", 1.0, 0.2)

	var card_tween := create_tween()
	card_tween.set_parallel(true)
	card_tween.tween_property(_card, "modulate:a", 1.0, 0.3)
	card_tween.tween_property(_card, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var title_tween := create_tween()
	title_tween.tween_interval(0.25)
	title_tween.tween_property(_title, "scale", Vector2(1.12, 1.12), 0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	title_tween.tween_property(_title, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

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
	button_tween.tween_callback(func() -> void: _back_button.disabled = false)
	button_tween.tween_property(_back_button, "modulate:a", 1.0, 0.3)

func _on_back_to_main_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)

# 안드로이드 하드웨어 뒤로가기. project.godot의 quit_on_go_back을 껐기 때문에
# 화면마다 직접 받아야 한다(안 받으면 버튼이 먹통이 된다).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_back_to_main_pressed()
