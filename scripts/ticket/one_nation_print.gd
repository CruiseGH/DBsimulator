extends Control

## Four plates of the single-window "One Nation, One Flag" (Form 1T04) Popp-Opens pull-tab ticket.
## Uses the slender 512x1024 (1:2) Capital Game Mfg. card specification matching Brew Pub Joe,
## combined with a single full-height right-grip peel window and 5-row stencil numbers like Karrots.
enum Plate { COVER, TAB, RESULT, DECK }

const BASE_SIZE: Vector2i = Vector2i(512, 1024)
const WINDOW: Rect2 = Rect2(64, 84, 384, 856)
const TAB_SIZE: Vector2i = Vector2i(384, 856)

const BORDER_RED: Color = Color("#cc1a21")
const CRIMSON: Color = Color("#c81a24")
const NAVY: Color = Color("#163578")
const ROYAL_BLUE: Color = Color("#1857b8")
const SKY_RIGHT: Color = Color("#1d90e3")
const SKY_MID: Color = Color("#59bcf5")
const SKY_LIGHT: Color = Color("#c3e8fb")
const PAPER_WHITE: Color = Color("#f7f8fc")
const STOCK: Color = Color("#f3f5f5")
const POPP_PINK: Color = Color("#e03382")
const POPP_PINK_DARK: Color = Color("#9e1856")
const INK: Color = Color("#42464b")
const BLACK: Color = Color("#141218")
const GOLD: Color = Color("#ffd538")
const YELLOW: Color = Color("#ffe83b")

const NAMES: Array[String] = ["ZERO", "ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX", "SEVEN", "EIGHT", "NINE"]
const HEADER_ART_PATH: String = "res://assets/textures/one_nation_one_flag/header.png"
const ICON_PATHS: Dictionary = {
	"flag_crest": "res://assets/textures/one_nation_one_flag/flag_crest.png",
	"bald_eagle": "res://assets/textures/one_nation_one_flag/bald_eagle.png",
	"liberty_bell": "res://assets/textures/one_nation_one_flag/liberty_bell.png",
	"star_medal": "res://assets/textures/one_nation_one_flag/star_medal.png",
}

static var _seal_white: ImageTexture
static var _header_tex: Texture2D
static var _header_checked: bool = false
static var _icon_cache: Dictionary = {}
static var _heavy: SystemFont
static var _block: SystemFont
static var _serif: SystemFont
static var _italic: SystemFont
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
		_block = _font(["Impact", "Arial Narrow", "Bahnschrift Condensed", "DejaVu Sans"], 800)
		_serif = _font(["Georgia", "Rockwell", "DejaVu Serif"], 700, true)
		_italic = _font(["Arial", "DejaVu Sans", "Segoe UI"], 700, true)
		_mono = _font(["Consolas", "Courier New", "DejaVu Sans Mono"], 600)


static func _font(names: PackedStringArray, weight: int, italic: bool = false) -> SystemFont:
	var font: SystemFont = SystemFont.new()
	font.font_names = names
	font.font_weight = weight
	font.font_italic = italic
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
			_origin = WINDOW.position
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


