extends RefCounted
class_name BlackjackTableBuilder

## 左槽经典翡翠绿赌场 21 点主赌桌 3D 构建器：
## - 完整覆盖常驻桌垫的深祖母绿丝印绒面 + 鎏金/曜石黑包边
## - 写实斜坡压牌 6 副发牌靴（带亚克力侧壁、压牌重锤滚轮与前端窄出牌缝）+ 弃牌盒
## - 支持单手居中 & 分牌左右展开的牌区、押注圈、点数牌与逐手胜负标签
## - 前缘左半区：实体嵌入式 5 槽赌场筹码槽（$25/$50/$100/$250/$500 直选注额）+ CHIPS 黄铜余额屏
## - 前缘右半区：紧凑嵌入式复古黄铜赌场按键组（DEAL + 2×2 HIT/STAND/DOUBLE/SPLIT）
const Wear = preload("res://scripts/scene/workshop_wear.gd")
const RoomNeon = preload("res://scripts/scene/room_neon.gd")
const Aged = preload("res://scripts/slot/slot_aged_surfaces.gd")
const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const Detail = preload("res://scripts/scene/machined_detail.gd")
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")
const Print = preload("res://scripts/blackjack/card_print.gd")
const Chips = preload("res://scripts/blackjack/casino_chip_builder.gd")

const FLAT: float = -PI * 0.5
const TOP: float = 0.0025
const WOOD_TOP: float = -0.004
const HAND_X: float = 0.160
const SHOE_POS: Vector3 = Vector3(0.366, TOP, -0.194)
const SHOE_YAW: float = -0.64
const RACK_TIERS: Array[int] = [25, 50, 100, 250, 500]

const MOUNTS: Dictionary = {
	"Mount_UVLamp": Vector3(0.0, TOP, -0.285),
	# 双倍印章下移至弃牌盒正下方并留出 >= 2.7 cm 安全净空，彻底杜绝穿模打架
	"Mount_DoubleStamp": Vector3(-0.415, TOP, -0.062),
	# 左侧黑市老千装置撤出绿绒牌区，平贴于黑曜石护边外侧胡桃木桌沿（完整落在左侧满徽章 HUD 下方，零遮挡、零穿模）
	"Mount_CardCounter": Vector3(-0.599, WOOD_TOP, 0.127),
	"Mount_SleeveSwap": Vector3(-0.594, WOOD_TOP, 0.245),
	"Mount_GoldenChip": Vector3(0.426, TOP, 0.148),
	# 敞顶龙门磁检门精准跨接在发牌靴出牌舌板左右外侧（运行时与 SHOE_POS / SHOE_YAW 严格对齐）
	"Mount_MagneticShoe": Vector3(0.295, TOP, -0.098),
}

static var _stack_mesh: ArrayMesh
static var _shoe_block_mesh: ArrayMesh

var _geo: Geometry = Geometry.new()
var _surfaces: Surfaces = Surfaces.new()
var _font: SystemFont = SystemFont.new()
var _mono_font: SystemFont = SystemFont.new()
var _ink: StandardMaterial3D
var _jade: StandardMaterial3D
var _bezel: StandardMaterial3D
var _gold: StandardMaterial3D
var _emerald: StandardMaterial3D
var _teal: StandardMaterial3D
var _amber: StandardMaterial3D
var _ruby: StandardMaterial3D
var _steel: StandardMaterial3D
var _glass: StandardMaterial3D
var _crt_back_mat: StandardMaterial3D
var _chips: Chips = Chips.new()


func _init() -> void:
	_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Segoe UI", "Arial"])
	_font.font_weight = 800
	_mono_font.font_names = PackedStringArray(["Consolas", "Bahnschrift", "Microsoft YaHei", "Noto Sans CJK SC", "Segoe UI"])
	_mono_font.font_weight = 900
	_ink = _material(Color("#0c1012"), 0.42, 0.25)
	_jade = Aged.serviced_metal(&"jade", 1.85)
	_bezel = Aged.serviced_metal(&"gunmetal", 2.2)
	_gold = Aged.serviced_metal(&"brass", 2.65)
	_steel = Aged.serviced_metal(&"steel", 2.35, Color("adaeb9"))
	_emerald = _material(Color("#24c978"), 0.28, 0.12, 0.62)
	_teal = _material(Color("#2fe6d0"), 0.24, 0.12, 0.62)
	_amber = _material(Color("#e8c46a"), 0.26, 0.14, 0.58)
	_ruby = _material(Color("#c43045"), 0.28, 0.14, 0.60)
	_glass = _material(Color("#89a6a4"), 0.12, 0.12)
	_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass.albedo_color.a = 0.28
	_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var vfd_tex: ImageTexture = _surfaces.vfd_backdrop(Vector2i(256, 128))
	_crt_back_mat = StandardMaterial3D.new()
	_crt_back_mat.albedo_color = Color(0.10, 0.34, 0.16)
	_crt_back_mat.albedo_texture = vfd_tex
	_crt_back_mat.emission_enabled = true
	_crt_back_mat.emission = Color("#1e7d36")
	_crt_back_mat.emission_texture = vfd_tex
	_crt_back_mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_crt_back_mat.emission_energy_multiplier = 0.92
	_crt_back_mat.roughness = 0.46
	_crt_back_mat.metallic_specular = 0.14


func build_table(parent: Node3D) -> Dictionary:
	var refs: Dictionary = {}
	_build_felt(parent, refs)
	_build_discard_tray(parent, refs)
	_build_realistic_shoe(parent, refs)
	_build_zones(parent, refs)
	_build_deck(parent, refs)
	_build_rail_inlays(parent, refs["DiscardTray"], refs["TableControlDeck"])
	for id: String in MOUNTS:
		var m_node: Node3D = _node(parent, id, MOUNTS[id])
		if id == "Mount_MagneticShoe":
			m_node.position = SHOE_POS + Basis(Vector3.UP, SHOE_YAW) * Vector3(0.0, 0.0, 0.118)
			m_node.rotation.y = SHOE_YAW
		refs[id] = m_node
	return refs


