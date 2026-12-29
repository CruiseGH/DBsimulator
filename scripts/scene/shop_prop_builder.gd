extends RefCounted

## Shop models use millimetres, with +Z towards the viewer. Only the mount converts
## to metres. Materials stay local to a build, grain maps are shared across stations.
const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")

const GLINT_WIDTH: float = 54.0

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


## 椭圆软光斑，两个方向都衰减到透明。关闭重复，方便沿刃面移动 UV。
func _soft_beam_mat(tint: Color, alpha: float = 0.0) -> StandardMaterial3D:
	var mat: StandardMaterial3D = _radial_glow_mat(tint, alpha)
	mat.texture_repeat = false
	return mat


## 径向柔和光环/光晕加色材质（用于火漆警示光环、骰盘内环能量晕等）。
func _radial_glow_mat(tint: Color, alpha: float = 0.0, ring_style: bool = false) -> StandardMaterial3D:
	var grad: Gradient = Gradient.new()
	if ring_style:
		grad.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 0.0),
			Color(1.0, 1.0, 1.0, 0.14),
			Color(1.0, 1.0, 1.0, 0.92),
			Color(1.0, 1.0, 1.0, 0.42),
			Color(1.0, 1.0, 1.0, 0.0),
		])
		grad.offsets = PackedFloat32Array([0.0, 0.46, 0.74, 0.88, 1.0])
	else:
		grad.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 0.78),
			Color(1.0, 1.0, 1.0, 0.35),
			Color(1.0, 1.0, 1.0, 0.0),
		])
		grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.albedo_color = Color(tint.r, tint.g, tint.b, alpha)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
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
			_build_slot_turbo_motor(_mount(parent, "SlotTurboMotor", 0.72))
		"slot_weighted_lever":
			_build_slot_weighted_lever(_mount(parent, "SlotWeightedLever", 0.72))
		"slot_magnetic_brake":
			_build_slot_magnetic_brake(_mount(parent, "SlotMagneticBrake", 0.72))
		"slot_heat_sensor":
			_build_slot_heat_sensor(_mount(parent, "SlotHeatSensor", 0.72))
		"slot_lucky_oil":
			_build_slot_lucky_oil(_mount(parent, "SlotLuckyOil", 0.72))


# Cross sections run from the lower edge through the fuller and spine to the upper edge.
# Both sides share one tip. Each ground facet has a flat normal and a distinct finish.
func _blade(knife: Node3D, glint_mat: StandardMaterial3D, display: bool) -> ArrayMesh:
	var glints: Array[SurfaceTool] = [SurfaceTool.new(), SurfaceTool.new()]
	for surface: SurfaceTool in glints:
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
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
	var fuller: StandardMaterial3D = _finish("703918", 0.41, 0.46) if display else _finish("512a12", 0.79, 0.80)
	# 桌面靠近台灯，单独调节刃面反射，不影响展架或其他道具。
	var roughness: float = 0.44 if display else 0.79
	var metal: float = 0.68 if display else 0.80
	var edge: StandardMaterial3D = _finish("dce9ef" if display else "606879", roughness, metal, &"brushed")
	var bevel: StandardMaterial3D = _finish("efbc62" if display else "754f24", roughness, metal, &"brushed")
	var spine: StandardMaterial3D = _finish("c58037" if display else "633c16", roughness, metal, &"brushed")
	var faces: Array[StandardMaterial3D] = [edge, bevel, fuller, bevel, spine, edge]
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
					var point: Vector3 = Vector3(s.x, cut.x * s.y, side * cut.y * s.z)
					tool.add_vertex(point)
					# 复用下刃前后两面的三角形和绕序，沿截面归一化宽度，尖端自然收拢。
					if j < 2:
						var glint: SurfaceTool = glints[0 if side == 1 else 1]
						glint.set_uv(Vector2((point.x - point.y * 0.45) / GLINT_WIDTH, 0.5 + (cut.x + 0.72) * 1.7))
						point.z += side * 0.10 * s.z
						glint.add_vertex(point)
		tool.generate_normals()
		tool.generate_tangents()
		tool.commit(blade)
	for i: int in range(glints.size()):
		glints[i].set_material(glint_mat)
		var patch: MeshInstance3D = MeshInstance3D.new()
		patch.mesh = glints[i].commit()
		knife.add_child(patch)
		patch.name = "EdgeGlint" if i == 0 else "EdgeGlintBack"
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return blade


func build_cutter(parent: Node3D, display: bool) -> void:
	var root: Node3D = _mount(parent, "LetterOpener", 1.0 if display else 0.84)
	var wood: StandardMaterial3D = _finish("bc5630", 0.34, 0.06, &"walnut")
	var knife: Node3D = _pivot(root, "Cutter", Vector3.UP * (91.0 if display else 22.7))
	if display:
		knife.rotation.z = deg_to_rad(21.0)
		# Solve the lower contour in knife space at each world X. The velvet
		# follows the local taper, so its uphill corner cannot bite into the grip.
		for x: float in [-90.0, 63.0]:
			var slope: float = 0.125 if x < 0.0 else 0.7 / 32.0
			var intercept: float = -17.0 + (113.0 if x < 0.0 else -42.0) * slope
			var angle: float = knife.rotation.z
			var u: float = (x + intercept * sin(angle)) / (cos(angle) - slope * sin(angle))
			var seat: Node3D = _pivot(root, "GripSeat" if x < 0.0 else "BladeSeat",
					knife.transform * Vector3(u, intercept + slope * u, 0))
			seat.rotation.z = angle + atan(slope)
			var pillar_h: float = seat.position.y - 15.0
			_box(root, Vector3(x, 4, 0), Vector3(45, 8, 64), _brass, 3)
			_part(root, Vector3(x, 8.0 + pillar_h * 0.5, 0), _geo.cylinder(6, pillar_h), _gold)
			_box(seat, Vector3(0, -8, 0), Vector3(16, 8, 48), _brass, 2)
			_box(seat, Vector3(0, -2, 0), Vector3(14, 4, 48), _velvet, 1)
			for side: int in [-1, 1]:
				_part(seat, Vector3(0, 0, side * 19), _geo.dome(5, 7), _gold)
	else:
		knife.rotation.x = -PI * 0.5
		_box(root, Vector3(-11, 4, 0), Vector3(240, 8, 67), wood, 4)
		_box(root, Vector3(-11, 8, 0), Vector3(234, 2, 61), _brass)
		_box(root, Vector3(-11, 10, 0), Vector3(230, 2, 57), _velvet)
		_box(root, Vector3(64, 14.785, 0), Vector3(16, 7.57, 45), _gold, 3)
	var grip: MeshInstance3D = _turn(knife, Vector3(-134, 0, 0), PackedVector2Array([
		Vector2(0, 0), Vector2(15, 0), Vector2(18, 9), Vector2(17, 21), Vector2(14, 45),
		Vector2(13, 58), Vector2(14, 72), Vector2(17, 85), Vector2(16, 91), Vector2(0, 91)
	]), wood)
	grip.rotation.z = -PI * 0.5
	grip.scale.z = 0.65
	var pommel_mat: StandardMaterial3D = _finish("d99a43" if display else "b17a31", 0.48 if display else 0.68, 0.68, &"brushed")
	pommel_mat.emission_enabled = true
	pommel_mat.emission = Color("f79f37")
	pommel_mat.emission_energy_multiplier = 0.18
	var pommel: MeshInstance3D = _turn(knife, Vector3(-142, 0, 0), PackedVector2Array([
		Vector2(0, 0), Vector2(13, 1), Vector2(17, 4), Vector2(17, 10), Vector2(0, 10)
	]), pommel_mat)
	pommel.rotation.z = -PI * 0.5
	pommel.scale.z = 0.66
	for x: float in [-117.0, -87.0, -58.0]:
		var depth: float = 9.0 if x == -87.0 else 11.0
		_part(knife, Vector3(x, 0, 0), _geo.cylinder(3.1, depth * 2), _brass).rotation.x = PI * 0.5
		_part(knife, Vector3(x, 0, depth), _geo.dome(3.2, 1.4), pommel_mat).rotation.x = PI * 0.5
	var guard: MeshInstance3D = _turn(knife, Vector3(-48, 0, 0), PackedVector2Array([
		Vector2(0, 0), Vector2(17, 0), Vector2(18, 3), Vector2(18, 6), Vector2(26, 8),
		Vector2(28, 11), Vector2(27, 14), Vector2(20, 16), Vector2(18, 20), Vector2(0, 20)
	]), pommel_mat)
	guard.rotation.z = -PI * 0.5
	guard.scale.z = 0.41785
	var blade: MeshInstance3D = MeshInstance3D.new()
	blade.name = "HonedBlade"
	var glint_mat: StandardMaterial3D = _soft_beam_mat(Color("fff2a8"))
	glint_mat.cull_mode = BaseMaterial3D.CULL_BACK
	blade.mesh = _blade(knife, glint_mat, display)
	knife.add_child(blade)
	root.set_meta("edge_glint_mat", glint_mat)
	root.set_meta("trim_glow_mat", pommel_mat)
	_build_cut_fx(root, display)
	_bind_motion(root, display)


static func set_blade_glint(mat: StandardMaterial3D, phase: float, strength: float) -> void:
	mat.uv1_offset.x = 0.5 - lerpf(-26.0, 140.0, phase) / GLINT_WIDTH
	mat.albedo_color = Color(1.0, 0.94, 0.74, sin(phase * PI) * strength)


func build_stamp(parent: Node3D, tabletop: bool) -> Node3D:
	var root: Node3D = _mount(parent, "SealSet", 0.76 if tabletop else 1.0)
	var enamel: StandardMaterial3D = _finish("a71934", 0.42, 0.28)
	var rubber: StandardMaterial3D = _finish("781128", 0.81, 0.0, &"polymer")
	var wood: StandardMaterial3D = _finish("d44029", 0.28, 0.08, &"walnut")
	var ink_case: Node3D = _pivot(root, "InkCase", Vector3(-60, 0, 0))
	# Keep pad and press parallel. The hinge swings away from the path.
	var pad_glow_mat: StandardMaterial3D = _lit("ff4558", 0.52)
	var stamp_glow_mat: StandardMaterial3D = _lit("ff5840", 0.62)
	_box(ink_case, Vector3(0, 10, 0), Vector3(110, 20, 89), enamel, 7)
	_box(ink_case, Vector3(0, 18, 0), Vector3(108, 4, 87), _gold, 2)
	_box(ink_case, Vector3(0, 21, 0), Vector3(102, 5, 81), _ink, 2)
	_box(ink_case, Vector3(0, 24, 0), Vector3(95, 6, 74), rubber, 3)
	var pad_rim: MeshInstance3D = _part(ink_case, Vector3(0, 26.8, 0), _geo.beveled_frame(Vector2(98, 77), Vector2(90, 69), 1.6, 0.8), pad_glow_mat)
	pad_rim.name = "PadGlowRim"
	pad_rim.rotation.x = PI * 0.5
	_box(ink_case, Vector3(0, 14, 45), Vector3(19, 11, 5), _gold, 2)
	for x: int in [-35, 35]:
		_part(ink_case, Vector3(x, 22, -46), _geo.cylinder(5, 24), _gold).rotation.z = PI * 0.5
	var lid: Node3D = _pivot(ink_case, "HingedLid", Vector3(0, 26, -48))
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
	var collar_glow: MeshInstance3D = _turn(seal, Vector3.UP * 44.5, PackedVector2Array([
		Vector2(29.0, 0), Vector2(33.4, 0), Vector2(33.4, 2.8), Vector2(29.0, 2.8), Vector2(29.0, 0)
	]), stamp_glow_mat)
	collar_glow.name = "StampGlowRing"
	_band(seal, 56, 24, 5, _brass)
	_band(seal, 106, 25, 5, _gold)
	_part(seal, Vector3.UP * 152, _geo.dome(21, 6), _gold)
	var led_bar: MeshInstance3D = _box(seal, Vector3(0, 27, 46), Vector3(73, 3.2, 2.4), stamp_glow_mat)
	led_bar.name = "SealLedBar"
	root.set_meta("stamp_glow_mat", stamp_glow_mat)
	root.set_meta("pad_glow_mat", pad_glow_mat)
	if tabletop:
		var tag: Node3D = _pivot(ink_case, "ChargePlate", Vector3(0, 27, 62))
		tag.rotation.x = -0.92
		_box(tag, Vector3.ZERO, Vector3(98, 34, 4), _gold, 2)
		_box(tag, Vector3(0, 0, 2), Vector3(93, 30, 2), _ink)
		_mark_fitted(tag, Vector3(0, 0, 3.6), "余 0", 22.0, 80.0, "ffdf94").name = "Charges"
	_feedback(root, "×2", Vector3(63.5, 2, 0), not tabletop)
	_bind_motion(root, not tabletop)
	return root


