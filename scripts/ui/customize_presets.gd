class_name CustomizePresets
extends RefCounted

# docs/design/Shop.dc.html 목업의 스와치 목록(배경/채우기색/비우기색)을 그대로 옮김.
# id는 SettingsManager에 저장되는 값이라, 화면 표시용 이름/색상 값을 나중에 바꾸더라도
# id만 유지하면 저장된 선택이 깨지지 않는다.
#
# 배경 프리셋마다 text_primary/text_secondary/clue_fully_used/cell_default를 같이
# 갖고 있는 이유: "미드나잇"처럼 어두운 배경을 고르면 그 위에 얹는 글자색도 밝게
# 바꿔줘야 읽힌다(예전엔 이걸 앱 전체 다크 테마에 맡겼는데, 밝은 배경 프리셋 +
# 다크 테마를 같이 고르면 단서 글자색이 배경에 묻히는 충돌이 있어서 배경 프리셋
# 쪽으로 일원화함 — Palette 참고). 채우기/비우기색은 칸 위에 항상 고정된 글자색
# (Palette의 CELL_FILLED_FONT/CELL_WHITE_FONT)을 쓰므로 별도 텍스트 색이
# 필요 없다 — 대신 그 고정 글자색과 대비가 되는 색상만 골라뒀다.
#
# cell_default(미확정 칸 색)를 배경 프리셋마다 따로 두는 이유: 미확정 칸의 클루
# 숫자는 game.gd의 _refresh_cell()에서 text_primary로 그려지는데, 예전엔 칸 색이
# Palette.cell_default(크림색 #EAE3D3) 하나로 고정이었다. 그래서 어두운 배경
# 프리셋(미드나잇/차콜 로즈)을 고르면 text_primary가 밝은색(#F7F3EC)으로 바뀌면서
# 크림색 칸 위에 밝은 글자가 얹혀 대비 1.16 — 사실상 안 보였다. 이제 어두운
# 배경 프리셋은 미확정 칸도 같이 어둡게 만들어서 대비를 5.6~8.4로 되돌린다.

