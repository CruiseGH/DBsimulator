extends Node3D
class_name PullTabStrip

signal progress_changed(progress: float)
signal strip_opened(window_index: int)
signal drag_started(window_index: int)
signal drag_ended(window_index: int)
signal peel_updated(window_index: int, progress: float, velocity: float, grab_y: float, is_dragging_now: bool)
signal rip_breakthrough(window_index: int, velocity: float, grab_y: float)

const PEEL_SHADER: Shader = preload("res://assets/shaders/pull_tab_peel.gdshader")
const AUTO_COMPLETE_DRAG_THRESHOLD: float = 0.72
const RELEASE_COMPLETE_THRESHOLD: float = 0.55
const FLICK_MIN_PROGRESS: float = 0.22
const FLICK_VELOCITY_THRESHOLD: float = 1.65
const DRAG_SPRING_OMEGA: float = 48.0
const GRAB_Y_SMOOTH_RATE: float = 18.0
const VELOCITY_SMOOTH_RATE: float = 22.0
const FLICK_PEAK_DECAY_RATE: float = 13.0
const QUICK_TEAR_DURATION: float = 0.145
const SNAP_BACK_DURATION: float = 0.16
const SETTLE_FLUTTER_DURATION: float = 0.22
const SETTLE_FLUTTER_FREQ: float = 31.0
const PERFORATION_TEETH_COUNT: int = 16
const FIBER_SFX_MIN_INTERVAL: float = 0.022
const MAX_DUST_PARTICLES: int = 12
const SUBDIVIDE_X: int = 95
const SUBDIVIDE_Y: int = 15

static var _fallback_texture: ImageTexture
static var _dust_quad_mesh: QuadMesh

var right_grip: bool = false
var _torn_teeth: int = 0
var window_index: int = 0
var strip_size: Vector2 = Vector2(0.068, 0.017)
var is_opened: bool = false
var is_dragging: bool = false

var peel_progress: float = 0.0:
	set(value):
		peel_progress = clampf(value, 0.0, 1.0)
		if _shader_material != null:
			_shader_material.set_shader_parameter("peel_progress", peel_progress)
			progress_changed.emit(peel_progress)
			peel_updated.emit(window_index, peel_progress, _shader_pull_velocity, _grab_uv_y, is_dragging)

var interactive: bool = true:
	set(value):
		interactive = value
		_sync_pickable()
		if not interactive:
			if is_dragging:
				_cancel_drag()
			if _hovered:
				_set_hovered(false)

var _mesh_instance: MeshInstance3D
var _shader_material: ShaderMaterial
var _area: Area3D
var _collision_shape: CollisionShape3D
var _peel_tween: Tween
var _hover_tween: Tween
var _hovered: bool = false
var _completing: bool = false
var _rip_sfx_played: bool = false
var _flatten_amount: float = 0.0

# Smoothed drag & momentum state
var _drag_plane: Plane = Plane(Vector3.BACK, 0.0)
var _drag_inv_transform: Transform3D = Transform3D.IDENTITY
var _drag_start_local_x: float = 0.0
var _drag_start_progress: float = 0.0
var _target_progress: float = 0.0
var _last_target_progress: float = 0.0
var _prev_motion_target: float = 0.0
var _last_motion_time_usec: int = 0
var _peel_spring_vel: float = 0.0
var _drag_velocity: float = 0.0
var _flick_velocity: float = 0.0
var _shader_pull_velocity: float = 0.0
var _last_launch_velocity: float = 2.6
var _grab_uv_y: float = 0.5
var _target_grab_uv_y: float = 0.5
var _fiber_sfx_timer: float = 1.0

# Settle flutter state
var _flutter_active: bool = false
var _flutter_time: float = 0.0
var _flutter_initial_amp: float = 0.0

