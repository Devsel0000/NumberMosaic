extends Node

# GameManager의 백그라운드 생성: 생성 중 새 요청이 메인 스레드를 막지 않는지,
# 마지막 요청만 반영되는지, 낡은 스레드가 거둬지는지. 오토로드가 필요해서 씬으로 돈다.

var _fail := 0

func _ok(cond: bool, name: String) -> void:
	if not cond:
		_fail += 1
	print(("PASS " if cond else "FAIL ") + name)

func _ready() -> void:
	await get_tree().process_frame
	GameManager.begin_new_game(20, 0.4, GameManager.GameMode.NORMAL, SettingsManager.Difficulty.NORMAL)
	var t0 := Time.get_ticks_msec()
	GameManager.begin_new_game(20, 0.4, GameManager.GameMode.NORMAL, SettingsManager.Difficulty.NORMAL)
	GameManager.begin_new_game(8, 0.5, GameManager.GameMode.NORMAL, SettingsManager.Difficulty.NORMAL)
	_ok(Time.get_ticks_msec() - t0 < 50, "back-to-back begin_new_game does not block")
	await GameManager.generation_finished
	_ok(GameManager.current_puzzle != null and GameManager.current_puzzle.size == 8, "latest request wins")
	var waited := 0
	while not GameManager._generation_threads.is_empty() and waited < 3000:
		await get_tree().process_frame
		waited += 1
	_ok(GameManager._generation_threads.is_empty(), "stale threads reaped")
	_ok(GameManager.current_puzzle.size == 8, "stale results did not overwrite")
	print("TESTS — failures: %d" % _fail)
	get_tree().quit(1 if _fail > 0 else 0)
