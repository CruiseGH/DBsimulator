extends RefCounted

## 全场复用老虎机的做旧工艺。底色、凹凸、金属度及粗糙度共享磨损遮罩，切换工位复用贴图。
const SIZE: int = 256
const PIGMENTS: Dictionary = {
	&"putty": Color("#c4bca3"),
	&"signal": Color("#df6928"),
	&"enamel": Color("#782f40"),
	&"steel": Color("#76838e"),
	&"petrol": Color("#22516a"),
	&"jade": Color("#225344"),
	&"blue": Color("#485962"),
	&"brass": Color("#d4a364"),
	&"gunmetal": Color("#282735"),
}
static var _tiles: Dictionary = {}
static var _abrasion: ImageTexture
static var _glass: ImageTexture
static var _grain: Image
static var _smudge: Image


static func _texture(image: Image) -> ImageTexture:
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func _noise(seed_value: int, freq: float) -> Image:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = freq
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.58
	return noise.get_seamless_image(SIZE, SIZE)


static func metal(kind: StringName, scale: float, tint: Color = Color.WHITE) -> StandardMaterial3D:
	return _metal(kind, scale, tint, false)


# 常擦拭的设备只留下细划痕、局部露底和哑光差异。同类部件共享这套贴图，旧版 metal() 留作 v4.0 样板复查。
static func serviced_metal(kind: StringName, scale: float, tint: Color = Color.WHITE) -> StandardMaterial3D:
	return _metal(kind, scale, tint, true)


static func _metal(kind: StringName, scale: float, tint: Color, serviced: bool) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	var key: StringName = StringName("serviced_" + String(kind)) if serviced else kind
	if not _tiles.has(key):
		_tiles[key] = _metal_maps(kind, PIGMENTS[kind], serviced)
	var maps: Array[ImageTexture] = _tiles[key]
	# 毫米级蚀斑跨越整个倒角，避免同一块板的长边把纹理拉长。
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * scale
	mat.uv1_triplanar_sharpness = 5.0
	mat.albedo_color = tint
	_apply_maps(mat, maps)
	mat.metallic = 1.0
	mat.metallic_texture = maps[2]
	mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	return mat


# 频繁握取会磨平细纹，让扶手和取票唇比周围护板更容易接到高光。
static func polished_contact(source: StandardMaterial3D) -> StandardMaterial3D:
	var mat: StandardMaterial3D = source.duplicate() as StandardMaterial3D
	mat.roughness *= 0.68
	mat.normal_scale *= 0.57
	return mat


static func _apply_maps(mat: StandardMaterial3D, maps: Array[ImageTexture]) -> void:
	mat.albedo_texture = maps[0]
	mat.normal_enabled = true
	mat.normal_texture = maps[1]
	mat.normal_scale = 0.78
	mat.roughness = 1.0
	mat.roughness_texture = maps[2]
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


# 腕垫沿 X 轴车削，在手掌常压处收扁，胶带两侧的皮面略微隆起。
static func cushion_profile() -> PackedVector2Array:
	var profile: PackedVector2Array = PackedVector2Array()
	for i: int in range(161):
		var x: float = (float(i) / 160.0 - 0.5) * 1.11
		var contact: float = _contact(x)
		var folded: float = sin(x * 221.0) * sin(x * 87.0)
		var radius: float = 0.030 + contact * (folded * 0.0014 - 0.0036)
		radius += 0.002 * exp(-pow((absf(x - 0.36) - 0.059) / 0.015, 2.0))
		profile.append(Vector2(radius, x))
	return profile


static func _contact(x: float) -> float:
	return exp(-pow((x + 0.36) / 0.105, 2.0)) + exp(-pow((x - 0.31) / 0.18, 2.0))


static func cushion_material(serviced: bool = false) -> StandardMaterial3D:
	var key: StringName = &"serviced_cushion" if serviced else &"cushion"
	if not _tiles.has(key):
		_tiles[key] = _leather_maps(serviced)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	_apply_maps(mat, _tiles[key])
	mat.metallic_specular = 0.36
	return mat


