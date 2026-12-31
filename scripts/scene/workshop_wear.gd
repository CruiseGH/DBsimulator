extends RefCounted

## 局部使用痕迹。保留原有木纹、绒面印刷和法线，磨损层只混合底色。
const Detail = preload("res://scripts/scene/machined_detail.gd")
static var _stains: Dictionary = {}


static func weather(mat: StandardMaterial3D, surface: StringName) -> void:
	if not _stains.has(surface):
		_stains[surface] = _wear_map(surface)
	mat.detail_enabled = true
	mat.detail_albedo = _stains[surface]


static func _wear_map(surface: StringName) -> ImageTexture:
	var cloth: bool = surface == &"felt"
	var leather: bool = surface == &"leather"
	var width: int = 512 if cloth or leather else 256
	var height: int = 64 if leather else 256
	var image: Image = Image.create(width, height, false, Image.FORMAT_RGBA8)
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 4781
	noise.frequency = 0.038
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4177
	for y: int in range(height):
		var v: float = float(y) / (height - 1)
		for x: int in range(width):
			var u: float = float(x) / (width - 1)
			var grain: float = rng.randf_range(-0.23, 0.23)
			var dirt: float = noise.get_noise_2d(x, y) + grain
			var edge: float = minf(minf(u, 1.0 - u) * 1.55, minf(v, 1.0 - v))
			var stain: Color = Color("110b13")
			stain.a = 0.018 + smoothstep(0.04, 0.64, dirt) * 0.075
			if cloth:
				# 压条遮光，双手经常摩擦的两翼掉绒，桌心为牌面留白。
				var rim: float = exp(-edge * 68.0)
				var rub: float = exp(-pow((absf(u - 0.5) - 0.32) / 0.10, 2.0) - pow((v - 0.72) / 0.26, 2.0))
				stain.a *= 0.14 + 0.75 * rim
				stain.a += rim * 0.20
				if dirt < -0.14:
					stain = Color(Color("88a192"), (-dirt - 0.14) * (0.008 + 0.065 * rub + 0.042 * rim))
			elif leather:
				var contact: float = exp(-pow((absf(u - 0.5) - 0.27) / 0.11, 2.0))
				var crease: float = absf(noise.get_noise_2d(x * 2.2 + y * 0.42, y * 0.74))
				var wear: float = smoothstep(0.30, 1.22, contact - dirt)
				stain = Color(Color("b46842"), wear * (0.25 + grain * 0.38) + 0.035)
				if crease < 0.044:
					stain = Color(Color("150b11"), (1.0 - crease * 22.0) * (0.19 + 0.41 * contact))
			elif surface == &"wood":
				stain.a += exp(-edge * 28.0) * 0.14
				if dirt < -0.32:
					stain = Color(Color("d59a61"), (-dirt - 0.32) * 0.18)
			image.set_pixel(x, y, stain)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


# 破口用残皮缝合，两道胶带绕过前唇，在背后收头；尺寸为毫米。
static func mend(d: Detail, at: Vector3, depth: float, patch: Material, thread: Material, tape: Material) -> void:
	var tilt: Basis = Basis(Vector3.UP, 0.065)
	d.block(at, Vector3(107, 3, depth - 11), patch, 1.4, tilt)
	for side: int in [-1, 1]:
		for i: int in range(4):
			var p: Vector3 = at + tilt * Vector3(side * 52, 1.8, (i - 1.5) * 9)
			d.block(p, Vector3(15, 1.4, 2), thread, 0.5, Basis(Vector3.UP, 0.28 * side))
	for i: int in range(2):
		var point: Vector3 = at + Vector3(19 + 16 * i, 2 + i, 0)
		var angle: Basis = Basis(Vector3.UP, 0.11 - 0.18 * i)
		d.block(point, Vector3(21, 2, depth + 1), tape, 0.8, angle)
		for side: int in [-1, 1]:
			d.block(point + angle * Vector3(0, -11, side * depth * 0.5), Vector3(21, 23, 2), tape, 0.8, angle)
