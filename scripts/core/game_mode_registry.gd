extends RefCounted
class_name GameModeRegistry

## 博彩项目模式注册表：管理所有已注册项目的元数据，支持按注额梯度递增与动态扩展。

const MODE_PULL_TAB: String = "pull_tab"
const MODE_SLOT_MACHINE: String = "slot_machine"
const MODE_TABLE_GAME: String = "table_game"

static var _modes: Array[GameModeConfig] = []
static var _modes_by_id: Dictionary = {}


static func get_all_modes() -> Array[GameModeConfig]:
	_ensure_initialized()
	return _modes.duplicate()


static func get_mode(mode_id: String) -> GameModeConfig:
	_ensure_initialized()
	return _modes_by_id.get(mode_id) as GameModeConfig


static func has_mode(mode_id: String) -> bool:
	_ensure_initialized()
	return _modes_by_id.has(mode_id)


static func get_mode_ids() -> Array[String]:
	_ensure_initialized()
	var ids: Array[String] = []
	for cfg: GameModeConfig in _modes:
		ids.append(cfg.mode_id)
	return ids


static func get_display_name(mode_id: String) -> String:
	var cfg: GameModeConfig = get_mode(mode_id)
	if cfg != null and not cfg.display_name.is_empty():
		return cfg.display_name
	return "当前项目"


static func register_mode(config: GameModeConfig) -> void:
	_ensure_initialized()
	if config == null or config.mode_id.strip_edges().is_empty():
		return
	if _modes_by_id.has(config.mode_id):
		var existing: GameModeConfig = _modes_by_id[config.mode_id] as GameModeConfig
		var idx: int = _modes.find(existing)
		if idx >= 0:
			_modes[idx] = config
	else:
		_modes.append(config)
	_modes_by_id[config.mode_id] = config


static func unregister_mode(mode_id: String) -> bool:
	_ensure_initialized()
	if mode_id == MODE_PULL_TAB or not _modes_by_id.has(mode_id):
		return false
	var existing: GameModeConfig = _modes_by_id[mode_id] as GameModeConfig
	_modes.erase(existing)
	_modes_by_id.erase(mode_id)
	return true


static func _ensure_initialized() -> void:
	if not _modes.is_empty():
		return
	var defaults: Array[GameModeConfig] = [
		GameModeConfig.new(
			MODE_PULL_TAB,
			"撕撕乐",
			"$1 起步",
			0,
			Color("b243ff"),
			Color("396fff"),
			"res://scenes/vending_machine.tscn",
			"res://scripts/modules/pull_tab_table_module.gd",
			PayoutVoucher.VISUAL_PULL_TAB_TICKET,
			"",
			"经典美式拉片票自动售卖机：三款经典票盒、真纸手撕体验与完整黑市道具联动。",
			true
		),
		GameModeConfig.new(
			MODE_SLOT_MACHINE,
			"赌场老虎机",
			"$5 / $10 / $25",
			300,
			Color("ff2e63"),
			Color("ff9f1c"),
			"res://scenes/slot_machine.tscn",
			"res://scripts/modules/slot_table_module.gd",
			PayoutVoucher.VISUAL_TITO_SLIP,
			"license_slot_machine",
			"经典 3×3 五线机械滚轮老虎机：实体三轴滚筒与右侧可下拉摇杆、2X WILD 百搭翻倍、差一格中奖时第 3 轴减速悬念、TITO 条码凭条出票与 5 款专属黑市改机道具。",
			true
		),
		GameModeConfig.new(
			MODE_TABLE_GAME,
			"黑市筹码桌",
			"$25 / $50 / $100",
			600,
			Color("10d879"),
			Color("f2c96b"),
			"res://scenes/blackjack_machine.tscn",
			"res://scripts/modules/blackjack_table_module.gd",
			PayoutVoucher.VISUAL_CASINO_CHIP,
			"license_table_game",
			"高额地下黑市 21 点赌桌：真实 6 副 312 张有限牌靴、软 17 停牌、分牌加倍与高额筹码派奖，搭配 5 款专属老千改装件。",
			true
		),
	]
	for cfg: GameModeConfig in defaults:
		_modes.append(cfg)
		_modes_by_id[cfg.mode_id] = cfg
