extends Node

# 상점/재화 API 클라이언트 (backend/shop/README.md 참고). BASE_URL이 비어있으면
# 조용히 아무 요청도 안 보낸다 — LeaderboardClient와 같은 태도.

signal balance_fetched(balance: int)
signal entitlements_fetched(result: Dictionary)
signal reward_claimed(pix_granted: int, balance: int)
signal purchase_verified(success: bool, balance: int)
signal request_failed

const BASE_URL := "https://mosaic-shop.chzzkdevsel.workers.dev"
const TIMEOUT_SECONDS := 8.0

# 데일리 챌린지/일반모드 완료 보상 청구용 서명 토큰 캐시. key는
# "<reward_type>:<date>:<difficulty>". 계정 시스템이 없어서 완전한 부정 청구
# 방지는 안 되지만, 최소한 서버를 안 거친 curl 조작은 막는다 — 리더보드
# 데일리 토큰과 같은 설계(backend/shop/src/index.js의 verifyRewardToken 참고).
var _reward_tokens: Dictionary = {}

func is_configured() -> bool:
	return BASE_URL != ""

func _today_string() -> String:
	var date := Time.get_date_dict_from_system(true)
	return "%04d%02d%02d" % [date.year, date.month, date.day]

func _send_get(path: String, on_complete: Callable) -> void:
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT_SECONDS
	add_child(request)
	request.request_completed.connect(func(result, code, headers, body):
		request.queue_free()
		on_complete.call(result, code, headers, body)
	)
	var err := request.request(BASE_URL + path)
	if err != OK:
		request.queue_free()
		request_failed.emit()

func _send_post(path: String, body_dict: Dictionary, on_complete: Callable) -> void:
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT_SECONDS
	add_child(request)
	request.request_completed.connect(func(result, code, headers, body):
		request.queue_free()
		on_complete.call(result, code, headers, body)
	)
	var err := request.request(
		BASE_URL + path,
		["Content-Type: application/json"],
		HTTPClient.METHOD_POST,
		JSON.stringify(body_dict)
	)
	if err != OK:
		request.queue_free()
		request_failed.emit()

func _parse_json(body: PackedByteArray) -> Variant:
	var parser := JSON.new()
	if parser.parse(body.get_string_from_utf8()) != OK:
		return null
	return parser.data

func fetch_balance(uid: String) -> void:
	if not is_configured():
		return
	_send_get("/balance?uid=%s" % uid.uri_encode(), func(result, code, _headers, body):
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			request_failed.emit()
			return
		var data = _parse_json(body)
		if typeof(data) == TYPE_DICTIONARY and data.has("balance"):
			balance_fetched.emit(int(data["balance"]))
		else:
			request_failed.emit()
	)

func fetch_entitlements(uid: String) -> void:
	if not is_configured():
		return
	_send_get("/entitlements?uid=%s" % uid.uri_encode(), func(result, code, _headers, body):
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			request_failed.emit()
			return
		var data = _parse_json(body)
		if typeof(data) == TYPE_DICTIONARY:
			entitlements_fetched.emit(data)
		else:
			request_failed.emit()
	)

# reward_type: "daily_challenge" | "normal_mode". CUSTOM 난이도는 사람마다
# 조건이 달라 보상 대상이 아니라서(백엔드도 0~2만 허용) 조용히 무시한다.
func request_reward_token(reward_type: String, difficulty: SettingsManager.Difficulty) -> void:
	if not is_configured() or difficulty == SettingsManager.Difficulty.CUSTOM:
		return
	var date_str := _today_string()
	var url := "/reward-token?uid=%s&date=%s&reward_type=%s&difficulty=%d" % [
		SettingsManager.uid.uri_encode(), date_str, reward_type, difficulty
	]
	_send_get(url, func(result, code, _headers, body):
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			return
		var data = _parse_json(body)
		if typeof(data) == TYPE_DICTIONARY and data.has("token"):
			_reward_tokens["%s:%s:%d" % [reward_type, date_str, difficulty]] = data["token"]
	)

func claim_reward(reward_type: String, difficulty: SettingsManager.Difficulty) -> void:
	if not is_configured() or difficulty == SettingsManager.Difficulty.CUSTOM:
		return
	var date_str := _today_string()
	var token: String = _reward_tokens.get("%s:%s:%d" % [reward_type, date_str, difficulty], "")
	var body := {
		"uid": SettingsManager.uid,
		"date": date_str,
		"reward_type": reward_type,
		"difficulty": difficulty,
		"token": token,
	}
	_send_post("/claim-reward", body, func(result, code, _headers, resp_body):
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			request_failed.emit()
			return
		var data = _parse_json(resp_body)
		if typeof(data) == TYPE_DICTIONARY and data.has("ok"):
			reward_claimed.emit(int(data.get("pix_granted", 0)), int(data.get("balance", 0)))
		else:
			request_failed.emit()
	)

# IAPManager가 실제 Play Billing 구매를 성공적으로 마치면(아직 플러그인 미설치라
# 지금은 호출될 일이 없음) purchase_token을 여기로 넘겨서 서버 검증을 거친다.
func verify_purchase(sku: String, purchase_token: String) -> void:
	if not is_configured():
		return
	var body := {
		"uid": SettingsManager.uid,
		"sku": sku,
		"purchase_token": purchase_token,
	}
	_send_post("/verify-purchase", body, func(result, code, _headers, resp_body):
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			purchase_verified.emit(false, 0)
			return
		var data = _parse_json(resp_body)
		if typeof(data) == TYPE_DICTIONARY and data.get("ok", false):
			purchase_verified.emit(true, int(data.get("balance", 0)))
		else:
			purchase_verified.emit(false, 0)
	)
