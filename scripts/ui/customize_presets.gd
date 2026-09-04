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

# "price"가 있는 항목은 픽으로 사야 하는 프리셋이다(backend/shop/src/index.js의
# PIX_ITEM_PRICES와 반드시 같은 id·가격을 써야 함 — 실제 차감은 항상 서버
# 표가 기준이고 여기 price는 화면에 보여주는 용도일 뿐이다). price가 없으면
# 예전부터 있던 무료 프리셋.
const BACKGROUNDS := [
	{"id": "ivory", "name": "베이직 아이보리", "color": "#F7F3EC", "text_primary": "#2B2A28", "text_secondary": "#5C574A", "clue_fully_used": "#9AA88F"},
	{"id": "warm_beige", "name": "웜 베이지", "color": "#EAE3D3", "text_primary": "#2B2A28", "text_secondary": "#5C574A", "clue_fully_used": "#9AA88F"},
	{"id": "mint_mist", "name": "민트 미스트", "color": "#DCEEE8", "text_primary": "#2B2A28", "text_secondary": "#5C574A", "clue_fully_used": "#7B9E8F"},
	{"id": "blush_pink", "name": "블러쉬 핑크", "color": "#F4E1E8", "text_primary": "#2B2A28", "text_secondary": "#5C574A", "clue_fully_used": "#A88F92"},
	{"id": "midnight", "name": "미드나잇", "color": "#2B2A28", "text_primary": "#F7F3EC", "text_secondary": "#A39C8C", "clue_fully_used": "#7C9A73"},
	{"id": "color_bg_lavender_mist", "name": "라벤더 미스트", "color": "#E6E0F0", "text_primary": "#2B2A28", "text_secondary": "#5C574A", "clue_fully_used": "#9C8FAE", "price": 80},
	{"id": "color_bg_charcoal_rose", "name": "차콜 로즈", "color": "#4A3540", "text_primary": "#F7F3EC", "text_secondary": "#B39CA8", "clue_fully_used": "#8F6B7A", "price": 80},
]

const FILL_COLORS := [
	{"id": "basic_black", "name": "베이직 블랙", "color": "#2B2A28"},
	{"id": "deep_teal", "name": "딥 틸", "color": "#3F6D63"},
	{"id": "brick_red", "name": "브릭 레드", "color": "#8B3A3A"},
	{"id": "terracotta", "name": "테라코타", "color": "#CC6B49"},
	{"id": "slate_navy", "name": "슬레이트 네이비", "color": "#4A4E69"},
	{"id": "color_fill_forest", "name": "포레스트", "color": "#2D4A35", "price": 80},
	{"id": "color_fill_burgundy", "name": "버건디", "color": "#5C2A3A", "price": 80},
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
	{"id": "color_font_forest", "name": "포레스트", "color": "#2D4A35", "price": 60},
	{"id": "color_font_burgundy", "name": "버건디", "color": "#5C2A3A", "price": 60},
]

const EMPTY_COLORS := [
	{"id": "basic_white", "name": "베이직 화이트", "color": "#FFFFFF"},
	{"id": "ivory", "name": "아이보리", "color": "#F7F3EC"},
	{"id": "sky_mist", "name": "스카이 미스트", "color": "#E8EEF4"},
	{"id": "petal_pink", "name": "페탈 핑크", "color": "#FBEFF3"},
	{"id": "soft_gray", "name": "소프트 그레이", "color": "#EDEDED"},
	{"id": "color_empty_mint_cream", "name": "민트 크림", "color": "#E3F2ED", "price": 60},
	{"id": "color_empty_lilac", "name": "라일락", "color": "#EDE3F2", "price": 60},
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

# 프로필 아바타에 표시할 아이콘. "none"(기본, 무료)이면 예전처럼 닉네임 첫
# 글자를 보여주고, 그 외를 고르면 그 글자 대신 이모지 하나가 표시된다(글자와
# 이모지를 같이 보여주지 않음 — main.gd의 _avatar_display() 참고). 전부
# 이모지 문자라 이미지 에셋이나 서버 업로드가 필요 없다(AVATAR_COLORS와 같은
# 이유). "none"에는 price가 없다 — 이미 갖고 있는 기본값이라 살 필요가 없음.
const AVATAR_ICONS := [
	{"id": "none", "name": "기본(이니셜)", "icon": ""},
	{"id": "avatar_icon_cat", "name": "고양이", "icon": "🐱", "price": 50},
	{"id": "avatar_icon_fox", "name": "여우", "icon": "🦊", "price": 50},
	{"id": "avatar_icon_panda", "name": "판다", "icon": "🐼", "price": 50},
	{"id": "avatar_icon_owl", "name": "부엉이", "icon": "🦉", "price": 50},
	{"id": "avatar_icon_penguin", "name": "펭귄", "icon": "🐧", "price": 50},
	{"id": "avatar_icon_lion", "name": "사자", "icon": "🦁", "price": 50},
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

# 게임 화면 힌트 버튼의 이름/가격 표시용. 실제 차감 금액은 항상 서버
# (backend/shop/src/index.js의 HINT_PRICES)가 정한다 — 여기 값은 화면에
# 보여주는 용도일 뿐이라 바꾸면 서버 쪽도 반드시 같이 맞춰야 한다.
const HINTS := [
	{"id": "hint_reveal_cell", "name": "한 칸 보기", "desc": "선택한 칸을 정답대로 채워요", "price": 20},
	{"id": "hint_reveal_clue", "name": "단서 하나 보기", "desc": "선택한 단서의 이웃 칸을 전부 채워요", "price": 60},
	{"id": "hint_add_clue", "name": "단서 추가", "desc": "선택한 칸의 숨은 단서를 보여줘요", "price": 40},
]

# 방금 산 코스메틱을 즉시 적용한다("사면 바로 반영" — 안 그러면 사고 나서
# 다시 한 번 눌러 선택해야 해서 "샀는데 왜 안 바뀌지" 하는 순간이 생긴다).
# item_id 접두사로 어느 SettingsManager 필드에 넣을지 정한다 — 새 프리미엄
# 카테고리를 추가하면 이 목록도 같이 늘려야 한다.
static func apply_purchased_item(item_id: String) -> void:
	if item_id.begins_with("color_bg_"):
		SettingsManager.board_background_id = item_id
	elif item_id.begins_with("color_fill_"):
		SettingsManager.fill_color_id = item_id
	elif item_id.begins_with("color_empty_"):
		SettingsManager.empty_color_id = item_id
	elif item_id.begins_with("color_font_"):
		SettingsManager.font_color_id = item_id
	elif item_id.begins_with("avatar_icon_"):
		SettingsManager.avatar_icon_id = item_id
	SettingsManager.save_settings()

static func find(list: Array, id: String) -> Dictionary:
	for item in list:
		if item["id"] == id:
			return item
	return list[0]
