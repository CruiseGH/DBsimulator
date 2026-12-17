extends Node3D

@onready var _room: Node3D = $Room
@onready var _machine: Node3D = $VendingMachineRoot
@onready var _table: Node3D = $TearTableRoot
@onready var _tray: Node3D = $CashoutTrayRoot

const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")

var _geo: Geometry = Geometry.new()
var _surfaces: Surfaces = Surfaces.new()
var _ink: StandardMaterial3D = _finish("10101b")
var _steel: StandardMaterial3D = _finish("454760", 0.36, 0.45)
var _brass: StandardMaterial3D = _finish("d89950", 0.38, 0.48)
var _ivory: StandardMaterial3D = _lit("ffe3ac", 0.86)
var _violet: StandardMaterial3D = _lit("bb5aff", 1.3)
var _blue: StandardMaterial3D = _lit("589cff", 1.22)
var _mint: StandardMaterial3D = _lit("55ffda", 0.95)
var _glass: StandardMaterial3D = _finish("a6d5ee", 0.12)
var _amber: StandardMaterial3D = _lit("ffa73c", 0.95)
var _shell: StandardMaterial3D = _finish("2c2948", 0.43, 0.2)


func _ready() -> void:
	_surfaces.apply(_steel, &"brushed", 0.13)
	_surfaces.apply(_brass, &"brushed", 0.10)
	_surfaces.apply(_shell, &"powder", 0.11)
	_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass.albedo_color.a = 0.085
	_build_room()
	_build_machine()
	_build_table()
	_build_cashout()
	for root: Node3D in [_room, _machine, _table, _tray]:
		_batch_repeats(root)


func _build_room() -> void:
	var flooring: StandardMaterial3D = _finish("272335", 0.49)
	_surfaces.apply(flooring, &"floor", 0.33)
	_mesh(_room, Vector3(0, 0, 1), _geo.plane(Vector2(8, 6)), flooring)
	_box(_room, Vector3(0, 1.7, -0.55), Vector3(8, 3.4, 0.12), _ink, 0)
	_box(_room, Vector3(0, 0.105, -0.437), Vector3(7.8, 0.21, 0.12), _steel, 0.015)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 790
	var bricks: Array[StandardMaterial3D] = [_finish("493442"), _finish("3c3041"), _finish("463344")]
	var brick: Mesh = _geo.box(Vector3(0.471, 0.156, 0.06), 0.005)
	for tone: int in range(3):
		_surfaces.apply(bricks[tone], &"brick", 0.5)
		var transforms: Array[Transform3D] = []
		for row: int in range(16):
			for col: int in range(-7, 8):
				if (row * 7 + col * col + col) % 3 != tone:
					continue
				var x: float = (col + 0.5 * (row % 2)) * 0.48
				var pos: Vector3 = Vector3(x, 0.29 + row * 0.165, -0.47 + rng.randf_range(-0.003, 0.003))
				transforms.append(Transform3D(Basis.IDENTITY, pos))
		_batch(_room, "Brickwork%d" % tone, brick, bricks[tone], transforms)
	var bottles: Array[StandardMaterial3D] = [_finish("37706a", 0.14), _finish("984b29", 0.16), _finish("5d4559", 0.12)]
	for side: int in [-1, 1]:
		_box(_room, Vector3(side * 3.9, 1.7, 1.5), Vector3(0.1, 3.4, 4), _ink, 0)
		_pipe(side * 0.997, side)
		_pipe(side * 2.49, side)
		_shelf(side, bottles)
	_neon()


func _pipe(x: float, side: int) -> void:
	var pipe: Node3D = _mount(_room, "Pipe%d" % roundi(x * 100), Vector3(x, 0, -0.375))
	_rod(pipe, Vector3(0, 0.21, 0), Vector3(0, 2.495, 0), 0.031, _steel)
	for y: float in [0.74, 1.62, 2.46]:
		_box(pipe, Vector3(0, y, -0.054), Vector3(0.14, 0.055, 0.064), _steel)
		_rod(pipe, Vector3(0, y - 0.024, 0), Vector3(0, y + 0.024, 0), 0.042, _brass)
		_rod(pipe, Vector3(0, y - 0.009, 0), Vector3(0, y + 0.009, 0), 0.049, _steel)
	var bend: PackedVector3Array = []
	for i: int in range(13):
		var angle: float = i * PI / 24
		bend.append(Vector3(side * 0.114 * (1 - cos(angle)), 2.495 + sin(angle) * 0.114, 0))
	bend.append(Vector3(side * 0.47, 2.609, 0))
	_mesh(pipe, Vector3.ZERO, _geo.tube(bend, 0.031), _steel)
	if absf(x) < 1:
		var dial: Vector3 = Vector3(0, 1.303, 0.07)
		_rod(pipe, dial - Vector3.BACK * 0.058, dial, 0.071, _brass)
		_rod(pipe, dial, dial + Vector3.BACK * 0.006, 0.058, _ink)
		for i: int in range(7):
			var a: float = (i - 3) * 0.639
			var tick: Vector3 = Vector3(sin(a) * 0.046, cos(a) * 0.046, 0.01)
			_box(pipe, dial + tick, Vector3(0.004, 0.011, 0.004), _brass, 0).rotation.z = -a
		_box(pipe, dial + Vector3(0.011, 0.012, 0.014), Vector3(0.005, 0.053, 0.004), _ivory, 0).rotation.z = -0.71


