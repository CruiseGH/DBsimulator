extends Control

## Three plates of the single-window ticket. All dimensions are print coordinates.
enum Plate { COVER, TAB, RESULT, DECK }
const TAB_SIZE: Vector2i = Vector2i(378, 678)
const WINDOW: Rect2 = Rect2(67, 77, 378, 678)
const STOCK: Color = Color("#f4f6f5")
const INK: Color = Color("#45474b")
const BLACK: Color = Color("#141218")
const BORDER_ORANGE: Color = Color("#ef7922")
const YELLOW: Color = Color("#fff01f")
const FIELDS: Array[Color] = [
	Color("#1485d4"), # pickle blue
	Color("#ed769c"), # onion pink
	Color("#49a841"), # tomato green
	Color("#7c3f99"), # garlic purple
	Color("#1cb4ca"), # header cyan
]
const NAMES: Array[String] = ["ZERO", "ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX", "SEVEN", "EIGHT", "NINE"]
const HEADER_ART_PATH: String = "res://assets/textures/karrots/header.png"
const MASCOT_ART_PATHS: Array[String] = [
	"res://assets/textures/karrots/pickle.png",
	"res://assets/textures/karrots/onion.png",
	"res://assets/textures/karrots/tomato.png",
	"res://assets/textures/karrots/garlic.png",
]
const MASCOT_SYMBOLS: Array[String] = ["pickle", "onion", "tomato", "garlic"]

static var _seal: ImageTexture
static var _header_tex: Texture2D
static var _header_checked: bool = false
static var _stickers: Array[Texture2D] = []
static var _heavy: SystemFont
static var _block: SystemFont
static var _serif: SystemFont
static var _mono: SystemFont

var _data: TicketData
var _theme: TicketThemeData
var _plate: Plate
var _s: float = 1.0
var _origin: Vector2 = Vector2.ZERO


func _init(plate: Plate, data: TicketData, print_theme: TicketThemeData) -> void:
	_plate = plate
	_data = data
	_theme = print_theme
	if _heavy == null:
		_heavy = _font(["Arial Black", "DejaVu Sans", "Arial"], 900)
		_block = _font(["Impact", "Arial Narrow", "DejaVu Sans"], 800)
		_serif = _font(["Rockwell", "Georgia", "DejaVu Serif"], 700)
		_mono = _font(["Consolas", "Courier New", "DejaVu Sans Mono"], 600)


static func _font(names: PackedStringArray, weight: int) -> SystemFont:
	var font: SystemFont = SystemFont.new()
	font.font_names = names
	font.font_weight = weight
	return font


func _draw() -> void:
	var base_w: float = float(TAB_SIZE.x) if _plate == Plate.TAB else 512.0
	_s = size.x / base_w if size.x > 0.0 else 1.0
	_origin = Vector2.ZERO
	_reset_transform()
	match _plate:
		Plate.COVER:
			_cover()
		Plate.TAB:
			_tab()
		Plate.RESULT:
			_result()
		Plate.DECK:
			_stock()
			_origin = WINDOW.position
			_reset_transform()
			_tab()
			_origin = Vector2.ZERO
			_reset_transform()


func _reset_transform() -> void:
	draw_set_transform(_origin * _s, 0.0, Vector2(_s, _s))


