extends StationModuleBase
class_name ScratchTableModule

## 左槽高面额刮刮乐桌面玩法模块（"scratch_off"）：
## 挂载于 TearTableRoot/TableBay/ActiveTableModule，常驻胡桃木桌、绿绒垫、台灯与右侧 PityBowl 保持不动。
## 支持：
## - 左侧待刮卡叠 + 近景 3D 刮刮卡（黄铜硬币实时拖拽刮银箔 / 65% 自动清箔）
## - [Space] 一键快刮、[Auto] 自动连刮（大奖 >= $100 自动停顿）与 2A speed_cutter 0.62x 加速
## - 独立隔离的刮刮乐桌面废卡堆（不与拉片票 TrashPile 互相干扰），按 $5=2/$10=3/$20=5 折算点数接入常驻 PityBowl
## - 中奖卡经 GameState.register_finished_scratch_card 结算并送往右侧 CashoutTray 堆叠

const Card3DScript = preload("res://scripts/scratch/scratch_card_3d.gd")
const Catalog = preload("res://scripts/core/shop_catalog.gd")
const Props = preload("res://scripts/scene/shop_prop_builder.gd")

const SPEED_CUTTER_TIME_SCALE: float = 0.62
const CLOSEUP_DISTANCE: float = 0.225
const CLOSEUP_VERTICAL_OFFSET: float = 0.008
const DEAL_FLIGHT_TIME: float = 0.24
const CHAIN_DEAL_FLIGHT_TIME: float = 0.14
const AUTO_SETTLE_DELAY: float = 0.42
const CHAIN_SETTLE_DELAY: float = 0.18
const CHAIN_SWEEP_INTERVAL: float = 0.12
const MAX_DECK_VISUALS: int = 20
const MAX_WASTE_VISUALS: int = 36

const DECK_POS: Vector3 = Vector3(-0.32, 0.0, 0.08)
const WASTE_PILE_POS: Vector3 = Vector3(0.32, 0.0, 0.14)
const TABLE_WAIT_POS: Vector3 = Vector3(0.0, 0.004, 0.03)
const CUTTER_BASE_POS: Vector3 = Vector3(-0.37, 0.0, -0.20)
const CUTTER_BASE_ROT_Y: float = 0.36
const HALF_CARD: float = Card3DScript.CARD_THICKNESS * 0.5

var _themes_by_id: Dictionary = {}
var _deck_mats: Dictionary = {}
var _deck_mesh: BoxMesh
var _waste_mesh: BoxMesh
var _font: SystemFont

var _at_table: bool = false
var _active_card: ScratchCard3D = null
var _card_flying: bool = false
var _card_ready_to_settle: bool = false
var _big_win_pause: bool = false
var _auto_settle_countdown: float = -1.0
var _auto_scratch_enabled: bool = false
var _chain_cooldown: float = 0.0
var _has_speed_cutter: bool = false

var _closeup_transform: Transform3D = Transform3D.IDENTITY
var _deck_root: Node3D
var _deck_cards: Array[MeshInstance3D] = []
var _deck_label: Label3D
var _waste_root: Node3D
var _waste_records: Array[Dictionary] = []
var _inspect_light: OmniLight3D
var _speed_cutter_prop: Node3D
var _stamp_prop: Node3D
var _stamp_press: Node3D
var _stamp_counter: Label3D
var _stamp_tween: Tween


func _ready() -> void:
	_init_resources()
	_compute_closeup_transform()
	_build_table_dressing()

	EventBus.station_changed.connect(_on_station_changed)
	EventBus.scratch_cards_dispensed.connect(_on_scratch_cards_dispensed)
	EventBus.quick_tear_requested.connect(_on_quick_scratch_requested)
	EventBus.auto_tear_toggle_requested.connect(_on_auto_scratch_toggle_requested)
	EventBus.upgrade_state_changed.connect(_on_upgrade_state_changed)
	EventBus.scratch_card_finished.connect(_on_scratch_card_finished_stamp)
	EventBus.pity_rebate_requested.connect(_on_pity_rebate_requested)
	EventBus.game_reset.connect(_on_game_reset)

	_sync_speed_cutter_state()
	_sync_stamp()
	_rebuild_deck_visuals()
	if is_mode_active:
		_sync_table_state()


