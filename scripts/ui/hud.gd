extends CanvasLayer

const FeedbackToastScript = preload("res://scripts/ui/feedback_toast.gd")
const Catalog = preload("res://scripts/core/shop_catalog.gd")
const Stages = preload("res://scripts/core/stage_progression.gd")

const UI_FONT_NAMES: Array[String] = [
	"Noto Sans SC", "Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Segoe UI", "Arial"
]
const NUM_FONT_NAMES: Array[String] = [
	"Agency FB", "Impact", "Bahnschrift Condensed", "Arial Narrow", "Noto Sans SC", "Microsoft YaHei"
]

# Scheme D: Retro Vegas Neon
const COLOR_CARD_BG: Color = Color(0.086, 0.039, 0.125, 0.90)
const COLOR_MAGENTA: Color = Color("#d95bff")
const COLOR_AMBER: Color = Color("#ffbe3b")
const COLOR_AMBER_BRIGHT: Color = Color("#ffe08a")
const COLOR_LIME: Color = Color("#7cff9b")
const COLOR_RED: Color = Color("#ff4769")
const COLOR_TEXT: Color = Color("#f5e6ff")
const COLOR_LABEL: Color = Color("#d4a6ea")
const COLOR_MUTED: Color = Color("#b894cc")

var _bold_font: SystemFont
var _reg_font: SystemFont
var _num_font: SystemFont

# Top-left compact card (Cash + Profit/Loss + Stage Goal + Status badges)
var _cash_value_label: Label
var _net_profit_value_label: Label
var _asset_status_row: HFlowContainer
var _pending_win_label: Label
var _unopened_label: Label
var _pity_ready_badge: Label
var _stage_goal_card: PanelContainer
var _stage_title_label: Label
var _stage_progress_value_label: Label
var _stage_progress_bar: ProgressBar
var _stage_progress_fill_style: StyleBoxFlat
var _stage_preview_label: Label
var _stage_pay_btn: Button
var _stage_pay_pulse_style: StyleBoxFlat
var _double_stamp_badge: PanelContainer
var _double_stamp_label: Label
var _near_miss_tape_badge: PanelContainer
var _near_miss_tape_label: Label
var _slot_lucky_oil_badge: PanelContainer
var _slot_lucky_oil_label: Label
var _bj_sleeve_swap_badge: PanelContainer
var _bj_sleeve_swap_label: Label
var _cold_streak_badge: PanelContainer
var _policy_meter: ProgressBar
var _cold_streak_label: Label
var _displayed_cash: int = 100
var _cash_tween: Tween

# Top-right audio buttons & hidden test mode panel
var _top_right_margin: MarginContainer
var _mute_btn: Button
var _bgm_btn: Button
var _corner_actions: VBoxContainer
var _test_mode_panel: PanelContainer
var _test_unlock_btn: Button
var _test_max_upgrades_btn: Button

var _current_station: String = "machine"

# Bottom contextual bars (only visible when actionable)
var _table_bar: VBoxContainer
var _table_status_panel: PanelContainer
var _table_status_label: Label
var _table_controls_panel: PanelContainer
var _quick_tear_btn: Button
var _auto_tear_btn: Button
var _flip_btn: Button

var _bj_hint_panel: PanelContainer
var _bj_hint_label: Label

var _cashout_bar: PanelContainer
var _cashout_action_btn: Button
var _cashout_dice_btn: Button
var _cashout_action_pulse_style: StyleBoxFlat

var _machine_hint: Label
var _vault_bar: HBoxContainer
var _vault_hover_card: PanelContainer
var _vault_item_title_label: Label
var _vault_item_price_label: Label
var _vault_item_desc_label: Label
var _close_vault_btn: Button
var _refresh_vault_btn: Button
var _hovered_shop_item_id: String = ""

var _license_bar: VBoxContainer
var _license_hover_card: PanelContainer
var _license_title_label: Label
var _license_status_label: Label
var _license_desc_label: Label
var _close_license_btn: Button
var _hovered_license_mode_id: String = ""

# Toast system
var _toast: FeedbackToastScript

# Bankruptcy modal
var _bankrupt_root: Control
var _bankrupt_backdrop: ColorRect
var _bankrupt_card: PanelContainer
var _bankrupt_stats_label: Label
var _bankrupt_timer: Timer

var _pulse_time: float = 0.0


func _ready() -> void:
	layer = 10
	_bold_font = SystemFont.new()
	_bold_font.font_names = PackedStringArray(UI_FONT_NAMES)
	_bold_font.font_weight = 800

	_reg_font = SystemFont.new()
	_reg_font.font_names = PackedStringArray(UI_FONT_NAMES)
	_reg_font.font_weight = 600

	_num_font = SystemFont.new()
	_num_font.font_names = PackedStringArray(NUM_FONT_NAMES)
	_num_font.font_weight = 800

	_displayed_cash = GameState.cash
	_current_station = GameState.current_station

	_build_top_left_card()
	_build_top_right_audio_buttons()
	_build_bottom_action_area()
	_build_test_mode_panel()
	_build_bankruptcy_modal()
	if _top_right_margin != null:
		move_child(_top_right_margin, -1)

	_toast = FeedbackToastScript.new()
	add_child(_toast)

	_bankrupt_timer = Timer.new()
	_bankrupt_timer.one_shot = true
	_bankrupt_timer.wait_time = 0.35
	_bankrupt_timer.timeout.connect(_on_bankrupt_timer_timeout)
	add_child(_bankrupt_timer)

	EventBus.money_changed.connect(_on_money_changed)
	EventBus.machine_credit_changed.connect(_on_machine_credit_changed)
	EventBus.tickets_dispensed.connect(_on_tickets_dispensed)
	EventBus.ticket_finished.connect(_on_ticket_finished)
	EventBus.slot_spin_finished.connect(_on_slot_spin_finished)
	EventBus.slot_state_changed.connect(_on_slot_state_changed)
	EventBus.blackjack_round_finished.connect(_on_blackjack_round_finished)
	EventBus.blackjack_state_changed.connect(_on_blackjack_state_changed)
	EventBus.payout_voucher_added.connect(_on_payout_voucher_added)
	EventBus.payout_vouchers_cashed.connect(_on_winning_tickets_cashed)
	EventBus.station_changed.connect(_on_station_changed)
	EventBus.machine_dispensing_changed.connect(_on_machine_dispensing_changed)
	EventBus.machine_hint_changed.connect(_on_machine_hint_changed)
	EventBus.active_ticket_changed.connect(_on_active_ticket_changed)
	EventBus.table_state_changed.connect(_on_table_state_changed)
	EventBus.trash_count_changed.connect(_on_trash_count_changed)
	EventBus.pity_rebate_claimed.connect(_on_pity_rebate_claimed)
	EventBus.upgrade_state_changed.connect(_on_upgrade_state_changed)
	EventBus.loss_streak_changed.connect(_on_loss_streak_changed)
	EventBus.shop_item_hovered.connect(_on_shop_item_hovered)
	EventBus.active_game_changed.connect(_on_active_game_changed)
	EventBus.game_mode_changed.connect(_on_game_mode_changed)
	EventBus.game_mode_unlocked.connect(_on_game_mode_unlocked)
	EventBus.vault_shop_toggled.connect(_on_vault_shop_toggled)
	EventBus.vault_shop_slots_changed.connect(_on_vault_shop_slots_changed)
	EventBus.license_rack_toggled.connect(_on_license_rack_toggled)
	EventBus.license_rack_item_hovered.connect(_on_license_rack_item_hovered)
	EventBus.game_reset.connect(_on_game_reset)
	EventBus.stage_progressed.connect(_on_stage_progressed)
	EventBus.audio_mute_changed.connect(_refresh_mute_buttons)
	EventBus.bgm_mute_changed.connect(_refresh_mute_buttons)
	EventBus.test_mode_changed.connect(_on_test_mode_changed)

	_refresh_all()
	_schedule_bankruptcy_check()


func _process(delta: float) -> void:
	var pulse_cashout: bool = _cashout_action_pulse_style != null and _cashout_bar != null and _cashout_bar.visible
	var pulse_stage: bool = _stage_pay_pulse_style != null and _stage_pay_btn != null and _stage_pay_btn.visible
	if not pulse_cashout and not pulse_stage:
		return
	_pulse_time += delta
	var wave: float = 0.5 + 0.5 * sin(_pulse_time * 4.8)
	if pulse_cashout:
		_cashout_action_pulse_style.border_color = COLOR_AMBER.lerp(Color.WHITE, wave * 0.48)
		_cashout_action_pulse_style.shadow_color = Color(1.0, 0.745, 0.23, 0.32 + wave * 0.42)
	if pulse_stage:
		_stage_pay_pulse_style.border_color = COLOR_AMBER.lerp(Color.WHITE, wave * 0.56)
		_stage_pay_pulse_style.bg_color = Color(0.32, 0.13, 0.03, 0.98).lerp(Color(0.46, 0.21, 0.04, 0.98), wave * 0.65)
		_stage_pay_pulse_style.shadow_color = Color(1.0, 0.745, 0.23, 0.34 + wave * 0.46)


func _input(event: InputEvent) -> void:
	GameState.track_navigation_pointer(event)
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	var switching: bool = GameState.is_station_moving or GameState.is_mode_switching
	if switching and mouse != null and mouse.button_index == MOUSE_BUTTON_LEFT and mouse.pressed:
		if GameState.is_vault_opening:
			EventBus.sfx_requested.emit("button_click", 0.82)
		get_viewport().set_input_as_handled()
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed:
		return
	if (
		key.keycode == KEY_D
		and not key.echo
		and key.ctrl_pressed
		and key.shift_pressed
		and not key.alt_pressed
	):
		_toggle_test_mode()
		get_viewport().set_input_as_handled()
		return
	if key.keycode in [KEY_M, KEY_N] and not key.echo and key.get_modifiers_mask() == 0:
		if key.keycode == KEY_M:
			_toggle_mute()
		else:
			_toggle_bgm()
		get_viewport().set_input_as_handled()
		return
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and key.keycode in [KEY_1, KEY_KP_1, KEY_2, KEY_KP_2, KEY_3, KEY_KP_3, KEY_B, KEY_L, KEY_TAB, KEY_ESCAPE]:
		get_viewport().set_input_as_handled()
		return
	if (_bankrupt_root != null and _bankrupt_root.visible) or GameState.is_mode_switching:
		if key.keycode in [KEY_1, KEY_KP_1, KEY_2, KEY_KP_2, KEY_3, KEY_KP_3, KEY_SPACE, KEY_E, KEY_G, KEY_B, KEY_L, KEY_R, KEY_TAB, KEY_ESCAPE]:
			get_viewport().set_input_as_handled()
	elif GameState.is_station_moving and key.keycode in [KEY_SPACE, KEY_E, KEY_G, KEY_R, KEY_TAB]:
		# 工位键继续交给原有处理器，由 GameState 缓冲。操作键仍受转场保护。
		get_viewport().set_input_as_handled()
	elif GameState.is_station_moving and _current_station == "license_rack" and key.keycode in [KEY_L, KEY_ESCAPE]:
		if not key.echo and key.get_modifiers_mask() == 0:
			GameState.buffer_station_exit()
			get_viewport().set_input_as_handled()


