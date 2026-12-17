extends Node3D
class_name TrashPile

## 桌面物理废票堆叠管理器：
## 未中奖票在持票位置生成逼真已撕开外观的轻量 RigidBody3D，朝正前方抛落桌中自然堆叠，
## 静止 2.5 秒后冻结为静态刚体，超过上限自动回收最早废票，零常驻 SubViewport。

const KarrotsPrint = preload("res://scripts/ticket/karrots_print.gd")
const BrewPubJoePrint = preload("res://scripts/ticket/brew_pub_joe_print.gd")
const OneNationPrint = preload("res://scripts/ticket/one_nation_print.gd")

@export var max_trash_count: int = 80
@export var freeze_still_seconds: float = 2.5

const TICKET_WIDTH: float = 0.090
const TICKET_HEIGHT: float = 0.130
const BREW_TICKET_WIDTH: float = 0.070
const BREW_TICKET_HEIGHT: float = 0.140
const CARD_VISUAL_THICKNESS: float = 0.0020
const CARD_COLLIDER_THICKNESS: float = 0.0045
const MIN_CARD_Y: float = 0.0016
const CLOSEUP_DISTANCE: float = 0.204
const CLOSEUP_VERTICAL_OFFSET: float = 0.010

const STILL_LINEAR_SPEED_SQ: float = 0.004
const STILL_ANGULAR_SPEED_SQ: float = 0.06
const GUARD_COLLISION_LAYER: int = 8
const HAND_CLEAR_SECONDS: float = 0.09

const TABLE_HALF_W: float = 0.75
const TABLE_HALF_D: float = 0.46
const BAKE_TEX_SIZE: Vector2i = Vector2i(256, 416)
const BREW_BAKE_TEX_SIZE: Vector2i = Vector2i(256, 512)
const KARROTS_VARIANT_COUNT: int = 3


class _TrashRecord extends RefCounted:
	var body: RigidBody3D
	var age: float = 0.0
	var still_time: float = 0.0
	var frozen: bool = false

	func _init(rigid_body: RigidBody3D) -> void:
		body = rigid_body


var _bold_font: SystemFont
var _reg_font: SystemFont
var _themes_by_id: Dictionary = {}
var _reveal_materials: Dictionary = {}
var _cover_materials: Dictionary = {}
var _karrots_reveal_variants: Array[StandardMaterial3D] = []
var _brew_reveal_variants: Array[StandardMaterial3D] = []
var _one_nation_reveal_variants: Array[StandardMaterial3D] = []

var _edge_mesh: BoxMesh
var _face_mesh: PlaneMesh
var _brew_edge_mesh: BoxMesh
var _brew_face_mesh: PlaneMesh
var _karrots_flap_mesh: BoxMesh
var _brew_flap_mesh: BoxMesh
var _one_nation_flap_mesh: BoxMesh
var _strip_flap_mesh: BoxMesh
var _edge_mat: StandardMaterial3D
var _karrots_flap_mat: StandardMaterial3D
var _strip_flap_mat: StandardMaterial3D
var _card_shape: BoxShape3D
var _brew_card_shape: BoxShape3D
var _physics_mat: PhysicsMaterial

var _default_spawn_transform: Transform3D = Transform3D.IDENTITY
var _entries: Array[_TrashRecord] = []
var _active_entries: Array[_TrashRecord] = []
var _at_table: bool = false
var _variant_cursor: int = 0


func _ready() -> void:
	_init_shared_resources()
	_compute_default_spawn_transform()
	_build_table_guards()
	_bake_realistic_templates()

	EventBus.ticket_finished.connect(_on_ticket_finished)
	EventBus.station_changed.connect(_on_station_changed)
	EventBus.trash_clear_requested.connect(clear_table)
	EventBus.game_reset.connect(_on_game_reset)

	set_physics_process(false)
	_sync_trash_count()


