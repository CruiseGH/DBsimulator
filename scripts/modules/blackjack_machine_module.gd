extends StationModuleBase
class_name BlackjackMachineModule

## 中槽「黑市 21 点」洗牌与换筹终端机台模块（"table_game"）：
## 复用 BlackjackCabinetBuilder、ShopPropBuilder 与 ShopPropMotion，
## 提供投钞换筹（$10/$20/$50/$100）、主动退筹、$10 强制洗新靴、一键回赌桌与赔率规则切换，
## 并在模块启停时严格管控 ShowcaseLight 以遵守房间 OMNI_LIGHT_BUDGET = 7。

const CabinetBuilder = preload("res://scripts/blackjack/blackjack_cabinet_builder.gd")
const Props = preload("res://scripts/scene/shop_prop_builder.gd")
const PropMotion = preload("res://scripts/scene/shop_prop_motion.gd")
const Catalog = preload("res://scripts/core/shop_catalog.gd")

const JACKPOT_MARQUEE_DURATION: float = 2.6
const BONUS_DURATION: float = 0.85
const COUNT_DURATION: float = 0.53

var _builder: CabinetBuilder = CabinetBuilder.new()
var _props: Props = Props.new()
var _refs: Dictionary = {}

var _counter_prop: Node3D = null
var _mag_coil_prop: Node3D = null
var _mag_coil_level: int = 0

var _show_rules_page: bool = false
var _marquee_jackpot_time: float = 0.0
var _clock: float = 0.0
var _caps: Dictionary = {}
var _hover: Area3D
var _note: Node3D
var _reward: Node3D
var _bonus_time: float = 0.0
var _drop_time: float = 0.0
var _pending_win: bool = false
var _credit_from: float = 0
var _credit_display: float = 0
var _credit_time: float = 0
var _press_tweens: Dictionary = {}


func cabinet_bounds() -> AABB:
	return CabinetBuilder.BOUNDS


func _ready() -> void:
	_refs = _builder.build_cabinet(self)
	_bind_interactions()
	_credit_display = GameState.machine_credit
	_reward = _props.build_bill_reward(_refs["BillAcceptor"])
	_reward.position = Vector3(0, 0.04, 0.067)
	_reward.scale = Vector3.ONE * 0.001
	PropMotion.bill_reward(_reward, 0)
	EventBus.station_changed.connect(_station)
	_sync_cabinet_lights()
	_sync_upgrades()
	_refresh_vfd_and_shoe()

	EventBus.blackjack_state_changed.connect(_on_blackjack_state_changed)
	EventBus.blackjack_round_finished.connect(_on_blackjack_round_finished)
	EventBus.machine_credit_changed.connect(_on_machine_credit_changed)
	EventBus.upgrade_state_changed.connect(_on_upgrade_state_changed)
	EventBus.stage_progressed.connect(_on_stage_progressed)
	EventBus.game_reset.connect(_on_game_reset)


func can_switch_away() -> bool:
	return not GameState.is_blackjack_playing


func _on_mode_activated() -> void:
	_credit_display = GameState.machine_credit
	_builder.set_stock(_refs, _credit_display)
	_sync_cabinet_lights()
	_sync_upgrades()
	_refresh_vfd_and_shoe()


func _on_mode_deactivated() -> void:
	_reset_feedback()
	_sync_cabinet_lights()


func _process(delta: float) -> void:
	if not is_mode_active:
		return
	_clock += delta
	_update_feedback(delta)
	if _marquee_jackpot_time > 0.0:
		_marquee_jackpot_time = maxf(0.0, _marquee_jackpot_time - delta)
		if _marquee_jackpot_time <= 0.0:
			_builder.set_marquee_jackpot(_refs, false)
	if _counter_prop != null and _counter_prop.visible:
		PropMotion.update_bj_meter(_counter_prop, 0.0, _clock, 0.0)
	if _mag_coil_prop != null and _mag_coil_prop.visible:
		PropMotion.sample_motion(_mag_coil_prop, 0.0, _clock)


