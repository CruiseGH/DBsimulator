extends Node3D
class_name LicenseRack

## 右侧墙面实体「项目执照陈列与管理架」：
## 挂载于 Room/RightShelf/LicenseRack，动态读取 GameModeRegistry.get_all_modes()，
## 以典藏胡桃木 + 拉丝黄铜多层装裱立式执照牌陈列全部项目，支持特写检视、购照解锁与一键切换激活态。

const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")
const Catalog = preload("res://scripts/core/shop_catalog.gd")

const SHELF_TOP_Y: float = 0.032
const SHELF_USABLE_HALF_W: float = 0.615
const PLAQUE_BASE_W: float = 0.250
const PLAQUE_BASE_H: float = 0.310
const PLAQUE_TILT_RAD: float = -deg_to_rad(8.0)
const PLAQUE_HOVER_TILT_RAD: float = -deg_to_rad(3.5)
const PLAQUE_Z: float = 0.018
const DEFAULT_FOUR_XS: Array[float] = [-0.45, -0.15, 0.15, 0.45]

const AMBIENT_LIGHT_ENERGY: float = 0.22
const FOCUSED_LIGHT_ENERGY: float = 0.74
const AMBIENT_HEADER_ENERGY: float = 0.44
const FOCUSED_HEADER_ENERGY: float = 1.25
const AMBIENT_LAMP_ENERGY: float = 0.75
const FOCUSED_LAMP_ENERGY: float = 1.85

const COLOR_AMBER: Color = Color("#ffbe3b")
const COLOR_AMBER_BRIGHT: Color = Color("#ffe599")
const COLOR_EMERALD: Color = Color("#6bffa3")
const COLOR_MINT: Color = Color("#55ffda")
const COLOR_RED: Color = Color("#ff4d6d")
const COLOR_MUTED: Color = Color("#9aa3bc")
const COLOR_LOCKED_NEON: Color = Color("#4a4f66")

var _geo: Geometry = Geometry.new()
var _surfaces: Surfaces = Surfaces.new()
var _font: SystemFont
var _mono_font: SystemFont

var _walnut_mat: StandardMaterial3D
var _walnut_dark_mat: StandardMaterial3D
var _steel_mat: StandardMaterial3D
var _dark_steel_mat: StandardMaterial3D
var _brass_mat: StandardMaterial3D
var _gold_mat: StandardMaterial3D
var _chrome_mat: StandardMaterial3D
var _ink_mat: StandardMaterial3D
var _velvet_mat: StandardMaterial3D
var _wax_red_mat: StandardMaterial3D
var _lock_veil_mat: StandardMaterial3D
var _glass_sheen_mat: StandardMaterial3D
var _header_accent_mat: StandardMaterial3D
var _lamp_bulb_mat: StandardMaterial3D
var _cert_fallback_tex: ImageTexture

var _plaques_root: Node3D
var _header_root: Node3D
var _light_left: OmniLight3D
var _light_right: OmniLight3D
var _light_tween: Tween

var _entry_click_area: Area3D
var _entry_hint_label: Label3D

var _is_open: bool = false
var _rack_hovered: bool = false
var _hovered_index: int = -1
var _hovered_mode_id: String = ""
var _pulse_time: float = 0.0
var _bake_vps: Array[SubViewport] = []

## 每块执照牌数据结构：
## { index, mode_id, root, frame_pivot, base_pivot_y, base_x, neon_mat, cert_mat,
##   tier_bg_mat, status_bg_mat, lock_overlay, title_lbl, tier_lbl, status_lbl,
##   tag_lbl, area, anim_tween }
var _plaques: Array[Dictionary] = []


func is_rack_open() -> bool:
	return _is_open


func get_plaque_count() -> int:
	return _plaques.size()


func get_plaque_mode_id(index: int) -> String:
	if index < 0 or index >= _plaques.size():
		return ""
	return str(_plaques[index].get("mode_id", ""))


func get_plaque_root(index: int) -> Node3D:
	if index < 0 or index >= _plaques.size():
		return null
	return _plaques[index].get("root") as Node3D


func get_hovered_mode_id() -> String:
	return _hovered_mode_id


func _ready() -> void:
	_init_resources()
	_build_rack_dressing()
	_build_plaques()
	_build_entry_interaction()

	EventBus.station_changed.connect(_on_station_changed)
	EventBus.license_rack_toggle_requested.connect(_on_license_rack_toggle_requested)
	EventBus.money_changed.connect(_on_money_changed)
	EventBus.game_mode_changed.connect(_on_game_mode_changed)
	EventBus.game_mode_unlocked.connect(_on_game_mode_unlocked)
	EventBus.game_reset.connect(_on_game_reset)

	_refresh_all_plaques()
	_sync_interaction_states()


func _exit_tree() -> void:
	_free_bakers()
	if _rack_hovered or not _hovered_mode_id.is_empty():
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _process(delta: float) -> void:
	_pulse_time += delta

	if not _is_open:
		if _rack_hovered and _entry_hint_label != null:
			var entry_wave: float = 0.5 + 0.5 * sin(_pulse_time * 5.0)
			_entry_hint_label.modulate = COLOR_AMBER.lerp(Color.WHITE, entry_wave * 0.45)

	for idx: int in range(_plaques.size()):
		var slot: Dictionary = _plaques[idx]
		var mode_id: String = str(slot.get("mode_id", ""))
		var pivot: Node3D = slot.get("frame_pivot") as Node3D
		var neon_mat: StandardMaterial3D = slot.get("neon_mat") as StandardMaterial3D
		if pivot == null or neon_mat == null:
			continue

		var is_active: bool = mode_id == GameState.active_game_mode
		var is_hovered: bool = _is_open and _hovered_index == idx

		# 当前激活运行态柔和呼吸脉冲
		if is_active:
			var breath: float = 0.5 + 0.5 * sin(_pulse_time * 3.4)
			var base_e: float = 1.85 if is_hovered else 1.45
			neon_mat.emission_energy_multiplier = base_e + breath * 0.55

		var anim_tw: Tween = slot.get("anim_tween") as Tween
		if anim_tw != null and anim_tw.is_valid():
			continue

		var base_y: float = float(slot.get("base_pivot_y", 0.014))
		var target_y: float = base_y + (0.013 if is_hovered else 0.0)
		var target_rx: float = PLAQUE_HOVER_TILT_RAD if is_hovered else PLAQUE_TILT_RAD
		var lerp_t: float = minf(1.0, delta * 12.0)
		pivot.position.y = lerpf(pivot.position.y, target_y, lerp_t)
		pivot.rotation.x = lerpf(pivot.rotation.x, target_rx, lerp_t)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.get_modifiers_mask() != 0:
		return
	if key.keycode == KEY_L:
		if GameState.current_station == "cashout" and not _is_open:
			open_rack()
			get_viewport().set_input_as_handled()
		elif GameState.current_station == "license_rack" and _is_open:
			close_rack(true)
			get_viewport().set_input_as_handled()
	elif key.keycode == KEY_ESCAPE:
		if GameState.current_station == "license_rack" and _is_open:
			close_rack(true)
			get_viewport().set_input_as_handled()


func open_rack() -> void:
	if _is_open:
		if GameState.current_station != "license_rack":
			EventBus.station_changed.emit("license_rack")
		return

	_is_open = true
	_rack_hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	_sync_modes_if_changed()
	_sync_interaction_states()
	_refresh_all_plaques()

	EventBus.license_rack_toggled.emit(true)
	EventBus.sfx_requested.emit("button_click", 1.04)
	EventBus.station_changed.emit("license_rack")
	_animate_lights(true)


func close_rack(return_to_cashout: bool = true) -> void:
	if not _is_open:
		return

	_is_open = false
	_clear_plaque_hover()
	_sync_interaction_states()

	EventBus.license_rack_toggled.emit(false)
	_animate_lights(false)

	if return_to_cashout and GameState.current_station == "license_rack":
		EventBus.sfx_requested.emit("button_click", 0.94)
		EventBus.station_changed.emit("cashout")


func rebuild_plaques() -> void:
	_clear_plaque_hover()
	_free_bakers()
	_build_plaques()
	_refresh_all_plaques()
	_sync_interaction_states()


func _sync_modes_if_changed() -> void:
	var modes: Array[GameModeConfig] = GameModeRegistry.get_all_modes()
	var changed: bool = modes.size() != _plaques.size()
	if not changed:
		for i: int in range(modes.size()):
			if modes[i].mode_id != str(_plaques[i].get("mode_id", "")):
				changed = true
				break
	if changed:
		rebuild_plaques()


