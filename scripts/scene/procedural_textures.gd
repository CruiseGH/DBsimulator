extends RefCounted

## 同类表面共用三张纹理。像素值在启动时一次性写入，首次绘制前生成 mipmaps。
var _maps: Dictionary = {}
var _overlays: Dictionary = {}


func apply(material: StandardMaterial3D, kind: StringName, strength: float) -> void:
	if not _maps.has(kind):
		_maps[kind] = _generate(kind)
	var maps: Array[ImageTexture] = _maps[kind]
	material.albedo_texture = maps[0]
	material.normal_enabled = true
	material.normal_texture = maps[1]
	material.normal_scale = strength
	material.roughness_texture = maps[2]
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	if kind == &"felt":
		# 底色与黄铜嵌线已合成到同一张图，避免在操作面上叠放几何体。
		material.albedo_color = Color.WHITE


func acrylic_sheen(size: Vector2i = Vector2i(128, 256), diagonal_strength: float = 0.17, edge_bevel: float = 0.14) -> ImageTexture:
	var key: Array = [&"acrylic_sheen", size, diagonal_strength, edge_bevel]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var inv_x: float = 1.0 / float(maxi(1, size.x - 1))
	var inv_y: float = 1.0 / float(maxi(1, size.y - 1))
	for y: int in range(size.y):
		var v: float = float(y) * inv_y
		for x: int in range(size.x):
			var u: float = float(x) * inv_x
			var band_a: float = exp(-pow((u * 0.92 - v * 0.44 - 0.04) * 7.2, 2.0)) * diagonal_strength
			var band_b: float = exp(-pow((u * 0.92 - v * 0.44 - 0.24) * 14.0, 2.0)) * (diagonal_strength * 0.58)
			var band_c: float = exp(-pow((u * 0.92 - v * 0.44 + 0.22) * 12.0, 2.0)) * (diagonal_strength * 0.35)
			var edge_x: float = (1.0 - smoothstep(0.0, 0.055, u)) + (1.0 - smoothstep(0.0, 0.055, 1.0 - u))
			var edge_y: float = (1.0 - smoothstep(0.0, 0.045, v)) + (1.0 - smoothstep(0.0, 0.045, 1.0 - v))
			var edge_hi: float = minf(1.0, edge_x + edge_y * 0.7) * edge_bevel
			var top_glare: float = exp(-v * 9.0) * 0.06
			var alpha: float = clampf(0.045 + band_a + band_b + band_c + edge_hi + top_glare, 0.0, 0.34)
			img.set_pixel(x, y, Color(0.88, 0.94, 1.0, alpha))
	var tex: ImageTexture = _texture(img)
	_overlays[key] = tex
	return tex


## 街机/售货机透光亚克力按帽纹理：中心背光透亮、边缘内阴影压暗、顶部微弱高光边。
func button_cap_gradient(size: Vector2i = Vector2i(128, 128)) -> ImageTexture:
	var key: Array = [&"button_cap_gradient", size]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	var inv_x: float = 1.0 / float(maxi(1, size.x - 1))
	var inv_y: float = 1.0 / float(maxi(1, size.y - 1))
	for y: int in range(size.y):
		var v: float = float(y) * inv_y
		var dy: float = (v - 0.5) * 2.0
		for x: int in range(size.x):
			var u: float = float(x) * inv_x
			var dx: float = (u - 0.5) * 2.0
			var r2: float = dx * dx * 0.78 + dy * dy * 1.15
			var center_glow: float = exp(-r2 * 0.85) * 0.30
			var edge_vignette: float = clampf(maxf(absf(dx), absf(dy)), 0.0, 1.0)
			var inner_shadow: float = smoothstep(0.68, 1.0, edge_vignette) * 0.42
			var top_rim: float = exp(-pow((v - 0.09) * 14.0, 2.0)) * (1.0 - smoothstep(0.78, 1.0, absf(dx))) * 0.16
			var bottom_shade: float = smoothstep(0.72, 1.0, v) * 0.14
			var val: float = clampf(0.82 + center_glow - inner_shadow + top_rim - bottom_shade, 0.34, 1.0)
			img.set_pixel(x, y, Color(val, val, val))
	var tex: ImageTexture = _texture(img)
	_overlays[key] = tex
	return tex


