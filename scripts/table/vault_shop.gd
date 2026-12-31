extends Node3D
class_name VaultShop

## 兑奖台下方双门装甲保险柜黑市商店：
## 管理双门开合动画、柜内双层货架与照明、6 款程序化 3D 黑市道具展台、悬停高亮与点击购买。

const Aged = preload("res://scripts/slot/slot_aged_surfaces.gd")
const Props = preload("res://scripts/scene/shop_prop_builder.gd")
const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const Detail = preload("res://scripts/scene/machined_detail.gd")
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")
const Catalog = preload("res://scripts/core/shop_catalog.gd")

const DOOR_OPEN_ANGLE_RAD: float = deg_to_rad(112.0)
const DOOR_OPEN_DELAY: float = 0.14
const DOOR_OPEN_DURATION: float = 0.50
const DOOR_CLOSE_DURATION: float = 0.38

const SHELF_TOP_Y: float = -0.440
const SHELF_BOTTOM_Y: float = -0.764
const SLOT_XS: Array[float] = [-0.34, 0.0, 0.34]
const ITEM_Z: float = 0.112
const PLACARD_Z: float = 0.324

const COLOR_AMBER: Color = Color("#ffbe3b")
const COLOR_MINT: Color = Color("#55ffda")
const COLOR_EMERALD: Color = Color("#6bffa3")
const COLOR_RED: Color = Color("#ff4769")
const COLOR_MUTED: Color = Color("#9aa3bc")

var _geo: Geometry = Geometry.new()
var _surfaces: Surfaces = Surfaces.new()
var _props: Props = Props.new()
var _display_store: Node3D
var _display_models: Dictionary = {}
var _prewarm_item_index: int = 0
var _font: SystemFont

var _left_door_pivot: Node3D
var _right_door_pivot: Node3D
var _door_tween: Tween
var _cam_dial: Node3D
var _bolt_carriers: Array[Node3D] = []
var _cabinet_brightness: float = 0.0

var _steel_mat: StandardMaterial3D
var _dark_steel_mat: StandardMaterial3D
var _brass_mat: StandardMaterial3D
var _ink_mat: StandardMaterial3D
var _velvet_mat: StandardMaterial3D
var _led_strip_amber: StandardMaterial3D
var _led_strip_mint: StandardMaterial3D

var _interior_root: Node3D
var _upper_light: OmniLight3D
var _lower_light: OmniLight3D
var _upper_scope_label: Label3D
var _lower_scope_label: Label3D
var _door_click_area: Area3D
var _door_hint_label: Label3D

var _is_open: bool = false
var _return_station: String = "machine"
var _door_hovered: bool = false
var _hovered_slot_index: int = -1
var _hovered_item_id: String = ""
var _pulse_time: float = 0.0

## 固定 6 槽展台列表（slot 0~2 上层，slot 3~5 下层）
## 每项：{ index, root, model_root, base_y, rim_mat, title_lbl, price_lbl, area, phase, item_id, bounce_tween, enter_tween }
var _slots: Array[Dictionary] = []


func bind_door_pivots(left_pivot: Node3D, right_pivot: Node3D) -> void:
	_left_door_pivot = left_pivot
	_right_door_pivot = right_pivot


func is_vault_open() -> bool:
	return _is_open


func get_slot_item_id(slot_index: int) -> String:
	if slot_index < 0 or slot_index >= _slots.size():
		return ""
	return str(_slots[slot_index].get("item_id", ""))


func get_upper_scope_text() -> String:
	return _upper_scope_label.text if _upper_scope_label != null else ""


func get_lower_scope_text() -> String:
	return _lower_scope_label.text if _lower_scope_label != null else ""


func _ready() -> void:
	_init_resources()
	_build_interior_cabinet()
	_build_vault_trim()
	_build_item_pedestals()
	_build_door_interaction()
	_display_store = Node3D.new()
	_display_store.name = "DisplayStorage"
	_display_store.visible = false
	add_child(_display_store)

	EventBus.display_item_clicked.connect(_on_display_clicked)
	EventBus.station_changed.connect(_on_station_changed)
	EventBus.active_game_changed.connect(_on_active_game_changed)
	EventBus.vault_shop_toggle_requested.connect(_on_vault_shop_toggle_requested)
	EventBus.vault_shop_slots_changed.connect(_on_vault_shop_slots_changed)
	EventBus.vault_shop_refresh_requested.connect(_on_vault_shop_refresh_requested)
	EventBus.money_changed.connect(_on_money_changed)
	EventBus.upgrade_state_changed.connect(_on_upgrade_state_changed)
	EventBus.game_reset.connect(_on_game_reset)

	_update_scope_signs()
	_apply_slots(GameState.vault_shop_slots, false)
	_sync_interaction_states()


func _exit_tree() -> void:
	if _is_open:
		GameState.is_vault_opening = false
	if _door_hovered or not _hovered_item_id.is_empty():
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _process(delta: float) -> void:
	if not _is_open:
		if _door_hovered and _door_hint_label != null:
			_pulse_time += delta
			var wave: float = 0.5 + 0.5 * sin(_pulse_time * 5.0)
			_door_hint_label.modulate = COLOR_AMBER.lerp(Color.WHITE, wave * 0.45)
		return

	_pulse_time += delta
	for slot_idx: int in range(_slots.size()):
		var slot: Dictionary = _slots[slot_idx]
		var item_id: String = str(slot.get("item_id", ""))
		var model_root: Node3D = slot["model_root"] as Node3D
		if item_id.is_empty() or model_root == null or not model_root.visible:
			continue
		var enter_tw: Tween = slot.get("enter_tween") as Tween
		if enter_tw != null and enter_tw.is_valid():
			continue
		var base_y: float = float(slot["base_y"])
		var is_hovered: bool = slot_idx == _hovered_slot_index
		var prev_hb: float = float(slot.get("hover_blend", 0.0))
		var hb: float = lerpf(prev_hb, 1.0 if is_hovered else 0.0, minf(1.0, delta * 8.5))
		slot["hover_blend"] = hb
		var phase: float = float(slot["phase"])
		var anim_phase: float = float(slot.get("anim_phase", phase)) + delta * lerpf(1.0, 2.6, hb)
		slot["anim_phase"] = anim_phase

		# Shared showcase carrier: gentle ambient float + smooth hover lift & Y-sway.
		var bob: float = sin(anim_phase * 1.65 + phase) * lerpf(0.0014, 0.0045, hb)
		var lift: float = 0.012 * hb
		model_root.position.y = lerpf(model_root.position.y, base_y + lift + bob, minf(1.0, delta * 12.0))
		var target_rot_y: float = sin(anim_phase * 0.95) * 0.16 * hb
		model_root.rotation.y = lerpf(model_root.rotation.y, target_rot_y, minf(1.0, delta * 8.0))

		if model_root.get_child_count() > 0 and model_root.get_child(0).has_meta("shelf"):
			Props.sample_shelf_idle(model_root.get_child(0) as Node3D, anim_phase, _pulse_time, hb)
		else:
			_preview_device(model_root, is_hovered, hb, delta)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.get_modifiers_mask() != 0:
		return
	if key.keycode == KEY_B and not _is_open:
		GameState.request_station("vault_shop")
		get_viewport().set_input_as_handled()
	elif key.keycode in [KEY_B, KEY_ESCAPE] and _is_open and GameState.current_station == "vault_shop":
		close_vault()
		get_viewport().set_input_as_handled()
	elif key.keycode == KEY_R:
		if GameState.current_station == "vault_shop" and _is_open:
			EventBus.vault_shop_refresh_requested.emit()
			get_viewport().set_input_as_handled()


func open_vault() -> void:
	if _is_open:
		if GameState.current_station != "vault_shop":
			EventBus.station_changed.emit("vault_shop")
		return

	if GameState.current_station in ["machine", "table", "cashout"]:
		_return_station = GameState.current_station
	_is_open = true
	_door_hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	_sync_interaction_states()
	_refresh_all_pedestals()

	EventBus.vault_shop_toggled.emit(true)
	EventBus.sfx_requested.emit("vault_unlock", 1.0)
	EventBus.station_changed.emit("vault_shop")

	_animate_doors(true)


func close_vault(return_to_origin: bool = true) -> void:
	if not _is_open:
		return
	var navigate_back: bool = return_to_origin and GameState.current_station == "vault_shop"
	if navigate_back and not GameState.can_request_station(_return_station):
		GameState.buffer_station_exit()
		return

	_is_open = false
	_clear_item_hover()
	_reset_previews()
	_sync_interaction_states()

	EventBus.vault_shop_toggled.emit(false)
	EventBus.sfx_requested.emit("vault_close", 1.0)

	_animate_doors(false)

	if navigate_back:
		GameState.request_station(_return_station)


