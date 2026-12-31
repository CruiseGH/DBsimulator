extends RefCounted

## 柜体旧伤。局部坐标以毫米计，按材质合并旧漆、撕裂皮面和玻璃裂纹。
const AgedSurfaces = preload("res://scripts/slot/slot_aged_surfaces.gd")
const Detail = preload("res://scripts/scene/machined_detail.gd")
const IRON: Color = Color("#c3bcb1")
const OXIDE: Color = Color("#806358")
const SHADOW: Color = Color("#291b21")
const HIDE: Color = Color("#cc8758")

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _scars: SurfaceTool = SurfaceTool.new()
var _parts: Detail = Detail.new()


func build(root: Node3D, mats: Dictionary, deck: Vector3, tilt: float, thickness: float) -> void:
	# 固定旧伤位置，不消耗游戏随机数。
	_rng.seed = 77731
	_scars.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tears: SurfaceTool = SurfaceTool.new()
	tears.begin(Mesh.PRIMITIVE_TRIANGLES)
	_broken_vent(mats)
	_corner_brace(mats)
	var paint: SurfaceTool = _scars
	_scars = tears
	_wrist_rest(mats)
	_scars = paint
	_edge_wear(deck, tilt, thickness)
	_parts.finish(root, "CabinetRepairs")
	var finish: StandardMaterial3D = AgedSurfaces.serviced_metal(&"steel", 5.2)
	# 磕碰处露底，细小缺口中留有暗色底漆。
	finish.albedo_color = Color(1.52, 1.48, 1.35)
	finish.normal_scale = 0.45
	finish.metallic = 0.55
	_mount_marks(root, "ChippedEdges", _scars, finish)
	var suede: StandardMaterial3D = (mats[&"leather"] as StandardMaterial3D).duplicate() as StandardMaterial3D
	suede.albedo_color = Color.WHITE
	suede.uv1_triplanar = true
	suede.uv1_scale = Vector3.ONE * 7.0
	suede.roughness = 0.96
	suede.clearcoat_enabled = false
	_mount_marks(root, "TornLeather", tears, suede)
	# 裂玻璃与旧金属分开，细裂纹依然透亮。
	_scars = SurfaceTool.new()
	_scars.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cracked_glass()
	var glint: StandardMaterial3D = StandardMaterial3D.new()
	glint.roughness = 0.21
	_mount_marks(root, "GlassFractures", _scars, glint)


func _mount_marks(root: Node3D, title: String, tool: SurfaceTool, material: StandardMaterial3D) -> void:
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	var part: MeshInstance3D = MeshInstance3D.new()
	part.name = title
	part.mesh = tool.commit()
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(part)


# 两格旧风口被凿通。盖板只剩左侧固定，右边翻起，下面的回弯铜管露出来。
func _broken_vent(mats: Dictionary) -> void:
	var dark: Material = mats[&"well"] as Material
	var metal: Material = mats[&"satin"] as Material
	var brass: Material = mats[&"brass_bezel"] as Material
	var copper: Material = Detail.bronze()
	_parts.block(Vector3(360, 335, 442), Vector3(189, 137, 4), dark, 4)
	_parts.rim(Vector3(360, 335, 446), Vector2(190, 138), 6, 9, 8, metal)
	for i: int in range(3):
		var y: float = 300 + i * 34
		_parts.wire(PackedVector3Array([Vector3(276, y, 450), Vector3(386, y, 450),
			Vector3(418, y + 8, 450), Vector3(442, y + 8, 450)]), 9, copper)
		_parts.block(Vector3(435, y + 8, 450), Vector3(14, 27, 22), brass, 3)
	_parts.block(Vector3(390, 337, 458), Vector3(11, 109, 7), mats[&"steel"], 2)
	var pivot: Vector3 = Vector3(271, 340, 465)
	var bent: Basis = Basis(Vector3.BACK, -0.13) * Basis(Vector3.UP, -0.79)
	var cover: Vector3 = pivot + bent.x * 77
	_parts.rim(cover, Vector2(169, 127), 14, 10, 6, mats[&"panel"], bent)
	for i: int in range(-2, 3):
		if i == 1:
			continue
		var kink: Basis = Basis(Vector3.BACK, 0.119 if i == 0 else 0.0)
		_parts.block(cover + bent.y * i * 20, Vector3(145, 11, 13), metal, 2,
			bent * kink * Basis(Vector3.RIGHT, 0.48))
	for side: int in [-1, 1]:
		_parts.screw(pivot + bent.y * side * 48 + bent.z * 6, 8, brass, dark, bent)
		_parts.disc(cover + bent * Vector3(76, side * 48, 6), 5, 2, dark, bent * Detail.FRONT)
	_chip(cover + bent * Vector3(31, 56, 6), bent, 86, 10)
	_chip(cover + bent * Vector3(-13, -55, 6), bent, 109, 11)


