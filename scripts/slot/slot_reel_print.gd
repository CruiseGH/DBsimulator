extends RefCounted
class_name SlotReelPrint

## 3×3 五线机械滚轮老虎机高清复古霓虹印刷画板生成器：
## - 三根滚筒共用 8 格符号图集，每格 448×264。所有画板左半为 2X，右半为 3X。
##   优先加载 assets/textures/slot_machine/*.png 透明底精绘图标（对标撕撕乐印刷工艺），缺图时自动回退至矢量绘制
## - 顶部 Art-Deco 复古霓虹灯箱画布（2048×348，超清粗体英文）
## - 下腹复古背光腹板 Belly Glass 画布（2048×368，头奖速览 + 5 线彩色简图）
## - 左槽副台 3×3 五线赔率表立牌画布（1024×1366，高清放大中文）

const Cfg = preload("res://scripts/core/slot_machine_config.gd")

const REEL_SYMBOLS: Array[String] = [
	Cfg.SYM_CHERRY, Cfg.SYM_LEMON, Cfg.SYM_BAR_1, Cfg.SYM_BELL,
	Cfg.SYM_BAR_3, Cfg.SYM_SEVEN, Cfg.SYM_WILD_2X, Cfg.SYM_DIAMOND,
]
const REEL_CELL_SIZE: Vector2i = Vector2i(448, 264)
const MARQUEE_TEX_SIZE: Vector2i = Vector2i(2048, 348)
const BELLY_TEX_SIZE: Vector2i = Vector2i(2048, 368)
const PAYTABLE_TEX_SIZE: Vector2i = Vector2i(1024, 1366)

const ICON_PATHS: Dictionary = {
	Cfg.SYM_CHERRY: "res://assets/textures/slot_machine/cherry.png",
	Cfg.SYM_LEMON: "res://assets/textures/slot_machine/lemon.png",
	Cfg.SYM_BAR_1: "res://assets/textures/slot_machine/bar_1.png",
	Cfg.SYM_BELL: "res://assets/textures/slot_machine/bell.png",
	Cfg.SYM_BAR_3: "res://assets/textures/slot_machine/bar_3.png",
	Cfg.SYM_SEVEN: "res://assets/textures/slot_machine/seven.png",
	Cfg.SYM_WILD_2X: "res://assets/textures/slot_machine/wild_2x.png",
	Cfg.SYM_DIAMOND: "res://assets/textures/slot_machine/diamond.png",
}

static var _icon_cache: Dictionary = {}


static func get_symbol_icon(symbol_id: String) -> Texture2D:
	if _icon_cache.has(symbol_id):
		return _icon_cache[symbol_id] as Texture2D
	var path: String = str(ICON_PATHS.get(symbol_id, ""))
	var tex: Texture2D = null
	if not path.is_empty() and ResourceLoader.exists(path):
		tex = ResourceLoader.load(path) as Texture2D
	_icon_cache[symbol_id] = tex
	return tex


static func paired_canvas(normal: Control, upgraded: Control) -> Control:
	var atlas: Control = Control.new()
	atlas.size = Vector2(normal.size.x * 2.0, normal.size.y)
	upgraded.position.x = normal.size.x
	for panel: Control in [normal, upgraded]:
		panel.clip_contents = true
		atlas.add_child(panel)
	return atlas


static func select_multiplier(material: StandardMaterial3D, multiplier: int) -> void:
	material.uv1_scale = Vector3(0.5, 1.0, 1.0)
	material.uv1_offset = Vector3(0.5 if multiplier == 3 else 0.0, 0.0, 0.0)


static func create_reel_canvas(wild: int) -> Control:
	var canvas: _ReelStripCanvas = _ReelStripCanvas.new()
	canvas.strip = REEL_SYMBOLS
	canvas.wild = wild
	canvas.size = Vector2(REEL_CELL_SIZE.x, REEL_CELL_SIZE.y * REEL_SYMBOLS.size())
	return canvas


