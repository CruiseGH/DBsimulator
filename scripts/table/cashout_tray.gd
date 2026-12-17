extends Node3D
class_name CashoutTray

## 兑奖发光托盘与现金回收循环：
## 监听 EventBus.ticket_finished 将真实已撕开的中奖彩票（带高亮金边与翻折拉片）整齐叠放至发光托盘（每张 +0.0025m），
## 实时更新 WINNINGS: $X 显示，支持点击托盘 / 按 E / UI 按钮一键兑现并播放绿钞飞入视野动画。

const KarrotsPrint = preload("res://scripts/ticket/karrots_print.gd")

const STACK_STEP_Y: float = 0.0025
const STACK_BASE_POS: Vector3 = Vector3(0.0, 0.045, 0.14)
# 保持与 Ticket3D / KarrotsPrint 相同的 512:832 真实彩票比例
const TICKET_FACE_WIDTH: float = 0.106
const TICKET_FACE_HEIGHT: float = 0.172
const TICKET_CORE_THICKNESS: float = 0.0019
const TICKET_BORDER_SIZE: Vector3 = Vector3(0.114, 0.0015, 0.180)
const BILL_SIZE: Vector3 = Vector3(0.148, 0.0024, 0.068)
const WIN_BAKE_TEX_SIZE: Vector2i = Vector2i(384, 624)

const MINT_COLOR: Color = Color("#65ffbe")
const GOLD_COLOR: Color = Color("#ffd54f")
const GOLD_BRIGHT: Color = Color("#ffea82")
const BILL_GREEN: Color = Color("#39a955")
const BILL_DARK: Color = Color("#17562a")
const BILL_BAND: Color = Color("#f0c84b")

var _font: SystemFont
var _reg_font: SystemFont
var _themes_by_id: Dictionary = {}

var _gold_border_mat: StandardMaterial3D
var _jackpot_border_mat: StandardMaterial3D
var _paper_core_mat: StandardMaterial3D
var _karrots_flap_mat: StandardMaterial3D
var _strip_flap_mat: StandardMaterial3D
var _pad_mat: StandardMaterial3D
var _rim_mat: StandardMaterial3D
var _bill_mat: StandardMaterial3D
var _bill_ink_mat: StandardMaterial3D
var _bill_strap_mat: StandardMaterial3D

var _border_mesh: BoxMesh
var _core_mesh: BoxMesh
var _face_plane_mesh: PlaneMesh
var _karrots_flap_mesh: BoxMesh
var _strip_flap_mesh: BoxMesh
var _bill_mesh: BoxMesh
var _bill_frame_mesh: BoxMesh
var _bill_strap_mesh: BoxMesh

var _stack_root: Node3D
var _bills_root: Node3D
var _stacked_tickets: Array[Node3D] = []
var _active_bakers: Array[SubViewport] = []
var _winnings_label: Label3D
var _prompt_label: Label3D
var _tray_light: OmniLight3D
var _click_area: Area3D

var _pending_total: int = 0
var _at_cashout: bool = false
var _hovered: bool = false
var _pulse_time: float = 0.0
var _suppress_cashed_callback: bool = false

var _hud_layer: CanvasLayer
var _status_label: Label
var _cashout_btn: Button
var _sound_players: Dictionary = {}


func _ready() -> void:
	_init_resources()
	_build_tray_visuals()
	_build_click_area()
	_build_hud()
	_build_sounds()

	EventBus.ticket_finished.connect(_on_ticket_finished)
	EventBus.winning_tickets_cashed.connect(_on_winning_tickets_cashed)
	EventBus.money_changed.connect(_on_money_changed)
	EventBus.station_changed.connect(_on_station_changed)
	EventBus.sfx_requested.connect(_on_sfx_requested)

	_sync_from_existing_pending()
	_refresh_visuals()
	_refresh_hud()


func _exit_tree() -> void:
	_clear_active_bakers()
	if _hovered:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _process(delta: float) -> void:
	if _pending_total <= 0 and not _hovered:
		return
	_pulse_time += delta
	var wave: float = 0.5 + 0.5 * sin(_pulse_time * 4.2)
	var hover_boost: float = 0.45 if _hovered else 0.0
	if _pending_total > 0:
		_rim_mat.emission_energy_multiplier = 0.95 + wave * 0.55 + hover_boost
		_pad_mat.emission_energy_multiplier = 0.24 + wave * 0.18 + hover_boost * 0.35
		_tray_light.light_energy = 0.85 + wave * 0.35 + hover_boost * 0.4
	else:
		_rim_mat.emission_energy_multiplier = 0.55 + hover_boost
		_pad_mat.emission_energy_multiplier = 0.14 + hover_boost * 0.2
		_tray_light.light_energy = 0.42 + hover_boost * 0.2


func _unhandled_key_input(event: InputEvent) -> void:
	if not _at_cashout:
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.get_modifiers_mask() != 0:
		return
	if key.keycode == KEY_E:
		cash_out()
		get_viewport().set_input_as_handled()