# "price"가 있는 항목은 픽으로 사야 하는 프리셋이다(backend/shop/src/index.js의
# PIX_ITEM_PRICES와 반드시 같은 id·가격을 써야 함 — 실제 차감은 항상 서버
# 표가 기준이고 여기 price는 화면에 보여주는 용도일 뿐이다). price가 없으면
# 예전부터 있던 무료 프리셋.
#
# "unlocked_by"가 있는 항목은 낱개로 팔지 않고 THEMES의 그 테마를 사야 열리는
# 색이다(테마 하나에 색 4개가 딸려온다 — docs/pricing.xlsx의 "특수 텍스쳐" 등급).
# 낱개 구매(price)와 달리 소유 판정은 테마 id로 한다 — 서버 owned_items에는
# 테마 id 하나만 기록되고 색 id는 따로 팔지 않는다.
const BACKGROUNDS := [
	{"id": "ivory", "name": "베이직 아이보리", "color": "#F7F3EC", "text_primary": "#2B2A28", "text_secondary": "#5C574A", "clue_fully_used": "#9AA88F", "cell_default": "#EAE3D3"},
	{"id": "warm_beige", "name": "웜 베이지", "color": "#EAE3D3", "text_primary": "#2B2A28", "text_secondary": "#5C574A", "clue_fully_used": "#9AA88F", "cell_default": "#EAE3D3"},
	{"id": "mint_mist", "name": "민트 미스트", "color": "#DCEEE8", "text_primary": "#2B2A28", "text_secondary": "#5C574A", "clue_fully_used": "#7B9E8F", "cell_default": "#EAE3D3"},
	{"id": "blush_pink", "name": "블러쉬 핑크", "color": "#F4E1E8", "text_primary": "#2B2A28", "text_secondary": "#5C574A", "clue_fully_used": "#A88F92", "cell_default": "#EAE3D3"},
	{"id": "midnight", "name": "미드나잇", "color": "#2B2A28", "text_primary": "#F7F3EC", "text_secondary": "#6E6A60", "clue_fully_used": "#7C9A73", "cell_default": "#4A4740"},
	{"id": "color_bg_lavender_mist", "name": "라벤더 미스트", "color": "#E6E0F0", "text_primary": "#2B2A28", "text_secondary": "#5C574A", "clue_fully_used": "#9C8FAE", "cell_default": "#EAE3D3", "price": 80},
	{"id": "color_bg_charcoal_rose", "name": "차콜 로즈", "color": "#4A3540", "text_primary": "#F7F3EC", "text_secondary": "#6B5560", "clue_fully_used": "#8F6B7A", "cell_default": "#6B505C", "price": 80},
	{"id": "bg_wood", "name": "월넛", "color": "#40261A", "text_primary": "#F5EDE2", "text_secondary": "#6B5540", "clue_fully_used": "#B08F6E", "cell_default": "#5A4032", "unlocked_by": "theme_wood",
		"texture": "res://assets/themes/wood.jpg", "thumb": "res://assets/themes/thumb/wood.jpg"},
	{"id": "bg_leaf", "name": "세이지 리프", "color": "#E3EDD9", "text_primary": "#22301F", "text_secondary": "#4B5C42", "clue_fully_used": "#8FA87E", "cell_default": "#EAE3D3", "unlocked_by": "theme_leaf",
		"texture": "res://assets/themes/leaf.jpg", "thumb": "res://assets/themes/thumb/leaf.jpg"},
	{"id": "bg_water", "name": "쉘로우", "color": "#9AB9C9", "text_primary": "#12242E", "text_secondary": "#3E5765", "clue_fully_used": "#5E8AA3", "cell_default": "#DCE9F0", "unlocked_by": "theme_water",
		"texture": "res://assets/themes/water.jpg", "thumb": "res://assets/themes/thumb/water.jpg"},
	{"id": "bg_metal", "name": "건메탈", "color": "#3E3E3E", "text_primary": "#EDEFF1", "text_secondary": "#4A5158", "clue_fully_used": "#7E9AA6", "cell_default": "#5A6068", "unlocked_by": "theme_metal",
		"texture": "res://assets/themes/metal.jpg", "thumb": "res://assets/themes/thumb/metal.jpg"},
	{"id": "bg_marble", "name": "카라라", "color": "#ECEDEA", "text_primary": "#1F2A2A", "text_secondary": "#4E5A58", "clue_fully_used": "#9AAAA6", "cell_default": "#E6E6E2", "unlocked_by": "theme_marble",
		"texture": "res://assets/themes/marble.jpg", "thumb": "res://assets/themes/thumb/marble.jpg"},
	{"id": "bg_cherry", "name": "사쿠라", "color": "#F6E3EA", "text_primary": "#3A1F2B", "text_secondary": "#6B4A57", "clue_fully_used": "#B08A99", "cell_default": "#F1E4E8", "unlocked_by": "theme_cherry",
		"texture": "res://assets/themes/cherry.jpg", "thumb": "res://assets/themes/thumb/cherry.jpg"},
	{"id": "bg_sky", "name": "뭉게구름", "color": "#CFE3F3", "text_primary": "#10273D", "text_secondary": "#3F5A73", "clue_fully_used": "#7E9DB8", "cell_default": "#E3EDF5", "unlocked_by": "theme_sky",
		"texture": "res://assets/themes/sky.jpg", "thumb": "res://assets/themes/thumb/sky.jpg"},
	{"id": "bg_sand", "name": "듄", "color": "#EADFCB", "text_primary": "#3A2E1C", "text_secondary": "#6A5A40", "clue_fully_used": "#B3A07C", "cell_default": "#EFE6D6", "unlocked_by": "theme_sand",
		"texture": "res://assets/themes/sand.jpg", "thumb": "res://assets/themes/thumb/sand.jpg"},
	{"id": "bg_snow", "name": "첫눈", "color": "#E6EEF3", "text_primary": "#1B2B38", "text_secondary": "#4A5D6C", "clue_fully_used": "#93A8B8", "cell_default": "#E9EFF3", "unlocked_by": "theme_snow",
		"texture": "res://assets/themes/snow.jpg", "thumb": "res://assets/themes/thumb/snow.jpg"},
	{"id": "bg_night", "name": "은하수", "color": "#141A2E", "text_primary": "#EEF0FA", "text_secondary": "#5C6488", "clue_fully_used": "#7F8BC0", "cell_default": "#2A3150", "unlocked_by": "theme_night",
		"texture": "res://assets/themes/night.jpg", "thumb": "res://assets/themes/thumb/night.jpg"},
	{"id": "bg_slate", "name": "블랙 슬레이트", "color": "#2A2C2E", "text_primary": "#ECEDEE", "text_secondary": "#5A5E62", "clue_fully_used": "#8A9AA0", "cell_default": "#45494D", "unlocked_by": "theme_slate",
		"texture": "res://assets/themes/slate.jpg", "thumb": "res://assets/themes/thumb/slate.jpg"},
]

