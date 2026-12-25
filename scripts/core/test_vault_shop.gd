extends SceneTree

## 黑市保险柜商店、10 款黑市道具机制与「上层通用 3 槽 + 下层项目专精 3 槽」双层货架单元测试
## Run with: godot --headless --path . --script res://scripts/core/test_vault_shop.gd

const Catalog = preload("res://scripts/core/shop_catalog.gd")
const Pool = preload("res://scripts/core/deal_pool.gd")
const Props = preload("res://scripts/scene/shop_prop_builder.gd")

var _ran: bool = false


func _initialize() -> void:
	if not OS.is_debug_build():
		push_error("需要 Godot 调试版本执行 assert 测试")
		quit(1)
		return


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true

	_test_catalog()
	_test_deal_pool_rtp()
	_test_shop_purchases_and_effects()
	_test_speed_cutter_and_double_stamp_synergy()
	_test_high_bill_bonus()
	_test_near_miss_tape()
	_test_lucky_magnet_conservation_and_advantage()
	_test_cold_streak_policy()
	_test_cashout_dice()
	_test_full_combo_pipeline_and_reset()
	_test_dynamic_slots_and_refresh()
	_test_all_10_prop_models_and_vault_shop_3d()
	_test_sfx_bank()
	_test_vault_scene_nodes_in_packed_scene()

	print("黑市商店、10 款道具机制与双层作用域货架单元测试全部通过")
	quit(0)
	return true


func _make_opened_ticket(uid: int, payout: int, near_miss: bool = false) -> TicketData:
	var ticket: TicketData = TicketData.new(uid, "karrots", 1)
	if payout > 0:
		ticket.add_window(["tomato", "tomato", "tomato"], payout, false)
	elif near_miss:
		ticket.add_window(["carrot", "carrot", "onion"], 0, true)
	else:
		ticket.add_window(["pickle", "onion", "tomato"], 0, false)
	ticket.windows[0]["is_opened"] = true
	return ticket


func _test_catalog() -> void:
	var items: Array[Catalog.ShopItemData] = Catalog.get_all_items()
	assert(items.size() == 15, "商品目录总数应为 15 款（5 通用 + 5 撕撕乐 + 5 老虎机），实际 %d" % items.size())
	assert(Catalog.get_next_price(Catalog.ID_DEAL_SCANNER, 0) == 50)
	assert(Catalog.get_next_price(Catalog.ID_PITY_BOWL_UPGRADE, 0) == 40)
	assert(Catalog.get_next_price(Catalog.ID_PITY_BOWL_UPGRADE, 1) == 85)
	assert(Catalog.is_item_maxed(Catalog.ID_PITY_BOWL_UPGRADE, 2))
	assert(Catalog.get_next_price(Catalog.ID_SPEED_CUTTER, 0) == 55)
	assert(Catalog.get_next_price(Catalog.ID_VIP_CASHOUT_CARD, 0) == 75)
	assert(Catalog.VIP_CASHOUT_THRESHOLD == 100, "VIP 返利触发门槛应为 $100")
	assert(Catalog.get_next_price(Catalog.ID_DOUBLE_STAMP, 0) == 35)
	assert(Catalog.get_next_price(Catalog.ID_DOUBLE_STAMP, 15) == 35)
	assert(Catalog.get_item(Catalog.ID_DOUBLE_STAMP).charge_grant == 3)
	assert(not Catalog.is_item_maxed(Catalog.ID_DOUBLE_STAMP, 15))
	assert(Catalog.get_next_price(Catalog.ID_HIGH_BILL_MODULE, 0) == 65)
	assert(Catalog.HIGH_BILL_BONUS_CREDIT == 15)

	# 第二批 4 款道具定价与参数校验
	assert(Catalog.get_next_price(Catalog.ID_NEAR_MISS_TAPE, 0) == 25)
	assert(Catalog.get_next_price(Catalog.ID_NEAR_MISS_TAPE, 9) == 25)
	assert(Catalog.get_item(Catalog.ID_NEAR_MISS_TAPE).charge_grant == 3)
	assert(not Catalog.is_item_maxed(Catalog.ID_NEAR_MISS_TAPE, 9))
	assert(Catalog.get_next_price(Catalog.ID_LUCKY_MAGNET, 0) == 45)
	assert(Catalog.get_next_price(Catalog.ID_LUCKY_MAGNET, 1) == 95)
	assert(Catalog.is_item_maxed(Catalog.ID_LUCKY_MAGNET, 2))
	assert(absf(Catalog.get_lucky_magnet_chance(1) - 0.18) < 0.0001)
	assert(absf(Catalog.get_lucky_magnet_chance(2) - 0.35) < 0.0001)
	assert(Catalog.get_next_price(Catalog.ID_COLD_STREAK_POLICY, 0) == 45)
	assert(Catalog.is_item_maxed(Catalog.ID_COLD_STREAK_POLICY, 1))
	assert(Catalog.get_next_price(Catalog.ID_CASHOUT_DICE, 0) == 60)
	assert(Catalog.is_item_maxed(Catalog.ID_CASHOUT_DICE, 1))

	assert(Catalog.SHOP_TOP_SLOT_COUNT == 3)
	assert(Catalog.SHOP_BOTTOM_SLOT_COUNT == 3)
	assert(Catalog.SHOP_SLOT_COUNT == 6)
	assert(Catalog.SHOP_REFRESH_BASE_COST == 10)
	assert(Catalog.SHOP_REFRESH_STEP_COST == 5)
	assert(Catalog.SHOP_REFRESH_MAX_COST == 30)

	# 作用域分级校验：恰好 5 款上层全馆通用 + 5 款下层撕撕乐专精
	var expected_global_ids: Array[String] = [
		Catalog.ID_VIP_CASHOUT_CARD,
		Catalog.ID_CASHOUT_DICE,
		Catalog.ID_DOUBLE_STAMP,
		Catalog.ID_COLD_STREAK_POLICY,
		Catalog.ID_HIGH_BILL_MODULE,
	]
	var expected_pull_tab_ids: Array[String] = [
		Catalog.ID_DEAL_SCANNER,
		Catalog.ID_PITY_BOWL_UPGRADE,
		Catalog.ID_SPEED_CUTTER,
		Catalog.ID_NEAR_MISS_TAPE,
		Catalog.ID_LUCKY_MAGNET,
	]
	var expected_slot_ids: Array[String] = [
		Catalog.ID_SLOT_TURBO_MOTOR,
		Catalog.ID_SLOT_WEIGHTED_LEVER,
		Catalog.ID_SLOT_MAGNETIC_BRAKE,
		Catalog.ID_SLOT_HEAT_SENSOR,
		Catalog.ID_SLOT_LUCKY_OIL,
	]

	var global_items: Array[Catalog.ShopItemData] = Catalog.get_global_items()
	var pull_tab_items: Array[Catalog.ShopItemData] = Catalog.get_game_specific_items(Catalog.GAME_ID_PULL_TAB)
	var slot_items: Array[Catalog.ShopItemData] = Catalog.get_game_specific_items(Catalog.GAME_ID_SLOT_MACHINE)
	assert(global_items.size() == 5, "全馆通用道具应恰好为 5 款，实际 %d" % global_items.size())
	assert(pull_tab_items.size() == 5, "撕撕乐专精道具应恰好为 5 款，实际 %d" % pull_tab_items.size())
	assert(slot_items.size() == 5, "老虎机专精道具应恰好为 5 款，实际 %d" % slot_items.size())
	assert(Catalog.get_game_specific_items("future_slot_demo").is_empty(), "未注册项目专精池应为空")
	assert(Catalog.get_game_display_name(Catalog.GAME_ID_PULL_TAB) == "撕撕乐")
	assert(Catalog.get_game_display_name(Catalog.GAME_ID_SLOT_MACHINE) == "赌场老虎机")
	assert(not Catalog.get_game_display_name("future_slot_demo").is_empty(), "未知项目 ID 应返回非空兜底名称")

	var global_count: int = 0
	var pull_specific_count: int = 0
	var slot_specific_count: int = 0
	for item: Catalog.ShopItemData in items:
		if item.scope == Catalog.SCOPE_GLOBAL:
			global_count += 1
			assert(expected_global_ids.has(item.item_id), "不应归为通用池的道具: %s" % item.item_id)
			assert(item.game_id == Catalog.GAME_ID_ALL, "通用道具 game_id 应为 all: %s" % item.item_id)
			assert(item.scope_label == "全馆通用", "通用道具 scope_label 应为全馆通用: %s" % item.item_id)
			assert(Catalog.is_global_item(item.item_id))
		elif item.scope == Catalog.SCOPE_GAME_SPECIFIC:
			if item.game_id == Catalog.GAME_ID_PULL_TAB:
				pull_specific_count += 1
				assert(expected_pull_tab_ids.has(item.item_id), "不应归为撕撕乐专精池的道具: %s" % item.item_id)
				assert(item.scope_label == "撕撕乐专精", "专精道具 scope_label 应为撕撕乐专精: %s" % item.item_id)
			elif item.game_id == Catalog.GAME_ID_SLOT_MACHINE:
				slot_specific_count += 1
				assert(expected_slot_ids.has(item.item_id), "不应归为老虎机专精池的道具: %s" % item.item_id)
				assert(item.scope_label == "老虎机专精", "专精道具 scope_label 应为老虎机专精: %s" % item.item_id)
			else:
				assert(false, "未知专精项目 game_id: %s (%s)" % [item.game_id, item.item_id])
			assert(not Catalog.is_global_item(item.item_id))
		else:
			assert(false, "未知作用域: %s (%s)" % [item.scope, item.item_id])
	assert(global_count == 5 and pull_specific_count == 5 and slot_specific_count == 5)


