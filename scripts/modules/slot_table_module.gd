extends StationModuleBase
class_name SlotTableModule

## 左槽赌场老虎机专属「赔率与战绩副台」（"slot_machine"）：
## 挂载于 TearTableRoot/TableBay/ActiveTableModule，常驻胡桃木桌、绿绒垫、台灯与右侧 PityBowl 保持不动；
## 摆放精装黄铜框 3×3 五线赔率表立牌、本机战绩统计铭牌、双倍印章/润滑油摆件，并响应保底碗积分返现。

const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")
const ReelPrint = preload("res://scripts/slot/slot_reel_print.gd")
const Props = preload("res://scripts/scene/shop_prop_builder.gd")
const Catalog = preload("res://scripts/core/shop_catalog.gd")

const STAMP_FX_DURATION: float = 0.62
const PLAQUE_TEXT_WIDTH: float = 0.20

var _geo: Geometry = Geometry.new()
var _surfaces: Surfaces = Surfaces.new()
var _font: SystemFont

var _brass_mat: StandardMaterial3D
var _steel_mat: StandardMaterial3D
var _velvet_mat: StandardMaterial3D
var _ink_mat: StandardMaterial3D
var _crimson_lit: StandardMaterial3D
var _amber_lit: StandardMaterial3D

var _stats_label: Label3D
var _upgrade_summary_label: Label3D
var _stamp_root: Node3D
var _stamp_counter: Label3D
var _stamp_fx_time: float = 0.0
var _pulse_time: float = 0.0
var _stamp_prop: Node3D
var _pay_mat: StandardMaterial3D
var _wild_print: int = 0
var _active_bakers: Array[SubViewport] = []


func _ready() -> void:
	_init_materials()
	_build_table_props()
	_bake_paytable(_pay_mat)
	_refresh_stats()
	_sync_stamp()

	EventBus.slot_spin_finished.connect(_on_slot_spin_finished)
	EventBus.upgrade_state_changed.connect(_on_upgrade_state_changed)
	EventBus.trash_count_changed.connect(_on_trash_count_changed)
	EventBus.game_reset.connect(_on_game_reset)


func _exit_tree() -> void:
	for vp: SubViewport in _active_bakers:
		if is_instance_valid(vp):
			vp.queue_free()
	_active_bakers.clear()


func _on_mode_activated() -> void:
	_refresh_stats()
	_sync_stamp()
	GameState.update_table_state({
		"mode": GameModeRegistry.MODE_SLOT_MACHINE,
		"has_active": false,
		"ticket_flying": false,
	})


func _init_materials() -> void:
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Segoe UI", "Arial"])
	_font.font_weight = 800
	_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED

	_brass_mat = _make_mat("d89950", 0.30, 0.66, &"brushed")
	_steel_mat = _make_mat("3e4258", 0.36, 0.50, &"brushed")
	_velvet_mat = _make_mat("2b0d24", 0.90, 0.02)
	_ink_mat = _make_mat("110d18", 0.84, 0.05)
	_crimson_lit = _make_lit(Color("#ff2e63"), 1.15)
	_amber_lit = _make_lit(Color("#ff9f1c"), 1.05)


