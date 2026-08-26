extends Control

const TUTORIAL_SCENE := "res://scenes/Tutorial.tscn"
const MAIN_SCENE := "res://scenes/Main.tscn"
const MIN_DISPLAY_SECONDS := 1.0

func _ready() -> void:
	await get_tree().create_timer(MIN_DISPLAY_SECONDS).timeout
	if SettingsManager.tutorial_completed:
		get_tree().change_scene_to_file(MAIN_SCENE)
	else:
		get_tree().change_scene_to_file(TUTORIAL_SCENE)