func _animate_lights(focused: bool) -> void:
	if _light_tween != null and _light_tween.is_valid():
		_light_tween.kill()
	var target_light: float = FOCUSED_LIGHT_ENERGY if focused else AMBIENT_LIGHT_ENERGY
	var target_header: float = FOCUSED_HEADER_ENERGY if focused else AMBIENT_HEADER_ENERGY
	var target_lamp: float = FOCUSED_LAMP_ENERGY if focused else AMBIENT_LAMP_ENERGY
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		if _light_left != null:
			_light_left.light_energy = target_light
		if _light_right != null:
			_light_right.light_energy = target_light
		if _header_accent_mat != null:
			_header_accent_mat.emission_energy_multiplier = target_header
		if _lamp_bulb_mat != null:
			_lamp_bulb_mat.emission_energy_multiplier = target_lamp
		return

	_light_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT if focused else Tween.EASE_IN)
	var dur: float = 0.34 if focused else 0.24
	if _light_left != null:
		_light_tween.parallel().tween_property(_light_left, "light_energy", target_light, dur)
	if _light_right != null:
		_light_tween.parallel().tween_property(_light_right, "light_energy", target_light, dur)
	if _header_accent_mat != null:
		_light_tween.parallel().tween_property(_header_accent_mat, "emission_energy_multiplier", target_header, dur)
	if _lamp_bulb_mat != null:
		_light_tween.parallel().tween_property(_lamp_bulb_mat, "emission_energy_multiplier", target_lamp, dur)


func _on_station_changed(station_name: String) -> void:
	if station_name != "license_rack" and _is_open:
		close_rack(false)
	if station_name != "cashout" and _rack_hovered:
		_rack_hovered = false
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	_sync_interaction_states()


func _on_license_rack_toggle_requested(want_open: bool) -> void:
	if want_open:
		open_rack()
	else:
		close_rack(true)


func _on_money_changed(_new_amount: int, _delta: int) -> void:
	_refresh_all_plaques()


func _on_game_mode_changed(_mode_id: String) -> void:
	_sync_modes_if_changed()
	_refresh_all_plaques()


func _on_game_mode_unlocked(_mode_id: String) -> void:
	_sync_modes_if_changed()
	_refresh_all_plaques()


func _on_game_reset() -> void:
	if _light_tween != null and _light_tween.is_valid():
		_light_tween.kill()
	_is_open = false
	_rack_hovered = false
	_clear_plaque_hover()
	for slot: Dictionary in _plaques:
		var tw: Tween = slot.get("anim_tween") as Tween
		if tw != null and tw.is_valid():
			tw.kill()
		slot["anim_tween"] = null
		var pivot: Node3D = slot.get("frame_pivot") as Node3D
		if pivot != null:
			pivot.position = Vector3(0.0, float(slot.get("base_pivot_y", 0.014)), 0.004)
			pivot.rotation = Vector3(PLAQUE_TILT_RAD, 0.0, 0.0)
			pivot.scale = Vector3.ONE
	if _light_left != null:
		_light_left.light_energy = AMBIENT_LIGHT_ENERGY
	if _light_right != null:
		_light_right.light_energy = AMBIENT_LIGHT_ENERGY
	if _header_accent_mat != null:
		_header_accent_mat.emission_energy_multiplier = AMBIENT_HEADER_ENERGY
	if _lamp_bulb_mat != null:
		_lamp_bulb_mat.emission_energy_multiplier = AMBIENT_LAMP_ENERGY
	_sync_modes_if_changed()
	_refresh_all_plaques()
	_sync_interaction_states()


func _sync_interaction_states() -> void:
	var at_cashout: bool = GameState.current_station == "cashout"
	var at_rack: bool = GameState.current_station == "license_rack" and _is_open

	if _entry_click_area != null:
		_entry_click_area.input_ray_pickable = at_cashout and not _is_open
	if _entry_hint_label != null:
		_entry_hint_label.visible = at_cashout and not _is_open
		if not _rack_hovered:
			_entry_hint_label.modulate = Color(0.95, 0.78, 0.42, 0.88)

	for slot: Dictionary in _plaques:
		var area: Area3D = slot.get("area") as Area3D
		if area != null:
			area.input_ray_pickable = at_rack


func _clear_plaque_hover() -> void:
	if _hovered_index < 0 and _hovered_mode_id.is_empty():
		return
	var prev_idx: int = _hovered_index
	_hovered_index = -1
	_hovered_mode_id = ""
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if prev_idx >= 0 and prev_idx < _plaques.size():
		_refresh_plaque(prev_idx)
	EventBus.license_rack_item_hovered.emit("")


func _on_entry_mouse_entered() -> void:
	if GameState.current_station != "cashout" or _is_open:
		return
	_rack_hovered = true
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	if _entry_hint_label != null:
		_entry_hint_label.modulate = COLOR_AMBER


func _on_entry_mouse_exited() -> void:
	if not _rack_hovered:
		return
	_rack_hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if _entry_hint_label != null:
		_entry_hint_label.modulate = Color(0.95, 0.78, 0.42, 0.88)


