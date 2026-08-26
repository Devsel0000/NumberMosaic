extends Control

const MAIN_SCENE := "res://scenes/Main.tscn"

func _on_start_pressed() -> void:
	SettingsManager.tutorial_completed = true
	SettingsManager.save_settings()
	get_tree().change_scene_to_file(MAIN_SCENE)
