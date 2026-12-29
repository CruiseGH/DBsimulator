extends SceneTree

## 黑市保险柜商店、10 款黑市道具机制与「上层通用 3 槽 + 下层项目专精 3 槽」双层货架单元测试
## Run with: godot --headless --path . --script res://scripts/core/test_vault_shop.gd

const Catalog = preload("res://scripts/core/shop_catalog.gd")
const Pool = preload("res://scripts/core/deal_pool.gd")
const Props = preload("res://scripts/scene/shop_prop_builder.gd")
const Motion = preload("res://scripts/scene/shop_prop_motion.gd")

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
	_test_motion_envelopes()
	_test_shop_prop_motion_parity_and_shaders()
	_test_sfx_bank()
	_test_vault_scene_nodes_in_packed_scene()
	_test_redesigned_10_prop_fx_and_guards()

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

	# 15 款道具通俗化文案与旧晦涩术语禁含校验
	var banned_terms: Array[String] = ["连黑", "听牌", "抱闸", "预计返奖率"]
	for item: Catalog.ShopItemData in items:
		var combined: String = "%s %s %s" % [item.display_name, item.short_label, item.description]
		for bad: String in banned_terms:
			assert(not combined.contains(bad), "道具 %s 文案仍含旧晦涩术语「%s」: %s" % [item.item_id, bad, combined])
	assert(Catalog.get_item(Catalog.ID_DEAL_SCANNER).description.contains("本盒剩余返还率"))
	assert(Catalog.get_item(Catalog.ID_DEAL_SCANNER).description.contains("95%"))
	assert(Catalog.get_item(Catalog.ID_PITY_BOWL_UPGRADE).description.contains("40 张返 $10"))
	assert(Catalog.get_item(Catalog.ID_SPEED_CUTTER).description.contains("≤$25"))
	assert(Catalog.get_item(Catalog.ID_SLOT_WEIGHTED_LEVER).description.contains("2×→3×"))
	assert(Catalog.get_item(Catalog.ID_SLOT_WEIGHTED_LEVER).description.contains("115×"))
	assert(Catalog.get_item(Catalog.ID_SLOT_WEIGHTED_LEVER).description.contains("不乘 27"))
	assert(Catalog.get_item(Catalog.ID_SLOT_MAGNETIC_BRAKE).description.contains("磁刹择高"))
	assert(Catalog.get_item(Catalog.ID_SLOT_MAGNETIC_BRAKE).description.contains("手动急停"))
	assert(Catalog.get_item(Catalog.ID_SLOT_HEAT_SENSOR).description.contains("三选一加抽"))
	assert(Catalog.get_item(Catalog.ID_NEAR_MISS_TAPE).description.contains("差一格中奖"))
	assert(Catalog.get_item(Catalog.ID_SLOT_LUCKY_OIL).description.contains("差一格中奖"))
	assert(Catalog.get_item(Catalog.ID_COLD_STREAK_POLICY).display_name.contains("连输"))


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

	# 单盒大奖可能落在后半盒。逐抽核对择高与退回的票，再验证整盒守恒。
	var themes: Array[TicketThemeData] = DefaultThemes.create_all()
	for theme: TicketThemeData in themes:
		var pool: Pool = Pool.new(theme)
		pool._rng.seed = 20261229
		pool.reset_box()
		var probe: RandomNumberGenerator = RandomNumberGenerator.new()
		var expected_total_payout: int = 0
		for tier: PrizeTier in theme.prize_tiers:
			expected_total_payout += tier.ticket_count * tier.payout
		var paid: int = 0
		for remaining: int in range(theme.total_tickets, 1, -1):
			probe.state = pool._rng.state
			var index: int = probe.randi_range(0, remaining - 2)
			var top: TicketData = pool._tickets.back()
			var other: TicketData = pool._tickets[index]
			var kept: TicketData = pool.draw_tickets(1, 1.0)[0]
			assert(kept.magnet_compared and kept.total_payout == maxi(top.total_payout, other.total_payout))
			assert(kept == top or kept == other)
			assert(pool._tickets[index] == (other if kept == top else top))
			assert(pool.get_remaining_count() == remaining - 1)
			paid += kept.total_payout
		var last: TicketData = pool.draw_tickets(1, 1.0)[0]
		assert(not last.magnet_compared)
		assert(paid + last.total_payout == expected_total_payout, "吸金磁铁抽空整盒后总派奖必须守恒")
		assert(pool.get_remaining_count() == 0)
		assert(pool.get_remaining_jackpot_count() == 0)
		assert(pool.get_remaining_expected_rtp() == 0.0)
		var rem_summary: Dictionary = pool.get_remaining_prizes_summary()
		for tier: PrizeTier in theme.prize_tiers:
			var key: String = tier.tier_name if not tier.tier_name.is_empty() else tier.symbol_id
			assert(int(rem_summary.get(key, -1)) == 0, "抽空整盒后奖项 %s 余数应为 0" % key)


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