func _neon() -> void:
	_box(_room, Vector3(0, 2.21, -0.3), Vector3(3.96, 0.173, 0.193), _ink, 0.015)
	for side: int in [-1, 1]:
		var hood: Vector3 = Vector3(0, 2.21 + side * 0.081, -0.197)
		_box(_room, hood, Vector3(3.95, 0.019, 0.162), _steel).rotation.x = -side * 0.34
		_box(_room, Vector3(side * 1.967, 2.21, -0.25), Vector3(0.054, 0.196, 0.245), _steel, 0.012)
		var tint: Color = Color("b243ff") if side == -1 else Color("396fff")
		var center: Vector3 = Vector3(side * 0.98, 2.21, -0.15)
		_rod(_room, center - Vector3.RIGHT * 0.955, center + Vector3.RIGHT * 0.955, 0.019, _violet if side == -1 else _blue)
		for end: int in [-1, 1]:
			_box(_room, center + Vector3(end * 0.947, 0, -0.016), Vector3(0.049, 0.076, 0.095), _steel, 0.01)
		_halo(_room, center + Vector3.BACK * 0.039, Vector2(2.8, 0.45), tint)
		_light(_room, center + Vector3(0, -0.15, 0.32), tint, 2.0, 1.65)
	_light(_room, Vector3(0.1, 1.9, 1.8), Color("b9c9ff"), 1.25, 3.6)


func _shelf(side: int, bottles: Array[StandardMaterial3D]) -> void:
	var shelf: Node3D = _mount(_room, "LeftShelf" if side < 0 else "RightShelf", Vector3(side * 1.74, 1.55, -0.24))
	_box(shelf, Vector3.ZERO, Vector3(1.37, 0.064, 0.39), _steel, 0.009)
	for x: float in [-0.585, 0, 0.585]:
		_rod(shelf, Vector3(x, 0.032, 0.159), Vector3(x, 0.099, 0.159), 0.008, _brass)
		if x != 0:
			_box(shelf, Vector3(x, -0.151, -0.172), Vector3(0.048, 0.257, 0.054), _steel)
			_box(shelf, Vector3(x, -0.138, -0.018), Vector3(0.031, 0.361, 0.031), _steel).rotation.x = 0.87
	_rod(shelf, Vector3(-0.638, 0.097, 0.159), Vector3(0.638, 0.097, 0.159), 0.007, _brass)
	for i: int in range(7):
		var kind: int = (i + side + 1) % 3
		var neck: float = [0.295, 0.251, 0.22][kind]
		var shoulder: float = [0.184, 0.17, 0.137][kind]
		var radius: float = [0.041, 0.052, 0.058][kind]
		var foot: Vector3 = Vector3((i - 3) * 0.167, 0.032, 0.01)
		_turn(shelf, foot, [Vector2.ZERO, Vector2(radius - 0.006, 0), Vector2(radius, 0.009),
			Vector2(radius, shoulder - 0.02), Vector2(radius - 0.003, shoulder - 0.006),
			Vector2(0.025, shoulder + 0.016), Vector2(0.018, shoulder + 0.032),
			Vector2(0.017, neck), Vector2(0, neck)], bottles[(i + 1) % 3], 32)
		_rod(shelf, foot + Vector3.UP * (neck - 0.036), foot + Vector3.UP * neck, 0.02, _steel)
		_rod(shelf, foot + Vector3.UP * (neck - 0.006), foot + Vector3.UP * (neck + 0.011), 0.023, _brass)
		_rod(shelf, foot + Vector3.UP * 0.046, foot + Vector3.UP * 0.112, radius + 0.0025, _brass)
		_rod(shelf, foot + Vector3.UP * 0.071, foot + Vector3.UP * 0.085, radius + 0.005, _shell)


