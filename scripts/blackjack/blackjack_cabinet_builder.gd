extends RefCounted
class_name BlackjackCabinetBuilder

## 机台正面朝 +Z。refs 按节点名索引，buttons / bill_buttons 直接指向拾取区。
## 不读取游戏状态，灯光、动画和升级外观均属于各自的 rig。
const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const Detail = preload("res://scripts/scene/machined_detail.gd")
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")
const Print = preload("res://scripts/blackjack/card_print.gd")
const Chips = preload("res://scripts/blackjack/casino_chip_builder.gd")
const CLIP = preload("res://assets/shaders/prop_plane_clip.gdshader")
const BOUNDS: AABB = AABB(Vector3(-0.743078, 0, -0.36), Vector3(1.486156, 2.0, 0.962))
const GOLD: Color = Color("#ffdb87")
const MINT: Color = Color("#5fffe1")
const EMERALD: Color = Color("#12df82")
const CRIMSON: Color = Color("#e6294a")
const STACK_HEIGHT: float = 0.154
const GAUGE_WIDTH: float = 0.628
const SHOE_CAPACITY: int = 312

var _geo: Geometry = Geometry.new()
var _textures: Surfaces = Surfaces.new()
var _font: SystemFont = SystemFont.new()
var _shell: StandardMaterial3D
var _well: StandardMaterial3D
var _gold: StandardMaterial3D
var _steel: StandardMaterial3D
var _wine: StandardMaterial3D
var _amber: StandardMaterial3D
var _red: StandardMaterial3D
var _glass: StandardMaterial3D
var _chrome: StandardMaterial3D
var _rubber: StandardMaterial3D
var _chips: Chips = Chips.new()
var _paper: StandardMaterial3D


func _init() -> void:
	_font.font_names = PackedStringArray(["Segoe UI", "Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC"])
	_font.font_weight = 800
	_shell = _mat(Color("#24232f"), 0.36, 0.57, 0.12)
	_textures.apply(_shell, &"slot_powder", 0.18)
	_chrome = _mat(Color("#d9dee1"), 0.26, 0.8, 0.14)
	_textures.apply(_chrome, &"chrome", 0.12)
	_rubber = _mat(Color("#211f29"), 0.89, 0.0)
	_textures.apply(_rubber, &"rubber_rib", 0.38)
	_well = _mat(Color("#0b0912"), 0.58, 0.12)
	_textures.apply(_well, &"polymer", 0.15)
	_gold = _mat(Color("#e8b84b"), 0.32, 0.67, 0.22)
	_textures.apply(_gold, &"slot_brass_fine", 0.11)
	_steel = _mat(Color("#b4b7c6"), 0.31, 0.70, 0.12)
	_textures.apply(_steel, &"brushed", 0.10)
	_wine = _mat(Color("#0d4430"), 0.52, 0.08, 0.22)
	_textures.apply(_wine, &"slot_leather", 0.28)
	_amber = _mat(Color("#ffb747"), 0.26, 0.17, 1.35)
	_red = _mat(EMERALD, 0.24, 0.12, 1.25)
	_glass = _mat(Color("#acddff28"), 0.14, 0.18)
	_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass.render_priority = 1
	_paper = _mat(Color("#fcfcfa"), 0.8, 0.0, 0.45)
	var edges: Image = Image.create(1, 256, false, Image.FORMAT_RGB8)
	edges.fill(Color.WHITE)
	for i: int in range(0, 256, 4):
		edges.set_pixel(0, i, Color("#a5a3a7"))
	edges.generate_mipmaps()
	_paper.albedo_texture = ImageTexture.create_from_image(edges)
	_paper.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_paper.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


func get_cabinet_bounds() -> AABB:
	return BOUNDS


func build_cabinet(parent: Node3D) -> Dictionary:
	var rig: CabinetRig = CabinetRig.new()
	rig.name = "BlackjackCabinetRig"
	parent.add_child(rig)
	var refs: Dictionary = {"rig_root": rig, "buttons": {}, "bill_buttons": {}}
	for id: String in ["CabinetShell", "CrownMarquee", "ShufflerShowcase", "InstrumentBelt",
			"ControlDeck", "ChipDispenserBay"]:
		refs[id] = _node(rig, id)
	_build_shell(refs["CabinetShell"])
	_build_crown(refs["CrownMarquee"], rig, refs)
	_build_showcase(refs["ShufflerShowcase"], refs)
	_build_belt(refs["InstrumentBelt"], refs)
	_build_deck(refs["ControlDeck"], refs)
	_build_cage(refs["ChipDispenserBay"], refs)
	_build_cabinet_trim(rig)
	_build_dispensing_gate(refs["ChipDispenserBay"], refs)
	refs["Mount_CabinetCardCounter"] = _node(rig, "Mount_CabinetCardCounter", Vector3(-0.748, 1.235, 0.448))
	(refs["Mount_CabinetCardCounter"] as Node3D).rotation.y = 0.20
	# 磁控线圈严格居中对齐中央 6 副牌靴，绝不遮挡左右洗牌机。
	refs["Mount_CabinetMagneticCoil"] = _node(rig, "Mount_CabinetMagneticCoil", Vector3(0.0, 1.448, 0.538))
	refs["counter_bracket"] = _box(rig, "CounterBracket", Vector3(-0.678, 1.275, 0.560), Vector3(0.115, 0.048, 0.042), _steel)
	refs["coil_bracket"] = _box(rig, "CoilBracket", Vector3(0.0, 1.388, 0.547), Vector3(0.105, 0.036, 0.008), _well)
	(refs["coil_bracket"] as Node3D).hide()
	rig.stack = refs["ShoeCardStackMesh"]
	rig.gauge = refs["ShoeRatioBar"]
	rig.shoe_ratio = 1.0
	set_upgrade_visuals(refs, false, false)
	return refs


class CabinetRig extends Node3D:
	var phases: Array[StandardMaterial3D] = []
	var jackpot: bool = false
	var fast: bool = false
	var target_ratio: float = 1.0
	var clock: float = 0.0
	var stack: MeshInstance3D
	var gauge: MeshInstance3D
	var shoe_motion: Tween
	var shuffle_motion: Tween
	var shoe_ratio: float = 1.0:
		set(value):
			shoe_ratio = value
			# 只移动中心点，保持进牌底座和仪表左端固定。空仓时避免奇异变换。
			stack.visible = value > 0.0
			gauge.visible = stack.visible
			stack.scale.y = maxf(value, 0.0001)
			stack.position.y = STACK_HEIGHT * 0.5 * value
			gauge.scale.x = maxf(value, 0.0001)
			gauge.position.x = GAUGE_WIDTH * 0.5 * (value - 1.0)

	func cabinet_bounds() -> AABB:
		return BOUNDS

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		clock = fmod(clock + delta * (26.0 if jackpot else (13.0 if fast else 2.2)), TAU)
		for i: int in range(phases.size()):
			var wave: float = 0.5 + 0.5 * sin(clock + i * TAU / 3.0)
			phases[i].emission_energy_multiplier = 0.48 + wave * (3.1 if jackpot else 1.25)


## 模块可直接写入 text。仅在文字改变时测量，避免长金额挤入相邻读数。
class MonitorLabel extends Label3D:
	var max_width: float
	var nominal_size: float
	var last_caption: String

	func _process(_delta: float) -> void:
		if text == last_caption:
			return
		last_caption = text
		var length: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		pixel_size = minf(nominal_size, max_width / maxf(1.0, length))


func set_marquee_jackpot(refs: Dictionary, enabled: bool) -> void:
	var rig: CabinetRig = refs["rig_root"]
	rig.jackpot = enabled


func update_shoe_ratio(refs: Dictionary, ratio: float) -> void:
	var rig: CabinetRig = refs["rig_root"]
	var target: float = clampf(ratio, 0.0, 1.0)
	var label: Label3D = refs["VfdShoeLabel"]
	label.text = "CARDS: %d/%d" % [roundi(target * SHOE_CAPACITY), SHOE_CAPACITY]
	if is_equal_approx(rig.target_ratio, target) and is_equal_approx(rig.shoe_ratio, target):
		return
	rig.target_ratio = target
	if rig.shuffle_motion != null and rig.shuffle_motion.is_running():
		return
	if rig.shoe_motion != null:
		rig.shoe_motion.kill()
	if not rig.is_inside_tree() or DisplayServer.get_name() == "headless" or not rig.is_visible_in_tree():
		rig.shoe_ratio = target
		return
	rig.shoe_motion = rig.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	rig.shoe_motion.tween_property(rig, "shoe_ratio", target, 0.22)


func play_shuffle_animation(refs: Dictionary, owner: Node) -> Tween:
	var rig: CabinetRig = refs["rig_root"]
	var left: Node3D = refs["ShufflerLeftTray"]
	var right: Node3D = refs["ShufflerRightTray"]
	if rig.shoe_motion != null:
		rig.shoe_motion.kill()
	if rig.shuffle_motion != null:
		rig.shuffle_motion.kill()
	var motion: Tween = owner.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	rig.shuffle_motion = motion
	for step: int in range(7):
		var travel: float = 0.0 if step == 6 else (0.043 if step % 2 == 0 else -0.043)
		var duration: float = 0.11 if step in [0, 6] else 0.16
		motion.tween_property(left, "position:y", travel, duration)
		motion.parallel().tween_property(right, "position:y", -travel, duration)
		if step == 0:
			motion.parallel().tween_property(rig, "shoe_ratio", 0.13, 0.31)
		if step == 4:
			motion.parallel().tween_method(_restore_stack.bind(rig), 0.0, 1.0, 0.39)
	motion.tween_callback(_restore_stack.bind(1.0, rig))
	return motion


