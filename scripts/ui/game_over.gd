extends Control

const GAME_SCENE := "res://scenes/Game.tscn"
const MAIN_SCENE := "res://scenes/Main.tscn"

func _on_retry_pressed() -> void:
	GameManager.start_new_game(
		GameManager.current_puzzle.size,
		GameManager.current_puzzle.clue_reveal_ratio,
		GameManager.current_mode,
		GameManager.current_difficulty
	)
	get_tree().change_scene_to_file(GAME_SCENE)

func _on_give_up_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)
