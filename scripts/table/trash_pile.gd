extends Node3D
class_name TrashPile

## 桌面物理废票堆叠管理器：
## 未中奖票在持票位置生成逼真已撕开外观的活跃 RigidBody3D，朝桌中自然抛落堆叠；
## 静止后转为按网格/材质分组的 MultiMeshInstance3D 静态合批池与分层碰撞体，
## 深埋废票只保留计数，支持批量消耗与吸入动效，零常驻 SubViewport。

const KarrotsPrint = preload("res://scripts/ticket/karrots_print.gd")
const BrewPubJoePrint = preload("res://scripts/ticket/brew_pub_joe_print.gd")
const OneNationPrint = preload("res://scripts/ticket/one_nation_print.gd")
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")

## 逻辑废票上限，<= 0 表示不限制保底积分。
@export var max_trash_count: int = 0
@export var freeze_still_seconds: float = 2.5
## 静态合批后保留精确卡片碰撞体的最大张数（深埋废票由底核支撑碰撞承托，防止穿透与塌陷）。
@export var max_static_colliders: int = 96

const TICKET_WIDTH: float = 0.090
const TICKET_HEIGHT: float = 0.130
const BREW_TICKET_WIDTH: float = 0.070
const BREW_TICKET_HEIGHT: float = 0.140
const CARD_VISUAL_THICKNESS: float = 0.0020
const CARD_COLLIDER_THICKNESS: float = 0.0045
const MIN_CARD_Y: float = 0.0016
const CLOSEUP_DISTANCE: float = TicketController.CLOSEUP_DISTANCE

const STILL_LINEAR_SPEED_SQ: float = 0.004
const STILL_ANGULAR_SPEED_SQ: float = 0.06
const GUARD_COLLISION_LAYER: int = 8
const GUARD_WALL_HEIGHT: float = 1.45
const HAND_CLEAR_SECONDS: float = 0.09
const FELT_CENTER: Vector3 = Vector3(0.0, 0.0, 0.025)
const TOSS_FLIGHT_SECONDS: float = 0.52
const TOSS_DAMP: float = 2.5
const MIN_FREEZE_AGE_SECONDS: float = 0.35
const MAX_ACTIVE_SETTLE_AGE: float = 7.5

const TABLE_HALF_W: float = 0.75
const TABLE_HALF_D: float = 0.46
const PILE_GRID_COLS: int = 10
const PILE_GRID_ROWS: int = 6
const COLLIDER_PRUNE_HYSTERESIS: int = 16
const MAX_FROZEN_VISUALS: int = 500
const INITIAL_BATCH_CAPACITY: int = 64
const MAX_CONSUME_VISUAL_SAMPLES: int = 16
const CONSUME_ANIM_DURATION: float = 0.42

const BAKE_TEX_SIZE: Vector2i = Vector2i(256, 416)
const BREW_BAKE_TEX_SIZE: Vector2i = Vector2i(256, 512)
const KARROTS_VARIANT_COUNT: int = 3

const TOP_FACE_LOCAL_XFORM: Transform3D = Transform3D(
	Basis.IDENTITY,
	Vector3(0.0, CARD_VISUAL_THICKNESS * 0.5 + 0.00015, 0.0)
)
const BOTTOM_FACE_LOCAL_XFORM: Transform3D = Transform3D(
	Basis(Vector3(-1.0, 0.0, 0.0), Vector3(0.0, -1.0, 0.0), Vector3(0.0, 0.0, 1.0)),
	Vector3(0.0, -CARD_VISUAL_THICKNESS * 0.5 - 0.00015, 0.0)
)


class _TrashRecord extends RefCounted:
	var spawn_seq: int = 0
	var theme_id: String = ""
	var is_slim: bool = false
	var reveal_variant_idx: int = -1
	var body: RigidBody3D = null
	var static_collider: StaticBody3D = null
	var transform: Transform3D = Transform3D.IDENTITY
	var flap_local_transforms: Array[Transform3D] = []
	var batch_keys: PackedStringArray = PackedStringArray()
	var batch_slot_indices: PackedInt32Array = PackedInt32Array()
	var grid_cell: int = -1
	var age: float = 0.0
	var still_time: float = 0.0
	var frozen: bool = false
	var consumed: bool = false

	func _init(
		seq: int,
		ticket_theme_id: String,
		slim: bool,
		variant_idx: int,
		rigid_body: RigidBody3D,
		flaps: Array[Transform3D]
	) -> void:
		spawn_seq = seq
		theme_id = ticket_theme_id
		is_slim = slim
		reveal_variant_idx = variant_idx
		body = rigid_body
		flap_local_transforms = flaps
		if rigid_body != null:
			transform = rigid_body.transform


class _BatchBucket extends RefCounted:
	var key: String = ""
	var mesh: Mesh = null
	var material: StandardMaterial3D = null
	var node: MultiMeshInstance3D = null
	var multimesh: MultiMesh = null
	var capacity: int = 0
	var slot_records: Array[_TrashRecord] = []
	var slot_ref_indices: PackedInt32Array = PackedInt32Array()
	var slot_transforms: Array[Transform3D] = []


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
var _karrots_flap_mesh: ArrayMesh
var _brew_flap_mesh: ArrayMesh
var _one_nation_flap_mesh: ArrayMesh
var _strip_flap_mesh: BoxMesh
var _edge_mat: StandardMaterial3D
var _karrots_flap_mat: StandardMaterial3D
var _strip_flap_mat: StandardMaterial3D
var _card_shape: BoxShape3D
var _brew_card_shape: BoxShape3D
var _physics_mat: PhysicsMaterial

var _batches_root: Node3D
var _static_colliders_root: Node3D
var _core_support_body: StaticBody3D
var _guard_body: StaticBody3D
var _fx_proxies_root: Node3D
var _batch_buckets: Dictionary = {}
var _core_support_shapes: Dictionary = {}
var _fx_proxies: Array[Node3D] = []
var _module_active: bool = true

var _entries: Array[_TrashRecord] = []
var _buried_count: int = 0
var _active_entries: Array[_TrashRecord] = []
var _cell_max_y: PackedFloat32Array = PackedFloat32Array()
var _pile_peak_y: float = 0.0
var _center_pile_y: float = 0.0
var _batch_aabb_max_y: float = 2.4
var _static_collider_count: int = 0
var _spawn_counter: int = 0
var _variant_cursor: int = 0
var _pending_silent_consume: int = 0


func _ready() -> void:
	_init_shared_resources()
	_init_pile_containers()
	_build_table_guards()
	_bake_realistic_templates()

	EventBus.ticket_finished.connect(_on_ticket_finished)
	EventBus.trash_clear_requested.connect(clear_table)
	EventBus.pity_rebate_requested.connect(_on_pity_rebate_requested)
	EventBus.game_reset.connect(_on_game_reset)

	set_physics_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		Surfaces.cancel_bakes_for_owner(self)


func _exit_tree() -> void:
	if is_queued_for_deletion():
		Surfaces.cancel_bakes_for_owner(self)


