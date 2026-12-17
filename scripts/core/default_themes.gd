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
	# 保留原版 $500/$500/$100/$25 奖金档位，按 2000 张（10 摞 × 200 张）母池低概率派奖，理论 RTP 73.75%。
	theme.total_tickets = 2000
	theme.window_count = 1
	theme.primary_color = Color("#f47b20")
	theme.accent_color = Color("#6eae3e")
	theme.symbols = ["pickle", "onion", "tomato", "garlic"]
	theme.prize_tiers = [
		_tier(500, 1, "pickle", true, "$500 酸黄瓜"),
		_tier(500, 1, "onion", true, "$500 洋葱"),
		_tier(100, 2, "tomato"),
		_tier(25, 11, "garlic"),
	]
	return theme

static func create_gold_rush() -> TicketThemeData:
	var theme: TicketThemeData = TicketThemeData.new()
	theme.theme_id = "gold_rush"
	theme.display_name = "黄金矿工"
	theme.price = 2
	theme.total_tickets = 300
	theme.window_count = 3
	theme.primary_color = Color("#d59a1f")
	theme.accent_color = Color("#4d3620")
	theme.symbols = ["gold", "pickaxe", "gem", "mine_cart", "lantern"]
	theme.prize_tiers = [
		_tier(200, 1, "gold", true),
		_tier(50, 2, "gem"),
		_tier(25, 4, "pickaxe"),
		_tier(5, 12, "lantern"),
		_tier(2, 16, "mine_cart"),
	]
	return theme

static func create_royal_five() -> TicketThemeData:
	var theme: TicketThemeData = TicketThemeData.new()
	theme.theme_id = "royal_five"
	theme.display_name = "至尊五连"
	theme.price = 5
	theme.total_tickets = 200
	theme.window_count = 5
	theme.primary_color = Color("#512b75")
	theme.accent_color = Color("#f0c84b")
	theme.symbols = ["crown", "diamond", "ruby", "scepter", "star"]
	theme.prize_tiers = [
		_tier(500, 1, "crown", true),
		_tier(100, 1, "diamond"),
		_tier(50, 2, "ruby"),
		_tier(10, 6, "scepter"),
		_tier(5, 12, "star"),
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
