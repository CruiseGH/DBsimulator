extends Node3D

const Retrofit = preload("res://scripts/machine/pull_tab_retrofit.gd")
const RoomNeon = preload("res://scripts/scene/room_neon.gd")
const Aged = preload("res://scripts/slot/slot_aged_surfaces.gd")
const Detail = preload("res://scripts/scene/machined_detail.gd")

const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")
const KarrotsPrint = preload("res://scripts/ticket/karrots_print.gd")
const BrewPubJoePrint = preload("res://scripts/ticket/brew_pub_joe_print.gd")
const OneNationPrint = preload("res://scripts/ticket/one_nation_print.gd")
const Catalog = preload("res://scripts/core/shop_catalog.gd")
const Props = preload("res://scripts/scene/shop_prop_builder.gd")
const CLIP_SHADER: Shader = preload("res://assets/shaders/prop_plane_clip.gdshader")
const BILL_VALUES: Array[int] = [10, 20, 50]
const BILL_VALUES_UPGRADED: Array[int] = [10, 20, 50, 100]
const SELECT_PITCHES: Array[float] = [0.94, 1.0, 1.08]
const BUTTON_PRESS_TIME: float = 0.045
const FEED_INTERVAL: float = 0.06
const MIN_FEED_INTERVAL: float = 0.012
const MAX_DISPENSE_FEED_DURATION: float = 1.60
const MAX_VISUAL_EJECT_COUNT: int = 36
const MAGNET_DURATION: float = 0.65
const FLIGHT_TIME: float = 0.32
const STACK_LIMIT: int = 24
const CHUTE_STACK_BOTTOM_Y: float = 1.025
const CHUTE_STACK_MAX_H: float = 0.226
const KARROTS_MAGAZINE_SIZE: int = 200
const DEFAULT_SELECTED_COLUMN: int = 2
# 最窄票仓玻璃宽 140 mm，光幕半宽 22 mm，两侧各留 2 mm。
const SCANNER_TRAVEL: float = 0.046
const RELOAD_SLIDE_TIME: float = 0.44
const MINT: Color = Color("34d966")
const CRT_BRIGHT: Color = Color("3cff8a")
const CRT_HEADER: Color = Color("24a84d")
const PT_CYAN: Color = Color("3fd8ff")
const WARM: Color = Color("f2e8d0")
const NOTE_SLOT: Vector3 = Vector3(0.404, 0.625, 0.082)

var _themes: Array[TicketThemeData] = DefaultThemes.create_all()
var _pools: Array[DealPool] = []
var _stocks: Array[Label3D] = []
var _frames: Array[MeshInstance3D] = []
var _prints: Array[StandardMaterial3D] = []
var _mag_capacities: Array[int] = []
var _box_numbers: Array[int] = []
var _stack_meshes: Array[MeshInstance3D] = []
var _stack_mats: Array[StandardMaterial3D] = []
var _stack_caps: Array[Node3D] = []
var _stack_tweens: Array[Tween] = []
var _stack_ratios: Array[float] = []
var _chute_print_mats: Dictionary = {}
var _cover_bake_vps: Array[SubViewport] = []
var _digits: MeshInstance3D
var _status: Label3D
var _wallet: Label3D
var _chute_prompt: Label3D
var _chute_pickup: Area3D
var _chute_pickup_shape: CollisionShape3D
var _selected: int = DEFAULT_SELECTED_COLUMN
var _at_machine: bool = true
var _module_active: bool = true
var _dispensing: bool = false
var _skip_dispense_requested: bool = false
var _chute_hovered: bool = false
var _chute_count: int = 0
var _hovered: MeshInstance3D
var _stack: Array[Node3D] = []
var _geo: Geometry = Geometry.new()
var _surfaces: Surfaces = Surfaces.new()
var _font: SystemFont = SystemFont.new()
var _mono_font: SystemFont = SystemFont.new()
var _ink: StandardMaterial3D = _material(Color("0b0f11"))
var _steel: StandardMaterial3D = Aged.serviced_metal(&"steel", 2.35, Color("adaeb9"))
var _bezel_metal: StandardMaterial3D = Aged.serviced_metal(&"gunmetal", 2.2)
var _well_mat: StandardMaterial3D = _material(Color("080b0c"))
var _chrome: StandardMaterial3D = Aged.serviced_metal(&"steel", 2.75)
var _metal: StandardMaterial3D = Aged.serviced_metal(&"petrol", 1.78)
var _panel: StandardMaterial3D = Aged.serviced_metal(&"blue", 2.35)
var _sage: StandardMaterial3D = Aged.serviced_metal(&"blue", 1.85, Color("aacbbc"))
var _polymer: StandardMaterial3D = _material(Color("242829"))
var _rubber_mat: StandardMaterial3D = _material(Color("16191a"))
var _rail: StandardMaterial3D = Aged.serviced_metal(&"steel", 2.35, Color("adaeb9"))
var _gold: StandardMaterial3D = Aged.serviced_metal(&"brass", 2.65)
var _active: StandardMaterial3D = _material(PT_CYAN, 0.80)
var _amber_led: StandardMaterial3D = _material(Color("ffad3b"), 1.35)
var _green_led: StandardMaterial3D = _material(Color("3cff8a"), 1.35)
var _paper: StandardMaterial3D = _material(Color("fff4cd"), 0.52)
var _glass: StandardMaterial3D
var _pouch_glass: StandardMaterial3D
var _crt_back_mat: StandardMaterial3D
var _crt_sheen_mat: StandardMaterial3D
var _flap_mat: StandardMaterial3D
var _cap_grad_tex: ImageTexture
var _cap_lens_mat: StandardMaterial3D
var _cap_rest_z: Dictionary = {}
var _cap_press_z: Dictionary = {}
var _cap_base_glow: Dictionary = {}
var _cap_hover_glow: Dictionary = {}
var _cap_glow_tweens: Dictionary = {}
var _cap_push_tweens: Dictionary = {}
var _sample_holders: Array[Node3D] = []
var _drives: Array[Node3D] = []
var _idlers: Array[Node3D] = []
var _followers: Array[Node3D] = []
var _intake_roller: Node3D
var _intake_time: float = 0.0
var _delivery_roller: Node3D
var _flap: Node3D
var _retrofit: Retrofit = Retrofit.new()
var _feed_channel: Label3D
var _feed_readout: Label3D
var _feed_time: float = 0.0
var _feed_lane: int = 0
var _reload_cover: Node3D
var _reload_caption: Label3D
var _scan_motion: Tween
var _fx_time: float = 0.0
var _scanner_roots: Array[Node3D] = []
var _scanner_labels: Array[Label3D] = []
var _scanner_led_mats: Array[StandardMaterial3D] = []
var _scanner_heads: Array[Node3D] = []
var _scanner_curtain_mats: Array[StandardMaterial3D] = []
var _scanner_mini_bars: Array[Array] = []
var _scanner_sweep_times: Array[float] = []
var _force_reload_root: Node3D
var _bill_buttons_default: Node3D
var _bill_buttons_upgraded: Node3D
var _high_bill_fx_rig: Node3D
var _high_bill_led_mat: StandardMaterial3D
var _high_bill_led_b_mat: StandardMaterial3D
var _high_bill_led_halo: MeshInstance3D
var _high_bill_uv_bar_mat: StandardMaterial3D
var _high_bill_uv_sweep: MeshInstance3D
var _high_bill_uv_sweep_mat: StandardMaterial3D
var _high_bill_reward: Node3D
var _feeding_bill: MeshInstance3D
var _bill_slide: Tween
var _bill_paper_mat: ShaderMaterial
var _bill_ink_mat: ShaderMaterial
var _high_bill_bonus_fx_time: float = 0.0
var _magnet_root: Node3D
var _magnet_lv1: Node3D
var _magnet_lv2: Node3D
var _magnet_prop_lv1: Node3D
var _magnet_prop_lv2: Node3D
var _magnet_fx_time: float = 0.0
var _magnet_target_x: float = 0.0
var _magnet_waves: Array[MeshInstance3D] = []
var _magnet_sparks: Array[MeshInstance3D] = []


func _ready() -> void:
	_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Arial"])
	_font.font_weight = 800
	_mono_font.font_names = PackedStringArray(["Consolas", "Bahnschrift", "Microsoft YaHei", "Noto Sans CJK SC", "Segoe UI"])
	_mono_font.font_weight = 900
	_well_mat.metallic = 0.02
	_well_mat.roughness = 0.94
	_well_mat.metallic_specular = 0.06
	_polymer.metallic = 0.04
	_polymer.roughness = 0.70
	_surfaces.apply(_polymer, &"polymer", 0.14)
	_rubber_mat.metallic = 0.0
	_rubber_mat.roughness = 0.90
	_surfaces.apply(_rubber_mat, &"rubber_rib", 0.22)
	_glass = _make_glass_material()
	_pouch_glass = _make_pouch_glass_material()
	var vfd_tex: ImageTexture = _surfaces.vfd_backdrop(Vector2i(512, 128))
	_crt_back_mat = StandardMaterial3D.new()
	_crt_back_mat.albedo_color = Color(0.10, 0.34, 0.16)
	_crt_back_mat.albedo_texture = vfd_tex
	_crt_back_mat.emission_enabled = true
	_crt_back_mat.emission = Color("#1e7d36")
	_crt_back_mat.emission_texture = vfd_tex
	_crt_back_mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_crt_back_mat.emission_energy_multiplier = 0.72
	_crt_back_mat.roughness = 0.46
	_crt_back_mat.metallic_specular = 0.14
	_crt_sheen_mat = StandardMaterial3D.new()
	_crt_sheen_mat.albedo_texture = _surfaces.acrylic_sheen(Vector2i(256, 96), 0.12, 0.06)
	_crt_sheen_mat.albedo_color = Color(0.32, 0.92, 0.48, 0.24)
	_crt_sheen_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_crt_sheen_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_crt_sheen_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_crt_sheen_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_crt_sheen_mat.render_priority = 1
	_flap_mat = _make_chute_flap_material()
	_cap_grad_tex = _surfaces.button_cap_gradient(Vector2i(256, 256))
	_cap_lens_mat = _make_button_lens_material()
	_bill_paper_mat = _make_bill_clip_mat(Color("96da86"), 0.54)
	_bill_ink_mat = _make_bill_clip_mat(Color("185539"), 0.0)
	_build_cabinet()
	for i: int in range(_themes.size()):
		var pool: DealPool = DealPool.new(_themes[i])
		_pools.append(pool)
		_build_column(i, _themes[i])
	_build_controls()
	_build_chute()
	_build_lucky_magnet_mount()
	_batch_static_parts(self)
	_build_delivery_drive()
	# Dynamic sparks must remain individual meshes after static batching.
	_build_magnet_waves()
	_select(DEFAULT_SELECTED_COLUMN)
	_update_cash(GameState.cash, 0)
	_update_credit(GameState.machine_credit)
	_sync_machine_upgrades()
	EventBus.machine_credit_changed.connect(_update_credit)
	EventBus.money_changed.connect(_update_cash)
	EventBus.station_changed.connect(_change_station)
	EventBus.upgrade_state_changed.connect(_on_upgrade_state_changed)
	EventBus.force_reload_column_requested.connect(_on_force_reload_column_requested)
	EventBus.game_reset.connect(_on_game_reset)


func _material(color: Color, glow: float = 0.0) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.39
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = glow
	return mat


func _make_bill_clip_mat(color: Color, glow: float = 0.0) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = CLIP_SHADER
	mat.set_shader_parameter(&"albedo_color", color)
	mat.set_shader_parameter(&"use_albedo_texture", false)
	mat.set_shader_parameter(&"roughness", 0.92)
	mat.set_shader_parameter(&"metallic", 0.0)
	mat.set_shader_parameter(&"specular", 0.04)
	mat.set_shader_parameter(&"emission_color", Vector3(color.r, color.g, color.b))
	mat.set_shader_parameter(&"emission_energy", glow)
	mat.set_shader_parameter(&"use_emission_texture", false)
	mat.set_shader_parameter(&"clip_enabled", true)
	mat.set_shader_parameter(&"clip_world_space", true)
	mat.set_shader_parameter(&"clip_normal", Vector3.FORWARD)
	mat.set_shader_parameter(&"clip_offset", 0.0)
	return mat


func _mesh(parent: Node3D, pos: Vector3, shape: Mesh, mat: Material) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.position = pos
	part.mesh = shape
	part.material_override = mat
	parent.add_child(part)
	return part


func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, bevel: float = 0.005) -> MeshInstance3D:
	return _mesh(parent, pos, _geo.box(size, bevel), mat)


func _label(parent: Node3D, pos: Vector3, caption: String, height: float, tint: Color = Color.WHITE) -> Label3D:
	var label: Label3D = Label3D.new()
	label.position = pos
	label.font = _font
	label.font_size = 64
	label.pixel_size = height / 64.0
	label.outline_size = 0
	label.modulate = tint
	label.text = caption
	parent.add_child(label)
	return label


# 兼容渲染器也能看到灯管及按键边缘的柔光。
func _halo(pos: Vector3, size: Vector2, color: Color) -> void:
	var ramp: Gradient = Gradient.new()
	ramp.colors = PackedColorArray([Color(color, 0.55), Color(color, 0.0)])
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = ramp
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1, 0.5)
	var mat: StandardMaterial3D = _material(Color.WHITE)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = tex
	_mesh(self, pos, _geo.quad(size), mat)


func _rod(parent: Node3D, a: Vector3, b: Vector3, radius: float, mat: StandardMaterial3D) -> MeshInstance3D:
	var delta: Vector3 = b - a
	var part: MeshInstance3D = _mesh(parent, (a + b) * 0.5, _geo.cylinder(radius, snappedf(delta.length(), 0.00001)), mat)
	part.quaternion = Quaternion(Vector3.UP, delta.normalized())
	return part


func _screw_cross(parent: Node3D, pos: Vector3, radius: float = 0.006, axis: Vector3 = Vector3.BACK) -> void:
	var rot: Quaternion = Quaternion(Vector3.BACK, axis)
	_rod(parent, pos - axis * 0.001, pos + axis * 0.0022, radius * 1.12, _steel)
	_rod(parent, pos + axis * 0.0012, pos + axis * 0.0036, radius * 0.85, _chrome)
	var slot_a: MeshInstance3D = _box(parent, pos + axis * 0.0040, Vector3(radius * 1.12, radius * 0.24, 0.0014), _ink, 0.0)
	slot_a.quaternion = rot * Quaternion(Vector3.BACK, 0.4)
	var slot_b: MeshInstance3D = _box(parent, pos + axis * 0.0040, Vector3(radius * 0.24, radius * 1.12, 0.0014), _ink, 0.0)
	slot_b.quaternion = rot * Quaternion(Vector3.BACK, 0.4)


func _crt_label(parent: Node3D, pos: Vector3, caption: String, height: float, tint: Color = MINT) -> Label3D:
	var label: Label3D = Label3D.new()
	label.position = pos
	label.font = _mono_font
	label.font_size = 64
	label.pixel_size = height / 64.0
	label.outline_size = 5
	label.outline_modulate = Color("#05170b")
	label.modulate = tint
	label.text = caption
	parent.add_child(label)
	return label