## 出票口半透明防盗内翻挡板：细腻熏黑聚碳酸酯质感 + 柔和加强筋与斜向反光。
func chute_flap_texture(size: Vector2i = Vector2i(256, 64)) -> ImageTexture:
	var key: Array = [&"chute_flap", size]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var inv_x: float = 1.0 / float(maxi(1, size.x - 1))
	var inv_y: float = 1.0 / float(maxi(1, size.y - 1))
	for y: int in range(size.y):
		var v: float = float(y) * inv_y
		for x: int in range(size.x):
			var u: float = float(x) * inv_x
			var rib: float = pow(absf(sin(u * PI * 18.0)), 10.0)
			var sheen_a: float = exp(-pow((u * 0.85 - v * 0.45 - 0.12) * 8.0, 2.0)) * 0.18
			var sheen_b: float = exp(-pow((v - 0.18) * 9.0, 2.0)) * 0.12
			var edge_band: float = (1.0 - smoothstep(0.0, 0.08, v)) * 0.16 + (1.0 - smoothstep(0.0, 0.10, 1.0 - v)) * 0.22
			var alpha: float = clampf(0.28 + rib * 0.08 + sheen_a + sheen_b + edge_band, 0.20, 0.56)
			var lum: float = clampf(0.16 + rib * 0.12 + sheen_a * 1.65 + sheen_b * 1.2, 0.12, 0.72)
			img.set_pixel(x, y, Color(lum * 0.78, lum * 0.86, lum * 1.04, alpha))
	var tex: ImageTexture = _texture(img)
	_overlays[key] = tex
	return tex


## 嵌入式 VFD/LED 荧光数码屏暗底玻璃衬板纹理：精细扫描线、微点阵网格、四角校准标与边缘暗角。
func vfd_backdrop(size: Vector2i = Vector2i(512, 128)) -> ImageTexture:
	var key: Array = [&"vfd_backdrop", size]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	var inv_x: float = 1.0 / float(maxi(1, size.x - 1))
	var inv_y: float = 1.0 / float(maxi(1, size.y - 1))
	for y: int in range(size.y):
		var v: float = float(y) * inv_y
		var dy: float = (v - 0.5) * 2.0
		var scanline: float = 1.0 if (y % 4 == 0) else (0.72 if (y % 4 == 2) else 0.86)
		for x: int in range(size.x):
			var u: float = float(x) * inv_x
			var dx: float = (u - 0.5) * 2.0
			var radial: float = exp(-(dx * dx * 0.45 + dy * dy * 0.95) * 1.15)
			var cell_grid: float = 0.045 if (x % 8 == 0 or y % 8 == 0) else 0.0
			var edge_x: float = smoothstep(0.0, 0.06, u) * smoothstep(0.0, 0.06, 1.0 - u)
			var edge_y: float = smoothstep(0.0, 0.12, v) * smoothstep(0.0, 0.12, 1.0 - v)
			var vig: float = 0.38 + 0.62 * edge_x * edge_y
			var r: float = (0.018 + radial * 0.020 + cell_grid * 0.25) * scanline * vig
			var g: float = (0.048 + radial * 0.062 + cell_grid * 0.85) * scanline * vig
			var b: float = (0.056 + radial * 0.068 + cell_grid * 0.78) * scanline * vig

			# 四角精密校准 L 标与上下微刻度线
			var near_lx: bool = x >= 12 and x <= 34
			var near_rx: bool = x >= size.x - 35 and x <= size.x - 13
			var near_ty: bool = y >= 10 and y <= 28
			var near_by: bool = y >= size.y - 29 and y <= size.y - 11
			var is_corner_h: bool = (near_lx or near_rx) and (y == 10 or y == 11 or y == size.y - 11 or y == size.y - 12)
			var is_corner_v: bool = (near_ty or near_by) and (x == 12 or x == 13 or x == size.x - 13 or x == size.x - 14)
			var is_tick: bool = (y >= 6 and y <= 9 or y >= size.y - 10 and y <= size.y - 7) and (x >= 44 and x <= size.x - 45) and (x % 24 == 0)
			if is_corner_h or is_corner_v:
				r += 0.09
				g += 0.34
				b += 0.30
			elif is_tick:
				r += 0.04
				g += 0.16
				b += 0.15
			img.set_pixel(x, y, Color(clampf(r, 0.0, 1.0), clampf(g, 0.0, 1.0), clampf(b, 0.0, 1.0)))
	var tex: ImageTexture = _texture(img)
	_overlays[key] = tex
	return tex


