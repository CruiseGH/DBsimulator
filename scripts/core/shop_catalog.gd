extends RefCounted
class_name ShopCatalog

## 黑市保险柜商品目录：集中定义 10 款高策略黑市道具/升级（上层全馆通用 5 选 3 + 下层项目专精 5 选 3）。

const TYPE_PERMANENT: String = "permanent"
const TYPE_TIERED: String = "tiered"
const TYPE_CONSUMABLE: String = "consumable"
const TYPE_LICENSE: String = "license"

const SCOPE_GLOBAL: String = "global"
const SCOPE_GAME_SPECIFIC: String = "game_specific"
const SCOPE_LICENSE: String = "license"

const GAME_ID_ALL: String = "all"
const GAME_ID_PULL_TAB: String = "pull_tab"
const GAME_ID_SLOT_MACHINE: String = "slot_machine"

const LABEL_SCOPE_GLOBAL: String = "全馆通用"
const LABEL_SCOPE_PULL_TAB: String = "撕撕乐专精"
const LABEL_SCOPE_SLOT_MACHINE: String = "老虎机专精"
const LABEL_SCOPE_LICENSE: String = "项目执照"

const ID_DEAL_SCANNER: String = "deal_scanner"
const ID_PITY_BOWL_UPGRADE: String = "pity_bowl_upgrade"
const ID_SPEED_CUTTER: String = "speed_cutter"
const ID_VIP_CASHOUT_CARD: String = "vip_cashout_card"
const ID_DOUBLE_STAMP: String = "double_stamp"
const ID_HIGH_BILL_MODULE: String = "high_bill_module"
const ID_NEAR_MISS_TAPE: String = "near_miss_tape"
const ID_LUCKY_MAGNET: String = "lucky_magnet"
const ID_COLD_STREAK_POLICY: String = "cold_streak_policy"
const ID_CASHOUT_DICE: String = "cashout_dice"
const ID_SLOT_TURBO_MOTOR: String = "slot_turbo_motor"
const ID_SLOT_WEIGHTED_LEVER: String = "slot_weighted_lever"
const ID_SLOT_MAGNETIC_BRAKE: String = "slot_magnetic_brake"
const ID_SLOT_HEAT_SENSOR: String = "slot_heat_sensor"
const ID_SLOT_LUCKY_OIL: String = "slot_lucky_oil"

const VIP_CASHOUT_THRESHOLD: int = 100
const VIP_CASHOUT_BONUS_RATE: float = 0.15
const FORCE_RELOAD_COST: int = 5

const SPEED_CUTTER_CRIT_MAX_PAYOUT: int = 25
const SPEED_CUTTER_CRIT_CHANCE: float = 0.35
const SPEED_CUTTER_CRIT_MULTIPLIER: float = 1.5

const HIGH_BILL_BONUS_THRESHOLD: int = 100
const HIGH_BILL_BONUS_CREDIT: int = 15

const NEAR_MISS_TAPE_CRIT_CHANCE: float = 0.20
const NEAR_MISS_TAPE_CRIT_PAYOUT: int = 40
const NEAR_MISS_TAPE_BASE_PAYOUT: int = 12

const LUCKY_MAGNET_ADVANTAGE_LV1: float = 0.18
const LUCKY_MAGNET_ADVANTAGE_LV2: float = 0.35

const COLD_STREAK_STEP: int = 10
const COLD_STREAK_MAX_STACKS: int = 10
const COLD_STREAK_BONUS_PER_STACK: float = 0.10

const CASHOUT_DICE_WIN_CHANCE: float = 0.50
const CASHOUT_DICE_WIN_MULTIPLIER: float = 2.0
const CASHOUT_DICE_LOSE_MULTIPLIER: float = 0.5

const SLOT_TURBO_CRIT_CHANCE: float = 0.30
const SLOT_TURBO_CRIT_MULTIPLIER: float = 1.5
const SLOT_TURBO_MAX_BET_MULT: int = 3
const SLOT_MAGNETIC_BRAKE_LV1: float = 0.18
const SLOT_MAGNETIC_BRAKE_LV2: float = 0.35
const SLOT_HEAT_ANNEAL_COST: int = 10

