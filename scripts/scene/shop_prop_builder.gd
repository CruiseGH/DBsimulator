extends RefCounted

## Shop models use millimetres, with +Z towards the viewer. Only the mount converts
## to metres. Materials stay local to a build, grain maps are shared across stations.
const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")

static var _textures: Surfaces = Surfaces.new()
var _geo: Geometry = Geometry.new()
var _gold: StandardMaterial3D = _finish("ffc35b", 0.26, 0.68, &"brushed")
var _brass: StandardMaterial3D = _finish("c58037", 0.36, 0.62, &"brushed")
var _chrome: StandardMaterial3D = _finish("e1f1ff", 0.18, 0.72, &"brushed")
var _steel: StandardMaterial3D = _finish("718398", 0.39, 0.55, &"brushed")
var _ink: StandardMaterial3D = _finish("0c101e", 0.68, 0.1)
var _velvet: StandardMaterial3D = _finish("592751", 0.96, 0.0)
var _font: SystemFont = SystemFont.new()


func _init() -> void:
	_font.font_names = PackedStringArray(["Microsoft YaHei", "Segoe UI", "Arial"])
	_font.font_weight = 850


func _finish(tint: String, roughness: float, metal: float, grain: StringName = &"") -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(tint)
	mat.roughness = roughness
	mat.metallic = metal
	if grain != &"":
		_textures.apply(mat, grain, 0.12)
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


func _mark(parent: Node3D, pos: Vector3, caption: String, height: float, tint: String) -> Label3D:
	var label: Label3D = Label3D.new()
	label.font = _font
	label.font_size = 64
	label.pixel_size = height / 64.0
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
		for x: float in [-90.0, 63.0]:
			var top: float = 91.0 + x * tan(knife.rotation.z) - 19.0
			_box(root, Vector3(x, 4, 0), Vector3(45, 8, 64), _brass, 3)
			_part(root, Vector3(x, top / 2, 0), _geo.cylinder(8, top), _gold)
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
	var ink_case: Node3D = _pivot(root, "InkCase", Vector3(-57, 0, 0))
	ink_case.rotation.y = 0.10
	if not tabletop:
		ink_case.rotation.x = 0.22
		ink_case.position.y = 10.8
		_box(root, Vector3(-57, 7, -31), Vector3(85, 15, 17), _brass, 3)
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
	_mark(lid, Vector3(0, 45, 9), "×2", 55, "fff1bf")
	var seal: Node3D = _pivot(root, "Press", Vector3(61, 0, 0))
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
	_box(seal, Vector3(0, 27, 46), Vector3(73, 2, 2), _lit("ff4361", 0.65))
	if tabletop:
		var tag: Node3D = _pivot(ink_case, "ChargePlate", Vector3(0, 27, 42))
		tag.rotation.x = -0.92
		_box(tag, Vector3.ZERO, Vector3(98, 34, 4), _gold, 2)
		_box(tag, Vector3(0, 0, 2), Vector3(93, 30, 2), _ink)
		_mark(tag, Vector3(0, 0, 4), "", 24, "ffdf94").name = "Charges"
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
	_part(root, Vector3.UP * 38, _geo.cylinder(61, 24), _brass)
	_band(root, 46, 63, 6, _gold)
	var bowl: Node3D = _pivot(root, "Tilt", Vector3(0, 60, -16))
	bowl.rotation.x = 0.42
	bowl.scale = Vector3(1.18, 1.62, 1.18)
	_turn(bowl, Vector3.ZERO, PackedVector2Array([
		Vector2(0, 0), Vector2(66, 0), Vector2(89, 16), Vector2(96, 28), Vector2(85, 31),
		Vector2(75, 19), Vector2(60, 10), Vector2(0, 10)
	]), _brass)
	_rim_details(bowl, _gold)
	_crown_details(bowl, _lit("67ffd0", 1.1))
	_part(bowl, Vector3.UP * 11, _geo.cylinder(60, 2), _finish("0c654e", 0.25, 0.3))
	_band(bowl, 12, 49, 4, _gold)
	_part(bowl, Vector3.UP * 12, _geo.dome(38, 11), _lit("15cf98", 0.72))
	_box(root, Vector3(0, 15, 83), Vector3(84, 28, 6), _gold, 2)
	_mark(root, Vector3(0, 15, 87), "BOWL +", 17, "28170e")


