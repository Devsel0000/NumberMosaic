extends Node

const SETTINGS_PATH := "user://settings.cfg"
const MIN_GRID_SIZE := 5
const MAX_GRID_SIZE := 20

enum Difficulty { EASY, NORMAL, HARD, CUSTOM }

# 난이도 표시 이름. 예전엔 game.gd/game_over.gd/puzzle_complete.gd/leaderboard.gd가
# 각자 똑같은 딕셔너리를 들고 있었는데(4벌 중복), 난이도 enum을 소유한 여기 하나만
# 두는 게 맞다 — 이름을 바꿀 때 한 곳만 고치면 된다. main.gd는 설명 문구까지
# 필요해서 DIFFICULTY_INFO를 따로 두되 이름은 이 표를 참조한다.
const DIFFICULTY_LABELS := {
	Difficulty.EASY: "쉬움",
	Difficulty.NORMAL: "보통",
	Difficulty.HARD: "어려움",
	Difficulty.CUSTOM: "커스텀",
}

static func difficulty_label(difficulty: Difficulty) -> String:
	return DIFFICULTY_LABELS.get(difficulty, "?")

# CUSTOM은 없음 — grid_size/clue_reveal_ratio를 사용자가 직접 조절한다.
const PRESETS := {
	Difficulty.EASY: {"grid_size": 8, "clue_reveal_ratio": 0.85},
	Difficulty.NORMAL: {"grid_size": 12, "clue_reveal_ratio": 0.55},
	Difficulty.HARD: {"grid_size": 16, "clue_reveal_ratio": 0.25},
}

var difficulty: Difficulty = Difficulty.NORMAL
var grid_size: int = 12
# 생성된 클루 중 최소 이 비율만큼은 화면에 남긴다 (낮을수록 클루를 많이 숨겨 어려워짐).
# PuzzleGenerator.generate()가 소비한다(목표 공개 개수 = 전체 단서 × 이 비율).
var clue_reveal_ratio: float = 0.55
var challenge_mode_default: bool = false
var tutorial_completed: bool = false

# 꾸미기: CustomizePresets의 id들. game.gd가 이 id로 실제 색을 찾아서 적용한다.
# (앱 전체 라이트/다크 테마는 폐지됨 — Palette.gd 주석 참고. "어둡게"는 이제
# board_background_id를 "midnight"으로 고르는 것으로 대체.)
var board_background_id: String = "ivory"
var fill_color_id: String = "basic_black"
var empty_color_id: String = "basic_white"
# 기본(미확정) 칸의 클루 숫자 색. "auto"면 board_background_id 프리셋이 이미
# 갖고 있는 짝지어진 글자색을 그대로 쓴다.
var font_color_id: String = "auto"
var font_id: String = "default"
var bgm_id: String = "none"

# ---------- 소리 / 촉각 / 알림 ----------
#
# 볼륨은 0.0~1.0 선형값으로 저장하고, 재생 직전에 linear_to_db()로 바꾼다
# (MusicManager/SfxManager 참고). 0이면 음소거.
var bgm_volume: float = 0.7
var sfx_volume: float = 0.8
# 실수했을 때 등 짧은 진동. 기기에 진동 모터가 없으면 켜져 있어도 아무 일 없다.
var vibration_enabled: bool = true
# 데일리 퍼즐 알림 수신 동의. NotificationManager가 이 값을 보고 매일 알림을 예약하거나
# 지운다(2026-09-14 알림 플러그인 연결 전까지는 저장만 했다). 권한을 거절하면
# NotificationManager가 false로 되돌린다.
var notifications_enabled: bool = false

# 저장된 스킨 프리셋 목록. 각 항목은
# {"name": String, "board_background_id"/"fill_color_id"/"empty_color_id": String}.
var saved_skins: Array = []

# 프로필: 리더보드에 표시될 닉네임 + 아바타 색 + 기기별 고유 UID. UID는 처음
# 실행할 때 한 번 생성해서 저장해두고 계속 재사용한다(로그인 시스템이 없는
# 지금은 이게 사실상 유일한 "내 계정" 식별자).
var nickname: String = "플레이어"
var avatar_color_id: String = "sand"
# CustomizePresets.AVATAR_ICONS의 id. "none"(기본)이면 아바타에 닉네임 첫
# 글자를 보여주고, 그 외를 픽으로 사서 고르면 그 글자 대신 이모지가 표시된다.
var avatar_icon_id: String = "none"

