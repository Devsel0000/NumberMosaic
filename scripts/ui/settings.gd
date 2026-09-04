extends Control

# main.gd와 같은 방식(코드로 전체 조립)으로 새로 작성. docs/design/Settings.dc.html
# 목업 기준이되, 아래 두 가지는 목업과 다르게 결정된 사항을 반영한다:
#   - 난이도 프리셋(쉬움/보통/어려움) 4버튼은 홈 화면에 이미 있으므로 여기서는
#     중복시키지 않고, "커스텀 난이도 사용" 토글 + 슬라이더만 둔다.
#   - 저장 버튼 없이 모든 변경을 즉시 SettingsManager.save_settings()로 반영한다.

const MAIN_SCENE := "res://scenes/Main.tscn"
const CUSTOMIZE_SCENE := "res://scenes/Customize.tscn"
const TUTORIAL_SCENE := "res://scenes/Tutorial.tscn"

signal _confirm_resolved(result: bool)

var _colors: Dictionary

func _ready() -> void:
	_refresh()

func _refresh() -> void:
	UIKit.clear_children(self)
	_colors = Palette.current()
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

	root.add_child(_build_top_bar())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 20)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 20)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 26)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(content)

	content.add_child(_build_difficulty_section())
	content.add_child(_build_toggle_row(
		"도전 모드",
		"오답 표시 + 실수 %d회 제한. 데일리 퍼즐은 항상 도전 모드로 진행됩니다." % GameManager.mistake_limit,
		SettingsManager.challenge_mode_default,
		_on_challenge_toggle_pressed
	))
	# 튜토리얼은 첫 실행 때 한 번만 뜨고 끝이라, 다시 보고 싶어도 방법이 없었다.
	content.add_child(_build_action_row("게임 방법 다시 보기", "단서 읽는 법과 도구 사용법을 다시 봅니다.", "보기", _on_tutorial_pressed))

	# 뒤로가기 버튼 대신, 다른 화면과 같은 하단 탭바를 둔다(항상 떠 있는 내비게이션).
	root.add_child(UIKit.build_bottom_tab_bar(_colors, "settings", _on_customize_pressed, _on_back_pressed, Callable()))

func _build_top_bar() -> MarginContainer:
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 20)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 8)

	margin.add_child(UIKit.styled_label("설정", _colors.text_primary, 20))

	return margin

func _build_difficulty_section() -> VBoxContainer:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.add_child(UIKit.styled_label("난이도", _colors.text_primary, 15))

	var is_custom := SettingsManager.difficulty == SettingsManager.Difficulty.CUSTOM
	vbox.add_child(_build_toggle_row(
		"커스텀 난이도 사용",
		"켜면 아래 슬라이더로 격자 크기와 단서 공개 비율을 직접 조절할 수 있어요. 끄면 보통 난이도로 돌아갑니다. 쉬움/보통/어려움 프리셋은 홈 화면에서 바로 고를 수 있어요.",
		is_custom,
		_on_custom_toggle_pressed
	))

	if is_custom:
		vbox.add_child(_build_slider_row(
			"격자 크기", SettingsManager.MIN_GRID_SIZE, SettingsManager.MAX_GRID_SIZE, 1, SettingsManager.grid_size,
			_on_grid_size_changed, func(v: float) -> String: return "%d×%d" % [int(v), int(v)]
		))
		vbox.add_child(_build_slider_row(
			"단서 공개 비율 (낮을수록 어려움)", 0.0, 1.0, 0.05, SettingsManager.clue_reveal_ratio,
			_on_clue_reveal_changed, func(v: float) -> String: return "%d%%" % int(round(v * 100.0))
		))

	return vbox

