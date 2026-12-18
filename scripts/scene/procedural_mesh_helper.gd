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


## 生成从 +Z 视角看顺时针排列的圆角矩形轮廓点与其 2D 外法线。
func _rounded_rect_loop(size: Vector2, radius: float, corner_segments: int) -> Dictionary:
	var segs: int = maxi(corner_segments, 5)
	var r: float = clampf(radius, 0.001, minf(size.x, size.y) * 0.48)
	var ix: float = maxf(0.0, size.x * 0.5 - r)
	var iy: float = maxf(0.0, size.y * 0.5 - r)
	var centers: Array[Vector2] = [
		Vector2(-ix, iy),
		Vector2(ix, iy),
		Vector2(ix, -iy),
		Vector2(-ix, -iy),
	]
	var start_angles: Array[float] = [PI, PI * 0.5, 0.0, -PI * 0.5]
	var points: PackedVector2Array = PackedVector2Array()
	var normals: PackedVector2Array = PackedVector2Array()
	for c: int in range(4):
		var center: Vector2 = centers[c]
		var a0: float = start_angles[c]
		for s: int in range(segs + 1):
			var angle: float = a0 - (PI * 0.5) * float(s) / float(segs)
			var n2d: Vector2 = Vector2(cos(angle), sin(angle))
			points.append(center + n2d * r)
			normals.append(n2d)
	return {"points": points, "normals": normals}


