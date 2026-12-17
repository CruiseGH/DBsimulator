extends Control

## Four plates of the 5-window Brew Pub Joe ("Classic Joes" Popp-Opens) pull-tab ticket.
## All dimensions are print coordinates in slender 512x1024 (1:2) base space,
## matching the narrower, taller Capital Game Mfg. physical card proportion.
enum Plate { COVER, TAB, RESULT, DECK }

const BASE_SIZE: Vector2i = Vector2i(512, 1024)
const TAB_SIZE: Vector2i = Vector2i(392, 148)
const WINDOW_COUNT: int = 5
const WINDOW_X: float = 64.0
const WINDOW_START_Y: float = 64.0
const WINDOW_STEP_Y: float = 178.0

const STOCK: Color = Color("#f3f5f3")
const PAPER_WHITE: Color = Color("#f8f8f5")
const INK: Color = Color("#24262a")
const BLACK: Color = Color("#141218")
const POPP_GREEN: Color = Color("#1b6249")
const NAVY: Color = Color("#242a76")
const RED: Color = Color("#d42525")
const ORANGE: Color = Color("#ef8c22")
const YELLOW_TOP: Color = Color("#fff49c")
const YELLOW_MID: Color = Color("#f5d22e")
const YELLOW_PANEL: Color = Color("#e8c828")
const AMBER_PANEL: Color = Color("#ee9f24")
const PINK_PANEL: Color = Color("#df3b78")
const BLUE_BAR: Color = Color("#86bfe6")

const HEADER_ART_PATH: String = "res://assets/textures/brew_pub_joe/header.png"
const ICON_PATHS: Dictionary = {
	"beer_cup": "res://assets/textures/brew_pub_joe/beer_cup.png",
	"beer_cans": "res://assets/textures/brew_pub_joe/beer_cans.png",
	"beer_mug": "res://assets/textures/brew_pub_joe/beer_mug.png",
	"beer_barrel": "res://assets/textures/brew_pub_joe/beer_barrel.png",
	"beer_bottle": "res://assets/textures/brew_pub_joe/beer_bottle.png",
	"bottle_cap": "res://assets/textures/brew_pub_joe/bottle_cap.png",
}

static var _header_tex: Texture2D
static var _header_checked: bool = false
static var _icon_cache: Dictionary = {}
static var _heavy: SystemFont
static var _block: SystemFont
static var _serif: SystemFont
static var _mono: SystemFont
static var _stencil: SystemFont

var _data: TicketData
var _theme: TicketThemeData
var _plate: Plate
var _s: float = 1.0
var _origin: Vector2 = Vector2.ZERO


static func get_window_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for i: int in range(WINDOW_COUNT):
		rects.append(Rect2(WINDOW_X, WINDOW_START_Y + float(i) * WINDOW_STEP_Y, float(TAB_SIZE.x), float(TAB_SIZE.y)))
	return rects


func _init(plate: Plate, data: TicketData, print_theme: TicketThemeData) -> void:
	_plate = plate
	_data = data
	_theme = print_theme
	if _heavy == null:
		_heavy = _font(["Arial Black", "DejaVu Sans", "Arial"], 900)
		_block = _font(["Impact", "Arial Narrow", "Bahnschrift Condensed", "DejaVu Sans"], 800)
		_serif = _font(["Rockwell", "Georgia", "DejaVu Serif"], 700)
		_mono = _font(["Consolas", "Courier New", "DejaVu Sans Mono"], 600)
		_stencil = _font(["Courier New", "Consolas", "Arial Black"], 800)


static func _font(names: PackedStringArray, weight: int) -> SystemFont:
	var font: SystemFont = SystemFont.new()
	font.font_names = names
	font.font_weight = weight
	font.multichannel_signed_distance_field = true
	font.msdf_pixel_range = 16
	font.msdf_size = 64
	return font


func _draw() -> void:
	var base_w: float = float(TAB_SIZE.x) if _plate == Plate.TAB else float(BASE_SIZE.x)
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
			var rects: Array[Rect2] = get_window_rects()
			for r: Rect2 in rects:
				_origin = r.position
				_reset_transform()
				_tab()
			_origin = Vector2.ZERO
			_reset_transform()


