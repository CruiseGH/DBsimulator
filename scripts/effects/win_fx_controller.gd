extends Node3D
class_name WinFxController

## 中奖视听张力反馈控制器：
## 监听 EventBus.ticket_window_opened / station_changed / game_reset，
## 统一调度普通中奖、大奖命中的音效、镜头震动、3D 补光脉冲、
## 近景比例 3D 纸屑/闪点粒子与屏幕边缘霓虹暗角闪光（无弹幕/梗文案）。

const CLOSEUP_DISTANCE: float = TicketController.CLOSEUP_DISTANCE

const COLOR_SMALL_WIN_VIGNETTE: Color = Color("#7cff9b")
const COLOR_SMALL_WIN_LIGHT: Color = Color("#b9ff9c")
const COLOR_BIG_WIN_VIGNETTE: Color = Color("#ffbe3b")
const COLOR_BIG_WIN_LIGHT: Color = Color("#ffd554")

var _fx_anchor: Node3D
var _slot_fx_anchor: Node3D
var _flash_light: OmniLight3D
var _small_sparkle_left: CPUParticles3D
var _small_sparkle_right: CPUParticles3D
var _big_confetti_left: CPUParticles3D
var _big_confetti_right: CPUParticles3D
var _big_confetti_top: CPUParticles3D
var _slot_sparkle_left: CPUParticles3D
var _slot_sparkle_right: CPUParticles3D
var _slot_confetti_left: CPUParticles3D
var _slot_confetti_right: CPUParticles3D
var _slot_confetti_top: CPUParticles3D

var _overlay_layer: CanvasLayer
var _vignette_rect: TextureRect
var _light_tween: Tween
var _vignette_tween: Tween


func _ready() -> void:
	_build_3d_fx()
	_build_screen_overlay()

	EventBus.ticket_window_opened.connect(_on_ticket_window_opened)
	EventBus.slot_spin_finished.connect(_on_slot_spin_finished)
	EventBus.blackjack_round_finished.connect(_on_blackjack_round_finished)
	EventBus.station_changed.connect(_on_station_changed)
	EventBus.game_reset.connect(_on_game_reset)


func clear_fx() -> void:
	if _light_tween != null and _light_tween.is_valid():
		_light_tween.kill()
	if _vignette_tween != null and _vignette_tween.is_valid():
		_vignette_tween.kill()

	if _flash_light != null:
		_flash_light.light_energy = 0.0
		_flash_light.visible = false

	if _vignette_rect != null:
		_vignette_rect.modulate = Color(1.0, 1.0, 1.0, 0.0)
		_vignette_rect.visible = false

	for emitter: CPUParticles3D in [
		_small_sparkle_left,
		_small_sparkle_right,
		_big_confetti_left,
		_big_confetti_right,
		_big_confetti_top,
		_slot_sparkle_left,
		_slot_sparkle_right,
		_slot_confetti_left,
		_slot_confetti_right,
		_slot_confetti_top,
	]:
		if emitter != null:
			emitter.emitting = false
			emitter.visible = false


func _on_game_reset() -> void:
	clear_fx()


func _on_station_changed(station_name: String) -> void:
	if station_name != "table" and station_name != "machine":
		clear_fx()


func _on_ticket_window_opened(
	ticket: TicketData,
	_window_index: int,
	window_payout: int,
	_is_near_miss: bool
) -> void:
	if ticket == null or window_payout <= 0:
		return

	var big_threshold: int = maxi(1, ticket.price) * 10
	if window_payout >= big_threshold:
		EventBus.sfx_requested.emit("win_big", randf_range(0.98, 1.03))
		_add_camera_trauma(0.45)
		_play_big_win_fx(ticket)
	else:
		EventBus.sfx_requested.emit("win_small", randf_range(0.98, 1.04))
		_add_camera_trauma(0.18)
		_play_small_win_fx(ticket)


