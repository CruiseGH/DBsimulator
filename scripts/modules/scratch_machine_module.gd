extends StationModuleBase
class_name ScratchMachineModule

## 中槽高面额刮刮乐售票柜（"scratch_off"）：
## 坐落于 VendingMachineRoot/MachineBay/ActiveMachineModule（外形包络约 1.44 × 1.98 × 0.72 m），
## 采用黑金装甲 + 深祖母绿烤漆 + 拉丝黄铜/镀铬装饰 + 绿金霓虹灯管；
## 完整支持 3 列大尺寸刮刮乐（$5 / $10 / $20）、BUY 1 / BUY 5 / PLAY ALL、
## $10/$20/$50 与 high_bill_module $100/$500 投钞、deal_scanner 透视与强制换新卷、
## lucky_magnet 优势抽卡与 StationModuleBase 热切换休眠。

const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")
const CardPrint = preload("res://scripts/scratch/scratch_card_print.gd")
const Catalog = preload("res://scripts/core/shop_catalog.gd")
const Props = preload("res://scripts/scene/shop_prop_builder.gd")

const BILL_DEFAULT: Array[int] = [10, 20, 50]
const BILL_HIGH_TIER: Array[int] = [100, 500]
const MAX_PLAY_ALL_BATCH: int = 20
const STACK_LIMIT: int = 18
const FEED_INTERVAL: float = 0.065
const FLIGHT_TIME: float = 0.28
const ROLL_STACK_BOTTOM_Y: float = 1.00
const ROLL_STACK_MAX_H: float = 0.23

const EMERALD_NEON: Color = Color("#18e08e")
const GOLD_NEON: Color = Color("#ffd24c")
const WARM_IVORY: Color = Color("#fff4d2")
const ALERT_RED: Color = Color("#ff4769")
const FRONT_Z: float = 0.36
const NOTE_SLOT_POS: Vector3 = Vector3(0.405, 0.655, FRONT_Z + 0.095)

var _geo: Geometry = Geometry.new()
var _surfaces: Surfaces = Surfaces.new()
var _font: SystemFont

var _themes: Array[ScratchThemes.ScratchThemeData] = []
var _pools: Array[ScratchDealPool] = []
var _roll_numbers: Array[int] = []

var _obsidian_mat: StandardMaterial3D
var _emerald_lacquer_mat: StandardMaterial3D
var _steel_mat: StandardMaterial3D
var _chrome_mat: StandardMaterial3D
var _brass_mat: StandardMaterial3D
var _ink_mat: StandardMaterial3D
var _polymer_mat: StandardMaterial3D
var _rubber_mat: StandardMaterial3D
var _emerald_lit: StandardMaterial3D
var _gold_lit: StandardMaterial3D
var _glass_mat: StandardMaterial3D
var _active_frame_mat: StandardMaterial3D
var _idle_frame_mat: StandardMaterial3D
var _card_edge_mat: StandardMaterial3D

var _frames: Array[MeshInstance3D] = []
var _stock_labels: Array[Label3D] = []
var _roll_meshes: Array[MeshInstance3D] = []
var _cover_mats: Array[StandardMaterial3D] = []
var _scanner_roots: Array[Node3D] = []
var _scanner_labels: Array[Label3D] = []
var _scanner_led_mats: Array[StandardMaterial3D] = []

var _wallet_label: Label3D
var _status_label: Label3D
var _credit_label: Label3D
var _force_reload_root: Node3D
var _force_reload_caption: Label3D
var _reload_blank_plate: Node3D
var _bill_default_group: Node3D
var _bill_upgraded_group: Node3D
var _high_bill_led_mat: StandardMaterial3D
var _high_bill_led_halo: MeshInstance3D
var _high_bill_tween: Tween
var _magnet_root: Node3D
var _magnet_lv1: Node3D
var _magnet_lv2: Node3D

var _chute_prompt: Label3D
var _chute_pickup: Area3D
var _chute_pickup_shape: CollisionShape3D
var _chute_stack: Array[Node3D] = []
var _chute_count: int = 0
var _chute_hovered: bool = false

var _selected: int = 0
var _at_machine: bool = true
var _dispensing: bool = false
var _hovered_cap: MeshInstance3D = null
var _cap_rest_z: Dictionary = {}
var _cap_base_glow: Dictionary = {}
var _cap_hover_glow: Dictionary = {}
var _active_bakers: Array[SubViewport] = []


func _ready() -> void:
	_init_materials()
	_themes = ScratchThemes.create_all()
	for theme: ScratchThemes.ScratchThemeData in _themes:
		_pools.append(ScratchDealPool.new(theme))
		_roll_numbers.append(1)

	_build_cabinet_shell()
	_build_marquee()
	for i: int in range(_themes.size()):
		_build_column(i, _themes[i])
	_build_control_console()
	_build_chute()
	_build_lucky_magnet_mount()

	_select_column_internal(0, false)
	_update_cash_display(GameState.cash, 0)
	_update_credit_display(GameState.machine_credit)
	_sync_upgrades()

	EventBus.money_changed.connect(_update_cash_display)
	EventBus.machine_credit_changed.connect(_update_credit_display)
	EventBus.station_changed.connect(_on_station_changed)
	EventBus.upgrade_state_changed.connect(_on_upgrade_state_changed)
	EventBus.game_reset.connect(_on_game_reset)

	_at_machine = GameState.current_station == "machine"


func _exit_tree() -> void:
	_free_bakers()
	if _hovered_cap != null or _chute_hovered:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func can_switch_away() -> bool:
	return not _dispensing


func _on_mode_activated() -> void:
	_at_machine = GameState.current_station == "machine"
	_sync_upgrades()
	_update_cash_display(GameState.cash, 0)
	_update_credit_display(GameState.machine_credit)
	for i: int in range(_pools.size()):
		_refresh_column_display(i)
	_sync_chute_pickup()
	_refresh_status()


func _on_mode_deactivated() -> void:
	_at_machine = false
	_clear_hover()
	_leave_chute()


#region Public / Testable API

func get_selected_column() -> int:
	return _selected


func get_pool(index: int) -> ScratchDealPool:
	if index < 0 or index >= _pools.size():
		return null
	return _pools[index]


func get_roll_number(index: int) -> int:
	if index < 0 or index >= _roll_numbers.size():
		return 0
	return _roll_numbers[index]


func get_scanner_text(index: int) -> String:
	if index < 0 or index >= _scanner_labels.size():
		return ""
	return _scanner_labels[index].text


func is_high_bill_upgraded() -> bool:
	return _bill_upgraded_group != null and _bill_upgraded_group.visible


func get_active_baker_count() -> int:
	return _active_bakers.size()


func get_chute_card_count() -> int:
	return _chute_count


func select_column(index: int, play_sfx: bool = false) -> void:
	_select_column_internal(index, play_sfx)


func insert_bill_amount(amount: int) -> bool:
	return _insert_bill(amount)


