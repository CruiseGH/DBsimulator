extends Control
class_name ScratchCardPrint

## 高面额刮刮乐程序化高清印刷画板（一次性 SubViewport 烘焙后即刻释放，零常驻内存开销）：
## 支持 3 种画板模式：
## - Plate.BASE：刮开后露出的高清底面印刷（豪华边框、中奖号码、我的号码与奖金、BONUS、乘数区）
## - Plate.FOIL：覆盖在刮奖区上的金属银箔/金箔涂层纹理（带拉丝纹与暗纹刮奖提示）
## - Plate.COVER：中槽售票柜 3 列大尺寸展窗样本封面

enum Plate { BASE, FOIL, COVER }

const CARD_TEX_W: int = 512
const CARD_TEX_H: int = 768
const COVER_TEX_W: int = 512
const COVER_TEX_H: int = 704

const FONT_NAMES: Array[String] = [
	"Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Segoe UI", "Arial"
]

var _plate: Plate = Plate.BASE
var _card: ScratchCardData
var _theme: ScratchThemes.ScratchThemeData
var _bold_font: SystemFont
var _reg_font: SystemFont


func _init(
	plate: Plate = Plate.BASE,
	card: ScratchCardData = null,
	theme: ScratchThemes.ScratchThemeData = null
) -> void:
	_plate = plate
	_card = card
	_theme = theme if theme != null else ScratchThemes.create_emerald_luck()
	_bold_font = SystemFont.new()
	_bold_font.font_names = PackedStringArray(FONT_NAMES)
	_bold_font.font_weight = 800
	_reg_font = SystemFont.new()
	_reg_font.font_names = PackedStringArray(FONT_NAMES)
	_reg_font.font_weight = 600


## 返回指定主题下所有逻辑刮区的归一化 UV 矩形与元数据（与 BASE/FOIL 印刷像素完全 1:1 对齐）。
static func get_zones_for_theme(theme: ScratchThemes.ScratchThemeData) -> Array[Dictionary]:
	var zones: Array[Dictionary] = []
	var w: float = float(CARD_TEX_W)
	var h: float = float(CARD_TEX_H)

	# 0) 顶部中奖号码区
	var win_px: Rect2 = Rect2(36.0, 192.0, 440.0, 74.0)
	zones.append({
		"id": "winning",
		"kind": "winning",
		"spot_index": -1,
		"px_rect": win_px,
		"uv_rect": Rect2(win_px.position.x / w, win_px.position.y / h, win_px.size.x / w, win_px.size.y / h),
		"label": "中奖号码 · WINNING #",
	})

	# 1) 中部我的号码格
	var cols: int = 3
	var rows: int = 2
	var grid_top: float = 310.0
	var grid_bottom: float = 648.0
	if theme.theme_id == ScratchThemes.ID_GOLD_MULTIPLIER:
		cols = 4
		rows = 2
		grid_top = 304.0
		grid_bottom = 556.0
	elif theme.theme_id == ScratchThemes.ID_BLACK_DIAMOND_VIP:
		cols = 5
		rows = 2
		grid_top = 302.0
		grid_bottom = 552.0

	var pad_x: float = 36.0
	var gap_x: float = 12.0 if cols <= 3 else (10.0 if cols == 4 else 8.0)
	var gap_y: float = 14.0 if rows == 2 else 10.0
	var cell_w: float = (w - pad_x * 2.0 - gap_x * float(cols - 1)) / float(cols)
	var cell_h: float = (grid_bottom - grid_top - gap_y * float(rows - 1)) / float(rows)

	var spot_count: int = theme.player_spot_count
	for idx: int in range(spot_count):
		var r: int = idx / cols
		var c: int = idx % cols
		var px: Rect2 = Rect2(
			pad_x + float(c) * (cell_w + gap_x),
			grid_top + float(r) * (cell_h + gap_y),
			cell_w,
			cell_h
		)
		zones.append({
			"id": "spot_%d" % idx,
			"kind": "spot",
			"spot_index": idx,
			"px_rect": px,
			"uv_rect": Rect2(px.position.x / w, px.position.y / h, px.size.x / w, px.size.y / h),
			"label": "$$$",
		})

	# 2) 底部特权区：BONUS 速赢区 / 乘数区
	if theme.has_bonus_zone and theme.has_multiplier_zone:
		var bonus_px: Rect2 = Rect2(36.0, 586.0, 210.0, 96.0)
		zones.append({
			"id": "bonus",
			"kind": "bonus",
			"spot_index": -1,
			"px_rect": bonus_px,
			"uv_rect": Rect2(bonus_px.position.x / w, bonus_px.position.y / h, bonus_px.size.x / w, bonus_px.size.y / h),
			"label": "BONUS 速赢",
		})
		var mult_px: Rect2 = Rect2(266.0, 586.0, 210.0, 96.0)
		zones.append({
			"id": "multiplier",
			"kind": "multiplier",
			"spot_index": -1,
			"px_rect": mult_px,
			"uv_rect": Rect2(mult_px.position.x / w, mult_px.position.y / h, mult_px.size.x / w, mult_px.size.y / h),
			"label": "倍增 1X~10X",
		})
	elif theme.has_multiplier_zone:
		var mult_wide: Rect2 = Rect2(96.0, 590.0, 320.0, 92.0)
		zones.append({
			"id": "multiplier",
			"kind": "multiplier",
			"spot_index": -1,
			"px_rect": mult_wide,
			"uv_rect": Rect2(mult_wide.position.x / w, mult_wide.position.y / h, mult_wide.size.x / w, mult_wide.size.y / h),
			"label": "乘数倍增 1X / 2X / 5X",
		})
	elif theme.has_bonus_zone:
		var bonus_wide: Rect2 = Rect2(96.0, 590.0, 320.0, 92.0)
		zones.append({
			"id": "bonus",
			"kind": "bonus",
			"spot_index": -1,
			"px_rect": bonus_wide,
			"uv_rect": Rect2(bonus_wide.position.x / w, bonus_wide.position.y / h, bonus_wide.size.x / w, bonus_wide.size.y / h),
			"label": "BONUS 速赢",
		})

	return zones