func _physics_process(delta: float) -> void:
	if _active_entries.is_empty():
		set_physics_process(false)
		return

	var i: int = _active_entries.size() - 1
	while i >= 0:
		var record: _TrashRecord = _active_entries[i]
		if record == null or not is_instance_valid(record.body):
			_active_entries.remove_at(i)
			i -= 1
			continue

		var body: RigidBody3D = record.body
		record.age += delta
		if body.collision_layer == 0 and record.age >= HAND_CLEAR_SECONDS:
			body.collision_layer = 1

		# 绿绒桌垫表层防穿模约束：防止薄卡片受物理容差影响下沉进桌垫并施加绒面摩擦阻尼。
		if body.position.y < MIN_CARD_Y:
			body.position = Vector3(
				clampf(body.position.x, -TABLE_HALF_W + 0.05, TABLE_HALF_W - 0.05),
				MIN_CARD_Y,
				clampf(body.position.z, -TABLE_HALF_D + 0.05, TABLE_HALF_D - 0.05)
			)
			var lv: Vector3 = body.linear_velocity
			lv.x *= 0.80
			lv.y = maxf(0.0, lv.y)
			lv.z *= 0.80
			body.linear_velocity = lv
			body.angular_velocity *= 0.72

		var is_settled_motion: bool = body.sleeping or (
			body.linear_velocity.length_squared() < STILL_LINEAR_SPEED_SQ
			and body.angular_velocity.length_squared() < STILL_ANGULAR_SPEED_SQ
		)
		if is_settled_motion and body.position.y < 0.50:
			record.still_time += delta
			if record.still_time >= freeze_still_seconds:
				_freeze_record(record)
				_active_entries.remove_at(i)
		else:
			record.still_time = 0.0
		i -= 1

	if _active_entries.is_empty():
		set_physics_process(false)


func _unhandled_key_input(event: InputEvent) -> void:
	if not _at_table or _entries.is_empty():
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.get_modifiers_mask() != 0:
		return
	if key.keycode == KEY_C:
		clear_table()
		get_viewport().set_input_as_handled()


func clear_table() -> void:
	var cleared_count: int = _entries.size()
	for record: _TrashRecord in _entries:
		if record != null and is_instance_valid(record.body):
			record.body.queue_free()
	_entries.clear()
	_active_entries.clear()
	set_physics_process(false)
	_sync_trash_count()
	if cleared_count > 0:
		EventBus.sfx_requested.emit("trash_clear", 1.0)
		EventBus.toast_requested.emit("已清理桌面 %d 张废票" % cleared_count, "normal")


func _on_game_reset() -> void:
	for record: _TrashRecord in _entries:
		if record != null and is_instance_valid(record.body):
			record.body.queue_free()
	_entries.clear()
	_active_entries.clear()
	set_physics_process(false)
	_sync_trash_count()


func get_trash_count() -> int:
	return _entries.size()


func get_active_physics_count() -> int:
	return _active_entries.size()


func _on_station_changed(station_name: String) -> void:
	_at_table = station_name == "table"


func _on_ticket_finished(ticket: TicketData) -> void:
	if ticket == null or ticket.total_payout != 0:
		return
	_spawn_trash_ticket(ticket)


func _spawn_trash_ticket(ticket: TicketData) -> void:
	var limit: int = maxi(1, max_trash_count)
	while _entries.size() >= limit:
		var oldest: _TrashRecord = _entries.pop_front()
		if oldest != null:
			_active_entries.erase(oldest)
			if is_instance_valid(oldest.body):
				oldest.body.queue_free()

	var body: RigidBody3D = _build_trash_rigidbody(ticket)
	var spawn_xform: Transform3D = _resolve_spawn_transform(ticket)
	# 将本地 XZ 平面卡面旋转至与 Ticket3D 持票 XY 平面一致。
	var card_basis: Basis = spawn_xform.basis * Basis(Vector3.RIGHT, PI * 0.5)
	body.transform = Transform3D(card_basis.orthonormalized(), spawn_xform.origin)
	add_child(body)

	# 朝正前方（-Z，桌垫中央）自然抛丢，附带轻微横向散落与翻滚角速度。
	var local_velocity: Vector3 = Vector3(
		randf_range(-0.56, 0.56),
		randf_range(0.16, 0.38),
		randf_range(-1.82, -1.16)
	)
	body.linear_velocity = global_transform.basis * local_velocity

	var local_spin: Vector3 = Vector3(
		randf_range(-3.2, 3.2),
		randf_range(-4.4, 4.4),
		randf_range(-2.6, 2.6)
	)
	body.angular_velocity = global_transform.basis * local_spin

	var record: _TrashRecord = _TrashRecord.new(body)
	_entries.append(record)
	_active_entries.append(record)
	set_physics_process(true)
	_sync_trash_count()


func _freeze_record(record: _TrashRecord) -> void:
	if record.frozen or not is_instance_valid(record.body):
		return
	record.frozen = true
	var body: RigidBody3D = record.body
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	body.freeze = true


