extends Control

# main.gd와 같은 방식(코드로 전체 조립)으로 새로 작성. docs/design/Settings.dc.html
# 목업 기준이되, 아래 두 가지는 목업과 다르게 결정된 사항을 반영한다:
#   - 난이도 프리셋(쉬움/보통/어려움) 4버튼은 홈 화면에 이미 있으므로 여기서는
#     중복시키지 않고, "커스텀 난이도 사용" 토글 + 슬라이더만 둔다.
#   - 저장 버튼 없이 모든 변경을 즉시 SettingsManager.save_settings()로 반영한다.
#
# ⚠️ 뼈대(_build_shell)는 한 번만 만든다. 바뀌는 자리는 둘뿐이다 — 계정 줄
# (_account_slot, AccountManager.state_changed마다 갈아끼움)과 도전 모드 토글
# (확인창을 취소하면 모양만 되돌림). 예전엔 둘 중 하나만 바뀌어도 화면을 통째로 다시
# 그려서, 아래쪽 계정 줄을 보고 있다가 로그인 상태가 바뀌면 스크롤이 맨 위로 튀었다.
# 통째로 다시 그리는 구조로 되돌리지 말 것(CLAUDE.md "뼈대와 내용을 분리한다").

const MAIN_SCENE := "res://scenes/Main.tscn"
const CUSTOMIZE_SCENE := "res://scenes/Customize.tscn"
const SHOP_SCENE := "res://scenes/Shop.tscn"
const TUTORIAL_SCENE := "res://scenes/Tutorial.tscn"
const LEADERBOARD_SCENE := "res://scenes/Leaderboard.tscn"
const LICENSES_SCENE := "res://scenes/Licenses.tscn"

# 개인정보처리방침을 올려둔 공개 주소. uid·닉네임·기록을 서버로 보내므로 Play 등록에
# 필수다. 초안은 docs/privacy-policy.md — 운영자 정보를 채워 웹에 올린 뒤 그 주소를
# 여기와 Play Console(앱 콘텐츠 → 개인정보처리방침) 두 곳에 같은 값으로 넣는다.
# 비어 있으면 설정 화면에 "준비 중"으로 정직하게 표시한다(버튼 없음).
const PRIVACY_POLICY_URL := ""

signal _confirm_resolved(result: bool)

var _colors: Dictionary
# 계정 줄이 들어가는 자리. 상태가 바뀌면 이 안의 자식만 갈아끼운다.
var _account_slot: VBoxContainer
# 도전 모드 토글. 확인창을 취소하면 눌린 모양을 원래대로 되돌려야 해서 들고 있는다.
var _challenge_toggle: Button
# 알림 토글. 권한을 거절하면 꺼진 모양으로 되돌려야 해서 들고 있는다.
var _notifications_toggle: Button

func _ready() -> void:
	_colors = Palette.current()
	_build_shell()
	if not AccountManager.state_changed.is_connected(_refresh_account_row):
		AccountManager.state_changed.connect(_refresh_account_row)
	_refresh_account_row()
	if not NotificationManager.permission_denied.is_connected(_on_notification_permission_denied):
		NotificationManager.permission_denied.connect(_on_notification_permission_denied)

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
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 20)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(margin)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 26)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(content)

	var challenge_row := _build_toggle_row(
		"도전 모드",
		"오답 표시 + 실수 %d회 제한. 데일리 퍼즐은 항상 도전 모드로 진행됩니다." % GameManager.mistake_limit,
		SettingsManager.challenge_mode_default,
		_on_challenge_toggle_pressed
	)
	_challenge_toggle = challenge_row.get_meta("toggle")
	content.add_child(challenge_row)
	content.add_child(_build_audio_section())

	_account_slot = VBoxContainer.new()
	_account_slot.add_theme_constant_override("separation", 0)
	content.add_child(_account_slot)

	# 튜토리얼은 첫 실행 때 한 번만 뜨고 끝이라, 다시 보고 싶어도 방법이 없었다.
	content.add_child(_build_action_row("게임 방법 다시 보기", "단서 읽는 법과 도구 사용법을 다시 봅니다.", "보기", _on_tutorial_pressed))
	# 법적 고지 두 줄. 둘 다 없으면 Play 심사에서 걸린다.
	if PRIVACY_POLICY_URL == "":
		content.add_child(_build_static_row("개인정보처리방침", "준비 중입니다."))
	else:
		content.add_child(_build_action_row("개인정보처리방침", "어떤 정보를 왜 서버로 보내는지 안내합니다.", "열기", _on_privacy_policy_pressed))
	content.add_child(_build_action_row("오픈소스 라이선스", "이 앱에 쓰인 오픈소스 소프트웨어와 글꼴·음원의 라이선스입니다.", "보기", _on_licenses_pressed))

	# 뒤로가기 버튼 대신, 다른 화면과 같은 하단 탭바를 둔다(항상 떠 있는 내비게이션).
	root.add_child(UIKit.build_bottom_tab_bar(_colors, "settings", _on_customize_pressed, _on_shop_pressed, _on_back_pressed, _on_leaderboard_pressed, Callable()))