#region UI Builders

func _build_top_left_card() -> void:
	var anchor_margin: MarginContainer = MarginContainer.new()
	anchor_margin.name = "TopLeftMargin"
	anchor_margin.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	anchor_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_margin.add_theme_constant_override("margin_left", 16)
	anchor_margin.add_theme_constant_override("margin_top", 14)
	add_child(anchor_margin)

	var top_left_stack: VBoxContainer = VBoxContainer.new()
	top_left_stack.name = "TopLeftStack"
	top_left_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_left_stack.add_theme_constant_override("separation", 8)
	anchor_margin.add_child(top_left_stack)

	var card: PanelContainer = PanelContainer.new()
	card.name = "AssetStatsCard"
	card.custom_minimum_size = Vector2(204.0, 0.0)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", _make_panel_style(
		COLOR_CARD_BG,
		COLOR_MAGENTA,
		2,
		10,
		15.0,
		10.0,
		Color(0.85, 0.357, 1.0, 0.28),
		12
	))
	top_left_stack.add_child(card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 6)
	card.add_child(vbox)

	# Row 1: Cash
	var cash_row: HBoxContainer = HBoxContainer.new()
	cash_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cash_row.add_theme_constant_override("separation", 12)
	vbox.add_child(cash_row)

	var cash_cap: Label = _make_label("现金", 12, COLOR_LABEL, true)
	cash_cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cash_row.add_child(cash_cap)

	_cash_value_label = _make_num_label("$100", 34, COLOR_AMBER)
	_cash_value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cash_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cash_row.add_child(_cash_value_label)

	var divider: ColorRect = ColorRect.new()
	divider.custom_minimum_size = Vector2(0.0, 1.0)
	divider.color = Color(0.85, 0.357, 1.0, 0.35)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(divider)

	# Row 2: Net Profit / Loss
	var pnl_row: HBoxContainer = HBoxContainer.new()
	pnl_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pnl_row.add_theme_constant_override("separation", 12)
	vbox.add_child(pnl_row)

	var pnl_cap: Label = _make_label("盈亏", 12, COLOR_MUTED, false)
	pnl_cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pnl_row.add_child(pnl_cap)

	_net_profit_value_label = _make_num_label("$0", 20, COLOR_MUTED)
	_net_profit_value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_net_profit_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pnl_row.add_child(_net_profit_value_label)

	_asset_status_row = HFlowContainer.new()
	_asset_status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_asset_status_row.add_theme_constant_override("h_separation", 9)
	_asset_status_row.add_theme_constant_override("v_separation", 3)
	vbox.add_child(_asset_status_row)

	_pending_win_label = _make_label("", 13, COLOR_TEXT, true)
	_pending_win_label.name = "PendingWinLabel"
	_asset_status_row.add_child(_pending_win_label)
	_unopened_label = _make_label("", 13, COLOR_LABEL, true)
	_unopened_label.name = "UnopenedTicketsLabel"
	_asset_status_row.add_child(_unopened_label)
	_pity_ready_badge = _make_label("保底满!", 12, COLOR_CARD_BG, true)
	_pity_ready_badge.name = "PityReadyBadge"
	_pity_ready_badge.add_theme_stylebox_override("normal", _make_panel_style(
		COLOR_LIME, Color.TRANSPARENT, 0, 5, 5.0, 1.0
	))
	_asset_status_row.add_child(_pity_ready_badge)

	# 阶段场租目标紧凑小卡（融入左上角资产卡下方）
	_stage_goal_card = PanelContainer.new()
	_stage_goal_card.name = "StageGoalCard"
	_stage_goal_card.custom_minimum_size = Vector2(204.0, 0.0)
	_stage_goal_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_goal_card.add_theme_stylebox_override("panel", _make_panel_style(
		COLOR_CARD_BG,
		Color(0.85, 0.357, 1.0, 0.75),
		1,
		10,
		12.0,
		8.0,
		Color(0.85, 0.357, 1.0, 0.22),
		10
	))
	top_left_stack.add_child(_stage_goal_card)

	var stage_vb: VBoxContainer = VBoxContainer.new()
	stage_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_vb.add_theme_constant_override("separation", 5)
	_stage_goal_card.add_child(stage_vb)

	var stage_header: HBoxContainer = HBoxContainer.new()
	stage_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_header.add_theme_constant_override("separation", 6)
	stage_vb.add_child(stage_header)

	_stage_title_label = _make_label("阶段 1 · 街角试水", 12, COLOR_AMBER_BRIGHT, true)
	_stage_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_header.add_child(_stage_title_label)

	_stage_progress_value_label = _make_label("$100/$150", 11, COLOR_LABEL, true)
	_stage_progress_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stage_header.add_child(_stage_progress_value_label)

	_stage_progress_bar = ProgressBar.new()
	_stage_progress_bar.name = "StageRentProgressBar"
	_stage_progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_progress_bar.show_percentage = false
	_stage_progress_bar.min_value = 0.0
	_stage_progress_bar.max_value = 150.0
	_stage_progress_bar.value = 100.0
	_stage_progress_bar.custom_minimum_size = Vector2(0.0, 6.0)
	_stage_progress_bar.add_theme_stylebox_override("background", _make_panel_style(
		Color(0.20, 0.10, 0.28, 0.90), Color.TRANSPARENT, 0, 3, 0.0, 0.0
	))
	_stage_progress_fill_style = _make_panel_style(COLOR_AMBER, Color.TRANSPARENT, 0, 3, 0.0, 0.0)
	_stage_progress_bar.add_theme_stylebox_override("fill", _stage_progress_fill_style)
	stage_vb.add_child(_stage_progress_bar)

	_stage_preview_label = _make_label("", 11, COLOR_MUTED, false)
	_stage_preview_label.name = "StageUnlockPreviewLabel"
	_stage_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stage_vb.add_child(_stage_preview_label)

	_stage_pay_btn = _make_action_button("上缴 $150 晋级", Vector2(180.0, 32.0), 13)
	_stage_pay_btn.name = "StagePayRentButton"
	_stage_pay_btn.visible = false
	_stage_pay_pulse_style = _make_panel_style(
		Color(0.32, 0.13, 0.03, 0.98),
		COLOR_AMBER,
		2,
		8,
		10.0,
		5.0,
		Color(1.0, 0.745, 0.23, 0.52),
		12
	)
	var stage_btn_hover: StyleBoxFlat = _make_panel_style(
		Color(0.46, 0.21, 0.04, 0.98),
		COLOR_AMBER_BRIGHT,
		2,
		8,
		10.0,
		5.0,
		Color(1.0, 0.745, 0.23, 0.72),
		14
	)
	var stage_btn_pressed: StyleBoxFlat = _make_panel_style(
		Color(0.24, 0.09, 0.02, 0.98),
		COLOR_AMBER,
		2,
		8,
		10.0,
		5.0
	)
	_stage_pay_btn.add_theme_stylebox_override("normal", _stage_pay_pulse_style)
	_stage_pay_btn.add_theme_stylebox_override("hover", stage_btn_hover)
	_stage_pay_btn.add_theme_stylebox_override("pressed", stage_btn_pressed)
	_stage_pay_btn.add_theme_color_override("font_color", COLOR_AMBER_BRIGHT)
	_stage_pay_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_stage_pay_btn.add_theme_color_override("font_pressed_color", COLOR_AMBER_BRIGHT)
	_stage_pay_btn.pressed.connect(_on_stage_pay_rent_pressed)
	stage_vb.add_child(_stage_pay_btn)

	# 狂热双倍印章充能提示徽章（仅在拥有充能时显示）
	_double_stamp_badge = PanelContainer.new()
	_double_stamp_badge.name = "DoubleStampBadge"
	_double_stamp_badge.custom_minimum_size.x = 204.0
	_double_stamp_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_double_stamp_badge.visible = false
	_double_stamp_badge.add_theme_stylebox_override("panel", _make_panel_style(
		Color(0.24, 0.03, 0.09, 0.94),
		COLOR_RED,
		2,
		10,
		12.0,
		6.0,
		Color(1.0, 0.28, 0.41, 0.35),
		10
	))
	top_left_stack.add_child(_double_stamp_badge)

	var badge_row: HBoxContainer = HBoxContainer.new()
	badge_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_double_stamp_badge.add_child(badge_row)
	var stamp_title: Label = _make_label("狂热双倍  ×2", 15, COLOR_AMBER_BRIGHT, true)
	stamp_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	badge_row.add_child(stamp_title)
	_double_stamp_label = _make_label("", 14, Color.WHITE, true)
	_double_stamp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	badge_row.add_child(_double_stamp_label)

	_near_miss_tape_label = _make_label("", 14, Color.WHITE, true)
	_near_miss_tape_badge = _make_charge_badge("NearMissTapeBadge", "补丁胶带", _near_miss_tape_label, COLOR_AMBER)
	top_left_stack.add_child(_near_miss_tape_badge)
	_slot_lucky_oil_label = _make_label("", 14, Color.WHITE, true)
	_slot_lucky_oil_badge = _make_charge_badge("SlotLuckyOilBadge", "幸运润滑油", _slot_lucky_oil_label, COLOR_LIME)
	top_left_stack.add_child(_slot_lucky_oil_badge)
	_bj_sleeve_swap_label = _make_label("", 14, Color.WHITE, true)
	_bj_sleeve_swap_badge = _make_charge_badge("BjSleeveSwapBadge", "袖口藏牌器", _bj_sleeve_swap_label, Color("#ff6b6b"))
	top_left_stack.add_child(_bj_sleeve_swap_badge)

	# 连输加奖保险单显示当前加成和距下一档的进度
	_cold_streak_badge = PanelContainer.new()
	_cold_streak_badge.name = "ColdStreakBadge"
	_cold_streak_badge.custom_minimum_size.x = 204.0
	_cold_streak_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cold_streak_badge.visible = false
	_cold_streak_badge.add_theme_stylebox_override("panel", _make_panel_style(
		Color(0.18, 0.05, 0.08, 0.94),
		Color("#ff6b4a"),
		2,
		10,
		12.0,
		6.0,
		Color(1.0, 0.42, 0.29, 0.30),
		10
	))
	top_left_stack.add_child(_cold_streak_badge)

	_cold_streak_label = _make_label("连输加奖 +0% · 下档 0/10", 13, Color("#ffd7c4"), true)
	_cold_streak_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var policy_stack: VBoxContainer = VBoxContainer.new()
	policy_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cold_streak_badge.add_child(policy_stack)
	policy_stack.add_child(_cold_streak_label)
	_policy_meter = ProgressBar.new()
	_policy_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_policy_meter.show_percentage = false
	_policy_meter.max_value = Catalog.COLD_STREAK_STEP
	_policy_meter.custom_minimum_size.y = 4.0
	_policy_meter.add_theme_stylebox_override("background", _make_panel_style(Color("#733e40"), Color.TRANSPARENT, 0, 2, 0.0, 0.0))
	_policy_meter.add_theme_stylebox_override("fill", _make_panel_style(COLOR_AMBER, Color.TRANSPARENT, 0, 2, 0.0, 0.0))
	policy_stack.add_child(_policy_meter)


