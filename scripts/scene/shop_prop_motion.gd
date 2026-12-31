extends RefCounted
class_name ShopPropMotion

## Deterministic motion sampler and restrained physical feedback driver for black-market shop props.
## - Shelf showcase (`sample_shelf_idle`): continuous electromechanical idle loop with smooth hover
##   intensification matching the slot-machine prop style (zero floating text, flecks, or phantom props).
## - Live tabletop/machine triggers (`sample_motion` / `policy_pose` / `bill_reward` / `swirl`):
##   crisp physical trigger motion with soft radial/wire pulse rings (zero 3D text or particle bursts).
## All prop animations operate strictly in millimetre child hierarchies under each prop root
## and never overwrite the metre-space root.position.

const MAGNET_CONTACT: float = 0.515
const GLINT_WIDTH: float = 54.0
const SEAL_SHELF_INK_TILT: float = 0.16
const BILL_NOTE_LEN: float = 72.0
const TAPE_PATCH_LEN: float = 44.0
const TAPE_REST_EXPOSE: float = 24.0
const BJ_LAMP_RATIO: float = 0.8


static func set_blade_glint(
	mat: StandardMaterial3D,
	phase: float,
	strength: float,
	tint: Color = Color(1.0, 0.94, 0.74)
) -> void:
	mat.uv1_offset.x = 0.5 - lerpf(-26.0, 140.0, phase) / GLINT_WIDTH
	mat.albedo_color = Color(tint.r, tint.g, tint.b, sin(phase * PI) * strength)


static func cap_height(tilt: float) -> float:
	# Cylinder support including the knurled teeth. Both poles end at 150.6.
	return 150.6 + 2.6 * absf(cos(tilt)) + 16.32 * absf(sin(tilt))


static func hide_transients(root: Node3D) -> void:
	if root.has_meta("sweep_mat"):
		(root.get_meta("sweep_mat") as ShaderMaterial).set_shader_parameter(&"sweep_strength", 0.0)
	var parts: Array = root.get_meta("transients", []) as Array
	for part: Node3D in parts:
		if part != null:
			part.hide()


static func apply_transient_fade(root: Node3D, fade: float) -> void:
	var f: float = clampf(fade, 0.0, 1.0)
	if f >= 0.999:
		return
	if f <= 0.001:
		hide_transients(root)
		return
	if root.has_meta("sweep_mat"):
		var sheet: ShaderMaterial = root.get_meta("sweep_mat") as ShaderMaterial
		sheet.set_shader_parameter(&"sweep_strength", f * float(sheet.get_shader_parameter(&"sweep_strength")))
	var parts: Array = root.get_meta("transients", []) as Array
	for part: Node3D in parts:
		if part == null or not part.visible:
			continue
		match part.name:
			&"Feedback":
				if part.has_meta("pulse_mat"):
					(part.get_meta("pulse_mat") as StandardMaterial3D).albedo_color.a *= f
			&"FieldPulse", &"UvSpot":
				var fp: MeshInstance3D = part as MeshInstance3D
				if fp != null and fp.material_override is StandardMaterial3D:
					(fp.material_override as StandardMaterial3D).albedo_color.a *= f
			&"ScanEdge":
				part.scale = Vector3(1.0, maxf(0.01, f), 1.0)
			&"UvScanBeam":
				if root.has_meta("uv_scan_mat"):
					_mat(root, &"uv_scan_mat").albedo_color.a *= f


static func live_phase(remaining: float, duration: float) -> float:
	if remaining <= 0.0 or DisplayServer.get_name() == "headless":
		return 0.0
	return clampf(1.0 - remaining / duration, 0.0, 1.0)


## Continuous shelf-showcase motion aligned with slot-machine props:
## gentle electromechanical cycle at idle, seamlessly accelerating and widening stroke on hover.
static func sample_shelf_idle(root: Node3D, cycle: float, clock: float, hover_blend: float) -> void:
	if root == null:
		return
	var hb: float = clampf(hover_blend, 0.0, 1.0)
	var idle_wave: float = 0.5 + 0.5 * sin(clock * 2.1)
	match root.name:
		&"VipCard":
			_card_shelf_pose(root, cycle, idle_wave, hb)
		&"SealSet":
			_stamp_shelf_pose(root, cycle, idle_wave, hb)
		&"LetterOpener":
			_cut_shelf_pose(root, cycle, idle_wave, hb)
		&"NearMissTapeDispenser":
			_tape_shelf_pose(root, cycle, idle_wave, hb)
		&"ColdStreakPolicy":
			_policy_shelf_pose(root, cycle, clock, hb)
		&"BillValidator":
			_bill_shelf_pose(root, cycle, idle_wave, hb)
		&"LuckyMagnetLv1", &"LuckyMagnetLv2":
			_magnet_shelf_pose(root, cycle, idle_wave, hb)
		&"ReinforcedBowl":
			_bowl_shelf_pose(root, cycle, idle_wave, hb)
		&"BjUVLamp", &"BjCardCounter", &"BjSleeveSwap", &"BjGoldenChip", &"BjMagneticShoeLv1", &"BjMagneticShoeLv2":
			_bj_pose(root, 0.0, cycle, true, hb)


static func sample_motion(root: Node3D, phase: float, clock: float = 0.0, crit: bool = false, ready: bool = false) -> void:
	var shelf: bool = bool(root.get_meta("shelf"))
	var p: float = phase if phase < 1.0 else 0.0
	var idle: float = 0.5 + 0.5 * sin(clock * 2.1)
	match root.name:
		&"VipCard":
			_card_pose(root, p, idle, shelf, ready)
		&"SealSet":
			_stamp_pose(root, p, idle, shelf)
		&"LetterOpener":
			_cut_pose(root, p, idle, shelf)
		&"NearMissTapeDispenser":
			_tape_pose(root, p, idle, shelf, crit)
		&"ColdStreakPolicy":
			var charge: float = minf(p / 0.50, 1.0)
			var count: int = int(10 * pow(charge, 1.55)) if p < 0.755 else 0
			policy_pose(root, count, clampf((p - 0.535) / 0.36, 0.0, 1.0), clock, not shelf)
		&"BillValidator":
			_bill_pose(root, p, idle)
		&"LuckyMagnetLv1", &"LuckyMagnetLv2":
			_magnet_pose(root, p, idle)
		&"ReinforcedBowl":
			_bowl_pose(root, p, idle)
		&"BjUVLamp", &"BjCardCounter", &"BjSleeveSwap", &"BjGoldenChip", &"BjMagneticShoeLv1", &"BjMagneticShoeLv2":
			_bj_pose(root, p, clock, shelf, 0.0)