func _reset_transform() -> void:
	draw_set_transform(_origin * _s, 0.0, Vector2(_s, _s))


func _type(font: Font, text: String, box: Rect2, color: Color, stroke: int = 0) -> void:
	var px: int = maxi(16, roundi(box.size.y * 1.4 * _s))
	var span: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var target: Vector2 = box.size * _s
	var scale_xy: Vector2 = target / Vector2(maxf(span, 1.0), float(px) * 0.73)
	draw_set_transform((_origin + Vector2(box.position.x, box.end.y)) * _s, 0.0, scale_xy)
	if stroke > 0:
		draw_string_outline(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, roundi(float(stroke) * _s), color)
	else:
		draw_string(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
	_reset_transform()


func _type_centered(font: Font, text: String, box: Rect2, color: Color, aspect_x: float = 1.0, stroke: int = 0) -> void:
	var px: int = maxi(16, roundi(box.size.y * 1.4 * _s))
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
	if stroke > 0:
		draw_string_outline(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, roundi(float(stroke) * _s), color)
	else:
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


func _draw_star(center: Vector2, outer_r: float, inner_r: float, fill: Color, outline: Color = Color.TRANSPARENT, lw: float = 1.5) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for k: int in range(10):
		var a: float = -PI * 0.5 + float(k) * PI / 5.0
		var r: float = outer_r if (k % 2 == 0) else inner_r
		pts.append(center + Vector2(cos(a) * r, sin(a) * r))
	draw_colored_polygon(pts, fill)
	if outline.a > 0.01:
		var closed: PackedVector2Array = pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, outline, lw, true)