# The same 97 mm rim fits the table bowl and the tilted shop cutaway.
func build_rim(parent: Node3D, finish: StandardMaterial3D) -> Node3D:
	var rim: Node3D = _mount(parent, "UpgradeBrassFiligreeLv1")
	rim.position.y = 0.010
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
	# Rotate a separate inner collar in the clearance between disc and wall.
	_band(crown, 9, 68, 5, _brass)
	_band(crown, 14, 68, 4, glow)
	for i: int in range(12):
		var a: float = TAU * i / 12
		_part(crown, Vector3(66 * cos(a), 18, 66 * sin(a)), _geo.dome(2, 2), _gold)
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
	var bowl: Node3D = _pivot(root, "Tilt", Vector3(0, 71, -14))
	bowl.rotation.x = 0.34
	bowl.scale = Vector3(1.18, 1.62, 1.18)
	_part(bowl, Vector3(0, -8.5, 0), _geo.cylinder(34, 17), _brass)
	_turn(bowl, Vector3.ZERO, PackedVector2Array([
		Vector2(0, 0), Vector2(66, 0), Vector2(89, 16), Vector2(96, 28), Vector2(85, 31),
		Vector2(75, 19), Vector2(60, 10), Vector2(0, 10)
	]), _brass)
	var rim_glow_mat: StandardMaterial3D = _gold.duplicate() as StandardMaterial3D
	rim_glow_mat.emission_enabled = true
	rim_glow_mat.emission = Color("ffcb4d")
	rim_glow_mat.emission_energy_multiplier = 0.25
	var crown_glow_mat: StandardMaterial3D = _lit("4de6ba", 0.72)
	_rim_details(bowl, rim_glow_mat)
	_crown_details(bowl, crown_glow_mat)
	_part(bowl, Vector3.UP * 11, _geo.cylinder(60, 2), _finish("0c654e", 0.30, 0.28))
	_band(bowl, 12, 54, 4, _gold)
	var dome_mat: StandardMaterial3D = _lit("12a87c", 0.45)
	dome_mat.roughness = 0.34
	_part(bowl, Vector3.UP * 12, _geo.dome(18, 11), dome_mat)
	# Seven independent landing spots between the dome and inner rail.
	var coin_mat: StandardMaterial3D = _gold.duplicate() as StandardMaterial3D
	coin_mat.emission_enabled = true
	coin_mat.emission = Color("ffd559")
	coin_mat.emission_energy_multiplier = 0.28
	var coin_mesh: Mesh = _geo.cylinder(13.5, 3.2)
	var coin_nodes: Array[Node3D] = []
	for ci: int in range(7):
		var angle: float = TAU * ci / 7.0
		var cpos: Vector3 = Vector3(35 * cos(angle), 13.6, 35 * sin(angle))
		var cm: MeshInstance3D = _part(bowl, cpos, coin_mesh, coin_mat)
		cm.name = "DisplayCoin%d" % ci
		_band(cm, 1.61, 12.6, 1.0, _brass)
		_mark_fitted(cm, Vector3.UP * 1.75, "$", 13, 12, "8a470c").rotation.x = -PI / 2
		cm.set_meta("rest_pos", cpos)
		coin_nodes.append(cm)
	_build_flow(bowl)
	_build_scraps(bowl)
	_feedback(root, "+$15", Vector3(0, 180, 58), true)
	root.set_meta("rim_glow_mat", rim_glow_mat)
	root.set_meta("crown_glow_mat", crown_glow_mat)
	root.set_meta("coin_mat", coin_mat)
	root.set_meta("dome_mat", dome_mat)
	root.set_meta("coin_nodes", coin_nodes)
	_box(root, Vector3(0, 15, 83), Vector3(84, 28, 6), _gold, 2)
	_mark_fitted(root, Vector3(0, 15, 86.6), "BOWL +", 16.0, 68.0, "28170e")
	_bind_motion(root, true)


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
	var scan_line_mat: StandardMaterial3D = _lit("72ebdf", 0.42)
	_box(root, Vector3(0, 102, 47), Vector3(98, 1.8, 1.1), scan_line_mat, 0).name = "ScanLine"
	# 悬停时左右横扫屏幕的青/红激光束（带锐利核心线，肉眼辨识度拉满）
	var hover_beam_mat: StandardMaterial3D = _soft_beam_mat(Color("4df7ff"), 0.0)
	var hover_beam: MeshInstance3D = _part(root, Vector3(0, 102, 47.4), _geo.quad(Vector2(20.0, 58.0)), hover_beam_mat)
	hover_beam.name = "HoverLaserBeam"
	hover_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hover_core_mat: StandardMaterial3D = _lit("ff3b5c", 0.0)
	var hover_core: MeshInstance3D = _box(hover_beam, Vector3(0, 0, 0.3), Vector3(2.4, 57.0, 0.8), hover_core_mat, 0)
	hover_core.name = "HoverLaserCore"
	root.set_meta("hover_core_mat", hover_core_mat)
	var grid: StandardMaterial3D = _lit("156356", 0.20)
	for i: int in range(-4, 5):
		_box(root, Vector3(i * 10, 102, 44.05), Vector3(0.8, 59, 0.35), grid, 0)
	for i: int in range(-2, 3):
		_box(root, Vector3(0, 102 + i * 10, 44.45), Vector3(99, 0.8, 0.35), grid, 0)
	var spec_bars: Array[MeshInstance3D] = []
	var spec_base_h: Array[float] = []
	for i: int in range(13):
		var h: float = 9.0 + 36.0 * pow(sin(i * 0.41), 4)
		var bar_mat: StandardMaterial3D = _lit("38e0b2", 0.72)
		var bar: MeshInstance3D = _box(root, Vector3((i - 6) * 7, 78 + h / 2, 45.35), Vector3(4.2, h, 1.2), bar_mat, 0)
		bar.name = "SpecBar%d" % i
		spec_bars.append(bar)
		spec_base_h.append(h)
	for i: int in range(-1, 2):
		_box(root, Vector3(i * 31, 43, 43), Vector3(25, 19, 7), _ink, 3)
		_box(root, Vector3(i * 31, 43, 47), Vector3(21, 15, 6), _gold if i == 0 else _steel, 3)
	var status_led_mat: StandardMaterial3D = _lit("38e0b2", 0.85)
	_part(root, Vector3(51, 43, 41.4), _geo.dome(4, 4), status_led_mat).rotation.x = PI / 2
	_part(root, Vector3(0, 161, 36), _geo.beveled_frame(Vector2(102, 32), Vector2(85, 17), 23, 4), _chrome)
	_box(root, Vector3(0, 161, 37), Vector3(87, 19, 8), _ink)
	var laser_bar_mat: StandardMaterial3D = _lit("e82038", 0.75)
	_box(root, Vector3(0, 161, 41.7), Vector3(77, 3.2, 1.2), laser_bar_mat).name = "LaserEmitterBar"
	_part(root, Vector3(0, 161, 41.5), _geo.dome(7, 5), laser_bar_mat).rotation.x = PI / 2
	_part(root, Vector3(52, 172, -5), _geo.hex_prism(11, 13), _gold)
	_part(root, Vector3(52, 187, -5), _geo.cylinder(5, 19), _chrome)
	_part(root, Vector3(52, 205, -5), _geo.cylinder(3, 18), _chrome)
	var antenna_led_mat: StandardMaterial3D = _lit("54ffda", 1.15)
	_part(root, Vector3(52, 214, -5), _geo.dome(5.2, 5.2), antenna_led_mat).name = "AntennaLed"
	root.set_meta("spec_bars", spec_bars)
	root.set_meta("spec_base_h", spec_base_h)
	root.set_meta("scan_line_mat", scan_line_mat)
	root.set_meta("hover_beam_mat", hover_beam_mat)
	root.set_meta("laser_bar_mat", laser_bar_mat)
	root.set_meta("antenna_led_mat", antenna_led_mat)
	root.set_meta("status_led_mat", status_led_mat)


func build_card(parent: Node3D, display: bool) -> void:
	var root: Node3D = _mount(parent, "VipCard", 1.0 if display else 0.53)
	var card: Node3D = _pivot(root, "Titanium", Vector3.ZERO)
	if display:
		_box(root, Vector3(0, 6, 0), Vector3(192, 12, 88), _brass, 5)
		for side: int in [-1, 1]:
			# 底部承托台 + 前侧限位唇（严控在卡面 +Z=5 前方，绝不穿透卡片）
			_box(root, Vector3(side * 68, 20.5, 14.5), Vector3(17, 19.0, 16.0), _gold, 2)
			_box(root, Vector3(side * 68, 96 - 67.5 * cos(0.24), 67.5 * sin(0.24)), Vector3(16, 2, 10), _gold, 0.3).rotation.x = -0.24
			_box(root, Vector3(side * 68, 25.0, 24.2), Vector3(17, 24.0, 5.2), _gold, 2)
			# 紧贴卡背（z_in_card = -5.0）的双侧倾斜支撑柱
			_box(root, Vector3(side * 68, 56.6, -1.4), Vector3(12, 98, 11), _brass, 3).rotation.x = -0.24
		card.position = Vector3(0, 96, 0)
		card.rotation.x = -0.24
	var titanium: StandardMaterial3D = _finish("191825", 0.37, 0.54, &"brushed")
	_box(card, Vector3.ZERO, Vector3(224, 133, 10), _gold, 5)
	_box(card, Vector3(0, 0, 4), Vector3(218, 127, 5), titanium, 2)
	var edge_glow_mat: StandardMaterial3D = _gold.duplicate() as StandardMaterial3D
	edge_glow_mat.emission_enabled = true
	edge_glow_mat.emission = Color("ffd566")
	edge_glow_mat.emission_energy_multiplier = 0.30
	_part(card, Vector3(0, 0, 6.6), _geo.rounded_bezel_frame(Vector2(208, 117), Vector2(204, 113), 1.2, 6, 4.5, 0.3, 5), edge_glow_mat).name = "EdgeGlowFrame"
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
	stripe.emission_energy_multiplier = 0.14
	_box(card, Vector3(0, 31, 7), Vector3(202, 22, 1), _ink)
	_part(card, Vector3(0, 31, 8.15), _geo.quad(Vector2(199, 16)), stripe)
	var chip_glow_mat: StandardMaterial3D = _finish("cf9c46", 0.45, 0.65, &"brushed")
	chip_glow_mat.emission_enabled = true
	chip_glow_mat.emission = Color("eeac47")
	chip_glow_mat.emission_energy_multiplier = 0.45
	_box(card, Vector3(-69, -17, 7), Vector3(44, 35, 3), chip_glow_mat).name = "ChipCore"
	for side: int in [-1, 1]:
		_box(card, Vector3(-69 + side * 8, -17, 8.8), Vector3(1.6, 34, 0.5), _ink, 0)
		for row: int in [-1, 1]:
			_box(card, Vector3(-69 + side * 15, -17 + row * 6, 8.6), Vector3(14, 1.6, 0.5), _ink, 0)
	_mark_fitted(card, Vector3(27.0, -17.0, 8.0), "VIP +15%", 25.0, 130.0, "ffe398")
	# 卡面斜向高光流光带 + 读卡翡翠金状态灯珠（严格收于卡面内不穿框）
	var shimmer_mat: StandardMaterial3D = _soft_beam_mat(Color("fff1b8"), 0.0)
	# 贴合 199 × 16 mm 防伪箔，不扫过文字、芯片或读卡灯。
	var shimmer: MeshInstance3D = _part(card, Vector3(0.0, 31.0, 8.6), _geo.quad(Vector2(42.0, 15.0)), shimmer_mat)
	shimmer.name = "ShimmerBar"
	shimmer.rotation.z = -0.11
	shimmer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var reader_led_mat: StandardMaterial3D = _lit("4effb5", 0.55)
	var led_dome: MeshInstance3D = _part(card, Vector3(88.0, -42.0, 7.6), _geo.dome(4.2, 2.8, 12, 4), reader_led_mat)
	led_dome.name = "ReaderLed"
	led_dome.rotation.x = PI * 0.5
	root.set_meta("shimmer_mat", shimmer_mat)
	root.set_meta("chip_glow_mat", chip_glow_mat)
	root.set_meta("edge_glow_mat", edge_glow_mat)
	root.set_meta("stripe_mat", stripe)
	root.set_meta("reader_led_mat", reader_led_mat)
	_box(card, Vector3(0, 0, 11.8), Vector3(2.2, 110, 0.4), _lit("8effe5", 2.1), 0).name = "ScanEdge"
	_feedback(root, "+15%", Vector3(0, 181 if display else 90, 34), display)
	_bind_motion(root, display)


func _validator(root: Node3D) -> void:
	var shell: StandardMaterial3D = _finish("303648", 0.68, 0.08, &"polymer")
	_box(root, Vector3(0, 66, -15), Vector3(220, 132, 115), shell, 14)
	_box(root, Vector3(0, 66, 41), Vector3(208, 118, 13), _steel, 6)
	_box(root, Vector3(0, 104, 48), Vector3(94, 31, 5), _gold, 2)
	_mark_fitted(root, Vector3(0, 104, 51.4), "$100", 22.0, 76.0, "201706")
	_box(root, Vector3(0, 55, 48), Vector3(179, 54, 5), _ink)
	_part(root, Vector3(0, 55, 54), _geo.beveled_frame(Vector2(194, 66), Vector2(168, 42), 20, 5), shell)
	var intake_mat: StandardMaterial3D = _lit("45deb0", 0.82)
	_box(root, Vector3(0, 72, 55), Vector3(155, 4.4, 4.2), intake_mat).name = "IntakeLightBar"
	var slot_glow_mat: StandardMaterial3D = _soft_beam_mat(Color("3af2c8"), 0.28)
	var slot_glow: MeshInstance3D = _part(root, Vector3(0, 55, 51.4), _geo.quad(Vector2(158.0, 32.0)), slot_glow_mat)
	slot_glow.name = "SlotInteriorGlow"
	slot_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var uv_scan_mat: StandardMaterial3D = _soft_beam_mat(Color("52ffe0"), 0.0)
	var uv_scan: MeshInstance3D = _part(root, Vector3(0, 55, 71), _geo.quad(Vector2(22.0, 36.0)), uv_scan_mat)
	uv_scan.name = "UvScanBeam"
	uv_scan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var led_l_mat: StandardMaterial3D = _lit("ffbe2e", 0.95)
	var led_r_mat: StandardMaterial3D = _lit("ffbe2e", 0.95)
	for side: int in [-1, 1]:
		_box(root, Vector3(side * 76, 52, 67), Vector3(9, 36, 38), _chrome, 4).rotation.y = side * 0.17
		var roller_pivot: Node3D = _pivot(root, "FeedRollerL" if side < 0 else "FeedRollerR", Vector3(side * 43, 53.4, 62))
		_part(roller_pivot, Vector3.ZERO, _geo.cylinder(7, 33), _steel).rotation.z = PI / 2
		for j: int in range(4):
			_part(roller_pivot, Vector3(side * (-11.0 + j * 7.0), 0, 0), _geo.cylinder(7.5, 3), _ink).rotation.z = PI / 2
		for j: int in range(4):
			var angle: float = PI * 0.5 * j
			_box(roller_pivot, Vector3(0, 7 * cos(angle), 7 * sin(angle)), Vector3(29, 0.6, 1.3), _chrome, 0.1).rotation.x = angle
		var socket: Node3D = _pivot(root, "BeaconL" if side < 0 else "BeaconR", Vector3(side * 67, 132, 5))
		_part(socket, Vector3.UP * 4, _geo.cylinder(19, 9), _brass)
		_band(socket, 7, 18, 4, _gold)
		_part(socket, Vector3.UP * 10, _geo.dome(13, 13), led_l_mat if side < 0 else led_r_mat).name = "GoldLed"
	root.set_meta("intake_mat", intake_mat)
	root.set_meta("slot_glow_mat", slot_glow_mat)
	root.set_meta("uv_scan_mat", uv_scan_mat)
	root.set_meta("led_l_mat", led_l_mat)
	root.set_meta("led_r_mat", led_r_mat)
	var note: Node3D = _pivot(root, "HalfFedNote", Vector3(0, 48, 53))
	note.rotation.x = -1.04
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
	_feedback(root, "+$15", Vector3(0, 158, 94), true)
	_gold_notes(root)
	_bind_motion(root, true)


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

	# 居中醒目「WIN」复古印刷字样（加深投影与克制暖金高光）
	_draw_pixel_text(img, "WIN", Vector2i(85, 62), 5, Color(0.14, 0.01, 0.02, 0.94), 2)
	_draw_pixel_text(img, "WIN", Vector2i(82, 59), 5, Color("edd898"), 2)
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