## 同步购票接口（无头测试及快速调用安全使用；运行时通过 _buy_cards 播放完整出票动画）。
func buy_cards_immediate(requested_count: int) -> Array[ScratchCardData]:
	if _dispensing or _selected < 0 or _selected >= _pools.size():
		return []
	var theme: ScratchThemes.ScratchThemeData = _themes[_selected]
	var affordable: int = floori(float(GameState.machine_credit) / float(theme.price))
	if affordable <= 0:
		return []
	var count: int = clampi(requested_count, 1, mini(affordable, MAX_PLAY_ALL_BATCH))
	var pool: ScratchDealPool = _pools[_selected]
	if pool.get_remaining_count() <= 0:
		pool.reset_roll()
		_roll_numbers[_selected] += 1
	var adv: float = GameState.get_lucky_magnet_advantage_chance()
	var drawn: Array[ScratchCardData] = pool.draw_cards(count, adv)
	if not GameState.add_dispensed_scratch_cards(drawn):
		return []
	_chute_count += drawn.size()
	for _c: ScratchCardData in drawn:
		_spawn_chute_card_static(_selected)
	_refresh_column_display(_selected)
	_sync_chute_pickup()
	_refresh_status()
	EventBus.deal_updated.emit(_selected, pool.get_remaining_count(), pool.get_remaining_jackpot_count())
	return drawn


func force_reload_column(column_index: int) -> bool:
	if _dispensing or column_index < 0 or column_index >= _pools.size():
		return false
	if not GameState.has_upgrade(Catalog.ID_DEAL_SCANNER):
		return false
	if not GameState.pay_force_reload(Catalog.FORCE_RELOAD_COST):
		if _status_label != null:
			_status_label.text = "现金不足"
		EventBus.toast_requested.emit("现金不足，强制换新卷需要 $%d" % Catalog.FORCE_RELOAD_COST, "normal")
		return false
	_pools[column_index].reset_roll()
	_roll_numbers[column_index] += 1
	EventBus.sfx_requested.emit("magazine_reload", randf_range(0.96, 1.04))
	_refresh_column_display(column_index)
	EventBus.deal_updated.emit(
		column_index,
		_pools[column_index].get_remaining_count(),
		_pools[column_index].get_remaining_jackpot_count()
	)
	EventBus.toast_requested.emit("%s 已更换至第 %d 卷（满卷）" % [_themes[column_index].display_name, _roll_numbers[column_index]], "normal")
	_refresh_status()
	return true


func collect_chute_cards() -> void:
	_collect_chute_cards()

#endregion


#region Cabinet & Visual Construction

func _init_materials() -> void:
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Segoe UI", "Arial"])
	_font.font_weight = 800

	_obsidian_mat = _make_mat("12151e", 0.36, 0.38, &"powder")
	_emerald_lacquer_mat = _make_mat("0d3d2e", 0.32, 0.42, &"powder")
	_steel_mat = _make_mat("2f3644", 0.34, 0.54, &"brushed")
	_chrome_mat = _make_mat("ccd5e6", 0.16, 0.90, &"chrome")
	_brass_mat = _make_mat("d9a446", 0.28, 0.72, &"brushed")
	_ink_mat = _make_mat("090b12", 0.85, 0.05)
	_polymer_mat = _make_mat("181c24", 0.68, 0.08, &"polymer")
	_rubber_mat = _make_mat("15191f", 0.88, 0.0, &"rubber_rib")
	_emerald_lit = _make_lit(EMERALD_NEON, 1.55)
	_gold_lit = _make_lit(GOLD_NEON, 1.48)
	_active_frame_mat = _make_lit(GOLD_NEON, 1.25)
	_idle_frame_mat = _brass_mat
	_card_edge_mat = _make_mat("e6c873", 0.30, 0.68)

	_glass_mat = StandardMaterial3D.new()
	_glass_mat.albedo_texture = _surfaces.acrylic_sheen(Vector2i(128, 256), 0.14, 0.12)
	_glass_mat.albedo_color = Color(0.84, 0.98, 0.92, 0.46)
	_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glass_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED


func _build_cabinet_shell() -> void:
	# 主柜体包络：1.44 × 1.98 × 0.72 m，紧贴中槽常驻 StaticBayBase
	_box(self, Vector3(0.0, 1.02, 0.0), Vector3(1.42, 1.84, 0.72), _obsidian_mat, 0.032)
	# 深祖母绿烤漆镶板（左右侧板与前面板主腔）
	_box(self, Vector3(0.0, 1.03, 0.352), Vector3(1.34, 1.72, 0.026), _emerald_lacquer_mat, 0.012)
	for side: int in [-1, 1]:
		_box(self, Vector3(side * 0.712, 1.02, 0.0), Vector3(0.016, 1.66, 0.56), _emerald_lacquer_mat, 0.008)
		_box(self, Vector3(side * 0.718, 1.02, 0.0), Vector3(0.008, 1.58, 0.48), _brass_mat, 0.004)

	# 底部防踢底座 + 顶部金属冠檐
	_box(self, Vector3(0.0, 0.088, 0.01), Vector3(1.38, 0.084, 0.70), _ink_mat, 0.012)
	_box(self, Vector3(0.0, 0.140, 0.365), Vector3(1.36, 0.016, 0.044), _brass_mat, 0.004)
	_box(self, Vector3(0.0, 1.955, 0.01), Vector3(1.44, 0.050, 0.72), _steel_mat, 0.012)
	_box(self, Vector3(0.0, 1.928, 0.368), Vector3(1.40, 0.012, 0.040), _brass_mat, 0.003)

	# 四角底座支撑脚
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			var foot: Vector3 = Vector3(sx * 0.58, 0.0, sz * 0.26)
			_rod(self, foot, foot + Vector3.UP * 0.048, 0.046, _ink_mat)
			_rod(self, foot + Vector3.UP * 0.02, foot + Vector3.UP * 0.052, 0.032, _brass_mat)

	# 两侧祖母绿（左） + 鎏金色（右）竖向霓虹导轨立柱
	for side: int in [-1, 1]:
		var neon_mat: StandardMaterial3D = _emerald_lit if side < 0 else _gold_lit
		var neon_col: Color = EMERALD_NEON if side < 0 else GOLD_NEON
		var rx: float = side * 0.692
		_box(self, Vector3(rx, 1.02, FRONT_Z + 0.02), Vector3(0.058, 1.76, 0.072), _steel_mat, 0.012)
		_box(self, Vector3(rx, 1.02, FRONT_Z + 0.054), Vector3(0.030, 1.66, 0.014), _ink_mat, 0.003)
		_rod(self, Vector3(rx, 0.22, FRONT_Z + 0.062), Vector3(rx, 1.82, FRONT_Z + 0.062), 0.0095, neon_mat)
		_halo(self, Vector3(rx, 1.02, FRONT_Z + 0.072), Vector2(0.14, 1.88), neon_col)
		for cy: float in [0.21, 0.84, 1.62, 1.84]:
			_box(self, Vector3(rx, cy, FRONT_Z + 0.062), Vector3(0.054, 0.024, 0.022), _brass_mat, 0.004)

	# 展窗区深色背腔与上下镀铬/黄铜分隔压条
	_box(self, Vector3(0.0, 1.24, FRONT_Z + 0.012), Vector3(1.31, 0.78, 0.028), _ink_mat, 0.010)
	_box(self, Vector3(0.0, 1.635, FRONT_Z + 0.024), Vector3(1.33, 0.016, 0.040), _brass_mat, 0.004)
	_box(self, Vector3(0.0, 0.845, FRONT_Z + 0.024), Vector3(1.33, 0.016, 0.040), _brass_mat, 0.004)
	_box(self, Vector3(0.0, 0.432, FRONT_Z + 0.022), Vector3(1.33, 0.012, 0.036), _chrome_mat, 0.003)