func can_switch_away() -> bool:
	return not _card_flying


func _on_mode_activated() -> void:
	_at_table = GameState.current_station == "table"
	if _inspect_light != null:
		_inspect_light.visible = _at_table
	_sync_speed_cutter_state()
	_sync_stamp()
	_rebuild_deck_visuals()
	if _at_table:
		if _active_card != null and is_instance_valid(_active_card):
			_lift_waiting_card()
		elif not GameState.unopened_scratch_cards.is_empty():
			_draw_next_card(false)
	_sync_table_state()


func _on_mode_deactivated() -> void:
	_auto_scratch_enabled = false
	_auto_settle_countdown = -1.0
	_at_table = false
	if _inspect_light != null:
		_inspect_light.visible = false
	if _active_card != null and is_instance_valid(_active_card):
		_active_card.set_interactive(false)
		if not _card_ready_to_settle:
			_active_card.transform = Transform3D(
				Basis.from_euler(Vector3(-PI * 0.5, 0.0, 0.0)),
				TABLE_WAIT_POS
			)


#region Public / Testable API

func get_active_card() -> ScratchCard3D:
	return _active_card


func get_waste_card_count() -> int:
	return _waste_records.size()


func get_waste_points_in_pile() -> int:
	var total: int = 0
	for rec: Dictionary in _waste_records:
		total += int(rec.get("points", 0))
	return total


func draw_next_card_immediate() -> ScratchCard3D:
	if _active_card != null or GameState.unopened_scratch_cards.is_empty():
		return _active_card
	var data: ScratchCardData = GameState.pop_next_scratch_card()
	if data == null:
		return null
	var theme: ScratchThemes.ScratchThemeData = _get_theme(data.theme_id)
	var card: ScratchCard3D = Card3DScript.new()
	card.name = "ActiveScratchCard_%d" % data.card_uid
	add_child(card)
	card.setup(data, theme)
	card.transform = _closeup_transform
	card.set_interactive(_at_table)
	card.zone_revealed.connect(_on_card_zone_revealed)
	card.all_zones_revealed.connect(_on_card_all_zones_revealed)

	_active_card = card
	_card_flying = false
	_card_ready_to_settle = false
	_big_win_pause = false
	_auto_settle_countdown = -1.0
	_rebuild_deck_visuals()
	_sync_table_state()
	return card


func settle_active_card_immediate() -> void:
	if _active_card == null:
		return
	if _active_card.has_unrevealed_zone():
		_active_card.reveal_all_zones_immediate()
	_settle_active_card(true)

#endregion


func _process(delta: float) -> void:
	if not is_mode_active or not _at_table:
		return

	if _auto_settle_countdown > 0.0:
		_auto_settle_countdown -= delta
		if _auto_settle_countdown <= 0.0:
			_auto_settle_countdown = -1.0
			if _active_card != null and _card_ready_to_settle and not _big_win_pause:
				_settle_active_card(_auto_scratch_enabled)

	if _auto_scratch_enabled and not _big_win_pause:
		_chain_cooldown -= delta
		if _chain_cooldown <= 0.0:
			if _active_card != null and not _card_flying:
				if _active_card.is_quick_sweeping():
					return
				if _active_card.has_unrevealed_zone():
					_active_card.quick_scratch_next_zone(_time_scale())
					_chain_cooldown = _scaled_time(CHAIN_SWEEP_INTERVAL)
				elif _card_ready_to_settle:
					_settle_active_card(true)
					_chain_cooldown = _scaled_time(0.10)
			elif _active_card == null:
				if not GameState.unopened_scratch_cards.is_empty():
					_draw_next_card(true)
					_chain_cooldown = _scaled_time(CHAIN_DEAL_FLIGHT_TIME)
				else:
					_auto_scratch_enabled = false
					_sync_table_state()


func _unhandled_input(event: InputEvent) -> void:
	if not is_mode_active or not _at_table:
		return
	var key: InputEventKey = event as InputEventKey
	if key != null and key.keycode == KEY_SPACE and key.pressed and not key.echo:
		_trigger_quick_scratch()
		get_viewport().set_input_as_handled()


