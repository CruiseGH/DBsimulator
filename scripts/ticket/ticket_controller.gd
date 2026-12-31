extends Node3D
class_name TicketController

const KarrotsPrint = preload("res://scripts/ticket/karrots_print.gd")
const BrewPubJoePrint = preload("res://scripts/ticket/brew_pub_joe_print.gd")
const OneNationPrint = preload("res://scripts/ticket/one_nation_print.gd")
const Catalog = preload("res://scripts/core/shop_catalog.gd")
const Props = preload("res://scripts/scene/shop_prop_builder.gd")
const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const TICKET_SCENE: PackedScene = preload("res://scenes/ticket_3d.tscn")

const SPEED_CUTTER_TIME_SCALE: float = 0.62
const STAMP_FX_DURATION: float = 0.62
const CUTTER_BASE_POS: Vector3 = Vector3(-0.37, 0.0, -0.20)
const CUTTER_BASE_ROT_Y: float = 0.36
const TAPE_BASE_POS: Vector3 = Vector3(-0.42, 0.0, 0.25)
const TAPE_BASE_ROT_Y: float = 0.24

const CLOSEUP_DISTANCE: float = 0.375
const AUTO_SETTLE_DELAY: float = 0.35
const CHAIN_SETTLE_DELAY: float = 0.15
const UPGRADE_SHOWCASE_DELAY: float = 0.45
const UPGRADE_SHOWCASE_DELAY_CHAIN: float = 0.28
const BIG_WIN_SHOWCASE_DELAY: float = 0.75
const BIG_WIN_SHOWCASE_DELAY_CHAIN: float = 0.48
const CHAIN_RIP_INTERVAL: float = 0.075
const DEAL_FLIGHT_TIME: float = 0.24
const CHAIN_DEAL_FLIGHT_TIME: float = 0.14
const DISCARD_FLIGHT_TIME: float = 0.22
const MAX_DECK_VISUALS: int = 24
const MAX_RESTING_TICKETS: int = 10

const HALF_CARD: float = Ticket3D.TICKET_THICKNESS * 0.5
const DECK_POS: Vector3 = Vector3(-0.31, 0.0, 0.08)
const WIN_PILE_POS: Vector3 = Vector3(0.30, 0.0, -0.07)
const TRASH_PILE_POS: Vector3 = Vector3(0.32, 0.0, 0.15)
const TABLE_WAIT_POS: Vector3 = Vector3(0.0, HALF_CARD, 0.04)

var _themes_by_id: Dictionary = {}
var _deck_materials: Dictionary = {}
var _deck_mesh: BoxMesh
var _brew_deck_mesh: BoxMesh

var _at_table: bool = false
var _module_active: bool = true
var _active_ticket: Ticket3D
var _ticket_flying: bool = false
var _ticket_ready_to_settle: bool = false
var _big_win_pause: bool = false
var _auto_settle_countdown: float = -1.0
var _chain_rip_cooldown: float = 0.0
var _chain_locked_until_space_release: bool = false
var _auto_tear_enabled: bool = false

var _closeup_transform: Transform3D = Transform3D.IDENTITY
var _contact_plane: PlaneMesh
var _win_contact: MeshInstance3D
var _trash_contact: MeshInstance3D
var _deck_contact: MeshInstance3D
var _deck_root: Node3D
var _deck_cards: Array[MeshInstance3D] = []
var _deck_label: Label3D
var _deck_print: MeshInstance3D
var _deck_print_mats: Dictionary = {}
var _resting_tickets: Array[Ticket3D] = []
var _inspect_light: OmniLight3D
var _prop_fx_time: float = 0.0
var _speed_cutter_prop: Node3D
var _cutter_prop_root: Node3D
var _cutter_glint_mat: StandardMaterial3D
var _cutter_tear_flash_time: float = 0.0
var _cutter_crit_flash_time: float = 0.0
var _tape_prop: Node3D
var _tape_prop_root: Node3D
var _tape_crit: bool = false
var _tape_fx_time: float = 0.0
var _tape_slapped_for_active: bool = false
var _stamp_prop: Node3D
var _stamp_prop_root: Node3D
var _stamp_fx_time: float = 0.0
var _stamp_counter: Label3D
var _has_speed_cutter: bool = false


func _ready() -> void:
	_init_themes()
	_build_table_props()

	EventBus.station_changed.connect(_on_station_changed)
	EventBus.tickets_dispensed.connect(_on_tickets_dispensed)
	EventBus.winning_tickets_cashed.connect(_on_winning_tickets_cashed)
	EventBus.quick_tear_requested.connect(_on_quick_tear_requested)
	EventBus.flip_ticket_requested.connect(_on_flip_ticket_requested)
	EventBus.auto_tear_toggle_requested.connect(_on_auto_tear_toggle_requested)
	EventBus.upgrade_state_changed.connect(_on_upgrade_state_changed)
	EventBus.ticket_finished.connect(_on_stamp_settled)
	EventBus.game_reset.connect(_on_game_reset)

	_sync_speed_cutter_state()
	_sync_tape_prop()
	_sync_stamp()
	_rebuild_deck_visuals()
	_sync_table_state()


func can_switch_away() -> bool:
	return not _ticket_flying


