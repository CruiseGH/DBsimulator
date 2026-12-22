extends RefCounted
class_name ScratchThemes

## 3 款高面额刮刮乐主题配置与奖池档位表（整卷理论基础 RTP 严格落在 95.0% ~ 96.0%）：
## 1) $5 翡翠幸运星（emerald_luck，最高 $1,000，RTP 95.50%）
## 2) $10 黄金倍增王（gold_multiplier，最高 $2,500，RTP 95.50%）
## 3) $20 黑金大满贯（black_diamond_vip，最高 $10,000，RTP 95.80%）

const ID_EMERALD_LUCK: String = "emerald_luck"
const ID_GOLD_MULTIPLIER: String = "gold_multiplier"
const ID_BLACK_DIAMOND_VIP: String = "black_diamond_vip"


class ScratchPrizeTier extends RefCounted:
	var tier_name: String = ""
	var payout: int = 0
	var card_count: int = 0
	var is_jackpot: bool = false
	var allowed_multipliers: Array[int] = [1]
	var allow_bonus: bool = false

	func _init(
		p_payout: int = 0,
		p_card_count: int = 0,
		p_is_jackpot: bool = false,
		p_tier_name: String = "",
		p_multipliers: Array[int] = [],
		p_allow_bonus: bool = false
	) -> void:
		payout = maxi(0, p_payout)
		card_count = maxi(0, p_card_count)
		is_jackpot = p_is_jackpot
		tier_name = p_tier_name if not p_tier_name.is_empty() else "$%d" % payout
		if not p_multipliers.is_empty():
			allowed_multipliers = p_multipliers.duplicate()
		else:
			allowed_multipliers = [1]
		allow_bonus = p_allow_bonus


class ScratchThemeData extends RefCounted:
	var theme_id: String = ""
	var display_name: String = ""
	var subtitle: String = ""
	var price: int = 5
	var top_prize: int = 1000
	var roll_size: int = 1000
	var winning_number_count: int = 2
	var player_spot_count: int = 6
	var has_bonus_zone: bool = false
	var has_multiplier_zone: bool = false
	var multiplier_options: Array[int] = [1]
	var decoy_prizes: Array[int] = []
	var primary_color: Color = Color("#13885c")
	var accent_color: Color = Color("#ffd24c")
	var foil_color: Color = Color("#cdd4de")
	var prize_tiers: Array[ScratchPrizeTier] = []

	func get_total_roll_cost() -> int:
		return roll_size * price

	func get_total_roll_payout() -> int:
		var total: int = 0
		for tier: ScratchPrizeTier in prize_tiers:
			total += tier.payout * tier.card_count
		return total

	func get_theoretical_rtp() -> float:
		var cost: int = get_total_roll_cost()
		if cost <= 0:
			return 0.0
		return (float(get_total_roll_payout()) / float(cost)) * 100.0


static func create_all() -> Array[ScratchThemeData]:
	return [
		create_emerald_luck(),
		create_gold_multiplier(),
		create_black_diamond_vip(),
	]


static func get_by_id(theme_id: String) -> ScratchThemeData:
	match theme_id:
		ID_EMERALD_LUCK:
			return create_emerald_luck()
		ID_GOLD_MULTIPLIER:
			return create_gold_multiplier()
		ID_BLACK_DIAMOND_VIP:
			return create_black_diamond_vip()
		_:
			return create_emerald_luck()


static func create_emerald_luck() -> ScratchThemeData:
	var theme: ScratchThemeData = ScratchThemeData.new()
	theme.theme_id = ID_EMERALD_LUCK
	theme.display_name = "翡翠幸运星"
	theme.subtitle = "EMERALD LUCK"
	theme.price = 5
	theme.top_prize = 1000
	theme.roll_size = 1000
	theme.winning_number_count = 2
	theme.player_spot_count = 6
	theme.has_bonus_zone = false
	theme.has_multiplier_zone = false
	theme.multiplier_options = [1]
	theme.decoy_prizes = [5, 10, 15, 25, 50, 100, 250, 1000]
	theme.primary_color = Color("#107855")
	theme.accent_color = Color("#ffd554")
	theme.foil_color = Color("#cfd8dd")
	# 总成本 $5,000；总派奖 $4,775 -> 理论基础 RTP = 95.50%
	theme.prize_tiers = [
		ScratchPrizeTier.new(1000, 1, true, "$1,000 翡翠头奖"),
		ScratchPrizeTier.new(250, 2, false, "$250 翠星大奖"),
		ScratchPrizeTier.new(100, 4, false, "$100 幸运星"),
		ScratchPrizeTier.new(50, 8, false, "$50 翡翠奖"),
		ScratchPrizeTier.new(25, 18, false, "$25 绿钻奖"),
		ScratchPrizeTier.new(15, 35, false, "$15 三倍返奖"),
		ScratchPrizeTier.new(10, 70, false, "$10 双倍返奖"),
		ScratchPrizeTier.new(5, 160, false, "$5 回本奖"),
	]
	return theme