func cash_out() -> int:
	var has_state_pending: bool = not GameState.pending_win_tickets.is_empty()
	var stacked_count: int = _stacked_tickets.size()
	if not has_state_pending and stacked_count == 0 and _pending_total <= 0:
		if _at_cashout:
			EventBus.toast_requested.emit("托盘为空，没有可兑奖的中奖票", "normal")
		return 0

	var prev_pending: int = _pending_total
	var origin_top_y: float = STACK_BASE_POS.y + float(maxi(stacked_count, 1)) * STACK_STEP_Y
	_clear_ticket_stack()

	_suppress_cashed_callback = true
	var cashed_amount: int = GameState.cash_out_all()
	_suppress_cashed_callback = false

	var display_amount: int = cashed_amount if cashed_amount > 0 else prev_pending
	_pending_total = _sum_game_state_pending()
	_refresh_visuals()
	_refresh_hud()

	EventBus.sfx_requested.emit("cash_register", 1.0)
	_play_bills_fly_animation(display_amount, maxi(stacked_count, 1), origin_top_y)

	if display_amount > 0:
		var style: String = "jackpot" if display_amount >= 50 else "win"
		EventBus.toast_requested.emit("兑现成功！+$%d 已收入钱包" % display_amount, style)
		_add_camera_trauma(0.28 if display_amount >= 50 else 0.14)

	return cashed_amount


func get_stacked_count() -> int:
	return _stacked_tickets.size()


func get_pending_total() -> int:
	return _pending_total


func get_winnings_text() -> String:
	return _winnings_label.text if _winnings_label != null else ""


func _on_station_changed(station_name: String) -> void:
	_at_cashout = station_name == "cashout"
	if not _at_cashout and _hovered:
		_on_area_mouse_exited()
	_refresh_hud()


func _on_money_changed(_new_amount: int, _delta: int) -> void:
	_refresh_hud()


func _on_ticket_finished(ticket: TicketData) -> void:
	if ticket == null or ticket.total_payout <= 0:
		return

	if GameState.pending_win_tickets.has(ticket):
		_pending_total = _sum_game_state_pending()
	else:
		_pending_total += ticket.total_payout

	_stack_winning_ticket(ticket, true)

	var is_big: bool = ticket.total_payout >= maxi(ticket.price * 10, 25)
	EventBus.sfx_requested.emit("tray_win_big" if is_big else "tray_win_small", randf_range(0.97, 1.05))

	_refresh_visuals()
	_refresh_hud()


func _on_winning_tickets_cashed(_total_amount: int, _ticket_count: int) -> void:
	if _suppress_cashed_callback:
		return
	_clear_ticket_stack()
	_pending_total = _sum_game_state_pending()
	_refresh_visuals()
	_refresh_hud()


func _sync_from_existing_pending() -> void:
	_pending_total = 0
	for ticket: TicketData in GameState.pending_win_tickets:
		if ticket != null and ticket.total_payout > 0:
			_pending_total += ticket.total_payout
			_stack_winning_ticket(ticket, false)


func _sum_game_state_pending() -> int:
	var total: int = 0
	for ticket: TicketData in GameState.pending_win_tickets:
		if ticket != null and ticket.total_payout > 0:
			total += ticket.total_payout
	return total


func _stack_winning_ticket(ticket: TicketData, animate: bool) -> void:
	var stack_index: int = _stacked_tickets.size()
	var is_big: bool = ticket.total_payout >= maxi(ticket.price * 10, 25)
	var card: Node3D = _build_winning_ticket_mesh(ticket, is_big)
	card.name = "WinTicket_%d_%d" % [stack_index, ticket.ticket_uid]
	_stack_root.add_child(card)
	_stacked_tickets.append(card)

	var target_pos: Vector3 = STACK_BASE_POS + Vector3(
		randf_range(-0.005, 0.005),
		float(stack_index) * STACK_STEP_Y,
		randf_range(-0.005, 0.005)
	)
	var target_rot: Vector3 = Vector3(0.0, randf_range(-0.055, 0.055), 0.0)

	if not animate:
		card.position = target_pos
		card.rotation = target_rot
		return

	card.position = target_pos + Vector3(0.0, 0.095, -0.025)
	card.rotation = Vector3(0.22, target_rot.y + randf_range(-0.12, 0.12), 0.0)
	var drop: Tween = card.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	drop.tween_property(card, "position", target_pos, 0.22)
	drop.parallel().tween_property(card, "rotation", target_rot, 0.22)


