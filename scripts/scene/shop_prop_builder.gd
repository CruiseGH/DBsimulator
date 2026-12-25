extends RefCounted

## Shop models use millimetres, with +Z towards the viewer. Only the mount converts
## to metres. Materials stay local to a build, grain maps are shared across stations.
const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")

static var _textures: Surfaces = Surfaces.new()
static var _art_textures: Dictionary = {}
var _geo: Geometry = Geometry.new()
var _u_mesh_cache: Dictionary = {}
var _gold: StandardMaterial3D = _finish("ffc35b", 0.26, 0.68, &"brushed")
var _brass: StandardMaterial3D = _finish("c58037", 0.36, 0.62, &"brushed")
var _chrome: StandardMaterial3D = _finish("e1f1ff", 0.18, 0.72, &"brushed")
var _steel: StandardMaterial3D = _finish("718398", 0.39, 0.55, &"brushed")
var _ink: StandardMaterial3D = _finish("0c101e", 0.68, 0.1)
var _velvet: StandardMaterial3D = _finish("592751", 0.96, 0.0)
var _font: SystemFont = SystemFont.new()


func _init() -> void:
	_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Segoe UI", "Arial"])
	_font.font_weight = 850


func _finish(tint: String, roughness: float, metal: float, grain: StringName = &"") -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(tint)
	mat.roughness = roughness
	mat.metallic = metal
	if grain != &"":
		_textures.apply(mat, grain, 0.12)
	return mat


## 保险柜双射灯直照环境下的哑光纸张/印刷漫反射材质基准，防止强高光裁切洗白。
func _matte_paper(tint: String = "ffffff", roughness: float = 0.94, specular: float = 0.04) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(tint)
	mat.roughness = maxf(0.92, roughness)
	mat.metallic = 0.0
	mat.metallic_specular = minf(0.06, specular)
	return mat


func _lit(tint: String, power: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = _finish(tint, 0.26, 0.1)
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = power
	return mat


func _pivot(parent: Node3D, title: String, pos: Vector3) -> Node3D:
	var joint: Node3D = Node3D.new()
	joint.name = title
	joint.position = pos
	parent.add_child(joint)
	return joint


func _mount(parent: Node3D, title: String, ratio: float = 1.0) -> Node3D:
	var root: Node3D = _pivot(parent, title, Vector3.ZERO)
	root.scale = Vector3.ONE * (ratio * 0.001)
	return root


func _part(parent: Node3D, pos: Vector3, shape: Mesh, mat: StandardMaterial3D) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = shape
	part.position = pos
	part.material_override = mat
	parent.add_child(part)
	return part


func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: StandardMaterial3D, bevel: float = 1.0) -> MeshInstance3D:
	return _part(parent, pos, _geo.box(size, bevel), mat)


func _mark_fitted(
	parent: Node3D,
	pos: Vector3,
	caption: String,
	max_height: float,
	max_width: float,
	tint: String
) -> Label3D:
	var label: Label3D = Label3D.new()
	label.font = _font
	label.font_size = 64
	var measure_text: String = caption if not caption.is_empty() else "M"
	var pixels: float = _font.get_string_size(measure_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
	var px_size: float = minf(max_height / 64.0, max_width / maxf(1.0, pixels))
	label.pixel_size = px_size
	label.outline_size = 0
	label.modulate = Color(tint)
	label.position = pos
	label.text = caption
	parent.add_child(label)
	return label


func _turn(parent: Node3D, pos: Vector3, profile: PackedVector2Array, mat: StandardMaterial3D) -> MeshInstance3D:
	return _part(parent, pos, _geo.lathe(profile, 48), mat)


func _band(parent: Node3D, y: float, radius: float, width: float, mat: StandardMaterial3D) -> void:
	_turn(parent, Vector3.UP * y, PackedVector2Array([
		Vector2(radius - width, 0), Vector2(radius, 0), Vector2(radius, width * 0.55),
		Vector2(radius - width * 0.25, width), Vector2(radius - width, width),
		Vector2(radius - width, 0)
	]), mat)


func build_display(parent: Node3D, kind: String) -> void:
	match kind:
		"gold_cutter":
			build_cutter(parent, true)
		"bowl_kit":
			_bowl(_mount(parent, "ReinforcedBowl"))
		"double_stamp":
			build_stamp(parent, false)
		"scanner":
			_scanner(_mount(parent, "OpticalScanner"))
		"vip_card":
			build_card(parent, true)
		"high_bill":
			_validator(_mount(parent, "BillValidator"))
		"near_miss_tape":
			build_tape_dispenser(parent, true)
		"lucky_magnet":
			build_magnet(parent, true, 1)
		"cold_streak_policy":
			build_policy(parent)
		"cashout_dice":
			build_dice_set(parent, true)
		"slot_turbo_motor":
			_build_slot_turbo_motor(_mount(parent, "SlotTurboMotor"))
		"slot_weighted_lever":
			_build_slot_weighted_lever(_mount(parent, "SlotWeightedLever"))
		"slot_magnetic_brake":
			_build_slot_magnetic_brake(_mount(parent, "SlotMagneticBrake"))
		"slot_heat_sensor":
			_build_slot_heat_sensor(_mount(parent, "SlotHeatSensor"))
		"slot_lucky_oil":
			_build_slot_lucky_oil(_mount(parent, "SlotLuckyOil"))


# Cross sections run from the lower edge through the fuller and spine to the upper edge.
# Both sides share one tip. Each ground facet has a flat normal and a distinct finish.
func _blade() -> ArrayMesh:
	var sections: PackedVector3Array = PackedVector3Array([
		Vector3(-32, 17, 1), Vector3(42, 17, 1), Vector3(74, 16.3, 0.96),
		Vector3(97, 14, 0.84), Vector3(116, 10, 0.66), Vector3(131, 5, 0.38),
		Vector3(142, 0, 0)
	])
	var cuts: PackedVector2Array = PackedVector2Array([
		Vector2(-1, 0), Vector2(-0.72, 1.5), Vector2(-0.25, 3.2), Vector2(-0.11, 2.4),
		Vector2(0, 4.2), Vector2(0.72, 1.5), Vector2(1, 0)
	])
	var blade: ArrayMesh = ArrayMesh.new()
	var fuller: StandardMaterial3D = _finish("703918", 0.41, 0.46)
	var faces: Array[StandardMaterial3D] = [_chrome, _gold, fuller, _gold, _brass, _chrome]
	for j: int in range(faces.size()):
		var tool: SurfaceTool = SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_material(faces[j])
		for side: int in [-1, 1]:
			for i: int in range(sections.size() - 1):
				var corners: PackedInt32Array = PackedInt32Array([0, 1, 2] if side == 1 else [0, 2, 1])
				if i < sections.size() - 2:
					corners.append_array(PackedInt32Array([2, 1, 3] if side == 1 else [2, 3, 1]))
				for corner: int in corners:
					var s: Vector3 = sections[i + (corner >> 1)]
					var cut: Vector2 = cuts[j + (corner & 1)]
					tool.set_uv(Vector2((s.x + 32) / 174.0, cut.x * 0.5 + 0.5))
					tool.add_vertex(Vector3(s.x, cut.x * s.y, side * cut.y * s.z))
		tool.generate_normals()
		tool.generate_tangents()
		tool.commit(blade)
	return blade


func build_cutter(parent: Node3D, display: bool) -> void:
	var root: Node3D = _mount(parent, "LetterOpener", 1.0 if display else 0.84)
	var wood: StandardMaterial3D = _finish("bc5630", 0.34, 0.06, &"walnut")
	var knife: Node3D = _pivot(root, "Cutter", Vector3.UP * (91.0 if display else 22.75))
	if display:
		knife.rotation.z = deg_to_rad(21.0)
		var stand_specs: Array[Array] = [
			[-90.0, 19.0],
			[63.0, 20.8],
		]
		for spec: Array in stand_specs:
			var x: float = float(spec[0])
			var drop_y: float = float(spec[1])
			var top: float = 91.0 + x * tan(knife.rotation.z) - drop_y
			var pillar_h: float = maxf(6.0, top - 6.5)
			_box(root, Vector3(x, 4, 0), Vector3(45, 8, 64), _brass, 3)
			_part(root, Vector3(x, 2.0 + pillar_h * 0.5, 0), _geo.cylinder(8, pillar_h), _gold)
			_box(root, Vector3(x, top - 4, 0), Vector3(23, 8, 39), _brass, 3).rotation.z = knife.rotation.z
			_box(root, Vector3(x, top, 0), Vector3(24, 5, 38), _velvet, 2).rotation.z = knife.rotation.z
			for side: int in [-1, 1]:
				_part(root, Vector3(x, top + 3, side * 17), _geo.dome(5, 7), _gold)
	else:
		knife.rotation.x = -PI * 0.5
		_box(root, Vector3(-11, 4, 0), Vector3(240, 8, 67), wood, 4)
		_box(root, Vector3(-11, 8, 0), Vector3(234, 2, 61), _brass)
		_box(root, Vector3(-11, 10, 0), Vector3(230, 2, 57), _velvet)
		_box(root, Vector3(64, 14.8, 0), Vector3(18, 7.6, 45), _gold, 3)
	var grip: MeshInstance3D = _turn(knife, Vector3(-134, 0, 0), PackedVector2Array([
		Vector2(0, 0), Vector2(15, 0), Vector2(18, 9), Vector2(17, 21), Vector2(14, 45),
		Vector2(13, 58), Vector2(14, 72), Vector2(17, 85), Vector2(16, 91), Vector2(0, 91)
	]), wood)
	grip.rotation.z = -PI * 0.5
	grip.scale.z = 0.65
	var pommel: MeshInstance3D = _turn(knife, Vector3(-142, 0, 0), PackedVector2Array([
		Vector2(0, 0), Vector2(13, 1), Vector2(17, 4), Vector2(17, 10), Vector2(0, 10)
	]), _gold)
	pommel.rotation.z = -PI * 0.5
	pommel.scale.z = 0.66
	for x: float in [-117.0, -87.0, -58.0]:
		var depth: float = 9.0 if x == -87.0 else 11.0
		_part(knife, Vector3(x, 0, 0), _geo.cylinder(3.1, depth * 2), _brass).rotation.x = PI * 0.5
		_part(knife, Vector3(x, 0, depth), _geo.dome(3.2, 1.4), _gold).rotation.x = PI * 0.5
	var guard: MeshInstance3D = _turn(knife, Vector3(-48, 0, 0), PackedVector2Array([
		Vector2(0, 0), Vector2(17, 0), Vector2(18, 3), Vector2(18, 6), Vector2(26, 8),
		Vector2(28, 11), Vector2(27, 14), Vector2(20, 16), Vector2(18, 20), Vector2(0, 20)
	]), _gold)
	guard.rotation.z = -PI * 0.5
	guard.scale.z = 0.42
	var blade: MeshInstance3D = MeshInstance3D.new()
	blade.name = "HonedBlade"
	blade.mesh = _blade()
	knife.add_child(blade)


func build_stamp(parent: Node3D, tabletop: bool) -> Node3D:
	var root: Node3D = _mount(parent, "SealSet", 0.76 if tabletop else 1.0)
	var enamel: StandardMaterial3D = _finish("a71934", 0.42, 0.28)
	var rubber: StandardMaterial3D = _finish("781128", 0.81, 0.0, &"polymer")
	var wood: StandardMaterial3D = _finish("d44029", 0.28, 0.08, &"walnut")
	var ink_case: Node3D = _pivot(root, "InkCase", Vector3(-60, 0, 0))
	ink_case.rotation.y = 0.10
	if not tabletop:
		ink_case.rotation.x = 0.22
		ink_case.position.y = 9.8
		_box(root, Vector3(-60, 8.6, -31), Vector3(85, 17.2, 17), _brass, 3)
	_box(ink_case, Vector3(0, 10, 0), Vector3(110, 20, 89), enamel, 7)
	_box(ink_case, Vector3(0, 18, 0), Vector3(108, 4, 87), _gold, 2)
	_box(ink_case, Vector3(0, 21, 0), Vector3(102, 5, 81), _ink, 2)
	_box(ink_case, Vector3(0, 24, 0), Vector3(95, 6, 74), rubber, 3)
	_box(ink_case, Vector3(0, 14, 45), Vector3(19, 11, 5), _gold, 2)
	for x: int in [-35, 35]:
		_part(ink_case, Vector3(x, 22, -42), _geo.cylinder(5, 24), _gold).rotation.z = PI * 0.5
	var lid: Node3D = _pivot(ink_case, "HingedLid", Vector3(0, 23, -42))
	lid.rotation.x = -0.49
	_box(lid, Vector3(0, 44, 0), Vector3(110, 88, 10), enamel, 5)
	_box(lid, Vector3(0, 44, 5), Vector3(101, 79, 4), _gold, 2)
	_box(lid, Vector3(0, 44, 7), Vector3(94, 72, 3), enamel)
	_mark_fitted(lid, Vector3(0, 44.5, 9.0), "×2", 52.0, 78.0, "fff1bf")
	var seal: Node3D = _pivot(root, "Press", Vector3(63.5, 0, 0))
	seal.rotation.y = -0.16
	_box(seal, Vector3(0, 7, 0), Vector3(91, 12, 83), rubber, 3)
	for i: int in range(-4, 5):
		_box(seal, Vector3(i * 9, 1, 0), Vector3(5, 2, 75), rubber)
	_box(seal, Vector3(0, 17, 0), Vector3(102, 11, 94), _brass, 4)
	_box(seal, Vector3(0, 27, 0), Vector3(99, 13, 91), enamel, 4)
	_box(seal, Vector3(0, 35, 0), Vector3(100, 6, 92), _gold, 3)
	_turn(seal, Vector3.UP * 38, PackedVector2Array([
		Vector2(0, 0), Vector2(31, 0), Vector2(31, 6), Vector2(23, 15),
		Vector2(18, 31), Vector2(16, 51), Vector2(19, 65), Vector2(33, 78),
		Vector2(38, 88), Vector2(38, 98), Vector2(33, 108), Vector2(23, 115), Vector2(0, 116)
	]), wood)
	_band(seal, 39, 33, 7, _gold)
	_band(seal, 56, 24, 5, _brass)
	_band(seal, 106, 25, 5, _gold)
	_part(seal, Vector3.UP * 152, _geo.dome(21, 6), _gold)
	_box(seal, Vector3(0, 27, 46), Vector3(73, 2, 2), _lit("ff4361", 0.55))
	if tabletop:
		var tag: Node3D = _pivot(ink_case, "ChargePlate", Vector3(0, 27, 42))
		tag.rotation.x = -0.92
		_box(tag, Vector3.ZERO, Vector3(98, 34, 4), _gold, 2)
		_box(tag, Vector3(0, 0, 2), Vector3(93, 30, 2), _ink)
		_mark_fitted(tag, Vector3(0, 0, 3.6), "余 0", 22.0, 80.0, "ffdf94").name = "Charges"
	return root


# The same 97 mm rim fits the table bowl and the tilted shop cutaway.
func build_rim(parent: Node3D, finish: StandardMaterial3D) -> Node3D:
	var rim: Node3D = _mount(parent, "UpgradeBrassFiligreeLv1")
	_rim_details(rim, finish)
	return rim


func _rim_details(rim: Node3D, finish: StandardMaterial3D) -> void:
	_turn(rim, Vector3.ZERO, PackedVector2Array([
		Vector2(90, 23), Vector2(96, 25), Vector2(97, 27), Vector2(97, 34),
		Vector2(95, 37), Vector2(87, 37), Vector2(85, 34), Vector2(85, 29), Vector2(90, 23)
	]), finish)
	_band(rim, 37, 95, 1.5, _gold)
	_band(rim, 37, 88, 1.5, _brass)
	for i: int in range(12):
		var lug: Node3D = _pivot(rim, "Lug%d" % i, Vector3.ZERO)
		lug.rotation.y = TAU * i / 12.0
		_box(lug, Vector3(0, 37, 90), Vector3(13, 5, 12), _brass, 2)
		_part(lug, Vector3(0, 39, 90), _geo.dome(4.5, 3), _gold)


func build_crown(parent: Node3D, glow: StandardMaterial3D) -> Node3D:
	var crown: Node3D = _mount(parent, "UpgradeBrassCrownLv2")
	_crown_details(crown, glow)
	return crown


func _crown_details(crown: Node3D, glow: StandardMaterial3D) -> void:
	_turn(crown, Vector3.ZERO, PackedVector2Array([
		Vector2(65, 0), Vector2(91, 0), Vector2(95, 3), Vector2(95, 7), Vector2(89, 10),
		Vector2(89, 14), Vector2(94, 16), Vector2(94, 20), Vector2(89, 22), Vector2(65, 0)
	]), _brass)
	_band(crown, 6, 96, 3, _gold)
	_band(crown, 15, 95, 4, _gold)
	_turn(crown, Vector3.ZERO, PackedVector2Array([
		Vector2(66, 9), Vector2(72, 10), Vector2(81, 22), Vector2(79, 23),
		Vector2(74, 19), Vector2(68, 13), Vector2(66, 9)
	]), _brass)
	_band(crown, 18, 76, 2.6, glow)
	_band(crown, 12, 70, 2.2, glow)


func _bowl(root: Node3D) -> void:
	_part(root, Vector3.UP * 7, _geo.cylinder(86, 14), _brass)
	_part(root, Vector3.UP * 20, _geo.cylinder(81, 14), _velvet)
	_part(root, Vector3.UP * 37, _geo.cylinder(46, 22), _brass)
	_band(root, 44, 48, 5, _gold)
	var bowl: Node3D = _pivot(root, "Tilt", Vector3(0, 67, -14))
	bowl.rotation.x = 0.34
	bowl.scale = Vector3(1.18, 1.62, 1.18)
	_part(bowl, Vector3(0, -8.5, 0), _geo.cylinder(34, 17), _brass)
	_turn(bowl, Vector3.ZERO, PackedVector2Array([
		Vector2(0, 0), Vector2(66, 0), Vector2(89, 16), Vector2(96, 28), Vector2(85, 31),
		Vector2(75, 19), Vector2(60, 10), Vector2(0, 10)
	]), _brass)
	_rim_details(bowl, _gold)
	_crown_details(bowl, _lit("4de6ba", 0.68))
	_part(bowl, Vector3.UP * 11, _geo.cylinder(60, 2), _finish("0c654e", 0.30, 0.28))
	_band(bowl, 12, 49, 4, _gold)
	var dome_mat: StandardMaterial3D = _lit("12a87c", 0.42)
	dome_mat.roughness = 0.34
	_part(bowl, Vector3.UP * 12, _geo.dome(38, 11), dome_mat)
	_box(root, Vector3(0, 15, 83), Vector3(84, 28, 6), _gold, 2)
	_mark_fitted(root, Vector3(0, 15, 86.6), "BOWL +", 16.0, 68.0, "28170e")


func _scanner(root: Node3D) -> void:
	var shell: StandardMaterial3D = _finish("394358", 0.61, 0.12, &"polymer")
	var mint: StandardMaterial3D = _lit("38e0b2", 0.56)
	var screen_bg: StandardMaterial3D = _lit("062a26", 0.14)
	screen_bg.roughness = 0.45
	_box(root, Vector3(0, 86, 0), Vector3(144, 172, 61), shell, 14)
	_box(root, Vector3(0, 89, 28), Vector3(132, 151, 20), _steel, 10)
	_box(root, Vector3(0, 87, 34), Vector3(125, 143, 15), shell, 7)
	for side: int in [-1, 1]:
		for i: int in range(7):
			_box(root, Vector3(side * 70, 28 + i * 15, 4), Vector3(13, 9, 55), _ink, 4)
	_part(root, Vector3(0, 102, 44), _geo.beveled_frame(Vector2(116, 77), Vector2(99, 60), 10, 4), _ink)
	_box(root, Vector3(0, 102, 41.8), Vector3(101, 62, 3.6), screen_bg)
	var grid: StandardMaterial3D = _lit("156356", 0.20)
	for i: int in range(-4, 5):
		_box(root, Vector3(i * 10, 102, 44.05), Vector3(0.8, 59, 0.35), grid, 0)
	for i: int in range(-2, 3):
		_box(root, Vector3(0, 102 + i * 10, 44.45), Vector3(99, 0.8, 0.35), grid, 0)
	for i: int in range(13):
		var h: float = 9.0 + 36.0 * pow(sin(i * 0.41), 4)
		_box(root, Vector3((i - 6) * 7, 78 + h / 2, 45.35), Vector3(4, h, 1.1), mint, 0)
	for i: int in range(-1, 2):
		_box(root, Vector3(i * 31, 43, 43), Vector3(25, 19, 7), _ink, 3)
		_box(root, Vector3(i * 31, 43, 47), Vector3(21, 15, 6), _gold if i == 0 else _steel, 3)
	_part(root, Vector3(51, 43, 41.4), _geo.dome(4, 4), mint).rotation.x = PI / 2
	_part(root, Vector3(0, 161, 36), _geo.beveled_frame(Vector2(102, 32), Vector2(85, 17), 23, 4), _chrome)
	_box(root, Vector3(0, 161, 37), Vector3(87, 19, 8), _ink)
	_box(root, Vector3(0, 161, 41.7), Vector3(77, 3, 1.2), _lit("d6142e", 0.55))
	_part(root, Vector3(0, 161, 41.5), _geo.dome(7, 5), _lit("e82038", 0.92)).rotation.x = PI / 2
	_part(root, Vector3(52, 172, -5), _geo.hex_prism(11, 13), _gold)
	_part(root, Vector3(52, 187, -5), _geo.cylinder(5, 19), _chrome)
	_part(root, Vector3(52, 205, -5), _geo.cylinder(3, 18), _chrome)
	_part(root, Vector3(52, 214, -5), _geo.dome(5, 5), _brass)


func build_card(parent: Node3D, display: bool) -> void:
	var root: Node3D = _mount(parent, "VipCard", 1.0 if display else 0.53)
	var card: Node3D = _pivot(root, "Titanium", Vector3.ZERO)
	if display:
		_box(root, Vector3(0, 6, 0), Vector3(192, 12, 88), _brass, 5)
		for side: int in [-1, 1]:
			# 底部承托台 + 前侧限位唇（严控在卡面 +Z=5 前方，绝不穿透卡片）
			_box(root, Vector3(side * 68, 20.5, 14.5), Vector3(17, 19.0, 16.0), _gold, 3)
			_box(root, Vector3(side * 68, 25.0, 24.2), Vector3(17, 24.0, 5.2), _gold, 2)
			# 紧贴卡背（z_in_card = -5.0）的双侧倾斜支撑柱
			_box(root, Vector3(side * 68, 56.6, -1.2), Vector3(12, 98, 11), _brass, 3).rotation.x = -0.24
		card.position = Vector3(0, 96, 0)
		card.rotation.x = -0.24
	var titanium: StandardMaterial3D = _finish("191825", 0.37, 0.54, &"brushed")
	_box(card, Vector3.ZERO, Vector3(224, 133, 10), _gold, 5)
	_box(card, Vector3(0, 0, 4), Vector3(218, 127, 5), titanium, 2)
	_part(card, Vector3(0, 0, 6.6), _geo.rounded_bezel_frame(Vector2(208, 117), Vector2(205, 114), 1, 6, 4.5, 0.3, 5), _brass)
	var stripe: StandardMaterial3D = _finish("e2d6f5", 0.24, 0.55)
	var ramp: Gradient = Gradient.new()
	ramp.colors = PackedColorArray([Color("62225e"), Color("b83c86"), Color("d9a94e"), Color("8e3570"), Color("cf9a48")])
	var foil: GradientTexture2D = GradientTexture2D.new()
	foil.gradient = ramp
	foil.fill_to = Vector2(1, 0.2)
	stripe.albedo_texture = foil
	stripe.emission_enabled = true
	stripe.emission_texture = foil
	stripe.emission = Color("e8d4ff")
	stripe.emission_energy_multiplier = 0.06
	_box(card, Vector3(0, 31, 7), Vector3(202, 22, 1), _ink)
	_part(card, Vector3(0, 31, 7.7), _geo.quad(Vector2(199, 16)), stripe)
	_box(card, Vector3(-69, -17, 7), Vector3(44, 35, 3), _gold)
	for side: int in [-1, 1]:
		_box(card, Vector3(-69 + side * 8, -17, 8.8), Vector3(1.6, 34, 0.5), _ink, 0)
		for row: int in [-1, 1]:
			_box(card, Vector3(-69 + side * 15, -17 + row * 6, 8.6), Vector3(14, 1.6, 0.5), _ink, 0)
	_mark_fitted(card, Vector3(27.0, -17.0, 8.0), "VIP +15%", 25.0, 130.0, "ffe398")


func _validator(root: Node3D) -> void:
	var shell: StandardMaterial3D = _finish("303648", 0.68, 0.08, &"polymer")
	var mint: StandardMaterial3D = _lit("45deb0", 0.72)
	_box(root, Vector3(0, 66, -15), Vector3(220, 132, 115), shell, 14)
	_box(root, Vector3(0, 66, 41), Vector3(208, 118, 13), _steel, 6)
	_box(root, Vector3(0, 104, 48), Vector3(94, 31, 5), _gold, 2)
	_mark_fitted(root, Vector3(0, 104, 51.4), "$100", 22.0, 76.0, "201706")
	_box(root, Vector3(0, 55, 48), Vector3(179, 54, 5), _ink)
	_part(root, Vector3(0, 55, 54), _geo.beveled_frame(Vector2(194, 66), Vector2(168, 42), 20, 5), shell)
	_box(root, Vector3(0, 72, 55), Vector3(155, 4, 4), mint)
	for side: int in [-1, 1]:
		_box(root, Vector3(side * 76, 52, 67), Vector3(9, 36, 38), _chrome, 4).rotation.y = side * 0.17
		_part(root, Vector3(side * 43, 60, 55), _geo.cylinder(7, 33), _steel).rotation.z = PI / 2
		for j: int in range(4):
			_part(root, Vector3(side * (32 + j * 7), 60, 55), _geo.cylinder(7.5, 3), _ink).rotation.z = PI / 2
		var socket: Node3D = _pivot(root, "Beacon", Vector3(side * 67, 132, 5))
		_part(socket, Vector3.UP * 4, _geo.cylinder(19, 9), _brass)
		_band(socket, 7, 18, 4, _gold)
		_part(socket, Vector3.UP * 10, _geo.dome(13, 13), _lit("f5a618", 0.95)).name = "GoldLed"
	var note: Node3D = _pivot(root, "HalfFedNote", Vector3(0, 31, 81))
	note.rotation.x = -0.91
	var paper: StandardMaterial3D = _matte_paper("6f9e6b", 0.95, 0.04)
	var print_ink: StandardMaterial3D = _matte_paper("123d2b", 0.92, 0.04)
	_box(note, Vector3.ZERO, Vector3(132, 72, 1), paper, 0)
	var watermark: StandardMaterial3D = _matte_paper("537d57", 0.94, 0.04)
	for i: int in range(-6, 7):
		_box(note, Vector3(8 * i, -2, 0.66), Vector3(2, 47, 0.16), watermark, 0).rotation.z = -0.27
	_part(note, Vector3(0, -2, 0.88), _geo.beveled_frame(Vector2(125, 61), Vector2(118, 54), 0.24, 0.5), print_ink)
	_mark_fitted(note, Vector3(0, -4, 1.35), "$100", 28.0, 74.0, "103322")
	for side: int in [-1, 1]:
		_mark_fitted(note, Vector3(side * 46, -18, 1.35), "100", 9.5, 20.0, "143d2a")


#region Shared Procedural Geometry & Pixel-Art Texture Helpers

func _add_tri(
	tool: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	uva: Vector2,
	uvb: Vector2,
	uvc: Vector2,
	out_n: Vector3
) -> void:
	if (c - a).cross(b - a).dot(out_n) >= 0.0:
		tool.set_uv(uva)
		tool.add_vertex(a)
		tool.set_uv(uvb)
		tool.add_vertex(b)
		tool.set_uv(uvc)
		tool.add_vertex(c)
	else:
		tool.set_uv(uva)
		tool.add_vertex(a)
		tool.set_uv(uvc)
		tool.add_vertex(c)
		tool.set_uv(uvb)
		tool.add_vertex(b)


func _add_tri_n(
	tool: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	na: Vector3,
	nb: Vector3,
	nc: Vector3,
	uva: Vector2,
	uvb: Vector2,
	uvc: Vector2,
	out_n: Vector3
) -> void:
	if (c - a).cross(b - a).dot(out_n) >= 0.0:
		tool.set_uv(uva)
		tool.set_normal(na)
		tool.add_vertex(a)
		tool.set_uv(uvb)
		tool.set_normal(nb)
		tool.add_vertex(b)
		tool.set_uv(uvc)
		tool.set_normal(nc)
		tool.add_vertex(c)
	else:
		tool.set_uv(uva)
		tool.set_normal(na)
		tool.add_vertex(a)
		tool.set_uv(uvc)
		tool.set_normal(nc)
		tool.add_vertex(c)
		tool.set_uv(uvb)
		tool.set_normal(nb)
		tool.add_vertex(b)


func _add_quad(
	tool: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	out_n: Vector3,
	uva: Vector2 = Vector2(0.0, 0.0),
	uvb: Vector2 = Vector2(1.0, 0.0),
	uvc: Vector2 = Vector2(1.0, 1.0),
	uvd: Vector2 = Vector2(0.0, 1.0)
) -> void:
	_add_tri(tool, a, b, c, uva, uvb, uvc, out_n)
	_add_tri(tool, a, c, d, uva, uvc, uvd, out_n)


## 2D 闭合多边形带倒角挤出网格（沿 Z 居中，支持凹轮廓，用于流线铸铁外壳与装饰嵌板）。
func _beveled_extrude_mesh(poly: PackedVector2Array, depth: float, bevel: float, cache_key: Array) -> ArrayMesh:
	if _u_mesh_cache.has(cache_key):
		return _u_mesh_cache[cache_key] as ArrayMesh
	var n: int = poly.size()
	var signed_area: float = 0.0
	for i: int in range(n):
		var p0: Vector2 = poly[i]
		var p1: Vector2 = poly[(i + 1) % n]
		signed_area += p0.x * p1.y - p1.x * p0.y
	var ccw: PackedVector2Array = PackedVector2Array()
	if signed_area >= 0.0:
		ccw = poly
	else:
		ccw.resize(n)
		for i: int in range(n):
			ccw[i] = poly[n - 1 - i]

	var min_p: Vector2 = ccw[0]
	var max_p: Vector2 = ccw[0]
	for p: Vector2 in ccw:
		min_p = min_p.min(p)
		max_p = max_p.max(p)
	var span: Vector2 = Vector2(maxf(1.0, max_p.x - min_p.x), maxf(1.0, max_p.y - min_p.y))

	var bev: float = clampf(bevel, 0.0, depth * 0.42)
	var half_d: float = depth * 0.5
	var z_f: float = half_d
	var z_fs: float = half_d - bev
	var z_bs: float = -half_d + bev
	var z_b: float = -half_d

	var inner: PackedVector2Array = PackedVector2Array()
	inner.resize(n)
	for i: int in range(n):
		var prev: Vector2 = ccw[(i - 1 + n) % n]
		var curr: Vector2 = ccw[i]
		var nxt: Vector2 = ccw[(i + 1) % n]
		var e0: Vector2 = (curr - prev).normalized()
		var e1: Vector2 = (nxt - curr).normalized()
		var n0: Vector2 = Vector2(-e0.y, e0.x)
		var n1: Vector2 = Vector2(-e1.y, e1.x)
		var miter: Vector2 = n0 + n1
		if miter.length_squared() < 0.0001:
			miter = n0
		else:
			miter = miter.normalized()
			var denom: float = maxf(0.55, miter.dot(n0))
			miter = miter * minf(1.6, 1.0 / denom)
		inner[i] = curr + miter * bev

	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1) 前后封盖面（使用内置多边形三角剖分，兼容任意流线凹形）
	var cap_src: PackedVector2Array = inner if bev > 0.05 else ccw
	var tris: PackedInt32Array = Geometry2D.triangulate_polygon(cap_src)
	if tris.is_empty():
		cap_src = ccw
		tris = Geometry2D.triangulate_polygon(cap_src)
	for i: int in range(0, tris.size(), 3):
		var a2: Vector2 = cap_src[tris[i]]
		var b2: Vector2 = cap_src[tris[i + 1]]
		var c2: Vector2 = cap_src[tris[i + 2]]
		var uva: Vector2 = Vector2((a2.x - min_p.x) / span.x, (a2.y - min_p.y) / span.y)
		var uvb: Vector2 = Vector2((b2.x - min_p.x) / span.x, (b2.y - min_p.y) / span.y)
		var uvc: Vector2 = Vector2((c2.x - min_p.x) / span.x, (c2.y - min_p.y) / span.y)
		_add_tri(tool, Vector3(a2.x, a2.y, z_f), Vector3(b2.x, b2.y, z_f), Vector3(c2.x, c2.y, z_f), uva, uvb, uvc, Vector3.BACK)
		_add_tri(tool, Vector3(a2.x, a2.y, z_b), Vector3(b2.x, b2.y, z_b), Vector3(c2.x, c2.y, z_b), uva, uvb, uvc, Vector3.FORWARD)

	# 2) 前倒角、垂直外壁与后倒角
	for i: int in range(n):
		var nxt: int = (i + 1) % n
		var o0: Vector2 = ccw[i]
		var o1: Vector2 = ccw[nxt]
		var in0: Vector2 = cap_src[i]
		var in1: Vector2 = cap_src[nxt]
		var edge: Vector2 = (o1 - o0).normalized()
		var out2: Vector2 = Vector2(edge.y, -edge.x)
		var out_side: Vector3 = Vector3(out2.x, out2.y, 0.0)
		var u0: float = float(i) / float(n)
		var u1: float = float(i + 1) / float(n)
		if bev > 0.05:
			var n_front_bev: Vector3 = Vector3(out2.x, out2.y, 1.0).normalized()
			_add_quad(
				tool,
				Vector3(in0.x, in0.y, z_f), Vector3(in1.x, in1.y, z_f),
				Vector3(o1.x, o1.y, z_fs), Vector3(o0.x, o0.y, z_fs),
				n_front_bev,
				Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 0.25), Vector2(u0, 0.25)
			)
			var n_back_bev: Vector3 = Vector3(out2.x, out2.y, -1.0).normalized()
			_add_quad(
				tool,
				Vector3(o0.x, o0.y, z_bs), Vector3(o1.x, o1.y, z_bs),
				Vector3(in1.x, in1.y, z_b), Vector3(in0.x, in0.y, z_b),
				n_back_bev,
				Vector2(u0, 0.75), Vector2(u1, 0.75), Vector2(u1, 1.0), Vector2(u0, 1.0)
			)
		_add_quad(
			tool,
			Vector3(o0.x, o0.y, z_fs), Vector3(o1.x, o1.y, z_fs),
			Vector3(o1.x, o1.y, z_bs), Vector3(o0.x, o0.y, z_bs),
			out_side,
			Vector2(u0, 0.25), Vector2(u1, 0.25), Vector2(u1, 0.75), Vector2(u0, 0.75)
		)

	tool.generate_normals()
	tool.generate_tangents()
	var built: ArrayMesh = tool.commit()
	_u_mesh_cache[cache_key] = built
	return built


