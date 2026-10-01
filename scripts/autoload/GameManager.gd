extends Node

enum GameMode { NORMAL, CHALLENGE }
# EMPTY: 아직 손대지 않은 기본(미결정) 상태. WHITE: "하얀색" 도구로 명시적으로
# 확정한 상태. 둘 다 정답 판정상 "검지 않음"으로 취급되지만 화면에서는 구분해서
# 보여준다 (기본 회색 vs 확정 흰색).
enum CellState { EMPTY, FILLED, MARKED, WHITE }

const UNDO_STACK_LIMIT := 50

signal puzzle_completed(elapsed_seconds: float)
signal game_over(mistake_count: int)
signal mistake_made(mistake_count: int, x: int, y: int)
# 백그라운드 퍼즐 생성이 끝나 current_puzzle을 쓸 수 있게 됐다.
signal generation_finished

var current_puzzle: PuzzleModel
var current_mode: GameMode = GameMode.NORMAL
var current_difficulty: SettingsManager.Difficulty = SettingsManager.Difficulty.NORMAL
# 남은 목숨 계산용. 광고로 "이어하기"를 하면 CONTINUE_MISTAKE_COUNT로 되돌아간다.
var mistake_count: int = 0
var mistake_limit: int = 5
# 이 판에서 실제로 저지른 실수의 총합. 이어하기로도 절대 줄어들지 않는다.
#
# mistake_count는 "목숨"이라 광고를 보면 3으로 리셋되는데, 예전엔 그 값을 그대로
# 리더보드에 제출해서 실제로 8번 틀린 사람이 "실수 3"으로 올라갔다. 순위는 시간
# 순이라 등수 자체는 안 바뀌지만, 표시되는 숫자가 사실과 달랐다.
# 이제 제출·기록에는 이 누적값을 쓴다.
var total_mistakes: int = 0
# 이 판에서 틀렸던 칸들(게임 오버 화면이 판 위에 표시한다). 실행취소나 이어하기로도
# 지우지 않는다 — "어디서 틀렸는지"의 기록이라서다. 같은 칸을 두 번 틀려도 한 번만 담는다.
var mistake_cells: Array[Vector2i] = []
var elapsed_seconds: float = 0.0

# 데일리 퍼즐 여부와 그 판이 속한 날짜("YYYYMMDD", UTC). 리더보드 제출은 "지금
# 날짜"가 아니라 이 값을 쓴다 — UTC 자정을 걸쳐서 풀면 지금 날짜는 이미 다음
# 날이라 토큰과 안 맞기 때문.
#
# 예전엔 is_daily_puzzle을 start_daily_puzzle()에서 true로만 켜고 어디서도 끄지
# 않아서, 데일리를 실패한 뒤 "다시하기"로 무작위 판을 새로 만들면 그 판이 그대로
# 오늘의 데일리 순위로 제출됐다(쉬운 판이 나올 때까지 리트라이하면 1위도 가능).
# 이제 판을 시작하는 유일한 진입점인 begin_new_game()이 항상 이 두 값을 같이
# 설정한다 — 호출부가 챙기지 않아도 어긋날 수 없다.
var is_daily_puzzle: bool = false
var daily_date: String = ""

var _undo_stack: Array[Dictionary] = []

