extends Node

# 데일리 퍼즐 리더보드 + 데일리 시드 + 개인 기록 API 클라이언트
# (backend/leaderboard/README.md 참고). BASE_URL이 비어있으면(백엔드 미배포 상태)
# 조용히 아무 것도 하지 않는다 — 안 되는 걸 되는 척하지 않는다.
#
# ⚠️ 모든 요청은 인증 키를 붙여 보낸다(ShopClient.ensure_auth / auth_headers). 키 발급은
# 상점 워커가 맡고, 이 워커는 같은 비밀값으로 키를 검증만 한다. 예전엔 uid 하나만 알면
# 남의 이름으로 점수·신고를 보낼 수 있었다 — 키 없이 보내도록 되돌리지 말 것.

signal scores_fetched(result: Dictionary)
signal fetch_failed
# already_submitted가 true면 요청 자체는 성공했지만 오늘 이 판의 점수는 이미
# 다른 시도(또는 이번 시도의 재전송)로 기록돼 있어서 반영되지 않았다는 뜻이다
# (아래 "데일리 재도전 정책" 참고). success가 false면 always false.
signal submit_finished(success: bool, already_submitted: bool)
signal report_finished(success: bool)
# 오늘(또는 지정 날짜)의 데일리 시드/난이도/격자 크기를 받아왔다.
# info = {date, difficulty, grid_size, clue_reveal_ratio, seed}
signal daily_fetched(info: Dictionary)
signal daily_fetch_failed
# 서버에 저장된 개인 기록. 아직 한 번도 올린 적이 없으면 빈 Dictionary.
# 모양은 StatsManager.to_server_dict()와 같다.
signal stats_fetched(stats: Dictionary)
signal stats_fetch_failed
# 올린 기록을 서버가 기존 기록과 합친 결과(StatsManager가 로컬에 다시 반영한다).
signal stats_uploaded(merged: Dictionary)

const BASE_URL := "https://mosaic-leaderboard.chzzkdevsel.workers.dev"
const TIMEOUT_SECONDS := 8.0
const RESULT_LIMIT := 50
# 서버의 위생 검사 상한과 같은 값. 광고 이어하기를 계속하면 누적 실수가 이론상
# 무한히 늘 수 있는데, 그 값을 그대로 보내면 400으로 제출 자체가 실패한다.
const MAX_SUBMITTED_MISTAKES := 99

# 데일리 퍼즐의 시드/난이도/격자 크기는 서버가 정한다(GET /daily). 예전엔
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

func _json_headers() -> PackedStringArray:
	var headers := ShopClient.auth_headers()
	headers.append("Content-Type: application/json")
	return headers

# 데일리 퍼즐을 시작하기 직전에 호출한다. 성공하면 daily_fetched, 실패하면
# daily_fetch_failed. 서버 값을 못 받으면 데일리를 시작하지 않는다 — 로컬에서
# 임의 시드로 만든 판은 남들이 푼 판과 다르므로 순위 비교가 무의미하기 때문.
func fetch_daily(date_str: String = "") -> void:
	if not is_configured() or not await ShopClient.ensure_auth():
		daily_fetch_failed.emit()
		return
	var effective_date := date_str if date_str != "" else _today_string()
	var url := "%s/daily?uid=%s&date=%s" % [BASE_URL, SettingsManager.uid.uri_encode(), effective_date]
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT_SECONDS
	add_child(request)
	request.request_completed.connect(_on_daily_completed.bind(request))
	var err := request.request(url, ShopClient.auth_headers())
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
	for key: String in ["date", "difficulty", "grid_size", "clue_reveal_ratio", "seed"]:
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