func _make_charge_badge(node_name: String, title: String, count: Label, accent: Color) -> PanelContainer:
	var badge: PanelContainer = PanelContainer.new()
	badge.name = node_name
	badge.custom_minimum_size.x = 204.0
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.visible = false
	badge.add_theme_stylebox_override("panel", _make_panel_style(
		Color(accent.darkened(0.85), 0.94), accent, 2, 10, 12.0, 6.0, Color(accent, 0.30), 10
	))
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(row)
	var caption: Label = _make_label(title, 14, accent, true)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	row.add_child(count)
	return badge


func _build_top_right_audio_buttons() -> void:
	_top_right_margin = MarginContainer.new()
	_top_right_margin.name = "TopRightMargin"
	_top_right_margin.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_top_right_margin.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_top_right_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_right_margin.add_theme_constant_override("margin_right", 16)
	_top_right_margin.add_theme_constant_override("margin_top", 14)
	add_child(_top_right_margin)

	_corner_actions = VBoxContainer.new()
	_corner_actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_corner_actions.add_theme_constant_override("separation", 8)
	_top_right_margin.add_child(_corner_actions)
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.add_theme_constant_override("separation", 8)
	_corner_actions.add_child(row)

	_mute_btn = _make_action_button("音效: 开 [M]", Vector2(118.0, 34.0), 13)
	_mute_btn.name = "AudioMuteButton"
	_mute_btn.focus_mode = Control.FOCUS_NONE
	_mute_btn.pressed.connect(_toggle_mute)
	row.add_child(_mute_btn)
	_bgm_btn = _make_action_button("音乐: 开 [N]", Vector2(118.0, 34.0), 13)
	_bgm_btn.name = "BgmMuteButton"
	_bgm_btn.focus_mode = Control.FOCUS_NONE
	_bgm_btn.pressed.connect(_toggle_bgm)
	row.add_child(_bgm_btn)


func _build_test_mode_panel() -> void:
	_test_mode_panel = PanelContainer.new()
	_test_mode_panel.name = "HiddenTestModePanel"
	_test_mode_panel.custom_minimum_size = Vector2(236.0, 0.0)
	_test_mode_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_test_mode_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_test_mode_panel.visible = GameState.is_test_mode
	_test_mode_panel.add_theme_stylebox_override("panel", _make_panel_style(
		Color(0.06, 0.035, 0.11, 0.94),
		Color("#55ffda"),
		2,
		10,
		10.0,
		8.0,
		Color(0.33, 1.0, 0.85, 0.28),
		12
	))
	_corner_actions.add_child(_test_mode_panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 6)
	_test_mode_panel.add_child(vb)

	var header: HBoxContainer = HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 6)
	vb.add_child(header)

	var title_lbl: Label = _make_label("测试模式 [Ctrl+Shift+D]", 12, Color("#55ffda"), true)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title_lbl)

	var hide_btn: Button = _make_action_button("×", Vector2(24.0, 22.0), 13)
	hide_btn.name = "TestHideButton"
	_apply_button_theme(hide_btn, Color(0.14, 0.07, 0.22, 0.92), Color(0.33, 1.0, 0.85, 0.65), COLOR_TEXT)
	hide_btn.pressed.connect(func() -> void:
		_play_button_click()
		GameState.set_test_mode(false)
	)
	header.add_child(hide_btn)

	var divider: ColorRect = ColorRect.new()
	divider.custom_minimum_size = Vector2(0.0, 1.0)
	divider.color = Color(0.33, 1.0, 0.85, 0.35)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(divider)

	var cash_row: HBoxContainer = HBoxContainer.new()
	cash_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cash_row.add_theme_constant_override("separation", 6)
	vb.add_child(cash_row)

	var add_1k_btn: Button = _make_action_button("+$1,000", Vector2(102.0, 30.0), 13)
	add_1k_btn.name = "TestAddCash1kButton"
	add_1k_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_button_theme(add_1k_btn, Color(0.06, 0.22, 0.14, 0.96), COLOR_LIME, COLOR_LIME)
	add_1k_btn.pressed.connect(_on_test_add_cash_pressed.bind(1000))
	cash_row.add_child(add_1k_btn)

	var add_10k_btn: Button = _make_action_button("+$10,000", Vector2(102.0, 30.0), 13)
	add_10k_btn.name = "TestAddCash10kButton"
	add_10k_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_button_theme(add_10k_btn, Color(0.24, 0.14, 0.03, 0.96), COLOR_AMBER, COLOR_AMBER_BRIGHT)
	add_10k_btn.pressed.connect(_on_test_add_cash_pressed.bind(10000))
	cash_row.add_child(add_10k_btn)

	_test_unlock_btn = _make_action_button("解锁全部执照", Vector2(212.0, 30.0), 13)
	_test_unlock_btn.name = "TestUnlockAllLicensesButton"
	_apply_button_theme(_test_unlock_btn, Color(0.06, 0.17, 0.22, 0.96), Color("#55ffda"), Color("#9cffeb"))
	_test_unlock_btn.pressed.connect(_on_test_unlock_all_pressed)
	vb.add_child(_test_unlock_btn)

	_test_max_upgrades_btn = _make_action_button("满级黑市道具 & 充能", Vector2(212.0, 30.0), 13)
	_test_max_upgrades_btn.name = "TestMaxUpgradesButton"
	_apply_button_theme(_test_max_upgrades_btn, Color(0.22, 0.06, 0.28, 0.96), COLOR_MAGENTA, COLOR_AMBER_BRIGHT)
	_test_max_upgrades_btn.pressed.connect(_on_test_max_upgrades_pressed)
	vb.add_child(_test_max_upgrades_btn)

	var clear_cash_btn: Button = _make_action_button("清空现金 (测破产)", Vector2(212.0, 30.0), 13)
	clear_cash_btn.name = "TestClearCashButton"
	_apply_button_theme(clear_cash_btn, Color(0.25, 0.05, 0.10, 0.96), COLOR_RED, Color("#ff9cb0"))
	clear_cash_btn.pressed.connect(_on_test_clear_cash_pressed)
	vb.add_child(clear_cash_btn)

	var reset_btn: Button = _make_action_button("恢复正常重开 ($100)", Vector2(212.0, 30.0), 13)
	reset_btn.name = "TestResetNormalButton"
	_apply_button_theme(reset_btn, Color(0.14, 0.08, 0.21, 0.96), Color(0.75, 0.56, 0.90, 0.72), COLOR_TEXT)
	reset_btn.pressed.connect(_on_test_reset_normal_pressed)
	vb.add_child(reset_btn)


func _build_bottom_action_area() -> void:
	var bottom_margin: MarginContainer = MarginContainer.new()
	bottom_margin.name = "BottomBarMargin"
	bottom_margin.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_margin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_margin.add_theme_constant_override("margin_left", 20)
	bottom_margin.add_theme_constant_override("margin_right", 20)
	bottom_margin.add_theme_constant_override("margin_bottom", 14)
	add_child(bottom_margin)

	var center_holder: CenterContainer = CenterContainer.new()
	center_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_margin.add_child(center_holder)

	_machine_hint = _make_label("", 16, COLOR_AMBER_BRIGHT, true)
	_machine_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_machine_hint.add_theme_constant_override("outline_size", 5)
	_machine_hint.hide()
	center_holder.add_child(_machine_hint)

	_build_table_bottom_bar(center_holder)
	_build_blackjack_bottom_hint(center_holder)
	_build_cashout_bottom_bar(center_holder)
	_build_vault_bottom_bar(center_holder)
	_build_license_bottom_bar(center_holder)