func _build_winning_ticket_mesh(ticket: TicketData, is_big: bool) -> Node3D:
	var card: Node3D = Node3D.new()
	var theme: TicketThemeData = _get_theme(ticket.theme_id)

	# 轻微高亮金边底框，突出托盘中的中奖票
	var gold_border: MeshInstance3D = MeshInstance3D.new()
	gold_border.name = "GoldRim"
	gold_border.mesh = _border_mesh
	gold_border.material_override = _jackpot_border_mat if is_big else _gold_border_mat
	card.add_child(gold_border)

	# 真实卡纸厚度体
	var core: MeshInstance3D = MeshInstance3D.new()
	core.name = "TicketCore"
	core.mesh = _core_mesh
	core.material_override = _paper_core_mat
	card.add_child(core)

	# 真实已撕开的中奖票面（一次性烘焙成静态纹理后立即销毁临时 SubViewport）
	var face_mat: StandardMaterial3D = StandardMaterial3D.new()
	face_mat.albedo_color = Color("#f6f3ec")
	face_mat.albedo_texture = _create_fallback_win_texture(theme)
	face_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	face_mat.roughness = 0.82
	face_mat.metallic_specular = 0.16

	var face: MeshInstance3D = MeshInstance3D.new()
	face.name = "TicketFace"
	face.mesh = _face_plane_mesh
	face.material_override = face_mat
	face.position = Vector3(0.0, TICKET_CORE_THICKNESS * 0.5 + 0.00018, 0.0)
	card.add_child(face)

	_bake_winning_face_texture(ticket, theme, face_mat, card)

	# 还原撕开后的翻折拉片外观
	if ticket.theme_id == "karrots":
		var flap: MeshInstance3D = MeshInstance3D.new()
		flap.name = "OpenedFlap"
		flap.mesh = _karrots_flap_mesh
		flap.material_override = _karrots_flap_mat
		flap.position = Vector3(-TICKET_FACE_WIDTH * 0.5 - 0.024, TICKET_CORE_THICKNESS * 0.5 + 0.0003, 0.002)
		flap.rotation.z = -0.06
		card.add_child(flap)
	else:
		var count: int = clampi(ticket.windows.size(), 1, 5)
		var visible_flaps: int = mini(count, 3)
		for idx: int in range(visible_flaps):
			var z_off: float = 0.0
			if visible_flaps > 1:
				z_off = (float(idx) - float(visible_flaps - 1) * 0.5) * 0.034
			var flap: MeshInstance3D = MeshInstance3D.new()
			flap.name = "OpenedStrip_%d" % idx
			flap.mesh = _strip_flap_mesh
			flap.material_override = _strip_flap_mat
			flap.position = Vector3(TICKET_FACE_WIDTH * 0.5 + 0.008, TICKET_CORE_THICKNESS * 0.5 + 0.0012, z_off)
			flap.rotation.z = 0.18
			card.add_child(flap)

	return card


func _bake_winning_face_texture(
	ticket: TicketData,
	theme: TicketThemeData,
	target_mat: StandardMaterial3D,
	owner_card: Node3D
) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var canvas: Control
	if ticket.theme_id == "karrots" and ticket.windows.size() == 1:
		canvas = KarrotsPrint.new(KarrotsPrint.Plate.RESULT, ticket, theme)
	else:
		canvas = _WinningRevealCanvas.new(ticket, theme, _font, _reg_font)

	var vp: SubViewport = SubViewport.new()
	vp.size = WIN_BAKE_TEX_SIZE
	vp.transparent_bg = false
	vp.disable_3d = true
	vp.gui_disable_input = true
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	canvas.position = Vector2.ZERO
	canvas.size = Vector2(WIN_BAKE_TEX_SIZE)
	vp.add_child(canvas)
	add_child(vp)
	_active_bakers.append(vp)
	_finalize_winning_bake(vp, target_mat, owner_card)


func _finalize_winning_bake(vp: SubViewport, target_mat: StandardMaterial3D, owner_card: Node3D) -> void:
	await RenderingServer.frame_post_draw
	if not is_instance_valid(self) or not is_instance_valid(vp):
		return
	await RenderingServer.frame_post_draw
	if not is_instance_valid(self) or not is_instance_valid(vp):
		return
	if is_instance_valid(owner_card):
		var tex: ViewportTexture = vp.get_texture()
		if tex != null:
			var img: Image = tex.get_image()
			if img != null and not img.is_empty():
				img.generate_mipmaps()
				target_mat.albedo_texture = ImageTexture.create_from_image(img)
	_active_bakers.erase(vp)
	vp.queue_free()


func _create_fallback_win_texture(theme: TicketThemeData) -> ImageTexture:
	var img: Image = Image.create(64, 96, false, Image.FORMAT_RGB8)
	img.fill(Color("#f4efe0"))
	img.fill_rect(Rect2i(4, 4, 56, 16), theme.primary_color)
	img.fill_rect(Rect2i(8, 28, 48, 42), Color("#fff1b3"))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _clear_active_bakers() -> void:
	for vp: SubViewport in _active_bakers:
		if is_instance_valid(vp):
			vp.queue_free()
	_active_bakers.clear()


func _clear_ticket_stack() -> void:
	_clear_active_bakers()
	for card: Node3D in _stacked_tickets:
		if is_instance_valid(card):
			card.queue_free()
	_stacked_tickets.clear()


