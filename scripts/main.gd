extends Node3D

const Wear = preload("res://scripts/scene/workshop_wear.gd")
const RoomNeon = preload("res://scripts/scene/room_neon.gd")
const Aged = preload("res://scripts/slot/slot_aged_surfaces.gd")
const Detail = preload("res://scripts/scene/machined_detail.gd")

@onready var _room: Node3D = $Room
@onready var _machine: Node3D = $VendingMachineRoot
@onready var _table: Node3D = $TearTableRoot
@onready var _tray: Node3D = $CashoutTrayRoot

const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")
const PityBowlScript = preload("res://scripts/table/pity_bowl.gd")
const ColdStreakPolicyPropScript = preload("res://scripts/table/cold_streak_policy_prop.gd")
const VaultShopScript = preload("res://scripts/table/vault_shop.gd")
const LicenseRackScript = preload("res://scripts/table/license_rack.gd")
const PullTabMachineModuleScript = preload("res://scripts/modules/pull_tab_machine_module.gd")
const PullTabTableModuleScript = preload("res://scripts/modules/pull_tab_table_module.gd")
const PlaceholderMachineModuleScript = preload("res://scripts/modules/placeholder_machine_module.gd")
const PlaceholderTableModuleScript = preload("res://scripts/modules/placeholder_table_module.gd")
const BrewPubJoePrintScript = preload("res://scripts/ticket/brew_pub_joe_print.gd")
const OneNationPrintScript = preload("res://scripts/ticket/one_nation_print.gd")
const BlackjackCardPrintScript = preload("res://scripts/blackjack/card_print.gd")

const MODE_SWITCH_DURATION: float = 0.45
const NEON_LEFT_BASE_ENERGY: float = 1.30
const NEON_RIGHT_BASE_ENERGY: float = 1.22
const NEON_LIGHT_BASE_ENERGY: float = 2.00
const OMNI_LIGHT_BUDGET: int = 7
const NAV_PICK_COLLISION_LAYER: int = 1 << 15
const NAV_PICK_RAY_LENGTH: float = 12.0

enum _PrewarmStage {
	IDLE,
	WAIT_BACKGROUND,
	UPLOAD_TEXTURES,
	INSTANTIATE_MACHINE,
	BUILD_MACHINE,
	BUILD_TABLE,
	PREWARM_VAULT,
	DONE,
	CANCELLED,
}

const SLOT_ICON_PATHS: Array[String] = [
	"res://assets/textures/slot_machine/cherry.png",
	"res://assets/textures/slot_machine/lemon.png",
	"res://assets/textures/slot_machine/bar_1.png",
	"res://assets/textures/slot_machine/bell.png",
	"res://assets/textures/slot_machine/bar_3.png",
	"res://assets/textures/slot_machine/seven.png",
	"res://assets/textures/slot_machine/wild_2x.png",
	"res://assets/textures/slot_machine/diamond.png",
]

const TICKET_ART_PATHS_BY_THEME: Dictionary = {
	"karrots": [
		"res://assets/textures/karrots/header.png",
		"res://assets/textures/karrots/pickle.png",
		"res://assets/textures/karrots/onion.png",
		"res://assets/textures/karrots/tomato.png",
		"res://assets/textures/karrots/garlic.png",
	],
	"brew_pub_joe": [
		"res://assets/textures/brew_pub_joe/header.png",
		"res://assets/textures/brew_pub_joe/beer_cup.png",
		"res://assets/textures/brew_pub_joe/beer_cans.png",
		"res://assets/textures/brew_pub_joe/beer_mug.png",
		"res://assets/textures/brew_pub_joe/beer_barrel.png",
		"res://assets/textures/brew_pub_joe/beer_bottle.png",
		"res://assets/textures/brew_pub_joe/bottle_cap.png",
	],
	"one_nation_one_flag": [
		"res://assets/textures/one_nation_one_flag/header.png",
		"res://assets/textures/one_nation_one_flag/flag_crest.png",
		"res://assets/textures/one_nation_one_flag/bald_eagle.png",
		"res://assets/textures/one_nation_one_flag/liberty_bell.png",
		"res://assets/textures/one_nation_one_flag/star_medal.png",
	],
}

var _geo: Geometry = Geometry.new()
var _surfaces: Surfaces = Surfaces.new()
var _ink: StandardMaterial3D = _finish("10101b")
var _steel: StandardMaterial3D = Aged.serviced_metal(&"steel", 2.35, Color("adaeb9"))
var _chrome: StandardMaterial3D = Aged.serviced_metal(&"steel", 2.75)
var _brass: StandardMaterial3D = Aged.serviced_metal(&"brass", 2.65)
var _ivory: StandardMaterial3D = _lit("ffe3ac", 0.86)
var _bulb_warm: StandardMaterial3D = _lit("ffe5ad", 1.38)
var _violet: StandardMaterial3D = _lit("bb5aff", 1.3)
var _blue: StandardMaterial3D = _lit("589cff", 1.22)
var _mint: StandardMaterial3D = _lit("55ffda", 0.95)
var _glass: StandardMaterial3D = _finish("a6d5ee", 0.12)
var _marquee_lens: StandardMaterial3D
var _amber: StandardMaterial3D = _lit("ffa73c", 0.95)
var _ruby: StandardMaterial3D = _lit("ff2e4c", 1.55)
var _shell: StandardMaterial3D = _finish("2c2948", 0.43, 0.2)
# 上世纪大头电脑（Cassette Futurism）× 黑市改装专用机台材质（不影响房间与桌面公共材质）
var _cf_petrol: StandardMaterial3D = Aged.serviced_metal(&"petrol", 1.78)
var _cf_panel: StandardMaterial3D = Aged.serviced_metal(&"blue", 2.35)
var _cf_sage: StandardMaterial3D = Aged.serviced_metal(&"blue", 1.85, Color("aacbbc"))
var _cf_steel: StandardMaterial3D = Aged.serviced_metal(&"steel", 2.35, Color("adaeb9"))
var _cf_bezel: StandardMaterial3D = Aged.serviced_metal(&"gunmetal", 2.2)
var _cf_chrome: StandardMaterial3D = Aged.serviced_metal(&"steel", 2.75)
var _cf_brass: StandardMaterial3D = Aged.serviced_metal(&"brass", 2.65)
var _cf_well: StandardMaterial3D = _finish("080b0c", 0.94, 0.02)
var _pt_tubes: Dictionary = {
	-1: RoomNeon.pull_tab_rail(-1),
	1: RoomNeon.pull_tab_rail(1),
}
var _pt_ivory_lamp: StandardMaterial3D = _lit("f2e8d0", 0.95)
var _polymer: StandardMaterial3D = _finish("1b1e28", 0.66, 0.05)
var _rubber_mat: StandardMaterial3D = _finish("181c22", 0.88, 0.0)
var _cashout_lens: StandardMaterial3D
var _vfd_glass_sheen: StandardMaterial3D
var _ready_lamp_mat: StandardMaterial3D
var _paying_lamp_mat: StandardMaterial3D
var _paying_halo_mat: StandardMaterial3D
var _cashout_font: SystemFont
var _cashout_pending: bool = false
var _cashout_lamp_time: float = 0.0
var _cashout_flash_time: float = 0.0
var _bake_vps: Array[SubViewport] = []

## 房间左右霓虹与全屋电源灯光引用（随当前博彩项目配色，换执照时执行关灯→开灯过渡）
var _neon_left_mat: StandardMaterial3D
var _neon_right_mat: StandardMaterial3D
var _neon_left_halo_mat: StandardMaterial3D
var _neon_right_halo_mat: StandardMaterial3D
var _neon_left_light: OmniLight3D
var _neon_right_light: OmniLight3D
var _room_fill_light: OmniLight3D
var _desk_spot_light: SpotLight3D
var _desk_fill_light: OmniLight3D
var _desk_bulb_mat: StandardMaterial3D
var _cashout_light: OmniLight3D
var _local_lights: Array[OmniLight3D] = []
var _base_ambient_energy: float = 0.34
var _room_power_level: float = 1.0
var _power_light_baselines: Dictionary = {}
var _neon_left_color: Color = Color("b243ff")
var _neon_right_color: Color = Color("396fff")
var _atmosphere_tween: Tween
var _celebration_tween: Tween

var _nav_hover_target: String = ""
var _last_purchase_target: String = ""
var _last_purchase_msec: int = 0
var _last_hover_pick_msec: int = 0
var _license_rack_ref: Node3D = null
var _synced_plaque_root_id: int = 0

## 三槽模块化容器与缓存（中槽 MachineBay + 左槽 TableBay）
var _machine_static_base: Node3D
var _machine_bay: Node3D
var _active_machine_container: Node3D
var _table_bay: Node3D
var _active_table_container: Node3D
var _machine_modules_by_mode: Dictionary = {}
var _table_modules_by_mode: Dictionary = {}
var _active_machine_module: StationModuleBase = null
var _active_table_module: StationModuleBase = null

var _mode_switch_tween: Tween

## 非阻塞分帧预热状态（零冷启动阻塞，空闲帧与关灯渐暗期渐进完成老虎机与商店展品准备）
var _prewarm_stage: int = _PrewarmStage.IDLE
var _prewarm_frame_delay: int = 2
var _prewarm_tex_task_id: int = -1
var _prewarm_tex_batch: Dictionary = {}
var _prewarm_machine_path: String = ""
var _prewarm_table_path: String = ""
var _prewarm_vault_shop: Node = null

## 首屏非老虎机 PBR 纹理异步并行生成队列（WorkerThreadPool 后台生成 + 主线程分帧上传）
var _startup_tex_task_ids: Array[int] = []
var _startup_tex_batches: Array[Dictionary] = []
var _startup_tex_upload_queue: Array[Dictionary] = []
var _startup_tex_done: bool = false
var _pending_ticket_art_by_theme: Dictionary = {}
var _preloaded_ticket_art: Array[Resource] = []
var _msdf_warmup_jobs: Array[Dictionary] = []
var _msdf_theme_pending_counts: Dictionary = {}


func _enter_tree() -> void:
	if DisplayServer.get_name() != "headless":
		Surfaces.set_deferred_generation(true)
		Surfaces.set_ticket_art_gate_enabled(true)
		Surfaces.delay_bakes_for_frames(2)
		_begin_threaded_ticket_art_preload()


func _ready() -> void:
	_surfaces.apply(_shell, &"powder", 0.11)
	_cf_well.metallic_specular = 0.06
	_surfaces.apply(_polymer, &"polymer", 0.18)
	_surfaces.apply(_rubber_mat, &"rubber_rib", 0.30)
	_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass.albedo_color.a = 0.085
	_marquee_lens = StandardMaterial3D.new()
	_marquee_lens.albedo_texture = Aged.smoked_glass()
	_marquee_lens.albedo_color.a = 0.24
	_marquee_lens.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_marquee_lens.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cashout_lens = StandardMaterial3D.new()
	_cashout_lens.albedo_texture = Aged.smoked_glass()
	_cashout_lens.albedo_color.a = 0.24
	_cashout_lens.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cashout_lens.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cashout_lens.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_vfd_glass_sheen = StandardMaterial3D.new()
	_vfd_glass_sheen.albedo_texture = _surfaces.acrylic_sheen(Vector2i(256, 96), 0.11, 0.04)
	_vfd_glass_sheen.albedo_color = Color(0.62, 0.96, 0.90, 0.45)
	_vfd_glass_sheen.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_vfd_glass_sheen.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_vfd_glass_sheen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_vfd_glass_sheen.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_vfd_glass_sheen.render_priority = 1
	_cashout_font = SystemFont.new()
	_cashout_font.font_names = PackedStringArray(["Segoe UI", "Arial", "DejaVu Sans"])
	_cashout_font.font_weight = 800
	_table.position.x -= 0.20
	$TableMarker.position += Vector3(-0.10, 0.18, 0.11)
	_tray.position.x += 0.22
	$VaultShopMarker.position.x += 0.22
	$CashoutMarker.position += Vector3(0.11, 0.02, 0.24)
	_build_room()
	_build_machine_bay()
	_build_table()
	_build_table_bay()
	_build_cashout()
	for root: Node3D in [_room, _machine_static_base, _table, _tray]:
		if root != null:
			_batch_repeats(root)
	var pull_tab_machine: PullTabMachineModule = _machine_modules_by_mode.get(GameModeRegistry.MODE_PULL_TAB) as PullTabMachineModule
	if pull_tab_machine != null and pull_tab_machine.cabinet_shell != null:
		_batch_repeats(pull_tab_machine.cabinet_shell)
	_build_nav_pick_proxies()
	_track_local_lights(self)

	GameState.set_mode_switch_guard(_can_switch_active_modules)
	var world_env: WorldEnvironment = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env != null and world_env.environment != null:
		_base_ambient_energy = world_env.environment.ambient_light_energy
	EventBus.payout_voucher_added.connect(_on_cashout_voucher_added)
	EventBus.payout_vouchers_cashed.connect(_on_cashout_tickets_cashed)
	EventBus.game_mode_switch_requested.connect(_on_game_mode_switch_requested)
	EventBus.room_celebration_requested.connect(_on_room_celebration_requested)
	EventBus.station_changed.connect(_on_main_station_changed)
	EventBus.blackjack_trauma_requested.connect(($StationCamera as StationCamera).add_trauma)
	EventBus.game_reset.connect(_on_cashout_game_reset)

	var init_cfg: GameModeConfig = GameModeRegistry.get_mode(GameState.active_game_mode)
	if init_cfg != null:
		apply_room_atmosphere(init_cfg.neon_left_color, init_cfg.neon_right_color, 0.0)
	_sync_cashout_lamp_state()
	Surfaces.set_deferred_generation(false)
	_start_startup_texture_prewarm()
	BlackjackCardPrintScript.prewarm()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_stop_startup_texture_prewarm()
		_stop_slot_prewarm()
		Surfaces.set_deferred_generation(false)
		Surfaces.set_ticket_art_gate_enabled(false)
		BlackjackCardPrintScript.clear_cache()
		Geometry.prepare_for_deletion(self)


func _exit_tree() -> void:
	_stop_startup_texture_prewarm()
	_stop_slot_prewarm()
	Surfaces.set_deferred_generation(false)
	Surfaces.set_ticket_art_gate_enabled(false)
	Surfaces.cancel_bakes_for_owner(self)
	_clear_nav_hover()
	GameState.clear_station_buffer()
	_set_power(1.0)
	_power_light_baselines.clear()
	GameState.set_mode_switch_guard(Callable())


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.get_modifiers_mask() != 0:
		return
	if key.keycode == KEY_TAB:
		GameState.request_cycle_game_mode()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not _pending_ticket_art_by_theme.is_empty() or not _msdf_warmup_jobs.is_empty():
		_step_ticket_art_preload()
	if not _startup_tex_done:
		_step_startup_texture_prewarm()
	elif _prewarm_stage == _PrewarmStage.IDLE:
		if Surfaces.is_bake_queue_idle() and _pending_ticket_art_by_theme.is_empty() and _msdf_warmup_jobs.is_empty():
			_start_slot_prewarm()
	elif _prewarm_stage != _PrewarmStage.DONE and _prewarm_stage != _PrewarmStage.CANCELLED:
		var busy_tearing: bool = (
			not GameState.is_mode_switching
			and GameState.current_station == "table"
			and (GameState.has_active_ticket or not GameState.unopened_tickets.is_empty())
		)
		var bake_busy: bool = not GameState.is_mode_switching and not Surfaces.is_bake_queue_idle()
		if not busy_tearing and not bake_busy:
			_step_slot_prewarm()
	if _paying_lamp_mat == null or _ready_lamp_mat == null:
		return
	if _cashout_flash_time > 0.0:
		_cashout_flash_time = maxf(0.0, _cashout_flash_time - delta)
		var burst: float = _cashout_flash_time / 0.55
		_paying_lamp_mat.emission_energy_multiplier = 0.28 + burst * 2.85
		_ready_lamp_mat.emission_energy_multiplier = 1.15 + burst * 0.45
		if _paying_halo_mat != null:
			_paying_halo_mat.albedo_color.a = clampf(0.20 + burst * 0.78, 0.0, 1.0)
		return
	if _cashout_pending:
		_cashout_lamp_time += delta
		var pulse: float = 0.5 + 0.5 * sin(_cashout_lamp_time * 4.4)
		_paying_lamp_mat.emission_energy_multiplier = 1.35 + pulse * 1.15
		_ready_lamp_mat.emission_energy_multiplier = 0.82 + (1.0 - pulse) * 0.28
		if _paying_halo_mat != null:
			_paying_halo_mat.albedo_color.a = 0.52 + pulse * 0.42
	else:
		_paying_lamp_mat.emission_energy_multiplier = 0.22
		_ready_lamp_mat.emission_energy_multiplier = 1.35
		if _paying_halo_mat != null:
			_paying_halo_mat.albedo_color.a = 0.08


func _on_cashout_voucher_added(voucher: PayoutVoucher) -> void:
	if voucher != null and voucher.payout > 0:
		_sync_cashout_lamp_state()


func _on_cashout_tickets_cashed(_total_amount: int, _ticket_count: int) -> void:
	_cashout_flash_time = 0.55
	_sync_cashout_lamp_state()


func _on_cashout_game_reset() -> void:
	_cashout_flash_time = 0.0
	_clear_nav_hover()
	if _mode_switch_tween != null and _mode_switch_tween.is_valid():
		_mode_switch_tween.kill()
	if _celebration_tween != null and _celebration_tween.is_valid():
		_celebration_tween.kill()
	_set_power(1.0)
	_power_light_baselines.clear()
	GameState.is_mode_switching = false
	_mount_mode_modules(GameModeRegistry.MODE_PULL_TAB)
	var default_cfg: GameModeConfig = GameModeRegistry.get_mode(GameModeRegistry.MODE_PULL_TAB)
	if default_cfg != null:
		apply_room_atmosphere(default_cfg.neon_left_color, default_cfg.neon_right_color, 0.0)
	_sync_cashout_lamp_state()


func _on_main_station_changed(_station_name: String) -> void:
	_clear_nav_hover()
	_sync_room_lights()


# 仅在建场和装入玩法时登记。柜门渐暗、道具闪光和父节点显隐都会改变实际占用。
func _track_local_lights(branch: Node) -> void:
	for node: Node in branch.find_children("*", "OmniLight3D", true, false):
		var lamp: OmniLight3D = node as OmniLight3D
		if lamp in [_room_fill_light, _desk_fill_light, _cashout_light, _neon_left_light, _neon_right_light]:
			continue
		if not lamp.visibility_changed.is_connected(_sync_room_lights):
			_local_lights.append(lamp)
			lamp.visibility_changed.connect(_sync_room_lights)
			lamp.tree_exiting.connect(_untrack_local_light.bind(lamp), CONNECT_ONE_SHOT)
	_sync_room_lights()


func _untrack_local_light(lamp: OmniLight3D) -> void:
	_local_lights.erase(lamp)
	lamp.visibility_changed.disconnect(_sync_room_lights)


func _sync_room_lights() -> void:
	if not is_node_ready():
		return
	var remaining: int = OMNI_LIGHT_BUDGET
	for lamp: OmniLight3D in _local_lights:
		if lamp.is_visible_in_tree():
			remaining -= 1
	# 优先保留场景主补光和当前工位补光，最后分配远处的霓虹反射。
	_room_fill_light.visible = remaining > 0
	remaining -= 1
	_desk_fill_light.visible = GameState.current_station == "table" and remaining > 0
	_cashout_light.visible = GameState.current_station == "cashout" and remaining > 0
	if _desk_fill_light.visible or _cashout_light.visible:
		remaining -= 1
	_neon_left_light.visible = remaining > 0
	_neon_right_light.visible = remaining > 1


func _sync_cashout_lamp_state() -> void:
	_cashout_pending = GameState.has_pending_vouchers() and GameState.get_pending_win_total() > 0
	if _paying_lamp_mat != null and _cashout_flash_time <= 0.0:
		_paying_lamp_mat.emission_energy_multiplier = 1.75 if _cashout_pending else 0.22
	if _ready_lamp_mat != null and _cashout_flash_time <= 0.0:
		_ready_lamp_mat.emission_energy_multiplier = 0.92 if _cashout_pending else 1.35
	if _paying_halo_mat != null and _cashout_flash_time <= 0.0:
		_paying_halo_mat.albedo_color.a = 0.68 if _cashout_pending else 0.08


## 平滑切换房间左右霓虹灯管、光晕与点光源氛围色。
func apply_room_atmosphere(left_color: Color, right_color: Color, duration: float = MODE_SWITCH_DURATION) -> void:
	_neon_left_color = left_color
	_neon_right_color = right_color
	if _atmosphere_tween != null and _atmosphere_tween.is_valid():
		_atmosphere_tween.kill()

	var left_tube: Color = RoomNeon.core_color(left_color, -1)
	var right_tube: Color = RoomNeon.core_color(right_color, 1)
	var env: Environment = $WorldEnvironment.environment if has_node("WorldEnvironment") else null
	if env != null and env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
		var sky_mat: ProceduralSkyMaterial = env.sky.sky_material as ProceduralSkyMaterial
		sky_mat.sky_cover = _surfaces.neon_reflections(left_tube, right_tube)

	if duration <= 0.0 or not is_inside_tree():
		if _neon_left_mat != null:
			_neon_left_mat.emission = left_tube
			_neon_left_mat.emission_energy_multiplier = NEON_LEFT_BASE_ENERGY
		if _neon_right_mat != null:
			_neon_right_mat.emission = right_tube
			_neon_right_mat.emission_energy_multiplier = NEON_RIGHT_BASE_ENERGY
		if _neon_left_halo_mat != null:
			_neon_left_halo_mat.albedo_color = Color(left_color.r, left_color.g, left_color.b, 1.0)
		if _neon_right_halo_mat != null:
			_neon_right_halo_mat.albedo_color = Color(right_color.r, right_color.g, right_color.b, 1.0)
		if _neon_left_light != null:
			_neon_left_light.light_color = left_color
			_neon_left_light.light_energy = NEON_LIGHT_BASE_ENERGY
		if _neon_right_light != null:
			_neon_right_light.light_color = right_color
			_neon_right_light.light_energy = NEON_LIGHT_BASE_ENERGY
		return

	_atmosphere_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	if _neon_left_mat != null:
		_atmosphere_tween.parallel().tween_property(_neon_left_mat, "emission", left_tube, duration)
	if _neon_right_mat != null:
		_atmosphere_tween.parallel().tween_property(_neon_right_mat, "emission", right_tube, duration)
	if _neon_left_halo_mat != null:
		_atmosphere_tween.parallel().tween_property(
			_neon_left_halo_mat,
			"albedo_color",
			Color(left_color.r, left_color.g, left_color.b, 1.0),
			duration
		)
	if _neon_right_halo_mat != null:
		_atmosphere_tween.parallel().tween_property(
			_neon_right_halo_mat,
			"albedo_color",
			Color(right_color.r, right_color.g, right_color.b, 1.0),
			duration
		)
	if _neon_left_light != null:
		_atmosphere_tween.parallel().tween_property(_neon_left_light, "light_color", left_color, duration)
	if _neon_right_light != null:
		_atmosphere_tween.parallel().tween_property(_neon_right_light, "light_color", right_color, duration)