func _build_felt(parent: Node3D, refs: Dictionary) -> void:
	# 经典赌场哑光羊毛绒布（独立细纤维法线/粗糙度，彻底摆脱底层撕撕乐格纹与缝线痕迹）
	var felt: StandardMaterial3D = _material(Color.WHITE, 0.99, 0.0, 0.15)
	_surfaces.apply(felt, &"baize", 0.34)
	Wear.weather(felt, &"felt")
	felt.metallic_specular = 0.08
	felt.albedo_texture = Print.create_felt_artwork_texture()
	felt.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	felt.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	refs["felt_mat"] = felt
	# 完整盖住底层撕撕乐 1.04×0.68 绿绒与黄缝线，外沿收在胡桃木桌内且绝不侵入右侧保底碗。
	var center: Vector3 = Vector3(0.0, TOP, 0.025)
	var overlay: MeshInstance3D = _part(parent, "FeltOverlay", center,
		_geo.rounded_disc(Vector2(1.024, 0.664), 0.016), felt)
	overlay.rotation.x = FLAT
	refs[overlay.name] = overlay
	_frame(parent, "ObsidianRail", Vector3(0.0, 0.0042, 0.025), Vector2(1.062, 0.702),
		Vector2(1.032, 0.672), 0.0085, 0.026, 0.018, _bezel)
	_frame(parent, "GoldPiping", Vector3(0.0, 0.0034, 0.025), Vector2(1.032, 0.672),
		Vector2(1.024, 0.664), 0.006, 0.018, 0.016, _steel)
	for side: int in [-1, 1]:
		_box(parent, "RailLight", Vector3(side * 0.522, 0.0086, 0.025),
			Vector3(0.0022, 0.0012, 0.50), RoomNeon.tube(GameModeRegistry.MODE_TABLE_GAME, side, 0.86), 0.0004)


func _build_rail_inlays(parent: Node3D, tray: Node3D, deck: Node3D) -> void:
	var d: Detail = Detail.new()
	var leather: StandardMaterial3D = _material(Color("3a251c"), 0.56, 0.02)
	leather.clearcoat_enabled = true
	leather.clearcoat = 0.16
	leather.clearcoat_roughness = 0.44
	_surfaces.apply(leather, &"slot_leather", 0.22)
	Wear.weather(leather, &"leather")
	var stitch: StandardMaterial3D = _material(Color("7e5f42"), 0.76, 0.04)
	# 复古深棕皮革腕托 + 枪灰压块 + 左后外露改装接线盒与编织线管（严格避让所有道具挂点）
	_box(parent, "LeatherBolster", Vector3(0, 0.009, 0.407), Vector3(1.05, 0.026, 0.061), leather, 0.012)
	Wear.mend(d, Vector3(342, 22.7, 407), 61, _bezel, _gold, _ink)
	for side: int in [-1, 1]:
		for i: int in range(-39, 40):
			d.block(Vector3(i * 12, 21.6, 407 + side * 19), Vector3(7, 1.3, 1.3), stitch)
		d.block(Vector3(side * 508, 9, 407), Vector3(36, 29, 64), _bezel, 11)
		d.block(Vector3(side * 493, 9, 407), Vector3(5, 30, 64), _steel, 2)
		d.screw(Vector3(side * 511, 23, 407), 5.5, _steel, _ink, Detail.TOP)
		for z: int in [-257, 307]:
			d.block(Vector3(side * 522, 8, z), Vector3(14, 5, 42), _bezel, 2)
			d.screw(Vector3(side * 522, 10.5, z), 4, _steel, _ink, Detail.TOP)
	# 左后缘加装黑市电源接线盒与短线管（位于 z = -260..-130，完全避开 z = -62 印章与 z = 127 记牌器）
	d.block(Vector3(-548, 8, -210), Vector3(26, 16, 46), _bezel, 3)
	d.block(Vector3(-548, 16.5, -220), Vector3(8, 2, 8), _teal, 1)
	d.wire(PackedVector3Array([
		Vector3(-548, 8, -187),
		Vector3(-554, 8, -155),
		Vector3(-532, 8, -135),
	]), 3.5, _steel)
	d.finish(parent, "RailHardware")
	for side: int in [-1, 1]:
		for z: int in [-54, 54]:
			d.block(Vector3(side * 46, 36, z), Vector3(11, 54, 12), _bezel, 2)
			d.screw(Vector3(side * 46, 64, z), 3.8, _steel, _ink, Detail.TOP)
		for i: int in range(9):
			d.block(Vector3(side * 46, 64, (i - 4) * 10), Vector3(5, 0.7, 1.6), _ink)
	d.finish(tray, "TrayStanchions")
	for i: int in range(5):
		var x: float = -252 + (i - 2) * 90
		for side: int in [-1, 1]:
			d.block(Vector3(x + side * 31, 15, 8), Vector3(7, 10, 35), _bezel, 3)
		d.block(Vector3(x, 12, 47), Vector3(61, 3, 16), _ink, 1)
		for off: int in [-27, 27]:
			d.screw(Vector3(x + off, 13.5, 47), 2, _steel, _ink, Detail.TOP)
	for x: int in [-481, -6, 481]:
		for z: int in [-41, 41]:
			d.screw(Vector3(x, 11, z), 4.5, _steel, _ink, Detail.TOP)
	d.finish(deck, "ConsoleHardware")


