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
var _destination: Marker3D
var _trauma: float = 0.0
var _shake_time: float = 0.0


func _ready() -> void:
	_destination = machine_marker
	global_transform = machine_marker.global_transform
	EventBus.station_changed.connect(_on_station_changed)
	set_process(false)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.get_modifiers_mask() != 0:
		return
	match key.keycode:
		KEY_1, KEY_KP_1:
			EventBus.station_changed.emit("table")
		KEY_2, KEY_KP_2:
			EventBus.station_changed.emit("machine")
		KEY_3, KEY_KP_3:
			EventBus.station_changed.emit("cashout")
		_:
			return
	get_viewport().set_input_as_handled()


func _on_station_changed(station_name: String) -> void:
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
	_travel = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_travel.tween_property(self, "global_transform", target.global_transform, TRAVEL_TIME)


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
