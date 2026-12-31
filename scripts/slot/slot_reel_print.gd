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
	img.fill(Color("#0d0a20"))
	for idx: int in range(strip.size()):
		var col: Color = _symbol_accent_color(strip[idx])
		var y0: int = idx * cell_h
		for y: int in range(y0 + 4, y0 + cell_h - 4):
			for x: int in range(5, w - 5):
				img.set_pixel(x, y, col)
				img.set_pixel(x + w, y, col)
		for x: int in range(w):
			img.set_pixel(x, y0, Color("#241b48"))
			img.set_pixel(x + w, y0, Color("#241b48"))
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

		# 1) 连续整条深蓝复古赌场滚轮带基底（饱满皇室午夜蓝，横向柔和圆柱边缘收暗，纵向完全连贯）
		draw_rect(Rect2(0.0, 0.0, w, h), Color("#0b1129"), true)
		var horiz_bands: int = 24
		var strip_bw: float = w / float(horiz_bands)
		for bx: int in range(horiz_bands):
			var u: float = (float(bx) + 0.5) / float(horiz_bands)
			var edge_d: float = absf(u - 0.5) * 2.0 # 0 at center, 1 at left/right edge
			var center_sheen: float = pow(1.0 - edge_d * edge_d, 0.72)
			var band_col: Color = Color("#060a19").lerp(Color("#121d42"), center_sheen)
			draw_rect(Rect2(float(bx) * strip_bw, 0.0, strip_bw + 1.0, h), band_col, true)

		# 2) 极细腻的滚轮印刷缎面横纹（增强物理印刷滚轮带材质感，不割裂连续性）
		var wy: float = 3.0
		while wy < h:
			draw_line(Vector2(18.0, wy), Vector2(w - 18.0, wy), Color(0.75, 0.82, 1.0, 0.024), 1.0)
			wy += 6.0

		# 3) 贯通全带 16 格的连续拉丝暗金侧边饰线与内收暗槽（强化三列整条物理滚轮带连贯性）
		var trim_gold: Color = Color(0.76, 0.60, 0.30, 0.42)
		var trim_dark: Color = Color(0.02, 0.03, 0.08, 0.65)
		draw_rect(Rect2(0.0, 0.0, 10.0, h), trim_dark, true)
		draw_rect(Rect2(w - 10.0, 0.0, 10.0, h), trim_dark, true)
		draw_line(Vector2(13.0, 0.0), Vector2(13.0, h), trim_gold, 2.5)
		draw_line(Vector2(w - 13.0, 0.0), Vector2(w - 13.0, h), trim_gold, 2.5)
		draw_line(Vector2(18.0, 0.0), Vector2(18.0, h), Color(0.03, 0.04, 0.10, 0.55), 1.5)
		draw_line(Vector2(w - 18.0, 0.0), Vector2(w - 18.0, h), Color(0.03, 0.04, 0.10, 0.55), 1.5)

		for idx: int in range(count):
			var y0: float = float(idx) * cell_h
			var rect: Rect2 = Rect2(0.0, y0, w, cell_h)
			var center: Vector2 = rect.get_center()
			var sym: String = strip[idx]
			var accent: Color = SlotReelPrint._symbol_accent_color(sym)
			var glow_tint: Color = _symbol_backlight_color(sym, accent)

			# 4) 克制的印刷分格微暗纹 + 左右侧边定位小刻度（不做独立方卡金框，保持连续带面）
			draw_line(Vector2(24.0, y0 + 1.0), Vector2(w - 24.0, y0 + 1.0), Color(0.04, 0.05, 0.12, 0.52), 2.0)
			draw_line(Vector2(38.0, y0 + 3.0), Vector2(w - 38.0, y0 + 3.0), Color(0.68, 0.56, 0.34, 0.18), 1.2)
			draw_line(Vector2(13.0, y0 + 1.5), Vector2(26.0, y0 + 1.5), Color(0.84, 0.68, 0.36, 0.48), 2.0)
			draw_line(Vector2(w - 26.0, y0 + 1.5), Vector2(w - 13.0, y0 + 1.5), Color(0.84, 0.68, 0.36, 0.48), 2.0)

			# 5) 符号背后极柔和克制的中心衬托光晕（让彩绘符号自然跃出深蓝滚轮带，无硬框）
			var max_r: float = cell_h * 0.46
			var is_high: bool = Cfg.is_high_value_symbol(sym)
			var peak_a: float = 0.19 if is_high else 0.12
			for ring: int in range(6):
				var rf: float = 1.0 - float(ring) / 6.0
				var rad: float = max_r * (0.30 + rf * 0.70)
				var ra: float = peak_a * (0.24 + (1.0 - rf) * 0.76) * 0.42
				draw_circle(center, rad, Color(glow_tint.r, glow_tint.g, glow_tint.b, ra))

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
				# 烘焙进原图集的压印投影和金边，与图标共用透明轮廓。
				draw_texture_rect(icon_tex, Rect2(dst.position + Vector2(2, 8), dst.size), false, Color(0.01, 0.01, 0.03, 0.88))
				draw_texture_rect(icon_tex, dst.grow(3.0), false, Color(1.4, 1.16, 0.64, 0.86))
				draw_texture_rect(icon_tex, Rect2(dst.position - Vector2(1, 3), dst.size), false, Color(1.8, 1.65, 1.35, 0.67))
				draw_texture_rect(icon_tex, dst, false)
				if sym == Cfg.SYM_WILD_2X and wild == 3:
					# 保留原盾徽与下方 WILD 飘带，只重印倍率。
					draw_rect(Rect2(dst.position + dst.size * Vector2(0.244, 0.241), dst.size * Vector2(0.512, 0.302)), Color("#931637"))
					SlotReelPrint._draw_centered_outlined_text(self, _bold_font,
						dst.position + dst.size * Vector2(0.5, 0.39), "3X",
						roundi(icon_side * 0.36), Color("#ffe187"), Color("#511025"), 3)
			else:
				_draw_symbol_fallback(sym, rect)

			# 珠光丝印与边缘步进孔随实体滚筒移动，不增设覆盖中奖高亮的透明层。
			for s: int in [-1, 1]:
				var edge_x: float = center.x + s * (w * 0.5 - 33)
				for k: int in range(6):
					var y: float = y0 + (k + 0.5) * cell_h / 6.0
					draw_rect(Rect2(edge_x - 6, y - 9, 12, 19), Color("#544633"))
					draw_rect(Rect2(edge_x - 5, y - 8, 10, 15), Color("#030511"))
				for k: int in range(-1, 2):
					var stem: Vector2 = center + Vector2(s * (w * 0.5 - 50), 13 * k)
					draw_line(stem, stem - Vector2(s * (34 - 11 * absi(k)), 0), Color(accent, 0.48), 3.5)
			var sheen: PackedVector2Array = PackedVector2Array([
				Vector2(16, y0 + cell_h * 0.16), Vector2(w - 16, y0 + cell_h * 0.05),
				Vector2(w - 16, y0 + cell_h * 0.17), Vector2(16, y0 + cell_h * 0.32)])
			draw_colored_polygon(sheen, Color(0.84, 0.90, 1.0, 0.045))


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
		_sub_font.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Arial Black", "Arial"])
		_sub_font.font_weight = 800

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var c: Vector2 = Vector2(w * 0.5, h * 0.5)
		var sx_unit: float = w / 2048.0
		var sy_unit: float = h / 348.0

		# 暗酒红底纹，留出两侧星徽和主标题的空间。
		draw_rect(Rect2(0.0, 0.0, w, h), Color("#24081d"), true)
		var rays: int = 16
		var radius: float = w * 0.65
		for i: int in range(rays):
			var a0: float = TAU * float(i) / float(rays)
			var a1: float = TAU * (float(i) + 0.5) / float(rays)
			var ray_col: Color = Color(0.95, 0.22, 0.42, 0.14)
			draw_colored_polygon(PackedVector2Array([
				c,
				c + Vector2(cos(a0), sin(a0)) * radius,
				c + Vector2(cos(a1), sin(a1)) * radius,
			]), ray_col)

		# 单层金边
		draw_rect(Rect2(16.0 * sx_unit, 16.0 * sy_unit, w - 32.0 * sx_unit, h - 32.0 * sy_unit), Color("#efc446"), false, 6.5)

		# 左右霓虹五角星徽
		for sx: float in [148.0 * sx_unit, w - 148.0 * sx_unit]:
			_draw_star(Vector2(sx, c.y), 52.0 * sy_unit, 24.0 * sy_unit, Color("#efc446"), Color("#eb2a5b"))

		# 立体主标题（亮度压在 Glow 阈值下防止起晕）+ 粗体大号英文副标
		SlotReelPrint._draw_centered_outlined_text(
			self, _bold_font, Vector2(c.x + 6.0 * sx_unit, c.y - 22.0 * sy_unit), "NEON 777 SLOTS", roundi(132.0 * sy_unit), Color("#320415"), Color("#180209"), 16
		)
		SlotReelPrint._draw_centered_outlined_text(
			self, _bold_font, Vector2(c.x, c.y - 30.0 * sy_unit), "NEON 777 SLOTS", roundi(132.0 * sy_unit), Color("#f2e4a8"), Color("#d62452"), 11
		)
		draw_line(Vector2(250.0 * sx_unit, c.y + 72.0 * sy_unit), Vector2(460.0 * sx_unit, c.y + 72.0 * sy_unit), Color("#efc446"), 4.5)
		draw_line(Vector2(w - 460.0 * sx_unit, c.y + 72.0 * sy_unit), Vector2(w - 250.0 * sx_unit, c.y + 72.0 * sy_unit), Color("#efc446"), 4.5)
		SlotReelPrint._draw_centered_outlined_text(
			self, _sub_font, Vector2(c.x, c.y + 75.0 * sy_unit), "3×3 5-LINE  •  %dX WILD  •  TITO PAYOUT" % wild, roundi(48.0 * sy_unit), Color("#f0d88c"), Color("#240513"), 6
		)

	func _draw_star(center: Vector2, r_out: float, r_in: float, fill: Color, rim: Color) -> void:
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(10):
			var a: float = -PI * 0.5 + TAU * float(i) / 10.0
			var r: float = r_out if i % 2 == 0 else r_in
			pts.append(center + Vector2(cos(a), sin(a)) * r)
		draw_colored_polygon(pts, fill)
		draw_polyline(pts, rim, 4.5, true)


