extends Control

# 상점 = 재화(픽)와 광고 제거만 파는 화면. docs/design/Shop.dc.html 목업 기준.
#
# 예전엔 "단품 / 패키지 / 재화구매" 3개 탭이었는데, "단품" 탭이 꾸미기 화면과
# 똑같은 스와치 목록을 똑같은 헬퍼로 그리는 완전한 복제본이었다(하단 탭바도
# 두 화면 모두 "꾸미기"를 활성으로 표시해서, 사용자 입장에선 둘을 구분할 이유가
# 없었다). 코스메틱은 꾸미기 화면 안에서 잠금 해제 방식으로 이미 살 수 있으므로
# 단품 탭은 통째로 뺐다 — 상점은 "픽을 얻는 곳", 꾸미기는 "픽을 쓰는 곳"으로
# 역할을 갈랐다.
#
# 남은 내용이 픽 팩 4개 + 광고 보상 + 광고 제거뿐이라 탭바도 같이 없앴다
# (탭 하나에 카드 한 장씩 있는 구조였다).
#
# "재화구매"는 실제 결제 백엔드가 없어서, "구매"를 눌러도 결제가 일어나지 않고
# 준비 중이라는 토스트만 뜬다 — 안 되는 걸 되는 척하지 않기 위함.

const MAIN_SCENE := "res://scenes/Main.tscn"
const CUSTOMIZE_SCENE := "res://scenes/Customize.tscn"
const SETTINGS_SCENE := "res://scenes/Settings.tscn"
const LEADERBOARD_SCENE := "res://scenes/Leaderboard.tscn"
const TOAST_SECONDS := 1.6

# pricing.xlsx의 "유료 픽 구매" 표 그대로 — backend/shop/src/index.js의
# PIX_AMOUNTS와 반드시 맞춰야 한다.
const PIX_PACKS := [
	{"amount": "100 픽", "price": "1,100원", "popular": false, "sku": "pix_100"},
	{"amount": "400 픽", "price": "3,300원", "popular": true, "sku": "pix_400"},
	{"amount": "800 픽", "price": "5,500원", "popular": false, "sku": "pix_800"},
	{"amount": "2,000 픽", "price": "10,000원", "popular": false, "sku": "pix_2000"},
]

# backend/shop/src/index.js의 AD_REMOVAL_SKU/AD_REMOVAL_DAYS와 반드시 맞춰야 한다.
# 가격은 부가세 포함 3,000원(사업자 확정값 — pricing.xlsx의 5,500원보다 우선).
const AD_REMOVAL_SKU := "ad_removal_30d"
const AD_REMOVAL_PRICE := "3,000원"
const AD_REMOVAL_DAYS := 30

var _colors: Dictionary
# -1이면 "아직 안 불러옴"(칩에 숫자 대신 —가 나온다) — ShopClient가 배포 안
# 됐거나 요청이 실패해도 "0픽"이라고 거짓으로 보여주지 않기 위함.
# 초기값은 ShopClient의 마지막 확인값. -1(모름)로 시작하면 화면을 넘길 때마다
# 잔액이 "—"로 깜빡였다가 응답이 와서 채워진다.
var _pix_balance: int = ShopClient.balance
# 광고 제거 활성 여부/만료 시각(unix seconds). fetch_entitlements()로 받아온다.
var _ad_removed: bool = false
var _ad_removed_until: int = 0

# 뼈대에서 딱 한 번만 만들어지는 자리들. 잔액이나 광고 제거 상태가 나중에
# 도착하면 이 자리의 자식만 갈아끼운다 — 예전엔 화면을 통째로 다시 그려서
# 스크롤이 매번 맨 위로 튀었다(customize.gd가 이미 같은 이유로 고쳐둔 방식).
var _pix_chip_slot: HBoxContainer
var _content: VBoxContainer
# 토스트 전용 레이어. 다시 그리기에 휩쓸려 사라지지 않도록 뼈대 밖에 둔다.
var _toast_layer: CanvasLayer

func _ready() -> void:
	_colors = Palette.current()
	_toast_layer = CanvasLayer.new()
	add_child(_toast_layer)
	IAPManager.purchase_succeeded.connect(_on_purchase_succeeded)
	IAPManager.purchase_failed.connect(_on_purchase_failed)
	ShopClient.balance_fetched.connect(_on_balance_fetched)
	ShopClient.entitlements_fetched.connect(_on_entitlements_fetched)
	ShopClient.reward_claimed.connect(_on_reward_claimed)
	ShopClient.purchase_verified.connect(_on_purchase_verified)
	AdManager.ad_watch_finished.connect(_on_ad_watch_finished)
	AdManager.ad_watch_failed.connect(_on_ad_watch_failed)
	ShopClient.fetch_balance(SettingsManager.uid)
	ShopClient.fetch_entitlements(SettingsManager.uid)
	_build_shell()
	_refresh_dynamic()