## 高平滑一体成型圆角街机按帽：大圆弧倒角 + 微凸透镜面 + 正面/侧壁 UV 严格分离。
func arcade_button_cap(size: Vector2, depth: float, corner_radius: float, front_bevel: float = 0.005,
		dome_height: float = 0.0018, corner_segments: int = 6, bevel_segments: int = 4) -> ArrayMesh:
	var key: Array = [&"arcade_button_cap", size, depth, corner_radius, front_bevel, dome_height, corner_segments, bevel_segments]
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var c_segs: int = maxi(corner_segments, 5)
	var b_segs: int = maxi(bevel_segments, 3)
	var r_outer: float = clampf(corner_radius, 0.002, minf(size.x, size.y) * 0.46)
	var bev: float = clampf(front_bevel, 0.001, minf(minf(r_outer * 0.72, depth * 0.44), minf(size.x, size.y) * 0.24))
	var z_back: float = -depth * 0.5
	var z_front: float = depth * 0.5
	var z_shoulder: float = z_front - bev
	var outer_loop: Dictionary = _rounded_rect_loop(size, r_outer, c_segs)
	var outer_pts: PackedVector2Array = outer_loop["points"] as PackedVector2Array
	var outer_n2d: PackedVector2Array = outer_loop["normals"] as PackedVector2Array
	var ring_count: int = outer_pts.size()

	var top_pts: PackedVector2Array = PackedVector2Array()
	top_pts.resize(ring_count)
	for i: int in range(ring_count):
		top_pts[i] = outer_pts[i] - outer_n2d[i] * bev

	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inv_sx: float = 1.0 / maxf(0.0001, size.x)
	var inv_sy: float = 1.0 / maxf(0.0001, size.y)
	var dome_ref_span: float = maxf(0.020, minf(size.x, size.y) * 0.5 - bev)
	var dome_edge_phi: float = atan2(2.0 * dome_height, dome_ref_span)

	# 1) 正面微凸透镜圆顶（中心点 + 3 圈同心环）与平滑前缘大倒角，统一映射至纹理正面区 v ∈ [0.015, 0.855]
	var center_idx: int = 0
	tool.set_uv(Vector2(0.5, 0.015 + 0.5 * 0.840))
	tool.set_normal(Vector3.BACK)
	tool.add_vertex(Vector3(0.0, 0.0, z_front + dome_height))

	const DOME_RINGS: int = 3
	var ring_starts: Array[int] = []
	var next_vert: int = 1
	for d: int in range(1, DOME_RINGS + 1):
		var t: float = float(d) / float(DOME_RINGS)
		var z_val: float = z_front + dome_height * (1.0 - t * t)
		var phi: float = atan2(2.0 * dome_height * t, dome_ref_span)
		var sin_p: float = sin(phi)
		var cos_p: float = cos(phi)
		ring_starts.append(next_vert)
		for i: int in range(ring_count):
			var p2: Vector2 = top_pts[i] * t
			var n2: Vector2 = outer_n2d[i]
			var u: float = 0.015 + clampf(0.5 + p2.x * inv_sx, 0.0, 1.0) * 0.970
			var v: float = 0.015 + clampf(0.5 - p2.y * inv_sy, 0.0, 1.0) * 0.840
			tool.set_uv(Vector2(u, v))
			tool.set_normal(Vector3(n2.x * sin_p, n2.y * sin_p, cos_p).normalized())
			tool.add_vertex(Vector3(p2.x, p2.y, z_val))
		next_vert += ring_count

	# 前缘大圆弧倒角（从 dome 外沿平滑过渡至垂直侧壁肩部）
	for b: int in range(1, b_segs + 1):
		var frac: float = float(b) / float(b_segs)
		var arc_a: float = frac * (PI * 0.5)
		var inset: float = bev * (1.0 - sin(arc_a))
		var z_val: float = z_shoulder + bev * cos(arc_a)
		var n_phi: float = lerpf(dome_edge_phi, PI * 0.5, frac)
		var sin_p: float = sin(n_phi)
		var cos_p: float = cos(n_phi)
		ring_starts.append(next_vert)
		for i: int in range(ring_count):
			var n2: Vector2 = outer_n2d[i]
			var p2: Vector2 = outer_pts[i] - n2 * inset
			var u: float = 0.015 + clampf(0.5 + p2.x * inv_sx, 0.0, 1.0) * 0.970
			var v: float = 0.015 + clampf(0.5 - p2.y * inv_sy, 0.0, 1.0) * 0.840
			tool.set_uv(Vector2(u, v))
			tool.set_normal(Vector3(n2.x * sin_p, n2.y * sin_p, cos_p).normalized())
			tool.add_vertex(Vector3(p2.x, p2.y, z_val))
		next_vert += ring_count

	# 连接中心三角扇（从 +Z 看顺时针）
	var first_ring: int = ring_starts[0]
	for i: int in range(ring_count):
		var n: int = (i + 1) % ring_count
		tool.add_index(center_idx)
		tool.add_index(first_ring + i)
		tool.add_index(first_ring + n)

	# 连接同心圆顶与倒角环带
	for r_idx: int in range(ring_starts.size() - 1):
		var inner_base: int = ring_starts[r_idx]
		var outer_base: int = ring_starts[r_idx + 1]
		for i: int in range(ring_count):
			var n: int = (i + 1) % ring_count
			tool.add_index(outer_base + i)
			tool.add_index(outer_base + n)
			tool.add_index(inner_base + n)
			tool.add_index(outer_base + i)
			tool.add_index(inner_base + n)
			tool.add_index(inner_base + i)

	# 2) 独立顶点垂直侧壁（UV 严格隔离至纹理底部专用透光侧壁带 v ∈ [0.895, 0.985]，杜绝径向拉伸黑边）
	var skirt_cols: int = ring_count + 1
	var skirt_top: int = next_vert
	var skirt_bot: int = next_vert + skirt_cols
	for i: int in range(skirt_cols):
		var idx: int = i % ring_count
		var p2: Vector2 = outer_pts[idx]
		var n2: Vector2 = outer_n2d[idx]
		var u_skirt: float = 0.05 + (float(i) / float(ring_count)) * 0.90
		tool.set_uv(Vector2(u_skirt, 0.895))
		tool.set_normal(Vector3(n2.x, n2.y, 0.0))
		tool.add_vertex(Vector3(p2.x, p2.y, z_shoulder))
	for i: int in range(skirt_cols):
		var idx: int = i % ring_count
		var p2: Vector2 = outer_pts[idx]
		var n2: Vector2 = outer_n2d[idx]
		var u_skirt: float = 0.05 + (float(i) / float(ring_count)) * 0.90
		tool.set_uv(Vector2(u_skirt, 0.985))
		tool.set_normal(Vector3(n2.x, n2.y, 0.0))
		tool.add_vertex(Vector3(p2.x, p2.y, z_back))
	next_vert += skirt_cols * 2

	for i: int in range(ring_count):
		tool.add_index(skirt_bot + i)
		tool.add_index(skirt_bot + i + 1)
		tool.add_index(skirt_top + i + 1)
		tool.add_index(skirt_bot + i)
		tool.add_index(skirt_top + i + 1)
		tool.add_index(skirt_top + i)

	# 3) 封闭背面底板（法线朝 -Z）
	var back_center: int = next_vert
	tool.set_uv(Vector2(0.5, 0.985))
	tool.set_normal(Vector3.FORWARD)
	tool.add_vertex(Vector3(0.0, 0.0, z_back))
	var back_ring: int = next_vert + 1
	for i: int in range(ring_count):
		var p2: Vector2 = outer_pts[i]
		tool.set_uv(Vector2(0.5, 0.985))
		tool.set_normal(Vector3.FORWARD)
		tool.add_vertex(Vector3(p2.x, p2.y, z_back))
	for i: int in range(ring_count):
		var n: int = (i + 1) % ring_count
		tool.add_index(back_center)
		tool.add_index(back_ring + n)
		tool.add_index(back_ring + i)

	tool.generate_tangents()
	_meshes[key] = tool.commit()
	return _meshes[key] as ArrayMesh