func set_module_active(active: bool) -> void:
	if _module_active == active:
		return
	_module_active = active
	if not active:
		_reset_tool_motion()
		_auto_tear_enabled = false
		_auto_settle_countdown = -1.0
		_chain_locked_until_space_release = false
		_at_table = false
		if _inspect_light != null:
			_inspect_light.visible = false
		if _active_ticket != null and is_instance_valid(_active_ticket):
			_active_ticket.set_interactive(false)
			if not _ticket_ready_to_settle:
				_active_ticket.set_flatness(1.0)
				_active_ticket.transform = Transform3D(
					Basis.from_euler(Vector3(-PI * 0.5, 0.0, 0.0)),
					TABLE_WAIT_POS
				)
		set_process(false)
		set_process_unhandled_input(false)
	else:
		set_process(true)
		set_process_unhandled_input(true)
		_at_table = GameState.current_station == "table"
		if _inspect_light != null:
			_inspect_light.visible = _at_table
		_rebuild_deck_visuals()
		if _at_table:
			_compute_closeup_transform()
			if _active_ticket != null and is_instance_valid(_active_ticket):
				_lift_waiting_ticket()
			elif not GameState.unopened_tickets.is_empty():
				_draw_next_ticket(false)
		_sync_table_state()


func _process(delta: float) -> void:
	if not _module_active:
		return

	_update_table_props_fx(delta)

	if not _at_table:
		return

	if _auto_settle_countdown > 0.0:
		_auto_settle_countdown -= delta
		if _auto_settle_countdown <= 0.0:
			_auto_settle_countdown = -1.0
			if _active_ticket != null and _ticket_ready_to_settle:
				var fast_settle: bool = _auto_tear_enabled or (_is_chain_rip_held() and not _chain_locked_until_space_release)
				_settle_active_ticket(fast_settle)

	if _is_chain_active():
		_chain_rip_cooldown -= delta
		if _chain_rip_cooldown <= 0.0:
			if _active_ticket != null and not _ticket_flying:
				if _active_ticket.has_available_strip():
					_active_ticket.quick_tear_next()
					_chain_rip_cooldown = _scaled_time(CHAIN_RIP_INTERVAL)
				elif _ticket_ready_to_settle and _auto_settle_countdown <= 0.0:
					_settle_active_ticket(true)
					_chain_rip_cooldown = _scaled_time(0.08)
			elif _active_ticket == null:
				if not GameState.unopened_tickets.is_empty():
					_draw_next_ticket(true)
					_chain_rip_cooldown = _scaled_time(CHAIN_DEAL_FLIGHT_TIME)
				elif _auto_tear_enabled:
					_auto_tear_enabled = false
					_sync_table_state()


func _unhandled_input(event: InputEvent) -> void:
	if not _module_active or not _at_table:
		return

	var key: InputEventKey = event as InputEventKey
	if key != null and key.keycode == KEY_SPACE:
		if not key.pressed:
			_chain_locked_until_space_release = false
			return
		if not key.echo:
			if _big_win_pause:
				_chain_locked_until_space_release = false
			_trigger_quick_action()
		get_viewport().set_input_as_handled()
		return

	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse == null or not mouse.pressed:
		return

	if mouse.button_index == MOUSE_BUTTON_RIGHT:
		if _active_ticket != null and not _ticket_flying:
			_active_ticket.toggle_flip()
			get_viewport().set_input_as_handled()
	elif mouse.button_index == MOUSE_BUTTON_LEFT and mouse.double_click:
		_trigger_quick_action()
		get_viewport().set_input_as_handled()


func _trigger_quick_action() -> void:
	if not _at_table:
		return
	if _active_ticket == null:
		if not GameState.unopened_tickets.is_empty():
			_draw_next_ticket(_is_chain_active())
		return
	if _ticket_flying:
		return
	if _active_ticket.has_available_strip():
		_active_ticket.quick_tear_next()
		return
	if _ticket_ready_to_settle:
		_settle_active_ticket(_is_chain_active())


func _is_chain_rip_held() -> bool:
	return _at_table and Input.is_key_pressed(KEY_SHIFT) and Input.is_key_pressed(KEY_SPACE)


func _is_chain_active() -> bool:
	if not _at_table or _big_win_pause:
		return false
	if _auto_tear_enabled:
		return true
	return _is_chain_rip_held() and not _chain_locked_until_space_release


func _on_quick_tear_requested() -> void:
	if not _module_active:
		return
	_trigger_quick_action()


func _on_flip_ticket_requested() -> void:
	if not _module_active or not _at_table or _active_ticket == null or _ticket_flying:
		return
	_active_ticket.toggle_flip()


func _on_auto_tear_toggle_requested() -> void:
	if not _module_active or not _at_table:
		return
	if _auto_tear_enabled:
		_auto_tear_enabled = false
		_sync_table_state()
		return
	if _active_ticket == null and GameState.unopened_tickets.is_empty():
		EventBus.toast_requested.emit("桌面上没有可撕的彩票", "normal")
		return
	_auto_tear_enabled = true
	_chain_rip_cooldown = 0.0
	if _big_win_pause and _active_ticket != null and _ticket_ready_to_settle:
		_settle_active_ticket(true)
		return
	_sync_table_state()


func _on_game_reset() -> void:
	if _active_ticket != null and is_instance_valid(_active_ticket):
		_active_ticket.queue_free()
	_active_ticket = null
	for t: Ticket3D in _resting_tickets:
		if is_instance_valid(t):
			t.queue_free()
	_resting_tickets.clear()
	_win_contact.visible = false
	_trash_contact.visible = false
	_ticket_flying = false
	_ticket_ready_to_settle = false
	_tape_slapped_for_active = false
	_big_win_pause = false
	_auto_settle_countdown = -1.0
	_chain_rip_cooldown = 0.0
	_chain_locked_until_space_release = false
	_auto_tear_enabled = false
	_reset_tool_motion()
	_rebuild_deck_visuals()
	_sync_table_state()


