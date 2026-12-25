extends StationModuleBase
class_name SlotMachineModule

## 中槽经典 3×3 五线机械滚轮老虎机模块（"slot_machine"）：
## 100% 纯 Godot 程序化建模（SlotCabinetBuilder + procedural_mesh_helper.gd + procedural_textures.gd），
## 与撕撕乐（vending_machine.gd）共享同一套原生解析倒角法线、完整 UV/切线与法线微纹理工艺：
## - 阶梯复古冠顶 + 零遮挡背光灯箱 + 32 颗三态动态跑马暖金灯珠
## - 方正 3×3 三排九窗丝印暗玻璃面罩 + 9 格逐格中奖高亮 + 左右 1–5 线背光金属指示铭牌
## - 中腰商业仪器带：TITO 出票槽 | 镀铬框 VFD 数码仪表窗 | MEI/ICT 圆角漏斗无缝双箭验钞器（2×2 投钞键）| 经典镀铬立式投币头与退币键
## - 迎镜面双区宽松 4 键主控斜台（左下注区：循环切注+三灯指示 / MAX $25｜中央 777 黄铜铭牌｜右运行区：AUTO / 大红 SPIN）+ 缝线皮质手腕靠垫
## - 下腹全宽复古背光头奖腹板 + 精雕不锈钢导流肋落币盆（含防滑橡胶肋垫）
## - 全部 5 款黑市工业改装外挂件（抱箍/六角栓/编织线/电磁线圈/诊断仪退火键/润滑油视窗）+ 静态件 MultiMesh 合批

const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")
const CabinetBuilder = preload("res://scripts/slot/slot_cabinet_builder.gd")
const ReelPrint = preload("res://scripts/slot/slot_reel_print.gd")
const Catalog = preload("res://scripts/core/shop_catalog.gd")

const STEP_ANGLE: float = TAU / float(SlotMachineConfig.REEL_STOP_COUNT)

const CRIMSON_NEON: Color = Color("#ff2e63")
const AMBER_NEON: Color = Color("#ff9f1c")
const WARM_BULB: Color = Color("#ffe5ad")
const MINT_VFD: Color = Color("#54e8b8")
const GOLD_BRIGHT: Color = Color("#f2cc55")
const GREEN_LED: Color = Color("#3dff9c")
const TEXT_WHITE: Color = Color("#f2efe6")
const TEXT_WIN: Color = Color("#f5668c")

const LEVER_MAX_PULL_RAD: float = deg_to_rad(62.0)
const LEVER_TRIGGER_RATIO: float = 0.55
const LEVER_DRAG_PIXELS: float = 175.0
const BUTTON_PRESS_TIME: float = 0.045

const REEL_CENTER_Y: float = 1.392
const ROW_PITCH: float = 0.134
const REEL_XS: Array[float] = [-0.236, 0.0, 0.236]
const ROW_YS: Array[float] = [1.526, 1.392, 1.258]
const BELT_CENTER_Y: float = 1.002

var _geo: Geometry = Geometry.new()
var _surfaces: Surfaces = Surfaces.new()
var _font: SystemFont
var _mono_font: SystemFont
var _engine: SlotMachineEngine = SlotMachineEngine.new()

var _shell_mat: StandardMaterial3D
var _panel_mat: StandardMaterial3D
var _steel_mat: StandardMaterial3D
var _bezel_metal_mat: StandardMaterial3D
var _chrome_mat: StandardMaterial3D
var _brass_mat: StandardMaterial3D
var _well_mat: StandardMaterial3D
var _reel_mask_mat: StandardMaterial3D
var _polymer_mat: StandardMaterial3D
var _rubber_mat: StandardMaterial3D
var _leather_mat: StandardMaterial3D
var _stitch_mat: StandardMaterial3D
var _crimson_lit: StandardMaterial3D
var _amber_lit: StandardMaterial3D
var _mint_lit: StandardMaterial3D
var _mint_soft_lit: StandardMaterial3D
var _green_led_mat: StandardMaterial3D
var _tito_led_mat: StandardMaterial3D
var _lever_knob_default_mat: StandardMaterial3D
var _lever_knob_gold_mat: StandardMaterial3D
var _cap_grad_tex: ImageTexture
var _glass_lens_mat: StandardMaterial3D
var _near_miss_mat: StandardMaterial3D

var _rig_root: Node3D
var _static_decor_root: Node3D
var _reel_drums: Array[MeshInstance3D] = []
var _reel_mats: Array[StandardMaterial3D] = []
var _lever_pivot: Node3D
var _lever_knob: MeshInstance3D
var _lever_area: Area3D
var _deck_root: Node3D

## 顶部 32 颗跑马灯珠（3 相位共享材质，待机慢跑 / 旋转加速 / 中奖爆闪）
var _marquee_phase_mats: Array[StandardMaterial3D] = []
var _marquee_chase_time: float = 0.0
var _tito_flash_time: float = 0.0

## VFD 数码仪表与交互控件引用
var _vfd_credit_label: Label3D
var _vfd_bet_label: Label3D
var _vfd_win_label: Label3D
var _status_label: Label3D
var _bet_cycle_main_label: Label3D
var _bet_tier_pip_mats: Array[StandardMaterial3D] = []
var _auto_btn_cap: MeshInstance3D
var _high_bill_btn_group: Node3D
var _high_bill_blank_plate: Node3D
var _high_bill_led_mat: StandardMaterial3D
var _high_bill_led_halo: MeshInstance3D

## 3×3 九窗中奖线与左右 1–5 线指示牌
var _payline_nodes: Array[Node3D] = []
var _payline_mats: Array[StandardMaterial3D] = []
var _payline_badge_mats: Array[StandardMaterial3D] = []
var _near_miss_frame: MeshInstance3D
var _near_miss_light: OmniLight3D

## 黑市专精外挂实体部件
var _turbo_prop: Node3D
var _brake_prop_lv1: Node3D
var _brake_prop_lv2: Node3D
var _heat_sensor_root: Node3D
var _heat_sensor_label: Label3D
var _heat_sensor_led_mat: StandardMaterial3D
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
var _reel_stops: Array[int] = [0, 0, 0]
var _reel_tweens: Array[Tween] = [null, null, null]
var _reel_tick_accum: float = 0.0
var _active_result: SlotSpinResult = null
var _stopped_reel_count: int = 0
var _near_miss_active: bool = false
var _payline_pulse_time: float = 0.0
var _winning_line_indices: Array[int] = []

## 右侧摇杆拖拽状态
var _lever_hovered: bool = false
var _lever_dragging: bool = false
var _lever_drag_start_y: float = 0.0
var _lever_drag_moved: bool = false
var _lever_pull_ratio: float = 0.0
var _lever_ratchet_played: bool = false
var _lever_tween: Tween

## 按钮悬停/按压追踪
var _hovered_cap: MeshInstance3D = null
var _cap_rest_z: Dictionary = {}
var _cap_press_z: Dictionary = {}
var _cap_base_glow: Dictionary = {}
var _cap_hover_glow: Dictionary = {}
var _cap_glow_tweens: Dictionary = {}
var _cap_push_tweens: Dictionary = {}
var _active_bakers: Array[SubViewport] = []


func _ready() -> void:
	_init_materials()
	_mount_procedural_rig()
	_static_decor_root = Node3D.new()
	_static_decor_root.name = "SlotStaticDecor"
	add_child(_static_decor_root)

	_build_neon_and_marquee()
	_build_reel_window_overlays()
	_build_mid_waist_instrument_belt()
	_build_control_deck_buttons()
	_build_belly_glass_and_hopper_fx()
	_build_lever_interaction()
	_build_upgrade_attachments()
	_batch_static_parts(_static_decor_root)

	_apply_reel_angles_immediate([10, 9, 7])
	_select_bet(_selected_bet, false)
	_sync_upgrades()
	_refresh_displays()

	EventBus.money_changed.connect(_on_money_changed)
	EventBus.machine_credit_changed.connect(_on_machine_credit_changed)
	EventBus.station_changed.connect(_on_station_changed)
	EventBus.upgrade_state_changed.connect(_on_upgrade_state_changed)
	EventBus.game_reset.connect(_on_game_reset)

	_at_machine = GameState.current_station == "machine"
	_sync_slot_state()


func _exit_tree() -> void:
	_free_bakers()
	if _hovered_cap != null or _lever_hovered:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func can_switch_away() -> bool:
	return not _is_spinning and not _lever_dragging


func _on_mode_activated() -> void:
	_at_machine = GameState.current_station == "machine"
	_sync_upgrades()
	_refresh_displays()
	_sync_slot_state()


func _on_mode_deactivated() -> void:
	_at_machine = false
	_auto_spin = false
	_lever_dragging = false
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


func is_spinning() -> bool:
	return _is_spinning


func is_auto_spin_enabled() -> bool:
	return _auto_spin


func is_heat_anneal_armed() -> bool:
	return _heat_anneal_armed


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


## 无头单元测试与同步调用入口：立即扣注、抽样、结算黑市与 TITO 凭条并锁定三轴角度。
func spin_immediate() -> SlotSpinResult:
	if _is_spinning:
		return null
	if not GameState.spend_slot_bet(_selected_bet):
		return null

	var use_weighted: bool = GameState.has_upgrade(Catalog.ID_SLOT_WEIGHTED_LEVER)
	var brake_chance: float = GameState.get_slot_magnetic_brake_chance()
	var oil_avail: bool = GameState.slot_lucky_oil_charges > 0
	var anneal: bool = _heat_anneal_armed
	_heat_anneal_armed = false

	var result: SlotSpinResult = _engine.spin(
		_selected_bet,
		use_weighted,
		brake_chance,
		anneal,
		oil_avail
	)
	if result.used_lucky_oil_respin:
		GameState.consume_slot_lucky_oil_charge()

	_apply_reel_angles_immediate(result.stop_indices)
	_active_result = result
	GameState.register_finished_slot_spin(result)
	_highlight_winning_lines(result)
	_refresh_displays()
	_sync_slot_state()
	return result