func _restore_stack(t: float, rig: CabinetRig) -> void:
	rig.shoe_ratio = lerpf(0.13, rig.target_ratio, t)


func stop_motion(refs: Dictionary) -> void:
	var rig: CabinetRig = refs["rig_root"]
	for tween: Tween in [rig.shoe_motion, rig.shuffle_motion]:
		if tween != null:
			tween.kill()
	rig.fast = false
	rig.jackpot = false
	rig.shoe_ratio = rig.target_ratio
	for key: String in ["ShufflerLeftTray", "ShufflerRightTray"]:
		(refs[key] as Node3D).position.y = 0
	(refs["PayoutRotor"] as Node3D).rotation.x = 0.0
	_sync_lift_springs(refs)
	for drop: Node3D in refs["drops"]:
		drop.hide()
	(refs["scanner"] as Node3D).hide()
	for coin: Node3D in refs["bonus_coins"]:
		coin.hide()
	(refs["ExitLamp"] as StandardMaterial3D).emission_energy_multiplier = 0.32


func animate_drive(refs: Dictionary, delta: float, time: float, feeding: bool, bonus: float) -> void:
	var rig: CabinetRig = refs["rig_root"]
	var shuffling: bool = rig.shuffle_motion != null and rig.shuffle_motion.is_running()
	rig.fast = shuffling or feeding
	var pulse: float = 0.5 + 0.5 * sin(rig.clock)
	var power: float = 0.65 + pulse * (3.2 if rig.jackpot else (1.45 if rig.fast else 0.46))
	_red.emission_energy_multiplier = power
	_amber.emission_energy_multiplier = power * 0.83
	var sensor: StandardMaterial3D = refs["ShufflePulseMat"]
	sensor.emission_energy_multiplier = power
	for i: int in range(8):
		var led: StandardMaterial3D = refs["track_lights"][i]
		var wave: float = maxf(0, cos(rig.clock - i * 0.78))
		led.emission_energy_multiplier = 0.35 + wave * wave * (2.8 if shuffling else 0.7)
	for i: int in range(4):
		var roller: Node3D = refs["rollers"][i]
		var speed: float = 29.0 if shuffling else 1.75 * maxf(0.0, sin(time * 1.9 + i * 0.23))
		roller.rotate_x(delta * speed * (-1 if i < 2 else 1))
	_sync_lift_springs(refs)
	if shuffling:
		for gear: Node3D in refs["drive_gears"]:
			gear.rotate_z(delta * float(gear.get_meta("speed")))
	var scanner: Node3D = refs["scanner"]
	scanner.visible = bonus > 0
	if scanner.visible or bool(refs["bonus_active"]):
		refs["bonus_active"] = scanner.visible
		scanner.position.x = 0.135 * sin(bonus * 15)
		for i: int in range(8):
			var coin: Node3D = refs["bonus_coins"][i]
			var t: float = clampf((0.50 - bonus - 0.012 * i) / 0.32, 0, 1)
			coin.visible = t > 0 and t < 1
			if coin.visible:
				coin.position = Vector3((i - 3.5) * 0.052 * t, 0.034 + 0.39 * t * (1 - t), 0.068)
				coin.rotation.y = TAU * t + i
				coin.scale = Vector3.ONE * sin(t * PI)
	for i: int in range(2):
		var lamp: StandardMaterial3D = refs["gold_leds"][i]
		lamp.emission_energy_multiplier = 2.8 + 2.6 * sin(time * 54 + i * PI) if bonus > 0 else 0.48


func feed_note(refs: Dictionary, amount: int) -> Node3D:
	var unit: Node3D = refs["BillAcceptor"]
	var mouth: Vector3 = Vector3(0, 0.036, 0.027)
	var normal: Vector3 = -unit.global_basis.z.normalized()
	var inks: Array[ShaderMaterial] = []
	for tint: Color in [Color("eeefc7"), Color("155542")]:
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = CLIP
		mat.set_shader_parameter(&"albedo_color", tint)
		mat.set_shader_parameter(&"clip_enabled", true)
		mat.set_shader_parameter(&"clip_world_space", true)
		mat.set_shader_parameter(&"clip_normal", normal)
		mat.set_shader_parameter(&"clip_offset", normal.dot(unit.to_global(mouth)))
		mat.set_shader_parameter(&"emission_color", tint)
		mat.set_shader_parameter(&"emission_energy", 0.42)
		inks.append(mat)
	var note: Node3D = _node(unit, "Deposit", mouth + Vector3(0, -0.068, 0.19))
	_box(note, "Paper", Vector3.ZERO, Vector3(0.207, 0.001, 0.105), inks[0], 0)
	_box(note, "Border", Vector3.UP * 0.0007, Vector3(0.2, 0.0004, 0.098), inks[1], 0)
	_box(note, "Print", Vector3.UP * 0.0011, Vector3(0.19, 0.0004, 0.089), inks[0], 0)
	_part(note, "Value", Vector3.UP * 0.0016, _geo.lettering("$%d" % amount, 0.048), inks[1]).rotation.x = -PI / 2
	for s: int in [-1, 1]:
		for j: int in range(4):
			_box(note, "Stripe", Vector3(s * (0.07 + j * 0.005), 0.0015, 0),
				Vector3(0.002, 0.0003, 0.076), inks[1], 0)
	note.rotation = Vector3(0.55, -0.12, -0.08)
	var tween: Tween = note.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(note, "position", mouth + Vector3(0, -0.017, 0.058), 0.26)
	tween.parallel().tween_property(note, "rotation", Vector3(0.285, 0, 0), 0.26)
	tween.tween_property(note, "position", mouth + Vector3(0, 0.018, -0.061), 0.35)
	tween.tween_callback(note.queue_free)
	return note


func animate_drops(refs: Dictionary, remaining: float) -> void:
	var exit: StandardMaterial3D = refs["ExitLamp"]
	exit.emission_energy_multiplier = 0.32 + 2.0 * sin(PI * remaining)
	(refs["PayoutRotor"] as Node3D).rotation.x = -TAU * remaining
	for i: int in range(5):
		var chip: Node3D = refs["drops"][i]
		var t: float = (1.0 - remaining - i * 0.055) / 0.76
		chip.visible = t > 0 and t < 1
		if not chip.visible:
			continue
		var flight: float = minf(1, t * 2.5)
		var bounce: float = maxf(0, 1 - t) * absf(sin((t - 0.4) * 14)) * 0.032 if t > 0.4 else 0.0
		chip.position = Vector3((i - 1.5) * 0.073, 0.28 - 0.054 * flight * flight + bounce,
			0.598 + 0.072 * flight)
		chip.rotation = Vector3((1.0 - flight) * 0.48, i + 1.8 * flight, 0)
		chip.scale = Vector3.ONE * (1.0 - smoothstep(0.82, 1.0, t))


func set_upgrade_visuals(refs: Dictionary, counter: bool, high_bill: bool) -> void:
	(refs["counter_bracket"] as Node3D).visible = counter
	(refs["HighBillBlankPlate"] as Node3D).visible = not high_bill
	(refs["HighBillGroup"] as Node3D).visible = high_bill
	(refs["ReshuffleLock"] as Node3D).visible = not counter
	for id: String in ["Bill_100Area", "ReshuffleBtnArea"]:
		var area: Area3D = refs[id]
		var enabled: bool = high_bill if id == "Bill_100Area" else counter
		area.input_ray_pickable = enabled
		area.collision_layer = 1 if enabled else 0


