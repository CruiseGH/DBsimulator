extends RefCounted

## 只按几何参数缓存，材质由实例指定。缓存寿命跟随主场景。
var _meshes: Dictionary = {}


func box(size: Vector3, bevel: float) -> Mesh:
	var key: Array = [&"box", size, bevel]
	if not _meshes.has(key):
		if bevel <= 0.0:
			var plain: BoxMesh = BoxMesh.new()
			plain.size = size
			_meshes[key] = plain
		else:
			_meshes[key] = _rounded_box(size, bevel)
	return _meshes[key] as Mesh


# 将六面的边缘采样点投到内盒的等距面，跨面使用相同解析法线。
func _rounded_box(size: Vector3, bevel: float) -> ArrayMesh:
	var half: Vector3 = size * 0.5
	var radius: float = minf(bevel, size[size.min_axis_index()] * 0.48)
	var core: Vector3 = half - Vector3.ONE * radius
	var steps: int = 2 if radius >= 0.008 else 1
	var count: int = 2 * steps + 2
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var start: int = 0
	for axis: int in range(3):
		var u: int = (axis + 1) % 3
		var v: int = (axis + 2) % 3
		# 顶面木纹沿 X 方向，正面纹理由上至下。
		if axis == 1:
			u = 0
			v = 2
		for sign_axis: int in [-1, 1]:
			for row: int in range(count):
				for col: int in range(count):
					var p: Vector3 = Vector3.ZERO
					p[axis] = half[axis] * sign_axis
					p[u] = _sample(col, steps, half[u], radius)
					p[v] = _sample(row, steps, half[v], radius) * sign_axis
					if axis != 1:
						p[v] = -p[v]
					var nearest: Vector3 = p.clamp(-core, core)
					var normal: Vector3 = (p - nearest).normalized()
					var point: Vector3 = nearest + normal * radius
					tool.set_uv(Vector2(0.5 + point[u] / size[u], 0.5 + point[v] / size[v] * (-1 if axis == 2 else 1)))
					tool.set_normal(normal)
					tool.add_vertex(point)
			_grid(tool, start, count, count)
			start += count * count
	tool.generate_tangents()
	return tool.commit()


func _sample(index: int, steps: int, extent: float, radius: float) -> float:
	if index <= steps:
		return -extent + radius * index / steps
	return extent - radius * (2 * steps + 1 - index) / steps


func _grid(tool: SurfaceTool, offset: int, width: int, height: int) -> void:
	for row: int in range(height - 1):
		for col: int in range(width - 1):
			var a: int = offset + row * width + col
			tool.add_index(a)
			tool.add_index(a + 1)
			tool.add_index(a + width)
			tool.add_index(a + width)
			tool.add_index(a + 1)
			tool.add_index(a + width + 1)


## 剖面点为 (半径, 高度)。外壁从下到上，内壁反向，轴心使用三角扇。
func lathe(profile: PackedVector2Array, sides: int = 40) -> ArrayMesh:
	var key: Array = [&"lathe", profile, sides]
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row: int in range(profile.size()):
		var point: Vector2 = profile[row]
		for i: int in range(sides + 1):
			var angle: float = TAU * (i % sides) / sides
			tool.set_uv(Vector2(float(i) / sides, 1.0 - float(row) / (profile.size() - 1)))
			tool.add_vertex(Vector3(point.x * cos(angle), point.y, point.x * sin(angle)))
			if row == 0 or i == sides:
				continue
			var a: int = (row - 1) * (sides + 1) + i
			var b: int = a + sides + 1
			if profile[row - 1].x > 0.0:
				tool.add_index(a)
				tool.add_index(a + 1)
				tool.add_index(b)
			if point.x > 0.0:
				tool.add_index(b)
				tool.add_index(a + 1)
				tool.add_index(b + 1)
	tool.generate_normals()
	tool.generate_tangents()
	_meshes[key] = tool.commit()
	return _meshes[key] as ArrayMesh


func cylinder(radius: float, height: float) -> CylinderMesh:
	var key: Array = [&"cylinder", radius, height]
	if not _meshes.has(key):
		var shape: CylinderMesh = CylinderMesh.new()
		shape.radial_segments = 32
		shape.rings = 1
		shape.top_radius = radius
		shape.bottom_radius = radius
		shape.height = height
		_meshes[key] = shape
	return _meshes[key] as CylinderMesh