# ---------- 백그라운드 퍼즐 생성 ----------
#
# PuzzleGenerator.generate()는 정답 판을 만들고 "처음부터 풀리게" 단서를 공개해 나간다.
# 2026-09-14 재작성 뒤로 20x20도 데스크톱 약 150ms지만, 폰은 몇 배 느리고 생성 실패 시
# 재시도(최대 200회)도 있어서, 예전처럼 메인 스레드에서 동기로 부르면 "새 게임"을 누른
# 순간 화면이 멈춘 것처럼 보일 수 있다.
#
# 이제 별도 Thread에서 생성하고, Game 씬이 generation_finished를 기다리는 동안
# 로딩 화면을 보여준다. 생성 함수는 씬 트리를 전혀 건드리지 않는 순수 계산이라
# 스레드에서 돌려도 안전하다.
#
# ⚠️ 새 요청이 들어와도 이전 스레드를 기다리지(join) 않는다. 예전엔
# begin_new_game()이 이전 스레드를 wait_to_finish()로 붙잡아서, 20x20 생성 중에
# 뒤로 나갔다 새 게임을 누르면 그 수 초 동안 메인 스레드가 통째로 멈췄다.
# 낡은 결과는 _generation_id로 어차피 버리므로, 이전 스레드는 끝날 때까지
# 흘려보내고 끝난 뒤에 거둔다(_on_generation_complete). 스레드는 요청 id별로
# 들고 있다 — Thread 객체는 wait_to_finish() 전에 놓아버리면 안 되기 때문.
var _generation_threads: Dictionary = {}  # generation_id(int) -> Thread
var _generating: bool = false
# 생성 요청마다 증가한다. 이전 요청이 끝나서 돌아왔는데 그 사이 새 요청이
# 들어왔다면(씬을 빠르게 오갈 때) 낡은 결과를 버리기 위한 표식.
var _generation_id: int = 0

# 일반 판이 생성에 실패하면(PuzzleGenerator.generate가 null) 새 시드로 다시
# 만드는 횟수. 데일리는 시드를 바꿀 수 없으므로 재시도하지 않는다.
const GENERATION_RESEED_LIMIT := 5

func is_generating() -> bool:
	return _generating

# 판을 시작하는 유일한 진입점. 즉시 반환하고, 실제 생성이 끝나면
# generation_finished를 emit한다. 호출부는 씬을 바꾼 뒤 Game 씬에서 기다리면 된다.
#
# daily_date가 비어있지 않으면 데일리 퍼즐로 취급한다(시드는 서버가 준 값).
func begin_new_game(
	grid_size: int,
	clue_reveal_ratio: float,
	mode: GameMode,
	difficulty: SettingsManager.Difficulty,
	seed_value: int = -1,
	p_daily_date: String = ""
) -> void:
	SaveManager.clear_saved_game()
	current_mode = mode
	current_difficulty = difficulty
	is_daily_puzzle = p_daily_date != ""
	daily_date = p_daily_date
	mistake_count = 0
	total_mistakes = 0
	mistake_cells.clear()
	elapsed_seconds = 0.0
	_undo_stack.clear()
	current_puzzle = null

	var actual_seed := seed_value if seed_value != -1 else randi()
	_generation_id += 1
	_generating = true
	var thread := Thread.new()
	_generation_threads[_generation_id] = thread
	thread.start(_generate_in_thread.bind(actual_seed, grid_size, clue_reveal_ratio, _generation_id, is_daily_puzzle))

# 서버(GET /daily)가 내려준 시드/난이도/격자로 오늘의 데일리를 시작한다.
# info는 LeaderboardClient.daily_fetched가 넘겨주는 Dictionary 그대로.
#
# 데일리는 전 세계가 같은 판을 풀어야 순위 비교가 의미 있으므로, 시드도 난이도도
# 격자 크기도 전부 서버 값을 쓴다(사용자 개인 난이도 설정과 무관).
func begin_daily_puzzle(info: Dictionary) -> void:
	begin_new_game(
		int(info["grid_size"]),
		float(info["clue_reveal_ratio"]),
		GameMode.CHALLENGE,
		info["difficulty"],
		int(info["seed"]),
		String(info["date"])
	)

# 게임오버 후 "다시하기".
#   - 데일리: 반드시 같은 판을 다시 푼다. 판은 이미 메모리에 있으므로 재생성 없이
#     진행 상황만 지운다(즉시 시작). 다른 판을 새로 만들어 주면 그게 곧
#     "쉬운 판이 나올 때까지 돌리기"가 되어 순위표가 무의미해진다.
#   - 일반 게임: 같은 난이도/격자로 새 무작위 판을 만든다(재도전의 재미).
func restart_current_puzzle() -> void:
	if current_puzzle == null:
		return
	if is_daily_puzzle:
		_reset_progress()
		SaveManager.clear_saved_game()
	else:
		begin_new_game(current_puzzle.size, current_puzzle.clue_reveal_ratio, current_mode, current_difficulty)

