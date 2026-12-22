extends SceneTree

## 阶段 2C 高面额刮刮乐（$5 / $10 / $20）完整自动化自检：
## 1. 3 款刮刮乐有限卷筒奖池 95%~96% 理论 RTP、100% 派奖守恒、乘数/BONUS 金额精确性与吸金磁铁优势抽卡
## 2. $300 项目执照解锁、祖母绿 + 鎏金房间霓虹氛围切换、真实 ScratchMachineModule / ScratchTableModule 装配
## 3. 高面额投钞（$10/$20/$50 与 high_bill_module $100/$500 +$15）、扫描仪 JP/RTP 与 $5 强制换新卷
## 4. ScratchCard3D 遮罩刮涂与 65% 自动清箔、零常驻 SubViewport
## 5. 废卡加权回收点数（$5=2/$10=3/$20=5）、与拉片票 TrashPile 隔离及 PityBowl 返现
## 6. 连黑保险 + 双倍印章 ×2 + PayoutVoucher(VISUAL_SCRATCH_CARD) + CashoutTray VIP 叠兑
## 7. 三槽往返热切换零数据丢失/零节点泄漏、HUD 模式文案适配、破产/重开与新音效注册
## Run with: godot --headless --path . --script res://scripts/core/test_stage_2c_scratch_off.gd

const Catalog = preload("res://scripts/core/shop_catalog.gd")
const CardPrint = preload("res://scripts/scratch/scratch_card_print.gd")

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

	_test_scratch_pools_rtp_conservation_and_math()
	_test_scratch_card_3d_mask_and_auto_clear()
	_test_license_unlock_atmosphere_and_machine_features()
	_test_pity_points_combo_settlement_and_cashout()
	_test_round_trip_hud_bankruptcy_reset_and_sfx()

	print("阶段 2C 高面额刮刮乐（$5/$10/$20）完整单元测试全部通过")
	quit(0)
	return true


