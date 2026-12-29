extends Node3D
class_name CashoutTray

## 兑奖发光托盘与现金回收循环：
## 监听 EventBus.ticket_finished 将真实已撕开的中奖彩票（带高亮金边与翻折拉片）整齐叠放至发光托盘（每张 +0.0025m），
## 实时更新 WINNINGS: $X 显示，支持点击托盘 / 按 E / UI 按钮一键兑现并播放绿钞飞入视野动画。

const KarrotsPrint = preload("res://scripts/ticket/karrots_print.gd")
const BrewPubJoePrint = preload("res://scripts/ticket/brew_pub_joe_print.gd")
const OneNationPrint = preload("res://scripts/ticket/one_nation_print.gd")
const Props = preload("res://scripts/scene/shop_prop_builder.gd")
const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")
const Catalog = preload("res://scripts/core/shop_catalog.gd")

const STACK_STEP_Y: float = 0.0025
const CHIP_HEIGHT: float = 0.0052
const TITO_STACK_STEP_Y: float = 0.0019
const STACK_BASE_POS: Vector3 = Vector3(0.0, 0.045, 0.14)
# 保持与 Ticket3D / KarrotsPrint 相同的 512:832 真实彩票比例
const TICKET_FACE_WIDTH: float = 0.106
const TICKET_FACE_HEIGHT: float = 0.172
const TICKET_CORE_THICKNESS: float = 0.0019
const TICKET_BORDER_SIZE: Vector3 = Vector3(0.114, 0.0015, 0.180)
const BREW_FACE_WIDTH: float = 0.090
const BREW_FACE_HEIGHT: float = 0.180
const BREW_BORDER_SIZE: Vector3 = Vector3(0.098, 0.0015, 0.188)
const TITO_SLIP_SIZE: Vector3 = Vector3(0.152, 0.0014, 0.068)
const CHIP_RADIUS: float = 0.024
const BILL_SIZE: Vector3 = Vector3(0.148, 0.0024, 0.068)
const WIN_BAKE_TEX_SIZE: Vector2i = Vector2i(256, 416)
const BREW_WIN_BAKE_TEX_SIZE: Vector2i = Vector2i(256, 512)
const MAX_VISUAL_STACK_ITEMS: int = 16
const MAX_OVERFLOW_SLAB_HEIGHT: float = 0.16

static var _win_face_mat_cache: Dictionary = {}
static var _win_face_mat_baked: Dictionary = {}
static var _fallback_win_tex_cache: Dictionary = {}

const MINT_COLOR: Color = Color("#65ffbe")
const GOLD_COLOR: Color = Color("#ffd54f")
const GOLD_BRIGHT: Color = Color("#ffea82")
const BILL_GREEN: Color = Color("#39a955")
const BILL_DARK: Color = Color("#17562a")
const BILL_BAND: Color = Color("#f0c84b")
const GOLD_BILL_BODY: Color = Color("#f6c945")
const GOLD_BILL_INK: Color = Color("#4a2d08")
const GOLD_BILL_STRAP: Color = Color("#c8264f")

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
var _guide_steel_mat: StandardMaterial3D
var _guide_brass_mat: StandardMaterial3D
var _bill_mat: StandardMaterial3D
var _bill_ink_mat: StandardMaterial3D
var _bill_strap_mat: StandardMaterial3D
var _high_bill_mat: StandardMaterial3D
var _gold_bill_mat: StandardMaterial3D
var _gold_bill_ink_mat: StandardMaterial3D
var _gold_bill_strap_mat: StandardMaterial3D
var _tito_paper_mat: StandardMaterial3D
var _tito_face_mat: StandardMaterial3D
var _tito_header_mat: StandardMaterial3D
var _tito_ink_mat: StandardMaterial3D
var _chip_stripe_mat: StandardMaterial3D
var _chip_inlay_mat: StandardMaterial3D
var _chip_tier_mats: Dictionary = {}
var _overflow_slab_mat: StandardMaterial3D
var _geo: Geometry = Geometry.new()
var _surfaces: Surfaces = Surfaces.new()

var _border_mesh: BoxMesh
var _core_mesh: BoxMesh
var _face_plane_mesh: PlaneMesh
var _brew_border_mesh: BoxMesh
var _brew_core_mesh: BoxMesh
var _brew_face_plane_mesh: PlaneMesh
var _karrots_flap_mesh: BoxMesh
var _brew_flap_mesh: BoxMesh
var _one_nation_flap_mesh: BoxMesh
var _strip_flap_mesh: BoxMesh
var _tito_rim_mesh: Mesh
var _tito_body_mesh: BoxMesh
var _tito_face_mesh: PlaneMesh
var _tito_header_mesh: BoxMesh
var _overflow_slab_mesh: BoxMesh
var _chip_cyl_mesh: CylinderMesh
var _chip_inlay_mesh: CylinderMesh
var _chip_stripe_mesh: BoxMesh
var _bill_mesh: BoxMesh
var _bill_frame_mesh: BoxMesh
var _bill_strap_mesh: BoxMesh

var _stack_root: Node3D
var _overflow_slab: MeshInstance3D
var _bills_root: Node3D
var _stacked_tickets: Array[Node3D] = []
var _total_voucher_count: int = 0
var _overflow_count: int = 0
var _stack_top_y: float = STACK_BASE_POS.y
var _chip_column_height: float = 0.0
var _active_bakers: Array[SubViewport] = []
var _winnings_label: Label3D
var _prompt_label: Label3D
var _vip_label: Label3D
var _vip_card: Node3D
var _vip_prop_root: Node3D
var _vip_fx_time: float = 0.0
var _dice_prop: Node3D
var _dice_prop_root: Node3D
var _dice_die1: Node3D
var _dice_die2: Node3D
var _dice_pip_gold_mat: StandardMaterial3D
var _dice_pip_crimson_mat: StandardMaterial3D
var _dice_tray_glow_mat: StandardMaterial3D
var _dice_tray_aura_mat: StandardMaterial3D
var _dice_ring_mesh: MeshInstance3D
var _dice_ring_mat: StandardMaterial3D
var _dice_light: OmniLight3D
var _dice_win_particles: CPUParticles3D
var _dice_lose_particles: CPUParticles3D
var _dice_tween: Tween
var _dice_fx_time: float = 0.0
var _dice_fx_won: bool = true
var _tray_light: OmniLight3D
var _click_area: Area3D

var _pending_total: int = 0
var _at_cashout: bool = false
var _hovered: bool = false
var _pulse_time: float = 0.0
var _suppress_cashed_callback: bool = false


func _ready() -> void:
	_at_cashout = GameState.current_station == "cashout"
	_init_resources()
	_build_tray_visuals()
	_build_click_area()

	EventBus.payout_voucher_added.connect(_on_payout_voucher_added)
	EventBus.payout_vouchers_cashed.connect(_on_winning_tickets_cashed)
	EventBus.station_changed.connect(_on_station_changed)
	EventBus.cashout_requested.connect(_on_cashout_requested)
	EventBus.cashout_dice_requested.connect(_on_cashout_dice_requested)
	EventBus.upgrade_state_changed.connect(_on_upgrade_state_changed)
	EventBus.game_reset.connect(_on_game_reset)
	EventBus.game_mode_changed.connect(_on_vip_mode_changed)

	_sync_from_existing_pending()
	_refresh_visuals()


func _exit_tree() -> void:
	Surfaces.cancel_bakes_for_owner(self)
	for k_v: Variant in _win_face_mat_cache.keys():
		if not _win_face_mat_baked.has(k_v):
			_win_face_mat_cache.erase(k_v)
	_clear_active_bakers()
	if _hovered:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _process(delta: float) -> void:
	var has_vip_vis: bool = _vip_card != null and _vip_card.visible
	var has_dice_vis: bool = _dice_prop != null and _dice_prop.visible
	if _pending_total <= 0 and not _hovered and not has_vip_vis and not has_dice_vis and _vip_fx_time <= 0.0 and _dice_fx_time <= 0.0:
		return
	_pulse_time += delta
	var wave: float = 0.5 + 0.5 * sin(_pulse_time * 4.2)
	var hover_boost: float = 0.45 if _hovered else 0.0
	if _pending_total > 0:
		_rim_mat.emission_energy_multiplier = 0.95 + wave * 0.55 + hover_boost
		_pad_mat.emission_energy_multiplier = 0.48 + wave * 0.34 + hover_boost * 0.45
		_tray_light.light_energy = 0.85 + wave * 0.35 + hover_boost * 0.4
	else:
		_rim_mat.emission_energy_multiplier = 0.55 + hover_boost
		_pad_mat.emission_energy_multiplier = 0.30 + hover_boost * 0.28
		_tray_light.light_energy = 0.42 + hover_boost * 0.2

	if _vip_fx_time > 0.0:
		_vip_fx_time = maxf(0.0, _vip_fx_time - delta)
	if has_vip_vis:
		_update_vip_card_fx()

	if _dice_fx_time > 0.0:
		_dice_fx_time = maxf(0.0, _dice_fx_time - delta)
	if has_dice_vis:
		_update_dice_fx()