func set_module_active(active: bool) -> void:
	if _module_active == active:
		return
	_module_active = active
	if active:
		_sync_entries_with_game_state()
	visible = active
	if _core_support_body != null:
		_core_support_body.collision_layer = 1 if active else 0
	if _guard_body != null:
		_guard_body.collision_layer = GUARD_COLLISION_LAYER if active else 0
	if _static_colliders_root != null:
		for child: Node in _static_colliders_root.get_children():
			if child is StaticBody3D and not child.is_queued_for_deletion():
				(child as StaticBody3D).collision_layer = 1 if active else 0
	for rec: _TrashRecord in _active_entries:
		if rec == null or rec.consumed or not is_instance_valid(rec.body):
			continue
		rec.body.freeze = not active
		if not active:
			rec.body.collision_layer = 0
			rec.body.collision_mask = 0
		else:
			rec.body.collision_layer = 1 if rec.age >= HAND_CLEAR_SECONDS else 0
			rec.body.collision_mask = (1 | GUARD_COLLISION_LAYER) if rec.age >= HAND_CLEAR_SECONDS else 1
	set_physics_process(active and not _active_entries.is_empty())


func _physics_process(delta: float) -> void:
	if not _module_active or _active_entries.is_empty():
		set_physics_process(false)
		return

	var max_x: float = TABLE_HALF_W - 0.03
	var max_z: float = TABLE_HALF_D - 0.03
	var max_settle_y: float = maxf(0.65, _pile_peak_y + 0.45)

	var i: int = _active_entries.size() - 1
	while i >= 0:
		var record: _TrashRecord = _active_entries[i]
		if record == null or record.consumed or not is_instance_valid(record.body):
			_active_entries.remove_at(i)
			i -= 1
			continue

		var body: RigidBody3D = record.body
		record.age += delta
		if body.collision_layer == 0 and record.age >= HAND_CLEAR_SECONDS:
			body.collision_layer = 1
			body.collision_mask = 1 | GUARD_COLLISION_LAYER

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

		# 极端堆积挤压时的水平兜底防溢出约束，确保不会穿过护栏掉出世界。
		if record.age >= HAND_CLEAR_SECONDS and (absf(body.position.x) > max_x or absf(body.position.z) > max_z):
			body.position = Vector3(
				clampf(body.position.x, -max_x, max_x),
				maxf(body.position.y, MIN_CARD_Y),
				clampf(body.position.z, -max_z, max_z)
			)
			var clamped_lv: Vector3 = body.linear_velocity
			clamped_lv.x *= -0.2
			clamped_lv.z *= -0.2
			body.linear_velocity = clamped_lv

		record.transform = body.transform

		var is_settled_motion: bool = body.sleeping or (
			body.linear_velocity.length_squared() < STILL_LINEAR_SPEED_SQ
			and body.angular_velocity.length_squared() < STILL_ANGULAR_SPEED_SQ
		)
		var force_settle: bool = (
			record.age >= MAX_ACTIVE_SETTLE_AGE
			and body.position.y < max_settle_y
			and body.linear_velocity.length_squared() < 0.09
		)
		if (is_settled_motion and record.age >= MIN_FREEZE_AGE_SECONDS and body.position.y < max_settle_y) or force_settle:
			record.still_time += delta
			if record.still_time >= freeze_still_seconds or force_settle:
				_freeze_record(record)
				_active_entries.remove_at(i)
		else:
			record.still_time = 0.0
		i -= 1

	if _active_entries.is_empty():
		set_physics_process(false)


func clear_table() -> void:
	var cleared_count: int = get_trash_count()
	_clear_all_internal(true)
	if cleared_count > 0:
		EventBus.sfx_requested.emit("trash_clear", 1.0)
		EventBus.toast_requested.emit("已清理桌面 %d 张废票" % cleared_count, "normal")


func _on_game_reset() -> void:
	_clear_all_internal(false)


func _clear_all_internal(deduct_pity_points: bool = true) -> void:
	var cleared_count: int = get_trash_count()
	_buried_count = 0
	for record: _TrashRecord in _entries:
		if record == null:
			continue
		record.consumed = true
		if is_instance_valid(record.body):
			record.body.collision_layer = 0
			record.body.collision_mask = 0
			record.body.queue_free()
		record.body = null
		if is_instance_valid(record.static_collider):
			record.static_collider.collision_layer = 0
			record.static_collider.queue_free()
		record.static_collider = null
		record.batch_keys.clear()
		record.batch_slot_indices.clear()

	_entries.clear()
	_active_entries.clear()
	_static_collider_count = 0
	_pending_silent_consume = 0

	if is_instance_valid(_static_colliders_root):
		for child: Node in _static_colliders_root.get_children():
			child.queue_free()

	for key: Variant in _core_support_shapes.keys():
		var cs: CollisionShape3D = _core_support_shapes[key] as CollisionShape3D
		if is_instance_valid(cs):
			cs.queue_free()
	_core_support_shapes.clear()

	for key: Variant in _batch_buckets.keys():
		var bucket: _BatchBucket = _batch_buckets[key] as _BatchBucket
		if bucket == null:
			continue
		bucket.slot_records.clear()
		bucket.slot_ref_indices.clear()
		bucket.slot_transforms.clear()
		if bucket.multimesh != null:
			bucket.multimesh.visible_instance_count = 0
			bucket.multimesh.instance_count = 0
		bucket.capacity = 0
		if is_instance_valid(bucket.node):
			bucket.node.visible = false

	for proxy: Node3D in _fx_proxies:
		if is_instance_valid(proxy):
			proxy.queue_free()
	_fx_proxies.clear()

	_pile_peak_y = 0.0
	_center_pile_y = 0.0
	for c: int in range(_cell_max_y.size()):
		_cell_max_y[c] = 0.0

	set_physics_process(false)
	if deduct_pity_points and cleared_count > 0:
		GameState.consume_pity_trash_points(cleared_count)


## 批量消耗桌面废票（供后续回收/保底机制调用）。
## 优先从票山顶部移除，避免悬空票并同步更新 MultiMesh 与静态碰撞层；
## 传入非零 target_local_pos 时，对代表样本播放向目标点吸入的 Tween 动画。
func consume_trash_tickets(
	count: int,
	target_local_pos: Vector3 = Vector3.ZERO,
	deduct_pity_points: bool = true
) -> int:
	if count <= 0 or get_trash_count() == 0:
		return 0

	var actual_count: int = mini(count, get_trash_count())
	# 先扣除已被遮挡的份额，直到实际余量低于视觉上限才缩小票堆。
	var hidden: int = mini(actual_count, _buried_count)
	_buried_count -= hidden
	var visible_count: int = actual_count - hidden
	if visible_count == 0:
		if deduct_pity_points:
			GameState.consume_pity_trash_points(actual_count)
		return actual_count
	var candidates: Array[_TrashRecord] = []
	candidates.assign(_entries)
	if visible_count < candidates.size():
		candidates.sort_custom(_sort_record_for_consume)

	var removed: Array[_TrashRecord] = []
	removed.resize(visible_count)
	var had_frozen_removed: bool = false

	for i: int in range(visible_count):
		var rec: _TrashRecord = candidates[i]
		rec.consumed = true
		removed[i] = rec
		if rec.frozen:
			had_frozen_removed = true
			_remove_record_from_batches(rec)
			_detach_static_collider(rec)
		elif is_instance_valid(rec.body):
			rec.transform = rec.body.transform
			rec.body.collision_layer = 0
			rec.body.collision_mask = 0
			rec.body.queue_free()
			rec.body = null

	var kept_entries: Array[_TrashRecord] = []
	for rec: _TrashRecord in _entries:
		if rec != null and not rec.consumed:
			kept_entries.append(rec)
	_entries = kept_entries

	var kept_active: Array[_TrashRecord] = []
	for rec: _TrashRecord in _active_entries:
		if rec != null and not rec.consumed and is_instance_valid(rec.body):
			kept_active.append(rec)
	_active_entries = kept_active

	if _active_entries.is_empty():
		set_physics_process(false)

	if had_frozen_removed:
		_refresh_collision_hierarchy()

	if not target_local_pos.is_zero_approx():
		_spawn_consume_suction_fx(removed, target_local_pos)

	if deduct_pity_points and actual_count > 0:
		GameState.consume_pity_trash_points(actual_count)
	return actual_count


