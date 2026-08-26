extends Control

const GAME_SCENE := "res://scenes/Game.tscn"
const MAIN_SCENE := "res://scenes/Main.tscn"

func _on_retry_pressed() -> void:
	GameManager.start_new_game(GameManager.current_puzzle.size, GameManager.current_puzzle.density, GameManager.current_mode)
	get_tree().change_scene_to_file(GAME_SCENE)

func _on_give_up_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)
