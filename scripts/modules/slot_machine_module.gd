extends StationModuleBase
class_name SlotMachineModule

const Detail = preload("res://scripts/scene/machined_detail.gd")
const Mechanisms = preload("res://scripts/slot/slot_mechanisms.gd")

## 中槽经典 3×3 五线机械滚轮老虎机模块（"slot_machine"）：
## 100% 纯 Godot 程序化建模（SlotCabinetBuilder + procedural_mesh_helper.gd + procedural_textures.gd），
## 与撕撕乐（vending_machine.gd）共享同一套原生解析倒角法线、完整 UV/切线与法线微纹理工艺：
## - 阶梯复古冠顶 + 零遮挡背光灯箱 + 20 颗三态动态跑马暖金灯珠
## - 方正 3×3 三排九窗丝印暗玻璃面罩 + 9 格逐格中奖高亮 + 左右 1–5 线背光金属指示铭牌
## - 中腰商业仪器带：TITO 出票槽 | 镀铬框 VFD 数码仪表窗 | MEI/ICT 圆角漏斗无缝双箭验钞器（2×2 投钞键）
## - 迎镜面双区宽松 4 键主控斜台（左下注区：循环切注+三灯指示 / MAX $25｜中央 777 黄铜铭牌｜右运行区：AUTO / 大红 SPIN）+ 缝线皮质手腕靠垫
## - 下腹全宽复古背光头奖腹板 + 精雕不锈钢导流肋落币盆（含防滑橡胶肋垫）
## - 五款黑市附件：双速涡轮、配重杆、分级磁刹、退火仪和润滑油阀

const AccessoryProps = preload("res://scripts/scene/shop_prop_builder.gd")
const PropMotion = preload("res://scripts/scene/shop_prop_motion.gd")
const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")
const RoomNeon = preload("res://scripts/scene/room_neon.gd")
const AgedSurfaces = preload("res://scripts/slot/slot_aged_surfaces.gd")
const CabinetBuilder = preload("res://scripts/slot/slot_cabinet_builder.gd")
const NAV_PICK_COLLISION_LAYER: int = 1 << 15
const ReelPrint = preload("res://scripts/slot/slot_reel_print.gd")
const Catalog = preload("res://scripts/core/shop_catalog.gd")
const CLIP_SHADER: Shader = preload("res://assets/shaders/prop_plane_clip.gdshader")
const WIN_SHIMMER_SHADER: Shader = preload("res://assets/shaders/slot_win_shimmer.gdshader")

const STEP_ANGLE: float = TAU / float(SlotMachineConfig.REEL_STOP_COUNT)
const SPIN_BREATH_HZ: float = 1.8
const MULTI_LINE_ALL_HOLD: float = 0.90
const MULTI_LINE_CYCLE_INTERVAL: float = 1.25
const SLAM_STOP_ARM_DELAY: float = 0.22
const NEAR_MISS_FOV_OFFSET: float = -1.8
const LEVER_RATCHET_DETENTS: Array[float] = [0.20, 0.40, 0.60, 0.80]
const REEL_STOP_TRAUMAS: Array[float] = [0.032, 0.045, 0.062]
const REEL_OVERSHOOT_DEGS: Array[float] = [6.6, 7.2, 7.8]

const CRIMSON_NEON: Color = Color("#ff3fa4")
const AMBER_NEON: Color = Color("#ffd23f")
const WARM_BULB: Color = Color("#ffca73")
const CONTROL_HINTS: Dictionary = {
	&"BillSlotRim": "INSERT BILL · 点击投钞，默认 $10",
	&"TitoSlotRim": "TITO CASHOUT · 退票结算，将全部机台额度退回现金",
	&"BetCycleBtnCap": "BET · 切换总注额，LINE 为每条线的注额",
	&"BetMaxBtnCap": "MAX BET · 按当前最高注额立即开转",
	&"AutoSpinBtnCap": "AUTO SPIN · 开关自动连转，遇大奖暂停",
	&"SpinBtnCap": "SPIN / STOP · 开转或急停 [Space]",
	&"SpeedSwitchCap": "FAST / 1:1 · 切换高速和原速，高速可缩短 40% 转动时间",
	&"OilValveBtnCap": "OIL ON / OFF · 开关自动用油，触发时消耗 1 次，免费补转第三轴",
	&"HeatAnnealBtnCap": "HEAT · 热度显示连败次数，退火可在下一转付费三选一",
}
const MINT_VFD: Color = Color("#34d966")
const CRT_HEADER: Color = Color("#24a84d")
const CRT_WIN_INK: Color = Color("#051a0b")
const VFD_STATUS_HEIGHT: float = 0.0225
const GOLD_BRIGHT: Color = Color("#ffd23f")
const GREEN_LED: Color = Color("#3cff8a")
const TEXT_WHITE: Color = Color("#38e66c")
const TEXT_WIN: Color = Color("#3cff8a")
const LOCKED_GRAY: Color = Color("#6b6b78")

const LEVER_MAX_PULL_RAD: float = deg_to_rad(62.0)
const LEVER_TRIGGER_RATIO: float = 0.55
const LEVER_DRAG_PIXELS: float = 175.0
const BUTTON_PRESS_TIME: float = 0.045

const REEL_CENTER_Y: float = 1.392
const ROW_PITCH: float = 0.1225
const REEL_XS: Array[float] = [-0.236, 0.0, 0.236]
const ROW_YS: Array[float] = [1.5145, 1.392, 1.2695]
const BELT_CENTER_Y: float = 1.002

var _geo: Geometry = Geometry.new()
var _surfaces: Surfaces = Surfaces.new()
var _font: SystemFont
var _btn_font: SystemFont
var _mono_font: SystemFont
var _engine: SlotMachineEngine = SlotMachineEngine.new()

var _shell_mat: StandardMaterial3D
var _panel_mat: StandardMaterial3D
var _base_steel_mat: StandardMaterial3D
var _steel_mat: StandardMaterial3D
var _bezel_metal_mat: StandardMaterial3D
var _btn_bezel_chrome_mat: StandardMaterial3D
var _btn_bezel_brass_mat: StandardMaterial3D
var _chrome_mat: StandardMaterial3D
var _brass_mat: StandardMaterial3D
var _brass_bezel_mat: StandardMaterial3D
var _liner_mat: StandardMaterial3D
var _well_mat: StandardMaterial3D
var _reel_mask_mat: StandardMaterial3D
var _polymer_mat: StandardMaterial3D
var _rubber_mat: StandardMaterial3D
var _leather_mat: StandardMaterial3D
var _stitch_mat: StandardMaterial3D
var _crimson_lit: StandardMaterial3D
var _amber_lit: StandardMaterial3D
var _bill_amber_led: StandardMaterial3D
var _mint_lit: StandardMaterial3D
var _mint_soft_lit: StandardMaterial3D
var _green_led_mat: StandardMaterial3D
var _tito_led_mat: StandardMaterial3D
var _lever_knob_default_mat: StandardMaterial3D
var _lever_knob_gem_mat: StandardMaterial3D
var _slot_cap_tex: ImageTexture
var _reel_vignette_mat: StandardMaterial3D
var _glass_lens_mat: StandardMaterial3D
var _vfd_back_mat: StandardMaterial3D
var _mini_vfd_back_mat: StandardMaterial3D
var _vfd_glass_sheen: StandardMaterial3D
var _art_glass_sheen: StandardMaterial3D
var _tito_slip_mat: StandardMaterial3D
var _candle_amber_mat: StandardMaterial3D
var _candle_crimson_mat: StandardMaterial3D
var _marquee_wash_mat: StandardMaterial3D
var _hopper_strip_mat: StandardMaterial3D
var _win_aura_tex: ImageTexture
var _btn_under_glow_tex: ImageTexture
var _near_miss_mat: StandardMaterial3D

var _rig_root: Node3D
var _drive_loom: MeshInstance3D
var _bypass_bars: Array[MeshInstance3D] = []
var _bypass_running: bool = false
var _static_decor_root: Node3D
var _tito_slips_root: Node3D
var _reel_drums: Array[MeshInstance3D] = []
var _wild_print: int = 0
var _marquee_print: StandardMaterial3D
var _belly_print: StandardMaterial3D
var _reel_print: StandardMaterial3D
var _lever_pivot: Node3D
var _lever_knob: MeshInstance3D
var _lever_area: Area3D
var _deck_root: Node3D

## 机顶经典双色警报塔灯 + 落币斗大奖暖光与金筹弹跳粒子
var _candle_root: Node3D
var _candle_amber_lens: MeshInstance3D
var _candle_crimson_lens: MeshInstance3D
var _candle_amber_halo: MeshInstance3D
var _candle_crimson_halo: MeshInstance3D
var _candle_light: OmniLight3D
var _bay_light: OmniLight3D
var _rail_lights: Array[OmniLight3D] = []
var _hopper_light: OmniLight3D
var _hopper_coin_particles: CPUParticles3D
var _left_rail_halo: MeshInstance3D
var _right_rail_halo: MeshInstance3D
var _cabinet_fx_time: float = 0.0

## 顶部 20 颗跑马灯珠（3 相位共享材质，待机慢跑 / 旋转加速 / 中奖爆闪）
var _marquee_phase_mats: Array[StandardMaterial3D] = []
var _marquee_chase_time: float = 0.0
var _tito_flash_time: float = 0.0
var _tito_slot_rim: MeshInstance3D
var _tito_cashout_label: Label3D
var _pending_auto_credit_amount: int = 0
var _credit_pulse_tween: Tween

## VFD 数码仪表、动态微型 VFD 副屏与交互控件引用
var _vfd_credit_label: Label3D
var _vfd_bet_label: Label3D
var _vfd_win_label: Label3D
var _vfd_win_bg_mat: StandardMaterial3D
var _status_label: Label3D
var _crt_cursor_label: Label3D
var _mini_vfd_top_label: Label3D
var _mini_vfd_bot_label: Label3D
var _mini_vfd_accent_mat: StandardMaterial3D
var _mini_vfd_win_bg_mat: StandardMaterial3D
var _bet_cycle_main_label: Label3D
var _bet_cycle_sub_label: Label3D
var _bet_tier_pip_mats: Array[StandardMaterial3D] = []
var _bet_cycle_btn_cap: MeshInstance3D
var _bet_max_btn_cap: MeshInstance3D
var _bet_max_main_label: Label3D
var _auto_btn_cap: MeshInstance3D
var _auto_btn_sub_label: Label3D
var _spin_btn_cap: MeshInstance3D
var _spin_btn_main_label: Label3D
var _spin_under_glow_mat: StandardMaterial3D
var _spin_well_glow_mat: StandardMaterial3D
var _spin_breath_time: float = 0.0
var _feeding_note: Node3D
var _feeding_note_tween: Tween
var _bill_paper_mat: ShaderMaterial
var _bill_ink_mat: ShaderMaterial
var _high_bill_btn_group: Node3D
var _high_bill_blank_plate: Node3D
var _high_bill_led_mat: StandardMaterial3D
var _high_bill_led_b_mat: StandardMaterial3D
var _high_bill_led_halo: MeshInstance3D
var _high_bill_uv_bar: MeshInstance3D
var _high_bill_uv_bar_mat: StandardMaterial3D
var _high_bill_uv_sweep: MeshInstance3D
var _high_bill_uv_sweep_mat: StandardMaterial3D
var _high_bill_reward: Node3D
var _high_bill_bonus_fx_time: float = 0.0

## 3×3 九窗霓虹中奖四层系统与左右 1–5 线指示牌
var _cell_dimmer_meshes: Array[Array] = []
var _cell_dimmer_mats: Array[Array] = []
var _cell_dimmer_tweens: Array[Array] = []
var _cell_shimmer_meshes: Array[Array] = []
var _cell_shimmer_mats: Array[Array] = []
var _payline_nodes: Array[Node3D] = []
var _payline_mats: Array[StandardMaterial3D] = []
var _payline_core_mats: Array[StandardMaterial3D] = []
var _payline_aura_mats: Array[StandardMaterial3D] = []
var _payline_cell_nodes: Array[Array] = []
var _payline_badge_mats: Array[StandardMaterial3D] = []
var _payline_badge_labels: Array[Array] = []
var _payline_badge_halos: Array[Array] = []
var _near_miss_frame: MeshInstance3D
var _near_miss_light: OmniLight3D

## 黑市专精外挂实体部件与动态动画引用
var _rpm: float = 0.0
var _instrument_time: float = 0.0
var _turbo_overclock_fx_time: float = 0.0
var _oil_pulse_fx_time: float = 0.0
var _wild_plaque_fx_time: float = 0.0
var _jaws: Array[Node3D] = []
var _thermal_needle: Node3D
var _oil_pump: Node3D
var _brake_flux_mats: Array[StandardMaterial3D] = []
var _brake_shoe_mats: Array[StandardMaterial3D] = []
var _brake_arc_mats: Array[StandardMaterial3D] = []
var _impeller: Node3D
var _turbo_toggle_pivot: Node3D
var _turbo_gauge_needle: Node3D
var _turbo_fin_glow_mat: StandardMaterial3D
var _turbo_exhaust_mats: Array[StandardMaterial3D] = []
var _turbo_spark_particles: CPUParticles3D
var _fluid: Node3D
var _oil_meniscus: Node3D
var _oil_bubbles: Array[Node3D] = []
var _oil_pipe_pulse_mats: Array[StandardMaterial3D] = []
var _oil_mist_particles: CPUParticles3D
var _valve: Node3D
var _weighted_arm: Node3D
var _weighted_knob_root: Node3D
var _weighted_gold_ring_mat: StandardMaterial3D
var _weighted_drum: Node3D
var _weighted_drum_rotor: Node3D
var _weighted_plaque_label: Label3D
var _bands: Array[MeshInstance3D] = []
var _band_base_heights: Array[float] = []
var _heat_scan_line: MeshInstance3D
var _heat_anneal_btn_cap: MeshInstance3D
var _speed_caption: Label3D
var _heat_caption: Label3D
var _feedback: Label3D
var _feedback_panel: Node3D
var _fast: bool = true
var _fast_spin: bool = false
var _oil_auto: bool = true
var _oil_respin: bool = false
var _oil_installed: bool = false
var _brake_tween: Tween
var _turbo_prop: Node3D
var _brake_prop_lv1: Node3D
var _brake_prop_lv2: Node3D
var _heat_sensor_root: Node3D
var _heat_sensor_label: Label3D
var _oil_badge_root: Node3D
var _oil_badge_label: Label3D

var _selected_bet: int = SlotMachineConfig.DEFAULT_BET
var _auto_spin: bool = false
var _auto_cooldown: float = 0.0
var _heat_anneal_armed: bool = false
var _at_machine: bool = true
var _is_spinning: bool = false
var _big_win_pause: bool = false

## 物理滚轮状态
var _reel_angles: Array[float] = [0.0, 0.0, 0.0]
var _mechanisms: Mechanisms = Mechanisms.new()
var _reel_stops: Array[int] = [0, 0, 0]
var _reel_target_stops: Array[int] = [0, 0, 0]
var _reel_stopped_flags: Array[bool] = [true, true, true]
var _reel_last_tick_step: Array[int] = [0, 0, 0]
var _reel_tweens: Array[Tween] = [null, null, null]
var _last_reel_tick_sfx_sec: float = -1.0
var _spin_elapsed: float = 0.0
var _slam_stop_armed: bool = false
var _slam_stop_triggered: bool = false
var _near_miss_tick_count: int = 0
var _active_result: SlotSpinResult = null
var _stopped_reel_count: int = 0
var _near_miss_active: bool = false
var _payline_pulse_time: float = 0.0
var _shimmer_time: float = 0.0
var _winning_line_indices: Array[int] = []
var _win_lines_data: Array[Dictionary] = []
var _win_cycle_elapsed: float = 0.0
var _win_cycle_index: int = -1
var _active_display_lines: Array[int] = []
var _win_pop_tweens: Array[Tween] = []

## VFD 赢钱数字滚动与跳过状态
var _countup_active: bool = false
var _countup_target: int = 0
var _countup_displayed: int = 0
var _countup_tween: Tween
var _countup_last_tick_sec: float = -1.0
var _countup_vfd_base_pos: Vector3 = Vector3.ZERO

## 右侧摇杆拖拽状态
var _lever_hovered: bool = false
var _lever_dragging: bool = false
var _lever_origin: Vector2
var _lever_drag_moved: bool = false
var _lever_pull_ratio: float = 0.0
var _lever_last_detent: int = 0
var _lever_threshold_pulsed: bool = false
var _lever_tween: Tween
var _lever_knob_pulse_tween: Tween

## 按钮悬停/按压与禁用态追踪
var _hovered_cap: MeshInstance3D = null
var _cap_rest_z: Dictionary = {}
var _cap_press_z: Dictionary = {}
var _cap_base_glow: Dictionary = {}
var _cap_hover_glow: Dictionary = {}
var _cap_base_albedo: Dictionary = {}
var _cap_base_emission: Dictionary = {}
var _cap_disabled: Dictionary = {}
var _cap_dimmed: Dictionary = {}
var _cap_caption_labels: Dictionary = {}
var _cap_glow_tweens: Dictionary = {}
var _cap_push_tweens: Dictionary = {}
var _active_bakers: Array[SubViewport] = []
var _bake_queue: Array[Dictionary] = []
var _bake_busy: bool = false

var defer_staged_build: bool = false
var _build_stage: int = 0
var _build_complete: bool = false
var _signals_connected: bool = false


func _ready() -> void:
	if defer_staged_build:
		suspend_interaction()
		return
	finish_build_now()


func is_build_complete() -> bool:
	return _build_complete


func finish_build_now() -> void:
	while not _build_complete:
		advance_build_step()


func advance_build_step() -> bool:
	if _build_complete:
		return true
	match _build_stage:
		0:
			_init_materials()
			_static_decor_root = Node3D.new()
			_static_decor_root.name = "SlotStaticDecor"
			add_child(_static_decor_root)
			_tito_slips_root = Node3D.new()
			_tito_slips_root.name = "TitoEjectSlips"
			add_child(_tito_slips_root)
			_build_stage = 1
		1:
			_mount_procedural_rig()
			_build_stage = 2
		2:
			_build_neon_and_marquee()
			_build_reel_window_overlays()
			_build_stage = 3
		3:
			_build_mid_waist_instrument_belt()
			_build_control_deck_buttons()
			_build_belly_glass_and_hopper_fx()
			_build_stage = 4
		4:
			_build_lever_interaction()
			_build_upgrade_attachments_part1()
			_build_stage = 5
		5:
			_build_upgrade_attachments_part2()
			_batch_static_parts(_static_decor_root)
			_build_stage = 6
		6:
			_apply_reel_angles_immediate([10, 9, 7])
			_select_bet(_selected_bet, false)
			_bake_print_atlases()
			_sync_upgrades()
			_refresh_displays()
			if not _signals_connected:
				_signals_connected = true
				EventBus.money_changed.connect(_on_money_changed)
				EventBus.machine_credit_changed.connect(_on_machine_credit_changed)
				EventBus.slot_tito_auto_credited.connect(_on_slot_tito_auto_credited)
				EventBus.station_changed.connect(_on_station_changed)
				EventBus.upgrade_state_changed.connect(_on_upgrade_state_changed)
				EventBus.stage_progressed.connect(_on_stage_progressed)
				EventBus.game_reset.connect(_on_game_reset)
			_at_machine = GameState.current_station == "machine"
			_sync_machine_lights()
			_build_complete = true
			_build_stage = 7
			if defer_staged_build and not is_mode_active:
				suspend_interaction()
			_sync_slot_state()
	return _build_complete


func is_bake_busy() -> bool:
	return _bake_busy or not _bake_queue.is_empty()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_free_bakers()
		Geometry.prepare_for_deletion(self)


func _exit_tree() -> void:
	_free_bakers()
	_clear_tito_slips()
	_kill_countup_tween()
	_kill_credit_pulse_tween()
	_reset_camera_fov(0.0)
	if _hovered_cap != null or _lever_hovered:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func can_switch_away() -> bool:
	return not _is_spinning and not _lever_dragging


func _on_mode_activated() -> void:
	if not _build_complete:
		finish_build_now()
	_at_machine = GameState.current_station == "machine"
	_sync_machine_lights()
	_sync_upgrades()
	_refresh_bet_unlock_visuals()
	_refresh_displays()
	_sync_slot_state()


func _on_mode_deactivated() -> void:
	if _heat_anneal_armed:
		_heat_anneal_armed = false
		_set_status("READY")
	_reset_handle()
	_reset_magnetic_brake_fx()
	_reset_high_bill_fx()
	_at_machine = false
	_sync_machine_lights()
	_auto_spin = false
	_clear_tito_slips()
	_finish_win_countup()
	_reset_camera_fov(0.18)
	_clear_hover()
	if _lever_hovered:
		_lever_hovered = false
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	_sync_slot_state()


#region Public / Testable API

func get_engine() -> SlotMachineEngine:
	return _engine


func get_selected_bet() -> int:
	return _selected_bet


func get_max_unlocked_bet() -> int:
	return _get_max_unlocked_bet()


func get_max_bet_button_text() -> String:
	return _bet_max_main_label.text if _bet_max_main_label != null else ""


func is_spinning() -> bool:
	return _is_spinning


func is_auto_spin_enabled() -> bool:
	return _auto_spin


func is_heat_anneal_armed() -> bool:
	return _heat_anneal_armed


func is_slam_stop_armed() -> bool:
	return _slam_stop_armed


func is_slam_stop_triggered() -> bool:
	return _slam_stop_triggered


func is_win_countup_active() -> bool:
	return _countup_active


func get_displayed_win_amount() -> int:
	if _countup_active or _countup_target > 0:
		return _countup_displayed
	return _active_result.total_payout if _active_result != null else 0


## 供实战与单元测试调用的急停接口：仅在旋转中且已进入巡航可急停态时生效。
func trigger_slam_stop() -> bool:
	if _oil_respin or not _is_spinning or not _slam_stop_armed or _slam_stop_triggered:
		return false
	_slam_stop_triggered = true
	_slam_stop_armed = false
	EventBus.sfx_requested.emit("slot_button_heavy", 1.14)
	_set_status("SLAM STOP!")
	_refresh_button_states()

	if _near_miss_active:
		_near_miss_active = false
		_set_near_miss_visual(false)

	# 手动急停只加速滚轴停转。磁钳和 MAG BRAKE 由结算时的实际换奖结果驱动。
	var order: int = 0
	for i: int in range(SlotMachineConfig.REEL_COUNT):
		if _reel_stopped_flags[i]:
			continue
		_slam_single_reel(i, _reel_target_stops[i], order)
		order += 1
	_sync_slot_state()
	return true


## 供实战与单元测试调用的赢钱数字滚动跳过接口。
func skip_win_countup() -> bool:
	if not _countup_active:
		return false
	EventBus.sfx_requested.emit("slot_button_heavy", 1.06)
	_finish_win_countup()
	return true