func _play_bills_fly_animation(amount: int, ticket_count: int, start_top_y: float) -> void:
	var bill_count: int = clampi(maxi(ticket_count + 2, ceili(float(amount) / 10.0) + 2), 4, 14)
	var target_local: Vector3 = _compute_player_pocket_local_pos()

	for i: int in range(bill_count):
		var bill: Node3D = _build_bill_mesh()
		bill.name = "CashBill_%d" % i
		_bills_root.add_child(bill)

		var start_pos: Vector3 = Vector3(
			STACK_BASE_POS.x + randf_range(-0.032, 0.032),
			start_top_y + float(i) * 0.0032,
			STACK_BASE_POS.z + randf_range(-0.025, 0.025)
		)
		var pop_pos: Vector3 = start_pos + Vector3(
			randf_range(-0.06, 0.06),
			0.11 + float(i) * 0.006,
			randf_range(0.02, 0.07)
		)
		var end_pos: Vector3 = target_local + Vector3(
			randf_range(-0.07, 0.07),
			randf_range(-0.03, 0.03),
			randf_range(-0.03, 0.03)
		)

		bill.position = start_pos
		bill.rotation = Vector3(0.0, randf_range(-0.25, 0.25), 0.0)
		bill.scale = Vector3.ONE * 0.55

		var delay: float = float(i) * 0.028
		var tw: Tween = bill.create_tween()
		if delay > 0.0:
			tw.tween_interval(delay)
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(bill, "position", pop_pos, 0.14)
		tw.parallel().tween_property(bill, "scale", Vector3.ONE * 1.06, 0.14)
		tw.parallel().tween_property(
			bill,
			"rotation",
			Vector3(randf_range(-0.35, 0.35), randf_range(-0.7, 0.7), randf_range(-0.3, 0.3)),
			0.14
		)

		var end_rot: Vector3 = Vector3(
			randf_range(0.45, 0.95),
			randf_range(-1.1, 1.1),
			randf_range(-0.45, 0.45)
		)
		tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.tween_property(bill, "position", end_pos, 0.34)
		tw.parallel().tween_property(bill, "rotation", end_rot, 0.34)
		tw.parallel().tween_property(bill, "scale", Vector3.ONE * 0.65, 0.34)
		tw.tween_callback(bill.queue_free)


func _compute_player_pocket_local_pos() -> Vector3:
	var vp: Viewport = get_viewport()
	if vp != null:
		var cam: Camera3D = vp.get_camera_3d()
		if cam != null and cam.is_inside_tree():
			var cam_xform: Transform3D = cam.global_transform
			var pocket_world: Vector3 = (
				cam_xform.origin
				- cam_xform.basis.z * 0.40
				- cam_xform.basis.y * 0.26
			)
			return global_transform.affine_inverse() * pocket_world
	return Vector3(-0.14, 0.24, 0.78)


func _build_bill_mesh() -> Node3D:
	var bill: Node3D = Node3D.new()

	var body: MeshInstance3D = MeshInstance3D.new()
	body.mesh = _bill_mesh
	body.material_override = _bill_mat
	bill.add_child(body)

	var frame: MeshInstance3D = MeshInstance3D.new()
	frame.mesh = _bill_frame_mesh
	frame.material_override = _bill_ink_mat
	frame.position = Vector3(0.0, BILL_SIZE.y * 0.5 + 0.00015, 0.0)
	bill.add_child(frame)

	var strap: MeshInstance3D = MeshInstance3D.new()
	strap.mesh = _bill_strap_mesh
	strap.material_override = _bill_strap_mat
	bill.add_child(strap)

	return bill


func _build_tray_visuals() -> void:
	_stack_root = Node3D.new()
	_stack_root.name = "WinningTicketStack"
	add_child(_stack_root)

	_bills_root = Node3D.new()
	_bills_root.name = "FlyingBills"
	add_child(_bills_root)

	# 发光托盘内垫与发光灯框（紧贴主场景托盘钢肋上方 y = 0.042）。
	var pad_w: float = 0.44
	var pad_d: float = 0.31
	var pad_y: float = 0.0425
	var pad_z: float = STACK_BASE_POS.z

	var pad: MeshInstance3D = MeshInstance3D.new()
	pad.name = "GlowPad"
	var pad_box: BoxMesh = BoxMesh.new()
	pad_box.size = Vector3(pad_w, 0.0024, pad_d)
	pad.mesh = pad_box
	pad.material_override = _pad_mat
	pad.position = Vector3(0.0, pad_y, pad_z)
	add_child(pad)

	var bar_t: float = 0.011
	var bar_h: float = 0.0052
	var rim_specs: Array[Array] = [
		[Vector3(0.0, pad_y + 0.002, pad_z - pad_d * 0.5), Vector3(pad_w + bar_t, bar_h, bar_t)],
		[Vector3(0.0, pad_y + 0.002, pad_z + pad_d * 0.5), Vector3(pad_w + bar_t, bar_h, bar_t)],
		[Vector3(-pad_w * 0.5, pad_y + 0.002, pad_z), Vector3(bar_t, bar_h, pad_d + bar_t)],
		[Vector3(pad_w * 0.5, pad_y + 0.002, pad_z), Vector3(bar_t, bar_h, pad_d + bar_t)],
	]
	for i: int in range(rim_specs.size()):
		var rim: MeshInstance3D = MeshInstance3D.new()
		rim.name = "GlowRim_%d" % i
		var rim_box: BoxMesh = BoxMesh.new()
		rim_box.size = rim_specs[i][1] as Vector3
		rim.mesh = rim_box
		rim.material_override = _rim_mat
		rim.position = rim_specs[i][0] as Vector3
		add_child(rim)

	_tray_light = OmniLight3D.new()
	_tray_light.name = "TrayGlowLight"
	_tray_light.position = Vector3(0.0, 0.20, pad_z)
	_tray_light.light_color = MINT_COLOR
	_tray_light.light_energy = 0.42
	_tray_light.omni_range = 0.88
	add_child(_tray_light)

	# 终端下屏实时待兑奖总额 Label3D（位于主场景 Terminal 下方暗窗框内，无遮挡）。
	_winnings_label = Label3D.new()
	_winnings_label.name = "WinningsDisplay"
	_winnings_label.font = _font
	_winnings_label.font_size = 64
	_winnings_label.pixel_size = 0.00084
	_winnings_label.position = Vector3(0.0, 0.108, -0.125)
	_winnings_label.modulate = MINT_COLOR
	_winnings_label.outline_size = 10
	_winnings_label.outline_modulate = Color("#081014")
	_winnings_label.text = "WINNINGS: $0"
	add_child(_winnings_label)

	# 托盘前沿操作提示（有待兑奖时亮起）。
	_prompt_label = Label3D.new()
	_prompt_label.name = "CashoutPrompt"
	_prompt_label.font = _font
	_prompt_label.font_size = 48
	_prompt_label.pixel_size = 0.00062
	_prompt_label.position = Vector3(0.0, 0.118, 0.395)
	_prompt_label.rotation.x = -0.52
	_prompt_label.modulate = GOLD_BRIGHT
	_prompt_label.outline_size = 10
	_prompt_label.outline_modulate = Color("#140d04")
	_prompt_label.text = "点击托盘 / 按 [E] 兑现"
	_prompt_label.visible = false
	add_child(_prompt_label)


