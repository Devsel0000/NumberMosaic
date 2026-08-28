extends Control

# main.gd/settings.gd/customize.gd와 같은 방식(코드로 전체 조립 + 상태 바뀌면
# 통째로 다시 그림)으로 작성. docs/design/Shop.dc.html 목업 기준.
#
# "단품" 탭의 스와치는 결제 없이 바로 적용된다(꾸미기 화면과 똑같은 무료 프리셋을
# 여기서도 보고 바로 적용할 수 있게 한 것 — 값은 SettingsManager에 그대로 저장).
# "패키지"/"재화구매" 탭은 실제 결제 백엔드가 없어서, "구매"를 눌러도 결제가
# 일어나지 않고 준비 중이라는 토스트만 뜬다 — 안 되는 걸 되는 척하지 않기 위함.

const MAIN_SCENE := "res://scenes/Main.tscn"
const CUSTOMIZE_SCENE := "res://scenes/Customize.tscn"
const SETTINGS_SCENE := "res://scenes/Settings.tscn"
const SWATCH_SIZE := 44
const TOAST_SECONDS := 1.6

const TABS := [
	{"id": "single", "label": "단품"},
	{"id": "package", "label": "패키지"},
	{"id": "currency", "label": "재화구매"},
]

# docs/design/Shop.dc.html의 예시 데이터를 그대로 옮김. 실제 결제가 없으므로
# "구매"는 전부 준비 중 토스트로 이어진다.
# "sku"는 Play Console에 등록할 관리형 상품 ID(아직 미등록 — backend/shop/README.md
# 참고). IAPManager가 실제 플러그인으로 연동되기 전까진 눌러도 항상 "이용 불가"로
# 끝난다.
const BUNDLES := [
	{"name": "선셋 테마", "desc": "배경 + 채우기색 + 비우기색", "bg": "#F6C79B", "fill": "#2B2A28", "empty": "#FFF7EE", "badge": "25% 할인", "original": "6,600원", "price": "4,900원", "sku": "bundle_sunset"},
	{"name": "딥씨 테마", "desc": "배경 + 채우기색 + 비우기색", "bg": "#1F3A5C", "fill": "#E8836B", "empty": "#D6F0EA", "badge": "", "original": "", "price": "4,900원", "sku": "bundle_deepsea"},
	{"name": "모노크롬 테마", "desc": "배경 + 채우기색 + 비우기색", "bg": "#3A3A3A", "fill": "#FFFFFF", "empty": "#BFBFBF", "badge": "", "original": "", "price": "3,900원", "sku": "bundle_monochrome"},
	{"name": "체리블라썸 테마", "desc": "배경 + 채우기색 + 비우기색", "bg": "#F6DCE4", "fill": "#7A2E3A", "empty": "#FFF9FA", "badge": "NEW", "original": "", "price": "4,900원", "sku": "bundle_cherryblossom"},
]

# pricing.xlsx의 "유료 픽 구매" 표 그대로 — backend/shop/src/index.js의
# PIX_AMOUNTS와 반드시 맞춰야 한다.
const PIX_PACKS := [
	{"amount": "100 픽", "price": "1,100원", "popular": false, "sku": "pix_100"},
	{"amount": "400 픽", "price": "3,300원", "popular": true, "sku": "pix_400"},
	{"amount": "800 픽", "price": "5,500원", "popular": false, "sku": "pix_800"},
	{"amount": "2,000 픽", "price": "10,000원", "popular": false, "sku": "pix_2000"},
]

var _colors: Dictionary
var _tab: String = "single"
# -1이면 "아직 안 불러옴"(잔액 표시 자리 자체를 숨김) — ShopClient가 배포 안
# 됐거나 요청이 실패해도 "0픽"이라고 거짓으로 보여주지 않기 위함.
var _pix_balance: int = -1

func _ready() -> void:
	IAPManager.purchase_succeeded.connect(_on_purchase_succeeded)
	IAPManager.purchase_failed.connect(_on_purchase_failed)
	ShopClient.balance_fetched.connect(_on_balance_fetched)
	ShopClient.reward_claimed.connect(_on_reward_claimed)
	ShopClient.purchase_verified.connect(_on_purchase_verified)
	AdManager.ad_watch_finished.connect(_on_ad_watch_finished)
	AdManager.ad_watch_failed.connect(_on_ad_watch_failed)
	ShopClient.fetch_balance(SettingsManager.uid)
	_refresh()