func _on_slot_spin_finished(result: SlotSpinResult) -> void:
	if result == null or result.total_payout <= 0:
		return
	_align_anchor_to_slot_machine()
	if result.is_jackpot or result.total_payout >= 250:
		EventBus.sfx_requested.emit("slot_jackpot", 1.0)
		_add_camera_trauma(0.68)
		_pulse_light_jackpot(Color("#ffe56b"), 2.9)
		_pulse_vignette_jackpot(Color("#ff2e63").lerp(COLOR_BIG_WIN_VIGNETTE, 0.65), 0.72)
		_fire_slot_big_emitters(true)
	elif result.is_big_win() or result.total_payout >= 100:
		EventBus.sfx_requested.emit("slot_win_big", randf_range(0.98, 1.04))
		_add_camera_trauma(0.40)
		_pulse_light_jackpot(COLOR_BIG_WIN_LIGHT, 2.2)
		_pulse_vignette_jackpot(COLOR_BIG_WIN_VIGNETTE, 0.54)
		_fire_slot_big_emitters(false)
	else:
		EventBus.sfx_requested.emit("slot_win_small", randf_range(0.97, 1.05))
		_add_camera_trauma(0.14)
		_pulse_light(Color("#ff9f1c").lerp(COLOR_BIG_WIN_LIGHT, 0.5), 1.25, 0.04, 0.30)
		_pulse_vignette(Color("#ff2e63").lerp(COLOR_BIG_WIN_VIGNETTE, 0.55), 0.30, 0.04, 0.30)
		_fire_emitter(_slot_sparkle_left)
		_fire_emitter(_slot_sparkle_right)


func _on_blackjack_round_finished(result: BlackjackRoundResult) -> void:
	if result == null or result.total_payout <= result.total_bet:
		return
	_align_anchor_to_ticket(null)
	if result.has_natural_blackjack() or result.total_payout >= 500:
		_add_camera_trauma(0.52)
		_pulse_light_jackpot(Color("#ffe56b"), 2.8)
		_pulse_vignette_jackpot(Color("#e6294a").lerp(COLOR_BIG_WIN_VIGNETTE, 0.62), 0.64)
		_fire_emitter(_big_confetti_left)
		_fire_emitter(_big_confetti_right)
		_fire_emitter(_big_confetti_top)
		_fire_emitter(_small_sparkle_left)
		_fire_emitter(_small_sparkle_right)
	elif result.is_big_win():
		_add_camera_trauma(0.34)
		_pulse_light_jackpot(COLOR_BIG_WIN_LIGHT, 2.15)
		_pulse_vignette_jackpot(COLOR_BIG_WIN_VIGNETTE, 0.48)
		_fire_emitter(_big_confetti_left)
		_fire_emitter(_big_confetti_right)
		_fire_emitter(_big_confetti_top)
	else:
		_add_camera_trauma(0.16)
		_pulse_light(Color("#ffd54f").lerp(COLOR_SMALL_WIN_LIGHT, 0.35), 1.25, 0.04, 0.30)
		_pulse_vignette(Color("#f5b841"), 0.28, 0.04, 0.30)
		_fire_emitter(_small_sparkle_left)
		_fire_emitter(_small_sparkle_right)


func _fire_slot_big_emitters(second_wave: bool) -> void:
	_fire_emitter(_slot_confetti_left)
	_fire_emitter(_slot_confetti_right)
	_fire_emitter(_slot_confetti_top)
	_fire_emitter(_slot_sparkle_left)
	_fire_emitter(_slot_sparkle_right)
	if second_wave and DisplayServer.get_name() != "headless" and is_inside_tree():
		var wave2: Tween = create_tween()
		wave2.tween_interval(0.32)
		wave2.tween_callback(func() -> void:
			if not is_instance_valid(self):
				return
			_fire_emitter(_slot_confetti_left)
			_fire_emitter(_slot_confetti_right)
			_fire_emitter(_slot_confetti_top)
			_add_camera_trauma(0.32)
		)