const SHOP_TOP_SLOT_COUNT: int = 3
const SHOP_BOTTOM_SLOT_COUNT: int = 3
const SHOP_SLOT_COUNT: int = 6
const SHOP_REFRESH_BASE_COST: int = 10
const SHOP_REFRESH_STEP_COST: int = 5
const SHOP_REFRESH_MAX_COST: int = 30


class ShopItemData extends RefCounted:
	var item_id: String = ""
	var display_name: String = ""
	var short_label: String = ""
	var description: String = ""
	var item_type: String = TYPE_PERMANENT
	var scope: String = SCOPE_GLOBAL
	var game_id: String = GAME_ID_ALL
	var scope_label: String = LABEL_SCOPE_GLOBAL
	var prices: Array[int] = []
	var max_level: int = 1
	var charge_grant: int = 0
	var mesh_type: String = ""
	var shelf_row: int = 0
	var shelf_slot: int = 0
	var accent_color: Color = Color("#ffbe3b")

	func get_price_for_level(current_level: int) -> int:
		if item_type == TYPE_CONSUMABLE:
			return prices[0] if not prices.is_empty() else -1
		if current_level < 0 or current_level >= max_level:
			return -1
		if current_level < prices.size():
			return prices[current_level]
		return prices[prices.size() - 1] if not prices.is_empty() else -1

	func is_maxed(current_level: int) -> bool:
		if item_type == TYPE_CONSUMABLE:
			return false
		return current_level >= max_level


static var _cached_items: Array[ShopItemData] = []
static var _cached_by_id: Dictionary = {}
static var _cached_licenses: Array[ShopItemData] = []
static var _cached_licenses_by_id: Dictionary = {}


static func get_all_items() -> Array[ShopItemData]:
	_ensure_initialized()
	return _cached_items


static func get_item(item_id: String) -> ShopItemData:
	_ensure_initialized()
	return _cached_by_id.get(item_id) as ShopItemData


static func get_license_items() -> Array[ShopItemData]:
	_ensure_licenses_initialized()
	return _cached_licenses.duplicate()


static func get_license_item(item_id: String) -> ShopItemData:
	_ensure_licenses_initialized()
	return _cached_licenses_by_id.get(item_id) as ShopItemData


static func get_license_for_mode(mode_id: String) -> ShopItemData:
	_ensure_licenses_initialized()
	for lic: ShopItemData in _cached_licenses:
		if lic.game_id == mode_id:
			return lic
	return null


static func get_item_or_license(item_id: String) -> ShopItemData:
	var item: ShopItemData = get_item(item_id)
	if item != null:
		return item
	return get_license_item(item_id)


static func register_license_item(data: ShopItemData) -> void:
	_ensure_licenses_initialized()
	if data == null or data.item_id.strip_edges().is_empty():
		return
	if _cached_licenses_by_id.has(data.item_id):
		var old_item: ShopItemData = _cached_licenses_by_id[data.item_id] as ShopItemData
		var idx: int = _cached_licenses.find(old_item)
		if idx >= 0:
			_cached_licenses[idx] = data
	else:
		_cached_licenses.append(data)
	_cached_licenses_by_id[data.item_id] = data


static func unregister_license_item(item_id: String) -> bool:
	_ensure_licenses_initialized()
	if not _cached_licenses_by_id.has(item_id):
		return false
	var old_item: ShopItemData = _cached_licenses_by_id[item_id] as ShopItemData
	_cached_licenses.erase(old_item)
	_cached_licenses_by_id.erase(item_id)
	return true


static func _ensure_licenses_initialized() -> void:
	if not _cached_licenses.is_empty():
		return
	for cfg: GameModeConfig in GameModeRegistry.get_all_modes():
		if cfg == null or cfg.unlock_price <= 0 or cfg.contract_item_id.is_empty():
			continue
		var lic: ShopItemData = _make_item(
			cfg.contract_item_id,
			"%s经营执照" % cfg.display_name,
			"%s (%s)" % [cfg.display_name, cfg.stake_tier_label],
			"%s · %s" % [cfg.stake_tier_label, cfg.description],
			TYPE_LICENSE,
			SCOPE_LICENSE,
			cfg.mode_id,
			LABEL_SCOPE_LICENSE,
			[cfg.unlock_price],
			1,
			0,
			"mode_license",
			2,
			_cached_licenses.size(),
			cfg.neon_left_color
		)
		_cached_licenses.append(lic)
		_cached_licenses_by_id[lic.item_id] = lic