func _update_vip_card_fx() -> void:
	var ready: bool = GameState.get_vip_cashout_bonus(_pending_total) > 0
	Props.sample_motion(_vip_prop_root, Props.live_phase(_vip_fx_time, 0.65), _pulse_time, false, ready)


func _update_dice_fx() -> void:
	var t: float = _pulse_time
	var burst: float = clampf(_dice_fx_time / 0.92, 0.0, 1.0)
	var w_gold: float = 0.5 + 0.5 * sin(t * 3.4)
	var w_crim: float = 0.5 - 0.5 * sin(t * 3.4)
	if burst > 0.01:
		var fx_col: Color = Color("#6effa8").lerp(Color("#ffe055"), 0.5 + 0.5 * sin(t * 18.0)) if _dice_fx_won else Color("#ff2448")
		if _dice_tray_glow_mat != null:
			_dice_tray_glow_mat.albedo_color = fx_col
			_dice_tray_glow_mat.emission = fx_col
			_dice_tray_glow_mat.emission_energy_multiplier = 0.95 + burst * (3.2 if _dice_fx_won else 2.8)
		if _dice_tray_aura_mat != null:
			_dice_tray_aura_mat.albedo_color = Color(fx_col.r, fx_col.g, fx_col.b, 0.22 + burst * 0.72)
		if _dice_pip_gold_mat != null:
			_dice_pip_gold_mat.emission_energy_multiplier = (1.2 + burst * 2.6) if _dice_fx_won else 0.45
		if _dice_pip_crimson_mat != null:
			_dice_pip_crimson_mat.emission_energy_multiplier = (1.2 + burst * 2.8) if not _dice_fx_won else 0.75
		if _dice_light != null:
			_dice_light.light_color = fx_col
			_dice_light.light_energy = burst * (1.85 if _dice_fx_won else 1.45)
	else:
		var idle_col: Color = Color("#ffbe42")
		if _dice_tray_glow_mat != null:
			_dice_tray_glow_mat.albedo_color = idle_col
			_dice_tray_glow_mat.emission = idle_col
			_dice_tray_glow_mat.emission_energy_multiplier = 0.52 + w_gold * 0.55
		if _dice_tray_aura_mat != null:
			_dice_tray_aura_mat.albedo_color = Color(idle_col.r, idle_col.g, idle_col.b, 0.12 + w_gold * 0.14)
		if _dice_pip_gold_mat != null:
			_dice_pip_gold_mat.emission_energy_multiplier = 0.65 + w_gold * 0.65
		if _dice_pip_crimson_mat != null:
			_dice_pip_crimson_mat.emission_energy_multiplier = 0.72 + w_crim * 0.65
		if _dice_light != null:
			_dice_light.light_energy = 0.0
			_dice_light.light_color = idle_col
	if _dice_light != null:
		_dice_light.visible = _at_cashout and burst > 0.01


func _unhandled_key_input(event: InputEvent) -> void:
	if not _at_cashout:
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.get_modifiers_mask() != 0:
		return
	if key.keycode == KEY_E:
		cash_out()
		get_viewport().set_input_as_handled()
	elif key.keycode == KEY_G and GameState.has_upgrade(Catalog.ID_CASHOUT_DICE):
		cash_out_with_dice()
		get_viewport().set_input_as_handled()


func _reset_card() -> void:
	_vip_fx_time = 0
	if _vip_prop_root != null:
		Props.sample_motion(_vip_prop_root, 0)


func _on_vip_mode_changed(_mode: String) -> void:
	_reset_card()


func _swipe_bonus() -> void:
	if GameState.last_cashout_bonus <= 0 or _vip_card == null or not _vip_card.visible:
		return
	_reset_card()
	_vip_fx_time = 0.65


func cash_out() -> int:
	var has_state_pending: bool = GameState.has_pending_vouchers()
	var stacked_count: int = maxi(_total_voucher_count, _stacked_tickets.size())
	if not has_state_pending and stacked_count == 0 and _pending_total <= 0:
		if _at_cashout:
			EventBus.toast_requested.emit("托盘为空，没有可兑现的中奖凭证", "normal")
		return 0

	var prev_pending: int = _pending_total
	var origin_top_y: float = maxf(_stack_top_y, STACK_BASE_POS.y + float(mini(maxi(stacked_count, 1), MAX_VISUAL_STACK_ITEMS)) * STACK_STEP_Y)
	_clear_ticket_stack()

	_suppress_cashed_callback = true
	var cashed_amount: int = GameState.cash_out_all()
	_suppress_cashed_callback = false

	var display_amount: int = cashed_amount if cashed_amount > 0 else prev_pending
	_pending_total = _sum_game_state_pending()
	_refresh_visuals()

	EventBus.sfx_requested.emit("cash_register", 1.0)
	_play_bills_fly_animation(display_amount, maxi(stacked_count, 1), origin_top_y)

	if display_amount > 0:
		_swipe_bonus()
		var bonus: int = GameState.last_cashout_bonus
		var style: String = "jackpot" if (display_amount >= 50 or bonus > 0) else "win"
		if bonus > 0:
			EventBus.toast_requested.emit("VIP 叠兑返利激活！含 +$%d 返利，共 +$%d 已收入钱包" % [bonus, display_amount], style)
		else:
			EventBus.toast_requested.emit("兑现成功！+$%d 已收入钱包" % display_amount, style)
		_add_camera_trauma(0.32 if display_amount >= 200 else (0.24 if display_amount >= 50 else 0.14))

	return cashed_amount


func cash_out_with_dice() -> Dictionary:
	if not GameState.has_upgrade(Catalog.ID_CASHOUT_DICE):
		return {"ok": false}
	var has_state_pending: bool = GameState.has_pending_vouchers()
	var stacked_count: int = maxi(_total_voucher_count, _stacked_tickets.size())
	if not has_state_pending and stacked_count == 0 and _pending_total <= 0:
		if _at_cashout:
			EventBus.toast_requested.emit("托盘为空，没有可博弈的中奖凭证", "normal")
		return {"ok": false}

	var origin_top_y: float = maxf(_stack_top_y, STACK_BASE_POS.y + float(mini(maxi(stacked_count, 1), MAX_VISUAL_STACK_ITEMS)) * STACK_STEP_Y)
	_clear_ticket_stack()

	_suppress_cashed_callback = true
	var result: Dictionary = GameState.cash_out_with_dice()
	_suppress_cashed_callback = false

	_pending_total = _sum_game_state_pending()
	_refresh_visuals()

	if bool(result.get("ok", false)):
		var final_amount: int = int(result.get("final_amount", 0))
		var won: bool = bool(result.get("won", false))
		_swipe_bonus()
		_play_dice_roll_animation(won)
		_play_bills_fly_animation(final_amount, maxi(stacked_count, 1), origin_top_y)
		_add_camera_trauma(0.36 if won else 0.12)
	return result


func _reset_dice_pose() -> void:
	if _dice_tween != null and _dice_tween.is_valid():
		_dice_tween.kill()
	_dice_fx_time = 0.0
	if _dice_prop != null:
		_dice_prop.position = Vector3(-0.558, 0.002, 0.245)
		_dice_prop.rotation = Vector3.ZERO
		_dice_prop.scale = Vector3.ONE
	for die: Node3D in [_dice_die1, _dice_die2]:
		if die != null:
			die.position = die.get_meta("rest_pos", die.position) as Vector3
			die.rotation = die.get_meta("rest_rot", die.rotation) as Vector3
	if _dice_ring_mesh != null:
		_dice_ring_mesh.visible = false
		_dice_ring_mesh.scale = Vector3.ONE
	if _dice_win_particles != null:
		_dice_win_particles.emitting = false
		_dice_win_particles.visible = false
	if _dice_lose_particles != null:
		_dice_lose_particles.emitting = false
		_dice_lose_particles.visible = false
	if _dice_light != null:
		_dice_light.light_energy = 0.0
		_dice_light.visible = false


