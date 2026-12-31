extends RefCounted

## 只按几何参数缓存，材质由实例指定。跨模块共享同型程序化网格避免重复构建。
static var _meshes: Dictionary = {}


## Godot 4.3 的 dummy 渲染器在独占网格释放后仍查询其表面数。
## 仅在销毁前解除实例绑定，切换工位或暂时离树时保留模型。
static func prepare_for_deletion(branch: Node) -> void:
	if DisplayServer.get_name() != "headless":
		return
	for visual: GeometryInstance3D in branch.find_children("*", "GeometryInstance3D", true, false):
		visual.set_base(RID())
	if branch is GeometryInstance3D:
		(branch as GeometryInstance3D).set_base(RID())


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


## 沿 X 轴挤出 (Z, Y) 侧剖面凸多边形并生成平滑倒角的一体化楔形壳体（彻底避免多方块硬拼穿模）。
func beveled_wedge_x(profile_zy: PackedVector2Array, width_x: float, bevel: float = 4.0) -> ArrayMesh:
	var key: Array = [&"beveled_wedge_x", profile_zy, width_x, bevel]
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var n: int = profile_zy.size()
	if n < 3:
		return ArrayMesh.new()
	# 计算质心与包围盒尺寸，确保外轮廓沿 (Z, Y) 统一顺/逆时针
	var centroid: Vector2 = Vector2.ZERO
	var min_zy: Vector2 = profile_zy[0]
	var max_zy: Vector2 = profile_zy[0]
	for p: Vector2 in profile_zy:
		centroid += p
		min_zy = min_zy.min(p)
		max_zy = max_zy.max(p)
	centroid /= float(n)
	var span_zy: Vector2 = (max_zy - min_zy).max(Vector2.ONE * 0.001)
	var signed_area: float = 0.0
	for i: int in range(n):
		var a: Vector2 = profile_zy[i]
		var b: Vector2 = profile_zy[(i + 1) % n]
		signed_area += a.x * b.y - b.x * a.y
	var pts: PackedVector2Array = profile_zy.duplicate()
	if signed_area < 0.0:
		pts.reverse()

	var hw: float = width_x * 0.5
	var bvl: float = clampf(bevel, 0.0, minf(hw * 0.45, minf(span_zy.x, span_zy.y) * 0.22))
	var inset_pts: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in pts:
		var to_c: Vector2 = centroid - p
		var dist: float = to_c.length()
		if dist > 0.0001 and bvl > 0.0:
			inset_pts.append(p + to_c * minf(0.45, bvl / dist))
		else:
			inset_pts.append(p)

	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 两侧平端盖（±X）
	for side: int in [-1, 1]:
		var x_cap: float = float(side) * hw
		var n_cap: Vector3 = Vector3(float(side), 0.0, 0.0)
		var c3: Vector3 = Vector3(x_cap, centroid.y, centroid.x)
		var c_uv: Vector2 = (centroid - min_zy) / span_zy
		for i: int in range(n):
			var p0: Vector2 = inset_pts[i]
			var p1: Vector2 = inset_pts[(i + 1) % n]
			var v0: Vector3 = Vector3(x_cap, p0.y, p0.x)
			var v1: Vector3 = Vector3(x_cap, p1.y, p1.x)
			var uv0: Vector2 = (p0 - min_zy) / span_zy
			var uv1: Vector2 = (p1 - min_zy) / span_zy
			_emit_tri(tool, c3, v0, v1, c_uv, uv0, uv1, n_cap)

	# 周边主侧面与左右倒角带
	for i: int in range(n):
		var j: int = (i + 1) % n
		var p0: Vector2 = pts[i]
		var p1: Vector2 = pts[j]
		var ip0: Vector2 = inset_pts[i]
		var ip1: Vector2 = inset_pts[j]
		# CCW in (Z, Y) => outward normal in (Z, Y) is (dy, -dz)
		var e: Vector2 = p1 - p0
		var n_zy: Vector2 = Vector2(e.y, -e.x).normalized()
		var n_face: Vector3 = Vector3(0.0, n_zy.y, n_zy.x)
		var v_l0: Vector3 = Vector3(-hw + bvl, p0.y, p0.x)
		var v_l1: Vector3 = Vector3(-hw + bvl, p1.y, p1.x)
		var v_r0: Vector3 = Vector3(hw - bvl, p0.y, p0.x)
		var v_r1: Vector3 = Vector3(hw - bvl, p1.y, p1.x)
		var u0: float = float(i) / float(n)
		var u1: float = float(i + 1) / float(n)
		_emit_quad(tool, v_l0, v_r0, v_r1, v_l1, Vector2(0.0, u0), Vector2(1.0, u0), Vector2(1.0, u1), Vector2(0.0, u1), n_face)
		if bvl > 0.0:
			var cl0: Vector3 = Vector3(-hw, ip0.y, ip0.x)
			var cl1: Vector3 = Vector3(-hw, ip1.y, ip1.x)
			var nl: Vector3 = (n_face + Vector3.LEFT).normalized()
			_emit_quad(tool, cl0, v_l0, v_l1, cl1, Vector2(0.0, u0), Vector2(0.15, u0), Vector2(0.15, u1), Vector2(0.0, u1), nl)
			var cr0: Vector3 = Vector3(hw, ip0.y, ip0.x)
			var cr1: Vector3 = Vector3(hw, ip1.y, ip1.x)
			var nr: Vector3 = (n_face + Vector3.RIGHT).normalized()
			_emit_quad(tool, v_r0, cr0, cr1, v_r1, Vector2(0.85, u0), Vector2(1.0, u0), Vector2(1.0, u1), Vector2(0.85, u1), nr)

	tool.generate_tangents()
	var mesh: ArrayMesh = tool.commit()
	_meshes[key] = mesh
	return mesh