# Fit each line to a fixed type area, rasterizing glyphs natively at the current bake scale.
func _type(font: Font, text: String, box: Rect2, color: Color, stroke: int = 0) -> void:
	var px: int = maxi(20, roundi(box.size.y * 1.4 * _s))
	var span: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var target: Vector2 = box.size * _s
	var scale_xy: Vector2 = target / Vector2(maxf(span, 1.0), float(px) * 0.73)
	draw_set_transform((_origin + Vector2(box.position.x, box.end.y)) * _s, 0.0, scale_xy)
	if stroke > 0:
		draw_string_outline(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, roundi(float(stroke) * _s), color)
	else:
		draw_string(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
	_reset_transform()


# Draw centered text preserving natural letterforms, rasterized natively at the bake scale.
func _type_centered(font: Font, text: String, box: Rect2, color: Color, aspect_x: float = 1.0) -> void:
	var px: int = maxi(20, roundi(box.size.y * 1.4 * _s))
	var span: float = maxf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, 1.0)
	var target: Vector2 = box.size * _s
	var scale_y: float = target.y / (float(px) * 0.73)
	var natural_w: float = span * scale_y * aspect_x
	var scale_x: float = scale_y * aspect_x
	if natural_w > target.x:
		scale_x = target.x / span
		natural_w = target.x
	var draw_x: float = box.position.x * _s + (target.x - natural_w) * 0.5
	draw_set_transform(Vector2(_origin.x * _s + draw_x, (_origin.y + box.end.y) * _s), 0.0, Vector2(scale_x, scale_y))
	draw_string(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
	_reset_transform()


func _draw_fitted_texture(tex: Texture2D, box: Rect2) -> void:
	if tex == null:
		return
	var tex_size: Vector2 = tex.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return
	var s: float = minf(box.size.x / tex_size.x, box.size.y / tex_size.y)
	var draw_size: Vector2 = tex_size * s
	var pos: Vector2 = box.position + (box.size - draw_size) * 0.5
	draw_texture_rect(tex, Rect2(pos, draw_size), false)


func _tab() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(TAB_SIZE)), STOCK)
	draw_polyline(PackedVector2Array([
		Vector2(20, 81), Vector2(278, 81), Vector2(278, 39), Vector2(367, 153),
		Vector2(278, 268), Vector2(278, 225), Vector2(20, 225), Vector2(20, 81)
	]), INK, 3.1, true)
	_type(_heavy, "OPEN", Rect2(72, 100, 160, 52), INK)
	_type(_heavy, "HERE", Rect2(72, 164, 160, 51), INK)
	# Arrow-shaped 'a' with a globe counter, as on the monochrome seal.
	var seal: String = """
	<path fill="#45474b" d="M37 28L47 37C106 -8 184 10 185 68L185 181H151L146 167C96 207 10 180 16 119C21 70 88 65 141 84V68C139 43 102 36 77 59L87 70L35 69Z"/>
	<ellipse cx="96" cy="131" rx="45" ry="30" fill="#f4f6f5"/>
	<path fill="#45474b" d="M58 116L83 112L96 120L105 113L127 117L120 132L109 133L103 144L91 151L87 142L78 139L70 125Z M124 132L139 126L131 138Z"/>
	"""
	if _seal == null:
		_seal = _vector(seal)
	draw_texture_rect(_seal, Rect2(60, 262, 263, 300), false)
	_type(_serif, "®", Rect2(306, 514, 18, 18), INK)
	_type(_serif, "ARROW", Rect2(92, 562, 203, 42), INK)


func _cover() -> void:
	draw_rect(Rect2(0, 0, 512, 832), BORDER_ORANGE)
	draw_rect(Rect2(24, 24, 464, 784), Color.WHITE)

	# Header banner using original Karrots artwork (with procedural fallback).
	var header_rect: Rect2 = Rect2(28, 28, 456, 200)
	var header_tex: Texture2D = _get_header_texture()
	if header_tex != null:
		draw_texture_rect(header_tex, header_rect, false)
	else:
		_field(header_rect, 4)
		var title: Rect2 = Rect2(115, 73, 337, 91)
		_type(_heavy, "Karrots", Rect2(123, 81, 337, 91), Color("#e28332"), 5)
		_type(_heavy, "Karrots", title, YELLOW, 5)
		_type(_heavy, "Karrots", title, BLACK)
		_type(_heavy, "TM", Rect2(451, 71, 18, 11), BLACK)

	# Four 1S84N instant-winner panels: original vegetable sprites + dynamic prize table.
	var tier_count: int = mini(4, _theme.prize_tiers.size())
	for i: int in range(tier_count):
		var tier: PrizeTier = _theme.prize_tiers[i]
		var x: float = 28.0 + float(i % 2) * 232.0
		var y: float = 234.0 + floorf(float(i) / 2.0) * 228.0
		var art_rect: Rect2 = Rect2(x, y, 224.0, 154.0)
		_field(art_rect, i)
		_mascot(_mascot_index_for_symbol(tier.symbol_id, i), art_rect.grow(-6.0))
		draw_rect(Rect2(x, y + 154.0, 224.0, 68.0), YELLOW)
		_type_centered(_heavy, "$%d" % tier.payout, Rect2(x + 12.0, y + 157.0, 200.0, 35.0), BLACK, 1.04)
		_type_centered(_block, "%d WIN" % tier.ticket_count, Rect2(x + 20.0, y + 201.0, 184.0, 15.0), BLACK, 1.0)

	# Legal copy & price / unique serial footer (clean, no third-party distributor logo).
	draw_rect(Rect2(28, 684, 456, 56), Color.WHITE)
	_type(_block, "THESE SYMBOLS ARE EXAMPLES OF INSTANT WINNERS", Rect2(34, 689, 444, 15), BLACK)
	_type(_block, "PAYABLE IN CASH, TICKETS OR MERCHANDISE", Rect2(44, 707, 424, 15), BLACK)
	_type(_block, "FORM NO. 1S84N", Rect2(34, 725, 160, 12), BLACK)
	_type(_block, "SERIAL NO.", Rect2(356, 725, 120, 12), BLACK)

	draw_rect(Rect2(28, 740, 456, 64), YELLOW)
	_type(_heavy, "$%d" % _data.price, Rect2(38, 748, 80, 48), BLACK)
	_type(_mono, "H%06d" % ((_data.ticket_uid + 634018) % 1000000), Rect2(258, 754, 214, 38), BLACK)