func _build_shell(body: Node3D) -> void:
	_box(body, "Back", Vector3(0, 1.032, -0.17), Vector3(1.43, 1.834, 0.38), _shell, 0.026)
	_box(body, "Base", Vector3(0, 0.08, 0.085), Vector3(1.39, 0.096, 0.87), _shell, 0.016)
	_box(body, "KickTrim", Vector3(0, 0.068, 0.518), Vector3(1.368, 0.011, 0.014), _gold)
	_frame(body, Vector3(0, 1.02, 0.285), Vector2(1.38, 1.81), Vector2(1.282, 1.755), 0.53, _shell, 0.019).name = "Door"
	for side: int in [-1, 1]:
		for z: float in [-0.276, 0.36]:
			_part(body, "Foot", Vector3(side * 0.58, 0.018, z), _geo.cylinder(0.054, 0.036), _rubber)
		var column: Node3D = _node(body, "Rail", Vector3(side * 0.689, 1.02, 0))
		_box(column, "Side", Vector3(-side * 0.016, 0, 0.27), Vector3(0.084, 1.81, 0.54), _shell, 0.012)
		_box(column, "Channel", Vector3(0, 0, 0.555), Vector3(0.068, 1.81, 0.058), _steel, 0.009)
		_box(column, "Gasket", Vector3(0, 0, 0.583), Vector3(0.047, 1.79, 0.006), _well)
		_part(column, "Neon", Vector3(0, 0, 0.586), _geo.cylinder(0.010, 1.747), _red)
		_halo(column, Vector3(0, 0, 0.597), Vector2(0.062, 1.77), EMERALD, 0.24)
		var pins: Array[Vector3] = []
		for y: float in [-0.884, -0.364, 0.109, 0.636, 0.884]:
			_box(column, "Collar", Vector3(0, y, 0.574), Vector3(0.070, 0.032, 0.044), _gold, 0.005)
			for x: float in [-0.021, 0.021]:
				pins.append(Vector3(x, y, 0.596))
		_repeat(column, "Rivets", pins, _geo.dome(0.0045, 0.003), _chrome, PI / 2)
		var panel: Node3D = _node(column, "ServicePanel", Vector3(side * 0.026, 0, 0.065))
		panel.rotation.y = side * PI * 0.5
		_frame(panel, Vector3.ZERO, Vector2(0.62, 1.596), Vector2(0.601, 1.565), 0.012, _steel)
		_bolts(panel, Vector3(0, 0, 0.006), Vector2(0.565, 1.52))
		var vents: Array[Vector3] = []
		for i: int in range(10):
			vents.append(Vector3(0, -0.67 + i * 0.032, 0.004))
			vents.append(Vector3(0, 0.67 - i * 0.032, 0.004))
		_repeat(panel, "Louvers", vents, _geo.box(Vector3(0.41, 0.018, 0.018), 0.003), _well, -0.42)
		_box(panel, "SerialPlate", Vector3(0, 0, 0.005), Vector3(0.39, 0.151, 0.01), _steel)
		_label(panel, "Model", Vector3(0, 0.025, 0.011), "ROYAL   /   21", 0.052, Color.BLACK)
		_label(panel, "Serial", Vector3(0, -0.034, 0.011), "R21    6D   •   N° 00884", 0.023, Color.BLACK)
		_bolts(panel, Vector3(0, 0, 0.011), Vector2(0.353, 0.119))
	for y: float in [0.372, 1.025, 1.576]:
		var hinge: Node3D = _node(body, "Hinge", Vector3(-0.644, y, 0.571))
		_box(hinge, "Leaf", Vector3(-0.004, 0, -0.021), Vector3(0.038, 0.175, 0.024), _steel)
		for j: int in range(-2, 3):
			_part(hinge, "Knuckle", Vector3(0, j * 0.032, 0), _geo.cylinder(0.015, 0.030), _chrome if j % 2 == 0 else _steel)
		for end: int in [-1, 1]:
			_part(hinge, "PinCap", Vector3(0, end * 0.084, 0), _geo.cylinder(0.0155, 0.008), _gold)
	var lock: Node3D = _node(body, "SecurityLock", Vector3(0.607, 0.434, 0.551))
	_box(lock, "Socket", Vector3.ZERO, Vector3(0.086, 0.311, 0.028), _well, 0.011)
	_frame(lock, Vector3(0, 0, 0.012), Vector2(0.087, 0.31), Vector2(0.075, 0.297), 0.012, _chrome)
	_part(lock, "Spindle", Vector3(0, 0, 0.024), _geo.cylinder(0.021, 0.032), _steel).rotation.x = PI / 2
	_box(lock, "THandle", Vector3(0, 0, 0.043), Vector3(0.028, 0.132, 0.026), _chrome, 0.01)
	for y: float in [-0.106, 0.106]:
		_part(lock, "AuditLock", Vector3(0, y, 0.018), _geo.cylinder(0.022, 0.012), _chrome).rotation.x = PI / 2
		_part(lock, "Keyway", Vector3(0, y, 0.024), _geo.cylinder(0.013, 0.003), _well).rotation.x = PI / 2
		_part(lock, "Pin", Vector3(0, y, 0.026), _geo.cylinder(0.007, 0.002), _gold).rotation.x = PI / 2
		for j: int in range(7):
			var offset: Vector2 = Vector2.from_angle(j * TAU / 7) * 0.012
			_part(lock, "Tumbler", Vector3(offset.x, y + offset.y, 0.026), _geo.cylinder(0.0026, 0.002), _gold).rotation.x = PI / 2


func _build_cabinet_trim(rig: Node3D) -> void:
	var d: Detail = Detail.new()
	var bronze: StandardMaterial3D = Detail.bronze()
	# 扇形角花、黑漆衬底和两侧连续的阶梯线脚。
	for side: int in [-1, 1]:
		for y: int in [1681, 1899]:
			var medallion: Vector3 = Vector3(side * 631, y, 573)
			d.disc(medallion, 22, 9, _well)
			d.ring(medallion + Vector3.BACK * 5, 21, 17, 5, bronze)
			d.block(medallion + Vector3.BACK * 6, Vector3(17, 17, 5), _gold, 2, Basis(Vector3.BACK, PI / 4))
			d.screw(medallion + Vector3.BACK * 9, 4, _chrome, _well)
		for y: int in [135, 651, 1129, 1656]:
			for j: int in range(3):
				d.block(Vector3(side * 686, y + (j - 1) * 9, 596), Vector3(65 - 14 * j, 5, 5), bronze, 1)
		for y: int in [1196, 1600]:
			var corner: Vector3 = Vector3(side * 620, y, 562)
			d.block(corner, Vector3(43, 54, 8), bronze, 4)
			d.block(corner + Vector3.BACK * 5, Vector3(34, 43, 5), _shell, 3)
			d.screw(corner + Vector3.BACK * 8, 10, _gold, _well)
		for i: int in range(3):
			d.block(Vector3(side * (622 + i * 7), 1398, 564), Vector3(3, 317 - 31 * i, 4), bronze, 1)
		# 护角包住出筹口两侧，留出落筹轨迹与取料空间。
		for j: int in range(4):
			d.block(Vector3(side * (493 - j * 8), 245, 549), Vector3(7, 95 - j * 15, 13), bronze, 2)
		d.block(Vector3(side * 408, 227, 718), Vector3(55, 59, 33), bronze, 8)
		d.screw(Vector3(side * 408, 228, 735), 10, _chrome, _well)
	d.block(Vector3(0, 1943, 598), Vector3(1380, 12, 8), bronze, 3)
	d.block(Vector3(0, 1932, 599), Vector3(1350, 3, 5), _gold, 1)
	d.rim(Vector3(0, 1398, 564), Vector2(1199, 460), 5, 6, 18, bronze)
	d.rim(Vector3(0, 465, 553), Vector2(1098, 175), 8, 11, 18, bronze)
	d.finish(rig, "DecoMouldings")


func _build_crown(crown: Node3D, rig: CabinetRig, refs: Dictionary) -> void:
	_box(crown, "LightBox", Vector3(0, 1.802, 0.281), Vector3(1.38, 0.27, 0.536), _shell, 0.015)
	_part(crown, "Cornice", Vector3(0, 1.944, 0.12), _geo.visor(1.46, 0.052, 0.96, 0.006, 0.004), _shell)
	_box(crown, "GiltLip", Vector3(0, 1.912, 0.586), Vector3(1.45, 0.011, 0.028), _gold)
	_box(crown, "Tier", Vector3(0, 1.973, 0.09), Vector3(1.41, 0.012, 0.876), _gold, 0.006)
	_box(crown, "Cap", Vector3(0, 1.988, 0.10), Vector3(1.38, 0.024, 0.854), _shell, 0.009)
	_frame(crown, Vector3(0, 1.79, 0.548), Vector2(1.38, 0.256), Vector2(1.222, 0.182), 0.044, _gold)
	_frame(crown, Vector3(0, 1.79, 0.568), Vector2(1.282, 0.244), Vector2(1.236, 0.194), 0.012, _well)
	var print_mat: StandardMaterial3D = _mat(Color.WHITE, 0.8, 0.0)
	print_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	print_mat.albedo_color = Color("#0b3a28")
	print_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_part(crown, "MarqueePrint", Vector3(0, 1.79, 0.55), _geo.quad(Vector2(1.23, 0.19)), print_mat)
	# 复用全局 SubViewport 队列，灯箱只烘焙一次，完成后释放视口。
	Surfaces.enqueue_viewport_bake(crown, Vector2i(2460, 380), MarqueeArt.new,
		_apply_print.bind(print_mat), 0, true, crown.is_inside_tree)
	refs["MarqueePrintMat"] = print_mat
	for phase: int in range(3):
		rig.phases.append(_mat(Color("#ffbd56"), 0.24, 0.1, 1.0 + phase * 0.25))
	refs["MarqueePhaseMats"] = rig.phases
	_pane(crown, Vector3(0, 1.79, 0.563), Vector2(1.23, 0.19))
	var bulbs: Array[Vector3] = []
	for i: int in range(21):
		bulbs.append(Vector3((i - 10) * 0.059, 1.899, 0.577))
	for i: int in range(21):
		bulbs.append(Vector3((10 - i) * 0.059, 1.681, 0.577))
	_repeat(crown, "Sockets", bulbs, _geo.cylinder(0.012, 0.009), _gold, PI * 0.5)
	for phase: int in range(3):
		var points: Array[Vector3] = []
		for i: int in range(phase, bulbs.size(), 3):
			points.append(bulbs[i] + Vector3.BACK * 0.004)
		_repeat(crown, "Bulbs%d" % phase, points, _geo.dome(0.008, 0.008), rig.phases[phase], PI * 0.5)


static func _apply_print(texture: ImageTexture, material: StandardMaterial3D) -> void:
	material.albedo_color = Color.WHITE
	material.albedo_texture = texture