func _build_marquee() -> void:
	var mq: Node3D = Node3D.new()
	mq.name = "HighLimitMarquee"
	mq.position = Vector3(0.0, 1.79, FRONT_Z + 0.055)
	add_child(mq)

	_box(mq, Vector3(0.0, 0.0, -0.024), Vector3(1.34, 0.27, 0.12), _obsidian_mat, 0.012)
	_mesh(mq, Vector3(0.0, 0.146, 0.026), _geo.visor(1.42, 0.032, 0.16, 0.012, 0.014), _steel_mat)
	_box(mq, Vector3(0.0, 0.128, 0.102), Vector3(1.36, 0.008, 0.010), _brass_mat, 0.002)
	_mesh(mq, Vector3(0.0, 0.0, 0.046), _geo.beveled_frame(Vector2(1.33, 0.26), Vector2(1.25, 0.195), 0.040, 0.008), _brass_mat)
	_box(mq, Vector3(0.0, 0.0, 0.028), Vector3(1.25, 0.195, 0.012), _ink_mat, 0.002)

	var marquee_mat: StandardMaterial3D = _make_marquee_fallback_material()
	var art: MeshInstance3D = _mesh(mq, Vector3(0.0, 0.0, 0.038), _geo.quad(Vector2(1.24, 0.188)), marquee_mat)
	art.name = "MarqueeArtwork"
	_bake_marquee_plate(marquee_mat)

	var lens: MeshInstance3D = _mesh(mq, Vector3(0.0, 0.0, 0.062), _geo.quad(Vector2(1.25, 0.194)), _glass_mat)
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_box(mq, Vector3(0.0, -0.132, 0.064), Vector3(1.26, 0.008, 0.012), _emerald_lit, 0.002)
	_halo(mq, Vector3(0.0, -0.132, 0.072), Vector2(1.34, 0.10), EMERALD_NEON)


func _build_column(index: int, theme: ScratchThemes.ScratchThemeData) -> void:
	var col: Node3D = Node3D.new()
	col.name = "ScratchColumn_%d" % (index + 1)
	col.position = Vector3((index - 1) * 0.425, 0.0, FRONT_Z)
	add_child(col)

	# 列外框（选中时点亮鎏金发光框）
	var frame: MeshInstance3D = _box(col, Vector3(0.0, 1.24, 0.026), Vector3(0.402, 0.752, 0.036), _idle_frame_mat, 0.012)
	frame.name = "ColumnFrame_%d" % index
	_frames.append(frame)
	_box(col, Vector3(0.0, 1.24, 0.044), Vector3(0.382, 0.730, 0.024), _ink_mat, 0.008)

	# 顶部大尺寸斜坡透明展窗（微倾展示刮刮卡封面）
	var slope: Node3D = Node3D.new()
	slope.name = "DisplayWindow"
	slope.position = Vector3(0.0, 1.41, 0.066)
	slope.rotation.x = -0.11
	col.add_child(slope)

	_box(slope, Vector3(0.0, 0.0, -0.006), Vector3(0.326, 0.380, 0.012), _steel_mat, 0.004)
	_box(slope, Vector3(0.0, 0.0, 0.001), Vector3(0.312, 0.366, 0.006), _brass_mat, 0.002)

	var cover_mat: StandardMaterial3D = StandardMaterial3D.new()
	cover_mat.albedo_color = Color.WHITE
	cover_mat.albedo_texture = CardPrint.create_fallback_texture(theme, CardPrint.Plate.COVER)
	cover_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	cover_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cover_mats.append(cover_mat)
	_bake_cover_plate(theme, cover_mat)

	var cover_quad: MeshInstance3D = _mesh(slope, Vector3(0.0, 0.0, 0.006), _geo.quad(Vector2(0.296, 0.352)), cover_mat)
	cover_quad.name = "CoverArtwork"
	var window_glass: MeshInstance3D = _mesh(slope, Vector3(0.0, 0.0, 0.011), _geo.quad(Vector2(0.308, 0.362)), _glass_mat)
	window_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 点击整个展窗即可选中该列刮刮乐
	_pickable(cover_quad, "SelectWindow_%d" % index, Vector2(0.34, 0.39), _select_column_internal.bind(index, true), 0.012)

	# 中部卷筒/卡叠余量可视化视窗（随 ScratchDealPool.get_remaining_count() 动态缩放高度）
	_box(col, Vector3(0.0, 1.115, 0.056), Vector3(0.344, 0.250, 0.014), _polymer_mat, 0.004)
	_box(col, Vector3(-0.085, 1.115, 0.064), Vector3(0.140, 0.236, 0.010), _ink_mat, 0.002)

	var roll_mat: StandardMaterial3D = _make_mat(theme.primary_color.lightened(0.12).to_html(false), 0.42, 0.35)
	roll_mat.emission_enabled = true
	roll_mat.emission = theme.accent_color
	roll_mat.emission_energy_multiplier = 0.22
	var roll_mesh: MeshInstance3D = _box(
		col,
		Vector3(-0.085, ROLL_STACK_BOTTOM_Y + ROLL_STACK_MAX_H * 0.5, 0.068),
		Vector3(0.118, ROLL_STACK_MAX_H, 0.018),
		roll_mat,
		0.002
	)
	roll_mesh.name = "RollStackVisual_%d" % index
	_roll_meshes.append(roll_mesh)

	var roll_glass: MeshInstance3D = _mesh(col, Vector3(-0.085, 1.115, 0.080), _geo.quad(Vector2(0.138, 0.234)), _glass_mat)
	roll_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 右侧价格、最高头奖与余量信息
	_label(col, Vector3(0.072, 1.186, 0.072), "$%d" % theme.price, 0.056, GOLD_NEON)
	_label(col, Vector3(0.072, 1.124, 0.072), "头奖 $%s" % CardPrint._format_int(theme.top_prize), 0.024, Color("#7effc8"))
	var stock_lbl: Label3D = _label(col, Vector3(0.072, 1.058, 0.072), "", 0.024, Color("#ecf2ff"))
	stock_lbl.name = "StockLabel_%d" % index
	_stock_labels.append(stock_lbl)

	# 底部选列发光按钮
	_add_button(
		col,
		"SelectCol_%d" % index,
		Vector2(0.0, 0.922),
		Vector2(0.320, 0.056),
		"选择 $%d · %s" % [theme.price, theme.display_name],
		0.026,
		_select_column_internal.bind(index, true),
		Color("#0e5c45"),
		EMERALD_NEON,
		0.058
	)

	# 2A 票仓扫描仪外挂读数条（购买 deal_scanner 后显示）
	var scan_root: Node3D = Node3D.new()
	scan_root.name = "ScratchScanner_%d" % index
	scan_root.position = Vector3(0.0, 1.258, 0.088)
	scan_root.visible = false
	col.add_child(scan_root)
	_box(scan_root, Vector3.ZERO, Vector3(0.356, 0.044, 0.016), _polymer_mat, 0.004)
	_box(scan_root, Vector3(0.0, 0.0, 0.008), Vector3(0.332, 0.032, 0.004), _ink_mat, 0.001)
	var led_mat: StandardMaterial3D = _make_lit(EMERALD_NEON, 1.55)
	var led_dome: MeshInstance3D = _mesh(scan_root, Vector3(-0.146, 0.0, 0.012), _geo.dome(0.006, 0.005), led_mat)
	led_dome.rotation.x = PI * 0.5
	var scan_lbl: Label3D = _label(scan_root, Vector3(0.012, 0.0, 0.013), "", 0.023, EMERALD_NEON)
	scan_lbl.outline_size = 6
	scan_lbl.outline_modulate = Color("#061014")
	_scanner_roots.append(scan_root)
	_scanner_labels.append(scan_lbl)
	_scanner_led_mats.append(led_mat)

	_refresh_column_display(index)