## 同心圆角嵌入式沉孔护圈：外缘利落斜切倒角、正面拉丝平面、内口微倒角与深嵌垂直内壁。
func rounded_bezel_frame(outer: Vector2, inner: Vector2, depth: float, outer_radius: float,
		inner_radius: float, front_inset: float = 0.004, corner_segments: int = 6) -> ArrayMesh:
	var key: Array = [&"rounded_bezel_frame", outer, inner, depth, outer_radius, inner_radius, front_inset, corner_segments]
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var c_segs: int = maxi(corner_segments, 5)
	var max_inset: float = maxf(0.0005, minf((outer.x - inner.x) * 0.42, (outer.y - inner.y) * 0.42))
	var inset: float = clampf(front_inset, 0.0005, max_inset)
	var of_size: Vector2 = outer - Vector2.ONE * (inset * 2.0)
	var of_radius: float = maxf(0.002, outer_radius - inset)
	var lip_inset: float = minf(0.0012, maxf(0.0, minf((of_size.x - inner.x) * 0.22, (of_size.y - inner.y) * 0.22)))
	var lip_drop: float = minf(lip_inset, depth * 0.16)
	var z0: float = -depth * 0.5
	var z1: float = depth * 0.5

	var ob_loop: Dictionary = _rounded_rect_loop(outer, outer_radius, c_segs)
	var of_loop: Dictionary = _rounded_rect_loop(of_size, of_radius, c_segs)
	var lip_loop: Dictionary = _rounded_rect_loop(inner + Vector2.ONE * (lip_inset * 2.0), inner_radius + lip_inset, c_segs)
	var in_loop: Dictionary = _rounded_rect_loop(inner, inner_radius, c_segs)

	var ob_pts: PackedVector2Array = ob_loop["points"] as PackedVector2Array
	var of_pts: PackedVector2Array = of_loop["points"] as PackedVector2Array
	var lip_pts: PackedVector2Array = lip_loop["points"] as PackedVector2Array
	var in_pts: PackedVector2Array = in_loop["points"] as PackedVector2Array
	var n2d: PackedVector2Array = ob_loop["normals"] as PackedVector2Array
	var count: int = ob_pts.size()

	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var next_vert: int = 0
	var chamfer_len: float = maxf(0.0001, sqrt(depth * depth + inset * inset))
	var chamfer_xy: float = depth / chamfer_len
	var chamfer_z: float = inset / chamfer_len

	# 1) 外缘斜切倒角环（ob -> of，绕圆角平滑法线，与正面保持硬折边）
	var ob_start: int = next_vert
	var of_start: int = next_vert + count
	for i: int in range(count):
		var p: Vector2 = ob_pts[i]
		var n: Vector2 = n2d[i]
		tool.set_uv(Vector2(p.x * 4.5 + 0.5, p.y * 4.5 + 0.5))
		tool.set_normal(Vector3(n.x * chamfer_xy, n.y * chamfer_xy, chamfer_z))
		tool.add_vertex(Vector3(p.x, p.y, z0))
	for i: int in range(count):
		var p: Vector2 = of_pts[i]
		var n: Vector2 = n2d[i]
		tool.set_uv(Vector2(p.x * 4.5 + 0.5, p.y * 4.5 + 0.5))
		tool.set_normal(Vector3(n.x * chamfer_xy, n.y * chamfer_xy, chamfer_z))
		tool.add_vertex(Vector3(p.x, p.y, z1))
	next_vert += count * 2
	for i: int in range(count):
		var nxt: int = (i + 1) % count
		tool.add_index(ob_start + i)
		tool.add_index(ob_start + nxt)
		tool.add_index(of_start + nxt)
		tool.add_index(ob_start + i)
		tool.add_index(of_start + nxt)
		tool.add_index(of_start + i)

	# 2) 正面拉丝金属环面（of -> lip，法线朝 +Z）
	var f_out: int = next_vert
	var f_in: int = next_vert + count
	for i: int in range(count):
		var p: Vector2 = of_pts[i]
		tool.set_uv(Vector2(p.x * 4.5 + 0.5, p.y * 4.5 + 0.5))
		tool.set_normal(Vector3.BACK)
		tool.add_vertex(Vector3(p.x, p.y, z1))
	for i: int in range(count):
		var p: Vector2 = lip_pts[i]
		tool.set_uv(Vector2(p.x * 4.5 + 0.5, p.y * 4.5 + 0.5))
		tool.set_normal(Vector3.BACK)
		tool.add_vertex(Vector3(p.x, p.y, z1))
	next_vert += count * 2
	for i: int in range(count):
		var nxt: int = (i + 1) % count
		tool.add_index(f_out + i)
		tool.add_index(f_out + nxt)
		tool.add_index(f_in + nxt)
		tool.add_index(f_out + i)
		tool.add_index(f_in + nxt)
		tool.add_index(f_in + i)

	# 3) 内口微倒角高光唇（lip -> inf_drop）
	var z_lip: float = z1 - lip_drop
	if lip_inset > 0.0001 and lip_drop > 0.0001:
		var l_top: int = next_vert
		var l_bot: int = next_vert + count
		var lip_len: float = sqrt(lip_inset * lip_inset + lip_drop * lip_drop)
		var l_xy: float = -lip_drop / lip_len
		var l_z: float = lip_inset / lip_len
		for i: int in range(count):
			var p: Vector2 = lip_pts[i]
			var n: Vector2 = n2d[i]
			tool.set_uv(Vector2(p.x * 4.5 + 0.5, p.y * 4.5 + 0.5))
			tool.set_normal(Vector3(n.x * l_xy, n.y * l_xy, l_z))
			tool.add_vertex(Vector3(p.x, p.y, z1))
		for i: int in range(count):
			var p: Vector2 = in_pts[i]
			var n: Vector2 = n2d[i]
			tool.set_uv(Vector2(p.x * 4.5 + 0.5, p.y * 4.5 + 0.5))
			tool.set_normal(Vector3(n.x * l_xy, n.y * l_xy, l_z))
			tool.add_vertex(Vector3(p.x, p.y, z_lip))
		next_vert += count * 2
		for i: int in range(count):
			var nxt: int = (i + 1) % count
			tool.add_index(l_top + i)
			tool.add_index(l_top + nxt)
			tool.add_index(l_bot + nxt)
			tool.add_index(l_top + i)
			tool.add_index(l_bot + nxt)
			tool.add_index(l_bot + i)

	# 4) 垂直深嵌内孔壁（z_lip -> z0，法线指向孔内）
	var bore_top: int = next_vert
	var bore_bot: int = next_vert + count
	for i: int in range(count):
		var p: Vector2 = in_pts[i]
		var n: Vector2 = n2d[i]
		tool.set_uv(Vector2(float(i) / float(count), 0.0))
		tool.set_normal(Vector3(-n.x, -n.y, 0.0))
		tool.add_vertex(Vector3(p.x, p.y, z_lip))
	for i: int in range(count):
		var p: Vector2 = in_pts[i]
		var n: Vector2 = n2d[i]
		tool.set_uv(Vector2(float(i) / float(count), 1.0))
		tool.set_normal(Vector3(-n.x, -n.y, 0.0))
		tool.add_vertex(Vector3(p.x, p.y, z0))
	next_vert += count * 2
	for i: int in range(count):
		var nxt: int = (i + 1) % count
		tool.add_index(bore_top + i)
		tool.add_index(bore_top + nxt)
		tool.add_index(bore_bot + nxt)
		tool.add_index(bore_top + i)
		tool.add_index(bore_bot + nxt)
		tool.add_index(bore_bot + i)

	# 5) 背面封口环（inb -> ob，法线朝 -Z）
	var b_in: int = next_vert
	var b_out: int = next_vert + count
	for i: int in range(count):
		var p: Vector2 = in_pts[i]
		tool.set_uv(Vector2(p.x * 4.5 + 0.5, p.y * 4.5 + 0.5))
		tool.set_normal(Vector3.FORWARD)
		tool.add_vertex(Vector3(p.x, p.y, z0))
	for i: int in range(count):
		var p: Vector2 = ob_pts[i]
		tool.set_uv(Vector2(p.x * 4.5 + 0.5, p.y * 4.5 + 0.5))
		tool.set_normal(Vector3.FORWARD)
		tool.add_vertex(Vector3(p.x, p.y, z0))
	for i: int in range(count):
		var nxt: int = (i + 1) % count
		tool.add_index(b_in + i)
		tool.add_index(b_in + nxt)
		tool.add_index(b_out + nxt)
		tool.add_index(b_in + i)
		tool.add_index(b_out + nxt)
		tool.add_index(b_out + i)

	tool.generate_tangents()
	_meshes[key] = tool.commit()
	return _meshes[key] as ArrayMesh


