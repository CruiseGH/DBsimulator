extends Node3D
class_name Ticket3D

signal window_opened(window_index: int, window_payout: int, is_near_miss: bool)
signal all_windows_opened(data: TicketData)
signal flip_changed(showing_front: bool)

const KarrotsPrint = preload("res://scripts/ticket/karrots_print.gd")
const BrewPubJoePrint = preload("res://scripts/ticket/brew_pub_joe_print.gd")
const OneNationPrint = preload("res://scripts/ticket/one_nation_print.gd")
const ShopProps = preload("res://scripts/scene/shop_prop_builder.gd")
const PAPER_SHADER: Shader = preload("res://assets/shaders/ticket_paper.gdshader")
const TICKET_WIDTH: float = 0.090
const TICKET_HEIGHT: float = 0.130
const BREW_TICKET_WIDTH: float = 0.070
const BREW_TICKET_HEIGHT: float = 0.140
const TICKET_THICKNESS: float = 0.0014
const BOW: float = 0.0028
const LIP: float = 0.00018

const FACE_TEX_SIZE: Vector2i = Vector2i(512, 832)
const KARROTS_BAKE_SCALE: int = 2
const STRIP_TEX_SIZE: Vector2i = Vector2i(512, 128)
const FLIP_DURATION: float = 0.28
const MAX_SHADOW_WINDOWS: int = 5
const PULL_TILT_MAX_YAW_DEG: float = 2.35
const PULL_TILT_MAX_ROLL_DEG: float = 1.65
const PULL_TILT_MAX_PITCH_DEG: float = 1.05
const PULL_SHIFT_MAX_X: float = 0.0021
const PULL_SHIFT_MAX_Y: float = 0.00075
const PULL_SHIFT_MAX_Z: float = 0.0011
const TILT_SPRING_OMEGA_DRAG: float = 28.0
const TILT_SPRING_ZETA_DRAG: float = 1.0
const TILT_SPRING_OMEGA_RECOIL: float = 34.0
const TILT_SPRING_ZETA_RECOIL: float = 0.62

const SYMBOL_LABELS: Dictionary = {
	"pickle": "酸黄瓜",
	"onion": "洋葱",
	"tomato": "番茄",
	"garlic": "大蒜",
	"carrot": "胡萝卜",
	"corn": "玉米",
	"pea": "豌豆",
	"pepper": "辣椒",
	"gold": "金块",
	"pickaxe": "矿镐",
	"gem": "宝石",
	"mine_cart": "矿车",
	"lantern": "矿灯",
	"multi_550": "满杯大奖",
	"multi_450": "豪饮大奖",
	"multi_350": "畅饮大奖",
	"multi_250": "双倍畅饮",
	"beer_mug": "啤酒大杯",
	"beer_barrel": "橡木酒桶",
	"bottle_cap": "啤酒瓶盖",
	"red_star": "红星三连",
	"flag_500": "星条头奖",
	"last_sale_500": "压轴大奖",
	"eagle_200": "白头鹰奖",
	"liberty_100": "自由钟奖",
	"progressive_100": "累积奖池",
	"star_20": "星徽奖",
	"stripe_10": "幸运奖",
	"crown": "皇冠",
	"diamond": "钻石",
	"ruby": "红宝石",
	"scepter": "权杖",
	"star": "金星",
}

const THEME_SUBTITLES: Dictionary = {
	"karrots": "KARROTS",
	"brew_pub_joe": "BREW PUB JOE",
	"one_nation_one_flag": "ONE NATION, ONE FLAG",
}

static var _shared_face: PlaneMesh
static var _shared_edge: ArrayMesh
static var _brew_face: PlaneMesh
static var _brew_edge: ArrayMesh
static var _front_cache: Dictionary = {}
static var _strip_cache: Dictionary = {}
static var _bold_font: SystemFont
static var _regular_font: SystemFont
static var _serial_font: SystemFont
static var _serial_patch_mesh: QuadMesh

const BACK_POOL_MAX_SIZE: int = 4
const BACK_POOL_NODE_NAME: StringName = &"_TicketBackViewportPool"
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")

var ticket_data: TicketData
var theme_data: TicketThemeData
var is_showing_front: bool = false

var _interactive: bool = true
var _card_pivot: Node3D
var _body_mesh: MeshInstance3D
var _back_face: MeshInstance3D
var _front_face: MeshInstance3D
var _back_mat: ShaderMaterial
var _front_mat: ShaderMaterial
var _edge_mat: ShaderMaterial
var _karrots: bool = false
var _brew_pub_joe: bool = false
var _one_nation: bool = false
var _card_size: Vector2 = Vector2(TICKET_WIDTH, TICKET_HEIGHT)
var _face_tex_size: Vector2i = FACE_TEX_SIZE
var _strips_root: Node3D
var _strips: Array[PullTabStrip] = []
var _patch_tape_node: Node3D
var _patch_tape_local_xy: Vector2 = Vector2.ZERO
var _patch_tape_tilt_z: float = -0.075
var _patch_tape_tween: Tween
var _flip_tween: Tween
var _pulse_tween: Tween
var _active_bakers: Array[SubViewport] = []
var _pooled_back_slot: Dictionary = {}
var _front_bake_pending: bool = false
var _front_serial_root: Node3D
var _front_serial_patch: MeshInstance3D
var _front_serial_label: Label3D
var _front_serial_local_xy: Vector2 = Vector2.ZERO
var _all_emitted: bool = false
var _flatness_amount: float = 0.0
var _shadow_window_count: int = 0
var _shadow_rects: Array[Vector4] = []
var _shadow_states: Array[Vector4] = []
var _active_drag_window: int = -1
var _tilt_rot: Vector3 = Vector3.ZERO
var _tilt_rot_vel: Vector3 = Vector3.ZERO
var _tilt_target_rot: Vector3 = Vector3.ZERO
var _tilt_pos: Vector3 = Vector3.ZERO
var _tilt_pos_vel: Vector3 = Vector3.ZERO
var _tilt_target_pos: Vector3 = Vector3.ZERO
var _tilt_recoil_mode: bool = false
var _tilt_active: bool = false


func _ready() -> void:
	_ensure_fonts()
	_init_shadow_arrays()
	if _card_pivot == null:
		_build_card_shell()


func _exit_tree() -> void:
	_release_pooled_back_viewport()
	_clear_active_bakers()
	Surfaces.cancel_bakes_for_owner(self)


func _process(delta: float) -> void:
	if not _tilt_active or _card_pivot == null:
		return
	if is_showing_front or _is_flipping():
		return
	_step_pull_tilt_spring(clampf(delta, 0.0001, 0.033))


static func get_ticket_dimensions(theme_id: String) -> Vector2:
	if theme_id == "brew_pub_joe" or theme_id == "one_nation_one_flag":
		return Vector2(BREW_TICKET_WIDTH, BREW_TICKET_HEIGHT)
	return Vector2(TICKET_WIDTH, TICKET_HEIGHT)


func setup(data: TicketData, theme: TicketThemeData) -> void:
	_ensure_fonts()
	if _card_pivot == null:
		_build_card_shell()
	_release_pooled_back_viewport()
	_clear_active_bakers()
	Surfaces.cancel_bakes_for_owner(self)
	_clear_strips()
	_clear_patch_tape()
	_front_bake_pending = false
	if _front_serial_root != null:
		_front_serial_root.visible = false

	ticket_data = data
	theme_data = theme
	_karrots = theme.theme_id == "karrots" and data.windows.size() == 1
	_brew_pub_joe = theme.theme_id == "brew_pub_joe" and data.windows.size() == BrewPubJoePrint.WINDOW_COUNT
	_one_nation = theme.theme_id == "one_nation_one_flag" and data.windows.size() == 1
	_card_size = get_ticket_dimensions(theme.theme_id)
	_face_tex_size = BrewPubJoePrint.BASE_SIZE if (_brew_pub_joe or _one_nation) else FACE_TEX_SIZE
	_apply_card_geometry()
	_init_shadow_arrays()
	_shadow_window_count = 0
	_flatness_amount = 0.0
	_sync_shadow_uniforms(true)
	is_showing_front = false
	_all_emitted = false
	_reset_pull_feedback(true)
	_card_pivot.rotation = Vector3.ZERO
	_card_pivot.position = Vector3.ZERO
	_card_pivot.scale = Vector3.ONE

	_prepare_front_face()
	_prepare_back_face()
	_build_strips()
	set_flatness(0.0)
	set_interactive(_interactive)


func set_interactive(enabled: bool) -> void:
	_interactive = enabled
	var strip_enabled: bool = _interactive and not is_showing_front
	for strip: PullTabStrip in _strips:
		if is_instance_valid(strip):
			strip.interactive = strip_enabled


func toggle_flip() -> void:
	set_showing_front(not is_showing_front, true)


func set_showing_front(front: bool, animate: bool = true) -> void:
	if is_showing_front == front and (_flip_tween == null or not _flip_tween.is_valid()):
		return
	is_showing_front = front
	if is_showing_front:
		_ensure_front_face_ready()
	_reset_pull_feedback(false)
	set_interactive(_interactive)
	flip_changed.emit(is_showing_front)
	if _flip_tween != null and _flip_tween.is_valid():
		_flip_tween.kill()
	var target_yaw: float = PI if is_showing_front else 0.0
	if not animate:
		_card_pivot.rotation.y = target_yaw
		_card_pivot.position.z = 0.0
		return
	EventBus.sfx_requested.emit("ticket_flip", randf_range(0.95, 1.08))
	_flip_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_flip_tween.tween_property(_card_pivot, "rotation:y", target_yaw, FLIP_DURATION)
	_flip_tween.parallel().tween_property(_card_pivot, "position:z", 0.014, FLIP_DURATION * 0.5)
	_flip_tween.chain().tween_property(_card_pivot, "position:z", 0.0, FLIP_DURATION * 0.5)


func quick_tear_next() -> bool:
	if is_showing_front:
		set_showing_front(false, true)
	for strip: PullTabStrip in _strips:
		if is_instance_valid(strip) and strip.is_available_to_tear():
			strip.quick_tear()
			return true
	return false


func has_available_strip() -> bool:
	for strip: PullTabStrip in _strips:
		if is_instance_valid(strip) and strip.is_available_to_tear():
			return true
	return false


func is_all_opened() -> bool:
	if ticket_data == null:
		return false
	return ticket_data.is_fully_opened()


func get_strip(index: int) -> PullTabStrip:
	if index < 0 or index >= _strips.size():
		return null
	return _strips[index]


func play_win_pulse(is_big_win: bool) -> void:
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
	var peak_scale: float = 1.042 if is_big_win else 1.018
	_pulse_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pulse_tween.tween_property(_card_pivot, "scale", Vector3.ONE * peak_scale, 0.11)
	_pulse_tween.tween_property(_card_pivot, "scale", Vector3.ONE, 0.22)