func _sync_entries_with_game_state() -> void:
	var pending: int = _pending_silent_consume
	_pending_silent_consume = 0
	var target_count: int = maxi(0, GameState.trash_count)
	if get_trash_count() == 0:
		return
	if target_count <= 0:
		_clear_all_internal(false)
		return
	var excess: int = maxi(pending, get_trash_count() - target_count)
	if excess <= 0:
		return
	if excess >= get_trash_count():
		_clear_all_internal(false)
	else:
		consume_trash_tickets(excess, Vector3.ZERO, false)


func get_trash_count() -> int:
	return _entries.size() + _buried_count


func get_active_physics_count() -> int:
	return _active_entries.size()


func get_frozen_count() -> int:
	return maxi(0, _entries.size() - _active_entries.size())


func get_static_collider_count() -> int:
	return _static_collider_count


func get_core_support_count() -> int:
	return _core_support_shapes.size()


func get_batched_instance_count() -> int:
	var total: int = 0
	for key: Variant in _batch_buckets.keys():
		var bucket: _BatchBucket = _batch_buckets[key] as _BatchBucket
		if bucket != null and bucket.multimesh != null:
			total += bucket.multimesh.visible_instance_count
	return total


func get_pile_center_height() -> float:
	return _center_pile_y


func _on_pity_rebate_requested(ticket_count: int, target_local_pos: Vector3) -> void:
	if ticket_count <= 0:
		return
	if not _module_active:
		_pending_silent_consume += ticket_count
		return
	consume_trash_tickets(ticket_count, target_local_pos, true)


func _on_ticket_finished(ticket: TicketData) -> void:
	if ticket == null or ticket.total_payout != 0:
		return
	_spawn_trash_ticket(ticket)


func _spawn_trash_ticket(ticket: TicketData) -> void:
	var evicted_count: int = 0
	if max_trash_count > 0:
		var need_refresh: bool = false
		evicted_count = mini(_buried_count, maxi(0, get_trash_count() - max_trash_count + 1))
		_buried_count -= evicted_count
		while _entries.size() >= max_trash_count:
			var oldest: _TrashRecord = _entries.pop_front()
			if oldest != null:
				evicted_count += 1
				oldest.consumed = true
				if oldest.frozen:
					_remove_record_from_batches(oldest)
					_detach_static_collider(oldest)
					need_refresh = true
				else:
					_active_entries.erase(oldest)
					if is_instance_valid(oldest.body):
						oldest.body.collision_layer = 0
						oldest.body.collision_mask = 0
						oldest.body.queue_free()
					oldest.body = null
		if need_refresh:
			_refresh_collision_hierarchy()

	var theme_id: String = ticket.theme_id
	var is_slim: bool = _is_slim_theme(theme_id)
	var variant_idx: int = _pick_reveal_variant_index(theme_id)
	var flap_transforms: Array[Transform3D] = _generate_flap_local_transforms(theme_id, ticket.windows.size())
	var body: RigidBody3D = _build_trash_rigidbody(ticket, is_slim, variant_idx, flap_transforms)

	var base_spawn_xform: Transform3D = _resolve_spawn_transform(ticket)
	var center_height: float = _estimate_effective_center_height()
	var local_ground_y: float = _sample_pile_height_near(base_spawn_xform.origin)

	var spawn_origin: Vector3 = base_spawn_xform.origin
	if center_height > 0.08 or local_ground_y > 0.14:
		var progressive_lift: float = maxf(0.0, center_height - 0.08) * 0.45
		var clearance_y: float = maxf(local_ground_y + 0.14, center_height + 0.12)
		spawn_origin.y = clampf(
			maxf(spawn_origin.y + progressive_lift, clearance_y),
			spawn_origin.y,
			GUARD_WALL_HEIGHT - 0.12
		)
		if spawn_origin.y > 0.74:
			var push_forward: float = clampf((spawn_origin.y - 0.74) * 0.35, 0.0, 0.22)
			spawn_origin.z = minf(spawn_origin.z, 0.36 - push_forward)

	# 将本地 XZ 平面卡面旋转至与 Ticket3D 持票 XY 平面一致。
	var card_basis: Basis = base_spawn_xform.basis * Basis(Vector3.RIGHT, PI * 0.5)
	body.transform = Transform3D(card_basis.orthonormalized(), spawn_origin)
	add_child(body)

	# 根据离手位置瞄准桌垫中央，补偿飞行中的线性阻尼，保留少量自然散落。
	var height_ratio: float = clampf(center_height, 0.0, 1.0)
	var extra_up_v: float = clampf(maxf(0.0, center_height - 0.06) * 1.35, 0.0, 1.15)
	var spread_x: float = 0.065 + height_ratio * 0.055
	var target: Vector3 = FELT_CENTER + Vector3(randf_range(-spread_x, spread_x), 0.0, randf_range(-0.045, 0.045))
	var travel_factor: float = (1.0 - exp(-TOSS_DAMP * TOSS_FLIGHT_SECONDS)) / TOSS_DAMP
	var local_velocity: Vector3 = (target - spawn_origin) / travel_factor
	local_velocity.y = randf_range(0.70, 0.95) + extra_up_v
	body.linear_velocity = global_transform.basis * local_velocity

	var local_spin: Vector3 = Vector3(
		randf_range(-3.2, 3.2),
		randf_range(-4.4, 4.4),
		randf_range(-2.6, 2.6)
	)
	body.angular_velocity = global_transform.basis * local_spin

	_spawn_counter += 1
	var record: _TrashRecord = _TrashRecord.new(
		_spawn_counter,
		theme_id,
		is_slim,
		variant_idx,
		body,
		flap_transforms
	)
	_entries.append(record)
	_active_entries.append(record)
	set_physics_process(true)
	if evicted_count > 0:
		GameState.consume_pity_trash_points(evicted_count)
	GameState.add_pity_trash_points(1)


func _freeze_record(record: _TrashRecord) -> void:
	if record.frozen or record.consumed or not is_instance_valid(record.body):
		return
	# 此时新票仍在 _active_entries 中。先释放旧票的合批槽，避免瞬时扩容。
	if get_frozen_count() >= MAX_FROZEN_VISUALS:
		_recycle_buried_visual()
	record.frozen = true
	var body: RigidBody3D = record.body
	record.transform = body.transform

	# 1) 将卡纸边、正反面和翻折拉片合批写入 MultiMeshInstance3D 池
	_add_record_to_batches(record)

	# 2) 用轻量静态碰撞体无缝接管物理支撑，随后销毁原活跃 RigidBody3D 及其全部子 MeshInstance3D
	_attach_static_collider(record)
	body.collision_layer = 0
	body.collision_mask = 0
	body.queue_free()
	record.body = null

	# 3) O(1) 增量更新高度统计，并在超出精确碰撞配额时触发分层降级
	var pos: Vector3 = record.transform.origin
	var cell: int = _pos_to_grid_cell(pos)
	record.grid_cell = cell
	if pos.y > _cell_max_y[cell]:
		_cell_max_y[cell] = pos.y
	if pos.y > _pile_peak_y:
		_pile_peak_y = pos.y
		_update_batch_aabb_if_needed()
	if _is_in_center_zone(pos) and pos.y > _center_pile_y:
		_center_pile_y = pos.y

	var budget: int = maxi(16, max_static_colliders)
	if _static_collider_count > budget + COLLIDER_PRUNE_HYSTERESIS:
		_refresh_collision_hierarchy(true)