#region Public / Testable API

func get_refs() -> Dictionary:
	return _refs


func insert_bill(amount: int) -> bool:
	# 允许牌局进行中回中槽只补钞不退筹，便于拿到好牌时临时补足加倍/分牌筹码。
	if amount >= Catalog.HIGH_BILL_BONUS_THRESHOLD and not GameState.has_upgrade(Catalog.ID_HIGH_BILL_MODULE):
		EventBus.sfx_requested.emit("insufficient_funds", 0.9)
		EventBus.toast_requested.emit("请先在黑市保险柜解锁「大面额验钞模块」", "normal")
		return false
	if not GameState.insert_bill(amount):
		EventBus.sfx_requested.emit("insufficient_funds", 1.0)
		EventBus.toast_requested.emit("现金不足 $%d，无法投钞换筹" % amount, "normal")
		return false
	_show_rules_page = false
	if _can_render():
		if is_instance_valid(_note):
			_note.queue_free()
		_note = _builder.feed_note(_refs, amount)
		if GameState.last_bill_bonus_credit > 0:
			_bonus_time = BONUS_DURATION
		_drop_time = 1.0
	EventBus.sfx_requested.emit("bill_insert", randf_range(0.97, 1.04))
	if GameState.is_blackjack_playing:
		EventBus.toast_requested.emit("已补筹 $%d（当前筹码 $%d），按 [1] 返回赌桌继续" % [amount, GameState.machine_credit], "win")
	_refresh_vfd_and_shoe()
	return true


func cash_out_chips() -> int:
	if GameState.is_blackjack_playing:
		EventBus.sfx_requested.emit("insufficient_funds", 0.92)
		EventBus.toast_requested.emit("牌局进行中禁止退筹", "normal")
		return 0
	var amount: int = GameState.cash_out_blackjack_credit()
	if amount <= 0:
		EventBus.sfx_requested.emit("button_click", 0.85)
		EventBus.toast_requested.emit("当前机台无可用筹码可退回现金", "normal")
		return 0
	_show_rules_page = false
	_celebrate()
	EventBus.sfx_requested.emit("cash_register", randf_range(0.98, 1.04))
	EventBus.toast_requested.emit("已将 $%d 筹码退回现金" % amount, "win")
	_refresh_vfd_and_shoe()
	return amount


func request_force_reshuffle() -> bool:
	if GameState.is_blackjack_playing:
		EventBus.sfx_requested.emit("insufficient_funds", 0.9)
		EventBus.toast_requested.emit("牌局进行中禁止洗牌", "normal")
		return false
	if not GameState.has_upgrade(Catalog.ID_BJ_CARD_COUNTER):
		EventBus.sfx_requested.emit("insufficient_funds", 0.9)
		EventBus.toast_requested.emit("需在黑市购入「脉冲记牌器」解锁 $10 强制洗新靴", "normal")
		return false
	if not GameState.pay_blackjack_reshuffle(Catalog.BJ_FORCE_RESHUFFLE_COST):
		EventBus.sfx_requested.emit("insufficient_funds", 1.0)
		EventBus.toast_requested.emit("现金不足 $%d，无法强制洗新靴" % Catalog.BJ_FORCE_RESHUFFLE_COST, "normal")
		return false
	EventBus.sfx_requested.emit("shoe_shuffle", 1.0)
	_show_rules_page = false
	if _can_render():
		_builder.play_shuffle_animation(_refs, self)
		EventBus.blackjack_trauma_requested.emit(0.21)
	EventBus.blackjack_reshuffle_requested.emit()
	EventBus.toast_requested.emit("已支付 $%d 强制洗新靴（312 张满靴复位）" % Catalog.BJ_FORCE_RESHUFFLE_COST, "win")
	_refresh_vfd_and_shoe()
	return true


