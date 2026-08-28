extends Node

# 데일리 퍼즐 리더보드 API 클라이언트 (backend/leaderboard/README.md 참고).
# BASE_URL이 비어있으면(백엔드 미배포 상태) 조용히 아무 것도 하지 않는다 —
# 상점의 "결제 백엔드 없음"과 같은 태도: 안 되는 걸 되는 척하지 않는다.

signal scores_fetched(result: Dictionary)
signal fetch_failed
signal submit_finished(success: bool)
signal report_finished(success: bool)

const BASE_URL := "https://mosaic-leaderboard.chzzkdevsel.workers.dev"
const TIMEOUT_SECONDS := 8.0
const RESULT_LIMIT := 50

func is_configured() -> bool:
	return BASE_URL != ""

# 데일리 퍼즐을 시작할 때(game.gd) 미리 받아두는 서명 토큰. 계정 시스템이
# 없어서 완전한 부정 제출 방지는 안 되지만, 최소한 서버를 한 번도 안 거치고
# 순위를 조작하는 건 막는다 — backend/leaderboard/src/index.js의
# verifyDailyToken 참고. 퍼즐을 다 푸는 데 시간이 걸리므로 시작 시점에 미리
# 받아두고, 제출 시점엔 그냥 갖고 있는 걸 붙여 보낸다.
var _token: String = ""
var _token_date: String = ""
var _token_difficulty: int = -1

func request_daily_token(difficulty: SettingsManager.Difficulty) -> void:
	if not is_configured():
		return
	var date_str := _today_string()
	var url := "%s/daily-token?uid=%s&puzzle_date=%s&difficulty=%d" % [
		BASE_URL, SettingsManager.uid.uri_encode(), date_str, difficulty
	]
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT_SECONDS
	add_child(request)
	request.request_completed.connect(_on_token_completed.bind(request, date_str, difficulty))
	var err := request.request(url)
	if err != OK:
		request.queue_free()

func _on_token_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray, request: HTTPRequest, date_str: String, difficulty: int) -> void:
	request.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		return
	var parser := JSON.new()
	if parser.parse(body.get_string_from_utf8()) != OK or typeof(parser.data) != TYPE_DICTIONARY:
		return
	if not parser.data.has("token"):
		return
	_token = parser.data["token"]
	_token_date = date_str
	_token_difficulty = difficulty

func submit_score(difficulty: SettingsManager.Difficulty, elapsed_seconds: float, mistake_count: int) -> void:
	if not is_configured():
		return
	var date_str := _today_string()
	var token := _token if (_token_date == date_str and _token_difficulty == difficulty) else ""
	var body := {
		"uid": SettingsManager.uid,
		"nickname": SettingsManager.nickname,
		"puzzle_date": date_str,
		"difficulty": difficulty,
		"elapsed_seconds": elapsed_seconds,
		"mistake_count": mistake_count,
		"token": token,
	}
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT_SECONDS
	add_child(request)
	request.request_completed.connect(_on_submit_completed.bind(request))
	var err := request.request(
		BASE_URL + "/scores",
		["Content-Type: application/json"],
		HTTPClient.METHOD_POST,
		JSON.stringify(body)
	)
	if err != OK:
		submit_finished.emit(false)
		request.queue_free()

# 신고엔 토큰이 필요 없다 — 순위 조작과 달리 남에게 손해를 끼치는 게 아니라
# 그냥 "이 닉네임 좀 봐주세요"라는 제보라서, 아무나 눌러도 상관없다.
func report_nickname(target_uid: String, puzzle_date: String, difficulty: SettingsManager.Difficulty) -> void:
	if not is_configured():
		return
	var body := {
		"reporter_uid": SettingsManager.uid,
		"target_uid": target_uid,
		"puzzle_date": puzzle_date,
		"difficulty": difficulty,
	}
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT_SECONDS
	add_child(request)
	request.request_completed.connect(_on_report_completed.bind(request))
	var err := request.request(
		BASE_URL + "/report",
		["Content-Type: application/json"],
		HTTPClient.METHOD_POST,
		JSON.stringify(body)
	)
	if err != OK:
		report_finished.emit(false)
		request.queue_free()

func _on_report_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray, request: HTTPRequest) -> void:
	request.queue_free()
	report_finished.emit(result == HTTPRequest.RESULT_SUCCESS and response_code == 200)

func fetch_scores(difficulty: SettingsManager.Difficulty, date_str: String = "") -> void:
	if not is_configured():
		fetch_failed.emit()
		return
	var effective_date := date_str if date_str != "" else _today_string()
	var url := "%s/scores?date=%s&difficulty=%d&uid=%s&limit=%d" % [
		BASE_URL, effective_date, difficulty, SettingsManager.uid.uri_encode(), RESULT_LIMIT
	]
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT_SECONDS
	add_child(request)
	request.request_completed.connect(_on_fetch_completed.bind(request))
	var err := request.request(url)
	if err != OK:
		fetch_failed.emit()
		request.queue_free()

func _on_submit_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray, request: HTTPRequest) -> void:
	request.queue_free()
	submit_finished.emit(result == HTTPRequest.RESULT_SUCCESS and response_code == 200)

func _on_fetch_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray, request: HTTPRequest) -> void:
	request.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		fetch_failed.emit()
		return
	var parser := JSON.new()
	if parser.parse(body.get_string_from_utf8()) != OK or typeof(parser.data) != TYPE_DICTIONARY:
		fetch_failed.emit()
		return
	scores_fetched.emit(parser.data)

func _today_string() -> String:
	var date := Time.get_date_dict_from_system(true)
	return "%04d%02d%02d" % [date.year, date.month, date.day]
