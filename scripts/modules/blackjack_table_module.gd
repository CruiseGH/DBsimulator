extends StationModuleBase
class_name BlackjackTableModule

## 左槽「黑市 21 点」主赌桌模块（"table_game"）：
## 挂载于 TearTableRoot/TableBay/ActiveTableModule，复用 BlackjackTableBuilder / BlackjackCard3D /
## BlackjackCardPrint / ShopPropBuilder / ShopPropMotion 既有 3D 资产与动画采样器，
## 驱动完整 21 点发牌、分牌、加倍、软 17 庄家补牌与 5 款专精 + 全馆通用黑市道具交互。

const TableBuilder = preload("res://scripts/blackjack/blackjack_table_builder.gd")
const Card3D = preload("res://scripts/blackjack/card_3d.gd")
const CardPrint = preload("res://scripts/blackjack/card_print.gd")
const Props = preload("res://scripts/scene/shop_prop_builder.gd")
const PropMotion = preload("res://scripts/scene/shop_prop_motion.gd")
const Catalog = preload("res://scripts/core/shop_catalog.gd")

const FX_DURATION_UV: float = 0.85
const FX_DURATION_SLEEVE: float = 0.72
const FX_DURATION_GOLDEN: float = 0.82
const FX_DURATION_MAG: float = 0.65
const FX_DURATION_STAMP: float = 0.62
const FX_DURATION_COUNTER: float = 0.55
const FEED_INTERVAL: float = 0.13

const SCORE_BEZEL_MAX_WIDTH: float = 0.088
const SCORE_NOMINAL_HEIGHT: float = 0.036

var _table_builder: TableBuilder = TableBuilder.new()
var _props: Props = Props.new()
var _engine: BlackjackEngine = BlackjackEngine.new()
var _refs: Dictionary = {}
var _feed_remaining: float = 0.0

## 3D 实体改装件挂载缓存（按需显隐，绝不重复创建）
var _uv_lamp_prop: Node3D = null
var _card_counter_prop: Node3D = null
var _sleeve_swap_prop: Node3D = null
var _sleeve_toggle_area: Area3D = null
var _golden_chip_prop: Node3D = null
var _magnetic_shoe_prop: Node3D = null
var _magnetic_shoe_built_level: int = 0
var _stamp_prop: Node3D = null
var _stamp_counter_label: Label3D = null
var _felt_shows_2_to_1: bool = false

## 牌面与筹码视觉节点
var _dealer_card_nodes: Array[Card3D] = []
var _hand_card_nodes: Array[Array] = [[], []]
var _bet_chip_nodes: Array[Node3D] = [null, null]
var _indicator_tween: Tween = null

## 按钮可用状态缓存
var _btn_enabled_state: Dictionary = {}

## 牌局交互与动画状态
var _selected_bet: int = BlackjackConfig.DEFAULT_BET
var _auto_sleeve_enabled: bool = true
var _is_animating: bool = false
var _dealer_hole_revealed: bool = false
var _action_serial: int = 0

## 道具动画计时器
var _clock: float = 0.0
var _uv_fx_time: float = 0.0
var _sleeve_fx_time: float = 0.0
var _golden_fx_time: float = 0.0
var _mag_fx_time: float = 0.0
var _stamp_fx_time: float = 0.0
var _counter_fx_time: float = 0.0


func _ready() -> void:
	_refs = _table_builder.build_table(self)
	_prepare_mounts_and_buttons()
	_sync_upgrades()
	_refresh_bet_chips()
	_refresh_shoe_visuals()
	_refresh_scores()
	_refresh_active_indicator(false)
	_refresh_action_buttons()

	EventBus.machine_credit_changed.connect(_on_machine_credit_changed)
	EventBus.upgrade_state_changed.connect(_on_upgrade_state_changed)
	EventBus.stage_progressed.connect(_on_stage_progressed)
	EventBus.blackjack_reshuffle_requested.connect(_on_reshuffle_requested)
	EventBus.game_reset.connect(_on_game_reset)


func _exit_tree() -> void:
	_action_serial += 1
	if _indicator_tween != null and _indicator_tween.is_valid():
		_indicator_tween.kill()


func can_switch_away() -> bool:
	return not _is_animating and not GameState.is_blackjack_playing and _engine.phase != BlackjackEngine.Phase.PLAYER_TURN and _engine.phase != BlackjackEngine.Phase.DEALER_TURN


func _on_mode_activated() -> void:
	_clamp_selected_bet_to_unlocked()
	_sync_upgrades()
	_refresh_bet_chips()
	_refresh_shoe_visuals()
	_refresh_scores()
	_refresh_active_indicator(false)
	_refresh_action_buttons()
	_publish_state()
	GameState.update_table_state({
		"mode": GameModeRegistry.MODE_TABLE_GAME,
		"has_active": GameState.is_blackjack_playing,
		"ticket_flying": false,
	})


func _on_mode_deactivated() -> void:
	_uv_fx_time = 0.0
	_sleeve_fx_time = 0.0
	_golden_fx_time = 0.0
	_mag_fx_time = 0.0
	_stamp_fx_time = 0.0
	_counter_fx_time = 0.0
	_reset_prop_poses()


func _process(delta: float) -> void:
	if not is_mode_active:
		return
	_clock += delta
	# 分牌会在同一帧发两张牌，逐张累计行程，避免两个动画同时写同一根轴。
	if _feed_remaining > 0.0:
		var travel: float = minf(delta, _feed_remaining)
		(_refs["FeedSpindle"] as Node3D).rotate_x(PI * travel / FEED_INTERVAL)
		_feed_remaining -= travel
	if _uv_fx_time > 0.0:
		_uv_fx_time = maxf(0.0, _uv_fx_time - delta)
	if _sleeve_fx_time > 0.0:
		_sleeve_fx_time = maxf(0.0, _sleeve_fx_time - delta)
	if _golden_fx_time > 0.0:
		_golden_fx_time = maxf(0.0, _golden_fx_time - delta)
	if _mag_fx_time > 0.0:
		_mag_fx_time = maxf(0.0, _mag_fx_time - delta)
	if _stamp_fx_time > 0.0:
		_stamp_fx_time = maxf(0.0, _stamp_fx_time - delta)
	if _counter_fx_time > 0.0:
		_counter_fx_time = maxf(0.0, _counter_fx_time - delta)

	if _uv_lamp_prop != null and _uv_lamp_prop.visible:
		var uv_phase: float = PropMotion.live_phase(_uv_fx_time, FX_DURATION_UV)
		if uv_phase <= 0.0 and _engine.phase == BlackjackEngine.Phase.PLAYER_TURN and not _dealer_hole_revealed:
			uv_phase = 0.45
		PropMotion.sample_motion(_uv_lamp_prop, uv_phase, _clock)
	if _card_counter_prop != null and _card_counter_prop.visible:
		PropMotion.update_bj_meter(
			_card_counter_prop,
			PropMotion.live_phase(_counter_fx_time, FX_DURATION_COUNTER),
			_clock,
			0.0
		)
	if _sleeve_swap_prop != null and _sleeve_swap_prop.visible:
		PropMotion.sample_motion(_sleeve_swap_prop, PropMotion.live_phase(_sleeve_fx_time, FX_DURATION_SLEEVE), _clock)
	if _golden_chip_prop != null and _golden_chip_prop.visible:
		PropMotion.sample_motion(_golden_chip_prop, PropMotion.live_phase(_golden_fx_time, FX_DURATION_GOLDEN), _clock)
	if _magnetic_shoe_prop != null and _magnetic_shoe_prop.visible:
		PropMotion.sample_motion(_magnetic_shoe_prop, PropMotion.live_phase(_mag_fx_time, FX_DURATION_MAG), _clock)
	if _stamp_prop != null and _stamp_prop.visible:
		PropMotion.sample_motion(_stamp_prop, PropMotion.live_phase(_stamp_fx_time, FX_DURATION_STAMP), _clock)
		if _stamp_fx_time <= 0.0 and GameState.double_stamp_charges <= 0:
			_stamp_prop.visible = false
	_update_bet_spot_glow()


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_mode_active or GameState.current_station != "table":
		return
	if GameState.is_station_moving or GameState.is_mode_switching or _is_animating:
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.get_modifiers_mask() != 0:
		return

	match key.keycode:
		KEY_SPACE:
			# [Space] 仅用于空闲/结算后发牌，彻底杜绝结算后连按空格误点 HIT 要牌爆掉。
			if _engine.phase == BlackjackEngine.Phase.IDLE or _engine.phase == BlackjackEngine.Phase.SETTLED:
				_on_action_triggered("deal")
			else:
				return
		KEY_H:
			_on_action_triggered("hit")
		KEY_S:
			_on_action_triggered("stand")
		KEY_D:
			_on_action_triggered("double")
		KEY_P:
			_on_action_triggered("split")
		KEY_C:
			_on_action_triggered("bet")
		KEY_V:
			toggle_auto_sleeve()
		_:
			return
	get_viewport().set_input_as_handled()


