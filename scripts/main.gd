extends Node3D

@onready var _room: Node3D = $Room
@onready var _machine: Node3D = $VendingMachineRoot
@onready var _table: Node3D = $TearTableRoot
@onready var _tray: Node3D = $CashoutTrayRoot

var _boxes: Dictionary = {}
var _ink: StandardMaterial3D = _finish("10101b")
var _steel: StandardMaterial3D = _finish("454760", 0.36, 0.45)
var _brass: StandardMaterial3D = _finish("d89950", 0.38, 0.48)
var _ivory: StandardMaterial3D = _lit("ffe3ac", 0.86)
var _violet: StandardMaterial3D = _lit("bb5aff", 1.3)
var _blue: StandardMaterial3D = _lit("589cff", 1.22)
var _mint: StandardMaterial3D = _lit("55ffda", 0.95)


func _ready() -> void:
	_build_room()
	_build_machine()
	_build_table()
	_build_cashout()


func _build_room() -> void:
	_box(_room, Vector3(0, -0.05, 1), Vector3(8, 0.1, 6), _finish("272335", 0.4))
	_box(_room, Vector3(0, 1.7, -0.55), Vector3(8, 3.4, 0.12), _ink)
	for side: int in [-1, 1]:
		_box(_room, Vector3(side * 3.9, 1.7, 1.5), Vector3(0.1, 3.4, 4), _ink)

	var bricks: Array[StandardMaterial3D] = [_finish("493442"), _finish("3c3041"), _finish("463344")]
	for row: int in range(13):
		for col: int in range(-7, 8):
			var x: float = (col + 0.5 * (row % 2)) * 0.48
			var brick: StandardMaterial3D = bricks[(row * 7 + col * col + col) % 3]
			_box(_room, Vector3(x, 0.68 + row * 0.165, -0.47), Vector3(0.471, 0.156, 0.06), brick)
	for x: float in [-2.49, -0.9, 0.9, 2.49]:
		_cylinder(_room, Vector3(x, 1.6, -0.38), 0.031, 3.2, _steel)
		for y: float in [0.74, 1.62, 2.46]:
			_cylinder(_room, Vector3(x, y, -0.38), 0.045, 0.046, _brass)

	# 冷色灯管上方留出墙面反光，前方补光保证暗色机柜轮廓清楚。
	_box(_room, Vector3(0, 2.21, -0.29), Vector3(3.96, 0.15, 0.24), _ink)
	for side: int in [-1, 1]:
		var tint: Color = Color("b243ff") if side == -1 else Color("396fff")
		var center: Vector3 = Vector3(side * 0.98, 2.21, -0.15)
		_box(_room, center, Vector3(1.91, 0.034, 0.034), _violet if side == -1 else _blue)
		_halo(_room, center + Vector3.BACK * 0.025, Vector2(2.8, 0.45), tint)
		_light(_room, center + Vector3(0, -0.15, 0.32), tint, 2.0, 1.65)
	_light(_room, Vector3(0.1, 1.9, 1.8), Color("b9c9ff"), 1.25, 3.6)

	# 吧台背柜和瓶子只作轮廓点缀。
	var glass: Array[StandardMaterial3D] = [_finish("37706a"), _finish("984b29"), _finish("5d4559")]
	for side: int in [-1, 1]:
		var shelf_x: float = side * 1.74
		_box(_room, Vector3(shelf_x, 1.55, -0.24), Vector3(1.37, 0.064, 0.39), _steel)
		_box(_room, Vector3(shelf_x, 1.514, -0.06), Vector3(1.31, 0.009, 0.018), _brass)
		for i: int in range(7):
			var x: float = shelf_x + (i - 3) * 0.167
			var h: float = 0.19 + 0.032 * ((i * 5) % 3)
			var bottle: StandardMaterial3D = glass[i % 3]
			_cylinder(_room, Vector3(x, 1.58 + h / 2, -0.23), 0.049, h, bottle)
			_cylinder(_room, Vector3(x, 1.58 + h, -0.23), 0.023, 0.19, bottle)
			_cylinder(_room, Vector3(x, 1.68, -0.23), 0.05, 0.085, _brass)