## 连输加奖保险单 512×640 程序化复古羊皮纸契约纹理（沉稳暖旧羊皮纸防过曝 + 防伪扭索花边 + 宽敞三段深蓝烫金顶栏 + 高对比条款与阶梯表 + 浓郁红印戳 + 手写体签名）。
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
		Vector2(-32, 104.5), Vector2(-43, 105.0), Vector2(-56, 102.5), Vector2(-68, 94.0),
		Vector2(-78, 81.0), Vector2(-84, 63.0), Vector2(-85, 43.0), Vector2(-83, 21.0)
	])
	_part(body, Vector3.ZERO, _swept_xy_strip_mesh(spine_pts, 47.0, 4.8, [&"tape_spine_v1"]), cast_iron)
	var deck_pts: PackedVector2Array = PackedVector2Array([
		Vector2(10, 21.0), Vector2(36, 36.0), Vector2(64, 49.0), Vector2(78, 53.0), Vector2(82, 21.0)
	])
	_part(body, Vector3.ZERO, _swept_xy_strip_mesh(deck_pts, 46.0, 4.6, [&"tape_deck_v1"]), cast_recess)

	# 3) 空心硬纸管芯 + 多层嵌套半透明琥珀胶带卷 + 中心黄铜棘轮卷轴（全部挂载至可真旋转 TapeRollPivot）与滚花镀铬旋钮盖
	var roll_center: Vector3 = Vector3(-36, 70, 0)
	var roll_pivot: Node3D = _pivot(body, "TapeRollPivot", roll_center)
	roll_pivot.scale = Vector3(0.68, 0.68, 1)
	var core_prof: PackedVector2Array = PackedVector2Array([
		Vector2(16.0, -19.2), Vector2(21.8, -19.2), Vector2(21.8, 19.2),
		Vector2(16.0, 19.2), Vector2(16.0, -19.2)
	])
	var core_mesh: MeshInstance3D = _turn(roll_pivot, Vector3.ZERO, core_prof, kraft_core)
	core_mesh.rotation.x = PI * 0.5
	# 硬纸管芯内壁微印刷螺旋暗环
	for oz: float in [-11.0, 0.0, 11.0]:
		var print_band: MeshInstance3D = _turn(roll_pivot, Vector3(0, 0, oz), PackedVector2Array([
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
		var layer_mesh: MeshInstance3D = _turn(roll_pivot, Vector3.ZERO, ring_prof, spec[3] as StandardMaterial3D)
		layer_mesh.rotation.x = PI * 0.5

	# 侧面细微缠绕圈层反光环 + 旋转辨识辐条刻度
	for side: int in [-1, 1]:
		for rr: float in [25.8, 30.2, 34.8, 39.2, 43.4]:
			var seam: MeshInstance3D = _turn(roll_pivot, Vector3(0, 0, float(side) * 19.2), PackedVector2Array([
				Vector2(rr - 0.35, -0.2), Vector2(rr + 0.35, -0.2), Vector2(rr + 0.35, 0.2),
				Vector2(rr - 0.35, 0.2), Vector2(rr - 0.35, -0.2)
			]), tape_seam_ring)
			seam.rotation.x = PI * 0.5
		for sp_i: int in range(4):
			var sa: float = TAU * float(sp_i) / 4.0
			var spoke_mark: MeshInstance3D = _box(
				roll_pivot,
				Vector3(cos(sa) * 32.0, sin(sa) * 32.0, float(side) * 19.4),
				Vector3(18.0, 1.8, 0.5),
				tape_seam_ring,
				0.2
			)
			spoke_mark.rotation.z = sa

	# 中心黄铜棘轮卷轴芯（轴身 + 6 齿棘轮锁止键）+ 两侧滚花镀铬旋钮盖
	var spindle: MeshInstance3D = _part(roll_pivot, Vector3.ZERO, _geo.cylinder(11.0, 66.0), _brass)
	spindle.rotation.x = PI * 0.5
	for k: int in range(6):
		var a: float = TAU * float(k) / 6.0
		var tooth_bar: MeshInstance3D = _box(
			roll_pivot,
			Vector3(cos(a) * 12.8, sin(a) * 12.8, 0.0),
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
	var guide_roller: MeshInstance3D = _turn(body, Vector3(31, 72.5, 0), roller_prof, _chrome)
	guide_roller.rotation.x = PI * 0.5
	for side: int in [-1, 1]:
		var bush: MeshInstance3D = _part(body, Vector3(31, 72.5, float(side) * 24.5), _geo.cylinder(4.8, 3.5), _brass)
		bush.rotation.x = PI * 0.5
		_box(body, Vector3(31, 66, side * 26.5), Vector3(10, 21, 5), _steel, 2)

	# 黑色橡胶防滑压轮
	var pinch_roller: MeshInstance3D = _part(body, Vector3(41, 58.5, 0), _geo.cylinder(5.6, 44.0), rubber_rib)
	pinch_roller.rotation.x = PI * 0.5
	var pinch_axle: MeshInstance3D = _part(body, Vector3(41, 58.5, 0), _geo.cylinder(2.5, 52.0), _steel)
	pinch_axle.rotation.x = PI * 0.5

	# 切刀桥 + 2 颗固定黄铜铆钉 + 13 齿连续 V 形不锈钢锯齿刀片
	# The upper tips (4.4, -0.34) meet the underside of the tape at y=64.125.
	var blade_angle: float = 0.34
	var tip: Vector2 = Vector2(4.4, -0.34).rotated(blade_angle)
	var cutter_bridge: Node3D = _pivot(body, "CutterBridge", Vector3(82 - tip.x, 64.125 - tip.y, 0))
	cutter_bridge.rotation.z = blade_angle
	_box(cutter_bridge, Vector3(-5, -3.3, 0), Vector3(12, 5, 46), _steel, 1.4)
	_part(cutter_bridge, Vector3.ZERO, _serrated_blade_mesh(40, 13, 8.5, 4.4, 1.5), stainless).name = "FixedBlade"
	for rz: float in [-12.5, 12.5]:
		_part(cutter_bridge, Vector3(-6, 0.75, rz), _geo.dome(2.4, 1.4, 12, 4), _brass)

	# Internal common tangent to the spool and guide, then horizontal to the teeth.
	var span: Vector2 = Vector2(67, 2.5)
	var radius: float = 45.5 * 0.68 + 0.375
	var tangent: float = asin((radius + 8.0) / span.length()) - span.angle()
	var tape_path: PackedVector2Array = PackedVector2Array()
	tape_path.append(Vector2(-36, 70) + Vector2(sin(tangent), cos(tangent)) * radius)
	for i: int in range(13):
		var angle: float = tangent * (1.0 - i / 12.0)
		tape_path.append(Vector2(31, 72.5) - Vector2(sin(angle), cos(angle)) * 8.0)
	tape_path.append(Vector2(82, 64.5))
	_part(body, Vector3.ZERO, _swept_xy_strip_mesh(tape_path, 36.2, 0.75, [&"tape_feed"]), tape_strip_mat).name = "FeedStrip"
	var patch: Node3D = _pivot(body, "PatchCarrier", Vector3(82, 64.5, 0))
	_box(patch, Vector3(22, 0, 0), Vector3(44, 0.75, 36.2), tape_strip_mat.duplicate() as StandardMaterial3D, 0).name = "ClearTail"
	var sticker: MeshInstance3D = _part(patch, Vector3(24, 0.52, 0), _geo.quad(Vector2(37, 27)), sticker_mat)
	sticker.name = "CounterfeitPatch"
	sticker.rotation.x = -PI / 2
	_feedback(root, "$12", Vector3.ZERO, display)
	# 出带口脉冲金光条 + 不锈钢切刀微光（供货架悬停与实机改判动态驱动）
	var dispense_glow_mat: StandardMaterial3D = _lit("ffd24c", 0.32)
	var dispense_bar: MeshInstance3D = _box(body, Vector3(57.0, 58.0, 0.0), Vector3(14.0, 1.5, 36.0), dispense_glow_mat, 0.4)
	dispense_bar.name = "DispenseLightBar"
	stainless.emission_enabled = true
	stainless.emission = Color("bce8ff")
	stainless.emission_energy_multiplier = 0.08
	root.set_meta("tape_deep_mat", tape_deep)
	root.set_meta("tape_mid_mat", tape_mid)
	root.set_meta("tape_outer_mat", tape_outer)
	root.set_meta("tape_strip_mat", tape_strip_mat)
	root.set_meta("sticker_mat", sticker_mat)
	root.set_meta("dispense_glow_mat", dispense_glow_mat)
	root.set_meta("blade_mat", stainless)
	_bind_motion(root, display)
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


func _build_magnet_chip(parent: Node3D, chip_name: String, pos: Vector3, rot: Vector3, chip_face_mat: StandardMaterial3D, tier: int = 1) -> Node3D:
	var coin: Node3D = _pivot(parent, chip_name, pos)
	coin.set_meta("pole_offset", pos)
	coin.set_meta("pole_rot", rot)
	coin.rotation = rot
	# 厚实镀金筹码主体（双层凹槽车削轮廓）
	var chip_rim_mat: StandardMaterial3D = _gold.duplicate() as StandardMaterial3D
	if tier >= 2:
		chip_rim_mat.emission_enabled = true
		chip_rim_mat.emission = Color("ffcb47")
		chip_rim_mat.emission_energy_multiplier = 0.35
	_turn(coin, Vector3.ZERO, PackedVector2Array([
		Vector2(0.0, -2.1), Vector2(12.2, -2.1), Vector2(12.8, -2.6), Vector2(15.0, -2.6),
		Vector2(15.8, -1.7), Vector2(15.8, 1.7), Vector2(15.0, 2.6), Vector2(12.8, 2.6),
		Vector2(12.2, 2.1), Vector2(0.0, 2.1)
	]), chip_rim_mat)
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
	coin.set_meta("chip_rim_mat", chip_rim_mat)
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

	# Use the top cap plane for contact. Both chips stay above the windings.
	var chip: Node3D = _build_magnet_chip(magnet, "GoldChip0", Vector3(38, 153.2, 0), Vector3.ZERO, chip_face_mat, tier)
	var grey: StandardMaterial3D = _finish("676b77", 0.69, 0.2)
	grey.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var reject: Node3D = _pivot(magnet, "RejectedChip", Vector3(-38, 174, 30))
	_part(reject, Vector3.ZERO, _geo.cylinder(15.8, 5.2), grey)
	var grey_face: StandardMaterial3D = chip_face_mat.duplicate() as StandardMaterial3D
	grey_face.albedo_color = Color("525767")
	grey_face.albedo_texture = null
	grey_face.metallic = 0.08
	grey_face.roughness = 0.81
	grey_face.metallic_specular = 0.06
	grey_face.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	reject.set_meta("edge", grey)
	reject.set_meta("face", grey_face)
	var low_mark: Label3D = _mark_fitted(reject, Vector3.UP * 3, "1", 16, 12, "adb3bf")
	low_mark.name = "LowValue"
	low_mark.rotation.x = -PI / 2
	_part(reject, Vector3.UP * 2.7, _flat_disc_mesh(14), grey_face)
	_feedback(magnet, "", Vector3(38, 150.6, 16), display, spark_mat)
	var field_ring: MeshInstance3D = _part(magnet, Vector3(0, 138, 21), _geo.quad(Vector2(100, 73)), _radial_glow_mat(Color("73f9ff"), 0, true))
	field_ring.name = "FieldPulse"
	field_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	copper.emission_enabled = true
	copper.emission = Color("ffb237")
	root.set_meta("copper", copper)

	# 4) 极间青蓝/紫金弧形磁力线（Lv1 双弧、Lv2 三密弧 + 紫铜鎏金线圈增亮 + 过载指示微灯珠）
	var field_secondary: StandardMaterial3D = _lit("b86bff" if tier >= 2 else "4df2ff", 0.96 if tier >= 2 else 0.45)
	field_secondary.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	field_secondary.albedo_color = Color(0.75, 0.45, 1.0, 0.68) if tier >= 2 else Color(0.32, 0.92, 1.0, 0.34)
	var arc_upper: PackedVector3Array = PackedVector3Array()
	var arc_front: PackedVector3Array = PackedVector3Array()
	var arc_back: PackedVector3Array = PackedVector3Array()
	for i: int in range(19):
		var t: float = float(i) / 18.0
		var u: float = t * 2.0 - 1.0
		var arch: float = 1.0 - u * u
		var ax: float = lerpf(-24.8, 24.8, t)
		arc_upper.append(Vector3(ax, 134.0 + arch * (19.0 if tier >= 2 else 14.0), sin(t * PI) * 2.5))
		arc_front.append(Vector3(ax, 128.0 + arch * (12.5 if tier >= 2 else 9.0), arch * (14.5 if tier >= 2 else 10.5)))
		arc_back.append(Vector3(ax, 129.0 + arch * 11.5, -arch * 14.5))
	var arc_nodes: Array[Node3D] = []
	var a0: MeshInstance3D = _part(magnet, Vector3.ZERO, _geo.tube(arc_upper, 1.15 if tier >= 2 else 0.88), field_cyan)
	a0.name = "FieldArc0"
	arc_nodes.append(a0)
	var a1: MeshInstance3D = _part(magnet, Vector3.ZERO, _geo.tube(arc_front, 0.88 if tier >= 2 else 0.65), field_secondary)
	a1.name = "FieldArc1"
	arc_nodes.append(a1)
	if tier >= 2:
		var a2: MeshInstance3D = _part(magnet, Vector3.ZERO, _geo.tube(arc_back, 0.84), field_cyan)
		a2.name = "FieldArc2"
		arc_nodes.append(a2)
		# 内拱底端微型过载指示微灯珠（黄铜微灯座 + 青金发光微灯罩）
		var led_mount: Node3D = _pivot(magnet, "OverloadBeacon", Vector3(0, 25.5, 0))
		_part(led_mount, Vector3(0, 2.0, 0), _geo.cylinder(5.6, 4.0), _brass)
		_band(led_mount, 3.8, 5.8, 1.4, _gold)
		_part(led_mount, Vector3(0, 4.4, 0), _geo.dome(3.8, 3.4, 14, 5), overload_led).name = "OverloadDome"
	root.set_meta("tier", tier)
	root.set_meta("field_cyan_mat", field_cyan)
	root.set_meta("field_secondary_mat", field_secondary)
	root.set_meta("spark_mat", spark_mat)
	root.set_meta("coil_glow_mat", copper_gold)
	root.set_meta("overload_led_mat", overload_led)
	root.set_meta("arc_nodes", arc_nodes)
	root.set_meta("chip_nodes", [chip, reject])
	_bind_motion(root, display)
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

	var sheet_mat: StandardMaterial3D = _matte_paper("e3ded5", 1.0, 0.0)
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
			Vector2(43.0, 13.6), Vector2(42.5, 17.8)
		])
		var claw: MeshInstance3D = _part(root, Vector3(sx * 44.0, 0.0, 0.0), _swept_xy_strip_mesh(claw_pts, 11.0, 3.2, [&"policy_claw_v2"]), _gold)
		claw.rotation.y = -PI * 0.5
		_part(root, Vector3(sx * 44.0, 17.8, 42.8), _geo.dome(2.0, 1.4, 12, 4), _gold).rotation.x = PI * 0.5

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
	var board: Node3D = _pivot(root, "ContractBoard", Vector3(0, 104.0, 12.0))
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
	_mark_fitted(board, Vector3(0, 54.8, 6.4), "连输加奖保单", 12.2, 93.0, "f5d88a")

	# 2b) 外框状态发光细边 + 10 格连输倍率刻度灯条 + 纸面金线扫光片（零穿框）
	var frame_glow_mat: StandardMaterial3D = _lit("6498cc", 0.22)
	var frame_trim: MeshInstance3D = _part(board, Vector3(0, 0, 5.65), _geo.beveled_frame(Vector2(142.0, 166.0), Vector2(138.4, 162.4), 1.6, 0.7), frame_glow_mat)
	frame_trim.name = "FrameGlowTrim"
	var tier_tick_mats: Array[StandardMaterial3D] = []
	for ti: int in range(10):
		var tmat: StandardMaterial3D = _lit("4c6888", 0.15)
		var tx: float = -54.0 + float(ti) * 12.0
		var tick: MeshInstance3D = _box(board, Vector3(tx, -76.5, 6.25), Vector3(8.4, 3.4, 1.4), tmat, 0.4)
		tick.name = "TierTick%d" % ti
		tier_tick_mats.append(tmat)
	var sweep_mat: StandardMaterial3D = _soft_beam_mat(Color("ffe898"), 0.0)
	# Sweep in front of the embossed wax and frame.
	var sweep_beam: MeshInstance3D = _part(board, Vector3(0, 0, 16), _geo.quad(Vector2(26, 156)), sweep_mat)
	sweep_beam.name = "PolicySweepBeam"
	sweep_beam.rotation.z = -0.025
	sweep_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 3) 立体多波瓣暗红火漆印章 + 收敛燕尾金丝带（全部安全垂落于画框内沿之上，绝不跨越底框）
	var seal: Node3D = _pivot(board, "WaxSeal", Vector3(36.0, -39.0, 5.8))
	var rib_l: MeshInstance3D = _part(seal, Vector3(-5.0, -5.0, -0.3), _swallowtail_ribbon_mesh(9.0, 26.0, 5.5, -0.7), silk_gold)
	rib_l.rotation.z = -0.14
	var rib_r: MeshInstance3D = _part(seal, Vector3(5.0, -5.0, -0.1), _swallowtail_ribbon_mesh(9.0, 28.0, 6.0, 0.7), silk_gold)
	rib_r.rotation.z = 0.16

	# 火漆警示外圈发光光环（随倍率增亮与加快脉动）
	var wax_halo_mat: StandardMaterial3D = _radial_glow_mat(Color("ff5533"), 0.0, true)
	var wax_halo: MeshInstance3D = _part(seal, Vector3(0, 0, 1.8), _geo.quad(Vector2(48.0, 48.0)), wax_halo_mat)
	wax_halo.name = "WaxSealHalo"
	wax_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 多波瓣不规则熔蜡滴落外缘火漆章（开启可控自发光以支持高倍率炽红脉冲）
	wax_red.emission_enabled = true
	wax_red.emission = Color("d81e2c")
	wax_red.emission_energy_multiplier = 0.05
	_part(seal, Vector3.ZERO, _wax_seal_mesh(17.5, 5.8, 2.7), wax_red)
	# 中心下凹处嵌立体黄铜盾形浮雕徽记与 Fit-to-Box 居中「保」字
	var shield_poly: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, 8.8), Vector2(7.2, 6.8), Vector2(6.8, 0.4),
		Vector2(4.2, -5.4), Vector2(0.0, -8.5), Vector2(-4.2, -5.4),
		Vector2(-6.8, 0.4), Vector2(-7.2, 6.8)
	])
	_part(seal, Vector3(0, 0, 3.4), _beveled_extrude_mesh(shield_poly, 2.0, 0.55, [&"policy_shield_v2"]), wax_emblem)
	_mark_fitted(seal, Vector3(0, 0.0, 4.9), "保", 9.6, 10.4, "4a0710")
	root.set_meta("frame_glow_mat", frame_glow_mat)
	root.set_meta("tier_tick_mats", tier_tick_mats)
	root.set_meta("sweep_mat", sweep_mat)
	root.set_meta("wax_red_mat", wax_red)
	root.set_meta("wax_emblem_mat", wax_emblem)
	root.set_meta("wax_halo_mat", wax_halo_mat)
	_feedback(root, "+100%", Vector3(32, 81, 56), true)
	_bind_motion(root, true)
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
	# 底座能量流光内环 + 绒面柔和发光晕（挂于根节点与 DicePair 同级，严格保持 DicePair 仅含 2 枚骰子）
	var tray_glow_mat: StandardMaterial3D = _lit("ffbe42", 0.65)
	var tray_ring: MeshInstance3D = _wire_ring(root, Vector3(0, 14.8, 0), 71.8, 1.5, tray_glow_mat, 36)
	tray_ring.name = "TrayGlowRing"
	tray_ring.rotation.x = PI * 0.5
	var tray_aura_mat: StandardMaterial3D = _radial_glow_mat(Color("ffbe42"), 0.14, true)
	var tray_aura: MeshInstance3D = _part(root, Vector3.UP * 10.95, _flat_disc_mesh(67.5, 36), tray_aura_mat)
	tray_aura.name = "TrayAuraDisc"
	tray_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 2) 两枚真圆角球切、凹坑镶嵌发光点数的黑曜石拉丝金属赌场骰子（精准力学接触，零穿模零悬空）
	var dice_group: Node3D = _pivot(root, "DicePair", Vector3.ZERO)
	var edge: float = 44.0
	var bevel: float = 5.8
	var velvet_y: float = 10.5

	# 骰子 1：自然平放微转，顶面展示华丽 6 点，正面朝镜头展示带红心的 5 点
	var die1_pos: Vector3 = Vector3(-26.5, velvet_y + edge * 0.5, 14.5)
	var die1_rot: Vector3 = Vector3(0.0, 0.36, 0.0)
	var die1: Node3D = _build_casino_die(
		dice_group,
		die1_pos,
		die1_rot,
		edge,
		bevel,
		obsidian,
		pip_gold,
		pip_crimson
	)
	die1.name = "Die1"
	die1.set_meta("rest_pos", die1_pos)
	die1.set_meta("rest_rot", die1_rot)

	# 骰子 2：精准计算最低球角贴合绒面，猩红 1 点与金 4 / 3 点错落朝向镜头，与骰子 1 保持安全零穿模间隙
	var die2_rot: Vector3 = Vector3(2.04, -0.56, 0.28)
	var b2: Basis = Basis.from_euler(die2_rot)
	var core_h: float = edge * 0.5 - bevel
	var min_dy: float = (absf(b2.x.y) + absf(b2.y.y) + absf(b2.z.y)) * core_h + bevel
	var die2_pos: Vector3 = Vector3(25.0, velvet_y + min_dy, -13.5)
	var die2: Node3D = _build_casino_die(
		dice_group,
		die2_pos,
		die2_rot,
		edge,
		bevel,
		obsidian,
		pip_gold,
		pip_crimson
	)
	die2.name = "Die2"
	die2.set_meta("rest_pos", die2_pos)
	die2.set_meta("rest_rot", die2_rot)
	root.set_meta("pip_gold_mat", pip_gold)
	root.set_meta("pip_crimson_mat", pip_crimson)
	root.set_meta("tray_glow_mat", tray_glow_mat)
	root.set_meta("tray_aura_mat", tray_aura_mat)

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