func _build_discard_tray(parent: Node3D, refs: Dictionary) -> void:
	var tray: Node3D = _node(parent, "DiscardTray", Vector3(-0.395, TOP, -0.228))
	refs[tray.name] = tray
	_box(tray, "Plinth", Vector3(0, 0.004, 0), Vector3(0.112, 0.008, 0.136), _bezel)
	_box(tray, "Liner", Vector3(0, 0.009, 0), Vector3(0.104, 0.004, 0.128), _ink, 0.001)
	var acrylic: StandardMaterial3D = _glass.duplicate() as StandardMaterial3D
	acrylic.albedo_color = Color(0.55, 0.65, 0.63, 0.24)
	for side: int in [-1, 1]:
		var x: float = side * 0.046
		_box(tray, "AcrylicWall", Vector3(x, 0.036, 0), Vector3(0.008, 0.050, 0.124), acrylic)
		_box(tray, "Lip", Vector3(x, 0.062, 0), Vector3(0.009, 0.003, 0.125), _steel, 0.001)
	_box(tray, "Stop", Vector3(0, 0.036, -0.058), Vector3(0.084, 0.050, 0.008), acrylic)
	_box(tray, "Front", Vector3(0, 0.020, 0.058), Vector3(0.084, 0.018, 0.008), acrylic)
	_box(tray, "Trim", Vector3(0, 0.030, 0.058), Vector3(0.084, 0.002, 0.008), _steel, 0.001)

	var paper: StandardMaterial3D = _make_card_edge_mat()
	if _stack_mesh == null:
		var block: SurfaceTool = SurfaceTool.new()
		block.begin(Mesh.PRIMITIVE_TRIANGLES)
		block.append_from(_geo.box(Vector3(0.066, 0.044, 0.092), 0.001), 0,
			Transform3D(Basis.IDENTITY, Vector3.UP * 0.022))
		_stack_mesh = block.commit()
	var stack: MeshInstance3D = _part(tray, "DiscardStackMesh", Vector3(0, 0.011, -0.002), _stack_mesh, paper)
	refs[stack.name] = stack
	var cover: StandardMaterial3D = _material(Color.WHITE, 0.55, 0.0, 0.20)
	cover.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	cover.albedo_texture = Print.get_card_back_texture()
	cover.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_part(stack, "TopCard", Vector3(0, 0.0444, 0), _geo.rounded_disc(Vector2(0.066, 0.092), 0.003), cover).rotation.x = FLAT
	stack.scale.y = 0.08


## 写实斜坡压牌 6 副赌场发牌靴（自然斜摆 -36.7° 朝向牌区，多层次牌边叠纹 + 清晰黄铜滚轮重锤 + 透明出牌口）
func _build_realistic_shoe(parent: Node3D, refs: Dictionary) -> void:
	var shoe: Node3D = _node(parent, "MiniShoeSlot", SHOE_POS)
	shoe.rotation.y = SHOE_YAW
	refs[shoe.name] = shoe

	# 厚重曜石黑底托 + 鎏金脚边
	_box(shoe, "Foot", Vector3(0, 0.004, -0.004), Vector3(0.096, 0.008, 0.204), _ink, 0.002)
	_box(shoe, "GoldTrim", Vector3(0, 0.0085, -0.004), Vector3(0.092, 0.002, 0.198), _gold, 0.001)

	# 后高前低的赌场斜坡滑槽（+Z 为朝向牌桌中央的出牌口）
	var ramp: Node3D = _node(shoe, "ShoeRamp", Vector3(0, 0.010, 0.0))
	var acrylic: StandardMaterial3D = _glass.duplicate() as StandardMaterial3D
	acrylic.albedo_color = Color(0.14, 0.22, 0.20, 0.24)
	var front_acrylic: StandardMaterial3D = _glass.duplicate() as StandardMaterial3D
	front_acrylic.albedo_color = Color(0.12, 0.18, 0.17, 0.28)
	for side: int in [-1, 1]:
		var x: float = side * 0.042
		_box(ramp, "SideWall", Vector3(x, 0.040, -0.008), Vector3(0.0055, 0.080, 0.192), acrylic, 0.001)
		_box(ramp, "TopRail", Vector3(x, 0.081, -0.008), Vector3(0.007, 0.0035, 0.194), _gold, 0.001)
		_box(ramp, "BottomRail", Vector3(x, 0.003, -0.008), Vector3(0.007, 0.004, 0.192), _ink, 0.001)
		_box(ramp, "FrontPillar", Vector3(x, 0.036, 0.089), Vector3(0.0065, 0.072, 0.0065), _ink, 0.001)
		# 内侧黄铜导轨（配重滚轮沿轨前推，增加精致工业感）
		_box(ramp, "InnerGuide", Vector3(side * 0.0375, 0.010, -0.010), Vector3(0.0025, 0.0035, 0.176), _gold, 0.0005)
	# 后挡板与透明后顶盖（前部完全敞开俯视红牌背与细密牌叠，后部清晰透出黄铜滚轮）
	_box(ramp, "BackWall", Vector3(0, 0.040, -0.104), Vector3(0.088, 0.080, 0.007), _ink, 0.002)
	_box(ramp, "BackTrim", Vector3(0, 0.081, -0.104), Vector3(0.090, 0.0035, 0.008), _gold, 0.001)
	_box(ramp, "TopHood", Vector3(0, 0.080, -0.088), Vector3(0.078, 0.003, 0.027), acrylic, 0.001)

	# 透明斜坡出牌口（收在 z <= 0.098 内，与前方龙门磁检门零接触、零遮挡红牌背）
	var mouth: Node3D = _node(ramp, "FrontMouth", Vector3(0, 0.034, 0.093))
	mouth.rotation.x = 0.30
	_box(mouth, "FacePlate", Vector3(0, 0.004, 0.0), Vector3(0.078, 0.052, 0.0035), front_acrylic, 0.001)
	_box(mouth, "BrassLip", Vector3(0, -0.024, 0.0035), Vector3(0.080, 0.0065, 0.010), _gold, 0.001)
	_box(mouth, "FeedGlow", Vector3(0, 0.028, 0.002), Vector3(0.070, 0.0024, 0.0025), _emerald, 0.0004)
	_box(ramp, "ExitTongue", Vector3(0, 0.0025, 0.112), Vector3(0.070, 0.004, 0.026), _ink, 0.001)

	# 内部竖插的 6 副牌叠（多层次米白/暖灰牌边叠纹 + 红切牌，前端留 14 mm 避开斜前板绝不穿模）
	var paper: StandardMaterial3D = _make_card_edge_mat()
	if _shoe_block_mesh == null:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.append_from(_geo.box(Vector3(0.068, 0.136, 0.066), 0.0015), 0,
			Transform3D(Basis.IDENTITY, Vector3.UP * 0.068))
		_shoe_block_mesh = st.commit()
	var stack_root: Node3D = _node(ramp, "ShoeStackAnchor", Vector3(0, 0.039, 0.076))
	stack_root.rotation.x = -PI * 0.5
	var shoe_stack: MeshInstance3D = _part(stack_root, "ShoeStackMesh", Vector3.ZERO, _shoe_block_mesh, paper)
	refs[shoe_stack.name] = shoe_stack

	# 前面立着的一张高清 Bicycle 红背牌 + 尾部精致黄铜配重压牌滚轮
	var front_back: StandardMaterial3D = _material(Color.WHITE, 0.52, 0.0, 0.14)
	front_back.albedo_texture = Print.get_card_back_texture()
	front_back.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	front_back.cull_mode = BaseMaterial3D.CULL_DISABLED
	_part(shoe_stack, "FrontCard", Vector3(0, -0.0012, 0), _geo.plane(Vector2(0.064, 0.062)), front_back).rotation.x = PI
	_build_shoe_drive(ramp, refs)
	set_shoe_fill(refs, 1.0)

	refs["DealOrigin"] = _marker(shoe, "DealOrigin", Vector3(0, 0.022, 0.132))


