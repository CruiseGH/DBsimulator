extends RefCounted
class_name DefaultThemes

static func create_all() -> Array[TicketThemeData]:
	var themes: Array[TicketThemeData] = []
	themes.append(create_karrots())
	themes.append(create_brew_pub_joe())
	themes.append(create_royal_five())
	return themes

static func create_karrots() -> TicketThemeData:
	var theme: TicketThemeData = TicketThemeData.new()
	theme.theme_id = "karrots"
	theme.display_name = "蔬菜兄弟"
	theme.price = 1
	# 保持 $500/$500/$100/$25 奖金档位不变，增加 $25 中奖张数以提升中奖率（32/2000 = 1.60%，理论 RTP 95.00%）。
	theme.total_tickets = 2000
	theme.window_count = 1
	theme.primary_color = Color("#f47b20")
	theme.accent_color = Color("#6eae3e")
	theme.symbols = ["pickle", "onion", "tomato", "garlic"]
	theme.prize_tiers = [
		_tier(500, 1, "pickle", true, "$500 酸黄瓜"),
		_tier(500, 1, "onion", true, "$500 洋葱"),
		_tier(100, 2, "tomato"),
		_tier(25, 28, "garlic"),
	]
	return theme

static func create_brew_pub_joe() -> TicketThemeData:
	var theme: TicketThemeData = TicketThemeData.new()
	theme.theme_id = "brew_pub_joe"
	theme.display_name = "啤酒屋乔"
	theme.price = 1
	# 保留原版 Brew Pub Joe（Form 071JL）$550/$450/$350/$250/$150/$100/$50/$25 全部 8 档奖金，
	# 按 4000 张（20 摞 × 200 张）母池等比缩放并微调 $25 张数（43/4000 = 1.08%，理论 RTP 95.00%）。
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
		_tier(150, 4, "beer_mug", false, "$150 啤酒大杯"),
		_tier(100, 8, "beer_barrel", false, "$100 橡木酒桶"),
		_tier(50, 5, "bottle_cap", false, "$50 啤酒瓶盖"),
		_tier(25, 22, "red_star", false, "$25 红星三连号"),
	]
	return theme

static func create_royal_five() -> TicketThemeData:
	var theme: TicketThemeData = TicketThemeData.new()
	theme.theme_id = "royal_five"
	theme.display_name = "至尊五连"
	theme.price = 5
	# 保持各档奖金不变，提高中小奖张数（44/200 = 22.00%，理论 RTP 95.00%）。
	theme.total_tickets = 200
	theme.window_count = 5
	theme.primary_color = Color("#512b75")
	theme.accent_color = Color("#f0c84b")
	theme.symbols = ["crown", "diamond", "ruby", "scepter", "star"]
	theme.prize_tiers = [
		_tier(500, 1, "crown", true),
		_tier(100, 1, "diamond"),
		_tier(50, 2, "ruby"),
		_tier(10, 10, "scepter"),
		_tier(5, 30, "star"),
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
