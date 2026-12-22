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
const LABEL_BASE_POS: Vector3 = Vector3(0.0, 0.094, 0.026)
const SUCTION_MOUTH_OFFSET: Vector3 = Vector3(0.0, 0.026, 0.0)
const BILL_SIZE: Vector3 = Vector3(0.112, 0.0020, 0.052)

const COLOR_DIM_GOLD: Color = Color("#8f6f36")
const COLOR_WARM_GOLD: Color = Color("#ffb83f")
const COLOR_READY_GOLD: Color = Color("#ffe066")
const COLOR_READY_EMERALD: Color = Color("#5dff9e")
const COLOR_LABEL_IDLE: Color = Color(0.84, 0.75, 0.58, 0.65)
const COLOR_LABEL_PROGRESS: Color = Color("#ffd57a")
const COLOR_LABEL_READY: Color = Color("#8affad")
const COLOR_BILL_GREEN: Color = Color("#39a955")
const COLOR_BILL_DARK: Color = Color("#17562a")
const COLOR_BILL_BAND: Color = Color("#f0c84b")

@export var tickets_per_rebate: int = 40
@export var rebate_amount: int = 10

var _steel_mat: StandardMaterial3D
var _brass_mat: StandardMaterial3D
var _glow_ring_mat: StandardMaterial3D
var _inner_disc_mat: StandardMaterial3D
var _halo_mat: StandardMaterial3D
var _bill_mat: StandardMaterial3D
var _bill_ink_mat: StandardMaterial3D
var _bill_strap_mat: StandardMaterial3D
var _coin_mat: StandardMaterial3D

var _bill_mesh: BoxMesh
var _bill_frame_mesh: BoxMesh
var _bill_strap_mesh: BoxMesh
var _coin_mesh: CylinderMesh
var _font: SystemFont

var _visual_root: Node3D
var _fx_root: Node3D
var _ready_halo: MeshInstance3D
var _bowl_light: OmniLight3D
var _status_label: Label3D
var _click_area: Area3D
var _upgrade_ring_lv1: Node3D
var _upgrade_ring_lv2: Node3D
var _crown_glow: StandardMaterial3D
var _upgrade_brass_mat: StandardMaterial3D
var _upgrade_level: int = 0

var _scale_tween: Tween
var _flash_tween: Tween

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