func _build_control_console() -> void:
	var console: Node3D = Node3D.new()
	console.name = "ControlConsole"
	console.position = Vector3(0.0, 0.0, FRONT_Z)
	add_child(console)

	# 左侧购卡面板（BUY 1 / BUY 5 / PLAY ALL + 换新卷）
	_box(console, Vector3(-0.245, 0.640, 0.026), Vector3(0.790, 0.370, 0.068), _steel_mat, 0.014)
	_box(console, Vector3(-0.245, 0.640, 0.030), Vector3(0.768, 0.350, 0.068), _ink_mat, 0.012)
	_box(console, Vector3(-0.245, 0.768, 0.064), Vector3(0.730, 0.058, 0.008), _polymer_mat, 0.003)
	_wallet_label = _label(console, Vector3(-0.445, 0.768, 0.072), "现金 $100", 0.036, GOLD_NEON)
	_status_label = _label(console, Vector3(-0.065, 0.768, 0.072), "请投钞", 0.036, EMERALD_NEON)
	_box(console, Vector3(-0.265, 0.768, 0.070), Vector3(0.004, 0.036, 0.003), _brass_mat, 0.0)

	_add_button(
		console,
		"BuyOne",
		Vector2(-0.505, 0.642),
		Vector2(0.184, 0.118),
		"BUY 1",
		0.044,
		_buy_cards.bind(1),
		Color("#0f7a53"),
		EMERALD_NEON,
		0.064
	)
	_add_button(
		console,
		"BuyFive",
		Vector2(-0.295, 0.642),
		Vector2(0.194, 0.118),
		"BUY 5",
		0.044,
		_buy_cards.bind(5),
		Color("#b87c14"),
		GOLD_NEON,
		0.064
	)
	_add_button(
		console,
		"PlayAll",
		Vector2(-0.025, 0.642),
		Vector2(0.304, 0.118),
		"PLAY ALL",
		0.052,
		_buy_cards.bind(-1),
		Color("#d61c3c"),
		Color("#ff4769"),
		0.064
	)
	_halo(console, Vector3(-0.025, 0.642, 0.082), Vector2(0.42, 0.18), Color("#ff3b5c"))

	# 扫描仪解锁的付费强制换新卷按钮
	_reload_blank_plate = Node3D.new()
	_reload_blank_plate.name = "ReloadBlankPlate"
	console.add_child(_reload_blank_plate)
	_box(_reload_blank_plate, Vector3(-0.245, 0.512, 0.064), Vector3(0.710, 0.054, 0.008), _steel_mat, 0.004)
	_label(_reload_blank_plate, Vector3(-0.245, 0.512, 0.070), "HIGH-LIMIT ROLL DISPENSER", 0.020, Color("#8894a8"))

	_force_reload_root = Node3D.new()
	_force_reload_root.name = "ForceReloadRoot"
	_force_reload_root.visible = false
	console.add_child(_force_reload_root)
	_force_reload_caption = _add_button(
		_force_reload_root,
		"ForceReload",
		Vector2(-0.245, 0.512),
		Vector2(0.420, 0.046),
		"强制换新卷 $%d" % Catalog.FORCE_RELOAD_COST,
		0.028,
		func() -> void: force_reload_column(_selected),
		Color("#185c52"),
		EMERALD_NEON,
		0.064
	)

	# 右侧验钞器面板（默认 $10/$20/$50；拥有 high_bill_module 后点亮金灯并升级显示 $100/$500）
	_box(console, Vector3(0.405, 0.640, 0.026), Vector3(0.474, 0.370, 0.074), _steel_mat, 0.014)
	_box(console, Vector3(0.405, 0.768, 0.064), Vector3(0.432, 0.064, 0.012), _brass_mat, 0.004)
	_box(console, Vector3(0.405, 0.768, 0.068), Vector3(0.418, 0.052, 0.010), _ink_mat, 0.002)
	_credit_label = _label(console, Vector3(0.405, 0.768, 0.076), "CREDIT: $00", 0.038, EMERALD_NEON)

	# 验钞入口模块与大面额金色状态灯
	_box(console, Vector3(0.405, 0.665, 0.066), Vector3(0.430, 0.110, 0.016), _polymer_mat, 0.006)
	_label(console, Vector3(0.375, 0.695, 0.078), "INSERT BILL", 0.022, EMERALD_NEON)

	_high_bill_led_mat = _make_mat("3a311e", 0.32, 0.20)
	_rod(console, Vector3(0.585, 0.695, 0.074), Vector3(0.585, 0.695, 0.080), 0.007, _brass_mat)
	var led: MeshInstance3D = _mesh(console, Vector3(0.585, 0.695, 0.080), _geo.dome(0.005, 0.0045), _high_bill_led_mat)
	led.name = "HighBillGoldLed"
	led.rotation.x = PI * 0.5
	_high_bill_led_halo = _halo(console, Vector3(0.585, 0.695, 0.086), Vector2(0.044, 0.044), GOLD_NEON)
	_high_bill_led_halo.name = "HighBillGoldHalo"
	_high_bill_led_halo.visible = false

	var slot_rim: MeshInstance3D = _mesh(
		console,
		Vector3(0.405, 0.646, 0.080),
		_geo.rounded_bezel_frame(Vector2(0.340, 0.026), Vector2(0.324, 0.012), 0.010, 0.004, 0.002, 0.0012, 5),
		_emerald_lit
	)
	slot_rim.name = "BillSlotRim"
	_box(console, Vector3(0.405, 0.646, 0.076), Vector3(0.326, 0.014, 0.008), _ink_mat, 0.0)
	_pickable(slot_rim, "BillSlot", Vector2(0.38, 0.095), func() -> void: _insert_bill(20), 0.010)

	# 默认快捷投钞键：$10 / $20 / $50
	_bill_default_group = Node3D.new()
	_bill_default_group.name = "BillButtonsDefault"
	console.add_child(_bill_default_group)
	for i: int in range(BILL_DEFAULT.size()):
		var amt: int = BILL_DEFAULT[i]
		_add_button(
			_bill_default_group,
			"Bill_%d" % amt,
			Vector2(0.405 + (i - 1) * 0.140, 0.526),
			Vector2(0.114, 0.056),
			"$%d" % amt,
			0.032,
			func() -> void: _insert_bill(amt),
			Color("#0e6b58"),
			EMERALD_NEON,
			0.064
		)

	# 升级后快捷投钞键（上排 $10/$20/$50 + 下排鎏金 $100/$500）
	_bill_upgraded_group = Node3D.new()
	_bill_upgraded_group.name = "BillButtonsUpgraded"
	_bill_upgraded_group.visible = false
	console.add_child(_bill_upgraded_group)
	for i: int in range(BILL_DEFAULT.size()):
		var amt: int = BILL_DEFAULT[i]
		_add_button(
			_bill_upgraded_group,
			"BillUpBase_%d" % amt,
			Vector2(0.405 + (i - 1) * 0.140, 0.560),
			Vector2(0.114, 0.044),
			"$%d" % amt,
			0.028,
			func() -> void: _insert_bill(amt),
			Color("#0e6b58"),
			EMERALD_NEON,
			0.064
		)
	for i: int in range(BILL_HIGH_TIER.size()):
		var amt: int = BILL_HIGH_TIER[i]
		var bx: float = 0.405 + (float(i) - 0.5) * 0.208
		_add_button(
			_bill_upgraded_group,
			"BillUpHigh_%d" % amt,
			Vector2(bx, 0.494),
			Vector2(0.184, 0.048),
			"$%d (+$15)" % amt,
			0.024,
			func() -> void: _insert_bill(amt),
			Color("#a86e10"),
			GOLD_NEON,
			0.064
		)


