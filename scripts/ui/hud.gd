extends CanvasLayer

const FeedbackToastScript = preload("res://scripts/ui/feedback_toast.gd")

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

# Top-left compact card (Cash + Profit/Loss only)
var _cash_value_label: Label
var _net_profit_value_label: Label
var _displayed_cash: int = 100
var _cash_tween: Tween

# Top-right compact audio mute button
var _mute_btn: Button

var _current_station: String = "machine"

# Bottom contextual bars (only visible when actionable)
var _table_bar: VBoxContainer
var _table_status_panel: PanelContainer
var _table_status_label: Label
var _table_controls_panel: PanelContainer
var _quick_tear_btn: Button
var _auto_tear_btn: Button
var _flip_btn: Button
var _clear_trash_btn: Button

var _cashout_bar: PanelContainer
var _cashout_action_btn: Button
var _cashout_action_pulse_style: StyleBoxFlat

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
	_build_top_right_audio_button()
	_build_bottom_action_area()
	_build_bankruptcy_modal()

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
	EventBus.winning_tickets_cashed.connect(_on_winning_tickets_cashed)
	EventBus.station_changed.connect(_on_station_changed)
	EventBus.machine_dispensing_changed.connect(_on_machine_dispensing_changed)
	EventBus.active_ticket_changed.connect(_on_active_ticket_changed)
	EventBus.table_state_changed.connect(_on_table_state_changed)
	EventBus.trash_count_changed.connect(_on_trash_count_changed)
	EventBus.game_reset.connect(_on_game_reset)
	EventBus.audio_mute_changed.connect(_on_audio_mute_changed)

	_refresh_all()


func _process(delta: float) -> void:
	if _cashout_action_pulse_style == null or not _cashout_bar.visible:
		return
	_pulse_time += delta
	var wave: float = 0.5 + 0.5 * sin(_pulse_time * 4.8)
	_cashout_action_pulse_style.border_color = COLOR_AMBER.lerp(Color.WHITE, wave * 0.48)
	_cashout_action_pulse_style.shadow_color = Color(1.0, 0.745, 0.23, 0.32 + wave * 0.42)


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed:
		return
	if key.keycode == KEY_M and not key.echo and key.get_modifiers_mask() == 0:
		_toggle_mute()
		get_viewport().set_input_as_handled()
		return
	if _bankrupt_root != null and _bankrupt_root.visible:
		if key.keycode in [KEY_1, KEY_KP_1, KEY_2, KEY_KP_2, KEY_3, KEY_KP_3, KEY_SPACE, KEY_E, KEY_C, KEY_ESCAPE]:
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
	anchor_margin.add_child(card)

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