func _refresh_account_row() -> void:
	UIKit.clear_children(_account_slot)
	_account_slot.add_child(_build_account_row())

func _build_top_bar() -> MarginContainer:
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 20)
	UIKit.apply_safe_top_margin(margin, self)
	margin.add_theme_constant_override("margin_bottom", 8)

	margin.add_child(UIKit.styled_label("설정", _colors.text_primary, 20))

	return margin

# 소리 / 진동 / 알림. 볼륨 두 개는 즉시 반영된다 — 배경음악은 곡을 다시 로드하지
# 않고 볼륨만 바꾸고(MusicManager.apply_volume), 효과음은 슬라이더를 놓는 순간
# 한 번 들려줘서 지금 크기를 바로 확인할 수 있게 한다.
func _build_audio_section() -> VBoxContainer:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.add_child(UIKit.styled_label("소리와 알림", _colors.text_primary, 15))

	vbox.add_child(_build_slider_row(
		"배경음악", 0.0, 1.0, 0.05, SettingsManager.bgm_volume,
		_on_bgm_volume_changed, _format_percent
	))
	vbox.add_child(_build_slider_row(
		"효과음", 0.0, 1.0, 0.05, SettingsManager.sfx_volume,
		_on_sfx_volume_changed, _format_percent, SfxManager.preview_volume
	))
	vbox.add_child(_build_toggle_row(
		"진동",
		"도전 모드에서 틀렸을 때 짧게 울립니다. 진동 모터가 없는 기기에서는 켜도 아무 일이 없어요.",
		SettingsManager.vibration_enabled,
		_on_vibration_toggled
	))
	# 하루 한 번 기기 안에서 예약하는 알림(NotificationManager). 알림을 보낼 수 없는 기기
	# (데스크톱 등)에서는 켤 수 있는 척하지 않고 사실대로 적는다.
	if NotificationManager.is_available():
		var notifications_row := _build_toggle_row(
			"알림 받기",
			"매일 오전 %d시에 오늘의 데일리 퍼즐이 열렸다고 알려드려요." % NotificationManager.NOTIFY_HOUR,
			SettingsManager.notifications_enabled,
			_on_notifications_toggled
		)
		_notifications_toggle = notifications_row.get_meta("toggle")
		vbox.add_child(notifications_row)
	else:
		vbox.add_child(_build_static_row("알림 받기", "이 기기에서는 알림을 보낼 수 없어요."))
	return vbox

func _format_percent(value: float) -> String:
	return "꺼짐" if value <= 0.0 else "%d%%" % int(round(value * 100.0))