func _play_dice_roll_animation(won: bool) -> void:
	if _dice_prop == null or not _dice_prop.visible:
		return
	_reset_dice_pose()
	_dice_fx_won = won
	_dice_fx_time = 0.92
	_update_dice_fx()
	if DisplayServer.get_name() == "headless":
		return
	var base_pos: Vector3 = Vector3(-0.558, 0.002, 0.245)
	_dice_tween = _dice_prop.create_tween()
	var d1_rest: Vector3 = _dice_die1.get_meta("rest_pos", Vector3(-26.5, 32.5, 14.5)) as Vector3 if _dice_die1 != null else Vector3.ZERO
	var d1_rot: Vector3 = _dice_die1.get_meta("rest_rot", Vector3(0.0, 0.36, 0.0)) as Vector3 if _dice_die1 != null else Vector3.ZERO
	var d2_rest: Vector3 = _dice_die2.get_meta("rest_pos", Vector3(25.0, 38.0, -13.5)) as Vector3 if _dice_die2 != null else Vector3.ZERO
	var d2_rot: Vector3 = _dice_die2.get_meta("rest_rot", Vector3(2.04, -0.56, 0.28)) as Vector3 if _dice_die2 != null else Vector3.ZERO

	# 双骰真实腾空高抛 + 多轴高速翻滚 + 落地两段微弹归稳
	_dice_tween.tween_method(func(u: float) -> void:
		if not is_instance_valid(_dice_prop):
			return
		# 主抛物线 [0..0.56] -> 一段回弹 [0.56..0.82] -> 二段微弹 [0.82..1.0]
		var h1: float = 0.0
		var h2: float = 0.0
		if u < 0.56:
			var p: float = u / 0.56
			h1 = sin(p * PI) * 165.0
			h2 = sin(clampf(p * 1.06, 0.0, 1.0) * PI) * 198.0
		elif u < 0.82:
			var p2: float = (u - 0.56) / 0.26
			h1 = sin(p2 * PI) * 42.0
			h2 = sin(p2 * PI) * 52.0
		else:
			var p3: float = (u - 0.82) / 0.18
			h1 = sin(p3 * PI) * 13.0
			h2 = sin(p3 * PI) * 16.0
		var spread: float = sin(clampf(u / 0.82, 0.0, 1.0) * PI)
		var spin_t: float = 1.0 - pow(1.0 - clampf(u / 0.90, 0.0, 1.0), 2.4)
		if _dice_die1 != null:
			_dice_die1.position = d1_rest + Vector3(-10.0 * spread, h1, 8.0 * spread)
			_dice_die1.rotation = d1_rot + Vector3(TAU * 2.0, TAU * 3.0, TAU * 1.0) * spin_t
		if _dice_die2 != null:
			_dice_die2.position = d2_rest + Vector3(11.0 * spread, h2, -8.0 * spread)
			_dice_die2.rotation = d2_rot + Vector3(-TAU * 2.0, -TAU * 3.0, TAU * 2.0) * spin_t
		if not won and u >= 0.54:
			var shake_t: float = clampf((u - 0.54) / 0.46, 0.0, 1.0)
			var amp: float = (1.0 - shake_t) * 0.0065
			_dice_prop.position.x = base_pos.x + sin(shake_t * 42.0) * amp
	, 0.0, 1.0, 0.64)
	_dice_tween.tween_callback(func() -> void:
		if is_instance_valid(_dice_prop):
			_dice_prop.position = base_pos
		if is_instance_valid(_dice_die1):
			_dice_die1.position = d1_rest
			_dice_die1.rotation = d1_rot
		if is_instance_valid(_dice_die2):
			_dice_die2.position = d2_rest
			_dice_die2.rotation = d2_rot
	)

	# 爆发扩散光环 + 胜负分层粒子
	if _dice_ring_mesh != null and _dice_ring_mat != null:
		var rcol: Color = Color("#6bffa8") if won else Color("#ff2448")
		_dice_ring_mat.albedo_color = Color(rcol.r, rcol.g, rcol.b, 0.88)
		_dice_ring_mesh.visible = true
		_dice_ring_mesh.position = Vector3(0.0, 0.015, 0.0)
		_dice_ring_mesh.scale = Vector3.ONE * 0.55
		var rtw: Tween = _dice_ring_mesh.create_tween()
		rtw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		rtw.tween_property(_dice_ring_mesh, "scale", Vector3.ONE * (2.35 if won else 1.55), 0.46)
		rtw.parallel().tween_property(_dice_ring_mesh, "position:y", 0.068 if won else 0.024, 0.46)
		rtw.parallel().tween_property(_dice_ring_mat, "albedo_color:a", 0.0, 0.46)
		rtw.tween_callback(func() -> void:
			if is_instance_valid(_dice_ring_mesh):
				_dice_ring_mesh.visible = false
		)
	if won and _dice_win_particles != null:
		_dice_win_particles.visible = true
		_dice_win_particles.restart()
		_dice_win_particles.emitting = true
	elif not won and _dice_lose_particles != null:
		_dice_lose_particles.visible = true
		_dice_lose_particles.restart()
		_dice_lose_particles.emitting = true


func get_stacked_count() -> int:
	return _stacked_tickets.size()


func get_pending_total() -> int:
	return _pending_total


func get_winnings_text() -> String:
	return _winnings_label.text if _winnings_label != null else ""


func _on_station_changed(station_name: String) -> void:
	_at_cashout = station_name == "cashout"
	_tray_light.visible = _at_cashout
	if not _at_cashout:
		_dice_light.visible = false
		_reset_card()
	_refresh_visuals()


func _on_cashout_requested() -> void:
	cash_out()


func _on_cashout_dice_requested() -> void:
	cash_out_with_dice()


func _on_upgrade_state_changed(item_id: String, _value: int) -> void:
	if item_id == Catalog.ID_VIP_CASHOUT_CARD or item_id == Catalog.ID_CASHOUT_DICE:
		_refresh_visuals()


func _on_game_reset() -> void:
	_reset_card()
	_reset_dice_pose()
	_clear_ticket_stack()
	if _bills_root != null:
		for child: Node in _bills_root.get_children():
			child.queue_free()
	_pending_total = 0
	if _hovered:
		_hovered = false
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	_refresh_visuals()


func _on_payout_voucher_added(voucher: PayoutVoucher) -> void:
	if voucher == null or voucher.payout <= 0:
		return

	if GameState.pending_vouchers.has(voucher):
		_pending_total = _sum_game_state_pending()
	else:
		_pending_total += voucher.payout

	_stack_voucher(voucher, true)

	var is_big: bool = voucher.is_big_win or voucher.payout >= maxi(voucher.base_bet * 10, 25)
	EventBus.sfx_requested.emit("tray_win_big" if is_big else "tray_win_small", randf_range(0.97, 1.05))

	_refresh_visuals()


func _on_winning_tickets_cashed(_total_amount: int, _ticket_count: int) -> void:
	if _suppress_cashed_callback:
		return
	if _stacked_tickets.is_empty() and _pending_total == 0:
		return
	_clear_ticket_stack()
	_pending_total = _sum_game_state_pending()
	_refresh_visuals()


func _sync_from_existing_pending() -> void:
	_pending_total = 0
	if not GameState.pending_vouchers.is_empty():
		for voucher: PayoutVoucher in GameState.pending_vouchers:
			if voucher != null and voucher.payout > 0:
				_pending_total += voucher.payout
				_stack_voucher(voucher, false)
	else:
		for ticket: TicketData in GameState.pending_win_tickets:
			if ticket != null and ticket.total_payout > 0:
				var fallback_v: PayoutVoucher = PayoutVoucher.from_ticket(0, ticket)
				_pending_total += fallback_v.payout
				_stack_voucher(fallback_v, false)


func _sum_game_state_pending() -> int:
	return GameState.get_pending_win_total()