func _test_deal_pool_rtp() -> void:
	var theme: TicketThemeData = DefaultThemes.create_karrots()
	var pool: Pool = Pool.new(theme)
	var full_rtp: float = pool.get_remaining_expected_rtp()
	assert(absf(full_rtp - 95.0) < 0.05, "整盒初始 RTP 应为 95.0%%，实际 %.2f%%" % full_rtp)
	var drawn: Array[TicketData] = pool.draw_tickets(theme.total_tickets)
	assert(drawn.size() == theme.total_tickets)
	assert(pool.get_remaining_count() == 0)
	assert(pool.get_remaining_expected_rtp() == 0.0)
	pool.reset_box()
	assert(absf(pool.get_remaining_expected_rtp() - 95.0) < 0.05)


func _test_shop_purchases_and_effects() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	assert(gs != null, "缺少 GameState autoload")
	gs.call("reset_game", 1000)

	# 1) 票仓扫描仪 ($50) + $5 强制换新盒扣费
	assert(gs.call("purchase_shop_item", Catalog.ID_DEAL_SCANNER))
	assert(gs.call("has_upgrade", Catalog.ID_DEAL_SCANNER))
	assert(not gs.call("purchase_shop_item", Catalog.ID_DEAL_SCANNER), "永久道具不可重复购买")
	assert(int(gs.get("cash")) == 950)
	assert(gs.call("pay_force_reload", 5))
	assert(int(gs.get("cash")) == 945)
	gs.call("add_cash", 5)

	# 2) 回收碗 2 级升级 ($40 / $85)
	assert(gs.call("purchase_shop_item", Catalog.ID_PITY_BOWL_UPGRADE))
	assert(int(gs.call("get_upgrade_level", Catalog.ID_PITY_BOWL_UPGRADE)) == 1)
	assert(int(gs.get("pity_tickets_required")) == 30)
	assert(gs.call("purchase_shop_item", Catalog.ID_PITY_BOWL_UPGRADE))
	assert(int(gs.call("get_upgrade_level", Catalog.ID_PITY_BOWL_UPGRADE)) == 2)
	assert(int(gs.get("pity_tickets_required")) == 20)
	assert(not gs.call("purchase_shop_item", Catalog.ID_PITY_BOWL_UPGRADE), "Lv2 后不可继续购买")
	assert(int(gs.get("cash")) == 825)

	# 3) 镀金拆票刀 ($55) & 大面额验钞模块 ($65) & VIP 返利卡 ($75)
	assert(gs.call("purchase_shop_item", Catalog.ID_SPEED_CUTTER))
	assert(gs.call("purchase_shop_item", Catalog.ID_HIGH_BILL_MODULE))
	assert(gs.call("purchase_shop_item", Catalog.ID_VIP_CASHOUT_CARD))
	assert(int(gs.get("cash")) == 630)

	# 4) 狂热双倍印章 ($35, +3 次/次)
	assert(gs.call("purchase_shop_item", Catalog.ID_DOUBLE_STAMP))
	assert(gs.call("purchase_shop_item", Catalog.ID_DOUBLE_STAMP))
	assert(int(gs.get("double_stamp_charges")) == 6)
	assert(int(gs.get("cash")) == 560)

	# 5) VIP $100 门槛校验：
	# 低于 $100 不触发返利
	assert(int(gs.call("get_vip_cashout_bonus", 99)) == 0)
	# 正好 $100 -> +15% = +$15
	assert(int(gs.call("get_vip_cashout_bonus", 100)) == 15)
	# 向上取整校验：$105 * 0.15 = 15.75 -> ceili = 16
	assert(int(gs.call("get_vip_cashout_bonus", 105)) == 16)

	gs.set("double_stamp_charges", 0)
	gs.call("set_speed_cutter_crit_roll_override", 0.99)
	var win_100: TicketData = _make_opened_ticket(101, 100)
	gs.call("register_finished_ticket", win_100)
	var cashed_100: int = int(gs.call("cash_out_all"))
	assert(cashed_100 == 115, "VIP 满 $100 兑现应实收 $115，实际 $%d" % cashed_100)
	assert(int(gs.get("last_cashout_bonus")) == 15)

	var win_50: TicketData = _make_opened_ticket(102, 50)
	gs.call("register_finished_ticket", win_50)
	var cashed_50: int = int(gs.call("cash_out_all"))
	assert(cashed_50 == 50, "低于 $100 不应触发 VIP 返利，实际 $%d" % cashed_50)
	assert(int(gs.get("last_cashout_bonus")) == 0)