func _update_table_props_fx(delta: float) -> void:
	_prop_fx_time += delta
	_cutter_tear_flash_time = maxf(0.0, _cutter_tear_flash_time - delta)
	_cutter_crit_flash_time = maxf(0.0, _cutter_crit_flash_time - delta)
	_tape_fx_time = maxf(0.0, _tape_fx_time - delta)
	_stamp_fx_time = maxf(0.0, _stamp_fx_time - delta)
	if _speed_cutter_prop.visible:
		Props.sample_motion(_cutter_prop_root, Props.live_phase(_cutter_crit_flash_time, 0.50), _prop_fx_time)
		if _cutter_crit_flash_time <= 0 and _cutter_tear_flash_time > 0:
			Props.set_blade_glint(_cutter_glint_mat, 1 - _cutter_tear_flash_time / 0.24, 0.7)
	if _tape_prop.visible:
		Props.sample_motion(_tape_prop_root, Props.live_phase(_tape_fx_time, 0.60), _prop_fx_time, _tape_crit)
		if _tape_fx_time <= 0 and GameState.near_miss_tape_charges <= 0:
			_tape_prop.hide()
	if _stamp_prop.visible:
		Props.sample_motion(_stamp_prop_root, Props.live_phase(_stamp_fx_time, STAMP_FX_DURATION), _prop_fx_time)
		if _stamp_fx_time <= 0 and GameState.double_stamp_charges <= 0:
			_stamp_prop.hide()


func _reset_tool_motion() -> void:
	_cutter_tear_flash_time = 0
	_cutter_crit_flash_time = 0
	_stamp_fx_time = 0
	_tape_fx_time = 0
	_tape_crit = false
	Props.sample_motion(_stamp_prop_root, 0)
	Props.sample_motion(_tape_prop_root, 0)
	Props.sample_motion(_cutter_prop_root, 0)
	_sync_speed_cutter_state()
	_sync_tape_prop()
	_sync_stamp()


func _scaled_time(base_seconds: float) -> float:
	return base_seconds * (SPEED_CUTTER_TIME_SCALE if _has_speed_cutter else 1.0)


func _on_upgrade_state_changed(item_id: String, _value: int) -> void:
	if item_id == Catalog.ID_SPEED_CUTTER:
		_sync_speed_cutter_state()
	elif item_id == Catalog.ID_NEAR_MISS_TAPE:
		_sync_tape_prop()
		_sync_table_state()
	elif item_id == Catalog.ID_DOUBLE_STAMP:
		_sync_stamp()
		_sync_table_state()


func _sync_tape_prop() -> void:
	if _tape_prop == null:
		return
	var charges: int = GameState.near_miss_tape_charges
	if charges > 0:
		_tape_prop.visible = true
	elif _tape_fx_time <= 0 or DisplayServer.get_name() == "headless":
		_tape_prop.visible = false
		_tape_prop.scale = Vector3.ONE


func _sync_speed_cutter_state() -> void:
	_has_speed_cutter = GameState.has_upgrade(Catalog.ID_SPEED_CUTTER)
	if _speed_cutter_prop != null:
		_speed_cutter_prop.visible = _has_speed_cutter


func _on_station_changed(station_name: String) -> void:
	if not _module_active:
		_at_table = false
		return
	var entering_table: bool = station_name == "table"
	if entering_table == _at_table:
		return
	_at_table = entering_table
	_inspect_light.visible = _at_table
	_chain_locked_until_space_release = false

	if _at_table:
		_compute_closeup_transform()
		_rebuild_deck_visuals()
		if _active_ticket != null:
			_lift_waiting_ticket()
		elif not GameState.unopened_tickets.is_empty():
			_draw_next_ticket(false)
		_sync_table_state()
	else:
		_auto_tear_enabled = false
		_auto_settle_countdown = -1.0
		if _active_ticket != null:
			if _ticket_ready_to_settle:
				_settle_active_ticket(true)
			else:
				_park_active_ticket()
		_sync_table_state()


func _on_tickets_dispensed(_tickets: Array) -> void:
	_rebuild_deck_visuals()
	if _at_table and _active_ticket == null and not GameState.unopened_tickets.is_empty():
		_draw_next_ticket(false)
	_sync_table_state()


func _on_winning_tickets_cashed(_total_amount: int, _ticket_count: int) -> void:
	var kept: Array[Ticket3D] = []
	for t: Ticket3D in _resting_tickets:
		if not is_instance_valid(t):
			continue
		if t.ticket_data != null and t.ticket_data.total_payout > 0:
			t.queue_free()
		else:
			kept.append(t)
	_resting_tickets = kept
	_win_contact.visible = false