func _stack_voucher(voucher: PayoutVoucher, animate: bool) -> void:
	_total_voucher_count += 1
	var stack_index: int = _stacked_tickets.size()

	# 超过视觉实体上限时不再生成新 3D 节点，仅增厚底座叠层并累计金额与总高。
	if stack_index >= MAX_VISUAL_STACK_ITEMS:
		_overflow_count += 1
		var step_h: float = TITO_STACK_STEP_Y if voucher.visual_kind == PayoutVoucher.VISUAL_TITO_SLIP else STACK_STEP_Y
		var slab_h: float = minf(float(_overflow_count) * step_h, MAX_OVERFLOW_SLAB_HEIGHT)
		if _overflow_slab != null:
			_overflow_slab.visible = true
			_overflow_slab.scale.y = slab_h
			_overflow_slab.position = Vector3(STACK_BASE_POS.x, STACK_BASE_POS.y + slab_h * 0.5, STACK_BASE_POS.z)
		if _stack_root != null:
			_stack_root.position.y = slab_h
		_stack_top_y = minf(_stack_top_y + step_h, STACK_BASE_POS.y + MAX_OVERFLOW_SLAB_HEIGHT + float(MAX_VISUAL_STACK_ITEMS) * STACK_STEP_Y)
		return

	var item_node: Node3D
	var target_pos: Vector3
	var target_rot: Vector3 = Vector3(0.0, randf_range(-0.055, 0.055), 0.0)

	match voucher.visual_kind:
		PayoutVoucher.VISUAL_CASINO_CHIP:
			var chip_count: int = _chip_count_for_payout(voucher.payout)
			item_node = _build_casino_chip_stack_mesh(voucher, chip_count)
			item_node.name = "WinCasinoChip_%d_%d" % [stack_index, voucher.voucher_id]
			# 筹码整齐叠在发光托盘右侧偏前区域，与纸质凭证形成高质感混堆
			var chip_x: float = STACK_BASE_POS.x + 0.132 + randf_range(-0.008, 0.008)
			var chip_z: float = STACK_BASE_POS.z + 0.036 + randf_range(-0.008, 0.008)
			target_pos = Vector3(chip_x, STACK_BASE_POS.y + _chip_column_height, chip_z)
			_chip_column_height += float(chip_count) * CHIP_HEIGHT
			_stack_top_y = maxf(_stack_top_y, STACK_BASE_POS.y + _chip_column_height)
			target_rot = Vector3(0.0, randf_range(-0.25, 0.25), 0.0)
		PayoutVoucher.VISUAL_TITO_SLIP:
			item_node = _build_tito_slip_mesh(voucher)
			item_node.name = "WinTitoSlip_%d_%d" % [stack_index, voucher.voucher_id]
			target_pos = Vector3(
				STACK_BASE_POS.x + randf_range(-0.014, 0.014),
				_stack_top_y + TITO_SLIP_SIZE.y * 0.5,
				STACK_BASE_POS.z + randf_range(-0.012, 0.012)
			)
			_stack_top_y += TITO_STACK_STEP_Y
			target_rot = Vector3(0.0, randf_range(-0.09, 0.09), 0.0)
		_:
			var ticket: TicketData = voucher.get_ticket_payload()
			if ticket != null:
				item_node = _build_winning_ticket_mesh(ticket, voucher.is_big_win)
				item_node.name = "WinTicket_%d_%d" % [stack_index, ticket.ticket_uid]
			else:
				item_node = _build_generic_pull_tab_voucher_mesh(voucher)
				item_node.name = "WinPullTabVoucher_%d_%d" % [stack_index, voucher.voucher_id]
			target_pos = Vector3(
				STACK_BASE_POS.x + randf_range(-0.005, 0.005),
				_stack_top_y,
				STACK_BASE_POS.z + randf_range(-0.005, 0.005)
			)
			_stack_top_y += STACK_STEP_Y

	item_node.set_meta("visual_kind", voucher.visual_kind)
	item_node.set_meta("voucher_id", voucher.voucher_id)
	item_node.set_meta("payout", voucher.payout)
	_stack_root.add_child(item_node)
	_stacked_tickets.append(item_node)

	if not animate:
		item_node.position = target_pos
		item_node.rotation = target_rot
		return

	item_node.position = target_pos + Vector3(0.0, 0.095, -0.025)
	item_node.rotation = Vector3(0.22, target_rot.y + randf_range(-0.12, 0.12), 0.0)
	var drop: Tween = item_node.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	drop.tween_property(item_node, "position", target_pos, 0.22)
	drop.parallel().tween_property(item_node, "rotation", target_rot, 0.22)


func _build_generic_pull_tab_voucher_mesh(voucher: PayoutVoucher) -> Node3D:
	var card: Node3D = Node3D.new()
	var border: MeshInstance3D = MeshInstance3D.new()
	border.name = "GoldRim"
	border.mesh = _border_mesh
	border.material_override = _jackpot_border_mat if voucher.is_big_win else _gold_border_mat
	card.add_child(border)

	var core: MeshInstance3D = MeshInstance3D.new()
	core.name = "TicketCore"
	core.mesh = _core_mesh
	core.material_override = _paper_core_mat
	card.add_child(core)

	var lbl: Label3D = Label3D.new()
	lbl.font = _font
	lbl.font_size = 42
	lbl.pixel_size = 0.00048
	lbl.position = Vector3(0.0, TICKET_CORE_THICKNESS * 0.5 + 0.0005, 0.0)
	lbl.rotation.x = -PI * 0.5
	lbl.modulate = Color("#24170a")
	lbl.text = "$%d" % voucher.payout
	card.add_child(lbl)
	return card


func _chip_count_for_payout(payout: int) -> int:
	if payout >= 500:
		return 4
	if payout >= 100:
		return 3
	if payout >= 25:
		return 2
	return 1


func _get_chip_tier_material(payout: int) -> StandardMaterial3D:
	var tier_key: String = "emerald"
	var tint: Color = Color("#1f9d60")
	if payout >= 1000:
		tier_key = "platinum"
		tint = Color("#b86bff")
	elif payout >= 500:
		tier_key = "obsidian_gold"
		tint = Color("#201c2c")
	elif payout >= 100:
		tier_key = "ruby"
		tint = Color("#c82643")
	if not _chip_tier_mats.has(tier_key):
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.albedo_color = tint
		mat.roughness = 0.34
		mat.metallic = 0.28
		mat.emission_enabled = true
		mat.emission = tint.lightened(0.22)
		mat.emission_energy_multiplier = 0.24
		_chip_tier_mats[tier_key] = mat
	return _chip_tier_mats[tier_key] as StandardMaterial3D


func _build_casino_chip_stack_mesh(voucher: PayoutVoucher, chip_count: int) -> Node3D:
	var stack: Node3D = Node3D.new()
	var body_mat: StandardMaterial3D = _get_chip_tier_material(voucher.payout)
	var accent_mat: StandardMaterial3D = _jackpot_border_mat if voucher.payout >= 500 else _chip_stripe_mat

	for i: int in range(chip_count):
		var chip: Node3D = Node3D.new()
		chip.name = "Chip_%d" % i
		chip.position = Vector3(
			randf_range(-0.0014, 0.0014),
			CHIP_HEIGHT * 0.5 + float(i) * CHIP_HEIGHT,
			randf_range(-0.0014, 0.0014)
		)
		chip.rotation.y = float(i) * 0.42
		stack.add_child(chip)

		var disc: MeshInstance3D = MeshInstance3D.new()
		disc.mesh = _chip_cyl_mesh
		disc.material_override = body_mat
		chip.add_child(disc)

		var inlay: MeshInstance3D = MeshInstance3D.new()
		inlay.mesh = _chip_inlay_mesh
		inlay.material_override = _chip_inlay_mat
		inlay.position = Vector3(0.0, 0.00025, 0.0)
		chip.add_child(inlay)

		for s: int in range(3):
			var stripe: MeshInstance3D = MeshInstance3D.new()
			stripe.mesh = _chip_stripe_mesh
			stripe.material_override = accent_mat
			stripe.rotation.y = float(s) * (PI / 3.0)
			chip.add_child(stripe)

	var top_lbl: Label3D = Label3D.new()
	top_lbl.font = _font
	top_lbl.font_size = 38
	top_lbl.pixel_size = 0.00032
	top_lbl.position = Vector3(0.0, float(chip_count) * CHIP_HEIGHT + 0.0008, 0.0)
	top_lbl.rotation.x = -PI * 0.5
	top_lbl.modulate = Color("#1b1309")
	top_lbl.text = "$%d" % voucher.payout
	stack.add_child(top_lbl)

	return stack