func _process(delta: float) -> void:
	var ready: bool = is_ready_to_claim()
	if _upgrade_level < 2 and not ready and not _hovered and _flash_boost <= 0.001:
		return

	_pulse_time += delta
	var wave: float = 0.5 + 0.5 * sin(_pulse_time * 4.4)
	var hover_boost: float = 0.55 if _hovered else 0.0

	if _upgrade_level == 2:
		_crown_glow.emission_energy_multiplier = 0.65 + wave * 0.9 + hover_boost + _flash_boost
	if ready:
		var pulse_color: Color = COLOR_READY_GOLD.lerp(COLOR_READY_EMERALD, wave)
		_glow_ring_mat.albedo_color = pulse_color
		_glow_ring_mat.emission = pulse_color
		_glow_ring_mat.emission_energy_multiplier = 1.45 + wave * 0.85 + hover_boost + _flash_boost
		_inner_disc_mat.emission = pulse_color
		_inner_disc_mat.emission_energy_multiplier = 0.36 + wave * 0.28 + hover_boost * 0.25 + _flash_boost * 0.35
		_bowl_light.light_color = pulse_color
		_bowl_light.light_energy = 0.58 + wave * 0.38 + hover_boost * 0.35 + _flash_boost * 0.65
		if _ready_halo != null:
			_ready_halo.visible = true
			var halo_scale: float = 0.96 + wave * 0.14 + (0.08 if _hovered else 0.0)
			_ready_halo.scale = Vector3(halo_scale, 1.0, halo_scale)
		if _status_label != null:
			_status_label.position = LABEL_BASE_POS + Vector3(0.0, 0.0045 * sin(_pulse_time * 3.6), 0.0)
			_status_label.modulate = Color.WHITE if _hovered else COLOR_LABEL_READY.lerp(COLOR_READY_GOLD, wave * 0.45)
	else:
		var progress: float = clampf(float(_trash_count) / float(maxi(1, tickets_per_rebate)), 0.0, 1.0)
		var ring_color: Color = COLOR_DIM_GOLD.lerp(COLOR_WARM_GOLD, progress)
		_glow_ring_mat.albedo_color = ring_color
		_glow_ring_mat.emission = ring_color
		_glow_ring_mat.emission_energy_multiplier = (0.24 + progress * 0.52) + hover_boost + _flash_boost
		_inner_disc_mat.emission = ring_color
		_inner_disc_mat.emission_energy_multiplier = (0.05 + progress * 0.14) + hover_boost * 0.18 + _flash_boost * 0.25
		_bowl_light.light_color = ring_color
		_bowl_light.light_energy = (0.0 if _trash_count <= 0 else (0.12 + progress * 0.18)) + hover_boost * 0.22 + _flash_boost * 0.5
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

	var is_scratch_mode: bool = GameState.active_game_mode == GameModeRegistry.MODE_SCRATCH_OFF
	if current_trash < threshold:
		EventBus.sfx_requested.emit("button_click", 0.90)
		if is_scratch_mode:
			EventBus.toast_requested.emit(
				"废卡点数不足 %d 点（当前 %d/%d；$5=+2/$10=+3/$20=+5），攒满可换 $%d" % [threshold, current_trash, threshold, per_batch_cash],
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

	EventBus.pity_rebate_requested.emit(consume_count, get_suction_target_local_pos())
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
		"废卡回收成功！消耗 %d 点换得 +$%d" % [actual_consumed, payout]
		if is_scratch_mode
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


func _on_upgrade_state_changed(item_id: String, value: int) -> void:
	if item_id != Catalog.ID_PITY_BOWL_UPGRADE:
		return
	_apply_upgrade_level(value)
	_refresh_visuals()


func _on_game_mode_changed(_mode_id: String) -> void:
	_refresh_visuals()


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
	_apply_upgrade_level(0)
	_trash_count = GameState.trash_count
	_at_table = GameState.current_station == "table"
	_flash_boost = 0.0
	if _click_area != null:
		_click_area.input_ray_pickable = _at_table
	if _hovered:
		_hovered = false
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if _scale_tween != null and _scale_tween.is_valid():
		_scale_tween.kill()
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	if _visual_root != null:
		_visual_root.scale = Vector3.ONE
	if _fx_root != null:
		for child: Node in _fx_root.get_children():
			child.queue_free()
	_refresh_visuals()


func _refresh_visuals() -> void:
	if _status_label == null:
		return

	var threshold: int = maxi(1, tickets_per_rebate)
	var per_batch_cash: int = maxi(1, rebate_amount)
	var ready: bool = _trash_count >= threshold

	var is_scratch_mode: bool = GameState.active_game_mode == GameModeRegistry.MODE_SCRATCH_OFF
	if ready:
		var batches: int = _trash_count / threshold
		var consume_count: int = batches * threshold
		var payout: int = batches * per_batch_cash
		if batches == 1:
			_status_label.text = "点击换 $%d" % payout
		else:
			_status_label.text = (
				"点击换 $%d\n(%d点)" % [payout, consume_count]
				if is_scratch_mode
				else "点击换 $%d\n(%d张)" % [payout, consume_count]
			)
		_status_label.modulate = Color.WHITE if _hovered else COLOR_LABEL_READY
		_status_label.outline_modulate = Color("#071a10")
	elif _trash_count > 0:
		_status_label.text = (
			"废卡点数 %d/%d\n$5=2 $10=3 $20=5" % [_trash_count, threshold]
			if is_scratch_mode
			else "废票 %d/%d" % [_trash_count, threshold]
		)
		_status_label.modulate = Color.WHITE if _hovered else COLOR_LABEL_PROGRESS
		_status_label.outline_modulate = Color("#160e05")
		_status_label.position = LABEL_BASE_POS
	else:
		_status_label.text = (
			"废卡点数 0/%d\n$5=2 $10=3 $20=5" % threshold
			if is_scratch_mode
			else "回收碗 0/%d" % threshold
		)
		_status_label.modulate = COLOR_LABEL_PROGRESS if _hovered else COLOR_LABEL_IDLE
		_status_label.outline_modulate = Color("#120c06")
		_status_label.position = LABEL_BASE_POS

	var progress: float = clampf(float(_trash_count) / float(threshold), 0.0, 1.0)
	var hover_boost: float = 0.55 if _hovered else 0.0
	if ready:
		_glow_ring_mat.albedo_color = COLOR_READY_EMERALD
		_glow_ring_mat.emission = COLOR_READY_EMERALD
		_glow_ring_mat.emission_energy_multiplier = 1.65 + hover_boost + _flash_boost
		_inner_disc_mat.emission = COLOR_READY_EMERALD
		_inner_disc_mat.emission_energy_multiplier = 0.42 + hover_boost * 0.25 + _flash_boost * 0.35
		_bowl_light.light_color = COLOR_READY_EMERALD
		_bowl_light.light_energy = 0.72 + hover_boost * 0.35 + _flash_boost * 0.65
		if _ready_halo != null:
			_ready_halo.visible = true
	else:
		var ring_color: Color = COLOR_DIM_GOLD.lerp(COLOR_WARM_GOLD, progress)
		_glow_ring_mat.albedo_color = ring_color
		_glow_ring_mat.emission = ring_color
		_glow_ring_mat.emission_energy_multiplier = (0.24 + progress * 0.52) + hover_boost + _flash_boost
		_inner_disc_mat.emission = ring_color
		_inner_disc_mat.emission_energy_multiplier = (0.05 + progress * 0.14) + hover_boost * 0.18 + _flash_boost * 0.25
		_bowl_light.light_color = ring_color
		_bowl_light.light_energy = (0.0 if _trash_count <= 0 else (0.12 + progress * 0.18)) + hover_boost * 0.22 + _flash_boost * 0.5
		if _ready_halo != null:
			_ready_halo.visible = false


func _build_bowl_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_fx_root = Node3D.new()
	_fx_root.name = "RewardFxRoot"
	add_child(_fx_root)

	var geo: Geometry = Geometry.new()

	# 主体钢碗（保留原桌侧小碟几何轮廓，最左侧位于 x = 0.546，不遮挡绿绒桌垫）。
	var body_mesh: MeshInstance3D = MeshInstance3D.new()
	body_mesh.name = "SteelBody"
	body_mesh.mesh = geo.lathe(PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(0.067, 0.0),
		Vector2(0.078, 0.004),
		Vector2(0.093, 0.022),
		Vector2(0.095, 0.028),
		Vector2(0.090, 0.030),
		Vector2(0.084, 0.025),
		Vector2(0.070, 0.009),
		Vector2(0.0, 0.009),
	]), 48)
	body_mesh.material_override = _steel_mat
	_visual_root.add_child(body_mesh)

	# 精致黄铜包边外沿。
	var rim_mesh: MeshInstance3D = MeshInstance3D.new()
	rim_mesh.name = "BrassRim"
	rim_mesh.mesh = geo.lathe(PackedVector2Array([
		Vector2(0.094, 0.023),
		Vector2(0.097, 0.026),
		Vector2(0.096, 0.031),
		Vector2(0.092, 0.033),
		Vector2(0.087, 0.031),
		Vector2(0.085, 0.025),
	]), 48)
	rim_mesh.material_override = _brass_mat
	_visual_root.add_child(rim_mesh)

	var props: Props = Props.new()
	_upgrade_ring_lv1 = props.build_rim(_visual_root, _upgrade_brass_mat)
	_crown_glow = _upgrade_brass_mat.duplicate() as StandardMaterial3D
	_crown_glow.albedo_color = COLOR_READY_GOLD
	_upgrade_ring_lv2 = props.build_crown(_visual_root, _crown_glow)

	# 碗口内侧发光状态指示环（未满暗金微光，满批脉冲金绿光晕）。
	var ring_mesh: MeshInstance3D = MeshInstance3D.new()
	ring_mesh.name = "GlowIndicatorRing"
	ring_mesh.mesh = geo.lathe(PackedVector2Array([
		Vector2(0.078, 0.022),
		Vector2(0.085, 0.0255),
		Vector2(0.0855, 0.0285),
		Vector2(0.081, 0.0292),
		Vector2(0.0772, 0.0252),
		Vector2(0.078, 0.022),
	]), 48)
	ring_mesh.material_override = _glow_ring_mat
	_visual_root.add_child(ring_mesh)

	# 碗底微光衬盘，呼应碗口指示环的能量充能感。
	var inner_disc: MeshInstance3D = MeshInstance3D.new()
	inner_disc.name = "InnerGlowDisc"
	var disc_cyl: CylinderMesh = CylinderMesh.new()
	disc_cyl.top_radius = 0.062
	disc_cyl.bottom_radius = 0.062
	disc_cyl.height = 0.0014
	disc_cyl.radial_segments = 36
	inner_disc.mesh = disc_cyl
	inner_disc.material_override = _inner_disc_mat
	inner_disc.position = Vector3(0.0, 0.0098, 0.0)
	_visual_root.add_child(inner_disc)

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

	# 小范围点光源，照亮碗口与周边胡桃木桌面。
	_bowl_light = OmniLight3D.new()
	_bowl_light.name = "BowlGlowLight"
	_bowl_light.position = Vector3(0.0, 0.095, 0.0)
	_bowl_light.light_color = COLOR_DIM_GOLD
	_bowl_light.light_energy = 0.0
	_bowl_light.omni_range = 0.44
	_bowl_light.shadow_enabled = false
	add_child(_bowl_light)

	# 世界内 3D 进度与兑换标识。
	_status_label = Label3D.new()
	_status_label.name = "StatusLabel"
	_status_label.font = _font
	_status_label.font_size = 44
	_status_label.pixel_size = 0.00054
	_status_label.position = LABEL_BASE_POS
	_status_label.rotation = Vector3(-0.92, -0.22, 0.0)
	_status_label.modulate = COLOR_LABEL_IDLE
	_status_label.outline_size = 12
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
	if _visual_root == null:
		return
	if _scale_tween != null and _scale_tween.is_valid():
		_scale_tween.kill()
	_scale_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_scale_tween.tween_property(_visual_root, "scale", target, duration)