# label_text 옆(오른쪽)에 현재 수치를 보여주고, 슬라이더를 움직일 때마다 값 라벨도
# 같이 갱신한다. value_formatter는 슬라이더 값(float)을 화면에 보여줄 문자열로
# 바꾸는 함수 (격자 크기는 "8×8", 단서 비율은 "55%" 식으로 서로 다르게 표시).
# on_release는 슬라이더에서 손을 뗐을 때 한 번만 부른다(효과음 미리듣기용) —
# 드래그하는 내내 부르면 소리가 겹쳐서 시끄럽다.
func _build_slider_row(label_text: String, min_v: float, max_v: float, step_v: float, value: float, callback: Callable, value_formatter: Callable, on_release: Callable = Callable()) -> VBoxContainer:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)

	var header := HBoxContainer.new()
	var label := UIKit.styled_label(label_text, _colors.text_secondary, 12)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(label)
	var value_label := UIKit.styled_label(value_formatter.call(value), _colors.text_primary, 12)
	header.add_child(value_label)
	vbox.add_child(header)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = value
	slider.value_changed.connect(func(new_value: float) -> void:
		value_label.text = value_formatter.call(new_value)
		callback.call(new_value)
	)
	if on_release.is_valid():
		slider.drag_ended.connect(func(value_changed: bool) -> void:
			if value_changed:
				on_release.call()
		)
	UIKit.style_slider(slider, _colors)
	vbox.add_child(slider)
	return vbox