func _build_tito_slip_mesh(voucher: PayoutVoucher) -> Node3D:
	var slip: Node3D = Node3D.new()

	var rim: MeshInstance3D = MeshInstance3D.new()
	rim.name = "TitoGlowRim"
	rim.mesh = _tito_rim_mesh
	rim.material_override = _jackpot_border_mat if voucher.is_big_win else _gold_border_mat
	slip.add_child(rim)

	var paper: MeshInstance3D = MeshInstance3D.new()
	paper.name = "TitoPaper"
	paper.mesh = _tito_body_mesh
	paper.material_override = _tito_paper_mat
	paper.position = Vector3(0.0, 0.00035, 0.0)
	slip.add_child(paper)

	# 复用全局缓存的 TITO 基础纹理模板（含顶部红金彩带与热敏条码），避免逐张生成 12+ 几何体与多重字形光栅化。
	var face: MeshInstance3D = MeshInstance3D.new()
	face.name = "TitoTemplateFace"
	face.mesh = _tito_face_mesh
	face.material_override = _tito_face_mat
	face.position = Vector3(0.0, TITO_SLIP_SIZE.y * 0.5 + 0.00045, 0.0)
	slip.add_child(face)

	var amt_lbl: Label3D = Label3D.new()
	amt_lbl.font = _font
	amt_lbl.font_size = 48
	amt_lbl.pixel_size = 0.00035
	amt_lbl.position = Vector3(0.0, TITO_SLIP_SIZE.y * 0.5 + 0.0009, -0.004)
	amt_lbl.rotation.x = -PI * 0.5
	amt_lbl.modulate = Color("#12151f")
	amt_lbl.text = "$%d.00" % voucher.payout
	slip.add_child(amt_lbl)

	return slip


func _build_winning_ticket_mesh(ticket: TicketData, is_big: bool) -> Node3D:
	var card: Node3D = Node3D.new()
	var theme: TicketThemeData = _get_theme(ticket.theme_id)
	var is_slim: bool = ticket.theme_id == "brew_pub_joe" or ticket.theme_id == "one_nation_one_flag"

	# 轻微高亮金边底框，突出托盘中的中奖票
	var gold_border: MeshInstance3D = MeshInstance3D.new()
	gold_border.name = "GoldRim"
	gold_border.mesh = _brew_border_mesh if is_slim else _border_mesh
	gold_border.material_override = _jackpot_border_mat if is_big else _gold_border_mat
	card.add_child(gold_border)

	# 真实卡纸厚度体
	var core: MeshInstance3D = MeshInstance3D.new()
	core.name = "TicketCore"
	core.mesh = _brew_core_mesh if is_slim else _core_mesh
	core.material_override = _paper_core_mat
	card.add_child(core)

	# 按 (theme_id, payout_tier) 共享缓存中奖小票材质与贴图；首次未命中才入每帧限额串行烘焙队列。
	var face_mat: StandardMaterial3D = _get_or_bake_winning_face_material(ticket, theme)

	var face: MeshInstance3D = MeshInstance3D.new()
	face.name = "TicketFace"
	face.mesh = _brew_face_plane_mesh if is_slim else _face_plane_mesh
	face.material_override = face_mat
	face.position = Vector3(0.0, TICKET_CORE_THICKNESS * 0.5 + 0.00018, 0.0)
	card.add_child(face)

	# 还原撕开后的翻折拉片外观
	if ticket.theme_id == "karrots":
		var flap: MeshInstance3D = MeshInstance3D.new()
		flap.name = "OpenedFlap"
		flap.mesh = _karrots_flap_mesh
		flap.material_override = _karrots_flap_mat
		flap.position = Vector3(-TICKET_FACE_WIDTH * 0.5 - 0.024, TICKET_CORE_THICKNESS * 0.5 + 0.0003, 0.002)
		flap.rotation.z = -0.06
		card.add_child(flap)
	elif ticket.theme_id == "one_nation_one_flag":
		var flap: MeshInstance3D = MeshInstance3D.new()
		flap.name = "OpenedFlap"
		flap.mesh = _one_nation_flap_mesh
		flap.material_override = _karrots_flap_mat
		flap.position = Vector3(-BREW_FACE_WIDTH * 0.5 - 0.022, TICKET_CORE_THICKNESS * 0.5 + 0.0003, 0.001)
		flap.rotation.z = -0.06
		card.add_child(flap)
	elif ticket.theme_id == "brew_pub_joe":
		for idx: int in range(BrewPubJoePrint.WINDOW_COUNT):
			var z_off: float = (float(idx) - 2.0) * 0.0312
			var flap: MeshInstance3D = MeshInstance3D.new()
			flap.name = "OpenedFlap_%d" % idx
			flap.mesh = _brew_flap_mesh
			flap.material_override = _karrots_flap_mat
			flap.position = Vector3(-BREW_FACE_WIDTH * 0.5 - 0.019, TICKET_CORE_THICKNESS * 0.5 + 0.0004, z_off)
			flap.rotation.z = -0.10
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


func _resolve_win_cache_key(ticket: TicketData) -> String:
	var best_payout: int = 0
	var best_symbol: String = ""
	for w: Dictionary in ticket.windows:
		var wp: int = int(w.get("payout", 0))
		if wp > best_payout:
			best_payout = wp
			var syms: Array = w.get("symbols", [])
			if not syms.is_empty():
				best_symbol = String(syms[0])
	if best_payout <= 0:
		best_payout = maxi(ticket.total_payout, ticket.get_base_payout())
	return "%s:%s:%d" % [ticket.theme_id, best_symbol, best_payout]


func _get_or_bake_winning_face_material(ticket: TicketData, theme: TicketThemeData) -> StandardMaterial3D:
	var cache_key: String = _resolve_win_cache_key(ticket)
	if _win_face_mat_cache.has(cache_key):
		return _win_face_mat_cache[cache_key] as StandardMaterial3D

	var face_mat: StandardMaterial3D = StandardMaterial3D.new()
	face_mat.albedo_color = Color("#f6f3ec")
	face_mat.albedo_texture = _get_fallback_win_texture(theme)
	face_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	face_mat.roughness = 0.82
	face_mat.metallic_specular = 0.16
	_win_face_mat_cache[cache_key] = face_mat

	if DisplayServer.get_name() == "headless":
		return face_mat

	var is_slim_bake: bool = ticket.theme_id == "brew_pub_joe" or ticket.theme_id == "one_nation_one_flag"
	var bake_size: Vector2i = BREW_WIN_BAKE_TEX_SIZE if is_slim_bake else WIN_BAKE_TEX_SIZE
	var mat_id: int = face_mat.get_instance_id()
	var theme_id: String = ticket.theme_id
	var font_ref: SystemFont = _font
	var reg_font_ref: SystemFont = _reg_font

	Surfaces.enqueue_viewport_bake(
		self,
		bake_size,
		func() -> Control:
			if theme_id == "karrots" and ticket.windows.size() == 1:
				return KarrotsPrint.new(KarrotsPrint.Plate.RESULT, ticket, theme)
			if theme_id == "brew_pub_joe" and ticket.windows.size() == BrewPubJoePrint.WINDOW_COUNT:
				return BrewPubJoePrint.new(BrewPubJoePrint.Plate.RESULT, ticket, theme)
			if theme_id == "one_nation_one_flag" and ticket.windows.size() == 1:
				return OneNationPrint.new(OneNationPrint.Plate.RESULT, ticket, theme)
			return _WinningRevealCanvas.new(ticket, theme, font_ref, reg_font_ref),
		func(baked: ImageTexture) -> void:
			_win_face_mat_baked[cache_key] = true
			var target: StandardMaterial3D = instance_from_id(mat_id) as StandardMaterial3D
			if target != null:
				target.albedo_texture = baked,
		0,
		true
	)
	return face_mat


func _get_fallback_win_texture(theme: TicketThemeData) -> ImageTexture:
	if _fallback_win_tex_cache.has(theme.theme_id):
		return _fallback_win_tex_cache[theme.theme_id] as ImageTexture
	var img: Image = Image.create(64, 96, false, Image.FORMAT_RGB8)
	img.fill(Color("#f4efe0"))
	img.fill_rect(Rect2i(4, 4, 56, 16), theme.primary_color)
	img.fill_rect(Rect2i(8, 28, 48, 42), Color("#fff1b3"))
	img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_fallback_win_tex_cache[theme.theme_id] = tex
	return tex


func _clear_active_bakers() -> void:
	for vp: SubViewport in _active_bakers:
		if is_instance_valid(vp):
			vp.queue_free()
	_active_bakers.clear()


func _clear_ticket_stack() -> void:
	_clear_active_bakers()
	var is_headless: bool = DisplayServer.get_name() == "headless"
	for card: Node3D in _stacked_tickets:
		if is_instance_valid(card):
			if is_headless:
				_detach_headless_geometry_bases(card)
			card.queue_free()
	_stacked_tickets.clear()
	_total_voucher_count = 0
	_overflow_count = 0
	if _overflow_slab != null:
		_overflow_slab.visible = false
		_overflow_slab.scale.y = 0.001
	if _stack_root != null:
		_stack_root.position.y = 0.0
	_stack_top_y = STACK_BASE_POS.y
	_chip_column_height = 0.0