# 판(정답/클루)은 그대로 두고 플레이어의 진행 상황만 초기화한다.
func _reset_progress() -> void:
	var size := current_puzzle.size
	for y in size:
		for x in size:
			current_puzzle.cell_states[y][x] = CellState.EMPTY
			current_puzzle.memo_colors[y][x] = -1
	mistake_count = 0
	total_mistakes = 0
	mistake_cells.clear()
	elapsed_seconds = 0.0
	_undo_stack.clear()

# 생성에 실패하면 model은 null이다. 일반 판은 새 시드로 다시 만들고(시드는 원래
# 시드에서 결정적으로 뽑는다 — 전역 randi()를 스레드에서 부르지 않기 위함),
# 데일리는 전 세계가 같은 판을 풀어야 하므로 시드를 바꾸지 않고 실패를 그대로
# 올린다. 이때 current_puzzle은 null인 채로 generation_finished가 발화한다.
func _generate_in_thread(seed_value: int, grid_size: int, clue_reveal_ratio: float, generation_id: int, is_daily: bool) -> void:
	var model := PuzzleGenerator.generate(seed_value, grid_size, clue_reveal_ratio)
	if model == null and not is_daily:
		var reseed := RandomNumberGenerator.new()
		reseed.seed = seed_value
		for _i in GENERATION_RESEED_LIMIT:
			model = PuzzleGenerator.generate(reseed.randi(), grid_size, clue_reveal_ratio)
			if model != null:
				break
	call_deferred("_on_generation_complete", model, generation_id)

func _on_generation_complete(model: PuzzleModel, generation_id: int) -> void:
	# 이 호출은 스레드 함수의 마지막 줄에서 예약되므로, 여기서 기다리는 시간은
	# 사실상 0이다(스레드가 막 반환하는 중).
	_reap_generation_thread(generation_id)
	if generation_id != _generation_id:
		return  # 그 사이 새 요청이 들어왔다 — 낡은 결과는 버린다.
	current_puzzle = model
	_generating = false
	generation_finished.emit()

func _reap_generation_thread(generation_id: int) -> void:
	var thread: Thread = _generation_threads.get(generation_id)
	_generation_threads.erase(generation_id)
	if thread != null and thread.is_started():
		thread.wait_to_finish()

func _exit_tree() -> void:
	for thread: Thread in _generation_threads.values():
		if thread.is_started():
			thread.wait_to_finish()
	_generation_threads.clear()

# ---------- 데일리 난이도(화면 표시용 사본) ----------
#
# 실제로 어떤 판을 푸는지는 항상 서버(GET /daily)가 정한다. 아래 두 함수는 메인
# 화면 카드/리더보드 날짜 탭이 "오늘은 몇x몇짜리인지"를 요청 없이 미리 보여주기
# 위한 사본일 뿐이다 — backend/leaderboard/src/index.js의 dailyDifficultyForDate와
# 같은 규칙(월~목=보통, 금~일=어려움)을 유지해야 한다.
# Time.get_date_dict_from_system()의 weekday는 0=일요일.
static func daily_difficulty_for_weekday(weekday: int) -> SettingsManager.Difficulty:
	match weekday:
		1, 2, 3, 4:
			return SettingsManager.Difficulty.NORMAL
		_:
			return SettingsManager.Difficulty.HARD

static func today_daily_preset() -> Dictionary:
	var weekday: int = Time.get_date_dict_from_system(true).weekday
	var difficulty := daily_difficulty_for_weekday(weekday)
	var preset: Dictionary = SettingsManager.PRESETS[difficulty]
	return {
		"difficulty": difficulty,
		"grid_size": preset["grid_size"],
		"clue_reveal_ratio": preset["clue_reveal_ratio"],
	}

# ---------- 플레이 ----------