# 토글 버튼은 panel의 "toggle" 메타에 담아 돌려준다(도전 모드처럼 나중에 모양을
# 되돌려야 하는 호출부가 꺼내 쓴다).
func _build_toggle_row(title: String, desc: String, value: bool, callback: Callable) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 16))

	var inner_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inner_margin.add_theme_constant_override(side, 16)
	panel.add_child(inner_margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	inner_margin.add_child(row)

	var text_vbox := VBoxContainer.new()
	text_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_vbox.add_theme_constant_override("separation", 4)
	row.add_child(text_vbox)
	text_vbox.add_child(UIKit.styled_label(title, _colors.text_primary, 13))
	var desc_label := UIKit.styled_label(desc, _colors.text_secondary, 11)
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.custom_minimum_size = Vector2(200, 0)
	text_vbox.add_child(desc_label)

	var toggle_button := Button.new()
	toggle_button.toggle_mode = true
	toggle_button.button_pressed = value
	toggle_button.custom_minimum_size = Vector2(64, UIKit.MIN_TOUCH)
	toggle_button.focus_mode = Control.FOCUS_NONE
	_style_toggle_button(toggle_button, value)
	# 켜짐/꺼짐 모양은 이 버튼이 스스로 갱신한다. 예전엔 콜백 쪽에서 화면을 통째로
	# 다시 그려 모양을 맞췄는데, 그러면 스크롤이 맨 위로 튄다.
	toggle_button.toggled.connect(func(pressed: bool) -> void:
		_style_toggle_button(toggle_button, pressed)
		callback.call(pressed)
	)
	row.add_child(toggle_button)

	panel.set_meta("toggle", toggle_button)
	return panel

func _style_toggle_button(button: Button, value: bool) -> void:
	button.text = "켜짐" if value else "꺼짐"
	var bg: Color = _colors.accent if value else _colors.grid_line
	var font_color: Color = _colors.text_oninverse if value else _colors.text_secondary
	UIKit.apply_flat_button(button, bg, font_color, 999)

# 구글 계정 연결 상태 + 수동 로그인 버튼(docs/account-plan.md 5절).
#
# **로그인은 선택이지 관문이 아니다.** 로그인하지 않아도 게임은 지금과 똑같이
# 동작하므로, 여기서 재촉하거나 겁주지 않는다. 설명은 "왜 하면 좋은지"만 적는다.
#
# ⚠️ 상태를 툴팁에 두지 않는다 — 안드로이드 터치 환경에서 tooltip_text는 아예
# 뜨지 않는다(CLAUDE.md). 사용자가 알아야 하는 건 전부 화면에 글자로 그린다.
func _build_account_row() -> PanelContainer:
	match AccountManager.state:
		AccountManager.State.UNAVAILABLE:
			# 안 되는 걸 되는 척하지 않는다 — 버튼을 눌러도 아무 일이 없느니
			# 준비 중이라고 밝히고 누를 수 없게 둔다(결제·광고 줄과 같은 태도).
			return _build_static_row(
				"구글 계정 연결",
				"준비 중입니다. 지금은 이 기기에만 기록이 저장됩니다."
			)
		AccountManager.State.WORKING:
			return _build_static_row("구글 계정 연결", "연결하는 중…")
		AccountManager.State.LINKED:
			return _build_static_row(
				"구글 계정 연결",
				"연결됨. 이 계정으로 로그인하면 다른 기기에서도 픽과 기록을 이어서 씁니다."
			)
		AccountManager.State.CONFLICT:
			return _build_conflict_card()
		_:
			var desc := "연결하면 폰을 바꾸거나 다시 설치해도 픽과 기록을 그대로 씁니다."
			if AccountManager.last_error != "":
				# 서버가 준 코드를 그대로 보여주지 않는다. 사용자가 할 수 있는 건
				# 다시 시도하는 것뿐이라 그것만 말한다.
				desc = "연결하지 못했습니다. 잠시 후 다시 시도해 주세요."
			elif SettingsManager.account_link_declined:
				desc = "이 기기 기록으로 계속 쓰는 중이에요. 연결을 누르면 구글 계정 기록으로 다시 고를 수 있어요."
			return _build_action_row("구글 계정 연결", desc, "연결", _on_account_link_pressed)

# ---------- 계정 충돌 선택 (docs/account-plan.md 4-3절) ----------
#
# 구글 계정에 이미 기록이 있을 때. 서버는 이 단계에서 아무것도 쓰지 않았고 양쪽 요약만
# 돌려줬다. 두 쪽 숫자를 나란히 보여주고 고르게 한다 — 숫자 없이 묻는 건 "뭘 버릴래?"를
# 눈 감고 시키는 것과 같다.
#
# 선택지는 둘뿐이다:
#   - 구글 계정 기록으로 계속 → 기기 쪽 픽이 안 보이게 되므로 **확인을 한 번 더 받는다**
#     (돈이 걸린 조작 — CLAUDE.md).
#   - 이 기기 기록으로 계속 → 연결을 안 하는 것뿐이라 확인 없이 바로.
# ⚠️ "기기 기록으로 계정을 덮어쓰기"는 넣지 않는다. 계정 쪽에 실제 결제로 산 것이 있으면
# 돈을 지우는 조작이 된다(설계 4-3절). 서버에도 그런 경로가 없다.
func _build_conflict_card() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 16))

	var inner_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inner_margin.add_theme_constant_override(side, 16)
	panel.add_child(inner_margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	inner_margin.add_child(vbox)

	vbox.add_child(UIKit.styled_label("구글 계정 연결", _colors.text_primary, 13))
	var desc := UIKit.styled_label("이 구글 계정에 이미 다른 기록이 있어요. 어느 쪽 기록으로 이어갈지 골라주세요. 두 기록은 합쳐지지 않아요.", _colors.text_secondary, 11)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(200, 0)
	vbox.add_child(desc)

	if AccountManager.last_error != "":
		var error_label := UIKit.styled_label("선택을 저장하지 못했어요. 잠시 후 다시 시도해 주세요.", _colors.danger, 11)
		error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		error_label.custom_minimum_size = Vector2(200, 0)
		vbox.add_child(error_label)

	vbox.add_child(_build_conflict_table(AccountManager.conflict_device, AccountManager.conflict_account))

	var keep_account := Button.new()
	keep_account.text = "구글 계정 기록으로 계속"
	keep_account.custom_minimum_size = Vector2(0, UIKit.MIN_TOUCH)
	keep_account.focus_mode = Control.FOCUS_NONE
	UIKit.apply_flat_button(keep_account, _colors.accent, _colors.text_oninverse, 999)
	keep_account.pressed.connect(_on_conflict_keep_account_pressed)
	vbox.add_child(keep_account)

	var keep_device := Button.new()
	keep_device.text = "이 기기 기록으로 계속"
	keep_device.custom_minimum_size = Vector2(0, UIKit.MIN_TOUCH)
	keep_device.focus_mode = Control.FOCUS_NONE
	UIKit.apply_flat_button(keep_device, _colors.bg_base, _colors.text_primary, 999, _colors.grid_line, 1)
	keep_device.pressed.connect(_on_conflict_keep_device_pressed)
	vbox.add_child(keep_device)

	return panel

# 항목 | 이 기기 | 구글 계정. 서버가 안 준 값은 "—"로 둔다(0으로 채우면 거짓말이 된다).
func _build_conflict_table(device: Dictionary, account: Dictionary) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)

	var header_blank := UIKit.styled_label("", _colors.text_secondary, 11)
	header_blank.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(header_blank)
	for column_title: String in ["이 기기", "구글 계정"]:
		var header := UIKit.styled_label(column_title, _colors.text_primary, 12)
		header.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		header.custom_minimum_size = Vector2(72, 0)
		grid.add_child(header)

	# 클리어 수·최고 기록은 서버의 개인 기록(player_stats)에서 센다 — 전체 기간이다.
	# 개인 기록이 아직 한 번도 안 올라간 신원만 점수 표(8일 보관)로 대신 센다.
	var rows := [
		["픽", "pix", "pix"],
		["보유 아이템", "owned_items", "count"],
		["총 클리어", "clears", "count"],
		["최고 기록", "best_seconds", "seconds"],
	]
	for row: Array in rows:
		var name_label := UIKit.styled_label(String(row[0]), _colors.text_secondary, 11)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(name_label)
		for summary: Dictionary in [device, account]:
			var value_label := UIKit.styled_label(_format_summary_value(summary, String(row[1]), String(row[2])), _colors.text_primary, 12)
			value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			value_label.custom_minimum_size = Vector2(72, 0)
			if String(row[2]) == "pix":
				UIKit.pin_default_font(value_label)  # ◆ 글리프
			grid.add_child(value_label)
	return grid

