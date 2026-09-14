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
		"total_mistakes": GameManager.total_mistakes,
		# 게임 오버 화면에 "틀렸던 칸"을 보여주려고 같이 저장한다(앱을 껐다 켜도 남게).
		"mistake_cells": Array(GameManager.mistake_cells),
		"elapsed_seconds": GameManager.elapsed_seconds,
		"is_daily_puzzle": GameManager.is_daily_puzzle,
		# 이어하기로 데일리를 마저 푼 뒤 제출할 때 쓸 날짜. 없으면 데일리로
		# 취급하지 않는다(아래 load_saved_game 참고).
		"daily_date": GameManager.daily_date,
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
	var puzzle_data: Variant = file.get_var()
	var state_data: Variant = file.get_var()
	file.close()

	# 세이브 파일이 깨졌거나(강제 종료 중 쓰기 중단 등) 예전 포맷이면 조용히
	# 버리고 새로 시작한다. 예전엔 곧바로 Dictionary로 타입 캐스팅해서, 파일이
	# 조금만 이상해도 앱이 켜지자마자 크래시했다.
	if typeof(puzzle_data) != TYPE_DICTIONARY or typeof(state_data) != TYPE_DICTIONARY:
		push_warning("SaveManager: 저장 파일을 읽을 수 없어 버립니다.")
		clear_saved_game()
		return false
	var puzzle_dict: Dictionary = puzzle_data
	var state_dict: Dictionary = state_data
	for key in ["size", "clues", "clues_shown", "solution", "cell_states"]:
		if not puzzle_dict.has(key):
			push_warning("SaveManager: 저장 파일에 '%s'가 없어 버립니다." % key)
			clear_saved_game()
			return false

	GameManager.current_puzzle = PuzzleModel.from_dict(puzzle_dict)
	GameManager.current_mode = state_dict.get("mode", GameManager.GameMode.NORMAL)
	GameManager.current_difficulty = state_dict.get("difficulty", SettingsManager.Difficulty.NORMAL)
	GameManager.mistake_count = state_dict.get("mistake_count", 0)
	# 예전 세이브 파일엔 없다 — 그 경우 남은 목숨 기준값으로 시작한다.
	GameManager.total_mistakes = state_dict.get("total_mistakes", GameManager.mistake_count)
	# 예전 세이브엔 없다 — 그 경우 빈 목록으로 시작한다(틀렸던 칸 표시만 빠진다).
	GameManager.mistake_cells.clear()
	var saved_mistake_cells: Variant = state_dict.get("mistake_cells", [])
	if typeof(saved_mistake_cells) == TYPE_ARRAY:
		for cell: Variant in saved_mistake_cells:
			if typeof(cell) == TYPE_VECTOR2I:
				GameManager.mistake_cells.append(cell)
	GameManager.elapsed_seconds = state_dict.get("elapsed_seconds", 0.0)
	GameManager.daily_date = String(state_dict.get("daily_date", ""))
	# 날짜를 모르면 리더보드에 제출할 수 없으므로 데일리로 이어가지 않는다
	# (daily_date가 없는 예전 세이브 파일도 여기서 자연히 일반 판이 된다).
	GameManager.is_daily_puzzle = bool(state_dict.get("is_daily_puzzle", false)) and GameManager.daily_date != ""
	return true

# 저장된 판의 요약만 읽는다(GameManager를 건드리지 않음). 메인 화면의 "이어하기"
# 버튼이 "무슨 판을 이어가는지"를 보여주기 위한 것 — load_saved_game()은 실제로
# 판을 GameManager에 올려버리므로 이 용도로는 쓸 수 없다.
#
# 읽을 수 없거나 형식이 이상하면 빈 Dictionary를 돌려준다(호출부는 is_empty()로
# 확인). 여기서는 파일을 지우지 않는다 — 단순 조회가 세이브를 날리면 안 된다.
func peek_saved_game() -> Dictionary:
	if not has_saved_game():
		return {}
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return {}
	var puzzle_data: Variant = file.get_var()
	var state_data: Variant = file.get_var()
	file.close()
	if typeof(puzzle_data) != TYPE_DICTIONARY or typeof(state_data) != TYPE_DICTIONARY:
		return {}
	var puzzle_dict: Dictionary = puzzle_data
	var state_dict: Dictionary = state_data
	if not puzzle_dict.has("size"):
		return {}
	return {
		"size": int(puzzle_dict["size"]),
		"difficulty": state_dict.get("difficulty", SettingsManager.Difficulty.NORMAL),
		"elapsed_seconds": float(state_dict.get("elapsed_seconds", 0.0)),
		"is_daily_puzzle": bool(state_dict.get("is_daily_puzzle", false)),
	}

func clear_saved_game() -> void:
	if has_saved_game():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
