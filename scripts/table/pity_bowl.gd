extends Node3D
class_name PityBowl

## 桌侧黄铜废票保底回收碗：
## 接管 TearTableRoot 右侧外沿的黄铜包边小碟，实时显示桌面废票累积进度；
## 攒满每批 40 张后亮起脉冲金绿光晕，左键点击批量吸入整批废票（保留余数）并返现现金。

const Props = preload("res://scripts/scene/shop_prop_builder.gd")
const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")
const Catalog = preload("res://scripts/core/shop_catalog.gd")

const DEFAULT_BOWL_POS: Vector3 = Vector3(0.643, -0.004, -0.196)
const LABEL_BASE_POS: Vector3 = Vector3(-0.022, 0.094, 0.026)
const SUCTION_MOUTH_OFFSET: Vector3 = Vector3(0.0, 0.026, 0.0)

const COLOR_DIM_GOLD: Color = Color("#8f6f36")
const COLOR_WARM_GOLD: Color = Color("#ffb83f")
const COLOR_READY_GOLD: Color = Color("#ffe066")
const COLOR_READY_EMERALD: Color = Color("#5dff9e")
const COLOR_LABEL_IDLE: Color = Color("#fff0ce")
const COLOR_LABEL_PROGRESS: Color = Color("#ffd57a")
const COLOR_LABEL_READY: Color = Color("#8affad")

@export var tickets_per_rebate: int = 40
@export var rebate_amount: int = 10

var _steel_mat: StandardMaterial3D
var _brass_mat: StandardMaterial3D
var _glow_ring_mat: StandardMaterial3D
var _inner_disc_mat: StandardMaterial3D
var _halo_mat: StandardMaterial3D
var _coin_mat: StandardMaterial3D
var _theme_mats: Dictionary = {}
var _body_mesh: MeshInstance3D
var _rim_mesh: MeshInstance3D
var _inner_accent_mesh: MeshInstance3D
var _inner_disc_mesh: MeshInstance3D
var _coin_relief_mat: StandardMaterial3D

# 碗内 6 枚立体金币的自然散落与局部微微叠压位姿（网格以中心为原点，均稳落于 y=0.0105 绒布底垫上方且 r<=0.048）
const COIN_LAYOUT: Array[Dictionary] = [
	{"pos": Vector3(-0.029, 0.0121, -0.020), "rot": Vector3(0.0, 0.42, 0.0)},
	{"pos": Vector3(0.027, 0.0121, 0.022), "rot": Vector3(0.0, 1.85, 0.0)},
	{"pos": Vector3(-0.014, 0.0138, -0.008), "rot": Vector3(0.10, 2.75, -0.11)},
	{"pos": Vector3(0.031, 0.0121, -0.024), "rot": Vector3(0.0, 4.10, 0.0)},
	{"pos": Vector3(-0.026, 0.0121, 0.029), "rot": Vector3(0.0, 5.20, 0.0)},
	{"pos": Vector3(0.012, 0.0139, 0.013), "rot": Vector3(-0.10, 0.95, 0.10)},
]

var _font: SystemFont

var _visual_root: Node3D
var _claim_rig: Node3D
var _fountain: Node3D
var _claim_rings: Node3D
var _claim_pairs: int = 0
var _claim_remaining: float = 0.0
var _ready_halo: MeshInstance3D
var _bowl_light: OmniLight3D
var _status_label: Label3D
var _click_area: Area3D
var _upgrade_ring_lv1: Node3D
var _upgrade_ring_lv2: Node3D
var _crown_glow: StandardMaterial3D
var _upgrade_brass_mat: StandardMaterial3D
var _upgrade_level: int = 0
var _bowl_coins: Array[MeshInstance3D] = []
var _bowl_coin_mat: StandardMaterial3D

var _scale_tween: Tween

var _trash_count: int = 0
var _at_table: bool = false
var _hovered: bool = false
var _pulse_time: float = 0.0
var _flash_boost: float = 0.0


func set_base_materials(steel_mat: StandardMaterial3D, brass_mat: StandardMaterial3D) -> void:
	_steel_mat = steel_mat
	_brass_mat = brass_mat


func _ready() -> void:
	_init_resources()
	_build_bowl_visuals()
	_build_click_area()
	_apply_license_theme(GameState.active_game_mode)
	_apply_upgrade_level(GameState.get_upgrade_level(Catalog.ID_PITY_BOWL_UPGRADE))

	EventBus.trash_count_changed.connect(_on_trash_count_changed)
	EventBus.station_changed.connect(_on_station_changed)
	EventBus.upgrade_state_changed.connect(_on_upgrade_state_changed)
	EventBus.game_mode_changed.connect(_on_game_mode_changed)
	EventBus.game_reset.connect(_on_game_reset)

	_at_table = GameState.current_station == "table"
	_trash_count = GameState.trash_count
	_click_area.input_ray_pickable = _at_table
	_refresh_visuals()


func _exit_tree() -> void:
	if _hovered:
		_hovered = false
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if _claim_remaining > 0:
		_stop_claim()


