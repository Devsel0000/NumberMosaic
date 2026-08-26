extends Control

@onready var grid_size_slider: HSlider = $VBoxContainer/GridSizeSlider
@onready var density_slider: HSlider = $VBoxContainer/DensitySlider
@onready var challenge_mode_toggle: CheckButton = $VBoxContainer/ChallengeModeToggle

func _ready() -> void:
	grid_size_slider.value = SettingsManager.grid_size
	density_slider.value = SettingsManager.density
	challenge_mode_toggle.button_pressed = SettingsManager.challenge_mode_default

func _on_grid_size_changed(value: float) -> void:
	SettingsManager.grid_size = clampi(int(value), SettingsManager.MIN_GRID_SIZE, SettingsManager.MAX_GRID_SIZE)

func _on_density_changed(value: float) -> void:
	SettingsManager.density = clampf(value, 0.0, 1.0)

func _on_challenge_mode_toggled(enabled: bool) -> void:
	SettingsManager.challenge_mode_default = enabled

func _on_theme_selected(theme_name: String) -> void:
	SettingsManager.theme_name = theme_name

func _on_save_pressed() -> void:
	SettingsManager.save_settings()