static func _emit_tri(
	tool: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	uva: Vector2,
	uvb: Vector2,
	uvc: Vector2,
	out_n: Vector3
) -> void:
	tool.set_normal(out_n)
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


static func _emit_quad(
	tool: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	uva: Vector2,
	uvb: Vector2,
	uvc: Vector2,
	uvd: Vector2,
	out_n: Vector3
) -> void:
	_emit_tri(tool, a, b, c, uva, uvb, uvc, out_n)
	_emit_tri(tool, a, c, d, uva, uvc, uvd, out_n)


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


## 高平滑一体成型圆角街机按帽：大圆弧倒角 + 微凸透镜面或微内凹指腹弧面 + 正面/侧壁 UV 严格分离。
func arcade_button_cap(size: Vector2, depth: float, corner_radius: float, front_bevel: float = 0.005,
		dome_height: float = 0.0018, corner_segments: int = 6, bevel_segments: int = 4,
		concave_depth: float = 0.0) -> ArrayMesh:
	var key: Array = [&"arcade_button_cap", size, depth, corner_radius, front_bevel, dome_height, corner_segments, bevel_segments, concave_depth]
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
	var eff_height: float = -concave_depth if concave_depth > 0.0 else dome_height
	var dome_edge_phi: float = atan2(2.0 * eff_height, dome_ref_span)

	# 1) 正面弧面（微凸透镜圆顶或微内凹指腹弧面）与平滑前缘大倒角，统一映射至纹理正面区 v ∈ [0.015, 0.855]
	var center_idx: int = 0
	tool.set_uv(Vector2(0.5, 0.015 + 0.5 * 0.840))
	tool.set_normal(Vector3.BACK)
	tool.add_vertex(Vector3(0.0, 0.0, z_front + eff_height))

	var dome_rings: int = 4 if concave_depth > 0.0 else 3
	var ring_starts: Array[int] = []
	var next_vert: int = 1
	var half_tx: float = maxf(0.010, size.x * 0.5 - bev)
	var half_ty: float = maxf(0.010, size.y * 0.5 - bev)
	for d: int in range(1, dome_rings + 1):
		var t: float = float(d) / float(dome_rings)
		var phi: float = atan2(2.0 * eff_height * t, dome_ref_span)
		var sin_p: float = sin(phi)
		var cos_p: float = cos(phi)
		ring_starts.append(next_vert)
		for i: int in range(ring_count):
			var p2: Vector2 = top_pts[i] * t
			var n2: Vector2 = outer_n2d[i]
			var u: float = 0.015 + clampf(0.5 + p2.x * inv_sx, 0.0, 1.0) * 0.970
			var v: float = 0.015 + clampf(0.5 - p2.y * inv_sy, 0.0, 1.0) * 0.840
			tool.set_uv(Vector2(u, v))
			var z_val: float
			if concave_depth > 0.0:
				var nx_r: float = p2.x / half_tx
				var ny_r: float = p2.y / half_ty
				var r2_ell: float = minf(1.0, nx_r * nx_r + ny_r * ny_r)
				z_val = z_front - concave_depth * (1.0 - r2_ell)
				var dz_dx: float = 2.0 * concave_depth * p2.x / (half_tx * half_tx)
				var dz_dy: float = 2.0 * concave_depth * p2.y / (half_ty * half_ty)
				tool.set_normal(Vector3(-dz_dx, -dz_dy, 1.0).normalized())
			else:
				z_val = z_front + eff_height * (1.0 - t * t)
				tool.set_normal(Vector3(n2.x * sin_p, n2.y * sin_p, cos_p).normalized())
			tool.add_vertex(Vector3(p2.x, p2.y, z_val))
		next_vert += ring_count

	# 前缘大圆弧倒角（从正面外沿平滑过渡至垂直侧壁肩部）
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