func _build_click_area() -> void:
	_click_area = Area3D.new()
	_click_area.name = "CashoutClickArea"
	_click_area.position = Vector3(0.0, 0.095, STACK_BASE_POS.z)
	_click_area.collision_layer = 1
	_click_area.collision_mask = 0
	_click_area.input_ray_pickable = true

	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(0.86, 0.19, 0.56)
	var cs: CollisionShape3D = CollisionShape3D.new()
	cs.shape = shape
	_click_area.add_child(cs)
	add_child(_click_area)

	_click_area.mouse_entered.connect(_on_area_mouse_entered)
	_click_area.mouse_exited.connect(_on_area_mouse_exited)
	_click_area.input_event.connect(_on_area_input_event)


func _on_area_mouse_entered() -> void:
	_hovered = true
	if _pending_total > 0 or _at_cashout:
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	_refresh_visuals()


func _on_area_mouse_exited() -> void:
	_hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	_refresh_visuals()


func _on_area_input_event(
	_camera: Node,
	event: InputEvent,
	_position: Vector3,
	_normal: Vector3,
	_shape_idx: int
) -> void:
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse == null or not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	cash_out()


func _refresh_visuals() -> void:
	if _winnings_label == null:
		return
	_winnings_label.text = "WINNINGS: $%d" % _pending_total
	var has_winnings: bool = _pending_total > 0
	_winnings_label.modulate = GOLD_BRIGHT if has_winnings else MINT_COLOR
	_prompt_label.visible = has_winnings
	_prompt_label.modulate = Color.WHITE if _hovered else GOLD_BRIGHT

	var active_tint: Color = GOLD_COLOR if has_winnings else MINT_COLOR
	_rim_mat.albedo_color = active_tint
	_rim_mat.emission = active_tint
	_rim_mat.emission_energy_multiplier = (1.25 if has_winnings else 0.55) + (0.45 if _hovered else 0.0)
	_pad_mat.emission = active_tint
	_pad_mat.emission_energy_multiplier = (0.30 if has_winnings else 0.14) + (0.15 if _hovered else 0.0)
	_tray_light.light_color = active_tint
	_tray_light.light_energy = (0.95 if has_winnings else 0.42) + (0.25 if _hovered else 0.0)


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "CashoutHUD"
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

	_cashout_btn = Button.new()
	_cashout_btn.name = "CashOutButton"
	_cashout_btn.text = "兑现收钱 (E)"
	_cashout_btn.focus_mode = Control.FOCUS_NONE
	_cashout_btn.custom_minimum_size = Vector2(156.0, 40.0)
	_cashout_btn.pressed.connect(cash_out)
	bar.add_child(_cashout_btn)

	var to_machine_btn: Button = Button.new()
	to_machine_btn.text = "去售票机买票 (2)"
	to_machine_btn.focus_mode = Control.FOCUS_NONE
	to_machine_btn.custom_minimum_size = Vector2(156.0, 40.0)
	to_machine_btn.pressed.connect(func() -> void:
		EventBus.station_changed.emit("machine")
	)
	bar.add_child(to_machine_btn)

	var to_table_btn: Button = Button.new()
	to_table_btn.text = "回拆票桌 (1)"
	to_table_btn.focus_mode = Control.FOCUS_NONE
	to_table_btn.custom_minimum_size = Vector2(124.0, 40.0)
	to_table_btn.pressed.connect(func() -> void:
		EventBus.station_changed.emit("table")
	)
	bar.add_child(to_table_btn)

	var hint: Label = Label.new()
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.text = "点击托盘或按 E 兑现中奖票  ·  按 2 回售票机买票  ·  按 1 回拆票桌"
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color("#d8d0e5"))
	hint.add_theme_color_override("font_outline_color", Color("#120d1a"))
	hint.add_theme_constant_override("outline_size", 4)
	vbox.add_child(hint)


