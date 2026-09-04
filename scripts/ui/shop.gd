extends Control

# main.gd/settings.gd/customize.gd와 같은 방식(코드로 전체 조립 + 상태 바뀌면
# 통째로 다시 그림)으로 작성. docs/design/Shop.dc.html 목업 기준.
#
# "단품" 탭의 무료 스와치는 결제 없이 바로 적용된다(꾸미기 화면과 똑같은 무료
# 프리셋을 여기서도 보고 바로 적용할 수 있게 한 것 — 값은 SettingsManager에
# 그대로 저장). 일부 스와치는 "price"가 있는 프리미엄 항목이라 픽으로 사야
# 하는데, 이건 실제 결제(Play Billing)와 무관하게 지금 갖고 있는 픽 잔액에서
# 바로 차감된다(backend/shop/src/index.js의 POST /purchase-item) — "재화구매"
# 탭에서 산 픽을 실제로 쓸 곳이 여기다.
# "패키지"/"재화구매" 탭은 실제 결제 백엔드가 없어서, "구매"를 눌러도 결제가
# 일어나지 않고 준비 중이라는 토스트만 뜬다 — 안 되는 걸 되는 척하지 않기 위함.
#
# 예전엔 "패키지" 탭에 스와치 테마 번들 4종이 있었는데, 실제로 존재하지 않는
# CustomizePresets 색상값을 참조하고 있어서 구매해도 아무 것도 적용되지 않는
# 죽은 상품이었다(백엔드도 지급을 안 해줌 — purchases 기록만 남기고 끝). 실제
# 완성하는 대신 통째로 뺐다 — 광고 제거만 이 탭에 남긴다.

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

# pricing.xlsx의 "유료 픽 구매" 표 그대로 — backend/shop/src/index.js의
# PIX_AMOUNTS와 반드시 맞춰야 한다.
const PIX_PACKS := [
	{"amount": "100 픽", "price": "1,100원", "popular": false, "sku": "pix_100"},
	{"amount": "400 픽", "price": "3,300원", "popular": true, "sku": "pix_400"},
	{"amount": "800 픽", "price": "5,500원", "popular": false, "sku": "pix_800"},
	{"amount": "2,000 픽", "price": "10,000원", "popular": false, "sku": "pix_2000"},
]

# backend/shop/src/index.js의 AD_REMOVAL_SKU/AD_REMOVAL_DAYS와 반드시 맞춰야 한다.
# 가격은 부가세 포함 3,000원(사업자 확정값).
const AD_REMOVAL_SKU := "ad_removal_30d"
const AD_REMOVAL_PRICE := "3,000원"
const AD_REMOVAL_DAYS := 30

var _colors: Dictionary
var _tab: String = "single"
# -1이면 "아직 안 불러옴"(잔액 표시 자리 자체를 숨김) — ShopClient가 배포 안
# 됐거나 요청이 실패해도 "0픽"이라고 거짓으로 보여주지 않기 위함.
var _pix_balance: int = -1
# 광고 제거 활성 여부/만료 시각(unix seconds). fetch_entitlements()로 받아온다.
var _ad_removed: bool = false
var _ad_removed_until: int = 0
# 픽으로 산 코스메틱 id 목록 — customize.gd와 같은 이유로 화면 진입 시 매번
# 새로 받아온다(로컬 캐시 없음).
var _owned_items: Array = []
# 토스트 전용 레이어. 이 화면은 상태가 바뀔 때마다 자식을 전부 갈아끼우는데,
# 토스트를 화면에 직접 붙이면 띄우자마자 그 다시 그리기에 휩쓸려 사라졌다
# (구매 완료/잔액 갱신 토스트가 사실상 안 보였던 원인). 이 레이어만 남긴다.
var _toast_layer: CanvasLayer

func _ready() -> void:
	_toast_layer = CanvasLayer.new()
	add_child(_toast_layer)
	IAPManager.purchase_succeeded.connect(_on_purchase_succeeded)
	IAPManager.purchase_failed.connect(_on_purchase_failed)
	ShopClient.balance_fetched.connect(_on_balance_fetched)
	ShopClient.entitlements_fetched.connect(_on_entitlements_fetched)
	ShopClient.reward_claimed.connect(_on_reward_claimed)
	ShopClient.purchase_verified.connect(_on_purchase_verified)
	ShopClient.owned_items_fetched.connect(_on_owned_items_fetched)
	ShopClient.item_purchased.connect(_on_item_purchased)
	AdManager.ad_watch_finished.connect(_on_ad_watch_finished)
	AdManager.ad_watch_failed.connect(_on_ad_watch_failed)
	ShopClient.fetch_balance(SettingsManager.uid)
	ShopClient.fetch_entitlements(SettingsManager.uid)
	ShopClient.fetch_owned_items(SettingsManager.uid)
	_refresh()

