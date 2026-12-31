extends RefCounted
class_name StageProgression

## 数据驱动的阶段场租目标与分阶段成长池配置：
## - Stage 1 对应撕撕乐 $1 起步，回馈现金与双倍印章助力加速购入 $300 老虎机执照
## - Stage 2 / 3 承接老虎机高注额成长（依次解锁 $50 / $100 档位）
## - Stage 4+ 自动进入无尽荣誉阶梯，并原生预留 recommended_mode_id 与动态注册钩子对接未来新项目（如「黑市筹码桌」）

const DEFAULT_SLOT_MAX_BET: int = 25
const DEFAULT_BLACKJACK_MAX_BET: int = 100
const ENDLESS_START_STAGE: int = 5
const ENDLESS_BASE_RENT: int = 6500
const ENDLESS_RENT_LINEAR_STEP: int = 2000
const ENDLESS_RENT_QUAD_STEP: int = 500
const ENDLESS_BASE_REWARD_CASH: int = 600
const ENDLESS_REWARD_LINEAR_STEP: int = 350
const ENDLESS_REWARD_QUAD_STEP: int = 50
const ENDLESS_BASE_STAMPS: int = 2
const ENDLESS_MAX_STAMPS: int = 4


class StageTierConfig extends RefCounted:
	var stage_index: int = 1
	var title: String = ""
	var rent_cost: int = 0
	var reward_cash: int = 0
	var reward_double_stamps: int = 0
	## 清除该阶段后解锁的老虎机最高注额档位（0 表示不提升现有上限）
	var unlock_slot_max_bet: int = 0
	## 清除该阶段后解锁的黑市 21 点最高注额档位（0 表示不提升现有上限）
	var unlock_blackjack_max_bet: int = 0
	## 推荐关联的博彩项目模式 ID（原生预留对接未来新执照）
	var recommended_mode_id: String = ""
	var unlock_summary: String = ""
	var is_endless: bool = false

	func _init(
		p_stage_index: int = 1,
		p_title: String = "",
		p_rent_cost: int = 0,
		p_reward_cash: int = 0,
		p_reward_double_stamps: int = 0,
		p_unlock_slot_max_bet: int = 0,
		p_recommended_mode_id: String = "",
		p_unlock_summary: String = "",
		p_is_endless: bool = false,
		p_unlock_blackjack_max_bet: int = 0
	) -> void:
		stage_index = maxi(1, p_stage_index)
		title = p_title
		rent_cost = maxi(0, p_rent_cost)
		reward_cash = maxi(0, p_reward_cash)
		reward_double_stamps = maxi(0, p_reward_double_stamps)
		unlock_slot_max_bet = maxi(0, p_unlock_slot_max_bet)
		unlock_blackjack_max_bet = maxi(0, p_unlock_blackjack_max_bet)
		recommended_mode_id = p_recommended_mode_id
		unlock_summary = p_unlock_summary
		is_endless = p_is_endless

	func get_header_text() -> String:
		return "阶段 %d · %s" % [stage_index, title]


static var _defined_stages: Dictionary = {}
static var _endless_recommended_mode_override: String = ""


static func get_stage_config(stage_index: int) -> StageTierConfig:
	_ensure_initialized()
	var idx: int = maxi(1, stage_index)
	if _defined_stages.has(idx):
		return _defined_stages[idx] as StageTierConfig
	return _build_endless_stage(idx)


static func get_defined_stages() -> Array[StageTierConfig]:
	_ensure_initialized()
	var keys: Array = _defined_stages.keys()
	keys.sort()
	var result: Array[StageTierConfig] = []
	for k: Variant in keys:
		var cfg: StageTierConfig = _defined_stages[k] as StageTierConfig
		if cfg != null:
			result.append(cfg)
	return result


## 数据驱动扩展钩子：允许未来新博彩项目（如第 3 张执照「黑市筹码桌」）注册或覆盖指定阶段配置。
static func register_stage_config(config: StageTierConfig) -> void:
	_ensure_initialized()
	if config == null or config.stage_index < 1:
		return
	_defined_stages[config.stage_index] = config


static func set_endless_recommended_mode_override(mode_id: String) -> void:
	_endless_recommended_mode_override = mode_id.strip_edges()


