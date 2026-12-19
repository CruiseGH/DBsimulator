class_name PullTabDigits
extends RefCounted

## Shared renderer for authentic upright (0 deg) American pull-tab security digits (0-9).
## Each glyph is constructed in an 80x124 normalized design coordinate space as a thick,
## slightly rounded geometric block contour rasterized from inline SVG (no SVG <text>),
## with crisp MSDF check-digit and English word cutouts rendered in paper color inside
## the solid ink strokes without ever altering the outer silhouette.

const DESIGN_W: float = 80.0
const DESIGN_H: float = 124.0
const SVG_RASTER_SCALE: float = 4.0
const OUTER_CORNER_RADIUS: float = 4.0
const INNER_CORNER_RADIUS: float = 2.0
const DEFAULT_CAP_HEIGHT_RATIO: float = 0.78
const DEFAULT_CAP_MID_RATIO: float = 0.39

static var _digit_textures: Array[ImageTexture] = []
static var _word_font: SystemFont
static var _cap_height_ratio: float = DEFAULT_CAP_HEIGHT_RATIO
static var _cap_mid_ratio: float = DEFAULT_CAP_MID_RATIO
static var _specs: Array[Dictionary] = []


static func draw_digit(
	canvas: CanvasItem,
	digit: int,
	box: Rect2,
	ink_col: Color,
	paper_col: Color,
	bake_scale: float = 1.0,
	base_origin: Vector2 = Vector2.ZERO
) -> void:
	if canvas == null or box.size.x <= 0.0 or box.size.y <= 0.0:
		return
	_ensure_initialized()

	var idx: int = clampi(digit, 0, 9)
	var tex: ImageTexture = _digit_textures[idx]
	var spec: Dictionary = _specs[idx]
	var safe_scale: float = bake_scale if bake_scale > 0.0 else 1.0

	canvas.draw_set_transform(base_origin * safe_scale, 0.0, Vector2(safe_scale, safe_scale))
	if tex != null:
		canvas.draw_texture_rect(tex, box, false, ink_col)

	var mini_center: Vector2 = spec["mini_center"] as Vector2
	var mini_size: Vector2 = spec["mini_size"] as Vector2
	var mini_aspect: float = float(spec["mini_aspect"])
	_draw_embedded_text(
		canvas,
		str(idx),
		box,
		mini_center,
		mini_size.x,
		mini_size.y,
		0.0,
		mini_aspect,
		paper_col,
		safe_scale,
		base_origin
	)

	var word_text: String = str(spec["word"])
	var word_center: Vector2 = spec["word_center"] as Vector2
	var word_size: Vector2 = spec["word_size"] as Vector2
	var word_rot_deg: float = float(spec["word_rot_deg"])
	var word_aspect: float = float(spec["word_aspect"])
	_draw_embedded_text(
		canvas,
		word_text,
		box,
		word_center,
		word_size.x,
		word_size.y,
		deg_to_rad(word_rot_deg),
		word_aspect,
		paper_col,
		safe_scale,
		base_origin
	)

	# Always restore caller canvas transform.
	canvas.draw_set_transform(base_origin * safe_scale, 0.0, Vector2(safe_scale, safe_scale))


static func _ensure_initialized() -> void:
	if _word_font == null:
		var font_names: PackedStringArray = PackedStringArray(["Arial Narrow", "Bahnschrift Condensed", "Impact", "DejaVu Sans"])
		var font: SystemFont = SystemFont.new()
		font.font_names = font_names
		font.font_weight = 800
		font.multichannel_signed_distance_field = true
		font.msdf_pixel_range = 16
		font.msdf_size = 64
		_word_font = font
		_measure_cap_metrics(font_names, 800)

	if _specs.is_empty():
		_specs = _build_specs()

	if _digit_textures.is_empty():
		for i: int in range(10):
			var spec: Dictionary = _specs[i]
			var path_d: String = str(spec["path"])
			_digit_textures.append(_rasterize_digit_svg(path_d))


