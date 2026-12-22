extends Node3D
class_name ScratchCard3D

## 3D 高面额刮刮卡交互实体：
## - 使用一次性 SubViewport 烘焙高清底图与金属箔印刷图并立即释放 SubViewport（零内存泄漏）
## - 绑定单张 FORMAT_R8 动态遮罩纹理，拖拽刮涂时仅调用 mask_texture.update(mask_image)
## - 悬停/拖拽显示 3D 黄铜刮卡硬币 + 金属箔碎屑 CPUParticles3D + 节流 foil_scratch 音效
## - 每个逻辑刮区达到 65% 刮除率时自动清空残余银箔，触发匹配金框高亮 / 乘数 3D 弹跳动画 / 音效与信号

signal zone_revealed(zone_index: int, zone_payout: int, is_multiplier: bool, is_near_miss: bool)
signal all_zones_revealed(card_data: ScratchCardData)

const FoilShader: Shader = preload("res://assets/shaders/scratch_foil.gdshader")
const CardPrint = preload("res://scripts/scratch/scratch_card_print.gd")

const CARD_WIDTH: float = 0.114
const CARD_HEIGHT: float = 0.171
const CARD_THICKNESS: float = 0.0024

const MASK_W: int = 256
const MASK_H: int = 384
const BRUSH_RADIUS_PX: int = 16
const ZONE_REVEAL_THRESHOLD: float = 0.65
const SCRATCH_SFX_INTERVAL: float = 0.075

const FONT_NAMES: Array[String] = [
	"Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Segoe UI", "Arial"
]

var card_data: ScratchCardData
var theme_data: ScratchThemes.ScratchThemeData

var _interactive: bool = false
var _is_dragging: bool = false
var _has_prev_uv: bool = false
var _prev_uv: Vector2 = Vector2.ZERO
var _sfx_cooldown: float = 0.0
var _hovering_card: bool = false
var _all_emitted: bool = false
var _quick_sweeping: bool = false

var _base_mat: StandardMaterial3D
var _foil_mat: ShaderMaterial
var _mask_image: Image
var _mask_texture: ImageTexture
var _mask_dirty: bool = false

var _zones: Array[Dictionary] = []
var _zone_total_px: PackedInt32Array = PackedInt32Array()
var _zone_scratched_px: PackedInt32Array = PackedInt32Array()
var _zone_revealed_flags: Array[bool] = []
var _zone_px_rects: Array[Rect2i] = []

var _hit_area: Area3D
var _coin_root: Node3D
var _coin_mesh: Node3D
var _flake_particles: CPUParticles3D
var _fx_overlay_root: Node3D
var _active_bakers: Array[SubViewport] = []
var _font: SystemFont
var _sweep_tween: Tween


func _ready() -> void:
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(FONT_NAMES)
	_font.font_weight = 800


func _exit_tree() -> void:
	_free_bakers()
	if _hovering_card:
		_hovering_card = false
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func setup(data: ScratchCardData, theme: ScratchThemes.ScratchThemeData) -> void:
	card_data = data
	theme_data = theme if theme != null else ScratchThemes.get_by_id(data.theme_id)
	_zones = CardPrint.get_zones_for_theme(theme_data)
	_all_emitted = false
	_quick_sweeping = false

	_init_mask_and_zones()
	_build_card_geometry()
	_build_brass_coin()
	_build_flake_particles()
	_build_hit_area()
	_bake_card_textures()


func set_interactive(enabled: bool) -> void:
	_interactive = enabled
	if _hit_area != null:
		_hit_area.input_ray_pickable = enabled
	if not enabled:
		_is_dragging = false
		_has_prev_uv = false
		_hovering_card = false
		if _coin_root != null:
			_coin_root.visible = false
		if _flake_particles != null:
			_flake_particles.emitting = false


func is_interactive() -> bool:
	return _interactive


func has_unrevealed_zone() -> bool:
	for revealed: bool in _zone_revealed_flags:
		if not revealed:
			return true
	return false


func get_zone_count() -> int:
	return _zones.size()


func get_revealed_zone_count() -> int:
	var c: int = 0
	for revealed: bool in _zone_revealed_flags:
		if revealed:
			c += 1
	return c