func _build_shoe_drive(ramp: Node3D, refs: Dictionary) -> void:
	var d: Detail = Detail.new()
	var bronze: StandardMaterial3D = Detail.bronze()
	d.block(Vector3(0, 1, -10), Vector3(77, 4, 179), _ink, 1)
	for side: int in [-1, 1]:
		d.disc(Vector3(side * 23, 4, -10), 2, 174, _steel, Detail.FRONT)
		var x: float = side * 42.0
		# 双层导轨、六副牌容量尺与两端固定件。
		d.block(Vector3(x, 83, -8), Vector3(4.8, 1.4, 178), _ink, 0.5)
		for j: int in range(25):
			d.block(Vector3(x, 83.8, 76 - j * 136.0 / 24), Vector3(4.6 if j % 4 == 0 else 2.2, 0.45, 1.4), _gold if j % 4 == 0 else _steel)
		for z: int in [-98, 84]:
			d.block(Vector3(x, 80, z), Vector3(10, 9, 11), bronze, 1.5)
			d.screw(Vector3(x, 84.5, z), 3, _gold, _ink, Detail.TOP)
			d.block(Vector3(x, 41, z), Vector3(8, 74, 7), bronze, 1.5)
		d.block(Vector3(x, 48, 92), Vector3(9, 40, 6), bronze, 2)
		for y: int in [33, 62]:
			d.screw(Vector3(x, y, 95), 3.2, _steel, _ink)
		d.block(Vector3(side * 34, 7, 105), Vector3(7, 15, 16), bronze, 2)
		d.disc(Vector3(side * 37, 10, 106), 4.5, 3, _gold, Detail.ACROSS)
	d.block(Vector3(0, 81, -75), Vector3(80, 3, 4), bronze, 1)
	for j: int in range(-4, 5):
		d.block(Vector3(j * 7, 82, -88), Vector3(3, 2, 14), _ink, 0.8)
	d.finish(ramp, "CalibratedGuides")

	# 前端摩擦轮与配重分离。一次发牌只驱动出牌轴，牌堆长度决定后滑架位置。
	var feed: Node3D = _node(ramp, "FeedSpindle", Vector3(0, 0.010, 0.106))
	refs["FeedSpindle"] = feed
	d.disc(Vector3.ZERO, 2.6, 72, _steel, Detail.ACROSS)
	for x: int in [-22, 0, 22]:
		d.disc(Vector3(x, 0, 0), 5, 14, _ink, Detail.ACROSS)
		for i: int in range(6):
			var rot: Basis = Basis(Vector3.RIGHT, i * TAU / 6)
			d.block(rot * Vector3(x, 5, 0), Vector3(11, 0.6, 1.4), bronze, 0, rot)
	d.finish(feed, "Traction")

	var carriage: Node3D = _node(ramp, "PushRoller", Vector3.ZERO)
	refs["PushRoller"] = carriage
	d.block(Vector3(0, 39, -3), Vector3(69, 66, 6), _ink, 2)
	d.block(Vector3(0, 71, -3), Vector3(67, 4, 7), bronze, 1)
	for side: int in [-1, 1]:
		d.block(Vector3(32 * side, 48, -16), Vector3(6, 31, 29), bronze, 3)
		d.block(Vector3(32 * side, 28, -12), Vector3(6, 45, 13), _steel, 2)
		d.screw(Vector3(32 * side, 63.5, -20), 2.6, _gold, _ink, Detail.TOP)
	d.disc(Vector3(0, 54, -20), 5, 76, _steel, Detail.ACROSS)
	d.finish(carriage, "WeightedYoke")
	var drum: Node3D = _node(carriage, "RollerDrum", Vector3(0, 0.054, -0.020))
	refs["RollerDrum"] = drum
	d.disc(Vector3.ZERO, 13, 56, bronze, Detail.ACROSS)
	for x: int in [-25, -16, 16, 25]:
		d.disc(Vector3(x, 0, 0), 13.8, 3, _gold, Detail.ACROSS)
	for i: int in range(12):
		var rot: Basis = Basis(Vector3.RIGHT, i * TAU / 12)
		d.block(rot * Vector3(0, 13, 0), Vector3(25, 1.4, 2), _ink, 0.4, rot)
	d.finish(drum, "FlutedWeight")


static func set_shoe_fill(refs: Dictionary, ratio: float) -> void:
	var fill: float = clampf(ratio, 0.03, 1.0)
	(refs["ShoeStackMesh"] as MeshInstance3D).scale.y = fill
	(refs["PushRoller"] as Node3D).position.z = 0.076 - 0.136 * fill
	(refs["RollerDrum"] as Node3D).rotation.x = (1.0 - fill) * 0.136 / 0.013