func _build_card_shell() -> void:
	_card_pivot = Node3D.new()
	_card_pivot.name = "CardPivot"
	add_child(_card_pivot)

	# Open-sided print layers share their boundary with a separate laminated edge.
	_edge_mat = _make_face_material()
	_edge_mat.set_shader_parameter("is_edge", true)
	_body_mesh = MeshInstance3D.new()
	_body_mesh.name = "CardBody"
	if _shared_edge == null:
		_shared_edge = _paper_edge(TICKET_WIDTH, TICKET_HEIGHT)
	_body_mesh.mesh = _shared_edge
	_body_mesh.material_override = _edge_mat
	_card_pivot.add_child(_body_mesh)

	if _shared_face == null:
		_shared_face = _make_face_plane(TICKET_WIDTH, TICKET_HEIGHT)

	# Local +Z is the tear/reveal side (default facing camera).
	_back_mat = _make_face_material()
	_back_face = MeshInstance3D.new()
	_back_face.name = "RevealFace"
	_back_face.mesh = _shared_face
	_back_face.material_override = _back_mat
	_back_face.position = Vector3(0.0, 0.0, TICKET_THICKNESS * 0.5)
	_card_pivot.add_child(_back_face)

	# Local -Z is the front cover + paytable side (visible when flipped 180 deg).
	_front_mat = _make_face_material()
	_front_face = MeshInstance3D.new()
	_front_face.name = "FrontFace"
	_front_face.mesh = _shared_face
	_front_face.material_override = _front_mat
	_front_face.position = Vector3(0.0, 0.0, -TICKET_THICKNESS * 0.5)
	_front_face.rotation.y = PI
	_card_pivot.add_child(_front_face)

	_strips_root = Node3D.new()
	_strips_root.name = "Strips"
	_card_pivot.add_child(_strips_root)


func _make_face_plane(width: float, height: float) -> PlaneMesh:
	var plane: PlaneMesh = PlaneMesh.new()
	plane.orientation = PlaneMesh.FACE_Z
	plane.size = Vector2(width, height)
	plane.subdivide_depth = 31
	plane.subdivide_width = 3
	return plane


func _apply_card_geometry() -> void:
	if _brew_pub_joe or _one_nation:
		if _brew_face == null:
			_brew_face = _make_face_plane(BREW_TICKET_WIDTH, BREW_TICKET_HEIGHT)
		if _brew_edge == null:
			_brew_edge = _paper_edge(BREW_TICKET_WIDTH, BREW_TICKET_HEIGHT)
		_body_mesh.mesh = _brew_edge
		_back_face.mesh = _brew_face
		_front_face.mesh = _brew_face
	else:
		_body_mesh.mesh = _shared_edge
		_back_face.mesh = _shared_face
		_front_face.mesh = _shared_face


func _paper_edge(width: float, height: float) -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = width * 0.5
	var hh: float = height * 0.5
	var corners: Array[Vector2] = [Vector2(-hw,hh), Vector2(hw,hh), Vector2(hw,-hh), Vector2(-hw,-hh)]
	var layers: PackedFloat32Array = PackedFloat32Array([0.0, 0.15, 0.24, 0.78, 0.85, 1.0])
	var offset: int = 0
	for i: int in range(4):
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i+1)%4]
		var steps: int = 64 if a.x == b.x else 32
		var normal: Vector3 = Vector3(a.y - b.y, b.x - a.x, 0.0).normalized()
		for j: int in range(steps + 1):
			var point: Vector2 = a.lerp(b, float(j) / steps)
			# 两面印纸、压胶层和略凸出的纸芯。首尾保持与面片共边。
			var bulge: float = 0.00009 + 0.00004 * sin(17.0 * j + i)
			if j == 0 or j == steps:
				bulge = 0.0
			for layer: int in range(layers.size()):
				var side: float = layers[layer]
				tool.set_normal(normal)
				tool.set_uv(Vector2(a.distance_to(point) * 1000.0, side))
				var lip: float = bulge if layer in [2, 3] else 0.0
				tool.add_vertex(Vector3(point.x, point.y, (side - 0.5) * TICKET_THICKNESS) + normal * lip)
				if j > 0 and layer > 0:
					var prev: int = offset - layers.size()
					for k: int in [prev - 1, offset - 1, prev, offset - 1, offset, prev]:
						tool.add_index(k)
				offset += 1
	return tool.commit()


func set_flatness(amount: float) -> void:
	_flatness_amount = clampf(amount, 0.0, 1.0)
	var bow: float = BOW * (1.0 - _flatness_amount)
	_edge_mat.set_shader_parameter("bow", bow)
	_back_mat.set_shader_parameter("bow", bow)
	_front_mat.set_shader_parameter("bow", -bow)
	for strip: PullTabStrip in _strips:
		strip.position.z = TICKET_THICKNESS * 0.5 + lerpf(LIP, 0.00004, _flatness_amount)
		strip.set_paper_shape(bow, _flatness_amount)
	if _patch_tape_node != null and is_instance_valid(_patch_tape_node) and (_patch_tape_tween == null or not _patch_tape_tween.is_valid()):
		_patch_tape_node.position.z = _compute_patch_surface_z(_patch_tape_local_xy.y)
		_patch_tape_node.rotation.x = _compute_patch_surface_slope(_patch_tape_local_xy.y)
	_update_front_serial_pose()
	if _shadow_window_count > 0:
		for i: int in range(_shadow_window_count):
			var st: Vector4 = _shadow_states[i]
			_shadow_states[i] = Vector4(st.x, st.y, st.z, _flatness_amount)
		_sync_shadow_uniforms(false)
	if _flatness_amount > 0.5 and _tilt_active:
		_tilt_target_rot = Vector3.ZERO
		_tilt_target_pos = Vector3.ZERO


func prepare_for_pile() -> void:
	if _pulse_tween != null:
		_pulse_tween.kill()
	if _flip_tween != null:
		_flip_tween.kill()
	if _patch_tape_tween != null and _patch_tape_tween.is_valid():
		_patch_tape_tween.kill()
		if _patch_tape_node != null and is_instance_valid(_patch_tape_node):
			_patch_tape_node.position = Vector3(
				_patch_tape_local_xy.x,
				_patch_tape_local_xy.y,
				_compute_patch_surface_z(_patch_tape_local_xy.y)
			)
			_patch_tape_node.rotation = Vector3(
				_compute_patch_surface_slope(_patch_tape_local_xy.y),
				0.0,
				_patch_tape_tilt_z
			)
			_patch_tape_node.scale = Vector3.ONE
	_reset_pull_feedback(true)
	_card_pivot.scale = Vector3.ONE
	_card_pivot.position = Vector3.ZERO
	_card_pivot.rotation = Vector3.ZERO
	is_showing_front = false


func _make_face_material() -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = PAPER_SHADER
	return mat


func _apply_texture_to_face(mat: ShaderMaterial, tex: Texture2D) -> void:
	mat.set_shader_parameter("albedo_texture", tex)


func _prepare_front_face() -> void:
	if theme_data == null:
		return
	var key: String = theme_data.theme_id
	if not _front_cache.has(key):
		var shared_cover: Texture2D = Surfaces.get_cached_ticket_cover(key)
		if shared_cover != null:
			_front_cache[key] = shared_cover
	if _front_cache.has(key):
		_apply_texture_to_face(_front_mat, _front_cache[key] as Texture2D)
		_front_bake_pending = false
		return
	# Defer front cover baking until the player actually flips the ticket.
	_front_bake_pending = true


func _ensure_front_face_ready() -> void:
	if theme_data == null:
		return
	_update_front_serial_overlay()
	var key: String = theme_data.theme_id
	if not _front_cache.has(key):
		var shared_cover: Texture2D = Surfaces.get_cached_ticket_cover(key)
		if shared_cover != null:
			_front_cache[key] = shared_cover
	if _front_cache.has(key):
		_apply_texture_to_face(_front_mat, _front_cache[key] as Texture2D)
		_front_bake_pending = false
		return
	if not _front_bake_pending:
		return
	_front_bake_pending = false
	if DisplayServer.get_name() == "headless":
		return
	var template_data: TicketData = TicketData.new(1, theme_data.theme_id, theme_data.price)
	var plate: Control
	var bake_size: Vector2i = FACE_TEX_SIZE
	if _karrots:
		plate = KarrotsPrint.new(KarrotsPrint.Plate.COVER, template_data, theme_data)
		bake_size = FACE_TEX_SIZE
	elif _brew_pub_joe:
		plate = BrewPubJoePrint.new(BrewPubJoePrint.Plate.COVER, template_data, theme_data)
		bake_size = BrewPubJoePrint.BASE_SIZE
	elif _one_nation:
		plate = OneNationPrint.new(OneNationPrint.Plate.COVER, template_data, theme_data)
		bake_size = OneNationPrint.BASE_SIZE
	else:
		plate = _FrontFaceCanvas.new(theme_data, _bold_font, _regular_font)
		bake_size = FACE_TEX_SIZE
	# Reuse a persistent cached SubViewport directly (zero glReadPixels stall on flip).
	var live_tex: Texture2D = _get_or_create_persistent_plate_texture("cover:" + key, plate, bake_size)
	_apply_texture_to_face(_front_mat, live_tex)


func _update_front_serial_overlay() -> void:
	if ticket_data == null or theme_data == null or _front_face == null:
		return
	if not (_karrots or _brew_pub_joe or _one_nation):
		if _front_serial_root != null:
			_front_serial_root.visible = false
		return
	var serial_text: String = ""
	var serial_px: Rect2 = Rect2()
	var patch_color: Color = Color.WHITE
	var ink_color: Color = Color("#141218")
	var uid: int = ticket_data.ticket_uid
	if _karrots:
		serial_text = "H%06d" % ((uid + 634018) % 1000000)
		serial_px = Rect2(252.0, 750.0, 224.0, 44.0)
		patch_color = KarrotsPrint.YELLOW
		ink_color = KarrotsPrint.BLACK
	elif _brew_pub_joe:
		serial_text = "J%06d" % ((uid + 993193) % 1000000)
		serial_px = Rect2(134.0, 920.0, 342.0, 56.0)
		patch_color = BrewPubJoePrint.PAPER_WHITE
		ink_color = BrewPubJoePrint.INK
	elif _one_nation:
		serial_text = "F%06d" % ((uid + 571940) % 1000000)
		serial_px = Rect2(136.0, 912.0, 330.0, 60.0)
		patch_color = Color("#dff0fc")
		ink_color = OneNationPrint.INK

	if _front_serial_root == null:
		_front_serial_root = Node3D.new()
		_front_serial_root.name = "FrontSerialOverlay"
		_front_face.add_child(_front_serial_root)

		if _serial_patch_mesh == null:
			_serial_patch_mesh = QuadMesh.new()
			_serial_patch_mesh.size = Vector2.ONE
		var patch_mat: StandardMaterial3D = StandardMaterial3D.new()
		patch_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		patch_mat.albedo_color = patch_color
		_front_serial_patch = MeshInstance3D.new()
		_front_serial_patch.name = "SerialMaskPatch"
		_front_serial_patch.mesh = _serial_patch_mesh
		_front_serial_patch.material_override = patch_mat
		_front_serial_patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_front_serial_root.add_child(_front_serial_patch)

		_front_serial_label = Label3D.new()
		_front_serial_label.name = "SerialText"
		_front_serial_label.font = _serial_font
		_front_serial_label.font_size = 48
		_front_serial_label.outline_size = 0
		_front_serial_label.shaded = false
		_front_serial_label.position = Vector3(0.0, 0.0, 0.00018)
		_front_serial_root.add_child(_front_serial_label)

	var local_xy: Vector2 = _px_center_to_local(serial_px)
	var local_size: Vector2 = Vector2(
		(serial_px.size.x / float(_face_tex_size.x)) * _card_size.x,
		(serial_px.size.y / float(_face_tex_size.y)) * _card_size.y
	)
	_front_serial_local_xy = local_xy
	_front_serial_patch.scale = Vector3(local_size.x, local_size.y, 1.0)
	var pm: StandardMaterial3D = _front_serial_patch.material_override as StandardMaterial3D
	if pm != null:
		pm.albedo_color = patch_color
	_front_serial_label.text = serial_text
	_front_serial_label.modulate = ink_color
	var str_px: float = maxf(1.0, _serial_font.get_string_size(serial_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 48).x)
	_front_serial_label.pixel_size = minf((local_size.y * 0.78) / 48.0, (local_size.x * 0.90) / str_px)
	_front_serial_root.visible = true
	_update_front_serial_pose()