func _test_redesigned_10_prop_fx_and_guards() -> void:
	var builder: Props = Props.new()

	# 1) 验证 10 款重设计道具的动态子件与材质元数据完整
	var h: Node3D = Node3D.new()
	builder.build_display(h, "gold_cutter")
	var n_cut: Node3D = h.get_child(0) as Node3D
	assert(n_cut != null and n_cut.find_child("EdgeGlint", true, false) != null, "拆票刀缺少 EdgeGlint")
	assert(n_cut.get_meta("edge_glint_mat", null) != null and n_cut.get_meta("trim_glow_mat", null) != null)
	_free_node_tree(h)

	h = Node3D.new()
	builder.build_display(h, "double_stamp")
	var n_st: Node3D = h.get_child(0) as Node3D
	assert(n_st != null and n_st.find_child("PadGlowRim", true, false) != null and n_st.find_child("StampGlowRing", true, false) != null)
	assert(n_st.get_meta("pad_glow_mat", null) != null and n_st.get_meta("stamp_glow_mat", null) != null)
	_free_node_tree(h)

	h = Node3D.new()
	builder.build_display(h, "bowl_kit")
	var n_bw: Node3D = h.get_child(0) as Node3D
	assert(n_bw != null and n_bw.find_child("DisplayCoin0", true, false) != null and n_bw.find_child("RimFlowPivot", true, false) != null)
	assert((n_bw.get_meta("coin_nodes", []) as Array).size() >= 6)
	_free_node_tree(h)

	h = Node3D.new()
	builder.build_display(h, "scanner")
	var n_sc: Node3D = h.get_child(0) as Node3D
	assert(n_sc != null and n_sc.find_child("SpecBar0", true, false) != null and n_sc.find_child("HoverLaserBeam", true, false) != null and n_sc.find_child("HoverLaserCore", true, false) != null)
	assert((n_sc.get_meta("spec_bars", []) as Array).size() >= 10)
	_free_node_tree(h)

	h = Node3D.new()
	builder.build_display(h, "vip_card")
	var n_cd: Node3D = h.get_child(0) as Node3D
	assert(n_cd != null and n_cd.find_child("ShimmerBar", true, false) != null and n_cd.find_child("ChipCore", true, false) != null and n_cd.find_child("ReaderLed", true, false) != null)
	assert(n_cd.get_meta("shimmer_mat", null) != null and n_cd.get_meta("chip_glow_mat", null) != null)
	_free_node_tree(h)

	h = Node3D.new()
	builder.build_display(h, "high_bill")
	var n_hb: Node3D = h.get_child(0) as Node3D
	assert(n_hb != null and n_hb.find_child("BeaconL", true, false) != null and n_hb.find_child("BeaconR", true, false) != null and n_hb.find_child("UvScanBeam", true, false) != null)
	assert(n_hb.get_meta("led_l_mat", null) != null and n_hb.get_meta("led_r_mat", null) != null and n_hb.get_meta("uv_scan_mat", null) != null)
	_free_node_tree(h)

	h = Node3D.new()
	builder.build_display(h, "near_miss_tape")
	var n_tp: Node3D = h.get_child(0) as Node3D
	assert(n_tp != null and n_tp.find_child("TapeRollPivot", true, false) != null and n_tp.find_child("DispenseLightBar", true, false) != null)
	assert(n_tp.get_meta("tape_mid_mat", null) != null and n_tp.get_meta("dispense_glow_mat", null) != null)
	_free_node_tree(h)

	h = Node3D.new()
	var n_m1: Node3D = builder.build_magnet(h, true, 1)
	assert(n_m1 != null and n_m1.find_child("GoldChip0", true, false) != null and n_m1.find_child("FieldArc0", true, false) != null)
	_free_node_tree(h)

	h = Node3D.new()
	var n_m2: Node3D = builder.build_magnet(h, true, 2)
	assert(n_m2 != null and n_m2.find_child("FieldArc2", true, false) != null and n_m2.get_meta("coil_glow_mat", null) != null)
	_free_node_tree(h)

	h = Node3D.new()
	builder.build_display(h, "cold_streak_policy")
	var n_pl: Node3D = h.get_child(0) as Node3D
	assert(n_pl != null and n_pl.find_child("FrameGlowTrim", true, false) != null and n_pl.find_child("PolicySweepBeam", true, false) == null and n_pl.find_child("Parchment", true, false) != null and n_pl.find_child("WaxSealHalo", true, false) != null)
	assert((n_pl.get_meta("tier_tick_mats", []) as Array).size() == 10)
	_free_node_tree(h)

	h = Node3D.new()
	builder.build_display(h, "cashout_dice")
	var n_dc: Node3D = h.get_child(0) as Node3D
	assert(n_dc != null and n_dc.find_child("TrayGlowRing", true, false) != null and n_dc.find_child("TrayAuraDisc", true, false) != null)
	assert(n_dc.get_meta("tray_glow_mat", null) != null and n_dc.get_meta("tray_aura_mat", null) != null)
	_free_node_tree(h)

	# 2) 验证 VaultShop 悬停过渡驱动稳定且无 NaN/越界（区分新版确定性采样器道具与旧版展品）
	var gs: Node = root.get_node_or_null("GameState")
	var eb: Node = root.get_node_or_null("EventBus")
	assert(gs != null and eb != null)
	gs.call("reset_game", 5000)

	var vault_script: GDScript = ResourceLoader.load("res://scripts/table/vault_shop.gd") as GDScript
	var shop: Node3D = vault_script.new() as Node3D
	shop.call("_ready")
	gs.set("current_station", "vault_shop")
	shop.set("_is_open", true)
	var mixed_items: Array[String] = [
		Catalog.ID_VIP_CASHOUT_CARD,
		Catalog.ID_CASHOUT_DICE,
		Catalog.ID_HIGH_BILL_MODULE,
		Catalog.ID_DEAL_SCANNER,
		Catalog.ID_PITY_BOWL_UPGRADE,
		Catalog.ID_SPEED_CUTTER,
	]
	shop.call("_apply_slots", mixed_items, false)
	var tested_sampler: int = 0
	var tested_legacy: int = 0
	for s_idx: int in range(Catalog.SHOP_SLOT_COUNT):
		var slots_arr: Array = shop.get("_slots") as Array
		var slot_dict: Dictionary = slots_arr[s_idx] as Dictionary
		var model_root: Node3D = slot_dict["model_root"] as Node3D
		var prop_node: Node3D = model_root.get_child(0) as Node3D
		var is_sampler: bool = prop_node.has_meta("shelf")
		shop.call("_on_slot_mouse_entered", s_idx)
		for _step: int in range(6):
			shop.call("_process", 0.06)
		if is_sampler:
			tested_sampler += 1
			assert(float(slot_dict.get("preview_cycle_time", 0.0)) > 0.25, "采样器槽位 %d (%s) 悬停后 preview_cycle_time 未推进" % [s_idx, prop_node.name])
			assert(float(slot_dict.get("transient_fade", 0.0)) > 0.9, "采样器槽位 %d (%s) 悬停时瞬态淡入未就绪" % [s_idx, prop_node.name])
		else:
			tested_legacy += 1
			assert(float(slot_dict.get("hover_blend", 0.0)) > 0.25, "旧版展品槽位 %d (%s) 悬停过渡未生效" % [s_idx, prop_node.name])
		shop.call("_on_slot_mouse_exited", s_idx)
		for _ret: int in range(28):
			shop.call("_process", 0.06)
		if is_sampler:
			assert(float(slot_dict.get("transient_fade", 1.0)) <= 0.001, "采样器槽位 %d 退出悬停后瞬态应淡出至 0" % s_idx)
			assert(float(slot_dict.get("preview_cycle_time", 1.0)) == 0.0, "采样器槽位 %d 退出悬停后应归位到 0" % s_idx)
			_assert_transients_hidden(prop_node)
		else:
			assert(float(slot_dict.get("hover_blend", 1.0)) < 0.25, "旧版展品槽位 %d 退出悬停后 hover_blend 应回落" % s_idx)
	assert(tested_sampler == 4 and tested_legacy == 2, "应同时覆盖采样器与旧版展品悬停分支")
	shop.call("_clear_item_hover")
	for _step2: int in range(10):
		shop.call("_process", 0.06)
	_verify_vault_interruptions(shop)
	gs.set("current_station", "machine")
	_free_node_tree(shop)

	# 3) 验证实机 10 款道具触发、负向守卫、跨模式与 reset_game 干净复位
	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var main_inst: Node3D = packed.instantiate() as Node3D
	root.add_child(main_inst)

	var tray: Node3D = main_inst.find_child("CashoutTray", true, false) as Node3D
	var bowl: Node3D = main_inst.find_child("PityBowl", true, false) as Node3D
	var policy_prop: Node3D = main_inst.find_child("ColdStreakPolicyProp", true, false) as Node3D
	var tc: Node3D = main_inst.find_child("TicketController", true, false) as Node3D
	var vm: Node3D = main_inst.find_child("VendingMachine", true, false) as Node3D
	assert(tray != null and bowl != null and policy_prop != null and tc != null and vm != null)

	gs.call("reset_game", 5000)
	assert(not policy_prop.visible, "未购买保险单时 3D 保单应隐藏")
	_verify_first_tier_fx(gs, vm, bowl)
	gs.call("debug_max_all_upgrades")
	assert(policy_prop.visible, "购买保险单后 3D 保单应常驻显示")

	# VIP 卡：< $100 不触发，>= $100 触发
	gs.call("create_payout_voucher", PayoutVoucher.MODE_PULL_TAB, PayoutVoucher.VISUAL_PULL_TAB_TICKET, 50, 1, "Small", false)
	tray.call("cash_out")
	assert(float(tray.get("_vip_fx_time")) <= 0.001, "VIP 返利卡低于 $100 不应触发刷卡高光")
	gs.call("create_payout_voucher", PayoutVoucher.MODE_PULL_TAB, PayoutVoucher.VISUAL_PULL_TAB_TICKET, 120, 1, "Big", true)
	tray.call("cash_out")
	assert(float(tray.get("_vip_fx_time")) > 0.5, "VIP 返利卡满 $100 必须触发刷卡高光")

	# 翻倍骰：空托盘不触发，有待兑凭证时触发
	var empty_dice: Dictionary = tray.call("cash_out_with_dice") as Dictionary
	assert(not bool(empty_dice.get("ok", false)) and float(tray.get("_dice_fx_time")) <= 0.001, "空托盘按翻倍骰不应触发动画")
	gs.call("create_payout_voucher", PayoutVoucher.MODE_PULL_TAB, PayoutVoucher.VISUAL_PULL_TAB_TICKET, 100, 1, "DiceWin", true)
	gs.call("set_cashout_dice_roll_override", 0.1)
	tray.call("cash_out_with_dice")
	assert(float(tray.get("_dice_fx_time")) > 0.5, "有待兑凭证时翻倍骰必须触发抛掷动画")
	gs.call("set_cashout_dice_roll_override", -1.0)

	# 狂热双倍印章 / 镀金拆票刀 / 老千补丁胶带 / 连输加奖保险单
	gs.call("set_speed_cutter_crit_roll_override", 0.99)
	gs.call("set_near_miss_tape_roll_override", 0.99)
	gs.call("register_finished_ticket", _make_opened_ticket(9801, 0, false))
	assert(float(tc.get("_stamp_fx_time")) <= 0.001, "未中奖不应触发双倍印章盖章")
	assert(float(tc.get("_tape_fx_time")) <= 0.001, "普通未中奖不应触发补丁胶带")

	gs.call("register_finished_ticket", _make_opened_ticket(9802, 50, false))
	assert(float(tc.get("_stamp_fx_time")) > 0.4, "中奖必须触发双倍印章盖章")
	assert(not bool(policy_prop.call("is_claim_fx_active")), "0 层连输不应触发保险单赔付高光")

	gs.call("set_speed_cutter_crit_roll_override", 0.0)
	gs.call("register_finished_ticket", _make_opened_ticket(9803, 100, false))
	assert(float(tc.get("_cutter_crit_flash_time")) <= 0.001, "高于 $25 奖金不应触发拆票刀暴击刀光")
	gs.call("register_finished_ticket", _make_opened_ticket(9804, 20, false))
	assert(float(tc.get("_cutter_crit_flash_time")) > 0.3, "$20 小奖暴击必须触发拆票刀斜劈刀光")
	gs.call("set_speed_cutter_crit_roll_override", -1.0)

	gs.call("set_near_miss_tape_roll_override", 0.60)
	gs.call("register_finished_ticket", _make_opened_ticket(9805, 0, true))
	assert(float(tc.get("_tape_fx_time")) > 0.4, "差一格未中奖必须触发补丁胶带救援动画")
	gs.call("set_near_miss_tape_roll_override", -1.0)

	# 保险单层数递进与赔付触发
	for li: int in range(70):
		gs.call("register_finished_ticket", _make_opened_ticket(9900 + li, 0, false))
	assert(int(policy_prop.call("get_display_stacks")) == 7, "70 连输时保险单应显示 7 层")
	gs.call("register_finished_ticket", _make_opened_ticket(9980, 40, false))
	assert(bool(policy_prop.call("is_claim_fx_active")), "7 层连输中奖时保险单必须触发赔付高光")
	assert((policy_prop.get_node(^"ColdStreakPolicy/Feedback/Award") as Label3D).text == "+70%")
	var policy: Node3D = policy_prop.get_node(^"ColdStreakPolicy") as Node3D
	policy_prop.call("_process", 0.08)
	assert(_lit_ticks(policy) == 7 and _sweep_strength(policy) == 0)
	policy_prop.call("_process", 0.19)
	assert(_lit_ticks(policy) == 7 and _sweep_strength(policy) > 0.9)
	policy_prop.call("_process", 0.27)
	assert(_lit_ticks(policy) == 0 and _sweep_strength(policy) == 0)

	# 回收碗 Lv2 兑换返现
	gs.call("set_trash_count", 20)
	var rebate: int = int(bowl.call("try_claim_rebate"))
	assert((bowl.get_node(^"VisualRoot/BowlClaim/Feedback/Award") as Label3D).text == "+$%d" % rebate)
	assert(int(bowl.get("_claim_pairs")) == 4)
	bowl.call("_play_claim_fx", 45, 3)
	assert(int(bowl.get("_claim_pairs")) == 6)
	assert(int(gs.get("trash_count")) == 0, "回收碗兑换返现后废票数应清零")

	# 撕撕乐机台：大面额验钞 $50 守卫 vs $100 触发，吸金磁铁 compared=false 守卫 vs true 触发
	vm.call("_insert", 50)
	assert(float(vm.get("_high_bill_bonus_fx_time")) <= 0.001, "撕撕乐投入 $50 不应触发大面额验钞高光")
	vm.call("_insert", 100)
	assert(float(vm.get("_high_bill_bonus_fx_time")) > 0.5, "撕撕乐投入 $100 必须触发大面额验钞高光")
	vm.call("_show_draw", 0, false)
	assert(float(vm.get("_magnet_fx_time")) <= 0.001, "吸金磁铁未触发择高时不应误亮")
	vm.call("_show_draw", 0, true)
	assert(float(vm.get("_magnet_fx_time")) > 0.5, "吸金磁铁触发择高时必须播放磁波光效")

	# Exercise the very last charge and advance visual poses directly, even when
	# live_phase is gated in headless mode. Switch while every effect is visible.
	gs.set("near_miss_tape_charges", 1)
	gs.set("double_stamp_charges", 1)
	gs.call("register_finished_ticket", _make_opened_ticket(9981, 0, true))
	assert(int(gs.get("near_miss_tape_charges")) == 0 and int(gs.get("double_stamp_charges")) == 0)
	tc.call("_update_table_props_fx", 0.86)
	assert(not (tc.get("_stamp_prop") as Node3D).visible and not (tc.get("_tape_prop") as Node3D).visible)
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_DOUBLE_STAMP)))
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_NEAR_MISS_TAPE)))
	var live: Array[Node3D] = [
		tray.get("_vip_prop_root") as Node3D, tc.get("_stamp_prop_root") as Node3D,
		tc.get("_cutter_prop_root") as Node3D, tc.get("_tape_prop_root") as Node3D,
		vm.get("_magnet_prop_lv2") as Node3D, policy_prop.get("_policy_root") as Node3D
	]
	_verify_live_motion(live, vm, bowl)
	var peaks: Array[float] = [0.55, 0.74, 0.55, 0.78, 0.57, 0.68]
	for i: int in range(live.size()):
		Props.sample_motion(live[i], peaks[i], 1.0, true)
		assert((live[i].find_child("Feedback", true, false) as Node3D).visible)
	_start_payout_and_waves(vm, bowl)
	vm.call("_update_bill_fx", 0.68)
	var reward: Node3D = vm.get("_high_bill_reward") as Node3D
	assert((reward.get_node(^"Feedback") as Node3D).visible)
	var claim: Node3D = bowl.get("_claim_rig") as Node3D
	assert((claim.get_node(^"Feedback") as Node3D).visible)

	# 跨模式老虎机验证：大面额验钞 + 双倍印章 + 保险单 + 切回撕撕乐与 reset_game 复位
	assert(bool(gs.call("unlock_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))
	assert(bool(main_inst.call("switch_game_mode_immediate", GameModeRegistry.MODE_SLOT_MACHINE)))
	for prop: Node3D in live:
		_assert_transients_hidden(prop)
	assert(not (reward.get_node(^"Feedback") as Node3D).visible)
	assert(not (claim.get_node(^"Feedback") as Node3D).visible)
	_assert_fx_recycled(vm, bowl)
	assert(_sweep_strength(policy) == 0)
	assert(is_zero_approx((bowl.get("_upgrade_ring_lv1") as Node3D).rotation.y))
	assert(is_zero_approx((bowl.get("_upgrade_ring_lv2") as Node3D).rotation.y))
	for coin: MeshInstance3D in bowl.get("_bowl_coins"):
		assert(coin.position.is_equal_approx(coin.get_meta("rest_pos") as Vector3))
	var slot_m: Node3D = main_inst.call("get_active_machine_module") as Node3D
	var slot_t: Node3D = main_inst.call("get_active_table_module") as Node3D
	assert(slot_m != null and slot_t != null)
	Signal(eb, &"station_changed").emit("machine")
	slot_m.call("_insert_bill", 50)
	assert(float(slot_m.get("_high_bill_bonus_fx_time")) <= 0.001, "老虎机投入 $50 不应触发大面额验钞高光")
	var slot_reward: Node3D = slot_m.get("_high_bill_reward") as Node3D
	var slot_uv_sweep: Node3D = slot_m.get("_high_bill_uv_sweep") as Node3D
	assert(slot_reward != null and slot_uv_sweep != null, "老虎机应挂载统一 BillReward 与 HighBillUvSweep 节点")
	assert(not (slot_reward.get_node(^"Feedback") as Node3D).visible, "老虎机投入 $50 不应显示 BillReward")
	slot_m.call("_clear_note")
	slot_m.call("_insert_bill", 100)
	assert(absf(float(slot_m.get("_high_bill_bonus_fx_time")) - 0.70) < 0.001, "老虎机投入 $100 必须触发 0.70s 大面额验钞高光")
	var slot_note: Node3D = slot_m.get("_feeding_note") as Node3D
	assert(slot_note != null and slot_note.scale.is_equal_approx(Vector3.ONE), "老虎机投钞纸币应保持 1:1 刚体滑入")
	var slot_note_mesh: MeshInstance3D = slot_note.get_child(0) as MeshInstance3D
	assert(slot_note_mesh.material_override is ShaderMaterial and (slot_note_mesh.material_override as ShaderMaterial).shader == Props.CLIP_SHADER, "老虎机投钞纸币应启用平面裁剪着色器")
	# 校验老虎机 0.70s 紫外急扫 -> 双灯转翠绿认证 -> 暖金恢复 + BillReward 安全包络（不遮挡滚轴与按钮）
	var slot_bill_bounds: AABB = AABB(slot_reward.position, Vector3.ZERO)
	var saw_slot_uv: bool = false
	var saw_slot_green: bool = false
	var saw_slot_gold_recover: bool = false
	var saw_slot_reward: bool = false
	var slot_led_mat: StandardMaterial3D = slot_m.get("_high_bill_led_mat") as StandardMaterial3D
	for sf: int in range(101):
		var sp: float = float(sf) / 100.0
		slot_m.call("_update_high_bill_fx", sp)
		slot_bill_bounds = _motion_bounds(slot_reward, Transform3D.IDENTITY, slot_bill_bounds)
		if sp >= 0.30 and sp <= 0.44 and slot_uv_sweep.visible:
			saw_slot_uv = true
		if sp >= 0.54 and sp <= 0.60 and slot_led_mat.albedo_color.g > slot_led_mat.albedo_color.r:
			saw_slot_green = true
		if sp >= 0.85 and sp <= 0.96 and slot_led_mat.albedo_color.r > slot_led_mat.albedo_color.g:
			saw_slot_gold_recover = true
		if (slot_reward.get_node(^"Feedback") as Node3D).visible:
			saw_slot_reward = true
	assert(saw_slot_uv and saw_slot_green and saw_slot_gold_recover and saw_slot_reward, "老虎机大面额验钞应完整演绎紫外急扫/翠绿认证/暖金恢复/金钞返利")
	assert(slot_bill_bounds.position.y > 0.992 and slot_bill_bounds.end.y < 1.189, "老虎机 BillReward 包络不得遮挡下方投钞键或上方滚轴窗: %s" % str(slot_bill_bounds))
	assert(slot_bill_bounds.position.x > 0.120, "老虎机 BillReward 包络不得侵入左侧 VFD 屏幕: %s" % str(slot_bill_bounds))
	# 在 BillReward 显示峰值状态切换模式，验证 100% 隐藏归零
	slot_m.call("_update_high_bill_fx", 0.68)
	assert((slot_reward.get_node(^"Feedback") as Node3D).visible)

	Signal(eb, &"station_changed").emit("table")
	var sr: SlotSpinResult = SlotSpinResult.new(9991, 5)
	sr.base_payout = 20
	gs.call("register_finished_slot_spin", sr)
	assert(float(slot_t.get("_stamp_fx_time")) > 0.3, "老虎机桌面中奖必须触发双倍印章盖章")
	var slot_stamp: Node3D = slot_t.get("_stamp_root") as Node3D
	Props.sample_motion(slot_stamp, 0.74)
	assert((slot_stamp.get_node(^"Feedback") as Node3D).visible)

	assert(bool(main_inst.call("switch_game_mode_immediate", GameModeRegistry.MODE_PULL_TAB)))
	_assert_transients_hidden(slot_stamp)
	assert(not (slot_reward.get_node(^"Feedback") as Node3D).visible, "切模式后老虎机 BillReward 必须 100% 隐藏")
	assert(not slot_uv_sweep.visible and float(slot_m.get("_high_bill_bonus_fx_time")) <= 0.001, "切模式后老虎机 UV 扫描束与计时器必须归零")
	# 再次驱动老虎机高面额特效并验证 reset_game 彻底隐藏复位
	slot_m.call("_trigger_high_bill_bonus_fx")
	slot_m.call("_update_high_bill_fx", 0.68)
	assert((slot_reward.get_node(^"Feedback") as Node3D).visible)
	for i: int in range(live.size()):
		Props.sample_motion(live[i], peaks[i])
	_start_payout_and_waves(vm, bowl)
	gs.call("reset_game", 100)
	_assert_fx_recycled(vm, bowl)
	assert(_sweep_strength(policy) == 0)
	for prop: Node3D in live:
		_assert_transients_hidden(prop)
	assert(not policy_prop.visible and not bool(policy_prop.call("is_claim_fx_active")), "reset_game 后保险单应隐藏并复位")
	assert(float(tray.get("_vip_fx_time")) <= 0.001 and float(tray.get("_dice_fx_time")) <= 0.001, "reset_game 后兑奖区动效计时器应清零")
	assert(float(vm.get("_high_bill_bonus_fx_time")) <= 0.001 and float(vm.get("_magnet_fx_time")) <= 0.001, "reset_game 后机台动效计时器应清零")
	assert(float(slot_m.get("_high_bill_bonus_fx_time")) <= 0.001, "reset_game 后老虎机验钞动效计时器应清零")
	assert(not (slot_reward.get_node(^"Feedback") as Node3D).visible and not slot_uv_sweep.visible, "reset_game 后老虎机 BillReward 与 UV 扫描束必须完全隐藏")

	root.remove_child(main_inst)
	_free_node_tree(main_inst)


func _sweep_strength(policy: Node3D) -> float:
	var paper: MeshInstance3D = policy.get_node(^"ContractBoard/Parchment") as MeshInstance3D
	var sheet: ShaderMaterial = paper.material_override as ShaderMaterial
	assert(sheet != null and sheet.shader == Props.POLICY_SHADER and sheet == policy.get_meta("sweep_mat"))
	assert(sheet.get_shader_parameter(&"parchment") is Texture2D)
	assert(paper.position.z + paper.mesh.get_aabb().position.z > 4.1)
	return float(sheet.get_shader_parameter(&"sweep_strength"))


func _lit_ticks(policy: Node3D) -> int:
	var lit: int = 0
	for mat: StandardMaterial3D in policy.get_meta("tier_tick_mats"):
		if mat.emission_energy_multiplier >= 1.0:
			lit += 1
	return lit


func _assert_fx_recycled(vm: Node3D, bowl: Node3D) -> void:
	assert(float(vm.get("_magnet_fx_time")) == 0 and float(vm.get("_magnet_target_x")) == 0)
	assert(float(bowl.get("_claim_remaining")) == 0 and int(bowl.get("_claim_pairs")) == 0)
	var claim: Node3D = bowl.get("_claim_rig") as Node3D
	assert(not (claim.get_node(^"Feedback") as Node3D).visible)
	assert(not (claim.get_node(^"Scraps") as Node3D).visible)
	assert(not (claim.get_node(^"ClaimRings") as Node3D).visible)
	assert(not (claim.get_node(^"Fountain") as Node3D).visible)
	assert((bowl.get("_status_label") as Node3D).visible)
	for group: Array in [vm.get("_magnet_waves"), vm.get("_magnet_sparks"),
			claim.get_node(^"Fountain").get_children(), claim.get_node(^"ClaimRings").get_children()]:
		assert(not group.is_empty())
		for mesh: MeshInstance3D in group:
			assert(not mesh.visible and mesh.transform == Transform3D.IDENTITY, str(mesh.name))
			var mat: StandardMaterial3D = mesh.material_override as StandardMaterial3D
			if mat.blend_mode == BaseMaterial3D.BLEND_MODE_ADD:
				assert(mat.albedo_color.a == 0)


func _verify_first_tier_fx(gs: Node, vm: Node3D, bowl: Node3D) -> void:
	vm.call("_show_draw", 1, true)
	_assert_fx_recycled(vm, bowl)
	assert(gs.call("purchase_shop_item", Catalog.ID_LUCKY_MAGNET))
	assert(gs.call("purchase_shop_item", Catalog.ID_PITY_BOWL_UPGRADE))
	bowl.call("_play_claim_fx", 10, 1)
	bowl.call("_sample_claim", 0.6)
	assert(int(bowl.get("_claim_pairs")) == 3)
	vm.call("_show_draw", 2, true)
	vm.call("_process", 0.65 * 0.60)
	var waves: Array = vm.get("_magnet_waves") as Array
	assert((waves[0] as Node3D).visible and not (waves[1] as Node3D).visible)
	assert((waves[0] as Node3D).position.x > 0.42)
	bowl.call("_stop_claim")
	vm.call("_reset_readers")
	_assert_fx_recycled(vm, bowl)
	# A repeated claim and a draw that finish normally must reuse the pool.
	var nodes_before: int = vm.get_child_count() + bowl.get_child_count()
	for i: int in range(2):
		bowl.call("_play_claim_fx", 20, 2)
		vm.call("_show_draw", 1, true)
		bowl.call("_process", 0.45)
		vm.call("_process", 0.45)
		assert((waves[0] as Node3D).visible)
	bowl.call("_process", 0.8)
	vm.call("_process", 0.8)
	_assert_fx_recycled(vm, bowl)
	assert(vm.get_child_count() + bowl.get_child_count() == nodes_before)


func _start_payout_and_waves(vm: Node3D, bowl: Node3D) -> void:
	vm.call("_show_draw", 0, true)
	vm.call("_process", 0.65 * 0.66)
	var magnet: Node3D = vm.get("_magnet_prop_lv2") as Node3D
	assert((magnet.get_node(^"Horseshoe/Feedback") as Node3D).visible)
	bowl.call("_play_claim_fx", 45, 3)
	bowl.call("_sample_claim", 0.55)
	for wave: MeshInstance3D in vm.get("_magnet_waves"):
		assert(wave.visible and wave.position.x < -0.3)
	for spark: MeshInstance3D in vm.get("_magnet_sparks"):
		assert(spark.visible)
	var claim: Node3D = bowl.get("_claim_rig") as Node3D
	for particle: Node3D in claim.get_node(^"Fountain").get_children():
		assert(particle.visible)
	for ring: Node3D in claim.get_node(^"ClaimRings").get_children():
		assert(ring.visible)


func _assert_transients_hidden(prop: Node3D) -> void:
	for part: Node3D in prop.get_meta("transients"):
		assert(not part.visible, "%s retained %s" % [prop.name, part.name])


func _verify_vault_interruptions(shop: Node3D) -> void:
	var items: Array[String] = [Catalog.ID_VIP_CASHOUT_CARD, Catalog.ID_DOUBLE_STAMP, Catalog.ID_COLD_STREAK_POLICY,
			Catalog.ID_NEAR_MISS_TAPE, Catalog.ID_LUCKY_MAGNET, Catalog.ID_SPEED_CUTTER]
	shop.call("_apply_slots", items, false)
	var slots: Array = shop.get("_slots") as Array
	# 1) 分层道具（吸金磁铁）：购入 Lv1（未满级）不锁死悬停预览；购入 Lv2（满级）才置停演锁定。
	var magnet_holder: Node3D = slots[4]["model_root"] as Node3D
	var first: Node3D = magnet_holder.get_child(0) as Node3D
	shop.call("_on_slot_mouse_entered", 4)
	shop.call("_process", 1.48)
	assert((first.get_node(^"Horseshoe/Feedback") as Node3D).visible)
	shop.call("_on_display_clicked", 4)
	_assert_transients_hidden(first)
	assert(magnet_holder.get_child(0).name == &"LuckyMagnetLv2")
	assert(not bool(slots[4]["purchased"]), "未满级分层道具购买 Lv1 后不应锁死悬停预览")
	shop.call("_process", 0.6)
	assert(float(slots[4]["preview_cycle_time"]) > 0.1, "未满级吸金磁铁购买后继续悬停应正常推进演绎")
	shop.call("_on_display_clicked", 4)
	assert(bool(slots[4]["purchased"]), "满级吸金磁铁购买 Lv2 后应置停演标记")
	shop.call("_process", 0.6)
	assert(float(slots[4]["preview_cycle_time"]) == 0.0, "满级道具购买后悬停不应继续推进")

	# 2) 消耗品（双倍印章、补丁胶带）：购买后不锁死悬停预览，鼠标停留仍继续演绎。
	shop.call("_on_slot_mouse_entered", 1)
	shop.call("_process", 0.6)
	shop.call("_on_display_clicked", 1)
	assert(not bool(slots[1]["purchased"]), "双倍印章消耗品购买后不应锁死悬停预览")
	shop.call("_process", 0.5)
	assert(float(slots[1]["preview_cycle_time"]) > 0.8, "双倍印章消耗品购买后悬停应继续演绎")

	shop.call("_on_slot_mouse_entered", 3)
	var tape: Node3D = (slots[3]["model_root"] as Node3D).get_child(0) as Node3D
	shop.call("_on_display_clicked", 3)
	assert(not bool(slots[3]["purchased"]), "补丁胶带消耗品购买后不应锁死悬停预览")
	for cycle: int in range(3):
		shop.call("_process", 2.02 if cycle == 0 else 2.6)
		assert((tape.get_node(^"Feedback/Award") as Label3D).text == ("$40" if cycle == 2 else "$12"))
		assert((tape.get_node(^"Feedback") as Node3D).visible)

	# 3) 退出悬停瞬态平滑淡出（非当帧硬切清零）+ 非 5.2x 抽风快进，而是克制匀速平滑回退。
	items[3] = Catalog.ID_HIGH_BILL_MODULE
	shop.call("_apply_slots", items, false)
	_assert_transients_hidden(tape)
	var reader: Node3D = (slots[3]["model_root"] as Node3D).get_child(0) as Node3D
	shop.call("_on_slot_mouse_entered", 3)
	shop.call("_process", 1.65)
	assert((reader.get_node(^"Feedback") as Node3D).visible)
	var before_exit_elapsed: float = float(slots[3]["preview_cycle_time"])
	shop.call("_on_slot_mouse_exited", 3)
	shop.call("_process", 0.017)
	assert(float(slots[3]["transient_fade"]) > 0.5, "退出悬停当帧不应把瞬态淡出系数硬切清零")
	assert((reader.get_node(^"Feedback") as Node3D).visible, "退出悬停当帧瞬态不应硬切消失")
	assert(float(slots[3]["preview_cycle_time"]) < before_exit_elapsed, "50%~85% 区间退出悬停应沿原路径回退而非快进")
	for _fade_step: int in range(14):
		shop.call("_process", 0.017)
	assert(float(slots[3]["transient_fade"]) <= 0.001, "约 0.18s 后瞬态淡出系数应衰减至 0")
	_assert_transients_hidden(reader)
	shop.call("close_vault", false)
	_assert_transients_hidden(reader)
	assert((reader.get_node(^"Chassis/HalfFedNote") as Node3D).visible)


# Measure only rendered parts, including badge outlines. Keep the transform in
# millimetres so clearances can be compared directly to the builder dimensions.
func _motion_bounds(node: Node3D, parent: Transform3D, envelope: AABB) -> AABB:
	if not node.visible:
		return envelope
	var xf: Transform3D = parent * node.transform
	if node is MeshInstance3D:
		envelope = envelope.merge(xf * (node as MeshInstance3D).mesh.get_aabb())
	elif node is Label3D:
		var label: Label3D = node as Label3D
		var size: Vector2 = label.font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size)
		size = (size + Vector2.ONE * label.outline_size * 2) * label.pixel_size
		var rect: Vector3 = Vector3(size.x, size.y, 0)
		envelope = envelope.merge(xf * AABB(-rect * 0.5, rect))
	for child: Node in node.get_children():
		if child is Node3D:
			envelope = _motion_bounds(child as Node3D, xf, envelope)
	return envelope


func _test_motion_envelopes() -> void:
	var builder: Props = Props.new()
	var shop_script: GDScript = load("res://scripts/table/vault_shop.gd") as GDScript
	var shop: Node3D = shop_script.new() as Node3D
	for kind: String in ["vip_card", "double_stamp", "cold_streak_policy", "high_bill", "near_miss_tape", "bowl_kit", "lucky_magnet", "magnet_lv2", "gold_cutter"]:
		var holder: Node3D = Node3D.new()
		if kind == "magnet_lv2":
			builder.build_magnet(holder, true, 2)
		else:
			builder.build_display(holder, kind)
		var prop: Node3D = holder.get_child(0) as Node3D
		var slot: Dictionary = {"model_root": holder, "base_y": 0.045}
		shop.call("_reset_preview", slot)
		var bounds: AABB = AABB()
		var badge: Node3D = prop.find_child("Feedback", true, false) as Node3D
		var saw_feedback: bool = false
		var max_bill_chassis_y: float = 0.0
		for frame: int in range(201):
			var p: float = frame / 200.0
			Props.sample_motion(prop, p, p * 2.6, true)
			saw_feedback = saw_feedback or badge.visible
			if kind == "high_bill":
				max_bill_chassis_y = maxf(max_bill_chassis_y, (prop.get_node(^"Chassis") as Node3D).position.y)
			bounds = _motion_bounds(prop, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1000), Vector3.ZERO), bounds)
			_verify_mechanism(prop, p)
		if kind == "high_bill":
			assert(max_bill_chassis_y > 0.5 and max_bill_chassis_y <= 1.501, "BillValidator 毫米级 Chassis 震颤幅值应在 (0.5, 1.5] mm: %.3f" % max_bill_chassis_y)
		print("Motion ", kind, " mm ", bounds.position, " .. ", bounds.end)
		assert(saw_feedback and not badge.visible)
		assert(bounds.position.x >= -155 and bounds.end.x <= 155, kind)
		assert(bounds.position.y >= -0.001 and bounds.end.y <= 235, kind)
		assert(bounds.position.z >= -220 and bounds.end.z <= 190, kind)
		for step: int in range(1, 20):
			var elapsed: float = step * 0.13
			shop.call("_advance_preview", slot, prop, true, elapsed)
			var was_badge_visible: bool = badge.visible
			shop.call("_advance_preview", slot, prop, false, 0.017)
			var after_1f: float = float(slot["preview_cycle_time"])
			if elapsed >= 2.6 * 0.50 and elapsed < 2.6 * 0.85:
				assert(after_1f < elapsed, "%s 在 50%%~85%% 区间退出悬停时严禁快进 (before=%.3f, after=%.3f)" % [kind, elapsed, after_1f])
			if was_badge_visible:
				assert(float(slot["transient_fade"]) > 0.5, "%s 退出悬停首帧瞬态不应硬切清零" % kind)
			for j: int in range(64):
				shop.call("_advance_preview", slot, prop, false, 0.017)
				if j >= 12:
					_assert_transients_hidden(prop)
			assert(float(slot["preview_cycle_time"]) == 0.0 and not badge.visible, kind)
			_verify_mechanism(prop, 0)
			shop.call("_advance_preview", slot, prop, true, elapsed)
			shop.call("_reset_preview", slot)
			assert(not badge.visible and holder.scale == Vector3.ONE)
			_verify_mechanism(prop, 0)
		_free_node_tree(holder)
	shop.free()