#region Public / Testable API

func get_engine() -> BlackjackEngine:
	return _engine


func get_refs() -> Dictionary:
	return _refs


func get_selected_bet() -> int:
	return _selected_bet


func select_bet(bet_amount: int) -> bool:
	if GameState.is_blackjack_playing or _is_animating:
		return false
	if not GameState.is_blackjack_bet_unlocked(bet_amount):
		return false
	_selected_bet = bet_amount
	_refresh_bet_chips()
	_refresh_action_buttons()
	_publish_state()
	return true


func cycle_bet() -> int:
	if GameState.is_blackjack_playing or _is_animating:
		return _selected_bet
	var tiers: Array[int] = GameState.get_unlocked_blackjack_bet_tiers()
	var idx: int = tiers.find(_selected_bet)
	var next_idx: int = (idx + 1) % tiers.size() if idx >= 0 else 0
	_selected_bet = tiers[next_idx]
	EventBus.sfx_requested.emit("chip_stack", randf_range(0.96, 1.06))
	_refresh_bet_chips()
	_refresh_action_buttons()
	_publish_state()
	return _selected_bet


func is_auto_sleeve_enabled() -> bool:
	return _auto_sleeve_enabled


func set_auto_sleeve_enabled(enabled: bool) -> void:
	_auto_sleeve_enabled = enabled
	_engine.set_sleeve_swap_enabled(enabled)
	_sync_sleeve_visual()
	_publish_state()


func toggle_auto_sleeve() -> bool:
	if GameState.bj_sleeve_swap_charges <= 0:
		return _auto_sleeve_enabled
	set_auto_sleeve_enabled(not _auto_sleeve_enabled)
	EventBus.sfx_requested.emit("button_click", 1.08 if _auto_sleeve_enabled else 0.88)
	EventBus.toast_requested.emit(
		"袖口藏牌器自动救援：%s（余 %d 次）" % ["开启" if _auto_sleeve_enabled else "关闭", GameState.bj_sleeve_swap_charges],
		"normal"
	)
	return _auto_sleeve_enabled


func force_reshuffle() -> void:
	if GameState.is_blackjack_playing or _is_animating:
		return
	_engine.reset_shoe()
	_counter_fx_time = FX_DURATION_COUNTER
	_refresh_shoe_visuals()
	_sync_card_counter_readout()
	_publish_state()


## 同步无头友好接口：直接开局并完成发牌视觉挂载（若 Natural BJ 立即完成结算）
func start_round_immediate() -> Dictionary:
	return _start_round_core(false)


func hit_immediate() -> Dictionary:
	return _hit_core(false)


func stand_immediate() -> Dictionary:
	return _stand_core(false)


func double_immediate() -> Dictionary:
	return _double_core(false)


func split_immediate() -> Dictionary:
	return _split_core(false)

#endregion


#region Setup & Visual Sync

func _prepare_mounts_and_buttons() -> void:
	var mount_stamp: Node3D = _refs.get("Mount_DoubleStamp") as Node3D
	if mount_stamp != null:
		mount_stamp.scale = Vector3.ONE * 0.74

	var mount_sleeve: Node3D = _refs.get("Mount_SleeveSwap") as Node3D
	if mount_sleeve != null:
		_sleeve_toggle_area = Area3D.new()
		_sleeve_toggle_area.name = "SleeveToggleArea"
		_sleeve_toggle_area.position = Vector3(0.0, 0.026, 0.004)
		_sleeve_toggle_area.collision_layer = 1
		_sleeve_toggle_area.collision_mask = 0
		_sleeve_toggle_area.input_ray_pickable = false
		var col: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(0.105, 0.075, 0.095)
		col.shape = box
		_sleeve_toggle_area.add_child(col)
		_sleeve_toggle_area.input_event.connect(_on_sleeve_area_input)
		mount_sleeve.add_child(_sleeve_toggle_area)

	var chip_buttons: Dictionary = _refs.get("chip_buttons", {}) as Dictionary
	for tier_key: Variant in chip_buttons.keys():
		var tier: int = int(tier_key)
		var cb: TableBuilder.ChipRackButton = chip_buttons[tier_key] as TableBuilder.ChipRackButton
		if cb != null:
			cb.input_event.connect(_on_chip_rack_input.bind(tier))

	var buttons: Dictionary = _refs.get("buttons", {}) as Dictionary
	for action_key: Variant in buttons.keys():
		var action_name: String = str(action_key)
		var btn: TableBuilder.ActionButton = buttons[action_key] as TableBuilder.ActionButton
		if btn == null:
			continue
		btn.input_event.connect(_on_action_button_input.bind(action_name))


func _on_sleeve_area_input(
	_camera: Node,
	event: InputEvent,
	_hit: Vector3,
	_normal: Vector3,
	_shape_idx: int
) -> void:
	if not is_mode_active or GameState.current_station != "table":
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	get_viewport().set_input_as_handled()
	toggle_auto_sleeve()


func _on_chip_rack_input(
	_camera: Node,
	event: InputEvent,
	_hit: Vector3,
	_normal: Vector3,
	_shape_idx: int,
	tier: int
) -> void:
	if not is_mode_active or GameState.current_station != "table":
		return
	if GameState.is_station_moving or GameState.is_mode_switching or _is_animating:
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	get_viewport().set_input_as_handled()
	if GameState.is_blackjack_playing:
		EventBus.sfx_requested.emit("insufficient_funds", 0.92)
		EventBus.toast_requested.emit("牌局进行中无法更改底注", "normal")
		return
	if not GameState.is_blackjack_bet_unlocked(tier):
		var req_stage: int = 4 if tier >= 500 else 3
		EventBus.sfx_requested.emit("insufficient_funds", 0.90)
		EventBus.toast_requested.emit("$%d 高额筹码需通关阶段 %d 解锁" % [tier, req_stage], "normal")
		return
	if _selected_bet != tier:
		select_bet(tier)
		EventBus.sfx_requested.emit("chip_stack", randf_range(0.96, 1.06))