func _build_cabinet() -> void:
	# 前门接在主场景的石油蓝/灰绿分段主机柜体与灯箱下方，局部 z = 0 是门板表面。
	_box(self, Vector3(0, 1.048, -0.10), Vector3(1.38, 1.218, 0.20), _metal, 0.028)
	_box(self, Vector3(0, 0.292, -0.10), Vector3(1.38, 0.298, 0.20), _sage, 0.020)
	_box(self, Vector3(0, 1.235, 0.001), Vector3(1.318, 0.822, 0.029), _metal, 0.012)

	# 机身正面石油蓝上中段厚壳框 + 深炭/枪灰压边饰条、列间立柱与区隔横档
	_box(self, Vector3(0, 1.651, 0.012), Vector3(1.348, 0.016, 0.036), _metal, 0.004)
	_box(self, Vector3(0, 0.818, 0.014), Vector3(1.318, 0.016, 0.036), _metal, 0.003)
	_box(self, Vector3(0, 0.436, 0.014), Vector3(1.318, 0.014, 0.038), _bezel_metal, 0.003)
	_box(self, Vector3(0, 0.148, 0.012), Vector3(1.348, 0.014, 0.036), _bezel_metal, 0.004)
	for mullion_x: float in [-0.2135, 0.2135]:
		_box(self, Vector3(mullion_x, 1.235, 0.032), Vector3(0.014, 0.814, 0.038), _panel, 0.003)
	for side_trim: int in [-1, 1]:
		_box(self, Vector3(side_trim * 0.648, 1.045, 0.018), Vector3(0.016, 1.210, 0.044), _metal, 0.003)
		_box(self, Vector3(side_trim * 0.648, 0.292, 0.018), Vector3(0.014, 0.292, 0.044), _bezel_metal, 0.003)

	# 护笼灯管与房间左右同色；右侧在腰部断开嵌入实体 T-Handle 安全门锁。
	for side: int in [-1, 1]:
		var hue: Color = RoomNeon.hue(GameModeRegistry.MODE_PULL_TAB, side)
		var tube: StandardMaterial3D = RoomNeon.pull_tab_rail(side)
		var rail: Vector3 = Vector3(0.686 * side, 0.91, 0)
		_box(self, rail, Vector3(0.064, 1.49, 0.076), _bezel_metal, 0.016)
		_box(self, rail + Vector3(side * 0.032, 0.0, 0.004), Vector3(0.006, 1.475, 0.056), _steel, 0.002)
		if side < 0:
			_box(self, rail + Vector3.BACK * 0.037, Vector3(0.036, 1.39, 0.014), _well_mat)
			_box(self, rail + Vector3.BACK * 0.046, Vector3(0.015, 1.375, 0.012), tube)
			_halo(rail + Vector3.BACK * 0.055, Vector2(0.075, 1.72), Color(hue, 0.32))
			# 防爆护笼竖筋与横向箍环
			for gx: float in [-0.011, 0.011]:
				_box(self, rail + Vector3(gx, 0.0, 0.056), Vector3(0.0036, 1.370, 0.0048), _bezel_metal, 0.001)
			for hi: int in range(11):
				var hy: float = lerpf(0.27, 1.54, float(hi) / 10.0)
				_box(self, Vector3(rail.x, hy, 0.0565), Vector3(0.036, 0.0058, 0.0065), _bezel_metal, 0.001)
			for y: float in [0.2, 1.618]:
				var pin: Vector3 = Vector3(rail.x, y, 0.056)
				_box(self, pin, Vector3(0.065, 0.042, 0.024), _steel, 0.005)
				_box(self, pin + Vector3(0, 0, 0.011), Vector3(0.056, 0.006, 0.004), _bezel_metal, 0.001)
				_screw_cross(self, pin + Vector3.BACK * 0.013, 0.0075)
		else:
			# 右侧冷阴极灯管分上下两段，中间留出 T-Handle 嵌入式门锁腔
			var upper_center: Vector3 = Vector3(rail.x, 1.285, 0.0)
			var lower_center: Vector3 = Vector3(rail.x, 0.455, 0.0)
			_box(self, upper_center + Vector3.BACK * 0.037, Vector3(0.036, 0.64, 0.014), _well_mat)
			_box(self, upper_center + Vector3.BACK * 0.046, Vector3(0.015, 0.625, 0.012), tube)
			_halo(upper_center + Vector3.BACK * 0.055, Vector2(0.075, 0.78), Color(hue, 0.32))
			for gx: float in [-0.011, 0.011]:
				_box(self, upper_center + Vector3(gx, 0.0, 0.056), Vector3(0.0036, 0.620, 0.0048), _bezel_metal, 0.001)
			for hi: int in range(5):
				var hy: float = lerpf(1.02, 1.54, float(hi) / 4.0)
				_box(self, Vector3(rail.x, hy, 0.0565), Vector3(0.036, 0.0058, 0.0065), _bezel_metal, 0.001)
			_box(self, lower_center + Vector3.BACK * 0.037, Vector3(0.036, 0.50, 0.014), _well_mat)
			_box(self, lower_center + Vector3.BACK * 0.046, Vector3(0.015, 0.485, 0.012), tube)
			_halo(lower_center + Vector3.BACK * 0.055, Vector2(0.075, 0.64), Color(hue, 0.32))
			for gx: float in [-0.011, 0.011]:
				_box(self, lower_center + Vector3(gx, 0.0, 0.056), Vector3(0.0036, 0.480, 0.0048), _bezel_metal, 0.001)
			for hi: int in range(4):
				var hy: float = lerpf(0.27, 0.65, float(hi) / 3.0)
				_box(self, Vector3(rail.x, hy, 0.0565), Vector3(0.036, 0.0058, 0.0065), _bezel_metal, 0.001)
			for y: float in [0.2, 1.618]:
				var pin: Vector3 = Vector3(rail.x, y, 0.056)
				_box(self, pin, Vector3(0.065, 0.042, 0.024), _steel, 0.005)
				_box(self, pin + Vector3(0, 0, 0.011), Vector3(0.056, 0.006, 0.004), _bezel_metal, 0.001)
				_screw_cross(self, pin + Vector3.BACK * 0.013, 0.0075)

	_build_feed_meter()
	_build_door_hinges()
	_build_t_handle_lock()


func _build_feed_meter() -> void:
	var meter: Node3D = _retrofit.build(self, _rubber_mat, _green_led)
	_mesh(meter, Vector3(0, 0.019, 0.074), _geo.rounded_disc(Vector2(0.248, 0.150), 0.014, 6), _crt_back_mat)
	_label(meter, Vector3(0.003, -0.096, 0.062), "FEED", 0.022, Color("f1c276"))
	_feed_readout = _crt_label(meter, Vector3(0, 0.040, 0.077), "000", 0.091, CRT_BRIGHT)
	_feed_channel = _crt_label(meter, Vector3(0, -0.025, 0.077), "", 0.034, MINT)


func _show_feed_count(count: int) -> void:
	_feed_readout.text = "%03d" % count
	_feed_readout.pixel_size = 0.091 / 64.0 * 3.0 / _feed_readout.text.length()


func _update_feed_channel() -> void:
	_feed_channel.text = "CH%02d %s" % [_selected + 1, "RUN" if _dispensing else "RDY"]


func _build_door_hinges() -> void:
	# 左侧三组重型不锈钢筒式门轴铰链（带多节轴套、铜销帽与固定耳板）
	for hy: float in [0.34, 0.92, 1.48]:
		var hinge: Node3D = Node3D.new()
		hinge.name = "DoorHinge_%d" % roundi(hy * 100.0)
		hinge.position = Vector3(-0.720, hy, -0.012)
		add_child(hinge)
		# 铰链固定耳板贴合门边与箱体
		_box(hinge, Vector3(0.016, 0.0, 0.024), Vector3(0.026, 0.118, 0.010), _steel, 0.002)
		_box(hinge, Vector3(0.004, 0.0, -0.024), Vector3(0.012, 0.118, 0.044), _steel, 0.002)
		# 三节交错圆柱轴套
		for k: int in range(-1, 2):
			var mat_knuckle: StandardMaterial3D = _chrome if k == 0 else _steel
			_rod(hinge, Vector3(-0.004, k * 0.036 - 0.016, 0.004), Vector3(-0.004, k * 0.036 + 0.016, 0.004), 0.013, mat_knuckle)
		# 上下黄铜铰链销轴帽
		for cap_s: float in [-1.0, 1.0]:
			_rod(hinge, Vector3(-0.004, cap_s * 0.054, 0.004), Vector3(-0.004, cap_s * 0.062, 0.004), 0.010, _gold)
		# 铰链紧固铆钉
		for ry: float in [-0.038, 0.038]:
			var riv: MeshInstance3D = _mesh(hinge, Vector3(0.020, ry, 0.030), _geo.dome(0.0045, 0.003, 10, 4), _chrome)
			riv.rotation.x = PI * 0.5


func _build_t_handle_lock() -> void:
	# 机门右侧实体 T-Handle 嵌入式安全门锁（镀铬凹槽 + T型折柄 + 梅花锁芯 + 锁舌标识）
	var lock_root: Node3D = Node3D.new()
	lock_root.name = "THandleSecurityLock"
	lock_root.position = Vector3(0.686, 0.835, 0.042)
	add_child(lock_root)
	# 外层不锈钢防撬锁座面板与倒角外框
	_box(lock_root, Vector3(0, 0, -0.004), Vector3(0.072, 0.186, 0.024), _steel, 0.006)
	_mesh(lock_root, Vector3(0, 0, 0.012), _geo.beveled_frame(Vector2(0.068, 0.178), Vector2(0.048, 0.146), 0.014, 0.004), _chrome)
	# 内部深凹槽腔体
	_box(lock_root, Vector3(0, 0, 0.007), Vector3(0.048, 0.146, 0.010), _ink, 0.002)
	# 嵌入式镀铬 T-Handle 折合拉柄（立柄 + 横把 + 中心轴座）
	_box(lock_root, Vector3(0.0, 0.022, 0.018), Vector3(0.017, 0.088, 0.013), _chrome, 0.004)
	_box(lock_root, Vector3(0.0, 0.056, 0.020), Vector3(0.042, 0.016, 0.014), _chrome, 0.004)
	_box(lock_root, Vector3(0.0, -0.002, 0.014), Vector3(0.024, 0.024, 0.008), _steel, 0.003)
	# 中心圆柱梅花锁芯（外铜环 + 镀铬筒体 + 深色圆环锁孔 + 定位缺口）
	_rod(lock_root, Vector3(0, 0.008, 0.021), Vector3(0, 0.008, 0.030), 0.0135, _gold)
	_rod(lock_root, Vector3(0, 0.008, 0.027), Vector3(0, 0.008, 0.033), 0.0105, _chrome)
	_rod(lock_root, Vector3(0, 0.008, 0.032), Vector3(0, 0.008, 0.035), 0.0062, _ink)
	_rod(lock_root, Vector3(0, 0.008, 0.033), Vector3(0, 0.008, 0.0355), 0.0028, _chrome)
	_box(lock_root, Vector3(0, 0.0145, 0.0345), Vector3(0.0022, 0.004, 0.002), _ink, 0.0)
	# 下方锁舌状态窗与 LOCK 标识牌
	_box(lock_root, Vector3(0, -0.048, 0.014), Vector3(0.038, 0.024, 0.006), _steel, 0.002)
	_box(lock_root, Vector3(-0.011, -0.048, 0.018), Vector3(0.008, 0.008, 0.003), _amber_led, 0.001)
	_box(lock_root, Vector3(0.007, -0.048, 0.018), Vector3(0.016, 0.006, 0.003), _gold, 0.001)
	_label(lock_root, Vector3(0, -0.066, 0.017), "LOCK", 0.011, Color("e6c989"))
	# 四角防拆沉头螺丝
	for sx: float in [-0.026, 0.026]:
		for sy: float in [-0.080, 0.080]:
			_screw_cross(lock_root, Vector3(sx, sy, 0.018), 0.004)


func _build_column(index: int, theme: TicketThemeData) -> void:
	var column: Node3D = Node3D.new()
	column.name = "Column%d" % (index + 1)
	column.position.x = (index - 1) * 0.427
	add_child(column)
	_frames.append(_box(column, Vector3(0, 1.235, 0.03), Vector3(0.411, 0.806, 0.04), _bezel_metal, 0.016))
	_box(column, Vector3(0, 1.235, 0.05), Vector3(0.394, 0.788, 0.028), _ink, 0.012)

	var is_printed: bool = _is_printed_theme(theme.theme_id)
	var poster: StandardMaterial3D = _printed_cover_material(theme) if is_printed else _poster(index, theme.primary_color)
	_prints.append(poster)

	# 顶部样本卡槽：复刻实机透明亚克力插袋（折边感 + 金属压扣 + 顶口微凹槽 + 细腻反光膜）
	var card_w: float = 0.172
	var card_h: float = 0.344
	var holder_w: float = 0.194
	var holder_h: float = 0.358
	if _is_slim_theme(theme.theme_id):
		card_w = 0.172
		card_h = 0.344
		holder_w = 0.194
		holder_h = 0.358
	elif is_printed:
		card_w = 0.204
		card_h = 0.331
		holder_w = 0.228
		holder_h = 0.346
	else:
		card_w = 0.304
		card_h = 0.322
		holder_w = 0.326
		holder_h = 0.346

	# Scale around the top rail when the diagnostic unit is installed.
	var holder: Node3D = Node3D.new()
	holder.name = "SampleHolder"
	holder.position.y = 1.627
	column.add_child(holder)
	_sample_holders.append(holder)
	_box(holder, Vector3(0, -0.179, 0.066), Vector3(holder_w, holder_h, 0.012), _rail, 0.004)
	_box(holder, Vector3(0, -0.179, 0.070), Vector3(card_w + 0.008, card_h + 0.006, 0.006), _ink, 0.002)
	_mesh(holder, Vector3(0, -0.179, 0.075), _geo.quad(Vector2(card_w, card_h)), poster)
	if not is_printed:
		var title: Label3D = _label(holder, Vector3(0, -0.067, 0.079), theme.display_name, 0.052)
		title.outline_size = 12
		title.outline_modulate = Color("291632")
	# 透明插袋折边与微反光亚克力护膜
	var pouch_cover: MeshInstance3D = _mesh(holder, Vector3(0, -0.179, 0.0772), _geo.quad(Vector2(card_w + 0.008, card_h + 0.008)), _pouch_glass)
	pouch_cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for side: int in [-1, 1]:
		# 左右折边压条与金属定位卡扣
		_box(holder, Vector3(side * (card_w * 0.5 + 0.007), -0.179, 0.075), Vector3(0.006, card_h + 0.008, 0.008), _chrome, 0.002)
		_box(holder, Vector3(side * (card_w * 0.5 + 0.009), -0.035, 0.077), Vector3(0.014, 0.018, 0.007), _steel, 0.002)
		_box(holder, Vector3(side * (card_w * 0.5 + 0.009), -0.323, 0.077), Vector3(0.014, 0.018, 0.007), _steel, 0.002)
		# 顶部左右折唇（中间留出取卡拇指豁口）
		var lip_w: float = card_w * 0.34
		_box(holder, Vector3(side * (card_w * 0.5 - lip_w * 0.5), -0.179 + card_h * 0.5 + 0.004, 0.076),
				Vector3(lip_w, 0.007, 0.007), _chrome, 0.002)
	# 底部承卡折边托槽
	_box(holder, Vector3(0, -0.179 - card_h * 0.5 - 0.006, 0.076), Vector3(holder_w + 0.004, 0.010, 0.012), _chrome, 0.003)

	# 透明竖向票仓：下方堆叠彩票，随出票逐张下降（Karrots 每次装填 200 张一摞，从母池分批补仓）。
	var mag_cap: int = KARROTS_MAGAZINE_SIZE if theme.total_tickets > 350 else theme.total_tickets
	_mag_capacities.append(mag_cap)
	_box_numbers.append(1)
	_build_column_magazine(column, theme)
	_build_feed_train(column, holder, holder_w * 1000.0, index)

	# 价格与余票信息条：凹嵌黑客磷光绿 CRT 扫描线玻璃窗 + 左价右余清晰分区
	_box(column, Vector3(0, 0.976, 0.065), Vector3(0.368, 0.050, 0.005), _well_mat, 0.002)
	_mesh(column, Vector3(0, 0.976, 0.0685), _geo.quad(Vector2(0.360, 0.044)), _crt_back_mat)
	_box(column, Vector3(0, 1.001, 0.067), Vector3(0.368, 0.003, 0.003), _steel, 0.0)
	_box(column, Vector3(0, 0.951, 0.067), Vector3(0.368, 0.003, 0.003), _bezel_metal, 0.0)
	_crt_label(column, Vector3(-0.132, 0.976, 0.072), "$%d" % theme.price, 0.048, CRT_BRIGHT)
	_box(column, Vector3(-0.078, 0.976, 0.070), Vector3(0.003, 0.032, 0.002), _steel, 0.0)
	var stock: Label3D = _crt_label(column, Vector3(0.048, 0.976, 0.072), "", 0.031, MINT)
	_stocks.append(stock)
	_show_stock(index)
	_set_stack_ratio(index, _magazine_ratio(index, _pools[index].get_remaining_count()), false)

	_button(column, "Select", Vector2(0.0, 0.900), Vector2(0.284, 0.056),
			"COLUMN %d" % (index + 1), 0.033, _select.bind(index, true), false, 0.064)

	# 黑市票仓扫描仪外挂读数条（购买 deal_scanner 后显示）
	var scanner_root: Node3D = Node3D.new()
	scanner_root.name = "ScannerOverlay"
	scanner_root.position = Vector3(0.0, 1.290, 0.086)
	scanner_root.visible = false
	column.add_child(scanner_root)
	_box(scanner_root, Vector3.ZERO, Vector3(0.364, 0.044, 0.017), _polymer, 0.005)
	_mesh(scanner_root, Vector3(0, 0, 0.009), _geo.rounded_bezel_frame(
		Vector2(0.342, 0.041), Vector2(0.328, 0.032), 0.008, 0.006, 0.003, 0.0015), _bezel_metal)
	_box(scanner_root, Vector3(0, 0, 0.008), Vector3(0.330, 0.033, 0.003), _ink, 0.001)
	for side: int in [-1, 1]:
		_box(scanner_root, Vector3(side * 0.178, -0.003, 0), Vector3(0.016, 0.049, 0.027), _chrome, 0.003)
	var led_mat: StandardMaterial3D = _material(MINT, 1.45)
	_rod(scanner_root, Vector3(-0.146, 0, 0.009), Vector3(-0.146, 0, 0.012), 0.009, _gold)
	_mesh(scanner_root, Vector3(-0.146, 0, 0.012), _geo.dome(0.006, 0.005), led_mat).rotation.x = PI * 0.5
	var scan_lbl: Label3D = _label(scanner_root, Vector3(-0.008, 0, 0.011), "", 0.026, MINT)
	scan_lbl.outline_size = 6
	scan_lbl.outline_modulate = Color("#061014")
	# 右侧三根短柱提示扫描状态。
	var mini_bars: Array = []
	for bi: int in range(3):
		var bmat: StandardMaterial3D = _material(MINT, 1.25)
		var bar: MeshInstance3D = _box(scanner_root, Vector3(0.123 + float(bi) * 0.013, -0.008, 0.011), Vector3(0.008, 0.016, 0.002), bmat, 0.0)
		bar.name = "MiniSpec%d" % bi
		mini_bars.append(bar)
	# 可往复巡航的激光读头 + 下垂半透明青绿激光扫描幕（仅扫过下方票仓玻璃，不遮文字）
	var read_head: MeshInstance3D = _box(scanner_root, Vector3(-SCANNER_TRAVEL, -0.015, 0.014), Vector3(0.042, 0.003, 0.003), led_mat, 0)
	read_head.name = "ReadHead"
	var optics: Detail = Detail.new()
	for side: int in [-1, 1]:
		optics.disc(Vector3(side * 22, -1, 3), 3, 2, led_mat)
	optics.finish(read_head, "LensCarriage")
	var curtain_grad: Gradient = Gradient.new()
	curtain_grad.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0)])
	curtain_grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	var curtain_tex: GradientTexture2D = GradientTexture2D.new()
	curtain_tex.gradient = curtain_grad
	curtain_tex.width = 32
	curtain_tex.height = 16
	curtain_tex.fill = GradientTexture2D.FILL_RADIAL
	curtain_tex.fill_from = Vector2(0.5, 0.5)
	curtain_tex.fill_to = Vector2(1.0, 0.5)
	var curtain_mat: StandardMaterial3D = StandardMaterial3D.new()
	curtain_mat.albedo_texture = curtain_tex
	curtain_mat.albedo_color = Color(0.28, 1.0, 0.78, 0.14)
	curtain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	curtain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	curtain_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	curtain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	curtain_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var curtain: MeshInstance3D = _mesh(read_head, Vector3(0.0, -0.132, -0.021), _geo.quad(Vector2(0.044, 0.215)), curtain_mat)
	curtain.name = "LaserCurtain"
	curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scanner_roots.append(scanner_root)
	_scanner_labels.append(scan_lbl)
	_scanner_led_mats.append(led_mat)
	_scanner_heads.append(read_head)
	_scanner_curtain_mats.append(curtain_mat)
	_scanner_mini_bars.append(mini_bars)
	_scanner_sweep_times.append(0.0)
	_refresh_scanner_display(index)