## 沿中心线平移局部坐标架，弯管两端接套管或端盖。
func tube(path: PackedVector3Array, radius: float) -> ArrayMesh:
	var key: Array = [&"tube", path, radius]
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	const SIDES: int = 32
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var across: Vector3 = Vector3.RIGHT
	for row: int in range(path.size()):
		var axis: Vector3 = (path[mini(row + 1, path.size() - 1)] - path[maxi(0, row - 1)]).normalized()
		if absf(axis.dot(across)) > 0.99:
			across = Vector3.UP
		across = across.slide(axis).normalized()
		var other: Vector3 = across.cross(axis)
		for i: int in range(SIDES + 1):
			var angle: float = TAU * (i % SIDES) / SIDES
			var normal: Vector3 = across * cos(angle) + other * sin(angle)
			tool.set_uv(Vector2(float(i) / SIDES, float(row) / (path.size() - 1)))
			tool.set_normal(normal)
			tool.add_vertex(path[row] + normal * radius)
	_grid(tool, 0, SIDES + 1, path.size())
	tool.generate_tangents()
	_meshes[key] = tool.commit()
	return _meshes[key] as ArrayMesh


func lettering(caption: String, size: float) -> TextMesh:
	var key: Array = [&"type", caption, size]
	if not _meshes.has(key):
		var letters: TextMesh = TextMesh.new()
		letters.text = caption
		letters.font_size = 64
		letters.pixel_size = size / 64.0
		letters.depth = 0.004
		_meshes[key] = letters
	return _meshes[key] as TextMesh


func quad(size: Vector2) -> QuadMesh:
	if not _meshes.has(size):
		var sheet: QuadMesh = QuadMesh.new()
		sheet.size = size
		_meshes[size] = sheet
	return _meshes[size] as QuadMesh


func plane(size: Vector2) -> PlaneMesh:
	var key: Array = [&"plane", size]
	if not _meshes.has(key):
		var surface: PlaneMesh = PlaneMesh.new()
		surface.size = size
		_meshes[key] = surface
	return _meshes[key] as PlaneMesh


## 倒角斜坡遮光檐口/引导壳体，顶面与底面可在前端向内收窄并下倾。
func visor(width: float, height: float, depth: float, front_drop: float = 0.0, front_width_inset: float = 0.0) -> ArrayMesh:
	var key: Array = [&"visor", width, height, depth, front_drop, front_width_inset]
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var hw_b: float = width * 0.5
	var hw_f: float = maxf(0.004, hw_b - front_width_inset)
	var hh: float = height * 0.5
	var hd: float = depth * 0.5
	var btl: Vector3 = Vector3(-hw_b, hh, -hd)
	var btr: Vector3 = Vector3(hw_b, hh, -hd)
	var bbl: Vector3 = Vector3(-hw_b, -hh, -hd)
	var bbr: Vector3 = Vector3(hw_b, -hh, -hd)
	var ftl: Vector3 = Vector3(-hw_f, hh - front_drop, hd)
	var ftr: Vector3 = Vector3(hw_f, hh - front_drop, hd)
	var fbl: Vector3 = Vector3(-hw_f, -hh - front_drop, hd)
	var fbr: Vector3 = Vector3(hw_f, -hh - front_drop, hd)
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad_face(tool, ftl, ftr, fbr, fbl) # front
	_quad_face(tool, btr, btl, bbl, bbr) # back
	_quad_face(tool, btl, btr, ftr, ftl) # top
	_quad_face(tool, fbl, fbr, bbr, bbl) # bottom
	_quad_face(tool, btl, ftl, fbl, bbl) # left
	_quad_face(tool, ftr, btr, bbr, fbr) # right
	tool.generate_normals()
	tool.generate_tangents()
	_meshes[key] = tool.commit()
	return _meshes[key] as ArrayMesh