func _draw_next_ticket(fast: bool) -> void:
	if _active_ticket != null or GameState.unopened_tickets.is_empty():
		_sync_table_state()
		return
	var data: TicketData = GameState.pop_next_ticket()
	if data == null:
		_sync_table_state()
		return
	var theme: TicketThemeData = _get_theme(data.theme_id)
	var ticket: Ticket3D = TICKET_SCENE.instantiate() as Ticket3D
	ticket.name = "ActiveTicket_%d" % data.ticket_uid
	add_child(ticket)
	ticket.setup(data, theme)
	ticket.set_flatness(1.0)
	ticket.set_interactive(false)
	ticket.window_opened.connect(_on_ticket_window_opened)
	ticket.all_windows_opened.connect(_on_ticket_all_opened)

	_active_ticket = ticket
	_ticket_flying = true
	_ticket_ready_to_settle = false
	_tape_slapped_for_active = false
	_big_win_pause = false
	_auto_settle_countdown = -1.0

	var remaining_after: int = GameState.unopened_tickets.size()
	var start_y: float = DECK_POS.y + float(mini(remaining_after, MAX_DECK_VISUALS)) * Ticket3D.TICKET_THICKNESS + HALF_CARD
	var start_pos: Vector3 = Vector3(DECK_POS.x, start_y, DECK_POS.z)
	var start_basis: Basis = Basis.from_euler(Vector3(-PI * 0.5, randf_range(-0.08, 0.08), 0.0))
	ticket.transform = Transform3D(start_basis, start_pos)

	_rebuild_deck_visuals()
	_sync_table_state()

	EventBus.sfx_requested.emit("ticket_deal", randf_range(0.95, 1.07))

	var duration: float = _scaled_time(CHAIN_DEAL_FLIGHT_TIME if fast else DEAL_FLIGHT_TIME)
	var start_quat: Quaternion = start_basis.get_rotation_quaternion()
	var target_quat: Quaternion = _closeup_transform.basis.get_rotation_quaternion()
	var target_pos: Vector3 = _closeup_transform.origin

	var fly: Tween = ticket.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	fly.tween_method(
		func(t: float) -> void:
			if not is_instance_valid(ticket):
				return
			ticket.set_flatness(1.0 - t)
			var arc: float = sin(PI * t) * 0.055
			var pos: Vector3 = start_pos.lerp(target_pos, t) + Vector3.UP * arc
			var q: Quaternion = start_quat.slerp(target_quat, t)
			ticket.transform = Transform3D(Basis(q), pos),
		0.0,
		1.0,
		duration
	)
	fly.tween_callback(func() -> void:
		if not is_instance_valid(ticket) or ticket != _active_ticket:
			return
		ticket.transform = _closeup_transform
		_ticket_flying = false
		ticket.set_interactive(_at_table)
		_sync_table_state()
	)


func _lift_waiting_ticket() -> void:
	if _active_ticket == null:
		return
	_ticket_flying = true
	_active_ticket.set_interactive(false)
	var ticket: Ticket3D = _active_ticket
	var start_pos: Vector3 = ticket.position
	var start_quat: Quaternion = ticket.transform.basis.get_rotation_quaternion()
	var target_quat: Quaternion = _closeup_transform.basis.get_rotation_quaternion()
	var target_pos: Vector3 = _closeup_transform.origin
	var lift: Tween = ticket.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	lift.tween_method(
		func(t: float) -> void:
			if not is_instance_valid(ticket):
				return
			ticket.set_flatness(1.0 - t)
			ticket.transform = Transform3D(Basis(start_quat.slerp(target_quat, t)), start_pos.lerp(target_pos, t)),
		0.0,
		1.0,
		0.20
	)
	lift.tween_callback(func() -> void:
		if not is_instance_valid(ticket) or ticket != _active_ticket:
			return
		ticket.transform = _closeup_transform
		_ticket_flying = false
		ticket.set_interactive(_at_table)
		_sync_table_state()
	)


func _park_active_ticket() -> void:
	if _active_ticket == null:
		return
	var ticket: Ticket3D = _active_ticket
	_ticket_flying = false
	ticket.set_interactive(false)
	var start_pos: Vector3 = ticket.position
	var start_quat: Quaternion = ticket.transform.basis.get_rotation_quaternion()
	var target_quat: Quaternion = Basis.from_euler(Vector3(-PI * 0.5, 0.0, 0.0)).get_rotation_quaternion()
	var park: Tween = ticket.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	park.tween_method(
		func(t: float) -> void:
			if not is_instance_valid(ticket):
				return
			ticket.set_flatness(t)
			ticket.transform = Transform3D(Basis(start_quat.slerp(target_quat, t)), start_pos.lerp(TABLE_WAIT_POS, t)),
		0.0,
		1.0,
		0.20
	)


func _on_ticket_window_opened(window_index: int, window_payout: int, is_near_miss: bool) -> void:
	if _active_ticket == null or _active_ticket.ticket_data == null:
		return
	if _has_speed_cutter and _speed_cutter_prop != null and _speed_cutter_prop.visible:
		_cutter_tear_flash_time = 0.24
	var data: TicketData = _active_ticket.ticket_data
	EventBus.ticket_window_opened.emit(data, window_index, window_payout, is_near_miss)
	_sync_table_state()


