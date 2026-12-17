extends RefCounted
class_name DefaultThemes

static func create_all() -> Array[TicketThemeData]:
	var themes: Array[TicketThemeData] = []
	themes.append(create_karrots())
	themes.append(create_gold_rush())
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

static func create_gold_rush() -> TicketThemeData:
	var theme: TicketThemeData = TicketThemeData.new()
	theme.theme_id = "gold_rush"
	theme.display_name = "黄金矿工"
	theme.price = 2
	# 保持各档奖金不变，提高中小奖张数（70/300 = 23.33%，理论 RTP 96.67%）。
	theme.total_tickets = 300
	theme.window_count = 3
	theme.primary_color = Color("#d59a1f")
	theme.accent_color = Color("#4d3620")
	theme.symbols = ["gold", "pickaxe", "gem", "mine_cart", "lantern"]
	theme.prize_tiers = [
		_tier(200, 1, "gold", true),
		_tier(50, 2, "gem"),
		_tier(25, 4, "pickaxe"),
		_tier(5, 18, "lantern"),
		_tier(2, 45, "mine_cart"),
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