func toggle_rules_display() -> void:
	_show_rules_page = not _show_rules_page
	EventBus.sfx_requested.emit("button_click", 1.04)
	EventBus.blackjack_rules_toggle_requested.emit()
	var bj_odds: String = "2:1 (赌王金筹)" if GameState.has_upgrade(Catalog.ID_BJ_GOLDEN_CHIP) else "3:2"
	var das_txt: String = "支持任意/分牌加倍" if GameState.has_upgrade(Catalog.ID_BJ_GOLDEN_CHIP) else "仅限起手2张加倍"
	EventBus.toast_requested.emit(
		"黑市 21 点规则：BJ 赔 %s · 庄家软17停牌 · %s · 单局 ≥$50 送兑奖台" % [bj_odds, das_txt],
		"normal"
	)
	_refresh_vfd_and_shoe()

#endregion


#region Internal Wiring & Visual Updates

func _can_render() -> bool:
	return is_mode_active and is_inside_tree() and DisplayServer.get_name() != "headless"


func _bind_interactions() -> void:
	_bind(_refs["BillSlotArea"], _refs["BillSlotRim"], "投钞换筹 · 自动选择 $50 / $20 / $10", "feed")
	var bills: Dictionary = _refs["bill_buttons"]
	for amount: int in bills:
		var hint: String = "投入 $%d 换取筹码" % amount
		if amount == 100:
			hint += " · 额外赠送 $8"
		_bind(bills[amount], _refs["Bill_%dCap" % amount], hint, "bill", amount)
	var hints: Dictionary = {"cashout": "将机台筹码退回现金", "reshuffle": "支付 $10 洗新靴 · 312 张",
		"go_to_table": "前往赌桌 [1]", "rules": "切换赔率规则与机台状态"}
	for action: String in hints:
		var area: Area3D = _refs["buttons"][action]
		_bind(area, _refs[str(area.name).trim_suffix("Area") + "Cap"], hints[action], action)


func _bind(area: Area3D, cap: MeshInstance3D, hint: String, action: String, amount: int = 0) -> void:
	_caps[area] = cap
	cap.set_meta("rest_z", cap.position.z)
	area.input_event.connect(_on_input.bind(area, action, amount))
	area.mouse_entered.connect(_enter.bind(area, hint))
	area.mouse_exited.connect(_leave.bind(area))


func _enter(area: Area3D, hint: String) -> void:
	if not is_mode_active or GameState.current_station != "machine" or not area.input_ray_pickable:
		return
	_hover = area
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	EventBus.machine_hint_changed.emit(hint)


func _leave(area: Area3D) -> void:
	if area == null or area != _hover:
		return
	_hover = null
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	EventBus.machine_hint_changed.emit("")


func _station(station: String) -> void:
	_leave(_hover)
	if station == "machine" and _pending_win and is_mode_active:
		_pending_win = false
		_celebrate()


func _celebrate() -> void:
	if not _can_render():
		return
	_show_rules_page = false
	_refresh_vfd_and_shoe()
	_marquee_jackpot_time = JACKPOT_MARQUEE_DURATION
	_drop_time = 1.0
	_builder.set_marquee_jackpot(_refs, true)