func _recycle_buried_visual() -> void:
	# 按生成顺序优先回收已降级为核心支撑的旧票，避开每格表层。
	var oldest: _TrashRecord = null
	for candidate: _TrashRecord in _entries:
		if not candidate.frozen:
			continue
		if oldest == null or _sort_record_by_y_desc(oldest, candidate):
			oldest = candidate
		if candidate.static_collider == null and candidate.transform.origin.y < _cell_max_y[candidate.grid_cell]:
			oldest = candidate
			break
	if oldest == null:
		return
	_remove_record_from_batches(oldest)
	_detach_static_collider(oldest)
	_entries.erase(oldest)
	_buried_count += 1


func _add_record_to_batches(record: _TrashRecord) -> void:
	var xform: Transform3D = record.transform
	var edge_key: String = "edge:slim" if record.is_slim else "edge:std"
	var edge_mesh: Mesh = _brew_edge_mesh if record.is_slim else _edge_mesh
	_batch_add_instance(_get_or_create_bucket(edge_key, edge_mesh, _edge_mat), record, xform)

	var face_mesh: Mesh = _brew_face_mesh if record.is_slim else _face_mesh
	var reveal_key: String = "reveal:%s:%d" % [record.theme_id, record.reveal_variant_idx]
	var reveal_mat: StandardMaterial3D = _get_reveal_material_by_variant(record.theme_id, record.reveal_variant_idx)
	_batch_add_instance(
		_get_or_create_bucket(reveal_key, face_mesh, reveal_mat),
		record,
		xform * TOP_FACE_LOCAL_XFORM
	)

	var cover_key: String = "cover:%s" % record.theme_id
	var cover_mat: StandardMaterial3D = _get_cover_material(record.theme_id)
	_batch_add_instance(
		_get_or_create_bucket(cover_key, face_mesh, cover_mat),
		record,
		xform * BOTTOM_FACE_LOCAL_XFORM
	)

	if not record.flap_local_transforms.is_empty():
		var flap_key: String = _get_flap_batch_key(record.theme_id)
		var flap_mesh: Mesh = _get_flap_mesh(record.theme_id)
		var flap_mat: StandardMaterial3D = _get_flap_material(record.theme_id)
		var flap_bucket: _BatchBucket = _get_or_create_bucket(flap_key, flap_mesh, flap_mat)
		for local_flap: Transform3D in record.flap_local_transforms:
			_batch_add_instance(flap_bucket, record, xform * local_flap)


func _remove_record_from_batches(record: _TrashRecord) -> void:
	var part_count: int = record.batch_keys.size()
	for ref_idx: int in range(part_count):
		var key: String = record.batch_keys[ref_idx]
		var bucket: _BatchBucket = _batch_buckets.get(key, null) as _BatchBucket
		if bucket == null:
			continue
		var slot_idx: int = record.batch_slot_indices[ref_idx]
		var last_idx: int = bucket.slot_records.size() - 1
		if slot_idx < 0 or slot_idx > last_idx:
			continue
		if slot_idx != last_idx:
			var moved_record: _TrashRecord = bucket.slot_records[last_idx]
			var moved_ref_idx: int = bucket.slot_ref_indices[last_idx]
			var moved_xform: Transform3D = bucket.slot_transforms[last_idx]
			bucket.slot_records[slot_idx] = moved_record
			bucket.slot_ref_indices[slot_idx] = moved_ref_idx
			bucket.slot_transforms[slot_idx] = moved_xform
			if moved_record != null and moved_ref_idx >= 0 and moved_ref_idx < moved_record.batch_slot_indices.size():
				moved_record.batch_slot_indices[moved_ref_idx] = slot_idx
			bucket.multimesh.set_instance_transform(slot_idx, moved_xform)

		bucket.slot_records.pop_back()
		bucket.slot_ref_indices.resize(last_idx)
		bucket.slot_transforms.pop_back()
		bucket.multimesh.visible_instance_count = last_idx
		if last_idx == 0:
			bucket.node.visible = false

	record.batch_keys.clear()
	record.batch_slot_indices.clear()


func _get_or_create_bucket(key: String, mesh: Mesh, material: StandardMaterial3D) -> _BatchBucket:
	if _batch_buckets.has(key):
		return _batch_buckets[key] as _BatchBucket

	var bucket: _BatchBucket = _BatchBucket.new()
	bucket.key = key
	bucket.mesh = mesh
	bucket.material = material

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = 0
	mm.visible_instance_count = 0

	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = "Batch_%s" % key.replace(":", "_")
	node.multimesh = mm
	node.material_override = material
	node.custom_aabb = _make_batch_aabb()
	node.visible = false
	_batches_root.add_child(node)

	bucket.multimesh = mm
	bucket.node = node
	_batch_buckets[key] = bucket
	return bucket


func _batch_add_instance(bucket: _BatchBucket, record: _TrashRecord, xform: Transform3D) -> void:
	var slot_idx: int = bucket.slot_records.size()
	var ref_idx: int = record.batch_keys.size()
	bucket.slot_records.append(record)
	bucket.slot_ref_indices.append(ref_idx)
	bucket.slot_transforms.append(xform)
	record.batch_keys.append(bucket.key)
	record.batch_slot_indices.append(slot_idx)

	var new_count: int = bucket.slot_records.size()
	if new_count > bucket.capacity:
		var new_cap: int = maxi(INITIAL_BATCH_CAPACITY, bucket.capacity * 2)
		while new_cap < new_count:
			new_cap *= 2
		bucket.capacity = new_cap
		bucket.multimesh.instance_count = new_cap
		for idx: int in range(new_count):
			bucket.multimesh.set_instance_transform(idx, bucket.slot_transforms[idx])
	else:
		bucket.multimesh.set_instance_transform(slot_idx, xform)

	bucket.multimesh.visible_instance_count = new_count
	if not bucket.node.visible:
		bucket.node.visible = true


func _attach_static_collider(record: _TrashRecord) -> void:
	if record.static_collider != null and is_instance_valid(record.static_collider):
		return
	var static_body: StaticBody3D = StaticBody3D.new()
	static_body.collision_layer = 1
	static_body.collision_mask = 0
	static_body.input_ray_pickable = false
	static_body.physics_material_override = _physics_mat
	static_body.transform = record.transform

	var cs: CollisionShape3D = CollisionShape3D.new()
	cs.shape = _brew_card_shape if record.is_slim else _card_shape
	static_body.add_child(cs)

	_static_colliders_root.add_child(static_body)
	record.static_collider = static_body
	_static_collider_count += 1


func _detach_static_collider(record: _TrashRecord) -> void:
	if record.static_collider == null:
		return
	if is_instance_valid(record.static_collider):
		record.static_collider.collision_layer = 0
		record.static_collider.queue_free()
	record.static_collider = null
	_static_collider_count = maxi(0, _static_collider_count - 1)