func _build_table_bottom_bar(parent: CenterContainer) -> void:
	_table_bar = VBoxContainer.new()
	_table_bar.name = "TableActionBar"
	_table_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_table_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_table_bar.add_theme_constant_override("separation", 6)
	_table_bar.visible = false
	parent.add_child(_table_bar)

	var status_center: CenterContainer = CenterContainer.new()
	status_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_table_bar.add_child(status_center)

	_table_status_panel = PanelContainer.new()
	_table_status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_table_status_panel.add_theme_stylebox_override("panel", _make_panel_style(
		COLOR_CARD_BG,
		Color(0.85, 0.357, 1.0, 0.60),
		1,
		10,
		12.0,
		4.0
	))
	status_center.add_child(_table_status_panel)

	_table_status_label = _make_label("", 15, COLOR_AMBER_BRIGHT, true)
	_table_status_panel.add_child(_table_status_label)

	var controls_center: CenterContainer = CenterContainer.new()
	controls_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_table_bar.add_child(controls_center)

	_table_controls_panel = PanelContainer.new()
	_table_controls_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_table_controls_panel.add_theme_stylebox_override("panel", _make_panel_style(
		COLOR_CARD_BG,
		Color(0.85, 0.357, 1.0, 0.72),
		1,
		12,
		10.0,
		7.0,
		Color(0.85, 0.357, 1.0, 0.20),
		10
	))
	controls_center.add_child(_table_controls_panel)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 8)
	_table_controls_panel.add_child(hbox)

	_quick_tear_btn = _make_action_button("快撕 [Space]", Vector2(126.0, 36.0), 14)
	_quick_tear_btn.tooltip_text = "按住 Shift+Space 连撕 / 双击快撕"
	_apply_button_theme(_quick_tear_btn, Color(0.26, 0.07, 0.34, 0.94), COLOR_AMBER, COLOR_AMBER_BRIGHT)
	_quick_tear_btn.pressed.connect(func() -> void:
		_play_button_click()
		EventBus.quick_tear_requested.emit()
	)
	hbox.add_child(_quick_tear_btn)

	_auto_tear_btn = _make_action_button("连撕 [Auto]", Vector2(112.0, 36.0), 14)
	_auto_tear_btn.tooltip_text = _quick_tear_btn.tooltip_text
	_auto_tear_btn.pressed.connect(func() -> void:
		_play_button_click()
		EventBus.auto_tear_toggle_requested.emit()
	)
	hbox.add_child(_auto_tear_btn)

	_flip_btn = _make_action_button("翻面 [右键]", Vector2(110.0, 36.0), 14)
	_apply_button_theme(_flip_btn, Color(0.13, 0.06, 0.19, 0.92), Color(0.85, 0.357, 1.0, 0.65), COLOR_TEXT)
	_flip_btn.pressed.connect(func() -> void:
		_play_button_click()
		EventBus.flip_ticket_requested.emit()
	)
	hbox.add_child(_flip_btn)


func _build_blackjack_bottom_hint(parent: CenterContainer) -> void:
	_bj_hint_panel = PanelContainer.new()
	_bj_hint_panel.name = "BlackjackTableHintBar"
	_bj_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bj_hint_panel.visible = false
	_bj_hint_panel.add_theme_stylebox_override("panel", _make_panel_style(
		Color(0.086, 0.039, 0.125, 0.78),
		Color(0.96, 0.72, 0.25, 0.55),
		1,
		10,
		14.0,
		4.0
	))
	parent.add_child(_bj_hint_panel)

	_bj_hint_label = _make_label("", 13, COLOR_AMBER_BRIGHT, true)
	_bj_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bj_hint_panel.add_child(_bj_hint_label)


func _build_cashout_bottom_bar(parent: CenterContainer) -> void:
	_cashout_bar = PanelContainer.new()
	_cashout_bar.name = "CashoutActionBar"
	_cashout_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cashout_bar.visible = false
	_cashout_bar.add_theme_stylebox_override("panel", _make_panel_style(
		COLOR_CARD_BG,
		Color(1.0, 0.745, 0.23, 0.65),
		1,
		14,
		10.0,
		8.0,
		Color(0.85, 0.357, 1.0, 0.25),
		10
	))
	parent.add_child(_cashout_bar)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 12)
	_cashout_bar.add_child(hbox)

	_cashout_action_btn = _make_action_button("一键兑现 ($0) [E]", Vector2(226.0, 44.0), 15)
	_cashout_action_btn.pressed.connect(func() -> void:
		_play_button_click()
		EventBus.cashout_requested.emit()
	)
	hbox.add_child(_cashout_action_btn)

	var dice_text: String = "掷骰博弈 (×%.2f / ×%.2f) [G]" % [Catalog.CASHOUT_DICE_WIN_MULTIPLIER, Catalog.CASHOUT_DICE_LOSE_MULTIPLIER]
	_cashout_dice_btn = _make_action_button(dice_text, Vector2(228.0, 44.0), 15)
	_cashout_dice_btn.name = "CashoutDiceButton"
	_cashout_dice_btn.visible = false
	_cashout_dice_btn.pressed.connect(func() -> void:
		_play_button_click()
		EventBus.cashout_dice_requested.emit()
	)
	hbox.add_child(_cashout_dice_btn)

func _build_vault_bottom_bar(parent: CenterContainer) -> void:
	_vault_bar = HBoxContainer.new()
	_vault_bar.name = "VaultShopActionBar"
	_vault_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vault_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_vault_bar.add_theme_constant_override("separation", 8)
	_vault_bar.visible = false
	parent.add_child(_vault_bar)

	_vault_hover_card = PanelContainer.new()
	_vault_hover_card.name = "VaultHoverCard"
	_vault_hover_card.custom_minimum_size = Vector2(816.0, 0.0)
	_vault_hover_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_vault_hover_card.add_theme_stylebox_override("panel", _make_panel_style(
		Color(0.075, 0.032, 0.115, 0.94),
		COLOR_AMBER,
		2,
		12,
		18.0,
		6.0,
		Color(1.0, 0.745, 0.23, 0.25),
		12
	))
	_vault_bar.add_child(_vault_hover_card)

	var card_vb: VBoxContainer = VBoxContainer.new()
	card_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vb.add_theme_constant_override("separation", 2)
	_vault_hover_card.add_child(card_vb)

	var header_row: HBoxContainer = HBoxContainer.new()
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_theme_constant_override("separation", 12)
	card_vb.add_child(header_row)

	_vault_item_title_label = _make_label("黑市保险柜", 16, COLOR_AMBER_BRIGHT, true)
	_vault_item_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(_vault_item_title_label)

	_vault_item_price_label = _make_label("", 15, COLOR_LIME, true)
	_vault_item_price_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header_row.add_child(_vault_item_price_label)

	_vault_item_desc_label = _make_label("将准星移至货架商品查看详情，左键点击即可购买。", 14, COLOR_TEXT, false)
	_vault_item_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_vb.add_child(_vault_item_desc_label)

	var actions: VBoxContainer = VBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 6)
	_vault_bar.add_child(actions)

	_close_vault_btn = _make_action_button("关闭保险柜 [B / Esc]", Vector2(200.0, 36.0), 14)
	_apply_button_theme(_close_vault_btn, Color(0.22, 0.06, 0.28, 0.96), COLOR_MAGENTA, COLOR_AMBER_BRIGHT)
	_close_vault_btn.pressed.connect(func() -> void:
		if GameState.navigation_cancelled:
			return
		_play_button_click()
		EventBus.vault_shop_toggle_requested.emit(false)
	)

	_refresh_vault_btn = _make_action_button("刷新货架 ($%d) [R]" % Catalog.SHOP_REFRESH_BASE_COST, Vector2(200.0, 36.0), 14)
	_refresh_vault_btn.name = "VaultRefreshButton"
	_apply_button_theme(_refresh_vault_btn, Color(0.18, 0.11, 0.04, 0.96), COLOR_AMBER, COLOR_AMBER_BRIGHT)
	_refresh_vault_btn.pressed.connect(func() -> void:
		_play_button_click()
		EventBus.vault_shop_refresh_requested.emit()
	)
	actions.add_child(_refresh_vault_btn)
	actions.add_child(_close_vault_btn)


func _build_license_bottom_bar(parent: CenterContainer) -> void:
	_license_bar = VBoxContainer.new()
	_license_bar.name = "LicenseRackActionBar"
	_license_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_license_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_license_bar.add_theme_constant_override("separation", 8)
	_license_bar.visible = false
	parent.add_child(_license_bar)

	_license_hover_card = PanelContainer.new()
	_license_hover_card.name = "LicenseHoverCard"
	_license_hover_card.custom_minimum_size = Vector2(816.0, 0.0)
	_license_hover_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_license_hover_card.add_theme_stylebox_override("panel", _make_panel_style(
		Color(0.075, 0.032, 0.115, 0.94),
		Color("#55ffda"),
		2,
		12,
		18.0,
		6.0,
		Color(0.33, 1.0, 0.85, 0.24),
		12
	))
	_license_bar.add_child(_license_hover_card)

	var card_vb: VBoxContainer = VBoxContainer.new()
	card_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vb.add_theme_constant_override("separation", 2)
	_license_hover_card.add_child(card_vb)

	var header_row: HBoxContainer = HBoxContainer.new()
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_theme_constant_override("separation", 12)
	card_vb.add_child(header_row)

	_license_title_label = _make_label("项目执照陈列架", 16, COLOR_AMBER_BRIGHT, true)
	_license_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(_license_title_label)

	_license_status_label = _make_label("", 15, COLOR_LIME, true)
	_license_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header_row.add_child(_license_status_label)

	_license_desc_label = _make_label("项目执照陈列架 · 悬停查看项目详情，点击未解锁执照购入，点击已解锁执照一键切换；也可随时按 [Tab] 换台。", 14, COLOR_TEXT, false)
	_license_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_vb.add_child(_license_desc_label)

	_close_license_btn = _make_action_button("退出执照架 [L / Esc]", Vector2(200.0, 36.0), 14)
	_close_license_btn.name = "CloseLicenseRackButton"
	_apply_button_theme(_close_license_btn, Color(0.08, 0.18, 0.22, 0.96), Color("#55ffda"), COLOR_AMBER_BRIGHT)
	_close_license_btn.pressed.connect(func() -> void:
		if GameState.navigation_cancelled:
			return
		_play_button_click()
		EventBus.license_rack_toggle_requested.emit(false)
	)
	_close_license_btn.visible = false
	_corner_actions.add_child(_close_license_btn)