func _refresh() -> void:
	for child in get_children():
		child.queue_free()
	_colors = Palette.current()
	_build_ui()

func _build_ui() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0

	var background := ColorRect.new()
	background.color = _colors.bg_base
	background.anchor_right = 1.0
	background.anchor_bottom = 1.0
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var root := VBoxContainer.new()
	root.anchor_right = 1.0
	root.anchor_bottom = 1.0
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	root.add_child(_build_top_bar())
	root.add_child(_build_tab_bar())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)

	match _tab:
		"single":
			margin.add_child(_build_single_tab())
		"package":
			margin.add_child(_build_package_tab())
		_:
			margin.add_child(_build_currency_tab())

	# 뒤로가기 버튼 대신, 다른 화면과 같은 하단 탭바를 둔다. 상점은 그 자체로는
	# 탭이 아니라서(꾸미기 화면 안의 링크로 들어옴) "꾸미기"를 활성으로 표시한다.
	root.add_child(UIKit.build_bottom_tab_bar(_colors, "customize", _on_customize_pressed, _on_back_pressed, _on_settings_pressed))

func _build_top_bar() -> MarginContainer:
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 20)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 8)

	var row := HBoxContainer.new()
	margin.add_child(row)

	var title := UIKit.styled_label("상점", _colors.text_primary, 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)

	# 잔액을 아직 못 받아왔으면(백엔드 미배포 포함) 자리 자체를 안 보여준다 —
	# "0픽"이라고 거짓으로 보여주지 않기 위함.
	if _pix_balance >= 0:
		var balance_row := HBoxContainer.new()
		balance_row.add_theme_constant_override("separation", 4)
		balance_row.add_child(UIKit.styled_label("◆", _colors.accent, 16))
		balance_row.add_child(UIKit.styled_label(str(_pix_balance), _colors.text_primary, 16))
		row.add_child(balance_row)

	return margin

func _build_tab_bar() -> MarginContainer:
	var outer_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		outer_margin.add_theme_constant_override(side, 20)
	outer_margin.add_theme_constant_override("margin_bottom", 16)

	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 999))
	outer_margin.add_child(pill)

	var inner_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inner_margin.add_theme_constant_override(side, 4)
	pill.add_child(inner_margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	inner_margin.add_child(row)

	for tab in TABS:
		var active: bool = tab["id"] == _tab
		var button := Button.new()
		button.text = tab["label"]
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0, 36)
		var bg: Color = _colors.accent if active else Color(0, 0, 0, 0)
		var font_color: Color = _colors.text_oninverse if active else _colors.text_secondary
		UIKit.apply_flat_button(button, bg, font_color, 999)
		button.pressed.connect(_on_tab_selected.bind(tab["id"]))
		row.add_child(button)

	return outer_margin

# ---------- 단품 탭 ----------

func _build_single_tab() -> VBoxContainer:
	var vbox := VBoxContainer.new()
	vbox.add_child(UIKit.build_swatch_category(
		_colors, "배경", CustomizePresets.BACKGROUNDS, SettingsManager.board_background_id, _on_background_selected, SWATCH_SIZE
	))
	vbox.add_child(UIKit.build_swatch_category(
		_colors, "채우기색", CustomizePresets.FILL_COLORS, SettingsManager.fill_color_id, _on_fill_selected, SWATCH_SIZE
	))
	vbox.add_child(UIKit.build_swatch_category(
		_colors, "비우기색", CustomizePresets.EMPTY_COLORS, SettingsManager.empty_color_id, _on_empty_selected, SWATCH_SIZE
	))
	vbox.add_child(UIKit.build_font_category(
		_colors, "폰트", CustomizePresets.FONTS, SettingsManager.font_id, _on_font_selected
	))
	vbox.add_child(UIKit.build_bgm_category(
		_colors, "배경음악", CustomizePresets.BGM_TRACKS, SettingsManager.bgm_id, _on_bgm_selected
	))
	return vbox

# ---------- 패키지 탭 ----------

func _build_package_tab() -> VBoxContainer:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	for bundle in BUNDLES:
		vbox.add_child(_build_bundle_card(bundle))
	return vbox

