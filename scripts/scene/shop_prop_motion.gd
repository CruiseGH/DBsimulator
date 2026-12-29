extends RefCounted
class_name ShopPropMotion

## Deterministic motion sampler and transient feedback driver for black-market shop props.
## All prop animations operate strictly in millimetre child hierarchies under each prop root
## and never overwrite the metre-space root.position.

const MAGNET_CONTACT: float = 0.515
const GLINT_WIDTH: float = 54.0
const SEAL_SHELF_INK_TILT: float = 0.16
const BILL_NOTE_LEN: float = 72.0
const TAPE_PATCH_LEN: float = 44.0
const TAPE_REST_EXPOSE: float = 24.0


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
	var parts: Array = root.get_meta("transients") as Array
	for part: Node3D in parts:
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
	var parts: Array = root.get_meta("transients") as Array
	for part: Node3D in parts:
		if not part.visible:
			continue
		match part.name:
			&"Feedback":
				if part.has_meta("pulse_mat"):
					(part.get_meta("pulse_mat") as StandardMaterial3D).albedo_color.a *= f
				if part.has_meta("award_label"):
					var badge: Label3D = part.get_meta("award_label") as Label3D
					badge.modulate.a *= f
					badge.outline_modulate.a *= f
				var fleck_nodes: Array = part.get_meta("fleck_nodes", []) as Array
				for bit: Node3D in fleck_nodes:
					bit.scale *= maxf(0.01, f)
			&"TicketStrip":
				if root.has_meta("stock"):
					_mat(root, &"stock").albedo_color.a *= f
				if part.has_meta("slash_node"):
					var arc: Node3D = part.get_meta("slash_node") as Node3D
					if arc.visible:
						arc.scale *= maxf(0.01, f)
			&"Scraps":
				var stubs: Array = part.get_meta("stub_nodes", []) as Array
				for stub: Node3D in stubs:
					if stub.visible:
						stub.scale *= maxf(0.01, f)
			&"RejectedChip":
				if part.has_meta("edge"):
					_mat(part, &"edge").albedo_color.a *= f
				if part.has_meta("face"):
					_mat(part, &"face").albedo_color.a *= f
				if part.has_meta("low_value_label"):
					(part.get_meta("low_value_label") as Label3D).modulate.a *= f
				if part.has_meta("low_back_label"):
					(part.get_meta("low_back_label") as Label3D).modulate.a *= f
				part.scale *= maxf(0.01, f)
			&"FieldPulse":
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
			# Ten ticks, then 91 ms at full pressure in the 2.6 s preview.
			var charge: float = minf(p / 0.50, 1.0)
			var count: int = int(10 * pow(charge, 1.55)) if p < 0.755 else 0
			policy_pose(root, count, clampf((p - 0.535) / 0.36, 0.0, 1.0), clock)
		&"BillValidator":
			_bill_pose(root, p, idle)
		&"LuckyMagnetLv1", &"LuckyMagnetLv2":
			_magnet_pose(root, p, idle)
		&"ReinforcedBowl":
			_bowl_pose(root, p, idle)


static func policy_pose(root: Node3D, count: int, claim: float, clock: float, live: bool = false, partial: float = 0.0) -> void:
	var board: Node3D = root.get_node(^"ContractBoard") as Node3D
	var wax: Node3D = board.get_node(^"WaxSeal") as Node3D
	var pulse: float = 0.5 + 0.5 * sin(clock * (2 + count))
	var pressure: float = clampf((count - 4) / 6.0, 0.0, 1.0)
	var full: float = 1.0 if count == 10 else 0.0
	var flash: float = _window(claim, 0.0, 0.065, 0.21, 0.60)
	var cold: Color = Color("558cce")
	var gold: Color = Color("ffcf42")
	var heat: Color = cold.lerp(Color("ffac29"), minf(count / 4.0, 1.0)).lerp(Color("ff3724"), pressure)
	_light(_mat(root, &"frame_glow_mat"), heat.lerp(gold, flash), 0.22 + count * 0.053 + pulse * 0.13 + full * 0.95 + flash)
	var ticks: Array = root.get_meta("tier_tick_mats") as Array
	for i: int in range(10):
		var tint: Color = cold if i < 3 else (Color("ffa222") if i < 6 else Color("ff3423"))
		var fraction: float = 1.0 if i < count else (partial if i == count else 0.0)
		_light(ticks[i] as StandardMaterial3D, Color("30455a").lerp(tint.lerp(gold, flash), fraction), 0.09 + fraction * (1.0 + flash))
	# Shake parallel to the crossbar only. Preserve back and lip clearances.
	board.position.x = sin(68.0 * clock) * pressure * (0.13 if live else 0.55)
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
	if claim > 0.0 and claim < 1.0:
		var award: Label3D = fx.get_meta("award_label") as Label3D
		award.position = Vector3(-39.0, 50.0 + 65.0 * claim, 0.0)
		if live:
			award.scale *= 1.32
			award.position.y += 23.0