static func map_drum_to_atlas(drum: MeshInstance3D, reel_index: int) -> void:
	# SlotCabinetBuilder 输出非索引三角形。用面中心确定停点，避免格线上的共边顶点取错相邻符号。
	var source: Mesh = drum.mesh
	var strip: Array = source.surface_get_arrays(0)
	var uv: PackedVector2Array = strip[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var stops: int = Cfg.REEL_STOP_COUNT
	for first: int in range(0, uv.size(), 3):
		var center_v: float = (uv[first].y + uv[first + 1].y + uv[first + 2].y) / 3.0
		var stop: int = floori(center_v * stops)
		var row: int = REEL_SYMBOLS.find(Cfg.get_symbol_at(reel_index, stop))
		for i: int in range(first, first + 3):
			uv[i].y = (row + uv[i].y * stops - stop) / REEL_SYMBOLS.size()
	strip[Mesh.ARRAY_TEX_UV] = uv
	var mapped: ArrayMesh = ArrayMesh.new()
	mapped.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, strip)
	mapped.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(1))
	drum.mesh = mapped


static func create_reel_fallback_texture() -> ImageTexture:
	var strip: Array[String] = REEL_SYMBOLS
	var w: int = 32
	var cell_h: int = 24
	var h: int = strip.size() * cell_h
	var img: Image = Image.create(w * 2, h, false, Image.FORMAT_RGBA8)
	img.fill(Color("#11142b"))
	for idx: int in range(strip.size()):
		var col: Color = _symbol_accent_color(strip[idx])
		var y0: int = idx * cell_h
		for y: int in range(y0 + 4, y0 + cell_h - 4):
			for x: int in range(5, w - 5):
				img.set_pixel(x, y, col)
				img.set_pixel(x + w, y, col)
		for x: int in range(w):
			img.set_pixel(x, y0, Color("#343966"))
			img.set_pixel(x + w, y0, Color("#343966"))
	return ImageTexture.create_from_image(img)


static func create_marquee_canvas(wild: int = 2) -> Control:
	var canvas: _SlotMarqueeCanvas = _SlotMarqueeCanvas.new()
	canvas.wild = wild
	canvas.size = Vector2(MARQUEE_TEX_SIZE)
	return canvas


static func create_marquee_fallback_texture() -> ImageTexture:
	var img: Image = Image.create(64, 16, false, Image.FORMAT_RGBA8)
	for y: int in range(16):
		var ty: float = float(y) / 15.0
		var col: Color = Color("#4a0e2e").lerp(Color("#1e0a24"), ty)
		for x: int in range(64):
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func create_belly_glass_canvas(wild: int = 2) -> Control:
	var canvas: _BellyGlassCanvas = _BellyGlassCanvas.new()
	canvas.wild = wild
	canvas.size = Vector2(BELLY_TEX_SIZE)
	return canvas


static func create_belly_glass_fallback_texture() -> ImageTexture:
	var img: Image = Image.create(64, 16, false, Image.FORMAT_RGBA8)
	for y: int in range(16):
		var ty: float = float(y) / 15.0
		var col: Color = Color("#2f0a2c").lerp(Color("#12071a"), ty)
		for x: int in range(64):
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func create_paytable_canvas(wild: int = 2) -> Control:
	var canvas: _PaytableCanvas = _PaytableCanvas.new()
	canvas.wild = wild
	canvas.size = Vector2(PAYTABLE_TEX_SIZE)
	return canvas


static func create_paytable_fallback_texture() -> ImageTexture:
	var img: Image = Image.create(32, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color("#1d1022"))
	return ImageTexture.create_from_image(img)


static func _symbol_accent_color(sym: String) -> Color:
	match sym:
		Cfg.SYM_CHERRY:
			return Color("#e62447")
		Cfg.SYM_LEMON:
			return Color("#ffd438")
		Cfg.SYM_BAR_1:
			return Color("#222638")
		Cfg.SYM_BELL:
			return Color("#f2b438")
		Cfg.SYM_BAR_3:
			return Color("#b81d38")
		Cfg.SYM_SEVEN:
			return Color("#ff1f3d")
		Cfg.SYM_WILD_2X:
			return Color("#ff2e88")
		Cfg.SYM_DIAMOND:
			return Color("#36e2ff")
		_:
			return Color("#888899")


static func _make_font(weight: int = 900) -> SystemFont:
	var f: SystemFont = SystemFont.new()
	f.font_names = PackedStringArray([
		"Impact", "Arial Black", "Microsoft YaHei", "Noto Sans CJK SC", "Segoe UI", "Arial"
	])
	f.font_weight = weight
	return f


static func _make_cjk_font(weight: int = 800) -> SystemFont:
	var f: SystemFont = SystemFont.new()
	f.font_names = PackedStringArray([
		"Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Segoe UI", "Arial"
	])
	f.font_weight = weight
	return f