# 机台和货架复用毫米制高精度工业零件。原点位于底座下表面 (y = 0)，+Z 朝向玩家。
var _navy: StandardMaterial3D = _finish("173154", 0.34, 0.48, &"brushed")
var _gunmetal: StandardMaterial3D = _finish("2d3444", 0.38, 0.56, &"brushed")
var _copper: StandardMaterial3D = _finish("d86b35", 0.25, 0.68, &"brushed")
var _dark_brass: StandardMaterial3D = _finish("9b6729", 0.40, 0.60, &"brushed")
var _ruby_gem: StandardMaterial3D = _finish("d91a38", 0.10, 0.22)
var _amber_gem: StandardMaterial3D = _finish("ff9e1b", 0.12, 0.20)
var _ceramic: StandardMaterial3D = _finish("dce2ea", 0.22, 0.08)


func _disk(root: Node3D, pos: Vector3, radius: float, depth: float, mat: StandardMaterial3D) -> MeshInstance3D:
	var disk: MeshInstance3D = _part(root, pos, _geo.cylinder(radius, depth), mat)
	disk.rotation.x = PI * 0.5
	return disk


func _hex_bolt_mm(root: Node3D, pos: Vector3, radius: float, depth: float, axis: Vector3 = Vector3.BACK) -> void:
	var n: Vector3 = axis.normalized()
	var head: MeshInstance3D = _part(root, pos, _geo.hex_prism(radius, depth), _chrome)
	head.quaternion = Quaternion(Vector3.UP, n)


func _wire_ring(root: Node3D, center: Vector3, radius: float, gauge: float, mat: StandardMaterial3D, segs: int = 32) -> MeshInstance3D:
	var path: PackedVector3Array = PackedVector3Array()
	for i: int in range(segs + 1):
		var a: float = TAU * float(i) / float(segs)
		path.append(Vector3(cos(a), sin(a), 0.0) * radius)
	return _part(root, center, _geo.tube(path, gauge), mat)


func _flange_bolts(root: Node3D, center: Vector3, radius: float, count: int = 8, bolt_r: float = 4.6) -> void:
	for i: int in range(count):
		var a: float = TAU * float(i) / float(count)
		var p: Vector3 = center + Vector3(cos(a) * radius, sin(a) * radius, 0.0)
		_hex_bolt_mm(root, p, bolt_r, 5.5, Vector3.BACK)


## 1) 涡轮加速马达（多段铸造蜗壳 + 16 片放射散热鳍片 + 保护网罩 + 10 叶黄铜叶轮 + 双弯铜排气管 + 机械增压表 + 护罩拨片开关）
func _build_slot_turbo_motor(root: Node3D) -> void:
	var heat_glow: StandardMaterial3D = _lit("ff5b1c", 0.35)
	var exhaust_glow_l: StandardMaterial3D = _lit("ff7a24", 0.22)
	var exhaust_glow_r: StandardMaterial3D = _lit("ff7a24", 0.22)
	var glass_dome: StandardMaterial3D = _finish("c8ecff", 0.06, 0.10)
	glass_dome.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_dome.albedo_color.a = 0.24
	glass_dome.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	# A) 重型阶梯铸造底座与前面板开关护座 (y = 0..64)
	_box(root, Vector3(0.0, 8.0, 0.0), Vector3(204.0, 16.0, 118.0), _gunmetal, 4.0)
	_box(root, Vector3(0.0, 17.0, 0.0), Vector3(196.0, 4.0, 110.0), _brass, 1.5)
	_box(root, Vector3(0.0, 40.0, -4.0), Vector3(186.0, 46.0, 96.0), _navy, 7.0)
	for sx: float in [-86.0, 86.0]:
		for sz: float in [-44.0, 44.0]:
			_hex_bolt_mm(root, Vector3(sx, 18.0, sz), 5.0, 5.0, Vector3.UP)
	# 正面拨片开关底框、两侧防护护栏与机械拨柄
	_box(root, Vector3(0.0, 40.0, 46.0), Vector3(156.0, 34.0, 10.0), _brass, 3.0)
	_box(root, Vector3(0.0, 40.0, 49.0), Vector3(144.0, 26.0, 6.0), _ink, 2.0)
	var toggle_pivot: Node3D = _pivot(root, "TogglePivot", Vector3(44.0, 40.0, 52.0))
	toggle_pivot.rotation.z = -0.45
	_disk(toggle_pivot, Vector3(0.0, 0.0, 2.0), 11.0, 7.0, _brass)
	_part(toggle_pivot, Vector3(0.0, 12.0, 7.0), _geo.cylinder(4.2, 24.0), _chrome)
	_part(toggle_pivot, Vector3(0.0, 24.0, 7.0), _geo.dome(6.8, 7.2, 16, 6), _gold)
	for gx: float in [24.0, 64.0]:
		_box(root, Vector3(gx, 40.0, 56.0), Vector3(4.5, 28.0, 14.0), _steel, 1.2)
	_mark_fitted(root, Vector3(-24.0, 40.0, 53.5), "FAST", 16.0, 76.0, "ffe69c").name = "ModeTag"

	# B) 多段铸造涡轮蜗壳主机（后段散热缸体 + 中段加强筋法兰 + 前段涡流进气喇叭口）
	var cy: float = 158.0
	_disk(root, Vector3(0.0, cy, -18.0), 86.0, 84.0, _gunmetal)
	# 14 片放射状散热鳍片 + 内圈热红发光芯
	var fin_core: MeshInstance3D = _disk(root, Vector3(0.0, cy, -14.0), 88.5, 58.0, heat_glow)
	fin_core.name = "HeatFinGlow"
	for i: int in range(14):
		var ang: float = TAU * float(i) / 14.0
		var fin: Node3D = _pivot(root, "CoolingFin%d" % i, Vector3(0.0, cy, -14.0))
		fin.rotation.z = ang
		_box(fin, Vector3(0.0, 94.0, 0.0), Vector3(5.2, 22.0, 68.0), _steel, 1.2)
	# 蜗壳外圈加强筋与螺栓法兰
	for z_rib: float in [-42.0, -14.0, 14.0]:
		_disk(root, Vector3(0.0, cy, z_rib), 96.0, 7.0, _dark_brass)
	_disk(root, Vector3(0.0, cy, 34.0), 102.0, 22.0, _navy)
	_disk(root, Vector3(0.0, cy, 46.0), 104.0, 10.0, _brass)
	_flange_bolts(root, Vector3(0.0, cy, 52.5), 95.0, 10, 4.5)
	# 蜗壳外缘偏心涡流蜗室（左上出风蜗耳）
	_box(root, Vector3(-62.0, cy + 56.0, 20.0), Vector3(52.0, 44.0, 56.0), _gunmetal, 10.0)
	_box(root, Vector3(-62.0, cy + 56.0, 46.0), Vector3(44.0, 36.0, 10.0), _brass, 4.0)
	# 进气深腔与黄铜内斜口
	_disk(root, Vector3(0.0, cy, 54.0), 86.0, 16.0, _gold)
	_disk(root, Vector3(0.0, cy, 62.0), 79.0, 12.0, _steel)
	_disk(root, Vector3(0.0, cy, 66.0), 74.0, 8.0, _ink)

	# C) 10 片倾角黄铜/紫铜涡轮叶轮 + 车削中心锥帽
	var rotor: Node3D = _pivot(root, "Impeller", Vector3(0.0, cy, 74.0))
	var tip_paint: StandardMaterial3D = _lit("f4ac42", 0.48)
	var index_paint: StandardMaterial3D = _lit("fff1b0", 0.80)
	for i: int in range(10):
		var spoke: Node3D = _pivot(rotor, "Blade%d" % i, Vector3.ZERO)
		spoke.rotation.z = TAU * float(i) / 10.0
		var fin_b: MeshInstance3D = _box(spoke, Vector3(0.0, 44.0, 0.0), Vector3(22.0, 54.0, 5.5), _gold if i % 2 == 0 else _copper, 2.0)
		fin_b.rotation.z = 0.34
		fin_b.rotation.y = 0.40
		# A single pale balance mark makes the direction legible through the grille.
		_box(fin_b, Vector3(0, 20, 2.9), Vector3(19, 8, 1.2), index_paint if i == 0 else tip_paint, 0.5)
	var cone_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(24.0, 0.0), Vector2(23.0, 6.0),
		Vector2(17.0, 15.0), Vector2(9.0, 21.0), Vector2(0.0, 23.0)
	])
	var cone: MeshInstance3D = _turn(rotor, Vector3(0.0, 0.0, 0.0), cone_prof, _brass)
	cone.rotation.x = PI * 0.5
	_disk(rotor, Vector3(0.0, 0.0, 21.0), 9.0, 5.0, _lit("ff6b26", 0.72))

	# D) 前部多层精密金属保护网罩
	for r_wire: float in [28.0, 50.0, 72.0]:
		_wire_ring(root, Vector3(0.0, cy, 94.0), r_wire, 2.0, _chrome, 28)
	for i: int in range(6):
		var strut: Node3D = _pivot(root, "GrilleStrut%d" % i, Vector3(0.0, cy, 92.0))
		strut.rotation.z = TAU * float(i) / 6.0
		_box(strut, Vector3(0.0, 50.0, 0.0), Vector3(4.0, 52.0, 4.0), _steel, 1.0)
		_box(strut, Vector3(0.0, 79.0, -14.0), Vector3(7.0, 7.0, 30.0), _brass, 1.5)

	# E) 双弯金属排气管（配铜箍接头与尾端发光喷口）
	for side: int in [-1, 1]:
		var sf: float = float(side)
		var pipe: PackedVector3Array = PackedVector3Array([
			Vector3(sf * 76.0, 64.0, 30.0),
			Vector3(sf * 108.0, 80.0, 30.0),
			Vector3(sf * 124.0, 112.0, 20.0),
			Vector3(sf * 124.0, 208.0, 20.0),
			Vector3(sf * 108.0, 234.0, 26.0),
			Vector3(sf * 86.0, 240.0, 34.0),
		])
		_part(root, Vector3.ZERO, _geo.tube(pipe, 8.5), _copper)
		for y_c: float in [116.0, 160.0, 202.0]:
			_part(root, Vector3(sf * 124.0, y_c, 20.0), _geo.cylinder(12.0, 11.0), _brass)
			_part(root, Vector3(sf * 124.0, y_c, 20.0), _geo.cylinder(13.2, 4.0), _chrome)
		# 排气管顶部斜切热焰喷口
		var tip_mat: StandardMaterial3D = exhaust_glow_l if side < 0 else exhaust_glow_r
		var tip_m: MeshInstance3D = _part(root, Vector3(sf * 84.0, 240.0, 34.0), _geo.cylinder(9.6, 12.0), tip_mat)
		tip_m.rotation.z = sf * PI * 0.42
		tip_m.name = "ExhaustTipL" if side < 0 else "ExhaustTipR"

	# F) 右肩部机械增压压力表（车削黄铜表壳 + 刻度盘 + 红区弧线 + 动态指针 + 透明弧面玻璃罩）
	var gauge: Node3D = _pivot(root, "BoostGauge", Vector3(72.0, 248.0, 56.0))
	_part(gauge, Vector3(0.0, -28.0, -8.0), _geo.cylinder(7.0, 32.0), _brass)
	_disk(gauge, Vector3(0.0, 0.0, -6.0), 34.0, 20.0, _brass)
	_disk(gauge, Vector3(0.0, 0.0, 5.0), 31.0, 6.0, _gold)
	_disk(gauge, Vector3(0.0, 0.0, 7.5), 27.5, 2.5, _ink)
	for ti: int in range(9):
		var a_tick: float = lerpf(2.15, -2.15, float(ti) / 8.0)
		var is_red: bool = ti >= 6
		var tick_mat: StandardMaterial3D = _lit("ff3850", 0.75) if is_red else _chrome
		var tp: Vector3 = Vector3(sin(a_tick) * 21.0, cos(a_tick) * 21.0, 9.6)
		var tk: MeshInstance3D = _box(gauge, tp, Vector3(2.4, 6.2, 1.2), tick_mat, 0.3)
		tk.rotation.z = -a_tick
	var needle: Node3D = _pivot(gauge, "GaugeNeedle", Vector3(0.0, 0.0, 10.6))
	needle.rotation.z = 1.65
	_box(needle, Vector3(0.0, 9.5, 0.0), Vector3(2.6, 20.0, 1.4), _lit("ff3b4e", 0.90), 0.4)
	_disk(needle, Vector3(0.0, 0.0, 1.0), 4.6, 2.4, _gold)
	var g_dome: MeshInstance3D = _part(gauge, Vector3(0.0, 0.0, 8.5), _geo.dome(29.0, 9.0, 24, 6), glass_dome)
	g_dome.rotation.x = PI * 0.5