# Lightweight procedural paper fiber dust pool
var _dust_instance: MultiMeshInstance3D
var _dust_multimesh: MultiMesh
var _dust_active: Array[bool] = []
var _dust_pos: PackedVector3Array = PackedVector3Array()
var _dust_vel: PackedVector3Array = PackedVector3Array()
var _dust_rot: PackedVector3Array = PackedVector3Array()
var _dust_spin: PackedVector3Array = PackedVector3Array()
var _dust_age: PackedFloat32Array = PackedFloat32Array()
var _dust_life: PackedFloat32Array = PackedFloat32Array()
var _dust_scale: PackedFloat32Array = PackedFloat32Array()
var _dust_color: PackedColorArray = PackedColorArray()
var _dust_cursor: int = 0
var _active_dust_count: int = 0

var _hover_lift: float = 0.0:
	set(value):
		_hover_lift = clampf(value, 0.0, 1.0)
		if _shader_material != null:
			_shader_material.set_shader_parameter("hover_lift", _hover_lift)


func _ready() -> void:
	if _mesh_instance == null:
		_build_strip(null)
		_update_geometry(null)


func _process(delta: float) -> void:
	var safe_dt: float = clampf(delta, 0.0001, 0.05)
	_fiber_sfx_timer += safe_dt

	if is_dragging:
		_step_drag_smoothing(safe_dt)
	elif _completing:
		var target_vel: float = maxf(0.0, _last_launch_velocity * (1.0 - peel_progress * 0.72))
		var vel_alpha: float = 1.0 - exp(-14.0 * safe_dt)
		_set_pull_velocity(lerpf(_shader_pull_velocity, target_vel, vel_alpha))
	elif _shader_pull_velocity > 0.001:
		var decayed_vel: float = _shader_pull_velocity * exp(-16.0 * safe_dt)
		_set_pull_velocity(0.0 if decayed_vel < 0.005 else decayed_vel)

	if _flutter_active:
		_step_settle_flutter(safe_dt)

	if _active_dust_count > 0:
		_step_fiber_dust(safe_dt)


func setup(index: int, size: Vector2, front_texture: Texture2D = null, from_right: bool = false) -> void:
	window_index = index
	right_grip = from_right
	_torn_teeth = 0
	strip_size = size
	is_opened = false
	is_dragging = false
	_completing = false
	_rip_sfx_played = false
	_flatten_amount = 0.0
	_target_progress = 0.0
	_last_target_progress = 0.0
	_prev_motion_target = 0.0
	_last_motion_time_usec = 0
	_peel_spring_vel = 0.0
	_drag_velocity = 0.0
	_flick_velocity = 0.0
	_last_launch_velocity = 2.6
	_target_grab_uv_y = 0.5
	_fiber_sfx_timer = 1.0
	_flutter_active = false
	_flutter_time = 0.0
	_flutter_initial_amp = 0.0
	_kill_peel_tween()
	_kill_hover_tween()
	if _mesh_instance == null:
		_build_strip(front_texture)
	_update_geometry(front_texture)
	_clear_fiber_dust()
	_set_grab_uv_y(0.5)
	_set_pull_velocity(0.0)
	_set_flutter(0.0, 0.0)
	peel_progress = 0.0
	_hover_lift = 0.0
	_sync_pickable()


func set_front_texture(front_texture: Texture2D) -> void:
	if _shader_material != null and front_texture != null:
		_shader_material.set_shader_parameter("front_texture", front_texture)


func is_available_to_tear() -> bool:
	return not is_opened and not _completing


func get_grab_uv_y() -> float:
	return _grab_uv_y


func quick_tear() -> void:
	if is_opened or _completing:
		return
	if not is_dragging and peel_progress < 0.05:
		_target_grab_uv_y = randf_range(0.36, 0.64)
		_set_grab_uv_y(_target_grab_uv_y)
	_launch_complete_tear(maxf(_drag_velocity, 3.8), true)