func _on_action_button_input(
	_camera: Node,
	event: InputEvent,
	_hit: Vector3,
	_normal: Vector3,
	_shape_idx: int,
	action_name: String
) -> void:
	if not is_mode_active or GameState.current_station != "table":
		return
	if GameState.is_station_moving or GameState.is_mode_switching or _is_animating:
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	get_viewport().set_input_as_handled()
	if not bool(_btn_enabled_state.get(action_name, false)):
		_explain_disabled_action(action_name)
		return
	_on_action_triggered(action_name)


func _explain_disabled_action(action_name: String) -> void:
	match action_name:
		"deal":
			if GameState.is_blackjack_playing:
				return
			if GameState.machine_credit < _selected_bet:
				EventBus.sfx_requested.emit("insufficient_funds", 1.0)
				EventBus.toast_requested.emit("筹码不足 $%d，请按 [2] 前往中槽投钞换筹" % _selected_bet, "normal")
		"double":
			if _engine.phase != BlackjackEngine.Phase.PLAYER_TURN:
				return
			var hand: BlackjackHand = _engine.get_active_hand()
			if hand == null:
				return
			EventBus.sfx_requested.emit("insufficient_funds", 0.94)
			if not GameState.has_upgrade(Catalog.ID_BJ_GOLDEN_CHIP) and (hand.cards.size() > 2 or hand.is_split_hand):
				EventBus.toast_requested.emit("分牌后/补牌后加倍需在黑市购入【赌王金筹】", "normal")
			elif GameState.machine_credit < hand.bet:
				EventBus.toast_requested.emit("筹码不足 $%d，可按 [2] 回中槽补钞后再加倍" % hand.bet, "normal")
		"split":
			if _engine.phase != BlackjackEngine.Phase.PLAYER_TURN:
				return
			EventBus.sfx_requested.emit("insufficient_funds", 0.94)
			if _engine.player_hands.size() >= 2:
				EventBus.toast_requested.emit("当前已分牌，每局最多分为两手", "normal")
			elif not _engine.player_hands.is_empty():
				var h0: BlackjackHand = _engine.player_hands[0]
				if not h0.is_pair():
					EventBus.toast_requested.emit("起手两张同点数才可分牌", "normal")
				elif GameState.machine_credit < h0.bet:
					EventBus.toast_requested.emit("筹码不足 $%d，可按 [2] 回中槽补钞后再分牌" % h0.bet, "normal")


func _on_action_triggered(action_name: String) -> void:
	if _is_animating:
		return
	var animated: bool = DisplayServer.get_name() != "headless" and is_inside_tree()
	match action_name:
		"bet":
			cycle_bet()
		"deal":
			_start_round_core(animated)
		"hit":
			_hit_core(animated)
		"stand":
			_stand_core(animated)
		"double":
			if not _engine.can_double(GameState.machine_credit):
				_explain_disabled_action("double")
			else:
				_double_core(animated)
		"split":
			if not _engine.can_split(GameState.machine_credit):
				_explain_disabled_action("split")
			else:
				_split_core(animated)


func _sync_upgrades() -> void:
	# 1) UV 透视灯
	var has_uv: bool = GameState.has_upgrade(Catalog.ID_BJ_UV_LAMP)
	var m_uv: Node3D = _refs.get("Mount_UVLamp") as Node3D
	if has_uv and _uv_lamp_prop == null and m_uv != null:
		_uv_lamp_prop = _props.build_bj_uv_lamp(m_uv, false, 1)
	if _uv_lamp_prop != null:
		_uv_lamp_prop.visible = has_uv
	_sync_dealer_hole_uv_peek()

	# 2) 脉冲记牌器
	var has_counter: bool = GameState.has_upgrade(Catalog.ID_BJ_CARD_COUNTER)
	var m_cnt: Node3D = _refs.get("Mount_CardCounter") as Node3D
	if has_counter and _card_counter_prop == null and m_cnt != null:
		_card_counter_prop = _props.build_bj_card_counter(m_cnt, false, 1)
	if _card_counter_prop != null:
		_card_counter_prop.visible = has_counter
		if has_counter:
			_sync_card_counter_readout()

	# 3) 袖口藏牌器
	var sleeve_charges: int = GameState.bj_sleeve_swap_charges
	var has_sleeve: bool = sleeve_charges > 0
	var m_slv: Node3D = _refs.get("Mount_SleeveSwap") as Node3D
	if has_sleeve and _sleeve_swap_prop == null and m_slv != null:
		_sleeve_swap_prop = _props.build_bj_sleeve_swap(m_slv, false, 1)
	if _sleeve_swap_prop != null:
		_sleeve_swap_prop.visible = has_sleeve or _sleeve_fx_time > 0.0
	_sync_sleeve_visual()
	if _sleeve_toggle_area != null:
		_sleeve_toggle_area.input_ray_pickable = is_mode_active and has_sleeve

	# 4) 赌王金筹 + 台呢烫金文字实时切换
	var has_golden: bool = GameState.has_upgrade(Catalog.ID_BJ_GOLDEN_CHIP)
	var m_gold: Node3D = _refs.get("Mount_GoldenChip") as Node3D
	if has_golden and _golden_chip_prop == null and m_gold != null:
		_golden_chip_prop = _props.build_bj_golden_chip(m_gold, false, 1)
	if _golden_chip_prop != null:
		_golden_chip_prop.visible = has_golden
	if has_golden != _felt_shows_2_to_1:
		_felt_shows_2_to_1 = has_golden
		var felt_mat: StandardMaterial3D = _refs.get("felt_mat") as StandardMaterial3D
		if felt_mat != null:
			felt_mat.albedo_texture = CardPrint.create_felt_artwork_texture(has_golden)

	# 5) 磁控发牌靴（Lv1 -> Lv2 升级时自动替换）
	var mag_lv: int = GameState.get_upgrade_level(Catalog.ID_BJ_MAGNETIC_SHOE)
	var m_mag: Node3D = _refs.get("Mount_MagneticShoe") as Node3D
	if mag_lv > 0 and m_mag != null and (_magnetic_shoe_prop == null or _magnetic_shoe_built_level != mag_lv):
		if _magnetic_shoe_prop != null and is_instance_valid(_magnetic_shoe_prop):
			_magnetic_shoe_prop.queue_free()
		_magnetic_shoe_prop = _props.build_bj_magnetic_shoe(m_mag, false, mag_lv)
		_magnetic_shoe_built_level = mag_lv
	if _magnetic_shoe_prop != null:
		_magnetic_shoe_prop.visible = mag_lv > 0

	# 6) 狂热双倍印章
	var stamp_charges: int = GameState.double_stamp_charges
	var m_stamp: Node3D = _refs.get("Mount_DoubleStamp") as Node3D
	if stamp_charges > 0 and _stamp_prop == null and m_stamp != null:
		_stamp_prop = _props.build_stamp(m_stamp, true)
		_stamp_counter_label = _stamp_prop.get_node_or_null("InkCase/ChargePlate/Charges") as Label3D
	if _stamp_prop != null:
		_stamp_prop.visible = stamp_charges > 0 or (_stamp_fx_time > 0.0 and DisplayServer.get_name() != "headless")
	if _stamp_counter_label != null:
		_stamp_counter_label.text = "余 %d" % stamp_charges