func _process(delta: float) -> void:
	if _claim_remaining > 0.0:
		_claim_remaining = maxf(0.0, _claim_remaining - delta)
		if _claim_remaining <= 0:
			_stop_claim()
		else:
			_sample_claim(1 - _claim_remaining / 0.75)
	var ready: bool = is_ready_to_claim()

	if _claim_remaining <= 0 and _upgrade_level < 1 and _trash_count <= 0 and not ready and not _hovered and _flash_boost <= 0.001:
		return

	_pulse_time += delta
	_update_glow(ready)


func _update_glow(ready: bool) -> void:
	var wave: float = 0.5 + 0.5 * sin(_pulse_time * (5.2 if ready else 3.4))
	var hover_boost: float = 0.55 if _hovered else 0.0
	var progress: float = clampf(float(_trash_count) / float(maxi(1, tickets_per_rebate)), 0.0, 1.0)

	if _upgrade_level >= 1 and _upgrade_brass_mat != null:
		var base_u: float = 0.12 if _upgrade_level == 1 else 0.18
		_upgrade_brass_mat.emission_energy_multiplier = base_u + progress * 0.38 + (wave * 0.85 if ready else wave * 0.08) + hover_boost * 0.5 + _flash_boost
	if _upgrade_level >= 2 and _crown_glow != null:
		_crown_glow.emission_energy_multiplier = 0.40 + progress * 0.55 + wave * (1.25 if ready else 0.16) + hover_boost + _flash_boost
	if _bowl_coin_mat != null:
		_bowl_coin_mat.emission_energy_multiplier = (0.04 + progress * 0.10 + (wave * 0.16 if ready else 0.02) + (0.05 if _upgrade_level >= 2 else 0.0)) + _flash_boost * 0.40

	if ready:
		var pulse_color: Color = COLOR_READY_GOLD.lerp(COLOR_READY_EMERALD, wave)
		_glow_ring_mat.albedo_color = pulse_color
		_glow_ring_mat.emission = pulse_color
		_glow_ring_mat.emission_energy_multiplier = 1.65 + wave * 1.15 + hover_boost + _flash_boost
		_inner_disc_mat.emission = pulse_color
		_inner_disc_mat.emission_energy_multiplier = 0.18 + wave * 0.22 + hover_boost * 0.14 + _flash_boost * 0.25
		if _ready_halo != null:
			_ready_halo.visible = true
			var halo_scale: float = 1.00 + wave * 0.22 + (0.10 if _hovered else 0.0)
			_ready_halo.scale = Vector3(halo_scale, 1.0, halo_scale)
		if _status_label != null:
			_status_label.position = LABEL_BASE_POS + Vector3(0.0, 0.006 * sin(_pulse_time * 4.4), 0.0)
			_status_label.modulate = Color.WHITE if _hovered else COLOR_LABEL_READY.lerp(COLOR_READY_GOLD, wave * 0.50)
	else:
		var ring_color: Color = COLOR_DIM_GOLD.lerp(COLOR_WARM_GOLD, progress)
		_glow_ring_mat.albedo_color = ring_color
		_glow_ring_mat.emission = ring_color
		_glow_ring_mat.emission_energy_multiplier = (0.24 + progress * 0.68) + hover_boost + _flash_boost
		_inner_disc_mat.emission = ring_color
		_inner_disc_mat.emission_energy_multiplier = (0.01 + progress * 0.06) + hover_boost * 0.08 + _flash_boost * 0.18
		if _ready_halo != null:
			_ready_halo.visible = _flash_boost > 0.05
		if _status_label != null:
			_status_label.position = LABEL_BASE_POS


func is_ready_to_claim() -> bool:
	return _trash_count >= maxi(1, tickets_per_rebate)


func get_suction_target_local_pos() -> Vector3:
	return position + SUCTION_MOUTH_OFFSET


func get_status_text() -> String:
	return _status_label.text if _status_label != null else ""