func _build_machine() -> void:
	# 机身连同檐口、护角和底脚限定在 1.46 × 2 × 0.72 内，面板向前伸出。
	_box(_machine, Vector3(0, 1.036, 0), Vector3(1.43, 1.844, 0.716), _shell, 0.04)
	_box(_machine, Vector3(0, 0.092, 0), Vector3(1.39, 0.084, 0.69), _ink, 0.016)
	_box(_machine, Vector3(0, 1.958, 0), Vector3(1.46, 0.052, 0.72), _steel, 0.015)
	_box(_machine, Vector3(0, 1.987, 0), Vector3(1.414, 0.026, 0.67), _shell, 0.009)
	for side: int in [-1, 1]:
		for end: int in [-1, 1]:
			var foot: Vector3 = Vector3(side * 0.589, 0, end * 0.26)
			_rod(_machine, foot, foot + Vector3.UP * 0.027, 0.059, _ink)
			_rod(_machine, foot + Vector3.UP * 0.025, foot + Vector3.UP * 0.057, 0.036, _steel)
			_box(_machine, Vector3(side * 0.705, 1.036, end * 0.325), Vector3(0.05, 1.825, 0.07), _steel, 0.014)
		var door: Node3D = _mount(_machine, "ServiceLeft" if side < 0 else "ServiceRight", Vector3(side * 0.715, 1, 0))
		door.rotation.y = side * PI / 2
		_rim(door, Vector3(0, 0, 0.003), Vector3(0.505, 1.25, 0.006), 0.009, _ink)
		_rod(door, Vector3(0.19, 0, 0), Vector3(0.19, 0, 0.016), 0.026, _brass)
		_box(door, Vector3(0.19, 0, 0.018), Vector3(0.005, 0.025, 0.004), _ink)
		var rail: Vector3 = Vector3(side * 0.696, 1.08, 0.381)
		_box(_machine, rail, Vector3(0.048, 1.685, 0.058), _ink, 0.01)
		_rod(_machine, rail + Vector3(0, -0.802, 0.036), rail + Vector3(0, 0.802, 0.036), 0.011, _violet if side < 0 else _blue)
		_box(_machine, rail + Vector3(0, 0, 0.041), Vector3(0.037, 1.62, 0.026), _glass, 0.009)
		for y: float in [-0.817, -0.25, 0.58, 0.817]:
			_box(_machine, rail + Vector3(0, y, 0.04), Vector3(0.051, 0.039, 0.045), _steel)
			_screw(_machine, rail + Vector3(0, y, 0.063), 0.009)

	_box(_machine, Vector3(0, 1.29, 0.366), Vector3(1.337, 1.385, 0.038), _ink, 0.014)
	_marquee()
	_lane(-0.417, "KARROTS", "$1", "f37738")
	_lane(0.0, "BREW PUB JOE", "$1", "f0b429")
	_lane(0.417, "ONE NATION", "$1", "e03242")
	_lower_panel()


func _marquee() -> void:
	var marquee: Node3D = _mount(_machine, "Marquee", Vector3(0, 1.813, 0.39))
	var backing: StandardMaterial3D = _finish("642868")
	_surfaces.apply(backing, &"marquee", 0.04)
	_box(marquee, Vector3.ZERO, Vector3(1.29, 0.26, 0.019), backing)
	_rim(marquee, Vector3(0, 0, 0.023), Vector3(1.33, 0.298, 0.065), 0.028, _steel)
	_rim(marquee, Vector3(0, 0, 0.056), Vector3(1.304, 0.27, 0.008), 0.006, _brass)
	_text(marquee, "PULL  TABS", Vector3(0, 0, 0.027), 0.161, _ivory)
	for side: int in [-1, 1]:
		var emblem: Vector3 = Vector3(side * 0.543, 0, 0.019)
		_box(marquee, emblem, Vector3(0.107, 0.107, 0.016), _brass, 0.006).rotation.z = PI / 4
		_box(marquee, emblem + Vector3.BACK * 0.016, Vector3(0.081, 0.081, 0.012), _ivory).rotation.z = PI / 4
	_box(marquee, Vector3(0, -0.152, 0.053), Vector3(1.27, 0.008, 0.01), _violet)


