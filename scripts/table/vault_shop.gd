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
var _door_click_area: Area3D
var _door_hint_label: Label3D

var _is_open: bool = false
var _door_hovered: bool = false
var _hovered_item_id: String = ""
var _pulse_time: float = 0.0

## item_id -> Dictionary { root, model_root, base_y, rim_mat, title_lbl, price_lbl, area, accent, hover_tween }
var _pedestals: Dictionary = {}


func bind_door_pivots(left_pivot: Node3D, right_pivot: Node3D) -> void:
	_left_door_pivot = left_pivot
	_right_door_pivot = right_pivot


func is_vault_open() -> bool:
	return _is_open


func _ready() -> void:
	_init_resources()
	_build_interior_cabinet()
	_build_item_pedestals()
	_build_door_interaction()

	EventBus.station_changed.connect(_on_station_changed)
	EventBus.vault_shop_toggle_requested.connect(_on_vault_shop_toggle_requested)
	EventBus.money_changed.connect(_on_money_changed)
	EventBus.upgrade_state_changed.connect(_on_upgrade_state_changed)
	EventBus.game_reset.connect(_on_game_reset)

	_sync_interaction_states()
	_refresh_all_pedestals()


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
	for item_id: String in _pedestals:
		var slot: Dictionary = _pedestals[item_id] as Dictionary
		var model_root: Node3D = slot["model_root"] as Node3D
		if model_root == null:
			continue
		var base_y: float = float(slot["base_y"])
		var is_hovered: bool = item_id == _hovered_item_id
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


func _on_vault_shop_toggle_requested(want_open: bool) -> void:
	if want_open:
		open_vault()
	else:
		close_vault(true)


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

	for item_id: String in _pedestals:
		var slot: Dictionary = _pedestals[item_id] as Dictionary
		var area: Area3D = slot["area"] as Area3D
		if area != null:
			area.input_ray_pickable = at_vault


func _clear_item_hover() -> void:
	if _hovered_item_id.is_empty():
		return
	var prev_id: String = _hovered_item_id
	_hovered_item_id = ""
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	_refresh_pedestal(prev_id)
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


func _on_item_mouse_entered(item_id: String) -> void:
	if not _is_open or GameState.current_station != "vault_shop":
		return
	if _hovered_item_id == item_id:
		return
	var prev_id: String = _hovered_item_id
	_hovered_item_id = item_id
	if not prev_id.is_empty():
		_refresh_pedestal(prev_id)
	_refresh_pedestal(item_id)
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	EventBus.shop_item_hovered.emit(item_id)


func _on_item_mouse_exited(item_id: String) -> void:
	if _hovered_item_id != item_id:
		return
	_hovered_item_id = ""
	_refresh_pedestal(item_id)
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	EventBus.shop_item_hovered.emit("")


func _on_item_input_event(
	_camera: Node,
	event: InputEvent,
	_position: Vector3,
	_normal: Vector3,
	_shape_idx: int,
	item_id: String
) -> void:
	if not _is_open or GameState.current_station != "vault_shop":
		return
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse == null or not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	get_viewport().set_input_as_handled()
	_attempt_purchase(item_id)


func _attempt_purchase(item_id: String) -> void:
	var item: Catalog.ShopItemData = Catalog.get_item(item_id)
	if item == null:
		return
	if GameState.is_shop_item_maxed(item_id):
		EventBus.sfx_requested.emit("button_click", 0.85)
		EventBus.toast_requested.emit("「%s」已达到最高等级" % item.display_name, "normal")
		_play_pedestal_nudge(item_id, false)
		return

	var cost: int = GameState.get_shop_item_price(item_id)
	if GameState.cash < cost:
		EventBus.sfx_requested.emit("button_click", 0.82)
		EventBus.toast_requested.emit("现金不足！购买「%s」需要 $%d" % [item.display_name, cost], "normal")
		_play_pedestal_nudge(item_id, false)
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
		_play_pedestal_nudge(item_id, true)
		_refresh_all_pedestals()
		if _hovered_item_id == item_id:
			EventBus.shop_item_hovered.emit(item_id)


func _play_pedestal_nudge(item_id: String, success: bool) -> void:
	if not _pedestals.has(item_id):
		return
	var slot: Dictionary = _pedestals[item_id] as Dictionary
	var model_root: Node3D = slot["model_root"] as Node3D
	if model_root == null:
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


func _refresh_all_pedestals() -> void:
	for item_id: String in _pedestals:
		_refresh_pedestal(item_id)