func try_claim_rebate() -> int:
	var threshold: int = maxi(1, tickets_per_rebate)
	var per_batch_cash: int = maxi(1, rebate_amount)
	var current_trash: int = GameState.trash_count

	var is_slot_mode: bool = GameState.active_game_mode == GameModeRegistry.MODE_SLOT_MACHINE
	var is_table_game: bool = GameState.active_game_mode == GameModeRegistry.MODE_TABLE_GAME
	var is_points_mode: bool = is_slot_mode or is_table_game
	if current_trash < threshold:
		EventBus.sfx_requested.emit("button_click", 0.90)
		if is_table_game:
			EventBus.toast_requested.emit(
				"保底积分不足 %d 点（当前 %d/%d；$25=+4/$50=+8/$100=+15），攒满可换 $%d" % [threshold, current_trash, threshold, per_batch_cash],
				"normal"
			)
		elif is_slot_mode:
			EventBus.toast_requested.emit(
				"保底积分不足 %d 点（当前 %d/%d；$5=+1/$10=+2/$25=+4），攒满可换 $%d" % [threshold, current_trash, threshold, per_batch_cash],
				"normal"
			)
		else:
			EventBus.toast_requested.emit(
				"废票不足 %d 张（当前 %d/%d），攒满可换 $%d" % [threshold, current_trash, threshold, per_batch_cash],
				"normal"
			)
		_play_nudge_feedback()
		return 0

	var batches: int = current_trash / threshold
	var consume_count: int = batches * threshold
	var prev_trash: int = current_trash

	var suction_target: Vector3 = (
		get_suction_target_local_pos()
		if GameState.active_game_mode == GameModeRegistry.MODE_PULL_TAB
		else Vector3.ZERO
	)
	EventBus.pity_rebate_requested.emit(consume_count, suction_target)
	var consumed_so_far: int = prev_trash - GameState.trash_count
	if consumed_so_far < consume_count:
		GameState.consume_pity_trash_points(consume_count - consumed_so_far)

	var actual_consumed: int = prev_trash - GameState.trash_count
	if actual_consumed < threshold:
		_trash_count = GameState.trash_count
		_refresh_visuals()
		return 0

	var actual_batches: int = actual_consumed / threshold
	var payout: int = actual_batches * per_batch_cash

	GameState.claim_pity_rebate(payout, actual_consumed)
	EventBus.sfx_requested.emit("trash_clear", randf_range(0.96, 1.04))
	EventBus.sfx_requested.emit("cash_register", randf_range(0.98, 1.04))
	EventBus.toast_requested.emit(
		"保底回收成功！消耗 %d 点换得 +$%d" % [actual_consumed, payout]
		if is_points_mode
		else "废票回收成功！消耗 %d 张换得 +$%d" % [actual_consumed, payout],
		"win"
	)

	_play_claim_fx(payout, actual_batches)
	_add_camera_trauma(0.18 if actual_batches >= 2 else 0.12)
	_trash_count = GameState.trash_count
	_refresh_visuals()
	return payout


func _on_trash_count_changed(count: int) -> void:
	_trash_count = maxi(0, count)
	_refresh_visuals()


func _on_station_changed(station_name: String) -> void:
	_at_table = station_name == "table"
	if _click_area != null:
		_click_area.input_ray_pickable = _at_table
	if not _at_table and _hovered:
		_on_area_mouse_exited()
	if not _at_table and _claim_remaining > 0:
		_stop_claim()
	else:
		_refresh_visuals()


func _on_upgrade_state_changed(item_id: String, value: int) -> void:
	if item_id != Catalog.ID_PITY_BOWL_UPGRADE:
		return
	_apply_upgrade_level(value)
	_refresh_visuals()


func _on_game_mode_changed(mode_id: String) -> void:
	_apply_license_theme(mode_id)
	_stop_claim()


func _apply_upgrade_level(level: int) -> void:
	_upgrade_level = clampi(level, 0, 2)
	var spec: Dictionary = Catalog.get_pity_bowl_spec(_upgrade_level)
	tickets_per_rebate = int(spec.get("tickets_required", 40))
	rebate_amount = int(spec.get("rebate_amount", 10))
	GameState.pity_tickets_required = maxi(1, tickets_per_rebate)
	if _upgrade_ring_lv1 != null:
		_upgrade_ring_lv1.visible = _upgrade_level >= 1
	if _upgrade_ring_lv2 != null:
		_upgrade_ring_lv2.visible = _upgrade_level >= 2
	if _upgrade_brass_mat != null:
		_upgrade_brass_mat.emission_energy_multiplier = 0.0 if _upgrade_level == 0 else (0.32 if _upgrade_level == 1 else 0.58)


func _on_game_reset() -> void:
	_apply_license_theme(GameState.active_game_mode)
	_apply_upgrade_level(0)
	_trash_count = GameState.trash_count
	_at_table = GameState.current_station == "table"
	_flash_boost = 0.0
	if _click_area != null:
		_click_area.input_ray_pickable = _at_table
	if _hovered:
		_hovered = false
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	_stop_claim()