func _lane(x: float, title: String, price: String, tint: String) -> void:
	var lane: Node3D = _mount(_machine, title.replace(" ", "_"), Vector3(x, 0, 0))
	var accent: StandardMaterial3D = _lit(tint, 0.82)
	var paper: StandardMaterial3D = _finish(tint, 0.8)
	paper.emission_enabled = true
	paper.emission = Color(tint)
	paper.emission_energy_multiplier = 0.27
	_box(lane, Vector3(0, 1.585, 0.42), Vector3(0.396, 0.116, 0.066), accent, 0.011)
	_text(lane, title, Vector3(0, 1.585, 0.46), 0.057, _ink)
	_rim(lane, Vector3(0, 1.28, 0.431), Vector3(0.401, 0.488, 0.091), 0.021, _steel)
	var tickets: Array[Transform3D] = []
	var folds: Array[Transform3D] = []
	for i: int in range(9):
		var edge: Transform3D = Transform3D(Basis(Vector3.RIGHT, -0.18), Vector3(0, 1.087 + i * 0.048, 0.407))
		tickets.append(edge)
		for side: int in [-1, 1]:
			folds.append(edge.translated_local(Vector3(side * 0.148, 0, 0.019)))
	_batch(lane, "Tickets", _geo.box(Vector3(0.326, 0.04, 0.033), 0.004), paper, tickets)
	_batch(lane, "Perforations", _geo.box(Vector3(0.004, 0.023, 0.004), 0), _ink, folds)
	_box(lane, Vector3(0, 1.064, 0.435), Vector3(0.349, 0.014, 0.028), _brass)
	_box(lane, Vector3(0, 1.28, 0.435), Vector3(0.223, 0.223, 0.009), _brass).rotation.z = PI / 4
	_box(lane, Vector3(0, 1.28, 0.444), Vector3(0.203, 0.203, 0.008), _ink).rotation.z = PI / 4
	_text(lane, price, Vector3(0, 1.28, 0.454), 0.115, _ivory)
	_mesh(lane, Vector3(0, 1.28, 0.467), _geo.quad(Vector2(0.365, 0.45)), _glass)
	_box(lane, Vector3(0, 0.946, 0.413), Vector3(0.397, 0.161, 0.056), _shell, 0.013)
	var button: Node3D = _mount(lane, "PushButton", Vector3(0, 0.946, 0.443))
	_box(button, Vector3.ZERO, Vector3(0.274, 0.13, 0.049), _steel, 0.019).name = "Bezel"
	_box(button, Vector3(0, 0, 0.026), Vector3(0.245, 0.11, 0.02), accent, 0.009).name = "LightRing"
	_box(button, Vector3(0, 0, 0.038), Vector3(0.23, 0.094, 0.018), _ink, 0.008)
	var cap: MeshInstance3D = _box(button, Vector3(0, 0, 0.059), Vector3(0.21, 0.079, 0.042), paper, 0.016)
	cap.name = "Cap"
	_text(cap, "PUSH", Vector3(0, 0, 0.027), 0.044, _ink)


func _lower_panel() -> void:
	var slot: Node3D = _mount(_machine, "TicketOutlet", Vector3(0, 0.749, 0.391))
	_rim(slot, Vector3(0, 0, 0.039), Vector3(1.259, 0.166, 0.112), 0.028, _steel)
	_box(slot, Vector3(0, 0.044, 0.068), Vector3(1.163, 0.009, 0.019), _mint)
	_box(slot, Vector3(0, -0.008, 0.061), Vector3(1.168, 0.086, 0.009), _glass).rotation.x = -0.24
	_rod(slot, Vector3(-0.6, -0.045, 0.081), Vector3(0.6, -0.045, 0.081), 0.009, _steel)
	var vent: Node3D = _mount(_machine, "Louvers", Vector3(-0.266, 0.366, 0.36))
	_box(vent, Vector3.ZERO, Vector3(0.671, 0.295, 0.016), _ink)
	_rim(vent, Vector3(0, 0, 0.01), Vector3(0.695, 0.321, 0.03), 0.034, _steel)
	for i: int in range(5):
		_box(vent, Vector3(0, -0.099 + i * 0.049, 0.027), Vector3(0.618, 0.023, 0.035), _shell).rotation.x = 0.55
	for side: int in [-1, 1]:
		for end: int in [-1, 1]:
			_screw(vent, Vector3(side * 0.326, end * 0.141, 0.025))
	var bill: Node3D = _mount(_machine, "BillAcceptor", Vector3(0.369, 0.381, 0.371))
	_box(bill, Vector3.ZERO, Vector3(0.47, 0.35, 0.055), _steel, 0.022)
	_box(bill, Vector3(0, 0.08, 0.032), Vector3(0.329, 0.098, 0.019), _ink)
	_text(bill, "CREDIT   $ 0", Vector3(0, 0.08, 0.048), 0.043, _mint)
	_rim(bill, Vector3(0, -0.047, 0.054), Vector3(0.416, 0.089, 0.068), 0.019, _shell)
	_box(bill, Vector3(0, -0.047, 0.037), Vector3(0.38, 0.055, 0.014), _ink)
	_box(bill, Vector3(0, -0.096, 0.109), Vector3(0.403, 0.023, 0.105), _steel).rotation.x = 0.24
	for side: int in [-1, 1]:
		_box(bill, Vector3(side * 0.018, -0.069, 0.116), Vector3(0.044, 0.009, 0.01), _amber).rotation.z = -side * 0.53