func _build_machine() -> void:
	var shell: StandardMaterial3D = _finish("2c2948", 0.43, 0.2)
	_box(_machine, Vector3(0, 1, 0), Vector3(1.46, 2, 0.72), shell)
	_box(_machine, Vector3(0, 1.29, 0.36), Vector3(1.37, 1.39, 0.05), _steel)
	_box(_machine, Vector3(0, 1.29, 0.39), Vector3(1.32, 1.35, 0.03), _ink)
	for side: int in [-1, 1]:
		_box(_machine, Vector3(0.705 * side, 1.13, 0.367), Vector3(0.016, 1.63, 0.02), _violet if side < 0 else _blue)
		_box(_machine, Vector3(0.545 * side, 1.82, 0.418), Vector3(0.09, 0.09, 0.018), _ivory).rotation.z = PI / 4
	_box(_machine, Vector3(0, 1.82, 0.41), Vector3(1.26, 0.234, 0.012), _finish("642868"))
	_text(_machine, "PULL  TABS", Vector3(0, 1.82, 0.423), 0.165, _ivory)
	_box(_machine, Vector3(0, 1.68, 0.415), Vector3(1.26, 0.008, 0.02), _violet)

	_lane(-0.417, "KARROTS", "$1", "f37738")
	_lane(0.0, "GOLD RUSH", "$2", "ffc247")
	_lane(0.417, "ROYAL FIVE", "$5", "b48aff")

	_box(_machine, Vector3(0, 0.745, 0.43), Vector3(1.25, 0.145, 0.1), _steel)
	_box(_machine, Vector3(0, 0.747, 0.487), Vector3(1.14, 0.072, 0.02), _ink)
	_box(_machine, Vector3(0, 0.781, 0.499), Vector3(1.1, 0.006, 0.01), _mint)
	for i: int in range(5):
		_box(_machine, Vector3(0, 0.29 + i * 0.042, 0.365), Vector3(0.78, 0.018, 0.015), _ink)


func _lane(x: float, title: String, price: String, tint: String) -> void:
	var accent: StandardMaterial3D = _lit(tint, 0.78)
	var panel: StandardMaterial3D = _finish(tint)
	panel.albedo_color = panel.albedo_color.darkened(0.57)
	_box(_machine, Vector3(x, 1.253, 0.419), Vector3(0.396, 0.79, 0.03), panel)
	_box(_machine, Vector3(x, 1.58, 0.438), Vector3(0.396, 0.13, 0.012), accent)
	_text(_machine, title, Vector3(x, 1.58, 0.451), 0.061, _ink)
	# 三列票仓中重复的票边和面额牌。
	for i: int in range(8):
		_box(_machine, Vector3(x, 1.09 + 0.052 * i, 0.443), Vector3(0.3, 0.035, 0.014), accent)
	_box(_machine, Vector3(x, 1.274, 0.455), Vector3(0.224, 0.224, 0.014), _ink).rotation.z = PI / 4
	_text(_machine, price, Vector3(x, 1.274, 0.469), 0.121, _ivory)
	_box(_machine, Vector3(x, 0.954, 0.45), Vector3(0.24, 0.119, 0.043), _ink)
	_box(_machine, Vector3(x, 0.954, 0.484), Vector3(0.205, 0.083, 0.033), accent)
	_text(_machine, "PUSH", Vector3(x, 0.954, 0.506), 0.045, _ink)


func _build_table() -> void:
	# 以碰撞盒为准，根节点原点即桌面中心。
	var collider: CollisionShape3D = $TearTableRoot/TableBody/CollisionShape3D
	var top: BoxShape3D = collider.shape as BoxShape3D
	var wood: StandardMaterial3D = _finish("91553b")
	wood.albedo_texture = _grain()
	# 桌垫与碰撞面齐平，避免薄票片落入垫内。
	_box(_table, collider.position + Vector3.DOWN * 0.004, top.size, wood)
	for side: int in [-1, 1]:
		_box(_table, Vector3(side * 0.65, -0.47, 0), Vector3(0.09, 0.78, 0.81), _steel)

	var felt: StandardMaterial3D = _finish("263a3e", 0.95)
	felt.metallic_specular = 0.18
	_box(_table, Vector3(0, -0.002, 0.025), Vector3(1.04, 0.004, 0.68), felt)
	for side: int in [-1, 1]:
		_box(_table, Vector3(0, 0, 0.025 + side * 0.309), Vector3(0.98, 0.001, 0.003), _brass)
		_box(_table, Vector3(side * 0.49, 0, 0.025), Vector3(0.003, 0.001, 0.62), _brass)
		for end: int in [-1, 1]:
			var corner: Vector3 = Vector3(side * 0.49, 0.001, 0.025 + end * 0.309)
			_box(_table, corner, Vector3(0.026, 0.001, 0.026), _brass).rotation.y = PI / 4

	_cylinder(_table, Vector3(-0.62, 0.022, -0.31), 0.118, 0.044, _steel)
	_cylinder(_table, Vector3(-0.62, 0.345, -0.31), 0.015, 0.63, _brass)
	_box(_table, Vector3(-0.46, 0.65, -0.31), Vector3(0.34, 0.022, 0.022), _brass)
	_cylinder(_table, Vector3(-0.3, 0.585, -0.31), 0.15, 0.142, _steel, 0.068)
	_cylinder(_table, Vector3(-0.3, 0.51, -0.31), 0.15, 0.012, _brass)
	_cylinder(_table, Vector3(-0.3, 0.499, -0.31), 0.133, 0.012, _ivory)
	var lamp: SpotLight3D = SpotLight3D.new()
	_table.add_child(lamp)
	lamp.position = Vector3(-0.3, 0.48, -0.31)
	lamp.look_at(_table.global_position)
	lamp.light_color = Color("ffbd79")
	lamp.light_energy = 1.7
	lamp.spot_range = 1.65
	lamp.spot_angle = 57.0
	lamp.spot_angle_attenuation = 0.85
	lamp.shadow_enabled = true
	_light(_table, Vector3(-0.3, 0.45, -0.31), Color("ffac5c"), 0.55, 0.83)


