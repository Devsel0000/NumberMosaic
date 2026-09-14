extends Node

# 계정 연결 (Google Play Games Services). docs/account-plan.md 4·5절.
#
# **로그인은 선택이지 관문이 아니다.** 실패해도 게임은 그대로 되고 기기 uid로
# 계속 쓴다. 그래서 이 파일의 실패 경로는 전부 조용히 끝나거나 상태만 남기고,
# 어디서도 게임 진행을 막지 않는다. PGS를 지원하지 않는 기기·지역이 있다는 것도
# 로그인을 관문으로 만들지 않기로 한 이유다(설계 9절).
#
# ⚠️ **클라이언트는 player ID를 서버에 보내지 않는다.** PGS가 준 auth code만
# 보내고, 서버가 Google과 직접 교환해 얻은 값만 신뢰한다(설계 4-1절). 여기서
# 지름길로 player ID를 읽어 보내려 하지 말 것 — 그러면 남의 ID를 적어 보내
# 그 계정의 픽을 쓸 수 있는 구멍이 열린다.

# 연결 절차가 끝났을 때(성공/실패 무관). 화면은 이 신호를 받고 다시 그리면 된다.
signal state_changed

# 계정에 이미 데이터가 있어서 사용자가 골라야 하는 상황. 두 워커의 요약을 하나로
# 합쳐서 넘긴다 — device/account 각각 {pix, owned_items, clears, best_seconds}.
# 값을 못 받은 항목은 키가 없다(0으로 채우지 않는다 — 0은 거짓말이 된다).
signal link_conflict(device_summary: Dictionary, account_summary: Dictionary)

# 연결 실패. reason은 서버가 준 error 문자열이거나 "network"/"unavailable".
signal link_failed(reason: String)

enum State {
	UNAVAILABLE,  # 플러그인·설정이 없다(안드로이드가 아니거나, 클라이언트 ID 미설정)
	SIGNED_OUT,   # 로그인 안 됨
	WORKING,      # 로그인/연결 진행 중
	CONFLICT,     # 계정에 데이터가 있어 사용자 선택 대기
	LINKED,       # 연결 완료 — SettingsManager.account_id가 채워져 있다
}

# Play Console > PGS > 사용자 인증 정보의 **게임 서버(웹 애플리케이션)** 클라이언트 ID.
#
# 이 값은 비밀이 아니다 — 앱에 박히는 값이고, 실제 교환에 필요한 시크릿은 서버의
# wrangler secret(PGS_OAUTH_CLIENT_SECRET)에만 있다. Android 클라이언트 ID가
# 아니라 **웹** 쪽이어야 한다(서버가 그 짝으로 교환한다).
#
# 비어 있으면 로그인을 아예 시도하지 않고 UNAVAILABLE로 둔다 — BASE_URL이 비면
# 조용히 요청을 안 보내는 ShopClient/LeaderboardClient와 같은 태도다.
const WEB_CLIENT_ID := "797135415063-555dapqorcde1ielmgugp27fg7pcbbq9.apps.googleusercontent.com"

const TIMEOUT_SECONDS := 8.0

# 두 워커는 별개 D1이라 각자 독립적으로 연결을 판단한다(설계 4-2절). 그래서
# 양쪽에 따로 /link-account를 부른다. 순서는 상관없지만 **auth code가 1회용**이라
# 한 번에 하나씩, 코드를 새로 받아가며 순차로 부른다.
const LINK_TARGETS := ["shop", "leaderboard"]

var state: State = State.UNAVAILABLE

# 마지막 실패 이유(화면에 그대로 보여주지 말고 사람 말로 바꿔서 쓸 것).
var last_error: String = ""

# 충돌 화면에 보여줄 양쪽 요약. CONFLICT 상태일 때만 채워져 있다.
var conflict_device: Dictionary = {}
var conflict_account: Dictionary = {}

var _sign_in: PlayGamesSignInClient
var _pending: Array = []          # 아직 안 부른 워커들
var _results: Dictionary = {}     # 워커 -> 응답 Dictionary
var _choice: String = ""          # "" 또는 "account"
var _busy: bool = false

func _ready() -> void:
	if not _is_supported():
		state = State.UNAVAILABLE
		return
	if GodotPlayGameServices.initialize() != GodotPlayGameServices.PlayGamesPluginError.OK:
		state = State.UNAVAILABLE
		return

	# 플러그인이 자동으로 붙여주는 autoload는 GodotPlayGameServices 하나뿐이라
	# 나머지 클라이언트는 직접 만들어 붙인다(addons/.../export_plugin.gd 참고).
	_sign_in = PlayGamesSignInClient.new()
	add_child(_sign_in)
	_sign_in.user_authenticated.connect(_on_user_authenticated)
	_sign_in.server_side_access_requested.connect(_on_auth_code)

	state = State.SIGNED_OUT
	# 앱 시작 시 자동 로그인 시도. PGS v2는 이미 로그인돼 있으면 조용히 통과한다.
	_sign_in.is_authenticated()