func _on_ticket_all_opened(data: TicketData) -> void:
	if _active_ticket == null or _active_ticket.ticket_data != data:
		return
	_ticket_ready_to_settle = true
	var base_payout: int = data.get_base_payout()
	var big_threshold: int = maxi(1, data.price) * 10
	var base_was_big_win: bool = base_payout >= big_threshold
	var is_chain: bool = _is_chain_active()

	var tape_patched_now: bool = false
	if GameState.try_apply_near_miss_tape(data):
		tape_patched_now = true
		_tape_slapped_for_active = true
		var is_tape_crit_now: bool = data.near_miss_tape_payout >= Catalog.NEAR_MISS_TAPE_CRIT_PAYOUT
		_play_tape_patch_feedback(is_tape_crit_now)
		_active_ticket.apply_near_miss_tape_patch(_get_tape_dispenser_nose_world_pos(), is_tape_crit_now, is_chain)

	# 中奖票（含补丁胶带改判中奖）在特写阶段立即完成全部改件倍率结算，
	# 让金刀/保险单/双倍印章特效与最终金额在飞离桌面前完整呈现；
	# 最终 0 元废票延后到收票帧结算，避免 TrashPile 在手持票未离手前生成双份废票。
	if (base_payout > 0 or tape_patched_now) and not data.is_registered:
		GameState.register_finished_ticket(data)

	var total_win: int = data.total_payout if data.is_registered else data.recalculate_total_payout()
	var is_tape_crit: bool = data.is_near_miss_patched and data.near_miss_tape_payout >= Catalog.NEAR_MISS_TAPE_CRIT_PAYOUT
	var has_multiplier_boost: bool = data.is_precision_cut or data.cold_streak_stacks > 0 or data.payout_multiplier > 1
	var has_upgrade_boost: bool = tape_patched_now or has_multiplier_boost
	var is_big_win: bool = total_win >= big_threshold or is_tape_crit
	var crossed_into_big_win: bool = is_big_win and not base_was_big_win

	if has_upgrade_boost and total_win > 0:
		EventBus.sfx_requested.emit("multiplier_pop", randf_range(0.98, 1.08))
		_active_ticket.play_win_pulse(is_big_win)
		var win_fx: WinFxController = _find_scene_node("WinFxController") as WinFxController
		if win_fx != null:
			win_fx.trigger_ticket_upgrade_fx(data, total_win, is_big_win, crossed_into_big_win)

	if is_big_win:
		_big_win_pause = true
		_chain_locked_until_space_release = true
		_auto_settle_countdown = BIG_WIN_SHOWCASE_DELAY_CHAIN if is_chain else BIG_WIN_SHOWCASE_DELAY
		EventBus.toast_requested.emit("大奖命中！赢得 $%d！" % total_win, "jackpot")
	elif has_upgrade_boost and total_win > 0:
		_big_win_pause = false
		_auto_settle_countdown = UPGRADE_SHOWCASE_DELAY_CHAIN if is_chain else UPGRADE_SHOWCASE_DELAY
	else:
		_big_win_pause = false
		_auto_settle_countdown = _scaled_time(CHAIN_SETTLE_DELAY if is_chain else AUTO_SETTLE_DELAY)
		if total_win > 0:
			EventBus.toast_requested.emit("中奖 +$%d！" % total_win, "win")
	_sync_table_state()


func _settle_active_ticket(fast: bool) -> void:
	if _active_ticket == null or _active_ticket.ticket_data == null:
		return
	var ticket: Ticket3D = _active_ticket
	var data: TicketData = ticket.ticket_data
	if not data.is_fully_opened():
		return

	_active_ticket = null
	_ticket_flying = false
	_ticket_ready_to_settle = false
	_big_win_pause = false
	_auto_settle_countdown = -1.0

	ticket.set_interactive(false)
	# 中奖票已在特写展示阶段结算；废票（或兜底未结算票）在此统一结算，避免重复结算。
	if not data.is_registered:
		GameState.register_finished_ticket(data)
	_tape_slapped_for_active = false

	var is_winner: bool = data.total_payout > 0
	var has_trash_pile: bool = get_parent() != null and get_parent().get_node_or_null("TrashPile") != null
	var has_cashout_tray: bool = _find_scene_node("CashoutTrayRoot/CashoutTray") != null

	if not is_winner and has_trash_pile:
		# TrashPile 已在 EventBus.ticket_finished 回调中接管持票位置并生成物理废票，直接释放原手持票避免桌面上出现双份废票。
		ticket.queue_free()
		_trash_contact.visible = false
	elif is_winner and has_cashout_tray:
		# CashoutTray 已接管中奖票叠放，手持中奖票向右侧兑奖台飞出后释放。
		ticket.prepare_for_pile()
		var start_pos: Vector3 = ticket.position
		var start_quat: Quaternion = ticket.transform.basis.get_rotation_quaternion()
		var exit_pos: Vector3 = start_pos + Vector3(0.46, 0.04, -0.06)
		var exit_quat: Quaternion = Basis.from_euler(Vector3(-0.35, -0.45, -0.25)).get_rotation_quaternion()
		var duration: float = _scaled_time(0.14 if fast else 0.20)
		var fly_out: Tween = ticket.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		fly_out.tween_method(
			func(t: float) -> void:
				if not is_instance_valid(ticket):
					return
				ticket.set_flatness(t)
				ticket.transform = Transform3D(
					Basis(start_quat.slerp(exit_quat, t)),
					start_pos.lerp(exit_pos, t)
				),
			0.0,
			1.0,
			duration
		)
		fly_out.tween_callback(ticket.queue_free)
		_win_contact.visible = false
	else:
		var dest_base: Vector3 = WIN_PILE_POS if is_winner else TRASH_PILE_POS
		ticket.prepare_for_pile()
		# The bottom of each visible pile always sits on the felt at y = 0.
		while _resting_tickets.size() >= MAX_RESTING_TICKETS:
			var oldest: Ticket3D = _resting_tickets.pop_front()
			oldest.queue_free()
		var wins: int = 0
		var losses: int = 0
		for card: Ticket3D in _resting_tickets:
			var won: bool = card.ticket_data.total_payout > 0
			card.position.y = _layer_center(wins if won else losses)
			if won:
				wins += 1
			else:
				losses += 1
		var jitter: Vector3 = Vector3(randf_range(-0.008, 0.008), _layer_center(wins if is_winner else losses), randf_range(-0.008, 0.008))
		var target_pos: Vector3 = dest_base + jitter
		var target_yaw: float = randf_range(-0.08, 0.08) if is_winner else randf_range(-0.24, 0.24)
		var target_quat: Quaternion = Basis.from_euler(Vector3(-PI * 0.5, target_yaw, 0.0)).get_rotation_quaternion()

		var start_pos: Vector3 = ticket.position
		var start_quat: Quaternion = ticket.transform.basis.get_rotation_quaternion()
		var duration: float = _scaled_time(0.16 if fast else DISCARD_FLIGHT_TIME)

		var toss: Tween = ticket.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		toss.tween_method(
			func(t: float) -> void:
				if not is_instance_valid(ticket):
					return
				ticket.set_flatness(t)
				var lift: float = sin(PI * t) * 0.045
				ticket.transform = Transform3D(
					Basis(start_quat.slerp(target_quat, t)),
					start_pos.lerp(target_pos, t) + Vector3.UP * lift
				),
			0.0,
			1.0,
			duration
		)

		_resting_tickets.append(ticket)
		_win_contact.visible = wins > 0
		_trash_contact.visible = losses > 0
		toss.tween_callback(func() -> void:
			if is_instance_valid(ticket) and _resting_tickets.has(ticket):
				var contact: MeshInstance3D = _win_contact if is_winner else _trash_contact
				contact.visible = true
		)
	if _at_table and not GameState.unopened_tickets.is_empty():
		_draw_next_ticket(fast)
	else:
		if GameState.unopened_tickets.is_empty():
			_auto_tear_enabled = false
		_sync_table_state()


