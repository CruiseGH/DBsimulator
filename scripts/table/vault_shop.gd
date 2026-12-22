extends Node3D
class_name VaultShop

## 兑奖台下方双门装甲保险柜黑市商店：
## 管理双门开合动画、柜内双层货架与照明、6 款程序化 3D 黑市道具展台、悬停高亮与点击购买。

const Props = preload("res://scripts/scene/shop_prop_builder.gd")
const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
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
var _font: SystemFont

var _left_door_pivot: Node3D
var _right_door_pivot: Node3D
var _door_tween: Tween
var _light_tween: Tween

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
	_build_item_pedestals()
	_build_door_interaction()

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
		var phase: float = float(slot["phase"])
		var bob: float = sin(_pulse_time * (4.2 if is_hovered else 1.8) + phase) * (0.0045 if is_hovered else 0.0014)
		var lift: float = 0.012 if is_hovered else 0.0
		model_root.position.y = lerpf(model_root.position.y, base_y + lift + bob, minf(1.0, delta * 12.0))
		if is_hovered:
			model_root.rotation.y = sin(_pulse_time * 2.2) * 0.16
		else:
			model_root.rotation.y = lerpf(model_root.rotation.y, 0.0, minf(1.0, delta * 8.0))


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.get_modifiers_mask() != 0:
		return
	if key.keycode == KEY_B:
		if GameState.current_station == "cashout" and not _is_open:
			open_vault()
			get_viewport().set_input_as_handled()
		elif GameState.current_station == "vault_shop" and _is_open:
			close_vault(true)
			get_viewport().set_input_as_handled()
	elif key.keycode == KEY_ESCAPE:
		if GameState.current_station == "vault_shop" and _is_open:
			close_vault(true)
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

	_is_open = true
	_door_hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	_sync_interaction_states()
	_refresh_all_pedestals()

	EventBus.vault_shop_toggled.emit(true)
	EventBus.sfx_requested.emit("vault_unlock", 1.0)
	EventBus.station_changed.emit("vault_shop")

	_animate_doors(true)
	_animate_lights(true)


func close_vault(return_to_cashout: bool = true) -> void:
	if not _is_open:
		return

	_is_open = false
	_clear_item_hover()
	_sync_interaction_states()

	EventBus.vault_shop_toggled.emit(false)
	EventBus.sfx_requested.emit("vault_close", 1.0)

	_animate_doors(false)
	_animate_lights(false)

	if return_to_cashout and GameState.current_station == "vault_shop":
		EventBus.station_changed.emit("cashout")


func _animate_doors(opening: bool) -> void:
	if _door_tween != null and _door_tween.is_valid():
		_door_tween.kill()
	if _left_door_pivot == null or _right_door_pivot == null:
		return

	var target_left: float = -DOOR_OPEN_ANGLE_RAD if opening else 0.0
	var target_right: float = DOOR_OPEN_ANGLE_RAD if opening else 0.0

	_door_tween = create_tween()
	if opening:
		_door_tween.tween_interval(DOOR_OPEN_DELAY)
		_door_tween.tween_callback(func() -> void:
			EventBus.sfx_requested.emit("vault_open", 1.0)
		)
		_door_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_door_tween.tween_property(_left_door_pivot, "rotation:y", target_left, DOOR_OPEN_DURATION)
		_door_tween.parallel().tween_property(_right_door_pivot, "rotation:y", target_right, DOOR_OPEN_DURATION)
	else:
		_door_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_door_tween.tween_property(_left_door_pivot, "rotation:y", target_left, DOOR_CLOSE_DURATION)
		_door_tween.parallel().tween_property(_right_door_pivot, "rotation:y", target_right, DOOR_CLOSE_DURATION)


func _animate_lights(opening: bool) -> void:
	if _light_tween != null and _light_tween.is_valid():
		_light_tween.kill()
	if _upper_light == null or _lower_light == null:
		return

	if opening:
		_upper_light.visible = true
		_lower_light.visible = true
		_light_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_light_tween.tween_interval(0.10)
		_light_tween.tween_property(_upper_light, "light_energy", 1.19, 0.36)
		_light_tween.parallel().tween_property(_lower_light, "light_energy", 0.96, 0.36)
		_light_tween.parallel().tween_property(_led_strip_amber, "emission_energy_multiplier", 1.55, 0.36)
		_light_tween.parallel().tween_property(_led_strip_mint, "emission_energy_multiplier", 1.40, 0.36)
	else:
		_light_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_light_tween.tween_property(_upper_light, "light_energy", 0.0, 0.24)
		_light_tween.parallel().tween_property(_lower_light, "light_energy", 0.0, 0.24)
		_light_tween.parallel().tween_property(_led_strip_amber, "emission_energy_multiplier", 0.0, 0.24)
		_light_tween.parallel().tween_property(_led_strip_mint, "emission_energy_multiplier", 0.0, 0.24)
		_light_tween.tween_callback(func() -> void:
			if not _is_open:
				_upper_light.visible = false
				_lower_light.visible = false
		)


func _on_station_changed(station_name: String) -> void:
	if station_name != "vault_shop" and _is_open:
		close_vault(false)
	_sync_interaction_states()


func _on_active_game_changed(_game_id: String) -> void:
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


func _on_upgrade_state_changed(_item_id: String, _value: int) -> void:
	_refresh_all_pedestals()