# 안드로이드가 아니거나 클라이언트 ID가 안 들어갔으면 시도조차 하지 않는다.
func _is_supported() -> bool:
	if WEB_CLIENT_ID == "":
		return false
	if not OS.has_feature("android"):
		return false
	return ShopClient.is_configured()

func is_available() -> bool:
	return state != State.UNAVAILABLE

func is_linked() -> bool:
	return SettingsManager.account_id != ""

# 설정 화면의 수동 로그인 버튼. 자동 로그인이 실패했거나 사용자가 나중에 마음을
# 바꿨을 때 쓴다.
func sign_in() -> void:
	if state == State.UNAVAILABLE or _busy:
		return
	# 직접 누른 건 "다시 고르겠다"는 뜻이다. 예전에 "이 기기로 계속"을 골랐어도 푼다.
	if SettingsManager.account_link_declined:
		SettingsManager.account_link_declined = false
		SettingsManager.save_settings()
	_busy = true
	state = State.WORKING
	state_changed.emit()
	_sign_in.sign_in()

# 충돌 화면에서 "계정 데이터로 계속"을 골랐을 때. 이게 유일한 선택지다 —
# "기기 데이터로 계정 덮어쓰기"는 서버에 아예 없다(계정 쪽에 실제 결제로 산 것이
# 있으면 돈을 지우는 조작이 되기 때문. 설계 4-3절). **만들지 말 것.**
func resolve_conflict_keep_account() -> void:
	if state != State.CONFLICT or _busy:
		return
	_begin_link("account")

# 충돌 화면에서 "이 기기 기록으로 계속"을 골랐을 때. 서버에는 아무것도 보내지 않는다 —
# 충돌 응답 단계에서 서버는 이미 아무것도 쓰지 않았고(설계 4-3절), 연결을 안 하는
# 것뿐이라 되돌릴 것도 없다. 선택은 기록해서 다음 실행의 자동 로그인이 같은 질문을
# 다시 띄우지 않게 한다.
func dismiss_conflict() -> void:
	if state != State.CONFLICT or _busy:
		return
	conflict_device = {}
	conflict_account = {}
	last_error = ""
	SettingsManager.account_link_declined = true
	SettingsManager.save_settings()
	state = State.SIGNED_OUT
	state_changed.emit()

func _on_user_authenticated(authenticated: bool) -> void:
	if not authenticated:
		_busy = false
		state = State.SIGNED_OUT
		state_changed.emit()
		return
	# 자동 로그인(_busy가 false)인데 사용자가 예전에 "이 기기로 계속"을 골랐으면
	# 연결을 다시 시도하지 않는다. 이미 연결된 사용자는 여기 해당하지 않는다.
	if not _busy and SettingsManager.account_link_declined and not is_linked():
		state = State.SIGNED_OUT
		state_changed.emit()
		return
	_begin_link("")

# ---------- 연결 절차 ----------

func _begin_link(choice: String) -> void:
	_choice = choice
	_pending = LINK_TARGETS.duplicate()
	_results = {}
	_busy = true
	state = State.WORKING
	state_changed.emit()
	# ⚠️ 서버는 기기 uid의 인증 키도 요구한다. 없으면 남의 기기 uid를 자기 계정에 연결해
	# 그 기기의 픽을 가져갈 수 있어서다. 키부터 확보한다.
	if not await ShopClient.ensure_device_auth():
		_fail("device_unregistered")
		return
	_request_next_code()

func _request_next_code() -> void:
	if _pending.is_empty():
		_finish_link()
		return
	# auth code는 1회용이라 워커마다 새로 받는다. 응답은 _on_auth_code로 온다.
	_sign_in.request_server_side_access(WEB_CLIENT_ID, false)

func _on_auth_code(token: String) -> void:
	if _pending.is_empty():
		return
	if token == "":
		_fail("auth_code_empty")
		return
	var target: String = _pending[0]
	_post_link(target, token)

func _base_url_for(target: String) -> String:
	return ShopClient.BASE_URL if target == "shop" else LeaderboardClient.BASE_URL

func _post_link(target: String, auth_code: String) -> void:
	var body := {
		"device_uid": SettingsManager.device_uid,
		"auth_code": auth_code,
	}
	if _choice != "":
		body["choice"] = _choice

	var request := HTTPRequest.new()
	request.timeout = TIMEOUT_SECONDS
	add_child(request)
	request.request_completed.connect(func(result, code, _headers, response_body):
		request.queue_free()
		_on_link_response(target, result, code, response_body)
	)
	var err := request.request(
		_base_url_for(target) + "/link-account",
		["Content-Type: application/json", "Authorization: Bearer %s" % SettingsManager.device_auth_token],
		HTTPClient.METHOD_POST,
		JSON.stringify(body)
	)
	if err != OK:
		request.queue_free()
		_fail("network")