func _refresh_hud() -> void:
	if _hud_layer == null or _status_label == null or _cashout_btn == null:
		return
	_hud_layer.visible = _at_cashout
	var count: int = _stacked_tickets.size()
	_status_label.text = "待兑奖: $%d (%d 张)  ·  当前现金: $%d" % [_pending_total, count, GameState.cash]
	_cashout_btn.disabled = _pending_total <= 0 and count == 0 and GameState.pending_win_tickets.is_empty()
	_cashout_btn.text = "兑现 $%d (E)" % _pending_total if _pending_total > 0 else "兑现收钱 (E)"


func _init_resources() -> void:
	var font_names: PackedStringArray = PackedStringArray([
		"Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Segoe UI", "Arial"
	])
	_font = SystemFont.new()
	_font.font_names = font_names
	_font.font_weight = 800
	_reg_font = SystemFont.new()
	_reg_font.font_names = font_names
	_reg_font.font_weight = 600

	_border_mesh = BoxMesh.new()
	_border_mesh.size = TICKET_BORDER_SIZE

	_core_mesh = BoxMesh.new()
	_core_mesh.size = Vector3(TICKET_FACE_WIDTH, TICKET_CORE_THICKNESS, TICKET_FACE_HEIGHT)

	_face_plane_mesh = PlaneMesh.new()
	_face_plane_mesh.size = Vector2(TICKET_FACE_WIDTH, TICKET_FACE_HEIGHT)

	_karrots_flap_mesh = BoxMesh.new()
	_karrots_flap_mesh.size = Vector3(0.056, 0.0006, 0.132)

	_strip_flap_mesh = BoxMesh.new()
	_strip_flap_mesh.size = Vector3(0.020, 0.0006, 0.018)

	_bill_mesh = BoxMesh.new()
	_bill_mesh.size = BILL_SIZE

	_bill_frame_mesh = BoxMesh.new()
	_bill_frame_mesh.size = Vector3(BILL_SIZE.x - 0.016, 0.0004, BILL_SIZE.z - 0.014)

	_bill_strap_mesh = BoxMesh.new()
	_bill_strap_mesh.size = Vector3(0.024, BILL_SIZE.y + 0.0014, BILL_SIZE.z + 0.002)

	_gold_border_mat = StandardMaterial3D.new()
	_gold_border_mat.albedo_color = GOLD_COLOR
	_gold_border_mat.metallic = 0.68
	_gold_border_mat.roughness = 0.26
	_gold_border_mat.emission_enabled = true
	_gold_border_mat.emission = GOLD_COLOR
	_gold_border_mat.emission_energy_multiplier = 0.65

	_jackpot_border_mat = StandardMaterial3D.new()
	_jackpot_border_mat.albedo_color = GOLD_BRIGHT
	_jackpot_border_mat.metallic = 0.74
	_jackpot_border_mat.roughness = 0.20
	_jackpot_border_mat.emission_enabled = true
	_jackpot_border_mat.emission = GOLD_BRIGHT
	_jackpot_border_mat.emission_energy_multiplier = 1.15

	_paper_core_mat = StandardMaterial3D.new()
	_paper_core_mat.albedo_color = Color("#eee8da")
	_paper_core_mat.roughness = 0.90

	_karrots_flap_mat = StandardMaterial3D.new()
	_karrots_flap_mat.albedo_color = Color("#24232a")
	_karrots_flap_mat.roughness = 0.92
	_karrots_flap_mat.metallic_specular = 0.12

	_strip_flap_mat = StandardMaterial3D.new()
	_strip_flap_mat.albedo_color = Color("#e5dcc6")
	_strip_flap_mat.roughness = 0.92

	_pad_mat = StandardMaterial3D.new()
	_pad_mat.albedo_color = Color("#12262c")
	_pad_mat.roughness = 0.48
	_pad_mat.emission_enabled = true
	_pad_mat.emission = MINT_COLOR
	_pad_mat.emission_energy_multiplier = 0.14

	_rim_mat = StandardMaterial3D.new()
	_rim_mat.albedo_color = MINT_COLOR
	_rim_mat.roughness = 0.30
	_rim_mat.metallic = 0.25
	_rim_mat.emission_enabled = true
	_rim_mat.emission = MINT_COLOR
	_rim_mat.emission_energy_multiplier = 0.55

	_bill_mat = StandardMaterial3D.new()
	_bill_mat.albedo_color = BILL_GREEN
	_bill_mat.roughness = 0.68
	_bill_mat.emission_enabled = true
	_bill_mat.emission = Color("#48cc68")
	_bill_mat.emission_energy_multiplier = 0.25

	_bill_ink_mat = StandardMaterial3D.new()
	_bill_ink_mat.albedo_color = BILL_DARK
	_bill_ink_mat.roughness = 0.76

	_bill_strap_mat = StandardMaterial3D.new()
	_bill_strap_mat.albedo_color = BILL_BAND
	_bill_strap_mat.roughness = 0.52
	_bill_strap_mat.emission_enabled = true
	_bill_strap_mat.emission = BILL_BAND
	_bill_strap_mat.emission_energy_multiplier = 0.22

	for theme: TicketThemeData in DefaultThemes.create_all():
		_themes_by_id[theme.theme_id] = theme