func _build_column_magazine(column: Node3D, theme: TicketThemeData) -> void:
	var is_slim: bool = _is_slim_theme(theme.theme_id)
	var stack_w: float = 0.132 if is_slim else 0.160
	var rail_x: float = 0.092 if is_slim else 0.106
	var rim_x: float = 0.069 if is_slim else 0.083
	var back_w: float = 0.226 if is_slim else 0.254
	var glass_w: float = 0.140 if is_slim else 0.168

	# 票仓背腔与左右精密金属导轨（含内侧导光边与机械滑槽筋）
	_box(column, Vector3(0, 1.142, 0.056), Vector3(back_w, 0.252, 0.012), _ink, 0.002)
	for side: int in [-1, 1]:
		_box(column, Vector3(side * rail_x, 1.142, 0.068), Vector3(0.044, 0.254, 0.018), _rail, 0.004)
		# 外缘镀铬压条
		_box(column, Vector3(side * (rail_x + 0.018), 1.142, 0.075), Vector3(0.007, 0.252, 0.008), _chrome, 0.002)
		var rim_tint: Color = theme.primary_color.lightened(0.22)
		_box(column, Vector3(side * rim_x, 1.142, 0.073), Vector3(0.004, 0.244, 0.006), _material(rim_tint, 0.45), 0.0)
	# 票仓顶部与底部金属压框
	_box(column, Vector3(0, 1.266, 0.076), Vector3(back_w + 0.006, 0.010, 0.012), _steel, 0.002)
	_box(column, Vector3(0, 1.018, 0.071), Vector3(back_w + 0.006, 0.016, 0.020), _steel, 0.003)
	_box(column, Vector3(0, 1.026, 0.079), Vector3(glass_w + 0.008, 0.003, 0.005), _chrome, 0.001)


	# 堆叠彩票本体（锚定底部，随出票收缩高度且纸层纹理由上至下平滑位移）
	var stack_mat: StandardMaterial3D = _make_stack_edge_material(theme)
	var stack_mesh: MeshInstance3D = _box(column, Vector3(0, CHUTE_STACK_BOTTOM_Y + CHUTE_STACK_MAX_H * 0.5, 0.062),
			Vector3(stack_w, CHUTE_STACK_MAX_H, 0.020), stack_mat, 0.0)
	stack_mesh.name = "TicketStack"
	_stack_meshes.append(stack_mesh)
	_stack_mats.append(stack_mat)

	# 顶部露出的最上面一张卡边缘（类似实机中票叠顶端露出的底色条）
	var cap: Node3D = Node3D.new()
	cap.name = "StackTopCap"
	cap.position = Vector3(0, CHUTE_STACK_BOTTOM_Y + CHUTE_STACK_MAX_H, 0.062)
	column.add_child(cap)
	var top_stock: StandardMaterial3D = _material(Color("f4f1e6"))
	top_stock.roughness = 0.72
	_box(cap, Vector3(0, 0.002, 0.0), Vector3(stack_w, 0.004, 0.020), top_stock, 0.0)
	var peek_color: Color = theme.primary_color.lightened(0.18)
	if theme.theme_id == "karrots":
		peek_color = Color("#ffe83b")
	elif theme.theme_id == "brew_pub_joe":
		peek_color = Color("#ffd938")
	elif theme.theme_id == "one_nation_one_flag":
		peek_color = Color("#e03382")
	var peek_mat: StandardMaterial3D = _material(peek_color, 0.12)
	peek_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mesh(cap, Vector3(0, 0.007, 0.0095), _geo.quad(Vector2(stack_w - 0.004, 0.012)), peek_mat)
	_stack_caps.append(cap)
	_stack_tweens.append(null)
	_stack_ratios.append(1.0)

	# 前方透明亚克力视窗（带斜纹反光与边缘高光）
	var glass_pane: MeshInstance3D = _mesh(column, Vector3(0, 1.143, 0.0778), _geo.quad(Vector2(glass_w, 0.244)), _glass)
	glass_pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _feed_wheel(column: Node3D, y: float, driven: bool) -> Node3D:
	var d: Detail = Detail.new()
	var metal: Material = Detail.bronze() if driven else _rail
	d.ring(Vector3.ZERO, 21.6, 16, 6, metal)
	for i: int in range(10):
		var axis: Basis = Basis(Vector3.BACK, TAU * i / 10.0)
		d.block(axis.y * 23, Vector3(6.2, 4.8, 5), metal, 0.6, axis)
		if i % 2 == 0:
			d.block(axis.y * 11, Vector3(3, 12, 4), metal, 0, axis)
	d.disc(Vector3.ZERO, 7, 8, Detail.bronze())
	var wheel: Node3D = d.finish(column, "Pinion" if driven else "Idler")
	wheel.position = Vector3(0.161, y, 0.074)
	wheel.rotation.z = 0.0 if driven else PI / 10.0
	return wheel


func _build_feed_train(column: Node3D, holder: Node3D, width: float, index: int) -> void:
	var d: Detail = Detail.new()
	# 海报托架随扫描仪让位；收束装饰金线与花纹，黄铜仅用于齿轮传动与机械压杆接触件。
	d.rim(Vector3(0, -179, 73), Vector2(width + 9, 366), 5, 6, 9, _steel)
	d.finish(holder, "PosterMount")
	_retrofit.cartridge(d, width, index)
	var span: float = 183.0 - width * 0.5
	if span >= 46:
		_label(column, Vector3((span * 0.5 - 189.0) * 0.001, 1.526, 0.087),
				"%02d" % (index + 1), 0.039, Color("fff2db"))
	for s: int in [-1, 1]:
		var x: float = s * 161.0
		d.block(Vector3(x, 1141, 65), Vector3(61, 246, 6), _well_mat, 3)
	# 左侧标尺与滑块，右侧传动齿轮窗口。
	d.disc(Vector3(-154, 1138, 76), 5, 218, _steel, Basis.IDENTITY)
	for j: int in range(11):
		d.block(Vector3(-176, 1030 + j * 21.6, 77), Vector3(9 if j % 5 else 18, 2, 3), _steel)
	d.rim(Vector3(161, 1141, 72), Vector2(56, 113), 2, 6, 20, _rail)
	d.finish(column, "MagazineEscutcheon")
	_drives.append(_feed_wheel(column, 1.118, true))
	_idlers.append(_feed_wheel(column, 1.164, false))
	var half_stock: float = 66 if _is_slim_theme(_themes[index].theme_id) else 80
	d.block(Vector3(0, 10, 12), Vector3(half_stock * 2, 7, 9), _steel, 2)
	d.block(Vector3(-77, 6, 24), Vector3(155, 6, 5), _gold, 2)
	d.block(Vector3(-154, 5, 19), Vector3(22, 16, 13), _bezel_metal, 3)
	d.block(Vector3(-160, 5, 26), Vector3(33, 4, 3), _amber_led, 1)
	# 压板沿独立滑轨复位，换盒时不随票叠滑过上方海报。
	var follower: Node3D = d.finish(column, "Follower")
	follower.position.z = 0.062
	_followers.append(follower)


func _build_delivery_drive() -> void:
	var d: Detail = Detail.new()
	d.drum(1080, 13, 9, _rubber_mat, _rail)
	_delivery_roller = d.finish(self, "DeliveryDrum")
	_delivery_roller.position = Vector3(0, 0.376, 0.074)
	_flap.position.z = 0.089
	d.drum(310, 6, 5, _rubber_mat, _chrome)
	_intake_roller = d.finish(_high_bill_fx_rig, "ValidatorRoller")
	_intake_roller.position = Vector3(0.404, 0.653, 0.076)
	for s: int in [-1, 1]:
		d.ring(Vector3(404 + s * 164, 653, 78), 9, 5, 7, _gold)
	d.finish(_high_bill_fx_rig, "FeedBushings")
	d.block(Vector3(0, 232, 368), Vector3(1110, 40, 9), _well_mat, 4)
	d.rim(Vector3(0, 232, 373), Vector2(1110, 40), 4, 5, 10, _bezel_metal)
	for s: int in [-1, 1]:
		for y: int in [260, 1580]:
			d.block(Vector3(s * 685, y, 58), Vector3(65, 32, 16), _bezel_metal, 4)
			d.screw(Vector3(s * 685, y, 68), 7, _chrome, _ink)
		for j: int in range(3):
			d.block(Vector3(404 + s * 201, 598 + j * 16, 74), Vector3(13, 4, 7), _rail, 1)
		d.ring(Vector3(s * 560, 376, 76), 19, 11, 9, _steel)
		d.screw(Vector3(s * 560, 376, 82), 10, _chrome, _ink)
	d.ring(Vector3(0, 232, 376), 22, 14, 8, _steel)
	d.block(Vector3(0, 232, 377), Vector3(12, 12, 6), _active, 2, Basis(Vector3.BACK, PI / 4))
	for s: int in [-1, 1]:
		d.block(Vector3(s * 581, 301, 182), Vector3(24, 5, 313), _well_mat, 2)
		for z: int in [84, 318]:
			d.block(Vector3(s * 581, 295, z), Vector3(43, 22, 20), _bezel_metal, 4)
		for j: int in range(2):
			var rx: float = s * (285 + 158 * j)
			d.block(Vector3(rx, 214.5, 187), Vector3(19, 1, 270), _steel, 0.4)
	d.finish(self, "CoinDoorAndReturn")