func _make_card_edge_mat() -> StandardMaterial3D:
	# 写实多层次纸边叠纹贴图（米白/浅暖灰微细卡片缝 + 暗红切牌指示线 + 柔和边缘明暗，彻底消除“纯白砖块”感）
	var paper: StandardMaterial3D = _material(Color("#e8e4d8"), 0.86, 0.0, 0.0)
	paper.metallic_specular = 0.12
	var img: Image = Image.create(64, 256, false, Image.FORMAT_RGB8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 21312
	for y: int in range(256):
		var is_cut_card: bool = y >= 202 and y <= 207
		var card_phase: int = y % 4
		var base_luma: float = 0.90 if card_phase == 1 else (0.84 if card_phase == 2 else (0.76 if card_phase == 3 else 0.56))
		var stack_shade: float = 0.94 + 0.06 * sin(float(y) * 0.17)
		for x: int in range(64):
			var u: float = absf(float(x) / 31.5 - 1.0)
			var edge_ao: float = 1.0 - smoothstep(0.74, 1.0, u) * 0.24
			var grain: float = (rng.randf() - 0.5) * 0.035
			if is_cut_card:
				var cut_col: Color = Color("#b82438") * edge_ao
				img.set_pixel(x, y, cut_col)
			else:
				var v: float = clampf(base_luma * stack_shade * edge_ao + grain, 0.32, 0.96)
				img.set_pixel(x, y, Color(v * 0.98, v * 0.965, v * 0.92))
	img.generate_mipmaps()
	paper.albedo_texture = ImageTexture.create_from_image(img)
	return paper


## 每张牌相对对应 Marker3D 的偏移，最多七张，留出角标和实际纸厚。
static func card_offset(index: int, count: int) -> Vector3:
	var n: int = clampi(count, 1, 7)
	var i: int = clampi(index, 0, n - 1)
	var pitch: float = minf(0.056, 0.195 / maxi(1, n - 1))
	return Vector3((i - (n - 1) * 0.5) * pitch, i * 0.00155, 0)


func _build_zones(parent: Node3D, refs: Dictionary) -> void:
	var dealer: Node3D = _node(parent, "DealerZone", Vector3(0, TOP, -0.175))
	var player: Node3D = _node(parent, "PlayerZone", Vector3(0, TOP, 0.048))
	var bets: Node3D = _node(parent, "BetChipZone", Vector3(0, TOP, 0.160))
	for zone: Node3D in [dealer, player, bets]:
		refs[zone.name] = zone

	refs["DealerCardOrigin"] = _marker(dealer, "DealerCardOrigin", Vector3(0.044, 0.0002, 0))
	_score(dealer, refs, "DealerScore", -0.160)

	# 玩家单手居中锚点 + 分牌左右锚点
	refs["HandCenterOrigin"] = _marker(player, "HandCenterOrigin", Vector3(0.0, 0.0002, 0))
	refs["BetCenterOrigin"] = _marker(bets, "BetCenterOrigin", Vector3(0.0, 0.0001, 0))

	# 取消悬浮 3D 金属环，改为紧贴绒布的柔和暖金呼吸光片，与平面丝印双金圈严丝合缝
	var bet_glow_mats: Dictionary = {}
	var center_glow_mat: StandardMaterial3D = _make_bet_glow_mat(0.32)
	bet_glow_mats["center"] = center_glow_mat
	refs["BetRingCenter"] = _part(bets, "BetRingCenter", Vector3(0.0, 0.00035, 0.0),
		_geo.plane(Vector2(0.114, 0.114)), center_glow_mat)

	for side: int in [-1, 1]:
		var hand: String = "Left" if side < 0 else "Right"
		var id: String = "Hand%sOrigin" % hand
		refs[id] = _marker(player, id, Vector3(side * HAND_X, 0.0002, 0))
		_score(player, refs, "PlayerScore" + hand, side * 0.318)
		var side_glow_mat: StandardMaterial3D = _make_bet_glow_mat(0.24)
		bet_glow_mats[hand.to_lower()] = side_glow_mat
		var ring_node: MeshInstance3D = _part(bets, "BetRing" + hand, Vector3(side * HAND_X, 0.00035, 0.0),
			_geo.plane(Vector2(0.098, 0.098)), side_glow_mat)
		ring_node.visible = false
		refs[ring_node.name] = ring_node
		var bet: String = "Bet%sOrigin" % hand
		refs[bet] = _marker(bets, bet, Vector3(side * HAND_X, 0.0001, 0))
		# 逐手胜负结果条（置于手牌与押注圈之间的纯净绿绒带，绝不压住上方烫金弧字）
		var out_lbl: Label3D = _label(player, "Outcome%sLabel" % hand, Vector3(side * HAND_X, 0.012, 0.068), "", 0.022, Color("#ffe694"))
		out_lbl.outline_size = 10
		out_lbl.outline_modulate = Color("#08140f")
		out_lbl.visible = false
		refs[out_lbl.name] = out_lbl
	refs["bet_glow_mats"] = bet_glow_mats

	var indicator: Node3D = _node(player, "ActiveHandIndicator", Vector3(0.0, 0.0007, 0))
	refs[indicator.name] = indicator
	_frame(indicator, "ActiveFrame", Vector3.ZERO, Vector2(0.278, 0.112),
		Vector2(0.272, 0.106), 0.0014, 0.012, 0.0095, _amber)
	var arrow: MeshInstance3D = _part(indicator, "Arrow", Vector3(0, 0.0005, 0.063),
		_geo.chevron_arrow(0.032, 0.012, 0.005, 0.002, true), _amber)
	arrow.rotation.x = FLAT


func _score(parent: Node3D, refs: Dictionary, id: String, x: float) -> void:
	# 嵌入式上世纪大头电脑米白迷你 CRT 点数终端 + 磷光绿扫描线荧光屏
	var panel: Node3D = _node(parent, id, Vector3(x, 0.012, 0))
	panel.rotation.x = 0.18
	refs[id + "Panel"] = panel
	var frame: StandardMaterial3D = _bezel.duplicate() as StandardMaterial3D
	refs[id + "FrameMat"] = frame
	_box(panel, "Housing", Vector3.ZERO, Vector3(0.108, 0.015, 0.056), _jade, 0.005)
	_frame(panel, "Bezel", Vector3(0, 0.008, 0), Vector2(0.106, 0.054),
		Vector2(0.098, 0.046), 0.004, 0.009, 0.005, frame)
	_part(panel, "Display", Vector3(0, 0.008, 0),
		_geo.rounded_disc(Vector2(0.098, 0.046), 0.005), _crt_back_mat).rotation.x = FLAT
	var label: Label3D = _label(panel, id + "Label", Vector3(0, 0.010, 0), "–", 0.036, Color("#34d966"))
	label.font = _mono_font
	label.outline_size = 6
	label.outline_modulate = Color("#05170b")
	refs[label.name] = label


func build_chip_stack(parent: Node3D, amount: int) -> Node3D:
	var stack: Node3D = _node(parent, "ChipStack", Vector3.ZERO)
	var remaining: int = maxi(0, amount)
	var level: int = 0
	for value: int in [500, 250, 100, 50, 25, 5]:
		while remaining >= value:
			remaining -= value
			# 筹码面额文字统一正对玩家，仅外圈粘土边条在 CasinoChipBuilder 内做自然旋转变化
			_chips.build(stack, value, level)
			level += 1
	return stack


## 深度写实前缘控制台：大头电脑米白/深炭双拼控制壳体 + CRT 绿余额条 + 5 槽筹码槽 + 机械键帽组
func _build_deck(parent: Node3D, refs: Dictionary) -> void:
	_box(parent, "DeckBase", Vector3(0, 0.007, 0.278), Vector3(0.985, 0.011, 0.088), _bezel, 0.004)
	var deck: Node3D = _node(parent, "TableControlDeck", Vector3(0, 0.016, 0.285))
	refs[deck.name] = deck
	deck.rotation.x = 0.16
	_box(deck, "Console", Vector3.ZERO, Vector3(0.996, 0.018, 0.118), _jade, 0.007)
	_frame(deck, "ConsoleRim", Vector3(0, 0.009, 0), Vector2(0.990, 0.114),
		Vector2(0.978, 0.102), 0.004, 0.014, 0.010, _bezel)
	_box(deck, "CenterDivider", Vector3(-0.006, 0.010, 0), Vector3(0.005, 0.004, 0.088), _steel, 0.001)

	# === 左半区：嵌入式赌场筹码槽 + 黑客磷光绿 CRT CHIPS 余额屏 ===
	var rack_root: Node3D = _node(deck, "ChipRack", Vector3(-0.252, 0.009, 0.006))
	refs["ChipRack"] = rack_root
	_box(rack_root, "ChipsPlate", Vector3(0.0, 0.004, -0.044), Vector3(0.458, 0.006, 0.024), _ink, 0.002)
	_part(rack_root, "ChipsCrtBack", Vector3(0.0, 0.0080, -0.044), _geo.plane(Vector2(0.446, 0.018)), _crt_back_mat)
	_frame(rack_root, "ChipsBezel", Vector3(0.0, 0.0075, -0.044), Vector2(0.458, 0.024),
		Vector2(0.448, 0.018), 0.0025, 0.005, 0.003, _bezel)
	var chips_lbl: Label3D = _label(rack_root, "TableChipsLabel", Vector3(0.0, 0.0092, -0.044), "CHIPS: $0  ·  点击筹码直选注额", 0.0155, Color("#34d966"))
	chips_lbl.font = _mono_font
	chips_lbl.outline_size = 4
	chips_lbl.outline_modulate = Color("#05170b")
	refs["TableChipsLabel"] = chips_lbl

	# 5 个筹码槽（$25 / $50 / $100 / $250 / $500）
	var chip_buttons: Dictionary = {}
	for idx: int in range(RACK_TIERS.size()):
		var tier: int = RACK_TIERS[idx]
		var slot_x: float = (idx - 2) * 0.090
		var cb: ChipRackButton = _build_chip_rack_slot(rack_root, tier, Vector3(slot_x, 0.003, 0.009))
		chip_buttons[tier] = cb
		refs["ChipRackBtn_%d" % tier] = cb
	refs["chip_buttons"] = chip_buttons

	# === 右半区：大头电脑风格复古机械键帽组（DEAL 翡翠绿主行动键 + 2×2 深灰/灰绿/暗红机械键） ===
	var buttons: Dictionary = {}
	var deal_btn: ActionButton = _button(deck, "deal", "DEAL\n发牌", Vector3(0.072, 0.015, 0.0),
		Vector2(0.118, 0.088), Color("#156b4c"), _teal, Color("#f2fff8"), 0.022)
	buttons["deal"] = deal_btn
	refs[deal_btn.name] = deal_btn

	var action_specs: Array[Dictionary] = [
		{"id": "hit", "caption": "HIT 要牌", "pos": Vector3(0.228, 0.015, -0.024), "fill": Color("#28453a"), "glow": _teal, "text": Color("#c8ffd8")},
		{"id": "stand", "caption": "STAND 停牌", "pos": Vector3(0.398, 0.015, -0.024), "fill": Color("#5c242c"), "glow": _ruby, "text": Color("#ffe8ec")},
		{"id": "double", "caption": "DOUBLE 加倍", "pos": Vector3(0.228, 0.015, 0.024), "fill": Color("#35393d"), "glow": _amber, "text": Color("#f2e8d0")},
		{"id": "split", "caption": "SPLIT 分牌", "pos": Vector3(0.398, 0.015, 0.024), "fill": Color("#35393d"), "glow": _amber, "text": Color("#f2e8d0")},
	]
	for spec: Dictionary in action_specs:
		var aid: String = str(spec["id"])
		var btn: ActionButton = _button(deck, aid, str(spec["caption"]), spec["pos"] as Vector3,
			Vector2(0.156, 0.040), spec["fill"] as Color, spec["glow"] as StandardMaterial3D, spec["text"] as Color, 0.019)
		buttons[aid] = btn
		refs[btn.name] = btn
	refs["buttons"] = buttons


func _build_chip_rack_slot(parent: Node3D, tier: int, pos: Vector3) -> ChipRackButton:
	var btn: ChipRackButton = ChipRackButton.new()
	btn.name = "ChipRackArea_%d" % tier
	btn.tier = tier
	btn.position = pos
	btn.collision_mask = 0
	parent.add_child(btn)

	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(0.082, 0.032, 0.072)
	var col: CollisionShape3D = CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0, 0.012, 0)
	btn.add_child(col)

	# 凹槽绒布底 + 金色选中框
	_box(btn, "SlotWell", Vector3(0, -0.001, -0.004), Vector3(0.078, 0.004, 0.056), _ink, 0.001)
	var sel_mat: StandardMaterial3D = _amber.duplicate() as StandardMaterial3D
	sel_mat.emission_energy_multiplier = 0.25
	btn.sel_mat = sel_mat
	_frame(btn, "SelFrame", Vector3(0, 0.0015, -0.004), Vector2(0.080, 0.058),
		Vector2(0.073, 0.051), 0.003, 0.008, 0.006, sel_mat)

	# 4 枚真实赌场筹码叠放（顶面数字统一正对玩家，粘土边花自然交错）
	var stack_holder: Node3D = _node(btn, "ChipStackHolder", Vector3(0, 0.002, -0.007))
	btn.stack_holder = stack_holder
	for lv: int in range(4):
		_chips.build(stack_holder, tier, lv)

	# 槽前缘黄铜小标牌
	var cap_lbl: Label3D = _label(btn, "TierLabel", Vector3(0, 0.0032, 0.032), "$%d" % tier, 0.0145, Color("#ffdf8e"))
	btn.tier_label = cap_lbl

	# 未解锁铜锁横杠（解锁后隐藏）
	var lock_root: Node3D = _node(btn, "LockBar", Vector3(0, 0.025, -0.007))
	_box(lock_root, "Bar", Vector3.ZERO, Vector3(0.068, 0.005, 0.010), _steel, 0.001)
	_box(lock_root, "Padlock", Vector3(0, 0.002, 0), Vector3(0.018, 0.010, 0.014), _gold, 0.002)
	var lock_detail: Detail = Detail.new()
	lock_detail.ring(Vector3(0, 4, -7), 7.5, 4, 4, _steel, Basis.IDENTITY)
	lock_detail.disc(Vector3(0, 7.2, -1), 2.6, 0.6, _ink, Basis.IDENTITY)
	lock_detail.block(Vector3(0, 7.2, 2), Vector3(2.2, 0.6, 4), _ink)
	for side: int in [-1, 1]:
		lock_detail.screw(Vector3(side * 28, 2.5, 0), 3.4, _gold, _ink, Detail.TOP)
	lock_detail.finish(lock_root, "Shackle")
	lock_root.visible = false
	btn.lock_node = lock_root

	btn.mouse_entered.connect(btn.set_hovered.bind(true))
	btn.mouse_exited.connect(btn.set_hovered.bind(false))
	return btn