static func _draw_centered_outlined_text(
	canvas: CanvasItem,
	font: Font,
	center: Vector2,
	text: String,
	font_size: int,
	fill_color: Color,
	outline_color: Color,
	outline_px: int = 4
) -> void:
	var sz: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline: Vector2 = Vector2(center.x - sz.x * 0.5, center.y + font.get_ascent(font_size) * 0.36)
	canvas.draw_string_outline(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline_px, outline_color)
	canvas.draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, fill_color)


class _ReelStripCanvas extends Control:
	var wild: int = 2
	var strip: Array[String] = []
	var _bold_font: SystemFont

	func _init() -> void:
		_bold_font = SlotReelPrint._make_font(900)

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var count: int = maxi(1, strip.size())
		var cell_h: float = h / float(count)

		# 深蓝背光胶片，靠近滚筒两边逐渐收暗。
		draw_rect(Rect2(0.0, 0.0, w, h), Color("#11142b"), true)
		var horiz_bands: int = 64
		var strip_bw: float = w / float(horiz_bands)
		for bx: int in range(horiz_bands):
			var u: float = (float(bx) + 0.5) / float(horiz_bands)
			var edge_d: float = absf(u - 0.5) * 2.0
			var center_sheen: float = pow(1.0 - edge_d * edge_d, 0.65)
			var band_col: Color = Color("#090a1e").lerp(Color("#262d55"), center_sheen)
			draw_rect(Rect2(float(bx) * strip_bw, 0.0, strip_bw + 1.0, h), band_col, true)

		# 胶片上细微的横向压纹。
		var wy: float = 3.0
		while wy < h:
			draw_line(Vector2(18.0, wy), Vector2(w - 18.0, wy), Color(0.50, 0.56, 0.85, 0.04), 1.0)
			wy += 6.0

		# 3) 贯通全带的深枪灰机械侧边压条与步进对齐细线（去除金色花边）
		var trim_steel: Color = Color(0.22, 0.25, 0.31, 0.58)
		var trim_dark: Color = Color(0.11, 0.13, 0.17, 0.72)
		draw_rect(Rect2(0.0, 0.0, 10.0, h), trim_dark, true)
		draw_rect(Rect2(w - 10.0, 0.0, 10.0, h), trim_dark, true)
		draw_line(Vector2(13.0, 0.0), Vector2(13.0, h), trim_steel, 2.2)
		draw_line(Vector2(w - 13.0, 0.0), Vector2(w - 13.0, h), trim_steel, 2.2)

		for idx: int in range(count):
			var y0: float = float(idx) * cell_h
			var rect: Rect2 = Rect2(0.0, y0, w, cell_h)
			var center: Vector2 = rect.get_center()
			var sym: String = strip[idx]
			var accent: Color = SlotReelPrint._symbol_accent_color(sym)

			# 4) 克制的机械停格分界线 + 两侧对准小刻度
			draw_line(Vector2(24.0, y0 + 1.0), Vector2(w - 24.0, y0 + 1.0), Color(0.50, 0.45, 0.83, 0.29), 1.8)
			draw_line(Vector2(13.0, y0 + 1.5), Vector2(26.0, y0 + 1.5), Color(0.22, 0.24, 0.29, 0.65), 2.2)
			draw_line(Vector2(w - 26.0, y0 + 1.5), Vector2(w - 13.0, y0 + 1.5), Color(0.22, 0.24, 0.29, 0.65), 2.2)

						# 每枚符号的背光烘焙在滚筒图集里，随滚筒一起转动。
			var aura: Color = _symbol_backlight_color(sym, accent)
			var strength: float = 0.035 if Cfg.is_high_value_symbol(sym) else 0.018
			for ring: int in range(10):
				var rad: float = cell_h * (0.49 - 0.029 * float(ring))
				draw_circle(center, rad, Color(aura, strength))

			var icon_tex: Texture2D = SlotReelPrint.get_symbol_icon(sym)
			if icon_tex != null:
				var fill_ratio: float = 0.85
				if sym == Cfg.SYM_BAR_1 or sym == Cfg.SYM_SEVEN:
					fill_ratio = 0.90
				elif sym == Cfg.SYM_WILD_2X or sym == Cfg.SYM_BAR_3:
					fill_ratio = 0.86
				elif sym == Cfg.SYM_DIAMOND or sym == Cfg.SYM_BELL:
					fill_ratio = 0.85
				var icon_side: float = minf(w * 0.74, cell_h * fill_ratio)
				var dst: Rect2 = Rect2(
					(w - icon_side) * 0.5,
					y0 + (cell_h - icon_side) * 0.5,
					icon_side,
					icon_side
				)
				# 丝印投影。
				draw_texture_rect(icon_tex, Rect2(dst.position + Vector2(2, 6), dst.size), false, Color(0.14, 0.11, 0.08, 0.28))
				draw_texture_rect(icon_tex, dst, false)
				if sym == Cfg.SYM_WILD_2X and wild == 3:
					draw_rect(Rect2(dst.position + dst.size * Vector2(0.244, 0.241), dst.size * Vector2(0.512, 0.302)), Color("#931637"))
					SlotReelPrint._draw_centered_outlined_text(self, _bold_font,
						dst.position + dst.size * Vector2(0.5, 0.39), "3X",
						roundi(icon_side * 0.36), Color("#ffe187"), Color("#511025"), 3)
			else:
				_draw_symbol_fallback(sym, rect)

			# 边缘机械步进穿孔与居中对位线（随滚筒转动增强机械感）
			for s: int in [-1, 1]:
				var edge_x: float = center.x + s * (w * 0.5 - 30)
				for k: int in range(6):
					var y: float = y0 + (k + 0.5) * cell_h / 6.0
					draw_rect(Rect2(edge_x - 5, y - 8, 10, 16), Color("#465176"))
					draw_rect(Rect2(edge_x - 4, y - 7, 8, 13), Color("#080a1d"))
				var tick_x: float = center.x + s * (w * 0.5 - 46)
				draw_line(Vector2(tick_x, center.y), Vector2(tick_x - s * 18.0, center.y), Color(0.22, 0.25, 0.30, 0.50), 3.0)
			var sheen: PackedVector2Array = PackedVector2Array([
				Vector2(16, y0 + cell_h * 0.16), Vector2(w - 16, y0 + cell_h * 0.05),
				Vector2(w - 16, y0 + cell_h * 0.17), Vector2(16, y0 + cell_h * 0.32)])
			draw_colored_polygon(sheen, Color(0.75, 0.85, 1.0, 0.045))


	func _symbol_backlight_color(sym: String, fallback: Color) -> Color:
		match sym:
			Cfg.SYM_BAR_1:
				return Color("#5b8dff")
			Cfg.SYM_BAR_3:
				return Color("#ff4769")
			Cfg.SYM_SEVEN:
				return Color("#ff3b5c")
			Cfg.SYM_WILD_2X:
				return Color("#ff3ea5")
			Cfg.SYM_DIAMOND:
				return Color("#3ee8ff")
			Cfg.SYM_BELL:
				return Color("#ffc642")
			Cfg.SYM_LEMON:
				return Color("#ffe14d")
			Cfg.SYM_CHERRY:
				return Color("#ff3864")
			_:
				return fallback

	func _draw_symbol_fallback(sym: String, rect: Rect2) -> void:
		var c: Vector2 = rect.get_center()
		var col: Color = SlotReelPrint._symbol_accent_color(sym)
		draw_circle(c, minf(rect.size.x, rect.size.y) * 0.32, col)
		SlotReelPrint._draw_centered_outlined_text(
			self, _bold_font, c, ("%dX" % wild) if sym == Cfg.SYM_WILD_2X else Cfg.get_symbol_label(sym), 36, Color("#fffaf0"), Color("#160c14"), 5
		)