const FILL_COLORS := [
	{"id": "basic_black", "name": "베이직 블랙", "color": "#2B2A28"},
	{"id": "deep_teal", "name": "딥 틸", "color": "#3F6D63"},
	{"id": "brick_red", "name": "브릭 레드", "color": "#8B3A3A"},
	{"id": "terracotta", "name": "테라코타", "color": "#B05537"},
	{"id": "slate_navy", "name": "슬레이트 네이비", "color": "#4A4E69"},
	{"id": "color_fill_forest", "name": "포레스트", "color": "#2D4A35", "price": 80},
	{"id": "color_fill_burgundy", "name": "버건디", "color": "#5C2A3A", "price": 80},
	{"id": "fill_wood", "name": "다크 월넛", "color": "#2E1A10", "unlocked_by": "theme_wood"},
	{"id": "fill_leaf", "name": "포레스트 리프", "color": "#3E6B3A", "unlocked_by": "theme_leaf"},
	{"id": "fill_water", "name": "딥 워터", "color": "#23485F", "unlocked_by": "theme_water"},
	{"id": "fill_metal", "name": "건메탈", "color": "#17191C", "unlocked_by": "theme_metal"},
	{"id": "fill_marble", "name": "베르데 베인", "color": "#2F3E3C", "unlocked_by": "theme_marble"},
	{"id": "fill_cherry", "name": "딥 로즈", "color": "#8C3B5A", "unlocked_by": "theme_cherry"},
	{"id": "fill_sky", "name": "코발트", "color": "#1F4E79", "unlocked_by": "theme_sky"},
	{"id": "fill_sand", "name": "오커", "color": "#7A5A2E", "unlocked_by": "theme_sand"},
	{"id": "fill_snow", "name": "윈터 블루", "color": "#2E4A62", "unlocked_by": "theme_snow"},
	{"id": "fill_night", "name": "미드나잇 블루", "color": "#0B0F1E", "unlocked_by": "theme_night"},
	{"id": "fill_slate", "name": "흑요석", "color": "#121314", "unlocked_by": "theme_slate"},
]

# 칸 위 클루 숫자 글자색(기본/미확정 칸에만 적용 — 채우기/비우기 칸은 항상
# 고정된 대비색을 쓰므로 여기서 안 건드림). "auto"는 배경 프리셋이 이미 갖고
# 있는 짝지어진 글자색을 그대로 쓴다는 뜻이라 color가 실제로 쓰이진 않고,
# 스와치에 보여줄 대표색으로만 쓰인다.
#
# 주의: 여기서 고른 색은 배경 프리셋의 cell_default(미확정 칸 색) 위에 얹힌다.
# 밝은 글자색(아이보리/실버)은 어두운 배경 프리셋과 짝지을 때만 읽히므로,
# "auto"로 두는 편이 거의 항상 안전하다.
const FONT_COLORS := [
	{"id": "auto", "name": "배경에 맞춤", "color": "#8A8578"},
	{"id": "charcoal", "name": "차콜", "color": "#2B2A28"},
	{"id": "deep_teal", "name": "딥 틸", "color": "#3F6D63"},
	{"id": "brick_red", "name": "브릭 레드", "color": "#8B3A3A"},
	{"id": "slate_navy", "name": "슬레이트 네이비", "color": "#4A4E69"},
	{"id": "ivory", "name": "아이보리", "color": "#F7F3EC"},
	{"id": "color_font_forest", "name": "포레스트", "color": "#2D4A35", "price": 60},
	{"id": "color_font_burgundy", "name": "버건디", "color": "#5C2A3A", "price": 60},
	{"id": "font_wood", "name": "월넛 크림", "color": "#E8D9C4", "unlocked_by": "theme_wood"},
	{"id": "font_leaf", "name": "포레스트 리프", "color": "#3E6B3A", "unlocked_by": "theme_leaf"},
	{"id": "font_water", "name": "딥 워터", "color": "#23485F", "unlocked_by": "theme_water"},
	{"id": "font_metal", "name": "실버", "color": "#E8EBEE", "unlocked_by": "theme_metal"},
	{"id": "font_marble", "name": "베르데", "color": "#2F4A47", "unlocked_by": "theme_marble"},
	{"id": "font_cherry", "name": "딥 로즈", "color": "#8C3B5A", "unlocked_by": "theme_cherry"},
	{"id": "font_sky", "name": "코발트", "color": "#1F4E79", "unlocked_by": "theme_sky"},
	{"id": "font_sand", "name": "오커", "color": "#7A5A2E", "unlocked_by": "theme_sand"},
	{"id": "font_snow", "name": "윈터 블루", "color": "#2E4A62", "unlocked_by": "theme_snow"},
	{"id": "font_night", "name": "별빛", "color": "#E4E7F7", "unlocked_by": "theme_night"},
	{"id": "font_slate", "name": "분필", "color": "#E3E5E7", "unlocked_by": "theme_slate"},
]

