extends Control

@onready var easy_button: Button = $VBoxContainer/DifficultyRow/EasyButton
@onready var normal_button: Button = $VBoxContainer/DifficultyRow/NormalButton
@onready var hard_button: Button = $VBoxContainer/DifficultyRow/HardButton
@onready var custom_button: Button = $VBoxContainer/DifficultyRow/CustomButton
@onready var grid_size_slider: HSlider = $VBoxContainer/GridSizeSlider
@onready var clue_reveal_slider: HSlider = $VBoxContainer/ClueRevealSlider
@onready var challenge_mode_toggle: CheckButton = $VBoxContainer/ChallengeModeToggle

var _difficulty_buttons: Dictionary = {}

func _ready() -> void:
	_difficulty_buttons = {
		SettingsManager.Difficulty.EASY: easy_button,
		SettingsManager.Difficulty.NORMAL: normal_button,
		SettingsManager.Difficulty.HARD: hard_button,
		SettingsManager.Difficulty.CUSTOM: custom_button,
	}
	for difficulty in _difficulty_buttons.keys():
		var button: Button = _difficulty_buttons[difficulty]
		button.toggle_mode = true
		button.pressed.connect(_on_difficulty_selected.bind(difficulty))

	challenge_mode_toggle.button_pressed = SettingsManager.challenge_mode_default
	_apply_difficulty_to_ui(SettingsManager.difficulty)

func _on_difficulty_selected(difficulty: SettingsManager.Difficulty) -> void:
	SettingsManager.apply_difficulty(difficulty)
	_apply_difficulty_to_ui(difficulty)

func _apply_difficulty_to_ui(difficulty: SettingsManager.Difficulty) -> void:
	for d in _difficulty_buttons.keys():
		_difficulty_buttons[d].button_pressed = d == difficulty
	grid_size_slider.value = SettingsManager.grid_size
	clue_reveal_slider.value = SettingsManager.clue_reveal_ratio
	var is_custom := difficulty == SettingsManager.Difficulty.CUSTOM
	grid_size_slider.editable = is_custom
	clue_reveal_slider.editable = is_custom

func _on_grid_size_changed(value: float) -> void:
	SettingsManager.grid_size = clampi(int(value), SettingsManager.MIN_GRID_SIZE, SettingsManager.MAX_GRID_SIZE)

func _on_clue_reveal_changed(value: float) -> void:
	SettingsManager.clue_reveal_ratio = clampf(value, 0.0, 1.0)

func _on_challenge_mode_toggled(enabled: bool) -> void:
	SettingsManager.challenge_mode_default = enabled

func _on_save_pressed() -> void:
	SettingsManager.save_settings()