func _cover() -> void:
	# Clean white cardstock outer margin (matching slender physical Brew Pub Joe ticket).
	draw_rect(Rect2(0, 0, float(BASE_SIZE.x), float(BASE_SIZE.y)), PAPER_WHITE)

	# Upper sunlit yellow-to-gold background field (header + 4 multiplier prizes).
	var field_rect: Rect2 = Rect2(26, 26, 460, 494)
	var bands: int = 28
	for b: int in range(bands):
		var t0: float = float(b) / float(bands)
		var y0: float = field_rect.position.y + field_rect.size.y * t0
		var bh: float = field_rect.size.y / float(bands) + 1.0
		var col: Color = YELLOW_TOP.lerp(YELLOW_MID, smoothstep(0.15, 0.95, t0))
		draw_rect(Rect2(field_rect.position.x, y0, field_rect.size.x, bh), col)

	# Top header artwork (native 16:9 aspect ratio inside 460x260 with zero distortion).
	var header_rect: Rect2 = Rect2(26, 26, 460, 260)
	var header_tex: Texture2D = _get_header_texture()
	if header_tex != null:
		draw_texture_rect(header_tex, header_rect, false)
	else:
		_draw_header_fallback(header_rect)

	# Dynamic price stamp in top-right corner ($1).
	var price_val: int = _data.price if _data != null else (_theme.price if _theme != null else 1)
	var price_text: String = "$%d" % price_val
	var price_box: Rect2 = Rect2(416, 28, 66, 52)
	_type_centered(_heavy, price_text, price_box, Color.WHITE, 0.94, 7)
	_type_centered(_heavy, price_text, price_box, BLACK, 0.94)

	# Top 4 multiplier tiers ($550, $450, $350, $250) in tall bold white-outlined navy numerals.
	for i: int in range(4):
		var tier: PrizeTier = _get_tier(i)
		if tier == null:
			continue
		var col_i: int = i % 2
		var row_i: int = i / 2
		var x: float = 30.0 + float(col_i) * 228.0
		var y: float = 294.0 + float(row_i) * 112.0

		# Stacked count + "WIN" label on left of each big prize.
		_type_centered(_block, "%d" % tier.ticket_count, Rect2(x, y + 40.0, 30.0, 21.0), BLACK, 1.0)
		_type_centered(_block, "WIN", Rect2(x - 2.0, y + 66.0, 34.0, 17.0), BLACK, 0.95)

		# Large navy prize numeral with crisp white sticker outline + soft drop shadow.
		var amt_box: Rect2 = Rect2(x + 34.0, y + 4.0, 190.0, 96.0)
		var amt_str: String = "$%d" % tier.payout
		_type_centered(_heavy, amt_str, Rect2(amt_box.position + Vector2(3.0, 4.0), amt_box.size), Color(0.10, 0.08, 0.02, 0.35), 0.78)
		_type_centered(_heavy, amt_str, amt_box, Color.WHITE, 0.78, 10)
		_type_centered(_heavy, amt_str, amt_box, NAVY, 0.78)

	# Black divider bar.
	draw_rect(Rect2(26, 520, 460, 28), BLACK)
	_type_centered(_block, "ABOVE WINNERS ARE MULTIPLES OF THE FOLLOWING", Rect2(32, 526, 448, 17), Color.WHITE, 0.98)

	# Left $150 panel (yellow): beer cup, 6-pack cans, beer mug.
	var p150: Rect2 = Rect2(26, 548, 252, 252)
	draw_rect(p150, YELLOW_PANEL)
	_draw_icon("beer_cup", Rect2(38, 560, 86, 108))
	_draw_icon("beer_cans", Rect2(130, 562, 138, 106))
	_draw_icon("beer_mug", Rect2(34, 676, 94, 114))
	var tier_150: PrizeTier = _get_tier(4)
	if tier_150 != null:
		_type_centered(_heavy, "$%d" % tier_150.payout, Rect2(134, 686, 136, 72), BLACK, 0.78)
		_type_centered(_block, "%d WIN" % tier_150.ticket_count, Rect2(142, 766, 120, 22), BLACK, 1.0)

	# Right-top $100 panel (amber-orange): beer barrel, green beer bottle.
	var p100: Rect2 = Rect2(278, 548, 208, 144)
	draw_rect(p100, AMBER_PANEL)
	_draw_icon("beer_barrel", Rect2(288, 558, 76, 88))
	_draw_icon("beer_bottle", Rect2(368, 556, 110, 76))
	var tier_100: PrizeTier = _get_tier(5)
	if tier_100 != null:
		_type_centered(_block, "%d WIN" % tier_100.ticket_count, Rect2(286, 656, 80, 22), BLACK, 0.95)
		_type_centered(_heavy, "$%d" % tier_100.payout, Rect2(366, 632, 114, 52), BLACK, 0.78)

	# Right-bottom $50 panel (magenta-pink): bottle cap.
	var p50: Rect2 = Rect2(278, 692, 208, 108)
	draw_rect(p50, PINK_PANEL)
	_draw_icon("bottle_cap", Rect2(288, 702, 78, 88))
	var tier_50: PrizeTier = _get_tier(6)
	if tier_50 != null:
		_type_centered(_heavy, "$%d" % tier_50.payout, Rect2(368, 702, 110, 56), BLACK, 0.84)
		_type_centered(_block, "%d WIN" % tier_50.ticket_count, Rect2(372, 766, 104, 22), Color.WHITE, 1.0, 3)
		_type_centered(_block, "%d WIN" % tier_50.ticket_count, Rect2(372, 766, 104, 22), BLACK, 1.0)

	# Crisp panel divider strokes.
	draw_rect(p150, BLACK, false, 3.0)
	draw_rect(p100, BLACK, false, 3.0)
	draw_rect(p50, BLACK, false, 3.0)

	# Bottom triple-numbers-with-red-stars rule strip.
	draw_rect(Rect2(26, 800, 460, 28), Color.WHITE)
	draw_line(Vector2(26, 800), Vector2(486, 800), BLACK, 3.0)
	_type(_heavy, "TRIPLE NUMBERS WITH", Rect2(36, 806, 244, 16), BLACK)
	_type(_heavy, "RED", Rect2(286, 806, 44, 16), RED)
	_type(_heavy, "STARS PAY...", Rect2(336, 806, 140, 16), BLACK)

	# Light blue example bar: EX: 1222 1333 (with red stars) + 22 WIN $25.
	draw_rect(Rect2(26, 828, 460, 52), BLUE_BAR)
	_type(_block, "EX:", Rect2(34, 842, 34, 24), BLACK)
	_draw_red_star_example("1222", Vector2(74, 835), 96.0, 38.0)
	_draw_red_star_example("1333", Vector2(182, 835), 96.0, 38.0)
	var tier_25: PrizeTier = _get_tier(7)
	if tier_25 != null:
		_type_centered(_block, "%d" % tier_25.ticket_count, Rect2(290, 834, 48, 20), BLACK, 1.0)
		_type_centered(_block, "WIN", Rect2(290, 855, 48, 18), BLACK, 0.95)
		_type_centered(_heavy, "$%d" % tier_25.payout, Rect2(344, 832, 134, 44), BLACK, 0.94)

	# Clean legal/serial footer (spacious white bottom stock, no third-party distributor logo).
	draw_rect(Rect2(26, 880, 460, 120), PAPER_WHITE)
	_type(_block, "FORM NO. 071JL", Rect2(36, 892, 152, 15), BLACK)
	_type(_block, "SERIAL NO.", Rect2(368, 892, 108, 15), BLACK)
	var uid: int = _data.ticket_uid if _data != null else 1
	_type_centered(_mono, "J%06d" % ((uid + 993193) % 1000000), Rect2(140, 924, 330, 48), INK, 0.96)