## 启动 VFD 赢钱数字滚动（无头模式下也可配合单元测试检验状态机与跳过行为）。
func start_win_countup(target_amount: int, is_big: bool = false, is_jackpot: bool = false) -> void:
	_kill_countup_tween()
	if target_amount <= 0:
		_countup_active = false
		_countup_target = 0
		_countup_displayed = 0
		return
	_countup_active = true
	_countup_target = target_amount
	_countup_displayed = 0
	_countup_last_tick_sec = -1.0
	if _vfd_win_label != null:
		_vfd_win_label.text = "$0"
		_vfd_win_label.scale = Vector3.ONE
	_refresh_button_states()
	if DisplayServer.get_name() == "headless":
		return
	var duration: float = 1.35 if (is_jackpot or is_big or target_amount >= 100) else (0.75 if target_amount >= 25 else 0.35)
	_countup_tween = create_tween()
	_countup_tween.tween_method(
		_on_countup_step.bind(target_amount),
		0.0,
		1.0,
		duration
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_countup_tween.tween_callback(_finish_win_countup)


func get_reel_drum(index: int) -> MeshInstance3D:
	if index < 0 or index >= _reel_drums.size():
		return null
	return _reel_drums[index]


func get_lever_pivot() -> Node3D:
	return _lever_pivot


func get_rig_root() -> Node3D:
	return _rig_root


func select_bet(bet_amount: int) -> void:
	_select_bet(bet_amount, false)


func arm_heat_anneal() -> bool:
	return _activate_heat_anneal()


## 主动 TITO CASHOUT（退票结算）：将机台全部可用额度退回现金，并播放实体 TITO 打印与吐票动画。
func cash_out_tito_credit() -> int:
	if _is_spinning or GameState.is_slot_spinning or GameState.is_dispensing:
		return 0
	if _auto_spin:
		_auto_spin = false
		_refresh_auto_button_visual()
	var amount: int = GameState.cash_out_slot_credit()
	if amount <= 0:
		EventBus.sfx_requested.emit("button_click", 0.84)
		_set_status("CASHOUT · 无可退额度")
		EventBus.toast_requested.emit("当前机台无可用额度可退票", "normal")
		_refresh_displays()
		_sync_slot_state()
		return 0
	_big_win_pause = false
	_tito_flash_time = 1.4
	_spawn_tito_eject_animation(amount, amount >= 100)
	EventBus.sfx_requested.emit("tito_print", randf_range(0.97, 1.04))
	EventBus.sfx_requested.emit("cash_register", randf_range(0.98, 1.04))
	_set_status("TITO 退票 +$%d" % amount)
	EventBus.toast_requested.emit("TITO 退票结算 $%d，已退回现金" % amount, "win")
	_refresh_displays()
	_sync_slot_state()
	return amount


## 无头单元测试与同步调用入口：立即扣注、抽样、结算黑市与 TITO 凭条并锁定三轴角度。
func _begin_spin() -> SlotSpinResult:
	if _is_spinning or GameState.is_slot_spinning:
		return null
	_is_spinning = true
	GameState.set_slot_spinning(true)
	var anneal: bool = _heat_anneal_armed
	if not GameState.spend_slot_bet(_selected_bet, anneal):
		_is_spinning = false
		GameState.set_slot_spinning(false)
		_auto_spin = false
		_refresh_auto_button_visual()
		var low_credit: bool = GameState.machine_credit < _selected_bet
		EventBus.sfx_requested.emit("insufficient_funds", 1.0)
		_set_status("LOW CREDIT" if low_credit else "退火现金不足")
		EventBus.toast_requested.emit("机台额度不足" if low_credit else "退火需要 $%d 现金，再按可取消" % Catalog.SLOT_HEAT_ANNEAL_COST, "normal")
		return null
	_heat_anneal_armed = false
	_fast_spin = _fast and GameState.has_upgrade(Catalog.ID_SLOT_TURBO_MOTOR)
	_set_device_feedback("")
	_reset_magnetic_brake_fx()
	return _engine.spin(
		_selected_bet, GameState.has_upgrade(Catalog.ID_SLOT_WEIGHTED_LEVER),
		GameState.get_slot_magnetic_brake_chance(), anneal,
		_oil_auto and GameState.slot_lucky_oil_charges > 0
	)


func spin_immediate() -> SlotSpinResult:
	var result: SlotSpinResult = _begin_spin()
	if result == null:
		return null
	if result.used_lucky_oil_respin:
		GameState.consume_slot_lucky_oil_charge()

	_apply_reel_angles_immediate(result.stop_indices)
	_active_result = result
	_pending_auto_credit_amount = 0
	_countup_active = false
	_countup_target = result.total_payout
	_countup_displayed = result.total_payout
	_is_spinning = false
	GameState.set_slot_spinning(false)
	GameState.register_finished_slot_spin(result)
	_device_result(result)
	_highlight_winning_lines(result)
	if result.total_payout > 0:
		if _has_multiplier_boost(result):
			EventBus.sfx_requested.emit("multiplier_pop", randf_range(0.98, 1.08))
		if result.total_payout < GameState.SLOT_TITO_PHYSICAL_THRESHOLD:
			_big_win_pause = false
			_set_status("CREDITED +$%d" % result.total_payout)
			EventBus.sfx_requested.emit("tray_win_small", randf_range(1.06, 1.14))
			EventBus.room_celebration_requested.emit("win")
		else:
			_tito_flash_time = 1.4
			_spawn_tito_eject_animation(result.total_payout, result.is_big_win())
			EventBus.sfx_requested.emit("tito_print", randf_range(0.97, 1.04))
			if result.is_jackpot or result.total_payout >= 250:
				EventBus.room_celebration_requested.emit("jackpot")
				_trigger_hopper_big_win_fx()
			elif result.is_big_win():
				EventBus.room_celebration_requested.emit("big_win")
				_trigger_hopper_big_win_fx()
			else:
				EventBus.room_celebration_requested.emit("win")
			if result.is_big_win():
				_set_status("★ BIG WIN +$%d • TITO" % result.total_payout)
			else:
				_set_status("WIN +$%d (%dL) • TITO" % [result.total_payout, result.winning_lines.size()])
	_refresh_displays()
	_sync_slot_state()
	return result

#endregion


func _process(delta: float) -> void:
	if not is_mode_active:
		return

	_instrument_time += delta
	_mechanisms.advance_feeds(delta)
	if _turbo_overclock_fx_time > 0.0:
		_turbo_overclock_fx_time = maxf(0.0, _turbo_overclock_fx_time - delta)
	if _oil_pulse_fx_time > 0.0:
		_oil_pulse_fx_time = maxf(0.0, _oil_pulse_fx_time - delta)
	if _wild_plaque_fx_time > 0.0:
		_wild_plaque_fx_time = maxf(0.0, _wild_plaque_fx_time - delta)
	if _high_bill_bonus_fx_time > 0.0:
		_high_bill_bonus_fx_time = maxf(0.0, _high_bill_bonus_fx_time - delta)

	# 0) 全馆通用大面额验钞模块实时动效（与撕撕乐机台齐平：0.70s 紫外急扫 -> 翠绿认证 -> 暖金恢复 + 金钞返利演出）
	if GameState.has_upgrade(Catalog.ID_HIGH_BILL_MODULE):
		_update_high_bill_fx(PropMotion.live_phase(_high_bill_bonus_fx_time, 0.70))

	# 1) 涡轮加速马达实时动效：叶轮转速 + 增压压力表指针抖动爬升 + 拨片机械翻转 + 超频散热红热与排气喷焰
	if _turbo_prop != null and _turbo_prop.visible:
		var oc_boost: float = 1.0 if _turbo_overclock_fx_time > 0.0 else 0.0
		var target_rpm: float = (26.0 if _fast_spin else 11.0) if _is_spinning else (2.4 if _fast else 0.75)
		if oc_boost > 0.0:
			target_rpm = 34.0
		_rpm = move_toward(_rpm, target_rpm, delta * (56.0 if _is_spinning or oc_boost > 0.0 else 18.0))
		if _impeller != null:
			_impeller.rotation.z -= delta * _rpm
		if _turbo_toggle_pivot != null:
			var target_toggle: float = -0.45 if _fast else 0.45
			_turbo_toggle_pivot.rotation.z = lerpf(_turbo_toggle_pivot.rotation.z, target_toggle, minf(1.0, delta * 14.0))
		if _turbo_gauge_needle != null:
			var norm_rpm: float = clampf(_rpm / 26.0, 0.0, 1.15)
			var jitter: float = sin(_instrument_time * 38.0) * (0.12 if (_is_spinning or oc_boost > 0.0) else 0.025)
			var target_needle: float = lerpf(1.65, -1.95, clampf(norm_rpm + oc_boost * 0.45, 0.0, 1.0)) + jitter
			_turbo_gauge_needle.rotation.z = lerpf(_turbo_gauge_needle.rotation.z, target_needle, minf(1.0, delta * 12.0))
		if _turbo_fin_glow_mat != null:
			var oc_wave: float = (0.5 + 0.5 * sin(_instrument_time * 20.0)) * _turbo_overclock_fx_time
			_turbo_fin_glow_mat.emission_energy_multiplier = 0.25 + clampf(_rpm / 26.0, 0.0, 1.0) * 0.55 + oc_wave * 2.2
		for em: StandardMaterial3D in _turbo_exhaust_mats:
			var oc_flare: float = minf(1.0, _turbo_overclock_fx_time * 1.4)
			em.emission_energy_multiplier = 0.16 + clampf(_rpm / 26.0, 0.0, 1.0) * 0.35 + oc_flare * (2.2 + 0.8 * sin(_instrument_time * 32.0))

	# 2) 配重铅芯拉杆动效：红宝石球头金环待机柔和脉动 + 含 WILD 中奖 3X 铭牌闪光
	if _weighted_arm != null and _weighted_arm.visible:
		var gold_breath: float = 0.5 + 0.5 * sin(_instrument_time * 3.0)
		var wild_burst: float = minf(1.0, _wild_plaque_fx_time * 1.2) * (0.65 + 0.35 * sin(_instrument_time * 18.0))
		if _weighted_gold_ring_mat != null:
			_weighted_gold_ring_mat.emission_energy_multiplier = 0.72 + gold_breath * 0.36 + wild_burst * 1.85
		if _weighted_plaque_label != null:
			_weighted_plaque_label.modulate = GOLD_BRIGHT.lerp(Color.WHITE, wild_burst * 0.75)

	# 3) 磁力滚轴刹车待机青色磁通呼吸（触发夹紧脉冲由 _clamp_jaws 叠加）
	if _brake_prop_lv1 != null and _brake_prop_lv1.visible and (_brake_tween == null or not _brake_tween.is_valid()):
		var mag_breath: float = 0.5 + 0.5 * sin(_instrument_time * 2.8)
		var spin_boost: float = 0.40 if _is_spinning else 0.0
		for fm: StandardMaterial3D in _brake_flux_mats:
			fm.emission_energy_multiplier = 0.18 + mag_breath * 0.12 + spin_boost
		for sm: StandardMaterial3D in _brake_shoe_mats:
			sm.emission_energy_multiplier = 0.12 + mag_breath * 0.08 + spin_boost
		if _brake_prop_lv2 != null and _brake_prop_lv2.visible:
			for am: StandardMaterial3D in _brake_arc_mats:
				am.emission_energy_multiplier = 0.30 + mag_breath * 0.18 + spin_boost * 1.1

	# 4) 热机频谱探测仪动效：10 柱实时起伏 + 随真实连黑冷蓝->琥珀->热红渐变 + 武装态扫描线 + 高连黑按键呼吸
	if _heat_sensor_root != null and _heat_sensor_root.visible:
		var streak: int = GameState.loss_streak
		var heat_t: float = clampf(float(streak) / 7.0, 0.0, 1.0)
		var reading: float = 1.0 if _heat_anneal_armed else heat_t
		_thermal_needle.rotation.z = lerpf(_thermal_needle.rotation.z, lerpf(1.98, -1.98, reading), minf(1.0, delta * 8.0))
		var bar_tint: Color = Color("#36d6ff").lerp(Color("#ffaa30"), minf(1.0, heat_t * 2.0))
		if heat_t > 0.5:
			bar_tint = Color("#ffaa30").lerp(Color("#ff2e52"), (heat_t - 0.5) * 2.0)
		if _heat_anneal_armed:
			bar_tint = Color("#ff3b5c")
		for i: int in range(_bands.size()):
			var bar: MeshInstance3D = _bands[i]
			var active_col: bool = i < maxi(1, streak) or _heat_anneal_armed
			var baseline: float = (32.0 + heat_t * 28.0) if active_col else 14.0
			var wave: float = 0.5 + 0.5 * sin(_instrument_time * (3.8 + float(i) * 0.65) + float(i) * 1.7)
			var amp: float = 34.0 if (_heat_anneal_armed or _is_spinning) else (20.0 if active_col else 16.0)
			var h: float = clampf(baseline + wave * amp, 8.0, 82.0)
			bar.scale.y = h / _band_base_heights[i]
			bar.position.y = 114.0 + h * 0.5
			var bmat: StandardMaterial3D = bar.material_override as StandardMaterial3D
			if bmat != null:
				var col_i: Color = bar_tint if active_col else Color("#397ca6")
				bmat.albedo_color = col_i
				bmat.emission = col_i
				bmat.emission_energy_multiplier = (1.15 if _heat_anneal_armed else (0.92 if active_col else 0.56)) + wave * 0.28
		if _heat_scan_line != null:
			var smat: StandardMaterial3D = _heat_scan_line.material_override as StandardMaterial3D
			if _heat_anneal_armed or (_is_spinning and _active_result != null and _active_result.used_heat_anneal):
				_heat_scan_line.visible = true
				_heat_scan_line.position.y = 116.0 + (0.5 + 0.5 * sin(_instrument_time * (9.5 if _is_spinning else 4.8))) * 82.0
				if smat != null:
					smat.emission_energy_multiplier = 2.0 if _is_spinning else 1.35
			else:
				_heat_scan_line.visible = false
		if _heat_anneal_btn_cap != null and not _is_spinning and (streak >= 4 or _heat_anneal_armed):
			var btn_mat: StandardMaterial3D = _heat_anneal_btn_cap.material_override as StandardMaterial3D
			if btn_mat != null and _hovered_cap != _heat_anneal_btn_cap:
				var pulse_h: float = 0.5 + 0.5 * sin(_instrument_time * (6.2 if _heat_anneal_armed else 3.6))
				btn_mat.emission = Color("#ff3456") if _heat_anneal_armed else Color("#ff5b36")
				btn_mat.emission_energy_multiplier = (0.78 if _heat_anneal_armed else 0.56) + pulse_h * 0.52

	# 5) 幸运润滑油动效：琥珀金液位随充能平滑升降 + 浮标光环微漾 + 上升气泡 + 球阀扳手旋转 + 补转输油管流光
	if _oil_badge_root != null and _oil_badge_root.visible:
		var turn: float = 0.0 if _oil_auto else PI * 0.5
		if _oil_respin:
			turn = -PI * 0.32 + sin(_instrument_time * 18.0) * 0.08
		if _valve != null:
			_valve.rotation.z = lerp_angle(_valve.rotation.z, turn, minf(1.0, delta * 13.0))
		var oil_charges: int = GameState.slot_lucky_oil_charges
		var stroke: float = 0.5 - 0.5 * cos(_instrument_time * 16.0) if _oil_respin or _oil_pulse_fx_time > 0 else 0.0
		_oil_pump.position.y = lerpf(_oil_pump.position.y, 270.0 - stroke * 11.0, minf(1.0, delta * 19))
		if _fluid != null:
			if oil_charges > 0:
				_fluid.visible = true
				var target_lvl: float = clampf(0.24 + float(oil_charges) * 0.19, 0.24, 1.12)
				if _oil_respin:
					target_lvl *= 0.82
				var shimmer: float = sin(_instrument_time * 3.2) * 0.018
				_fluid.scale.y = lerpf(_fluid.scale.y, target_lvl + shimmer, minf(1.0, delta * 7.0))
				_fluid.position.y = 97.0 + _fluid.scale.y * 49.0
				var top_y: float = 97.0 + _fluid.scale.y * 98.0
				if _oil_meniscus != null:
					_oil_meniscus.visible = true
					_oil_meniscus.position.y = top_y
					_oil_meniscus.rotation.z = sin(_instrument_time * 4.1) * (0.064 if _oil_respin else 0.028)
				for bi: int in range(_oil_bubbles.size()):
					var bub: Node3D = _oil_bubbles[bi]
					bub.visible = top_y > 112.0
					if bub.visible:
						var frac: float = fposmod(_instrument_time * (0.75 if _oil_respin else 0.24) + float(bi) * 0.25, 1.0)
						bub.position.y = lerpf(103.0, top_y - 4.0, frac)
			else:
				_fluid.visible = false
				if _oil_meniscus != null:
					_oil_meniscus.visible = false
				for bub: Node3D in _oil_bubbles:
					bub.visible = false
		for pi: int in range(_oil_pipe_pulse_mats.size()):
			var pm: StandardMaterial3D = _oil_pipe_pulse_mats[pi]
			if _oil_pulse_fx_time > 0.0 or _oil_respin:
				var flow: float = 0.5 + 0.5 * sin(_instrument_time * 18.0 - float(pi) * 1.45)
				pm.emission_energy_multiplier = 0.45 + flow * 2.4
			elif oil_charges > 0 and _oil_auto:
				var idle_flow: float = 0.5 + 0.5 * sin(_instrument_time * 2.6 - float(pi) * 1.1)
				pm.emission_energy_multiplier = 0.22 + idle_flow * 0.34
			else:
				pm.emission_energy_multiplier = 0.04
	_update_bypass_display()
	_update_marquee_bulbs(delta)
	_update_cabinet_lighting_matrix(delta)

	if _tito_flash_time > 0.0 and _tito_led_mat != null:
		_tito_flash_time = maxf(0.0, _tito_flash_time - delta)
		var flash: float = 0.5 + 0.5 * sin(_tito_flash_time * 24.0)
		_tito_led_mat.emission_energy_multiplier = 1.35 + (2.2 * flash if _tito_flash_time > 0.0 else 0.0)

	if _is_spinning:
		_spin_elapsed += delta
		if not _oil_respin and not _slam_stop_armed and not _slam_stop_triggered and _spin_elapsed >= SLAM_STOP_ARM_DELAY:
			_slam_stop_armed = true
			_refresh_button_states()
			_sync_slot_state()

	if _near_miss_active:
		var nm_wave: float = 0.5 + 0.5 * sin(_cabinet_fx_time * 16.0)
		if _near_miss_mat != null:
			_near_miss_mat.emission_energy_multiplier = 1.55 + nm_wave * 1.35
		if _near_miss_light != null and _near_miss_light.visible:
			_near_miss_light.light_energy = 1.05 + nm_wave * 0.85

	if not _winning_line_indices.is_empty():
		_update_win_highlights(delta)

	_update_spin_ready_breath(delta)

	if _auto_spin and _at_machine and not _is_spinning and not _big_win_pause and not _countup_active:
		_auto_cooldown -= delta
		if _auto_cooldown <= 0.0:
			if GameState.machine_credit >= _selected_bet:
				_trigger_spin_from_button()
				_auto_cooldown = 0.42 if _fast_spin else 0.68
			else:
				_auto_spin = false
				_refresh_auto_button_visual()
				_set_status("AUTO OFF • LOW CREDIT")
				_sync_slot_state()


func _update_marquee_bulbs(delta: float) -> void:
	if _marquee_phase_mats.size() < 3:
		return
	var has_win: bool = not _winning_line_indices.is_empty()
	var speed: float = 11.5 if (_near_miss_active or has_win) else (7.0 if _is_spinning else 2.2)
	_marquee_chase_time += delta * speed

	if _near_miss_active or has_win:
		var strobe: float = 0.5 + 0.5 * sin(_marquee_chase_time * 1.8)
		for p: int in range(3):
			var wave: float = 0.5 + 0.5 * sin(_marquee_chase_time + float(p) * 2.094)
			_marquee_phase_mats[p].emission_energy_multiplier = 0.70 + (1.75 * strobe if has_win else 1.45 * wave)
	else:
		var active_phase: int = int(floor(_marquee_chase_time)) % 3
		for p: int in range(3):
			var target_e: float = 1.10 if p == active_phase else 0.22
			_marquee_phase_mats[p].emission_energy_multiplier = lerpf(
				_marquee_phase_mats[p].emission_energy_multiplier,
				target_e,
				clampf(delta * 14.0, 0.0, 1.0)
			)


# 拖杆始于机台，移到 HUD 上释放也必须结束拖动。
func _input(event: InputEvent) -> void:
	if _lever_dragging:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		if motion != null:
			var dy: float = motion.position.y - _lever_origin.y
			if motion.position.distance_to(_lever_origin) > 6.0:
				_lever_drag_moved = true
			var ratio: float = clampf(dy / (LEVER_DRAG_PIXELS * (1.18 if _weighted_arm.visible else 1.0)), 0.0, 1.0)
			_set_lever_pull_ratio(ratio)
			_check_lever_ratchet_feedback(ratio)
			if ratio >= 0.96:
				_finish_lever_drag(true)
			get_viewport().set_input_as_handled()
			return
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb != null and not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_finish_lever_drag(false)
			get_viewport().set_input_as_handled()
			return


func _unhandled_input(event: InputEvent) -> void:
	if not is_mode_active or not _at_machine:
		return

	var key: InputEventKey = event as InputEventKey
	if key != null and key.keycode == KEY_SPACE and key.pressed and not key.echo:
		if _is_spinning:
			if _slam_stop_armed:
				trigger_slam_stop()
		elif _countup_active:
			skip_win_countup()
		elif _big_win_pause:
			_big_win_pause = false
			_set_status("READY • PULL TO SPIN")
			_sync_slot_state()
		else:
			_trigger_spin_from_button()
		get_viewport().set_input_as_handled()


#region Spin Execution & Animations

func _trigger_spin_from_button() -> void:
	if _is_spinning:
		if _slam_stop_armed:
			trigger_slam_stop()
		return
	if _countup_active:
		skip_win_countup()
		return
	if _big_win_pause:
		_big_win_pause = false
	if _lever_dragging:
		return
	if GameState.machine_credit < _selected_bet:
		EventBus.sfx_requested.emit("slot_button_heavy", 0.78)
		EventBus.sfx_requested.emit("insufficient_funds", 1.0)
		_set_status("LOW CREDIT • INSERT BILL")
		EventBus.toast_requested.emit("机台额度不足 $%d，请先在右侧验钞口投钞" % _selected_bet, "normal")
		return
	EventBus.sfx_requested.emit("slot_button_heavy", 0.95)
	_play_lever_snap_animation()
	_start_spin()


func _start_spin() -> void:
	if _is_spinning:
		return
	if _countup_active:
		_finish_win_countup()
	_pending_auto_credit_amount = 0
	_countup_target = 0
	_countup_displayed = 0
	if DisplayServer.get_name() == "headless":
		spin_immediate()
		return
	var result: SlotSpinResult = _begin_spin()
	if result == null:
		return
	_big_win_pause = false
	_stopped_reel_count = 0
	_near_miss_active = false
	_spin_elapsed = 0.0
	_slam_stop_armed = false
	_slam_stop_triggered = false
	_near_miss_tick_count = 0
	_last_reel_tick_sfx_sec = -1.0
	_clear_payline_highlights()
	_set_near_miss_visual(false)
	_active_result = result
	EventBus.slot_spin_started.emit(_selected_bet)
	_set_status("★ HEAT BURST SPIN!" if result.used_heat_anneal else "SPINNING...")
	_refresh_displays()
	_sync_slot_state()

	var speed_scale: float = 0.60 if _fast_spin else 1.0
	var stops_visual: Array[int] = result.stop_indices.duplicate()
	if result.used_lucky_oil_respin and result.lucky_oil_original_stop_2 >= 0:
		stops_visual[2] = result.lucky_oil_original_stop_2
	_reel_target_stops = stops_visual.duplicate()
	_reel_stopped_flags = [false, false, false]

	var base_durations: Array[float] = [
		0.76 * speed_scale,
		1.12 * speed_scale,
		(2.02 if result.is_near_miss else 1.48) * speed_scale,
	]
	var extra_turns: Array[int] = [3, 4, 7 if result.is_near_miss else 5]

	for i: int in range(SlotMachineConfig.REEL_COUNT):
		_spin_single_reel(i, stops_visual[i], extra_turns[i], base_durations[i], result.is_near_miss and i == 2, speed_scale)


func _spin_single_reel(
	reel_idx: int,
	target_stop: int,
	turns: int,
	duration: float,
	is_tension_reel: bool,
	speed_scale: float = 1.0
) -> void:
	var drum: MeshInstance3D = _reel_drums[reel_idx]
	if drum == null:
		return
	if _reel_tweens[reel_idx] != null and _reel_tweens[reel_idx].is_valid():
		_reel_tweens[reel_idx].kill()

	var current_ang: float = _reel_angles[reel_idx]
	_reel_last_tick_step[reel_idx] = int(floor(current_ang / STEP_ANGLE))
	var kick_ang: float = current_ang - deg_to_rad(7.0)
	var target_mod: float = _stop_to_angle(target_stop)
	var current_mod: float = fposmod(current_ang, TAU)
	var delta_mod: float = fposmod(target_mod - current_mod, TAU)
	var dest_ang: float = current_ang + float(turns) * TAU + delta_mod
	var overshoot_deg: float = REEL_OVERSHOOT_DEGS[clampi(reel_idx, 0, REEL_OVERSHOOT_DEGS.size() - 1)]
	var overshoot_ang: float = dest_ang + deg_to_rad(overshoot_deg)

	var tw: Tween = create_tween()
	_reel_tweens[reel_idx] = tw

	# 1) 错峰启动 + 机械离合咬合反向蓄力（-7° / 0.065s）
	var stagger: float = float(reel_idx) * 0.04 * speed_scale
	if stagger > 0.001:
		tw.tween_interval(stagger)
	tw.tween_method(
		func(a: float) -> void:
			_set_reel_pose(reel_idx, a),
		current_ang,
		kick_ang,
		0.065 * speed_scale
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	# 2) 主体高速巡航与自然减速（角度跨格同步触发 reel_tick / slot_near_miss_tick）
	var ease_trans: Tween.TransitionType = Tween.TRANS_QUART if is_tension_reel else Tween.TRANS_CUBIC
	tw.tween_method(
		func(a: float) -> void:
			_set_reel_angle_and_tick(reel_idx, a),
		kick_ang,
		overshoot_ang,
		duration
	).set_trans(ease_trans).set_ease(Tween.EASE_OUT)

	# 3) 重型过冲回弹沉稳落位（+6.6°~7.8° -> 0.14s TRANS_BACK）
	tw.tween_method(
		func(a: float) -> void:
			_set_reel_pose(reel_idx, a),
		overshoot_ang,
		dest_ang,
		0.14 * speed_scale
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		_set_reel_pose(reel_idx, fposmod(dest_ang, TAU))
		_reel_last_tick_step[reel_idx] = int(floor(_reel_angles[reel_idx] / STEP_ANGLE))
		_reel_stops[reel_idx] = target_stop
		_on_reel_stopped(reel_idx)
	)


func _slam_single_reel(reel_idx: int, target_stop: int, order: int) -> void:
	var drum: MeshInstance3D = _reel_drums[reel_idx]
	if drum == null:
		return
	if _reel_tweens[reel_idx] != null and _reel_tweens[reel_idx].is_valid():
		_reel_tweens[reel_idx].kill()

	var current_ang: float = _reel_angles[reel_idx]
	_reel_last_tick_step[reel_idx] = int(floor(current_ang / STEP_ANGLE))
	var target_mod: float = _stop_to_angle(target_stop)
	var current_mod: float = fposmod(current_ang, TAU)
	var delta_mod: float = fposmod(target_mod - current_mod, TAU)
	if delta_mod < TAU * 0.35:
		delta_mod += TAU
	var dest_ang: float = current_ang + delta_mod
	var overshoot_ang: float = dest_ang + deg_to_rad(5.4)
	var slam_dur: float = 0.18 + float(order) * 0.055

	var tw: Tween = create_tween()
	_reel_tweens[reel_idx] = tw
	tw.tween_method(
		func(a: float) -> void:
			_set_reel_angle_and_tick(reel_idx, a),
		current_ang,
		overshoot_ang,
		slam_dur
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(
		func(a: float) -> void:
			_set_reel_pose(reel_idx, a),
		overshoot_ang,
		dest_ang,
		0.10
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		_set_reel_pose(reel_idx, fposmod(dest_ang, TAU))
		_reel_last_tick_step[reel_idx] = int(floor(_reel_angles[reel_idx] / STEP_ANGLE))
		_reel_stops[reel_idx] = target_stop
		_on_reel_stopped(reel_idx)
	)


## 角度跨格同步 tick（每跨过 STEP_ANGLE = 22.5° 触发一次真实节拍音，减速/听牌自动同步节奏）
func _set_reel_pose(reel_idx: int, angle: float) -> void:
	_reel_angles[reel_idx] = angle
	if is_instance_valid(_reel_drums[reel_idx]):
		_reel_drums[reel_idx].rotation.x = angle
		_mechanisms.sync_reel(reel_idx, angle)


func _set_reel_angle_and_tick(reel_idx: int, angle: float) -> void:
	var prev_ang: float = _reel_angles[reel_idx]
	_set_reel_pose(reel_idx, angle)

	var cur_step: int = int(floor(angle / STEP_ANGLE))
	var prev_step: int = _reel_last_tick_step[reel_idx]
	if cur_step == prev_step:
		return
	_reel_last_tick_step[reel_idx] = cur_step
	if cur_step <= prev_step:
		return

	var now_sec: float = float(Time.get_ticks_msec()) * 0.001
	if _near_miss_active and reel_idx == 2:
		if now_sec - _last_reel_tick_sfx_sec >= 0.052:
			_last_reel_tick_sfx_sec = now_sec
			var nm_pitch: float = clampf(0.92 + float(_near_miss_tick_count) * 0.028, 0.92, 1.42)
			_near_miss_tick_count += 1
			EventBus.sfx_requested.emit("slot_near_miss_tick", nm_pitch)
	else:
		if now_sec - _last_reel_tick_sfx_sec >= 0.036:
			_last_reel_tick_sfx_sec = now_sec
			var ang_vel_hint: float = clampf((angle - prev_ang) * 4.5, 0.0, 1.0)
			EventBus.sfx_requested.emit("reel_tick", lerpf(0.92, 1.12, ang_vel_hint))


func _on_reel_stopped(reel_idx: int) -> void:
	if reel_idx >= 0 and reel_idx < _reel_stopped_flags.size():
		if _reel_stopped_flags[reel_idx]:
			return
		_reel_stopped_flags[reel_idx] = true
	_stopped_reel_count += 1
	EventBus.sfx_requested.emit("reel_stop", 0.92 + float(reel_idx) * 0.07)
	_add_camera_trauma(REEL_STOP_TRAUMAS[clampi(reel_idx, 0, REEL_STOP_TRAUMAS.size() - 1)])

	var trigger_near: bool = reel_idx == 1 and not _slam_stop_triggered and _active_result != null and _active_result.is_near_miss
	if trigger_near:
		_near_miss_active = true
		_near_miss_tick_count = 0
		_set_near_miss_visual(true)
		EventBus.sfx_requested.emit("reel_near_miss", 1.0)
		EventBus.room_celebration_requested.emit("near_miss")
		_set_status("★ NEAR MISS • REEL 3!")
		_refresh_mini_vfd()
	EventBus.slot_reel_stopped.emit(reel_idx, trigger_near)

	if _stopped_reel_count >= SlotMachineConfig.REEL_COUNT:
		if _active_result != null and _active_result.used_lucky_oil_respin:
			_play_lucky_oil_nudge(_active_result)
		else:
			_finalize_spin()


func _play_lucky_oil_nudge(result: SlotSpinResult) -> void:
	if _oil_respin or not _is_spinning:
		return
	_oil_respin = true
	_slam_stop_armed = false
	_set_near_miss_visual(false)
	_near_miss_active = false
	_refresh_button_states()
	_sync_slot_state()
	GameState.consume_slot_lucky_oil_charge()
	_oil_pulse_fx_time = 1.15
	if _oil_mist_particles != null and DisplayServer.get_name() != "headless":
		_oil_mist_particles.visible = true
		_oil_mist_particles.restart()
		_oil_mist_particles.emitting = true
	EventBus.sfx_requested.emit("lucky_oil", 1.04)
	_set_status("LUCKY OIL • FREE RESPIN!")
	EventBus.toast_requested.emit(
		"润滑油免费补转第三轴，余 %d 次" % GameState.slot_lucky_oil_charges,
		"win"
	)

	var drum: MeshInstance3D = _reel_drums[2]
	if drum == null:
		_finalize_spin()
		return
	var current_ang: float = _reel_angles[2]
	var target_mod: float = _stop_to_angle(result.stop_indices[2])
	var delta_mod: float = fposmod(target_mod - fposmod(current_ang, TAU), TAU)
	var dest_ang: float = current_ang + TAU + delta_mod

	var tw: Tween = create_tween()
	_reel_tweens[2] = tw
	tw.tween_interval(0.18)
	tw.tween_method(
		func(a: float) -> void:
			_set_reel_pose(2, a),
		current_ang,
		dest_ang,
		0.52
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		_set_reel_pose(2, fposmod(dest_ang, TAU))
		_reel_stops[2] = result.stop_indices[2]
		EventBus.sfx_requested.emit("reel_stop", 1.12)
		_finalize_spin()
	)


func _clamp_jaws(amount: float) -> void:
	var lv2: bool = _brake_prop_lv2 != null and _brake_prop_lv2.visible
	var travel: float = 22.0 if lv2 else 15.0
	for i: int in range(_jaws.size()):
		var side_sign: float = -1.0 if i == 0 else 1.0
		_jaws[i].position.x = -side_sign * (6.0 + amount * travel)
	for fm: StandardMaterial3D in _brake_flux_mats:
		fm.emission_energy_multiplier = 0.24 + amount * (2.4 if lv2 else 1.8)
	for sm: StandardMaterial3D in _brake_shoe_mats:
		sm.emission_energy_multiplier = 0.16 + amount * (2.6 if lv2 else 1.9)
	if lv2:
		for am: StandardMaterial3D in _brake_arc_mats:
			am.emission_energy_multiplier = 0.39 + amount * 3.1


func _reset_magnetic_brake_fx() -> void:
	if _brake_tween != null and _brake_tween.is_valid():
		_brake_tween.kill()
	_clamp_jaws(0.0)


func _trigger_magnetic_brake_fx() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _brake_tween != null and _brake_tween.is_valid():
		_brake_tween.kill()
	_brake_tween = create_tween()
	_brake_tween.tween_method(_clamp_jaws, 0.0, 1.0, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_brake_tween.tween_interval(0.24)
	_brake_tween.tween_method(_clamp_jaws, 1.0, 0.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _spin_has_wild_win(result: SlotSpinResult) -> bool:
	if result == null or result.total_payout <= 0:
		return false
	for line: Dictionary in result.winning_lines:
		if int(line.get("wild_count", 0)) > 0:
			return true
		var syms: Array = line.get("symbols", []) as Array
		for s: Variant in syms:
			if str(s) == SlotMachineConfig.SYM_WILD_2X:
				return true
	return false


func _has_multiplier_boost(result: SlotSpinResult) -> bool:
	if result == null or result.total_payout <= 0:
		return false
	return _spin_has_wild_win(result) or result.is_turbo_overclock or result.payout_multiplier > 1


func _device_result(result: SlotSpinResult) -> void:
	var tags: PackedStringArray = []
	if result.used_magnetic_brake:
		tags.append("MAG BRAKE")
		_trigger_magnetic_brake_fx()
	if result.is_turbo_overclock:
		tags.append("BOOST x1.5")
		_turbo_overclock_fx_time = 1.35
		if _turbo_spark_particles != null and DisplayServer.get_name() != "headless":
			_turbo_spark_particles.visible = true
			_turbo_spark_particles.restart()
			_turbo_spark_particles.emitting = true
	if result.used_heat_anneal:
		tags.append("BEST OF 3")
	if result.used_lucky_oil_respin:
		tags.append("OIL WIN" if result.total_payout > 0 else "OIL MISS")
	if _weighted_arm != null and _weighted_arm.visible and _spin_has_wild_win(result):
		_wild_plaque_fx_time = 1.45
		_pulse_lever_knob_ready()
	_set_device_feedback("   /   ".join(tags))


func _set_device_feedback(caption: String) -> void:
	_feedback.text = caption
	_feedback_panel.visible = not caption.is_empty()
	if caption.is_empty():
		return
	var width: float = _feedback.font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, _feedback.font_size).x * _feedback.pixel_size
	var fit: float = minf(1.0, 0.82 / maxf(0.01, width))
	_feedback.scale = Vector3.ONE * fit
	_feedback_panel.scale.x = maxf(0.33, width * fit + 0.06)


func _finalize_spin() -> void:
	if not _is_spinning:
		return
	_oil_respin = false
	_near_miss_active = false
	_set_near_miss_visual(false)
	_is_spinning = false
	_slam_stop_armed = false
	_slam_stop_triggered = false
	GameState.set_slot_spinning(false)

	var result: SlotSpinResult = _active_result
	if result != null:
		GameState.register_finished_slot_spin(result)
		_device_result(result)
		_highlight_winning_lines(result)
		if result.total_payout > 0:
			if _has_multiplier_boost(result):
				EventBus.sfx_requested.emit("multiplier_pop", randf_range(0.98, 1.08))
			if result.total_payout < GameState.SLOT_TITO_PHYSICAL_THRESHOLD:
				_big_win_pause = false
				_pending_auto_credit_amount = result.total_payout
				EventBus.room_celebration_requested.emit("win")
				_set_status("WIN +$%d (%dL) • AUTO-CREDIT" % [result.total_payout, result.winning_lines.size()])
				start_win_countup(result.total_payout, false, false)
			else:
				_pending_auto_credit_amount = 0
				_tito_flash_time = 1.4
				_spawn_tito_eject_animation(result.total_payout, result.is_big_win())
				EventBus.sfx_requested.emit("tito_print", randf_range(0.97, 1.04))
				if result.is_jackpot or result.total_payout >= 250:
					EventBus.room_celebration_requested.emit("jackpot")
					_trigger_hopper_big_win_fx()
				elif result.is_big_win():
					EventBus.room_celebration_requested.emit("big_win")
					_trigger_hopper_big_win_fx()
				else:
					EventBus.room_celebration_requested.emit("win")
				if result.is_big_win():
					_big_win_pause = _auto_spin
					_set_status("★ BIG WIN +$%d • TITO" % result.total_payout)
					EventBus.toast_requested.emit(
						"★ %s +$%d！TITO 条码凭条已送往 [3] 右侧兑奖台" % [result.get_display_title(), result.total_payout],
						"jackpot"
					)
				else:
					_set_status("WIN +$%d (%dL) • TITO" % [result.total_payout, result.winning_lines.size()])
				start_win_countup(result.total_payout, result.is_big_win(), result.is_jackpot)
		else:
			_pending_auto_credit_amount = 0
			var pts: int = SlotMachineConfig.get_pity_points_for_bet(result.bet_amount)
			_set_status("NO WIN • PITY +%d" % pts)

	_refresh_displays()
	_sync_slot_state()

#endregion


#region Lever Input & Kinematics

func _build_lever_interaction() -> void:
	if _lever_pivot == null:
		return
	_lever_area = Area3D.new()
	_lever_area.name = "LeverInteractArea"
	_lever_area.position = Vector3(0.065, 0.20, 0.036)
	_lever_area.collision_layer = 1
	_lever_area.collision_mask = 0
	var cs: CollisionShape3D = CollisionShape3D.new()
	var cap: CapsuleShape3D = CapsuleShape3D.new()
	cap.radius = 0.078
	cap.height = 0.44
	cs.shape = cap
	_lever_area.add_child(cs)
	_lever_pivot.add_child(_lever_area)

	_lever_area.mouse_entered.connect(func() -> void:
		if not is_mode_active or not _at_machine:
			return
		_lever_hovered = true
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	)
	_lever_area.mouse_exited.connect(func() -> void:
		_lever_hovered = false
		if not _lever_dragging and _hovered_cap == null:
			Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	)
	_lever_area.input_event.connect(_on_lever_input_event)


func _on_lever_input_event(
	_camera: Node,
	event: InputEvent,
	_pos: Vector3,
	_normal: Vector3,
	_shape_idx: int
) -> void:
	if not is_mode_active or not _at_machine or _is_spinning:
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT or not mb.pressed:
		return
	get_viewport().set_input_as_handled()
	if _big_win_pause:
		_big_win_pause = false
	if GameState.machine_credit < _selected_bet:
		EventBus.sfx_requested.emit("insufficient_funds", 1.0)
		_set_status("LOW CREDIT • INSERT BILL")
		EventBus.toast_requested.emit("机台额度不足 $%d，请先投钞" % _selected_bet, "normal")
		return
	if _lever_tween != null and _lever_tween.is_valid():
		_lever_tween.kill()
	_lever_dragging = true
	_lever_origin = mb.position
	_lever_drag_moved = false
	_lever_last_detent = 0
	_lever_threshold_pulsed = false
	_set_lever_pull_ratio(0.08)


func _check_lever_ratchet_feedback(ratio: float) -> void:
	var detent: int = 0
	for i: int in range(LEVER_RATCHET_DETENTS.size()):
		if ratio >= LEVER_RATCHET_DETENTS[i]:
			detent = i + 1
	if detent > _lever_last_detent:
		_lever_last_detent = detent
		EventBus.sfx_requested.emit("lever_ratchet_tick", 0.90 + float(detent - 1) * 0.11)
	if ratio >= (0.96 if _weighted_arm.visible else LEVER_TRIGGER_RATIO) and not _lever_threshold_pulsed:
		_lever_threshold_pulsed = true
		EventBus.sfx_requested.emit("lever_pull", 1.06)
		_pulse_lever_knob_ready()


func _pulse_lever_knob_ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var target_mat: StandardMaterial3D = _weighted_gold_ring_mat if (_weighted_arm != null and _weighted_arm.visible and _weighted_gold_ring_mat != null) else (_lever_knob.material_override as StandardMaterial3D if _lever_knob != null else null)
	if target_mat == null:
		return
	var base_e: float = 0.88 if target_mat == _weighted_gold_ring_mat else (0.45 if target_mat == _lever_knob_gem_mat else 0.26)
	if _lever_knob_pulse_tween != null and _lever_knob_pulse_tween.is_valid():
		_lever_knob_pulse_tween.kill()
	_lever_knob_pulse_tween = create_tween()
	_lever_knob_pulse_tween.tween_property(target_mat, "emission_energy_multiplier", base_e + 1.55, 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_lever_knob_pulse_tween.tween_property(target_mat, "emission_energy_multiplier", base_e, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _finish_lever_drag(hit_bottom: bool) -> void:
	if not _lever_dragging:
		return
	_lever_dragging = false
	if not _lever_hovered and _hovered_cap == null:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)

	var should_fire: bool = hit_bottom or (_lever_pull_ratio >= LEVER_TRIGGER_RATIO and not _weighted_arm.visible)
	if not _lever_drag_moved:
		_play_lever_snap_animation()
		_start_spin()
		return

	if hit_bottom and _weighted_arm.visible:
		EventBus.sfx_requested.emit("slot_button_heavy", 0.78)
		_pulse_lever_knob_ready()
		var cam_node: Node = get_viewport().get_camera_3d()
		if cam_node != null and cam_node.has_method("add_trauma"):
			cam_node.call("add_trauma", 0.04)
		_set_lever_pull_ratio(1.0)
		_lever_tween = create_tween()
		_lever_tween.tween_interval(0.12)
		_lever_tween.tween_method(_set_lever_pull_ratio, 1.0, 0.0, 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		_rebound_lever()
	if should_fire:
		_start_spin()


func _set_lever_pull_ratio(ratio: float) -> void:
	_lever_pull_ratio = clampf(ratio, 0.0, 1.0)
	# Allow spring travel only in the visual pose, never in the trigger ratio.
	var pose: float = clampf(ratio, -0.035, 1.0)
	_mechanisms.set_pull(pose)
	if _weighted_drum_rotor != null:
		_weighted_drum_rotor.rotation.z = -pose * 1.35
	if _lever_pivot != null:
		_lever_pivot.rotation.x = pose * LEVER_MAX_PULL_RAD


func _rebound_lever() -> void:
	if _lever_pivot == null or DisplayServer.get_name() == "headless":
		_set_lever_pull_ratio(0.0)
		return
	if _lever_tween != null and _lever_tween.is_valid():
		_lever_tween.kill()
	_lever_tween = create_tween()
	_lever_tween.tween_method(_set_lever_pull_ratio, _lever_pull_ratio, 0.0, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _play_lever_snap_animation() -> void:
	EventBus.sfx_requested.emit("lever_pull", randf_range(0.96, 1.05))
	if _lever_pivot == null or DisplayServer.get_name() == "headless":
		return
	if _lever_tween != null and _lever_tween.is_valid():
		_lever_tween.kill()
	_lever_tween = create_tween()
	_lever_tween.tween_method(_set_lever_pull_ratio, _lever_pull_ratio, 1.0, 0.21 if _weighted_arm.visible else 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if _weighted_arm.visible:
		_lever_tween.tween_callback(func() -> void: EventBus.sfx_requested.emit("slot_button_heavy", 0.78))
		_lever_tween.tween_interval(0.08)
	_lever_tween.tween_method(_set_lever_pull_ratio, 1.0, 0.0, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

#endregion


#region Procedural Rig Mounting & Visual Dressing

func _init_materials() -> void:
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Arial", "DejaVu Sans", "Microsoft YaHei"])
	_font.font_weight = 800
	_font.generate_mipmaps = true
	_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED

	_btn_font = SystemFont.new()
	_btn_font.font_names = PackedStringArray(["Segoe UI", "Arial", "DejaVu Sans", "Microsoft YaHei", "Noto Sans CJK SC"])
	_btn_font.font_weight = 900
	_btn_font.multichannel_signed_distance_field = true
	_btn_font.msdf_pixel_range = 24
	_btn_font.msdf_size = 64
	_btn_font.hinting = TextServer.HINTING_NONE
	_btn_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED

	_mono_font = SystemFont.new()
	_mono_font.font_names = PackedStringArray(["Consolas", "Bahnschrift", "Microsoft YaHei", "Noto Sans CJK SC", "Segoe UI"])
	_mono_font.font_weight = 900
	_mono_font.generate_mipmaps = true
	_mono_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED

	# 深蓝外壳接住双色霓虹。蓝灰检修板与石墨底座分开，给机械窗和按键留出明暗差。
	_shell_mat = _make_mat("202b44", 0.54, 0.28, &"slot_powder", 0.21)
	_shell_mat.clearcoat_enabled = true
	_shell_mat.clearcoat = 0.12
	_shell_mat.clearcoat_roughness = 0.50
	_panel_mat = AgedSurfaces.serviced_metal(&"blue", 1.85)
	_base_steel_mat = _make_mat("21222d", 0.52, 0.34, &"brushed", 0.13)
	_steel_mat = AgedSurfaces.serviced_metal(&"steel", 1.62, Color("#dbddf7"))
	_steel_mat.metallic_specular = 0.52
	_bezel_metal_mat = AgedSurfaces.serviced_metal(&"gunmetal", 2.53)
	_bezel_metal_mat.metallic_specular = 0.36
	_liner_mat = _make_mat("121618", 0.70, 0.22, &"slot_powder", 0.08)
	_liner_mat.metallic_specular = 0.14
	_btn_bezel_chrome_mat = AgedSurfaces.polished_contact(AgedSurfaces.serviced_metal(&"steel", 3.0))
	_btn_bezel_chrome_mat.metallic_specular = 0.38
	_btn_bezel_brass_mat = AgedSurfaces.polished_contact(AgedSurfaces.serviced_metal(&"brass", 3.0, Color("#efe5da")))
	_btn_bezel_brass_mat.metallic_specular = 0.42
	_chrome_mat = AgedSurfaces.serviced_metal(&"steel", 2.12, Color("#eceeff"))
	_brass_mat = AgedSurfaces.serviced_metal(&"brass", 2.26, Color("#eddac6"))
	_brass_mat.metallic_specular = 0.30
	_brass_bezel_mat = AgedSurfaces.serviced_metal(&"brass", 3.42, Color("#e0cdbc"))
	_brass_bezel_mat.metallic_specular = 0.24
	_well_mat = _make_mat("080b0c", 0.94, 0.02)
	_well_mat.metallic_specular = 0.06

	_reel_mask_mat = StandardMaterial3D.new()
	_reel_mask_mat.albedo_color = Color("#121719")
	_reel_mask_mat.roughness = 0.42
	_reel_mask_mat.metallic = 0.16

	_polymer_mat = _make_mat("242829", 0.70, 0.04, &"polymer", 0.14)
	_rubber_mat = _make_mat("16191a", 0.90, 0.0, &"rubber_rib", 0.22)
	_leather_mat = _make_mat("7c3840", 0.68, 0.02, &"slot_leather", 0.32)
	_leather_mat.clearcoat_enabled = true
	_leather_mat.clearcoat = 0.07
	_leather_mat.clearcoat_roughness = 0.44
	_stitch_mat = _make_mat("d39c64", 0.70, 0.04)

	_crimson_lit = RoomNeon.tube(GameModeRegistry.MODE_SLOT_MACHINE, -1, 1.04)
	_amber_lit = RoomNeon.tube(GameModeRegistry.MODE_SLOT_MACHINE, 1, 0.98)
	_mint_lit = _make_lit(MINT_VFD, 0.95)
	_mint_lit.roughness = 0.16
	_mint_soft_lit = _make_lit(Color("#24a84d"), 0.55)
	_mint_soft_lit.roughness = 0.20
	_green_led_mat = _make_lit(GREEN_LED, 1.45)
	_bill_amber_led = _make_lit(AMBER_NEON, 0.98)
	_tito_led_mat = _make_lit(GREEN_LED, 1.35)
	_bill_paper_mat = _make_bill_clip_mat(Color("e7edbd"), 0.0)
	_bill_ink_mat = _make_bill_clip_mat(Color("104635"), 0.0)

	_marquee_phase_mats.clear()
	for p: int in range(3):
		var bm: StandardMaterial3D = _make_lit(WARM_BULB, 1.10 if p == 0 else 0.22)
		bm.roughness = 0.14
		_marquee_phase_mats.append(bm)

	_lever_knob_default_mat = StandardMaterial3D.new()
	_lever_knob_default_mat.albedo_color = Color("#e41b3d")
	_lever_knob_default_mat.roughness = 0.34
	_lever_knob_default_mat.metallic = 0.16
	_lever_knob_default_mat.clearcoat_enabled = true
	_lever_knob_default_mat.clearcoat = 0.48
	_lever_knob_default_mat.clearcoat_roughness = 0.23
	_lever_knob_default_mat.emission_enabled = true
	_lever_knob_default_mat.emission = Color("#ff2e63")
	_lever_knob_default_mat.emission_energy_multiplier = 0.10
	_lever_knob_default_mat.detail_enabled = true
	_lever_knob_default_mat.detail_albedo = AgedSurfaces.scuffed_acrylic()

	_lever_knob_gem_mat = _make_mat("00b798", 0.14, 0.54, &"brushed")
	_lever_knob_gem_mat.emission_enabled = true
	_lever_knob_gem_mat.emission = Color("#00b198")
	_lever_knob_gem_mat.emission_energy_multiplier = 0.45

	_slot_cap_tex = _surfaces.slot_button_cap_texture(Vector2i(256, 256))
	_win_aura_tex = _surfaces.win_cell_aura(Vector2i(128, 128))
	_btn_under_glow_tex = _surfaces.button_under_glow(Vector2i(128, 64))

	_reel_vignette_mat = StandardMaterial3D.new()
	_reel_vignette_mat.albedo_texture = _surfaces.reel_drum_depth_vignette(Vector2i(256, 256))
	_reel_vignette_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_reel_vignette_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_reel_vignette_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_reel_vignette_mat.render_priority = 0

	# 高度克制的滚轮窗光学防护玻璃微反光/边缘微折射层（绝不发灰发雾、无白斑、不遮图标清晰度）
	_glass_lens_mat = StandardMaterial3D.new()
	_glass_lens_mat.albedo_texture = _surfaces.reel_glass_sheen(Vector2i(256, 160))
	_glass_lens_mat.albedo_color = Color(0.86, 0.92, 1.0, 0.34)
	_glass_lens_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass_lens_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glass_lens_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glass_lens_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_glass_lens_mat.render_priority = 3

	_near_miss_mat = _make_lit(GOLD_BRIGHT, 1.75)

	# 主 CRT / 迷你 CRT 黑客磷光绿扫描线荧光底板材质
	var vfd_tex: ImageTexture = _surfaces.vfd_backdrop(Vector2i(512, 160))
	_vfd_back_mat = StandardMaterial3D.new()
	_vfd_back_mat.albedo_color = Color(0.10, 0.34, 0.16)
	_vfd_back_mat.albedo_texture = vfd_tex
	_vfd_back_mat.emission_enabled = true
	_vfd_back_mat.emission = Color("#1e7d36")
	_vfd_back_mat.emission_texture = vfd_tex
	_vfd_back_mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_vfd_back_mat.emission_energy_multiplier = 0.68
	_vfd_back_mat.roughness = 0.48
	_vfd_back_mat.metallic_specular = 0.14

	var mini_vfd_tex: ImageTexture = _surfaces.vfd_backdrop(Vector2i(256, 192))
	_mini_vfd_back_mat = StandardMaterial3D.new()
	_mini_vfd_back_mat.albedo_color = Color(0.10, 0.34, 0.16)
	_mini_vfd_back_mat.albedo_texture = mini_vfd_tex
	_mini_vfd_back_mat.emission_enabled = true
	_mini_vfd_back_mat.emission = Color("#1e7d36")
	_mini_vfd_back_mat.emission_texture = mini_vfd_tex
	_mini_vfd_back_mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_mini_vfd_back_mat.emission_energy_multiplier = 0.72
	_mini_vfd_back_mat.roughness = 0.46
	_mini_vfd_back_mat.metallic_specular = 0.14

	_vfd_glass_sheen = StandardMaterial3D.new()
	_vfd_glass_sheen.albedo_texture = _surfaces.acrylic_sheen(Vector2i(256, 96), 0.12, 0.06)
	_vfd_glass_sheen.albedo_color = Color(0.34, 0.98, 0.60, 0.52)
	_vfd_glass_sheen.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_vfd_glass_sheen.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_vfd_glass_sheen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_vfd_glass_sheen.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_vfd_glass_sheen.render_priority = 1

	_art_glass_sheen = StandardMaterial3D.new()
	_art_glass_sheen.albedo_texture = AgedSurfaces.smoked_glass()
	_art_glass_sheen.albedo_color = Color(Color.WHITE, 0.24)
	_art_glass_sheen.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_art_glass_sheen.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	_art_glass_sheen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_art_glass_sheen.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_art_glass_sheen.render_priority = 1

	_tito_slip_mat = StandardMaterial3D.new()
	_tito_slip_mat.albedo_texture = _surfaces.tito_slip_texture(Vector2i(256, 128))
	_tito_slip_mat.roughness = 0.62
	_tito_slip_mat.emission_enabled = true
	_tito_slip_mat.emission = Color("#fff4d4")
	_tito_slip_mat.emission_texture = _tito_slip_mat.albedo_texture
	_tito_slip_mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_tito_slip_mat.emission_energy_multiplier = 0.24

	_candle_amber_mat = StandardMaterial3D.new()
	_candle_amber_mat.albedo_color = Color("#ffd23f")
	_candle_amber_mat.roughness = 0.14
	_candle_amber_mat.metallic_specular = 0.55
	_candle_amber_mat.clearcoat_enabled = true
	_candle_amber_mat.clearcoat = 0.85
	_candle_amber_mat.clearcoat_roughness = 0.08
	_candle_amber_mat.emission_enabled = true
	_candle_amber_mat.emission = AMBER_NEON
	_candle_amber_mat.emission_energy_multiplier = 0.46

	_candle_crimson_mat = StandardMaterial3D.new()
	_candle_crimson_mat.albedo_color = Color("#ff3fa4")
	_candle_crimson_mat.roughness = 0.14
	_candle_crimson_mat.metallic_specular = 0.55
	_candle_crimson_mat.clearcoat_enabled = true
	_candle_crimson_mat.clearcoat = 0.85
	_candle_crimson_mat.clearcoat_roughness = 0.08
	_candle_crimson_mat.emission_enabled = true
	_candle_crimson_mat.emission = CRIMSON_NEON
	_candle_crimson_mat.emission_energy_multiplier = 0.20

	_marquee_wash_mat = _make_lit(AMBER_NEON, 0.65)
	_hopper_strip_mat = _make_lit(AMBER_NEON, 0.95)


func _mount_procedural_rig() -> void:
	var builder: CabinetBuilder = CabinetBuilder.new()
	# 电路板紧邻霓虹灯，哑光阻焊层压住直射高光。
	var pcb: StandardMaterial3D = _make_mat("12483e", 0.68, 0.06)
	pcb.metallic_specular = 0.10
	var mats_dict: Dictionary = {
		&"shell": _shell_mat,
		&"pcb": pcb,
		&"insulation": _make_mat("ff990e", 0.46, 0.08),
		&"splice_red": _make_mat("eb1736", 0.38, 0.05),
		&"screen": _vfd_back_mat,
		&"panel": _panel_mat,
		&"base_steel": _base_steel_mat,
		&"champagne": AgedSurfaces.serviced_metal(&"brass", 2.75),
		&"satin": AgedSurfaces.serviced_metal(&"steel", 2.35),
		&"oxblood": AgedSurfaces.serviced_metal(&"enamel", 1.73),
		&"steel": _steel_mat,
		&"bezel": _bezel_metal_mat,
		&"liner": _liner_mat,
		&"chrome": _chrome_mat,
		&"brass": _brass_mat,
		&"brass_bezel": _brass_bezel_mat,
		&"well": _well_mat,
		&"reel_mask": _reel_mask_mat,
		&"polymer": _polymer_mat,
		&"rubber": _rubber_mat,
		&"leather": _leather_mat,
		&"stitch": _stitch_mat,
		&"knob_red": _lever_knob_default_mat,
	}
	var built: Dictionary = builder.build_cabinet(self, _geo, mats_dict)
	_rig_root = built["rig_root"] as Node3D
	_drive_loom = built["drive_loom"] as MeshInstance3D
	_build_bypass_display(built["bypass"] as Node3D)
	_build_broken_seal()
	_lever_pivot = built["lever_pivot"] as Node3D
	_lever_knob = built["lever_knob"] as MeshInstance3D
	_mechanisms.build(_rig_root, _lever_pivot, _lever_knob, mats_dict, _marquee_phase_mats, _hopper_strip_mat)
	_build_ghost_deck(mats_dict)
	_candle_root = built.get("candle_root") as Node3D
	_candle_amber_lens = built.get("candle_amber") as MeshInstance3D
	_candle_crimson_lens = built.get("candle_crimson") as MeshInstance3D
	if _candle_amber_lens != null:
		_candle_amber_lens.material_override = _candle_amber_mat
	if _candle_crimson_lens != null:
		_candle_crimson_lens.material_override = _candle_crimson_mat
	if _candle_root != null:
		_candle_amber_halo = _halo(_candle_root, Vector3(0.0, 0.038, 0.034), Vector2(0.145, 0.095), AMBER_NEON)
		_candle_amber_halo.material_override.albedo_color.a = 0.20
		_candle_crimson_halo = _halo(_candle_root, Vector3(0.0, 0.077, 0.034), Vector2(0.135, 0.090), CRIMSON_NEON)
		_candle_crimson_halo.material_override.albedo_color.a = 0.08
		_candle_light = OmniLight3D.new()
		_candle_light.visible = false
		_candle_light.name = "TopperCandleLight"
		_candle_light.position = Vector3(0.0, 0.068, 0.085)
		_candle_light.light_color = AMBER_NEON
		_candle_light.light_energy = 0.14
		_candle_light.omni_range = 0.95
		_candle_light.shadow_enabled = false
		_candle_root.add_child(_candle_light)

	var built_drums: Array = built["reel_drums"] as Array
	_reel_drums.clear()
	_reel_print = StandardMaterial3D.new()
	var fallback: ImageTexture = ReelPrint.create_reel_fallback_texture()
	_reel_print.albedo_color = Color.WHITE
	_reel_print.albedo_texture = fallback
	_reel_print.roughness = 0.52
	_reel_print.metallic = 0.0
	_reel_print.metallic_specular = 0.12
	_reel_print.emission_enabled = true
	_reel_print.emission = Color.WHITE
	_reel_print.emission_texture = fallback
	_reel_print.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_reel_print.emission_energy_multiplier = 0.44
	_reel_print.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	for i: int in range(SlotMachineConfig.REEL_COUNT):
		var drum: MeshInstance3D = built_drums[i] as MeshInstance3D if i < built_drums.size() else null
		_reel_drums.append(drum)
		if drum != null:
			ReelPrint.map_drum_to_atlas(drum, i)
			drum.set_surface_override_material(0, _reel_print)
			drum.set_surface_override_material(1, _bezel_metal_mat)


func _build_ghost_deck(mats_dict: Dictionary) -> void:
	var recorder: Node3D = Node3D.new()
	recorder.name = "GhostDeck"
	recorder.position = Vector3(-0.726, 0.542, 0.449)
	recorder.rotation.z = -0.052
	# 抵消柜体横向拉伸，保持盘芯为圆形。
	recorder.scale.x = 1.0 / _rig_root.global_basis.x.length()
	_rig_root.add_child(recorder)
	var lamp: StandardMaterial3D = _make_lit(Color("#ff162e"), 0.06)
	lamp.albedo_color = Color("#62111d")
	var glow: MeshInstance3D = _halo(recorder, Vector3(-0.062, -0.080, 0.058), Vector2(0.111, 0.111), Color("#ff152b"))
	_mechanisms.build_recorder(recorder, mats_dict, lamp, glow.material_override as StandardMaterial3D)
	var tape_label: Label3D = _mono_label(recorder, Vector3(-0.006, 0.087, 0.051), "GHOST", 0.031, Color("#160d15"))
	tape_label.rotation.z = 0.046
	_mono_label(recorder, Vector3(-0.023, -0.080, 0.049), "REC", 0.025, Color("#ffe1c2"))


# 只读滚筒运动状态。三段信号条依次停止跳动，补转时只响应第三轴。
func _build_bypass_display(board: Node3D) -> void:
	var emblem: Image = Image.create(11, 11, false, Image.FORMAT_RGBA8)
	var rows: Array[int] = [
		0b00011111000, 0b00111111100, 0b01111111110, 0b11111111111,
		0b11011111011, 0b10001110001, 0b10000100001, 0b01111011110,
		0b00110101100, 0b00011111000, 0b00010101000,
	]
	for y: int in range(rows.size()):
		for x: int in range(11):
			if (rows[y] & (1 << x)) != 0:
				emblem.set_pixel(x, y, MINT_VFD)
	var mark: StandardMaterial3D = StandardMaterial3D.new()
	mark.albedo_texture = ImageTexture.create_from_image(emblem)
	mark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mark.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_mesh(board, Vector3(-0.057, 0.027, 0.050), _geo.quad(Vector2(0.061, 0.072)), mark)
	_mono_label(board, Vector3(0.031, 0.046, 0.050), "BYPASS", 0.030, TEXT_WHITE)
	var glow: MeshInstance3D = _halo(board, Vector3(0, 0.026, 0.053), Vector2(0.24, 0.145), MINT_VFD)
	(glow.material_override as StandardMaterial3D).albedo_color.a = 0.32
	for i: int in range(SlotMachineConfig.REEL_COUNT):
		var lamp: StandardMaterial3D = _make_lit(Color("#2df993"), 0.30)
		var bar: MeshInstance3D = _box(board, Vector3(-0.005 + 0.036 * i, 0.006, 0.051), Vector3(0.028, 0.009, 0.002), lamp, 0.001)
		_bypass_bars.append(bar)


func _update_bypass_display() -> void:
	if not _is_spinning and not _bypass_running:
		return
	_bypass_running = _is_spinning
	for i: int in range(_bypass_bars.size()):
		var bar: MeshInstance3D = _bypass_bars[i]
		var moving: bool = _is_spinning and (not _reel_stopped_flags[i] or (_oil_respin and i == 2))
		var pulse: float = 0.5 + 0.5 * sin(_reel_angles[i] * 2.0) if moving else 0.0
		bar.scale.y = 1.0 + 2.7 * pulse
		(bar.material_override as StandardMaterial3D).emission_energy_multiplier = 0.30 + pulse * 1.5


# 斜贴在赔率板与接币盘的开合缝上。撕裂处露出下方的机壳和暗缝。
func _build_broken_seal() -> void:
	var paper: Image = Image.create(320, 96, false, Image.FORMAT_RGBA8)
	var ink: Color = Color("#23121d")
	paper.fill(Color("#f8b44d"))
	for x: int in range(245, 309):
		if x % 11 < 4 or x % 17 < 3:
			paper.fill_rect(Rect2i(x, 19, 1, 59), ink)
	for y: int in range(13):
		for x: int in range(0, 320, 32):
			paper.fill_rect(Rect2i(x + y, y, 16, 1), ink)
			paper.fill_rect(Rect2i(x + 12 - y, 83 + y, 16, 1), ink)
	for y: int in range(96):
		var split: int = 209 + (y * 3 % 19) + floori(y * 0.2)
		paper.fill_rect(Rect2i(split, y, 13, 1), Color.TRANSPARENT)
	paper.generate_mipmaps()
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(paper)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.roughness = 0.82
	var seal: MeshInstance3D = _mesh(_rig_root, Vector3(0.442, 0.431, 0.460), _geo.quad(Vector2(0.176, 0.058)), mat)
	seal.name = "BrokenSeal"
	seal.rotation.z = 0.13
	_mono_label(seal, Vector3(-0.029, 0, 0.001), "VOID", 0.038, ink)


func _build_neon_and_marquee() -> void:
	# 灯管沿用顶灯的左右分色。光晕铺到面板上，亮芯留在卡箍后方。
	for side: int in [-1, 1]:
		var rx: float = float(side) * 0.615
		var lit_mat: StandardMaterial3D = _crimson_lit if side < 0 else _amber_lit
		var halo_col: Color = RoomNeon.hue(GameModeRegistry.MODE_SLOT_MACHINE, side)
		_rod(_static_decor_root, Vector3(rx, 0.195, 0.456), Vector3(rx, 1.882, 0.456), 0.0115, lit_mat)
		var core: StandardMaterial3D = _make_lit(lit_mat.emission.lerp(Color.WHITE, 0.32), 0.94)
		_rod(_static_decor_root, Vector3(rx, 0.195, 0.467), Vector3(rx, 1.882, 0.467), 0.0036, core)
		# 近距离侧光只覆盖滚筒与线束，不照亮隔壁机台。
		var bounce: OmniLight3D = OmniLight3D.new()
		bounce.position = Vector3(rx * 0.92, 1.365, 0.635)
		bounce.light_color = halo_col
		bounce.light_energy = 0.72
		bounce.light_specular = 0.32
		bounce.omni_range = 0.62
		bounce.visible = false
		add_child(bounce)
		_rail_lights.append(bounce)
		var rail_halo: MeshInstance3D = _halo(self, Vector3(rx, 1.045, 0.479), Vector2(0.245, 2.38), halo_col)
		(rail_halo.material_override as StandardMaterial3D).albedo_color = Color(Color.WHITE, 0.40)
		if side < 0:
			_left_rail_halo = rail_halo
		else:
			_right_rail_halo = rail_halo

	# 2) 霓虹招牌（贴合略收窄上箱 1.044×0.172）
	var mq_cy: float = CabinetBuilder.MARQUEE_Y
	var mq_mat: StandardMaterial3D = StandardMaterial3D.new()
	mq_mat.albedo_texture = ReelPrint.create_marquee_fallback_texture()
	mq_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mq_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_marquee_print = mq_mat

	var art: MeshInstance3D = _mesh(self, Vector3(0.0, mq_cy, 0.448), _geo.quad(Vector2(1.044, 0.172)), mq_mat)
	art.name = "MarqueeArtwork"
	var mq_sheen: MeshInstance3D = _mesh(self, Vector3(0.0, mq_cy, 0.4525), _geo.quad(Vector2(1.044, 0.172)), _art_glass_sheen)
	mq_sheen.name = "MarqueeGlassSheen"
	mq_sheen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 招牌暖白灯泡与转轮下沿共用三相指示灯材质。
	var bulb_dome: Mesh = _geo.dome(0.0072, 0.0062, 12, 4)
	var sockets: Array[Vector3] = CabinetBuilder.marquee_sockets()
	for i: int in range(sockets.size()):
		# 两只坏灯泡已拆掉，留下原灯座。
		if i == 1 or i == 10:
			_rod(_static_decor_root, sockets[i], sockets[i] + Vector3.BACK * 0.005, 0.007, _well_mat)
			continue
		var pos: Vector3 = sockets[i] + Vector3.BACK * 0.004
		var bulb: MeshInstance3D = _mesh(_static_decor_root, pos, bulb_dome, _marquee_phase_mats[i % 3])
		bulb.rotation.x = PI * 0.5

	# 顶箱下方柔和暗槽洗墙灯带（收于遮檐之下）
	_box(_static_decor_root, Vector3(0.0, 1.678, 0.456), Vector3(1.02, 0.005, 0.008), _marquee_wash_mat, 0.0015)
	var wash_halo: MeshInstance3D = _halo(self, Vector3(0.0, 1.678, 0.464), Vector2(1.06, 0.048), AMBER_NEON)
	(wash_halo.material_override as StandardMaterial3D).albedo_color.a = 0.22


func _build_reel_window_overlays() -> void:
	# 低强度冷白补光，保留符号本色。
	_bay_light = OmniLight3D.new()
	_bay_light.visible = false
	_bay_light.name = "ReelBayLight_Center"
	_bay_light.position = Vector3(0.0, REEL_CENTER_Y + 0.065, 0.68)
	_bay_light.light_color = Color("#e7dbff")
	_bay_light.light_energy = 0.34
	_bay_light.omni_range = 1.28
	_bay_light.shadow_enabled = false
	add_child(_bay_light)

	# 2) 三列静止贴合圆柱曲面的深腔卷入暗影罩（滚轮在其背后平滑转动，上下边缘自然卷入暗槽变暗）
	var drum_r: float = CabinetBuilder.REEL_RADIUS
	var drum_z: float = CabinetBuilder.REEL_Z
	var drum_w: float = CabinetBuilder.REEL_WIDTH
	var shade_lim: float = deg_to_rad(40.5)
	var shade_mesh: Mesh = _geo.cylindrical_patch(drum_r + 0.0024, drum_w + 0.002, -shade_lim, shade_lim, 24)
	for col: int in range(SlotMachineConfig.REEL_COUNT):
		var vig: MeshInstance3D = _mesh(self, Vector3(REEL_XS[col], REEL_CENTER_Y, drum_z), shade_mesh, _reel_vignette_mat)
		vig.name = "ReelDrumDepthShade_%d" % col
		vig.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 3) 中奖高亮 Layer 1（贴合滚筒曲面的非中奖格压暗）+ Layer 2a（贴合滚筒曲面的斜向霓虹扫光）
	_cell_dimmer_meshes.clear()
	_cell_dimmer_mats.clear()
	_cell_dimmer_tweens.clear()
	_cell_shimmer_meshes.clear()
	_cell_shimmer_mats.clear()
	var row_thetas: Array[float] = [STEP_ANGLE, 0.0, -STEP_ANGLE]
	var dim_half_th: float = STEP_ANGLE * 0.48
	var shim_half_th: float = STEP_ANGLE * 0.46
	var dim_meshes_by_row: Array[Mesh] = []
	var shim_meshes_by_row: Array[Mesh] = []
	for row: int in range(SlotMachineConfig.VISIBLE_ROWS):
		var th_c: float = row_thetas[row]
		dim_meshes_by_row.append(_geo.cylindrical_patch(drum_r + 0.0040, drum_w - 0.004, th_c - dim_half_th, th_c + dim_half_th, 10))
		shim_meshes_by_row.append(_geo.cylindrical_patch(drum_r + 0.0056, drum_w - 0.008, th_c - shim_half_th, th_c + shim_half_th, 10))

	for col: int in range(SlotMachineConfig.REEL_COUNT):
		var d_meshes: Array[MeshInstance3D] = []
		var d_mats: Array[StandardMaterial3D] = []
		var d_tweens: Array[Tween] = []
		var s_meshes: Array[MeshInstance3D] = []
		var s_mats: Array[ShaderMaterial] = []
		var col_origin: Vector3 = Vector3(REEL_XS[col], REEL_CENTER_Y, drum_z)
		for row: int in range(SlotMachineConfig.VISIBLE_ROWS):
			var dmat: StandardMaterial3D = StandardMaterial3D.new()
			dmat.albedo_color = Color(0.020, 0.014, 0.055, 0.0)
			dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			dmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			dmat.render_priority = 1
			var dm: MeshInstance3D = _mesh(self, col_origin, dim_meshes_by_row[row], dmat)
			dm.name = "CellDimmer_%d_%d" % [col, row]
			dm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			dm.visible = false
			d_meshes.append(dm)
			d_mats.append(dmat)
			d_tweens.append(null)

			var smat: ShaderMaterial = ShaderMaterial.new()
			smat.shader = WIN_SHIMMER_SHADER
			smat.set_shader_parameter("tint_color", Color("#ff2e63"))
			smat.set_shader_parameter("sweep_progress", -0.6)
			smat.set_shader_parameter("intensity", 0.90)
			smat.set_shader_parameter("border_glow", 0.36)
			smat.render_priority = 2
			var sm: MeshInstance3D = MeshInstance3D.new()
			sm.name = "CellShimmer_%d_%d" % [col, row]
			sm.position = col_origin
			sm.mesh = shim_meshes_by_row[row]
			sm.material_override = smat
			sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sm.visible = false
			add_child(sm)
			s_meshes.append(sm)
			s_mats.append(smat)
		_cell_dimmer_meshes.append(d_meshes)
		_cell_dimmer_mats.append(d_mats)
		_cell_dimmer_tweens.append(d_tweens)
		_cell_shimmer_meshes.append(s_meshes)
		_cell_shimmer_mats.append(s_mats)

	# 4) 左右集成式嵌入式线号灯柱（平时柔和色标清晰可读，中奖时鲜明点亮，MSDF 数字锐利不糊）
	_payline_badge_mats.clear()
	_payline_badge_labels.clear()
	_payline_badge_halos.clear()
	for line_idx: int in range(SlotMachineConfig.PAYLINE_COUNT):
		var col: Color = SlotMachineConfig.PAYLINE_COLORS[line_idx]
		var bmat: StandardMaterial3D = _make_lit(col.darkened(0.46), 0.34)
		bmat.emission = col
		bmat.roughness = 0.24
		_payline_badge_mats.append(bmat)
		_payline_badge_labels.append([])
		_payline_badge_halos.append([])

	var dys: Array[float] = CabinetBuilder.PAYLINE_DYS
	var left_specs: Array[Array] = [
		[3, dys[0]],
		[1, dys[1]],
		[0, dys[2]],
		[2, dys[3]],
		[4, dys[4]],
	]
	var right_specs: Array[Array] = [
		[4, dys[0]],
		[1, dys[1]],
		[0, dys[2]],
		[2, dys[3]],
		[3, dys[4]],
	]
	var col_x: float = CabinetBuilder.PAYLINE_COL_X
	for pair: Array in [[-col_x, left_specs], [col_x, right_specs]]:
		var sx: float = float(pair[0])
		var specs: Array = pair[1] as Array
		for item: Array in specs:
			var l_idx: int = int(item[0])
			var dy: float = float(item[1])
			var by: float = REEL_CENTER_Y + dy
			var lcol: Color = SlotMachineConfig.PAYLINE_COLORS[l_idx]
			_box(self, Vector3(sx, by, 0.4576), Vector3(0.032, 0.020, 0.0028), _payline_badge_mats[l_idx], 0.0006)
			var num_lbl: Label3D = _btn_label(self, Vector3(sx, by, 0.4602), "%d" % (l_idx + 1), 0.0185, Color("#efeaf8"), 10)
			num_lbl.outline_modulate = Color(0.04, 0.03, 0.08, 0.92)
			(_payline_badge_labels[l_idx] as Array).append(num_lbl)

			var b_halo: MeshInstance3D = _halo(self, Vector3(sx, by, 0.4615), Vector2(0.076, 0.056), lcol)
			b_halo.visible = false
			(_payline_badge_halos[l_idx] as Array).append(b_halo)

	# 5) 5 条贴合圆柱滚筒曲面的空心霓虹中奖框（完全贴弧、零遮挡、零穿模）
	_payline_nodes.clear()
	_payline_mats.clear()
	_payline_core_mats.clear()
	_payline_aura_mats.clear()
	_payline_cell_nodes.clear()
	var cell_half_th: float = STEP_ANGLE * 0.465

	for line_idx: int in range(SlotMachineConfig.PAYLINES.size()):
		var rows: Array = SlotMachineConfig.PAYLINES[line_idx]
		var col: Color = SlotMachineConfig.PAYLINE_COLORS[line_idx]
		var pmat: StandardMaterial3D = _make_lit(col, 1.48)
		pmat.roughness = 0.16
		_payline_mats.append(pmat)

		var core_col: Color = col.lerp(Color("#fff9eb"), 0.34)
		var core_mat: StandardMaterial3D = _make_lit(core_col, 1.45)
		core_mat.roughness = 0.14
		_payline_core_mats.append(core_mat)

		var aura_mat: StandardMaterial3D = StandardMaterial3D.new()
		aura_mat.albedo_color = Color(col.r, col.g, col.b, 0.44)
		aura_mat.albedo_texture = _win_aura_tex
		aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		aura_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		aura_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		aura_mat.render_priority = 2
		_payline_aura_mats.append(aura_mat)

		var line_root: Node3D = Node3D.new()
		line_root.name = "Payline_%d" % line_idx
		line_root.visible = false
		add_child(line_root)

		var r_frame: float = drum_r + 0.0072 + float(line_idx) * 0.00045
		var cells_for_line: Array[Node3D] = []
		for r_i: int in range(3):
			var row_idx: int = int(rows[r_i])
			var th_c: float = row_thetas[row_idx]
			var cell_node: Node3D = Node3D.new()
			cell_node.name = "CellHighlight_%d" % r_i
			cell_node.position = Vector3(REEL_XS[r_i], REEL_CENTER_Y, drum_z)
			line_root.add_child(cell_node)

			# 贴弧空心细窄霓虹主框（紧扣滚筒曲面，完整保留符号清晰度）
			var border_m: Mesh = _geo.curved_cell_border(r_frame, drum_w - 0.008, 0.0058, th_c - cell_half_th, th_c + cell_half_th, 0.019, 10)
			var bm: MeshInstance3D = _mesh(cell_node, Vector3.ZERO, border_m, pmat)
			bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

			# 贴弧空心外溢柔光带（中心通透绝不发白遮挡符号）
			var aura_patch: Mesh = _geo.cylindrical_patch(r_frame + 0.0008, drum_w + 0.012, th_c - cell_half_th - 0.025, th_c + cell_half_th + 0.025, 10)
			var aura_m: MeshInstance3D = _mesh(cell_node, Vector3.ZERO, aura_patch, aura_mat)
			aura_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

			# 四角高光微提亮边角（贴合圆柱曲面）
			var corner_r: float = r_frame + 0.0006
			var corner_span_th: float = 0.055
			var corner_span_w: float = 0.026
			for cy_s: int in [-1, 1]:
				var th_edge: float = th_c + float(cy_s) * cell_half_th
				var th_a: float = th_edge - corner_span_th if cy_s > 0 else th_edge
				var th_b: float = th_edge if cy_s > 0 else th_edge + corner_span_th
				var top_strip_a: float = th_edge - 0.012 if cy_s > 0 else th_edge
				var top_strip_b: float = th_edge if cy_s > 0 else th_edge + 0.012
				for cx_s: int in [-1, 1]:
					var hw_c: float = (drum_w - 0.007) * 0.5
					var x_a: float = (hw_c - corner_span_w) if cx_s > 0 else -hw_c
					var x_b: float = hw_c if cx_s > 0 else (-hw_c + corner_span_w)
					var vx_a: float = (hw_c - 0.0042) if cx_s > 0 else -hw_c
					var vx_b: float = hw_c if cx_s > 0 else (-hw_c + 0.0042)
					var hc_mesh: Mesh = _geo.cylindrical_patch(corner_r, x_b - x_a, top_strip_a, top_strip_b, 2)
					var hcm: MeshInstance3D = _mesh(cell_node, Vector3((x_a + x_b) * 0.5, 0.0, 0.0), hc_mesh, core_mat)
					hcm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					var vc_mesh: Mesh = _geo.cylindrical_patch(corner_r, vx_b - vx_a, th_a, th_b, 4)
					var vcm: MeshInstance3D = _mesh(cell_node, Vector3((vx_a + vx_b) * 0.5, 0.0, 0.0), vc_mesh, core_mat)
					vcm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

			cells_for_line.append(cell_node)
		_payline_cell_nodes.append(cells_for_line)
		_payline_nodes.append(line_root)

	# 6) 高度克制的滚轮窗防护玻璃（嵌于深色内衬框内 z = 0.4525，位于所有曲面中奖层前方）
	var glass: MeshInstance3D = _mesh(
		self,
		Vector3(0.0, REEL_CENTER_Y, 0.4525),
		_geo.quad(Vector2(CabinetBuilder.REEL_OPEN_W + 0.002, CabinetBuilder.REEL_OPEN_H + 0.002)),
		_glass_lens_mat
	)
	glass.name = "ReelWindowGlass"
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 7) 第 3 列高奖听牌聚焦贴弧光框 + 局部聚光灯（精准包覆右列圆柱滚筒）
	var nm_lim: float = deg_to_rad(36.0)
	_near_miss_frame = _mesh(
		self,
		Vector3(REEL_XS[2], REEL_CENTER_Y, drum_z),
		_geo.curved_cell_border(drum_r + 0.0102, drum_w + 0.004, 0.0075, -nm_lim, nm_lim, 0.024, 18),
		_near_miss_mat
	)
	_near_miss_frame.name = "NearMissFocusFrame"
	_near_miss_frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_near_miss_frame.visible = false

	_near_miss_light = OmniLight3D.new()
	_near_miss_light.name = "NearMissSpotlight"
	_near_miss_light.position = Vector3(REEL_XS[2], REEL_CENTER_Y, 0.56)
	_near_miss_light.light_color = GOLD_BRIGHT
	_near_miss_light.light_energy = 1.45
	_near_miss_light.omni_range = 0.68
	_near_miss_light.visible = false
	add_child(_near_miss_light)


func _build_mid_waist_instrument_belt() -> void:
	# --- A) 左侧 TITO 凭条打印机（x = -0.445，统一黑客绿终端标识） ---
	var tx: float = -0.445
	_mono_label(self, Vector3(tx - 0.014, BELT_CENTER_Y + 0.054, 0.464), "TITO", 0.023, MINT_VFD)
	var tito_led: MeshInstance3D = _mesh(self, Vector3(tx + 0.076, BELT_CENTER_Y + 0.054, 0.464), _geo.dome(0.0040, 0.0038, 10, 4), _tito_led_mat)
	tito_led.rotation.x = PI * 0.5
	var tito_rim_mat: StandardMaterial3D = _make_lit(AMBER_NEON, 0.88)
	tito_rim_mat.roughness = 0.16
	_tito_slot_rim = _mesh(
		self,
		Vector3(tx, BELT_CENTER_Y + 0.002, 0.463),
		_geo.rounded_bezel_frame(Vector2(0.162, 0.020), Vector2(0.148, 0.009), 0.007, 0.005, 0.0025, 0.0012, 5),
		tito_rim_mat
	)
	_tito_slot_rim.name = "TitoSlotRim"
	_cap_base_albedo[_tito_slot_rim] = AMBER_NEON
	_cap_base_emission[_tito_slot_rim] = AMBER_NEON
	_cap_base_glow[_tito_slot_rim] = 0.88
	_cap_hover_glow[_tito_slot_rim] = 1.65
	_tito_cashout_label = _mono_label(self, Vector3(tx, BELT_CENTER_Y - 0.058, 0.462), "CASHOUT 退票", 0.0185, MINT_VFD)
	_cap_caption_labels[_tito_slot_rim] = [[_tito_cashout_label, MINT_VFD]]
	_attach_pickable_area(
		self,
		"TitoSlotArea",
		Vector3(tx, BELT_CENTER_Y - 0.004, 0.468),
		Vector3(0.185, 0.145, 0.026),
		_tito_slot_rim,
		_on_tito_slot_clicked,
		false
	)

	# --- B) 中央黑客 CRT 绿磷终端仪表窗（x = -0.088，扫描线 + 等宽字体 + > 命令行提示符 + 中奖反显高亮） ---
	var vx: float = -0.088
	var vfd_bg: MeshInstance3D = _mesh(self, Vector3(vx, BELT_CENTER_Y, 0.4488), _geo.quad(Vector2(0.416, 0.142)), _vfd_back_mat)
	vfd_bg.name = "MainVfdBackdrop"
	vfd_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var phosphor: MeshInstance3D = _halo(self, Vector3(vx, BELT_CENTER_Y, 0.479), Vector2(0.54, 0.245), MINT_VFD)
	(phosphor.material_override as StandardMaterial3D).albedo_color.a = 0.18
	_box(_static_decor_root, Vector3(vx, BELT_CENTER_Y + 0.066, 0.4502), Vector3(0.398, 0.0024, 0.003), _mint_soft_lit, 0.0005)

	# 中奖时亮绿底块（BLEND_MODE_MIX 实体终端反显块，配深黑字体）
	_vfd_win_bg_mat = StandardMaterial3D.new()
	_vfd_win_bg_mat.albedo_color = Color(0.24, 1.0, 0.54, 0.0)
	_vfd_win_bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_vfd_win_bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_vfd_win_bg_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	_vfd_win_bg_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var vfd_win_bg: MeshInstance3D = _mesh(self, Vector3(vx + 0.140, BELT_CENTER_Y + 0.015, 0.4504), _geo.quad(Vector2(0.126, 0.056)), _vfd_win_bg_mat)
	vfd_win_bg.name = "VfdWinHighlightBg"
	vfd_win_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_mono_label(self, Vector3(vx - 0.140, BELT_CENTER_Y + 0.050, 0.4518), "CREDIT", 0.022, CRT_HEADER)
	_vfd_credit_label = _mono_label(self, Vector3(vx - 0.140, BELT_CENTER_Y + 0.014, 0.4518), "$0", 0.038, MINT_VFD)
	_mono_label(self, Vector3(vx + 0.002, BELT_CENTER_Y + 0.050, 0.4518), "BET", 0.022, CRT_HEADER)
	_vfd_bet_label = _mono_label(self, Vector3(vx + 0.002, BELT_CENTER_Y + 0.014, 0.4518), "$5", 0.038, MINT_VFD)
	_mono_label(self, Vector3(vx + 0.142, BELT_CENTER_Y + 0.050, 0.4518), "WIN", 0.022, CRT_HEADER)
	_vfd_win_label = _mono_label(self, Vector3(vx + 0.142, BELT_CENTER_Y + 0.014, 0.4524), "$0", 0.038, CRT_HEADER)
	_mono_label(self, Vector3(vx - 0.188, BELT_CENTER_Y - 0.048, 0.4518), ">", 0.023, MINT_VFD)
	_status_label = _mono_label(self, Vector3(vx - 0.004, BELT_CENTER_Y - 0.048, 0.4518), "READY • PULL OR [SPACE]", VFD_STATUS_HEIGHT, MINT_VFD)
	_crt_cursor_label = _mono_label(self, Vector3(vx + 0.188, BELT_CENTER_Y - 0.048, 0.4518), "█", 0.020, MINT_VFD)

	# 略微鼓起的 CRT 玻璃，弧面两端坐入边框，字层留在玻璃后。
	var lens: Mesh = _geo.cylindrical_patch(0.30, 0.416, -0.238, 0.238, 12)
	var vfd_glass: MeshInstance3D = _mesh(self, Vector3(vx, BELT_CENTER_Y, 0.163), lens, _vfd_glass_sheen)
	vfd_glass.name = "VfdGlassReflection"
	vfd_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# --- C) 右侧撕撕乐同款 MEI/ICT 商用纸币校验器（x = +0.360） ---
	var bx: float = 0.360
	_label(self, Vector3(bx - 0.034, BELT_CENTER_Y + 0.068, 0.464), "INSERT BILL", 0.021, MINT_VFD)
	var led_g: MeshInstance3D = _mesh(_static_decor_root, Vector3(bx + 0.078, BELT_CENTER_Y + 0.068, 0.464), _geo.dome(0.0036, 0.0035, 10, 4), _green_led_mat)
	led_g.rotation.x = PI * 0.5
	var led_a: MeshInstance3D = _mesh(_static_decor_root, Vector3(bx + 0.099, BELT_CENTER_Y + 0.068, 0.464), _geo.dome(0.0036, 0.0035, 10, 4), _bill_amber_led)
	led_a.rotation.x = PI * 0.5

	# $100 大面额双黄巡检状态灯 + 紫外青绿扫描束 + 赠额金粒（购买 high_bill_module 后激活）
	_high_bill_led_mat = _make_mat("3c3322", 0.32, 0.12)
	_high_bill_led_b_mat = _make_mat("3c3322", 0.32, 0.12)
	var gold_led: MeshInstance3D = _mesh(self, Vector3(bx + 0.120, BELT_CENTER_Y + 0.068, 0.464), _geo.dome(0.0040, 0.0038, 10, 4), _high_bill_led_mat)
	gold_led.name = "HighBillGoldLed"
	gold_led.rotation.x = PI * 0.5
	var gold_led_b: MeshInstance3D = _mesh(self, Vector3(bx - 0.116, BELT_CENTER_Y + 0.068, 0.464), _geo.dome(0.0040, 0.0038, 10, 4), _high_bill_led_b_mat)
	gold_led_b.name = "HighBillGoldLedB"
	gold_led_b.rotation.x = PI * 0.5
	_high_bill_led_halo = _halo(self, Vector3(bx + 0.120, BELT_CENTER_Y + 0.068, 0.470), Vector2(0.032, 0.032), GOLD_BRIGHT)
	_high_bill_led_halo.visible = false

	_high_bill_uv_bar_mat = _make_lit(Color("#45f7d4"), 0.65)
	_high_bill_uv_bar = _box(self, Vector3(bx, BELT_CENTER_Y + 0.046, 0.471), Vector3(0.204, 0.0036, 0.003), _high_bill_uv_bar_mat, 0.001)
	_high_bill_uv_bar.name = "HighBillUvBar"
	_high_bill_uv_bar.visible = false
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
	_high_bill_uv_sweep_mat.albedo_color = Color(0.32, 1.0, 0.84, 0.0)
	_high_bill_uv_sweep_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_high_bill_uv_sweep_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_high_bill_uv_sweep_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_high_bill_uv_sweep_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_high_bill_uv_sweep_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_high_bill_uv_sweep = _mesh(self, Vector3(bx, BELT_CENTER_Y + 0.035, 0.476), _geo.quad(Vector2(0.056, 0.034)), _high_bill_uv_sweep_mat)
	_high_bill_uv_sweep.name = "HighBillUvSweep"
	_high_bill_uv_sweep.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_high_bill_uv_sweep.visible = false

	_high_bill_reward = AccessoryProps.new().build_bill_reward(self)
	# Confine the award envelope strictly between the bill buttons (top y=0.992) and reel window frame (bottom y=1.110), clear of the VFD (x<=0.120).
	_high_bill_reward.position = Vector3(bx, BELT_CENTER_Y + 0.046, 0.492)
	_high_bill_reward.scale = Vector3.ONE * 0.0010

	# 可点击圆角薄荷绿 LED 吞钞框（点击直接投 $10，悬停高亮）
	var slot_mat: StandardMaterial3D = _make_lit(MINT_VFD, 0.85)
	slot_mat.roughness = 0.16
	var slot_rim: MeshInstance3D = _mesh(
		self,
		Vector3(bx, BELT_CENTER_Y + 0.035, 0.468),
		_geo.rounded_bezel_frame(Vector2(0.214, 0.019), Vector2(0.202, 0.009), 0.008, 0.0055, 0.0025, 0.0012, 6),
		slot_mat
	)
	slot_rim.name = "BillSlotRim"
	_cap_base_glow[slot_rim] = 0.85
	_cap_hover_glow[slot_rim] = 1.45
	_halo(self, Vector3(bx, BELT_CENTER_Y + 0.035, 0.473), Vector2(0.26, 0.054), MINT_VFD)
	_attach_pickable_area(self, "BillSlotArea", Vector3(bx, BELT_CENTER_Y + 0.028, 0.472), Vector3(0.24, 0.052, 0.024), slot_rim, _insert_bill.bind(10), false)

	# 居中单件无缝双层渐进 V 型导光箭（彻底零断缝，精准贴合 0.25 rad 承钞斜舌）
	var lead_chev: MeshInstance3D = _mesh(
		_static_decor_root,
		Vector3(bx, BELT_CENTER_Y + 0.0175, 0.4768),
		_geo.chevron_arrow(0.042, 0.0115, 0.0036, 0.0026, true),
		_mint_lit
	)
	lead_chev.rotation.x = 0.25
	var trail_chev: MeshInstance3D = _mesh(
		_static_decor_root,
		Vector3(bx, BELT_CENTER_Y + 0.0085, 0.4790),
		_geo.chevron_arrow(0.032, 0.0090, 0.0028, 0.0022, true),
		_mint_soft_lit
	)
	trail_chev.rotation.x = 0.25

	# 舒展 2×2 投钞面额键（深色机械键帽 + 黑客绿背光，行距 0.039m）
	_add_front_button(
		self, "Bill_10", Vector3(bx - 0.087, BELT_CENTER_Y - 0.024, 0.459),
		Vector2(0.150, 0.028), "$10", 0.024, _insert_bill.bind(10),
		Color("#25362d"), Color("#2eb85c"), false
	)
	_add_front_button(
		self, "Bill_20", Vector3(bx + 0.087, BELT_CENTER_Y - 0.024, 0.459),
		Vector2(0.150, 0.028), "$20", 0.024, _insert_bill.bind(20),
		Color("#25362d"), Color("#2eb85c"), false
	)
	_add_front_button(
		self, "Bill_50", Vector3(bx - 0.087, BELT_CENTER_Y - 0.063, 0.459),
		Vector2(0.150, 0.028), "$50", 0.024, _insert_bill.bind(50),
		Color("#25362d"), Color("#2eb85c"), false
	)

	# 大面额模块解锁后显示百元投钞键及实际赠送额度（未解锁使用规范锁定灰 #6B6B78）。
	_high_bill_blank_plate = Node3D.new()
	_high_bill_blank_plate.name = "HighBillBlankPlate"
	add_child(_high_bill_blank_plate)
	var locked_plate_mat: StandardMaterial3D = _make_mat("32333b", 0.68, 0.16, &"polymer", 0.10)
	_box(_high_bill_blank_plate, Vector3(bx + 0.087, BELT_CENTER_Y - 0.063, 0.462), Vector3(0.158, 0.036, 0.008), locked_plate_mat, 0.0025)
	var locked_lbl: Label3D = _btn_label(_high_bill_blank_plate, Vector3(bx + 0.087, BELT_CENTER_Y - 0.063, 0.467), "LOCKED", 0.019, LOCKED_GRAY.lightened(0.22), 10)
	locked_lbl.outline_modulate = Color(0.05, 0.06, 0.08, 0.94)

	_high_bill_btn_group = Node3D.new()
	_high_bill_btn_group.name = "HighBillGroup"
	_high_bill_btn_group.visible = false
	add_child(_high_bill_btn_group)
	_add_front_button(
		_high_bill_btn_group, "Bill_100", Vector3(bx + 0.087, BELT_CENTER_Y - 0.063, 0.459),
		Vector2(0.150, 0.028), "$100+%d" % Catalog.HIGH_BILL_BONUS_CREDIT, 0.023, _insert_bill.bind(100),
		Color("#854c08"), Color("#e89f20"), true
	)


func _build_control_deck_buttons() -> void:
	# 精确贴合 ControlDeck 58° 迎镜面顶面（距竖直 32°，局部 +Z 沿法线朝向镜头）
	var tilt_rad: float = CabinetBuilder.DECK_TILT_RAD
	var normal: Vector3 = Vector3(0.0, cos(tilt_rad), sin(tilt_rad))
	_deck_root = Node3D.new()
	_deck_root.name = "DeckButtonsRoot"
	_deck_root.position = CabinetBuilder.DECK_CENTER + normal * (CabinetBuilder.DECK_THICKNESS * 0.5)
	_deck_root.rotation.x = -(PI * 0.5 - tilt_rad)
	add_child(_deck_root)

	# 中央动态微型黑客 CRT 副屏（扫描线荧光底板 + 中奖反显底块 + 等宽绿磷读数）
	var mini_bg: MeshInstance3D = _mesh(_deck_root, Vector3(-0.072, 0.002, 0.0068), _geo.quad(Vector2(0.076, 0.066)), _mini_vfd_back_mat)
	mini_bg.name = "MiniVfdBackdrop"
	mini_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mini_vfd_win_bg_mat = StandardMaterial3D.new()
	_mini_vfd_win_bg_mat.albedo_color = Color(0.24, 1.0, 0.54, 0.0)
	_mini_vfd_win_bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mini_vfd_win_bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mini_vfd_win_bg_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	_mini_vfd_win_bg_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var mini_win_bg: MeshInstance3D = _mesh(_deck_root, Vector3(-0.072, 0.014, 0.0074), _geo.quad(Vector2(0.068, 0.026)), _mini_vfd_win_bg_mat)
	mini_win_bg.name = "MiniVfdWinBg"
	mini_win_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mini_vfd_accent_mat = _make_lit(MINT_VFD, 1.05)
	_box(_deck_root, Vector3(-0.072, 0.031, 0.0076), Vector3(0.066, 0.0024, 0.002), _mini_vfd_accent_mat, 0.0004)
	_mini_vfd_top_label = _mono_label(_deck_root, Vector3(-0.072, 0.014, 0.0088), "5 线", 0.025, MINT_VFD)
	_mini_vfd_bot_label = _mono_label(_deck_root, Vector3(-0.072, -0.014, 0.0088), "W×2", 0.025, CRT_HEADER)
	var mini_glass: MeshInstance3D = _mesh(_deck_root, Vector3(-0.072, 0.002, 0.0108), _geo.quad(Vector2(0.076, 0.066)), _vfd_glass_sheen)
	mini_glass.name = "MiniVfdGlass"
	mini_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 左下注区 1) 靛紫机械键帽（BET $5 / $10 / $25）
	var line_bet_now: int = SlotMachineConfig.get_line_bet(_selected_bet)
	_bet_cycle_btn_cap = _add_deck_button(
		_deck_root,
		"BetCycleBtn",
		Vector2(-0.432, -0.010),
		Vector2(0.172, 0.072),
		"BET $%d" % _selected_bet,
		"$%d / LINE" % line_bet_now,
		0.031,
		_cycle_bet,
		Color("#332651"),
		Color("#9959df"),
		false,
		false
	)
	_bet_cycle_main_label = _bet_cycle_btn_cap.get_node_or_null("MainCaption") as Label3D
	_bet_cycle_sub_label = _bet_cycle_btn_cap.get_node_or_null("SubCaption") as Label3D

	_bet_tier_pip_mats.clear()
	var tier_count: int = SlotMachineConfig.BET_TIERS.size()
	var pip_span: float = 0.136
	var pip_step: float = pip_span / float(maxi(1, tier_count - 1)) if tier_count > 1 else 0.0
	var pip_start_x: float = -0.432 - pip_span * 0.5
	for ti: int in range(tier_count):
		var px: float = pip_start_x + pip_step * float(ti)
		_box(_deck_root, Vector3(px, 0.050, 0.0085), Vector3(0.026, 0.011, 0.007), _chrome_mat, 0.0018)
		var pmat: StandardMaterial3D = _make_lit(GOLD_BRIGHT, 0.25)
		_bet_tier_pip_mats.append(pmat)
		_box(_deck_root, Vector3(px, 0.050, 0.0125), Vector3(0.020, 0.0065, 0.003), pmat, 0.0008)

	# 左下注区 2) 深琥珀机械键帽（MAX 顶注键）
	_bet_max_btn_cap = _add_deck_button(
		_deck_root,
		"BetMaxBtn",
		Vector2(-0.228, -0.002),
		Vector2(0.164, 0.080),
		"MAX $%d" % _get_max_unlocked_bet(),
		"5 LINES",
		0.0305,
		_on_bet_max_pressed,
		Color("#703733"),
		Color("#ed9e42"),
		true,
		false
	)
	_bet_max_main_label = _bet_max_btn_cap.get_node_or_null("MainCaption") as Label3D

	# 右运行区 3) 深蓝机械键帽（AUTO 自动连转，开启时切磷光绿）
	_auto_btn_cap = _add_deck_button(
		_deck_root,
		"AutoSpinBtn",
		Vector2(0.082, -0.002),
		Vector2(0.160, 0.080),
		"AUTO",
		"OFF",
		0.034,
		_toggle_auto_spin,
		Color("#182c56"),
		Color("#437dda"),
		false,
		false
	)
	_auto_btn_sub_label = _auto_btn_cap.get_node_or_null("SubCaption") as Label3D

	# 右运行区 4) 保留经典工业大红 SPIN 急停键
	_spin_btn_cap = _add_deck_button(
		_deck_root,
		"SpinBtn",
		Vector2(0.345, -0.002),
		Vector2(0.288, 0.088),
		"SPIN",
		"",
		0.054,
		_trigger_spin_from_button,
		Color("#bf1828"),
		Color("#ff3248"),
		true,
		true
	)
	_spin_btn_main_label = _spin_btn_cap.get_node_or_null("MainCaption") as Label3D


func _build_belly_glass_and_hopper_fx() -> void:
	# 1) 全宽复古背光头奖腹板 Belly Glass（y = 0.556, z = 0.436，去除发白护膜确保印刷锐利）
	var belly_mat: StandardMaterial3D = StandardMaterial3D.new()
	belly_mat.albedo_texture = ReelPrint.create_belly_glass_fallback_texture()
	belly_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	belly_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_belly_print = belly_mat

	var belly_art: MeshInstance3D = _mesh(self, Vector3(0.0, 0.556, 0.436), _geo.quad(Vector2(0.958, 0.168)), belly_mat)
	belly_art.name = "BellyArtwork"
	var belly_sheen: MeshInstance3D = _mesh(self, Vector3(0.0, 0.556, 0.4405), _geo.quad(Vector2(0.958, 0.168)), _art_glass_sheen)
	belly_sheen.name = "BellyGlassSheen"
	belly_sheen.rotation.z = PI
	belly_sheen.transparency = 0.29
	belly_sheen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 2) 底部落币斗内部暖金灯条、大奖局部补光与金色筹币/火花弹跳粒子
	_box(_static_decor_root, Vector3(0.0, 0.352, 0.455), Vector3(0.22, 0.005, 0.006), _hopper_strip_mat, 0.001)
	_hopper_light = OmniLight3D.new()
	_hopper_light.name = "HopperWinLight"
	_hopper_light.position = Vector3(0.0, 0.305, 0.515)
	_hopper_light.light_color = Color("#ffcf56")
	_hopper_light.light_energy = 0.0
	_hopper_light.visible = false
	_hopper_light.omni_range = 0.85
	_hopper_light.shadow_enabled = false
	add_child(_hopper_light)

	var tray_glow: MeshInstance3D = _halo(self, Vector3(0, 0.34, 0.502), Vector2(0.79, 0.205), Color("#ff9c36"))
	(tray_glow.material_override as StandardMaterial3D).albedo_color.a = 0.43

	var coin_mesh: CylinderMesh = CylinderMesh.new()
	coin_mesh.top_radius = 0.014
	coin_mesh.bottom_radius = 0.014
	coin_mesh.height = 0.0032
	coin_mesh.radial_segments = 14
	var coin_mat: StandardMaterial3D = StandardMaterial3D.new()
	coin_mat.albedo_color = Color("#ffda59")
	coin_mat.metallic = 0.86
	coin_mat.roughness = 0.18
	coin_mat.emission_enabled = true
	coin_mat.emission = Color("#ffbe3b")
	coin_mat.emission_energy_multiplier = 0.65
	coin_mesh.material = coin_mat

	_hopper_coin_particles = CPUParticles3D.new()
	_hopper_coin_particles.name = "HopperCoinBurst"
	_hopper_coin_particles.position = Vector3(0.0, 0.352, 0.462)
	_hopper_coin_particles.mesh = coin_mesh
	_hopper_coin_particles.amount = 24
	_hopper_coin_particles.lifetime = 0.28
	_hopper_coin_particles.one_shot = true
	_hopper_coin_particles.explosiveness = 0.65
	_hopper_coin_particles.randomness = 0.28
	_hopper_coin_particles.emitting = false
	_hopper_coin_particles.visible = false
	_hopper_coin_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hopper_coin_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_hopper_coin_particles.emission_box_extents = Vector3(0.095, 0.010, 0.008)
	_hopper_coin_particles.direction = Vector3(0.0, -0.84, 0.36).normalized()
	_hopper_coin_particles.spread = 24.0
	_hopper_coin_particles.gravity = Vector3(0.0, -2.6, 0.0)
	_hopper_coin_particles.initial_velocity_min = 0.14
	_hopper_coin_particles.initial_velocity_max = 0.28
	_hopper_coin_particles.particle_flag_rotate_y = true
	_hopper_coin_particles.angle_min = -180.0
	_hopper_coin_particles.angle_max = 180.0
	_hopper_coin_particles.angular_velocity_min = -420.0
	_hopper_coin_particles.angular_velocity_max = 420.0
	add_child(_hopper_coin_particles)


func _attachment(title: String, pos: Vector3, parent: Node3D) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = title
	root.position = pos
	parent.add_child(root)
	return root


func _build_upgrade_attachments_part1() -> void:
	var props: AccessoryProps = AccessoryProps.new()
	# 机台已按统一机位缩放 (scale.x ≈ 1.181, scale.z ≈ 1.108)，对侧挂精密圆形外件做逆宽高比补偿确保正圆无拉伸
	var inv_aspect: Vector3 = Vector3(1.0 / maxf(0.01, scale.x), 1.0, 1.0 / maxf(0.01, scale.z))

	# 1) 涡轮加速马达（左上侧壁高位挂装，正圆蜗壳 + 增压表 + 实体拨片 + 排气管接头 + 超频火花粒子）
	_turbo_prop = _attachment("UpgradeTurboMotor", Vector3(-0.742, 1.335, 0.382), self)
	_turbo_prop.scale = inv_aspect
	_mechanisms.build_conduit(_turbo_prop, 1, 112, 145)
	var motor: Node3D = props.build_slot_turbo_motor(_turbo_prop, false)
	_impeller = motor.get_node("Impeller") as Node3D
	_turbo_toggle_pivot = motor.get_node_or_null("TogglePivot") as Node3D
	_turbo_gauge_needle = motor.get_node_or_null("BoostGauge/GaugeNeedle") as Node3D
	var fin_glow_m: MeshInstance3D = motor.get_node_or_null("HeatFinGlow") as MeshInstance3D
	if fin_glow_m != null:
		_turbo_fin_glow_mat = fin_glow_m.material_override as StandardMaterial3D
	_turbo_exhaust_mats.clear()
	for ex_name: String in ["ExhaustTipL", "ExhaustTipR"]:
		var ex_m: MeshInstance3D = motor.get_node_or_null(ex_name) as MeshInstance3D
		if ex_m != null and ex_m.material_override is StandardMaterial3D:
			_turbo_exhaust_mats.append(ex_m.material_override as StandardMaterial3D)
	# 铸钢支架与单根进气管接入机箱左侧壁
	_box(_turbo_prop, Vector3(0.132, 0.145, -0.028), Vector3(0.072, 0.185, 0.088), _steel_mat, 0.006)
	_speed_caption = _attachment_button(_turbo_prop, "SpeedSwitch", Vector3(-0.026, 0.047, 0.068), "FAST", _toggle_speed, 0.116)
	_attach_pickable_area(_turbo_prop, "SelectorArea", Vector3(0.056, 0.047, 0.074), Vector3(0.072, 0.052, 0.046), _speed_caption.get_parent() as MeshInstance3D, _toggle_speed, false)
	# 超频橙金火花粒子
	var spark_mesh: BoxMesh = BoxMesh.new()
	spark_mesh.size = Vector3(0.008, 0.008, 0.008)
	var spark_mat: StandardMaterial3D = StandardMaterial3D.new()
	spark_mat.albedo_color = Color("#ffcf4a")
	spark_mat.emission_enabled = true
	spark_mat.emission = Color("#ff731c")
	spark_mat.emission_energy_multiplier = 2.6
	spark_mesh.material = spark_mat
	_turbo_spark_particles = CPUParticles3D.new()
	_turbo_spark_particles.name = "TurboOverclockSparks"
	_turbo_spark_particles.position = Vector3(0.0, 0.275, 0.040)
	_turbo_spark_particles.mesh = spark_mesh
	_turbo_spark_particles.amount = 18
	_turbo_spark_particles.lifetime = 0.34
	_turbo_spark_particles.one_shot = true
	_turbo_spark_particles.explosiveness = 0.78
	_turbo_spark_particles.emitting = false
	_turbo_spark_particles.visible = false
	_turbo_spark_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_turbo_spark_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_turbo_spark_particles.emission_box_extents = Vector3(0.10, 0.012, 0.012)
	_turbo_spark_particles.direction = Vector3(0.0, 1.0, 0.25).normalized()
	_turbo_spark_particles.spread = 38.0
	_turbo_spark_particles.gravity = Vector3(0.0, -1.8, 0.0)
	_turbo_spark_particles.initial_velocity_min = 0.22
	_turbo_spark_particles.initial_velocity_max = 0.48
	_turbo_prop.add_child(_turbo_spark_particles)

	# 2) 磁力滚轴刹车 Lv1 & Lv2（滚轮窗两侧对称工业电磁抱闸 + Lv2 双黄铜高压电容罐与青色电弧针）
	_brake_prop_lv1 = _attachment("UpgradeMagneticBrakeLv1", Vector3(0.0, REEL_CENTER_Y, 0.454), self)
	_brake_prop_lv2 = _attachment("UpgradeMagneticBrakeLv2", _brake_prop_lv1.position, self)
	_jaws.clear()
	_brake_flux_mats.clear()
	_brake_shoe_mats.clear()
	_brake_arc_mats.clear()
	for side: int in [-1, 1]:
		var coil: Node3D = _attachment("Brake%d" % side, Vector3(float(side) * 0.534, 0.0, 0.0), _brake_prop_lv1)
		coil.scale = inv_aspect * 0.00105
		props.build_coil(coil, side)
		_mechanisms.build_brake_disc(coil, side)
		var jaw: Node3D = coil.get_node("Caliper") as Node3D
		_jaws.append(jaw)
		var flux_m: MeshInstance3D = coil.get_node_or_null("FluxRod") as MeshInstance3D
		if flux_m != null and flux_m.material_override is StandardMaterial3D:
			_brake_flux_mats.append(flux_m.material_override as StandardMaterial3D)
		var shoe_m: MeshInstance3D = jaw.get_node_or_null("ShoeGlow") as MeshInstance3D
		if shoe_m != null and shoe_m.material_override is StandardMaterial3D:
			_brake_shoe_mats.append(shoe_m.material_override as StandardMaterial3D)
		var cap: Node3D = _attachment("Capacitor%d" % side, Vector3(float(side) * 0.534, 0.194, 0.014), _brake_prop_lv2)
		cap.scale = inv_aspect * 0.00096
		props.build_capacitor(cap, side)
		var arc_m: MeshInstance3D = cap.get_node_or_null("ArcNeedle/ArcTip") as MeshInstance3D
		if arc_m != null and arc_m.material_override is StandardMaterial3D:
			_brake_arc_mats.append(arc_m.material_override as StandardMaterial3D)

	# 3) 热机频谱探测仪（中左高位挂装，完全避开桌面保底碗文案，含 10 柱渐变频谱 + 扫描线 + 护框工业按键）
	_heat_sensor_root = _attachment("UpgradeHeatSensor", Vector3(-0.752, 1.002, 0.382), self)
	_heat_sensor_root.scale = inv_aspect
	var sensor: Node3D = props.build_slot_heat_sensor(_heat_sensor_root, false)
	_thermal_needle = sensor.get_node("ThermalNeedle") as Node3D
	_mechanisms.build_conduit(_heat_sensor_root, 1, 126, 132)
	_bands.clear()
	_band_base_heights.clear()
	for i: int in range(10):
		var bm: MeshInstance3D = sensor.get_node("Band%d" % i) as MeshInstance3D
		_bands.append(bm)
		_band_base_heights.append(20.0 + float((i * 37 + 19) % 58))
	_heat_scan_line = sensor.get_node_or_null("ScanLine") as MeshInstance3D
	# 金属支架与弯曲钢导管接入机箱左侧
	_box(_heat_sensor_root, Vector3(0.145, 0.132, -0.016), Vector3(0.056, 0.155, 0.074), _steel_mat, 0.005)
	_heat_sensor_label = _mono_label(_heat_sensor_root, Vector3(0.0, 0.212, 0.079), "COLD 冷 0", 0.027, TEXT_WHITE)
	_heat_caption = _attachment_button(_heat_sensor_root, "HeatAnnealBtn", Vector3(0.0, 0.067, 0.072), _anneal_caption(), _activate_heat_anneal, 0.194)
	_fit_heat_caption()
	_heat_anneal_btn_cap = _heat_caption.get_parent() as MeshInstance3D


func _build_upgrade_attachments_part2() -> void:
	var props: AccessoryProps = AccessoryProps.new()
	var inv_aspect: Vector3 = Vector3(1.0 / maxf(0.01, scale.x), 1.0, 1.0 / maxf(0.01, scale.z))

	# 4) 幸运润滑油（玻璃油壶、旋转球阀与补转油雾）
	_oil_badge_root = _attachment("UpgradeLuckyOilBadge", Vector3(0.722, 1.380, 0.382), self)
	_oil_badge_root.scale = inv_aspect
	var oil: Node3D = props.build_slot_lucky_oil(_oil_badge_root, false)
	_oil_pump = oil.get_node("Pump") as Node3D
	_mechanisms.build_conduit(_oil_badge_root, -1, 72, 144)
	_fluid = oil.get_node("Fluid") as Node3D
	_oil_meniscus = oil.get_node_or_null("Meniscus") as Node3D
	_oil_bubbles.clear()
	for bi: int in range(4):
		var b_node: Node3D = oil.get_node_or_null("Bubble%d" % bi) as Node3D
		if b_node != null:
			_oil_bubbles.append(b_node)
	_oil_pipe_pulse_mats.clear()
	for pi: int in range(4):
		var p_node: MeshInstance3D = oil.get_node_or_null("PipePulse%d" % pi) as MeshInstance3D
		if p_node != null and p_node.material_override is StandardMaterial3D:
			_oil_pipe_pulse_mats.append(p_node.material_override as StandardMaterial3D)
	_valve = oil.get_node("Valve") as Node3D
	# 支架与进油弯管接入右侧滚轮轴箱
	_box(_oil_badge_root, Vector3(-0.128, 0.132, -0.022), Vector3(0.068, 0.165, 0.078), _steel_mat, 0.005)
	_oil_badge_label = _attachment_button(_oil_badge_root, "OilValveBtn", Vector3(0.0, 0.052, 0.068), "OIL ON", _toggle_oil, 0.172)
	_attach_pickable_area(_oil_badge_root, "ValveArea", Vector3(0.082, 0.176, 0.064), Vector3(0.080, 0.080, 0.050), _oil_badge_label.get_parent() as MeshInstance3D, _toggle_oil, false)
	# 第 3 轴补转金色油雾粒子
	var mist_mesh: SphereMesh = SphereMesh.new()
	mist_mesh.radius = 0.0075
	mist_mesh.height = 0.015
	mist_mesh.radial_segments = 8
	mist_mesh.rings = 4
	var mist_mat: StandardMaterial3D = StandardMaterial3D.new()
	mist_mat.albedo_color = Color("#ffcf4a")
	mist_mat.emission_enabled = true
	mist_mat.emission = Color("#ffa81c")
	mist_mat.emission_energy_multiplier = 2.0
	mist_mesh.material = mist_mat
	_oil_mist_particles = CPUParticles3D.new()
	_oil_mist_particles.name = "LuckyOilMist"
	_oil_mist_particles.position = Vector3(REEL_XS[2] + 0.08, REEL_CENTER_Y + 0.04, 0.455)
	_oil_mist_particles.mesh = mist_mesh
	_oil_mist_particles.amount = 22
	_oil_mist_particles.lifetime = 0.45
	_oil_mist_particles.one_shot = true
	_oil_mist_particles.explosiveness = 0.72
	_oil_mist_particles.emitting = false
	_oil_mist_particles.visible = false
	_oil_mist_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_oil_mist_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_oil_mist_particles.emission_box_extents = Vector3(0.025, 0.08, 0.015)
	_oil_mist_particles.direction = Vector3(-0.85, 0.25, 0.25).normalized()
	_oil_mist_particles.spread = 32.0
	_oil_mist_particles.gravity = Vector3(0.0, -0.8, 0.0)
	_oil_mist_particles.initial_velocity_min = 0.16
	_oil_mist_particles.initial_velocity_max = 0.36
	add_child(_oil_mist_particles)

	# 5) 配重拉杆，红宝石球头与独立旋转的 3X 配重鼓。
	_weighted_arm = _attachment("WeightedArm", Vector3.ZERO, _lever_pivot)
	# 双节阶梯镀铬加强连杆与黄铜/橡胶阻尼环
	_rod(_weighted_arm, Vector3(0.070, 0.048, 0.022), Vector3(0.068, 0.195, 0.038), 0.022, _chrome_mat)
	_rod(_weighted_arm, Vector3(0.068, 0.195, 0.038), Vector3(0.065, 0.312, 0.049), 0.017, _chrome_mat)
	_rod(_weighted_arm, Vector3(0.069, 0.189, 0.036), Vector3(0.069, 0.204, 0.038), 0.028, _brass_mat)
	_weighted_knob_root = _attachment("WeightedGemKnob", Vector3(0.065, 0.355, 0.050), _weighted_arm)
	_weighted_knob_root.scale = inv_aspect
	var cup_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, -0.048), Vector2(0.024, -0.048), Vector2(0.030, -0.038),
		Vector2(0.048, -0.020), Vector2(0.052, -0.006), Vector2(0.046, -0.004), Vector2(0.0, -0.024)
	])
	_mesh(_weighted_knob_root, Vector3.ZERO, _geo.lathe(cup_prof, 24), _brass_bezel_mat)
	var gem_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, -0.042), Vector2(0.028, -0.036), Vector2(0.047, -0.016),
		Vector2(0.052, 0.0), Vector2(0.046, 0.022), Vector2(0.026, 0.042), Vector2(0.0, 0.048)
	])
	var ruby_knob_mat: StandardMaterial3D = StandardMaterial3D.new()
	ruby_knob_mat.albedo_color = Color("#c81432")
	ruby_knob_mat.roughness = 0.11
	ruby_knob_mat.metallic = 0.24
	ruby_knob_mat.emission_enabled = true
	ruby_knob_mat.emission = Color("#ff2448")
	ruby_knob_mat.emission_energy_multiplier = 0.48
	_mesh(_weighted_knob_root, Vector3.ZERO, _geo.lathe(gem_prof, 12), ruby_knob_mat)
	_weighted_gold_ring_mat = StandardMaterial3D.new()
	_weighted_gold_ring_mat.albedo_color = Color("#ffd55a")
	_weighted_gold_ring_mat.metallic = 0.78
	_weighted_gold_ring_mat.roughness = 0.20
	_weighted_gold_ring_mat.emission_enabled = true
	_weighted_gold_ring_mat.emission = Color("#ffbe3b")
	_weighted_gold_ring_mat.emission_energy_multiplier = 0.88
	_mesh(_weighted_knob_root, Vector3.ZERO, _geo.cylinder(0.0545, 0.0095), _weighted_gold_ring_mat)

	# 旋转配重鼓与固定铭牌。
	_weighted_drum = _attachment("WeightDrum", Vector3(0.735, 0.688, 0.452), self)
	_weighted_drum.scale = inv_aspect
	# Fixed gearbox below the axle, clear of the rotating grip.
	_box(_weighted_drum, Vector3(-0.106, 0.083, -0.099), Vector3(0.024, 0.080, 0.026), _steel_mat, 0.005)
	_box(_weighted_drum, Vector3(-0.073, 0.038, -0.099), Vector3(0.090, 0.035, 0.026), _steel_mat, 0.005)
	_rod(_weighted_drum, Vector3(0.0, 0.0, -0.092), Vector3(0.0, 0.0, -0.010), 0.082, _steel_mat)
	_weighted_drum_rotor = _attachment("WeightDrumRotor", Vector3.ZERO, _weighted_drum)
	_mechanisms.build_counterweight(_weighted_arm, _weighted_drum_rotor, _leather_mat)
	_rod(_weighted_drum_rotor, Vector3(0.0, 0.0, -0.022), Vector3(0.0, 0.0, 0.014), 0.074, _brass_mat)
	_rod(_weighted_drum_rotor, Vector3(0.0, 0.0, 0.012), Vector3(0.0, 0.0, 0.020), 0.062, _steel_mat)
	for ki: int in range(8):
		var ka: float = TAU * float(ki) / 8.0
		# 加宽齿面时向鼓内收，避免转动时侵入拉杆基座的间隙。
		var kn: MeshInstance3D = _box(_weighted_drum_rotor, Vector3(cos(ka) * 0.073, sin(ka) * 0.073, -0.004), Vector3(0.006, 0.012, 0.032), _brass_bezel_mat, 0.001)
		kn.rotation.z = ka
	# 底部浮雕 3X WILD 铭牌（固定不随鼓转动，始终清晰可读）
	_box(_weighted_drum, Vector3(0, -0.092, -0.034), Vector3(0.028, 0.044, 0.014), _steel_mat, 0.002)
	_box(_weighted_drum, Vector3(0, -0.109, -0.015), Vector3(0.028, 0.016, 0.040), _steel_mat, 0.002)
	_box(_weighted_drum, Vector3(0.0, -0.112, 0.008), Vector3(0.118, 0.044, 0.014), _brass_bezel_mat, 0.003)
	_box(_weighted_drum, Vector3(0.0, -0.112, 0.014), Vector3(0.106, 0.034, 0.006), _well_mat, 0.001)
	_weighted_plaque_label = _label(_weighted_drum, Vector3(0.0, -0.112, 0.019), "3X WILD", 0.024, GOLD_BRIGHT)
	_label(_weighted_drum, Vector3(0.0, 0.0, 0.023), "3X", 0.048, GOLD_BRIGHT)
	_feedback = _label(self, Vector3(0.0, 0.317, 0.487), "", 0.039, GOLD_BRIGHT)
	# 中奖时由深色底板遮住落币斗的反光导流片，避免盖住道具反馈。
	var panel: Detail = Detail.new()
	panel.block(Vector3.ZERO, Vector3(998, 54, 5), _well_mat, 2)
	panel.rim(Vector3(0, 0, 3), Vector2(1000, 56), 4, 3, 7, Detail.bronze())
	_feedback_panel = panel.finish(self, "DeviceReadout")
	_feedback_panel.position = Vector3(0, 0.317, 0.480)
	_feedback_panel.hide()