func _test_scratch_pools_rtp_conservation_and_math() -> void:
	var themes: Array[ScratchThemes.ScratchThemeData] = ScratchThemes.create_all()
	assert(themes.size() == 3, "应包含 3 款高面额刮刮乐主题")

	var expected_prices: Array[int] = [5, 10, 20]
	var expected_tops: Array[int] = [1000, 2500, 10000]
	var expected_win_nums: Array[int] = [2, 3, 4]
	var expected_spots: Array[int] = [6, 8, 10]

	for idx: int in range(themes.size()):
		var theme: ScratchThemes.ScratchThemeData = themes[idx]
		assert(theme.price == expected_prices[idx], "%s 单价应为 $%d" % [theme.display_name, expected_prices[idx]])
		assert(theme.top_prize == expected_tops[idx], "%s 头奖应为 $%d" % [theme.display_name, expected_tops[idx]])
		assert(theme.winning_number_count == expected_win_nums[idx])
		assert(theme.player_spot_count == expected_spots[idx])

		var theo_rtp: float = theme.get_theoretical_rtp()
		assert(theo_rtp >= 95.0 and theo_rtp <= 96.0, "%s 理论基础 RTP 应在 95%%~96%%，实际 %.2f%%" % [theme.display_name, theo_rtp])

		var pool: ScratchDealPool = ScratchDealPool.new(theme, 2026 + idx * 17)
		assert(pool.get_remaining_count() == theme.roll_size)
		assert(pool.get_remaining_jackpot_count() >= 1)
		assert(absf(pool.get_remaining_expected_rtp() - theo_rtp) < 0.05)

		# 抽空整卷，逐张核对匹配号码、BONUS、乘数反推金额精确性与总派奖 100% 守恒
		var expected_total_payout: int = theme.get_total_roll_payout()
		var expected_tier_counts: Dictionary = {}
		for tier: ScratchThemes.ScratchPrizeTier in theme.prize_tiers:
			expected_tier_counts[tier.payout] = int(expected_tier_counts.get(tier.payout, 0)) + tier.card_count

		var actual_total_payout: int = 0
		var actual_tier_counts: Dictionary = {}
		var saw_multiplier_gt_1: bool = false
		var saw_bonus_win: bool = false
		var saw_near_miss: bool = false

		var all_cards: Array[ScratchCardData] = pool.draw_cards(theme.roll_size, 0.0)
		assert(all_cards.size() == theme.roll_size)
		assert(pool.get_remaining_count() == 0)
		assert(pool.get_remaining_jackpot_count() == 0)
		assert(pool.get_remaining_expected_rtp() == 0.0)

		for card: ScratchCardData in all_cards:
			assert(card.winning_numbers.size() == theme.winning_number_count)
			assert(card.player_spots.size() == theme.player_spot_count)
			var win_set: Dictionary = {}
			for wn: int in card.winning_numbers:
				assert(not win_set.has(wn), "同一张卡中奖号码不得重复")
				win_set[wn] = true

			var manual_match_sum: int = 0
			for spot: Dictionary in card.player_spots:
				var num: int = int(spot["number"])
				var is_m: bool = bool(spot["is_match"])
				assert(is_m == win_set.has(num), "spot is_match 标志必须与中奖号码集合 100% 一致")
				if is_m:
					manual_match_sum += int(spot["prize"])
				if bool(spot["is_near_miss"]):
					saw_near_miss = true

			var mult: int = card.multiplier_value if card.has_multiplier_zone else 1
			var bonus: int = card.bonus_prize if card.has_bonus_zone else 0
			if mult > 1:
				saw_multiplier_gt_1 = true
			if bonus > 0:
				saw_bonus_win = true

			var expected_card_payout: int = manual_match_sum * mult + bonus
			assert(card.compute_base_payout() == expected_card_payout, "单张基础派奖计算不一致")
			assert(card.total_payout == expected_card_payout, "出票时总派奖应等于基础派奖")
			actual_total_payout += expected_card_payout
			if expected_card_payout > 0:
				actual_tier_counts[expected_card_payout] = int(actual_tier_counts.get(expected_card_payout, 0)) + 1

		assert(actual_total_payout == expected_total_payout, "%s 整卷派奖必须 100%% 守恒: %d vs %d" % [theme.display_name, actual_total_payout, expected_total_payout])
		for k: Variant in expected_tier_counts.keys():
			assert(
				int(actual_tier_counts.get(k, 0)) == int(expected_tier_counts[k]),
				"%s 档位 $%s 张数不匹配" % [theme.display_name, str(k)]
			)
		assert(saw_near_miss, "%s 应生成擦肩 Near-Miss 号码" % theme.display_name)
		if theme.has_multiplier_zone:
			assert(saw_multiplier_gt_1, "%s 应出现 >1X 乘数" % theme.display_name)
		if theme.has_bonus_zone:
			assert(saw_bonus_win, "%s 应出现 BONUS 速赢金额" % theme.display_name)

		# 校验售罄后再抽 1 张自动换新卷
		var next_batch: Array[ScratchCardData] = pool.draw_cards(1, 0.0)
		assert(next_batch.size() == 1 and pool.get_remaining_count() == theme.roll_size - 1)

		# 校验吸金磁铁 advantage_chance = 1.0：前半卷显著高于后半卷且整卷 100% 守恒
		pool.reset_roll()
		var half: int = theme.roll_size / 2
		var first_half: Array[ScratchCardData] = pool.draw_cards(half, 1.0)
		var second_half: Array[ScratchCardData] = pool.draw_cards(theme.roll_size - half, 1.0)
		var first_sum: int = 0
		var second_sum: int = 0
		for c: ScratchCardData in first_half:
			first_sum += c.total_payout
		for c: ScratchCardData in second_half:
			second_sum += c.total_payout
		assert(first_sum + second_sum == expected_total_payout, "%s 吸金磁铁抽空后总派奖必须 100%% 守恒" % theme.display_name)
		assert(first_sum > second_sum, "%s 吸金磁铁前半卷派奖 ($%d) 应高于后半卷 ($%d)" % [theme.display_name, first_sum, second_sum])

		print("%s  $%d  %d张  总派奖 $%d  理论 RTP %.2f%%" % [
			theme.display_name,
			theme.price,
			theme.roll_size,
			expected_total_payout,
			theo_rtp
		])