func _set_cabinet_brightness(level: float) -> void:
	_cabinet_brightness = level
	if _cam_dial != null:
		_cam_dial.rotation.z = -PI * 0.5 * smoothstep(0.0, 0.4, level)
		for carrier: Node3D in _bolt_carriers:
			carrier.position.x = -carrier.basis.x.x * 0.026 * smoothstep(0.0, 0.24, level)
	for lamp: OmniLight3D in [_upper_light, _lower_light]:
		lamp.visible = _is_open or level > 0.0
		lamp.light_energy = 0.35 * level
	_led_strip_amber.emission_energy_multiplier = 0.55 * level
	_led_strip_mint.emission_energy_multiplier = 0.55 * level


func _animate_doors(opening: bool) -> void:
	GameState.is_vault_opening = false
	if _door_tween != null and _door_tween.is_valid():
		_door_tween.kill()
	var target_brightness: float = 1.0 if opening else 0.0
	if _left_door_pivot == null or _right_door_pivot == null:
		_set_cabinet_brightness(target_brightness)
		return

	var target_left: float = -DOOR_OPEN_ANGLE_RAD if opening else 0.0
	var target_right: float = DOOR_OPEN_ANGLE_RAD if opening else 0.0

	if DisplayServer.get_name() == "headless":
		_left_door_pivot.rotation.y = target_left
		_right_door_pivot.rotation.y = target_right
		_set_cabinet_brightness(target_brightness)
		return
	_door_tween = create_tween()
	if opening:
		GameState.is_vault_opening = true
		_door_tween.finished.connect(func() -> void:
			GameState.is_vault_opening = false
		)
		# 解锁时先启用光源，门扇开始运动后再从当前亮度渐亮。
		_set_cabinet_brightness(_cabinet_brightness)
		_door_tween.tween_interval(DOOR_OPEN_DELAY)
		_door_tween.tween_callback(func() -> void:
			EventBus.sfx_requested.emit("vault_open", 1.0)
		)
		_door_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		_door_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	var duration: float = DOOR_OPEN_DURATION if opening else DOOR_CLOSE_DURATION
	_door_tween.tween_property(_left_door_pivot, "rotation:y", target_left, duration)
	_door_tween.parallel().tween_property(_right_door_pivot, "rotation:y", target_right, duration)
	_door_tween.parallel().tween_method(_set_cabinet_brightness, _cabinet_brightness, target_brightness, duration)


func _on_station_changed(station_name: String) -> void:
	# 保险柜与执照架互切时保留上一次常规工位，避免返回空界面。
	if station_name in ["machine", "table", "cashout"]:
		_return_station = station_name
	if station_name != "vault_shop" and _is_open:
		close_vault(false)
	_sync_interaction_states()


func _on_active_game_changed(_game_id: String) -> void:
	_clear_item_hover()
	_reset_previews()
	_update_scope_signs()


func _on_vault_shop_toggle_requested(want_open: bool) -> void:
	if want_open:
		open_vault()
	else:
		close_vault(true)


func _on_vault_shop_slots_changed(slots: Array[String], _refresh_cost: int) -> void:
	_apply_slots(slots, _is_open)


func _on_vault_shop_refresh_requested() -> void:
	if not _is_open or GameState.current_station != "vault_shop":
		return
	if GameState.get_available_shop_candidates().is_empty():
		EventBus.sfx_requested.emit("button_click", 0.82)
		EventBus.toast_requested.emit("黑市商品已全部满级，没有可刷新货源", "normal")
		return
	var cost: int = GameState.get_shop_refresh_cost()
	if GameState.cash < cost:
		EventBus.sfx_requested.emit("button_click", 0.82)
		EventBus.toast_requested.emit("现金不足！刷新货架需要 $%d" % cost, "normal")
		return
	if GameState.refresh_vault_shop():
		EventBus.sfx_requested.emit("shop_refresh", randf_range(0.97, 1.04))
		EventBus.toast_requested.emit("已刷新黑市货架 (-$%d)" % cost, "normal")


func _on_money_changed(_new_amount: int, _delta: int) -> void:
	_refresh_all_pedestals()


func _on_upgrade_state_changed(item_id: String, _value: int) -> void:
	var item: Catalog.ShopItemData = Catalog.get_item(item_id)
	if item != null and _has_level_preview(item):
		for slot: Dictionary in _slots:
			if slot["item_id"] == item_id:
				var holder: Node3D = slot["model_root"] as Node3D
				var next: Node3D = _prepare_display(item)
				if next.get_parent() != holder:
					if holder.get_child_count() > 0:
						holder.get_child(0).reparent(_display_store, false)
					next.reparent(holder, false)
				var anim_phase: float = float(slot.get("anim_phase", float(slot["phase"])))
				var hb: float = float(slot.get("hover_blend", 0.0))
				Props.sample_shelf_idle(next, anim_phase, _pulse_time, hb)
	_refresh_all_pedestals()


func _on_game_reset() -> void:
	GameState.is_vault_opening = false
	if _door_tween != null and _door_tween.is_valid():
		_door_tween.kill()
	_is_open = false
	_return_station = "machine"
	_set_cabinet_brightness(0.0)
	_door_hovered = false
	_clear_item_hover()
	_reset_previews()
	if _left_door_pivot != null:
		_left_door_pivot.rotation.y = 0.0
	if _right_door_pivot != null:
		_right_door_pivot.rotation.y = 0.0
	_update_scope_signs()
	_sync_interaction_states()
	_refresh_all_pedestals()


func _sync_interaction_states() -> void:
	var at_cashout: bool = GameState.current_station == "cashout"
	var at_vault: bool = GameState.current_station == "vault_shop" and _is_open

	if _door_click_area != null:
		_door_click_area.input_ray_pickable = at_cashout and not _is_open
	if _door_hint_label != null:
		_door_hint_label.visible = at_cashout and not _is_open
		if not _door_hovered:
			_door_hint_label.modulate = Color(0.95, 0.78, 0.42, 0.85)

	for slot_idx: int in range(_slots.size()):
		var slot: Dictionary = _slots[slot_idx]
		var area: Area3D = slot["area"] as Area3D
		var item_id: String = str(slot.get("item_id", ""))
		if area != null:
			area.input_ray_pickable = at_vault and not item_id.is_empty()


func _clear_item_hover() -> void:
	if _hovered_slot_index < 0 and _hovered_item_id.is_empty():
		return
	var prev_idx: int = _hovered_slot_index
	_hovered_slot_index = -1
	_hovered_item_id = ""
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if prev_idx >= 0 and prev_idx < _slots.size():
		_refresh_slot(prev_idx)
	EventBus.shop_item_hovered.emit("")


func _on_door_mouse_entered() -> void:
	if GameState.current_station != "cashout" or _is_open:
		return
	_door_hovered = true
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	if _door_hint_label != null:
		_door_hint_label.modulate = COLOR_AMBER


func _on_door_mouse_exited() -> void:
	if not _door_hovered:
		return
	_door_hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if _door_hint_label != null:
		_door_hint_label.modulate = Color(0.95, 0.78, 0.42, 0.85)


func _on_slot_mouse_entered(slot_index: int) -> void:
	if not _is_open or GameState.current_station != "vault_shop":
		return
	if slot_index < 0 or slot_index >= _slots.size():
		return
	var item_id: String = str(_slots[slot_index].get("item_id", ""))
	if item_id.is_empty():
		return
	if _hovered_slot_index == slot_index and _hovered_item_id == item_id:
		return
	var prev_idx: int = _hovered_slot_index
	_hovered_slot_index = slot_index
	_hovered_item_id = item_id
	if prev_idx >= 0 and prev_idx < _slots.size():
		_refresh_slot(prev_idx)
	_refresh_slot(slot_index)
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	EventBus.shop_item_hovered.emit(item_id)


func _on_slot_mouse_exited(slot_index: int) -> void:
	if _hovered_slot_index != slot_index:
		return
	_hovered_slot_index = -1
	_hovered_item_id = ""
	if slot_index >= 0 and slot_index < _slots.size():
		_refresh_slot(slot_index)
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	EventBus.shop_item_hovered.emit("")


func _on_display_clicked(slot_index: int) -> void:
	if not _is_open or GameState.current_station != "vault_shop":
		return
	if _door_tween != null and _door_tween.is_valid():
		EventBus.sfx_requested.emit("button_click", 0.82)
		return
	if slot_index < 0 or slot_index >= _slots.size():
		return
	var item_id: String = str(_slots[slot_index].get("item_id", ""))
	if not item_id.is_empty():
		_attempt_purchase(slot_index, item_id)