func _refresh_visuals() -> void:
	if _status_label == null:
		return

	var threshold: int = maxi(1, tickets_per_rebate)
	var per_batch_cash: int = maxi(1, rebate_amount)
	var ready: bool = _trash_count >= threshold

	# 将桌面提示移到碗沿上方，避开满额时的发光区域。
	_status_label.offset.y = 0.105 / _status_label.pixel_size if _at_table else 0.0
	var is_slot_mode: bool = GameState.active_game_mode == GameModeRegistry.MODE_SLOT_MACHINE
	var is_table_game: bool = GameState.active_game_mode == GameModeRegistry.MODE_TABLE_GAME
	var is_points_mode: bool = is_slot_mode or is_table_game
	if ready:
		var batches: int = _trash_count / threshold
		var consume_count: int = batches * threshold
		var payout: int = batches * per_batch_cash
		if not _at_table:
			_status_label.text = "可回收 $%d" % payout
		elif batches == 1:
			_status_label.text = "点击换 $%d" % payout
		else:
			_status_label.text = (
				"点击换 $%d\n(%d点)" % [payout, consume_count]
				if is_points_mode
				else "点击换 $%d\n(%d张)" % [payout, consume_count]
			)
		_status_label.modulate = Color.WHITE if _hovered else COLOR_LABEL_READY
		_status_label.outline_modulate = Color("#071a10")
	elif _trash_count > 0:
		_status_label.text = "%s %d/%d" % ["保底积分" if is_points_mode else "废票", _trash_count, threshold]
		if is_table_game and _at_table:
			_status_label.text += "\n$25=4  $50=8  $100=15"
		elif is_slot_mode and _at_table:
			_status_label.text += "\n$5=1  $10=2  $25=4"
		_status_label.modulate = Color.WHITE if _hovered else COLOR_LABEL_PROGRESS
		_status_label.outline_modulate = Color("#160e05")
		_status_label.position = LABEL_BASE_POS
	else:
		_status_label.text = "%s 0/%d" % ["保底积分" if is_points_mode else "回收碗", threshold]
		if is_points_mode and _at_table:
			_status_label.text += "\n未中奖时累积积分"
		_status_label.modulate = COLOR_LABEL_PROGRESS if _hovered else COLOR_LABEL_IDLE
		_status_label.outline_modulate = Color("#120c06")
		_status_label.position = LABEL_BASE_POS

	var progress: float = clampf(float(_trash_count) / float(threshold), 0.0, 1.0)
	var lit_coins: int = 0
	if _upgrade_level >= 1 or _trash_count > 0:
		lit_coins = clampi(ceili(progress * float(_bowl_coins.size())) + (_upgrade_level if progress > 0.0 else 0), 0, _bowl_coins.size())
		if _upgrade_level >= 1 and lit_coins < _upgrade_level + 1:
			lit_coins = mini(_bowl_coins.size(), _upgrade_level + 1)
	for ci: int in range(_bowl_coins.size()):
		if _bowl_coins[ci] != null:
			_bowl_coins[ci].visible = _claim_remaining > 0 or ci < lit_coins
	var hover_boost: float = 0.55 if _hovered else 0.0
	if ready:
		_glow_ring_mat.albedo_color = COLOR_READY_EMERALD
		_glow_ring_mat.emission = COLOR_READY_EMERALD
		_glow_ring_mat.emission_energy_multiplier = 1.65 + hover_boost + _flash_boost
		_inner_disc_mat.emission = COLOR_READY_EMERALD
		_inner_disc_mat.emission_energy_multiplier = 0.18 + hover_boost * 0.14 + _flash_boost * 0.25
		if _ready_halo != null:
			_ready_halo.visible = true
	else:
		var ring_color: Color = COLOR_DIM_GOLD.lerp(COLOR_WARM_GOLD, progress)
		_glow_ring_mat.albedo_color = ring_color
		_glow_ring_mat.emission = ring_color
		_glow_ring_mat.emission_energy_multiplier = (0.24 + progress * 0.52) + hover_boost + _flash_boost
		_inner_disc_mat.emission = ring_color
		_inner_disc_mat.emission_energy_multiplier = (0.01 + progress * 0.05) + hover_boost * 0.08 + _flash_boost * 0.18
		if _ready_halo != null:
			_ready_halo.visible = false