func _test_scratch_card_3d_mask_and_auto_clear() -> void:
	var theme: ScratchThemes.ScratchThemeData = ScratchThemes.create_black_diamond_vip()
	var pool: ScratchDealPool = ScratchDealPool.new(theme, 9001)
	var card_data: ScratchCardData = pool.draw_cards(1, 0.0)[0]

	var card_script: GDScript = ResourceLoader.load("res://scripts/scratch/scratch_card_3d.gd") as GDScript
	assert(card_script != null)
	var card_3d: Node3D = card_script.new() as Node3D
	root.add_child(card_3d)
	card_3d.call("setup", card_data, theme)

	var zones: Array[Dictionary] = CardPrint.get_zones_for_theme(theme)
	assert(int(card_3d.call("get_zone_count")) == zones.size())
	assert(int(card_3d.call("get_revealed_zone_count")) == 0)
	assert(bool(card_3d.call("has_unrevealed_zone")))

	# 沿第 0 刮区（顶部中奖号码区）模拟硬币拖拽刮涂，验证达到 65% 后自动清箔并揭晓
	var z0_rect: Rect2 = zones[0]["uv_rect"] as Rect2
	var revealed_events: Array[int] = []
	card_3d.connect("zone_revealed", func(z_idx: int, _p: int, _m: bool, _nm: bool) -> void:
		revealed_events.append(z_idx)
	)
	for step_i: int in range(18):
		var u: float = lerpf(z0_rect.position.x + 0.01, z0_rect.end.x - 0.01, float(step_i) / 17.0)
		var v: float = z0_rect.position.y + z0_rect.size.y * 0.5
		card_3d.call("scratch_at_uv", Vector2(u, v), 18)
	assert(revealed_events.has(0), "第 0 刮区刮除达标后应自动清空残余银箔并触发 zone_revealed")
	assert(card_data.winning_numbers_revealed)
	assert(float(card_3d.call("get_zone_coverage", 0)) >= 0.99)

	# 其余刮区使用一键快刮逐个揭晓
	var all_done: Array[bool] = [false]
	card_3d.connect("all_zones_revealed", func(_c: ScratchCardData) -> void:
		all_done[0] = true
	)
	var safety: int = 0
	while bool(card_3d.call("has_unrevealed_zone")) and safety < 30:
		safety += 1
		assert(bool(card_3d.call("quick_scratch_next_zone", 1.0)))
	assert(not bool(card_3d.call("has_unrevealed_zone")))
	assert(all_done[0], "全部刮区揭晓后应触发 all_zones_revealed")
	assert(card_data.is_fully_revealed())

	# 校验无常驻 SubViewport 泄漏
	assert(_count_subviewports(card_3d) == 0, "ScratchCard3D 不应残留任何活跃 SubViewport")

	_free_node_tree(card_3d)


