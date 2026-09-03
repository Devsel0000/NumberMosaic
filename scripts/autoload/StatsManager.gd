extends Node

const STATS_PATH := "user://stats.cfg"
const SECTION := "stats"
const RECENT_SECTION := "recent"
const STREAK_SECTION := "streak"

const REQUIRED_ENTRY_KEYS := ["completions", "best_seconds", "total_seconds"]

# 난이도 x 모드 조합별로 별도 기록한다 (키: "<difficulty>_<mode>").
var _stats: Dictionary = {}
# 가장 최근에 완료한 판 하나(난이도/모드 무관). 메인 화면 "최근 기록" 카드가 사용.
var _recent: Dictionary = {}
# 프로필 모달의 "연속 도전" 수치. 오늘 이미 깼으면 그대로, 어제까지 깨고 오늘
# 깼으면 +1, 하루라도 건너뛰면 1로 리셋.
var current_streak: int = 0
var _last_play_date: String = ""  # "YYYYMMDD", 기기 로컬 날짜 기준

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
	_recent = {"difficulty": difficulty, "mode": mode, "seconds": elapsed_seconds}
	_update_streak()
	_save()

func _update_streak() -> void:
	var today := _date_string(0)
	if _last_play_date == today:
		pass  # 오늘 이미 한 판 깼음 — 스트릭 유지
	elif _last_play_date == _date_string(-1):
		current_streak += 1
	else:
		current_streak = 1
	_last_play_date = today

# 스트릭은 "플레이어가 오늘 했는가"를 보여주는 값이라 기기 로컬 자정을 하루의
# 경계로 써야 한다. 데일리 퍼즐 날짜(GameManager/LeaderboardClient)는 전 세계가
# 같은 판을 풀어야 해서 UTC 자정을 쓰는 게 맞지만, 이 둘은 서로 다른 목적이라
# 다른 기준이어야 한다.
#
# 예전엔 여기도 UTC(get_date_dict_from_system(true))를 썼는데, 한국(UTC+9)
# 기준으로는 하루 경계가 오전 9시가 된다 — 오전 10시에 한 판, 다음날 오전
# 8시에 또 한 판을 깨도 UTC로는 아직 "같은 날"이라 연속 도전 카운트가 오르지
# 않았다. Time.get_date_dict_from_system()의 두 번째 인자를 생략(기본 false)하면
# 기기 로컬 시간을 쓴다.
func _date_string(day_offset: int) -> String:
	var base_unix := Time.get_unix_time_from_datetime_dict(Time.get_date_dict_from_system())
	var d := Time.get_date_dict_from_unix_time(base_unix + day_offset * 86400)
	return "%04d%02d%02d" % [d.year, d.month, d.day]

# 완료된 판이 하나도 없으면 빈 Dictionary를 반환한다 — 호출부는 has("seconds")로 확인.
func get_recent() -> Dictionary:
	return _recent

func get_stats(difficulty: SettingsManager.Difficulty, mode: GameManager.GameMode) -> Dictionary:
	return _stats.get(_key(difficulty, mode), _empty_entry())

func get_average_seconds(difficulty: SettingsManager.Difficulty, mode: GameManager.GameMode) -> float:
	var entry := get_stats(difficulty, mode)
	if entry["completions"] == 0:
		return 0.0
	return entry["total_seconds"] / entry["completions"]

# 난이도·모드 구분 없이 전체 완료 횟수(프로필 모달 "총 클리어").
func get_total_completions() -> int:
	var total := 0
	for entry in _stats.values():
		total += entry["completions"]
	return total

# 난이도·모드 구분 없이 전체 최고기록(프로필 모달 "베스트 기록"). 기록이 하나도
# 없으면 -1.0.
func get_best_overall_seconds() -> float:
	var best := -1.0
	for entry in _stats.values():
		var candidate: float = entry["best_seconds"]
		if candidate >= 0.0 and (best < 0.0 or candidate < best):
			best = candidate
	return best

static func _empty_entry() -> Dictionary:
	return {"completions": 0, "best_seconds": -1.0, "total_seconds": 0.0}

static func _key(difficulty: SettingsManager.Difficulty, mode: GameManager.GameMode) -> String:
	return "%d_%d" % [difficulty, mode]

# entry가 record_completion()/get_average_seconds() 등이 기대하는 모양인지
# 확인한다 — 키가 하나라도 없거나 숫자가 아니면 이 entry는 못 믿는다.
static func _is_valid_entry(entry: Variant) -> bool:
	if typeof(entry) != TYPE_DICTIONARY:
		return false
	for key in REQUIRED_ENTRY_KEYS:
		if not entry.has(key):
			return false
		var value = entry[key]
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			return false
	return true

static func _is_valid_recent(entry: Variant) -> bool:
	if typeof(entry) != TYPE_DICTIONARY:
		return false
	return entry.has("difficulty") and entry.has("mode") and entry.has("seconds")

func _save() -> void:
	var config := ConfigFile.new()
	for key in _stats:
		config.set_value(SECTION, key, _stats[key])
	if not _recent.is_empty():
		config.set_value(RECENT_SECTION, "last", _recent)
	config.set_value(STREAK_SECTION, "current_streak", current_streak)
	config.set_value(STREAK_SECTION, "last_play_date", _last_play_date)
	var err := config.save(STATS_PATH)
	if err != OK:
		push_warning("StatsManager: 기록 저장 실패 (%s)" % error_string(err))

# ConfigFile에서 읽은 값은 사용자가 손으로 편집했을 수도 있고(user://는 평문),
# 나중에 이 파일의 항목이 바뀌면 예전 세이브에는 새 키가 없을 수도 있다.
# 예전엔 검증 없이 그대로 _stats에 넣어서, get_stats()가 돌려준 entry에
# "completions" 키가 없으면 record_completion()의 entry["completions"] += 1에서
# 곧바로 크래시했다 — 하필 퍼즐을 막 깬 순간(가장 나쁜 타이밍)에.
# 이제 항목별로 모양을 확인하고, 이상한 항목은 그 항목만 버린다(다른 난이도/모드
# 기록은 살린다).
func _load() -> void:
	var config := ConfigFile.new()
	if config.load(STATS_PATH) != OK:
		return
	if config.has_section(SECTION):
		for key in config.get_section_keys(SECTION):
			var entry: Variant = config.get_value(SECTION, key)
			if _is_valid_entry(entry):
				_stats[key] = entry
			else:
				push_warning("StatsManager: '%s' 기록이 손상돼 버립니다." % key)
	if config.has_section_key(RECENT_SECTION, "last"):
		var recent: Variant = config.get_value(RECENT_SECTION, "last")
		if _is_valid_recent(recent):
			_recent = recent
	current_streak = int(config.get_value(STREAK_SECTION, "current_streak", 0))
	_last_play_date = String(config.get_value(STREAK_SECTION, "last_play_date", ""))
	# 마지막 플레이가 어제도 아니고 오늘도 아니면(하루 이상 건너뛰었으면) 스트릭이
	# 이미 끊긴 것 — 다음에 깰 때가 아니라 지금 바로 0으로 보여줘야 화면이 정확하다.
	if _last_play_date != "" and _last_play_date != _date_string(0) and _last_play_date != _date_string(-1):
		current_streak = 0