func _on_entry_input_event(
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
	open_rack()


func _on_plaque_mouse_entered(index: int) -> void:
	if not _is_open or GameState.current_station != "license_rack":
		return
	if index < 0 or index >= _plaques.size():
		return
	var mode_id: String = str(_plaques[index].get("mode_id", ""))
	if mode_id.is_empty():
		return
	if _hovered_index == index and _hovered_mode_id == mode_id:
		return
	var prev_idx: int = _hovered_index
	_hovered_index = index
	_hovered_mode_id = mode_id
	if prev_idx >= 0 and prev_idx < _plaques.size():
		_refresh_plaque(prev_idx)
	_refresh_plaque(index)
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	EventBus.license_rack_item_hovered.emit(mode_id)


func _on_plaque_mouse_exited(index: int) -> void:
	if _hovered_index != index:
		return
	_hovered_index = -1
	_hovered_mode_id = ""
	if index >= 0 and index < _plaques.size():
		_refresh_plaque(index)
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	EventBus.license_rack_item_hovered.emit("")


func _on_plaque_input_event(
	_camera: Node,
	event: InputEvent,
	_position: Vector3,
	_normal: Vector3,
	_shape_idx: int,
	index: int
) -> void:
	if not _is_open or GameState.current_station != "license_rack":
		return
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse == null or not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	get_viewport().set_input_as_handled()
	interact_plaque(index)


## 单击执照牌核心闭环：已解锁切台 / 已激活轻弹提示 / 未解锁验资购照。
func interact_plaque(index: int) -> bool:
	if index < 0 or index >= _plaques.size():
		return false
	var mode_id: String = str(_plaques[index].get("mode_id", ""))
	var cfg: GameModeConfig = GameModeRegistry.get_mode(mode_id)
	if cfg == null:
		return false

	# 1) 当前已激活运行中
	if GameState.active_game_mode == mode_id:
		EventBus.sfx_requested.emit("button_click", 1.04)
		EventBus.toast_requested.emit("当前已处于「%s」项目" % cfg.display_name, "normal")
		_play_plaque_feedback(index, &"gentle")
		return false

	# 2) 已解锁但非当前激活 -> 触发安全热切换
	if GameState.is_game_mode_unlocked(mode_id):
		var switched: bool = GameState.request_switch_game_mode(mode_id)
		if switched:
			_play_plaque_feedback(index, &"unlock")
			_refresh_all_plaques()
			if _hovered_index == index:
				EventBus.license_rack_item_hovered.emit(mode_id)
		else:
			EventBus.sfx_requested.emit("button_click", 0.84)
			_play_plaque_feedback(index, &"reject")
		return switched

	# 3) 未解锁 -> 查执照目录验资购买
	var lic_item_id: String = cfg.contract_item_id
	var lic: Catalog.ShopItemData = (
		Catalog.get_license_item(lic_item_id) if not lic_item_id.is_empty()
		else Catalog.get_license_for_mode(mode_id)
	)
	var cost: int = lic.get_price_for_level(0) if lic != null else cfg.unlock_price
	if cost <= 0 or GameState.cash < cost:
		EventBus.sfx_requested.emit("button_click", 0.82)
		EventBus.toast_requested.emit("现金不足！解锁「%s」执照需要 $%d" % [cfg.display_name, cost], "normal")
		_play_plaque_feedback(index, &"reject")
		return false

	var purchased: bool = false
	if lic != null:
		purchased = GameState.purchase_game_mode_license(lic.item_id)
	else:
		# 兜底支持动态注册但未单独注册 ShopCatalog 执照条目的模式
		GameState.add_cash(-cost)
		GameState.total_spent += cost
		purchased = GameState.unlock_game_mode(mode_id)

	if purchased:
		EventBus.sfx_requested.emit("shop_buy", randf_range(0.98, 1.04))
		EventBus.toast_requested.emit(
			"已解锁「%s」执照 (-$%d)！再次点击即可切入或按 [Tab] 切换" % [cfg.display_name, cost],
			"jackpot"
		)
		_refresh_all_plaques()
		_play_plaque_feedback(index, &"unlock")
		if _hovered_index == index:
			EventBus.license_rack_item_hovered.emit(mode_id)
		return true

	return false


func _play_plaque_feedback(index: int, kind: StringName) -> void:
	if index < 0 or index >= _plaques.size() or not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var slot: Dictionary = _plaques[index]
	var pivot: Node3D = slot.get("frame_pivot") as Node3D
	if pivot == null:
		return
	var prev_tw: Tween = slot.get("anim_tween") as Tween
	if prev_tw != null and prev_tw.is_valid():
		prev_tw.kill()

	var base_y: float = float(slot.get("base_pivot_y", 0.014))
	var lift_y: float = base_y + (0.013 if (_is_open and _hovered_index == index) else 0.0)
	var tw: Tween = pivot.create_tween()
	if kind == &"unlock":
		tw.tween_property(pivot, "scale", Vector3(1.075, 1.075, 1.075), 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(pivot, "position:y", lift_y + 0.014, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(pivot, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(pivot, "position:y", lift_y, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	elif kind == &"gentle":
		tw.tween_property(pivot, "scale", Vector3(1.035, 1.035, 1.035), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(pivot, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_property(pivot, "position:x", -0.010, 0.045)
		tw.tween_property(pivot, "position:x", 0.010, 0.055)
		tw.tween_property(pivot, "position:x", -0.006, 0.045)
		tw.tween_property(pivot, "position:x", 0.0, 0.045)
	slot["anim_tween"] = tw


func _refresh_all_plaques() -> void:
	for idx: int in range(_plaques.size()):
		_refresh_plaque(idx)


func _refresh_plaque(index: int) -> void:
	if index < 0 or index >= _plaques.size():
		return
	var slot: Dictionary = _plaques[index]
	var mode_id: String = str(slot.get("mode_id", ""))
	var cfg: GameModeConfig = GameModeRegistry.get_mode(mode_id)
	if cfg == null:
		return

	var is_unlocked: bool = GameState.is_game_mode_unlocked(mode_id)
	var is_active: bool = GameState.active_game_mode == mode_id
	var is_hovered: bool = _is_open and _hovered_index == index
	var lic: Catalog.ShopItemData = (
		Catalog.get_license_item(cfg.contract_item_id) if not cfg.contract_item_id.is_empty()
		else Catalog.get_license_for_mode(mode_id)
	)
	var cost: int = lic.get_price_for_level(0) if lic != null else cfg.unlock_price
	var affordable: bool = (not is_unlocked) and cost > 0 and GameState.cash >= cost

	var neon_mat: StandardMaterial3D = slot.get("neon_mat") as StandardMaterial3D
	var cert_mat: StandardMaterial3D = slot.get("cert_mat") as StandardMaterial3D
	var tier_bg_mat: StandardMaterial3D = slot.get("tier_bg_mat") as StandardMaterial3D
	var status_bg_mat: StandardMaterial3D = slot.get("status_bg_mat") as StandardMaterial3D
	var lock_overlay: Node3D = slot.get("lock_overlay") as Node3D
	var title_lbl: Label3D = slot.get("title_lbl") as Label3D
	var tier_lbl: Label3D = slot.get("tier_lbl") as Label3D
	var status_lbl: Label3D = slot.get("status_lbl") as Label3D
	var tag_lbl: Label3D = slot.get("tag_lbl") as Label3D

	if lock_overlay != null:
		lock_overlay.visible = not is_unlocked

	title_lbl.text = cfg.display_name
	tier_lbl.text = cfg.stake_tier_label
	tag_lbl.text = "LICENSE #%02d" % (index + 1)

	if is_active:
		status_lbl.text = "● 当前运行"
		status_lbl.modulate = COLOR_EMERALD if not is_hovered else Color.WHITE
		title_lbl.modulate = COLOR_AMBER_BRIGHT
		tier_lbl.modulate = Color("#fff4d6")
		tag_lbl.modulate = Color("#4a2d12")

		cert_mat.albedo_color = Color(0.98, 0.96, 0.92)
		tier_bg_mat.albedo_color = cfg.neon_left_color.darkened(0.66)
		status_bg_mat.albedo_color = Color("#0b2c20")
		neon_mat.albedo_color = cfg.neon_left_color.lightened(0.15)
		neon_mat.emission = cfg.neon_left_color
		neon_mat.emission_energy_multiplier = 2.05 if is_hovered else 1.65
	elif is_unlocked:
		status_lbl.text = "✓ 已解锁 · 点击切换"
		status_lbl.modulate = Color.WHITE if is_hovered else COLOR_MINT
		title_lbl.modulate = Color.WHITE if is_hovered else Color("#f8ecce")
		tier_lbl.modulate = COLOR_AMBER_BRIGHT
		tag_lbl.modulate = Color("#4d3319")

		cert_mat.albedo_color = Color(0.92, 0.90, 0.86)
		tier_bg_mat.albedo_color = Color("#241b2e")
		status_bg_mat.albedo_color = Color("#10242a")
		neon_mat.albedo_color = cfg.neon_left_color
		neon_mat.emission = cfg.neon_left_color
		neon_mat.emission_energy_multiplier = 1.65 if is_hovered else 0.92
	else:
		status_lbl.text = "🔒 $%d" % cost
		status_lbl.modulate = Color.WHITE if is_hovered else (COLOR_AMBER if affordable else COLOR_RED)
		title_lbl.modulate = Color("#ece1c8") if is_hovered else Color("#c9bea6")
		tier_lbl.modulate = Color("#dfca9d") if is_hovered else Color("#a7987c")
		tag_lbl.modulate = Color("#4a4236")

		cert_mat.albedo_color = Color(0.68, 0.65, 0.64)
		tier_bg_mat.albedo_color = Color("#1c1a22")
		status_bg_mat.albedo_color = Color("#28151d") if not affordable else Color("#2a2011")
		var locked_tint: Color = COLOR_AMBER.darkened(0.32) if affordable else COLOR_LOCKED_NEON
		neon_mat.albedo_color = locked_tint
		neon_mat.emission = COLOR_AMBER if affordable else COLOR_LOCKED_NEON
		neon_mat.emission_energy_multiplier = 0.78 if is_hovered else (0.36 if affordable else 0.14)

	_fit_caption(title_lbl, 0.030, 0.172)
	_fit_caption(tier_lbl, 0.023, 0.146)
	_fit_caption(status_lbl, 0.019, 0.168)
	_fit_caption(tag_lbl, 0.0115, 0.150)


#region Procedural 3D Builders

func _build_rack_dressing() -> void:
	# 1) 典藏绒布展台垫 + 阶梯胡桃木/拉丝黄铜镶边与四角铆钉（严贴 y = 0.032，止于前护栏后方）
	_box(self, Vector3(0.0, SHELF_TOP_Y + 0.0014, 0.018), Vector3(1.26, 0.0028, 0.194), _velvet_mat, 0.001)
	_box(self, Vector3(0.0, SHELF_TOP_Y + 0.0026, 0.118), Vector3(1.272, 0.0044, 0.008), _brass_mat, 0.001)
	_box(self, Vector3(0.0, SHELF_TOP_Y + 0.0026, -0.082), Vector3(1.272, 0.0044, 0.008), _brass_mat, 0.001)
	for sx: int in [-1, 1]:
		_box(self, Vector3(sx * 0.632, SHELF_TOP_Y + 0.0026, 0.018), Vector3(0.008, 0.0044, 0.204), _brass_mat, 0.001)
		for sz: float in [-0.078, 0.114]:
			_mesh(self, Vector3(sx * 0.628, SHELF_TOP_Y + 0.0048, sz), _geo.dome(0.0032, 0.0020, 10, 3), _gold_mat)

	# 2) 典藏匾额式顶牌（多层倒角胡桃木/黄铜画框 + 双侧装饰吊耳 + 双盏画廊暖光射灯罩）
	_header_root = Node3D.new()
	_header_root.name = "RackHeaderSign"
	_header_root.position = Vector3(0.0, 0.436, -0.148)
	add_child(_header_root)

	# 后置挂墙钢制支耳与黄铜壁板（直连砖墙前表面 z = -0.196，悬空稳固不漂浮）
	for sx: float in [-0.34, 0.34]:
		_box(_header_root, Vector3(sx, 0.0, -0.026), Vector3(0.032, 0.052, 0.044), _dark_steel_mat, 0.003)
		_box(_header_root, Vector3(sx, 0.0, -0.046), Vector3(0.048, 0.068, 0.008), _brass_mat, 0.002)

	# 多层倒角胡桃木外匾 + 黄铜阶梯内框 + 深色丝绒铭底
	_box(_header_root, Vector3(0.0, 0.0, -0.003), Vector3(0.900, 0.078, 0.018), _walnut_mat, 0.005)
	_mesh(
		_header_root,
		Vector3(0.0, 0.0, 0.008),
		_geo.beveled_frame(Vector2(0.888, 0.070), Vector2(0.824, 0.044), 0.012, 0.005),
		_brass_mat
	)
	_box(_header_root, Vector3(0.0, 0.0, 0.006), Vector3(0.832, 0.048, 0.008), _ink_mat, 0.002)
	_box(_header_root, Vector3(0.0, 0.021, 0.011), Vector3(0.810, 0.0024, 0.003), _gold_mat, 0.0)
	_box(_header_root, Vector3(0.0, -0.021, 0.011), Vector3(0.810, 0.0028, 0.003), _header_accent_mat, 0.001)

	# 双侧装饰吊耳 + 车削黄铜圆花饰件
	for sx: int in [-1, 1]:
		var fx: float = float(sx)
		_box(_header_root, Vector3(fx * 0.464, 0.0, -0.002), Vector3(0.028, 0.048, 0.014), _brass_mat, 0.004)
		_box(_header_root, Vector3(fx * 0.476, 0.0, -0.001), Vector3(0.014, 0.032, 0.016), _gold_mat, 0.003)
		var ros: MeshInstance3D = _mesh(_header_root, Vector3(fx * 0.468, 0.0, 0.007), _geo.dome(0.0075, 0.0045, 14, 4), _gold_mat)
		ros.rotation.x = PI * 0.5
		for sy: float in [-0.026, 0.026]:
			var riv: MeshInstance3D = _mesh(_header_root, Vector3(fx * 0.432, sy, 0.014), _geo.dome(0.0036, 0.0025, 10, 4), _gold_mat)
			riv.rotation.x = PI * 0.5

	var header_lbl: Label3D = _make_label3d("GAME LICENSES · 项目执照陈列架", 0.024, COLOR_AMBER_BRIGHT)
	header_lbl.name = "RackHeaderLabel"
	header_lbl.position = Vector3(0.0, 0.001, 0.0125)
	_fit_caption(header_lbl, 0.024, 0.76)
	_header_root.add_child(header_lbl)

	# 3) 左右两盏小型画廊暖光射灯罩（直接锚固于顶牌顶部，无需背景板，自然向前微倾照亮执照牌）
	for sx: int in [-1, 1]:
		var lamp_x: float = float(sx) * 0.285
		var lamp: Node3D = Node3D.new()
		lamp.name = "GalleryPictureLamp_%s" % ("L" if sx < 0 else "R")
		lamp.position = Vector3(lamp_x, 0.475, -0.150)
		add_child(lamp)
		# 顶部黄铜鞍座夹扣（稳坐于 RackHeaderSign 上沿）
		_box(lamp, Vector3(0.0, 0.004, 0.0), Vector3(0.034, 0.008, 0.024), _brass_mat, 0.002)
		_mesh(lamp, Vector3(0.0, 0.010, 0.0), _geo.dome(0.011, 0.006, 14, 4), _gold_mat)
		# 鹅颈弯管灯臂
		var arm_path: PackedVector3Array = PackedVector3Array([
			Vector3(0.0, 0.012, 0.0),
			Vector3(0.0, 0.034, 0.018),
			Vector3(0.0, 0.040, 0.058),
			Vector3(0.0, 0.028, 0.094),
			Vector3(0.0, 0.016, 0.108),
		])
		_mesh(lamp, Vector3.ZERO, _geo.tube(arm_path, 0.0042), _brass_mat)
		# 灯罩枢轴节点 + 车削圆筒形黄铜画廊灯罩 + 内嵌暖光柔光灯管
		var hood: Node3D = Node3D.new()
		hood.position = Vector3(0.0, 0.014, 0.110)
		hood.rotation.x = 0.44
		lamp.add_child(hood)
		var shade_cyl: MeshInstance3D = _mesh(hood, Vector3.ZERO, _geo.cylinder(0.014, 0.175), _brass_mat)
		shade_cyl.rotation.z = PI * 0.5
		for ex: int in [-1, 1]:
			var ring: MeshInstance3D = _mesh(hood, Vector3(float(ex) * 0.088, 0.0, 0.0), _geo.cylinder(0.0155, 0.008), _gold_mat)
			ring.rotation.z = PI * 0.5
			var finial: MeshInstance3D = _mesh(hood, Vector3(float(ex) * 0.092, 0.0, 0.0), _geo.dome(0.009, 0.007, 12, 4), _gold_mat)
			finial.rotation.z = -float(ex) * PI * 0.5
		# 朝下发光灯条（柔和照向执照区）
		_box(hood, Vector3(0.0, -0.011, 0.003), Vector3(0.156, 0.006, 0.012), _lamp_bulb_mat, 0.002)

	# 4) 专属局域画廊补光（平时氛围低亮，特写渐亮且不洗白）
	_light_left = OmniLight3D.new()
	_light_left.name = "RackAccentLightLeft"
	_light_left.position = Vector3(-0.34, 0.44, 0.24)
	_light_left.light_color = Color("#ffe0a8")
	_light_left.light_energy = AMBIENT_LIGHT_ENERGY
	_light_left.omni_range = 1.48
	_light_left.shadow_enabled = false
	add_child(_light_left)

	_light_right = OmniLight3D.new()
	_light_right.name = "RackAccentLightRight"
	_light_right.position = Vector3(0.34, 0.44, 0.24)
	_light_right.light_color = Color("#ffe0a8")
	_light_right.light_energy = AMBIENT_LIGHT_ENERGY
	_light_right.omni_range = 1.48
	_light_right.shadow_enabled = false
	add_child(_light_right)


func _build_plaques() -> void:
	if _plaques_root != null:
		_detach_label_bases(_plaques_root)
		remove_child(_plaques_root)
		_plaques_root.free()
	_plaques.clear()

	_plaques_root = Node3D.new()
	_plaques_root.name = "PlaquesRoot"
	add_child(_plaques_root)

	var modes: Array[GameModeConfig] = GameModeRegistry.get_all_modes()
	var count: int = modes.size()
	if count <= 0:
		return

	var xs: Array[float] = _compute_plaque_xs(count)
	var scale_x: float = 1.0
	if count > 4:
		var slot_pitch: float = (SHELF_USABLE_HALF_W * 2.0) / float(count)
		scale_x = clampf((slot_pitch - 0.032) / PLAQUE_BASE_W, 0.58, 1.0)

	for idx: int in range(count):
		var cfg: GameModeConfig = modes[idx]
		var slot_x: float = xs[idx]
		var plaque_data: Dictionary = _build_single_plaque(idx, cfg, slot_x, scale_x)
		_plaques.append(plaque_data)


func _compute_plaque_xs(count: int) -> Array[float]:
	if count == 4:
		return DEFAULT_FOUR_XS.duplicate()
	var xs: Array[float] = []
	if count == 1:
		xs.append(0.0)
		return xs
	var max_span: float = minf(0.45, SHELF_USABLE_HALF_W - PLAQUE_BASE_W * 0.5)
	if count > 4:
		max_span = SHELF_USABLE_HALF_W - (SHELF_USABLE_HALF_W / float(count))
	for i: int in range(count):
		var t: float = float(i) / float(count - 1)
		xs.append(lerpf(-max_span, max_span, t))
	return xs


func _build_single_plaque(index: int, cfg: GameModeConfig, slot_x: float, scale_x: float) -> Dictionary:
	var root: Node3D = Node3D.new()
	root.name = "LicensePlaque_%d" % index
	root.position = Vector3(slot_x, SHELF_TOP_Y, PLAQUE_Z)
	root.scale = Vector3(scale_x, 1.0, 1.0)
	_plaques_root.add_child(root)

	var w: float = PLAQUE_BASE_W
	var h: float = PLAQUE_BASE_H

	# 1) 底座展示卡槽（BrassSlotBase：底面严格贴合 y_local = 0 -> y = 0.032，带前后斜坡压边、侧向铜钉与小型铭文底座饰条）
	var stand: Node3D = Node3D.new()
	stand.name = "BrassSlotBase"
	root.add_child(stand)
	# 重型暗钢底脚（底面严格 y = 0.0）
	_box(stand, Vector3(0.0, 0.004, 0.0), Vector3(w * 0.94, 0.008, 0.074), _dark_steel_mat, 0.002)
	# 拉丝黄铜阶梯展示座体
	_box(stand, Vector3(0.0, 0.011, 0.0), Vector3(w * 0.97, 0.008, 0.060), _brass_mat, 0.002)
	# 前后斜坡压边卡槽（夹持执照画框底边）
	var front_jaw: MeshInstance3D = _box(stand, Vector3(0.0, 0.020, 0.021), Vector3(w * 0.95, 0.011, 0.010), _brass_mat, 0.002)
	front_jaw.rotation.x = 0.22
	var rear_jaw: MeshInstance3D = _box(stand, Vector3(0.0, 0.023, -0.019), Vector3(w * 0.95, 0.016, 0.011), _steel_mat, 0.002)
	rear_jaw.rotation.x = -0.14
	# 正面小型铭文底座饰条 + 左右紧固黄铜钉头
	_box(stand, Vector3(0.0, 0.012, 0.031), Vector3(w * 0.56, 0.006, 0.003), _gold_mat, 0.001)
	_box(stand, Vector3(0.0, 0.012, 0.0326), Vector3(w * 0.50, 0.003, 0.0015), _ink_mat, 0.0)
	for sx: float in [-w * 0.42, w * 0.42]:
		var f_pin: MeshInstance3D = _mesh(stand, Vector3(sx, 0.019, 0.027), _geo.dome(0.0028, 0.0018, 10, 3), _gold_mat)
		f_pin.rotation.x = PI * 0.5
	# 左右侧向紧固铜旋钉（保持在 x ∈ [-w*0.505, +w*0.505] 内，绝不挤占牌间净空）
	for sx: int in [-1, 1]:
		var side_knob: MeshInstance3D = _mesh(stand, Vector3(float(sx) * (w * 0.488), 0.014, 0.002), _geo.cylinder(0.0042, 0.007), _gold_mat)
		side_knob.rotation.z = PI * 0.5

	# 2) 后仰 ~8° 典藏多层装裱执照画框主体
	var base_pivot_y: float = 0.014
	var pivot: Node3D = Node3D.new()
	pivot.name = "FramePivot"
	pivot.position = Vector3(0.0, base_pivot_y, 0.004)
	pivot.rotation.x = PLAQUE_TILT_RAD
	root.add_child(pivot)

	var cy: float = h * 0.5
	var frame_border: float = 0.0185
	var inner_w: float = w - frame_border * 2.0
	var inner_h: float = h - frame_border * 2.0

	# 层 1：深胡桃木背板 + 一体无缝斜接倒角深胡桃木外框（零拼接缺口、低高光强木纹）
	_box(pivot, Vector3(0.0, cy, -0.0055), Vector3(w - 0.004, h - 0.004, 0.010), _walnut_dark_mat, 0.002)
	_mesh(
		pivot,
		Vector3(0.0, cy, 0.0025),
		_geo.beveled_frame(Vector2(w, h), Vector2(inner_w, inner_h), 0.022, 0.0035),
		_walnut_mat
	)

	# 层 2：四角严丝合缝包边黄铜护角 + 阶梯金饰盖 + 微型铆钉（外缘精确齐平画框四边与顶底角，绝不缩进错位）
	var arm_len: float = 0.032
	var arm_w: float = 0.0115
	var wrap_d: float = 0.0155
	var ox: float = w * 0.5 + 0.0010
	for sx: int in [-1, 1]:
		for sy: int in [-1, 1]:
			var fx: float = float(sx)
			var fy: float = float(sy)
			var oy: float = (h + 0.0010) if sy > 0 else 0.0
			# 水平包角臂与竖直包角臂：外边界严格重合于 (fx * ox, oy)，紧密包覆画框外缘与正面
			var hx: float = fx * (ox - arm_len * 0.5)
			var hy: float = oy - fy * (arm_w * 0.5)
			var vx: float = fx * (ox - arm_w * 0.5)
			var vy: float = oy - fy * (arm_len * 0.5)
			_box(pivot, Vector3(hx, hy, 0.0072), Vector3(arm_len, arm_w, wrap_d), _brass_mat, 0.0012)
			_box(pivot, Vector3(vx, vy, 0.0072), Vector3(arm_w, arm_len, wrap_d), _brass_mat, 0.0012)
			# 上层阶梯倒角金饰角盖（同心收束于正面）
			var step_len: float = 0.017
			var step_w: float = 0.0065
			var s_ox: float = ox - 0.0035
			var s_oy: float = oy - fy * 0.0035
			_box(pivot, Vector3(fx * (s_ox - step_len * 0.5), s_oy - fy * (step_w * 0.5), 0.0154), Vector3(step_len, step_w, 0.0022), _gold_mat, 0.0008)
			_box(pivot, Vector3(fx * (s_ox - step_w * 0.5), s_oy - fy * (step_len * 0.5), 0.0154), Vector3(step_w, step_len, 0.0022), _gold_mat, 0.0008)
			# 三枚微型铆钉（精准居中于角顶及两臂末端）
			var rivet_pts: Array[Vector2] = [
				Vector2(fx * (ox - arm_w * 0.5), oy - fy * (arm_w * 0.5)),
				Vector2(fx * (ox - arm_len + 0.0055), oy - fy * (arm_w * 0.5)),
				Vector2(fx * (ox - arm_w * 0.5), oy - fy * (arm_len - 0.0055)),
			]
			for rp: Vector2 in rivet_pts:
				var stud: MeshInstance3D = _mesh(
					pivot,
					Vector3(rp.x, rp.y, 0.0165),
					_geo.dome(0.0019, 0.0014, 10, 3),
					_chrome_mat
				)
				stud.rotation.x = PI * 0.5

	# 层 3：拉丝黄铜内压线（阶梯内收，框住暗凹霓虹光槽）
	_mesh(
		pivot,
		Vector3(0.0, cy, 0.0108),
		_geo.beveled_frame(Vector2(inner_w + 0.005, inner_h + 0.005), Vector2(inner_w - 0.005, inner_h - 0.005), 0.0055, 0.002),
		_brass_mat
	)

	# 层 4：暗凹嵌入式霓虹状态光槽（深黑槽底 + 内嵌发光灯带，随解锁/激活态动态变色与呼吸）
	var neon_mat: StandardMaterial3D = _make_lit_mat(cfg.neon_left_color, 0.5)
	var groove_w: float = inner_w - 0.005
	var groove_h: float = inner_h - 0.005
	_mesh(
		pivot,
		Vector3(0.0, cy, 0.0076),
		_geo.beveled_frame(Vector2(groove_w, groove_h), Vector2(groove_w - 0.012, groove_h - 0.012), 0.0045, 0.001),
		_ink_mat
	)
	var neon_t: float = 0.0042
	var neon_w: float = groove_w - 0.003
	var neon_h: float = groove_h - 0.003
	_box(pivot, Vector3(0.0, cy + (neon_h - neon_t) * 0.5, 0.0092), Vector3(neon_w, neon_t, 0.0036), neon_mat, 0.001)
	_box(pivot, Vector3(0.0, cy - (neon_h - neon_t) * 0.5, 0.0092), Vector3(neon_w, neon_t, 0.0036), neon_mat, 0.001)
	_box(pivot, Vector3(-(neon_w - neon_t) * 0.5, cy, 0.0092), Vector3(neon_t, neon_h - neon_t * 2.0, 0.0036), neon_mat, 0.001)
	_box(pivot, Vector3((neon_w - neon_t) * 0.5, cy, 0.0092), Vector3(neon_t, neon_h - neon_t * 2.0, 0.0036), neon_mat, 0.001)

	# 层 5：深色绒布垫衬 + 细金内边线
	var mat_w: float = groove_w - 0.010
	var mat_h: float = groove_h - 0.010
	_box(pivot, Vector3(0.0, cy, 0.0046), Vector3(mat_w, mat_h, 0.003), _velvet_mat, 0.001)
	var cert_w: float = mat_w - 0.010
	var cert_h: float = mat_h - 0.010
	_mesh(
		pivot,
		Vector3(0.0, cy, 0.0066),
		_geo.beveled_frame(Vector2(cert_w + 0.005, cert_h + 0.005), Vector2(cert_w - 0.001, cert_h - 0.001), 0.0024, 0.0008),
		_gold_mat
	)

	# 层 6：实体官方经营许可证底图（一次性 SubViewport 烘焙后释放，headless 下自动回退程序化羊皮纸材质）
	var cert_mat: StandardMaterial3D = StandardMaterial3D.new()
	cert_mat.albedo_color = Color(0.95, 0.93, 0.89)
	cert_mat.albedo_texture = _cert_fallback_tex
	cert_mat.roughness = 0.88
	cert_mat.metallic = 0.0
	cert_mat.metallic_specular = 0.08
	cert_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mesh(pivot, Vector3(0.0, cy, 0.0064), _geo.quad(Vector2(cert_w, cert_h)), cert_mat)
	_bake_certificate_plate(index, cfg, cert_mat)

	# 立体微型火漆封章浮雕（位于证书右中下偏角，拉出真实压印立体感）
	var seal_pos: Vector3 = Vector3(0.064, 0.112, 0.0072)
	var wax_rim: MeshInstance3D = _mesh(pivot, seal_pos, _geo.cylinder(0.0115, 0.0022), _wax_red_mat)
	wax_rim.rotation.x = PI * 0.5
	var wax_boss: MeshInstance3D = _mesh(pivot, seal_pos + Vector3(0.0, 0.0, 0.0010), _geo.dome(0.0088, 0.0022, 14, 4), _wax_red_mat)
	wax_boss.rotation.x = PI * 0.5
	var wax_gold: MeshInstance3D = _mesh(pivot, seal_pos + Vector3(0.0, 0.0, 0.0026), _geo.cylinder(0.0056, 0.0008), _gold_mat)
	wax_gold.rotation.x = PI * 0.5

	# 中部起步注额徽标底板（深色凹嵌压条确保文字高对比锐利）
	var tier_bg_mat: StandardMaterial3D = _make_mat("241b2e", 0.72, 0.10)
	_box(pivot, Vector3(0.0, 0.164, 0.0072), Vector3(0.156, 0.040, 0.0024), tier_bg_mat, 0.0015)
	_box(pivot, Vector3(0.0, 0.184, 0.0082), Vector3(0.158, 0.0020, 0.0016), _gold_mat, 0.0)
	_box(pivot, Vector3(0.0, 0.144, 0.0082), Vector3(0.158, 0.0020, 0.0016), _gold_mat, 0.0)

	# 底部状态/价格铭条底板
	var status_bg_mat: StandardMaterial3D = _make_mat("10242a", 0.76, 0.08)
	_box(pivot, Vector3(0.0, 0.065, 0.0074), Vector3(0.168, 0.039, 0.0024), status_bg_mat, 0.0015)
	_box(pivot, Vector3(0.0, 0.085, 0.0084), Vector3(0.170, 0.0020, 0.0016), _brass_mat, 0.0)

	# 3D 证书动态文字排版（严格保持锐利清晰、高对比、零重叠）
	var tag_lbl: Label3D = _make_label3d("LICENSE #%02d" % (index + 1), 0.0115, Color("#4a2d12"), true)
	tag_lbl.outline_size = 2
	tag_lbl.outline_modulate = Color("#efe2c2")
	tag_lbl.position = Vector3(0.0, 0.256, 0.0088)
	pivot.add_child(tag_lbl)

	var title_lbl: Label3D = _make_label3d(cfg.display_name, 0.030, COLOR_AMBER_BRIGHT)
	title_lbl.position = Vector3(0.0, 0.217, 0.0094)
	pivot.add_child(title_lbl)

	var tier_lbl: Label3D = _make_label3d(cfg.stake_tier_label, 0.023, COLOR_AMBER_BRIGHT)
	tier_lbl.position = Vector3(0.0, 0.164, 0.0096)
	pivot.add_child(tier_lbl)

	var status_lbl: Label3D = _make_label3d("", 0.019, COLOR_MINT)
	status_lbl.position = Vector3(0.0, 0.065, 0.0098)
	pivot.add_child(status_lbl)

	# 层 7：装裱透明护镜玻璃（带细腻斜向反光纹，拉出真实装裱层次）
	var glass_pane: MeshInstance3D = _mesh(pivot, Vector3(0.0, cy, 0.0120), _geo.quad(Vector2(mat_w - 0.002, mat_h - 0.002)), _glass_sheen_mat)
	glass_pane.name = "FramingGlass"
	glass_pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 层 8：未解锁态立体精致锁封（严格保留 FramePivot/LockOverlay 路径与显隐逻辑）
	var lock_overlay: Node3D = Node3D.new()
	lock_overlay.name = "LockOverlay"
	pivot.add_child(lock_overlay)

	var veil: MeshInstance3D = _mesh(lock_overlay, Vector3(0.0, cy, 0.0126), _geo.quad(Vector2(mat_w - 0.002, mat_h - 0.002)), _lock_veil_mat)
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 交叉官方金属封存黄铜锁带（锚定于内框左右两侧，带两端铆钉）
	for strap_ang: float in [-0.21, 0.21]:
		var strap: MeshInstance3D = _box(lock_overlay, Vector3(0.0, 0.114, 0.0138), Vector3(inner_w - 0.004, 0.0085, 0.0024), _brass_mat, 0.001)
		strap.rotation.z = strap_ang
		var strap_line: MeshInstance3D = _box(lock_overlay, Vector3(0.0, 0.114, 0.0151), Vector3(inner_w - 0.012, 0.0026, 0.0008), _gold_mat, 0.0)
		strap_line.rotation.z = strap_ang
	for sx: int in [-1, 1]:
		for dy: float in [-0.020, 0.020]:
			var anchor: MeshInstance3D = _mesh(lock_overlay, Vector3(float(sx) * (inner_w * 0.5 - 0.006), 0.114 + dy, 0.0156), _geo.dome(0.0028, 0.0018, 10, 3), _gold_mat)
			anchor.rotation.x = PI * 0.5

	# 雕刻质感黄铜机械挂锁（圆弧 U 型镀铬锁梁 + 倒角锁体 + 锁芯孔）
	var padlock: Node3D = Node3D.new()
	padlock.name = "MetalPadlock"
	padlock.position = Vector3(0.0, 0.114, 0.0172)
	lock_overlay.add_child(padlock)

	# 真圆弧 U 型镀铬锁梁（_geo.tube 平滑扫掠）
	var shackle_pts: PackedVector3Array = PackedVector3Array()
	shackle_pts.append(Vector3(-0.0095, 0.007, 0.0))
	shackle_pts.append(Vector3(-0.0095, 0.0155, 0.0))
	for s_i: int in range(11):
		var ang: float = PI - PI * float(s_i) / 10.0
		shackle_pts.append(Vector3(cos(ang) * 0.0095, 0.0155 + sin(ang) * 0.0105, 0.0))
	shackle_pts.append(Vector3(0.0095, 0.007, 0.0))
	_mesh(padlock, Vector3.ZERO, _geo.tube(shackle_pts, 0.0025), _chrome_mat)
	# 锁梁入口双黄铜护套
	for sx: float in [-0.0095, 0.0095]:
		_mesh(padlock, Vector3(sx, 0.0095, 0.0), _geo.cylinder(0.0038, 0.0035), _gold_mat)

	# 倒角黄铜机械锁体 + 阶梯装饰面板 + 侧面防滑沟槽 + 四角微型铆钉
	_box(padlock, Vector3(0.0, -0.0035, 0.0), Vector3(0.032, 0.025, 0.0105), _brass_mat, 0.0032)
	_box(padlock, Vector3(0.0, -0.0035, 0.0044), Vector3(0.026, 0.019, 0.0032), _gold_mat, 0.0018)
	_box(padlock, Vector3(0.0, -0.0035, 0.0056), Vector3(0.022, 0.015, 0.0020), _dark_steel_mat, 0.001)
	for sy: float in [-0.0085, -0.0035, 0.0015]:
		_box(padlock, Vector3(0.0, sy, 0.0), Vector3(0.0332, 0.0018, 0.0082), _gold_mat, 0.0005)
	for rx: float in [-0.0125, 0.0125]:
		for ry: float in [-0.0120, 0.0050]:
			var lriv: MeshInstance3D = _mesh(padlock, Vector3(rx, ry, 0.0062), _geo.dome(0.0015, 0.0010, 8, 3), _chrome_mat)
			lriv.rotation.x = PI * 0.5
	# 雕刻黄铜锁芯座圈 + 暗孔钥匙口
	var esc: MeshInstance3D = _mesh(padlock, Vector3(0.0, -0.0035, 0.0068), _geo.cylinder(0.0052, 0.0016), _gold_mat)
	esc.rotation.x = PI * 0.5
	var keyhole_top: MeshInstance3D = _mesh(padlock, Vector3(0.0, -0.0020, 0.0076), _geo.cylinder(0.0022, 0.0016), _ink_mat)
	keyhole_top.rotation.x = PI * 0.5
	_box(padlock, Vector3(0.0, -0.0056, 0.0076), Vector3(0.0020, 0.0055, 0.0016), _ink_mat, 0.0)

	# 3) 单块执照牌独立悬停与点击 Area3D
	var area: Area3D = Area3D.new()
	area.name = "PlaqueArea_%d" % index
	area.position = Vector3(0.0, base_pivot_y + cy, 0.002)
	area.collision_layer = 1
	area.collision_mask = 0
	area.input_ray_pickable = false
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(w + 0.008, h + 0.016, 0.085)
	var cs: CollisionShape3D = CollisionShape3D.new()
	cs.shape = shape
	area.add_child(cs)
	root.add_child(area)

	area.mouse_entered.connect(_on_plaque_mouse_entered.bind(index))
	area.mouse_exited.connect(_on_plaque_mouse_exited.bind(index))
	area.input_event.connect(_on_plaque_input_event.bind(index))

	return {
		"index": index,
		"mode_id": cfg.mode_id,
		"root": root,
		"frame_pivot": pivot,
		"base_pivot_y": base_pivot_y,
		"base_x": slot_x,
		"neon_mat": neon_mat,
		"cert_mat": cert_mat,
		"tier_bg_mat": tier_bg_mat,
		"status_bg_mat": status_bg_mat,
		"lock_overlay": lock_overlay,
		"title_lbl": title_lbl,
		"tier_lbl": tier_lbl,
		"status_lbl": status_lbl,
		"tag_lbl": tag_lbl,
		"area": area,
		"anim_tween": null,
	}


func _build_entry_interaction() -> void:
	_entry_click_area = Area3D.new()
	_entry_click_area.name = "RackEntryClickArea"
	_entry_click_area.position = Vector3(0.0, 0.225, 0.025)
	_entry_click_area.collision_layer = 1
	_entry_click_area.collision_mask = 0
	_entry_click_area.input_ray_pickable = false

	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(1.34, 0.48, 0.28)
	var cs: CollisionShape3D = CollisionShape3D.new()
	cs.shape = shape
	_entry_click_area.add_child(cs)
	add_child(_entry_click_area)

	_entry_click_area.mouse_entered.connect(_on_entry_mouse_entered)
	_entry_click_area.mouse_exited.connect(_on_entry_mouse_exited)
	_entry_click_area.input_event.connect(_on_entry_input_event)

	_entry_hint_label = _make_label3d("项目执照架 [点击 / L]", 0.030, COLOR_AMBER)
	_entry_hint_label.name = "RackEntryHint"
	_entry_hint_label.position = Vector3(0.0, 0.002, 0.214)
	_entry_hint_label.visible = false
	add_child(_entry_hint_label)


func _init_resources() -> void:
	var font_names: PackedStringArray = PackedStringArray([
		"Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Segoe UI", "Arial"
	])
	_font = SystemFont.new()
	_font.font_names = font_names
	_font.font_weight = 800

	_mono_font = SystemFont.new()
	_mono_font.font_names = PackedStringArray(["Consolas", "Bahnschrift", "Segoe UI", "Arial"])
	_mono_font.font_weight = 800

	# 温润沉稳的深胡桃木（低高光、强木纹）
	_walnut_mat = _make_mat("3e2115", 0.62, 0.03)
	_walnut_mat.metallic_specular = 0.24
	_walnut_dark_mat = _make_mat("2b160d", 0.58, 0.04)
	_walnut_dark_mat.metallic_specular = 0.22
	_steel_mat = _make_mat("3c4156", 0.36, 0.52)
	_dark_steel_mat = _make_mat("1a1d28", 0.52, 0.38)
	_brass_mat = _make_mat("ca8f40", 0.30, 0.72)
	_gold_mat = _make_mat("e6b454", 0.24, 0.80)
	_chrome_mat = _make_mat("c8d0e2", 0.16, 0.90)
	_ink_mat = _make_mat("0d0e17", 0.82, 0.04)
	_velvet_mat = _make_mat("24101c", 0.96, 0.0)
	_velvet_mat.metallic_specular = 0.08
	_wax_red_mat = _make_mat("7e1121", 0.44, 0.02)
	_wax_red_mat.metallic_specular = 0.36

	_surfaces.apply(_walnut_mat, &"walnut", 0.26)
	_surfaces.apply(_walnut_dark_mat, &"walnut", 0.22)
	_surfaces.apply(_steel_mat, &"brushed", 0.11)
	_surfaces.apply(_dark_steel_mat, &"powder", 0.12)
	_surfaces.apply(_brass_mat, &"brushed", 0.10)
	_surfaces.apply(_gold_mat, &"brushed", 0.08)
	_surfaces.apply(_chrome_mat, &"chrome", 0.06)
	_surfaces.apply(_velvet_mat, &"polymer", 0.14)

	_lock_veil_mat = StandardMaterial3D.new()
	_lock_veil_mat.albedo_color = Color(0.04, 0.03, 0.06, 0.28)
	_lock_veil_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_lock_veil_mat.roughness = 0.85
	_lock_veil_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	_glass_sheen_mat = StandardMaterial3D.new()
	_glass_sheen_mat.albedo_texture = _surfaces.acrylic_sheen(Vector2i(192, 256), 0.15, 0.11)
	_glass_sheen_mat.albedo_color = Color(0.95, 0.96, 1.0, 0.85)
	_glass_sheen_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass_sheen_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glass_sheen_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_glass_sheen_mat.render_priority = 2

	_header_accent_mat = _make_lit_mat(COLOR_AMBER, AMBIENT_HEADER_ENERGY)
	_lamp_bulb_mat = _make_lit_mat(Color("#ffe2a4"), AMBIENT_LAMP_ENERGY)
	_cert_fallback_tex = _create_cert_fallback_texture()


func _create_cert_fallback_texture() -> ImageTexture:
	var img: Image = Image.create(64, 96, false, Image.FORMAT_RGB8)
	img.fill(Color("#cbb58c"))
	img.fill_rect(Rect2i(3, 3, 58, 90), Color("#7a5828"))
	img.fill_rect(Rect2i(5, 5, 54, 86), Color("#d4c097"))
	img.fill_rect(Rect2i(7, 22, 50, 14), Color("#1e1624"))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _bake_certificate_plate(index: int, cfg: GameModeConfig, target_mat: StandardMaterial3D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var plate: Control = _LicenseCertPlate.new(index, cfg, _mono_font)
	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(512, 672)
	vp.transparent_bg = false
	vp.disable_3d = true
	vp.gui_disable_input = true
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	plate.position = Vector2.ZERO
	plate.size = Vector2(vp.size)
	vp.add_child(plate)
	add_child(vp)
	_bake_vps.append(vp)
	_finalize_cert_bake(vp, target_mat)


func _finalize_cert_bake(vp: SubViewport, target_mat: StandardMaterial3D) -> void:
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
			target_mat.albedo_texture = ImageTexture.create_from_image(img)
	_bake_vps.erase(vp)
	vp.queue_free()


func _free_bakers() -> void:
	for vp: SubViewport in _bake_vps:
		if is_instance_valid(vp):
			vp.queue_free()
	_bake_vps.clear()


func _make_mat(hex: String, roughness: float, metallic: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.roughness = roughness
	mat.metallic = metallic
	return mat


func _make_lit_mat(col: Color, energy: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.26
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = energy
	return mat


func _fit_caption(label: Label3D, height: float, width: float) -> void:
	var f: Font = label.font if label.font != null else _font
	var pixels: float = f.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x
	label.pixel_size = minf(height / float(label.font_size), width / maxf(1.0, pixels))
	label.outline_size = 4


func _make_label3d(caption: String, height: float, tint: Color, use_mono: bool = false) -> Label3D:
	var lbl: Label3D = Label3D.new()
	lbl.font = _mono_font if use_mono else _font
	lbl.font_size = 56
	lbl.pixel_size = height / 56.0
	lbl.modulate = tint
	lbl.outline_size = 7
	lbl.outline_modulate = Color("#08050d")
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


## 一次性烘焙官方经营许可证底图（羊皮纸质感 + 古典扭索花边 + 四角纹饰 + 顶部徽章 + 标题深底匾带 + 签名虚线与烫金/火漆封章）。
class _LicenseCertPlate extends Control:
	var _index: int
	var _accent_col: Color
	var _mono_font: Font

	func _init(idx: int, cfg: GameModeConfig, mono: Font) -> void:
		_index = idx
		_accent_col = cfg.neon_left_color if cfg != null else Color("#d89950")
		_mono_font = mono

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var cx: float = w * 0.5
		var cy: float = h * 0.5

		# 1) 羊皮纸复古温润底纸 + 边缘自然做旧暗角 + 纤维纹理
		draw_rect(Rect2(0.0, 0.0, w, h), Color("#c6ae82"), true)
		for ring: int in range(14, 0, -1):
			var t: float = float(ring) / 14.0
			var rx: float = w * 0.62 * t
			var ry: float = h * 0.62 * t
			var col: Color = Color("#bfa577").lerp(Color("#dfd0ae"), pow(1.0 - t, 1.35))
			var pts: PackedVector2Array = PackedVector2Array()
			for s: int in range(40):
				var a: float = TAU * float(s) / 40.0
				pts.append(Vector2(cx + cos(a) * rx, cy + sin(a) * ry))
			draw_colored_polygon(pts, col)

		# 极细水平纸张纤维纹与中央防伪水印徽章
		for y_i: int in range(0, int(h), 5):
			var alpha: float = 0.032 if (y_i % 10 == 0) else 0.018
			draw_line(Vector2(0.0, float(y_i)), Vector2(w, float(y_i)), Color(0.45, 0.34, 0.18, alpha), 1.0)
		_draw_watermark_rosette(Vector2(cx, h * 0.50), 132.0)

		# 2) 古典防伪扭索花边（Guilloché Border）
		var ink_brown: Color = Color("#4c3217")
		var gold_line: Color = Color("#a8782b")
		var gold_hi: Color = Color("#d8ab4e")
		draw_rect(Rect2(12.0, 12.0, w - 24.0, h - 24.0), ink_brown, false, 4.0)
		draw_rect(Rect2(20.0, 20.0, w - 40.0, h - 40.0), gold_line, false, 2.2)
		draw_rect(Rect2(36.0, 36.0, w - 72.0, h - 72.0), ink_brown, false, 2.0)
		draw_rect(Rect2(42.0, 42.0, w - 84.0, h - 84.0), Color(gold_line, 0.65), false, 1.2)

		_draw_guilloche_band_h(28.0, 40.0, w - 40.0, 5.5, 22, gold_line, ink_brown)
		_draw_guilloche_band_h(h - 28.0, 40.0, w - 40.0, 5.5, 22, gold_line, ink_brown)
		_draw_guilloche_band_v(28.0, 40.0, h - 40.0, 5.5, 30, gold_line, ink_brown)
		_draw_guilloche_band_v(w - 28.0, 40.0, h - 40.0, 5.5, 30, gold_line, ink_brown)

		# 3) 四角古典纹饰角花
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var ox: float = 28.0 if sx < 0.0 else w - 28.0
				var oy: float = 28.0 if sy < 0.0 else h - 28.0
				draw_circle(Vector2(ox, oy), 14.0, Color("#cbb387"))
				draw_arc(Vector2(ox, oy), 13.5, 0.0, TAU, 24, ink_brown, 2.2, true)
				draw_arc(Vector2(ox, oy), 9.0, 0.0, TAU, 20, gold_line, 1.8, true)
				draw_circle(Vector2(ox, oy), 4.2, ink_brown)
				# 扇形内展角纹
				for ray_i: int in range(5):
					var ang: float = lerpf(0.10, PI * 0.44, float(ray_i) / 4.0)
					var dir: Vector2 = Vector2(-sx * cos(ang), -sy * sin(ang))
					var r_len: float = 34.0 if (ray_i % 2 == 0) else 25.0
					draw_line(Vector2(ox, oy) + dir * 13.5, Vector2(ox, oy) + dir * (13.5 + r_len), gold_line, 1.6, true)

		# 4) 顶部官方徽章与编号抬头区域
		_draw_top_crest(Vector2(cx, 94.0), gold_line, gold_hi, ink_brown)
		draw_line(Vector2(76.0, 114.0), Vector2(w - 76.0, 114.0), ink_brown, 1.6)

		# 5) 标题深色典藏丝绒匾带（精确居中对齐 3D title_lbl y = 0.217 -> py = 165）
		var title_rect: Rect2 = Rect2(56.0, 124.0, w - 112.0, 84.0)
		draw_rect(title_rect, Color("#1a1420"), true)
		draw_rect(title_rect, gold_hi, false, 3.0)
		draw_rect(Rect2(title_rect.position + Vector2(6.0, 6.0), title_rect.size - Vector2(12.0, 12.0)), Color(_accent_col, 0.52), false, 1.5)
		for side: float in [-1.0, 1.0]:
			var dx: float = title_rect.position.x + 18.0 if side < 0.0 else title_rect.end.x - 18.0
			var dy: float = title_rect.position.y + title_rect.size.y * 0.5
			draw_colored_polygon(PackedVector2Array([
				Vector2(dx, dy - 7.0), Vector2(dx + 7.0, dy),
				Vector2(dx, dy + 7.0), Vector2(dx - 7.0, dy)
			]), gold_hi)

		# 6) 中部证书微印纹路（位于注额徽标上方及下方，营造公文质感）
		draw_string(_mono_font, Vector2(0.0, 232.0), "STATE GAMING COMMISSION · OFFICIAL PERMIT", HORIZONTAL_ALIGNMENT_CENTER, w, 15, Color("#563b1c"))
		draw_line(Vector2(74.0, 392.0), Vector2(w - 74.0, 392.0), Color(ink_brown, 0.45), 1.4)

		# 7) 底部签名虚线 + 左侧烫金钢印（Gold Emboss Seal） + 右侧火漆印底环（精确同心对齐 3D 浮雕）
		var sig_y: float = 458.0
		var sx_pos: float = 154.0
		while sx_pos < 358.0:
			draw_line(Vector2(sx_pos, sig_y), Vector2(minf(358.0, sx_pos + 7.0), sig_y), Color("#463018"), 2.0)
			sx_pos += 12.0
		# 手写风授权签字曲线
		var sig_pts: PackedVector2Array = PackedVector2Array()
		for st: int in range(38):
			var t: float = float(st) / 37.0
			var px: float = lerpf(168.0, 336.0, t) + sin(t * 24.0) * 4.0
			var py: float = sig_y - 12.0 - sin(t * 17.0) * 10.0 * exp(-pow((t - 0.25) * 3.0, 2.0)) - sin(t * 36.0) * 4.5
			sig_pts.append(Vector2(px, py))
		draw_polyline(sig_pts, Color("#291a0e"), 2.2, true)
		draw_string(_mono_font, Vector2(0.0, 478.0), "REGISTRAR NO. %04d-GC" % (1040 + _index * 117), HORIZONTAL_ALIGNMENT_CENTER, w, 13, Color("#573c1f"))

		# 左侧烫金钢印（锯齿边缘 + 双金环 + 五角星徽）
		_draw_gold_emboss_seal(Vector2(82.0, 454.0), 32.0)
		# 右侧火漆印底托与绸带燕尾（精确对齐 3D 立体红色火漆章 x = 0.064 -> px = 434, y = 0.112 -> py = 454）
		_draw_wax_ribbon_underlay(Vector2(w - 78.0, 454.0))

		# 8) 四边柔和内暗角（模拟装裱画框深度投影）
		for v: int in range(10):
			var frac: float = 1.0 - float(v) / 10.0
			var pad: float = float(v) * 2.2
			draw_rect(Rect2(pad, pad, w - pad * 2.0, h - pad * 2.0), Color(0.14, 0.08, 0.03, pow(frac, 2.0) * 0.28), false, 2.6)

	func _draw_watermark_rosette(center: Vector2, radius: float) -> void:
		var wm_col: Color = Color(0.55, 0.40, 0.20, 0.11)
		for k: int in range(12):
			var a: float = TAU * float(k) / 12.0
			var p: Vector2 = center + Vector2(cos(a), sin(a)) * (radius * 0.36)
			draw_arc(p, radius * 0.56, 0.0, TAU, 28, wm_col, 1.4, true)
		draw_arc(center, radius * 0.92, 0.0, TAU, 36, wm_col, 1.8, true)

	func _draw_guilloche_band_h(y: float, x0: float, x1: float, amp: float, waves: int, col_a: Color, col_b: Color) -> void:
		var pts_a: PackedVector2Array = PackedVector2Array()
		var pts_b: PackedVector2Array = PackedVector2Array()
		var steps: int = waves * 6
		for i: int in range(steps + 1):
			var t: float = float(i) / float(steps)
			var x: float = lerpf(x0, x1, t)
			var ph: float = t * TAU * float(waves)
			pts_a.append(Vector2(x, y + sin(ph) * amp))
			pts_b.append(Vector2(x, y - sin(ph) * amp))
		draw_polyline(pts_a, col_a, 1.6, true)
		draw_polyline(pts_b, Color(col_b, 0.72), 1.4, true)

	func _draw_guilloche_band_v(x: float, y0: float, y1: float, amp: float, waves: int, col_a: Color, col_b: Color) -> void:
		var pts_a: PackedVector2Array = PackedVector2Array()
		var pts_b: PackedVector2Array = PackedVector2Array()
		var steps: int = waves * 6
		for i: int in range(steps + 1):
			var t: float = float(i) / float(steps)
			var y: float = lerpf(y0, y1, t)
			var ph: float = t * TAU * float(waves)
			pts_a.append(Vector2(x + sin(ph) * amp, y))
			pts_b.append(Vector2(x - sin(ph) * amp, y))
		draw_polyline(pts_a, col_a, 1.6, true)
		draw_polyline(pts_b, Color(col_b, 0.72), 1.4, true)

	func _draw_top_crest(center: Vector2, gold_line: Color, gold_hi: Color, ink: Color) -> void:
		# 盾牌形官方徽章 + 两侧月桂翼线
		for side: float in [-1.0, 1.0]:
			for r: int in range(3):
				var y_off: float = float(r - 1) * 7.0
				var lx: float = 72.0 - absf(float(r - 1)) * 18.0
				draw_line(center + Vector2(side * 26.0, y_off), center + Vector2(side * (26.0 + lx), y_off), gold_line, 2.0, true)
		var shield: PackedVector2Array = PackedVector2Array([
			center + Vector2(-17.0, -16.0),
			center + Vector2(17.0, -16.0),
			center + Vector2(15.0, 4.0),
			center + Vector2(0.0, 18.0),
			center + Vector2(-15.0, 4.0),
		])
		draw_colored_polygon(shield, ink)
		draw_polyline(shield + PackedVector2Array([shield[0]]), gold_hi, 2.4, true)
		draw_circle(center + Vector2(0.0, -1.0), 6.0, gold_hi)
		draw_circle(center + Vector2(0.0, -1.0), 3.2, _accent_col)

	func _draw_gold_emboss_seal(center: Vector2, radius: float) -> void:
		var pts: PackedVector2Array = PackedVector2Array()
		var teeth: int = 32
		for i: int in range(teeth):
			var a: float = TAU * float(i) / float(teeth)
			var r: float = radius if (i % 2 == 0) else radius * 0.87
			pts.append(center + Vector2(cos(a) * r, sin(a) * r))
		draw_colored_polygon(pts, Color("#c99438"))
		draw_arc(center, radius * 0.72, 0.0, TAU, 28, Color("#f7dc8d"), 2.2, true)
		draw_arc(center, radius * 0.58, 0.0, TAU, 24, Color("#6e4b16"), 1.6, true)
		var star: PackedVector2Array = PackedVector2Array()
		for i: int in range(10):
			var a: float = -PI * 0.5 + TAU * float(i) / 10.0
			var r: float = radius * 0.44 if (i % 2 == 0) else radius * 0.20
			star.append(center + Vector2(cos(a) * r, sin(a) * r))
		draw_colored_polygon(star, Color("#f7dc8d"))

	func _draw_wax_ribbon_underlay(center: Vector2) -> void:
		# 双燕尾丝带（从火漆下垂）
		for side: float in [-1.0, 1.0]:
			var rib: PackedVector2Array = PackedVector2Array([
				center + Vector2(side * 4.0, 6.0),
				center + Vector2(side * 20.0, 6.0),
				center + Vector2(side * 26.0, 56.0),
				center + Vector2(side * 15.0, 44.0),
				center + Vector2(side * 6.0, 56.0),
			])
			draw_colored_polygon(rib, Color("#8a1524"))
			draw_polyline(rib, Color("#dfb052"), 1.6, true)
		draw_circle(center, 27.0, Color("#6b0e1b"))
		draw_arc(center, 21.0, 0.0, TAU, 24, Color("#d49c3d"), 1.8, true)
