extends Node

# Google Play Billing 연동 준비 단계.
#
# 아직 실제 Play Billing 플러그인(예: godot-google-play-billing)이 프로젝트에
# 설치되지 않았고 Play Console에 인앱 상품도 등록되지 않았다 — 그래서 지금은
# 항상 "이용 불가" 상태로만 동작한다(shop.gd의 예전 "준비 중" 토스트와 결과는
# 같지만, 실제 연동 시 shop.gd를 안 건드리고 여기만 채우면 되도록 구조를
# 미리 분리해둔 것).
#
# 실제 연동 시 할 일 (backend/shop/README.md 참고):
#   1. Godot Android Export에 Play Billing 플러그인 설치 + "Use Gradle Build" 활성화
#   2. Play Console에 SHOP_SKUS(shop.gd)와 같은 ID로 관리형 상품/구독 등록
#   3. _ready()에서 Engine.has_singleton(NATIVE_SINGLETON_NAME) 분기 아래에 실제
#      플러그인 시그널(purchases_updated 등) 연결 + purchase()를 실제 API 호출로 교체,
#      성공 시 실제 purchase_token으로 purchase_succeeded를 emit하게 바꾼다.
#   4. shop.gd는 이미 purchase_succeeded를 받으면 ShopClient.verify_purchase(sku,
#      purchase_token)로 넘기도록 배선돼 있다 — 서버가 Google Play Developer API로
#      검증한 뒤에만 젬을 지급한다(클라이언트만 믿고 바로 지급하면 위·변조된
#      영수증으로 무한 재화를 만들 수 있어서 반드시 서버 검증을 거쳐야 함).

signal purchase_succeeded(sku: String, purchase_token: String)
signal purchase_failed(sku: String, reason: String)

const NATIVE_SINGLETON_NAME := "GodotGooglePlayBilling"

var _native: Object = null

func _ready() -> void:
	if Engine.has_singleton(NATIVE_SINGLETON_NAME):
		_native = Engine.get_singleton(NATIVE_SINGLETON_NAME)
		# TODO: 플러그인 설치 후 이 아래에 실제 초기화/시그널 연결을 채운다.

func is_available() -> bool:
	return _native != null

func purchase(sku: String) -> void:
	if not is_available():
		purchase_failed.emit(sku, "billing_unavailable")
		return
	# TODO: 플러그인 설치 후 _native의 실제 구매 API 호출로 교체.
	purchase_failed.emit(sku, "billing_unavailable")