func _field(rect: Rect2, index: int) -> void:
	var hue: Color = FIELDS[clampi(index, 0, FIELDS.size() - 1)]
	draw_rect(rect, hue)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4099 + index * 977 + roundi(rect.size.y)
	for i: int in range(26):
		var px: float = rect.position.x + rng.randf_range(16.0, maxf(rect.size.x - 16.0, 17.0))
		var py: float = rect.position.y + rng.randf_range(16.0, maxf(rect.size.y - 16.0, 17.0))
		var rot: float = rng.randf_range(0.0, PI)
		var tint: Color = Color(1.0, 1.0, 1.0, 0.08) if (i % 2 == 0) else Color(0.0, 0.0, 0.0, 0.065)
		draw_set_transform(Vector2(px, py) * _s, rot, Vector2(0.75 * _s, 1.15 * _s))
		draw_circle(Vector2.ZERO, rng.randf_range(14.0, 28.0), tint)
		_reset_transform()


func _stock() -> void:
	draw_rect(Rect2(0, 0, 512, 832), STOCK)
	# Embossed die line with a few uncut bridges. The left edge is the hinge.
	var contour: PackedVector2Array = PackedVector2Array([Vector2(67, 76), Vector2(426, 76)])
	for k: int in range(9):
		contour.append(Vector2(426, 96) + Vector2.from_angle(-PI * 0.5 + float(k) * PI / 16.0) * 20.0)
	for k: int in range(9):
		contour.append(Vector2(426, 736) + Vector2.from_angle(float(k) * PI / 16.0) * 20.0)
	contour.append(Vector2(67, 756))
	draw_polyline(contour, Color("#d2d4d4"), 6.0, true)
	draw_polyline(contour, Color("#77797c"), 2.0, true)
	for x: int in range(86, 420, 48):
		for y: int in [76, 756]:
			draw_line(Vector2(x, y), Vector2(x + 7, y), STOCK, 5.0)
	draw_line(Vector2(66, 77), Vector2(66, 754), Color("#d0d1d2"), 2.0)
	_type(_mono, "MADE IN THE U.S.A.©", Rect2(158, 777, 196, 17), INK)


func _result() -> void:
	_stock()
	var window: Dictionary = _data.windows[0]
	var payout: int = int(window["payout"])
	if payout == 0:
		_numbers()
		return
	var win_symbol: String = ""
	var symbols: Array = window.get("symbols", [])
	if not symbols.is_empty():
		win_symbol = String(symbols[0])
	var index: int = _resolve_result_index(win_symbol, payout)
	_field(Rect2(86, 107, 338, 500), index)
	_mascot(index, Rect2(102, 138, 306, 438))
	draw_rect(Rect2(86, 607, 338, 120), YELLOW)
	_type_centered(_heavy, "$%d" % payout, Rect2(106, 625, 298, 86), BLACK, 1.05)


func _resolve_result_index(symbol_id: String, payout: int) -> int:
	var by_symbol: int = MASCOT_SYMBOLS.find(symbol_id)
	if by_symbol >= 0:
		return by_symbol
	for i: int in range(mini(4, _theme.prize_tiers.size())):
		if _theme.prize_tiers[i].symbol_id == symbol_id:
			return i
	for i: int in range(mini(4, _theme.prize_tiers.size())):
		if _theme.prize_tiers[i].payout == payout:
			return i
	return 0