static func swirl(parent: Node3D, p: float, shelf: bool) -> void:
	var scraps: Node3D = (parent.get_meta("scraps_node") as Node3D) if parent.has_meta("scraps_node") else (parent.get_node(^"Scraps") as Node3D)
	scraps.visible = p > 0.0 and p < 0.39
	var stubs: Array = scraps.get_meta("stub_nodes") as Array
	for i: int in range(stubs.size()):
		var stub: Node3D = stubs[i] as Node3D
		var u: float = clampf((p - 0.048 * i) / 0.29, 0.0, 1.0)
		var a: float = 2.094 * i + 4.2 * u
		var r: float = 39.0 * (1.0 - u)
		stub.visible = u > 0.0 and u < 1.0
		stub.position = Vector3(r * cos(a), lerpf(76.0 if shelf else 46.0, 23.0 if shelf else 13.0, u * u), r * sin(a))
		stub.rotation = Vector3(0.55 * sin(a), a, 0.21)
		stub.scale = Vector3.ONE * maxf(0.005, _window(u, 0.0, 0.14, 0.56, 1.0))
	if not shelf:
		var payout: float = smoothstep(0.4, 0.98, p)
		_burst(parent, payout, Color("ffdc42"))
		if payout > 0.0 and payout < 1.0:
			var fx: Node3D = parent.get_meta("feedback_node") as Node3D
			var award: Label3D = fx.get_meta("award_label") as Label3D
			award.position = Vector3(-28.0, 32.0 + 24.0 * payout, -68.0)
			award.rotation = Vector3(-0.74, -0.29, 0.0)


static func bill_reward(rig: Node3D, phase: float) -> void:
	_burst(rig, smoothstep(0.51, 0.99, phase), Color("ffcd39"))


static func _burst(root: Node3D, u: float, color: Color) -> void:
	var fx: Node3D = root.get_meta("feedback_node") as Node3D
	# Hidden by a mouse exit does not imply that the children have been reset.
	if u == 0.0 and bool(fx.get_meta("at_rest")):
		return
	fx.set_meta("at_rest", u == 0.0)
	fx.visible = u > 0.0 and u < 1.0
	var cfg: Dictionary = fx.get_meta("burst_cfg") as Dictionary
	var flat: bool = bool(cfg.get("flat", false))
	var ring_range: Vector2 = cfg.get("ring_range", Vector2(0.45, 0.74)) as Vector2
	var front: float = float(cfg.get("front", 0.0))
	var rise: float = float(cfg.get("rise", 32.0))
	var badge_y_offset: float = float(cfg.get("badge_y_offset", 0.0))
	var badge_y_decay: float = float(cfg.get("badge_y_decay", 0.0))
	var fleck_mode: StringName = cfg.get("fleck_mode", &"radial") as StringName
	var fleck_y_shift: float = float(cfg.get("fleck_y_shift", 0.0))
	var fleck_flutter: bool = bool(cfg.get("fleck_flutter", false))

	var pulse: MeshInstance3D = fx.get_meta("pulse_node") as MeshInstance3D
	var size: float = ring_range.x + ring_range.y * u
	pulse.scale = Vector3(size, size, 1.0)
	pulse.rotation.x = -PI / 2.0 if flat else 0.0
	(fx.get_meta("pulse_mat") as StandardMaterial3D).albedo_color = Color(color, (1.0 - u) * 0.95)

	if fx.has_meta("award_label"):
		var badge: Label3D = fx.get_meta("award_label") as Label3D
		var base_y: float = (21.0 if flat else 10.0) + badge_y_offset + badge_y_decay * (1.0 - u)
		badge.position = Vector3(0.0, base_y + rise * u, front)
		badge.modulate = Color(color.lightened(0.32), _window(u, 0.0, 0.14, 0.65, 1.0))
		badge.outline_modulate.a = badge.modulate.a
		badge.scale = Vector3.ONE * (0.65 + 0.35 * smoothstep(0.0, 0.2, u))

	var fleck_mat: StandardMaterial3D = fx.get_meta("fleck_mat") as StandardMaterial3D
	fleck_mat.emission = color
	var fleck_nodes: Array = fx.get_meta("fleck_nodes") as Array
	for i: int in range(fleck_nodes.size()):
		var bit: Node3D = fleck_nodes[i] as Node3D
		var a: float = float(i) * 2.4
		if fleck_mode == &"card":
			bit.position = Vector3((24.0 + 38.0 * cos(a)) * u, rise * u * (0.85 + 0.18 * sin(a)), 3.0 + u * 6.0)
		else:
			bit.position = Vector3(
				cos(a) * (10.0 + 42.0 * u),
				5.0 + rise * u * (0.6 + 0.36 * sin(a)) + 9.0 * sin(PI * u) + fleck_y_shift * (1.0 - u),
				front + 3.0 + 7.0 * u
			)
		bit.rotation = Vector3(0.45 * sin(a + u * TAU) if fleck_flutter else a, 7.0 * u, a + 4.0 * u)
		bit.scale = Vector3.ONE * maxf(0.01, 1.0 - u * u)