func _sync_sleeve_visual() -> void:
	if _sleeve_swap_prop != null and is_instance_valid(_sleeve_swap_prop):
		Props.set_bj_sleeve_state(_sleeve_swap_prop, _auto_sleeve_enabled, GameState.bj_sleeve_swap_charges)


func _sync_card_counter_readout() -> void:
	if _card_counter_prop != null and is_instance_valid(_card_counter_prop):
		Props.set_bj_counter_readout(
			_card_counter_prop,
			_engine.shoe.get_true_count(),
			_engine.shoe.get_high_card_percent()
		)


func _sync_dealer_hole_uv_peek() -> void:
	if _dealer_card_nodes.size() < 2:
		return
	var hole_card: Card3D = _dealer_card_nodes[1]
	if hole_card == null or not is_instance_valid(hole_card):
		return
	var should_peek: bool = (
		GameState.has_upgrade(Catalog.ID_BJ_UV_LAMP)
		and not _dealer_hole_revealed
		and _engine.phase == BlackjackEngine.Phase.PLAYER_TURN
	)
	hole_card.set_uv_peek_visible(should_peek)


func _reset_prop_poses() -> void:
	for prop: Node3D in [_uv_lamp_prop, _sleeve_swap_prop, _golden_chip_prop, _magnetic_shoe_prop, _stamp_prop]:
		if prop != null and is_instance_valid(prop):
			PropMotion.sample_motion(prop, 0.0, 0.0)


func _clamp_selected_bet_to_unlocked() -> void:
	if not GameState.is_blackjack_bet_unlocked(_selected_bet):
		var tiers: Array[int] = GameState.get_unlocked_blackjack_bet_tiers()
		_selected_bet = tiers[tiers.size() - 1]


func _refresh_shoe_visuals() -> void:
	var discard_mesh: MeshInstance3D = _refs.get("DiscardStackMesh") as MeshInstance3D
	if _refs.has("PushRoller"):
		TableBuilder.set_shoe_fill(_refs, _engine.shoe.get_shoe_ratio())
	if discard_mesh != null:
		var dealt_ratio: float = float(_engine.shoe.get_dealt_count()) / float(BlackjackConfig.SHOE_CAPACITY)
		discard_mesh.scale.y = clampf(dealt_ratio, 0.03, 1.0)


func _update_bet_spot_glow() -> void:
	var mats: Dictionary = _refs.get("bet_glow_mats", {}) as Dictionary
	if mats.is_empty():
		return
	var wave: float = 0.5 + 0.5 * sin(_clock * 2.8)
	var waiting: bool = _engine.phase == BlackjackEngine.Phase.IDLE or _engine.phase == BlackjackEngine.Phase.SETTLED
	var split_mode: bool = _is_split_layout()
	var center_mat: StandardMaterial3D = mats.get("center") as StandardMaterial3D
	if center_mat != null:
		center_mat.albedo_color.a = (0.24 + 0.22 * wave) if waiting else 0.14
	var left_mat: StandardMaterial3D = mats.get("left") as StandardMaterial3D
	var right_mat: StandardMaterial3D = mats.get("right") as StandardMaterial3D
	if split_mode:
		var active_idx: int = _engine.active_hand_index
		if left_mat != null:
			left_mat.albedo_color.a = (0.26 + 0.20 * wave) if (active_idx == 0 and _engine.phase == BlackjackEngine.Phase.PLAYER_TURN) else 0.12
		if right_mat != null:
			right_mat.albedo_color.a = (0.26 + 0.20 * wave) if (active_idx == 1 and _engine.phase == BlackjackEngine.Phase.PLAYER_TURN) else 0.12


func _is_split_layout() -> bool:
	return _engine.player_hands.size() >= 2


func _refresh_bet_chips() -> void:
	var split_mode: bool = _is_split_layout()
	var ring_c: Node3D = _refs.get("BetRingCenter") as Node3D
	var ring_l: Node3D = _refs.get("BetRingLeft") as Node3D
	var ring_r: Node3D = _refs.get("BetRingRight") as Node3D
	if ring_c != null:
		ring_c.visible = not split_mode
	if ring_l != null:
		ring_l.visible = split_mode
	if ring_r != null:
		ring_r.visible = split_mode

	var origins: Array[Node3D] = [
		(_refs.get("BetLeftOrigin") if split_mode else _refs.get("BetCenterOrigin")) as Node3D,
		_refs.get("BetRightOrigin") as Node3D,
	]
	var idle: bool = _engine.phase == BlackjackEngine.Phase.IDLE or _engine.player_hands.is_empty()
	for i: int in range(2):
		var bet: int = _selected_bet if (idle and i == 0) else 0
		if not idle and i < _engine.player_hands.size():
			bet = _engine.player_hands[i].bet
		var target_parent: Node3D = origins[i]
		var old: Node3D = _bet_chip_nodes[i]
		if is_instance_valid(old):
			if int(old.get_meta("bet", 0)) == bet and old.get_parent() == target_parent:
				continue
			old.hide()
			old.queue_free()
			_bet_chip_nodes[i] = null
		if target_parent != null and bet > 0:
			_bet_chip_nodes[i] = _table_builder.build_chip_stack(target_parent, bet)
			_bet_chip_nodes[i].set_meta("bet", bet)


func _set_score_label(label_key: String, text_str: String, color: Color = Color("#34d966")) -> void:
	var lbl: Label3D = _refs.get(label_key) as Label3D
	if lbl == null:
		return
	lbl.text = text_str
	lbl.modulate = color
	var nominal: float = SCORE_NOMINAL_HEIGHT / float(maxi(1, lbl.font_size))
	var width_px: float = 1.0
	if lbl.font != null and not text_str.is_empty():
		width_px = maxf(1.0, lbl.font.get_string_size(text_str, HORIZONTAL_ALIGNMENT_LEFT, -1, lbl.font_size).x)
	lbl.pixel_size = minf(nominal, SCORE_BEZEL_MAX_WIDTH / width_px)


func _refresh_scores() -> void:
	if _engine.dealer_hand == null or _engine.dealer_hand.cards.is_empty():
		_set_score_label("DealerScoreLabel", "–", Color("#24a84d"))
	else:
		var uv_active: bool = (
			GameState.has_upgrade(Catalog.ID_BJ_UV_LAMP)
			and not _dealer_hole_revealed
			and _engine.phase == BlackjackEngine.Phase.PLAYER_TURN
		)
		var d_text: String = _engine.get_dealer_visible_score(_dealer_hole_revealed or uv_active)
		var d_col: Color = Color("#d9a3ff") if uv_active else (Color("#ff3b3b") if _dealer_hole_revealed and _engine.dealer_hand.is_bust() else Color("#34d966"))
		_set_score_label("DealerScoreLabel", d_text, d_col)

	var split_mode: bool = _is_split_layout()
	var left_panel: Node3D = _refs.get("PlayerScoreLeftPanel") as Node3D
	var right_panel: Node3D = _refs.get("PlayerScoreRightPanel") as Node3D
	if left_panel != null:
		left_panel.position.x = -0.312 if split_mode else -0.205
	if right_panel != null:
		right_panel.position.x = 0.312
		right_panel.visible = split_mode

	var left_hand: BlackjackHand = _engine.player_hands[0] if _engine.player_hands.size() >= 1 else null
	var right_hand: BlackjackHand = _engine.player_hands[1] if _engine.player_hands.size() >= 2 else null
	_set_hand_score("PlayerScoreLeftLabel", left_hand)
	_set_hand_score("PlayerScoreRightLabel", right_hand)
	_refresh_hand_outcomes()