func _build_table() -> void:
	var collider: CollisionShape3D = $TearTableRoot/TableBody/CollisionShape3D
	var top: BoxShape3D = collider.shape as BoxShape3D
	var wood: StandardMaterial3D = _finish("91553b", 0.56)
	_surfaces.apply(wood, &"walnut", 0.23)
	_box(_table, collider.position + Vector3.DOWN * 0.004, top.size, wood, 0.017)
	var felt: StandardMaterial3D = _finish("263a3e", 0.97)
	felt.metallic_specular = 0.18
	_surfaces.apply(felt, &"felt", 0.21)
	# 贴图承载角饰与针脚，桌垫整个上平面和碰撞顶面均为 y = 0。
	var mat_surface: MeshInstance3D = _mesh(_table, Vector3(0, 0, 0.025), _geo.plane(Vector2(1.04, 0.68)), felt)
	mat_surface.name = "Felt"
	for side: int in [-1, 1]:
		_box(_table, Vector3(side * 0.524, -0.0025, 0.025), Vector3(0.008, 0.005, 0.68), _ink, 0.002)
		_box(_table, Vector3(0, -0.0025, 0.025 + side * 0.344), Vector3(1.056, 0.005, 0.008), _ink, 0.002)
		_box(_table, Vector3(0, -0.044, side * 0.48), Vector3(1.4, 0.015, 0.008), _brass)
		_box(_table, Vector3(side * 0.77, -0.044, 0), Vector3(0.008, 0.015, 0.826), _brass)
		_box(_table, Vector3(0, -0.136, side * 0.362), Vector3(1.31, 0.106, 0.048), _steel)
		_box(_table, Vector3(side * 0.655, -0.106, 0), Vector3(0.064, 0.072, 0.751), _steel)
		_box(_table, Vector3(side * 0.655, -0.764, 0), Vector3(0.069, 0.067, 0.764), _steel, 0.009)
		for end: int in [-1, 1]:
			var x: float = 0.655 * side
			var z: float = 0.362 * end
			var corner: Vector3 = Vector3(side * 0.729, -0.041, end * 0.442)
			_box(_table, corner, Vector3(0.098, 0.082, 0.092), _brass, 0.012)
			_screw(_table, Vector3(corner.x, 0, corner.z), 0.009, Vector3.UP)
			_box(_table, Vector3(x, -0.453, z), Vector3(0.072, 0.74, 0.072), _steel, 0.008)
			_box(_table, Vector3(x, -0.84, z), Vector3(0.09, 0.04, 0.09), _ink)
			_box(_table, Vector3(x, -0.299, end * 0.205), Vector3(0.046, 0.489, 0.046), _steel).rotation.x = -end * 0.68
	_box(_table, Vector3(0, -0.623, -0.362), Vector3(1.27, 0.05, 0.05), _steel)
	_desk_lamp()
	# 黄铜包边的小碟最左侧在 x = 0.546，完全位于桌垫外。
	var dish: Vector3 = Vector3(0.643, -0.004, -0.196)
	_turn(_table, dish, [Vector2(0, 0), Vector2(0.067, 0), Vector2(0.078, 0.004),
		Vector2(0.093, 0.022), Vector2(0.095, 0.028), Vector2(0.09, 0.03),
		Vector2(0.084, 0.025), Vector2(0.07, 0.009), Vector2(0, 0.009)], _steel, 48)
	_turn(_table, dish, [Vector2(0.094, 0.023), Vector2(0.097, 0.026), Vector2(0.096, 0.031),
		Vector2(0.092, 0.033), Vector2(0.087, 0.031), Vector2(0.085, 0.025)], _brass, 48)