static func _draw_embedded_text(
	canvas: CanvasItem,
	text: String,
	box: Rect2,
	design_center: Vector2,
	design_max_w: float,
	design_h: float,
	design_rot_rad: float,
	aspect_x: float,
	color: Color,
	bake_scale: float,
	base_origin: Vector2
) -> void:
	var sx_box: float = box.size.x / DESIGN_W
	var sy_box: float = box.size.y / DESIGN_H

	var logical_center: Vector2 = Vector2(
		box.position.x + design_center.x * sx_box,
		box.position.y + design_center.y * sy_box
	)
	var canvas_center: Vector2 = (base_origin + logical_center) * bake_scale

	# Map text-local X (reading direction) and Y (vertical height) through box scale
	# so angled text (such as 7's diagonal stem) stays strictly aligned to the glyph stroke
	# even when box aspect ratio differs slightly from 80:124.
	var dir_x: Vector2 = Vector2(cos(design_rot_rad) * sx_box, sin(design_rot_rad) * sy_box)
	var dir_y: Vector2 = Vector2(-sin(design_rot_rad) * sx_box, cos(design_rot_rad) * sy_box)
	var actual_rot: float = dir_x.angle()
	var axis_len_scale: float = dir_x.length()
	var perp_len_scale: float = dir_y.length()

	var target_w: float = design_max_w * axis_len_scale * bake_scale
	var target_h: float = design_h * perp_len_scale * bake_scale
	var px: int = maxi(24, roundi(target_h * 1.4))

	var span: float = maxf(_word_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, 1.0)
	var cap_h: float = float(px) * _cap_height_ratio
	var mid_y: float = float(px) * _cap_mid_ratio
	var scale_y: float = target_h / maxf(cap_h, 1.0)
	var scale_x: float = scale_y * aspect_x
	if span * scale_x > target_w:
		scale_x = target_w / span

	canvas.draw_set_transform(canvas_center, actual_rot, Vector2(scale_x, scale_y))
	canvas.draw_string(
		_word_font,
		Vector2(-span * 0.5, mid_y),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		px,
		color
	)


static func _measure_cap_metrics(font_names: PackedStringArray, weight: int) -> void:
	var probe: SystemFont = SystemFont.new()
	probe.font_names = font_names
	probe.font_weight = weight
	probe.multichannel_signed_distance_field = false
	var rids: Array[RID] = probe.get_rids()
	if rids.is_empty():
		return
	var ts: TextServer = TextServerManager.get_primary_interface()
	if ts == null:
		return
	var probe_px: int = 64
	var rid: RID = rids[0]
	var glyph_idx: int = ts.font_get_glyph_index(rid, probe_px, "H".unicode_at(0), 0)
	if glyph_idx == 0:
		return
	var glyph_size: Vector2 = ts.font_get_glyph_size(rid, Vector2i(probe_px, 0), glyph_idx)
	var glyph_offset: Vector2 = ts.font_get_glyph_offset(rid, Vector2i(probe_px, 0), glyph_idx)
	if glyph_size.y > 4.0:
		_cap_height_ratio = clampf(glyph_size.y / float(probe_px), 0.55, 0.95)
		_cap_mid_ratio = clampf(-(glyph_offset.y + glyph_size.y * 0.5) / float(probe_px), 0.25, 0.55)


static func _rasterize_digit_svg(path_d: String) -> ImageTexture:
	var svg: String = (
		'<svg xmlns="http://www.w3.org/2000/svg" width="80" height="124" viewBox="0 0 80 124">'
		+ '<path d="%s" fill="#ffffff" fill-rule="evenodd"/>' % path_d
		+ '</svg>'
	)
	var img: Image = Image.new()
	var err: Error = img.load_svg_from_string(svg, SVG_RASTER_SCALE)
	if err != OK:
		push_error("PullTabDigits: failed to rasterize digit SVG (err=%d)" % err)
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _rounded_polygon_path(
	pts: PackedVector2Array,
	outer_r: float,
	inner_r: float,
	is_hole: bool = false
) -> String:
	var n: int = pts.size()
	if n < 3:
		return ""
	var winding: float = 0.0
	for i: int in range(n):
		var p0: Vector2 = pts[i]
		var p1: Vector2 = pts[(i + 1) % n]
		winding += p0.x * p1.y - p1.x * p0.y
	var is_cw: bool = winding >= 0.0

	var parts: PackedStringArray = PackedStringArray()
	for i: int in range(n):
		var prev_pt: Vector2 = pts[(i - 1 + n) % n]
		var curr_pt: Vector2 = pts[i]
		var next_pt: Vector2 = pts[(i + 1) % n]

		var v_in: Vector2 = curr_pt - prev_pt
		var v_out: Vector2 = next_pt - curr_pt
		var len_in: float = v_in.length()
		var len_out: float = v_out.length()
		if len_in < 0.001 or len_out < 0.001:
			continue

		var d_in: Vector2 = v_in / len_in
		var d_out: Vector2 = v_out / len_out
		var cross: float = d_in.x * d_out.y - d_in.y * d_out.x
		var is_convex: bool = (cross >= 0.0) if is_cw else (cross <= 0.0)
		var radius: float = inner_r if (is_hole or not is_convex) else outer_r

		var cos_interior: float = clampf((-d_in).dot(d_out), -0.999, 0.999)
		var interior_angle: float = acos(cos_interior)
		var half_tan: float = tan(interior_angle * 0.5)
		var setback: float = radius / maxf(half_tan, 0.15)
		setback = minf(setback, radius * 2.2)
		setback = minf(setback, minf(len_in, len_out) * 0.42)

		var start_pt: Vector2 = curr_pt - d_in * setback
		var end_pt: Vector2 = curr_pt + d_out * setback
		if parts.is_empty():
			parts.append("M%.2f %.2f" % [start_pt.x, start_pt.y])
		else:
			parts.append("L%.2f %.2f" % [start_pt.x, start_pt.y])
		parts.append("Q%.2f %.2f %.2f %.2f" % [curr_pt.x, curr_pt.y, end_pt.x, end_pt.y])

	parts.append("Z")
	return " ".join(parts)