func _refresh_hand_outcomes() -> void:
	var split_mode: bool = _is_split_layout()
	var settled: bool = _engine.phase == BlackjackEngine.Phase.SETTLED
	var keys: Array[String] = ["OutcomeLeftLabel", "OutcomeRightLabel"]
	for idx: int in range(2):
		var lbl: Label3D = _refs.get(keys[idx]) as Label3D
		if lbl == null:
			continue
		if not settled or idx >= _engine.player_hands.size():
			lbl.visible = false
			continue
		var hand: BlackjackHand = _engine.player_hands[idx]
		if hand.outcome.is_empty():
			lbl.visible = false
			continue
		lbl.position.x = (-TableBuilder.HAND_X if idx == 0 else TableBuilder.HAND_X) if split_mode else 0.0
		match hand.outcome:
			BlackjackHand.OUTCOME_BLACKJACK:
				lbl.text = "BLACKJACK! +$%d" % hand.net_profit
				lbl.modulate = Color("#fff099")
			BlackjackHand.OUTCOME_WIN:
				lbl.text = "WIN +$%d" % hand.net_profit
				lbl.modulate = Color("#5cffb0")
			BlackjackHand.OUTCOME_PUSH:
				lbl.text = "PUSH 退注"
				lbl.modulate = Color("#8aeaff")
			BlackjackHand.OUTCOME_BUST:
				lbl.text = "BUST -$%d" % hand.bet
				lbl.modulate = Color("#ff5c7a")
			BlackjackHand.OUTCOME_LOSE:
				lbl.text = "LOSE -$%d" % hand.bet
				lbl.modulate = Color("#ff5c7a")
			_:
				lbl.visible = false
				continue
		lbl.visible = true


func _set_hand_score(label_key: String, hand: BlackjackHand) -> void:
	if hand == null or hand.cards.is_empty():
		_set_score_label(label_key, "–", Color("#24a84d"))
		return
	var col: Color = Color("#34d966")
	if hand.outcome == BlackjackHand.OUTCOME_BLACKJACK:
		col = Color("#3cff8a")
	elif hand.outcome == BlackjackHand.OUTCOME_WIN:
		col = Color("#3cff8a")
	elif hand.outcome == BlackjackHand.OUTCOME_BUST or hand.outcome == BlackjackHand.OUTCOME_LOSE:
		col = Color("#ff3b3b")
	elif hand.outcome == BlackjackHand.OUTCOME_PUSH:
		col = Color("#8aeaff")
	elif hand.is_bust():
		col = Color("#ff5c7a")
	_set_score_label(label_key, hand.get_score_label(false), col)


func _refresh_active_indicator(animate: bool = true) -> void:
	var indicator: Node3D = _refs.get("ActiveHandIndicator") as Node3D
	if indicator == null:
		return
	var show_ind: bool = _engine.phase == BlackjackEngine.Phase.PLAYER_TURN and not _engine.player_hands.is_empty()
	indicator.visible = show_ind
	if not show_ind:
		return
	var target_x: float = 0.0
	if _is_split_layout():
		target_x = -TableBuilder.HAND_X if _engine.active_hand_index == 0 else TableBuilder.HAND_X
	if _indicator_tween != null and _indicator_tween.is_valid():
		_indicator_tween.kill()
	if animate and DisplayServer.get_name() != "headless" and is_inside_tree():
		_indicator_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_indicator_tween.tween_property(indicator, "position:x", target_x, 0.22)
	else:
		indicator.position.x = target_x


func _refresh_action_buttons() -> void:
	var idle_or_settled: bool = _engine.phase == BlackjackEngine.Phase.IDLE or _engine.phase == BlackjackEngine.Phase.SETTLED
	var credit: int = GameState.machine_credit
	var enabled_map: Dictionary = {
		"deal": not _is_animating and idle_or_settled and credit >= _selected_bet,
		"hit": not _is_animating and _engine.can_hit(),
		"stand": not _is_animating and _engine.can_stand(),
		"double": not _is_animating and _engine.can_double(credit),
		"split": not _is_animating and _engine.can_split(credit),
	}
	var buttons: Dictionary = _refs.get("buttons", {}) as Dictionary
	for action_name: String in enabled_map.keys():
		var is_en: bool = bool(enabled_map[action_name])
		_btn_enabled_state[action_name] = is_en
		var btn: TableBuilder.ActionButton = buttons.get(action_name) as TableBuilder.ActionButton
		if btn == null:
			continue
		btn.set_enabled(is_en)
		# 允许玩家点击不可用的 DEAL/DOUBLE/SPLIT 获得明确原因提示
		var explainable: bool = (
			(action_name == "deal" and idle_or_settled)
			or (action_name in ["double", "split"] and _engine.phase == BlackjackEngine.Phase.PLAYER_TURN)
		)
		btn.input_ray_pickable = is_mode_active and (is_en or explainable)

	# 刷新 5 槽实体筹码槽 & 桌前 CHIPS 余额黄铜小屏
	var chips_lbl: Label3D = _refs.get("TableChipsLabel") as Label3D
	if chips_lbl != null:
		chips_lbl.text = "CHIPS: $%d   ·   当前底注 $%d" % [credit, _selected_bet]
		chips_lbl.modulate = Color("#34d966") if credit >= _selected_bet else Color("#ff5a5a")

	var rack_interactive: bool = not _is_animating and idle_or_settled
	var chip_buttons: Dictionary = _refs.get("chip_buttons", {}) as Dictionary
	for tier_key: Variant in chip_buttons.keys():
		var tier: int = int(tier_key)
		var cb: TableBuilder.ChipRackButton = chip_buttons[tier_key] as TableBuilder.ChipRackButton
		if cb == null:
			continue
		var unlocked: bool = GameState.is_blackjack_bet_unlocked(tier)
		cb.update_visual(tier == _selected_bet, unlocked, rack_interactive)
		cb.input_ray_pickable = is_mode_active


func _publish_state() -> void:
	var state: Dictionary = {
		"phase": _engine.phase,
		"bet": _selected_bet,
		"max_unlocked_bet": GameState.max_unlocked_blackjack_bet,
		"shoe_remaining": _engine.shoe.get_remaining_count(),
		"shoe_capacity": BlackjackConfig.SHOE_CAPACITY,
		"shoe_ratio": _engine.shoe.get_shoe_ratio(),
		"true_count": _engine.shoe.get_true_count(),
		"high_card_percent": _engine.shoe.get_high_card_percent(),
		"auto_sleeve_enabled": _auto_sleeve_enabled,
		"sleeve_charges": GameState.bj_sleeve_swap_charges,
		"is_playing": GameState.is_blackjack_playing,
		"is_animating": _is_animating,
		"active_hand_index": _engine.active_hand_index,
		"hand_count": _engine.player_hands.size(),
	}
	GameState.update_blackjack_state(state)

#endregion


#region Round Flow & Card Animation

