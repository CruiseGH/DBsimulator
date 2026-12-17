extends Node3D
class_name TicketController

const KarrotsPrint = preload("res://scripts/ticket/karrots_print.gd")
const PaperSound = preload("res://scripts/ticket/paper_sound.gd")
const TICKET_SCENE: PackedScene = preload("res://scenes/ticket_3d.tscn")

const CLOSEUP_DISTANCE: float = 0.204
const CLOSEUP_VERTICAL_OFFSET: float = 0.010
const AUTO_SETTLE_DELAY: float = 0.35
const CHAIN_SETTLE_DELAY: float = 0.15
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

var _at_table: bool = false
var _active_ticket: Ticket3D
var _ticket_flying: bool = false
var _ticket_ready_to_settle: bool = false
var _big_win_pause: bool = false
var _auto_settle_countdown: float = -1.0
var _chain_rip_cooldown: float = 0.0
var _chain_locked_until_space_release: bool = false

var _closeup_transform: Transform3D = Transform3D.IDENTITY
var _contact_plane: PlaneMesh
var _win_contact: MeshInstance3D
var _trash_contact: MeshInstance3D
var _deck_contact: MeshInstance3D
var _deck_root: Node3D
var _deck_cards: Array[MeshInstance3D] = []
var _deck_label: Label3D
var _deck_print: MeshInstance3D
var _deck_print_mat: StandardMaterial3D
var _resting_tickets: Array[Ticket3D] = []
var _inspect_light: OmniLight3D
var _sound_players: Dictionary = {}
var _rips: Array[AudioStreamPlayer] = []
var _fibers: Array[AudioStreamPlayer] = []
var _rip_index: int = 0
var _fiber_index: int = 0

# Compact table HUD
var _hud_layer: CanvasLayer
var _status_label: Label
var _hint_label: Label
var _quick_tear_btn: Button
var _flip_btn: Button


func _ready() -> void:
	_init_themes()
	_compute_closeup_transform()
	_build_table_props()
	_build_hud()
	_build_sounds()

	EventBus.station_changed.connect(_on_station_changed)
	EventBus.tickets_dispensed.connect(_on_tickets_dispensed)
	EventBus.winning_tickets_cashed.connect(_on_winning_tickets_cashed)
	EventBus.sfx_requested.connect(_on_sfx_requested)

	_rebuild_deck_visuals()
	_refresh_hud()


func _process(delta: float) -> void:
	if not _at_table:
		return

	if _auto_settle_countdown > 0.0:
		_auto_settle_countdown -= delta
		if _auto_settle_countdown <= 0.0:
			_auto_settle_countdown = -1.0
			if _active_ticket != null and _ticket_ready_to_settle and not _big_win_pause:
				_settle_active_ticket(_is_chain_rip_held())

	if _is_chain_rip_held() and not _big_win_pause and not _chain_locked_until_space_release:
		_chain_rip_cooldown -= delta
		if _chain_rip_cooldown <= 0.0:
			if _active_ticket != null and not _ticket_flying:
				if _active_ticket.has_available_strip():
					_active_ticket.quick_tear_next()
					_chain_rip_cooldown = CHAIN_RIP_INTERVAL
				elif _ticket_ready_to_settle:
					_settle_active_ticket(true)
					_chain_rip_cooldown = 0.08
			elif _active_ticket == null and not GameState.unopened_tickets.is_empty():
				_draw_next_ticket(true)
				_chain_rip_cooldown = CHAIN_DEAL_FLIGHT_TIME


func _unhandled_input(event: InputEvent) -> void:
	if not _at_table:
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
			_draw_next_ticket(_is_chain_rip_held())
		return
	if _ticket_flying:
		return
	if _active_ticket.has_available_strip():
		_active_ticket.quick_tear_next()
		return
	if _ticket_ready_to_settle:
		_settle_active_ticket(_is_chain_rip_held())


func _is_chain_rip_held() -> bool:
	return _at_table and Input.is_key_pressed(KEY_SHIFT) and Input.is_key_pressed(KEY_SPACE)