class MarqueeArt extends Control:
	var serif: SystemFont = SystemFont.new()

	func _draw() -> void:
		serif.font_names = PackedStringArray(["Georgia", "Cambria", "DejaVu Serif"])
		serif.font_weight = 800
		for y: int in range(380):
			var tint: float = sin(PI * y / 380.0)
			draw_line(Vector2(0, y), Vector2(2460, y), Color("#071c15").lerp(Color("#0f5a3e"), tint), 1.0)
		for side: int in [-1, 1]:
			var center: Vector2 = Vector2(1230 + side * 1030, 190)
			for i: int in range(24):
				var ray: Vector2 = Vector2.from_angle(i * TAU / 24.0)
				draw_line(center + 124 * ray, center + 210 * ray, Color("#3a8561"), 3.0)
			draw_circle(center, 123, GOLD)
			draw_circle(center, 115, Color("#0a2119"))
			draw_arc(center, 102, 0, TAU, 64, Color("#c78c4c"), 3)
			var ink: Color = GOLD if side < 0 else CRIMSON
			for x: int in [-1, 1]:
				draw_circle(center + Vector2(31 * x, -23 * side), 40, ink)
			draw_colored_polygon(PackedVector2Array([center + Vector2(-66, 0), center + Vector2(66, 0),
				center + Vector2(0, side * 68)]), ink)
			if side < 0:
				draw_colored_polygon(PackedVector2Array([center, center + Vector2(-31, 78), center + Vector2(31, 78)]), ink)
			for i: int in range(3):
				var start: Vector2 = Vector2(1230 + side * (492 + 55 * i), 290 + i * 12)
				draw_line(start, Vector2(1230 + side * 819, start.y), GOLD, 4)
		draw_rect(Rect2(27, 26, 2406, 328), Color("#dc9b52"), false, 5.0)
		_title("ROYAL 21", 222, 224, 1280)
		_title("BLACK MARKET  •  SIX DECKS", 316, 58, 910)

	func _title(caption: String, baseline: int, px: int, width: int) -> void:
		var length: float = serif.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		draw_set_transform(Vector2(1230 - width * 0.5, baseline), 0, Vector2(width / length, 1))
		draw_string_outline(serif, Vector2(0, 8), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 10, Color("#180814"))
		draw_string(serif, Vector2(0, 6), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color("#ae612b"))
		draw_string(serif, Vector2.ZERO, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color("#ffe694"))
		draw_set_transform(Vector2.ZERO)


func _build_showcase(window: Node3D, refs: Dictionary) -> void:
	_box(window, "Lining", Vector3(0, 1.398, 0.174), Vector3(1.30, 0.54, 0.04), _wine)
	for y: float in [1.154, 1.642]:
		_box(window, "Shelf", Vector3(0, y, 0.278), Vector3(1.31, 0.046, 0.525), _shell)
		_box(window, "WarmStrip", Vector3(0, y, 0.205), Vector3(1.16, 0.063, 0.012), _amber)
	_frame(window, Vector3(0, 1.398, 0.52), Vector2(1.35, 0.54), Vector2(1.19, 0.45), 0.067, _shell)
	_frame(window, Vector3(0, 1.398, 0.551), Vector2(1.236, 0.496), Vector2(1.194, 0.454), 0.022, _gold)
	_bolts(window, Vector3(0, 1.398, 0.565), Vector2(1.205, 0.467))
	var pulse: StandardMaterial3D = _mat(Color("#ffb43c"), 0.3, 0.1, 0.8)
	refs["ShufflePulseMat"] = pulse
	refs["rollers"] = []
	refs["drive_gears"] = []
	refs["return_springs"] = []
	_build_transmission(window, refs)
	refs["track_lights"] = []
	for i: int in range(8):
		var diode: StandardMaterial3D = _mat(MINT, 0.24, 0, 0.48)
		refs["track_lights"].append(diode)
		for side: int in [-1, 1]:
			_box(window, "OpticalGate", Vector3(side * 0.559, 1.248 + i * 0.041, 0.45),
				Vector3(0.018, 0.019, 0.009), diode)
	for side: int in [-1, 1]:
		_box(window, "Reveal", Vector3(0.607 * side, 1.398, 0.345), Vector3(0.038, 0.46, 0.332), _well)
		_box(window, "Strip", Vector3(0.579 * side, 1.398, 0.453), Vector3(0.011, 0.451, 0.015), pulse)
		_halo(window, Vector3(0.579 * side, 1.398, 0.465), Vector2(0.072, 0.49), GOLD, 0.31)
		_build_lift(window, side, pulse, refs)
	_build_shoe(window, refs)
	var light: OmniLight3D = OmniLight3D.new()
	light.name = "ShowcaseLight"
	light.position = Vector3(0, 1.575, 0.49)
	light.light_color = Color("#ffda98")
	light.light_energy = 0.51
	light.omni_range = 0.74
	light.shadow_enabled = false
	window.add_child(light)
	refs[light.name] = light
	refs["lights"] = [light]
	_pane(window, Vector3(0, 1.398, 0.547), Vector2(1.20, 0.46))


func _build_transmission(window: Node3D, refs: Dictionary) -> void:
	var d: Detail = Detail.new()
	var bronze: StandardMaterial3D = Detail.bronze()
	d.rim(Vector3(0, 1398, 199), Vector2(448, 416), 12, 14, 57, bronze)
	for side: int in [-1, 1]:
		var x: float = side * 156
		# 成对啮合的 20 / 12 齿传动轮，节距相同，反向转速按齿数比换算。
		for i: int in range(2):
			var center: Vector3 = Vector3(x, 1460 + i * 80, 252)
			var teeth: int = 20 if i == 0 else 12
			var pitch: float = teeth * 2.5
			d.disc(center - Vector3.BACK * 43, pitch + 13, 34, _shell)
			d.ring(center - Vector3.BACK * 23, pitch + 10, pitch + 6, 9, bronze)
			d.disc(center - Vector3.BACK * 15, 10, 47, _chrome)
			var gear: Node3D = _node(window, "ReductionGear", center * 0.001)
			gear.set_meta("speed", side * (3.0 if i == 0 else -5.0))
			gear.rotation.z = PI / teeth if i == 1 else 0.0
			refs["drive_gears"].append(gear)
			_build_gear(gear, teeth, pitch, _gold if i == 0 else _steel)
		d.disc(Vector3(side * 132, 1340, 213), 15, 44, _shell)
		d.ring(Vector3(side * 132, 1340, 235), 14, 7, 8, _gold)
		d.wire(PackedVector3Array([Vector3(side * 260, 1550, 250), Vector3(side * 240, 1500, 230),
			Vector3(side * 231, 1440, 228), Vector3(side * 215, 1390, 228),
			Vector3(side * 182, 1362, 228), Vector3(side * 146, 1342, 251),
			Vector3(side * 132, 1340, 246), Vector3(side * 132, 1340, 229)]), 6, bronze)
		d.block(Vector3(side * 559, 1398, 437), Vector3(32, 348, 16), _shell, 6)
		for i: int in range(8):
			d.rim(Vector3(side * 559, 1248 + i * 41, 448), Vector2(26, 27), 4, 7, 5, bronze)
		for i: int in range(5):
			d.block(Vector3(side * 177, 1232 + 15 * i, 213), Vector3(60, 7, 19), _well, 2)
	d.finish(window, "Gearbox")


func _build_gear(gear: Node3D, teeth: int, pitch: float, metal: Material) -> void:
	var d: Detail = Detail.new()
	d.ring(Vector3.ZERO, pitch - 4, pitch - 10, 11, metal)
	for i: int in range(teeth):
		var rot: Basis = Basis(Vector3.BACK, i * TAU / teeth)
		d.block(rot.y * (pitch - 1.5), Vector3(6.5, 10, 10), metal, 1.2, rot)
	for i: int in range(5):
		var rot: Basis = Basis(Vector3.BACK, i * TAU / 5)
		d.block(rot.y * pitch * 0.48, Vector3(7, pitch - 14, 7), metal, 1.4, rot)
	d.disc(Vector3.ZERO, 13, 17, Detail.bronze())
	d.screw(Vector3(0, 0, 9), 8, _chrome, _well)
	d.finish(gear, "SpokedWheel")


func _sync_lift_springs(refs: Dictionary) -> void:
	for i: int in range(2):
		var tray: Node3D = refs["ShufflerLeftTray" if i == 0 else "ShufflerRightTray"]
		var springs: Node3D = refs["return_springs"][i]
		springs.scale.y = (0.098 - tray.position.y) / 0.098