## 统一分级胜利特效入口（$100+ 大奖 / $1,000+ 超级头奖多波次爆发）。
func trigger_tiered_win_fx(payout: int, play_default_sfx: bool = true) -> void:
	if payout <= 0:
		return
	_align_anchor_to_ticket(null)
	if payout >= 1000:
		if play_default_sfx:
			EventBus.sfx_requested.emit("win_big", 1.06)
		_add_camera_trauma(0.72)
		_pulse_light_jackpot(Color("#ffe56b"), 3.4)
		_pulse_vignette_jackpot(Color("#ff2e63").lerp(COLOR_BIG_WIN_VIGNETTE, 0.65), 0.78)
		_fire_emitter(_big_confetti_left)
		_fire_emitter(_big_confetti_right)
		_fire_emitter(_big_confetti_top)
		_fire_emitter(_small_sparkle_left)
		_fire_emitter(_small_sparkle_right)
		# 第二波超级头奖彩纸喷涌
		if DisplayServer.get_name() != "headless" and is_inside_tree():
			var wave2: Tween = create_tween()
			wave2.tween_interval(0.32)
			wave2.tween_callback(func() -> void:
				if not is_instance_valid(self):
					return
				_fire_emitter(_big_confetti_left)
				_fire_emitter(_big_confetti_right)
				_fire_emitter(_big_confetti_top)
				_add_camera_trauma(0.36)
			)
	elif payout >= 100:
		if play_default_sfx:
			EventBus.sfx_requested.emit("win_big", randf_range(0.98, 1.03))
		_add_camera_trauma(0.42)
		_pulse_light_jackpot(COLOR_BIG_WIN_LIGHT, 2.45)
		_pulse_vignette_jackpot(COLOR_BIG_WIN_VIGNETTE, 0.58)
		_fire_emitter(_big_confetti_left)
		_fire_emitter(_big_confetti_right)
		_fire_emitter(_big_confetti_top)
	else:
		if play_default_sfx:
			EventBus.sfx_requested.emit("win_small", randf_range(0.98, 1.04))
		_add_camera_trauma(0.16)
		_pulse_light(COLOR_SMALL_WIN_LIGHT, 1.25, 0.04, 0.30)
		_fire_emitter(_small_sparkle_left)
		_fire_emitter(_small_sparkle_right)


## 撕撕乐特写阶段改件倍率 / 补丁胶带改判胜利特效（仅在 final_payout > 0 时触发）。
func trigger_ticket_upgrade_fx(
	ticket: TicketData,
	final_payout: int,
	is_big_win: bool,
	play_default_sfx: bool = false
) -> void:
	if final_payout <= 0:
		return
	var price: int = maxi(1, ticket.price) if ticket != null else 1
	var is_super_jackpot: bool = final_payout >= 1000 or final_payout >= price * 100
	var is_big_tier: bool = is_big_win or final_payout >= 100 or final_payout >= price * 10
	_align_anchor_to_ticket(ticket)
	if is_super_jackpot:
		if play_default_sfx:
			EventBus.sfx_requested.emit("win_big", 1.06)
		_add_camera_trauma(0.68)
		_pulse_light_jackpot(Color("#ffe56b"), 3.2)
		_pulse_vignette_jackpot(Color("#ff2e63").lerp(COLOR_BIG_WIN_VIGNETTE, 0.65), 0.74)
		_fire_emitter(_big_confetti_left)
		_fire_emitter(_big_confetti_right)
		_fire_emitter(_big_confetti_top)
		_fire_emitter(_small_sparkle_left)
		_fire_emitter(_small_sparkle_right)
		if DisplayServer.get_name() != "headless" and is_inside_tree():
			var wave2: Tween = create_tween()
			wave2.tween_interval(0.30)
			wave2.tween_callback(func() -> void:
				if not is_instance_valid(self):
					return
				_fire_emitter(_big_confetti_left)
				_fire_emitter(_big_confetti_right)
				_fire_emitter(_big_confetti_top)
				_add_camera_trauma(0.32)
			)
	elif is_big_tier:
		if play_default_sfx:
			EventBus.sfx_requested.emit("win_big", randf_range(0.98, 1.04))
		_add_camera_trauma(0.45)
		_play_big_win_fx(ticket)
	else:
		if play_default_sfx:
			EventBus.sfx_requested.emit("win_small", randf_range(1.00, 1.06))
		_add_camera_trauma(0.22)
		_play_small_win_fx(ticket)