func _refresh_collision_hierarchy(only_added: bool = false) -> void:
	var cell_count: int = PILE_GRID_COLS * PILE_GRID_ROWS
	var cell_tops: Array[_TrashRecord] = []
	cell_tops.resize(cell_count)
	_cell_max_y.fill(0.0)

	var frozen_records: Array[_TrashRecord] = []
	var peak_y: float = 0.0
	var center_y: float = 0.0

	for record: _TrashRecord in _entries:
		if record == null or record.consumed or not record.frozen:
			continue
		frozen_records.append(record)
		var pos: Vector3 = record.transform.origin
		var cell: int = _pos_to_grid_cell(pos)
		record.grid_cell = cell
		if cell_tops[cell] == null or _sort_record_by_y_desc(record, cell_tops[cell]):
			cell_tops[cell] = record
		if pos.y > _cell_max_y[cell]:
			_cell_max_y[cell] = pos.y
		if pos.y > peak_y:
			peak_y = pos.y
		if _is_in_center_zone(pos) and pos.y > center_y:
			center_y = pos.y

	_pile_peak_y = peak_y
	_center_pile_y = center_y
	_update_batch_aabb_if_needed()

	var budget: int = maxi(16, max_static_colliders)
	var keep_map: Dictionary = {}

	if frozen_records.size() <= budget:
		for record: _TrashRecord in frozen_records:
			keep_map[record] = true
	else:
		# 第一轮：每个有票的格子优先保留最顶层 1 张精确静态碰撞体，稳固整桌表层斜面轮廓。
		var top_per_cell: Array[_TrashRecord] = []
		var leftovers: Array[_TrashRecord] = []
		for record: _TrashRecord in frozen_records:
			if record == cell_tops[record.grid_cell]:
				top_per_cell.append(record)
			# 新增票不会提升旧埋票的排名，只有消耗后才需重新选拔整堆。
			elif not only_added or record.static_collider != null:
				leftovers.append(record)

		if top_per_cell.size() > budget:
			top_per_cell.sort_custom(_sort_record_by_y_desc)
		var take_top: int = mini(budget, top_per_cell.size())
		for idx: int in range(take_top):
			keep_map[top_per_cell[idx]] = true

		# 第二轮：剩余精确碰撞名额按全局高度降序补足山峰表层厚度。
		if keep_map.size() < budget and not leftovers.is_empty():
			leftovers.sort_custom(_sort_record_by_y_desc)
			var remain: int = budget - keep_map.size()
			var take_more: int = mini(remain, leftovers.size())
			for idx: int in range(take_more):
				keep_map[leftovers[idx]] = true

	var buried_max_y: PackedFloat32Array = PackedFloat32Array()
	buried_max_y.resize(cell_count)
	var buried_counts: PackedInt32Array = PackedInt32Array()
	buried_counts.resize(cell_count)
	var lowest_exact_y: PackedFloat32Array = PackedFloat32Array()
	lowest_exact_y.resize(cell_count)
	for c: int in range(cell_count):
		buried_max_y[c] = 0.0
		buried_counts[c] = 0
		lowest_exact_y[c] = INF

	for record: _TrashRecord in frozen_records:
		var c: int = record.grid_cell
		var y: float = record.transform.origin.y
		if keep_map.has(record):
			_attach_static_collider(record)
			if y < lowest_exact_y[c]:
				lowest_exact_y[c] = y
		else:
			_detach_static_collider(record)
			buried_counts[c] += 1
			if y > buried_max_y[c]:
				buried_max_y[c] = y

	_rebuild_core_support_shapes(buried_max_y, buried_counts, lowest_exact_y)


func _rebuild_core_support_shapes(
	buried_max_y: PackedFloat32Array,
	buried_counts: PackedInt32Array,
	lowest_exact_y: PackedFloat32Array
) -> void:
	var cell_w: float = (TABLE_HALF_W * 2.0) / float(PILE_GRID_COLS)
	var cell_d: float = (TABLE_HALF_D * 2.0) / float(PILE_GRID_ROWS)
	var box_w: float = cell_w * 0.88
	var box_d: float = cell_d * 0.88
	var cell_count: int = PILE_GRID_COLS * PILE_GRID_ROWS

	for c: int in range(cell_count):
		var count: int = buried_counts[c]
		var cap_y: float = buried_max_y[c]
		if lowest_exact_y[c] < INF:
			cap_y = minf(cap_y, lowest_exact_y[c])
		var support_h: float = cap_y - CARD_COLLIDER_THICKNESS
		var need_support: bool = count >= 2 and support_h >= 0.008

		if not need_support:
			if _core_support_shapes.has(c):
				var old_cs: CollisionShape3D = _core_support_shapes[c] as CollisionShape3D
				if is_instance_valid(old_cs):
					old_cs.queue_free()
				_core_support_shapes.erase(c)
			continue

		var col: int = c % PILE_GRID_COLS
		var row: int = c / PILE_GRID_COLS
		var cx: float = -TABLE_HALF_W + (float(col) + 0.5) * cell_w
		var cz: float = -TABLE_HALF_D + (float(row) + 0.5) * cell_d

		var cs: CollisionShape3D = _core_support_shapes.get(c, null) as CollisionShape3D
		if cs == null or not is_instance_valid(cs):
			cs = CollisionShape3D.new()
			cs.name = "CoreCell_%d" % c
			var box: BoxShape3D = BoxShape3D.new()
			box.margin = 0.002
			cs.shape = box
			_core_support_body.add_child(cs)
			_core_support_shapes[c] = cs

		var shape_box: BoxShape3D = cs.shape as BoxShape3D
		shape_box.size = Vector3(box_w, support_h, box_d)
		cs.position = Vector3(cx, support_h * 0.5, cz)


func _spawn_consume_suction_fx(removed: Array[_TrashRecord], target_local_pos: Vector3) -> void:
	if removed.is_empty() or not is_inside_tree():
		return

	var total: int = removed.size()
	var sample_count: int = mini(total, MAX_CONSUME_VISUAL_SAMPLES)
	for k: int in range(sample_count):
		var src_idx: int = 0
		if sample_count > 1:
			src_idx = int(floor(float(k) * float(total - 1) / float(sample_count - 1)))
		var rec: _TrashRecord = removed[src_idx]
		if rec == null:
			continue

		var proxy: Node3D = _build_visual_proxy(rec)
		var start_xform: Transform3D = rec.transform
		var start_pos: Vector3 = start_xform.origin
		var start_basis: Basis = start_xform.basis.orthonormalized()
		proxy.transform = Transform3D(start_basis, start_pos)
		_fx_proxies_root.add_child(proxy)
		_fx_proxies.append(proxy)

		var mid_pos: Vector3 = start_pos.lerp(target_local_pos, 0.45) + Vector3(
			randf_range(-0.07, 0.07),
			randf_range(0.12, 0.24),
			randf_range(-0.07, 0.07)
		)
		var raw_axis: Vector3 = Vector3(
			randf_range(-1.0, 1.0),
			randf_range(-1.0, 1.0),
			randf_range(-1.0, 1.0)
		)
		var spin_axis: Vector3 = raw_axis.normalized() if raw_axis.length_squared() > 0.001 else Vector3.UP
		var spin_angle: float = randf_range(3.5, 7.0)
		var delay: float = float(k) * 0.015

		var tween: Tween = proxy.create_tween()
		if delay > 0.0:
			tween.tween_interval(delay)
		tween.tween_method(
			func(t: float) -> void:
				if not is_instance_valid(proxy):
					return
				var inv: float = 1.0 - t
				var pos: Vector3 = (
					inv * inv * start_pos
					+ 2.0 * inv * t * mid_pos
					+ t * t * target_local_pos
				)
				var sc: float = lerpf(1.0, 0.16, t * t)
				var rot_basis: Basis = Basis(spin_axis, spin_angle * t) * start_basis
				proxy.transform = Transform3D(rot_basis.scaled(Vector3(sc, sc, sc)), pos),
			0.0,
			1.0,
			CONSUME_ANIM_DURATION
		).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_callback(_finish_visual_proxy.bind(proxy))


