extends Camera3D
class_name StationCamera

@export var machine_marker: Marker3D
@export var table_marker: Marker3D
@export var cashout_marker: Marker3D
@export var vault_shop_marker: Marker3D
@export var license_rack_marker: Marker3D

const TRAVEL_TIME: float = 0.45
const MAX_SHAKE: float = 0.012

var _travel: Tween
var _fov_tween: Tween
var _destination: Marker3D
var _destination_station: String = "machine"
var _base_fov: float = 48.0
var _trauma: float = 0.0
var _shake_time: float = 0.0


func _ready() -> void:
	_base_fov = fov
	_destination = machine_marker
	_destination_station = "machine"
	global_transform = machine_marker.global_transform
	EventBus.station_changed.connect(_on_station_changed)
	EventBus.game_mode_changed.connect(_on_game_mode_changed)
	EventBus.game_reset.connect(_on_game_reset)
	set_process(false)


func _exit_tree() -> void:
	GameState.is_station_moving = false
	if _fov_tween != null and _fov_tween.is_valid():
		_fov_tween.kill()
	fov = _base_fov


func get_base_fov() -> float:
	return _base_fov


## 安全的 FOV 动态微聚焦接口（如老虎机听牌收紧视野，切换工位/重置/退出时强制复位至基准 FOV）。
func set_focus_fov_offset(delta_deg: float, duration: float = 0.28) -> void:
	var target_fov: float = clampf(_base_fov + delta_deg, 32.0, 65.0)
	if _fov_tween != null and _fov_tween.is_valid():
		_fov_tween.kill()
	if duration <= 0.0 or DisplayServer.get_name() == "headless" or not is_inside_tree():
		fov = target_fov
		return
	_fov_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_fov_tween.tween_property(self, "fov", target_fov, duration)


func reset_fov(duration: float = 0.24) -> void:
	set_focus_fov_offset(0.0, duration)


func _on_game_reset() -> void:
	reset_fov(0.0)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.get_modifiers_mask() != 0:
		return
	match key.keycode:
		KEY_1, KEY_KP_1:
			GameState.request_station("table")
		KEY_2, KEY_KP_2:
			GameState.request_station("machine")
		KEY_3, KEY_KP_3:
			GameState.request_station("cashout")
		_:
			return
	get_viewport().set_input_as_handled()


func _resolve_station_transform(station_name: String, target: Marker3D) -> Transform3D:
	if target == null:
		return global_transform
	if station_name == "table" and GameState.active_game_mode == GameModeRegistry.MODE_TABLE_GAME:
		# 21 点专属微调机位：略微拉近并缓和俯角（约 -53°），裁掉底部多余空木板、放大牌面与道具约 20%，
		# 同时完整保留右侧常驻保底碗与连输保险单，绝不影响撕撕乐与老虎机原有 TableMarker。
		var base_pos: Vector3 = target.global_position
		var cam_pos: Vector3 = base_pos + Vector3(-0.02, -0.145, 0.055)
		var look_at_pt: Vector3 = Vector3(base_pos.x - 0.015, 0.86, base_pos.z - 0.56)
		var basis: Basis = Basis.looking_at((look_at_pt - cam_pos).normalized(), Vector3.UP)
		return Transform3D(basis, cam_pos)
	return target.global_transform


func _on_game_mode_changed(_mode_id: String) -> void:
	if _destination_station != "table" or table_marker == null:
		return
	var desired: Transform3D = _resolve_station_transform("table", table_marker)
	if global_transform.is_equal_approx(desired):
		return
	if _travel != null and _travel.is_valid():
		_travel.kill()
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		global_transform = desired
		return
	global_transform = desired


func _on_station_changed(station_name: String) -> void:
	reset_fov(0.20)
	var target: Marker3D
	match station_name:
		"machine":
			target = machine_marker
		"table":
			target = table_marker
		"cashout":
			target = cashout_marker
		"vault_shop":
			target = vault_shop_marker
		"license_rack":
			target = license_rack_marker
		_:
			return
	if target == null:
		return
	var desired: Transform3D = _resolve_station_transform(station_name, target)
	if target == _destination and global_transform.is_equal_approx(desired):
		return
	_destination = target
	_destination_station = station_name
	if _travel != null and _travel.is_valid():
		_travel.kill()
	if DisplayServer.get_name() == "headless":
		global_transform = desired
		GameState.is_station_moving = false
		return
	GameState.is_station_moving = true
	_travel = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_travel.tween_property(self, "global_transform", desired, TRAVEL_TIME)
	_travel.tween_callback(func() -> void:
		GameState.is_station_moving = false
	)


## 震动只作用于相机的局部渲染偏移，不改变转场起点或终点。
func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)
	set_process(true)


func _process(delta: float) -> void:
	_trauma = move_toward(_trauma, 0.0, delta * 2.0)
	_shake_time += delta
	var strength: float = MAX_SHAKE * _trauma * _trauma
	h_offset = strength * sin(_shake_time * 73.0)
	v_offset = strength * sin(_shake_time * 97.0)
	if _trauma == 0.0:
		set_process(false)