## 响应老虎机/中奖/听牌事件，短暂提亮房间左右顶霓虹与光源呼应庆祝并平滑回落常亮。
func _on_room_celebration_requested(tier: String) -> void:
	if DisplayServer.get_name() == "headless" or not is_inside_tree() or GameState.is_mode_switching:
		return
	if _celebration_tween != null and _celebration_tween.is_valid():
		_celebration_tween.kill()

	var peak_tube_l: float = NEON_LEFT_BASE_ENERGY + 0.55
	var peak_tube_r: float = NEON_RIGHT_BASE_ENERGY + 0.55
	var peak_light: float = NEON_LIGHT_BASE_ENERGY + 0.75
	var double_flash: bool = false
	match tier:
		"jackpot":
			peak_tube_l = NEON_LEFT_BASE_ENERGY + 1.45
			peak_tube_r = NEON_RIGHT_BASE_ENERGY + 1.45
			peak_light = NEON_LIGHT_BASE_ENERGY + 1.65
			double_flash = true
		"big_win":
			peak_tube_l = NEON_LEFT_BASE_ENERGY + 1.05
			peak_tube_r = NEON_RIGHT_BASE_ENERGY + 1.05
			peak_light = NEON_LIGHT_BASE_ENERGY + 1.25
			double_flash = true
		"near_miss":
			peak_tube_l = NEON_LEFT_BASE_ENERGY + 0.45
			peak_tube_r = NEON_RIGHT_BASE_ENERGY + 0.65
			peak_light = NEON_LIGHT_BASE_ENERGY + 0.60
		_:
			pass

	_celebration_tween = create_tween()
	if _neon_left_mat != null:
		_celebration_tween.parallel().tween_property(_neon_left_mat, "emission_energy_multiplier", peak_tube_l, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if _neon_right_mat != null:
		_celebration_tween.parallel().tween_property(_neon_right_mat, "emission_energy_multiplier", peak_tube_r, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if _neon_left_light != null:
		_celebration_tween.parallel().tween_property(_neon_left_light, "light_energy", peak_light, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if _neon_right_light != null:
		_celebration_tween.parallel().tween_property(_neon_right_light, "light_energy", peak_light, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	if double_flash:
		_celebration_tween.chain()
		if _neon_left_light != null:
			_celebration_tween.parallel().tween_property(_neon_left_light, "light_energy", NEON_LIGHT_BASE_ENERGY + 0.35, 0.14)
		if _neon_right_light != null:
			_celebration_tween.parallel().tween_property(_neon_right_light, "light_energy", NEON_LIGHT_BASE_ENERGY + 0.35, 0.14)
		_celebration_tween.chain()
		if _neon_left_light != null:
			_celebration_tween.parallel().tween_property(_neon_left_light, "light_energy", peak_light * 0.92, 0.09)
		if _neon_right_light != null:
			_celebration_tween.parallel().tween_property(_neon_right_light, "light_energy", peak_light * 0.92, 0.09)

	_celebration_tween.chain()
	if _neon_left_mat != null:
		_celebration_tween.parallel().tween_property(_neon_left_mat, "emission_energy_multiplier", NEON_LEFT_BASE_ENERGY, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if _neon_right_mat != null:
		_celebration_tween.parallel().tween_property(_neon_right_mat, "emission_energy_multiplier", NEON_RIGHT_BASE_ENERGY, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if _neon_left_light != null:
		_celebration_tween.parallel().tween_property(_neon_left_light, "light_energy", NEON_LIGHT_BASE_ENERGY, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if _neon_right_light != null:
		_celebration_tween.parallel().tween_property(_neon_right_light, "light_energy", NEON_LIGHT_BASE_ENERGY, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func get_active_machine_module() -> StationModuleBase:
	return _active_machine_module


func get_active_table_module() -> StationModuleBase:
	return _active_table_module


func get_cached_machine_module_count() -> int:
	return _machine_modules_by_mode.size()


func get_cached_table_module_count() -> int:
	return _table_modules_by_mode.size()


func get_room_atmosphere_colors() -> Array[Color]:
	return [_neon_left_color, _neon_right_color]


func _can_switch_active_modules() -> bool:
	if _active_machine_module != null and not _active_machine_module.can_switch_away():
		return false
	if _active_table_module != null and not _active_table_module.can_switch_away():
		return false
	return true


## 供无头测试与内部校验调用的同步切换入口（零等待，完整执行安全检查、模块热切换与灯光氛围更新）。
func switch_game_mode_immediate(mode_id: String) -> bool:
	var check: Dictionary = GameState.check_switch_game_mode(mode_id)
	if not bool(check.get("ok", false)):
		return false
	_mount_mode_modules(mode_id)
	GameState.commit_active_game_mode(mode_id)
	var cfg: GameModeConfig = GameModeRegistry.get_mode(mode_id)
	if cfg != null:
		apply_room_atmosphere(cfg.neon_left_color, cfg.neon_right_color, 0.0)
	return true


## 释放指定非默认模式的缓存模块（防止测试临时占位模式残留节点）。
func dispose_mode_modules(mode_id: String) -> void:
	if mode_id == GameModeRegistry.MODE_PULL_TAB or mode_id == GameState.active_game_mode:
		return
	if mode_id == GameModeRegistry.MODE_SLOT_MACHINE:
		_stop_slot_prewarm()
	if _machine_modules_by_mode.has(mode_id):
		var m_mod: StationModuleBase = _machine_modules_by_mode[mode_id] as StationModuleBase
		_machine_modules_by_mode.erase(mode_id)
		if is_instance_valid(m_mod):
			m_mod.deactivate_mode()
			Geometry.prepare_for_deletion(m_mod)
			m_mod.queue_free()
	if _table_modules_by_mode.has(mode_id):
		var t_mod: StationModuleBase = _table_modules_by_mode[mode_id] as StationModuleBase
		_table_modules_by_mode.erase(mode_id)
		if is_instance_valid(t_mod):
			t_mod.deactivate_mode()
			Geometry.prepare_for_deletion(t_mod)
			t_mod.queue_free()


func get_room_power_snapshot() -> Dictionary:
	var env: Environment = $WorldEnvironment.environment if has_node("WorldEnvironment") else null
	return {
		"power_level": _room_power_level,
		"is_mode_switching": GameState.is_mode_switching,
		"room_fill_energy": _room_fill_light.light_energy if _room_fill_light != null else 0.0,
		"neon_left_energy": _neon_left_light.light_energy if _neon_left_light != null else 0.0,
		"neon_right_energy": _neon_right_light.light_energy if _neon_right_light != null else 0.0,
		"desk_spot_energy": _desk_spot_light.light_energy if _desk_spot_light != null else 0.0,
		"cashout_light_energy": _cashout_light.light_energy if _cashout_light != null else 0.0,
		"ambient_energy": env.ambient_light_energy if env != null else 0.0,
		"adjustment_enabled": env.adjustment_enabled if env != null else false,
	}


func _capture_room_light_baselines() -> void:
	_power_light_baselines.clear()
	for node: Node in find_children("*", "Light3D", true, false):
		var lamp: Light3D = node as Light3D
		if lamp == null or lamp == _neon_left_light or lamp == _neon_right_light:
			continue
		if _active_machine_container != null and _active_machine_container.is_ancestor_of(lamp):
			continue
		if _active_table_container != null and _active_table_container.is_ancestor_of(lamp):
			continue
		_power_light_baselines[lamp] = lamp.light_energy


func _on_game_mode_switch_requested(mode_id: String) -> void:
	var check: Dictionary = GameState.check_switch_game_mode(mode_id)
	if not bool(check.get("ok", false)):
		return
	var cfg: GameModeConfig = GameModeRegistry.get_mode(mode_id)
	if cfg == null:
		return

	if DisplayServer.get_name() == "headless":
		EventBus.sfx_requested.emit("power_off", 1.0)
		switch_game_mode_immediate(mode_id)
		EventBus.sfx_requested.emit("power_on", 1.0)
		return

	if _mode_switch_tween != null and _mode_switch_tween.is_valid():
		_mode_switch_tween.kill()
		_set_power(1.0)
	if _celebration_tween != null and _celebration_tween.is_valid():
		_celebration_tween.kill()
	if _atmosphere_tween != null and _atmosphere_tween.is_valid():
		_atmosphere_tween.kill()

	_clear_nav_hover()
	_capture_room_light_baselines()
	GameState.is_mode_switching = true
	EventBus.sfx_requested.emit("power_off", randf_range(0.97, 1.03))

	_mode_switch_tween = create_tween()
	# 阶段 1：关灯（0.26s 平滑切断全屋照明与霓虹）
	_mode_switch_tween.tween_method(_set_power, 1.0, 0.0, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# 阶段 2：熄灯暗态下静默切换机台与桌面模块（保持暗态停顿 0.11s）
	_mode_switch_tween.tween_callback(func() -> void:
		_mount_mode_modules(mode_id)
		GameState.commit_active_game_mode(mode_id)
		apply_room_atmosphere(cfg.neon_left_color, cfg.neon_right_color, 0.0)
		_set_power(0.0)
		EventBus.toast_requested.emit("已切换至「%s」（%s）" % [cfg.display_name, cfg.stake_tier_label], "normal")
	)
	_mode_switch_tween.tween_interval(0.11)
	# 阶段 3：开灯（合闸音效 + 真实霓虹/灯管启辉微闪后 0.32s 恢复满亮）
	_mode_switch_tween.tween_callback(func() -> void:
		EventBus.sfx_requested.emit("power_on", randf_range(0.98, 1.03))
	)
	_mode_switch_tween.tween_method(_set_power, 0.0, 0.42, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_mode_switch_tween.tween_method(_set_power, 0.42, 0.22, 0.04).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_mode_switch_tween.tween_method(_set_power, 0.22, 1.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# 阶段 4：精确复位全部原始灯光基准并解锁输入
	_mode_switch_tween.tween_callback(func() -> void:
		_set_power(1.0)
		_power_light_baselines.clear()
		GameState.is_mode_switching = false
	)


func _set_power(level: float) -> void:
	var p: float = clampf(level, 0.0, 1.0)
	_room_power_level = p
	EventBus.room_power_changed.emit(p)
	var world_env: WorldEnvironment = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env != null and world_env.environment != null:
		var env: Environment = world_env.environment
		env.ambient_light_energy = lerpf(0.01, _base_ambient_energy, p)
		env.adjustment_enabled = p < 0.999
		env.adjustment_brightness = lerpf(0.035, 1.0, pow(p, 0.72)) if p < 0.999 else 1.0

	if _neon_left_light != null:
		_neon_left_light.light_energy = NEON_LIGHT_BASE_ENERGY * p
	if _neon_right_light != null:
		_neon_right_light.light_energy = NEON_LIGHT_BASE_ENERGY * p
	if _neon_left_mat != null:
		_neon_left_mat.emission_energy_multiplier = NEON_LEFT_BASE_ENERGY * p
	if _neon_right_mat != null:
		_neon_right_mat.emission_energy_multiplier = NEON_RIGHT_BASE_ENERGY * p
	if _neon_left_halo_mat != null:
		_neon_left_halo_mat.albedo_color.a = p
	if _neon_right_halo_mat != null:
		_neon_right_halo_mat.albedo_color.a = p
	if _desk_bulb_mat != null:
		_desk_bulb_mat.emission_energy_multiplier = 1.18 * p

	for lamp_key: Variant in _power_light_baselines.keys():
		var lamp: Light3D = lamp_key as Light3D
		if is_instance_valid(lamp):
			lamp.light_energy = float(_power_light_baselines[lamp_key]) * p
	if _power_light_baselines.is_empty():
		if _room_fill_light != null:
			_room_fill_light.light_energy = 1.25 * p
		if _desk_spot_light != null:
			_desk_spot_light.light_energy = 1.7 * p
		if _desk_fill_light != null:
			_desk_fill_light.light_energy = 0.55 * p
		if _cashout_light != null:
			_cashout_light.light_energy = 0.72 * p


# Floor datum and front plane measured on the original pull-tab cabinet.
const BAY_SIZE: Vector3 = Vector3(1.486156, 2.0, 0.962)
const BAY_BACK: float = -0.36

func _fit_cabinet(module: Node3D) -> void:
	var native: AABB = AABB(Vector3(0, 0, BAY_BACK), BAY_SIZE)
	if module.has_method("cabinet_bounds"):
		native = module.call("cabinet_bounds")
	module.scale = BAY_SIZE / native.size
	module.position = Vector3(0, -native.position.y * module.scale.y, BAY_BACK - native.position.z * module.scale.z)


func _mount_mode_modules(mode_id: String) -> void:
	var cfg: GameModeConfig = GameModeRegistry.get_mode(mode_id)
	if cfg == null:
		return

	if mode_id == GameModeRegistry.MODE_TABLE_GAME:
		# 智能对焦：已有足够筹码直接切去左桌主战场，无筹码先对焦中槽投钞换筹。
		var preferred_station: String = "table" if GameState.machine_credit >= BlackjackConfig.DEFAULT_BET else "machine"
		if GameState.current_station != preferred_station:
			EventBus.station_changed.emit(preferred_station)
	var next_machine: StationModuleBase = _get_or_create_machine_module(cfg)
	if _active_machine_module != null and _active_machine_module != next_machine:
		_active_machine_module.deactivate_mode()
	_active_machine_module = next_machine
	if _active_machine_module != null:
		_active_machine_module.activate_mode()
		_track_local_lights(_active_machine_module)

	var next_table: StationModuleBase = _get_or_create_table_module(cfg)
	if _active_table_module != null and _active_table_module != next_table:
		_active_table_module.deactivate_mode()
	_active_table_module = next_table
	if _active_table_module != null:
		_active_table_module.activate_mode()
		_track_local_lights(_active_table_module)


func _begin_threaded_ticket_art_preload() -> void:
	_pending_ticket_art_by_theme.clear()
	_preloaded_ticket_art.clear()
	_msdf_warmup_jobs.clear()
	_msdf_theme_pending_counts.clear()
	_init_msdf_warmup_jobs()
	for theme_id: String in TICKET_ART_PATHS_BY_THEME:
		var paths: Array = TICKET_ART_PATHS_BY_THEME[theme_id] as Array
		var pending: Array[String] = []
		for p_v: Variant in paths:
			var p: String = str(p_v)
			if ResourceLoader.exists(p):
				ResourceLoader.load_threaded_request(p)
				pending.append(p)
		if pending.is_empty():
			_try_mark_ticket_art_ready(theme_id)
		else:
			_pending_ticket_art_by_theme[theme_id] = pending


func _init_msdf_warmup_jobs() -> void:
	# 触发静态 SystemFont 初始化，随后在空闲帧按 6 字符/帧平滑光栅化 MSDF，避免首帧 100ms+ 卡顿。
	var p_brew: Control = BrewPubJoePrintScript.new(BrewPubJoePrintScript.Plate.COVER, null, null)
	p_brew.free()
	var p_one: Control = OneNationPrintScript.new(OneNationPrintScript.Plate.COVER, null, null)
	p_one.free()

	var specs: Array[Array] = [
		["brew_pub_joe", BrewPubJoePrintScript._heavy, "$0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ.!"],
		["brew_pub_joe", BrewPubJoePrintScript._block, "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ.:-"],
		["brew_pub_joe", BrewPubJoePrintScript._serif, "Brew®"],
		["brew_pub_joe", BrewPubJoePrintScript._mono, "0123456789J"],
		["brew_pub_joe", BrewPubJoePrintScript._stencil, "0123456789"],
		["one_nation_one_flag", OneNationPrintScript._heavy, "$0123456789INSTANTWINNERSOPHERE"],
		["one_nation_one_flag", OneNationPrintScript._block, "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ.:-"],
		["one_nation_one_flag", OneNationPrintScript._serif, "ONENATIONFLAG®"],
		["one_nation_one_flag", OneNationPrintScript._italic, "$0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz.,@©"],
		["one_nation_one_flag", OneNationPrintScript._mono, "0123456789F"],
	]
	for spec: Array in specs:
		var tid: String = str(spec[0])
		var font: Font = spec[1] as Font
		var chars: String = str(spec[2])
		if font == null or chars.is_empty():
			continue
		_msdf_warmup_jobs.append({
			"theme_id": tid,
			"font": font,
			"chars": chars,
			"cursor": 0,
		})
		_msdf_theme_pending_counts[tid] = int(_msdf_theme_pending_counts.get(tid, 0)) + 1


func _try_mark_ticket_art_ready(theme_id: String) -> void:
	if _pending_ticket_art_by_theme.has(theme_id):
		return
	if int(_msdf_theme_pending_counts.get(theme_id, 0)) > 0:
		return
	Surfaces.mark_ticket_art_ready(theme_id)


func _step_ticket_art_preload() -> void:
	var harvested: int = 0
	var done_themes: Array[String] = []
	for theme_id_v: Variant in _pending_ticket_art_by_theme.keys():
		var theme_id: String = str(theme_id_v)
		var pending: Array = _pending_ticket_art_by_theme[theme_id] as Array
		var i: int = pending.size() - 1
		while i >= 0 and harvested < 2:
			var path: String = str(pending[i])
			var st: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(path)
			if st == ResourceLoader.THREAD_LOAD_LOADED:
				var res: Resource = ResourceLoader.load_threaded_get(path)
				if res != null:
					_preloaded_ticket_art.append(res)
				pending.remove_at(i)
				harvested += 1
			elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				pending.remove_at(i)
			i -= 1
		if pending.is_empty():
			done_themes.append(theme_id)
	for tid: String in done_themes:
		_pending_ticket_art_by_theme.erase(tid)
		_try_mark_ticket_art_ready(tid)

	# 分帧预热 MSDF 字形（每帧最多 6 字符 ≈ 8ms），避免 BrewPubJoe / OneNation 首帧爆发 100~140ms 尖峰。
	if not _msdf_warmup_jobs.is_empty():
		var ts: TextServer = TextServerManager.get_primary_interface()
		var budget: int = 6
		while budget > 0 and not _msdf_warmup_jobs.is_empty():
			var job: Dictionary = _msdf_warmup_jobs[0]
			var font: Font = job["font"] as Font
			var chars: String = str(job["chars"])
			var cursor: int = int(job["cursor"])
			var rids: Array[RID] = font.get_rids()
			if rids.is_empty():
				cursor = chars.length()
			else:
				var rid: RID = rids[0]
				while cursor < chars.length() and budget > 0:
					var g: int = ts.font_get_glyph_index(rid, 64, chars.unicode_at(cursor), 0)
					if g != 0:
						ts.font_get_glyph_texture_idx(rid, Vector2i(64, 0), g)
					cursor += 1
					budget -= 1
			job["cursor"] = cursor
			if cursor >= chars.length():
				var finished_tid: String = str(job["theme_id"])
				_msdf_warmup_jobs.pop_front()
				var rem: int = maxi(0, int(_msdf_theme_pending_counts.get(finished_tid, 1)) - 1)
				_msdf_theme_pending_counts[finished_tid] = rem
				if rem == 0:
					_try_mark_ticket_art_ready(finished_tid)


func _start_startup_texture_prewarm() -> void:
	if DisplayServer.get_name() == "headless":
		_startup_tex_done = true
		return
	var specs: Dictionary = Surfaces.pop_pending_startup_texture_specs()
	var maps_all: Array = specs.get("maps", []) as Array
	var overlays_all: Array = specs.get("overlays", []) as Array
	if maps_all.is_empty() and overlays_all.is_empty():
		_startup_tex_done = true
		return

	# 将重型 PBR（felt / walnut+floor / 其余小尺寸材质 / overlays）拆分为并行 WorkerThreadPool 任务。
	var task_specs: Array[Dictionary] = []
	var heavy_felt: Array[StringName] = []
	var heavy_wood: Array[StringName] = []
	var small_maps: Array[StringName] = []
	for k_v: Variant in maps_all:
		var kind: StringName = k_v as StringName
		if kind == &"felt":
			heavy_felt.append(kind)
		elif kind == &"walnut" or kind == &"floor":
			heavy_wood.append(kind)
		else:
			small_maps.append(kind)

	if not heavy_felt.is_empty():
		task_specs.append({"maps": heavy_felt, "overlays": []})
	if not heavy_wood.is_empty():
		task_specs.append({"maps": heavy_wood, "overlays": []})
	if not small_maps.is_empty():
		task_specs.append({"maps": small_maps, "overlays": []})
	if not overlays_all.is_empty():
		task_specs.append({"maps": [], "overlays": overlays_all})

	_startup_tex_batches.clear()
	_startup_tex_batches.resize(task_specs.size())
	_startup_tex_task_ids.clear()
	_startup_tex_upload_queue.clear()

	for i: int in range(task_specs.size()):
		var spec_i: Dictionary = task_specs[i]
		var slot_idx: int = i
		var tid: int = WorkerThreadPool.add_task(func() -> void:
			_startup_tex_batches[slot_idx] = Surfaces.precompute_images_cpu(spec_i)
		)
		_startup_tex_task_ids.append(tid)


func _step_startup_texture_prewarm() -> void:
	if _startup_tex_done:
		return
	var i: int = _startup_tex_task_ids.size() - 1
	while i >= 0:
		var tid: int = _startup_tex_task_ids[i]
		if tid >= 0 and WorkerThreadPool.is_task_completed(tid):
			WorkerThreadPool.wait_for_task_completion(tid)
			_startup_tex_task_ids[i] = -1
			var batch: Dictionary = _startup_tex_batches[i]
			if not batch.is_empty():
				_startup_tex_upload_queue.append(batch)
				_startup_tex_batches[i] = {}
		i -= 1

	# 每帧最多上传 1 个 PBR 贴图组（或 2 张覆盖层），保持帧时间平稳无尖峰。
	if not _startup_tex_upload_queue.is_empty():
		var head: Dictionary = _startup_tex_upload_queue[0]
		var maps_q: Array = head.get("maps", []) as Array
		var limit: int = 1 if not maps_q.is_empty() else 2
		if Surfaces.upload_precomputed_images(head, limit):
			_startup_tex_upload_queue.pop_front()

	var all_tasks_done: bool = true
	for tid: int in _startup_tex_task_ids:
		if tid >= 0:
			all_tasks_done = false
			break
	if all_tasks_done and _startup_tex_upload_queue.is_empty():
		_startup_tex_task_ids.clear()
		_startup_tex_batches.clear()
		_startup_tex_done = true


func _stop_startup_texture_prewarm() -> void:
	for tid: int in _startup_tex_task_ids:
		if tid >= 0:
			WorkerThreadPool.wait_for_task_completion(tid)
	_startup_tex_task_ids.clear()
	_startup_tex_batches.clear()
	_startup_tex_upload_queue.clear()
	_startup_tex_done = true


func _finish_startup_textures_sync() -> void:
	if _startup_tex_done:
		return
	for i: int in range(_startup_tex_task_ids.size()):
		var tid: int = _startup_tex_task_ids[i]
		if tid >= 0:
			WorkerThreadPool.wait_for_task_completion(tid)
			_startup_tex_task_ids[i] = -1
			var batch: Dictionary = _startup_tex_batches[i]
			if not batch.is_empty():
				_startup_tex_upload_queue.append(batch)
				_startup_tex_batches[i] = {}
	for batch: Dictionary in _startup_tex_upload_queue:
		Surfaces.upload_precomputed_images(batch, -1)
	_startup_tex_task_ids.clear()
	_startup_tex_batches.clear()
	_startup_tex_upload_queue.clear()
	_startup_tex_done = true


func _start_slot_prewarm() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var slot_cfg: GameModeConfig = GameModeRegistry.get_mode(GameModeRegistry.MODE_SLOT_MACHINE)
	if slot_cfg == null:
		return
	_prewarm_machine_path = slot_cfg.machine_scene_path
	_prewarm_table_path = slot_cfg.table_module_script_path
	_prewarm_vault_shop = _tray.get_node_or_null("VaultShop") if _tray != null else null

	if not _prewarm_machine_path.is_empty() and ResourceLoader.exists(_prewarm_machine_path):
		ResourceLoader.load_threaded_request(_prewarm_machine_path)
	if not _prewarm_table_path.is_empty() and ResourceLoader.exists(_prewarm_table_path):
		ResourceLoader.load_threaded_request(_prewarm_table_path)
	for icon_path: String in SLOT_ICON_PATHS:
		if ResourceLoader.exists(icon_path):
			ResourceLoader.load_threaded_request(icon_path)

	var specs: Dictionary = Surfaces.get_missing_slot_texture_specs()
	if not (specs.get("maps", []) as Array).is_empty() or not (specs.get("overlays", []) as Array).is_empty():
		_prewarm_tex_batch = {}
		_prewarm_tex_task_id = WorkerThreadPool.add_task(func() -> void:
			_prewarm_tex_batch = Surfaces.precompute_slot_images_cpu(specs)
		)

	_prewarm_frame_delay = 1
	_prewarm_stage = _PrewarmStage.WAIT_BACKGROUND


func _stop_slot_prewarm() -> void:
	_prewarm_stage = _PrewarmStage.CANCELLED
	if _prewarm_tex_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_prewarm_tex_task_id)
		_prewarm_tex_task_id = -1
	_prewarm_tex_batch.clear()


func _finish_prewarm_textures_sync() -> void:
	_finish_startup_textures_sync()
	if _prewarm_tex_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_prewarm_tex_task_id)
		_prewarm_tex_task_id = -1
	if not _prewarm_tex_batch.is_empty():
		Surfaces.upload_precomputed_images(_prewarm_tex_batch, -1)
		_prewarm_tex_batch.clear()


func _load_resource_prefer_threaded(path: String) -> Resource:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var st: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(path)
	if st == ResourceLoader.THREAD_LOAD_LOADED:
		return ResourceLoader.load_threaded_get(path)
	return ResourceLoader.load(path)


func _step_slot_prewarm() -> void:
	if _prewarm_frame_delay > 0 and not GameState.is_mode_switching:
		_prewarm_frame_delay -= 1
		return
	var slot_cfg: GameModeConfig = GameModeRegistry.get_mode(GameModeRegistry.MODE_SLOT_MACHINE)
	if slot_cfg == null:
		_prewarm_stage = _PrewarmStage.DONE
		return

	match _prewarm_stage:
		_PrewarmStage.WAIT_BACKGROUND:
			if _prewarm_tex_task_id >= 0:
				if not WorkerThreadPool.is_task_completed(_prewarm_tex_task_id):
					return
				WorkerThreadPool.wait_for_task_completion(_prewarm_tex_task_id)
				_prewarm_tex_task_id = -1
			_prewarm_stage = _PrewarmStage.UPLOAD_TEXTURES
			if not _prewarm_tex_batch.is_empty():
				var limit: int = -1 if GameState.is_mode_switching else 4
				if Surfaces.upload_precomputed_images(_prewarm_tex_batch, limit):
					_prewarm_tex_batch.clear()
					_prewarm_stage = _PrewarmStage.INSTANTIATE_MACHINE
			else:
				_prewarm_stage = _PrewarmStage.INSTANTIATE_MACHINE
		_PrewarmStage.UPLOAD_TEXTURES:
			var limit: int = -1 if GameState.is_mode_switching else 4
			if Surfaces.upload_precomputed_images(_prewarm_tex_batch, limit):
				_prewarm_tex_batch.clear()
				_prewarm_stage = _PrewarmStage.INSTANTIATE_MACHINE
		_PrewarmStage.INSTANTIATE_MACHINE:
			if _machine_modules_by_mode.has(slot_cfg.mode_id):
				_prewarm_stage = _PrewarmStage.BUILD_MACHINE
				return
			if not _prewarm_machine_path.is_empty():
				var st_m: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(_prewarm_machine_path)
				if st_m == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
					return
			var packed: PackedScene = _load_resource_prefer_threaded(_prewarm_machine_path) as PackedScene
			var module: StationModuleBase = null
			if packed != null:
				var inst: Node = packed.instantiate()
				if inst is StationModuleBase:
					module = inst as StationModuleBase
				elif inst is Node3D:
					module = StationModuleBase.new()
					module.add_child(inst)
			if module == null:
				module = PlaceholderMachineModuleScript.new()
			if module.get("defer_staged_build") != null:
				module.set("defer_staged_build", true)
			module.name = "MachineModule_%s" % slot_cfg.mode_id
			module.configure_mode(slot_cfg)
			module.visible = false
			_fit_cabinet(module)
			_active_machine_container.add_child(module)
			_machine_modules_by_mode[slot_cfg.mode_id] = module
			_prewarm_stage = _PrewarmStage.BUILD_MACHINE
		_PrewarmStage.BUILD_MACHINE:
			var cached_m: StationModuleBase = _machine_modules_by_mode.get(slot_cfg.mode_id) as StationModuleBase
			if not is_instance_valid(cached_m):
				_prewarm_stage = _PrewarmStage.BUILD_TABLE
				return
			if cached_m.has_method("advance_build_step"):
				if bool(cached_m.call("advance_build_step")):
					_prewarm_stage = _PrewarmStage.BUILD_TABLE
			else:
				_prewarm_stage = _PrewarmStage.BUILD_TABLE
		_PrewarmStage.BUILD_TABLE:
			if not _table_modules_by_mode.has(slot_cfg.mode_id):
				if not _prewarm_table_path.is_empty():
					var st_t: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(_prewarm_table_path)
					if st_t == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
						return
				var tbl: StationModuleBase = _get_or_create_table_module(slot_cfg)
				if is_instance_valid(tbl) and not tbl.is_mode_active:
					tbl.suspend_interaction()
			_prewarm_stage = _PrewarmStage.PREWARM_VAULT
		_PrewarmStage.PREWARM_VAULT:
			if GameState.is_mode_switching:
				return
			var slot_mod: StationModuleBase = _machine_modules_by_mode.get(slot_cfg.mode_id) as StationModuleBase
			if is_instance_valid(slot_mod) and slot_mod.has_method("is_bake_busy") and bool(slot_mod.call("is_bake_busy")):
				return
			if is_instance_valid(_prewarm_vault_shop) and _prewarm_vault_shop.has_method("prewarm_next_display"):
				if bool(_prewarm_vault_shop.call("prewarm_next_display")):
					_prewarm_stage = _PrewarmStage.DONE
			else:
				_prewarm_stage = _PrewarmStage.DONE


func _get_or_create_machine_module(cfg: GameModeConfig) -> StationModuleBase:
	if cfg.mode_id == GameModeRegistry.MODE_SLOT_MACHINE:
		_finish_prewarm_textures_sync()
	if _machine_modules_by_mode.has(cfg.mode_id):
		var cached: StationModuleBase = _machine_modules_by_mode[cfg.mode_id] as StationModuleBase
		if is_instance_valid(cached):
			if cached.has_method("finish_build_now"):
				cached.call("finish_build_now")
			return cached

	var module: StationModuleBase = null
	if not cfg.machine_scene_path.is_empty() and ResourceLoader.exists(cfg.machine_scene_path):
		var packed: PackedScene = _load_resource_prefer_threaded(cfg.machine_scene_path) as PackedScene
		if packed != null:
			var inst: Node = packed.instantiate()
			if inst is StationModuleBase:
				module = inst as StationModuleBase
			elif inst is Node3D:
				module = StationModuleBase.new()
				module.add_child(inst)
	if module == null:
		module = PlaceholderMachineModuleScript.new()

	module.name = "MachineModule_%s" % cfg.mode_id
	module.configure_mode(cfg)
	module.visible = false
	_fit_cabinet(module)
	_active_machine_container.add_child(module)
	_machine_modules_by_mode[cfg.mode_id] = module
	return module


func _get_or_create_table_module(cfg: GameModeConfig) -> StationModuleBase:
	if cfg.mode_id == GameModeRegistry.MODE_SLOT_MACHINE:
		_finish_prewarm_textures_sync()
	if _table_modules_by_mode.has(cfg.mode_id):
		var cached: StationModuleBase = _table_modules_by_mode[cfg.mode_id] as StationModuleBase
		if is_instance_valid(cached):
			return cached

	var module: StationModuleBase = null
	if not cfg.table_module_script_path.is_empty() and ResourceLoader.exists(cfg.table_module_script_path):
		var script_res: GDScript = _load_resource_prefer_threaded(cfg.table_module_script_path) as GDScript
		if script_res != null:
			var inst: Variant = script_res.new()
			if inst is StationModuleBase:
				module = inst as StationModuleBase
	if module == null:
		module = PlaceholderTableModuleScript.new()

	module.name = "TableModule_%s" % cfg.mode_id
	module.configure_mode(cfg)
	module.visible = false
	_active_table_container.add_child(module)
	_table_modules_by_mode[cfg.mode_id] = module
	return module


func _build_room() -> void:
	var flooring: StandardMaterial3D = _finish("272335", 0.49)
	_surfaces.apply(flooring, &"floor", 0.33)
	_mesh(_room, Vector3(0, 0, 1), _geo.plane(Vector2(8, 6)), flooring)
	_box(_room, Vector3(0, 1.7, -0.55), Vector3(8, 3.4, 0.12), _ink, 0)
	_box(_room, Vector3(0, 0.105, -0.437), Vector3(7.8, 0.21, 0.12), _steel, 0.015)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 790
	var bricks: Array[StandardMaterial3D] = [_finish("493442"), _finish("3c3041"), _finish("463344")]
	var brick: Mesh = _geo.box(Vector3(0.471, 0.156, 0.06), 0.005)
	for tone: int in range(3):
		_surfaces.apply(bricks[tone], &"brick", 0.5)
		Wear.weather(bricks[tone], &"wall")
		var transforms: Array[Transform3D] = []
		for row: int in range(19):
			for col: int in range(-8, 9 - row % 2):
				if (row * 7 + col * col + col) % 3 != tone:
					continue
				var x: float = (col + 0.5 * (row % 2)) * 0.48
				# 偶数行用半砖收边，避免墙角伸出整砖。
				var brick_basis: Basis = Basis.IDENTITY
				if row % 2 == 0 and absi(col) == 8:
					x -= signf(x) * 0.12
					brick_basis.x *= 0.5
				var pos: Vector3 = Vector3(x, 0.29 + row * 0.165, -0.47 + rng.randf_range(-0.003, 0.003))
				transforms.append(Transform3D(brick_basis, pos))
		_batch(_room, "Brickwork%d" % tone, brick, bricks[tone], transforms)
	_build_room_shell()
	for side: int in [-1, 1]:
		_pipe(side * 0.997, side)
		_pipe(side * 2.49, side)
		_shelf(side)
	_neon()
	_build_wall_wiring()


func _build_wall_wiring() -> void:
	var d: Detail = Detail.new()
	# 从灯槽下方绕至酒架背后的分线盒，保留完整的双色灯管。
	d.block(Vector3(-1560, 1378, -396), Vector3(222, 153, 90), _cf_bezel, 8)
	d.block(Vector3(-1560, 1378, -349), Vector3(201, 137, 14), _steel, 6)
	for j: int in range(6):
		d.block(Vector3(-1590, 1335 + j * 17, -341), Vector3(99, 9, 4), _ink, 1)
	for i: int in range(2):
		var x: int = -1483 - i * 45
		d.screw(Vector3(x, 1378, -341), 10, _brass, _ink)
		d.disc(Vector3(x, 1304, -382), 19, 45, _brass, Basis.IDENTITY)
		d.cable(PackedVector3Array([
			Vector3(x, 1288, -382), Vector3(x, 1210 - i * 28, -379),
			Vector3(x + 49, 1149 - i * 36, -372), Vector3(-1300, 1128 - i * 40, -367),
			Vector3(-1150, 1182 - i * 39, -376), Vector3(-1058, 1386, -402),
			Vector3(-1056 - i * 36, 1898, -412), Vector3(-1130 - i * 38, 2042, -388),
			Vector3(-1200 - i * 38, 2140, -342)]), 13, _rubber_mat if i == 0 else _cf_bezel)
	d.finish(_room, "NeonJunction")


func _build_room_shell() -> void:
	var walnut: StandardMaterial3D = _finish("654053", 0.68)
	_surfaces.apply(walnut, &"walnut", 0.28)
	Wear.weather(walnut, &"wood")
	walnut.uv1_scale = Vector3(2.0, 3.0, 1.0)
	var panel: StandardMaterial3D = _finish("353348", 0.62, 0.28)
	_surfaces.apply(panel, &"brushed", 0.16)
	# 侧墙与相机身后的封板相接，钢立柱压住木板接缝。
	_box(_room, Vector3(0, 1.7, 3.54), Vector3(7.8, 3.4, 0.1), walnut, 0)
	for side: int in [-1, 1]:
		var wall: Node3D = _mount(_room, "PanelWall%d" % side, Vector3(side * 3.9, 0, 1.5))
		_box(wall, Vector3(0, 1.7, 0), Vector3(0.10, 3.4, 4.0), walnut, 0)
		_box(wall, Vector3(-side * 0.08, 0.105, 0), Vector3(0.08, 0.21, 4.0), _steel)
		for bay: int in range(5):
			_box(wall, Vector3(-side * 0.06, 1.76, bay - 2.0), Vector3(0.055, 3.12, 0.058), _steel)
		for y: float in [0.24, 1.14, 3.18]:
			_box(wall, Vector3(-side * 0.09, y, 0), Vector3(0.04, 0.054, 4.0), _steel)
			_box(wall, Vector3(-side * 0.111, y, 0), Vector3(0.008, 0.009, 4.0), _brass, 0.001)

	# 连续底板遮住拼缝，压筋和横向工字导轨由 _batch_repeats 合批。
	var ceiling: Node3D = _mount(_room, "Ceiling", Vector3(0, 3.35, 1.5))
	_box(ceiling, Vector3.ZERO, Vector3(7.8, 0.10, 4.0), panel, 0)
	for rib: int in range(-6, 7):
		_box(ceiling, Vector3(rib * 0.60, -0.063, 0), Vector3(0.045, 0.026, 4.0), _steel)
	for rail_z: float in [-1.70, -0.60, 0.60, 1.70]:
		_box(ceiling, Vector3(0, -0.10, rail_z), Vector3(7.7, 0.10, 0.046), _steel)
		_box(ceiling, Vector3(0, -0.15, rail_z), Vector3(7.7, 0.018, 0.126), _steel)
	for x: float in [-1.86, 1.86]:
		_rod(_room, Vector3(x, 2.30, -0.20), Vector3(x, 3.20, -0.20), 0.014, _steel)
		for y: float in [2.32, 3.17]:
			_box(_room, Vector3(x, y, -0.20), Vector3(0.086, 0.048, 0.08), _brass)


func _pipe(x: float, side: int) -> void:
	var pipe: Node3D = _mount(_room, "Pipe%d" % roundi(x * 100), Vector3(x, 0, -0.375))
	_rod(pipe, Vector3(0, 0.21, 0), Vector3(0, 2.495, 0), 0.031, _steel)
	for y: float in [0.74, 1.62, 2.46]:
		_box(pipe, Vector3(0, y, -0.054), Vector3(0.14, 0.055, 0.064), _steel)
		_rod(pipe, Vector3(0, y - 0.024, 0), Vector3(0, y + 0.024, 0), 0.042, _brass)
		_rod(pipe, Vector3(0, y - 0.009, 0), Vector3(0, y + 0.009, 0), 0.049, _steel)
	var bend: PackedVector3Array = []
	for i: int in range(13):
		var angle: float = i * PI / 24
		bend.append(Vector3(side * 0.114 * (1 - cos(angle)), 2.495 + sin(angle) * 0.114, 0))
	bend.append(Vector3(side * 0.47, 2.609, 0))
	_mesh(pipe, Vector3.ZERO, _geo.tube(bend, 0.031), _steel)
	if absf(x) < 1:
		var dial: Vector3 = Vector3(0, 1.303, 0.07)
		_rod(pipe, dial - Vector3.BACK * 0.058, dial, 0.071, _brass)
		_rod(pipe, dial, dial + Vector3.BACK * 0.006, 0.058, _ink)
		for i: int in range(7):
			var a: float = (i - 3) * 0.639
			var tick: Vector3 = Vector3(sin(a) * 0.046, cos(a) * 0.046, 0.01)
			_box(pipe, dial + tick, Vector3(0.004, 0.011, 0.004), _brass, 0).rotation.z = -a
		_box(pipe, dial + Vector3(0.011, 0.012, 0.014), Vector3(0.005, 0.053, 0.004), _ivory, 0).rotation.z = -0.71


func _neon() -> void:
	_box(_room, Vector3(0, 2.21, -0.3), Vector3(3.96, 0.173, 0.193), _ink, 0.015)
	_neon_left_mat = _lit("bb5aff", NEON_LEFT_BASE_ENERGY)
	_neon_right_mat = _lit("589cff", NEON_RIGHT_BASE_ENERGY)
	for side: int in [-1, 1]:
		var hood: Vector3 = Vector3(0, 2.21 + side * 0.081, -0.197)
		_box(_room, hood, Vector3(3.95, 0.019, 0.162), _steel).rotation.x = -side * 0.34
		_box(_room, Vector3(side * 1.967, 2.21, -0.25), Vector3(0.054, 0.196, 0.245), _steel, 0.012)
		var tint: Color = Color("b243ff") if side == -1 else Color("396fff")
		var center: Vector3 = Vector3(side * 0.98, 2.21, -0.15)
		var tube_mat: StandardMaterial3D = _neon_left_mat if side == -1 else _neon_right_mat
		var tube: MeshInstance3D = _rod(_room, center - Vector3.RIGHT * 0.955, center + Vector3.RIGHT * 0.955, 0.019, tube_mat)
		tube.name = "NeonTubeLeft" if side == -1 else "NeonTubeRight"
		for end: int in [-1, 1]:
			_box(_room, center + Vector3(end * 0.947, 0, -0.016), Vector3(0.049, 0.076, 0.095), _steel, 0.01)
		var halo_mat: StandardMaterial3D = _tintable_halo(_room, center + Vector3.BACK * 0.039, Vector2(2.8, 0.45), tint)
		var neon_light: OmniLight3D = _create_light(_room, center + Vector3(0, -0.15, 0.32), tint, NEON_LIGHT_BASE_ENERGY, 1.65)
		if side == -1:
			_neon_left_halo_mat = halo_mat
			_neon_left_light = neon_light
		else:
			_neon_right_halo_mat = halo_mat
			_neon_right_light = neon_light
	_room_fill_light = _create_light(_room, Vector3(0.1, 1.9, 1.8), Color("b9c9ff"), 1.25, 3.6)


func _build_bottles(shelf: Node3D) -> void:
	# 由瓶底到瓶口的半径/高度剖面：高肩威士忌、圆肩朗姆、长颈啤酒。
	var profiles: Array[PackedVector2Array] = [
		PackedVector2Array([
			Vector2.ZERO, Vector2(0.039, 0), Vector2(0.045, 0.006), Vector2(0.045, 0.015),
			Vector2(0.043, 0.020), Vector2(0.043, 0.198), Vector2(0.045, 0.204),
			Vector2(0.044, 0.217), Vector2(0.038, 0.224), Vector2(0.022, 0.231),
			Vector2(0.017, 0.240), Vector2(0.017, 0.308)
		]),
		PackedVector2Array([
			Vector2.ZERO, Vector2(0.052, 0), Vector2(0.060, 0.007), Vector2(0.064, 0.021),
			Vector2(0.064, 0.120), Vector2(0.062, 0.132), Vector2(0.055, 0.144),
			Vector2(0.044, 0.153), Vector2(0.026, 0.160), Vector2(0.020, 0.168),
			Vector2(0.020, 0.192), Vector2(0.024, 0.196), Vector2(0.024, 0.201)
		]),
		PackedVector2Array([
			Vector2.ZERO, Vector2(0.032, 0), Vector2(0.038, 0.005), Vector2(0.039, 0.011),
			Vector2(0.039, 0.130), Vector2(0.037, 0.146), Vector2(0.031, 0.159),
			Vector2(0.024, 0.169), Vector2(0.019, 0.181), Vector2(0.014, 0.237),
			Vector2(0.017, 0.241), Vector2(0.017, 0.246)
		]),
	]
	var glass: Array[StandardMaterial3D] = [
		_finish("8d4415", 0.13), _finish("502412", 0.16), _finish("106441", 0.11)
	]
	var labels: Array[StandardMaterial3D] = []
	var stocks: Array[Color] = [Color("f2dfac"), Color("e5ad63"), Color("e6edc9")]
	var inks: Array[Color] = [Color("702432"), Color("382031"), Color("114736")]
	for kind: int in range(profiles.size()):
		glass[kind].metallic_specular = 0.85
		var label: StandardMaterial3D = _finish("ffffff", 0.72)
		label.albedo_texture = _surfaces.bottle_label(stocks[kind], inks[kind])
		labels.append(label)

	var order: Array[int] = [2, 0, 1, 2, 0, 2, 1]
	var label_bottom: Array[float] = [0.073, 0.038, 0.049]
	var label_top: Array[float] = [0.169, 0.112, 0.118]
	var cap_height: Array[float] = [0.028, 0.016, 0.009]
	var caps: Array[StandardMaterial3D] = [_brass, _chrome, _brass]
	for i: int in range(order.size()):
		var kind: int = order[i]
		var profile: PackedVector2Array = profiles[kind]
		var lip: Vector2 = profile[-1]
		var foot: Vector3 = Vector3((i - 3) * 0.167, 0.032, 0.012 - 0.032 * (i % 2))
		_turn(shelf, foot, profile, glass[kind], 32)
		var radius: float = profile[4].x + 0.0008
		var label_band: MeshInstance3D = _turn(shelf, foot, [
			Vector2(radius, label_bottom[kind]), Vector2(radius, label_top[kind])
		], labels[kind], 32)
		label_band.rotation.y = (i - 3) * 0.065
		var mouth: Vector3 = foot + Vector3.UP * lip.y
		_rod(shelf, mouth - Vector3.UP * 0.001, mouth + Vector3.UP * cap_height[kind], lip.x + 0.002, caps[kind])
		_rod(shelf, mouth - Vector3.UP * 0.003, mouth + Vector3.UP * 0.002, lip.x + 0.003, _brass)


func _shelf(side: int) -> void:
	var shelf: Node3D = _mount(_room, "LeftShelf" if side < 0 else "RightShelf", Vector3(side * 1.74, 1.55, -0.24))

	if side < 0:
		_box(shelf, Vector3.ZERO, Vector3(1.37, 0.064, 0.39), _steel, 0.009)
		for x: float in [-0.585, 0.585]:
			_box(shelf, Vector3(x, -0.151, -0.172), Vector3(0.048, 0.257, 0.054), _steel)
			_box(shelf, Vector3(x, -0.138, -0.018), Vector3(0.031, 0.361, 0.031), _steel).rotation.x = 0.87
		for x: float in [-0.585, 0.0, 0.585]:
			_rod(shelf, Vector3(x, 0.032, 0.159), Vector3(x, 0.099, 0.159), 0.008, _brass)
		_rod(shelf, Vector3(-0.638, 0.097, 0.159), Vector3(0.638, 0.097, 0.159), 0.007, _brass)
		_build_bottles(shelf)
	else:
		# 右架升级为「胡桃木 + 拉丝黄铜典藏荣誉陈列台」：严格保持架面顶高 y = 0.032 与背墙贴合深度
		var walnut_rack: StandardMaterial3D = _finish("442416", 0.60, 0.04)
		walnut_rack.metallic_specular = 0.26
		_surfaces.apply(walnut_rack, &"walnut", 0.24)

		# 1) 承重钢制底架 + 厚实深胡桃木展台面板（顶面精确位于 y = 0.032）
		_box(shelf, Vector3(0.0, -0.020, -0.004), Vector3(1.36, 0.024, 0.382), _steel, 0.006)
		_box(shelf, Vector3(0.0, 0.012, 0.0), Vector3(1.39, 0.040, 0.398), walnut_rack, 0.006)
		# 前缘黄铜倒角收边条 + 上下阶梯压线 + 两侧包边 + 沉头黄铜铆钉
		_mesh(shelf, Vector3(0.0, 0.014, 0.199), _geo.chamfered_bar(Vector3(1.394, 0.022, 0.012), 0.002, 0.002), _brass)
		_box(shelf, Vector3(0.0, 0.029, 0.195), Vector3(1.392, 0.006, 0.010), _brass, 0.001)
		_box(shelf, Vector3(0.0, -0.006, 0.192), Vector3(1.376, 0.005, 0.010), _brass, 0.001)
		for sx: int in [-1, 1]:
			_box(shelf, Vector3(sx * 0.695, 0.014, 0.002), Vector3(0.008, 0.024, 0.398), _brass, 0.002)
		for rx: float in [-0.62, -0.31, 0.0, 0.31, 0.62]:
			_rivet(shelf, Vector3(rx, 0.014, 0.205), 0.0042, _brass, Vector3.BACK)

		# 2) 底部双侧重型壁挂支架 + 斜撑加强筋 + 黄铜法兰垫板与沉头螺栓
		for x: float in [-0.585, 0.585]:
			_box(shelf, Vector3(x, -0.151, -0.172), Vector3(0.052, 0.262, 0.054), _steel, 0.005)
			_box(shelf, Vector3(x, -0.138, -0.018), Vector3(0.032, 0.362, 0.032), _steel, 0.004).rotation.x = 0.87
			# 内侧三角斜撑加强筋与黄铜锚固垫片
			_box(shelf, Vector3(x, -0.095, -0.072), Vector3(0.012, 0.190, 0.018), _brass, 0.002).rotation.x = 0.87
			_box(shelf, Vector3(x, -0.034, 0.098), Vector3(0.056, 0.010, 0.068), _brass, 0.002)
			_box(shelf, Vector3(x, -0.258, -0.145), Vector3(0.060, 0.036, 0.012), _brass, 0.002)
			_box(shelf, Vector3(x, -0.062, -0.145), Vector3(0.060, 0.032, 0.012), _brass, 0.002)
			for by: float in [-0.062, -0.258]:
				_hex_bolt(shelf, Vector3(x - 0.016, by, -0.139), 0.0052, Vector3.BACK)
				_hex_bolt(shelf, Vector3(x + 0.016, by, -0.139), 0.0052, Vector3.BACK)

		# 3) 前侧车削黄铜低围栏（z = 0.174, y <= 0.060，精致且绝不遮挡执照牌底部文字）
		var post_profile: PackedVector2Array = PackedVector2Array([
			Vector2(0.0, 0.0), Vector2(0.0115, 0.0), Vector2(0.0115, 0.0035),
			Vector2(0.0085, 0.0055), Vector2(0.0052, 0.0095), Vector2(0.0064, 0.0155),
			Vector2(0.0050, 0.0205), Vector2(0.0076, 0.0235), Vector2(0.0080, 0.0260),
			Vector2(0.0058, 0.0282), Vector2(0.0, 0.0290)
		])
		for x: float in [-0.635, -0.315, 0.0, 0.315, 0.635]:
			_turn(shelf, Vector3(x, 0.032, 0.174), post_profile, _brass, 20)
		_rod(shelf, Vector3(-0.650, 0.050, 0.174), Vector3(0.650, 0.050, 0.174), 0.0046, _brass)
		var end_cap_profile: PackedVector2Array = PackedVector2Array([
			Vector2(0.0, 0.0), Vector2(0.0065, 0.0), Vector2(0.0068, 0.0025),
			Vector2(0.0046, 0.0045), Vector2(0.0075, 0.0082), Vector2(0.0076, 0.0112),
			Vector2(0.0052, 0.0138), Vector2(0.0, 0.0146)
		])
		for sx: int in [-1, 1]:
			var cap_m: MeshInstance3D = _turn(shelf, Vector3(sx * 0.648, 0.050, 0.174), end_cap_profile, _brass, 18)
			cap_m.rotation.z = -sx * PI * 0.5

		var license_rack: LicenseRackScript = LicenseRackScript.new()
		license_rack.name = "LicenseRack"
		shelf.add_child(license_rack)


func _build_machine_bay() -> void:
	# 1) 中槽常驻静态底座与背景锚板（切换任何机台时保持原地不动）
	_machine_static_base = _mount(_machine, "StaticBayBase", Vector3.ZERO)
	_box(_machine_static_base, Vector3(0.0, 0.005, 0.05), Vector3(1.56, 0.010, 0.88), _ink, 0.003)
	_box(_machine_static_base, Vector3(0.0, 0.007, 0.49), Vector3(1.54, 0.008, 0.016), _brass, 0.002)

	# 2) 动态可替换机台容器（MachineBay / ActiveMachineModule）
	_machine_bay = _mount(_machine, "MachineBay", Vector3.ZERO)
	_active_machine_container = _mount(_machine_bay, "ActiveMachineModule", Vector3.ZERO)

	# 3) 将默认拉片机装配为 "pull_tab" 模块（CabinetShell + 原 VendingMachine 交互前门）
	var pull_tab_mod: PullTabMachineModule = PullTabMachineModuleScript.new()
	pull_tab_mod.name = "PullTabMachineModule"
	var pull_cfg: GameModeConfig = GameModeRegistry.get_mode(GameModeRegistry.MODE_PULL_TAB)
	pull_tab_mod.configure_mode(pull_cfg)
	_fit_cabinet(pull_tab_mod)
	_active_machine_container.add_child(pull_tab_mod)

	var cabinet_shell: Node3D = _mount(pull_tab_mod, "CabinetShell", Vector3.ZERO)
	_build_pull_tab_cabinet_shell(cabinet_shell)

	var existing_vm: Node3D = _machine.get_node_or_null("VendingMachine") as Node3D
	if existing_vm != null:
		var saved_xform: Transform3D = existing_vm.transform
		existing_vm.reparent(pull_tab_mod, false)
		existing_vm.transform = saved_xform
	pull_tab_mod.bind_components(cabinet_shell, existing_vm)
	pull_tab_mod.is_mode_active = true
	_machine_modules_by_mode[GameModeRegistry.MODE_PULL_TAB] = pull_tab_mod
	_active_machine_module = pull_tab_mod


func _build_pull_tab_cabinet_shell(shell_root: Node3D) -> void:
	# 机身连同檐口、护角和底脚限定在 1.46 × 2 × 0.72 内，面板向前伸出。
	# 分段大头电脑外壳：上中段石油蓝外壳 + 下底座复古灰绿铁皮 + 深炭/枪灰包边
	_box(shell_root, Vector3(0, 1.246, 0), Vector3(1.43, 1.424, 0.716), _cf_petrol, 0.04)
	_box(shell_root, Vector3(0, 0.324, 0), Vector3(1.43, 0.420, 0.716), _cf_sage, 0.028)
	_box(shell_root, Vector3(0, 0.534, 0), Vector3(1.436, 0.014, 0.720), _cf_bezel, 0.004)
	_box(shell_root, Vector3(0, 0.092, 0), Vector3(1.39, 0.084, 0.69), _cf_bezel, 0.016)
	_box(shell_root, Vector3(0, 1.958, 0), Vector3(1.46, 0.052, 0.72), _cf_bezel, 0.015)
	_box(shell_root, Vector3(0, 1.987, 0), Vector3(1.414, 0.026, 0.67), _cf_petrol, 0.009)
	for side: int in [-1, 1]:
		for end: int in [-1, 1]:
			var foot: Vector3 = Vector3(side * 0.589, 0, end * 0.26)
			_rod(shell_root, foot, foot + Vector3.UP * 0.027, 0.059, _cf_well)
			_rod(shell_root, foot + Vector3.UP * 0.025, foot + Vector3.UP * 0.057, 0.036, _cf_bezel)
			_box(shell_root, Vector3(side * 0.705, 1.036, end * 0.325), Vector3(0.05, 1.825, 0.07), _cf_bezel, 0.014)
		_build_side_panel(shell_root, side)
		# 灯箱两侧带深色金属防护笼的双色灯管，与下方前门护笼连贯衔接。
		var upper_rail: Vector3 = Vector3(side * 0.698, 1.808, 0.458)
		_box(shell_root, upper_rail, Vector3(0.044, 0.308, 0.168), _cf_bezel, 0.009)
		_box(shell_root, upper_rail + Vector3(0, 0, 0.084), Vector3(0.024, 0.268, 0.014), _cf_well, 0.003)
		_rod(shell_root, upper_rail + Vector3(0, -0.128, 0.091), upper_rail + Vector3(0, 0.128, 0.091),
				0.0085, _pt_tubes[side])
		_box(shell_root, upper_rail + Vector3(0, 0, 0.094), Vector3(0.028, 0.262, 0.014), _glass, 0.005)
		# 防爆护笼竖条与横向箍环
		for gx: float in [-0.011, 0.011]:
			_box(shell_root, upper_rail + Vector3(gx, 0.0, 0.100), Vector3(0.0036, 0.266, 0.0045), _cf_bezel, 0.001)
		for hy: float in [-0.082, 0.0, 0.082]:
			_box(shell_root, upper_rail + Vector3(0.0, hy, 0.101), Vector3(0.032, 0.0055, 0.006), _cf_bezel, 0.001)
		for y_off: float in [-0.136, 0.136]:
			_box(shell_root, upper_rail + Vector3(0, y_off, 0.091), Vector3(0.044, 0.026, 0.024), _cf_steel, 0.004)
			_cross_screw(shell_root, upper_rail + Vector3(0, y_off, 0.104), 0.0065)

	_box(shell_root, Vector3(0, 1.29, 0.366), Vector3(1.337, 1.385, 0.038), _cf_well, 0.014)
	_marquee(shell_root)
	_lower_panel(shell_root)


func _build_side_panel(shell_root: Node3D, side: int) -> void:
	var door: Node3D = _mount(shell_root, "ServiceLeft" if side < 0 else "ServiceRight", Vector3(side * 0.715, 1.0, 0.0))
	door.rotation.y = side * PI / 2
	# 检修门金属压边与凹缝
	_rim(door, Vector3(0, 0, 0.003), Vector3(0.54, 1.48, 0.007), 0.011, _cf_well)
	_rim(door, Vector3(0, 0, 0.006), Vector3(0.515, 1.45, 0.006), 0.012, _cf_bezel)
	for sx: float in [-0.24, 0.24]:
		for sy: float in [-0.68, 0.0, 0.68]:
			_cross_screw(door, Vector3(sx, sy, 0.009), 0.006)
	# 侧面检修锁芯（拉丝钢座圈 + 做旧黄铜锁芯接触件）
	_rod(door, Vector3(0.185, 0.02, 0.0), Vector3(0.185, 0.02, 0.014), 0.029, _cf_steel)
	_rod(door, Vector3(0.185, 0.02, 0.012), Vector3(0.185, 0.02, 0.021), 0.019, _cf_brass)
	_box(door, Vector3(0.185, 0.02, 0.022), Vector3(0.0045, 0.022, 0.003), _cf_well, 0)
	# 上下两组精细百叶散热孔
	_louver_panel(door, Vector3(0.0, 0.44, 0.007), Vector2(0.39, 0.26), 7)
	_louver_panel(door, Vector3(0.0, -0.46, 0.007), Vector2(0.39, 0.28), 8)
	# 机身侧面铆接金属铭牌（型号与电气规格）
	var plate_pos: Vector3 = Vector3(-0.04, 0.08, 0.009)
	_box(door, plate_pos, Vector3(0.272, 0.138, 0.006), _cf_steel, 0.002)
	var is_right_plate: bool = side > 0
	var plate_mat: StandardMaterial3D = _bake_plate_material(
		func() -> Control: return _SpecPlate.new(is_right_plate),
		Vector2i(512, 256),
		false,
		1
	)
	_mesh(door, plate_pos + Vector3(0, 0, 0.0042), _geo.quad(Vector2(0.256, 0.124)), plate_mat)
	for rx: float in [-0.121, 0.121]:
		for ry: float in [-0.055, 0.055]:
			var rivet: MeshInstance3D = _mesh(door, plate_pos + Vector3(rx, ry, 0.0038), _geo.dome(0.0045, 0.003, 12, 4), _cf_steel)
			rivet.rotation.x = PI * 0.5


func _louver_panel(parent: Node3D, center: Vector3, size: Vector2, count: int) -> void:
	_box(parent, center, Vector3(size.x, size.y, 0.006), _cf_well, 0.002)
	_rim(parent, center + Vector3(0, 0, 0.005), Vector3(size.x + 0.022, size.y + 0.022, 0.012), 0.013, _cf_bezel)
	var slat_w: float = size.x - 0.026
	var usable_h: float = size.y - 0.036
	var step: float = usable_h / float(maxi(1, count - 1)) if count > 1 else 0.0
	var start_y: float = center.y - usable_h * 0.5
	for i: int in range(count):
		var slat: MeshInstance3D = _box(parent, Vector3(center.x, start_y + i * step, center.z + 0.010),
				Vector3(slat_w, 0.013, 0.018), _cf_panel, 0.002)
		slat.rotation.x = 0.56
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			_cross_screw(parent, center + Vector3(sx * (size.x * 0.5 + 0.004), sy * (size.y * 0.5 + 0.004), 0.011), 0.005)


func _marquee(shell_root: Node3D) -> void:
	var marquee: Node3D = _mount(shell_root, "Marquee", Vector3(0, 1.816, 0.455))
	# 1) 深腔石油蓝灯箱与柜门齐平
	_box(marquee, Vector3(0, 0, -0.028), Vector3(1.372, 0.304, 0.146), _cf_petrol, 0.014)
	_box(marquee, Vector3(0, 0, 0.040), Vector3(1.336, 0.264, 0.014), _cf_well, 0.003)

	# 2) 深炭折弯金属遮光檐口（去嘉年华亮金边，改以枪灰钢细折线）
	var canopy: MeshInstance3D = _mesh(marquee, Vector3(0, 0.165, 0.048),
			_geo.visor(1.448, 0.038, 0.194, 0.016, 0.016), _cf_bezel)
	canopy.name = "MarqueeCanopy"
	_box(marquee, Vector3(0, 0.141, 0.142), Vector3(1.412, 0.007, 0.010), _cf_steel, 0.002)
	_box(marquee, Vector3(0, 0.133, 0.128), Vector3(1.372, 0.006, 0.014), _cf_bezel, 0.002)

	# 3) 上世纪大头电脑石油蓝厚外框与深炭仪表凹框
	_rim(marquee, Vector3(0, 0, 0.068), Vector3(1.376, 0.304, 0.062), 0.026, _cf_petrol)
	_rim(marquee, Vector3(0, 0, 0.088), Vector3(1.340, 0.268, 0.022), 0.011, _cf_bezel)

	# 灯箱保留旧压边。右下角损坏处用另一块折弯钢片重新固定。
	var edges: Detail = Detail.new()
	for side: int in [-1, 1]:
		edges.block(Vector3(0, side * 127, 100), Vector3(1306, 9, 8), _cf_chrome, 2)
		for end: int in [-1, 1]:
			var patch: bool = side > 0 and end < 0
			var width: int = 161 if patch else 65
			var color: Material = _cf_steel if patch else _cf_bezel
			edges.block(Vector3(side * (683 - width * 0.5), end * 124, 106), Vector3(width, 44, 13), color, 4)
			edges.block(Vector3(side * 663, end * 82, 105), Vector3(40, 81, 12), color, 4)
			edges.screw(Vector3(side * 656, end * 122, 114), 9, _cf_brass, _cf_well)
			edges.screw(Vector3(side * 663, end * 60, 112), 7, _cf_chrome, _cf_well)
			if patch:
				edges.screw(Vector3(544, -124, 114), 8, _cf_bezel, _cf_well)
				for k: int in range(5):
					edges.block(Vector3(566 + k * 16, -124, 113), Vector3(8, 29, 2), _cf_well, 0, Basis(Vector3.BACK, -0.4))
	edges.finish(marquee, "MarqueeClips")

	# 4) 一次性烘焙票根灯片
	var art_mat: StandardMaterial3D = _bake_plate_material(
		func() -> Control: return _MarqueePlate.new(),
		Vector2i(1536, 320),
		true,
		0
	)
	art_mat.roughness = 0.64
	art_mat.metallic_specular = 0.12
	var artwork: MeshInstance3D = _mesh(marquee, Vector3(0, 0, 0.049), _geo.quad(Vector2(1.304, 0.236)), art_mat)
	artwork.name = "MarqueeArtwork"

	# 5) 顶部额眉 6 枚克制工业指示灯（替代原上下 18 颗嘉年华灯泡）+ 底部双色灯带
	var bulb_cup: Mesh = _geo.cylinder(0.0064, 0.0065)
	var bulb_dome: Mesh = _geo.dome(0.0046, 0.0045, 12, 4)
	for i: int in range(6):
		var bx: float = lerpf(-0.520, 0.520, float(i) / 5.0)
		var pos: Vector3 = Vector3(bx, 0.141, 0.098)
		var cup: MeshInstance3D = _mesh(marquee, pos, bulb_cup, _cf_bezel)
		cup.rotation.x = PI * 0.5
		var dome_m: MeshInstance3D = _mesh(marquee, pos + Vector3(0, 0, 0.003), bulb_dome, _pt_ivory_lamp)
		dome_m.rotation.x = PI * 0.5
	for side: int in [-1, 1]:
		var hue: Color = RoomNeon.hue(GameModeRegistry.MODE_PULL_TAB, side)
		_box(marquee, Vector3(side * 0.323, -0.155, 0.094), Vector3(0.644, 0.007, 0.011), _pt_tubes[side], 0.002)
		_halo(marquee, Vector3(side * 0.323, -0.155, 0.104), Vector2(0.78, 0.075), Color(hue, 0.42))

	# 6) 前方带微弱高光斜纹的透明亚克力罩（与背光画板拉开真实景深）
	var lens: MeshInstance3D = _mesh(marquee, Vector3(0, 0, 0.083), _geo.quad(Vector2(1.312, 0.244)), _marquee_lens)
	lens.name = "MarqueeAcrylicLens"


func _lower_panel(shell_root: Node3D) -> void:
	# 前部底脚防踢板与底部百叶散热进风口（复古灰绿铁皮底座）
	var kick: Node3D = _mount(shell_root, "BaseKickplate", Vector3(0, 0.094, 0.448))
	_box(kick, Vector3.ZERO, Vector3(1.36, 0.088, 0.205), _cf_bezel, 0.012)
	_box(kick, Vector3(0, 0.0, 0.103), Vector3(1.34, 0.076, 0.008), _cf_sage, 0.003)
	_box(kick, Vector3(0, 0.038, 0.106), Vector3(1.348, 0.007, 0.010), _cf_steel, 0.002)
	_box(kick, Vector3(0, -0.036, 0.106), Vector3(1.348, 0.007, 0.010), _cf_bezel, 0.002)
	# 底部居中百叶散热口
	_box(kick, Vector3(0, 0.0, 0.106), Vector3(0.84, 0.052, 0.006), _cf_well, 0.002)
	for i: int in range(3):
		var slat: MeshInstance3D = _box(kick, Vector3(0, -0.016 + i * 0.016, 0.110),
				Vector3(0.81, 0.007, 0.012), _cf_panel, 0.001)
		slat.rotation.x = 0.52
	for sx: float in [-0.62, -0.45, 0.45, 0.62]:
		_cross_screw(kick, Vector3(sx, 0.0, 0.108), 0.0055)


func _build_table() -> void:
	var collider: CollisionShape3D = $TearTableRoot/TableBody/CollisionShape3D
	var top: BoxShape3D = collider.shape as BoxShape3D
	var wood: StandardMaterial3D = _finish("774532", 0.68)
	_surfaces.apply(wood, &"walnut", 0.23)
	Wear.weather(wood, &"wood")
	_box(_table, collider.position + Vector3.DOWN * 0.004, top.size, wood, 0.017)
	var felt: StandardMaterial3D = _finish("263a3e", 0.97)
	felt.metallic_specular = 0.18
	_surfaces.apply(felt, &"felt", 0.21)
	Wear.weather(felt, &"felt")
	# 贴图承载角饰与针脚，桌垫整个上平面和碰撞顶面均为 y = 0。
	var mat_surface: MeshInstance3D = _mesh(_table, Vector3(0, 0, 0.025), _geo.plane(Vector2(1.04, 0.68)), felt)
	mat_surface.name = "Felt"
	for side: int in [-1, 1]:
		_box(_table, Vector3(side * 0.524, -0.0025, 0.025), Vector3(0.008, 0.005, 0.68), _ink, 0.002)
		_box(_table, Vector3(0, -0.0025, 0.025 + side * 0.344), Vector3(1.056, 0.005, 0.008), _ink, 0.002)
		_box(_table, Vector3(0, -0.044, side * 0.48), Vector3(1.4, 0.015, 0.008), _brass)
		_box(_table, Vector3(side * 0.77, -0.044, 0), Vector3(0.008, 0.015, 0.826), _brass)
		_box(_table, Vector3(0, -0.136, side * 0.362), Vector3(1.31, 0.106, 0.048), _steel)
		_box(_table, Vector3(side * 0.655, -0.106, 0), Vector3(0.064, 0.072, 0.751), _steel)
		_box(_table, Vector3(side * 0.655, -0.764, 0), Vector3(0.069, 0.067, 0.764), _steel, 0.009)
		for end: int in [-1, 1]:
			var x: float = 0.655 * side
			var z: float = 0.362 * end
			var corner: Vector3 = Vector3(side * 0.729, -0.041, end * 0.442)
			_box(_table, corner, Vector3(0.098, 0.082, 0.092), _brass, 0.012)
			_screw(_table, Vector3(corner.x, 0, corner.z), 0.009, Vector3.UP)
			_box(_table, Vector3(x, -0.453, z), Vector3(0.072, 0.74, 0.072), _steel, 0.008)
			_box(_table, Vector3(x, -0.84, z), Vector3(0.09, 0.04, 0.09), _ink)
			_box(_table, Vector3(x, -0.299, end * 0.205), Vector3(0.046, 0.489, 0.046), _steel).rotation.x = -end * 0.68
	_box(_table, Vector3(0, -0.623, -0.362), Vector3(1.27, 0.05, 0.05), _steel)
	_desk_lamp()
	# 黄铜包边的小碟改造为废票保底回收碗，最左侧在 x = 0.546，完全位于桌垫外。
	var pity_bowl: PityBowlScript = PityBowlScript.new()
	pity_bowl.name = "PityBowl"
	pity_bowl.position = PityBowlScript.DEFAULT_BOWL_POS
	pity_bowl.set_base_materials(_steel, _brass)
	_table.add_child(pity_bowl)

	# 常驻 3D 连输加奖保险单（位于回收碗前方胡桃木桌沿，不遮挡绿绒与回收碗，双模式均清晰可见）
	var policy_prop: ColdStreakPolicyPropScript = ColdStreakPolicyPropScript.new()
	policy_prop.name = "ColdStreakPolicyProp"
	policy_prop.position = ColdStreakPolicyPropScript.DEFAULT_TABLE_POS
	policy_prop.rotation.y = ColdStreakPolicyPropScript.DEFAULT_TABLE_ROT_Y
	policy_prop.scale = Vector3.ONE * ColdStreakPolicyPropScript.DEFAULT_TABLE_SCALE
	_table.add_child(policy_prop)


func _build_table_bay() -> void:
	# 左槽动态桌面玩法模块容器：胡桃木桌体、台灯与 PityBowl 常驻不动，具体玩法控制器挂载在 TableBay 内支持热切换。
	_table_bay = _mount(_table, "TableBay", Vector3.ZERO)
	_active_table_container = _mount(_table_bay, "ActiveTableModule", Vector3.ZERO)

	var pull_tab_table: PullTabTableModule = PullTabTableModuleScript.new()
	pull_tab_table.name = "PullTabTableModule"
	var pull_cfg: GameModeConfig = GameModeRegistry.get_mode(GameModeRegistry.MODE_PULL_TAB)
	pull_tab_table.configure_mode(pull_cfg)
	_active_table_container.add_child(pull_tab_table)
	_build_tear_desk(pull_tab_table)

	var tc: Node3D = _table.get_node_or_null("TicketController") as Node3D
	if tc != null:
		var tc_xform: Transform3D = tc.transform
		tc.reparent(pull_tab_table, false)
		tc.transform = tc_xform
	var tp: Node3D = _table.get_node_or_null("TrashPile") as Node3D
	if tp != null:
		var tp_xform: Transform3D = tp.transform
		tp.reparent(pull_tab_table, false)
		tp.transform = tp_xform

	pull_tab_table.bind_components(tc, tp)
	pull_tab_table.is_mode_active = true
	_table_modules_by_mode[GameModeRegistry.MODE_PULL_TAB] = pull_tab_table
	_active_table_module = pull_tab_table


func _build_tear_desk(parent: Node3D) -> void:
	var d: Detail = Detail.new()
	var bronze: Material = _brass
	var leather: StandardMaterial3D = _finish("45202a", 0.68)
	_surfaces.apply(leather, &"slot_leather", 0.3)
	Wear.weather(leather, &"leather")
	# 软垫、穿线和压边都留在纸张交互区域外。
	d.rim(Vector3(0, -1, 25), Vector2(1062, 702), 6, 6, 16, bronze, Detail.TOP)
	d.block(Vector3(0, 0, 417), Vector3(1040, 12, 79), _ink, 6)
	d.block(Vector3(0, 6, 417), Vector3(1028, 22, 73), leather, 10)
	Wear.mend(d, Vector3(-311, 17.7, 417), 73, _polymer, _brass, _rubber_mat)
	for s: int in [-1, 1]:
		d.block(Vector3(s * 506, 10, 417), Vector3(21, 18, 75), bronze, 5)
		d.screw(Vector3(s * 506, 20, 417), 6, _chrome, _ink, Detail.TOP)
		d.block(Vector3(s * 536, -2, 25), Vector3(3, 3, 674), _brass)
		var rail_light: StandardMaterial3D = RoomNeon.tube(GameModeRegistry.MODE_PULL_TAB, s, 0.84)
		for z: int in [-154, 204]:
			d.block(Vector3(s * 536, 1, z), Vector3(9, 6, 227), _cf_bezel, 2)
			d.block(Vector3(s * 536, 4, z), Vector3(3.4, 2, 211), rail_light, 0.7)
			for j: int in [-1, 1]:
				d.block(Vector3(s * 536, 4, z + j * 87), Vector3(11, 4, 7), bronze, 1)
		for j: int in range(74):
			d.block(Vector3(-475 + j * 13, 17.2, 417 + s * 24), Vector3(7, 0.7, 1.5), _brass)
		for end: int in [-1, 1]:
			d.rim(Vector3(s * 729, 0, end * 442), Vector2(80, 76), 4, 3, 12, bronze, Detail.TOP)
			d.ring(Vector3(s * 729, 1, end * 442), 17, 11, 3, _steel, Basis.IDENTITY)
	# 左侧窄槽收纳备用纸卷和铅笔，避开灯座、票堆和废票落点。
	d.block(Vector3(-644, -1, 52), Vector3(131, 11, 317), _ink, 5)
	d.rim(Vector3(-644, 6, 52), Vector2(132, 318), 7, 14, 17, bronze, Detail.TOP)
	d.block(Vector3(-644, 8, -3), Vector3(125, 12, 7), _brass, 2)
	var paper: StandardMaterial3D = _finish("ecd9ab", 0.89)
	var wood: StandardMaterial3D = _finish("c67e46", 0.66)
	_surfaces.apply(paper, &"velvet_pad", 0.06)
	_surfaces.apply(wood, &"walnut", 0.2)
	Wear.weather(wood, &"wood")
	d.block(Vector3(-644, 4, 99), Vector3(116, 3, 194), leather, 1.4)
	for s: int in [-1, 1]:
		for z: int in [43, 154]:
			d.block(Vector3(-644 + 18 * s, 8, z), Vector3(28, 5, 9), _brass, 1)
	for j: int in range(2):
		var p: Vector3 = Vector3(-667 + j * 45, 7, -55)
		var h: float = 43 if j == 0 else 34
		d.ring(p + Vector3.UP * h * 0.5, 21, 9, h, paper, Basis.IDENTITY)
		d.ring(p + Vector3.UP * h * 0.5, 9, 7, h + 1, wood, Basis.IDENTITY)
		d.ring(p + Vector3.UP * 13, 21.6, 20, 10, leather if j == 0 else _steel, Basis.IDENTITY)
		for k: int in range(3):
			d.ring(p + Vector3.UP * (h + 0.1), 12 + 3 * k, 11.5 + 3 * k, 0.3, wood, Basis.IDENTITY)
	for s: int in [-1, 1]:
		var x: float = -644 + s * 18
		d.disc(Vector3(x, 17, 103), 7, 147, _ink if s < 0 else wood)
		d.disc(Vector3(x, 17, 170), 8, 13, _brass)
		d.disc(Vector3(x, 17, 182), 7, 11, leather)
		for k: int in range(4):
			d.disc(Vector3(x, 17, 164 + k * 4), 8.3, 1.5, _chrome)
		d.block(Vector3(x, 24, 90), Vector3(2, 1, 105), _brass)
		d.append(_geo.lathe(PackedVector2Array([Vector2(0, -0.012), Vector2(0.007, 0.01)]), 12),
				Vector3(x, 17, 20), paper, Detail.FRONT)
		d.disc(Vector3(x, 17, 11), 1.6, 6, _ink)
	# 旧台灯的电源被并到桌沿，线夹和接线端子全部位于绿毡以外。
	d.block(Vector3(-300, 4, -392), Vector3(268, 18, 74), _steel, 5)
	d.block(Vector3(-300, 14, -392), Vector3(255, 7, 63), _cf_bezel, 2)
	for i: int in range(2):
		var z: int = -383 - i * 18
		d.cable(PackedVector3Array([
			Vector3(-604, 8, -363 - i * 12), Vector3(-577, 11, z - 17),
			Vector3(-523, 8, z - 23), Vector3(-472, 7, z - 6), Vector3(-425, 7, z)]),
			5.8, _rubber_mat if i == 0 else _finish("883128"))
		d.disc(Vector3(-422, 7, z), 8, 37, _brass, Detail.ACROSS)
		d.screw(Vector3(-410 + i * 220, 18, -392), 5, _chrome, _ink, Detail.TOP)
	d.block(Vector3(-523, 8, -415), Vector3(16, 20, 51), _steel, 3)
	d.block(Vector3(-300, 18, -392), Vector3(196, 4, 52), _cf_well, 1)
	d.rim(Vector3(-300, 20, -392), Vector2(197, 53), 3, 3, 6, _brass, Detail.TOP)
	d.finish(parent, "LeatherRestAndStationery").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _desk_lamp() -> void:
	var base: Node3D = _mount(_table, "DeskLamp", Vector3(-0.64, -0.004, -0.309))
	var fittings: Detail = Detail.new()
	for y: int in [66, 79, 101, 116, 473, 487]:
		fittings.disc(Vector3(0, y, 0), 31 if y < 100 else 19, 6, Detail.bronze(), Basis.IDENTITY)
	fittings.ring(Vector3(0, 33, 0), 96, 90, 7, Detail.bronze(), Basis.IDENTITY)
	for j: int in range(12):
		var axis: Basis = Basis(Vector3.UP, j * TAU / 12.0)
		fittings.screw(axis.x * 85 + Vector3.UP * 40, 4, _brass, _ink, Detail.TOP)
	fittings.ring(Vector3(0, 550, 43), 34, 23, 10, Detail.bronze())
	fittings.finish(base, "LampCollars")
	_turn(base, Vector3.ZERO, [Vector2.ZERO, Vector2(0.099, 0), Vector2(0.107, 0.004),
		Vector2(0.109, 0.012), Vector2(0.106, 0.018), Vector2(0.096, 0.022),
		Vector2(0.096, 0.029), Vector2(0.087, 0.039), Vector2(0.063, 0.049),
		Vector2(0.036, 0.052), Vector2(0.028, 0.062), Vector2(0, 0.062)], _steel, 48)
	_rod(base, Vector3(0, 0.019, 0), Vector3(0, 0.024, 0), 0.101, _brass)
	_rod(base, Vector3(0, 0.055, 0), Vector3(0, 0.098, 0), 0.029, _brass)
	_rod(base, Vector3(0, 0.088, 0), Vector3(0, 0.103, 0), 0.023, _ink)
	_rod(base, Vector3(0.049, 0.04, 0.042), Vector3(0.049, 0.055, 0.042), 0.015, _brass)
	_rod(base, Vector3(0.049, 0.052, 0.042), Vector3(0.059, 0.078, 0.042), 0.006, _ink)
	var cord: Curve3D = Curve3D.new()
	cord.bake_interval = 0.018
	cord.add_point(Vector3(0, 0.013, -0.09))
	cord.add_point(Vector3(0.08, 0.007, -0.163), Vector3(-0.043, 0, 0.024), Vector3(0.04, 0, -0.023))
	cord.add_point(Vector3(0.095, -0.22, -0.23), Vector3(0, 0.12, 0))
	_mesh(base, Vector3.ZERO, _geo.tube(cord.get_baked_points(), 0.005), _ink)
	_rod(base, Vector3(0, 0.1, 0), Vector3(0, 0.554, 0), 0.013, _brass)
	_rod(base, Vector3(0, 0.495, 0), Vector3(0, 0.535, 0), 0.022, _steel)
	_rod(base, Vector3(0, 0.55, -0.029), Vector3(0, 0.55, 0.029), 0.038, _steel)
	_turn(base, Vector3(0, 0.55, 0.027), [Vector2(0.02, 0), Vector2(0.026, 0.007),
		Vector2(0.025, 0.016), Vector2(0.017, 0.021), Vector2(0, 0.021)], _brass).rotation.x = PI / 2
	_screw(base, Vector3(0, 0.55, 0.048))
	var neck: Curve3D = Curve3D.new()
	neck.bake_interval = 0.012
	neck.add_point(Vector3(0, 0.55, 0), Vector3.ZERO, Vector3(0.046, 0.121, 0))
	neck.add_point(Vector3(0.224, 0.716, 0), Vector3(-0.08, 0, 0), Vector3(0.091, 0, 0))
	neck.add_point(Vector3(0.337, 0.669, 0), Vector3(0, 0.048, 0))
	_mesh(base, Vector3.ZERO, _geo.tube(neck.get_baked_points(), 0.012), _brass)
	var shade: Node3D = _mount(base, "BellShade", Vector3(0.337, 0.498, 0))
	_turn(shade, Vector3.ZERO, [Vector2(0.15, 0), Vector2(0.15, 0.009), Vector2(0.143, 0.016),
		Vector2(0.132, 0.021), Vector2(0.117, 0.041), Vector2(0.103, 0.074),
		Vector2(0.087, 0.105), Vector2(0.071, 0.121), Vector2(0.052, 0.13), Vector2(0, 0.132)], _steel, 48)
	_turn(shade, Vector3.ZERO, [Vector2(0, 0.12), Vector2(0.051, 0.12), Vector2(0.079, 0.099),
		Vector2(0.097, 0.068), Vector2(0.113, 0.033), Vector2(0.142, 0)], _ivory, 48)
	_turn(shade, Vector3.ZERO, [Vector2(0.141, 0.003), Vector2(0.143, -0.006), Vector2(0.15, -0.008),
		Vector2(0.155, -0.003), Vector2(0.155, 0.005), Vector2(0.15, 0.011)], _brass, 48)
	_rod(shade, Vector3(0, 0.125, 0), Vector3(0, 0.157, 0), 0.047, _ink)
	_rod(shade, Vector3(0, 0.156, 0), Vector3(0, 0.174, 0), 0.05, _brass)
	for i: int in range(12):
		var angle: float = TAU * i / 12.0
		var pos: Vector3 = Vector3(sin(angle) * 0.048, 0.144, cos(angle) * 0.048)
		_box(shade, pos, Vector3(0.015, 0.025, 0.006), _steel).rotation.y = angle
	_rod(shade, Vector3(0, 0.052, 0), Vector3(0, 0.123, 0), 0.029, _brass)
	_desk_bulb_mat = _lit("ffd18a", 1.18)
	_turn(shade, Vector3.ZERO, [Vector2(0, -0.035), Vector2(0.026, -0.029),
		Vector2(0.04, -0.012), Vector2(0.043, 0.008), Vector2(0.037, 0.028),
		Vector2(0.021, 0.048), Vector2(0.021, 0.058), Vector2(0, 0.058)], _desk_bulb_mat)
	var lamp: SpotLight3D = SpotLight3D.new()
	_table.add_child(lamp)
	lamp.position = Vector3(-0.3, 0.45, -0.319)
	lamp.look_at(_table.global_position)
	lamp.light_color = Color("ffbd79")
	lamp.light_energy = 1.7
	lamp.spot_range = 1.65
	lamp.spot_angle = 57.0
	lamp.spot_angle_attenuation = 0.85
	lamp.shadow_enabled = true
	_desk_spot_light = lamp
	_desk_fill_light = _create_light(_table, Vector3(-0.3, 0.45, -0.31), Color("ffac5c"), 0.55, 0.83)


func _build_cashout() -> void:
	# 保留兑奖终端既有暗青绿机身与薄荷绿灯光配色；底座金库升级为复古灰绿装甲铁皮，收束嘉年华灯泡与多余亮金边。
	var enamel: StandardMaterial3D = Aged.serviced_metal(&"petrol", 2.14, Color("c9ffd7"))

	# 1) 底部防踢板与保险柜底座（深炭框 + 复古灰绿装甲铁皮 + 六角螺栓）
	_box(_tray, Vector3(0, -0.86, -0.005), Vector3(1.16, 0.08, 0.805), _cf_well, 0.010)
	_box(_tray, Vector3(0, -0.86, 0.402), Vector3(1.18, 0.074, 0.012), _cf_bezel, 0.003)
	_box(_tray, Vector3(0, -0.824, 0.407), Vector3(1.19, 0.008, 0.012), _cf_steel, 0.002)
	_box(_tray, Vector3(0, -0.893, 0.407), Vector3(1.19, 0.008, 0.012), _cf_bezel, 0.002)
	_box(_tray, Vector3(0, -0.86, 0.407), Vector3(0.56, 0.038, 0.005), _cf_well, 0.001)
	for slat_i: int in range(2):
		var kick_slat: MeshInstance3D = _box(_tray, Vector3(0, -0.869 + slat_i * 0.018, 0.410),
				Vector3(0.54, 0.007, 0.011), _cf_steel, 0.001)
		kick_slat.rotation.x = 0.48
	for kx: float in [-0.52, -0.35, 0.35, 0.52]:
		_hex_bolt(_tray, Vector3(kx, -0.86, 0.409), 0.006)

	# 2) 双门装甲保险柜体（复古灰绿铁皮装甲壳，严格保持原外形包络 X∈[-0.61,0.61], Y∈[-0.831,-0.057], Z∈[-0.436,0.404]）
	_box(_tray, Vector3(0.0, -0.444, -0.406), Vector3(1.22, 0.774, 0.060), _cf_sage, 0.012)
	_box(_tray, Vector3(-0.586, -0.444, -0.016), Vector3(0.048, 0.774, 0.840), _cf_sage, 0.014)
	_box(_tray, Vector3(0.586, -0.444, -0.016), Vector3(0.048, 0.774, 0.840), _cf_sage, 0.014)
	_box(_tray, Vector3(0.0, -0.081, -0.016), Vector3(1.132, 0.048, 0.840), _cf_sage, 0.012)
	_box(_tray, Vector3(0.0, -0.807, -0.016), Vector3(1.132, 0.048, 0.840), _cf_sage, 0.012)
	# 前框贯通门洞压边（不阻挡柜内视线）
	_rim(_tray, Vector3(0.0, -0.448, 0.402), Vector3(1.202, 0.742, 0.022), 0.026, _cf_well)

	var grip: StandardMaterial3D = Aged.polished_contact(_cf_brass)
	var left_door_pivot: Node3D = _mount(_tray, "VaultDoorLeftPivot", Vector3(-0.594, -0.448, 0.422))
	var right_door_pivot: Node3D = _mount(_tray, "VaultDoorRightPivot", Vector3(0.594, -0.448, 0.422))

	for side: int in [-1, 1]:
		var pivot: Node3D = left_door_pivot if side < 0 else right_door_pivot
		var door_cx: float = -side * 0.298
		# 装甲门主体（灰绿钢板门面 + 深炭沉框 + 拉丝钢细框；做旧黄铜仅留给拉手/锁芯/铰链帽）
		var door_paint: StandardMaterial3D = _cf_sage.duplicate() as StandardMaterial3D
		door_paint.uv1_offset = Vector3(0.37, 0.57, 0.19) if side > 0 else Vector3.ZERO
		_box(pivot, Vector3(door_cx, 0.0, -0.007), Vector3(0.576, 0.708, 0.037), door_paint, 0.012)
		_rim(pivot, Vector3(door_cx, 0.0, 0.012), Vector3(0.518, 0.642, 0.009), 0.012, _cf_bezel)
		_rim(pivot, Vector3(door_cx, 0.0, 0.014), Vector3(0.494, 0.618, 0.005), 0.004, _cf_steel)
		_box(pivot, Vector3(door_cx, 0.0, -0.026), Vector3(0.520, 0.648, 0.008), _polymer, 0.003)
		# 内侧防撬锁栓由 VaultShop 随开锁动作装配和驱动。
		# 做旧黄铜拉手（接触件）+ 枪灰护座背板 + 六角紧固螺栓
		var handle_x: float = -side * 0.508
		_box(pivot, Vector3(handle_x, 0.188, 0.013), Vector3(0.044, 0.214, 0.007), _cf_steel, 0.002)
		for hy: float in [-0.166, -0.354]:
			_hex_bolt(pivot, Vector3(handle_x, hy + 0.448, 0.017), 0.0045)
		for y: float in [-0.19, -0.33]:
			_rod(pivot, Vector3(handle_x, y + 0.448, 0.014), Vector3(handle_x, y + 0.448, 0.050), 0.017, _cf_bezel)
			_rod(pivot, Vector3(handle_x, y + 0.448, 0.042), Vector3(handle_x, y + 0.448, 0.052), 0.019, _cf_steel)
		_rod(pivot, Vector3(handle_x, 0.103, 0.050), Vector3(handle_x, 0.273, 0.050), 0.012, grip)
		# 外侧加固重型门轴铰链（柜体侧耳板与轴套固定在 _tray，门侧耳板与铆钉随门旋转）
		for hinge_y: float in [-0.22, -0.66]:
			var hx: float = side * 0.594
			var local_hy: float = hinge_y + 0.448
			_box(pivot, Vector3(-side * 0.014, local_hy, 0.010), Vector3(0.026, 0.098, 0.008), _cf_bezel, 0.002)
			for ry: float in [-0.032, 0.032]:
				_rivet(pivot, Vector3(-side * 0.014, local_hy + ry, 0.015), 0.004, _cf_steel)
			_box(_tray, Vector3(hx + side * 0.004, hinge_y, 0.398), Vector3(0.010, 0.098, 0.036), _cf_bezel, 0.002)
			for k: int in range(-1, 2):
				var kn_mat: StandardMaterial3D = _cf_steel if k == 0 else _cf_bezel
				_rod(_tray, Vector3(hx, hinge_y + k * 0.030 - 0.013, 0.422),
						Vector3(hx, hinge_y + k * 0.030 + 0.013, 0.422), 0.0115, kn_mat)
			for cap_s: float in [-1.0, 1.0]:
				_rod(_tray, Vector3(hx, hinge_y + cap_s * 0.045, 0.422),
						Vector3(hx, hinge_y + cap_s * 0.052, 0.422), 0.0088, _cf_brass)

	# 门缝防撬压条挂在右门内缘，开门时随右门一起摆开不悬空
	_box(right_door_pivot, Vector3(-0.594, 0.0, 0.0), Vector3(0.014, 0.714, 0.024), _cf_well, 0.0)
	_box(right_door_pivot, Vector3(-0.587, 0.0, 0.013), Vector3(0.010, 0.704, 0.006), _cf_steel, 0.001)

	# 右门嵌入式电子密码锁 + 应急钥匙锁芯（挂于 VaultDoorRightPivot）
	var safe_lock: Node3D = _mount(right_door_pivot, "SafeKeypadLock", Vector3(-0.356, 0.186, 0.014))
	_box(safe_lock, Vector3(0, 0, 0.003), Vector3(0.146, 0.174, 0.012), _polymer, 0.005)
	_mesh(safe_lock, Vector3(0, 0, 0.008), _geo.beveled_frame(Vector2(0.142, 0.170), Vector2(0.118, 0.146), 0.010, 0.003), _cf_steel)
	_box(safe_lock, Vector3(0, 0.052, 0.009), Vector3(0.104, 0.020, 0.004), _cf_well, 0.001)
	_box(safe_lock, Vector3(-0.032, 0.052, 0.012), Vector3(0.008, 0.006, 0.003), _mint, 0.001)
	_box(safe_lock, Vector3(-0.016, 0.052, 0.012), Vector3(0.008, 0.006, 0.003), _amber, 0.001)
	_micro_label(safe_lock, Vector3(0.018, 0.052, 0.0125), "VAULT", 0.0105, Color("cfd9e8"))
	for row: int in range(3):
		for col: int in range(3):
			_box(safe_lock, Vector3((col - 1) * 0.028, 0.024 - row * 0.021, 0.011),
					Vector3(0.020, 0.014, 0.006), _cf_chrome, 0.002)
			_micro_label(safe_lock, Vector3((col - 1) * 0.028, 0.024 - row * 0.021, 0.0144),
					str(1 + row * 3 + col), 0.012, Color("e2daba"))
	# 下方机械钥匙锁芯
	_rod(safe_lock, Vector3(0, -0.048, 0.006), Vector3(0, -0.048, 0.016), 0.014, _cf_steel)
	_rod(safe_lock, Vector3(0, -0.048, 0.013), Vector3(0, -0.048, 0.020), 0.010, _cf_brass)
	_box(safe_lock, Vector3(0, -0.048, 0.021), Vector3(0.0032, 0.012, 0.002), _cf_well, 0.0)
	for sx: float in [-0.058, 0.058]:
		for sy: float in [-0.072, 0.072]:
			_cross_screw(safe_lock, Vector3(sx, sy, 0.012), 0.0038)

	# 左门重型机械转舌锁 + 保险柜双人管护标牌（挂于 VaultDoorLeftPivot）
	var left_lock: Node3D = _mount(left_door_pivot, "SafeCamLock", Vector3(0.356, 0.198, 0.014))
	_box(left_lock, Vector3(0, 0, 0.003), Vector3(0.088, 0.088, 0.010), _cf_bezel, 0.004)
	_mesh(left_lock, Vector3(0, 0, 0.007), _geo.beveled_frame(Vector2(0.082, 0.082), Vector2(0.058, 0.058), 0.008, 0.003), _cf_steel)
	_rod(left_lock, Vector3(0, 0, 0.006), Vector3(0, 0, 0.017), 0.017, _cf_steel)
	_rod(left_lock, Vector3(0, 0, 0.014), Vector3(0, 0, 0.022), 0.012, _cf_brass)
	_box(left_lock, Vector3(0, 0, 0.023), Vector3(0.0036, 0.015, 0.002), _cf_well, 0.0)
	for sx: float in [-0.032, 0.032]:
		_hex_bolt(left_lock, Vector3(sx, 0.032, 0.010), 0.0038)
		_hex_bolt(left_lock, Vector3(sx, -0.032, 0.010), 0.0038)
	_box(left_lock, Vector3(0, -0.078, 0.004), Vector3(0.146, 0.032, 0.006), _cf_well, 0.002)
	_rim(left_lock, Vector3(0, -0.078, 0.007), Vector3(0.148, 0.034, 0.004), 0.003, _cf_steel)
	_micro_label(left_lock, Vector3(0, -0.078, 0.009), "DUAL CUSTODY VAULT", 0.0105, Color("b8f0d8"))

	# 挂载柜内双层黑市商店（独立于静态合批）
	var vault_shop: VaultShopScript = VaultShopScript.new()
	vault_shop.name = "VaultShop"
	vault_shop.bind_door_pivots(left_door_pivot, right_door_pivot)
	_tray.add_child(vault_shop)

	# 3) 台面板与前缘枪灰金属饰条
	_box(_tray, Vector3(0, -0.03, 0), Vector3(1.29, 0.06, 0.93), _cf_bezel, 0.021)
	_box(_tray, Vector3(0, -0.029, 0.463), Vector3(1.26, 0.031, 0.018), _cf_steel, 0.009)
	_box(_tray, Vector3(0, -0.014, 0.466), Vector3(1.24, 0.005, 0.010), _cf_bezel, 0.001)
	for side: int in [-1, 1]:
		_box(_tray, Vector3(side * 0.625, -0.029, 0.462), Vector3(0.036, 0.036, 0.024), _cf_steel, 0.005)

	# 4) 兑奖终端主体
	_terminal(enamel)

	# 5) 兑奖托盘底板、防滑橡胶纹垫、端头倒角钢肋与法兰黄铜扶手
	_box(_tray, Vector3(0, 0.016, 0.134), Vector3(0.93, 0.032, 0.56), enamel, 0.013)
	# 托盘内防滑橡胶纹垫（顶面 y = 0.034，承托倒角钢肋与发光对位垫）
	_box(_tray, Vector3(0, 0.0328, 0.140), Vector3(0.856, 0.0024, 0.496), _rubber_mat, 0.001)
	# 托盘后挡斜坡（干净避让出钞口下倾托钞唇边）
	_box(_tray, Vector3(0, 0.044, -0.130), Vector3(0.895, 0.034, 0.042), _cf_bezel, 0.009).rotation.x = -0.28
	# 11 道端头倒角斜切钢肋（顶面 y = 0.0410，严格低于 CashoutTray GlowPad y = 0.0413，同型自动合批）
	var rib_mesh: Mesh = _geo.chamfered_bar(Vector3(0.015, 0.0072, 0.434), 0.016, 0.0028)
	var rib_cap_mesh: Mesh = _geo.box(Vector3(0.005, 0.0008, 0.394), 0.0)
	for i: int in range(-5, 6):
		var rx: float = i * 0.075
		_mesh(_tray, Vector3(rx, 0.0374, 0.139), rib_mesh, _cf_steel)
		if absi(i) >= 3:
			_mesh(_tray, Vector3(rx, 0.0411, 0.139), rib_cap_mesh, _cf_chrome)

	# 左右侧挡壁与带两端管夹和车削端盖的做旧黄铜扶手（接触件）
	var rail_finial: Mesh = _geo.dome(0.0152, 0.012, 16, 6)
	for side: int in [-1, 1]:
		var x: float = side * 0.46
		_box(_tray, Vector3(x, 0.07, 0.133), Vector3(0.043, 0.113, 0.567), _cf_bezel, 0.012).rotation.z = -side * 0.24
		_box(_tray, Vector3(side * 0.438, 0.068, 0.133), Vector3(0.006, 0.012, 0.530), _cf_steel, 0.002)
		_rod(_tray, Vector3(side * 0.473, 0.122, -0.148), Vector3(side * 0.473, 0.122, 0.424), 0.015, grip)
		var front_cap: MeshInstance3D = _mesh(_tray, Vector3(side * 0.473, 0.122, 0.424), rail_finial, _cf_brass)
		front_cap.rotation.x = PI * 0.5
		var rear_cap: MeshInstance3D = _mesh(_tray, Vector3(side * 0.473, 0.122, -0.148), rail_finial, _cf_brass)
		rear_cap.rotation.x = -PI * 0.5
		for z: float in [-0.120, 0.395]:
			_box(_tray, Vector3(side * 0.470, 0.100, z), Vector3(0.038, 0.008, 0.044), _cf_bezel, 0.002)
			_rod(_tray, Vector3(side * 0.472, 0.103, z), Vector3(side * 0.473, 0.119, z), 0.009, _cf_steel)
			_rod(_tray, Vector3(side * 0.473, 0.122, z - 0.014), Vector3(side * 0.473, 0.122, z + 0.014), 0.0205, _cf_bezel)
		# 前端护角夹块与螺栓
		_box(_tray, Vector3(side * 0.456, 0.059, 0.436), Vector3(0.068, 0.080, 0.048), _cf_bezel, 0.008)
		_hex_bolt(_tray, Vector3(side * 0.456, 0.061, 0.460), 0.0075)

	# 托盘前沿枪灰钢挡唇（高度严格 <= 0.105，完全不遮挡 CashoutPrompt，克制用金）
	_box(_tray, Vector3(0, 0.057, 0.43), Vector3(0.971, 0.088, 0.046), _cf_bezel, 0.016)
	_box(_tray, Vector3(0, 0.101, 0.43), Vector3(0.824, 0.008, 0.016), _rubber_mat, 0.002)
	_box(_tray, Vector3(0, 0.057, 0.453), Vector3(0.836, 0.024, 0.006), _cf_steel, 0.002)
	_box(_tray, Vector3(0, 0.057, 0.456), Vector3(0.820, 0.006, 0.003), _cf_chrome, 0.0)


func _build_terminal_trim(unit: Node3D) -> void:
	var d: Detail = Detail.new()
	# 移除原 24 颗嘉年华灯泡与繁复黄铜框，改为深炭/枪灰工业仪表框 + 带防护箍的薄荷绿冷阴极侧灯条
	d.rim(Vector3(0, 326, 62), Vector2(953, 174), 8, 10, 19, _cf_bezel)
	for side: int in [-1, 1]:
		d.block(Vector3(side * 485, 212, 19), Vector3(17, 376, 21), _cf_bezel, 5)
		d.block(Vector3(side * 485, 215, 31), Vector3(5, 300, 5), _mint, 2)
		# 防护卡箍：让两侧薄荷绿灯条呈现工业护笼质感
		for hy: int in [105, 160, 215, 270, 325]:
			d.block(Vector3(side * 485, hy, 34), Vector3(15, 5, 6), _cf_bezel, 1)
		for y: int in [56, 375]:
			d.block(Vector3(side * 485, y, 29), Vector3(29, 21, 19), _cf_steel, 4)
	d.finish(unit, "AuditPanel")
	for side: int in [-1, 1]:
		var x: float = side * 339.0
		d.block(Vector3(x, 41, 139), Vector3(153, 6, 408), _cf_well, 3)
		d.rim(Vector3(x, 45, 139), Vector2(154, 408), 6, 6, 15, _cf_bezel, Detail.TOP)
		for j: int in range(7):
			d.block(Vector3(x, 45, -23 + 54 * j), Vector3(123, 6, 40), _cf_steel, 3)
		d.disc(Vector3(side * 473, 122, 138), 17, 236, _cf_well)
		for end: int in [-1, 1]:
			d.ring(Vector3(side * 473, 122, 138 + end * 118), 19, 14, 8, _cf_bezel)
		d.ring(Vector3(side * 456, 60, 461), 24, 16, 7, _cf_steel)
		d.screw(Vector3(side * 456, 60, 465), 11, _cf_chrome, _cf_well)
	d.block(Vector3(0, 57, 460), Vector3(146, 47, 9), _cf_well, 4)
	for j: int in range(-1, 2):
		d.block(Vector3(38 * j, 57, 465), Vector3(11, 11, 4), _mint if j == 0 else _cf_steel, 1, Basis(Vector3.BACK, PI * 0.25))
	d.finish(_tray, "ReturnGuides")


func _terminal(enamel: StandardMaterial3D) -> void:
	var unit: Node3D = _mount(_tray, "Terminal", Vector3(0, 0, -0.183))
	_build_terminal_trim(unit)

	# 1) 烤漆深青钢终端机身 + 顶部斜切金属檐口 + 顶部散热百叶格栅
	_box(unit, Vector3(0, 0.215, -0.112), Vector3(0.99, 0.43, 0.224), enamel, 0.030)
	for side: int in [-1, 1]:
		_box(unit, Vector3(side * 0.486, 0.215, 0.004), Vector3(0.020, 0.414, 0.026), _steel, 0.005)
		_box(unit, Vector3(side * 0.494, 0.215, 0.014), Vector3(0.005, 0.402, 0.010), _chrome, 0.001)
	_box(unit, Vector3(0, 0.434, -0.106), Vector3(0.96, 0.032, 0.204), _steel, 0.012)
	var top_visor: MeshInstance3D = _mesh(unit, Vector3(0, 0.443, 0.018),
			_geo.visor(0.986, 0.026, 0.118, 0.008, 0.014), _steel)
	top_visor.name = "TerminalCrownVisor"
	_box(unit, Vector3(0, 0.430, 0.074), Vector3(0.946, 0.006, 0.008), _chrome, 0.001)
	_box(unit, Vector3(0, 0.424, 0.064), Vector3(0.930, 0.005, 0.012), _brass, 0.001)

	# 顶部散热百叶格栅与四角加固铆钉
	_box(unit, Vector3(0, 0.450, -0.115), Vector3(0.62, 0.005, 0.110), _ink, 0.001)
	for side: int in [-1, 1]:
		_box(unit, Vector3(0, 0.451, -0.115 + side * 0.058), Vector3(0.634, 0.006, 0.008), _chrome, 0.001)
		_box(unit, Vector3(side * 0.314, 0.451, -0.115), Vector3(0.008, 0.006, 0.116), _chrome, 0.001)
		for z_riv: float in [-0.182, -0.048]:
			_rivet(unit, Vector3(side * 0.445, 0.450, z_riv), 0.0045, _brass, Vector3.UP)
	for v_i: int in range(6):
		var vz: float = lerpf(-0.156, -0.074, float(v_i) / 5.0)
		var v_slat: MeshInstance3D = _box(unit, Vector3(0, 0.453, vz), Vector3(0.60, 0.004, 0.013), _steel, 0.001)
		v_slat.rotation.x = -0.32

	# 2) ZONE A：顶部多层背光玻璃标牌（CASH OUT / TICKET REDEMPTION TERMINAL）+ 右侧工业级指示灯组
	_mesh(unit, Vector3(0, 0.326, 0.034),
			_geo.beveled_frame(Vector2(0.962, 0.184), Vector2(0.906, 0.142), 0.066, 0.010), _steel)
	_mesh(unit, Vector3(0, 0.326, 0.056),
			_geo.beveled_frame(Vector2(0.922, 0.156), Vector2(0.896, 0.136), 0.022, 0.004), _chrome)
	_box(unit, Vector3(0, 0.326, 0.018), Vector3(0.902, 0.140, 0.018), _ink, 0.002)

	# 主标牌与右侧指示灯舱之间的不锈钢机加工立柱隔断
	_box(unit, Vector3(0.322, 0.326, 0.044), Vector3(0.018, 0.144, 0.046), _steel, 0.003)
	_box(unit, Vector3(0.322, 0.326, 0.066), Vector3(0.009, 0.142, 0.006), _chrome, 0.001)

	# 左侧主背光玻璃面板（保持原深青薄荷配色，框线改为枪灰钢，撤除四角繁复大黄铜片）
	_rim(unit, Vector3(-0.068, 0.326, 0.044), Vector3(0.764, 0.142, 0.016), 0.005, _cf_steel)
	var sign_mat: StandardMaterial3D = _bake_plate_material(
		func() -> Control: return _CashoutSignPlate.new(),
		Vector2i(1280, 240),
		true,
		0
	)
	sign_mat.roughness = 0.72
	sign_mat.metallic_specular = 0.12
	var sign_art: MeshInstance3D = _mesh(unit, Vector3(-0.068, 0.326, 0.036), _geo.quad(Vector2(0.754, 0.134)), sign_mat)
	sign_art.name = "CashoutSignArtwork"
	var sign_glass: MeshInstance3D = _mesh(unit, Vector3(-0.068, 0.326, 0.058), _geo.quad(Vector2(0.756, 0.136)), _cashout_lens)
	sign_glass.name = "CashoutSignGlass"

	# 右侧工业级指示灯组（上灯 READY 薄荷绿、下灯 PAYING 琥珀金；带车削灯座、保护环、玻璃圆顶罩与蚀刻微标签）
	_box(unit, Vector3(0.388, 0.326, 0.036), Vector3(0.114, 0.134, 0.014), _polymer, 0.003)
	_box(unit, Vector3(0.388, 0.326, 0.045), Vector3(0.098, 0.003, 0.004), _brass, 0.0)
	_ready_lamp_mat = _lit("55ffda", 1.35)
	_ready_lamp_mat.albedo_color = Color("184f44")
	_ready_lamp_mat.roughness = 0.18
	_paying_lamp_mat = _lit("ffad38", 0.22)
	_paying_lamp_mat.albedo_color = Color("523112")
	_paying_lamp_mat.roughness = 0.18
	var lamp_glass_cap: StandardMaterial3D = StandardMaterial3D.new()
	lamp_glass_cap.albedo_color = Color(0.88, 0.96, 1.0, 0.22)
	lamp_glass_cap.roughness = 0.06
	lamp_glass_cap.metallic_specular = 0.95
	lamp_glass_cap.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lamp_glass_cap.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var lamp_profile: PackedVector2Array = PackedVector2Array([
		Vector2(0.0185, 0.0), Vector2(0.0185, 0.006), Vector2(0.0160, 0.008),
		Vector2(0.0155, 0.015), Vector2(0.0132, 0.017), Vector2(0.0115, 0.013),
		Vector2(0.0115, 0.005)
	])
	var lamp_socket_mesh: Mesh = _geo.lathe(lamp_profile, 24)
	var lamp_specs: Array[Array] = [
		[0.364, "READY", _ready_lamp_mat, Color("84ffe3"), "ReadyPilotLamp"],
		[0.296, "PAYING", _paying_lamp_mat, Color("ffd27d"), "PayingPilotLamp"],
	]
	for spec: Array in lamp_specs:
		var ly: float = spec[0] as float
		var caption: String = spec[1] as String
		var core_mat: StandardMaterial3D = spec[2] as StandardMaterial3D
		var lbl_col: Color = spec[3] as Color
		var lamp_name: String = spec[4] as String
		# 金属灯座与保护环（车削金属护圈 + 黄铜压环）
		var bezel_ring: MeshInstance3D = _mesh(unit, Vector3(0.388, ly, 0.042), lamp_socket_mesh, _chrome)
		bezel_ring.rotation.x = PI * 0.5
		_rod(unit, Vector3(0.388, ly, 0.043), Vector3(0.388, ly, 0.049), 0.0172, _steel)
		_rod(unit, Vector3(0.388, ly, 0.049), Vector3(0.388, ly, 0.053), 0.0132, _brass)
		# 发光内芯圆顶 + 半透明反光玻璃外罩
		var jewel: MeshInstance3D = _mesh(unit, Vector3(0.388, ly, 0.050), _geo.dome(0.0102, 0.0095, 16, 6), core_mat)
		jewel.name = lamp_name
		jewel.rotation.x = PI * 0.5
		var cap_dome: MeshInstance3D = _mesh(unit, Vector3(0.388, ly, 0.050), _geo.dome(0.0118, 0.0120, 16, 6), lamp_glass_cap)
		cap_dome.rotation.x = PI * 0.5
		# 蚀刻微标签铭牌
		_box(unit, Vector3(0.388, ly - 0.025, 0.044), Vector3(0.078, 0.015, 0.004), _ink, 0.001)
		_rim(unit, Vector3(0.388, ly - 0.025, 0.046), Vector3(0.080, 0.017, 0.003), 0.0018, _brass)
		_micro_label(unit, Vector3(0.388, ly - 0.025, 0.0475), caption, 0.0105, lbl_col)
	# 下灯 PAYING 专属动态光晕（待兑奖/兑现脉冲时增强）
	var pay_grad: Gradient = Gradient.new()
	pay_grad.colors = PackedColorArray([Color(Color("ffad38"), 0.72), Color(Color("ffad38"), 0.0)])
	var pay_tex: GradientTexture2D = GradientTexture2D.new()
	pay_tex.gradient = pay_grad
	pay_tex.fill = GradientTexture2D.FILL_RADIAL
	pay_tex.fill_from = Vector2(0.5, 0.5)
	pay_tex.fill_to = Vector2(1.0, 0.5)
	_paying_halo_mat = StandardMaterial3D.new()
	_paying_halo_mat.albedo_texture = pay_tex
	_paying_halo_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.08)
	_paying_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paying_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_paying_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_paying_halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var pay_halo: MeshInstance3D = _mesh(unit, Vector3(0.388, 0.296, 0.064), _geo.quad(Vector2(0.095, 0.095)), _paying_halo_mat)
	pay_halo.name = "PayingLampHalo"

	# 上下分区横档压条
	_box(unit, Vector3(0, 0.228, 0.018), Vector3(0.966, 0.014, 0.042), _steel, 0.004)
	_box(unit, Vector3(0, 0.228, 0.039), Vector3(0.950, 0.005, 0.005), _chrome, 0.001)

	# 3) ZONE B：中控面板基底 + 居中 VFD 数码屏 + 装甲出钞口 + 左扫码/凭条模块 + 右金属键区/维护锁
	_box(unit, Vector3(0, 0.128, 0.006), Vector3(0.940, 0.182, 0.018), _polymer, 0.006)
	for side: int in [-1, 1]:
		_box(unit, Vector3(side * 0.256, 0.128, 0.018), Vector3(0.008, 0.178, 0.022), _chrome, 0.002)

	# B1) 居中嵌入式 VFD/LED 数码屏（精准对齐 WinningsDisplay @ unit (0, 0.108, 0.058)，完全无遮挡）
	_mesh(unit, Vector3(0, 0.112, 0.036),
			_geo.beveled_frame(Vector2(0.492, 0.088), Vector2(0.452, 0.068), 0.052, 0.008), _steel)
	_mesh(unit, Vector3(0, 0.112, 0.052),
			_geo.beveled_frame(Vector2(0.460, 0.074), Vector2(0.446, 0.064), 0.014, 0.003), _chrome)
	var vfd_back_mat: StandardMaterial3D = StandardMaterial3D.new()
	var vfd_tex: ImageTexture = _surfaces.vfd_backdrop(Vector2i(512, 128))
	vfd_back_mat.albedo_color = Color(0.12, 0.36, 0.24)
	vfd_back_mat.albedo_texture = vfd_tex
	vfd_back_mat.emission_enabled = true
	vfd_back_mat.emission = Color("#1e7d4b")
	vfd_back_mat.emission_texture = vfd_tex
	vfd_back_mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	vfd_back_mat.emission_energy_multiplier = 0.74
	vfd_back_mat.roughness = 0.48
	vfd_back_mat.metallic_specular = 0.15
	_mesh(unit, Vector3(0, 0.112, 0.044), _geo.quad(Vector2(0.448, 0.066)), vfd_back_mat)
	# VFD 内部顶部细薄荷绿导光条
	_box(unit, Vector3(0, 0.143, 0.047), Vector3(0.426, 0.0035, 0.005), _mint, 0.001)
	# VFD 前置微弱加色玻璃斜向反光层（不遮挡、不压暗 Label3D）
	var vfd_sheen: MeshInstance3D = _mesh(unit, Vector3(0, 0.112, 0.0615), _geo.quad(Vector2(0.448, 0.066)), _vfd_glass_sheen)
	vfd_sheen.name = "VfdGlassReflection"
	# VFD 顶部防眩光遮光罩（底前缘 y = 0.153，确保在相机俯视视线以上 6mm+ 零遮挡）
	var vfd_hood: MeshInstance3D = _mesh(unit, Vector3(0, 0.162, 0.062),
			_geo.visor(0.496, 0.012, 0.050, 0.003, 0.012), _steel)
	vfd_hood.name = "VfdGlareHood"
	_box(unit, Vector3(0, 0.159, 0.086), Vector3(0.468, 0.0035, 0.004), _chrome, 0.0)
	# VFD 上方留出一段哑光面板。
	_box(unit, Vector3(0, 0.195, 0.020), Vector3(0.484, 0.034, 0.022), _steel, 0.004)

	# B2) 下方装甲现金出钞口（金属防尘挡舌、加强筋、下倾不锈钢托钞唇边与 DISPENSE 标牌）
	_box(unit, Vector3(0, 0.065, 0.058), Vector3(0.462, 0.008, 0.038), _steel, 0.002)
	_box(unit, Vector3(0, 0.065, 0.077), Vector3(0.118, 0.008, 0.003), _ink, 0.001)
	_micro_label(unit, Vector3(0, 0.065, 0.0795), "DISPENSE", 0.0070, Color("b8ffe8"))
	_box(unit, Vector3(0, 0.049, 0.049), Vector3(0.408, 0.024, 0.026), _ink, 0.002)
	# 防尘装甲挡舌 + 竖向冲压加强筋 + 微弱出钞导引绿光缝
	var shutter: MeshInstance3D = _box(unit, Vector3(0, 0.051, 0.060), Vector3(0.394, 0.014, 0.004), _steel, 0.001)
	shutter.rotation.x = -0.22
	for rib_k: int in range(-1, 2):
		var s_rib: MeshInstance3D = _box(unit, Vector3(rib_k * 0.108, 0.051, 0.0625), Vector3(0.006, 0.012, 0.003), _chrome, 0.0)
		s_rib.rotation.x = -0.22
	_box(unit, Vector3(0, 0.0585, 0.062), Vector3(0.380, 0.0024, 0.003), _mint, 0.0)
	for side: int in [-1, 1]:
		_box(unit, Vector3(side * 0.218, 0.049, 0.060), Vector3(0.026, 0.034, 0.044), _steel, 0.004)
		_box(unit, Vector3(side * 0.218, 0.049, 0.082), Vector3(0.010, 0.024, 0.004), _brass, 0.001)
	# 下倾不锈钢托钞唇边（前端 z_unit = 0.114 -> z_tray = -0.069，距 GlowPad 有 5.4cm 余量）
	var cash_lip: MeshInstance3D = _box(unit, Vector3(0, 0.038, 0.088), Vector3(0.436, 0.008, 0.052), _chrome, 0.003)
	cash_lip.rotation.x = 0.15
	var cash_lip_trim: MeshInstance3D = _box(unit, Vector3(0, 0.0345, 0.112), Vector3(0.420, 0.004, 0.005), _brass, 0.001)
	cash_lip_trim.rotation.x = 0.15

	# B3) 左侧功能模块：票据光学扫码口（Ticket Scanner Bezel）+ 凭条打印口（Receipt Slit）
	_box(unit, Vector3(-0.364, 0.154, 0.024), Vector3(0.194, 0.114, 0.028), _polymer, 0.006)
	_mesh(unit, Vector3(-0.364, 0.154, 0.036),
			_geo.beveled_frame(Vector2(0.188, 0.108), Vector2(0.160, 0.080), 0.016, 0.004), _steel)
	_box(unit, Vector3(-0.364, 0.190, 0.040), Vector3(0.154, 0.015, 0.004), _ink, 0.001)
	_micro_label(unit, Vector3(-0.364, 0.190, 0.043), "TICKET SCANNER", 0.0102, Color("7cffdf"))
	# 扫码内凹黑腔 + 上下斜坡导票罩 + 红光激光扫描细缝与薄荷绿导引光条
	_box(unit, Vector3(-0.364, 0.145, 0.036), Vector3(0.146, 0.044, 0.014), _ink, 0.002)
	_mesh(unit, Vector3(-0.364, 0.169, 0.050), _geo.visor(0.158, 0.012, 0.034, 0.004, 0.006), _polymer)
	_mesh(unit, Vector3(-0.364, 0.120, 0.052), _geo.visor(0.158, 0.011, 0.038, 0.007, 0.006), _polymer)
	_box(unit, Vector3(-0.364, 0.145, 0.0435), Vector3(0.126, 0.0032, 0.003), _ruby, 0.0)
	_box(unit, Vector3(-0.364, 0.154, 0.0435), Vector3(0.132, 0.0024, 0.003), _mint, 0.0)
	_box(unit, Vector3(-0.364, 0.136, 0.0435), Vector3(0.132, 0.0024, 0.003), _mint, 0.0)
	# 入票导引发光箭头（1 组薄荷绿折线箭头贴合下导坡）
	for slope: int in [-1, 1]:
		var arrow_bar: MeshInstance3D = _box(unit, Vector3(-0.364 + slope * 0.0055, 0.1235, 0.062),
				Vector3(0.012, 0.0024, 0.003), _mint, 0.0)
		arrow_bar.rotation.z = -slope * 0.56
		arrow_bar.rotation.x = -0.18

	# 凭条打印口（Receipt Slit）
	_box(unit, Vector3(-0.364, 0.066, 0.024), Vector3(0.194, 0.044, 0.022), _steel, 0.005)
	_mesh(unit, Vector3(-0.364, 0.066, 0.034),
			_geo.beveled_frame(Vector2(0.178, 0.036), Vector2(0.148, 0.014), 0.014, 0.003), _chrome)
	_box(unit, Vector3(-0.364, 0.063, 0.034), Vector3(0.144, 0.011, 0.012), _ink, 0.001)
	_box(unit, Vector3(-0.364, 0.069, 0.042), Vector3(0.142, 0.003, 0.006), _chrome, 0.001)
	_micro_label(unit, Vector3(-0.376, 0.079, 0.0425), "RECEIPT", 0.0082, Color("e6d4a2"))
	_box(unit, Vector3(-0.304, 0.079, 0.042), Vector3(0.008, 0.004, 0.003), _mint, 0.001)

	# B4) 右侧功能模块：金融级金属实体装饰键区（EPP Keypad）+ 维护钥匙锁芯与审计口
	_box(unit, Vector3(0.364, 0.154, 0.024), Vector3(0.194, 0.114, 0.028), _steel, 0.006)
	_mesh(unit, Vector3(0.364, 0.154, 0.036),
			_geo.beveled_frame(Vector2(0.184, 0.104), Vector2(0.162, 0.084), 0.014, 0.004), _chrome)
	_box(unit, Vector3(0.364, 0.154, 0.034), Vector3(0.160, 0.082, 0.010), _ink, 0.002)
	_micro_label(unit, Vector3(0.364, 0.200, 0.044), "PIN / AUDIT", 0.0085, Color("dce4f2"))
	# 3×4 金属拉丝数字键（12 枚同型自动合批）
	var key_mesh: Mesh = _geo.box(Vector3(0.026, 0.014, 0.008), 0.002)
	for row: int in range(4):
		for col: int in range(3):
			var kx: float = 0.306 + col * 0.033
			var ky: float = 0.182 - row * 0.0195
			_mesh(unit, Vector3(kx, ky, 0.040), key_mesh, _steel)
			_micro_label(unit, Vector3(kx, ky, 0.045), "123456789*0#".substr(row * 3 + col, 1), 0.011, Color("94a4ac"))
	# 右列 3 枚功能色标实体键（取消红 / 清除琥珀 / 确认绿）
	var fn_mats: Array[StandardMaterial3D] = [
		_finish("653537", 0.36, 0.18),
		_finish("70532e", 0.36, 0.22),
		_finish("245047", 0.36, 0.18),
	]
	for fn_i: int in range(3):
		var fy: float = 0.178 - fn_i * 0.024
		_box(unit, Vector3(0.418, fy, 0.040), Vector3(0.032, 0.017, 0.008), fn_mats[fn_i], 0.002)

	# 维护钥匙锁芯与审计面板
	_box(unit, Vector3(0.364, 0.066, 0.024), Vector3(0.194, 0.044, 0.020), _steel, 0.005)
	_box(unit, Vector3(0.364, 0.066, 0.034), Vector3(0.178, 0.032, 0.004), _polymer, 0.002)
	# 梅花管状维护锁芯（镀铬座圈 + 黄铜锁芯 + 暗环锁孔 + 中心销）
	_rod(unit, Vector3(0.314, 0.066, 0.033), Vector3(0.314, 0.066, 0.042), 0.0135, _chrome)
	_rod(unit, Vector3(0.314, 0.066, 0.039), Vector3(0.314, 0.066, 0.046), 0.0098, _brass)
	_rod(unit, Vector3(0.314, 0.066, 0.045), Vector3(0.314, 0.066, 0.0475), 0.0058, _ink)
	_rod(unit, Vector3(0.314, 0.066, 0.046), Vector3(0.314, 0.066, 0.048), 0.0026, _chrome)
	_box(unit, Vector3(0.314, 0.072, 0.047), Vector3(0.002, 0.0036, 0.002), _ink, 0.0)
	# 维护审计盖板与微标签
	_box(unit, Vector3(0.398, 0.066, 0.038), Vector3(0.072, 0.024, 0.005), _ink, 0.001)
	_rim(unit, Vector3(0.398, 0.066, 0.040), Vector3(0.074, 0.026, 0.003), 0.002, _brass)
	_micro_label(unit, Vector3(0.392, 0.066, 0.0415), "SERVICE", 0.0085, Color("ebd59e"))
	_box(unit, Vector3(0.425, 0.066, 0.041), Vector3(0.005, 0.005, 0.003), _amber, 0.001)
	for sx: float in [0.278, 0.450]:
		_cross_screw(unit, Vector3(sx, 0.066, 0.036), 0.0036)

	# 4) 终端左右侧面：精细散热百叶格栅 + 金属蚀刻序列号铭牌 + 加固铆钉
	var cashout_spec_mat: StandardMaterial3D = _bake_plate_material(
		func() -> Control: return _CashoutSpecPlate.new(),
		Vector2i(384, 192),
		false,
		1
	)
	for side: int in [-1, 1]:
		var sp: Node3D = _mount(unit, "TerminalSideLeft" if side < 0 else "TerminalSideRight",
				Vector3(side * 0.496, 0.215, -0.112))
		sp.rotation.y = side * PI * 0.5
		# 上部精细散热百叶窗
		_box(sp, Vector3(0, 0.088, 0.002), Vector3(0.152, 0.118, 0.006), _ink, 0.002)
		_rim(sp, Vector3(0, 0.088, 0.005), Vector3(0.166, 0.132, 0.010), 0.009, _steel)
		for i: int in range(6):
			var sy: float = 0.042 + i * 0.0184
			var slat: MeshInstance3D = _box(sp, Vector3(0, sy, 0.009), Vector3(0.140, 0.009, 0.014), _steel, 0.001)
			slat.rotation.x = 0.52
		# 下部金属蚀刻序列号铭牌（镀铬底框 + 烘焙铭牌 + 四角黄铜铆钉）
		_box(sp, Vector3(0, -0.078, 0.004), Vector3(0.148, 0.074, 0.005), _chrome, 0.002)
		_mesh(sp, Vector3(0, -0.078, 0.0072), _geo.quad(Vector2(0.138, 0.066)), cashout_spec_mat)
		for rx: float in [-0.064, 0.064]:
			for ry: float in [-0.028, 0.028]:
				_rivet(sp, Vector3(rx, -0.078 + ry, 0.0068), 0.0032, _brass)
		# 侧面加固铆钉列
		for rx: float in [-0.090, 0.090]:
			for ry: float in [-0.155, 0.0, 0.165]:
				_rivet(sp, Vector3(rx, ry, 0.004), 0.004, _steel)

	_build_audit_relay(unit)
	# 5) 柔和薄荷绿终端补光与 VFD 顶部导光柔晕
	_halo(unit, Vector3(0, 0.145, 0.056), Vector2(0.46, 0.042), Color("42eecd"))
	_cashout_light = _create_light(_tray, Vector3(0, 0.31, 0.16), Color("57fada"), 0.72, 0.99)


# 兑奖信号取自原机的 READY/PAYING 灯，外挂继电器远离托盘、出钞口与骰子。
func _build_audit_relay(unit: Node3D) -> void:
	var d: Detail = Detail.new()
	var red: StandardMaterial3D = _finish("a72c27", 0.64)
	d.block(Vector3(-549, 304, -18), Vector3(107, 151, 58), _cf_bezel, 8)
	d.block(Vector3(-550, 304, 13), Vector3(96, 140, 10), _cf_steel, 4)
	d.block(Vector3(-550, 295, 19), Vector3(74, 74, 7), _cf_well, 2)
	for i: int in range(2):
		var x: int = -570 + 39 * i
		d.disc(Vector3(x, 295, 26), 13, 57, _cf_brass, Basis.IDENTITY)
		for j: int in range(7):
			d.disc(Vector3(x, 274 + j * 7, 26), 15, 4, _cf_bezel, Basis.IDENTITY)
		d.block(Vector3(x, 342, 21), Vector3(23, 6, 5), _ready_lamp_mat if i == 0 else _paying_lamp_mat)
		d.screw(Vector3(x, 245, 19), 4, _chrome, _ink)
		d.disc(Vector3(x, 229, -4), 13, 31, _cf_brass, Basis.IDENTITY)
		var y: float = 207 - i * 23
		d.cable(PackedVector3Array([
			Vector3(x, 222, -4), Vector3(x, 184, -1), Vector3(x - 14, 150, 18),
			Vector3(x - 19, 121 - i * 18, 53), Vector3(-568, 101 - i * 18, 78),
			Vector3(-520, 103 - i * 18, 91), Vector3(-478, 144 - i * 18, 100),
			Vector3(-461, y, 92), Vector3(-461, y, 32)]), 7.2, red if i == 0 else _rubber_mat)
		d.disc(Vector3(-461, y, 28), 11, 58, _cf_steel)
		d.ring(Vector3(-461, y, 58), 11, 7, 8, _cf_brass)
	d.block(Vector3(-495, 303, -21), Vector3(29, 94, 35), _cf_brass, 3)
	d.finish(unit, "AuditRelay")
	_micro_label(unit, Vector3(-0.550, 0.360, 0.020), "TAP  02", 0.016, Color("ffd293"))


func _finish(color: String, roughness: float = 0.72, metallic: float = 0.0) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(color)
	material.roughness = roughness
	material.metallic = metallic
	return material


func _lit(color: String, energy: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = _finish("090811")
	material.emission_enabled = true
	material.emission = Color(color)
	material.emission_energy_multiplier = energy
	return material


func _mount(parent: Node3D, title: String, pos: Vector3) -> Node3D:
	var group: Node3D = Node3D.new()
	group.name = title
	group.position = pos
	parent.add_child(group)
	return group


func _mesh(parent: Node3D, pos: Vector3, shape: Mesh, mat: StandardMaterial3D) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = shape
	part.position = pos
	part.material_override = mat
	if mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: StandardMaterial3D, bevel: float = 0.004) -> MeshInstance3D:
	return _mesh(parent, pos, _geo.box(size, bevel), mat)


func _rod(parent: Node3D, a: Vector3, b: Vector3, radius: float, mat: StandardMaterial3D) -> MeshInstance3D:
	var delta: Vector3 = b - a
	var part: MeshInstance3D = _mesh(parent, (a + b) * 0.5, _geo.cylinder(radius, snappedf(delta.length(), 0.00001)), mat)
	part.quaternion = Quaternion(Vector3.UP, delta.normalized())
	return part


func _turn(parent: Node3D, pos: Vector3, profile: PackedVector2Array, mat: StandardMaterial3D, sides: int = 40) -> MeshInstance3D:
	return _mesh(parent, pos, _geo.lathe(profile, sides), mat)


func _text(parent: Node3D, caption: String, pos: Vector3, size: float, mat: StandardMaterial3D) -> void:
	_mesh(parent, pos, _geo.lettering(caption, size), mat)


func _screw(parent: Node3D, pos: Vector3, radius: float = 0.01, axis: Vector3 = Vector3.BACK) -> void:
	_rod(parent, pos, pos + axis * 0.004, radius, _brass)
	var slot: MeshInstance3D = _box(parent, pos + axis * 0.006, Vector3(radius * 1.35, 0.0025, 0.002), _ink, 0)
	slot.quaternion = Quaternion(Vector3.BACK, axis) * Quaternion(Vector3.BACK, 0.62)


## 沉头十字螺丝（带外倒角垫圈与正交十字槽，网格共享便于合批）。
func _cross_screw(parent: Node3D, pos: Vector3, radius: float = 0.0065, axis: Vector3 = Vector3.BACK) -> void:
	var rot: Quaternion = Quaternion(Vector3.BACK, axis)
	_rod(parent, pos - axis * 0.001, pos + axis * 0.0025, radius * 1.15, _steel)
	_rod(parent, pos + axis * 0.0015, pos + axis * 0.004, radius * 0.88, _chrome)
	var slot_a: MeshInstance3D = _box(parent, pos + axis * 0.0045, Vector3(radius * 1.18, radius * 0.24, 0.0014), _ink, 0)
	slot_a.quaternion = rot * Quaternion(Vector3.BACK, 0.35)
	var slot_b: MeshInstance3D = _box(parent, pos + axis * 0.0045, Vector3(radius * 0.24, radius * 1.18, 0.0014), _ink, 0)
	slot_b.quaternion = rot * Quaternion(Vector3.BACK, 0.35)


## 工业内六角螺栓（垫圈 + 六角镀铬帽 + 内六角沉孔，网格共享便于合批）。
func _hex_bolt(parent: Node3D, pos: Vector3, radius: float = 0.006, axis: Vector3 = Vector3.BACK) -> void:
	var n: Vector3 = axis.normalized()
	var rot: Quaternion = Quaternion(Vector3.UP, n)
	var washer: MeshInstance3D = _mesh(parent, pos + n * 0.0008, _geo.cylinder(radius * 1.18, 0.0018), _steel)
	washer.quaternion = rot
	var head: MeshInstance3D = _mesh(parent, pos + n * 0.0026, _geo.hex_prism(radius, 0.0034), _chrome)
	head.quaternion = rot
	var socket: MeshInstance3D = _mesh(parent, pos + n * 0.0040, _geo.hex_prism(radius * 0.48, 0.0012), _ink)
	socket.quaternion = rot


## 工业圆头加固铆钉（网格共享便于合批）。
func _rivet(parent: Node3D, pos: Vector3, radius: float = 0.0042, mat: StandardMaterial3D = null, axis: Vector3 = Vector3.BACK) -> void:
	var use_mat: StandardMaterial3D = mat if mat != null else _steel
	var riv: MeshInstance3D = _mesh(parent, pos, _geo.dome(radius, radius * 0.62, 12, 4), use_mat)
	riv.quaternion = Quaternion(Vector3.UP, axis.normalized())


func _micro_label(parent: Node3D, pos: Vector3, caption: String, height: float, tint: Color) -> Label3D:
	var lbl: Label3D = Label3D.new()
	lbl.position = pos
	lbl.font = _cashout_font
	lbl.font_size = 48
	lbl.pixel_size = height / 48.0
	lbl.outline_size = 0
	lbl.modulate = tint
	lbl.text = caption
	parent.add_child(lbl)
	return lbl


func _bake_plate_material(plate_factory: Callable, resolution: Vector2i, backlit: bool, priority: int = 1) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if backlit:
		mat.albedo_color = Color(0.14, 0.11, 0.22)
		mat.roughness = 0.28
		mat.emission_enabled = true
		mat.emission = Color(0.12, 0.10, 0.18)
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		mat.emission_energy_multiplier = 0.92
	else:
		mat.albedo_color = Color("242636")
		mat.metallic = 0.55
		mat.roughness = 0.34
	if DisplayServer.get_name() == "headless":
		return mat
	var material_id: int = mat.get_instance_id()
	Surfaces.enqueue_viewport_bake(
		self,
		resolution,
		plate_factory,
		func(baked: ImageTexture) -> void:
			var target: StandardMaterial3D = instance_from_id(material_id) as StandardMaterial3D
			if target != null:
				target.albedo_texture = baked
				if backlit:
					target.albedo_color = Color(0.55, 0.52, 0.60)
					target.emission = Color.WHITE
					target.emission_texture = baked
				else:
					target.albedo_color = Color.WHITE,
		priority,
		true
	)
	return mat


# 四条压边围出贯通开口，槽底位置独立于前框。
func _rim(parent: Node3D, center: Vector3, size: Vector3, width: float, mat: StandardMaterial3D) -> void:
	for side: int in [-1, 1]:
		var y: float = side * (size.y - width) * 0.5
		var x: float = side * (size.x - width) * 0.5
		_box(parent, center + Vector3.UP * y, Vector3(size.x, width, size.z), mat)
		_box(parent, center + Vector3.RIGHT * x, Vector3(width, size.y - 2 * width, size.z), mat)


func _batch(parent: Node3D, title: String, shape: Mesh, mat: StandardMaterial3D, poses: Array[Transform3D]) -> void:
	var batch: MultiMesh = MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = shape
	batch.instance_count = poses.size()
	for i: int in range(poses.size()):
		batch.set_instance_transform(i, poses[i])
	var parts: MultiMeshInstance3D = MultiMeshInstance3D.new()
	parts.name = title
	parts.multimesh = batch
	parts.material_override = mat
	parent.add_child(parts)


func _create_light(parent: Node3D, pos: Vector3, tint: Color, energy: float, radius: float) -> OmniLight3D:
	var light: OmniLight3D = OmniLight3D.new()
	light.light_color = tint
	light.light_energy = energy
	light.omni_range = radius
	light.position = pos
	parent.add_child(light)
	return light


func _light(parent: Node3D, pos: Vector3, tint: Color, energy: float, radius: float) -> void:
	_create_light(parent, pos, tint, energy, radius)


func _tintable_halo(parent: Node3D, pos: Vector3, size: Vector2, tint: Color) -> StandardMaterial3D:
	var gradient: Gradient = Gradient.new()
	gradient.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 0.54), Color(1.0, 1.0, 1.0, 0.0)])
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = texture
	mat.albedo_color = Color(tint.r, tint.g, tint.b, 1.0)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mesh(parent, pos, _geo.quad(size), mat)
	return mat


# Godot 4.3 的兼容渲染器不提供屏幕辉光，用柔和的加色渐变补足灯管周围的光晕。
func _halo(parent: Node3D, pos: Vector3, size: Vector2, tint: Color) -> void:
	var gradient: Gradient = Gradient.new()
	gradient.colors = PackedColorArray([Color(tint, 0.54), Color(tint, 0.0)])
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = texture
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mesh(parent, pos, _geo.quad(size), mat)


# 只合批静态、不透明且同材质的同型零件，保留命名挂点、可动门轴与交互子树。
func _batch_repeats(root: Node3D) -> void:
	var groups: Dictionary = {}
	for child: Node in root.get_children():
		if (
			child.owner != null
			or child.name == &"PushButton"
			or child.name == &"PityBowl"
			or child.name == &"ColdStreakPolicyProp"
			or child.name == &"TableBay"
			or child.name == &"MachineBay"
			or child.name == &"LicenseRack"
			or child.name == &"VaultDoorLeftPivot"
			or child.name == &"VaultDoorRightPivot"
			or child.name == &"VaultShop"
			or child.name == &"NeonTubeLeft"
			or child.name == &"NeonTubeRight"
		):
			continue
		if child is Node3D and not child is MeshInstance3D and child.get_child_count() > 0:
			_batch_repeats(child as Node3D)
		var part: MeshInstance3D = child as MeshInstance3D
		if part == null or part.get_child_count() != 0 or part.name == &"Felt":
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
		var poses: Array[Transform3D] = []
		for part: MeshInstance3D in copies:
			poses.append(part.transform)
			part.free()
		_batch(root, "Batch%d" % root.get_child_count(), key[0] as Mesh, key[1] as StandardMaterial3D, poses)


## 老式票根广告灯片，带打孔、齿线和双色错印。
class _MarqueePlate extends Control:
	var _display_font: SystemFont
	var _sub_font: SystemFont

	func _init() -> void:
		_display_font = SystemFont.new()
		_display_font.font_names = PackedStringArray(["Bahnschrift", "Arial Black", "Impact", "Segoe UI Black", "DejaVu Sans"])
		_display_font.font_weight = 900
		_sub_font = SystemFont.new()
		_sub_font.font_names = PackedStringArray(["Consolas", "Courier New", "DejaVu Sans Mono"])
		_sub_font.font_weight = 800

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var cx: float = w * 0.5
		var cy: float = h * 0.5

		# 1) 嵌入式深炭主机背光底板 + 克制水平扫描线
		draw_rect(Rect2(0, 0, w, h), Color("10161a"))
		for i: int in range(14, 0, -1):
			var t: float = float(i) / 14.0
			var rx: float = w * 0.56 * t
			var ry: float = h * 0.72 * t
			var col: Color = Color("131c22").lerp(Color("19333d"), pow(1.0 - t, 1.45))
			var pts: PackedVector2Array = PackedVector2Array()
			for s: int in range(44):
				var a: float = TAU * float(s) / 44.0
				pts.append(Vector2(cx + cos(a) * rx, cy + sin(a) * ry))
			draw_colored_polygon(pts, col)
		for sy: int in range(0, int(h), 4):
			draw_line(Vector2(0, float(sy)), Vector2(w, float(sy)), Color(0.0, 0.0, 0.0, 0.18), 1.2)

		# 2) 工业仪表边框 + 撕票机专属蓝青 (#3fd8ff) & 象牙白 (#f2e8d0) 项目识别细带
		var cyan_col: Color = Color("3fd8ff")
		var ivory_col: Color = Color("f2e8d0")
		var crt_green: Color = Color("34d966")
		draw_rect(Rect2(16, 14, w - 32, h - 28), Color("3c4850"), false, 3.0)
		draw_rect(Rect2(24, 22, w - 48, 4.0), cyan_col)
		draw_rect(Rect2(24, h - 26, w - 48, 3.0), Color(ivory_col, 0.72))

		# 票根的橙色是印刷油墨，沿用原有灯箱背光和房间灯色。
		var ink: Color = Color("102431")
		var orange: Color = Color("e57e43")
		for side: int in [-1, 1]:
			draw_set_transform(Vector2(cx + side * 580, cy), side * 0.19, Vector2.ONE * 0.89)
			draw_rect(Rect2(-124, -72, 264, 170), Color("07131b"))
			draw_rect(Rect2(-132, -85, 264, 170), orange)
			draw_rect(Rect2(-125, -78, 250, 156), ivory_col)
			draw_rect(Rect2(-116, -69, 232, 138), ink, false, 5.0)
			for end: int in [-1, 1]:
				draw_circle(Vector2(end * 132, 0), 20, ink)
				draw_circle(Vector2(63 * side, end * 85), 10, ink)
			for dash: int in range(6):
				draw_rect(Rect2(63 * side - 2, -63 + dash * 23, 5, 13), ink)
			for bar: int in range(16):
				draw_rect(Rect2(89 * side - 12, -55 + bar * 7, 24, 2 + (bar * 3) % 4), ink)
			var star: PackedVector2Array = PackedVector2Array()
			for j: int in range(10):
				var ray: Vector2 = Vector2.UP.rotated(TAU * j / 10.0)
				star.append(Vector2(-26 * side, 0) + ray * (63 if j % 2 == 0 else 28))
			draw_colored_polygon(star, orange)
			draw_polyline(star + PackedVector2Array([star[0]]), ink, 5, true)
		draw_set_transform(Vector2.ZERO)
		var title: String = "PULL TABS"
		# 字体回退时也给两侧的票根和标题阴影留出空隙。
		var advance: float = _display_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 170).x
		var font_px: int = mini(170, floori(170.0 * 820.0 / maxf(advance, 1.0)))
		var text_size: Vector2 = _display_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px)
		var base_pos: Vector2 = Vector2(cx - text_size.x * 0.5, cy + 37.0)
		draw_string_outline(_display_font, base_pos + Vector2(9, 13), title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, 14, ink)
		draw_string_outline(_display_font, base_pos + Vector2(7, 9), title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, 7, orange)
		draw_string_outline(_display_font, base_pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, 8, Color("07151e"))
		draw_string(_display_font, base_pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, ivory_col)

		var sub: String = "INSTANT TICKETS   //   SERIES 03"
		var sub_px: int = 27
		var sub_size: Vector2 = _sub_font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_px)
		var sub_y: float = h - 50.0
		var sub_pos: Vector2 = Vector2(cx - sub_size.x * 0.5, sub_y)
		draw_string_outline(_sub_font, sub_pos + Vector2(1.0, 1.5), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_px, 5, Color("04120a"))
		draw_string(_sub_font, sub_pos, sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_px, crt_green)

		# 6) 四边金属框暗角
		for v: int in range(14):
			var frac: float = 1.0 - float(v) / 14.0
			var a: float = pow(frac, 2.2) * 0.44
			var pad: float = float(v) * 2.4
			draw_rect(Rect2(pad, pad, w - pad * 2.0, h - pad * 2.0), Color(0.02, 0.04, 0.05, a), false, 3.0)


## 机身侧面金属型号铭牌（程序化矢量烘焙，含丝印编号与伪条码）。
class _SpecPlate extends Control:
	var _is_right: bool = true
	var _bold: SystemFont
	var _mono: SystemFont

	func _init(is_right: bool) -> void:
		_is_right = is_right
		_bold = SystemFont.new()
		_bold.font_names = PackedStringArray(["Arial Black", "Segoe UI", "Arial", "DejaVu Sans"])
		_bold.font_weight = 800
		_mono = SystemFont.new()
		_mono.font_names = PackedStringArray(["Consolas", "Courier New", "DejaVu Sans Mono"])
		_mono.font_weight = 700

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		# 阳极氧化暗金/拉丝铝底板
		draw_rect(Rect2(0, 0, w, h), Color("242636"))
		for y: int in range(0, int(h), 3):
			var shade: float = 0.03 if (y % 6 == 0) else -0.02
			draw_line(Vector2(0, float(y)), Vector2(w, float(y)), Color(0.8 + shade, 0.82 + shade, 0.88 + shade, 0.12), 1.5)
		draw_rect(Rect2(10, 10, w - 20, h - 20), Color("d89b52"), false, 4.0)
		draw_rect(Rect2(18, 18, w - 36, h - 36), Color("9da6bd"), false, 1.5)
		# 顶部抬头条
		draw_rect(Rect2(20, 20, w - 40, 48), Color("d89b52"))
		var header: String = "AMERICAN PULL-TAB DISPENSER" if _is_right else "COMMERCIAL AMUSEMENT UNIT"
		draw_string(_bold, Vector2(36, 52), header, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("141320"))
		# 规格行
		draw_string(_mono, Vector2(34, 104), "MODEL: PT-300 SERIES IV", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("f0e2c2"))
		draw_string(_mono, Vector2(34, 138), "POWER: 120V AC  60HZ  3.5A", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("cfd6e6"))
		draw_string(_mono, Vector2(34, 172), "SERIAL: PT300-88412-US", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("cfd6e6"))
		# 底部模拟条码与质检框
		var bx: float = 34.0
		var pattern: Array[int] = [4, 2, 6, 2, 3, 5, 2, 4, 2, 7, 3, 2, 5, 3, 2, 6, 2, 4, 3, 5, 2, 3, 6, 2, 4]
		for i: int in range(pattern.size()):
			var bw: float = float(pattern[i]) * 2.1
			if i % 2 == 0:
				draw_rect(Rect2(bx, 190, bw, 36), Color("e6e9f2"))
			bx += bw + 2.0
		draw_rect(Rect2(w - 134, 188, 98, 38), Color("d89b52"), false, 2.5)
		draw_string(_bold, Vector2(w - 118, 215), "UL LISTED", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("f0d290"))


## 兑奖终端顶部背光玻璃标牌。
class _CashoutSignPlate extends Control:
	var _title_font: SystemFont
	var _sub_font: SystemFont

	func _init() -> void:
		_title_font = SystemFont.new()
		_title_font.font_names = PackedStringArray(["Arial Black", "Impact", "Segoe UI Black", "DejaVu Sans", "Arial"])
		_title_font.font_weight = 900
		_sub_font = SystemFont.new()
		_sub_font.font_names = PackedStringArray(["Consolas", "Courier New", "Segoe UI", "DejaVu Sans Mono"])
		_sub_font.font_weight = 800

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var cx: float = w * 0.5
		var cy: float = h * 0.5

		# 1) 深青金融背光径向渐变底板
		draw_rect(Rect2(0, 0, w, h), Color("07171c"))
		for i: int in range(16, 0, -1):
			var t: float = float(i) / 16.0
			var rx: float = w * 0.58 * t
			var ry: float = h * 0.80 * t
			var col: Color = Color("092027").lerp(Color("165258"), pow(1.0 - t, 1.35))
			var pts: PackedVector2Array = PackedVector2Array()
			for s: int in range(44):
				var a: float = TAU * float(s) / 44.0
				pts.append(Vector2(cx + cos(a) * rx, cy + sin(a) * ry))
			draw_colored_polygon(pts, col)

		# 2) 细微金融科技正交微网格
		var grid_col: Color = Color(0.36, 0.96, 0.85, 0.065)
		for gx: int in range(0, int(w), 64):
			draw_line(Vector2(float(gx), 0.0), Vector2(float(gx), h), grid_col, 1.0)
		for gy: int in range(0, int(h), 48):
			draw_line(Vector2(0.0, float(gy)), Vector2(w, float(gy)), grid_col, 1.0)

		# 薄荷色框线与四角校准折线。
		var mint_hi: Color = Color("86ffe7")
		var mint_mid: Color = Color("3adbb8")
		var brass_hi: Color = Color("f0d18c")
		draw_rect(Rect2(14, 12, w - 28, h - 24), Color(mint_mid, 0.52), false, 2.4)
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var ox: float = 28.0 if sx < 0.0 else w - 28.0
				var oy: float = 24.0 if sy < 0.0 else h - 24.0
				draw_line(Vector2(ox, oy), Vector2(ox - sx * 38.0, oy), mint_hi, 3.0)
				draw_line(Vector2(ox, oy), Vector2(ox, oy - sy * 28.0), mint_hi, 3.0)

		# 两侧对称短线与菱形。
		for side: float in [-1.0, 1.0]:
			var inner_start: float = 112.0 if side < 0.0 else w - 112.0
			var inner_end: float = 246.0 if side < 0.0 else w - 246.0
			draw_line(Vector2(inner_start, cy - 14.0), Vector2(inner_end - side * 24.0, cy - 14.0), Color(brass_hi, 0.78), 2.4)
			# 微型菱形瞄准标
			var dm: Vector2 = Vector2(inner_end - side * 12.0, cy - 14.0)
			draw_colored_polygon(PackedVector2Array([
				dm + Vector2(0, -6), dm + Vector2(6, 0), dm + Vector2(0, 6), dm + Vector2(-6, 0)
			]), brass_hi)


		# 7) 主标题 "CASH OUT"（高对比背光荧光青白字 + 立体暗影 + 柔和薄荷光晕）
		var title: String = "CASH OUT"
		var title_px: int = 118
		var title_sz: Vector2 = _title_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px)
		var title_pos: Vector2 = Vector2(cx - title_sz.x * 0.5, cy + 26.0)
		draw_string_outline(_title_font, title_pos + Vector2(0.0, 2.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px, 24, Color(0.28, 0.98, 0.84, 0.24))
		for step: int in range(6, 0, -1):
			var off: Vector2 = Vector2(float(step) * 0.8, float(step) * 1.1)
			draw_string_outline(_title_font, title_pos + off, title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px, 10, Color("041015"))
			draw_string(_title_font, title_pos + off, title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px, Color("05151b"))
		draw_string_outline(_title_font, title_pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px, 9, Color("188878"))
		draw_string_outline(_title_font, title_pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px, 4, Color("062426"))
		draw_string(_title_font, title_pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px, Color("66ffe0"))
		draw_string(_title_font, title_pos + Vector2(0.0, -2.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px, Color(0.92, 1.0, 0.98, 0.72))

		# 8) 副标题 "> SYS // TICKET REDEMPTION TERMINAL"（保留原有薄荷青金融终端配色）
		var sub: String = "> SYS // TICKET REDEMPTION TERMINAL"
		var sub_px: int = 24
		var sub_sz: Vector2 = _sub_font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_px)
		var sub_y: float = h - 34.0
		var sub_pos: Vector2 = Vector2(cx - sub_sz.x * 0.5, sub_y)
		var rule_y: float = sub_y - 9.0
		for side: float in [-1.0, 1.0]:
			var ix: float = cx + side * (sub_sz.x * 0.5 + 18.0)
			var ox: float = 112.0 if side < 0.0 else w - 112.0
			draw_line(Vector2(ix, rule_y), Vector2(ox, rule_y), Color(mint_mid, 0.72), 2.0)
		draw_string_outline(_sub_font, sub_pos + Vector2(1.0, 1.5), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_px, 5, Color("041216"))
		draw_string(_sub_font, sub_pos, sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_px, Color("7cffdc"))

		# 9) 四边深框自然暗角
		for v: int in range(12):
			var frac: float = 1.0 - float(v) / 12.0
			var a: float = pow(frac, 2.1) * 0.46
			var pad: float = float(v) * 2.2
			draw_rect(Rect2(pad, pad, w - pad * 2.0, h - pad * 2.0), Color(0.02, 0.06, 0.08, a), false, 2.8)


## 兑奖终端侧面金属蚀刻序列号铭牌（一次性程序化烘焙）。
class _CashoutSpecPlate extends Control:
	var _bold: SystemFont
	var _mono: SystemFont

	func _init() -> void:
		_bold = SystemFont.new()
		_bold.font_names = PackedStringArray(["Arial Black", "Segoe UI", "Arial", "DejaVu Sans"])
		_bold.font_weight = 800
		_mono = SystemFont.new()
		_mono.font_names = PackedStringArray(["Consolas", "Courier New", "DejaVu Sans Mono"])
		_mono.font_weight = 700

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		draw_rect(Rect2(0, 0, w, h), Color("192830"))
		for y: int in range(0, int(h), 3):
			var shade: float = 0.03 if (y % 6 == 0) else -0.02
			draw_line(Vector2(0, float(y)), Vector2(w, float(y)), Color(0.75 + shade, 0.84 + shade, 0.86 + shade, 0.12), 1.4)
		draw_rect(Rect2(8, 8, w - 16, h - 16), Color("d89b52"), false, 3.0)
		draw_rect(Rect2(14, 14, w - 28, h - 28), Color("69c8b4"), false, 1.2)
		draw_rect(Rect2(16, 16, w - 32, 34), Color("28555c"))
		draw_string(_bold, Vector2(26, 39), "TITO REDEMPTION KIOSK", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("86ffe7"))
		draw_string(_mono, Vector2(26, 78), "MODEL : CR-4000 ARMORED", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("f0e2c2"))
		draw_string(_mono, Vector2(26, 104), "SERIAL: CR4K-20917-US", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("cfe0e8"))
		draw_string(_mono, Vector2(26, 130), "POWER : 120V AC  2.8A", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("cfe0e8"))
		var bx: float = 26.0
		var bars: Array[int] = [3, 2, 5, 2, 4, 2, 6, 3, 2, 4, 2, 5, 3, 2, 4, 2, 6, 2, 3]
		for i: int in range(bars.size()):
			var bw: float = float(bars[i]) * 1.9
			if i % 2 == 0:
				draw_rect(Rect2(bx, 144, bw, 26), Color("e4f0f2"))
			bx += bw + 1.8
		draw_rect(Rect2(w - 112, 142, 86, 30), Color("d89b52"), false, 2.0)
		draw_string(_bold, Vector2(w - 102, 163), "UL SEC", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("f0d290"))


func _create_nav_proxy(parent: Node3D, proxy_name: String, nav_target: String, shapes: Array[Dictionary]) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = proxy_name
	body.collision_layer = NAV_PICK_COLLISION_LAYER
	body.collision_mask = 0
	body.input_ray_pickable = false
	body.set_meta("nav_target", nav_target)
	for spec: Dictionary in shapes:
		var box_shape: BoxShape3D = BoxShape3D.new()
		box_shape.size = spec["size"] as Vector3
		var cs: CollisionShape3D = CollisionShape3D.new()
		cs.position = spec["pos"] as Vector3
		cs.shape = box_shape
		body.add_child(cs)
	parent.add_child(body)
	return body


func _build_nav_pick_proxies() -> void:
	if _machine != null:
		_create_nav_proxy(_machine, "NavProxy_machine", "machine", [
			{"pos": Vector3(0.0, 1.00, 0.12), "size": Vector3(1.50, 2.02, 1.00)},
		])

	if _table != null:
		_create_nav_proxy(_table, "NavProxy_table", "table", [
			{"pos": Vector3(0.0, -0.40, 0.0), "size": Vector3(1.56, 0.92, 0.98)},
			{"pos": Vector3(0.0, 0.09, 0.025), "size": Vector3(1.06, 0.12, 0.70)},
			{"pos": Vector3(-0.48, 0.36, -0.31), "size": Vector3(0.58, 0.72, 0.34)},
		])

	if _tray != null:
		_create_nav_proxy(_tray, "NavProxy_cashout", "cashout", [
			{"pos": Vector3(0.0, 0.04, 0.0), "size": Vector3(1.30, 0.20, 0.94)},
			{"pos": Vector3(0.0, 0.23, -0.25), "size": Vector3(1.02, 0.46, 0.36)},
			{"pos": Vector3(-0.586, -0.444, -0.016), "size": Vector3(0.052, 0.78, 0.84)},
			{"pos": Vector3(0.586, -0.444, -0.016), "size": Vector3(0.052, 0.78, 0.84)},
			{"pos": Vector3(0.0, -0.86, 0.0), "size": Vector3(1.20, 0.09, 0.82)},
		])

		var left_door: Node3D = _tray.get_node_or_null("VaultDoorLeftPivot") as Node3D
		if left_door != null:
			_create_nav_proxy(left_door, "NavProxy_vault_door_left", "vault_shop", [
				{"pos": Vector3(0.298, 0.0, 0.006), "size": Vector3(0.596, 0.72, 0.075)},
			])
		var right_door: Node3D = _tray.get_node_or_null("VaultDoorRightPivot") as Node3D
		if right_door != null:
			_create_nav_proxy(right_door, "NavProxy_vault_door_right", "vault_shop", [
				{"pos": Vector3(-0.298, 0.0, 0.006), "size": Vector3(0.596, 0.72, 0.075)},
			])

		var vault_interior: Node3D = _tray.get_node_or_null("VaultShop/VaultInterior") as Node3D
		if vault_interior != null:
			# 商品之间的内衬留在柜内，只有外侧、门扇和柜边用于退出。
			_create_nav_proxy(vault_interior, "NavProxy_vault_back", "_vault_interior", [
				{"pos": Vector3(0.0, -0.444, 0.30), "size": Vector3(1.08, 0.66, 0.01)},
			])
			for child: Node in vault_interior.get_children():
				var slot_node: Node3D = child as Node3D
				if slot_node == null or not slot_node.name.begins_with("ShopSlot_"):
					continue
				var slot_index: int = str(slot_node.name).get_slice("_", 1).to_int()
				var slot_area: Area3D = slot_node.get_node_or_null("SlotArea_%d" % slot_index) as Area3D
				var slot_pos: Vector3 = Vector3(0.0, 0.126, 0.165)
				var slot_size: Vector3 = Vector3(0.314, 0.294, 0.35)
				if slot_area != null:
					slot_pos = slot_area.position
					for area_child: Node in slot_area.get_children():
						var cs: CollisionShape3D = area_child as CollisionShape3D
						if cs != null and cs.shape is BoxShape3D:
							slot_size = (cs.shape as BoxShape3D).size
							break
				var proxy: StaticBody3D = _create_nav_proxy(
					slot_node,
					"NavProxy_%s" % slot_node.name,
					str(slot_node.name),
					[{"pos": slot_pos, "size": slot_size}]
				)
				proxy.set_meta("slot_index", slot_index)

	if _room != null:
		var right_shelf: Node3D = _room.get_node_or_null("RightShelf") as Node3D
		if right_shelf != null:
			_create_nav_proxy(right_shelf, "NavProxy_license_rack", "license_rack", [
				{"pos": Vector3(0.0, -0.11, 0.005), "size": Vector3(1.40, 0.30, 0.41)},
				{"pos": Vector3(0.0, 0.45, -0.12), "size": Vector3(0.98, 0.12, 0.16)},
			])
			_license_rack_ref = right_shelf.get_node_or_null("LicenseRack") as Node3D
			_sync_license_plaque_nav_proxies()


func _sync_license_plaque_nav_proxies() -> void:
	if not is_instance_valid(_license_rack_ref):
		return
	var plaques_root: Node3D = _license_rack_ref.get_node_or_null("PlaquesRoot") as Node3D
	if plaques_root == null:
		return
	var root_id: int = plaques_root.get_instance_id()
	if root_id == _synced_plaque_root_id:
		return
	_synced_plaque_root_id = root_id
	for child: Node in plaques_root.get_children():
		var plaque_node: Node3D = child as Node3D
		if plaque_node == null or not plaque_node.name.begins_with("LicensePlaque_"):
			continue
		var proxy_name: String = "NavProxy_%s" % plaque_node.name
		if plaque_node.get_node_or_null(proxy_name) != null:
			continue
		var plaque_index: int = str(plaque_node.name).get_slice("_", 1).to_int()
		var plaque_area: Area3D = plaque_node.get_node_or_null("PlaqueArea_%d" % plaque_index) as Area3D
		var area_pos: Vector3 = Vector3(0.0, 0.169, 0.002)
		var area_size: Vector3 = Vector3(0.258, 0.326, 0.085)
		if plaque_area != null:
			area_pos = plaque_area.position
			for area_child: Node in plaque_area.get_children():
				var cs: CollisionShape3D = area_child as CollisionShape3D
				if cs != null and cs.shape is BoxShape3D:
					area_size = (cs.shape as BoxShape3D).size
					break
		_create_nav_proxy(
			plaque_node,
			proxy_name,
			str(plaque_node.name),
			[{"pos": area_pos, "size": area_size}]
		)


func _station_surface(point: Vector2) -> String:
	if not get_viewport().get_visible_rect().has_point(point):
		return ""
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return ""
	var world: World3D = get_world_3d()
	if world == null or world.direct_space_state == null:
		return ""
	_sync_license_plaque_nav_proxies()
	var eye: Vector3 = camera.project_ray_origin(point)
	var direction: Vector3 = camera.project_ray_normal(point)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		eye,
		eye + direction * NAV_PICK_RAY_LENGTH,
		NAV_PICK_COLLISION_LAYER
	)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var hit: Dictionary = world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		if GameState.current_station == "vault_shop":
			return "_exit_vault_shop"
		return "_exit_license_rack" if GameState.current_station == "license_rack" else ""
	var hit_node: Node = hit.get("collider") as Node
	if hit_node == null:
		return ""
	var nav_target: String = str(hit_node.get_meta("nav_target", ""))
	if nav_target == "_vault_interior":
		return "" if GameState.current_station == "vault_shop" else "cashout"
	if GameState.current_station == "vault_shop" and not nav_target.begins_with("ShopSlot_"):
		return "_exit_vault_shop"
	if nav_target.is_empty():
		return ""
	if nav_target.begins_with("LicensePlaque_"):
		return nav_target if GameState.current_station == "license_rack" else "license_rack"
	if nav_target == "license_rack":
		return "" if GameState.current_station == "license_rack" else "license_rack"
	if nav_target.begins_with("ShopSlot_"):
		if GameState.current_station == "vault_shop":
			var index: int = int(hit_node.get_meta("slot_index", -1))
			if index >= 0 and index < GameState.vault_shop_slots.size():
				return "%s_%s" % [nav_target, GameState.vault_shop_slots[index]]
			return ""
		return "cashout"
	return nav_target


func _is_navigable_entity_target(target: String) -> bool:
	if target.is_empty() or target == GameState.current_station:
		return false
	if target.begins_with("ShopSlot_") or target.begins_with("LicensePlaque_"):
		return false
	if target == "_exit_license_rack":
		return GameState.current_station == "license_rack" and not GameState.is_station_moving and not GameState.is_mode_switching
	if target == "_exit_vault_shop":
		return GameState.current_station == "vault_shop" and not GameState.is_navigation_animating()
	return GameState.can_request_station(target)


func _clear_nav_hover() -> void:
	if not _nav_hover_target.is_empty():
		_nav_hover_target = ""
		if DisplayServer.get_name() != "headless":
			Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _update_nav_hover(point: Vector2) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if GameState.is_station_moving or GameState.is_mode_switching or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_clear_nav_hover()
		return
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_hover_pick_msec < 28:
		return
	_last_hover_pick_msec = now_ms
	var target: String = _station_surface(point)
	if _is_navigable_entity_target(target):
		if _nav_hover_target != target:
			_nav_hover_target = target
			Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	else:
		_clear_nav_hover()


func _unhandled_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		_update_nav_hover(motion.position)
		return
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse == null or mouse.button_index != MOUSE_BUTTON_LEFT or GameState.navigation_cancelled:
		return
	var target: String = _station_surface(mouse.position)
	if target.is_empty() or target == GameState.current_station:
		return
	get_viewport().set_input_as_handled()
	if GameState.accept_navigation_click(mouse, target):
		_clear_nav_hover()
		# Some drivers report a burst as individual clicks. Never let the
		# purchase release also activate a licence or buy a second charge.
		if target == _last_purchase_target and Time.get_ticks_msec() - _last_purchase_msec < 350:
			return
		var previous_cash: int = GameState.cash
		if target == "_exit_license_rack":
			EventBus.license_rack_toggle_requested.emit(false)
		elif target == "_exit_vault_shop":
			EventBus.vault_shop_toggle_requested.emit(false)
		elif target.begins_with("ShopSlot_"):
			EventBus.display_item_clicked.emit(target.get_slice("_", 1).to_int())
		elif target.begins_with("LicensePlaque_"):
			EventBus.plaque_clicked.emit(target.get_slice("_", 1).to_int())
		else:
			GameState.request_station(target)
		if GameState.cash < previous_cash and (target.begins_with("ShopSlot_") or target.begins_with("LicensePlaque_")):
			_last_purchase_target = target
			_last_purchase_msec = Time.get_ticks_msec()