# Draw text inside the 90-degree clockwise rotated landscape print coordinate space
# anchored at card point (488, 24), where local +X runs down the card and local +Y runs left.
func _type_rot90(
	rot_origin: Vector2,
	font: Font,
	text: String,
	box: Rect2,
	color: Color,
	centered: bool = false,
	aspect_x: float = 1.0,
	stroke: int = 0
) -> void:
	var px: int = maxi(16, roundi(box.size.y * 1.4 * _s))
	var span: float = maxf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, 1.0)
	var target: Vector2 = box.size * _s
	var scale_y: float = target.y / (float(px) * 0.73)
	var scale_x: float = scale_y * aspect_x
	var local_x: float = box.position.x * _s
	if centered:
		var natural_w: float = span * scale_x
		if natural_w > target.x:
			scale_x = target.x / span
			natural_w = target.x
		local_x += (target.x - natural_w) * 0.5
	else:
		if span * scale_x > target.x:
			scale_x = target.x / span
	var local_y: float = box.end.y * _s
	# Rotating (local_x, local_y) by +90 deg clockwise: canvas_offset = (-local_y, local_x).
	# Use Transform2D(rot, scale, skew, pos) so scale applies in local text axes before rotation.
	var canvas_pos: Vector2 = (_origin + rot_origin) * _s + Vector2(-local_y, local_x)
	draw_set_transform_matrix(Transform2D(PI * 0.5, Vector2(scale_x, scale_y), 0.0, canvas_pos))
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
	# Bold patriotic red outer border framing the slender 1:2 card.
	draw_rect(Rect2(0, 0, float(BASE_SIZE.x), float(BASE_SIZE.y)), BORDER_RED)
	var inner: Rect2 = Rect2(24, 24, 464, 976)
	draw_rect(inner, PAPER_WHITE)

	# Smooth sky-blue (right) to crisp white (left) background gradient matching header.png's
	# exact vertical sky stops so the seam into the INSTANT WINNERS section is completely invisible.
	var grad_steps: int = 44
	for g: int in range(grad_steps):
		var t: float = float(g) / float(grad_steps)
		var x0: float = inner.position.x + inner.size.x * t
		var gw: float = inner.size.x / float(grad_steps) + 1.0
		# Distance from right edge (v = 0 at right edge x=488, v = 464 at left edge x=24).
		var v_dist: float = (1.0 - t) * inner.size.x
		var v_norm: float = v_dist / 293.0
		var col: Color
		if v_norm >= 0.90:
			col = PAPER_WHITE
		elif v_norm >= 0.78:
			col = SKY_LIGHT.lerp(PAPER_WHITE, smoothstep(0.78, 0.90, v_norm))
		elif v_norm >= 0.56:
			col = SKY_MID.lerp(SKY_LIGHT, smoothstep(0.56, 0.78, v_norm))
		else:
			col = SKY_RIGHT.lerp(SKY_MID, smoothstep(0.0, 0.56, v_norm))
		draw_rect(Rect2(x0, inner.position.y, gw, 816.0), col)

	# Crisp scattered white stars along the right blue sky band (lower-right behind INSTANT WINNERS).
	var sky_stars: Array[Array] = [
		[Vector2(468, 558), 16.0], [Vector2(424, 594), 13.0], [Vector2(462, 650), 18.0],
		[Vector2(414, 706), 12.0], [Vector2(466, 754), 16.0], [Vector2(426, 804), 13.0],
		[Vector2(382, 560), 10.0], [Vector2(378, 774), 11.0], [Vector2(458, 820), 11.0],
	]
	for st: Array in sky_stars:
		_draw_star(st[0] as Vector2, float(st[1]), float(st[1]) * 0.42, Color(1.0, 1.0, 1.0, 0.65))

	# Bottom horizontal legal & serial footer (light ice-blue fade from white left to pale sky right).
	var footer_y: float = 840.0
	var footer_h: float = 160.0
	for g: int in range(24):
		var t: float = float(g) / 24.0
		var x0: float = inner.position.x + inner.size.x * t
		var gw: float = inner.size.x / 24.0 + 1.0
		var col: Color = PAPER_WHITE.lerp(Color("#cde7fb"), smoothstep(0.25, 1.0, t))
		draw_rect(Rect2(x0, footer_y, gw, footer_h), col)

	# Rotated 90-degree clockwise landscape hero artwork & paytable (matches authentic 1T04 cover).
	# Exact 16:9 ratio (520 x 293) preserves zero distortion on header.png.
	var rot_origin: Vector2 = Vector2(488.0, 24.0)
	var header_tex: Texture2D = _get_header_texture()
	draw_set_transform((_origin + rot_origin) * _s, PI * 0.5, Vector2(_s, _s))
	var art_rect: Rect2 = Rect2(0.0, 0.0, 520.0, 293.0)
	if header_tex != null:
		draw_texture_rect(header_tex, art_rect, false)
	else:
		_draw_header_fallback(art_rect)
	_reset_transform()

	# Price stamp in top-right of portrait card (top-left in rotated landscape coordinates).
	var price_val: int = _data.price if _data != null else (_theme.price if _theme != null else 1)
	var price_str: String = "$%d" % price_val
	var price_box: Rect2 = Rect2(14.0, 10.0, 56.0, 38.0)
	_type_rot90(rot_origin, _heavy, price_str, price_box, Color.WHITE, true, 0.92, 6)
	_type_rot90(rot_origin, _heavy, price_str, price_box, BLACK, true, 0.92)

	# Small TM beside the script logo tail ("Flag").
	_type_rot90(rot_origin, _block, "TM", Rect2(442.0, 266.0, 26.0, 14.0), BLACK, true, 1.0)

	# Left-edge Progressive callouts (bottom-left in rotated landscape space).
	var prog_tier: PrizeTier = _find_tier_by_symbol("progressive_100")
	var prog_player_amt: int = prog_tier.payout if prog_tier != null else 100
	_type_rot90(rot_origin, _italic, "$500 Total Amount", Rect2(20.0, 316.0, 344.0, 34.0), BLACK, true, 0.94)
	_type_rot90(rot_origin, _italic, "To Progressive", Rect2(54.0, 354.0, 276.0, 30.0), BLACK, true, 0.94)
	_type_rot90(rot_origin, _italic, "$%d To Progressive Player" % prog_player_amt, Rect2(18.0, 404.0, 468.0, 34.0), BLACK, false, 0.94)

	# Red white-outlined "INSTANT WINNERS" banner (lower-right of portrait card).
	var inst_box: Rect2 = Rect2(534.0, 18.0, 252.0, 40.0)
	var win_box: Rect2 = Rect2(524.0, 62.0, 272.0, 42.0)
	_type_rot90(rot_origin, _heavy, "INSTANT", inst_box, Color.WHITE, true, 0.92, 9)
	_type_rot90(rot_origin, _heavy, "INSTANT", inst_box, CRIMSON, true, 0.92)
	_type_rot90(rot_origin, _heavy, "WINNERS", win_box, Color.WHITE, true, 0.92, 9)
	_type_rot90(rot_origin, _heavy, "WINNERS", win_box, CRIMSON, true, 0.92)

	# Five Instant Winner prize rows synced dynamically to DealPool tiers.
	var row_symbols: Array[String] = ["flag_500", "eagle_200", "liberty_100", "star_20", "stripe_10"]
	var fallback_rows: Array[Array] = [[3, 500], [2, 200], [2, 100], [60, 20], [237, 10]]
	for r: int in range(row_symbols.size()):
		var tier: PrizeTier = _find_tier_by_symbol(row_symbols[r])
		var cnt: int = tier.ticket_count if tier != null else int(fallback_rows[r][0])
		var pay: int = tier.payout if tier != null else int(fallback_rows[r][1])
		var row_text: String = "%d Win @ $%d" % [cnt, pay]
		var y_rot: float = 126.0 + float(r) * 48.0
		_type_rot90(rot_origin, _italic, row_text, Rect2(526.0, y_rot, 270.0, 34.0), BLACK, true, 0.94)

	# Last Sale bonus line along the left edge (matching "$500 Last Sale").
	var last_tier: PrizeTier = _find_tier_by_symbol("last_sale_500")
	var last_pay: int = last_tier.payout if last_tier != null else 500
	_type_rot90(rot_origin, _italic, "$%d Last Sale" % last_pay, Rect2(526.0, 404.0, 270.0, 34.0), BLACK, true, 0.94)

	# Bottom horizontal legal & serial footer (clean, no third-party distributor logo).
	_type_centered(_italic, "PAYABLE IN CASH, TICKETS OR MERCHANDISE", Rect2(32.0, 848.0, 448.0, 17.0), BLACK, 0.88)
	_type(_italic, "©2024 Capital Game Mfg.", Rect2(32.0, 876.0, 178.0, 14.0), BLACK)
	_type_centered(_block, "FORM NO. 1T04", Rect2(218.0, 876.0, 134.0, 14.0), BLACK, 0.96)
	_type_centered(_block, "SERIAL NO.", Rect2(372.0, 876.0, 106.0, 14.0), BLACK, 0.96)
	var uid: int = _data.ticket_uid if _data != null else 1
	_type_centered(_mono, "F%06d" % ((uid + 571940) % 1000000), Rect2(142.0, 916.0, 318.0, 52.0), INK, 0.98)