func _on_input(_camera: Node, event: InputEvent, _hit: Vector3, _normal: Vector3,
		_shape: int, area: Area3D, action: String, amount: int) -> void:
	if not is_mode_active or GameState.current_station != "machine" or GameState.is_mode_switching or GameState.is_station_moving:
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	get_viewport().set_input_as_handled()
	var cap: MeshInstance3D = _caps[area]
	var rest: float = float(cap.get_meta("rest_z"))
	if _press_tweens.has(cap):
		(_press_tweens[cap] as Tween).kill()
	var motion: Tween = create_tween()
	_press_tweens[cap] = motion
	motion.tween_property(cap, "position:z", rest - (0.004 if action == "bill" else 0.007), 0.045)
	motion.tween_property(cap, "position:z", rest, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	match action:
		"feed":
			insert_bill(50 if GameState.cash >= 50 else (20 if GameState.cash >= 20 else 10))
		"bill":
			insert_bill(amount)
		"cashout":
			cash_out_chips()
		"reshuffle":
			request_force_reshuffle()
		"go_to_table":
			EventBus.sfx_requested.emit("button_click", 1.05)
			GameState.request_station("table")
		"rules":
			toggle_rules_display()


func _update_feedback(delta: float) -> void:
	var guiding: Area3D = _refs["GoToTableBtnArea"] if GameState.machine_credit > 0 else _refs["BillSlotArea"]
	var breath: float = 0.5 + 0.5 * sin(_clock * TAU * 1.8)
	for area: Area3D in _caps:
		var cap: MeshInstance3D = _caps[area]
		var mat: StandardMaterial3D = cap.material_override as StandardMaterial3D
		var target: float = 0.46 + (0.58 * breath if guiding == area else 0.0)
		if _hover == area:
			target = 1.65
		mat.emission_energy_multiplier = lerpf(mat.emission_energy_multiplier, target, 1 - exp(-delta * 23))
	var feed: StandardMaterial3D = _refs["FeedLight"]
	feed.emission_energy_multiplier = 0.6 + (breath if GameState.machine_credit == 0 else 0.0)
	_builder.animate_drive(_refs, delta, _clock, is_instance_valid(_note), _bonus_time)
	if _bonus_time > 0:
		_bonus_time = maxf(0, _bonus_time - delta)
		PropMotion.bill_reward(_reward, 1.0 - _bonus_time / BONUS_DURATION)
	if _drop_time > 0:
		_drop_time = maxf(0, _drop_time - delta)
		_builder.animate_drops(_refs, _drop_time)
	if _credit_time > 0:
		_credit_time = maxf(0, _credit_time - delta)
		var t: float = 1 - _credit_time / COUNT_DURATION
		_credit_display = lerpf(_credit_from, GameState.machine_credit, smoothstep(0, 1, t))
		_builder.set_stock(_refs, _credit_display)
		var label: Label3D = _refs["VfdChipsLabel"]
		if not _show_rules_page:
			label.text = "CHIPS: $%d" % roundi(_credit_display)
	var flash: float = maxf(sin(PI * _credit_time / COUNT_DURATION), sin(PI * _drop_time))
	(_refs["VfdChipsLabel"] as Label3D).modulate = CabinetBuilder.CRT_BRIGHT.lerp(Color.WHITE, flash)


func _reset_feedback() -> void:
	_leave(_hover)
	_show_rules_page = false
	_pending_win = false
	_marquee_jackpot_time = 0
	_drop_time = 0
	_bonus_time = 0
	_credit_time = 0
	_credit_display = GameState.machine_credit
	if is_instance_valid(_note):
		_note.queue_free()
	PropMotion.bill_reward(_reward, 0)
	_builder.stop_motion(_refs)
	for cap: MeshInstance3D in _press_tweens:
		(_press_tweens[cap] as Tween).kill()
		cap.position.z = float(cap.get_meta("rest_z"))
	_press_tweens.clear()


func _sync_cabinet_lights() -> void:
	var lights: Array = _refs.get("lights", []) as Array
	for item: Variant in lights:
		var lamp: Light3D = item as Light3D
		if lamp != null and is_instance_valid(lamp):
			lamp.visible = is_mode_active


func _sync_upgrades() -> void:
	var has_counter: bool = GameState.has_upgrade(Catalog.ID_BJ_CARD_COUNTER)
	var has_high_bill: bool = GameState.has_upgrade(Catalog.ID_HIGH_BILL_MODULE)
	_builder.set_upgrade_visuals(_refs, has_counter, has_high_bill)

	var m_cnt: Node3D = _refs.get("Mount_CabinetCardCounter") as Node3D
	if has_counter and _counter_prop == null and m_cnt != null:
		_counter_prop = _props.build_bj_card_counter(m_cnt, false, 1)
	if _counter_prop != null:
		_counter_prop.visible = has_counter

	var mag_lv: int = GameState.get_upgrade_level(Catalog.ID_BJ_MAGNETIC_SHOE)
	var m_mag: Node3D = _refs.get("Mount_CabinetMagneticCoil") as Node3D
	if mag_lv > 0 and m_mag != null and (_mag_coil_prop == null or _mag_coil_level != mag_lv):
		if _mag_coil_prop != null and is_instance_valid(_mag_coil_prop):
			_mag_coil_prop.queue_free()
		_mag_coil_prop = _props.build_bj_magnetic_shoe(m_mag, false, mag_lv)
		_mag_coil_level = mag_lv
	(_refs["coil_bracket"] as Node3D).visible = mag_lv > 0
	if _mag_coil_prop != null:
		_mag_coil_prop.visible = mag_lv > 0


func _refresh_vfd_and_shoe() -> void:
	var chips_lbl: Label3D = _refs.get("VfdChipsLabel") as Label3D
	if chips_lbl != null:
		chips_lbl.text = "CHIPS: $%d" % roundi(_credit_display)

	var st: Dictionary = GameState.blackjack_state
	var ratio: float = float(st.get("shoe_ratio", 1.0))
	_builder.update_shoe_ratio(_refs, ratio)

	var stats_lbl: Label3D = _refs.get("VfdStatsLabel") as Label3D
	if stats_lbl != null:
		var win_rate_str: String = "—"
		if GameState.bj_rounds_count > 0:
			var wr: float = float(GameState.bj_wins_count) / float(GameState.bj_rounds_count) * 100.0
			win_rate_str = "%.0f%%" % wr
		stats_lbl.text = "WIN RATE %s  /  BEST $%d" % [win_rate_str, GameState.bj_best_win]

	var status_lbl: Label3D = _refs.get("VfdStatusLabel") as Label3D
	if status_lbl != null:
		if _show_rules_page:
			var bj_pay: String = "2:1" if GameState.has_upgrade(Catalog.ID_BJ_GOLDEN_CHIP) else "3:2"
			chips_lbl.text = "BLACKJACK  " + bj_pay
			(_refs["VfdShoeLabel"] as Label3D).text = "WIN 1:1   /   PUSH 0"
			stats_lbl.text = "DEALER STANDS ON SOFT 17"
			status_lbl.text = "DOUBLE ANY / DAS" if bj_pay == "2:1" else "DOUBLE FIRST TWO"
			status_lbl.text += "   •   TRAY $%d+" % BlackjackConfig.CASHOUT_CHIP_THRESHOLD
		else:
			status_lbl.text = "STAGE %d MAX BET  $%d" % [GameState.current_stage, GameState.max_unlocked_blackjack_bet]

	if _counter_prop != null and is_instance_valid(_counter_prop) and _counter_prop.visible:
		Props.set_bj_counter_readout(
			_counter_prop,
			int(st.get("true_count", 0)),
			int(st.get("high_card_percent", 38))
		)


func _on_blackjack_state_changed(_state: Dictionary) -> void:
	_refresh_vfd_and_shoe()


func _on_blackjack_round_finished(result: BlackjackRoundResult) -> void:
	_refresh_vfd_and_shoe()
	_pending_win = false
	if result != null and result.get_net_profit() > 0:
		_pending_win = GameState.current_station != "machine"
		if not _pending_win or result.is_big_win() or result.has_natural_blackjack():
			_celebrate()


func _on_machine_credit_changed(new_credit: int) -> void:
	if not is_mode_active:
		return
	if _can_render():
		_credit_from = _credit_display
		_credit_time = COUNT_DURATION
	else:
		_credit_display = new_credit
		_builder.set_stock(_refs, new_credit)
	_refresh_vfd_and_shoe()


func _on_upgrade_state_changed(_item_id: String, _value: int) -> void:
	_sync_upgrades()
	_refresh_vfd_and_shoe()


func _on_stage_progressed(_new_stage: int, _unlock_summary: String) -> void:
	_refresh_vfd_and_shoe()


func _on_game_reset() -> void:
	_reset_feedback()
	_builder.set_stock(_refs, GameState.machine_credit)
	_sync_upgrades()
	_refresh_vfd_and_shoe()

#endregion