func _on_game_reset() -> void:
	if _door_tween != null and _door_tween.is_valid():
		_door_tween.kill()
	if _light_tween != null and _light_tween.is_valid():
		_light_tween.kill()
	_is_open = false
	_door_hovered = false
	_clear_item_hover()
	if _left_door_pivot != null:
		_left_door_pivot.rotation.y = 0.0
	if _right_door_pivot != null:
		_right_door_pivot.rotation.y = 0.0
	if _upper_light != null:
		_upper_light.light_energy = 0.0
		_upper_light.visible = false
	if _lower_light != null:
		_lower_light.light_energy = 0.0
		_lower_light.visible = false
	if _led_strip_amber != null:
		_led_strip_amber.emission_energy_multiplier = 0.0
	if _led_strip_mint != null:
		_led_strip_mint.emission_energy_multiplier = 0.0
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


func _on_door_input_event(
	_camera: Node,
	event: InputEvent,
	_position: Vector3,
	_normal: Vector3,
	_shape_idx: int
) -> void:
	if GameState.current_station != "cashout" or _is_open:
		return
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse == null or not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	get_viewport().set_input_as_handled()
	open_vault()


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


func _on_slot_input_event(
	_camera: Node,
	event: InputEvent,
	_position: Vector3,
	_normal: Vector3,
	_shape_idx: int,
	slot_index: int
) -> void:
	if not _is_open or GameState.current_station != "vault_shop":
		return
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse == null or not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	if slot_index < 0 or slot_index >= _slots.size():
		return
	var item_id: String = str(_slots[slot_index].get("item_id", ""))
	if item_id.is_empty():
		return
	get_viewport().set_input_as_handled()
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
	var prev_tw: Tween = slot.get("bounce_tween") as Tween
	if prev_tw != null and prev_tw.is_valid():
		prev_tw.kill()
	var tw: Tween = model_root.create_tween()
	if success:
		tw.tween_property(model_root, "scale", Vector3.ONE * 1.055, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(model_root, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_property(model_root, "scale", Vector3(1.06, 0.92, 1.06), 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(model_root, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	slot["bounce_tween"] = tw


func _apply_slots(slots: Array[String], animate: bool) -> void:
	for slot_idx: int in range(_slots.size()):
		var slot: Dictionary = _slots[slot_idx]
		var new_item_id: String = slots[slot_idx] if slot_idx < slots.size() else ""
		var item: Catalog.ShopItemData = Catalog.get_item(new_item_id) if not new_item_id.is_empty() else null
		if item == null:
			new_item_id = ""
		slot["item_id"] = new_item_id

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
		for child: Node in model_root.get_children():
			_detach_label_bases(child)
			model_root.remove_child(child)
			child.free()

		model_root.position = Vector3(0.0, base_y, ITEM_Z)
		model_root.rotation = Vector3.ZERO
		model_root.scale = Vector3.ONE

		if item != null:
			_props.build_display(model_root, item.mesh_type)
			model_root.visible = true
			if animate:
				model_root.scale = Vector3.ONE * 0.01
				model_root.position.y = base_y - 0.018
				var delay: float = float(slot_idx) * 0.026
				var enter_tw: Tween = model_root.create_tween()
				if delay > 0.0:
					enter_tw.tween_interval(delay)
				enter_tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				enter_tw.tween_property(model_root, "scale", Vector3.ONE, 0.22)
				enter_tw.parallel().tween_property(model_root, "position:y", base_y, 0.22)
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
		title_lbl.text = item.short_label
		price_lbl.text = "✓ 已满级" if item.max_level > 1 else "✓ 已拥有"
		price_lbl.modulate = COLOR_EMERALD
	elif item.item_type == Catalog.TYPE_TIERED:
		title_lbl.text = "%s Lv%d" % [item.short_label, level]
		price_lbl.text = "升级 $%d" % price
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
	_upper_light.light_energy = 0.0
	_upper_light.omni_range = 1.45
	_upper_light.shadow_enabled = false
	_upper_light.visible = false
	_interior_root.add_child(_upper_light)

	_lower_light = OmniLight3D.new()
	_lower_light.name = "VaultLowerLight"
	_lower_light.position = Vector3(0.087, -0.512, 0.360)
	_lower_light.light_color = Color("#acffe9")
	_lower_light.light_energy = 0.0
	_lower_light.omni_range = 1.45
	_lower_light.shadow_enabled = false
	_lower_light.visible = false
	_interior_root.add_child(_lower_light)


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
		area.input_event.connect(_on_slot_input_event.bind(slot_idx))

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
			"item_id": "",
			"bounce_tween": null,
			"enter_tween": null,
		})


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
	_door_click_area.input_event.connect(_on_door_input_event)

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

	_steel_mat = _make_mat("3f4358", 0.38, 0.48)
	_dark_steel_mat = _make_mat("1c1e2a", 0.56, 0.32)
	_brass_mat = _make_mat("d6984d", 0.32, 0.62)
	_ink_mat = _make_mat("0d0e17", 0.78, 0.04)
	_velvet_mat = _make_mat("392039", 0.94, 0.0)
	_surfaces.apply(_steel_mat, &"brushed", 0.11)
	_surfaces.apply(_dark_steel_mat, &"powder", 0.12)
	_surfaces.apply(_brass_mat, &"brushed", 0.09)
	_surfaces.apply(_velvet_mat, &"polymer", 0.18)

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
	label.outline_size = 3


func _make_label3d(caption: String, height: float, tint: Color) -> Label3D:
	var lbl: Label3D = Label3D.new()
	lbl.font = _font
	lbl.font_size = 52
	lbl.pixel_size = height / 52.0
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


func _detach_label_bases(node: Node) -> void:
	if node is Label3D:
		(node as Label3D).set_base(RID())
	for child: Node in node.get_children():
		_detach_label_bases(child)


#endregion