func _build_bundle_card(bundle: Dictionary) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 20))

	var inner_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inner_margin.add_theme_constant_override(side, 16)
	panel.add_child(inner_margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	inner_margin.add_child(row)

	var thumb := VBoxContainer.new()
	thumb.custom_minimum_size = Vector2(56, 56)
	thumb.add_theme_constant_override("separation", 0)
	for color_hex in [bundle["bg"], bundle["fill"], bundle["empty"]]:
		var strip := ColorRect.new()
		strip.color = Color(color_hex)
		strip.size_flags_vertical = Control.SIZE_EXPAND_FILL
		thumb.add_child(strip)
	row.add_child(thumb)

	var text_vbox := VBoxContainer.new()
	text_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_vbox.add_theme_constant_override("separation", 6)
	row.add_child(text_vbox)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 6)
	name_row.add_child(UIKit.styled_label(bundle["name"], _colors.text_primary, 14))
	if bundle["badge"] != "":
		var badge := PanelContainer.new()
		badge.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.accent, 999))
		var badge_margin := MarginContainer.new()
		for side in ["margin_left", "margin_right"]:
			badge_margin.add_theme_constant_override(side, 7)
		for side in ["margin_top", "margin_bottom"]:
			badge_margin.add_theme_constant_override(side, 2)
		badge.add_child(badge_margin)
		badge_margin.add_child(UIKit.styled_label(bundle["badge"], _colors.text_oninverse, 10))
		name_row.add_child(badge)
	text_vbox.add_child(name_row)

	text_vbox.add_child(UIKit.styled_label(bundle["desc"], _colors.text_secondary, 11))

	var price_row := HBoxContainer.new()
	var price_group := HBoxContainer.new()
	price_group.add_theme_constant_override("separation", 6)
	price_group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if bundle["original"] != "":
		var original_label := UIKit.styled_label(bundle["original"], _colors.text_secondary, 11)
		price_group.add_child(original_label)
	price_group.add_child(UIKit.styled_label(bundle["price"], _colors.text_primary, 14))
	price_row.add_child(price_group)

	var buy_button := Button.new()
	buy_button.text = "구매"
	buy_button.focus_mode = Control.FOCUS_NONE
	UIKit.apply_flat_button(buy_button, _colors.accent, _colors.text_oninverse, 999)
	buy_button.pressed.connect(_on_purchase_pressed.bind(bundle["sku"]))
	price_row.add_child(buy_button)
	text_vbox.add_child(price_row)

	return panel

# ---------- 재화구매 탭 ----------

func _build_currency_tab() -> VBoxContainer:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.add_child(_build_watch_ad_card())

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for pack in PIX_PACKS:
		grid.add_child(_build_pix_card(pack))
	vbox.add_child(grid)

	return vbox

# 광고 시청 보상(무료 50픽, 일 최대 2회 — pricing.xlsx 기준)은 AdManager가
# 실제 플러그인으로 연동되기 전까진 항상 "준비 중" 토스트로 끝난다.
func _build_watch_ad_card() -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(0, 56)
	button.focus_mode = Control.FOCUS_NONE
	UIKit.apply_flat_button(button, _colors.bg_surface, _colors.text_primary, 14, _colors.grid_line, 1)
	button.pressed.connect(_on_watch_ad_pressed)

	var inner_margin := MarginContainer.new()
	inner_margin.anchor_right = 1.0
	inner_margin.anchor_bottom = 1.0
	inner_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["margin_left", "margin_right"]:
		inner_margin.add_theme_constant_override(side, 14)
	button.add_child(inner_margin)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	inner_margin.add_child(row)

	var icon_label := UIKit.styled_label("▶", _colors.accent, 15)
	icon_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.pin_default_font(icon_label)
	row.add_child(icon_label)

	var label := UIKit.styled_label("광고 보고 픽 50개 받기 (하루 2회)", _colors.text_primary, 13)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)

	return button

func _build_pix_card(pack: Dictionary) -> Button:
	var button := Button.new()
	button.text = ""
	button.custom_minimum_size = Vector2(0, 110)
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIKit.apply_flat_button(button, _colors.bg_surface, _colors.text_primary, 18)
	button.pressed.connect(_on_purchase_pressed.bind(pack["sku"]))

	var inner_margin := MarginContainer.new()
	inner_margin.anchor_right = 1.0
	inner_margin.anchor_bottom = 1.0
	inner_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inner_margin.add_theme_constant_override(side, 12)
	button.add_child(inner_margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 8)
	inner_margin.add_child(vbox)

	if pack["popular"]:
		var badge_row := HBoxContainer.new()
		badge_row.alignment = BoxContainer.ALIGNMENT_END
		badge_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var badge := PanelContainer.new()
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.accent, 999))
		var badge_margin := MarginContainer.new()
		badge_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for side in ["margin_left", "margin_right"]:
			badge_margin.add_theme_constant_override(side, 7)
		for side in ["margin_top", "margin_bottom"]:
			badge_margin.add_theme_constant_override(side, 2)
		badge.add_child(badge_margin)
		var badge_label := UIKit.styled_label("인기", _colors.text_oninverse, 10)
		badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_margin.add_child(badge_label)
		badge_row.add_child(badge)
		vbox.add_child(badge_row)

	var icon_label := UIKit.styled_label("◆", _colors.accent, 22)
	icon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(icon_label)

	var amount_label := UIKit.styled_label(pack["amount"], _colors.text_primary, 15)
	amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	amount_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(amount_label)

	var price_label := UIKit.styled_label(pack["price"], _colors.text_secondary, 12)
	price_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	price_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(price_label)

	return button

