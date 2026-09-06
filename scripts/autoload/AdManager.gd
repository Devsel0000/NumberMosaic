extends Node

# AdMob 보상형 광고 연동 준비 단계. IAPManager.gd와 같은 태도 — 아직 실제 AdMob
# Godot 플러그인이 설치되지 않았고 AdMob 계정/광고 단위도 없어서 항상 "이용
# 불가" 상태로만 동작한다.
#
# 중요: 광고 시청 보상(젬)은 이 매니저가 직접 지급하지 않는다. 클라이언트가
# "광고를 봤다"고 보고하는 걸 그대로 믿으면 조작이 너무 쉬워서, 실제 지급은
# AdMob이 서버로 직접 호출하는 SSV(서버 사이드 검증) 콜백에서만 이뤄진다
# (backend/shop/src/index.js의 handleAdmobSsv 참고). 이 매니저의 역할은 광고를
# 띄우는 것뿐이고, 보상은 잠시 뒤 ShopClient.fetch_balance()로 다시 잔액을
# 조회해서 반영된 걸 확인하는 방식이다.
#
# 실제 연동 시 할 일:
#   1. Godot Android Export에 AdMob 플러그인 설치(예: godot-admob-plugin) +
#      "Use Gradle Build" 활성화
#   2. AdMob 콘솔에서 앱/보상형 광고 단위 생성, SSV 콜백 URL을
#      https://mosaic-shop.<서브도메인>.workers.dev/admob-ssv 로 등록,
#      custom_data 파라미터에 SettingsManager.uid를 실어 보내도록 설정
#   3. _ready()에서 Engine.has_singleton(NATIVE_SINGLETON_NAME) 분기 아래에 실제
#      플러그인 초기화 + 광고 로드/표시 API로 show_rewarded_ad()를 교체

signal ad_watch_finished  # 광고를 끝까지 봤다(보상 지급 여부와는 별개 — SSV가 처리)
signal ad_watch_failed(reason: String)

const NATIVE_SINGLETON_NAME := "AdMob"

var _native: Object = null

func _ready() -> void:
	_load_ad_count()
	# 광고 제거 이용권 상태를 받아온다. ShopClient는 오토로드 순서상 이 매니저보다
	# 먼저 올라오므로(project.godot 참고) 여기서 바로 불러도 된다.
	ShopClient.entitlements_fetched.connect(_on_entitlements_fetched)
	ShopClient.fetch_entitlements(SettingsManager.uid)
	if Engine.has_singleton(NATIVE_SINGLETON_NAME):
		_native = Engine.get_singleton(NATIVE_SINGLETON_NAME)
		# TODO: 플러그인 설치 후 이 아래에 실제 초기화/시그널 연결을 채운다.

func is_available() -> bool:
	return _native != null

func show_rewarded_ad() -> void:
	if not is_available():
		ad_watch_failed.emit("ads_unavailable")
		return
	# TODO: 플러그인 설치 후 _native의 실제 광고 로드/표시 API 호출로 교체.
	ad_watch_failed.emit("ads_unavailable")

# ---------- 전면광고 페이싱 (pricing.xlsx의 "adcount") ----------
#
# "게임을 플레이했다"는 행동이 이 카운트를 쌓고(난이도별 플레이), 30 이상이
# 되면 전면광고를 한 번 띄운 뒤 30을 뺀다. 전면광고가 너무 자주 뜨지 않게 하는
# 순수 페이싱 장치라, 서버 검증 없이 로컬(user://ad_pacing.cfg)에만 둬도 된다 —
# 조작해봤자 자기 자신이 광고를 더/덜 보는 정도라 픽처럼 실제 재화가 걸린
# 문제가 아니다.
#
# **보상형 광고 버튼(상점의 "광고 보고 픽 받기", 게임오버의 "광고 보고 이어하기")
# 에서는 이 카운트를 쌓지 말 것.** pricing.xlsx는 그 두 행동에도 30을 적립하라고
# 적어놨지만, 적립량(30)이 임계값(30)과 같아서 누를 때마다 반드시 전면광고가
# 먼저 뜨고 곧이어 보상형 광고가 뜬다 — 광고 두 개가 연속으로 나오는 셈이라
# 사용자 경험도 나쁘고 AdMob이 권장하지 않는 형태다. 지금은 두 호출부 모두
# show_rewarded_ad()만 부른다.