func _layer_center(index: int) -> float:
	return HALF_CARD + float(index) * Ticket3D.TICKET_THICKNESS


func _compute_closeup_transform() -> void:
	# 主场景会在子节点就绪后移动桌子和相机标记，进入撕票台时再对齐镜头。
	# Default TableMarker transform relative to TearTableRoot if scene hierarchy differs.
	var marker_local: Transform3D = Transform3D(
		Basis(
			Vector3(1.0, 0.0, 0.0),
			Vector3(0.0, 0.497571, -0.867423),
			Vector3(0.0, 0.867423, 0.497571)
		),
		Vector3(0.0, 0.86, 0.51)
	)
	var marker: Node3D = _find_scene_node("TableMarker") as Node3D
	if marker != null:
		marker_local = global_transform.affine_inverse() * marker.global_transform
	var view_basis: Basis = marker_local.basis.orthonormalized()
	var origin: Vector3 = marker_local.origin - view_basis.z * CLOSEUP_DISTANCE
	_closeup_transform = Transform3D(view_basis, origin)
	_inspect_light.position = _closeup_transform * Vector3(-0.24, 0.26, 0.42)


func _find_scene_node(relative_path: String) -> Node:
	var cursor: Node = get_parent()
	while cursor != null:
		var found: Node = cursor.get_node_or_null(relative_path)
		if found != null:
			return found
		cursor = cursor.get_parent()
	return null


func _pile_contact(pos: Vector3) -> MeshInstance3D:
	var contact: MeshInstance3D = MeshInstance3D.new()
	contact.name = "PileContact"
	contact.mesh = _contact_plane
	contact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contact.position = pos + Vector3.UP * 0.00006
	contact.visible = false
	add_child(contact)
	return contact


func _build_table_props() -> void:
	# Soft contact at the footprint even when a distant light's shadow bias
	# is greater than the thickness of a single ticket.
	var img: Image = Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y: int in range(64):
		for x: int in range(64):
			var edge: Vector2 = (Vector2(x, y) - Vector2(31.5, 31.5)).abs() - Vector2(20, 22)
			var opacity: float = 1.0 - smoothstep(0.0, 10.0, edge.max(Vector2.ZERO).length())
			img.set_pixel(x, y, Color(0.025, 0.018, 0.04, opacity * 0.58))
	_contact_plane = PlaneMesh.new()
	_contact_plane.size = Vector2(Ticket3D.TICKET_WIDTH + 0.036, Ticket3D.TICKET_HEIGHT + 0.04)
	var contact_mat: StandardMaterial3D = StandardMaterial3D.new()
	contact_mat.albedo_texture = ImageTexture.create_from_image(img)
	contact_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	contact_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_contact_plane.material = contact_mat
	_win_contact = _pile_contact(WIN_PILE_POS)
	_trash_contact = _pile_contact(TRASH_PILE_POS)
	_deck_contact = _pile_contact(DECK_POS)

	_deck_root = Node3D.new()
	_deck_root.name = "UnopenedDeck"
	_deck_root.position = DECK_POS
	add_child(_deck_root)

	_deck_mesh = BoxMesh.new()
	_deck_mesh.size = Vector3(Ticket3D.TICKET_WIDTH, Ticket3D.TICKET_THICKNESS, Ticket3D.TICKET_HEIGHT)

	_brew_deck_mesh = BoxMesh.new()
	_brew_deck_mesh.size = Vector3(Ticket3D.BREW_TICKET_WIDTH, Ticket3D.TICKET_THICKNESS, Ticket3D.BREW_TICKET_HEIGHT)

	var label_font: SystemFont = SystemFont.new()
	label_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Arial"])
	label_font.font_weight = 800
	_deck_label = Label3D.new()
	_deck_label.name = "DeckCounter"
	_deck_label.font = label_font
	_deck_label.font_size = 48
	_deck_label.position = Vector3(-0.300, 0.021, -0.392) # 桌沿待撕计数器玻璃面
	_deck_label.rotation.x = -PI * 0.5
	_deck_label.modulate = Color("#63ffa2")
	_deck_label.outline_size = 3
	_deck_label.outline_modulate = Color("#16111e")
	add_child(_deck_label)

	# Soft warm inspection fill light placed far enough to illuminate without overexposing paper.
	_inspect_light = OmniLight3D.new()
	_inspect_light.name = "InspectFillLight"
	_inspect_light.light_color = Color("#ffebd2")
	_inspect_light.light_energy = 0.28
	_inspect_light.omni_range = 1.6
	_inspect_light.shadow_enabled = false
	_inspect_light.visible = false
	add_child(_inspect_light)

	var props: Props = Props.new()
	_build_speed_cutter_prop(props)
	_build_tape_prop(props)
	_build_stamp_prop(props)