func _draw_header_fallback(rect: Rect2) -> void:
	# Clean procedural patriotic flag + script fallback in case header.png is absent.
	draw_rect(rect, SKY_RIGHT)
	for s_i: int in range(7):
		var sy: float = rect.position.y + 34.0 + float(s_i) * 32.0
		var col: Color = CRIMSON if (s_i % 2 == 0) else PAPER_WHITE
		draw_rect(Rect2(rect.position.x + 56.0, sy, rect.size.x - 102.0, 24.0), col)
	draw_rect(Rect2(rect.position.x + 56.0, rect.position.y + 34.0, 194.0, 134.0), NAVY)
	for r: int in range(3):
		for c: int in range(5):
			_draw_star(Vector2(rect.position.x + 76.0 + float(c) * 38.0, rect.position.y + 56.0 + float(r) * 40.0), 10.0, 4.2, Color.WHITE)
	draw_line(Vector2(rect.position.x + 48.0, rect.position.y + 24.0), Vector2(rect.position.x + 48.0, rect.end.y - 26.0), GOLD, 10.0)
	draw_circle(Vector2(rect.position.x + 48.0, rect.position.y + 22.0), 12.0, GOLD)
	_type_centered(_serif, "One Nation,", Rect2(rect.position.x + 36.0, rect.position.y + 84.0, rect.size.x - 72.0, 84.0), NAVY, 0.92, 12)
	_type_centered(_serif, "One Nation,", Rect2(rect.position.x + 36.0, rect.position.y + 84.0, rect.size.x - 72.0, 84.0), Color.WHITE, 0.92, 5)
	_type_centered(_serif, "One Nation,", Rect2(rect.position.x + 36.0, rect.position.y + 84.0, rect.size.x - 72.0, 84.0), Color("#b8dcff"), 0.92)
	_type_centered(_serif, "One Flag", Rect2(rect.position.x + 72.0, rect.position.y + 178.0, rect.size.x - 108.0, 84.0), NAVY, 0.92, 12)
	_type_centered(_serif, "One Flag", Rect2(rect.position.x + 72.0, rect.position.y + 178.0, rect.size.x - 108.0, 84.0), Color.WHITE, 0.92, 5)
	_type_centered(_serif, "One Flag", Rect2(rect.position.x + 72.0, rect.position.y + 178.0, rect.size.x - 108.0, 84.0), Color("#b8dcff"), 0.92)