static func policy_pose(root: Node3D, count: int, claim: float, clock: float, live: bool = false, partial: float = 0.0) -> void:
	var board: Node3D = root.get_node(^"ContractBoard") as Node3D
	var wax: Node3D = board.get_node(^"WaxSeal") as Node3D
	var pulse: float = 0.5 + 0.5 * sin(clock * (2.0 + float(count)))
	var pressure: float = clampf((float(count) - 4.0) / 6.0, 0.0, 1.0)
	var full: float = 1.0 if count == 10 else 0.0
	var flash: float = _window(claim, 0.0, 0.065, 0.21, 0.60)
	var cold: Color = Color("558cce")
	var gold: Color = Color("ffcf42")
	var heat: Color = cold.lerp(Color("ffac29"), minf(float(count) / 4.0, 1.0)).lerp(Color("ff3724"), pressure)
	_light(_mat(root, &"frame_glow_mat"), heat.lerp(gold, flash), 0.22 + float(count) * 0.053 + pulse * 0.13 + full * 0.95 + flash)
	var ticks: Array = root.get_meta("tier_tick_mats") as Array
	for i: int in range(10):
		var tint: Color = cold if i < 3 else (Color("ffa222") if i < 6 else Color("ff3423"))
		var fraction: float = 1.0 if i < count else (partial if i == count else 0.0)
		_light(ticks[i] as StandardMaterial3D, Color("30455a").lerp(tint.lerp(gold, flash), fraction), 0.09 + fraction * (1.0 + flash))
	board.position.x = sin(68.0 * clock) * pressure * (0.13 if live else 0.35)
	wax.scale = Vector3.ONE * (1.0 + pressure * pulse * 0.04 + full * 0.055 + flash * 0.08)
	var wax_mat: StandardMaterial3D = _mat(root, &"wax_red_mat")
	wax_mat.emission = Color("d81e2c").lerp(gold, flash)
	wax_mat.emission_energy_multiplier = 0.07 + pressure * pulse * 0.45 + flash * 1.05
	_mat(root, &"wax_emblem_mat").emission_energy_multiplier = 0.12 + pressure * 0.4 + flash
	_mat(root, &"wax_halo_mat").albedo_color = Color(Color("ff4320").lerp(gold, flash), pressure * (0.22 + pulse * 0.5) + flash * 0.25)
	(wax.get_node(^"WaxSealHalo") as Node3D).scale = Vector3.ONE * (1.43 - 0.35 * pulse * pressure)
	var sheet: ShaderMaterial = root.get_meta("sweep_mat") as ShaderMaterial
	var u: float = clampf(claim / 0.60, 0.0, 1.0)
	sheet.set_shader_parameter(&"sweep_position", u)
	sheet.set_shader_parameter(&"sweep_strength", _window(u, 0.0, 0.14, 0.86, 1.0))
	var fx: Node3D = root.get_meta("feedback_node") as Node3D
	fx.position = board.transform * (wax.position + Vector3.BACK * 19.0)
	_burst(root, claim, gold)


static func swirl(parent: Node3D, p: float, shelf: bool) -> void:
	# Keep phantom paper scraps permanently hidden; tabletop claim uses only the soft pulse ring.
	var scraps: Node3D = (parent.get_meta("scraps_node") as Node3D) if parent.has_meta("scraps_node") else (parent.get_node_or_null(^"Scraps") as Node3D)
	if scraps != null:
		scraps.visible = false
	if not shelf and parent.has_meta("feedback_node"):
		var payout: float = smoothstep(0.4, 0.98, p)
		_burst(parent, payout, Color("ffdc42"))


static func bill_reward(rig: Node3D, phase: float) -> void:
	_burst(rig, smoothstep(0.51, 0.99, phase), Color("ffcd39"))


## Soft radial/wire pulse ring only (no 3D floating text badges and no fleck bursts).
static func _burst(root: Node3D, u: float, color: Color) -> void:
	if not root.has_meta("feedback_node"):
		return
	var fx: Node3D = root.get_meta("feedback_node") as Node3D
	if u <= 0.0001 and bool(fx.get_meta("at_rest")):
		fx.visible = false
		return
	var active: bool = u > 0.0001 and u < 0.9999
	fx.set_meta("at_rest", not active)
	fx.visible = active
	if fx.has_meta("award_label"):
		(fx.get_meta("award_label") as Label3D).visible = false
	var flecks_parent: Node3D = fx.get_node_or_null(^"Flecks") as Node3D
	if flecks_parent != null:
		flecks_parent.visible = false
	if not active:
		return

	var cfg: Dictionary = fx.get_meta("burst_cfg") as Dictionary
	var flat: bool = bool(cfg.get("flat", false))
	var ring_range: Vector2 = cfg.get("ring_range", Vector2(0.45, 0.74)) as Vector2

	var pulse: MeshInstance3D = fx.get_meta("pulse_node") as MeshInstance3D
	var size: float = ring_range.x + ring_range.y * u
	pulse.scale = Vector3(size, size, 1.0)
	pulse.rotation.x = -PI / 2.0 if flat else 0.0
	var env: float = sin(PI * clampf(u, 0.0, 1.0)) * (1.0 - 0.35 * u)
	(fx.get_meta("pulse_mat") as StandardMaterial3D).albedo_color = Color(color, env * 0.78)


static func _hide_feedback(root: Node3D) -> void:
	if root.has_meta("feedback_node"):
		var fx: Node3D = root.get_meta("feedback_node") as Node3D
		fx.visible = false
		fx.set_meta("at_rest", true)
		if fx.has_meta("award_label"):
			(fx.get_meta("award_label") as Label3D).visible = false
		var flecks_parent: Node3D = fx.get_node_or_null(^"Flecks") as Node3D
		if flecks_parent != null:
			flecks_parent.visible = false


static func _window(p: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, p) - smoothstep(c, d, p)


static func _mat(root: Node3D, key: StringName) -> StandardMaterial3D:
	return root.get_meta(key) as StandardMaterial3D


static func _light(mat: StandardMaterial3D, tint: Color, energy: float) -> void:
	mat.albedo_color = tint
	mat.emission = tint
	mat.emission_energy_multiplier = energy