func _attachment_button(parent: Node3D, title: String, pos: Vector3, caption: String, action: Callable, width: float) -> Label3D:
	var cap: MeshInstance3D = _add_front_button(parent, title, pos, Vector2(width, 0.048), caption, 0.029, action, Color("#104061"), Color("#158883"), true)
	return cap.get_node("MainCaption") as Label3D


func _toggle_speed() -> void:
	if not GameState.has_upgrade(Catalog.ID_SLOT_TURBO_MOTOR):
		return
	_fast = not _fast
	EventBus.sfx_requested.emit("turbo_switch", 1.08 if _fast else 0.92)
	_refresh_devices()
	_sync_slot_state()
	EventBus.toast_requested.emit("下转高速，用时少 40%" if _fast else "下转恢复原速", "normal")


func _toggle_oil() -> void:
	if GameState.slot_lucky_oil_charges <= 0 or _oil_respin:
		return
	_oil_auto = not _oil_auto
	EventBus.sfx_requested.emit("oil_valve", 1.05 if _oil_auto else 0.90)
	_refresh_devices()
	_sync_slot_state()
	EventBus.toast_requested.emit("已开阀，符合条件时自动用 1 次油，免费补转第三轴" if _oil_auto else "已关阀，保留润滑油", "normal")


func _anneal_caption() -> String:
	return "取消退火" if _heat_anneal_armed else "退火 $%d" % Catalog.SLOT_HEAT_ANNEAL_COST