static func _window(p: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, p) - smoothstep(c, d, p)


static func _mat(root: Node3D, key: StringName) -> StandardMaterial3D:
	return root.get_meta(key) as StandardMaterial3D


static func _light(mat: StandardMaterial3D, tint: Color, energy: float) -> void:
	mat.albedo_color = tint
	mat.emission = tint
	mat.emission_energy_multiplier = energy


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
	# The blade crosses the chip at p ~= 0.372. Keep the pulse in the moving
	# chip frame, but let the floating award face the station independently.
	var fx: Node3D = root.get_meta("feedback_node") as Node3D
	var chip: Node3D = card.get_node(^"ChipCore") as Node3D
	fx.transform = card.transform.translated_local(chip.position + Vector3.BACK * 6.0)
	var burst: float = clampf((p - 0.372) / 0.37, 0.0, 1.0)
	_burst(root, burst, Color("ffcf39"))
	if fx.visible:
		var badge: Label3D = fx.get_meta("award_label") as Label3D
		var reveal: float = _window(burst, 0.19, 0.39, 0.76, 1.0)
		badge.modulate.a = reveal
		badge.outline_modulate.a = reveal
		badge.position = Vector3(69.0, 96.0 + burst * 9.0, 21.0) if shelf else Vector3(43.0, 121.0 + burst * 18.0, 60.0)
		if not shelf:
			badge.scale *= 1.32
		badge.rotation = (card.basis.transposed() * Basis.from_euler(Vector3(-0.18, 0.0, 0.0) if shelf else Vector3(-0.56, -0.75, 0.0))).get_euler()


