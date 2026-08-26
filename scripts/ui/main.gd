extends Control

const GAME_SCENE := "res://scenes/Game.tscn"
const SETTINGS_SCENE := "res://scenes/Settings.tscn"
const LEADERBOARD_SCENE := "res://scenes/Leaderboard.tscn"

func _on_new_game_pressed() -> void:
	GameManager.is_daily_puzzle = false
	var mode := GameManager.GameMode.CHALLENGE if SettingsManager.challenge_mode_default else GameManager.GameMode.NORMAL
	GameManager.start_new_game(SettingsManager.grid_size, SettingsManager.density, mode)
	get_tree().change_scene_to_file(GAME_SCENE)

func _on_daily_puzzle_pressed() -> void:
	GameManager.start_daily_puzzle()
	get_tree().change_scene_to_file(GAME_SCENE)

func _on_settings_pressed() -> void:
	get_tree().change_scene_to_file(SETTINGS_SCENE)

func _on_leaderboard_pressed() -> void:
	get_tree().change_scene_to_file(LEADERBOARD_SCENE)