func _on_link_response(target: String, result: int, code: int, response_body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		_fail("network")
		return
	var parser := JSON.new()
	if parser.parse(response_body.get_string_from_utf8()) != OK:
		_fail("bad_response")
		return
	var data: Variant = parser.data
	if typeof(data) != TYPE_DICTIONARY:
		_fail("bad_response")
		return
	var payload: Dictionary = data

	if code >= 400:
		_fail(str(payload.get("error", "http_%d" % code)))
		return

	_results[target] = payload
	_pending.pop_front()
	_request_next_code()

# 두 워커 응답이 다 모였을 때.
func _finish_link() -> void:
	var conflicted := false
	var device_summary := {}
	var account_summary := {}
	var account_id := ""

	for target: String in LINK_TARGETS:
		var payload: Dictionary = _results.get(target, {})
		if str(payload.get("status", "")) == "conflict":
			conflicted = true
			# 워커마다 자기 DB 것만 돌려준다 — shop은 pix/owned_items,
			# leaderboard는 clears/best_seconds. 화면에 나란히 보여주려면
			# 여기서 합쳐야 한다(설계 4-2절: 교차 DB 조회가 안 된다).
			# Dictionary 첨자와 .get()은 Variant다(CLAUDE.md). merge()에 그대로
			# 넘기지 않고 타입을 붙인 지역 변수를 거친다.
			var dev: Dictionary = payload.get("device", {})
			var acc: Dictionary = payload.get("account", {})
			device_summary.merge(dev)
			account_summary.merge(acc)
		account_id = str(payload.get("account_id", account_id))

	if conflicted:
		conflict_device = device_summary
		conflict_account = account_summary
		state = State.CONFLICT
		_busy = false
		state_changed.emit()
		link_conflict.emit(device_summary, account_summary)
		return

	if account_id == "":
		_fail("no_account_id")
		return

	# 계정 id의 인증 키. 서버가 구글 인증을 확인한 뒤에만 준다. 두 워커가 같은 비밀값으로
	# 만들므로 어느 쪽 것이든 같다. 없으면(서버가 이 버전 이전) 갈아타지 않는다 — 키 없이
	# 계정 id로 바꾸면 그 뒤 모든 요청이 거절된다.
	var auth_token := ""
	for target: String in LINK_TARGETS:
		var linked_payload: Dictionary = _results.get(target, {})
		var candidate := str(linked_payload.get("auth_token", ""))
		if candidate != "":
			auth_token = candidate
			break
	if auth_token == "":
		_fail("no_auth_token")
		return
	SettingsManager.account_auth_token = auth_token

	# ⚠️ **양쪽이 모두 linked일 때만** account_id로 갈아탄다. 한쪽만 연결된 상태에서
	# 갈아타면, 아직 연결 안 된 워커에는 계정 id로 물어보게 돼서 사용자가 동의한 적
	# 없는 남의 계정 잔액·기록이 화면에 뜬다.
	SettingsManager.account_id = account_id
	SettingsManager.save_settings()

	# 신원이 바뀌었으니 uid에 묶인 캐시는 전부 버린다. 안 버리면 기기 것의 잔액과
	# 소유 항목이 계정 것인 양 남는다.
	_invalidate_identity_caches()
	# 개인 기록도 새 신원 것으로 맞춘다(계정에 기록이 있으면 그걸 받고, 없으면 올린다).
	StatsManager.on_identity_changed()

	conflict_device = {}
	conflict_account = {}
	last_error = ""
	state = State.LINKED
	_busy = false
	state_changed.emit()

func _fail(reason: String) -> void:
	last_error = reason
	# 충돌 해소 중이었으면(choice="account") 실패해도 **충돌 상태로 되돌린다.**
	# state를 보고 판단하면 안 된다 — _begin_link가 이미 WORKING으로 바꿔놨기
	# 때문에, 그러면 사용자가 고르던 화면과 양쪽 요약이 통째로 사라지고 처음부터
	# 다시 로그인해야 한다.
	var was_resolving_conflict := _choice == "account"
	_pending = []
	_choice = ""
	_busy = false
	# 연결에 실패해도 로그인 자체는 살아 있을 수 있다. 게임은 그대로 되고,
	# 기기 uid로 계속 쓴다 — 여기서 사용자를 막지 않는다.
	state = State.CONFLICT if was_resolving_conflict else State.SIGNED_OUT
	state_changed.emit()
	link_failed.emit(reason)

# uid가 바뀌면 uid에 묶인 캐시는 전부 무효다. 두 클라이언트가 잔액·소유 항목·
# 이용권·보상 토큰·순위 목록을 캐시하고 있어서(요청 한도 때문), 안 버리면 기기
# 값이 계정 값인 척 남는다.
func _invalidate_identity_caches() -> void:
	ShopClient.invalidate_identity_caches()
	LeaderboardClient.invalidate_identity_caches()
