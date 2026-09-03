extends Node

# 데일리 퍼즐 리더보드 + 데일리 시드 API 클라이언트 (backend/leaderboard/README.md 참고).
# BASE_URL이 비어있으면(백엔드 미배포 상태) 조용히 아무 것도 하지 않는다 —
# 상점의 "결제 백엔드 없음"과 같은 태도: 안 되는 걸 되는 척하지 않는다.

signal scores_fetched(result: Dictionary)
signal fetch_failed
signal submit_finished(success: bool)
signal report_finished(success: bool)
# 오늘(또는 지정 날짜)의 데일리 시드/난이도/격자 크기를 받아왔다.
# info = {date, difficulty, grid_size, clue_reveal_ratio, seed}
signal daily_fetched(info: Dictionary)
signal daily_fetch_failed

const BASE_URL := "https://mosaic-leaderboard.chzzkdevsel.workers.dev"
const TIMEOUT_SECONDS := 8.0
const RESULT_LIMIT := 50
# 서버의 위생 검사 상한과 같은 값. 광고 이어하기를 계속하면 누적 실수가 이론상
# 무한히 늘 수 있는데, 그 값을 그대로 보내면 400으로 제출 자체가 실패한다.
const MAX_SUBMITTED_MISTAKES := 99

# 데일리 퍼즐의 시드/난이도/격자 크기는 이제 서버가 정한다(GET /daily). 예전엔
# 클라이언트가 날짜에서 직접 시드(YYYYMMDD)를 만들었는데, 그러면
#   - 시드가 뻔해서 내일 판을 미리 풀어두고 0초에 제출할 수 있었고,
#   - 난이도 규칙을 클라이언트에서 바꾸면 사람마다 다른 판을 풀게 됐다.
# 이제 서버가 HMAC(비밀키, 날짜)로 시드를 유도해서 내려주므로 전 세계가 같은
# 판을 풀고, 시드는 그 날이 되기 전엔 아무도 알 수 없다.
#
# 응답에 같이 오는 token은 제출용 1회용 토큰이라 여기 캐시해뒀다가
# submit_score()에서 그대로 붙여 보낸다.
var _token: String = ""
var _token_date: String = ""

func is_configured() -> bool:
	return BASE_URL != ""

# 데일리 퍼즐을 시작하기 직전에 호출한다. 성공하면 daily_fetched, 실패하면
# daily_fetch_failed. 서버 값을 못 받으면 데일리를 시작하지 않는다 — 로컬에서
# 임의 시드로 만든 판은 남들이 푼 판과 다르므로 순위 비교가 무의미하기 때문.
func fetch_daily(date_str: String = "") -> void:
	if not is_configured():
		daily_fetch_failed.emit()
		return
	var effective_date := date_str if date_str != "" else _today_string()
	var url := "%s/daily?uid=%s&date=%s" % [BASE_URL, SettingsManager.uid.uri_encode(), effective_date]
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT_SECONDS
	add_child(request)
	request.request_completed.connect(_on_daily_completed.bind(request))
	var err := request.request(url)
	if err != OK:
		request.queue_free()
		daily_fetch_failed.emit()

func _on_daily_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray, request: HTTPRequest) -> void:
	request.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		daily_fetch_failed.emit()
		return
	var parser := JSON.new()
	if parser.parse(body.get_string_from_utf8()) != OK or typeof(parser.data) != TYPE_DICTIONARY:
		daily_fetch_failed.emit()
		return
	var data: Dictionary = parser.data
	for key in ["date", "difficulty", "grid_size", "clue_reveal_ratio", "seed"]:
		if not data.has(key):
			daily_fetch_failed.emit()
			return

	_token = String(data.get("token", ""))
	_token_date = String(data["date"])

	daily_fetched.emit({
		"date": String(data["date"]),
		"difficulty": int(data["difficulty"]) as SettingsManager.Difficulty,
		"grid_size": int(data["grid_size"]),
		"clue_reveal_ratio": float(data["clue_reveal_ratio"]),
		"seed": int(data["seed"]),
	})

# puzzle_date는 "지금 날짜"가 아니라 그 판이 속한 데일리 날짜를 넘겨야 한다 —
# UTC 자정을 걸쳐서 푼 경우 지금 날짜로 보내면 토큰과 안 맞아 제출이 거부된다.
func submit_score(puzzle_date: String, elapsed_seconds: float, mistake_count: int) -> void:
	if not is_configured():
		submit_finished.emit(false)
		return
	if _token == "" or _token_date != puzzle_date:
		# 토큰 없이 보내봐야 서버가 401로 거절한다. 조용히 실패로 끝낸다.
		submit_finished.emit(false)
		return
	var body := {
		"uid": SettingsManager.uid,
		"nickname": SettingsManager.nickname,
		"puzzle_date": puzzle_date,
		"elapsed_seconds": elapsed_seconds,
		"mistake_count": clampi(mistake_count, 0, MAX_SUBMITTED_MISTAKES),
		"token": _token,
	}
	# 토큰은 1회용이다. 서버가 nonce를 소비하므로 재사용해봐야 already_submitted만
	# 돌아온다 — 여기서도 바로 비워서 같은 토큰으로 두 번 보내지 않게 한다.
	_token = ""
	_token_date = ""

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
# (서버가 reporter+target+날짜로 중복 제거하므로 연타해도 한 줄만 쌓인다.)
func report_nickname(target_uid: String, puzzle_date: String) -> void:
	if not is_configured():
		report_finished.emit(false)
		return
	var body := {
		"reporter_uid": SettingsManager.uid,
		"target_uid": target_uid,
		"puzzle_date": puzzle_date,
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

# 난이도는 서버가 날짜에서 유도하므로 더 이상 보내지 않는다(응답에는 들어있다).
func fetch_scores(date_str: String = "") -> void:
	if not is_configured():
		fetch_failed.emit()
		return
	var effective_date := date_str if date_str != "" else _today_string()
	var url := "%s/scores?date=%s&uid=%s&limit=%d" % [
		BASE_URL, effective_date, SettingsManager.uid.uri_encode(), RESULT_LIMIT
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