static func _rect_pts(x0: float, y0: float, x1: float, y1: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(x0, y0),
		Vector2(x1, y0),
		Vector2(x1, y1),
		Vector2(x0, y1),
	])


static func _build_specs() -> Array[Dictionary]:
	# Digit 0: chunky vertical rounded-block frame with narrow central counter.
	var p0: String = (
		_rounded_polygon_path(_rect_pts(2.0, 1.0, 78.0, 122.5), OUTER_CORNER_RADIUS, INNER_CORNER_RADIUS, false)
		+ " "
		+ _rounded_polygon_path(_rect_pts(30.0, 28.0, 50.0, 94.5), OUTER_CORNER_RADIUS, INNER_CORNER_RADIUS, true)
	)

	# Digit 1: thick top-left flag, wide vertical stem (x=27..57, w=30), flat thick serif base.
	var p1: String = _rounded_polygon_path(PackedVector2Array([
		Vector2(25.0, 1.0),
		Vector2(57.0, 1.0),
		Vector2(57.0, 96.0),
		Vector2(74.0, 96.0),
		Vector2(74.0, 122.5),
		Vector2(6.0, 122.5),
		Vector2(6.0, 96.0),
		Vector2(27.0, 96.0),
		Vector2(27.0, 36.0),
		Vector2(9.0, 36.0),
		Vector2(9.0, 16.0),
	]), OUTER_CORNER_RADIUS, INNER_CORNER_RADIUS, false)

	# Digit 2: chunky top bar with slight left downward hook, thick diagonal waist, chunky base.
	var p2: String = _rounded_polygon_path(PackedVector2Array([
		Vector2(2.0, 1.0),
		Vector2(78.0, 1.0),
		Vector2(78.0, 56.0),
		Vector2(36.0, 95.0),
		Vector2(78.0, 95.0),
		Vector2(78.0, 122.5),
		Vector2(2.0, 122.5),
		Vector2(2.0, 86.0),
		Vector2(49.0, 44.0),
		Vector2(49.0, 29.0),
		Vector2(31.0, 29.0),
		Vector2(31.0, 41.0),
		Vector2(2.0, 41.0),
	]), OUTER_CORNER_RADIUS, INNER_CORNER_RADIUS, false)

	# Digit 3: thick top/middle/bottom bars, thick right vertical spine, two compact left notches.
	var p3: String = _rounded_polygon_path(PackedVector2Array([
		Vector2(2.0, 1.0),
		Vector2(78.0, 1.0),
		Vector2(78.0, 53.0),
		Vector2(74.5, 61.5),
		Vector2(78.0, 70.0),
		Vector2(78.0, 122.5),
		Vector2(2.0, 122.5),
		Vector2(2.0, 95.0),
		Vector2(49.0, 95.0),
		Vector2(49.0, 75.0),
		Vector2(18.0, 75.0),
		Vector2(18.0, 48.0),
		Vector2(49.0, 48.0),
		Vector2(49.0, 29.0),
		Vector2(2.0, 29.0),
	]), OUTER_CORNER_RADIUS, INNER_CORNER_RADIUS, false)

	# Digit 4: diagonal left arm, compact inner triangle, full-width lower-middle crossbar,
	# right vertical leg extending naturally below with no added base bar.
	var p4: String = (
		_rounded_polygon_path(PackedVector2Array([
			Vector2(35.0, 1.0),
			Vector2(70.0, 1.0),
			Vector2(70.0, 68.0),
			Vector2(78.0, 68.0),
			Vector2(78.0, 97.0),
			Vector2(70.0, 97.0),
			Vector2(70.0, 122.5),
			Vector2(43.0, 122.5),
			Vector2(43.0, 97.0),
			Vector2(2.0, 97.0),
			Vector2(2.0, 68.0),
		]), OUTER_CORNER_RADIUS, INNER_CORNER_RADIUS, false)
		+ " "
		+ _rounded_polygon_path(PackedVector2Array([
			Vector2(43.0, 33.0),
			Vector2(43.0, 68.0),
			Vector2(26.0, 68.0),
		]), OUTER_CORNER_RADIUS, INNER_CORNER_RADIUS, true)
	)

	# Digit 5: thick top bar, short upper-left neck, chunky lower block with compact left opening.
	var p5: String = _rounded_polygon_path(PackedVector2Array([
		Vector2(2.0, 1.0),
		Vector2(76.0, 1.0),
		Vector2(76.0, 28.0),
		Vector2(31.0, 28.0),
		Vector2(31.0, 46.0),
		Vector2(78.0, 46.0),
		Vector2(78.0, 122.5),
		Vector2(2.0, 122.5),
		Vector2(2.0, 94.0),
		Vector2(49.0, 94.0),
		Vector2(49.0, 73.0),
		Vector2(2.0, 73.0),
	]), OUTER_CORNER_RADIUS, INNER_CORNER_RADIUS, false)

	# Digit 6: thick top bar, thick continuous left spine, chunky lower loop with compact counter.
	var p6: String = (
		_rounded_polygon_path(PackedVector2Array([
			Vector2(2.0, 1.0),
			Vector2(78.0, 1.0),
			Vector2(78.0, 28.0),
			Vector2(31.0, 28.0),
			Vector2(31.0, 46.0),
			Vector2(78.0, 46.0),
			Vector2(78.0, 122.5),
			Vector2(2.0, 122.5),
		]), OUTER_CORNER_RADIUS, INNER_CORNER_RADIUS, false)
		+ " "
		+ _rounded_polygon_path(_rect_pts(31.0, 72.0, 50.0, 94.0), OUTER_CORNER_RADIUS, INNER_CORNER_RADIUS, true)
	)

	# Digit 7: thick top bar + thick diagonal stem (-70.5 deg, normal width ~31), clean bottom cut.
	var p7: String = _rounded_polygon_path(PackedVector2Array([
		Vector2(2.0, 1.0),
		Vector2(78.0, 1.0),
		Vector2(78.0, 24.0),
		Vector2(43.0, 122.5),
		Vector2(10.0, 122.5),
		Vector2(43.0, 30.0),
		Vector2(2.0, 30.0),
	]), OUTER_CORNER_RADIUS, INNER_CORNER_RADIUS, false)

	# Digit 8: chunky outer block with subtle waist pinch and two stacked compact counters.
	var p8: String = (
		_rounded_polygon_path(PackedVector2Array([
			Vector2(2.0, 1.0),
			Vector2(78.0, 1.0),
			Vector2(78.0, 52.0),
			Vector2(75.0, 60.0),
			Vector2(78.0, 68.0),
			Vector2(78.0, 122.5),
			Vector2(2.0, 122.5),
			Vector2(2.0, 68.0),
			Vector2(5.0, 60.0),
			Vector2(2.0, 52.0),
		]), OUTER_CORNER_RADIUS, INNER_CORNER_RADIUS, false)
		+ " "
		+ _rounded_polygon_path(_rect_pts(31.0, 28.0, 49.0, 48.0), OUTER_CORNER_RADIUS, INNER_CORNER_RADIUS, true)
		+ " "
		+ _rounded_polygon_path(_rect_pts(30.0, 72.0, 50.0, 94.0), OUTER_CORNER_RADIUS, INNER_CORNER_RADIUS, true)
	)

	# Digit 9: chunky upper loop with compact counter, thick continuous right spine, chunky base.
	var p9: String = (
		_rounded_polygon_path(PackedVector2Array([
			Vector2(2.0, 1.0),
			Vector2(78.0, 1.0),
			Vector2(78.0, 122.5),
			Vector2(2.0, 122.5),
			Vector2(2.0, 95.0),
			Vector2(49.0, 95.0),
			Vector2(49.0, 76.0),
			Vector2(2.0, 76.0),
		]), OUTER_CORNER_RADIUS, INNER_CORNER_RADIUS, false)
		+ " "
		+ _rounded_polygon_path(_rect_pts(30.0, 28.0, 49.0, 50.0), OUTER_CORNER_RADIUS, INNER_CORNER_RADIUS, true)
	)

	return [
		{
			"path": p0,
			"mini_center": Vector2(63.0, 14.5),
			"mini_size": Vector2(14.0, 15.5),
			"mini_aspect": 0.90,
			"word": "ZERO",
			"word_center": Vector2(40.0, 108.5),
			"word_size": Vector2(62.0, 16.0),
			"word_rot_deg": 0.0,
			"word_aspect": 0.94,
		},
		{
			"path": p1,
			"mini_center": Vector2(45.0, 14.5),
			"mini_size": Vector2(13.0, 15.5),
			"mini_aspect": 0.90,
			"word": "ONE",
			"word_center": Vector2(42.0, 66.0),
			"word_size": Vector2(56.0, 16.5),
			"word_rot_deg": -90.0,
			"word_aspect": 0.96,
		},
		{
			"path": p2,
			"mini_center": Vector2(18.5, 15.0),
			"mini_size": Vector2(14.0, 15.5),
			"mini_aspect": 0.90,
			"word": "TWO",
			"word_center": Vector2(40.0, 108.5),
			"word_size": Vector2(62.0, 16.0),
			"word_rot_deg": 0.0,
			"word_aspect": 0.96,
		},
		{
			"path": p3,
			"mini_center": Vector2(63.0, 15.0),
			"mini_size": Vector2(14.0, 15.5),
			"mini_aspect": 0.90,
			"word": "THREE",
			"word_center": Vector2(40.0, 108.5),
			"word_size": Vector2(63.0, 15.5),
			"word_rot_deg": 0.0,
			"word_aspect": 0.86,
		},
		{
			"path": p4,
			"mini_center": Vector2(56.5, 14.5),
			"mini_size": Vector2(13.5, 15.5),
			"mini_aspect": 0.90,
			"word": "FOUR",
			"word_center": Vector2(40.0, 82.5),
			"word_size": Vector2(62.0, 16.0),
			"word_rot_deg": 0.0,
			"word_aspect": 0.94,
		},
		{
			"path": p5,
			"mini_center": Vector2(19.0, 15.0),
			"mini_size": Vector2(14.0, 15.5),
			"mini_aspect": 0.90,
			"word": "FIVE",
			"word_center": Vector2(40.0, 108.0),
			"word_size": Vector2(62.0, 16.0),
			"word_rot_deg": 0.0,
			"word_aspect": 0.94,
		},
		{
			"path": p6,
			"mini_center": Vector2(62.0, 14.5),
			"mini_size": Vector2(14.0, 15.5),
			"mini_aspect": 0.90,
			"word": "SIX",
			"word_center": Vector2(40.5, 108.0),
			"word_size": Vector2(58.0, 16.0),
			"word_rot_deg": 0.0,
			"word_aspect": 0.98,
		},
		{
			"path": p7,
			"mini_center": Vector2(18.0, 15.5),
			"mini_size": Vector2(14.0, 15.5),
			"mini_aspect": 0.90,
			"word": "SEVEN",
			"word_center": Vector2(43.0, 76.0),
			"word_size": Vector2(66.0, 15.5),
			"word_rot_deg": -70.5,
			"word_aspect": 0.88,
		},
		{
			"path": p8,
			"mini_center": Vector2(63.0, 14.5),
			"mini_size": Vector2(14.0, 15.5),
			"mini_aspect": 0.90,
			"word": "EIGHT",
			"word_center": Vector2(40.0, 108.0),
			"word_size": Vector2(63.0, 15.5),
			"word_rot_deg": 0.0,
			"word_aspect": 0.86,
		},
		{
			"path": p9,
			"mini_center": Vector2(63.0, 14.5),
			"mini_size": Vector2(14.0, 15.5),
			"mini_aspect": 0.90,
			"word": "NINE",
			"word_center": Vector2(40.0, 108.5),
			"word_size": Vector2(62.0, 16.0),
			"word_rot_deg": 0.0,
			"word_aspect": 0.94,
		},
	]