func _build_strip(front_texture: Texture2D) -> void:
	var plane: PlaneMesh = PlaneMesh.new()
	plane.orientation = PlaneMesh.FACE_Z
	plane.size = strip_size
	plane.subdivide_width = SUBDIVIDE_X
	plane.subdivide_depth = SUBDIVIDE_Y

	_shader_material = ShaderMaterial.new()
	_shader_material.shader = PEEL_SHADER
	_shader_material.set_shader_parameter("peel_progress", 0.0)
	_shader_material.set_shader_parameter("hover_lift", 0.0)
	_shader_material.set_shader_parameter("grab_y", 0.5)
	_shader_material.set_shader_parameter("pull_velocity", 0.0)
	_shader_material.set_shader_parameter("flutter_amp", 0.0)
	_shader_material.set_shader_parameter("flutter_phase", 0.0)
	_shader_material.set_shader_parameter(
		"front_texture",
		front_texture if front_texture != null else _get_fallback_texture()
	)

	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "StripMesh"
	_mesh_instance.mesh = plane
	_mesh_instance.material_override = _shader_material
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh_instance)

	_area = Area3D.new()
	_area.name = "StripArea"
	_area.collision_mask = 0
	_area.input_ray_pickable = true
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(strip_size.x, strip_size.y, 0.008)
	_collision_shape = CollisionShape3D.new()
	_collision_shape.shape = box
	_area.add_child(_collision_shape)
	add_child(_area)

	_area.mouse_entered.connect(_on_mouse_entered)
	_area.mouse_exited.connect(_on_mouse_exited)
	_area.input_event.connect(_on_area_input_event)

	_build_fiber_dust_pool()


func _build_fiber_dust_pool() -> void:
	_dust_active.clear()
	_dust_pos.resize(MAX_DUST_PARTICLES)
	_dust_vel.resize(MAX_DUST_PARTICLES)
	_dust_rot.resize(MAX_DUST_PARTICLES)
	_dust_spin.resize(MAX_DUST_PARTICLES)
	_dust_age.resize(MAX_DUST_PARTICLES)
	_dust_life.resize(MAX_DUST_PARTICLES)
	_dust_scale.resize(MAX_DUST_PARTICLES)
	_dust_color.resize(MAX_DUST_PARTICLES)
	for i: int in range(MAX_DUST_PARTICLES):
		_dust_active.append(false)
		_dust_pos[i] = Vector3.ZERO
		_dust_vel[i] = Vector3.ZERO
		_dust_rot[i] = Vector3.ZERO
		_dust_spin[i] = Vector3.ZERO
		_dust_age[i] = 0.0
		_dust_life[i] = 0.35
		_dust_scale[i] = 1.0
		_dust_color[i] = Color(0.95, 0.92, 0.85, 0.0)

	_dust_multimesh = MultiMesh.new()
	_dust_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_dust_multimesh.use_colors = true
	_dust_multimesh.instance_count = MAX_DUST_PARTICLES
	_dust_multimesh.mesh = _get_dust_quad_mesh()

	var zero_xform: Transform3D = Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	for i: int in range(MAX_DUST_PARTICLES):
		_dust_multimesh.set_instance_transform(i, zero_xform)
		_dust_multimesh.set_instance_color(i, Color(1.0, 1.0, 1.0, 0.0))

	_dust_instance = MultiMeshInstance3D.new()
	_dust_instance.name = "TearFiberDust"
	_dust_instance.multimesh = _dust_multimesh
	_dust_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dust_instance.custom_aabb = AABB(Vector3(-0.09, -0.09, -0.02), Vector3(0.18, 0.18, 0.08))
	_dust_instance.visible = false
	add_child(_dust_instance)


