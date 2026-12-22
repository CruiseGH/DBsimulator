extends StationModuleBase
class_name PullTabTableModule

## 左槽默认模块（"pull_tab"）：封装 TicketController 与 TrashPile，支持休眠热切换并保留未开票、手持票与废票山状态。

var ticket_controller: Node3D = null
var trash_pile: Node3D = null


func bind_components(controller_node: Node3D, pile_node: Node3D) -> void:
	ticket_controller = controller_node
	trash_pile = pile_node


func can_switch_away() -> bool:
	if ticket_controller != null and ticket_controller.has_method("can_switch_away"):
		return bool(ticket_controller.call("can_switch_away"))
	return not bool(GameState.table_state.get("ticket_flying", false))


func _on_mode_activated() -> void:
	if trash_pile != null and trash_pile.has_method("set_module_active"):
		trash_pile.call("set_module_active", true)
	if ticket_controller != null and ticket_controller.has_method("set_module_active"):
		ticket_controller.call("set_module_active", true)


func _on_mode_deactivated() -> void:
	if ticket_controller != null and ticket_controller.has_method("set_module_active"):
		ticket_controller.call("set_module_active", false)
	if trash_pile != null and trash_pile.has_method("set_module_active"):
		trash_pile.call("set_module_active", false)
