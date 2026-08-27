class_name CustomizePresets
extends RefCounted

# docs/design/Shop.dc.html 목업의 스와치 목록(배경/채우기색/비우기색)을 그대로 옮김.
# id는 SettingsManager에 저장되는 값이라, 화면 표시용 이름/색상 값을 나중에 바꾸더라도
# id만 유지하면 저장된 선택이 깨지지 않는다.
#
# 배경 프리셋마다 text_primary/text_secondary/clue_fully_used를 같이 갖고 있는
# 이유: "미드나잇"처럼 어두운 배경을 고르면 그 위에 얹는 글자색도 밝게 바꿔줘야
# 읽힌다(예전엔 이걸 앱 전체 다크 테마에 맡겼는데, 밝은 배경 프리셋 + 다크 테마를
# 같이 고르면 단서 글자색이 배경에 묻히는 충돌이 있어서 배경 프리셋 쪽으로
# 일원화함 — Palette 참고). 채우기/비우기색은 칸 위에 항상 고정된 글자색
# (game.gd의 CELL_FILLED_FONT/CELL_WHITE_FONT)을 쓰므로 별도 텍스트 색이
# 필요 없다 — 대신 그 고정 글자색과 대비가 되는 색상만 골라뒀다.

const BACKGROUNDS := [
	{"id": "ivory", "name": "베이직 아이보리", "color": "#F7F3EC", "text_primary": "#2B2A28", "text_secondary": "#5C574A", "clue_fully_used": "#9AA88F"},
	{"id": "warm_beige", "name": "웜 베이지", "color": "#EAE3D3", "text_primary": "#2B2A28", "text_secondary": "#5C574A", "clue_fully_used": "#9AA88F"},
	{"id": "mint_mist", "name": "민트 미스트", "color": "#DCEEE8", "text_primary": "#2B2A28", "text_secondary": "#5C574A", "clue_fully_used": "#7B9E8F"},
	{"id": "blush_pink", "name": "블러쉬 핑크", "color": "#F4E1E8", "text_primary": "#2B2A28", "text_secondary": "#5C574A", "clue_fully_used": "#A88F92"},
	{"id": "midnight", "name": "미드나잇", "color": "#2B2A28", "text_primary": "#F7F3EC", "text_secondary": "#A39C8C", "clue_fully_used": "#7C9A73"},
]

const FILL_COLORS := [
	{"id": "basic_black", "name": "베이직 블랙", "color": "#2B2A28"},
	{"id": "deep_teal", "name": "딥 틸", "color": "#3F6D63"},
	{"id": "brick_red", "name": "브릭 레드", "color": "#8B3A3A"},
	{"id": "terracotta", "name": "테라코타", "color": "#CC6B49"},
	{"id": "slate_navy", "name": "슬레이트 네이비", "color": "#4A4E69"},
]

# 칸 위 클루 숫자 글자색(기본/미확정 칸에만 적용 — 채우기/비우기 칸은 항상
# 고정된 대비색을 쓰므로 여기서 안 건드림). "auto"는 배경 프리셋이 이미 갖고
# 있는 짝지어진 글자색을 그대로 쓴다는 뜻이라 color가 실제로 쓰이진 않고,
# 스와치에 보여줄 대표색으로만 쓰인다.
const FONT_COLORS := [
	{"id": "auto", "name": "배경에 맞춤", "color": "#8A8578"},
	{"id": "charcoal", "name": "차콜", "color": "#2B2A28"},
	{"id": "deep_teal", "name": "딥 틸", "color": "#3F6D63"},
	{"id": "brick_red", "name": "브릭 레드", "color": "#8B3A3A"},
	{"id": "slate_navy", "name": "슬레이트 네이비", "color": "#4A4E69"},
	{"id": "ivory", "name": "아이보리", "color": "#F7F3EC"},
]

const EMPTY_COLORS := [
	{"id": "basic_white", "name": "베이직 화이트", "color": "#FFFFFF"},
	{"id": "ivory", "name": "아이보리", "color": "#F7F3EC"},
	{"id": "sky_mist", "name": "스카이 미스트", "color": "#E8EEF4"},
	{"id": "petal_pink", "name": "페탈 핑크", "color": "#FBEFF3"},
	{"id": "soft_gray", "name": "소프트 그레이", "color": "#EDEDED"},
]

# 프로필 아바타 원 배경색. 이미지 업로드 대신 프리셋 색상만 고르게 해서 서버에
# 이미지를 올리고 받을 필요가 없다(사용자 업로드 콘텐츠 검수 부담도 없음).
const AVATAR_COLORS := [
	{"id": "sand", "name": "샌드", "color": "#EAE3D3", "font": "#2B2A28"},
	{"id": "terracotta", "name": "테라코타", "color": "#CC6B49", "font": "#FAFAF8"},
	{"id": "sage", "name": "세이지", "color": "#9AA88F", "font": "#2B2A28"},
	{"id": "sky", "name": "스카이", "color": "#7FA8C9", "font": "#FAFAF8"},
	{"id": "plum", "name": "플럼", "color": "#8E6B8E", "font": "#FAFAF8"},
	{"id": "charcoal", "name": "차콜", "color": "#4A463E", "font": "#FAFAF8"},
]

# 실제 폰트 파일은 res://assets/fonts/<file> 에 두면 된다. 파일이 없으면 그냥
# 기본 폰트로 남는다(SettingsManager.apply_font() 참고) — 골라도 아무 일 없는
# 죽은 옵션으로 보이지 않도록, 화면에는 그려두되 실제로 적용은 파일이 있을 때만.
const FONTS := [
	{"id": "default", "name": "기본", "family": "sans", "file": ""},
	{"id": "sans", "name": "산세리프", "family": "sans", "file": "sans.ttf"},
	{"id": "serif", "name": "세리프", "family": "serif", "file": "serif.ttf"},
	{"id": "handwriting", "name": "필기체", "family": "handwriting", "file": "handwriting.ttf"},
]

# 실제 음원 파일은 res://assets/sounds/<file> 에 두면 된다(SettingsManager.
# apply_bgm() 참고).
const BGM_TRACKS := [
	{"id": "none", "name": "끄기", "file": ""},
	{"id": "default", "name": "기본 음악", "file": "bgm.mp3"},
]

static func find(list: Array, id: String) -> Dictionary:
	for item in list:
		if item["id"] == id:
			return item
	return list[0]