func _detach_headless_geometry_bases(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as VisualInstance3D).set_base(RID())
	for child: Node in node.get_children():
		_detach_headless_geometry_bases(child)


func _play_bills_fly_animation(amount: int, ticket_count: int, start_top_y: float) -> void:
	var is_gold_tier: bool = amount >= 200
	var is_high_green_tier: bool = amount >= 50
	var max_bills: int = 22 if is_gold_tier else (15 if is_high_green_tier else 10)
	var bill_count: int = clampi(
		maxi(ticket_count + 3, ceili(float(amount) / (16.0 if is_gold_tier else 10.0)) + 3),
		4,
		max_bills
	)
	var gold_count: int = 0
	if is_gold_tier:
		gold_count = clampi(ceili(float(amount) / 100.0) + 2, 4, bill_count / 2 + 2)
	var target_local: Vector3 = _compute_player_pocket_local_pos()

	for i: int in range(bill_count):
		var bill_tier: String = "green"
		if i >= bill_count - gold_count:
			bill_tier = "gold"
		elif is_high_green_tier and (i % 2 == 1):
			bill_tier = "high_green"
		var bill: Node3D = _build_bill_mesh(bill_tier)
		bill.name = "CashBill_%s_%d" % [bill_tier, i]
		_bills_root.add_child(bill)

		var spread_x: float = 0.055 if is_gold_tier else 0.032
		var apex_lift: float = (0.145 if bill_tier == "gold" else 0.115) + float(i) * 0.0055
		var start_pos: Vector3 = Vector3(
			STACK_BASE_POS.x + randf_range(-spread_x, spread_x),
			start_top_y + float(i) * 0.0032,
			STACK_BASE_POS.z + randf_range(-0.028, 0.028)
		)
		var pop_pos: Vector3 = start_pos + Vector3(
			randf_range(-0.085 if is_gold_tier else -0.06, 0.085 if is_gold_tier else 0.06),
			apex_lift,
			randf_range(0.02, 0.085)
		)
		var end_pos: Vector3 = target_local + Vector3(
			randf_range(-0.07, 0.07),
			randf_range(-0.03, 0.03),
			randf_range(-0.03, 0.03)
		)

		bill.position = start_pos
		bill.rotation = Vector3(0.0, randf_range(-0.25, 0.25), 0.0)
		bill.scale = Vector3.ONE * (0.62 if bill_tier == "gold" else 0.55)

		var delay: float = float(i) * (0.024 if is_gold_tier else 0.028)
		var peak_scale: float = 1.18 if bill_tier == "gold" else (1.10 if bill_tier == "high_green" else 1.06)
		var tw: Tween = bill.create_tween()
		if delay > 0.0:
			tw.tween_interval(delay)
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(bill, "position", pop_pos, 0.15)
		tw.parallel().tween_property(bill, "scale", Vector3.ONE * peak_scale, 0.15)
		tw.parallel().tween_property(
			bill,
			"rotation",
			Vector3(randf_range(-0.35, 0.35), randf_range(-0.7, 0.7), randf_range(-0.3, 0.3)),
			0.15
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


func _build_bill_mesh(bill_tier: String = "green") -> Node3D:
	var bill: Node3D = Node3D.new()
	var is_gold: bool = bill_tier == "gold"
	var is_high_green: bool = bill_tier == "high_green"

	var body: MeshInstance3D = MeshInstance3D.new()
	body.mesh = _bill_mesh
	body.material_override = _gold_bill_mat if is_gold else (_high_bill_mat if is_high_green else _bill_mat)
	bill.add_child(body)

	var frame: MeshInstance3D = MeshInstance3D.new()
	frame.mesh = _bill_frame_mesh
	frame.material_override = _gold_bill_ink_mat if is_gold else _bill_ink_mat
	frame.position = Vector3(0.0, BILL_SIZE.y * 0.5 + 0.00015, 0.0)
	bill.add_child(frame)

	var strap: MeshInstance3D = MeshInstance3D.new()
	strap.mesh = _bill_strap_mesh
	strap.material_override = _gold_bill_strap_mat if is_gold else _bill_strap_mat
	bill.add_child(strap)

	return bill


func _build_tray_visuals() -> void:
	_overflow_slab = MeshInstance3D.new()
	_overflow_slab.name = "OverflowTicketSlab"
	_overflow_slab.mesh = _overflow_slab_mesh
	_overflow_slab.material_override = _overflow_slab_mat
	_overflow_slab.position = STACK_BASE_POS
	_overflow_slab.scale = Vector3(1.0, 0.001, 1.0)
	_overflow_slab.visible = false
	add_child(_overflow_slab)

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
		rim.mesh = _geo.box(rim_specs[i][1] as Vector3, 0.0018)
		rim.material_override = _rim_mat
		rim.position = rim_specs[i][0] as Vector3
		add_child(rim)

	# 四角压框金属护角与左右低矮对位导轨（位于发光框外沿，与叠票区保持充足余量）
	var corner_cap_mesh: Mesh = _geo.box(Vector3(0.026, 0.0064, 0.026), 0.002)
	var corner_pin_mesh: Mesh = _geo.cylinder(0.0035, 0.0025)
	var rail_mesh: Mesh = _geo.chamfered_bar(Vector3(0.014, 0.0072, pad_d - 0.018), 0.014, 0.0028)
	var rail_inlay_mesh: Mesh = _geo.box(Vector3(0.0035, 0.0014, pad_d - 0.056), 0.0)
	for sx: float in [-1.0, 1.0]:
		var guide_rail: MeshInstance3D = MeshInstance3D.new()
		guide_rail.name = "TrayGuideRail_%s" % ("L" if sx < 0.0 else "R")
		guide_rail.mesh = rail_mesh
		guide_rail.material_override = _guide_steel_mat
		guide_rail.position = Vector3(sx * (pad_w * 0.5 + 0.017), pad_y + 0.0024, pad_z)
		add_child(guide_rail)
		var rail_inlay: MeshInstance3D = MeshInstance3D.new()
		rail_inlay.mesh = rail_inlay_mesh
		rail_inlay.material_override = _guide_brass_mat
		rail_inlay.position = Vector3(sx * (pad_w * 0.5 + 0.017), pad_y + 0.0062, pad_z)
		add_child(rail_inlay)
		for sz: float in [-1.0, 1.0]:
			var cx: float = sx * (pad_w * 0.5 + 0.002)
			var cz: float = pad_z + sz * (pad_d * 0.5 + 0.002)
			var cap: MeshInstance3D = MeshInstance3D.new()
			cap.mesh = corner_cap_mesh
			cap.material_override = _guide_steel_mat
			cap.position = Vector3(cx, pad_y + 0.0024, cz)
			add_child(cap)
			var pin: MeshInstance3D = MeshInstance3D.new()
			pin.mesh = corner_pin_mesh
			pin.material_override = _guide_brass_mat
			pin.position = Vector3(cx, pad_y + 0.0058, cz)
			add_child(pin)

	_tray_light = OmniLight3D.new()
	_tray_light.visible = _at_cashout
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
	_winnings_label.position = Vector3(0.0, 0.112, -0.125)
	_winnings_label.modulate = MINT_COLOR
	_winnings_label.outline_size = 10
	_winnings_label.outline_modulate = Color("#081014")
	_winnings_label.text = "WINNINGS: $0"
	add_child(_winnings_label)

	# VFD 屏内底缘动态状态光条（位于 WinningsDisplay 下方与后侧，随待兑奖状态联动变色/脉冲）
	var vfd_bar: MeshInstance3D = MeshInstance3D.new()
	vfd_bar.name = "VfdStatusBar"
	vfd_bar.mesh = _geo.box(Vector3(0.396, 0.0026, 0.003), 0.0)
	vfd_bar.material_override = _rim_mat
	vfd_bar.position = Vector3(0.0, 0.0825, -0.130)
	add_child(vfd_bar)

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

	# VIP 叠兑返利状态标识（拥有 VIP 叠兑返利卡时显示）
	_vip_label = Label3D.new()
	_vip_label.name = "VipBonusBadge"
	_vip_label.font = _font
	_vip_label.font_size = 42
	_vip_label.pixel_size = 0.00050
	_vip_label.position = Vector3(0.0, 0.169, 0.363)
	_vip_label.rotation.x = -0.52
	_vip_label.modulate = Color("#e08cff")
	_vip_label.outline_size = 10
	_vip_label.outline_modulate = Color("#16071f")
	_vip_label.text = ""
	_vip_label.visible = false
	add_child(_vip_label)

	var props: Props = Props.new()
	_vip_card = Node3D.new()
	_vip_card.name = "VipTrayInlay"
	# Chrome lip ends at z=457.5 mm. Leave clearance for the 2.65 mm back.
	_vip_card.position = Vector3(0.328, 0.057, 0.4603)
	add_child(_vip_card)
	props.build_card(_vip_card, false)
	if _vip_card.get_child_count() > 0:
		_vip_prop_root = _vip_card.get_child(0) as Node3D

	_dice_prop = Node3D.new()
	_dice_prop.name = "CashoutDiceProp"
	_dice_prop.position = Vector3(-0.558, 0.002, 0.245)
	_dice_prop.visible = false
	add_child(_dice_prop)
	_dice_prop_root = props.build_dice_set(_dice_prop, false)
	if _dice_prop_root != null:
		_dice_die1 = _dice_prop_root.get_node_or_null("DicePair/Die1") as Node3D
		_dice_die2 = _dice_prop_root.get_node_or_null("DicePair/Die2") as Node3D
		_dice_pip_gold_mat = _dice_prop_root.get_meta("pip_gold_mat", null) as StandardMaterial3D
		_dice_pip_crimson_mat = _dice_prop_root.get_meta("pip_crimson_mat", null) as StandardMaterial3D
		_dice_tray_glow_mat = _dice_prop_root.get_meta("tray_glow_mat", null) as StandardMaterial3D
		_dice_tray_aura_mat = _dice_prop_root.get_meta("tray_aura_mat", null) as StandardMaterial3D
	# 翻倍骰胜负扩散光环 + 局部灯光 + 胜/负分层粒子
	var ring_path: PackedVector3Array = PackedVector3Array()
	for ri: int in range(33):
		var a: float = TAU * float(ri) / 32.0
		ring_path.append(Vector3(cos(a) * 0.044, 0.0, sin(a) * 0.044))
	_dice_ring_mat = StandardMaterial3D.new()
	_dice_ring_mat.albedo_color = Color(0.42, 1.0, 0.66, 0.0)
	_dice_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dice_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dice_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_dice_ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_dice_ring_mesh = MeshInstance3D.new()
	_dice_ring_mesh.name = "DiceBurstRing"
	_dice_ring_mesh.mesh = _geo.tube(ring_path, 0.0026)
	_dice_ring_mesh.material_override = _dice_ring_mat
	_dice_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dice_ring_mesh.visible = false
	_dice_prop.add_child(_dice_ring_mesh)

	_dice_light = OmniLight3D.new()
	_dice_light.name = "DiceFxLight"
	_dice_light.position = Vector3(0.0, 0.082, 0.0)
	_dice_light.light_color = Color("#ffbe42")
	_dice_light.light_energy = 0.0
	_dice_light.visible = false
	_dice_light.omni_range = 0.36
	_dice_light.shadow_enabled = false
	_dice_prop.add_child(_dice_light)

	var win_p_mesh: BoxMesh = BoxMesh.new()
	win_p_mesh.size = Vector3(0.0065, 0.0065, 0.0065)
	var win_p_mat: StandardMaterial3D = StandardMaterial3D.new()
	win_p_mat.albedo_color = Color("#88ffba")
	win_p_mat.emission_enabled = true
	win_p_mat.emission = Color("#ffe055")
	win_p_mat.emission_energy_multiplier = 2.8
	win_p_mesh.material = win_p_mat
	_dice_win_particles = CPUParticles3D.new()
	_dice_win_particles.name = "DiceWinParticles"
	_dice_win_particles.position = Vector3(0.0, 0.025, 0.0)
	_dice_win_particles.mesh = win_p_mesh
	_dice_win_particles.amount = 24
	_dice_win_particles.lifetime = 0.72
	_dice_win_particles.one_shot = true
	_dice_win_particles.explosiveness = 0.78
	_dice_win_particles.emitting = false
	_dice_win_particles.visible = false
	_dice_win_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dice_win_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_dice_win_particles.emission_sphere_radius = 0.032
	_dice_win_particles.direction = Vector3(0.0, 1.0, 0.0)
	_dice_win_particles.spread = 34.0
	_dice_win_particles.gravity = Vector3(0.0, 0.10, 0.0)
	_dice_win_particles.initial_velocity_min = 0.16
	_dice_win_particles.initial_velocity_max = 0.36
	_dice_prop.add_child(_dice_win_particles)

	var lose_p_mesh: BoxMesh = BoxMesh.new()
	lose_p_mesh.size = Vector3(0.0055, 0.0055, 0.0055)
	var lose_p_mat: StandardMaterial3D = StandardMaterial3D.new()
	lose_p_mat.albedo_color = Color("#ff3b5c")
	lose_p_mat.emission_enabled = true
	lose_p_mat.emission = Color("#d91432")
	lose_p_mat.emission_energy_multiplier = 2.4
	lose_p_mesh.material = lose_p_mat
	_dice_lose_particles = CPUParticles3D.new()
	_dice_lose_particles.name = "DiceLoseParticles"
	_dice_lose_particles.position = Vector3(0.0, 0.020, 0.0)
	_dice_lose_particles.mesh = lose_p_mesh
	_dice_lose_particles.amount = 14
	_dice_lose_particles.lifetime = 0.45
	_dice_lose_particles.one_shot = true
	_dice_lose_particles.explosiveness = 0.85
	_dice_lose_particles.emitting = false
	_dice_lose_particles.visible = false
	_dice_lose_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dice_lose_particles.direction = Vector3(0.0, 0.7, 0.0)
	_dice_lose_particles.spread = 65.0
	_dice_lose_particles.gravity = Vector3(0.0, -1.2, 0.0)
	_dice_lose_particles.initial_velocity_min = 0.10
	_dice_lose_particles.initial_velocity_max = 0.22
	_dice_prop.add_child(_dice_lose_particles)


func _build_click_area() -> void:
	_click_area = Area3D.new()
	_click_area.name = "CashoutClickArea"
	_click_area.position = Vector3(0.0, 0.095, STACK_BASE_POS.z)
	_click_area.collision_layer = 1
	_click_area.collision_mask = 0
	_click_area.input_ray_pickable = false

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
	if not _at_cashout or GameState.current_station != "cashout":
		return
	if GameState.is_station_moving or GameState.is_mode_switching:
		return
	if GameState.is_vault_open or GameState.is_license_rack_open or not GameState.has_pending_vouchers():
		return
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse == null or not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	cash_out()


func _refresh_visuals() -> void:
	_click_area.input_ray_pickable = _at_cashout and GameState.has_pending_vouchers()
	if not _click_area.input_ray_pickable and _hovered:
		_hovered = false
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if _winnings_label == null:
		return
	var vip_bonus: int = GameState.get_vip_cashout_bonus(_pending_total)
	if vip_bonus > 0:
		_winnings_label.text = "WIN: $%d (+$%d)" % [_pending_total, vip_bonus]
	else:
		_winnings_label.text = "WINNINGS: $%d" % _pending_total
	# Keep long VIP amounts inside the 446 mm clear opening of the VFD.
	var pixels: float = _font.get_string_size(_winnings_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
	_winnings_label.pixel_size = minf(0.00074, 0.414 / (pixels + 20.0))
	var has_winnings: bool = _pending_total > 0
	_winnings_label.modulate = GOLD_BRIGHT if has_winnings else MINT_COLOR
	_prompt_label.visible = has_winnings
	_prompt_label.modulate = Color.WHITE if _hovered else GOLD_BRIGHT

	if _dice_prop != null:
		_dice_prop.visible = GameState.has_upgrade(Catalog.ID_CASHOUT_DICE)

	if _vip_label != null:
		var has_vip: bool = GameState.has_upgrade(Catalog.ID_VIP_CASHOUT_CARD)
		_vip_card.visible = has_vip
		_vip_label.visible = has_vip and has_winnings
		if has_vip and has_winnings:
			if vip_bonus > 0:
				_vip_label.text = "★ VIP +15%% 返利已激活 (+$%d)" % vip_bonus
				_vip_label.modulate = GOLD_BRIGHT
			else:
				var need: int = Catalog.VIP_CASHOUT_THRESHOLD - _pending_total
				_vip_label.text = "VIP 满$%d返15%%：再差 $%d" % [Catalog.VIP_CASHOUT_THRESHOLD, need]
				_vip_label.modulate = Color("#d9a3ff")

	var active_tint: Color = GOLD_COLOR if has_winnings else MINT_COLOR
	_rim_mat.albedo_color = active_tint
	_rim_mat.emission = active_tint
	_rim_mat.emission_energy_multiplier = (1.25 if has_winnings else 0.55) + (0.45 if _hovered else 0.0)
	_pad_mat.emission = active_tint
	_pad_mat.emission_energy_multiplier = (0.56 if has_winnings else 0.30) + (0.24 if _hovered else 0.0)
	_tray_light.light_color = active_tint
	_tray_light.light_energy = (0.95 if has_winnings else 0.42) + (0.25 if _hovered else 0.0)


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

	_brew_border_mesh = BoxMesh.new()
	_brew_border_mesh.size = BREW_BORDER_SIZE

	_brew_core_mesh = BoxMesh.new()
	_brew_core_mesh.size = Vector3(BREW_FACE_WIDTH, TICKET_CORE_THICKNESS, BREW_FACE_HEIGHT)

	_brew_face_plane_mesh = PlaneMesh.new()
	_brew_face_plane_mesh.size = Vector2(BREW_FACE_WIDTH, BREW_FACE_HEIGHT)

	_karrots_flap_mesh = BoxMesh.new()
	_karrots_flap_mesh.size = Vector3(0.056, 0.0006, 0.132)

	_brew_flap_mesh = BoxMesh.new()
	_brew_flap_mesh.size = Vector3(0.044, 0.0006, 0.023)

	_one_nation_flap_mesh = BoxMesh.new()
	_one_nation_flap_mesh.size = Vector3(0.050, 0.0006, 0.146)

	_strip_flap_mesh = BoxMesh.new()
	_strip_flap_mesh.size = Vector3(0.020, 0.0006, 0.018)

	_tito_rim_mesh = _geo.box(Vector3(TITO_SLIP_SIZE.x + 0.006, 0.0011, TITO_SLIP_SIZE.z + 0.006), 0.0)

	_tito_body_mesh = BoxMesh.new()
	_tito_body_mesh.size = TITO_SLIP_SIZE

	_tito_face_mesh = PlaneMesh.new()
	_tito_face_mesh.size = Vector2(TITO_SLIP_SIZE.x - 0.004, TITO_SLIP_SIZE.z - 0.004)

	_tito_header_mesh = BoxMesh.new()
	_tito_header_mesh.size = Vector3(TITO_SLIP_SIZE.x - 0.008, 0.00035, 0.016)

	_overflow_slab_mesh = BoxMesh.new()
	_overflow_slab_mesh.size = Vector3(TICKET_BORDER_SIZE.x, 1.0, TICKET_BORDER_SIZE.z)

	_chip_cyl_mesh = CylinderMesh.new()
	_chip_cyl_mesh.top_radius = CHIP_RADIUS
	_chip_cyl_mesh.bottom_radius = CHIP_RADIUS
	_chip_cyl_mesh.height = CHIP_HEIGHT
	_chip_cyl_mesh.radial_segments = 28

	_chip_inlay_mesh = CylinderMesh.new()
	_chip_inlay_mesh.top_radius = CHIP_RADIUS * 0.62
	_chip_inlay_mesh.bottom_radius = CHIP_RADIUS * 0.62
	_chip_inlay_mesh.height = CHIP_HEIGHT + 0.0003
	_chip_inlay_mesh.radial_segments = 24

	_chip_stripe_mesh = BoxMesh.new()
	_chip_stripe_mesh.size = Vector3(CHIP_RADIUS * 2.02, CHIP_HEIGHT * 0.86, 0.005)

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

	var pad_tex: ImageTexture = _surfaces.tray_alignment_pad(Vector2i(512, 384))
	_pad_mat = StandardMaterial3D.new()
	_pad_mat.albedo_color = Color("#1e404a")
	_pad_mat.albedo_texture = pad_tex
	_pad_mat.roughness = 0.46
	_pad_mat.metallic_specular = 0.32
	_pad_mat.emission_enabled = true
	_pad_mat.emission = MINT_COLOR
	_pad_mat.emission_texture = pad_tex
	_pad_mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_pad_mat.emission_energy_multiplier = 0.22

	_rim_mat = StandardMaterial3D.new()
	_rim_mat.albedo_color = MINT_COLOR
	_rim_mat.roughness = 0.30
	_rim_mat.metallic = 0.25
	_rim_mat.emission_enabled = true
	_rim_mat.emission = MINT_COLOR
	_rim_mat.emission_energy_multiplier = 0.55

	_guide_steel_mat = StandardMaterial3D.new()
	_guide_steel_mat.albedo_color = Color("#4a4f66")
	_guide_steel_mat.metallic = 0.52
	_guide_steel_mat.roughness = 0.34
	_surfaces.apply(_guide_steel_mat, &"brushed", 0.11)

	_guide_brass_mat = StandardMaterial3D.new()
	_guide_brass_mat.albedo_color = Color("#d89950")
	_guide_brass_mat.metallic = 0.60
	_guide_brass_mat.roughness = 0.30
	_surfaces.apply(_guide_brass_mat, &"brushed", 0.08)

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

	_high_bill_mat = StandardMaterial3D.new()
	_high_bill_mat.albedo_color = Color("#249e5d")
	_high_bill_mat.metallic = 0.16
	_high_bill_mat.roughness = 0.44
	_high_bill_mat.emission_enabled = true
	_high_bill_mat.emission = Color("#3ee888")
	_high_bill_mat.emission_energy_multiplier = 0.34

	_gold_bill_mat = StandardMaterial3D.new()
	_gold_bill_mat.albedo_color = GOLD_BILL_BODY
	_gold_bill_mat.metallic = 0.82
	_gold_bill_mat.roughness = 0.22
	_gold_bill_mat.emission_enabled = true
	_gold_bill_mat.emission = Color("#ffd95c")
	_gold_bill_mat.emission_energy_multiplier = 0.65

	_gold_bill_ink_mat = StandardMaterial3D.new()
	_gold_bill_ink_mat.albedo_color = GOLD_BILL_INK
	_gold_bill_ink_mat.metallic = 0.35
	_gold_bill_ink_mat.roughness = 0.48

	_gold_bill_strap_mat = StandardMaterial3D.new()
	_gold_bill_strap_mat.albedo_color = GOLD_BILL_STRAP
	_gold_bill_strap_mat.roughness = 0.38
	_gold_bill_strap_mat.emission_enabled = true
	_gold_bill_strap_mat.emission = Color("#ff4778")
	_gold_bill_strap_mat.emission_energy_multiplier = 0.45

	_tito_paper_mat = StandardMaterial3D.new()
	_tito_paper_mat.albedo_color = Color("#f4f6f4")
	_tito_paper_mat.roughness = 0.88

	_tito_face_mat = StandardMaterial3D.new()
	_tito_face_mat.albedo_color = Color.WHITE
	_tito_face_mat.albedo_texture = _surfaces.tito_slip_texture(Vector2i(256, 128))
	_tito_face_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_tito_face_mat.roughness = 0.84

	_overflow_slab_mat = StandardMaterial3D.new()
	_overflow_slab_mat.albedo_color = Color("#efe5cc")
	_overflow_slab_mat.roughness = 0.82
	_overflow_slab_mat.emission_enabled = true
	_overflow_slab_mat.emission = GOLD_COLOR
	_overflow_slab_mat.emission_energy_multiplier = 0.22

	_tito_header_mat = StandardMaterial3D.new()
	_tito_header_mat.albedo_color = Color("#6be6d0")
	_tito_header_mat.roughness = 0.42
	_tito_header_mat.emission_enabled = true
	_tito_header_mat.emission = Color("#55ffda")
	_tito_header_mat.emission_energy_multiplier = 0.25

	_tito_ink_mat = StandardMaterial3D.new()
	_tito_ink_mat.albedo_color = Color("#14171f")
	_tito_ink_mat.roughness = 0.84

	_chip_stripe_mat = StandardMaterial3D.new()
	_chip_stripe_mat.albedo_color = Color("#f7f1de")
	_chip_stripe_mat.roughness = 0.45

	_chip_inlay_mat = StandardMaterial3D.new()
	_chip_inlay_mat.albedo_color = Color("#f0d48a")
	_chip_inlay_mat.metallic = 0.62
	_chip_inlay_mat.roughness = 0.28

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