func _format_summary_value(summary: Dictionary, key: String, kind: String) -> String:
	var value: Variant = summary.get(key)
	if value == null:
		return "—"
	match kind:
		"pix":
			return UIKit.format_pix(int(value))
		"seconds":
			return UIKit.format_seconds(float(value))
		_:
			return str(int(value))

func _on_conflict_keep_account_pressed() -> void:
	var device: Dictionary = AccountManager.conflict_device
	var pix_text := _format_summary_value(device, "pix", "pix")
	var items_text := _format_summary_value(device, "owned_items", "count")
	var message := "이 기기에서 쌓은 기록(픽 %s, 아이템 %s개)은 구글 계정으로 옮겨지지 않아요.\n\n지워지지는 않고 서버에 그대로 남지만, 지금은 앱에서 다시 불러올 방법이 없어요.\n\n구글 계정 기록으로 계속할까요?" % [pix_text, items_text]
	if await _show_confirm(message):
		AccountManager.resolve_conflict_keep_account()

func _on_conflict_keep_device_pressed() -> void:
	AccountManager.dismiss_conflict()

# 버튼 없이 제목+설명만 있는 줄. _build_action_row와 모양을 맞춘다.
func _build_static_row(title: String, desc: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 16))

	var inner_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inner_margin.add_theme_constant_override(side, 16)
	panel.add_child(inner_margin)

	var text_vbox := VBoxContainer.new()
	text_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_vbox.add_theme_constant_override("separation", 4)
	inner_margin.add_child(text_vbox)
	text_vbox.add_child(UIKit.styled_label(title, _colors.text_primary, 13))
	var desc_label := UIKit.styled_label(desc, _colors.text_secondary, 11)
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.custom_minimum_size = Vector2(200, 0)
	text_vbox.add_child(desc_label)

	return panel

