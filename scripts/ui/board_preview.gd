class_name BoardPreview
extends Control

# 판 하나를 작게 그려 보여주는 컨트롤(퍼즐 완료·게임 오버 화면).
#
# 칸이 최대 400개(20×20)라 칸마다 Button/PanelContainer를 만들지 않고 _draw() 한 번에
# 스타일박스로 그린다 — 게임 화면처럼 칸마다 노드를 만들면 화면 전환 순간에 수백 개를
# 새로 만들어 끊김이 보인다.
#
# 색은 게임 화면과 같게 맞춘다: 채우기/비우기는 꾸미기에서 고른 프리셋, 아직 안 건드린
# 칸은 기본 칸 색, 틀렸던 칸은 danger. 게임 화면의 배경 프리셋(사진 등)은 가져오지
# 않는다 — 결과 화면은 앱 기본 크림 배경 위에 흰 카드로 올라가기 때문이다.

enum Mode {
	SOLUTION,  # 정답 그대로(퍼즐 완료 — 방금 완성한 판)
	PROGRESS,  # 플레이어가 확정한 상태 + 틀렸던 칸(게임 오버 — 어디서 멈췄는지)
}

const MAX_CELL_PX := 22.0
const MIN_CELL_PX := 4.0

var _board_size := 0
var _cell_px := 16.0
var _gap_px := 2.0
var _styles: Array[StyleBoxFlat] = []  # 칸마다 스타일 인덱스를 들고 그림
var _cell_style_index: PackedByteArray = PackedByteArray()

static func create(colors: Dictionary, puzzle: PuzzleModel, mode: Mode, mistake_cells: Array, max_width: float) -> BoardPreview:
	var preview := BoardPreview.new()
	preview._setup(colors, puzzle, mode, mistake_cells, max_width)
	return preview

func _setup(colors: Dictionary, puzzle: PuzzleModel, mode: Mode, mistake_cells: Array, max_width: float) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board_size = puzzle.size

	# 칸이 작아지면 간격도 줄인다(20×20에서 간격 2px면 칸보다 틈이 눈에 띈다).
	_gap_px = 2.0 if max_width / float(_board_size) >= 12.0 else 1.0
	_cell_px = floorf((max_width - _gap_px * (_board_size - 1)) / float(_board_size))
	_cell_px = clampf(_cell_px, MIN_CELL_PX, MAX_CELL_PX)
	var radius := 3 if _cell_px >= 10.0 else 1

	var fill_color := Color(CustomizePresets.find(CustomizePresets.FILL_COLORS, SettingsManager.fill_color_id)["color"])
	var white_color := Color(CustomizePresets.find(CustomizePresets.EMPTY_COLORS, SettingsManager.empty_color_id)["color"])
	# 0 채움 / 1 비움 / 2 아직 안 건드림 / 3 틀렸던 칸
	_styles = [
		_style(fill_color, radius, Color(0, 0, 0, 0)),
		_style(white_color, radius, colors.grid_line),
		_style(colors.cell_default, radius, Color(0, 0, 0, 0)),
		_style(colors.danger, radius, Color(0, 0, 0, 0)),
	]

	var mistakes := {}
	for cell in mistake_cells:
		mistakes[cell] = true

	_cell_style_index.resize(_board_size * _board_size)
	for y in _board_size:
		for x in _board_size:
			var index: int
			if mode == Mode.SOLUTION:
				index = 0 if bool(puzzle.solution[y][x]) else 1
			else:
				match int(puzzle.cell_states[y][x]):
					GameManager.CellState.FILLED:
						index = 0
					GameManager.CellState.WHITE:
						index = 1
					_:
						index = 2  # EMPTY와 메모(MARKED)는 "아직 확정 안 함"
				if mistakes.has(Vector2i(x, y)):
					index = 3
			_cell_style_index[y * _board_size + x] = index

	var total := _cell_px * _board_size + _gap_px * (_board_size - 1)
	custom_minimum_size = Vector2(total, total)
	queue_redraw()

static func _style(color: Color, radius: int, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	if border.a > 0.0:
		style.border_color = border
		style.set_border_width_all(1)
	style.anti_aliasing = radius > 1
	return style

func _draw() -> void:
	if _board_size == 0:
		return
	var canvas := get_canvas_item()
	var step := _cell_px + _gap_px
	for y in _board_size:
		for x in _board_size:
			var style := _styles[_cell_style_index[y * _board_size + x]]
			style.draw(canvas, Rect2(x * step, y * step, _cell_px, _cell_px))
