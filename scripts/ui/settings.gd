extends Control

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