func _test_speed_cutter_and_double_stamp_synergy() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	assert(gs != null)
	gs.call("reset_game", 500)
	assert(gs.call("purchase_shop_item", Catalog.ID_SPEED_CUTTER))

	# 强制触发精密切割（roll = 0.10 < 0.35）：小奖 $25 -> ceili(25 * 1.5) = $38
	gs.call("set_speed_cutter_crit_roll_override", 0.10)
	var small_25: TicketData = _make_opened_ticket(201, 25)
	gs.call("register_finished_ticket", small_25)
	assert(small_25.is_precision_cut, "$25 小奖应触发金刃精密切割")
	assert(small_25.total_payout == 38, "$25 精密切割向上取整应为 $38，实际 $%d" % small_25.total_payout)

	# 小奖 $10 -> $15；$20 -> $30
	var small_10: TicketData = _make_opened_ticket(202, 10)
	gs.call("register_finished_ticket", small_10)
	assert(small_10.is_precision_cut and small_10.total_payout == 15)

	var small_20: TicketData = _make_opened_ticket(203, 20)
	gs.call("register_finished_ticket", small_20)
	assert(small_20.is_precision_cut and small_20.total_payout == 30)

	# 大奖 $100 即使 roll = 0.0 也不触发小奖精密切割
	gs.call("set_speed_cutter_crit_roll_override", 0.0)
	var big_100: TicketData = _make_opened_ticket(204, 100)
	gs.call("register_finished_ticket", big_100)
	assert(not big_100.is_precision_cut, "$100 大奖不应触发小奖精密切割")
	assert(big_100.total_payout == 100)

	# 未触发概率（roll = 0.50 >= 0.35）时不暴击
	gs.call("set_speed_cutter_crit_roll_override", 0.50)
	var small_no_crit: TicketData = _make_opened_ticket(205, 25)
	gs.call("register_finished_ticket", small_no_crit)
	assert(not small_no_crit.is_precision_cut and small_no_crit.total_payout == 25)

	# 狂热双倍印章：中奖才消耗，废票绝不消耗
	assert(gs.call("purchase_shop_item", Catalog.ID_DOUBLE_STAMP))
	assert(int(gs.get("double_stamp_charges")) == 3)

	var dud_1: TicketData = _make_opened_ticket(206, 0)
	var dud_2: TicketData = _make_opened_ticket(207, 0)
	gs.call("register_finished_ticket", dud_1)
	gs.call("register_finished_ticket", dud_2)
	assert(dud_1.total_payout == 0 and dud_2.total_payout == 0)
	assert(int(gs.get("double_stamp_charges")) == 3, "未中奖废票绝不能消耗双倍印章充能")

	# 精密切割 + 双倍印章叠加：$25 -> 精密切割 $38 -> 双倍印章 $76，充能 3 -> 2
	gs.call("set_speed_cutter_crit_roll_override", 0.05)
	var combo_ticket: TicketData = _make_opened_ticket(208, 25)
	gs.call("register_finished_ticket", combo_ticket)
	assert(combo_ticket.is_precision_cut and combo_ticket.payout_multiplier == 2)
	assert(combo_ticket.total_payout == 76, "精密切割 + 双倍印章叠加应为 $76，实际 $%d" % combo_ticket.total_payout)
	assert(int(gs.get("double_stamp_charges")) == 2)

	# 普通中奖票（大奖 $100）仅触发双倍印章：$100 -> $200，充能 2 -> 1
	var double_big: TicketData = _make_opened_ticket(209, 100)
	gs.call("register_finished_ticket", double_big)
	assert(not double_big.is_precision_cut and double_big.payout_multiplier == 2)
	assert(double_big.total_payout == 200)
	assert(int(gs.get("double_stamp_charges")) == 1)

	gs.call("set_speed_cutter_crit_roll_override", -1.0)


func _test_high_bill_bonus() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	assert(gs != null)
	gs.call("reset_game", 500)

	# 未购买大面额模块前，投 $100 不送赠额
	assert(gs.call("insert_bill", 100))
	assert(int(gs.get("cash")) == 400)
	assert(int(gs.get("machine_credit")) == 100)
	assert(int(gs.get("last_bill_bonus_credit")) == 0)

	# 购买大面额验钞模块 ($65)
	assert(gs.call("purchase_shop_item", Catalog.ID_HIGH_BILL_MODULE))
	assert(int(gs.get("cash")) == 335)

	# 投入 $50 不送赠额
	assert(gs.call("insert_bill", 50))
	assert(int(gs.get("cash")) == 285)
	assert(int(gs.get("machine_credit")) == 150)
	assert(int(gs.get("last_bill_bonus_credit")) == 0)

	# 投入 $100 实际增加 $115 额度（+$15 改机赠额）
	assert(gs.call("insert_bill", 100))
	assert(int(gs.get("cash")) == 185)
	assert(int(gs.get("machine_credit")) == 265, "投 $100 应实际增加 $115 额度至 $265，实际 $%d" % int(gs.get("machine_credit")))
	assert(int(gs.get("last_bill_bonus_credit")) == 15)


func _test_near_miss_tape() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	assert(gs != null)
	gs.call("reset_game", 500)

	# 购入 2 份补丁胶带 ($25 * 2 = $50 -> 6 次充能)
	assert(gs.call("purchase_shop_item", Catalog.ID_NEAR_MISS_TAPE))
	assert(gs.call("purchase_shop_item", Catalog.ID_NEAR_MISS_TAPE))
	assert(int(gs.get("near_miss_tape_charges")) == 6)
	assert(int(gs.get("cash")) == 450)

	# 1) 普通废票（非听牌）不触发、不消耗充能
	var plain_dud: TicketData = _make_opened_ticket(301, 0, false)
	gs.call("register_finished_ticket", plain_dud)
	assert(not plain_dud.is_near_miss_patched and plain_dud.total_payout == 0)
	assert(int(gs.get("near_miss_tape_charges")) == 6, "普通废票不应消耗补丁胶带")

	# 2) 中奖票即使带听牌窗口也不触发、不消耗充能
	var win_with_near: TicketData = TicketData.new(302, "brew_pub_joe", 2)
	win_with_near.add_window(["hops", "hops", "hops"], 10, false)
	win_with_near.add_window(["mug", "mug", "barrel"], 0, true)
	win_with_near.windows[0]["is_opened"] = true
	win_with_near.windows[1]["is_opened"] = true
	gs.call("register_finished_ticket", win_with_near)
	assert(not win_with_near.is_near_miss_patched and win_with_near.total_payout == 10)
	assert(int(gs.get("near_miss_tape_charges")) == 6, "已中奖票不应消耗补丁胶带")

	# 3) 听牌废票触发 80% 安慰奖 ($12)
	gs.call("set_near_miss_tape_roll_override", 0.50)
	var nm_base: TicketData = _make_opened_ticket(303, 0, true)
	gs.call("register_finished_ticket", nm_base)
	assert(nm_base.is_near_miss_patched and nm_base.near_miss_tape_payout == 12)
	assert(nm_base.total_payout == 12, "补丁胶带安慰奖应为 $12，实际 $%d" % nm_base.total_payout)
	assert(int(gs.get("near_miss_tape_charges")) == 5)
	assert((gs.get("pending_win_tickets") as Array).has(nm_base), "补丁改命票应进入待领中奖票堆")

	# 4) 听牌废票触发 20% 以假乱真大暴击 ($40)
	gs.call("set_near_miss_tape_roll_override", 0.10)
	var nm_crit: TicketData = _make_opened_ticket(304, 0, true)
	gs.call("register_finished_ticket", nm_crit)
	assert(nm_crit.is_near_miss_patched and nm_crit.near_miss_tape_payout == 40)
	assert(nm_crit.total_payout == 40, "补丁胶带暴击奖应为 $40，实际 $%d" % nm_crit.total_payout)
	assert(int(gs.get("near_miss_tape_charges")) == 4)

	gs.call("set_near_miss_tape_roll_override", -1.0)


