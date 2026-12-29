extends SceneTree

## 在项目目录运行 godot --headless --script res://scripts/core/test_deal_pool.gd
const Pool = preload("res://scripts/core/deal_pool.gd")

const EXPECTED_THEME_SPECS: Dictionary = {
	"karrots": {"price": 1, "total_tickets": 3000, "win_tickets": 73, "expected_payout": 2850},
	"brew_pub_joe": {"price": 1, "total_tickets": 4000, "win_tickets": 83, "expected_payout": 3800},
	"one_nation_one_flag": {"price": 1, "total_tickets": 6000, "win_tickets": 420, "expected_payout": 5700},
}

func _initialize() -> void:
	var themes: Array[TicketThemeData] = DefaultThemes.create_all()
	if themes.size() != 3 or not OS.is_debug_build():
		push_error("请用支持 assert 的 Godot 调试版本测试三套默认票种")
		quit(1)
		return
	for theme: TicketThemeData in themes:
		if not _test_box(theme):
			quit(1)
			return
	print("全部奖池自检通过")
	quit(0)

func _test_box(theme: TicketThemeData) -> bool:
	var pool: Pool = Pool.new(theme)
	assert(EXPECTED_THEME_SPECS.has(theme.theme_id), "未登记设计表的票盒: %s" % theme.theme_id)
	var spec: Dictionary = EXPECTED_THEME_SPECS[theme.theme_id] as Dictionary
	assert(theme.price == int(spec["price"]), "%s 票价应保持 $%d" % [theme.theme_id, int(spec["price"])])
	assert(
		theme.total_tickets == int(spec["total_tickets"]),
		"%s 总张数应为 %d，实际 %d" % [theme.theme_id, int(spec["total_tickets"]), theme.total_tickets]
	)
	var expected: Dictionary = {}
	var by_symbol: Dictionary = {}
	var expected_payout: int = 0
	var expected_win_tickets: int = 0
	var jackpots: int = 0
	var highest: int = 0
	for tier: PrizeTier in theme.prize_tiers:
		expected[tier.tier_name] = tier.ticket_count
		by_symbol[tier.symbol_id] = tier
		expected_payout += tier.ticket_count * tier.payout
		expected_win_tickets += tier.ticket_count
		highest = maxi(highest, tier.payout)
		if tier.is_jackpot:
			jackpots += tier.ticket_count
	assert(
		expected_win_tickets == int(spec["win_tickets"]),
		"%s 中奖张数应为 %d，实际 %d" % [theme.theme_id, int(spec["win_tickets"]), expected_win_tickets]
	)
	assert(
		expected_payout == int(spec["expected_payout"]),
		"%s 总派奖应为 $%d，实际 $%d" % [theme.theme_id, int(spec["expected_payout"]), expected_payout]
	)
	var full_rtp: float = pool.get_remaining_expected_rtp()
	assert(absf(full_rtp - 95.0) < 0.01, "%s 整盒初始理论 RTP 应严格等于 95.00%%，实际 %.4f%%" % [theme.theme_id, full_rtp])
	var full_summary: Dictionary = expected.duplicate()
	var full_jackpots: int = jackpots
	assert(pool.get_remaining_count() == theme.total_tickets)
	assert(pool.get_remaining_prizes_summary() == expected)
	assert(pool.get_remaining_jackpot_count() == jackpots)
	assert(pool.draw_tickets(0).is_empty())
	assert(pool.draw_tickets(-1).is_empty())

	var seen: Dictionary = {}
	var total: int = 0
	var paid: int = 0
	var actual_win_tickets: int = 0
	var losses: int = 0
	var near_misses: int = 0
	while total < theme.total_tickets:
		var count: int = mini(17, theme.total_tickets - total)
		var batch: Array[TicketData] = pool.draw_tickets(count)
		assert(batch.size() == count)
		total += batch.size()
		for ticket: TicketData in batch:
			assert(not seen.has(ticket.ticket_uid))
			seen[ticket.ticket_uid] = true
			assert(ticket.theme_id == theme.theme_id and ticket.price == theme.price)
			assert(ticket.windows.size() == theme.window_count)
			var ticket_paid: int = 0
			for window: Dictionary in ticket.windows:
				var symbols: Array[String] = window["symbols"]
				var payout: int = window["payout"]
				var near: bool = window["is_near_miss"]
				assert(not window["is_opened"] and symbols.size() == 3)
				for symbol: String in symbols:
					assert(theme.symbols.has(symbol))
				var triple: bool = symbols[0] == symbols[1] and symbols[1] == symbols[2]
				if payout == 0:
					losses += 1
					assert(not triple, "未中奖窗口出现三连")
					assert(near == (symbols[0] == symbols[1]))
					if near:
						var high_tier: PrizeTier = by_symbol[symbols[0]]
						assert(high_tier.payout == highest and symbols[2] != symbols[0])
						near_misses += 1
				else:
					assert(triple and not near and ticket_paid == 0)
					var prize: PrizeTier = by_symbol[symbols[0]]
					assert(payout == prize.payout)
					expected[prize.tier_name] -= 1
					assert(expected[prize.tier_name] >= 0)
					if prize.is_jackpot:
						jackpots -= 1
					ticket_paid += payout
			assert(ticket.total_payout == ticket_paid)
			if ticket_paid > 0:
				actual_win_tickets += 1
			paid += ticket_paid
		assert(pool.get_remaining_count() == theme.total_tickets - total)
		assert(pool.get_remaining_prizes_summary() == expected)
		assert(pool.get_remaining_jackpot_count() == jackpots)

	assert(total == theme.total_tickets)
	assert(paid == expected_payout)
	assert(actual_win_tickets == expected_win_tickets)
	for remaining: int in expected.values():
		assert(remaining == 0)
	assert(jackpots == 0)
	var rtp: float = 100.0 * float(expected_payout) / float(theme.price * theme.total_tickets)
	assert(absf(rtp - 95.0) < 0.01, "%s 理论 RTP 应严格等于 95.00%%，实际 %.4f%%" % [theme.theme_id, rtp])
	var hit_rate: float = 100.0 * float(actual_win_tickets) / float(total)
	print("%s  %d 张  中奖 %d 张 (命中率 %.2f%%)  派奖 $%d  Near-Miss %d/%d (%.2f%%)  理论 RTP %.2f%%" % [
		theme.display_name, total, actual_win_tickets, hit_rate, paid, near_misses, losses, 100.0 * near_misses / losses, rtp
	])

	# 从空盒连续抽过一整盒，再验证手动重置。
	var refill: Array[TicketData] = pool.draw_tickets(theme.total_tickets + 1)
	assert(refill.size() == theme.total_tickets + 1)
	assert(pool.get_remaining_count() == theme.total_tickets - 1)
	assert(not seen.has(refill[0].ticket_uid))
	pool.reset_box()
	assert(pool.get_remaining_count() == theme.total_tickets)
	assert(pool.get_remaining_prizes_summary() == full_summary)
	assert(pool.get_remaining_jackpot_count() == full_jackpots)
	return true