static func _stamp_pose(root: Node3D, p: float, idle: float, shelf: bool) -> void:
	var press: Node3D = root.get_node(^"Press") as Node3D
	var pad: Node3D = root.get_node(^"InkCase") as Node3D
	var lid: Node3D = pad.get_node(^"HingedLid") as Node3D
	if shelf:
		var ink_tilt: float = float(root.get_meta("ink_tilt", SEAL_SHELF_INK_TILT))
		var lift: float = _window(p, 0.02, 0.14, 0.575, 0.65)
		var travel: float = _window(p, 0.15, 0.26, 0.43, 0.54)
		var dip: float = _window(p, 0.27, 0.33, 0.36, 0.42)
		var pressure: float = _window(p, 0.33, 0.345, 0.348, 0.36)
		var smash: float = _window(p, 0.65, 0.67, 0.68, 0.73)
		var heat: float = _window(p, 0.26, 0.34, 0.66, 0.86)
		pad.scale.y = 1.0 - 0.04 * pressure
		lid.rotation.x = -0.64 - 0.62 * _window(p, 0.01, 0.14, 0.71, 0.94)
		var pad_basis: Basis = Basis(Vector3.RIGHT, ink_tilt)
		var above_pad: Vector3 = pad.position + pad_basis * Vector3(0.0, 60.0, 0.0)
		var touch_pad: Vector3 = pad.position + pad_basis * Vector3(0.0, 27.0 * pad.scale.y, 0.0)
		var home_pos: Vector3 = Vector3(63.5, 64.0 * lift + 22.0 * _window(p, 0.69, 0.75, 0.84, 0.94), 0.0)
		press.position = home_pos.lerp(above_pad, travel).lerp(touch_pad, dip)
		press.rotation = Vector3(
			ink_tilt * travel,
			-0.16 * (1.0 - lift),
			-0.085 * _window(p, 0.54, 0.57, 0.58, 0.62)
		)
		press.scale = Vector3(1.0 + 0.04 * smash, 1.0 - 0.11 * smash, 1.0 + 0.04 * smash)
		_mat(root, &"pad_glow_mat").emission_energy_multiplier = 0.38 + 0.14 * idle + 2.1 * dip + heat
		_mat(root, &"stamp_glow_mat").emission_energy_multiplier = 0.42 + idle * 0.18 + heat * 2.8
		_burst(root, smoothstep(0.648, 0.97, p), Color("ff5726"))
	else:
		# Tabletop dedicated snappy slam timeline (0.60~0.65s): brisk lift -> rapid smash + burst -> crisp double-bounce settle.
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
		_mat(root, &"pad_glow_mat").emission_energy_multiplier = 0.38 + 0.14 * idle + heat * 1.4
		_mat(root, &"stamp_glow_mat").emission_energy_multiplier = 0.42 + idle * 0.18 + heat * 3.0 + smash * 1.5
		_burst(root, smoothstep(0.36, 0.94, p), Color("ff5726"))


static func _bill_pose(root: Node3D, p: float, idle: float) -> void:
	var chassis: Node3D = root.get_meta("chassis_node") as Node3D
	var note: Node3D = root.get_meta("note_node") as Node3D
	var feed: float = _window(p, 0.035, 0.34, 0.76, 0.94)
	var slide: float = feed * BILL_NOTE_LEN
	# Keep 1:1 scale and slide rigidly along the intake chute; shader clips cleanly at the slot plane.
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
	# Vibrate strictly in millimetre child space (~1.5 mm) so root.position stays untouched.
	chassis.position.y = 1.5 * ok * pow(sin(51.0 * p), 2.0)
	_burst(root, smoothstep(0.53, 0.85, p), Color("ffdb43"))