func _finish_visual_proxy(proxy: Node3D) -> void:
	_fx_proxies.erase(proxy)
	if is_instance_valid(proxy):
		proxy.queue_free()


func _build_visual_proxy(record: _TrashRecord) -> Node3D:
	var root: Node3D = Node3D.new()

	var edge: MeshInstance3D = MeshInstance3D.new()
	edge.mesh = _brew_edge_mesh if record.is_slim else _edge_mesh
	edge.material_override = _edge_mat
	root.add_child(edge)

	var top_face: MeshInstance3D = MeshInstance3D.new()
	top_face.mesh = _brew_face_mesh if record.is_slim else _face_mesh
	top_face.material_override = _get_reveal_material_by_variant(record.theme_id, record.reveal_variant_idx)
	top_face.transform = TOP_FACE_LOCAL_XFORM
	root.add_child(top_face)

	var bottom_face: MeshInstance3D = MeshInstance3D.new()
	bottom_face.mesh = _brew_face_mesh if record.is_slim else _face_mesh
	bottom_face.material_override = _get_cover_material(record.theme_id)
	bottom_face.transform = BOTTOM_FACE_LOCAL_XFORM
	root.add_child(bottom_face)

	if not record.flap_local_transforms.is_empty():
		var flap_mesh: Mesh = _get_flap_mesh(record.theme_id)
		var flap_mat: StandardMaterial3D = _get_flap_material(record.theme_id)
		for local_flap: Transform3D in record.flap_local_transforms:
			var flap: MeshInstance3D = MeshInstance3D.new()
			flap.mesh = flap_mesh
			flap.material_override = flap_mat
			flap.transform = local_flap
			root.add_child(flap)

	return root


func _build_trash_rigidbody(
	ticket: TicketData,
	is_slim: bool,
	variant_idx: int,
	flap_transforms: Array[Transform3D]
) -> RigidBody3D:
	var body: RigidBody3D = RigidBody3D.new()
	body.name = "TrashTicket_%d" % ticket.ticket_uid
	body.mass = 1.0
	body.continuous_cd = false
	body.can_sleep = true
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = TOSS_DAMP
	body.angular_damp = 3.2
	body.input_ray_pickable = false
	body.physics_material_override = _physics_mat
	# 持票位置与近侧护栏相交，离手后先向桌内飞，越过桌沿再启用护栏。
	body.collision_layer = 0
	body.collision_mask = 1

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
	top_face.material_override = _get_reveal_material_by_variant(ticket.theme_id, variant_idx)
	top_face.transform = TOP_FACE_LOCAL_XFORM
	body.add_child(top_face)

	# 底面：真实封面印刷面（翻面落桌时同样呈现完整真票外观）
	var bottom_face: MeshInstance3D = MeshInstance3D.new()
	bottom_face.name = "CoverFace"
	bottom_face.mesh = _brew_face_mesh if is_slim else _face_mesh
	bottom_face.material_override = _get_cover_material(ticket.theme_id)
	bottom_face.transform = BOTTOM_FACE_LOCAL_XFORM
	body.add_child(bottom_face)

	# 还原真实撕开后的翻折拉片形态（与静态合批使用完全一致的本地变换）
	var flap_mesh: Mesh = _get_flap_mesh(ticket.theme_id)
	var flap_mat: StandardMaterial3D = _get_flap_material(ticket.theme_id)
	for idx: int in range(flap_transforms.size()):
		var flap: MeshInstance3D = MeshInstance3D.new()
		flap.name = "TornFlap_%d" % idx
		flap.mesh = flap_mesh
		flap.material_override = flap_mat
		flap.transform = flap_transforms[idx]
		body.add_child(flap)

	return body


func _generate_flap_local_transforms(theme_id: String, window_count: int) -> Array[Transform3D]:
	var flaps: Array[Transform3D] = []
	if theme_id == "karrots" or theme_id == "one_nation_one_flag":
		var width: float = TICKET_WIDTH if theme_id == "karrots" else BREW_TICKET_WIDTH
		var depth: float = 0.002 if theme_id == "karrots" else 0.001
		var hinge_pos: Vector3 = Vector3(-width * 0.42, CARD_VISUAL_THICKNESS * 0.5 + 0.0004, depth)
		var hinge_rot: Vector3 = Vector3(0.0, randf_range(-0.04, 0.04), randf_range(-0.30, -0.14))
		flaps.append(Transform3D(Basis.from_euler(hinge_rot), hinge_pos))
	elif theme_id == "brew_pub_joe":
		# 五条窄拉片独立回弹，折痕始终贴近票面。
		for idx: int in range(BrewPubJoePrint.WINDOW_COUNT):
			var z_off: float = (float(idx) - 2.0) * 0.0244
			var hinge_pos: Vector3 = Vector3(-BREW_TICKET_WIDTH * 0.42, CARD_VISUAL_THICKNESS * 0.5 + 0.0005, z_off)
			var hinge_rot: Vector3 = Vector3(
				randf_range(-0.035, 0.035),
				randf_range(-0.08, 0.08),
				randf_range(-0.39, -0.15)
			)
			flaps.append(Transform3D(Basis.from_euler(hinge_rot), hinge_pos))
	else:
		# 其他多窗票从左向右撕开，在右侧留出多条微翘纸条
		var count: int = clampi(window_count, 1, 5)
		var visible_flaps: int = mini(count, 3)
		for idx: int in range(visible_flaps):
			var z_off: float = 0.0
			if visible_flaps > 1:
				z_off = (float(idx) - float(visible_flaps - 1) * 0.5) * 0.027
			var flap_pos: Vector3 = Vector3(TICKET_WIDTH * 0.49, CARD_VISUAL_THICKNESS * 0.5 + 0.0018, z_off)
			var flap_rot: Vector3 = Vector3(
				randf_range(-0.08, 0.08),
				randf_range(-0.10, 0.10),
				randf_range(0.16, 0.36)
			)
			flaps.append(Transform3D(Basis.from_euler(flap_rot), flap_pos))
	return flaps


func _is_slim_theme(theme_id: String) -> bool:
	return theme_id == "brew_pub_joe" or theme_id == "one_nation_one_flag"


func _get_flap_batch_key(theme_id: String) -> String:
	if theme_id == "karrots":
		return "flap:karrots"
	if theme_id == "one_nation_one_flag":
		return "flap:one_nation"
	if theme_id == "brew_pub_joe":
		return "flap:brew"
	return "flap:strip"


func _get_flap_mesh(theme_id: String) -> Mesh:
	if theme_id == "karrots":
		return _karrots_flap_mesh
	if theme_id == "one_nation_one_flag":
		return _one_nation_flap_mesh
	if theme_id == "brew_pub_joe":
		return _brew_flap_mesh
	return _strip_flap_mesh