func _trigger_quick_scratch() -> void:
	if not is_mode_active or not _at_table:
		return
	if _active_card == null:
		if not GameState.unopened_scratch_cards.is_empty():
			_draw_next_card(_auto_scratch_enabled)
		return
	if _card_flying or _active_card.is_quick_sweeping():
		return
	if _active_card.has_unrevealed_zone():
		_active_card.quick_scratch_next_zone(_time_scale())
		return
	if _card_ready_to_settle:
		_settle_active_card(_auto_scratch_enabled)


func _on_quick_scratch_requested() -> void:
	if not is_mode_active:
		return
	_trigger_quick_scratch()


func _on_auto_scratch_toggle_requested() -> void:
	if not is_mode_active or not _at_table:
		return
	if _auto_scratch_enabled:
		_auto_scratch_enabled = false
		_sync_table_state()
		return
	if _active_card == null and GameState.unopened_scratch_cards.is_empty():
		EventBus.toast_requested.emit("桌面上没有待刮的刮刮乐", "normal")
		return
	_auto_scratch_enabled = true
	_chain_cooldown = 0.0
	if _big_win_pause and _active_card != null and _card_ready_to_settle:
		_settle_active_card(true)
		return
	_sync_table_state()


func _on_station_changed(station_name: String) -> void:
	if not is_mode_active:
		_at_table = false
		return
	var entering: bool = station_name == "table"
	if entering == _at_table:
		return
	_at_table = entering
	if _inspect_light != null:
		_inspect_light.visible = _at_table

	if _at_table:
		_rebuild_deck_visuals()
		if _active_card != null and is_instance_valid(_active_card):
			_lift_waiting_card()
		elif not GameState.unopened_scratch_cards.is_empty():
			_draw_next_card(false)
		_sync_table_state()
	else:
		_auto_scratch_enabled = false
		_auto_settle_countdown = -1.0
		if _active_card != null and is_instance_valid(_active_card):
			if _card_ready_to_settle:
				_settle_active_card(true)
			else:
				_park_active_card()
		_sync_table_state()


func _on_scratch_cards_dispensed(_cards: Array) -> void:
	_rebuild_deck_visuals()
	if is_mode_active and _at_table and _active_card == null and not GameState.unopened_scratch_cards.is_empty():
		_draw_next_card(false)
	if is_mode_active:
		_sync_table_state()


func _on_upgrade_state_changed(item_id: String, _value: int) -> void:
	if item_id == Catalog.ID_SPEED_CUTTER:
		_sync_speed_cutter_state()
	elif item_id == Catalog.ID_DOUBLE_STAMP:
		_sync_stamp()
		if is_mode_active:
			_sync_table_state()


