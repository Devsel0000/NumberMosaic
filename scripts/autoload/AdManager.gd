extends Node

# AdMob 광고 연동 (poingstudios/godot-admob-plugin v5.0.0, addons/admob).
#
# ⚠️ **광고 시청 보상(픽)은 이 매니저가 지급하지 않는다.** 클라이언트가 "광고를
# 봤다"고 보고하는 걸 믿으면 조작이 너무 쉬워서, 실제 지급은 AdMob이 서버로 직접
# 호출하는 SSV(서버 사이드 검증) 콜백에서만 이뤄진다(backend/shop/src/index.js의
# handleAdmobSsv). 이 매니저는 광고를 띄우고 "끝까지 봤다"는 신호만 올리며,
# 잔액은 잠시 뒤 ShopClient.fetch_balance()로 다시 조회해 반영한다.
# **on_user_earned_reward에서 픽을 직접 더하도록 고치지 말 것** — a3e1d45에서
# 막아둔 재화 조작 구멍이 그대로 다시 열린다.
#
# SSV가 어느 사용자에게 줄지 아는 방법은 custom_data 하나뿐이다. 광고를 띄우기
# 직전에 SettingsManager.uid를 거기 싣는다(아래 show_rewarded_ad). 계정에
# 연결됐으면 이 값이 계정 id, 아니면 기기 uid다 — 서버는 그걸 그대로 uid로 쓴다.

signal ad_watch_finished  # 광고를 끝까지 봤다(보상 지급 여부와는 별개 — SSV가 처리)
signal ad_watch_failed(reason: String)

# AdMob 콘솔의 광고 단위 ID(`ca-app-pub-…/…`, 슬래시가 들어간 쪽).
# 앱 ID(`~`가 들어간 쪽)는 여기가 아니라 프로젝트 설정 > Admob > Android에 넣는다.
#
# 비어 있으면 광고 기능 전체가 "이용 불가"로 동작한다 — 안 되는 걸 되는 척하지
# 않는다(CLAUDE.md). 빈 문자열로 load()를 부르면 매번 실패 콜백만 돈다.
const REWARDED_AD_UNIT_ID := "ca-app-pub-1484344204408921/3894520654"
const INTERSTITIAL_AD_UNIT_ID := "ca-app-pub-1484344204408921/4809913431"

# ⚠️ **개발 중에는 반드시 이 목록에 자기 기기를 넣어라.** 자기 앱의 실제 광고를
# 직접 보거나 누르면 AdMob 정책 위반(무효 트래픽)으로 **계정이 정지될 수 있다.**
# 테스트 기기로 등록하면 우리 광고 단위 그대로 테스트 광고가 나가므로, SSV 콜백은
# 여전히 우리 서버로 온다(구글이 공개한 테스트 *광고 단위*를 쓰면 그 단위는 구글
# 것이라 우리 콜백 URL이 등록돼 있지 않아 SSV가 오지 않는다 — 그래서 그쪽이 아니라
# 이 방식을 쓴다).
#
# 기기 ID는 앱을 한 번 실행하면 logcat에 찍힌다:
#   "Use RequestConfiguration.Builder().setTestDeviceIds(Arrays.asList("ABC..."))"
# 이 목록이 들어간 빌드를 그대로 출시해도 된다 — 등록된 기기에서만 테스트 광고가 나가고, 다른 사용자에겐
# 아무 영향이 없다. 개발 기기를 바꾸면 여기에 추가할 것.
const TEST_DEVICE_IDS: Array[String] = [
	"7654190DE23556E76AE141E19BC2BBCA",  # 소유자 Galaxy S25+ (SM-S936N), 2026-10-06 logcat에서
]

var _initialized: bool = false
var _rewarded_ad: RewardedAd = null
var _rewarded_loader := RewardedAdLoader.new()
var _rewarded_loading: bool = false

var _interstitial_ad: InterstitialAd = null
var _interstitial_loader := InterstitialAdLoader.new()
var _interstitial_loading: bool = false

func _ready() -> void:
	_load_ad_count()
	# 광고 제거 이용권 상태를 받아온다. ShopClient는 오토로드 순서상 이 매니저보다
	# 먼저 올라오므로(project.godot 참고) 여기서 바로 불러도 된다.
	ShopClient.entitlements_fetched.connect(_on_entitlements_fetched)
	ShopClient.fetch_entitlements(SettingsManager.uid)

	if not _is_configured():
		return

	var config := RequestConfiguration.new()
	config.test_device_ids = TEST_DEVICE_IDS
	# 광고 내용 등급 상한. 지정 안 하면(기본) 성인 대상(MA) 광고까지 나온다 — 2026-10-06 실기에서 실제로
	# 성인 광고가 떴다. 전 연령 퍼즐이라 PG(보호자 지도 수준)로 막는다. G로 더 낮추면 광고 채움률·수익이
	# 떨어진다. AdMob 콘솔의 "차단 관리 → 광고 콘텐츠 등급"에도 같은 값을 걸어두면 이중으로 막힌다.
	# **지우지 말 것.**
	config.max_ad_content_rating = RequestConfiguration.MAX_AD_CONTENT_RATING_PG
	MobileAds.set_request_configuration(config)

	var listener := OnInitializationCompleteListener.new()
	listener.on_initialization_complete = func(_status: InitializationStatus) -> void:
		_initialized = true
		# 미리 받아둔다. 사용자가 버튼을 누른 뒤에 로드하면 몇 초를 기다려야 한다.
		_load_rewarded()
		_load_interstitial()
	MobileAds.initialize(listener)