func _clear_table_cards() -> void:
	for lbl_key: String in ["OutcomeLeftLabel", "OutcomeRightLabel"]:
		var out_lbl: Label3D = _refs.get(lbl_key) as Label3D
		if out_lbl != null:
			out_lbl.visible = false
	for c: Card3D in _dealer_card_nodes:
		if is_instance_valid(c):
			c.queue_free()
	_dealer_card_nodes.clear()
	for h_idx: int in range(2):
		for c: Card3D in _hand_card_nodes[h_idx]:
			if is_instance_valid(c):
				c.queue_free()
		_hand_card_nodes[h_idx].clear()


func _deal_origin_local_to(target_parent: Node3D) -> Vector3:
	var deal_marker: Marker3D = _refs.get("DealOrigin") as Marker3D
	if deal_marker != null and target_parent != null and deal_marker.is_inside_tree() and target_parent.is_inside_tree():
		return target_parent.to_local(deal_marker.global_position)
	return Vector3(0.36, 0.05, -0.10)


func _spawn_card_on(origin_key: String, card_data: Dictionary, face_up: bool, index: int, count: int, animated: bool) -> Card3D:
	var parent_marker: Marker3D = _refs.get(origin_key) as Marker3D
	if parent_marker == null:
		return null
	var card_node: Card3D = Card3D.new()
	parent_marker.add_child(card_node)
	card_node.setup_card(int(card_data["rank"]), int(card_data["suit"]), face_up)
	var target_pos: Vector3 = TableBuilder.card_offset(index, count)
	var yaw: float = randf_range(-0.025, 0.025) if animated else 0.0
	if animated:
		_feed_remaining += FEED_INTERVAL
		var start_pos: Vector3 = _deal_origin_local_to(parent_marker)
		card_node.deal_from_to(start_pos, target_pos, yaw, face_up, 0.24)
	else:
		card_node.position = target_pos
		card_node.rotation.y = yaw
	return card_node


func _relayout_card_row(nodes: Array, animated: bool) -> void:
	var count: int = nodes.size()
	for i: int in range(count):
		var c: Card3D = nodes[i] as Card3D
		if c == null or not is_instance_valid(c):
			continue
		var target_pos: Vector3 = TableBuilder.card_offset(i, count)
		if animated and c.is_inside_tree():
			var tw: Tween = c.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw.tween_property(c, "position", target_pos, 0.16)
		else:
			c.position = target_pos


func _build_round_options() -> Dictionary:
	return {
		"has_golden_chip": GameState.has_upgrade(Catalog.ID_BJ_GOLDEN_CHIP),
		"has_uv_lamp": GameState.has_upgrade(Catalog.ID_BJ_UV_LAMP),
		"magnetic_chance": GameState.get_bj_magnetic_shoe_chance(),
		"sleeve_swap_enabled": _auto_sleeve_enabled,
		"sleeve_swap_charges": GameState.bj_sleeve_swap_charges,
	}


func _start_round_core(animated: bool) -> Dictionary:
	if GameState.is_blackjack_playing or _is_animating:
		return {"ok": false, "reason": "busy"}
	if GameState.machine_credit < _selected_bet:
		EventBus.sfx_requested.emit("insufficient_funds", 1.0)
		EventBus.toast_requested.emit("筹码额度不足 $%d，请按 [2] 前往中槽投钞换筹" % _selected_bet, "normal")
		return {"ok": false, "reason": "insufficient_credit"}

	if not GameState.spend_blackjack_bet(_selected_bet):
		return {"ok": false, "reason": "spend_failed"}

	GameState.set_blackjack_playing(true)
	_dealer_hole_revealed = false
	_clear_table_cards()

	var start_res: Dictionary = _engine.start_round(_selected_bet, _build_round_options())
	if not bool(start_res.get("ok", false)):
		GameState.set_blackjack_playing(false)
		return start_res

	EventBus.blackjack_round_started.emit(_selected_bet)
	EventBus.sfx_requested.emit("chip_stack", randf_range(0.95, 1.05))
	if bool(start_res.get("reshuffled", false)):
		EventBus.sfx_requested.emit("shoe_shuffle", 1.0)
		EventBus.toast_requested.emit("到达切牌线，6 副牌靴已自动重新洗牌", "normal")

	_refresh_bet_chips()
	_refresh_shoe_visuals()
	_sync_card_counter_readout()
	_counter_fx_time = FX_DURATION_COUNTER
	_publish_state()

	if animated:
		_animate_initial_deal(start_res)
		return start_res

	# 无头 / 同步模式直接放置 4 张牌（未分牌时单手居中显示）
	var p_cards: Array = start_res["player_cards"] as Array
	var d_cards: Array = start_res["dealer_cards"] as Array
	for i: int in range(p_cards.size()):
		_hand_card_nodes[0].append(_spawn_card_on("HandCenterOrigin", p_cards[i] as Dictionary, true, i, p_cards.size(), false))
	_dealer_card_nodes.append(_spawn_card_on("DealerCardOrigin", d_cards[0] as Dictionary, true, 0, 2, false))
	_dealer_card_nodes.append(_spawn_card_on("DealerCardOrigin", d_cards[1] as Dictionary, false, 1, 2, false))

	if bool(start_res.get("immediate_settle", false)):
		_finalize_round_immediate(start_res["result"] as BlackjackRoundResult)
	else:
		_sync_dealer_hole_uv_peek()
		if GameState.has_upgrade(Catalog.ID_BJ_UV_LAMP):
			_uv_fx_time = FX_DURATION_UV
			EventBus.sfx_requested.emit("uv_scan", 1.0)
		_refresh_scores()
		_refresh_active_indicator(false)
		_refresh_action_buttons()
		_publish_state()
	return start_res


func _animate_initial_deal(start_res: Dictionary) -> void:
	_action_serial += 1
	var my_serial: int = _action_serial
	_is_animating = true
	_refresh_action_buttons()

	var p_cards: Array = start_res["player_cards"] as Array
	var d_cards: Array = start_res["dealer_cards"] as Array

	var sequence: Array[Dictionary] = [
		{"target": "player", "card": p_cards[0], "face_up": true, "idx": 0},
		{"target": "dealer", "card": d_cards[0], "face_up": true, "idx": 0},
		{"target": "player", "card": p_cards[1], "face_up": true, "idx": 1},
		{"target": "dealer", "card": d_cards[1], "face_up": false, "idx": 1},
	]
	for step: Dictionary in sequence:
		if not is_inside_tree() or my_serial != _action_serial:
			return
		EventBus.sfx_requested.emit("card_slide", randf_range(0.95, 1.06))
		if str(step["target"]) == "player":
			var cn: Card3D = _spawn_card_on("HandCenterOrigin", step["card"] as Dictionary, true, int(step["idx"]), 2, true)
			_hand_card_nodes[0].append(cn)
		else:
			var dn: Card3D = _spawn_card_on("DealerCardOrigin", step["card"] as Dictionary, bool(step["face_up"]), int(step["idx"]), 2, true)
			_dealer_card_nodes.append(dn)
		await get_tree().create_timer(0.14).timeout

	if not is_inside_tree() or my_serial != _action_serial:
		return
	await get_tree().create_timer(0.14).timeout
	if not is_inside_tree() or my_serial != _action_serial:
		return

	_is_animating = false
	if bool(start_res.get("immediate_settle", false)):
		_animate_dealer_and_settle(start_res["result"] as BlackjackRoundResult)
	else:
		_sync_dealer_hole_uv_peek()
		if GameState.has_upgrade(Catalog.ID_BJ_UV_LAMP):
			_uv_fx_time = FX_DURATION_UV
			EventBus.sfx_requested.emit("uv_scan", 1.0)
		_refresh_scores()
		_refresh_active_indicator(true)
		_refresh_action_buttons()
		_publish_state()


