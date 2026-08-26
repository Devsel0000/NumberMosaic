extends Node

const SAVE_PATH := "user://game_state.save"

func save_current_game() -> void:
	if GameManager.current_puzzle == null:
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("Failed to open save file for writing: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_var(GameManager.current_puzzle.to_dict())
	file.store_var({
		"mode": GameManager.current_mode,
		"difficulty": GameManager.current_difficulty,
		"mistake_count": GameManager.mistake_count,
		"elapsed_seconds": GameManager.elapsed_seconds,
		"is_daily_puzzle": GameManager.is_daily_puzzle,
	})
	file.close()

func has_saved_game() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

func load_saved_game() -> bool:
	if not has_saved_game():
		return false
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		push_warning("Failed to open save file for reading: %s" % error_string(FileAccess.get_open_error()))
		return false
	var puzzle_dict: Dictionary = file.get_var()
	var state_dict: Dictionary = file.get_var()
	file.close()
	GameManager.current_puzzle = PuzzleModel.from_dict(puzzle_dict)
	GameManager.current_mode = state_dict.get("mode", GameManager.GameMode.NORMAL)
	GameManager.current_difficulty = state_dict.get("difficulty", SettingsManager.Difficulty.NORMAL)
	GameManager.mistake_count = state_dict.get("mistake_count", 0)
	GameManager.elapsed_seconds = state_dict.get("elapsed_seconds", 0.0)
	GameManager.is_daily_puzzle = state_dict.get("is_daily_puzzle", false)
	return true

func clear_saved_game() -> void:
	if has_saved_game():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