func _draw_header_fallback(rect: Rect2) -> void:
	_type(_serif, "Brew", Rect2(rect.position.x + 14, rect.position.y + 10, 280, 80), Color.WHITE, 8)
	_type(_serif, "Brew", Rect2(rect.position.x + 14, rect.position.y + 10, 280, 80), NAVY)
	_type(_heavy, "PUB", Rect2(rect.position.x + 16, rect.position.y + 94, 236, 70), BLACK, 7)
	_type(_heavy, "PUB", Rect2(rect.position.x + 16, rect.position.y + 94, 236, 70), ORANGE)
	_type(_heavy, "JOE", Rect2(rect.position.x + 16, rect.position.y + 170, 236, 72), BLACK, 7)
	_type(_heavy, "JOE", Rect2(rect.position.x + 16, rect.position.y + 170, 236, 72), RED)
	_draw_icon("beer_mug", Rect2(rect.position.x + 296, rect.position.y + 56, 144, 146))
	_type_centered(_block, "Classic JOES", Rect2(rect.position.x + 282, rect.position.y + 208, 172, 34), BLACK, 1.0, 5)
	_type_centered(_block, "Classic JOES", Rect2(rect.position.x + 282, rect.position.y + 208, 172, 34), Color.WHITE, 1.0)


func _draw_red_star_example(digits: String, pos: Vector2, width: float, height: float) -> void:
	var cell_w: float = width / float(digits.length())
	for k: int in range(digits.length()):
		var cx: float = pos.x + float(k) * cell_w
		var ch: String = digits.substr(k, 1)
		if k > 0:
			var star_r: float = minf(cell_w * 0.64, height * 0.54)
			_draw_star(Vector2(cx + cell_w * 0.5, pos.y + height * 0.50), star_r, star_r * 0.44, RED, Color("#7a1010"), 1.2)
		_type_centered(_heavy, ch, Rect2(cx + 1.0, pos.y + height * 0.08, cell_w - 2.0, height * 0.84), Color.WHITE, 0.84, 3)
		_type_centered(_heavy, ch, Rect2(cx + 1.0, pos.y + height * 0.08, cell_w - 2.0, height * 0.84), BLACK, 0.84)