#endregion


func _process(delta: float) -> void:
	if not is_mode_active:
		return

	_update_marquee_bulbs(delta)

	if _tito_flash_time > 0.0 and _tito_led_mat != null:
		_tito_flash_time = maxf(0.0, _tito_flash_time - delta)
		var flash: float = 0.5 + 0.5 * sin(_tito_flash_time * 24.0)
		_tito_led_mat.emission_energy_multiplier = 1.35 + (2.2 * flash if _tito_flash_time > 0.0 else 0.0)

	if _is_spinning:
		_reel_tick_accum += delta
		var tick_step: float = 0.055 if GameState.has_upgrade(Catalog.ID_SLOT_TURBO_MOTOR) else 0.082
		if _reel_tick_accum >= tick_step:
			_reel_tick_accum = 0.0
			EventBus.sfx_requested.emit("reel_tick", randf_range(0.95, 1.08))

	if not _winning_line_indices.is_empty():
		_payline_pulse_time += delta
		var pulse: float = 0.55 + 0.45 * sin(_payline_pulse_time * 7.8)
		for line_idx: int in _winning_line_indices:
			if line_idx >= 0 and line_idx < _payline_mats.size():
				_payline_mats[line_idx].emission_energy_multiplier = 1.20 + pulse * 1.15
			if line_idx >= 0 and line_idx < _payline_badge_mats.size():
				_payline_badge_mats[line_idx].emission_energy_multiplier = 1.45 + pulse * 1.35

	if _auto_spin and _at_machine and not _is_spinning and not _big_win_pause:
		_auto_cooldown -= delta
		if _auto_cooldown <= 0.0:
			if GameState.machine_credit >= _selected_bet:
				_trigger_spin_from_button()
				_auto_cooldown = 0.42 if GameState.has_upgrade(Catalog.ID_SLOT_TURBO_MOTOR) else 0.68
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
			var target_e: float = 1.78 if p == active_phase else 0.56
			_marquee_phase_mats[p].emission_energy_multiplier = lerpf(
				_marquee_phase_mats[p].emission_energy_multiplier,
				target_e,
				clampf(delta * 14.0, 0.0, 1.0)
			)


func _unhandled_input(event: InputEvent) -> void:
	if not is_mode_active or not _at_machine:
		return

	if _lever_dragging:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		if motion != null:
			var dy: float = motion.position.y - _lever_drag_start_y
			if dy > 6.0:
				_lever_drag_moved = true
			var ratio: float = clampf(dy / LEVER_DRAG_PIXELS, 0.0, 1.0)
			_set_lever_pull_ratio(ratio)
			if ratio >= 0.25 and not _lever_ratchet_played:
				_lever_ratchet_played = true
				EventBus.sfx_requested.emit("lever_pull", randf_range(0.96, 1.04))
			if ratio >= 0.96:
				_finish_lever_drag(true)
			get_viewport().set_input_as_handled()
			return
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb != null and not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_finish_lever_drag(false)
			get_viewport().set_input_as_handled()
			return

	var key: InputEventKey = event as InputEventKey
	if key != null and key.keycode == KEY_SPACE and key.pressed and not key.echo:
		if _big_win_pause:
			_big_win_pause = false
			_set_status("READY • PULL TO SPIN")
			_sync_slot_state()
		elif not _is_spinning:
			_trigger_spin_from_button()
		get_viewport().set_input_as_handled()


#region Spin Execution & Animations

func _trigger_spin_from_button() -> void:
	if _big_win_pause:
		_big_win_pause = false
	if _is_spinning or _lever_dragging:
		return
	if GameState.machine_credit < _selected_bet:
		EventBus.sfx_requested.emit("button_click", 0.84)
		_set_status("LOW CREDIT • INSERT BILL")
		EventBus.toast_requested.emit("机台额度不足 $%d，请先在右侧验钞口投钞" % _selected_bet, "normal")
		return
	_play_lever_snap_animation()
	_start_spin()


func _start_spin() -> void:
	if _is_spinning:
		return
	if not GameState.spend_slot_bet(_selected_bet):
		_set_status("LOW CREDIT • INSERT BILL")
		return

	if DisplayServer.get_name() == "headless":
		_start_spin_headless_after_deduct()
		return

	_is_spinning = true
	_big_win_pause = false
	_stopped_reel_count = 0
	_near_miss_active = false
	_clear_payline_highlights()
	_set_near_miss_visual(false)
	GameState.set_slot_spinning(true)

	var use_weighted: bool = GameState.has_upgrade(Catalog.ID_SLOT_WEIGHTED_LEVER)
	var brake_chance: float = GameState.get_slot_magnetic_brake_chance()
	var oil_avail: bool = GameState.slot_lucky_oil_charges > 0
	var anneal: bool = _heat_anneal_armed
	_heat_anneal_armed = false

	var result: SlotSpinResult = _engine.spin(
		_selected_bet,
		use_weighted,
		brake_chance,
		anneal,
		oil_avail
	)
	_active_result = result
	EventBus.slot_spin_started.emit(_selected_bet)
	_set_status("★ HEAT BURST SPIN!" if anneal else "SPINNING...")
	_refresh_displays()
	_sync_slot_state()

	var speed_scale: float = 0.60 if GameState.has_upgrade(Catalog.ID_SLOT_TURBO_MOTOR) else 1.0
	var stops_visual: Array[int] = result.stop_indices.duplicate()
	if result.used_lucky_oil_respin and result.lucky_oil_original_stop_2 >= 0:
		stops_visual[2] = result.lucky_oil_original_stop_2

	var base_durations: Array[float] = [
		0.72 * speed_scale,
		1.06 * speed_scale,
		(1.92 if result.is_near_miss else 1.42) * speed_scale,
	]
	var extra_turns: Array[int] = [3, 4, 7 if result.is_near_miss else 5]

	for i: int in range(SlotMachineConfig.REEL_COUNT):
		_spin_single_reel(i, stops_visual[i], extra_turns[i], base_durations[i], result.is_near_miss and i == 2)


func _start_spin_headless_after_deduct() -> void:
	var use_weighted: bool = GameState.has_upgrade(Catalog.ID_SLOT_WEIGHTED_LEVER)
	var brake_chance: float = GameState.get_slot_magnetic_brake_chance()
	var oil_avail: bool = GameState.slot_lucky_oil_charges > 0
	var anneal: bool = _heat_anneal_armed
	_heat_anneal_armed = false
	var result: SlotSpinResult = _engine.spin(_selected_bet, use_weighted, brake_chance, anneal, oil_avail)
	if result.used_lucky_oil_respin:
		GameState.consume_slot_lucky_oil_charge()
	_apply_reel_angles_immediate(result.stop_indices)
	_active_result = result
	GameState.register_finished_slot_spin(result)
	_highlight_winning_lines(result)
	_refresh_displays()
	_sync_slot_state()


func _spin_single_reel(
	reel_idx: int,
	target_stop: int,
	turns: int,
	duration: float,
	is_tension_reel: bool
) -> void:
	var drum: MeshInstance3D = _reel_drums[reel_idx]
	if drum == null:
		return
	if _reel_tweens[reel_idx] != null and _reel_tweens[reel_idx].is_valid():
		_reel_tweens[reel_idx].kill()

	var current_ang: float = _reel_angles[reel_idx]
	var target_mod: float = _stop_to_angle(target_stop)
	var current_mod: float = fposmod(current_ang, TAU)
	var delta_mod: float = fposmod(target_mod - current_mod, TAU)
	var dest_ang: float = current_ang + float(turns) * TAU + delta_mod
	var overshoot_ang: float = dest_ang + deg_to_rad(4.2)

	var tw: Tween = create_tween()
	_reel_tweens[reel_idx] = tw
	var ease_trans: Tween.TransitionType = Tween.TRANS_QUART if is_tension_reel else Tween.TRANS_CUBIC
	tw.tween_method(
		func(a: float) -> void:
			_reel_angles[reel_idx] = a
			if is_instance_valid(drum):
				drum.rotation.x = a,
		current_ang,
		overshoot_ang,
		duration
	).set_trans(ease_trans).set_ease(Tween.EASE_OUT)
	tw.tween_method(
		func(a: float) -> void:
			_reel_angles[reel_idx] = a
			if is_instance_valid(drum):
				drum.rotation.x = a,
		overshoot_ang,
		dest_ang,
		0.11
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		_reel_angles[reel_idx] = fposmod(dest_ang, TAU)
		if is_instance_valid(drum):
			drum.rotation.x = _reel_angles[reel_idx]
		_reel_stops[reel_idx] = target_stop
		_on_reel_stopped(reel_idx)
	)


func _on_reel_stopped(reel_idx: int) -> void:
	_stopped_reel_count += 1
	EventBus.sfx_requested.emit("reel_stop", 0.94 + float(reel_idx) * 0.06)

	var trigger_near: bool = reel_idx == 1 and _active_result != null and _active_result.is_near_miss
	if trigger_near:
		_near_miss_active = true
		_set_near_miss_visual(true)
		EventBus.sfx_requested.emit("reel_near_miss", 1.0)
		_set_status("★ NEAR MISS • REEL 3!")
	EventBus.slot_reel_stopped.emit(reel_idx, trigger_near)

	if _stopped_reel_count >= SlotMachineConfig.REEL_COUNT:
		if _active_result != null and _active_result.used_lucky_oil_respin:
			_play_lucky_oil_nudge(_active_result)
		else:
			_finalize_spin()