func _tab() -> void:
	# Authentic hot-pink Popp-Opens single-tab back (matching Image #2).
	var w: float = float(TAB_SIZE.x)
	var h: float = float(TAB_SIZE.y)
	draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), POPP_PINK)

	# Large crisp solid white right-pointing OPEN HERE arrow extending from left edge.
	var arrow_pts: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, 68.0),
		Vector2(246.0, 68.0),
		Vector2(246.0, 20.0),
		Vector2(354.0, 144.0),
		Vector2(246.0, 268.0),
		Vector2(246.0, 220.0),
		Vector2(0.0, 220.0),
	])
	draw_colored_polygon(arrow_pts, Color("#f7f8f8"))
	_type(_heavy, "OPEN", Rect2(44.0, 80.0, 196.0, 58.0), POPP_PINK)
	_type(_heavy, "HERE", Rect2(44.0, 148.0, 196.0, 58.0), POPP_PINK)

	# Iconic white Arrow International 'a' with pink globe counter.
	if _seal_white == null:
		var seal_svg: String = """
		<path fill="#f7f8f8" d="M37 28L47 37C106 -8 184 10 185 68L185 181H151L146 167C96 207 10 180 16 119C21 70 88 65 141 84V68C139 43 102 36 77 59L87 70L35 69Z"/>
		<ellipse cx="96" cy="131" rx="45" ry="30" fill="#e03382"/>
		<path fill="#f7f8f8" d="M58 116L83 112L96 120L105 113L127 117L120 132L109 133L103 144L91 151L87 142L78 139L70 125Z M124 132L139 126L131 138Z"/>
		"""
		_seal_white = _vector(seal_svg)
	if _seal_white != null:
		draw_texture_rect(_seal_white, Rect2(78.0, 286.0, 224.0, 246.0), false)
	_type(_serif, "®", Rect2(304.0, 502.0, 20.0, 20.0), Color("#f7f8f8"))

	# Lower Raffle Entry panel (white name box with two signature lines, matching Image #2).
	_type_centered(_heavy, "RAFFLE ENTRY", Rect2(34.0, 554.0, 316.0, 28.0), Color("#6d103c"), 0.96)
	var box: Rect2 = Rect2(36.0, 592.0, 312.0, 196.0)
	draw_rect(box, Color("#f7f8f8"))
	draw_rect(box, POPP_PINK_DARK, false, 2.5)
	_type(_block, "NAME:", Rect2(54.0, 616.0, 74.0, 22.0), Color("#5c3a4b"))
	draw_line(Vector2(54.0, 686.0), Vector2(330.0, 686.0), Color("#6a4a5a"), 2.2)
	_type(_block, "NAME:", Rect2(54.0, 704.0, 74.0, 22.0), Color("#5c3a4b"))
	draw_line(Vector2(54.0, 768.0), Vector2(330.0, 768.0), Color("#6a4a5a"), 2.2)
	_type_centered(_italic, "Bonus Raffle Entry", Rect2(74.0, 804.0, 236.0, 20.0), Color("#f7f8f8"), 0.96)