func _tab() -> void:
	# Authentic "POPP-OPENS" right-pointing teal-green arrow pull-tab (matching Image #2).
	var w: float = float(TAB_SIZE.x)
	var h: float = float(TAB_SIZE.y)
	draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), STOCK)

	# Arrow geometry: horizontal shaft on left, crisp triangle head pointing right.
	var shaft_l: float = 44.0
	var shaft_r: float = 282.0
	var shaft_t: float = 42.0
	var shaft_b: float = 106.0
	var head_t: float = 20.0
	var head_b: float = 128.0
	var tip_x: float = 354.0
	var mid_y: float = h * 0.5

	# Outer green shaft & arrowhead outline (open on the left just like real Popp-Opens).
	draw_polyline(PackedVector2Array([
		Vector2(shaft_l, shaft_t),
		Vector2(shaft_r, shaft_t),
		Vector2(shaft_r, head_t),
		Vector2(tip_x, mid_y),
		Vector2(shaft_r, head_b),
		Vector2(shaft_r, shaft_b),
		Vector2(shaft_l, shaft_b),
	]), POPP_GREEN, 3.2, true)

	# Subtle inner accent bars along shaft top & bottom.
	draw_line(Vector2(shaft_l, shaft_t + 5.5), Vector2(shaft_r + 4.0, shaft_t + 5.5), POPP_GREEN, 1.6)
	draw_line(Vector2(shaft_l, shaft_b - 5.5), Vector2(shaft_r + 4.0, shaft_b - 5.5), POPP_GREEN, 1.6)

	# Bold condensed "POPP-OPENS" lettering inside the shaft.
	_type(_block, "POPP-OPENS", Rect2(48.0, 52.0, 232.0, 44.0), POPP_GREEN)

	# Registered trademark ® inside arrowhead + crisp OPEN / HERE edge marks.
	_type(_serif, "®", Rect2(294.0, 66.0, 16.0, 16.0), POPP_GREEN)
	_type(_block, "OPEN", Rect2(314.0, 22.0, 42.0, 14.0), Color(POPP_GREEN, 0.82))
	_type(_block, "HERE", Rect2(314.0, 112.0, 42.0, 14.0), Color(POPP_GREEN, 0.82))


func _stock() -> void:
	draw_rect(Rect2(0, 0, float(BASE_SIZE.x), float(BASE_SIZE.y)), STOCK)
	var rects: Array[Rect2] = get_window_rects()
	for r: Rect2 in rects:
		# Embossed die-cut contour with rounded right pull edge and left fold hinge.
		var x0: float = r.position.x
		var x1: float = r.end.x
		var y0: float = r.position.y
		var y1: float = r.end.y
		var rad: float = 18.0
		var contour: PackedVector2Array = PackedVector2Array([Vector2(x0, y0), Vector2(x1 - rad, y0)])
		for k: int in range(7):
			var a: float = -PI * 0.5 + float(k) * (PI * 0.5) / 6.0
			contour.append(Vector2(x1 - rad, y0 + rad) + Vector2.from_angle(a) * rad)
		for k: int in range(7):
			var a: float = float(k) * (PI * 0.5) / 6.0
			contour.append(Vector2(x1 - rad, y1 - rad) + Vector2.from_angle(a) * rad)
		contour.append(Vector2(x0, y1))
		draw_polyline(contour, Color("#d4d6d5"), 5.0, true)
		draw_polyline(contour, Color("#868a88"), 1.6, true)
		# Uncut perforation bridges along top & bottom cut lines.
		for bx: int in range(int(x0) + 24, int(x1) - 24, 56):
			draw_line(Vector2(float(bx), y0), Vector2(float(bx + 8), y0), STOCK, 4.5)
			draw_line(Vector2(float(bx), y1), Vector2(float(bx + 8), y1), STOCK, 4.5)
		# Left hinge crease line.
		draw_line(Vector2(x0 - 1.0, y0 + 2.0), Vector2(x0 - 1.0, y1 - 2.0), Color("#cfd2d0"), 1.8)
	_type_centered(_mono, "MADE IN THE U.S.A.©", Rect2(146, 958, 220, 17), Color("#6d7170"), 1.0)


func _result() -> void:
	_stock()
	if _data == null:
		return
	var rects: Array[Rect2] = get_window_rects()
	var count: int = mini(_data.windows.size(), rects.size())
	for i: int in range(count):
		var win_data: Dictionary = _data.windows[i]
		var rect: Rect2 = rects[i]
		var payout: int = int(win_data.get("payout", 0))
		if payout <= 0:
			var near_miss: bool = bool(win_data.get("is_near_miss", false))
			_draw_losing_window(rect, i, near_miss)
		else:
			var sym_id: String = ""
			var syms: Array = win_data.get("symbols", [])
			if not syms.is_empty():
				sym_id = str(syms[0])
			_draw_winning_window(rect, i, sym_id, payout)