func _scanner(root: Node3D) -> void:
	var shell: StandardMaterial3D = _finish("394358", 0.61, 0.12, &"polymer")
	var mint: StandardMaterial3D = _lit("49ffcd", 0.97)
	_box(root, Vector3(0, 86, 0), Vector3(144, 172, 61), shell, 14)
	_box(root, Vector3(0, 89, 28), Vector3(132, 151, 20), _steel, 10)
	_box(root, Vector3(0, 87, 34), Vector3(125, 143, 15), shell, 7)
	for side: int in [-1, 1]:
		for i: int in range(7):
			_box(root, Vector3(side * 70, 28 + i * 15, 4), Vector3(13, 9, 55), _ink, 4)
	_part(root, Vector3(0, 102, 44), _geo.beveled_frame(Vector2(116, 77), Vector2(99, 60), 10, 4), _ink)
	_box(root, Vector3(0, 102, 42), Vector3(101, 62, 4), _lit("073732", 0.22))
	var grid: StandardMaterial3D = _lit("197364", 0.3)
	for i: int in range(-4, 5):
		_box(root, Vector3(i * 10, 102, 44.2), Vector3(0.8, 59, 0.4), grid, 0)
	for i: int in range(-2, 3):
		_box(root, Vector3(0, 102 + i * 10, 44.3), Vector3(99, 0.8, 0.4), grid, 0)
	for i: int in range(13):
		var h: float = 9.0 + 36.0 * pow(sin(i * 0.41), 4)
		_box(root, Vector3((i - 6) * 7, 78 + h / 2, 45), Vector3(4, h, 1), mint, 0)
	for i: int in range(-1, 2):
		_box(root, Vector3(i * 31, 43, 43), Vector3(25, 19, 7), _ink, 3)
		_box(root, Vector3(i * 31, 43, 47), Vector3(21, 15, 6), _gold if i == 0 else _steel, 3)
	_part(root, Vector3(51, 43, 41), _geo.dome(4, 4), mint).rotation.x = PI / 2
	_part(root, Vector3(0, 161, 36), _geo.beveled_frame(Vector2(102, 32), Vector2(85, 17), 23, 4), _chrome)
	_box(root, Vector3(0, 161, 37), Vector3(87, 19, 8), _ink)
	_box(root, Vector3(0, 161, 41), Vector3(77, 3, 2), _lit("ec1533", 0.82))
	_part(root, Vector3(0, 161, 42), _geo.dome(7, 5), _lit("ff3040", 1.8)).rotation.x = PI / 2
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
			_box(root, Vector3(side * 68, 22, 13), Vector3(17, 26, 23), _gold, 4)
			_box(root, Vector3(side * 68, 55, -6), Vector3(12, 96, 11), _brass, 3).rotation.x = -0.24
		card.position = Vector3(0, 98, 0)
		card.rotation.x = -0.24
	var titanium: StandardMaterial3D = _finish("191825", 0.37, 0.54, &"brushed")
	_box(card, Vector3.ZERO, Vector3(224, 133, 10), _gold, 5)
	_box(card, Vector3(0, 0, 4), Vector3(218, 127, 5), titanium, 2)
	_part(card, Vector3(0, 0, 6.6), _geo.rounded_bezel_frame(Vector2(208, 117), Vector2(205, 114), 1, 6, 4.5, 0.3, 5), _brass)
	var stripe: StandardMaterial3D = _lit("eee2ff", 0.14)
	stripe.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ramp: Gradient = Gradient.new()
	ramp.colors = PackedColorArray([Color("842b79"), Color("ec58ac"), Color("ffdb81"), Color("c44e96"), Color("ffcb74")])
	var foil: GradientTexture2D = GradientTexture2D.new()
	foil.gradient = ramp
	foil.fill_to = Vector2(1, 0.2)
	stripe.albedo_texture = foil
	_box(card, Vector3(0, 31, 7), Vector3(202, 22, 1), _ink)
	_part(card, Vector3(0, 31, 7.6), _geo.quad(Vector2(199, 16)), stripe)
	_box(card, Vector3(-69, -17, 7), Vector3(44, 35, 3), _gold)
	for side: int in [-1, 1]:
		_box(card, Vector3(-69 + side * 8, -17, 8.8), Vector3(1.6, 34, 0.5), _ink, 0)
		for row: int in [-1, 1]:
			_box(card, Vector3(-69 + side * 15, -17 + row * 6, 8.6), Vector3(14, 1.6, 0.5), _ink, 0)
	_mark(card, Vector3(25, -17, 8), "VIP +15%", 27, "ffe398")


func _validator(root: Node3D) -> void:
	var shell: StandardMaterial3D = _finish("303648", 0.68, 0.08, &"polymer")
	var mint: StandardMaterial3D = _lit("57ffca", 1.2)
	_box(root, Vector3(0, 66, -15), Vector3(220, 132, 115), shell, 14)
	_box(root, Vector3(0, 66, 41), Vector3(208, 118, 13), _steel, 6)
	_box(root, Vector3(0, 104, 48), Vector3(94, 31, 5), _gold, 2)
	_mark(root, Vector3(0, 104, 52), "$100", 25, "201706")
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
		_part(socket, Vector3.UP * 10, _geo.dome(13, 13), _lit("ffb421", 1.48)).name = "GoldLed"
	var note: Node3D = _pivot(root, "HalfFedNote", Vector3(0, 31, 81))
	note.rotation.x = -0.91
	var paper: StandardMaterial3D = _finish("92c88a", 0.88, 0.0)
	paper.metallic_specular = 0.12
	var print_ink: StandardMaterial3D = _finish("196045", 0.83, 0.0)
	_box(note, Vector3.ZERO, Vector3(132, 72, 1), paper, 0)
	_part(note, Vector3(0, -2, 0.6), _geo.beveled_frame(Vector2(125, 61), Vector2(118, 54), 0.3, 0.5), print_ink)
	var watermark: StandardMaterial3D = _finish("6fa87d", 0.86, 0.0)
	for i: int in range(-6, 7):
		_box(note, Vector3(8 * i, -2, 0.6), Vector3(2, 47, 0.2), watermark, 0).rotation.z = -0.27
	_mark(note, Vector3(0, -6, 1), "$100", 32, "123e2a")
	for side: int in [-1, 1]:
		_mark(note, Vector3(side * 48, -19, 1), "100", 10, "175039")