## 静态备用纹理（无头测试或异步烘焙完成前的首帧占位，无 GPU 依赖）。
static func create_fallback_texture(theme: ScratchThemes.ScratchThemeData, plate: Plate) -> ImageTexture:
	var img: Image = Image.create(64, 96, false, Image.FORMAT_RGB8)
	if plate == Plate.FOIL:
		img.fill(theme.foil_color)
	else:
		img.fill(theme.primary_color.darkened(0.45))
		img.fill_rect(Rect2i(4, 4, 56, 18), theme.accent_color)
		img.fill_rect(Rect2i(6, 28, 52, 58), Color("#f6f2e8"))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _draw() -> void:
	match _plate:
		Plate.BASE:
			_draw_base_card()
		Plate.FOIL:
			_draw_foil_overlay()
		Plate.COVER:
			_draw_machine_cover()


func _draw_base_card() -> void:
	var sx: float = size.x / float(CARD_TEX_W)
	var sy: float = size.y / float(CARD_TEX_H)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(sx, sy))

	var w: float = float(CARD_TEX_W)
	var h: float = float(CARD_TEX_H)
	var p_col: Color = _theme.primary_color
	var a_col: Color = _theme.accent_color
	var is_black_vip: bool = _theme.theme_id == ScratchThemes.ID_BLACK_DIAMOND_VIP
	var is_gold: bool = _theme.theme_id == ScratchThemes.ID_GOLD_MULTIPLIER

	# 1) 豪华金属底纸与斜纹装饰底纹
	var bg_dark: Color = Color("#0c0f16") if is_black_vip else (Color("#3b2608") if is_gold else Color("#072a1e"))
	var bg_mid: Color = Color("#181e2c") if is_black_vip else (Color("#69440c") if is_gold else Color("#0d4f38"))
	draw_rect(Rect2(0.0, 0.0, w, h), bg_dark, true)
	draw_rect(Rect2(10.0, 10.0, w - 20.0, h - 20.0), bg_mid, true)

	# 细斜条纹暗底纹
	var stripe_col: Color = Color(a_col.r, a_col.g, a_col.b, 0.07)
	for i: int in range(-12, 26):
		var x0: float = float(i) * 34.0
		draw_line(Vector2(x0, 12.0), Vector2(x0 + 240.0, h - 12.0), stripe_col, 6.0)

	# 外框双层烫金线与四角菱形纹饰
	draw_rect(Rect2(10.0, 10.0, w - 20.0, h - 20.0), a_col, false, 6.0)
	draw_rect(Rect2(18.0, 18.0, w - 36.0, h - 36.0), Color(a_col.r, a_col.g, a_col.b, 0.55), false, 2.0)
	for corner: Vector2 in [Vector2(26, 26), Vector2(w - 26, 26), Vector2(26, h - 26), Vector2(w - 26, h - 26)]:
		_draw_diamond(corner, 8.0, a_col)

	# 2) 顶部豪华标题横幅
	var header_rect: Rect2 = Rect2(26.0, 26.0, w - 52.0, 122.0)
	draw_rect(header_rect, p_col.darkened(0.35) if not is_black_vip else Color("#121622"), true)
	draw_rect(header_rect, a_col, false, 4.0)

	# 左侧标题与最高头奖徽标
	draw_string(_bold_font, Vector2(42.0, 78.0), _theme.display_name, HORIZONTAL_ALIGNMENT_LEFT, 310.0, 44, Color("#fff8e0"))
	draw_string(_reg_font, Vector2(44.0, 106.0), _theme.subtitle, HORIZONTAL_ALIGNMENT_LEFT, 300.0, 18, a_col)
	draw_string(
		_bold_font,
		Vector2(44.0, 136.0),
		"最高头奖  $%s" % _format_int(_theme.top_prize),
		HORIZONTAL_ALIGNMENT_LEFT,
		310.0,
		22,
		Color("#7cffb8") if not is_gold else Color("#ffe894")
	)

	# 右侧高额面额鎏金徽章
	var badge: Rect2 = Rect2(w - 138.0, 38.0, 100.0, 98.0)
	draw_rect(badge, Color("#15111c"), true)
	draw_rect(badge, a_col, false, 4.0)
	draw_rect(Rect2(badge.position + Vector2(5, 5), badge.size - Vector2(10, 10)), Color(a_col.r, a_col.g, a_col.b, 0.35), false, 1.5)
	draw_string(_bold_font, Vector2(badge.position.x, badge.position.y + 62.0), "$%d" % _theme.price, HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 46, a_col)
	draw_string(_reg_font, Vector2(badge.position.x, badge.position.y + 86.0), "HIGH LIMIT", HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 13, Color("#e8edf8"))

	# 3) 分区小标题条
	draw_string(_bold_font, Vector2(36.0, 182.0), "★ 中奖号码 · WINNING NUMBERS", HORIZONTAL_ALIGNMENT_LEFT, 440.0, 20, a_col)
	draw_string(_bold_font, Vector2(36.0, 294.0), "◆ 我的号码 · YOUR NUMBERS（号码一致即赢格内奖金）", HORIZONTAL_ALIGNMENT_LEFT, 440.0, 18, Color("#e8f4ee"))

	# 4) 各刮奖区底面真实内容
	var zones: Array[Dictionary] = get_zones_for_theme(_theme)
	for z: Dictionary in zones:
		var kind: String = str(z.get("kind", ""))
		var r: Rect2 = z.get("px_rect", Rect2()) as Rect2
		if kind == "winning":
			_draw_winning_numbers_base(r, a_col)
		elif kind == "spot":
			var s_idx: int = int(z.get("spot_index", -1))
			_draw_player_spot_base(r, s_idx, a_col)
		elif kind == "bonus":
			_draw_bonus_zone_base(r, a_col)
		elif kind == "multiplier":
			_draw_multiplier_zone_base(r, a_col)

	# 5) 底部规则与票号信息条
	var footer: Rect2 = Rect2(26.0, 704.0, w - 52.0, 42.0)
	draw_rect(footer, Color(0.04, 0.05, 0.08, 0.92), true)
	draw_rect(footer, Color(a_col.r, a_col.g, a_col.b, 0.65), false, 2.0)
	var uid_val: int = _card.card_uid if _card != null else 0
	var footer_text: String = "刮开涂层核对号码  ·  NO. %06d" % uid_val
	draw_string(_reg_font, Vector2(footer.position.x, footer.position.y + 28.0), footer_text, HORIZONTAL_ALIGNMENT_CENTER, footer.size.x, 19, Color("#e9dfbf"))