# _build_toggle_row와 같은 카드 모양인데, 오른쪽이 켜짐/꺼짐 토글이 아니라
# 한 번 누르는 동작 버튼인 버전.
func _build_action_row(title: String, desc: String, button_text: String, callback: Callable) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 16))

	var inner_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inner_margin.add_theme_constant_override(side, 16)
	panel.add_child(inner_margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	inner_margin.add_child(row)

	var text_vbox := VBoxContainer.new()
	text_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_vbox.add_theme_constant_override("separation", 4)
	row.add_child(text_vbox)
	text_vbox.add_child(UIKit.styled_label(title, _colors.text_primary, 13))
	var desc_label := UIKit.styled_label(desc, _colors.text_secondary, 11)
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.custom_minimum_size = Vector2(200, 0)
	text_vbox.add_child(desc_label)

	var action_button := Button.new()
	action_button.text = button_text
	action_button.custom_minimum_size = Vector2(64, UIKit.MIN_TOUCH)
	action_button.focus_mode = Control.FOCUS_NONE
	UIKit.apply_flat_button(action_button, _colors.bg_base, _colors.text_primary, 999, _colors.grid_line, 1)
	action_button.pressed.connect(callback)
	row.add_child(action_button)

	return panel

# 화면 중앙에 반투명 오버레이 + 확인/취소 패널을 띄우고, 사용자가 고를 때까지
# 기다린다. ConfirmationDialog 내장 팝업 대신 직접 만든 이유: 이미 검증된 패턴
# (Button + StyleBoxFlat, game.gd/main.gd와 동일)만 재사용해 위험을 줄이기 위함.
func _show_confirm(message: String) -> bool:
	var overlay := ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.45)
	overlay.anchor_right = 1.0
	overlay.anchor_bottom = 1.0
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(_colors.bg_surface, 18))
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(260, 0)
	overlay.add_child(panel)

	var inner_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		inner_margin.add_theme_constant_override(side, 20)
	panel.add_child(inner_margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	inner_margin.add_child(vbox)

	var label := UIKit.styled_label(message, _colors.text_primary, 14)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(220, 0)
	UIKit.pin_default_font(label)  # 메시지에 ◆가 들어갈 수 있다
	vbox.add_child(label)

	var button_row := HBoxContainer.new()
	button_row.add_theme_constant_override("separation", 10)
	vbox.add_child(button_row)

	var cancel_button := Button.new()
	cancel_button.text = "취소"
	cancel_button.focus_mode = Control.FOCUS_NONE
	cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_button.custom_minimum_size = Vector2(0, UIKit.MIN_TOUCH)
	UIKit.apply_flat_button(cancel_button, _colors.bg_base, _colors.text_primary, 12, _colors.grid_line, 1)
	button_row.add_child(cancel_button)

	var ok_button := Button.new()
	ok_button.text = "계속"
	ok_button.focus_mode = Control.FOCUS_NONE
	ok_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok_button.custom_minimum_size = Vector2(0, UIKit.MIN_TOUCH)
	UIKit.apply_flat_button(ok_button, _colors.danger, _colors.text_oninverse, 12)
	button_row.add_child(ok_button)

	cancel_button.pressed.connect(func():
		overlay.queue_free()
		_confirm_resolved.emit(false)
	)
	ok_button.pressed.connect(func():
		overlay.queue_free()
		_confirm_resolved.emit(true)
	)

	var result: bool = await _confirm_resolved
	return result

func _confirm_twice(message_1: String, message_2: String) -> bool:
	if not await _show_confirm(message_1):
		return false
	return await _show_confirm(message_2)

# 이 화면을 벗어나기 전에 밀린 슬라이더 저장을 확실히 디스크에 쓴다.
func _exit_tree() -> void:
	if AccountManager.state_changed.is_connected(_refresh_account_row):
		AccountManager.state_changed.disconnect(_refresh_account_row)
	if NotificationManager.permission_denied.is_connected(_on_notification_permission_denied):
		NotificationManager.permission_denied.disconnect(_on_notification_permission_denied)
	SettingsManager.flush_pending_save()

func _on_account_link_pressed() -> void:
	AccountManager.sign_in()

# 튜토리얼을 다시 본다. tutorial_completed는 그대로 둔다 — 다시 보기로 들어온
# 거라 끝까지 넘기면 어차피 다시 true로 저장되고, 중간에 나가도 다음 실행 때
# 튜토리얼이 또 뜨면 안 되기 때문.
func _on_tutorial_pressed() -> void:
	get_tree().change_scene_to_file(TUTORIAL_SCENE)

func _on_privacy_policy_pressed() -> void:
	OS.shell_open(PRIVACY_POLICY_URL)

func _on_licenses_pressed() -> void:
	get_tree().change_scene_to_file(LICENSES_SCENE)

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)