func _mascot_index_for_symbol(symbol_id: String, fallback_index: int) -> int:
	var idx: int = MASCOT_SYMBOLS.find(symbol_id)
	return idx if idx >= 0 else clampi(fallback_index, 0, MASCOT_ART_PATHS.size() - 1)


func _numbers() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _data.ticket_uid * 8191 + 37
	for row: int in range(3):
		for col: int in range(4):
			var digit: int = rng.randi_range(0, 9)
			var x: float = 91.0 + float(col) * 84.0
			var y: float = 115.0 + float(row) * 241.0
			_type(_block, str(digit), Rect2(x, y, 76, 121), INK, 3)
			_type(_block, str(digit), Rect2(x, y, 76, 121), INK)
			draw_rect(Rect2(x + 45, y, 21, 30), INK)
			_type(_block, str(digit), Rect2(x + 50, y + 5, 11, 20), STOCK)
			draw_rect(Rect2(x + 6, y + 88, 65, 29), INK)
			_type(_block, NAMES[digit], Rect2(x + 12, y + 94, 53, 16), STOCK)


static func _load_art_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var loaded: Resource = load(path)
		if loaded is Texture2D:
			return loaded as Texture2D
	var abs_path: String = ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_path):
		var img: Image = Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
	return null


static func _get_header_texture() -> Texture2D:
	if not _header_checked:
		_header_checked = true
		_header_tex = _load_art_texture(HEADER_ART_PATH)
	return _header_tex


static func _vector(paths: String) -> ImageTexture:
	var img: Image = Image.new()
	var svg: String = '<svg xmlns="http://www.w3.org/2000/svg" width="200" height="200" viewBox="0 0 200 200">' + paths + '</svg>'
	var error: Error = img.load_svg_from_string(svg, 4.0)
	if error != OK:
		push_error("Cannot rasterize Karrots plate")
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _mascot(index: int, rect: Rect2) -> void:
	if _stickers.is_empty():
		for i: int in range(MASCOT_ART_PATHS.size()):
			var tex: Texture2D = _load_art_texture(MASCOT_ART_PATHS[i])
			if tex == null:
				tex = _vector(_illustration(i))
			_stickers.append(tex)
	var clamped: int = clampi(index, 0, _stickers.size() - 1)
	_draw_fitted_texture(_stickers[clamped], rect)


# Procedural SVG fallback kept cleanly in case external sprite files are absent.
static func _illustration(index: int) -> String:
	var shapes: Array[String] = [
		"M56 25C74 -2 112 14 119 45Q123 68 146 72Q174 83 131 91C126 164 66 208 28 178C7 157 69 120 56 75Q40 46 56 25Z",
		"M92 70Q103 37 72 19Q91 11 111 35Q126 4 158 14Q129 29 119 67C206 70 201 169 132 180L99 192L74 180C-7 163 7 74 92 70Z",
		"M91 34L83 11L104 12L111 33C201 30 218 151 122 184C17 209 -21 70 91 34Z",
		"M21 32Q44 11 73 26L89 11Q94 48 154 72C214 102 174 170 154 170Q135 193 107 185C44 202 18 160 44 113Q68 77 58 50Z",
	]
	var light: Array[String] = ["#c4e084", "#ffefaf", "#fc6671", "#fff7fb"]
	var dark: Array[String] = ["#558648", "#ce802a", "#991438", "#eb7fb1"]
	var idx: int = clampi(index, 0, shapes.size() - 1)
	var path: String = shapes[idx]
	var svg: String = '<defs><radialGradient id="tone" cx="0.37" cy="0.30" r="0.75"><stop offset="0" stop-color="%s"/><stop offset="1" stop-color="%s"/></radialGradient></defs>' % [light[idx], dark[idx]]
	svg += '<g stroke-linejoin="round" stroke-linecap="round" stroke="#271e30" stroke-width="3.1">'
	svg += '<path d="%s" fill="white" stroke="white" stroke-width="13"/><path d="%s" fill="url(#tone)"/>' % [path, path]
	svg += '</g>'
	return svg
