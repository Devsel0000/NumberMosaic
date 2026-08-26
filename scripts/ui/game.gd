extends Control

const GAME_OVER_SCENE := "res://scenes/GameOver.tscn"
const PUZZLE_COMPLETE_SCENE := "res://scenes/PuzzleComplete.tscn"

enum ToolMode { FILL, CLEAR, MARK }

var current_tool: ToolMode = ToolMode.FILL

func _ready() -> void:
	GameManager.puzzle_completed.connect(_on_puzzle_completed)
	GameManager.game_over.connect(_on_game_over)
	# TODO: PuzzleModel을 읽어 그리드를 동적으로 생성/렌더링 (FR-01, FR-02).

func _on_cell_touched(x: int, y: int) -> void:
	var state := {
		ToolMode.FILL: GameManager.CellState.FILLED,
		ToolMode.CLEAR: GameManager.CellState.EMPTY,
		ToolMode.MARK: GameManager.CellState.MARKED,
	}[current_tool]
	GameManager.set_cell_state(x, y, state)

func _on_puzzle_completed(_elapsed_seconds: float) -> void:
	SaveManager.clear_saved_game()
	get_tree().change_scene_to_file(PUZZLE_COMPLETE_SCENE)

func _on_game_over(_mistake_count: int) -> void:
	get_tree().change_scene_to_file(GAME_OVER_SCENE)