func _verify_live_motion(live: Array[Node3D], vm: Node3D, bowl: Node3D) -> void:
	var reward: Node3D = vm.get("_high_bill_reward") as Node3D
	var bounds: AABB = AABB(reward.position, Vector3.ZERO)
	var card: Node3D = live[0].get_node(^"Titanium") as Node3D
	var stamp_press: Node3D = live[1].get_node(^"Press") as Node3D
	var knife: Node3D = live[2].get_node(^"Cutter") as Node3D
	var patch: Node3D = live[3].get_node(^"DispenserBody/PatchCarrier") as Node3D
	var prev_stamp_y: float = 0.0
	var cur_midair_stall: int = 0
	var max_midair_stall: int = 0
	for frame: int in range(201):
		var p: float = frame / 200.0
		for prop: Node3D in live:
			if prop.name == &"ColdStreakPolicy":
				Props.policy_pose(prop, 10, p, p * 0.8, true)
			else:
				Props.sample_motion(prop, p, p, true)
		_verify_card_feedback(live[0], p)
		_verify_mechanism(live[1], p)
		_verify_mechanism(live[4], p)
		_verify_mechanism(live[5], p)
		# 桌面版双倍印章：监测半空静止停顿帧数不得超过 15% 周期（30/200 帧）。
		if frame > 0 and stamp_press.position.y > 1.0 and absf(stamp_press.position.y - prev_stamp_y) < 0.05:
			cur_midair_stall += 1
			max_midair_stall = maxi(max_midair_stall, cur_midair_stall)
		else:
			cur_midair_stall = 0
		prev_stamp_y = stamp_press.position.y
		var card_box: AABB = card.transform * AABB(Vector3(-112, -66.5, -5), Vector3(224, 133, 10))
		assert(card_box.position.z >= -5.001)
		var tray_xf: Transform3D = (live[0].get_parent() as Node3D).transform
		var tray_bounds: AABB = _motion_bounds(live[0], tray_xf, AABB(tray_xf.origin, Vector3.ZERO))
		assert(tray_bounds.position.z > 0.4575 and tray_bounds.end.x < 0.422, str(tray_bounds))
		var badge: Label3D = live[0].get_node(^"Feedback/Award") as Label3D
		if badge.is_visible_in_tree():
			var marker: Node3D = live[0].find_parent("Main").get_node(^"CashoutMarker") as Node3D
			var facing: Vector3 = badge.global_position.direction_to(marker.global_position)
			assert(badge.global_basis.z.normalized().dot(facing) > 0.98)
		assert(knife.position.y >= 22.699)
		if absf(knife.rotation.x + PI / 2) > 0.001:
			assert(knife.position.y >= 49.69)
		else:
			# Grip radius above the velvet, blade half-thickness at the brass block.
			assert(knife.position.y - 18 * 0.65 >= 10.999)
			assert(knife.position.y - 4.2 * (1 - 0.04 * 14 / 32) >= 18.569)
		assert(patch.scale.is_equal_approx(Vector3.ONE), "桌面补丁胶带贴纸缩放不应被拉伸/压扁: %s" % str(patch.scale))
		if p == 0.0:
			assert(patch.visible, "桌面补丁胶带静止态应可见外露贴纸头")
		var ext: AABB = patch.transform * AABB(Vector3(0, -0.375, -18.1), Vector3(44, 0.75, 36.2))
		assert(ext.position.y >= 64.124 or ext.position.x > 95)
		bowl.call("_sample_claim", p)
		var claim: Node3D = bowl.get("_claim_rig") as Node3D
		var plume: AABB = _motion_bounds(claim, Transform3D.IDENTITY, AABB())
		assert(plume.position.x >= -0.097 and plume.end.x <= 0.097 and plume.end.y < 0.18)
		assert(plume.position.z >= -0.097 and plume.end.z <= 0.097)
		var fountain: Node3D = claim.get_node(^"Fountain") as Node3D
		for i: int in range(fountain.get_child_count()):
			var particle: MeshInstance3D = fountain.get_child(i) as MeshInstance3D
			if particle.visible:
				var radius: float = (10.1 if i % 2 == 0 else 5.0) * particle.scale.x
				for coin: MeshInstance3D in bowl.get("_bowl_coins"):
					assert(particle.position.distance_to(coin.position * 1000) > radius + 11.6)
				for j: int in range(i):
					var other: Node3D = fountain.get_child(j) as Node3D
					if other.visible:
						assert(particle.position.distance_to(other.position) > radius + (10.1 if j % 2 == 0 else 5.0) * other.scale.x)
				var extent: AABB = particle.transform * particle.mesh.get_aabb()
				assert(extent.position.y > 11 and extent.end.y < 155)
				if Vector2(particle.position.x, particle.position.z).length() > 55:
					assert(extent.position.y > 52)
		vm.call("_sample_magnet_waves", p)
		for wave: MeshInstance3D in vm.get("_magnet_waves"):
			if wave.visible:
				var extent: AABB = wave.transform * wave.mesh.get_aabb()
				assert(extent.position.y > 1.02 and extent.end.y < 1.26 and extent.position.z > 0.105)

		for coin: MeshInstance3D in bowl.get("_bowl_coins"):
			var h: float = 0.0014 * absf(coin.basis.y.y) + 0.0115 * absf(coin.basis.z.y)
			assert(coin.position.y - h >= 0.010499)
			assert(Vector2(coin.position.x, coin.position.z).length() + 0.012 < 0.063)
		vm.call("_update_bill_fx", p)
		bounds = _motion_bounds(reward, Transform3D.IDENTITY, bounds)
	assert(max_midair_stall <= 30, "桌面版 SealSet 半空静止停顿过长: %d/200 帧 (上限 30 帧 / 15%%)" % max_midair_stall)
	# Stay in the gap between the bill buttons and credit display.
	assert(bounds.position.y > 0.56 and bounds.end.y < 0.716, str(bounds))
	bowl.call("_stop_claim")


