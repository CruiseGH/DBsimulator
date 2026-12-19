extends RefCounted
class_name ShopCatalog

## 黑市保险柜商品目录：集中定义首批 6 款高感知黑市道具/升级。

const TYPE_PERMANENT: String = "permanent"
const TYPE_TIERED: String = "tiered"
const TYPE_CONSUMABLE: String = "consumable"

const ID_DEAL_SCANNER: String = "deal_scanner"
const ID_PITY_BOWL_UPGRADE: String = "pity_bowl_upgrade"
const ID_SPEED_CUTTER: String = "speed_cutter"
const ID_VIP_CASHOUT_CARD: String = "vip_cashout_card"
const ID_DOUBLE_STAMP: String = "double_stamp"
const ID_HIGH_BILL_MODULE: String = "high_bill_module"

const VIP_CASHOUT_THRESHOLD: int = 150
const VIP_CASHOUT_BONUS_RATE: float = 0.15
const FORCE_RELOAD_COST: int = 5


class ShopItemData extends RefCounted:
	var item_id: String = ""
	var display_name: String = ""
	var short_label: String = ""
	var description: String = ""
	var item_type: String = TYPE_PERMANENT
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


static func get_all_items() -> Array[ShopItemData]:
	_ensure_initialized()
	return _cached_items


static func get_item(item_id: String) -> ShopItemData:
	_ensure_initialized()
	return _cached_by_id.get(item_id) as ShopItemData


static func has_item(item_id: String) -> bool:
	_ensure_initialized()
	return _cached_by_id.has(item_id)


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


static func _ensure_initialized() -> void:
	if not _cached_items.is_empty():
		return
	var defs: Array[ShopItemData] = [
		_make_item(
			ID_DEAL_SCANNER,
			"票仓扫描仪",
			"票仓扫描仪",
			"在售货机每列实时透视剩余大奖数与盒子估算 RTP%，大奖抽空标红警报，并解锁 $5 强制换新盒按钮。",
			TYPE_PERMANENT,
			[80],
			1,
			0,
			"scanner",
			0,
			0,
			Color("#55ffda")
		),
		_make_item(
			ID_PITY_BOWL_UPGRADE,
			"回收碗扩容套件",
			"回收碗升级",
			"强化桌侧废票回收碗：Lv1 降至 30张/$12，Lv2 降至 20张/$15，并点亮黄铜光环纹饰。",
			TYPE_TIERED,
			[60, 140],
			2,
			0,
			"bowl_kit",
			0,
			1,
			Color("#ffd54f")
		),
		_make_item(
			ID_SPEED_CUTTER,
			"镀金拆票刀",
			"镀金拆票刀",
			"大幅加速撕票桌的快撕、连撕与发票收票飞行节奏（间隔缩短约 38%），海量开票更丝滑。",
			TYPE_PERMANENT,
			[90],
			1,
			0,
			"gold_cutter",
			0,
			2,
			Color("#ffbe3b")
		),
		_make_item(
			ID_VIP_CASHOUT_CARD,
			"VIP 叠兑返利卡",
			"VIP 返利卡",
			"在兑奖台单次一次性兑现总额 ≥ $150 时，额外发放 +15% 现金返利（向上取整）。",
			TYPE_PERMANENT,
			[120],
			1,
			0,
			"vip_card",
			1,
			0,
			Color("#d95bff")
		),
		_make_item(
			ID_DOUBLE_STAMP,
			"狂热双倍印章",
			"双倍印章 +5",
			"消耗品（可叠加）：每次购买 +5 张充能。撕完结算每张票消耗 1 点充能，若该票中奖则奖金 ×2！",
			TYPE_CONSUMABLE,
			[45],
			999,
			5,
			"double_stamp",
			1,
			1,
			Color("#ff4769")
		),
		_make_item(
			ID_HIGH_BILL_MODULE,
			"大面额验钞模块",
			"大面额验钞",
			"升级售货机纸币校验器，新增 $100 大面额快捷投钞键，并点亮验钞器专属金色状态灯。",
			TYPE_PERMANENT,
			[100],
			1,
			0,
			"high_bill",
			1,
			2,
			Color("#7cff9b")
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
	data.prices = prices
	data.max_level = max_level
	data.charge_grant = charge_grant
	data.mesh_type = mesh_type
	data.shelf_row = shelf_row
	data.shelf_slot = shelf_slot
	data.accent_color = accent_color
	return data