func _quad_face(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	tool.set_uv(Vector2(0.0, 0.0))
	tool.add_vertex(a)
	tool.set_uv(Vector2(1.0, 0.0))
	tool.add_vertex(b)
	tool.set_uv(Vector2(1.0, 1.0))
	tool.add_vertex(c)
	tool.set_uv(Vector2(0.0, 0.0))
	tool.add_vertex(a)
	tool.set_uv(Vector2(1.0, 1.0))
	tool.add_vertex(c)
	tool.set_uv(Vector2(0.0, 1.0))
	tool.add_vertex(d)


## 半球/椭圆灯珠与铆钉穹顶，底面在 y = 0，穹顶朝向 +Y。
func dome(radius: float, height: float, sides: int = 16, rings: int = 6) -> ArrayMesh:
	var key: Array = [&"dome", radius, height, sides, rings]
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var profile: PackedVector2Array = PackedVector2Array()
	profile.append(Vector2(0.0, 0.0))
	for i: int in range(rings + 1):
		var a: float = float(i) / float(rings) * (PI * 0.5)
		profile.append(Vector2(cos(a) * radius, sin(a) * height))
	var mesh: ArrayMesh = lathe(profile, sides)
	_meshes[key] = mesh
	return mesh


## 内凹倒角法兰框（四边斜切内收，适合投钞口外壳与铭牌外框）。
func beveled_frame(outer: Vector2, inner: Vector2, depth: float, front_inset: float = 0.008) -> ArrayMesh:
	var key: Array = [&"beveled_frame", outer, inner, depth, front_inset]
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var ox: float = outer.x * 0.5
	var oy: float = outer.y * 0.5
	var ix: float = minf(inner.x * 0.5, ox - 0.003)
	var iy: float = minf(inner.y * 0.5, oy - 0.003)
	var fox: float = maxf(ix + 0.002, ox - front_inset)
	var foy: float = maxf(iy + 0.002, oy - front_inset)
	var z0: float = -depth * 0.5
	var z1: float = depth * 0.5
	var ob: Array[Vector3] = [
		Vector3(-ox, oy, z0), Vector3(ox, oy, z0),
		Vector3(ox, -oy, z0), Vector3(-ox, -oy, z0)
	]
	var of: Array[Vector3] = [
		Vector3(-fox, foy, z1), Vector3(fox, foy, z1),
		Vector3(fox, -foy, z1), Vector3(-fox, -foy, z1)
	]
	var inf: Array[Vector3] = [
		Vector3(-ix, iy, z1), Vector3(ix, iy, z1),
		Vector3(ix, -iy, z1), Vector3(-ix, -iy, z1)
	]
	var inb: Array[Vector3] = [
		Vector3(-ix, iy, z0), Vector3(ix, iy, z0),
		Vector3(ix, -iy, z0), Vector3(-ix, -iy, z0)
	]
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(4):
		var n: int = (i + 1) % 4
		_quad_face(tool, ob[i], ob[n], of[n], of[i]) # outer chamfer side
		_quad_face(tool, of[i], of[n], inf[n], inf[i]) # front face
		_quad_face(tool, inf[i], inf[n], inb[n], inb[i]) # inner bore wall
		_quad_face(tool, inb[i], inb[n], ob[n], ob[i]) # back face
	tool.generate_normals()
	tool.generate_tangents()
	_meshes[key] = tool.commit()
	return _meshes[key] as ArrayMesh


## 六角柱（工业六角螺栓/内六角紧固件头部，按参数缓存便于合批）。
func hex_prism(radius: float, height: float) -> CylinderMesh:
	var key: Array = [&"hex_prism", radius, height]
	if not _meshes.has(key):
		var shape: CylinderMesh = CylinderMesh.new()
		shape.radial_segments = 6
		shape.rings = 1
		shape.top_radius = radius
		shape.bottom_radius = radius
		shape.height = height
		_meshes[key] = shape
	return _meshes[key] as CylinderMesh


## 端头倒角斜切肋条（底宽顶收、前后斜坡收头，适合托盘钢肋与滑轨）。
func chamfered_bar(size: Vector3, end_taper: float = 0.012, top_inset: float = 0.002) -> ArrayMesh:
	var key: Array = [&"chamfered_bar", size, end_taper, top_inset]
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5
	var tx: float = maxf(0.001, hx - top_inset)
	var tz: float = maxf(0.002, hz - end_taper)
	var btl: Vector3 = Vector3(-tx, hy, -tz)
	var btr: Vector3 = Vector3(tx, hy, -tz)
	var bbl: Vector3 = Vector3(-hx, -hy, -hz)
	var bbr: Vector3 = Vector3(hx, -hy, -hz)
	var ftl: Vector3 = Vector3(-tx, hy, tz)
	var ftr: Vector3 = Vector3(tx, hy, tz)
	var fbl: Vector3 = Vector3(-hx, -hy, hz)
	var fbr: Vector3 = Vector3(hx, -hy, hz)
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad_face(tool, ftl, ftr, fbr, fbl) # front slope
	_quad_face(tool, btr, btl, bbl, bbr) # back slope
	_quad_face(tool, btl, btr, ftr, ftl) # top
	_quad_face(tool, fbl, fbr, bbr, bbl) # bottom
	_quad_face(tool, btl, ftl, fbl, bbl) # left slope
	_quad_face(tool, ftr, btr, bbr, fbr) # right slope
	tool.generate_normals()
	tool.generate_tangents()
	_meshes[key] = tool.commit()
	return _meshes[key] as ArrayMesh