## 2) 配重铅芯拉杆（精雕滚花黄铜配重鼓 + 端盖铆钉与刻度环 + 双节阶梯镀铬加强杆 + 红宝石/琥珀镶嵌拉丝金配重球头 + 3X WILD 浮雕铭牌）
func _build_slot_weighted_lever(root: Node3D) -> void:
	var ruby_lit: StandardMaterial3D = _ruby_gem.duplicate() as StandardMaterial3D
	ruby_lit.emission_enabled = true
	ruby_lit.emission = Color("ff2848")
	ruby_lit.emission_energy_multiplier = 0.52
	var gold_ring_mat: StandardMaterial3D = _lit("ffcf52", 0.92)
	gold_ring_mat.metallic = 0.72
	gold_ring_mat.roughness = 0.22

	# A) 重型斜角底座 + 3X WILD 浮雕铭牌座
	_box(root, Vector3(0.0, 12.0, 0.0), Vector3(194.0, 24.0, 124.0), _gunmetal, 5.0)
	_box(root, Vector3(0.0, 25.0, 0.0), Vector3(186.0, 4.0, 116.0), _brass, 1.5)
	_box(root, Vector3(50.0, 56.0, 4.0), Vector3(82.0, 62.0, 96.0), _navy, 7.0)
	_box(root, Vector3(50.0, 56.0, 53.0), Vector3(76.0, 48.0, 7.0), _gold, 2.5)
	_box(root, Vector3(50.0, 56.0, 56.0), Vector3(68.0, 40.0, 4.0), _ink, 1.5)
	for rx: float in [20.0, 80.0]:
		for ry: float in [40.0, 72.0]:
			_part(root, Vector3(rx, ry, 58.2), _geo.dome(2.4, 1.6, 10, 3), _gold).rotation.x = PI * 0.5
	_mark_fitted(root, Vector3(50.0, 62.0, 59.0), "3X", 24.0, 58.0, "ffe89c")
	_mark_fitted(root, Vector3(50.0, 44.0, 59.0), "WILD", 13.0, 58.0, "ffbe42")

	# B) 精雕滚花黄铜重型配重鼓（带 18 道滚花齿、刻度环、端盖 8 枚铆钉与阻尼底座护罩）
	var drum_c: Vector3 = Vector3(-34.0, 66.0, 6.0)
	_disk(root, drum_c + Vector3(0.0, 0.0, -14.0), 56.0, 86.0, _gunmetal)
	var drum_rotor: Node3D = _pivot(root, "DrumRotor", drum_c + Vector3(0.0, 0.0, 36.0))
	_disk(drum_rotor, Vector3(0.0, 0.0, 0.0), 52.0, 36.0, _brass)
	_disk(drum_rotor, Vector3(0.0, 0.0, 20.0), 47.0, 8.0, _gold)
	_disk(drum_rotor, Vector3(0.0, 0.0, 25.0), 36.0, 6.0, _gunmetal)
	_disk(drum_rotor, Vector3(0.0, 0.0, 29.0), 17.0, 7.0, _gold)
	for i: int in range(18):
		var ka: float = TAU * float(i) / 18.0
		var knurl: MeshInstance3D = _box(drum_rotor, Vector3(cos(ka) * 52.5, sin(ka) * 52.5, 0.0), Vector3(4.2, 6.5, 32.0), _dark_brass, 0.8)
		knurl.rotation.z = ka
	_flange_bolts(drum_rotor, Vector3(0.0, 0.0, 26.5), 41.0, 8, 3.8)
	# 外圈 7 刻度指示弧
	for ti: int in range(7):
		var ta: float = lerpf(-0.95, 0.95, float(ti) / 6.0)
		var tp: Vector3 = drum_c + Vector3(sin(ta) * 57.5, cos(ta) * 57.5, 38.0)
		var tk: MeshInstance3D = _box(root, tp, Vector3(2.8, 7.0, 3.0), _gold, 0.5)
		tk.rotation.z = -ta

	# C) 双节阶梯镀铬加强连杆 + 阻尼套环 + 多面切割红宝石/琥珀镶嵌拉丝金重球头
	var arm: Node3D = _pivot(root, "WeightedArm", drum_c)
	arm.rotation.z = -0.34
	# 下段粗钢连杆 + 上段阶梯镀铬细杆
	_part(arm, Vector3(0.0, 56.0, 0.0), _geo.cylinder(17.5, 108.0), _chrome)
	_part(arm, Vector3(0.0, 128.0, 0.0), _geo.cylinder(13.0, 64.0), _chrome)
	# 铅芯阻尼环叠层（黄铜 / 橡胶阻尼 / 镀铬阶梯套）
	for j: int in range(6):
		var ry: float = 64.0 + float(j) * 10.5
		_part(arm, Vector3(0.0, ry, 0.0), _geo.cylinder(25.5 if j % 2 == 0 else 22.0, 7.5), _brass if j % 2 == 0 else _ink)
	_part(arm, Vector3(0.0, 44.0, 0.0), _geo.cylinder(22.0, 12.0), _gold)
	_part(arm, Vector3(0.0, 134.0, 0.0), _geo.cylinder(20.0, 11.0), _gold)
	# 球头车削底托杯
	var cup_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(18.0, 0.0), Vector2(22.0, 8.0),
		Vector2(36.0, 20.0), Vector2(41.0, 30.0), Vector2(36.0, 32.0), Vector2(0.0, 14.0)
	])
	_turn(arm, Vector3(0.0, 144.0, 0.0), cup_prof, _gold)
	# 多面切割红宝石主球 + 顶部琥珀冠面 + 发光鎏金赤道环
	var gem_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, -34.0), Vector2(22.0, -29.0), Vector2(37.0, -14.0),
		Vector2(41.0, 0.0), Vector2(36.0, 18.0), Vector2(21.0, 34.0), Vector2(0.0, 39.0)
	])
	var gem_mesh: ArrayMesh = _geo.lathe(gem_prof, 12)
	_part(arm, Vector3(0.0, 182.0, 0.0), gem_mesh, ruby_lit).name = "GemKnob"
	var crown_gem: MeshInstance3D = _part(arm, Vector3(0.0, 217.0, 0.0), _geo.dome(17.0, 7.5, 12, 4), _amber_gem)
	crown_gem.name = "GemCrown"
	var gold_ring: MeshInstance3D = _part(arm, Vector3(0.0, 182.0, 0.0), _geo.cylinder(42.8, 7.5), gold_ring_mat)
	gold_ring.name = "GoldRing"
	for gi: int in range(8):
		var ga: float = TAU * float(gi) / 8.0
		_part(arm, Vector3(cos(ga) * 42.5, 182.0, sin(ga) * 42.5), _geo.dome(3.4, 2.6, 10, 4), _gold)


## 3) 磁力滚轴刹车共用组件：锻钢 C 型支架 + 多层紫铜电磁线圈 + 青色导轨发光柱 + 精密齿状磁靴
func build_coil(root: Node3D, side_sign: int = 1) -> void:
	var sf: float = float(side_sign)
	var flux_mat: StandardMaterial3D = _lit("38f0ff", 0.85)
	var shoe_glow: StandardMaterial3D = _lit("4df7ff", 0.72)

	# 锻钢 C 型安装背板与滑轨支架（带上下螺栓耳）
	_box(root, Vector3(0.0, 0.0, -6.0), Vector3(54.0, 246.0, 28.0), _gunmetal, 5.0)
	_box(root, Vector3(0.0, 0.0, 8.0), Vector3(44.0, 224.0, 12.0), _navy, 4.0)
	for sy: float in [-112.0, 112.0]:
		_box(root, Vector3(0.0, sy, 14.0), Vector3(58.0, 28.0, 46.0), _brass, 4.0)
		_hex_bolt_mm(root, Vector3(-16.0, sy, 38.0), 4.6, 5.0, Vector3.BACK)
		_hex_bolt_mm(root, Vector3(16.0, sy, 38.0), 4.6, 5.0, Vector3.BACK)
		# 黄铜接线柱与螺母
		_part(root, Vector3(sf * 28.0, sy, 22.0), _geo.cylinder(6.5, 14.0), _gold).rotation.z = PI * 0.5

	# 铁芯与 15 层紧密紫铜电磁绕组（含暗绝缘槽）
	_part(root, Vector3(0.0, 0.0, 20.0), _geo.cylinder(17.0, 196.0), _steel)
	for i: int in range(-7, 8):
		var wy: float = float(i) * 11.2
		_part(root, Vector3(0.0, wy, 20.0), _geo.cylinder(23.5, 8.4), _copper if i % 2 == 0 else _dark_brass)
		_part(root, Vector3(0.0, wy + 5.6, 20.0), _geo.cylinder(21.2, 2.0), _ink)

	# 外侧青色磁通导光柱
	var flux_rod: MeshInstance3D = _part(root, Vector3(sf * 24.0, 0.0, 34.0), _geo.cylinder(4.8, 184.0), flux_mat)
	flux_rod.name = "FluxRod"

	# 精密齿状电磁抱闸磁靴（可向滚轮方向机械夹紧）
	var jaw: Node3D = _pivot(root, "Caliper", Vector3(-sf * 6.0, 0.0, 44.0))
	_box(jaw, Vector3(-sf * 16.0, 0.0, 0.0), Vector3(14.0, 152.0, 22.0), _steel, 3.0)
	_box(jaw, Vector3(-sf * 24.0, 0.0, 5.0), Vector3(8.0, 136.0, 12.0), shoe_glow, 1.5).name = "ShoeGlow"
	for ti: int in range(-2, 3):
		var ty: float = float(ti) * 30.0
		_box(jaw, Vector3(-sf * 20.0, ty, 2.0), Vector3(16.0, 14.0, 24.0), _chrome, 2.2)
		_box(jaw, Vector3(-sf * 22.0, ty, 14.0), Vector3(12.0, 7.0, 2.0), shoe_glow, 0.8)
	for sy: float in [-74.0, 74.0]:
		_box(jaw, Vector3(0.0, sy, -4.0), Vector3(44.0, 16.0, 18.0), _steel, 3.0)


