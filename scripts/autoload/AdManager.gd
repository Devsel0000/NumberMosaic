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
# 여러 행동이 이 카운트를 쌓고(난이도별 플레이, 상점 광고시청으로 픽 획득 클릭
# 등), 30 이상이 되면 전면광고를 한 번 띄운 뒤 30을 뺀다. 전면광고가 너무 자주
# 뜨지 않게 하는 순수 페이싱 장치라, 서버 검증 없이 로컬(user://ad_pacing.cfg)
# 에만 둬도 된다 — 조작해봤자 자기 자신이 광고를 더/덜 보는 정도라 픽처럼
# 실제 재화가 걸린 문제가 아니다.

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
	if not is_available():
		return  # 스텁 상태에선 조용히 아무 일도 안 함(보상형 광고와 달리 실패를 알릴 대상 UI가 없음).
	# TODO: 플러그인 설치 후 실제 전면광고 표시 API 호출로 교체.

func _save_ad_count() -> void:
	var config := ConfigFile.new()
	config.set_value("ads", "ad_count", _ad_count)
	config.save(AD_PACING_PATH)

func _load_ad_count() -> void:
	var config := ConfigFile.new()
	if config.load(AD_PACING_PATH) != OK:
		return
	_ad_count = config.get_value("ads", "ad_count", 0)
