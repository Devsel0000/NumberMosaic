extends Node

# 하루 한 번 "오늘의 데일리 퍼즐이 열렸어요" 알림. 서버·푸시 없이 기기 안에서 예약하는
# 로컬 알림이다.
#
# 플러그인: addons/NotificationSchedulerPlugin — godot-sdk-integrations/godot-notification-scheduler
# v6.0(MIT, Godot 4.7에서 테스트됨). 이 플러그인의 스크립트가 addons/GMPShared의 GmpLogger를
# 쓰므로 두 폴더를 같이 둔다(GMP 메뉴 에디터 플러그인은 켜지 않는다).
#
# 켜기(set_enabled(true)): 안드로이드 13+ 알림 권한이 없으면 먼저 묻고, 허락되면 다음 오전
# 9시(기기 시간)부터 24시간마다 반복 알림을 예약한다. 끄면 예약을 지운다. 앱을 켤 때마다
# 켜져 있으면 다시 예약한다(같은 id라 겹치지 않는다).
#
# 오전 9시인 이유: 데일리 판은 UTC 자정에 바뀌고 그게 한국 시각 오전 9시다(한국 먼저 출시).
# 기기 시간대 기준으로 계산하므로 다른 나라에서는 "현지 오전 9시"가 되어 판이 바뀌는 시각과
# 어긋난다 — 글로벌 출시 때 다시 볼 것.
#
# 정확한 시각 알람 권한(SCHEDULE_EXACT_ALARM)은 요청하지 않는다. 없으면 플러그인이 비정확
# 예약으로 대신해서 몇 분 늦을 수 있지만, 이 권한은 사용자에게 설정 화면으로 보내 켜게 해야
# 해서 퍼즐 알림 하나로 요구하기엔 과하다.

signal permission_denied

const CHANNEL_ID := "daily_puzzle"
const NOTIFICATION_ID := 1001
const NOTIFY_HOUR := 9
const DAY_SECONDS := 86400

var _scheduler: NotificationScheduler = null
var _initialized := false
# 초기화가 끝나기 전에 켜기/끄기를 부르면 여기 담아뒀다가 초기화 직후 반영한다.
var _pending_enabled: Variant = null

# 알림을 실제로 보낼 수 있는 환경인지(안드로이드 + 플러그인 포함 빌드). 데스크톱이나
# 플러그인 없이 뽑은 빌드에서는 false — 설정 화면이 "보낼 수 없어요"로 표시한다.
func is_available() -> bool:
	return OS.has_feature("android") and Engine.has_singleton(NotificationScheduler.PLUGIN_SINGLETON_NAME)

func _ready() -> void:
	if not is_available():
		return
	_scheduler = NotificationScheduler.new()
	add_child(_scheduler)
	_scheduler.initialization_completed.connect(_on_initialized)
	_scheduler.post_notifications_permission_granted.connect(_on_permission_granted)
	_scheduler.post_notifications_permission_denied.connect(_on_permission_denied)
	_scheduler.initialize()

func _on_initialized() -> void:
	_initialized = true
	var channel := NotificationChannel.new()
	channel.set_id(CHANNEL_ID)
	channel.set_name("데일리 퍼즐")
	channel.set_description("매일 새 데일리 퍼즐이 열리면 알려드려요.")
	channel.set_importance(NotificationChannel.Importance.DEFAULT)
	_scheduler.create_notification_channel(channel)
	var enabled: bool = SettingsManager.notifications_enabled if _pending_enabled == null else bool(_pending_enabled)
	_pending_enabled = null
	set_enabled(enabled)

func set_enabled(enabled: bool) -> void:
	if not is_available():
		return
	if not _initialized:
		_pending_enabled = enabled
		return
	if not enabled:
		_scheduler.cancel(NOTIFICATION_ID)
		return
	if _scheduler.has_post_notifications_permission():
		_schedule_daily()
	else:
		# 결과는 권한 시그널로 온다.
		_scheduler.request_post_notifications_permission()

func _on_permission_granted(_permission_name: String) -> void:
	if SettingsManager.notifications_enabled:
		_schedule_daily()

# 거절하면 켜진 척하지 않는다 — 설정값을 끄고 화면에 알린다.
func _on_permission_denied(_permission_name: String) -> void:
	SettingsManager.notifications_enabled = false
	SettingsManager.save_settings()
	permission_denied.emit()

func _schedule_daily() -> void:
	_scheduler.cancel(NOTIFICATION_ID)
	var data := NotificationData.new()
	data.set_id(NOTIFICATION_ID)
	data.set_channel_id(CHANNEL_ID)
	data.set_title("데일리모자이크")
	data.set_content("오늘의 데일리 퍼즐이 열렸어요.")
	data.set_delay(seconds_until_next_notify())
	data.set_interval(DAY_SECONDS)
	# 알림을 누르면 앱이 열리게 한다.
	data.set_restart_app_option()
	_scheduler.schedule(data)

# 지금부터 다음 NOTIFY_HOUR시 정각(기기 시간)까지 남은 초. 두 시각을 같은 방식(로컬 날짜
# 사전 → unix)으로 바꿔 빼므로 시간대 오프셋은 상쇄된다.
static func seconds_until_next_notify() -> int:
	var now := Time.get_datetime_dict_from_system()
	var now_unix := Time.get_unix_time_from_datetime_dict(now)
	var target := now.duplicate()
	target["hour"] = NOTIFY_HOUR
	target["minute"] = 0
	target["second"] = 0
	var target_unix := Time.get_unix_time_from_datetime_dict(target)
	if target_unix <= now_unix:
		target_unix += DAY_SECONDS
	return int(target_unix - now_unix)
