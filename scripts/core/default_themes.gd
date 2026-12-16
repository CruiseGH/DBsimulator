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
	theme.total_tickets = 400
	theme.window_count = 1
	theme.primary_color = Color("#f47b20")
	theme.accent_color = Color("#6eae3e")
	theme.symbols = ["carrot", "corn", "pea", "tomato", "pepper"]
	theme.prize_tiers = [
		_tier(100, 1, "carrot", true),
		_tier(25, 2, "corn"),
		_tier(5, 6, "pea"),
		_tier(2, 25, "tomato"),
		_tier(1, 100, "pepper"),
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

static func _tier(payout: int, count: int, symbol: String, jackpot: bool = false) -> PrizeTier:
	var tier: PrizeTier = PrizeTier.new()
	tier.tier_name = "$%d" % payout
	tier.payout = payout
	tier.ticket_count = count
	tier.symbol_id = symbol
	tier.is_jackpot = jackpot
	return tier