func _on_scratch_card_finished_stamp(card: ScratchCardData) -> void:
	if card == null or card.payout_multiplier != 2 or card.total_payout <= 0:
		return
	if _stamp_prop == null or _stamp_press == null:
		return
	if _stamp_tween != null and _stamp_tween.is_valid():
		_stamp_tween.kill()
	_stamp_prop.visible = true
	_sync_stamp_text()
	_stamp_press.scale = Vector3.ONE
	if DisplayServer.get_name() == "headless":
		_stamp_prop.visible = GameState.double_stamp_charges > 0
		return
	_stamp_tween = _stamp_press.create_tween()
	_stamp_tween.tween_property(_stamp_press, "scale:y", 0.82, 0.064)
	_stamp_tween.tween_property(_stamp_press, "scale:y", 1.0, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_stamp_tween.tween_callback(func() -> void:
		if is_instance_valid(_stamp_prop):
			_stamp_prop.visible = GameState.double_stamp_charges > 0
	)


func _draw_next_card(fast: bool) -> void:
	if _active_card != null or GameState.unopened_scratch_cards.is_empty():
		_sync_table_state()
		return
	if DisplayServer.get_name() == "headless":
		draw_next_card_immediate()
		return

	var data: ScratchCardData = GameState.pop_next_scratch_card()
	if data == null:
		_sync_table_state()
		return
	var theme: ScratchThemes.ScratchThemeData = _get_theme(data.theme_id)
	var card: ScratchCard3D = Card3DScript.new()
	card.name = "ActiveScratchCard_%d" % data.card_uid
	add_child(card)
	card.setup(data, theme)
	card.set_interactive(false)
	card.zone_revealed.connect(_on_card_zone_revealed)
	card.all_zones_revealed.connect(_on_card_all_zones_revealed)

	_active_card = card
	_card_flying = true
	_card_ready_to_settle = false
	_big_win_pause = false
	_auto_settle_countdown = -1.0

	var rem_after: int = GameState.unopened_scratch_cards.size()
	var start_y: float = DECK_POS.y + float(mini(rem_after, MAX_DECK_VISUALS)) * Card3DScript.CARD_THICKNESS + HALF_CARD
	var start_pos: Vector3 = Vector3(DECK_POS.x, start_y, DECK_POS.z)
	var start_basis: Basis = Basis.from_euler(Vector3(-PI * 0.5, randf_range(-0.06, 0.06), 0.0))
	card.transform = Transform3D(start_basis, start_pos)

	_rebuild_deck_visuals()
	_sync_table_state()
	EventBus.sfx_requested.emit("ticket_deal", randf_range(0.94, 1.05))

	var duration: float = _scaled_time(CHAIN_DEAL_FLIGHT_TIME if fast else DEAL_FLIGHT_TIME)
	var start_q: Quaternion = start_basis.get_rotation_quaternion()
	var target_q: Quaternion = _closeup_transform.basis.get_rotation_quaternion()
	var target_pos: Vector3 = _closeup_transform.origin

	var fly: Tween = card.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	fly.tween_method(
		func(t: float) -> void:
			if not is_instance_valid(card):
				return
			var arc: float = sin(PI * t) * 0.055
			card.transform = Transform3D(Basis(start_q.slerp(target_q, t)), start_pos.lerp(target_pos, t) + Vector3.UP * arc),
		0.0,
		1.0,
		duration
	)
	fly.tween_callback(func() -> void:
		if not is_instance_valid(card) or card != _active_card:
			return
		card.transform = _closeup_transform
		_card_flying = false
		card.set_interactive(_at_table)
		_sync_table_state()
	)


func _lift_waiting_card() -> void:
	if _active_card == null:
		return
	if DisplayServer.get_name() == "headless":
		_active_card.transform = _closeup_transform
		_card_flying = false
		_active_card.set_interactive(_at_table)
		_sync_table_state()
		return
	_card_flying = true
	_active_card.set_interactive(false)
	var card: ScratchCard3D = _active_card
	var start_pos: Vector3 = card.position
	var start_q: Quaternion = card.transform.basis.get_rotation_quaternion()
	var target_q: Quaternion = _closeup_transform.basis.get_rotation_quaternion()
	var tw: Tween = card.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(
		func(t: float) -> void:
			if not is_instance_valid(card):
				return
			card.transform = Transform3D(Basis(start_q.slerp(target_q, t)), start_pos.lerp(_closeup_transform.origin, t)),
		0.0,
		1.0,
		_scaled_time(0.20)
	)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(card) or card != _active_card:
			return
		card.transform = _closeup_transform
		_card_flying = false
		card.set_interactive(_at_table)
		_sync_table_state()
	)


func _park_active_card() -> void:
	if _active_card == null:
		return
	var card: ScratchCard3D = _active_card
	_card_flying = false
	card.set_interactive(false)
	var target_q: Quaternion = Basis.from_euler(Vector3(-PI * 0.5, 0.0, 0.0)).get_rotation_quaternion()
	if DisplayServer.get_name() == "headless":
		card.transform = Transform3D(Basis(target_q), TABLE_WAIT_POS)
		return
	var start_pos: Vector3 = card.position
	var start_q: Quaternion = card.transform.basis.get_rotation_quaternion()
	var tw: Tween = card.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(
		func(t: float) -> void:
			if not is_instance_valid(card):
				return
			card.transform = Transform3D(Basis(start_q.slerp(target_q, t)), start_pos.lerp(TABLE_WAIT_POS, t)),
		0.0,
		1.0,
		0.18
	)


func _on_card_zone_revealed(zone_index: int, zone_payout: int, is_multiplier: bool, is_near_miss: bool) -> void:
	if _active_card == null or _active_card.card_data == null:
		return
	EventBus.scratch_zone_revealed.emit(_active_card.card_data, zone_index, zone_payout, is_multiplier, is_near_miss)
	_sync_table_state()