func _test_lucky_magnet_conservation_and_advantage() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	assert(gs != null)
	gs.call("reset_game", 500)

	# 购买 Lv1 ($45) -> Lv2 ($95)
	assert(absf(float(gs.call("get_lucky_magnet_advantage_chance")) - 0.0) < 0.0001)
	assert(gs.call("purchase_shop_item", Catalog.ID_LUCKY_MAGNET))
	assert(int(gs.call("get_upgrade_level", Catalog.ID_LUCKY_MAGNET)) == 1)
	assert(absf(float(gs.call("get_lucky_magnet_advantage_chance")) - 0.18) < 0.0001)
	assert(gs.call("purchase_shop_item", Catalog.ID_LUCKY_MAGNET))
	assert(int(gs.call("get_upgrade_level", Catalog.ID_LUCKY_MAGNET)) == 2)
	assert(absf(float(gs.call("get_lucky_magnet_advantage_chance")) - 0.35) < 0.0001)
	assert(not gs.call("purchase_shop_item", Catalog.ID_LUCKY_MAGNET), "Lv2 后不可继续购买")
	assert(int(gs.get("cash")) == 360)

	# 在 advantage_chance = 1.0 下抽空整盒：前半盒收益显著高于后半盒，且整盒总派奖与余票 100% 守恒
	var themes: Array[TicketThemeData] = DefaultThemes.create_all()
	for theme: TicketThemeData in themes:
		var pool: Pool = Pool.new(theme)
		var expected_total_payout: int = 0
		var expected_prizes: Dictionary = {}
		var expected_jackpots: int = 0
		for tier: PrizeTier in theme.prize_tiers:
			expected_total_payout += tier.ticket_count * tier.payout
			expected_prizes[tier.tier_name] = tier.ticket_count
			if tier.is_jackpot:
				expected_jackpots += tier.ticket_count

		var half_count: int = theme.total_tickets / 2
		var first_half: Array[TicketData] = pool.draw_tickets(half_count, 1.0)
		var first_half_payout: int = 0
		for t: TicketData in first_half:
			first_half_payout += t.total_payout
		assert(pool.get_remaining_count() == theme.total_tickets - half_count)

		var second_half: Array[TicketData] = pool.draw_tickets(theme.total_tickets - half_count, 1.0)
		var second_half_payout: int = 0
		for t: TicketData in second_half:
			second_half_payout += t.total_payout

		assert(first_half.size() + second_half.size() == theme.total_tickets)
		assert(first_half_payout + second_half_payout == expected_total_payout, "吸金磁铁抽空整盒后总派奖必须 100%% 守恒")
		assert(first_half_payout > second_half_payout, "advantage_chance=1.0 下前半盒派奖 ($%d) 应明显高于后半盒 ($%d)" % [first_half_payout, second_half_payout])
		assert(pool.get_remaining_count() == 0)
		assert(pool.get_remaining_jackpot_count() == 0)
		assert(pool.get_remaining_expected_rtp() == 0.0)
		var rem_summary: Dictionary = pool.get_remaining_prizes_summary()
		for k: Variant in expected_prizes.keys():
			assert(int(rem_summary.get(k, -1)) == 0, "抽空整盒后奖项 %s 余数应为 0" % str(k))


func _test_cold_streak_policy() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	assert(gs != null)
	gs.call("reset_game", 500)
	assert(gs.call("purchase_shop_item", Catalog.ID_COLD_STREAK_POLICY))
	assert(int(gs.get("cash")) == 455)
	assert(int(gs.get("loss_streak")) == 0)

	# 连黑 9 张：0 层（不加成）
	for i: int in range(9):
		gs.call("register_finished_ticket", _make_opened_ticket(400 + i, 0))
	assert(int(gs.get("loss_streak")) == 9)
	assert(int(gs.call("get_cold_streak_stacks")) == 0)

	# 第 10 张未中奖 -> 1 层 (+10%)
	gs.call("register_finished_ticket", _make_opened_ticket(410, 0))
	assert(int(gs.get("loss_streak")) == 10)
	assert(int(gs.call("get_cold_streak_stacks")) == 1)

	# 中奖 $12 -> ceil(12 * 1.1) = $14，随后 loss_streak 清零
	var win_1_stack: TicketData = _make_opened_ticket(411, 12)
	gs.call("register_finished_ticket", win_1_stack)
	assert(win_1_stack.cold_streak_stacks == 1)
	assert(win_1_stack.total_payout == 14, "1 层连黑理赔 $12 向上取整应为 $14，实际 $%d" % win_1_stack.total_payout)
	assert(int(gs.get("loss_streak")) == 0, "中奖后连黑计数必须清零")

	# 连续 125 张未中奖 -> 封顶 10 层 (+100%)
	for i: int in range(125):
		gs.call("register_finished_ticket", _make_opened_ticket(500 + i, 0))
	assert(int(gs.get("loss_streak")) == 125)
	assert(int(gs.call("get_cold_streak_stacks")) == 10, "连黑层数应封顶为 10 层")

	# 中奖 $100 -> +100% = $200，清零连黑
	var win_max_stack: TicketData = _make_opened_ticket(700, 100)
	gs.call("register_finished_ticket", win_max_stack)
	assert(win_max_stack.cold_streak_stacks == 10)
	assert(win_max_stack.total_payout == 200, "10 层连黑理赔 $100 应为 $200，实际 $%d" % win_max_stack.total_payout)
	assert(int(gs.get("loss_streak")) == 0)

	# 精确浮点边界检查：1 层 (+10%) 作用于 $100 必须精确等于 $110（不得因浮点误差变成 $111）
	for i: int in range(10):
		gs.call("register_finished_ticket", _make_opened_ticket(720 + i, 0))
	var win_exact_100: TicketData = _make_opened_ticket(735, 100)
	gs.call("register_finished_ticket", win_exact_100)
	assert(win_exact_100.total_payout == 110, "1 层连黑理赔 $100 应精确为 $110，实际 $%d" % win_exact_100.total_payout)


func _test_cashout_dice() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	assert(gs != null)
	gs.call("reset_game", 500)
	assert(gs.call("purchase_shop_item", Catalog.ID_VIP_CASHOUT_CARD))
	assert(gs.call("purchase_shop_item", Catalog.ID_CASHOUT_DICE))
	assert(int(gs.get("cash")) == 365)

	# 1) 胜利：基础 $100 + VIP $15 = $115 -> ×2 = $230
	gs.call("register_finished_ticket", _make_opened_ticket(801, 100))
	gs.call("set_cashout_dice_roll_override", 0.25)
	var win_res: Dictionary = gs.call("cash_out_with_dice") as Dictionary
	assert(bool(win_res.get("ok", false)) and bool(win_res.get("won", false)))
	assert(int(win_res.get("base_total", 0)) == 100)
	assert(int(win_res.get("vip_bonus", 0)) == 15)
	assert(int(win_res.get("subtotal", 0)) == 115)
	assert(int(win_res.get("final_amount", 0)) == 230, "翻倍骰胜利应实收 $230，实际 $%d" % int(win_res.get("final_amount", 0)))
	assert(int(gs.get("cash")) == 595)

	# 2) 失败（含奇数向上取整保底）：基础 $100 + VIP $15 = $115 -> ceili(115 * 0.5) = $58
	gs.call("register_finished_ticket", _make_opened_ticket(802, 100))
	gs.call("set_cashout_dice_roll_override", 0.75)
	var lose_res: Dictionary = gs.call("cash_out_with_dice") as Dictionary
	assert(bool(lose_res.get("ok", false)) and not bool(lose_res.get("won", true)))
	assert(int(lose_res.get("subtotal", 0)) == 115)
	assert(int(lose_res.get("final_amount", 0)) == 58, "翻倍骰失手 $115 向上取整保底应为 $58，实际 $%d" % int(lose_res.get("final_amount", 0)))
	assert(int(gs.get("cash")) == 653)

	gs.call("set_cashout_dice_roll_override", -1.0)