#region 黑市 21 点
static func _bj_pose(root: Node3D, p: float, clock: float, shelf: bool, hover: float) -> void:
	var wave: float = 0.5 + 0.5 * sin(clock * 2.1)
	match root.name:
		&"BjUVLamp":
			_bj_lamp_pose(root, p, wave, shelf, hover)
		&"BjCardCounter":
			update_bj_meter(root, p, clock, hover)
		&"BjSleeveSwap":
			var rig: Node3D = root.get_node_or_null(^"Cradle") as Node3D
			if rig == null:
				rig = root
			var snap: float = _window(p, 0.0, 0.115, 0.28, 0.72)
			var stroke: float = wave * (7.0 + hover * 5.0) if shelf else (38.0 if rig != root else 35.0) * snap
			(rig.get_node(^"Slide") as Node3D).position.y = stroke
			(rig.get_node(^"Springs") as Node3D).scale.y = 1.0 + stroke / (36.0 if rig != root else 48.0)
			_burst(root, clampf(p / 0.36, 0.0, 1.0), Color("fff1b0"))
		&"BjGoldenChip":
			var flash: float = _window(p, 0.0, 0.15, 0.24, 0.86)
			var coin: Node3D = root.get_node(^"Medallion") as Node3D
			var rest_y: float = float(root.get_meta("medallion_rest_y", 101.0))
			coin.rotation.y = clock * 0.46 if shelf else 0.0
			coin.position.y = rest_y + 13.0 * flash
			_mat(root, &"gilt").emission_energy_multiplier = 0.15 + wave * 0.24 + hover * 0.22 + flash * 3.6
			var halo: MeshInstance3D = root.get_node(^"Halo") as MeshInstance3D
			(halo.material_override as StandardMaterial3D).albedo_color.a = 0.34 + wave * 0.28 + flash * 0.38
			_burst(root, clampf(p / 0.76, 0.0, 1.0), Color("ffbc32"))
		&"BjMagneticShoeLv1", &"BjMagneticShoeLv2":
			var m_rig: Node3D = root.get_node_or_null(^"SideRig") as Node3D
			if m_rig == null:
				m_rig = root
			var rest_x: float = float(root.get_meta("jaw_rest_x", 52.0))
			var travel: float = float(root.get_meta("jaw_travel", 10.0))
			var grip: float = _window(p, 0.0, 0.09, 0.24, 0.51)
			(m_rig.get_node(^"Jaw-1") as Node3D).position.x = -rest_x + travel * grip
			(m_rig.get_node(^"Jaw1") as Node3D).position.x = rest_x - travel * grip
			var field: StandardMaterial3D = _mat(root, &"field")
			field.emission_energy_multiplier = 0.55 + wave * 0.8 + hover * 0.4 + grip * 3.1
			_mat(root, &"winding").emission_energy_multiplier = 0.12 + wave * 0.17 + grip * 1.4
			var flux: MeshInstance3D = m_rig.get_node(^"Flux") as MeshInstance3D
			flux.scale = Vector3.ONE * (0.65 + wave * 0.31 + grip * 0.22)
			(flux.material_override as StandardMaterial3D).albedo_color.a = 0.24 + wave * 0.33 + grip * 0.4
			if int(root.get_meta("level")) >= 2:
				var arc_node: Node3D = m_rig.get_node(^"Arc") as Node3D
				if m_rig != root:
					arc_node.rotation.x = clock * 2.6 + TAU * smoothstep(0, 0.5, p)
				else:
					arc_node.rotation.z = clock * 0.72 + TAU * smoothstep(0, 0.5, p)
			_burst(root, clampf(p / 0.41, 0.0, 1.0), field.emission)


static func _bj_lamp_pose(root: Node3D, p: float, wave: float, shelf: bool, hover: float) -> void:
	var scan: float = _window(p, 0.0, 0.13, 0.77, 1.0)
	_mat(root, &"quartz").emission_energy_multiplier = 0.26 + 0.43 * wave + hover * 0.28 + scan * 1.7
	_mat(root, &"indicator").emission_energy_multiplier = 0.24 + 0.32 * wave + scan * 3.8
	var strength: float = 0.28 + wave * 0.12 + hover * 0.18 if shelf else scan
	var source: Vector3 = root.get_meta("source") as Vector3
	var spot: MeshInstance3D = root.get_node(^"UvSpot") as MeshInstance3D
	var beam: MeshInstance3D = root.get_node(^"UvScanBeam") as MeshInstance3D
	# 桌面挂点至庄家牌区沿 +Z 相距 105 mm，扫过左右两张牌，终点略高于牌面。
	var target: Vector3 = Vector3(32, 2, 26)
	if not shelf:
		target = Vector3(lerpf(64, -64, smoothstep(0.12, 0.76, p)), 2, 105) / BJ_LAMP_RATIO
	spot.position = target
	beam.transform = Transform3D(Basis(Vector3.RIGHT * 42, source - target, Vector3.BACK * 44), target)
	beam.visible = strength > 0.001
	spot.visible = beam.visible
	_mat(root, &"uv_scan_mat").albedo_color.a = strength * 0.42
	(spot.material_override as StandardMaterial3D).albedo_color.a = strength


static func update_bj_meter(root: Node3D, p: float = 0.0, clock: float = 0.0, hover: float = 0.0) -> void:
	var count: int = int(root.get_meta("true_count"))
	var bars: Array[MeshInstance3D] = root.get_meta("bars")
	var peak: float = _window(p, 0.0, 0.1, 0.22, 0.65)
	_mat(root, &"signal_mat").emission_energy_multiplier = 0.68 + 0.32 * hover + peak * 1.7
	for i: int in range(-6, 7):
		var bar: MeshInstance3D = bars[i + 6]
		var active: bool = i >= mini(0, count) and i <= maxi(0, count)
		var pulse: float = 0.5 + 0.5 * sin(clock * 4.6 + i * 1.17)
		var height: float = 2.0 + pulse * 1.7
		if active:
			height = 10.0 + absi(i) + pulse * (4.0 + hover * 1.5) + peak * 2.5
		bar.scale.y = height
		bar.position.y = height * 0.5 - 1.0

#endregion


#region Continuous Shelf Showcase Motion (Slot-Machine Style)

static func _card_shelf_pose(root: Node3D, cycle: float, idle: float, hb: float) -> void:
	_hide_feedback(root)
	var card: Node3D = root.get_node(^"Titanium") as Node3D
	var edge: Node3D = card.get_node(^"ScanEdge") as Node3D
	edge.visible = false
	var shimmer_u: float = fposmod(cycle * 0.36, 1.0)
	var wave: float = 0.5 + 0.5 * sin(cycle * 2.0)
	# Lift clear of the brass stand lip (y >= 112 mm) before applying subtle hover tilt/sway.
	var lift: float = 20.0 * hb + 2.5 * hb * sin(cycle * 1.4)
	var clear: float = smoothstep(0.65, 1.0, hb)
	card.position = Vector3(0.0, 96.0 + lift, 8.0 * clear)
	card.rotation = Vector3(-0.24 + 0.06 * clear, sin(cycle * 1.1) * 0.035 * clear, 0.0)
	(card.get_node(^"ShimmerBar") as Node3D).position.x = lerpf(-77.0, 77.0, shimmer_u)
	_mat(root, &"shimmer_mat").albedo_color.a = sin(PI * shimmer_u) * lerpf(0.28, 0.88, hb)
	var chip_hit: float = exp(-pow((shimmer_u - 0.30) / 0.14, 2.0))
	var base: float = lerpf(0.22, 0.72, hb) + idle * 0.14
	_mat(root, &"chip_glow_mat").emission_energy_multiplier = base + chip_hit * lerpf(0.35, 1.45, hb)
	_mat(root, &"edge_glow_mat").emission_energy_multiplier = lerpf(0.24, 0.88, hb) + wave * 0.25
	_mat(root, &"stripe_mat").emission_energy_multiplier = lerpf(0.14, 0.52, hb) + chip_hit * 0.30
	_light(
		_mat(root, &"reader_led_mat"),
		Color("48ffac").lerp(Color("ffda4a"), wave * lerpf(0.20, 0.85, hb)),
		lerpf(0.55, 2.1, hb) + wave * 0.55
	)