## 兑奖托盘光学对位垫贴图（灰度亮度掩码，配合 emission 随薄荷绿/金色动态变色）。
func tray_alignment_pad(size: Vector2i = Vector2i(512, 384)) -> ImageTexture:
	var key: Array = [&"tray_alignment_pad", size]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	var inv_x: float = 1.0 / float(maxi(1, size.x - 1))
	var inv_y: float = 1.0 / float(maxi(1, size.y - 1))
	for y: int in range(size.y):
		var v: float = float(y) * inv_y
		var ay: float = absf(v - 0.5)
		for x: int in range(size.x):
			var u: float = float(x) * inv_x
			var ax: float = absf(u - 0.5)
			# 柔和磨砂底光 + 细微防滑点阵格纹
			var center_falloff: float = exp(-(ax * ax * 2.8 + ay * ay * 3.0))
			var micro_grid: float = 0.08 if ((x % 16 == 0) or (y % 16 == 0)) else 0.0
			var edge_dist: float = minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
			var edge_glow: float = (1.0 - smoothstep(0.0, 0.065, edge_dist)) * 0.42
			var val: float = 0.24 + center_falloff * 0.22 + micro_grid + edge_glow

			# 外圈细导光线
			var outer_box_x: bool = absf(ax - 0.445) < 0.0055 and ay <= 0.435
			var outer_box_y: bool = absf(ay - 0.430) < 0.007 and ax <= 0.450
			if outer_box_x or outer_box_y:
				val = maxf(val, 0.62)

			# 中心中奖票放置区四角高精度定位框（[  ]）
			var bx: float = 0.205
			var by: float = 0.340
			var arm_x: float = 0.065
			var arm_y: float = 0.090
			var corner_h: bool = absf(ay - by) < 0.009 and ax >= (bx - arm_x) and ax <= (bx + 0.006)
			var corner_v: bool = absf(ax - bx) < 0.007 and ay >= (by - arm_y) and ay <= (by + 0.008)
			if corner_h or corner_v:
				val = 1.0

			# 左右对称光学定位刻度与居中引导短线
			var side_tick: bool = absf(ax - 0.325) < 0.005 and ay < 0.24 and (y % 22 < 6)
			var center_tick_h: bool = ay < 0.0055 and ax >= 0.225 and ax <= 0.275
			var center_tick_v: bool = ax < 0.0045 and ay >= 0.360 and ay <= 0.405
			if side_tick or center_tick_h or center_tick_v:
				val = maxf(val, 0.78)

			val = clampf(val, 0.16, 1.0)
			img.set_pixel(x, y, Color(val, val, val))
	var tex: ImageTexture = _texture(img)
	_overlays[key] = tex
	return tex


