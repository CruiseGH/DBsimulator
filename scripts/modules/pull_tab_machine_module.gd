extends StationModuleBase
class_name PullTabMachineModule

## 中槽默认模块（"pull_tab"）：封装拉片机外壳与 VendingMachine 前门交互组件，支持休眠热切换并保留全部料仓状态。

var cabinet_shell: Node3D = null
var vending_machine: Node3D = null


func bind_components(shell_root: Node3D, machine_node: Node3D) -> void:
	cabinet_shell = shell_root
	vending_machine = machine_node


func can_switch_away() -> bool:
	if vending_machine != null and vending_machine.has_method("can_switch_away"):
		return bool(vending_machine.call("can_switch_away"))
	return not GameState.is_dispensing


func _on_mode_activated() -> void:
	if vending_machine != null and vending_machine.has_method("set_module_active"):
		vending_machine.call("set_module_active", true)


func _on_mode_deactivated() -> void:
	if vending_machine != null and vending_machine.has_method("set_module_active"):
		vending_machine.call("set_module_active", false)