# ---------- 신원: 기기 uid vs 계정 id ----------
#
# docs/account-plan.md 4·5절. 예전엔 uid 하나뿐이었고 그게 기기 로컬 값이라,
# 재설치하면 서버 데이터(픽·구매 기록)는 남은 채 접근할 열쇠만 사라졌다.
#
# 이제 둘로 나눈다:
#   device_uid — 이 기기에서 만든 128비트 난수. 로그인 안 한 사용자의 신원이고,
#                로그인해도 **지우지 않는다**(로그아웃하면 이 값으로 돌아온다).
#   account_id — Google Play Games 계정에 연결됐을 때 서버가 검증해서 돌려준 값
#                ("g:" + player ID). 연결 전에는 빈 문자열.
#
# ⚠️ account_id는 **서버가 돌려준 값만** 넣는다. 클라이언트가 PGS에서 직접 읽은
# player ID를 여기 넣으면 안 된다 — 서버는 그런 값을 믿지 않고, 믿게 만들면
# 남의 계정 픽을 쓸 수 있는 구멍이 된다(backend 4-1절).
var device_uid: String = ""
var account_id: String = ""

# 계정 충돌 화면에서 "이 기기 기록으로 계속"을 골랐는지. true면 앱을 켤 때 자동
# 로그인이 연결을 다시 시도하지 않는다 — 켤 때마다 같은 질문을 하지 않기 위함이다
# (설계 4-3절: "선택은 기록해두고 매번 다시 묻지 않되, 설정에서 언제든 바꿀 수 있게").
# 설정 화면에서 "연결"을 직접 누르면 풀린다(AccountManager.sign_in).
var account_link_declined: bool = false

# 서버 요청 인증 키(backend 두 워커의 isAuthorized). 예전엔 uid 하나만 알면 누구든 남의
# 픽을 쓸 수 있어서 붙였다(CHANGELOG 2026-09-14). 기기 키는 처음 서버를 부를 때 상점
# 워커 /register로 한 번 받고(ShopClient.ensure_device_auth), 계정 키는 계정 연결에
# 성공했을 때 서버가 준다(AccountManager).
#
# ⚠️ uid와 짝이 맞아야 한다 — 계정 id로 갈아타면 계정 키를 써야 한다(auth_token 참고).
# ⚠️ 기기 키는 uid당 한 번만 발급된다. 지우면 이 기기 uid로는 다시 받을 수 없으니
# 저장 파일에서 빼지 말 것.
var device_auth_token: String = ""
var account_auth_token: String = ""

# 서버에 실제로 붙여 보내는 키. uid와 같은 규칙(계정이 있으면 계정 것).
var auth_token: String:
	get:
		return account_auth_token if account_id != "" else device_auth_token

# 서버에 실제로 보내는 식별자. 연결됐으면 계정 것, 아니면 기기 것.
#
# 이걸 계산 속성으로 둔 덕분에 서버를 부르는 20여 군데(ShopClient/
# LeaderboardClient/AdManager/customize.gd)를 **한 줄도 고치지 않았다** —
# 설계 5절의 "서버 코드는 바뀔 게 없다"를 클라이언트 쪽에도 그대로 적용한 것이다.
# 읽기 전용이다(setter 없음). 값을 바꾸려면 device_uid/account_id를 건드려야 한다.
var uid: String:
	get:
		return account_id if account_id != "" else device_uid

func _ready() -> void:
	set_process(false)
	load_settings()
	if device_uid == "":
		device_uid = _generate_uid()
		save_settings()
	apply_font()

# 기기 고유 ID. 예전엔 "%04d-%04d"(10^8 가지)라 생일 문제로 10만 명이면 39%
# 확률로 누군가 겹쳤다 — uid가 겹치면 리더보드 기록도 픽 잔액도 공유돼버린다.
# 이제 128비트 난수를 쓴다(현실적으로 절대 안 겹침).
#
# 이미 발급받은 uid는 그대로 둔다 — 서버의 잔액/기록이 uid에 묶여 있어서
# 바꾸면 기존 사용자의 데이터가 통째로 끊긴다. 새로 설치하는 기기부터 새 형식.
func _generate_uid() -> String:
	var crypto := Crypto.new()
	return crypto.generate_random_bytes(16).hex_encode()

# ---------- 저장 디바운스 ----------
#
# 슬라이더(격자 크기/단서 비율)는 드래그하는 동안 value_changed가 초당 수십 번
# 날아오는데, 예전엔 그때마다 ConfigFile을 디스크에 썼다. 모바일에서 불필요한
# I/O가 심해서, 마지막 변경 후 잠깐 잠잠해지면 한 번만 저장하도록 모았다.
const SAVE_DEBOUNCE_SECONDS := 0.4

var _save_pending: bool = false
var _save_countdown: float = 0.0

# 곧 저장해달라는 요청. 연달아 불러도 마지막 것 기준으로 한 번만 저장된다.
func request_save() -> void:
	_save_pending = true
	_save_countdown = SAVE_DEBOUNCE_SECONDS
	set_process(true)