const EMPTY_COLORS := [
	{"id": "basic_white", "name": "베이직 화이트", "color": "#FFFFFF"},
	{"id": "ivory", "name": "아이보리", "color": "#F7F3EC"},
	{"id": "sky_mist", "name": "스카이 미스트", "color": "#E8EEF4"},
	{"id": "petal_pink", "name": "페탈 핑크", "color": "#FBEFF3"},
	{"id": "soft_gray", "name": "소프트 그레이", "color": "#EDEDED"},
	{"id": "color_empty_mint_cream", "name": "민트 크림", "color": "#E3F2ED", "price": 60},
	{"id": "color_empty_lilac", "name": "라일락", "color": "#EDE3F2", "price": 60},
	{"id": "empty_wood", "name": "버치", "color": "#EFE3D2", "unlocked_by": "theme_wood"},
	{"id": "empty_leaf", "name": "라이트 리프", "color": "#F3F8EE", "unlocked_by": "theme_leaf"},
	{"id": "empty_water", "name": "폼", "color": "#F2F8FB", "unlocked_by": "theme_water"},
	{"id": "empty_metal", "name": "브러시드", "color": "#C7CDD4", "unlocked_by": "theme_metal"},
	{"id": "empty_marble", "name": "카라라 화이트", "color": "#FAFAF8", "unlocked_by": "theme_marble"},
	{"id": "empty_cherry", "name": "꽃잎", "color": "#FFF5F8", "unlocked_by": "theme_cherry"},
	{"id": "empty_sky", "name": "구름", "color": "#F5FAFF", "unlocked_by": "theme_sky"},
	{"id": "empty_sand", "name": "샌드 화이트", "color": "#FBF6EC", "unlocked_by": "theme_sand"},
	{"id": "empty_snow", "name": "파우더", "color": "#F7FBFD", "unlocked_by": "theme_snow"},
	{"id": "empty_night", "name": "문라이트", "color": "#C9CFE6", "unlocked_by": "theme_night"},
	{"id": "empty_slate", "name": "애시", "color": "#D3D6D9", "unlocked_by": "theme_slate"},
]

