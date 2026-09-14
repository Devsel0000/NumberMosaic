extends Node

# Google Play Billing 연동
# (godot-sdk-integrations/godot-google-play-billing v3.3.0, addons/GodotGooglePlayBilling).
#
# ⚠️ **클라이언트가 "샀다"고 말하는 걸 믿고 재화를 주지 않는다.** 이 매니저는
# 구매 흐름을 띄우고 purchase_token을 받는 것까지만 하고, 실제 지급은 서버가
# Google Play Developer API로 영수증을 검증한 뒤에만 일어난다
# (backend/shop/src/index.js의 handleVerifyPurchase). 위조된 영수증으로 무한
# 재화를 만들 수 있어서다. **여기서 픽을 직접 더하도록 고치지 말 것.**
#
# ⚠️ **소비(consume)는 반드시 서버 검증이 성공한 뒤에 한다.** Google Play는
# 구매 후 3일 안에 확인(acknowledge)하지 않으면 **자동 환불**하고, 소모성 상품은
# 소비해야 다시 살 수 있다. consume_purchase()는 확인을 겸하므로 이것 하나로 둘 다
# 해결된다(backend/shop/README.md의 "구매 확인/소비" 절).
#   - 검증 **전에** 소비하면: 서버엔 기록이 없는데 구매만 사라진다 = 돈 받고 안 준 것.
#   - 검증 **후에도** 소비 안 하면: 3일 뒤 자동 환불 = 준 재화만큼 손해.
# 그래서 순서가 중요하고, 검증에 실패하면 **일부러 소비하지 않는다** — 다음 실행 때
# query_purchases가 그 구매를 다시 집어와 재검증한다.

signal purchase_succeeded(sku: String, purchase_token: String)
signal purchase_failed(sku: String, reason: String)

var _client: BillingClient = null
var _connected: bool = false

# 서버 검증을 기다리는 purchase_token들(선입선출). ShopClient.purchase_verified가
# 어느 구매의 결과인지 알려주지 않아서 여기서 순서로 짝을 맞춘다 — Play의 구매
# 흐름은 한 번에 하나씩만 뜨므로 순서가 엉킬 일이 없다.
var _pending_verification: Array[String] = []

# 구매 흐름을 마지막으로 띄운 sku. on_purchase_updated가 실패로 올 때 어느 상품이
# 실패했는지 알려주려고 들고 있는다(응답에 상품이 안 실려 오는 경우가 있다).
var _last_sku: String = ""

func _ready() -> void:
	if not OS.has_feature("android"):
		return
	_client = BillingClient.new()
	add_child(_client)
	_client.connected.connect(_on_connected)
	_client.disconnected.connect(_on_disconnected)
	_client.connect_error.connect(_on_connect_error)
	_client.on_purchase_updated.connect(_on_purchase_updated)
	_client.query_purchases_response.connect(_on_query_purchases_response)
	_client.consume_purchase_response.connect(_on_consume_response)
	# 서버 검증 결과를 받아 소비 여부를 정한다(위 주석의 순서).
	ShopClient.purchase_verified.connect(_on_server_verified)
	_client.start_connection()

func is_available() -> bool:
	return _client != null and _connected

func _on_connected() -> void:
	_connected = true
	# ⚠️ **끊긴 구매 복구.** 결제는 됐는데 검증/소비 전에 앱이 죽거나 네트워크가
	# 끊기면 그 구매는 어디에도 반영되지 않은 채 남는다. 그대로 두면 3일 뒤
	# 자동 환불되고 사용자는 "돈은 나갔는데 픽이 없다"를 겪는다. 연결될 때마다
	# 미처리 구매를 훑어서 다시 검증에 태운다.
	_client.query_purchases(BillingClient.ProductType.INAPP)

func _on_disconnected() -> void:
	_connected = false

func _on_connect_error(response_code: int, _debug_message: String) -> void:
	_connected = false
	if _last_sku != "":
		purchase_failed.emit(_last_sku, _billing_reason(response_code))