func _draw_losing_window(rect: Rect2, row_index: int, is_near_miss: bool) -> void:
	# Authentic 3- or 4-digit black typewriter/stencil numbers printed inside opened windows (Image #3).
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _data.ticket_uid * 4093 + row_index * 733 + 19
	var digit_str: String = _make_losing_number(rng, row_index, is_near_miss)

	var inner: Rect2 = rect.grow(-4.0)
	draw_rect(inner, Color("#f7f8f6"))
	var spaced: String = ""
	for k: int in range(digit_str.length()):
		if k > 0:
			spaced += " "
		spaced += digit_str.substr(k, 1)

	var text_box: Rect2 = Rect2(inner.position.x + 28.0, inner.position.y + 24.0, inner.size.x - 56.0, inner.size.y - 48.0)
	_type_centered(_stencil, spaced, Rect2(text_box.position + Vector2(1.0, 1.0), text_box.size), Color("#404348"), 1.02)
	_type_centered(_stencil, spaced, text_box, INK, 1.02)


func _make_losing_number(rng: RandomNumberGenerator, row_index: int, is_near_miss: bool) -> String:
	if is_near_miss:
		var d_lead: int = rng.randi_range(1, 9)
		var d_pair: int = (d_lead + rng.randi_range(1, 8)) % 10
		var d_miss: int = (d_pair + (1 if rng.randi_range(0, 1) == 0 else 9)) % 10
		return "%d%d%d%d" % [d_lead, d_pair, d_pair, d_miss]

	var four_digits: bool = (row_index % 2 == 0) or (rng.randf() < 0.65)
	var len_d: int = 4 if four_digits else 3
	var digits: Array[int] = []
	digits.append(rng.randi_range(1, 9))
	for k: int in range(1, len_d):
		var d: int = rng.randi_range(0, 9)
		if k >= 2 and d == digits[k - 1] and d == digits[k - 2]:
			d = (d + rng.randi_range(1, 8)) % 10
		digits.append(d)
	var out: String = ""
	for d: int in digits:
		out += str(d)
	return out