## 沿 XY 平面曲线扫掠矩形薄壁带（用于铸铁圆弧背脊、弧形加强筋等）。
func _swept_xy_strip_mesh(
	spine: PackedVector2Array,
	width_z: float,
	thickness: float,
	cache_key: Array
) -> ArrayMesh:
	if _u_mesh_cache.has(cache_key):
		return _u_mesh_cache[cache_key] as ArrayMesh
	var count: int = spine.size()
	var half_z: float = width_z * 0.5
	var half_t: float = thickness * 0.5
	var normals2: Array[Vector2] = []
	normals2.resize(count)
	for i: int in range(count):
		var prev: Vector2 = spine[maxi(0, i - 1)]
		var nxt: Vector2 = spine[mini(count - 1, i + 1)]
		var tang: Vector2 = (nxt - prev).normalized()
		normals2[i] = Vector2(-tang.y, tang.x)

	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(count - 1):
		var p0: Vector2 = spine[i]
		var p1: Vector2 = spine[i + 1]
		var n0: Vector2 = normals2[i]
		var n1: Vector2 = normals2[i + 1]
		var o0: Vector2 = p0 + n0 * half_t
		var i0: Vector2 = p0 - n0 * half_t
		var o1: Vector2 = p1 + n1 * half_t
		var i1: Vector2 = p1 - n1 * half_t
		var n_out: Vector3 = Vector3((n0 + n1).x, (n0 + n1).y, 0.0).normalized()
		var u0: float = float(i) / float(count - 1)
		var u1: float = float(i + 1) / float(count - 1)
		# 外表面与内表面
		_add_quad(
			tool,
			Vector3(o0.x, o0.y, -half_z), Vector3(o1.x, o1.y, -half_z),
			Vector3(o1.x, o1.y, half_z), Vector3(o0.x, o0.y, half_z),
			n_out, Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 1.0), Vector2(u0, 1.0)
		)
		_add_quad(
			tool,
			Vector3(i0.x, i0.y, half_z), Vector3(i1.x, i1.y, half_z),
			Vector3(i1.x, i1.y, -half_z), Vector3(i0.x, i0.y, -half_z),
			-n_out, Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 1.0), Vector2(u0, 1.0)
		)
		# 前后侧面 (+Z / -Z)
		_add_quad(
			tool,
			Vector3(o0.x, o0.y, half_z), Vector3(o1.x, o1.y, half_z),
			Vector3(i1.x, i1.y, half_z), Vector3(i0.x, i0.y, half_z),
			Vector3.BACK, Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 1.0), Vector2(u0, 1.0)
		)
		_add_quad(
			tool,
			Vector3(i0.x, i0.y, -half_z), Vector3(i1.x, i1.y, -half_z),
			Vector3(o1.x, o1.y, -half_z), Vector3(o0.x, o0.y, -half_z),
			Vector3.FORWARD, Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 1.0), Vector2(u0, 1.0)
		)

	# 两端封口
	var t_start: Vector2 = (spine[1] - spine[0]).normalized()
	var s_o: Vector2 = spine[0] + normals2[0] * half_t
	var s_i: Vector2 = spine[0] - normals2[0] * half_t
	_add_quad(
		tool,
		Vector3(s_o.x, s_o.y, -half_z), Vector3(s_o.x, s_o.y, half_z),
		Vector3(s_i.x, s_i.y, half_z), Vector3(s_i.x, s_i.y, -half_z),
		Vector3(-t_start.x, -t_start.y, 0.0)
	)
	var last: int = count - 1
	var t_end: Vector2 = (spine[last] - spine[last - 1]).normalized()
	var e_o: Vector2 = spine[last] + normals2[last] * half_t
	var e_i: Vector2 = spine[last] - normals2[last] * half_t
	_add_quad(
		tool,
		Vector3(e_o.x, e_o.y, half_z), Vector3(e_o.x, e_o.y, -half_z),
		Vector3(e_i.x, e_i.y, -half_z), Vector3(e_i.x, e_i.y, half_z),
		Vector3(t_end.x, t_end.y, 0.0)
	)

	tool.generate_normals()
	tool.generate_tangents()
	var built: ArrayMesh = tool.commit()
	_u_mesh_cache[cache_key] = built
	return built