func _on_station_changed(station_name: String) -> void:
	var entering_table: bool = station_name == "table"
	if entering_table == _at_table:
		return
	_at_table = entering_table
	_hud_layer.visible = _at_table
	_inspect_light.visible = _at_table
	_chain_locked_until_space_release = false

	if _at_table:
		_rebuild_deck_visuals()
		if _active_ticket != null:
			_lift_waiting_ticket()
		elif not GameState.unopened_tickets.is_empty():
			_draw_next_ticket(false)
		_refresh_hud()
	else:
		_auto_settle_countdown = -1.0
		if _active_ticket != null:
			if _ticket_ready_to_settle:
				_settle_active_ticket(true)
			else:
				_park_active_ticket()


func _on_tickets_dispensed(_tickets: Array) -> void:
	_rebuild_deck_visuals()
	if _at_table and _active_ticket == null and not GameState.unopened_tickets.is_empty():
		_draw_next_ticket(false)
	_refresh_hud()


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
		_refresh_hud()
		return
	var data: TicketData = GameState.pop_next_ticket()
	if data == null:
		_refresh_hud()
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
	_big_win_pause = false
	_auto_settle_countdown = -1.0

	var remaining_after: int = GameState.unopened_tickets.size()
	var start_y: float = DECK_POS.y + float(mini(remaining_after, MAX_DECK_VISUALS)) * Ticket3D.TICKET_THICKNESS + HALF_CARD
	var start_pos: Vector3 = Vector3(DECK_POS.x, start_y, DECK_POS.z)
	var start_basis: Basis = Basis.from_euler(Vector3(-PI * 0.5, randf_range(-0.08, 0.08), 0.0))
	ticket.transform = Transform3D(start_basis, start_pos)

	_rebuild_deck_visuals()
	_refresh_hud()

	EventBus.sfx_requested.emit("ticket_deal", randf_range(0.95, 1.07))

	var duration: float = CHAIN_DEAL_FLIGHT_TIME if fast else DEAL_FLIGHT_TIME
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
		_refresh_hud()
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
		_refresh_hud()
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
	var data: TicketData = _active_ticket.ticket_data
	EventBus.ticket_window_opened.emit(data, window_index, window_payout, is_near_miss)
	if window_payout > 0:
		var is_big: bool = window_payout >= data.price * 10
		EventBus.sfx_requested.emit("win_big" if is_big else "win_small", randf_range(0.98, 1.04))
		_add_camera_trauma(0.45 if is_big else 0.18)
	_refresh_hud()


func _on_ticket_all_opened(data: TicketData) -> void:
	if _active_ticket == null or _active_ticket.ticket_data != data:
		return
	_ticket_ready_to_settle = true
	var total_win: int = data.recalculate_total_payout()
	var is_big_win: bool = total_win >= data.price * 10
	if is_big_win:
		_big_win_pause = true
		_auto_settle_countdown = -1.0
		_chain_locked_until_space_release = true
		EventBus.toast_requested.emit("大奖命中！赢得 $%d！按 Space 键继续" % total_win, "jackpot")
	else:
		_big_win_pause = false
		_auto_settle_countdown = CHAIN_SETTLE_DELAY if _is_chain_rip_held() else AUTO_SETTLE_DELAY
		if total_win > 0:
			EventBus.toast_requested.emit("中奖 +$%d！" % total_win, "win")
	_refresh_hud()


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
	# GameState.register_finished_ticket also emits EventBus.ticket_finished.
	GameState.register_finished_ticket(data)

	var is_winner: bool = data.total_payout > 0
	var has_trash_pile: bool = get_parent() != null and get_parent().get_node_or_null("TrashPile") != null
	var has_cashout_tray: bool = (
		get_parent() != null
		and get_parent().get_parent() != null
		and get_parent().get_parent().get_node_or_null("CashoutTrayRoot/CashoutTray") != null
	)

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
		var duration: float = 0.14 if fast else 0.20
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
		var duration: float = 0.16 if fast else DISCARD_FLIGHT_TIME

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
		_refresh_hud()


func _layer_center(index: int) -> float:
	return HALF_CARD + float(index) * Ticket3D.TICKET_THICKNESS