func _build_lift(window: Node3D, side: int, pulse: StandardMaterial3D, refs: Dictionary) -> void:
	var drive: Node3D = _node(window, "LiftDrive", Vector3(side * 0.366, 1.353, 0.371))
	_box(drive, "Motor", Vector3(0, 0.218, -0.021), Vector3(0.338, 0.083, 0.232), _shell, 0.012)
	_box(drive, "Escutcheon", Vector3(0, 0.222, 0.096), Vector3(0.309, 0.056, 0.009), _gold)
	_box(drive, "Face", Vector3(0, 0.222, 0.102), Vector3(0.298, 0.045, 0.006), _well)
	_label(drive, "Serial", Vector3(0, 0.222, 0.106), "SHUFFLE  /  L" if side < 0 else "SHUFFLE  /  R", 0.029, GOLD)
	_part(drive, "Axle", Vector3(0, 0.161, 0.030), _geo.cylinder(0.009, 0.27), _steel).rotation.z = PI * 0.5
	var id: String = "ShufflerLeftTray" if side < 0 else "ShufflerRightTray"
	var tray: Node3D = _node(drive, id)
	refs[id] = tray
	for s: int in [-1, 1]:
		var x: float = s * 0.139
		_part(drive, "Guide", Vector3(x, 0, 0), _geo.cylinder(0.012, 0.36), _steel)
		_part(drive, "Bush", Vector3(x, -0.135, 0), _geo.cylinder(0.021, 0.084), _gold)
		_part(tray, "Slider", Vector3(x, 0, 0), _geo.cylinder(0.022, 0.068), _shell)
		_part(tray, "Band", Vector3(x, 0, 0), _geo.cylinder(0.023, 0.011), pulse)
		_box(drive, "Fork", Vector3(x, 0.17, 0.028), Vector3(0.028, 0.059, 0.058), _gold)
		var roller: Node3D = _node(drive, "FeedRoller", Vector3(s * 0.072, 0.161, 0.03))
		refs["rollers"].append(roller)
		_part(roller, "Tire", Vector3.ZERO, _geo.cylinder(0.022, 0.074), _rubber).rotation.z = PI / 2
		var tread: Detail = Detail.new()
		for j: int in range(6):
			var rot: Basis = Basis(Vector3.RIGHT, j * PI / 3)
			tread.block(rot.z * 22, Vector3(59, 3, 1), _gold, 0, rot)
		tread.finish(roller, "Tread")
		_part(drive, "AxleNut", Vector3(x, 0.17, 0.063), _geo.hex_prism(0.012, 0.014), _chrome).rotation.x = PI / 2
		_part(drive, "Hub", Vector3(s * 0.072, 0.161, 0.030), _geo.cylinder(0.023, 0.012), _steel).rotation.z = PI * 0.5
	var springs: Node3D = _node(drive, "ReturnSprings", Vector3.UP * 0.135)
	refs["return_springs"].append(springs)
	var d: Detail = Detail.new()
	for s: int in [-1, 1]:
		var helix: PackedVector3Array = PackedVector3Array()
		for i: int in range(97):
			var a: float = i * TAU / 12.0
			helix.append(Vector3(s * 139 + cos(a) * 16, -98.0 * i / 96, sin(a) * 16))
		d.wire(helix, 2.4, _chrome)
	d.finish(springs, "Coils")
	for s: int in [-1, 1]:
		var x: float = s * 139
		for y: int in [-170, -111, -99, 139]:
			d.disc(Vector3(x, y, 0), 23, 8, Detail.bronze(), Basis.IDENTITY)
		d.block(Vector3(x, -166, 0), Vector3(64, 19, 84), _shell, 5)
		d.screw(Vector3(x, -166, 42), 6, _gold, _well)
		d.screw(Vector3(s * 138, 222, 106), 6, _gold, _well)
		d.block(Vector3(s * 157, 222, 8), Vector3(29, 86, 212), Detail.bronze(), 8)
	d.rim(Vector3(0, 222, 106), Vector2(308, 56), 5, 6, 9, Detail.bronze())
	d.finish(drive, "BearingSeats")
	for s: int in [-1, 1]:
		for y: int in [-32, 32]:
			d.disc(Vector3(s * 139, y, 0), 24, 9, Detail.bronze(), Basis.IDENTITY)
		d.screw(Vector3(s * 139, 0, 23), 7, _chrome, _well)
	d.finish(tray, "SliderCollars")
	var cradle: Node3D = _node(tray, "Cradle")
	cradle.rotation.x = 1.08
	_box(cradle, "Tray", Vector3.ZERO, Vector3(0.277, 0.026, 0.201), _gold, 0.008)
	_box(cradle, "Bed", Vector3(0, 0.013, 0), Vector3(0.228, 0.013, 0.189), _well)
	_box(cradle, "Packet", Vector3(0, 0.037, 0), Vector3(0.108, 0.035, 0.151), _paper)
	# 展示用固定样牌，与实际牌局、发牌顺序无关。
	var face: Texture2D = Print.get_card_face_texture(1, 0) if side < 0 else Print.get_card_face_texture(13, 1)
	_card(cradle, face, 0.055, Vector2(0.108, 0.151))
	for s: int in [-1, 1]:
		_box(cradle, "Clamp", Vector3(s * 0.074, 0.039, 0), Vector3(0.019, 0.052, 0.145), _steel)
		_box(cradle, "Track", Vector3(s * 0.074, 0.066, 0), Vector3(0.006, 0.002, 0.116), _well)
		for z: int in [-63, 63]:
			d.screw(Vector3(s * 74, 65, z), 6, _gold, _well, Detail.TOP)
		d.block(Vector3(s * 97, 28, 0), Vector3(18, 19, 155), Detail.bronze(), 5)
		for j: int in range(-4, 5):
			d.block(Vector3(s * 97, 38, j * 15), Vector3(16, 5, 6), _shell, 1)
	d.finish(cradle, "ClampShoes")
	_box(cradle, "Stop", Vector3(0, 0.03, 0.088), Vector3(0.22, 0.044, 0.012), _shell)
	_box(cradle, "Sensor", Vector3(0, 0.042, 0.095), Vector3(0.13, 0.008, 0.004), pulse)


func _build_shoe(window: Node3D, refs: Dictionary) -> void:
	_box(window, "Pedestal", Vector3(0, 1.209, 0.352), Vector3(0.33, 0.072, 0.327), _shell, 0.008)
	_box(window, "Heel", Vector3(0, 1.28, 0.303), Vector3(0.17, 0.105, 0.07), _gold).rotation.x = 0.73
	var shoe: Node3D = _node(window, "SixDeckShoe", Vector3(0, 1.328, 0.325))
	shoe.rotation.x = 0.79
	_box(shoe, "Bed", Vector3(0, -0.01, 0), Vector3(0.189, 0.02, 0.19), _gold)
	_box(shoe, "Pad", Vector3(0, -0.003, 0), Vector3(0.16, 0.006, 0.17), _well)
	for side: int in [-1, 1]:
		var x: float = side * 0.072
		_box(shoe, "Acrylic", Vector3(x, 0.085, 0), Vector3(0.011, 0.17, 0.181), _glass)
		_box(shoe, "Lip", Vector3(x, 0.17, 0), Vector3(0.012, 0.006, 0.18), _gold)
		_box(shoe, "Runner", Vector3(x, 0.085, 0.09), Vector3(0.017, 0.17, 0.009), _steel)
		for i: int in range(7):
			_box(shoe, "Scale", Vector3(x, i * STACK_HEIGHT / 6.0, 0.095), Vector3(0.014, 0.003, 0.003), _well, 0.0)
	_box(shoe, "Guard", Vector3(0, 0.079, 0.087), Vector3(0.134, 0.158, 0.005), _glass)
	var d: Detail = Detail.new()
	for side: int in [-1, 1]:
		d.block(Vector3(side * 86, 82, 0), Vector3(12, 164, 32), Detail.bronze(), 4)
		for y: int in [9, 162]:
			d.block(Vector3(side * 73, y, 91), Vector3(27, 16, 15), Detail.bronze(), 3)
			d.screw(Vector3(side * 73, y, 99), 5, _chrome, _well)
		for y: int in [28, 130]:
			d.block(Vector3(side * 80, y, -1), Vector3(25, 9, 182), _gold, 2)
	d.finish(shoe, "GuideBrackets")
	var stack: MeshInstance3D = _box(shoe, "ShoeCardStackMesh", Vector3.ZERO, Vector3(0.108, STACK_HEIGHT, 0.151), _paper)
	refs[stack.name] = stack
	_card(stack, Print.get_card_back_texture(), STACK_HEIGHT * 0.5 + 0.0005, Vector2(0.108, 0.151))
	var cut_mat: StandardMaterial3D = _mat(CRIMSON, 0.28, 0.10, 1.15)
	var cut: MeshInstance3D = _box(shoe, "CutCardMesh", Vector3(0, 0.038, 0.091), Vector3(0.126, 0.005, 0.003), cut_mat)
	refs[cut.name] = cut
	_halo(cut, Vector3(0, 0, 0.002), Vector2(0.155, 0.034), CRIMSON, 0.34)
	_frame(window, Vector3(0, 1.212, 0.516), Vector2(0.33, 0.066), Vector2(0.31, 0.05), 0.009, _gold)
	_label(window, "ShoePlate", Vector3(0, 1.212, 0.518), "6-DECK  SHOE", 0.036, GOLD)


func _card(parent: Node3D, print_tex: Texture2D, y: float, size: Vector2) -> void:
	var stock: StandardMaterial3D = _mat(Color.WHITE, 0.75, 0, 0.46)
	stock.albedo_texture = print_tex
	stock.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	stock.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_part(parent, "TopCard", Vector3(0, y, 0), _geo.rounded_disc(size, 0.009), stock).rotation.x = -PI * 0.5