func _verify_card_feedback(prop: Node3D, p: float) -> void:
	var card: Node3D = prop.get_node(^"Titanium") as Node3D
	var fx: Node3D = prop.get_node(^"Feedback") as Node3D
	var chip: Node3D = card.get_node(^"ChipCore") as Node3D
	var anchor: Vector3 = card.transform.affine_inverse() * fx.position
	assert(anchor.is_equal_approx(chip.position + Vector3.BACK * 6))
	if fx.visible:
		var badge: Label3D = fx.get_node(^"Award") as Label3D
		assert(badge.position.y + anchor.y > 66.5)
		for bit: Node3D in fx.get_node(^"Flecks").get_children():
			assert(bit.position.y >= 0 and bit.position.z >= 3)
		if p < 0.38:
			assert(absf((card.get_node(^"ScanEdge") as Node3D).position.x - chip.position.x) < 6)
			assert(badge.modulate.a == 0)
	if bool(prop.get_meta("shelf")):
		if is_equal_approx(p, 0.31):
			assert(card.position.x < -35)
		if is_equal_approx(p, 0.56):
			assert(card.position.x > 35)


func _verify_mechanism(prop: Node3D, p: float) -> void:
	match prop.name:
		&"VipCard":
			_verify_card_feedback(prop, p)
			var card: Node3D = prop.get_node(^"Titanium") as Node3D
			var box: AABB = card.transform * AABB(Vector3(-112, -66.5, -5), Vector3(224, 133, 10))
			if absf(card.rotation.x + 0.24) > 0.0001 or absf(card.rotation.y) > 0.0001:
				assert(box.position.y >= 43)
			elif box.position.y <= 37:
				assert(box.end.z < 21.6)
				var inset: AABB = card.transform * AABB(Vector3(-109, -63.5, 1.5), Vector3(218, 127, 5))
				assert(inset.end.z < 21.6)
			var back: Vector3 = Vector3(0, 56.6, -1.4)
			var n: Vector3 = Basis(Vector3.RIGHT, -0.24).z
			var projected: float = absf(n.dot(card.basis.x)) * 112 + absf(n.dot(card.basis.y)) * 66.5 + absf(n.dot(card.basis.z)) * 5
			assert((card.position - back).dot(n) - projected > 5.5)
			if p == 0:
				assert(card.position.is_equal_approx(Vector3(0, 96, 0)))
		&"SealSet":
			var press: Node3D = prop.get_node(^"Press") as Node3D
			var pad: Node3D = prop.get_node(^"InkCase") as Node3D
			var is_shelf: bool = bool(prop.get_meta("shelf"))
			if is_shelf:
				assert(pad.rotation.x >= 0.14 and pad.rotation.x <= 0.20, "货架版 InkCase 应保持前倾展示角度 [0.14, 0.20]，实际 %.3f" % pad.rotation.x)
				if press.position.x < 63.499 and press.position.x > -59.999:
					assert(press.position.y >= 60.0, "印章横移高度不足可能碰盒壁: y=%.2f" % press.position.y)
				if press.position.x <= -59.999:
					assert(absf(press.rotation.x - pad.rotation.x) < 0.001, "印章蘸印时应与印泥垫法向倾角对齐")
					assert(press.scale.is_equal_approx(Vector3.ONE), "印章蘸印时不应压瘦变形: %s" % str(press.scale))
					var in_pad: Vector3 = pad.transform.affine_inverse() * press.position
					assert(in_pad.y >= 26.99, "印章穿入印泥垫内部: local_y=%.2f" % in_pad.y)
			else:
				assert(press.position.y >= -0.001)
			if p == 0:
				assert(press.position.is_equal_approx(Vector3(63.5, 0, 0)))
				assert(press.scale.is_equal_approx(Vector3.ONE), "SealSet 静止态 Press.scale 必须为 Vector3.ONE，实际 %s" % str(press.scale))
		&"ColdStreakPolicy":
			_verify_policy_easel_no_front_clip(prop)
			var board: Node3D = prop.get_node(^"ContractBoard") as Node3D
			assert(absf(board.position.x) <= 0.551)
			if p == 0:
				assert(_sweep_strength(prop) == 0)
			if bool(prop.get_meta("shelf")):
				if p >= 0.5 and p < 0.535:
					assert(_lit_ticks(prop) == 10 and _sweep_strength(prop) == 0)
				if p > 0.58 and p < 0.71:
					assert(_lit_ticks(prop) == 10 and _sweep_strength(prop) > 0.9)
				if p >= 0.755:
					assert(_lit_ticks(prop) == 0 and _sweep_strength(prop) == 0)
		&"BillValidator":
			assert(prop.position == Vector3.ZERO, "BillValidator 运动全程不得修改米制 root.position: %s" % str(prop.position))
			var chassis: Node3D = prop.get_node(^"Chassis") as Node3D
			assert(chassis.position.y >= -0.0001 and chassis.position.y <= 1.501, "BillValidator Chassis 震颤应在 [0, 1.5] mm: %.3f" % chassis.position.y)
			var note: Node3D = prop.get_node(^"Chassis/HalfFedNote") as Node3D
			assert(note.scale.is_equal_approx(Vector3.ONE), "BillValidator 纸币运动全程 scale 不应被压扁: %s" % str(note.scale))
			var top_edge: Vector3 = note.transform * Vector3(0.0, 36.0, 0.0)
			assert(top_edge.z >= -72.0, "BillValidator 纸币不应穿出机壳背面: top_z=%.2f" % top_edge.z)
			if p > 0.35 and p < 0.75:
				assert(not note.visible)
			if p == 0:
				assert(chassis.position == Vector3.ZERO)
				assert(note.visible and top_edge.is_equal_approx(Vector3(0.0, 48.0, 53.0)))
		&"NearMissTapeDispenser":
			var bridge: Node3D = prop.get_node(^"DispenserBody/CutterBridge") as Node3D
			var tip: Vector3 = bridge.transform * Vector3(4.4, -0.34, 0)
			assert(tip.is_equal_approx(Vector3(82, 64.125, 0)))
			var patch: Node3D = prop.get_node(^"DispenserBody/PatchCarrier") as Node3D
			assert(patch.scale.is_equal_approx(Vector3.ONE), "NearMissTapeDispenser 贴纸运动全程 scale 不应被拉伸/压扁: %s" % str(patch.scale))
			var ext: AABB = patch.transform * AABB(Vector3(0, -0.375, -18.1), Vector3(44, 0.75, 36.2))
			assert(ext.position.y >= 64.124 or ext.position.z > 40)
			if p == 0:
				assert(patch.visible, "NearMissTapeDispenser 静止态应可见外露贴纸头")
				assert(patch.position.x + 44.0 > 88.0, "静止态外露贴纸头应自然伸出锯齿切刀外侧")
				var tail_mat: ShaderMaterial = prop.get_meta("tail_clip_mat") as ShaderMaterial
				assert(tail_mat != null and bool(tail_mat.get_shader_parameter(&"clip_enabled")), "静止态切刀后侧胶带应启用平面裁剪")
		&"ReinforcedBowl":
			var bowl: Node3D = prop.get_node(^"Tilt") as Node3D
			var flow: Node3D = bowl.get_node(^"RimFlowPivot") as Node3D
			assert(flow.get_child_count() == 13 and flow.rotation == Vector3.ZERO)
			var dome: MeshInstance3D = bowl.get_node(^"EmeraldDome") as MeshInstance3D
			var dome_radius: float = dome.mesh.get_aabb().end.x
			assert(dome_radius >= 24 and dome_radius <= 26)
			var coins: Array = prop.get_meta("coin_nodes") as Array
			assert(coins.size() == 7)
			for ci: int in range(coins.size()):
				var coin: MeshInstance3D = coins[ci] as MeshInstance3D
				var radius: float = (coin.mesh as CylinderMesh).top_radius
				var reach: float = Vector2(radius, 2.51).length()
				var center: float = Vector2(coin.position.x, coin.position.z).length()
				assert(center - reach > dome_radius and center + reach < 50)
				for j: int in range(ci):
					var lower: Node3D = coins[j] as Node3D
					var diff: Vector3 = coin.position - lower.position
					if diff.length() < 2 * reach:
						assert(coin.basis.y.is_equal_approx(lower.basis.y))
						assert(diff.dot(lower.basis.y) >= 2.51 + 1.6)
				if p == 0:
					assert(absf(coin.rotation.x) > 0.05)
				var h: float = 1.6 * absf(coin.basis.y.y) + 13.5 * absf(coin.basis.z.y)
				assert(coin.position.y - h >= 11.999)
				var r: float = Vector2(coin.position.x, coin.position.z).length()
				assert(r - 13.6 > 18 and r + 13.6 < 50)
				if p == 0:
					assert(coin.position.is_equal_approx(coin.get_meta("rest_pos") as Vector3))
			if p == 0:
				assert(not (bowl.get_node(^"Scraps") as Node3D).visible)
		&"LuckyMagnetLv1", &"LuckyMagnetLv2":
			var chip: Node3D = prop.get_node(^"Horseshoe/GoldChip0") as Node3D
			var north: Node3D = prop.get_node(^"Horseshoe/GoldChip1") as Node3D
			var low: Node3D = prop.get_node(^"Horseshoe/RejectedChip") as Node3D
			assert(absf(north.position.y - Props._cap_height(north.rotation.x)) < 0.001)
			assert(north.basis.y.z > 0.8 and chip.basis.y.z > 0.75)
			if low.visible:
				var low_bounds: AABB = low.transform * AABB(Vector3(-15.8, -3, -15.8), Vector3(31.6, 6, 31.6))
				assert(low_bounds.position.x >= -155 and low_bounds.end.x <= 155)
				assert(low_bounds.position.z > 14.1 or low_bounds.end.x < -57)
				var north_bounds: AABB = north.transform * AABB(Vector3(-16.32, -2.6, -16.32), Vector3(32.64, 5.2, 32.64))
				assert(not north_bounds.intersects(low_bounds))
			if is_equal_approx(p, 0.16):
				assert(low.visible and low.position.z > 60 and chip.position.z > 60)
			if is_equal_approx(p, 0.475):
				assert(low.visible and low.position.z < 30 and chip.position.z < 24)
			if is_equal_approx(p, 0.63):
				assert(low.visible and low.position.x < -95 and low.position.y > 178)
			var gap: float = chip.position.y - 150.6 - absf(chip.basis.y.y) * 2.6 - absf(chip.basis.z.y) * 16.32
			assert(gap >= -0.001)
			if (prop.get_node(^"Horseshoe/Feedback") as Node3D).visible:
				assert(absf(gap) < 0.001 and absf(chip.position.z) < 0.001)
			if p == 0:
				assert(not (prop.get_node(^"Horseshoe/RejectedChip") as Node3D).visible)
		&"LetterOpener":
			var knife: Node3D = prop.get_node(^"Cutter") as Node3D
			if absf(knife.rotation.z - deg_to_rad(21)) > 0.0001:
				assert(knife.position.y >= 138.99)
			var strip: Node3D = prop.get_node(^"TicketStrip") as Node3D
			if strip.visible:
				assert(absf(strip.position.z) < 0.01, "TicketStrip 应布置于刀刃真实斩切平面 z=0，实际 z=%.2f" % strip.position.z)
				if p < 0.50:
					assert(absf((strip.get_child(0) as Node3D).position.z) < 0.01, "斩断前票条左半应共面于 z=0，不可前偏悬空")
					assert(absf((strip.get_child(1) as Node3D).position.z) < 0.01, "斩断前票条右半应共面于 z=0，不可前偏悬空")
			if p == 0:
				assert(not strip.visible)
				var grip: Vector3 = knife.transform.affine_inverse() * (prop.get_node(^"GripSeat") as Node3D).position
				var blade: Vector3 = knife.transform.affine_inverse() * (prop.get_node(^"BladeSeat") as Node3D).position
				assert(absf(grip.y + 17 - (grip.x + 113) / 8) < 0.001)
				assert(absf(blade.y + 17 - (blade.x - 42) * 0.7 / 32) < 0.001)