func _build_bowl_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var geo: Geometry = Geometry.new()

	# 主体碗身（多阶精致车削轮廓：底足圈 + 柔弧外壁 + 阶梯肩沿 + 深凹内弧壁；随 3 张执照桌切换材质）。
	_body_mesh = MeshInstance3D.new()
	_body_mesh.name = "SteelBody"
	_body_mesh.mesh = geo.lathe(PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(0.062, 0.0),
		Vector2(0.065, 0.0018),
		Vector2(0.071, 0.0022),
		Vector2(0.081, 0.0075),
		Vector2(0.090, 0.0175),
		Vector2(0.0945, 0.0255),
		Vector2(0.091, 0.0295),
		Vector2(0.085, 0.0265),
		Vector2(0.079, 0.0195),
		Vector2(0.0725, 0.0130),
		Vector2(0.066, 0.0096),
		Vector2(0.0, 0.0092),
	]), 64)
	_body_mesh.material_override = _steel_mat
	_visual_root.add_child(_body_mesh)

	# 双层阶梯金属滚边外沿（捕捉两道细腻环状高光；随 3 张执照桌切换古铜 / 拉丝香槟金 / 拉丝鎏金）。
	_rim_mesh = MeshInstance3D.new()
	_rim_mesh.name = "BrassRim"
	_rim_mesh.mesh = geo.lathe(PackedVector2Array([
		Vector2(0.0935, 0.0225),
		Vector2(0.0968, 0.0250),
		Vector2(0.0968, 0.0285),
		Vector2(0.0948, 0.0315),
		Vector2(0.0915, 0.0332),
		Vector2(0.0888, 0.0328),
		Vector2(0.0875, 0.0308),
		Vector2(0.0855, 0.0292),
		Vector2(0.0846, 0.0255),
	]), 64)
	_rim_mesh.material_override = _brass_mat
	_visual_root.add_child(_rim_mesh)

	# 碗底丝绒边沿内嵌细金属压圈（勾勒深凹绒底边界，彻底打破空碗单调感）。
	_inner_accent_mesh = MeshInstance3D.new()
	_inner_accent_mesh.name = "InnerVelvetTrim"
	_inner_accent_mesh.mesh = geo.lathe(PackedVector2Array([
		Vector2(0.0618, 0.0098),
		Vector2(0.0626, 0.0114),
		Vector2(0.0650, 0.0116),
		Vector2(0.0662, 0.0102),
		Vector2(0.0618, 0.0098),
	]), 64)
	_inner_accent_mesh.material_override = _brass_mat
	_visual_root.add_child(_inner_accent_mesh)

	var props: Props = Props.new()
	props.build_bowl_chasing(_visual_root, false)
	_upgrade_ring_lv1 = props.build_rim(_visual_root, _upgrade_brass_mat)
	_crown_glow = _upgrade_brass_mat.duplicate() as StandardMaterial3D
	_crown_glow.albedo_color = COLOR_READY_EMERALD
	_crown_glow.emission = COLOR_READY_EMERALD
	_upgrade_ring_lv2 = props.build_crown(_visual_root, _crown_glow)

	# 碗口内侧发光状态指示环（未满暗金微光，满批脉冲金绿光晕）。
	var ring_mesh: MeshInstance3D = MeshInstance3D.new()
	ring_mesh.name = "GlowIndicatorRing"
	ring_mesh.mesh = geo.lathe(PackedVector2Array([
		Vector2(0.0785, 0.0222),
		Vector2(0.0845, 0.0256),
		Vector2(0.0850, 0.0282),
		Vector2(0.0812, 0.0288),
		Vector2(0.0778, 0.0250),
		Vector2(0.0785, 0.0222),
	]), 64)
	ring_mesh.material_override = _glow_ring_mat
	_visual_root.add_child(ring_mesh)

	# 碗底带径向凹陷阴影（AO）的哑光丝绒圆盘（使用 rounded_disc 保证居中 [0,1] UV，消除平涂纯色圆片感）。
	_inner_disc_mesh = MeshInstance3D.new()
	_inner_disc_mesh.name = "InnerGlowDisc"
	_inner_disc_mesh.mesh = geo.rounded_disc(Vector2.ONE * 0.125, 0.0625, 24)
	_inner_disc_mesh.rotation.x = -PI * 0.5
	_inner_disc_mesh.material_override = _inner_disc_mat
	_inner_disc_mesh.position = Vector3(0.0, 0.01045, 0.0)
	_visual_root.add_child(_inner_disc_mesh)

	# 兼容渲染器无全屏辉光时，用水平柔和加色渐变光晕凸显满批可兑换状态。
	_ready_halo = MeshInstance3D.new()
	_ready_halo.name = "ReadyHalo"
	var halo_plane: PlaneMesh = PlaneMesh.new()
	halo_plane.size = Vector2(0.164, 0.164)
	_ready_halo.mesh = halo_plane
	_ready_halo.material_override = _halo_mat
	_ready_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ready_halo.position = Vector3(0.0, 0.032, 0.0)
	_ready_halo.visible = false
	_visual_root.add_child(_ready_halo)

	# 碗内随废票/积分累计逐枚自然散落与微微叠压的 6 枚立体倒角压纹金币（质心 y=0 对称车削 + 双面星芒压纹）
	_bowl_coin_mat = _coin_mat.duplicate() as StandardMaterial3D
	var inner_coin_mesh: Mesh = geo.lathe(PackedVector2Array([
		Vector2(0.0, -0.0012),
		Vector2(0.0098, -0.0012),
		Vector2(0.0102, -0.00155),
		Vector2(0.0112, -0.00155),
		Vector2(0.0118, -0.00105),
		Vector2(0.0118, 0.00105),
		Vector2(0.0112, 0.00155),
		Vector2(0.0102, 0.00155),
		Vector2(0.0098, 0.0012),
		Vector2(0.0, 0.0012),
	]), 32)
	var coin_face_mesh: Mesh = geo.rounded_disc(Vector2.ONE * 0.0204, 0.0102, 16)
	_bowl_coins.clear()
	for ci: int in range(COIN_LAYOUT.size()):
		var cmi: MeshInstance3D = MeshInstance3D.new()
		cmi.name = "BowlCoin_%d" % ci
		cmi.mesh = inner_coin_mesh
		cmi.material_override = _bowl_coin_mat
		for face_side: int in [-1, 1]:
			var face: MeshInstance3D = MeshInstance3D.new()
			face.name = "TopRelief" if face_side > 0 else "BottomRelief"
			face.mesh = coin_face_mesh
			face.rotation.x = -face_side * PI * 0.5
			face.position.y = face_side * 0.00128
			face.material_override = _coin_relief_mat
			face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cmi.add_child(face)
		var spec: Dictionary = COIN_LAYOUT[ci]
		var cpos: Vector3 = spec["pos"] as Vector3
		var crot: Vector3 = spec["rot"] as Vector3
		cmi.position = cpos
		cmi.rotation = crot
		cmi.set_meta("rest_pos", cpos)
		cmi.set_meta("rest_rot", crot)
		cmi.visible = false
		_visual_root.add_child(cmi)
		_bowl_coins.append(cmi)

	# 兑换返现爆发时的金色硬币/光粒喷泉与扩圈金环脉冲（Lv2 层次更丰满）
	_claim_rig = props.build_claim(_visual_root)
	_fountain = _claim_rig.get_node(^"Fountain") as Node3D
	_claim_rings = _claim_rig.get_node(^"ClaimRings") as Node3D
	_sample_fountain(0)

	# 小范围点光源，照亮碗口与周边胡桃木桌面。
	_bowl_light = OmniLight3D.new()
	_bowl_light.name = "BowlGlowLight"
	_bowl_light.position = Vector3(0.0, 0.095, 0.0)
	_bowl_light.light_color = COLOR_DIM_GOLD
	_bowl_light.light_energy = 0.0
	_bowl_light.visible = false
	_bowl_light.omni_range = 0.44
	_bowl_light.shadow_enabled = false
	add_child(_bowl_light)

	# 世界内 3D 进度与兑换标识。
	_status_label = Label3D.new()
	_status_label.name = "StatusLabel"
	_status_label.font = _font
	_status_label.font_size = 88
	_status_label.pixel_size = 0.026 / float(_status_label.font_size)
	_status_label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_status_label.position = LABEL_BASE_POS
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.modulate = COLOR_LABEL_IDLE
	_status_label.outline_size = 11
	_status_label.outline_modulate = Color("#120c06")
	_status_label.text = "回收碗 0/%d" % maxi(1, tickets_per_rebate)
	add_child(_status_label)