func get_zone_coverage(zone_index: int) -> float:
	if zone_index < 0 or zone_index >= _zone_total_px.size():
		return 0.0
	var total: int = _zone_total_px[zone_index]
	if total <= 0:
		return 1.0
	return clampf(float(_zone_scratched_px[zone_index]) / float(total), 0.0, 1.0)


func is_quick_sweeping() -> bool:
	return _quick_sweeping


## 便捷操作 [Space] / [Auto]：一键平滑扫刮下一个未揭晓逻辑刮区。
func quick_scratch_next_zone(time_scale: float = 1.0) -> bool:
	if _quick_sweeping or not has_unrevealed_zone():
		return false
	var next_idx: int = -1
	for i: int in range(_zone_revealed_flags.size()):
		if not _zone_revealed_flags[i]:
			next_idx = i
			break
	if next_idx < 0:
		return false

	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		_reveal_zone(next_idx)
		return true

	_quick_sweeping = true
	var uv_rect: Rect2 = _zones[next_idx].get("uv_rect", Rect2()) as Rect2
	var dur: float = clampf(0.16 * time_scale, 0.06, 0.24)
	if _coin_root != null:
		_coin_root.visible = true

	var prev_sweep_uv: Vector2 = Vector2(uv_rect.position.x + uv_rect.size.x * 0.08, uv_rect.position.y + uv_rect.size.y * 0.5)
	if _sweep_tween != null and _sweep_tween.is_valid():
		_sweep_tween.kill()
	_sweep_tween = create_tween()
	_sweep_tween.tween_method(
		func(t: float) -> void:
			if not is_instance_valid(self):
				return
			var u: float = lerpf(uv_rect.position.x + uv_rect.size.x * 0.06, uv_rect.end.x - uv_rect.size.x * 0.06, t)
			var wave: float = sin(t * PI * 3.0) * uv_rect.size.y * 0.24
			var v: float = clampf(uv_rect.position.y + uv_rect.size.y * 0.5 + wave, uv_rect.position.y, uv_rect.end.y)
			var cur_uv: Vector2 = Vector2(u, v)
			_paint_stroke(prev_sweep_uv, cur_uv, BRUSH_RADIUS_PX + 6)
			_update_coin_at_uv(cur_uv, cur_uv - prev_sweep_uv, true)
			prev_sweep_uv = cur_uv,
		0.0,
		1.0,
		dur
	)
	_sweep_tween.tween_callback(func() -> void:
		if not is_instance_valid(self):
			return
		_quick_sweeping = false
		if not _zone_revealed_flags[next_idx]:
			_reveal_zone(next_idx)
		if _coin_root != null and not _hovering_card:
			_coin_root.visible = false
	)
	return true


## 直接刮开全部区域（用于测试或快速结算）。
func reveal_all_zones_immediate() -> void:
	for i: int in range(_zone_revealed_flags.size()):
		if not _zone_revealed_flags[i]:
			_reveal_zone(i)


## 以 UV 坐标执行一次硬币刮涂（可供实时鼠标交互与自动化测试直接调用）。
func scratch_at_uv(uv: Vector2, radius_px: int = BRUSH_RADIUS_PX) -> int:
	var erased: int = _stamp_circle_uv(uv, radius_px)
	if _mask_dirty and _mask_texture != null:
		_mask_texture.update(_mask_image)
		_mask_dirty = false
	_check_zone_thresholds()
	return erased


func _process(delta: float) -> void:
	if _sfx_cooldown > 0.0:
		_sfx_cooldown = maxf(0.0, _sfx_cooldown - delta)
	if _mask_dirty and _mask_texture != null:
		_mask_texture.update(_mask_image)
		_mask_dirty = false


func _input(event: InputEvent) -> void:
	if not _interactive:
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
		_is_dragging = false
		_has_prev_uv = false