class _SlotMarqueeCanvas extends Control:
	var wild: int = 2
	var _bold_font: SystemFont
	var _sub_font: SystemFont

	func _init() -> void:
		_bold_font = SlotReelPrint._make_font(900)
		_sub_font = SystemFont.new()
		_sub_font.font_names = PackedStringArray(["Consolas", "Bahnschrift", "Segoe UI", "Arial"])
		_sub_font.font_weight = 800

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var c: Vector2 = Vector2(w * 0.5, h * 0.5)
		# 酒红色玻璃底与两端灯管的色溢。所有发光层只在烘焙时绘制。
		for band: int in range(128):
			var u: float = float(band) / 127.0
			var tint: Color = Color("#a11663").lerp(Color("#bf5728"), u)
			var col: Color = Color("#210c29").lerp(tint, 0.50 * pow(absf(u * 2.0 - 1.0), 3.0))
			draw_rect(Rect2(band * w / 128.0, 0, w / 128.0 + 1, h), col)
		for i: int in range(24):
			var angle: float = TAU * i / 24.0
			var ray_a: Vector2 = Vector2.from_angle(angle) * w
			var ray_b: Vector2 = Vector2.from_angle(angle + 0.12) * w
			draw_colored_polygon(PackedVector2Array([c, c + ray_a, c + ray_b]), Color(0.94, 0.28, 0.53, 0.065))
		draw_rect(Rect2(14, 14, w - 28, h - 28), Color("#d88959"), false, 5)
		draw_rect(Rect2(28, 28, w - 56, h - 56), Color("#853949"), false, 3)
		for side: int in [-1, 1]:
			var star: Vector2 = c + Vector2(824 * side, 0)
			var light: Color = Color("#ff4f9e") if side < 0 else Color("#ffb835")
			for j: int in range(-1, 2):
				var point: Vector2 = star + Vector2(-side * 72, j * 34)
				draw_line(point, point - Vector2(side * (116 - absi(j) * 34), 0), light, 9, true)
			draw_arc(star, 86, 0, TAU, 48, Color(light, 0.28), 21, true)
			draw_arc(star, 86, 0, TAU, 48, light, 6, true)
			_draw_star(star, 64, 31, Color("#fff3ac"), light)
		# 独立的霓虹数字招牌与两侧背光字。
		for side: int in [-1, 1]:
			var word: String = "NEON" if side < 0 else "SLOTS"
			var pos: Vector2 = c + Vector2(405 * side, -30)
			SlotReelPrint._draw_centered_outlined_text(self, _bold_font, pos + Vector2(4, 9), word, 163, Color("#510e37"), Color("#13081c"), 16)
			SlotReelPrint._draw_centered_outlined_text(self, _bold_font, pos, word, 163, Color("#fff1bf"), Color("#da375a"), 7)
		var digits: Vector2 = c - Vector2(0, 33)
		SlotReelPrint._draw_centered_outlined_text(self, _bold_font, digits, "777", 233, Color("#ff1e65"), Color("#7c1039"), 30)
		SlotReelPrint._draw_centered_outlined_text(self, _bold_font, digits, "777", 233, Color("#ff2866"), Color("#ff5482"), 16)
		SlotReelPrint._draw_centered_outlined_text(self, _bold_font, digits, "777", 233, Color("#ff1552"), Color("#fff1c6"), 7)
		SlotReelPrint._draw_centered_outlined_text(self, _sub_font, c + Vector2(0, 103),
			"5 LINES    ✦    %dX WILD    ✦    TITO PAYOUT" % wild, 47, Color("#ffd783"), Color("#280622"), 3)

	func _draw_star(center: Vector2, r_out: float, r_in: float, fill: Color, rim: Color) -> void:
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(10):
			var a: float = -PI * 0.5 + TAU * float(i) / 10.0
			var r: float = r_out if i % 2 == 0 else r_in
			pts.append(center + Vector2(cos(a), sin(a)) * r)
		draw_colored_polygon(pts, fill)
		pts.append(pts[0])
		draw_polyline(pts, rim, 4.5, true)