static func _stamp_shelf_pose(root: Node3D, cycle: float, idle: float, hb: float) -> void:
	_hide_feedback(root)
	var press: Node3D = root.get_node(^"Press") as Node3D
	var pad: Node3D = root.get_node(^"InkCase") as Node3D
	var lid: Node3D = pad.get_node(^"HingedLid") as Node3D
	pad.scale.y = 1.0
	var u: float = fposmod(cycle * 0.42, 1.0)
	# Periodic in-place lift -> crisp downward stamp press -> settle.
	var rise: float = smoothstep(0.05, 0.38, u)
	var drop: float = smoothstep(0.42, 0.56, u)
	var lift_h: float = maxf(0.0, rise - drop) * lerpf(7.5, 32.0, hb)
	var bounce: float = sin(PI * clampf((u - 0.64) / 0.20, 0.0, 1.0)) * lerpf(1.2, 6.5, hb)
	var smash: float = _window(u, 0.54, 0.58, 0.61, 0.68) * lerpf(0.22, 1.0, hb)
	var lid_wave: float = 0.5 - 0.5 * cos(TAU * u)
	lid.rotation.x = -0.58 - lid_wave * lerpf(0.12, 0.48, hb)
	press.position = Vector3(63.5, lift_h + bounce, 0.0)
	press.rotation = Vector3(0.0, -0.16, -0.05 * hb * maxf(0.0, rise - drop))
	press.scale = Vector3(1.0 + 0.035 * smash, 1.0 - 0.095 * smash, 1.0 + 0.035 * smash)
	(press.get_node(^"ReturnSpring") as Node3D).scale.y = 1.0 - 0.3 * smash
	var glow_beat: float = smash * 1.45 + maxf(0.0, rise - drop) * 0.45
	_mat(root, &"pad_glow_mat").emission_energy_multiplier = lerpf(0.38, 1.15, hb) + 0.14 * idle + glow_beat * 0.55
	_mat(root, &"stamp_glow_mat").emission_energy_multiplier = lerpf(0.46, 1.55, hb) + 0.18 * idle + glow_beat * 1.15


static func _bill_shelf_pose(root: Node3D, cycle: float, idle: float, hb: float) -> void:
	_hide_feedback(root)
	var chassis: Node3D = root.get_meta("chassis_node") as Node3D
	chassis.position.y = 0.0
	var note: Node3D = root.get_meta("note_node") as Node3D
	var wave: float = 0.5 - 0.5 * cos(cycle * 1.45)
	var feed: float = lerpf(0.04, 0.12, 1.0 - hb) + wave * lerpf(0.16, 0.72, hb)
	var slide: float = feed * BILL_NOTE_LEN
	note.visible = true
	note.scale = Vector3.ONE
	note.position = Vector3(0.0, 48.0, 53.0) + note.transform.basis.y * (slide - BILL_NOTE_LEN * 0.5)
	var clip_offset: float = BILL_NOTE_LEN * 0.5 - slide
	var clip_mats: Array = root.get_meta("bill_clip_mats") as Array
	for cm: ShaderMaterial in clip_mats:
		cm.set_shader_parameter(&"clip_offset", clip_offset)
	var roller_angle: float = -cycle * 2.8
	(root.get_meta("roller_l_node") as Node3D).rotation.x = roller_angle
	(root.get_meta("roller_r_node") as Node3D).rotation.x = roller_angle
	var beam: Node3D = root.get_meta("uv_scan_node") as Node3D
	beam.visible = true
	beam.position.x = -52.0 * cos(cycle * 2.2)
	var scan_alpha: float = lerpf(0.16, 0.85, hb) * (0.65 + 0.35 * sin(cycle * 4.4))
	_mat(root, &"uv_scan_mat").albedo_color = Color(0.38, 0.72, 1.0, scan_alpha)
	var ok: float = smoothstep(0.55, 0.92, wave) * lerpf(0.25, 1.0, hb)
	var color: Color = Color("ffb22b").lerp(Color("33ff92"), ok)
	_light(_mat(root, &"led_l_mat"), color, lerpf(0.55, 1.65, hb) + idle * 0.22 + ok * 1.45)
	_light(_mat(root, &"led_r_mat"), color, lerpf(0.55, 1.65, hb) + idle * 0.22 + ok * 1.45)
	_light(_mat(root, &"intake_mat"), Color("43d7cf").lerp(Color("b6ff58"), ok), lerpf(0.65, 1.55, hb) + ok * 1.1)


static func _policy_shelf_pose(root: Node3D, cycle: float, clock: float, hb: float) -> void:
	_hide_feedback(root)
	var board: Node3D = root.get_node(^"ContractBoard") as Node3D
	var wax: Node3D = board.get_node(^"WaxSeal") as Node3D
	var pulse: float = 0.5 + 0.5 * sin(cycle * 2.4)
	var cold: Color = Color("558cce")
	var gold: Color = Color("ffcf42")
	var fill_f: float = lerpf(2.2, 6.2, hb) + (0.5 + 0.5 * sin(cycle * 1.35)) * lerpf(2.6, 3.8, hb)
	var pressure: float = clampf((fill_f - 4.0) / 6.0, 0.0, 1.0)
	var heat: Color = cold.lerp(Color("ffac29"), minf(fill_f / 4.0, 1.0)).lerp(Color("ff3724"), pressure)
	_light(_mat(root, &"frame_glow_mat"), heat.lerp(gold, 0.18 * hb * pulse), 0.28 + fill_f * 0.065 + pulse * 0.20 + hb * 0.45)
	var ticks: Array = root.get_meta("tier_tick_mats") as Array
	for i: int in range(10):
		var tint: Color = cold if i < 3 else (Color("ffa222") if i < 6 else Color("ff3423"))
		var frac: float = clampf(fill_f - float(i), 0.0, 1.0)
		var shimmer: float = 0.5 + 0.5 * sin(cycle * 2.8 - float(i) * 0.55)
		_light(ticks[i] as StandardMaterial3D, Color("30455a").lerp(tint, frac), 0.10 + frac * (0.85 + 0.45 * hb + 0.22 * shimmer))
	board.position.x = sin(clock * 44.0) * 0.18 * hb * pressure
	wax.scale = Vector3.ONE * (1.0 + (0.015 + 0.045 * hb) * pulse)
	var wax_mat: StandardMaterial3D = _mat(root, &"wax_red_mat")
	wax_mat.emission = Color("d81e2c").lerp(gold, 0.28 * hb * pulse)
	wax_mat.emission_energy_multiplier = 0.10 + (0.22 + 0.65 * hb) * pulse
	_mat(root, &"wax_emblem_mat").emission_energy_multiplier = 0.16 + 0.48 * hb + 0.18 * pulse
	_mat(root, &"wax_halo_mat").albedo_color = Color(Color("ff4320").lerp(gold, 0.25 * hb), lerpf(0.08, 0.46, hb) * (0.55 + 0.45 * pulse))
	(wax.get_node(^"WaxSealHalo") as Node3D).scale = Vector3.ONE * (1.36 - 0.24 * pulse * lerpf(0.3, 1.0, hb))
	var sheet: ShaderMaterial = root.get_meta("sweep_mat") as ShaderMaterial
	var sweep_u: float = fposmod(cycle * 0.32, 1.0)
	sheet.set_shader_parameter(&"sweep_position", sweep_u)
	sheet.set_shader_parameter(&"sweep_strength", sin(PI * sweep_u) * lerpf(0.10, 0.65, hb))