func _play_lucky_oil_nudge(result: SlotSpinResult) -> void:
	GameState.consume_slot_lucky_oil_charge()
	EventBus.sfx_requested.emit("lucky_oil", 1.04)
	_set_status("LUCKY OIL • FREE RESPIN!")
	EventBus.toast_requested.emit(
		"幸运润滑油生效！听牌免费轻推重转（余 %d 次）" % GameState.slot_lucky_oil_charges,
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
			_reel_angles[2] = a
			if is_instance_valid(drum):
				drum.rotation.x = a,
		current_ang,
		dest_ang,
		0.52
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		_reel_angles[2] = fposmod(dest_ang, TAU)
		if is_instance_valid(drum):
			drum.rotation.x = _reel_angles[2]
		_reel_stops[2] = result.stop_indices[2]
		EventBus.sfx_requested.emit("reel_stop", 1.12)
		_finalize_spin()
	)


func _finalize_spin() -> void:
	_set_near_miss_visual(false)
	_is_spinning = false
	GameState.set_slot_spinning(false)

	var result: SlotSpinResult = _active_result
	if result != null:
		GameState.register_finished_slot_spin(result)
		_highlight_winning_lines(result)
		if result.total_payout > 0:
			_tito_flash_time = 1.4
			EventBus.sfx_requested.emit("tito_print", randf_range(0.97, 1.04))
			if result.is_big_win():
				_big_win_pause = _auto_spin
				_set_status("★ BIG WIN +$%d • TITO" % result.total_payout)
				EventBus.toast_requested.emit(
					"★ %s +$%d！TITO 条码凭条已送往 [3] 右侧兑奖台" % [result.get_display_title(), result.total_payout],
					"jackpot"
				)
			else:
				_set_status("WIN +$%d (%dL) • TITO" % [result.total_payout, result.winning_lines.size()])
		else:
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
		EventBus.sfx_requested.emit("button_click", 0.84)
		_set_status("LOW CREDIT • INSERT BILL")
		EventBus.toast_requested.emit("机台额度不足 $%d，请先投钞" % _selected_bet, "normal")
		return
	if _lever_tween != null and _lever_tween.is_valid():
		_lever_tween.kill()
	_lever_dragging = true
	_lever_drag_start_y = mb.position.y
	_lever_drag_moved = false
	_lever_ratchet_played = false
	_set_lever_pull_ratio(0.08)


func _finish_lever_drag(hit_bottom: bool) -> void:
	if not _lever_dragging:
		return
	_lever_dragging = false
	if not _lever_hovered and _hovered_cap == null:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)

	var should_fire: bool = hit_bottom or _lever_pull_ratio >= LEVER_TRIGGER_RATIO or not _lever_drag_moved
	if not _lever_drag_moved:
		_play_lever_snap_animation()
		_start_spin()
		return

	_rebound_lever()
	if should_fire:
		_start_spin()


