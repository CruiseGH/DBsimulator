extends Node3D
class_name StationModuleBase

## 单房间三槽模块化统一生命周期基类（中槽 MachineBay 与左槽 TableBay 模块均实现此接口）。

var mode_id: String = ""
var mode_config: GameModeConfig = null
var is_mode_active: bool = false
var _saved_area_pickable: Dictionary = {}


func configure_mode(config: GameModeConfig) -> void:
	mode_config = config
	if config != null:
		mode_id = config.mode_id


func activate_mode() -> void:
	if is_mode_active:
		return
	is_mode_active = true
	visible = true
	set_process(true)
	set_physics_process(true)
	set_process_input(has_method("_input"))
	set_process_unhandled_input(true)
	set_process_unhandled_key_input(true)
	_restore_descendant_areas_pickable()
	_on_mode_activated()


func deactivate_mode() -> void:
	if not is_mode_active and not visible:
		return
	is_mode_active = false
	_on_mode_deactivated()
	suspend_interaction()


## 刚预构建完成但尚未激活的隐藏模块需与休眠态保持同等输入隔离，不执行任何玩法卸载逻辑。
func suspend_interaction() -> void:
	_suspend_descendant_areas_pickable(self)
	visible = false
	set_process(false)
	set_physics_process(false)
	set_process_input(false)
	set_process_unhandled_input(false)
	set_process_unhandled_key_input(false)


func can_switch_away() -> bool:
	return true


func _on_mode_activated() -> void:
	pass


func _on_mode_deactivated() -> void:
	pass


func _suspend_descendant_areas_pickable(node: Node) -> void:
	if node is Area3D:
		var area: Area3D = node as Area3D
		if not _saved_area_pickable.has(area):
			_saved_area_pickable[area] = area.input_ray_pickable
		area.input_ray_pickable = false
	for child: Node in node.get_children():
		_suspend_descendant_areas_pickable(child)


func _restore_descendant_areas_pickable() -> void:
	for area_key: Variant in _saved_area_pickable.keys():
		if is_instance_valid(area_key) and area_key is Area3D:
			var area: Area3D = area_key as Area3D
			area.input_ray_pickable = bool(_saved_area_pickable[area_key])
	_saved_area_pickable.clear()