func _get_flap_material(theme_id: String) -> StandardMaterial3D:
	if theme_id == "karrots" or theme_id == "one_nation_one_flag" or theme_id == "brew_pub_joe":
		return _karrots_flap_mat
	return _strip_flap_mat


func _pos_to_grid_cell(pos: Vector3) -> int:
	var nx: float = (pos.x + TABLE_HALF_W) / (TABLE_HALF_W * 2.0)
	var nz: float = (pos.z + TABLE_HALF_D) / (TABLE_HALF_D * 2.0)
	var col: int = clampi(int(floor(nx * float(PILE_GRID_COLS))), 0, PILE_GRID_COLS - 1)
	var row: int = clampi(int(floor(nz * float(PILE_GRID_ROWS))), 0, PILE_GRID_ROWS - 1)
	return row * PILE_GRID_COLS + col


func _is_in_center_zone(pos: Vector3) -> bool:
	return absf(pos.x) <= TABLE_HALF_W * 0.55 and absf(pos.z) <= TABLE_HALF_D * 0.65


func _estimate_effective_center_height() -> float:
	var h: float = _center_pile_y
	for rec: _TrashRecord in _active_entries:
		if rec == null or rec.consumed or not is_instance_valid(rec.body):
			continue
		if rec.age < TOSS_FLIGHT_SECONDS:
			continue
		var pos: Vector3 = rec.body.position
		if _is_in_center_zone(pos) and pos.y > h:
			h = pos.y
	return h


func _sample_pile_height_near(pos: Vector3) -> float:
	var nx: float = (pos.x + TABLE_HALF_W) / (TABLE_HALF_W * 2.0)
	var nz: float = (pos.z + TABLE_HALF_D) / (TABLE_HALF_D * 2.0)
	var base_col: int = clampi(int(floor(nx * float(PILE_GRID_COLS))), 0, PILE_GRID_COLS - 1)
	var base_row: int = clampi(int(floor(nz * float(PILE_GRID_ROWS))), 0, PILE_GRID_ROWS - 1)
	var max_y: float = 0.0
	for dr: int in range(-1, 2):
		var r: int = base_row + dr
		if r < 0 or r >= PILE_GRID_ROWS:
			continue
		for dc: int in range(-1, 2):
			var c: int = base_col + dc
			if c < 0 or c >= PILE_GRID_COLS:
				continue
			var cell_y: float = _cell_max_y[r * PILE_GRID_COLS + c]
			if cell_y > max_y:
				max_y = cell_y
	return max_y


func _get_record_y(record: _TrashRecord) -> float:
	if record.frozen:
		return record.transform.origin.y
	if is_instance_valid(record.body):
		return record.body.position.y
	return record.transform.origin.y


func _sort_record_by_y_desc(a: _TrashRecord, b: _TrashRecord) -> bool:
	var ay: float = a.transform.origin.y
	var by: float = b.transform.origin.y
	if not is_equal_approx(ay, by):
		return ay > by
	return a.spawn_seq > b.spawn_seq


func _sort_record_for_consume(a: _TrashRecord, b: _TrashRecord) -> bool:
	var ay: float = _get_record_y(a)
	var by: float = _get_record_y(b)
	if not is_equal_approx(ay, by):
		return ay > by
	return a.spawn_seq > b.spawn_seq


func _make_batch_aabb() -> AABB:
	var pad: float = 0.30
	return AABB(
		Vector3(-TABLE_HALF_W - pad, -0.10, -TABLE_HALF_D - pad),
		Vector3((TABLE_HALF_W + pad) * 2.0, _batch_aabb_max_y + 0.10, (TABLE_HALF_D + pad) * 2.0)
	)


func _update_batch_aabb_if_needed() -> void:
	if _pile_peak_y + 0.50 <= _batch_aabb_max_y:
		return
	_batch_aabb_max_y = _pile_peak_y + 1.0
	var aabb: AABB = _make_batch_aabb()
	for key: Variant in _batch_buckets.keys():
		var bucket: _BatchBucket = _batch_buckets[key] as _BatchBucket
		if bucket != null and is_instance_valid(bucket.node):
			bucket.node.custom_aabb = aabb


func _init_pile_containers() -> void:
	_cell_max_y.resize(PILE_GRID_COLS * PILE_GRID_ROWS)
	for c: int in range(_cell_max_y.size()):
		_cell_max_y[c] = 0.0

	_batches_root = Node3D.new()
	_batches_root.name = "FrozenBatches"
	add_child(_batches_root)

	_static_colliders_root = Node3D.new()
	_static_colliders_root.name = "FrozenColliders"
	add_child(_static_colliders_root)

	_core_support_body = StaticBody3D.new()
	_core_support_body.name = "PileCoreSupport"
	_core_support_body.collision_layer = 1
	_core_support_body.collision_mask = 0
	_core_support_body.input_ray_pickable = false
	_core_support_body.physics_material_override = _physics_mat
	add_child(_core_support_body)

	_fx_proxies_root = Node3D.new()
	_fx_proxies_root.name = "ConsumeFxProxies"
	add_child(_fx_proxies_root)


func _resolve_spawn_transform(ticket: TicketData) -> Transform3D:
	var parent_node: Node = get_parent()
	if parent_node != null:
		var controller: Node = parent_node.get_node_or_null("TicketController")
		if controller != null:
			var active_node: Node3D = controller.get_node_or_null("ActiveTicket_%d" % ticket.ticket_uid) as Node3D
			if active_node != null and active_node.is_inside_tree():
				return global_transform.affine_inverse() * active_node.global_transform
	# 桌面可能已移动或重新挂载，按当前变换将镜头标记转换到废票堆局部空间。
	var marker_local: Transform3D = Transform3D(
		Basis(
			Vector3(1.0, 0.0, 0.0),
			Vector3(0.0, 0.497571, -0.867423),
			Vector3(0.0, 0.867423, 0.497571)
		),
		Vector3(0.0, 0.86, 0.51)
	)
	var cursor: Node = get_parent()
	while cursor != null:
		var marker: Node3D = cursor.get_node_or_null("TableMarker") as Node3D
		if marker != null:
			marker_local = global_transform.affine_inverse() * marker.global_transform
			break
		cursor = cursor.get_parent()
	var view_basis: Basis = marker_local.basis.orthonormalized()
	return Transform3D(view_basis, marker_local.origin - view_basis.z * CLOSEUP_DISTANCE)


func _build_table_guards() -> void:
	# 仅对废票生效的加高隐形桌沿护栏（第 4 碰撞层），避免高堆废票从桌边滑出世界。
	_guard_body = StaticBody3D.new()
	_guard_body.name = "TableEdgeGuards"
	_guard_body.collision_layer = GUARD_COLLISION_LAYER
	_guard_body.collision_mask = 0
	_guard_body.input_ray_pickable = false
	add_child(_guard_body)

	var wall_h: float = GUARD_WALL_HEIGHT
	var wall_t: float = 0.08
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
		_guard_body.add_child(cs)


