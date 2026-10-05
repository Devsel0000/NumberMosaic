extends Node

# 상점/재화 API 클라이언트 (backend/shop/README.md 참고). BASE_URL이 비어있으면
# 조용히 아무 요청도 안 보낸다 — LeaderboardClient와 같은 태도.

signal balance_fetched(balance: int)
signal entitlements_fetched(result: Dictionary)
signal reward_claimed(pix_granted: int, balance: int)
signal purchase_verified(success: bool, balance: int)
signal request_failed
# 픽으로 코스메틱(개별 색상/아바타 아이콘/테마)을 산 결과. already_owned가 true면
# 이미 갖고 있던 것 — 재차감 없이 그대로 왔다는 뜻.
#
# success가 false면 error_code에 원인이 담긴다("insufficient_balance" /
# "unknown_item" / "purchase_failed", 통신 자체가 실패하면 "network").
# 예전엔 이 값을 버려서 화면이 잔액 부족과 통신 실패를 구분하지 못했고, "픽이
# 부족하거나 구매에 실패했어요"라는 한 문장만 띄웠다 — 사용자는 다시 시도해야
# 할지 픽을 충전해야 할지 알 수 없었다.
signal item_purchased(success: bool, item_id: String, already_owned: bool, balance: int, error_code: String)
signal owned_items_fetched(items: Array)
# 데일리 화면의 달력·연속 기록·월간 보너스 진행(GET /daily-progress). 실패하면 빈 Dictionary.
signal daily_progress_fetched(progress: Dictionary)
# 힌트 등 반복 소비 결과. hint_reason은 요청할 때 넘긴 값 그대로 돌아온다
# (여러 힌트를 거의 동시에 눌렀을 때 어느 응답이 어느 요청 것인지 구분하기
# 위함). already_spent가 true면 같은 요청이 네트워크 재시도로 이미 한 번
# 처리됐다는 뜻(힌트를 두 번 쓴 게 아니라 직전 요청이 실은 성공했었다는 것).
# success가 false면 error_code에 원인이 담긴다(대개 "insufficient_balance").
signal pix_spent(success: bool, hint_reason: String, already_spent: bool, balance: int, error_code: String)

const BASE_URL := "https://mosaic-shop.chzzkdevsel.workers.dev"
const TIMEOUT_SECONDS := 8.0

# 데일리 챌린지/일반모드 완료 보상 청구용 서명 토큰 캐시. key는
# "<reward_type>:<date>:<difficulty>". 계정 시스템이 없어서 완전한 부정 청구
# 방지는 안 되지만, 최소한 서버를 안 거친 curl 조작은 막는다 — 리더보드
# 데일리 토큰과 같은 설계(backend/shop/src/index.js의 verifyRewardToken 참고).
var _reward_tokens: Dictionary = {}

# 마지막 보상 청구에서 같이 받은 월간 보너스(데일리 N회 달성)와 그 달 데일리 횟수.
# reward_claimed 신호를 받는 쪽이 읽는다(신호 인자를 늘리면 기존 연결이 전부 깨진다).
var last_milestone_bonus: int = 0
var last_month_count: int = -1

# 신원(uid)이 바뀌었을 때 uid에 묶인 캐시를 전부 버린다. AccountManager가
# 계정 연결에 성공한 직후 부른다.
#
# ⚠️ 값만 지우고 타임스탬프를 안 지우면 더 나쁘다 — 캐시 창(10분)이 아직
# 살아 있어서 다시 묻지 않고, 화면이 10분 동안 "—"로 남는다. 반드시 같이 지운다.
#
# _reward_tokens도 버려야 한다. 보상 토큰은 서버가 **uid를 payload에 박아**
# 서명한 값이라(backend/shop/src/index.js의 verifyRewardToken), 기기 uid로 받은
# 토큰은 계정 id로 청구할 때 검증에 실패한다.
func invalidate_identity_caches() -> void:
	balance = -1
	_balance_fetched_at_ms = 0
	owned_items = []
	_owned_items_fetched_at_ms = 0
	_owned_items_known = false
	entitlements = {}
	_entitlements_fetched_at_ms = 0
	_entitlements_known = false
	_reward_tokens = {}

func _ready() -> void:
	# 다른 오토로드(SettingsManager의 uid·키)가 다 올라온 뒤에.
	retry_pending_claims.call_deferred()