func _build_bankruptcy_modal() -> void:
	_bankrupt_root = Control.new()
	_bankrupt_root.name = "BankruptcyModal"
	_bankrupt_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bankrupt_root.visible = false
	_bankrupt_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bankrupt_root)

	_bankrupt_backdrop = ColorRect.new()
	_bankrupt_backdrop.name = "BankruptBackdrop"
	_bankrupt_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bankrupt_backdrop.color = Color(0.03, 0.01, 0.05, 0.80)
	_bankrupt_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bankrupt_root.add_child(_bankrupt_backdrop)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bankrupt_root.add_child(center)

	_bankrupt_card = PanelContainer.new()
	_bankrupt_card.name = "BankruptCard"
	_bankrupt_card.custom_minimum_size = Vector2(440.0, 0.0)
	_bankrupt_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_bankrupt_card.add_theme_stylebox_override("panel", _make_panel_style(
		Color(0.095, 0.035, 0.135, 0.97),
		COLOR_RED,
		2,
		14,
		24.0,
		22.0,
		Color(1.0, 0.28, 0.41, 0.38),
		18
	))
	center.add_child(_bankrupt_card)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 14)
	_bankrupt_card.add_child(vb)

	var title: Label = _make_label("本金不足！还好这是模拟器", 22, COLOR_RED, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	var subtitle: Label = _make_label("现金不足最低 $10 投钞门槛，可洗盘子领取 $20 启动金", 14, COLOR_TEXT, false)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(subtitle)

	var stats_box: PanelContainer = PanelContainer.new()
	stats_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_box.add_theme_stylebox_override("panel", _make_panel_style(
		Color(0.07, 0.03, 0.10, 0.94),
		Color(0.85, 0.357, 1.0, 0.42),
		1,
		10,
		14.0,
		10.0
	))
	vb.add_child(stats_box)

	_bankrupt_stats_label = _make_label("投入 $0 · 赢回 $0", 14, COLOR_AMBER_BRIGHT, true)
	_bankrupt_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats_box.add_child(_bankrupt_stats_label)

	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 12)
	vb.add_child(btn_row)

	var bailout_btn: Button = _make_action_button("去洗盘子领 $20", Vector2(180.0, 42.0), 15)
	_apply_button_theme(bailout_btn, Color(0.06, 0.22, 0.14, 0.96), COLOR_LIME, COLOR_LIME)
	bailout_btn.pressed.connect(_on_bailout_pressed)
	btn_row.add_child(bailout_btn)

	var restart_btn: Button = _make_action_button("满血重开 ($100)", Vector2(170.0, 42.0), 15)
	_apply_button_theme(restart_btn, Color(0.28, 0.08, 0.36, 0.96), COLOR_AMBER, COLOR_AMBER_BRIGHT)
	restart_btn.pressed.connect(_on_restart_pressed)
	btn_row.add_child(restart_btn)

#endregion


#region Signal Handlers & Refresh

func _on_money_changed(new_amount: int, delta: int) -> void:
	_animate_cash(new_amount, delta)
	_refresh_stats()
	_refresh_stage_goal_card()
	_refresh_vault_bar()
	_refresh_license_bar()
	_schedule_bankruptcy_check()


func _on_machine_credit_changed(_new_credit: int) -> void:
	_schedule_bankruptcy_check()


func _on_tickets_dispensed(_tickets: Array) -> void:
	_refresh_stats()
	_refresh_table_bar(GameState.table_state)
	_schedule_bankruptcy_check()


func _on_ticket_finished(_ticket: TicketData) -> void:
	_refresh_stats()
	_refresh_cashout_bar()
	_schedule_bankruptcy_check()


func _on_slot_spin_finished(_result: SlotSpinResult) -> void:
	_refresh_stats()
	_refresh_cashout_bar()
	_schedule_bankruptcy_check()


func _on_slot_state_changed(_state: Dictionary) -> void:
	_refresh_stats()
	_schedule_bankruptcy_check()


func _on_blackjack_round_finished(_result: BlackjackRoundResult) -> void:
	_refresh_stats()
	_refresh_cashout_bar()
	_refresh_table_bar(GameState.table_state)
	_schedule_bankruptcy_check()


func _on_blackjack_state_changed(_state: Dictionary) -> void:
	_refresh_stats()
	_refresh_table_bar(GameState.table_state)
	_schedule_bankruptcy_check()


func _on_payout_voucher_added(_voucher: PayoutVoucher) -> void:
	_refresh_stats()
	_refresh_cashout_bar()
	_schedule_bankruptcy_check()


func _on_winning_tickets_cashed(_total_amount: int, _ticket_count: int) -> void:
	_refresh_stats()
	_refresh_cashout_bar()
	_schedule_bankruptcy_check()


func _on_machine_hint_changed(hint: String) -> void:
	_machine_hint.text = hint
	_machine_hint.visible = _current_station == "machine" and not hint.is_empty()


func _on_station_changed(station_name: String) -> void:
	if station_name != _current_station:
		_machine_hint.hide()
		EventBus.sfx_requested.emit("station_shift", 1.0)
	_current_station = station_name
	_refresh_asset_status()
	if station_name != "vault_shop":
		_hovered_shop_item_id = ""
	if station_name != "license_rack":
		_hovered_license_mode_id = ""
	_refresh_table_bar(GameState.table_state)
	_refresh_cashout_bar()
	_refresh_vault_bar()
	_refresh_license_bar()


func _on_upgrade_state_changed(_item_id: String, _value: int) -> void:
	_refresh_double_stamp_badge()
	_refresh_mode_badges()
	_refresh_asset_status()
	_refresh_cold_streak_badge()
	_refresh_table_bar(GameState.table_state)
	_refresh_cashout_bar()
	_refresh_vault_bar()
	_refresh_test_mode_panel()


func _on_loss_streak_changed(_streak: int) -> void:
	_refresh_cold_streak_badge()


func _on_shop_item_hovered(item_id: String) -> void:
	_hovered_shop_item_id = item_id
	_refresh_vault_bar()


func _on_active_game_changed(_game_id: String) -> void:
	_refresh_mode_badges()
	_refresh_asset_status()
	_refresh_vault_bar()
	_schedule_bankruptcy_check()


func _on_game_mode_changed(_mode_id: String) -> void:
	_machine_hint.hide()
	_refresh_table_bar(GameState.table_state)
	_refresh_license_bar()


func _on_game_mode_unlocked(_mode_id: String) -> void:
	_refresh_license_bar()
	_refresh_test_mode_panel()


func _on_license_rack_toggled(is_open: bool) -> void:
	if not is_open:
		_hovered_license_mode_id = ""
	_refresh_license_bar()


func _on_license_rack_item_hovered(mode_id: String) -> void:
	_hovered_license_mode_id = mode_id
	_refresh_license_bar()


func _on_vault_shop_toggled(is_open: bool) -> void:
	if not is_open:
		_hovered_shop_item_id = ""
	_refresh_vault_bar()


func _on_vault_shop_slots_changed(slots: Array[String], _refresh_cost: int) -> void:
	if not _hovered_shop_item_id.is_empty() and not slots.has(_hovered_shop_item_id):
		_hovered_shop_item_id = ""
	_refresh_vault_bar()


func _on_machine_dispensing_changed(_is_dispensing: bool) -> void:
	_schedule_bankruptcy_check()


func _on_active_ticket_changed(_has_active: bool) -> void:
	_refresh_asset_status()
	_refresh_table_bar(GameState.table_state)
	_schedule_bankruptcy_check()


func _on_table_state_changed(state: Dictionary) -> void:
	_refresh_table_bar(state)


func _on_trash_count_changed(_count: int) -> void:
	_refresh_asset_status()
	_schedule_bankruptcy_check()


func _on_pity_rebate_claimed(_consumed_tickets: int, _cash_amount: int) -> void:
	_refresh_stats()
	_schedule_bankruptcy_check()


func _on_test_mode_changed(_enabled: bool) -> void:
	_refresh_test_mode_panel()


func _toggle_test_mode() -> void:
	_play_button_click()
	var enabled: bool = GameState.toggle_test_mode()
	EventBus.toast_requested.emit(
		"隐藏测试模式已开启 [Ctrl+Shift+D]" if enabled else "隐藏测试模式已隐藏",
		"normal"
	)


func _on_test_add_cash_pressed(amount: int) -> void:
	_play_button_click()
	GameState.debug_add_cash(amount)
	EventBus.toast_requested.emit(
		"测试模式：已注入现金 +$%d（当前 $%d）" % [amount, GameState.cash],
		"win"
	)


func _on_test_unlock_all_pressed() -> void:
	_play_button_click()
	var count: int = GameState.debug_unlock_all_game_modes()
	if count > 0:
		EventBus.toast_requested.emit(
			"测试模式：已解锁全部 %d 项剩余执照，按 [Tab] 或去执照架切换" % count,
			"win"
		)
	else:
		EventBus.toast_requested.emit("测试模式：全部项目执照均已解锁", "normal")


func _on_test_max_upgrades_pressed() -> void:
	_play_button_click()
	var changed: int = GameState.debug_max_all_upgrades(10)
	if changed > 0:
		EventBus.toast_requested.emit("测试模式：黑市道具已全部满级，消耗品充能已补足至 10 次", "jackpot")
	else:
		EventBus.toast_requested.emit("测试模式：黑市道具已满级且充能充足", "normal")


func _on_test_clear_cash_pressed() -> void:
	_play_button_click()
	GameState.debug_clear_cash(true)
	if GameState.is_bankrupt():
		EventBus.toast_requested.emit("测试模式：现金与机台额度已清空，触发破产测试", "meme")
	else:
		EventBus.toast_requested.emit("测试模式：现金与机台额度已清空（仍有未结算票据/奖金/可回收废票）", "normal")


func _on_test_reset_normal_pressed() -> void:
	_play_button_click()
	_hide_bankruptcy_modal()
	GameState.reset_game(GameState.DEFAULT_STARTING_CASH)


func _toggle_mute() -> void:
	var next_muted: bool = not GameState.is_muted
	GameState.set_muted(next_muted)
	if not next_muted:
		_play_button_click()


func _toggle_bgm() -> void:
	GameState.set_bgm_muted(not GameState.is_bgm_muted)
	_play_button_click()


func _play_button_click() -> void:
	EventBus.sfx_requested.emit("button_click", randf_range(0.97, 1.04))


