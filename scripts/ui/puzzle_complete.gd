extends Control

const MAIN_SCENE := "res://scenes/Main.tscn"

const DIFFICULTY_LABELS := {
	SettingsManager.Difficulty.EASY: "쉬움",
	SettingsManager.Difficulty.NORMAL: "보통",
	SettingsManager.Difficulty.HARD: "어려움",
	SettingsManager.Difficulty.CUSTOM: "커스텀",
}

@onready var time_label: Label = $VBoxContainer/TimeLabel
@onready var stats_label: Label = $VBoxContainer/StatsLabel

func _ready() -> void:
	var total_seconds := int(GameManager.elapsed_seconds)
	time_label.text = "완료 시간: %02d:%02d" % [total_seconds / 60, total_seconds % 60]
	_update_stats_label()

func _update_stats_label() -> void:
	var difficulty := GameManager.current_difficulty
	var mode := GameManager.current_mode
	var stats := StatsManager.get_stats(difficulty, mode)
	var difficulty_text: String = DIFFICULTY_LABELS.get(difficulty, "?")
	var mode_text := "도전" if mode == GameManager.GameMode.CHALLENGE else "일반"
	var best_seconds: float = stats["best_seconds"]
	var average_seconds := StatsManager.get_average_seconds(difficulty, mode)
	stats_label.text = "%s·%s 기록: %d회 완료 / 최고 %s / 평균 %s" % [
		difficulty_text,
		mode_text,
		stats["completions"],
		_format_seconds(best_seconds),
		_format_seconds(average_seconds),
	]

func _format_seconds(seconds: float) -> String:
	if seconds < 0.0:
		return "-"
	var total := int(seconds)
	return "%02d:%02d" % [total / 60, total % 60]

func _on_back_to_main_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)