## 一体化冲压不锈钢锯齿切刀（连续尖锐 V 形锯齿波纹 + 开刃斜面）。
func _serrated_blade_mesh(width_z: float, tooth_count: int, plate_len: float, tooth_len: float, thickness: float) -> ArrayMesh:
	var cache_key: Array = [&"serrated_blade", width_z, tooth_count, plate_len, tooth_len, thickness]
	if _u_mesh_cache.has(cache_key):
		return _u_mesh_cache[cache_key] as ArrayMesh
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_z: float = width_z * 0.5
	var pitch: float = width_z / float(tooth_count)
	var x_back: float = -plate_len
	var x_root: float = 0.0
	var x_tip: float = tooth_len
	var y_top: float = thickness * 0.5
	var y_bot: float = -thickness * 0.5
	var y_edge: float = -thickness * 0.32

	# 后部安装基板（顶面、底面、背面、两侧端面）
	_add_quad(
		tool,
		Vector3(x_back, y_top, -half_z), Vector3(x_root, y_top, -half_z),
		Vector3(x_root, y_top, half_z), Vector3(x_back, y_top, half_z),
		Vector3.UP
	)
	_add_quad(
		tool,
		Vector3(x_back, y_bot, half_z), Vector3(x_root, y_bot, half_z),
		Vector3(x_root, y_bot, -half_z), Vector3(x_back, y_bot, -half_z),
		Vector3.DOWN
	)
	_add_quad(
		tool,
		Vector3(x_back, y_top, half_z), Vector3(x_back, y_bot, half_z),
		Vector3(x_back, y_bot, -half_z), Vector3(x_back, y_top, -half_z),
		Vector3.LEFT
	)
	_add_quad(
		tool,
		Vector3(x_back, y_top, -half_z), Vector3(x_back, y_bot, -half_z),
		Vector3(x_root, y_bot, -half_z), Vector3(x_root, y_top, -half_z),
		Vector3.FORWARD
	)
	_add_quad(
		tool,
		Vector3(x_root, y_top, half_z), Vector3(x_root, y_bot, half_z),
		Vector3(x_back, y_bot, half_z), Vector3(x_back, y_top, half_z),
		Vector3.BACK
	)

	# 连续 V 形开刃锯齿
	for i: int in range(tooth_count):
		var z0: float = -half_z + float(i) * pitch
		var z1: float = z0 + pitch
		var zm: float = (z0 + z1) * 0.5
		var top_l: Vector3 = Vector3(x_root, y_top, z0)
		var top_r: Vector3 = Vector3(x_root, y_top, z1)
		var bot_l: Vector3 = Vector3(x_root, y_bot, z0)
		var bot_r: Vector3 = Vector3(x_root, y_bot, z1)
		var tip_t: Vector3 = Vector3(x_tip, y_edge + 0.14, zm)
		var tip_b: Vector3 = Vector3(x_tip, y_edge - 0.14, zm)
		# 锯齿上斜面与下底面
		_add_tri(tool, top_l, tip_t, top_r, Vector2(0, 0), Vector2(1, 0.5), Vector2(0, 1), Vector3(0.35, 0.94, 0.0).normalized())
		_add_tri(tool, bot_r, tip_b, bot_l, Vector2(0, 1), Vector2(1, 0.5), Vector2(0, 0), Vector3.DOWN)
		# 锯齿左右 V 型刃侧壁
		var n_side_l: Vector3 = Vector3(pitch * 0.5, 0.0, -tooth_len).normalized()
		var n_side_r: Vector3 = Vector3(pitch * 0.5, 0.0, tooth_len).normalized()
		_add_quad(tool, top_l, bot_l, tip_b, tip_t, n_side_l)
		_add_quad(tool, tip_t, tip_b, bot_r, top_r, n_side_r)

	tool.generate_normals()
	tool.generate_tangents()
	var built: ArrayMesh = tool.commit()
	_u_mesh_cache[cache_key] = built
	return built


## 5×7 经典点阵字模绘制器（用于程序化高分辨率贴纸/契约/筹码纹理上的清晰复古印刷字）。
func _draw_pixel_text(
	img: Image,
	text: String,
	origin: Vector2i,
	scale_px: int,
	col: Color,
	letter_gap: int = 1
) -> void:
	const GLYPHS: Dictionary = {
		"A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
		"B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
		"C": ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
		"D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
		"E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
		"F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
		"G": ["01110", "10001", "10000", "10111", "10001", "10001", "01110"],
		"H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
		"I": ["01110", "00100", "00100", "00100", "00100", "00100", "01110"],
		"K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
		"L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
		"M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
		"N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
		"O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
		"P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
		"R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
		"S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
		"T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
		"U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
		"V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
		"W": ["10001", "10001", "10001", "10101", "10101", "11011", "10001"],
		"X": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
		"Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
		"0": ["01110", "10011", "10101", "10101", "11001", "10001", "01110"],
		"1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
		"2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
		"3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
		"4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
		"5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
		"6": ["01110", "10000", "11110", "10001", "10001", "10001", "01110"],
		"7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
		"8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
		"9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
		"$": ["00100", "01111", "10100", "01110", "00101", "11110", "00100"],
		"+": ["00000", "00100", "00100", "11111", "00100", "00100", "00000"],
		"%": ["11001", "11010", "00100", "00100", "01011", "10011", "00000"],
		"-": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
		":": ["00000", "00100", "00100", "00000", "00100", "00100", "00000"],
		".": ["00000", "00000", "00000", "00000", "00000", "01100", "01100"],
		" ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
	}
	var w: int = img.get_width()
	var h: int = img.get_height()
	var upper: String = text.to_upper()
	var cursor_x: int = origin.x
	for idx: int in range(upper.length()):
		var ch: String = upper.substr(idx, 1)
		var rows: Array = GLYPHS.get(ch, GLYPHS[" "]) as Array
		for r: int in range(rows.size()):
			var line: String = str(rows[r])
			for c: int in range(line.length()):
				if line.substr(c, 1) == "1":
					for sy: int in range(scale_px):
						var py: int = origin.y + r * scale_px + sy
						if py < 0 or py >= h:
							continue
						for sx: int in range(scale_px):
							var px: int = cursor_x + c * scale_px + sx
							if px >= 0 and px < w:
								var dst: Color = img.get_pixel(px, py)
								img.set_pixel(px, py, dst.blend(col))
		cursor_x += (5 + letter_gap) * scale_px


func _draw_star(img: Image, center: Vector2, outer_r: float, inner_r: float, fill: Color, border: Color) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var x0: int = maxi(0, int(floor(center.x - outer_r - 2.0)))
	var x1: int = mini(w - 1, int(ceil(center.x + outer_r + 2.0)))
	var y0: int = maxi(0, int(floor(center.y - outer_r - 2.0)))
	var y1: int = mini(h - 1, int(ceil(center.y + outer_r + 2.0)))
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(10):
		var a: float = -PI * 0.5 + TAU * float(i) / 10.0
		var r: float = outer_r if (i % 2 == 0) else inner_r
		pts.append(center + Vector2(cos(a) * r, sin(a) * r))
	for py: int in range(y0, y1 + 1):
		for px: int in range(x0, x1 + 1):
			var p: Vector2 = Vector2(float(px) + 0.5, float(py) + 0.5)
			if Geometry2D.is_point_in_polygon(p, pts):
				var min_d: float = 999.0
				for k: int in range(10):
					var seg_p: Vector2 = Geometry2D.get_closest_point_to_segment(p, pts[k], pts[(k + 1) % 10])
					min_d = minf(min_d, p.distance_to(seg_p))
				var c: Color = border if min_d < 1.8 else fill
				var dst: Color = img.get_pixel(px, py)
				img.set_pixel(px, py, dst.blend(c))


func _make_cached_texture(key: StringName, img: Image) -> ImageTexture:
	img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_art_textures[key] = tex
	return tex


## 伪造大奖星标贴纸程序化贴图（金边红底 + 五角大奖星 + 复古票面印刷网点 + WIN $40）。
func _counterfeit_patch_texture() -> ImageTexture:
	var key: StringName = &"counterfeit_patch_v2"
	if _art_textures.has(key):
		return _art_textures[key] as ImageTexture
	const W: int = 256
	const H: int = 160
	var img: Image = Image.create(W, H, false, Image.FORMAT_RGBA8)
	for y: int in range(H):
		var v: float = float(y) / float(H - 1)
		for x: int in range(W):
			var u: float = float(x) / float(W - 1)
			var dx: float = minf(float(x), float(W - 1 - x))
			var dy: float = minf(float(y), float(H - 1 - y))
			var edge: float = minf(dx, dy)
			# 半透明琥珀胶带微边 + 克制明度复古金边深红奖票贴纸（防保险柜射灯过曝）
			if edge < 4.0:
				img.set_pixel(x, y, Color(0.84, 0.65, 0.18, 0.36))
			elif edge < 11.0:
				var gold_shade: float = 0.78 + 0.12 * sin(u * 24.0 + v * 10.0)
				img.set_pixel(x, y, Color(0.92 * gold_shade, 0.72 * gold_shade, 0.24 * gold_shade, 0.98))
			elif edge < 14.5:
				img.set_pixel(x, y, Color(0.18, 0.03, 0.05, 0.98))
			elif edge < 18.0:
				var dash: bool = ((x + y) / 6) % 2 == 0
				img.set_pixel(x, y, Color(0.86, 0.70, 0.28, 0.96) if dash else Color(0.54, 0.06, 0.11, 0.98))
			else:
				# 复古彩票印刷网格 + 沉稳径向深红渐变
				var cx: float = (u - 0.5) * 2.0
				var cy: float = (v - 0.5) * 2.0
				var radial: float = clampf(1.0 - (cx * cx * 0.35 + cy * cy * 0.55), 0.22, 1.0)
				var grid_dot: float = 0.05 if ((x % 8 < 2) and (y % 8 < 2)) else 0.0
				var diag_line: float = 0.04 if ((x + y) % 10 == 0) else 0.0
				var r_ch: float = clampf(0.46 + 0.28 * radial + grid_dot + diag_line, 0.0, 0.84)
				var g_ch: float = clampf(0.04 + 0.05 * radial + grid_dot * 0.4, 0.0, 0.20)
				var b_ch: float = clampf(0.07 + 0.04 * radial, 0.0, 0.20)
				img.set_pixel(x, y, Color(r_ch, g_ch, b_ch, 0.98))

	# 顶部与底部装饰金线框与伪造防伪细条
	for x: int in range(22, W - 22):
		for by: int in [26, 27, H - 28, H - 27]:
			img.set_pixel(x, by, Color(0.86, 0.68, 0.24, 0.94))
		if x % 6 < 3:
			img.set_pixel(x, 32, Color(0.86, 0.74, 0.38, 0.55))
			img.set_pixel(x, H - 33, Color(0.86, 0.74, 0.38, 0.55))

	# 左右大/小五角大奖星
	_draw_star(img, Vector2(46.0, 80.0), 21.0, 9.0, Color("e6c24c"), Color("3d1004"))
	_draw_star(img, Vector2(214.0, 80.0), 16.0, 7.0, Color("e6c24c"), Color("3d1004"))

	# 居中醒目「WIN」与「$40」复古印刷字样（加深投影与克制暖金高光）
	_draw_pixel_text(img, "WIN", Vector2i(90, 45), 4, Color(0.14, 0.01, 0.02, 0.94), 2)
	_draw_pixel_text(img, "WIN", Vector2i(87, 42), 4, Color("edd898"), 2)
	_draw_pixel_text(img, "$40", Vector2i(84, 87), 5, Color(0.14, 0.01, 0.02, 0.96), 1)
	_draw_pixel_text(img, "$40", Vector2i(81, 84), 5, Color("f0c446"), 1)
	return _make_cached_texture(key, img)


## 镀金赌场筹码表面程序化贴图（滚花边框 + 四角菱形纹 + 辐射防伪线 + 立体 $ 徽记）。
func _casino_chip_face_texture() -> ImageTexture:
	var key: StringName = &"casino_chip_face_v1"
	if _art_textures.has(key):
		return _art_textures[key] as ImageTexture
	const S: int = 192
	var img: Image = Image.create(S, S, false, Image.FORMAT_RGB8)
	var half: float = float(S - 1) * 0.5
	for y: int in range(S):
		for x: int in range(S):
			var dx: float = (float(x) - half) / half
			var dy: float = (float(y) - half) / half
			var r: float = minf(0.98, sqrt(dx * dx + dy * dy))
			var ang: float = atan2(dy, dx)
			var rays: float = 0.5 + 0.5 * sin(ang * 24.0)
			var shade: float = 0.90 + 0.10 * (1.0 - r * 0.4) - 0.06 * dy
			var col: Color = Color(0.96 * shade, 0.75 * shade, 0.29 * shade, 1.0)
			if r > 0.88:
				var tooth: bool = int(floor((ang + PI) / TAU * 32.0)) % 2 == 0
				col = Color(1.0, 0.84, 0.40, 1.0) if tooth else Color(0.56, 0.34, 0.10, 1.0)
			elif r > 0.82:
				col = Color(0.28, 0.14, 0.05, 1.0)
			elif r > 0.66:
				# 外环装饰段与四角红金菱形
				var quad_ang: float = fposmod(ang + PI * 0.25, PI * 0.5) - PI * 0.25
				if absf(quad_ang) < 0.11 and absf(r - 0.74) < 0.055:
					col = Color(0.76, 0.11, 0.18, 1.0)
				else:
					var ring_g: float = 0.82 + 0.12 * rays
					col = Color(0.95 * ring_g, 0.74 * ring_g, 0.28 * ring_g, 1.0)
			elif r > 0.61:
				col = Color(0.38, 0.20, 0.06, 1.0)
			else:
				var inner_g: float = 0.84 + 0.09 * rays + 0.08 * (1.0 - r)
				col = Color(0.98 * inner_g, 0.79 * inner_g, 0.34 * inner_g, 1.0)
			img.set_pixel(x, y, col)

	# 中心深雕立体 $ 徽记
	_draw_pixel_text(img, "$", Vector2i(74, 58), 9, Color(0.32, 0.15, 0.03, 0.92), 1)
	_draw_pixel_text(img, "$", Vector2i(71, 55), 9, Color("fff3c4"), 1)
	return _make_cached_texture(key, img)


## 磁铁陈列座极性微仪表盘贴图（高对比暗炭精密盘面 + N/S 红青极性弧段 + 精细刻度线 + 加粗指针与轴钉）。
func _magnet_gauge_texture() -> ImageTexture:
	var key: StringName = &"magnet_gauge_v2"
	if _art_textures.has(key):
		return _art_textures[key] as ImageTexture
	const W: int = 128
	const H: int = 80
	var img: Image = Image.create(W, H, false, Image.FORMAT_RGB8)
	var cx: float = float(W) * 0.5
	var cy: float = float(H) * 0.84
	for y: int in range(H):
		for x: int in range(W):
			var u: float = float(x) / float(W - 1)
			var v: float = float(y) / float(H - 1)
			var dist_c: float = sqrt(pow((u - 0.5) * 1.4, 2.0) + pow((v - 0.65) * 1.2, 2.0))
			var vig: float = clampf(1.0 - dist_c * 0.45, 0.55, 1.0)
			# 高对比暗炭复古精密仪表面板，在保险柜直照射灯下绝不过曝泛白
			var bg: Color = Color(0.14 * vig, 0.16 * vig, 0.21 * vig)
			if x < 3 or x >= W - 3 or y < 3 or y >= H - 3:
				bg = Color("0c0f16")
			elif x == 4 or x == W - 5 or y == 4 or y == H - 5:
				bg = Color("7a5b2a")
			img.set_pixel(x, y, bg)

	# 外圈复古黄铜细环 + 红/金/青极性弧段
	for step: int in range(180):
		var frac: float = float(step) / 179.0
		var a: float = lerpf(-PI * 0.85, -PI * 0.15, frac)
		var ca: float = cos(a)
		var sa: float = sin(a)
		for rr_i: int in range(41, 49):
			var px: int = int(round(cx + ca * float(rr_i)))
			var py: int = int(round(cy + sa * float(rr_i)))
			if px >= 5 and px < W - 5 and py >= 5 and py < H - 5:
				var c: Color
				if rr_i >= 47:
					c = Color("b0843c")
				elif frac < 0.42:
					c = Color("e62b42")
				elif frac > 0.58:
					c = Color("28d6eb")
				else:
					c = Color("e3b44c")
				img.set_pixel(px, py, c)

	# 9 道高对比径向精细刻度线
	for tick: int in range(9):
		var a: float = lerpf(-PI * 0.85, -PI * 0.15, float(tick) / 8.0)
		var ca: float = cos(a)
		var sa: float = sin(a)
		var is_major: bool = (tick % 2 == 0)
		var r_start: int = 33 if is_major else 36
		var r_end: int = 49
		var tick_col: Color = Color("f2e4c2") if is_major else Color("a89c84")
		for rr_i: int in range(r_start, r_end + 1):
			var px: int = int(round(cx + ca * float(rr_i)))
			var py: int = int(round(cy + sa * float(rr_i)))
			if px >= 5 and px < W - 5 and py >= 5 and py < H - 5:
				img.set_pixel(px, py, tick_col)
				if is_major and px + 1 < W - 5:
					img.set_pixel(px + 1, py, tick_col)

	# 左右微极性字符 N / S
	_draw_pixel_text(img, "N", Vector2i(10, 56), 2, Color("ff6b7d"), 1)
	_draw_pixel_text(img, "S", Vector2i(107, 56), 2, Color("66f0ff"), 1)

	# 加粗高对比猩红指针（偏向右侧强磁区，带暗影与暖金高光芯线）
	var na: float = -PI * 0.27
	var nca: float = cos(na)
	var nsa: float = sin(na)
	for d: int in range(4, 46):
		var px: int = int(round(cx + nca * float(d)))
		var py: int = int(round(cy + nsa * float(d)))
		for oy: int in [-1, 0, 1]:
			for ox: int in [-1, 0, 1]:
				var sx: int = px + ox + 1
				var sy: int = py + oy + 2
				if sx >= 5 and sx < W - 5 and sy >= 5 and sy < H - 5:
					img.set_pixel(sx, sy, Color("090b10"))
	for d: int in range(4, 46):
		var px: int = int(round(cx + nca * float(d)))
		var py: int = int(round(cy + nsa * float(d)))
		for oy: int in [-1, 0, 1]:
			for ox: int in [-1, 0, 1]:
				if px + ox >= 5 and px + ox < W - 5 and py + oy >= 5 and py + oy < H - 5:
					img.set_pixel(px + ox, py + oy, Color("ff3b30"))
		if px >= 5 and px < W - 5 and py >= 5 and py < H - 5:
			img.set_pixel(px, py, Color("ffe08a"))

	# 中心黄铜指针轴钉
	for oy: int in range(-7, 8):
		for ox: int in range(-7, 8):
			var rr: float = sqrt(float(ox * ox + oy * oy))
			var px: int = int(round(cx)) + ox
			var py: int = int(round(cy)) + oy
			if rr <= 7.0 and px >= 4 and px < W - 4 and py >= 4 and py < H - 4:
				var hub_col: Color = Color("2b1d0c") if rr < 2.6 else (Color("e8b954") if rr < 5.2 else Color("8c5e1f"))
				img.set_pixel(px, py, hub_col)

	return _make_cached_texture(key, img)