func _update_geometry(front_texture: Texture2D) -> void:
	var plane: PlaneMesh = _mesh_instance.mesh as PlaneMesh
	if plane != null:
		plane.size = strip_size
	var box: BoxShape3D = _collision_shape.shape as BoxShape3D
	if box != null:
		box.size = Vector3(strip_size.x, strip_size.y, 0.008)
	if _shader_material != null:
		_shader_material.set_shader_parameter("strip_width", strip_size.x)
		_shader_material.set_shader_parameter("strip_height", strip_size.y)
		_shader_material.set_shader_parameter("center_y", position.y)
		_shader_material.set_shader_parameter("right_grip", right_grip)
		_shader_material.set_shader_parameter("curl_radius", clampf(strip_size.x * 0.115, 0.0055, 0.0095))
		if front_texture != null:
			_shader_material.set_shader_parameter("front_texture", front_texture)
	var half_w: float = strip_size.x * 0.5
	var half_h: float = strip_size.y * 0.5
	_mesh_instance.custom_aabb = AABB(
		Vector3(-3.0 * half_w, -half_h - 0.005, -0.008),
		Vector3(strip_size.x * 3.0, strip_size.y + 0.01, 0.095)
	)


func set_paper_shape(bow: float, flatten: float) -> void:
	_flatten_amount = clampf(flatten, 0.0, 1.0)
	if _shader_material != null:
		_shader_material.set_shader_parameter("bow", bow)
		_shader_material.set_shader_parameter("flatten", _flatten_amount)
	if _flatten_amount > 0.85 and _flutter_active:
		_flutter_active = false
		_set_flutter(0.0, 0.0)


func _on_mouse_entered() -> void:
	if not interactive or not is_available_to_tear():
		return
	_set_hovered(true)


func _on_mouse_exited() -> void:
	_set_hovered(false)


func _set_hovered(state: bool) -> void:
	if _hovered == state:
		return
	_hovered = state
	if not is_dragging:
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if state else Input.CURSOR_ARROW)
	if is_opened or _completing:
		return
	_kill_hover_tween()
	_hover_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_hover_tween.tween_property(self, "_hover_lift", 1.0 if state else 0.0, 0.10)


func _on_area_input_event(
	_camera: Node,
	event: InputEvent,
	event_position: Vector3,
	_normal: Vector3,
	_shape_idx: int
) -> void:
	if not interactive or not is_available_to_tear():
		return
	if event is InputEventMouseMotion and not is_dragging and peel_progress < 0.01:
		var hover_local: Vector3 = to_local(event_position)
		var hover_uv_y: float = clampf(0.5 - hover_local.y / maxf(strip_size.y, 0.001), 0.0, 1.0)
		_set_grab_uv_y(lerpf(_grab_uv_y, hover_uv_y, 0.35))
		return
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse == null or not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	if mouse.double_click:
		get_viewport().set_input_as_handled()
		quick_tear()
		return
	_begin_drag(event_position)
	get_viewport().set_input_as_handled()


func _begin_drag(world_hit_pos: Vector3) -> void:
	_kill_peel_tween()
	_kill_hover_tween()
	_hover_lift = 0.0
	_flutter_active = false
	_set_flutter(0.0, 0.0)

	# Cache the drag reference plane/transform so card counter-tilt never feeds back into raycasts.
	_drag_plane = Plane(global_transform.basis.z.normalized(), global_position)
	_drag_inv_transform = global_transform.affine_inverse()

	var local_hit: Vector3 = _drag_inv_transform * world_hit_pos
	_drag_start_local_x = local_hit.x
	_drag_start_progress = peel_progress
	_target_progress = peel_progress
	_last_target_progress = peel_progress
	_prev_motion_target = peel_progress
	_last_motion_time_usec = Time.get_ticks_usec()
	_peel_spring_vel = 0.0
	_drag_velocity = 0.0
	_flick_velocity = 0.0
	_target_grab_uv_y = clampf(0.5 - local_hit.y / maxf(strip_size.y, 0.001), 0.0, 1.0)
	_set_grab_uv_y(_target_grab_uv_y)

	is_dragging = true
	Input.set_default_cursor_shape(Input.CURSOR_DRAG)
	drag_started.emit(window_index)


func _input(event: InputEvent) -> void:
	if not is_dragging:
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		_update_drag_from_screen(motion.position)
		get_viewport().set_input_as_handled()
		return
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse != null and not mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
		_end_drag()
		get_viewport().set_input_as_handled()