## 圆角薄片（用于沉孔深槽底板或字标前方透明亚克力高光护片），正面朝 +Z。
func rounded_disc(size: Vector2, corner_radius: float, corner_segments: int = 6) -> ArrayMesh:
	var key: Array = [&"rounded_disc", size, corner_radius, corner_segments]
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var loop: Dictionary = _rounded_rect_loop(size, corner_radius, corner_segments)
	var pts: PackedVector2Array = loop["points"] as PackedVector2Array
	var count: int = pts.size()
	var inv_sx: float = 1.0 / maxf(0.0001, size.x)
	var inv_sy: float = 1.0 / maxf(0.0001, size.y)
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_uv(Vector2(0.5, 0.5))
	tool.set_normal(Vector3.BACK)
	tool.add_vertex(Vector3.ZERO)
	for i: int in range(count):
		var p: Vector2 = pts[i]
		tool.set_uv(Vector2(clampf(0.5 + p.x * inv_sx, 0.0, 1.0), clampf(0.5 - p.y * inv_sy, 0.0, 1.0)))
		tool.set_normal(Vector3.BACK)
		tool.add_vertex(Vector3(p.x, p.y, 0.0))
	for i: int in range(count):
		var nxt: int = (i + 1) % count
		tool.add_index(0)
		tool.add_index(1 + i)
		tool.add_index(1 + nxt)
	tool.generate_tangents()
	_meshes[key] = tool.commit()
	return _meshes[key] as ArrayMesh