func _build_trash_rigidbody(ticket: TicketData) -> RigidBody3D:
	var body: RigidBody3D = RigidBody3D.new()
	body.name = "TrashTicket_%d" % ticket.ticket_uid
	body.mass = 1.0
	body.continuous_cd = false
	body.can_sleep = true
	body.linear_damp = 2.4
	body.angular_damp = 3.2
	body.input_ray_pickable = false
	body.physics_material_override = _physics_mat
	body.collision_layer = 0
	body.collision_mask = 1 | GUARD_COLLISION_LAYER

	var is_slim: bool = ticket.theme_id == "brew_pub_joe" or ticket.theme_id == "one_nation_one_flag"

	var collider: CollisionShape3D = CollisionShape3D.new()
	collider.shape = _brew_card_shape if is_slim else _card_shape
	body.add_child(collider)

	# 卡纸边缘厚度本体
	var edge: MeshInstance3D = MeshInstance3D.new()
	edge.name = "CardEdge"
	edge.mesh = _brew_edge_mesh if is_slim else _edge_mesh
	edge.material_override = _edge_mat
	body.add_child(edge)

	# 顶面：真实已撕开的结果面（复用烘焙静态纹理，零 SubViewport）
	var top_face: MeshInstance3D = MeshInstance3D.new()
	top_face.name = "RevealFace"
	top_face.mesh = _brew_face_mesh if is_slim else _face_mesh
	top_face.material_override = _get_reveal_material(ticket.theme_id)
	top_face.position = Vector3(0.0, CARD_VISUAL_THICKNESS * 0.5 + 0.00015, 0.0)
	body.add_child(top_face)

	# 底面：真实封面印刷面（翻面落桌时同样呈现完整真票外观）
	var bottom_face: MeshInstance3D = MeshInstance3D.new()
	bottom_face.name = "CoverFace"
	bottom_face.mesh = _brew_face_mesh if is_slim else _face_mesh
	bottom_face.material_override = _get_cover_material(ticket.theme_id)
	bottom_face.position = Vector3(0.0, -CARD_VISUAL_THICKNESS * 0.5 - 0.00015, 0.0)
	bottom_face.rotation.z = PI
	body.add_child(bottom_face)

	# 还原真实撕开后的翻折拉片形态
	if ticket.theme_id == "karrots":
		# Karrots 单窗从右向左撕开，在左侧边缘留下深灰反折纸页
		var hinge: Node3D = Node3D.new()
		hinge.name = "TornFlapHinge"
		hinge.position = Vector3(-TICKET_WIDTH * 0.42, CARD_VISUAL_THICKNESS * 0.5 + 0.0004, 0.002)
		hinge.rotation = Vector3(0.0, randf_range(-0.04, 0.04), randf_range(-0.18, -0.05))
		body.add_child(hinge)

		var flap: MeshInstance3D = MeshInstance3D.new()
		flap.name = "TornFlap"
		flap.mesh = _karrots_flap_mesh
		flap.material_override = _karrots_flap_mat
		flap.position = Vector3(-0.025, 0.0, 0.0)
		hinge.add_child(flap)
	elif ticket.theme_id == "one_nation_one_flag":
		# One Nation, One Flag 单窗从右向左撕开，细长 1:2 卡体左侧留下整页深灰反折拉片。
		var hinge: Node3D = Node3D.new()
		hinge.name = "TornFlapHinge"
		hinge.position = Vector3(-BREW_TICKET_WIDTH * 0.42, CARD_VISUAL_THICKNESS * 0.5 + 0.0004, 0.001)
		hinge.rotation = Vector3(0.0, randf_range(-0.04, 0.04), randf_range(-0.18, -0.05))
		body.add_child(hinge)

		var flap: MeshInstance3D = MeshInstance3D.new()
		flap.name = "TornFlap"
		flap.mesh = _one_nation_flap_mesh
		flap.material_override = _karrots_flap_mat
		flap.position = Vector3(-0.021, 0.0, 0.0)
		hinge.add_child(flap)
	elif ticket.theme_id == "brew_pub_joe":
		# Brew Pub Joe 5 窗从右向左撕开，左侧边缘留出 5 条深灰反折拉片（1:2 细长卡体）。
		for idx: int in range(BrewPubJoePrint.WINDOW_COUNT):
			var z_off: float = (float(idx) - 2.0) * 0.0244
			var hinge: Node3D = Node3D.new()
			hinge.name = "TornFlapHinge_%d" % idx
			hinge.position = Vector3(-BREW_TICKET_WIDTH * 0.42, CARD_VISUAL_THICKNESS * 0.5 + 0.0005, z_off)
			hinge.rotation = Vector3(randf_range(-0.06, 0.06), randf_range(-0.08, 0.08), randf_range(-0.34, -0.10))
			body.add_child(hinge)

			var flap: MeshInstance3D = MeshInstance3D.new()
			flap.name = "TornFlap_%d" % idx
			flap.mesh = _brew_flap_mesh
			flap.material_override = _karrots_flap_mat
			flap.position = Vector3(-0.019, 0.0, 0.0)
			hinge.add_child(flap)
	else:
		# 其他多窗票（Royal Five）从左向右撕开，在右侧留出多条微翘纸条
		var count: int = clampi(ticket.windows.size(), 1, 5)
		var visible_flaps: int = mini(count, 3)
		for idx: int in range(visible_flaps):
			var z_off: float = 0.0
			if visible_flaps > 1:
				z_off = (float(idx) - float(visible_flaps - 1) * 0.5) * 0.027
			var flap: MeshInstance3D = MeshInstance3D.new()
			flap.name = "TornStrip_%d" % idx
			flap.mesh = _strip_flap_mesh
			flap.material_override = _strip_flap_mat
			flap.position = Vector3(TICKET_WIDTH * 0.49, CARD_VISUAL_THICKNESS * 0.5 + 0.0018, z_off)
			flap.rotation = Vector3(
				randf_range(-0.08, 0.08),
				randf_range(-0.10, 0.10),
				randf_range(0.16, 0.36)
			)
			body.add_child(flap)

	return body