# 灯箱上角的补强角码，孔位和原厂螺丝不再对齐。
func _corner_brace(mats: Dictionary) -> void:
	var steel: Material = mats[&"satin"] as Material
	var dark: Material = mats[&"well"] as Material
	var brass: Material = mats[&"brass_bezel"] as Material
	var at: Vector3 = Vector3(555, 1914, 484)
	var skew: Basis = Basis(Vector3.BACK, -0.037)
	_parts.block(at - skew.y * 45, Vector3(44, 133, 12), steel, 3, skew)
	_parts.block(at - skew.x * 44, Vector3(46, 37, 11), steel, 2, skew)
	for hole: Vector2 in [Vector2(-49, 0), Vector2(0, 1), Vector2(0, -89)]:
		var p: Vector3 = at + skew * Vector3(hole.x, hole.y, 7)
		_parts.disc(p, 12, 3, dark)
		_parts.screw(p + Vector3.BACK * 3, 9, brass if hole.y == 1 else steel, dark,
			Basis(Vector3.BACK, hole.x * 0.03))
	_chip(at + skew * Vector3(14, -46, 7), skew * Basis(Vector3.BACK, PI / 2), 87, 13)
	_chip(at + Vector3(-21, 12, 7), skew, 57, 7)
	# 右下螺钉丢失，留下磨亮的垫圈和撬痕。
	_parts.ring(Vector3(496, 1140, 451), 12, 7, 4, brass)
	_chip(Vector3(458, 1136, 449), Basis(Vector3.BACK, 0.12), 58, 10)
	_chip(Vector3(476, 1128, 449), Basis.IDENTITY, 37, 4)


# 补过的灯箱角下方有几道发丝裂纹，止于星标外缘。
func _cracked_glass() -> void:
	var paths: Array[PackedVector2Array] = [
		PackedVector2Array([Vector2(518, 1898), Vector2(487, 1872), Vector2(489, 1858),
			Vector2(474, 1837), Vector2(480, 1810), Vector2(469, 1779)]),
		PackedVector2Array([Vector2(487, 1872), Vector2(468, 1876), Vector2(444, 1860),
			Vector2(418, 1865), Vector2(374, 1855)]),
		PackedVector2Array([Vector2(474, 1837), Vector2(495, 1824), Vector2(501, 1802), Vector2(522, 1788)]),
		PackedVector2Array([Vector2(444, 1860), Vector2(435, 1849), Vector2(411, 1841)]),
		PackedVector2Array([Vector2(489, 1858), Vector2(509, 1851), Vector2(522, 1834)]),
	]
	for path: PackedVector2Array in paths:
		for i: int in range(1, path.size()):
			var a: Vector3 = Vector3(path[i - 1].x, path[i - 1].y, 454)
			var b: Vector3 = Vector3(path[i].x, path[i].y, 454)
			var axis: Vector3 = (b - a).normalized().cross(Vector3.BACK)
			var from: Vector3 = a
			var width: float = 1.24 - 0.68 * (i - 1.0) / path.size()
			for step: int in range(1, 7):
				var to: Vector3 = a.lerp(b, step / 6.0)
				if step != 6:
					to += axis * _rng.randf_range(-0.7, 0.7)
				var next: float = width * 0.91
				_triangle(from + axis * width, from - axis * width, to + axis * next, Vector3.BACK, Color("#ffdab6"))
				_triangle(to + axis * next, from - axis * width, to - axis * next, Vector3.BACK, Color("#9b91ad"))
				from = to
				width = next


func _wrist_rest(mats: Dictionary) -> void:
	# 包扎带依照皮垫圆柱曲率绕到背面，错开断线处。
	var angles: Array[float] = [-0.24, 0.09, -0.31]
	for i: int in range(angles.size()):
		var tape_axis: Basis = Basis(Vector3.BACK, angles[i])
		var tape: Material = mats[&"rubber"] if i != 1 else mats[&"satin"]
		var middle: Vector3 = Vector3(328 + 32 * i, 714, 560)
		_parts.disc(middle, 32 + i, 40, tape, tape_axis * Detail.ACROSS)
		for offset: int in [-15, 11]:
			_parts.disc(middle + tape_axis.x * offset, 32.8 + i, 3, mats[&"bezel"], tape_axis * Detail.ACROSS)
	_chip(Vector3(268, 716, 591), Basis(Vector3.BACK, -0.08), 116, 25, HIDE)
	_chip(Vector3(426, 710, 591), Basis(Vector3.BACK, 0.12), 64, 16, HIDE)
	_chip(Vector3(-376, 720, 591), Basis(Vector3.BACK, 0.08), 147, 19, HIDE)
	_chip(Vector3(-305, 707, 591), Basis.IDENTITY, 68, 5, HIDE)
	_chip(Vector3(-84, 702, 590), Basis.IDENTITY, 112, 6, HIDE)
	for x: int in [-410, -395, -376, -359]:
		_parts.wire(PackedVector3Array([Vector3(x, 724, 589), Vector3(x + 7, 716, 593),
			Vector3(x + 15, 707, 590)]), 2.2, mats[&"stitch"])