func _build_controls() -> void:
	# 左侧购票控制区：原厂外壳 + 替换的电脑面板 + 磷光绿 CRT 状态屏 + 复古机械键帽
	_box(self, Vector3(-0.25, 0.625, 0.018), Vector3(0.794, 0.368, 0.066), _metal, 0.018)
	_box(self, Vector3(-0.25, 0.625, 0.022), Vector3(0.764, 0.342, 0.068), _retrofit.putty, 0.014)
	_box(self, Vector3(-0.25, 0.755, 0.056), Vector3(0.736, 0.066, 0.008), _bezel_metal, 0.004)
	_box(self, Vector3(-0.25, 0.755, 0.058), Vector3(0.722, 0.054, 0.008), _well_mat, 0.002)
	_mesh(self, Vector3(-0.25, 0.755, 0.0628), _geo.quad(Vector2(0.716, 0.050)), _crt_back_mat)
	_crt_label(self, Vector3(-0.592, 0.755, 0.064), ">", 0.036, CRT_HEADER)
	_wallet = _crt_label(self, Vector3(-0.44, 0.755, 0.064), "", 0.042, MINT)
	_status = _crt_label(self, Vector3(-0.073, 0.755, 0.064), "", 0.041, CRT_BRIGHT)
	_box(self, Vector3(-0.27, 0.756, 0.063), Vector3(0.004, 0.040, 0.004), _steel, 0.0)
	var info_glass: MeshInstance3D = _mesh(self, Vector3(-0.25, 0.755, 0.066), _geo.quad(Vector2(0.718, 0.052)), _crt_sheen_mat)
	info_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_button(self, "BuyOne", Vector2(-0.541, 0.625), Vector2(0.108, 0.132), "BUY\n×1", 0.036, _buy_batch.bind(1), false, 0.056)
	_button(self, "BuyFive", Vector2(-0.401, 0.625), Vector2(0.108, 0.132), "BUY\n×5", 0.036, _buy_batch.bind(5), false, 0.056)
	_button(self, "BuyTwenty", Vector2(-0.261, 0.625), Vector2(0.108, 0.132), "BUY\n×20", 0.036, _buy_batch.bind(20), false, 0.056)
	_button(self, "PlayAll", Vector2(-0.038, 0.625), Vector2(0.256, 0.132), "PLAY ALL", 0.048, _buy_batch.bind(0), false, 0.056)
	_halo(Vector3(-0.038, 0.625, 0.0725), Vector2(0.32, 0.18), Color(0.88, 0.20, 0.28, 0.36))

	# 票仓扫描仪解锁：花 $5 强制换新盒快捷按钮（平时隐藏）
	_reload_cover = Node3D.new()
	_reload_cover.name = "ReloadBlankingPlate"
	add_child(_reload_cover)
	_box(_reload_cover, Vector3(-0.25, 0.492, 0.057), Vector3(0.720, 0.056, 0.008), _bezel_metal, 0.004)
	# 遮板整件随扫描仪解锁移走，不盖住「换新盒」按钮。
	var seal: Detail = Detail.new()
	for x: int in [-589, 89]:
		seal.screw(Vector3(x, 492, 62), 9, _chrome, _ink)
	for i: int in range(7):
		seal.block(Vector3(-553 + 23 * i, 492, 62), Vector3(12, 39, 2), _well_mat, 0.5, Basis(Vector3.BACK, -0.29))
	seal.block(Vector3(-100, 492, 63), Vector3(253, 39, 4), _gold, 1, Basis(Vector3.BACK, -0.024))
	seal.finish(_reload_cover, "ServiceSeal")
	_label(_reload_cover, Vector3(-0.100, 0.492, 0.066), "VOID  /  03-17", 0.031, Color("211521")).rotation.z = -0.024
	_force_reload_root = Node3D.new()
	_force_reload_root.name = "ForceReloadControl"
	_force_reload_root.visible = false
	add_child(_force_reload_root)
	for sx: float in [-0.520, 0.020]:
		_box(_force_reload_root, Vector3(sx, 0.492, 0.057), Vector3(0.150, 0.054, 0.008), _bezel_metal, 0.004)
		for i: int in range(-1, 2):
			_box(_force_reload_root, Vector3(sx + i * 0.031, 0.492, 0.061), Vector3(0.006, 0.027, 0.002), _well_mat, 0.001).rotation.z = -0.28
	_button(
		_force_reload_root,
		"ForceReload",
		Vector2(-0.250, 0.492),
		Vector2(0.340, 0.038),
		"换新盒 $%d" % Catalog.FORCE_RELOAD_COST,
		0.028,
		_request_force_reload,
		true,
		0.058
	)

	# 右侧纸币校验器面板（石油蓝大头电脑外框 + 深炭内嵌进钞舱）
	_box(self, Vector3(0.404, 0.625, 0.019), Vector3(0.478, 0.364, 0.078), _metal, 0.018)
	_box(self, Vector3(0.404, 0.625, 0.024), Vector3(0.452, 0.338, 0.076), _retrofit.petrol, 0.012)

	# 顶部信用额磷光绿 CRT 视窗（深炭框 + CRT 绿底 + 等宽字 + 七段绿数码管）
	_box(self, Vector3(0.404, 0.756, 0.059), Vector3(0.436, 0.080, 0.014), _steel, 0.004)
	_box(self, Vector3(0.404, 0.756, 0.062), Vector3(0.426, 0.070, 0.014), _well_mat, 0.003)
	_mesh(self, Vector3(0.404, 0.756, 0.070), _geo.quad(Vector2(0.420, 0.064)), _crt_back_mat)
	_crt_label(self, Vector3(0.324, 0.756, 0.072), "> CREDIT $", 0.038, MINT)
	_digits = _mesh(self, Vector3(0.532, 0.756, 0.072), _geo.quad(Vector2(1, 1)), _material(CRT_BRIGHT))
	_digits.name = "CreditDigits"
	var credit_lens: MeshInstance3D = _mesh(self, Vector3(0.404, 0.756, 0.075), _geo.quad(Vector2(0.420, 0.066)), _crt_sheen_mat)
	credit_lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 一体化商业纸币校验器模块
	_box(self, Vector3(0.404, 0.635, 0.063), Vector3(0.432, 0.136, 0.018), _polymer, 0.007)
	# 顶部集成铭条 + 状态 LED
	_box(self, Vector3(0.375, 0.678, 0.072), Vector3(0.328, 0.034, 0.004), _well_mat, 0.002)
	_box(self, Vector3(0.375, 0.695, 0.073), Vector3(0.328, 0.002, 0.002), _steel, 0.0)
	_crt_label(self, Vector3(0.375, 0.678, 0.076), "INSERT BILL", 0.024, MINT)
	for led_i: int in range(2):
		var lx: float = 0.558 + led_i * 0.022
		var ly: float = 0.678
		_rod(self, Vector3(lx, ly, 0.071), Vector3(lx, ly, 0.0755), 0.0062, _chrome)
		var led_dome: MeshInstance3D = _mesh(self, Vector3(lx, ly, 0.0755),
				_geo.dome(0.0040, 0.0038, 12, 4), _green_led if led_i == 0 else _amber_led)
		led_dome.rotation.x = PI * 0.5

	# 大面额验钞模块专属双黄巡检灯 + 紫外青绿导光扫描束 + $100 赠额金粒组件（独立挂于 HighBillFxRig 避免静态合批）
	_high_bill_fx_rig = Node3D.new()
	_high_bill_fx_rig.name = "HighBillFxRig"
	add_child(_high_bill_fx_rig)
	_high_bill_led_mat = _material(Color("5c481c"), 0.0)
	_high_bill_led_b_mat = _material(Color("5c481c"), 0.0)
	_rod(_high_bill_fx_rig, Vector3(0.602, 0.678, 0.071), Vector3(0.602, 0.678, 0.076), 0.0068, _gold)
	var gold_led: MeshInstance3D = _mesh(_high_bill_fx_rig, Vector3(0.602, 0.678, 0.076),
			_geo.dome(0.0046, 0.0044, 12, 4), _high_bill_led_mat)
	gold_led.name = "HighBillGoldLed"
	gold_led.rotation.x = PI * 0.5
	_rod(_high_bill_fx_rig, Vector3(0.205, 0.678, 0.071), Vector3(0.205, 0.678, 0.076), 0.0068, _gold)
	var gold_led_b: MeshInstance3D = _mesh(_high_bill_fx_rig, Vector3(0.205, 0.678, 0.076),
			_geo.dome(0.0046, 0.0044, 12, 4), _high_bill_led_b_mat)
	gold_led_b.name = "HighBillGoldLedB"
	gold_led_b.rotation.x = PI * 0.5
	var gold_ramp: Gradient = Gradient.new()
	gold_ramp.colors = PackedColorArray([Color(Color("ffcf48"), 0.72), Color(Color("ffcf48"), 0.0)])
	var gold_tex: GradientTexture2D = GradientTexture2D.new()
	gold_tex.gradient = gold_ramp
	gold_tex.fill = GradientTexture2D.FILL_RADIAL
	gold_tex.fill_from = Vector2(0.5, 0.5)
	gold_tex.fill_to = Vector2(1.0, 0.5)
	var gold_halo_mat: StandardMaterial3D = _material(Color.WHITE)
	gold_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gold_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gold_halo_mat.albedo_texture = gold_tex
	_high_bill_led_halo = _mesh(_high_bill_fx_rig, Vector3(0.602, 0.678, 0.083), _geo.quad(Vector2(0.036, 0.036)), gold_halo_mat)
	_high_bill_led_halo.name = "HighBillGoldHalo"
	_high_bill_led_halo.visible = false

	# 进钞口紫外/青绿验钞光条与触发高速横扫光束
	_high_bill_uv_bar_mat = _material(Color("45f7d4"), 0.0)
	var uv_bar: MeshInstance3D = _box(_high_bill_fx_rig, Vector3(0.404, 0.642, 0.085), Vector3(0.324, 0.005, 0.004), _high_bill_uv_bar_mat, 0.001)
	uv_bar.name = "HighBillUvBar"
	uv_bar.visible = false
	var uv_grad: Gradient = Gradient.new()
	uv_grad.colors = PackedColorArray([Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0)])
	uv_grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	var uv_tex: GradientTexture2D = GradientTexture2D.new()
	uv_tex.gradient = uv_grad
	uv_tex.width = 32
	uv_tex.height = 16
	uv_tex.fill = GradientTexture2D.FILL_RADIAL
	uv_tex.fill_from = Vector2(0.5, 0.5)
	uv_tex.fill_to = Vector2(1.0, 0.5)
	_high_bill_uv_sweep_mat = StandardMaterial3D.new()
	_high_bill_uv_sweep_mat.albedo_texture = uv_tex
	_high_bill_uv_sweep_mat.albedo_color = Color(0.30, 1.0, 0.85, 0.0)
	_high_bill_uv_sweep_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_high_bill_uv_sweep_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_high_bill_uv_sweep_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_high_bill_uv_sweep_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_high_bill_uv_sweep_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_high_bill_uv_sweep = _mesh(_high_bill_fx_rig, Vector3(0.404, 0.624, 0.092), _geo.quad(Vector2(0.072, 0.044)), _high_bill_uv_sweep_mat)
	_high_bill_uv_sweep.name = "HighBillUvSweep"
	_high_bill_uv_sweep.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_high_bill_uv_sweep.visible = false

	_high_bill_reward = Props.new().build_bill_reward(_high_bill_fx_rig)
	# Confine the award to the fascia below the credit window (bottom y=0.716).
	_high_bill_reward.position = Vector3(0.404, 0.634, 0.118)
	_high_bill_reward.scale = Vector3.ONE * 0.00123

	# 紧凑内嵌倒角漏斗进钞框（无厚重下垂黑杠，彻底释放与下方 $10/$20/$50 的视觉间距）
	_mesh(self, Vector3(0.404, 0.614, 0.078),
			_geo.rounded_bezel_frame(Vector2(0.400, 0.074), Vector2(0.374, 0.056), 0.016, 0.008, 0.004, 0.003, 6),
			_polymer)
	_box(self, Vector3(0.404, 0.614, 0.074), Vector3(0.376, 0.058, 0.006), _well_mat, 0.001)
	# 左右对称暗铬精密导颊（干净利落，移除原断开拼凑的侧向箭头）
	for side: int in [-1, 1]:
		_box(self, Vector3(0.404 + side * 0.181, 0.614, 0.081), Vector3(0.012, 0.054, 0.014), _bezel_metal, 0.003)
		_box(self, Vector3(0.404 + side * 0.1745, 0.614, 0.082), Vector3(0.0025, 0.036, 0.011), _chrome, 0.001)

	# 保留原 BillSlotRim 节点名与拾取交互：升级为精致薄荷绿 LED 导光细框 + 深邃吞钞缝
	var slot_mat: StandardMaterial3D = _material(MINT, 0.82)
	slot_mat.roughness = 0.18
	var slot: MeshInstance3D = _mesh(self, NOTE_SLOT,
			_geo.rounded_bezel_frame(Vector2(0.336, 0.025), Vector2(0.324, 0.013), 0.010, 0.004, 0.002, 0.0012, 5),
			slot_mat)
	slot.name = "BillSlotRim"
	_cap_base_glow[slot] = 0.82
	_cap_hover_glow[slot] = 1.38
	_box(self, NOTE_SLOT - Vector3.BACK * 0.002, Vector3(0.328, 0.015, 0.008), _well_mat, 0.0)
	_halo(NOTE_SLOT + Vector3.BACK * 0.004, Vector2(0.42, 0.078), MINT)

	# 下方微倾承钞斜舌 + 居中单件无缝双层渐进导光箭（指向吞钞缝，完全收于护框内不压下方按钮）
	var feed_ramp: MeshInstance3D = _box(self, Vector3(0.404, 0.597, 0.083), Vector3(0.340, 0.024, 0.014), _polymer, 0.003)
	feed_ramp.name = "BillLowerGuide"
	feed_ramp.rotation.x = 0.24
	var bill_chev_hi: StandardMaterial3D = _material(MINT, 1.05)
	bill_chev_hi.roughness = 0.16
	var bill_chev_lo: StandardMaterial3D = _material(Color("2db893"), 0.58)
	bill_chev_lo.roughness = 0.20
	var ramp_lead: MeshInstance3D = _mesh(self, Vector3(0.404, 0.6025, 0.0908),
			_geo.chevron_arrow(0.044, 0.012, 0.0038, 0.0026, true), bill_chev_hi)
	ramp_lead.rotation.x = 0.24
	var ramp_trail: MeshInstance3D = _mesh(self, Vector3(0.404, 0.5935, 0.0930),
			_geo.chevron_arrow(0.034, 0.0095, 0.0030, 0.0022, true), bill_chev_lo)
	ramp_trail.rotation.x = 0.24
	for side: int in [-1, 1]:
		var guide_tick: MeshInstance3D = _box(self, Vector3(0.404 + side * 0.092, 0.598, 0.0910),
				Vector3(0.056, 0.0022, 0.0018), _bezel_metal, 0.0)
		guide_tick.rotation.x = 0.24

	_pickable(slot, "BillSlot", Vector2(0.40, 0.115), _insert.bind(10), 0.008)

	_bill_buttons_default = Node3D.new()
	_bill_buttons_default.name = "BillButtonsDefault"
	add_child(_bill_buttons_default)
	for i: int in range(BILL_VALUES.size()):
		var value: int = BILL_VALUES[i]
		_button(_bill_buttons_default, "Bill%d" % value, Vector2(0.404 + (i - 1) * 0.144, 0.511),
				Vector2(0.108, 0.052), "$%d" % value, 0.036, _insert.bind(value), true, 0.058)

	_bill_buttons_upgraded = Node3D.new()
	_bill_buttons_upgraded.name = "BillButtonsUpgraded"
	_bill_buttons_upgraded.visible = false
	add_child(_bill_buttons_upgraded)
	for i: int in range(BILL_VALUES_UPGRADED.size()):
		var value: int = BILL_VALUES_UPGRADED[i]
		var bx: float = 0.404 + (float(i) - 1.5) * 0.108
		_button(_bill_buttons_upgraded, "BillUp%d" % value, Vector2(bx, 0.511),
				Vector2(0.076, 0.052), "$%d" % value, 0.024 if value >= 100 else 0.030, _insert.bind(value), true, 0.058)


func _build_chute() -> void:
	var chute: Node3D = Node3D.new()
	chute.name = "Chute"
	add_child(chute)
	# 出票仓金属主体与防刮包边（复古灰绿铁皮底座清晰分段 + 深炭护框）
	_box(chute, Vector3(0, 0.318, 0.013), Vector3(1.198, 0.212, 0.056), _sage, 0.016)
	_box(chute, Vector3(0, 0.318, 0.040), Vector3(1.158, 0.180, 0.032), _well_mat, 0.004)
	_box(chute, Vector3(0, 0.418, 0.046), Vector3(1.196, 0.014, 0.026), _steel, 0.004)
	_box(chute, Vector3(0, 0.404, 0.060), Vector3(1.08, 0.007, 0.010), _active, 0.002)

	# 托盘底座与金属防刮护边（复古灰绿铁皮机身 + 枪灰钢前唇）
	_box(chute, Vector3(0, 0.194, 0.18), Vector3(1.194, 0.038, 0.362), _sage, 0.014)
	_box(chute, Vector3(0, 0.226, 0.352), Vector3(1.194, 0.068, 0.030), _bezel_metal, 0.008)
	_box(chute, Vector3(0, 0.259, 0.354), Vector3(1.186, 0.010, 0.034), Aged.polished_contact(_chrome), 0.004)
	_box(chute, Vector3(0, 0.205, 0.366), Vector3(1.178, 0.012, 0.008), _chrome, 0.003)

	# 底部耐磨防滑橡胶纹垫（顶面 y = 0.2145，严格低于落地票底面 y = 0.2155）
	_box(chute, Vector3(0, 0.2132, 0.188), Vector3(1.118, 0.0025, 0.304), _rubber_mat, 0.001)
	_box(chute, Vector3(0, 0.2135, 0.034), Vector3(1.118, 0.003, 0.006), _chrome, 0.0)
	_box(chute, Vector3(0, 0.2135, 0.340), Vector3(1.118, 0.003, 0.006), _chrome, 0.0)

	# 两对后壁导轨避开两侧取票箭头。
	for rx: float in [-0.50, -0.32, 0.32, 0.50]:
		_box(chute, Vector3(rx, 0.304, 0.056), Vector3(0.011, 0.162, 0.008), _steel, 0.002)
	var chute_chev_soft: StandardMaterial3D = _material(Color("e8b95a"), 0.56)
	chute_chev_soft.roughness = 0.22
	for side: int in [-1, 1]:
		_box(chute, Vector3(side * 0.580, 0.248, 0.180), Vector3(0.038, 0.094, 0.354), _steel, 0.008)
		# 侧壁顶部金属防刮包边与前端护角
		_box(chute, Vector3(side * 0.580, 0.296, 0.180), Vector3(0.040, 0.010, 0.354), _chrome, 0.003)
		_box(chute, Vector3(side * 0.582, 0.258, 0.354), Vector3(0.044, 0.028, 0.036), _chrome, 0.005)
		# 左右嵌入式单件无缝双层下导光箭（严格居中于 x = ±0.420 肋间槽位，上淡下亮）
		var bay_x: float = side * 0.420
		_mesh(chute, Vector3(bay_x, 0.298, 0.0585),
				_geo.rounded_bezel_frame(Vector2(0.084, 0.074), Vector2(0.072, 0.062), 0.007, 0.008, 0.005, 0.0018, 5),
				_bezel_metal)
		_mesh(chute, Vector3(bay_x, 0.298, 0.0572),
				_geo.rounded_disc(Vector2(0.074, 0.064), 0.005, 5), _well_mat)
		_mesh(chute, Vector3(bay_x, 0.311, 0.0605),
				_geo.chevron_arrow(0.046, 0.015, 0.0050, 0.0038, false), chute_chev_soft)
		_mesh(chute, Vector3(bay_x, 0.289, 0.0610),
				_geo.chevron_arrow(0.050, 0.017, 0.0058, 0.0044, false), _active)

	# 半透明防盗内翻挡板视觉件（悬挂于出票口上沿 y = 0.346..0.402，严格避让 y = 0.340 -> 0.217 出票轨迹）
	_rod(chute, Vector3(-0.565, 0.402, 0.064), Vector3(0.565, 0.402, 0.064), 0.0065, _chrome)
	for side: int in [-1, 1]:
		_box(chute, Vector3(side * 0.555, 0.402, 0.062), Vector3(0.024, 0.020, 0.020), _steel, 0.003)
	var flap_pivot: Node3D = Node3D.new()
	flap_pivot.name = "AntiTheftFlap"
	_flap = flap_pivot
	flap_pivot.position = Vector3(0, 0.402, 0.064)
	flap_pivot.rotation.x = -0.22
	chute.add_child(flap_pivot)
	var flap_sheet: MeshInstance3D = _mesh(flap_pivot, Vector3(0, -0.028, 0.002), _geo.quad(Vector2(1.11, 0.054)), _flap_mat)
	flap_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_box(flap_pivot, Vector3(0, -0.054, 0.002), Vector3(1.11, 0.006, 0.006), _chrome, 0.002)

	_chute_prompt = _label(chute, Vector3(0, 0.318, 0.088), "", 0.048, WARM)
	_chute_prompt.name = "PickupHint"
	_chute_prompt.visible = false
	_chute_pickup = Area3D.new()
	_chute_pickup.name = "ChuteTickets"
	_chute_pickup.position = Vector3(0, 0.238, 0.205)
	_chute_pickup.collision_mask = 0
	_chute_pickup.input_ray_pickable = false
	var pickup_box: BoxShape3D = BoxShape3D.new()
	pickup_box.size = Vector3(0.32, 0.08, 0.24)
	_chute_pickup_shape = CollisionShape3D.new()
	_chute_pickup_shape.shape = pickup_box
	_chute_pickup_shape.disabled = true
	_chute_pickup.add_child(_chute_pickup_shape)
	chute.add_child(_chute_pickup)
	_chute_pickup.mouse_entered.connect(_hover_chute)
	_chute_pickup.mouse_exited.connect(_leave_chute)
	_chute_pickup.input_event.connect(_press_chute)


func _build_lucky_magnet_mount() -> void:
	# 挂载于售货机右侧中上部立柱外缘安全空位（y = 1.135），在主镜头下彻底避开背景管道压力表（x=0.997, y=1.303），
	# 同时严格避让下方 T-Handle 安全门锁（y <= 0.928）与前缘蓝色霓虹灯管。
	_magnet_root = Node3D.new()
	_magnet_root.name = "LuckyMagnetMount"
	_magnet_root.position = Vector3(0.718, 1.135, 0.014)
	_magnet_root.rotation = Vector3(0.0, -0.14, 0.0)
	_magnet_root.visible = false
	add_child(_magnet_root)

	# 黑市外挂改装抱箍/L型角铁安装座 + 防刮橡胶垫片 + 紧固螺栓 + 接线柱与编织电源线
	var retrofit: Node3D = Node3D.new()
	retrofit.name = "RetrofitBracket"
	_magnet_root.add_child(retrofit)

	# 1) 贴合机台右侧立柱的橡胶防刮垫片与重型钢制背板
	_box(retrofit, Vector3(-0.002, 0.0, 0.0), Vector3(0.006, 0.128, 0.060), _rubber_mat, 0.001)
	_box(retrofit, Vector3(0.005, 0.0, 0.0), Vector3(0.009, 0.120, 0.054), _steel, 0.002)
	# 上下 L 型角铁抱箍耳片 + 黄铜加强筋 + 紧固六角螺栓
	for sy: float in [-1.0, 1.0]:
		_box(retrofit, Vector3(0.022, sy * 0.048, 0.0), Vector3(0.036, 0.010, 0.048), _steel, 0.002)
		_mesh(retrofit, Vector3(0.028, sy * 0.056, 0.0), _geo.hex_prism(0.0045, 0.008), _gold)

	# 2) 下方黑市供电接线盒 + 铜接线柱 + 短段编织电源线接入机台侧缝
	var jbox: Node3D = Node3D.new()
	jbox.position = Vector3(0.008, -0.072, -0.004)
	retrofit.add_child(jbox)
	_box(jbox, Vector3.ZERO, Vector3(0.022, 0.026, 0.034), _polymer, 0.003)
	for sz: float in [-0.007, 0.007]:
		var term: MeshInstance3D = _mesh(jbox, Vector3(0.014, 0.003, sz), _geo.cylinder(0.0032, 0.007), _gold)
		term.rotation.z = PI * 0.5
	var tap_led: MeshInstance3D = _mesh(jbox, Vector3(0.012, -0.006, 0.0), _geo.dome(0.0028, 0.0024, 10, 4), _amber_led)
	tap_led.rotation.z = -PI * 0.5

	var cable_mat: StandardMaterial3D = _material(Color("1a1d24"))
	cable_mat.roughness = 0.82
	cable_mat.metallic = 0.08
	_surfaces.apply(cable_mat, &"rubber_rib", 0.24)
	var cable_pts: PackedVector3Array = PackedVector3Array([
		Vector3(0.016, -0.068, 0.006),
		Vector3(0.026, -0.084, 0.002),
		Vector3(0.022, -0.104, -0.018),
		Vector3(0.006, -0.114, -0.044),
		Vector3(-0.008, -0.110, -0.064),
	])
	_mesh(retrofit, Vector3.ZERO, _geo.tube(cable_pts, 0.0042), cable_mat)
	var coil_lead: PackedVector3Array = PackedVector3Array([
		Vector3(0.018, -0.062, -0.006),
		Vector3(0.036, -0.056, -0.002),
		Vector3(0.058, -0.044, 0.004),
	])
	_mesh(retrofit, Vector3.ZERO, _geo.tube(coil_lead, 0.0024), _gold)
	var grommet: MeshInstance3D = _mesh(retrofit, Vector3(-0.006, -0.110, -0.064), _geo.cylinder(0.0085, 0.006), _rubber_mat)
	grommet.rotation.z = PI * 0.5

	# 3) 磁铁本体挂点（精准坐入抱箍马鞍槽，保留 Lv1 / Lv2 外观切换）
	var mag_holder: Node3D = Node3D.new()
	mag_holder.name = "MagnetHolder"
	mag_holder.position = Vector3(0.010, 0.0, 0.0)
	mag_holder.rotation = Vector3(0.0, 0.0, -PI * 0.5)
	_magnet_root.add_child(mag_holder)

	var props: Props = Props.new()
	_magnet_lv1 = Node3D.new()
	_magnet_lv1.name = "MagnetLv1"
	_magnet_lv1.visible = false
	mag_holder.add_child(_magnet_lv1)
	_magnet_prop_lv1 = props.build_magnet(_magnet_lv1, false, 1)

	_magnet_lv2 = Node3D.new()
	_magnet_lv2.name = "MagnetLv2"
	_magnet_lv2.visible = false
	mag_holder.add_child(_magnet_lv2)
	_magnet_prop_lv2 = props.build_magnet(_magnet_lv2, false, 2)


