extends Node3D
class_name LicenseRack

## 右侧墙面实体「项目执照陈列与管理架」：
## 挂载于 Room/RightShelf/LicenseRack，动态读取 GameModeRegistry.get_all_modes()，
## 以胡桃木倒角装裱立式执照牌陈列全部项目，支持特写检视、购照解锁与一键切换激活态。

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

const AMBIENT_LIGHT_ENERGY: float = 0.20
const FOCUSED_LIGHT_ENERGY: float = 0.72
const AMBIENT_HEADER_ENERGY: float = 0.42
const FOCUSED_HEADER_ENERGY: float = 1.25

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
var _steel_mat: StandardMaterial3D
var _dark_steel_mat: StandardMaterial3D
var _brass_mat: StandardMaterial3D
var _chrome_mat: StandardMaterial3D
var _ink_mat: StandardMaterial3D
var _velvet_mat: StandardMaterial3D
var _lock_veil_mat: StandardMaterial3D
var _header_accent_mat: StandardMaterial3D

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
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		if _light_left != null:
			_light_left.light_energy = target_light
		if _light_right != null:
			_light_right.light_energy = target_light
		if _header_accent_mat != null:
			_header_accent_mat.emission_energy_multiplier = target_header
		return

	_light_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT if focused else Tween.EASE_IN)
	var dur: float = 0.34 if focused else 0.24
	if _light_left != null:
		_light_tween.parallel().tween_property(_light_left, "light_energy", target_light, dur)
	if _light_right != null:
		_light_tween.parallel().tween_property(_light_right, "light_energy", target_light, dur)
	if _header_accent_mat != null:
		_light_tween.parallel().tween_property(_header_accent_mat, "emission_energy_multiplier", target_header, dur)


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
		tier_lbl.modulate = Color("#fff2cc")
		tag_lbl.modulate = cfg.neon_right_color.lightened(0.25)

		cert_mat.albedo_color = Color("#241b30")
		tier_bg_mat.albedo_color = cfg.neon_left_color.darkened(0.62)
		status_bg_mat.albedo_color = Color("#0c2e22")
		neon_mat.albedo_color = cfg.neon_left_color.lightened(0.15)
		neon_mat.emission = cfg.neon_left_color
		neon_mat.emission_energy_multiplier = 2.05 if is_hovered else 1.65
	elif is_unlocked:
		status_lbl.text = "✓ 已解锁 · 点击切换"
		status_lbl.modulate = Color.WHITE if is_hovered else COLOR_MINT
		title_lbl.modulate = Color.WHITE if is_hovered else Color("#f4e8ff")
		tier_lbl.modulate = COLOR_AMBER_BRIGHT
		tag_lbl.modulate = Color("#d8b982")

		cert_mat.albedo_color = Color("#1e1a28")
		tier_bg_mat.albedo_color = Color("#2b2136")
		status_bg_mat.albedo_color = Color("#11262b")
		neon_mat.albedo_color = cfg.neon_left_color
		neon_mat.emission = cfg.neon_left_color
		neon_mat.emission_energy_multiplier = 1.65 if is_hovered else 0.92
	else:
		status_lbl.text = "🔒 $%d" % cost
		status_lbl.modulate = Color.WHITE if is_hovered else (COLOR_AMBER if affordable else COLOR_RED)
		title_lbl.modulate = Color("#e0d6eb") if is_hovered else Color("#b6adc4")
		tier_lbl.modulate = Color("#d8c49a") if is_hovered else Color("#9c90a8")
		tag_lbl.modulate = Color("#7d788f")

		cert_mat.albedo_color = Color("#14131c")
		tier_bg_mat.albedo_color = Color("#1d1c26")
		status_bg_mat.albedo_color = Color("#27161e") if not affordable else Color("#282012")
		var locked_tint: Color = COLOR_AMBER.darkened(0.32) if affordable else COLOR_LOCKED_NEON
		neon_mat.albedo_color = locked_tint
		neon_mat.emission = COLOR_AMBER if affordable else COLOR_LOCKED_NEON
		neon_mat.emission_energy_multiplier = 0.78 if is_hovered else (0.36 if affordable else 0.14)

	_fit_caption(title_lbl, 0.032, 0.178)
	_fit_caption(tier_lbl, 0.024, 0.150)
	_fit_caption(status_lbl, 0.020, 0.172)
	_fit_caption(tag_lbl, 0.012, 0.160)