func _test_full_combo_pipeline_and_reset() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	assert(gs != null)
	gs.call("reset_game", 1000)

	# 买齐整套连招道具：补丁胶带 + 镀金拆票刀 + 连黑保底保险单 + 双倍印章 + VIP 返利卡 + 黑市翻倍骰
	assert(gs.call("purchase_shop_item", Catalog.ID_NEAR_MISS_TAPE))
	assert(gs.call("purchase_shop_item", Catalog.ID_SPEED_CUTTER))
	assert(gs.call("purchase_shop_item", Catalog.ID_COLD_STREAK_POLICY))
	assert(gs.call("purchase_shop_item", Catalog.ID_DOUBLE_STAMP))
	assert(gs.call("purchase_shop_item", Catalog.ID_VIP_CASHOUT_CARD))
	assert(gs.call("purchase_shop_item", Catalog.ID_CASHOUT_DICE))

	# 铺垫 30 张普通废票 -> 3 层连黑 (+30%)，且完全不消耗补丁胶带和双倍印章
	for i: int in range(30):
		gs.call("register_finished_ticket", _make_opened_ticket(900 + i, 0, false))
	assert(int(gs.get("loss_streak")) == 30)
	assert(int(gs.get("near_miss_tape_charges")) == 3)
	assert(int(gs.get("double_stamp_charges")) == 3)

	# 完整单票连招：
	# 1) 听牌废票 -> 补丁胶带 $12 (roll=0.60 >= 0.20)
	# 2) 精密切割 -> ceili(12 * 1.5) = $18 (roll=0.10 < 0.35)
	# 3) 连黑保底 3 层 (+30%) -> ceil(18 * 1.3) = ceil(23.4) = $24，并清零 loss_streak
	# 4) 双倍印章 ×2 -> $48
	gs.call("set_near_miss_tape_roll_override", 0.60)
	gs.call("set_speed_cutter_crit_roll_override", 0.10)
	var combo_ticket: TicketData = _make_opened_ticket(950, 0, true)
	gs.call("register_finished_ticket", combo_ticket)
	assert(combo_ticket.is_near_miss_patched and combo_ticket.near_miss_tape_payout == 12)
	assert(combo_ticket.is_precision_cut)
	assert(combo_ticket.cold_streak_stacks == 3)
	assert(combo_ticket.payout_multiplier == 2)
	assert(combo_ticket.total_payout == 48, "全连招单票应为 $48，实际 $%d" % combo_ticket.total_payout)
	assert(int(gs.get("loss_streak")) == 0)
	assert(int(gs.get("near_miss_tape_charges")) == 2)
	assert(int(gs.get("double_stamp_charges")) == 2)

	# 再来一张 $30 票（双倍印章 -> $60），待领总计 $48 + $60 = $108
	var booster_ticket: TicketData = _make_opened_ticket(951, 30, false)
	gs.call("register_finished_ticket", booster_ticket)
	assert(booster_ticket.total_payout == 60)
	assert(int(gs.call("get_pending_win_total")) == 108)

	# VIP 返利：ceili(108 * 0.15) = ceili(16.2) = $17 -> subtotal = $125 -> 翻倍骰胜 ×2 = $250
	var cash_before_dice: int = int(gs.get("cash"))
	gs.call("set_cashout_dice_roll_override", 0.10)
	var dice_res: Dictionary = gs.call("cash_out_with_dice") as Dictionary
	assert(bool(dice_res.get("ok", false)) and bool(dice_res.get("won", false)))
	assert(int(dice_res.get("base_total", 0)) == 108)
	assert(int(dice_res.get("vip_bonus", 0)) == 17)
	assert(int(dice_res.get("subtotal", 0)) == 125)
	assert(int(dice_res.get("final_amount", 0)) == 250)
	assert(int(gs.get("cash")) == cash_before_dice + 250)

	# reset_game() 全状态重置检查
	gs.call("reset_game", 100)
	assert(int(gs.get("cash")) == 100)
	assert(int(gs.get("near_miss_tape_charges")) == 0)
	assert(int(gs.get("double_stamp_charges")) == 0)
	assert(int(gs.get("loss_streak")) == 0)
	assert(not gs.call("has_upgrade", Catalog.ID_LUCKY_MAGNET))
	assert(not gs.call("has_upgrade", Catalog.ID_COLD_STREAK_POLICY))
	assert(not gs.call("has_upgrade", Catalog.ID_CASHOUT_DICE))
	assert((gs.get("last_cashout_dice_result") as Dictionary).is_empty())


func _assert_dual_tier_slots(slots: Array[String], expected_game_id: String, expect_top_filled: int, expect_bottom_filled: int) -> void:
	assert(slots.size() == Catalog.SHOP_SLOT_COUNT, "货架应固定为 6 槽，实际 %d" % slots.size())
	var top_seen: Dictionary = {}
	for i: int in range(Catalog.SHOP_TOP_SLOT_COUNT):
		var sid: String = slots[i]
		if sid.is_empty():
			continue
		var item: Catalog.ShopItemData = Catalog.get_item(sid)
		assert(item != null, "上层槽位商品无效: %s" % sid)
		assert(item.scope == Catalog.SCOPE_GLOBAL and item.game_id == Catalog.GAME_ID_ALL, "上层槽位 %d 出现非通用道具: %s" % [i, sid])
		assert(not top_seen.has(sid), "上层槽位出现重复商品: %s" % sid)
		top_seen[sid] = true
	assert(top_seen.size() == expect_top_filled, "上层有效商品数应为 %d，实际 %d" % [expect_top_filled, top_seen.size()])

	var bottom_seen: Dictionary = {}
	for i: int in range(Catalog.SHOP_TOP_SLOT_COUNT, Catalog.SHOP_SLOT_COUNT):
		var sid: String = slots[i]
		if sid.is_empty():
			continue
		var item: Catalog.ShopItemData = Catalog.get_item(sid)
		assert(item != null, "下层槽位商品无效: %s" % sid)
		assert(item.scope == Catalog.SCOPE_GAME_SPECIFIC and item.game_id == expected_game_id, "下层槽位 %d 出现非 %s 专精道具: %s" % [i, expected_game_id, sid])
		assert(not bottom_seen.has(sid), "下层槽位出现重复商品: %s" % sid)
		bottom_seen[sid] = true
	assert(bottom_seen.size() == expect_bottom_filled, "下层有效商品数应为 %d，实际 %d" % [expect_bottom_filled, bottom_seen.size()])