# ---------- 공통 ----------

func _show_toast(text: String) -> void:
	var toast := PanelContainer.new()
	toast.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_inverse, 999))
	toast.anchor_left = 0.5
	toast.anchor_right = 0.5
	toast.anchor_top = 1.0
	toast.anchor_bottom = 1.0
	toast.offset_top = -90
	toast.offset_bottom = -40
	toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 16)
	for side in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 10)
	toast.add_child(margin)
	margin.add_child(UIKit.styled_label(text, _colors.text_oninverse, 12))
	add_child(toast)
	await get_tree().create_timer(TOAST_SECONDS).timeout
	if is_instance_valid(toast):
		toast.queue_free()

func _on_tab_selected(id: String) -> void:
	_tab = id
	_refresh()

func _on_background_selected(id: String) -> void:
	SettingsManager.board_background_id = id
	SettingsManager.save_settings()
	_refresh()

func _on_fill_selected(id: String) -> void:
	SettingsManager.fill_color_id = id
	SettingsManager.save_settings()
	_refresh()

func _on_empty_selected(id: String) -> void:
	SettingsManager.empty_color_id = id
	SettingsManager.save_settings()
	_refresh()

func _on_font_selected(id: String) -> void:
	SettingsManager.font_id = id
	SettingsManager.save_settings()
	SettingsManager.apply_font()
	_refresh()

func _on_bgm_selected(id: String) -> void:
	SettingsManager.bgm_id = id
	SettingsManager.save_settings()
	MusicManager.refresh()
	_refresh()

func _on_purchase_pressed(sku: String) -> void:
	IAPManager.purchase(sku)

# IAPManager가 실제 Play Billing 플러그인으로 연동되면(지금은 스텁이라 항상
# purchase_failed만 나옴) 여기서 받은 purchase_token을 ShopClient로 넘겨서
# 서버 검증 → 픽 지급까지 이어간다.
func _on_purchase_succeeded(sku: String, purchase_token: String) -> void:
	ShopClient.verify_purchase(sku, purchase_token)

func _on_purchase_failed(_sku: String, _reason: String) -> void:
	_show_toast("결제 시스템은 아직 준비 중이에요.")

func _on_purchase_verified(success: bool, balance: int) -> void:
	if success:
		_pix_balance = balance
		_show_toast("구매가 완료됐어요.")
		_refresh()
	else:
		_show_toast("구매 확인에 실패했어요. 잠시 후 다시 시도해주세요.")

func _on_balance_fetched(balance: int) -> void:
	_pix_balance = balance
	_refresh()

func _on_reward_claimed(pix_granted: int, balance: int) -> void:
	if pix_granted > 0:
		_pix_balance = balance
		_refresh()

func _on_watch_ad_pressed() -> void:
	AdManager.add_ad_count(30)
	AdManager.show_rewarded_ad()

# 광고 보상은 클라이언트가 직접 지급하지 않고 AdMob의 SSV 콜백으로만 서버에서
# 지급된다(AdManager.gd 참고) — 여기선 광고를 끝까지 봤다는 것만 확인하고,
# 잠시 뒤 잔액을 다시 조회해서 반영됐는지 확인한다.
func _on_ad_watch_finished() -> void:
	await get_tree().create_timer(3.0).timeout
	ShopClient.fetch_balance(SettingsManager.uid)

func _on_ad_watch_failed(_reason: String) -> void:
	_show_toast("광고 기능은 아직 준비 중이에요.")

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)

func _on_customize_pressed() -> void:
	get_tree().change_scene_to_file(CUSTOMIZE_SCENE)

func _on_settings_pressed() -> void:
	get_tree().change_scene_to_file(SETTINGS_SCENE)