func _stock() -> void:
	# White outer side rails + hot-pink central Popp-Opens band (matching Image #2 and Image #3).
	draw_rect(Rect2(0, 0, float(BASE_SIZE.x), float(BASE_SIZE.y)), STOCK)
	draw_rect(Rect2(44, 0, 424, float(BASE_SIZE.y)), POPP_PINK)

	# Top "POPP-OPENS®" white header and bottom "MADE IN THE U.S.A.©" mark.
	_type_centered(_serif, "POPP-OPENS®", Rect2(118.0, 26.0, 276.0, 30.0), Color("#f7f8f8"), 0.96)
	_type_centered(_mono, "MADE IN THE U.S.A.©", Rect2(126.0, 962.0, 260.0, 18.0), Color("#f7f8f8"), 0.96)

	# Embossed die-cut window contour with rounded right corners and left hinge crease.
	var x0: float = WINDOW.position.x
	var x1: float = WINDOW.end.x
	var y0: float = WINDOW.position.y
	var y1: float = WINDOW.end.y
	var rad: float = 22.0
	var contour: PackedVector2Array = PackedVector2Array([Vector2(x0, y0), Vector2(x1 - rad, y0)])
	for k: int in range(9):
		contour.append(Vector2(x1 - rad, y0 + rad) + Vector2.from_angle(-PI * 0.5 + float(k) * PI / 16.0) * rad)
	for k: int in range(9):
		contour.append(Vector2(x1 - rad, y1 - rad) + Vector2.from_angle(float(k) * PI / 16.0) * rad)
	contour.append(Vector2(x0, y1))
	draw_polyline(contour, Color("#f18bb8"), 5.0, true)
	draw_polyline(contour, POPP_PINK_DARK, 1.8, true)
	for bx: int in range(int(x0) + 22, int(x1) - 24, 52):
		draw_line(Vector2(float(bx), y0), Vector2(float(bx + 8), y0), POPP_PINK, 4.5)
		draw_line(Vector2(float(bx), y1), Vector2(float(bx + 8), y1), POPP_PINK, 4.5)
	draw_line(Vector2(x0 - 1.0, y0 + 2.0), Vector2(x0 - 1.0, y1 - 2.0), Color("#c6266f"), 2.0)


func _draw_rounded_window_paper(rect: Rect2, fill: Color, rad: float = 20.0) -> void:
	var pts: PackedVector2Array = PackedVector2Array([
		Vector2(rect.position.x, rect.position.y),
		Vector2(rect.end.x - rad, rect.position.y),
	])
	for k: int in range(9):
		pts.append(Vector2(rect.end.x - rad, rect.position.y + rad) + Vector2.from_angle(-PI * 0.5 + float(k) * PI / 16.0) * rad)
	for k: int in range(9):
		pts.append(Vector2(rect.end.x - rad, rect.end.y - rad) + Vector2.from_angle(float(k) * PI / 16.0) * rad)
	pts.append(Vector2(rect.position.x, rect.end.y))
	draw_colored_polygon(pts, fill)


func _result() -> void:
	_stock()
	var inner_window: Rect2 = Rect2(WINDOW.position.x + 2.0, WINDOW.position.y + 2.0, WINDOW.size.x - 4.0, WINDOW.size.y - 4.0)
	_draw_rounded_window_paper(inner_window, Color("#f5f7f7"), 20.0)

	if _data == null or _data.windows.is_empty():
		_numbers()
		return
	var window: Dictionary = _data.windows[0]
	var payout: int = int(window.get("payout", 0))
	if payout <= 0:
		_numbers()
		return

	var sym_id: String = ""
	var symbols: Array = window.get("symbols", [])
	if not symbols.is_empty():
		sym_id = str(symbols[0])
	_draw_winning_result(inner_window, sym_id, payout)