static func _cut_shelf_pose(root: Node3D, cycle: float, idle: float, hb: float) -> void:
	_hide_feedback(root)
	if root.has_meta("ticket_strip_node"):
		(root.get_meta("ticket_strip_node") as Node3D).visible = false
	var knife: Node3D = root.get_node(^"Cutter") as Node3D
	var u: float = fposmod(cycle * 0.44, 1.0)
	var flick: float = sin(TAU * u)
	var slash_pulse: float = _window(u, 0.36, 0.46, 0.56, 0.72)
	# Lift vertically clear of velvet cradles (y >= 139 mm) before applying slash pitch/flick.
	var clear: float = smoothstep(0.65, 1.0, hb)
	var base_lift: float = lerpf(2.0 * (0.5 - 0.5 * cos(TAU * u)), 54.0, smoothstep(0.0, 0.65, hb))
	knife.position.x = (-6.5 * slash_pulse + flick * 1.8) * clear
	knife.position.y = 91.0 + base_lift + (4.5 * (0.5 - 0.5 * cos(TAU * u)) - 5.0 * slash_pulse) * clear
	knife.rotation = Vector3(
		0.0,
		0.0,
		deg_to_rad(21.0) + (0.055 * flick - 0.14 * slash_pulse) * clear
	)
	var glint_mat: StandardMaterial3D = _mat(root, &"edge_glint_mat")
	var glint_tint: Color = Color(0.84, 0.95, 1.0).lerp(Color(1.0, 0.90, 0.46), hb)
	set_blade_glint(glint_mat, u, lerpf(0.42, 1.02, hb), glint_tint)
	_mat(root, &"trim_glow_mat").emission_energy_multiplier = lerpf(0.18, 0.78, hb) + idle * 0.12 + slash_pulse * lerpf(0.18, 0.85, hb)


static func _tape_shelf_pose(root: Node3D, cycle: float, idle: float, hb: float) -> void:
	_hide_feedback(root)
	var body: Node3D = root.get_node(^"DispenserBody") as Node3D
	var wave: float = 0.5 - 0.5 * cos(cycle * 1.55)
	var spin: float = -cycle * 1.15
	(body.get_node(^"TapeRollPivot") as Node3D).rotation.z = spin
	(body.get_node(^"KnurledKnob-1") as Node3D).rotation.z = spin
	(body.get_node(^"KnurledKnob1") as Node3D).rotation.z = spin
	var patch: Node3D = body.get_node(^"PatchCarrier") as Node3D
	patch.visible = true
	patch.scale = Vector3.ONE
	var max_expose: float = lerpf(28.5, TAPE_PATCH_LEN, hb)
	var exposed: float = lerpf(TAPE_REST_EXPOSE - 3.0, max_expose, wave)
	patch.position = Vector3(82.0 - (TAPE_PATCH_LEN - exposed), 64.5, 0.0)
	patch.rotation = Vector3.ZERO
	var tail_mat: ShaderMaterial = root.get_meta("tail_clip_mat") as ShaderMaterial
	var sticker_mat: ShaderMaterial = root.get_meta("sticker_clip_mat") as ShaderMaterial
	tail_mat.set_shader_parameter(&"clip_enabled", true)
	sticker_mat.set_shader_parameter(&"clip_enabled", true)
	tail_mat.set_shader_parameter(&"clip_offset", exposed - 22.0)
	sticker_mat.set_shader_parameter(&"clip_offset", exposed - 20.0)
	tail_mat.set_shader_parameter(&"albedo_color", Color(0.96, 0.73, 0.15, 0.56))
	sticker_mat.set_shader_parameter(&"albedo_color", Color(1.0, 1.0, 1.0, 1.0))
	sticker_mat.set_shader_parameter(&"emission_color", Vector3(0.949, 0.831, 0.580))
	sticker_mat.set_shader_parameter(&"emission_energy", lerpf(0.08, 0.45, hb) + wave * 0.28 * hb)
	var blade_mat: StandardMaterial3D = _mat(root, &"blade_mat")
	blade_mat.emission = Color("a8e4ff")
	blade_mat.emission_energy_multiplier = lerpf(0.14, 1.35, hb) + smoothstep(0.65, 0.98, wave) * lerpf(0.25, 1.85, hb)
	_mat(root, &"dispense_glow_mat").emission_energy_multiplier = lerpf(0.28, 0.92, hb) + 0.16 * idle + wave * 0.45


static func _magnet_shelf_pose(root: Node3D, cycle: float, idle: float, hb: float) -> void:
	var magnet: Node3D = root.get_node(^"Horseshoe") as Node3D
	_hide_feedback(magnet)
	var grey: Node3D = magnet.get_node(^"RejectedChip") as Node3D
	grey.visible = false
	var chip: Node3D = magnet.get_node(^"GoldChip0") as Node3D
	var wave: float = 0.5 - 0.5 * cos(cycle * 1.85)
	var reach: float = wave * lerpf(0.16, 0.62, hb)
	(magnet.get_node(^"FieldMeter/Needle") as Node3D).rotation.z = 0.95 - wave * lerpf(0.7, 2.08, hb)
	var tilt: float = 1.18 - 0.24 * reach + 0.08 * sin(cycle * 1.85) * hb
	chip.position = Vector3(38.0 + 36.0 * reach, cap_height(tilt) + 14.0 * reach, 48.0 * reach)
	chip.rotation = Vector3(tilt, 0.0, 0.0)
	var field: MeshInstance3D = magnet.get_node(^"FieldPulse") as MeshInstance3D
	field.visible = true
	var pulse_f: float = 0.5 + 0.5 * sin(cycle * 2.6)
	field.scale = Vector3.ONE * (0.58 + 0.26 * pulse_f * lerpf(0.4, 1.0, hb))
	(field.material_override as StandardMaterial3D).albedo_color.a = lerpf(0.08, 0.34, hb) * (0.55 + 0.45 * pulse_f)
	var snap_glow: float = 1.0 - wave
	_mat(root, &"spark_mat").emission_energy_multiplier = lerpf(0.18, 1.25, hb) * snap_glow
	_mat(root, &"gold_face").emission_energy_multiplier = 0.36 + lerpf(0.12, 0.42, hb) + 0.24 * snap_glow * hb
	var rim: StandardMaterial3D = _mat(chip, &"chip_rim_mat")
	rim.emission_enabled = true
	rim.emission = Color("ffbc2f")
	rim.emission_energy_multiplier = 0.25 + lerpf(0.20, 0.95, hb) + 0.65 * snap_glow * hb
	_mat(root, &"coil_glow_mat").emission_energy_multiplier = 0.30 + lerpf(0.22, 0.95, hb) + 0.25 * pulse_f
	_mat(root, &"copper").emission_energy_multiplier = 0.06 + lerpf(0.12, 0.55, hb) + 0.14 * pulse_f
	_mat(root, &"field_cyan_mat").emission_energy_multiplier = 0.55 + idle * 0.22 + lerpf(0.25, 1.85, hb) + 0.45 * sin(cycle * 6.0) * hb
	_mat(root, &"field_secondary_mat").emission_energy_multiplier = 0.50 + lerpf(0.20, 1.55, hb) + 0.38 * cos(cycle * 7.2) * hb
	var arcs: Array = root.get_meta("arc_nodes") as Array
	for i: int in range(arcs.size()):
		var arc: Node3D = arcs[i] as Node3D
		var jitter: float = lerpf(0.18, 0.92, hb) * sin(cycle * (7.5 + float(i) * 1.9) + float(i) * 2.4)
		arc.scale.z = 1.0 + 0.28 * jitter
		arc.scale.y = 1.0 + 0.068 * jitter
		arc.position.y = (1.0 - arc.scale.y) * (136.0 if i == 0 else (129.0 if i == 1 else 130.0))