func _test_dynamic_slots_and_refresh() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	assert(gs != null)
	gs.call("reset_game", 2000)

	# 1) 双层分池初始化：slot 0~2 全部为通用池且无重复，slot 3~5 全部为 pull_tab 专精池且无重复
	assert(str(gs.get("active_game_id")) == Catalog.GAME_ID_PULL_TAB)
	var slots: Array[String] = gs.get("vault_shop_slots") as Array[String]
	_assert_dual_tier_slots(slots, Catalog.GAME_ID_PULL_TAB, 3, 3)

	var top_union: Dictionary = {}
	var bottom_union: Dictionary = {}
	for i: int in range(Catalog.SHOP_TOP_SLOT_COUNT):
		top_union[slots[i]] = true
	for i: int in range(Catalog.SHOP_TOP_SLOT_COUNT, Catalog.SHOP_SLOT_COUNT):
		bottom_union[slots[i]] = true

	# 2) 刷新费用序列 10->15->20->25->30->30；且首轮刷新后上层与下层各自覆盖全部 5 款候选项
	var expected_costs: Array[int] = [10, 15, 20, 25, 30, 30]
	var expected_cash: int = 2000
	for i: int in range(expected_costs.size()):
		var cost: int = int(gs.call("get_shop_refresh_cost"))
		assert(cost == expected_costs[i], "第 %d 次刷新费应为 $%d，实际 $%d" % [i + 1, expected_costs[i], cost])
		assert(gs.call("refresh_vault_shop"))
		expected_cash -= cost
		assert(int(gs.get("cash")) == expected_cash)
		assert(int(gs.get("shop_refresh_count")) == i + 1)
		var after_slots: Array[String] = gs.get("vault_shop_slots") as Array[String]
		_assert_dual_tier_slots(after_slots, Catalog.GAME_ID_PULL_TAB, 3, 3)
		for k: int in range(Catalog.SHOP_TOP_SLOT_COUNT):
			top_union[after_slots[k]] = true
		for k: int in range(Catalog.SHOP_TOP_SLOT_COUNT, Catalog.SHOP_SLOT_COUNT):
			bottom_union[after_slots[k]] = true
		if i == 0:
			assert(top_union.size() == 5, "5 选 3 首次刷新后上层应覆盖全部 5 款通用道具，实际覆盖 %d 款" % top_union.size())
			assert(bottom_union.size() == 5, "5 选 3 首次刷新后下层应覆盖全部 5 款撕撕乐专精道具，实际覆盖 %d 款" % bottom_union.size())

	# 3) 单层隔离验证：买满上层 3 款永久通用道具（上层剩 2 款候选，下层仍 5 款）并刷新后，上层恰好 1 空位，下层仍满 3 槽且不串货
	assert(gs.call("purchase_shop_item", Catalog.ID_VIP_CASHOUT_CARD))
	assert(gs.call("purchase_shop_item", Catalog.ID_CASHOUT_DICE))
	assert(gs.call("purchase_shop_item", Catalog.ID_COLD_STREAK_POLICY))
	assert((gs.call("get_available_global_shop_candidates") as Array[String]).size() == 2)
	assert((gs.call("get_available_game_shop_candidates") as Array[String]).size() == 5)

	assert(gs.call("refresh_vault_shop"))
	var isolated_slots: Array[String] = gs.get("vault_shop_slots") as Array[String]
	_assert_dual_tier_slots(isolated_slots, Catalog.GAME_ID_PULL_TAB, 2, 3)
	var top_empty_count: int = 0
	for i: int in range(Catalog.SHOP_TOP_SLOT_COUNT):
		if isolated_slots[i].is_empty():
			top_empty_count += 1
	assert(top_empty_count == 1, "上层剩余 2 款候选时应恰好有 1 个空位，实际 %d" % top_empty_count)
	assert(not isolated_slots.has(Catalog.ID_VIP_CASHOUT_CARD))
	assert(not isolated_slots.has(Catalog.ID_CASHOUT_DICE))
	assert(not isolated_slots.has(Catalog.ID_COLD_STREAK_POLICY))

	# 4) 未来多项目切换：切至无专精道具的 future_slot_demo，上层仍正常出 3 款通用道具，下层安全留空 3 槽不报错，切回 pull_tab 恢复
	gs.call("reset_game", 500)
	gs.call("set_active_game", "future_slot_demo")
	assert(str(gs.get("active_game_id")) == "future_slot_demo")
	var future_slots: Array[String] = gs.get("vault_shop_slots") as Array[String]
	_assert_dual_tier_slots(future_slots, "future_slot_demo", 3, 0)
	for i: int in range(Catalog.SHOP_TOP_SLOT_COUNT, Catalog.SHOP_SLOT_COUNT):
		assert(future_slots[i].is_empty(), "无专精道具项目下层槽位 %d 应安全留空" % i)

	gs.call("set_active_game", Catalog.GAME_ID_PULL_TAB)
	assert(str(gs.get("active_game_id")) == Catalog.GAME_ID_PULL_TAB)
	var restored_slots: Array[String] = gs.get("vault_shop_slots") as Array[String]
	_assert_dual_tier_slots(restored_slots, Catalog.GAME_ID_PULL_TAB, 3, 3)

	# 5) 现金不足时刷新失败
	gs.set("cash", 5)
	assert(not gs.call("refresh_vault_shop"), "现金不足时刷新应失败")
	assert(int(gs.get("cash")) == 5)

	# 6) reset_game() 完全重置所有状态、当前项目与刷新计数
	gs.call("set_active_game", "future_slot_demo")
	gs.call("reset_game", 100)
	assert(int(gs.get("cash")) == 100)
	assert(str(gs.get("active_game_id")) == Catalog.GAME_ID_PULL_TAB, "reset_game 应重置 active_game_id 为 pull_tab")
	assert(int(gs.get("shop_refresh_count")) == 0)
	assert(int(gs.call("get_shop_refresh_cost")) == 10)
	assert(not gs.call("has_upgrade", Catalog.ID_DEAL_SCANNER))
	assert(int(gs.call("get_upgrade_level", Catalog.ID_PITY_BOWL_UPGRADE)) == 0)
	assert(int(gs.get("pity_tickets_required")) == 40)
	assert(not gs.call("has_upgrade", Catalog.ID_SPEED_CUTTER))
	assert(not gs.call("has_upgrade", Catalog.ID_VIP_CASHOUT_CARD))
	assert(not gs.call("has_upgrade", Catalog.ID_HIGH_BILL_MODULE))
	assert(not gs.call("has_upgrade", Catalog.ID_LUCKY_MAGNET))
	assert(not gs.call("has_upgrade", Catalog.ID_COLD_STREAK_POLICY))
	assert(not gs.call("has_upgrade", Catalog.ID_CASHOUT_DICE))
	assert(int(gs.get("double_stamp_charges")) == 0)
	assert(int(gs.get("near_miss_tape_charges")) == 0)
	assert(int(gs.get("loss_streak")) == 0)
	var reset_slots: Array[String] = gs.get("vault_shop_slots") as Array[String]
	_assert_dual_tier_slots(reset_slots, Catalog.GAME_ID_PULL_TAB, 3, 3)


func _free_node_tree(node: Node) -> void:
	_detach_label_bases(node)
	node.free()


func _detach_label_bases(node: Node) -> void:
	if node is Label3D:
		(node as Label3D).set_base(RID())
	for child: Node in node.get_children():
		_detach_label_bases(child)