func _init_mask_and_zones() -> void:
	_mask_image = Image.create(MASK_W, MASK_H, false, Image.FORMAT_R8)
	_mask_image.fill(Color(0.0, 0.0, 0.0, 1.0))

	var count: int = _zones.size()
	_zone_total_px.resize(count)
	_zone_scratched_px.resize(count)
	_zone_revealed_flags.clear()
	_zone_px_rects.clear()

	for i: int in range(count):
		var uv_r: Rect2 = _zones[i].get("uv_rect", Rect2()) as Rect2
		var x0: int = clampi(floori(uv_r.position.x * float(MASK_W)), 0, MASK_W - 1)
		var y0: int = clampi(floori(uv_r.position.y * float(MASK_H)), 0, MASK_H - 1)
		var x1: int = clampi(ceili(uv_r.end.x * float(MASK_W)), x0 + 1, MASK_W)
		var y1: int = clampi(ceili(uv_r.end.y * float(MASK_H)), y0 + 1, MASK_H)
		var rect_i: Rect2i = Rect2i(x0, y0, x1 - x0, y1 - y0)
		_zone_px_rects.append(rect_i)
		_zone_total_px[i] = rect_i.size.x * rect_i.size.y
		_zone_scratched_px[i] = 0
		_zone_revealed_flags.append(false)
		_mask_image.fill_rect(rect_i, Color(1.0, 1.0, 1.0, 1.0))

	_mask_texture = ImageTexture.create_from_image(_mask_image)
	_mask_dirty = false


func _build_card_geometry() -> void:
	# 1) 金属镶边厚度卡体
	var core_mat: StandardMaterial3D = StandardMaterial3D.new()
	core_mat.albedo_color = theme_data.accent_color.darkened(0.18)
	core_mat.metallic = 0.72
	core_mat.roughness = 0.28

	var core_mesh: BoxMesh = BoxMesh.new()
	core_mesh.size = Vector3(CARD_WIDTH, CARD_HEIGHT, CARD_THICKNESS)
	var core: MeshInstance3D = MeshInstance3D.new()
	core.name = "CardCore"
	core.mesh = core_mesh
	core.material_override = core_mat
	add_child(core)

	# 2) 卡背豪华暗色漆面
	var back_mat: StandardMaterial3D = StandardMaterial3D.new()
	back_mat.albedo_color = theme_data.primary_color.darkened(0.55)
	back_mat.roughness = 0.65
	back_mat.metallic = 0.22
	var back_quad: QuadMesh = QuadMesh.new()
	back_quad.size = Vector2(CARD_WIDTH - 0.002, CARD_HEIGHT - 0.002)
	var back_face: MeshInstance3D = MeshInstance3D.new()
	back_face.name = "BackFace"
	back_face.mesh = back_quad
	back_face.material_override = back_mat
	back_face.position = Vector3(0.0, 0.0, -CARD_THICKNESS * 0.5 - 0.0002)
	back_face.rotation.y = PI
	add_child(back_face)

	# 3) 正面高清印刷底图
	_base_mat = StandardMaterial3D.new()
	_base_mat.albedo_color = Color.WHITE
	_base_mat.albedo_texture = CardPrint.create_fallback_texture(theme_data, CardPrint.Plate.BASE)
	_base_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_base_mat.roughness = 0.72
	_base_mat.metallic = 0.08
	_base_mat.emission_enabled = true
	_base_mat.emission_texture = _base_mat.albedo_texture
	_base_mat.emission = Color.WHITE
	_base_mat.emission_energy_multiplier = 0.58

	var front_quad: QuadMesh = QuadMesh.new()
	front_quad.size = Vector2(CARD_WIDTH - 0.001, CARD_HEIGHT - 0.001)
	var front_face: MeshInstance3D = MeshInstance3D.new()
	front_face.name = "FrontBaseFace"
	front_face.mesh = front_quad
	front_face.material_override = _base_mat
	front_face.position = Vector3(0.0, 0.0, CARD_THICKNESS * 0.5 + 0.00018)
	add_child(front_face)

	# 4) 金属箔可刮除涂层 Shader 层
	_foil_mat = ShaderMaterial.new()
	_foil_mat.shader = FoilShader
	_foil_mat.set_shader_parameter("foil_texture", CardPrint.create_fallback_texture(theme_data, CardPrint.Plate.FOIL))
	_foil_mat.set_shader_parameter("mask_texture", _mask_texture)
	_foil_mat.set_shader_parameter("foil_tint", Color(0.92, 0.94, 0.98, 1.0) if theme_data.theme_id != ScratchThemes.ID_GOLD_MULTIPLIER else Color(1.0, 0.92, 0.68, 1.0))
	_foil_mat.set_shader_parameter("metallic_strength", 0.85)
	_foil_mat.set_shader_parameter("roughness_base", 0.24)

	var foil_quad: QuadMesh = QuadMesh.new()
	foil_quad.size = Vector2(CARD_WIDTH - 0.001, CARD_HEIGHT - 0.001)
	var foil_layer: MeshInstance3D = MeshInstance3D.new()
	foil_layer.name = "ScratchFoilLayer"
	foil_layer.mesh = foil_quad
	foil_layer.material_override = _foil_mat
	foil_layer.position = Vector3(0.0, 0.0, CARD_THICKNESS * 0.5 + 0.00055)
	foil_layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(foil_layer)

	# 5) 中奖高亮框 & 乘数弹跳 3D 特效容器
	_fx_overlay_root = Node3D.new()
	_fx_overlay_root.name = "ZoneFxOverlay"
	_fx_overlay_root.position = Vector3(0.0, 0.0, CARD_THICKNESS * 0.5 + 0.0012)
	add_child(_fx_overlay_root)