## 3b) 磁力刹车 Lv2 升级：黄铜高压电容罐 + 陶瓷绝缘子 + 弯曲紫铜高压导管 + 青色电弧放电针
func build_capacitor(root: Node3D, side_sign: int = 1) -> void:
	var sf: float = float(side_sign)
	var arc_mat: StandardMaterial3D = _lit("54fbff", 1.35)
	# 双高压电容罐底座 + 主黄铜罐体 + 青色充能指示环
	_box(root, Vector3(0.0, -34.0, 0.0), Vector3(58.0, 12.0, 44.0), _gunmetal, 3.0)
	for cx: float in [-14.0, 14.0]:
		_part(root, Vector3(cx, 0.0, 0.0), _geo.cylinder(13.5, 58.0), _brass)
		_part(root, Vector3(cx, 0.0, 0.0), _geo.cylinder(14.4, 22.0), _lit("2ee3f5", 0.72)).name = "CapRing_%d" % (0 if cx < 0.0 else 1)
		_part(root, Vector3(cx, 31.0, 0.0), _geo.cylinder(10.5, 8.0), _ceramic)
		_part(root, Vector3(cx, 38.0, 0.0), _geo.cylinder(7.0, 8.0), _ceramic)
		_part(root, Vector3(cx, 44.0, 0.0), _geo.dome(5.2, 5.0, 12, 4), _gold)
	# 弯曲紫铜高压导管下接线圈
	var conduit: PackedVector3Array = PackedVector3Array([
		Vector3(sf * 14.0, -24.0, 4.0),
		Vector3(sf * 28.0, -34.0, 12.0),
		Vector3(sf * 30.0, -68.0, 14.0),
		Vector3(sf * 18.0, -86.0, 10.0),
	])
	_part(root, Vector3.ZERO, _geo.tube(conduit, 4.5), _copper)
	# 内侧青色电弧放电针（紧凑指向滚轮窗上角，绝不遮挡线号灯牌）
	var needle: Node3D = _pivot(root, "ArcNeedle", Vector3(-sf * 24.0, 12.0, 10.0))
	var rod_m: MeshInstance3D = _part(needle, Vector3(-sf * 7.5, 0.0, 0.0), _geo.cylinder(3.0, 15.0), _chrome)
	rod_m.rotation.z = PI * 0.5
	var tip_m: MeshInstance3D = _part(needle, Vector3(-sf * 16.5, 0.0, 0.0), _geo.dome(4.8, 7.5, 12, 4), arc_mat)
	tip_m.rotation.z = sf * PI * 0.5
	tip_m.name = "ArcTip"


func _build_slot_magnetic_brake(root: Node3D) -> void:
	# 底座 + 微缩滚轮转鼓展芯（让保险柜内一眼看出双侧电磁抱闸钳住滚轮）
	_box(root, Vector3(0.0, 10.0, 0.0), Vector3(222.0, 20.0, 124.0), _gunmetal, 5.0)
	_box(root, Vector3(0.0, 21.0, 0.0), Vector3(212.0, 4.0, 114.0), _brass, 1.5)
	_disk(root, Vector3(0.0, 118.0, -8.0), 86.0, 52.0, _navy)
	_disk(root, Vector3(0.0, 118.0, 19.0), 76.0, 8.0, _steel)
	_wire_ring(root, Vector3(0.0, 118.0, 24.0), 66.0, 3.6, _gold, 32)
	_disk(root, Vector3(0.0, 118.0, 25.0), 22.0, 8.0, _brass)
	for side: int in [-1, 1]:
		var coil: Node3D = _pivot(root, "Coil_%d" % side, Vector3(float(side) * 74.0, 118.0, 26.0))
		coil.scale = Vector3.ONE * 0.68
		build_coil(coil, side)
		var cap: Node3D = _pivot(root, "Cap_%d" % side, Vector3(float(side) * 74.0, 232.0, 26.0))
		cap.scale = Vector3.ONE * 0.62
		build_capacitor(cap, side)


## 4) 热机频谱探测仪（复古示波终端机箱 + 散热格栅 + 内凹防眩玻璃屏 + 10 段独立 3D 霓虹频谱柱 + 防误触护框工业发光按键 + 旋钮）
func _build_slot_heat_sensor(root: Node3D) -> void:
	var lens: StandardMaterial3D = _finish("78cfff", 0.06, 0.14)
	lens.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lens.albedo_color.a = 0.15
	lens.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var scan_mat: StandardMaterial3D = _lit("ff3b5c", 0.0)

	# A) 复古倒角深蓝/枪灰金属外壳 + 顶部遮光檐 + 两侧百叶散热窗 + 四角螺钉
	_box(root, Vector3(0.0, 9.0, 0.0), Vector3(264.0, 18.0, 128.0), _gunmetal, 4.0)
	_box(root, Vector3(0.0, 19.0, 0.0), Vector3(256.0, 4.0, 120.0), _brass, 1.5)
	_box(root, Vector3(0.0, 126.0, -4.0), Vector3(252.0, 212.0, 104.0), _navy, 10.0)
	_box(root, Vector3(0.0, 233.0, 12.0), Vector3(256.0, 14.0, 128.0), _gunmetal, 4.0)
	_box(root, Vector3(0.0, 224.0, 72.0), Vector3(244.0, 5.0, 10.0), _brass, 1.5)
	for side: int in [-1, 1]:
		var sf: float = float(side)
		_box(root, Vector3(sf * 120.0, 126.0, 48.0), Vector3(12.0, 198.0, 12.0), _brass, 2.5)
		for ly: int in range(6):
			_box(root, Vector3(sf * 127.0, 82.0 + float(ly) * 22.0, -4.0), Vector3(6.0, 8.0, 66.0), _ink, 1.0)
		for sy: float in [34.0, 216.0]:
			_hex_bolt_mm(root, Vector3(sf * 120.0, sy, 55.0), 4.6, 5.0, Vector3.BACK)

	# B) 内凹防眩示波屏（黄铜外框 + 暗钢内框 + 刻度网格 + 10 根独立材质 3D 频谱柱 + 扫描线）
	_box(root, Vector3(0.0, 158.0, 50.0), Vector3(216.0, 108.0, 14.0), _brass, 4.0)
	_box(root, Vector3(0.0, 158.0, 56.0), Vector3(204.0, 96.0, 8.0), _ink, 2.0)
	var grid_mat: StandardMaterial3D = _lit("1a5b6a", 0.28)
	for gy: int in range(4):
		_box(root, Vector3(0.0, 122.0 + float(gy) * 22.0, 60.2), Vector3(196.0, 1.4, 0.8), grid_mat, 0.2)
	for gx: int in range(9):
		_box(root, Vector3(-84.0 + float(gx) * 21.0, 158.0, 60.2), Vector3(1.2, 88.0, 0.8), grid_mat, 0.2)
	# 10 根独立材质的 3D 频谱柱（可在运行时平滑从冷蓝->琥珀->热红渐变）
	for i: int in range(10):
		var bar_mat: StandardMaterial3D = _lit("38d9ff" if i < 4 else ("ffae38" if i < 7 else "ff3b5c"), 0.85)
		var h: float = 20.0 + float((i * 37 + 19) % 58)
		var bar: MeshInstance3D = _box(root, Vector3(-81.0 + float(i) * 18.0, 114.0 + h * 0.5, 62.0), Vector3(11.5, h, 4.0), bar_mat, 1.0)
		bar.name = "Band%d" % i
	var scan_bar: MeshInstance3D = _box(root, Vector3(0.0, 158.0, 64.5), Vector3(196.0, 3.2, 1.5), scan_mat, 0.5)
	scan_bar.name = "ScanLine"
	_box(root, Vector3(0.0, 158.0, 68.0), Vector3(202.0, 94.0, 3.0), lens, 1.0)

	# C) 下部防误触金属护框发光工业按键 + 左右双精密校准旋钮
	for side: int in [-1, 1]:
		var sf: float = float(side)
		_disk(root, Vector3(sf * 102.0, 62.0, 54.0), 15.0, 16.0, _gunmetal)
		_disk(root, Vector3(sf * 102.0, 62.0, 63.0), 11.5, 6.0, _brass)
		_box(root, Vector3(sf * 102.0, 67.0, 67.0), Vector3(2.8, 9.0, 2.5), _chrome, 0.5)
	# 按键防误触金属护框
	_box(root, Vector3(0.0, 62.0, 53.0), Vector3(166.0, 52.0, 14.0), _gunmetal, 4.0)
	for sx: float in [-81.0, 81.0]:
		_box(root, Vector3(sx, 62.0, 61.0), Vector3(7.0, 52.0, 16.0), _brass, 1.8)
	var btn_cap: MeshInstance3D = _box(root, Vector3(0.0, 62.0, 60.0), Vector3(150.0, 40.0, 10.0), _lit("b81e3e", 0.52), 4.0)
	btn_cap.name = "AnnealCap"
	_mark_fitted(root, Vector3(0.0, 62.0, 66.2), "ANNEAL $10", 20.0, 138.0, "fff2c4")


## 5) 幸运润滑油（黄铜框架透明视镜油壶 + 滚花注油盖与泄压帽 + 四柱护栏 + 上下铸铜法兰 + 琥珀金油液/浮标光环/气泡 + 弯曲铜输油管与螺母 + 旋转球阀）
func _build_slot_lucky_oil(root: Node3D) -> void:
	var glass: StandardMaterial3D = _finish("c8f0ff", 0.07, 0.14)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color.a = 0.22
	glass.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var oil_mat: StandardMaterial3D = _lit("ff9f18", 0.58)
	oil_mat.albedo_color = Color("e88a12")
	oil_mat.roughness = 0.16
	var meniscus_mat: StandardMaterial3D = _lit("ffe074", 1.15)
	var bubble_mat: StandardMaterial3D = _lit("fff1ad", 1.25)

	# A) 重型基座 + 正面金属铭牌
	_box(root, Vector3(0.0, 9.0, 0.0), Vector3(204.0, 18.0, 126.0), _brass, 4.0)
	_box(root, Vector3(0.0, 46.0, 0.0), Vector3(192.0, 62.0, 102.0), _navy, 8.0)
	_box(root, Vector3(0.0, 46.0, 52.0), Vector3(156.0, 38.0, 6.0), _brass, 2.5)
	_box(root, Vector3(0.0, 46.0, 55.0), Vector3(146.0, 30.0, 3.0), _ink, 1.5)
	_mark_fitted(root, Vector3(0.0, 46.0, 57.5), "OIL +3", 22.0, 128.0, "ffe8a3")

	# B) 透明视镜玻璃油壶（x = -22, y = 84..228, z = 24）
	var ox: float = -22.0
	var oz: float = 24.0
	# 下/上铸铜法兰端盖 + 6 颗螺栓
	_part(root, Vector3(ox, 86.0, oz), _geo.cylinder(56.0, 16.0), _brass)
	_part(root, Vector3(ox, 95.0, oz), _geo.cylinder(51.0, 5.0), _gold)
	_part(root, Vector3(ox, 224.0, oz), _geo.cylinder(56.0, 16.0), _brass)
	_part(root, Vector3(ox, 215.0, oz), _geo.cylinder(51.0, 5.0), _gold)
	# 四根黄铜垂直护栏立柱
	for i: int in range(4):
		var ra: float = PI * 0.25 + TAU * float(i) * 0.25
		var rx: float = ox + cos(ra) * 51.0
		var rz: float = oz + sin(ra) * 51.0
		_part(root, Vector3(rx, 155.0, rz), _geo.cylinder(4.2, 134.0), _gold)
		_hex_bolt_mm(root, Vector3(rx, 234.0, rz), 5.6, 5.0, Vector3.UP)
	# 顶部滚花注油盖 + 泄压阀帽
	var cap_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(30.0, 0.0), Vector2(30.0, 12.0),
		Vector2(24.0, 16.0), Vector2(22.0, 22.0), Vector2(14.0, 26.0),
		Vector2(14.0, 36.0), Vector2(18.0, 39.0), Vector2(12.0, 44.0), Vector2(0.0, 45.0)
	])
	_turn(root, Vector3(ox, 232.0, oz), cap_prof, _gold)
	for ki: int in range(12):
		var ka: float = TAU * float(ki) / 12.0
		_box(root, Vector3(ox + cos(ka) * 30.5, 238.0, oz + sin(ka) * 30.5), Vector3(3.2, 10.0, 3.2), _dark_brass, 0.5)

	# 内部发光琥珀金油液 + 浮标液面光环 + 4 颗上升金气泡
	var fluid: MeshInstance3D = _part(root, Vector3(ox, 146.0, oz), _geo.cylinder(43.5, 98.0), oil_mat)
	fluid.name = "Fluid"
	var meniscus: MeshInstance3D = _part(root, Vector3(ox, 195.0, oz), _geo.cylinder(44.2, 4.5), meniscus_mat)
	meniscus.name = "Meniscus"
	for bi: int in range(4):
		var ba: float = float(bi) * 1.65 + 0.4
		var bpos: Vector3 = Vector3(ox + cos(ba) * 22.0, 114.0 + float(bi) * 20.0, oz + sin(ba) * 22.0)
		var bub: MeshInstance3D = _part(root, bpos, _geo.dome(4.4, 4.4, 12, 5), bubble_mat)
		bub.name = "Bubble%d" % bi
	# 外壁厚透明玻璃视镜与正面刻尺
	_part(root, Vector3(ox, 155.0, oz), _geo.cylinder(48.0, 124.0), glass)
	for gi: int in range(6):
		_box(root, Vector3(ox - 28.0, 106.0 + float(gi) * 18.5, oz + 48.0), Vector3(18.0 if gi % 2 == 0 else 11.0, 2.4, 2.5), _gold, 0.5)

	# C) 弯曲黄铜输油管（带弯头六角螺母与流光环） + 实体旋转黄铜球阀扳手
	var pipe: PackedVector3Array = PackedVector3Array([
		Vector3(ox + 20.0, 224.0, oz),
		Vector3(ox + 20.0, 250.0, oz),
		Vector3(58.0, 250.0, oz),
		Vector3(72.0, 234.0, oz),
		Vector3(72.0, 102.0, oz),
		Vector3(44.0, 82.0, oz),
	])
	_part(root, Vector3.ZERO, _geo.tube(pipe, 7.2), _copper)
	# 六角接头螺母 + 4 枚流光脉冲环
	var pulse_pts: Array[Vector3] = [
		Vector3(36.0, 250.0, oz),
		Vector3(72.0, 212.0, oz),
		Vector3(72.0, 168.0, oz),
		Vector3(72.0, 116.0, oz),
	]
	for pi: int in range(pulse_pts.size()):
		var p_mat: StandardMaterial3D = _lit("ffd95a", 0.30)
		var collar: MeshInstance3D = _part(root, pulse_pts[pi], _geo.cylinder(11.5, 11.0), p_mat)
		if pi == 0:
			collar.rotation.z = PI * 0.5
		collar.name = "PipePulse%d" % pi
	_hex_bolt_mm(root, Vector3(72.0, 232.0, oz), 12.5, 12.0, Vector3.UP)
	_hex_bolt_mm(root, Vector3(72.0, 102.0, oz), 12.5, 12.0, Vector3.UP)

	# 实体黄铜球阀与 T 型红色烤漆扳手
	_disk(root, Vector3(72.0, 158.0, oz + 12.0), 22.0, 24.0, _brass)
	_wire_ring(root, Vector3(72.0, 158.0, oz + 26.0), 24.0, 3.2, _gold, 24)
	var valve: Node3D = _pivot(root, "Valve", Vector3(72.0, 158.0, oz + 30.0))
	_disk(valve, Vector3.ZERO, 10.0, 12.0, _chrome)
	_box(valve, Vector3(0.0, 0.0, 6.0), Vector3(58.0, 11.0, 10.0), _lit("d62442", 0.42), 3.0)
	_box(valve, Vector3(24.0, 0.0, 6.0), Vector3(12.0, 14.0, 12.0), _gold, 2.5)