func _compute_closeup_transform() -> void:
	# Default TableMarker transform relative to TearTableRoot if scene hierarchy differs.
	var marker_local: Transform3D = Transform3D(
		Basis(
			Vector3(1.0, 0.0, 0.0),
			Vector3(0.0, 0.497571, -0.867423),
			Vector3(0.0, 0.867423, 0.497571)
		),
		Vector3(0.0, 0.86, 0.51)
	)
	var parent_node: Node = get_parent()
	if parent_node != null and parent_node.get_parent() != null:
		var marker: Node3D = parent_node.get_parent().get_node_or_null("TableMarker") as Node3D
		if marker != null:
			marker_local = global_transform.affine_inverse() * marker.global_transform
	var origin: Vector3 = marker_local.origin - marker_local.basis.z * CLOSEUP_DISTANCE + marker_local.basis.y * CLOSEUP_VERTICAL_OFFSET
	_closeup_transform = Transform3D(marker_local.basis.orthonormalized(), origin)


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

	var label_font: SystemFont = SystemFont.new()
	label_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Arial"])
	label_font.font_weight = 800
	_deck_label = Label3D.new()
	_deck_label.name = "DeckCounter"
	_deck_label.font = label_font
	_deck_label.font_size = 48
	_deck_label.pixel_size = 0.00045
	_deck_label.position = Vector3(0.0, 0.003, 0.095)
	_deck_label.rotation.x = -PI * 0.5
	_deck_label.modulate = Color("#ffe599")
	_deck_label.outline_size = 10
	_deck_label.outline_modulate = Color("#16111e")
	_deck_root.add_child(_deck_label)

	# Soft warm inspection fill light placed far enough to illuminate without overexposing paper.
	_inspect_light = OmniLight3D.new()
	_inspect_light.name = "InspectFillLight"
	_inspect_light.light_color = Color("#ffebd2")
	_inspect_light.light_energy = 0.28
	_inspect_light.omni_range = 1.6
	_inspect_light.shadow_enabled = false
	_inspect_light.position = _closeup_transform.origin + _closeup_transform.basis.z * 0.42 + _closeup_transform.basis.y * 0.26 - _closeup_transform.basis.x * 0.24
	_inspect_light.visible = false
	add_child(_inspect_light)