func _build_brass_coin() -> void:
	_coin_root = Node3D.new()
	_coin_root.name = "BrassScratchCoin"
	_coin_root.visible = false
	add_child(_coin_root)

	_coin_mesh = Node3D.new()
	_coin_mesh.name = "CoinBody"
	_coin_root.add_child(_coin_mesh)

	var brass_mat: StandardMaterial3D = StandardMaterial3D.new()
	brass_mat.albedo_color = Color("#e8b84b")
	brass_mat.metallic = 0.88
	brass_mat.roughness = 0.22
	brass_mat.emission_enabled = true
	brass_mat.emission = Color("#ffd566")
	brass_mat.emission_energy_multiplier = 0.24

	var rim_mat: StandardMaterial3D = StandardMaterial3D.new()
	rim_mat.albedo_color = Color("#c48f2a")
	rim_mat.metallic = 0.92
	rim_mat.roughness = 0.30

	var coin_cyl: CylinderMesh = CylinderMesh.new()
	coin_cyl.top_radius = 0.0115
	coin_cyl.bottom_radius = 0.0115
	coin_cyl.height = 0.0022
	coin_cyl.radial_segments = 24
	var body: MeshInstance3D = MeshInstance3D.new()
	body.mesh = coin_cyl
	body.material_override = brass_mat
	body.rotation.x = PI * 0.5
	_coin_mesh.add_child(body)

	var inner_cyl: CylinderMesh = CylinderMesh.new()
	inner_cyl.top_radius = 0.0088
	inner_cyl.bottom_radius = 0.0088
	inner_cyl.height = 0.0025
	inner_cyl.radial_segments = 24
	var inner: MeshInstance3D = MeshInstance3D.new()
	inner.mesh = inner_cyl
	inner.material_override = rim_mat
	inner.rotation.x = PI * 0.5
	_coin_mesh.add_child(inner)

	# 默认微斜握持角，像真用硬币边缘刮涂层
	_coin_mesh.rotation = Vector3(-0.62, 0.24, -0.35)
	_coin_mesh.position = Vector3(0.004, 0.005, 0.009)


func _build_flake_particles() -> void:
	_flake_particles = CPUParticles3D.new()
	_flake_particles.name = "FoilFlakeParticles"
	_flake_particles.amount = 24
	_flake_particles.lifetime = 0.38
	_flake_particles.one_shot = false
	_flake_particles.explosiveness = 0.15
	_flake_particles.local_coords = false
	_flake_particles.emitting = false
	_flake_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var flake_mat: StandardMaterial3D = StandardMaterial3D.new()
	flake_mat.albedo_color = Color.WHITE
	flake_mat.metallic = 0.85
	flake_mat.roughness = 0.25
	flake_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flake_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	flake_mat.vertex_color_use_as_albedo = true
	flake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.0024, 0.0018)
	quad.material = flake_mat
	_flake_particles.mesh = quad

	_flake_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_flake_particles.emission_sphere_radius = 0.004
	_flake_particles.direction = Vector3(0.0, 0.45, 0.88).normalized()
	_flake_particles.spread = 65.0
	_flake_particles.gravity = Vector3(0.0, -1.6, 0.0)
	_flake_particles.initial_velocity_min = 0.12
	_flake_particles.initial_velocity_max = 0.34
	_flake_particles.angular_velocity_min = -420.0
	_flake_particles.angular_velocity_max = 420.0
	_flake_particles.scale_amount_min = 0.65
	_flake_particles.scale_amount_max = 1.25

	var col_grad: Gradient = Gradient.new()
	var foil_c: Color = theme_data.foil_color
	col_grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	col_grad.colors = PackedColorArray([foil_c.lightened(0.25), foil_c, theme_data.accent_color])
	_flake_particles.color_initial_ramp = col_grad

	var fade_grad: Gradient = Gradient.new()
	fade_grad.offsets = PackedFloat32Array([0.0, 0.7, 1.0])
	fade_grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
	_flake_particles.color_ramp = fade_grad

	add_child(_flake_particles)