#endregion


#region Deterministic prop choreography (millimetres, normalized time)
# Sample absolute poses so a fast return follows the same collision-free path.
# All meshes, labels and materials are built once, including the bounded flecks.
func _bind_motion(root: Node3D, display: bool) -> void:
	root.set_meta("shelf", display)
	var transient: Array[Node3D] = []
	for node_name: String in ["Feedback", "TicketStrip", "Scraps", "RejectedChip", "FieldPulse", "PatchCarrier", "ScanEdge", "UvScanBeam", "PolicySweepBeam"]:
		var part: Node3D = root.find_child(node_name, true, false) as Node3D
		if part != null:
			transient.append(part)
	root.set_meta("transients", transient)
	sample_motion(root, 0.0)


static func hide_transients(root: Node3D) -> void:
	var parts: Array = root.get_meta("transients") as Array
	for part: Node3D in parts:
		part.hide()


func _feedback(root: Node3D, caption: String, origin: Vector3, display: bool, spark: StandardMaterial3D = null) -> void:
	var fx: Node3D = _pivot(root, "Feedback", origin)
	var ring: MeshInstance3D
	if root.name == &"SealSet" or root.name == &"NearMissTapeDispenser":
		var light: StandardMaterial3D = StandardMaterial3D.new()
		light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		light.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		var pressing: bool = root.name == &"SealSet"
		ring = _wire_ring(fx, Vector3.ZERO, 56 if pressing else 18, 1.25 if pressing else 0.85, light, 48)
	else:
		ring = _part(fx, Vector3.ZERO, _geo.quad(Vector2(80, 80)), _radial_glow_mat(Color.WHITE, 0, true))
	ring.name = "Pulse"
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not caption.is_empty():
		var mark: Label3D = _mark_fitted(fx, Vector3.ZERO, caption, 24, 86, "ffe675")
		mark.name = "Award"
		mark.outline_size = 9
		mark.outline_modulate = Color("421828")
		mark.rotation.x = -0.25 if display else -0.83
	var bits: Node3D = _pivot(fx, "Flecks", Vector3.ZERO)
	var mat: StandardMaterial3D = spark if spark != null else _lit("ffdc58", 1.7)
	for i: int in range(8):
		var flake: MeshInstance3D = _box(bits, Vector3.ZERO, Vector3(3, 6.5, 1.5), mat, 0.3)
		flake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.hide()


static func _burst(root: Node3D, u: float, color: Color, front: float = 0.0, flat: bool = false, rise: float = 32.0) -> void:
	var fx: Node3D = root.get_node(^"Feedback") as Node3D
	# Hidden by a mouse exit does not imply that the children have been reset.
	if u == 0 and fx.has_meta("at_rest"):
		return
	if u == 0:
		fx.set_meta("at_rest", true)
	elif fx.has_meta("at_rest"):
		fx.remove_meta("at_rest")
	fx.visible = u > 0.0 and u < 1.0
	var pulse: MeshInstance3D = fx.get_node(^"Pulse") as MeshInstance3D
	var size: float = 0.45 + 0.74 * u
	if flat:
		# Stamp ring starts outside the rubber footprint and stops before the pad.
		size = 1 + 0.16 * u if root.name == &"SealSet" else 0.65 + 0.55 * u
	pulse.scale = Vector3(size, size, 1)
	pulse.rotation.x = -PI / 2 if flat else 0.0
	(pulse.material_override as StandardMaterial3D).albedo_color = Color(color, (1.0 - u) * 0.95)
	var badge: Label3D = fx.get_node_or_null(^"Award") as Label3D
	if badge != null:
		badge.position = Vector3(0, (21 if flat else 10) + rise * u, front)
		badge.modulate = Color(color.lightened(0.32), _window(u, 0, 0.14, 0.65, 1))
		badge.outline_modulate.a = badge.modulate.a
		if root.name == &"LetterOpener":
			badge.position.y += 27
		elif root.name == &"VipCard" or root.name == &"ReinforcedBowl":
			badge.position.y += 10 * (1 - u)
		badge.scale = Vector3.ONE * (0.65 + 0.35 * smoothstep(0, 0.2, u))
	var bits: Node3D = fx.get_node(^"Flecks") as Node3D
	var mat: StandardMaterial3D = (bits.get_child(0) as MeshInstance3D).material_override as StandardMaterial3D
	mat.emission = color
	for i: int in range(bits.get_child_count()):
		var bit: Node3D = bits.get_child(i) as Node3D
		var a: float = i * 2.4
		bit.position = Vector3(cos(a) * (10 + 42 * u), 5 + rise * u * (0.6 + 0.36 * sin(a)) + 9 * sin(PI * u), front + 3 + 7 * u)
		bit.rotation = Vector3(a, 7 * u, a + 4 * u)
		if root.name == &"BillValidator" or root.name == &"BillReward":
			bit.position.y -= (95 if root.name == &"BillValidator" else 15) * (1 - u)
			bit.rotation.x = 0.45 * sin(a + u * TAU)
		bit.scale = Vector3.ONE * maxf(0.01, 1.0 - u * u)


static func _window(p: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, p) - smoothstep(c, d, p)


static func _mat(root: Node3D, key: StringName) -> StandardMaterial3D:
	return root.get_meta(key) as StandardMaterial3D


static func _light(mat: StandardMaterial3D, tint: Color, energy: float) -> void:
	mat.albedo_color = tint
	mat.emission = tint
	mat.emission_energy_multiplier = energy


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
			var charge: float = clampf(p / 0.54, 0, 1)
			var count: int = int(10 * pow(charge, 1.55) * (1.0 - smoothstep(0.73, 0.87, p)))
			policy_pose(root, count, smoothstep(0.54, 0.88, p), clock)
		&"BillValidator":
			_bill_pose(root, p, idle)
		&"LuckyMagnetLv1", &"LuckyMagnetLv2":
			_magnet_pose(root, p, idle)
		&"ReinforcedBowl":
			_bowl_pose(root, p, idle)


static func _card_pose(root: Node3D, p: float, idle: float, shelf: bool, ready: bool) -> void:
	var card: Node3D = root.get_node(^"Titanium") as Node3D
	var lift: float = _window(p, 0.02, 0.19, 0.77, 0.94)
	var turn: float = _window(p, 0.20, 0.32, 0.65, 0.76)
	var scan: float = smoothstep(0.28, 0.51, p)
	var hit: float = _window(p, 0.32, 0.39, 0.51, 0.71)
	card.position = Vector3(0, (96 if shelf else 0) + 21 * lift, 0)
	card.position += Vector3(12 * (scan - 0.5), 0, 14 if shelf else 24) * turn
	card.rotation = Vector3(-0.24 + 0.16 * turn if shelf else -0.18 * turn, (scan - 0.5) * 0.12 * turn, 0)
	var edge: Node3D = card.get_node(^"ScanEdge") as Node3D
	edge.visible = scan > 0.0 and scan < 1.0
	edge.position.x = lerpf(-100, 100, scan)
	(card.get_node(^"ShimmerBar") as Node3D).position.x = lerpf(-77, 77, scan)
	_mat(root, &"shimmer_mat").albedo_color.a = 0.8 * sin(PI * scan)
	var base: float = (0.52 if ready else 0.14) + idle * 0.12
	_mat(root, &"chip_glow_mat").emission_energy_multiplier = base + 1.5 * hit
	_mat(root, &"edge_glow_mat").emission_energy_multiplier = base + hit
	_mat(root, &"stripe_mat").emission_energy_multiplier = base * 0.6 + hit * 0.6
	_light(_mat(root, &"reader_led_mat"), Color("48ffac").lerp(Color("ffda4a"), hit), base * 2.5 + 3 * hit)
	_burst(root, smoothstep(0.42, 0.76, p), Color("ffcf39"), 0, false, 18)


static func _stamp_pose(root: Node3D, p: float, idle: float, shelf: bool) -> void:
	var press: Node3D = root.get_node(^"Press") as Node3D
	var pad: Node3D = root.get_node(^"InkCase") as Node3D
	var lift: float = _window(p, 0.02, 0.14, 0.575, 0.65)
	var travel: float = _window(p, 0.15, 0.26, 0.43, 0.54) if shelf else 0.0
	var dip: float = _window(p, 0.27, 0.33, 0.36, 0.42) if shelf else 0.0
	var pressure: float = _window(p, 0.33, 0.345, 0.348, 0.36) if shelf else 0.0
	var smash: float = _window(p, 0.65, 0.67, 0.68, 0.73)
	var heat: float = _window(p, 0.26, 0.34, 0.66, 0.86)
	pad.scale.y = 1 - 0.04 * pressure
	(pad.get_node(^"HingedLid") as Node3D).rotation.x = -0.49 - 0.72 * _window(p, 0.01, 0.14, 0.71, 0.94)
	press.position.x = lerpf(63.5, -60, travel)
	press.position.y = 64 * lift - 37 * dip - 1.08 * pressure + 24 * _window(p, 0.69, 0.75, 0.84, 0.94)
	press.rotation.z = -0.085 * _window(p, 0.54, 0.57, 0.58, 0.62)
	press.rotation.y = -0.16 * (1 - lift)
	press.scale = Vector3(0.80 + 0.035 * smash, 1 - 0.14 * smash, 0.80 + 0.035 * smash)
	_mat(root, &"pad_glow_mat").emission_energy_multiplier = 0.38 + 0.14 * idle + 2.1 * dip + heat
	_mat(root, &"stamp_glow_mat").emission_energy_multiplier = 0.42 + idle * 0.18 + heat * 2.8
	_burst(root, smoothstep(0.648, 0.97, p), Color("ff5726"), 63, true, 50)


static func policy_pose(root: Node3D, count: int, claim: float, clock: float, live: bool = false, partial: float = 0.0) -> void:
	var board: Node3D = root.get_node(^"ContractBoard") as Node3D
	var wax: Node3D = board.get_node(^"WaxSeal") as Node3D
	var pulse: float = 0.5 + 0.5 * sin(clock * (2 + count))
	var pressure: float = clampf((count - 4) / 6.0, 0, 1)
	var flash: float = _window(claim, 0, 0.08, 0.25, 0.93)
	var cold: Color = Color("558cce")
	var gold: Color = Color("ffcf42")
	var heat: Color = cold.lerp(Color("ffac29"), minf(count / 4.0, 1)).lerp(Color("ff3724"), pressure)
	_light(_mat(root, &"frame_glow_mat"), heat.lerp(gold, flash), 0.22 + count * 0.053 + pulse * 0.13 + flash)
	var ticks: Array = root.get_meta("tier_tick_mats") as Array
	for i: int in range(10):
		var tint: Color = cold if i < 3 else (Color("ffa222") if i < 6 else Color("ff3423"))
		var fraction: float = 1.0 if i < count else (partial if i == count else 0.0)
		_light(ticks[i] as StandardMaterial3D, Color("30455a").lerp(tint.lerp(gold, flash), fraction), 0.09 + fraction * (1.0 + flash))
	# Shake parallel to the crossbar only. Preserve back and lip clearances.
	board.position.x = sin(68 * clock) * pressure * (0.13 if live else 0.55)
	wax.scale = Vector3.ONE * (1 + pressure * pulse * 0.045 + flash * 0.08)
	_mat(root, &"wax_red_mat").emission_energy_multiplier = 0.07 + pressure * pulse * 0.6 + flash * 1.7
	_mat(root, &"wax_emblem_mat").emission_energy_multiplier = 0.12 + pressure * 0.4 + flash
	_mat(root, &"wax_halo_mat").albedo_color = Color(Color("ff4320").lerp(gold, flash), pressure * (0.22 + pulse * 0.5) + flash * 0.25)
	(wax.get_node(^"WaxSealHalo") as Node3D).scale = Vector3.ONE * (1.43 - 0.35 * pulse * pressure)
	var beam: Node3D = board.get_node(^"PolicySweepBeam") as Node3D
	var u: float = smoothstep(0, 0.73, claim)
	beam.visible = u > 0.0 and u < 1.0
	beam.position.x = lerpf(-67, 67, u)
	_mat(root, &"sweep_mat").albedo_color.a = 0.95 * sin(u * PI)
	_burst(root, claim, Color("ff8a27"), 0, false, 62)


static func _bill_pose(root: Node3D, p: float, idle: float) -> void:
	var note: Node3D = root.get_node(^"HalfFedNote") as Node3D
	var feed: float = _window(p, 0.035, 0.34, 0.76, 0.94)
	# Pin the upper edge to the intake. No paper survives behind the slot.
	note.visible = feed < 0.995
	note.scale.y = maxf(0.002, 1 - feed)
	note.position = Vector3(0, 48, 53) - note.transform.basis.y * 36
	(root.get_node(^"FeedRollerL") as Node3D).rotation.x = -feed * 9.6
	(root.get_node(^"FeedRollerR") as Node3D).rotation.x = -feed * 9.6
	var uv: float = smoothstep(0.325, 0.52, p)
	var beam: Node3D = root.get_node(^"UvScanBeam") as Node3D
	beam.visible = uv > 0 and uv < 1
	beam.position.x = -56 * cos(uv * TAU)
	_mat(root, &"uv_scan_mat").albedo_color = Color(0.38, 0.65, 1, 0.98 * sin(PI * uv))
	var ok: float = _window(p, 0.49, 0.53, 0.66, 0.79)
	var color: Color = Color("ffb22b").lerp(Color("33ff92"), ok)
	_light(_mat(root, &"led_l_mat"), color, 0.5 + idle * 0.25 + ok * 3)
	_light(_mat(root, &"led_r_mat"), color, 0.5 + idle * 0.25 + ok * 3)
	_light(_mat(root, &"intake_mat"), Color("43d7cf").lerp(Color("caff58"), ok), 0.65 + ok * 2)
	root.position.y = 0.0015 * ok * pow(sin(51 * p), 2)
	_burst(root, smoothstep(0.53, 0.85, p), Color("ffdb43"), 0, false, 42)