func _test_license_unlock_atmosphere_and_machine_features() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	assert(gs != null)
	gs.call("reset_game", 3000)

	# 1) 校验 GameModeRegistry 配置与 $300 执照价格、祖母绿 + 鎏金主题色
	var cfg: GameModeConfig = GameModeRegistry.get_mode(GameModeRegistry.MODE_SCRATCH_OFF)
	assert(cfg != null and cfg.is_implemented)
	assert(cfg.unlock_price == 300, "刮刮乐执照应为 $300，实际 $%d" % cfg.unlock_price)
	assert(cfg.neon_left_color.is_equal_approx(Color("18e08e")))
	assert(cfg.neon_right_color.is_equal_approx(Color("ffd24c")))
	assert(cfg.machine_scene_path == "res://scenes/scratch_dispenser.tscn")
	assert(cfg.table_module_script_path == "res://scripts/modules/scratch_table_module.gd")

	var lic: Catalog.ShopItemData = Catalog.get_license_item("license_scratch_off")
	assert(lic != null and lic.get_price_for_level(0) == 300)

	# 2) 加载主场景，在 LicenseRack 购买 $300 执照并切入刮刮乐模式
	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var main_inst: Node3D = packed.instantiate() as Node3D
	root.add_child(main_inst)

	assert(bool(gs.call("purchase_game_mode_license", "license_scratch_off")))
	assert(int(gs.get("cash")) == 2700)
	assert(bool(gs.call("is_game_mode_unlocked", GameModeRegistry.MODE_SCRATCH_OFF)))

	assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_SCRATCH_OFF)))
	assert(str(gs.get("active_game_mode")) == GameModeRegistry.MODE_SCRATCH_OFF)

	var colors: Array[Color] = main_inst.call("get_room_atmosphere_colors") as Array[Color]
	assert(colors[0].is_equal_approx(Color("18e08e")), "房间左霓虹应切为祖母绿")
	assert(colors[1].is_equal_approx(Color("ffd24c")), "房间右霓虹应切为鎏金色")

	var m_mod: StationModuleBase = main_inst.call("get_active_machine_module") as StationModuleBase
	var t_mod: StationModuleBase = main_inst.call("get_active_table_module") as StationModuleBase
	var expected_m_script: GDScript = ResourceLoader.load("res://scripts/modules/scratch_machine_module.gd") as GDScript
	var expected_t_script: GDScript = ResourceLoader.load("res://scripts/modules/scratch_table_module.gd") as GDScript
	assert(m_mod != null and m_mod.get_script() == expected_m_script, "中槽应挂载真实 ScratchMachineModule")
	assert(t_mod != null and t_mod.get_script() == expected_t_script, "左槽应挂载真实 ScratchTableModule")

	# 3) 校验默认投钞 & high_bill_module 升级 $100 / $500 赠额 +$15
	assert(not bool(m_mod.call("is_high_bill_upgraded")))
	assert(bool(m_mod.call("insert_bill_amount", 20)))
	assert(int(gs.get("machine_credit")) == 20)

	assert(bool(gs.call("purchase_shop_item", Catalog.ID_HIGH_BILL_MODULE)))
	assert(bool(m_mod.call("is_high_bill_upgraded")), "购入大面额验钞模块后应切换显示 $100/$500 投钞组")
	assert(bool(m_mod.call("insert_bill_amount", 500)))
	assert(int(gs.get("machine_credit")) == 535, "投入 $500 应触发 +$15 赠额，机台额度应为 $535，实际 $%d" % int(gs.get("machine_credit")))

	# 4) 校验 deal_scanner 透视 JP/RTP 与付费强制换新卷
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_DEAL_SCANNER)))
	var scan_text: String = str(m_mod.call("get_scanner_text", 0))
	assert(scan_text.contains("JP:") and scan_text.contains("RTP:"), "扫描仪应显示 JP 与 RTP，实际: %s" % scan_text)

	m_mod.call("select_column", 2, false) # $20 黑金大满贯
	assert(int(m_mod.call("get_selected_column")) == 2)
	var bought: Array[ScratchCardData] = m_mod.call("buy_cards_immediate", 5) as Array[ScratchCardData]
	assert(bought.size() == 5, "BUY 5 应售出 5 张 $20 刮刮乐")
	assert(int(gs.get("machine_credit")) == 435, "5 张 $20 应扣除 $100 额度")
	assert((gs.get("unopened_scratch_cards") as Array).size() == 5)
	assert((gs.get("unopened_tickets") as Array).is_empty(), "刮刮乐队列应与拉片票队列严格隔离")

	var pool_2: ScratchDealPool = m_mod.call("get_pool", 2) as ScratchDealPool
	assert(pool_2.get_remaining_count() == pool_2.get_theme().roll_size - 5)
	var roll_before: int = int(m_mod.call("get_roll_number", 2))
	var cash_before_reload: int = int(gs.get("cash"))
	assert(bool(m_mod.call("force_reload_column", 2)), "购入扫描仪后应支持付费强制换新卷")
	assert(int(gs.get("cash")) == cash_before_reload - Catalog.FORCE_RELOAD_COST)
	assert(int(m_mod.call("get_roll_number", 2)) == roll_before + 1)
	assert(pool_2.get_remaining_count() == pool_2.get_theme().roll_size)

	# 5) 校验无常驻 SubViewport
	assert(_count_subviewports(m_mod) == 0, "ScratchMachineModule 不应残留常驻 SubViewport")
	assert(_count_subviewports(t_mod) == 0, "ScratchTableModule 不应残留常驻 SubViewport")

	_free_node_tree(main_inst)
	gs.call("reset_game", 100)