## 连黑保底保险单 512×640 程序化复古羊皮纸契约纹理（沉稳暖旧羊皮纸防过曝 + 防伪扭索花边 + 宽敞三段深蓝烫金顶栏 + 高对比条款与阶梯表 + 浓郁红印戳 + 手写体签名）。
func _policy_parchment_texture() -> ImageTexture:
	var key: StringName = &"policy_parchment_v2"
	if _art_textures.has(key):
		return _art_textures[key] as ImageTexture
	const W: int = 512
	const H: int = 640
	var img: Image = Image.create(W, H, false, Image.FORMAT_RGB8)
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 4419
	noise.frequency = 0.025
	noise.fractal_octaves = 3

	var navy_col: Color = Color("0c1b3a")
	var gold_col: Color = Color("b58230")
	var gold_hi: Color = Color("d9ad52")
	var ink_sepia: Color = Color("1f1610")
	var ink_soft: Color = Color("36281c")

	# 1) 沉稳暖旧羊皮纸纤维底纹（基准 RGB 约 0.76 / 0.69 / 0.56，防柜内双射灯直照过曝洗白）
	for y: int in range(H):
		var v: float = float(y) / float(H - 1)
		var laid: float = 0.015 if (y % 4 == 0) else 0.0
		for x: int in range(W):
			var u: float = float(x) / float(W - 1)
			var n: float = noise.get_noise_2d(float(x), float(y))
			var fine: float = noise.get_noise_2d(float(x) * 4.5, float(y) * 4.5) * 0.028
			var edge_x: float = minf(u, 1.0 - u)
			var edge_y: float = minf(v, 1.0 - v)
			var vig: float = clampf(minf(edge_x, edge_y) * 8.5, 0.0, 1.0)
			var age: float = (1.0 - vig) * 0.13
			# 微弱中心菱形底纹水印
			var wm: float = 0.020 if ((absi(x - W / 2) + absi(y - H / 2)) % 28 < 2 and y > 180 and y < 560) else 0.0
			var r_c: float = clampf(0.760 + n * 0.034 + fine - age * 0.55 - laid - wm, 0.50, 0.82)
			var g_c: float = clampf(0.690 + n * 0.036 + fine - age * 0.78 - laid - wm, 0.43, 0.75)
			var b_c: float = clampf(0.560 + n * 0.038 + fine - age * 1.02 - laid - wm, 0.32, 0.63)
			img.set_pixel(x, y, Color(r_c, g_c, b_c))

	# 2) 四周复古双线花边装饰框 + 细腻正弦防伪扭索纹（Guilloché）
	for y: int in range(14, H - 14):
		for x: int in range(14, W - 14):
			var dx: int = mini(x - 14, (W - 15) - x)
			var dy: int = mini(y - 14, (H - 15) - y)
			var d: int = mini(dx, dy)
			if d == 0 or d == 1 or d == 18 or d == 19:
				img.set_pixel(x, y, navy_col)
			elif d == 3 or d == 4 or d == 15 or d == 16:
				img.set_pixel(x, y, gold_col)
			elif d >= 6 and d <= 13:
				# 扭索双波浪干涉纹
				var along: float = float(x) if dy < dx else float(y)
				var across: float = float(d - 6) / 7.0
				var wave_a: float = 0.5 + 0.42 * sin(along * 0.24)
				var wave_b: float = 0.5 + 0.42 * sin(along * 0.24 + PI)
				if absf(across - wave_a) < 0.17 or absf(across - wave_b) < 0.17:
					img.set_pixel(x, y, gold_col.lerp(navy_col, 0.52))

	# 四角复古圆花饰点
	for cy: int in [24, H - 25]:
		for cx: int in [24, W - 25]:
			for oy: int in range(-9, 10):
				for ox: int in range(-9, 10):
					var rr: float = sqrt(float(ox * ox + oy * oy))
					if rr <= 9.0:
						var c: Color = gold_hi if rr < 3.5 else (navy_col if rr < 6.5 else gold_col)
						img.set_pixel(cx + ox, cy + oy, c)

	# 3) 加高深蓝烫金顶栏（y=40..172）：上排英文贴近上金线(54..68)，下排编号贴近下金线(144..158)，中段留出 76px (19.5mm) 充足净空供中文 Label3D 零重叠居中
	for y: int in range(40, 173):
		for x: int in range(44, W - 44):
			var hatch: float = 0.032 if ((x + y) % 8 == 0) else 0.0
			var grad: float = 1.0 - absf(float(x - W / 2)) / float(W) * 0.30
			var c: Color = Color(
				clampf(navy_col.r * grad + hatch, 0.0, 1.0),
				clampf(navy_col.g * grad + hatch, 0.0, 1.0),
				clampf(navy_col.b * grad + hatch * 1.4, 0.0, 1.0)
			)
			if y <= 43 or y >= 169 or x <= 47 or x >= W - 48:
				c = gold_hi
			elif y == 48 or y == 164:
				c = gold_col
			img.set_pixel(x, y, c)
	_draw_pixel_text(img, "BLACK MARKET UNDERWRITERS", Vector2i(107, 54), 2, Color("edd088"), 1)
	_draw_pixel_text(img, "NO. 0847-BM   COLD STREAK", Vector2i(107, 144), 2, Color("a8c9f5"), 1)

	# 4) 契约条款印刷排版（加深墨迹对比度 + 金色分隔线 + 高对比理赔阶梯表）
	var clause_blocks: Array[Array] = [
		[192, 62, 444, [52, 34, 68, 42, 58, 46, 38]],
		[208, 62, 444, [40, 62, 36, 54, 48, 66, 30]],
		[224, 62, 408, [58, 44, 32, 64, 42, 52]],
		[246, 62, 444, [44, 56, 38, 62, 50, 44, 34]],
		[262, 62, 444, [64, 36, 52, 44, 58, 48, 28]],
		[278, 62, 372, [48, 40, 62, 36, 54]],
	]
	for blk: Array in clause_blocks:
		var by: int = int(blk[0])
		var cx_pos: int = int(blk[1])
		var max_x: int = int(blk[2])
		var segs: Array = blk[3] as Array
		for s_val: Variant in segs:
			var sw: int = int(s_val)
			if cx_pos + sw > max_x:
				break
			for ry: int in range(by, by + 6):
				for rx: int in range(cx_pos, cx_pos + sw):
					var jitter: float = 0.05 if ((rx + ry) % 3 == 0) else 0.0
					var tc: Color = ink_sepia.lightened(jitter) if ry < by + 5 else ink_soft
					img.set_pixel(rx, ry, tc)
			cx_pos += sw + 10

	# 金色装饰分隔线
	for x: int in range(62, W - 62):
		img.set_pixel(x, 296, gold_col)
		img.set_pixel(x, 297, gold_col)
		img.set_pixel(x, 300, navy_col)
		img.set_pixel(x, 301, navy_col)

	# 赔付阶梯明细表（加粗深蓝三格边框 + 沉稳暖棕表头底色 + 双重加粗深红数字）
	for y: int in range(314, 385):
		for x: int in range(62, W - 62):
			var is_border: bool = (
				y <= 316 or y >= 382 or x <= 64 or x >= W - 65
				or abs(x - 191) <= 1 or abs(x - 321) <= 1
				or y == 342 or y == 343
			)
			if is_border:
				img.set_pixel(x, y, navy_col)
			elif y < 342:
				img.set_pixel(x, y, Color("b89d6e"))
			else:
				img.set_pixel(x, y, Color("cbb68e"))
	for ox: int in [0, 1]:
		_draw_pixel_text(img, "10 LOSS", Vector2i(82 + ox, 323), 2, navy_col, 1)
		_draw_pixel_text(img, "50 LOSS", Vector2i(212 + ox, 323), 2, navy_col, 1)
		_draw_pixel_text(img, "100 MAX", Vector2i(340 + ox, 323), 2, navy_col, 1)
		_draw_pixel_text(img, "+10%", Vector2i(92 + ox, 353), 3, Color("7e0c1b"), 1)
		_draw_pixel_text(img, "+50%", Vector2i(222 + ox, 353), 3, Color("7e0c1b"), 1)
		_draw_pixel_text(img, "+100%", Vector2i(342 + ox, 353), 3, Color("7e0c1b"), 1)

	# 5) 红色斜盖印戳（MAX +100%，加粗双框与高饱和浓郁印泥油墨）
	var stamp_img: Image = Image.create(236, 78, false, Image.FORMAT_RGBA8)
	stamp_img.fill(Color(0, 0, 0, 0))
	var stamp_red: Color = Color(0.60, 0.04, 0.09, 0.96)
	for sy: int in range(78):
		for sx: int in range(236):
			var on_outer: bool = sx < 6 or sx >= 230 or sy < 6 or sy >= 72
			var on_inner: bool = (sx >= 10 and sx < 13 or sx >= 223 and sx < 226) and sy >= 10 and sy < 68
			var on_inner_h: bool = (sy >= 10 and sy < 13 or sy >= 65 and sy < 68) and sx >= 10 and sx < 226
			if on_outer or on_inner or on_inner_h:
				stamp_img.set_pixel(sx, sy, stamp_red)
	for ox: int in [0, 1]:
		_draw_pixel_text(stamp_img, "MAX +100%", Vector2i(26 + ox, 26), 3, Color(0.64, 0.03, 0.08, 0.98), 1)

	var stamp_center: Vector2 = Vector2(182.0, 460.0)
	var ang: float = deg_to_rad(-11.0)
	var ca: float = cos(ang)
	var sa: float = sin(ang)
	for py: int in range(394, 530):
		for px: int in range(48, 320):
			var rel: Vector2 = Vector2(float(px), float(py)) - stamp_center
			var lx: float = rel.x * ca + rel.y * sa + 118.0
			var ly: float = -rel.x * sa + rel.y * ca + 39.0
			var ix: int = int(round(lx))
			var iy: int = int(round(ly))
			if ix >= 0 and ix < 236 and iy >= 0 and iy < 78:
				var sc: Color = stamp_img.get_pixel(ix, iy)
				if sc.a > 0.05:
					var grain_k: float = 0.84 + 0.16 * clampf(noise.get_noise_2d(float(px) * 7.0, float(py) * 7.0) + 0.65, 0.0, 1.0)
					var blended: Color = Color(sc.r, sc.g, sc.b, sc.a * grain_k)
					img.set_pixel(px, py, img.get_pixel(px, py).blend(blended))

	# 6) 加深签名横线、标注文字与浓郁钢笔连笔手写签名
	for x: int in range(68, 286):
		if x % 5 < 4:
			img.set_pixel(x, 562, Color("241a12"))
			img.set_pixel(x, 563, Color("241a12"))
	for ox: int in [0, 1]:
		_draw_pixel_text(img, "AUTHORIZED SIGNATURE", Vector2i(76 + ox, 571), 2, Color("241a12"), 1)
	for step: int in range(360):
		var t: float = float(step) / 359.0
		var sx_f: float = 78.0 + t * 188.0 + sin(t * 28.0) * 6.5 * (1.0 - t * 0.4)
		var sy_f: float = 545.0 - sin(t * 22.0) * 14.0 * exp(-pow((t - 0.18) * 3.2, 2.0)) - sin(t * 42.0) * 7.5 + cos(t * 11.0) * 4.0
		var thick: int = 3 if sin(t * 22.0) > 0.0 else 2
		var cx_i: int = int(round(sx_f))
		var cy_i: int = int(round(sy_f))
		for oy: int in range(-thick, thick + 1):
			for ox: int in range(-thick, thick + 1):
				var px: int = cx_i + ox
				var py: int = cy_i + oy
				if px >= 50 and px < W - 50 and py >= 500 and py < 590:
					img.set_pixel(px, py, Color("120d0c"))

	return _make_cached_texture(key, img)


## 带微弱纸张自然起伏波纹的羊皮纸表面网格（正面朝 +Z，缓存于 _u_mesh_cache）。
func _parchment_sheet_mesh(width: float, height: float) -> ArrayMesh:
	var cache_key: Array = [&"parchment_sheet_v1", width, height]
	if _u_mesh_cache.has(cache_key):
		return _u_mesh_cache[cache_key] as ArrayMesh
	const COLS: int = 12
	const ROWS: int = 14
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	for r: int in range(ROWS + 1):
		var v: float = float(r) / float(ROWS)
		var y: float = lerpf(height * 0.5, -height * 0.5, v)
		for c: int in range(COLS + 1):
			var u: float = float(c) / float(COLS)
			var x: float = lerpf(-width * 0.5, width * 0.5, u)
			# 边缘压入画框，内部呈现微弱羊皮纸波浪起伏（最大约 1.1mm）
			var env: float = sin(u * PI) * sin(v * PI)
			var z: float = env * (0.65 * sin(u * PI * 2.2 + v * 1.6) + 0.45 * cos(v * PI * 2.5 - u * 1.1)) + 0.35 * env
			pts.append(Vector3(x, y, z))
			uvs.append(Vector2(u, v))
	var stride: int = COLS + 1
	for r: int in range(ROWS):
		for c: int in range(COLS):
			var i0: int = r * stride + c
			var i1: int = i0 + 1
			var i2: int = i0 + stride + 1
			var i3: int = i0 + stride
			_add_quad(tool, pts[i0], pts[i1], pts[i2], pts[i3], Vector3.BACK, uvs[i0], uvs[i1], uvs[i2], uvs[i3])
	tool.generate_normals()
	tool.generate_tangents()
	var built: ArrayMesh = tool.commit()
	_u_mesh_cache[cache_key] = built
	return built


## 多波瓣不规则熔蜡滴落外缘火漆印章网格（+Z 朝前，中心下凹形成真实压印凹盆）。
func _wax_seal_mesh(base_radius: float, rim_height: float, dish_height: float) -> ArrayMesh:
	var cache_key: Array = [&"wax_seal_v1", base_radius, rim_height, dish_height]
	if _u_mesh_cache.has(cache_key):
		return _u_mesh_cache[cache_key] as ArrayMesh
	const ANG_SEGS: int = 44
	const RAD_PROFILE: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(0.28, 0.0),
		Vector2(0.56, 0.0),
		Vector2(0.66, 0.35),
		Vector2(0.76, 0.92),
		Vector2(0.86, 1.00),
		Vector2(0.95, 0.78),
		Vector2(1.00, 0.36),
		Vector2(0.98, 0.0),
	]
	var rings: Array[Array] = []
	for p_idx: int in range(RAD_PROFILE.size()):
		var pf: Vector2 = RAD_PROFILE[p_idx]
		var frac_r: float = pf.x
		var z_val: float = dish_height + pf.y * (rim_height - dish_height) if p_idx < RAD_PROFILE.size() - 1 else 0.0
		var ring: Array[Vector3] = []
		for a_idx: int in range(ANG_SEGS):
			var th: float = TAU * float(a_idx) / float(ANG_SEGS)
			# 多频率有机熔蜡波瓣扰动（外缘最明显，内凹圆盘保持工整）
			var lobe: float = 1.0 + (0.095 * sin(5.0 * th + 0.35) + 0.060 * cos(8.0 * th - 0.50) + 0.032 * sin(13.0 * th + 1.2)) * smoothstep(0.50, 1.0, frac_r)
			var rr: float = base_radius * frac_r * lobe
			ring.append(Vector3(cos(th) * rr, sin(th) * rr, z_val))
		rings.append(ring)

	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r_idx: int in range(rings.size() - 1):
		var r0: Array = rings[r_idx] as Array
		var r1: Array = rings[r_idx + 1] as Array
		var v0: float = float(r_idx) / float(rings.size() - 1)
		var v1: float = float(r_idx + 1) / float(rings.size() - 1)
		for a_idx: int in range(ANG_SEGS):
			var anxt: int = (a_idx + 1) % ANG_SEGS
			var p00: Vector3 = r0[a_idx] as Vector3
			var p01: Vector3 = r0[anxt] as Vector3
			var p11: Vector3 = r1[anxt] as Vector3
			var p10: Vector3 = r1[a_idx] as Vector3
			var u0: float = float(a_idx) / float(ANG_SEGS)
			var u1: float = float(a_idx + 1) / float(ANG_SEGS)
			var out_n: Vector3 = ((p01 - p00).cross(p10 - p00)).normalized()
			if r_idx < rings.size() - 3:
				if out_n.z < 0.0:
					out_n = -out_n
			else:
				var radial: Vector3 = Vector3(p10.x, p10.y, 0.25).normalized()
				if out_n.dot(radial) < 0.0:
					out_n = -out_n
			if r_idx == 0:
				_add_tri(tool, p00, p11, p10, Vector2(0.5, 0.5), Vector2(u1, v1), Vector2(u0, v1), Vector3.BACK)
			else:
				_add_quad(tool, p00, p01, p11, p10, out_n, Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1))
	tool.generate_normals()
	tool.generate_tangents()
	var built: ArrayMesh = tool.commit()
	_u_mesh_cache[cache_key] = built
	return built


## 带微弧起伏与底部 V 形燕尾缺口的立体金丝缎带网格（起点在原点，向下延伸）。
func _swallowtail_ribbon_mesh(width: float, length: float, notch_depth: float, curve_dir: float) -> ArrayMesh:
	var cache_key: Array = [&"swallowtail_ribbon_v2", width, length, notch_depth, curve_dir]
	if _u_mesh_cache.has(cache_key):
		return _u_mesh_cache[cache_key] as ArrayMesh
	const SEGS: int = 14
	var half_w: float = width * 0.5
	var thick: float = 0.70
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	var l_pts: Array[Vector3] = []
	var m_pts: Array[Vector3] = []
	var r_pts: Array[Vector3] = []
	for i: int in range(SEGS + 1):
		var t: float = float(i) / float(SEGS)
		var y: float = -t * length
		var sway_x: float = curve_dir * (t * t * 3.8 + sin(t * PI) * 1.0)
		var wave_z: float = sin(t * PI * 1.2) * 1.45 + t * 0.55
		var w_taper: float = lerpf(0.88, 1.04, t)
		var y_mid: float = y + notch_depth * pow(t, 4.0)
		l_pts.append(Vector3(sway_x - half_w * w_taper, y, wave_z))
		m_pts.append(Vector3(sway_x, y_mid, wave_z + 0.28))
		r_pts.append(Vector3(sway_x + half_w * w_taper, y, wave_z))

	var dz: Vector3 = Vector3(0.0, 0.0, thick)
	for i: int in range(SEGS):
		var v0: float = float(i) / float(SEGS)
		var v1: float = float(i + 1) / float(SEGS)
		# 左半幅与右半幅（底部自然形成 V 形燕尾缺口）
		_add_quad(tool, l_pts[i], m_pts[i], m_pts[i + 1], l_pts[i + 1], Vector3.BACK, Vector2(0.0, v0), Vector2(0.5, v0), Vector2(0.5, v1), Vector2(0.0, v1))
		_add_quad(tool, m_pts[i], r_pts[i], r_pts[i + 1], m_pts[i + 1], Vector3.BACK, Vector2(0.5, v0), Vector2(1.0, v0), Vector2(1.0, v1), Vector2(0.5, v1))
		# 背面
		_add_quad(tool, m_pts[i] - dz, l_pts[i] - dz, l_pts[i + 1] - dz, m_pts[i + 1] - dz, Vector3.FORWARD)
		_add_quad(tool, r_pts[i] - dz, m_pts[i] - dz, m_pts[i + 1] - dz, r_pts[i + 1] - dz, Vector3.FORWARD)
		# 左右缎带薄侧边
		_add_quad(tool, l_pts[i] - dz, l_pts[i], l_pts[i + 1], l_pts[i + 1] - dz, Vector3.LEFT)
		_add_quad(tool, r_pts[i], r_pts[i] - dz, r_pts[i + 1] - dz, r_pts[i + 1], Vector3.RIGHT)

	tool.generate_normals()
	tool.generate_tangents()
	var built: ArrayMesh = tool.commit()
	_u_mesh_cache[cache_key] = built
	return built


## 深紫红天鹅绒骰盘内衬程序化纹理（微细径向绒面光泽 + 内圈烫金细环与八分罗盘刻度）。
func _dice_velvet_texture() -> ImageTexture:
	var key: StringName = &"dice_velvet_v1"
	if _art_textures.has(key):
		return _art_textures[key] as ImageTexture
	const S: int = 256
	var img: Image = Image.create(S, S, false, Image.FORMAT_RGB8)
	var half: float = float(S - 1) * 0.5
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 9012
	noise.frequency = 0.22
	noise.fractal_octaves = 2
	for y: int in range(S):
		for x: int in range(S):
			var dx: float = (float(x) - half) / half
			var dy: float = (float(y) - half) / half
			var r: float = sqrt(dx * dx + dy * dy)
			var ang: float = atan2(dy, dx)
			var nap: float = noise.get_noise_2d(float(x), float(y)) * 0.06
			var sheen: float = exp(-r * r * 1.4) * 0.16 + 0.04 * cos(ang * 2.0 - 0.6) * (1.0 - r * 0.5)
			var edge_shade: float = smoothstep(0.68, 1.0, r) * 0.18
			var base_r: float = clampf(0.36 + sheen - edge_shade + nap, 0.12, 0.72)
			var base_g: float = clampf(0.11 + sheen * 0.35 - edge_shade * 0.6 + nap * 0.4, 0.04, 0.34)
			var base_b: float = clampf(0.24 + sheen * 0.65 - edge_shade * 0.8 + nap * 0.5, 0.08, 0.50)
			var col: Color = Color(base_r, base_g, base_b)
			# 内圈烫金双细环与八分菱形小饰点
			if absf(r - 0.86) < 0.013 or absf(r - 0.81) < 0.006:
				col = Color("e8b654")
			elif absf(r - 0.835) < 0.014:
				var oct: float = absf(fposmod(ang + PI * 0.125, PI * 0.25) - PI * 0.125)
				if oct < 0.035:
					col = Color("ffd97d")
			img.set_pixel(x, y, col)
	return _make_cached_texture(key, img)