func _build_chute() -> void:
	var chute: Node3D = Node3D.new()
	chute.name = "ScratchChute"
	chute.position = Vector3(0.0, 0.0, FRONT_Z)
	add_child(chute)

	_box(chute, Vector3(0.0, 0.300, 0.022), Vector3(1.22, 0.210, 0.056), _steel_mat, 0.014)
	_box(chute, Vector3(0.0, 0.300, 0.048), Vector3(1.16, 0.172, 0.030), _ink_mat, 0.004)
	_box(chute, Vector3(0.0, 0.396, 0.058), Vector3(1.10, 0.008, 0.010), _gold_lit, 0.002)

	# 托盘与护边
	_box(chute, Vector3(0.0, 0.182, 0.185), Vector3(1.22, 0.038, 0.360), _obsidian_mat, 0.012)
	_box(chute, Vector3(0.0, 0.214, 0.354), Vector3(1.22, 0.064, 0.028), _steel_mat, 0.008)
	_box(chute, Vector3(0.0, 0.246, 0.356), Vector3(1.20, 0.010, 0.032), _brass_mat, 0.004)
	_box(chute, Vector3(0.0, 0.201, 0.188), Vector3(1.14, 0.003, 0.302), _rubber_mat, 0.001)
	for side: int in [-1, 1]:
		_box(chute, Vector3(side * 0.592, 0.236, 0.185), Vector3(0.036, 0.088, 0.350), _steel_mat, 0.006)
		_box(chute, Vector3(side * 0.592, 0.282, 0.185), Vector3(0.038, 0.008, 0.350), _brass_mat, 0.002)

	_chute_prompt = _label(chute, Vector3(0.0, 0.304, 0.095), "", 0.046, GOLD_NEON)
	_chute_prompt.name = "PickupHint"
	_chute_prompt.visible = false

	_chute_pickup = Area3D.new()
	_chute_pickup.name = "ChutePickupArea"
	_chute_pickup.position = Vector3(0.0, 0.236, 0.205)
	_chute_pickup.collision_mask = 0
	_chute_pickup.input_ray_pickable = false
	var box_s: BoxShape3D = BoxShape3D.new()
	box_s.size = Vector3(0.56, 0.10, 0.28)
	_chute_pickup_shape = CollisionShape3D.new()
	_chute_pickup_shape.shape = box_s
	_chute_pickup_shape.disabled = true
	_chute_pickup.add_child(_chute_pickup_shape)
	chute.add_child(_chute_pickup)
	_chute_pickup.mouse_entered.connect(_hover_chute)
	_chute_pickup.mouse_exited.connect(_leave_chute)
	_chute_pickup.input_event.connect(_on_chute_input_event)


func _build_lucky_magnet_mount() -> void:
	_magnet_root = Node3D.new()
	_magnet_root.name = "LuckyMagnetMount"
	_magnet_root.position = Vector3(0.730, 1.32, FRONT_Z + 0.02)
	_magnet_root.rotation = Vector3(0.0, -0.18, -PI * 0.5)
	_magnet_root.visible = false
	add_child(_magnet_root)

	var props: Props = Props.new()
	_magnet_lv1 = Node3D.new()
	_magnet_lv1.name = "MagnetLv1"
	_magnet_lv1.visible = false
	_magnet_root.add_child(_magnet_lv1)
	props.build_magnet(_magnet_lv1, false, 1)

	_magnet_lv2 = Node3D.new()
	_magnet_lv2.name = "MagnetLv2"
	_magnet_lv2.visible = false
	_magnet_root.add_child(_magnet_lv2)
	props.build_magnet(_magnet_lv2, false, 2)

#endregion


#region Interactions & Dispensing

func _select_column_internal(index: int, play_sfx: bool) -> void:
	if index < 0 or index >= _themes.size():
		return
	_selected = index
	for i: int in range(_frames.size()):
		_frames[i].material_override = _active_frame_mat if i == index else _idle_frame_mat
	if _force_reload_caption != null:
		_force_reload_caption.text = "换新卷 · 列%d ($%d)" % [index + 1, Catalog.FORCE_RELOAD_COST]
	if play_sfx:
		EventBus.sfx_requested.emit("column_select", 0.94 + float(index) * 0.07)
	_refresh_status()


func _insert_bill(amount: int) -> bool:
	if _dispensing:
		return false
	if not GameState.insert_bill(amount):
		if _status_label != null:
			_status_label.text = "现金不足"
		EventBus.toast_requested.emit("现金不足，无法投入 $%d" % amount, "normal")
		return false
	if GameState.last_bill_bonus_credit > 0:
		_pulse_gold_led()
	EventBus.sfx_requested.emit("bill_insert", 1.0)
	_play_bill_slide_fx(amount)
	return true


func _play_bill_slide_fx(amount: int) -> void:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	var bill_col: Color = Color("#e8be4a") if amount >= 100 else Color("#7cd984")
	var bill: MeshInstance3D = _box(self, NOTE_SLOT_POS + Vector3(0.0, -0.04, 0.22), Vector3(0.28, 0.002, 0.13), _make_lit(bill_col, 0.45), 0.0)
	bill.rotation.x = 0.28
	var tw: Tween = bill.create_tween()
	tw.tween_property(bill, "position", NOTE_SLOT_POS + Vector3(0.0, 0.0, 0.06), 0.16)
	tw.parallel().tween_property(bill, "rotation:x", 0.0, 0.16)
	tw.tween_property(bill, "position:z", FRONT_Z + 0.04, 0.14)
	tw.tween_callback(bill.queue_free)


func _pulse_gold_led() -> void:
	if _high_bill_led_mat == null or DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	if _high_bill_tween != null and _high_bill_tween.is_valid():
		_high_bill_tween.kill()
	_high_bill_led_mat.emission_enabled = true
	_high_bill_led_mat.emission = GOLD_NEON
	_high_bill_led_mat.emission_energy_multiplier = 4.4
	if _high_bill_led_halo != null:
		_high_bill_led_halo.visible = true
		_high_bill_led_halo.scale = Vector3.ONE * 1.5
	_high_bill_tween = create_tween()
	_high_bill_tween.tween_property(_high_bill_led_mat, "emission_energy_multiplier", 2.0, 0.38)
	if _high_bill_led_halo != null:
		_high_bill_tween.parallel().tween_property(_high_bill_led_halo, "scale", Vector3.ONE, 0.38)