func _attempt_purchase(slot_index: int, item_id: String) -> void:
	var item: Catalog.ShopItemData = Catalog.get_item(item_id)
	if item == null:
		return
	if GameState.is_shop_item_maxed(item_id):
		EventBus.sfx_requested.emit("button_click", 0.85)
		EventBus.toast_requested.emit("「%s」已达到最高等级" % item.display_name, "normal")
		_play_slot_nudge(slot_index, false)
		return

	var cost: int = GameState.get_shop_item_price(item_id)
	if GameState.cash < cost:
		EventBus.sfx_requested.emit("button_click", 0.82)
		EventBus.toast_requested.emit("现金不足！购买「%s」需要 $%d" % [item.display_name, cost], "normal")
		_play_slot_nudge(slot_index, false)
		return

	if GameState.purchase_shop_item(item_id):
		EventBus.sfx_requested.emit("shop_buy", randf_range(0.98, 1.04))
		var new_val: int = GameState.get_upgrade_level(item_id)
		var msg: String
		if item.item_type == Catalog.TYPE_CONSUMABLE:
			msg = "购入「%s」(-$%d)！当前剩余 %d 次充能" % [item.display_name, cost, new_val]
		elif item.item_type == Catalog.TYPE_TIERED:
			msg = "升级「%s」至 Lv.%d (-$%d)！" % [item.display_name, new_val, cost]
		else:
			msg = "已入手「%s」(-$%d)！效果立即生效" % [item.display_name, cost]
		EventBus.toast_requested.emit(msg, "win")
		_play_slot_nudge(slot_index, true)
		_refresh_all_pedestals()
		if _hovered_slot_index == slot_index:
			EventBus.shop_item_hovered.emit(item_id)


