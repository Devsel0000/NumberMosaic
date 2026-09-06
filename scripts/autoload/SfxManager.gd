extends Node

# 짧은 효과음과 진동을 담당하는 작은 매니저. BGM은 MusicManager가 따로 맡는다
# (볼륨을 각각 조절할 수 있어야 해서 플레이어를 나눠 뒀다 — 설정 화면의
# "배경음악"/"효과음" 슬라이더가 각각 SettingsManager.bgm_volume/sfx_volume을 쓴다).
#
# ⚠️ res://assets/sounds/sfx의 wav 3개는 **임시 자리표시자**다. 외부 에셋
# 라이선스 문제 없이 소리가 나긴 하게 하려고 파이썬 표준 wave 모듈로 합성한
# 단순 톤이라, 실제 음향 디자인으로 교체해야 한다(CHANGELOG의 "남은 일" 참고).
# 파일 이름만 유지하면 교체는 파일만 바꿔 끼우면 된다.
#
# 폰트/BGM과 같은 태도로, 파일이 없으면 조용히 아무 것도 재생하지 않는다.

const SFX_DIR := "res://assets/sounds/sfx/"

# 같은 효과음이 연달아 날 수 있으므로(칸을 빠르게 여러 개 칠할 때) 플레이어를
# 여러 개 돌려 쓴다. 하나뿐이면 앞 소리가 잘리면서 뚝뚝 끊겨 들린다.
const VOICE_COUNT := 4

# 탭 소리는 너무 촘촘히 나면 소음이 된다 — 이 간격 안에 들어온 요청은 무시한다.
const TAP_MIN_INTERVAL := 0.04

# 진동 길이(밀리초). 실수 알림용이라 아주 짧게.
const VIBRATE_MS := 30

var _voices: Array[AudioStreamPlayer] = []
var _next_voice: int = 0
var _streams: Dictionary = {}
var _last_tap_time: float = 0.0

func _ready() -> void:
	for i in VOICE_COUNT:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_voices.append(player)
	# 반복 변수에 타입을 명시해야 한다. 타입 없는 배열 리터럴을 그냥 돌면
	# sfx_name이 Variant가 되고, 그러면 아래 문자열 연결 결과도 Variant라
	# ":=" 추론이 실패한다("Cannot infer the type of path variable").
	for sfx_name: String in ["tap", "mistake", "complete"]:
		var path := SFX_DIR + sfx_name + ".wav"
		if ResourceLoader.exists(path):
			_streams[sfx_name] = load(path)

func play(sfx_name: String) -> void:
	if SettingsManager.sfx_volume <= 0.0:
		return
	if not _streams.has(sfx_name):
		return
	var player := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	player.stream = _streams[sfx_name]
	player.volume_db = linear_to_db(SettingsManager.sfx_volume)
	player.play()

# 칸을 칠하거나 지울 때. 연타를 그대로 다 재생하면 시끄러워서 최소 간격을 둔다.
func play_tap() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_tap_time < TAP_MIN_INTERVAL:
		return
	_last_tap_time = now
	play("tap")

# 도전 모드에서 틀렸을 때 — 소리와 진동을 같이 준다.
func play_mistake() -> void:
	play("mistake")
	vibrate()

func play_complete() -> void:
	play("complete")

# 짧은 진동. 설정에서 껐으면 아무 일도 하지 않는다. 데스크톱에서는
# vibrate_handheld()가 그냥 무시되므로 별도 분기가 필요 없다.
func vibrate() -> void:
	if not SettingsManager.vibration_enabled:
		return
	Input.vibrate_handheld(VIBRATE_MS)

# 설정 화면에서 효과음 슬라이더를 움직일 때 "지금 이 정도 크기"를 들려주기 위한
# 미리듣기. 슬라이더를 놓을 때만 부르는 게 좋다(움직이는 내내 부르면 시끄럽다).
func preview_volume() -> void:
	play("tap")