func _button(parent: Node3D, action: String, caption: String, pos: Vector3, size: Vector2,
		fill: Color, glow_base: StandardMaterial3D, text_color: Color, font_h: float) -> ActionButton:
	var area: ActionButton = ActionButton.new()
	area.name = "BtnArea_" + action
	area.position = pos
	area.collision_mask = 0
	parent.add_child(area)
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(size.x + 0.006, 0.016, size.y + 0.006)
	var collider: CollisionShape3D = CollisionShape3D.new()
	collider.shape = shape
	area.add_child(collider)

	var glow: StandardMaterial3D = glow_base.duplicate() as StandardMaterial3D
	glow.emission_energy_multiplier = 0.55
	area.light_mat = glow
	area.base_glow_color = glow.albedo_color
	_frame(area, "KeyRim", Vector3(0, -0.003, 0), size + Vector2(0.008, 0.008),
		size + Vector2(0.001, 0.001), 0.005, 0.010, 0.008, glow)

	var halo: StandardMaterial3D = glow.duplicate() as StandardMaterial3D
	halo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo.albedo_texture = _surfaces.button_under_glow()
	halo.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	area.halo_mat = halo
	_part(area, "Halo", Vector3(0, -0.005, 0), _geo.plane(size + Vector2(0.022, 0.022)), halo)

	var enamel: StandardMaterial3D = _material(fill, 0.28, 0.26, 0.45)
	enamel.detail_enabled = true
	enamel.detail_albedo = Aged.scuffed_acrylic()
	enamel.albedo_texture = _surfaces.button_cap_gradient()
	area.cap = _part(area, "KeyCap", Vector3.ZERO,
		_geo.arcade_button_cap(size, 0.010, 0.008, 0.0035, 0.001), enamel)
	area.cap.rotation.x = FLAT
	area.base_cap_color = fill

	var label: Label3D = _label(area.cap, "Legend", Vector3(0, 0, 0.0065), caption, font_h, text_color)
	label.rotation.x = 0.0
	var widest: float = 1.0
	for line: String in caption.split("\n"):
		widest = maxf(widest, _font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x)
	label.pixel_size = minf(label.pixel_size, (size.x - 0.016) / widest)
	area.legend_label = label
	area.base_text_color = text_color

	area.mouse_entered.connect(area.set_hovered.bind(true))
	area.mouse_exited.connect(area.set_hovered.bind(false))
	area.input_event.connect(area.on_pointer)
	return area


