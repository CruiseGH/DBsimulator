extends SceneTree

## 黑市保险柜商店与 6 款核心道具/升级自动化单元测试
## Run with: godot --headless --path . --script res://scripts/core/test_vault_shop.gd

const Catalog = preload("res://scripts/core/shop_catalog.gd")
const Pool = preload("res://scripts/core/deal_pool.gd")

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
	_test_sfx_bank()
	_test_vault_scene_nodes_in_packed_scene()

	print("黑市商店与 6 款道具单元测试全部通过")
	quit(0)
	return true


func _test_catalog() -> void:
	var items: Array[Catalog.ShopItemData] = Catalog.get_all_items()
	assert(items.size() == 6, "首批商品应为 6 款")
	assert(Catalog.get_next_price(Catalog.ID_DEAL_SCANNER, 0) == 80)
	assert(Catalog.get_next_price(Catalog.ID_PITY_BOWL_UPGRADE, 0) == 60)
	assert(Catalog.get_next_price(Catalog.ID_PITY_BOWL_UPGRADE, 1) == 140)
	assert(Catalog.is_item_maxed(Catalog.ID_PITY_BOWL_UPGRADE, 2))
	assert(Catalog.get_next_price(Catalog.ID_SPEED_CUTTER, 0) == 90)
	assert(Catalog.get_next_price(Catalog.ID_VIP_CASHOUT_CARD, 0) == 120)
	assert(Catalog.get_next_price(Catalog.ID_DOUBLE_STAMP, 0) == 45)
	assert(Catalog.get_next_price(Catalog.ID_DOUBLE_STAMP, 15) == 45)
	assert(not Catalog.is_item_maxed(Catalog.ID_DOUBLE_STAMP, 15))
	assert(Catalog.get_next_price(Catalog.ID_HIGH_BILL_MODULE, 0) == 100)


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

	# 1) 票仓扫描仪 + $5 强制换新盒扣费
	assert(gs.call("purchase_shop_item", Catalog.ID_DEAL_SCANNER))
	assert(gs.call("has_upgrade", Catalog.ID_DEAL_SCANNER))
	assert(not gs.call("purchase_shop_item", Catalog.ID_DEAL_SCANNER), "永久道具不可重复购买")
	assert(int(gs.get("cash")) == 920)
	assert(gs.call("pay_force_reload", 5))
	assert(int(gs.get("cash")) == 915)
	gs.call("add_cash", 5)

	# 2) 回收碗 2 级升级
	assert(gs.call("purchase_shop_item", Catalog.ID_PITY_BOWL_UPGRADE))
	assert(int(gs.call("get_upgrade_level", Catalog.ID_PITY_BOWL_UPGRADE)) == 1)
	assert(int(gs.get("pity_tickets_required")) == 30)
	assert(gs.call("purchase_shop_item", Catalog.ID_PITY_BOWL_UPGRADE))
	assert(int(gs.call("get_upgrade_level", Catalog.ID_PITY_BOWL_UPGRADE)) == 2)
	assert(int(gs.get("pity_tickets_required")) == 20)
	assert(not gs.call("purchase_shop_item", Catalog.ID_PITY_BOWL_UPGRADE), "Lv2 后不可继续购买")
	assert(int(gs.get("cash")) == 720)

	# 3) 镀金拆票刀 & 大面额验钞模块 & VIP 返利卡
	assert(gs.call("purchase_shop_item", Catalog.ID_SPEED_CUTTER))
	assert(gs.call("purchase_shop_item", Catalog.ID_HIGH_BILL_MODULE))
	assert(gs.call("purchase_shop_item", Catalog.ID_VIP_CASHOUT_CARD))
	assert(int(gs.get("cash")) == 410)

	# 4) 狂热双倍印章（可叠加 + 结算消耗 + 中奖翻倍）
	assert(gs.call("purchase_shop_item", Catalog.ID_DOUBLE_STAMP))
	assert(gs.call("purchase_shop_item", Catalog.ID_DOUBLE_STAMP))
	assert(int(gs.get("double_stamp_charges")) == 10)
	assert(int(gs.get("cash")) == 320)

	# 中奖票：基础 $100 -> 翻倍为 $200，充能 10 -> 9
	var win_ticket: TicketData = TicketData.new(101, "karrots", 1)
	win_ticket.add_window(["tomato", "tomato", "tomato"], 100, false)
	win_ticket.windows[0]["is_opened"] = true
	gs.call("register_finished_ticket", win_ticket)
	assert(win_ticket.total_payout == 200, "中奖票在双倍印章下应翻倍为 $200")
	assert(int(gs.get("double_stamp_charges")) == 9)

	# 未中奖票：仍消耗 1 点充能，不进入待领列表，充能 9 -> 8
	var lose_ticket: TicketData = TicketData.new(102, "karrots", 1)
	lose_ticket.add_window(["pickle", "onion", "tomato"], 0, false)
	lose_ticket.windows[0]["is_opened"] = true
	gs.call("register_finished_ticket", lose_ticket)
	assert(lose_ticket.total_payout == 0)
	assert(int(gs.get("double_stamp_charges")) == 8)

	# 5) VIP 叠兑返利（待领 $200 >= $150 -> +15% = +$30，实收 $230）
	var bonus_preview: int = int(gs.call("get_vip_cashout_bonus", 200))
	assert(bonus_preview == 30)
	var cashed: int = int(gs.call("cash_out_all"))
	assert(cashed == 230, "VIP 兑现应发放 $230，实际 $%d" % cashed)
	assert(int(gs.get("last_cashout_bonus")) == 30)
	assert(int(gs.get("cash")) == 550)

	# 低于 $150 不触发 VIP 返利
	gs.set("double_stamp_charges", 0)
	var small_win: TicketData = TicketData.new(103, "karrots", 1)
	small_win.add_window(["tomato", "tomato", "tomato"], 100, false)
	small_win.windows[0]["is_opened"] = true
	gs.call("register_finished_ticket", small_win)
	var cashed_small: int = int(gs.call("cash_out_all"))
	assert(cashed_small == 100)
	assert(int(gs.get("last_cashout_bonus")) == 0)

	# 向上取整校验：$155 * 0.15 = 23.25 -> ceili = 24
	assert(int(gs.call("get_vip_cashout_bonus", 155)) == 24)

	# 6) 满血重开完全重置道具与充能
	gs.call("reset_game", 100)
	assert(int(gs.get("cash")) == 100)
	assert(not gs.call("has_upgrade", Catalog.ID_DEAL_SCANNER))
	assert(int(gs.call("get_upgrade_level", Catalog.ID_PITY_BOWL_UPGRADE)) == 0)
	assert(int(gs.get("pity_tickets_required")) == 40)
	assert(not gs.call("has_upgrade", Catalog.ID_SPEED_CUTTER))
	assert(not gs.call("has_upgrade", Catalog.ID_VIP_CASHOUT_CARD))
	assert(not gs.call("has_upgrade", Catalog.ID_HIGH_BILL_MODULE))
	assert(int(gs.get("double_stamp_charges")) == 0)


func _test_sfx_bank() -> void:
	var sfx_script: GDScript = ResourceLoader.load("res://scripts/audio/sfx_manager.gd") as GDScript
	assert(sfx_script != null, "无法加载 SfxManager 脚本")
	var sfx: Node = sfx_script.new() as Node
	root.add_child(sfx)
	for name_id: String in ["vault_unlock", "vault_open", "vault_close", "shop_buy"]:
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
	main_inst.free()