func _hit_core(animated: bool) -> Dictionary:
	if not _engine.can_hit() or _is_animating:
		return {"ok": false, "reason": "cannot_hit"}
	_engine.set_sleeve_swap_charges(GameState.bj_sleeve_swap_charges)
	_engine.set_sleeve_swap_enabled(_auto_sleeve_enabled)

	var res: Dictionary = _engine.hit()
	if not bool(res.get("ok", false)):
		return res
	_handle_post_draw_action(res, animated)
	return res


func _double_core(animated: bool) -> Dictionary:
	if not _engine.can_double(GameState.machine_credit) or _is_animating:
		return {"ok": false, "reason": "cannot_double"}
	var active_hand: BlackjackHand = _engine.get_active_hand()
	if active_hand == null:
		return {"ok": false, "reason": "no_hand"}
	var extra_bet: int = active_hand.bet
	if not GameState.spend_blackjack_bet(extra_bet):
		EventBus.sfx_requested.emit("insufficient_funds", 1.0)
		return {"ok": false, "reason": "insufficient_credit"}

	EventBus.sfx_requested.emit("chip_stack", 1.12)
	_engine.set_sleeve_swap_charges(GameState.bj_sleeve_swap_charges)
	_engine.set_sleeve_swap_enabled(_auto_sleeve_enabled)
	var res: Dictionary = _engine.double_down(extra_bet)
	if not bool(res.get("ok", false)):
		return res
	_refresh_bet_chips()
	_handle_post_draw_action(res, animated)
	return res


func _split_core(animated: bool) -> Dictionary:
	if not _engine.can_split(GameState.machine_credit) or _is_animating:
		return {"ok": false, "reason": "cannot_split"}
	var extra_bet: int = _engine.player_hands[0].bet
	if not GameState.spend_blackjack_bet(extra_bet):
		EventBus.sfx_requested.emit("insufficient_funds", 1.0)
		return {"ok": false, "reason": "insufficient_credit"}

	var res: Dictionary = _engine.split(extra_bet)
	if not bool(res.get("ok", false)):
		return res

	EventBus.sfx_requested.emit("chip_stack", 1.08)
	EventBus.sfx_requested.emit("card_slide", 1.02)

	# 将单手居中的两张起手牌分别展开迁移至左右手，并各自补发 1 张新牌
	var left_origin: Marker3D = _refs.get("HandLeftOrigin") as Marker3D
	var right_origin: Marker3D = _refs.get("HandRightOrigin") as Marker3D
	if _hand_card_nodes[0].size() >= 2:
		var moved_right: Card3D = _hand_card_nodes[0].pop_back() as Card3D
		var moved_left: Card3D = _hand_card_nodes[0][0] as Card3D
		if moved_left != null and left_origin != null:
			moved_left.reparent(left_origin, true)
		if moved_right != null and right_origin != null:
			moved_right.reparent(right_origin, true)
			_hand_card_nodes[1].append(moved_right)

	var left_new: Card3D = _spawn_card_on("HandLeftOrigin", res["left_card"] as Dictionary, true, 1, 2, animated)
	var right_new: Card3D = _spawn_card_on("HandRightOrigin", res["right_card"] as Dictionary, true, 1, 2, animated)
	if left_new != null:
		_hand_card_nodes[0].append(left_new)
	if right_new != null:
		_hand_card_nodes[1].append(right_new)
	_relayout_card_row(_hand_card_nodes[0], animated)
	_relayout_card_row(_hand_card_nodes[1], animated)

	_refresh_bet_chips()
	_refresh_shoe_visuals()
	_sync_card_counter_readout()
	_counter_fx_time = FX_DURATION_COUNTER
	_refresh_scores()
	_refresh_active_indicator(animated)
	_publish_state()

	if _engine.phase == BlackjackEngine.Phase.DEALER_TURN:
		var settled: BlackjackRoundResult = _engine.resolve_dealer_and_settle()
		if animated:
			_animate_dealer_and_settle(settled)
		else:
			_finalize_round_immediate(settled)
	else:
		_refresh_action_buttons()
	return res


func _stand_core(animated: bool) -> Dictionary:
	if not _engine.can_stand() or _is_animating:
		return {"ok": false, "reason": "cannot_stand"}
	var res: Dictionary = _engine.stand()
	if not bool(res.get("ok", false)):
		return res
	EventBus.sfx_requested.emit("button_click", 1.0)
	_refresh_scores()
	_refresh_active_indicator(animated)
	_publish_state()

	if _engine.phase == BlackjackEngine.Phase.DEALER_TURN:
		var settled: BlackjackRoundResult = _engine.resolve_dealer_and_settle()
		if animated:
			_animate_dealer_and_settle(settled)
		else:
			_finalize_round_immediate(settled)
	else:
		_refresh_action_buttons()
	return res


func _handle_post_draw_action(res: Dictionary, animated: bool) -> void:
	var hand_idx: int = int(res.get("hand_index", 0))
	var origin_key: String = ("HandLeftOrigin" if hand_idx == 0 else "HandRightOrigin") if _is_split_layout() else "HandCenterOrigin"
	var card_data: Dictionary = res["card"] as Dictionary
	var mag_triggered: bool = bool(res.get("magnetic_triggered", false))
	var sleeve_swapped: bool = bool(res.get("sleeve_swapped", false))

	if mag_triggered:
		_mag_fx_time = FX_DURATION_MAG
		EventBus.sfx_requested.emit("mag_shoe_clamp", 1.0)
		EventBus.toast_requested.emit("磁控发牌靴择优发牌！", "win")

	if sleeve_swapped:
		GameState.consume_bj_sleeve_swap_charge()
		_sleeve_fx_time = FX_DURATION_SLEEVE
		EventBus.sfx_requested.emit("sleeve_swap", 1.0)
		var orig_card: Dictionary = res.get("original_card", {}) as Dictionary
		EventBus.toast_requested.emit(
			"袖口藏牌器救命！偷换 %s → %s（余 %d 次）" % [
				BlackjackConfig.format_card_short(int(orig_card.get("rank", 10)), int(orig_card.get("suit", 0))),
				BlackjackConfig.format_card_short(int(card_data.get("rank", 1)), int(card_data.get("suit", 0))),
				GameState.bj_sleeve_swap_charges,
			],
			"win"
		)

	EventBus.sfx_requested.emit("card_slide", randf_range(0.96, 1.06))
	var new_count: int = _hand_card_nodes[hand_idx].size() + 1
	var card_node: Card3D = _spawn_card_on(origin_key, card_data, true, new_count - 1, new_count, animated)
	if card_node != null:
		if sleeve_swapped:
			card_node.set_highlight_state("swapped")
		elif bool(res.get("busted", false)):
			card_node.set_highlight_state("bust")
		_hand_card_nodes[hand_idx].append(card_node)
	_relayout_card_row(_hand_card_nodes[hand_idx], animated)

	if bool(res.get("busted", false)):
		EventBus.sfx_requested.emit("bj_bust", 1.0)
		for cn: Card3D in _hand_card_nodes[hand_idx]:
			if is_instance_valid(cn):
				cn.set_highlight_state("bust")

	_refresh_shoe_visuals()
	_sync_card_counter_readout()
	_counter_fx_time = FX_DURATION_COUNTER
	_sync_sleeve_visual()
	_refresh_scores()
	_refresh_active_indicator(animated)
	_publish_state()

	if _engine.phase == BlackjackEngine.Phase.DEALER_TURN:
		var settled: BlackjackRoundResult = _engine.resolve_dealer_and_settle()
		if animated:
			_animate_dealer_and_settle(settled)
		else:
			_finalize_round_immediate(settled)
	else:
		_refresh_action_buttons()


