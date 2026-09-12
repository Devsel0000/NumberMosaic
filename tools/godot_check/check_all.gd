extends SceneTree

# res://scripts 아래 모든 .gd를 컴파일해 본다. 파싱/타입 오류가 있으면 FAIL 줄과
# 함께 종료 코드 1. 오토로드가 등록된 뒤에 돌아야 해서 첫 프레임까지 미룬다 —
# _init에서 바로 돌리면 GameManager 같은 오토로드 이름을 못 찾아 전부 실패한다.

var _fail := 0

func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)

func _run() -> void:
	_walk("res://scripts")
	print("CHECKED — failures: %d" % _fail)
	quit(1 if _fail > 0 else 0)

func _walk(dir_path: String) -> void:
	for f: String in DirAccess.get_files_at(dir_path):
		if f.ends_with(".gd"):
			var p := dir_path + "/" + f
			var s := ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_IGNORE) as GDScript
			if s == null or not s.can_instantiate():
				_fail += 1
				print("FAIL ", p)
	for d: String in DirAccess.get_directories_at(dir_path):
		_walk(dir_path + "/" + d)
