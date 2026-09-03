class_name Palette
extends RefCounted

# docs/design 목업(Main/Game/Settings.dc.html)의 CSS 커스텀 프로퍼티를 그대로 옮김.
#
# 예전엔 여기 라이트/다크 두 세트를 두고 SettingsManager.theme_name으로 골랐는데,
# 게임 보드 색은 CustomizePresets.BACKGROUNDS가 이미 배경색마다 어울리는 글자색을
# 같이 들고 있어서(예: "미드나잇"은 어두운 배경 + 밝은 글자) 앱 전체를 흔드는
# 다크 테마와 역할이 겹치고 충돌했다(다크 테마 + 밝은 배경 프리셋을 같이 고르면
# 단서 글자색이 배경에 묻히는 버그로 이어짐). 그래서 앱 전체 테마는 이 라이트
# 팔레트 하나로 고정하고, "어둡게 보이고 싶다"는 요구는 게임 화면 안에서만
# CustomizePresets의 배경 프리셋으로 해결한다.
const COLORS := {
	"bg_base": "#F7F3EC",
	"bg_surface": "#FFFFFF",
	"bg_inverse": "#2B2A28",
	"text_primary": "#2B2A28",
	"text_secondary": "#5C574A",  # 목업 원값(#7A7568)은 흰/크림 배경 대비 4.5:1 미만이라 더 어둡게 조정
	"text_oninverse": "#F7F3EC",
	"accent": "#CC6B49",
	"danger": "#C94F4F",
	"grid_line": "#E4DECE",
	# 게임 화면 전용 칸 색상. bg_surface/bg_inverse를 재사용하지 않고 따로 둔 이유:
	# 칸 색상은 배경 프리셋과 무관하게 항상 채우기=가장 어두움/비우기=가장
	# 밝음/기본=중간 톤이라는 의미를 유지해야 하기 때문(게임 화면 쪽에서
	# CustomizePresets 값으로 다시 덮어씀).
	"cell_default": "#EAE3D3",
	"cell_white": "#FFFFFF",
	"cell_filled": "#2B2A28",
	"clue_fully_used": "#9AA88F",
}

# 채우기/비우기 칸 위 클루 숫자 글자색. game.gd의 _refresh_cell()과 customize.gd의
# 미리보기 둘 다 참조하는 공용 상수라 여기 하나로 둔다(예전엔 game.gd에만 지역
# 상수로 있었는데, customize.gd가 미리보기에서 같은 값을 다시 손으로 베껴 쓰면
# 나중에 한쪽만 바뀌었을 때 어긋나는 문제가 생긴다). 테마/배경 프리셋과 무관하게
# 항상 "어두운 채우기 칸=밝은 글자" / "밝은 비우기 칸=어두운 글자" 조합을
# 유지해야 하므로 고정값이다 — COLORS 딕셔너리(꾸미기로 바뀌는 값들)와 달리
# current()가 돌려주는 팔레트에는 포함하지 않는다.
const CELL_FILLED_FONT := Color("#FAFAFA")
const CELL_WHITE_FONT := Color("#202020")

static func current() -> Dictionary:
	var colors := {}
	for key in COLORS:
		colors[key] = Color(COLORS[key])
	return colors