func _animate_dealer_and_settle(result: BlackjackRoundResult) -> void:
	_action_serial += 1
	var my_serial: int = _action_serial
	_is_animating = true
	_refresh_action_buttons()
	_refresh_active_indicator(false)

	# 1) 翻开庄家暗牌
	_dealer_hole_revealed = true
	if _dealer_card_nodes.size() >= 2 and is_instance_valid(_dealer_card_nodes[1]):
		_dealer_card_nodes[1].set_face_up(true, true, 0.24)
		EventBus.sfx_requested.emit("card_flip", 1.0)
	_refresh_scores()
	await get_tree().create_timer(0.30).timeout
	if not is_inside_tree() or my_serial != _action_serial:
		return

	# 2) 庄家依次补牌（若 S17 补牌列表非空）
	var extra_cards: Array[Dictionary] = _engine.get_dealer_drawn_cards()
	var total_dealer_cards: int = 2 + extra_cards.size()
	for i: int in range(extra_cards.size()):
		EventBus.sfx_requested.emit("card_slide", randf_range(0.94, 1.04))
		var dn: Card3D = _spawn_card_on("DealerCardOrigin", extra_cards[i], true, 2 + i, total_dealer_cards, true)
		if dn != null:
			_dealer_card_nodes.append(dn)
		_relayout_card_row(_dealer_card_nodes, true)
		_refresh_shoe_visuals()
		_sync_card_counter_readout()
		_refresh_scores()
		await get_tree().create_timer(0.28).timeout
		if not is_inside_tree() or my_serial != _action_serial:
			return

	_is_animating = false
	_finalize_round_visuals_and_state(result)


func _finalize_round_immediate(result: BlackjackRoundResult) -> void:
	_dealer_hole_revealed = true
	if _dealer_card_nodes.size() >= 2 and is_instance_valid(_dealer_card_nodes[1]):
		_dealer_card_nodes[1].set_face_up(true, false, 0.0)
	var extra_cards: Array[Dictionary] = _engine.get_dealer_drawn_cards()
	var total_dealer_cards: int = 2 + extra_cards.size()
	for i: int in range(extra_cards.size()):
		var dn: Card3D = _spawn_card_on("DealerCardOrigin", extra_cards[i], true, 2 + i, total_dealer_cards, false)
		if dn != null:
			_dealer_card_nodes.append(dn)
	_relayout_card_row(_dealer_card_nodes, false)
	_finalize_round_visuals_and_state(result)


func _finalize_round_visuals_and_state(result: BlackjackRoundResult) -> void:
	GameState.set_blackjack_playing(false)
	GameState.register_finished_blackjack_round(result)

	if result != null:
		# 手牌高亮表现
		for h_idx: int in range(mini(2, result.player_hands.size())):
			var hand: BlackjackHand = result.player_hands[h_idx]
			var hl: String = "none"
			match hand.outcome:
				BlackjackHand.OUTCOME_BLACKJACK:
					hl = "blackjack"
				BlackjackHand.OUTCOME_WIN:
					hl = "win"
				BlackjackHand.OUTCOME_BUST, BlackjackHand.OUTCOME_LOSE:
					hl = "bust"
			for cn: Card3D in _hand_card_nodes[h_idx]:
				if is_instance_valid(cn):
					cn.set_highlight_state(hl)

		if result.golden_chip_applied:
			_golden_fx_time = FX_DURATION_GOLDEN
		if result.payout_multiplier == 2 and result.total_payout > result.total_bet:
			_stamp_fx_time = FX_DURATION_STAMP
			if _stamp_prop != null and DisplayServer.get_name() != "headless":
				_stamp_prop.visible = true

		# 结算音效与清晰提示
		if result.total_payout > result.total_bet:
			if result.has_natural_blackjack():
				EventBus.sfx_requested.emit("bj_blackjack", 1.0)
				EventBus.room_celebration_requested.emit("jackpot")
			else:
				EventBus.sfx_requested.emit("bj_win", 1.0)
				EventBus.room_celebration_requested.emit("big_win" if result.is_big_win() else "win")
			if result.total_payout >= BlackjackConfig.CASHOUT_CHIP_THRESHOLD:
				EventBus.toast_requested.emit(
					"本局获胜！筹码 $%d 已送往右槽兑奖台 [3]" % result.total_payout,
					"jackpot" if result.has_natural_blackjack() else "win"
				)
			else:
				EventBus.toast_requested.emit(
					"本局获胜！+$%d 已自动回充筹码额度" % result.total_payout,
					"win"
				)
		elif result.total_payout == result.total_bet and result.total_payout > 0:
			EventBus.sfx_requested.emit("chip_stack", 0.95)
			var all_push: bool = true
			for hand: BlackjackHand in result.player_hands:
				if hand.outcome != BlackjackHand.OUTCOME_PUSH:
					all_push = false
					break
			if all_push:
				EventBus.toast_requested.emit("平局退注！$%d 已退回筹码额度" % result.total_payout, "normal")
			else:
				EventBus.toast_requested.emit("分牌一胜一负持平！$%d 已退回筹码额度" % result.total_payout, "normal")
		else:
			if result.total_payout > 0:
				EventBus.toast_requested.emit("分牌部分回本 $%d 已退回筹码额度" % result.total_payout, "normal")
			else:
				EventBus.sfx_requested.emit("bj_bust", 0.94)

	_refresh_shoe_visuals()
	_sync_card_counter_readout()
	_sync_upgrades()
	_refresh_scores()
	_refresh_active_indicator(false)
	_refresh_action_buttons()
	_publish_state()

#endregion


#region Signal Callbacks

func _on_machine_credit_changed(_new_credit: int) -> void:
	_refresh_action_buttons()


func _on_upgrade_state_changed(_item_id: String, _value: int) -> void:
	_sync_upgrades()
	_refresh_scores()
	_refresh_action_buttons()
	_publish_state()


func _on_stage_progressed(_new_stage: int, _unlock_summary: String) -> void:
	_clamp_selected_bet_to_unlocked()
	_refresh_action_buttons()
	_publish_state()


func _on_reshuffle_requested() -> void:
	force_reshuffle()


func _on_game_reset() -> void:
	_feed_remaining = 0.0
	_action_serial += 1
	_is_animating = false
	_dealer_hole_revealed = false
	_selected_bet = BlackjackConfig.DEFAULT_BET
	_auto_sleeve_enabled = true
	_uv_fx_time = 0.0
	_sleeve_fx_time = 0.0
	_golden_fx_time = 0.0
	_mag_fx_time = 0.0
	_stamp_fx_time = 0.0
	_counter_fx_time = 0.0
	_clear_table_cards()
	_engine.reset_engine()
	_sync_upgrades()
	_reset_prop_poses()
	_refresh_bet_chips()
	_refresh_shoe_visuals()
	_refresh_scores()
	_refresh_active_indicator(false)
	_refresh_action_buttons()
	_publish_state()

#endregion