func _get_theme(theme_id: String) -> TicketThemeData:
	if _themes_by_id.has(theme_id):
		return _themes_by_id[theme_id] as TicketThemeData
	var fallback: TicketThemeData = DefaultThemes.create_karrots()
	_themes_by_id[theme_id] = fallback
	return fallback


func _add_camera_trauma(amount: float) -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var cam: Camera3D = vp.get_camera_3d()
	if cam is StationCamera:
		(cam as StationCamera).add_trauma(amount)


func _build_sounds() -> void:
	for kind: StringName in [&"tray_win_small", &"tray_win_big", &"cash_register"]:
		_sound_players[kind] = _make_sound(kind)


func _on_sfx_requested(sfx_name: String, pitch_scale: float) -> void:
	var key: StringName = StringName(sfx_name)
	if not _sound_players.has(key):
		return
	var player: AudioStreamPlayer = _sound_players[key] as AudioStreamPlayer
	player.pitch_scale = pitch_scale
	player.play()


func _make_sound(kind: StringName) -> AudioStreamPlayer:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var length: float = 0.24
	match kind:
		&"tray_win_small":
			length = 0.22
		&"tray_win_big":
			length = 0.48
		&"cash_register":
			length = 0.56
	var sample_count: int = roundi(float(wav.mix_rate) * length)
	var data: PackedByteArray = PackedByteArray()
	data.resize(sample_count * 2)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7701 + kind.hash()
	var prev_n: float = 0.0

	for i: int in range(sample_count):
		var t: float = float(i) / float(wav.mix_rate)
		var n: float = rng.randf_range(-1.0, 1.0)
		var hp: float = n - 0.82 * prev_n
		prev_n = n
		var sample: float = 0.0
		match kind:
			&"tray_win_small":
				var click: float = exp(-70.0 * t) * 0.25 * hp
				var tone: float = exp(-12.0 * t) * (0.34 * sin(TAU * 1046.5 * t) + 0.16 * sin(TAU * 1567.98 * t))
				sample = click + tone
			&"tray_win_big":
				var chord: Array[float] = [783.99, 1046.5, 1318.5, 1567.98]
				var idx: int = mini(int(t / 0.065), chord.size() - 1)
				var dt: float = maxf(0.0, t - float(idx) * 0.065)
				var f: float = chord[idx]
				sample = exp(-7.5 * dt) * (0.36 * sin(TAU * f * t) + 0.18 * sin(TAU * f * 2.0 * t))
			&"cash_register":
				var drawer: float = 0.0
				if t < 0.11:
					drawer = exp(-28.0 * t) * (0.36 * hp + 0.22 * sin(TAU * 360.0 * t))
				var bell: float = 0.0
				if t >= 0.09:
					var bt: float = t - 0.09
					bell = exp(-6.2 * bt) * (
						0.36 * sin(TAU * 2093.0 * bt)
						+ 0.24 * sin(TAU * 2637.0 * bt)
						+ 0.14 * sin(TAU * 4186.0 * bt)
					)
				var paper_rustle: float = 0.0
				if t >= 0.16 and t < 0.42:
					var pu: float = (t - 0.16) / 0.26
					paper_rustle = sin(PI * pu) * 0.18 * hp
				sample = drawer + bell + paper_rustle
		data.encode_s16(i * 2, clampi(roundi(24000.0 * sample), -32767, 32767))

	wav.data = data
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.stream = wav
	player.volume_db = -9.0
	player.max_polyphony = 4
	add_child(player)
	return player