static func _magnet_pose(root: Node3D, p: float, idle: float) -> void:
	var magnet: Node3D = root.get_node(^"Horseshoe") as Node3D
	var chip: Node3D = magnet.get_node(^"GoldChip0") as Node3D
	var grey: Node3D = magnet.get_node(^"RejectedChip") as Node3D
	var charge: float = _window(p, 0.02, 0.3, 0.63, 0.89)
	var lift: float = _window(p, 0.055, 0.24, 0.405, 0.515)
	var kick: float = smoothstep(0.47, 0.74, p)
	var tilt: float = 1.13 * lift
	# Support function of the knurled cylinder (including the outer rib corners).
	var normal_offset: float = 2.6 * absf(cos(tilt)) + 16.32 * absf(sin(tilt))
	chip.position = Vector3(38, 150.6 + normal_offset + 17 * lift, 34 * lift)
	chip.rotation = Vector3(tilt, 0, 0)
	var size: float = _window(p, 0.09, 0.24, 0.58, 0.745)
	grey.visible = size > 0.001
	_mat(grey, &"edge").albedo_color.a = size
	_mat(grey, &"face").albedo_color.a = size
	(grey.get_node(^"LowValue") as Label3D).modulate.a = size
	grey.scale = Vector3.ONE * maxf(0.001, size)
	grey.rotation = Vector3(1.14, kick * 4, 0.18)
	grey.position = Vector3(-38 - 60 * kick + 2 * sin(130 * p) * kick, 182 + 18 * kick, 33 + 17 * kick)
	var field: MeshInstance3D = magnet.get_node(^"FieldPulse") as MeshInstance3D
	var wave: float = smoothstep(0.21, 0.51, p)
	field.visible = wave > 0 and wave < 1
	field.scale = Vector3.ONE * (0.4 + 0.92 * wave)
	(field.material_override as StandardMaterial3D).albedo_color.a = 0.76 * sin(PI * wave)
	var spark: float = smoothstep(0.515, 0.708, p)
	_burst(magnet, spark, Color("81faff"), 0, false, 33)
	_mat(root, &"spark_mat").emission_energy_multiplier = 3.2 * (1.0 - spark) if spark > 0 else 0.0
	var rim: StandardMaterial3D = _mat(chip, &"chip_rim_mat")
	rim.emission_enabled = true
	rim.emission = Color("ffbc2f")
	rim.emission_energy_multiplier = 0.22 + charge * 0.6 + 2 * sin(PI * spark)
	_mat(root, &"coil_glow_mat").emission_energy_multiplier = 0.28 + 0.88 * charge
	_mat(root, &"copper").emission_energy_multiplier = 0.04 + 0.57 * charge
	_mat(root, &"field_cyan_mat").emission_energy_multiplier = 0.53 + idle * 0.21 + charge * (2.5 + sin(139 * p))
	_mat(root, &"field_secondary_mat").emission_energy_multiplier = 0.49 + charge * (2 + cos(176 * p))
	var arcs: Array = root.get_meta("arc_nodes") as Array
	for i: int in range(arcs.size()):
		(arcs[i] as Node3D).scale.z = 1 + 0.36 * charge * sin(p * 181 + i * 3)


static func _tape_pose(root: Node3D, p: float, idle: float, shelf: bool, crit: bool) -> void:
	var body: Node3D = root.get_node(^"DispenserBody") as Node3D
	var pull: float = smoothstep(0.04, 0.35, p)
	var flight: float = smoothstep(0.405, 0.68, p)
	var hit: float = _window(p, 0.66, 0.69, 0.73, 0.90)
	var cut: float = _window(p, 0.33, 0.36, 0.4, 0.45)
	var spin: float = -TAU * pull
	(body.get_node(^"TapeRollPivot") as Node3D).rotation.z = spin
	(body.get_node(^"KnurledKnob-1") as Node3D).rotation.z = spin
	(body.get_node(^"KnurledKnob1") as Node3D).rotation.z = spin
	var patch: Node3D = body.get_node(^"PatchCarrier") as Node3D
	var opacity: float = _window(p, 0.04, 0.11, 0.763, 0.91)
	patch.visible = opacity > 0.001
	patch.scale.x = maxf(0.001, pull)
	var landing: Vector3 = Vector3(18, 0.4, 64) if shelf else Vector3(152, 0.4, -51)
	patch.position = Vector3(82, 64.5, 0).lerp(landing, flight)
	if shelf:
		patch.position.z = landing.z * smoothstep(0, 0.36, flight)
	patch.position.y += 41 * sin(PI * flight)
	patch.rotation.z = -0.15 * sin(PI * flight)
	patch.rotation.x = (0.68 if shelf else 0.28) * _window(flight, 0.33, 0.49, 0.54, 0.72)
	var tail: MeshInstance3D = patch.get_node(^"ClearTail") as MeshInstance3D
	(tail.material_override as StandardMaterial3D).albedo_color.a = opacity * 0.56
	_mat(root, &"sticker_mat").albedo_color.a = opacity
	_mat(root, &"sticker_mat").emission_energy_multiplier = 0.16 + hit
	_mat(root, &"blade_mat").emission_energy_multiplier = 0.07 + cut * 3.6
	_mat(root, &"dispense_glow_mat").emission_energy_multiplier = 0.28 + 0.16 * idle + pull * (1 - flight)
	var fx: Node3D = root.get_node(^"Feedback") as Node3D
	fx.position = body.transform * (landing + Vector3(22, 2.6, 0))
	var label: Label3D = fx.get_node(^"Award") as Label3D
	var caption: String = "$40" if crit else "$12"
	if label.text != caption:
		label.text = caption
	_burst(root, smoothstep(0.666, 0.95, p), Color("c07bff") if crit else Color("ffca35"), 0, true)


func _build_cut_fx(root: Node3D, display: bool) -> void:
	var edge_y: float = 124.5 if display else 42.0
	var strip: Node3D = _pivot(root, "TicketStrip", Vector3(28, edge_y, 0))
	strip.rotation.z = deg_to_rad(21) - 0.285 if display else 0.0
	var stock: StandardMaterial3D = _lit("c5e3e8", 0.3)
	stock.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	root.set_meta("stock", stock)
	for sign_x: int in [-1, 1]:
		var half: Node3D = _pivot(strip, "Left" if sign_x < 0 else "Right", Vector3.ZERO)
		_box(half, Vector3.ZERO, Vector3(37, 0.6, 58), stock, 0)
		for i: int in range(5):
			_box(half, Vector3(-sign_x * 15, 0.44, 9 * i - 18), Vector3(1.5, 0.2, 4), _brass, 0)
	var pts: PackedVector3Array = PackedVector3Array()
	for i: int in range(25):
		var u: float = i / 24.0
		pts.append(Vector3(125 * u - 46, 26 * (1 - u) * (1 - u), 24))
	var arc: MeshInstance3D = _part(strip, Vector3.ZERO, _geo.tube(pts, 1.45), _lit("ffc73f", 1.4))
	var echo: MeshInstance3D = _part(arc, Vector3(3, -4, 1), _geo.tube(pts, 0.68), _lit("ff8720", 1.3))
	echo.scale.x = 0.83
	arc.name = "Slash"
	_feedback(root, "1.5×", Vector3(28, edge_y, 61), display)


static func _cut_pose(root: Node3D, p: float, idle: float, shelf: bool) -> void:
	var knife: Node3D = root.get_node(^"Cutter") as Node3D
	var lift: float = _window(p, 0.02, 0.21, 0.73, 0.90)
	var aim: float = _window(p, 0.22, 0.36, 0.6, 0.72)
	var slash: float = smoothstep(0.39, 0.49, p)
	var slice: float = slash - smoothstep(0.52, 0.6, p)
	var trail: float = _window(p, 0.412, 0.49, 0.51, 0.62)
	var offset: float = 10 * aim - 19 * slice
	knife.position.x = offset
	knife.position.y = (91 + 57 * lift - 9 * slice if shelf else 22.7 + 44 * lift - 17 * slice) + 1.1 * _window(p, 0.90, 0.916, 0.92, 0.96)
	knife.rotation = Vector3(0 if shelf else -PI / 2 + 0.21 * aim, 0, deg_to_rad(21) - 0.10 * aim - 0.185 * slice if shelf else -0.025 * slice)
	var split: float = smoothstep(0.49, 0.66, p)
	var strip: Node3D = root.get_node(^"TicketStrip") as Node3D
	strip.visible = p > 0.229 and p < 0.66
	_mat(root, &"stock").albedo_color.a = 0.74 * _window(p, 0.23, 0.31, 0.49, 0.66)
	for i: int in range(2):
		var half: Node3D = strip.get_child(i) as Node3D
		var side: float = -1 if i == 0 else 1
		# The perforated strip folds toward the viewer, clear of the blade.
		var fold: float = 0.53 if shelf else 0.11
		half.position = Vector3(side * (18.6 + 24 * split), -29 * sin(fold) - 6 * split, 29 * cos(fold) + side * 9 * split)
		half.rotation.x = fold
		half.rotation.y = side * split * 0.36
		half.scale = Vector3.ONE * maxf(0.01, 1 - split * split)
	var arc: Node3D = strip.get_node(^"Slash") as Node3D
	arc.visible = trail > 0.001
	arc.scale = Vector3.ONE * maxf(0.01, trail)
	set_blade_glint(_mat(root, &"edge_glint_mat"), smoothstep(0.364, 0.52, p), 0.96)
	_mat(root, &"trim_glow_mat").emission_energy_multiplier = 0.15 + idle * 0.11 + trail
	_burst(root, smoothstep(0.47, 0.82, p), Color("ffda51"), 0, false, 44)


func _build_flow(parent: Node3D) -> void:
	var flow: Node3D = _pivot(parent, "RimFlowPivot", Vector3.UP * 37)
	_band(flow, 0, 81, 2, _lit("26be97", 0.55))
	for i: int in range(12):
		var a: float = TAU * i / 12.0
		var lamp: MeshInstance3D = _part(flow, Vector3(80 * cos(a), 2, 80 * sin(a)), _geo.dome(1.9, 1.6), _lit("ffc441", 0.38))
		lamp.name = "Chase%d" % i


func _build_scraps(parent: Node3D) -> void:
	var scraps: Node3D = _pivot(parent, "Scraps", Vector3.ZERO)
	for i: int in range(3):
		var stub: Node3D = _pivot(scraps, "Stub%d" % i, Vector3.ZERO)
		_box(stub, Vector3.ZERO, Vector3(22, 0.6, 14), _matte_paper("938878"), 0)
		for j: int in range(3):
			_box(stub, Vector3(-5 + j * 4, 0.42, 0), Vector3(1.7, 0.2, 9), _ink, 0)
	scraps.hide()


func build_claim(parent: Node3D) -> Node3D:
	var rig: Node3D = _mount(parent, "BowlClaim")
	_build_scraps(rig)
	_feedback(rig, "+$15", Vector3(0, 91, 40), false)
	return rig


static func swirl(parent: Node3D, p: float, shelf: bool) -> void:
	var scraps: Node3D = parent.get_node(^"Scraps") as Node3D
	scraps.visible = p > 0 and p < 0.39
	for i: int in range(3):
		var stub: Node3D = scraps.get_child(i) as Node3D
		var u: float = clampf((p - 0.048 * i) / 0.29, 0, 1)
		var a: float = 2.094 * i + 4.2 * u
		var r: float = 39 * (1 - u)
		stub.visible = u > 0 and u < 1
		stub.position = Vector3(r * cos(a), lerpf(76 if shelf else 46, 23 if shelf else 13, u * u), r * sin(a))
		stub.rotation = Vector3(0.55 * sin(a), a, 0.21)
		stub.scale = Vector3.ONE * maxf(0.005, _window(u, 0, 0.14, 0.56, 1))
	if not shelf:
		_burst(parent, smoothstep(0.4, 0.98, p), Color("ffdc42"), 0, false, 42)


static func _bowl_pose(root: Node3D, p: float, idle: float) -> void:
	var bowl: Node3D = root.get_node(^"Tilt") as Node3D
	swirl(bowl, p, true)
	var heat: float = _window(p, 0.17, 0.46, 0.58, 0.91)
	var flow: Node3D = bowl.get_node(^"RimFlowPivot") as Node3D
	for i: int in range(12):
		var lamp: MeshInstance3D = flow.get_child(i + 1) as MeshInstance3D
		var wave: float = pow(0.5 + 0.5 * cos(42 * p * p - i * TAU / 12), 4)
		(lamp.material_override as StandardMaterial3D).emission_energy_multiplier = 0.38 + wave * 3 * heat
	var color: Color = Color("22e3ae").lerp(Color("ffc337"), heat)
	_light(_mat(root, &"crown_glow_mat"), color, 0.55 + heat * 2)
	_light(_mat(root, &"dome_mat"), color, 0.3 + heat * 1.45)
	_mat(root, &"rim_glow_mat").emission_energy_multiplier = 0.24 + 0.1 * idle + heat
	_mat(root, &"coin_mat").emission_energy_multiplier = 0.12 + 0.41 * heat
	root.scale.y = 0.001 * (1 - 0.05 * _window(p, 0.3, 0.409, 0.415, 0.48) + 0.02 * _window(p, 0.48, 0.5, 0.51, 0.57))
	var coins: Array = root.get_meta("coin_nodes") as Array
	for i: int in range(coins.size()):
		var coin: Node3D = coins[i] as Node3D
		var u: float = clampf((p - 0.431 - i * 0.023) / 0.366, 0, 1)
		var h: float = 4.0 * u * (1.0 - u) * (40 + (i * 11) % 21)
		coin.position.y = 13.6 + h
		coin.rotation.x = TAU * smoothstep(0.13, 0.87, u)
	_burst(root, smoothstep(0.48, 0.86, p), Color("ffcd34"), 0, false, 19)
#endregion


func build_bill_reward(parent: Node3D) -> Node3D:
	var rig: Node3D = _mount(parent, "BillReward")
	_feedback(rig, "+$15", Vector3.ZERO, true)
	_gold_notes(rig)
	return rig


func _gold_notes(rig: Node3D) -> void:
	var bits: Node3D = rig.get_node(^"Feedback/Flecks") as Node3D
	var trace: StandardMaterial3D = _soft_beam_mat(Color("ffbd25"), 0.64)
	for child: Node in bits.get_children():
		var note: MeshInstance3D = child as MeshInstance3D
		note.mesh = _geo.box(Vector3(14, 7, 0.6), 0.2)
		_box(note, Vector3(0, 0, 0.36), Vector3(3, 6, 0.1), _brass, 0)
		_part(note, Vector3(0, -9, 0), _geo.quad(Vector2(6, 22)), trace)


static func bill_reward(rig: Node3D, phase: float) -> void:
	_burst(rig, smoothstep(0.51, 0.99, phase), Color("ffcd39"), 0, false, 26)