# 밀린 저장이 있으면 지금 즉시 쓴다. 화면을 벗어나거나 앱이 내려갈 때 호출해서
# 마지막 조작이 유실되지 않게 한다.
func flush_pending_save() -> void:
	if _save_pending:
		_save_pending = false
		set_process(false)
		save_settings()

func _process(delta: float) -> void:
	if not _save_pending:
		set_process(false)
		return
	_save_countdown -= delta
	if _save_countdown <= 0.0:
		flush_pending_save()

# 앱이 백그라운드로 내려가거나 종료될 때는 디바운스를 기다리지 않는다 —
# 모바일은 백그라운드에서 그대로 죽을 수 있어서 여기서 안 쓰면 유실된다.
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_EXIT_TREE:
			flush_pending_save()

# 프리셋(쉬움/보통/어려움)을 선택하면 grid_size/clue_reveal_ratio를 그 값으로 맞춘다.
# CUSTOM은 현재 grid_size/clue_reveal_ratio를 그대로 유지(사용자가 직접 조절).
func apply_difficulty(new_difficulty: Difficulty) -> void:
	difficulty = new_difficulty
	if PRESETS.has(new_difficulty):
		grid_size = PRESETS[new_difficulty]["grid_size"]
		clue_reveal_ratio = PRESETS[new_difficulty]["clue_reveal_ratio"]

# 현재 배경/채우기/비우기 조합을 이름 붙여서 저장한다. 이미 같은 이름이 있으면
# 덮어쓴다.
func save_current_skin(skin_name: String) -> void:
	var entry := {
		"name": skin_name,
		"board_background_id": board_background_id,
		"fill_color_id": fill_color_id,
		"empty_color_id": empty_color_id,
		"font_color_id": font_color_id,
	}
	for i in saved_skins.size():
		if saved_skins[i]["name"] == skin_name:
			saved_skins[i] = entry
			save_settings()
			return
	saved_skins.append(entry)
	save_settings()

func apply_saved_skin(index: int) -> void:
	if index < 0 or index >= saved_skins.size():
		return
	var entry: Dictionary = saved_skins[index]
	board_background_id = entry["board_background_id"]
	fill_color_id = entry["fill_color_id"]
	empty_color_id = entry["empty_color_id"]
	font_color_id = entry.get("font_color_id", "auto")
	save_settings()

func delete_saved_skin(index: int) -> void:
	if index < 0 or index >= saved_skins.size():
		return
	saved_skins.remove_at(index)
	save_settings()

# 앱 전체 기본 폰트를 바꾼다. res://assets/fonts/<file>이 실제로 있을 때만
# 적용되고, 없으면 조용히 기본 폰트로 남는다(에셋이 아직 없어도 죽은 버튼처럼
# 보이지 않게 화면에는 옵션을 그대로 보여줌).
func apply_font() -> void:
	var preset := CustomizePresets.find(CustomizePresets.FONTS, font_id)
	var file: String = preset["file"]
	# 파일이 없거나("기본" 프리셋) 로드에 실패하면 항상 엔진 기본 폰트로 되돌린다.
	# 예전엔 파일이 없을 때 그냥 return해서, 세리프 → (파일 없는) 필기체로 바꾸면
	# 세리프가 그대로 남아 "고른 것과 다른 폰트"가 계속 적용돼 있었다.
	if file == "":
		get_tree().root.theme = null
		return
	var path := "res://assets/fonts/%s" % file
	if not ResourceLoader.exists(path):
		get_tree().root.theme = null
		return
	var font: Font = load(path)
	if font == null:
		get_tree().root.theme = null
		return
	var theme := Theme.new()
	theme.default_font = font
	get_tree().root.theme = theme