func _make_deck_print() -> void:
	# Bake only the outside of an unopened ticket. This plate has no prize data.
	_deck_print_mat = StandardMaterial3D.new()
	_deck_print_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_deck_print_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(Ticket3D.TICKET_WIDTH, Ticket3D.TICKET_HEIGHT)
	plane.material = _deck_print_mat
	_deck_print = MeshInstance3D.new()
	_deck_print.mesh = plane
	_deck_print.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_deck_root.add_child(_deck_print)

	var viewport: SubViewport = SubViewport.new()
	viewport.size = Ticket3D.FACE_TEX_SIZE * Ticket3D.KARROTS_BAKE_SCALE
	viewport.disable_3d = true
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var plate: Control = KarrotsPrint.new(KarrotsPrint.Plate.DECK, null, null)
	plate.size = Vector2(viewport.size)
	viewport.add_child(plate)
	add_child(viewport)
	_deck_print_mat.albedo_texture = viewport.get_texture()
	await RenderingServer.frame_post_draw
	if is_instance_valid(viewport):
		var img: Image = viewport.get_texture().get_image()
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			_deck_print_mat.albedo_texture = ImageTexture.create_from_image(img)
		viewport.queue_free()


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
		card.position = Vector3(jitter_x, float(i) * Ticket3D.TICKET_THICKNESS + HALF_CARD, jitter_z)
		card.rotation = Vector3(0.0, sin(float(i) * 1.3) * 0.06, 0.0)
		card.material_override = _get_deck_material(data.theme_id)

	var show_print: bool = count > 0 and GameState.unopened_tickets[0].theme_id == "karrots"
	if show_print and _deck_print == null:
		_make_deck_print()
	if _deck_print != null:
		_deck_print.visible = show_print
		if show_print:
			_deck_print.transform = _deck_cards.back().transform
			_deck_print.position.y += HALF_CARD + 0.00008

	_deck_label.text = "待撕 %d 张" % count if count > 0 else "已撕空"


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "TableControlsHUD"
	_hud_layer.layer = 5
	_hud_layer.visible = false
	add_child(_hud_layer)

	var root: MarginContainer = MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override("margin_left", 24)
	root.add_theme_constant_override("margin_right", 24)
	root.add_theme_constant_override("margin_bottom", 20)
	root.add_theme_constant_override("margin_top", 20)
	_hud_layer.add_child(root)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_END
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 8)
	root.add_child(vbox)

	var bar: HBoxContainer = HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_constant_override("separation", 12)
	vbox.add_child(bar)

	_status_label = Label.new()
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_label.add_theme_font_size_override("font_size", 18)
	_status_label.add_theme_color_override("font_color", Color("#ffe599"))
	_status_label.add_theme_color_override("font_outline_color", Color("#120d1a"))
	_status_label.add_theme_constant_override("outline_size", 5)
	bar.add_child(_status_label)

	_quick_tear_btn = Button.new()
	_quick_tear_btn.text = "快撕 (Space)"
	_quick_tear_btn.focus_mode = Control.FOCUS_NONE
	_quick_tear_btn.custom_minimum_size = Vector2(156.0, 40.0)
	_quick_tear_btn.pressed.connect(_trigger_quick_action)
	bar.add_child(_quick_tear_btn)

	_flip_btn = Button.new()
	_flip_btn.text = "翻面 (右键)"
	_flip_btn.focus_mode = Control.FOCUS_NONE
	_flip_btn.custom_minimum_size = Vector2(124.0, 40.0)
	_flip_btn.pressed.connect(func() -> void:
		if _active_ticket != null and not _ticket_flying:
			_active_ticket.toggle_flip()
	)
	bar.add_child(_flip_btn)

	_hint_label = Label.new()
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.text = "拖拽拉片慢撕  ·  Space / 双击快撕  ·  按住 Shift+Space 高速连撕  ·  右键翻看赔率表"
	_hint_label.add_theme_font_size_override("font_size", 14)
	_hint_label.add_theme_color_override("font_color", Color("#d8d0e5"))
	_hint_label.add_theme_color_override("font_outline_color", Color("#120d1a"))
	_hint_label.add_theme_constant_override("outline_size", 4)
	vbox.add_child(_hint_label)


func _refresh_hud() -> void:
	if _status_label == null:
		return
	var remaining: int = GameState.unopened_tickets.size()
	if _active_ticket == null:
		_hint_label.text = ""
		_status_label.text = "待撕 %d 张  ·  按 2 去售票机购票 / 按 3 兑奖" % remaining
		_quick_tear_btn.text = "快撕 (Space)"
		_quick_tear_btn.disabled = remaining == 0
		_flip_btn.disabled = true
		return

	var data: TicketData = _active_ticket.ticket_data
	var theme: TicketThemeData = _active_ticket.theme_data
	var grip: String = "按住右侧向左撕" if data.theme_id == "karrots" else "按住左侧向右撕"
	_hint_label.text = grip + "  ·  Space / 双击快撕  ·  按住 Shift+Space 高速连撕  ·  右键翻看赔率表"
	var title: String = theme.display_name if theme != null else data.theme_id
	if _big_win_pause:
		_status_label.text = "★ 大奖 $%d！  ·  待撕 %d 张" % [data.total_payout, remaining]
		_quick_tear_btn.text = "继续下一张 (Space)"
	elif _ticket_ready_to_settle:
		var win_txt: String = "中奖 $%d" % data.total_payout if data.total_payout > 0 else "未中奖"
		_status_label.text = "%s (%s)  ·  待撕 %d 张" % [title, win_txt, remaining]
		_quick_tear_btn.text = "下一张 (Space)"
	else:
		_status_label.text = "%s ($%d)  ·  牌叠余 %d 张" % [title, data.price, remaining]
		_quick_tear_btn.text = "快撕 (Space)"
	_quick_tear_btn.disabled = _ticket_flying
	_flip_btn.disabled = _ticket_flying