func _test_pity_points_combo_settlement_and_cashout() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	var eb: Node = root.get_node_or_null("EventBus")
	assert(gs != null and eb != null)
	gs.call("reset_game", 2000)

	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var main_inst: Node3D = packed.instantiate() as Node3D
	root.add_child(main_inst)

	assert(bool(gs.call("unlock_game_mode", GameModeRegistry.MODE_SCRATCH_OFF)))
	assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_SCRATCH_OFF)))
	eb.emit_signal("station_changed", "table")

	var t_mod: StationModuleBase = main_inst.call("get_active_table_module") as StationModuleBase
	var pity_bowl: Node3D = main_inst.get_node("TearTableRoot/PityBowl") as Node3D
	var cashout_tray: Node3D = main_inst.get_node("CashoutTrayRoot/CashoutTray") as Node3D
	assert(t_mod != null and pity_bowl != null and cashout_tray != null)

	# 购买 2A 全局道具：连黑保底保险单 + 双倍印章 + VIP 返利卡
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_COLD_STREAK_POLICY)))
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_DOUBLE_STAMP)))
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_VIP_CASHOUT_CARD)))
	assert(int(gs.get("double_stamp_charges")) == 3)

	# 1) 测试加权废卡点数：$5=+2, $10=+3, $20=+5；以及 10 张废卡攒 1 层连黑且绝不消耗双倍印章
	var dud_specs: Array[int] = [5, 10, 20, 20, 20, 20, 20, 20, 20, 20]
	var expected_pts: int = 2 + 3 + 8 * 5 # = 45 点 (> 40 门槛)
	gs.set("machine_credit", 500)
	for i: int in range(dud_specs.size()):
		var price: int = dud_specs[i]
		var dud: ScratchCardData = _make_custom_scratch_card(5000 + i, price, 0, 1, 0)
		var batch: Array[ScratchCardData] = [dud]
		assert(bool(gs.call("add_dispensed_scratch_cards", batch)))
		t_mod.call("draw_next_card_immediate")
		t_mod.call("settle_active_card_immediate")

	assert(int(gs.get("trash_count")) == expected_pts, "废卡加权点数应为 %d，实际 %d" % [expected_pts, int(gs.get("trash_count"))])
	assert(int(t_mod.call("get_waste_card_count")) == 10)
	assert(int(gs.get("loss_streak")) == 10, "10 张未中奖刮刮卡应累积 10 连黑")
	assert(int(gs.get("double_stamp_charges")) == 3, "未中奖刮刮卡绝不可消耗双倍印章")
	assert(bool(pity_bowl.call("is_ready_to_claim")), "45 点应满足 40 点回收碗返现条件")

	# 触发回收碗兑换：消耗 40 点 -> +$10，剩余 5 点
	var cash_before_pity: int = int(gs.get("cash"))
	var rebate: int = int(pity_bowl.call("try_claim_rebate"))
	assert(rebate == 10, "废卡点数满 40 应换回 $10，实际 $%d" % rebate)
	assert(int(gs.get("cash")) == cash_before_pity + 10)
	assert(int(gs.get("trash_count")) == 5, "消耗 40 点后应准确剩余 5 点，实际 %d" % int(gs.get("trash_count")))

	# 2) 中奖连招测试：基础 $100 (匹配 $20 × 5X) -> 连黑 1 层 (+10%) = $110 -> 双倍印章 ×2 = $220
	var win_card: ScratchCardData = _make_custom_scratch_card(6001, 20, 20, 5, 0)
	assert(win_card.compute_base_payout() == 100)
	var win_batch: Array[ScratchCardData] = [win_card]
	assert(bool(gs.call("add_dispensed_scratch_cards", win_batch)))
	t_mod.call("draw_next_card_immediate")
	t_mod.call("settle_active_card_immediate")

	assert(win_card.cold_streak_stacks == 1)
	assert(win_card.payout_multiplier == 2)
	assert(win_card.total_payout == 220, "连黑1层 + 双倍印章结算应为 $220，实际 $%d" % win_card.total_payout)
	assert(int(gs.get("loss_streak")) == 0, "刮刮乐中奖后连黑应清零")
	assert(int(gs.get("double_stamp_charges")) == 2, "中奖后双倍印章应消耗 1 次剩余 2 次")

	# 校验生成 PayoutVoucher(VISUAL_SCRATCH_CARD) 并堆入右侧 CashoutTray
	var vouchers: Array = gs.get("pending_vouchers") as Array
	assert(vouchers.size() == 1)
	var v: PayoutVoucher = vouchers[0] as PayoutVoucher
	assert(v.source_mode == PayoutVoucher.MODE_SCRATCH_OFF)
	assert(v.visual_kind == PayoutVoucher.VISUAL_SCRATCH_CARD)
	assert(v.payout == 220)
	assert(int(cashout_tray.call("get_stacked_count")) == 1)
	assert(int(cashout_tray.call("get_pending_total")) == 220)

	# 兑奖台一键兑现叠加 VIP +15%：$220 + ceil(220 * 0.15 = 33) = $253
	var cashed: int = int(cashout_tray.call("cash_out"))
	assert(cashed == 253, "VIP 叠兑返利应实收 $253，实际 $%d" % cashed)
	assert(int(cashout_tray.call("get_stacked_count")) == 0)

	_free_node_tree(main_inst)
	gs.call("reset_game", 100)