func is_configured() -> bool:
	return BASE_URL != ""

func _today_string() -> String:
	var date := Time.get_date_dict_from_system(true)
	return "%04d%02d%02d" % [date.year, date.month, date.day]

# ---------- 요청 인증 ----------
#
# ⚠️ 두 워커 모두 uid에 대한 요청에 그 uid의 인증 키를 요구한다(backend 두 index.js의
# isAuthorized). 예전엔 uid만 알면 남의 픽을 쓸 수 있었다. 키를 빼고 보내게 되돌리지 말 것.
#
# 기기 키는 이 워커의 /register가 uid당 **한 번만** 준다. 그래서 받자마자 저장한다 —
# 받아놓고 잃어버리면 같은 uid로는 다시 못 받는다.

signal _registration_finished(ok: bool)

var _registering := false

func auth_headers() -> PackedStringArray:
	return PackedStringArray(["Authorization: Bearer %s" % SettingsManager.auth_token])

# 지금 uid(계정이면 계정 id)의 키가 준비됐는지. 없으면 기기 키를 받아본다.
# 계정에 연결돼 있는데 계정 키가 없으면(이 버전 이전에 연결한 경우) 기기 키로 대신하지
# 않는다 — uid와 짝이 안 맞아 어차피 거절된다. 다음 자동 로그인이 계정 키를 받아온다.
func ensure_auth() -> bool:
	if not is_configured():
		return false
	if SettingsManager.auth_token != "":
		return true
	if SettingsManager.account_id != "":
		return false
	return await ensure_device_auth()

func ensure_device_auth() -> bool:
	if not is_configured():
		return false
	if SettingsManager.device_auth_token != "":
		return true
	# 여러 요청이 동시에 키를 기다리면 등록은 한 번만 보낸다.
	if _registering:
		var waited: bool = await _registration_finished
		return waited
	_registering = true
	var ok := await _register_device()
	_registering = false
	_registration_finished.emit(ok)
	return ok

func _register_device() -> bool:
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT_SECONDS
	add_child(request)
	var err := request.request(
		BASE_URL + "/register",
		["Content-Type: application/json"],
		HTTPClient.METHOD_POST,
		JSON.stringify({"uid": SettingsManager.device_uid})
	)
	if err != OK:
		request.queue_free()
		return false
	var args: Array = await request.request_completed
	request.queue_free()
	var result: int = args[0]
	var code: int = args[1]
	var body: PackedByteArray = args[3]
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		if code == 409:
			# 이 uid는 이미 키를 받았는데 이 기기엔 없다(저장 파일 손상 등). 같은 uid로는
			# 되찾을 수 없다 — 구글 계정 연결로 계정 키를 받는 게 유일한 복구 경로다.
			push_warning("ShopClient: 기기 uid가 이미 등록돼 있지만 인증 키가 없습니다.")
		return false
	var data: Variant = _parse_json(body)
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var token := str((data as Dictionary).get("auth_token", ""))
	if token == "":
		return false
	SettingsManager.device_auth_token = token
	SettingsManager.save_settings()
	return true

func _send_get(path: String, on_complete: Callable) -> void:
	if not await ensure_auth():
		# 실제 네트워크 실패와 같은 모양으로 알려서 호출부의 실패 처리를 그대로 탄다.
		request_failed.emit()
		on_complete.call(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())
		return
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT_SECONDS
	add_child(request)
	request.request_completed.connect(func(result, code, headers, body):
		request.queue_free()
		on_complete.call(result, code, headers, body)
	)
	var err := request.request(BASE_URL + path, auth_headers())
	if err != OK:
		request.queue_free()
		request_failed.emit()