static func _bowl_shelf_pose(root: Node3D, cycle: float, idle: float, hb: float) -> void:
	_hide_feedback(root)
	var bowl: Node3D = root.get_node(^"Tilt") as Node3D
	var scraps: Node3D = bowl.get_meta("scraps_node", null) as Node3D
	if scraps != null:
		scraps.visible = false
	root.scale.y = 0.001
	var flow: Node3D = bowl.get_meta("flow_node") as Node3D
	var chase_mats: Array = flow.get_meta("chase_mats") as Array
	for i: int in range(chase_mats.size()):
		var wave: float = pow(0.5 + 0.5 * cos(cycle * 3.8 - float(i) * TAU / 12.0), 3.0)
		(chase_mats[i] as StandardMaterial3D).emission_energy_multiplier = 0.36 + wave * lerpf(0.95, 2.85, hb)
	var heat_wave: float = 0.5 + 0.5 * sin(cycle * 1.6)
	var color: Color = Color("22e3ae").lerp(Color("ffc337"), lerpf(0.22, 0.85, hb) * heat_wave)
	_light(_mat(root, &"crown_glow_mat"), color, lerpf(0.55, 1.85, hb) + heat_wave * 0.45)
	_light(_mat(root, &"dome_mat"), color, lerpf(0.32, 1.35, hb) + heat_wave * 0.35)
	_mat(root, &"rim_glow_mat").emission_energy_multiplier = 0.25 + 0.12 * idle + lerpf(0.18, 0.95, hb)
	_mat(root, &"coin_mat").emission_energy_multiplier = 0.16 + lerpf(0.15, 0.58, hb) + 0.16 * heat_wave
	var coins: Array = root.get_meta("coin_nodes") as Array
	for i: int in range(coins.size()):
		var coin: Node3D = coins[i] as Node3D
		var site: int = int(coin.get_meta("site"))
		var rest_pos: Vector3 = coin.get_meta("rest_pos") as Vector3
		var base_tilt: float = float(coin.get_meta("tilt"))
		var u: float = fposmod(cycle * 0.48 + float(site) * 0.17, 1.0)
		var hop: float = 4.0 * u * (1.0 - u)
		var h: float = hop * lerpf(3.2, float(30 + (site * 7) % 12), hb)
		var flip_active: bool = hb >= 0.78
		if i >= 5 and flip_active:
			h += 21.0 * _window(u, 0.0, 0.15, 0.85, 1.0)
		var rot_x: float = base_tilt + (TAU * smoothstep(0.16, 0.84, u) if flip_active else 0.0)
		var min_y: float = 12.0 + 1.6 * absf(cos(rot_x)) + 13.5 * absf(sin(rot_x))
		coin.position.y = maxf(rest_pos.y + h, min_y)
		coin.rotation.x = rot_x

#endregion


#region Live Tabletop & Machine Trigger Poses (Restrained Physical + Soft Pulse Ring)

static func _card_pose(root: Node3D, p: float, idle: float, shelf: bool, ready: bool) -> void:
	var card: Node3D = root.get_node(^"Titanium") as Node3D
	var lift: float = _window(p, 0.02, 0.19, 0.77, 0.94)
	var turn: float = _window(p, 0.20, 0.31, 0.65, 0.76)
	var scan: float = smoothstep(0.31, 0.56, p)
	var hit: float = _window(p, 0.365, 0.405, 0.48, 0.67)
	var swipe: float = (2.0 * scan - 1.0) * turn
	card.position = Vector3((36.0 if shelf else 24.0) * swipe, (96.0 if shelf else 0.0) + 21.0 * lift, (22.0 if shelf else 28.0) * turn)
	card.rotation = Vector3(-0.24 + 0.16 * turn if shelf else -0.20 * turn, swipe * 0.09, -0.036 * swipe)
	var edge: Node3D = card.get_node(^"ScanEdge") as Node3D
	edge.visible = scan > 0.0 and scan < 1.0
	edge.scale = Vector3.ONE
	edge.position.x = lerpf(-100.0, 100.0, scan)
	(card.get_node(^"ShimmerBar") as Node3D).position.x = lerpf(-77.0, 77.0, scan)
	_mat(root, &"shimmer_mat").albedo_color.a = 0.8 * sin(PI * scan)
	var base: float = (0.52 if ready else 0.14) + idle * 0.12
	_mat(root, &"chip_glow_mat").emission_energy_multiplier = base + 1.5 * hit
	_mat(root, &"edge_glow_mat").emission_energy_multiplier = base + hit
	_mat(root, &"stripe_mat").emission_energy_multiplier = base * 0.6 + hit * 0.6
	_light(_mat(root, &"reader_led_mat"), Color("48ffac").lerp(Color("ffda4a"), hit), base * 2.5 + 3.0 * hit)
	var fx: Node3D = root.get_meta("feedback_node") as Node3D
	var chip: Node3D = card.get_node(^"ChipCore") as Node3D
	fx.transform = card.transform.translated_local(chip.position + Vector3.BACK * 6.0)
	var burst: float = clampf((p - 0.372) / 0.37, 0.0, 1.0)
	_burst(root, burst, Color("ffcf39"))


static func _stamp_pose(root: Node3D, p: float, idle: float, shelf: bool) -> void:
	var press: Node3D = root.get_node(^"Press") as Node3D
	var pad: Node3D = root.get_node(^"InkCase") as Node3D
	var lid: Node3D = pad.get_node(^"HingedLid") as Node3D
	if shelf:
		pad.scale.y = 1.0
		lid.rotation.x = -0.64
		press.position = Vector3(63.5, 0.0, 0.0)
		press.rotation = Vector3(0.0, -0.16, 0.0)
		press.scale = Vector3.ONE
		(press.get_node(^"ReturnSpring") as Node3D).scale.y = 1.0
		_mat(root, &"pad_glow_mat").emission_energy_multiplier = 0.38 + 0.14 * idle
		_mat(root, &"stamp_glow_mat").emission_energy_multiplier = 0.42 + idle * 0.18
		_hide_feedback(root)
	else:
		# Tabletop snappy slam timeline (0.60~0.65s): brisk lift -> rapid smash + soft ring -> crisp settle.
		pad.scale.y = 1.0
		lid.rotation.x = -0.49 - 0.56 * _window(p, 0.01, 0.16, 0.66, 0.95)
		var rise: float = smoothstep(0.00, 0.23, p)
		var drop: float = smoothstep(0.24, 0.36, p)
		var arc_y: float = 56.0 * maxf(0.0, rise - drop)
		var smash: float = _window(p, 0.355, 0.385, 0.42, 0.49)
		var bounce1: float = sin(PI * clampf((p - 0.50) / 0.26, 0.0, 1.0))
		var bounce2: float = sin(PI * clampf((p - 0.76) / 0.16, 0.0, 1.0))
		var heat: float = _window(p, 0.08, 0.35, 0.55, 0.88)
		press.position = Vector3(63.5, arc_y + 22.0 * bounce1 + 4.5 * bounce2, 0.0)
		press.rotation = Vector3(
			0.0,
			-0.16 * (1.0 - _window(p, 0.02, 0.16, 0.74, 0.94)),
			-0.10 * _window(p, 0.04, 0.20, 0.25, 0.35) + 0.03 * bounce1
		)
		press.scale = Vector3(1.0 + 0.06 * smash, 1.0 - 0.14 * smash, 1.0 + 0.06 * smash)
		(press.get_node(^"ReturnSpring") as Node3D).scale.y = 1.0 - 0.42 * smash + 0.08 * bounce1
		_mat(root, &"pad_glow_mat").emission_energy_multiplier = 0.38 + 0.14 * idle + heat * 1.4
		_mat(root, &"stamp_glow_mat").emission_energy_multiplier = 0.42 + idle * 0.18 + heat * 3.0 + smash * 1.5
		_burst(root, smoothstep(0.36, 0.94, p), Color("ff5726"))