#region Procedural 3D Builders

func _build_rack_dressing() -> void:
	# 1) 架面天鹅绒陈列衬垫 + 前后黄铜收边（贴合 y = 0.032，不超出护栏 z = 0.172）
	_box(self, Vector3(0.0, SHELF_TOP_Y + 0.0015, 0.015), Vector3(1.24, 0.003, 0.160), _velvet_mat, 0.001)
	_box(self, Vector3(0.0, SHELF_TOP_Y + 0.0025, 0.096), Vector3(1.244, 0.004, 0.006), _brass_mat, 0.001)
	_box(self, Vector3(0.0, SHELF_TOP_Y + 0.0025, -0.066), Vector3(1.244, 0.004, 0.006), _brass_mat, 0.001)

	# 2) 架体上方暗金标题横牌（y = 0.425，距执照牌顶 0.356 留足净空，距霓虹檐口留足净空）
	_header_root = Node3D.new()
	_header_root.name = "RackHeaderSign"
	_header_root.position = Vector3(0.0, 0.425, -0.150)
	add_child(_header_root)

	# 后置挂墙钢支耳（连接至背墙前，严格 z >= -0.192）
	for sx: float in [-0.30, 0.30]:
		_box(_header_root, Vector3(sx, 0.0, -0.022), Vector3(0.026, 0.044, 0.032), _dark_steel_mat, 0.003)

	_box(_header_root, Vector3.ZERO, Vector3(0.84, 0.058, 0.016), _ink_mat, 0.004)
	_box(_header_root, Vector3(0.0, 0.030, 0.003), Vector3(0.848, 0.005, 0.016), _brass_mat, 0.001)
	_box(_header_root, Vector3(0.0, -0.030, 0.003), Vector3(0.848, 0.005, 0.016), _brass_mat, 0.001)
	_box(_header_root, Vector3(0.0, -0.024, 0.009), Vector3(0.790, 0.003, 0.004), _header_accent_mat, 0.001)
	for sx: float in [-0.402, 0.402]:
		for sy: float in [-0.017, 0.017]:
			var riv: MeshInstance3D = _mesh(_header_root, Vector3(sx, sy, 0.009), _geo.dome(0.004, 0.003, 12, 4), _brass_mat)
			riv.rotation.x = PI * 0.5

	var header_lbl: Label3D = _make_label3d("GAME LICENSES · 项目执照陈列架", 0.024, COLOR_AMBER_BRIGHT)
	header_lbl.name = "RackHeaderLabel"
	header_lbl.position = Vector3(0.0, 0.002, 0.011)
	_fit_caption(header_lbl, 0.024, 0.75)
	_header_root.add_child(header_lbl)

	# 3) 专属局域画廊补光（平时氛围低亮，特写渐亮且不洗白）
	_light_left = OmniLight3D.new()
	_light_left.name = "RackAccentLightLeft"
	_light_left.position = Vector3(-0.34, 0.40, 0.28)
	_light_left.light_color = Color("#ffe0a8")
	_light_left.light_energy = AMBIENT_LIGHT_ENERGY
	_light_left.omni_range = 1.45
	_light_left.shadow_enabled = false
	add_child(_light_left)

	_light_right = OmniLight3D.new()
	_light_right.name = "RackAccentLightRight"
	_light_right.position = Vector3(0.34, 0.40, 0.28)
	_light_right.light_color = Color("#ffe0a8")
	_light_right.light_energy = AMBIENT_LIGHT_ENERGY
	_light_right.omni_range = 1.45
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

	# 1) 底座金属卡槽（稳坐于架面 y = 0.032）
	var stand: Node3D = Node3D.new()
	stand.name = "BrassSlotBase"
	root.add_child(stand)
	_box(stand, Vector3(0.0, 0.006, 0.0), Vector3(w * 0.94, 0.012, 0.072), _dark_steel_mat, 0.003)
	_box(stand, Vector3(0.0, 0.014, 0.0), Vector3(w * 0.98, 0.008, 0.056), _brass_mat, 0.002)
	# 前后卡槽压唇（形成凹槽夹持执照牌底边）
	_box(stand, Vector3(0.0, 0.022, 0.020), Vector3(w * 0.96, 0.012, 0.010), _brass_mat, 0.002)
	_box(stand, Vector3(0.0, 0.024, -0.018), Vector3(w * 0.96, 0.016, 0.012), _steel_mat, 0.002)
	for sx: float in [-w * 0.42, w * 0.42]:
		var pin: MeshInstance3D = _mesh(stand, Vector3(sx, 0.022, 0.026), _geo.dome(0.0032, 0.0022, 10, 4), _chrome_mat)
		pin.rotation.x = PI * 0.5

	# 2) 后仰 ~8° 装裱执照画框主体
	var base_pivot_y: float = 0.014
	var pivot: Node3D = Node3D.new()
	pivot.name = "FramePivot"
	pivot.position = Vector3(0.0, base_pivot_y, 0.004)
	pivot.rotation.x = PLAQUE_TILT_RAD
	root.add_child(pivot)

	var cy: float = h * 0.5
	var frame_border: float = 0.018
	var inner_w: float = w - frame_border * 2.0
	var inner_h: float = h - frame_border * 2.0

	# 胡桃木背板 + 四边倒角胡桃木外框
	_box(pivot, Vector3(0.0, cy, -0.005), Vector3(w - 0.006, h - 0.006, 0.012), _walnut_mat, 0.003)
	_box(pivot, Vector3(0.0, h - frame_border * 0.5, 0.002), Vector3(w, frame_border, 0.022), _walnut_mat, 0.004)
	_box(pivot, Vector3(0.0, frame_border * 0.5, 0.002), Vector3(w, frame_border, 0.022), _walnut_mat, 0.004)
	_box(pivot, Vector3(-(w - frame_border) * 0.5, cy, 0.002), Vector3(frame_border, inner_h, 0.022), _walnut_mat, 0.004)
	_box(pivot, Vector3((w - frame_border) * 0.5, cy, 0.002), Vector3(frame_border, inner_h, 0.022), _walnut_mat, 0.004)

	# 四角黄铜包角护片与装饰铆钉
	for sx: int in [-1, 1]:
		for sy: int in [-1, 1]:
			var cx: float = sx * (w * 0.5 - 0.012)
			var c_y: float = (h - 0.012) if sy > 0 else 0.012
			_box(pivot, Vector3(cx, c_y, 0.0135), Vector3(0.026, 0.010, 0.004), _brass_mat, 0.001)
			_box(pivot, Vector3(cx + sx * 0.008, c_y - sy * 0.008, 0.0135), Vector3(0.010, 0.026, 0.004), _brass_mat, 0.001)
			var stud: MeshInstance3D = _mesh(pivot, Vector3(cx + sx * 0.004, c_y, 0.0155), _geo.dome(0.0026, 0.002, 10, 3), _chrome_mat)
			stud.rotation.x = PI * 0.5

	# 嵌入式霓虹状态灯边（环绕内框，随解锁/激活态动态变色与脉冲）
	var neon_mat: StandardMaterial3D = _make_lit_mat(cfg.neon_left_color, 0.5)
	var neon_t: float = 0.0055
	var neon_w: float = inner_w + 0.002
	var neon_h: float = inner_h + 0.002
	_box(pivot, Vector3(0.0, cy + (neon_h - neon_t) * 0.5, 0.0105), Vector3(neon_w, neon_t, 0.005), neon_mat, 0.001)
	_box(pivot, Vector3(0.0, cy - (neon_h - neon_t) * 0.5, 0.0105), Vector3(neon_w, neon_t, 0.005), neon_mat, 0.001)
	_box(pivot, Vector3(-(neon_w - neon_t) * 0.5, cy, 0.0105), Vector3(neon_t, neon_h - neon_t * 2.0, 0.005), neon_mat, 0.001)
	_box(pivot, Vector3((neon_w - neon_t) * 0.5, cy, 0.0105), Vector3(neon_t, neon_h - neon_t * 2.0, 0.005), neon_mat, 0.001)

	# 拉丝黄铜内压条
	var trim_t: float = 0.004
	var trim_w: float = inner_w - 0.010
	var trim_h: float = inner_h - 0.010
	_box(pivot, Vector3(0.0, cy + (trim_h - trim_t) * 0.5, 0.0075), Vector3(trim_w, trim_t, 0.004), _brass_mat, 0.001)
	_box(pivot, Vector3(0.0, cy - (trim_h - trim_t) * 0.5, 0.0075), Vector3(trim_w, trim_t, 0.004), _brass_mat, 0.001)
	_box(pivot, Vector3(-(trim_w - trim_t) * 0.5, cy, 0.0075), Vector3(trim_t, trim_h - trim_t * 2.0, 0.004), _brass_mat, 0.001)
	_box(pivot, Vector3((trim_w - trim_t) * 0.5, cy, 0.0075), Vector3(trim_t, trim_h - trim_t * 2.0, 0.004), _brass_mat, 0.001)

	# 正面哑光证书衬板
	var cert_mat: StandardMaterial3D = _make_mat("1e1a28", 0.86, 0.04)
	_box(pivot, Vector3(0.0, cy, 0.0042), Vector3(trim_w - 0.006, trim_h - 0.006, 0.003), cert_mat, 0.001)

	# 顶部编号分隔细线
	_box(pivot, Vector3(0.0, 0.252, 0.0065), Vector3(0.168, 0.0022, 0.0015), _brass_mat, 0.0)

	# 中部起步注额徽标底板
	var tier_bg_mat: StandardMaterial3D = _make_mat("2b2136", 0.72, 0.10)
	_box(pivot, Vector3(0.0, 0.162, 0.0066), Vector3(0.166, 0.044, 0.003), tier_bg_mat, 0.002)
	_box(pivot, Vector3(0.0, 0.184, 0.0078), Vector3(0.166, 0.0024, 0.002), _brass_mat, 0.0)
	_box(pivot, Vector3(0.0, 0.140, 0.0078), Vector3(0.166, 0.0024, 0.002), _brass_mat, 0.0)

	# 底部状态/价格铭条底板
	var status_bg_mat: StandardMaterial3D = _make_mat("122428", 0.76, 0.08)
	_box(pivot, Vector3(0.0, 0.068, 0.0068), Vector3(0.182, 0.042, 0.003), status_bg_mat, 0.002)
	_box(pivot, Vector3(0.0, 0.089, 0.0080), Vector3(0.182, 0.0022, 0.002), _brass_mat, 0.0)

	# 3D 证书文字排版（顶部编号 + 项目标题 + 起步注额徽标 + 底部状态/价格）
	var tag_lbl: Label3D = _make_label3d("LICENSE #%02d" % (index + 1), 0.012, Color("#d8b982"), true)
	tag_lbl.position = Vector3(0.0, 0.266, 0.009)
	pivot.add_child(tag_lbl)

	var title_lbl: Label3D = _make_label3d(cfg.display_name, 0.032, COLOR_AMBER_BRIGHT)
	title_lbl.position = Vector3(0.0, 0.220, 0.0095)
	pivot.add_child(title_lbl)

	var tier_lbl: Label3D = _make_label3d(cfg.stake_tier_label, 0.024, COLOR_AMBER_BRIGHT)
	tier_lbl.position = Vector3(0.0, 0.162, 0.010)
	pivot.add_child(tier_lbl)

	var status_lbl: Label3D = _make_label3d("", 0.020, COLOR_MINT)
	status_lbl.position = Vector3(0.0, 0.068, 0.0102)
	pivot.add_child(status_lbl)

	# 未解锁态暗化蒙层 + 程序化金属锁扣（位于徽标与底条之间的留白区 y = 0.114，不遮挡标题与价格）
	var lock_overlay: Node3D = Node3D.new()
	lock_overlay.name = "LockOverlay"
	pivot.add_child(lock_overlay)

	var veil: MeshInstance3D = _mesh(lock_overlay, Vector3(0.0, cy, 0.0112), _geo.quad(Vector2(trim_w - 0.004, trim_h - 0.004)), _lock_veil_mat)
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var padlock: Node3D = Node3D.new()
	padlock.name = "MetalPadlock"
	padlock.position = Vector3(0.0, 0.114, 0.0155)
	lock_overlay.add_child(padlock)
	# 锁梁（镀铬 U 型环）
	_box(padlock, Vector3(-0.009, 0.014, 0.0), Vector3(0.0045, 0.014, 0.0045), _chrome_mat, 0.001)
	_box(padlock, Vector3(0.009, 0.014, 0.0), Vector3(0.0045, 0.014, 0.0045), _chrome_mat, 0.001)
	_box(padlock, Vector3(0.0, 0.021, 0.0), Vector3(0.0225, 0.0045, 0.0045), _chrome_mat, 0.001)
	# 锁体（拉丝黄铜包边 + 暗钢核心 + 锁眼）
	_box(padlock, Vector3(0.0, -0.002, 0.0), Vector3(0.032, 0.024, 0.010), _brass_mat, 0.003)
	_box(padlock, Vector3(0.0, -0.002, 0.0045), Vector3(0.024, 0.016, 0.003), _dark_steel_mat, 0.001)
	var keyhole_top: MeshInstance3D = _mesh(padlock, Vector3(0.0, 0.0, 0.0065), _geo.cylinder(0.0026, 0.002), _ink_mat)
	keyhole_top.rotation.x = PI * 0.5
	_box(padlock, Vector3(0.0, -0.004, 0.0065), Vector3(0.0024, 0.006, 0.002), _ink_mat, 0.0)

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
	_entry_hint_label.position = Vector3(0.0, 0.002, 0.204)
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

	_walnut_mat = _make_mat("6e3f2a", 0.50, 0.05)
	_steel_mat = _make_mat("41455c", 0.36, 0.48)
	_dark_steel_mat = _make_mat("1c1f2b", 0.54, 0.34)
	_brass_mat = _make_mat("d6984d", 0.30, 0.64)
	_chrome_mat = _make_mat("c6cedf", 0.18, 0.88)
	_ink_mat = _make_mat("0d0e17", 0.80, 0.04)
	_velvet_mat = _make_mat("2b1830", 0.94, 0.0)
	_surfaces.apply(_walnut_mat, &"walnut", 0.20)
	_surfaces.apply(_steel_mat, &"brushed", 0.11)
	_surfaces.apply(_dark_steel_mat, &"powder", 0.12)
	_surfaces.apply(_brass_mat, &"brushed", 0.09)
	_surfaces.apply(_chrome_mat, &"chrome", 0.06)
	_surfaces.apply(_velvet_mat, &"polymer", 0.16)

	_lock_veil_mat = StandardMaterial3D.new()
	_lock_veil_mat.albedo_color = Color(0.04, 0.03, 0.07, 0.36)
	_lock_veil_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_lock_veil_mat.roughness = 0.85
	_lock_veil_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	_header_accent_mat = _make_lit_mat(COLOR_AMBER, AMBIENT_HEADER_ENERGY)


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