func _build_belt(belt: Node3D, refs: Dictionary) -> void:
	belt.position = Vector3(0, 1.004, 0.525)
	_box(belt, "Chassis", Vector3(0, 0, -0.214), Vector3(1.36, 0.258, 0.436), _shell, 0.009)
	for side: int in [-1, 1]:
		_box(belt, "Trim", Vector3(0, side * 0.123, 0.014), Vector3(1.305, 0.01, 0.038), _gold)
	var monitor: Node3D = _node(belt, "StatsMonitorScreen", Vector3(-0.245, 0, 0.007))
	refs[monitor.name] = monitor
	_pane(monitor, Vector3(0, 0, 0.024), Vector2(0.697, 0.185))
	_frame(monitor, Vector3(0, 0, 0.014), Vector2(0.738, 0.223), Vector2(0.704, 0.191), 0.029, _steel)
	_frame(monitor, Vector3(0, 0, 0.014), Vector2(0.708, 0.195), Vector2(0.693, 0.181), 0.019, _gold)
	_part(monitor, "Hood", Vector3(0, 0.11, 0.027), _geo.visor(0.744, 0.012, 0.052, 0.003, 0.012), _shell)
	var display: StandardMaterial3D = _mat(Color.WHITE, 1.0, 0)
	display.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	display.albedo_texture = _textures.vfd_backdrop()
	_part(monitor, "VfdGlass", Vector3(0, 0, 0.009), _geo.quad(Vector2(0.704, 0.192)), display)
	refs["VfdChipsLabel"] = _label(monitor, "VfdChipsLabel", Vector3(-0.164, 0.048, 0.012), "CHIPS: $0", 0.044, GOLD, 0.272)
	refs["VfdShoeLabel"] = _label(monitor, "VfdShoeLabel", Vector3(0.159, 0.048, 0.012), "CARDS: 312/312", 0.036, MINT, 0.292)
	refs["VfdStatsLabel"] = _label(monitor, "VfdStatsLabel", Vector3(0, -0.015, 0.012), "WIN RATE  —    /    BEST WIN  $0", 0.036, MINT, 0.616)
	refs["VfdStatusLabel"] = _label(monitor, "VfdStatusLabel", Vector3(0, -0.056, 0.012), "STAGE MAX BET  —", 0.033, GOLD, 0.616)
	_box(monitor, "GaugeWell", Vector3(0, 0.011, 0.012), Vector3(GAUGE_WIDTH, 0.009, 0.002), _shell)
	refs["ShoeRatioBar"] = _box(monitor, "ShoeRatioBar", Vector3(0, 0.011, 0.014),
		Vector3(GAUGE_WIDTH, 0.005, 0.002), _mat(MINT, 0.33, 0, 0.86))
	var acceptor: Node3D = _node(belt, "BillAcceptor", Vector3(0.379, 0, 0.03))
	refs[acceptor.name] = acceptor
	_build_acceptor(acceptor, refs)


func _build_acceptor(unit: Node3D, refs: Dictionary) -> void:
	_box(unit, "Housing", Vector3(0, 0, -0.013), Vector3(0.483, 0.225, 0.031), _well, 0.009)
	_frame(unit, Vector3.ZERO, Vector2(0.477, 0.218), Vector2(0.458, 0.20), 0.013, _gold)
	_label(unit, "Plate", Vector3(0, 0.081, 0.005), "INSERT BILL", 0.028, GOLD)
	_pane(unit, Vector3(0, 0.036, 0.017), Vector2(0.30, 0.041))
	var mint: StandardMaterial3D = _mat(MINT, 0.24, 0.09, 1.1)
	refs["FeedLight"] = mint
	refs["gold_leds"] = []
	for side: int in [-1, 1]:
		var lamp: StandardMaterial3D = _mat(GOLD, 0.25, 0.1, 0.44)
		refs["gold_leds"].append(lamp)
		_part(unit, "Led", Vector3(side * 0.123, 0.081, 0.005), _geo.dome(0.007, 0.005), lamp).rotation.x = PI * 0.5
		_box(unit, "Guide", Vector3(side * 0.162, 0.035, 0.015), Vector3(0.016, 0.046, 0.035), _steel)
		_part(unit, "Arrow", Vector3(side * 0.199, 0.035, 0.008), _geo.chevron_arrow(0.031, 0.025, 0.007, 0.005, true), _amber)
	refs["BillSlotRim"] = _frame(unit, Vector3(0, 0.036, 0.012), Vector2(0.316, 0.054), Vector2(0.30, 0.041), 0.023, _gold.duplicate() as StandardMaterial3D)
	(refs["BillSlotRim"] as Node3D).name = "BillSlotRim"
	_box(unit, "Ramp", Vector3(0, 0.022, 0.023), Vector3(0.30, 0.012, 0.044), _shell).rotation.x = 0.27
	_box(unit, "FeedLight", Vector3(0, 0.046, 0.019), Vector3(0.279, 0.006, 0.009), mint)
	_halo(unit, Vector3(0, 0.044, 0.026), Vector2(0.31, 0.03), MINT, 0.28)
	refs["BillSlotArea"] = _area(unit, "BillSlotArea", Vector3(0, 0.036, 0.025), Vector3(0.336, 0.057, 0.046))
	var scanner: MeshInstance3D = _box(unit, "UvSweep", Vector3(0, 0.036, 0.048),
		Vector3(0.009, 0.046, 0.008), _mat(Color("9963ff"), 0.22, 0.0, 3.0))
	_halo(scanner, Vector3(0, 0, 0.005), Vector2(0.105, 0.077), Color("8366ff"), 0.86)
	scanner.hide()
	refs["scanner"] = scanner
	refs["bonus_active"] = false
	refs["bonus_coins"] = []
	for i: int in range(8):
		var coin: Node3D = _node(unit, "BonusCoin")
		_part(coin, "MintedEdge", Vector3.ZERO, _geo.cylinder(0.012, 0.0026), _amber).rotation.x = PI / 2
		_part(coin, "MintedCenter", Vector3.ZERO, _geo.cylinder(0.010, 0.0032), _gold).rotation.x = PI / 2
		_halo(coin, Vector3(0, 0, 0.002), Vector2(0.042, 0.042), GOLD, 0.36)
		coin.hide()
		refs["bonus_coins"].append(coin)
	var group: Node3D = _node(unit, "HighBillGroup")
	var plate: Node3D = _node(unit, "HighBillBlankPlate", Vector3(0.11, -0.071, 0.01))
	refs[group.name] = group
	refs[plate.name] = plate
	_box(plate, "Plate", Vector3.ZERO, Vector3(0.204, 0.04, 0.014), _shell)
	_label(plate, "Locked", Vector3(0, 0, 0.008), "LOCKED", 0.026, Color("#a49789"))
	_bolts(plate, Vector3(0, 0, 0.008), Vector2(0.17, 0.0))
	var d: Detail = Detail.new()
	for side: int in [-1, 1]:
		for y: int in [-85, 83]:
			d.screw(Vector3(side * 213, y, 4), 6, _gold, _well)
		d.ring(Vector3(side * 123, 81, 5), 11, 7, 5, Detail.bronze())
	for j: int in range(-6, 7):
		d.block(Vector3(j * 21, 19, 43), Vector3(12, 5, 6), Detail.bronze(), 1)
	d.finish(unit, "FeedComb")
	d.rim(Vector3(0, 0, 7), Vector2(203, 39), 4, 4, 6, Detail.bronze())
	d.finish(plate, "BlankTrim")
	var bills: Dictionary = refs["bill_buttons"]
	for amount: int in [10, 20, 50, 100]:
		var pos: Vector3 = Vector3(-0.11 if amount in [10, 50] else 0.11, -0.021 if amount < 50 else -0.071, 0.003)
		var caption: String = "$100+8" if amount == 100 else "$%d" % amount
		bills[amount] = _button(group if amount == 100 else unit, refs, "Bill_%d" % amount, pos,
			Vector2(0.185, 0.034), caption, "", GOLD if amount == 100 else MINT)


func _build_deck(deck: Node3D, refs: Dictionary) -> void:
	_box(deck, "Apron", Vector3(0, 0.768, 0.306), Vector3(1.35, 0.214, 0.55), _shell, 0.012)
	var panel: Node3D = _node(deck, "Slope", Vector3(0, 0.766, 0.609))
	panel.rotation.x = deg_to_rad(-32.0)
	_box(panel, "Panel", Vector3.ZERO, Vector3(1.28, 0.207, 0.084), _shell, 0.013)
	_frame(panel, Vector3(0, 0.004, 0.043), Vector2(1.24, 0.16), Vector2(1.224, 0.144), 0.009, _gold)
	_bolts(panel, Vector3(0, 0.004, 0.045), Vector2(1.201, 0.116))
	var buttons: Dictionary = refs["buttons"]
	buttons["cashout"] = _button(panel, refs, "CashoutBtn", Vector3(-0.456, 0.005, 0.044),
		Vector2(0.241, 0.093), "CASHOUT CHIPS", "退筹回现金", GOLD)
	buttons["reshuffle"] = _button(panel, refs, "ReshuffleBtn", Vector3(-0.173, 0.005, 0.044),
		Vector2(0.268, 0.093), "RESHUFFLE ($10)", "强制洗新靴", GOLD)
	buttons["go_to_table"] = _button(panel, refs, "GoToTableBtn", Vector3(0.15, 0.005, 0.044),
		Vector2(0.309, 0.108), "GO TO TABLE [1]", "上桌开局", EMERALD)
	buttons["rules"] = _button(panel, refs, "RulesBtn", Vector3(0.463, 0.005, 0.044),
		Vector2(0.241, 0.093), "RULES / PAYOUT", "赔率与规则", GOLD)
	var lock: Node3D = _node(refs["ReshuffleBtn"], "ReshuffleLock", Vector3(0, 0, 0.027))
	refs[lock.name] = lock
	var smoke: StandardMaterial3D = _glass.duplicate() as StandardMaterial3D
	smoke.albedo_color = Color("#0c0a1b99")
	smoke.render_priority = 5
	_box(lock, "SmokedCover", Vector3.ZERO, Vector3(0.279, 0.111, 0.009), smoke, 0.004)
	_box(lock, "Latch", Vector3(0, -0.051, 0.006), Vector3(0.069, 0.014, 0.009), _steel)
	_box(lock, "LockLed", Vector3(0, -0.051, 0.011), Vector3(0.021, 0.005, 0.003), _red)
	var wrist: Node3D = _node(deck, "WristRest", Vector3(0, 0.678, 0.702))
	_box(wrist, "Support", Vector3(0, 0.012, -0.067), Vector3(1.225, 0.072, 0.106), _shell, 0.01)
	_part(wrist, "Leather", Vector3.ZERO, _geo.cylinder(0.035, 1.183), _wine).rotation.z = PI * 0.5
	var stitches: Array[Vector3] = []
	for i: int in range(58):
		stitches.append(Vector3((i - 28.5) * 0.02, 0.022, 0.027))
		stitches.append(Vector3((i - 28.5) * 0.02, -0.011, 0.033))
	_repeat(wrist, "Stitches", stitches, _geo.box(Vector3(0.012, 0.002, 0.002), 0.0), _gold)
	for side: int in [-1, 1]:
		_part(wrist, "EndCap", Vector3(side * 0.61, 0, 0), _geo.cylinder(0.038, 0.041), _gold).rotation.z = PI * 0.5
		_part(wrist, "Band", Vector3(side * 0.611, 0, 0), _geo.cylinder(0.038, 0.013), _well).rotation.z = PI * 0.5
		_box(panel, "Cheek", Vector3(side * 0.636, 0, 0.004), Vector3(0.024, 0.211, 0.096), _steel, 0.009)