func _buy_cards(requested: int) -> void:
	if not is_mode_active or not _at_machine or _dispensing:
		return
	var theme: ScratchThemes.ScratchThemeData = _themes[_selected]
	var affordable: int = floori(float(GameState.machine_credit) / float(theme.price))
	if affordable <= 0:
		if _status_label != null:
			_status_label.text = "余额不足"
		EventBus.toast_requested.emit("机台额度不足 $%d，请先投钞" % theme.price, "normal")
		return

	var target_count: int = mini(affordable, MAX_PLAY_ALL_BATCH) if requested < 0 else mini(requested, affordable)
	if target_count <= 0:
		return

	if DisplayServer.get_name() == "headless":
		buy_cards_immediate(target_count)
		return

	_set_dispensing(true)
	_clear_hover()
	_leave_chute()
	_set_chute_pickable(false)
	_chute_prompt.visible = false

	var col_idx: int = _selected
	var pool: ScratchDealPool = _pools[col_idx]
	var prev_rem: int = pool.get_remaining_count()
	if prev_rem <= 0:
		pool.reset_roll()
		_roll_numbers[col_idx] += 1
		EventBus.sfx_requested.emit("magazine_reload", 1.0)

	var adv: float = GameState.get_lucky_magnet_advantage_chance()
	var drawn: Array[ScratchCardData] = pool.draw_cards(target_count, adv)
	if drawn.size() > prev_rem and prev_rem > 0:
		_roll_numbers[col_idx] += 1

	var feed: Tween = create_tween()
	for i: int in range(drawn.size()):
		if i > 0:
			feed.tween_interval(FEED_INTERVAL)
		feed.tween_callback(_eject_visual_card.bind(i, drawn.size(), col_idx))
	await feed.finished
	await get_tree().create_timer(FLIGHT_TIME + 0.08).timeout

	var added: bool = GameState.add_dispensed_scratch_cards(drawn)
	_set_dispensing(false)
	if added:
		_chute_count += drawn.size()
		_refresh_column_display(col_idx)
		EventBus.deal_updated.emit(col_idx, pool.get_remaining_count(), pool.get_remaining_jackpot_count())
		_sync_chute_pickup()
		_refresh_status()
	else:
		_refresh_column_display(col_idx)
		if _chute_count == 0:
			_clear_chute_stack()
		_sync_chute_pickup()


func _eject_visual_card(idx: int, total: int, col_idx: int) -> void:
	if _status_label != null:
		_status_label.text = "出卡 %d/%d" % [idx + 1, total]
	EventBus.sfx_requested.emit("dispense_clack", randf_range(0.94, 1.06))
	var card_node: Node3D = _make_chute_card_node(col_idx)
	var landing: Vector2 = Vector2(randf_range(-0.18, 0.18), FRONT_Z + randf_range(0.16, 0.22))
	var yaw: float = randf_range(-0.20, 0.20)
	card_node.position = Vector3(0.0, 0.315, FRONT_Z + 0.02)
	_chute_stack.append(card_node)
	var stack_pos_idx: int = _chute_stack.size() - 1
	var target_h: float = 0.207 + float(stack_pos_idx) * 0.0038
	var tw: Tween = card_node.create_tween()
	tw.tween_method(
		func(t: float) -> void:
			if not is_instance_valid(card_node):
				return
			var p: float = 1.0 - (1.0 - t) * (1.0 - t)
			card_node.position = Vector3(
				landing.x * p,
				lerpf(0.315, target_h, t * t),
				lerpf(FRONT_Z + 0.02, landing.y, p)
			)
			card_node.rotation = Vector3(0.65 * sin(PI * t), yaw * p, yaw * sin(TAU * t)),
		0.0,
		1.0,
		FLIGHT_TIME
	)


func _spawn_chute_card_static(col_idx: int) -> void:
	var card_node: Node3D = _make_chute_card_node(col_idx)
	var stack_idx: int = _chute_stack.size()
	card_node.position = Vector3(randf_range(-0.12, 0.12), 0.207 + float(stack_idx) * 0.0038, FRONT_Z + 0.19)
	card_node.rotation = Vector3(0.0, randf_range(-0.15, 0.15), 0.0)
	_chute_stack.append(card_node)


func _make_chute_card_node(col_idx: int) -> Node3D:
	if _chute_stack.size() >= STACK_LIMIT:
		var oldest: Node3D = _chute_stack.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()
		for card: Node3D in _chute_stack:
			card.position.y -= 0.0038

	var root_card: Node3D = Node3D.new()
	root_card.name = "ChuteScratchCard"
	add_child(root_card)
	_box(root_card, Vector3.ZERO, Vector3(0.145, 0.0030, 0.205), _card_edge_mat, 0.0)
	var face: MeshInstance3D = _mesh(root_card, Vector3(0.0, 0.0018, 0.0), _geo.plane(Vector2(0.141, 0.200)), _cover_mats[col_idx])
	face.name = "CoverFace"
	return root_card


func _collect_chute_cards() -> void:
	if _dispensing or _chute_stack.is_empty():
		return
	_leave_chute()
	_set_chute_pickable(false)
	_chute_prompt.visible = false
	var collected: Array[Node3D] = _chute_stack.duplicate()
	_chute_stack.clear()
	_chute_count = 0
	EventBus.sfx_requested.emit("ticket_pickup", 1.0)
	if DisplayServer.get_name() == "headless":
		for c: Node3D in collected:
			if is_instance_valid(c):
				c.queue_free()
	else:
		for c: Node3D in collected:
			if not is_instance_valid(c):
				continue
			var tw: Tween = c.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			tw.tween_property(c, "position", c.position + Vector3(0.0, 0.14, 0.14), 0.20)
			tw.parallel().tween_property(c, "rotation:x", -0.35, 0.20)
			tw.tween_callback(c.queue_free)
	_refresh_status()
	EventBus.station_changed.emit("table")


func _clear_chute_stack() -> void:
	for c: Node3D in _chute_stack:
		if is_instance_valid(c):
			c.queue_free()
	_chute_stack.clear()


func _set_chute_pickable(enabled: bool) -> void:
	if _chute_pickup != null:
		_chute_pickup.input_ray_pickable = enabled
	if _chute_pickup_shape != null:
		_chute_pickup_shape.disabled = not enabled


func _sync_chute_pickup() -> void:
	if _dispensing or _chute_stack.is_empty():
		_set_chute_pickable(false)
		if _chute_prompt != null:
			_chute_prompt.visible = false
		return
	if _chute_prompt != null:
		_chute_prompt.text = "点击取卡 (%d张)" % _chute_count
		_chute_prompt.modulate = EMERALD_NEON if _chute_hovered else GOLD_NEON
		_chute_prompt.visible = true
	_set_chute_pickable(is_mode_active)


func _hover_chute() -> void:
	if not is_mode_active or not _at_machine or _dispensing or _chute_stack.is_empty():
		return
	_chute_hovered = true
	if _chute_prompt != null:
		_chute_prompt.modulate = EMERALD_NEON
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)


func _leave_chute() -> void:
	if not _chute_hovered:
		return
	_chute_hovered = false
	if _chute_prompt != null:
		_chute_prompt.modulate = GOLD_NEON
	if _hovered_cap == null:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _on_chute_input_event(_cam: Node, event: InputEvent, _pos: Vector3, _n: Vector3, _s: int) -> void:
	if not is_mode_active or not _at_machine or _dispensing or _chute_stack.is_empty():
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		_collect_chute_cards()

#endregion


#region Status, Scanner & Upgrade Sync

func _set_dispensing(active: bool) -> void:
	_dispensing = active
	GameState.set_dispensing(active)


func _refresh_column_display(index: int) -> void:
	if index < 0 or index >= _pools.size():
		return
	var pool: ScratchDealPool = _pools[index]
	var theme: ScratchThemes.ScratchThemeData = _themes[index]
	var rem: int = pool.get_remaining_count()
	var roll_num: int = _roll_numbers[index]
	if index < _stock_labels.size():
		_stock_labels[index].text = "余 %d 张\n卷 #%d" % [rem, roll_num]
	if index < _roll_meshes.size():
		var ratio: float = clampf(float(rem) / float(maxi(1, theme.roll_size)), 0.0, 1.0)
		var rm: MeshInstance3D = _roll_meshes[index]
		rm.visible = ratio > 0.002
		if rm.visible:
			rm.scale.y = maxf(0.04, ratio)
			rm.position.y = ROLL_STACK_BOTTOM_Y + (ROLL_STACK_MAX_H * rm.scale.y) * 0.5
	_refresh_scanner_display(index)