func _init_themes() -> void:
	for theme: TicketThemeData in DefaultThemes.create_all():
		_themes_by_id[theme.theme_id] = theme
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color("#eeeae0") if theme.theme_id == "karrots" else theme.primary_color.lerp(Color("#d8ccb2"), 0.22).darkened(0.08)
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


func _add_camera_trauma(amount: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam is StationCamera:
		(cam as StationCamera).add_trauma(amount)


func _build_sounds() -> void:
	for i: int in range(PaperSound.VARIANT_COUNT):
		_rips.append(_player(PaperSound.make_clip(i, false)))
		_fibers.append(_player(PaperSound.make_clip(i, true)))
	for kind: StringName in [&"ticket_flip", &"ticket_deal", &"win_small", &"win_big"]:
		_sound_players[kind] = _make_sound(kind)


func _on_sfx_requested(id: String, pitch: float) -> void:
	var key: StringName = StringName(id)
	var player: AudioStreamPlayer
	if key == &"paper_rip":
		player = _rips[_rip_index]
		_rip_index = (_rip_index + 1) % _rips.size()
	elif key == &"paper_fiber":
		player = _fibers[_fiber_index]
		_fiber_index = (_fiber_index + 1) % _fibers.size()
	elif _sound_players.has(key):
		player = _sound_players[key] as AudioStreamPlayer
	else:
		return
	player.pitch_scale = pitch
	player.play()


func _make_sound(kind: StringName) -> AudioStreamPlayer:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var length: float = 0.15
	match kind:
		&"ticket_flip":
			length = 0.11
		&"ticket_deal":
			length = 0.095
		&"win_small":
			length = 0.24
		&"win_big":
			length = 0.56
	var sample_count: int = roundi(float(wav.mix_rate) * length)
	var data: PackedByteArray = PackedByteArray()
	data.resize(sample_count * 2)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2026 + kind.hash()
	var prev_n1: float = 0.0
	var prev_n2: float = 0.0

	for i: int in range(sample_count):
		var t: float = float(i) / float(wav.mix_rate)
		var u: float = t / length
		var n: float = rng.randf_range(-1.0, 1.0)
		var hp: float = n - 0.85 * prev_n1
		var bp: float = (n - prev_n2) * 0.5
		var sample: float = 0.0
		match kind:
			&"ticket_flip":
				var env: float = sin(PI * u)
				sample = env * (0.34 * bp + 0.14 * sin(TAU * (310.0 + 180.0 * u) * t))
			&"ticket_deal":
				var env: float = exp(-16.0 * t) * sin(PI * u)
				sample = env * (0.42 * hp + 0.15 * sin(TAU * 420.0 * t))
			&"win_small":
				var f1: float = 880.0 if t < 0.09 else 1318.5
				var dt: float = t if t < 0.09 else (t - 0.09)
				sample = exp(-11.0 * dt) * (0.36 * sin(TAU * f1 * t) + 0.14 * sin(TAU * f1 * 2.0 * t))
			&"win_big":
				var notes: Array[float] = [523.25, 659.25, 783.99, 1046.5, 1318.5]
				var idx: int = mini(int(t / 0.085), notes.size() - 1)
				var dt: float = maxf(0.0, t - float(idx) * 0.085)
				var freq: float = notes[idx]
				sample = exp(-6.5 * dt) * (0.38 * sin(TAU * freq * t) + 0.16 * sin(TAU * freq * 2.0 * t) + 0.08 * sin(TAU * freq * 3.0 * t))
		prev_n2 = prev_n1
		prev_n1 = n
		data.encode_s16(i * 2, clampi(roundi(24000.0 * sample), -32767, 32767))

	wav.data = data
	var player: AudioStreamPlayer = _player(wav)
	player.volume_db = -12.0 if kind == &"win_big" or kind == &"win_small" else -8.0
	return player


func _player(wav: AudioStreamWAV) -> AudioStreamPlayer:
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.stream = wav
	player.max_polyphony = 6
	add_child(player)
	return player