func _update_drag_from_screen(screen_pos: Vector2) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var ray_origin: Vector3 = camera.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = camera.project_ray_normal(screen_pos)
	var hit: Variant = _drag_plane.intersects_ray(ray_origin, ray_dir)
	if hit == null:
		return
	var local_hit: Vector3 = _drag_inv_transform * (hit as Vector3)
	var delta_x: float = (local_hit.x - _drag_start_local_x) * (-1.0 if right_grip else 1.0)
	var travel_span: float = maxf(strip_size.x * 0.78, 0.01)
	_target_progress = clampf(_drag_start_progress + delta_x / travel_span, 0.0, 1.0)
	_target_grab_uv_y = clampf(0.5 - local_hit.y / maxf(strip_size.y, 0.001), 0.0, 1.0)

	var now_usec: int = Time.get_ticks_usec()
	if _last_motion_time_usec > 0:
		var motion_dt: float = clampf(float(now_usec - _last_motion_time_usec) / 1000000.0, 0.004, 0.08)
		var inst_vel: float = (_target_progress - _prev_motion_target) / motion_dt
		if inst_vel < -0.25:
			_flick_velocity = 0.0
		elif inst_vel > 0.15:
			_flick_velocity = maxf(_flick_velocity, clampf(inst_vel, 0.0, 9.0))
	_last_motion_time_usec = now_usec
	_prev_motion_target = _target_progress


func _step_drag_smoothing(dt: float) -> void:
	# Smooth grab vertical point without abrupt angle jumps.
	var grab_alpha: float = 1.0 - exp(-GRAB_Y_SMOOTH_RATE * dt)
	_set_grab_uv_y(lerpf(_grab_uv_y, _target_grab_uv_y, grab_alpha))

	var raw_vel: float = (_target_progress - _last_target_progress) / dt
	_last_target_progress = _target_progress

	# Exact frame-rate-independent critically-damped spring tracking _target_progress.
	var diff: float = peel_progress - _target_progress
	var exp_term: float = exp(-DRAG_SPRING_OMEGA * dt)
	var temp: float = (_peel_spring_vel + DRAG_SPRING_OMEGA * diff) * dt
	_peel_spring_vel = (_peel_spring_vel - DRAG_SPRING_OMEGA * temp) * exp_term
	var next_p: float = clampf(_target_progress + (diff + temp) * exp_term, 0.0, 1.0)

	# Smoothed drag velocity + short-window flick velocity memory.
	var vel_sample: float = _peel_spring_vel if raw_vel < -0.10 else lerpf(_peel_spring_vel, raw_vel, 0.35)
	var vel_alpha: float = 1.0 - exp(-VELOCITY_SMOOTH_RATE * dt)
	_drag_velocity = lerpf(_drag_velocity, vel_sample, vel_alpha)
	if raw_vel < -0.25:
		_flick_velocity = 0.0
	else:
		var decayed_flick: float = _flick_velocity * exp(-FLICK_PEAK_DECAY_RATE * dt)
		_flick_velocity = maxf(decayed_flick, maxf(0.0, _drag_velocity))

	_set_pull_velocity(maxf(0.0, _drag_velocity))
	peel_progress = next_p

	# Velocity & progress coupled perforation crackle + sparse dust specks.
	var teeth: int = floori(peel_progress * float(PERFORATION_TEETH_COUNT))
	if teeth > _torn_teeth and peel_progress < AUTO_COMPLETE_DRAG_THRESHOLD:
		_torn_teeth = teeth
		if _fiber_sfx_timer >= FIBER_SFX_MIN_INTERVAL:
			_fiber_sfx_timer = 0.0
			var speed_norm: float = clampf(maxf(0.0, _drag_velocity) / 3.5, 0.0, 1.0)
			var fiber_pitch: float = clampf(
				0.94 + peel_progress * 0.12 + speed_norm * 0.11 + randf_range(-0.018, 0.018),
				0.94,
				1.18
			)
			EventBus.sfx_requested.emit("paper_fiber", fiber_pitch)
		if teeth % 2 == 1:
			_spawn_fiber_dust(1, peel_progress, maxf(0.7, _drag_velocity))

	if peel_progress >= AUTO_COMPLETE_DRAG_THRESHOLD:
		_complete_from_drag(maxf(_drag_velocity, _flick_velocity))