func _on_shop_pressed() -> void:
	get_tree().change_scene_to_file(SHOP_SCENE)

func _on_customize_pressed() -> void:
	get_tree().change_scene_to_file(CUSTOMIZE_SCENE)

func _on_leaderboard_pressed() -> void:
	get_tree().change_scene_to_file(LEADERBOARD_SCENE)

func _on_bgm_volume_changed(value: float) -> void:
	SettingsManager.bgm_volume = clampf(value, 0.0, 1.0)
	# 곡을 다시 로드하지 않고 볼륨만 바꾼다 — refresh()를 부르면 슬라이더를 움직일
	# 때마다 배경음악이 처음부터 다시 재생된다.
	MusicManager.apply_volume()
	SettingsManager.request_save()

func _on_sfx_volume_changed(value: float) -> void:
	SettingsManager.sfx_volume = clampf(value, 0.0, 1.0)
	SettingsManager.request_save()

func _on_vibration_toggled(pressed: bool) -> void:
	SettingsManager.vibration_enabled = pressed
	SettingsManager.save_settings()
	# 켠 직후 한 번 울려서 어떤 느낌인지 바로 알 수 있게 한다.
	if pressed:
		SfxManager.vibrate()

func _on_notifications_toggled(pressed: bool) -> void:
	SettingsManager.notifications_enabled = pressed
	SettingsManager.save_settings()
	NotificationManager.set_enabled(pressed)

# 알림 권한을 거절했다. NotificationManager가 설정값은 이미 껐으니 토글 모양만 맞춘다.
func _on_notification_permission_denied() -> void:
	if _notifications_toggle != null:
		_notifications_toggle.set_pressed_no_signal(false)
		_style_toggle_button(_notifications_toggle, false)

func _on_challenge_toggle_pressed(button_pressed: bool) -> void:
	if button_pressed != SettingsManager.challenge_mode_default and SaveManager.has_saved_game():
		var confirmed: bool = await _confirm_twice(
			"모드를 바꾸면 진행 중인 퍼즐이 초기화됩니다. 계속할까요?",
			"정말로 초기화할까요? 되돌릴 수 없어요."
		)
		if confirmed:
			GameManager.current_puzzle = null
			SaveManager.clear_saved_game()
			SettingsManager.challenge_mode_default = button_pressed
			SettingsManager.save_settings()
	else:
		SettingsManager.challenge_mode_default = button_pressed
		SettingsManager.save_settings()
	# 취소했으면 버튼은 이미 눌린 모양이라 실제 값으로 되돌린다. 신호 없이 바꿔서
	# 이 콜백이 다시 불리지 않게 한다.
	_challenge_toggle.set_pressed_no_signal(SettingsManager.challenge_mode_default)
	_style_toggle_button(_challenge_toggle, SettingsManager.challenge_mode_default)

# 안드로이드 하드웨어 뒤로가기. project.godot의 quit_on_go_back을 껐기 때문에
# 화면마다 직접 받아야 한다(안 받으면 버튼이 먹통이 된다).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_back_pressed()