func _refresh_pedestal(item_id: String) -> void:
	if not _pedestals.has(item_id):
		return
	var item: Catalog.ShopItemData = Catalog.get_item(item_id)
	if item == null:
		return
	var slot: Dictionary = _pedestals[item_id] as Dictionary
	var rim_mat: StandardMaterial3D = slot["rim_mat"] as StandardMaterial3D
	var title_lbl: Label3D = slot["title_lbl"] as Label3D
	var price_lbl: Label3D = slot["price_lbl"] as Label3D
	var is_hovered: bool = _is_open and _hovered_item_id == item_id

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


func _build_item_pedestals() -> void:
	var props: Props = Props.new()
	var items: Array[Catalog.ShopItemData] = Catalog.get_all_items()
	for i: int in range(items.size()):
		var item: Catalog.ShopItemData = items[i]
		var shelf_y: float = SHELF_TOP_Y if item.shelf_row == 0 else SHELF_BOTTOM_Y
		var slot_x: float = SLOT_XS[clampi(item.shelf_slot, 0, SLOT_XS.size() - 1)]

		var root: Node3D = Node3D.new()
		root.name = "ShopSlot_%s" % item.item_id
		root.position = Vector3(slot_x, shelf_y, 0.0)
		_interior_root.add_child(root)

		# 展台底座与发光底环
		var rim_mat: StandardMaterial3D = _make_lit_mat(item.accent_color, 0.75)
		_box(root, Vector3(0, 0.011, ITEM_Z), Vector3(0.287, 0.017, 0.209), _ink_mat, 0.006)
		_box(root, Vector3(0, 0.020, ITEM_Z), Vector3(0.284, 0.004, 0.207), rim_mat, 0.002)
		_box(root, Vector3(0, 0.027, ITEM_Z), Vector3(0.276, 0.012, 0.199), _brass_mat, 0.004)
		_box(root, Vector3(0, 0.038, ITEM_Z), Vector3(0.272, 0.014, 0.195), _velvet_mat, 0.005)

		# 程序化 3D 商品模型挂点
		var model_root: Node3D = Node3D.new()
		model_root.name = "ItemModel"
		var base_y: float = 0.045
		model_root.position = Vector3(0.0, base_y, ITEM_Z)
		root.add_child(model_root)
		props.build_display(model_root, item.mesh_type)

		# 前方倾斜黄铜价格牌
		var placard: Node3D = Node3D.new()
		placard.name = "PricePlacard"
		# Upper plate covers the shelf fascia. Lower plate rests on the cabinet floor.
		placard.position = Vector3(0, 0.004 if item.shelf_row == 0 else 0.026, PLACARD_Z)
		if item.shelf_row == 0:
			_box(root, Vector3(0, -0.009, 0.316), Vector3(0.288, 0.012, 0.010), _brass_mat, 0.001)
		placard.rotation.x = -0.08 if item.shelf_row == 0 else -0.28
		root.add_child(placard)
		_box(placard, Vector3.ZERO, Vector3(0.314, 0.048, 0.012), _brass_mat, 0.004)
		_box(placard, Vector3(0, 0, 0.006), Vector3(0.308, 0.042, 0.004), _ink_mat, 0.002)
		for side: int in [-1, 1]:
			_mesh(placard, Vector3(side * 0.146, 0, 0.008), _geo.dome(0.003, 0.002), _brass_mat).rotation.x = PI / 2

		var title_lbl: Label3D = _make_label3d(item.short_label, 0.022, Color("#f2e8ff"))
		title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		title_lbl.position = Vector3(-0.136, 0, 0.009)
		placard.add_child(title_lbl)
		var price_lbl: Label3D = _make_label3d("$0", 0.026, COLOR_AMBER)
		price_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		price_lbl.position = Vector3(0.136, 0, 0.009)
		placard.add_child(price_lbl)

		# 商品点击与悬停 Area3D
		var area: Area3D = Area3D.new()
		area.name = "ItemArea_%s" % item.item_id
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

		area.mouse_entered.connect(_on_item_mouse_entered.bind(item.item_id))
		area.mouse_exited.connect(_on_item_mouse_exited.bind(item.item_id))
		area.input_event.connect(_on_item_input_event.bind(item.item_id))

		_pedestals[item.item_id] = {
			"root": root,
			"model_root": model_root,
			"base_y": base_y,
			"rim_mat": rim_mat,
			"title_lbl": title_lbl,
			"price_lbl": price_lbl,
			"area": area,
			"phase": float(i) * 1.1,
		}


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


#endregion