class _WinningRevealCanvas extends Control:
	var _data: TicketData
	var _theme: TicketThemeData
	var _bold: Font
	var _reg: Font

	func _init(data: TicketData, print_theme: TicketThemeData, bold_font: Font, regular_font: Font) -> void:
		_data = data
		_theme = print_theme
		_bold = bold_font
		_reg = regular_font

	func _draw() -> void:
		var s: float = size.x / 512.0
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))
		var w: float = 512.0
		var h: float = 832.0
		var primary: Color = _theme.primary_color

		draw_rect(Rect2(0.0, 0.0, w, h), Color("#f6f0e2"), true)
		draw_rect(Rect2(12.0, 12.0, w - 24.0, h - 24.0), primary, false, 6.0)
		draw_rect(Rect2(20.0, 20.0, w - 40.0, h - 40.0), Color("#d7cbb4"), false, 2.0)

		var header_rect: Rect2 = Rect2(26.0, 26.0, w - 52.0, 126.0)
		draw_rect(header_rect, primary.darkened(0.22), true)
		draw_rect(header_rect, Color("#1f1628"), false, 3.0)
		draw_string(_bold, Vector2(42.0, 82.0), _theme.display_name, HORIZONTAL_ALIGNMENT_LEFT, 290.0, 42, Color("#fff9e6"))
		draw_string(_bold, Vector2(42.0, 124.0), "PULL TABS  ·  NO. %05d" % _data.ticket_uid, HORIZONTAL_ALIGNMENT_LEFT, 310.0, 21, Color("#ffe394"))

		var pill: Rect2 = Rect2(w - 134.0, 46.0, 92.0, 82.0)
		draw_rect(pill, Color("#1c1528"), true)
		draw_rect(pill, Color("#ffd966"), false, 3.0)
		draw_string(_bold, Vector2(pill.position.x, pill.position.y + 56.0), "$%d" % _data.price, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 42, Color("#ffd966"))

		var rects: Array[Rect2] = Ticket3D.get_window_rects(_data.windows.size())
		var compact: bool = _data.windows.size() >= 5
		var show_sublabel: bool = _data.windows.size() <= 3
		for i: int in range(_data.windows.size()):
			var win_data: Dictionary = _data.windows[i]
			var rect: Rect2 = rects[i]
			var payout: int = int(win_data.get("payout", 0))
			var is_win: bool = payout > 0
			var symbols: Array = win_data.get("symbols", [])

			var bg: Color = Color("#fff2b2") if is_win else Color("#ffffff")
			var border: Color = Color("#d99200") if is_win else Color("#2f263b")
			draw_rect(rect, bg, true)
			draw_rect(rect, border, false, 4.0 if is_win else 3.0)

			var payout_w: float = 112.0
			var slots_w: float = rect.size.x - payout_w - 14.0
			var slot_w: float = slots_w / 3.0
			var icon_radius: float = minf(slot_w * 0.34, rect.size.y * (0.37 if compact else 0.31))
			for col: int in range(mini(3, symbols.size())):
				var sym_id: String = str(symbols[col])
				var sx: float = rect.position.x + 8.0 + slot_w * (float(col) + 0.5)
				var sy: float = rect.position.y + rect.size.y * (0.50 if not show_sublabel else 0.43)
				if col > 0:
					var div_x: float = rect.position.x + 8.0 + slot_w * float(col)
					draw_line(Vector2(div_x, rect.position.y + 10.0), Vector2(div_x, rect.end.y - 10.0), Color("#e2d7c1"), 2.0)
				Ticket3D.draw_symbol_icon(self, sym_id, Vector2(sx, sy), icon_radius)
				if show_sublabel:
					var label: String = str(Ticket3D.SYMBOL_LABELS.get(sym_id, sym_id))
					draw_string(_reg, Vector2(sx - slot_w * 0.5, rect.end.y - 12.0), label, HORIZONTAL_ALIGNMENT_CENTER, slot_w, 19, Color("#2f263b"))

			var pay_rect: Rect2 = Rect2(rect.end.x - payout_w - 6.0, rect.position.y + 8.0, payout_w, rect.size.y - 16.0)
			if is_win:
				var jackpot: bool = payout >= _data.price * 50
				var big: bool = payout >= _data.price * 10
				draw_rect(pay_rect, Color("#d61f2c") if jackpot else (Color("#e07016") if big else Color("#1c8a47")), true)
				draw_rect(pay_rect, Color("#ffe373"), false, 3.0)
				var top_fs: int = 17 if compact else 20
				var amt_fs: int = 28 if compact else 34
				var tag: String = "JACKPOT!" if jackpot else ("BIG WIN!" if big else "WIN!")
				draw_string(_bold, Vector2(pay_rect.position.x, pay_rect.position.y + pay_rect.size.y * 0.37), tag, HORIZONTAL_ALIGNMENT_CENTER, pay_rect.size.x, top_fs, Color("#ffe373"))
				draw_string(_bold, Vector2(pay_rect.position.x, pay_rect.position.y + pay_rect.size.y * 0.80), "$%d" % payout, HORIZONTAL_ALIGNMENT_CENTER, pay_rect.size.x, amt_fs, Color.WHITE)
			else:
				draw_rect(pay_rect, Color("#ece5d6"), true)
				draw_rect(pay_rect, Color("#cfc4b0"), false, 2.0)
				draw_string(_bold, Vector2(pay_rect.position.x, pay_rect.position.y + pay_rect.size.y * 0.60), "$0", HORIZONTAL_ALIGNMENT_CENTER, pay_rect.size.x, 26 if compact else 30, Color("#8b8070"))

		draw_rect(Rect2(26.0, 750.0, w - 52.0, 52.0), Color("#231b30"), true)
		draw_string(_bold, Vector2(26.0, 784.0), "WINNER  ·  中奖 +$%d" % _data.total_payout, HORIZONTAL_ALIGNMENT_CENTER, w - 52.0, 22, Color("#ffe699"))