func _draw_winning_numbers_base(rect: Rect2, accent: Color) -> void:
	draw_rect(rect, Color("#faf4e3"), true)
	draw_rect(rect, accent, false, 3.5)
	var nums: Array[int] = _card.winning_numbers if _card != null else [7, 24]
	var count: int = maxi(1, nums.size())
	var step_x: float = rect.size.x / float(count)
	for i: int in range(count):
		var cx: float = rect.position.x + step_x * (float(i) + 0.5)
		var cy: float = rect.position.y + rect.size.y * 0.5
		draw_circle(Vector2(cx, cy), 29.0, Color("#18222a"))
		draw_arc(Vector2(cx, cy), 29.0, 0.0, TAU, 32, accent, 3.0, true)
		var num_str: String = "%02d" % nums[i]
		draw_string(_bold_font, Vector2(cx - 32.0, cy + 12.0), num_str, HORIZONTAL_ALIGNMENT_CENTER, 64.0, 34, Color("#ffe885"))


func _draw_player_spot_base(rect: Rect2, spot_index: int, accent: Color) -> void:
	var spot: Dictionary = {}
	if _card != null and spot_index >= 0 and spot_index < _card.player_spots.size():
		spot = _card.player_spots[spot_index]
	var num: int = int(spot.get("number", 0))
	var prize: int = int(spot.get("prize", 0))
	var is_match: bool = bool(spot.get("is_match", false))

	var bg: Color = Color("#fff7d6") if is_match else Color("#f4efe4")
	var border: Color = Color("#e8a618") if is_match else Color("#7a7262")
	draw_rect(rect, bg, true)
	draw_rect(rect, border, false, 3.5 if is_match else 2.2)

	if is_match:
		draw_rect(Rect2(rect.position + Vector2(4, 4), rect.size - Vector2(8, 8)), Color(accent.r, accent.g, accent.b, 0.45), false, 2.0)

	var compact: bool = rect.size.x < 92.0
	var num_font_size: int = 34 if compact else (40 if rect.size.x < 120.0 else 48)
	var prize_font_size: int = 19 if compact else (22 if rect.size.x < 120.0 else 26)
	var num_y: float = rect.position.y + rect.size.y * 0.48
	var prize_y: float = rect.position.y + rect.size.y * 0.84

	var num_col: Color = Color("#0c6b3f") if is_match else Color("#1c202c")
	var prize_col: Color = Color("#b86b00") if is_match else Color("#5e564a")
	draw_string(_bold_font, Vector2(rect.position.x, num_y), "%02d" % num, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, num_font_size, num_col)
	draw_line(
		Vector2(rect.position.x + 10.0, rect.position.y + rect.size.y * 0.60),
		Vector2(rect.end.x - 10.0, rect.position.y + rect.size.y * 0.60),
		Color(0.25, 0.22, 0.18, 0.25),
		1.5
	)
	draw_string(_bold_font, Vector2(rect.position.x, prize_y), "$%s" % _format_int(prize), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, prize_font_size, prize_col)


