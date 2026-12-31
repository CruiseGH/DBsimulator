extends RefCounted
class_name ShopCatalog

## 黑市保险柜商品目录：集中定义 20 款道具（上层通用 5 选 3，下层按当前玩法专精 5 选 3）。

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
const GAME_ID_TABLE_GAME: String = "table_game"

const LABEL_SCOPE_GLOBAL: String = "全馆通用"
const LABEL_SCOPE_PULL_TAB: String = "撕撕乐专精"
const LABEL_SCOPE_SLOT_MACHINE: String = "老虎机专精"
const LABEL_SCOPE_TABLE_GAME: String = "黑市筹码桌专精"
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
const ID_BJ_UV_LAMP: String = "bj_uv_lamp"
const ID_BJ_CARD_COUNTER: String = "bj_card_counter"
const ID_BJ_SLEEVE_SWAP: String = "bj_sleeve_swap"
const ID_BJ_GOLDEN_CHIP: String = "bj_golden_chip"
const ID_BJ_MAGNETIC_SHOE: String = "bj_magnetic_shoe"

const VIP_CASHOUT_THRESHOLD: int = 100
const VIP_CASHOUT_BONUS_RATE: float = 0.12
const FORCE_RELOAD_COST: int = 5

const SPEED_CUTTER_CRIT_MAX_PAYOUT: int = 25
const SPEED_CUTTER_CRIT_CHANCE: float = 0.35
const SPEED_CUTTER_CRIT_MULTIPLIER: float = 1.5

const HIGH_BILL_BONUS_THRESHOLD: int = 100
const HIGH_BILL_BONUS_CREDIT: int = 8

const NEAR_MISS_TAPE_CRIT_CHANCE: float = 0.25
const NEAR_MISS_TAPE_CRIT_PAYOUT: int = 30
const NEAR_MISS_TAPE_BASE_PAYOUT: int = 10

const LUCKY_MAGNET_ADVANTAGE_LV1: float = 0.18
const LUCKY_MAGNET_ADVANTAGE_LV2: float = 0.35

const COLD_STREAK_STEP: int = 10
const COLD_STREAK_MAX_STACKS: int = 10
const COLD_STREAK_BONUS_PER_STACK: float = 0.10

const CASHOUT_DICE_WIN_CHANCE: float = 0.50
const CASHOUT_DICE_WIN_MULTIPLIER: float = 1.85
const CASHOUT_DICE_LOSE_MULTIPLIER: float = 0.30

const SLOT_TURBO_CRIT_CHANCE: float = 0.30
const SLOT_TURBO_CRIT_MULTIPLIER: float = 1.5
const SLOT_TURBO_MAX_BET_MULT: int = 3
const SLOT_MAGNETIC_BRAKE_LV1: float = 0.18
const SLOT_MAGNETIC_BRAKE_LV2: float = 0.35
const SLOT_HEAT_ANNEAL_COST: int = 10

const BJ_MAGNETIC_SHOE_LV1: float = 0.18
const BJ_MAGNETIC_SHOE_LV2: float = 0.35
const BJ_FORCE_RESHUFFLE_COST: int = 10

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
			return {"tickets_required": 32, "rebate_amount": 6}
		2:
			return {"tickets_required": 25, "rebate_amount": 7}
		_:
			return {"tickets_required": 40, "rebate_amount": 5}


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