func _build_speed_cutter_prop(props: Props) -> void:
	_speed_cutter_prop = Node3D.new()
	_speed_cutter_prop.name = "SpeedCutterProp"
	_speed_cutter_prop.position = CUTTER_BASE_POS
	_speed_cutter_prop.rotation.y = CUTTER_BASE_ROT_Y
	add_child(_speed_cutter_prop)
	props.build_cutter(_speed_cutter_prop, false)
	_prop_contact(_speed_cutter_prop, Vector2(0.256, 0.086))
	_cutter_prop_root = _speed_cutter_prop.get_node_or_null("LetterOpener") as Node3D
	if _cutter_prop_root != null:
		_cutter_glint_mat = _cutter_prop_root.get_meta("edge_glint_mat", null) as StandardMaterial3D


func _build_tape_prop(props: Props) -> void:
	_tape_prop = Node3D.new()
	_tape_prop.name = "NearMissTapeProp"
	_tape_prop.position = TAPE_BASE_POS
	_tape_prop.rotation.y = TAPE_BASE_ROT_Y
	add_child(_tape_prop)
	_tape_prop_root = props.build_tape_dispenser(_tape_prop, false)
	_prop_contact(_tape_prop, Vector2(0.118, 0.052))


func _build_stamp_prop(props: Props) -> void:
	_stamp_prop = Node3D.new()
	_stamp_prop.name = "DoubleStampProp"
	# Clear the close-up ticket in screen space and the jittered winning pile on the felt.
	_stamp_prop.position = Vector3(0.372, 0, -0.218)
	add_child(_stamp_prop)
	_stamp_prop_root = props.build_stamp(_stamp_prop, true)
	_stamp_counter = _stamp_prop_root.get_node("InkCase/ChargePlate/Charges") as Label3D
	_prop_contact(_stamp_prop, Vector2(0.205, 0.096))


func _prop_contact(parent: Node3D, footprint: Vector2) -> void:
	var shadow: MeshInstance3D = MeshInstance3D.new()
	shadow.mesh = _contact_plane
	shadow.scale = Vector3(footprint.x / _contact_plane.size.x, 1, footprint.y / _contact_plane.size.y)
	shadow.position.y = 0.00006
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(shadow)


