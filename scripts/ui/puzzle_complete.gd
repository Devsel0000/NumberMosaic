extends Control

const MAIN_SCENE := "res://scenes/Main.tscn"

@onready var time_label: Label = $VBoxContainer/TimeLabel

func _ready() -> void:
	var total_seconds := int(GameManager.elapsed_seconds)
	time_label.text = "완료 시간: %02d:%02d" % [total_seconds / 60, total_seconds % 60]

func _on_back_to_main_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)