func _update_front_serial_pose() -> void:
	if _front_serial_root == null or not _front_serial_root.visible:
		return
	var bow: float = BOW * (1.0 - _flatness_amount)
	var y_norm: float = _front_serial_local_xy.y / 0.065
	var z_off: float = -bow * y_norm * y_norm + 0.00032
	var dz_dy: float = -2.0 * bow * _front_serial_local_xy.y / (0.065 * 0.065)
	_front_serial_root.position = Vector3(_front_serial_local_xy.x, _front_serial_local_xy.y, z_off)
	_front_serial_root.rotation = Vector3(-atan(dz_dy), 0.0, 0.0)


func _prepare_back_face() -> void:
	if ticket_data == null or theme_data == null:
		return
	if DisplayServer.get_name() == "headless":
		return
	var plate: Control
	var tex_size: Vector2i = FACE_TEX_SIZE
	if _karrots:
		plate = KarrotsPrint.new(KarrotsPrint.Plate.RESULT, ticket_data, theme_data)
		tex_size = FACE_TEX_SIZE
	elif _brew_pub_joe:
		plate = BrewPubJoePrint.new(BrewPubJoePrint.Plate.RESULT, ticket_data, theme_data)
		tex_size = BrewPubJoePrint.BASE_SIZE
	elif _one_nation:
		plate = OneNationPrint.new(OneNationPrint.Plate.RESULT, ticket_data, theme_data)
		tex_size = OneNationPrint.BASE_SIZE
	else:
		plate = _BackFaceCanvas.new(ticket_data, theme_data, _bold_font, _regular_font)
		tex_size = FACE_TEX_SIZE
	# Reuse a persistent SubViewport and bind its ViewportTexture directly (zero glReadPixels / CPU mipmaps).
	var vp: SubViewport = _acquire_pooled_back_viewport(plate, tex_size)
	_apply_texture_to_face(_back_mat, vp.get_texture())


func _build_strips() -> void:
	if ticket_data == null or theme_data == null:
		return
	var count: int = ticket_data.windows.size()
	if count <= 0:
		return

	var strip_tex: Texture2D = null
	var cache_key: String = theme_data.theme_id
	var pool_host: Node = _get_back_pool_host()
	if pool_host != self:
		var static_vps: Dictionary = pool_host.get_meta("static_vps", {}) as Dictionary
		if static_vps.has("strip:" + cache_key):
			var svp: SubViewport = static_vps["strip:" + cache_key] as SubViewport
			if is_instance_valid(svp):
				strip_tex = svp.get_texture()
	if strip_tex == null and _strip_cache.has(cache_key):
		var cached_v: Variant = _strip_cache[cache_key]
		if cached_v is ImageTexture:
			strip_tex = cached_v as Texture2D
		else:
			_strip_cache.erase(cache_key)

	var is_custom_print: bool = _karrots or _brew_pub_joe or _one_nation
	var rects: Array[Rect2] = BrewPubJoePrint.get_window_rects() if _brew_pub_joe else get_window_rects(count)
	var pad_x: float = 0.0 if is_custom_print else 10.0
	var pad_y: float = 0.0 if is_custom_print else 5.0

	for i: int in range(count):
		var rect: Rect2 = KarrotsPrint.WINDOW if _karrots else (OneNationPrint.WINDOW if _one_nation else rects[i])
		var strip_rect: Rect2 = Rect2(
			rect.position.x - pad_x,
			rect.position.y - pad_y,
			rect.size.x + pad_x * 2.0,
			rect.size.y + pad_y * 2.0
		)
		var local_pos: Vector2 = _px_center_to_local(strip_rect)
		var local_size: Vector2 = Vector2(
			(strip_rect.size.x / float(_face_tex_size.x)) * _card_size.x,
			(strip_rect.size.y / float(_face_tex_size.y)) * _card_size.y
		)

		var strip: PullTabStrip = PullTabStrip.new()
		strip.name = "PullTabStrip_%d" % i
		strip.position = Vector3(
			local_pos.x,
			local_pos.y,
			TICKET_THICKNESS * 0.5 + LIP
		)
		strip.setup(i, local_size, strip_tex, is_custom_print)
		_strips_root.add_child(strip)
		if i < MAX_SHADOW_WINDOWS:
			_shadow_rects[i] = Vector4(
				clampf(strip_rect.position.x / float(_face_tex_size.x), 0.0, 1.0),
				clampf(strip_rect.end.x / float(_face_tex_size.x), 0.0, 1.0),
				clampf(strip_rect.position.y / float(_face_tex_size.y), 0.0, 1.0),
				clampf(strip_rect.end.y / float(_face_tex_size.y), 0.0, 1.0)
			)
			_shadow_states[i] = Vector4(0.0, 1.0 if is_custom_print else -1.0, 0.5, _flatness_amount)
		strip.peel_updated.connect(_on_strip_peel_updated)
		strip.drag_ended.connect(_on_strip_drag_ended)
		strip.rip_breakthrough.connect(_on_strip_rip_breakthrough)
		strip.strip_opened.connect(_on_strip_opened)
		_strips.append(strip)

	_shadow_window_count = mini(count, MAX_SHADOW_WINDOWS)
	_sync_shadow_uniforms(true)

	if strip_tex == null:
		if _karrots:
			var plate: Control = KarrotsPrint.new(KarrotsPrint.Plate.TAB, ticket_data, theme_data)
			_bake_strip_texture(plate, cache_key)
		elif _brew_pub_joe:
			var plate: Control = BrewPubJoePrint.new(BrewPubJoePrint.Plate.TAB, ticket_data, theme_data)
			_bake_strip_texture(plate, cache_key)
		elif _one_nation:
			var plate: Control = OneNationPrint.new(OneNationPrint.Plate.TAB, ticket_data, theme_data)
			_bake_strip_texture(plate, cache_key)
		else:
			_bake_strip_texture(_StripCoverCanvas.new(theme_data, _bold_font), cache_key)


func _init_shadow_arrays() -> void:
	if _shadow_rects.size() != MAX_SHADOW_WINDOWS:
		_shadow_rects.resize(MAX_SHADOW_WINDOWS)
	if _shadow_states.size() != MAX_SHADOW_WINDOWS:
		_shadow_states.resize(MAX_SHADOW_WINDOWS)
	for i: int in range(MAX_SHADOW_WINDOWS):
		_shadow_rects[i] = Vector4.ZERO
		_shadow_states[i] = Vector4.ZERO


func _sync_shadow_uniforms(sync_rects: bool = false) -> void:
	if _back_mat == null:
		return
	_back_mat.set_shader_parameter("shadow_window_count", _shadow_window_count)
	if sync_rects:
		_back_mat.set_shader_parameter("shadow_rects", _shadow_rects)
	_back_mat.set_shader_parameter("shadow_states", _shadow_states)


func _is_flipping() -> bool:
	return _flip_tween != null and _flip_tween.is_valid()


func _compute_strip_lever_y(strip: PullTabStrip, grab_y: float) -> float:
	if strip == null:
		return clampf((0.5 - grab_y) * 2.0, -1.0, 1.0)
	var grab_local_y: float = strip.position.y + (0.5 - grab_y) * strip.strip_size.y
	return clampf(grab_local_y / maxf(_card_size.y * 0.45, 0.01), -1.0, 1.0)


func _on_strip_peel_updated(
	window_index: int,
	progress: float,
	velocity: float,
	grab_y: float,
	is_dragging_now: bool
) -> void:
	if window_index >= 0 and window_index < _shadow_window_count:
		var prev: Vector4 = _shadow_states[window_index]
		_shadow_states[window_index] = Vector4(progress, prev.y, grab_y, _flatness_amount)
		_sync_shadow_uniforms(false)

	if not is_dragging_now or is_showing_front or _flatness_amount >= 0.5 or _is_flipping():
		return

	var strip: PullTabStrip = get_strip(window_index)
	var pull_sign: float = -1.0 if (strip != null and strip.right_grip) else 1.0
	var lever_y: float = _compute_strip_lever_y(strip, grab_y)
	var tension: float = clampf(progress * 0.85 + minf(velocity * 0.12, 0.32), 0.0, 1.0)

	_active_drag_window = window_index
	_tilt_recoil_mode = false
	_tilt_active = true
	_tilt_target_rot = Vector3(
		lever_y * deg_to_rad(PULL_TILT_MAX_PITCH_DEG) * tension,
		pull_sign * deg_to_rad(PULL_TILT_MAX_YAW_DEG) * tension,
		-pull_sign * lever_y * deg_to_rad(PULL_TILT_MAX_ROLL_DEG) * tension
	)
	_tilt_target_pos = Vector3(
		pull_sign * PULL_SHIFT_MAX_X * tension,
		lever_y * PULL_SHIFT_MAX_Y * tension,
		PULL_SHIFT_MAX_Z * tension
	)


func _on_strip_drag_ended(window_index: int) -> void:
	if _active_drag_window != window_index:
		return
	_active_drag_window = -1
	_tilt_target_rot = Vector3.ZERO
	_tilt_target_pos = Vector3.ZERO