# 테마 = 배경/채우기색/비우기색/글자색 4개를 한 번에 세팅하는 묶음. 저장된
# 스킨(SettingsManager.saved_skins)과 필드가 완전히 같아서, 꾸미기 화면의
# "테마" 팝업에서 기본 제공 테마와 내 스킨을 한 목록으로 같이 보여준다.
#
# price가 있는 테마는 docs/pricing.xlsx의 "특수 텍스쳐" 등급이다 — 시트는 800픽이지만
# 2026-10-05 소유자 결정으로 사진 테마 11종 전부 1000픽. 사면
# 서버 owned_items에 테마 id가 기록되고, 그 테마가 unlocked_by로 잠가둔 색
# 4개가 개별 색 목록에서도 같이 열린다(낱개 60~80픽 × 4 = 240~320픽이지만,
# 이 색들은 낱개로는 아예 안 파는 전용색이다).
#
# 사진 테마는 배경 프리셋에 "texture"(게임 화면 배경 전체에 깔리는 사진)와
# "thumb"(꾸미기 타일/팝업용 160x160 정사각 축소본)를 갖는다. 둘 다
# tools/bake_theme.py로 굽는다(글자색과의 대비를 저장본에서 검증). 파일이 없으면
# 폰트/BGM과 같은 방식으로 조용히 평면 색상으로 남는다.
#
# 텍스처는 칸(cell)에는 쓰지 않는다. 칸 위 클루 숫자는 고정 글자색
# (Palette.CELL_FILLED_FONT / CELL_WHITE_FONT)으로 그려지는데, 사진은 픽셀마다
# 밝기가 달라서 대비를 보장할 수 없다. 게다가 StyleBoxTexture에는 코너 반경이
# 없어서 지금의 둥근 칸 모양도 잃는다. **칸에 텍스처를 넣지 말 것.**
const THEMES := [
	{"id": "theme_classic", "name": "클래식", "icon": "◻",
	 "board_background_id": "ivory", "fill_color_id": "basic_black", "empty_color_id": "basic_white", "font_color_id": "auto"},
	{"id": "theme_warm", "name": "웜 베이지", "icon": "▨",
	 "board_background_id": "warm_beige", "fill_color_id": "brick_red", "empty_color_id": "ivory", "font_color_id": "auto"},
	{"id": "theme_mint", "name": "민트", "icon": "◈",
	 "board_background_id": "mint_mist", "fill_color_id": "deep_teal", "empty_color_id": "sky_mist", "font_color_id": "auto"},
	{"id": "theme_midnight", "name": "미드나잇", "icon": "◆",
	 "board_background_id": "midnight", "fill_color_id": "basic_black", "empty_color_id": "basic_white", "font_color_id": "auto"},
	{"id": "theme_wood", "name": "나무", "icon": "🪵", "price": 1000,
	 "board_background_id": "bg_wood", "fill_color_id": "fill_wood", "empty_color_id": "empty_wood", "font_color_id": "auto"},
	{"id": "theme_leaf", "name": "나뭇잎", "icon": "🍃", "price": 1000,
	 "board_background_id": "bg_leaf", "fill_color_id": "fill_leaf", "empty_color_id": "empty_leaf", "font_color_id": "auto"},
	{"id": "theme_water", "name": "물", "icon": "💧", "price": 1000,
	 "board_background_id": "bg_water", "fill_color_id": "fill_water", "empty_color_id": "empty_water", "font_color_id": "auto"},
	{"id": "theme_metal", "name": "메탈", "icon": "⚙", "price": 1000,
	 "board_background_id": "bg_metal", "fill_color_id": "fill_metal", "empty_color_id": "empty_metal", "font_color_id": "auto"},
	{"id": "theme_marble", "name": "대리석", "icon": "🏛", "price": 1000,
	 "board_background_id": "bg_marble", "fill_color_id": "fill_marble", "empty_color_id": "empty_marble", "font_color_id": "auto"},
	{"id": "theme_cherry", "name": "벚꽃", "icon": "🌸", "price": 1000,
	 "board_background_id": "bg_cherry", "fill_color_id": "fill_cherry", "empty_color_id": "empty_cherry", "font_color_id": "auto"},
	{"id": "theme_sky", "name": "하늘", "icon": "☁", "price": 1000,
	 "board_background_id": "bg_sky", "fill_color_id": "fill_sky", "empty_color_id": "empty_sky", "font_color_id": "auto"},
	{"id": "theme_sand", "name": "모래", "icon": "🏜", "price": 1000,
	 "board_background_id": "bg_sand", "fill_color_id": "fill_sand", "empty_color_id": "empty_sand", "font_color_id": "auto"},
	{"id": "theme_snow", "name": "설원", "icon": "❄", "price": 1000,
	 "board_background_id": "bg_snow", "fill_color_id": "fill_snow", "empty_color_id": "empty_snow", "font_color_id": "auto"},
	{"id": "theme_night", "name": "밤하늘", "icon": "🌙", "price": 1000,
	 "board_background_id": "bg_night", "fill_color_id": "fill_night", "empty_color_id": "empty_night", "font_color_id": "auto"},
	{"id": "theme_slate", "name": "슬레이트", "icon": "🪨", "price": 1000,
	 "board_background_id": "bg_slate", "fill_color_id": "fill_slate", "empty_color_id": "empty_slate", "font_color_id": "auto"},
]