func _play_slot_nudge(slot_index: int, success: bool) -> void:
	if slot_index < 0 or slot_index >= _slots.size():
		return
	var slot: Dictionary = _slots[slot_index]
	var model_root: Node3D = slot["model_root"] as Node3D
	if model_root == null or not model_root.visible:
		return
	if DisplayServer.get_name() == "headless":
		return
	var prev_tw: Tween = slot.get("bounce_tween") as Tween
	if prev_tw != null and prev_tw.is_valid():
		prev_tw.kill()
	model_root.position.x = 0.0
	model_root.scale = Vector3.ONE
	var tw: Tween = model_root.create_tween()
	if success:
		tw.tween_property(model_root, "scale", Vector3(1.038, 1.045, 1.038), 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(model_root, "scale", Vector3.ONE, 0.17).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		# Restrained horizontal shake + base-anchored micro-press (zero shelf or neighbor clipping).
		tw.tween_property(model_root, "position:x", -0.0055, 0.04).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(model_root, "scale", Vector3(1.022, 0.96, 1.022), 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(model_root, "position:x", 0.0048, 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		tw.parallel().tween_property(model_root, "scale", Vector3.ONE, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(model_root, "position:x", -0.0022, 0.045).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(model_root, "position:x", 0.0, 0.045).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	slot["bounce_tween"] = tw


## 供主场景在空闲帧渐进预热 1 件未构建的黑市 3D 展品（优先老虎机专精道具）；全部就绪后返回 true。
func prewarm_next_display() -> bool:
	# main.gd 在无头模式不启动后台预热，显式调用仍可逐件构建并检查缓存。
	if _display_store == null:
		return true
	var items: Array[Catalog.ShopItemData] = Catalog.get_all_items()
	for item: Catalog.ShopItemData in items:
		if item != null and item.item_id.begins_with("slot_") and not _display_models.has(item.item_id):
			_prepare_display(item)
			return false
	while _prewarm_item_index < items.size():
		var item: Catalog.ShopItemData = items[_prewarm_item_index]
		_prewarm_item_index += 1
		if item != null and not _display_models.has(item.item_id):
			_prepare_display(item)
			return false
	return true


func _has_level_preview(item: Catalog.ShopItemData) -> bool:
	return item.item_id == Catalog.ID_LUCKY_MAGNET or item.mesh_type == "bj_magnetic_shoe"


func _prepare_display(item: Catalog.ShopItemData) -> Node3D:
	if _has_level_preview(item) and GameState.get_upgrade_level(item.item_id) >= 1:
		var key: String = item.item_id + "_lv2"
		if not _display_models.has(key):
			if item.mesh_type == "bj_magnetic_shoe":
				_display_models[key] = _props.build_bj_magnetic_shoe(_display_store, true, 2)
			else:
				_display_models[key] = _props.build_magnet(_display_store, true, 2)
		return _display_models[key] as Node3D
	if not _display_models.has(item.item_id):
		_props.build_display(_display_store, item.mesh_type)
		_display_models[item.item_id] = _display_store.get_child(-1)
	return _display_models[item.item_id] as Node3D


func _apply_slots(slots: Array[String], animate: bool) -> void:
	_reset_previews()
	# 每次货架刷新内每件商品最多出现一次；先将移出的展品归还缓存仓，再按需挂回，避免切模式销毁重建。
	for i: int in range(_slots.size()):
		var old_model: Node3D = _slots[i]["model_root"] as Node3D
		if i >= slots.size() or str(_slots[i].get("item_id", "")) != slots[i]:
			for child: Node in old_model.get_children():
				child.reparent(_display_store, false)
	for slot_idx: int in range(_slots.size()):
		var slot: Dictionary = _slots[slot_idx]
		var new_item_id: String = slots[slot_idx] if slot_idx < slots.size() else ""
		var item: Catalog.ShopItemData = Catalog.get_item(new_item_id) if not new_item_id.is_empty() else null
		if item == null:
			new_item_id = ""
		slot["item_id"] = new_item_id
		slot["hover_blend"] = 0.0
		slot["anim_phase"] = float(slot["phase"])

		var prev_bounce: Tween = slot.get("bounce_tween") as Tween
		if prev_bounce != null and prev_bounce.is_valid():
			prev_bounce.kill()
		slot["bounce_tween"] = null
		var prev_enter: Tween = slot.get("enter_tween") as Tween
		if prev_enter != null and prev_enter.is_valid():
			prev_enter.kill()
		slot["enter_tween"] = null

		var model_root: Node3D = slot["model_root"] as Node3D
		var base_y: float = float(slot["base_y"])

		model_root.position = Vector3(0.0, base_y, ITEM_Z)
		model_root.rotation = Vector3.ZERO
		model_root.scale = Vector3.ONE

		if item != null:
			var desired: Node3D = _prepare_display(item)
			if desired.get_parent() != model_root:
				if model_root.get_child_count() > 0:
					model_root.get_child(0).reparent(_display_store, false)
				desired.reparent(model_root, false)
			model_root.visible = true
			if desired.has_meta("shelf"):
				Props.sample_shelf_idle(desired, float(slot["anim_phase"]), _pulse_time, 0.0)
			if animate and DisplayServer.get_name() != "headless":
				model_root.scale = Vector3.ONE * 0.01
				var delay: float = float(slot_idx) * 0.026
				var enter_tw: Tween = model_root.create_tween()
				if delay > 0.0:
					enter_tw.tween_interval(delay)
				enter_tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				enter_tw.tween_property(model_root, "scale", Vector3.ONE, 0.22)
				slot["enter_tween"] = enter_tw
		else:
			model_root.visible = false

		_refresh_slot(slot_idx)

	_sync_interaction_states()
	if _hovered_slot_index >= 0 and _hovered_slot_index < _slots.size():
		var hovered_now: String = str(_slots[_hovered_slot_index].get("item_id", ""))
		if hovered_now.is_empty():
			_clear_item_hover()
		else:
			_hovered_item_id = hovered_now
			_refresh_slot(_hovered_slot_index)
			EventBus.shop_item_hovered.emit(_hovered_item_id)


func _refresh_all_pedestals() -> void:
	for slot_idx: int in range(_slots.size()):
		_refresh_slot(slot_idx)


func _refresh_slot(slot_index: int) -> void:
	if slot_index < 0 or slot_index >= _slots.size():
		return
	var slot: Dictionary = _slots[slot_index]
	var item_id: String = str(slot.get("item_id", ""))
	var rim_mat: StandardMaterial3D = slot["rim_mat"] as StandardMaterial3D
	var title_lbl: Label3D = slot["title_lbl"] as Label3D
	var price_lbl: Label3D = slot["price_lbl"] as Label3D
	var is_hovered: bool = _is_open and _hovered_slot_index == slot_index and not item_id.is_empty()

	var item: Catalog.ShopItemData = Catalog.get_item(item_id) if not item_id.is_empty() else null
	if item == null:
		title_lbl.text = "空位"
		price_lbl.text = "---"
		_fit_caption(title_lbl, 0.022, 0.157)
		_fit_caption(price_lbl, 0.026, 0.106)
		title_lbl.modulate = COLOR_MUTED
		price_lbl.modulate = COLOR_MUTED.darkened(0.30)
		rim_mat.albedo_color = Color("#3a3e4f")
		rim_mat.emission = Color("#3a3e4f")
		rim_mat.emission_energy_multiplier = 0.08
		return

	var level: int = GameState.get_upgrade_level(item_id)
	var maxed: bool = GameState.is_shop_item_maxed(item_id)
	var price: int = GameState.get_shop_item_price(item_id)
	var affordable: bool = (not maxed) and price > 0 and GameState.cash >= price

	if item.item_type == Catalog.TYPE_CONSUMABLE:
		title_lbl.text = "%s" % item.short_label
		if level > 0:
			price_lbl.text = "$%d 余%d" % [price, level]
		else:
			price_lbl.text = "$%d" % price
		price_lbl.modulate = Color.WHITE if is_hovered else (COLOR_AMBER if affordable else COLOR_RED)
	elif maxed:
		title_lbl.text = item.short_label.trim_suffix("升级")
		price_lbl.text = "✓ 已满级" if item.max_level > 1 else "✓ 已拥有"
		price_lbl.modulate = COLOR_EMERALD
	elif item.item_type == Catalog.TYPE_TIERED:
		title_lbl.text = "%s Lv%d→%d" % [item.short_label.trim_suffix("升级"), level, level + 1]
		price_lbl.text = "$%d" % price
		price_lbl.modulate = Color.WHITE if is_hovered else (COLOR_AMBER if affordable else COLOR_RED)
	else:
		title_lbl.text = item.short_label
		price_lbl.text = "$%d" % price
		price_lbl.modulate = Color.WHITE if is_hovered else (COLOR_AMBER if affordable else COLOR_RED)

	# Preserve the gutter even with a long charge count or a different CJK fallback.
	_fit_caption(title_lbl, 0.022, 0.157)
	_fit_caption(price_lbl, 0.026, 0.106)
	title_lbl.modulate = Color.WHITE if is_hovered else Color("#f2e8ff")

	var accent: Color = item.accent_color
	if maxed:
		rim_mat.albedo_color = COLOR_EMERALD
		rim_mat.emission = COLOR_EMERALD
		rim_mat.emission_energy_multiplier = 1.45 if is_hovered else 0.72
	elif affordable:
		rim_mat.albedo_color = accent
		rim_mat.emission = accent
		rim_mat.emission_energy_multiplier = 1.85 if is_hovered else 0.85
	else:
		rim_mat.albedo_color = accent.darkened(0.45)
		rim_mat.emission = accent
		rim_mat.emission_energy_multiplier = 0.85 if is_hovered else 0.25


#region Procedural Interior & 3D Item Builders

func _build_vault_trim() -> void:
	var d: Detail = Detail.new()
	var bronze: StandardMaterial3D = _brass_mat
	var lining: StandardMaterial3D = _make_mat("11312d", 0.78, 0.06)
	_surfaces.apply(lining, &"slot_leather", 0.32)
	# 每个展位一块嵌皮背板，侧壁是连接顶板和搁板的带孔支架。
	for row: int in range(2):
		var y: float = -279 if row == 0 else -614
		for col: int in range(-1, 2):
			var center: Vector3 = Vector3(col * 358, y, -346)
			d.block(center, Vector3(337, 278, 13), lining, 6)
			d.rim(center + Vector3.BACK * 7, Vector2(338, 279), 7, 7, 27, bronze)
			d.rim(center + Vector3.BACK * 7, Vector2(312, 253), 2.5, 3, 19, _steel_mat)
			# 每个背板两侧的阶梯嵌条和皮面绗缝。
			for s: int in [-1, 1]:
				for j: int in range(3):
					d.block(center + Vector3(s * (132 - 9 * j), 0, 8), Vector3(3, 184 - 34 * j, 4), bronze, 1)
				for j: int in range(5):
					var x: float = -92 + 46 * j
					d.block(center + Vector3(x, 0, 6.5), Vector3(1.8, 214, 1.2), _dark_steel_mat, 0, Basis(Vector3.BACK, 0.36 * s))
			for j: int in range(-2, 3):
				d.disc(center + Vector3(j * 46, 0, 7), 3.5, 3, bronze)
			for s: int in [-1, 1]:
				for h: int in [-1, 1]:
					d.screw(center + Vector3(s * 144, h * 114, 8), 4.5, _brass_mat, _ink_mat)
		for side: int in [-1, 1]:
			for z: int in [-125, 172, 306]:
				d.block(Vector3(side * 542, y, z), Vector3(15, 298, 29), _steel_mat, 4)
				for i: int in range(-4, 5):
					d.block(Vector3(side * 534, y + i * 30, z), Vector3(3, 16, 9), _ink_mat, 1)
				for end: int in [-1, 1]:
					d.block(Vector3(side * 538, y + end * 137, z), Vector3(27, 24, 34), bronze, 4)
			var sign_y: float = -146 if row == 0 else -486
			d.block(Vector3(side * 357, sign_y + 11, 257), Vector3(250, 10, 16), bronze, 3)
			d.block(Vector3(side * 235, sign_y, 268), Vector3(17, 36, 15), bronze, 3)
			d.screw(Vector3(side * 235, sign_y, 276), 5, _brass_mat, _ink_mat)
			for j: int in range(3):
				d.block(Vector3(side * (272 - j * 6), sign_y - 5 - j * 4, 268), Vector3(57 - j * 12, 2, 5), _brass_mat)
			# 导光灯嵌在上方托架内，不给展品额外增加实时光源。
			var led: Material = _led_strip_amber if row == 0 else _led_strip_mint
			d.block(Vector3(side * 382, sign_y + 6, 261), Vector3(194, 6, 8), led, 2)
			for j: int in range(6):
				d.block(Vector3(side * (287 + 38 * j), sign_y + 6, 265), Vector3(7, 13, 12), bronze, 2)
	for side: int in [-1, 1]:
		var col_x: float = side * 511
		d.disc(Vector3(col_x, -445, 246), 12, 622, _dark_steel_mat, Basis.IDENTITY)
		for y: int in [-751, -452, -427, -149]:
			d.disc(Vector3(col_x, y, 246), 20, 19, bronze, Basis.IDENTITY)
			d.disc(Vector3(col_x, y, 246), 21, 5, _brass_mat, Basis.IDENTITY)
		for row: int in range(2):
			for j: int in range(-1, 2):
				d.block(Vector3(col_x + j * 7, -286 - row * 315, 257), Vector3(3, 237, 5), _brass_mat, 1)
	d.finish(_interior_root, "ShelfFittings")
	if _left_door_pivot == null or _right_door_pivot == null:
		return
	_build_door_hardware(_left_door_pivot, 1)
	_build_door_hardware(_right_door_pivot, -1)
	_cam_dial = Node3D.new()
	_cam_dial.name = "CamDial"
	_cam_dial.position = Vector3(0.356, 0.198, 0.014)
	_left_door_pivot.add_child(_cam_dial)
	d.ring(Vector3(0, 0, 9), 58, 42, 12, bronze)
	d.ring(Vector3(0, 0, 16), 54, 43, 5, _ink_mat)
	for j: int in range(40):
		var rot: Basis = Basis(Vector3.BACK, TAU * j / 40)
		d.block(rot.y * 49 + Vector3.BACK * 19, Vector3(2.5, 9 if j % 5 == 0 else 5, 2), _brass_mat, 0.4, rot)
	d.block(Vector3(0, 49, 21), Vector3(8, 11, 4), _brass_mat, 1)
	d.ring(Vector3(0, 0, 14), 30, 18, 9, _brass_mat)
	for j: int in range(12):
		var axis: Basis = Basis(Vector3.BACK, j * TAU / 12)
		d.block(axis.y * 30 + Vector3.BACK * 16, Vector3(6, 9, 9), bronze, 1, axis)
	d.finish(_cam_dial, "GraduatedRing")


func _build_door_hardware(pivot: Node3D, facing: int) -> void:
	var d: Detail = Detail.new()
	var bronze: StandardMaterial3D = _brass_mat
	var cx: int = facing * 298
	for sx: int in [-1, 1]:
		for sy: int in [-1, 1]:
			var corner: Vector3 = Vector3(cx + sx * 266, sy * 325, 13)
			d.block(corner - Vector3.RIGHT * sx * 36, Vector3(98, 22, 8), bronze, 3)
			d.block(corner - Vector3.UP * sy * 36, Vector3(22, 98, 8), bronze, 3)
			d.screw(corner + Vector3.BACK * 4, 7, _steel_mat, _ink_mat)
	d.rim(Vector3(cx, -99, 13), Vector2(446, 361), 9, 8, 38, _dark_steel_mat)
	d.rim(Vector3(cx, -99, 16), Vector2(422, 337), 4, 5, 29, bronze)
	# 沉头盖板、检修百叶和拉手防滑包箍。
	for j: int in range(7):
		d.block(Vector3(cx, -190 + j * 29, 15), Vector3(324, 16, 6), _ink_mat, 2)
		if facing > 0 and j in [2, 3]:
			# 有两片百叶被撬断，露出后方的防护网。
			var y: int = -186 + j * 29
			for k: int in range(-4, 5):
				d.block(Vector3(cx + 83 + k * 13, y, 19), Vector3(3, 22, 4), bronze, 1, Basis(Vector3.BACK, 0.21))
			d.block(Vector3(cx - 73, y, 22), Vector3(177, 9, 14), _steel_mat, 2, Basis(Vector3.BACK, -0.075 + j * 0.045))
		else:
			d.block(Vector3(cx, -185 + j * 29, 19), Vector3(325, 9, 12), _steel_mat, 2, Basis(Vector3.RIGHT, -0.44))
	for j: int in range(-5, 6):
		d.disc(Vector3(facing * 508, 188 + 9 * j, 50), 13, 5, _dark_steel_mat, Basis.IDENTITY)
	d.rim(Vector3(cx, 0, -32), Vector2(494, 626), 12, 9, 30, bronze)
	d.disc(Vector3(cx, 0, -38), 79, 15, _dark_steel_mat)
	d.ring(Vector3(cx, 0, -49), 72, 59, 12, bronze, Detail.FRONT)
	for y: int in [-210, 0, 210]:
		d.block(Vector3(facing * 536, y, -43), Vector3(64, 49, 31), _steel_mat, 5)
		d.ring(Vector3(facing * 565, y, -43), 19, 13, 15, bronze, Detail.ACROSS)
	if facing < 0:
		d.rim(Vector3(-356, 186, 25), Vector2(156, 184), 8, 8, 13, bronze)
		d.ring(Vector3(-356, 138, 31), 19, 12, 7, bronze)
		_lock_bypass(d)
	else:
		# 斜铆在百叶外的止裂片，固定点落在上下实心板上。
		var brace: Basis = Basis(Vector3.BACK, -0.26)
		var mid: Vector3 = Vector3(400, -98, 33)
		d.block(mid, Vector3(47, 303, 12), _steel_mat, 4, brace)
		for end: int in [-1, 1]:
			var foot: Vector3 = mid + brace.y * end * 133
			d.block(foot - Vector3.BACK * 13, Vector3(45, 34, 16), bronze, 3, brace)
			d.screw(foot + Vector3.BACK * 6, 10, bronze, _ink_mat)
	d.finish(pivot, "ArmourFittings")
	var carrier: Node3D = Node3D.new()
	carrier.name = "LockingBolts"
	carrier.scale.x = facing
	pivot.add_child(carrier)
	_bolt_carriers.append(carrier)
	d.block(Vector3(463, 0, -43), Vector3(26, 465, 18), bronze, 4)
	for y: int in [-210, 0, 210]:
		d.disc(Vector3(527, y, -43), 12, 132, _steel_mat, Detail.ACROSS)
		d.screw(Vector3(463, y, -54), 9, _brass_mat, _ink_mat, Basis(Vector3.UP, PI))
	d.finish(carrier, "ThreePointLatch")


# 焊在右门上的旁路线与保险丝盒，随同一扇门旋转，不跨过门缝。
func _lock_bypass(d: Detail) -> void:
	var red: StandardMaterial3D = _make_mat("a83230", 0.57, 0.03)
	d.block(Vector3(-176, 163, 23), Vector3(107, 127, 25), _dark_steel_mat, 6)
	d.block(Vector3(-176, 163, 37), Vector3(99, 118, 8), _steel_mat, 2)
	d.block(Vector3(-176, 153, 42), Vector3(78, 65, 6), _ink_mat, 1)
	for side: int in [-1, 1]:
		d.screw(Vector3(-176 + side * 39, 211, 42), 5, _brass_mat, _ink_mat)
		d.screw(Vector3(-176 + side * 39, 114, 42), 5, _brass_mat, _ink_mat)
		var x: int = -176 + side * 17
		d.disc(Vector3(x, 153, 49), 8, 45, _brass_mat, Basis.IDENTITY)
		for y: int in [132, 174]:
			d.block(Vector3(x, y, 50), Vector3(25, 9, 18), _steel_mat, 2)
		var y0: int = 188 + side * 20
		d.cable(PackedVector3Array([
			Vector3(-287, y0, 32), Vector3(-269, y0, 58), Vector3(-247, 167 + side * 20, 63),
			Vector3(-242, 125 + side * 11, 60), Vector3(-242, 73 - side * 11, 57),
			Vector3(-211, 45 - side * 11, 48), Vector3(x, 64, 45), Vector3(x, 106, 29)]),
			5.5, red if side == 1 else _ink_mat)
		d.ring(Vector3(-287, y0, 34), 10, 6, 10, _brass_mat)
	d.block(Vector3(-176, 201, 42), Vector3(62, 17, 4), _brass_mat, 1)
	for i: int in range(5):
		d.block(Vector3(-198 + 11 * i, 201, 45), Vector3(5, 16, 2), _ink_mat, 0.5, Basis(Vector3.BACK, -0.42))


func _build_interior_cabinet() -> void:
	_interior_root = Node3D.new()
	_interior_root.name = "VaultInterior"
	add_child(_interior_root)

	# 暗钢背板与装饰加强肋条
	_box(_interior_root, Vector3(0.0, -0.444, -0.366), Vector3(1.116, 0.672, 0.016), _dark_steel_mat, 0.002)
	for rx: float in [-0.36, 0.0, 0.36]:
		_box(_interior_root, Vector3(rx, -0.444, -0.354), Vector3(0.018, 0.654, 0.012), _steel_mat, 0.002)
	# 左右内衬钢壁 + 顶板 + 底板
	for side: int in [-1, 1]:
		_box(_interior_root, Vector3(side * 0.552, -0.444, 0.010), Vector3(0.014, 0.668, 0.742), _dark_steel_mat, 0.002)
	_box(_interior_root, Vector3(0.0, -0.114, 0.010), Vector3(1.106, 0.014, 0.742), _dark_steel_mat, 0.002)
	_box(_interior_root, Vector3(0.0, -0.774, 0.010), Vector3(1.106, 0.016, 0.742), _dark_steel_mat, 0.002)

	# 顶部暗金标牌（内壁正上方）
	_box(_interior_root, Vector3(0.0, -0.149, -0.052), Vector3(0.46, 0.058, 0.008), _ink_mat, 0.002)
	_box(_interior_root, Vector3(0.0, -0.132, -0.049), Vector3(0.464, 0.004, 0.006), _brass_mat, 0.001)
	_box(_interior_root, Vector3(0.0, -0.176, -0.049), Vector3(0.464, 0.004, 0.006), _brass_mat, 0.001)
	var header: Label3D = _make_label3d("BLACK MARKET VAULT", 0.022, COLOR_AMBER)
	header.position = Vector3(0.0, -0.154, -0.045)
	_interior_root.add_child(header)

	# 双层搁板（上层中隔板 + 下层铺垫）与黄铜前缘压条
	_box(_interior_root, Vector3(0.0, SHELF_TOP_Y - 0.011, -0.018), Vector3(1.096, 0.022, 0.650), _steel_mat, 0.004)
	_box(_interior_root, Vector3(0.0, SHELF_TOP_Y - 0.011, 0.311), Vector3(1.094, 0.012, 0.008), _brass_mat, 0.002)
	_box(_interior_root, Vector3(0.0, SHELF_TOP_Y + 0.001, -0.004), Vector3(1.060, 0.002, 0.620), _velvet_mat, 0.0)

	_box(_interior_root, Vector3(0.0, SHELF_BOTTOM_Y + 0.001, 0.018), Vector3(1.060, 0.003, 0.620), _velvet_mat, 0.0)
	_box(_interior_root, Vector3(0.0, SHELF_BOTTOM_Y - 0.008, 0.348), Vector3(1.094, 0.012, 0.008), _brass_mat, 0.002)

	# 顶部与中隔板下方微弱嵌入式 LED 灯带（关门熄灭，开门渐亮）
	_box(_interior_root, Vector3(0.0, -0.124, 0.255), Vector3(0.96, 0.007, 0.014), _led_strip_amber, 0.002)
	_box(_interior_root, Vector3(0.0, SHELF_TOP_Y - 0.025, 0.255), Vector3(0.96, 0.007, 0.014), _led_strip_mint, 0.002)

	# 双层作用域分区标识牌（分别紧贴上/下灯带下方，零遮挡零穿模）
	_upper_scope_label = _build_scope_sign(
		"UpperScopeSign",
		"UpperScopeLabel",
		Vector3(0.0, -0.146, 0.268),
		"▲ 全馆通用 · GLOBAL",
		COLOR_AMBER,
		_led_strip_amber
	)
	_lower_scope_label = _build_scope_sign(
		"LowerScopeSign",
		"LowerScopeLabel",
		Vector3(0.0, -0.486, 0.268),
		_format_game_scope_sign(GameState.active_game_id),
		COLOR_MINT,
		_led_strip_mint
	)

	# 柜内双层射灯（琥珀暖金 + 薄荷青）
	_upper_light = OmniLight3D.new()
	_upper_light.name = "VaultUpperLight"
	_upper_light.position = Vector3(-0.092, -0.176, 0.358)
	_upper_light.light_color = Color("#ffcf82")
	_upper_light.omni_range = 1.45
	_upper_light.shadow_enabled = false
	_interior_root.add_child(_upper_light)

	_lower_light = OmniLight3D.new()
	_lower_light.name = "VaultLowerLight"
	_lower_light.position = Vector3(0.087, -0.512, 0.360)
	_lower_light.light_color = Color("#acffe9")
	_lower_light.omni_range = 1.45
	_lower_light.shadow_enabled = false
	_interior_root.add_child(_lower_light)
	_set_cabinet_brightness(0.0)


func _build_scope_sign(
	sign_name: String,
	label_name: String,
	pos: Vector3,
	caption: String,
	tint: Color,
	accent_mat: StandardMaterial3D
) -> Label3D:
	var sign_root: Node3D = Node3D.new()
	sign_root.name = sign_name
	sign_root.position = pos
	_interior_root.add_child(sign_root)

	_box(sign_root, Vector3.ZERO, Vector3(0.46, 0.028, 0.008), _ink_mat, 0.002)
	_box(sign_root, Vector3(0.0, 0.014, 0.002), Vector3(0.464, 0.003, 0.006), accent_mat, 0.001)
	_box(sign_root, Vector3(0.0, -0.014, 0.002), Vector3(0.464, 0.003, 0.006), _brass_mat, 0.001)

	var lbl: Label3D = _make_label3d(caption, 0.017, tint)
	lbl.name = label_name
	lbl.position = Vector3(0.0, 0.0, 0.006)
	_fit_caption(lbl, 0.017, 0.42)
	sign_root.add_child(lbl)
	return lbl


func _format_game_scope_sign(game_id: String) -> String:
	var display_name: String = Catalog.get_game_display_name(game_id)
	var code_tag: String = game_id.replace("_", "-").to_upper() if not game_id.is_empty() else "SPECIAL"
	return "▼ %s专精 · %s" % [display_name, code_tag]


func _update_scope_signs() -> void:
	if _upper_scope_label != null:
		_upper_scope_label.text = "▲ 全馆通用 · GLOBAL"
		_fit_caption(_upper_scope_label, 0.017, 0.42)
	if _lower_scope_label != null:
		_lower_scope_label.text = _format_game_scope_sign(GameState.active_game_id)
		_fit_caption(_lower_scope_label, 0.017, 0.42)


func _build_item_pedestals() -> void:
	_slots.clear()
	var fittings: Detail = Detail.new()
	for slot_idx: int in range(Catalog.SHOP_SLOT_COUNT):
		var shelf_row: int = slot_idx / 3
		var shelf_col: int = slot_idx % 3
		var shelf_y: float = SHELF_TOP_Y if shelf_row == 0 else SHELF_BOTTOM_Y
		var slot_x: float = SLOT_XS[clampi(shelf_col, 0, SLOT_XS.size() - 1)]

		var root: Node3D = Node3D.new()
		root.name = "ShopSlot_%d" % slot_idx
		root.position = Vector3(slot_x, shelf_y, 0.0)
		_interior_root.add_child(root)

		# 展台底座与发光底环
		var rim_mat: StandardMaterial3D = _make_lit_mat(COLOR_AMBER, 0.75)
		_box(root, Vector3(0, 0.011, ITEM_Z), Vector3(0.287, 0.017, 0.209), _ink_mat, 0.006)
		_box(root, Vector3(0, 0.020, ITEM_Z), Vector3(0.284, 0.004, 0.207), rim_mat, 0.002)
		_box(root, Vector3(0, 0.027, ITEM_Z), Vector3(0.276, 0.012, 0.199), _brass_mat, 0.004)
		_box(root, Vector3(0, 0.038, ITEM_Z), Vector3(0.272, 0.014, 0.195), _velvet_mat, 0.005)

		var pad: Vector3 = Vector3(slot_x, shelf_y, ITEM_Z) * 1000
		fittings.rim(pad + Vector3.UP * 45, Vector2(268, 191), 2.5, 1.4, 12, Detail.bronze(), Detail.TOP)
		fittings.rim(pad + Vector3.UP * 41, Vector2(280, 201), 6, 8, 17, _velvet_mat, Detail.TOP)
		for end: int in [-1, 1]:
			for j: int in range(-9, 10):
				fittings.block(pad + Vector3(j * 12, 45.2, end * 88), Vector3(7, 0.7, 1.6), _brass_mat)
		for side: int in [-1, 1]:
			for end: int in [-1, 1]:
				var corner: Vector3 = pad + Vector3(side * 129, 36, end * 91)
				fittings.block(corner, Vector3(22, 21, 19), Detail.bronze(), 4)
				fittings.screw(corner + Vector3.UP * 10, 4.5, _brass_mat, _ink_mat, Detail.TOP)
			for i: int in range(5):
				fittings.block(pad + Vector3(side * (78 + i * 8), 35, 98), Vector3(4, 13, 4), _brass_mat, 1)
		# 程序化 3D 商品模型挂点（动态生成与销毁）
		var model_root: Node3D = Node3D.new()
		model_root.name = "ItemModel"
		var base_y: float = 0.045
		model_root.position = Vector3(0.0, base_y, ITEM_Z)
		root.add_child(model_root)

		# 前方倾斜黄铜价格牌（严格保留原零遮挡几何与倾角）
		var placard: Node3D = Node3D.new()
		placard.name = "PricePlacard"
		# Upper plate covers the shelf fascia. Lower plate rests on the cabinet floor.
		placard.position = Vector3(0, 0.004 if shelf_row == 0 else 0.026, PLACARD_Z)
		if shelf_row == 0:
			_box(root, Vector3(0, -0.009, 0.316), Vector3(0.288, 0.012, 0.010), _brass_mat, 0.001)
		placard.rotation.x = -0.08 if shelf_row == 0 else -0.28
		root.add_child(placard)
		_box(placard, Vector3.ZERO, Vector3(0.314, 0.048, 0.012), _brass_mat, 0.004)
		_box(placard, Vector3(0, 0, 0.006), Vector3(0.308, 0.042, 0.004), _ink_mat, 0.002)
		for side: int in [-1, 1]:
			_mesh(placard, Vector3(side * 0.146, 0, 0.008), _geo.dome(0.003, 0.002), _brass_mat).rotation.x = PI / 2

		var title_lbl: Label3D = _make_label3d("空位", 0.022, Color("#f2e8ff"))
		title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		title_lbl.position = Vector3(-0.136, 0, 0.009)
		placard.add_child(title_lbl)
		var price_lbl: Label3D = _make_label3d("---", 0.026, COLOR_AMBER)
		price_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		price_lbl.position = Vector3(0.136, 0, 0.009)
		placard.add_child(price_lbl)

		# 商品点击与悬停 Area3D
		var area: Area3D = Area3D.new()
		area.name = "SlotArea_%d" % slot_idx
		area.position = Vector3(0.0, 0.126, 0.165)
		area.collision_layer = 1
		area.collision_mask = 0
		area.input_ray_pickable = false
		var box_shape: BoxShape3D = BoxShape3D.new()
		box_shape.size = Vector3(0.314, 0.294, 0.35)
		var cs: CollisionShape3D = CollisionShape3D.new()
		cs.shape = box_shape
		area.add_child(cs)
		root.add_child(area)

		area.mouse_entered.connect(_on_slot_mouse_entered.bind(slot_idx))
		area.mouse_exited.connect(_on_slot_mouse_exited.bind(slot_idx))

		_slots.append({
			"index": slot_idx,
			"root": root,
			"model_root": model_root,
			"base_y": base_y,
			"rim_mat": rim_mat,
			"title_lbl": title_lbl,
			"price_lbl": price_lbl,
			"area": area,
			"phase": float(slot_idx) * 1.1,
			"anim_phase": float(slot_idx) * 1.1,
			"hover_blend": 0.0,
			"item_id": "",
			"bounce_tween": null,
			"enter_tween": null,
		})
	fittings.finish(_interior_root, "PlinthHardware")


func _build_door_interaction() -> void:
	_door_click_area = Area3D.new()
	_door_click_area.name = "VaultDoorClickArea"
	_door_click_area.position = Vector3(0.0, -0.448, 0.455)
	_door_click_area.collision_layer = 1
	_door_click_area.collision_mask = 0
	_door_click_area.input_ray_pickable = false

	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(1.18, 0.72, 0.09)
	var cs: CollisionShape3D = CollisionShape3D.new()
	cs.shape = shape
	_door_click_area.add_child(cs)
	add_child(_door_click_area)

	_door_click_area.mouse_entered.connect(_on_door_mouse_entered)
	_door_click_area.mouse_exited.connect(_on_door_mouse_exited)

	_door_hint_label = _make_label3d("黑市保险柜 [点击 / B]", 0.032, COLOR_AMBER)
	_door_hint_label.name = "VaultDoorHint"
	_door_hint_label.position = Vector3(0.0, -0.665, 0.456)
	_door_hint_label.visible = false
	add_child(_door_hint_label)


func _init_resources() -> void:
	var font_names: PackedStringArray = PackedStringArray([
		"Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Segoe UI", "Arial"
	])
	_font = SystemFont.new()
	_font.font_names = font_names
	_font.font_weight = 800
	_font.generate_mipmaps = true

	_steel_mat = Aged.serviced_metal(&"blue", 2.0, Color("c8c1e0"))
	_dark_steel_mat = Aged.serviced_metal(&"gunmetal", 2.2)
	_brass_mat = Aged.serviced_metal(&"brass", 2.65)
	_ink_mat = _make_mat("0d0e17", 0.78, 0.04)
	_velvet_mat = _make_mat("392039", 0.94, 0.0)
	_surfaces.apply(_velvet_mat, &"velvet_pad", 0.26)

	_led_strip_amber = _make_lit_mat(COLOR_AMBER, 0.0)
	_led_strip_mint = _make_lit_mat(COLOR_MINT, 0.0)


func _make_mat(hex: String, roughness: float, metallic: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.roughness = roughness
	mat.metallic = metallic
	return mat


func _make_lit_mat(col: Color, energy: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.28
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = energy
	return mat


func _fit_caption(label: Label3D, height: float, width: float) -> void:
	var pixels: float = _font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x
	label.pixel_size = minf(height / label.font_size, width / maxf(1.0, pixels))
	label.outline_size = 6


func _make_label3d(caption: String, height: float, tint: Color) -> Label3D:
	var lbl: Label3D = Label3D.new()
	lbl.font = _font
	lbl.font_size = 88
	lbl.pixel_size = height / float(lbl.font_size)
	lbl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	lbl.modulate = tint
	lbl.outline_size = 8
	lbl.outline_modulate = Color("#09060e")
	lbl.text = caption
	return lbl


func _mesh(parent: Node3D, pos: Vector3, shape: Mesh, mat: StandardMaterial3D) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.position = pos
	part.mesh = shape
	part.material_override = mat
	parent.add_child(part)
	return part


func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: StandardMaterial3D, bevel: float = 0.003) -> MeshInstance3D:
	return _mesh(parent, pos, _geo.box(size, bevel), mat)


#endregion

func _preview_device(model: Node3D, hover: bool, hb: float, delta: float) -> void:
	if model.get_child_count() == 0:
		return
	var prop: Node3D = model.get_child(0) as Node3D
	var t: float = _pulse_time
	var drive: float = 0.5 - 0.5 * cos(t * 3.8)
	var hb_c: float = clampf(hb, 0.0, 1.0)
	match prop.name:
		&"OpticalScanner":
			var scan_line: Node3D = prop.get_node_or_null("ScanLine") as Node3D
			if scan_line != null:
				scan_line.position.y = 102.0 + 27.0 * sin(t * lerpf(2.2, 6.2, hb_c))
			var bars: Array = prop.get_meta("spec_bars", []) as Array
			var base_hs: Array = prop.get_meta("spec_base_h", []) as Array
			for bi: int in range(bars.size()):
				var bm: MeshInstance3D = bars[bi] as MeshInstance3D
				if bm == null:
					continue
				var bh: float = float(base_hs[bi]) if bi < base_hs.size() else 20.0
				var w_val: float = 0.5 + 0.5 * sin(t * (lerpf(3.6, 8.2, hb_c) + float(bi) * 0.45) + float(bi) * 0.85)
				var target_h: float = clampf(lerpf(10.0, 22.0, hb_c) + w_val * lerpf(32.0, 34.0, hb_c), 8.0, 56.0)
				bm.scale.y = target_h / maxf(1.0, bh)
				bm.position.y = 74.0 + target_h * 0.5
				var bmat: StandardMaterial3D = bm.material_override as StandardMaterial3D
				if bmat != null:
					var peak_t: float = clampf((target_h - 26.0) / 28.0, 0.0, 1.0)
					var col_s: Color = Color("38e0b2").lerp(Color("ffd659"), peak_t * lerpf(0.45, 0.95, hb_c))
					bmat.albedo_color = col_s.darkened(0.45)
					bmat.emission = col_s
					bmat.emission_energy_multiplier = lerpf(0.30, 0.54, hb_c) + peak_t * 0.22
			var hbeam: Node3D = prop.get_node_or_null("HoverLaserBeam") as Node3D
			var hbeam_m: StandardMaterial3D = prop.get_meta("hover_beam_mat", null) as StandardMaterial3D
			var hcore_m: StandardMaterial3D = prop.get_meta("hover_core_mat", null) as StandardMaterial3D
			if hbeam != null and hbeam_m != null:
				var sweep_x: float = sin(t * 5.6) * 40.0
				hbeam.position.x = sweep_x
				var beam_col: Color = Color("4df7ff").lerp(Color("ff3b5c"), 0.5 + 0.5 * sin(t * 2.8))
				hbeam_m.albedo_color = Color(beam_col.r, beam_col.g, beam_col.b, hb_c * 0.60)
				if hcore_m != null:
					hcore_m.albedo_color = beam_col.darkened(0.32)
					hcore_m.emission = beam_col
					hcore_m.emission_energy_multiplier = hb_c * 0.88
				hbeam.visible = hb_c > 0.04
			var ant_m: StandardMaterial3D = prop.get_meta("antenna_led_mat", null) as StandardMaterial3D
			if ant_m != null:
				var blink: float = 0.5 + 0.5 * sin(t * lerpf(4.4, 12.0, hb_c))
				ant_m.emission_energy_multiplier = 0.35 + blink * lerpf(1.45, 2.85, hb_c)
			var las_m: StandardMaterial3D = prop.get_meta("laser_bar_mat", null) as StandardMaterial3D
			if las_m != null:
				las_m.emission_energy_multiplier = lerpf(0.70, 2.45, hb_c) + (0.5 + 0.5 * sin(t * 9.0)) * 0.55
		&"CashoutDiceSet":
			var pair: Node3D = prop.get_node_or_null("DicePair") as Node3D
			if pair != null:
				pair.position = Vector3.ZERO
				pair.rotation = Vector3.ZERO
				for di: int in range(pair.get_child_count()):
					var die: Node3D = pair.get_child(di) as Node3D
					if die == null:
						continue
					var rpos: Vector3 = die.get_meta("rest_pos", die.position) as Vector3
					var rrot: Vector3 = die.get_meta("rest_rot", die.rotation) as Vector3
					var phase_d: float = float(di) * 2.1
					var idle_lift: float = (2.4 + sin(t * 2.2 + phase_d) * 1.2) * (1.0 - hb_c)
					var hover_lift: float = (18.0 + float(di) * 6.0 + sin(t * 4.0 + phase_d) * 4.5) * hb_c
					die.position = rpos + Vector3(0.0, idle_lift + hover_lift, 0.0)
					var dir_s: float = 1.0 if di == 0 else -1.0
					var idle_rock: Vector3 = Vector3(
						sin(t * 1.7 + phase_d) * 0.055,
						dir_s * sin(t * 1.3 + phase_d) * 0.075,
						cos(t * 1.5 + phase_d) * 0.045
					) * (1.0 - hb_c)
					die.rotation = rrot + idle_rock + Vector3(
						sin(t * 2.6 + phase_d) * 0.55 * hb_c,
						dir_s * t * 2.4 * hb_c,
						cos(t * 2.2 + phase_d) * 0.42 * hb_c
					)
			var w_gold: float = 0.5 + 0.5 * sin(t * lerpf(3.2, 6.8, hb_c))
			var w_crim: float = 0.5 - 0.5 * sin(t * lerpf(3.2, 6.8, hb_c))
			var pg_m: StandardMaterial3D = prop.get_meta("pip_gold_mat", null) as StandardMaterial3D
			var pc_m: StandardMaterial3D = prop.get_meta("pip_crimson_mat", null) as StandardMaterial3D
			var tg_m: StandardMaterial3D = prop.get_meta("tray_glow_mat", null) as StandardMaterial3D
			var ta_m: StandardMaterial3D = prop.get_meta("tray_aura_mat", null) as StandardMaterial3D
			if pg_m != null:
				pg_m.emission_energy_multiplier = lerpf(0.65, 1.55, hb_c) + w_gold * lerpf(0.65, 1.10, hb_c)
			if pc_m != null:
				pc_m.emission_energy_multiplier = lerpf(0.75, 1.65, hb_c) + w_crim * lerpf(0.65, 1.10, hb_c)
			if tg_m != null:
				var ring_c: Color = Color("ffbe42").lerp(Color("6bffa8"), hb_c * 0.45)
				tg_m.albedo_color = ring_c
				tg_m.emission = ring_c
				tg_m.emission_energy_multiplier = lerpf(0.55, 2.25, hb_c) + w_gold * 0.55
			if ta_m != null:
				var ac: Color = Color("ffbe42").lerp(Color("6bffa8"), hb_c * 0.45)
				ta_m.albedo_color = Color(ac.r, ac.g, ac.b, lerpf(0.12, 0.56, hb_c) + w_gold * 0.12)
		&"SlotTurboMotor":
			var imp: Node3D = prop.get_node_or_null("Impeller") as Node3D
			if imp != null:
				imp.rotation.z -= delta * (14.0 if hover else 2.6)
			var needle: Node3D = prop.get_node_or_null("BoostGauge/GaugeNeedle") as Node3D
			if needle != null:
				var target_ang: float = (-1.65 + sin(t * 16.0) * 0.14) if hover else (1.15 - drive * 0.45)
				needle.rotation.z = lerpf(needle.rotation.z, target_ang, minf(1.0, delta * 9.0))
			var fin_glow: MeshInstance3D = prop.get_node_or_null("HeatFinGlow") as MeshInstance3D
			if fin_glow != null and fin_glow.material_override is StandardMaterial3D:
				(fin_glow.material_override as StandardMaterial3D).emission_energy_multiplier = (1.65 if hover else 0.32) + drive * 0.35
			var toggle: Node3D = prop.get_node_or_null("TogglePivot") as Node3D
			if toggle != null:
				toggle.rotation.z = lerpf(toggle.rotation.z, 0.42 if hover else -0.42, minf(1.0, delta * 10.0))
		&"SlotWeightedLever":
			var arm: Node3D = prop.get_node_or_null("WeightedArm") as Node3D
			var swing: float = drive * (0.58 if hover else 0.18)
			if arm != null:
				arm.rotation.z = -0.26 - swing
			var drum: Node3D = prop.get_node_or_null("DrumRotor") as Node3D
			if drum != null:
				drum.rotation.z = -swing * 1.4
			var ring: MeshInstance3D = prop.get_node_or_null("WeightedArm/GoldRing") as MeshInstance3D
			if ring != null and ring.material_override is StandardMaterial3D:
				(ring.material_override as StandardMaterial3D).emission_energy_multiplier = (1.45 if hover else 0.72) + drive * 0.55
		&"SlotMagneticBrake":
			var spindle: Node3D = prop.get_node("BrakeSpindle") as Node3D
			spindle.rotation.z += delta * (1.0 - drive) * (5.6 if hover else 2.2)
			for child: Node in prop.get_children():
				var c3: Node3D = child as Node3D
				if c3 == null:
					continue
				if c3.has_node("Caliper"):
					var sgn: float = signf(c3.position.x)
					var jaw: Node3D = c3.get_node("Caliper") as Node3D
					jaw.position.x = -sgn * (6.0 + drive * (16.0 if hover else 6.0))
					var flux: MeshInstance3D = c3.get_node_or_null("FluxRod") as MeshInstance3D
					if flux != null and flux.material_override is StandardMaterial3D:
						(flux.material_override as StandardMaterial3D).emission_energy_multiplier = (1.65 if hover else 0.75) + drive * 0.65
				if c3.has_node("ArcNeedle/ArcTip"):
					var tip: MeshInstance3D = c3.get_node("ArcNeedle/ArcTip") as MeshInstance3D
					if tip.material_override is StandardMaterial3D:
						(tip.material_override as StandardMaterial3D).emission_energy_multiplier = (2.1 if hover else 0.95) + drive * 0.85
		&"SlotHeatSensor":
			var needle: Node3D = prop.get_node("ThermalNeedle") as Node3D
			needle.rotation.z = 1.65 - drive * (3.35 if hover else 1.45)
			for i: int in range(10):
				var band: MeshInstance3D = prop.get_node_or_null("Band%d" % i) as MeshInstance3D
				if band == null:
					continue
				var base_h: float = 20.0 + float((i * 37 + 19) % 58)
				var wave: float = 0.5 + 0.5 * sin(t * (3.6 + float(i) * 0.55) + float(i) * 0.9)
				var h: float = clampf(16.0 + wave * (64.0 if hover else 42.0), 10.0, 80.0)
				band.scale.y = h / base_h
				band.position.y = 114.0 + h * 0.5
			var scan: MeshInstance3D = prop.get_node_or_null("ScanLine") as MeshInstance3D
			if scan != null:
				scan.position.y = 118.0 + (0.5 + 0.5 * sin(t * (5.5 if hover else 2.2))) * 78.0
				if scan.material_override is StandardMaterial3D:
					(scan.material_override as StandardMaterial3D).emission_energy_multiplier = 1.45 if hover else 0.32
		&"SlotLuckyOil":
			var pump: Node3D = prop.get_node("Pump") as Node3D
			pump.position.y = 270.0 - drive * (10.0 if hover else 3.0)
			var valve: Node3D = prop.get_node_or_null("Valve") as Node3D
			if valve != null:
				valve.rotation.z = drive * (1.57 if hover else 0.28)
			var fluid: Node3D = prop.get_node_or_null("Fluid") as Node3D
			if fluid != null:
				fluid.scale.y = 1.0 - drive * (0.28 if hover else 0.08)
				fluid.position.y = 97.0 + fluid.scale.y * 49.0
				var men: Node3D = prop.get_node_or_null("Meniscus") as Node3D
				if men != null:
					men.position.y = 97.0 + fluid.scale.y * 98.0
					men.rotation.z = 0.048 * sin(t * 3.8)
				var top_y: float = 97.0 + fluid.scale.y * 92.0
				for bi: int in range(4):
					var bub: Node3D = prop.get_node_or_null("Bubble%d" % bi) as Node3D
					if bub != null:
						var frac: float = fposmod(t * (0.45 if hover else 0.22) + float(bi) * 0.25, 1.0)
						bub.position.y = lerpf(103.0, maxf(106.0, top_y), frac)
			for pi: int in range(4):
				var collar: MeshInstance3D = prop.get_node_or_null("PipePulse%d" % pi) as MeshInstance3D
				if collar != null and collar.material_override is StandardMaterial3D:
					var wave_p: float = 0.5 + 0.5 * sin(t * (7.0 if hover else 3.0) - float(pi) * 1.1)
					(collar.material_override as StandardMaterial3D).emission_energy_multiplier = 0.25 + wave_p * (1.35 if hover else 0.45)



func _reset_previews() -> void:
	for slot: Dictionary in _slots:
		_reset_preview(slot)


func _reset_preview(slot: Dictionary) -> void:
	slot["hover_blend"] = 0.0
	slot["anim_phase"] = float(slot.get("phase", 0.0))
	var model: Node3D = slot["model_root"] as Node3D
	var bounce: Tween = slot.get("bounce_tween") as Tween
	if bounce != null and bounce.is_valid():
		bounce.kill()
	slot["bounce_tween"] = null
	var enter: Tween = slot.get("enter_tween") as Tween
	if enter != null and enter.is_valid():
		enter.kill()
	slot["enter_tween"] = null
	model.scale = Vector3.ONE
	model.rotation = Vector3.ZERO
	model.position = Vector3(0, float(slot["base_y"]), ITEM_Z)
	if model.get_child_count() > 0 and model.get_child(0).has_meta("shelf"):
		Props.sample_motion(model.get_child(0) as Node3D, 0.0)