func _on_strip_rip_breakthrough(window_index: int, velocity: float, grab_y: float) -> void:
	if is_showing_front or _flatness_amount >= 0.5 or _is_flipping():
		return
	var strip: PullTabStrip = get_strip(window_index)
	var pull_sign: float = -1.0 if (strip != null and strip.right_grip) else 1.0
	var lever_y: float = _compute_strip_lever_y(strip, grab_y)
	var kick: float = clampf(0.55 + velocity * 0.14, 0.65, 1.25)

	_active_drag_window = -1
	_tilt_target_rot = Vector3.ZERO
	_tilt_target_pos = Vector3.ZERO
	_tilt_recoil_mode = true
	_tilt_active = true
	_tilt_rot_vel += Vector3(
		-lever_y * 0.20 * kick,
		-pull_sign * 0.54 * kick,
		pull_sign * lever_y * 0.32 * kick
	)
	_tilt_pos_vel += Vector3(
		-pull_sign * 0.028 * kick,
		-lever_y * 0.009 * kick,
		-0.015 * kick
	)


func _step_pull_tilt_spring(dt: float) -> void:
	var omega: float = TILT_SPRING_OMEGA_RECOIL if _tilt_recoil_mode else TILT_SPRING_OMEGA_DRAG
	var zeta: float = TILT_SPRING_ZETA_RECOIL if _tilt_recoil_mode else TILT_SPRING_ZETA_DRAG
	var substeps: int = 2
	var sub_dt: float = dt / float(substeps)
	var omega_sq: float = omega * omega
	var damp: float = 2.0 * zeta * omega

	for _s: int in range(substeps):
		var acc_rot: Vector3 = (_tilt_target_rot - _tilt_rot) * omega_sq - _tilt_rot_vel * damp
		_tilt_rot_vel += acc_rot * sub_dt
		_tilt_rot += _tilt_rot_vel * sub_dt

		var acc_pos: Vector3 = (_tilt_target_pos - _tilt_pos) * omega_sq - _tilt_pos_vel * damp
		_tilt_pos_vel += acc_pos * sub_dt
		_tilt_pos += _tilt_pos_vel * sub_dt

	var max_rot: float = deg_to_rad(3.2)
	_tilt_rot = Vector3(
		clampf(_tilt_rot.x, -max_rot, max_rot),
		clampf(_tilt_rot.y, -max_rot, max_rot),
		clampf(_tilt_rot.z, -max_rot, max_rot)
	)
	_tilt_pos = Vector3(
		clampf(_tilt_pos.x, -0.004, 0.004),
		clampf(_tilt_pos.y, -0.003, 0.003),
		clampf(_tilt_pos.z, -0.003, 0.003)
	)

	_card_pivot.rotation = _tilt_rot
	_card_pivot.position = _tilt_pos

	if (
		_active_drag_window == -1
		and _tilt_rot.length_squared() < 0.00000004
		and _tilt_rot_vel.length_squared() < 0.000004
		and _tilt_pos.length_squared() < 0.0000000004
		and _tilt_pos_vel.length_squared() < 0.00000004
	):
		_reset_pull_feedback(true)


func _reset_pull_feedback(reset_all_axes: bool) -> void:
	_active_drag_window = -1
	_tilt_rot = Vector3.ZERO
	_tilt_rot_vel = Vector3.ZERO
	_tilt_target_rot = Vector3.ZERO
	_tilt_pos = Vector3.ZERO
	_tilt_pos_vel = Vector3.ZERO
	_tilt_target_pos = Vector3.ZERO
	_tilt_recoil_mode = false
	_tilt_active = false
	if _card_pivot == null:
		return
	if reset_all_axes:
		_card_pivot.rotation = Vector3.ZERO
		_card_pivot.position = Vector3.ZERO
	else:
		_card_pivot.rotation.x = 0.0
		_card_pivot.rotation.z = 0.0
		_card_pivot.position.x = 0.0
		_card_pivot.position.y = 0.0


func _bake_canvas_to_material(
	canvas: Control,
	tex_size: Vector2i,
	target_mat: ShaderMaterial,
	cache_key: String,
	cache_dict: Dictionary
) -> void:
	if DisplayServer.get_name() == "headless":
		canvas.free()
		return
	var vp: SubViewport = _create_baker_viewport(canvas, tex_size)
	_apply_texture_to_face(target_mat, vp.get_texture())
	_finalize_viewport_bake(vp, func(baked: ImageTexture) -> void:
		if not cache_key.is_empty():
			cache_dict[cache_key] = baked
		if is_instance_valid(self) and target_mat != null:
			_apply_texture_to_face(target_mat, baked)
	)


func _bake_strip_texture(canvas: Control, cache_key: String) -> void:
	if DisplayServer.get_name() == "headless":
		canvas.free()
		return
	var target_size: Vector2i = STRIP_TEX_SIZE
	if _karrots:
		target_size = KarrotsPrint.TAB_SIZE
	elif _brew_pub_joe:
		target_size = BrewPubJoePrint.TAB_SIZE
	elif _one_nation:
		target_size = OneNationPrint.TAB_SIZE
	# Keep a single UPDATE_ONCE SubViewport per theme on the pool host (zero glReadPixels / CPU mipmaps).
	var live_tex: Texture2D = _get_or_create_persistent_plate_texture("strip:" + cache_key, canvas, target_size)
	for strip: PullTabStrip in _strips:
		if is_instance_valid(strip):
			strip.set_front_texture(live_tex)


func _get_or_create_persistent_plate_texture(plate_key: String, canvas: Control, tex_size: Vector2i) -> Texture2D:
	var pool_node: Node = _get_back_pool_host()
	var static_vps: Dictionary = pool_node.get_meta("static_vps", {}) as Dictionary
	if static_vps.has(plate_key):
		var existing_vp: SubViewport = static_vps[plate_key] as SubViewport
		if is_instance_valid(existing_vp):
			canvas.free()
			return existing_vp.get_texture()
	var vp: SubViewport = SubViewport.new()
	vp.name = "CachedPlateVP_%s" % plate_key.replace(":", "_")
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
	pool_node.add_child(vp)
	if pool_node != self:
		static_vps[plate_key] = vp
		pool_node.set_meta("static_vps", static_vps)
	else:
		_active_bakers.append(vp)
	return vp.get_texture()


func _get_back_pool_host() -> Node:
	var host_parent: Node = get_parent()
	if host_parent == null:
		return self
	var pool_node: Node = host_parent.get_node_or_null(NodePath(BACK_POOL_NODE_NAME))
	if pool_node == null:
		pool_node = Node.new()
		pool_node.name = BACK_POOL_NODE_NAME
		pool_node.set_meta("slots", [])
		pool_node.set_meta("clock", 0)
		host_parent.add_child(pool_node)
	return pool_node


func _acquire_pooled_back_viewport(canvas: Control, tex_size: Vector2i) -> SubViewport:
	_release_pooled_back_viewport()
	var pool_node: Node = _get_back_pool_host()
	if pool_node == self:
		return _create_baker_viewport(canvas, tex_size)

	var slots: Array = pool_node.get_meta("slots", []) as Array
	var clock: int = int(pool_node.get_meta("clock", 0)) + 1
	pool_node.set_meta("clock", clock)

	var chosen: Dictionary = {}
	var free_any: Dictionary = {}
	var oldest: Dictionary = {}
	var oldest_tick: int = 2147483647

	for s_v: Variant in slots:
		var slot: Dictionary = s_v as Dictionary
		var vp: SubViewport = slot.get("vp") as SubViewport
		if not is_instance_valid(vp):
			continue
		var owner_id: int = int(slot.get("owner_id", 0))
		var owner_obj: Object = instance_from_id(owner_id) if owner_id != 0 else null
		var is_free: bool = owner_obj == null or not is_instance_valid(owner_obj)
		if is_free:
			slot["owner_id"] = 0
			if vp.size == tex_size:
				chosen = slot
				break
			if free_any.is_empty():
				free_any = slot
		var tick: int = int(slot.get("last_used", 0))
		if tick < oldest_tick:
			oldest_tick = tick
			oldest = slot

	if chosen.is_empty() and not free_any.is_empty():
		chosen = free_any

	if chosen.is_empty():
		if slots.size() < BACK_POOL_MAX_SIZE:
			var new_vp: SubViewport = SubViewport.new()
			new_vp.name = "BackPoolVP_%d" % slots.size()
			new_vp.size = tex_size
			new_vp.transparent_bg = false
			new_vp.disable_3d = true
			new_vp.gui_disable_input = true
			new_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			new_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
			new_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			pool_node.add_child(new_vp)
			chosen = {
				"vp": new_vp,
				"owner_id": 0,
				"last_used": 0,
			}
			slots.append(chosen)
			pool_node.set_meta("slots", slots)
		else:
			chosen = oldest

	var vp: SubViewport = chosen["vp"] as SubViewport
	for old_child: Node in vp.get_children():
		vp.remove_child(old_child)
		old_child.queue_free()
	if vp.size != tex_size:
		vp.size = tex_size
	canvas.position = Vector2.ZERO
	canvas.size = Vector2(tex_size)
	vp.add_child(canvas)
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE

	chosen["owner_id"] = get_instance_id()
	chosen["last_used"] = clock
	_pooled_back_slot = chosen
	return vp


func _release_pooled_back_viewport() -> void:
	if _pooled_back_slot.is_empty():
		return
	if int(_pooled_back_slot.get("owner_id", 0)) == get_instance_id():
		_pooled_back_slot["owner_id"] = 0
		var vp: SubViewport = _pooled_back_slot.get("vp") as SubViewport
		if is_instance_valid(vp):
			for old_child: Node in vp.get_children():
				vp.remove_child(old_child)
				old_child.queue_free()
	_pooled_back_slot = {}


func _create_baker_viewport(canvas: Control, tex_size: Vector2i) -> SubViewport:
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
	return vp


func _finalize_viewport_bake(vp: SubViewport, on_baked: Callable) -> void:
	await RenderingServer.frame_post_draw
	if not is_instance_valid(self) or not is_instance_valid(vp):
		return
	await RenderingServer.frame_post_draw
	if not is_instance_valid(self) or not is_instance_valid(vp):
		return
	var tex: ViewportTexture = vp.get_texture()
	if tex != null:
		var img: Image = tex.get_image()
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			var baked: ImageTexture = ImageTexture.create_from_image(img)
			on_baked.call(baked)
	_active_bakers.erase(vp)
	vp.queue_free()


func _on_strip_opened(window_index: int) -> void:
	if ticket_data == null or window_index < 0 or window_index >= ticket_data.windows.size():
		return
	var window: Dictionary = ticket_data.windows[window_index]
	if bool(window.get("is_opened", false)):
		return
	window["is_opened"] = true
	var payout: int = int(window.get("payout", 0))
	var near_miss: bool = bool(window.get("is_near_miss", false))
	if payout > 0:
		play_win_pulse(payout >= ticket_data.price * 10)
	window_opened.emit(window_index, payout, near_miss)
	if not _all_emitted and ticket_data.is_fully_opened():
		_all_emitted = true
		all_windows_opened.emit(ticket_data)


func _clear_strips() -> void:
	for strip: PullTabStrip in _strips:
		if is_instance_valid(strip):
			strip.queue_free()
	_strips.clear()


