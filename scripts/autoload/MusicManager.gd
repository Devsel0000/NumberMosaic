extends Node

# 배경음악 재생만 담당하는 아주 작은 매니저. 실제 음원 파일은
# res://assets/sounds/<file>에 두면 되고(CustomizePresets.BGM_TRACKS 참고),
# 없으면 그냥 조용히 아무 것도 재생하지 않는다.

var _player: AudioStreamPlayer

func _ready() -> void:
	_player = AudioStreamPlayer.new()
	add_child(_player)
	refresh()

# bgm_id가 바뀔 때마다(꾸미기/상점 화면) 호출해서 즉시 곡을 바꾼다.
func refresh() -> void:
	var preset := CustomizePresets.find(CustomizePresets.BGM_TRACKS, SettingsManager.bgm_id)
	var file: String = preset["file"]
	if file == "":
		_player.stop()
		return

	var path := "res://assets/sounds/%s" % file
	if not ResourceLoader.exists(path):
		_player.stop()
		return

	var stream: AudioStream = load(path)
	if stream == null:
		_player.stop()
		return

	if "loop" in stream:
		stream.loop = true
	elif "loop_mode" in stream:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD

	_player.stream = stream
	_player.play()