func _button(parent: Node3D, refs: Dictionary, id: String, pos: Vector3, size: Vector2,
		caption: String, subtitle: String, tint: Color) -> Area3D:
	var key: Node3D = _node(parent, id, pos)
	var small: bool = subtitle.is_empty()
	var radius: float = 0.005 if small else 0.017
	var depth: float = 0.013 if small else 0.022
	var rim: Vector2 = Vector2.ONE * (0.011 if small else 0.021)
	var fill: Color = Color("#0d5747") if tint == MINT else Color("#30251c")
	if tint == EMERALD:
		fill = Color("#0d6c45")
	elif tint == CRIMSON:
		fill = Color("#b40a32")
	var enamel: StandardMaterial3D = _mat(fill, 0.4, 0.09, 0.52)
	enamel.emission = tint.lerp(fill, 0.68)
	enamel.albedo_texture = _textures.slot_button_cap_texture()
	enamel.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_halo(key, Vector3(0, 0, 0.001), size * 1.28, tint, 0.23)
	_frame(key, Vector3(0, 0, 0.005), size + rim, size + Vector2.ONE * 0.003, 0.012, _gold, radius + 0.004)
	var cap: MeshInstance3D = _part(key, id + "Cap", Vector3(0, 0, depth * 0.66),
		_geo.arcade_button_cap(size, depth, radius, depth * 0.18, 0.0009), enamel)
	var style: Color = Color("#fff5e3") if tint != GOLD else GOLD
	var z: float = depth * 0.5 + 0.0018
	var label: Label3D = _label(cap, "MainCaption", Vector3(0, 0.0 if small else 0.018, z),
		caption, 0.028 if small else 0.037, style)
	var length: float = _font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x
	label.pixel_size = minf(label.pixel_size, (size.x - 0.017) / length)
	label.render_priority = 3
	if not small:
		refs[id + "SubLabel"] = _label(cap, "SubCaption", Vector3(0, -0.020, z), subtitle, 0.026, style)
	var area: Area3D = _area(key, id + "Area", Vector3(0, 0, depth * 0.7), Vector3(size.x + 0.006, size.y + 0.006, depth + 0.014))
	refs[key.name] = key
	refs[cap.name] = cap
	refs[area.name] = area
	refs[id + "Label"] = label
	return area


func _build_cage(cage: Node3D, refs: Dictionary) -> void:
	_box(cage, "Vault", Vector3(0, 0.392, 0.343), Vector3(1.33, 0.541, 0.043), _wine)
	_frame(cage, Vector3(0, 0.391, 0.454), Vector2(1.36, 0.551), Vector2(1.102, 0.49), 0.19, _shell)
	_frame(cage, Vector3(0, 0.391, 0.55), Vector2(1.138, 0.526), Vector2(1.103, 0.49), 0.015, _gold)
	_bolts(cage, Vector3(0, 0.391, 0.552), Vector2(1.202, 0.47))
	_box(cage, "Header", Vector3(0, 0.576, 0.491), Vector3(1.1, 0.064, 0.22), _shell, 0.006)
	_label(cage, "Plaque", Vector3(0, 0.568, 0.606), "V I P    C H I P    C A G E", 0.029, GOLD)
	for side: int in [-1, 1]:
		for row: int in range(3):
			_box(cage, "Wing", Vector3(side * 0.386, 0.579 - row * 0.010, 0.604),
				Vector3(0.225 - row * 0.046, 0.004, 0.004), _gold)
	_box(cage, "Lamp", Vector3(0, 0.556, 0.466), Vector3(1.08, 0.007, 0.152), _amber)
	_box(cage, "Manifold", Vector3(0, 0.347, 0.449), Vector3(1.098, 0.068, 0.202), _shell)
	refs["columns"] = []
	refs["followers"] = []
	refs["plungers"] = []
	var values: Array[int] = [25, 100, 500]
	var rings: Array[Vector3] = []
	var sleeves: Array[Vector3] = []
	for bank: int in range(3):
		var cx: float = (bank - 1) * 0.348
		for side: int in [-1, 1]:
			_part(cage, "Post", Vector3(cx + side * 0.145, 0.465, 0.481), _geo.cylinder(0.01, 0.17), _chrome)
		for tube: int in range(3):
			var x: float = cx + (tube - 1) * 0.079
			var column: Node3D = _node(cage, "Tube", Vector3(x, 0.39, 0.497))
			var count: int = 9 + (bank + tube * 2) % 5
			var follower: MeshInstance3D = _part(column, "Follower", Vector3.UP * (0.005 + count * Chips.HEIGHT),
				_geo.cylinder(0.023, 0.009), _chrome)
			refs["followers"].append(follower)
			refs["plungers"].append(_part(column, "Plunger", Vector3.ZERO, _geo.cylinder(0.0065, 0.1), Detail.bronze()))
			var stack: Node3D = _node(column, "Stack")
			var positions: Array[Vector3] = []
			for i: int in range(28):
				positions.append(Vector3.UP * i * Chips.HEIGHT)
			_repeat(stack, "Clay", positions, _chips.body_mesh(), _chips.clay(values[bank]), 0.0, 0.32)
			refs["columns"].append(stack)
			stack.set_meta("base_count", count)
			sleeves.append(Vector3(x, 0.467, 0.497))
			for y: float in [0.386, 0.548]:
				rings.append(Vector3(x, y, 0.497))
		_frame(cage, Vector3(cx, 0.347, 0.552), Vector2(0.31, 0.057), Vector2(0.294, 0.045), 0.01, _gold)
		_label(cage, "Denomination", Vector3(cx, 0.347, 0.554), "$%d" % values[bank], 0.04, GOLD)
	_repeat(cage, "Ferrule", rings, _geo.cylinder(0.033, 0.015), _gold)
	_repeat(cage, "Retainer", rings, _geo.cylinder(0.030, 0.021), _chrome)
	_repeat(cage, "AcrylicTube", sleeves, _geo.cylinder(0.028, 0.165), _glass)
	set_stock(refs, 0)
	_pane(cage, Vector3(0, 0.467, 0.543), Vector2(1.096, 0.18))
	_box(cage, "Hopper", Vector3(0, 0.228, 0.49), Vector3(1.1, 0.17, 0.106), _well)
	_box(cage, "Chute", Vector3(0, 0.278, 0.545), Vector3(0.654, 0.068, 0.088), _shell)
	_box(cage, "Slot", Vector3(0, 0.279, 0.59), Vector3(0.603, 0.039, 0.009), _well)
	var exit: StandardMaterial3D = _mat(MINT, 0.32, 0.0, 0.32)
	refs["ExitLamp"] = exit
	_box(cage, "ExitLamp", Vector3(0, 0.302, 0.596), Vector3(0.613, 0.006, 0.012), exit)
	_box(cage, "CatchTray", Vector3(0, 0.205, 0.628), Vector3(0.88, 0.029, 0.21), _steel, 0.012)
	_box(cage, "NonSlip", Vector3(0, 0.222, 0.636), Vector3(0.808, 0.006, 0.158), _rubber)
	_box(cage, "Lip", Vector3(0, 0.226, 0.717), Vector3(0.88, 0.053, 0.027), _chrome, 0.012)
	_box(cage, "Bumper", Vector3(0, 0.229, 0.731), Vector3(0.852, 0.029, 0.015), _rubber, 0.007)
	_box(cage, "Sill", Vector3(0, 0.168, 0.554), Vector3(1.084, 0.06, 0.096), _shell)
	var ribs: Array[Vector3] = []
	for i: int in range(-5, 6):
		ribs.append(Vector3(i * 0.073, 0.226, 0.626))
	_repeat(cage, "FlowRib", ribs, _geo.box(Vector3(0.006, 0.005, 0.149), 0.002), _steel)
	var slots: Array[Vector3] = []
	for i: int in range(39):
		slots.append(Vector3((i - 19) * 0.027, 0.168, 0.602))
	_repeat(cage, "Grille", slots, _geo.box(Vector3(0.012, 0.04, 0.004), 0.002), _well)
	for side: int in [-1, 1]:
		_box(cage, "Flank", Vector3(side * 0.425, 0.24, 0.63), Vector3(0.03, 0.078, 0.196), _steel, 0.011)
	refs["drops"] = []
	for i: int in range(5):
		var drop: Node3D = _chips.build(cage, values[i % 3], 0)
		drop.hide()
		refs["drops"].append(drop)


