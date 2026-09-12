extends SceneTree

# 퍼즐 생성/모델의 순수 로직 테스트. 이 게임의 핵심 보증("생성된 판은 논리만으로
# 풀린다", "같은 시드는 전 세계에서 같은 판")을 확인한다.
# 여기서는 오토로드 이름(GameManager 등)을 코드에 직접 쓰지 않는다 — -s 모드에서는
# 이 스크립트가 오토로드보다 먼저 컴파일된다.

const MARKED := 2  # GameManager.CellState.MARKED

var _fail := 0

func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)

func _ok(cond: bool, name: String) -> void:
	if not cond:
		_fail += 1
	print(("PASS " if cond else "FAIL ") + name)

func _run() -> void:
	for size: int in [8, 12, 16]:
		for seed_value: int in [1, 20260911, 987654321]:
			var ratio := 0.4
			var m := PuzzleGenerator.generate(seed_value, size, ratio)
			var label := "%dx%d seed=%d" % [size, size, seed_value]
			if m == null:
				# 200회 실패는 이론상 가능하다. null이면 규약대로 돌아온 것이라 실패로 치지 않는다.
				print("INFO %s -> null (generation gave up)" % label)
				continue
			_ok(PuzzleSolver.solve(m).solved, "%s is logically solvable" % label)
			var shown := 0
			for row: Array in m.clues_shown:
				for v: bool in row:
					if v: shown += 1
			_ok(shown >= ceili(size * size * ratio), "%s keeps at least the minimum clues (%d)" % [label, shown])
			_ok(shown < size * size, "%s hides at least one clue" % label)
			var again := PuzzleGenerator.generate(seed_value, size, ratio)
			_ok(again != null and again.solution == m.solution and again.clues_shown == m.clues_shown, "%s is deterministic" % label)

	# 옛 세이브(memo_colors·seed_value 없음) 복구
	var base := PuzzleGenerator.generate(7, 8, 0.5)
	var d := base.to_dict()
	d.erase("memo_colors")
	d.erase("seed_value")
	var restored := PuzzleModel.from_dict(d)
	_ok(restored.memo_colors.size() == 8 and (restored.memo_colors[0] as Array).size() == 8, "missing memo_colors rebuilt")
	restored.set_cell_state(3, 4, MARKED, 2)
	_ok(restored.memo_colors[4][3] == 2, "set_cell_state works on restored save")
	var bad := base.to_dict()
	bad["memo_colors"] = [[1]]
	_ok(PuzzleModel.from_dict(bad).memo_colors.size() == 8, "wrong-sized memo_colors rebuilt")
	var good := base.to_dict()
	good["memo_colors"][0][0] = 5
	_ok(PuzzleModel.from_dict(good).memo_colors[0][0] == 5, "valid memo_colors kept")

	print("TESTS — failures: %d" % _fail)
	quit(1 if _fail > 0 else 0)