func _draw_winning_window(rect: Rect2, row_index: int, symbol_id: String, payout: int) -> void:
	var inner: Rect2 = rect.grow(-3.0)
	match symbol_id:
		"red_star":
			draw_rect(inner, Color("#d8eefc"))
			draw_rect(inner, NAVY, false, 3.0)
			var rng: RandomNumberGenerator = RandomNumberGenerator.new()
			rng.seed = _data.ticket_uid * 2971 + row_index * 131 + 7
			var lead: int = rng.randi_range(1, 4)
			var triple_d: int = (lead + rng.randi_range(1, 7)) % 10
			var num_str: String = "%d%d%d%d" % [lead, triple_d, triple_d, triple_d]
			_draw_red_star_example(num_str, Vector2(inner.position.x + 18.0, inner.position.y + 30.0), 224.0, 82.0)
			_draw_win_badge(Rect2(inner.end.x - 122.0, inner.position.y + 16.0, 110.0, inner.size.y - 32.0), payout, RED, Color.WHITE)
		"bottle_cap":
			draw_rect(inner, Color("#fad2e2"))
			draw_rect(inner, PINK_PANEL, false, 3.5)
			for k: int in range(3):
				_draw_icon("bottle_cap", Rect2(inner.position.x + 14.0 + float(k) * 80.0, inner.position.y + 22.0, 74.0, 98.0))
			_draw_win_badge(Rect2(inner.end.x - 122.0, inner.position.y + 16.0, 110.0, inner.size.y - 32.0), payout, PINK_PANEL, Color.WHITE)
		"beer_barrel":
			draw_rect(inner, Color("#ffe8b8"))
			draw_rect(inner, AMBER_PANEL, false, 3.5)
			_draw_icon("beer_barrel", Rect2(inner.position.x + 18.0, inner.position.y + 18.0, 96.0, 106.0))
			_draw_icon("beer_bottle", Rect2(inner.position.x + 124.0, inner.position.y + 20.0, 126.0, 102.0))
			_draw_win_badge(Rect2(inner.end.x - 122.0, inner.position.y + 16.0, 110.0, inner.size.y - 32.0), payout, Color("#c96b0c"), Color.WHITE)
		"beer_mug":
			draw_rect(inner, Color("#fff2ad"))
			draw_rect(inner, Color("#c9980c"), false, 3.5)
			_draw_icon("beer_cup", Rect2(inner.position.x + 12.0, inner.position.y + 20.0, 74.0, 102.0))
			_draw_icon("beer_cans", Rect2(inner.position.x + 86.0, inner.position.y + 22.0, 92.0, 98.0))
			_draw_icon("beer_mug", Rect2(inner.position.x + 178.0, inner.position.y + 18.0, 78.0, 106.0))
			_draw_win_badge(Rect2(inner.end.x - 122.0, inner.position.y + 16.0, 110.0, inner.size.y - 32.0), payout, NAVY, Color("#ffea70"))
		_:
			# Top multiplier jackpots ($250 / $350 / $450 / $550): gold & navy celebration strip.
			draw_rect(inner, Color("#ffdf4f"))
			draw_rect(inner, NAVY, false, 4.0)
			draw_rect(Rect2(inner.position.x + 6.0, inner.position.y + 6.0, inner.size.x - 12.0, inner.size.y - 12.0), Color("#fff6c4"), false, 2.0)
			_draw_icon("beer_mug", Rect2(inner.position.x + 12.0, inner.position.y + 18.0, 78.0, 106.0))
			_draw_icon("beer_barrel", Rect2(inner.position.x + 92.0, inner.position.y + 22.0, 74.0, 98.0))
			_draw_icon("beer_cans", Rect2(inner.position.x + 166.0, inner.position.y + 24.0, 82.0, 94.0))
			_draw_win_badge(Rect2(inner.end.x - 130.0, inner.position.y + 14.0, 120.0, inner.size.y - 28.0), payout, NAVY, Color("#ffe854"), true)


func _draw_win_badge(box: Rect2, payout: int, bg: Color, fg: Color, is_jackpot: bool = false) -> void:
	draw_rect(box, bg)
	draw_rect(box, Color("#ffe56b") if is_jackpot else BLACK, false, 3.0)
	var tag: String = "JACKPOT!" if is_jackpot else "WIN!"
	_type_centered(_block, tag, Rect2(box.position.x + 6.0, box.position.y + 10.0, box.size.x - 12.0, 24.0), Color("#ffe56b") if is_jackpot else fg, 1.0)
	_type_centered(_heavy, "$%d" % payout, Rect2(box.position.x + 6.0, box.position.y + 40.0, box.size.x - 12.0, box.size.y - 52.0), fg, 0.85)


func _get_tier(index: int) -> PrizeTier:
	if _theme == null or index < 0 or index >= _theme.prize_tiers.size():
		return null
	return _theme.prize_tiers[index]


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


func _draw_icon(icon_key: String, rect: Rect2) -> void:
	if not _icon_cache.has(icon_key):
		var path: String = str(ICON_PATHS.get(icon_key, ""))
		var tex: Texture2D = _load_art_texture(path) if not path.is_empty() else null
		if tex == null:
			tex = _vector(_fallback_svg(icon_key))
		_icon_cache[icon_key] = tex
	var cached: Texture2D = _icon_cache.get(icon_key) as Texture2D
	_draw_fitted_texture(cached, rect)


