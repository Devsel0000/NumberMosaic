extends Node

# 개인 기록: 난이도×모드별 {완료 횟수, 최고 기록, 누적 시간} + 연속 도전.
#
# 기기(user://stats.cfg)와 서버(leaderboard 워커의 player_stats) 양쪽에 둔다. 예전엔 기기에만
# 있어서 재설치하거나 폰을 바꾸면 사라졌다(2026-09-14 서버 저장 추가).
#   - 앱을 켤 때: 서버 것을 받아 로컬과 합치고, 로컬에만 있던 게 있으면 다시 올린다.
#   - 판을 끝낼 때: 로컬에 반영하고 전체를 올린다(서버가 기존 것과 합쳐 돌려준다).
#   - 신원이 바뀔 때(구글 계정 연결): 새 신원의 서버 기록이 있으면 **그걸로 바꾼다**(합치지
#     않는다 — "구글 계정 기록으로 계속"을 골랐는데 기기 기록이 섞이면 선택과 다르다).
#     서버에 없으면 지금 로컬을 올린다(입양하면 서버가 기기 기록을 계정으로 옮겨둔다).
#
# 합치는 규칙은 서버 backend/leaderboard/src/index.js의 mergeStats와 **같아야 한다**.
#   칸마다 완료 횟수가 많은 쪽(같으면 누적 시간이 큰 쪽), 최고 기록은 빠른 쪽,
#   연속 도전은 마지막 플레이 날짜가 늦은 쪽.
# 더하지 않는 이유: 같은 기록이 두 번 올라와도 부풀지 않게. 대신 두 기기가 오프라인으로 따로
# 쌓은 판은 적은 쪽이 빠진다 — 개인 기록이라 감수한다.
#
# 서버를 못 쓰면(미배포·오프라인) 예전처럼 기기에만 저장하고 조용히 넘어간다.

signal stats_changed

const STATS_PATH := "user://stats.cfg"
const SECTION := "stats"
const STREAK_SECTION := "streak"

const REQUIRED_ENTRY_KEYS := ["completions", "best_seconds", "total_seconds"]

# 난이도 x 모드 조합별로 별도 기록한다 (키: "<difficulty>_<mode>").
var _stats: Dictionary = {}
# 프로필 모달·완료 화면의 "연속 클리어" 수치(아무 판이나, 기기 로컬 날짜).
# 데일리 탭의 "연속 데일리"(데일리만, UTC, 서버 기준)와는 다른 값이다 — 이름으로 구분한다(2026-10-05). 오늘 이미 깼으면 그대로, 어제까지 깨고 오늘
# 깼으면 +1, 하루라도 건너뛰면 1로 리셋.
var current_streak: int = 0
var _last_play_date: String = ""  # "YYYYMMDD", 기기 로컬 날짜 기준

# 마지막으로 끝낸 판의 정보(퍼즐 완료 화면이 읽는다). record_completion()이 채운다.
# {difficulty, mode, elapsed_seconds, previous_best, is_new_best, completions}
var last_completion: Dictionary = {}

# 다음에 받는 서버 기록을 합치지 않고 그대로 쓸지(신원이 바뀐 직후).
var _replace_on_next_fetch := false

func _ready() -> void:
	_load()
	# LeaderboardClient는 이 오토로드보다 뒤에 올라온다 — 다 올라온 뒤에 연결한다.
	call_deferred("_start_sync")

func _start_sync() -> void:
	LeaderboardClient.stats_fetched.connect(_on_stats_fetched)
	LeaderboardClient.stats_uploaded.connect(_on_stats_uploaded)
	LeaderboardClient.fetch_stats()

# AccountManager가 계정으로 갈아탄 직후 부른다.
func on_identity_changed() -> void:
	_replace_on_next_fetch = true
	LeaderboardClient.fetch_stats()