func _desk_lamp() -> void:
	var base: Node3D = _mount(_table, "DeskLamp", Vector3(-0.64, -0.004, -0.309))
	_turn(base, Vector3.ZERO, [Vector2.ZERO, Vector2(0.099, 0), Vector2(0.107, 0.004),
		Vector2(0.109, 0.012), Vector2(0.106, 0.018), Vector2(0.096, 0.022),
		Vector2(0.096, 0.029), Vector2(0.087, 0.039), Vector2(0.063, 0.049),
		Vector2(0.036, 0.052), Vector2(0.028, 0.062), Vector2(0, 0.062)], _steel, 48)
	_rod(base, Vector3(0, 0.019, 0), Vector3(0, 0.024, 0), 0.101, _brass)
	_rod(base, Vector3(0, 0.055, 0), Vector3(0, 0.098, 0), 0.029, _brass)
	_rod(base, Vector3(0, 0.088, 0), Vector3(0, 0.103, 0), 0.023, _ink)
	_rod(base, Vector3(0.049, 0.04, 0.042), Vector3(0.049, 0.055, 0.042), 0.015, _brass)
	_rod(base, Vector3(0.049, 0.052, 0.042), Vector3(0.059, 0.078, 0.042), 0.006, _ink)
	var cord: Curve3D = Curve3D.new()
	cord.bake_interval = 0.018
	cord.add_point(Vector3(0, 0.013, -0.09))
	cord.add_point(Vector3(0.08, 0.007, -0.163), Vector3(-0.043, 0, 0.024), Vector3(0.04, 0, -0.023))
	cord.add_point(Vector3(0.095, -0.22, -0.23), Vector3(0, 0.12, 0))
	_mesh(base, Vector3.ZERO, _geo.tube(cord.get_baked_points(), 0.005), _ink)
	_rod(base, Vector3(0, 0.1, 0), Vector3(0, 0.554, 0), 0.013, _brass)
	_rod(base, Vector3(0, 0.495, 0), Vector3(0, 0.535, 0), 0.022, _steel)
	_rod(base, Vector3(0, 0.55, -0.029), Vector3(0, 0.55, 0.029), 0.038, _steel)
	_turn(base, Vector3(0, 0.55, 0.027), [Vector2(0.02, 0), Vector2(0.026, 0.007),
		Vector2(0.025, 0.016), Vector2(0.017, 0.021), Vector2(0, 0.021)], _brass).rotation.x = PI / 2
	_screw(base, Vector3(0, 0.55, 0.048))
	var neck: Curve3D = Curve3D.new()
	neck.bake_interval = 0.012
	neck.add_point(Vector3(0, 0.55, 0), Vector3.ZERO, Vector3(0.046, 0.121, 0))
	neck.add_point(Vector3(0.224, 0.716, 0), Vector3(-0.08, 0, 0), Vector3(0.091, 0, 0))
	neck.add_point(Vector3(0.337, 0.669, 0), Vector3(0, 0.048, 0))
	_mesh(base, Vector3.ZERO, _geo.tube(neck.get_baked_points(), 0.012), _brass)
	var shade: Node3D = _mount(base, "BellShade", Vector3(0.337, 0.498, 0))
	_turn(shade, Vector3.ZERO, [Vector2(0.15, 0), Vector2(0.15, 0.009), Vector2(0.143, 0.016),
		Vector2(0.132, 0.021), Vector2(0.117, 0.041), Vector2(0.103, 0.074),
		Vector2(0.087, 0.105), Vector2(0.071, 0.121), Vector2(0.052, 0.13), Vector2(0, 0.132)], _steel, 48)
	_turn(shade, Vector3.ZERO, [Vector2(0, 0.12), Vector2(0.051, 0.12), Vector2(0.079, 0.099),
		Vector2(0.097, 0.068), Vector2(0.113, 0.033), Vector2(0.142, 0)], _ivory, 48)
	_turn(shade, Vector3.ZERO, [Vector2(0.141, 0.003), Vector2(0.143, -0.006), Vector2(0.15, -0.008),
		Vector2(0.155, -0.003), Vector2(0.155, 0.005), Vector2(0.15, 0.011)], _brass, 48)
	_rod(shade, Vector3(0, 0.125, 0), Vector3(0, 0.157, 0), 0.047, _ink)
	_rod(shade, Vector3(0, 0.156, 0), Vector3(0, 0.174, 0), 0.05, _brass)
	for i: int in range(12):
		var angle: float = TAU * i / 12.0
		var pos: Vector3 = Vector3(sin(angle) * 0.048, 0.144, cos(angle) * 0.048)
		_box(shade, pos, Vector3(0.015, 0.025, 0.006), _steel).rotation.y = angle
	_rod(shade, Vector3(0, 0.052, 0), Vector3(0, 0.123, 0), 0.029, _brass)
	_turn(shade, Vector3.ZERO, [Vector2(0, -0.035), Vector2(0.026, -0.029),
		Vector2(0.04, -0.012), Vector2(0.043, 0.008), Vector2(0.037, 0.028),
		Vector2(0.021, 0.048), Vector2(0.021, 0.058), Vector2(0, 0.058)], _lit("ffd18a", 1.18))
	var lamp: SpotLight3D = SpotLight3D.new()
	_table.add_child(lamp)
	lamp.position = Vector3(-0.3, 0.45, -0.319)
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
	_surfaces.apply(enamel, &"powder", 0.1)
	_box(_tray, Vector3(0, -0.86, 0), Vector3(1.15, 0.08, 0.801), _ink, 0.012)
	_box(_tray, Vector3(0, -0.444, -0.016), Vector3(1.22, 0.774, 0.84), _shell, 0.021)
	for side: int in [-1, 1]:
		_box(_tray, Vector3(side * 0.295, -0.448, 0.415), Vector3(0.581, 0.708, 0.037), _steel, 0.013)
		_rim(_tray, Vector3(side * 0.295, -0.448, 0.434), Vector3(0.525, 0.647, 0.009), 0.012, _shell)
		for y: float in [-0.19, -0.33]:
			_rod(_tray, Vector3(side * 0.086, y, 0.43), Vector3(side * 0.086, y, 0.47), 0.019, _steel)
		_rod(_tray, Vector3(side * 0.086, -0.343, 0.471), Vector3(side * 0.086, -0.177, 0.471), 0.012, _brass)
	_box(_tray, Vector3(0, -0.03, 0), Vector3(1.29, 0.06, 0.93), _ink, 0.021)
	_box(_tray, Vector3(0, -0.029, 0.463), Vector3(1.26, 0.031, 0.018), _steel, 0.009)
	_terminal(enamel)
	_box(_tray, Vector3(0, 0.016, 0.134), Vector3(0.93, 0.032, 0.56), enamel, 0.013)
	_box(_tray, Vector3(0, 0.051, -0.126), Vector3(0.895, 0.046, 0.047), _steel, 0.012).rotation.x = -0.28
	for i: int in range(-5, 6):
		_box(_tray, Vector3(i * 0.075, 0.036, 0.139), Vector3(0.014, 0.01, 0.426), _steel, 0.005)
	for side: int in [-1, 1]:
		var x: float = side * 0.46
		_box(_tray, Vector3(x, 0.07, 0.133), Vector3(0.043, 0.113, 0.567), _steel, 0.012).rotation.z = -side * 0.24
		_rod(_tray, Vector3(side * 0.473, 0.122, -0.148), Vector3(side * 0.473, 0.122, 0.424), 0.015, _brass)
		for z: float in [-0.14, 0.421]:
			_rod(_tray, Vector3(side * 0.473, 0.122, z - 0.013), Vector3(side * 0.473, 0.122, z + 0.013), 0.02, _steel)
		_screw(_tray, Vector3(side * 0.446, 0.061, 0.453), 0.014)
	_box(_tray, Vector3(0, 0.057, 0.43), Vector3(0.971, 0.088, 0.046), _brass, 0.016)
	_box(_tray, Vector3(0, 0.101, 0.43), Vector3(0.824, 0.008, 0.016), _ink)