class _BellyGlassCanvas extends Control:
	var wild: int = 2
	var _bold_font: SystemFont
	var _sub_font: SystemFont

	func _init() -> void:
		_bold_font = SystemFont.new()
		_bold_font.font_names = PackedStringArray(["Consolas", "Bahnschrift", "Arial Black", "Arial"])
		_bold_font.font_weight = 900
		_sub_font = SystemFont.new()
		_sub_font.font_names = PackedStringArray(["Consolas", "Bahnschrift", "Segoe UI", "Arial"])
		_sub_font.font_weight = 800

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var c: Vector2 = Vector2(w * 0.5, h * 0.5)
		var sx: float = w / 2048.0
		var sy: float = h / 368.0

		# 赔率与五线示意图印在深紫背光玻璃上。
		draw_rect(Rect2(0.0, 0.0, w, h), Color("#190e2a"), true)
		var gx: float = 64.0 * sx
		while gx < w:
			draw_line(Vector2(gx, 18.0 * sy), Vector2(gx, h - 18.0 * sy), Color(0.78, 0.33, 0.79, 0.06), 1.5)
			gx += 64.0 * sx
		var gy: float = 46.0 * sy
		while gy < h:
			draw_line(Vector2(18.0 * sx, gy), Vector2(w - 18.0 * sx, gy), Color(0.78, 0.33, 0.79, 0.06), 1.5)
			gy += 46.0 * sy

		draw_rect(Rect2(18.0 * sx, 18.0 * sy, w - 36.0 * sx, h - 36.0 * sy), Color("#86526b"), false, 4.0)
		draw_rect(Rect2(24.0 * sx, 24.0 * sy, 12.0 * sx, h - 48.0 * sy), Color("#ff3fa4"), true)
		draw_rect(Rect2(w - 36.0 * sx, 24.0 * sy, 12.0 * sx, h - 48.0 * sy), Color("#ffd23f"), true)

		# 左侧钻石标识框
		draw_rect(Rect2(62.0 * sx, c.y - 106.0 * sy, 204.0 * sy, 212.0 * sy), Color("#11152c"), true)
		draw_rect(Rect2(62.0 * sx, c.y - 106.0 * sy, 204.0 * sy, 212.0 * sy), Color("#54436d"), false, 3.0)
		var dia_tex: Texture2D = SlotReelPrint.get_symbol_icon(Cfg.SYM_DIAMOND)
		if dia_tex != null:
			draw_texture_rect(dia_tex, Rect2(74.0 * sx, c.y - 90.0 * sy, 180.0 * sy, 180.0 * sy), false)

		# 头奖与赔率
		var info_cx: float = 855.0 * sx
		SlotReelPrint._draw_centered_outlined_text(
			self, _bold_font, Vector2(info_cx, 114.0 * sy), "3× DIAMOND   ★   260× JACKPOT", roundi(70.0 * sy), Color("#ffdf9a"), Color("#8c1749"), 6
		)
		draw_line(Vector2(300.0 * sx, 188.0 * sy), Vector2(1400.0 * sx, 188.0 * sy), Color("#925272"), 3.0)
		SlotReelPrint._draw_centered_outlined_text(
			self, _sub_font, Vector2(info_cx, 266.0 * sy), "%dX WILD:115×  |  777:42×  |  3-BAR:16×  |  BELL:7×" % wild, roundi(42.0 * sy), Color("#ffd23f"), Color("#0c120e"), 5
		)

		# 竖向分隔线右侧 5 线电路图
		draw_line(Vector2(1445.0 * sx, 42.0 * sy), Vector2(1445.0 * sx, h - 42.0 * sy), Color("#925272"), 3.5)

		var diag_cx: float = 1735.0 * sx
		SlotReelPrint._draw_centered_outlined_text(
			self, _bold_font, Vector2(diag_cx, 82.0 * sy), "5 PAYLINES", roundi(48.0 * sy), Color("#ffbcdb"), Color("#08140d"), 5
		)
		var gx0: float = diag_cx - 165.0 * sx
		var gx1: float = diag_cx + 165.0 * sx
		var ys: Array[float] = [154.0 * sy, 218.0 * sy, 282.0 * sy]
		draw_line(Vector2(gx0, ys[0]), Vector2(gx1, ys[0]), Cfg.PAYLINE_COLORS[1], 7.5, true)
		draw_line(Vector2(gx0, ys[2]), Vector2(gx1, ys[2]), Cfg.PAYLINE_COLORS[2], 7.5, true)
		draw_line(Vector2(gx0, ys[0]), Vector2(gx1, ys[2]), Cfg.PAYLINE_COLORS[3], 6.5, true)
		draw_line(Vector2(gx0, ys[2]), Vector2(gx1, ys[0]), Cfg.PAYLINE_COLORS[4], 6.5, true)
		draw_line(Vector2(gx0, ys[1]), Vector2(gx1, ys[1]), Cfg.PAYLINE_COLORS[0], 8.5, true)
		for ry_v: float in ys:
			for rx_v: float in [gx0 + 24.0 * sx, diag_cx, gx1 - 24.0 * sx]:
				draw_circle(Vector2(rx_v, ry_v), 10.5 * sy, Color("#1a0a1e"))
				draw_circle(Vector2(rx_v, ry_v), 7.0 * sy, Color("#f0d88c"))