func _build_hit_area() -> void:
	_hit_area = Area3D.new()
	_hit_area.name = "ScratchHitArea"
	_hit_area.collision_layer = 2
	_hit_area.collision_mask = 0
	_hit_area.input_ray_pickable = false

	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(CARD_WIDTH, CARD_HEIGHT, 0.008)
	var cs: CollisionShape3D = CollisionShape3D.new()
	cs.shape = shape
	_hit_area.add_child(cs)
	add_child(_hit_area)

	_hit_area.mouse_entered.connect(_on_mouse_entered)
	_hit_area.mouse_exited.connect(_on_mouse_exited)
	_hit_area.input_event.connect(_on_area_input_event)


func _on_mouse_entered() -> void:
	if not _interactive:
		return
	_hovering_card = true
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	if _coin_root != null:
		_coin_root.visible = true


func _on_mouse_exited() -> void:
	_hovering_card = false
	_is_dragging = false
	_has_prev_uv = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if _coin_root != null and not _quick_sweeping:
		_coin_root.visible = false
	if _flake_particles != null:
		_flake_particles.emitting = false


func _on_area_input_event(
	_camera: Node,
	event: InputEvent,
	hit_pos: Vector3,
	_normal: Vector3,
	_shape_idx: int
) -> void:
	if not _interactive or _quick_sweeping:
		return
	var local_hit: Vector3 = to_local(hit_pos)
	var uv: Vector2 = _local_to_uv(local_hit)

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_is_dragging = true
				_has_prev_uv = true
				_prev_uv = uv
				var erased: int = _stamp_circle_uv(uv, BRUSH_RADIUS_PX)
				_update_coin_at_uv(uv, Vector2.ZERO, true)
				if erased > 0:
					_trigger_scratch_feedback(local_hit)
				_check_zone_thresholds()
				get_viewport().set_input_as_handled()
			else:
				_is_dragging = false
				_has_prev_uv = false
				if _flake_particles != null:
					_flake_particles.emitting = false
	elif event is InputEventMouseMotion:
		var delta_uv: Vector2 = (uv - _prev_uv) if _has_prev_uv else Vector2.ZERO
		_update_coin_at_uv(uv, delta_uv, _is_dragging)
		if _is_dragging:
			var from_uv: Vector2 = _prev_uv if _has_prev_uv else uv
			var erased: int = _paint_stroke(from_uv, uv, BRUSH_RADIUS_PX)
			_prev_uv = uv
			_has_prev_uv = true
			if erased > 0:
				_trigger_scratch_feedback(local_hit)
			elif _flake_particles != null:
				_flake_particles.emitting = false
			_check_zone_thresholds()
			get_viewport().set_input_as_handled()


func _local_to_uv(local_pos: Vector3) -> Vector2:
	var u: float = clampf((local_pos.x / CARD_WIDTH) + 0.5, 0.0, 1.0)
	var v: float = clampf(0.5 - (local_pos.y / CARD_HEIGHT), 0.0, 1.0)
	return Vector2(u, v)


func _uv_to_local(uv: Vector2, z_offset: float = 0.0) -> Vector3:
	var lx: float = (uv.x - 0.5) * CARD_WIDTH
	var ly: float = (0.5 - uv.y) * CARD_HEIGHT
	return Vector3(lx, ly, CARD_THICKNESS * 0.5 + z_offset)