func _assert_pose_trees_equal(a: Node3D, b: Node3D, label: String) -> void:
	assert(a.visible == b.visible, "%s 节点 %s 可见性不一致" % [label, a.name])
	assert(a.position.is_equal_approx(b.position), "%s 节点 %s 位置不一致: %s vs %s" % [label, a.name, str(a.position), str(b.position)])
	assert(a.rotation.is_equal_approx(b.rotation), "%s 节点 %s 旋转不一致: %s vs %s" % [label, a.name, str(a.rotation), str(b.rotation)])
	assert(a.scale.is_equal_approx(b.scale), "%s 节点 %s 缩放不一致: %s vs %s" % [label, a.name, str(a.scale), str(b.scale)])
	assert(a.get_child_count() == b.get_child_count(), "%s 节点 %s 子树数量不一致" % [label, a.name])
	for i: int in range(a.get_child_count()):
		var ca: Node = a.get_child(i)
		var cb: Node = b.get_child(i)
		if ca is Node3D and cb is Node3D:
			_assert_pose_trees_equal(ca as Node3D, cb as Node3D, label)


func _test_shop_prop_motion_parity_and_shaders() -> void:
	# 1) 验证 ShopPropMotion 直接调用与 ShopPropBuilder 薄转发结果完全一致
	var builder: Props = Props.new()
	for kind: String in ["vip_card", "double_stamp", "cold_streak_policy", "high_bill", "near_miss_tape", "bowl_kit", "lucky_magnet", "gold_cutter"]:
		var ha: Node3D = Node3D.new()
		var hb: Node3D = Node3D.new()
		builder.build_display(ha, kind)
		builder.build_display(hb, kind)
		var pa: Node3D = ha.get_child(0) as Node3D
		var pb: Node3D = hb.get_child(0) as Node3D
		for phase: float in [0.0, 0.25, 0.55, 0.74, 0.92, 1.0]:
			Motion.sample_motion(pa, phase, phase * 2.6, true, true)
			Props.sample_motion(pb, phase, phase * 2.6, true, true)
			_assert_pose_trees_equal(pa, pb, "%s@%.2f" % [kind, phase])
		Motion.sample_motion(pa, 0.65, 1.3, true, true)
		Props.sample_motion(pb, 0.65, 1.3, true, true)
		Motion.apply_transient_fade(pa, 0.45)
		Props.apply_transient_fade(pb, 0.45)
		_assert_pose_trees_equal(pa, pb, "%s@fade" % kind)
		Motion.hide_transients(pa)
		Props.hide_transients(pb)
		_assert_pose_trees_equal(pa, pb, "%s@hide" % kind)
		_free_node_tree(ha)
		_free_node_tree(hb)

	# BillReward / BowlClaim / set_blade_glint / cap_height / live_phase 薄转发一致
	var ra: Node3D = Node3D.new()
	var rb: Node3D = Node3D.new()
	var br_a: Node3D = builder.build_bill_reward(ra)
	var br_b: Node3D = builder.build_bill_reward(rb)
	for phase: float in [0.0, 0.58, 0.78, 1.0]:
		Motion.bill_reward(br_a, phase)
		Props.bill_reward(br_b, phase)
		_assert_pose_trees_equal(br_a, br_b, "BillReward@%.2f" % phase)
	_free_node_tree(ra)
	_free_node_tree(rb)

	var ca: Node3D = Node3D.new()
	var cb: Node3D = Node3D.new()
	var cl_a: Node3D = builder.build_claim(ca)
	var cl_b: Node3D = builder.build_claim(cb)
	for phase: float in [0.0, 0.22, 0.65, 1.0]:
		Motion.swirl(cl_a, phase, false)
		Props.swirl(cl_b, phase, false)
		_assert_pose_trees_equal(cl_a, cl_b, "BowlClaim@%.2f" % phase)
	_free_node_tree(ca)
	_free_node_tree(cb)

	var ma: StandardMaterial3D = StandardMaterial3D.new()
	var mb: StandardMaterial3D = StandardMaterial3D.new()
	Motion.set_blade_glint(ma, 0.42, 0.9, Color(0.9, 0.95, 1.0))
	Props.set_blade_glint(mb, 0.42, 0.9, Color(0.9, 0.95, 1.0))
	assert(is_equal_approx(ma.uv1_offset.x, mb.uv1_offset.x) and ma.albedo_color.is_equal_approx(mb.albedo_color))
	assert(is_equal_approx(Motion.cap_height(1.18), Props._cap_height(1.18)))
	assert(is_equal_approx(Motion.live_phase(0.35, 0.70), Props.live_phase(0.35, 0.70)))

	# 2) 验证全部 .gdshader 文件均可正常加载且无编译报错
	var shader_dir: DirAccess = DirAccess.open("res://assets/shaders")
	assert(shader_dir != null, "无法打开着色器目录 res://assets/shaders")
	var shader_files: PackedStringArray = PackedStringArray()
	shader_dir.list_dir_begin()
	var fname: String = shader_dir.get_next()
	while fname != "":
		if not shader_dir.current_is_dir() and fname.ends_with(".gdshader"):
			shader_files.append(fname)
		fname = shader_dir.get_next()
	shader_dir.list_dir_end()
	assert(shader_files.size() >= 5, "着色器数量异常: %d" % shader_files.size())
	assert(shader_files.has("prop_plane_clip.gdshader"), "缺少 prop_plane_clip.gdshader")
	assert(shader_files.has("policy_surface_sweep.gdshader"), "缺少 policy_surface_sweep.gdshader")
	for sname: String in shader_files:
		var spath: String = "res://assets/shaders/" + sname
		var shader_res: Resource = ResourceLoader.load(spath)
		assert(shader_res is Shader, "着色器加载失败: %s" % spath)
		var sh: Shader = shader_res as Shader
		assert(not sh.code.strip_edges().is_empty(), "着色器源码为空: %s" % spath)
		var uniforms: Array = sh.get_shader_uniform_list()
		assert(not uniforms.is_empty(), "着色器解析 uniform 失败（可能存在语法或编译错误）: %s" % spath)
		var smat: ShaderMaterial = ShaderMaterial.new()
		smat.shader = sh
		assert(smat.shader == sh)