func _texture(image: Image) -> ImageTexture:
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _generate(kind: StringName) -> Array[ImageTexture]:
	var size: Vector2i = Vector2i(192, 192)
	if kind == &"felt":
		size = Vector2i(780, 510)
	elif kind == &"walnut" or kind == &"floor":
		size = Vector2i(512, 320)
	var color: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	var height: Image = Image.create(size.x, size.y, false, Image.FORMAT_L8)
	var rough: Image = Image.create(size.x, size.y, false, Image.FORMAT_L8)
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.frequency = 0.11
	noise.fractal_octaves = 3
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 8603
	for y: int in range(size.y):
		for x: int in range(size.x):
			var grit: float = rng.randf() - 0.5
			var h: float = 0.5 + grit * 0.45
			var value: float = 0.95 + grit * 0.09
			var shine: float = 0.9 + grit * 0.18
			match kind:
				&"walnut", &"floor":
					var grain: float = noise.get_noise_2d(x * 0.15, y * 1.9)
					var rings: float = sin(y * 1.7 + noise.get_noise_2d(x * 0.23, y * 0.35) * 6.0)
					var floorboard: bool = kind == &"floor"
					var pitch: int = 32 if floorboard else 64
					var seam: bool = y % pitch == 0 or (floorboard and (x + floori(float(y) / pitch) * 71) % 171 == 0)
					h = 0.1 if seam else 0.5 + grain * 0.29 + rings * 0.06 + grit * 0.11
					value = 0.34 if seam else 0.68 + grain * 0.31 + grit * 0.07 + rings * 0.045
					shine = 0.99 if seam else 0.81 + grain * 0.17
				&"brick":
					h += noise.get_noise_2d(x, y) * 0.3
					value = 0.82 + h * 0.18
				&"brushed":
					h += noise.get_noise_2d(x * 0.04, y * 5.0) * 0.3
					value = 0.83 + h * 0.17
					shine = 0.68 + h * 0.31
				&"chrome":
					h = 0.5 + noise.get_noise_2d(x * 0.03, y * 6.5) * 0.12 + grit * 0.06
					value = 0.92 + h * 0.08
					shine = 0.24 + absf(noise.get_noise_2d(x * 0.05, y * 4.5)) * 0.18
				&"polymer":
					var pebble: float = noise.get_noise_2d(x * 1.45, y * 1.45)
					h = 0.5 + pebble * 0.38 + grit * 0.28
					value = 0.84 + pebble * 0.12 + grit * 0.06
					shine = 0.78 + pebble * 0.14 + grit * 0.08
				&"rubber_rib":
					var rib_phase: float = float(y % 12) / 12.0
					var groove: float = 0.18 if rib_phase < 0.36 else 0.78
					var diamond_knurl: float = 0.06 * sin(float(x) * 0.7) * sin(float(y) * 0.7)
					h = clampf(groove + grit * 0.10 + diamond_knurl, 0.05, 0.98)
					value = 0.55 + groove * 0.35 + grit * 0.05
					shine = 0.92 - groove * 0.16 + grit * 0.05
				&"marquee":
					value = 0.98 - 0.45 * absf(y / 96.0 - 1.0) + sin((x + y) * 0.53) * 0.042
				&"felt":
					var thread: float = 1.0 if (x + y * 2) % 4 < 2 else -1.0
					h += thread * 0.14
					shine = 0.98 + grit * 0.04
					color.set_pixel(x, y, _felt_pixel(mini(x, size.x - 1 - x), mini(y, size.y - 1 - y), h))
			if kind != &"felt":
				color.set_pixel(x, y, Color(value, value, value))
			height.set_pixel(x, y, Color(h, h, h))
			rough.set_pixel(x, y, Color(shine, shine, shine))
	height.bump_map_to_normal_map(1.3)
	return [_texture(color), _texture(height), _texture(rough)]


func _felt_pixel(x: int, y: int, grain: float) -> Color:
	var edge: int = mini(x, y)
	var diamond: int = absi(x - 25) + absi(y - 25)
	var stitch: bool = (edge == 7 or edge == 8) and maxi(x, y) % 9 < 5
	if diamond <= 16:
		if diamond >= 14 or diamond <= 7:
			return Color("d89950")
	elif stitch or edge == 24 or edge == 25 or edge == 31:
		return Color("b48148") if edge != 31 else Color("7d623d")
	return Color("263a3e") * (0.79 + grain * 0.42)