# 데일리 재도전 정책: 그 날의 데일리는 "처음 성공한 한 번"만 리더보드에
# 반영된다(서버가 (uid, puzzle_date, difficulty) 조합의 첫 기록만 유지하고
# 이후 제출은 조용히 무시함 — backend/leaderboard/src/index.js의 handleSubmit
# 참고). 재시도 자체는 막지 않는다 — 계속 연습해서 완주해도 되지만, 그 결과는
# 이미 오늘 기록이 있으면 반영되지 않을 뿐이다. 그래서 이 함수는 실패했던 판을
# 다시 풀어 완료했을 때도 항상 호출해도 안전하다(서버가 알아서 걸러줌).
#
# puzzle_date는 "지금 날짜"가 아니라 그 판이 속한 데일리 날짜를 넘겨야 한다 —
# UTC 자정을 걸쳐서 푼 경우 지금 날짜로 보내면 토큰과 안 맞아 제출이 거부된다.
func submit_score(puzzle_date: String, elapsed_seconds: float, mistake_count: int) -> void:
	if not is_configured() or not await ShopClient.ensure_auth():
		submit_finished.emit(false, false)
		return
	# 내 기록이 올라가면 이 날짜 순위는 확실히 바뀐다. 캐시를 미리 버려서
	# 완료 직후 리더보드를 열었을 때 옛 순위가 뜨지 않게 한다.
	_invalidate_scores_cache(puzzle_date)
	if _token == "" or _token_date != puzzle_date:
		# 캐시된 토큰이 없다 — 보통 앱을 껐다 켜서 저장된 데일리 판을 이어간
		# 경우다(토큰은 세이브 파일에 저장하지 않고 메모리에만 들고 있음). 이 날짜로
		# 토큰을 다시 받아본다 — 시드는 날짜에서 결정론적으로 유도되므로 새 토큰도
		# 똑같은 판을 가리킨다.
		if not await _refetch_token_for(puzzle_date):
			submit_finished.emit(false, false)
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
	var err := request.request(BASE_URL + "/scores", _json_headers(), HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		submit_finished.emit(false, false)
		request.queue_free()

# fetch_daily()를 호출해 완료될 때까지 기다리고, 그 결과로 puzzle_date에 맞는
# 토큰이 실제로 준비됐는지 돌려준다. 공개 daily_fetched/daily_fetch_failed
# 시그널을 그대로 재사용한다.
#
# ⚠️ 결과는 Dictionary에 담는다. GDScript 람다는 바깥 지역변수를 **값으로**
# 캡처해서, 예전처럼 `var done := false`를 람다 안에서 true로 바꿔도 바깥의
# done은 그대로다 — 아래 while이 영원히 돌고 제출이 끝나지 않았다(앱을 껐다 켜서
# 이어 푼 데일리가 순위에 안 올라가는 경로). bool로 되돌리지 말 것.
#
# 둘 다 CONNECT_ONE_SHOT으로 걸면 실제로 발화하는 건 하나뿐이라 나머지 하나가
# 해제되지 않고 쌓였다. 끝난 뒤 둘 다 직접 끊는다.
func _refetch_token_for(puzzle_date: String) -> bool:
	var result := {"done": false, "ok": false}
	var on_ok := func(_info: Dictionary) -> void:
		result["done"] = true
		result["ok"] = true
	var on_fail := func() -> void:
		result["done"] = true
	daily_fetched.connect(on_ok)
	daily_fetch_failed.connect(on_fail)
	fetch_daily(puzzle_date)
	while not result["done"]:
		await get_tree().process_frame
	daily_fetched.disconnect(on_ok)
	daily_fetch_failed.disconnect(on_fail)
	return bool(result["ok"]) and _token_date == puzzle_date

# 순위 항목 신고. entry_id는 GET /scores가 준 불투명한 값이다.
#
# ⚠️ 앱은 다른 사람의 uid를 받지도 보여주지도 않는다. 예전엔 순위 응답에 모두의 uid가
# 그대로 실려 있었고, uid만 알면 그 사람의 픽을 쓸 수 있었다. 제재는 uid 단위로 해야
# 하므로, 서버가 entry_id를 원래 uid로 되돌려 reports 표에 그대로 기록한다(앱에만 안 보일
# 뿐 검수에 필요한 정보는 줄지 않는다). uid를 받아오도록 되돌리지 말 것.
func report_nickname(entry_id: String, puzzle_date: String) -> void:
	if entry_id == "" or not is_configured() or not await ShopClient.ensure_auth():
		report_finished.emit(false)
		return
	var body := {
		"reporter_uid": SettingsManager.uid,
		"entry_id": entry_id,
		"puzzle_date": puzzle_date,
	}
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT_SECONDS
	add_child(request)
	request.request_completed.connect(_on_report_completed.bind(request))
	var err := request.request(BASE_URL + "/report", _json_headers(), HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		report_finished.emit(false)
		request.queue_free()

func _on_report_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray, request: HTTPRequest) -> void:
	request.queue_free()
	report_finished.emit(result == HTTPRequest.RESULT_SUCCESS and response_code == 200)

# ---------- 개인 기록 ----------
#
# 난이도×모드별 완료 횟수·최고·누적 시간과 연속 도전(StatsManager). 기기를 바꿔도
# 남도록 서버에도 둔다. 합치는 규칙은 서버(mergeStats)와 StatsManager.merge가 같다.

func fetch_stats() -> void:
	if not is_configured() or not await ShopClient.ensure_auth():
		stats_fetch_failed.emit()
		return
	var url := "%s/stats?uid=%s" % [BASE_URL, SettingsManager.uid.uri_encode()]
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT_SECONDS
	add_child(request)
	request.request_completed.connect(_on_stats_fetched.bind(request))
	var err := request.request(url, ShopClient.auth_headers())
	if err != OK:
		request.queue_free()
		stats_fetch_failed.emit()

func _on_stats_fetched(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray, request: HTTPRequest) -> void:
	request.queue_free()
	var data: Variant = _parse_ok(result, response_code, body)
	if data == null:
		stats_fetch_failed.emit()
		return
	var stats: Variant = (data as Dictionary).get("stats")
	stats_fetched.emit(stats if typeof(stats) == TYPE_DICTIONARY else {})

func upload_stats(stats: Dictionary) -> void:
	if not is_configured() or not await ShopClient.ensure_auth():
		return
	var body := {"uid": SettingsManager.uid, "stats": stats}
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT_SECONDS
	add_child(request)
	request.request_completed.connect(_on_stats_uploaded.bind(request))
	var err := request.request(BASE_URL + "/stats", _json_headers(), HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		request.queue_free()

func _on_stats_uploaded(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray, request: HTTPRequest) -> void:
	request.queue_free()
	var data: Variant = _parse_ok(result, response_code, body)
	if data == null:
		return  # 다음에 판을 끝낼 때 전체를 다시 올리므로 여기서 재시도하지 않는다.
	var merged: Variant = (data as Dictionary).get("stats")
	if typeof(merged) == TYPE_DICTIONARY:
		stats_uploaded.emit(merged)

func _parse_ok(result: int, response_code: int, body: PackedByteArray) -> Variant:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		return null
	var parser := JSON.new()
	if parser.parse(body.get_string_from_utf8()) != OK or typeof(parser.data) != TYPE_DICTIONARY:
		return null
	return parser.data

# ---------- 순위 조회 ----------
#
# 날짜별 순위 결과 캐시. 리더보드 화면은 최근 7일을 탭으로 보여주는데, 탭을
# 옮길 때마다 조회가 나갔다. **`GET /scores`의 요청 한도는 IP당 60초에 30회**라
# (backend/leaderboard/wrangler.toml의 RATE_LIMITER_LENIENT) 탭을 오가며 날짜를
# 비교하다 보면 실제로 429에 걸리고, 그러면 화면이 통째로 실패로 뜬다.
# 공용 와이파이·통신사 NAT면 여러 사용자가 한 통을 나눠 써서 더 빨리 찬다.
#
# 유효시간은 **날짜가 아직 바뀔 수 있는지**로 나뉜다. 서버(handleSubmit)가
# `withinDateSlop`으로 **오늘 ±1일에만 점수 제출을 받으므로**, 그저께 이전 날짜의
# 순위는 **아무도 더 올릴 수 없다 = 영원히 안 변한다.**
var _scores_cache: Dictionary = {}
var _scores_cached_at_ms: Dictionary = {}
# 오늘/어제 — 남들이 계속 올리는 중이라 짧게.
const SCORES_CACHE_MS := 60000
# 그저께 이전 — 서버가 제출을 거부하는 날짜. 앱이 켜져 있는 동안 다시 묻지 않는다.
const SCORES_CACHE_SETTLED_MS := 24 * 60 * 60 * 1000

# "YYYYMMDD"를 1970-01-01부터의 일수로. 형식이 이상하면 -1.
func _day_number(date_str: String) -> int:
	if date_str.length() != 8 or not date_str.is_valid_int():
		return -1
	var unix := Time.get_unix_time_from_datetime_string("%s-%s-%sT00:00:00" % [
		date_str.substr(0, 4), date_str.substr(4, 2), date_str.substr(6, 2)
	])
	if unix <= 0:
		return -1
	return int(unix / 86400)

# 이 날짜에 아직 점수가 더 올라올 수 있는가. 서버의 withinDateSlop과 같은 규칙이다
# (DATE_SLOP_DAYS = 1). **서버 규칙을 바꾸면 여기도 같이 고칠 것.**
func _scores_still_changing(date_str: String) -> bool:
	var day := _day_number(date_str)
	if day < 0:
		return true  # 모르면 안전한 쪽(계속 바뀜)으로
	var today := int(Time.get_unix_time_from_system() / 86400)
	return absi(day - today) <= 1

# force가 true면 캐시를 무시한다(사용자가 직접 새로고침할 때 등).
#
# 응답의 각 항목에는 uid가 없고 entry_id(신고용)와 is_me(내 기록인지)만 있다.
# 인증 키가 없으면 uid를 보내지 않는다 — 서버가 어차피 무시하고, "내 기록" 없이
# 순위만 보여주면 된다.
func fetch_scores(date_str: String = "", force: bool = false) -> void:
	if not is_configured():
		fetch_failed.emit()
		return
	var effective_date := date_str if date_str != "" else _today_string()
	if not force and _scores_cache.has(effective_date):
		var age: int = Time.get_ticks_msec() - int(_scores_cached_at_ms[effective_date])
		var ttl := SCORES_CACHE_MS if _scores_still_changing(effective_date) else SCORES_CACHE_SETTLED_MS
		if age < ttl:
			# 한 프레임 뒤에 보낸다 — 같은 프레임에 쏘면 아직 connect 하지 않은
			# 호출부가 놓친다.
			scores_fetched.emit.call_deferred(_scores_cache[effective_date])
			return
	var authed: bool = await ShopClient.ensure_auth()
	var url := "%s/scores?date=%s&limit=%d" % [BASE_URL, effective_date, RESULT_LIMIT]
	var headers := PackedStringArray()
	if authed:
		url += "&uid=%s" % SettingsManager.uid.uri_encode()
		headers = ShopClient.auth_headers()
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT_SECONDS
	add_child(request)
	request.request_completed.connect(_on_fetch_completed.bind(request))
	var err := request.request(url, headers)
	if err != OK:
		fetch_failed.emit()
		request.queue_free()

# 신원(uid)이 바뀌었을 때 uid에 묶인 캐시를 전부 버린다(ShopClient의 같은 이름
# 함수와 짝). AccountManager가 계정 연결 직후 부른다.
#
# 제출 토큰은 서버가 uid를 박아 서명한 1회용 값이라, 기기 uid로 받은 토큰으로는
# 계정 id로 제출할 수 없다. 순위 목록 캐시도 is_me가 uid 기준이라 버린다.
func invalidate_identity_caches() -> void:
	_token = ""
	_token_date = ""
	_scores_cache = {}
	_scores_cached_at_ms = {}

# 내 점수를 올렸으면 그 날짜의 순위는 확실히 바뀌었다. 해당 날짜 캐시만 버려서
# 다음 조회가 반드시 서버에 묻게 한다(다른 날짜 캐시는 그대로 둔다).
func _invalidate_scores_cache(date_str: String) -> void:
	_scores_cache.erase(date_str)
	_scores_cached_at_ms.erase(date_str)

func _on_submit_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray, request: HTTPRequest) -> void:
	request.queue_free()
	var success := result == HTTPRequest.RESULT_SUCCESS and response_code == 200
	if not success:
		submit_finished.emit(false, false)
		return
	var parser := JSON.new()
	var already_submitted := false
	if parser.parse(body.get_string_from_utf8()) == OK and typeof(parser.data) == TYPE_DICTIONARY:
		already_submitted = bool(parser.data.get("already_submitted", false))
	submit_finished.emit(true, already_submitted)

func _on_fetch_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray, request: HTTPRequest) -> void:
	request.queue_free()
	var data: Variant = _parse_ok(result, response_code, body)
	if data == null:
		fetch_failed.emit()
		return
	var fetched: Dictionary = data
	var cache_key := String(fetched.get("date", ""))
	if cache_key != "":
		_scores_cache[cache_key] = fetched
		_scores_cached_at_ms[cache_key] = Time.get_ticks_msec()
	scores_fetched.emit(fetched)

func _today_string() -> String:
	var date := Time.get_date_dict_from_system(true)
	return "%04d%02d%02d" % [date.year, date.month, date.day]