func _send_post(path: String, body_dict: Dictionary, on_complete: Callable) -> void:
	if not await ensure_auth():
		request_failed.emit()
		on_complete.call(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())
		return
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT_SECONDS
	add_child(request)
	request.request_completed.connect(func(result, code, headers, body):
		request.queue_free()
		on_complete.call(result, code, headers, body)
	)
	var headers := auth_headers()
	headers.append("Content-Type: application/json")
	var err := request.request(
		BASE_URL + path,
		headers,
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

# 마지막으로 확인한 픽 잔액. **-1은 "아직 모름"**이고 0과 구분해야 한다
# (0으로 표시하면 거짓말이 된다 — CLAUDE.md 참고).
#
# 이 값이 있어야 화면을 넘길 때마다 잔액이 "—"로 깜빡이지 않는다. 예전엔 캐시가
# 없어서 홈·꾸미기·게임·상점 네 화면이 각자 _ready()에서 서버를 부르고, 응답이
# 올 때까지 -1을 그대로 보여줬다. 화면을 넘길 때마다 요청이 나가고 매번 깜빡였다.
var balance: int = -1

# 잔액을 마지막으로 서버에서 받아온 시각(ms). 아래 캐시 유효시간과 같이 쓴다.
var _balance_fetched_at_ms: int = 0

# 이 시간 안에는 다시 묻지 않는다. 잔액이 바뀌는 경로(구매/힌트/보상)는 전부
# 응답에 새 잔액이 실려 오므로 그때 캐시를 갱신한다 — 즉 이 창을 늘려도
# 실제로 낡은 값을 보여줄 일은 화면 밖에서 잔액이 바뀌었을 때뿐이다.
# 10분. 짧게 잡을 이유가 없다 — **계정 시스템이 없어서 uid가 기기 로컬**이라,
# 이 기기의 잔액을 바꿀 수 있는 주체는 이 앱 자신뿐이다. 그리고 잔액이 바뀌는
# 경로(보상/구매/힌트/결제검증)는 전부 응답에 새 잔액이 실려 와 _remember_balance()로
# 캐시를 갱신한다. 유일한 예외인 광고 보상(AdMob SSV는 서버가 직접 지급)은
# shop.gd의 _on_ad_watch_finished()가 force=true로 조회해 캐시를 건너뛴다.
const BALANCE_CACHE_MS := 600000

# 소유 항목 / 이용권도 같은 이유로 캐시한다. 둘 다 **구매했을 때만 바뀌는 값**이라
# 화면을 열 때마다 물어볼 이유가 없다.
#
# ⚠️ 서버 요청 한도가 실제 병목이다. 두 워커 모두 LENIENT = **IP당 60초에 30회**인데,
# shop 쪽은 /balance · /entitlements · /reward-token · /owned-items가 **그 한 통을
# 나눠 쓴다.** 캐시가 없으면 꾸미기(잔액+소유목록) → 상점(잔액+이용권) →
# 홈(잔액) → 게임(잔액+토큰) 식으로 화면만 오가도 금방 30회에 닿고, 그다음엔
# 429가 떨어져 화면이 통째로 "불러오지 못했어요"가 된다.
# (공용 와이파이·통신사 NAT면 여러 사용자가 한 통을 나눠 쓴다 — 더 빨리 찬다.)
var owned_items: Array = []
var _owned_items_fetched_at_ms: int = 0
var _owned_items_known: bool = false

var entitlements: Dictionary = {}
var _entitlements_fetched_at_ms: int = 0
var _entitlements_known: bool = false

# 소유 항목은 purchase_item 성공 시 캐시에 바로 반영되고, 그 외에 바뀌는 경로가
# 없다(광고 SSV는 픽만 주고 항목은 안 준다). 이용권은 verify_purchase 성공 시
# 캐시를 버린다. 만료는 응답에 실려 오는 시각을 클라이언트가 직접 비교하므로
# 캐시된 값이 오래돼도 만료 판정은 틀리지 않는다.
const OWNED_CACHE_MS := 600000
const ENTITLEMENTS_CACHE_MS := 600000

# force가 true면 캐시를 무시하고 반드시 서버에 묻는다(상점 화면의 새로고침 등).
func fetch_balance(uid: String, force: bool = false) -> void:
	if not is_configured():
		return
	if not force and balance >= 0:
		var age := Time.get_ticks_msec() - _balance_fetched_at_ms
		if age < BALANCE_CACHE_MS:
			# 요청은 건너뛰되, 구독자가 값을 받을 수 있게 신호는 보낸다.
			# 지금 프레임에 바로 쏘면 아직 connect 하지 않은 호출부가 놓치므로
			# 한 프레임 뒤로 미룬다.
			balance_fetched.emit.call_deferred(balance)
			return
	_send_get("/balance?uid=%s" % uid.uri_encode(), func(result, code, _headers, body):
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			request_failed.emit()
			return
		var data = _parse_json(body)
		if typeof(data) == TYPE_DICTIONARY and data.has("balance"):
			_remember_balance(int(data["balance"]))
			balance_fetched.emit(balance)
		else:
			request_failed.emit()
	)

# 잔액이 실려 온 모든 응답이 여기를 거친다. 한 곳에서만 쓰면 캐시가 어긋나지 않는다.
func _remember_balance(new_balance: int) -> void:
	if new_balance < 0:
		return
	balance = new_balance
	_balance_fetched_at_ms = Time.get_ticks_msec()

func fetch_entitlements(uid: String, force: bool = false) -> void:
	if not is_configured():
		return
	if not force and _entitlements_known:
		if Time.get_ticks_msec() - _entitlements_fetched_at_ms < ENTITLEMENTS_CACHE_MS:
			entitlements_fetched.emit.call_deferred(entitlements)
			return
	_send_get("/entitlements?uid=%s" % uid.uri_encode(), func(result, code, _headers, body):
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			request_failed.emit()
			return
		var data = _parse_json(body)
		if typeof(data) == TYPE_DICTIONARY:
			entitlements = data
			_entitlements_known = true
			_entitlements_fetched_at_ms = Time.get_ticks_msec()
			entitlements_fetched.emit(entitlements)
		else:
			request_failed.emit()
	)

# reward_type: "daily_challenge" | "normal_mode". 일반 모드 보상은 난이도 무관(CUSTOM 포함,
# 2026-10-05). 예전엔 CUSTOM을 조용히 건너뛰어서 완료 화면 보상 줄이 "확인 중…"에 멈춰 있었다.
#
# date_str: 데일리는 **그 판의 데일리 날짜**(GameManager.daily_date)를 넘긴다. 예전엔 항상 "지금"
# 날짜를 써서 ① 한국 오전 9시(UTC 자정)를 걸쳐 풀면 시작 때 받은 토큰과 날짜가 어긋나 보상이
# 사라졌고 ② 어제 데일리를 이어서 오늘 깨면 오늘 데일리를 한 것으로 달력에 찍혔다.
# 비우면 오늘(UTC) — 일반 모드.
func request_reward_token(reward_type: String, difficulty: SettingsManager.Difficulty, date_str: String = "") -> void:
	if not is_configured():
		return
	if date_str == "":
		date_str = _today_string()
	_fetch_reward_token(reward_type, difficulty, date_str, func(_token: String) -> void: pass)

func _fetch_reward_token(reward_type: String, difficulty: int, date_str: String, done: Callable) -> void:
	var url := "/reward-token?uid=%s&date=%s&reward_type=%s&difficulty=%d" % [
		SettingsManager.uid.uri_encode(), date_str, reward_type, difficulty
	]
	_send_get(url, func(result, code, _headers, body):
		var token := ""
		if result == HTTPRequest.RESULT_SUCCESS and code == 200:
			var data = _parse_json(body)
			if typeof(data) == TYPE_DICTIONARY and data.has("token"):
				token = String(data["token"])
				_reward_tokens["%s:%s:%d" % [reward_type, date_str, difficulty]] = token
		done.call(token)
	)

func claim_reward(reward_type: String, difficulty: SettingsManager.Difficulty, date_str: String = "") -> void:
	if not is_configured():
		return
	if date_str == "":
		date_str = _today_string()
	_claim({"reward_type": reward_type, "difficulty": difficulty, "date": date_str}, true)

# 실패한 청구는 기기에 적어뒀다가 다음 실행 때 다시 보낸다(서버가 같은 날 중복 지급을 막으므로
# 다시 보내도 안전하다). 예전엔 네트워크가 잠깐 끊기면 그날 보상과 데일리 달력 기록이 사라졌다.
# 서버가 날짜를 오늘 ±1일만 받으므로 400(invalid_date 등)이 오면 버린다 — 그래서 무한히 쌓이지 않는다.
const PENDING_CLAIMS_PATH := "user://pending_reward_claims.json"

# 마지막 청구가 실패해서 나중에 다시 보내려고 적어뒀는지(완료 화면 문구용).
var last_claim_queued := false

func _claim(claim: Dictionary, emit_result: bool) -> void:
	var key := "%s:%s:%d" % [claim["reward_type"], claim["date"], claim["difficulty"]]
	var token: String = _reward_tokens.get(key, "")
	if token == "":
		# 토큰이 없으면(시작할 때 오프라인이었거나, 재시도라 캐시가 비었거나) 지금 받아서 청구한다.
		_fetch_reward_token(claim["reward_type"], claim["difficulty"], claim["date"], func(t: String) -> void:
			_post_claim(claim, t, emit_result)
		)
		return
	_post_claim(claim, token, emit_result)

func _post_claim(claim: Dictionary, token: String, emit_result: bool) -> void:
	var body := {
		"uid": SettingsManager.uid,
		"date": claim["date"],
		"reward_type": claim["reward_type"],
		"difficulty": claim["difficulty"],
		"token": token,
	}
	_send_post("/claim-reward", body, func(result, code, _headers, resp_body):
		var data = _parse_json(resp_body) if result == HTTPRequest.RESULT_SUCCESS and code == 200 else null
		if typeof(data) == TYPE_DICTIONARY and data.has("ok"):
			_remove_pending_claim(claim)
			_remember_balance(int(data.get("balance", -1)))
			last_milestone_bonus = int(data.get("milestone_bonus", 0))
			last_month_count = int(data.get("month_count", -1))
			last_claim_queued = false
			reward_claimed.emit(int(data.get("pix_granted", 0)), int(data.get("balance", 0)))
			return
		if result == HTTPRequest.RESULT_SUCCESS and code == 400:
			_remove_pending_claim(claim)  # 날짜가 지났거나 형식이 틀림 — 다시 보내도 안 된다.
			last_claim_queued = false
		else:
			_add_pending_claim(claim)
			last_claim_queued = true
		if emit_result:
			request_failed.emit()
	)

func retry_pending_claims() -> void:
	if not is_configured():
		return
	for claim: Dictionary in _load_pending_claims():
		_claim(claim, false)

func _load_pending_claims() -> Array:
	if not FileAccess.file_exists(PENDING_CLAIMS_PATH):
		return []
	var data = JSON.parse_string(FileAccess.get_file_as_string(PENDING_CLAIMS_PATH))
	var out := []
	if typeof(data) == TYPE_ARRAY:
		for c: Variant in data:
			if typeof(c) == TYPE_DICTIONARY and c.has("reward_type") and c.has("date") and c.has("difficulty"):
				out.append({"reward_type": String(c["reward_type"]), "date": String(c["date"]), "difficulty": int(c["difficulty"])})
	return out

func _save_pending_claims(claims: Array) -> void:
	var f := FileAccess.open(PENDING_CLAIMS_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("ShopClient: 보상 재시도 목록 저장 실패")
		return
	f.store_string(JSON.stringify(claims))

func _add_pending_claim(claim: Dictionary) -> void:
	var claims := _load_pending_claims()
	if not claims.has(claim):
		claims.append(claim)
		_save_pending_claims(claims)

func _remove_pending_claim(claim: Dictionary) -> void:
	var claims := _load_pending_claims()
	if claims.has(claim):
		claims.erase(claim)
		_save_pending_claims(claims)

# month: "YYYYMM"(UTC, 데일리 퍼즐 날짜 기준). 캐시하지 않는다 — 화면을 열 때 한 번만 부른다.
func fetch_daily_progress(month: String) -> void:
	if not is_configured():
		daily_progress_fetched.emit({})
		return
	_send_get("/daily-progress?uid=%s&month=%s" % [SettingsManager.uid.uri_encode(), month], func(result, code, _headers, body):
		var data = _parse_json(body) if result == HTTPRequest.RESULT_SUCCESS and code == 200 else null
		daily_progress_fetched.emit(data if typeof(data) == TYPE_DICTIONARY else {})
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
			_remember_balance(int(data.get("balance", -1)))
			# 이용권(광고 제거)을 샀을 수 있으므로 캐시를 버린다 — 다음 조회는
			# 반드시 서버에 묻는다.
			_entitlements_known = false
			purchase_verified.emit(true, int(data.get("balance", 0)))
		else:
			purchase_verified.emit(false, 0)
	)

# 픽으로 코스메틱(개별 색상/아바타 아이콘)을 산다 — 실제 결제(Play Billing)
# 없이 이미 갖고 있는 픽 잔액에서 차감. 가격은 서버(backend/shop/src/index.js의
# PIX_ITEM_PRICES)가 정하고 여기선 안 보낸다 — 클라이언트가 가격을 실어
# 보내봐야 서버가 무시하므로 아예 헷갈릴 여지를 없앤다.
func purchase_item(item_id: String) -> void:
	if not is_configured():
		item_purchased.emit(false, item_id, false, -1, "network")
		return
	var body := {"uid": SettingsManager.uid, "item_id": item_id}
	_send_post("/purchase-item", body, func(result, _code, _headers, resp_body):
		if result != HTTPRequest.RESULT_SUCCESS:
			item_purchased.emit(false, item_id, false, -1, "network")
			return
		var data = _parse_json(resp_body)
		if typeof(data) != TYPE_DICTIONARY:
			item_purchased.emit(false, item_id, false, -1, "network")
			return
		if data.get("ok", false):
			_remember_balance(int(data.get("balance", -1)))
			# 방금 산 항목을 캐시에 바로 넣는다. 구매 응답이 곧 최신 상태라
			# 여기서 반영하면 화면이 소유목록을 다시 물어볼 이유가 없다.
			if _owned_items_known and not owned_items.has(item_id):
				owned_items.append(item_id)
			item_purchased.emit(true, item_id, bool(data.get("already_owned", false)), int(data.get("balance", 0)), "")
		else:
			# 실패 응답엔 balance가 없다. 0으로 흘려보내면 화면이 "픽 0개"라고
			# 거짓으로 표시하므로(이 프로젝트 기조상 안 됨) -1("아직 모름")로 둔다.
			item_purchased.emit(false, item_id, false, -1, String(data.get("error", "purchase_failed")))
	)

func fetch_owned_items(uid: String, force: bool = false) -> void:
	if not is_configured():
		return
	if not force and _owned_items_known:
		if Time.get_ticks_msec() - _owned_items_fetched_at_ms < OWNED_CACHE_MS:
			owned_items_fetched.emit.call_deferred(owned_items)
			return
	_send_get("/owned-items?uid=%s" % uid.uri_encode(), func(result, code, _headers, body):
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			request_failed.emit()
			return
		var data = _parse_json(body)
		if typeof(data) == TYPE_DICTIONARY and data.has("items"):
			owned_items = data["items"]
			_owned_items_known = true
			_owned_items_fetched_at_ms = Time.get_ticks_msec()
			owned_items_fetched.emit(owned_items)
		else:
			request_failed.emit()
	)

# 게임 내 힌트 등 반복 소비되는 픽 지출. hint_reason은 backend/shop의
# HINT_PRICES 키("hint_reveal_cell"/"hint_reveal_clue"/"hint_add_clue")와
# 맞아야 한다. 요청마다 새 nonce를 만들어서, 네트워크 타임아웃 후 클라이언트가
# 재시도해도 서버가 두 번 차감하지 않게 한다(같은 힌트를 의도적으로 또 사는
# 것과는 다른 문제 — 그건 매번 새 nonce라 정상적으로 다시 차감된다).
func spend_pix(hint_reason: String) -> void:
	if not is_configured():
		pix_spent.emit(false, hint_reason, false, 0, "not_configured")
		return
	var nonce := str(Time.get_unix_time_from_system()) + "-" + str(randi())
	var body := {"uid": SettingsManager.uid, "reason": hint_reason, "nonce": nonce}
	_send_post("/spend-pix", body, func(result, code, _headers, resp_body):
		if result != HTTPRequest.RESULT_SUCCESS:
			pix_spent.emit(false, hint_reason, false, 0, "network_error")
			return
		var data = _parse_json(resp_body)
		if typeof(data) != TYPE_DICTIONARY:
			pix_spent.emit(false, hint_reason, false, 0, "network_error")
			return
		if data.get("ok", false):
			_remember_balance(int(data.get("balance", -1)))
			pix_spent.emit(true, hint_reason, bool(data.get("already_spent", false)), int(data.get("balance", 0)), "")
		else:
			pix_spent.emit(false, hint_reason, false, int(data.get("balance", 0)), String(data.get("error", "unknown")))
	)