## 真正「真圆角球切 + 六面真实物理凹坑」黑曜石拉丝金属赌场骰子主体网格。
func _carved_die_mesh(edge: float, bevel: float, face_pips: Array[Array]) -> ArrayMesh:
	var cache_key: Array = [&"carved_casino_die_v1", edge, bevel]
	if _u_mesh_cache.has(cache_key):
		return _u_mesh_cache[cache_key] as ArrayMesh

	var half: float = edge * 0.5
	var r_bev: float = minf(bevel, edge * 0.22)
	var flat_h: float = half - r_bev
	var core: Vector3 = Vector3.ONE * flat_h
	var tile_w: float = (flat_h * 2.0) / 3.0
	var tile_h: float = tile_w * 0.5
	const STEPS: int = 5
	var samples: PackedFloat32Array = PackedFloat32Array()
	for i: int in range(STEPS):
		samples.append(-half + r_bev * float(i) / float(STEPS))
	samples.append(-flat_h)
	samples.append(-flat_h / 3.0)
	samples.append(flat_h / 3.0)
	samples.append(flat_h)
	for i: int in range(1, STEPS + 1):
		samples.append(flat_h + r_bev * float(i) / float(STEPS))
	var cnt: int = samples.size()

	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	for face: Array in face_pips:
		var n: Vector3 = face[0] as Vector3
		var u_ax: Vector3 = face[1] as Vector3
		var v_ax: Vector3 = face[2] as Vector3
		var coords: Array = face[3] as Array
		var is_ace: bool = bool(face[4])

		var pip_lookup: Dictionary = {}
		for pt_var: Variant in coords:
			var pt: Vector2 = pt_var as Vector2
			pip_lookup[Vector2i(int(round(pt.x)), int(round(pt.y)))] = true

		# 1) 外围真球切圆角棱边网格（跳过中央 3×3 凹坑面板区，确保边界顶点 1 对 1 无缝缝合）
		var grid_p: Array[Vector3] = []
		var grid_n: Array[Vector3] = []
		var grid_uv: Array[Vector2] = []
		grid_p.resize(cnt * cnt)
		grid_n.resize(cnt * cnt)
		grid_uv.resize(cnt * cnt)
		for row: int in range(cnt):
			var sv: float = samples[row]
			for col: int in range(cnt):
				var su: float = samples[col]
				var raw: Vector3 = n * half + u_ax * su + v_ax * sv
				var clamped: Vector3 = raw.clamp(-core, core)
				var vn: Vector3 = (raw - clamped).normalized()
				var vp: Vector3 = clamped + vn * r_bev
				var idx: int = row * cnt + col
				grid_p[idx] = vp
				grid_n[idx] = vn
				grid_uv[idx] = Vector2(0.5 + su / edge, 0.5 - sv / edge)

		for row: int in range(cnt - 1):
			for col: int in range(cnt - 1):
				if row >= STEPS and row < STEPS + 3 and col >= STEPS and col < STEPS + 3:
					continue
				var i00: int = row * cnt + col
				var i10: int = i00 + 1
				var i11: int = i00 + cnt + 1
				var i01: int = i00 + cnt
				var avg_n: Vector3 = (grid_n[i00] + grid_n[i10] + grid_n[i11] + grid_n[i01]).normalized()
				_add_tri_n(tool, grid_p[i00], grid_p[i10], grid_p[i11], grid_n[i00], grid_n[i10], grid_n[i11], grid_uv[i00], grid_uv[i10], grid_uv[i11], avg_n)
				_add_tri_n(tool, grid_p[i00], grid_p[i11], grid_p[i01], grid_n[i00], grid_n[i11], grid_n[i01], grid_uv[i00], grid_uv[i11], grid_uv[i01], avg_n)

		# 2) 中央 3×3 网格：无点瓦片铺平整面，有点瓦片雕刻真实物理半球内凹碗坑
		var r_pip: float = edge * (0.098 if is_ace else 0.080)
		const BOWL_SEGS: int = 16
		const BOWL_RINGS: Array[Vector2] = [
			Vector2(1.00, 0.00),
			Vector2(0.91, -0.34),
			Vector2(0.72, -1.18),
			Vector2(0.42, -1.86),
		]
		var bowl_depth: float = -2.10
		for ty: int in [-1, 0, 1]:
			for tx: int in [-1, 0, 1]:
				var cu: float = float(tx) * tile_w
				var cv: float = float(ty) * tile_w
				if not pip_lookup.has(Vector2i(tx, ty)):
					var p0: Vector3 = n * half + u_ax * (cu - tile_h) + v_ax * (cv - tile_h)
					var p1: Vector3 = n * half + u_ax * (cu + tile_h) + v_ax * (cv - tile_h)
					var p2: Vector3 = n * half + u_ax * (cu + tile_h) + v_ax * (cv + tile_h)
					var p3: Vector3 = n * half + u_ax * (cu - tile_h) + v_ax * (cv + tile_h)
					_add_tri_n(tool, p0, p1, p2, n, n, n, Vector2(0.5 + (cu - tile_h) / edge, 0.5 - (cv - tile_h) / edge), Vector2(0.5 + (cu + tile_h) / edge, 0.5 - (cv - tile_h) / edge), Vector2(0.5 + (cu + tile_h) / edge, 0.5 - (cv + tile_h) / edge), n)
					_add_tri_n(tool, p0, p2, p3, n, n, n, Vector2(0.5 + (cu - tile_h) / edge, 0.5 - (cv - tile_h) / edge), Vector2(0.5 + (cu + tile_h) / edge, 0.5 - (cv + tile_h) / edge), Vector2(0.5 + (cu - tile_h) / edge, 0.5 - (cv + tile_h) / edge), n)
					continue

				# 将正方形瓦片外框平滑过渡至 16 段圆形凹口，再逐层向内凹陷成半球碗坑
				var sq_ring: Array[Vector3] = []
				var rim_ring: Array[Vector3] = []
				for k: int in range(BOWL_SEGS):
					var ang: float = TAU * float(k) / float(BOWL_SEGS)
					var ca: float = cos(ang)
					var sa: float = sin(ang)
					var sq_scale: float = tile_h / maxf(absf(ca), absf(sa))
					var su: float = cu + ca * sq_scale
					var sv: float = cv + sa * sq_scale
					sq_ring.append(n * half + u_ax * su + v_ax * sv)
					rim_ring.append(n * half + u_ax * (cu + ca * r_pip) + v_ax * (cv + sa * r_pip))

				for k: int in range(BOWL_SEGS):
					var kn: int = (k + 1) % BOWL_SEGS
					var uvk0: Vector2 = Vector2(float(k) / float(BOWL_SEGS), 0.0)
					var uvk1: Vector2 = Vector2(float(k + 1) / float(BOWL_SEGS), 0.0)
					_add_tri_n(tool, sq_ring[k], sq_ring[kn], rim_ring[kn], n, n, n, uvk0, uvk1, uvk1, n)
					_add_tri_n(tool, sq_ring[k], rim_ring[kn], rim_ring[k], n, n, n, uvk0, uvk1, uvk0, n)

				# 凹坑内壁环带（从 r=1.0 逐级下沉至坑底）
				var inner_rings: Array[Array] = []
				var inner_norms: Array[Array] = []
				for rf: Vector2 in BOWL_RINGS:
					var rr: float = r_pip * rf.x
					var dd: float = half + rf.y
					var r_pts: Array[Vector3] = []
					var r_ns: Array[Vector3] = []
					for k: int in range(BOWL_SEGS):
						var ang: float = TAU * float(k) / float(BOWL_SEGS)
						var ca: float = cos(ang)
						var sa: float = sin(ang)
						r_pts.append(n * dd + u_ax * (cu + ca * rr) + v_ax * (cv + sa * rr))
						# 内凹碗面法线指向碗心上方，营造柔和金属凹槽高光
						var radial_in: Vector3 = -(u_ax * ca + v_ax * sa)
						var bn: Vector3 = (n * 0.72 + radial_in * (rf.x * 0.75)).normalized()
						r_ns.append(bn)
					inner_rings.append(r_pts)
					inner_norms.append(r_ns)

				for ri: int in range(inner_rings.size() - 1):
					var a_pts: Array = inner_rings[ri] as Array
					var b_pts: Array = inner_rings[ri + 1] as Array
					var a_ns: Array = inner_norms[ri] as Array
					var b_ns: Array = inner_norms[ri + 1] as Array
					for k: int in range(BOWL_SEGS):
						var kn: int = (k + 1) % BOWL_SEGS
						var p00: Vector3 = a_pts[k] as Vector3
						var p01: Vector3 = a_pts[kn] as Vector3
						var p11: Vector3 = b_pts[kn] as Vector3
						var p10: Vector3 = b_pts[k] as Vector3
						var n00: Vector3 = a_ns[k] as Vector3
						var n01: Vector3 = a_ns[kn] as Vector3
						var n11: Vector3 = b_ns[kn] as Vector3
						var n10: Vector3 = b_ns[k] as Vector3
						var avg_bn: Vector3 = (n00 + n01 + n11 + n10).normalized()
						_add_tri_n(tool, p00, p01, p11, n00, n01, n11, Vector2(0.5, 0.5), Vector2(0.5, 0.5), Vector2(0.5, 0.5), avg_bn)
						_add_tri_n(tool, p00, p11, p10, n00, n11, n10, Vector2(0.5, 0.5), Vector2(0.5, 0.5), Vector2(0.5, 0.5), avg_bn)

				# 凹坑底部中心收口
				var last_pts: Array = inner_rings[inner_rings.size() - 1] as Array
				var last_ns: Array = inner_norms[inner_norms.size() - 1] as Array
				var bottom_c: Vector3 = n * (half + bowl_depth) + u_ax * cu + v_ax * cv
				for k: int in range(BOWL_SEGS):
					var kn: int = (k + 1) % BOWL_SEGS
					_add_tri_n(tool, last_pts[k] as Vector3, last_pts[kn] as Vector3, bottom_c, last_ns[k] as Vector3, last_ns[kn] as Vector3, n, Vector2(0.5, 0.5), Vector2(0.5, 0.5), Vector2(0.5, 0.5), n)

	tool.generate_tangents()
	var built: ArrayMesh = tool.commit()
	_u_mesh_cache[cache_key] = built
	return built

#endregion


func build_tape_dispenser(parent: Node3D, display: bool = true) -> Node3D:
	var root: Node3D = _mount(parent, "NearMissTapeDispenser", 1.0 if display else 0.56)
	var body: Node3D = _pivot(root, "DispenserBody", Vector3.ZERO)
	if display:
		body.rotation.y = -0.22

	var cast_iron: StandardMaterial3D = _finish("293244", 0.50, 0.52, &"powder")
	var cast_recess: StandardMaterial3D = _finish("1b212e", 0.58, 0.44, &"powder")
	var rubber: StandardMaterial3D = _finish("13161e", 0.92, 0.0, &"polymer")
	var rubber_rib: StandardMaterial3D = _finish("1a1d26", 0.86, 0.02, &"rubber_rib")
	var kraft_core: StandardMaterial3D = _finish("9b6c3e", 0.80, 0.04, &"polymer")
	var kraft_print: StandardMaterial3D = _finish("4a2c15", 0.82, 0.02)
	var stainless: StandardMaterial3D = _finish("e8f4ff", 0.14, 0.88, &"chrome")

	# 三层嵌套半透明琥珀胶带材质（由内至外逐层减透，侧面呈现缠绕琥珀透光感与边缘高光）
	var tape_deep: StandardMaterial3D = _finish("cf7a08", 0.24, 0.04)
	tape_deep.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tape_deep.albedo_color = Color(0.84, 0.49, 0.05, 0.88)
	tape_deep.emission_enabled = true
	tape_deep.emission = Color("b86804")
	tape_deep.emission_energy_multiplier = 0.12

	var tape_mid: StandardMaterial3D = _finish("f2a516", 0.16, 0.05)
	tape_mid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tape_mid.albedo_color = Color(0.96, 0.65, 0.10, 0.54)
	tape_mid.metallic_specular = 0.88
	tape_mid.emission_enabled = true
	tape_mid.emission = Color("e09008")
	tape_mid.emission_energy_multiplier = 0.16

	var tape_outer: StandardMaterial3D = _finish("ffc82b", 0.14, 0.06)
	tape_outer.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tape_outer.albedo_color = Color(0.96, 0.74, 0.16, 0.38)
	tape_outer.metallic_specular = 0.85
	tape_outer.emission_enabled = true
	tape_outer.emission = Color("e8a614")
	tape_outer.emission_energy_multiplier = 0.12

	var tape_strip_mat: StandardMaterial3D = _finish("ffc324", 0.16, 0.05)
	tape_strip_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tape_strip_mat.albedo_color = Color(0.96, 0.73, 0.15, 0.56)
	tape_strip_mat.metallic_specular = 0.82
	tape_strip_mat.emission_enabled = true
	tape_strip_mat.emission = Color("e09608")
	tape_strip_mat.emission_energy_multiplier = 0.10

	var tape_seam_ring: StandardMaterial3D = _finish("ffdf7a", 0.18, 0.18)
	tape_seam_ring.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tape_seam_ring.albedo_color = Color(0.96, 0.82, 0.38, 0.42)

	var sticker_mat: StandardMaterial3D = StandardMaterial3D.new()
	sticker_mat.albedo_texture = _counterfeit_patch_texture()
	sticker_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sticker_mat.roughness = 0.58
	sticker_mat.metallic = 0.04
	sticker_mat.metallic_specular = 0.24
	sticker_mat.emission_enabled = true
	sticker_mat.emission_texture = sticker_mat.albedo_texture
	sticker_mat.emission = Color("f2d494")
	sticker_mat.emission_energy_multiplier = 0.06

	# 1) 阶梯倒角配重底座 + 防滑胶垫 + 侧面微型黄铜铭牌（底面严丝合缝贴合 y = 0）
	_box(body, Vector3(0, 2.0, 0), Vector3(182, 4.0, 72), rubber, 1.8)
	_box(body, Vector3(0, 10.5, 0), Vector3(190, 14.0, 76), cast_iron, 4.2)
	_box(body, Vector3(-2, 16.5, 0), Vector3(183, 2.6, 71), _brass, 1.0)
	_box(body, Vector3(-2, 18.8, 0), Vector3(174, 4.6, 65), cast_iron, 1.8)

	var nameplate: Node3D = _pivot(body, "PatchTapePlate", Vector3(16, 10.5, 38.2))
	_box(nameplate, Vector3.ZERO, Vector3(62, 10.8, 2.0), _brass, 0.8)
	_box(nameplate, Vector3(0, 0, 0.7), Vector3(57, 7.6, 1.2), _ink, 0.4)
	for sx: float in [-26.0, 26.0]:
		var pin: MeshInstance3D = _part(nameplate, Vector3(sx, 0, 1.1), _geo.dome(1.2, 0.8, 10, 3), _gold)
		pin.rotation.x = PI * 0.5
	_mark_fitted(nameplate, Vector3(0, 0.15, 1.6), "PATCH TAPE", 5.8, 42.0, "ffe398")

	# 2) 流线铸铁一体外壳（左右流线侧板 + 后部圆弧背脊 + 前鼻梁桥 + 装饰筋槽 + 4 枚沉头黄铜六角螺栓）
	var side_poly: PackedVector2Array = PackedVector2Array([
		Vector2(-84, 17), Vector2(84, 17), Vector2(86, 26), Vector2(83, 44),
		Vector2(78, 56), Vector2(68, 60), Vector2(52, 59), Vector2(34, 63),
		Vector2(18, 52), Vector2(4, 48), Vector2(-6, 54), Vector2(-14, 72),
		Vector2(-20, 92), Vector2(-28, 103), Vector2(-40, 107), Vector2(-55, 105),
		Vector2(-69, 96), Vector2(-80, 82), Vector2(-86, 63), Vector2(-87, 42),
		Vector2(-86, 25)
	])
	var side_mesh: ArrayMesh = _beveled_extrude_mesh(side_poly, 9.0, 1.7, [&"tape_side_v1"])

	var groove_poly: PackedVector2Array = PackedVector2Array([
		Vector2(-74, 24), Vector2(68, 24), Vector2(70, 34), Vector2(64, 48),
		Vector2(44, 49), Vector2(22, 42), Vector2(-2, 41), Vector2(-16, 52),
		Vector2(-24, 78), Vector2(-36, 94), Vector2(-54, 93), Vector2(-69, 80),
		Vector2(-77, 56), Vector2(-77, 34)
	])
	var groove_mesh: ArrayMesh = _beveled_extrude_mesh(groove_poly, 1.8, 0.5, [&"tape_groove_v1"])

	var bolt_positions: Array[Vector2] = [
		Vector2(-68, 31), Vector2(-14, 29), Vector2(28, 31), Vector2(67, 37)
	]
	for side: int in [-1, 1]:
		var sz: float = float(side) * 27.0
		_part(body, Vector3(0, 0, sz), side_mesh, cast_iron)
		# 凹嵌复古饰板与两条平行黄铜装饰筋条
		_part(body, Vector3(0, 0, sz + float(side) * 4.1), groove_mesh, cast_recess)
		_box(body, Vector3(-16, 40, sz + float(side) * 4.9), Vector3(106, 2.2, 1.6), _brass, 0.5)
		_box(body, Vector3(4, 34, sz + float(side) * 4.9), Vector3(88, 1.8, 1.4), _steel, 0.4)
		# 4 枚沉头黄铜六角螺栓（暗钢沉孔垫圈 + 黄铜法兰 + 六角螺头）
		for bp: Vector2 in bolt_positions:
			var washer: MeshInstance3D = _part(body, Vector3(bp.x, bp.y, sz + float(side) * 4.7), _geo.cylinder(4.2, 1.2), _ink)
			washer.rotation.x = PI * 0.5
			var flange: MeshInstance3D = _part(body, Vector3(bp.x, bp.y, sz + float(side) * 5.2), _geo.cylinder(3.6, 1.0), _brass)
			flange.rotation.x = PI * 0.5
			var hex: MeshInstance3D = _part(body, Vector3(bp.x, bp.y, sz + float(side) * 6.0), _geo.hex_prism(2.8, 2.2), _gold)
			hex.rotation.x = PI * 0.5

	# 后部一体圆弧铸铁背脊 + 前部斜坡结构桥接
	var spine_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-32, 102.5), Vector2(-43, 105.0), Vector2(-56, 102.5), Vector2(-68, 94.0),
		Vector2(-78, 81.0), Vector2(-84, 63.0), Vector2(-85, 43.0), Vector2(-83, 21.0)
	])
	_part(body, Vector3.ZERO, _swept_xy_strip_mesh(spine_pts, 47.0, 4.8, [&"tape_spine_v1"]), cast_iron)
	var deck_pts: PackedVector2Array = PackedVector2Array([
		Vector2(10, 21.0), Vector2(36, 36.0), Vector2(64, 49.0), Vector2(78, 53.0), Vector2(82, 21.0)
	])
	_part(body, Vector3.ZERO, _swept_xy_strip_mesh(deck_pts, 46.0, 4.6, [&"tape_deck_v1"]), cast_recess)

	# 3) 空心硬纸管芯 + 多层嵌套半透明琥珀胶带卷 + 中心黄铜棘轮卷轴与滚花镀铬旋钮盖
	var roll_center: Vector3 = Vector3(-36, 70, 0)
	var core_prof: PackedVector2Array = PackedVector2Array([
		Vector2(16.0, -19.2), Vector2(21.8, -19.2), Vector2(21.8, 19.2),
		Vector2(16.0, 19.2), Vector2(16.0, -19.2)
	])
	var core_mesh: MeshInstance3D = _turn(body, roll_center, core_prof, kraft_core)
	core_mesh.rotation.x = PI * 0.5
	# 硬纸管芯内壁微印刷螺旋暗环
	for oz: float in [-11.0, 0.0, 11.0]:
		var print_band: MeshInstance3D = _turn(body, roll_center + Vector3(0, 0, oz), PackedVector2Array([
			Vector2(15.7, -1.6), Vector2(16.1, -1.6), Vector2(16.1, 1.6),
			Vector2(15.7, 1.6), Vector2(15.7, -1.6)
		]), kraft_print)
		print_band.rotation.x = PI * 0.5

	# 三层嵌套空心琥珀胶带环
	var layer_specs: Array[Array] = [
		[21.8, 29.8, 18.8, tape_deep],
		[29.6, 38.2, 18.95, tape_mid],
		[38.0, 45.5, 19.1, tape_outer],
	]
	for spec: Array in layer_specs:
		var r_in: float = float(spec[0])
		var r_out: float = float(spec[1])
		var hw: float = float(spec[2])
		var ring_prof: PackedVector2Array = PackedVector2Array([
			Vector2(r_in, -hw), Vector2(r_out - 0.5, -hw), Vector2(r_out, -hw + 0.5),
			Vector2(r_out, hw - 0.5), Vector2(r_out - 0.5, hw), Vector2(r_in, hw),
			Vector2(r_in, -hw)
		])
		var layer_mesh: MeshInstance3D = _turn(body, roll_center, ring_prof, spec[3] as StandardMaterial3D)
		layer_mesh.rotation.x = PI * 0.5

	# 侧面细微缠绕圈层反光环
	for side: int in [-1, 1]:
		for rr: float in [25.8, 30.2, 34.8, 39.2, 43.4]:
			var seam: MeshInstance3D = _turn(body, roll_center + Vector3(0, 0, float(side) * 19.2), PackedVector2Array([
				Vector2(rr - 0.35, -0.2), Vector2(rr + 0.35, -0.2), Vector2(rr + 0.35, 0.2),
				Vector2(rr - 0.35, 0.2), Vector2(rr - 0.35, -0.2)
			]), tape_seam_ring)
			seam.rotation.x = PI * 0.5

	# 中心黄铜棘轮卷轴芯（轴身 + 6 齿棘轮锁止键）+ 两侧滚花镀铬旋钮盖
	var spindle: MeshInstance3D = _part(body, roll_center, _geo.cylinder(11.0, 66.0), _brass)
	spindle.rotation.x = PI * 0.5
	for k: int in range(6):
		var a: float = TAU * float(k) / 6.0
		var tooth_bar: MeshInstance3D = _box(
			body,
			roll_center + Vector3(cos(a) * 12.8, sin(a) * 12.8, 0.0),
			Vector3(4.6, 3.2, 34.0),
			_gold,
			0.6
		)
		tooth_bar.rotation.z = a
	for side: int in [-1, 1]:
		var knob_pivot: Node3D = _pivot(body, "KnurledKnob%d" % side, roll_center + Vector3(0, 0, float(side) * 32.0))
		var knob_cap: MeshInstance3D = _turn(knob_pivot, Vector3.ZERO, PackedVector2Array([
			Vector2(0, 0), Vector2(13.5, 0), Vector2(14.2, 1.2), Vector2(14.2, 4.4),
			Vector2(12.2, 5.8), Vector2(6.5, 6.2), Vector2(0, 6.2)
		]), _chrome)
		knob_cap.rotation.x = float(side) * PI * 0.5
		for kn: int in range(12):
			var ka: float = TAU * float(kn) / 12.0
			var ridge: MeshInstance3D = _box(
				knob_pivot,
				Vector3(cos(ka) * 14.3, sin(ka) * 14.3, float(side) * 2.8),
				Vector3(1.1, 1.1, 3.6),
				_steel,
				0.2
			)
			ridge.rotation.z = ka
		var stud: MeshInstance3D = _part(knob_pivot, Vector3(0, 0, float(side) * 6.0), _geo.dome(4.4, 2.0, 14, 4), _gold)
		stud.rotation.x = float(side) * PI * 0.5

	# 4) 带凹槽镀铬压带导辊 + 黑色橡胶防滑压轮 + 一体化冲压不锈钢锯齿切刀
	var roller_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0, -23.0), Vector2(6.2, -23.0), Vector2(7.6, -21.5),
		Vector2(7.6, -15.5), Vector2(6.4, -14.5), Vector2(6.4, -12.5), Vector2(7.6, -11.5),
		Vector2(7.6, -5.5), Vector2(6.4, -4.5), Vector2(6.4, -2.5), Vector2(7.6, -1.5),
		Vector2(7.6, 4.5), Vector2(6.4, 5.5), Vector2(6.4, 7.5), Vector2(7.6, 8.5),
		Vector2(7.6, 14.5), Vector2(6.4, 15.5), Vector2(6.4, 17.5), Vector2(7.6, 18.5),
		Vector2(7.6, 21.5), Vector2(6.2, 23.0), Vector2(0, 23.0)
	])
	var guide_roller: MeshInstance3D = _turn(body, Vector3(31, 61, 0), roller_prof, _chrome)
	guide_roller.rotation.x = PI * 0.5
	for side: int in [-1, 1]:
		var bush: MeshInstance3D = _part(body, Vector3(31, 61, float(side) * 24.5), _geo.cylinder(4.8, 3.5), _brass)
		bush.rotation.x = PI * 0.5

	# 黑色橡胶防滑压轮
	var pinch_roller: MeshInstance3D = _part(body, Vector3(41, 50.5, 0), _geo.cylinder(5.6, 44.0), rubber_rib)
	pinch_roller.rotation.x = PI * 0.5
	var pinch_axle: MeshInstance3D = _part(body, Vector3(41, 50.5, 0), _geo.cylinder(2.5, 52.0), _steel)
	pinch_axle.rotation.x = PI * 0.5

	# 切刀桥 + 2 颗固定黄铜铆钉 + 13 齿连续 V 形不锈钢锯齿刀片
	var cutter_bridge: Node3D = _pivot(body, "CutterBridge", Vector3(72.5, 56.0, 0))
	cutter_bridge.rotation.z = -0.14
	_box(cutter_bridge, Vector3(-2.5, -1.5, 0), Vector3(13.0, 5.2, 46.0), _steel, 1.4)
	_part(cutter_bridge, Vector3(4.5, 1.6, 0), _serrated_blade_mesh(40.0, 13, 8.5, 4.4, 1.5), stainless)
	for rz: float in [-12.5, 12.5]:
		_part(cutter_bridge, Vector3(-1.2, 2.3, rz), _geo.dome(2.4, 1.4, 12, 4), _brass)

	# 5) 自然 S 形悬垂透明琥珀胶带膜 + 高分辨率伪造大奖星标贴纸（★ WIN $40 ★）
	var tape_path: PackedVector2Array = PackedVector2Array([
		Vector2(-24.0, 114.4), Vector2(-12.0, 110.2), Vector2(2.0, 99.0),
		Vector2(16.0, 84.5), Vector2(28.0, 71.2), Vector2(36.0, 67.6),
		Vector2(48.0, 64.6), Vector2(62.0, 61.8), Vector2(74.0, 59.8),
		Vector2(82.0, 58.0), Vector2(89.0, 54.8), Vector2(95.5, 50.2),
		Vector2(101.5, 45.2), Vector2(106.5, 41.4), Vector2(111.0, 39.2)
	])
	_part(body, Vector3.ZERO, _swept_xy_strip_mesh(tape_path, 36.2, 0.75, [&"tape_ribbon_v1"]), tape_strip_mat)

	# 伪造大奖贴纸按悬垂段精确外法线外偏 1.00mm（底面距透明胶带顶面恒定留出 0.35mm 间隙，杜绝穿插与 Z-fighting）
	var patch_path: PackedVector2Array = PackedVector2Array()
	var patch_start_idx: int = 9
	var patch_end_idx: int = tape_path.size() - 1
	for idx: int in range(patch_start_idx, patch_end_idx + 1):
		var p_prev: Vector2 = tape_path[maxi(0, idx - 1)]
		var p_next: Vector2 = tape_path[mini(tape_path.size() - 1, idx + 1)]
		var tang: Vector2 = (p_next - p_prev).normalized()
		var out_n: Vector2 = Vector2(-tang.y, tang.x)
		patch_path.append(tape_path[idx] + out_n * 1.00)
	var patch_mesh: ArrayMesh = _swept_xy_strip_mesh(patch_path, 31.6, 0.55, [&"tape_patch_sticker_v2"])
	var patch_node: MeshInstance3D = _part(body, Vector3.ZERO, patch_mesh, sticker_mat)
	patch_node.name = "CounterfeitPatch"
	return root