static func _magnet_pose(root: Node3D, p: float, idle: float) -> void:
	var magnet: Node3D = root.get_node(^"Horseshoe") as Node3D
	var chip: Node3D = magnet.get_node(^"GoldChip0") as Node3D
	var grey: Node3D = magnet.get_node(^"RejectedChip") as Node3D
	var charge: float = _window(p, 0.02, 0.3, 0.63, 0.89)
	var lift: float = smoothstep(0.02, 0.16, p)
	var pull: float = smoothstep(0.16, 0.475, p)
	var snap: float = smoothstep(0.475, MAGNET_CONTACT, p)
	var reach: float = lift - 0.69 * pull - 0.31 * snap
	var tilt: float = 1.18 - 0.27 * reach + 0.16 * sin(PI * pull)
	chip.position = Vector3(38.0 + 44.0 * reach, cap_height(tilt) + 17.0 * reach, 64.0 * reach)
	chip.rotation = Vector3(tilt, 0.0, 0.0)

	# The dull target approaches on a parallel lane in front of the N trophy.
	# Only after S latches does the recoil send it out of the field.
	var kick: float = 1.0 - pow(1.0 - clampf((p - MAGNET_CONTACT) / 0.26, 0.0, 1.0), 2.0)
	var jolt: float = _window(p, 0.47, 0.49, 0.52, 0.57) * sin(310.0 * p)
	var size: float = _window(p, 0.06, 0.16, 0.645, 0.79)
	grey.visible = size > 0.001
	_mat(grey, &"edge").albedo_color.a = size
	_mat(grey, &"face").albedo_color.a = size
	(grey.get_meta("low_value_label") as Label3D).modulate.a = size
	(grey.get_meta("low_back_label") as Label3D).modulate.a = size
	grey.scale = Vector3.ONE * maxf(0.001, size)
	var tumble: float = smoothstep(0.20, 1.0, kick)
	grey.rotation = Vector3(1.13 + tumble * 2.3, tumble * 4.0, 0.12 + 0.17 * jolt)
	grey.position = Vector3(
		-82.0 + 40.0 * pull - 86.0 * kick + 3.0 * jolt,
		183.0 - 18.0 * pull + 24.0 * kick + 2.0 * jolt,
		64.0 - 35.0 * pull + 19.0 * kick
	)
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
	var pull: float = smoothstep(0.04, 0.35, p)
	var flight: float = smoothstep(0.405, 0.68, p)
	var hit: float = _window(p, 0.66, 0.69, 0.73, 0.90)
	var cut: float = _window(p, 0.33, 0.36, 0.40, 0.45)
	var spin: float = -TAU * pull
	(body.get_node(^"TapeRollPivot") as Node3D).rotation.z = spin
	(body.get_node(^"KnurledKnob-1") as Node3D).rotation.z = spin
	(body.get_node(^"KnurledKnob1") as Node3D).rotation.z = spin
	var patch: Node3D = body.get_node(^"PatchCarrier") as Node3D
	patch.scale = Vector3.ONE
	var landing: Vector3 = Vector3(18.0, 0.4, 64.0) if shelf else Vector3(152.0, 0.4, -36.0)
	var tail_mat: ShaderMaterial = root.get_meta("tail_clip_mat") as ShaderMaterial
	var sticker_mat: ShaderMaterial = root.get_meta("sticker_clip_mat") as ShaderMaterial
	if p < 0.875:
		var fade_out: float = 1.0 - smoothstep(0.76, 0.87, p)
		patch.visible = fade_out > 0.001
		if flight <= 0.0001:
			var exposed: float = lerpf(TAPE_REST_EXPOSE, TAPE_PATCH_LEN, pull)
			patch.position = Vector3(82.0 - (TAPE_PATCH_LEN - exposed), 64.5, 0.0)
			patch.rotation = Vector3.ZERO
			tail_mat.set_shader_parameter(&"clip_enabled", true)
			sticker_mat.set_shader_parameter(&"clip_enabled", true)
			tail_mat.set_shader_parameter(&"clip_offset", exposed - 22.0)
			sticker_mat.set_shader_parameter(&"clip_offset", exposed - 20.0)
		else:
			tail_mat.set_shader_parameter(&"clip_enabled", false)
			sticker_mat.set_shader_parameter(&"clip_enabled", false)
			patch.position = Vector3(82.0, 64.5, 0.0).lerp(landing, flight)
			if shelf:
				patch.position.z = landing.z * smoothstep(0.0, 0.36, flight)
			patch.position.y += 41.0 * sin(PI * flight)
			patch.rotation = Vector3(
				(0.68 if shelf else 0.28) * _window(flight, 0.33, 0.49, 0.54, 0.72),
				0.0,
				-0.15 * sin(PI * flight)
			)
		tail_mat.set_shader_parameter(&"albedo_color", Color(0.96, 0.73, 0.15, fade_out * 0.56))
		sticker_mat.set_shader_parameter(&"albedo_color", Color(1.0, 1.0, 1.0, fade_out))
		var em_col: Color = Color("d8a0ff") if (crit and hit > 0.01) else Color("f2d494")
		sticker_mat.set_shader_parameter(&"emission_color", Vector3(em_col.r, em_col.g, em_col.b))
		sticker_mat.set_shader_parameter(&"emission_energy", 0.08 + hit * (1.25 if crit else 0.85))
	else:
		var remerge: float = smoothstep(0.88, 0.985, p)
		var exposed_next: float = lerpf(2.0, TAPE_REST_EXPOSE, remerge)
		var alpha_next: float = smoothstep(0.875, 0.915, p)
		patch.visible = alpha_next > 0.001
		patch.position = Vector3(82.0 - (TAPE_PATCH_LEN - exposed_next), 64.5, 0.0)
		patch.rotation = Vector3.ZERO
		tail_mat.set_shader_parameter(&"clip_enabled", true)
		sticker_mat.set_shader_parameter(&"clip_enabled", true)
		tail_mat.set_shader_parameter(&"clip_offset", exposed_next - 22.0)
		sticker_mat.set_shader_parameter(&"clip_offset", exposed_next - 20.0)
		tail_mat.set_shader_parameter(&"albedo_color", Color(0.96, 0.73, 0.15, alpha_next * 0.56))
		sticker_mat.set_shader_parameter(&"albedo_color", Color(1.0, 1.0, 1.0, alpha_next))
		sticker_mat.set_shader_parameter(&"emission_color", Vector3(0.949, 0.831, 0.580))
		sticker_mat.set_shader_parameter(&"emission_energy", 0.08)
	var blade_mat: StandardMaterial3D = _mat(root, &"blade_mat")
	blade_mat.emission = Color("a8e4ff")
	blade_mat.emission_energy_multiplier = 0.08 + cut * 3.8
	_mat(root, &"dispense_glow_mat").emission_energy_multiplier = 0.28 + 0.16 * idle + pull * (1.0 - flight)
	var fx: Node3D = root.get_meta("feedback_node") as Node3D
	fx.position = body.transform * (landing + Vector3(22.0, 2.6, 0.0))
	var label: Label3D = fx.get_meta("award_label") as Label3D
	var caption: String = "$40" if crit else "$12"
	if label.text != caption:
		label.text = caption
	_burst(root, smoothstep(0.666, 0.95, p), Color("c07bff") if crit else Color("ffca35"))


