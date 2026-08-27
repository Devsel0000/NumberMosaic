extends Node

const SETTINGS_PATH := "user://settings.cfg"
const MIN_GRID_SIZE := 5
const MAX_GRID_SIZE := 20

enum Difficulty { EASY, NORMAL, HARD, CUSTOM }

# CUSTOM은 없음 — grid_size/clue_reveal_ratio를 사용자가 직접 조절한다.
const PRESETS := {
	Difficulty.EASY: {"grid_size": 8, "clue_reveal_ratio": 0.85},
	Difficulty.NORMAL: {"grid_size": 12, "clue_reveal_ratio": 0.55},
	Difficulty.HARD: {"grid_size": 16, "clue_reveal_ratio": 0.25},
}

var difficulty: Difficulty = Difficulty.NORMAL
var grid_size: int = 12
# 생성된 클루 중 최소 이 비율만큼은 화면에 남긴다 (낮을수록 클루를 많이 숨겨 어려워짐).
# PuzzleGenerator._hide_clues()가 소비한다.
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

# 저장된 스킨 프리셋 목록. 각 항목은
# {"name": String, "board_background_id"/"fill_color_id"/"empty_color_id": String}.
var saved_skins: Array = []

# 프로필: 리더보드에 표시될 닉네임 + 아바타 색 + 기기별 고유 UID. UID는 처음
# 실행할 때 한 번 생성해서 저장해두고 계속 재사용한다(로그인 시스템이 없는
# 지금은 이게 사실상 유일한 "내 계정" 식별자).
var nickname: String = "플레이어"
var avatar_color_id: String = "sand"
var uid: String = ""

func _ready() -> void:
	load_settings()
	if uid == "":
		uid = "%04d-%04d" % [randi() % 10000, randi() % 10000]
		save_settings()
	apply_font()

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
	if file == "":
		get_tree().root.theme = null
		return
	var path := "res://assets/fonts/%s" % file
	if not ResourceLoader.exists(path):
		return
	var font: Font = load(path)
	if font == null:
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
	config.set_value("customize", "saved_skins", saved_skins)
	config.set_value("profile", "nickname", nickname)
	config.set_value("profile", "avatar_color_id", avatar_color_id)
	config.set_value("profile", "uid", uid)
	config.save(SETTINGS_PATH)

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
	saved_skins = config.get_value("customize", "saved_skins", saved_skins)
	nickname = config.get_value("profile", "nickname", nickname)
	avatar_color_id = config.get_value("profile", "avatar_color_id", avatar_color_id)
	uid = config.get_value("profile", "uid", uid)