func _update_coin_at_uv(uv: Vector2, delta_uv: Vector2, pressing: bool) -> void:
	if _coin_root == null:
		return
	_coin_root.visible = true
	var lift: float = 0.0012 if pressing else 0.0055
	_coin_root.position = _uv_to_local(uv, lift)
	if _coin_mesh != null:
		var tilt_x: float = clampf(-0.62 - delta_uv.y * 6.0, -1.0, -0.35)
		var tilt_z: float = clampf(-0.35 - delta_uv.x * 8.0, -0.85, 0.25)
		_coin_mesh.rotation = Vector3(tilt_x, 0.24, tilt_z)


func _trigger_scratch_feedback(local_hit: Vector3) -> void:
	if _flake_particles != null:
		_flake_particles.position = Vector3(local_hit.x, local_hit.y, CARD_THICKNESS * 0.5 + 0.003)
		_flake_particles.emitting = true
	if _sfx_cooldown <= 0.0:
		_sfx_cooldown = SCRATCH_SFX_INTERVAL
		EventBus.sfx_requested.emit("foil_scratch", randf_range(0.92, 1.14))


func _paint_stroke(from_uv: Vector2, to_uv: Vector2, radius_px: int) -> int:
	var dist_px: float = Vector2(
		(to_uv.x - from_uv.x) * float(MASK_W),
		(to_uv.y - from_uv.y) * float(MASK_H)
	).length()
	var step_px: float = maxf(2.0, float(radius_px) * 0.42)
	var steps: int = maxi(1, ceili(dist_px / step_px))
	var total_erased: int = 0
	for s: int in range(1, steps + 1):
		var t: float = float(s) / float(steps)
		var p: Vector2 = from_uv.lerp(to_uv, t)
		total_erased += _stamp_circle_uv(p, radius_px)
	return total_erased


func _stamp_circle_uv(uv: Vector2, radius_px: int) -> int:
	if _mask_image == null:
		return 0
	var cx: int = clampi(roundi(uv.x * float(MASK_W - 1)), 0, MASK_W - 1)
	var cy: int = clampi(roundi(uv.y * float(MASK_H - 1)), 0, MASK_H - 1)
	var r2: int = radius_px * radius_px
	var min_x: int = maxi(0, cx - radius_px)
	var max_x: int = mini(MASK_W - 1, cx + radius_px)
	var min_y: int = maxi(0, cy - radius_px)
	var max_y: int = mini(MASK_H - 1, cy + radius_px)

	# 预筛选与笔刷包围盒相交的未揭晓区域，保证 60fps 零卡顿
	var brush_rect: Rect2i = Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)
	var candidate_zones: Array[int] = []
	for z_idx: int in range(_zone_px_rects.size()):
		if not _zone_revealed_flags[z_idx] and _zone_px_rects[z_idx].intersects(brush_rect):
			candidate_zones.append(z_idx)
	if candidate_zones.is_empty():
		return 0

	var erased: int = 0
	var zero_col: Color = Color(0.0, 0.0, 0.0, 1.0)
	for py: int in range(min_y, max_y + 1):
		var dy: int = py - cy
		var dy2: int = dy * dy
		for px: int in range(min_x, max_x + 1):
			var dx: int = px - cx
			if dx * dx + dy2 > r2:
				continue
			if _mask_image.get_pixel(px, py).r > 0.05:
				_mask_image.set_pixel(px, py, zero_col)
				erased += 1
				for z_idx: int in candidate_zones:
					if _zone_px_rects[z_idx].has_point(Vector2i(px, py)):
						_zone_scratched_px[z_idx] += 1
						break
	if erased > 0:
		_mask_dirty = true
	return erased


func _check_zone_thresholds() -> void:
	for i: int in range(_zone_revealed_flags.size()):
		if _zone_revealed_flags[i]:
			continue
		if get_zone_coverage(i) >= ZONE_REVEAL_THRESHOLD:
			_reveal_zone(i)