func _clear_patch_tape() -> void:
	if _patch_tape_tween != null and _patch_tape_tween.is_valid():
		_patch_tape_tween.kill()
	_patch_tape_tween = null
	if _patch_tape_node != null and is_instance_valid(_patch_tape_node):
		_patch_tape_node.queue_free()
	_patch_tape_node = null
	_patch_tape_local_xy = Vector2.ZERO


func has_near_miss_tape_patch() -> bool:
	return _patch_tape_node != null and is_instance_valid(_patch_tape_node)


func _compute_patch_surface_z(local_y: float) -> float:
	var bow: float = BOW * (1.0 - _flatness_amount)
	var y_norm: float = local_y / 0.065
	return TICKET_THICKNESS * 0.5 + LIP + 0.00048 + bow * y_norm * y_norm


func _compute_patch_surface_slope(local_y: float) -> float:
	var bow: float = BOW * (1.0 - _flatness_amount)
	var dz_dy: float = 2.0 * bow * local_y / (0.065 * 0.065)
	return -atan(dz_dy)


## 定位听牌窗口第 3 格图案（或对应主题右侧错位数字）在 _card_pivot 本地坐标中的精准贴胶带目标。
func get_near_miss_patch_target() -> Dictionary:
	var win_idx: int = 0
	if ticket_data != null:
		for i: int in range(ticket_data.windows.size()):
			if bool(ticket_data.windows[i].get("is_near_miss", false)):
				win_idx = i
				break

	var target_px: Rect2
	if _karrots:
		var w: Rect2 = KarrotsPrint.WINDOW
		var cx: float = w.position.x + w.size.x * 0.72
		var cy: float = w.position.y + w.size.y * 0.50
		target_px = Rect2(cx - 88.0, cy - 64.0, 176.0, 128.0)
	elif _one_nation:
		var w: Rect2 = OneNationPrint.WINDOW
		var cx: float = w.position.x + w.size.x * 0.70
		var cy: float = w.position.y + w.size.y * 0.49
		target_px = Rect2(cx - 88.0, cy - 66.0, 176.0, 132.0)
	elif _brew_pub_joe:
		var rects: Array[Rect2] = BrewPubJoePrint.get_window_rects()
		var rect: Rect2 = rects[clampi(win_idx, 0, rects.size() - 1)]
		var tw: float = rect.size.x * 0.44
		var th: float = rect.size.y * 0.64
		var cx: float = rect.position.x + rect.size.x * 0.72
		var cy: float = rect.position.y + rect.size.y * 0.50
		target_px = Rect2(cx - tw * 0.5, cy - th * 0.5, tw, th)
	else:
		var count: int = ticket_data.windows.size() if ticket_data != null and not ticket_data.windows.is_empty() else 1
		var rects: Array[Rect2] = get_window_rects(count)
		var rect: Rect2 = rects[clampi(win_idx, 0, rects.size() - 1)]
		var payout_w: float = 112.0
		var slots_w: float = rect.size.x - payout_w - 14.0
		var slot_w: float = slots_w / 3.0
		var cx: float = rect.position.x + 8.0 + slot_w * 2.5
		var cy: float = rect.position.y + rect.size.y * 0.47
		var tw: float = slot_w * 1.24
		var th: float = minf(rect.size.y * 0.70, slot_w * 0.86)
		target_px = Rect2(cx - tw * 0.5, cy - th * 0.5, tw, th)

	var local_xy: Vector2 = _px_center_to_local(target_px)
	var local_size: Vector2 = Vector2(
		(target_px.size.x / float(_face_tex_size.x)) * _card_size.x,
		(target_px.size.y / float(_face_tex_size.y)) * _card_size.y
	)
	return {
		"window_index": win_idx,
		"local_xy": local_xy,
		"size": local_size,
	}