func _numbers() -> void:
	# Five vertically stacked Popp-Opens block-stencil numbers (3 rows of 4 digits + 2 rows of 3 digits),
	# faithfully reproducing Image #3 (2116 / 1518 / 1605 / 607 / 361).
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var uid: int = _data.ticket_uid if _data != null else 1
	rng.seed = uid * 9283 + 53
	var row_lengths: Array[int] = [4, 4, 4, 3, 3]
	var win_center_x: float = WINDOW.position.x + WINDOW.size.x * 0.5
	var start_y: float = WINDOW.position.y + 30.0
	var row_step: float = 160.0

	for row: int in range(row_lengths.size()):
		var digit_count: int = row_lengths[row]
		var digit_w: float = 78.0 if digit_count == 4 else 88.0
		var gap_x: float = 10.0 if digit_count == 4 else 16.0
		var digit_h: float = 122.0
		var total_w: float = float(digit_count) * digit_w + float(digit_count - 1) * gap_x
		var start_x: float = win_center_x - total_w * 0.5
		var y: float = start_y + float(row) * row_step

		var digits: Array[int] = _generate_losing_row_digits(rng, digit_count)
		for col: int in range(digit_count):
			var d: int = digits[col]
			var x: float = start_x + float(col) * (digit_w + gap_x)
			_draw_stencil_digit(d, Rect2(x, y, digit_w, digit_h), INK, Color("#f5f7f7"))


func _generate_losing_row_digits(rng: RandomNumberGenerator, count: int) -> Array[int]:
	var digits: Array[int] = []
	digits.append(rng.randi_range(1, 9))
	for k: int in range(1, count):
		var d: int = rng.randi_range(0, 9)
		if k >= 2 and d == digits[k - 1] and d == digits[k - 2]:
			d = (d + rng.randi_range(1, 8)) % 10
		digits.append(d)
	# Avoid patriotic jackpot number 1776 on losing tickets.
	if count == 4 and digits[0] == 1 and digits[1] == 7 and digits[2] == 7 and digits[3] == 6:
		digits[3] = 5
	return digits


func _draw_stencil_digit(digit: int, box: Rect2, ink_col: Color, paper_col: Color) -> void:
	var d_str: String = str(digit)
	_type(_block, d_str, box, ink_col, 3)
	_type(_block, d_str, box, ink_col)
	# Upper-right small digit cutout badge (authentic Arrow Popp-Opens security font).
	var mini_w: float = box.size.x * 0.28
	var mini_h: float = box.size.y * 0.24
	var mini_x: float = box.position.x + box.size.x * 0.58
	draw_rect(Rect2(mini_x, box.position.y, mini_w, mini_h), ink_col)
	_type_centered(_block, d_str, Rect2(mini_x + 3.0, box.position.y + 4.0, mini_w - 6.0, mini_h - 8.0), paper_col, 0.92)
	# Bottom English number-name bar stamped inside the foot of the digit.
	var bar_h: float = box.size.y * 0.23
	var bar_y: float = box.end.y - bar_h - 3.0
	draw_rect(Rect2(box.position.x + 5.0, bar_y, box.size.x - 10.0, bar_h), ink_col)
	_type_centered(_block, NAMES[digit], Rect2(box.position.x + 8.0, bar_y + 4.0, box.size.x - 16.0, bar_h - 8.0), paper_col, 0.88)