## 多级斜切倒角精密窗框：按 2D 剖面点 PackedVector2Array(radial_out, z_offset) 绕内孔四边斜接挤出，
## 每级斜面独立解析法线 + 均匀金属拉丝 UV，消除 90° 尖角内壁过曝泛白。
func stepped_bezel_frame(inner: Vector2, profile: PackedVector2Array) -> ArrayMesh:
	var key: Array = [&"stepped_bezel_frame", inner, profile]
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx: float = inner.x * 0.5
	var hy: float = inner.y * 0.5
	var pcount: int = profile.size()
	if pcount < 2:
		return tool.commit()

	# 四条边（顶、右、底、左），从 +Z 视角看顺时针排列
	var sx_signs: Array[float] = [-1.0, 1.0, 1.0, -1.0]
	var sy_signs: Array[float] = [1.0, 1.0, -1.0, -1.0]
	var edge_out_2d: Array[Vector2] = [
		Vector2(0.0, 1.0),
		Vector2(1.0, 0.0),
		Vector2(0.0, -1.0),
		Vector2(-1.0, 0.0),
	]

	for s: int in range(pcount - 1):
		var pr0: Vector2 = profile[s]
		var pr1: Vector2 = profile[s + 1]
		var dr: float = pr1.x - pr0.x
		var dz: float = pr1.y - pr0.y
		var seg_len: float = sqrt(dr * dr + dz * dz)
		if seg_len < 0.00001:
			continue
		# 剖面沿顺时针外环（从外背 -> 前面 -> 内孔壁）时，外法线垂直于 (dr, dz)
		# 若剖面按“外侧 -> 前面 -> 内侧”顺序定义：dr < 0 时法线朝 +Z；dz > 0 且 dr = 0 时法线朝外 (+r)
		var nr: float = dz / seg_len
		var nz: float = -dr / seg_len

		var v0: Array[Vector3] = []
		var v1: Array[Vector3] = []
		for c: int in range(4):
			v0.append(Vector3(sx_signs[c] * (hx + pr0.x), sy_signs[c] * (hy + pr0.x), pr0.y))
			v1.append(Vector3(sx_signs[c] * (hx + pr1.x), sy_signs[c] * (hy + pr1.x), pr1.y))

		for e: int in range(4):
			var nxt: int = (e + 1) % 4
			var out_dir: Vector2 = edge_out_2d[e]
			var n3: Vector3 = Vector3(out_dir.x * nr, out_dir.y * nr, nz).normalized()
			var a: Vector3 = v0[e]
			var b: Vector3 = v0[nxt]
			var c_pt: Vector3 = v1[nxt]
			var d: Vector3 = v1[e]
			# 按边向映射拉丝金属 UV（沿边方向为 U，使拉丝纹理顺着框条走）
			var along_x: bool = absf(out_dir.y) > 0.5
			var pts: Array[Vector3] = [a, b, c_pt, a, c_pt, d]
			for pt: Vector3 in pts:
				var u_coord: float = (pt.x * 2.2 + 0.5) if along_x else (pt.y * 2.2 + 0.5)
				var v_coord: float = (pt.y * 4.5 + 0.5) if along_x else (pt.x * 4.5 + 0.5)
				tool.set_uv(Vector2(u_coord, v_coord))
				tool.set_normal(n3)
				tool.add_vertex(pt)

	tool.generate_tangents()
	_meshes[key] = tool.commit()
	return _meshes[key] as ArrayMesh