static func _vector(paths: String) -> ImageTexture:
	var img: Image = Image.new()
	var svg: String = '<svg xmlns="http://www.w3.org/2000/svg" width="200" height="200" viewBox="0 0 200 200">' + paths + '</svg>'
	var error: Error = img.load_svg_from_string(svg, 4.0)
	if error != OK:
		push_error("Cannot rasterize Brew Pub Joe plate fallback icon")
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# Clean procedural SVG fallbacks in case external PNG sprites are absent.
static func _fallback_svg(icon_key: String) -> String:
	match icon_key:
		"beer_cup":
			return (
				'<g stroke="#18141c" stroke-width="8" stroke-linejoin="round">'
				+ '<polygon points="44,68 156,68 140,182 60,182" fill="#c92424"/>'
				+ '<path d="M36,70 C28,44 60,26 84,36 C100,18 136,24 146,42 C172,44 174,70 156,74 C122,82 78,82 36,70 Z" fill="#ffffff"/>'
				+ '<path d="M72,76 C68,94 74,106 80,104 C86,102 86,86 84,76 Z" fill="#ffffff"/>'
				+ '</g>'
			)
		"beer_cans":
			return (
				'<g stroke="#18141c" stroke-width="7" stroke-linejoin="round">'
				+ '<rect x="34" y="42" width="44" height="84" rx="10" fill="#d9dfe6"/>'
				+ '<rect x="78" y="34" width="44" height="84" rx="10" fill="#e6ecf2"/>'
				+ '<rect x="122" y="42" width="44" height="84" rx="10" fill="#d9dfe6"/>'
				+ '<rect x="26" y="78" width="48" height="94" rx="10" fill="#cfd6de"/>'
				+ '<rect x="76" y="84" width="48" height="94" rx="10" fill="#e2e8ef"/>'
				+ '<rect x="126" y="78" width="48" height="94" rx="10" fill="#cfd6de"/>'
				+ '<rect x="30" y="106" width="40" height="30" fill="#f0c84b"/>'
				+ '<rect x="80" y="112" width="40" height="30" fill="#f0c84b"/>'
				+ '<rect x="130" y="106" width="40" height="30" fill="#f0c84b"/>'
				+ '</g>'
			)
		"beer_mug":
			return (
				'<g stroke="#18141c" stroke-width="8" stroke-linejoin="round">'
				+ '<path d="M64,78 L34,78 C22,78 22,146 34,146 L64,146" fill="none" stroke="#dde6ee" stroke-width="20"/>'
				+ '<path d="M64,78 L34,78 C22,78 22,146 34,146 L64,146" fill="none" stroke="#18141c" stroke-width="7"/>'
				+ '<rect x="60" y="54" width="106" height="128" rx="14" fill="#d8e3ec"/>'
				+ '<rect x="72" y="72" width="82" height="98" rx="6" fill="#6b3414"/>'
				+ '<path d="M56,64 C52,36 86,22 112,32 C134,18 172,34 168,64 C150,74 74,74 56,64 Z" fill="#ffffff"/>'
				+ '</g>'
			)
		"beer_barrel":
			return (
				'<g stroke="#18141c" stroke-width="8" stroke-linejoin="round">'
				+ '<path d="M52,30 C28,72 28,128 52,170 L148,170 C172,128 172,72 148,30 Z" fill="#c98646"/>'
				+ '<line x1="40" y1="60" x2="160" y2="60" stroke="#3c3a40" stroke-width="12"/>'
				+ '<line x1="40" y1="140" x2="160" y2="140" stroke="#3c3a40" stroke-width="12"/>'
				+ '<rect x="44" y="82" width="112" height="36" rx="6" fill="#f4dcb4"/>'
				+ '</g>'
			)
		"beer_bottle":
			return (
				'<g transform="rotate(-38 100 100)" stroke="#18141c" stroke-width="8" stroke-linejoin="round">'
				+ '<path d="M84,22 L116,22 L116,58 L136,88 L136,174 C136,182 128,186 100,186 C72,186 64,182 64,174 L64,88 L84,58 Z" fill="#4f9940"/>'
				+ '<rect x="68" y="106" width="64" height="40" rx="4" fill="#f7e5a8"/>'
				+ '</g>'
			)
		_:
			return (
				'<g stroke="#18141c" stroke-width="8" stroke-linejoin="round">'
				+ '<circle cx="100" cy="100" r="74" fill="#3a8a3e"/>'
				+ '<circle cx="100" cy="100" r="58" fill="#52ad50"/>'
				+ '<polygon points="34,116 146,56 166,88 54,148" fill="#f5cf3d"/>'
				+ '</g>'
			)