func _play_nudge_feedback() -> void:
	if _visual_root == null:
		return
	if _scale_tween != null and _scale_tween.is_valid():
		_scale_tween.kill()
	var rest_scale: Vector3 = Vector3(1.0, 1.045, 1.0) if _hovered else Vector3.ONE
	_scale_tween = create_tween()
	_scale_tween.tween_property(_visual_root, "scale", Vector3(1.0, 0.94, 1.0), 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_scale_tween.tween_property(_visual_root, "scale", rest_scale, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _play_claim_fx(payout: int, batches: int) -> void:
	if _visual_root != null:
		if _scale_tween != null and _scale_tween.is_valid():
			_scale_tween.kill()
		var rest_scale: Vector3 = Vector3(1.0, 1.045, 1.0) if _hovered else Vector3.ONE
		_scale_tween = create_tween()
		_scale_tween.tween_property(_visual_root, "scale", Vector3(1.0, 0.88, 1.0), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_scale_tween.tween_property(_visual_root, "scale", Vector3(1.0, 1.09, 1.0), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_scale_tween.tween_property(_visual_root, "scale", rest_scale, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_boost = 1.65
	_flash_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_flash_tween.tween_method(func(v: float) -> void: _flash_boost = v, 1.65, 0.0, 0.45)

	_spawn_floating_payout_label(payout)
	_spawn_reward_bills_and_coins(batches)


func _spawn_floating_payout_label(payout: int) -> void:
	if _fx_root == null:
		return
	var pop: Label3D = Label3D.new()
	pop.name = "PayoutPop"
	pop.font = _font
	pop.font_size = 58
	pop.pixel_size = 0.00068
	pop.position = Vector3(0.0, 0.095, 0.015)
	pop.rotation = Vector3(-0.92, -0.22, 0.0)
	pop.modulate = COLOR_READY_EMERALD
	pop.outline_size = 12
	pop.outline_modulate = Color("#06180e")
	pop.text = "+$%d" % payout
	pop.scale = Vector3.ONE * 0.55
	_fx_root.add_child(pop)

	var tw: Tween = pop.create_tween()
	tw.tween_property(pop, "scale", Vector3.ONE * 1.15, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(pop, "position", Vector3(0.0, 0.21, 0.015), 0.68).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(pop, "modulate:a", 0.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(pop.queue_free)


func _spawn_reward_bills_and_coins(batches: int) -> void:
	if _fx_root == null:
		return
	var pocket_local: Vector3 = _compute_player_pocket_local_pos()
	var bill_count: int = clampi(batches * 2 + 2, 4, 10)
	var coin_count: int = clampi(batches * 3 + 2, 5, 12)

	for i: int in range(bill_count):
		var bill: Node3D = _build_bill_mesh()
		bill.name = "RebateBill_%d" % i
		_fx_root.add_child(bill)

		var start_pos: Vector3 = Vector3(
			randf_range(-0.025, 0.025),
			0.032 + float(i) * 0.004,
			randf_range(-0.025, 0.025)
		)
		var pop_pos: Vector3 = start_pos + Vector3(
			randf_range(-0.055, 0.055),
			0.115 + float(i) * 0.009,
			randf_range(-0.02, 0.055)
		)
		var end_pos: Vector3 = pocket_local + Vector3(
			randf_range(-0.06, 0.06),
			randf_range(-0.03, 0.03),
			randf_range(-0.03, 0.03)
		)

		bill.position = start_pos
		bill.rotation = Vector3(0.0, randf_range(-0.4, 0.4), 0.0)
		bill.scale = Vector3.ONE * 0.35

		var delay: float = 0.06 + float(i) * 0.032
		var tw: Tween = bill.create_tween()
		tw.tween_interval(delay)
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(bill, "position", pop_pos, 0.16)
		tw.parallel().tween_property(bill, "scale", Vector3.ONE * 1.0, 0.16)
		tw.parallel().tween_property(
			bill,
			"rotation",
			Vector3(randf_range(-0.4, 0.4), randf_range(-0.9, 0.9), randf_range(-0.35, 0.35)),
			0.16
		)
		tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.tween_property(bill, "position", end_pos, 0.32)
		tw.parallel().tween_property(
			bill,
			"rotation",
			Vector3(randf_range(0.5, 1.0), randf_range(-1.2, 1.2), randf_range(-0.5, 0.5)),
			0.32
		)
		tw.parallel().tween_property(bill, "scale", Vector3.ONE * 0.52, 0.32)
		tw.tween_callback(bill.queue_free)

	for j: int in range(coin_count):
		var coin: MeshInstance3D = MeshInstance3D.new()
		coin.name = "RebateCoin_%d" % j
		coin.mesh = _coin_mesh
		coin.material_override = _coin_mat
		_fx_root.add_child(coin)

		var angle: float = TAU * float(j) / float(coin_count) + randf_range(-0.2, 0.2)
		var radial: float = randf_range(0.025, 0.065)
		var start_pos: Vector3 = Vector3(cos(angle) * 0.02, 0.034, sin(angle) * 0.02)
		var apex_pos: Vector3 = Vector3(cos(angle) * radial, 0.13 + randf_range(0.01, 0.06), sin(angle) * radial)
		var end_pos: Vector3 = pocket_local + Vector3(randf_range(-0.04, 0.04), randf_range(-0.02, 0.02), 0.0)

		coin.position = start_pos
		coin.rotation = Vector3(randf_range(-0.6, 0.6), randf_range(0.0, TAU), randf_range(-0.6, 0.6))
		coin.scale = Vector3.ONE * 0.4

		var delay: float = 0.04 + float(j) * 0.024
		var tw: Tween = coin.create_tween()
		tw.tween_interval(delay)
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(coin, "position", apex_pos, 0.15)
		tw.parallel().tween_property(coin, "scale", Vector3.ONE, 0.15)
		tw.parallel().tween_property(coin, "rotation", coin.rotation + Vector3(2.8, 3.6, 1.8), 0.15)
		tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(coin, "position", end_pos, 0.28)
		tw.parallel().tween_property(coin, "rotation", coin.rotation + Vector3(6.2, 7.5, 4.0), 0.28)
		tw.parallel().tween_property(coin, "scale", Vector3.ONE * 0.45, 0.28)
		tw.tween_callback(coin.queue_free)


func _compute_player_pocket_local_pos() -> Vector3:
	var vp: Viewport = get_viewport()
	if vp != null:
		var cam: Camera3D = vp.get_camera_3d()
		if cam != null and cam.is_inside_tree():
			var cam_xform: Transform3D = cam.global_transform
			var pocket_world: Vector3 = (
				cam_xform.origin
				- cam_xform.basis.z * 0.38
				- cam_xform.basis.y * 0.24
			)
			return global_transform.affine_inverse() * pocket_world
	return Vector3(-0.35, 0.42, 0.48)


func _build_bill_mesh() -> Node3D:
	var bill: Node3D = Node3D.new()

	var body: MeshInstance3D = MeshInstance3D.new()
	body.mesh = _bill_mesh
	body.material_override = _bill_mat
	bill.add_child(body)

	var frame: MeshInstance3D = MeshInstance3D.new()
	frame.mesh = _bill_frame_mesh
	frame.material_override = _bill_ink_mat
	frame.position = Vector3(0.0, BILL_SIZE.y * 0.5 + 0.00015, 0.0)
	bill.add_child(frame)

	var strap: MeshInstance3D = MeshInstance3D.new()
	strap.mesh = _bill_strap_mesh
	strap.material_override = _bill_strap_mat
	bill.add_child(strap)

	return bill


func _init_resources() -> void:
	var font_names: PackedStringArray = PackedStringArray([
		"Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Segoe UI", "Arial"
	])
	_font = SystemFont.new()
	_font.font_names = font_names
	_font.font_weight = 800

	if _steel_mat == null or _brass_mat == null:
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

	_glow_ring_mat = StandardMaterial3D.new()
	_glow_ring_mat.albedo_color = COLOR_DIM_GOLD
	_glow_ring_mat.roughness = 0.28
	_glow_ring_mat.metallic = 0.42
	_glow_ring_mat.emission_enabled = true
	_glow_ring_mat.emission = COLOR_DIM_GOLD
	_glow_ring_mat.emission_energy_multiplier = 0.24

	_inner_disc_mat = StandardMaterial3D.new()
	_inner_disc_mat.albedo_color = Color("#1c202c")
	_inner_disc_mat.roughness = 0.45
	_inner_disc_mat.metallic = 0.32
	_inner_disc_mat.emission_enabled = true
	_inner_disc_mat.emission = COLOR_DIM_GOLD
	_inner_disc_mat.emission_energy_multiplier = 0.05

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

	_bill_mesh = BoxMesh.new()
	_bill_mesh.size = BILL_SIZE

	_bill_frame_mesh = BoxMesh.new()
	_bill_frame_mesh.size = Vector3(BILL_SIZE.x - 0.014, 0.0004, BILL_SIZE.z - 0.012)

	_bill_strap_mesh = BoxMesh.new()
	_bill_strap_mesh.size = Vector3(0.020, BILL_SIZE.y + 0.0012, BILL_SIZE.z + 0.002)

	_coin_mesh = CylinderMesh.new()
	_coin_mesh.top_radius = 0.013
	_coin_mesh.bottom_radius = 0.013
	_coin_mesh.height = 0.0032
	_coin_mesh.radial_segments = 18

	_bill_mat = StandardMaterial3D.new()
	_bill_mat.albedo_color = COLOR_BILL_GREEN
	_bill_mat.roughness = 0.66
	_bill_mat.emission_enabled = true
	_bill_mat.emission = Color("#48cc68")
	_bill_mat.emission_energy_multiplier = 0.28

	_bill_ink_mat = StandardMaterial3D.new()
	_bill_ink_mat.albedo_color = COLOR_BILL_DARK
	_bill_ink_mat.roughness = 0.76

	_bill_strap_mat = StandardMaterial3D.new()
	_bill_strap_mat.albedo_color = COLOR_BILL_BAND
	_bill_strap_mat.roughness = 0.48
	_bill_strap_mat.emission_enabled = true
	_bill_strap_mat.emission = COLOR_BILL_BAND
	_bill_strap_mat.emission_energy_multiplier = 0.25

	_coin_mat = StandardMaterial3D.new()
	_coin_mat.albedo_color = Color("#ffd54f")
	_coin_mat.metallic = 0.82
	_coin_mat.roughness = 0.22
	_coin_mat.emission_enabled = true
	_coin_mat.emission = Color("#ffcf40")
	_coin_mat.emission_energy_multiplier = 0.45

	_upgrade_brass_mat = StandardMaterial3D.new()
	_upgrade_brass_mat.albedo_color = Color("#ffca58")
	_upgrade_brass_mat.metallic = 0.84
	_upgrade_brass_mat.roughness = 0.20
	_upgrade_brass_mat.emission_enabled = true
	_upgrade_brass_mat.emission = Color("#ffbe3b")
	_upgrade_brass_mat.emission_energy_multiplier = 0.0


func _add_camera_trauma(amount: float) -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var cam: Camera3D = vp.get_camera_3d()
	if cam is StationCamera:
		(cam as StationCamera).add_trauma(amount)