const AD_COUNT_THRESHOLD := 30
const AD_PACING_PATH := "user://ad_pacing.cfg"

# SettingsManager.Difficulty별 플레이 시 적립량(pricing.xlsx 기준). CUSTOM은
# 정의돼 있지 않아 적립 없음(0).
const DIFFICULTY_AD_COUNT := {
	SettingsManager.Difficulty.EASY: 6,
	SettingsManager.Difficulty.NORMAL: 10,
	SettingsManager.Difficulty.HARD: 15,
}

var _ad_count: int = 0
# 광고 제거 만료 시각(unix seconds). 0이면 이용권 없음.
#
# 서버가 유일한 기준이지만 값은 로컬에도 캐시한다(ad_pacing.cfg) — 오프라인이라
# 조회가 실패했다고 해서 이미 돈을 낸 사용자에게 광고를 보여줄 순 없기 때문이다.
# 로컬 값을 조작해봐야 자기가 볼 광고를 줄이는 정도라 픽처럼 재화가 걸린 문제도
# 아니다(같은 파일에 있는 adcount와 같은 판단).
var _ad_removed_until: int = 0

func add_ad_count(amount: int) -> void:
	if amount <= 0:
		return
	_ad_count += amount
	if _ad_count >= AD_COUNT_THRESHOLD:
		_ad_count -= AD_COUNT_THRESHOLD
		show_interstitial_ad()
	_save_ad_count()

func add_ad_count_for_difficulty(difficulty: SettingsManager.Difficulty) -> void:
	add_ad_count(DIFFICULTY_AD_COUNT.get(difficulty, 0))

func show_interstitial_ad() -> void:
	# 광고 제거 이용권이 살아 있으면 전면광고를 띄우지 않는다. 이 확인이 없으면
	# 3,000원을 내고 산 사용자에게 그대로 광고가 나간다 — 상품이 아예 동작하지
	# 않는 셈이라, 광고 플러그인을 붙이는 순간 가장 먼저 터질 문제였다.
	#
	# 보상형 광고(show_rewarded_ad)는 막지 않는다. 상품 설명이 "전면광고가 뜨지
	# 않아요"이고, 보상형은 사용자가 픽을 받으려고 **스스로 고르는** 것이라
	# 제거 대상이 아니다.
	if is_ad_removed():
		return
	if not is_available():
		return  # 스텁 상태에선 조용히 아무 일도 안 함(보상형 광고와 달리 실패를 알릴 대상 UI가 없음).
	# TODO: 플러그인 설치 후 실제 전면광고 표시 API 호출로 교체.

# 광고 제거가 지금 유효한지. 서버가 준 만료 시각(unix seconds)과 현재 시각을 비교한다.
func is_ad_removed() -> bool:
	return _ad_removed_until > int(Time.get_unix_time_from_system())

# 서버(ShopClient)가 준 만료 시각을 받아 캐시한다. 상점 화면도 같은 시그널을
# 쓰므로, 거기서 조회할 때마다 여기 값도 같이 최신화된다.
func _on_entitlements_fetched(result: Dictionary) -> void:
	var until: Variant = result.get("ad_removed_until")
	_ad_removed_until = int(until) if until != null else 0
	_save_ad_count()

func _save_ad_count() -> void:
	var config := ConfigFile.new()
	config.set_value("ads", "ad_count", _ad_count)
	config.set_value("ads", "ad_removed_until", _ad_removed_until)
	config.save(AD_PACING_PATH)

func _load_ad_count() -> void:
	var config := ConfigFile.new()
	if config.load(AD_PACING_PATH) != OK:
		return
	_ad_count = config.get_value("ads", "ad_count", 0)
	_ad_removed_until = int(config.get_value("ads", "ad_removed_until", 0))