static func _bill_pose(root: Node3D, p: float, idle: float) -> void:
	var chassis: Node3D = root.get_meta("chassis_node") as Node3D
	var note: Node3D = root.get_meta("note_node") as Node3D
	var feed: float = _window(p, 0.035, 0.34, 0.76, 0.94)
	var slide: float = feed * BILL_NOTE_LEN
	note.visible = feed < 0.995
	note.scale = Vector3.ONE
	note.position = Vector3(0.0, 48.0, 53.0) + note.transform.basis.y * (slide - BILL_NOTE_LEN * 0.5)
	var clip_offset: float = BILL_NOTE_LEN * 0.5 - slide
	var clip_mats: Array = root.get_meta("bill_clip_mats") as Array
	for cm: ShaderMaterial in clip_mats:
		cm.set_shader_parameter(&"clip_offset", clip_offset)
	(root.get_meta("roller_l_node") as Node3D).rotation.x = -feed * 9.6
	(root.get_meta("roller_r_node") as Node3D).rotation.x = -feed * 9.6
	var uv: float = smoothstep(0.325, 0.52, p)
	var beam: Node3D = root.get_meta("uv_scan_node") as Node3D
	beam.visible = uv > 0.0 and uv < 1.0
	beam.position.x = -56.0 * cos(uv * TAU)
	_mat(root, &"uv_scan_mat").albedo_color = Color(0.38, 0.65, 1.0, 0.98 * sin(PI * uv))
	var ok: float = _window(p, 0.49, 0.53, 0.66, 0.79)
	var color: Color = Color("ffb22b").lerp(Color("33ff92"), ok)
	_light(_mat(root, &"led_l_mat"), color, 0.5 + idle * 0.25 + ok * 3.0)
	_light(_mat(root, &"led_r_mat"), color, 0.5 + idle * 0.25 + ok * 3.0)
	_light(_mat(root, &"intake_mat"), Color("43d7cf").lerp(Color("caff58"), ok), 0.65 + ok * 2.0)
	chassis.position.y = 0.0
	_burst(root, smoothstep(0.53, 0.85, p), Color("ffdb43"))


static func _magnet_pose(root: Node3D, p: float, idle: float) -> void:
	var magnet: Node3D = root.get_node(^"Horseshoe") as Node3D
	var chip: Node3D = magnet.get_node(^"GoldChip0") as Node3D
	var grey: Node3D = magnet.get_node(^"RejectedChip") as Node3D
	# Keep phantom rejected chip permanently hidden.
	grey.visible = false
	var charge: float = _window(p, 0.02, 0.3, 0.63, 0.89)
	(magnet.get_node(^"FieldMeter/Needle") as Node3D).rotation.z = 0.94 - 2.12 * charge + 0.09 * idle
	var lift: float = smoothstep(0.02, 0.16, p)
	var pull: float = smoothstep(0.16, 0.475, p)
	var snap: float = smoothstep(0.475, MAGNET_CONTACT, p)
	var reach: float = lift - 0.69 * pull - 0.31 * snap
	var tilt: float = 1.18 - 0.27 * reach + 0.16 * sin(PI * pull)
	chip.position = Vector3(38.0 + 44.0 * reach, cap_height(tilt) + 17.0 * reach, 64.0 * reach)
	chip.rotation = Vector3(tilt, 0.0, 0.0)
	var field: MeshInstance3D = magnet.get_node(^"FieldPulse") as MeshInstance3D
	var wave: float = smoothstep(0.43, 0.64, p)
	field.visible = wave > 0.0 and wave < 1.0
	field.scale = Vector3.ONE * (0.4 + 0.92 * wave)
	(field.material_override as StandardMaterial3D).albedo_color.a = 0.76 * sin(PI * wave)
	var spark: float = smoothstep(MAGNET_CONTACT, 0.708, p)
	_burst(magnet, spark, Color("81faff"))
	_mat(root, &"spark_mat").emission_energy_multiplier = 3.2 * (1.0 - spark) if spark > 0.0 else 0.0
	_mat(root, &"gold_face").emission_energy_multiplier = 0.36 + charge * 0.22 + 0.46 * sin(PI * spark)
	var rim: StandardMaterial3D = _mat(chip, &"chip_rim_mat")
	rim.emission_enabled = true
	rim.emission = Color("ffbc2f")
	rim.emission_energy_multiplier = 0.22 + charge * 0.6 + 2.0 * sin(PI * spark)
	_mat(root, &"coil_glow_mat").emission_energy_multiplier = 0.28 + 0.88 * charge
	_mat(root, &"copper").emission_energy_multiplier = 0.04 + 0.57 * charge
	_mat(root, &"field_cyan_mat").emission_energy_multiplier = 0.53 + idle * 0.21 + charge * (2.5 + sin(139.0 * p))
	_mat(root, &"field_secondary_mat").emission_energy_multiplier = 0.49 + charge * (2.0 + cos(176.0 * p))
	var arcs: Array = root.get_meta("arc_nodes") as Array
	for i: int in range(arcs.size()):
		var arc: Node3D = arcs[i] as Node3D
		var jitter: float = charge * sin(p * 181.0 + float(i) * 3.0)
		arc.scale.z = 1.0 + 0.36 * jitter
		arc.scale.y = 1.0 + 0.082 * jitter
		arc.position.y = (1.0 - arc.scale.y) * (136.0 if i == 0 else (129.0 if i == 1 else 130.0))