func _test_round_trip_hud_bankruptcy_reset_and_sfx() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	var eb: Node = root.get_node_or_null("EventBus")
	assert(gs != null and eb != null)
	gs.call("reset_game", 1500)

	# 1) 验证新程序化音效注册
	var sfx_script: GDScript = ResourceLoader.load("res://scripts/audio/sfx_manager.gd") as GDScript
	var sfx: Node = sfx_script.new() as Node
	root.add_child(sfx)
	assert(bool(sfx.call("has_sfx", "foil_scratch")), "SfxManager 缺少 foil_scratch")
	assert(bool(sfx.call("has_sfx", "zone_reveal")), "SfxManager 缺少 zone_reveal")
	assert(bool(sfx.call("has_sfx", "multiplier_pop")), "SfxManager 缺少 multiplier_pop")
	root.remove_child(sfx)
	sfx.free()

	# 2) 主场景三槽往返热切换 + HUD 文案适配 + 零数据丢失/零节点泄漏
	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var main_inst: Node3D = packed.instantiate() as Node3D
	root.add_child(main_inst)

	assert(bool(gs.call("unlock_game_mode", GameModeRegistry.MODE_SCRATCH_OFF)))
	assert(bool(gs.call("insert_bill", 100)))

	# 在 pull_tab 放入 1 张未撕拉片票
	var pt_ticket: TicketData = TicketData.new(7001, "karrots", 1)
	pt_ticket.add_window(["tomato", "pickle", "onion"], 0, false)
	var pt_batch: Array[TicketData] = [pt_ticket]
	assert(bool(gs.call("add_dispensed_tickets", pt_batch)))

	# 切到 scratch_off 放入 2 张未刮刮刮卡，检查 HUD 底栏文案与翻面按钮隐藏
	assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_SCRATCH_OFF)))
	var sc1: ScratchCardData = _make_custom_scratch_card(7101, 5, 0, 1, 0)
	var sc2: ScratchCardData = _make_custom_scratch_card(7102, 10, 0, 1, 0)
	var sc_batch: Array[ScratchCardData] = [sc1, sc2]
	assert(bool(gs.call("add_dispensed_scratch_cards", sc_batch)))
	eb.emit_signal("station_changed", "table")

	var hud: CanvasLayer = main_inst.get_node("HUD") as CanvasLayer
	var table_bar: Control = hud.find_child("TableActionBar", true, false) as Control
	assert(table_bar != null and table_bar.visible, "刮刮乐桌面有未刮卡时 HUD 桌面底栏应可见")
	var found_quick_scratch: bool = false
	var found_auto_scratch: bool = false
	var flip_hidden: bool = true
	for btn: Node in table_bar.find_children("*", "Button", true, false):
		var b: Button = btn as Button
		if b.text.contains("快刮"):
			found_quick_scratch = true
		elif b.text.contains("连刮"):
			found_auto_scratch = true
		elif b.text.contains("翻面") and b.visible:
			flip_hidden = false
	assert(found_quick_scratch, "刮刮乐模式下快捷按钮文案应包含「快刮」")
	assert(found_auto_scratch, "刮刮乐模式下自动按钮文案应包含「连刮」")
	assert(flip_hidden, "刮刮乐模式下应隐藏不适用的「翻面」按钮")

	# 回到机台工位执行 3 轮快速往返切换，校验零数据丢失与零节点泄漏
	eb.emit_signal("station_changed", "machine")
	var m_container: Node3D = main_inst.get_node("VendingMachineRoot/MachineBay/ActiveMachineModule") as Node3D
	var t_container: Node3D = main_inst.get_node("TearTableRoot/TableBay/ActiveTableModule") as Node3D
	var m_count_before: int = m_container.get_child_count()
	var t_count_before: int = t_container.get_child_count()
	var expected_cash: int = int(gs.get("cash"))
	var expected_credit: int = int(gs.get("machine_credit"))

	for _r: int in range(3):
		assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_PULL_TAB)))
		assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_SCRATCH_OFF)))

	assert(m_container.get_child_count() == m_count_before, "往返切换中槽不得泄漏节点")
	assert(t_container.get_child_count() == t_count_before, "往返切换左槽不得泄漏节点")
	assert(int(gs.get("cash")) == expected_cash)
	assert(int(gs.get("machine_credit")) == expected_credit)
	assert((gs.get("unopened_tickets") as Array).size() == 1 or bool(gs.get("has_active_ticket")), "拉片票队列不得丢失")
	assert((gs.get("unopened_scratch_cards") as Array).size() + (1 if bool(gs.get("has_active_scratch_card")) else 0) == 2, "刮刮卡状态不得丢失")

	# 3) 破产判定与 reset_game() 校验
	gs.call("reset_game", 100)
	assert((gs.get("unopened_scratch_cards") as Array).is_empty())
	assert(not bool(gs.get("has_active_scratch_card")))

	gs.set("cash", 0)
	gs.set("machine_credit", 0)
	assert(bool(gs.call("is_bankrupt")), "全清零后应判定破产")

	# 仅存在未刮刮刮卡时不得判定破产
	(gs.get("unopened_scratch_cards") as Array).append(_make_custom_scratch_card(8001, 5, 0, 1, 0))
	assert(not bool(gs.call("is_bankrupt")), "仍有未刮刮刮卡时不得判定破产")
	(gs.get("unopened_scratch_cards") as Array).clear()

	# 仅存在桌上正在刮的刮刮卡时不得判定破产
	gs.call("set_has_active_scratch_card", true)
	assert(not bool(gs.call("is_bankrupt")), "仍有活跃刮刮卡时不得判定破产")

	gs.call("reset_game", 100)
	assert(not bool(gs.get("has_active_scratch_card")))
	assert((gs.get("unopened_scratch_cards") as Array).is_empty())
	assert(int(gs.get("cash")) == 100)

	_free_node_tree(main_inst)