## 贴合圆柱滚筒表面的弧面薄片（中心在滚筒轴心原点，角度 theta = 0 朝向 +Z，+theta 朝 +Y）。
func cylindrical_patch(radius: float, width: float, theta_min: float, theta_max: float, segments: int = 16) -> ArrayMesh:
	var key: Array = [&"cylindrical_patch", radius, width, theta_min, theta_max, segments]
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var segs: int = maxi(2, segments)
	var hw: float = width * 0.5
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(segs):
		var t0: float = float(i) / float(segs)
		var t1: float = float(i + 1) / float(segs)
		# v = 0 对应顶部 theta_max，v = 1 对应底部 theta_min
		var a0: float = lerpf(theta_max, theta_min, t0)
		var a1: float = lerpf(theta_max, theta_min, t1)
		var n0: Vector3 = Vector3(0.0, sin(a0), cos(a0))
		var n1: Vector3 = Vector3(0.0, sin(a1), cos(a1))
		var l0: Vector3 = Vector3(-hw, radius * n0.y, radius * n0.z)
		var r0: Vector3 = Vector3(hw, radius * n0.y, radius * n0.z)
		var l1: Vector3 = Vector3(-hw, radius * n1.y, radius * n1.z)
		var r1: Vector3 = Vector3(hw, radius * n1.y, radius * n1.z)
		tool.set_normal(n0)
		tool.set_uv(Vector2(0.0, t0))
		tool.add_vertex(l0)
		tool.set_normal(n0)
		tool.set_uv(Vector2(1.0, t0))
		tool.add_vertex(r0)
		tool.set_normal(n1)
		tool.set_uv(Vector2(1.0, t1))
		tool.add_vertex(r1)
		tool.set_normal(n0)
		tool.set_uv(Vector2(0.0, t0))
		tool.add_vertex(l0)
		tool.set_normal(n1)
		tool.set_uv(Vector2(1.0, t1))
		tool.add_vertex(r1)
		tool.set_normal(n1)
		tool.set_uv(Vector2(0.0, t1))
		tool.add_vertex(l1)
	tool.generate_tangents()
	_meshes[key] = tool.commit()
	return _meshes[key] as ArrayMesh


## 贴合圆柱滚筒曲面的竖向倒角隔条（沿 X 方向截面梯形收窄，沿 theta 弧线平滑弯曲入上下凹槽）。
func curved_divider_rail(inner_r: float, outer_r: float, base_w: float, top_w: float,
		theta_min: float, theta_max: float, segments: int = 24) -> ArrayMesh:
	var key: Array = [&"curved_divider_rail", inner_r, outer_r, base_w, top_w, theta_min, theta_max, segments]
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var segs: int = maxi(4, segments)
	var hb: float = base_w * 0.5
	var ht: float = top_w * 0.5
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dx: float = hb - ht
	var dr: float = outer_r - inner_r
	var slope_len: float = maxf(0.0001, sqrt(dx * dx + dr * dr))
	var sn_x: float = dr / slope_len
	var sn_r: float = dx / slope_len

	for i: int in range(segs):
		var t0: float = float(i) / float(segs)
		var t1: float = float(i + 1) / float(segs)
		var a0: float = lerpf(theta_max, theta_min, t0)
		var a1: float = lerpf(theta_max, theta_min, t1)
		var rdir0: Vector3 = Vector3(0.0, sin(a0), cos(a0))
		var rdir1: Vector3 = Vector3(0.0, sin(a1), cos(a1))

		var fl0: Vector3 = Vector3(-ht, outer_r * rdir0.y, outer_r * rdir0.z)
		var fr0: Vector3 = Vector3(ht, outer_r * rdir0.y, outer_r * rdir0.z)
		var fl1: Vector3 = Vector3(-ht, outer_r * rdir1.y, outer_r * rdir1.z)
		var fr1: Vector3 = Vector3(ht, outer_r * rdir1.y, outer_r * rdir1.z)

		var bl0: Vector3 = Vector3(-hb, inner_r * rdir0.y, inner_r * rdir0.z)
		var br0: Vector3 = Vector3(hb, inner_r * rdir0.y, inner_r * rdir0.z)
		var bl1: Vector3 = Vector3(-hb, inner_r * rdir1.y, inner_r * rdir1.z)
		var br1: Vector3 = Vector3(hb, inner_r * rdir1.y, inner_r * rdir1.z)

		# 1) 正面弧脊
		_curved_quad(tool, fl0, fr0, fr1, fl1, rdir0, rdir1, t0, t1)
		# 2) 右斜倒角壁
		var nr0: Vector3 = Vector3(sn_x, rdir0.y * sn_r, rdir0.z * sn_r).normalized()
		var nr1: Vector3 = Vector3(sn_x, rdir1.y * sn_r, rdir1.z * sn_r).normalized()
		_curved_quad(tool, fr0, br0, br1, fr1, nr0, nr1, t0, t1)
		# 3) 左斜倒角壁
		var nl0: Vector3 = Vector3(-sn_x, rdir0.y * sn_r, rdir0.z * sn_r).normalized()
		var nl1: Vector3 = Vector3(-sn_x, rdir1.y * sn_r, rdir1.z * sn_r).normalized()
		_curved_quad(tool, bl0, fl0, fl1, bl1, nl0, nl1, t0, t1)

	tool.generate_tangents()
	_meshes[key] = tool.commit()
	return _meshes[key] as ArrayMesh