# 프로필 아바타 원 배경색. 이미지 업로드 대신 프리셋 색상만 고르게 해서 서버에
# 이미지를 올리고 받을 필요가 없다(사용자 업로드 콘텐츠 검수 부담도 없음).
const AVATAR_COLORS := [
	{"id": "sand", "name": "샌드", "color": "#EAE3D3", "font": "#2B2A28"},
	{"id": "terracotta", "name": "테라코타", "color": "#B05537", "font": "#FAFAF8"},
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
# 음원은 전부 Classicals.de / Musopen Kickstarter 녹음(CC PDM 1.0, 저작권 없음)이다.
# 곡을 추가할 땐 **작곡가가 아니라 녹음의 권리**를 확인할 것 — 클래식은 악보가
# 퍼블릭 도메인이어도 연주 녹음에는 별도 저작인접권이 붙고, 그 보호 기간은
# 배포 국가마다 다르다(EU·한국과 미국의 결론이 갈린다).
# 출처와 관할별 차이는 THIRD_PARTY_NOTICES.md에 정리해뒀다.
const BGM_TRACKS := [
	{"id": "none", "name": "끄기", "file": ""},
	{"id": "nocturne", "name": "녹턴", "file": "nocturne.mp3"},
	{"id": "moonlight", "name": "월광 3악장", "file": "moonlight.mp3"},
]

# 게임 화면 힌트 버튼의 이름/가격 표시용. 실제 차감 금액은 항상 서버
# (backend/shop/src/index.js의 HINT_PRICES)가 정한다 — 여기 값은 화면에
# 보여주는 용도일 뿐이라 바꾸면 서버 쪽도 반드시 같이 맞춰야 한다.
const HINTS := [
	{"id": "hint_reveal_cell", "name": "한 칸 보기", "desc": "선택한 칸을 정답대로 채워요", "price": 20},
	{"id": "hint_reveal_clue", "name": "단서 하나 보기", "desc": "선택한 단서의 이웃 칸을 전부 채워요", "price": 60},
	{"id": "hint_add_clue", "name": "단서 추가", "desc": "선택한 칸의 숨은 단서를 보여줘요", "price": 40},
]

# 이 프리셋이 지금 쓸 수 있는 상태인지. 낱개 구매 항목(price)은 그 id를 갖고
# 있어야 하고, 테마 전용색(unlocked_by)은 그 테마를 갖고 있어야 한다. 둘 다
# 없으면 예전부터 있던 무료 프리셋이라 항상 열려 있다.
static func is_unlocked(preset: Dictionary, owned_items: Array) -> bool:
	var gate: String = preset.get("unlocked_by", "")
	if gate != "":
		return owned_items.has(gate)
	if int(preset.get("price", 0)) > 0:
		return owned_items.has(preset["id"])
	return true

# 잠긴 프리셋을 탭했을 때 실제로 사야 하는 상품의 id와 가격. 테마 전용색은
# 색이 아니라 그 테마를 사야 한다.
static func purchase_target(preset: Dictionary) -> Dictionary:
	var gate: String = preset.get("unlocked_by", "")
	if gate != "":
		var theme := find(THEMES, gate)
		return {"id": gate, "name": String(theme["name"]) + " 테마", "price": int(theme.get("price", 0))}
	return {"id": preset["id"], "name": preset["name"], "price": int(preset.get("price", 0))}

# 방금 산 코스메틱을 즉시 적용한다("사면 바로 반영" — 안 그러면 사고 나서
# 다시 한 번 눌러 선택해야 해서 "샀는데 왜 안 바뀌지" 하는 순간이 생긴다).
# item_id 접두사로 어느 SettingsManager 필드에 넣을지 정한다 — 새 프리미엄
# 카테고리를 추가하면 이 목록도 같이 늘려야 한다.
static func apply_purchased_item(item_id: String) -> void:
	if item_id.begins_with("theme_"):
		apply_theme(item_id)
		return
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

# 테마 하나를 통째로 적용한다(배경/채우기/비우기/글자색 4개 동시). 저장된
# 스킨을 적용하는 SettingsManager.apply_saved_skin()과 같은 일을 하는데,
# 대상이 사용자가 저장한 조합이 아니라 기본 제공 테마라는 점만 다르다.
static func apply_theme(theme_id: String) -> void:
	var theme := find(THEMES, theme_id)
	SettingsManager.board_background_id = theme["board_background_id"]
	SettingsManager.fill_color_id = theme["fill_color_id"]
	SettingsManager.empty_color_id = theme["empty_color_id"]
	SettingsManager.font_color_id = theme["font_color_id"]
	SettingsManager.save_settings()

# 지금 고른 배경/채우기/비우기/글자색 조합과 정확히 일치하는 테마의 id.
# 없으면 빈 문자열(사용자가 색을 낱개로 섞어놨다는 뜻 — 타일에 "직접 조합"이라고
# 표시한다).
static func current_theme_id() -> String:
	for theme in THEMES:
		if theme["board_background_id"] == SettingsManager.board_background_id \
			and theme["fill_color_id"] == SettingsManager.fill_color_id \
			and theme["empty_color_id"] == SettingsManager.empty_color_id \
			and theme["font_color_id"] == SettingsManager.font_color_id:
			return theme["id"]
	return ""

static func find(list: Array, id: String) -> Dictionary:
	for item in list:
		if item["id"] == id:
			return item
	return list[0]