class _BellyGlassCanvas extends Control:
	var wild: int = 2
	var _bold_font: SystemFont
	var _sub_font: SystemFont

	func _init() -> void:
		_bold_font = SlotReelPrint._make_font(900)
		_sub_font = SystemFont.new()
		_sub_font.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Arial Black", "Arial"])
		_sub_font.font_weight = 800

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var c: Vector2 = Vector2(w * 0.5, h * 0.5)
		var sx: float = w / 2048.0
		var sy: float = h / 368.0

		# 复古黑紫霓虹太阳射线底纹
		draw_rect(Rect2(0.0, 0.0, w, h), Color("#15071b"), true)
		var rays: int = 28
		var radius: float = w * 0.62
		for i: int in range(rays):
			var a0: float = TAU * float(i) / float(rays)
			var a1: float = TAU * (float(i) + 0.5) / float(rays)
			var ray_col: Color = Color(0.95, 0.16, 0.40, 0.15) if i % 2 == 0 else Color(0.16, 0.76, 0.95, 0.11)
			draw_colored_polygon(PackedVector2Array([
				c,
				c + Vector2(cos(a0), sin(a0)) * radius,
				c + Vector2(cos(a1), sin(a1)) * radius,
			]), ray_col)

		draw_rect(Rect2(16.0 * sx, 16.0 * sy, w - 32.0 * sx, h - 32.0 * sy), Color("#efc446"), false, 6.0)
		draw_rect(Rect2(30.0 * sx, 30.0 * sy, w - 60.0 * sx, h - 60.0 * sy), Color("#e6356b"), false, 3.5)

		# 左侧装饰钻石图标
		var dia_tex: Texture2D = SlotReelPrint.get_symbol_icon(Cfg.SYM_DIAMOND)
		if dia_tex != null:
			draw_texture_rect(dia_tex, Rect2(68.0 * sx, c.y - 96.0 * sy, 192.0 * sy, 192.0 * sy), false)

		# 中左主头奖速览区（加大加粗英文倍率，清晰无晕边）
		var info_cx: float = 850.0 * sx
		SlotReelPrint._draw_centered_outlined_text(
			self, _bold_font, Vector2(info_cx + 4.0 * sx, 122.0 * sy), "3× DIAMOND  260× JACKPOT", roundi(82.0 * sy), Color("#08182a"), Color("#040d18"), 12
		)
		SlotReelPrint._draw_centered_outlined_text(
			self, _bold_font, Vector2(info_cx, 116.0 * sy), "3× DIAMOND  260× JACKPOT", roundi(82.0 * sy), Color("#6ee4f2"), Color("#0c3d66"), 8
		)
		draw_line(Vector2(300.0 * sx, 194.0 * sy), Vector2(1400.0 * sx, 194.0 * sy), Color("#d89950"), 3.5)
		SlotReelPrint._draw_centered_outlined_text(
			self, _sub_font, Vector2(info_cx, 266.0 * sy), "%dX WILD 115×   •   777 42×   •   3-BAR 16×   •   BELL 7×" % wild, roundi(48.0 * sy), Color("#f0d88c"), Color("#200412"), 6
		)

		# 竖向金线分隔右侧 5 线彩色示意图
		draw_line(Vector2(1455.0 * sx, 48.0 * sy), Vector2(1455.0 * sx, h - 48.0 * sy), Color("#d89950"), 4.0)

		var diag_cx: float = 1735.0 * sx
		SlotReelPrint._draw_centered_outlined_text(
			self, _bold_font, Vector2(diag_cx, 84.0 * sy), "5 PAYLINES", roundi(48.0 * sy), Color("#f06590"), Color("#1a0410"), 6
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