func _build_dispensing_gate(cage: Node3D, refs: Dictionary) -> void:
	var d: Detail = Detail.new()
	var bronze: StandardMaterial3D = Detail.bronze()
	for bank: int in range(-1, 2):
		var cx: int = bank * 348
		d.rim(Vector3(cx, 464, 539), Vector2(322, 166), 8, 10, 22, bronze)
		for side: int in [-1, 1]:
			for y: int in [400, 527]:
				d.disc(Vector3(cx + side * 145, y, 481), 16, 26, bronze, Basis.IDENTITY)
				d.screw(Vector3(cx + side * 145, y, 497), 7, _gold, _well)
			d.screw(Vector3(cx + side * 131, 347, 555), 7, _chrome, _well)
		for i: int in range(-1, 2):
			var x: int = cx + i * 79
			for side: int in [-1, 1]:
				d.disc(Vector3(x + side * 27, 464, 506), 2.8, 145, _gold, Basis.IDENTITY)
			d.ring(Vector3(x, 541, 497), 31, 25, 9, bronze, Basis.IDENTITY)
			d.block(Vector3(x, 539, 526), Vector3(23, 7, 5), _amber, 2)
	d.rim(Vector3(0, 279, 593), Vector2(653, 64), 9, 10, 15, bronze)
	for side: int in [-1, 1]:
		d.screw(Vector3(side * 313, 279, 596), 7, _chrome, _well)
	d.finish(cage, "BankRetainers")
	var rotor: Node3D = _node(cage, "PayoutRotor", Vector3(0, 0.291, 0.595))
	refs["PayoutRotor"] = rotor
	d.disc(Vector3.ZERO, 4, 606, _steel, Detail.ACROSS)
	for i: int in range(-3, 4):
		d.disc(Vector3(i * 80, 0, 0), 8, 59, _rubber, Detail.ACROSS)
		for j: int in range(6):
			var axes: Basis = Basis(Vector3.RIGHT, j * TAU / 6)
			d.block(axes * Vector3(i * 80, 8, 0), Vector3(50, 1, 2.8), bronze, 0, axes)
	d.finish(rotor, "PayoutRollers")


func set_stock(refs: Dictionary, credit: float) -> void:
	for i: int in range(9):
		var stack: Node3D = refs["columns"][i]
		var base: int = int(stack.get_meta("base_count"))
		var fill: float = credit / (credit + 60.0 + i * 19.0)
		var height: float = lerpf(base, 28, fill)
		var count: int = roundi(height)
		var follower: Node3D = refs["followers"][i]
		follower.position.y = 0.005 + height * Chips.HEIGHT
		var plunger: Node3D = refs["plungers"][i]
		var extension: float = 0.155 - follower.position.y
		plunger.position.y = follower.position.y + 0.5 * extension
		plunger.scale.y = extension / 0.1
		var batch: MultiMeshInstance3D = stack.get_child(0) as MultiMeshInstance3D
		if batch != null:
			batch.multimesh.visible_instance_count = count
		else:
			for j: int in range(stack.get_child_count()):
				(stack.get_child(j) as Node3D).visible = j < count


func _mat(tint: Color, roughness: float, metal: float, energy: float = 0.0) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = roughness
	mat.metallic = metal
	if energy > 0.0:
		mat.emission_enabled = true
		mat.emission = tint
		mat.emission_energy_multiplier = energy
	return mat


func _node(parent: Node3D, id: String, pos: Vector3 = Vector3.ZERO) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = id
	node.position = pos
	parent.add_child(node)
	return node


func _part(parent: Node3D, id: String, pos: Vector3, shape: Mesh, mat: Material) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.name = id
	part.mesh = shape
	part.material_override = mat
	part.position = pos
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


func _box(parent: Node3D, id: String, pos: Vector3, size: Vector3, mat: Material,
		bevel: float = 0.003) -> MeshInstance3D:
	return _part(parent, id, pos, _geo.box(size, bevel), mat)


func _frame(parent: Node3D, pos: Vector3, outer: Vector2, inner: Vector2, depth: float,
		mat: StandardMaterial3D, radius: float = 0.014) -> MeshInstance3D:
	if outer.x >= 0.45 or (outer.x > 0.30 and inner.y < 0.05):
		var reveal: Mesh = _geo.stepped_bezel_frame(inner, PackedVector2Array([
			Vector2(0.005, 0.0), Vector2(0.005, 0.002), Vector2(0, 0.002),
			Vector2(-0.003, -0.001), Vector2(-0.003, -0.009)]))
		_part(parent, "Recess", pos + Vector3.BACK * depth * 0.5, reveal, _well)
	return _part(parent, "Bezel", pos, _geo.rounded_bezel_frame(outer, inner, depth, radius,
		radius * 0.6, minf(depth * 0.2, 0.004)), mat)


func _pane(parent: Node3D, pos: Vector3, size: Vector2) -> void:
	var pane: StandardMaterial3D = _glass.duplicate() as StandardMaterial3D
	pane.albedo_texture = _textures.acrylic_sheen(Vector2i(512, 192), 0.085, 0.15)
	pane.albedo_color = Color.WHITE
	pane.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pane.render_priority = 2
	_part(parent, "SafetyGlass", pos, _geo.quad(size), pane)
	var inner: StandardMaterial3D = pane.duplicate() as StandardMaterial3D
	inner.albedo_color.a = 0.42
	inner.render_priority = 1
	_part(parent, "LaminatedGlass", pos + Vector3.FORWARD * 0.005, _geo.quad(size), inner).rotation.z = PI


func _halo(parent: Node3D, pos: Vector3, size: Vector2, tint: Color, alpha: float) -> void:
	var glow: StandardMaterial3D = _mat(Color(tint, alpha), 1, 0)
	glow.albedo_texture = _textures.button_under_glow()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_part(parent, "Glow", pos, _geo.quad(size), glow)


func _label(parent: Node3D, id: String, pos: Vector3, caption: String, height: float,
		tint: Color, max_width: float = 0.0) -> Label3D:
	var label: Label3D = MonitorLabel.new() if max_width > 0.0 else Label3D.new()
	label.name = id
	label.text = caption
	label.position = pos
	label.font = _font
	label.font_size = 80
	label.pixel_size = height / label.font_size
	if label is MonitorLabel:
		var readout: MonitorLabel = label as MonitorLabel
		readout.max_width = max_width
		readout.nominal_size = label.pixel_size
	label.outline_size = 0
	label.modulate = tint
	label.double_sided = false
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	parent.add_child(label)
	return label


func _area(parent: Node3D, id: String, pos: Vector3, size: Vector3) -> Area3D:
	var area: Area3D = Area3D.new()
	area.name = id
	area.position = pos
	area.collision_mask = 0
	var collider: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	area.add_child(collider)
	parent.add_child(area)
	return area


func _bolts(parent: Node3D, center: Vector3, spacing: Vector2) -> void:
	var heads: Array[Vector3] = []
	var drives: Array[Vector3] = []
	for sx: int in [-1, 1]:
		for sy: int in [-1, 1]:
			var pos: Vector3 = center + Vector3(sx * spacing.x, sy * spacing.y, 0) * 0.5
			heads.append(pos)
			drives.append(pos + Vector3.BACK * 0.0022)
			if is_zero_approx(spacing.y):
				break
	_repeat(parent, "Screw", heads, _geo.lathe(PackedVector2Array([Vector2(0.004, -0.003),
		Vector2(0.007, 0.001), Vector2(0.0065, 0.002), Vector2(0, 0.002)]), 16), _chrome, PI / 2)
	_repeat(parent, "SlotX", drives, _geo.box(Vector3(0.009, 0.002, 0.0005), 0.0), _well)
	_repeat(parent, "SlotY", drives, _geo.box(Vector3(0.002, 0.009, 0.0005), 0.0), _well)


func _repeat(parent: Node3D, id: String, positions: Array[Vector3], shape: Mesh,
		mat: StandardMaterial3D, tilt: float = 0.0, yaw_step: float = 0.0) -> void:
	# 4.3 dummy 渲染器无法回读 MultiMesh 变换，保留可测量的独立零件。
	if DisplayServer.get_name() == "headless":
		for i: int in range(positions.size()):
			_part(parent, id, positions[i], shape, mat).rotation = Vector3(tilt, yaw_step * (i + 0.57 * sin(5.3 * i)), 0)
		return
	var batch: MultiMesh = MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = shape
	batch.instance_count = positions.size()
	for i: int in range(positions.size()):
		batch.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw_step * (i + 0.57 * sin(5.3 * i))) * Basis(Vector3.RIGHT, tilt), positions[i]))
	var pieces: MultiMeshInstance3D = MultiMeshInstance3D.new()
	pieces.name = id
	pieces.multimesh = batch
	pieces.material_override = mat
	pieces.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(pieces)