func _draw_bonus_zone_base(rect: Rect2, accent: Color) -> void:
	var bonus_val: int = _card.bonus_prize if _card != null else 0
	var won: bool = bonus_val > 0
	draw_rect(rect, Color("#fff5cc") if won else Color("#efeae0"), true)
	draw_rect(rect, Color("#e8a618") if won else accent, false, 3.5)
	draw_string(_bold_font, Vector2(rect.position.x, rect.position.y + 26.0), "★ BONUS 速赢区", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 18, Color("#8a4f00") if won else Color("#4a453e"))
	var text_val: String = "+$%s" % _format_int(bonus_val) if won else "未中 · $0"
	draw_string(_bold_font, Vector2(rect.position.x, rect.position.y + 72.0), text_val, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 34 if won else 28, Color("#0d7a42") if won else Color("#7d766b"))


func _draw_multiplier_zone_base(rect: Rect2, accent: Color) -> void:
	var mult_val: int = _card.multiplier_value if _card != null else 1
	var boosted: bool = mult_val > 1
	draw_rect(rect, Color("#1a1326") if boosted else Color("#efeae0"), true)
	draw_rect(rect, accent, false, 4.0 if boosted else 3.0)
	draw_string(_bold_font, Vector2(rect.position.x, rect.position.y + 26.0), "⚡ 奖金乘数区", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 18, accent if boosted else Color("#4a453e"))
	var mult_str: String = "%dX" % mult_val
	draw_string(_bold_font, Vector2(rect.position.x, rect.position.y + 74.0), mult_str, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 42, Color("#ffe45e") if boosted else Color("#3c3832"))