func _end_drag() -> void:
	if not is_dragging:
		return
	is_dragging = false
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if _hovered else Input.CURSOR_ARROW)
	drag_ended.emit(window_index)

	var release_vel: float = maxf(_drag_velocity, _flick_velocity)
	var flick_ready: bool = (
		(peel_progress >= FLICK_MIN_PROGRESS or _target_progress >= FLICK_MIN_PROGRESS + 0.04)
		and release_vel >= FLICK_VELOCITY_THRESHOLD
		and _flick_velocity > 0.25
	)
	if peel_progress > RELEASE_COMPLETE_THRESHOLD or flick_ready:
		_complete_from_drag(release_vel)
	else:
		_snap_back()


func _cancel_drag() -> void:
	if not is_dragging:
		return
	is_dragging = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	drag_ended.emit(window_index)
	if not is_opened and not _completing:
		_snap_back()


func _complete_from_drag(launch_velocity: float) -> void:
	_launch_complete_tear(launch_velocity, false)


func _launch_complete_tear(launch_velocity: float, is_quick: bool) -> void:
	if is_opened or _completing:
		return
	if is_dragging:
		is_dragging = false
		drag_ended.emit(window_index)
	_set_hovered(false)
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	_completing = true
	_sync_pickable()
	_kill_peel_tween()
	_kill_hover_tween()
	_hover_lift = 0.0

	var safe_vel: float = clampf(launch_velocity, 0.4, 8.0)
	_last_launch_velocity = safe_vel
	_set_pull_velocity(maxf(safe_vel, 2.4))
	_emit_rip_sfx(safe_vel)
	rip_breakthrough.emit(window_index, safe_vel, _grab_uv_y)

	var remaining: float = maxf(0.05, 1.0 - peel_progress)
	var dust_count: int = clampi(roundi(3.0 + remaining * 3.0), 3, 6)
	_spawn_fiber_dust(dust_count, clampf(peel_progress + remaining * 0.25, 0.08, 0.92), maxf(safe_vel, 2.2))

	var duration: float
	if is_quick:
		duration = clampf(QUICK_TEAR_DURATION * remaining, 0.072, QUICK_TEAR_DURATION)
	else:
		var speed_factor: float = clampf(safe_vel / 4.5, 0.0, 1.0)
		var rate: float = lerpf(2.2, 6.2, speed_factor)
		duration = clampf(remaining / rate, 0.072, 0.195)

	_peel_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_peel_tween.tween_property(self, "peel_progress", 1.0, duration)
	_peel_tween.tween_callback(_finish_open)


func _snap_back() -> void:
	_torn_teeth = 0
	_target_progress = 0.0
	_last_target_progress = 0.0
	_prev_motion_target = 0.0
	_last_motion_time_usec = 0
	_peel_spring_vel = 0.0
	_drag_velocity = 0.0
	_flick_velocity = 0.0
	_set_pull_velocity(0.0)
	_kill_peel_tween()
	if peel_progress <= 0.001:
		peel_progress = 0.0
		_set_grab_uv_y(0.5)
		return
	_peel_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_peel_tween.tween_property(self, "peel_progress", 0.0, SNAP_BACK_DURATION)
	_peel_tween.parallel().tween_method(_set_grab_uv_y, _grab_uv_y, 0.5, SNAP_BACK_DURATION)


func _finish_open() -> void:
	_set_pull_velocity(0.0)
	peel_progress = 1.0
	is_opened = true
	_completing = false
	_start_settle_flutter()
	_sync_pickable()
	strip_opened.emit(window_index)


func _start_settle_flutter() -> void:
	if _flatten_amount > 0.85:
		_flutter_active = false
		_set_flutter(0.0, 0.0)
		return
	_flutter_active = true
	_flutter_time = 0.0
	_flutter_initial_amp = clampf(0.65 + _last_launch_velocity * 0.10, 0.68, 1.12)
	_set_flutter(_flutter_initial_amp, 0.0)