func _on_game_reset() -> void:
	_machine_hint.hide()
	_hide_bankruptcy_modal()
	if _bankrupt_timer != null:
		_bankrupt_timer.stop()
	if _cash_tween != null and _cash_tween.is_valid():
		_cash_tween.kill()
	_displayed_cash = GameState.cash
	_current_station = GameState.current_station
	_hovered_shop_item_id = ""
	_hovered_license_mode_id = ""
	_refresh_all()


func _on_stage_progressed(_new_stage: int, _unlock_summary: String) -> void:
	_refresh_stats()
	_refresh_stage_goal_card()
	_refresh_double_stamp_badge()
	_schedule_bankruptcy_check()


func _on_stage_pay_rent_pressed() -> void:
	if not GameState.can_pay_stage_rent():
		return
	var cleared_cfg: Stages.StageTierConfig = GameState.get_current_stage_config()
	if not GameState.pay_stage_rent():
		return
	var next_cfg: Stages.StageTierConfig = GameState.get_current_stage_config()
	EventBus.sfx_requested.emit("cash_register", 1.06)
	EventBus.sfx_requested.emit("win_big", 1.04)
	EventBus.toast_requested.emit(
		"✦ 晋级%s！%s" % [next_cfg.get_header_text(), cleared_cfg.unlock_summary],
		"jackpot"
	)


func _refresh_all() -> void:
	_set_displayed_cash(GameState.cash)
	_refresh_stats()
	_refresh_stage_goal_card()
	_refresh_double_stamp_badge()
	_refresh_mode_badges()
	_refresh_cold_streak_badge()
	_refresh_mute_buttons()
	_refresh_test_mode_panel()
	_refresh_table_bar(GameState.table_state)
	_refresh_cashout_bar()
	_refresh_vault_bar()
	_refresh_license_bar()


func _refresh_test_mode_panel() -> void:
	if _test_mode_panel == null:
		return
	_test_mode_panel.visible = GameState.is_test_mode
	if not GameState.is_test_mode:
		return

	if _test_unlock_btn != null:
		var all_modes: Array[GameModeConfig] = GameModeRegistry.get_all_modes()
		var total_count: int = all_modes.size()
		var unlocked_count: int = 0
		for cfg: GameModeConfig in all_modes:
			if cfg != null and GameState.is_game_mode_unlocked(cfg.mode_id):
				unlocked_count += 1
		if unlocked_count >= total_count:
			_test_unlock_btn.text = "✓ 全部执照已解锁 (%d/%d)" % [unlocked_count, total_count]
		else:
			_test_unlock_btn.text = "解锁全部执照 (%d/%d)" % [unlocked_count, total_count]

	if _test_max_upgrades_btn != null:
		var all_perm_maxed: bool = true
		for item: Catalog.ShopItemData in Catalog.get_all_items():
			if item != null and item.item_type != Catalog.TYPE_CONSUMABLE:
				if not GameState.is_shop_item_maxed(item.item_id):
					all_perm_maxed = false
					break
		if all_perm_maxed:
			_test_max_upgrades_btn.text = "✓ 道具已满级 (补充能至10)"
		else:
			_test_max_upgrades_btn.text = "满级黑市道具 & 充能"


func _refresh_stage_goal_card() -> void:
	if _stage_goal_card == null:
		return
	var cfg: Stages.StageTierConfig = GameState.get_current_stage_config()
	if cfg == null:
		_stage_goal_card.visible = false
		return
	_stage_goal_card.visible = true
	var can_pay: bool = GameState.can_pay_stage_rent()
	_stage_title_label.text = cfg.get_header_text()
	_stage_title_label.add_theme_color_override("font_color", COLOR_LIME if can_pay else COLOR_AMBER_BRIGHT)
	_stage_progress_value_label.text = "$%d/$%d" % [GameState.cash, cfg.rent_cost]
	_stage_progress_value_label.add_theme_color_override("font_color", COLOR_LIME if can_pay else COLOR_LABEL)
	_stage_progress_bar.max_value = float(maxi(1, cfg.rent_cost))
	_stage_progress_bar.value = float(clampi(GameState.cash, 0, cfg.rent_cost))
	if _stage_progress_fill_style != null:
		_stage_progress_fill_style.bg_color = COLOR_LIME if can_pay else COLOR_AMBER
	_stage_preview_label.text = "晋级: %s" % cfg.unlock_summary
	_stage_preview_label.add_theme_color_override("font_color", COLOR_TEXT if can_pay else COLOR_MUTED)
	_stage_goal_card.add_theme_stylebox_override("panel", _make_panel_style(
		COLOR_CARD_BG,
		COLOR_AMBER if can_pay else Color(0.85, 0.357, 1.0, 0.75),
		2 if can_pay else 1,
		10,
		12.0,
		8.0,
		Color(1.0, 0.745, 0.23, 0.32) if can_pay else Color(0.85, 0.357, 1.0, 0.22),
		12 if can_pay else 10
	))
	_stage_pay_btn.visible = can_pay
	if can_pay:
		_stage_pay_btn.text = "上缴 $%d 晋级" % cfg.rent_cost


func _refresh_double_stamp_badge() -> void:
	if _double_stamp_badge == null or _double_stamp_label == null:
		return
	var charges: int = GameState.double_stamp_charges
	_double_stamp_badge.visible = charges > 0
	if charges > 0:
		_double_stamp_label.text = "余 %d 次" % charges


func _refresh_mode_badges() -> void:
	var mode: String = GameState.active_game_mode
	var tape: int = GameState.near_miss_tape_charges
	var oil: int = GameState.slot_lucky_oil_charges
	var sleeve: int = GameState.bj_sleeve_swap_charges
	_near_miss_tape_badge.visible = mode == GameModeRegistry.MODE_PULL_TAB and tape > 0
	_slot_lucky_oil_badge.visible = mode == GameModeRegistry.MODE_SLOT_MACHINE and oil > 0
	_bj_sleeve_swap_badge.visible = mode == GameModeRegistry.MODE_TABLE_GAME and sleeve > 0
	_near_miss_tape_label.text = "×%d" % tape
	_slot_lucky_oil_label.text = "×%d" % oil
	_bj_sleeve_swap_label.text = "×%d" % sleeve


func _refresh_cold_streak_badge() -> void:
	if _cold_streak_badge == null or _cold_streak_label == null:
		return
	var owned: bool = GameState.has_upgrade(Catalog.ID_COLD_STREAK_POLICY)
	_cold_streak_badge.visible = owned
	if not owned:
		return
	var streak: int = GameState.loss_streak
	var stacks: int = Catalog.get_cold_streak_stacks(streak)
	var capped: bool = stacks >= Catalog.COLD_STREAK_MAX_STACKS
	var progress: int = Catalog.COLD_STREAK_STEP if capped else streak % Catalog.COLD_STREAK_STEP
	_policy_meter.value = progress
	if capped:
		_cold_streak_label.text = "连输加奖 +100% · 已封顶"
		_cold_streak_label.add_theme_color_override("font_color", COLOR_AMBER_BRIGHT)
	else:
		_cold_streak_label.text = "连输加奖 +%d%% · 下档 %d/%d" % [stacks * 10, progress, Catalog.COLD_STREAK_STEP]
		_cold_streak_label.add_theme_color_override(
			"font_color",
			COLOR_AMBER_BRIGHT if stacks > 0 else Color("#ffd7c4")
		)


func _refresh_mute_buttons(_muted: bool = false) -> void:
	_style_audio_button(_mute_btn, GameState.is_muted, "音效", "M")
	_style_audio_button(_bgm_btn, GameState.is_bgm_muted, "音乐", "N")


func _style_audio_button(button: Button, muted: bool, caption: String, shortcut: String) -> void:
	button.text = "%s: %s [%s]" % [caption, "关" if muted else "开", shortcut]
	var bg: Color = Color(0.24, 0.05, 0.12, 0.94) if muted else COLOR_CARD_BG
	var border: Color = COLOR_RED if muted else COLOR_MAGENTA
	var font_col: Color = Color("#ff9cb0") if muted else COLOR_AMBER_BRIGHT
	var shadow_col: Color = Color(1.0, 0.28, 0.41, 0.28) if muted else Color(0.85, 0.357, 1.0, 0.24)
	var normal: StyleBoxFlat = _make_panel_style(bg, border, 2 if muted else 1, 16, 14.0, 5.0, shadow_col, 8)
	var hover: StyleBoxFlat = _make_panel_style(bg.lightened(0.14), border.lightened(0.16), 2, 16, 14.0, 5.0, shadow_col, 10)
	var pressed: StyleBoxFlat = _make_panel_style(bg.darkened(0.12), border, 2, 16, 14.0, 5.0, shadow_col, 6)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_color_override("font_color", font_col)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", font_col)