func record_completion(difficulty: SettingsManager.Difficulty, mode: GameManager.GameMode, elapsed_seconds: float) -> Dictionary:
	var key := _key(difficulty, mode)
	var entry: Dictionary = _stats.get(key, _empty_entry())
	var previous_best: float = entry["best_seconds"]
	entry["completions"] += 1
	entry["total_seconds"] += elapsed_seconds
	var is_new_best := previous_best < 0.0 or elapsed_seconds < previous_best
	if is_new_best:
		entry["best_seconds"] = elapsed_seconds
	_stats[key] = entry
	_update_streak()
	_save()
	last_completion = {
		"difficulty": difficulty,
		"mode": mode,
		"elapsed_seconds": elapsed_seconds,
		"previous_best": previous_best,
		"is_new_best": is_new_best,
		"completions": int(entry["completions"]),
	}
	LeaderboardClient.upload_stats(to_server_dict())
	stats_changed.emit()
	return last_completion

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
	for entry: Dictionary in _stats.values():
		total += int(entry["completions"])
	return total

# 난이도·모드 구분 없이 전체 최고기록(프로필 모달 "베스트 기록"). 기록이 하나도
# 없으면 -1.0.
func get_best_overall_seconds() -> float:
	var best := -1.0
	for entry: Dictionary in _stats.values():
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
	for key: String in REQUIRED_ENTRY_KEYS:
		if not entry.has(key):
			return false
		var value = entry[key]
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			return false
	return true

# ---------- 서버와 주고받기 ----------

# 서버 형식: {"entries": {"1_0": {completions, best_seconds, total_seconds}}, "streak": {current, last_play_date}}
func to_server_dict() -> Dictionary:
	var entries := {}
	for key: String in _stats:
		var e: Dictionary = _stats[key]
		var best: float = e["best_seconds"]
		entries[key] = {
			"completions": int(e["completions"]),
			# 서버는 -1(기록 없음) 또는 양수만 받는다.
			"best_seconds": best if best > 0.0 else -1.0,
			"total_seconds": maxf(float(e["total_seconds"]), 0.0),
		}
	return {"entries": entries, "streak": {"current": current_streak, "last_play_date": _last_play_date}}

# 서버에서 온 값을 로컬 형식으로. 모양이 이상한 항목은 그 항목만 버린다.
static func _from_server_dict(data: Dictionary) -> Dictionary:
	var entries := {}
	var raw_entries: Variant = data.get("entries", {})
	if typeof(raw_entries) == TYPE_DICTIONARY:
		for key: String in raw_entries:
			var e: Variant = raw_entries[key]
			if _is_valid_entry(e):
				entries[key] = {
					"completions": int(e["completions"]),
					"best_seconds": float(e["best_seconds"]),
					"total_seconds": float(e["total_seconds"]),
				}
	var streak := {"current": 0, "last_play_date": ""}
	var raw_streak: Variant = data.get("streak", {})
	if typeof(raw_streak) == TYPE_DICTIONARY:
		streak["current"] = int(raw_streak.get("current", 0))
		streak["last_play_date"] = String(raw_streak.get("last_play_date", ""))
	return {"entries": entries, "streak": streak}

# 서버 mergeStats와 같은 규칙. a/b는 서버 형식.
static func merge(a: Dictionary, b: Dictionary) -> Dictionary:
	var ea: Dictionary = a.get("entries", {})
	var eb: Dictionary = b.get("entries", {})
	var entries := {}
	for key: String in ea:
		entries[key] = ea[key]
	for key: String in eb:
		if not entries.has(key):
			entries[key] = eb[key]
			continue
		var x: Dictionary = entries[key]
		var y: Dictionary = eb[key]
		var base := x
		if int(y["completions"]) > int(x["completions"]) or (int(y["completions"]) == int(x["completions"]) and float(y["total_seconds"]) > float(x["total_seconds"])):
			base = y
		var best := -1.0
		for candidate: float in [float(x["best_seconds"]), float(y["best_seconds"])]:
			if candidate > 0.0 and (best < 0.0 or candidate < best):
				best = candidate
		entries[key] = {"completions": int(base["completions"]), "total_seconds": float(base["total_seconds"]), "best_seconds": best}
	var sa: Dictionary = a.get("streak", {"current": 0, "last_play_date": ""})
	var sb: Dictionary = b.get("streak", {"current": 0, "last_play_date": ""})
	var da := String(sa.get("last_play_date", ""))
	var db := String(sb.get("last_play_date", ""))
	var streak := sa
	if db > da or (db == da and int(sb.get("current", 0)) > int(sa.get("current", 0))):
		streak = sb
	return {"entries": entries, "streak": streak}