func _is_valid_vec3(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


func _collect_prop_metrics(node: Node, parent_xform: Transform3D, stats: Dictionary) -> void:
	var world_xform: Transform3D = parent_xform
	if node is Node3D:
		var n3: Node3D = node as Node3D
		assert(_is_valid_vec3(n3.position), "节点 %s 位置含 NaN/Inf" % n3.name)
		assert(_is_valid_vec3(n3.rotation), "节点 %s 旋转含 NaN/Inf" % n3.name)
		assert(_is_valid_vec3(n3.scale), "节点 %s 缩放含 NaN/Inf" % n3.name)
		assert(
			absf(n3.scale.x) > 0.00001 and absf(n3.scale.y) > 0.00001 and absf(n3.scale.z) > 0.00001,
			"节点 %s 存在零缩放异常: %s" % [n3.name, str(n3.scale)]
		)
		world_xform = parent_xform * n3.transform
		assert(
			_is_valid_vec3(world_xform.origin)
			and _is_valid_vec3(world_xform.basis.x)
			and _is_valid_vec3(world_xform.basis.y)
			and _is_valid_vec3(world_xform.basis.z),
			"节点 %s 世界变换含 NaN/Inf" % n3.name
		)
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			var local_aabb: AABB = mi.mesh.get_aabb()
			for c_idx: int in range(8):
				var corner: Vector3 = world_xform * local_aabb.get_endpoint(c_idx)
				assert(_is_valid_vec3(corner), "网格 %s AABB 顶点无效" % mi.name)
				if not bool(stats["has_aabb"]):
					stats["aabb"] = AABB(corner, Vector3.ZERO)
					stats["has_aabb"] = true
				else:
					stats["aabb"] = (stats["aabb"] as AABB).expand(corner)
			stats["mesh_count"] = int(stats["mesh_count"]) + 1
	if node is Label3D:
		var lbl: Label3D = node as Label3D
		assert(is_finite(lbl.pixel_size) and lbl.pixel_size > 0.0, "Label3D %s pixel_size 异常: %f" % [lbl.name, lbl.pixel_size])
		assert(not lbl.text.strip_edges().is_empty(), "Label3D %s 不应为空文本" % lbl.name)
		stats["label_count"] = int(stats["label_count"]) + 1
	for child: Node in node.get_children():
		_collect_prop_metrics(child, world_xform, stats)


func _inspect_prop_tree(holder: Node3D, label: String, check_display_bounds: bool, check_floor_contact: bool) -> AABB:
	assert(holder.get_child_count() > 0, "道具 %s 未生成 3D 模型" % label)
	var stats: Dictionary = {
		"has_aabb": false,
		"aabb": AABB(),
		"mesh_count": 0,
		"label_count": 0,
	}
	_collect_prop_metrics(holder, Transform3D.IDENTITY, stats)
	assert(bool(stats["has_aabb"]) and int(stats["mesh_count"]) > 0, "道具 %s 未包含有效网格" % label)
	var aabb: AABB = stats["aabb"] as AABB
	assert(aabb.size.x > 0.01 and aabb.size.y > 0.002 and aabb.size.z > 0.002, "道具 %s AABB 尺寸过小: %s" % [label, str(aabb.size)])
	if check_floor_contact:
		assert(aabb.position.y >= -0.003, "道具 %s 底面显著穿入展台下方 (min_y=%.4fm)" % [label, aabb.position.y])
		assert(aabb.position.y <= 0.008, "道具 %s 底面悬空未贴合展台 (min_y=%.4fm)" % [label, aabb.position.y])
	if check_display_bounds:
		assert(aabb.position.x >= -0.165 and aabb.end.x <= 0.165, "道具 %s 横向超出单个黑市槽位安全宽度: x=[%.4f, %.4f]" % [label, aabb.position.x, aabb.end.x])
		assert(aabb.end.y <= 0.235, "道具 %s 高度超出黑市层板安全净空: max_y=%.4fm" % [label, aabb.end.y])
		assert(aabb.position.z >= -0.22 and aabb.end.z <= 0.19, "道具 %s 纵深超出黑市展台安全区: z=[%.4f, %.4f]" % [label, aabb.position.z, aabb.end.z])
	return aabb


func _verify_policy_easel_no_front_clip(policy_root: Node3D) -> void:
	var board: Node3D = policy_root.get_node_or_null("ContractBoard") as Node3D
	assert(board != null, "保单缺少 ContractBoard")
	var inv_board: Transform3D = board.transform.affine_inverse()
	for col_name: String in ["EaselColumn-1", "EaselColumn1"]:
		var col: Node3D = policy_root.get_node_or_null(col_name) as Node3D
		assert(col != null, "保单缺少后置立柱 %s" % col_name)
		var stats: Dictionary = {"has_aabb": false, "aabb": AABB(), "mesh_count": 0, "label_count": 0}
		_collect_prop_metrics(col, inv_board, stats)
		assert(bool(stats["has_aabb"]), "保单立柱 %s 无有效网格" % col_name)
		var col_in_board: AABB = stats["aabb"] as AABB
		assert(col_in_board.end.z <= -4.1, "保单立柱 %s 侵入背板/正面羊皮纸区域: max_z_in_board=%.2fmm" % [col_name, col_in_board.end.z])
		assert(col_in_board.end.y <= 86.0, "保单立柱 %s 顶端穿出画框顶部: max_y_in_board=%.2fmm" % [col_name, col_in_board.end.y])


func _verify_dice_pair_clearances(dice_root: Node3D) -> void:
	var pair: Node3D = dice_root.get_node_or_null("DicePair") as Node3D
	assert(pair != null and pair.get_child_count() == 2, "翻倍骰应包含 2 枚骰子")
	var die1: Node3D = pair.get_child(0) as Node3D
	var die2: Node3D = pair.get_child(1) as Node3D
	var core_h: float = 44.0 * 0.5 - 5.8
	var bevel: float = 5.8
	var b1: Basis = die1.basis
	var b2: Basis = die2.basis
	var p1: Vector3 = die1.position
	var p2: Vector3 = die2.position
	# 1) 验证两枚骰子表面最小距离 > 0（零互穿）
	var min_clearance: float = 1e9
	for u_i: int in range(-4, 5):
		for v_i: int in range(-4, 5):
			for w_i: int in range(-4, 5):
				if absi(u_i) < 4 and absi(v_i) < 4 and absi(w_i) < 4:
					continue
				var local_p: Vector3 = Vector3(float(u_i), float(v_i), float(w_i)) * (core_h / 4.0)
				var world_p: Vector3 = p1 + b1 * local_p
				var in_d2: Vector3 = b2.transposed() * (world_p - p2)
				var clamped: Vector3 = in_d2.clamp(Vector3.ONE * -core_h, Vector3.ONE * core_h)
				var surf_dist: float = in_d2.distance_to(clamped) - 2.0 * bevel
				min_clearance = minf(min_clearance, surf_dist)
	assert(min_clearance >= 0.5, "两枚翻倍骰之间发生穿模或过近: clearance=%.2fmm" % min_clearance)
	# 2) 验证两枚骰子均严控在天鹅绒内壁半径 (71.0mm) 内，且底面贴合绒面 (10.5mm)
	for die_node: Node3D in [die1, die2]:
		var bd: Basis = die_node.basis
		var pd: Vector3 = die_node.position
		var dy_ext: float = (absf(bd.x.y) + absf(bd.y.y) + absf(bd.z.y)) * core_h + bevel
		var bottom_y: float = pd.y - dy_ext
		assert(absf(bottom_y - 10.5) <= 0.35, "骰子未贴合天鹅绒内衬: bottom_y=%.2fmm" % bottom_y)
		var max_r: float = 0.0
		for sx: int in [-1, 1]:
			for sy: int in [-1, 1]:
				for sz: int in [-1, 1]:
					var corner: Vector3 = pd + bd * (Vector3(float(sx), float(sy), float(sz)) * core_h)
					max_r = maxf(max_r, Vector2(corner.x, corner.z).length() + bevel)
		assert(max_r <= 70.5, "骰子触碰或穿出托盘内壁: max_r=%.2fmm" % max_r)


func _test_all_10_prop_models_and_vault_shop_3d() -> void:
	# 1) 验证全部 10 款道具陈列态均可无报错构建，且变换、AABB、底面贴地与所有 Label3D 合法
	var builder: Props = Props.new()
	for item: Catalog.ShopItemData in Catalog.get_all_items():
		var holder: Node3D = Node3D.new()
		builder.build_display(holder, item.mesh_type)
		_inspect_prop_tree(holder, "display:%s" % item.mesh_type, true, true)
		if item.mesh_type == "cold_streak_policy":
			_verify_policy_easel_no_front_clip(holder.get_child(0) as Node3D)
		elif item.mesh_type == "cashout_dice":
			_verify_dice_pair_clearances(holder.get_child(0) as Node3D)
		_free_node_tree(holder)

	# 1b) 验证所有桌面态 / 分级态变体（拆票刀、双倍印章、VIP卡、补丁胶带、吸金磁铁Lv2、翻倍骰）
	var h_cutter: Node3D = Node3D.new()
	builder.build_cutter(h_cutter, false)
	_inspect_prop_tree(h_cutter, "tabletop:gold_cutter", false, true)
	_free_node_tree(h_cutter)

	var h_stamp: Node3D = Node3D.new()
	builder.build_stamp(h_stamp, true)
	_inspect_prop_tree(h_stamp, "tabletop:double_stamp", false, true)
	_free_node_tree(h_stamp)

	var h_card: Node3D = Node3D.new()
	builder.build_card(h_card, false)
	_inspect_prop_tree(h_card, "tabletop:vip_card", false, false)
	_free_node_tree(h_card)

	var h_tape: Node3D = Node3D.new()
	builder.build_tape_dispenser(h_tape, false)
	_inspect_prop_tree(h_tape, "tabletop:near_miss_tape", false, true)
	_free_node_tree(h_tape)

	var h_mag2: Node3D = Node3D.new()
	builder.build_magnet(h_mag2, true, 2)
	_inspect_prop_tree(h_mag2, "display:lucky_magnet_lv2", true, true)
	_free_node_tree(h_mag2)

	var h_dice: Node3D = Node3D.new()
	builder.build_dice_set(h_dice, false)
	_inspect_prop_tree(h_dice, "tabletop:cashout_dice", false, true)
	_verify_dice_pair_clearances(h_dice.get_child(0) as Node3D)
	_free_node_tree(h_dice)

	# 2) 验证 VaultShop 3D 展台在双层分池刷新、单层隔离与项目切换时同步正确
	var gs: Node = root.get_node_or_null("GameState")
	assert(gs != null)
	gs.call("reset_game", 1500)

	var vault_script: GDScript = ResourceLoader.load("res://scripts/table/vault_shop.gd") as GDScript
	assert(vault_script != null, "无法加载 VaultShop 脚本")
	var shop: Node3D = vault_script.new() as Node3D
	shop.call("_ready")

	assert(shop.get_node_or_null("VaultInterior/UpperScopeSign") != null, "缺少上层分区标识牌 UpperScopeSign")
	assert(shop.get_node_or_null("VaultInterior/LowerScopeSign") != null, "缺少下层分区标识牌 LowerScopeSign")
	assert(str(shop.call("get_upper_scope_text")).contains("全馆通用"))
	assert(str(shop.call("get_lower_scope_text")).contains("撕撕乐专精"))

	var initial_slots: Array[String] = gs.get("vault_shop_slots") as Array[String]
	_assert_dual_tier_slots(initial_slots, Catalog.GAME_ID_PULL_TAB, 3, 3)
	for idx: int in range(Catalog.SHOP_SLOT_COUNT):
		assert(str(shop.call("get_slot_item_id", idx)) == initial_slots[idx], "3D 展台槽位 %d 与 GameState 不同步" % idx)

	# 买满上层 3 款永久通用道具（上层剩 2 款候选，下层仍 5 款），刷新后上层恰好 1 空槽、下层仍 3 满槽且不串货
	assert(gs.call("purchase_shop_item", Catalog.ID_VIP_CASHOUT_CARD))
	assert(gs.call("purchase_shop_item", Catalog.ID_CASHOUT_DICE))
	assert(gs.call("purchase_shop_item", Catalog.ID_COLD_STREAK_POLICY))
	assert(gs.call("refresh_vault_shop"))

	var updated_slots: Array[String] = gs.get("vault_shop_slots") as Array[String]
	_assert_dual_tier_slots(updated_slots, Catalog.GAME_ID_PULL_TAB, 2, 3)
	var top_empty_3d: int = 0
	var bottom_empty_3d: int = 0
	for idx: int in range(Catalog.SHOP_SLOT_COUNT):
		var sid: String = str(shop.call("get_slot_item_id", idx))
		assert(sid == updated_slots[idx], "刷新后 3D 展台槽位 %d 与 GameState 不同步" % idx)
		var slot_node: Node3D = shop.get_node_or_null("VaultInterior/ShopSlot_%d" % idx) as Node3D
		assert(slot_node != null, "缺少 3D 展台节点 ShopSlot_%d" % idx)
		var model_root: Node3D = slot_node.get_node_or_null("ItemModel") as Node3D
		var area: Area3D = slot_node.get_node_or_null("SlotArea_%d" % idx) as Area3D
		assert(model_root != null and area != null)
		if sid.is_empty():
			if idx < Catalog.SHOP_TOP_SLOT_COUNT:
				top_empty_3d += 1
			else:
				bottom_empty_3d += 1
			assert(not model_root.visible, "空槽应隐藏 3D 模型")
			assert(not area.input_ray_pickable, "空槽应禁用点击")
		else:
			assert(model_root.visible and model_root.get_child_count() > 0, "有效槽位应生成 3D 展品模型")
	assert(top_empty_3d == 1, "上层剩余 2 款通用候选时 3D 上层应恰好有 1 个空位，实际 %d" % top_empty_3d)
	assert(bottom_empty_3d == 0, "下层专精池充足时 3D 下层不应出现空位，实际 %d" % bottom_empty_3d)

	# 切换至无专精道具的 future_slot_demo：3D 下层 3 槽安全隐藏、下层标识牌动态刷新；切回 pull_tab 后恢复
	gs.call("set_active_game", "future_slot_demo")
	assert(str(shop.call("get_lower_scope_text")).contains("FUTURE-SLOT-DEMO"))
	for idx: int in range(Catalog.SHOP_TOP_SLOT_COUNT, Catalog.SHOP_SLOT_COUNT):
		assert(str(shop.call("get_slot_item_id", idx)).is_empty(), "切换未来项目后 3D 下层槽位 %d 应为空" % idx)
		var slot_node: Node3D = shop.get_node_or_null("VaultInterior/ShopSlot_%d" % idx) as Node3D
		var model_root: Node3D = slot_node.get_node_or_null("ItemModel") as Node3D
		assert(not model_root.visible)

	gs.call("set_active_game", Catalog.GAME_ID_PULL_TAB)
	assert(str(shop.call("get_lower_scope_text")).contains("撕撕乐专精"))
	for idx: int in range(Catalog.SHOP_TOP_SLOT_COUNT, Catalog.SHOP_SLOT_COUNT):
		assert(not str(shop.call("get_slot_item_id", idx)).is_empty(), "切回 pull_tab 后 3D 下层槽位 %d 应恢复" % idx)

	_free_node_tree(shop)
	gs.call("reset_game", 100)


func _test_sfx_bank() -> void:
	var sfx_script: GDScript = ResourceLoader.load("res://scripts/audio/sfx_manager.gd") as GDScript
	assert(sfx_script != null, "无法加载 SfxManager 脚本")
	var sfx: Node = sfx_script.new() as Node
	root.add_child(sfx)
	for name_id: String in [
		"vault_unlock",
		"vault_open",
		"vault_close",
		"shop_buy",
		"shop_refresh",
		"precision_cut",
		"high_bill_bonus",
		"tape_patch",
		"insurance_claim",
		"dice_win",
		"dice_lose",
	]:
		assert(bool(sfx.call("has_sfx", name_id)), "缺少黑市音效: %s" % name_id)
	root.remove_child(sfx)
	sfx.free()


func _test_vault_scene_nodes_in_packed_scene() -> void:
	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	assert(packed != null)
	var main_inst: Node = packed.instantiate()
	assert(main_inst.get_node_or_null("VaultShopMarker") != null, "main.tscn 缺少 VaultShopMarker 机位")
	var cam: Node = main_inst.get_node_or_null("StationCamera")
	assert(cam != null and cam.get("vault_shop_marker") != null, "StationCamera 未绑定 vault_shop_marker")
	_free_node_tree(main_inst)