func _build_shell() -> void:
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

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UIKit.hide_scrollbars(scroll)
	root.add_child(scroll)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)

	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 12)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(_content)

	root.add_child(UIKit.build_bottom_tab_bar(_colors, "shop", _on_customize_pressed, Callable(), _on_back_pressed, _on_leaderboard_pressed, _on_settings_pressed))

func _refresh_dynamic() -> void:
	UIKit.clear_children(_pix_chip_slot)
	_pix_chip_slot.add_child(UIKit.build_pix_chip(_colors, _pix_balance, 15))

	UIKit.clear_children(_content)
	_content.add_child(_build_section_label("무료로 픽 받기"))
	_content.add_child(_build_watch_ad_card())
	_content.add_child(UIKit.spacer(8))
	_content.add_child(_build_section_label("픽 충전"))
	_content.add_child(_build_pix_pack_grid())
	_content.add_child(UIKit.spacer(8))
	_content.add_child(_build_section_label("이용권"))
	_content.add_child(_build_ad_removal_card())

func _build_section_label(text: String) -> Label:
	return UIKit.styled_label(text, _colors.text_primary, 14)

func _build_top_bar() -> MarginContainer:
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 20)
	UIKit.apply_safe_top_margin(margin, self)
	margin.add_theme_constant_override("margin_bottom", 16)

	var row := HBoxContainer.new()
	margin.add_child(row)

	var title := UIKit.styled_label("상점", _colors.text_primary, 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)

	_pix_chip_slot = HBoxContainer.new()
	_pix_chip_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_pix_chip_slot)

	return margin

# ---------- 광고 제거 ----------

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
	icon_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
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
	price_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	price_row.add_child(price_label)

	var buy_button := Button.new()
	buy_button.text = "연장 구매" if _ad_removed else "구매"
	buy_button.custom_minimum_size = Vector2(0, UIKit.MIN_TOUCH)
	buy_button.focus_mode = Control.FOCUS_NONE
	# 이 버튼은 옆 가격 라벨이 남는 폭을 다 가져가서 글자 크기만큼만 좁아진다.
	# 알약(999)인데 좌우 여백이 없으면 "구매" 두 글자가 테두리에 딱 붙는다.
	UIKit.apply_flat_button(buy_button, _colors.accent, _colors.text_oninverse, 999, Color(0, 0, 0, 0), 0, 18)
	buy_button.pressed.connect(_on_purchase_pressed.bind(AD_REMOVAL_SKU))
	price_row.add_child(buy_button)
	text_vbox.add_child(price_row)

	return panel

func _days_left(expires_at: int) -> int:
	var now := int(Time.get_unix_time_from_system())
	return maxi(0, ceili(float(expires_at - now) / 86400.0))

# ---------- 픽 ----------

func _build_pix_pack_grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for pack in PIX_PACKS:
		grid.add_child(_build_pix_card(pack))
	return grid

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

	var icon_label := UIKit.styled_label("◆", _colors.accent, 22)
	icon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.pin_default_font(icon_label)
	vbox.add_child(icon_label)

	var amount_label := UIKit.styled_label(pack["amount"], _colors.text_primary, 15)
	amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	amount_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(amount_label)

	var price_label := UIKit.styled_label(pack["price"], _colors.text_secondary, 12)
	price_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	price_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(price_label)

	# "인기" 알약은 **흐름 밖**에 겹쳐 띄운다. 예전엔 VBox 안의 한 줄이라 그
	# 높이만큼 아래 내용(◆·수량·가격)을 밀어내서, 400픽 카드만 다른 셋과
	# 세로 정렬이 어긋나 보였다. 앵커로 우상단에 붙이면 자리를 안 먹는다.
	if pack["popular"]:
		button.add_child(_build_popular_badge())

	return button

# 카드 우상단에 겹쳐 놓는 "인기" 표식. 레이아웃 흐름에 끼지 않도록 앵커로
# 띄우고, 클릭은 아래 카드가 그대로 받도록 mouse_filter를 전부 IGNORE로 둔다.
func _build_popular_badge() -> Control:
	var wrap := Control.new()
	wrap.anchor_right = 1.0
	wrap.anchor_bottom = 1.0
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var badge := PanelContainer.new()
	badge.anchor_left = 1.0
	badge.anchor_right = 1.0
	badge.offset_left = -52.0
	badge.offset_top = 8.0
	badge.offset_right = -10.0
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.accent, 999))
	wrap.add_child(badge)

	var badge_margin := MarginContainer.new()
	badge_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["margin_left", "margin_right"]:
		badge_margin.add_theme_constant_override(side, 7)
	for side in ["margin_top", "margin_bottom"]:
		badge_margin.add_theme_constant_override(side, 2)
	badge.add_child(badge_margin)

	var badge_label := UIKit.styled_label("인기", _colors.text_oninverse, 10)
	badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_margin.add_child(badge_label)
	return wrap

# ---------- 공통 ----------

func _show_toast(text: String) -> void:
	UIKit.show_toast(_toast_layer, _colors, text, TOAST_SECONDS)