func purchase(sku: String) -> void:
	if not is_available():
		purchase_failed.emit(sku, "billing_unavailable")
		return
	_last_sku = sku
	# 구글의 사기 탐지에 쓰이는 값. 우리 uid를 그대로 넣는다(개인정보가 아니라
	# 난수/계정 id라 이 용도에 적합하다).
	_client.set_obfuscated_account_id(SettingsManager.uid)
	var result: Dictionary = _client.purchase(sku)
	var code := int(result.get("response_code", BillingClient.BillingResponseCode.ERROR))
	if code != BillingClient.BillingResponseCode.OK:
		# 구매 창을 띄우는 것부터 실패한 경우. 성공했으면 결과는 잠시 뒤
		# on_purchase_updated로 온다.
		purchase_failed.emit(sku, _billing_reason(code))

func _on_purchase_updated(response: Dictionary) -> void:
	var code := int(response.get("response_code", BillingClient.BillingResponseCode.ERROR))
	if code != BillingClient.BillingResponseCode.OK:
		purchase_failed.emit(_last_sku, _billing_reason(code))
		return
	var purchases: Array = response.get("purchases", [])
	for entry: Variant in purchases:
		if typeof(entry) == TYPE_DICTIONARY:
			_handle_purchase(entry, false)

func _on_query_purchases_response(response: Dictionary) -> void:
	if int(response.get("response_code", -1)) != BillingClient.BillingResponseCode.OK:
		return
	var purchases: Array = response.get("purchases", [])
	for entry: Variant in purchases:
		if typeof(entry) == TYPE_DICTIONARY:
			_handle_purchase(entry, true)

# is_recovery면 화면이 아니라 여기서 직접 서버 검증을 부른다. 복구는 앱 시작
# 직후에 일어나는데 그때 상점 화면은 떠 있지 않아서, purchase_succeeded를 emit해도
# 받을 사람이 없기 때문이다(shop.gd는 화면이 열려 있을 때만 연결한다).
func _handle_purchase(purchase_data: Dictionary, is_recovery: bool) -> void:
	# ⚠️ PENDING은 아직 결제가 끝나지 않은 상태다(편의점 현금결제 등). 여기서
	# 지급에 태우면 돈을 안 낸 구매로 재화가 나간다. PURCHASED만 처리한다.
	if int(purchase_data.get("purchase_state", 0)) != BillingClient.PurchaseState.PURCHASED:
		return

	var token := str(purchase_data.get("purchase_token", ""))
	if token == "" or _pending_verification.has(token):
		return

	var ids: PackedStringArray = purchase_data.get("product_ids", PackedStringArray())
	if ids.is_empty():
		return
	var sku := ids[0]

	_pending_verification.append(token)
	if is_recovery:
		ShopClient.verify_purchase(sku, token)
	else:
		purchase_succeeded.emit(sku, token)

func _on_server_verified(success: bool, _balance: int) -> void:
	if _pending_verification.is_empty():
		return
	var token: String = _pending_verification.pop_front()
	if not success:
		# 일부러 소비하지 않는다(맨 위 주석). 소비하면 서버엔 기록이 없는데 구매만
		# 사라져서 되돌릴 방법이 없다. 그대로 두면 다음 실행의 query_purchases가
		# 다시 집어온다.
		return
	_client.consume_purchase(token)

func _on_consume_response(response: Dictionary) -> void:
	if int(response.get("response_code", -1)) == BillingClient.BillingResponseCode.OK:
		return
	# 소비 실패는 사용자에게 알릴 게 없다 — 재화는 이미 서버에서 지급됐고, 구매는
	# 미소비로 남아 다음 실행 때 query_purchases가 다시 집어온다. 그때 서버는
	# 같은 purchase_token을 already_processed로 처리하므로 중복 지급도 없다.
	push_warning("consume_purchase failed: %s" % str(response.get("debug_message", "")))

# 화면에 그대로 보여주는 값이 아니라(shop.gd가 사람 말로 바꾼다) 로그·분기용 코드다.
func _billing_reason(code: int) -> String:
	match code:
		BillingClient.BillingResponseCode.USER_CANCELED:
			return "user_canceled"
		BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED:
			return "already_owned"
		BillingClient.BillingResponseCode.ITEM_UNAVAILABLE:
			return "item_unavailable"
		BillingClient.BillingResponseCode.SERVICE_UNAVAILABLE, \
		BillingClient.BillingResponseCode.NETWORK_ERROR, \
		BillingClient.BillingResponseCode.SERVICE_DISCONNECTED:
			return "network"
		BillingClient.BillingResponseCode.BILLING_UNAVAILABLE, \
		BillingClient.BillingResponseCode.FEATURE_NOT_SUPPORTED:
			return "billing_unavailable"
		_:
			return "purchase_failed"
