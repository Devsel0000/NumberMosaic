extends Control

const TUTORIAL_SCENE := "res://scenes/Tutorial.tscn"
const MAIN_SCENE := "res://scenes/Main.tscn"
const GAME_SCENE := "res://scenes/Game.tscn"
const MIN_DISPLAY_SECONDS := 1.0

func _ready() -> void:
	await get_tree().create_timer(MIN_DISPLAY_SECONDS).timeout
	if not SettingsManager.tutorial_completed:
		get_tree().change_scene_to_file(TUTORIAL_SCENE)
	elif SaveManager.has_saved_game():
		# AC-09: 종료 전 상태의 퍼즐을 자동 복원한다. 실제 로드는 Game 씬의
		# current_puzzle == null 폴백에서 수행된다.
		get_tree().change_scene_to_file(GAME_SCENE)
	else:
		get_tree().change_scene_to_file(MAIN_SCENE)