static func reset_custom_stages() -> void:
	_defined_stages.clear()
	_endless_recommended_mode_override = ""
	_ensure_initialized()


## 计算达到指定阶段号（已通过 1..stage_index-1）时应解锁的老虎机最高注额上限。
static func get_unlocked_slot_max_bet_for_stage(stage_index: int) -> int:
	_ensure_initialized()
	var max_bet: int = DEFAULT_SLOT_MAX_BET
	var target: int = maxi(1, stage_index)
	for s: int in range(1, target):
		var cfg: StageTierConfig = get_stage_config(s)
		if cfg != null and cfg.unlock_slot_max_bet > max_bet:
			max_bet = cfg.unlock_slot_max_bet
	return max_bet


## 计算达到指定阶段号（已通过 1..stage_index-1）时应解锁的黑市 21 点最高注额上限。
static func get_unlocked_blackjack_max_bet_for_stage(stage_index: int) -> int:
	_ensure_initialized()
	var max_bet: int = DEFAULT_BLACKJACK_MAX_BET
	var target: int = maxi(1, stage_index)
	for s: int in range(1, target):
		var cfg: StageTierConfig = get_stage_config(s)
		if cfg != null and cfg.unlock_blackjack_max_bet > max_bet:
			max_bet = cfg.unlock_blackjack_max_bet
	return max_bet


static func _resolve_endless_recommended_mode_id() -> String:
	if not _endless_recommended_mode_override.is_empty():
		return _endless_recommended_mode_override
	var table_cfg: GameModeConfig = GameModeRegistry.get_mode(GameModeRegistry.MODE_TABLE_GAME)
	if table_cfg != null and table_cfg.is_implemented:
		return GameModeRegistry.MODE_TABLE_GAME
	return GameModeRegistry.MODE_SLOT_MACHINE


static func _build_endless_stage(stage_index: int) -> StageTierConfig:
	var n: int = maxi(0, stage_index - ENDLESS_START_STAGE)
	var rent: int = ENDLESS_BASE_RENT + ENDLESS_RENT_LINEAR_STEP * n + ENDLESS_RENT_QUAD_STEP * n * n
	var reward_cash: int = ENDLESS_BASE_REWARD_CASH + ENDLESS_REWARD_LINEAR_STEP * n + ENDLESS_REWARD_QUAD_STEP * n * n
	var reward_stamps: int = mini(ENDLESS_MAX_STAMPS, ENDLESS_BASE_STAMPS + int(n / 2))
	var summary: String = "荣誉晋级 · 回馈 $%d + 印章 +%d" % [reward_cash, reward_stamps]
	return StageTierConfig.new(
		stage_index,
		"地下殿堂",
		rent,
		reward_cash,
		reward_stamps,
		0,
		_resolve_endless_recommended_mode_id(),
		summary,
		true
	)


static func _ensure_initialized() -> void:
	if not _defined_stages.is_empty():
		return
	var defaults: Array[StageTierConfig] = [
		StageTierConfig.new(
			1,
			"街角试水",
			150,
			60,
			1,
			0,
			GameModeRegistry.MODE_PULL_TAB,
			"回馈 $60 + 双倍印章 +1（冲刺老虎机执照）",
			false
		),
		StageTierConfig.new(
			2,
			"霓虹熟客",
			600,
			150,
			1,
			50,
			GameModeRegistry.MODE_SLOT_MACHINE,
			"解锁老虎机 $50 高注 + 回馈 $150 + 印章 +1",
			false
		),
		StageTierConfig.new(
			3,
			"金库大鳄",
			1800,
			350,
			2,
			100,
			GameModeRegistry.MODE_SLOT_MACHINE,
			"解锁老虎机 $100 & 21点 $250 + 回馈 $350 + 印章 +2",
			false,
			250
		),
		StageTierConfig.new(
			4,
			"黑市庄家",
			4000,
			800,
			2,
			0,
			GameModeRegistry.MODE_TABLE_GAME,
			"解锁 21 点 $500 VIP 筹码 + 回馈 $800 + 印章 +2",
			false,
			500
		),
	]
	for cfg: StageTierConfig in defaults:
		_defined_stages[cfg.stage_index] = cfg