func _edge_wear(deck: Vector3, tilt: float, thickness: float) -> void:
	var flat: Basis = Basis.IDENTITY
	var vertical: Basis = Basis(Vector3.BACK, PI * 0.5)
	# 灯箱压边、旁路线孔、滚筒检修边和纸币槽。
	_chip(Vector3(-560, 1792, 478), vertical, 148, 20)
	_chip(Vector3(-543, 1753, 478), vertical, 55, 5)
	_chip(Vector3(-480, 1703, 478), flat, 161, 13)
	_chip(Vector3(-296, 1927, 478), flat, 142, 9)
	_chip(Vector3(405, 1702, 478), flat, 157, 12)
	_chip(Vector3(558, 1733, 478), vertical, 69, 21)
	_chip(Vector3(-445, 1613, 476), flat, 88, 8)
	_chip(Vector3(-390, 1521, 465), vertical, 141, 11)
	_chip(Vector3(394, 1230, 465), vertical, 65, 5)
	_chip(Vector3(-287, 1159, 465), flat, 162, 12)
	_chip(Vector3(207, 1161, 465), flat, 76, 6)
	_chip(Vector3(-480, 916, 463), flat, 103, 6)
	_chip(Vector3(446, 1001, 476), flat, 65, 5)
	# 斜台两端，手腕和硬币常碰的位置。
	var slope: Basis = Basis(Vector3.RIGHT, tilt - PI * 0.5)
	var front: Vector3 = (deck + slope.z * (thickness * 0.5 + 0.001)) / Detail.MM
	_chip(front - slope.x * 557, slope * vertical, 127, 23)
	_chip(front + slope.x * 546 + slope.y * 24, slope * vertical, 76, 16)
	_chip(front + slope * Vector3(343, 75, 0), slope, 209, 9)
	_chip(front + slope * Vector3(-211, 75, 0), slope, 103, 11)
	# 下门的碰撞与钱斗前唇的刮削。
	_chip(Vector3(-505, 512, 452), vertical, 124, 28)
	_chip(Vector3(-385, 452, 452), flat, 189, 15)
	_chip(Vector3(242, 454, 452), flat, 122, 13)
	_chip(Vector3(506, 576, 452), vertical, 86, 18)
	_chip(Vector3(-352, 252, 584), flat, 204, 12)
	_chip(Vector3(-102, 225, 584), flat, 115, 10)
	_chip(Vector3(286, 224, 584), flat, 162, 10)
	_chip(Vector3(486, 313, 582), vertical, 74, 21)


# 每一截漆边由暗色缺口、氧化层和磨亮的内芯组成，边沿断续并带少量碎屑。
func _chip(at: Vector3, axes: Basis, span: float, width: float, core: Color = IRON) -> void:
	var steps: int = maxi(9, roundi(span / 1.45))
	# 保留撕口和拆装位置，收窄碎漆边缘，露钢主要在折角处可见。
	if core == IRON:
		width *= 0.68
	var prev: PackedVector3Array = PackedVector3Array()
	var phase: float = _rng.randf_range(0.0, TAU)
	var lobes: float = _rng.randf_range(1.0, 3.4)
	var drift: float = _rng.randf_range(-0.38, 0.38)
	for i: int in range(steps + 1):
		var t: float = float(i) / steps
		var grain: float = sin(phase + t * TAU * lobes)
		var radius: float = width * (0.31 + 0.26 * grain) * _rng.randf_range(0.52, 1.18)
		radius *= smoothstep(0.0, 0.16, minf(t, 1.0 - t))
		var offset: float = drift * (t - 0.5) + _rng.randf_range(-0.068, 0.068)
		var point: Vector3 = at + axes.x * ((t - 0.5) * span) + axes.y * offset * width
		var band: PackedVector3Array = PackedVector3Array()
		for fraction: float in [-1.0, -0.70, -0.26, 0.66, 1.0]:
			band.append(point + axes.y * fraction * radius)
		if i > 0 and (grain > -0.6 or _rng.randf() < 0.16):
			var colors: Array[Color] = [SHADOW, OXIDE, core.darkened(_rng.randf_range(0.0, 0.36)), SHADOW]
			for j: int in range(4):
				_triangle(prev[j], prev[j + 1], band[j], axes.z, colors[j])
				_triangle(band[j], prev[j + 1], band[j + 1], axes.z, colors[j])
			if _rng.randf() < 0.27:
				var side: float = -1.0 if _rng.randf() < 0.5 else 1.0
				var flake: Vector3 = point + axes.y * width * side * _rng.randf_range(0.34, 0.63)
				var across: Vector3 = axes.x * _rng.randf_range(0.5, 1.65)
				var up: Vector3 = axes.y * _rng.randf_range(0.32, 1.22)
				_triangle(flake - across, flake + up, flake + across, axes.z, core)
				_triangle(flake + across, flake - up, flake - across, axes.z, OXIDE)
		prev = band


func _triangle(a: Vector3, b: Vector3, c: Vector3, normal: Vector3, color: Color) -> void:
	_scars.set_color(color)
	_scars.set_normal(normal)
	_scars.add_vertex(a * Detail.MM)
	_scars.add_vertex(b * Detail.MM)
	_scars.add_vertex(c * Detail.MM)