func _set_lever_pull_ratio(ratio: float) -> void:
	_lever_pull_ratio = clampf(ratio, 0.0, 1.0)
	if _lever_pivot != null:
		_lever_pivot.rotation.x = _lever_pull_ratio * LEVER_MAX_PULL_RAD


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
	_lever_tween.tween_method(_set_lever_pull_ratio, _lever_pull_ratio, 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_lever_tween.tween_method(_set_lever_pull_ratio, 1.0, 0.0, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

#endregion


#region Procedural Rig Mounting & Visual Dressing

func _init_materials() -> void:
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Arial", "DejaVu Sans", "Microsoft YaHei"])
	_font.font_weight = 800
	_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED

	_mono_font = SystemFont.new()
	_mono_font.font_names = PackedStringArray(["Consolas", "Bahnschrift", "Segoe UI", "Arial"])
	_mono_font.font_weight = 800
	_mono_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED

	_shell_mat = _make_mat("28162b", 0.39, 0.28, &"powder")
	_panel_mat = _make_mat("3e172b", 0.36, 0.32, &"powder")
	_steel_mat = _make_mat("464860", 0.34, 0.56, &"brushed")
	_bezel_metal_mat = _make_mat("646a86", 0.26, 0.62, &"brushed")
	_chrome_mat = _make_mat("c9d1e8", 0.16, 0.90, &"chrome")
	_brass_mat = _make_mat("da9b50", 0.28, 0.68, &"brushed")
	_well_mat = _make_mat("07080f", 0.94, 0.02)
	_well_mat.metallic_specular = 0.08

	_reel_mask_mat = StandardMaterial3D.new()
	_reel_mask_mat.albedo_color = Color("#160b1e")
	_reel_mask_mat.roughness = 0.16
	_reel_mask_mat.metallic = 0.14
	_reel_mask_mat.clearcoat_enabled = true
	_reel_mask_mat.clearcoat = 0.85
	_reel_mask_mat.clearcoat_roughness = 0.10

	_polymer_mat = _make_mat("191b26", 0.65, 0.05, &"polymer")
	_rubber_mat = _make_mat("171a22", 0.88, 0.0, &"rubber_rib")
	_leather_mat = _make_mat("3b1521", 0.50, 0.04, &"polymer")
	_leather_mat.clearcoat_enabled = true
	_leather_mat.clearcoat = 0.22
	_leather_mat.clearcoat_roughness = 0.38
	_stitch_mat = _make_mat("e2ba6d", 0.64, 0.08)

	_crimson_lit = _make_lit(CRIMSON_NEON, 1.55)
	_amber_lit = _make_lit(AMBER_NEON, 1.48)
	_mint_lit = _make_lit(MINT_VFD, 1.08)
	_mint_lit.roughness = 0.16
	_mint_soft_lit = _make_lit(Color("#2db893"), 0.58)
	_mint_soft_lit.roughness = 0.20
	_green_led_mat = _make_lit(GREEN_LED, 1.45)
	_tito_led_mat = _make_lit(GREEN_LED, 1.35)

	_marquee_phase_mats.clear()
	for p: int in range(3):
		var bm: StandardMaterial3D = _make_lit(WARM_BULB, 1.55 if p == 0 else 0.65)
		bm.roughness = 0.14
		_marquee_phase_mats.append(bm)

	_lever_knob_default_mat = StandardMaterial3D.new()
	_lever_knob_default_mat.albedo_color = Color("#e41b3d")
	_lever_knob_default_mat.roughness = 0.10
	_lever_knob_default_mat.metallic = 0.16
	_lever_knob_default_mat.clearcoat_enabled = true
	_lever_knob_default_mat.clearcoat = 0.95
	_lever_knob_default_mat.clearcoat_roughness = 0.05
	_lever_knob_default_mat.emission_enabled = true
	_lever_knob_default_mat.emission = Color("#ff2e63")
	_lever_knob_default_mat.emission_energy_multiplier = 0.26

	_lever_knob_gold_mat = _make_mat("ffd452", 0.14, 0.88, &"brushed")
	_lever_knob_gold_mat.emission_enabled = true
	_lever_knob_gold_mat.emission = Color("#ffbe3b")
	_lever_knob_gold_mat.emission_energy_multiplier = 0.45

	_cap_grad_tex = _surfaces.button_cap_gradient(Vector2i(256, 256))

	# 柔和低反光滚轮视窗玻璃膜：仅保留轻微景深反光，绝不遮白符号
	_glass_lens_mat = StandardMaterial3D.new()
	_glass_lens_mat.albedo_texture = _surfaces.acrylic_sheen(Vector2i(256, 160), 0.07, 0.06)
	_glass_lens_mat.albedo_color = Color(0.95, 0.96, 1.0, 0.36)
	_glass_lens_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass_lens_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glass_lens_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	_near_miss_mat = _make_lit(GOLD_BRIGHT, 1.75)


func _mount_procedural_rig() -> void:
	var builder: CabinetBuilder = CabinetBuilder.new()
	var mats_dict: Dictionary = {
		&"shell": _shell_mat,
		&"panel": _panel_mat,
		&"steel": _steel_mat,
		&"bezel": _bezel_metal_mat,
		&"chrome": _chrome_mat,
		&"brass": _brass_mat,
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
	_lever_pivot = built["lever_pivot"] as Node3D
	_lever_knob = built["lever_knob"] as MeshInstance3D

	var built_drums: Array = built["reel_drums"] as Array
	_reel_drums.clear()
	_reel_mats.clear()
	for i: int in range(SlotMachineConfig.REEL_COUNT):
		var drum: MeshInstance3D = built_drums[i] as MeshInstance3D if i < built_drums.size() else null
		_reel_drums.append(drum)
		var rmat: StandardMaterial3D = StandardMaterial3D.new()
		var fallback: ImageTexture = ReelPrint.create_reel_fallback_texture(i)
		rmat.albedo_color = Color("#fbf7ee")
		rmat.albedo_texture = fallback
		rmat.roughness = 0.78
		rmat.metallic = 0.0
		rmat.metallic_specular = 0.08
		rmat.emission_enabled = true
		rmat.emission = Color.WHITE
		rmat.emission_texture = fallback
		rmat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		rmat.emission_energy_multiplier = 0.36
		rmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_reel_mats.append(rmat)
		if drum != null:
			drum.set_surface_override_material(0, rmat)
			if drum.mesh != null and drum.mesh.get_surface_count() > 1:
				drum.set_surface_override_material(1, _chrome_mat)
		_bake_canvas_to_material(
			ReelPrint.create_reel_canvas(i),
			ReelPrint.REEL_TEX_SIZE,
			rmat,
			true
		)


func _build_neon_and_marquee() -> void:
	# 1) 左右立柱绯红 + 琥珀金装甲霓虹灯管与光晕（精确贴合 x = ±0.615）
	for side: int in [-1, 1]:
		var rx: float = float(side) * 0.615
		var lit_mat: StandardMaterial3D = _crimson_lit if side < 0 else _amber_lit
		var halo_col: Color = CRIMSON_NEON if side < 0 else AMBER_NEON
		_rod(_static_decor_root, Vector3(rx, 0.195, 0.456), Vector3(rx, 1.895, 0.456), 0.0095, lit_mat)
		_halo(self, Vector3(rx, 1.045, 0.465), Vector2(0.145, 1.92), halo_col)

	# 2) 零遮挡顶部 Art-Deco 背光灯箱画板（z = 0.448，去除发白护膜确保标题与副标锐利清晰）
	var mq_cy: float = 1.815
	var mq_mat: StandardMaterial3D = StandardMaterial3D.new()
	mq_mat.albedo_texture = ReelPrint.create_marquee_fallback_texture()
	mq_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mq_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_bake_canvas_to_material(ReelPrint.create_marquee_canvas(), ReelPrint.MARQUEE_TEX_SIZE, mq_mat, false)

	var art: MeshInstance3D = _mesh(self, Vector3(0.0, mq_cy, 0.448), _geo.quad(Vector2(1.10, 0.178)), mq_mat)
	art.name = "MarqueeArtwork"

	# 3) 32 颗三相位动态跑马暖金圆灯珠（按顺时针索引分组，实现流畅跑马灯动画）
	var bulb_dome: Mesh = _geo.dome(0.0054, 0.0056, 10, 4)
	var bulb_idx: int = 0
	for i: int in range(13):
		var bx: float = lerpf(-0.505, 0.505, float(i) / 12.0)
		var b_top: MeshInstance3D = _mesh(_static_decor_root, Vector3(bx, mq_cy + 0.114, 0.483), bulb_dome, _marquee_phase_mats[bulb_idx % 3])
		b_top.rotation.x = PI * 0.5
		bulb_idx += 1
	for i: int in range(3):
		var by: float = mq_cy + 0.052 - 0.052 * float(i)
		var b_right: MeshInstance3D = _mesh(_static_decor_root, Vector3(0.594, by, 0.483), bulb_dome, _marquee_phase_mats[bulb_idx % 3])
		b_right.rotation.x = PI * 0.5
		bulb_idx += 1
	for i: int in range(13):
		var bx: float = lerpf(0.505, -0.505, float(i) / 12.0)
		var b_bot: MeshInstance3D = _mesh(_static_decor_root, Vector3(bx, mq_cy - 0.114, 0.483), bulb_dome, _marquee_phase_mats[bulb_idx % 3])
		b_bot.rotation.x = PI * 0.5
		bulb_idx += 1
	for i: int in range(3):
		var by: float = mq_cy - 0.052 + 0.052 * float(i)
		var b_left: MeshInstance3D = _mesh(_static_decor_root, Vector3(-0.594, by, 0.483), bulb_dome, _marquee_phase_mats[bulb_idx % 3])
		b_left.rotation.x = PI * 0.5
		bulb_idx += 1

	# 顶箱下方琥珀金洗墙灯带
	_box(_static_decor_root, Vector3(0.0, 1.678, 0.464), Vector3(1.10, 0.008, 0.012), _amber_lit, 0.002)
	_halo(self, Vector3(0.0, 1.678, 0.472), Vector2(1.18, 0.095), AMBER_NEON)


func _build_reel_window_overlays() -> void:
	# 1) 上下远距柔和暖白补光（均匀洗亮 3×3 九窗且杜绝局部过曝白斑）
	for ly: float in [1.58, 1.20]:
		var bay_light: OmniLight3D = OmniLight3D.new()
		bay_light.name = "ReelBayLight_%d" % roundi(ly * 100.0)
		bay_light.position = Vector3(0.0, ly, 0.62)
		bay_light.light_color = Color("#fff5e2")
		bay_light.light_energy = 0.30 if ly > 1.4 else 0.26
		bay_light.omni_range = 1.45
		bay_light.shadow_enabled = false
		add_child(bay_light)

	# 2) 柔和低反光滚轮视窗护罩玻璃（紧贴 3×3 丝印暗玻璃面罩前方 z = 0.464）
	var glass: MeshInstance3D = _mesh(self, Vector3(0.0, REEL_CENTER_Y, 0.464), _geo.quad(Vector2(0.772, 0.426)), _glass_lens_mat)
	glass.name = "ReelWindowGlass"
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 3) 左右 1–5 线背光金属指示铭牌（与机柜 10 个黄铜座精准契合，中奖时对应线号高亮脉冲）
	_payline_badge_mats.clear()
	for line_idx: int in range(SlotMachineConfig.PAYLINE_COUNT):
		var col: Color = SlotMachineConfig.PAYLINE_COLORS[line_idx]
		var bmat: StandardMaterial3D = _make_lit(col, 0.55)
		bmat.roughness = 0.18
		_payline_badge_mats.append(bmat)

	var left_specs: Array[Array] = [
		[3, 0.184],
		[1, ROW_PITCH],
		[0, 0.0],
		[2, -ROW_PITCH],
		[4, -0.184],
	]
	var right_specs: Array[Array] = [
		[4, 0.184],
		[1, ROW_PITCH],
		[0, 0.0],
		[2, -ROW_PITCH],
		[3, -0.184],
	]
	for pair: Array in [[-0.440, left_specs], [0.440, right_specs]]:
		var sx: float = float(pair[0])
		var specs: Array = pair[1] as Array
		for item: Array in specs:
			var l_idx: int = int(item[0])
			var dy: float = float(item[1])
			var by: float = REEL_CENTER_Y + dy
			_box(self, Vector3(sx, by, 0.4755), Vector3(0.030, 0.020, 0.003), _payline_badge_mats[l_idx], 0.0008)
			var num_lbl: Label3D = _mono_label(self, Vector3(sx, by, 0.478), "%d" % (l_idx + 1), 0.020, Color("#100818"))
			num_lbl.outline_size = 0

	# 4) 5 条 3×3 九窗逐格高亮中奖线（平时隐藏，中奖时精准框亮对应 3 个方窗 + 连线）
	_payline_nodes.clear()
	_payline_mats.clear()
	for line_idx: int in range(SlotMachineConfig.PAYLINES.size()):
		var rows: Array = SlotMachineConfig.PAYLINES[line_idx]
		var col: Color = SlotMachineConfig.PAYLINE_COLORS[line_idx]
		var pmat: StandardMaterial3D = _make_lit(col, 1.65)
		_payline_mats.append(pmat)

		var line_root: Node3D = Node3D.new()
		line_root.name = "Payline_%d" % line_idx
		line_root.visible = false
		add_child(line_root)

		var lz: float = 0.465 + float(line_idx) * 0.0012
		var p0: Vector3 = Vector3(REEL_XS[0], ROW_YS[int(rows[0])], lz)
		var p1: Vector3 = Vector3(REEL_XS[1], ROW_YS[int(rows[1])], lz)
		var p2: Vector3 = Vector3(REEL_XS[2], ROW_YS[int(rows[2])], lz)
		_rod(line_root, p0 + Vector3(-0.088, 0.0, 0.0), p1, 0.0036, pmat)
		_rod(line_root, p1, p2 + Vector3(0.088, 0.0, 0.0), 0.0036, pmat)
		for r_i: int in range(3):
			var cell_p: Vector3 = Vector3(REEL_XS[r_i], ROW_YS[int(rows[r_i])], lz + 0.001)
			_mesh(line_root, cell_p, _geo.beveled_frame(Vector2(0.162, 0.126), Vector2(0.146, 0.112), 0.005, 0.0012), pmat)
		_payline_nodes.append(line_root)

	# 5) 第 3 列高奖听牌聚焦光框 + 聚光灯（精准贴合右列 3 个方窗）
	_near_miss_frame = _mesh(
		self,
		Vector3(REEL_XS[2], REEL_CENTER_Y, 0.468),
		_geo.beveled_frame(Vector2(0.184, 0.412), Vector2(0.164, 0.392), 0.010, 0.0025),
		_near_miss_mat
	)
	_near_miss_frame.name = "NearMissFocusFrame"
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
	# --- A) 左侧 TITO 凭条打印机（x = -0.445） ---
	var tx: float = -0.445
	_label(self, Vector3(tx - 0.014, BELT_CENTER_Y + 0.054, 0.464), "TITO", 0.024, GOLD_BRIGHT)
	var tito_led: MeshInstance3D = _mesh(self, Vector3(tx + 0.076, BELT_CENTER_Y + 0.054, 0.464), _geo.dome(0.0040, 0.0038, 10, 4), _tito_led_mat)
	tito_led.rotation.x = PI * 0.5
	_mesh(_static_decor_root, Vector3(tx, BELT_CENTER_Y + 0.002, 0.463),
			_geo.rounded_bezel_frame(Vector2(0.162, 0.020), Vector2(0.148, 0.009), 0.007, 0.005, 0.0025, 0.0012, 5),
			_amber_lit)
	_label(self, Vector3(tx, BELT_CENTER_Y - 0.058, 0.462), "→ CASHOUT", 0.020, GOLD_BRIGHT)

	# --- B) 中央独立镀铬框 VFD 数码仪表窗（x = -0.088，无发白护膜遮字） ---
	var vx: float = -0.088
	_mono_label(self, Vector3(vx - 0.140, BELT_CENTER_Y + 0.050, 0.451), "CREDIT", 0.019, MINT_VFD)
	_vfd_credit_label = _mono_label(self, Vector3(vx - 0.140, BELT_CENTER_Y + 0.012, 0.451), "$0", 0.038, MINT_VFD)
	_mono_label(self, Vector3(vx + 0.002, BELT_CENTER_Y + 0.050, 0.451), "BET", 0.019, GOLD_BRIGHT)
	_vfd_bet_label = _mono_label(self, Vector3(vx + 0.002, BELT_CENTER_Y + 0.012, 0.451), "$5", 0.038, GOLD_BRIGHT)
	_mono_label(self, Vector3(vx + 0.142, BELT_CENTER_Y + 0.050, 0.451), "WIN", 0.019, TEXT_WIN)
	_vfd_win_label = _mono_label(self, Vector3(vx + 0.142, BELT_CENTER_Y + 0.012, 0.451), "$0", 0.038, TEXT_WIN)
	_status_label = _label(self, Vector3(vx, BELT_CENTER_Y - 0.048, 0.451), "READY • PULL OR [SPACE]", 0.021, TEXT_WHITE)

	# --- C) 右侧撕撕乐同款 MEI/ICT 商用纸币校验器（x = +0.312） ---
	var bx: float = 0.312
	_label(self, Vector3(bx - 0.034, BELT_CENTER_Y + 0.068, 0.464), "INSERT BILL", 0.021, MINT_VFD)
	var led_g: MeshInstance3D = _mesh(_static_decor_root, Vector3(bx + 0.078, BELT_CENTER_Y + 0.068, 0.464), _geo.dome(0.0036, 0.0035, 10, 4), _green_led_mat)
	led_g.rotation.x = PI * 0.5
	var led_a: MeshInstance3D = _mesh(_static_decor_root, Vector3(bx + 0.099, BELT_CENTER_Y + 0.068, 0.464), _geo.dome(0.0036, 0.0035, 10, 4), _amber_lit)
	led_a.rotation.x = PI * 0.5

	# $100 大面额金色状态灯（购买 high_bill_module 后点亮）
	_high_bill_led_mat = _make_mat("3c3322", 0.32, 0.12)
	var gold_led: MeshInstance3D = _mesh(self, Vector3(bx + 0.120, BELT_CENTER_Y + 0.068, 0.464), _geo.dome(0.0040, 0.0038, 10, 4), _high_bill_led_mat)
	gold_led.name = "HighBillGoldLed"
	gold_led.rotation.x = PI * 0.5
	_high_bill_led_halo = _halo(self, Vector3(bx + 0.120, BELT_CENTER_Y + 0.068, 0.470), Vector2(0.032, 0.032), GOLD_BRIGHT)
	_high_bill_led_halo.visible = false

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

	# 舒展 2×2 投钞面额键（$10 / $20 / $50 / $100+15）
	_add_front_button(
		self, "Bill_10", Vector3(bx - 0.064, BELT_CENTER_Y - 0.030, 0.459),
		Vector2(0.110, 0.030), "$10", 0.023, _insert_bill.bind(10),
		Color("#0f5e52"), Color("#1ea892"), false
	)
	_add_front_button(
		self, "Bill_20", Vector3(bx + 0.064, BELT_CENTER_Y - 0.030, 0.459),
		Vector2(0.110, 0.030), "$20", 0.023, _insert_bill.bind(20),
		Color("#0f5e52"), Color("#1ea892"), false
	)
	_add_front_button(
		self, "Bill_50", Vector3(bx - 0.064, BELT_CENTER_Y - 0.068, 0.459),
		Vector2(0.110, 0.030), "$50", 0.023, _insert_bill.bind(50),
		Color("#0f5e52"), Color("#1ea892"), false
	)

	# $100 槽位：未解锁大面额模块时显示工业盲板，解锁后切为金色 $100+15 按钮
	_high_bill_blank_plate = Node3D.new()
	_high_bill_blank_plate.name = "HighBillBlankPlate"
	add_child(_high_bill_blank_plate)
	_box(_high_bill_blank_plate, Vector3(bx + 0.064, BELT_CENTER_Y - 0.068, 0.461), Vector3(0.114, 0.032, 0.008), _steel_mat, 0.003)
	_label(_high_bill_blank_plate, Vector3(bx + 0.064, BELT_CENTER_Y - 0.068, 0.466), "LOCKED", 0.018, Color("#b6bfd6"))

	_high_bill_btn_group = Node3D.new()
	_high_bill_btn_group.name = "HighBillGroup"
	_high_bill_btn_group.visible = false
	add_child(_high_bill_btn_group)
	_add_front_button(
		_high_bill_btn_group, "Bill_100", Vector3(bx + 0.064, BELT_CENTER_Y - 0.068, 0.459),
		Vector2(0.110, 0.030), "$100+15", 0.0195, _insert_bill.bind(100),
		Color("#965b0e"), GOLD_BRIGHT, true
	)

	# --- D) 细节 B：右侧立式镀铬投币口 + 琥珀红退币小按键（x = +0.520） ---
	var cx_coin: float = 0.520
	_mono_label(self, Vector3(cx_coin, BELT_CENTER_Y + 0.075, 0.464), "$1", 0.018, GOLD_BRIGHT)
	_add_front_button(
		self, "CoinRejectBtn", Vector3(cx_coin, BELT_CENTER_Y - 0.044, 0.464),
		Vector2(0.034, 0.028), "OUT", 0.0155, _on_coin_reject_pressed,
		Color("#a82a0e"), Color("#e84d25"), false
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

	# 中央 777 / 5L 黄铜铭牌字标（放大加粗，严格高于底槽表层）
	_mono_label(_deck_root, Vector3(-0.072, 0.013, 0.0112), "777", 0.028, GOLD_BRIGHT)
	_mono_label(_deck_root, Vector3(-0.072, -0.015, 0.0112), "5L", 0.018, TEXT_WIN)

	# 左下注区 1) 循环切注键（BET $5 / $10 / $25）+ 上方三枚联动档位指示灯
	var bet_cap: MeshInstance3D = _add_deck_button(
		_deck_root,
		"BetCycleBtn",
		Vector2(-0.432, -0.010),
		Vector2(0.168, 0.070),
		"BET $%d" % _selected_bet,
		"",
		0.032,
		_cycle_bet,
		Color("#2e1854"),
		Color("#7c4ce0"),
		false
	)
	_bet_cycle_main_label = bet_cap.get_node_or_null("MainCaption") as Label3D

	_bet_tier_pip_mats.clear()
	var pip_xs: Array[float] = [-0.474, -0.432, -0.390]
	for ti: int in range(SlotMachineConfig.BET_TIERS.size()):
		_box(_deck_root, Vector3(pip_xs[ti], 0.047, 0.0085), Vector3(0.032, 0.011, 0.007), _chrome_mat, 0.0018)
		var pmat: StandardMaterial3D = _make_lit(GOLD_BRIGHT, 0.25)
		_bet_tier_pip_mats.append(pmat)
		_box(_deck_root, Vector3(pip_xs[ti], 0.047, 0.0125), Vector3(0.024, 0.0065, 0.003), pmat, 0.0008)

	# 左下注区 2) MAX $25 顶注一键转
	_add_deck_button(
		_deck_root,
		"BetMaxBtn",
		Vector2(-0.228, -0.002),
		Vector2(0.162, 0.080),
		"MAX $25",
		"",
		0.032,
		_on_bet_max_pressed,
		Color("#94540c"),
		AMBER_NEON,
		true
	)

	# 右运行区 3) AUTO 自动连转
	_auto_btn_cap = _add_deck_button(
		_deck_root,
		"AutoSpinBtn",
		Vector2(0.082, -0.002),
		Vector2(0.158, 0.080),
		"AUTO",
		"",
		0.038,
		_toggle_auto_spin,
		Color("#123d68"),
		Color("#2f8de0"),
		false
	)

	# 右运行区 4) 超宽大红 SPIN 主键 + 柔光光晕
	_add_deck_button(
		_deck_root,
		"SpinBtn",
		Vector2(0.345, -0.002),
		Vector2(0.288, 0.088),
		"SPIN",
		"",
		0.050,
		_trigger_spin_from_button,
		Color("#bd1225"),
		Color("#eb2844"),
		true
	)
	_halo(_deck_root, Vector3(0.345, -0.002, 0.024), Vector2(0.38, 0.145), Color("#ff1e3c"))


func _build_belly_glass_and_hopper_fx() -> void:
	# 1) 全宽复古背光头奖腹板 Belly Glass（y = 0.556, z = 0.436，去除发白护膜确保印刷锐利）
	var belly_mat: StandardMaterial3D = StandardMaterial3D.new()
	belly_mat.albedo_texture = ReelPrint.create_belly_glass_fallback_texture()
	belly_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	belly_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_bake_canvas_to_material(ReelPrint.create_belly_glass_canvas(), ReelPrint.BELLY_TEX_SIZE, belly_mat, false)

	var belly_art: MeshInstance3D = _mesh(self, Vector3(0.0, 0.556, 0.436), _geo.quad(Vector2(0.958, 0.168)), belly_mat)
	belly_art.name = "BellyArtwork"

	# 2) 底部落币斗内部暖金柔和出币口灯条
	_box(_static_decor_root, Vector3(0.0, 0.352, 0.455), Vector3(0.22, 0.005, 0.006), _amber_lit, 0.001)


func _build_upgrade_attachments() -> void:
	# 1) 涡轮加速马达：左侧工业改装抱箍 + 防刮橡胶垫 + 散热鳍片涡轮盒 + 六角螺栓 + 编织供电线
	_turbo_prop = Node3D.new()
	_turbo_prop.name = "UpgradeTurboMotor"
	_turbo_prop.position = Vector3(-0.648, 1.28, 0.25)
	_turbo_prop.visible = false
	add_child(_turbo_prop)
	_box(_turbo_prop, Vector3(0.026, 0.0, 0.0), Vector3(0.008, 0.23, 0.16), _rubber_mat, 0.001)
	_box(_turbo_prop, Vector3.ZERO, Vector3(0.056, 0.21, 0.155), _steel_mat, 0.008)
	var orange_lit: StandardMaterial3D = _make_lit(Color("#ff6b3d"), 1.48)
	for sy: float in [-0.095, 0.095]:
		_box(_turbo_prop, Vector3(0.015, sy, 0.0), Vector3(0.044, 0.014, 0.165), _brass_mat, 0.002)
		for sz: float in [-0.055, 0.055]:
			_mesh(_turbo_prop, Vector3(-0.005, sy * 1.12, sz), _geo.hex_prism(0.0055, 0.010), _chrome_mat)
	for fi: int in range(5):
		_box(_turbo_prop, Vector3(-0.028, -0.068 + float(fi) * 0.034, 0.0), Vector3(0.012, 0.013, 0.13), orange_lit, 0.002)
	var cable_pts: PackedVector3Array = PackedVector3Array([
		Vector3(0.0, -0.105, 0.02),
		Vector3(-0.018, -0.145, 0.01),
		Vector3(-0.008, -0.185, -0.03),
		Vector3(0.030, -0.190, -0.05),
	])
	_mesh(_turbo_prop, Vector3.ZERO, _geo.tube(cable_pts, 0.0055), _rubber_mat)

	# 2) 磁力滚轴刹车（Lv1 / Lv2）：滚轮窗外侧对称电磁抱夹 + 冰蓝导光管 + 黄铜储能端盖与铜绕组
	_brake_prop_lv1 = Node3D.new()
	_brake_prop_lv1.name = "UpgradeMagneticBrakeLv1"
	_brake_prop_lv1.visible = false
	add_child(_brake_prop_lv1)
	var cyan_lit: StandardMaterial3D = _make_lit(Color("#45f2ff"), 1.55)
	for sx: int in [-1, 1]:
		var mx: float = float(sx) * 0.526
		_box(_brake_prop_lv1, Vector3(mx, REEL_CENTER_Y, 0.450), Vector3(0.038, 0.255, 0.036), _steel_mat, 0.005)
		_rod(_brake_prop_lv1, Vector3(mx, REEL_CENTER_Y - 0.10, 0.470), Vector3(mx, REEL_CENTER_Y + 0.10, 0.470), 0.008, cyan_lit)
		for wy: float in [-0.055, 0.0, 0.055]:
			_box(_brake_prop_lv1, Vector3(mx, REEL_CENTER_Y + wy, 0.466), Vector3(0.042, 0.010, 0.014), _brass_mat, 0.002)

	_brake_prop_lv2 = Node3D.new()
	_brake_prop_lv2.name = "UpgradeMagneticBrakeLv2"
	_brake_prop_lv2.visible = false
	add_child(_brake_prop_lv2)
	for sx: int in [-1, 1]:
		var mx: float = float(sx) * 0.526
		for sy: float in [-0.118, 0.118]:
			_box(_brake_prop_lv2, Vector3(mx, REEL_CENTER_Y + sy, 0.458), Vector3(0.048, 0.030, 0.044), _brass_mat, 0.004)
			_screw_cross(_brake_prop_lv2, Vector3(mx, REEL_CENTER_Y + sy, 0.481), 0.0040)

	# 3) 热机频谱探测仪 + 内置「冷机退火 $10」主动触发键（安装于顶箱下沿 y = 1.662，绝不挤占 45° 斜台！）
	_heat_sensor_root = Node3D.new()
	_heat_sensor_root.name = "UpgradeHeatSensor"
	_heat_sensor_root.position = Vector3(0.09, 1.662, 0.474)
	_heat_sensor_root.visible = false
	add_child(_heat_sensor_root)
	_box(_heat_sensor_root, Vector3.ZERO, Vector3(0.76, 0.046, 0.022), _polymer_mat, 0.005)
	_mesh(_heat_sensor_root, Vector3(-0.09, 0.0, 0.009),
			_geo.rounded_bezel_frame(Vector2(0.54, 0.040), Vector2(0.51, 0.030), 0.008, 0.006, 0.004, 0.0018, 5),
			_bezel_metal_mat)
	_box(_heat_sensor_root, Vector3(-0.09, 0.0, 0.008), Vector3(0.515, 0.032, 0.004), _well_mat, 0.001)
	for sx: float in [-0.375, 0.375]:
		_box(_heat_sensor_root, Vector3(sx, 0.0, 0.0), Vector3(0.018, 0.050, 0.028), _chrome_mat, 0.003)
		_screw_cross(_heat_sensor_root, Vector3(sx, 0.0, 0.015), 0.0038)
	_heat_sensor_led_mat = _make_lit(MINT_VFD, 1.45)
	_rod(_heat_sensor_root, Vector3(-0.325, 0.0, 0.009), Vector3(-0.325, 0.0, 0.013), 0.0075, _brass_mat)
	var sensor_led: MeshInstance3D = _mesh(_heat_sensor_root, Vector3(-0.325, 0.0, 0.013), _geo.dome(0.0050, 0.0045, 10, 4), _heat_sensor_led_mat)
	sensor_led.rotation.x = PI * 0.5
	_heat_sensor_label = _mono_label(_heat_sensor_root, Vector3(-0.065, 0.0, 0.013), "EV 93.8% | HIT 33%", 0.021, MINT_VFD)
	# 集成在探测仪右端的「ANNEAL $10」主动按钮
	_add_front_button(
		_heat_sensor_root, "HeatAnnealBtn", Vector3(0.270, 0.0, 0.006),
		Vector2(0.168, 0.030), "ANNEAL $%d" % Catalog.SLOT_HEAT_ANNEAL_COST, 0.019,
		_activate_heat_anneal, Color("#7d1a4a"), CRIMSON_NEON, true
	)

	# 4) 幸运润滑油黄铜视窗铭牌（固定于左上诊断位 x = -0.415, y = 1.662，与探测仪零重叠！）
	_oil_badge_root = Node3D.new()
	_oil_badge_root.name = "UpgradeLuckyOilBadge"
	_oil_badge_root.position = Vector3(-0.415, 1.662, 0.474)
	_oil_badge_root.visible = false
	add_child(_oil_badge_root)
	_box(_oil_badge_root, Vector3.ZERO, Vector3(0.195, 0.044, 0.020), _brass_mat, 0.004)
	_box(_oil_badge_root, Vector3(0.0, 0.0, 0.008), Vector3(0.178, 0.032, 0.006), _well_mat, 0.002)
	_oil_badge_label = _label(_oil_badge_root, Vector3(0.0, 0.0, 0.013), "OIL ×0", 0.022, GOLD_BRIGHT)

#endregion


#region Actions, Events & UI Sync

func _insert_bill(amount: int) -> void:
	if _is_spinning:
		return
	if GameState.insert_bill(amount):
		EventBus.sfx_requested.emit("bill_insert", randf_range(0.96, 1.04))
		_set_status("BILL +$%d • CREDIT $%d" % [amount, GameState.machine_credit])
		_refresh_displays()
	else:
		EventBus.sfx_requested.emit("button_click", 0.82)
		_set_status("NOT ENOUGH CASH ($%d)" % amount)
		EventBus.toast_requested.emit("手头现金不足 $%d" % amount, "normal")


func _on_coin_reject_pressed() -> void:
	EventBus.sfx_requested.emit("button_click", 0.90)
	_set_status("TITO ONLY • CASH OUT [3]")


func _cycle_bet() -> void:
	if _is_spinning:
		return
	var idx: int = SlotMachineConfig.BET_TIERS.find(_selected_bet)
	var next_idx: int = (idx + 1) % SlotMachineConfig.BET_TIERS.size()
	_select_bet(SlotMachineConfig.BET_TIERS[next_idx], true)


func _select_bet(bet_amount: int, play_sfx: bool) -> void:
	if _is_spinning or not SlotMachineConfig.is_valid_bet(bet_amount):
		return
	_selected_bet = bet_amount
	var tier_idx: int = SlotMachineConfig.BET_TIERS.find(bet_amount)
	if play_sfx:
		EventBus.sfx_requested.emit("column_select", 0.94 + float(tier_idx) * 0.08)

	if _bet_cycle_main_label != null:
		_bet_cycle_main_label.text = "BET $%d" % _selected_bet

	for i: int in range(_bet_tier_pip_mats.size()):
		var active: bool = i == tier_idx
		var pm: StandardMaterial3D = _bet_tier_pip_mats[i]
		pm.albedo_color = GOLD_BRIGHT if active else Color("#34284a")
		pm.emission = AMBER_NEON if active else Color("#5e468a")
		pm.emission_energy_multiplier = 1.65 if active else 0.22

	_refresh_displays()
	_sync_slot_state()


func _on_bet_max_pressed() -> void:
	if _is_spinning:
		return
	_select_bet(SlotMachineConfig.BET_TIERS[SlotMachineConfig.BET_TIERS.size() - 1], true)
	if GameState.machine_credit >= _selected_bet:
		_trigger_spin_from_button()


func _toggle_auto_spin() -> void:
	_auto_spin = not _auto_spin
	_auto_cooldown = 0.0
	if _auto_spin:
		_big_win_pause = false
	EventBus.sfx_requested.emit("button_click", 1.08 if _auto_spin else 0.92)
	_refresh_auto_button_visual()
	_set_status("AUTO ON (BIG WIN PAUSE)" if _auto_spin else "AUTO OFF")
	_sync_slot_state()


func _activate_heat_anneal() -> bool:
	if _is_spinning or not GameState.has_upgrade(Catalog.ID_SLOT_HEAT_SENSOR):
		return false
	if _heat_anneal_armed:
		EventBus.toast_requested.emit("冷机退火已就绪，下一转自动触发热机爆发！", "normal")
		return false
	if not GameState.pay_slot_heat_anneal(Catalog.SLOT_HEAT_ANNEAL_COST):
		EventBus.toast_requested.emit("现金不足，冷机退火需要 $%d" % Catalog.SLOT_HEAT_ANNEAL_COST, "normal")
		return false
	_heat_anneal_armed = true
	EventBus.sfx_requested.emit("magazine_reload", 1.08)
	EventBus.toast_requested.emit("冷机退火启动！下一转将从 3 组停轴中择最高派彩", "win")
	_set_status("★ ANNEAL ARMED • NEXT SPIN")
	_refresh_displays()
	_sync_slot_state()
	return true


func _refresh_auto_button_visual() -> void:
	if _auto_btn_cap == null:
		return
	var mat: StandardMaterial3D = _auto_btn_cap.material_override as StandardMaterial3D
	if mat == null:
		return
	mat.albedo_color = Color("#0f8c64") if _auto_spin else Color("#123d68")
	mat.emission = MINT_VFD if _auto_spin else Color("#2f8de0")
	var glow: float = 0.78 if _auto_spin else 0.42
	_cap_base_glow[_auto_btn_cap] = glow
	_cap_hover_glow[_auto_btn_cap] = glow + 0.34
	mat.emission_energy_multiplier = glow


func _sync_upgrades() -> void:
	var has_high_bill: bool = GameState.has_upgrade(Catalog.ID_HIGH_BILL_MODULE)
	_set_button_group_enabled(_high_bill_btn_group, has_high_bill)
	if _high_bill_blank_plate != null:
		_high_bill_blank_plate.visible = not has_high_bill
	if _high_bill_led_mat != null:
		if has_high_bill:
			_high_bill_led_mat.albedo_color = Color("#ffd559")
			_high_bill_led_mat.emission_enabled = true
			_high_bill_led_mat.emission = Color("#ffbe3b")
			_high_bill_led_mat.emission_energy_multiplier = 2.0
		else:
			_high_bill_led_mat.albedo_color = Color("#3c3322")
			_high_bill_led_mat.emission_enabled = false
			_high_bill_led_mat.emission_energy_multiplier = 0.0
	if _high_bill_led_halo != null:
		_high_bill_led_halo.visible = has_high_bill

	var has_weighted: bool = GameState.has_upgrade(Catalog.ID_SLOT_WEIGHTED_LEVER)
	if _lever_knob != null:
		_lever_knob.material_override = _lever_knob_gold_mat if has_weighted else _lever_knob_default_mat

	if _turbo_prop != null:
		_turbo_prop.visible = GameState.has_upgrade(Catalog.ID_SLOT_TURBO_MOTOR)

	var brake_lv: int = GameState.get_upgrade_level(Catalog.ID_SLOT_MAGNETIC_BRAKE)
	if _brake_prop_lv1 != null:
		_brake_prop_lv1.visible = brake_lv >= 1
	if _brake_prop_lv2 != null:
		_brake_prop_lv2.visible = brake_lv >= 2

	var has_sensor: bool = GameState.has_upgrade(Catalog.ID_SLOT_HEAT_SENSOR)
	_set_button_group_enabled(_heat_sensor_root, has_sensor)

	var oil_charges: int = GameState.slot_lucky_oil_charges
	if _oil_badge_root != null:
		_oil_badge_root.visible = oil_charges > 0
	if _oil_badge_label != null:
		_oil_badge_label.text = "OIL ×%d" % oil_charges

	_refresh_displays()


func _set_button_group_enabled(group: Node3D, enabled: bool) -> void:
	if group == null:
		return
	if not enabled and _hovered_cap != null and group.is_ancestor_of(_hovered_cap):
		_clear_hover()
	group.visible = enabled
	for child: Node in group.find_children("*", "Area3D", true, false):
		(child as Area3D).input_ray_pickable = enabled


func _refresh_displays() -> void:
	if _vfd_credit_label != null:
		_vfd_credit_label.text = "$%d" % GameState.machine_credit
	if _vfd_bet_label != null:
		_vfd_bet_label.text = "$%d" % _selected_bet
	if _vfd_win_label != null:
		var last_win: int = _active_result.total_payout if _active_result != null else 0
		_vfd_win_label.text = "$%d" % last_win
	if _heat_sensor_label != null and _heat_sensor_root != null and _heat_sensor_root.visible:
		var eff_rtp: float = _estimate_effective_rtp_percent()
		var hit_pct: float = (
			float(GameState.slot_wins_count) / float(GameState.slot_spins_count) * 100.0
			if GameState.slot_spins_count > 0
			else 33.5
		)
		var state_tag: String = "ARMED!" if _heat_anneal_armed else ("COLD %d" % GameState.loss_streak)
		_heat_sensor_label.text = "EV %.1f%% | HIT %.0f%% | %s" % [eff_rtp, hit_pct, state_tag]
		if _heat_sensor_led_mat != null:
			var col: Color = CRIMSON_NEON if _heat_anneal_armed else (GOLD_BRIGHT if eff_rtp >= 100.0 else MINT_VFD)
			_heat_sensor_led_mat.albedo_color = col
			_heat_sensor_led_mat.emission = col


func _estimate_effective_rtp_percent() -> float:
	var base: float = 93.8
	if GameState.has_upgrade(Catalog.ID_SLOT_WEIGHTED_LEVER):
		base += 28.0
	var brake_lv: int = GameState.get_upgrade_level(Catalog.ID_SLOT_MAGNETIC_BRAKE)
	if brake_lv == 1:
		base += 11.5
	elif brake_lv >= 2:
		base += 22.0
	if GameState.has_upgrade(Catalog.ID_SLOT_TURBO_MOTOR):
		base += 6.5
	if GameState.has_upgrade(Catalog.ID_COLD_STREAK_POLICY):
		base += float(GameState.get_cold_streak_stacks()) * 3.5
	if _heat_anneal_armed:
		base += 45.0
	return base


func _set_status(msg: String) -> void:
	if _status_label != null:
		_status_label.text = msg


func _sync_slot_state() -> void:
	GameState.update_slot_state({
		"bet": _selected_bet,
		"is_spinning": _is_spinning,
		"auto_spin": _auto_spin,
		"heat_anneal_armed": _heat_anneal_armed,
		"big_win_pause": _big_win_pause,
		"last_win": _active_result.total_payout if _active_result != null else 0,
	})


func _highlight_winning_lines(result: SlotSpinResult) -> void:
	_clear_payline_highlights()
	if result == null:
		return
	for wl: Dictionary in result.winning_lines:
		var idx: int = int(wl.get("line_index", -1))
		if idx >= 0 and idx < _payline_nodes.size():
			_payline_nodes[idx].visible = true
			_winning_line_indices.append(idx)


func _clear_payline_highlights() -> void:
	_winning_line_indices.clear()
	_payline_pulse_time = 0.0
	for n: Node3D in _payline_nodes:
		if n != null:
			n.visible = false
	for bm: StandardMaterial3D in _payline_badge_mats:
		if bm != null:
			bm.emission_energy_multiplier = 0.55


func _set_near_miss_visual(active: bool) -> void:
	if _near_miss_frame != null:
		_near_miss_frame.visible = active
	if _near_miss_light != null:
		_near_miss_light.visible = active


func _stop_to_angle(stop_index: int) -> float:
	var wrapped: int = posmod(stop_index, SlotMachineConfig.REEL_STOP_COUNT)
	return fposmod(-float(wrapped) * STEP_ANGLE, TAU)


func _apply_reel_angles_immediate(stops: Array[int]) -> void:
	for i: int in range(mini(stops.size(), _reel_drums.size())):
		var ang: float = _stop_to_angle(stops[i])
		_reel_stops[i] = posmod(stops[i], SlotMachineConfig.REEL_STOP_COUNT)
		_reel_angles[i] = ang
		if _reel_drums[i] != null:
			_reel_drums[i].rotation.x = ang


func _on_money_changed(_cash: int, _delta: int) -> void:
	_refresh_displays()


func _on_machine_credit_changed(_credit: int) -> void:
	_refresh_displays()


func _on_station_changed(station_name: String) -> void:
	_at_machine = is_mode_active and station_name == "machine"
	if not _at_machine:
		_auto_spin = false
		_lever_dragging = false
		_clear_hover()
		_refresh_auto_button_visual()


func _on_upgrade_state_changed(_item_id: String, _value: int) -> void:
	_sync_upgrades()


func _on_game_reset() -> void:
	for i: int in range(_reel_tweens.size()):
		if _reel_tweens[i] != null and _reel_tweens[i].is_valid():
			_reel_tweens[i].kill()
	_is_spinning = false
	_auto_spin = false
	_heat_anneal_armed = false
	_big_win_pause = false
	_active_result = null
	_selected_bet = SlotMachineConfig.DEFAULT_BET
	_clear_payline_highlights()
	_set_near_miss_visual(false)
	_apply_reel_angles_immediate([10, 9, 7])
	_select_bet(_selected_bet, false)
	_refresh_auto_button_visual()
	_sync_upgrades()
	_set_status("READY • PULL OR [SPACE]")
	_sync_slot_state()

#endregion


#region Arcade Buttons, SubViewport Bake, Static Batching & Helpers

## 45° 斜台大尺寸双行丝印发光街机按钮（复刻撕撕乐同心圆角护圈 + 沉孔阴影 + 清漆圆顶按帽工艺）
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
	gold_bezel: bool
) -> MeshInstance3D:
	var root: Node3D = Node3D.new()
	root.name = btn_name
	root.position = Vector3(pos_2d.x, pos_2d.y, 0.002)
	parent.add_child(root)

	var r_cap: float = minf(0.011, btn_size.y * 0.16)
	var well_gap: float = 0.0028
	var bezel_rim: float = 0.0068
	var well_inner: Vector2 = btn_size + Vector2.ONE * (well_gap * 2.0)
	var bezel_outer: Vector2 = well_inner + Vector2.ONE * (bezel_rim * 2.0)

	var bezel_mat: StandardMaterial3D = _brass_mat if gold_bezel else _bezel_metal_mat
	_mesh(
		root,
		Vector3(0.0, 0.0, 0.006),
		_geo.rounded_bezel_frame(bezel_outer, well_inner, 0.014, r_cap + well_gap + bezel_rim, r_cap + well_gap, 0.003, 6),
		bezel_mat
	)
	_mesh(root, Vector3(0.0, 0.0, 0.0025), _geo.rounded_disc(well_inner, r_cap + well_gap, 6), _well_mat)

	var cap_mat: StandardMaterial3D = _make_button_cap_mat(fill_col, glow_col, 0.42)
	var cap_depth: float = 0.018
	var rest_z: float = 0.0125
	var press_z: float = 0.0062
	var cap: MeshInstance3D = _mesh(
		root,
		Vector3(0.0, 0.0, rest_z),
		_geo.arcade_button_cap(btn_size, cap_depth, r_cap, 0.0038, 0.0014, 6, 4),
		cap_mat
	)
	cap.name = "%sCap" % btn_name
	_cap_rest_z[cap] = rest_z
	_cap_press_z[cap] = press_z
	_cap_base_glow[cap] = 0.42
	_cap_hover_glow[cap] = 0.78

	var label_z: float = cap_depth * 0.5 + 0.0018
	if sub_caption.is_empty():
		var lbl: Label3D = _label(cap, Vector3(0.0, 0.0, label_z), caption, text_h, TEXT_WHITE)
		lbl.name = "MainCaption"
	else:
		var lbl1: Label3D = _label(cap, Vector3(0.0, 0.013, label_z), caption, text_h, TEXT_WHITE)
		lbl1.name = "MainCaption"
		var lbl2: Label3D = _label(cap, Vector3(0.0, -0.016, label_z), sub_caption, text_h * 0.62, GOLD_BRIGHT)
		lbl2.name = "SubCaption"

	_attach_pickable_area(root, "%sArea" % btn_name, Vector3(0.0, 0.0, 0.012), Vector3(btn_size.x + 0.012, btn_size.y + 0.012, 0.030), cap, action, true)
	return cap


## 机面直立面板紧凑发光按钮（用于 2×2 验钞面额键、退币键与热机探测仪退火键）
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

	var r_cap: float = minf(0.0055, btn_size.y * 0.18)
	var well_gap: float = 0.0018
	var bezel_rim: float = 0.0040
	var well_inner: Vector2 = btn_size + Vector2.ONE * (well_gap * 2.0)
	var bezel_outer: Vector2 = well_inner + Vector2.ONE * (bezel_rim * 2.0)

	var bezel_mat: StandardMaterial3D = _brass_mat if gold_bezel else _bezel_metal_mat
	_mesh(
		root,
		Vector3(0.0, 0.0, 0.0045),
		_geo.rounded_bezel_frame(bezel_outer, well_inner, 0.009, r_cap + well_gap + bezel_rim, r_cap + well_gap, 0.0018, 5),
		bezel_mat
	)
	_mesh(root, Vector3(0.0, 0.0, 0.0015), _geo.rounded_disc(well_inner, r_cap + well_gap, 5), _well_mat)

	var cap_mat: StandardMaterial3D = _make_button_cap_mat(fill_col, glow_col, 0.42)
	var cap_depth: float = 0.012
	var rest_z: float = 0.0085
	var press_z: float = 0.0042
	var cap: MeshInstance3D = _mesh(
		root,
		Vector3(0.0, 0.0, rest_z),
		_geo.arcade_button_cap(btn_size, cap_depth, r_cap, 0.0022, 0.0009, 5, 3),
		cap_mat
	)
	cap.name = "%sCap" % btn_name
	_cap_rest_z[cap] = rest_z
	_cap_press_z[cap] = press_z
	_cap_base_glow[cap] = 0.42
	_cap_hover_glow[cap] = 0.78

	var label_z: float = cap_depth * 0.5 + 0.0013
	var lbl: Label3D = _label(cap, Vector3(0.0, 0.0, label_z), caption, text_h, TEXT_WHITE)
	lbl.name = "MainCaption"

	_attach_pickable_area(root, "%sArea" % btn_name, Vector3(0.0, 0.0, 0.008), Vector3(btn_size.x + 0.008, btn_size.y + 0.008, 0.024), cap, action, true)
	return cap


func _make_button_cap_mat(fill_col: Color, glow_col: Color, base_glow: float) -> StandardMaterial3D:
	var cap_mat: StandardMaterial3D = StandardMaterial3D.new()
	cap_mat.albedo_color = fill_col
	cap_mat.albedo_texture = _cap_grad_tex
	cap_mat.roughness = 0.56
	cap_mat.metallic = 0.0
	cap_mat.metallic_specular = 0.10
	cap_mat.clearcoat_enabled = false
	cap_mat.emission_enabled = true
	cap_mat.emission = glow_col
	cap_mat.emission_texture = _cap_grad_tex
	cap_mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	cap_mat.emission_energy_multiplier = base_glow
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

	area.mouse_entered.connect(func() -> void:
		if not is_mode_active or not _at_machine or not parent.is_visible_in_tree():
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
			if animate_press:
				_animate_button_press(cap)
			action.call()
	)


func _set_hovered_cap(cap: MeshInstance3D) -> void:
	if _hovered_cap == cap:
		return
	_clear_hover()
	_hovered_cap = cap
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	_tween_cap_glow(cap, float(_cap_hover_glow.get(cap, 1.15)))


func _clear_hover() -> void:
	if _hovered_cap != null and is_instance_valid(_hovered_cap):
		_tween_cap_glow(_hovered_cap, float(_cap_base_glow.get(_hovered_cap, 0.64)))
	_hovered_cap = null
	if not _lever_hovered:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _tween_cap_glow(cap: MeshInstance3D, target_energy: float) -> void:
	var mat: StandardMaterial3D = cap.material_override as StandardMaterial3D
	if mat == null:
		return
	if DisplayServer.get_name() == "headless":
		mat.emission_energy_multiplier = target_energy
		return
	var prev: Tween = _cap_glow_tweens.get(cap) as Tween
	if prev != null and prev.is_valid():
		prev.kill()
	var tw: Tween = create_tween()
	_cap_glow_tweens[cap] = tw
	tw.tween_property(mat, "emission_energy_multiplier", target_energy, 0.09)


func _animate_button_press(cap: MeshInstance3D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var prev: Tween = _cap_push_tweens.get(cap) as Tween
	if prev != null and prev.is_valid():
		prev.kill()
	var rest_z: float = float(_cap_rest_z.get(cap, 0.0105))
	var press_z: float = float(_cap_press_z.get(cap, 0.0048))
	var tw: Tween = create_tween()
	_cap_push_tweens[cap] = tw
	tw.tween_property(cap, "position:z", press_z, BUTTON_PRESS_TIME)
	tw.tween_property(cap, "position:z", rest_z, BUTTON_PRESS_TIME * 1.4)


func _bake_canvas_to_material(
	canvas: Control,
	tex_size: Vector2i,
	target_mat: StandardMaterial3D,
	also_set_emission: bool
) -> void:
	if DisplayServer.get_name() == "headless":
		if canvas != null:
			canvas.free()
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
	_finalize_bake(vp, target_mat, also_set_emission)


func _finalize_bake(vp: SubViewport, target_mat: StandardMaterial3D, also_set_emission: bool) -> void:
	await RenderingServer.frame_post_draw
	if not is_instance_valid(self) or not is_instance_valid(vp):
		return
	await RenderingServer.frame_post_draw
	if not is_instance_valid(self) or not is_instance_valid(vp):
		return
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


func _free_bakers() -> void:
	for vp: SubViewport in _active_bakers:
		if is_instance_valid(vp):
			vp.queue_free()
	_active_bakers.clear()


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
	mat.roughness = 0.24
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = energy
	return mat


func _mesh(parent: Node3D, pos: Vector3, shape: Mesh, mat: StandardMaterial3D) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.position = pos
	part.mesh = shape
	part.material_override = mat
	parent.add_child(part)
	return part


func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: StandardMaterial3D, bevel: float = 0.004) -> MeshInstance3D:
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
	lbl.font_size = 128
	lbl.pixel_size = height / 128.0
	lbl.modulate = tint
	lbl.outline_size = 0
	lbl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	lbl.double_sided = false
	lbl.text = caption
	parent.add_child(lbl)
	return lbl

#endregion
