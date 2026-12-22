extends RefCounted
class_name GameModeRegistry

## 博彩项目模式注册表：管理所有已注册项目的元数据，支持按注额梯度递增与动态扩展。

const MODE_PULL_TAB: String = "pull_tab"
const MODE_SCRATCH_OFF: String = "scratch_off"
const MODE_TABLE_GAME: String = "table_game"
const MODE_HIGH_SLOT: String = "high_slot"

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
			MODE_SCRATCH_OFF,
			"高倍刮刮乐",
			"$5 / $10 / $20",
			300,
			Color("18e08e"),
			Color("ffd24c"),
			"res://scenes/scratch_dispenser.tscn",
			"res://scripts/modules/scratch_table_module.gd",
			PayoutVoucher.VISUAL_SCRATCH_CARD,
			"license_scratch_off",
			"高面额金属箔刮刮乐：涵盖 $5 翡翠幸运星、$10 黄金倍增王、$20 黑金大满贯，支持 10X 乘数、BONUS 速赢与最高 $10,000 头奖。",
			true
		),
		GameModeConfig.new(
			MODE_TABLE_GAME,
			"黑市筹码桌",
			"$25 起步",
			600,
			Color("2bffa8"),
			Color("ffd54f"),
			"",
			"",
			PayoutVoucher.VISUAL_CASINO_CHIP,
			"license_table_game",
			"高额地下赌桌执照：引入赌场筹码派奖体系与黑市高风险倍投桌游模块。",
			false
		),
		GameModeConfig.new(
			MODE_HIGH_SLOT,
			"高压老虎机",
			"$100 起步",
			1500,
			Color("ff2e63"),
			Color("ff9f1c"),
			"",
			"",
			PayoutVoucher.VISUAL_TITO_SLIP,
			"license_high_slot",
			"VIP 高注额三轴老虎机执照：采用 TITO 条码凭条出票与百元级巨奖循环。",
			false
		),
	]
	for cfg: GameModeConfig in defaults:
		_modes.append(cfg)
		_modes_by_id[cfg.mode_id] = cfg