# 광고 단위 ID가 안 들어갔거나 안드로이드가 아니면 아예 시도하지 않는다.
func _is_configured() -> bool:
	if not OS.has_feature("android"):
		return false
	return REWARDED_AD_UNIT_ID != "" or INTERSTITIAL_AD_UNIT_ID != ""

func is_available() -> bool:
	return _initialized

# ---------- 보상형 광고 ----------

func _load_rewarded() -> void:
	if REWARDED_AD_UNIT_ID == "" or _rewarded_loading or _rewarded_ad != null:
		return
	_rewarded_loading = true

	var callback := RewardedAdLoadCallback.new()
	callback.on_ad_loaded = func(ad: RewardedAd) -> void:
		_rewarded_loading = false
		_rewarded_ad = ad
		var content := FullScreenContentCallback.new()
		# ⚠️ destroy()를 빼먹으면 네이티브 쪽 메모리가 그대로 샌다(플러그인 문서가
		# 명시적으로 요구하는 부분). 닫힘/실패 양쪽 모두에서 정리하고 다음 광고를
		# 미리 받아둔다.
		content.on_ad_dismissed_full_screen_content = func() -> void:
			_destroy_rewarded()
			_load_rewarded()
		content.on_ad_failed_to_show_full_screen_content = func(error: AdError) -> void:
			_destroy_rewarded()
			_load_rewarded()
			ad_watch_failed.emit("show_failed:%s" % error.message)
		ad.full_screen_content_callback = content
	callback.on_ad_failed_to_load = func(_error: LoadAdError) -> void:
		_rewarded_loading = false
		_rewarded_ad = null

	_rewarded_loader.load(REWARDED_AD_UNIT_ID, AdRequest.new(), callback)

func _destroy_rewarded() -> void:
	if _rewarded_ad != null:
		_rewarded_ad.destroy()
		_rewarded_ad = null

func show_rewarded_ad() -> void:
	if not is_available() or REWARDED_AD_UNIT_ID == "":
		ad_watch_failed.emit("ads_unavailable")
		return
	if _rewarded_ad == null:
		# 아직 안 받아졌거나 로드에 실패했다. 다시 받아두고 이번 요청은 실패로 끝낸다 —
		# 여기서 기다리게 하면 사용자는 버튼이 먹통이 된 걸로 본다.
		_load_rewarded()
		ad_watch_failed.emit("not_ready")
		return

	# ⚠️ **이 두 줄이 보상 지급의 전부다.** custom_data에 실린 uid를 서버가 그대로
	# 지급 대상으로 쓴다(handleAdmobSsv). 빠뜨리면 광고는 정상으로 보이는데 픽만
	# 안 들어오고, 서버 로그에는 "missing_custom_data"만 남는다.
	var ssv := ServerSideVerificationOptions.new()
	ssv.custom_data = SettingsManager.uid
	_rewarded_ad.set_server_side_verification_options(ssv)

	var reward_listener := OnUserEarnedRewardListener.new()
	reward_listener.on_user_earned_reward = func(_rewarded_item: RewardedItem) -> void:
		# 여기서 픽을 더하지 않는다(맨 위 주석 참고). "끝까지 봤다"만 알리고,
		# 실제 잔액은 shop.gd가 잠시 뒤 서버에 다시 물어서 반영한다.
		ad_watch_finished.emit()
	_rewarded_ad.show(reward_listener)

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

func _load_interstitial() -> void:
	if INTERSTITIAL_AD_UNIT_ID == "" or _interstitial_loading or _interstitial_ad != null:
		return
	_interstitial_loading = true

	var callback := InterstitialAdLoadCallback.new()
	callback.on_ad_loaded = func(ad: InterstitialAd) -> void:
		_interstitial_loading = false
		_interstitial_ad = ad
		var content := FullScreenContentCallback.new()
		content.on_ad_dismissed_full_screen_content = func() -> void:
			_destroy_interstitial()
			_load_interstitial()
		content.on_ad_failed_to_show_full_screen_content = func(_error: AdError) -> void:
			_destroy_interstitial()
			_load_interstitial()
		ad.full_screen_content_callback = content
	callback.on_ad_failed_to_load = func(_error: LoadAdError) -> void:
		_interstitial_loading = false
		_interstitial_ad = null

	_interstitial_loader.load(INTERSTITIAL_AD_UNIT_ID, AdRequest.new(), callback)

func _destroy_interstitial() -> void:
	if _interstitial_ad != null:
		_interstitial_ad.destroy()
		_interstitial_ad = null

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
		return  # 조용히 아무 일도 안 함(보상형 광고와 달리 실패를 알릴 대상 UI가 없음).
	if _interstitial_ad == null:
		# 아직 안 받아졌으면 이번엔 그냥 넘긴다. 페이싱 카운트는 이미 차감됐으니
		# 다음 30에서 다시 기회가 온다 — 여기서 사용자를 기다리게 할 이유가 없다.
		_load_interstitial()
		return
	_interstitial_ad.show()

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
