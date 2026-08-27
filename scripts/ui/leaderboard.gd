extends Control

# main.gd/settings.gd와 같은 방식(코드로 전체 조립)으로 작성.
# TODO(Q-01): Firebase 등 백엔드 연동 여부 확정 전까지는 데이터가 없는 게 정상.
# 그냥 빈 화면으로 두면 고장난 것처럼 보여서, 왜 비어있는지 설명하는 안내
# 화면으로 대체한다.

const MAIN_SCENE := "res://scenes/Main.tscn"

var _colors: Dictionary

func _ready() -> void:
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

	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 8)
	center.add_child(vbox)

	var title := UIKit.styled_label("아직 순위가 없어요", _colors.text_primary, 15)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var desc := UIKit.styled_label("리더보드 서버가 준비되면 여기서 전 세계 기록을 볼 수 있어요.", _colors.text_secondary, 12)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(240, 0)
	vbox.add_child(desc)

func _build_top_bar() -> MarginContainer:
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 20)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 8)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	margin.add_child(row)

	var back_button := Button.new()
	back_button.text = "←"
	back_button.flat = true
	back_button.focus_mode = Control.FOCUS_NONE
	back_button.add_theme_color_override("font_color", _colors.text_primary)
	back_button.add_theme_color_override("font_hover_color", _colors.accent)
	back_button.add_theme_font_size_override("font_size", 20)
	UIKit.pin_default_font(back_button)
	back_button.pressed.connect(_on_back_pressed)
	row.add_child(back_button)

	row.add_child(UIKit.styled_label("리더보드", _colors.text_primary, 20))

	return margin

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)