func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("difficulty", "difficulty", difficulty)
	config.set_value("difficulty", "grid_size", grid_size)
	config.set_value("difficulty", "clue_reveal_ratio", clue_reveal_ratio)
	config.set_value("mode", "challenge_mode_default", challenge_mode_default)
	config.set_value("progress", "tutorial_completed", tutorial_completed)
	config.set_value("customize", "board_background_id", board_background_id)
	config.set_value("customize", "fill_color_id", fill_color_id)
	config.set_value("customize", "empty_color_id", empty_color_id)
	config.set_value("customize", "font_color_id", font_color_id)
	config.set_value("customize", "font_id", font_id)
	config.set_value("customize", "bgm_id", bgm_id)
	config.set_value("audio", "bgm_volume", bgm_volume)
	config.set_value("audio", "sfx_volume", sfx_volume)
	config.set_value("audio", "vibration_enabled", vibration_enabled)
	config.set_value("audio", "notifications_enabled", notifications_enabled)
	config.set_value("customize", "saved_skins", saved_skins)
	config.set_value("profile", "nickname", nickname)
	config.set_value("profile", "avatar_color_id", avatar_color_id)
	config.set_value("profile", "avatar_icon_id", avatar_icon_id)
	config.set_value("profile", "device_uid", device_uid)
	config.set_value("profile", "account_id", account_id)
	config.set_value("profile", "account_link_declined", account_link_declined)
	config.set_value("auth", "device_auth_token", device_auth_token)
	config.set_value("auth", "account_auth_token", account_auth_token)
	# 옛 키를 계속 같이 쓴다. 지우면 이 버전을 한 번 켠 뒤 예전 빌드로 되돌렸을 때
	# uid를 못 찾아 새로 발급하고, 그 사용자의 서버 데이터가 통째로 끊긴다.
	# 한 줄이면 그 사고를 막는다 — 지우지 말 것.
	config.set_value("profile", "uid", device_uid)
	# 임시 파일에 쓰고 바꿔치기한다. 이 파일엔 다시 발급받을 수 없는 기기 인증 키가 들어 있어서,
	# 쓰는 도중 앱이 죽어 파일이 깨지면 그 기기의 픽·구매 기록에 영영 접근하지 못한다.
	var tmp_path := SETTINGS_PATH + ".tmp"
	var err := config.save(tmp_path)
	if err == OK:
		err = DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp_path), ProjectSettings.globalize_path(SETTINGS_PATH))
		if err != OK:
			err = config.save(SETTINGS_PATH)  # 바꿔치기가 안 되는 환경이면 예전처럼 직접 쓴다.
	if err != OK:
		push_warning("SettingsManager: 설정 저장 실패 (%s)" % error_string(err))

func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	difficulty = config.get_value("difficulty", "difficulty", difficulty) as Difficulty
	grid_size = clampi(config.get_value("difficulty", "grid_size", grid_size), MIN_GRID_SIZE, MAX_GRID_SIZE)
	clue_reveal_ratio = clampf(config.get_value("difficulty", "clue_reveal_ratio", clue_reveal_ratio), 0.0, 1.0)
	challenge_mode_default = config.get_value("mode", "challenge_mode_default", challenge_mode_default)
	tutorial_completed = config.get_value("progress", "tutorial_completed", tutorial_completed)
	board_background_id = config.get_value("customize", "board_background_id", board_background_id)
	fill_color_id = config.get_value("customize", "fill_color_id", fill_color_id)
	empty_color_id = config.get_value("customize", "empty_color_id", empty_color_id)
	font_color_id = config.get_value("customize", "font_color_id", font_color_id)
	font_id = config.get_value("customize", "font_id", font_id)
	bgm_id = config.get_value("customize", "bgm_id", bgm_id)
	# 옛 세이브 마이그레이션: 유일한 곡이던 "default"(bgm.mp3)가 없어지고 녹턴/월광
	# 두 곡으로 바뀌었다. 그냥 두면 CustomizePresets.find()가 목록 첫 항목인 "끄기"로
	# 폴백해서, 음악을 켜뒀던 사용자가 영문도 모른 채 무음이 된다.
	if bgm_id == "default":
		bgm_id = "nocturne"
	bgm_volume = clampf(config.get_value("audio", "bgm_volume", bgm_volume), 0.0, 1.0)
	sfx_volume = clampf(config.get_value("audio", "sfx_volume", sfx_volume), 0.0, 1.0)
	vibration_enabled = config.get_value("audio", "vibration_enabled", vibration_enabled)
	notifications_enabled = config.get_value("audio", "notifications_enabled", notifications_enabled)
	saved_skins = config.get_value("customize", "saved_skins", saved_skins)
	nickname = config.get_value("profile", "nickname", nickname)
	avatar_color_id = config.get_value("profile", "avatar_color_id", avatar_color_id)
	avatar_icon_id = config.get_value("profile", "avatar_icon_id", avatar_icon_id)
	# 옛 세이브 마이그레이션: 계정 분리 전에는 profile/uid 하나뿐이었다. 그 값이
	# 곧 이 기기의 신원이므로 device_uid로 그대로 넘겨받는다 — 새로 발급하면
	# 서버의 픽 잔액과 구매 기록에 다시는 닿지 못한다.
	device_uid = config.get_value("profile", "device_uid", "")
	if device_uid == "":
		device_uid = config.get_value("profile", "uid", "")
	account_id = config.get_value("profile", "account_id", account_id)
	account_link_declined = config.get_value("profile", "account_link_declined", account_link_declined)
	device_auth_token = String(config.get_value("auth", "device_auth_token", ""))
	account_auth_token = String(config.get_value("auth", "account_auth_token", ""))
