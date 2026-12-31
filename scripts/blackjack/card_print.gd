extends RefCounted
class_name BlackjackCardPrint

## 返回稳定的纹理引用。共享队列完成回读后原地换图，已绑定的材质无需重设。
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")
const CARD_SIZE: Vector2i = Vector2i(512, 716)
const FELT_SIZE: Vector2i = Vector2i(1980, 1260)
const RANKS: Array[String] = ["", "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const GOLD: Color = Color("#e8b84b")
const INK: Color = Color("#151321")
const RED: Color = Color("#bd1338")
const PAPER: Color = Color("#fffefa")
const VIOLET: Color = Color("#b86bff")
const MINT: Color = Color("#55ffda")

const ART_DIR: String = "res://assets/textures/blackjack/"
const SUITS: Array[String] = ["spades", "hearts", "clubs", "diamonds"]
const COURTS: Array[String] = ["jack", "queen", "king"]


static var _cache: Dictionary = {}
static var _owner: Node


static func prewarm() -> void:
	if DisplayServer.get_name() == "headless":
		return
	get_card_back_texture()
	get_card_face_texture(1, 0)
	get_card_face_texture(13, 1)
	for suit: int in range(4):
		for rank: int in range(1, 14):
			_print(&"face", rank, suit, PAPER, 3)


static func get_card_face_texture(rank: int, suit: int) -> Texture2D:
	return _print(&"face", clampi(rank, 1, 13), clampi(suit, 0, 3), PAPER)


static func get_card_back_texture() -> Texture2D:
	return _print(&"back", 0, 0, Color("#720e29"))


static func get_uv_peek_overlay_texture(rank: int, suit: int) -> Texture2D:
	return _print(&"peek", clampi(rank, 1, 13), clampi(suit, 0, 3), Color.TRANSPARENT)


static func create_felt_artwork_texture(blackjack_pays_2_to_1: bool = false) -> Texture2D:
	return _print(&"felt", int(blackjack_pays_2_to_1), 0, Color("#0c422e"))


static func clear_cache() -> void:
	if is_instance_valid(_owner):
		Surfaces.cancel_bakes_for_owner(_owner)
		_owner.queue_free()
	_owner = null
	_cache.clear()


static func _print(kind: StringName, rank: int, suit: int, base: Color, priority: int = 0) -> ImageTexture:
	var key: Array = [kind, rank, suit]
	if _cache.has(key):
		return _cache[key] as ImageTexture
	var resolution: Vector2i = FELT_SIZE if kind == &"felt" else CARD_SIZE
	var initial: Vector2i = resolution if DisplayServer.get_name() == "headless" else Vector2i.ONE
	var image: Image = Image.create(initial.x, initial.y, false, Image.FORMAT_RGBA8)
	image.fill(base)
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	_cache[key] = texture
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and DisplayServer.get_name() != "headless":
		if not is_instance_valid(_owner):
			_owner = Node.new()
			_owner.name = "BlackjackPrintQueue"
			tree.root.add_child.call_deferred(_owner)
		Surfaces.enqueue_viewport_bake(_owner, resolution, _canvas.bind(kind, rank, suit),
			_finish.bind(texture), priority, true, _owner.is_inside_tree)
	return texture


static func _canvas(kind: StringName, rank: int, suit: int) -> Control:
	var canvas: _Artwork = _Artwork.new()
	canvas.kind = kind
	canvas.rank = rank
	canvas.suit = suit
	return canvas


static func _finish(baked: ImageTexture, target: ImageTexture) -> void:
	target.set_image(baked.get_image())


class _Artwork extends Control:
	var kind: StringName
	var rank: int
	var suit: int
	var font: SystemFont = SystemFont.new()
	# CanvasItem 保存绘制命令时只保留 RID，贴图需持有到 SubViewport 回读结束。
	var sources: Array[Texture2D] = []

	func _ready() -> void:
		get_viewport().transparent_bg = kind == &"peek"
		font.font_names = PackedStringArray(["Cambria", "Times New Roman", "DejaVu Serif"])
		font.font_weight = 800

	func _draw() -> void:
		match kind:
			&"face": _face()
			&"back": _back()
			&"peek": _peek()
			&"felt": _felt()

	func _text(at: Vector2, caption: String, px: int, color: Color, stroke: int = 0) -> void:
		var width: float = font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var baseline: Vector2 = at + Vector2(-width * 0.5, px * 0.34)
		if stroke > 0:
			draw_string_outline(font, baseline, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px, stroke, INK)
		draw_string(font, baseline, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

	func _diamond(at: Vector2, w: float, h: float, color: Color) -> void:
		draw_colored_polygon(PackedVector2Array([at + Vector2.UP * h, at + Vector2.RIGHT * w,
			at + Vector2.DOWN * h, at + Vector2.LEFT * w]), color)

	# 以单位宽度绘制花色，避免依赖字体的符号回退。
	func _pip(at: Vector2, width: float, symbol: int, color: Color, angle: float = 0.0) -> void:
		draw_set_transform(at, angle, Vector2.ONE * width)
		if symbol == 0 or symbol == 2:
			draw_colored_polygon(PackedVector2Array([Vector2(-0.19, 0.53), Vector2(-0.062, 0.31),
				Vector2(0, 0), Vector2(0.062, 0.31), Vector2(0.19, 0.53)]), color)
		match symbol:
			0, 1:
				var flip: float = -1.0 if symbol == 0 else 1.0
				var offset: float = -0.094 if symbol == 0 else 0.0
				for side: int in [-1, 1]:
					draw_circle(Vector2(side * 0.218, offset - flip * 0.17), 0.278, color)
				draw_colored_polygon(PackedVector2Array([Vector2(-0.454, offset - flip * 0.024),
					Vector2(0.454, offset - flip * 0.024), Vector2(0, offset + flip * 0.49)]), color)
			2:
				draw_circle(Vector2(0, -0.244), 0.27, color)
				for side: int in [-1, 1]:
					draw_circle(Vector2(side * 0.231, 0.093), 0.262, color)
			3:
				_diamond(Vector2.ZERO, 0.43, 0.54, color)
		draw_set_transform(Vector2.ZERO)

	func artwork(id: String) -> Texture2D:
		var path: String = ART_DIR + id + ".png"
		if not ResourceLoader.exists(path):
			return null
		var texture: Texture2D = load(path) as Texture2D
		sources.append(texture)
		return texture

	func _paper() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), PAPER)
		var linen: Texture2D = artwork("linen_finish")
		if linen != null:
			draw_texture_rect(linen, Rect2(Vector2.ZERO, size), true, Color(1, 1, 1, 0.65))

	func _face() -> void:
		_paper()
		var color: Color = RED if suit % 2 == 1 else INK
		for side: int in [-1, 1]:
			var angle: float = 0.0 if side < 0 else PI
			var x: float = 256 + side * 204
			draw_set_transform(Vector2(x, 358 + side * 293), angle, Vector2(0.60 if rank == 10 else 0.91, 1))
			_text(Vector2.ZERO, RANKS[rank], 122, color)
			_pip(Vector2(x, 358 + side * 187), 74, suit, color, angle)
		if rank == 1:
			var ace: Texture2D = artwork("ace_spades") if suit == 0 else null
			if ace != null:
				draw_texture_rect(ace, Rect2(98, 198, 316, 312), false)
				_text(Vector2(256, 146), "BICYCLE", 57, INK)
				_text(Vector2(256, 191), "808", 25, INK)
				_text(Vector2(256, 550), "R O Y A L   2 1", 22, INK)
			else:
				_pip(size * 0.5, 260, suit, color)
		elif rank >= 11:
			var portrait: Texture2D = artwork("court_" + COURTS[rank - 11] + "_" + SUITS[suit])
			if portrait != null:
				draw_texture_rect(portrait, Rect2(94, 91, 324, 534), false)
			else:
				_court(color)
		else:
			_number(color)

	func _number(color: Color) -> void:
		var rows: int = 2 if rank < 6 else (3 if rank < 9 else 4)
		var width: float = 126.0 if rank < 4 else 96.0
		for row: int in range(rows):
			var y: float = lerpf(124, 592, float(row) / (rows - 1))
			var angle: float = PI if y > 358 else 0.0
			if rank < 4:
				_pip(Vector2(256, y), width, suit, color, angle)
			else:
				for x: float in [151.0, 361.0]:
					_pip(Vector2(x, y), width, suit, color, angle)
		if rank in [3, 5, 9]:
			_pip(size * 0.5, width, suit, color)
		if rank in [7, 8, 10]:
			var offset: float = 156.0 if rank == 10 else 117.0
			_pip(Vector2(256, 358 - offset), width, suit, color)
			if rank != 7:
				_pip(Vector2(256, 358 + offset), width, suit, color, PI)

	func _court(color: Color) -> void:
		draw_rect(Rect2(102, 110, 308, 496), INK, false, 6)
		for side: int in [-1, 1]:
			draw_set_transform(size * 0.5, 0 if side < 0 else PI)
			draw_rect(Rect2(-150, -64, 300, 66), Color("193375"))
			for i: int in range(6):
				_diamond(Vector2(-124 + 50 * i, -32), 21, 32, GOLD if i % 2 else RED)
			draw_circle(Vector2(0, -113), 74, INK)
			draw_circle(Vector2(0, -118), 60, PAPER)
			_text(Vector2(0, -112), RANKS[rank], 92, color)
			for x: int in [-65, 0, 65]:
				_diamond(Vector2(x, -183), 47, 56, GOLD)
				draw_circle(Vector2(x, -185), 12, RED)
		draw_set_transform(Vector2.ZERO)

	func _back() -> void:
		_paper()
		var back: Texture2D = artwork("bicycle_back_red")
		var panel: Rect2 = Rect2(25, 24, 462, 668)
		if back != null:
			draw_texture_rect(back, panel, false)
			return
		draw_rect(panel, RED)
		draw_rect(panel.grow(-10), PAPER, false, 4)
		for side: int in [-1, 1]:
			var center: Vector2 = Vector2(256, 358 + side * 152)
			for r: int in range(4):
				draw_arc(center, 60 + r * 5, 0, TAU, 96, PAPER, 1.2, true)
			for i: int in range(48):
				var spoke: Vector2 = Vector2.UP.rotated(i * TAU / 48)
				draw_arc(center + spoke * 98, 42, 0, TAU, 48, PAPER, 1.7, true)
			_pip(center, 82, 0, PAPER, PI if side > 0 else 0.0)

	func _peek() -> void:
		draw_circle(size * 0.5, 232, Color("#180831ec"))
		draw_arc(size * 0.5, 228, 0.0, TAU, 96, VIOLET, 14.0, true)
		_text(Vector2(256, 284), RANKS[rank], 242 if rank == 10 else 294, VIOLET, 10)
		_pip(Vector2(256, 481), 146, suit, MINT)

	func _arc_text(caption: String, y: float, px: int, spacing: float, color: Color) -> void:
		var radius: float = 1810.0
		var center: Vector2 = Vector2(990, y + radius)
		for i: int in range(caption.length()):
			var angle: float = (i - (caption.length() - 1) * 0.5) * spacing / radius
			draw_set_transform(center + Vector2.UP.rotated(angle) * radius, angle)
			_text(Vector2.ZERO, caption[i], px, color, 2)
		draw_set_transform(Vector2.ZERO)

	# 印版按 1980×1260 覆盖 1.024×0.664 m 桌垫，中心 (990, 630) 对应桌面 (0, 0.025)。
	# 经典赌场哑光羊毛绒布（去菱形格纹）+ 精致平面烫金下注圈。
	func _felt() -> void:
		var deep_green: Color = Color("#072a1d")
		var mid_green: Color = Color("#0e4b34")
		var warm_center: Color = Color("#13583e")
		draw_rect(Rect2(Vector2.ZERO, size), deep_green)
		for i: int in range(64):
			var t: float = float(i) / 63.0
			draw_set_transform(Vector2(990.0, 610.0), 0.0, Vector2(1.58, 1.0))
			var col: Color = deep_green.lerp(mid_green, minf(1.0, t * 1.25))
			if t > 0.65:
				col = col.lerp(warm_center, (t - 0.65) / 0.35)
			draw_circle(Vector2.ZERO, 860.0 - t * 720.0, col)
		draw_set_transform(Vector2.ZERO)

		# 细腻羊毛绒布纤维平铺底纹（替代旧版菱形格纹，凸显扑克牌与金属道具）
		var wool_tex: Texture2D = _make_wool_grain_texture()
		sources.append(wool_tex)
		draw_texture_rect(wool_tex, Rect2(Vector2.ZERO, size), true, Color(1.0, 1.0, 1.0, 0.24))

		var brass: Color = Color("#d19a4c")
		var bright: Color = Color("#ffe08e")
		draw_rect(Rect2(16, 16, 1948, 1228), brass, false, 3.0)
		draw_rect(Rect2(530, 108, 920, 236), brass, false, 4.0)

		# 精确对应 BetChipZone (z = 0.160 -> dz = +0.135 m -> y = 630 + 0.135 * 1897.59 ≈ 886)
		var bet_y: float = 886.0
		for side: int in [-1, 1]:
			for y: int in [108, 344]:
				_diamond(Vector2(990 + side * 460, y), 12, 12, GOLD)
			for y: int in [53, 1207]:
				_diamond(Vector2(990 + side * 937, y), 23, 23, GOLD)
				_diamond(Vector2(990 + side * 937, y), 16, 16, INK)
			# 两侧分牌下注圈：较细单线烫金呼应中央主圈（HAND_X = 0.160 -> dx ≈ 309.4 px）
			var split_bet: Vector2 = Vector2(990.0 + side * 309.4, bet_y)
			draw_arc(split_bet, 74.0, 0.0, TAU, 72, Color(GOLD.r, GOLD.g, GOLD.b, 0.62), 3.2, true)
			for j: int in range(3):
				var dx: float = 108.0 + 20.0 * j
				_diamond(split_bet + Vector2(side * dx, 0.0), 7 - j * 2, 11 - j * 3, Color(brass.r, brass.g, brass.b, 0.78))
			for j: int in range(2):
				var x: float = 990 + side * (577 + 90 * j)
				_pip(Vector2(x, 520 + 30 * j), 56, j if side < 0 else 3 - j, GOLD)
			# 金箔翼纹沿押注区向外收尖。
			for j: int in range(3):
				var start: Vector2 = Vector2(990 + side * (505 + 22 * j), bet_y + j * 13)
				draw_colored_polygon(PackedVector2Array([start, start + Vector2(side * (285 - j * 55), -4),
					start + Vector2(side * 34, 5)]), brass)
		for y: int in [366, 375]:
			draw_arc(Vector2(990, y + 1810), 1810, -2.02, -1.12159, 96, brass, 4.0, true)
		draw_arc(Vector2(990, 3622), 3100, -PI * 0.5 - 0.158, -PI * 0.5 + 0.158, 64, brass, 4.0, true)
		_arc_text("BLACKJACK PAYS 2 TO 1" if rank == 1 else "BLACKJACK PAYS 3 TO 2", 426, 55, 43, bright)
		_arc_text("DEALER STANDS ON ALL 17", 494, 35, 30, GOLD)

		# 中央单手主押注圈：纯平面精致双线烫金 + 四向小菱形点缀（彻底取代悬浮 3D 环）
		var center_bet: Vector2 = Vector2(990.0, bet_y)
		draw_arc(center_bet, 84.0, 0.0, TAU, 96, GOLD, 4.5, true)
		draw_arc(center_bet, 68.0, 0.0, TAU, 96, Color(brass.r, brass.g, brass.b, 0.90), 2.6, true)
		for dir: Vector2 in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
			var dp: Vector2 = center_bet + dir * 92.0
			_diamond(dp, 8.5 if dir.y != 0.0 else 11.5, 11.5 if dir.y != 0.0 else 8.5, bright)
		_pip(center_bet, 38.0, 0, Color(GOLD.r, GOLD.g, GOLD.b, 0.20))

	func _make_wool_grain_texture() -> ImageTexture:
		var img: Image = Image.create(128, 128, false, Image.FORMAT_RGBA8)
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 21077
		var noise: FastNoiseLite = FastNoiseLite.new()
		noise.frequency = 0.22
		noise.fractal_octaves = 2
		for y: int in range(128):
			for x: int in range(128):
				var n: float = noise.get_noise_2d(float(x), float(y))
				var fine: float = rng.randf() - 0.5
				var weave: float = 0.08 * sin(float(x + y) * 1.57)
				var v: float = clampf(0.5 + n * 0.26 + fine * 0.36 + weave, 0.0, 1.0)
				img.set_pixel(x, y, Color(v, v, v, 1.0))
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)
