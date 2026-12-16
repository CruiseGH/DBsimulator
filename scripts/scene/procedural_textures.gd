extends RefCounted

## 同类表面共用三张纹理。像素值在启动时一次性写入，首次绘制前生成 mipmaps。
var _maps: Dictionary = {}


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