## 全倒角工业马蹄铁 U 形主体（12 顶点圆角倒角截面沿 U 形中心线平滑扫掠 + 严格外法线封口）。
func _horseshoe_u_mesh(
	inner_r: float,
	outer_r: float,
	leg_h: float,
	depth: float,
	segs: int = 26,
	chamfer: float = 3.4
) -> ArrayMesh:
	var cache_key: Array = [&"horseshoe_bevel_v2", inner_r, outer_r, leg_h, depth, segs, chamfer]
	if _u_mesh_cache.has(cache_key):
		return _u_mesh_cache[cache_key] as ArrayMesh
	var half_d: float = depth * 0.5
	var center_y: float = outer_r
	var r_mid: float = (inner_r + outer_r) * 0.5
	var half_w: float = (outer_r - inner_r) * 0.5
	var c: float = minf(chamfer, minf(half_w, half_d) * 0.42)
	var c_mid: float = c * 0.36

	# 12 点双倒角截面（局部坐标 u 沿外径方向，v 沿 +Z 方向，逆时针排布）
	var sec_uv: Array[Vector2] = [
		Vector2(half_w - c, half_d),
		Vector2(half_w - c_mid, half_d - c_mid),
		Vector2(half_w, half_d - c),
		Vector2(half_w, -half_d + c),
		Vector2(half_w - c_mid, -half_d + c_mid),
		Vector2(half_w - c, -half_d),
		Vector2(-half_w + c, -half_d),
		Vector2(-half_w + c_mid, -half_d + c_mid),
		Vector2(-half_w, -half_d + c),
		Vector2(-half_w, half_d - c),
		Vector2(-half_w + c_mid, half_d - c_mid),
		Vector2(-half_w + c, half_d),
	]
	var sec_n: Array[Vector2] = [
		Vector2(0.0, 1.0),
		Vector2(0.707, 0.707),
		Vector2(1.0, 0.0),
		Vector2(1.0, 0.0),
		Vector2(0.707, -0.707),
		Vector2(0.0, -1.0),
		Vector2(0.0, -1.0),
		Vector2(-0.707, -0.707),
		Vector2(-1.0, 0.0),
		Vector2(-1.0, 0.0),
		Vector2(-0.707, 0.707),
		Vector2(0.0, 1.0),
	]
	var sc: int = sec_uv.size()

	# U 形中心线采样点与对应径向单位外法线
	var pts: Array[Vector2] = []
	var rads: Array[Vector2] = []
	for step: int in range(5):
		var t: float = float(step) / 4.0
		pts.append(Vector2(-r_mid, center_y + leg_h * (1.0 - t)))
		rads.append(Vector2(-1.0, 0.0))
	for i: int in range(1, segs):
		var a: float = PI + PI * float(i) / float(segs)
		var dir: Vector2 = Vector2(cos(a), sin(a))
		pts.append(Vector2(0.0, center_y) + dir * r_mid)
		rads.append(dir)
	for step: int in range(5):
		var t: float = float(step) / 4.0
		pts.append(Vector2(r_mid, center_y + leg_h * t))
		rads.append(Vector2(1.0, 0.0))

	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pcount: int = pts.size()
	for i: int in range(pcount - 1):
		var p0: Vector2 = pts[i]
		var p1: Vector2 = pts[i + 1]
		var r0: Vector2 = rads[i]
		var r1: Vector2 = rads[i + 1]
		var v0_uv: float = float(i) / float(pcount - 1)
		var v1_uv: float = float(i + 1) / float(pcount - 1)
		for k: int in range(sc):
			var kn: int = (k + 1) % sc
			var s0: Vector2 = sec_uv[k]
			var s1: Vector2 = sec_uv[kn]
			var a: Vector3 = Vector3(p0.x + r0.x * s0.x, p0.y + r0.y * s0.x, s0.y)
			var b: Vector3 = Vector3(p1.x + r1.x * s0.x, p1.y + r1.y * s0.x, s0.y)
			var cv: Vector3 = Vector3(p1.x + r1.x * s1.x, p1.y + r1.y * s1.x, s1.y)
			var d: Vector3 = Vector3(p0.x + r0.x * s1.x, p0.y + r0.y * s1.x, s1.y)
			var sn0: Vector2 = sec_n[k]
			var sn1: Vector2 = sec_n[kn]
			var na: Vector3 = Vector3(r0.x * sn0.x, r0.y * sn0.x, sn0.y).normalized()
			var nb: Vector3 = Vector3(r1.x * sn0.x, r1.y * sn0.x, sn0.y).normalized()
			var nc: Vector3 = Vector3(r1.x * sn1.x, r1.y * sn1.x, sn1.y).normalized()
			var nd: Vector3 = Vector3(r0.x * sn1.x, r0.y * sn1.x, sn1.y).normalized()
			var out_n: Vector3 = (na + nb + nc + nd).normalized()
			var u0_uv: float = float(k) / float(sc)
			var u1_uv: float = float(k + 1) / float(sc)
			_add_tri_n(tool, a, b, cv, na, nb, nc, Vector2(u0_uv, v0_uv), Vector2(u0_uv, v1_uv), Vector2(u1_uv, v1_uv), out_n)
			_add_tri_n(tool, a, cv, d, na, nc, nd, Vector2(u0_uv, v0_uv), Vector2(u1_uv, v1_uv), Vector2(u1_uv, v0_uv), out_n)

	# 左右磁极顶端封口（法线朝 +Y）
	for end_idx: int in [0, pcount - 1]:
		var ep: Vector2 = pts[end_idx]
		var er: Vector2 = rads[end_idx]
		var center_v: Vector3 = Vector3(ep.x, ep.y, 0.0)
		for k: int in range(sc):
			var kn: int = (k + 1) % sc
			var s0: Vector2 = sec_uv[k]
			var s1: Vector2 = sec_uv[kn]
			var v0: Vector3 = Vector3(ep.x + er.x * s0.x, ep.y + er.y * s0.x, s0.y)
			var v1: Vector3 = Vector3(ep.x + er.x * s1.x, ep.y + er.y * s1.x, s1.y)
			_add_tri_n(
				tool, center_v, v0, v1,
				Vector3.UP, Vector3.UP, Vector3.UP,
				Vector2(0.5, 0.5), Vector2(0.5 + s0.x / (half_w * 2.0), 0.5 + s0.y / (half_d * 2.0)),
				Vector2(0.5 + s1.x / (half_w * 2.0), 0.5 + s1.y / (half_d * 2.0)),
				Vector3.UP
			)

	tool.generate_tangents()
	var built: ArrayMesh = tool.commit()
	_u_mesh_cache[cache_key] = built
	return built


## 单匝密绕圆截面漆包铜线圈（沿圆角矩形路径闭环扫掠，紧贴马蹄铁双臂）。
func _coil_turn_mesh(width_x: float, depth_z: float, corner_r: float, wire_r: float) -> ArrayMesh:
	var cache_key: Array = [&"coil_turn_v1", width_x, depth_z, corner_r, wire_r]
	if _u_mesh_cache.has(cache_key):
		return _u_mesh_cache[cache_key] as ArrayMesh
	var r: float = clampf(corner_r, 1.0, minf(width_x, depth_z) * 0.45)
	var ix: float = maxf(0.0, width_x * 0.5 - r)
	var iz: float = maxf(0.0, depth_z * 0.5 - r)
	var centers: Array[Vector2] = [
		Vector2(ix, iz), Vector2(-ix, iz), Vector2(-ix, -iz), Vector2(ix, -iz)
	]
	var start_a: Array[float] = [0.0, PI * 0.5, PI, PI * 1.5]
	var loop_pts: Array[Vector2] = []
	var loop_out: Array[Vector2] = []
	const C_SEGS: int = 5
	for c: int in range(4):
		for s: int in range(C_SEGS):
			var a: float = start_a[c] + (PI * 0.5) * float(s) / float(C_SEGS)
			var n2: Vector2 = Vector2(cos(a), sin(a))
			loop_pts.append(centers[c] + n2 * r)
			loop_out.append(n2)

	var lcount: int = loop_pts.size()
	const W_SEGS: int = 10
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(lcount):
		var inxt: int = (i + 1) % lcount
		var p0: Vector2 = loop_pts[i]
		var p1: Vector2 = loop_pts[inxt]
		var o0: Vector2 = loop_out[i]
		var o1: Vector2 = loop_out[inxt]
		var u0: float = float(i) / float(lcount)
		var u1: float = float(i + 1) / float(lcount)
		for k: int in range(W_SEGS):
			var a0: float = TAU * float(k) / float(W_SEGS)
			var a1: float = TAU * float(k + 1) / float(W_SEGS)
			var ca0: float = cos(a0)
			var sa0: float = sin(a0)
			var ca1: float = cos(a1)
			var sa1: float = sin(a1)
			var n00: Vector3 = Vector3(o0.x * ca0, sa0, o0.y * ca0).normalized()
			var n10: Vector3 = Vector3(o1.x * ca0, sa0, o1.y * ca0).normalized()
			var n11: Vector3 = Vector3(o1.x * ca1, sa1, o1.y * ca1).normalized()
			var n01: Vector3 = Vector3(o0.x * ca1, sa1, o0.y * ca1).normalized()
			var v00: Vector3 = Vector3(p0.x, 0.0, p0.y) + n00 * wire_r
			var v10: Vector3 = Vector3(p1.x, 0.0, p1.y) + n10 * wire_r
			var v11: Vector3 = Vector3(p1.x, 0.0, p1.y) + n11 * wire_r
			var v01: Vector3 = Vector3(p0.x, 0.0, p0.y) + n01 * wire_r
			var out_n: Vector3 = (n00 + n10 + n11 + n01).normalized()
			var w0: float = float(k) / float(W_SEGS)
			var w1: float = float(k + 1) / float(W_SEGS)
			_add_tri_n(tool, v00, v10, v11, n00, n10, n11, Vector2(u0, w0), Vector2(u1, w0), Vector2(u1, w1), out_n)
			_add_tri_n(tool, v00, v11, v01, n00, n11, n01, Vector2(u0, w0), Vector2(u1, w1), Vector2(u0, w1), out_n)
	tool.generate_tangents()
	var built: ArrayMesh = tool.commit()
	_u_mesh_cache[cache_key] = built
	return built


## 平面圆盘网格（+Y 朝上，UV 严格映射圆内至 [0,1]×[0,1]，用于天鹅绒骰盘内衬与筹码雕纹面）。
func _flat_disc_mesh(radius: float, segs: int = 48) -> ArrayMesh:
	var cache_key: Array = [&"flat_disc_v1", radius, segs]
	if _u_mesh_cache.has(cache_key):
		return _u_mesh_cache[cache_key] as ArrayMesh
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c_pos: Vector3 = Vector3.ZERO
	var c_uv: Vector2 = Vector2(0.5, 0.5)
	for i: int in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var p0: Vector3 = Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
		var p1: Vector3 = Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
		var uv0: Vector2 = Vector2(0.5 + cos(a0) * 0.5, 0.5 + sin(a0) * 0.5)
		var uv1: Vector2 = Vector2(0.5 + cos(a1) * 0.5, 0.5 + sin(a1) * 0.5)
		_add_tri_n(tool, c_pos, p0, p1, Vector3.UP, Vector3.UP, Vector3.UP, c_uv, uv0, uv1, Vector3.UP)
	tool.generate_tangents()
	var built: ArrayMesh = tool.commit()
	_u_mesh_cache[cache_key] = built
	return built


func _build_magnet_chip(parent: Node3D, pos: Vector3, rot: Vector3, chip_face_mat: StandardMaterial3D) -> Node3D:
	var coin: Node3D = _pivot(parent, "GoldChip", pos)
	coin.rotation = rot
	# 厚实镀金筹码主体（双层凹槽车削轮廓）
	_turn(coin, Vector3.ZERO, PackedVector2Array([
		Vector2(0.0, -2.1), Vector2(12.2, -2.1), Vector2(12.8, -2.6), Vector2(15.0, -2.6),
		Vector2(15.8, -1.7), Vector2(15.8, 1.7), Vector2(15.0, 2.6), Vector2(12.8, 2.6),
		Vector2(12.2, 2.1), Vector2(0.0, 2.1)
	]), _gold)
	# 外缘 16 齿滚花压痕
	for k: int in range(16):
		var a: float = TAU * float(k) / 16.0
		var rib: MeshInstance3D = _box(coin, Vector3(cos(a) * 15.85, 0.0, sin(a) * 15.85), Vector3(0.9, 3.2, 1.2), _brass, 0.2)
		rib.rotation.y = -a
	# 正反两面程序化雕纹赌场筹码贴图（精确圆形 UV 圆盘，零透明排序问题）
	var disc_mesh: ArrayMesh = _flat_disc_mesh(14.8, 36)
	_part(coin, Vector3(0, 2.22, 0), disc_mesh, chip_face_mat)
	var bot_disc: MeshInstance3D = _part(coin, Vector3(0, -2.22, 0), disc_mesh, chip_face_mat)
	bot_disc.rotation.x = PI
	return coin