func _step_settle_flutter(dt: float) -> void:
	_flutter_time += dt
	var norm_t: float = _flutter_time / SETTLE_FLUTTER_DURATION
	if norm_t >= 1.0 or _flatten_amount > 0.85:
		_flutter_active = false
		_set_flutter(0.0, 0.0)
		return
	var env: float = exp(-10.5 * _flutter_time) * (1.0 - smoothstep(0.72, 1.0, norm_t))
	_set_flutter(_flutter_initial_amp * env, _flutter_time * SETTLE_FLUTTER_FREQ)


func _set_grab_uv_y(value: float) -> void:
	_grab_uv_y = clampf(value, 0.0, 1.0)
	if _shader_material != null:
		_shader_material.set_shader_parameter("grab_y", _grab_uv_y)


func _set_pull_velocity(value: float) -> void:
	_shader_pull_velocity = clampf(value, 0.0, 10.0)
	if _shader_material != null:
		_shader_material.set_shader_parameter("pull_velocity", _shader_pull_velocity)


func _set_flutter(amp: float, phase: float) -> void:
	if _shader_material != null:
		_shader_material.set_shader_parameter("flutter_amp", amp)
		_shader_material.set_shader_parameter("flutter_phase", phase)


func _emit_rip_sfx(rip_velocity: float) -> void:
	if _rip_sfx_played:
		return
	_rip_sfx_played = true
	var speed_norm: float = clampf(rip_velocity / 5.0, 0.0, 1.0)
	var rip_pitch: float = clampf(
		lerpf(0.96, 1.16, speed_norm) + randf_range(-0.015, 0.015),
		0.96,
		1.16
	)
	EventBus.sfx_requested.emit("paper_rip", rip_pitch)


func _spawn_fiber_dust(count: int, progress_center: float, speed_hint: float) -> void:
	if _dust_instance == null or _dust_multimesh == null or _flatten_amount > 0.5:
		return
	var pull_dir_x: float = -1.0 if right_grip else 1.0
	var speed_scale: float = clampf(speed_hint / 3.2, 0.55, 1.45)

	for _k: int in range(count):
		var idx: int = _dust_cursor
		_dust_cursor = (_dust_cursor + 1) % MAX_DUST_PARTICLES
		var was_active: bool = _dust_active[idx]
		_dust_active[idx] = true
		if not was_active:
			_active_dust_count += 1

		var p_sample: float = clampf(progress_center + randf_range(-0.08, 0.14), 0.04, 0.96)
		var crease_x: float = (-pull_dir_x) * (0.5 - p_sample) * strip_size.x
		var edge_sign: float = 1.0 if (idx % 2 == 0) else -1.0
		var y_pos: float = edge_sign * strip_size.y * randf_range(0.45, 0.51)

		_dust_pos[idx] = Vector3(
			crease_x + randf_range(-0.002, 0.002),
			y_pos,
			randf_range(0.0018, 0.0042)
		)
		_dust_vel[idx] = Vector3(
			pull_dir_x * randf_range(0.018, 0.052) * speed_scale + randf_range(-0.010, 0.010),
			edge_sign * randf_range(0.014, 0.042) * speed_scale + randf_range(-0.008, 0.008),
			randf_range(0.016, 0.048) * speed_scale
		)
		_dust_rot[idx] = Vector3(
			randf_range(-PI, PI),
			randf_range(-PI, PI),
			randf_range(-PI, PI)
		)
		_dust_spin[idx] = Vector3(
			randf_range(-9.0, 9.0),
			randf_range(-9.0, 9.0),
			randf_range(-11.0, 11.0)
		)
		_dust_age[idx] = 0.0
		_dust_life[idx] = randf_range(0.26, 0.44)
		_dust_scale[idx] = randf_range(0.72, 1.32)
		var tint: float = randf_range(0.91, 0.99)
		_dust_color[idx] = Color(tint, tint * 0.97, tint * 0.90, 0.78)

	_dust_instance.visible = _active_dust_count > 0