func _refresh_scanner_display(index: int) -> void:
	if index < 0 or index >= _scanner_labels.size() or index >= _pools.size():
		return
	var pool: ScratchDealPool = _pools[index]
	var jp: int = pool.get_remaining_jackpot_count()
	var rtp: float = pool.get_remaining_expected_rtp()
	var lbl: Label3D = _scanner_labels[index]
	var led_mat: StandardMaterial3D = _scanner_led_mats[index]
	if jp <= 0:
		lbl.text = "JP:0!  RTP:%.1f%%" % rtp
		lbl.modulate = ALERT_RED
		led_mat.albedo_color = ALERT_RED
		led_mat.emission = ALERT_RED
		led_mat.emission_energy_multiplier = 1.95
	else:
		lbl.text = "JP:%d  RTP:%.1f%%" % [jp, rtp]
		var hot: bool = rtp >= 100.0
		lbl.modulate = GOLD_NEON if hot else EMERALD_NEON
		led_mat.albedo_color = GOLD_NEON if hot else EMERALD_NEON
		led_mat.emission = GOLD_NEON if hot else EMERALD_NEON
		led_mat.emission_energy_multiplier = 1.65 if hot else 1.40


func _update_cash_display(cash: int, _delta: int) -> void:
	if _wallet_label != null:
		_wallet_label.text = "现金 $%d" % cash


func _update_credit_display(credit: int) -> void:
	if _credit_label != null:
		_credit_label.text = "CREDIT: $%02d" % credit
	_refresh_status()


func _refresh_status() -> void:
	if _dispensing or _status_label == null or _selected < 0 or _selected >= _themes.size():
		return
	var price: int = _themes[_selected].price
	var count: int = floori(float(GameState.machine_credit) / float(price))
	if count > 0:
		_status_label.text = "可购 %d 张" % count
	elif _chute_count > 0:
		_status_label.text = "点击取卡"
	else:
		_status_label.text = "请投钞 ($%d起)" % price


func _on_station_changed(station_name: String) -> void:
	if not is_mode_active:
		_at_machine = false
		return
	_at_machine = station_name == "machine"
	if not _at_machine:
		_clear_hover()
		_leave_chute()
	elif not _dispensing and not _chute_stack.is_empty() and GameState.unopened_scratch_cards.is_empty():
		_clear_chute_stack()
		_chute_count = 0
		_sync_chute_pickup()
		_refresh_status()


func _on_upgrade_state_changed(item_id: String, _val: int) -> void:
	if (
		item_id == Catalog.ID_DEAL_SCANNER
		or item_id == Catalog.ID_HIGH_BILL_MODULE
		or item_id == Catalog.ID_LUCKY_MAGNET
	):
		_sync_upgrades()


func _sync_upgrades() -> void:
	var has_scanner: bool = GameState.has_upgrade(Catalog.ID_DEAL_SCANNER)
	for i: int in range(_scanner_roots.size()):
		_scanner_roots[i].visible = has_scanner
		if has_scanner:
			_refresh_scanner_display(i)
	if _reload_blank_plate != null:
		_reload_blank_plate.visible = not has_scanner
	_set_group_enabled(_force_reload_root, has_scanner)

	var has_high_bill: bool = GameState.has_upgrade(Catalog.ID_HIGH_BILL_MODULE)
	_set_group_enabled(_bill_default_group, not has_high_bill)
	_set_group_enabled(_bill_upgraded_group, has_high_bill)
	if _high_bill_led_mat != null:
		if has_high_bill:
			_high_bill_led_mat.albedo_color = GOLD_NEON
			_high_bill_led_mat.emission_enabled = true
			_high_bill_led_mat.emission = GOLD_NEON
			_high_bill_led_mat.emission_energy_multiplier = 2.0
		else:
			_high_bill_led_mat.albedo_color = Color("3a311e")
			_high_bill_led_mat.emission_enabled = false
			_high_bill_led_mat.emission_energy_multiplier = 0.0
	if _high_bill_led_halo != null:
		_high_bill_led_halo.visible = has_high_bill

	var mag_lv: int = GameState.get_upgrade_level(Catalog.ID_LUCKY_MAGNET)
	if _magnet_root != null:
		_magnet_root.visible = mag_lv > 0
		if _magnet_lv1 != null:
			_magnet_lv1.visible = mag_lv == 1
		if _magnet_lv2 != null:
			_magnet_lv2.visible = mag_lv >= 2


func _set_group_enabled(group: Node3D, enabled: bool) -> void:
	if group == null:
		return
	group.visible = enabled
	_set_areas_recursive(group, enabled and is_mode_active)


func _set_areas_recursive(node: Node, enabled: bool) -> void:
	if node is Area3D:
		(node as Area3D).input_ray_pickable = enabled
	for child: Node in node.get_children():
		_set_areas_recursive(child, enabled)


func _on_game_reset() -> void:
	_clear_hover()
	_leave_chute()
	_clear_chute_stack()
	_chute_count = 0
	_set_chute_pickable(false)
	if _chute_prompt != null:
		_chute_prompt.visible = false
	_dispensing = false
	for i: int in range(_pools.size()):
		_pools[i].reset_roll()
		_roll_numbers[i] = 1
		_refresh_column_display(i)
	_select_column_internal(0, false)
	_update_cash_display(GameState.cash, 0)
	_update_credit_display(GameState.machine_credit)
	_sync_upgrades()
	_refresh_status()

#endregion


#region UI Button & One-Shot SubViewport Baking Helpers

func _add_button(
	parent: Node3D,
	id: String,
	center: Vector2,
	size: Vector2,
	caption: String,
	text_h: float,
	action: Callable,
	base_col: Color,
	glow_col: Color,
	mount_z: float
) -> Label3D:
	var bezel: MeshInstance3D = _mesh(
		parent,
		Vector3(center.x, center.y, mount_z + 0.005),
		_geo.rounded_bezel_frame(size + Vector2(0.016, 0.016), size + Vector2(0.004, 0.004), 0.012, 0.008, 0.005, 0.0025, 5),
		_brass_mat
	)
	bezel.name = id + "Bezel"

	var cap_mat: StandardMaterial3D = _make_lit(glow_col, 0.58)
	cap_mat.albedo_color = base_col
	cap_mat.roughness = 0.20
	var rest_z: float = mount_z + 0.013
	var cap: MeshInstance3D = _mesh(
		parent,
		Vector3(center.x, center.y, rest_z),
		_geo.arcade_button_cap(size, 0.016, minf(0.010, size.y * 0.20), 0.003, 0.0012, 5, 3),
		cap_mat
	)
	cap.name = id + "Cap"
	_cap_rest_z[cap] = rest_z
	_cap_base_glow[cap] = 0.58
	_cap_hover_glow[cap] = 1.25

	var lbl: Label3D = _label(cap, Vector3(0.0, 0.0, 0.010), caption, text_h, WARM_IVORY)
	lbl.outline_size = 5
	lbl.outline_modulate = Color("#0b0d14")
	var tw: float = _font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, lbl.font_size).x
	if tw > 0.0:
		lbl.pixel_size = minf(lbl.pixel_size, (size.x - 0.012) / tw)

	_pickable(cap, id, size + Vector2(0.014, 0.014), action)
	return lbl