static func has_item(item_id: String) -> bool:
	_ensure_initialized()
	return _cached_by_id.has(item_id)


static func get_global_items() -> Array[ShopItemData]:
	_ensure_initialized()
	var result: Array[ShopItemData] = []
	for item: ShopItemData in _cached_items:
		if item.scope == SCOPE_GLOBAL:
			result.append(item)
	return result


static func get_game_specific_items(game_id: String) -> Array[ShopItemData]:
	_ensure_initialized()
	var result: Array[ShopItemData] = []
	for item: ShopItemData in _cached_items:
		if item.scope == SCOPE_GAME_SPECIFIC and item.game_id == game_id:
			result.append(item)
	return result


static func get_game_display_name(game_id: String) -> String:
	if game_id == GAME_ID_ALL:
		return "全馆"
	var cfg: GameModeConfig = GameModeRegistry.get_mode(game_id)
	if cfg != null and not cfg.display_name.is_empty():
		return cfg.display_name
	return "当前项目"


static func is_global_item(item_id: String) -> bool:
	var item: ShopItemData = get_item(item_id)
	return item != null and item.scope == SCOPE_GLOBAL


static func get_next_price(item_id: String, current_level: int) -> int:
	var item: ShopItemData = get_item(item_id)
	if item == null:
		return -1
	return item.get_price_for_level(current_level)


static func is_item_maxed(item_id: String, current_level: int) -> bool:
	var item: ShopItemData = get_item(item_id)
	if item == null:
		return true
	return item.is_maxed(current_level)


static func get_pity_bowl_spec(upgrade_level: int) -> Dictionary:
	match upgrade_level:
		1:
			return {"tickets_required": 30, "rebate_amount": 12}
		2:
			return {"tickets_required": 20, "rebate_amount": 15}
		_:
			return {"tickets_required": 40, "rebate_amount": 10}


static func get_lucky_magnet_chance(upgrade_level: int) -> float:
	match upgrade_level:
		1:
			return LUCKY_MAGNET_ADVANTAGE_LV1
		2:
			return LUCKY_MAGNET_ADVANTAGE_LV2
		_:
			return LUCKY_MAGNET_ADVANTAGE_LV2 if upgrade_level > 2 else 0.0


static func get_slot_magnetic_brake_chance(upgrade_level: int) -> float:
	match upgrade_level:
		1:
			return SLOT_MAGNETIC_BRAKE_LV1
		2:
			return SLOT_MAGNETIC_BRAKE_LV2
		_:
			return SLOT_MAGNETIC_BRAKE_LV2 if upgrade_level > 2 else 0.0


static func get_cold_streak_stacks(loss_streak: int) -> int:
	if loss_streak <= 0:
		return 0
	return mini(COLD_STREAK_MAX_STACKS, loss_streak / COLD_STREAK_STEP)


static func get_cold_streak_multiplier(loss_streak: int) -> float:
	return 1.0 + float(get_cold_streak_stacks(loss_streak)) * COLD_STREAK_BONUS_PER_STACK