## 实体筹码槽单槽交互按钮
class ChipRackButton extends Area3D:
	var tier: int = 25
	var sel_mat: StandardMaterial3D
	var stack_holder: Node3D
	var tier_label: Label3D
	var lock_node: Node3D
	var _selected: bool = false
	var _unlocked: bool = true
	var _interactive: bool = true
	var _hovered: bool = false
	var _tween: Tween

	func update_visual(selected: bool, unlocked: bool, interactive: bool) -> void:
		_selected = selected
		_unlocked = unlocked
		_interactive = interactive
		if lock_node != null:
			lock_node.visible = not unlocked
		if not interactive or not unlocked:
			_hovered = false
		_apply_visual()

	func set_hovered(hovered: bool) -> void:
		if not _interactive or not _unlocked:
			_hovered = false
		else:
			_hovered = hovered
		_apply_visual()

	func _apply_visual() -> void:
		if sel_mat != null:
			if not _unlocked:
				sel_mat.albedo_color = Color("#3a3a44")
				sel_mat.emission = Color("#3a3a44")
				sel_mat.emission_energy_multiplier = 0.02
			elif _selected:
				sel_mat.albedo_color = Color("#24ff9c")
				sel_mat.emission = Color("#24ff9c")
				sel_mat.emission_energy_multiplier = 2.0 if _hovered else 1.45
			elif _hovered:
				sel_mat.albedo_color = Color("#ffe082")
				sel_mat.emission = Color("#ffe082")
				sel_mat.emission_energy_multiplier = 1.25
			elif _interactive:
				sel_mat.albedo_color = Color("#b88d3e")
				sel_mat.emission = Color("#b88d3e")
				sel_mat.emission_energy_multiplier = 0.25
			else:
				sel_mat.albedo_color = Color("#4a4236")
				sel_mat.emission = Color("#4a4236")
				sel_mat.emission_energy_multiplier = 0.04
		if tier_label != null:
			if not _unlocked:
				tier_label.modulate = Color("#60636e")
			elif _selected:
				tier_label.modulate = Color("#7cffc4")
			elif _interactive:
				tier_label.modulate = Color("#ffe294")
			else:
				tier_label.modulate = Color("#6e6656")
		if stack_holder != null:
			var target_y: float = 0.002 + (0.007 if _selected else (0.004 if _hovered else 0.0))
			if _tween != null and _tween.is_valid():
				_tween.kill()
			if is_inside_tree() and DisplayServer.get_name() != "headless":
				_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				_tween.tween_property(stack_holder, "position:y", target_y, 0.10)
			else:
				stack_holder.position.y = target_y


