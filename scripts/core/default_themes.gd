extends RefCounted
class_name DefaultThemes

static func create_all() -> Array[TicketThemeData]:
	var themes: Array[TicketThemeData] = []
	themes.append(create_karrots())
	themes.append(create_brew_pub_joe())
	themes.append(create_one_nation_one_flag())
	return themes

static func create_karrots() -> TicketThemeData:
	var theme: TicketThemeData = TicketThemeData.new()
	theme.theme_id = "karrots"
	theme.display_name = "蔬菜兄弟"
	theme.price = 1
	# 保持 $500/$500/$100/$25 原版奖金档位与符号不变，按 3000 张（15 摞 × 200 张）母池优化 $25 中奖张数，
	# 使理论 RTP 严格等于 95.00%（$2,850/$3,000），中奖率提升至 2.43%（73/3000）。
	theme.total_tickets = 3000
	theme.window_count = 1
	theme.primary_color = Color("#f47b20")
	theme.accent_color = Color("#6eae3e")
	theme.symbols = ["pickle", "onion", "tomato", "garlic"]
	theme.prize_tiers = [
		_tier(500, 1, "pickle", true, "$500 酸黄瓜"),
		_tier(500, 1, "onion", true, "$500 洋葱"),
		_tier(100, 1, "tomato"),
		_tier(25, 70, "garlic"),
	]
	return theme

static func create_brew_pub_joe() -> TicketThemeData:
	var theme: TicketThemeData = TicketThemeData.new()
	theme.theme_id = "brew_pub_joe"
	theme.display_name = "啤酒屋乔"
	theme.price = 1
	# 保留原版 Brew Pub Joe（Form 071JL）$550/$450/$350/$250/$150/$100/$50/$25 全部 8 档奖金，
	# 按 4000 张（20 摞 × 200 张）母池优化低档 $25 张数，理论 RTP 严格等于 95.00%（$3,800/$4,000），
	# 中奖率提升至 2.08%（83/4000）。
	theme.total_tickets = 4000
	theme.window_count = 5
	theme.primary_color = Color("#e8a822")
	theme.accent_color = Color("#272d78")
	theme.symbols = [
		"multi_550",
		"multi_450",
		"multi_350",
		"multi_250",
		"beer_mug",
		"beer_barrel",
		"bottle_cap",
		"red_star",
	]
	theme.prize_tiers = [
		_tier(550, 1, "multi_550", true, "$550 满杯大奖"),
		_tier(450, 1, "multi_450", true, "$450 豪饮大奖"),
		_tier(350, 1, "multi_350", true, "$350 畅饮大奖"),
		_tier(250, 1, "multi_250", true, "$250 双倍畅饮"),
		_tier(150, 1, "beer_mug", false, "$150 啤酒大杯"),
		_tier(100, 1, "beer_barrel", false, "$100 橡木酒桶"),
		_tier(50, 1, "bottle_cap", false, "$50 啤酒瓶盖"),
		_tier(25, 76, "red_star", false, "$25 红星三连号"),
	]
	return theme

static func create_one_nation_one_flag() -> TicketThemeData:
	var theme: TicketThemeData = TicketThemeData.new()
	theme.theme_id = "one_nation_one_flag"
	theme.display_name = "一国一旗"
	theme.price = 1
	# 还原原版 One Nation, One Flag（Lancaster Bingo / Capital Game Mfg. Form 1T04）全部 7 档奖金与符号，
	# 精简至 6000 张（30 摞 × 200 张）单窗拉片并最大化低档 $10/$20 命中率，
	# 理论 RTP 严格等于 95.00%（$5,700/$6,000），中奖率提升至 7.00%（420/6000）。
	theme.total_tickets = 6000
	theme.window_count = 1
	theme.primary_color = Color("#cc1a21")
	theme.accent_color = Color("#163578")
	theme.symbols = [
		"flag_500",
		"last_sale_500",
		"eagle_200",
		"liberty_100",
		"progressive_100",
		"star_20",
		"stripe_10",
	]
	theme.prize_tiers = [
		_tier(500, 1, "flag_500", true, "$500 星条头奖"),
		_tier(500, 1, "last_sale_500", true, "$500 压轴大奖"),
		_tier(200, 1, "eagle_200", true, "$200 白头鹰奖"),
		_tier(100, 1, "liberty_100", false, "$100 自由钟奖"),
		_tier(100, 1, "progressive_100", false, "$100 累积奖池"),
		_tier(20, 15, "star_20", false, "$20 星徽奖"),
		_tier(10, 400, "stripe_10", false, "$10 幸运奖"),
	]
	return theme

static func _tier(
	payout: int,
	count: int,
	symbol: String,
	jackpot: bool = false,
	name_override: String = ""
) -> PrizeTier:
	var tier: PrizeTier = PrizeTier.new()
	tier.tier_name = name_override if not name_override.is_empty() else "$%d" % payout
	tier.payout = payout
	tier.ticket_count = count
	tier.symbol_id = symbol
	tier.is_jackpot = jackpot
	return tier
