extends RefCounted

## 以底面为基准。边花与微防滑齿纹沿车削网格的 U 方向连续绕过倒角，标贴落在阶梯内凹肩台下方并正对玩家。
const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")
const HEIGHT: float = 0.0052
const INLAY_RES: int = 512
const COLORS: Dictionary = {
	5: ["c82643", "fff4de", "fec35a"], 25: ["139761", "67fa9a", "fff6d9"],
	50: ["1b5ea8", "7fd2ff", "fff3cf"], 100: ["1b1b24", "ffc344", "ebedf7"],
	250: ["b8213e", "ff8aa0", "ffe69c"], 500: ["7b32b8", "dac1ff", "ffc651"],
	1000: ["124c76", "90ffff", "ffe79d"]
}
# 真实复合粘土筹码剖面：外缘微倒角 + 阶梯肩台 + 装饰细凹槽 + 深内凹标贴井。
const PROFILE: PackedVector2Array = [
	Vector2(0.0148, 0.00056), Vector2(0.0155, 0.00056), Vector2(0.0159, 0.00018),
	Vector2(0.0163, 0.0), Vector2(0.0182, 0.0), Vector2(0.01865, 0.00024),
	Vector2(0.0191, 0.0), Vector2(0.02315, 0.0), Vector2(0.02378, 0.00028),
	Vector2(0.024, 0.00072), Vector2(0.024, 0.00448), Vector2(0.02378, 0.00492),
	Vector2(0.02315, HEIGHT), Vector2(0.0191, HEIGHT), Vector2(0.01865, HEIGHT - 0.00024),
	Vector2(0.0182, HEIGHT), Vector2(0.0163, HEIGHT), Vector2(0.0159, HEIGHT - 0.00018),
	Vector2(0.0155, HEIGHT - 0.00056), Vector2(0.0148, HEIGHT - 0.00056)
]

var _geo: Geometry = Geometry.new()
var _clay: Dictionary = {}
var _labels: Dictionary = {}
var _baked_values: Dictionary = {}
var _queued_owners: Dictionary = {}


func clay(tier: int) -> StandardMaterial3D:
	if _clay.has(tier):
		return _clay[tier] as StandardMaterial3D
	var palette: Array = COLORS[tier]
	var base_col: Color = Color(palette[0])
	var edge: Image = Image.create(1024, 160, false, Image.FORMAT_RGB8)
	edge.fill(base_col)
	# 边缘 6 组双色复合边花条纹
	var pitch: float = 1024.0 / 6.0
	for i: int in range(6):
		var x: int = roundi(i * pitch) + 22
		edge.fill_rect(Rect2i(x + 30, 18, 16, 124), Color(palette[1]))
		edge.fill_rect(Rect2i(x + 49, 18, 28, 124), Color(palette[2]))
		edge.fill_rect(Rect2i(x + 80, 18, 16, 124), Color(palette[1]))
	# 侧壁微防滑竖向齿纹（提升真实粘土复合筹码的触感与边缘反光层次）
	for x: int in range(1024):
		var knurl: float = 1.0 - 0.11 * (0.5 + 0.5 * sin(float(x) * TAU * 72.0 / 1024.0))
		for y: int in range(56, 104):
			var c: Color = edge.get_pixel(x, y)
			edge.set_pixel(x, y, Color(c.r * knurl, c.g * knurl, c.b * knurl))
	# 上下肩台细凹槽暗线
	var groove_col: Color = base_col.darkened(0.42)
	for y: int in [34, 35, 124, 125]:
		edge.fill_rect(Rect2i(0, y, 1024, 1), groove_col)
	edge.generate_mipmaps()
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	Surfaces.new().apply(mat, &"powder", 0.22)
	mat.albedo_texture = ImageTexture.create_from_image(edge)
	mat.roughness = 0.85
	mat.metallic_specular = 0.24
	mat.emission_enabled = true
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	mat.emission = Color.WHITE
	mat.emission_energy_multiplier = 0.30
	_clay[tier] = mat
	return mat


func body_mesh() -> Mesh:
	return _geo.lathe(PROFILE, 56)


func build(parent: Node3D, value: int, level: int, tier: int = 0) -> Node3D:
	var chip: Node3D = Node3D.new()
	chip.name = "Chip_%d_%d" % [level, value]
	chip.position.y = level * HEIGHT
	parent.add_child(chip)
	var effective_tier: int = tier if tier > 0 else (value if COLORS.has(value) else 100)
	var rim: MeshInstance3D = MeshInstance3D.new()
	rim.name = "Clay"
	rim.mesh = body_mesh()
	rim.material_override = clay(effective_tier)
	# 仅旋转外圈粘土边条，顶面面额标贴保持正对玩家清晰可读
	rim.rotation.y = fmod(level * 0.47 + sin(level * 7.3 + value) * 0.32, TAU)
	chip.add_child(rim)
	var badge: StandardMaterial3D = _inlay(value, effective_tier, chip)
	for side: int in [-1, 1]:
		var label: MeshInstance3D = MeshInstance3D.new()
		label.name = "Inlay" if side == 1 else "ReverseInlay"
		label.mesh = _geo.rounded_disc(Vector2.ONE * 0.0312, 0.0156, 16)
		label.rotation.x = -side * PI / 2
		label.position.y = HEIGHT * 0.5 + side * 0.00208
		label.material_override = badge
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chip.add_child(label)
	return chip