func _refresh() -> void:
	UIKit.clear_children(self, _toast_layer)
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
		_colors, "배경", CustomizePresets.BACKGROUNDS, SettingsManager.board_background_id, _on_background_selected, SWATCH_SIZE,
		_owned_items, _on_swatch_purchase_requested
	))
	vbox.add_child(UIKit.build_swatch_category(
		_colors, "채우기색", CustomizePresets.FILL_COLORS, SettingsManager.fill_color_id, _on_fill_selected, SWATCH_SIZE,
		_owned_items, _on_swatch_purchase_requested
	))
	vbox.add_child(UIKit.build_swatch_category(
		_colors, "비우기색", CustomizePresets.EMPTY_COLORS, SettingsManager.empty_color_id, _on_empty_selected, SWATCH_SIZE,
		_owned_items, _on_swatch_purchase_requested
	))
	vbox.add_child(UIKit.build_swatch_category(
		_colors, "글자색", CustomizePresets.FONT_COLORS, SettingsManager.font_color_id, _on_font_color_selected, SWATCH_SIZE - 4,
		_owned_items, _on_swatch_purchase_requested
	))
	vbox.add_child(UIKit.build_icon_category(
		_colors, "아바타 아이콘", CustomizePresets.AVATAR_ICONS, SettingsManager.avatar_icon_id, _on_avatar_icon_selected,
		_owned_items, _on_swatch_purchase_requested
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
	vbox.add_child(_build_ad_removal_card())
	return vbox

# 활성 상태면 남은 기간을 보여주고 "연장 구매"로, 아니면 "구매"로 문구만
# 바꾼다 — 둘 다 같은 sku로 IAPManager.purchase()를 부른다. 서버(handleVerifyPurchase)
# 가 이미 활성 상태에서 또 사면 지금부터가 아니라 "만료 시점부터 30일 연장"으로
# 처리해주므로 클라이언트는 버튼 문구만 신경 쓰면 된다.
func _build_ad_removal_card() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 20))

	var inner_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inner_margin.add_theme_constant_override(side, 16)
	panel.add_child(inner_margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	inner_margin.add_child(row)

	var icon_wrap := PanelContainer.new()
	icon_wrap.custom_minimum_size = Vector2(56, 56)
	icon_wrap.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_base, 14))
	var icon_center := CenterContainer.new()
	icon_wrap.add_child(icon_center)
	var icon_label := UIKit.styled_label("✕", _colors.accent, 22)
	UIKit.pin_default_font(icon_label)
	icon_center.add_child(icon_label)
	row.add_child(icon_wrap)

	var text_vbox := VBoxContainer.new()
	text_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_vbox.add_theme_constant_override("separation", 6)
	row.add_child(text_vbox)

	text_vbox.add_child(UIKit.styled_label("광고 제거", _colors.text_primary, 14))

	var desc_text := "%d일간 전면광고가 뜨지 않아요" % AD_REMOVAL_DAYS
	if _ad_removed:
		desc_text = "적용 중 · D-%d" % _days_left(_ad_removed_until)
	text_vbox.add_child(UIKit.styled_label(desc_text, _colors.text_secondary, 11))

	var price_row := HBoxContainer.new()
	var price_label := UIKit.styled_label(AD_REMOVAL_PRICE, _colors.text_primary, 14)
	price_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	price_row.add_child(price_label)

	var buy_button := Button.new()
	buy_button.text = "연장 구매" if _ad_removed else "구매"
	buy_button.focus_mode = Control.FOCUS_NONE
	UIKit.apply_flat_button(buy_button, _colors.accent, _colors.text_oninverse, 999)
	buy_button.pressed.connect(_on_purchase_pressed.bind(AD_REMOVAL_SKU))
	price_row.add_child(buy_button)
	text_vbox.add_child(price_row)

	return panel

func _days_left(expires_at: int) -> int:
	var now := int(Time.get_unix_time_from_system())
	return maxi(0, ceili(float(expires_at - now) / 86400.0))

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
	UIKit.show_toast(_toast_layer, _colors, text, TOAST_SECONDS)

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

func _on_font_color_selected(id: String) -> void:
	SettingsManager.font_color_id = id
	SettingsManager.save_settings()
	_refresh()

func _on_avatar_icon_selected(id: String) -> void:
	SettingsManager.avatar_icon_id = id
	SettingsManager.save_settings()
	_refresh()

# 아직 못 산 프리미엄 색상/아이콘 스와치를 탭했을 때. price는 토스트 문구용일
# 뿐 실제로 서버에 보내지 않는다 — 얼마를 깎을지는 항상 서버(PIX_ITEM_PRICES)
# 가 정한다.
func _on_swatch_purchase_requested(item_id: String, _price: int) -> void:
	ShopClient.purchase_item(item_id)

func _on_owned_items_fetched(items: Array) -> void:
	_owned_items = items
	_refresh()

func _on_item_purchased(success: bool, item_id: String, already_owned: bool, balance: int) -> void:
	if not success:
		_show_toast("픽이 부족하거나 구매에 실패했어요.")
		return
	_pix_balance = balance
	if not already_owned and not _owned_items.has(item_id):
		_owned_items.append(item_id)
		CustomizePresets.apply_purchased_item(item_id)
		_show_toast("구매했어요!")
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
		# 광고 제거를 샀다면 balance는 안 바뀌지만(픽을 안 주는 상품) 만료일은
		# 바뀌었을 것이므로 다시 받아온다.
		ShopClient.fetch_entitlements(SettingsManager.uid)
		_refresh()
	else:
		_show_toast("구매 확인에 실패했어요. 잠시 후 다시 시도해주세요.")

func _on_balance_fetched(balance: int) -> void:
	_pix_balance = balance
	_refresh()

func _on_entitlements_fetched(result: Dictionary) -> void:
	_ad_removed = bool(result.get("ad_removed", false))
	_ad_removed_until = int(result.get("ad_removed_until", 0) if result.get("ad_removed_until") != null else 0)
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
