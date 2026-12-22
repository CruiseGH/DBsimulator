extends RefCounted
class_name GameModeConfig

## 单个博彩项目的元数据配置（用于房间三槽模块化装配、霓虹氛围切换与黑市执照注册）。

var mode_id: String = ""
var display_name: String = ""
var stake_tier_label: String = ""
var unlock_price: int = 0
var neon_left_color: Color = Color("b243ff")
var neon_right_color: Color = Color("396fff")
var machine_scene_path: String = ""
var table_module_script_path: String = ""
var default_voucher_visual: String = PayoutVoucher.VISUAL_PULL_TAB_TICKET
var contract_item_id: String = ""
var description: String = ""
var is_implemented: bool = false


func _init(
	p_mode_id: String = "",
	p_display_name: String = "",
	p_stake_tier_label: String = "",
	p_unlock_price: int = 0,
	p_neon_left_color: Color = Color("b243ff"),
	p_neon_right_color: Color = Color("396fff"),
	p_machine_scene_path: String = "",
	p_table_module_script_path: String = "",
	p_default_voucher_visual: String = PayoutVoucher.VISUAL_PULL_TAB_TICKET,
	p_contract_item_id: String = "",
	p_description: String = "",
	p_is_implemented: bool = false
) -> void:
	mode_id = p_mode_id
	display_name = p_display_name
	stake_tier_label = p_stake_tier_label
	unlock_price = maxi(0, p_unlock_price)
	neon_left_color = p_neon_left_color
	neon_right_color = p_neon_right_color
	machine_scene_path = p_machine_scene_path
	table_module_script_path = p_table_module_script_path
	default_voucher_visual = p_default_voucher_visual
	contract_item_id = p_contract_item_id
	description = p_description
	is_implemented = p_is_implemented