func _resolve_spawn_transform(ticket: TicketData) -> Transform3D:
	var parent_node: Node = get_parent()
	if parent_node != null:
		var controller: Node = parent_node.get_node_or_null("TicketController")
		if controller != null:
			var active_node: Node3D = controller.get_node_or_null("ActiveTicket_%d" % ticket.ticket_uid) as Node3D
			if active_node != null and active_node.is_inside_tree():
				return global_transform.affine_inverse() * active_node.global_transform
	return _default_spawn_transform


func _compute_default_spawn_transform() -> void:
	var marker_local: Transform3D = Transform3D(
		Basis(
			Vector3(1.0, 0.0, 0.0),
			Vector3(0.0, 0.497571, -0.867423),
			Vector3(0.0, 0.867423, 0.497571)
		),
		Vector3(0.0, 0.86, 0.51)
	)
	var parent_node: Node = get_parent()
	if parent_node != null and parent_node.get_parent() != null:
		var marker: Node3D = parent_node.get_parent().get_node_or_null("TableMarker") as Node3D
		if marker != null:
			marker_local = global_transform.affine_inverse() * marker.global_transform
	var origin: Vector3 = (
		marker_local.origin
		- marker_local.basis.z * CLOSEUP_DISTANCE
		+ marker_local.basis.y * CLOSEUP_VERTICAL_OFFSET
	)
	_default_spawn_transform = Transform3D(marker_local.basis.orthonormalized(), origin)


func _build_table_guards() -> void:
	# 仅对废票生效的隐形桌沿护栏（第 4 碰撞层），避免废票堆高后滑落桌外掉出世界。
	var guard_body: StaticBody3D = StaticBody3D.new()
	guard_body.name = "TableEdgeGuards"
	guard_body.collision_layer = GUARD_COLLISION_LAYER
	guard_body.collision_mask = 0
	guard_body.input_ray_pickable = false
	add_child(guard_body)

	var wall_h: float = 0.42
	var wall_t: float = 0.06
	var wall_y: float = wall_h * 0.5 - 0.04
	var specs: Array[Array] = [
		[Vector3(-TABLE_HALF_W - wall_t * 0.5, wall_y, 0.0), Vector3(wall_t, wall_h, TABLE_HALF_D * 2.0 + wall_t * 2.0)],
		[Vector3(TABLE_HALF_W + wall_t * 0.5, wall_y, 0.0), Vector3(wall_t, wall_h, TABLE_HALF_D * 2.0 + wall_t * 2.0)],
		[Vector3(0.0, wall_y, -TABLE_HALF_D - wall_t * 0.5), Vector3(TABLE_HALF_W * 2.0 + wall_t * 2.0, wall_h, wall_t)],
		[Vector3(0.0, wall_y, TABLE_HALF_D + wall_t * 0.5), Vector3(TABLE_HALF_W * 2.0 + wall_t * 2.0, wall_h, wall_t)],
	]
	for spec: Array in specs:
		var cs: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = spec[1] as Vector3
		cs.shape = box
		cs.position = spec[0] as Vector3
		guard_body.add_child(cs)