func _build_magnet_waves() -> void:
	var path: PackedVector3Array = PackedVector3Array()
	for i: int in range(49):
		var a: float = TAU * i / 48.0
		path.append(Vector3(cos(a), sin(a), 0) * 0.10)
	var loop: Mesh = _geo.tube(path, 0.0035)
	for i: int in range(2):
		var mat: StandardMaterial3D = _material(Color.WHITE)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		var wave: MeshInstance3D = _mesh(self, Vector3.ZERO, loop, mat)
		wave.name = "MagnetWave%d" % i
		wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_magnet_waves.append(wave)
	var spark_mat: StandardMaterial3D = _material(Color("b3fbff"), 2.1)
	var gold_mat: StandardMaterial3D = _material(Color("ffce59"), 1.8)
	for i: int in range(10):
		var spark: MeshInstance3D = _box(self, Vector3.ZERO, Vector3(0.024, 0.004, 0.002), spark_mat if i % 2 == 0 else gold_mat, 0)
		spark.name = "MagnetSpark%d" % i
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_magnet_sparks.append(spark)
	_sample_magnet_waves(0)


func _sample_magnet_waves(p: float) -> void:
	# Keep the front-facing ellipses clear of the glass, scanner and price tags.
	for i: int in range(_magnet_waves.size()):
		var wave: MeshInstance3D = _magnet_waves[i]
		var u: float = clampf((p - 0.08 - i * 0.11) / 0.78, 0, 1)
		wave.visible = u > 0 and u < 1 and (i == 0 or _magnet_lv2.visible)
		var mat: StandardMaterial3D = wave.material_override as StandardMaterial3D
		if not wave.visible:
			wave.transform = Transform3D.IDENTITY
			mat.albedo_color.a = 0
			continue
		var travel: float = smoothstep(0, 0.72, u)
		wave.position = Vector3(lerpf(0.82, _magnet_target_x, travel), 1.143, 0.122 + i * 0.009)
		wave.scale = Vector3(0.34 + 1.48 * u, 0.24 + 0.85 * u, 1)
		var tint: Color = Color("26deff") if i == 0 else Color("a342ff").lerp(Color("ffbe29"), smoothstep(0.57, 0.79, u))
		mat.albedo_color = Color(tint, smoothstep(0, 0.11, u) - smoothstep(0.66, 1, u))
	var impact: float = clampf((p - Props.MAGNET_CONTACT) / 0.37, 0, 1)
	for i: int in range(_magnet_sparks.size()):
		var spark: MeshInstance3D = _magnet_sparks[i]
		spark.visible = impact > 0 and impact < 1
		if not spark.visible:
			spark.transform = Transform3D.IDENTITY
			continue
		var angle: float = TAU * i / _magnet_sparks.size() + 0.22
		var radius: float = 0.023 + (0.12 + 0.02 * (i % 3)) * sqrt(impact)
		spark.position = Vector3(_magnet_target_x + radius * cos(angle), 1.143 + 0.59 * radius * sin(angle), 0.14)
		spark.rotation.z = angle
		spark.scale = Vector3.ONE * maxf(0.01, 1.0 - impact * impact)


func _stop_magnet() -> void:
	_magnet_fx_time = 0
	_magnet_target_x = 0
	_sample_magnet_waves(0)
	Props.sample_motion(_magnet_prop_lv1, 0)
	Props.sample_motion(_magnet_prop_lv2, 0)


func _button(parent: Node3D, id: String, center: Vector2, size: Vector2, caption: String,
		height: float, action: Callable, bill: bool = false, mount_z: float = 0.056) -> void:
	var is_large: bool = size.y >= 0.11
	var is_batch_key: bool = id == "BuyOne" or id == "BuyFive" or id == "BuyTwenty"
	var is_hero: bool = id == "PlayAll"
	var is_gold_bill: bool = id == "BillUp100"
	# 严格同心圆角几何参数（小按钮与窄批量键使用克制圆角与紧凑护圈，避免鼓成“果冻块”或挤碰）
	var r_cap: float = 0.014 if is_batch_key else (0.018 if is_large else minf(0.0085, size.y * 0.16))
	var well_gap: float = 0.0030 if is_batch_key else (0.0038 if is_large else 0.0028)
	var well_wall: float = 0.0014 if is_batch_key else (0.0018 if is_large else 0.0014)
	var bezel_rim: float = 0.0068 if is_batch_key else (0.0104 if is_large else 0.0068)
	if id.begins_with("BillUp") or id == "ForceReload":
		bezel_rim = 0.0058
	var r_well_in: float = r_cap + well_gap
	var r_bezel_in: float = r_well_in + well_wall
	var r_bezel_out: float = r_bezel_in + bezel_rim

	var well_inner: Vector2 = size + Vector2.ONE * (well_gap * 2.0)
	var bezel_inner: Vector2 = well_inner + Vector2.ONE * (well_wall * 2.0)
	var bezel_outer: Vector2 = bezel_inner + Vector2.ONE * (bezel_rim * 2.0)

	var bezel_depth: float = 0.017 if is_large else 0.013
	var bezel_embed: float = 0.002
	var bezel_center_z: float = mount_z + bezel_depth * 0.5 - bezel_embed
	var bezel_front_z: float = mount_z + bezel_depth - bezel_embed
	var bezel_inset: float = 0.0045 if is_large else 0.0030

	# 1) 嵌入式圆角金属护圈（PLAY ALL / $100 拉丝金边，其余按钮深邃暗铬/钢边，紧贴门板无悬空）
	var bezel_mat: StandardMaterial3D = _gold if (is_hero or is_gold_bill) else _bezel_metal
	_mesh(parent, Vector3(center.x, center.y, bezel_center_z),
			_geo.rounded_bezel_frame(bezel_outer, bezel_inner, bezel_depth, r_bezel_out, r_bezel_in, bezel_inset, 6),
			bezel_mat)

	# 2) 深色沉孔槽（圆角消光内衬壁 + 沉孔深底板，形成均匀精致的装配缝隙阴影）
	var well_depth: float = bezel_depth - 0.0012
	_mesh(parent, Vector3(center.x, center.y, bezel_center_z - 0.0004),
			_geo.rounded_bezel_frame(bezel_inner + Vector2(0.0004, 0.0004), well_inner,
				well_depth, r_bezel_in + 0.0002, r_well_in, 0.0005, 6),
			_well_mat)
	_mesh(parent, Vector3(center.x, center.y, mount_z + 0.0025),
			_geo.rounded_disc(bezel_inner, r_bezel_in, 6), _well_mat)

	# 3) 复古工业大头电脑机械按键（克制哑光键帽 + 柔和内背光；PLAY ALL 保留复古红主行动键）
	var cap_depth: float = 0.022 if is_large else 0.017
	var front_bevel: float = 0.0055 if is_large else 0.0034
	var dome_height: float = 0.0014 if is_large else 0.0009
	var protrusion: float = 0.0105 if is_large else 0.0075
	var press_travel: float = 0.0078 if is_large else 0.0056
	var rest_z: float = bezel_front_z + protrusion - cap_depth * 0.5
	var press_z: float = rest_z - press_travel

	var is_select_key: bool = id == "Select"
	var base_col: Color = Color("8f6822") if is_gold_bill else (Color("244a3c") if bill else (Color("b82230") if is_hero else (Color("2d383d") if is_batch_key else Color("4a473c"))))
	var glow_col: Color = Color("e8b954") if is_gold_bill else (Color("2db86a") if bill else (Color("e03646") if is_hero else (Color("34b8cf") if is_batch_key else Color("7acbe0"))))
	var base_glow: float = 0.44 if is_gold_bill else (0.34 if bill else (0.48 if is_hero else (0.22 if is_batch_key else 0.26)))
	var hover_glow: float = 0.96 if is_gold_bill else (0.82 if bill else (1.02 if is_hero else 0.78))

	var mat: StandardMaterial3D = _material(base_col, base_glow)
	mat.emission = glow_col
	mat.detail_enabled = true
	mat.detail_albedo = Aged.scuffed_acrylic()
	mat.albedo_texture = _cap_grad_tex
	mat.emission_texture = _cap_grad_tex
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	mat.roughness = 0.34
	mat.metallic = 0.08
	mat.metallic_specular = 0.42
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.28
	mat.clearcoat_roughness = 0.24

	var cap_mesh: ArrayMesh = _geo.arcade_button_cap(size, cap_depth, r_cap, front_bevel, dome_height, 6, 4)
	var cap: MeshInstance3D = _mesh(parent, Vector3(center.x, center.y, rest_z), cap_mesh, mat)
	cap.name = id + "Cap"
	if is_hero:
		var trim: Detail = Detail.new()
		trim.rim(Vector3(0, 0, cap_depth * 500 + 0.1), size * 1000 - Vector2.ONE * 8,
				2.0, 2.2, r_cap * 1000 - 3, _bezel_metal)
		trim.finish(cap, "KeycapPinstripe")
	_cap_rest_z[cap] = rest_z
	_cap_press_z[cap] = press_z
	_cap_base_glow[cap] = base_glow
	_cap_hover_glow[cap] = hover_glow

	# 内嵌丝印字标（复古米白/CRT 绿）+ 表层透明圆角护片
	var label_z: float = cap_depth * 0.5 + dome_height + 0.0004
	var lbl_tint: Color = Color("c8ffd8") if bill else (Color("f2e8d0") if (is_batch_key or is_select_key) else Color(1.0, 0.96, 0.90, 0.96))
	var lbl: Label3D = _label(cap, Vector3(0.0, 0.0, label_z), caption, height, lbl_tint)
	if bill:
		lbl.position.y = 0.004
	if id == "ForceReload":
		_reload_caption = lbl
	if id.begins_with("BillUp") or is_batch_key or is_hero:
		var max_line_width: float = 0.0
		for line_text: String in caption.split("\n"):
			max_line_width = maxf(max_line_width, _font.get_string_size(line_text, HORIZONTAL_ALIGNMENT_LEFT, -1, lbl.font_size).x)
		if max_line_width > 0.0:
			var pad_x: float = 0.012 if id.begins_with("BillUp") else 0.016
			lbl.pixel_size = minf(lbl.pixel_size, (size.x - pad_x) / max_line_width)
	lbl.outline_size = 5 if is_large else 4
	lbl.outline_modulate = Color(0.02, 0.15, 0.13, 0.78) if bill else Color(0.24, 0.02, 0.06, 0.78)
	lbl.render_priority = 0

	var lens_size: Vector2 = size - Vector2.ONE * (front_bevel * 2.05)
	var lens_radius: float = maxf(0.002, r_cap - front_bevel * 1.02)
	var lens: MeshInstance3D = _mesh(cap, Vector3(0.0, 0.0, label_z + 0.0005),
			_geo.rounded_disc(lens_size, lens_radius, 6), _cap_lens_mat)
	lens.name = "AcrylicLens"
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var hit_pad: Vector2 = Vector2(0.008, 0.020) if is_batch_key else Vector2(0.024, 0.024)
	_pickable(cap, id, size + hit_pad, action)

# 票面与飞出票共用同一套印花。字符只描述图案，价格和库存由票池提供。
const ART: Array = [
	[
		"      ###  ##    ",
		"    ##gg###gg#   ",
		"    #gGgg#gGg### ",
		"     #gGGGggGgg# ",
		"    ###ggGgg###  ",
		"   #woooor##     ",
		"  #woooooooo#    ",
		"  #o#ooo#ooor#   ",
		"  #o#ooo#ooor#   ",
		"  #oo###ooorr#   ",
		"  #ooooooorr#    ",
		"  #rrooorr##     ",
		"  #oooorr#       ",
		"  #orr###        ",
		"  ###            ",
	], [
		"      #####      ",
		"     #wwyyy#     ",
		"    #yyyyyyo#    ",
		"   #wwwwwwwoo#   ",
		"   #yyyyyyyoO#   ",
		"   #oooooooOO#   ",
		"  #############  ",
		" #wwyyyy#wwyyyy# ",
		"#yyyyyo#yyyyyyo# ",
		"#wwwww#wwwwwwooO#",
		"#yyyyy#yyyyyyoOO#",
		"#ooooo#ooooooOOO#",
		"#################",
	], [
		"       ###       ",
		"      #wyyo#     ",
		"       #yo#      ",
		"###    #y#    ###",
		"#wy#  #wyO#  #wy#",
		"#yy#  #yyy#  #yo#",
		"#wyy##wywyy##yyo#",
		" #yyooywrwyoyyo# ",
		" #wyyywrrrwyoyo# ",
		" #oybyywryyybyo# ",
		" #oyyyyywyyyyoo# ",
		"  #ooooooooooo#  ",
		"  #wwyyyyyyyyy#  ",
		"  #ooooooooooo#  ",
		"   ###########   ",
	]
]


func _poster(index: int, primary: Color) -> StandardMaterial3D:
	var art: Array = ART[index]
	var palette: Dictionary = {"#": "301831", "G": "459631", "g": "a7ed42", "w": "fffbd7",
			"o": "ff951a", "r": "ed3635", "y": "ffdf39", "O": "b25a17", "b": "40edff"}
	var image: Image = Image.create(128, 112, false, Image.FORMAT_RGB8)
	var base: Color = primary.lerp(Color("3f129d"), 0.22)
	for y: int in range(112):
		for x: int in range(128):
			var v: Vector2 = Vector2(x - 64, y - 67)
			var ray: float = 0.12 if sin(v.angle() * 16.0) > 0 else 0.0
			image.set_pixel(x, y, base.lightened(ray + 0.5 * exp(-v.length_squared() / 1800.0)))
	for row: int in range(art.size()):
		var line: String = art[row]
		for col: int in range(line.length()):
			if line[col] != " ":
				image.fill_rect(Rect2i(30 + col * 4, 38 + row * 4, 4, 4), Color(palette[line[col]]))
	for star: Vector2i in [Vector2i(15, 53), Vector2i(108, 79), Vector2i(101, 40), Vector2i(30, 93)]:
		image.fill_rect(Rect2i(star - Vector2i(5, 1), Vector2i(12, 3)), WARM)
		image.fill_rect(Rect2i(star - Vector2i(1, 6), Vector2i(3, 14)), Color.WHITE)
	var mat: StandardMaterial3D = _material(Color.WHITE)
	mat.albedo_texture = ImageTexture.create_from_image(image)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


func _is_slim_theme(theme_id: String) -> bool:
	return theme_id == "brew_pub_joe" or theme_id == "one_nation_one_flag"


func _is_printed_theme(theme_id: String) -> bool:
	return theme_id == "karrots" or theme_id == "brew_pub_joe" or theme_id == "one_nation_one_flag"