func _build_table_props() -> void:
	# 1) 桌垫两侧红金细霓虹镶边（不遮挡常驻胡桃木桌与右侧 PityBowl）
	for side: int in [-1, 1]:
		var mat_edge: StandardMaterial3D = _crimson_lit if side < 0 else _amber_lit
		_box(self, Vector3(0.0, 0.002, float(side) * 0.255), Vector3(0.84, 0.003, 0.006), mat_edge, 0.001)

	# 2) 中央略倾斜精装黄铜框 3×3 五线赔率表立牌（迎向 TableMarker 俯角 -60° 清晰易读）
	var stand: Node3D = Node3D.new()
	stand.name = "PaytableStand"
	stand.position = Vector3(0.04, 0.002, 0.090)
	add_child(stand)

	_box(stand, Vector3(0.0, 0.006, 0.0), Vector3(0.36, 0.012, 0.300), _steel_mat, 0.004)
	_box(stand, Vector3(0.0, 0.0135, 0.0), Vector3(0.35, 0.003, 0.290), _brass_mat, 0.001)

	# 转轴在板面上，最低点还要计入整块背板厚度在 Y 轴上的投影。
	var base_top: float = 0.015
	var board_size: Vector3 = Vector3(0.325, 0.425, 0.010)
	var tilt: float = deg_to_rad(72.0)
	var drop: float = board_size.y * 0.5 * cos(tilt) + board_size.z * sin(tilt)
	var board_pivot: Node3D = Node3D.new()
	board_pivot.name = "PaytableBoard"
	board_pivot.position.y = base_top + 0.005 + drop
	board_pivot.rotation.x = -tilt
	stand.add_child(board_pivot)

	# 水平支轴与底座、斜板背面相切。
	var radius: float = ((board_pivot.position.y - base_top) * sin(tilt) - board_size.z) / (1.0 + sin(tilt))
	var support: MeshInstance3D = MeshInstance3D.new()
	support.mesh = _geo.cylinder(radius, 0.28)
	support.material_override = _steel_mat
	support.rotation.z = PI * 0.5
	support.position.y = base_top + radius
	stand.add_child(support)

	_box(board_pivot, Vector3(0.0, 0.0, -board_size.z * 0.5), board_size, _brass_mat, 0.004)
	_box(board_pivot, Vector3(0.0, 0.0, 0.00125), Vector3(0.312, 0.412, 0.0025), _ink_mat, 0.001)

	var pay_mat: StandardMaterial3D = StandardMaterial3D.new()
	pay_mat.albedo_texture = ReelPrint.create_paytable_fallback_texture()
	pay_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pay_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_pay_mat = pay_mat

	var pay_quad: MeshInstance3D = MeshInstance3D.new()
	pay_quad.name = "PaytableArtwork"
	pay_quad.mesh = _geo.quad(Vector2(0.304, 0.404))
	pay_quad.material_override = pay_mat
	pay_quad.position = Vector3(0.0, 0.0, 0.0036)
	board_pivot.add_child(pay_quad)

	# 3) 左侧战绩统计与黑市改装铭牌
	var stats_plaque: Node3D = Node3D.new()
	stats_plaque.name = "SlotStatsPlaque"
	stats_plaque.position = Vector3(-0.31, 0.002, 0.04)
	stats_plaque.rotation.y = 0.24
	add_child(stats_plaque)

	_box(stats_plaque, Vector3(0.0, 0.008, 0.0), Vector3(0.25, 0.016, 0.26), _velvet_mat, 0.004)
	_box(stats_plaque, Vector3(0.0, 0.016, 0.0), Vector3(0.24, 0.004, 0.25), _brass_mat, 0.002)
	_box(stats_plaque, Vector3(0.0, 0.019, 0.0), Vector3(0.226, 0.004, 0.236), _ink_mat, 0.002)

	var header: Label3D = _make_label(stats_plaque, Vector3(0.0, 0.023, -0.088), "NEON 777 · 机台战绩", 0.022, Color("#f2d98c"))
	header.rotation.x = -PI * 0.5
	_fit_plaque_text(header, 0.022)
	_stats_label = _make_label(stats_plaque, Vector3(0.0, 0.023, -0.010), "", 0.018, Color("#ede4f5"))
	_stats_label.rotation.x = -PI * 0.5
	_upgrade_summary_label = _make_label(stats_plaque, Vector3(0.0, 0.023, 0.075), "", 0.014, Color("#6be8b8"))
	_upgrade_summary_label.rotation.x = -PI * 0.5
	_upgrade_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_upgrade_summary_label.width = PLAQUE_TEXT_WIDTH / _upgrade_summary_label.pixel_size

	# 4) 顶部轻提示牌（引导按 [2] 回机台 / [3] 去兑奖台）
	var guide: Label3D = _make_label(self, Vector3(0.02, 0.022, -0.290), "按 [2] 回到老虎机游玩 · 按 [3] 前往兑奖台兑换 TITO 凭条", 0.020, Color("#f2c882"))
	guide.rotation.x = -PI * 0.5
	# 遮住桌垫边缘的金色缝线，避免与提示字重叠。
	_box(self, Vector3(0.02, 0.008, -0.290), Vector3(0.58, 0.016, 0.042), _brass_mat, 0.003)
	_box(self, Vector3(0.02, 0.018, -0.290), Vector3(0.57, 0.004, 0.036), _ink_mat, 0.001)

	# 5) 狂热双倍印章实体摆件（持有充能时亮出，含红金充能呼吸与三拍重锤盖章高光）
	var props: Props = Props.new()
	_stamp_prop = Node3D.new()
	_stamp_prop.name = "SlotTableDoubleStamp"
	_stamp_prop.position = Vector3(-0.33, 0.002, -0.16)
	_stamp_prop.rotation.y = 0.30
	add_child(_stamp_prop)
	_stamp_root = props.build_stamp(_stamp_prop, true)
	_stamp_counter = _stamp_root.get_node_or_null("InkCase/ChargePlate/Charges") as Label3D
	_stamp_prop.visible = false



