extends Control

const GAME_SCENE := "res://scenes/Game.tscn"
const SETTINGS_SCENE := "res://scenes/Settings.tscn"
const LEADERBOARD_SCENE := "res://scenes/Leaderboard.tscn"
const SHOP_SCENE := "res://scenes/Shop.tscn"
const CUSTOMIZE_SCENE := "res://scenes/Customize.tscn"

@onready var continue_button: Button = $VBoxContainer/ContinueButton

func _ready() -> void:
	continue_button.visible = SaveManager.has_saved_game()

func _on_continue_pressed() -> void:
	get_tree().change_scene_to_file(GAME_SCENE)

func _on_new_game_pressed() -> void:
	GameManager.is_daily_puzzle = false
	var mode := GameManager.GameMode.CHALLENGE if SettingsManager.challenge_mode_default else GameManager.GameMode.NORMAL
	GameManager.start_new_game(SettingsManager.grid_size, SettingsManager.clue_reveal_ratio, mode, SettingsManager.difficulty)
	get_tree().change_scene_to_file(GAME_SCENE)

func _on_daily_puzzle_pressed() -> void:
	GameManager.start_daily_puzzle()
	get_tree().change_scene_to_file(GAME_SCENE)

func _on_settings_pressed() -> void:
	get_tree().change_scene_to_file(SETTINGS_SCENE)

func _on_leaderboard_pressed() -> void:
	get_tree().change_scene_to_file(LEADERBOARD_SCENE)

func _on_shop_pressed() -> void:
	get_tree().change_scene_to_file(SHOP_SCENE)

func _on_customize_pressed() -> void:
	get_tree().change_scene_to_file(CUSTOMIZE_SCENE)