func _reveal_zone(zone_index: int) -> void:
	if zone_index < 0 or zone_index >= _zones.size() or _zone_revealed_flags[zone_index]:
		return
	_zone_revealed_flags[zone_index] = true
	_zone_scratched_px[zone_index] = _zone_total_px[zone_index]

	# 清空该区残余银箔像素
	var px_rect: Rect2i = _zone_px_rects[zone_index]
	if _mask_image != null:
		_mask_image.fill_rect(px_rect, Color(0.0, 0.0, 0.0, 1.0))
		_mask_dirty = true
		if _mask_texture != null:
			_mask_texture.update(_mask_image)
			_mask_dirty = false

	var zone: Dictionary = _zones[zone_index]
	var kind: String = str(zone.get("kind", ""))
	var uv_rect: Rect2 = zone.get("uv_rect", Rect2()) as Rect2
	var zone_payout: int = 0
	var is_mult: bool = false
	var is_near: bool = false

	if card_data != null:
		if kind == "winning":
			card_data.winning_numbers_revealed = true
			EventBus.sfx_requested.emit("zone_reveal", randf_range(0.96, 1.04))
		elif kind == "spot":
			var s_idx: int = int(zone.get("spot_index", -1))
			if s_idx >= 0 and s_idx < card_data.player_spots.size():
				var spot: Dictionary = card_data.player_spots[s_idx]
				spot["is_revealed"] = true
				var matched: bool = bool(spot.get("is_match", false))
				is_near = bool(spot.get("is_near_miss", false))
				if matched:
					zone_payout = int(spot.get("prize", 0))
					_spawn_zone_highlight_frame(uv_rect, Color("#ffd54f"), "+$%d" % zone_payout)
					EventBus.sfx_requested.emit("zone_reveal", 1.15)
				else:
					EventBus.sfx_requested.emit("zone_reveal", randf_range(0.90, 0.98))
					if is_near:
						EventBus.sfx_requested.emit("near_miss", randf_range(0.98, 1.04))
		elif kind == "bonus":
			card_data.bonus_revealed = true
			if card_data.bonus_prize > 0:
				zone_payout = card_data.bonus_prize
				_spawn_zone_highlight_frame(uv_rect, Color("#4dffaa"), "BONUS +$%d" % zone_payout)
				EventBus.sfx_requested.emit("multiplier_pop", 1.04)
			else:
				EventBus.sfx_requested.emit("zone_reveal", 0.94)
		elif kind == "multiplier":
			card_data.multiplier_revealed = true
			is_mult = true
			if card_data.multiplier_value > 1:
				_spawn_multiplier_pop(uv_rect, card_data.multiplier_value)
				EventBus.sfx_requested.emit("multiplier_pop", 1.0 + float(card_data.multiplier_value) * 0.025)
			else:
				EventBus.sfx_requested.emit("zone_reveal", 0.96)

	zone_revealed.emit(zone_index, zone_payout, is_mult, is_near)

	if not _all_emitted and not has_unrevealed_zone():
		_all_emitted = true
		if card_data != null:
			card_data.mark_all_revealed()
			card_data.recalculate_total_payout()
		all_zones_revealed.emit(card_data)