func _init_shared_resources() -> void:
	var font_names: PackedStringArray = PackedStringArray([
		"Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Segoe UI", "Arial"
	])
	_bold_font = SystemFont.new()
	_bold_font.font_names = font_names
	_bold_font.font_weight = 800
	_reg_font = SystemFont.new()
	_reg_font.font_names = font_names
	_reg_font.font_weight = 600

	_edge_mesh = BoxMesh.new()
	_edge_mesh.size = Vector3(TICKET_WIDTH, CARD_VISUAL_THICKNESS, TICKET_HEIGHT)

	_face_mesh = PlaneMesh.new()
	_face_mesh.size = Vector2(TICKET_WIDTH, TICKET_HEIGHT)

	_brew_edge_mesh = BoxMesh.new()
	_brew_edge_mesh.size = Vector3(BREW_TICKET_WIDTH, CARD_VISUAL_THICKNESS, BREW_TICKET_HEIGHT)

	_brew_face_mesh = PlaneMesh.new()
	_brew_face_mesh.size = Vector2(BREW_TICKET_WIDTH, BREW_TICKET_HEIGHT)

	_karrots_flap_mesh = BoxMesh.new()
	_karrots_flap_mesh.size = Vector3(0.052, 0.0006, 0.098)

	_brew_flap_mesh = BoxMesh.new()
	_brew_flap_mesh.size = Vector3(0.038, 0.0006, 0.018)

	_one_nation_flap_mesh = BoxMesh.new()
	_one_nation_flap_mesh.size = Vector3(0.044, 0.0006, 0.114)

	_strip_flap_mesh = BoxMesh.new()
	_strip_flap_mesh.size = Vector3(0.018, 0.0006, 0.015)

	_edge_mat = StandardMaterial3D.new()
	_edge_mat.albedo_color = Color("#e3dac6")
	_edge_mat.roughness = 0.94

	_karrots_flap_mat = StandardMaterial3D.new()
	_karrots_flap_mat.albedo_color = Color("#24232a")
	_karrots_flap_mat.roughness = 0.92
	_karrots_flap_mat.metallic_specular = 0.12

	_strip_flap_mat = StandardMaterial3D.new()
	_strip_flap_mat.albedo_color = Color("#dfd5be")
	_strip_flap_mat.roughness = 0.94

	_card_shape = BoxShape3D.new()
	_card_shape.size = Vector3(TICKET_WIDTH, CARD_COLLIDER_THICKNESS, TICKET_HEIGHT)
	_card_shape.margin = 0.001

	_brew_card_shape = BoxShape3D.new()
	_brew_card_shape.size = Vector3(BREW_TICKET_WIDTH, CARD_COLLIDER_THICKNESS, BREW_TICKET_HEIGHT)
	_brew_card_shape.margin = 0.001

	_physics_mat = PhysicsMaterial.new()
	_physics_mat.friction = 0.85
	_physics_mat.bounce = 0.0

	for theme: TicketThemeData in DefaultThemes.create_all():
		_themes_by_id[theme.theme_id] = theme
		_reveal_materials[theme.theme_id] = _make_paper_material(_create_fallback_reveal_texture(theme))
		_cover_materials[theme.theme_id] = _make_paper_material(_create_fallback_cover_texture(theme))
		if theme.theme_id == "karrots":
			for _v: int in range(KARROTS_VARIANT_COUNT):
				_karrots_reveal_variants.append(_make_paper_material(_create_fallback_reveal_texture(theme)))
		elif theme.theme_id == "brew_pub_joe":
			for _v: int in range(KARROTS_VARIANT_COUNT):
				_brew_reveal_variants.append(_make_paper_material(_create_fallback_reveal_texture(theme)))
		elif theme.theme_id == "one_nation_one_flag":
			for _v: int in range(KARROTS_VARIANT_COUNT):
				_one_nation_reveal_variants.append(_make_paper_material(_create_fallback_reveal_texture(theme)))