func _on_card_all_zones_revealed(data: ScratchCardData) -> void:
	if _active_card == null or _active_card.card_data != data:
		return
	_card_ready_to_settle = true
	var base_win: int = data.compute_base_payout()
	data.recalculate_total_payout()
	var is_big: bool = base_win >= 100 or data.is_big_win()
	if is_big:
		_big_win_pause = true
		_auto_settle_countdown = -1.0
		EventBus.toast_requested.emit("★ 高额刮刮乐大奖 $%d！按 Space 键继续" % base_win, "jackpot")
	else:
		_big_win_pause = false
		_auto_settle_countdown = _scaled_time(CHAIN_SETTLE_DELAY if _auto_scratch_enabled else AUTO_SETTLE_DELAY)
		if base_win > 0:
			EventBus.toast_requested.emit("%s 中奖 +$%d！" % [data.display_title, base_win], "win")
	_sync_table_state()


func _settle_active_card(fast: bool) -> void:
	if _active_card == null or _active_card.card_data == null:
		return
	var card: ScratchCard3D = _active_card
	var data: ScratchCardData = card.card_data
	if not data.is_fully_revealed():
		return

	_active_card = null
	_card_flying = false
	_card_ready_to_settle = false
	_big_win_pause = false
	_auto_settle_countdown = -1.0
	card.set_interactive(false)

	GameState.register_finished_scratch_card(data)

	var is_winner: bool = data.total_payout > 0
	if is_winner:
		_fly_winning_card_to_cashout(card, fast)
	else:
		_add_losing_card_to_waste_pile(card, data, fast)

	if _at_table and not GameState.unopened_scratch_cards.is_empty():
		_draw_next_card(fast)
	else:
		if GameState.unopened_scratch_cards.is_empty():
			_auto_scratch_enabled = false
		_sync_table_state()


func _fly_winning_card_to_cashout(card: ScratchCard3D, fast: bool) -> void:
	if DisplayServer.get_name() == "headless":
		card.queue_free()
		return
	var start_pos: Vector3 = card.position
	var start_q: Quaternion = card.transform.basis.get_rotation_quaternion()
	var exit_pos: Vector3 = start_pos + Vector3(0.48, 0.05, -0.06)
	var exit_q: Quaternion = Basis.from_euler(Vector3(-0.35, -0.45, -0.22)).get_rotation_quaternion()
	var dur: float = _scaled_time(0.14 if fast else 0.22)
	var tw: Tween = card.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_method(
		func(t: float) -> void:
			if not is_instance_valid(card):
				return
			card.transform = Transform3D(Basis(start_q.slerp(exit_q, t)), start_pos.lerp(exit_pos, t)),
		0.0,
		1.0,
		dur
	)
	tw.tween_callback(card.queue_free)


func _add_losing_card_to_waste_pile(card: ScratchCard3D, data: ScratchCardData, fast: bool) -> void:
	var pity_pts: int = data.get_pity_points()
	GameState.add_pity_trash_points(pity_pts)

	var stack_idx: int = mini(_waste_records.size(), MAX_WASTE_VISUALS)
	var dest_pos: Vector3 = WASTE_PILE_POS + Vector3(
		randf_range(-0.045, 0.045),
		HALF_CARD + float(stack_idx) * 0.0028,
		randf_range(-0.042, 0.042)
	)
	var dest_yaw: float = randf_range(-0.42, 0.42)

	var waste_proxy: MeshInstance3D = MeshInstance3D.new()
	waste_proxy.name = "WasteScratchCard_%d" % data.card_uid
	waste_proxy.mesh = _waste_mesh
	waste_proxy.material_override = _get_deck_material(data.theme_id)
	waste_proxy.position = dest_pos
	waste_proxy.rotation = Vector3(0.0, dest_yaw, 0.0)
	_waste_root.add_child(waste_proxy)

	_waste_records.append({
		"node": waste_proxy,
		"points": pity_pts,
		"price": data.price,
	})
	# 超出可视堆叠上限时隐藏最底层旧网格但保留记录点值
	if _waste_records.size() > MAX_WASTE_VISUALS:
		var oldest: Dictionary = _waste_records[0]
		var old_node: Node3D = oldest.get("node") as Node3D
		if old_node != null and is_instance_valid(old_node):
			old_node.visible = false

	if DisplayServer.get_name() == "headless":
		card.queue_free()
		return

	waste_proxy.visible = false
	var start_pos: Vector3 = card.position
	var start_q: Quaternion = card.transform.basis.get_rotation_quaternion()
	var dest_q: Quaternion = Basis.from_euler(Vector3(-PI * 0.5, dest_yaw, 0.0)).get_rotation_quaternion()
	var dur: float = _scaled_time(0.16 if fast else 0.24)
	var tw: Tween = card.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(
		func(t: float) -> void:
			if not is_instance_valid(card):
				return
			var lift: float = sin(PI * t) * 0.055
			card.transform = Transform3D(Basis(start_q.slerp(dest_q, t)), start_pos.lerp(dest_pos, t) + Vector3.UP * lift),
		0.0,
		1.0,
		dur
	)
	tw.tween_callback(func() -> void:
		if is_instance_valid(card):
			card.queue_free()
		if is_instance_valid(waste_proxy):
			waste_proxy.visible = true
	)