func _animate_cash(target: int, delta: int) -> void:
	if _cash_tween != null and _cash_tween.is_valid():
		_cash_tween.kill()
	if delta == 0 or target == _displayed_cash:
		_set_displayed_cash(target)
		_cash_value_label.add_theme_color_override("font_color", COLOR_AMBER)
		return

	var start_val: int = _displayed_cash
	var flash_color: Color = COLOR_LIME if delta > 0 else COLOR_RED
	_cash_value_label.add_theme_color_override("font_color", flash_color)
	_cash_value_label.pivot_offset = _cash_value_label.size * 0.5

	_cash_tween = create_tween()
	_cash_tween.tween_method(_set_displayed_cash, start_val, target, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_cash_tween.parallel().tween_property(_cash_value_label, "scale", Vector2(1.12, 1.12), 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_cash_tween.tween_property(_cash_value_label, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_cash_tween.tween_callback(func() -> void:
		if is_instance_valid(_cash_value_label):
			_cash_value_label.add_theme_color_override("font_color", COLOR_AMBER)
	)


func _set_displayed_cash(value: int) -> void:
	_displayed_cash = value
	if _cash_value_label != null:
		_cash_value_label.text = "$%d" % value


func _refresh_asset_status() -> void:
	var pending: int = GameState.get_pending_win_total()
	var unopened: int = GameState.unopened_tickets.size()
	_pending_win_label.visible = pending > 0
	if pending > 0:
		_pending_win_label.text = "待兑 $%d" % pending
		_pending_win_label.add_theme_color_override("font_color", COLOR_AMBER_BRIGHT if pending >= Catalog.VIP_CASHOUT_THRESHOLD else COLOR_TEXT)
	_unopened_label.visible = unopened > 0 and _current_station != "table" and GameState.active_game_mode == GameModeRegistry.MODE_PULL_TAB
	if _unopened_label.visible:
		_unopened_label.text = "待撕 %d 张" % unopened
	_pity_ready_badge.visible = GameState.trash_count >= GameState.pity_tickets_required
	_asset_status_row.visible = _pending_win_label.visible or _unopened_label.visible or _pity_ready_badge.visible


func _refresh_stats() -> void:
	_refresh_asset_status()
	if _net_profit_value_label == null:
		return
	var net: int = GameState.get_net_profit()
	if net > 0:
		_net_profit_value_label.text = "+$%d" % net
		_net_profit_value_label.add_theme_color_override("font_color", COLOR_LIME)
	elif net < 0:
		_net_profit_value_label.text = "-$%d" % absi(net)
		_net_profit_value_label.add_theme_color_override("font_color", COLOR_RED)
	else:
		_net_profit_value_label.text = "$0"
		_net_profit_value_label.add_theme_color_override("font_color", COLOR_MUTED)


func _refresh_table_bar(state: Dictionary) -> void:
	if _bj_hint_panel != null:
		var show_bj: bool = _current_station == "table" and GameState.active_game_mode == GameModeRegistry.MODE_TABLE_GAME
		_bj_hint_panel.visible = show_bj
		if show_bj and _bj_hint_label != null:
			var bj_st: Dictionary = GameState.blackjack_state
			var cur_bet: int = int(bj_st.get("bet", BlackjackConfig.DEFAULT_BET))
			var sleeve_suffix: String = ""
			if GameState.bj_sleeve_swap_charges > 0:
				var auto_on: bool = bool(bj_st.get("auto_sleeve_enabled", true))
				sleeve_suffix = " [V]袖口:%s" % ("开" if auto_on else "关")
			_bj_hint_label.text = "筹码 $%d · 注额 $%d · [Space]发牌 [H]要牌 [S]停牌 [D]加倍 [P]分牌 [C]切注 [2]补筹%s" % [
				GameState.machine_credit, cur_bet, sleeve_suffix
			]
	if _table_bar == null:
		return
	if _current_station != "table" or GameState.active_game_mode != GameModeRegistry.MODE_PULL_TAB:
		_table_bar.visible = false
		return

	var has_active: bool = bool(state.get("has_active", false))
	var unopened: int = GameState.unopened_tickets.size()
	var has_tickets: bool = has_active or unopened > 0

	if not has_tickets:
		_table_bar.visible = false
		return

	var quick_word: String = "快撕"
	var auto_word: String = "连撕"

	_table_bar.visible = true
	_quick_tear_btn.visible = true
	_auto_tear_btn.visible = true
	_flip_btn.visible = has_active

	if not has_active:
		_table_status_panel.visible = false
		if has_tickets:
			_quick_tear_btn.text = "%s [Space]" % quick_word
			_quick_tear_btn.disabled = false
			_auto_tear_btn.text = "%s [Auto]" % auto_word
			_apply_button_theme(_auto_tear_btn, Color(0.13, 0.06, 0.19, 0.92), Color(0.85, 0.357, 1.0, 0.65), COLOR_TEXT)
			_auto_tear_btn.disabled = false
		return

	var title: String = str(state.get("title", ""))
	var price: int = int(state.get("price", 0))
	var total_payout: int = int(state.get("total_payout", 0))
	var ticket_flying: bool = bool(state.get("ticket_flying", false))
	var ready_to_settle: bool = bool(state.get("ready_to_settle", false))
	var big_win_pause: bool = bool(state.get("big_win_pause", false))
	var auto_tear: bool = bool(state.get("auto_tear", false))

	_table_status_panel.visible = true
	var stamp_suffix: String = "  ·  ×2 余%d" % GameState.double_stamp_charges if GameState.double_stamp_charges > 0 else ""
	if big_win_pause:
		_table_status_label.text = "★ 大奖 $%d！%s" % [total_payout, stamp_suffix]
		_table_status_label.add_theme_color_override("font_color", COLOR_AMBER_BRIGHT)
		_quick_tear_btn.text = "继续 [Space]"
	elif ready_to_settle:
		_table_status_label.text = ("%s · +$%d" % [title, total_payout] if total_payout > 0 else "%s · 未中奖" % title) + stamp_suffix
		_table_status_label.add_theme_color_override("font_color", COLOR_LIME if total_payout > 0 else COLOR_MUTED)
		_quick_tear_btn.text = "下一张 [Space]"
	else:
		_table_status_label.text = "%s $%d · 余 %d 张%s" % [title, price, unopened, stamp_suffix]
		_table_status_label.add_theme_color_override("font_color", COLOR_AMBER_BRIGHT)
		_quick_tear_btn.text = "%s [Space]" % quick_word

	var status_width: float = _bold_font.get_string_size(_table_status_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	_table_status_label.add_theme_font_size_override("font_size", clampi(floori(15.0 * 720.0 / maxf(1.0, status_width)), 12, 15))
	_quick_tear_btn.disabled = ticket_flying
	_flip_btn.disabled = ticket_flying

	if auto_tear and big_win_pause:
		_auto_tear_btn.text = "%s [暂停]" % auto_word
		_apply_button_theme(_auto_tear_btn, Color(0.32, 0.18, 0.04, 0.96), COLOR_AMBER, COLOR_AMBER_BRIGHT)
	elif auto_tear:
		_auto_tear_btn.text = "%s [开]" % auto_word
		_apply_button_theme(_auto_tear_btn, Color(0.06, 0.25, 0.16, 0.98), COLOR_LIME, Color.WHITE)
	else:
		_auto_tear_btn.text = "%s [Auto]" % auto_word
		_apply_button_theme(_auto_tear_btn, Color(0.13, 0.06, 0.19, 0.92), Color(0.85, 0.357, 1.0, 0.65), COLOR_TEXT)
	_auto_tear_btn.disabled = false


func _refresh_cashout_bar() -> void:
	if _cashout_bar == null:
		return
	var at_cashout: bool = _current_station == "cashout"
	var pending: int = GameState.get_pending_win_total() if at_cashout else 0
	var show_cashout_btn: bool = pending > 0
	var show_dice_btn: bool = pending > 0 and _cashout_dice_btn != null and GameState.has_upgrade(Catalog.ID_CASHOUT_DICE)
	_cashout_bar.visible = at_cashout and (show_cashout_btn or show_dice_btn)
	_cashout_action_btn.visible = show_cashout_btn
	if _cashout_dice_btn != null:
		_cashout_dice_btn.visible = show_dice_btn
	if not _cashout_bar.visible:
		_cashout_action_pulse_style = null
		return

	var vip_bonus: int = GameState.get_vip_cashout_bonus(pending)
	if vip_bonus > 0:
		_cashout_action_btn.text = "一键兑现 ($%d +$%d VIP) [E]" % [pending, vip_bonus]
	else:
		_cashout_action_btn.text = "一键兑现 ($%d) [E]" % pending
	var text_width: float = _bold_font.get_string_size(_cashout_action_btn.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	_cashout_action_btn.custom_minimum_size.x = maxf(226.0, ceilf(text_width) + 38.0)
	_cashout_action_btn.disabled = false
	var sb: StyleBoxFlat = _make_panel_style(
		Color(0.30, 0.10, 0.38, 0.98),
		COLOR_AMBER,
		2,
		10,
		16.0,
		8.0,
		Color(1.0, 0.745, 0.23, 0.48),
		12
	)
	var hover: StyleBoxFlat = _make_panel_style(
		Color(0.40, 0.14, 0.48, 0.98),
		COLOR_AMBER_BRIGHT,
		2,
		10,
		16.0,
		8.0,
		Color(1.0, 0.745, 0.23, 0.65),
		14
	)
	_cashout_action_btn.add_theme_stylebox_override("normal", sb)
	_cashout_action_btn.add_theme_stylebox_override("hover", hover)
	_cashout_action_btn.add_theme_stylebox_override("pressed", sb)
	_cashout_action_btn.add_theme_color_override("font_color", COLOR_AMBER_BRIGHT)
	_cashout_action_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_cashout_action_btn.add_theme_color_override("font_pressed_color", COLOR_AMBER_BRIGHT)
	_cashout_action_pulse_style = sb

	if show_dice_btn:
		var dice_w: float = _bold_font.get_string_size(_cashout_dice_btn.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		_cashout_dice_btn.custom_minimum_size.x = maxf(228.0, ceilf(dice_w) + 36.0)
		_cashout_dice_btn.disabled = false
		var dice_normal: StyleBoxFlat = _make_panel_style(
			Color(0.34, 0.05, 0.21, 0.98),
			Color("#ff47a3"),
			2,
			10,
			16.0,
			8.0,
			Color(1.0, 0.28, 0.64, 0.42),
			12
		)
		var dice_hover: StyleBoxFlat = _make_panel_style(
			Color(0.46, 0.08, 0.28, 0.98),
			COLOR_AMBER_BRIGHT,
			2,
			10,
			16.0,
			8.0,
			Color(1.0, 0.745, 0.23, 0.58),
			14
		)
		_cashout_dice_btn.add_theme_stylebox_override("normal", dice_normal)
		_cashout_dice_btn.add_theme_stylebox_override("hover", dice_hover)
		_cashout_dice_btn.add_theme_stylebox_override("pressed", dice_normal)
		_cashout_dice_btn.add_theme_color_override("font_color", COLOR_AMBER_BRIGHT)
		_cashout_dice_btn.add_theme_color_override("font_hover_color", Color.WHITE)
		_cashout_dice_btn.add_theme_color_override("font_pressed_color", COLOR_AMBER_BRIGHT)


func _refresh_vault_bar() -> void:
	if _vault_bar == null:
		return
	var at_vault: bool = _current_station == "vault_shop"
	_vault_bar.visible = at_vault
	_sync_toast_scale()
	if not at_vault:
		return

	var refresh_cost: int = GameState.get_shop_refresh_cost()
	var has_candidates: bool = not GameState.get_available_shop_candidates().is_empty()
	_refresh_vault_btn.text = "刷新货架 ($%d) [R]" % refresh_cost if has_candidates else "货源已满级 [R]"
	_refresh_vault_btn.disabled = not has_candidates or GameState.cash < refresh_cost

	if _hovered_shop_item_id.is_empty():
		var game_name: String = Catalog.get_game_display_name(GameState.active_game_id)
		_vault_item_title_label.text = "装甲保险柜 · 上层全馆通用 / 下层%s专精" % game_name
		_vault_item_title_label.add_theme_color_override("font_color", COLOR_AMBER_BRIGHT)
		_vault_item_price_label.text = "现金 $%d" % GameState.cash
		_vault_item_price_label.add_theme_color_override("font_color", COLOR_AMBER)
		_vault_item_desc_label.text = "悬停查看详情，左键购买，按 R 付费刷新。点击柜外或柜边返回。"
		return

	var item: Catalog.ShopItemData = Catalog.get_item(_hovered_shop_item_id)
	if item == null:
		return
	var level: int = GameState.get_upgrade_level(item.item_id)
	var maxed: bool = GameState.is_shop_item_maxed(item.item_id)
	var price: int = GameState.get_shop_item_price(item.item_id)
	var affordable: bool = (not maxed) and price > 0 and GameState.cash >= price
	var scope_prefix: String = "[%s] " % item.scope_label
	var title_color: Color = COLOR_AMBER_BRIGHT if item.scope == Catalog.SCOPE_GLOBAL else Color("#7affea")
	_vault_item_title_label.add_theme_color_override("font_color", title_color)

	if item.item_type == Catalog.TYPE_CONSUMABLE:
		_vault_item_title_label.text = "%s%s（当前充能: %d 次）" % [scope_prefix, item.display_name, level]
		_vault_item_price_label.text = "$%d · 点击购入 +%d次" % [price, item.charge_grant] if affordable else "$%d（现金不足）" % price
		_vault_item_price_label.add_theme_color_override("font_color", COLOR_LIME if affordable else COLOR_RED)
	elif maxed:
		_vault_item_title_label.text = "%s%s（已满级）" % [scope_prefix, item.display_name] if item.max_level > 1 else "%s%s（已拥有）" % [scope_prefix, item.display_name]
		_vault_item_price_label.text = "✓ 已生效"
		_vault_item_price_label.add_theme_color_override("font_color", COLOR_LIME)
	elif item.item_type == Catalog.TYPE_TIERED:
		_vault_item_title_label.text = "%s%s（Lv.%d / %d）" % [scope_prefix, item.display_name, level, item.max_level]
		_vault_item_price_label.text = "$%d · 点击升级至 Lv.%d" % [price, level + 1] if affordable else "$%d（现金不足）" % price
		_vault_item_price_label.add_theme_color_override("font_color", COLOR_LIME if affordable else COLOR_RED)
	else:
		_vault_item_title_label.text = "%s%s" % [scope_prefix, item.display_name]
		_vault_item_price_label.text = "$%d · 点击购买" % price if affordable else "$%d（现金不足）" % price
		_vault_item_price_label.add_theme_color_override("font_color", COLOR_LIME if affordable else COLOR_RED)

	_vault_item_desc_label.text = item.description


func _sync_toast_scale() -> void:
	if _toast == null:
		return
	var compact: bool = _current_station == "vault_shop" or _current_station == "license_rack"
	_toast.pivot_offset = Vector2(_toast.size.x * 0.5, 0.0)
	_toast.scale = Vector2.ONE * 0.74 if compact else Vector2.ONE


func _refresh_license_bar() -> void:
	if _license_bar == null:
		return
	var at_rack: bool = _current_station == "license_rack"
	_license_bar.visible = at_rack
	if _close_license_btn != null:
		_close_license_btn.visible = at_rack
	_sync_toast_scale()
	if not at_rack:
		return

	var all_modes: Array[GameModeConfig] = GameModeRegistry.get_all_modes()
	var total_count: int = all_modes.size()
	var unlocked_count: int = 0
	for m: GameModeConfig in all_modes:
		if GameState.is_game_mode_unlocked(m.mode_id):
			unlocked_count += 1

	if _hovered_license_mode_id.is_empty():
		_license_title_label.text = "项目执照陈列架 · 已解锁 %d / %d" % [unlocked_count, total_count]
		_license_title_label.add_theme_color_override("font_color", COLOR_AMBER_BRIGHT)
		_license_status_label.text = "现金 $%d" % GameState.cash
		_license_status_label.add_theme_color_override("font_color", COLOR_AMBER)
		_license_desc_label.text = "项目执照陈列架 · 悬停查看项目详情，点击未解锁执照购入，点击已解锁执照一键切换；也可随时按 [Tab] 换台。"
		return

	var cfg: GameModeConfig = GameModeRegistry.get_mode(_hovered_license_mode_id)
	if cfg == null:
		return
	var is_active: bool = GameState.active_game_mode == cfg.mode_id
	var is_unlocked: bool = GameState.is_game_mode_unlocked(cfg.mode_id)
	var lic: Catalog.ShopItemData = (
		Catalog.get_license_item(cfg.contract_item_id) if not cfg.contract_item_id.is_empty()
		else Catalog.get_license_for_mode(cfg.mode_id)
	)
	var cost: int = lic.get_price_for_level(0) if lic != null else cfg.unlock_price
	var affordable: bool = (not is_unlocked) and cost > 0 and GameState.cash >= cost

	_license_title_label.text = "[%s] %s" % [cfg.stake_tier_label, cfg.display_name]
	_license_title_label.add_theme_color_override("font_color", COLOR_AMBER_BRIGHT)
	if is_active:
		_license_status_label.text = "● 当前运行中"
		_license_status_label.add_theme_color_override("font_color", COLOR_LIME)
	elif is_unlocked:
		_license_status_label.text = "✓ 已解锁 · 点击切换"
		_license_status_label.add_theme_color_override("font_color", Color("#7affea"))
	elif affordable:
		_license_status_label.text = "$%d · 点击购入执照" % cost
		_license_status_label.add_theme_color_override("font_color", COLOR_LIME)
	else:
		_license_status_label.text = "$%d（现金不足）" % cost
		_license_status_label.add_theme_color_override("font_color", COLOR_RED)
	_license_desc_label.text = cfg.description

#endregion


#region Bankruptcy Flow

func _schedule_bankruptcy_check() -> void:
	if _bankrupt_timer == null or _bankrupt_root == null:
		return
	if _bankrupt_root.visible:
		if not GameState.is_bankrupt():
			_hide_bankruptcy_modal()
		return
	if not GameState.is_bankrupt():
		_bankrupt_timer.stop()
	elif _bankrupt_timer.is_stopped():
		_bankrupt_timer.start()


func _on_bankrupt_timer_timeout() -> void:
	if not GameState.is_bankrupt():
		return
	_show_bankruptcy_modal()


func _show_bankruptcy_modal() -> void:
	if _bankrupt_root == null or _bankrupt_root.visible:
		return
	var net: int = GameState.get_net_profit()
	var net_str: String = "+$%d" % net if net > 0 else ("-$%d" % absi(net) if net < 0 else "$0")
	_bankrupt_stats_label.text = "累计投入 $%d · 累计赢回 $%d · 净盈亏 %s" % [
		GameState.total_spent,
		GameState.total_won,
		net_str
	]
	_bankrupt_root.visible = true
	EventBus.sfx_requested.emit("bankrupt_sting", 1.0)
	_bankrupt_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_bankrupt_root.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_bankrupt_card.scale = Vector2(0.92, 0.92)
	_center_bankrupt_pivot_deferred()
	var tw: Tween = create_tween()
	tw.tween_property(_bankrupt_root, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_bankrupt_card, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _center_bankrupt_pivot_deferred() -> void:
	await get_tree().process_frame
	if is_instance_valid(_bankrupt_card):
		_bankrupt_card.pivot_offset = _bankrupt_card.size * 0.5


func _hide_bankruptcy_modal() -> void:
	if _bankrupt_root == null:
		return
	_bankrupt_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bankrupt_root.visible = false


func _on_bailout_pressed() -> void:
	_play_button_click()
	_hide_bankruptcy_modal()
	GameState.claim_bailout(20)
	EventBus.sfx_requested.emit("bailout_coins", 1.0)
	EventBus.toast_requested.emit("洗盘子领到 $20 复活金！", "meme")


func _on_restart_pressed() -> void:
	_play_button_click()
	_hide_bankruptcy_modal()
	GameState.reset_game(100)

#endregion


#region Style Helpers

func _make_label(text: String, font_size: int, color: Color, bold: bool) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_override("font", _bold_font if bold else _reg_font)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


func _make_num_label(text: String, font_size: int, color: Color) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_override("font", _num_font)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


func _make_action_button(caption: String, min_size: Vector2, font_size: int) -> Button:
	var btn: Button = Button.new()
	btn.text = caption
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = min_size
	btn.add_theme_font_override("font", _bold_font)
	btn.add_theme_font_size_override("font_size", font_size)
	return btn


func _make_panel_style(
	bg: Color,
	border: Color,
	border_width: int,
	radius: int,
	pad_x: float,
	pad_y: float,
	shadow_col: Color = Color(0.0, 0.0, 0.0, 0.0),
	shadow_px: int = 0
) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	if shadow_px > 0:
		sb.shadow_color = shadow_col
		sb.shadow_size = shadow_px
	return sb


func _apply_button_theme(btn: Button, bg: Color, border: Color, font_color: Color) -> void:
	var normal: StyleBoxFlat = _make_panel_style(bg, border, 1, 8, 10.0, 6.0)
	var hover: StyleBoxFlat = _make_panel_style(bg.lightened(0.16), border.lightened(0.18), 2, 8, 10.0, 6.0)
	var pressed: StyleBoxFlat = _make_panel_style(bg.darkened(0.12), border, 2, 8, 10.0, 6.0)
	var disabled_sb: StyleBoxFlat = _make_panel_style(
		Color(0.085, 0.055, 0.12, 0.65),
		Color(0.30, 0.22, 0.38, 0.42),
		1,
		8,
		10.0,
		6.0
	)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled_sb)
	btn.add_theme_color_override("font_color", font_color)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", font_color)
	btn.add_theme_color_override("font_disabled_color", Color(0.50, 0.42, 0.58, 0.78))

#endregion