func _terminal(enamel: StandardMaterial3D) -> void:
	var unit: Node3D = _mount(_tray, "Terminal", Vector3(0, 0, -0.183))
	_box(unit, Vector3(0, 0.215, -0.112), Vector3(0.99, 0.43, 0.224), enamel, 0.034)
	_box(unit, Vector3(0, 0.43, -0.11), Vector3(0.94, 0.035, 0.186), _steel, 0.015)
	_rim(unit, Vector3(0, 0.306, 0.026), Vector3(0.965, 0.235, 0.082), 0.033, _steel)
	_box(unit, Vector3(0, 0.306, 0.007), Vector3(0.914, 0.181, 0.02), _ink)
	_text(unit, "CASH  OUT", Vector3(0, 0.306, 0.026), 0.121, _mint)
	_mesh(unit, Vector3(0, 0.306, 0.053), _geo.quad(Vector2(0.904, 0.174)), _glass)
	for side: int in [-1, 1]:
		for y: float in [0.207, 0.404]:
			_screw(unit, Vector3(side * 0.461, y, 0.067))
		for i: int in range(5):
			_box(unit, Vector3(side * 0.496, 0.128 + i * 0.033, -0.108), Vector3(0.007, 0.015, 0.111), _ink)
	for y: float in [0.276, 0.33]:
		_rod(unit, Vector3(0.39, y, 0.016), Vector3(0.39, y, 0.036), 0.011, _mint if y > 0.3 else _amber)
	_rim(unit, Vector3(0, 0.115, 0.029), Vector3(0.82, 0.139, 0.081), 0.02, _steel)
	_box(unit, Vector3(0, 0.115, 0.008), Vector3(0.79, 0.106, 0.019), _ink)
	_box(unit, Vector3(0, 0.149, 0.053), Vector3(0.75, 0.011, 0.016), _mint)
	_box(unit, Vector3(0, 0.069, 0.083), Vector3(0.762, 0.019, 0.076), _steel, 0.007).rotation.x = 0.17
	_halo(unit, Vector3(0, 0.15, 0.083), Vector2(1.0, 0.16), Color("42eecd"))
	_light(_tray, Vector3(0, 0.31, 0.16), Color("57fada"), 0.72, 0.99)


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