func _on_pity_rebate_requested(points_requested: int, target_local_pos: Vector3) -> void:
	if not is_mode_active or points_requested <= 0:
		return
	var consumed_pts: int = 0
	var pulled_nodes: Array[Node3D] = []

	# 从废卡堆顶部依次吸入废卡，覆盖所需回收点数
	while not _waste_records.is_empty() and consumed_pts < points_requested:
		var rec: Dictionary = _waste_records.pop_back()
		consumed_pts += int(rec.get("points", 1))
		var node: Node3D = rec.get("node") as Node3D
		if node != null and is_instance_valid(node):
			pulled_nodes.append(node)

	var actual_deducted: int = GameState.consume_pity_trash_points(points_requested)
	if actual_deducted <= 0:
		return

	if DisplayServer.get_name() == "headless" or target_local_pos.is_zero_approx():
		for n: Node3D in pulled_nodes:
			if is_instance_valid(n):
				n.queue_free()
		return

	var max_anim: int = mini(pulled_nodes.size(), 14)
	for i: int in range(pulled_nodes.size()):
		var n: Node3D = pulled_nodes[i]
		if not is_instance_valid(n):
			continue
		if i >= max_anim:
			n.queue_free()
			continue
		n.visible = true
		var start_p: Vector3 = n.position
		var delay: float = float(i) * 0.018
		var tw: Tween = n.create_tween()
		tw.tween_interval(delay)
		tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.tween_property(n, "position", target_local_pos, 0.34)
		tw.parallel().tween_property(n, "scale", Vector3.ONE * 0.25, 0.34)
		tw.parallel().tween_property(n, "rotation", n.rotation + Vector3(1.8, 3.2, 1.4), 0.34)
		tw.tween_callback(n.queue_free)


func _on_game_reset() -> void:
	if _active_card != null and is_instance_valid(_active_card):
		_active_card.queue_free()
	_active_card = null
	for rec: Dictionary in _waste_records:
		var n: Node3D = rec.get("node") as Node3D
		if n != null and is_instance_valid(n):
			n.queue_free()
	_waste_records.clear()
	_card_flying = false
	_card_ready_to_settle = false
	_big_win_pause = false
	_auto_settle_countdown = -1.0
	_auto_scratch_enabled = false
	_chain_cooldown = 0.0
	_sync_speed_cutter_state()
	_sync_stamp()
	_rebuild_deck_visuals()
	if is_mode_active:
		_sync_table_state()


func _time_scale() -> float:
	return SPEED_CUTTER_TIME_SCALE if _has_speed_cutter else 1.0


func _scaled_time(sec: float) -> float:
	return sec * _time_scale()


func _sync_speed_cutter_state() -> void:
	_has_speed_cutter = GameState.has_upgrade(Catalog.ID_SPEED_CUTTER)
	if _speed_cutter_prop != null:
		_speed_cutter_prop.visible = _has_speed_cutter


func _sync_stamp() -> void:
	if _stamp_prop == null:
		return
	var charges: int = GameState.double_stamp_charges
	_stamp_prop.visible = charges > 0
	_sync_stamp_text()


