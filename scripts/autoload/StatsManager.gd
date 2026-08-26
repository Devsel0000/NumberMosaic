extends Node

const STATS_PATH := "user://stats.cfg"
const SECTION := "stats"

# 난이도 x 모드 조합별로 별도 기록한다 (키: "<difficulty>_<mode>").
var _stats: Dictionary = {}

func _ready() -> void:
	_load()

func record_completion(difficulty: SettingsManager.Difficulty, mode: GameManager.GameMode, elapsed_seconds: float) -> void:
	var key := _key(difficulty, mode)
	var entry: Dictionary = _stats.get(key, _empty_entry())
	entry["completions"] += 1
	entry["total_seconds"] += elapsed_seconds
	if entry["best_seconds"] < 0.0 or elapsed_seconds < entry["best_seconds"]:
		entry["best_seconds"] = elapsed_seconds
	_stats[key] = entry
	_save()

func get_stats(difficulty: SettingsManager.Difficulty, mode: GameManager.GameMode) -> Dictionary:
	return _stats.get(_key(difficulty, mode), _empty_entry())

func get_average_seconds(difficulty: SettingsManager.Difficulty, mode: GameManager.GameMode) -> float:
	var entry := get_stats(difficulty, mode)
	if entry["completions"] == 0:
		return 0.0
	return entry["total_seconds"] / entry["completions"]

static func _empty_entry() -> Dictionary:
	return {"completions": 0, "best_seconds": -1.0, "total_seconds": 0.0}

static func _key(difficulty: SettingsManager.Difficulty, mode: GameManager.GameMode) -> String:
	return "%d_%d" % [difficulty, mode]

func _save() -> void:
	var config := ConfigFile.new()
	for key in _stats:
		config.set_value(SECTION, key, _stats[key])
	var err := config.save(STATS_PATH)
	if err != OK:
		push_warning("StatsManager: 기록 저장 실패 (%s)" % error_string(err))

func _load() -> void:
	var config := ConfigFile.new()
	if config.load(STATS_PATH) != OK:
		return
	if not config.has_section(SECTION):
		return
	for key in config.get_section_keys(SECTION):
		_stats[key] = config.get_value(SECTION, key)