## 嵌入式复古黄铜赌场按键（可用/禁用反差鲜明，禁用态彻底熄灯灰化）
class ActionButton extends Area3D:
	var cap: MeshInstance3D
	var light_mat: StandardMaterial3D
	var halo_mat: StandardMaterial3D
	var legend_label: Label3D
	var base_cap_color: Color = Color("#29212b")
	var base_glow_color: Color = Color("#ffd54f")
	var base_text_color: Color = Color("#ffe49e")
	var _enabled: bool = true
	var _motion: Tween
	var _hovered: bool = false

	func set_enabled(enabled: bool) -> void:
		_enabled = enabled
		if not enabled:
			_hovered = false
			if cap != null:
				cap.position.y = 0.0
		_sync_materials(false)

	func set_hovered(hovered: bool) -> void:
		_hovered = hovered and _enabled
		_sync_materials(false)
		if not _hovered:
			set_pressed(false)

	func set_pressed(pressed: bool) -> void:
		if not _enabled and pressed:
			return
		if _motion != null:
			_motion.kill()
		var height: float = -0.0038 if (pressed and _enabled) else 0.0
		_sync_materials(pressed and _enabled)
		if is_inside_tree():
			_motion = create_tween()
			_motion.tween_property(cap, "position:y", height, 0.05 if pressed else 0.09)
		else:
			cap.position.y = height

	func _sync_materials(pressed: bool) -> void:
		if light_mat != null:
			if _enabled:
				light_mat.albedo_color = base_glow_color
				light_mat.emission = base_glow_color
				light_mat.emission_energy_multiplier = 2.2 if pressed else (1.55 if _hovered else 0.65)
			else:
				light_mat.albedo_color = Color("#2d3138")
				light_mat.emission = Color("#1e2126")
				light_mat.emission_energy_multiplier = 0.02
		if halo_mat != null:
			halo_mat.albedo_color.a = (0.65 if pressed else (0.48 if _hovered else 0.24)) if _enabled else 0.0
		if cap != null and cap.material_override is StandardMaterial3D:
			var cm: StandardMaterial3D = cap.material_override as StandardMaterial3D
			if _enabled:
				cm.albedo_color = base_cap_color.lightened(0.12) if _hovered else base_cap_color
				cm.emission_energy_multiplier = 0.62 if _hovered else 0.42
			else:
				cm.albedo_color = Color("#14171c")
				cm.emission_energy_multiplier = 0.0
		if legend_label != null:
			legend_label.modulate = (Color.WHITE if _hovered else base_text_color) if _enabled else Color("#4b525c")

	func on_pointer(_camera: Node, event: InputEvent, _hit: Vector3, _normal: Vector3, _shape: int) -> void:
		if not _enabled:
			return
		var click: InputEventMouseButton = event as InputEventMouseButton
		if click != null and click.button_index == MOUSE_BUTTON_LEFT:
			set_pressed(click.pressed)


func _make_bet_glow_mat(alpha: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = _surfaces.bet_spot_glow()
	mat.albedo_color = Color(1.0, 0.88, 0.52, alpha)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _material(tint: Color, roughness: float, metallic: float, energy: float = 0.0) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = roughness
	mat.metallic = metallic
	if energy > 0.0:
		mat.emission_enabled = true
		mat.emission = tint
		mat.emission_energy_multiplier = energy
	return mat


func _node(parent: Node3D, id: String, pos: Vector3) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = id
	node.position = pos
	parent.add_child(node)
	return node


func _marker(parent: Node3D, id: String, pos: Vector3) -> Marker3D:
	var marker: Marker3D = Marker3D.new()
	marker.name = id
	marker.position = pos
	parent.add_child(marker)
	return marker


func _part(parent: Node3D, id: String, pos: Vector3, mesh: Mesh, mat: StandardMaterial3D) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.name = id
	part.mesh = mesh
	part.material_override = mat
	part.position = pos
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


func _box(parent: Node3D, id: String, pos: Vector3, size: Vector3, mat: StandardMaterial3D,
		bevel: float = 0.002) -> MeshInstance3D:
	return _part(parent, id, pos, _geo.box(size, bevel), mat)


func _frame(parent: Node3D, id: String, pos: Vector3, outer: Vector2, inner: Vector2, depth: float,
		radius: float, inner_radius: float, mat: StandardMaterial3D) -> void:
	var mesh: Mesh = _geo.rounded_bezel_frame(outer, inner, depth, radius, inner_radius, 0.001)
	_part(parent, id, pos, mesh, mat).rotation.x = FLAT


func _label(parent: Node3D, id: String, pos: Vector3, caption: String, height: float, color: Color) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = id
	label.font = _font
	label.font_size = 96
	label.pixel_size = height / 96.0
	label.text = caption
	label.modulate = color
	label.outline_size = 0
	label.position = pos
	label.rotation.x = FLAT
	label.double_sided = false
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	parent.add_child(label)
	return label