func set_cell_state(x: int, y: int, state: CellState, memo_color: int = -1) -> void:
	if current_puzzle == null:
		return
	var prev_state: CellState = current_puzzle.cell_states[y][x]
	var prev_memo: int = current_puzzle.memo_colors[y][x]
	current_puzzle.set_cell_state(x, y, state, memo_color)
	_push_undo(x, y, prev_state, prev_memo)
	# 오답 판정은 "채우기"로 확정할 때만 한다 (AC-03). 비우기/메모는 실수로 세지 않는다.
	if current_mode == GameMode.CHALLENGE and state == CellState.FILLED and not current_puzzle.is_cell_correct(x, y):
		_register_mistake(x, y)
	if current_puzzle.is_solved():
		puzzle_completed.emit(elapsed_seconds)

func _push_undo(x: int, y: int, prev_state: CellState, prev_memo: int) -> void:
	_undo_stack.append({"x": x, "y": y, "state": prev_state, "memo": prev_memo})
	if _undo_stack.size() > UNDO_STACK_LIMIT:
		_undo_stack.pop_front()

func can_undo() -> bool:
	return not _undo_stack.is_empty()

# 실행취소는 칸 상태만 되돌린다. 이미 카운트된 실수는 그대로 유지한다 — 그렇지 않으면
# 도전 모드의 "5회 실수 제한"을 실행취소로 우회할 수 있게 되기 때문이다.
func undo() -> Vector2i:
	if current_puzzle == null or _undo_stack.is_empty():
		return Vector2i(-1, -1)
	var entry: Dictionary = _undo_stack.pop_back()
	current_puzzle.set_cell_state(entry.x, entry.y, entry.state, entry.memo)
	return Vector2i(entry.x, entry.y)

func _register_mistake(x: int, y: int) -> void:
	mistake_count += 1
	total_mistakes += 1
	var cell := Vector2i(x, y)
	if not mistake_cells.has(cell):
		mistake_cells.append(cell)
	mistake_made.emit(mistake_count, x, y)
	if mistake_count >= mistake_limit:
		game_over.emit(mistake_count)

# ---------- 힌트 (픽으로 구매, ShopClient.spend_pix 성공 후에만 호출됨) ----------
#
# 픽 차감은 game.gd가 ShopClient를 통해 서버에 먼저 확인받고, 성공했을 때만
# 이 함수들을 부른다 — GameManager는 네트워크를 모르고 순수하게 퍼즐 상태만
# 바꾼다. 항상 정답대로만 채우므로 set_cell_state의 오답 판정(_register_mistake)
# 이 걸릴 일이 없다 — 실수로 세지 않아도 되는 이유.

# "한 칸 보기" — 선택한 칸 하나를 정답대로 확정한다.
func hint_reveal_cell(x: int, y: int) -> void:
	if current_puzzle == null:
		return
	_reveal_correct_cell(x, y)

# "단서 하나 보기" — 선택한 클루 칸의 3x3 이웃(자기 자신 포함) 전부를 정답대로
# 확정한다. 이미 정답대로 확정돼 있던 칸도 다시 덮어쓰지만(멱등) 상관없다.
func hint_reveal_clue(cx: int, cy: int) -> void:
	if current_puzzle == null:
		return
	var size := current_puzzle.size
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var nx := cx + dx
			var ny := cy + dy
			if nx >= 0 and nx < size and ny >= 0 and ny < size:
				_reveal_correct_cell(nx, ny)

func _reveal_correct_cell(x: int, y: int) -> void:
	var target_state: CellState = CellState.FILLED if current_puzzle.solution[y][x] else CellState.WHITE
	set_cell_state(x, y, target_state)

# "단서 추가" — 선택한 칸에 원래 있던(숨겨져 있던) 단서 숫자를 보여준다. 칸
# 상태를 바꾸는 게 아니라 정보만 더 보여주는 거라 실행취소 대상이 아니다 —
# 이미 본 숫자를 "취소"할 방법은 없다.
func hint_add_clue(x: int, y: int) -> void:
	if current_puzzle == null:
		return
	current_puzzle.clues_shown[y][x] = true