func _build_cashout() -> void:
	var enamel: StandardMaterial3D = _finish("23424c", 0.38)
	_box(_tray, Vector3(0, -0.48, 0), Vector3(1.22, 0.84, 0.88), _steel)
	_box(_tray, Vector3(0, -0.03, 0), Vector3(1.29, 0.06, 0.93), _ink)
	_box(_tray, Vector3(0, 0.22, -0.29), Vector3(0.99, 0.44, 0.25), enamel)
	_box(_tray, Vector3(0, 0.306, -0.16), Vector3(0.92, 0.206, 0.023), _ink)
	_text(_tray, "CASH  OUT", Vector3(0, 0.306, -0.14), 0.122, _mint)
	_box(_tray, Vector3(0, 0.118, -0.147), Vector3(0.73, 0.11, 0.04), _ink)
	_box(_tray, Vector3(0, 0.166, -0.12), Vector3(0.72, 0.009, 0.01), _mint)
	_halo(_tray, Vector3(0, 0.167, -0.1), Vector2(1.0, 0.16), Color("42eecd"))
	_light(_tray, Vector3(0, 0.31, 0.16), Color("57fada"), 0.72, 0.99)

	_box(_tray, Vector3(0, 0.02, 0.134), Vector3(0.93, 0.04, 0.56), enamel)
	for side: int in [-1, 1]:
		var x: float = side * 0.455
		_box(_tray, Vector3(x, 0.065, 0.134), Vector3(0.033, 0.092, 0.57), _steel)
		_box(_tray, Vector3(x, 0.113, 0.134), Vector3(0.034, 0.009, 0.57), _brass)
	_box(_tray, Vector3(0, 0.055, 0.433), Vector3(0.943, 0.075, 0.028), _brass)
	for i: int in range(-5, 6):
		_box(_tray, Vector3(i * 0.075, 0.041, 0.13), Vector3(0.008, 0.004, 0.43), _steel)


func _finish(color: String, roughness: float = 0.72, metallic: float = 0.0) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(color)
	material.roughness = roughness
	material.metallic = metallic
	return material


func _lit(color: String, energy: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = _finish("090811")
	material.emission_enabled = true
	material.emission = Color(color)
	material.emission_energy_multiplier = energy
	return material


func _grain() -> NoiseTexture2D:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.frequency = 0.067
	var texture: NoiseTexture2D = NoiseTexture2D.new()
	texture.width = 64
	texture.height = 512
	texture.noise = noise
	return texture


func _mesh(parent: Node3D, pos: Vector3, shape: PrimitiveMesh, mat: StandardMaterial3D) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	shape.material = mat
	part.mesh = shape
	part.position = pos
	parent.add_child(part)
	return part


func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: StandardMaterial3D) -> MeshInstance3D:
	# 墙砖、票边和托盘等相同尺寸与材质的部件共享网格。
	var key: Array = [size, mat]
	var box: BoxMesh = _boxes.get(key) as BoxMesh
	if box == null:
		box = BoxMesh.new()
		box.size = size
		_boxes[key] = box
	return _mesh(parent, pos, box, mat)


func _cylinder(parent: Node3D, pos: Vector3, radius: float, height: float, mat: StandardMaterial3D, top: float = -1.0) -> void:
	var cylinder: CylinderMesh = CylinderMesh.new()
	cylinder.height = height
	cylinder.bottom_radius = radius
	cylinder.top_radius = radius if top < 0 else top
	cylinder.radial_segments = 24
	_mesh(parent, pos, cylinder, mat)


func _text(parent: Node3D, caption: String, pos: Vector3, size: float, mat: StandardMaterial3D) -> void:
	var letters: TextMesh = TextMesh.new()
	letters.text = caption
	letters.font_size = 64
	letters.pixel_size = size / 64.0
	letters.depth = 0.004
	_mesh(parent, pos, letters, mat)


func _light(parent: Node3D, pos: Vector3, tint: Color, energy: float, radius: float) -> void:
	var light: OmniLight3D = OmniLight3D.new()
	light.light_color = tint
	light.light_energy = energy
	light.omni_range = radius
	light.position = pos
	parent.add_child(light)


# Godot 4.3 的兼容渲染器不提供屏幕辉光，用柔和的加色渐变补足灯管周围的光晕。
func _halo(parent: Node3D, pos: Vector3, size: Vector2, tint: Color) -> void:
	var gradient: Gradient = Gradient.new()
	gradient.colors = PackedColorArray([Color(tint, 0.54), Color(tint, 0.0)])
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = texture
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var quad: QuadMesh = QuadMesh.new()
	quad.size = size
	_mesh(parent, pos, quad, mat).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