func _bake_realistic_templates() -> void:
	# 仅在初始化时用临时一次性 SubViewport 将各票种真实未中奖卡面烘焙为静态贴图并立即释放 SubViewport。
	for theme_id: String in _themes_by_id:
		var theme: TicketThemeData = _themes_by_id[theme_id] as TicketThemeData
		if theme == null:
			continue
		if theme_id == "karrots":
			var cover_sample: TicketData = _make_sample_loser(theme, 101)
			_bake_control_once(
				KarrotsPrint.new(KarrotsPrint.Plate.COVER, cover_sample, theme),
				_cover_materials[theme_id] as StandardMaterial3D
			)
			for v: int in range(_karrots_reveal_variants.size()):
				var sample: TicketData = _make_sample_loser(theme, 311 + v * 79)
				_bake_control_once(
					KarrotsPrint.new(KarrotsPrint.Plate.RESULT, sample, theme),
					_karrots_reveal_variants[v]
				)
		elif theme_id == "brew_pub_joe":
			var cover_sample: TicketData = _make_sample_loser(theme, 202)
			_bake_control_once(
				BrewPubJoePrint.new(BrewPubJoePrint.Plate.COVER, cover_sample, theme),
				_cover_materials[theme_id] as StandardMaterial3D,
				BREW_BAKE_TEX_SIZE
			)
			for v: int in range(_brew_reveal_variants.size()):
				var sample: TicketData = _make_sample_loser(theme, 419 + v * 83)
				_bake_control_once(
					BrewPubJoePrint.new(BrewPubJoePrint.Plate.RESULT, sample, theme),
					_brew_reveal_variants[v],
					BREW_BAKE_TEX_SIZE
				)
		elif theme_id == "one_nation_one_flag":
			var cover_sample: TicketData = _make_sample_loser(theme, 303)
			_bake_control_once(
				OneNationPrint.new(OneNationPrint.Plate.COVER, cover_sample, theme),
				_cover_materials[theme_id] as StandardMaterial3D,
				BREW_BAKE_TEX_SIZE
			)
			for v: int in range(_one_nation_reveal_variants.size()):
				var sample: TicketData = _make_sample_loser(theme, 521 + v * 89)
				_bake_control_once(
					OneNationPrint.new(OneNationPrint.Plate.RESULT, sample, theme),
					_one_nation_reveal_variants[v],
					BREW_BAKE_TEX_SIZE
				)
		else:
			var sample_loser: TicketData = _make_sample_loser(theme, 501 + theme.price * 17)
			_bake_control_once(
				_LosingRevealCanvas.new(sample_loser, theme, _bold_font, _reg_font),
				_reveal_materials[theme_id] as StandardMaterial3D
			)
			_bake_control_once(
				_MiniCoverCanvas.new(theme, _bold_font),
				_cover_materials[theme_id] as StandardMaterial3D
			)


func _make_sample_loser(theme: TicketThemeData, seed_uid: int) -> TicketData:
	var data: TicketData = TicketData.new(seed_uid, theme.theme_id, theme.price)
	var syms: Array[String] = theme.symbols
	var n: int = syms.size()
	for i: int in range(theme.window_count):
		var a: String = syms[(seed_uid + i) % n]
		var b: String = syms[(seed_uid + i + 1) % n]
		var c: String = syms[(seed_uid + i + 2) % n]
		data.add_window([a, b, c], 0, false)
		data.windows[i]["is_opened"] = true
	return data


func _bake_control_once(canvas: Control, target_mat: StandardMaterial3D, tex_size: Vector2i = BAKE_TEX_SIZE) -> void:
	if DisplayServer.get_name() == "headless":
		canvas.queue_free()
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
	_finalize_template_bake(vp, target_mat)


func _finalize_template_bake(vp: SubViewport, target_mat: StandardMaterial3D) -> void:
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
			target_mat.albedo_texture = ImageTexture.create_from_image(img)
	vp.queue_free()


func _make_paper_material(tex: Texture2D) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.albedo_color = Color("#e8e4dc")
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.roughness = 0.90
	mat.metallic_specular = 0.14
	return mat