static func create_gold_multiplier() -> ScratchThemeData:
	var theme: ScratchThemeData = ScratchThemeData.new()
	theme.theme_id = ID_GOLD_MULTIPLIER
	theme.display_name = "黄金倍增王"
	theme.subtitle = "GOLD MULTIPLIER"
	theme.price = 10
	theme.top_prize = 2500
	theme.roll_size = 1000
	theme.winning_number_count = 3
	theme.player_spot_count = 8
	theme.has_bonus_zone = false
	theme.has_multiplier_zone = true
	theme.multiplier_options = [1, 2, 5]
	theme.decoy_prizes = [10, 20, 25, 50, 100, 250, 500, 2500]
	theme.primary_color = Color("#a87018")
	theme.accent_color = Color("#ffe066")
	theme.foil_color = Color("#dfc990")
	# 总成本 $10,000；总派奖 $9,550 -> 理论基础 RTP = 95.50%
	theme.prize_tiers = [
		ScratchPrizeTier.new(2500, 1, true, "$2,500 鎏金头奖", [5]),
		ScratchPrizeTier.new(500, 2, false, "$500 黄金大奖", [2, 5]),
		ScratchPrizeTier.new(200, 5, false, "$200 倍增奖", [2, 5]),
		ScratchPrizeTier.new(100, 10, false, "$100 金砖奖", [1, 2, 5]),
		ScratchPrizeTier.new(50, 20, false, "$50 黄金奖", [1, 2, 5]),
		ScratchPrizeTier.new(30, 30, false, "$30 三倍奖", [1, 2]),
		ScratchPrizeTier.new(20, 50, false, "$20 双倍奖", [1, 2]),
		ScratchPrizeTier.new(10, 115, false, "$10 回本奖", [1]),
	]
	return theme


static func create_black_diamond_vip() -> ScratchThemeData:
	var theme: ScratchThemeData = ScratchThemeData.new()
	theme.theme_id = ID_BLACK_DIAMOND_VIP
	theme.display_name = "黑金大满贯"
	theme.subtitle = "BLACK DIAMOND VIP"
	theme.price = 20
	theme.top_prize = 10000
	theme.roll_size = 1500
	theme.winning_number_count = 4
	theme.player_spot_count = 10
	theme.has_bonus_zone = true
	theme.has_multiplier_zone = true
	theme.multiplier_options = [1, 2, 5, 10]
	theme.decoy_prizes = [20, 40, 50, 100, 200, 500, 1000, 10000]
	theme.primary_color = Color("#181c26")
	theme.accent_color = Color("#ffd559")
	theme.foil_color = Color("#d8dde8")
	# 总成本 $30,000；总派奖 $28,740 -> 理论基础 RTP = 95.80%
	theme.prize_tiers = [
		ScratchPrizeTier.new(10000, 1, true, "$10,000 黑金满贯", [10], false),
		ScratchPrizeTier.new(1000, 3, false, "$1,000 黑钻巨奖", [5, 10], false),
		ScratchPrizeTier.new(500, 6, false, "$500 尊享大奖", [2, 5, 10], false),
		ScratchPrizeTier.new(200, 15, false, "$200 黑金奖", [1, 2, 5], true),
		ScratchPrizeTier.new(100, 25, false, "$100 贵宾奖", [1, 2, 5], true),
		ScratchPrizeTier.new(50, 45, false, "$50 速赢奖", [1, 2, 5], true),
		ScratchPrizeTier.new(40, 56, false, "$40 双倍奖", [1, 2], true),
		ScratchPrizeTier.new(25, 30, false, "$25 红利奖", [1], true),
		ScratchPrizeTier.new(20, 100, false, "$20 回本奖", [1], true),
	]
	return theme