func _make_custom_scratch_card(
	uid: int,
	price: int,
	match_prize: int,
	mult_val: int,
	bonus_val: int
) -> ScratchCardData:
	var theme_id: String = ScratchThemes.ID_EMERALD_LUCK
	var title: String = "翡翠幸运星"
	if price >= 20:
		theme_id = ScratchThemes.ID_BLACK_DIAMOND_VIP
		title = "黑金大满贯"
	elif price >= 10:
		theme_id = ScratchThemes.ID_GOLD_MULTIPLIER
		title = "黄金倍增王"
	var card: ScratchCardData = ScratchCardData.new(uid, theme_id, title, price)
	card.winning_numbers = [7, 21]
	card.has_multiplier_zone = mult_val > 1 or price >= 10
	card.multiplier_value = maxi(1, mult_val)
	card.has_bonus_zone = bonus_val > 0 or price >= 20
	card.bonus_prize = maxi(0, bonus_val)
	if match_prize > 0:
		card.add_player_spot(7, match_prize, true, false)
	else:
		card.add_player_spot(8, price * 2, false, true)
	card.add_player_spot(33, price, false, false)
	card.recalculate_total_payout()
	return card


func _count_subviewports(node: Node) -> int:
	var c: int = 1 if node is SubViewport else 0
	for child: Node in node.get_children():
		c += _count_subviewports(child)
	return c


func _free_node_tree(node: Node) -> void:
	_detach_geometry_bases(node)
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.free()


func _detach_geometry_bases(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as VisualInstance3D).set_base(RID())
	for child: Node in node.get_children():
		_detach_geometry_bases(child)