## 在听牌未中奖票面的第 3 格上执行 3D 锯齿琥珀老千胶带飞贴演出，并永久粘附于 _card_pivot 随票结算。
func apply_near_miss_tape_patch(origin_world_pos: Vector3, is_crit: bool = false, fast_mode: bool = false) -> Node3D:
	if _card_pivot == null:
		return null
	_clear_patch_tape()
	var target: Dictionary = get_near_miss_patch_target()
	var local_xy: Vector2 = target["local_xy"] as Vector2
	var patch_size: Vector2 = target["size"] as Vector2
	_patch_tape_local_xy = local_xy
	var uid_seed: int = ticket_data.ticket_uid if ticket_data != null else 1
	var tilt_sign: float = -1.0 if (uid_seed % 2 == 0) else 1.0
	_patch_tape_tilt_z = tilt_sign * deg_to_rad(5.2 + float(uid_seed % 4) * 0.8)

	var tape: Node3D = ShopProps.new().build_ticket_patch_tape(patch_size.x, patch_size.y, is_crit)
	_card_pivot.add_child(tape)
	_patch_tape_node = tape

	var final_pos: Vector3 = Vector3(local_xy.x, local_xy.y, _compute_patch_surface_z(local_xy.y))
	var final_rot: Vector3 = Vector3(_compute_patch_surface_slope(local_xy.y), 0.0, _patch_tape_tilt_z)

	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		tape.position = final_pos
		tape.rotation = final_rot
		tape.scale = Vector3.ONE
		return tape

	var start_local: Vector3 = _card_pivot.to_local(origin_world_pos)
	var mid_pos: Vector3 = start_local.lerp(final_pos, 0.56) + Vector3(0.0, 0.018, 0.055)
	var approach_pos: Vector3 = final_pos + Vector3(0.0, 0.002, 0.014)
	var start_rot: Vector3 = Vector3(0.42, -0.35, _patch_tape_tilt_z + 0.32 * tilt_sign)

	tape.position = start_local
	tape.rotation = start_rot
	tape.scale = Vector3(0.45, 0.45, 1.0)

	var fly_time: float = 0.14 if fast_mode else 0.22
	var press_time: float = 0.045 if fast_mode else 0.065
	var settle_time: float = 0.055 if fast_mode else 0.085

	_patch_tape_tween = create_tween()
	_patch_tape_tween.tween_method(
		func(t: float) -> void:
			if not is_instance_valid(tape):
				return
			var inv: float = 1.0 - t
			tape.position = inv * inv * start_local + 2.0 * inv * t * mid_pos + t * t * approach_pos
			tape.rotation = start_rot.lerp(final_rot, smoothstep(0.0, 1.0, t))
			var s: float = lerpf(0.55, 1.06, smoothstep(0.0, 1.0, t))
			tape.scale = Vector3(s, s, 1.0),
		0.0,
		1.0,
		fly_time
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_patch_tape_tween.tween_property(tape, "position", final_pos, press_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_patch_tape_tween.parallel().tween_property(tape, "scale", Vector3(1.07, 0.94, 1.0), press_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_patch_tape_tween.tween_property(tape, "scale", Vector3.ONE, settle_time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return tape


func _clear_active_bakers() -> void:
	for vp: SubViewport in _active_bakers:
		if is_instance_valid(vp):
			vp.queue_free()
	_active_bakers.clear()


func _px_center_to_local(rect: Rect2) -> Vector2:
	var cx: float = rect.position.x + rect.size.x * 0.5
	var cy: float = rect.position.y + rect.size.y * 0.5
	return Vector2(
		(cx / float(_face_tex_size.x) - 0.5) * _card_size.x,
		(0.5 - cy / float(_face_tex_size.y)) * _card_size.y
	)


static func get_window_rects(window_count: int) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var count: int = clampi(window_count, 1, 5)
	var left: float = 42.0
	var width: float = 428.0
	var zone_top: float = 172.0
	var zone_bottom: float = 736.0
	var zone_height: float = zone_bottom - zone_top

	var row_height: float = 196.0
	var gap: float = 0.0
	match count:
		1:
			row_height = 204.0
			gap = 0.0
		2:
			row_height = 170.0
			gap = 34.0
		3:
			row_height = 148.0
			gap = 28.0
		4:
			row_height = 118.0
			gap = 20.0
		5:
			row_height = 96.0
			gap = 15.0

	var total_h: float = float(count) * row_height + float(count - 1) * gap
	var start_y: float = zone_top + (zone_height - total_h) * 0.5
	for i: int in range(count):
		var y: float = start_y + float(i) * (row_height + gap)
		rects.append(Rect2(left, y, width, row_height))
	return rects


static func _ensure_fonts() -> void:
	if _bold_font != null:
		return
	var names: PackedStringArray = PackedStringArray([
		"Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Segoe UI", "Arial"
	])
	_bold_font = SystemFont.new()
	_bold_font.font_names = names
	_bold_font.font_weight = 800
	_regular_font = SystemFont.new()
	_regular_font.font_names = names
	_regular_font.font_weight = 600
	_serial_font = SystemFont.new()
	_serial_font.font_names = PackedStringArray(["Consolas", "Courier New", "DejaVu Sans Mono", "Arial"])
	_serial_font.font_weight = 700


static func draw_symbol_icon(canvas: CanvasItem, symbol_id: String, center: Vector2, radius: float) -> void:
	var ink: Color = Color("#1e1622")
	var lw: float = maxf(2.0, radius * 0.095)
	match symbol_id:
		"carrot":
			var body: PackedVector2Array = PackedVector2Array([
				center + Vector2(-radius * 0.42, -radius * 0.42),
				center + Vector2(radius * 0.42, -radius * 0.42),
				center + Vector2(0.0, radius * 0.88),
			])
			canvas.draw_colored_polygon(body, Color("#ff7c1f"))
			canvas.draw_polyline(PackedVector2Array([body[0], body[1], body[2], body[0]]), ink, lw, true)
			canvas.draw_line(center + Vector2(-radius * 0.22, -radius * 0.12), center + Vector2(radius * 0.14, -radius * 0.12), Color("#c6480d"), lw * 0.9, true)
			canvas.draw_line(center + Vector2(-radius * 0.14, radius * 0.18), center + Vector2(radius * 0.12, radius * 0.18), Color("#c6480d"), lw * 0.9, true)
			for leaf_x: float in [-0.26, 0.0, 0.26]:
				var leaf: PackedVector2Array = PackedVector2Array([
					center + Vector2(0.0, -radius * 0.40),
					center + Vector2(leaf_x * radius - radius * 0.13, -radius * 0.84),
					center + Vector2(leaf_x * radius + radius * 0.13, -radius * 0.84),
				])
				canvas.draw_colored_polygon(leaf, Color("#49b638"))
				canvas.draw_polyline(PackedVector2Array([leaf[0], leaf[1], leaf[2], leaf[0]]), ink, lw * 0.75, true)
		"corn":
			var cob: Rect2 = Rect2(center - Vector2(radius * 0.34, radius * 0.72), Vector2(radius * 0.68, radius * 1.38))
			canvas.draw_rect(cob, Color("#ffd438"), true)
			canvas.draw_rect(cob, ink, false, lw)
			for row: int in range(4):
				var y: float = cob.position.y + cob.size.y * (float(row) + 0.5) / 4.0
				canvas.draw_line(Vector2(cob.position.x + 2.0, y), Vector2(cob.end.x - 2.0, y), Color("#d48b13"), lw * 0.65)
			canvas.draw_line(Vector2(center.x, cob.position.y + 2.0), Vector2(center.x, cob.end.y - 2.0), Color("#d48b13"), lw * 0.65)
			var left_husk: PackedVector2Array = PackedVector2Array([
				center + Vector2(-radius * 0.34, radius * 0.68),
				center + Vector2(-radius * 0.78, -radius * 0.08),
				center + Vector2(-radius * 0.10, radius * 0.68),
			])
			var right_husk: PackedVector2Array = PackedVector2Array([
				center + Vector2(radius * 0.34, radius * 0.68),
				center + Vector2(radius * 0.78, -radius * 0.08),
				center + Vector2(radius * 0.10, radius * 0.68),
			])
			canvas.draw_colored_polygon(left_husk, Color("#56b53f"))
			canvas.draw_colored_polygon(right_husk, Color("#479d33"))
			canvas.draw_polyline(PackedVector2Array([left_husk[0], left_husk[1], left_husk[2], left_husk[0]]), ink, lw * 0.8, true)
			canvas.draw_polyline(PackedVector2Array([right_husk[0], right_husk[1], right_husk[2], right_husk[0]]), ink, lw * 0.8, true)
		"pea":
			var pod: PackedVector2Array = PackedVector2Array([
				center + Vector2(-radius * 0.82, radius * 0.12),
				center + Vector2(-radius * 0.35, -radius * 0.44),
				center + Vector2(radius * 0.35, -radius * 0.44),
				center + Vector2(radius * 0.82, radius * 0.12),
				center + Vector2(radius * 0.36, radius * 0.52),
				center + Vector2(-radius * 0.36, radius * 0.52),
			])
			canvas.draw_colored_polygon(pod, Color("#3a9630"))
			canvas.draw_polyline(_closed(pod), ink, lw, true)
			for px: float in [-0.36, 0.0, 0.36]:
				var pc: Vector2 = center + Vector2(px * radius, radius * 0.04)
				canvas.draw_circle(pc, radius * 0.23, Color("#96eb4b"))
				canvas.draw_arc(pc, radius * 0.23, 0.0, TAU, 16, ink, lw * 0.75, true)
				canvas.draw_circle(pc + Vector2(-radius * 0.07, -radius * 0.07), radius * 0.06, Color.WHITE)
		"tomato":
			var tc: Vector2 = center + Vector2(0.0, radius * 0.10)
			canvas.draw_circle(tc, radius * 0.68, Color("#e82c2c"))
			canvas.draw_arc(tc, radius * 0.68, 0.0, TAU, 24, ink, lw, true)
			canvas.draw_circle(tc + Vector2(-radius * 0.24, -radius * 0.20), radius * 0.14, Color("#ff8a8a"))
			var stem: PackedVector2Array = PackedVector2Array([
				center + Vector2(0.0, -radius * 0.84),
				center + Vector2(radius * 0.14, -radius * 0.54),
				center + Vector2(radius * 0.44, -radius * 0.48),
				center + Vector2(radius * 0.12, -radius * 0.34),
				center + Vector2(0.0, -radius * 0.20),
				center + Vector2(-radius * 0.12, -radius * 0.34),
				center + Vector2(-radius * 0.44, -radius * 0.48),
				center + Vector2(-radius * 0.14, -radius * 0.54),
			])
			canvas.draw_colored_polygon(stem, Color("#3ea832"))
			canvas.draw_polyline(_closed(stem), ink, lw * 0.7, true)
		"pepper":
			var chili: PackedVector2Array = PackedVector2Array([
				center + Vector2(-radius * 0.18, -radius * 0.58),
				center + Vector2(radius * 0.42, -radius * 0.44),
				center + Vector2(radius * 0.52, radius * 0.16),
				center + Vector2(radius * 0.06, radius * 0.82),
				center + Vector2(-radius * 0.56, radius * 0.70),
				center + Vector2(-radius * 0.08, radius * 0.36),
				center + Vector2(-radius * 0.10, -radius * 0.10),
			])
			canvas.draw_colored_polygon(chili, Color("#e6241f"))
			canvas.draw_polyline(_closed(chili), ink, lw, true)
			canvas.draw_line(center + Vector2(radius * 0.12, -radius * 0.52), center + Vector2(radius * 0.26, -radius * 0.86), Color("#3ea832"), lw * 1.4, true)
		"gold":
			for bar: Array in [
				[Vector2(-0.42, 0.28), Color("#ffcb2e")],
				[Vector2(0.42, 0.28), Color("#f2ac16")],
				[Vector2(0.0, -0.22), Color("#ffe45e")],
			]:
				var off: Vector2 = (bar[0] as Vector2) * radius
				var c: Color = bar[1] as Color
				var pts: PackedVector2Array = PackedVector2Array([
					center + off + Vector2(-radius * 0.34, -radius * 0.24),
					center + off + Vector2(radius * 0.34, -radius * 0.24),
					center + off + Vector2(radius * 0.46, radius * 0.24),
					center + off + Vector2(-radius * 0.46, radius * 0.24),
				])
				canvas.draw_colored_polygon(pts, c)
				canvas.draw_polyline(_closed(pts), ink, lw, true)
				canvas.draw_line(center + off + Vector2(-radius * 0.22, -radius * 0.10), center + off + Vector2(radius * 0.20, -radius * 0.10), Color.WHITE, lw * 0.8, true)
		"pickaxe":
			canvas.draw_line(center + Vector2(-radius * 0.62, radius * 0.68), center + Vector2(radius * 0.45, -radius * 0.40), Color("#9e5a2b"), lw * 2.4, true)
			canvas.draw_line(center + Vector2(-radius * 0.62, radius * 0.68), center + Vector2(radius * 0.45, -radius * 0.40), ink, lw * 0.6, true)
			var head: PackedVector2Array = PackedVector2Array([
				center + Vector2(-radius * 0.52, -radius * 0.72),
				center + Vector2(radius * 0.14, -radius * 0.62),
				center + Vector2(radius * 0.64, -radius * 0.14),
				center + Vector2(radius * 0.76, radius * 0.50),
				center + Vector2(radius * 0.40, radius * 0.16),
				center + Vector2(radius * 0.08, -radius * 0.24),
				center + Vector2(-radius * 0.22, -radius * 0.44),
			])
			canvas.draw_colored_polygon(head, Color("#60b8e8"))
			canvas.draw_polyline(_closed(head), ink, lw, true)
		"gem":
			var outer: PackedVector2Array = PackedVector2Array([
				center + Vector2(0.0, -radius * 0.82),
				center + Vector2(radius * 0.64, -radius * 0.30),
				center + Vector2(radius * 0.50, radius * 0.56),
				center + Vector2(0.0, radius * 0.84),
				center + Vector2(-radius * 0.50, radius * 0.56),
				center + Vector2(-radius * 0.64, -radius * 0.30),
			])
			canvas.draw_colored_polygon(outer, Color("#1fd18b"))
			var inner: PackedVector2Array = PackedVector2Array([
				center + Vector2(0.0, -radius * 0.48),
				center + Vector2(radius * 0.34, -radius * 0.16),
				center + Vector2(0.0, radius * 0.48),
				center + Vector2(-radius * 0.34, -radius * 0.16),
			])
			canvas.draw_colored_polygon(inner, Color("#8effce"))
			canvas.draw_polyline(_closed(outer), ink, lw, true)
		"mine_cart":
			var tub: PackedVector2Array = PackedVector2Array([
				center + Vector2(-radius * 0.76, -radius * 0.16),
				center + Vector2(radius * 0.76, -radius * 0.16),
				center + Vector2(radius * 0.56, radius * 0.44),
				center + Vector2(-radius * 0.56, radius * 0.44),
			])
			var ore: PackedVector2Array = PackedVector2Array([
				center + Vector2(-radius * 0.58, -radius * 0.16),
				center + Vector2(-radius * 0.28, -radius * 0.56),
				center + Vector2(radius * 0.06, -radius * 0.68),
				center + Vector2(radius * 0.42, -radius * 0.48),
				center + Vector2(radius * 0.58, -radius * 0.16),
			])
			canvas.draw_colored_polygon(ore, Color("#ffd53d"))
			canvas.draw_polyline(_closed(ore), ink, lw * 0.85, true)
			canvas.draw_colored_polygon(tub, Color("#5a647a"))
			canvas.draw_polyline(_closed(tub), ink, lw, true)
			for wx: float in [-0.36, 0.36]:
				var wc: Vector2 = center + Vector2(wx * radius, radius * 0.56)
				canvas.draw_circle(wc, radius * 0.20, Color("#2c3040"))
				canvas.draw_circle(wc, radius * 0.08, Color("#d4a448"))
		"lantern":
			canvas.draw_arc(center + Vector2(0.0, -radius * 0.56), radius * 0.26, PI, TAU, 16, Color("#c78b2e"), lw * 1.1, true)
			var glass: Rect2 = Rect2(center + Vector2(-radius * 0.38, -radius * 0.36), Vector2(radius * 0.76, radius * 0.84))
			canvas.draw_rect(glass, Color("#ffe985"), true)
			canvas.draw_rect(glass, ink, false, lw)
			var flame: PackedVector2Array = PackedVector2Array([
				center + Vector2(0.0, -radius * 0.22),
				center + Vector2(radius * 0.18, radius * 0.18),
				center + Vector2(0.0, radius * 0.34),
				center + Vector2(-radius * 0.18, radius * 0.18),
			])
			canvas.draw_colored_polygon(flame, Color("#ff6f1c"))
			canvas.draw_rect(Rect2(center + Vector2(-radius * 0.48, -radius * 0.52), Vector2(radius * 0.96, radius * 0.18)), Color("#c78b2e"), true)
			canvas.draw_rect(Rect2(center + Vector2(-radius * 0.52, radius * 0.46), Vector2(radius * 1.04, radius * 0.22)), Color("#c78b2e"), true)
		"crown":
			var crown_pts: PackedVector2Array = PackedVector2Array([
				center + Vector2(-radius * 0.74, radius * 0.48),
				center + Vector2(-radius * 0.80, -radius * 0.34),
				center + Vector2(-radius * 0.34, radius * 0.04),
				center + Vector2(0.0, -radius * 0.66),
				center + Vector2(radius * 0.34, radius * 0.04),
				center + Vector2(radius * 0.80, -radius * 0.34),
				center + Vector2(radius * 0.74, radius * 0.48),
			])
			canvas.draw_colored_polygon(crown_pts, Color("#ffd12b"))
			canvas.draw_polyline(_closed(crown_pts), ink, lw, true)
			var band: Rect2 = Rect2(center + Vector2(-radius * 0.74, radius * 0.30), Vector2(radius * 1.48, radius * 0.24))
			canvas.draw_rect(band, Color("#c88412"), true)
			canvas.draw_rect(band, ink, false, lw * 0.8)
			canvas.draw_circle(center + Vector2(0.0, radius * 0.02), radius * 0.14, Color("#e82546"))
			canvas.draw_circle(center + Vector2(-radius * 0.42, radius * 0.14), radius * 0.10, Color("#35dbff"))
			canvas.draw_circle(center + Vector2(radius * 0.42, radius * 0.14), radius * 0.10, Color("#35dbff"))
		"diamond":
			var dia: PackedVector2Array = PackedVector2Array([
				center + Vector2(-radius * 0.46, -radius * 0.58),
				center + Vector2(radius * 0.46, -radius * 0.58),
				center + Vector2(radius * 0.80, -radius * 0.14),
				center + Vector2(0.0, radius * 0.80),
				center + Vector2(-radius * 0.80, -radius * 0.14),
			])
			canvas.draw_colored_polygon(dia, Color("#42dcff"))
			var facet: PackedVector2Array = PackedVector2Array([
				center + Vector2(-radius * 0.30, -radius * 0.58),
				center + Vector2(radius * 0.30, -radius * 0.58),
				center + Vector2(radius * 0.40, -radius * 0.14),
				center + Vector2(0.0, radius * 0.80),
				center + Vector2(-radius * 0.40, -radius * 0.14),
			])
			canvas.draw_colored_polygon(facet, Color("#a8f3ff"))
			canvas.draw_line(center + Vector2(-radius * 0.80, -radius * 0.14), center + Vector2(radius * 0.80, -radius * 0.14), ink, lw * 0.75, true)
			canvas.draw_polyline(_closed(dia), ink, lw, true)
		"ruby":
			var rub: PackedVector2Array = PackedVector2Array([
				center + Vector2(-radius * 0.38, -radius * 0.74),
				center + Vector2(radius * 0.38, -radius * 0.74),
				center + Vector2(radius * 0.74, -radius * 0.30),
				center + Vector2(radius * 0.74, radius * 0.30),
				center + Vector2(radius * 0.38, radius * 0.74),
				center + Vector2(-radius * 0.38, radius * 0.74),
				center + Vector2(-radius * 0.74, radius * 0.30),
				center + Vector2(-radius * 0.74, -radius * 0.30),
			])
			canvas.draw_colored_polygon(rub, Color("#d9143f"))
			var core: PackedVector2Array = PackedVector2Array([
				center + Vector2(-radius * 0.24, -radius * 0.42),
				center + Vector2(radius * 0.24, -radius * 0.42),
				center + Vector2(radius * 0.42, 0.0),
				center + Vector2(radius * 0.24, radius * 0.42),
				center + Vector2(-radius * 0.24, radius * 0.42),
				center + Vector2(-radius * 0.42, 0.0),
			])
			canvas.draw_colored_polygon(core, Color("#ff5b82"))
			canvas.draw_polyline(_closed(rub), ink, lw, true)
		"scepter":
			canvas.draw_line(center + Vector2(-radius * 0.56, radius * 0.74), center + Vector2(radius * 0.46, -radius * 0.42), Color("#f5c23b"), lw * 2.4, true)
			canvas.draw_line(center + Vector2(-radius * 0.56, radius * 0.74), center + Vector2(radius * 0.46, -radius * 0.42), ink, lw * 0.6, true)
			var orb_c: Vector2 = center + Vector2(radius * 0.40, -radius * 0.38)
			canvas.draw_circle(orb_c, radius * 0.32, Color("#9940ff"))
			canvas.draw_arc(orb_c, radius * 0.32, 0.0, TAU, 20, Color("#ffd95c"), lw * 1.2, true)
			canvas.draw_circle(orb_c + Vector2(-radius * 0.10, -radius * 0.10), radius * 0.09, Color.WHITE)
		"star":
			var pts: PackedVector2Array = PackedVector2Array()
			for k: int in range(10):
				var angle: float = -PI * 0.5 + float(k) * PI / 5.0
				var r_k: float = radius * (0.82 if k % 2 == 0 else 0.36)
				pts.append(center + Vector2(cos(angle) * r_k, sin(angle) * r_k))
			canvas.draw_colored_polygon(pts, Color("#ffd836"))
			canvas.draw_polyline(_closed(pts), ink, lw, true)
		_:
			canvas.draw_circle(center, radius * 0.65, Color("#60b8ff"))
			canvas.draw_arc(center, radius * 0.65, 0.0, TAU, 20, ink, lw, true)


static func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = pts.duplicate()
	if not out.is_empty():
		out.append(out[0])
	return out


class _FrontFaceCanvas extends Control:
	var _theme: TicketThemeData
	var _bold: Font
	var _reg: Font

	func _init(print_theme: TicketThemeData, bold_font: Font, regular_font: Font) -> void:
		_theme = print_theme
		_bold = bold_font
		_reg = regular_font

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var primary: Color = _theme.primary_color
		var accent: Color = _theme.accent_color
		var deep: Color = primary.darkened(0.45)

		# Outer cream border & vibrant poster field
		draw_rect(Rect2(0.0, 0.0, w, h), Color("#f6efde"), true)
		draw_rect(Rect2(14.0, 14.0, w - 28.0, h - 28.0), deep, true)

		# Sunburst rays in top half
		var burst_center: Vector2 = Vector2(w * 0.5, 250.0)
		for i: int in range(16):
			var a0: float = TAU * float(i) / 16.0
			var a1: float = a0 + TAU / 32.0
			var poly: PackedVector2Array = PackedVector2Array([
				burst_center,
				burst_center + Vector2(cos(a0), sin(a0)) * 520.0,
				burst_center + Vector2(cos(a1), sin(a1)) * 520.0,
			])
			draw_colored_polygon(poly, primary.lightened(0.10))

		# Re-mask outer cream frame cleanly over rays
		draw_rect(Rect2(0.0, 0.0, w, 16.0), Color("#f6efde"), true)
		draw_rect(Rect2(0.0, h - 16.0, w, 16.0), Color("#f6efde"), true)
		draw_rect(Rect2(0.0, 0.0, 16.0, h), Color("#f6efde"), true)
		draw_rect(Rect2(w - 16.0, 0.0, 16.0, h), Color("#f6efde"), true)
		draw_rect(Rect2(16.0, 16.0, w - 32.0, h - 32.0), Color("#ffd966"), false, 4.0)

		# Top banner
		draw_rect(Rect2(24.0, 26.0, w - 48.0, 118.0), Color("#1b1326"), true)
		draw_rect(Rect2(24.0, 26.0, w - 48.0, 118.0), Color("#ffd966"), false, 3.0)
		draw_string(_bold, Vector2(36.0, 90.0), _theme.display_name, HORIZONTAL_ALIGNMENT_LEFT, 310.0, 48, Color("#fff7db"))
		var subtitle: String = str(Ticket3D.THEME_SUBTITLES.get(_theme.theme_id, _theme.theme_id.to_upper()))
		draw_string(_bold, Vector2(38.0, 128.0), "%s  ·  %d 窗拉片" % [subtitle, _theme.window_count], HORIZONTAL_ALIGNMENT_LEFT, 320.0, 22, Color("#ffd966"))

		# Price medallion
		var badge_c: Vector2 = Vector2(w - 84.0, 85.0)
		draw_circle(badge_c, 46.0, accent)
		draw_arc(badge_c, 46.0, 0.0, TAU, 28, Color("#fff6d1"), 4.0, true)
		draw_string(_bold, Vector2(badge_c.x - 44.0, badge_c.y + 16.0), "$%d" % _theme.price, HORIZONTAL_ALIGNMENT_CENTER, 88.0, 42, Color.WHITE)

		# Hero jackpot icon medallion
		var hero_symbol: String = _theme.symbols[0] if not _theme.symbols.is_empty() else "star"
		var top_payout: int = 0
		for tier: PrizeTier in _theme.prize_tiers:
			if tier.payout > top_payout:
				top_payout = tier.payout
				hero_symbol = tier.symbol_id
		var hero_c: Vector2 = Vector2(w * 0.5, 250.0)
		draw_circle(hero_c, 86.0, Color("#1b1326"))
		draw_arc(hero_c, 86.0, 0.0, TAU, 36, Color("#ffd966"), 5.0, true)
		Ticket3D.draw_symbol_icon(self, hero_symbol, hero_c, 64.0)
		draw_rect(Rect2(w * 0.5 - 120.0, 326.0, 240.0, 40.0), Color("#d92638"), true)
		draw_rect(Rect2(w * 0.5 - 120.0, 326.0, 240.0, 40.0), Color("#ffe27a"), false, 3.0)
		draw_string(_bold, Vector2(w * 0.5 - 120.0, 355.0), "WIN UP TO $%d!" % top_payout, HORIZONTAL_ALIGNMENT_CENTER, 240.0, 24, Color("#fffbe6"))

		# Payout table card
		var table_rect: Rect2 = Rect2(28.0, 386.0, w - 56.0, 376.0)
		draw_rect(table_rect, Color("#fbf6ea"), true)
		draw_rect(table_rect, Color("#1b1326"), false, 4.0)
		draw_rect(Rect2(table_rect.position.x, table_rect.position.y, table_rect.size.x, 48.0), Color("#1b1326"), true)
		draw_string(_bold, Vector2(table_rect.position.x, table_rect.position.y + 34.0), "赔率表  ·  PAYOUT TABLE", HORIZONTAL_ALIGNMENT_CENTER, table_rect.size.x, 24, Color("#ffd966"))

		var tiers: Array[PrizeTier] = _theme.prize_tiers
		var row_count: int = maxi(tiers.size(), 1)
		var rows_top: float = table_rect.position.y + 58.0
		var row_h: float = (table_rect.size.y - 68.0) / float(row_count)
		for i: int in range(tiers.size()):
			var tier: PrizeTier = tiers[i]
			var ry: float = rows_top + float(i) * row_h
			var r_rect: Rect2 = Rect2(table_rect.position.x + 12.0, ry + 3.0, table_rect.size.x - 24.0, row_h - 6.0)
			var row_bg: Color = Color("#fff0b5") if tier.is_jackpot else (Color("#f0e8d7") if i % 2 == 1 else Color("#ffffff"))
			draw_rect(r_rect, row_bg, true)
			draw_rect(r_rect, Color("#d4b97c") if tier.is_jackpot else Color("#dfd6c3"), false, 2.0)

			var cy: float = r_rect.position.y + r_rect.size.y * 0.5
			draw_string(_bold, Vector2(r_rect.position.x + 14.0, cy + 10.0), "3x", HORIZONTAL_ALIGNMENT_LEFT, 48.0, 26, Color("#241b2e"))
			Ticket3D.draw_symbol_icon(self, tier.symbol_id, Vector2(r_rect.position.x + 86.0, cy), minf(row_h * 0.36, 23.0))
			var sym_name: String = str(Ticket3D.SYMBOL_LABELS.get(tier.symbol_id, tier.symbol_id))
			draw_string(_reg, Vector2(r_rect.position.x + 124.0, cy + 9.0), sym_name, HORIZONTAL_ALIGNMENT_LEFT, 130.0, 22, Color("#3a3147"))

			var amount_color: Color = Color("#c81d25") if tier.is_jackpot else Color("#186a3b")
			draw_string(_bold, Vector2(r_rect.end.x - 150.0, cy + 11.0), "= $%d" % tier.payout, HORIZONTAL_ALIGNMENT_RIGHT, 136.0, 28, amount_color)

		# Footer
		draw_string(_bold, Vector2(0.0, h - 28.0), "右键翻面查看撕口  ·  RIGHT CLICK TO FLIP", HORIZONTAL_ALIGNMENT_CENTER, w, 20, Color("#fff5d6"))


class _BackFaceCanvas extends Control:
	var _data: TicketData
	var _theme: TicketThemeData
	var _bold: Font
	var _reg: Font

	func _init(data: TicketData, print_theme: TicketThemeData, bold_font: Font, regular_font: Font) -> void:
		_data = data
		_theme = print_theme
		_bold = bold_font
		_reg = regular_font

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var primary: Color = _theme.primary_color

		# Warm cardstock base
		draw_rect(Rect2(0.0, 0.0, w, h), Color("#f6f0e2"), true)
		draw_rect(Rect2(12.0, 12.0, w - 24.0, h - 24.0), primary, false, 6.0)
		draw_rect(Rect2(20.0, 20.0, w - 40.0, h - 40.0), Color("#d7cbb4"), false, 2.0)

		# Header strip
		var header_rect: Rect2 = Rect2(26.0, 26.0, w - 52.0, 126.0)
		draw_rect(header_rect, primary.darkened(0.22), true)
		draw_rect(header_rect, Color("#1f1628"), false, 3.0)
		draw_string(_bold, Vector2(42.0, 82.0), _theme.display_name, HORIZONTAL_ALIGNMENT_LEFT, 290.0, 42, Color("#fff9e6"))
		draw_string(_bold, Vector2(42.0, 124.0), "PULL TABS  ·  NO. %05d" % _data.ticket_uid, HORIZONTAL_ALIGNMENT_LEFT, 310.0, 21, Color("#ffe394"))

		# Price pill on header right
		var pill: Rect2 = Rect2(w - 134.0, 46.0, 92.0, 82.0)
		draw_rect(pill, Color("#1c1528"), true)
		draw_rect(pill, Color("#ffd966"), false, 3.0)
		draw_string(_bold, Vector2(pill.position.x, pill.position.y + 56.0), "$%d" % _data.price, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 42, Color("#ffd966"))

		# Reveal windows
		var rects: Array[Rect2] = Ticket3D.get_window_rects(_data.windows.size())
		var compact: bool = _data.windows.size() >= 5
		var show_sublabel: bool = _data.windows.size() <= 3

		for i: int in range(_data.windows.size()):
			var win_data: Dictionary = _data.windows[i]
			var rect: Rect2 = rects[i]
			var payout: int = int(win_data.get("payout", 0))
			var is_win: bool = payout > 0
			var symbols: Array = win_data.get("symbols", [])

			# Recessed cutout frame
			var bg: Color = Color("#fff2b2") if is_win else Color("#ffffff")
			var border: Color = Color("#d99200") if is_win else Color("#2f263b")
			draw_rect(rect, bg, true)
			draw_rect(rect, border, false, 4.0 if is_win else 3.0)

			# Subtle inner shadow band at top of window
			draw_rect(Rect2(rect.position.x + 3.0, rect.position.y + 3.0, rect.size.x - 6.0, 6.0), Color(0.0, 0.0, 0.0, 0.08), true)

			# 3 symbol columns + right payout box
			var payout_w: float = 112.0
			var slots_w: float = rect.size.x - payout_w - 14.0
			var slot_w: float = slots_w / 3.0
			var icon_radius: float = minf(slot_w * 0.34, rect.size.y * (0.37 if compact else 0.31))

			for col: int in range(mini(3, symbols.size())):
				var sym_id: String = str(symbols[col])
				var sx: float = rect.position.x + 8.0 + slot_w * (float(col) + 0.5)
				var sy: float = rect.position.y + rect.size.y * (0.50 if not show_sublabel else 0.43)
				if col > 0:
					var div_x: float = rect.position.x + 8.0 + slot_w * float(col)
					draw_line(Vector2(div_x, rect.position.y + 10.0), Vector2(div_x, rect.end.y - 10.0), Color("#e2d7c1"), 2.0)
				Ticket3D.draw_symbol_icon(self, sym_id, Vector2(sx, sy), icon_radius)
				if show_sublabel:
					var label: String = str(Ticket3D.SYMBOL_LABELS.get(sym_id, sym_id))
					draw_string(_reg, Vector2(sx - slot_w * 0.5, rect.end.y - 12.0), label, HORIZONTAL_ALIGNMENT_CENTER, slot_w, 19, Color("#2f263b"))

			# Payout box on the right
			var pay_rect: Rect2 = Rect2(rect.end.x - payout_w - 6.0, rect.position.y + 8.0, payout_w, rect.size.y - 16.0)
			if is_win:
				var jackpot: bool = payout >= _data.price * 50
				var big: bool = payout >= _data.price * 10
				draw_rect(pay_rect, Color("#d61f2c") if jackpot else (Color("#e07016") if big else Color("#1c8a47")), true)
				draw_rect(pay_rect, Color("#ffe373"), false, 3.0)
				var top_fs: int = 17 if compact else 20
				var amt_fs: int = 28 if compact else 34
				var tag: String = "JACKPOT!" if jackpot else ("BIG WIN!" if big else "WIN!")
				draw_string(_bold, Vector2(pay_rect.position.x, pay_rect.position.y + pay_rect.size.y * 0.37), tag, HORIZONTAL_ALIGNMENT_CENTER, pay_rect.size.x, top_fs, Color("#ffe373"))
				draw_string(_bold, Vector2(pay_rect.position.x, pay_rect.position.y + pay_rect.size.y * 0.80), "$%d" % payout, HORIZONTAL_ALIGNMENT_CENTER, pay_rect.size.x, amt_fs, Color.WHITE)
			else:
				draw_rect(pay_rect, Color("#ece5d6"), true)
				draw_rect(pay_rect, Color("#cfc4b0"), false, 2.0)
				draw_string(_bold, Vector2(pay_rect.position.x, pay_rect.position.y + pay_rect.size.y * 0.60), "$0", HORIZONTAL_ALIGNMENT_CENTER, pay_rect.size.x, 26 if compact else 30, Color("#8b8070"))

		# Extra decorative accents for 1-window tickets so the reveal face feels balanced.
		if _data.windows.size() == 1 and not rects.is_empty():
			var top_banner: Rect2 = Rect2(42.0, 198.0, w - 84.0, 64.0)
			draw_rect(top_banner, primary.darkened(0.08), true)
			draw_rect(top_banner, Color("#ffd966"), false, 3.0)
			draw_string(_bold, Vector2(top_banner.position.x, top_banner.position.y + 42.0), "★ 一撕定胜负 · SINGLE PULL ★", HORIZONTAL_ALIGNMENT_CENTER, top_banner.size.x, 24, Color("#fff7db"))

			var top_tier_payout: int = 0
			var top_tier_symbol: String = ""
			for tier: PrizeTier in _theme.prize_tiers:
				if tier.payout > top_tier_payout:
					top_tier_payout = tier.payout
					top_tier_symbol = tier.symbol_id
			var bot_card: Rect2 = Rect2(42.0, 636.0, w - 84.0, 74.0)
			draw_rect(bot_card, Color("#ede4cf"), true)
			draw_rect(bot_card, Color("#c9bba0"), false, 2.0)
			var sym_name: String = str(Ticket3D.SYMBOL_LABELS.get(top_tier_symbol, top_tier_symbol))
			draw_string(_bold, Vector2(bot_card.position.x, bot_card.position.y + 48.0), "头奖：3x %s = $%d" % [sym_name, top_tier_payout], HORIZONTAL_ALIGNMENT_CENTER, bot_card.size.x, 25, Color("#b82222"))

		# Footer
		draw_rect(Rect2(26.0, 750.0, w - 52.0, 52.0), Color("#231b30"), true)
		draw_string(_bold, Vector2(26.0, 784.0), "三连相同图案即中奖  ·  MATCH 3 TO WIN", HORIZONTAL_ALIGNMENT_CENTER, w - 52.0, 21, Color("#ffe699"))


class _StripCoverCanvas extends Control:
	var _theme: TicketThemeData
	var _bold: Font

	func _init(print_theme: TicketThemeData, bold_font: Font) -> void:
		_theme = print_theme
		_bold = bold_font

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var primary: Color = _theme.primary_color
		var dark: Color = primary.darkened(0.42)

		# Cardstock pull-tab strip base
		draw_rect(Rect2(0.0, 0.0, w, h), Color("#eadfc7"), true)
		draw_rect(Rect2(2.0, 2.0, w - 4.0, h - 4.0), Color("#b9a88a"), false, 2.0)

		# Theme top & bottom trim bars
		draw_rect(Rect2(0.0, 8.0, w, 14.0), primary, true)
		draw_rect(Rect2(0.0, h - 22.0, w, 14.0), primary, true)

		# Perforated cut lines along top & bottom edges
		for x: int in range(6, int(w) - 6, 18):
			draw_rect(Rect2(float(x), 1.0, 10.0, 5.0), Color("#7d6c56"), true)
			draw_rect(Rect2(float(x), h - 6.0, 10.0, 5.0), Color("#7d6c56"), true)

		# Left grip pull-tab handle
		draw_rect(Rect2(0.0, 8.0, 82.0, h - 16.0), Color("#d62828"), true)
		draw_rect(Rect2(78.0, 8.0, 5.0, h - 16.0), Color("#ffd966"), true)
		for gx: float in [20.0, 36.0, 52.0]:
			draw_rect(Rect2(gx, 28.0, 6.0, h - 56.0), Color("#ffe9b8"), true)

		# Bold OPEN HERE text
		draw_string(_bold, Vector2(96.0, h * 0.67), "OPEN HERE", HORIZONTAL_ALIGNMENT_LEFT, 260.0, 44, dark)

		# Crisp vector arrow (->)
		var ay: float = h * 0.50
		draw_rect(Rect2(354.0, ay - 9.0, 64.0, 18.0), Color("#d62828"), true)
		var head: PackedVector2Array = PackedVector2Array([
			Vector2(414.0, ay - 26.0),
			Vector2(458.0, ay),
			Vector2(414.0, ay + 26.0),
		])
		draw_colored_polygon(head, Color("#d62828"))

		# Right hinge crease indicator
		draw_line(Vector2(w - 18.0, 10.0), Vector2(w - 18.0, h - 10.0), Color("#9d8e77"), 3.0)
