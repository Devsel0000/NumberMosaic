extends Node

# 퍼즐 생성/모델/솔버의 순수 로직 테스트. 이 게임의 핵심 보증("생성된 판은 논리만으로
# 풀린다", "같은 시드는 전 세계에서 같은 판")을 확인한다.
#
# ⚠️ -s 스크립트가 아니라 씬(puzzle_tests.tscn)으로 돈다. -s로 돌리면 PuzzleModel이
# GameManager를, GameManager가 SaveManager를 끌어오는데 그 시점엔 오토로드가 아직
# 등록 전이라 "Identifier not found: SaveManager" 컴파일 오류가 매번 섞여 나왔다.
# 테스트는 통과해도 그 소음이 진짜 오류를 가릴 수 있어서 씬으로 옮겼다.

const MARKED := GameManager.CellState.MARKED

var _fail := 0

func _ready() -> void:
	await get_tree().process_frame
	_run()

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
			print("INFO %s shown %d / target %d" % [label, shown, ceili(size * size * ratio)])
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

	_solver_cases()
	_stats_merge_cases()
	_generation_timing()

	print("TESTS — failures: %d" % _fail)
	get_tree().quit(1 if _fail > 0 else 0)

# ---------- PuzzleSolver 단독 케이스 (손으로 만든 판) ----------
#
# 생성기를 거치지 않고 솔버만 본다. 생성 테스트가 통과해도 솔버가 "너무 관대하면"
# (추측이 필요한 판을 풀렸다고 하면) 풀리지 않는 판이 나가므로, 풀리면 안 되는 판도 넣는다.

func _grid(size: int, value: Variant) -> Array:
	var rows := []
	for _y in size:
		var row := []
		for _x in size:
			row.append(value)
		rows.append(row)
	return rows

func _model(solution: Array, shown: Array):
	var size := solution.size()
	var m = PuzzleModel.new(size, 0, 0.5)
	m.solution = solution
	m.clues = PuzzleGenerator._compute_clues(solution, size)
	m.clues_shown = shown
	return m

# 솔버가 확정한 값이 정답과 같은지(풀렸다고 하면서 틀린 값을 내면 안 된다).
func _matches_solution(m, result: Dictionary) -> bool:
	var state: Array = result["state"]
	for y in m.size:
		for x in m.size:
			var black: bool = state[y][x] == PuzzleSolver.SolveState.BLACK
			if black != bool(m.solution[y][x]):
				return false
	return true

func _solver_cases() -> void:
	# 1) 전부 검정 + 단서 전부 공개: 모서리 4·가장자리 6·가운데 9라 한 번에 확정.
	var all_black = _model(_grid(3, true), _grid(3, true))
	var r1 := PuzzleSolver.solve(all_black)
	_ok(r1["solved"] and _matches_solution(all_black, r1), "solver: 3x3 all black, all clues -> solved correctly")

	# 2) 전부 흰색 + 단서 전부 공개: 전부 0.
	var all_white = _model(_grid(3, false), _grid(3, true))
	var r2 := PuzzleSolver.solve(all_white)
	_ok(r2["solved"] and _matches_solution(all_white, r2), "solver: 3x3 all white, all clues -> solved correctly")

	# 3) 가운데 단서 하나(0)만 공개: 3x3 이웃이 판 전체라 그것만으로 확정된다.
	var center_only := _grid(3, false)
	center_only[1][1] = true
	var r3m = _model(_grid(3, false), center_only)
	_ok(PuzzleSolver.solve(r3m)["solved"], "solver: single center clue 0 covers whole 3x3 -> solved")

	# 4) 단서를 하나도 안 보여주면 못 푼다.
	var r4m = _model(_grid(3, false), _grid(3, false))
	_ok(not PuzzleSolver.solve(r4m)["solved"], "solver: no visible clues -> not solved")

	# 5) 숨긴 단서는 쓰면 안 된다: 정답은 전부 검정인데 단서를 전부 숨김.
	var r5m = _model(_grid(2, true), _grid(2, false))
	_ok(not PuzzleSolver.solve(r5m)["solved"], "solver: hidden clues are ignored")

	# 6) 추측이 필요한 판: 2x2에서 대각선 두 칸만 검정이면 모든 단서가 2다.
	#    "4칸 중 2칸"은 여러 배치가 가능해서 논리만으로는 못 정한다 — 솔버가 여기서
	#    풀렸다고 하면 추측이 필요한 판을 내보내게 된다.
	var diagonal := [[true, false], [false, true]]
	var r6m = _model(diagonal, _grid(2, true))
	_ok(not PuzzleSolver.solve(r6m)["solved"], "solver: ambiguous 2x2 (all clues 2) -> not solved")

# ---------- 개인 기록 합치기 (서버 mergeStats와 같은 규칙이어야 한다) ----------

func _stats_merge_cases() -> void:
	var a := {
		"entries": {"1_0": {"completions": 3, "best_seconds": 200.0, "total_seconds": 900.0}},
		"streak": {"current": 2, "last_play_date": "20260910"},
	}
	var b := {
		"entries": {
			"1_0": {"completions": 2, "best_seconds": 150.0, "total_seconds": 500.0},
			"2_1": {"completions": 1, "best_seconds": 400.0, "total_seconds": 400.0},
		},
		"streak": {"current": 5, "last_play_date": "20260912"},
	}
	var m := StatsManager.merge(a, b)
	var e: Dictionary = m["entries"]["1_0"]
	_ok(int(e["completions"]) == 3 and is_equal_approx(float(e["total_seconds"]), 900.0), "stats merge: keeps the side with more completions")
	_ok(is_equal_approx(float(e["best_seconds"]), 150.0), "stats merge: best is the faster of both")
	_ok((m["entries"] as Dictionary).has("2_1"), "stats merge: keeps keys only one side has")
	_ok(int(m["streak"]["current"]) == 5, "stats merge: streak from the later play date")
	var again := StatsManager.merge(m, m)
	_ok(StatsManager._canonical(again) == StatsManager._canonical(m), "stats merge: merging with itself changes nothing (no double counting)")
	var no_best := StatsManager.merge(
		{"entries": {"0_0": {"completions": 1, "best_seconds": -1.0, "total_seconds": 10.0}}, "streak": {}},
		{"entries": {}, "streak": {}}
	)
	_ok(is_equal_approx(float(no_best["entries"]["0_0"]["best_seconds"]), -1.0), "stats merge: missing best stays -1")

# ---------- 생성 시간 (데스크톱 기준 참고값, 실패로 치지 않음) ----------
#
# _hide_clues()가 단서 하나를 숨길 때마다 솔버를 처음부터 다시 돌려서 큰 판이 느릴 수
# 있다. 폰은 이보다 몇 배 느리므로 절대값보다 크기별 증가 추세를 본다.
func _generation_timing() -> void:
	for size: int in [12, 16, 20]:
		var total_ms := 0
		var runs := 3
		for i in runs:
			var t0 := Time.get_ticks_msec()
			PuzzleGenerator.generate(1000 + i, size, 0.25)
			total_ms += Time.get_ticks_msec() - t0
		print("INFO generate %dx%d ratio=0.25: avg %d ms (desktop, %d runs)" % [size, size, total_ms / runs, runs])