func _draw_winning_result(inner: Rect2, symbol_id: String, payout: int) -> void:
	var panel: Rect2 = inner.grow(-10.0)
	var bg_top: Color = NAVY
	var bg_bot: Color = ROYAL_BLUE
	var border_col: Color = GOLD
	var banner_text: String = "INSTANT WINNER!"
	var icon_key: String = "star_medal"
	var lucky_code: String = "777"

	match symbol_id:
		"flag_500":
			bg_top = Color("#0f2559")
			bg_bot = Color("#1b4c9e")
			border_col = GOLD
			banner_text = "GRAND JACKPOT!"
			icon_key = "flag_crest"
			lucky_code = "1776"
		"last_sale_500":
			bg_top = Color("#5a0e22")
			bg_bot = Color("#132e6e")
			border_col = GOLD
			banner_text = "LAST SALE $500!"
			icon_key = "flag_crest"
			lucky_code = "0776"
		"eagle_200":
			bg_top = Color("#144294")
			bg_bot = Color("#2175d4")
			border_col = GOLD
			banner_text = "INSTANT WINNER!"
			icon_key = "bald_eagle"
			lucky_code = "0704"
		"liberty_100":
			bg_top = Color("#8f1422")
			bg_bot = Color("#c82638")
			border_col = GOLD
			banner_text = "INSTANT WINNER!"
			icon_key = "liberty_bell"
			lucky_code = "1976"
		"progressive_100":
			bg_top = Color("#7d1647")
			bg_bot = Color("#b82062")
			border_col = GOLD
			banner_text = "PROGRESSIVE WIN!"
			icon_key = "liberty_bell"
			lucky_code = "1976"
		"star_20":
			bg_top = Color("#166eb8")
			bg_bot = Color("#2ea3e6")
			border_col = YELLOW
			banner_text = "INSTANT WINNER!"
			icon_key = "star_medal"
			lucky_code = "777"
		_:
			bg_top = Color("#b81f2c")
			bg_bot = Color("#df3b44")
			border_col = YELLOW
			banner_text = "INSTANT WINNER!"
			icon_key = "star_medal"
			lucky_code = "300"

	# Vertical gradient patriotic field.
	var bands: int = 24
	for b: int in range(bands):
		var t: float = float(b) / float(bands)
		var y0: float = panel.position.y + panel.size.y * t
		var bh: float = panel.size.y / float(bands) + 1.0
		draw_rect(Rect2(panel.position.x, y0, panel.size.x, bh), bg_top.lerp(bg_bot, t))

	# Subtle sunburst rays centered behind the winning patriotic emblem.
	var emblem_center: Vector2 = Vector2(panel.position.x + panel.size.x * 0.5, panel.position.y + 332.0)
	var ray_count: int = 16
	for k: int in range(ray_count):
		var a0: float = float(k) * TAU / float(ray_count)
		var a1: float = a0 + TAU / float(ray_count * 2)
		var r_len: float = 166.0
		var tri: PackedVector2Array = PackedVector2Array([
			emblem_center,
			emblem_center + Vector2(cos(a0), sin(a0)) * r_len,
			emblem_center + Vector2(cos(a1), sin(a1)) * r_len,
		])
		draw_colored_polygon(tri, Color(1.0, 0.96, 0.72, 0.14))

	# Scattered festive stars in upper corners.
	for sp: Vector2 in [
		Vector2(panel.position.x + 34.0, panel.position.y + 132.0),
		Vector2(panel.end.x - 34.0, panel.position.y + 132.0),
		Vector2(panel.position.x + 42.0, panel.position.y + 492.0),
		Vector2(panel.end.x - 42.0, panel.position.y + 492.0),
	]:
		_draw_star(sp, 14.0, 6.0, Color(1.0, 0.92, 0.45, 0.85))

	# Crisp double gold frame.
	draw_rect(panel, border_col, false, 5.0)
	draw_rect(panel.grow(-7.0), Color(1.0, 1.0, 1.0, 0.55), false, 2.0)

	# Top celebratory banner.
	var top_bar: Rect2 = Rect2(panel.position.x + 12.0, panel.position.y + 16.0, panel.size.x - 24.0, 68.0)
	draw_rect(top_bar, CRIMSON if bg_top.r < 0.4 else NAVY)
	draw_rect(top_bar, border_col, false, 3.0)
	_type_centered(_heavy, banner_text, Rect2(top_bar.position.x + 10.0, top_bar.position.y + 16.0, top_bar.size.x - 20.0, 36.0), Color.WHITE, 0.94, 4)
	_type_centered(_heavy, banner_text, Rect2(top_bar.position.x + 10.0, top_bar.position.y + 16.0, top_bar.size.x - 20.0, 36.0), GOLD, 0.94)

	# Center patriotic emblem sticker artwork.
	var art_box: Rect2 = Rect2(panel.position.x + 24.0, panel.position.y + 148.0, panel.size.x - 48.0, 354.0)
	_draw_icon(icon_key, art_box)

	# Winning lucky number plate tying visually into the 5-number Popp-Opens design.
	var num_bar: Rect2 = Rect2(panel.position.x + 36.0, panel.position.y + 528.0, panel.size.x - 72.0, 72.0)
	draw_rect(num_bar, Color("#f7f8fa"))
	draw_rect(num_bar, NAVY, false, 3.5)
	_draw_star(Vector2(num_bar.position.x + 28.0, num_bar.position.y + 36.0), 15.0, 6.5, CRIMSON)
	_draw_star(Vector2(num_bar.end.x - 28.0, num_bar.position.y + 36.0), 15.0, 6.5, CRIMSON)
	_type_centered(_heavy, lucky_code, Rect2(num_bar.position.x + 52.0, num_bar.position.y + 12.0, num_bar.size.x - 104.0, 48.0), NAVY, 1.05)

	# Bottom bold golden payout slab.
	var pay_bar: Rect2 = Rect2(panel.position.x + 12.0, panel.position.y + 622.0, panel.size.x - 24.0, 178.0)
	draw_rect(pay_bar, YELLOW)
	draw_rect(pay_bar, BLACK, false, 4.0)
	var amt_str: String = "$%d" % payout
	_type_centered(_heavy, amt_str, Rect2(pay_bar.position.x + 14.0, pay_bar.position.y + 14.0, pay_bar.size.x - 28.0, 92.0), Color.WHITE, 0.96, 8)
	_type_centered(_heavy, amt_str, Rect2(pay_bar.position.x + 14.0, pay_bar.position.y + 14.0, pay_bar.size.x - 28.0, 92.0), BLACK, 0.96)
	_type_centered(_block, "ONE NATION, ONE FLAG", Rect2(pay_bar.position.x + 18.0, pay_bar.position.y + 138.0, pay_bar.size.x - 36.0, 26.0), CRIMSON, 0.98)