static func _cut_pose(root: Node3D, p: float, idle: float, shelf: bool) -> void:
	var knife: Node3D = root.get_node(^"Cutter") as Node3D
	# Vertical lift clear of velvet cradles before rotating; two rapid pre-slashes -> 3rd heavy 1.5x golden cut -> align -> vertical seat.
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
	var split: float = smoothstep(0.50, 0.69, p)
	var tremor: float = -1.5 * flick1 - 2.2 * flick2
	var strip: Node3D = root.get_meta("ticket_strip_node") as Node3D
	strip.visible = p > 0.12 and p < 0.70
	_mat(root, &"stock").albedo_color.a = 0.78 * _window(p, 0.12, 0.18, 0.52, 0.70)
	var base_tilt: float = 0.34 if shelf else 0.10
	var halves: Array = strip.get_meta("half_nodes") as Array
	for i: int in range(halves.size()):
		var half: Node3D = halves[i] as Node3D
		var side: float = -1.0 if i == 0 else 1.0
		# Coplanar with the blade's z=0 sweep; halves snap open outward at the exact frame the blade crosses the seam.
		half.position = Vector3(side * (16.4 + 28.0 * split), tremor - 10.0 * split * split, 6.0 * split)
		half.rotation = Vector3(base_tilt + 0.22 * split, -side * 0.62 * split, -side * 0.36 * split)
		half.scale = Vector3.ONE * maxf(0.01, 1.0 - split * split)
	var arc: Node3D = strip.get_meta("slash_node") as Node3D
	arc.visible = trail > 0.001
	arc.scale = Vector3.ONE * maxf(0.01, trail)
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
	root.scale.y = 0.001 * (1.0 - 0.05 * _window(p, 0.3, 0.409, 0.415, 0.48) + 0.02 * _window(p, 0.48, 0.5, 0.51, 0.57))
	var coins: Array = root.get_meta("coin_nodes") as Array
	for i: int in range(coins.size()):
		var coin: Node3D = coins[i] as Node3D
		var site: int = int(coin.get_meta("site"))
		var u: float = clampf((p - 0.431 - float(site) * 0.029) / 0.382, 0.0, 1.0)
		var h: float = 4.0 * u * (1.0 - u) * float(32 + (site * 11) % 15)
		# Separate stacked coins vertically before either disc turns edge-on.
		if i >= 5:
			h += 20.0 * _window(u, 0.0, 0.15, 0.85, 1.0)
		coin.position.y = (coin.get_meta("rest_pos") as Vector3).y + h
		coin.rotation.x = float(coin.get_meta("tilt")) + TAU * smoothstep(0.16, 0.84, u)
	_burst(root, smoothstep(0.48, 0.86, p), Color("ffcd34"))