# label_text 옆(오른쪽)에 현재 수치를 보여주고, 슬라이더를 움직일 때마다 값 라벨도
# 같이 갱신한다. value_formatter는 슬라이더 값(float)을 화면에 보여줄 문자열로
# 바꾸는 함수 (격자 크기는 "8×8", 단서 비율은 "55%" 식으로 서로 다르게 표시).
func _build_slider_row(label_text: String, min_v: float, max_v: float, step_v: float, value: float, callback: Callable, value_formatter: Callable) -> VBoxContainer:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)

	var header := HBoxContainer.new()
	var label := UIKit.styled_label(label_text, _colors.text_secondary, 12)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(label)
	var value_label := UIKit.styled_label(value_formatter.call(value), _colors.text_primary, 12)
	header.add_child(value_label)
	vbox.add_child(header)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = value
	slider.value_changed.connect(func(new_value: float) -> void:
		value_label.text = value_formatter.call(new_value)
		callback.call(new_value)
	)
	vbox.add_child(slider)
	return vbox

func _build_toggle_row(title: String, desc: String, value: bool, callback: Callable) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 16))

	var inner_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inner_margin.add_theme_constant_override(side, 16)
	panel.add_child(inner_margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	inner_margin.add_child(row)

	var text_vbox := VBoxContainer.new()
	text_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_vbox.add_theme_constant_override("separation", 4)
	row.add_child(text_vbox)
	text_vbox.add_child(UIKit.styled_label(title, _colors.text_primary, 13))
	var desc_label := UIKit.styled_label(desc, _colors.text_secondary, 11)
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.custom_minimum_size = Vector2(200, 0)
	text_vbox.add_child(desc_label)

	var toggle_button := Button.new()
	toggle_button.text = "켜짐" if value else "꺼짐"
	toggle_button.toggle_mode = true
	toggle_button.button_pressed = value
	toggle_button.custom_minimum_size = Vector2(58, 32)
	toggle_button.focus_mode = Control.FOCUS_NONE
	var bg: Color = _colors.accent if value else _colors.grid_line
	var font_color: Color = _colors.text_oninverse if value else _colors.text_secondary
	UIKit.apply_flat_button(toggle_button, bg, font_color, 999)
	toggle_button.toggled.connect(callback)
	row.add_child(toggle_button)

	return panel

# _build_toggle_row와 같은 카드 모양인데, 오른쪽이 켜짐/꺼짐 토글이 아니라
# 한 번 누르는 동작 버튼인 버전.
func _build_action_row(title: String, desc: String, button_text: String, callback: Callable) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 16))

	var inner_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inner_margin.add_theme_constant_override(side, 16)
	panel.add_child(inner_margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	inner_margin.add_child(row)

	var text_vbox := VBoxContainer.new()
	text_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_vbox.add_theme_constant_override("separation", 4)
	row.add_child(text_vbox)
	text_vbox.add_child(UIKit.styled_label(title, _colors.text_primary, 13))
	var desc_label := UIKit.styled_label(desc, _colors.text_secondary, 11)
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.custom_minimum_size = Vector2(200, 0)
	text_vbox.add_child(desc_label)

	var action_button := Button.new()
	action_button.text = button_text
	action_button.custom_minimum_size = Vector2(58, 32)
	action_button.focus_mode = Control.FOCUS_NONE
	UIKit.apply_flat_button(action_button, _colors.bg_base, _colors.text_primary, 999, _colors.grid_line, 1)
	action_button.pressed.connect(callback)
	row.add_child(action_button)

	return panel

# 화면 중앙에 반투명 오버레이 + 확인/취소 패널을 띄우고, 사용자가 고를 때까지
# 기다린다. ConfirmationDialog 내장 팝업 대신 직접 만든 이유: 여기서는
# Godot 에디터로 렌더링을 확인할 수 없어서, 이미 검증된 패턴(Button +
# StyleBoxFlat, game.gd/main.gd와 동일)만 재사용해 위험을 줄이기 위함.
func _show_confirm(message: String) -> bool:
	var overlay := ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.45)
	overlay.anchor_right = 1.0
	overlay.anchor_bottom = 1.0
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 18))
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(260, 0)
	overlay.add_child(panel)

	var inner_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inner_margin.add_theme_constant_override(side, 20)
	panel.add_child(inner_margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	inner_margin.add_child(vbox)

	var label := UIKit.styled_label(message, _colors.text_primary, 14)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(220, 0)
	vbox.add_child(label)

	var button_row := HBoxContainer.new()
	button_row.add_theme_constant_override("separation", 10)
	vbox.add_child(button_row)

	var cancel_button := Button.new()
	cancel_button.text = "취소"
	cancel_button.focus_mode = Control.FOCUS_NONE
	cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.apply_flat_button(cancel_button, _colors.bg_base, _colors.text_primary, 12, _colors.grid_line, 1)
	button_row.add_child(cancel_button)

	var ok_button := Button.new()
	ok_button.text = "계속"
	ok_button.focus_mode = Control.FOCUS_NONE
	ok_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.apply_flat_button(ok_button, _colors.danger, _colors.text_oninverse, 12)
	button_row.add_child(ok_button)

	cancel_button.pressed.connect(func():
		overlay.queue_free()
		_confirm_resolved.emit(false)
	)
	ok_button.pressed.connect(func():
		overlay.queue_free()
		_confirm_resolved.emit(true)
	)

	var result: bool = await _confirm_resolved
	return result

func _confirm_twice(message_1: String, message_2: String) -> bool:
	if not await _show_confirm(message_1):
		return false
	return await _show_confirm(message_2)

# 이 화면을 벗어나기 전에 밀린 슬라이더 저장을 확실히 디스크에 쓴다.
func _exit_tree() -> void:
	SettingsManager.flush_pending_save()

# 튜토리얼을 다시 본다. tutorial_completed는 그대로 둔다 — 다시 보기로 들어온
# 거라 끝까지 넘기면 어차피 다시 true로 저장되고, 중간에 나가도 다음 실행 때
# 튜토리얼이 또 뜨면 안 되기 때문.
func _on_tutorial_pressed() -> void:
	get_tree().change_scene_to_file(TUTORIAL_SCENE)

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)

