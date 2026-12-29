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
var _base_fov: float = 48.0
var _trauma: float = 0.0
var _shake_time: float = 0.0


func _ready() -> void:
	_base_fov = fov
	_destination = machine_marker
	global_transform = machine_marker.global_transform
	EventBus.station_changed.connect(_on_station_changed)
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
	if target == null or target == _destination:
		return
	_destination = target
	if _travel != null and _travel.is_valid():
		_travel.kill()
	GameState.is_station_moving = DisplayServer.get_name() != "headless"
	_travel = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_travel.tween_property(self, "global_transform", target.global_transform, TRAVEL_TIME)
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