static func _leather_maps(serviced: bool) -> Array[ImageTexture]:
	var color_map: Image = Image.create(128, 768, false, Image.FORMAT_RGB8)
	var relief: Image = Image.create(128, 768, false, Image.FORMAT_L8)
	var surface: Image = Image.create(128, 768, false, Image.FORMAT_RGB8)
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 426
	noise.frequency = 0.069
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4653
	for j: int in range(768):
		var x: float = (0.5 - float(j) / 767.0) * 1.11
		var palm: float = _contact(x)
		for i: int in range(128):
			var grain: float = rng.randf_range(-0.5, 0.5)
			var patch: float = noise.get_noise_2d(i, j)
			var rub: float = palm * exp(-pow((i - 27) / 16.0, 2.0))
			var crease: float = absf(noise.get_noise_2d(0.45 * i, j * 1.7 + i * 0.13))
			var split: float = (1.0 - smoothstep(0.02, 0.13, crease)) * (0.16 + rub * 0.61)
			var fray: float = smoothstep(0.93, 1.19, rub + 0.84 * patch + grain * 0.3)
			if serviced:
				# 皮面保留压痕和掌下的磨亮区，裂沟集中在反复弯折处。
				patch *= 0.24
				grain *= 0.65
				split *= 0.34 + 0.48 * palm
				fray *= 0.58
			var finish: Color = Color("#682837").lerp(Color("#b55e45"), rub * 0.73)
			finish = finish.lerp(Color("#d99c63"), fray)
			var value: float = 1.0 + patch * 0.45 + grain * 0.24 - split * 0.88
			color_map.set_pixel(i, j, Color(finish.r * value, finish.g * value, finish.b * value))
			relief.set_pixel(i, j, Color(0.52 + grain * 0.16 - split * 0.38 - fray * 0.17, 0, 0))
			surface.set_pixel(i, j, Color(1, 0.68 - rub * 0.38 + fray * 0.58 + split * 0.25, 0))
	relief.bump_map_to_normal_map(1.6)
	return [_texture(color_map), _texture(relief), _texture(surface)]


static func _metal_maps(kind: StringName, base: Color, serviced: bool) -> Array[ImageTexture]:
	if _grain == null:
		_grain = _noise(513, 0.139)
		_smudge = _noise(1717, 0.026)
	var paint: bool = kind != &"steel" and kind != &"brass"
	var copper: bool = kind == &"brass"
	var tarnish: Color = Color("#336b60") if copper else Color("#8d4727")
	var worn: Color = Color("#e2b570") if copper else Color("#aaa390")
	if kind == &"gunmetal":
		worn = Color("#827567")
		tarnish = Color("#673321")
	if serviced:
		tarnish = Color("8d673d") if copper else base.darkened(0.23)
		worn = Color("e8bd78") if copper else Color("9babb5")
	var color_map: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var relief: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_L8)
	var surface: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 817
	for y: int in range(SIZE):
		var brushing: float = rng.randf_range(-0.05, 0.05) if not paint else 0.0
		for x: int in range(SIZE):
			var grit: float = rng.randf_range(-0.5, 0.5)
			var fine: float = _grain.get_pixel(x, y).r - 0.5
			var stain: float = _smudge.get_pixel(x, y).r - 0.5
			var damage: float = stain + fine * 0.64 + grit * 0.12
			if kind == &"gunmetal":
				damage *= 0.86
			var oxide: float
			var bare: float
			var pit: float = smoothstep(0.32, 0.45, damage)
			if serviced:
				# 大面保留连续的底漆。极少数深缺口才露出金属，浅痕主要改变反光。
				oxide = smoothstep(0.30, 0.47, damage) * 0.44
				bare = smoothstep(0.36, 0.51, -damage) * (0.52 if paint else 0.32)
				pit *= 0.12
				stain *= 0.21
				fine *= 0.52
				grit *= 0.57
				damage *= 0.50
			else:
				oxide = smoothstep(0.16 if copper else 0.21, 0.36, damage)
				bare = smoothstep(0.305 if paint else 0.23, 0.40, -damage)
			var finish: Color = base.lerp(worn, bare).lerp(tarnish, oxide)
			var value: float = 0.92 - stain * 0.81 + fine * 0.35 + grit * 0.19 + brushing - pit * 0.47
			color_map.set_pixel(x, y, Color(finish.r * value, finish.g * value, finish.b * value))
			var height: float = 0.51 + fine * 0.19 + grit * 0.063 + brushing - 0.28 * pit + 0.10 * oxide
			relief.set_pixel(x, y, Color(height - bare * 0.18, 0, 0))
			var rough: float = clampf(0.55 + damage * 0.4 + oxide * 0.26 - bare * 0.10, 0.29, 0.97)
			var metallic: float = lerpf(0.15 if paint else 0.58, 0.82, bare) * (1.0 - oxide)
			surface.set_pixel(x, y, Color(1, rough, metallic))
	# 镀层被工具划过的方向性亮痕，沟底比周围的氧化面更光滑。
	for i: int in range(24 if paint else 49):
		var origin: Vector2 = Vector2(rng.randf_range(0, SIZE), rng.randf_range(0, SIZE))
		var heading: Vector2 = Vector2.RIGHT.rotated(rng.randf_range(-0.53, 0.26))
		var run: int = rng.randi_range(6, 56)
		for j: int in range(run):
			var p: Vector2i = Vector2i(origin + heading * j)
			var strength: float = sin(PI * j / run) * rng.randf_range(0.16, 0.72)
			if serviced:
				strength *= 0.42
			var pos: Vector2i = (p + Vector2i(SIZE, SIZE)) % SIZE
			color_map.set_pixelv(pos, color_map.get_pixelv(pos).lerp(worn, strength))
			surface.set_pixelv(pos, Color(1.0, 0.41, 0.52) if serviced else Color(1.0, 0.32, 0.75))
			relief.set_pixelv(pos, Color(0.48 - strength * 0.32, 0, 0))
	relief.bump_map_to_normal_map(2.1)
	return [_texture(color_map), _texture(relief), _texture(surface)]


