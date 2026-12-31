extends RefCounted

## 静态精工件按材质合并。尺寸统一用毫米，活动件各自挂在运动轴下。
const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")
const MM: float = 0.001
const FRONT: Basis = Basis(Vector3.RIGHT, PI * 0.5)
const TOP: Basis = Basis(Vector3.RIGHT, -PI * 0.5)
const ACROSS: Basis = Basis(Vector3.FORWARD, PI * 0.5)

var _geo: Geometry = Geometry.new()
var _batches: Dictionary = {}
static var _bronze: StandardMaterial3D


## 黑化黄铜凹处的颗粒氧化斑与横向抛光纹。独立随机流，避免干扰发牌。
static func bronze() -> StandardMaterial3D:
	if _bronze != null:
		return _bronze
	_bronze = StandardMaterial3D.new()
	Surfaces.new().apply(_bronze, &"brushed", 0.18)
	var patina: Image = Image.create(256, 128, false, Image.FORMAT_RGB8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2106
	for y: int in range(128):
		var line: float = rng.randf_range(-0.09, 0.09)
		for x: int in range(256):
			var streak: float = sin(x * 0.045 + 1.7 * sin(y * 0.12) + sin(x * 0.17 + y * 0.26))
			var wear: float = clampf(0.55 + line + 0.11 * streak + rng.randf_range(-0.13, 0.13), 0, 1)
			patina.set_pixel(x, y, Color("50332b").lerp(Color("e6a054"), wear))
	patina.generate_mipmaps()
	_bronze.albedo_texture = ImageTexture.create_from_image(patina)
	_bronze.metallic = 0.54
	_bronze.roughness = 0.46
	_bronze.emission_enabled = true
	_bronze.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_bronze.emission = Color.WHITE
	_bronze.emission_energy_multiplier = 0.22
	return _bronze


func append(shape: Mesh, at: Vector3, mat: Material, axes: Basis = Basis.IDENTITY) -> void:
	var tool: SurfaceTool = _batches.get(mat) as SurfaceTool
	if tool == null:
		tool = SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_material(mat)
		_batches[mat] = tool
	tool.append_from(shape, 0, Transform3D(axes, at * MM))


func block(at: Vector3, size: Vector3, mat: Material, bevel: float = 0.0, axes: Basis = Basis.IDENTITY) -> void:
	append(_geo.box(size * MM, bevel * MM), at, mat, axes)


func disc(at: Vector3, radius: float, depth: float, mat: Material, axes: Basis = FRONT) -> void:
	append(_geo.cylinder(radius * MM, depth * MM), at, mat, axes)


func ring(at: Vector3, outer: float, inner: float, depth: float, mat: Material, axes: Basis = FRONT) -> void:
	var h: float = depth * MM * 0.5
	var r: float = outer * MM
	var bore: float = inner * MM
	var cut: float = minf(h * 0.58, (r - bore) * 0.32)
	append(_geo.lathe(PackedVector2Array([
		Vector2(bore, -h), Vector2(r, -h), Vector2(r, h - cut),
		Vector2(r - cut, h), Vector2(bore + cut, h), Vector2(bore, h - cut),
		Vector2(bore, -h)]), 32), at, mat, axes)


func rim(at: Vector3, size: Vector2, width: float, depth: float, radius: float,
		mat: Material, axes: Basis = Basis.IDENTITY) -> void:
	append(_geo.rounded_bezel_frame(size * MM, (size - Vector2.ONE * width * 2.0) * MM,
		depth * MM, radius * MM, maxf(1.0, radius - width) * MM, width * 0.27 * MM), at, mat, axes)


func screw(at: Vector3, radius: float, metal: Material, slot: Material, face: Basis = Basis.IDENTITY) -> void:
	disc(at, radius, radius * 0.52, metal, face * FRONT)
	block(at + face.z * radius * 0.27, Vector3(1.54, 0.31, 0.09) * radius,
		slot, 0, face * Basis(Vector3.BACK, 0.64))


func wire(points: PackedVector3Array, radius: float, mat: Material) -> void:
	var path: PackedVector3Array = PackedVector3Array()
	for p: Vector3 in points:
		path.append(p * MM)
	append(_geo.tube(path, radius * MM), Vector3.ZERO, mat)


## 线束在夹点间自然弯折，保留两端的接线位置和出线方向。
func cable(points: PackedVector3Array, radius: float, mat: Material) -> void:
	var path: PackedVector3Array = PackedVector3Array([points[0]])
	for i: int in range(1, points.size() - 1):
		var corner: Vector3 = points[i]
		var start: Vector3 = corner.lerp(points[i - 1], 0.38)
		var end: Vector3 = corner.lerp(points[i + 1], 0.38)
		for j: int in range(5):
			var t: float = j * 0.25
			path.append(start.lerp(corner, t).lerp(corner.lerp(end, t), t))
	path.append(points[-1])
	wire(path, radius, mat)


## 分段包胶送纸轴，局部 X 为驱动轴。压纹跟随轴一起转动。
func drum(length: float, radius: float, count: int, rubber: Material, steel: Material) -> void:
	disc(Vector3.ZERO, radius * 0.55, length, steel, ACROSS)
	var pitch: float = length / float(count)
	for i: int in range(count):
		var center: Vector3 = Vector3.RIGHT * (pitch * (i + 0.5) - length * 0.5)
		disc(center, radius, pitch * 0.72, rubber, ACROSS)
		for side: int in [-1, 1]:
			disc(center + Vector3.RIGHT * side * pitch * 0.38, radius * 0.94, pitch * 0.04, bronze(), ACROSS)
		for j: int in range(8):
			var axis: Basis = Basis(Vector3.RIGHT, j * TAU / 8.0)
			block(center + axis.z * radius, Vector3(pitch * 0.66, radius * 0.15, radius * 0.06), steel, 0, axis)


func finish(parent: Node3D, title: String, millimetre_parent: bool = false) -> MeshInstance3D:
	var result: MeshInstance3D = MeshInstance3D.new()
	var mesh: ArrayMesh = ArrayMesh.new()
	for tool: SurfaceTool in _batches.values():
		tool.commit(mesh)
	_batches.clear()
	result.name = title
	result.mesh = mesh
	result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if millimetre_parent:
		result.scale = Vector3.ONE / MM
	parent.add_child(result)
	return result