func _bake_paytable(target_mat: StandardMaterial3D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var vp: SubViewport = SubViewport.new()
	var canvas: Control = ReelPrint.paired_canvas(ReelPrint.create_paytable_canvas(2), ReelPrint.create_paytable_canvas(3))
	vp.size = Vector2i(canvas.size)
	vp.transparent_bg = false
	vp.disable_3d = true
	vp.gui_disable_input = true
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.add_child(canvas)
	add_child(vp)
	_active_bakers.append(vp)
	_finalize_paytable_bake(vp, target_mat.get_instance_id())


func _finalize_paytable_bake(vp: SubViewport, material_id: int) -> void:
	await RenderingServer.frame_post_draw
	if not is_instance_valid(self) or not is_instance_valid(vp):
		return
	await RenderingServer.frame_post_draw
	if not is_instance_valid(self) or not is_instance_valid(vp):
		return
	# Resolve after drawing so a pending bake cannot retain the material on teardown.
	var target_mat: StandardMaterial3D = instance_from_id(material_id) as StandardMaterial3D
	var vtex: ViewportTexture = vp.get_texture()
	if vtex != null and target_mat != null:
		var img: Image = vtex.get_image()
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			target_mat.albedo_texture = ImageTexture.create_from_image(img)
	_active_bakers.erase(vp)
	vp.queue_free()


func _fit_plaque_text(label: Label3D, max_height: float) -> void:
	var widest: float = 1.0
	for line: String in label.text.split("\n"):
		widest = maxf(widest, _font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x)
	label.pixel_size = minf(max_height / label.font_size, PLAQUE_TEXT_WIDTH / widest)


func _refresh_stats() -> void:
	var multiplier: int = 3 if GameState.has_upgrade(Catalog.ID_SLOT_WEIGHTED_LEVER) else 2
	if multiplier != _wild_print:
		_wild_print = multiplier
		ReelPrint.select_multiplier(_pay_mat, multiplier)
	if _stats_label != null:
		var hit_rate: float = (
			float(GameState.slot_wins_count) / float(GameState.slot_spins_count) * 100.0
			if GameState.slot_spins_count > 0
			else 0.0
		)
		_stats_label.text = "总转数: %d  |  命中率: %.1f%%\n单笔最高: $%d\n累计 TITO: $%d" % [
			GameState.slot_spins_count,
			hit_rate,
			GameState.slot_best_win,
			GameState.slot_total_tito_issued,
		]
		_fit_plaque_text(_stats_label, 0.018)
	if _upgrade_summary_label != null:
		var active_mods: Array[String] = []
		if GameState.has_upgrade(Catalog.ID_SLOT_TURBO_MOTOR):
			active_mods.append("涡轮")
		if GameState.has_upgrade(Catalog.ID_SLOT_WEIGHTED_LEVER):
			active_mods.append("配重3X")
		var blv: int = GameState.get_upgrade_level(Catalog.ID_SLOT_MAGNETIC_BRAKE)
		if blv > 0:
			active_mods.append("磁刹Lv%d" % blv)
		if GameState.has_upgrade(Catalog.ID_SLOT_HEAT_SENSOR):
			active_mods.append("热机仪")
		if GameState.slot_lucky_oil_charges > 0:
			active_mods.append("油×%d" % GameState.slot_lucky_oil_charges)
		if active_mods.is_empty():
			_upgrade_summary_label.text = "右台保险柜 [B]\n可购老虎机黑市改件"
		elif active_mods.size() > 2:
			# 优先在改件之间换行，避免把磁刹和等级拆开。
			_upgrade_summary_label.text = "已装改件: %s\n%s" % [
				" · ".join(active_mods.slice(0, 2)), " · ".join(active_mods.slice(2))
			]
		else:
			_upgrade_summary_label.text = "已装改件: " + " · ".join(active_mods)


func _process(delta: float) -> void:
	if not is_mode_active:
		return
	if _stamp_prop == null or not _stamp_prop.visible:
		return
	_pulse_time += delta
	_stamp_fx_time = maxf(0.0, _stamp_fx_time - delta)
	Props.sample_motion(_stamp_root, Props.live_phase(_stamp_fx_time, STAMP_FX_DURATION), _pulse_time)
	if _stamp_fx_time <= 0 and GameState.double_stamp_charges <= 0:
		_stamp_prop.hide()


func _sync_stamp() -> void:
	var charges: int = GameState.double_stamp_charges
	if _stamp_prop != null:
		if charges > 0:
			_stamp_prop.visible = true
		elif _stamp_fx_time <= 0 or DisplayServer.get_name() == "headless":
			_stamp_prop.visible = false
	if _stamp_counter != null:
		_stamp_counter.text = "余 %d" % charges
		_stamp_counter.pixel_size = minf(24.0 / 64.0, 86.0 / _stamp_counter.font.get_string_size(
			_stamp_counter.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x)


func _on_mode_deactivated() -> void:
	_stop_press()


func _stop_press() -> void:
	_stamp_fx_time = 0.0
	if _stamp_root != null:
		Props.sample_motion(_stamp_root, 0)
	_sync_stamp()


func _on_slot_spin_finished(result: SlotSpinResult) -> void:
	_refresh_stats()
	if not is_mode_active or result == null or result.payout_multiplier != 2 or result.total_payout <= 0:
		return
	_stamp_fx_time = STAMP_FX_DURATION
	_sync_stamp()
	if DisplayServer.get_name() != "headless":
		_stamp_prop.show()


func _on_upgrade_state_changed(_item_id: String, _value: int) -> void:
	_refresh_stats()
	_sync_stamp()


func _on_trash_count_changed(_count: int) -> void:
	_refresh_stats()


func _on_game_reset() -> void:
	_refresh_stats()
	_stop_press()


func _make_mat(hex: String, roughness: float, metallic: float, grain: StringName = &"") -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.roughness = roughness
	mat.metallic = metallic
	if grain != &"":
		_surfaces.apply(mat, grain, 0.10)
	return mat


func _make_lit(col: Color, energy: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.25
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = energy
	return mat


func _box(parent: Node3D, pos: Vector3, sz: Vector3, mat: StandardMaterial3D, bevel: float = 0.003) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.position = pos
	part.mesh = _geo.box(sz, bevel)
	part.material_override = mat
	parent.add_child(part)
	return part


func _make_label(parent: Node3D, pos: Vector3, text_str: String, h: float, col: Color) -> Label3D:
	var lbl: Label3D = Label3D.new()
	lbl.position = pos
	lbl.font = _font
	lbl.font_size = 128
	lbl.pixel_size = h / 128.0
	lbl.modulate = col
	lbl.outline_size = 0
	lbl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	lbl.double_sided = false
	lbl.text = text_str
	parent.add_child(lbl)
	return lbl