## 单件无缝斜接 3D V 形导光箭（point_up = true 尖端朝 +Y，false 尖端朝 -Y；正面朝 +Z）。
func chevron_arrow(width: float, height: float, stroke: float, depth: float, point_up: bool = false) -> ArrayMesh:
	var key: Array = [&"chevron_arrow", width, height, stroke, depth, point_up]
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var hw: float = maxf(0.003, width * 0.5)
	var hh: float = maxf(0.002, height * 0.5)
	var h: float = hh * 2.0
	var arm_len: float = sqrt(hw * hw + h * h)
	var s: float = clampf(stroke, 0.001, minf(hw * 0.62, h * 0.68))
	# 先按尖端朝 +Y（^）构造严格斜接且末端垂切的一体六边形轮廓（从 +Z 看顺时针）
	var n_in: Vector2 = Vector2(-h / arm_len, -hw / arm_len)
	var miter_y: float = minf(s * arm_len / hw, h * 0.78)
	var v0: Vector2 = Vector2(0.0, hh)
	var v1: Vector2 = Vector2(hw, -hh)
	var v2: Vector2 = v1 + n_in * s
	v2.x = maxf(0.0005, v2.x)
	var v3: Vector2 = Vector2(0.0, hh - miter_y)
	var v4: Vector2 = Vector2(-v2.x, v2.y)
	var v5: Vector2 = Vector2(-hw, -hh)

	# 纵向居中对齐至 y = 0
	var y_mid: float = (v0.y + v2.y) * 0.5
	var raw_pts: Array[Vector2] = [v0, v1, v2, v3, v4, v5]
	for i: int in range(6):
		raw_pts[i].y -= y_mid

	var poly: Array[Vector2] = []
	if point_up:
		poly = raw_pts
	else:
		# 翻转 Y 指向 -Y（V），同时反转顺序以保持从 +Z 视角看顺时针
		for i: int in range(5, -1, -1):
			poly.append(Vector2(raw_pts[i].x, -raw_pts[i].y))

	var hz: float = depth * 0.5
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1) 正面（+Z）与背面（-Z）：沿内外尖端连线拆分为左右两块严格凸四边形，零断缝
	var inv_w: float = 1.0 / maxf(0.0001, width)
	var inv_h: float = 1.0 / maxf(0.0001, v0.y - v2.y)
	var quads: Array[Array] = []
	if point_up:
		# raw_pts: 0=外尖, 1=外右, 2=内右, 3=内尖, 4=内左, 5=外左
		quads = [[0, 1, 2, 3], [5, 0, 3, 4]]
	else:
		# reversed: 0=外左, 1=内左, 2=内尖, 3=内右, 4=外右, 5=外尖
		quads = [[0, 1, 2, 5], [2, 3, 4, 5]]

	for q: Array in quads:
		var a: Vector2 = poly[int(q[0])]
		var b: Vector2 = poly[int(q[1])]
		var c: Vector2 = poly[int(q[2])]
		var d: Vector2 = poly[int(q[3])]
		_flat_quad_n(tool,
				Vector3(a.x, a.y, hz), Vector3(b.x, b.y, hz),
				Vector3(c.x, c.y, hz), Vector3(d.x, d.y, hz),
				Vector3.BACK, inv_w, inv_h)
		_flat_quad_n(tool,
				Vector3(d.x, d.y, -hz), Vector3(c.x, c.y, -hz),
				Vector3(b.x, b.y, -hz), Vector3(a.x, a.y, -hz),
				Vector3.FORWARD, inv_w, inv_h)

	# 2) 外圈 6 条侧壁（顺时针轮廓向左旋转 90° 即为外法线）
	for i: int in range(6):
		var nxt: int = (i + 1) % 6
		var p0: Vector2 = poly[i]
		var p1: Vector2 = poly[nxt]
		var edge: Vector2 = p1 - p0
		var out_n: Vector2 = Vector2(-edge.y, edge.x).normalized()
		var n3: Vector3 = Vector3(out_n.x, out_n.y, 0.0)
		_flat_quad_n(tool,
				Vector3(p0.x, p0.y, -hz), Vector3(p1.x, p1.y, -hz),
				Vector3(p1.x, p1.y, hz), Vector3(p0.x, p0.y, hz),
				n3, inv_w, inv_h)

	tool.generate_tangents()
	_meshes[key] = tool.commit()
	return _meshes[key] as ArrayMesh


func _flat_quad_n(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		normal: Vector3, inv_w: float, inv_h: float) -> void:
	var verts: Array[Vector3] = [a, b, c, a, c, d]
	for p: Vector3 in verts:
		tool.set_uv(Vector2(clampf(0.5 + p.x * inv_w, 0.0, 1.0), clampf(0.5 - p.y * inv_h, 0.0, 1.0)))
		tool.set_normal(normal)
		tool.add_vertex(p)