func _printed_cover_material(theme: TicketThemeData) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = theme.primary_color.darkened(0.25)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var chute_mat: StandardMaterial3D = StandardMaterial3D.new()
	chute_mat.albedo_color = theme.primary_color.darkened(0.25)
	chute_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	chute_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_chute_print_mats[theme.theme_id] = chute_mat
	if DisplayServer.get_name() == "headless":
		mat.albedo_color = Color(0.95, 0.95, 0.95)
		chute_mat.albedo_color = Color(0.95, 0.95, 0.95)
		return mat

	var bake_size: Vector2i = BrewPubJoePrint.BASE_SIZE if _is_slim_theme(theme.theme_id) else Vector2i(512, 832)
	var mat_id: int = mat.get_instance_id()
	var chute_mat_id: int = chute_mat.get_instance_id()
	var theme_id: String = theme.theme_id
	Surfaces.enqueue_viewport_bake(
		self,
		bake_size,
		func() -> Control:
			var sample: TicketData = TicketData.new(1, theme_id, theme.price)
			if theme_id == "brew_pub_joe":
				return BrewPubJoePrint.new(BrewPubJoePrint.Plate.COVER, sample, theme)
			if theme_id == "one_nation_one_flag":
				return OneNationPrint.new(OneNationPrint.Plate.COVER, sample, theme)
			return KarrotsPrint.new(KarrotsPrint.Plate.COVER, sample, theme),
		func(baked: ImageTexture) -> void:
			Surfaces.cache_ticket_cover(theme_id, baked)
			var disp: StandardMaterial3D = instance_from_id(mat_id) as StandardMaterial3D
			if disp != null:
				disp.albedo_color = Color(0.95, 0.95, 0.95)
				disp.albedo_texture = baked
			var chute: StandardMaterial3D = instance_from_id(chute_mat_id) as StandardMaterial3D
			if chute != null:
				chute.albedo_color = Color(0.95, 0.95, 0.95)
				chute.albedo_texture = baked,
		0,
		true,
		func() -> bool: return Surfaces.is_ticket_art_ready(theme_id)
	)
	return mat


func _make_stack_edge_material(theme: TicketThemeData) -> StandardMaterial3D:
	var img: Image = Image.create(64, 256, false, Image.FORMAT_RGB8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 9001 + theme.theme_id.hash()
	var edge_a: Color
	var edge_b: Color
	var core: Color
	match theme.theme_id:
		"karrots":
			edge_a = Color("#e35e4a")
			edge_b = Color("#ef8148")
			core = Color("#f0dfd0")
		"brew_pub_joe":
			edge_a = Color("#dfa11c")
			edge_b = Color("#f4d13e")
			core = Color("#f4edd6")
		"one_nation_one_flag":
			edge_a = Color("#cc1a21")
			edge_b = Color("#e03382")
			core = Color("#f2eff2")
		_:
			edge_a = Color("#7444b8")
			edge_b = Color("#a86be6")
			core = Color("#ece2f5")

	for y: int in range(256):
		var layer: int = y % 4
		var jitter: float = rng.randf_range(-0.06, 0.06)
		var base_col: Color
		if layer == 0:
			base_col = edge_a.darkened(0.32)
		elif layer == 1:
			base_col = core.darkened(maxf(0.0, -jitter))
		elif layer == 2:
			base_col = edge_a.lerp(edge_b, rng.randf())
		else:
			base_col = edge_b.darkened(0.14)
		for x: int in range(64):
			var u: float = float(x) / 63.0
			var side_shade: float = 0.76 + 0.24 * sin(PI * u)
			var grain: float = rng.randf_range(-0.025, 0.025)
			var c: Color = Color(
				clampf(base_col.r * side_shade + grain, 0.0, 1.0),
				clampf(base_col.g * side_shade + grain, 0.0, 1.0),
				clampf(base_col.b * side_shade + grain, 0.0, 1.0)
			)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.roughness = 0.68
	mat.emission_enabled = true
	mat.emission = edge_a
	mat.emission_energy_multiplier = 0.14
	return mat


func _make_glass_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = _surfaces.acrylic_sheen(Vector2i(128, 256), 0.17, 0.14)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


func _make_pouch_glass_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = _surfaces.acrylic_sheen(Vector2i(128, 256), 0.10, 0.13)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


func _make_chute_flap_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = _surfaces.chute_flap_texture(Vector2i(256, 64))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _make_button_lens_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = _surfaces.button_acrylic_lens(Vector2i(128, 128))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.render_priority = 1
	return mat


## 将售货机前门中同型静态零件（螺丝、铆钉、导流肋、卡扣等）合批为 MultiMeshInstance3D，避免 Draw Call 暴涨。
func _batch_static_parts(root: Node3D) -> void:
	var groups: Dictionary = {}
	for child: Node in root.get_children():
		if child is Node3D and not child is MeshInstance3D and child.get_child_count() > 0:
			var cname: StringName = child.name
			if (
				cname != &"StackTopCap"
				and cname != &"ScannerOverlay"
				and cname != &"ForceReloadControl"
				and cname != &"ReloadBlankingPlate"
				and cname != &"BillButtonsDefault"
				and cname != &"BillButtonsUpgraded"
				and cname != &"HighBillFxRig"
				and cname != &"LuckyMagnetMount"
				and not (child is Area3D)
			):
				_batch_static_parts(child as Node3D)
		var part: MeshInstance3D = child as MeshInstance3D
		if part == null or part.get_child_count() != 0:
			continue
		if _frames.has(part):
			continue
		var n: String = String(part.name)
		if (
			n == "TicketStack"
			or n == "CreditDigits"
			or n == "BillSlotRim"
			or n == "HighBillGoldLed"
			or n == "HighBillGoldHalo"
			or n.ends_with("Cap")
		):
			continue
		var material: StandardMaterial3D = part.material_override as StandardMaterial3D
		if material == null or material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var key: Array = [part.mesh, material]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(part)
	for key: Array in groups:
		var copies: Array = groups[key]
		if copies.size() < 3:
			continue
		var batch: MultiMesh = MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = key[0] as Mesh
		batch.instance_count = copies.size()
		for i: int in range(copies.size()):
			var p: MeshInstance3D = copies[i] as MeshInstance3D
			batch.set_instance_transform(i, p.transform)
			p.free()
		var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
		inst.name = "StaticBatch%d" % root.get_child_count()
		inst.multimesh = batch
		inst.material_override = key[1] as StandardMaterial3D
		root.add_child(inst)

# Viewport 会对可拾取的 Area3D 发出鼠标射线，命中范围固定，不随按键回弹。
func _pickable(cap: MeshInstance3D, id: String, size: Vector2, action: Callable, offset: float = 0.0) -> void:
	var area: Area3D = Area3D.new()
	area.name = id
	area.position = cap.position + Vector3.UP * offset
	area.collision_mask = 0
	area.input_ray_pickable = true
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(size.x, size.y, 0.054)
	var hit: CollisionShape3D = CollisionShape3D.new()
	hit.shape = shape
	area.add_child(hit)
	cap.get_parent().add_child(area)
	area.mouse_entered.connect(_hover.bind(cap))
	area.mouse_exited.connect(_leave.bind(cap))
	area.input_event.connect(_press.bind(cap, action))


func _tween_cap_glow(cap: MeshInstance3D, target_energy: float, duration: float) -> void:
	if cap == null:
		return
	var mat: StandardMaterial3D = cap.material_override as StandardMaterial3D
	if mat == null:
		return
	var prev: Tween = _cap_glow_tweens.get(cap) as Tween
	if prev != null and prev.is_valid():
		prev.kill()
	var tw: Tween = cap.create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "emission_energy_multiplier", target_energy, duration)
	_cap_glow_tweens[cap] = tw


func _hover(cap: MeshInstance3D) -> void:
	if not _at_machine or _dispensing:
		return
	if _hovered == cap:
		return
	_leave(_hovered)
	_leave_chute()
	_hovered = cap
	if cap.name == &"BillSlotRim":
		EventBus.machine_hint_changed.emit("点击投钞 · 默认 $10")
	var hover_glow: float = float(_cap_hover_glow.get(cap, 1.12))
	_tween_cap_glow(cap, hover_glow, 0.11)
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)


func _leave(cap: MeshInstance3D) -> void:
	if cap != null and cap == _hovered:
		if cap.name == &"BillSlotRim":
			EventBus.machine_hint_changed.emit("")
		var base_glow: float = float(_cap_base_glow.get(cap, 0.56))
		_tween_cap_glow(cap, base_glow, 0.14)
		_hovered = null
		if not _chute_hovered:
			Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func can_switch_away() -> bool:
	return not _dispensing


func set_module_active(active: bool) -> void:
	if _module_active == active:
		return
	_module_active = active
	if not active:
		_reset_readers()
		_at_machine = false
		_leave(_hovered)
		_leave_chute()
	else:
		_at_machine = GameState.current_station == "machine"
		_sync_machine_upgrades()
		_reconcile_chute_count()
		_sync_chute_pickup()
		_refresh_affordable()


func _unhandled_input(event: InputEvent) -> void:
	if not _module_active or not _at_machine or not _dispensing:
		return
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_SPACE:
		_request_skip_dispense()
		get_viewport().set_input_as_handled()


func _hover_chute() -> void:
	if not _module_active or not _at_machine:
		return
	if not _dispensing and _stack.is_empty():
		return
	_leave(_hovered)
	_chute_hovered = true
	if not _dispensing:
		_paper.emission_energy_multiplier = 1.15
		for chute_mat: StandardMaterial3D in _chute_print_mats.values():
			if chute_mat != null:
				chute_mat.albedo_color = Color(1.12, 1.12, 1.06)
	_chute_prompt.modulate = MINT
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)


func _leave_chute() -> void:
	if not _chute_hovered:
		return
	_chute_hovered = false
	_paper.emission_energy_multiplier = 0.52
	for chute_mat: StandardMaterial3D in _chute_print_mats.values():
		if chute_mat != null:
			chute_mat.albedo_color = Color(0.95, 0.95, 0.95)
	_chute_prompt.modulate = WARM
	if _hovered == null:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _press_chute(_camera: Node, event: InputEvent, _point: Vector3, _normal: Vector3, _shape: int) -> void:
	if not _module_active or not _at_machine:
		return
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse == null or not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	if _dispensing:
		_request_skip_dispense()
		return
	if _stack.is_empty():
		return
	_collect_chute_tickets()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		Surfaces.cancel_bakes_for_owner(self)
		Geometry.prepare_for_deletion(self)


