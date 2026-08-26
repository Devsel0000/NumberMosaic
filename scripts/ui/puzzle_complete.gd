extends Control

const MAIN_SCENE := "res://scenes/Main.tscn"

func _on_back_to_main_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)