func _pickable(target: MeshInstance3D, area_name: String, size: Vector2, action: Callable, z_off: float = 0.008) -> void:
	var area: Area3D = Area3D.new()
	area.name = area_name + "Area"
	area.collision_mask = 0
	area.position = Vector3(0.0, 0.0, z_off)
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(size.x, size.y, 0.028)
	var cs: CollisionShape3D = CollisionShape3D.new()
	cs.shape = shape
	area.add_child(cs)
	target.add_child(area)
	area.mouse_entered.connect(_on_cap_hover.bind(target))
	area.mouse_exited.connect(_on_cap_leave.bind(target))
	area.input_event.connect(_on_cap_input.bind(target, action))


func _on_cap_hover(cap: MeshInstance3D) -> void:
	if not is_mode_active or not _at_machine or _dispensing:
		return
	_clear_hover()
	_hovered_cap = cap
	if _cap_hover_glow.has(cap):
		var mat: StandardMaterial3D = cap.material_override as StandardMaterial3D
		if mat != null:
			mat.emission_energy_multiplier = float(_cap_hover_glow[cap])
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)


func _on_cap_leave(cap: MeshInstance3D) -> void:
	if _hovered_cap != cap:
		return
	_clear_hover()


func _clear_hover() -> void:
	if _hovered_cap != null and is_instance_valid(_hovered_cap):
		if _cap_base_glow.has(_hovered_cap):
			var mat: StandardMaterial3D = _hovered_cap.material_override as StandardMaterial3D
			if mat != null:
				mat.emission_energy_multiplier = float(_cap_base_glow[_hovered_cap])
	_hovered_cap = null
	if not _chute_hovered:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _on_cap_input(_cam: Node, event: InputEvent, _pos: Vector3, _n: Vector3, _s: int, cap: MeshInstance3D, action: Callable) -> void:
	if not is_mode_active or not _at_machine or _dispensing:
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	get_viewport().set_input_as_handled()
	if _cap_rest_z.has(cap) and DisplayServer.get_name() != "headless":
		var rz: float = float(_cap_rest_z[cap])
		var tw: Tween = cap.create_tween()
		tw.tween_property(cap, "position:z", rz - 0.005, 0.04)
		tw.tween_property(cap, "position:z", rz, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	action.call()


func _make_marquee_fallback_material() -> StandardMaterial3D:
	var img: Image = Image.create(128, 32, false, Image.FORMAT_RGB8)
	img.fill(Color("#0c241b"))
	img.fill_rect(Rect2i(4, 4, 120, 24), Color("#153d2d"))
	img.generate_mipmaps()
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


func _bake_marquee_plate(target_mat: StandardMaterial3D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var canvas: Control = _ScratchMarqueePlate.new(_font)
	_bake_control_to_material(canvas, Vector2i(1024, 160), target_mat)


func _bake_cover_plate(theme: ScratchThemes.ScratchThemeData, target_mat: StandardMaterial3D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var canvas: ScratchCardPrint = CardPrint.new(CardPrint.Plate.COVER, null, theme)
	_bake_control_to_material(canvas, Vector2i(CardPrint.COVER_TEX_W, CardPrint.COVER_TEX_H), target_mat)


func _bake_control_to_material(canvas: Control, tex_size: Vector2i, target_mat: StandardMaterial3D) -> void:
	var vp: SubViewport = SubViewport.new()
	vp.size = tex_size
	vp.transparent_bg = false
	vp.disable_3d = true
	vp.gui_disable_input = true
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	canvas.position = Vector2.ZERO
	canvas.size = Vector2(tex_size)
	vp.add_child(canvas)
	add_child(vp)
	_active_bakers.append(vp)
	_finalize_bake(vp, target_mat)


func _finalize_bake(vp: SubViewport, target_mat: StandardMaterial3D) -> void:
	await RenderingServer.frame_post_draw
	if not is_instance_valid(self) or not is_instance_valid(vp):
		return
	await RenderingServer.frame_post_draw
	if not is_instance_valid(self) or not is_instance_valid(vp):
		return
	var vtex: ViewportTexture = vp.get_texture()
	if vtex != null:
		var img: Image = vtex.get_image()
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			target_mat.albedo_texture = ImageTexture.create_from_image(img)
	_active_bakers.erase(vp)
	vp.queue_free()


func _free_bakers() -> void:
	for vp: SubViewport in _active_bakers:
		if is_instance_valid(vp):
			vp.queue_free()
	_active_bakers.clear()

#endregion


#region Geometry & Material Primitives

func _make_mat(hex: String, roughness: float, metallic: float, grain: StringName = &"") -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.roughness = roughness
	mat.metallic = metallic
	if grain != &"":
		_surfaces.apply(mat, grain, 0.11)
	return mat


func _make_lit(col: Color, energy: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.22
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = energy
	return mat


func _mesh(parent: Node3D, pos: Vector3, shape: Mesh, mat: StandardMaterial3D) -> MeshInstance3D:
	var m: MeshInstance3D = MeshInstance3D.new()
	m.position = pos
	m.mesh = shape
	m.material_override = mat
	parent.add_child(m)
	return m


func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: StandardMaterial3D, bevel: float = 0.005) -> MeshInstance3D:
	return _mesh(parent, pos, _geo.box(size, bevel), mat)


func _rod(parent: Node3D, a: Vector3, b: Vector3, radius: float, mat: StandardMaterial3D) -> MeshInstance3D:
	var delta: Vector3 = b - a
	var part: MeshInstance3D = _mesh(parent, (a + b) * 0.5, _geo.cylinder(radius, snappedf(delta.length(), 0.00001)), mat)
	part.quaternion = Quaternion(Vector3.UP, delta.normalized())
	return part


func _label(parent: Node3D, pos: Vector3, caption: String, height: float, tint: Color = Color.WHITE) -> Label3D:
	var lbl: Label3D = Label3D.new()
	lbl.position = pos
	lbl.font = _font
	lbl.font_size = 64
	lbl.pixel_size = height / 64.0
	lbl.outline_size = 4
	lbl.outline_modulate = Color("#080a10")
	lbl.modulate = tint
	lbl.text = caption
	parent.add_child(lbl)
	return lbl


func _halo(parent: Node3D, pos: Vector3, size: Vector2, col: Color) -> MeshInstance3D:
	var grad: Gradient = Gradient.new()
	grad.colors = PackedColorArray([Color(col, 0.52), Color(col, 0.0)])
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return _mesh(parent, pos, _geo.quad(size), mat)

#endregion


class _ScratchMarqueePlate extends Control:
	var _font: Font

	func _init(f: Font) -> void:
		_font = f

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		draw_rect(Rect2(0.0, 0.0, w, h), Color("#081712"), true)
		draw_rect(Rect2(8.0, 8.0, w - 16.0, h - 16.0), Color("#0f2e22"), true)
		draw_rect(Rect2(8.0, 8.0, w - 16.0, h - 16.0), Color("#ffd24c"), false, 5.0)
		draw_rect(Rect2(16.0, 16.0, w - 32.0, h - 32.0), Color("#18e08e"), false, 2.0)

		for i: int in range(-4, 24):
			var x0: float = float(i) * 52.0
			draw_line(Vector2(x0, 14.0), Vector2(x0 + 90.0, h - 14.0), Color(1.0, 0.85, 0.35, 0.08), 8.0)

		draw_string(_font, Vector2(0.0, 88.0), "★  HIGH-LIMIT SCRATCH  ★", HORIZONTAL_ALIGNMENT_CENTER, w, 62, Color("#ffe47a"))
		draw_string(_font, Vector2(0.0, 134.0), "高面额金属箔刮刮乐  ·  $5 / $10 / $20  ·  WIN UP TO $10,000", HORIZONTAL_ALIGNMENT_CENTER, w, 26, Color("#6bffc2"))