func _curved_quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		n0: Vector3, n1: Vector3, t0: float, t1: float) -> void:
	tool.set_normal(n0)
	tool.set_uv(Vector2(0.0, t0))
	tool.add_vertex(a)
	tool.set_normal(n0)
	tool.set_uv(Vector2(1.0, t0))
	tool.add_vertex(b)
	tool.set_normal(n1)
	tool.set_uv(Vector2(1.0, t1))
	tool.add_vertex(c)
	tool.set_normal(n0)
	tool.set_uv(Vector2(0.0, t0))
	tool.add_vertex(a)
	tool.set_normal(n1)
	tool.set_uv(Vector2(1.0, t1))
	tool.add_vertex(c)
	tool.set_normal(n1)
	tool.set_uv(Vector2(0.0, t1))
	tool.add_vertex(d)


## 贴合圆柱滚筒表面的空心中奖霓虹边框（四个贴弧边条无缝围合单格，零遮挡零穿模）。
func curved_cell_border(radius: float, outer_w: float, stroke_w: float,
		theta_min: float, theta_max: float, stroke_theta: float, segments: int = 10) -> ArrayMesh:
	var key: Array = [&"curved_cell_border", radius, outer_w, stroke_w, theta_min, theta_max, stroke_theta, segments]
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw_out: float = outer_w * 0.5
	var hw_in: float = maxf(0.002, hw_out - stroke_w)
	var th_in_min: float = minf(theta_max - 0.002, theta_min + stroke_theta)
	var th_in_max: float = maxf(theta_min + 0.002, theta_max - stroke_theta)
	# 上横条、下横条、左竖条、右竖条
	_append_cyl_strip(tool, radius, -hw_out, hw_out, th_in_max, theta_max, 2)
	_append_cyl_strip(tool, radius, -hw_out, hw_out, theta_min, th_in_min, 2)
	_append_cyl_strip(tool, radius, -hw_out, -hw_in, th_in_min, th_in_max, maxi(4, segments))
	_append_cyl_strip(tool, radius, hw_in, hw_out, th_in_min, th_in_max, maxi(4, segments))
	tool.generate_tangents()
	_meshes[key] = tool.commit()
	return _meshes[key] as ArrayMesh


func _append_cyl_strip(tool: SurfaceTool, radius: float, x0: float, x1: float,
		th_min: float, th_max: float, segs: int) -> void:
	for i: int in range(segs):
		var t0: float = float(i) / float(segs)
		var t1: float = float(i + 1) / float(segs)
		var a0: float = lerpf(th_max, th_min, t0)
		var a1: float = lerpf(th_max, th_min, t1)
		var n0: Vector3 = Vector3(0.0, sin(a0), cos(a0))
		var n1: Vector3 = Vector3(0.0, sin(a1), cos(a1))
		var l0: Vector3 = Vector3(x0, radius * n0.y, radius * n0.z)
		var r0: Vector3 = Vector3(x1, radius * n0.y, radius * n0.z)
		var l1: Vector3 = Vector3(x0, radius * n1.y, radius * n1.z)
		var r1: Vector3 = Vector3(x1, radius * n1.y, radius * n1.z)
		_curved_quad(tool, l0, r0, r1, l1, n0, n1, t0, t1)