# 亚克力表层的浅划痕。独立于按键的发光和悬停状态。
static func scuffed_acrylic() -> ImageTexture:
	if _abrasion != null:
		return _abrasion
	var img: Image = Image.create(256, 256, false, Image.FORMAT_RGBA8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 6331
	for y: int in range(224):
		for x: int in range(256):
			var edge: float = minf(mini(x, 255 - x), mini(y, 223 - y))
			var soil: float = exp(-edge * 0.054) * rng.randf_range(0.11, 0.78)
			img.set_pixel(x, y, Color(0.13, 0.06, 0.04, soil))
	for i: int in range(136):
		var origin: Vector2 = Vector2(rng.randf_range(3, 253), rng.randf_range(8, 216))
		var dir: Vector2 = Vector2.RIGHT.rotated(rng.randf_range(-1.7, -0.25))
		var length: int = rng.randi_range(4, 42)
		for j: int in range(length):
			var p: Vector2i = Vector2i(origin + dir * j)
			if p.x < 1 or p.x >= 255 or p.y < 1:
				break
			img.set_pixelv(p, Color(1, 0.87, 0.66, sin(PI * j / length) * rng.randf_range(0.10, 0.44)))
	_abrasion = _texture(img)
	return _abrasion


# 玻璃背印褪色，压边积尘。烟渍沿边向内衰减，保留灯箱字样和赔率。
static func smoked_glass() -> ImageTexture:
	if _glass != null:
		return _glass
	var img: Image = Image.create(768, 128, false, Image.FORMAT_RGBA8)
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 807
	noise.frequency = 0.038
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 413
	for x: int in range(768):
		var run: float = smoothstep(0.10, 0.45, noise.get_noise_2d(x * 2, 51))
		for y: int in range(128):
			var dist: float = minf(mini(x, 767 - x), mini(y, 127 - y))
			var edge: float = exp(-dist * 0.081)
			var dust: float = noise.get_noise_2d(x, y) + rng.randf_range(-0.23, 0.23)
			var drip: float = run * exp(-y / 32.0)
			var alpha: float = 0.025 + dust * 0.075 + edge * (0.56 + dust * 0.84) + 0.41 * drip
			var color: Color = Color("#251520").lerp(Color("#dda969"), smoothstep(0.24, 0.64, dust + edge * 0.10))
			if rng.randf() < edge * 0.036:
				color = Color("#e6cb99")
				alpha = 0.82
			var glare: float = exp(-pow((x + y * 0.63 - 164.0) / 52.0, 2.0))
			color = color.lerp(Color("#ffe4c9"), glare * 0.58)
			color.a = clampf(alpha + glare * 0.095, 0.0, 0.90)
			img.set_pixel(x, y, color)
	_glass = _texture(img)
	return _glass