func _align_anchor_to_slot_machine() -> void:
	if _fx_anchor == null:
		return
	var root: Node = get_parent()
	if root != null:
		var marker: Node3D = root.get_node_or_null("MachineMarker") as Node3D
		if marker != null:
			var mx: Transform3D = marker.global_transform
			var origin: Vector3 = mx.origin - mx.basis.z * 0.42 + mx.basis.y * 0.02
			_fx_anchor.global_transform = Transform3D(mx.basis.orthonormalized(), origin)
			return
	_fx_anchor.global_transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.22, 0.58))


func _play_small_win_fx(ticket: TicketData) -> void:
	_align_anchor_to_ticket(ticket)
	var warm_emerald: Color = COLOR_SMALL_WIN_LIGHT.lerp(Color("#ffe07d"), 0.42)
	_pulse_light(warm_emerald, 1.25, 0.04, 0.32)
	_pulse_vignette(COLOR_SMALL_WIN_VIGNETTE.lerp(COLOR_BIG_WIN_VIGNETTE, 0.35), 0.32, 0.045, 0.34)
	_fire_emitter(_small_sparkle_left)
	_fire_emitter(_small_sparkle_right)


func _play_big_win_fx(ticket: TicketData) -> void:
	_align_anchor_to_ticket(ticket)
	_pulse_light_jackpot(COLOR_BIG_WIN_LIGHT, 2.45)
	_pulse_vignette_jackpot(COLOR_BIG_WIN_VIGNETTE, 0.58)
	_fire_emitter(_big_confetti_left)
	_fire_emitter(_big_confetti_right)
	_fire_emitter(_big_confetti_top)


func _fire_emitter(emitter: CPUParticles3D) -> void:
	if emitter == null:
		return
	emitter.visible = true
	emitter.restart()
	emitter.emitting = true