func _draw_foil_overlay() -> void:
	var sx: float = size.x / float(CARD_TEX_W)
	var sy: float = size.y / float(CARD_TEX_H)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(sx, sy))

	var w: float = float(CARD_TEX_W)
	var h: float = float(CARD_TEX_H)
	var base: Color = _theme.foil_color
	draw_rect(Rect2(0.0, 0.0, w, h), base, true)

	# 细密斜向金属拉丝条纹
	var hi: Color = base.lightened(0.14)
	var lo: Color = base.darkened(0.12)
	for i: int in range(-16, 40):
		var x0: float = float(i) * 22.0
		draw_line(Vector2(x0, 0.0), Vector2(x0 + 280.0, h), hi, 3.0)
		draw_line(Vector2(x0 + 8.0, 0.0), Vector2(x0 + 288.0, h), lo, 2.0)

	# 每个刮区压印防伪边框与刮奖暗纹符号
	var zones: Array[Dictionary] = get_zones_for_theme(_theme)
	var emboss_col: Color = base.darkened(0.36)
	var symbol_col: Color = base.darkened(0.42)
	for z: Dictionary in zones:
		var r: Rect2 = z.get("px_rect", Rect2()) as Rect2
		var kind: String = str(z.get("kind", ""))
		draw_rect(Rect2(r.position + Vector2(3, 3), r.size - Vector2(6, 6)), emboss_col, false, 2.5)
		if kind == "winning":
			draw_string(_bold_font, Vector2(r.position.x, r.position.y + r.size.y * 0.64), "★ 刮开中奖号码 ★", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 26, symbol_col)
		elif kind == "spot":
			var glyph: String = "$" if r.size.x < 92.0 else "$$$"
			draw_string(_bold_font, Vector2(r.position.x, r.position.y + r.size.y * 0.48), "?", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 34 if r.size.x < 92.0 else 44, symbol_col)
			draw_string(_reg_font, Vector2(r.position.x, r.position.y + r.size.y * 0.78), glyph, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 18, emboss_col)
		elif kind == "bonus":
			draw_string(_bold_font, Vector2(r.position.x, r.position.y + r.size.y * 0.46), "BONUS", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 26, symbol_col)
			draw_string(_reg_font, Vector2(r.position.x, r.position.y + r.size.y * 0.76), "速赢刮区", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 17, emboss_col)
		elif kind == "multiplier":
			draw_string(_bold_font, Vector2(r.position.x, r.position.y + r.size.y * 0.46), "MULTIPLIER", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 22, symbol_col)
			draw_string(_reg_font, Vector2(r.position.x, r.position.y + r.size.y * 0.76), "最高 %dX 倍增" % _theme.multiplier_options[_theme.multiplier_options.size() - 1], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 17, emboss_col)