func _create_fallback_reveal_texture(theme: TicketThemeData) -> ImageTexture:
	var w: int = 64
	var h: int = 96
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGB8)
	if theme.theme_id == "karrots" or theme.theme_id == "brew_pub_joe" or theme.theme_id == "one_nation_one_flag":
		img.fill(Color("#ecebe6"))
		var rows: int = 5 if (theme.theme_id == "brew_pub_joe" or theme.theme_id == "one_nation_one_flag") else 3
		for row: int in range(rows):
			var y: int = 12 + row * (74 / rows)
			img.fill_rect(Rect2i(14, y, 36, 9), Color("#2a2930"))
	else:
		img.fill(Color("#ede5d4"))
		img.fill_rect(Rect2i(4, 4, w - 8, 14), theme.primary_color.darkened(0.18))
		var count: int = clampi(theme.window_count, 1, 5)
		var slot_h: int = maxi(8, (64 - (count - 1) * 3) / count)
		for row: int in range(count):
			var sy: int = 22 + row * (slot_h + 3)
			img.fill_rect(Rect2i(6, sy, w - 12, slot_h), Color("#f6f2e8"))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _create_fallback_cover_texture(theme: TicketThemeData) -> ImageTexture:
	var img: Image = Image.create(64, 96, false, Image.FORMAT_RGB8)
	img.fill(theme.primary_color)
	img.fill_rect(Rect2i(4, 4, 56, 88), theme.primary_color.darkened(0.25))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _get_reveal_material(theme_id: String) -> StandardMaterial3D:
	if theme_id == "karrots" and not _karrots_reveal_variants.is_empty():
		var mat: StandardMaterial3D = _karrots_reveal_variants[_variant_cursor % _karrots_reveal_variants.size()]
		_variant_cursor += 1
		return mat
	if theme_id == "brew_pub_joe" and not _brew_reveal_variants.is_empty():
		var mat: StandardMaterial3D = _brew_reveal_variants[_variant_cursor % _brew_reveal_variants.size()]
		_variant_cursor += 1
		return mat
	if theme_id == "one_nation_one_flag" and not _one_nation_reveal_variants.is_empty():
		var mat: StandardMaterial3D = _one_nation_reveal_variants[_variant_cursor % _one_nation_reveal_variants.size()]
		_variant_cursor += 1
		return mat
	if _reveal_materials.has(theme_id):
		return _reveal_materials[theme_id] as StandardMaterial3D
	var fallback: StandardMaterial3D = _make_paper_material(_create_fallback_reveal_texture(DefaultThemes.create_karrots()))
	_reveal_materials[theme_id] = fallback
	return fallback


func _get_cover_material(theme_id: String) -> StandardMaterial3D:
	if _cover_materials.has(theme_id):
		return _cover_materials[theme_id] as StandardMaterial3D
	var fallback: StandardMaterial3D = _make_paper_material(_create_fallback_cover_texture(DefaultThemes.create_karrots()))
	_cover_materials[theme_id] = fallback
	return fallback


func _sync_trash_count() -> void:
	GameState.set_trash_count(_entries.size())