func _spawn_zone_highlight_frame(uv_rect: Rect2, tint: Color, caption: String) -> void:
	if _fx_overlay_root == null or DisplayServer.get_name() == "headless":
		return
	var center_uv: Vector2 = uv_rect.get_center()
	var w: float = uv_rect.size.x * CARD_WIDTH
	var h: float = uv_rect.size.y * CARD_HEIGHT
	var holder: Node3D = Node3D.new()
	holder.position = Vector3((center_uv.x - 0.5) * CARD_WIDTH, (0.5 - center_uv.y) * CARD_HEIGHT, 0.0005)
	_fx_overlay_root.add_child(holder)

	var border_mat: StandardMaterial3D = StandardMaterial3D.new()
	border_mat.albedo_color = tint
	border_mat.emission_enabled = true
	border_mat.emission = tint
	border_mat.emission_energy_multiplier = 2.1
	border_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var t: float = 0.0018
	var strips: Array[Array] = [
		[Vector3(0, h * 0.5, 0), Vector3(w + t, t, 0.0008)],
		[Vector3(0, -h * 0.5, 0), Vector3(w + t, t, 0.0008)],
		[Vector3(-w * 0.5, 0, 0), Vector3(t, h + t, 0.0008)],
		[Vector3(w * 0.5, 0, 0), Vector3(t, h + t, 0.0008)],
	]
	for spec: Array in strips:
		var box_m: BoxMesh = BoxMesh.new()
		box_m.size = spec[1] as Vector3
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = box_m
		mi.material_override = border_mat
		mi.position = spec[0] as Vector3
		holder.add_child(mi)

	var pop_lbl: Label3D = Label3D.new()
	pop_lbl.font = _font
	pop_lbl.font_size = 44
	pop_lbl.pixel_size = 0.00024
	pop_lbl.position = Vector3(0.0, 0.0, 0.004)
	pop_lbl.modulate = tint.lightened(0.25)
	pop_lbl.outline_size = 10
	pop_lbl.outline_modulate = Color("#0c0912")
	pop_lbl.text = caption
	holder.add_child(pop_lbl)

	holder.scale = Vector3.ONE * 0.72
	var tw: Tween = holder.create_tween()
	tw.tween_property(holder, "scale", Vector3.ONE * 1.12, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(pop_lbl, "position:y", 0.012, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(pop_lbl, "modulate:a", 0.0, 0.25)


func _spawn_multiplier_pop(uv_rect: Rect2, mult_val: int) -> void:
	if _fx_overlay_root == null or DisplayServer.get_name() == "headless":
		return
	var center_uv: Vector2 = uv_rect.get_center()
	var tint: Color = Color("#ffd54f") if mult_val < 10 else Color("#4dffb8")
	_spawn_zone_highlight_frame(uv_rect, tint, "⚡ %dX 倍增！" % mult_val)

	var big_lbl: Label3D = Label3D.new()
	big_lbl.font = _font
	big_lbl.font_size = 64
	big_lbl.pixel_size = 0.00038
	big_lbl.position = Vector3((center_uv.x - 0.5) * CARD_WIDTH, (0.5 - center_uv.y) * CARD_HEIGHT, 0.010)
	big_lbl.modulate = tint
	big_lbl.outline_size = 14
	big_lbl.outline_modulate = Color("#0d0816")
	big_lbl.text = "%dX" % mult_val
	big_lbl.scale = Vector3.ONE * 0.4
	_fx_overlay_root.add_child(big_lbl)

	var tw: Tween = big_lbl.create_tween()
	tw.tween_property(big_lbl, "scale", Vector3.ONE * 1.45, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(big_lbl, "scale", Vector3.ONE * 1.05, 0.16).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.32)
	tw.tween_property(big_lbl, "modulate:a", 0.0, 0.24)
	tw.tween_callback(big_lbl.queue_free)


func _bake_card_textures() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_bake_one_shot(CardPrint.Plate.BASE, Vector2i(CardPrint.CARD_TEX_W, CardPrint.CARD_TEX_H), func(tex: ImageTexture) -> void:
		if is_instance_valid(self) and _base_mat != null:
			_base_mat.albedo_texture = tex
			_base_mat.emission_texture = tex
	)
	_bake_one_shot(CardPrint.Plate.FOIL, Vector2i(CardPrint.CARD_TEX_W, CardPrint.CARD_TEX_H), func(tex: ImageTexture) -> void:
		if is_instance_valid(self) and _foil_mat != null:
			_foil_mat.set_shader_parameter("foil_texture", tex)
	)


func _bake_one_shot(plate: CardPrint.Plate, tex_size: Vector2i, on_done: Callable) -> void:
	var vp: SubViewport = SubViewport.new()
	vp.size = tex_size
	vp.transparent_bg = false
	vp.disable_3d = true
	vp.gui_disable_input = true
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE

	var canvas: ScratchCardPrint = CardPrint.new(plate, card_data, theme_data)
	canvas.position = Vector2.ZERO
	canvas.size = Vector2(tex_size)
	vp.add_child(canvas)
	add_child(vp)
	_active_bakers.append(vp)
	_finalize_one_shot_bake(vp, on_done)


func _finalize_one_shot_bake(vp: SubViewport, on_done: Callable) -> void:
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
			var baked: ImageTexture = ImageTexture.create_from_image(img)
			if on_done.is_valid():
				on_done.call(baked)
	_active_bakers.erase(vp)
	vp.queue_free()


func _free_bakers() -> void:
	for vp: SubViewport in _active_bakers:
		if is_instance_valid(vp):
			vp.queue_free()
	_active_bakers.clear()