func _build_click_area() -> void:
	_click_area = Area3D.new()
	_click_area.name = "BowlClickArea"
	_click_area.position = Vector3(0.0, 0.038, 0.0)
	_click_area.collision_layer = 1
	_click_area.collision_mask = 0
	_click_area.input_ray_pickable = false

	var shape: CylinderShape3D = CylinderShape3D.new()
	shape.radius = 0.115
	shape.height = 0.096
	var cs: CollisionShape3D = CollisionShape3D.new()
	cs.shape = shape
	_click_area.add_child(cs)
	add_child(_click_area)

	_click_area.mouse_entered.connect(_on_area_mouse_entered)
	_click_area.mouse_exited.connect(_on_area_mouse_exited)
	_click_area.input_event.connect(_on_area_input_event)


func _on_area_mouse_entered() -> void:
	if not _at_table:
		return
	_hovered = true
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	_tween_bowl_scale(Vector3(1.0, 1.045, 1.0), 0.12)
	_refresh_visuals()


func _on_area_mouse_exited() -> void:
	_hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	_tween_bowl_scale(Vector3.ONE, 0.14)
	_refresh_visuals()


func _on_area_input_event(
	_camera: Node,
	event: InputEvent,
	_position: Vector3,
	_normal: Vector3,
	_shape_idx: int
) -> void:
	if not _at_table:
		return
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse == null or not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	get_viewport().set_input_as_handled()
	try_claim_rebate()


# Animate height only. The outer rim must stay at x >= 0.643 - 0.097 even on overshoot.
func _tween_bowl_scale(target: Vector3, duration: float) -> void:
	if _visual_root == null or DisplayServer.get_name() == "headless":
		return
	if _scale_tween != null and _scale_tween.is_valid():
		_scale_tween.kill()
	_scale_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_scale_tween.tween_property(_visual_root, "scale", target, duration)