class _LosingRevealCanvas extends Control:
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
		var s: float = size.x / 512.0
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))
		var w: float = 512.0
		var h: float = 832.0
		var primary: Color = _theme.primary_color

		draw_rect(Rect2(0.0, 0.0, w, h), Color("#f4eee0"), true)
		draw_rect(Rect2(12.0, 12.0, w - 24.0, h - 24.0), primary, false, 6.0)
		draw_rect(Rect2(20.0, 20.0, w - 40.0, h - 40.0), Color("#d7cbb4"), false, 2.0)

		var header_rect: Rect2 = Rect2(26.0, 26.0, w - 52.0, 126.0)
		draw_rect(header_rect, primary.darkened(0.22), true)
		draw_rect(header_rect, Color("#1f1628"), false, 3.0)
		draw_string(_bold, Vector2(42.0, 82.0), _theme.display_name, HORIZONTAL_ALIGNMENT_LEFT, 290.0, 42, Color("#fff9e6"))
		draw_string(_bold, Vector2(42.0, 124.0), "PULL TABS  ·  NO. %05d" % _data.ticket_uid, HORIZONTAL_ALIGNMENT_LEFT, 310.0, 21, Color("#ffe394"))

		var pill: Rect2 = Rect2(w - 134.0, 46.0, 92.0, 82.0)
		draw_rect(pill, Color("#1c1528"), true)
		draw_rect(pill, Color("#ffd966"), false, 3.0)
		draw_string(_bold, Vector2(pill.position.x, pill.position.y + 56.0), "$%d" % _data.price, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 42, Color("#ffd966"))

		var rects: Array[Rect2] = Ticket3D.get_window_rects(_data.windows.size())
		var compact: bool = _data.windows.size() >= 5
		for i: int in range(_data.windows.size()):
			var win_data: Dictionary = _data.windows[i]
			var rect: Rect2 = rects[i]
			var symbols: Array = win_data.get("symbols", [])
			draw_rect(rect, Color("#ffffff"), true)
			draw_rect(rect, Color("#2f263b"), false, 3.0)
			var payout_w: float = 112.0
			var slots_w: float = rect.size.x - payout_w - 14.0
			var slot_w: float = slots_w / 3.0
			var icon_radius: float = minf(slot_w * 0.34, rect.size.y * (0.37 if compact else 0.32))
			for col: int in range(mini(3, symbols.size())):
				var sym_id: String = str(symbols[col])
				var sx: float = rect.position.x + 8.0 + slot_w * (float(col) + 0.5)
				var sy: float = rect.position.y + rect.size.y * 0.5
				if col > 0:
					var div_x: float = rect.position.x + 8.0 + slot_w * float(col)
					draw_line(Vector2(div_x, rect.position.y + 10.0), Vector2(div_x, rect.end.y - 10.0), Color("#e2d7c1"), 2.0)
				Ticket3D.draw_symbol_icon(self, sym_id, Vector2(sx, sy), icon_radius)
			var pay_rect: Rect2 = Rect2(rect.end.x - payout_w - 6.0, rect.position.y + 8.0, payout_w, rect.size.y - 16.0)
			draw_rect(pay_rect, Color("#ece5d6"), true)
			draw_rect(pay_rect, Color("#cfc4b0"), false, 2.0)
			draw_string(_bold, Vector2(pay_rect.position.x, pay_rect.position.y + pay_rect.size.y * 0.60), "$0", HORIZONTAL_ALIGNMENT_CENTER, pay_rect.size.x, 26 if compact else 30, Color("#8b8070"))

		draw_rect(Rect2(26.0, 750.0, w - 52.0, 52.0), Color("#231b30"), true)
		draw_string(_bold, Vector2(26.0, 784.0), "三连相同图案即中奖  ·  MATCH 3 TO WIN", HORIZONTAL_ALIGNMENT_CENTER, w - 52.0, 21, Color("#ffe699"))


class _MiniCoverCanvas extends Control:
	var _theme: TicketThemeData
	var _bold: Font

	func _init(print_theme: TicketThemeData, bold_font: Font) -> void:
		_theme = print_theme
		_bold = bold_font

	func _draw() -> void:
		var s: float = size.x / 512.0
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))
		var w: float = 512.0
		var h: float = 832.0
		var primary: Color = _theme.primary_color
		draw_rect(Rect2(0.0, 0.0, w, h), Color("#f6efde"), true)
		draw_rect(Rect2(16.0, 16.0, w - 32.0, h - 32.0), primary.darkened(0.36), true)
		draw_rect(Rect2(16.0, 16.0, w - 32.0, h - 32.0), Color("#ffd966"), false, 4.0)
		draw_rect(Rect2(28.0, 32.0, w - 56.0, 120.0), Color("#1b1326"), true)
		draw_rect(Rect2(28.0, 32.0, w - 56.0, 120.0), Color("#ffd966"), false, 3.0)
		draw_string(_bold, Vector2(44.0, 108.0), _theme.display_name, HORIZONTAL_ALIGNMENT_LEFT, 320.0, 48, Color("#fff7db"))
		draw_string(_bold, Vector2(w - 130.0, 108.0), "$%d" % _theme.price, HORIZONTAL_ALIGNMENT_CENTER, 90.0, 44, Color("#ffd966"))
		var hero_symbol: String = _theme.symbols[0] if not _theme.symbols.is_empty() else "star"
		var hero_c: Vector2 = Vector2(w * 0.5, 360.0)
		draw_circle(hero_c, 118.0, Color("#1b1326"))
		draw_arc(hero_c, 118.0, 0.0, TAU, 36, Color("#ffd966"), 6.0, true)
		Ticket3D.draw_symbol_icon(self, hero_symbol, hero_c, 86.0)
		draw_rect(Rect2(44.0, 540.0, w - 88.0, 220.0), Color("#fbf6ea"), true)
		draw_rect(Rect2(44.0, 540.0, w - 88.0, 220.0), Color("#1b1326"), false, 4.0)
		draw_string(_bold, Vector2(44.0, 665.0), "PULL TABS", HORIZONTAL_ALIGNMENT_CENTER, w - 88.0, 46, primary.darkened(0.25))