func _build_top_right_audio_button() -> void:
	var anchor_margin: MarginContainer = MarginContainer.new()
	anchor_margin.name = "TopRightMargin"
	anchor_margin.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	anchor_margin.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	anchor_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_margin.add_theme_constant_override("margin_right", 16)
	anchor_margin.add_theme_constant_override("margin_top", 14)
	add_child(anchor_margin)

	_mute_btn = _make_action_button("音效: 开 [M]", Vector2(118.0, 34.0), 13)
	_mute_btn.name = "AudioMuteButton"
	_mute_btn.focus_mode = Control.FOCUS_NONE
	_mute_btn.pressed.connect(_toggle_mute)
	anchor_margin.add_child(_mute_btn)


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

	_build_table_bottom_bar(center_holder)
	_build_cashout_bottom_bar(center_holder)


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
	_apply_button_theme(_quick_tear_btn, Color(0.26, 0.07, 0.34, 0.94), COLOR_AMBER, COLOR_AMBER_BRIGHT)
	_quick_tear_btn.pressed.connect(func() -> void:
		_play_button_click()
		EventBus.quick_tear_requested.emit()
	)
	hbox.add_child(_quick_tear_btn)

	_auto_tear_btn = _make_action_button("连撕 [Auto]", Vector2(112.0, 36.0), 14)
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

	_clear_trash_btn = _make_action_button("清桌 [C]", Vector2(108.0, 36.0), 14)
	_apply_button_theme(_clear_trash_btn, Color(0.28, 0.06, 0.14, 0.94), COLOR_RED, Color("#ffd4dd"))
	_clear_trash_btn.pressed.connect(func() -> void:
		_play_button_click()
		EventBus.trash_clear_requested.emit()
	)
	hbox.add_child(_clear_trash_btn)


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

	_cashout_action_btn = _make_action_button("一键兑现 ($0) [E]", Vector2(232.0, 42.0), 16)
	_cashout_action_btn.pressed.connect(func() -> void:
		_play_button_click()
		EventBus.cashout_requested.emit()
	)
	_cashout_bar.add_child(_cashout_action_btn)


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

	var title: Label = _make_label("本金归零！还好这是模拟器", 22, COLOR_RED, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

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


func _on_winning_tickets_cashed(_total_amount: int, _ticket_count: int) -> void:
	_refresh_stats()
	_refresh_cashout_bar()
	_schedule_bankruptcy_check()


func _on_station_changed(station_name: String) -> void:
	_current_station = station_name
	_refresh_table_bar(GameState.table_state)
	_refresh_cashout_bar()


func _on_machine_dispensing_changed(_is_dispensing: bool) -> void:
	_schedule_bankruptcy_check()


func _on_active_ticket_changed(_has_active: bool) -> void:
	_refresh_table_bar(GameState.table_state)
	_schedule_bankruptcy_check()


func _on_table_state_changed(state: Dictionary) -> void:
	_refresh_table_bar(state)


func _on_trash_count_changed(_count: int) -> void:
	_refresh_table_bar(GameState.table_state)


func _on_audio_mute_changed(_muted: bool) -> void:
	_refresh_mute_button()


func _toggle_mute() -> void:
	var next_muted: bool = not GameState.is_muted
	GameState.set_muted(next_muted)
	if not next_muted:
		_play_button_click()


func _play_button_click() -> void:
	EventBus.sfx_requested.emit("button_click", randf_range(0.97, 1.04))


func _on_game_reset() -> void:
	_hide_bankruptcy_modal()
	if _bankrupt_timer != null:
		_bankrupt_timer.stop()
	if _cash_tween != null and _cash_tween.is_valid():
		_cash_tween.kill()
	_displayed_cash = GameState.cash
	_current_station = GameState.current_station
	_refresh_all()


func _refresh_all() -> void:
	_set_displayed_cash(GameState.cash)
	_refresh_stats()
	_refresh_mute_button()
	_refresh_table_bar(GameState.table_state)
	_refresh_cashout_bar()


func _refresh_mute_button() -> void:
	if _mute_btn == null:
		return
	var muted: bool = GameState.is_muted
	_mute_btn.text = "已静音 [M]" if muted else "音效: 开 [M]"
	var bg: Color = Color(0.24, 0.05, 0.12, 0.94) if muted else COLOR_CARD_BG
	var border: Color = COLOR_RED if muted else COLOR_MAGENTA
	var font_col: Color = Color("#ff9cb0") if muted else COLOR_AMBER_BRIGHT
	var shadow_col: Color = Color(1.0, 0.28, 0.41, 0.28) if muted else Color(0.85, 0.357, 1.0, 0.24)
	var normal: StyleBoxFlat = _make_panel_style(bg, border, 2 if muted else 1, 16, 14.0, 5.0, shadow_col, 8)
	var hover: StyleBoxFlat = _make_panel_style(bg.lightened(0.14), border.lightened(0.16), 2, 16, 14.0, 5.0, shadow_col, 10)
	var pressed: StyleBoxFlat = _make_panel_style(bg.darkened(0.12), border, 2, 16, 14.0, 5.0, shadow_col, 6)
	_mute_btn.add_theme_stylebox_override("normal", normal)
	_mute_btn.add_theme_stylebox_override("hover", hover)
	_mute_btn.add_theme_stylebox_override("pressed", pressed)
	_mute_btn.add_theme_color_override("font_color", font_col)
	_mute_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_mute_btn.add_theme_color_override("font_pressed_color", font_col)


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


func _refresh_stats() -> void:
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
	if _table_bar == null:
		return
	if _current_station != "table":
		_table_bar.visible = false
		return

	var has_active: bool = bool(state.get("has_active", false))
	var unopened: int = GameState.unopened_tickets.size()
	var has_tickets: bool = has_active or unopened > 0
	var trash_count: int = GameState.trash_count

	if not has_tickets and trash_count <= 0:
		_table_bar.visible = false
		return

	_table_bar.visible = true
	_quick_tear_btn.visible = has_tickets
	_auto_tear_btn.visible = has_tickets
	_flip_btn.visible = has_active
	_clear_trash_btn.visible = trash_count > 0
	_clear_trash_btn.text = "清桌 (%d) [C]" % trash_count
	_clear_trash_btn.disabled = trash_count <= 0

	if not has_active:
		_table_status_panel.visible = false
		if has_tickets:
			_quick_tear_btn.text = "快撕 [Space]"
			_quick_tear_btn.disabled = false
			_auto_tear_btn.text = "连撕 [Auto]"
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
	if big_win_pause:
		_table_status_label.text = "★ 大奖 $%d！" % total_payout
		_table_status_label.add_theme_color_override("font_color", COLOR_AMBER_BRIGHT)
		_quick_tear_btn.text = "继续 [Space]"
	elif ready_to_settle:
		_table_status_label.text = "%s · +$%d" % [title, total_payout] if total_payout > 0 else "%s · 未中奖" % title
		_table_status_label.add_theme_color_override("font_color", COLOR_LIME if total_payout > 0 else COLOR_MUTED)
		_quick_tear_btn.text = "下一张 [Space]"
	else:
		_table_status_label.text = "%s $%d · 余 %d 张" % [title, price, unopened]
		_table_status_label.add_theme_color_override("font_color", COLOR_AMBER_BRIGHT)
		_quick_tear_btn.text = "快撕 [Space]"

	_quick_tear_btn.disabled = ticket_flying
	_flip_btn.disabled = ticket_flying

	if auto_tear and big_win_pause:
		_auto_tear_btn.text = "连撕 [暂停]"
		_apply_button_theme(_auto_tear_btn, Color(0.32, 0.18, 0.04, 0.96), COLOR_AMBER, COLOR_AMBER_BRIGHT)
	elif auto_tear:
		_auto_tear_btn.text = "连撕 [开]"
		_apply_button_theme(_auto_tear_btn, Color(0.06, 0.25, 0.16, 0.98), COLOR_LIME, Color.WHITE)
	else:
		_auto_tear_btn.text = "连撕 [Auto]"
		_apply_button_theme(_auto_tear_btn, Color(0.13, 0.06, 0.19, 0.92), Color(0.85, 0.357, 1.0, 0.65), COLOR_TEXT)
	_auto_tear_btn.disabled = false


func _refresh_cashout_bar() -> void:
	if _cashout_bar == null:
		return
	var pending: int = GameState.get_pending_win_total()
	var show_bar: bool = _current_station == "cashout" and pending > 0
	_cashout_bar.visible = show_bar
	if not show_bar:
		_cashout_action_pulse_style = null
		return

	_cashout_action_btn.text = "一键兑现 ($%d) [E]" % pending
	_cashout_action_btn.disabled = false
	var sb: StyleBoxFlat = _make_panel_style(
		Color(0.30, 0.10, 0.38, 0.98),
		COLOR_AMBER,
		2,
		10,
		18.0,
		8.0,
		Color(1.0, 0.745, 0.23, 0.48),
		12
	)
	var hover: StyleBoxFlat = _make_panel_style(
		Color(0.40, 0.14, 0.48, 0.98),
		COLOR_AMBER_BRIGHT,
		2,
		10,
		18.0,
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

#endregion


#region Bankruptcy Flow

func _schedule_bankruptcy_check() -> void:
	if _bankrupt_timer == null or _bankrupt_root == null:
		return
	if _bankrupt_root.visible:
		if not GameState.is_bankrupt():
			_hide_bankruptcy_modal()
		return
	if GameState.is_bankrupt():
		_bankrupt_timer.start(0.35)
	else:
		_bankrupt_timer.stop()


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