func _on_customize_pressed() -> void:
	get_tree().change_scene_to_file(CUSTOMIZE_SCENE)

func _on_custom_toggle_pressed(pressed: bool) -> void:
	if pressed:
		SettingsManager.apply_difficulty(SettingsManager.Difficulty.CUSTOM)
	else:
		SettingsManager.apply_difficulty(SettingsManager.Difficulty.NORMAL)
	SettingsManager.save_settings()
	_refresh()

# 슬라이더는 드래그하는 동안 초당 수십 번 불린다. 값은 즉시 반영하되 디스크
# 쓰기는 SettingsManager가 모아서 한 번만 한다(request_save).
func _on_grid_size_changed(value: float) -> void:
	SettingsManager.grid_size = clampi(int(value), SettingsManager.MIN_GRID_SIZE, SettingsManager.MAX_GRID_SIZE)
	SettingsManager.request_save()

func _on_clue_reveal_changed(value: float) -> void:
	SettingsManager.clue_reveal_ratio = clampf(value, 0.0, 1.0)
	SettingsManager.request_save()

# Q-02 결정: 진행 중인 퍼즐이 있을 때 도전 모드 기본값을 바꾸면, 이중 확인 후
# 진행 중인 판을 초기화한다(실수로 우연히 초기화되는 일이 없도록).
func _on_challenge_toggle_pressed(button_pressed: bool) -> void:
	if button_pressed != SettingsManager.challenge_mode_default and SaveManager.has_saved_game():
		var confirmed: bool = await _confirm_twice(
			"모드를 바꾸면 진행 중인 퍼즐이 초기화됩니다. 계속할까요?",
			"정말로 초기화할까요? 되돌릴 수 없어요."
		)
		if confirmed:
			GameManager.current_puzzle = null
			SaveManager.clear_saved_game()
			SettingsManager.challenge_mode_default = button_pressed
			SettingsManager.save_settings()
	else:
		SettingsManager.challenge_mode_default = button_pressed
		SettingsManager.save_settings()
	_refresh()