func _sync_stamp_text() -> void:
	if _stamp_counter == null:
		return
	var charges: int = GameState.double_stamp_charges
	_stamp_counter.text = "余 %d" % charges
	var w: float = _stamp_counter.font.get_string_size(_stamp_counter.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
	if w > 0.0:
		_stamp_counter.pixel_size = minf(24.0 / 64.0, 86.0 / w)


func _rebuild_deck_visuals() -> void:
	if _deck_root == null:
		return
	var count: int = GameState.unopened_scratch_cards.size()
	var visible_cards: int = mini(count, MAX_DECK_VISUALS)

	while _deck_cards.size() < visible_cards:
		var m: MeshInstance3D = MeshInstance3D.new()
		m.mesh = _deck_mesh
		_deck_root.add_child(m)
		_deck_cards.append(m)
	while _deck_cards.size() > visible_cards:
		var extra: MeshInstance3D = _deck_cards.pop_back()
		if is_instance_valid(extra):
			extra.queue_free()

	for i: int in range(visible_cards):
		var data_idx: int = visible_cards - 1 - i
		var data: ScratchCardData = GameState.unopened_scratch_cards[data_idx]
		var card_m: MeshInstance3D = _deck_cards[i]
		card_m.position = Vector3(sin(float(i) * 1.9) * 0.0025, float(i) * Card3DScript.CARD_THICKNESS + HALF_CARD, cos(float(i) * 1.5) * 0.0025)
		card_m.rotation = Vector3(0.0, sin(float(i) * 1.1) * 0.05, 0.0)
		card_m.material_override = _get_deck_material(data.theme_id)

	if _deck_label != null:
		_deck_label.visible = count > 0
		if count > 0:
			_deck_label.text = "待刮 %d 张" % count


func _sync_table_state() -> void:
	var has_active: bool = _active_card != null and _active_card.card_data != null
	GameState.set_has_active_scratch_card(has_active)
	if not is_mode_active:
		return
	var theme_id: String = ""
	var title: String = ""
	var price: int = 0
	var total_payout: int = 0
	var has_unrevealed: bool = false
	if has_active:
		var data: ScratchCardData = _active_card.card_data
		theme_id = data.theme_id
		title = data.display_title
		price = data.price
		total_payout = data.total_payout if data.total_payout > 0 else data.compute_base_payout()
		has_unrevealed = _active_card.has_unrevealed_zone()
	GameState.update_table_state({
		"mode": GameModeRegistry.MODE_SCRATCH_OFF,
		"has_active": has_active,
		"theme_id": theme_id,
		"title": title,
		"price": price,
		"total_payout": total_payout,
		"ticket_flying": _card_flying,
		"ready_to_settle": _card_ready_to_settle,
		"big_win_pause": _big_win_pause,
		"has_available_strip": has_unrevealed,
		"auto_tear": _auto_scratch_enabled,
		"unopened_count": GameState.unopened_scratch_cards.size(),
	})


func _init_resources() -> void:
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Arial"])
	_font.font_weight = 800

	for theme: ScratchThemes.ScratchThemeData in ScratchThemes.create_all():
		_themes_by_id[theme.theme_id] = theme
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.albedo_color = theme.primary_color.lerp(theme.accent_color, 0.22)
		mat.metallic = 0.45
		mat.roughness = 0.42
		_deck_mats[theme.theme_id] = mat

	_deck_mesh = BoxMesh.new()
	_deck_mesh.size = Vector3(Card3DScript.CARD_WIDTH, Card3DScript.CARD_THICKNESS, Card3DScript.CARD_HEIGHT)

	_waste_mesh = BoxMesh.new()
	_waste_mesh.size = Vector3(Card3DScript.CARD_WIDTH * 0.94, Card3DScript.CARD_THICKNESS, Card3DScript.CARD_HEIGHT * 0.94)


func _build_table_dressing() -> void:
	# 细微祖母绿金边桌面装饰条（贴合绿绒桌垫，绝不遮挡常驻胡桃木桌、台灯与右侧 PityBowl）
	var trim_mat: StandardMaterial3D = StandardMaterial3D.new()
	trim_mat.albedo_color = Color("#18e08e")
	trim_mat.emission_enabled = true
	trim_mat.emission = Color("#18e08e")
	trim_mat.emission_energy_multiplier = 0.72
	for side: int in [-1, 1]:
		var strip: MeshInstance3D = MeshInstance3D.new()
		var b: BoxMesh = BoxMesh.new()
		b.size = Vector3(0.86, 0.0018, 0.006)
		strip.mesh = b
		strip.material_override = trim_mat
		strip.position = Vector3(0.0, 0.0012, 0.025 + side * 0.295)
		add_child(strip)

	# 左侧待刮卡叠容器
	_deck_root = Node3D.new()
	_deck_root.name = "UnopenedScratchDeck"
	_deck_root.position = DECK_POS
	add_child(_deck_root)

	_deck_label = Label3D.new()
	_deck_label.name = "ScratchDeckCounter"
	_deck_label.font = _font
	_deck_label.font_size = 48
	_deck_label.pixel_size = 0.00046
	_deck_label.position = Vector3(0.0, 0.004, 0.112)
	_deck_label.rotation.x = -PI * 0.5
	_deck_label.modulate = Color("#ffd24c")
	_deck_label.outline_size = 10
	_deck_label.outline_modulate = Color("#0c1412")
	_deck_root.add_child(_deck_label)

	# 右侧刮刮乐专属废卡堆（与拉片票 TrashPile 物理隔离）
	_waste_root = Node3D.new()
	_waste_root.name = "ScratchWastePile"
	add_child(_waste_root)

	# 近景柔和暖金补光
	_inspect_light = OmniLight3D.new()
	_inspect_light.name = "ScratchInspectLight"
	_inspect_light.light_color = Color("#ffefd6")
	_inspect_light.light_energy = 0.34
	_inspect_light.omni_range = 1.6
	_inspect_light.shadow_enabled = false
	_inspect_light.position = _closeup_transform.origin + _closeup_transform.basis.z * 0.42 + _closeup_transform.basis.y * 0.24 - _closeup_transform.basis.x * 0.22
	_inspect_light.visible = false
	add_child(_inspect_light)

	# 2A 桌面道具视觉同步（镀金拆票刀 + 狂热双倍印章）
	var props: Props = Props.new()
	_speed_cutter_prop = Node3D.new()
	_speed_cutter_prop.name = "ScratchSpeedCutterProp"
	_speed_cutter_prop.position = CUTTER_BASE_POS
	_speed_cutter_prop.rotation.y = CUTTER_BASE_ROT_Y
	add_child(_speed_cutter_prop)
	props.build_cutter(_speed_cutter_prop, false)

	_stamp_prop = Node3D.new()
	_stamp_prop.name = "ScratchDoubleStampProp"
	_stamp_prop.position = Vector3(0.372, 0.0, -0.218)
	add_child(_stamp_prop)
	var stamp: Node3D = props.build_stamp(_stamp_prop, true)
	_stamp_press = stamp.get_node("Press") as Node3D
	_stamp_counter = stamp.get_node("InkCase/ChargePlate/Charges") as Label3D


func _compute_closeup_transform() -> void:
	var marker_local: Transform3D = Transform3D(
		Basis(
			Vector3(1.0, 0.0, 0.0),
			Vector3(0.0, 0.497571, -0.867423),
			Vector3(0.0, 0.867423, 0.497571)
		),
		Vector3(0.0, 0.86, 0.51)
	)
	var cursor: Node = get_parent()
	while cursor != null:
		var marker: Node3D = cursor.get_node_or_null("TableMarker") as Node3D
		if marker != null:
			marker_local = global_transform.affine_inverse() * marker.global_transform
			break
		cursor = cursor.get_parent()
	var origin: Vector3 = (
		marker_local.origin
		- marker_local.basis.z * CLOSEUP_DISTANCE
		+ marker_local.basis.y * CLOSEUP_VERTICAL_OFFSET
	)
	_closeup_transform = Transform3D(marker_local.basis.orthonormalized(), origin)


func _get_theme(theme_id: String) -> ScratchThemes.ScratchThemeData:
	if _themes_by_id.has(theme_id):
		return _themes_by_id[theme_id] as ScratchThemes.ScratchThemeData
	return ScratchThemes.create_emerald_luck()


func _get_deck_material(theme_id: String) -> StandardMaterial3D:
	if _deck_mats.has(theme_id):
		return _deck_mats[theme_id] as StandardMaterial3D
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color("#136b4a")
	return mat