func _exit_tree() -> void:
	if is_queued_for_deletion():
		Surfaces.cancel_bakes_for_owner(self)
	if _magnet_fx_time > 0:
		_stop_magnet()
	if _hovered != null or _chute_hovered:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _press(_camera: Node, event: InputEvent, _point: Vector3, _normal: Vector3, _shape: int,
		cap: MeshInstance3D, action: Callable) -> void:
	if not _module_active or not _at_machine or _dispensing:
		return
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse == null or not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	if cap.name != &"BillSlotRim":
		var rest_z: float = float(_cap_rest_z.get(cap, cap.position.z))
		var press_z: float = float(_cap_press_z.get(cap, rest_z - 0.007))
		var prev_push: Tween = _cap_push_tweens.get(cap) as Tween
		if prev_push != null and prev_push.is_valid():
			prev_push.kill()
		var push: Tween = cap.create_tween()
		push.tween_property(cap, "position:z", press_z, BUTTON_PRESS_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		push.tween_property(cap, "position:z", rest_z, 0.115).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_cap_push_tweens[cap] = push
	action.call()
	if cap.name != &"BillSlotRim":
		var mat: StandardMaterial3D = cap.material_override as StandardMaterial3D
		if mat != null:
			var base_glow: float = float(_cap_base_glow.get(cap, 0.56))
			var hover_glow: float = float(_cap_hover_glow.get(cap, 1.08))
			var settle_glow: float = hover_glow if _hovered == cap else base_glow
			var prev_glow: Tween = _cap_glow_tweens.get(cap) as Tween
			if prev_glow != null and prev_glow.is_valid():
				prev_glow.kill()
			var pulse: Tween = cap.create_tween()
			pulse.tween_property(mat, "emission_energy_multiplier", hover_glow + 0.34, 0.035).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			pulse.tween_property(mat, "emission_energy_multiplier", settle_glow, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_cap_glow_tweens[cap] = pulse


func _change_station(station: String) -> void:
	if not _module_active:
		_at_machine = false
		return
	_at_machine = station == "machine"
	if not _at_machine:
		_reset_readers()
		_leave(_hovered)
		_leave_chute()
	elif not _dispensing:
		_reconcile_chute_count()
		_sync_chute_pickup()
		_refresh_affordable()


func _reconcile_chute_count() -> void:
	# 桌面按先进先出取票。已点击取走的批次即使未撕，也不应重新出现在槽内。
	_chute_count = mini(_chute_count, GameState.unopened_tickets.size())
	var excess: int = _stack.size() - _chute_count
	if excess <= 0:
		return
	for i: int in range(excess):
		var sheet: Node3D = _stack.pop_front()
		sheet.queue_free()
	for i: int in range(_stack.size()):
		_stack[i].position.y = 0.217 + float(i) * 0.0035


func _select(index: int, play_sfx: bool = false) -> void:
	_selected = index
	_update_feed_channel()
	_reload_caption.text = "换新盒 · 列%d   $%d" % [index + 1, Catalog.FORCE_RELOAD_COST]
	for i: int in range(_frames.size()):
		_frames[i].material_override = _active if i == index else _bezel_metal
	if play_sfx:
		var pitch: float = SELECT_PITCHES[index] if index < SELECT_PITCHES.size() else 1.0
		EventBus.sfx_requested.emit("column_select", pitch)
	_refresh_affordable()


func _set_dispensing(active: bool) -> void:
	_dispensing = active
	_update_feed_channel()
	GameState.set_dispensing(active)


func _show_stock(index: int, remaining_override: int = -1) -> void:
	var shown: int = _in_current_magazine(index, _pools[index].get_remaining_count()) if remaining_override < 0 else remaining_override
	_stocks[index].text = "余 %d 张" % shown
	_refresh_scanner_display(index)


func _refresh_scanner_display(index: int) -> void:
	if index < 0 or index >= _scanner_labels.size() or index >= _pools.size():
		return
	var pool: DealPool = _pools[index]
	var jackpots: int = pool.get_remaining_jackpot_count()
	var rtp: float = pool.get_remaining_expected_rtp()
	var lbl: Label3D = _scanner_labels[index]
	var led_mat: StandardMaterial3D = _scanner_led_mats[index]
	if jackpots <= 0:
		lbl.text = "大奖:0!  RTP:%.0f%%" % rtp
		lbl.modulate = Color("#ff4769")
		led_mat.albedo_color = Color("#ff3355")
		led_mat.emission = Color("#ff3355")
		led_mat.emission_energy_multiplier = 1.9
	else:
		lbl.text = "大奖:%d  RTP:%.0f%%" % [jackpots, rtp]
		var hot: bool = rtp >= 100.0
		lbl.modulate = WARM if hot else MINT
		led_mat.albedo_color = WARM if hot else MINT
		led_mat.emission = WARM if hot else MINT
		led_mat.emission_energy_multiplier = 1.65 if hot else 1.35


func _on_upgrade_state_changed(item_id: String, _value: int) -> void:
	if (
		item_id == Catalog.ID_DEAL_SCANNER
		or item_id == Catalog.ID_HIGH_BILL_MODULE
		or item_id == Catalog.ID_LUCKY_MAGNET
	):
		_sync_machine_upgrades()


func _sync_machine_upgrades() -> void:
	var has_scanner: bool = GameState.has_upgrade(Catalog.ID_DEAL_SCANNER)
	for i: int in range(_scanner_roots.size()):
		_sample_holders[i].scale = Vector3(0.85, 0.85, 1.0) if has_scanner else Vector3.ONE
		_scanner_roots[i].visible = has_scanner
		if has_scanner:
			_refresh_scanner_display(i)
	_reload_cover.visible = not has_scanner
	_set_button_group_enabled(_force_reload_root, has_scanner)

	var magnet_level: int = GameState.get_upgrade_level(Catalog.ID_LUCKY_MAGNET)
	if _magnet_root.visible != (magnet_level > 0) or _magnet_lv2.visible != (magnet_level >= 2):
		_stop_magnet()
	if _magnet_root != null:
		_magnet_root.visible = magnet_level > 0
		if _magnet_lv1 != null:
			_magnet_lv1.visible = magnet_level == 1
		if _magnet_lv2 != null:
			_magnet_lv2.visible = magnet_level >= 2

	var has_high_bill: bool = GameState.has_upgrade(Catalog.ID_HIGH_BILL_MODULE)
	_set_button_group_enabled(_bill_buttons_default, not has_high_bill)
	_set_button_group_enabled(_bill_buttons_upgraded, has_high_bill)
	_intake_roller.visible = has_high_bill
	(_high_bill_fx_rig.get_node(^"FeedBushings") as Node3D).visible = has_high_bill
	if _high_bill_fx_rig != null:
		var uv_bar: Node3D = _high_bill_fx_rig.get_node_or_null("HighBillUvBar") as Node3D
		if uv_bar != null:
			uv_bar.visible = has_high_bill
	if _high_bill_led_mat != null:
		if has_high_bill:
			_high_bill_led_mat.albedo_color = Color("ffd559")
			_high_bill_led_mat.emission_enabled = true
			_high_bill_led_mat.emission = Color("ffbe3b")
			_high_bill_led_mat.emission_energy_multiplier = 1.65
		else:
			_high_bill_led_mat.albedo_color = Color("3c3322")
			_high_bill_led_mat.emission_enabled = false
			_high_bill_led_mat.emission_energy_multiplier = 0.0
	if _high_bill_led_b_mat != null:
		if has_high_bill:
			_high_bill_led_b_mat.albedo_color = Color("ffd559")
			_high_bill_led_b_mat.emission_enabled = true
			_high_bill_led_b_mat.emission = Color("ffbe3b")
			_high_bill_led_b_mat.emission_energy_multiplier = 0.65
		else:
			_high_bill_led_b_mat.albedo_color = Color("3c3322")
			_high_bill_led_b_mat.emission_enabled = false
			_high_bill_led_b_mat.emission_energy_multiplier = 0.0
	if _high_bill_led_halo != null:
		_high_bill_led_halo.visible = has_high_bill


func _set_button_group_enabled(group: Node3D, enabled: bool) -> void:
	if group == null:
		return
	if not enabled and _hovered != null and group.is_ancestor_of(_hovered):
		_leave(_hovered)
	group.visible = enabled
	for child: Node in group.get_children():
		if child is Area3D:
			(child as Area3D).input_ray_pickable = enabled


func _request_force_reload() -> void:
	if not _at_machine or _dispensing:
		return
	if not GameState.has_upgrade(Catalog.ID_DEAL_SCANNER):
		return
	EventBus.force_reload_column_requested.emit(_selected)


func _on_force_reload_column_requested(column_index: int) -> void:
	if _dispensing:
		return
	if column_index < 0 or column_index >= _pools.size():
		return
	if not GameState.has_upgrade(Catalog.ID_DEAL_SCANNER):
		return
	if not GameState.pay_force_reload(Catalog.FORCE_RELOAD_COST):
		EventBus.sfx_requested.emit("insufficient_funds", 0.95)
		_status.text = "现金不足"
		EventBus.toast_requested.emit("现金不足，强制换新盒需要 $%d" % Catalog.FORCE_RELOAD_COST, "normal")
		return
	_set_dispensing(true)
	_leave(_hovered)
	_leave_chute()
	_pools[column_index].reset_box()
	_box_numbers[column_index] += 1
	if column_index < _scanner_sweep_times.size():
		_scanner_sweep_times[column_index] = 1.15
	await _play_reload_animation(column_index)
	_set_dispensing(false)
	_show_stock(column_index)
	_set_stack_ratio(column_index, _magazine_ratio(column_index, _pools[column_index].get_remaining_count()), false)
	EventBus.deal_updated.emit(
		column_index,
		_pools[column_index].get_remaining_count(),
		_pools[column_index].get_remaining_jackpot_count()
	)
	_refresh_affordable()


func _in_current_magazine(index: int, pool_remaining: int) -> int:
	if pool_remaining <= 0:
		return 0
	var cap: int = _mag_capacities[index]
	if cap <= 0:
		return 0
	if _themes[index].total_tickets <= cap:
		return mini(pool_remaining, cap)
	var mod: int = pool_remaining % cap
	return cap if mod == 0 else mod


func _magazine_ratio(index: int, remaining: int) -> float:
	if remaining <= 0:
		return 0.0
	var cap: int = _mag_capacities[index]
	if cap <= 0:
		return 0.0
	var in_mag: int = remaining if remaining <= cap else _in_current_magazine(index, remaining)
	return clampf(float(in_mag) / float(cap), 0.0, 1.0)


func _play_reload_animation(index: int, skippable: bool = false) -> void:
	var prev: Tween = _stack_tweens[index]
	if prev != null and prev.is_valid():
		prev.kill()
	_status.text = "装填新盒中..."
	_show_stock(index, 0)
	_apply_stack_ratio(index, 0.0)

	var stack_mesh: MeshInstance3D = _stack_meshes[index]
	var cap: Node3D = _stack_caps[index]
	var rest_center_y: float = CHUTE_STACK_BOTTOM_Y + CHUTE_STACK_MAX_H * 0.5
	var start_center_y: float = CHUTE_STACK_BOTTOM_Y + CHUTE_STACK_MAX_H * 1.56

	# 新一整盒彩票从上方卡槽后方滑入料仓底部，落底时带轻微机械回弹与上膛音效。
	stack_mesh.visible = true
	cap.visible = true
	stack_mesh.scale.y = 1.0
	_stack_mats[index].uv1_scale = Vector3.ONE
	stack_mesh.position.y = start_center_y
	cap.position.y = start_center_y + CHUTE_STACK_MAX_H * 0.5
	EventBus.sfx_requested.emit("magazine_reload", randf_range(0.96, 1.04))

	var tw: Tween = create_tween()
	_stack_tweens[index] = tw
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(stack_mesh, "position:y", rest_center_y, RELOAD_SLIDE_TIME)
	tw.parallel().tween_property(_followers[index], "position:y", CHUTE_STACK_BOTTOM_Y + CHUTE_STACK_MAX_H, RELOAD_SLIDE_TIME).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_drives[index], "rotation:z", -PI, RELOAD_SLIDE_TIME).as_relative()
	tw.parallel().tween_property(_idlers[index], "rotation:z", PI, RELOAD_SLIDE_TIME).as_relative()
	tw.parallel().tween_property(cap, "position:y", CHUTE_STACK_BOTTOM_Y + CHUTE_STACK_MAX_H, RELOAD_SLIDE_TIME)
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(stack_mesh, "position:y", rest_center_y + 0.008, 0.055)
	tw.parallel().tween_property(cap, "position:y", CHUTE_STACK_BOTTOM_Y + CHUTE_STACK_MAX_H + 0.008, 0.055)
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(stack_mesh, "position:y", rest_center_y, 0.065)
	tw.parallel().tween_property(cap, "position:y", CHUTE_STACK_BOTTOM_Y + CHUTE_STACK_MAX_H, 0.065)
	if skippable:
		await _wait_dispense_seconds(RELOAD_SLIDE_TIME + 0.12)
		if tw != null and tw.is_valid():
			tw.kill()
		stack_mesh.position.y = rest_center_y
		cap.position.y = CHUTE_STACK_BOTTOM_Y + CHUTE_STACK_MAX_H
	else:
		await tw.finished

	_stack_ratios[index] = 1.0
	_followers[index].position.y = CHUTE_STACK_BOTTOM_Y + CHUTE_STACK_MAX_H
	_show_stock(index, _mag_capacities[index])
	_status.text = "已装填第 %d 盒" % _box_numbers[index]
	EventBus.toast_requested.emit("%s 已自动装填第 %d 盒" % [_themes[index].display_name, _box_numbers[index]], "normal")


func _apply_stack_ratio(index: int, ratio: float) -> void:
	var clamped: float = clampf(ratio, 0.0, 1.0)
	_stack_ratios[index] = clamped
	_followers[index].position.y = CHUTE_STACK_BOTTOM_Y + CHUTE_STACK_MAX_H * clamped
	var stack_mesh: MeshInstance3D = _stack_meshes[index]
	var cap: Node3D = _stack_caps[index]
	var visible_stack: bool = clamped > 0.002
	stack_mesh.visible = visible_stack
	cap.visible = visible_stack
	if not visible_stack:
		return
	var h: float = CHUTE_STACK_MAX_H * clamped
	stack_mesh.scale.y = clamped
	stack_mesh.position.y = CHUTE_STACK_BOTTOM_Y + h * 0.5
	cap.position.y = CHUTE_STACK_BOTTOM_Y + h
	_stack_mats[index].uv1_scale = Vector3(1.0, maxf(clamped, 0.01), 1.0)


func _set_stack_ratio(index: int, target_ratio: float, animate: bool) -> void:
	var prev: Tween = _stack_tweens[index]
	if prev != null and prev.is_valid():
		prev.kill()
	if not animate:
		_apply_stack_ratio(index, target_ratio)
		return
	var start_ratio: float = _stack_ratios[index]
	# 换装新的一整摞料仓时直接平滑补满，否则做干脆的向下沉降回弹。
	var tw: Tween = create_tween()
	_stack_tweens[index] = tw
	var apply_ratio: Callable = func(r: float) -> void:
		_apply_stack_ratio(index, r)
	if target_ratio > start_ratio + 0.25:
		tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_method(apply_ratio, start_ratio, target_ratio, 0.16)
	else:
		var dip: float = maxf(0.0, target_ratio - 0.008)
		tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_method(apply_ratio, start_ratio, dip, 0.032)
		tw.tween_method(apply_ratio, dip, target_ratio, 0.028)


func _update_cash(cash: int, _delta: int) -> void:
	_wallet.text = "现金 $%d" % cash


func _update_credit(credit: int) -> void:
	# 七段数码管，按个位、十位……动态拓宽，至少保留两位。
	const SEGMENTS: Array[int] = [0x3f, 0x06, 0x5b, 0x4f, 0x66, 0x6d, 0x7d, 0x07, 0x7f, 0x6f]
	const BARS: Array[Rect2i] = [
		Rect2i(2, 0, 7, 2), Rect2i(9, 2, 2, 7), Rect2i(9, 11, 2, 7),
		Rect2i(2, 18, 7, 2), Rect2i(0, 11, 2, 7), Rect2i(0, 2, 2, 7), Rect2i(2, 9, 7, 2)
	]
	var digits: String = "%02d" % credit
	var panel: Image = Image.create(14 * digits.length(), 20, false, Image.FORMAT_RGB8)
	panel.fill(Color("05140b"))
	for i: int in range(digits.length()):
		var mask: int = SEGMENTS[int(digits[i])]
		for j: int in range(BARS.size()):
			var bar: Rect2i = BARS[j]
			bar.position.x += i * 14 + 1
			panel.fill_rect(bar, CRT_BRIGHT if (mask & (1 << j)) != 0 else Color("0f2b17"))
	var mat: StandardMaterial3D = _digits.material_override as StandardMaterial3D
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = ImageTexture.create_from_image(panel)
	_digits.scale = Vector3(minf(0.148, 0.045 * digits.length()), 0.054, 1)
	_refresh_affordable()


func _refresh_affordable() -> void:
	if _dispensing:
		return
	var count: int = _affordable_count()
	if count > 0:
		_status.text = "可购 %d 张" % count
	elif _chute_count > 0:
		_status.text = "点击取票"
	else:
		_status.text = "请投钞"


func _affordable_count() -> int:
	return floori(float(GameState.machine_credit) / _themes[_selected].price)


func _process(delta: float) -> void:
	if not _module_active:
		return
	_fx_time += delta
	var t: float = _fx_time
	if _intake_time > 0.0:
		var intake_step: float = minf(delta, _intake_time)
		_intake_time -= intake_step
		_intake_roller.rotation.x -= intake_step * 26.0
	if _feed_time > 0.0:
		var step: float = minf(delta, _feed_time)
		_feed_time -= step
		_drives[_feed_lane].rotation.z -= step * 8.0
		_idlers[_feed_lane].rotation.z += step * 8.0
		var feed_angle: float = step * 16.0
		_delivery_roller.rotation.x += feed_angle
		_retrofit.advance_drive(feed_angle)
		_flap.rotation.x = -0.22 - 0.65 * sin(PI * _feed_time / 0.24)

	if GameState.has_upgrade(Catalog.ID_HIGH_BILL_MODULE):
		_high_bill_bonus_fx_time = maxf(0, _high_bill_bonus_fx_time - delta)
		_update_bill_fx(Props.live_phase(_high_bill_bonus_fx_time, 0.70))

	# 2) 票仓扫描仪：常态读头平稳巡航 + 迷你 3D 频谱跳动 + 大奖抽空红警急闪 + 购票/换盒高速激光扫幕
	for ci: int in range(_scanner_roots.size()):
		var sroot: Node3D = _scanner_roots[ci]
		if not sroot.visible:
			continue
		if _scanner_sweep_times[ci] > 0.0:
			_scanner_sweep_times[ci] = maxf(0.0, _scanner_sweep_times[ci] - delta)
		var sw_f: float = clampf(_scanner_sweep_times[ci] / 0.65, 0.0, 1.0)
		var depleted: bool = ci < _pools.size() and _pools[ci].get_remaining_jackpot_count() <= 0
		var head: Node3D = _scanner_heads[ci]
		var cmat: StandardMaterial3D = _scanner_curtain_mats[ci]
		var lmat: StandardMaterial3D = _scanner_led_mats[ci]
		if head != null:
			var speed_h: float = 11.0 if sw_f > 0.01 else (3.6 if depleted else 1.55)
			head.position.x = sin(t * speed_h + float(ci) * 1.6) * SCANNER_TRAVEL
		var alert_blink: float = 0.5 + 0.5 * sin(t * (14.0 if sw_f > 0.01 else (10.5 if depleted else 3.2)) + float(ci))
		if lmat != null:
			var base_e: float = 1.65 if depleted else 1.15
			lmat.emission_energy_multiplier = base_e + alert_blink * (1.65 if depleted else 0.65) + sw_f * 2.1
		if cmat != null:
			var beam_col: Color = Color(1.0, 0.22, 0.36) if depleted else Color(0.28, 1.0, 0.78)
			var beam_a: float = clampf((0.18 if depleted else 0.13) + sw_f * 0.68, 0.0, 0.85)
			cmat.albedo_color = Color(beam_col.r, beam_col.g, beam_col.b, beam_a)
		var mbars: Array = _scanner_mini_bars[ci]
		for bi: int in range(mbars.size()):
			var bmesh: MeshInstance3D = mbars[bi] as MeshInstance3D
			if bmesh == null:
				continue
			var bw: float = 0.5 + 0.5 * sin(t * (5.4 + float(bi) * 0.8 + sw_f * 10.0) + float(ci) * 1.3 + float(bi) * 0.9)
			var sy: float = clampf(0.35 + bw * (1.15 + sw_f * 0.75), 0.25, 1.95)
			bmesh.scale.y = sy
			bmesh.position.y = -0.012 + sy * 0.008
			var bmat: StandardMaterial3D = bmesh.material_override as StandardMaterial3D
			if bmat != null:
				var bcol: Color = Color("#ff3355") if depleted else (MINT.lerp(WARM, clampf(bw * 0.6 + sw_f * 0.6, 0.0, 1.0)))
				bmat.albedo_color = bcol.darkened(0.36)
				bmat.emission = bcol
				bmat.emission_energy_multiplier = (0.50 if depleted else 0.32) + bw * 0.21 + sw_f * 0.36

	if _magnet_root.visible:
		var previous: float = _magnet_fx_time
		_magnet_fx_time = maxf(0, _magnet_fx_time - delta)
		var magnet: Node3D = _magnet_prop_lv2 if _magnet_lv2.visible else _magnet_prop_lv1
		var phase: float = 1.0 - _magnet_fx_time / MAGNET_DURATION if _magnet_fx_time > 0 else 0.0
		Props.sample_motion(magnet, phase, t)
		if previous > 0:
			if previous > MAGNET_DURATION * (1 - Props.MAGNET_CONTACT) and phase >= Props.MAGNET_CONTACT:
				EventBus.sfx_requested.emit("dispense_clack", 1.24)
			_sample_magnet_waves(phase)
			if _magnet_fx_time == 0:
				_magnet_target_x = 0


func _update_bill_fx(phase: float) -> void:
	var scan: float = smoothstep(0.22, 0.53, phase)
	var flash: float = smoothstep(0.48, 0.54, phase) - smoothstep(0.68, 0.94, phase)
	var tint: Color = Color("ffbc32").lerp(Color("29ff91"), flash).lerp(Color("ffda49"), smoothstep(0.62, 0.74, phase))
	var power: float = 0.74 + 0.21 * sin(_fx_time * 2.2) + 3 * flash
	_high_bill_led_mat.albedo_color = tint
	_high_bill_led_mat.emission = tint
	_high_bill_led_mat.emission_energy_multiplier = power
	_high_bill_led_b_mat.albedo_color = tint
	_high_bill_led_b_mat.emission = tint
	_high_bill_led_b_mat.emission_energy_multiplier = power
	_high_bill_led_halo.scale = Vector3.ONE * (1 + 0.5 * flash)
	_high_bill_uv_bar_mat.emission_enabled = true
	_high_bill_uv_bar_mat.emission = Color("56d7fa").lerp(Color("b4ff48"), flash)
	_high_bill_uv_bar_mat.emission_energy_multiplier = 0.65 + flash * 2.4
	_high_bill_uv_sweep.visible = scan > 0 and scan < 1
	_high_bill_uv_sweep.position.x = 0.404 - cos(TAU * scan) * 0.125
	_high_bill_uv_sweep_mat.albedo_color = Color(0.5, 0.65, 1, sin(PI * scan))
	Props.bill_reward(_high_bill_reward, phase)


func _pulse_high_bill_gold_led() -> void:
	_high_bill_bonus_fx_time = 0.70


func _clear_feeding_bill() -> void:
	if _bill_slide != null and _bill_slide.is_valid():
		_bill_slide.kill()
	if is_instance_valid(_feeding_bill):
		_feeding_bill.hide()
		_feeding_bill.queue_free()
	_feeding_bill = null


func _insert(amount: int) -> void:
	if _dispensing:
		return
	if not GameState.insert_bill(amount):
		EventBus.sfx_requested.emit("insufficient_funds", 1.0)
		_status.text = "现金不足"
		EventBus.toast_requested.emit("现金不足，无法投入 $%d" % amount, "normal")
		return
	if GameState.last_bill_bonus_credit > 0:
		_pulse_high_bill_gold_led()
	EventBus.sfx_requested.emit("bill_insert", 1.0)
	if DisplayServer.get_name() == "headless":
		return
	_clear_feeding_bill()
	var slot_world: Vector3 = to_global(NOTE_SLOT + Vector3(0.0, 0.0, 0.004))
	_intake_time = 0.39
	var inward_world: Vector3 = (-global_transform.basis.z).normalized()
	var clip_offset: float = inward_world.dot(slot_world)
	for bmat: ShaderMaterial in [_bill_paper_mat, _bill_ink_mat]:
		bmat.set_shader_parameter(&"clip_enabled", true)
		bmat.set_shader_parameter(&"clip_world_space", true)
		bmat.set_shader_parameter(&"clip_normal", inward_world)
		bmat.set_shader_parameter(&"clip_offset", clip_offset)
	var bill: MeshInstance3D = _box(self, NOTE_SLOT + Vector3(0, -0.046, 0.27),
			Vector3(0.312, 0.002, 0.155), _bill_paper_mat, 0)
	_feeding_bill = bill
	bill.rotation.x = 0.32
	_box(bill, Vector3(0, 0.002, 0), Vector3(0.303, 0.001, 0.124), _bill_ink_mat, 0)
	_box(bill, Vector3(0, 0.003, 0), Vector3(0.293, 0.001, 0.113), _bill_paper_mat, 0)
	var bill_text: String = "$%d" % amount
	var letter_size: float = 0.09 if bill_text.length() <= 3 else (0.068 if bill_text.length() == 4 else 0.052)
	_mesh(bill, Vector3(0, 0.006, 0), _geo.lettering(bill_text, letter_size), _bill_ink_mat).rotation.x = -PI / 2
	_bill_slide = bill.create_tween()
	_bill_slide.tween_property(bill, "position", NOTE_SLOT + Vector3.BACK * 0.084, 0.19)
	_bill_slide.parallel().tween_property(bill, "rotation:x", 0.0, 0.19)
	_bill_slide.tween_property(bill, "position:z", NOTE_SLOT.z - 0.082, 0.20)
	_bill_slide.tween_callback(bill.queue_free)


func _on_game_reset() -> void:
	_show_feed_count(0)
	_feed_time = 0.0
	_flap.rotation.x = -0.22
	_intake_time = 0.0
	_reset_readers()
	_leave(_hovered)
	_leave_chute()
	_clear_stack_immediately()
	_chute_count = 0
	_set_chute_pickable(false)
	_chute_prompt.visible = false
	_skip_dispense_requested = true
	_set_dispensing(false)
	_skip_dispense_requested = false
	for i: int in range(_pools.size()):
		var prev_tw: Tween = _stack_tweens[i]
		if prev_tw != null and prev_tw.is_valid():
			prev_tw.kill()
		_pools[i].reset_box()
		_box_numbers[i] = 1
		_show_stock(i)
		_set_stack_ratio(i, _magazine_ratio(i, _pools[i].get_remaining_count()), false)
		EventBus.deal_updated.emit(i, _pools[i].get_remaining_count(), _pools[i].get_remaining_jackpot_count())
	_select(DEFAULT_SELECTED_COLUMN, false)
	_update_cash(GameState.cash, 0)
	_update_credit(GameState.machine_credit)
	_sync_machine_upgrades()
	_refresh_affordable()


func _request_skip_dispense() -> void:
	if not _dispensing or _skip_dispense_requested:
		return
	_skip_dispense_requested = true


func _wait_dispense_seconds(seconds: float) -> void:
	if seconds <= 0.0 or _skip_dispense_requested or DisplayServer.get_name() == "headless":
		return
	var remaining: float = seconds
	while remaining > 0.0 and not _skip_dispense_requested and is_inside_tree():
		await get_tree().process_frame
		if not is_instance_valid(self) or not _dispensing:
			return
		remaining -= get_process_delta_time()


func _enable_chute_skip_prompt() -> void:
	_chute_pickup.position = Vector3(0.0, 0.275, 0.19)
	(_chute_pickup_shape.shape as BoxShape3D).size = Vector3(1.12, 0.18, 0.34)
	_chute_prompt.text = "点击出票槽或按 [Space] 快进"
	_chute_prompt.modulate = MINT if _chute_hovered else WARM
	_chute_prompt.visible = true
	_set_chute_pickable(true)


func _snap_dispense_stack_to_chute(col_index: int, total_drawn: int) -> void:
	var prev_stack_tw: Tween = _stack_tweens[col_index]
	if prev_stack_tw != null and prev_stack_tw.is_valid():
		prev_stack_tw.kill()
	var target_visual_count: int = mini(_chute_count + total_drawn, STACK_LIMIT)
	while _stack.size() < target_visual_count:
		var ticket: Node3D = _make_ejected_ticket(col_index)
		var landing: Vector2 = Vector2(randf_range(-0.174, 0.174), randf_range(0.184, 0.214))
		var yaw: float = randf_range(-0.24, 0.24)
		ticket.set_meta("landing", landing)
		ticket.set_meta("yaw", yaw)
		_stack.append(ticket)
	for i: int in range(_stack.size()):
		var sheet: Node3D = _stack[i]
		if not is_instance_valid(sheet):
			continue
		# 快进时直接补到托盘的票没有飞行动画。
		if sheet.has_meta("flight_tween"):
			var flight_tw: Tween = sheet.get_meta("flight_tween") as Tween
			if flight_tw != null and flight_tw.is_valid():
				flight_tw.kill()
		var landing: Vector2 = sheet.get_meta("landing", Vector2(randf_range(-0.174, 0.174), randf_range(0.184, 0.214))) as Vector2
		var yaw: float = float(sheet.get_meta("yaw", 0.0))
		sheet.position = Vector3(landing.x, 0.217 + float(i) * 0.0035, landing.y)
		sheet.rotation = Vector3(0.0, yaw, 0.0)


func _buy(all_credit: bool) -> void:
	_buy_batch(0 if all_credit else 1)


func _buy_batch(batch_count: int) -> void:
	if not _module_active or not _at_machine or _dispensing:
		return
	EventBus.sfx_requested.emit("buy_click", randf_range(0.97, 1.03))
	var affordable: int = _affordable_count()
	if affordable == 0:
		EventBus.sfx_requested.emit("insufficient_funds", 1.05)
		_status.text = "余额不足"
		EventBus.toast_requested.emit("请先投钞或选择较低单价的票", "normal")
		return
	var desired: int = affordable if batch_count <= 0 else mini(batch_count, affordable)
	if desired <= 0:
		return

	_skip_dispense_requested = false
	_show_feed_count(0)
	_set_dispensing(true)
	_leave(_hovered)
	_leave_chute()
	if desired > 1:
		_enable_chute_skip_prompt()
	else:
		_set_chute_pickable(false)
		_chute_prompt.visible = false

	var col_index: int = _selected
	var pool: DealPool = _pools[col_index]
	var cap: int = _mag_capacities[col_index]
	if pool.get_remaining_count() <= 0:
		pool.reset_box()
		_box_numbers[col_index] += 1
		await _play_reload_animation(col_index, true)
		if not is_instance_valid(self) or not _dispensing:
			return

	var before_remaining: int = pool.get_remaining_count()
	var remaining_in_mag: int = _in_current_magazine(col_index, before_remaining)
	var advantage_chance: float = GameState.get_lucky_magnet_advantage_chance()
	var drawn: Array[TicketData] = pool.draw_tickets(desired, advantage_chance)

	var total_reloads_needed: int = 0
	if cap > 0 and drawn.size() >= remaining_in_mag and remaining_in_mag > 0:
		var excess: int = drawn.size() - remaining_in_mag
		total_reloads_needed = 1 + (excess / cap)
	var reloads_played: int = 0

	# 出票视觉步数与总时长双封顶：无论买 20 张还是 500 张，喂票阶段封顶 <= MAX_DISPENSE_FEED_DURATION，
	# 期间点击出票槽或按 [Space] 可立刻快进完成出票。
	var visual_steps: int = mini(drawn.size(), MAX_VISUAL_EJECT_COUNT)
	var step_interval: float = 0.0
	if visual_steps > 1:
		step_interval = clampf(
			MAX_DISPENSE_FEED_DURATION / float(visual_steps - 1),
			MIN_FEED_INTERVAL,
			FEED_INTERVAL
		)

	var prev_end_i: int = 0
	for step_idx: int in range(visual_steps):
		if _skip_dispense_requested:
			break
		var end_i: int = drawn.size() if step_idx == visual_steps - 1 else maxi(
			prev_end_i + 1,
			roundi(float(step_idx + 1) * float(drawn.size()) / float(visual_steps))
		)
		end_i = mini(end_i, drawn.size())
		var slice_count: int = end_i - prev_end_i
		var any_compared: bool = false
		for ti: int in range(prev_end_i, end_i):
			if drawn[ti].magnet_compared:
				any_compared = true
				break

		if remaining_in_mag <= 0 and cap > 0:
			reloads_played += 1
			_box_numbers[col_index] += 1
			if reloads_played <= 1 and not _skip_dispense_requested:
				await _wait_dispense_seconds(0.12)
				if not is_instance_valid(self) or not _dispensing:
					return
				if not _skip_dispense_requested:
					await _play_reload_animation(col_index, true)
					if not is_instance_valid(self) or not _dispensing:
						return
			remaining_in_mag = cap

		remaining_in_mag -= slice_count
		while remaining_in_mag < 0 and cap > 0:
			reloads_played += 1
			_box_numbers[col_index] += 1
			remaining_in_mag += cap

		if _skip_dispense_requested:
			break
		_eject(end_i - 1, drawn.size(), col_index, remaining_in_mag, any_compared)
		prev_end_i = end_i
		if step_idx < visual_steps - 1 and not _skip_dispense_requested:
			await _wait_dispense_seconds(step_interval)
			if not is_instance_valid(self) or not _dispensing:
				return

	if _skip_dispense_requested:
		if reloads_played < total_reloads_needed:
			_box_numbers[col_index] += (total_reloads_needed - reloads_played)
		if pool.get_remaining_count() == 0:
			pool.reset_box()
		_snap_dispense_stack_to_chute(col_index, drawn.size())
		EventBus.sfx_requested.emit("dispense_clack", 1.06)
	else:
		if reloads_played < total_reloads_needed:
			await _wait_dispense_seconds(0.14)
			if not is_instance_valid(self) or not _dispensing:
				return
			if pool.get_remaining_count() == 0:
				pool.reset_box()
			_box_numbers[col_index] += (total_reloads_needed - reloads_played)
			if not _skip_dispense_requested:
				await _play_reload_animation(col_index, true)
				if not is_instance_valid(self) or not _dispensing:
					return
		await _wait_dispense_seconds(FLIGHT_TIME + 0.08)
		if not is_instance_valid(self) or not _dispensing:
			return
		if _skip_dispense_requested:
			_snap_dispense_stack_to_chute(col_index, drawn.size())

	_skip_dispense_requested = false
	var added: bool = GameState.add_dispensed_tickets(drawn)
	_set_dispensing(false)
	if added:
		_show_feed_count(drawn.size())
		_chute_count += drawn.size()
		_show_stock(col_index)
		_set_stack_ratio(col_index, _magazine_ratio(col_index, pool.get_remaining_count()), false)
		EventBus.deal_updated.emit(col_index, pool.get_remaining_count(), pool.get_remaining_jackpot_count())
		_sync_chute_pickup()
		_refresh_affordable()
	else:
		_status.text = "出票失败"
		_show_stock(col_index)
		_set_stack_ratio(col_index, _magazine_ratio(col_index, pool.get_remaining_count()), false)
		if _chute_count == 0:
			_clear_stack_immediately()
		_sync_chute_pickup()


func _set_chute_pickable(enabled: bool) -> void:
	_chute_pickup.input_ray_pickable = enabled
	_chute_pickup_shape.disabled = not enabled


func _sync_chute_pickup() -> void:
	if _dispensing or _stack.is_empty():
		_set_chute_pickable(false)
		_chute_prompt.visible = false
		return
	var min_x: float = INF
	var max_x: float = -INF
	var min_y: float = INF
	var max_y: float = -INF
	var min_z: float = INF
	var max_z: float = -INF
	const HALF_EXTENTS: Vector3 = Vector3(0.145, 0.005, 0.114)
	for ticket: Node3D in _stack:
		var p: Vector3 = ticket.position
		min_x = minf(min_x, p.x - HALF_EXTENTS.x)
		max_x = maxf(max_x, p.x + HALF_EXTENTS.x)
		min_y = minf(min_y, p.y - HALF_EXTENTS.y)
		max_y = maxf(max_y, p.y + HALF_EXTENTS.y)
		min_z = minf(min_z, p.z - HALF_EXTENTS.z)
		max_z = maxf(max_z, p.z + HALF_EXTENTS.z)
	_chute_pickup.position = Vector3((min_x + max_x) * 0.5, (min_y + max_y) * 0.5 + 0.02, (min_z + max_z) * 0.5)
	(_chute_pickup_shape.shape as BoxShape3D).size = Vector3((max_x - min_x) + 0.04, maxf(0.07, (max_y - min_y) + 0.05), (max_z - min_z) + 0.04)
	_chute_prompt.text = "点击取票 (%d张)" % _chute_count
	_chute_prompt.modulate = MINT if _chute_hovered else WARM
	_chute_prompt.visible = true
	_set_chute_pickable(true)


func _clear_stack_immediately() -> void:
	for ticket: Node3D in _stack:
		ticket.queue_free()
	_stack.clear()


func _collect_chute_tickets() -> void:
	if not _at_machine or _dispensing or _stack.is_empty():
		return
	_leave_chute()
	_set_chute_pickable(false)
	_chute_prompt.visible = false
	var collected: Array[Node3D] = _stack.duplicate()
	_stack.clear()
	_chute_count = 0
	EventBus.sfx_requested.emit("ticket_pickup", 1.0)
	for ticket: Node3D in collected:
		var lift: Tween = ticket.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		lift.tween_property(ticket, "position", ticket.position + Vector3(0.0, 0.14, 0.12), 0.22)
		lift.parallel().tween_property(ticket, "rotation:x", -0.35, 0.22)
		lift.tween_callback(ticket.queue_free)
	_refresh_affordable()
	EventBus.station_changed.emit("table")


func _reset_readers() -> void:
	if _scan_motion != null and _scan_motion.is_valid():
		_scan_motion.kill()
	_clear_feeding_bill()
	_high_bill_bonus_fx_time = 0.0
	_stop_magnet()
	for i: int in range(_scanner_sweep_times.size()):
		_scanner_sweep_times[i] = 0.0
	for scanner: Node3D in _scanner_roots:
		var head: Node3D = scanner.get_node_or_null("ReadHead") as Node3D
		if head != null:
			head.position.x = -0.14
	if GameState.has_upgrade(Catalog.ID_HIGH_BILL_MODULE):
		_update_bill_fx(0)
	else:
		_high_bill_uv_sweep.hide()
		Props.bill_reward(_high_bill_reward, 0)


func _show_draw(index: int, compared: bool) -> void:
	if not _module_active:
		return
	var scanner: Node3D = _scanner_roots[index]
	if scanner.visible:
		if index < _scanner_sweep_times.size():
			_scanner_sweep_times[index] = 0.68
	if compared and _magnet_root.visible:
		_stop_magnet()
		_magnet_target_x = (scanner.get_parent() as Node3D).position.x
		_magnet_fx_time = MAGNET_DURATION


func _eject(index: int, count: int, col_index: int, visual_remaining: int, compared: bool = false) -> void:
	_feed_lane = col_index
	_feed_time = 0.24
	_show_feed_count(index + 1)
	_show_draw(col_index, compared)
	_status.text = "出票 %d/%d" % [index + 1, count]
	_show_stock(col_index, visual_remaining)
	_set_stack_ratio(col_index, _magazine_ratio(col_index, visual_remaining), true)
	EventBus.sfx_requested.emit("dispense_clack", randf_range(0.95, 1.05))
	# 只保留可见的上层纸片，超限时淘汰最底层已遮挡的票以保持对应票种的正确卡面与比例。
	if _stack.size() >= STACK_LIMIT:
		var oldest: Node3D = _stack.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()
		for old: Node3D in _stack:
			old.position.y -= 0.0035
	var ticket: Node3D = _make_ejected_ticket(col_index)
	var landing: Vector2 = Vector2(randf_range(-0.174, 0.174), randf_range(0.184, 0.214))
	var yaw: float = randf_range(-0.24, 0.24)
	ticket.position = Vector3(0, 0.340, -0.02)
	ticket.rotation = Vector3.ZERO
	ticket.set_meta("landing", landing)
	ticket.set_meta("yaw", yaw)
	# 用当前纸堆中的次序决定落点，连发超过堆高时，空中的几张也能逐层叠放。
	_stack.append(ticket)
	var flight_tw: Tween = ticket.create_tween()
	flight_tw.tween_method(_flight.bind(ticket, landing, yaw), 0.0, 1.0, FLIGHT_TIME)
	ticket.set_meta("flight_tween", flight_tw)


func _make_ejected_ticket(col_index: int) -> Node3D:
	var theme_id: String = _themes[col_index].theme_id
	if _chute_print_mats.has(theme_id):
		var is_slim: bool = _is_slim_theme(theme_id)
		var card_w: float = 0.112 if is_slim else 0.132
		var card_h: float = 0.224 if is_slim else 0.214
		var ticket: MeshInstance3D = _box(self, Vector3.ZERO, Vector3(card_w, 0.003, card_h), _paper, 0)
		var cover_face: MeshInstance3D = _mesh(ticket, Vector3(0.0, 0.0018, 0.0),
				_geo.plane(Vector2(card_w - 0.002, card_h - 0.002)), _chute_print_mats[theme_id] as StandardMaterial3D)
		cover_face.name = "Artwork"
		return ticket
	var generic: MeshInstance3D = _box(self, Vector3.ZERO, Vector3(0.256, 0.003, 0.171), _paper, 0)
	var print_face: MeshInstance3D = _mesh(generic, Vector3(-0.037, 0.002, 0),
			_geo.plane(Vector2(0.156, 0.147)), _prints[col_index])
	print_face.name = "Artwork"
	for j: int in range(4):
		_box(generic, Vector3(0.078, 0.002, (j - 1.5) * 0.029), Vector3(0.048, 0.001, 0.012), _ink, 0)
	return generic


func _flight(t: float, sheet: Node3D, landing: Vector2, yaw: float) -> void:
	var progress: float = 1.0 - (1.0 - t) * (1.0 - t)
	var height: float = 0.217 + _stack.find(sheet) * 0.0035
	sheet.position = Vector3(landing.x * progress, lerpf(0.340, height, t * t), lerpf(-0.02, landing.y, progress))
	sheet.rotation = Vector3(0.74 * sin(PI * t), yaw * progress, yaw * sin(TAU * t))
