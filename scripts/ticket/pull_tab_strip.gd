extends Node3D
class_name PullTabStrip

signal progress_changed(progress: float)
signal strip_opened(window_index: int)
signal drag_started(window_index: int)
signal drag_ended(window_index: int)

const PEEL_SHADER: Shader = preload("res://assets/shaders/pull_tab_peel.gdshader")
const AUTO_COMPLETE_DRAG_THRESHOLD: float = 0.72
const RELEASE_COMPLETE_THRESHOLD: float = 0.55
const QUICK_TEAR_DURATION: float = 0.14
const SNAP_BACK_DURATION: float = 0.14
const SUBDIVIDE_X: int = 95
const SUBDIVIDE_Y: int = 15

static var _fallback_texture: ImageTexture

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
var _drag_start_local_x: float = 0.0
var _drag_start_progress: float = 0.0
var _hover_lift: float = 0.0:
	set(value):
		_hover_lift = clampf(value, 0.0, 1.0)
		if _shader_material != null:
			_shader_material.set_shader_parameter("hover_lift", _hover_lift)


func _ready() -> void:
	if _mesh_instance == null:
		_build_strip(null)
		_update_geometry(null)


func setup(index: int, size: Vector2, front_texture: Texture2D = null, from_right: bool = false) -> void:
	window_index = index
	right_grip = from_right
	_torn_teeth = 0
	strip_size = size
	is_opened = false
	is_dragging = false
	_completing = false
	_rip_sfx_played = false
	_kill_peel_tween()
	_kill_hover_tween()
	if _mesh_instance == null:
		_build_strip(front_texture)
	_update_geometry(front_texture)
	peel_progress = 0.0
	_hover_lift = 0.0
	_sync_pickable()


func set_front_texture(front_texture: Texture2D) -> void:
	if _shader_material != null and front_texture != null:
		_shader_material.set_shader_parameter("front_texture", front_texture)


func is_available_to_tear() -> bool:
	return not is_opened and not _completing


func quick_tear() -> void:
	if is_opened or _completing:
		return
	if is_dragging:
		is_dragging = false
		drag_ended.emit(window_index)
	_set_hovered(false)
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	_completing = true
	_sync_pickable()
	_emit_rip_sfx()
	_kill_peel_tween()
	_kill_hover_tween()
	_hover_lift = 0.0
	var remaining: float = maxf(0.05, 1.0 - peel_progress)
	var duration: float = clampf(QUICK_TEAR_DURATION * remaining, 0.06, QUICK_TEAR_DURATION)
	_peel_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_peel_tween.tween_property(self, "peel_progress", 1.0, duration)
	_peel_tween.tween_callback(_finish_open)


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
		Vector3(-3.0 * half_w, -half_h - 0.005, -0.005),
		Vector3(strip_size.x * 3.0, strip_size.y + 0.01, 0.09)
	)


func set_paper_shape(bow: float, flatten: float) -> void:
	_shader_material.set_shader_parameter("bow", bow)
	_shader_material.set_shader_parameter("flatten", flatten)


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
	is_dragging = true
	_drag_start_local_x = to_local(world_hit_pos).x
	_drag_start_progress = peel_progress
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
	var strip_normal: Vector3 = global_transform.basis.z.normalized()
	var strip_plane: Plane = Plane(strip_normal, global_position)
	var hit: Variant = strip_plane.intersects_ray(ray_origin, ray_dir)
	if hit == null:
		return
	var local_hit: Vector3 = to_local(hit as Vector3)
	var delta_x: float = (local_hit.x - _drag_start_local_x) * (-1.0 if right_grip else 1.0)
	var travel_span: float = maxf(strip_size.x * 0.80, 0.01)
	var next_progress: float = clampf(_drag_start_progress + delta_x / travel_span, 0.0, 1.0)
	peel_progress = next_progress
	# Only fresh perforations crackle. A stationary pointer or reverse drag is silent.
	var teeth: int = floori(peel_progress * 15.0)
	if teeth > _torn_teeth and peel_progress < AUTO_COMPLETE_DRAG_THRESHOLD:
		_torn_teeth = teeth
		EventBus.sfx_requested.emit("paper_fiber", randf_range(0.97, 1.03))
	if peel_progress >= AUTO_COMPLETE_DRAG_THRESHOLD:
		_complete_from_drag()


func _end_drag() -> void:
	if not is_dragging:
		return
	is_dragging = false
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if _hovered else Input.CURSOR_ARROW)
	drag_ended.emit(window_index)
	if peel_progress > RELEASE_COMPLETE_THRESHOLD:
		_complete_from_drag()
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


func _complete_from_drag() -> void:
	if is_opened or _completing:
		return
	if is_dragging:
		is_dragging = false
		drag_ended.emit(window_index)
	_set_hovered(false)
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	_completing = true
	_sync_pickable()
	_emit_rip_sfx()
	_kill_peel_tween()
	var remaining: float = maxf(0.05, 1.0 - peel_progress)
	var duration: float = clampf(remaining * 0.22, 0.06, 0.14)
	_peel_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_peel_tween.tween_property(self, "peel_progress", 1.0, duration)
	_peel_tween.tween_callback(_finish_open)


func _snap_back() -> void:
	_torn_teeth = 0
	_kill_peel_tween()
	if peel_progress <= 0.001:
		peel_progress = 0.0
		return
	_peel_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_peel_tween.tween_property(self, "peel_progress", 0.0, SNAP_BACK_DURATION)


func _finish_open() -> void:
	peel_progress = 1.0
	is_opened = true
	_completing = false
	_sync_pickable()
	strip_opened.emit(window_index)


func _emit_rip_sfx() -> void:
	if _rip_sfx_played:
		return
	_rip_sfx_played = true
	EventBus.sfx_requested.emit("paper_rip", 1.0)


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