func _find_tier_by_symbol(symbol_id: String) -> PrizeTier:
	if _theme == null:
		return null
	for tier: PrizeTier in _theme.prize_tiers:
		if tier != null and tier.symbol_id == symbol_id:
			return tier
	return null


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
		push_error("Cannot rasterize One Nation plate SVG")
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# Clean procedural SVG fallbacks in case external PNG sprites are absent.
static func _fallback_svg(icon_key: String) -> String:
	match icon_key:
		"flag_crest":
			return (
				'<g stroke="#141218" stroke-width="7" stroke-linejoin="round">'
				+ '<path d="M40,44 L160,44 L152,132 L100,174 L48,132 Z" fill="#163578"/>'
				+ '<path d="M52,98 L148,98 L144,128 L100,162 L56,128 Z" fill="#cc1a21"/>'
				+ '<polygon points="100,24 114,64 156,64 122,88 134,128 100,104 66,128 78,88 44,64 86,64" fill="#ffd538"/>'
				+ '</g>'
			)
		"bald_eagle":
			return (
				'<g stroke="#141218" stroke-width="7" stroke-linejoin="round">'
				+ '<path d="M22,82 Q60,34 100,72 Q140,34 178,82 Q148,118 100,148 Q52,118 22,82 Z" fill="#5e3b1f"/>'
				+ '<circle cx="100" cy="70" r="30" fill="#ffffff"/>'
				+ '<polygon points="90,74 110,74 100,98" fill="#ffb81c"/>'
				+ '<path d="M72,110 L128,110 L122,158 L100,174 L78,158 Z" fill="#163578"/>'
				+ '</g>'
			)
		"liberty_bell":
			return (
				'<g stroke="#141218" stroke-width="7" stroke-linejoin="round">'
				+ '<rect x="52" y="28" width="96" height="24" rx="6" fill="#7c4622"/>'
				+ '<path d="M70,52 L130,52 L152,150 L48,150 Z" fill="#f0bd3a"/>'
				+ '<path d="M100,90 L92,116 L106,126 L98,150" fill="none" stroke="#141218" stroke-width="5"/>'
				+ '<circle cx="100" cy="162" r="14" fill="#c98c1c"/>'
				+ '</g>'
			)
		_:
			return (
				'<g stroke="#141218" stroke-width="7" stroke-linejoin="round">'
				+ '<polygon points="72,126 52,186 84,174 100,188 100,126" fill="#cc1a21"/>'
				+ '<polygon points="128,126 148,186 116,174 100,188 100,126" fill="#163578"/>'
				+ '<circle cx="100" cy="86" r="60" fill="#163578"/>'
				+ '<circle cx="100" cy="86" r="46" fill="#cc1a21"/>'
				+ '<polygon points="100,46 111,74 142,74 117,92 126,122 100,104 74,122 83,92 58,74 89,74" fill="#ffd538"/>'
				+ '</g>'
			)