func build_magnet(parent: Node3D, display: bool = true, tier: int = 1) -> Node3D:
	var root: Node3D = _mount(parent, "LuckyMagnetLv%d" % tier, 1.0 if display else 0.88)
	var red_enamel: StandardMaterial3D = _finish("c41c30", 0.32, 0.34, &"powder")
	var red_rib: StandardMaterial3D = _finish("9e1424", 0.40, 0.38, &"powder")
	var copper: StandardMaterial3D = _finish("d8742a", 0.18, 0.86, &"brushed")
	var copper_gold: StandardMaterial3D = _finish("ffbe3e", 0.16, 0.88, &"brushed")
	copper_gold.emission_enabled = true
	copper_gold.emission = Color("ffae24")
	copper_gold.emission_energy_multiplier = 0.36
	var bakelite: StandardMaterial3D = _finish("381c12", 0.46, 0.08, &"polymer")
	var dark_base: StandardMaterial3D = _finish("1b1f2c", 0.50, 0.44, &"powder")
	var rubber: StandardMaterial3D = _finish("11141c", 0.92, 0.0, &"polymer")
	var pole_steel: StandardMaterial3D = _finish("dcecff", 0.19, 0.84, &"brushed")

	var field_cyan: StandardMaterial3D = _lit("4df2ff", 0.88 if tier >= 2 else 0.58)
	field_cyan.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	field_cyan.albedo_color = Color(0.32, 0.95, 1.0, 0.64 if tier >= 2 else 0.40)
	var spark_mat: StandardMaterial3D = _lit("9ef6ff", 1.15)
	var overload_led: StandardMaterial3D = _lit("4ef2e2", 1.25)

	var chip_face_mat: StandardMaterial3D = StandardMaterial3D.new()
	chip_face_mat.albedo_texture = _casino_chip_face_texture()
	chip_face_mat.roughness = 0.24
	chip_face_mat.metallic = 0.78

	var magnet: Node3D = _pivot(root, "Horseshoe", Vector3(0, 15.5 if display else 1.6, 0))
	if display:
		# 重型工业测试台座 + 防滑垫脚 + 黄铜夹持卡爪 + 前缘嵌入式微仪表/自适应铭牌
		for sx: float in [-58.0, 58.0]:
			for sz: float in [-30.0, 30.0]:
				_part(root, Vector3(sx, 1.5, sz), _geo.cylinder(8.5, 3.0), rubber)
		_box(root, Vector3(0, 7.5, 0), Vector3(146, 11.5, 84), dark_base, 3.6)
		_box(root, Vector3(0, 14.2, 0), Vector3(132, 3.2, 72), _brass, 1.4)
		# 左右黄铜夹持卡爪紧固马蹄底部两侧
		for side: int in [-1, 1]:
			var jaw: Node3D = _pivot(root, "ClampJaw%d" % side, Vector3(float(side) * 48.5, 22.0, 0))
			_box(jaw, Vector3(0, 0, 0), Vector3(14, 15, 34), _brass, 2.2)
			_box(jaw, Vector3(-float(side) * 4.0, 5.5, 0), Vector3(8, 5, 30), _gold, 1.2)
			var clamp_bolt: MeshInstance3D = _part(jaw, Vector3(float(side) * 8.0, 1.0, 0), _geo.hex_prism(3.2, 4.0), _chrome)
			clamp_bolt.rotation.z = PI * 0.5
		# 前缘倾斜微极性仪表与 Fit-to-Box 铭牌（表框 [-50,-29]，间距 5.5mm，文本安全区 [-23.5,+48.5]，右边距 5mm）
		var plaque: Node3D = _pivot(root, "MagnetGaugePlaque", Vector3(0, 13.0, 44.0))
		plaque.rotation.x = -0.34
		_box(plaque, Vector3.ZERO, Vector3(114, 21, 4.4), _brass, 1.6)
		_box(plaque, Vector3(0, 0, 1.8), Vector3(107, 16, 1.8), _ink, 0.6)
		var gauge_mat: StandardMaterial3D = StandardMaterial3D.new()
		gauge_mat.albedo_texture = _magnet_gauge_texture()
		gauge_mat.roughness = 0.42
		gauge_mat.metallic = 0.04
		gauge_mat.metallic_specular = 0.18
		gauge_mat.emission_enabled = true
		gauge_mat.emission_texture = gauge_mat.albedo_texture
		gauge_mat.emission = Color("ffdca0")
		gauge_mat.emission_energy_multiplier = 0.07
		_box(plaque, Vector3(-39.5, 0.0, 2.75), Vector3(21.0, 13.6, 0.9), _brass, 0.3)
		_part(plaque, Vector3(-39.5, 0.0, 3.25), _geo.quad(Vector2(18.6, 11.4)), gauge_mat)
		_mark_fitted(plaque, Vector3(12.5, 0.2, 3.1), "PULL +18% / +35%", 7.6, 72.0, "ffe398")
		magnet.rotation.x = -0.12

	# 1) 全倒角工业红漆马蹄 U 形本体 + 底部铸造加强筋 + ALNICO-9 型号铭文
	var u_mesh: ArrayMesh = _horseshoe_u_mesh(25.0, 51.0, 58.0, 27.0, 26, 3.4)
	_part(magnet, Vector3.ZERO, u_mesh, red_enamel)

	# 底部半圆弧外侧铸造加强筋
	var rib_pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(15):
		var a: float = lerpf(PI * 1.14, PI * 1.86, float(i) / 14.0)
		rib_pts.append(Vector2(cos(a) * 51.4, 51.0 + sin(a) * 51.4))
	_part(magnet, Vector3.ZERO, _swept_xy_strip_mesh(rib_pts, 11.5, 2.4, [&"magnet_rib_v1"]), red_rib)

	# 底部弧面微凸型号牌（严控四角落在马蹄平面区内零悬空，文本 Fit-to-Box 留白居中）
	_box(magnet, Vector3(0, 13.8, 13.6), Vector3(38.0, 8.8, 2.0), red_rib, 0.7)
	_box(magnet, Vector3(0, 13.8, 14.3), Vector3(34.4, 6.4, 1.2), _ink, 0.4)
	_mark_fitted(magnet, Vector3(0, 13.9, 15.15), "ALNICO-9", 5.4, 29.5, "f5d284")

	# 2) 双臂密绕漆包铜线圈 + 绝缘挡板法兰 + 外侧接线柱与引出线 + 红银过渡箍环 + 倒角拉丝 N/S 磁极
	var turn_mesh: ArrayMesh = _coil_turn_mesh(30.8, 31.6, 5.4, 2.1)
	for side: int in [-1, 1]:
		var x: float = float(side) * 38.0
		# 上下绝缘电木挡板 + 黄铜压环法兰
		_box(magnet, Vector3(x, 58.5, 0), Vector3(36.5, 2.2, 37.5), _brass, 1.0)
		_box(magnet, Vector3(x, 60.8, 0), Vector3(35.0, 2.4, 36.0), bakelite, 1.0)
		_box(magnet, Vector3(x, 102.8, 0), Vector3(35.0, 2.4, 36.0), bakelite, 1.0)
		_box(magnet, Vector3(x, 105.0, 0), Vector3(36.5, 2.2, 37.5), _brass, 1.0)

		# 9 匝紧密排布的圆截面高反光漆包铜线（Lv2 分层为下段赤铜 + 中央隔环 + 上段鎏金发光线圈）
		for w: int in range(9):
			var wy: float = 64.2 + float(w) * 4.45
			var wire_mat: StandardMaterial3D = copper_gold if (tier >= 2 and w >= 5) else copper
			_part(magnet, Vector3(x, wy, 0), turn_mesh, wire_mat)
		if tier >= 2:
			_box(magnet, Vector3(x, 84.2, 0), Vector3(36.0, 2.4, 37.0), _gold, 1.0)

		# 侧面黄铜接线柱（绝缘垫 + 车削滚花接线柱 + 六角锁帽）与微细引出铜导线
		var post: Node3D = _pivot(magnet, "BindingPost%d" % side, Vector3(float(side) * 53.5, 76.0, 4.0))
		var bushing: MeshInstance3D = _part(post, Vector3.ZERO, _geo.cylinder(4.2, 2.8), bakelite)
		bushing.rotation.z = PI * 0.5
		var terminal: MeshInstance3D = _turn(post, Vector3(float(side) * 1.4, 0, 0), PackedVector2Array([
			Vector2(0, 0), Vector2(3.6, 0), Vector2(3.6, 2.2), Vector2(2.6, 2.6),
			Vector2(2.6, 5.2), Vector2(3.8, 5.6), Vector2(3.8, 7.6), Vector2(2.2, 8.4), Vector2(0, 8.4)
		]), _gold)
		terminal.rotation.z = -float(side) * PI * 0.5
		var lead_path: PackedVector3Array = PackedVector3Array([
			Vector3(float(side) * 51.0, 68.0, 8.5),
			Vector3(float(side) * 56.8, 71.0, 7.2),
			Vector3(float(side) * 57.5, 76.0, 4.0),
			Vector3(float(side) * 56.5, 86.0, 6.0),
			Vector3(float(side) * 51.0, 91.5, 8.5),
		])
		_part(magnet, Vector3.ZERO, _geo.tube(lead_path, 1.05), copper_gold if tier >= 2 else copper)

		# 红银漆面过渡黄铜/镀铬机械箍环与定位销钉
		_box(magnet, Vector3(x, 108.6, 0), Vector3(30.5, 4.4, 31.5), _brass, 1.4)
		_box(magnet, Vector3(x, 111.6, 0), Vector3(28.5, 2.4, 29.5), _chrome, 0.9)
		for fz: float in [-15.8, 15.8]:
			var pin: MeshInstance3D = _part(magnet, Vector3(x, 108.6, fz), _geo.hex_prism(2.0, 1.8), _chrome)
			pin.rotation.x = PI * 0.5

		# N / S 银色拉丝磁极头（倒角斜边 + 凹刻自适应黑字）
		_box(magnet, Vector3(x, 131.0, 0), Vector3(26.4, 37.5, 27.0), pole_steel, 3.0)
		_box(magnet, Vector3(x, 149.2, 0), Vector3(23.8, 2.8, 24.4), _chrome, 1.1)
		_box(magnet, Vector3(x, 132.0, 13.4), Vector3(15.5, 19.0, 0.8), _steel, 0.4)
		_mark_fitted(magnet, Vector3(x, 132.0, 14.1), "N" if side < 0 else "S", 15.5, 12.6, "131926")

	# 3) 磁极吸附的 2 枚精细赌场镀金筹码（按姿态精确解析切面距离，零穿模贴合极壁与极顶）+ 接触点微弱青金光点
	var chip_l_rot: Vector3 = Vector3(0.16, 0.20, 1.38)
	var bl: Basis = Basis.from_euler(chip_l_rot)
	var chip_l_dx: float = 2.6 * absf(bl.y.x) + 15.85 * sqrt(bl.x.x * bl.x.x + bl.z.x * bl.z.x)
	_build_magnet_chip(magnet, Vector3(-51.2 - chip_l_dx + 0.15, 136.5, 2.2), chip_l_rot, chip_face_mat)

	var chip_r_rot: Vector3 = Vector3(1.40, -0.28, 0.18)
	var br: Basis = Basis.from_euler(chip_r_rot)
	var chip_r_dy: float = 2.6 * absf(br.y.y) + 15.85 * sqrt(br.x.y * br.x.y + br.z.y * br.z.y)
	_build_magnet_chip(magnet, Vector3(36.8, 150.6 + chip_r_dy - 0.15, 1.4), chip_r_rot, chip_face_mat)

	_part(magnet, Vector3(-51.3, 136.5, 2.2), _geo.dome(2.2, 1.6, 12, 4), spark_mat).rotation.z = PI * 0.5
	_part(magnet, Vector3(36.8, 150.6, 1.4), _geo.dome(2.4, 1.6, 12, 4), spark_mat)

	# 4) 极间克制青色弧形磁力线（细弧管）与 Lv2 顶部微型过载指示微灯珠
	var arc_upper: PackedVector3Array = PackedVector3Array()
	var arc_front: PackedVector3Array = PackedVector3Array()
	var arc_back: PackedVector3Array = PackedVector3Array()
	for i: int in range(19):
		var t: float = float(i) / 18.0
		var u: float = t * 2.0 - 1.0
		var arch: float = 1.0 - u * u
		var ax: float = lerpf(-34.0, 34.0, t)
		arc_upper.append(Vector3(ax, 149.8 + arch * (19.0 if tier >= 2 else 13.0), sin(t * PI) * 2.5))
		arc_front.append(Vector3(ax, 146.0 + arch * 11.5, arch * 14.5))
		arc_back.append(Vector3(ax, 146.0 + arch * 11.5, -arch * 14.5))
	_part(magnet, Vector3.ZERO, _geo.tube(arc_upper, 1.05 if tier >= 2 else 0.78), field_cyan)
	if tier >= 2:
		_part(magnet, Vector3.ZERO, _geo.tube(arc_front, 0.82), field_cyan)
		_part(magnet, Vector3.ZERO, _geo.tube(arc_back, 0.78), field_cyan)
		# 内拱底端微型过载指示微灯珠（黄铜微灯座 + 青金发光微灯罩）
		var led_mount: Node3D = _pivot(magnet, "OverloadBeacon", Vector3(0, 25.5, 0))
		_part(led_mount, Vector3(0, 2.0, 0), _geo.cylinder(5.6, 4.0), _brass)
		_band(led_mount, 3.8, 5.8, 1.4, _gold)
		_part(led_mount, Vector3(0, 4.4, 0), _geo.dome(3.8, 3.4, 14, 5), overload_led)
	return root


func build_policy(parent: Node3D) -> Node3D:
	var root: Node3D = _mount(parent, "ColdStreakPolicy")
	var walnut: StandardMaterial3D = _finish("4d281b", 0.38, 0.08, &"walnut")
	var rubber: StandardMaterial3D = _finish("13151d", 0.92, 0.0, &"polymer")
	var antique_brass: StandardMaterial3D = _finish("b77932", 0.34, 0.68, &"brushed")
	var silk_gold: StandardMaterial3D = _finish("e2ae42", 0.34, 0.56, &"brushed")
	# 厚重暗红复古封蜡质感（削弱塑料白斑高光）
	var wax_red: StandardMaterial3D = _finish("6e0d1c", 0.48, 0.02)
	wax_red.metallic_specular = 0.34
	var wax_emblem: StandardMaterial3D = _finish("d99e38", 0.28, 0.72, &"brushed")
	wax_emblem.emission_enabled = true
	wax_emblem.emission = Color("f0b442")
	wax_emblem.emission_energy_multiplier = 0.08

	var sheet_mat: StandardMaterial3D = _matte_paper("ffffff", 0.95, 0.04)
	sheet_mat.albedo_texture = _policy_parchment_texture()

	# 1) 后置承重拓扑黄铜画架（前横梁+低矮托唇仅承托下框外沿，双承重立柱与连杆全部移至背板 -Z 侧且不穿出框顶，契约正面 100% 零遮挡）
	for side: int in [-1, 1]:
		_part(root, Vector3(float(side) * 62.0, 2.0, 33.0), _geo.cylinder(7.0, 4.0), rubber)
		_part(root, Vector3(float(side) * 44.0, 2.0, -36.0), _geo.cylinder(6.5, 4.0), rubber)

	var front_bar: MeshInstance3D = _part(root, Vector3(0, 7.6, 33.0), _geo.cylinder(4.6, 154.0), antique_brass)
	front_bar.rotation.z = PI * 0.5
	# 后立柱上部横向加强连杆（严格藏于胡桃木背板后方）
	var rear_crossbar: MeshInstance3D = _part(root, Vector3(0, 137.0, -5.4), _geo.cylinder(3.2, 88.0), antique_brass)
	rear_crossbar.rotation.z = PI * 0.5

	for side: int in [-1, 1]:
		var sx: float = float(side)
		# 左右车削黄铜滚珠端头
		var finial: MeshInstance3D = _turn(root, Vector3(sx * 76.0, 7.6, 33.0), PackedVector2Array([
			Vector2(0.0, 0.0), Vector2(5.8, 0.0), Vector2(5.8, 2.0), Vector2(4.0, 3.4),
			Vector2(6.8, 6.8), Vector2(7.0, 9.8), Vector2(5.5, 12.6), Vector2(2.4, 14.0), Vector2(0.0, 14.4)
		]), _gold)
		finial.rotation.z = -sx * PI * 0.5
		# 连接前横梁与后置承重立柱的底座短桥
		_box(root, Vector3(sx * 44.0, 7.6, 28.2), Vector3(8.0, 7.2, 11.2), antique_brass, 1.4)
		# 低矮弧形承托唇（顶端仅升至 Y=17.8，远低于羊皮纸下沿 Y=25.0，仅贴托黄铜画框下底沿）
		var claw_pts: PackedVector2Array = PackedVector2Array([
			Vector2(24.0, 9.2), Vector2(32.5, 7.6), Vector2(38.6, 9.6),
			Vector2(41.0, 13.6), Vector2(40.5, 17.8)
		])
		var claw: MeshInstance3D = _part(root, Vector3(sx * 44.0, 0.0, 0.0), _swept_xy_strip_mesh(claw_pts, 11.0, 3.2, [&"policy_claw_v2"]), _gold)
		claw.rotation.y = -PI * 0.5
		_part(root, Vector3(sx * 44.0, 17.8, 40.8), _geo.dome(2.0, 1.4, 12, 4), _gold).rotation.x = PI * 0.5

		# 后置带节环双侧承重立柱（z_in_board = -9.6，连同 5.2mm 装饰节环均严格位于胡桃木背板 z=-4.1 后方，顶端止于框顶下方 31mm）
		var col_node: Node3D = _pivot(root, "EaselColumn%d" % side, Vector3(sx * 44.0, 8.2, 23.4))
		col_node.rotation.x = -0.22
		_part(col_node, Vector3(0, 76.0, 0), _geo.cylinder(3.8, 152.0), antique_brass)
		for ry: float in [12.0, 76.0, 132.0]:
			_band(col_node, ry, 5.2, 3.0, _gold)
		_part(col_node, Vector3(0, 152.0, 0), _geo.dome(4.4, 4.8, 14, 5), _gold)

		# 后支撑杆（从背板后方合页精准斜撑至后防滑脚垫中心 (sx*44, 4, -36)）
		var rear_leg: Node3D = _pivot(root, "EaselStrut%d" % side, Vector3(sx * 44.0, 137.0, -5.4))
		rear_leg.rotation.x = atan2(30.6, 133.0)
		var leg_len: float = sqrt(133.0 * 133.0 + 30.6 * 30.6)
		_part(rear_leg, Vector3(0, -leg_len * 0.5, 0), _geo.cylinder(3.4, leg_len), antique_brass)
		_band(rear_leg, -leg_len + 6.0, 4.6, 2.6, _gold)
		# 合页铰链与中心销轴（严格位于背板 -Z 侧）
		_box(root, Vector3(sx * 44.0, 137.0, -5.4), Vector3(10.5, 11.0, 6.0), _brass, 1.0)
		var knuckle: MeshInstance3D = _part(root, Vector3(sx * 44.0, 137.0, -7.6), _geo.cylinder(3.4, 13.0), _gold)
		knuckle.rotation.z = PI * 0.5
		# 折叠限位拉杆（完全位于胡桃木背板后方，连接后置立柱与后支腿）
		var tie_pts: PackedVector3Array = PackedVector3Array([
			Vector3(sx * 44.0, 54.0, 13.1),
			Vector3(sx * 44.0, 54.4, -5.7),
			Vector3(sx * 44.0, 54.0, -24.5),
		])
		_part(root, Vector3.ZERO, _geo.tube(tie_pts, 1.7), _gold)
		_part(root, Vector3(sx * 44.0, 54.4, -5.7), _geo.dome(2.8, 2.0, 12, 4), _brass).rotation.z = -sx * PI * 0.5

	# 2) 胡桃木倒角背板 + 复古四边斜切画框 + 四角黄铜包角护片 + 微卷羊皮纸高分辨率契约板
	var board: Node3D = _pivot(root, "ContractBoard", Vector3(0, 103.0, 12.0))
	board.rotation.x = -0.22
	_box(board, Vector3.ZERO, Vector3(162.0, 186.0, 8.2), walnut, 3.4)
	_part(board, Vector3(0, 0, 4.0), _geo.beveled_frame(Vector2(159.0, 183.0), Vector2(139.0, 163.0), 6.2, 4.2), antique_brass)
	_part(board, Vector3(0, 0, 5.2), _geo.beveled_frame(Vector2(143.0, 167.0), Vector2(138.0, 162.0), 2.4, 1.2), _gold)

	# 四角黄铜包角护片与微型钉头
	for sx: int in [-1, 1]:
		for sy: int in [-1, 1]:
			var fx: float = float(sx)
			var fy: float = float(sy)
			_box(board, Vector3(fx * 71.5, fy * 89.5, 4.8), Vector3(19.0, 6.2, 4.2), _gold, 1.0)
			_box(board, Vector3(fx * 77.8, fy * 83.0, 4.8), Vector3(6.2, 19.0, 4.2), _gold, 1.0)
			for nail_off: Vector2 in [Vector2(76.5, 88.5), Vector2(65.0, 89.5), Vector2(77.8, 76.5)]:
				var nail: MeshInstance3D = _part(board, Vector3(fx * nail_off.x, fy * nail_off.y, 7.0), _geo.dome(1.4, 1.0, 10, 3), _chrome)
				nail.rotation.x = PI * 0.5

	# 带微卷波纹的哑光羊皮纸表面（贴 512×640 高对比防过曝印刷契约贴图）
	_part(board, Vector3(0, 0, 4.8), _parchment_sheet_mesh(140.0, 164.0), sheet_mat)
	# 顶部深蓝烫金栏净空中轴（y=54.8）居中自适应汉字标题，与上下英文栏零重叠
	_mark_fitted(board, Vector3(0, 54.8, 6.4), "连黑理赔保单", 12.2, 93.0, "f5d88a")

	# 3) 立体多波瓣暗红火漆印章 + 收敛燕尾金丝带（全部安全垂落于画框内沿之上，绝不跨越底框）
	var seal: Node3D = _pivot(board, "WaxSeal", Vector3(36.0, -39.0, 5.8))
	var rib_l: MeshInstance3D = _part(seal, Vector3(-5.0, -5.0, -0.3), _swallowtail_ribbon_mesh(9.0, 26.0, 5.5, -0.7), silk_gold)
	rib_l.rotation.z = -0.14
	var rib_r: MeshInstance3D = _part(seal, Vector3(5.0, -5.0, -0.1), _swallowtail_ribbon_mesh(9.0, 28.0, 6.0, 0.7), silk_gold)
	rib_r.rotation.z = 0.16

	# 多波瓣不规则熔蜡滴落外缘火漆章
	_part(seal, Vector3.ZERO, _wax_seal_mesh(17.5, 5.8, 2.7), wax_red)
	# 中心下凹处嵌立体黄铜盾形浮雕徽记与 Fit-to-Box 居中「保」字
	var shield_poly: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, 8.8), Vector2(7.2, 6.8), Vector2(6.8, 0.4),
		Vector2(4.2, -5.4), Vector2(0.0, -8.5), Vector2(-4.2, -5.4),
		Vector2(-6.8, 0.4), Vector2(-7.2, 6.8)
	])
	_part(seal, Vector3(0, 0, 3.4), _beveled_extrude_mesh(shield_poly, 2.0, 0.55, [&"policy_shield_v2"]), wax_emblem)
	_mark_fitted(seal, Vector3(0, 0.0, 4.9), "保", 9.6, 10.4, "4a0710")
	return root