func _mount(parent: Node3D, title: String, pos: Vector3) -> Node3D:
	var group: Node3D = Node3D.new()
	group.name = title
	group.position = pos
	parent.add_child(group)
	return group


func _mesh(parent: Node3D, pos: Vector3, shape: Mesh, mat: StandardMaterial3D) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = shape
	part.position = pos
	part.material_override = mat
	if mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: StandardMaterial3D, bevel: float = 0.004) -> MeshInstance3D:
	return _mesh(parent, pos, _geo.box(size, bevel), mat)


func _rod(parent: Node3D, a: Vector3, b: Vector3, radius: float, mat: StandardMaterial3D) -> MeshInstance3D:
	var delta: Vector3 = b - a
	var part: MeshInstance3D = _mesh(parent, (a + b) * 0.5, _geo.cylinder(radius, snappedf(delta.length(), 0.00001)), mat)
	part.quaternion = Quaternion(Vector3.UP, delta.normalized())
	return part


func _turn(parent: Node3D, pos: Vector3, profile: PackedVector2Array, mat: StandardMaterial3D, sides: int = 40) -> MeshInstance3D:
	return _mesh(parent, pos, _geo.lathe(profile, sides), mat)


func _text(parent: Node3D, caption: String, pos: Vector3, size: float, mat: StandardMaterial3D) -> void:
	_mesh(parent, pos, _geo.lettering(caption, size), mat)


func _screw(parent: Node3D, pos: Vector3, radius: float = 0.01, axis: Vector3 = Vector3.BACK) -> void:
	_rod(parent, pos, pos + axis * 0.004, radius, _brass)
	var slot: MeshInstance3D = _box(parent, pos + axis * 0.006, Vector3(radius * 1.35, 0.0025, 0.002), _ink, 0)
	slot.quaternion = Quaternion(Vector3.BACK, axis) * Quaternion(Vector3.BACK, 0.62)


# 四条压边围出贯通开口，槽底位置独立于前框。
func _rim(parent: Node3D, center: Vector3, size: Vector3, width: float, mat: StandardMaterial3D) -> void:
	for side: int in [-1, 1]:
		var y: float = side * (size.y - width) * 0.5
		var x: float = side * (size.x - width) * 0.5
		_box(parent, center + Vector3.UP * y, Vector3(size.x, width, size.z), mat)
		_box(parent, center + Vector3.RIGHT * x, Vector3(width, size.y - 2 * width, size.z), mat)


func _batch(parent: Node3D, title: String, shape: Mesh, mat: StandardMaterial3D, poses: Array[Transform3D]) -> void:
	var batch: MultiMesh = MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = shape
	batch.instance_count = poses.size()
	for i: int in range(poses.size()):
		batch.set_instance_transform(i, poses[i])
	var parts: MultiMeshInstance3D = MultiMeshInstance3D.new()
	parts.name = title
	parts.multimesh = batch
	parts.material_override = mat
	parent.add_child(parts)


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
	_mesh(parent, pos, _geo.quad(size), mat)


# 只合批静态、不透明且同材质的同型零件，保留命名挂点和按钮子树。
func _batch_repeats(root: Node3D) -> void:
	var groups: Dictionary = {}
	for child: Node in root.get_children():
		if child.owner != null or child.name == &"PushButton":
			continue
		if child is Node3D and not child is MeshInstance3D and child.get_child_count() > 0:
			_batch_repeats(child as Node3D)
		var part: MeshInstance3D = child as MeshInstance3D
		if part == null or part.get_child_count() != 0 or part.name == &"Felt":
			continue
		var material: StandardMaterial3D = part.material_override as StandardMaterial3D
		if material == null or material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var key: Array = [part.mesh, material]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(part)
	for key: Array in groups:
		var copies: Array = groups[key]
		if copies.size() < 3:
			continue
		var poses: Array[Transform3D] = []
		for part: MeshInstance3D in copies:
			poses.append(part.transform)
			part.free()
		_batch(root, "Batch%d" % root.get_child_count(), key[0] as Mesh, key[1] as StandardMaterial3D, poses)