func _play_nudge_feedback() -> void:
	if _visual_root == null or DisplayServer.get_name() == "headless":
		return
	if _scale_tween != null and _scale_tween.is_valid():
		_scale_tween.kill()
	var rest_scale: Vector3 = Vector3(1.0, 1.045, 1.0) if _hovered else Vector3.ONE
	_scale_tween = create_tween()
	_scale_tween.tween_property(_visual_root, "scale", Vector3(1.0, 0.94, 1.0), 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_scale_tween.tween_property(_visual_root, "scale", rest_scale, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _play_claim_fx(_payout: int, batches: int) -> void:
	_stop_claim()
	_claim_pairs = clampi(1 + batches + _upgrade_level, 2, _fountain.get_child_count() >> 1)
	_claim_remaining = 0.75
	_bowl_light.visible = true
	_sample_claim(0)


func _sample_fountain(p: float) -> void:
	# Keep flying note/coin fountain hidden; retain restrained soft expanding claim rings + real bowl coins flipping.
	_fountain.visible = false
	for i: int in range(_fountain.get_child_count()):
		var particle: Node3D = _fountain.get_child(i) as Node3D
		if particle.visible:
			particle.visible = false
		particle.transform = Transform3D.IDENTITY
	_claim_rings.visible = _claim_pairs > 0 and p > 0.34 and p < 0.90
	for i: int in range(2):
		var ring: MeshInstance3D = _claim_rings.get_child(i) as MeshInstance3D
		var u: float = clampf((p - 0.34 - i * 0.09) / 0.44, 0, 1)
		ring.visible = _claim_pairs > 0 and u > 0 and u < 1
		var mat: StandardMaterial3D = ring.material_override as StandardMaterial3D
		if not ring.visible:
			ring.transform = Transform3D.IDENTITY
			mat.albedo_color.a = 0
			continue
		ring.rotation.x = -PI / 2
		ring.position.y = 55 + 12 * u + i * 5
		ring.scale = Vector3.ONE * (0.2 + 0.8 * (1 - pow(1 - u, 2)))
		mat.albedo_color.a = (smoothstep(0, 0.1, u) - smoothstep(0.36, 1, u)) * 0.78


func _sample_claim(p: float) -> void:
	Props.swirl(_claim_rig, p, false)
	_sample_fountain(p)
	var spin: float = smoothstep(0.1, 0.68, p)
	_upgrade_ring_lv1.rotation.y = TAU * spin
	_upgrade_ring_lv2.rotation.y = -TAU * spin
	_flash_boost = 1.9 * (smoothstep(0.09, 0.39, p) - smoothstep(0.51, 1, p))
	_bowl_light.light_color = COLOR_READY_GOLD.lerp(COLOR_READY_EMERALD, p)
	_bowl_light.light_energy = 0.16 * (1.0 - p) + _flash_boost * 0.5
	_status_label.visible = false
	for i: int in range(_bowl_coins.size()):
		var coin: MeshInstance3D = _bowl_coins[i]
		var u: float = clampf((p - 0.37 - 0.03 * i) / 0.45, 0, 1)
		var base_pos: Vector3 = coin.get_meta("rest_pos") as Vector3
		var base_rot: Vector3 = coin.get_meta("rest_rot", Vector3.ZERO) as Vector3
		coin.visible = true
		coin.position.y = base_pos.y + (0.072 + 0.009 * (i % 3)) * 4 * u * (1 - u)
		coin.rotation = Vector3(base_rot.x + TAU * smoothstep(0.11, 0.89, u), base_rot.y, base_rot.z)


func _stop_claim() -> void:
	_claim_remaining = 0
	_bowl_light.visible = false
	_bowl_light.light_energy = 0.0
	_claim_pairs = 0
	_sample_fountain(0)
	_flash_boost = 0
	if _scale_tween != null and _scale_tween.is_valid():
		_scale_tween.kill()
	_visual_root.scale = Vector3.ONE
	_upgrade_ring_lv1.rotation.y = 0
	_upgrade_ring_lv2.rotation.y = 0
	_status_label.visible = true
	Props.swirl(_claim_rig, 0, false)
	for coin: MeshInstance3D in _bowl_coins:
		coin.position = coin.get_meta("rest_pos") as Vector3
		coin.rotation = coin.get_meta("rest_rot", Vector3.ZERO) as Vector3
	_refresh_visuals()
	_update_glow(is_ready_to_claim())


func _init_resources() -> void:
	var font_names: PackedStringArray = PackedStringArray([
		"Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Segoe UI", "Arial"
	])
	_font = SystemFont.new()
	_font.font_names = font_names
	_font.font_weight = 800
	_font.generate_mipmaps = true

	var surfaces: Surfaces = Surfaces.new()
	if _steel_mat == null:
		_steel_mat = StandardMaterial3D.new()
		_steel_mat.albedo_color = Color("454760")
		_steel_mat.roughness = 0.36
		_steel_mat.metallic = 0.45
		surfaces.apply(_steel_mat, &"brushed", 0.13)
	if _brass_mat == null:
		_brass_mat = StandardMaterial3D.new()
		_brass_mat.albedo_color = Color("d89950")
		_brass_mat.roughness = 0.38
		_brass_mat.metallic = 0.48
		surfaces.apply(_brass_mat, &"brushed", 0.10)

	# 3 张执照桌递进材质体系（彻底消除旧版蓝钢内壁车削纹理拉伸）：
	# ① 撕撕乐 = 胡桃木碗身 + 做旧古铜边 + 深青绒底
	# ② 老虎机 = 温润大理石釉壁 + 拉丝香槟金边 + 暗酒红绒底
	# ③ 黑市21点 = 黑曜石高光烤漆 + 拉丝鎏金边 + 深翡翠绒底
	var pt_body: StandardMaterial3D = StandardMaterial3D.new()
	pt_body.albedo_color = Color("#633925")
	pt_body.roughness = 0.44
	pt_body.metallic = 0.04
	pt_body.metallic_specular = 0.32
	surfaces.apply(pt_body, &"walnut", 0.12)
	pt_body.uv1_scale = Vector3(2.0, 1.0, 1.0)
	var pt_rim: StandardMaterial3D = StandardMaterial3D.new()
	pt_rim.albedo_color = Color("#b88246")
	pt_rim.roughness = 0.36
	pt_rim.metallic = 0.70
	surfaces.apply(pt_rim, &"slot_brass_fine", 0.07)

	var slot_body: StandardMaterial3D = StandardMaterial3D.new()
	slot_body.albedo_color = Color("#e6dad0")
	slot_body.roughness = 0.24
	slot_body.metallic = 0.04
	slot_body.clearcoat_enabled = true
	slot_body.clearcoat = 0.42
	slot_body.clearcoat_roughness = 0.18
	surfaces.apply(slot_body, &"marble_glaze", 0.08)
	slot_body.uv1_scale = Vector3(2.0, 1.0, 1.0)
	var slot_rim: StandardMaterial3D = StandardMaterial3D.new()
	slot_rim.albedo_color = Color("#e6ca8a")
	slot_rim.roughness = 0.26
	slot_rim.metallic = 0.80
	surfaces.apply(slot_rim, &"slot_brass_fine", 0.06)

	var bj_body: StandardMaterial3D = StandardMaterial3D.new()
	bj_body.albedo_color = Color("#111319")
	bj_body.roughness = 0.14
	bj_body.metallic = 0.18
	bj_body.metallic_specular = 0.65
	bj_body.clearcoat_enabled = true
	bj_body.clearcoat = 0.78
	bj_body.clearcoat_roughness = 0.08
	var bj_rim: StandardMaterial3D = StandardMaterial3D.new()
	bj_rim.albedo_color = Color("#e5ba54")
	bj_rim.roughness = 0.25
	bj_rim.metallic = 0.84
	surfaces.apply(bj_rim, &"slot_brass_fine", 0.06)

	_theme_mats = {
		GameModeRegistry.MODE_PULL_TAB: {
			"body": pt_body,
			"rim": pt_rim,
			"velvet": Color("#154454"),
		},
		GameModeRegistry.MODE_SLOT_MACHINE: {
			"body": slot_body,
			"rim": slot_rim,
			"velvet": Color("#561425"),
		},
		GameModeRegistry.MODE_TABLE_GAME: {
			"body": bj_body,
			"rim": bj_rim,
			"velvet": Color("#0e432e"),
		},
	}

	_glow_ring_mat = StandardMaterial3D.new()
	_glow_ring_mat.albedo_color = COLOR_DIM_GOLD
	_glow_ring_mat.roughness = 0.28
	_glow_ring_mat.metallic = 0.42
	_glow_ring_mat.emission_enabled = true
	_glow_ring_mat.emission = COLOR_DIM_GOLD
	_glow_ring_mat.emission_energy_multiplier = 0.24

	_inner_disc_mat = StandardMaterial3D.new()
	_inner_disc_mat.albedo_color = Color("#154454")
	_inner_disc_mat.roughness = 0.96
	_inner_disc_mat.metallic = 0.0
	_inner_disc_mat.metallic_specular = 0.08
	surfaces.apply(_inner_disc_mat, &"velvet_pad", 0.26)
	_inner_disc_mat.emission_enabled = true
	_inner_disc_mat.emission = COLOR_DIM_GOLD
	_inner_disc_mat.emission_energy_multiplier = 0.01

	var gradient: Gradient = Gradient.new()
	gradient.colors = PackedColorArray([Color(COLOR_READY_EMERALD, 0.48), Color(COLOR_READY_GOLD, 0.16), Color(COLOR_READY_GOLD, 0.0)])
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	var halo_tex: GradientTexture2D = GradientTexture2D.new()
	halo_tex.gradient = gradient
	halo_tex.fill = GradientTexture2D.FILL_RADIAL
	halo_tex.fill_from = Vector2(0.5, 0.5)
	halo_tex.fill_to = Vector2(1.0, 0.5)
	_halo_mat = StandardMaterial3D.new()
	_halo_mat.albedo_texture = halo_tex
	_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_halo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_coin_mat = StandardMaterial3D.new()
	_coin_mat.albedo_color = Color("#efc44c")
	_coin_mat.metallic = 0.88
	_coin_mat.roughness = 0.22
	surfaces.apply(_coin_mat, &"slot_brass_fine", 0.09)
	_coin_mat.emission_enabled = true
	_coin_mat.emission = Color("#f5bf38")
	_coin_mat.emission_energy_multiplier = 0.14

	_coin_relief_mat = StandardMaterial3D.new()
	_coin_relief_mat.albedo_color = Color("#f5cc58")
	_coin_relief_mat.metallic = 0.90
	_coin_relief_mat.roughness = 0.26
	surfaces.apply(_coin_relief_mat, &"coin_relief", 0.55)
	_coin_relief_mat.emission_enabled = true
	_coin_relief_mat.emission = Color("#f5bf38")
	_coin_relief_mat.emission_energy_multiplier = 0.10

	_upgrade_brass_mat = StandardMaterial3D.new()
	_upgrade_brass_mat.albedo_color = Color("#ffca58")
	_upgrade_brass_mat.metallic = 0.84
	_upgrade_brass_mat.roughness = 0.20
	_upgrade_brass_mat.emission_enabled = true
	_upgrade_brass_mat.emission = Color("#ffbe3b")
	_upgrade_brass_mat.emission_energy_multiplier = 0.0


func _apply_license_theme(mode_id: String) -> void:
	if _theme_mats.is_empty():
		return
	var spec: Dictionary = _theme_mats.get(mode_id, _theme_mats.get(GameModeRegistry.MODE_PULL_TAB, {})) as Dictionary
	if spec.is_empty():
		return
	if _body_mesh != null:
		_body_mesh.material_override = spec["body"] as StandardMaterial3D
	if _rim_mesh != null:
		_rim_mesh.material_override = spec["rim"] as StandardMaterial3D
	if _inner_accent_mesh != null:
		_inner_accent_mesh.material_override = spec["rim"] as StandardMaterial3D
	if _inner_disc_mat != null:
		_inner_disc_mat.albedo_color = spec["velvet"] as Color


func _add_camera_trauma(amount: float) -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var cam: Camera3D = vp.get_camera_3d()
	if cam is StationCamera:
		(cam as StationCamera).add_trauma(amount)
