extends Node

const SETTINGS_PATH := "user://settings.cfg"
const MIN_GRID_SIZE := 5
const MAX_GRID_SIZE := 20

var grid_size: int = 10
var density: float = 0.5
var challenge_mode_default: bool = false
var theme_name: String = "default"
var tutorial_completed: bool = false

func _ready() -> void:
	load_settings()

func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("difficulty", "grid_size", grid_size)
	config.set_value("difficulty", "density", density)
	config.set_value("mode", "challenge_mode_default", challenge_mode_default)
	config.set_value("appearance", "theme_name", theme_name)
	config.set_value("progress", "tutorial_completed", tutorial_completed)
	config.save(SETTINGS_PATH)

func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	grid_size = clampi(config.get_value("difficulty", "grid_size", grid_size), MIN_GRID_SIZE, MAX_GRID_SIZE)
	density = clampf(config.get_value("difficulty", "density", density), 0.0, 1.0)
	challenge_mode_default = config.get_value("mode", "challenge_mode_default", challenge_mode_default)
	theme_name = config.get_value("appearance", "theme_name", theme_name)
	tutorial_completed = config.get_value("progress", "tutorial_completed", tutorial_completed)