func build_dice_set(parent: Node3D, display: bool = true) -> Node3D:
	var root: Node3D = _mount(parent, "CashoutDiceSet", 1.0 if display else 0.50)
	var obsidian: StandardMaterial3D = _finish("131620", 0.16, 0.78, &"brushed")
	obsidian.metallic_specular = 0.92
	var dark_foot: StandardMaterial3D = _finish("161a24", 0.62, 0.40, &"powder")
	var antique_brass: StandardMaterial3D = _finish("b87b33", 0.32, 0.72, &"brushed")
	var pip_gold: StandardMaterial3D = _lit("f5be3d", 0.72)
	pip_gold.roughness = 0.22
	pip_gold.metallic = 0.35
	var pip_crimson: StandardMaterial3D = _lit("e61c42", 0.88)
	pip_crimson.roughness = 0.18
	pip_crimson.metallic = 0.12
	var velvet_mat: StandardMaterial3D = StandardMaterial3D.new()
	velvet_mat.albedo_texture = _dice_velvet_texture()
	velvet_mat.roughness = 0.94
	velvet_mat.metallic = 0.0
	velvet_mat.metallic_specular = 0.06

	# 1) 八角/阶梯奢华黄铜骰盅托盘（底层暗钢底脚 -> 阶梯黄铜外壁 + 8 颗铆钉饰柱 -> 加厚拉丝鎏金滚边 -> 内压边圈 -> 径向光泽天鹅绒内衬）
	_part(root, Vector3.UP * 1.75, _geo.cylinder(76.5, 3.5), dark_foot)
	_turn(root, Vector3.ZERO, PackedVector2Array([
		Vector2(0.0, 3.2), Vector2(78.0, 3.2), Vector2(82.5, 6.2), Vector2(83.2, 12.0),
		Vector2(81.5, 16.5), Vector2(83.8, 19.2), Vector2(83.8, 22.0), Vector2(81.0, 23.6),
		Vector2(76.5, 23.6), Vector2(74.2, 21.4), Vector2(73.4, 15.0), Vector2(71.2, 10.0),
		Vector2(0.0, 10.0)
	]), antique_brass)
	# 顶部加厚拉丝鎏金滚边与内壁压边镶嵌圈
	_band(root, 20.4, 84.4, 3.4, _gold)
	_band(root, 12.2, 73.6, 2.6, _gold)
	# 八等分外壁装饰立柱与金铆钉珠
	for i: int in range(8):
		var a: float = TAU * float(i) / 8.0 + PI * 0.125
		var ca: float = cos(a)
		var sa: float = sin(a)
		var pillar: MeshInstance3D = _box(root, Vector3(ca * 82.0, 12.2, sa * 82.0), Vector3(5.6, 13.5, 5.6), _gold, 1.2)
		pillar.rotation.y = -a
		_part(root, Vector3(ca * 78.6, 23.5, sa * 78.6), _geo.dome(2.9, 2.0, 12, 4), _gold)

	# 深紫红天鹅绒内衬圆垫（径向光泽 + 烫金内环纹理，精确平面圆盘 UV）
	_part(root, Vector3.UP * 10.45, _flat_disc_mesh(71.2, 48), velvet_mat)

	# 2) 两枚真圆角球切、凹坑镶嵌发光点数的黑曜石拉丝金属赌场骰子（精准力学接触，零穿模零悬空）
	var dice_group: Node3D = _pivot(root, "DicePair", Vector3.ZERO)
	var edge: float = 44.0
	var bevel: float = 5.8
	var velvet_y: float = 10.5

	# 骰子 1：自然平放微转，顶面展示华丽 6 点，正面朝镜头展示带红心的 5 点
	_build_casino_die(
		dice_group,
		Vector3(-26.5, velvet_y + edge * 0.5, 14.5),
		Vector3(0.0, 0.36, 0.0),
		edge,
		bevel,
		obsidian,
		pip_gold,
		pip_crimson
	)

	# 骰子 2：精准计算最低球角贴合绒面，猩红 1 点与金 4 / 3 点错落朝向镜头，与骰子 1 保持安全零穿模间隙
	var die2_rot: Vector3 = Vector3(2.04, -0.56, 0.28)
	var b2: Basis = Basis.from_euler(die2_rot)
	var core_h: float = edge * 0.5 - bevel
	var min_dy: float = (absf(b2.x.y) + absf(b2.y.y) + absf(b2.z.y)) * core_h + bevel
	_build_casino_die(
		dice_group,
		Vector3(25.0, velvet_y + min_dy, -13.5),
		die2_rot,
		edge,
		bevel,
		obsidian,
		pip_gold,
		pip_crimson
	)

	if display:
		var tag: Node3D = _pivot(root, "OddsPlaque", Vector3(0, 13.6, 84.2))
		tag.rotation.x = -0.34
		_box(tag, Vector3.ZERO, Vector3(98.0, 24.5, 4.8), _gold, 1.8)
		_box(tag, Vector3(0, 0, 2.0), Vector3(91.5, 19.5, 1.8), _ink, 0.8)
		for sx: float in [-41.0, 41.0]:
			_part(tag, Vector3(sx, 0, 3.0), _geo.dome(1.8, 1.1, 10, 3), _gold).rotation.x = PI * 0.5
		_mark_fitted(tag, Vector3(0, 4.8, 3.5), "DOUBLE OR HALF", 5.8, 70.0, "f2c977")
		_mark_fitted(tag, Vector3(0, -3.6, 3.5), "×2 / ×0.5", 10.2, 70.0, "ffe9a8")
	return root


func _build_casino_die(
	parent: Node3D,
	pos: Vector3,
	rot: Vector3,
	edge: float,
	bevel: float,
	body_mat: StandardMaterial3D,
	pip_gold: StandardMaterial3D,
	pip_crimson: StandardMaterial3D
) -> Node3D:
	var die: Node3D = _pivot(parent, "CasinoDie", pos)
	die.rotation = rot

	# 六面标准点数布局（对立面之和为 7）
	var face_pips: Array[Array] = [
		# +Y: 6
		[Vector3.UP, Vector3.RIGHT, Vector3.BACK, [Vector2(-1, -1), Vector2(-1, 0), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 0), Vector2(1, 1)], false],
		# -Y: 1 (猩红大宝石点)
		[Vector3.DOWN, Vector3.RIGHT, Vector3.FORWARD, [Vector2(0, 0)], true],
		# +Z: 5 (中心猩红宝石)
		[Vector3.BACK, Vector3.RIGHT, Vector3.UP, [Vector2(-1, -1), Vector2(1, -1), Vector2(0, 0), Vector2(-1, 1), Vector2(1, 1)], false],
		# -Z: 2
		[Vector3.FORWARD, Vector3.LEFT, Vector3.UP, [Vector2(-1, -1), Vector2(1, 1)], false],
		# +X: 3
		[Vector3.RIGHT, Vector3.FORWARD, Vector3.UP, [Vector2(-1, -1), Vector2(0, 0), Vector2(1, 1)], false],
		# -X: 4
		[Vector3.LEFT, Vector3.BACK, Vector3.UP, [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)], false],
	]

	# 1) 真球切圆角 + 真实物理内凹点数坑的黑曜石主体
	_part(die, Vector3.ZERO, _carved_die_mesh(edge, bevel, face_pips), body_mat)

	var half: float = edge * 0.5
	var flat_h: float = half - bevel
	var tile_w: float = (flat_h * 2.0) / 3.0
	var frame_mesh: ArrayMesh = _geo.rounded_bezel_frame(
		Vector2(flat_h * 2.04, flat_h * 2.04),
		Vector2(flat_h * 1.94, flat_h * 1.94),
		0.40,
		3.6,
		2.8,
		0.14,
		5
	)

	# 2) 六面极细鎏金内框线 + 凹坑斜口金属镶座与槽底嵌入式发光宝石点
	for face: Array in face_pips:
		var n: Vector3 = face[0] as Vector3
		var u_axis: Vector3 = face[1] as Vector3
		var v_axis: Vector3 = face[2] as Vector3
		var coords: Array = face[3] as Array
		var is_ace: bool = bool(face[4])
		var face_basis: Basis = Basis(u_axis, v_axis, n)
		if face_basis.determinant() < 0.0:
			face_basis = Basis(-u_axis, v_axis, n)

		var inlay: MeshInstance3D = _part(die, n * (half - 0.06), frame_mesh, _gold)
		inlay.basis = face_basis

		var q_up: Quaternion = Quaternion(Vector3.UP, n)
		var r_pip: float = edge * (0.098 if is_ace else 0.080)
		var collar_prof: PackedVector2Array = PackedVector2Array([
			Vector2(r_pip * 0.84, -0.58),
			Vector2(r_pip * 0.98, 0.04),
			Vector2(r_pip * 1.08, 0.16),
			Vector2(r_pip * 1.12, 0.00),
			Vector2(r_pip * 0.94, -0.68),
			Vector2(r_pip * 0.84, -0.58),
		])
		var collar_mesh: ArrayMesh = _geo.lathe(collar_prof, 24)
		var gem_mesh: ArrayMesh = _geo.dome(r_pip * 0.68, 1.32, 16, 5)

		for pt_var: Variant in coords:
			var pt: Vector2 = pt_var as Vector2
			var p_center: Vector3 = n * half + u_axis * (pt.x * tile_w) + v_axis * (pt.y * tile_w)
			var is_red: bool = is_ace or (n == Vector3.BACK and pt == Vector2.ZERO)
			# 外圈极细斜口拉丝金镶座环
			var collar: MeshInstance3D = _part(die, p_center, collar_mesh, _gold)
			collar.quaternion = q_up
			# 凹坑槽底嵌入式发光宝石（宝石顶点严格收于表面凹坑内，不鼓出表面）
			var gem: MeshInstance3D = _part(die, p_center - n * 1.82, gem_mesh, pip_crimson if is_red else pip_gold)
			gem.quaternion = q_up
	return die


#region Slot Machine Black Market Upgrade Props (mm scale, +Z toward viewer)

func _build_slot_turbo_motor(root: Node3D) -> void:
	var housing: StandardMaterial3D = _finish("3a3d52", 0.34, 0.58, &"brushed")
	var ember: StandardMaterial3D = _lit("ff6b4a", 0.95)
	_box(root, Vector3(0, 8, 0), Vector3(178, 16, 118), _brass, 4)
	_box(root, Vector3(0, 18, 0), Vector3(166, 6, 106), _ink, 2)
	var cyl: MeshInstance3D = _part(root, Vector3(-10, 74, 0), _geo.cylinder(46, 128), housing)
	cyl.rotation.z = PI * 0.5
	for i: int in range(-4, 5):
		var fin: MeshInstance3D = _part(root, Vector3(-10 + i * 13, 74, 0), _geo.cylinder(54, 4.5), _steel)
		fin.rotation.z = PI * 0.5
	var shaft: MeshInstance3D = _part(root, Vector3(68, 74, 0), _geo.cylinder(14, 34), _chrome)
	shaft.rotation.z = PI * 0.5
	var pulley: MeshInstance3D = _part(root, Vector3(82, 74, 0), _geo.cylinder(30, 14), _gold)
	pulley.rotation.z = PI * 0.5
	_box(root, Vector3(-10, 126, 0), Vector3(72, 22, 46), _steel, 4)
	_box(root, Vector3(-10, 126, 24), Vector3(56, 10, 4), ember, 1)
	_mark_fitted(root, Vector3(0, 12, 60.5), "TURBO ×1.5", 13.0, 130.0, "ffe8a3")


func _build_slot_weighted_lever(root: Node3D) -> void:
	var ruby_glow: StandardMaterial3D = _lit("ff2e63", 0.65)
	_box(root, Vector3(0, 10, 0), Vector3(148, 20, 112), _velvet, 6)
	_box(root, Vector3(0, 22, 0), Vector3(142, 4, 106), _brass, 2)
	_part(root, Vector3(-28, 38, 0), _geo.cylinder(28, 32), _brass)
	_part(root, Vector3(-28, 56, 0), _geo.cylinder(18, 14), _chrome)
	var arm: MeshInstance3D = _part(root, Vector3(4, 108, 0), _geo.cylinder(9.5, 118), _chrome)
	arm.rotation.z = -0.34
	_part(root, Vector3(26, 152, 0), _geo.cylinder(15, 14), _brass)
	var ball: MeshInstance3D = _part(root, Vector3(32, 178, 0), _geo.dome(32, 32), _gold)
	var ball_bot: MeshInstance3D = _part(root, Vector3(32, 178, 0), _geo.dome(32, 32), _gold)
	ball_bot.rotation.x = PI
	ball.name = "GoldKnobTop"
	_band(root, 176, 33.5, 5, ruby_glow)
	_mark_fitted(root, Vector3(0, 11, 57.5), "3X WILD", 14.0, 115.0, "ffe599")


func _build_slot_magnetic_brake(root: Node3D) -> void:
	var cyan: StandardMaterial3D = _lit("45f2ff", 1.15)
	var coil_copper: StandardMaterial3D = _finish("c86b32", 0.30, 0.72, &"brushed")
	_box(root, Vector3(0, 8, 0), Vector3(168, 16, 106), _steel, 4)
	for side: int in [-1, 1]:
		_box(root, Vector3(side * 46, 68, 0), Vector3(34, 108, 48), _steel, 6)
		for j: int in range(5):
			_box(root, Vector3(side * 46, 34 + j * 17, 0), Vector3(42, 9, 56), coil_copper, 3)
		_box(root, Vector3(side * 46, 128, 0), Vector3(36, 14, 50), _chrome, 3)
	_box(root, Vector3(0, 132, 0), Vector3(124, 18, 44), _steel, 5)
	_box(root, Vector3(0, 68, 22), Vector3(58, 8, 6), cyan, 2)
	_box(root, Vector3(0, 96, 22), Vector3(58, 8, 6), cyan, 2)
	_mark_fitted(root, Vector3(0, 8, 54.5), "MAG BRAKE", 13.0, 130.0, "9bf6ff")


func _build_slot_heat_sensor(root: Node3D) -> void:
	var shell: StandardMaterial3D = _finish("2d2640", 0.50, 0.22, &"polymer")
	var crimson: StandardMaterial3D = _lit("ff2e63", 1.05)
	var amber: StandardMaterial3D = _lit("ff9f1c", 0.95)
	var mint: StandardMaterial3D = _lit("55ffda", 0.85)
	_box(root, Vector3(0, 82, 0), Vector3(172, 152, 58), shell, 12)
	_box(root, Vector3(0, 82, 29), Vector3(156, 136, 10), _brass, 6)
	_box(root, Vector3(0, 96, 34), Vector3(140, 86, 6), _ink, 3)
	for i: int in range(9):
		var bar_h: float = 16.0 + float((i * 19 + 13) % 52)
		var bmat: StandardMaterial3D = crimson if i >= 6 else (amber if i >= 3 else mint)
		_box(root, Vector3(-56 + i * 14, 62 + bar_h * 0.5, 38), Vector3(8, bar_h, 3), bmat, 1)
	_part(root, Vector3(-48, 168, 0), _geo.cylinder(6, 24), _chrome)
	_part(root, Vector3(-48, 184, 0), _geo.dome(10, 10), crimson)
	_mark_fitted(root, Vector3(0, 32, 36.5), "RTP SCAN", 16.0, 126.0, "ffe599")


func _build_slot_lucky_oil(root: Node3D) -> void:
	var oil_amber: StandardMaterial3D = _lit("ffbe3b", 0.72)
	var bottle_mat: StandardMaterial3D = _finish("c98b2e", 0.22, 0.78, &"brushed")
	_box(root, Vector3(0, 7, 0), Vector3(136, 14, 108), _brass, 4)
	_turn(root, Vector3(0, 14, 0), PackedVector2Array([
		Vector2(0, 0), Vector2(44, 0), Vector2(48, 14), Vector2(46, 86),
		Vector2(34, 112), Vector2(18, 124), Vector2(18, 144), Vector2(12, 168),
		Vector2(4, 198), Vector2(0, 198)
	]), bottle_mat)
	_band(root, 44, 49, 6, _gold)
	_band(root, 90, 48, 6, _gold)
	_box(root, Vector3(0, 67, 46), Vector3(58, 34, 5), _ink, 2)
	_mark_fitted(root, Vector3(0, 67, 49.5), "OIL ×3", 16.0, 50.0, "ffe599")
	_part(root, Vector3(0, 202, 0), _geo.dome(6, 9), oil_amber)

#endregion