func _on_purchase_pressed(sku: String) -> void:
	IAPManager.purchase(sku)

# IAPManager가 실제 Play Billing 플러그인으로 연동되면(지금은 스텁이라 항상
# purchase_failed만 나옴) 여기서 받은 purchase_token을 ShopClient로 넘겨서
# 서버 검증 → 픽 지급까지 이어간다.
func _on_purchase_succeeded(sku: String, purchase_token: String) -> void:
	ShopClient.verify_purchase(sku, purchase_token)

# 결제 실패 사유를 사람 말로 바꾼다. 예전엔 어떤 실패든 "준비 중"이라고 했는데,
# 플러그인을 붙인 뒤로는 그게 거짓말이 된다 — 사용자가 취소한 것, 네트워크가
# 끊긴 것, 정말로 결제를 못 쓰는 기기인 것이 전부 같은 문구로 나오면 뭘 해야
# 할지 알 수 없다.
#
# user_canceled는 **아무 말도 하지 않는다.** 사용자가 스스로 닫은 것이라 토스트를
# 띄우면 실패를 통보받은 것처럼 느껴진다.
func _on_purchase_failed(_sku: String, reason: String) -> void:
	match reason:
		"user_canceled":
			return
		"already_owned":
			_show_toast("이미 갖고 있는 상품이에요.")
		"item_unavailable":
			_show_toast("지금은 살 수 없는 상품이에요.")
		"network":
			_show_toast("연결이 불안정해요. 잠시 후 다시 시도해 주세요.")
		"billing_unavailable":
			_show_toast("이 기기에서는 결제를 쓸 수 없어요.")
		_:
			_show_toast("결제하지 못했어요. 잠시 후 다시 시도해 주세요.")

func _on_purchase_verified(success: bool, balance: int) -> void:
	if success:
		_pix_balance = balance
		_show_toast("구매가 완료됐어요.")
		# 광고 제거를 샀다면 balance는 안 바뀌지만(픽을 안 주는 상품) 만료일은
		# 바뀌었을 것이므로 다시 받아온다.
		ShopClient.fetch_entitlements(SettingsManager.uid)
		_refresh_dynamic()
	else:
		_show_toast("구매 확인에 실패했어요. 잠시 후 다시 시도해주세요.")

func _on_balance_fetched(balance: int) -> void:
	_pix_balance = balance
	_refresh_dynamic()

func _on_entitlements_fetched(result: Dictionary) -> void:
	_ad_removed = bool(result.get("ad_removed", false))
	_ad_removed_until = int(result.get("ad_removed_until", 0) if result.get("ad_removed_until") != null else 0)
	_refresh_dynamic()

func _on_reward_claimed(pix_granted: int, balance: int) -> void:
	if pix_granted > 0:
		_pix_balance = balance
		_refresh_dynamic()

func _on_watch_ad_pressed() -> void:
	# game_over.gd와 같은 이유로 여기서도 add_ad_count()를 부르지 않는다 —
	# 보상형 광고를 보러 온 순간에 전면광고를 먼저 띄우면 안 된다.
	AdManager.show_rewarded_ad()

# 광고 보상은 클라이언트가 직접 지급하지 않고 AdMob의 SSV 콜백으로만 서버에서
# 지급된다(AdManager.gd 참고) — 여기선 광고를 끝까지 봤다는 것만 확인하고,
# 잠시 뒤 잔액을 다시 조회해서 반영됐는지 확인한다.
func _on_ad_watch_finished() -> void:
	await get_tree().create_timer(3.0).timeout
	ShopClient.fetch_balance(SettingsManager.uid, true)

# 광고 실패 사유를 사람 말로 바꾼다. 예전엔 어떤 실패든 "준비 중"이라고 했는데,
# 플러그인을 붙인 뒤로는 그게 거짓말이 된다 — 광고가 준비돼 있는데 아직 안
# 불러와졌을 뿐인 경우와, 정말로 기능이 없는 경우를 사용자가 구분할 수 없다.
func _ad_failure_message(reason: String) -> String:
	match reason:
		"ads_unavailable":
			return "광고 기능은 아직 준비 중이에요."
		"not_ready":
			return "광고를 아직 불러오지 못했어요. 잠시 후 다시 시도해 주세요."
		_:
			return "광고를 재생하지 못했어요. 잠시 후 다시 시도해 주세요."

func _on_ad_watch_failed(reason: String) -> void:
	_show_toast(_ad_failure_message(reason))

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)

func _on_customize_pressed() -> void:
	get_tree().change_scene_to_file(CUSTOMIZE_SCENE)

func _on_settings_pressed() -> void:
	get_tree().change_scene_to_file(SETTINGS_SCENE)

func _on_leaderboard_pressed() -> void:
	get_tree().change_scene_to_file(LEADERBOARD_SCENE)

# 안드로이드 하드웨어 뒤로가기. project.godot의 quit_on_go_back을 껐기 때문에
# 화면마다 직접 받아야 한다(안 받으면 버튼이 먹통이 된다).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_back_pressed()