func _sync_stamp() -> void:
	var charges: int = GameState.double_stamp_charges
	if charges > 0:
		_stamp_prop.visible = true
	elif _stamp_fx_time <= 0 or DisplayServer.get_name() == "headless":
		_stamp_prop.visible = false
	_stamp_counter.text = "余 %d" % charges
	_stamp_counter.pixel_size = minf(24.0 / 64.0, 86.0 / _stamp_counter.font.get_string_size(
		_stamp_counter.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x)


func _play_speed_cutter_crit_feedback() -> void:
	if _speed_cutter_prop == null or not _speed_cutter_prop.visible:
		return
	_cutter_crit_flash_time = 0.50


func _get_tape_dispenser_nose_world_pos() -> Vector3:
	if _tape_prop_root != null and _tape_prop_root.is_inside_tree():
		return _tape_prop_root.to_global(Vector3(84.0, 65.0, 0.0))
	if _tape_prop != null and _tape_prop.is_inside_tree():
		return _tape_prop.to_global(Vector3(0.048, 0.038, 0.0))
	return to_global(TAPE_BASE_POS + Vector3(0.04, 0.04, 0.0))


func _play_tape_patch_feedback(is_crit: bool = false) -> void:
	if _tape_prop == null:
		return
	_tape_crit = is_crit
	_tape_fx_time = 0.60
	if DisplayServer.get_name() != "headless":
		_tape_prop.show()


func _on_stamp_settled(ticket: TicketData) -> void:
	if not _module_active or ticket == null:
		return
	if ticket.is_near_miss_patched and not _tape_slapped_for_active:
		_play_tape_patch_feedback(ticket.near_miss_tape_payout >= Catalog.NEAR_MISS_TAPE_CRIT_PAYOUT)
	if ticket.is_precision_cut:
		_play_speed_cutter_crit_feedback()
	if ticket.payout_multiplier != 2 or ticket.total_payout <= 0:
		return
	_stamp_fx_time = STAMP_FX_DURATION
	_sync_stamp()
	if DisplayServer.get_name() != "headless":
		_stamp_prop.show()


func _ensure_deck_print_material(theme_id: String) -> StandardMaterial3D:
	if _deck_print_mats.has(theme_id):
		return _deck_print_mats[theme_id] as StandardMaterial3D
	# Bake only the outside of an unopened ticket. This plate has no prize data.
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_deck_print_mats[theme_id] = mat
	if DisplayServer.get_name() == "headless":
		return mat

	var is_slim: bool = theme_id == "brew_pub_joe" or theme_id == "one_nation_one_flag"
	var viewport: SubViewport = SubViewport.new()
	viewport.size = (
		BrewPubJoePrint.BASE_SIZE * Ticket3D.KARROTS_BAKE_SCALE
		if is_slim
		else Ticket3D.FACE_TEX_SIZE * Ticket3D.KARROTS_BAKE_SCALE
	)
	viewport.disable_3d = true
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var plate: Control
	if theme_id == "brew_pub_joe":
		plate = BrewPubJoePrint.new(BrewPubJoePrint.Plate.DECK, null, null)
	elif theme_id == "one_nation_one_flag":
		plate = OneNationPrint.new(OneNationPrint.Plate.DECK, null, null)
	else:
		plate = KarrotsPrint.new(KarrotsPrint.Plate.DECK, null, null)
	plate.size = Vector2(viewport.size)
	viewport.add_child(plate)
	add_child(viewport)
	mat.albedo_texture = viewport.get_texture()
	_finalize_deck_print_bake(viewport, mat)
	return mat


func _finalize_deck_print_bake(viewport: SubViewport, mat: StandardMaterial3D) -> void:
	await RenderingServer.frame_post_draw
	if not is_instance_valid(self) or not is_instance_valid(viewport):
		return
	await RenderingServer.frame_post_draw
	if not is_instance_valid(self) or not is_instance_valid(viewport):
		return
	var tex: ViewportTexture = viewport.get_texture()
	if tex != null:
		var img: Image = tex.get_image()
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			mat.albedo_texture = ImageTexture.create_from_image(img)
	viewport.queue_free()


func _ensure_deck_print_mesh() -> void:
	if _deck_print != null:
		return
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(Ticket3D.TICKET_WIDTH, Ticket3D.TICKET_HEIGHT)
	_deck_print = MeshInstance3D.new()
	_deck_print.mesh = plane
	_deck_print.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_deck_root.add_child(_deck_print)


func _rebuild_deck_visuals() -> void:
	var count: int = GameState.unopened_tickets.size()
	var visible_cards: int = mini(count, MAX_DECK_VISUALS)
	_deck_contact.visible = visible_cards > 0

	while _deck_cards.size() < visible_cards:
		var card: MeshInstance3D = MeshInstance3D.new()
		card.mesh = _deck_mesh
		_deck_root.add_child(card)
		_deck_cards.append(card)
	while _deck_cards.size() > visible_cards:
		var extra: MeshInstance3D = _deck_cards.pop_back()
		if is_instance_valid(extra):
			extra.queue_free()

	for i: int in range(visible_cards):
		# Top of stack corresponds to index 0 of unopened_tickets (next popped).
		var ticket_idx: int = visible_cards - 1 - i
		var data: TicketData = GameState.unopened_tickets[ticket_idx]
		var card: MeshInstance3D = _deck_cards[i]
		var jitter_x: float = sin(float(i) * 2.1) * 0.0025
		var jitter_z: float = cos(float(i) * 1.7) * 0.0025
		var is_slim_card: bool = data.theme_id == "brew_pub_joe" or data.theme_id == "one_nation_one_flag"
		card.mesh = _brew_deck_mesh if is_slim_card else _deck_mesh
		card.position = Vector3(jitter_x, float(i) * Ticket3D.TICKET_THICKNESS + HALF_CARD, jitter_z)
		card.rotation = Vector3(0.0, sin(float(i) * 1.3) * 0.06, 0.0)
		card.material_override = _get_deck_material(data.theme_id)

	var top_theme: String = GameState.unopened_tickets[0].theme_id if count > 0 else ""
	var show_print: bool = top_theme == "karrots" or top_theme == "brew_pub_joe" or top_theme == "one_nation_one_flag"
	if show_print:
		_ensure_deck_print_mesh()
		var plane: PlaneMesh = _deck_print.mesh as PlaneMesh
		if plane != null:
			plane.size = Ticket3D.get_ticket_dimensions(top_theme)
		_deck_print.material_override = _ensure_deck_print_material(top_theme)
	if _deck_print != null:
		_deck_print.visible = show_print
		if show_print:
			_deck_print.transform = _deck_cards.back().transform
			_deck_print.position.y += HALF_CARD + 0.00008

	_deck_label.text = "待撕  %03d" % count
	var width: float = _deck_label.font.get_string_size(_deck_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 48).x
	_deck_label.pixel_size = minf(0.00077, 0.174 / width)


func _sync_table_state() -> void:
	var has_active: bool = _active_ticket != null and _active_ticket.ticket_data != null
	GameState.set_has_active_ticket(has_active)
	var theme_id: String = ""
	var title: String = ""
	var price: int = 0
	var total_payout: int = 0
	var has_available_strip: bool = false
	if has_active:
		var data: TicketData = _active_ticket.ticket_data
		var theme: TicketThemeData = _active_ticket.theme_data
		theme_id = data.theme_id
		title = theme.display_name if theme != null else data.theme_id
		price = data.price
		total_payout = data.total_payout
		has_available_strip = _active_ticket.has_available_strip()
	GameState.update_table_state({
		"has_active": has_active,
		"theme_id": theme_id,
		"title": title,
		"price": price,
		"total_payout": total_payout,
		"ticket_flying": _ticket_flying,
		"ready_to_settle": _ticket_ready_to_settle,
		"big_win_pause": _big_win_pause,
		"has_available_strip": has_available_strip,
		"auto_tear": _auto_tear_enabled,
		"unopened_count": GameState.unopened_tickets.size(),
	})


func _init_themes() -> void:
	for theme: TicketThemeData in DefaultThemes.create_all():
		_themes_by_id[theme.theme_id] = theme
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var is_stock_back: bool = theme.theme_id == "karrots" or theme.theme_id == "brew_pub_joe" or theme.theme_id == "one_nation_one_flag"
		mat.albedo_color = Color("#eeeae0") if is_stock_back else theme.primary_color.lerp(Color("#d8ccb2"), 0.22).darkened(0.08)
		mat.roughness = 0.90
		_deck_materials[theme.theme_id] = mat


func _get_theme(theme_id: String) -> TicketThemeData:
	if _themes_by_id.has(theme_id):
		return _themes_by_id[theme_id] as TicketThemeData
	var fallback: TicketThemeData = DefaultThemes.create_karrots()
	_themes_by_id[theme_id] = fallback
	return fallback


func _get_deck_material(theme_id: String) -> StandardMaterial3D:
	if _deck_materials.has(theme_id):
		return _deck_materials[theme_id] as StandardMaterial3D
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color("#efe5ce")
	mat.roughness = 0.85
	_deck_materials[theme_id] = mat
	return mat