class _PaytableCanvas extends Control:
	var wild: int = 2
	var _bold_font: SystemFont
	var _cjk_font: SystemFont

	func _init() -> void:
		_bold_font = SlotReelPrint._make_font(900)
		_cjk_font = SlotReelPrint._make_cjk_font(850)

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var s: float = w / 1024.0
		draw_rect(Rect2(0.0, 0.0, w, h), Color("#150a1b"), true)
		draw_rect(Rect2(18.0 * s, 18.0 * s, w - 36.0 * s, h - 36.0 * s), Color("#d89950"), false, 6.5 * s)
		draw_rect(Rect2(32.0 * s, 32.0 * s, w - 64.0 * s, h - 64.0 * s), Color("#e62a5c"), false, 3.5 * s)

		SlotReelPrint._draw_centered_outlined_text(
			self, _cjk_font, Vector2(w * 0.5, 98.0 * s), "NEON 777 · 五线赔率表", roundi(58.0 * s), Color("#f2d98c"), Color("#300618"), 7
		)
		SlotReelPrint._draw_centered_outlined_text(
			self, _cjk_font, Vector2(w * 0.5, 162.0 * s), "注额 $5 ($1/线)  |  $10 ($2/线)  |  $25 ($5/线)", roundi(32.0 * s), Color("#f0a8be"), Color("#120614"), 4
		)
		draw_line(Vector2(56.0 * s, 200.0 * s), Vector2(w - 56.0 * s, 200.0 * s), Color("#d89950"), 3.5 * s)

		var rows: Array[Array] = [
			["♦ 钻石头奖 ×3", "260×", "$260 / $520 / $1300", Color("#5ee3f2")],
			["★ %dX WILD ×3" % wild, "115×", "$115 / $230 / $575", Color("#f5588c")],
			["777 红七 ×3", "42×", "$42 / $84 / $210", Color("#f54759")],
			["三 BAR ×3", "16×", "$16 / $32 / $80", Color("#f2c860")],
			["金钟 ×3", "7×", "$7 / $14 / $35", Color("#f0d378")],
			["单 BAR ×3", "5×", "$5 / $10 / $25", Color("#c2cee8")],
			["柠檬 ×3", "4×", "$4 / $8 / $20", Color("#f2df6d")],
			["樱桃 ×3", "3×", "$3 / $6 / $15", Color("#f5708a")],
			["任意 BAR 混搭", "2×", "$2 / $4 / $10", Color("#b4bcd4")],
		]

		var y: float = 264.0 * s
		for r: Array in rows:
			draw_rect(Rect2(56.0 * s, y - 34.0 * s, w - 112.0 * s, 64.0 * s), Color(1.0, 1.0, 1.0, 0.055), true)
			draw_string(_cjk_font, Vector2(78.0 * s, y + 13.0 * s), str(r[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(36.0 * s), r[3] as Color)
			draw_string(_bold_font, Vector2(430.0 * s, y + 13.0 * s), str(r[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(38.0 * s), Color("#f2d98c"))
			draw_string(_cjk_font, Vector2(565.0 * s, y + 13.0 * s), str(r[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(32.0 * s), Color("#ede4f5"))
			y += 76.0 * s

		draw_line(Vector2(56.0 * s, y + 14.0 * s), Vector2(w - 56.0 * s, y + 14.0 * s), Color("#d89950"), 3.5 * s)
		y += 66.0 * s
		SlotReelPrint._draw_centered_outlined_text(
			self, _cjk_font, Vector2(w * 0.5, y), "规则说明 · 5 条中奖线（上/中/下横 + 双斜线）", roundi(34.0 * s), Color("#f0d378"), Color("#120614"), 5
		)
		y += 56.0 * s
		var notes: Array[String] = [
			"• %dX WILD 替代常规符号，单百搭 ×%d，双百搭 ×%d" % [wild, wild, wild * wild],
			"• 前两轴出现 777/WILD/钻石差一格中奖时，第 3 轴触发减速悬念聚焦",
			"• 每次中奖自动打印 TITO 凭条送往 [3] 右侧兑奖台（吃 VIP 与翻倍）",
			"• 未中奖旋转自动累计保底积分至右侧黄铜碗（$5=+1 / $10=+2 / $25=+4）",
		]
		for note: String in notes:
			draw_string(_cjk_font, Vector2(68.0 * s, y), note, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(27.0 * s), Color("#e2d7f0"))
			y += 50.0 * s