static func _tape_pose(root: Node3D, p: float, idle: float, shelf: bool, crit: bool) -> void:
	var body: Node3D = root.get_node(^"DispenserBody") as Node3D
	var pull: float = smoothstep(0.04, 0.36, p)
	var retract: float = smoothstep(0.56, 0.94, p)
	var cut: float = _window(p, 0.32, 0.37, 0.44, 0.56)
	var spin: float = -TAU * pull
	(body.get_node(^"TapeRollPivot") as Node3D).rotation.z = spin
	(body.get_node(^"KnurledKnob-1") as Node3D).rotation.z = spin
	(body.get_node(^"KnurledKnob1") as Node3D).rotation.z = spin
	# Dispenser keeps its attached tape tongue cleanly on the nose (the slapped 3D patch lands on Ticket3D).
	var patch: Node3D = body.get_node(^"PatchCarrier") as Node3D
	patch.visible = true
	patch.scale = Vector3.ONE
	var exposed: float = lerpf(TAPE_REST_EXPOSE, TAPE_PATCH_LEN, pull * (1.0 - retract))
	patch.position = Vector3(82.0 - (TAPE_PATCH_LEN - exposed), 64.5, 0.0)
	patch.rotation = Vector3.ZERO
	var tail_mat: ShaderMaterial = root.get_meta("tail_clip_mat") as ShaderMaterial
	var sticker_mat: ShaderMaterial = root.get_meta("sticker_clip_mat") as ShaderMaterial
	tail_mat.set_shader_parameter(&"clip_enabled", true)
	sticker_mat.set_shader_parameter(&"clip_enabled", true)
	tail_mat.set_shader_parameter(&"clip_offset", exposed - 22.0)
	sticker_mat.set_shader_parameter(&"clip_offset", exposed - 20.0)
	tail_mat.set_shader_parameter(&"albedo_color", Color(0.96, 0.73, 0.15, 0.56))
	sticker_mat.set_shader_parameter(&"albedo_color", Color(1.0, 1.0, 1.0, 1.0))
	var em_col: Color = Color("d8a0ff") if (crit and cut > 0.01) else Color("f2d494")
	sticker_mat.set_shader_parameter(&"emission_color", Vector3(em_col.r, em_col.g, em_col.b))
	sticker_mat.set_shader_parameter(&"emission_energy", 0.08 + cut * (1.25 if crit else 0.85))
	var blade_mat: StandardMaterial3D = _mat(root, &"blade_mat")
	blade_mat.emission = Color("a8e4ff")
	blade_mat.emission_energy_multiplier = 0.08 + cut * 3.8
	_mat(root, &"dispense_glow_mat").emission_energy_multiplier = 0.28 + 0.16 * idle + pull * (1.0 - retract)
	var fx: Node3D = root.get_meta("feedback_node") as Node3D
	fx.position = body.transform * Vector3(92.0, 64.0, 8.0)
	if not shelf:
		_burst(root, smoothstep(0.32, 0.86, p), Color("c07bff") if crit else Color("ffca35"))
	else:
		_hide_feedback(root)


static func _cut_pose(root: Node3D, p: float, idle: float, shelf: bool) -> void:
	# Keep phantom splitting ticket strip permanently hidden.
	if root.has_meta("ticket_strip_node"):
		(root.get_meta("ticket_strip_node") as Node3D).visible = false
	var knife: Node3D = root.get_node(^"Cutter") as Node3D
	var lift: float = _window(p, 0.01, 0.14, 0.78, 0.94)
	var aim: float = _window(p, 0.145, 0.18, 0.68, 0.76)
	var flick1: float = _window(p, 0.15, 0.19, 0.21, 0.25)
	var flick2: float = _window(p, 0.26, 0.30, 0.32, 0.36)
	var windup: float = _window(p, 0.37, 0.43, 0.45, 0.48)
	var chop: float = smoothstep(0.46, 0.52, p) - smoothstep(0.56, 0.68, p)
	var trail: float = _window(p, 0.47, 0.52, 0.56, 0.65)
	var settle: float = _window(p, 0.935, 0.95, 0.955, 0.98)
	knife.position.x = 6.0 * windup - 6.0 * flick1 - 8.0 * flick2 - 10.0 * chop
	if shelf:
		knife.position.y = 91.0 + 57.0 * lift + 6.0 * windup - 3.5 * flick1 - 4.5 * flick2 - 8.0 * chop + 1.1 * settle
		knife.rotation = Vector3(
			0.0,
			0.0,
			deg_to_rad(21.0) + 0.04 * windup - 0.14 * flick1 - 0.17 * flick2 - 0.30 * chop
		)
	else:
		knife.position.y = 22.7 + 42.0 * lift + 4.0 * windup - 4.0 * flick1 - 5.0 * flick2 - 11.0 * chop + 0.9 * settle
		knife.rotation = Vector3(
			-PI * 0.5 + 0.24 * aim,
			0.0,
			0.03 * windup - 0.06 * flick1 - 0.08 * flick2 - 0.12 * chop
		)
	var glint_mat: StandardMaterial3D = _mat(root, &"edge_glint_mat")
	if p >= 0.14 and p < 0.255:
		set_blade_glint(glint_mat, smoothstep(0.145, 0.245, p), 0.86, Color(0.80, 0.94, 1.0))
	elif p >= 0.255 and p < 0.37:
		set_blade_glint(glint_mat, smoothstep(0.255, 0.36, p), 0.94, Color(0.84, 0.96, 1.0))
	else:
		set_blade_glint(glint_mat, smoothstep(0.45, 0.58, p), 1.05, Color(1.0, 0.88, 0.42))
	_mat(root, &"trim_glow_mat").emission_energy_multiplier = 0.15 + idle * 0.11 + 0.35 * (flick1 + flick2) + 0.75 * windup + 1.2 * trail
	_burst(root, smoothstep(0.495, 0.85, p), Color("ffda51"))


static func _bowl_pose(root: Node3D, p: float, idle: float) -> void:
	var bowl: Node3D = root.get_node(^"Tilt") as Node3D
	swirl(bowl, p, true)
	var heat: float = _window(p, 0.17, 0.46, 0.58, 0.91)
	var flow: Node3D = bowl.get_meta("flow_node") as Node3D
	var chase_mats: Array = flow.get_meta("chase_mats") as Array
	for i: int in range(chase_mats.size()):
		var wave: float = pow(0.5 + 0.5 * cos(42.0 * p * p - float(i) * TAU / 12.0), 4.0)
		(chase_mats[i] as StandardMaterial3D).emission_energy_multiplier = 0.38 + wave * 3.0 * heat
	var color: Color = Color("22e3ae").lerp(Color("ffc337"), heat)
	_light(_mat(root, &"crown_glow_mat"), color, 0.55 + heat * 2.0)
	_light(_mat(root, &"dome_mat"), color, 0.3 + heat * 1.45)
	_mat(root, &"rim_glow_mat").emission_energy_multiplier = 0.24 + 0.1 * idle + heat
	_mat(root, &"coin_mat").emission_energy_multiplier = 0.12 + 0.41 * heat
	root.scale.y = 0.001
	var coins: Array = root.get_meta("coin_nodes") as Array
	for i: int in range(coins.size()):
		var coin: Node3D = coins[i] as Node3D
		var site: int = int(coin.get_meta("site"))
		var u: float = clampf((p - 0.431 - float(site) * 0.029) / 0.382, 0.0, 1.0)
		var h: float = 4.0 * u * (1.0 - u) * float(32 + (site * 11) % 15)
		if i >= 5:
			h += 20.0 * _window(u, 0.0, 0.15, 0.85, 1.0)
		coin.position.y = (coin.get_meta("rest_pos") as Vector3).y + h
		coin.rotation.x = float(coin.get_meta("tilt")) + TAU * smoothstep(0.16, 0.84, u)
	_hide_feedback(root)

#endregion