func _fit_heat_caption() -> void:
	if _heat_caption == null or _btn_font == null:
		return
	var size_px: int = _heat_caption.font_size
	var width_px: float = _btn_font.get_string_size(_heat_caption.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	_heat_caption.pixel_size = minf(0.034 / float(size_px), 0.172 / maxf(width_px, 1.0))


func _refresh_devices() -> void:
	if _speed_caption == null:
		return
	_speed_caption.text = "FAST" if _fast else "1:1"
	if _turbo_toggle_pivot != null and DisplayServer.get_name() == "headless":
		_turbo_toggle_pivot.rotation.z = -0.45 if _fast else 0.45
	_heat_caption.text = _anneal_caption()
	_fit_heat_caption()
	var streak: int = GameState.loss_streak
	if _heat_anneal_armed:
		_heat_sensor_label.text = "三选一加抽"
		_heat_sensor_label.modulate = Color("#ff8ea1")
	elif streak >= 5:
		_heat_sensor_label.text = "HOT 热 %d" % streak
		_heat_sensor_label.modulate = Color("#ff7659")
	elif streak >= 3:
		_heat_sensor_label.text = "WARM 温 %d" % streak
		_heat_sensor_label.modulate = Color("#ffd166")
	else:
		_heat_sensor_label.text = "COLD 冷 %d" % streak
		_heat_sensor_label.modulate = Color("#8ef0ff")
	for i: int in range(_bands.size()):
		var h: float = 54.0 if i < streak else 12.0
		_bands[i].scale.y = h / _band_base_heights[i]
		_bands[i].position.y = 114.0 + h * 0.5
	var count: int = GameState.slot_lucky_oil_charges
	_oil_badge_label.text = "OIL %s %d" % ["ON" if _oil_auto else "OFF", count] if count > 0 else "EMPTY 0"
	_oil_badge_label.scale = Vector3.ONE * minf(1.0, 10.0 / float(_oil_badge_label.text.length()))
	_apply_cap_visual_state(_oil_badge_label.get_parent() as MeshInstance3D, count == 0 or _oil_respin, count == 0)
	_apply_cap_visual_state(_heat_caption.get_parent() as MeshInstance3D, _is_spinning, _is_spinning)
	if _fluid != null:
		_fluid.visible = count > 0
	if _oil_meniscus != null:
		_oil_meniscus.visible = count > 0


#endregion


#region Actions, Events & UI Sync

func _clear_note() -> void:
	if _feeding_note_tween != null and _feeding_note_tween.is_valid():
		_feeding_note_tween.kill()
	_feeding_note_tween = null
	if is_instance_valid(_feeding_note):
		_feeding_note.hide()
		_feeding_note.queue_free()
	_feeding_note = null


func _feed_note(amount: int) -> void:
	_clear_note()
	_mechanisms.feed_bill()
	var mouth: Vector3 = Vector3(0.360, BELT_CENTER_Y + 0.035, 0.468)
	var slot_world: Vector3 = to_global(mouth + Vector3(0.0, 0.0, 0.002))
	var inward_world: Vector3 = (-global_transform.basis.z).normalized()
	var clip_offset: float = inward_world.dot(slot_world)
	for bmat: ShaderMaterial in [_bill_paper_mat, _bill_ink_mat]:
		bmat.set_shader_parameter(&"clip_enabled", true)
		bmat.set_shader_parameter(&"clip_world_space", true)
		bmat.set_shader_parameter(&"clip_normal", inward_world)
		bmat.set_shader_parameter(&"clip_offset", clip_offset)
	var note: Node3D = _attachment("FeedingNote", mouth + Vector3(0, -0.052, 0.117), self)
	_feeding_note = note
	note.rotation.x = 0.42
	note.scale = Vector3.ONE
	_box(note, Vector3.ZERO, Vector3(0.181, 0.001, 0.092), _bill_paper_mat, 0)
	_box(note, Vector3.UP * 0.0006, Vector3(0.174, 0.0004, 0.085), _bill_ink_mat, 0)
	_box(note, Vector3.UP * 0.001, Vector3(0.168, 0.0004, 0.079), _bill_paper_mat, 0)
	_mesh(note, Vector3.UP * 0.0014, _geo.lettering("$%d" % amount, 0.043), _bill_ink_mat).rotation.x = -PI / 2
	for side: int in [-1, 1]:
		_box(note, Vector3(side * 0.073, 0.0014, 0), Vector3(0.008, 0.0003, 0.073), _bill_ink_mat, 0)
	var slide: Tween = note.create_tween()
	_feeding_note_tween = slide
	slide.tween_property(note, "position", mouth + Vector3.BACK * 0.048, 0.18)
	slide.parallel().tween_property(note, "rotation:x", 0.0, 0.18)
	slide.tween_property(note, "position:z", mouth.z - 0.068, 0.19)
	slide.tween_callback(_clear_note)


func _on_tito_slot_clicked() -> void:
	if not is_mode_active or not _at_machine or _is_spinning:
		return
	cash_out_tito_credit()


func _insert_bill(amount: int) -> void:
	if not is_mode_active or not _at_machine or _is_spinning or _feeding_note != null:
		return
	if amount not in [10, 20, 50, 100] or (amount == 100 and not GameState.has_upgrade(Catalog.ID_HIGH_BILL_MODULE)):
		return
	if GameState.insert_bill(amount):
		_feed_note(amount)
		if GameState.last_bill_bonus_credit > 0:
			_trigger_high_bill_bonus_fx()
		EventBus.sfx_requested.emit("bill_insert", randf_range(0.96, 1.04))
		_set_status("BILL +$%d • CREDIT $%d" % [amount + GameState.last_bill_bonus_credit, GameState.machine_credit])
		_refresh_displays()
	else:
		EventBus.sfx_requested.emit("insufficient_funds", 1.0)
		_set_status("NOT ENOUGH CASH ($%d)" % amount)
		EventBus.toast_requested.emit("手头现金不足 $%d" % amount, "normal")


func _get_unlocked_bet_tiers() -> Array[int]:
	return GameState.get_unlocked_slot_bet_tiers()


func _get_max_unlocked_bet() -> int:
	var tiers: Array[int] = _get_unlocked_bet_tiers()
	return tiers[tiers.size() - 1]


func _refresh_bet_unlock_visuals() -> void:
	var max_unlocked: int = _get_max_unlocked_bet()
	if _selected_bet > max_unlocked or not GameState.is_slot_bet_unlocked(_selected_bet):
		_selected_bet = mini(_selected_bet, max_unlocked)
		if not GameState.is_slot_bet_unlocked(_selected_bet):
			_selected_bet = SlotMachineConfig.DEFAULT_BET
	if _bet_cycle_main_label != null:
		_bet_cycle_main_label.text = "BET $%d" % _selected_bet
	if _bet_cycle_sub_label != null:
		_bet_cycle_sub_label.text = "$%d / LINE" % SlotMachineConfig.get_line_bet(_selected_bet)
	if _bet_max_main_label != null:
		_bet_max_main_label.text = "MAX $%d" % max_unlocked

	var selected_idx: int = SlotMachineConfig.BET_TIERS.find(_selected_bet)
	for i: int in range(_bet_tier_pip_mats.size()):
		var tier_bet: int = SlotMachineConfig.BET_TIERS[i]
		var pm: StandardMaterial3D = _bet_tier_pip_mats[i]
		if i == selected_idx:
			pm.albedo_color = GOLD_BRIGHT
			pm.emission = AMBER_NEON
			pm.emission_energy_multiplier = 1.65
		elif tier_bet <= max_unlocked:
			pm.albedo_color = Color("#34284a")
			pm.emission = Color("#5e468a")
			pm.emission_energy_multiplier = 0.22
		else:
			pm.albedo_color = Color("#161221")
			pm.emission = Color("#1c1528")
			pm.emission_energy_multiplier = 0.04


func _on_stage_progressed(_new_stage: int, _unlock_summary: String) -> void:
	if not _build_complete:
		return
	_refresh_bet_unlock_visuals()
	_refresh_displays()
	_sync_slot_state()


func _cycle_bet() -> void:
	if _is_spinning:
		return
	var tiers: Array[int] = _get_unlocked_bet_tiers()
	var idx: int = tiers.find(_selected_bet)
	var next_idx: int = (idx + 1) % tiers.size() if idx >= 0 else 0
	_select_bet(tiers[next_idx], true)


func _select_bet(bet_amount: int, play_sfx: bool) -> void:
	if _is_spinning or not GameState.is_slot_bet_unlocked(bet_amount):
		return
	_selected_bet = bet_amount
	var tier_idx: int = SlotMachineConfig.BET_TIERS.find(bet_amount)
	if play_sfx:
		EventBus.sfx_requested.emit("slot_button_heavy", 0.96 + float(tier_idx) * 0.06)

	_refresh_bet_unlock_visuals()
	_refresh_displays()
	_sync_slot_state()


func _on_bet_max_pressed() -> void:
	if _is_spinning:
		return
	_select_bet(_get_max_unlocked_bet(), true)
	if GameState.machine_credit >= _selected_bet:
		_trigger_spin_from_button()


func _toggle_auto_spin() -> void:
	_auto_spin = not _auto_spin
	_auto_cooldown = 0.0
	if _auto_spin:
		_big_win_pause = false
	EventBus.sfx_requested.emit("slot_button_heavy", 1.08 if _auto_spin else 0.92)
	_refresh_auto_button_visual()
	_set_status("AUTO ON (BIG WIN PAUSE)" if _auto_spin else "AUTO OFF")
	_sync_slot_state()


func _activate_heat_anneal() -> bool:
	if _is_spinning or not GameState.has_upgrade(Catalog.ID_SLOT_HEAT_SENSOR):
		return false
	if not _heat_anneal_armed and GameState.cash < Catalog.SLOT_HEAT_ANNEAL_COST:
		EventBus.sfx_requested.emit("insufficient_funds", 0.95)
		EventBus.toast_requested.emit("三选一加抽（退火）需要 $%d 现金，机台额度不可代付" % Catalog.SLOT_HEAT_ANNEAL_COST, "normal")
		return false
	_heat_anneal_armed = not _heat_anneal_armed
	EventBus.sfx_requested.emit("anneal_switch", 1.06 if _heat_anneal_armed else 0.91)
	_set_status("退火已开启 • 下转三选一" if _heat_anneal_armed else "READY")
	var hint: String = "已取消退火，未扣费"
	if _heat_anneal_armed:
		hint = "退火已开启，下转另付 $%d 现金，三组选最高奖，不保证中奖。再按可取消" % Catalog.SLOT_HEAT_ANNEAL_COST
	EventBus.toast_requested.emit(hint, "normal")
	_refresh_displays()
	_sync_slot_state()
	return true


func _refresh_auto_button_visual() -> void:
	if _auto_btn_cap == null:
		return
	var mat: StandardMaterial3D = _auto_btn_cap.material_override as StandardMaterial3D
	if mat == null:
		return
	var fill_c: Color = Color("#157a44") if _auto_spin else Color("#182c56")
	var glow_c: Color = Color("#3cff8a") if _auto_spin else Color("#437dda")
	_cap_base_albedo[_auto_btn_cap] = fill_c
	_cap_base_emission[_auto_btn_cap] = glow_c
	mat.albedo_color = fill_c
	mat.emission = glow_c
	var glow: float = 0.78 if _auto_spin else 0.50
	_cap_base_glow[_auto_btn_cap] = glow
	_cap_hover_glow[_auto_btn_cap] = glow + 0.38
	mat.emission_energy_multiplier = glow
	if _auto_btn_sub_label != null:
		_auto_btn_sub_label.text = "● ON" if _auto_spin else "OFF"
		_auto_btn_sub_label.modulate = Color("#c8ffec") if _auto_spin else Color("#d2e8ff")


func _bake_print_atlases() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_bake_canvas_to_material(ReelPrint.paired_canvas(ReelPrint.create_reel_canvas(2), ReelPrint.create_reel_canvas(3)), _reel_print, true)
	_bake_canvas_to_material(ReelPrint.paired_canvas(ReelPrint.create_marquee_canvas(2), ReelPrint.create_marquee_canvas(3)), _marquee_print, false)
	_bake_canvas_to_material(ReelPrint.paired_canvas(ReelPrint.create_belly_glass_canvas(2), ReelPrint.create_belly_glass_canvas(3)), _belly_print, false)


func _sync_wild_print(multiplier: int) -> void:
	if multiplier == _wild_print:
		return
	_wild_print = multiplier
	for material: StandardMaterial3D in [_reel_print, _marquee_print, _belly_print]:
		ReelPrint.select_multiplier(material, multiplier)


func _update_high_bill_fx(phase: float) -> void:
	var scan: float = smoothstep(0.22, 0.53, phase)
	var flash: float = smoothstep(0.48, 0.54, phase) - smoothstep(0.68, 0.94, phase)
	var tint: Color = Color("ffbc32").lerp(Color("29ff91"), flash).lerp(Color("ffda49"), smoothstep(0.62, 0.74, phase))
	var power: float = 0.74 + 0.21 * sin(_instrument_time * 2.2) + 3.0 * flash
	if _high_bill_led_mat != null:
		_high_bill_led_mat.albedo_color = tint
		_high_bill_led_mat.emission_enabled = true
		_high_bill_led_mat.emission = tint
		_high_bill_led_mat.emission_energy_multiplier = power
	if _high_bill_led_b_mat != null:
		_high_bill_led_b_mat.albedo_color = tint
		_high_bill_led_b_mat.emission_enabled = true
		_high_bill_led_b_mat.emission = tint
		_high_bill_led_b_mat.emission_energy_multiplier = power
	if _high_bill_led_halo != null:
		_high_bill_led_halo.scale = Vector3.ONE * (1.0 + 0.5 * flash)
	if _high_bill_uv_bar_mat != null:
		var bar_tint: Color = Color("56d7fa").lerp(Color("b4ff48"), flash)
		_high_bill_uv_bar_mat.albedo_color = bar_tint
		_high_bill_uv_bar_mat.emission_enabled = true
		_high_bill_uv_bar_mat.emission = bar_tint
		_high_bill_uv_bar_mat.emission_energy_multiplier = 0.65 + flash * 2.4
	if _high_bill_uv_sweep != null and _high_bill_uv_sweep_mat != null:
		_high_bill_uv_sweep.visible = scan > 0.0 and scan < 1.0
		_high_bill_uv_sweep.position.x = 0.360 - cos(TAU * scan) * 0.078
		_high_bill_uv_sweep_mat.albedo_color = Color(0.5, 0.65, 1.0, sin(PI * scan))
	if _high_bill_reward != null:
		PropMotion.bill_reward(_high_bill_reward, phase)


func _trigger_high_bill_bonus_fx() -> void:
	_high_bill_bonus_fx_time = 0.70


func _reset_high_bill_fx() -> void:
	_high_bill_bonus_fx_time = 0.0
	if _high_bill_uv_sweep != null:
		_high_bill_uv_sweep.visible = false
	if _high_bill_uv_sweep_mat != null:
		_high_bill_uv_sweep_mat.albedo_color.a = 0.0
	if _high_bill_reward != null:
		PropMotion.bill_reward(_high_bill_reward, 0.0)
	if GameState.has_upgrade(Catalog.ID_HIGH_BILL_MODULE):
		_update_high_bill_fx(0.0)


func _sync_upgrades() -> void:
	var has_high_bill: bool = GameState.has_upgrade(Catalog.ID_HIGH_BILL_MODULE)
	_set_button_group_enabled(_high_bill_btn_group, has_high_bill)
	if _high_bill_blank_plate != null:
		_high_bill_blank_plate.visible = not has_high_bill
	if _high_bill_uv_bar != null:
		_high_bill_uv_bar.visible = has_high_bill
	if _high_bill_led_mat != null:
		if has_high_bill:
			_high_bill_led_mat.albedo_color = Color("#ffd559")
			_high_bill_led_mat.emission_enabled = true
			_high_bill_led_mat.emission = Color("#ffbe3b")
			_high_bill_led_mat.emission_energy_multiplier = 1.65
		else:
			_high_bill_led_mat.albedo_color = Color("#3c3322")
			_high_bill_led_mat.emission_enabled = false
			_high_bill_led_mat.emission_energy_multiplier = 0.0
	if _high_bill_led_b_mat != null:
		if has_high_bill:
			_high_bill_led_b_mat.albedo_color = Color("#ffd559")
			_high_bill_led_b_mat.emission_enabled = true
			_high_bill_led_b_mat.emission = Color("#ffbe3b")
			_high_bill_led_b_mat.emission_energy_multiplier = 0.65
		else:
			_high_bill_led_b_mat.albedo_color = Color("#3c3322")
			_high_bill_led_b_mat.emission_enabled = false
			_high_bill_led_b_mat.emission_energy_multiplier = 0.0
	if _high_bill_led_halo != null:
		_high_bill_led_halo.visible = has_high_bill
	if not has_high_bill:
		_reset_high_bill_fx()

	var has_weighted: bool = GameState.has_upgrade(Catalog.ID_SLOT_WEIGHTED_LEVER)
	if _lever_knob != null:
		_lever_knob.visible = not has_weighted
		_lever_knob.material_override = _lever_knob_gem_mat if has_weighted else _lever_knob_default_mat

	_sync_wild_print(3 if has_weighted else 2)
	_weighted_arm.visible = has_weighted
	_weighted_drum.visible = has_weighted
	if _lever_knob != null:
		_lever_knob.scale = Vector3.ONE * (1.17 if has_weighted else 1.0)
	_set_button_group_enabled(_turbo_prop, GameState.has_upgrade(Catalog.ID_SLOT_TURBO_MOTOR))

	var brake_lv: int = GameState.get_upgrade_level(Catalog.ID_SLOT_MAGNETIC_BRAKE)
	_drive_loom.visible = brake_lv == 0
	if _brake_prop_lv1 != null:
		_brake_prop_lv1.visible = brake_lv >= 1
	if _brake_prop_lv2 != null:
		_brake_prop_lv2.visible = brake_lv >= 2

	var has_sensor: bool = GameState.has_upgrade(Catalog.ID_SLOT_HEAT_SENSOR)
	_set_button_group_enabled(_heat_sensor_root, has_sensor)

	_oil_installed = _oil_installed or GameState.slot_lucky_oil_charges > 0
	_set_button_group_enabled(_oil_badge_root, _oil_installed)
	_refresh_displays()


func _set_button_group_enabled(group: Node3D, enabled: bool) -> void:
	if group == null:
		return
	if not enabled and _hovered_cap != null and group.is_ancestor_of(_hovered_cap):
		_clear_hover()
	group.visible = enabled
	for child: Node in group.find_children("*", "Area3D", true, false):
		(child as Area3D).input_ray_pickable = enabled and visible


func _refresh_displays() -> void:
	if _vfd_credit_label != null:
		_vfd_credit_label.text = "$%d" % GameState.machine_credit
	if _vfd_bet_label != null:
		_vfd_bet_label.text = "$%d" % _selected_bet
	if _vfd_win_label != null:
		var last_win: int = _countup_displayed if _countup_active else (_active_result.total_payout if _active_result != null else 0)
		var final_win: int = _active_result.total_payout if _active_result != null else (_countup_target if _countup_active else 0)
		_vfd_win_label.text = "$%d" % last_win
		if final_win > 0:
			var big_w: bool = (_active_result != null and _active_result.is_big_win()) or final_win >= 100
			# 终端反显高亮：亮绿底黑字（大奖叠加琥珀金底块）
			_vfd_win_label.modulate = CRT_WIN_INK
			_vfd_win_label.outline_size = 0
			if _vfd_win_bg_mat != null:
				_vfd_win_bg_mat.albedo_color = Color(1.0, 0.82, 0.25, 0.94) if big_w else Color(0.24, 1.0, 0.54, 0.92)
		else:
			_vfd_win_label.modulate = CRT_HEADER
			_vfd_win_label.outline_size = 6
			if _vfd_win_bg_mat != null:
				_vfd_win_bg_mat.albedo_color.a = 0.0
	_refresh_mini_vfd()
	_refresh_devices()
	_refresh_button_states()


func _refresh_button_states() -> void:
	var credit: int = GameState.machine_credit
	var max_tier: int = _get_max_unlocked_bet()
	if _bet_max_main_label != null:
		_bet_max_main_label.text = "MAX $%d" % max_tier
	_apply_cap_visual_state(_bet_cycle_btn_cap, _is_spinning, _is_spinning)
	_apply_cap_visual_state(_bet_max_btn_cap, _is_spinning, _is_spinning or credit < max_tier)
	_apply_cap_visual_state(_tito_slot_rim, _is_spinning, _is_spinning or credit <= 0)

	var can_slam_stop: bool = _is_spinning and _slam_stop_armed and not _slam_stop_triggered
	if _spin_btn_main_label != null:
		_spin_btn_main_label.text = "STOP" if can_slam_stop else "SPIN"

	var spin_locked: bool = _is_spinning and not can_slam_stop
	var spin_dimmed: bool = spin_locked or (not _is_spinning and not _countup_active and credit < _selected_bet)
	_apply_cap_visual_state(_spin_btn_cap, spin_locked, spin_dimmed)

	var spin_lit: bool = can_slam_stop or (not _is_spinning and (credit >= _selected_bet or _countup_active))
	if _spin_under_glow_mat != null:
		_spin_under_glow_mat.albedo_color = Color(1.0, 0.16, 0.28, 0.62 if can_slam_stop else (0.48 if spin_lit else 0.08))
	if _spin_well_glow_mat != null:
		_spin_well_glow_mat.emission_energy_multiplier = 1.75 if can_slam_stop else (1.35 if spin_lit else 0.14)


func _apply_cap_visual_state(cap: MeshInstance3D, hard_locked: bool, dimmed: bool) -> void:
	if cap == null:
		return
	var prev_locked: bool = bool(_cap_disabled.get(cap, false))
	var prev_dimmed: bool = bool(_cap_dimmed.get(cap, false))
	_cap_disabled[cap] = hard_locked
	_cap_dimmed[cap] = dimmed
	if hard_locked and _hovered_cap == cap:
		_clear_hover()
	var mat: StandardMaterial3D = cap.material_override as StandardMaterial3D
	if mat == null:
		return
	var base_alb: Color = _cap_base_albedo.get(cap, mat.albedo_color) as Color
	var base_em: Color = _cap_base_emission.get(cap, mat.emission) as Color
	var base_g: float = float(_cap_base_glow.get(cap, 0.54))
	var hover_g: float = float(_cap_hover_glow.get(cap, 0.96))
	if dimmed:
		_kill_cap_glow_tween(cap)
		mat.albedo_color = base_alb.darkened(0.46)
		mat.emission = base_em.darkened(0.35)
		mat.emission_energy_multiplier = 0.11 if hard_locked else 0.16
	else:
		mat.albedo_color = base_alb
		mat.emission = base_em
		var target_g: float = hover_g if _hovered_cap == cap else base_g
		if prev_dimmed or prev_locked:
			_kill_cap_glow_tween(cap)
			mat.emission_energy_multiplier = target_g
		else:
			var active_tw: Tween = _cap_glow_tweens.get(cap) as Tween
			if active_tw == null or not active_tw.is_valid():
				mat.emission_energy_multiplier = target_g
	var lbls: Array = _cap_caption_labels.get(cap, []) as Array
	for item: Variant in lbls:
		var pair: Array = item as Array
		var lbl: Label3D = pair[0] as Label3D
		var base_col: Color = pair[1] as Color
		if lbl != null:
			lbl.modulate = base_col.darkened(0.48) if dimmed else base_col


func _update_spin_ready_breath(delta: float) -> void:
	if _spin_btn_cap == null or bool(_cap_dimmed.get(_spin_btn_cap, false)):
		return
	var ready: bool = not _is_spinning and GameState.machine_credit >= _selected_bet
	if not ready:
		return
	_spin_breath_time += delta
	var wave: float = 0.5 + 0.5 * sin(_spin_breath_time * TAU * SPIN_BREATH_HZ)
	if _hovered_cap != _spin_btn_cap:
		var push_tw: Tween = _cap_push_tweens.get(_spin_btn_cap) as Tween
		var glow_tw: Tween = _cap_glow_tweens.get(_spin_btn_cap) as Tween
		if (push_tw == null or not push_tw.is_valid()) and (glow_tw == null or not glow_tw.is_valid()):
			var mat: StandardMaterial3D = _spin_btn_cap.material_override as StandardMaterial3D
			if mat != null:
				var base_g: float = float(_cap_base_glow.get(_spin_btn_cap, 0.68))
				mat.emission_energy_multiplier = base_g + wave * 0.24
	if _spin_under_glow_mat != null:
		_spin_under_glow_mat.albedo_color.a = 0.36 + wave * 0.26
	if _spin_well_glow_mat != null:
		_spin_well_glow_mat.emission_energy_multiplier = 1.10 + wave * 0.72


func _set_status(msg: String) -> void:
	if _status_label != null:
		_status_label.text = msg
		var size_px: int = _status_label.font_size
		var width_px: float = _mono_font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		_status_label.pixel_size = minf(VFD_STATUS_HEIGHT / float(size_px), 0.352 / maxf(width_px, 1.0))


func _sync_slot_state() -> void:
	# 预热隐藏或休眠的老虎机模块不得向当前活跃模式覆盖发布默认状态。
	if mode_config != null and not is_mode_active and GameState.active_game_mode != mode_id:
		return
	GameState.update_slot_state({
		"bet": _selected_bet,
		"is_spinning": _is_spinning,
		"auto_spin": _auto_spin,
		"oil_respin": _oil_respin,
		"oil_auto": _oil_auto,
		"turbo_fast": _fast,
		"heat_anneal_armed": _heat_anneal_armed,
		"big_win_pause": _big_win_pause,
		"last_win": _active_result.total_payout if _active_result != null else 0,
	})


func _highlight_winning_lines(result: SlotSpinResult) -> void:
	_clear_payline_highlights()
	if result == null or result.winning_lines.is_empty():
		return
	for wl: Dictionary in result.winning_lines:
		var idx: int = int(wl.get("line_index", -1))
		if idx >= 0 and idx < _payline_nodes.size():
			_winning_line_indices.append(idx)
			_win_lines_data.append(wl)
	if _winning_line_indices.is_empty():
		return
	_win_cycle_elapsed = 0.0
	_win_cycle_index = -1
	_shimmer_time = 0.0
	_apply_win_line_presentation(_winning_line_indices, true)


func _clear_payline_highlights() -> void:
	_kill_win_pop_tweens()
	_winning_line_indices.clear()
	_win_lines_data.clear()
	_active_display_lines.clear()
	_payline_pulse_time = 0.0
	_shimmer_time = 0.0
	_win_cycle_elapsed = 0.0
	_win_cycle_index = -1

	for n: Node3D in _payline_nodes:
		if n != null:
			n.visible = false
	for col: int in range(_cell_dimmer_meshes.size()):
		for row: int in range(_cell_dimmer_meshes[col].size()):
			var tw: Tween = _cell_dimmer_tweens[col][row] as Tween
			if tw != null and tw.is_valid():
				tw.kill()
			var dm: MeshInstance3D = _cell_dimmer_meshes[col][row] as MeshInstance3D
			var dmat: StandardMaterial3D = _cell_dimmer_mats[col][row] as StandardMaterial3D
			if dm != null:
				dm.visible = false
			if dmat != null:
				dmat.albedo_color.a = 0.0
			var sm: MeshInstance3D = _cell_shimmer_meshes[col][row] as MeshInstance3D
			if sm != null:
				sm.visible = false

	for line_idx: int in range(_payline_badge_mats.size()):
		var col: Color = SlotMachineConfig.PAYLINE_COLORS[line_idx]
		var bm: StandardMaterial3D = _payline_badge_mats[line_idx]
		if bm != null:
			bm.albedo_color = col.darkened(0.46)
			bm.emission = col
			bm.emission_energy_multiplier = 0.34
		for lbl_v: Variant in (_payline_badge_labels[line_idx] as Array):
			var lbl: Label3D = lbl_v as Label3D
			if lbl != null:
				lbl.modulate = Color("#efeaf8")
		for halo_v: Variant in (_payline_badge_halos[line_idx] as Array):
			var hm: MeshInstance3D = halo_v as MeshInstance3D
			if hm != null:
				hm.visible = false


func _kill_win_pop_tweens() -> void:
	for tw: Tween in _win_pop_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_win_pop_tweens.clear()


func _apply_win_line_presentation(display_lines: Array[int], stagger_pop: bool) -> void:
	_kill_win_pop_tweens()
	_active_display_lines = display_lines.duplicate()
	var is_headless: bool = DisplayServer.get_name() == "headless"

	# 1) 统计当前展示中奖线覆盖的格点与主色
	var lit_cells: Dictionary = {}
	for line_idx: int in display_lines:
		if line_idx < 0 or line_idx >= SlotMachineConfig.PAYLINES.size():
			continue
		var rows: Array = SlotMachineConfig.PAYLINES[line_idx]
		var lcol: Color = SlotMachineConfig.PAYLINE_COLORS[line_idx]
		for col_i: int in range(3):
			var key: Vector2i = Vector2i(col_i, int(rows[col_i]))
			if not lit_cells.has(key):
				lit_cells[key] = lcol

	# 2) Layer 1 非中奖格平滑压暗 + Layer 2a 中奖格霓虹扫光启停
	for col_i: int in range(_cell_dimmer_meshes.size()):
		for row_i: int in range(_cell_dimmer_meshes[col_i].size()):
			var key: Vector2i = Vector2i(col_i, row_i)
			var is_lit: bool = lit_cells.has(key)
			var dm: MeshInstance3D = _cell_dimmer_meshes[col_i][row_i] as MeshInstance3D
			var dmat: StandardMaterial3D = _cell_dimmer_mats[col_i][row_i] as StandardMaterial3D
			var prev_tw: Tween = _cell_dimmer_tweens[col_i][row_i] as Tween
			if prev_tw != null and prev_tw.is_valid():
				prev_tw.kill()
			var target_a: float = 0.0 if is_lit else 0.62
			if dm != null and dmat != null:
				if is_headless:
					dmat.albedo_color.a = target_a
					dm.visible = target_a > 0.01
				else:
					dm.visible = true
					var dtw: Tween = create_tween()
					_cell_dimmer_tweens[col_i][row_i] = dtw
					dtw.tween_property(dmat, "albedo_color:a", target_a, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
					if is_lit:
						dtw.tween_callback(func() -> void:
							if is_instance_valid(dm):
								dm.visible = false
						)
			var sm: MeshInstance3D = _cell_shimmer_meshes[col_i][row_i] as MeshInstance3D
			var smat: ShaderMaterial = _cell_shimmer_mats[col_i][row_i] as ShaderMaterial
			if sm != null and smat != null:
				sm.visible = is_lit
				if is_lit:
					smat.set_shader_parameter("tint_color", lit_cells[key] as Color)
					smat.set_shader_parameter("sweep_progress", -0.15 + float(col_i) * 0.24)

	# 3) Layer 2b + Layer 3 中奖框与格间断开能量桥显隐 + 左→右阶梯弹亮（0.00s -> 0.08s -> 0.16s）
	for line_idx: int in range(_payline_nodes.size()):
		var active: bool = display_lines.has(line_idx)
		var lnode: Node3D = _payline_nodes[line_idx]
		if lnode != null:
			lnode.visible = active
		if active and line_idx < _payline_cell_nodes.size():
			var cell_list: Array = _payline_cell_nodes[line_idx] as Array
			for c_idx: int in range(cell_list.size()):
				var cn: Node3D = cell_list[c_idx] as Node3D
				if cn == null:
					continue
				if stagger_pop and not is_headless:
					cn.scale = Vector3(1.03, 1.018, 1.0)
					cn.visible = false
					var ptw: Tween = create_tween()
					if c_idx > 0:
						ptw.tween_interval(float(c_idx) * 0.08)
					ptw.tween_callback(func() -> void:
						if is_instance_valid(cn):
							cn.visible = true
					)
					ptw.tween_property(cn, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
					_win_pop_tweens.append(ptw)
				else:
					cn.visible = true
					cn.scale = Vector3.ONE

	# 4) Layer 4 左右 1–5 线号灯牌强对比联动（命中满饱和+光晕+箭头，未命中压暗至 0.04）
	for line_idx: int in range(_payline_badge_mats.size()):
		var active: bool = display_lines.has(line_idx)
		var col: Color = SlotMachineConfig.PAYLINE_COLORS[line_idx]
		var bm: StandardMaterial3D = _payline_badge_mats[line_idx]
		if bm != null:
			bm.albedo_color = col.lightened(0.14) if active else col.darkened(0.82)
			bm.emission = col
			bm.emission_energy_multiplier = 2.65 if active else 0.04
		for lbl_v: Variant in (_payline_badge_labels[line_idx] as Array):
			var lbl: Label3D = lbl_v as Label3D
			if lbl != null:
				lbl.modulate = Color("#0c0614") if active else Color("#6a627a")
		for halo_v: Variant in (_payline_badge_halos[line_idx] as Array):
			var hm: MeshInstance3D = halo_v as MeshInstance3D
			if hm != null:
				hm.visible = active


func _update_win_highlights(delta: float) -> void:
	_payline_pulse_time += delta
	_shimmer_time += delta
	var pulse: float = 0.55 + 0.45 * sin(_payline_pulse_time * 7.2)

	# 脉冲更新当前展示的中奖线框、核心角标、空心外溢光晕与线号灯牌（防多线叠爆过曝泛白）
	var multi_damp: float = 0.78 if _active_display_lines.size() > 1 else 1.0
	for line_idx: int in _active_display_lines:
		if line_idx >= 0 and line_idx < _payline_mats.size():
			_payline_mats[line_idx].emission_energy_multiplier = (1.35 + pulse * 0.78) * multi_damp
		if line_idx >= 0 and line_idx < _payline_core_mats.size():
			_payline_core_mats[line_idx].emission_energy_multiplier = (1.38 + pulse * 0.65) * multi_damp
		if line_idx >= 0 and line_idx < _payline_aura_mats.size():
			_payline_aura_mats[line_idx].albedo_color.a = (0.42 + pulse * 0.24) * multi_damp
		if line_idx >= 0 and line_idx < _payline_badge_mats.size():
			_payline_badge_mats[line_idx].emission_energy_multiplier = 1.95 + pulse * 0.95

	# 霓虹斜向光束从左到右连续扫过中奖格
	var cycle_t: float = fmod(_shimmer_time, 1.45) / 1.45
	var base_sweep: float = lerpf(-0.45, 1.65, cycle_t)
	for col_i: int in range(_cell_shimmer_meshes.size()):
		for row_i: int in range(_cell_shimmer_meshes[col_i].size()):
			var sm: MeshInstance3D = _cell_shimmer_meshes[col_i][row_i] as MeshInstance3D
			if sm != null and sm.visible:
				var smat: ShaderMaterial = _cell_shimmer_mats[col_i][row_i] as ShaderMaterial
				if smat != null:
					smat.set_shader_parameter("sweep_progress", base_sweep - float(col_i) * 0.22)
					smat.set_shader_parameter("border_glow", 0.34 + pulse * 0.26)

	# 多线中奖时：先全线齐亮 0.90s，随后逐线轮播并在 VFD 显示单线信息
	if _win_lines_data.size() > 1:
		_win_cycle_elapsed += delta
		if _win_cycle_elapsed >= MULTI_LINE_ALL_HOLD:
			var slot_count: int = _win_lines_data.size() + 1
			var slot: int = int(floor((_win_cycle_elapsed - MULTI_LINE_ALL_HOLD) / MULTI_LINE_CYCLE_INTERVAL)) % slot_count
			var desired_idx: int = slot if slot < _win_lines_data.size() else -1
			if desired_idx != _win_cycle_index:
				_win_cycle_index = desired_idx
				if _win_cycle_index < 0:
					_apply_win_line_presentation(_winning_line_indices, false)
					if _active_result != null:
						if _active_result.total_payout < GameState.SLOT_TITO_PHYSICAL_THRESHOLD:
							_set_status("CREDITED +$%d (%dL)" % [_active_result.total_payout, _win_lines_data.size()])
						else:
							_set_status("WIN +$%d (%dL) • TITO" % [_active_result.total_payout, _win_lines_data.size()])
				else:
					var wl: Dictionary = _win_lines_data[_win_cycle_index]
					var l_idx: int = int(wl.get("line_index", 0))
					_apply_win_line_presentation([l_idx], true)
					var sym_id: String = str(wl.get("symbol_id", ""))
					var sym_tag: String = _symbol_short_code(sym_id, bool(wl.get("is_any_bar", false)))
					_set_status("LINE %d • %s +$%d" % [l_idx + 1, sym_tag, int(wl.get("payout", 0))])


func _symbol_short_code(sym_id: String, is_any_bar: bool) -> String:
	if is_any_bar:
		return "ANY BAR"
	match sym_id:
		SlotMachineConfig.SYM_CHERRY:
			return "CHERRY"
		SlotMachineConfig.SYM_LEMON:
			return "LEMON"
		SlotMachineConfig.SYM_BAR_1:
			return "1-BAR"
		SlotMachineConfig.SYM_BELL:
			return "BELL"
		SlotMachineConfig.SYM_BAR_3:
			return "3-BAR"
		SlotMachineConfig.SYM_SEVEN:
			return "777"
		SlotMachineConfig.SYM_WILD_2X:
			return "%dX WILD" % _wild_print
		SlotMachineConfig.SYM_DIAMOND:
			return "DIAMOND"
		_:
			return "WIN"


func _set_near_miss_visual(active: bool) -> void:
	if _near_miss_frame != null:
		_near_miss_frame.visible = active
	if _near_miss_light != null:
		if active:
			_hopper_light.visible = false
		_near_miss_light.visible = active and _at_machine and is_mode_active

	# 听牌时前两列轻度半透明压暗聚焦第 3 列 + 相机 FOV 轻度微收
	var is_headless: bool = DisplayServer.get_name() == "headless"
	for col_i: int in range(mini(2, _cell_dimmer_meshes.size())):
		for row_i: int in range(_cell_dimmer_meshes[col_i].size()):
			if not active and not _winning_line_indices.is_empty():
				continue
			var dm: MeshInstance3D = _cell_dimmer_meshes[col_i][row_i] as MeshInstance3D
			var dmat: StandardMaterial3D = _cell_dimmer_mats[col_i][row_i] as StandardMaterial3D
			var prev_tw: Tween = _cell_dimmer_tweens[col_i][row_i] as Tween
			if prev_tw != null and prev_tw.is_valid():
				prev_tw.kill()
			var target_a: float = 0.44 if active else 0.0
			if dm != null and dmat != null:
				if is_headless:
					dmat.albedo_color.a = target_a
					dm.visible = target_a > 0.01
				else:
					dm.visible = true
					var dtw: Tween = create_tween()
					_cell_dimmer_tweens[col_i][row_i] = dtw
					dtw.tween_property(dmat, "albedo_color:a", target_a, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
					if not active:
						dtw.tween_callback(func() -> void:
							if is_instance_valid(dm):
								dm.visible = false
						)
	if active:
		_set_camera_fov_focus(NEAR_MISS_FOV_OFFSET, 0.34)
	else:
		_reset_camera_fov(0.26)


func _on_countup_step(progress: float, target_amount: int) -> void:
	var val: int = clampi(roundi(float(target_amount) * progress), 0, target_amount)
	if val != _countup_displayed:
		_countup_displayed = val
		if _vfd_win_label != null:
			_vfd_win_label.text = "$%d" % _countup_displayed
			var pop: float = 1.0 + 0.14 * sin(progress * PI)
			_vfd_win_label.scale = Vector3(pop, pop, 1.0)
		var now_sec: float = float(Time.get_ticks_msec()) * 0.001
		if now_sec - _countup_last_tick_sec >= 0.048:
			_countup_last_tick_sec = now_sec
			EventBus.sfx_requested.emit("slot_count_tick", lerpf(0.88, 1.46, progress))


func _finish_win_countup() -> void:
	_kill_countup_tween()
	var final_val: int = _countup_target
	_countup_active = false
	_countup_displayed = final_val
	if _vfd_win_label != null:
		if final_val > 0:
			_vfd_win_label.text = "$%d" % final_val
		_vfd_win_label.scale = Vector3.ONE
	if _pending_auto_credit_amount > 0:
		var credited: int = _pending_auto_credit_amount
		_pending_auto_credit_amount = 0
		_set_status("CREDITED +$%d" % credited)
		EventBus.sfx_requested.emit("tray_win_small", randf_range(1.06, 1.14))
		_pulse_vfd_credit_label()
	_refresh_button_states()


func _kill_credit_pulse_tween() -> void:
	if _credit_pulse_tween != null and _credit_pulse_tween.is_valid():
		_credit_pulse_tween.kill()
	_credit_pulse_tween = null


func _pulse_vfd_credit_label() -> void:
	if DisplayServer.get_name() == "headless" or _vfd_credit_label == null:
		return
	_kill_credit_pulse_tween()
	_vfd_credit_label.scale = Vector3(1.18, 1.18, 1.0)
	_vfd_credit_label.modulate = Color("#b8ffea")
	_credit_pulse_tween = create_tween()
	_credit_pulse_tween.tween_property(_vfd_credit_label, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_credit_pulse_tween.parallel().tween_property(_vfd_credit_label, "modulate", MINT_VFD, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _on_slot_tito_auto_credited(_amount: int, _new_credit: int) -> void:
	if not _build_complete:
		return
	if mode_config != null and not is_mode_active:
		return
	_pulse_vfd_credit_label()


func _kill_countup_tween() -> void:
	if _countup_tween != null and _countup_tween.is_valid():
		_countup_tween.kill()
	_countup_tween = null


func _add_camera_trauma(amount: float) -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var cam: Camera3D = vp.get_camera_3d()
	if cam is StationCamera:
		(cam as StationCamera).add_trauma(amount)


func _set_camera_fov_focus(delta_deg: float, duration: float) -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var cam: Camera3D = vp.get_camera_3d()
	if cam is StationCamera:
		(cam as StationCamera).set_focus_fov_offset(delta_deg, duration)


func _reset_camera_fov(duration: float) -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var cam: Camera3D = vp.get_camera_3d()
	if cam is StationCamera:
		(cam as StationCamera).reset_fov(duration)


func _stop_to_angle(stop_index: int) -> float:
	var wrapped: int = posmod(stop_index, SlotMachineConfig.REEL_STOP_COUNT)
	return fposmod(-float(wrapped) * STEP_ANGLE, TAU)


func _apply_reel_angles_immediate(stops: Array[int]) -> void:
	for i: int in range(mini(stops.size(), _reel_drums.size())):
		var ang: float = _stop_to_angle(stops[i])
		_reel_stops[i] = posmod(stops[i], SlotMachineConfig.REEL_STOP_COUNT)
		_set_reel_pose(i, ang)


func _on_money_changed(_cash: int, _delta: int) -> void:
	if not _build_complete:
		return
	_refresh_displays()


func _on_machine_credit_changed(_credit: int) -> void:
	if not _build_complete:
		return
	_refresh_displays()


func _sync_machine_lights() -> void:
	var focused: bool = _at_machine and is_mode_active
	_bay_light.visible = focused
	for rail_light: OmniLight3D in _rail_lights:
		rail_light.visible = focused
	if _candle_light != null:
		_candle_light.visible = focused
	_near_miss_light.visible = focused and _near_miss_active
	_hopper_light.visible = focused and not _near_miss_active and _hopper_light.light_energy > 0.005


func _on_station_changed(station_name: String) -> void:
	if not is_mode_active or not _build_complete:
		return
	_at_machine = station_name == "machine"
	_sync_machine_lights()
	if not _at_machine:
		_auto_spin = false
		_reset_handle()
		_finish_win_countup()
		_reset_camera_fov(0.18)
		_clear_hover()
		_refresh_auto_button_visual()
		_sync_slot_state()


func _on_upgrade_state_changed(_item_id: String, _value: int) -> void:
	if not _build_complete:
		return
	_sync_upgrades()


func _reset_handle() -> void:
	_clear_note()
	_mechanisms.reset_feeds()
	_lever_dragging = false
	if _lever_tween != null and _lever_tween.is_valid():
		_lever_tween.kill()
	_set_lever_pull_ratio(0.0)


func _on_game_reset() -> void:
	if not _build_complete:
		return
	_reset_handle()
	_oil_respin = false
	_oil_installed = false
	_fast = true
	_oil_auto = true
	_set_device_feedback("")
	_reset_magnetic_brake_fx()
	_reset_high_bill_fx()
	for i: int in range(_reel_tweens.size()):
		if _reel_tweens[i] != null and _reel_tweens[i].is_valid():
			_reel_tweens[i].kill()
	_kill_countup_tween()
	_kill_credit_pulse_tween()
	_is_spinning = false
	_auto_spin = false
	_heat_anneal_armed = false
	_big_win_pause = false
	_slam_stop_armed = false
	_slam_stop_triggered = false
	_near_miss_active = false
	_countup_active = false
	_countup_target = 0
	_countup_displayed = 0
	_pending_auto_credit_amount = 0
	_reel_stopped_flags = [true, true, true]
	_active_result = null
	_selected_bet = SlotMachineConfig.DEFAULT_BET
	_clear_payline_highlights()
	_clear_tito_slips()
	_set_near_miss_visual(false)
	_reset_camera_fov(0.0)
	if _vfd_win_label != null:
		_vfd_win_label.scale = Vector3.ONE
	if _vfd_credit_label != null:
		_vfd_credit_label.scale = Vector3.ONE
		_vfd_credit_label.modulate = MINT_VFD
	if _hopper_coin_particles != null:
		_hopper_coin_particles.emitting = false
		_hopper_coin_particles.visible = false
	if _hopper_light != null:
		_hopper_light.light_energy = 0.0
		_hopper_light.visible = false
	_apply_reel_angles_immediate([10, 9, 7])
	_select_bet(_selected_bet, false)
	_refresh_auto_button_visual()
	_sync_upgrades()
	_set_status("READY • PULL OR [SPACE]")
	_sync_slot_state()


func _refresh_mini_vfd() -> void:
	if _mini_vfd_top_label == null or _mini_vfd_bot_label == null:
		return
	var accent_col: Color = MINT_VFD
	var mini_win_col: Color = Color(0.24, 1.0, 0.54, 0.0)
	if _near_miss_active:
		_mini_vfd_top_label.text = "HOLD"
		_mini_vfd_top_label.modulate = GOLD_BRIGHT
		_mini_vfd_top_label.outline_size = 6
		_mini_vfd_bot_label.text = "轴 3"
		_mini_vfd_bot_label.modulate = CRIMSON_NEON
		accent_col = GOLD_BRIGHT
	elif _is_spinning:
		_mini_vfd_top_label.text = "SPIN"
		_mini_vfd_top_label.modulate = MINT_VFD
		_mini_vfd_top_label.outline_size = 6
		_mini_vfd_bot_label.text = "5 线"
		_mini_vfd_bot_label.modulate = CRT_HEADER
		accent_col = MINT_VFD
	elif _active_result != null and _active_result.total_payout > 0:
		var big_w: bool = _active_result.is_big_win()
		_mini_vfd_top_label.text = "JP!" if _active_result.is_jackpot else "WIN!"
		_mini_vfd_top_label.modulate = CRT_WIN_INK
		_mini_vfd_top_label.outline_size = 0
		_mini_vfd_bot_label.text = "中%d线" % maxi(1, _active_result.winning_lines.size())
		_mini_vfd_bot_label.modulate = GOLD_BRIGHT if big_w else TEXT_WIN
		accent_col = GOLD_BRIGHT if big_w else TEXT_WIN
		mini_win_col = Color(1.0, 0.82, 0.25, 0.92) if big_w else Color(0.24, 1.0, 0.54, 0.92)
	else:
		var has_weighted: bool = GameState.has_upgrade(Catalog.ID_SLOT_WEIGHTED_LEVER)
		_mini_vfd_top_label.text = "5 线"
		_mini_vfd_top_label.modulate = MINT_VFD
		_mini_vfd_top_label.outline_size = 6
		_mini_vfd_bot_label.text = "W×3" if has_weighted else "W×2"
		_mini_vfd_bot_label.modulate = GOLD_BRIGHT if has_weighted else CRT_HEADER
		accent_col = GOLD_BRIGHT if has_weighted else MINT_VFD
	if _mini_vfd_accent_mat != null:
		_mini_vfd_accent_mat.albedo_color = accent_col
		_mini_vfd_accent_mat.emission = accent_col
	if _mini_vfd_win_bg_mat != null:
		_mini_vfd_win_bg_mat.albedo_color = mini_win_col


func _update_cabinet_lighting_matrix(delta: float) -> void:
	_cabinet_fx_time += delta
	var has_win: bool = not _winning_line_indices.is_empty()
	var is_big: bool = has_win and _active_result != null and (_active_result.is_big_win() or _active_result.is_jackpot)

	# 1) 机顶双色警报塔灯 + 双色霓虹灯管+ 顶洗墙灯 + 落币斗暖金灯协同联动
	var amber_e: float = 0.42
	var crimson_e: float = 0.16
	var candle_light_e: float = 0.14
	var candle_light_col: Color = AMBER_NEON
	var left_rail_e: float = 1.04
	var right_rail_e: float = 0.98
	var left_halo_a: float = 0.34
	var right_halo_a: float = 0.34
	var wash_e: float = 0.55
	# 待机只亮灯带，中奖时才让点光源占用 Compatibility 的光源槽位。
	var hopper_light_e: float = 0.0
	var hopper_strip_e: float = 0.85

	if _near_miss_active:
		var nm_pulse: float = 0.5 + 0.5 * sin(_cabinet_fx_time * 24.0)
		amber_e = 0.55 + nm_pulse * 2.35
		crimson_e = 0.20 + (1.0 - nm_pulse) * 0.55
		candle_light_e = 0.30 + nm_pulse * 1.15
		candle_light_col = GOLD_BRIGHT
		left_rail_e = 1.15 + nm_pulse * 1.10
		right_rail_e = 1.15 + (1.0 - nm_pulse) * 1.10
		left_halo_a = 0.42 + nm_pulse * 0.34
		right_halo_a = 0.42 + (1.0 - nm_pulse) * 0.34
		wash_e = 1.05 + nm_pulse * 1.05
	elif is_big:
		var strobe_a: float = 0.5 + 0.5 * sin(_cabinet_fx_time * 22.0)
		var strobe_b: float = 0.5 + 0.5 * sin(_cabinet_fx_time * 22.0 + PI)
		amber_e = 0.48 + strobe_a * 2.85
		crimson_e = 0.48 + strobe_b * 2.85
		candle_light_e = 1.45 + 0.45 * absf(sin(_cabinet_fx_time * 11.0))
		candle_light_col = AMBER_NEON.lerp(CRIMSON_NEON, strobe_b)
		left_rail_e = 1.45 + strobe_b * 1.20
		right_rail_e = 1.45 + strobe_a * 1.20
		left_halo_a = 0.52 + strobe_b * 0.38
		right_halo_a = 0.52 + strobe_a * 0.38
		wash_e = 1.40 + strobe_a * 1.05
		hopper_light_e = 1.25 + strobe_a * 0.45
		hopper_strip_e = 1.85 + strobe_a * 1.10
	elif has_win:
		var wave_a: float = 0.5 + 0.5 * sin(_cabinet_fx_time * 9.5)
		var wave_b: float = 0.5 + 0.5 * sin(_cabinet_fx_time * 9.5 + PI)
		amber_e = 0.36 + wave_a * 2.15
		crimson_e = 0.36 + wave_b * 2.15
		candle_light_e = 0.72 + wave_a * 0.32
		candle_light_col = AMBER_NEON.lerp(CRIMSON_NEON, wave_b)
		left_rail_e = 1.35 + wave_b * 0.85
		right_rail_e = 1.35 + wave_a * 0.85
		left_halo_a = 0.48 + wave_b * 0.32
		right_halo_a = 0.48 + wave_a * 0.32
		wash_e = 1.20 + wave_a * 0.75
		hopper_light_e = 0.48 + wave_a * 0.20
		hopper_strip_e = 1.40 + wave_a * 0.55
	elif _is_spinning:
		var spin_wave: float = 0.5 + 0.5 * sin(_cabinet_fx_time * 6.0)
		amber_e = 0.60 + spin_wave * 0.45
		crimson_e = 0.24
		candle_light_e = 0.24
		left_rail_e = 1.08 + spin_wave * 0.32
		right_rail_e = 1.08 + (1.0 - spin_wave) * 0.32
		left_halo_a = 0.38 + spin_wave * 0.14
		right_halo_a = 0.38 + (1.0 - spin_wave) * 0.14

	if _candle_amber_mat != null:
		_candle_amber_mat.emission_energy_multiplier = amber_e
	if _candle_crimson_mat != null:
		_candle_crimson_mat.emission_energy_multiplier = crimson_e
	if _candle_amber_halo != null and _candle_amber_halo.material_override != null:
		(_candle_amber_halo.material_override as StandardMaterial3D).albedo_color.a = clampf(amber_e * 0.28, 0.06, 0.92)
	if _candle_crimson_halo != null and _candle_crimson_halo.material_override != null:
		(_candle_crimson_halo.material_override as StandardMaterial3D).albedo_color.a = clampf(crimson_e * 0.28, 0.04, 0.92)
	if _candle_light != null:
		_candle_light.light_energy = candle_light_e
		_candle_light.light_color = candle_light_col
	if _crimson_lit != null:
		_crimson_lit.emission_energy_multiplier = left_rail_e
	if _amber_lit != null:
		_amber_lit.emission_energy_multiplier = right_rail_e
		_bill_amber_led.emission_energy_multiplier = right_rail_e
	if _left_rail_halo != null and _left_rail_halo.material_override != null:
		(_left_rail_halo.material_override as StandardMaterial3D).albedo_color = Color(Color.WHITE, left_halo_a)
	if _right_rail_halo != null and _right_rail_halo.material_override != null:
		(_right_rail_halo.material_override as StandardMaterial3D).albedo_color = Color(Color.WHITE, right_halo_a)
	if _marquee_wash_mat != null:
		_marquee_wash_mat.emission_energy_multiplier = wash_e
	if _hopper_light != null:
		_hopper_light.light_energy = hopper_light_e
		_hopper_light.visible = _at_machine and not _near_miss_light.visible and hopper_light_e > 0.005
	if _hopper_strip_mat != null:
		_hopper_strip_mat.emission_energy_multiplier = hopper_strip_e

	# 2) 黑客终端闪烁方块光标 + 中奖反显底块脉冲
	if _crt_cursor_label != null:
		_crt_cursor_label.visible = fmod(_cabinet_fx_time * 1.8, 1.0) < 0.56
	if _near_miss_active and _mini_vfd_top_label != null:
		var p_nm: float = 0.5 + 0.5 * sin(_cabinet_fx_time * 18.0)
		_mini_vfd_top_label.modulate = GOLD_BRIGHT.lerp(Color.WHITE, p_nm * 0.55)
	elif has_win:
		var p_w: float = 0.5 + 0.5 * sin(_cabinet_fx_time * 8.0)
		var win_bg_col: Color = Color("#ffd23f").lerp(Color("#3cff8a"), 0.35 + p_w * 0.45) if is_big else Color("#3cff8a").lerp(Color("#88ffb8"), p_w * 0.35)
		if _vfd_win_bg_mat != null:
			_vfd_win_bg_mat.albedo_color = Color(win_bg_col.r, win_bg_col.g, win_bg_col.b, 0.88 + p_w * 0.10)
		if _mini_vfd_win_bg_mat != null:
			_mini_vfd_win_bg_mat.albedo_color = Color(win_bg_col.r, win_bg_col.g, win_bg_col.b, 0.88 + p_w * 0.10)


func _trigger_hopper_big_win_fx() -> void:
	if DisplayServer.get_name() == "headless" or _hopper_coin_particles == null:
		return
	_hopper_coin_particles.visible = true
	_hopper_coin_particles.restart()
	_hopper_coin_particles.emitting = true


func _clear_tito_slips() -> void:
	if _tito_slips_root == null:
		return
	for child: Node in _tito_slips_root.get_children():
		child.queue_free()


func _spawn_tito_eject_animation(payout: int, is_big: bool) -> void:
	if DisplayServer.get_name() == "headless" or _tito_slips_root == null:
		return
	_mechanisms.feed_ticket()
	# 防止快速连转堆积过多未清理凭条
	while _tito_slips_root.get_child_count() >= 2:
		var oldest: Node = _tito_slips_root.get_child(0)
		_tito_slips_root.remove_child(oldest)
		oldest.queue_free()

	var slip: Node3D = Node3D.new()
	slip.name = "TitoSlip_%d" % Time.get_ticks_msec()
	var slot_origin: Vector3 = Vector3(-0.445, BELT_CENTER_Y + 0.002, 0.436)
	slip.position = slot_origin
	slip.rotation = Vector3(0.24, 0.0, 0.0)
	_tito_slips_root.add_child(slip)

	var body: MeshInstance3D = _box(slip, Vector3.ZERO, Vector3(0.118, 0.0018, 0.062), _tito_slip_mat, 0.0)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var face_quad: MeshInstance3D = _mesh(slip, Vector3(0.0, 0.0011, 0.0), _geo.plane(Vector2(0.116, 0.060)), _tito_slip_mat)
	face_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var amt_lbl: Label3D = _mono_label(
		slip,
		Vector3(0.0, 0.0020, -0.0215),
		"TITO  +$%d" % payout,
		0.0138,
		Color("#ffe896") if is_big else Color("#fff7e6")
	)
	amt_lbl.rotation.x = -PI * 0.5
	amt_lbl.outline_size = 5
	amt_lbl.outline_modulate = Color("#4a0e20")

	var out_pos: Vector3 = Vector3(-0.445, BELT_CENTER_Y - 0.006, 0.512)
	var fly_pos: Vector3 = Vector3(0.32, BELT_CENTER_Y + 0.075, 0.64)
	var tw: Tween = slip.create_tween()
	tw.tween_property(slip, "position", out_pos, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.30)
	tw.tween_property(slip, "position", fly_pos, 0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(slip, "rotation", Vector3(0.06, -0.55, -0.22), 0.36)
	tw.parallel().tween_property(slip, "scale", Vector3.ONE * 0.32, 0.36)
	tw.tween_callback(slip.queue_free)

#endregion


#region Arcade Buttons, SubViewport Bake, Static Batching & Helpers

## 58° 迎镜斜台大尺寸透光亚克力街机按键（双层精密沉孔护圈 + 紧致倒角立体键帽 + MSDF 锐利深描边字标）
func _add_deck_button(
	parent: Node3D,
	btn_name: String,
	pos_2d: Vector2,
	btn_size: Vector2,
	caption: String,
	sub_caption: String,
	text_h: float,
	action: Callable,
	fill_col: Color,
	glow_col: Color,
	gold_bezel: bool,
	is_hero: bool = false
) -> MeshInstance3D:
	var root: Node3D = Node3D.new()
	root.name = btn_name
	root.position = Vector3(pos_2d.x, pos_2d.y, 0.002)
	parent.add_child(root)

	var r_cap: float = minf(0.0095, btn_size.y * 0.135)
	var well_gap: float = 0.0034
	var well_wall: float = 0.0016
	var bezel_rim: float = 0.0082 if is_hero else 0.0072
	var well_inner: Vector2 = btn_size + Vector2.ONE * (well_gap * 2.0)
	var bezel_inner: Vector2 = well_inner + Vector2.ONE * (well_wall * 2.0)
	var bezel_outer: Vector2 = bezel_inner + Vector2.ONE * (bezel_rim * 2.0)
	var r_well_in: float = r_cap + well_gap
	var r_bezel_in: float = r_well_in + well_wall
	var r_bezel_out: float = r_bezel_in + bezel_rim

	# 1) 零穿模面板外溢柔光（克制边缘光晕，严控不发白污染护圈轮廓）
	if is_hero:
		var under_mat: StandardMaterial3D = StandardMaterial3D.new()
		under_mat.albedo_color = Color(glow_col.r, glow_col.g, glow_col.b, 0.48)
		under_mat.albedo_texture = _btn_under_glow_tex
		under_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		under_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		under_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		under_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		var under_quad: MeshInstance3D = _mesh(root, Vector3(0.0, 0.0, 0.0018), _geo.quad(bezel_outer + Vector2(0.048, 0.032)), under_mat)
		under_quad.name = "%sDeckGlow" % btn_name
		under_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_spin_under_glow_mat = under_mat

	# 2) 外缘深黑装配暗缝底环 + 高反差拉丝亮铬/黄铜精密护圈 + 独立消光沉孔内衬壁 + 沉孔深底板
	var bezel_depth: float = 0.0160
	var bezel_mat: StandardMaterial3D = _btn_bezel_brass_mat if gold_bezel else _btn_bezel_chrome_mat
	_mesh(
		root,
		Vector3(0.0, 0.0, 0.0042),
		_geo.rounded_bezel_frame(bezel_outer + Vector2(0.0044, 0.0044), bezel_outer - Vector2(0.0010, 0.0010), 0.0065, r_bezel_out + 0.0022, r_bezel_out - 0.0005, 0.0006, 6),
		_well_mat
	)
	_mesh(
		root,
		Vector3(0.0, 0.0, 0.0086),
		_geo.rounded_bezel_frame(bezel_outer, bezel_inner, bezel_depth, r_bezel_out, r_bezel_in, 0.0020, 6),
		bezel_mat
	)
	_mesh(
		root,
		Vector3(0.0, 0.0, 0.0082),
		_geo.rounded_bezel_frame(bezel_inner + Vector2(0.0004, 0.0004), well_inner, bezel_depth - 0.0012, r_bezel_in + 0.0002, r_well_in, 0.0005, 6),
		_well_mat
	)
	_mesh(root, Vector3(0.0, 0.0, 0.0025), _geo.rounded_disc(bezel_inner, r_bezel_in, 6), _well_mat)

	# 主键沉孔底缝发光衬环（藏于沉孔深处 z = 0.0068，从按帽裙边四周透出霓虹红光，绝不穿模帽面）
	if is_hero:
		var well_glow_mat: StandardMaterial3D = _make_lit(glow_col, 1.35)
		well_glow_mat.roughness = 0.18
		_mesh(
			root,
			Vector3(0.0, 0.0, 0.0068),
			_geo.rounded_bezel_frame(well_inner - Vector2(0.0004, 0.0004), btn_size - Vector2(0.001, 0.001), 0.003, r_well_in - 0.0002, r_cap - 0.0005, 0.0004, 6),
			well_glow_mat
		)
		_spin_well_glow_mat = well_glow_mat

	# 3) 紧致倒角立体透光按帽（收敛倒角宽度 + 抗眩光缎面材质，杜绝顶灯镜像白斑糊字）
	var base_glow: float = 0.62 if is_hero else 0.50
	var hover_glow: float = 1.12 if is_hero else 0.92
	var cap_mat: StandardMaterial3D = _make_button_cap_mat(fill_col, glow_col, base_glow)
	var cap_depth: float = 0.022
	var front_bevel: float = 0.0030
	var concave_depth: float = 0.0005
	var rest_z: float = 0.0168
	var press_z: float = 0.0096
	var cap: MeshInstance3D = _mesh(
		root,
		Vector3(0.0, 0.0, rest_z),
		_geo.arcade_button_cap(btn_size, cap_depth, r_cap, front_bevel, 0.0, 6, 4, concave_depth),
		cap_mat
	)
	cap.name = "%sCap" % btn_name
	var inlay: Detail = Detail.new()
	inlay.rim(Vector3(0, 0, 10.9), btn_size * 1000 - Vector2.ONE * 8, 2, 1.6, 7,
			Detail.bronze() if gold_bezel else _btn_bezel_chrome_mat)
	if is_hero:
		for side: int in [-1, 1]:
			for j: int in range(3):
				inlay.block(Vector3(side * (104 + j * 9), 0, 11), Vector3(4, 29 - j * 7, 2),
						_brass_bezel_mat, 0.7, Basis(Vector3.BACK, -side * 0.20))
	inlay.finish(cap, "KeyInlay")
	_cap_rest_z[cap] = rest_z
	_cap_press_z[cap] = press_z
	_cap_base_glow[cap] = base_glow
	_cap_hover_glow[cap] = hover_glow
	_cap_base_albedo[cap] = fill_col
	_cap_base_emission[cap] = glow_col
	_cap_disabled[cap] = false
	_cap_dimmed[cap] = false

	# 4) MSDF 高对比度锐利深描边丝印字标（去除前景发白护片，保证 720p/1080p 笔画分明）
	var label_z: float = cap_depth * 0.5 + 0.0006
	var outline_col: Color = Color(fill_col.r * 0.14, fill_col.g * 0.12, fill_col.b * 0.16, 0.96)
	var cap_lbls: Array = []
	if sub_caption.is_empty():
		var lbl: Label3D = _btn_label(cap, Vector3(0.0, 0.0, label_z), caption, text_h, Color(1.0, 0.98, 0.94, 1.0), 13 if is_hero else 12)
		lbl.name = "MainCaption"
		lbl.outline_modulate = outline_col
		cap_lbls.append([lbl, Color(1.0, 0.98, 0.94, 1.0)])
	else:
		var main_y: float = 0.0130 if btn_size.y >= 0.078 else 0.0120
		var sub_y: float = -0.0155 if btn_size.y >= 0.078 else -0.0145
		var lbl1: Label3D = _btn_label(cap, Vector3(0.0, main_y, label_z), caption, text_h, Color(1.0, 0.98, 0.94, 1.0), 12)
		lbl1.name = "MainCaption"
		lbl1.outline_modulate = outline_col
		var sub_col: Color = Color("#ffebad") if gold_bezel else Color("#d8eeff")
		var sub_h: float = maxf(0.0200, text_h * 0.62)
		var lbl2: Label3D = _btn_label(cap, Vector3(0.0, sub_y, label_z), sub_caption, sub_h, sub_col, 11)
		lbl2.name = "SubCaption"
		lbl2.outline_modulate = outline_col
		cap_lbls.append([lbl1, Color(1.0, 0.98, 0.94, 1.0)])
		cap_lbls.append([lbl2, sub_col])
	_cap_caption_labels[cap] = cap_lbls

	_attach_pickable_area(root, "%sArea" % btn_name, Vector3(0.0, 0.0, 0.016), Vector3(btn_size.x + 0.014, btn_size.y + 0.014, 0.032), cap, action, true)
	return cap


## 机面直立面板紧凑发光按钮（用于 2×2 验钞面额键与热机探测仪退火键）
func _add_front_button(
	parent: Node3D,
	btn_name: String,
	pos_3d: Vector3,
	btn_size: Vector2,
	caption: String,
	text_h: float,
	action: Callable,
	fill_col: Color,
	glow_col: Color,
	gold_bezel: bool
) -> MeshInstance3D:
	var root: Node3D = Node3D.new()
	root.name = btn_name
	root.position = pos_3d
	parent.add_child(root)

	var r_cap: float = minf(0.0044, btn_size.y * 0.16)
	var well_gap: float = 0.0014
	var bezel_rim: float = 0.0034
	var well_inner: Vector2 = btn_size + Vector2.ONE * (well_gap * 2.0)
	var bezel_outer: Vector2 = well_inner + Vector2.ONE * (bezel_rim * 2.0)

	var bezel_mat: StandardMaterial3D = _btn_bezel_brass_mat if gold_bezel else _btn_bezel_chrome_mat
	_mesh(
		root,
		Vector3(0.0, 0.0, 0.0050),
		_geo.rounded_bezel_frame(bezel_outer, well_inner, 0.010, r_cap + well_gap + bezel_rim, r_cap + well_gap, 0.0012, 5),
		bezel_mat
	)
	_mesh(root, Vector3(0.0, 0.0, 0.0016), _geo.rounded_disc(well_inner, r_cap + well_gap, 5), _well_mat)

	var cap_mat: StandardMaterial3D = _make_button_cap_mat(fill_col, glow_col, 0.50)
	var cap_depth: float = 0.013
	var rest_z: float = 0.0098
	var press_z: float = 0.0056
	var cap: MeshInstance3D = _mesh(
		root,
		Vector3(0.0, 0.0, rest_z),
		_geo.arcade_button_cap(btn_size, cap_depth, r_cap, 0.0018, 0.0004, 5, 3),
		cap_mat
	)
	cap.name = "%sCap" % btn_name
	_cap_rest_z[cap] = rest_z
	_cap_press_z[cap] = press_z
	_cap_base_glow[cap] = 0.50
	_cap_hover_glow[cap] = 0.90
	_cap_base_albedo[cap] = fill_col
	_cap_base_emission[cap] = glow_col
	_cap_disabled[cap] = false
	_cap_dimmed[cap] = false

	var label_z: float = cap_depth * 0.5 + 0.0009
	var main_col: Color = Color(1.0, 0.98, 0.94, 1.0)
	var lbl: Label3D = _btn_label(cap, Vector3(0.0, 0.0, label_z), caption, text_h, main_col, 11)
	lbl.name = "MainCaption"
	lbl.outline_modulate = Color(fill_col.r * 0.14, fill_col.g * 0.12, fill_col.b * 0.16, 0.96)
	_cap_caption_labels[cap] = [[lbl, main_col]]

	_attach_pickable_area(root, "%sArea" % btn_name, Vector3(0.0, 0.0, 0.009), Vector3(btn_size.x + 0.006, btn_size.y + 0.006, 0.024), cap, action, true)
	return cap


func _make_button_cap_mat(fill_col: Color, glow_col: Color, base_glow: float) -> StandardMaterial3D:
	var cap_mat: StandardMaterial3D = StandardMaterial3D.new()
	cap_mat.albedo_color = fill_col
	cap_mat.albedo_texture = _slot_cap_tex
	cap_mat.roughness = 0.44
	cap_mat.metallic = 0.0
	cap_mat.metallic_specular = 0.14
	cap_mat.detail_enabled = true
	cap_mat.detail_albedo = AgedSurfaces.scuffed_acrylic()
	cap_mat.clearcoat_enabled = false
	cap_mat.emission_enabled = true
	cap_mat.emission = glow_col
	cap_mat.emission_texture = _slot_cap_tex
	cap_mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	cap_mat.emission_energy_multiplier = base_glow
	cap_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return cap_mat


func _attach_pickable_area(
	parent: Node3D,
	area_name: String,
	pos: Vector3,
	hit_size: Vector3,
	cap: MeshInstance3D,
	action: Callable,
	animate_press: bool
) -> void:
	var area: Area3D = Area3D.new()
	area.name = area_name
	area.position = pos
	area.collision_layer = 1
	area.collision_mask = 0
	var cs: CollisionShape3D = CollisionShape3D.new()
	var bshape: BoxShape3D = BoxShape3D.new()
	bshape.size = hit_size
	cs.shape = bshape
	area.add_child(cs)
	parent.add_child(area)
	# 机身外的阀门和按钮可能投影在其他工位上。导航射线只检测实体，
	# 因此复用按钮形状挡住后方工位，正常点按仍由 Area3D 处理。
	if action == _toggle_oil or action == _toggle_speed or action == _activate_heat_anneal:
		var proxy: StaticBody3D = StaticBody3D.new()
		proxy.name = "NavProxy_" + area_name
		proxy.position = pos
		proxy.input_ray_pickable = false
		proxy.collision_mask = 0
		proxy.set_meta("nav_target", "machine")
		var nav_shape: CollisionShape3D = CollisionShape3D.new()
		nav_shape.shape = bshape
		proxy.add_child(nav_shape)
		parent.add_child(proxy)
		proxy.collision_layer = NAV_PICK_COLLISION_LAYER if proxy.is_visible_in_tree() else 0
		proxy.visibility_changed.connect(func() -> void:
			proxy.collision_layer = NAV_PICK_COLLISION_LAYER if proxy.is_visible_in_tree() else 0
		)

	area.mouse_entered.connect(func() -> void:
		if not is_mode_active or not _at_machine or not parent.is_visible_in_tree():
			return
		if bool(_cap_disabled.get(cap, false)):
			return
		_set_hovered_cap(cap)
	)
	area.mouse_exited.connect(func() -> void:
		if _hovered_cap == cap:
			_clear_hover()
	)
	area.input_event.connect(func(_cam: Node, ev: InputEvent, _p: Vector3, _n: Vector3, _si: int) -> void:
		if not is_mode_active or not _at_machine or not parent.is_visible_in_tree():
			return
		var mb: InputEventMouseButton = ev as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			get_viewport().set_input_as_handled()
			if bool(_cap_disabled.get(cap, false)):
				return
			if mb.double_click and (action == _toggle_oil or action == _toggle_speed or action == _activate_heat_anneal):
				return
			if animate_press:
				_animate_button_press(cap)
			action.call()
	)


func _set_hovered_cap(cap: MeshInstance3D) -> void:
	if _hovered_cap == cap or bool(_cap_disabled.get(cap, false)):
		return
	_clear_hover()
	_hovered_cap = cap
	EventBus.machine_hint_changed.emit(str(CONTROL_HINTS.get(cap.name, "")))
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	if bool(_cap_dimmed.get(cap, false)):
		_kill_cap_glow_tween(cap)
		return
	_tween_cap_glow(cap, float(_cap_hover_glow.get(cap, 1.04)))


func _clear_hover() -> void:
	if _hovered_cap != null and is_instance_valid(_hovered_cap):
		var prev_cap: MeshInstance3D = _hovered_cap
		_hovered_cap = null
		EventBus.machine_hint_changed.emit("")
		if bool(_cap_disabled.get(prev_cap, false)) or bool(_cap_dimmed.get(prev_cap, false)):
			_kill_cap_glow_tween(prev_cap)
		else:
			_tween_cap_glow(prev_cap, float(_cap_base_glow.get(prev_cap, 0.54)))
		_refresh_button_states()
	else:
		_hovered_cap = null
	if not _lever_hovered:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _kill_cap_glow_tween(cap: MeshInstance3D) -> void:
	var prev: Tween = _cap_glow_tweens.get(cap) as Tween
	if prev != null and prev.is_valid():
		prev.kill()
	_cap_glow_tweens.erase(cap)


func _tween_cap_glow(cap: MeshInstance3D, target_energy: float) -> void:
	var mat: StandardMaterial3D = cap.material_override as StandardMaterial3D
	if mat == null:
		return
	_kill_cap_glow_tween(cap)
	if DisplayServer.get_name() == "headless":
		mat.emission_energy_multiplier = target_energy
		return
	var tw: Tween = create_tween()
	_cap_glow_tweens[cap] = tw
	tw.tween_property(mat, "emission_energy_multiplier", target_energy, 0.09)


func _animate_button_press(cap: MeshInstance3D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var prev: Tween = _cap_push_tweens.get(cap) as Tween
	if prev != null and prev.is_valid():
		prev.kill()
	var rest_z: float = float(_cap_rest_z.get(cap, 0.0155))
	var press_z: float = float(_cap_press_z.get(cap, 0.0082))
	var tw: Tween = create_tween()
	_cap_push_tweens[cap] = tw
	tw.tween_property(cap, "position:z", press_z, 0.042).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(cap, "position:z", rest_z, 0.120).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var mat: StandardMaterial3D = cap.material_override as StandardMaterial3D
	if mat != null:
		if bool(_cap_dimmed.get(cap, false)):
			_kill_cap_glow_tween(cap)
			return
		var base_g: float = float(_cap_base_glow.get(cap, 0.54))
		var hover_g: float = float(_cap_hover_glow.get(cap, 1.02))
		var settle_g: float = hover_g if _hovered_cap == cap else base_g
		_kill_cap_glow_tween(cap)
		var pulse: Tween = create_tween()
		_cap_glow_tweens[cap] = pulse
		pulse.tween_property(mat, "emission_energy_multiplier", hover_g + 0.42, 0.035).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		pulse.tween_property(mat, "emission_energy_multiplier", settle_g, 0.145).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _bake_canvas_to_material(
	canvas: Control,
	target_mat: StandardMaterial3D,
	also_set_emission: bool
) -> void:
	_bake_queue.append({
		"canvas": canvas,
		"size": Vector2i(canvas.size),
		"material_id": target_mat.get_instance_id(),
		"also_set_emission": also_set_emission,
	})
	_pump_bake_queue()


func _pump_bake_queue() -> void:
	if _bake_busy or _bake_queue.is_empty() or not is_inside_tree():
		return
	_bake_busy = true
	var job: Dictionary = _bake_queue.pop_front() as Dictionary
	var canvas: Control = job.get("canvas") as Control
	var tex_size: Vector2i = job.get("size", Vector2i(64, 64)) as Vector2i
	var material_id: int = int(job.get("material_id", 0))
	var also_set_emission: bool = bool(job.get("also_set_emission", false))
	if canvas == null or not is_instance_valid(canvas):
		_bake_busy = false
		_pump_bake_queue()
		return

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
	_finalize_bake(vp, material_id, also_set_emission)


func _finalize_bake(vp: SubViewport, material_id: int, also_set_emission: bool) -> void:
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
			var baked: ImageTexture = ImageTexture.create_from_image(img)
			target_mat.albedo_texture = baked
			if also_set_emission:
				target_mat.emission_texture = baked
	_active_bakers.erase(vp)
	vp.queue_free()
	_bake_busy = false
	_pump_bake_queue()


func _clear_queued_bakes() -> void:
	for job: Dictionary in _bake_queue:
		var c: Control = job.get("canvas") as Control
		if c != null and is_instance_valid(c):
			c.free()
	_bake_queue.clear()


func _free_bakers() -> void:
	_clear_queued_bakes()
	for vp: SubViewport in _active_bakers:
		if is_instance_valid(vp):
			vp.queue_free()
	_active_bakers.clear()
	_bake_busy = false


## 将静态装饰同型零件（跑马灯珠、灯管等）合批为 MultiMeshInstance3D，控制 Draw Call
func _batch_static_parts(root: Node3D) -> void:
	if root == null:
		return
	var groups: Dictionary = {}
	for child: Node in root.get_children():
		var part: MeshInstance3D = child as MeshInstance3D
		if part == null or part.get_child_count() != 0:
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
		inst.name = "StaticBatch_%d" % root.get_child_count()
		inst.multimesh = batch
		inst.material_override = key[1] as StandardMaterial3D
		root.add_child(inst)


func _screw_cross(parent: Node3D, pos: Vector3, radius: float = 0.0045) -> void:
	_rod(parent, pos - Vector3.BACK * 0.001, pos + Vector3.BACK * 0.0022, radius * 1.10, _steel_mat)
	_rod(parent, pos + Vector3.BACK * 0.0010, pos + Vector3.BACK * 0.0032, radius * 0.84, _chrome_mat)
	var sa: MeshInstance3D = _box(parent, pos + Vector3.BACK * 0.0036, Vector3(radius * 1.10, radius * 0.24, 0.0012), _well_mat, 0.0)
	sa.rotation.z = 0.4
	var sb: MeshInstance3D = _box(parent, pos + Vector3.BACK * 0.0036, Vector3(radius * 0.24, radius * 1.10, 0.0012), _well_mat, 0.0)
	sb.rotation.z = 0.4


func _make_mat(hex: String, roughness: float, metallic: float, grain: StringName = &"", grain_strength: float = 0.11) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.roughness = roughness
	mat.metallic = metallic
	if grain != &"":
		_surfaces.apply(mat, grain, grain_strength)
	return mat


func _make_lit(col: Color, energy: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.24
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = energy
	return mat


func _make_bill_clip_mat(color: Color, glow: float = 0.0) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = CLIP_SHADER
	mat.set_shader_parameter(&"albedo_color", color)
	mat.set_shader_parameter(&"use_albedo_texture", false)
	mat.set_shader_parameter(&"roughness", 0.90)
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


func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, bevel: float = 0.004) -> MeshInstance3D:
	return _mesh(parent, pos, _geo.box(size, bevel), mat)


func _rod(parent: Node3D, a: Vector3, b: Vector3, radius: float, mat: StandardMaterial3D) -> MeshInstance3D:
	var span: Vector3 = b - a
	var length: float = span.length()
	if length <= 0.0001:
		return null
	var part: MeshInstance3D = _mesh(parent, (a + b) * 0.5, _geo.cylinder(radius, length), mat)
	var up_dir: Vector3 = span / length
	if absf(up_dir.dot(Vector3.UP)) > 0.999:
		if up_dir.y < 0.0:
			part.rotation.x = PI
	else:
		var axis: Vector3 = Vector3.UP.cross(up_dir).normalized()
		var angle: float = acos(clampf(Vector3.UP.dot(up_dir), -1.0, 1.0))
		part.basis = Basis(axis, angle)
	return part


func _halo(parent: Node3D, pos: Vector3, sz: Vector2, color: Color) -> MeshInstance3D:
	var ramp: Gradient = Gradient.new()
	ramp.colors = PackedColorArray([Color(color, 0.50), Color(color, 0.0)])
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = ramp
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.albedo_texture = tex
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var part: MeshInstance3D = _mesh(parent, pos, _geo.quad(sz), mat)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part


func _btn_label(parent: Node3D, pos: Vector3, caption: String, height: float, tint: Color, outline_px: int = 16) -> Label3D:
	var lbl: Label3D = Label3D.new()
	lbl.position = pos
	lbl.font = _btn_font
	lbl.font_size = 128
	lbl.pixel_size = height / 128.0
	lbl.modulate = tint
	lbl.outline_size = outline_px
	lbl.outline_modulate = Color(0.04, 0.03, 0.06, 0.98)
	lbl.render_priority = 1
	lbl.outline_render_priority = 0
	lbl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	lbl.double_sided = false
	lbl.text = caption
	parent.add_child(lbl)
	return lbl


func _label(parent: Node3D, pos: Vector3, caption: String, height: float, tint: Color) -> Label3D:
	var lbl: Label3D = Label3D.new()
	lbl.position = pos
	lbl.font = _font
	lbl.font_size = 128
	lbl.pixel_size = height / 128.0
	lbl.modulate = tint
	lbl.outline_size = 0
	lbl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	lbl.double_sided = false
	lbl.text = caption
	parent.add_child(lbl)
	return lbl


func _mono_label(parent: Node3D, pos: Vector3, caption: String, height: float, tint: Color) -> Label3D:
	var lbl: Label3D = Label3D.new()
	lbl.position = pos
	lbl.font = _mono_font
	lbl.font_size = 160
	lbl.pixel_size = height / float(lbl.font_size)
	lbl.modulate = tint
	lbl.outline_size = 0
	lbl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	lbl.double_sided = false
	lbl.text = caption
	parent.add_child(lbl)
	return lbl

#endregion


func cabinet_bounds() -> AABB:
	return AABB(Vector3(-0.629, 0, -0.430), Vector3(1.258, 2.0, 0.868))