func _inlay(value: int, tier: int, owner: Node) -> StandardMaterial3D:
	var key: Array = [value, tier]
	if _labels.has(key):
		var existing: StandardMaterial3D = _labels[key] as StandardMaterial3D
		if not bool(_baked_values.get(key, false)) and DisplayServer.get_name() != "headless":
			var prev_owner: Variant = _queued_owners.get(key)
			if prev_owner == null or not is_instance_valid(prev_owner):
				_queued_owners[key] = owner
				Surfaces.enqueue_viewport_bake(owner, Vector2i(INLAY_RES, INLAY_RES),
					Inlay.new.bind(value, tier), _set_inlay.bind(existing, _baked_values, key),
					0, true, owner.is_inside_tree)
		return existing
	var badge: StandardMaterial3D = StandardMaterial3D.new()
	badge.roughness = 0.46
	badge.metallic_specular = 0.14
	badge.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	badge.emission_enabled = true
	badge.emission = Color.WHITE
	badge.emission_energy_multiplier = 0.22
	badge.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	# 预留自定义高清贴图替换点（chip_inlay_v2_*.png），默认使用 512px 极简高清程序化烘焙。
	var custom_path: String = "res://assets/textures/blackjack/chip_inlay_v2_%d.png" % value
	if ResourceLoader.exists(custom_path):
		badge.albedo_texture = load(custom_path) as Texture2D
		_baked_values[key] = true
		_labels[key] = badge
		return badge
	var placeholder: Image = Image.create(1, 1, false, Image.FORMAT_RGBA8)
	placeholder.fill(Color("faf1dc"))
	badge.albedo_texture = ImageTexture.create_from_image(placeholder)
	if COLORS.has(value):
		_labels[key] = badge
	if DisplayServer.get_name() != "headless":
		_queued_owners[key] = owner
		Surfaces.enqueue_viewport_bake(owner, Vector2i(INLAY_RES, INLAY_RES),
			Inlay.new.bind(value, tier), _set_inlay.bind(badge, _baked_values, key),
			0, true, owner.is_inside_tree)
	return badge


static func _set_inlay(texture: ImageTexture, badge: StandardMaterial3D, baked_map: Dictionary, key: Array) -> void:
	badge.albedo_texture = texture
	baked_map[key] = true


class Inlay extends Control:
	var amount: int
	var tier_id: int
	var font: SystemFont = SystemFont.new()

	func _init(value: int, tier: int = 100) -> void:
		amount = value
		tier_id = tier
		font.font_names = PackedStringArray(["Segoe UI", "Arial", "DejaVu Sans", "Georgia"])
		font.font_weight = 900

	func _draw() -> void:
		var center: Vector2 = Vector2.ONE * (INLAY_RES * 0.5)
		var palette: Array = COLORS.get(tier_id, COLORS[100]) as Array
		var ring_fill: Color = Color(palette[0]).darkened(0.26)
		var gold: Color = Color("e2b95b")
		var bright_gold: Color = Color("fff0be")
		var ivory: Color = Color("faf1dc")
		var ink: Color = Color("16131d")
		var edge_ink: Color = Color("121018")

		# 外圈深色底环 + 极简双细金线环 + 四方位几何小菱形刻度（缩小后依然锐利不糊）
		draw_rect(Rect2(0, 0, INLAY_RES, INLAY_RES), edge_ink)
		draw_circle(center, 250.0, ring_fill)
		draw_arc(center, 244.0, 0.0, TAU, 128, gold, 6.5, true)
		draw_arc(center, 206.0, 0.0, TAU, 128, gold, 5.5, true)
		for i: int in range(4):
			var angle: float = i * PI * 0.5
			draw_set_transform(center, angle)
			# 四向极简小菱形 + 两侧细短金刻度
			draw_colored_polygon(PackedVector2Array([
				Vector2(0, -236), Vector2(10, -225), Vector2(0, -214), Vector2(-10, -225)
			]), bright_gold)
		for i: int in range(4):
			var diag: float = (i + 0.5) * PI * 0.5
			draw_set_transform(center, diag)
			draw_line(Vector2(0, -232), Vector2(0, -218), gold, 3.5, true)
		draw_set_transform(Vector2.ZERO)

		# 象牙白高对比中心盘面 + 细腻内阴影环
		draw_circle(center, 198.0, ivory)
		draw_arc(center, 195.0, 0.0, TAU, 128, Color("d8c8a2"), 3.0, true)

		# 居中粗体大号高对比面额数字（去除 ROYAL 与繁琐小字）
		var digits: String = "$%d" % amount
		var base_px: int = 162
		if digits.length() == 3:
			base_px = 152
		elif digits.length() == 4:
			base_px = 132
		elif digits.length() >= 5:
			base_px = clampi(roundi(500.0 / float(digits.length())), 66, 114)
		var size_vec: Vector2 = font.get_string_size(digits, HORIZONTAL_ALIGNMENT_LEFT, -1, base_px)
		var scale_x: float = minf(1.0, 332.0 / maxf(1.0, size_vec.x))
		var baseline_y: float = center.y + float(base_px) * 0.355
		draw_set_transform(Vector2(center.x, baseline_y), 0.0, Vector2(scale_x, 1.0))
		draw_string(font, Vector2(-size_vec.x * 0.5, 0.0), digits, HORIZONTAL_ALIGNMENT_LEFT, -1, base_px, ink)
		draw_set_transform(Vector2.ZERO)