static func _ensure_initialized() -> void:
	if not _cached_items.is_empty():
		return
	var defs: Array[ShopItemData] = [
		# 上层：全馆通用池（5 款）
		_make_item(
			ID_VIP_CASHOUT_CARD,
			"VIP 叠兑返利卡",
			"VIP 返利卡",
			"在兑奖台单次一次性兑现总额 ≥ $100 时，额外发放 +15% 现金返利（向上取整）。",
			TYPE_PERMANENT,
			SCOPE_GLOBAL,
			GAME_ID_ALL,
			LABEL_SCOPE_GLOBAL,
			[75],
			1,
			0,
			"vip_card",
			0,
			0,
			Color("#d95bff")
		),
		_make_item(
			ID_CASHOUT_DICE,
			"黑市翻倍骰",
			"黑市翻倍骰",
			"在兑奖台解锁「掷骰博弈 [G]」：先结算待领奖金与 VIP 返利，再 50% 胜率掷骰——赢则总额 ×2，输则保底收回 ×0.5（向上取整，绝不归零）。",
			TYPE_PERMANENT,
			SCOPE_GLOBAL,
			GAME_ID_ALL,
			LABEL_SCOPE_GLOBAL,
			[60],
			1,
			0,
			"cashout_dice",
			0,
			1,
			Color("#ff47a3")
		),
		_make_item(
			ID_DOUBLE_STAMP,
			"狂热双倍印章",
			"双倍印章 +3",
			"消耗品（可叠加）：每次购买 +3 次充能。仅在撕到中奖票时消耗 1 次充能并将总奖金 ×2，未中奖废票绝不消耗！",
			TYPE_CONSUMABLE,
			SCOPE_GLOBAL,
			GAME_ID_ALL,
			LABEL_SCOPE_GLOBAL,
			[35],
			999,
			3,
			"double_stamp",
			0,
			2,
			Color("#ff4769")
		),
		_make_item(
			ID_COLD_STREAK_POLICY,
			"连黑保底保险单",
			"连黑保险单",
			"防连黑怨气叠加：每连黑 10 张未中奖废票积攒 1 层理赔（每层 +10%，上限 10 层 +100%）。下次中奖按倍率放大（向上取整）并清零连黑。",
			TYPE_PERMANENT,
			SCOPE_GLOBAL,
			GAME_ID_ALL,
			LABEL_SCOPE_GLOBAL,
			[45],
			1,
			0,
			"cold_streak_policy",
			0,
			0,
			Color("#ff6b4a")
		),
		_make_item(
			ID_HIGH_BILL_MODULE,
			"大面额验钞模块",
			"大面额验钞",
			"解锁 $100 大面额快捷投钞键并点亮验钞器金色状态灯；每次投入 $100 触发黑市改机赠额，实到 $115 机台额度（+$15）。",
			TYPE_PERMANENT,
			SCOPE_GLOBAL,
			GAME_ID_ALL,
			LABEL_SCOPE_GLOBAL,
			[65],
			1,
			0,
			"high_bill",
			0,
			1,
			Color("#7cff9b")
		),
		# 下层：撕撕乐专精池（5 款）
		_make_item(
			ID_DEAL_SCANNER,
			"票仓扫描仪",
			"票仓扫描仪",
			"在售货机每列实时透视剩余大奖数与盒子估算 RTP%，大奖抽空标红警报，并解锁 $5 强制换新盒按钮。",
			TYPE_PERMANENT,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_PULL_TAB,
			LABEL_SCOPE_PULL_TAB,
			[50],
			1,
			0,
			"scanner",
			1,
			0,
			Color("#55ffda")
		),
		_make_item(
			ID_PITY_BOWL_UPGRADE,
			"回收碗扩容套件",
			"回收碗升级",
			"强化桌侧废票回收碗：Lv1 降至 30张/$12，Lv2 降至 20张/$15，并点亮黄铜光环纹饰。",
			TYPE_TIERED,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_PULL_TAB,
			LABEL_SCOPE_PULL_TAB,
			[40, 85],
			2,
			0,
			"bowl_kit",
			1,
			1,
			Color("#ffd54f")
		),
		_make_item(
			ID_SPEED_CUTTER,
			"镀金拆票刀",
			"镀金拆票刀",
			"撕票与发收票节奏加速 38%；且小奖（≤$25）有 35% 概率触发「金刃精密切割」，奖金 ×1.5（向上取整，可与双倍印章叠加）。",
			TYPE_PERMANENT,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_PULL_TAB,
			LABEL_SCOPE_PULL_TAB,
			[55],
			1,
			0,
			"gold_cutter",
			1,
			2,
			Color("#ffbe3b")
		),
		_make_item(
			ID_NEAR_MISS_TAPE,
			"老千补丁胶带",
			"补丁胶带 +3",
			"消耗品（可叠加）：每次购买 +3 次充能。撕到基础奖金 $0 的听牌票时自动消耗 1 次改命：80% 贴出 $12 安慰奖，20% 以假乱真暴击 $40（可吃切割、保底与双倍印章）。",
			TYPE_CONSUMABLE,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_PULL_TAB,
			LABEL_SCOPE_PULL_TAB,
			[25],
			999,
			3,
			"near_miss_tape",
			1,
			0,
			Color("#ffca28")
		),
		_make_item(
			ID_LUCKY_MAGNET,
			"灌铅吸金磁铁",
			"吸金磁铁",
			"售货机优势抽牌升级：Lv1 每次出票 18% 概率、Lv2 35% 概率额外检视盒内 1 张余票并择高抽出，严格票盒守恒并与扫描仪同步。",
			TYPE_TIERED,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_PULL_TAB,
			LABEL_SCOPE_PULL_TAB,
			[45, 95],
			2,
			0,
			"lucky_magnet",
			1,
			1,
			Color("#45f2ff")
		),
		# 下层：赌场老虎机专精池（5 款）
		_make_item(
			ID_SLOT_TURBO_MOTOR,
			"涡轮加速马达",
			"涡轮马达",
			"滚轮旋转与停顿节奏提速 40%；且小额中奖（≤ 注额×3）有 30% 概率触发「超频复算」，奖金 ×1.5（向上取整，可与连黑保底/双倍印章叠加）。",
			TYPE_PERMANENT,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_SLOT_MACHINE,
			LABEL_SCOPE_SLOT_MACHINE,
			[55],
			1,
			0,
			"slot_turbo_motor",
			1,
			0,
			Color("#ff6b4a")
		),
		_make_item(
			ID_SLOT_WEIGHTED_LEVER,
			"配重铅芯拉杆",
			"配重拉杆",
			"右侧摇杆球头升级为鎏金重球；所有包含 2X WILD 百搭的中奖线倍率升级为 ×3（双百搭 ×9），大幅拉高五线爆奖天花板。",
			TYPE_PERMANENT,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_SLOT_MACHINE,
			LABEL_SCOPE_SLOT_MACHINE,
			[65],
			1,
			0,
			"slot_weighted_lever",
			1,
			1,
			Color("#ffd54f")
		),
		_make_item(
			ID_SLOT_MAGNETIC_BRAKE,
			"磁力滚轴刹车",
			"磁力刹车",
			"在滚轮腔外挂电磁制动线圈：Lv1 18% 概率、Lv2 35% 概率在每次旋转时额外模拟一组停轴结果并择高输出。",
			TYPE_TIERED,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_SLOT_MACHINE,
			LABEL_SCOPE_SLOT_MACHINE,
			[50, 105],
			2,
			0,
			"slot_magnetic_brake",
			1,
			2,
			Color("#45f2ff")
		),
		_make_item(
			ID_SLOT_HEAT_SENSOR,
			"热机频谱探测仪",
			"热机探测仪",
			"机台顶部外挂频谱指示仪，实时显示当前有效期望 RTP% 与近期命中率，并解锁 $10「冷机退火」键（下一转 3 选 1 择高热机爆发）。",
			TYPE_PERMANENT,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_SLOT_MACHINE,
			LABEL_SCOPE_SLOT_MACHINE,
			[50],
			1,
			0,
			"slot_heat_sensor",
			1,
			0,
			Color("#ff2e63")
		),
		_make_item(
			ID_SLOT_LUCKY_OIL,
			"幸运润滑油",
			"幸运润滑油 +3",
			"消耗品（可叠加）：每次购买 +3 次充能。当本轮未中奖且前两轴触发高奖听牌（777/2X/钻石）时，自动消耗 1 次触发第 3 轴免费轻推重转！",
			TYPE_CONSUMABLE,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_SLOT_MACHINE,
			LABEL_SCOPE_SLOT_MACHINE,
			[30],
			999,
			3,
			"slot_lucky_oil",
			1,
			1,
			Color("#ffbe3b")
		),
	]
	for item: ShopItemData in defs:
		_cached_items.append(item)
		_cached_by_id[item.item_id] = item


static func _make_item(
	item_id: String,
	display_name: String,
	short_label: String,
	description: String,
	item_type: String,
	scope: String,
	game_id: String,
	scope_label: String,
	prices: Array[int],
	max_level: int,
	charge_grant: int,
	mesh_type: String,
	shelf_row: int,
	shelf_slot: int,
	accent_color: Color
) -> ShopItemData:
	var data: ShopItemData = ShopItemData.new()
	data.item_id = item_id
	data.display_name = display_name
	data.short_label = short_label
	data.description = description
	data.item_type = item_type
	data.scope = scope
	data.game_id = game_id
	data.scope_label = scope_label
	data.prices = prices
	data.max_level = max_level
	data.charge_grant = charge_grant
	data.mesh_type = mesh_type
	data.shelf_row = shelf_row
	data.shelf_slot = shelf_slot
	data.accent_color = accent_color
	return data