func _apply_server_dict(data: Dictionary) -> void:
	var parsed := _from_server_dict(data)
	_stats = parsed["entries"]
	current_streak = int(parsed["streak"]["current"])
	_last_play_date = String(parsed["streak"]["last_play_date"])
	_expire_streak_if_stale()

# 숫자 표현(3 vs 3.0) 차이를 무시하고 내용이 같은지 비교하기 위한 문자열.
static func _canonical(data: Dictionary) -> String:
	var parsed := _from_server_dict(data)
	var entries: Dictionary = parsed["entries"]
	var keys := entries.keys()
	keys.sort()
	var parts := PackedStringArray()
	for key: String in keys:
		var e: Dictionary = entries[key]
		parts.append("%s:%d:%.3f:%.3f" % [key, e["completions"], e["best_seconds"], e["total_seconds"]])
	parts.append("streak:%d:%s" % [parsed["streak"]["current"], parsed["streak"]["last_play_date"]])
	return "|".join(parts)

func _on_stats_fetched(server: Dictionary) -> void:
	if _replace_on_next_fetch:
		_replace_on_next_fetch = false
		if not (server.get("entries", {}) as Dictionary).is_empty():
			_apply_server_dict(server)
			_save()
			stats_changed.emit()
			return
		# 새 신원에 서버 기록이 없으면 지금 기록을 그대로 올린다.
		LeaderboardClient.upload_stats(to_server_dict())
		return
	var local := to_server_dict()
	var merged := merge(local, server)
	var changed_locally := _canonical(merged) != _canonical(local)
	if changed_locally:
		_apply_server_dict(merged)
		_save()
		stats_changed.emit()
	if _canonical(merged) != _canonical(server):
		LeaderboardClient.upload_stats(merged)

# 서버가 합친 결과. 다른 기기에서 쌓인 게 섞여 왔으면 로컬에 반영한다.
func _on_stats_uploaded(merged: Dictionary) -> void:
	var local := to_server_dict()
	var combined := merge(local, merged)
	if _canonical(combined) != _canonical(local):
		_apply_server_dict(combined)
		_save()
		stats_changed.emit()

# ---------- 기기 저장 ----------

func _save() -> void:
	var config := ConfigFile.new()
	for key: String in _stats:
		config.set_value(SECTION, key, _stats[key])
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
		for key: String in config.get_section_keys(SECTION):
			var entry: Variant = config.get_value(SECTION, key)
			if _is_valid_entry(entry):
				_stats[key] = entry
			else:
				push_warning("StatsManager: '%s' 기록이 손상돼 버립니다." % key)
	current_streak = int(config.get_value(STREAK_SECTION, "current_streak", 0))
	_last_play_date = String(config.get_value(STREAK_SECTION, "last_play_date", ""))
	_expire_streak_if_stale()

# 마지막 플레이가 어제도 아니고 오늘도 아니면(하루 이상 건너뛰었으면) 스트릭이
# 이미 끊긴 것 — 다음에 깰 때가 아니라 지금 바로 0으로 보여줘야 화면이 정확하다.
func _expire_streak_if_stale() -> void:
	if _last_play_date != "" and _last_play_date != _date_string(0) and _last_play_date != _date_string(-1):
		current_streak = 0
