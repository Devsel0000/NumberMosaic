extends Node

const SETTINGS_PATH := "user://settings.cfg"
const MIN_GRID_SIZE := 5
const MAX_GRID_SIZE := 20

enum Difficulty { EASY, NORMAL, HARD, CUSTOM }

# CUSTOM은 없음 — grid_size/clue_reveal_ratio를 사용자가 직접 조절한다.
const PRESETS := {
	Difficulty.EASY: {"grid_size": 8, "clue_reveal_ratio": 0.85},
	Difficulty.NORMAL: {"grid_size": 12, "clue_reveal_ratio": 0.55},
	Difficulty.HARD: {"grid_size": 16, "clue_reveal_ratio": 0.25},
}

var difficulty: Difficulty = Difficulty.NORMAL
var grid_size: int = 12
# 생성된 클루 중 최소 이 비율만큼은 화면에 남긴다 (낮을수록 클루를 많이 숨겨 어려워짐).
# PuzzleGenerator._hide_clues()가 소비한다.
var clue_reveal_ratio: float = 0.55
var challenge_mode_default: bool = false
var theme_name: String = "default"
var tutorial_completed: bool = false

func _ready() -> void:
	load_settings()

# 프리셋(쉬움/보통/어려움)을 선택하면 grid_size/clue_reveal_ratio를 그 값으로 맞춘다.
# CUSTOM은 현재 grid_size/clue_reveal_ratio를 그대로 유지(사용자가 직접 조절).
func apply_difficulty(new_difficulty: Difficulty) -> void:
	difficulty = new_difficulty
	if PRESETS.has(new_difficulty):
		grid_size = PRESETS[new_difficulty]["grid_size"]
		clue_reveal_ratio = PRESETS[new_difficulty]["clue_reveal_ratio"]

func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("difficulty", "difficulty", difficulty)
	config.set_value("difficulty", "grid_size", grid_size)
	config.set_value("difficulty", "clue_reveal_ratio", clue_reveal_ratio)
	config.set_value("mode", "challenge_mode_default", challenge_mode_default)
	config.set_value("appearance", "theme_name", theme_name)
	config.set_value("progress", "tutorial_completed", tutorial_completed)
	config.save(SETTINGS_PATH)

func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	difficulty = config.get_value("difficulty", "difficulty", difficulty) as Difficulty
	grid_size = clampi(config.get_value("difficulty", "grid_size", grid_size), MIN_GRID_SIZE, MAX_GRID_SIZE)
	clue_reveal_ratio = clampf(config.get_value("difficulty", "clue_reveal_ratio", clue_reveal_ratio), 0.0, 1.0)
	challenge_mode_default = config.get_value("mode", "challenge_mode_default", challenge_mode_default)
	theme_name = config.get_value("appearance", "theme_name", theme_name)
	tutorial_completed = config.get_value("progress", "tutorial_completed", tutorial_completed)