static func get_bj_magnetic_shoe_chance(upgrade_level: int) -> float:
	match upgrade_level:
		1:
			return BJ_MAGNETIC_SHOE_LV1
		2:
			return BJ_MAGNETIC_SHOE_LV2
		_:
			return BJ_MAGNETIC_SHOE_LV2 if upgrade_level > 2 else 0.0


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
			"单次兑奖满 $100，额外多送总奖金的 12% 作为现金返利，零头向上取整。",
			TYPE_PERMANENT,
			SCOPE_GLOBAL,
			GAME_ID_ALL,
			LABEL_SCOPE_GLOBAL,
			[140],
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
			"在兑奖台按 G 掷骰：把待兑奖金和 VIP 返利合并计算，50% 概率变为 1.85 倍，50% 概率变为 0.30 倍，零头向上取整。",
			TYPE_PERMANENT,
			SCOPE_GLOBAL,
			GAME_ID_ALL,
			LABEL_SCOPE_GLOBAL,
			[95],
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
			"每次购买加 3 次充能（可叠加）。每次中奖自动消耗 1 次让奖金翻倍，未中奖不消耗。",
			TYPE_CONSUMABLE,
			SCOPE_GLOBAL,
			GAME_ID_ALL,
			LABEL_SCOPE_GLOBAL,
			[75],
			999,
			3,
			"double_stamp",
			0,
			2,
			Color("#ff4769")
		),
		_make_item(
			ID_COLD_STREAK_POLICY,
			"连输加奖保险单",
			"连输保险单",
			"每连输 10 局，下次中奖奖金多加 10%，最高 +100%（翻倍）；零头向上取整，中奖后清零重计。",
			TYPE_PERMANENT,
			SCOPE_GLOBAL,
			GAME_ID_ALL,
			LABEL_SCOPE_GLOBAL,
			[55],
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
			"解锁 $100 投钞键。每投一张 $100，机台额外多送 $8，共到账 $108 机台额度。",
			TYPE_PERMANENT,
			SCOPE_GLOBAL,
			GAME_ID_ALL,
			LABEL_SCOPE_GLOBAL,
			[120],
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
			"显示每盒剩余大奖数与本盒剩余返还率（剩余奖池÷剩余票面，如 RTP 95%≈每花 $100 理论返 $95）。大奖出完标红，可花 $5 现金换新盒。",
			TYPE_PERMANENT,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_PULL_TAB,
			LABEL_SCOPE_PULL_TAB,
			[45],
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
			"点回收碗把废票换成现金：未升级 40 张返 $5，Lv.1 降为 32 张返 $6，Lv.2 降为 25 张返 $7。",
			TYPE_TIERED,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_PULL_TAB,
			LABEL_SCOPE_PULL_TAB,
			[50, 130],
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
			"连撕间隔与送票、收票耗时缩短 38%；小奖（按加奖前 ≤$25 判定）有 35% 概率变为 1.5 倍，零头向上取整。",
			TYPE_PERMANENT,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_PULL_TAB,
			LABEL_SCOPE_PULL_TAB,
			[65],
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
			"每卷 3 次充能（可叠加）。整张未中奖且某行差一格中奖（前两格同为头奖图案、第三格不同）时，自动消耗 1 次改判中奖：75% 得 $10，25% 得 $30。",
			TYPE_CONSUMABLE,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_PULL_TAB,
			LABEL_SCOPE_PULL_TAB,
			[45],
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
			"盒内至少剩 2 张时，每次出票有概率免费多抽 1 张并只留奖金较高的那张（另一张放回盒内）：Lv.1 18%，Lv.2 35%。",
			TYPE_TIERED,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_PULL_TAB,
			LABEL_SCOPE_PULL_TAB,
			[45, 110],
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
			"可切换高速（转动耗时少 40%）或原速；两档均生效：原奖金 ≤ 下注 3 倍时，有 30% 概率变为 1.5 倍，零头向上取整。",
			TYPE_PERMANENT,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_SLOT_MACHINE,
			LABEL_SCOPE_SLOT_MACHINE,
			[95],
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
			"按按钮或拉杆均生效：百搭 WILD 2×→3×（1 个乘 3、2 个乘 9），但 3 个 WILD 固定赔该线下注 115×，不乘 27。",
			TYPE_PERMANENT,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_SLOT_MACHINE,
			LABEL_SCOPE_SLOT_MACHINE,
			[125],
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
			"每转 Lv.1 18% / Lv.2 35% 概率免费多抽一组取更高奖（只有抽到更高才亮“磁刹择高”并闪光夹紧）；手动急停仅加快停转，不触发也不消耗概率。",
			TYPE_TIERED,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_SLOT_MACHINE,
			LABEL_SCOPE_SLOT_MACHINE,
			[90, 195],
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
			"显示当前连输次数，解锁“三选一加抽（退火）”：下转另付 $10 现金多抽 2 组、3 组取最高，不保证中奖；再按可取消，换台自动取消。",
			TYPE_PERMANENT,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_SLOT_MACHINE,
			LABEL_SCOPE_SLOT_MACHINE,
			[100],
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
			"每瓶 3 次充能（可叠加）。开阀后若整局未中奖且同线差一格中奖（前两轴为双钻石或 777/百搭组合），自动消耗 1 次免费补转第三轴，仍可能落空。",
			TYPE_CONSUMABLE,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_SLOT_MACHINE,
			LABEL_SCOPE_SLOT_MACHINE,
			[55],
			999,
			3,
			"slot_lucky_oil",
			1,
			1,
			Color("#ffbe3b")
		),
		# 下层：黑市筹码桌专精池（5 款）
		_make_item(
			ID_BJ_UV_LAMP,
			"UV 透视灯",
			"UV 透视灯",
			"在赌桌上方架设紫光透视灯，牌局全程常亮显露庄家暗牌的点数与花色。",
			TYPE_PERMANENT,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_TABLE_GAME,
			LABEL_SCOPE_TABLE_GAME,
			[135],
			1,
			0,
			"bj_uv_lamp",
			1,
			0,
			Color("#b86bff")
		),
		_make_item(
			ID_BJ_CARD_COUNTER,
			"脉冲记牌器",
			"脉冲记牌器",
			"实时显示 6 副牌靴 Hi-Lo 真数与高牌占比，并解锁中槽机台 $10 强制洗新靴按键。",
			TYPE_PERMANENT,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_TABLE_GAME,
			LABEL_SCOPE_TABLE_GAME,
			[115],
			1,
			0,
			"bj_card_counter",
			1,
			1,
			Color("#55ffda")
		),
		_make_item(
			ID_BJ_SLEEVE_SWAP,
			"袖口藏牌器",
			"袖口藏牌 +3",
			"每套 3 次充能（可叠加）。开启桌边 AUTO 开关后，要牌或加倍爆牌瞬间自动消耗 1 次，从剩余牌靴偷换一张最贴近 21 点且不爆的牌。",
			TYPE_CONSUMABLE,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_TABLE_GAME,
			LABEL_SCOPE_TABLE_GAME,
			[85],
			999,
			3,
			"bj_sleeve_swap",
			1,
			2,
			Color("#ff6b6b")
		),
		_make_item(
			ID_BJ_GOLDEN_CHIP,
			"赌王金筹",
			"赌王金筹",
			"天牌 Blackjack 赔率由 3:2 提升至 2:1（桌布烫金标识同步升级），并解锁任意手牌与分牌后加倍（DAS）。",
			TYPE_PERMANENT,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_TABLE_GAME,
			LABEL_SCOPE_TABLE_GAME,
			[165],
			1,
			0,
			"bj_golden_chip",
			1,
			0,
			Color("#ffd54f")
		),
		_make_item(
			ID_BJ_MAGNETIC_SHOE,
			"磁控发牌靴",
			"磁控发牌靴",
			"玩家要牌或加倍时有概率暗中窥视牌靴顶 2 张择优发牌，另一张放回靴内保持 312 张守恒：Lv.1 18%，Lv.2 35%。",
			TYPE_TIERED,
			SCOPE_GAME_SPECIFIC,
			GAME_ID_TABLE_GAME,
			LABEL_SCOPE_TABLE_GAME,
			[120, 240],
			2,
			0,
			"bj_magnetic_shoe",
			1,
			1,
			Color("#45f2ff")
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