func _draw_machine_cover() -> void:
	var sx: float = size.x / float(COVER_TEX_W)
	var sy: float = size.y / float(COVER_TEX_H)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(sx, sy))

	var w: float = float(COVER_TEX_W)
	var h: float = float(COVER_TEX_H)
	var p: Color = _theme.primary_color
	var a: Color = _theme.accent_color
	var is_black: bool = _theme.theme_id == ScratchThemes.ID_BLACK_DIAMOND_VIP

	draw_rect(Rect2(0, 0, w, h), Color("#0c1018") if is_black else p.darkened(0.50), true)
	draw_rect(Rect2(14, 14, w - 28, h - 28), Color("#151a26") if is_black else p.darkened(0.24), true)
	draw_rect(Rect2(14, 14, w - 28, h - 28), a, false, 7.0)
	draw_rect(Rect2(24, 24, w - 48, h - 48), Color(a.r, a.g, a.b, 0.50), false, 2.5)

	# 光芒底纹
	var center: Vector2 = Vector2(w * 0.5, 310.0)
	for i: int in range(16):
		var ang: float = TAU * float(i) / 16.0
		var p1: Vector2 = center + Vector2(cos(ang), sin(ang)) * 34.0
		var p2: Vector2 = center + Vector2(cos(ang), sin(ang)) * 210.0
		draw_line(p1, p2, Color(a.r, a.g, a.b, 0.14), 8.0)

	# 顶部高额面额标签
	draw_rect(Rect2(38, 42, w - 76, 86), Color("#11131d"), true)
	draw_rect(Rect2(38, 42, w - 76, 86), a, false, 4.0)
	draw_string(_bold_font, Vector2(38, 102), _theme.display_name, HORIZONTAL_ALIGNMENT_CENTER, w - 76, 48, Color("#fff7db"))

	# 中央超大面额与钻石/星徽
	draw_circle(center, 118.0, Color("#111622"))
	draw_arc(center, 118.0, 0.0, TAU, 48, a, 7.0, true)
	draw_arc(center, 104.0, 0.0, TAU, 48, Color(a.r, a.g, a.b, 0.45), 2.5, true)
	draw_string(_bold_font, Vector2(center.x - 110, center.y + 24), "$%d" % _theme.price, HORIZONTAL_ALIGNMENT_CENTER, 220.0, 88, a)
	draw_string(_reg_font, Vector2(center.x - 110, center.y + 66), _theme.subtitle, HORIZONTAL_ALIGNMENT_CENTER, 220.0, 20, Color("#e0f4ec"))

	# 金属刮奖预览条
	var foil_strip: Rect2 = Rect2(46, 466, w - 92, 96)
	draw_rect(foil_strip, _theme.foil_color, true)
	draw_rect(foil_strip, a, false, 4.0)
	draw_string(_bold_font, Vector2(foil_strip.position.x, foil_strip.position.y + 42), "最高头奖 $%s" % _format_int(_theme.top_prize), HORIZONTAL_ALIGNMENT_CENTER, foil_strip.size.x, 34, Color("#141922"))
	var feat: String = "2中奖号 · 6机会"
	if _theme.theme_id == ScratchThemes.ID_GOLD_MULTIPLIER:
		feat = "3中奖号 · 8机会 · 最高5X倍增"
	elif _theme.theme_id == ScratchThemes.ID_BLACK_DIAMOND_VIP:
		feat = "4中奖号 · 10机会 · BONUS + 10X"
	draw_string(_bold_font, Vector2(foil_strip.position.x, foil_strip.position.y + 78), feat, HORIZONTAL_ALIGNMENT_CENTER, foil_strip.size.x, 22, Color("#24303c"))

	# 底部标识
	draw_string(_bold_font, Vector2(36, 636), "HIGH-LIMIT SCRATCH-OFF", HORIZONTAL_ALIGNMENT_CENTER, w - 72, 26, a)


func _draw_diamond(c: Vector2, r: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array([
		c + Vector2(0, -r),
		c + Vector2(r, 0),
		c + Vector2(0, r),
		c + Vector2(-r, 0),
	])
	draw_colored_polygon(pts, col)


static func _format_int(v: int) -> String:
	var s: String = str(v)
	var n: int = s.length()
	if n <= 3:
		return s
	var out: String = ""
	for i: int in range(n):
		if i > 0 and (n - i) % 3 == 0:
			out += ","
		out += s[i]
	return out