## 折痕为局部原点，沿 -X 拱起后向自由端舒展。飞行、静止合批与吸入共用网格。
func _curled_flap(length: float, width: float) -> ArrayMesh:
	const SEGMENTS: int = 6
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(SEGMENTS + 1):
		var t: float = float(i) / SEGMENTS
		var arch: float = length * 0.075 * sin(PI * t)
		for side: int in [-1, 1]:
			var curl: float = length * 0.033 * side * t * t
			var half_width: float = width * 0.5 - (0.0015 if i == SEGMENTS else 0.0)
			surface.set_uv(Vector2(t, 0.0 if side < 0 else 1.0))
			surface.add_vertex(Vector3(-length * t, arch + curl, side * half_width))
		if i > 0:
			var start: int = (i - 1) * 2
			for offset: int in [0, 1, 2, 2, 1, 3]:
				surface.add_index(start + offset)
	surface.generate_normals()
	return surface.commit()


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

	_karrots_flap_mesh = _curled_flap(0.052, 0.098)
	_brew_flap_mesh = _curled_flap(0.038, 0.018)
	_one_nation_flap_mesh = _curled_flap(0.044, 0.114)

	_strip_flap_mesh = BoxMesh.new()
	_strip_flap_mesh.size = Vector3(0.018, 0.0006, 0.015)

	_edge_mat = _make_paper_material(null, Color("#e3dac6"))
	_edge_mat.roughness = 0.94

	_karrots_flap_mat = _make_paper_material(Surfaces.new().card_fibers(), Color(0.68, 0.65, 0.60))
	_karrots_flap_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_karrots_flap_mat.texture_repeat = false
	_karrots_flap_mat.roughness = 0.92
	_karrots_flap_mat.metallic_specular = 0.12

	_strip_flap_mat = _make_paper_material(null, Color("#dfd5be"))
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
	if DisplayServer.get_name() == "headless":
		return
	# 启动阶段将所有废票模板烘焙纳入全局低优先级串行队列（每帧最多 1~2 次回读），消除首帧并发停顿。
	for theme_id: String in _themes_by_id:
		var theme: TicketThemeData = _themes_by_id[theme_id] as TicketThemeData
		if theme == null:
			continue
		if theme_id == "karrots":
			var cover_sample: TicketData = _make_sample_loser(theme, 101)
			_bake_control_once(
				func() -> Control: return KarrotsPrint.new(KarrotsPrint.Plate.COVER, cover_sample, theme),
				_cover_materials[theme_id] as StandardMaterial3D,
				BAKE_TEX_SIZE,
				theme_id
			)
			for v: int in range(_karrots_reveal_variants.size()):
				var sample: TicketData = _make_sample_loser(theme, 311 + v * 79)
				_bake_control_once(
					func() -> Control: return KarrotsPrint.new(KarrotsPrint.Plate.RESULT, sample, theme),
					_karrots_reveal_variants[v],
					BAKE_TEX_SIZE,
					theme_id
				)
		elif theme_id == "brew_pub_joe":
			var cover_sample: TicketData = _make_sample_loser(theme, 202)
			_bake_control_once(
				func() -> Control: return BrewPubJoePrint.new(BrewPubJoePrint.Plate.COVER, cover_sample, theme),
				_cover_materials[theme_id] as StandardMaterial3D,
				BREW_BAKE_TEX_SIZE,
				theme_id
			)
			for v: int in range(_brew_reveal_variants.size()):
				var sample: TicketData = _make_sample_loser(theme, 419 + v * 83)
				_bake_control_once(
					func() -> Control: return BrewPubJoePrint.new(BrewPubJoePrint.Plate.RESULT, sample, theme),
					_brew_reveal_variants[v],
					BREW_BAKE_TEX_SIZE,
					theme_id
				)
		elif theme_id == "one_nation_one_flag":
			var cover_sample: TicketData = _make_sample_loser(theme, 303)
			_bake_control_once(
				func() -> Control: return OneNationPrint.new(OneNationPrint.Plate.COVER, cover_sample, theme),
				_cover_materials[theme_id] as StandardMaterial3D,
				BREW_BAKE_TEX_SIZE,
				theme_id
			)
			for v: int in range(_one_nation_reveal_variants.size()):
				var sample: TicketData = _make_sample_loser(theme, 521 + v * 89)
				_bake_control_once(
					func() -> Control: return OneNationPrint.new(OneNationPrint.Plate.RESULT, sample, theme),
					_one_nation_reveal_variants[v],
					BREW_BAKE_TEX_SIZE,
					theme_id
				)
		else:
			var sample_loser: TicketData = _make_sample_loser(theme, 501 + theme.price * 17)
			var bold_ref: SystemFont = _bold_font
			var reg_ref: SystemFont = _reg_font
			_bake_control_once(
				func() -> Control: return _LosingRevealCanvas.new(sample_loser, theme, bold_ref, reg_ref),
				_reveal_materials[theme_id] as StandardMaterial3D
			)
			_bake_control_once(
				func() -> Control: return _MiniCoverCanvas.new(theme, bold_ref),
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


func _bake_control_once(
	canvas_factory: Callable,
	target_mat: StandardMaterial3D,
	tex_size: Vector2i = BAKE_TEX_SIZE,
	art_theme_id: String = ""
) -> void:
	if DisplayServer.get_name() == "headless" or target_mat == null:
		return
	var mat_id: int = target_mat.get_instance_id()
	var ready_cb: Callable = Callable()
	if not art_theme_id.is_empty():
		ready_cb = func() -> bool: return Surfaces.is_ticket_art_ready(art_theme_id)
	Surfaces.enqueue_viewport_bake(
		self,
		tex_size,
		canvas_factory,
		func(baked: ImageTexture) -> void:
			var mat: StandardMaterial3D = instance_from_id(mat_id) as StandardMaterial3D
			if mat != null:
				mat.albedo_texture = baked
				mat.emission_texture = baked,
		2,
		true,
		ready_cb
	)


func _make_paper_material(tex: Texture2D, tint: Color = Color("#f4f3ef")) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	# 桌面比手持位置更靠近台灯，降低漫反射权重，用同一张印刷图保留暗部细节。
	mat.albedo_texture = tex
	mat.albedo_color = tint.darkened(0.75)
	mat.emission_enabled = true
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	mat.emission = tint
	mat.emission_texture = tex
	mat.emission_energy_multiplier = 0.56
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


func _pick_reveal_variant_index(theme_id: String) -> int:
	if theme_id == "karrots" and not _karrots_reveal_variants.is_empty():
		var idx: int = _variant_cursor % _karrots_reveal_variants.size()
		_variant_cursor += 1
		return idx
	if theme_id == "brew_pub_joe" and not _brew_reveal_variants.is_empty():
		var idx: int = _variant_cursor % _brew_reveal_variants.size()
		_variant_cursor += 1
		return idx
	if theme_id == "one_nation_one_flag" and not _one_nation_reveal_variants.is_empty():
		var idx: int = _variant_cursor % _one_nation_reveal_variants.size()
		_variant_cursor += 1
		return idx
	return -1


func _get_reveal_material_by_variant(theme_id: String, variant_idx: int) -> StandardMaterial3D:
	if theme_id == "karrots" and variant_idx >= 0 and variant_idx < _karrots_reveal_variants.size():
		return _karrots_reveal_variants[variant_idx]
	if theme_id == "brew_pub_joe" and variant_idx >= 0 and variant_idx < _brew_reveal_variants.size():
		return _brew_reveal_variants[variant_idx]
	if theme_id == "one_nation_one_flag" and variant_idx >= 0 and variant_idx < _one_nation_reveal_variants.size():
		return _one_nation_reveal_variants[variant_idx]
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
	GameState.set_trash_count(get_trash_count())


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