func _pulse_light(color: Color, peak_energy: float, rise_time: float, fade_time: float) -> void:
	if _flash_light == null:
		return
	if _light_tween != null and _light_tween.is_valid():
		_light_tween.kill()
	_flash_light.light_color = color
	_flash_light.light_energy = 0.0
	_flash_light.visible = true

	_light_tween = create_tween()
	_light_tween.tween_property(_flash_light, "light_energy", peak_energy, rise_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_light_tween.tween_property(_flash_light, "light_energy", 0.0, fade_time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_light_tween.tween_callback(func() -> void:
		if is_instance_valid(_flash_light):
			_flash_light.visible = false
	)


func _pulse_light_jackpot(color: Color, peak_energy: float) -> void:
	if _flash_light == null:
		return
	if _light_tween != null and _light_tween.is_valid():
		_light_tween.kill()
	_flash_light.light_color = color
	_flash_light.light_energy = 0.0
	_flash_light.visible = true

	_light_tween = create_tween()
	_light_tween.tween_property(_flash_light, "light_energy", peak_energy, 0.04).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_light_tween.tween_property(_flash_light, "light_energy", peak_energy * 0.58, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_light_tween.tween_property(_flash_light, "light_energy", peak_energy * 0.85, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_light_tween.tween_property(_flash_light, "light_energy", 0.0, 0.48).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_light_tween.tween_callback(func() -> void:
		if is_instance_valid(_flash_light):
			_flash_light.visible = false
	)


func _pulse_vignette(tint: Color, peak_alpha: float, rise_time: float, fade_time: float) -> void:
	if _vignette_rect == null:
		return
	if _vignette_tween != null and _vignette_tween.is_valid():
		_vignette_tween.kill()
	_vignette_rect.visible = true
	_vignette_rect.modulate = Color(tint.r, tint.g, tint.b, 0.0)

	_vignette_tween = create_tween()
	_vignette_tween.tween_property(_vignette_rect, "modulate:a", peak_alpha, rise_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_vignette_tween.tween_property(_vignette_rect, "modulate:a", 0.0, fade_time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_vignette_tween.tween_callback(func() -> void:
		if is_instance_valid(_vignette_rect):
			_vignette_rect.visible = false
	)


func _pulse_vignette_jackpot(tint: Color, peak_alpha: float) -> void:
	if _vignette_rect == null:
		return
	if _vignette_tween != null and _vignette_tween.is_valid():
		_vignette_tween.kill()
	_vignette_rect.visible = true
	_vignette_rect.modulate = Color(tint.r, tint.g, tint.b, 0.0)

	_vignette_tween = create_tween()
	_vignette_tween.tween_property(_vignette_rect, "modulate:a", peak_alpha, 0.045).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_vignette_tween.tween_property(_vignette_rect, "modulate:a", peak_alpha * 0.68, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_vignette_tween.tween_property(_vignette_rect, "modulate:a", peak_alpha * 0.88, 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_vignette_tween.tween_property(_vignette_rect, "modulate:a", 0.0, 0.56).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_vignette_tween.tween_callback(func() -> void:
		if is_instance_valid(_vignette_rect):
			_vignette_rect.visible = false
	)


func _align_anchor_to_ticket(ticket: TicketData) -> void:
	if _fx_anchor == null:
		return
	var target_xform: Transform3D = _resolve_ticket_world_transform(ticket)
	_fx_anchor.global_transform = target_xform


func _resolve_ticket_world_transform(ticket: TicketData) -> Transform3D:
	var root: Node = get_parent()
	if root != null:
		var controller: Node = root.get_node_or_null("TearTableRoot/TableBay/ActiveTableModule/PullTabTableModule/TicketController")
		if controller == null:
			controller = root.get_node_or_null("TearTableRoot/TicketController")
		if controller != null:
			if ticket != null:
				var named_ticket: Node3D = controller.get_node_or_null("ActiveTicket_%d" % ticket.ticket_uid) as Node3D
				if named_ticket != null and named_ticket.is_inside_tree():
					return named_ticket.global_transform
			for child: Node in controller.get_children():
				if child is Ticket3D and (child as Node3D).is_inside_tree():
					return (child as Node3D).global_transform
	# 主场景在子节点就绪后才移动桌面和镜头标记，回退位置必须按触发时的视轴计算。
	var marker_xform: Transform3D = Transform3D(
		Basis(
			Vector3(1.0, 0.0, 0.0),
			Vector3(0.0, 0.497571, -0.867423),
			Vector3(0.0, 0.867423, 0.497571)
		),
		Vector3(-1.57, 1.72, 1.16)
	)
	if root != null:
		var marker: Node3D = root.get_node_or_null("TableMarker") as Node3D
		if marker != null:
			marker_xform = marker.global_transform
	var view_basis: Basis = marker_xform.basis.orthonormalized()
	return Transform3D(view_basis, marker_xform.origin - view_basis.z * CLOSEUP_DISTANCE)


func _build_3d_fx() -> void:
	_fx_anchor = Node3D.new()
	_fx_anchor.name = "TicketFxAnchor"
	add_child(_fx_anchor)

	_flash_light = OmniLight3D.new()
	_flash_light.name = "WinFlashLight"
	_flash_light.position = Vector3(0.0, 0.04, 0.14)
	_flash_light.omni_range = 0.85
	_flash_light.light_energy = 0.0
	_flash_light.shadow_enabled = false
	_flash_light.visible = false
	_fx_anchor.add_child(_flash_light)

	# 普通中奖：两侧轻盈金色闪点粒子（避开票面正中文字）。
	var sparkle_mesh: QuadMesh = _make_particle_quad(Vector2(0.0044, 0.0044))
	var sparkle_colors: Gradient = _make_gradient([
		[0.0, Color("#fff8c2")],
		[0.45, Color("#ffd859")],
		[0.78, Color("#8affaa")],
		[1.0, Color("#ffe885")],
	])
	var fade_ramp: Gradient = _make_gradient([
		[0.0, Color(1.0, 1.0, 1.0, 1.0)],
		[0.72, Color(1.0, 1.0, 1.0, 0.95)],
		[1.0, Color(1.0, 1.0, 1.0, 0.0)],
	])

	_small_sparkle_left = _make_emitter(
		"SmallWinSparklesLeft",
		sparkle_mesh,
		10,
		0.58,
		Vector3(-0.052, 0.006, -0.004),
		Vector3(0.005, 0.042, 0.005),
		Vector3(-0.82, 0.58, -0.14),
		36.0,
		0.28,
		0.56,
		Vector3(0.0, -1.25, 0.0),
		0.78,
		1.25,
		sparkle_colors,
		fade_ramp
	)
	_small_sparkle_right = _make_emitter(
		"SmallWinSparklesRight",
		sparkle_mesh,
		10,
		0.58,
		Vector3(0.052, 0.006, -0.004),
		Vector3(0.005, 0.042, 0.005),
		Vector3(0.82, 0.58, -0.14),
		36.0,
		0.28,
		0.56,
		Vector3(0.0, -1.25, 0.0),
		0.78,
		1.25,
		sparkle_colors,
		fade_ramp
	)

	# 大奖命中：近景 0.20m 比例双面彩金纸屑（单片 0.004m–0.008m，初速 0.35–0.90 m/s，重力 -1.5 m/s²），
	# 从票面左右与顶部向四周及上方喷涌，绝不遮挡中央票面文字。
	var confetti_mesh: QuadMesh = _make_particle_quad(Vector2(0.0062, 0.0044))
	var confetti_colors: Gradient = _make_gradient([
		[0.0, Color("#ffd53d")],
		[0.25, Color("#fff2a6")],
		[0.50, Color("#ffaa2b")],
		[0.74, Color("#ff79c6")],
		[0.88, Color("#7cffb2")],
		[1.0, Color("#ffe36e")],
	])

	_big_confetti_left = _make_emitter(
		"BigWinConfettiLeft",
		confetti_mesh,
		28,
		1.15,
		Vector3(-0.054, 0.012, -0.006),
		Vector3(0.006, 0.048, 0.006),
		Vector3(-0.78, 0.72, -0.18),
		38.0,
		0.35,
		0.90,
		Vector3(0.0, -1.5, 0.0),
		0.68,
		1.28,
		confetti_colors,
		fade_ramp
	)
	_big_confetti_right = _make_emitter(
		"BigWinConfettiRight",
		confetti_mesh,
		28,
		1.15,
		Vector3(0.054, 0.012, -0.006),
		Vector3(0.006, 0.048, 0.006),
		Vector3(0.78, 0.72, -0.18),
		38.0,
		0.35,
		0.90,
		Vector3(0.0, -1.5, 0.0),
		0.68,
		1.28,
		confetti_colors,
		fade_ramp
	)
	_big_confetti_top = _make_emitter(
		"BigWinConfettiTop",
		confetti_mesh,
		20,
		1.10,
		Vector3(0.0, 0.072, -0.006),
		Vector3(0.040, 0.005, 0.006),
		Vector3(0.0, 0.96, -0.22),
		42.0,
		0.38,
		0.86,
		Vector3(0.0, -1.5, 0.0),
		0.68,
		1.28,
		confetti_colors,
		fade_ramp
	)

	# 老虎机中远景比例庆祝粒子（锚定在机柜左右立柱与冠顶两侧向外喷涌，极具量感且绝不糊住 3×3 滚筒）
	_slot_fx_anchor = Node3D.new()
	_slot_fx_anchor.name = "SlotCabinetFxAnchor"
	_slot_fx_anchor.position = Vector3(0.0, 0.0, 0.0)
	add_child(_slot_fx_anchor)

	var slot_sparkle_mesh: QuadMesh = _make_particle_quad(Vector2(0.018, 0.018))
	var slot_confetti_mesh: QuadMesh = _make_particle_quad(Vector2(0.026, 0.017))
	var slot_colors: Gradient = _make_gradient([
		[0.0, Color("#ffd84d")],
		[0.24, Color("#ff3b72")],
		[0.50, Color("#ffae2b")],
		[0.74, Color("#4bf0ff")],
		[1.0, Color("#fff2a8")],
	])

	_slot_sparkle_left = _make_emitter_on(
		_slot_fx_anchor, "SlotSmallSparklesLeft", slot_sparkle_mesh,
		18, 0.82, Vector3(-0.62, 1.40, 0.50), Vector3(0.03, 0.24, 0.03),
		Vector3(-0.85, 0.62, 0.22), 34.0, 0.85, 1.75, Vector3(0.0, -2.4, 0.0),
		0.80, 1.35, sparkle_colors, fade_ramp
	)
	_slot_sparkle_right = _make_emitter_on(
		_slot_fx_anchor, "SlotSmallSparklesRight", slot_sparkle_mesh,
		18, 0.82, Vector3(0.62, 1.40, 0.50), Vector3(0.03, 0.24, 0.03),
		Vector3(0.85, 0.62, 0.22), 34.0, 0.85, 1.75, Vector3(0.0, -2.4, 0.0),
		0.80, 1.35, sparkle_colors, fade_ramp
	)
	_slot_confetti_left = _make_emitter_on(
		_slot_fx_anchor, "SlotBigConfettiLeft", slot_confetti_mesh,
		34, 1.35, Vector3(-0.64, 1.48, 0.52), Vector3(0.04, 0.30, 0.04),
		Vector3(-0.82, 0.85, 0.28), 36.0, 1.15, 2.35, Vector3(0.0, -2.6, 0.0),
		0.75, 1.35, slot_colors, fade_ramp
	)
	_slot_confetti_right = _make_emitter_on(
		_slot_fx_anchor, "SlotBigConfettiRight", slot_confetti_mesh,
		34, 1.35, Vector3(0.64, 1.48, 0.52), Vector3(0.04, 0.30, 0.04),
		Vector3(0.82, 0.85, 0.28), 36.0, 1.15, 2.35, Vector3(0.0, -2.6, 0.0),
		0.75, 1.35, slot_colors, fade_ramp
	)
	_slot_confetti_top = _make_emitter_on(
		_slot_fx_anchor, "SlotBigConfettiTop", slot_confetti_mesh,
		28, 1.30, Vector3(0.0, 2.02, 0.44), Vector3(0.46, 0.03, 0.04),
		Vector3(0.0, 0.92, 0.32), 48.0, 0.95, 2.05, Vector3(0.0, -2.5, 0.0),
		0.75, 1.35, slot_colors, fade_ramp
	)


func _make_particle_quad(quad_size: Vector2) -> QuadMesh:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color.WHITE

	var mesh: QuadMesh = QuadMesh.new()
	mesh.size = quad_size
	mesh.material = mat
	return mesh


func _make_emitter(
	node_name: String,
	particle_mesh: Mesh,
	amount: int,
	lifetime: float,
	local_pos: Vector3,
	box_extents: Vector3,
	emit_dir: Vector3,
	spread_deg: float,
	vel_min: float,
	vel_max: float,
	gravity_vec: Vector3,
	scale_min: float,
	scale_max: float,
	initial_colors: Gradient,
	alpha_ramp: Gradient
) -> CPUParticles3D:
	return _make_emitter_on(
		_fx_anchor, node_name, particle_mesh, amount, lifetime, local_pos, box_extents,
		emit_dir, spread_deg, vel_min, vel_max, gravity_vec, scale_min, scale_max,
		initial_colors, alpha_ramp
	)


func _make_emitter_on(
	parent_node: Node3D,
	node_name: String,
	particle_mesh: Mesh,
	amount: int,
	lifetime: float,
	local_pos: Vector3,
	box_extents: Vector3,
	emit_dir: Vector3,
	spread_deg: float,
	vel_min: float,
	vel_max: float,
	gravity_vec: Vector3,
	scale_min: float,
	scale_max: float,
	initial_colors: Gradient,
	alpha_ramp: Gradient
) -> CPUParticles3D:
	var emitter: CPUParticles3D = CPUParticles3D.new()
	emitter.name = node_name
	emitter.position = local_pos
	emitter.mesh = particle_mesh
	emitter.amount = amount
	emitter.lifetime = lifetime
	emitter.one_shot = true
	emitter.explosiveness = 0.90
	emitter.randomness = 0.25
	emitter.local_coords = false
	emitter.emitting = false
	emitter.visible = false
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	emitter.emission_box_extents = box_extents
	emitter.direction = emit_dir.normalized()
	emitter.spread = spread_deg
	emitter.gravity = gravity_vec
	emitter.initial_velocity_min = vel_min
	emitter.initial_velocity_max = vel_max
	emitter.damping_min = 0.45
	emitter.damping_max = 0.85
	emitter.particle_flag_rotate_y = true
	emitter.angle_min = -180.0
	emitter.angle_max = 180.0
	emitter.angular_velocity_min = -320.0
	emitter.angular_velocity_max = 320.0
	emitter.scale_amount_min = scale_min
	emitter.scale_amount_max = scale_max
	emitter.color_initial_ramp = initial_colors
	emitter.color_ramp = alpha_ramp

	parent_node.add_child(emitter)
	return emitter


func _make_gradient(stops: Array[Array]) -> Gradient:
	var grad: Gradient = Gradient.new()
	var offsets: PackedFloat32Array = PackedFloat32Array()
	var colors: PackedColorArray = PackedColorArray()
	for stop: Array in stops:
		offsets.append(float(stop[0]))
		colors.append(stop[1] as Color)
	grad.offsets = offsets
	grad.colors = colors
	return grad


func _build_screen_overlay() -> void:
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.name = "WinFxOverlay"
	_overlay_layer.layer = 9
	add_child(_overlay_layer)

	_vignette_rect = TextureRect.new()
	_vignette_rect.name = "EdgeVignetteFlash"
	_vignette_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette_rect.texture = _create_vignette_texture()
	_vignette_rect.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_vignette_rect.visible = false
	_overlay_layer.add_child(_vignette_rect)


func _create_vignette_texture() -> ImageTexture:
	var w: int = 128
	var h: int = 72
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y: int in range(h):
		var ny: float = (float(y) / float(h - 1)) * 2.0 - 1.0
		for x: int in range(w):
			var nx: float = (float(x) / float(w - 1)) * 2.0 - 1.0
			var radial: float = Vector2(nx, ny).length()
			var edge_box: float = maxf(absf(nx), absf(ny))
			var blend_dist: float = lerpf(radial, edge_box, 0.52)
			# 保持屏幕中央 58% 区域完全通透，仅在边缘形成柔和霓虹闪影。
			var alpha: float = smoothstep(0.58, 1.18, blend_dist)
			alpha = clampf(pow(alpha, 1.35), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	return ImageTexture.create_from_image(img)


func _add_camera_trauma(amount: float) -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var cam: Camera3D = vp.get_camera_3d()
	if cam is StationCamera:
		(cam as StationCamera).add_trauma(amount)