func _step_fiber_dust(dt: float) -> void:
	if _dust_instance == null or _dust_multimesh == null:
		return
	var drag_factor: float = exp(-5.6 * dt)
	var zero_xform: Transform3D = Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	var alive: int = 0

	for i: int in range(MAX_DUST_PARTICLES):
		if not _dust_active[i]:
			continue
		var age: float = _dust_age[i] + dt
		var life: float = _dust_life[i]
		if age >= life:
			_dust_active[i] = false
			_dust_multimesh.set_instance_transform(i, zero_xform)
			_dust_multimesh.set_instance_color(i, Color(1.0, 1.0, 1.0, 0.0))
			continue

		alive += 1
		_dust_age[i] = age
		var u: float = clampf(age / life, 0.0, 1.0)

		var vel: Vector3 = _dust_vel[i] * drag_factor
		vel.y -= 0.095 * dt
		_dust_vel[i] = vel

		var pos: Vector3 = _dust_pos[i] + vel * dt
		_dust_pos[i] = pos

		var rot: Vector3 = _dust_rot[i] + _dust_spin[i] * dt
		_dust_rot[i] = rot

		var fade: float = (1.0 - smoothstep(0.45, 1.0, u)) * smoothstep(0.0, 0.08, u)
		var s: float = _dust_scale[i] * lerpf(1.0, 0.25, u * u)
		var basis: Basis = Basis.from_euler(rot).scaled(Vector3.ONE * s)
		_dust_multimesh.set_instance_transform(i, Transform3D(basis, pos))

		var col: Color = _dust_color[i]
		_dust_multimesh.set_instance_color(i, Color(col.r, col.g, col.b, col.a * fade))

	_active_dust_count = alive
	if _active_dust_count <= 0:
		_dust_instance.visible = false


func _clear_fiber_dust() -> void:
	_active_dust_count = 0
	if _dust_multimesh == null or _dust_instance == null:
		return
	var zero_xform: Transform3D = Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	for i: int in range(_dust_active.size()):
		_dust_active[i] = false
		_dust_multimesh.set_instance_transform(i, zero_xform)
		_dust_multimesh.set_instance_color(i, Color(1.0, 1.0, 1.0, 0.0))
	_dust_instance.visible = false


func _sync_pickable() -> void:
	if _area == null or _collision_shape == null:
		return
	var active: bool = interactive and is_available_to_tear()
	_area.input_ray_pickable = active
	_collision_shape.disabled = not active


func _kill_peel_tween() -> void:
	if _peel_tween != null and _peel_tween.is_valid():
		_peel_tween.kill()
	_peel_tween = null


func _kill_hover_tween() -> void:
	if _hover_tween != null and _hover_tween.is_valid():
		_hover_tween.kill()
	_hover_tween = null


func _exit_tree() -> void:
	if _hovered or is_dragging:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


static func _get_dust_quad_mesh() -> QuadMesh:
	if _dust_quad_mesh != null:
		return _dust_quad_mesh
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color.WHITE
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.0015, 0.00075)
	quad.material = mat
	_dust_quad_mesh = quad
	return _dust_quad_mesh


static func _get_fallback_texture() -> ImageTexture:
	if _fallback_texture != null:
		return _fallback_texture
	var img: Image = Image.create(256, 64, false, Image.FORMAT_RGB8)
	img.fill(Color("#efe5ce"))
	for x: int in range(0, 256, 12):
		img.fill_rect(Rect2i(x, 2, 7, 3), Color("#b99d73"))
		img.fill_rect(Rect2i(x, 59, 7, 3), Color("#b99d73"))
	img.fill_rect(Rect2i(0, 6, 36, 52), Color("#c63b2b"))
	img.generate_mipmaps()
	_fallback_texture = ImageTexture.create_from_image(img)
	return _fallback_texture
