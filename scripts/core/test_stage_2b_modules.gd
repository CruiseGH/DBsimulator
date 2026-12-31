extends SceneTree

## 阶段 2B 架构升级综合自检：
## 1. PayoutVoucher 通用待兑现凭证 + GameModeRegistry + GameState 统一结算与安全切换守卫
## 2. CashoutTray 多凭证混堆（拉片票/刮刮卡/筹码/TITO 凭条）、无重复堆叠、VIP 叠兑与绿钞/金钞分层爆发
## 3. Main 单房间三槽热切换（中槽 MachineBay / 左槽 TableBay / 右槽常驻）、霓虹氛围变色、零节点泄漏与零数据丢失
## 4. 右侧墙面实体项目执照陈列架（LicenseRack）4 席陈列、3D 零穿模、特写镜头绑定、购照解锁与切台闭环、以及旧控件移除校验
## Run with: godot --headless --path . --script res://scripts/core/test_stage_2b_modules.gd

const Catalog = preload("res://scripts/core/shop_catalog.gd")
const EventBusScript = preload("res://scripts/autoload/event_bus.gd")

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

	_test_payout_voucher_and_mode_registry()
	_test_game_state_mixed_vouchers_and_guards()
	_test_cashout_tray_multi_voucher_stacking()
	_test_main_scene_three_bay_round_trip_no_leaks()
	_test_license_rack_and_removed_legacy_ui()
	_test_cross_mode_pity_bowl_trash_pile_sync()

	print("阶段 2B 单房间三槽模块化、通用凭证与右侧项目执照陈列架单元测试全部通过")
	quit(0)
	return true


func _make_opened_ticket(uid: int, payout: int) -> TicketData:
	var ticket: TicketData = TicketData.new(uid, "karrots", 1)
	if payout > 0:
		ticket.add_window(["tomato", "tomato", "tomato"], payout, false)
	else:
		ticket.add_window(["pickle", "onion", "tomato"], 0, false)
	ticket.windows[0]["is_opened"] = true
	return ticket


func _test_payout_voucher_and_mode_registry() -> void:
	# 1) PayoutVoucher 构造与 TicketData 包装
	var ticket: TicketData = _make_opened_ticket(1001, 50)
	var v_ticket: PayoutVoucher = PayoutVoucher.from_ticket(1, ticket)
	assert(v_ticket.voucher_id == 1)
	assert(v_ticket.source_mode == PayoutVoucher.MODE_PULL_TAB)
	assert(v_ticket.visual_kind == PayoutVoucher.VISUAL_PULL_TAB_TICKET)
	assert(v_ticket.payout == 50)
	assert(v_ticket.base_bet == 1)
	assert(v_ticket.is_big_win)
	assert(v_ticket.get_ticket_payload() == ticket)

	var v_chip: PayoutVoucher = PayoutVoucher.new(
		2,
		PayoutVoucher.MODE_TABLE_GAME,
		PayoutVoucher.VISUAL_CASINO_CHIP,
		250,
		25,
		"VIP 筹码",
		true,
		{"table": "blackjack"}
	)
	assert(v_chip.visual_kind == PayoutVoucher.VISUAL_CASINO_CHIP)
	assert(v_chip.payout == 250 and v_chip.base_bet == 25)
	assert(v_chip.get_ticket_payload() == null)

	# 2) GameModeRegistry 默认项目与注额递增梯度（3 槽：撕撕乐 → 赌场老虎机 → 黑市筹码桌）
	var modes: Array[GameModeConfig] = GameModeRegistry.get_all_modes()
	assert(modes.size() >= 3, "应至少注册 3 个梯度项目")
	var pull_cfg: GameModeConfig = GameModeRegistry.get_mode(GameModeRegistry.MODE_PULL_TAB)
	assert(pull_cfg != null and pull_cfg.unlock_price == 0 and pull_cfg.stake_tier_label == "$1 起步")
	var slot_cfg: GameModeConfig = GameModeRegistry.get_mode(GameModeRegistry.MODE_SLOT_MACHINE)
	assert(slot_cfg != null and slot_cfg.unlock_price > 0 and slot_cfg.is_implemented)
	var table_cfg: GameModeConfig = GameModeRegistry.get_mode(GameModeRegistry.MODE_TABLE_GAME)
	assert(table_cfg != null and table_cfg.unlock_price > slot_cfg.unlock_price and table_cfg.is_implemented)

	# 动态注册与注销扩展校验
	var custom_cfg: GameModeConfig = GameModeConfig.new(
		"stage2b_temp",
		"测试项目",
		"$10 起步",
		120,
		Color("33ffaa"),
		Color("ff66cc"),
		"",
		"",
		PayoutVoucher.VISUAL_TITO_SLIP,
		"",
		"临时校验项目",
		false
	)
	GameModeRegistry.register_mode(custom_cfg)
	assert(GameModeRegistry.has_mode("stage2b_temp"))
	assert(GameModeRegistry.get_display_name("stage2b_temp") == "测试项目")
	assert(GameModeRegistry.unregister_mode("stage2b_temp"))
	assert(not GameModeRegistry.has_mode("stage2b_temp"))
	assert(not GameModeRegistry.unregister_mode(GameModeRegistry.MODE_PULL_TAB), "默认 pull_tab 不允许注销")


func _test_game_state_mixed_vouchers_and_guards() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	assert(gs != null)
	gs.call("reset_game", 1000)

	# 默认仅解锁 pull_tab 且当前处于 pull_tab
	assert(str(gs.get("active_game_mode")) == GameModeRegistry.MODE_PULL_TAB)
	assert(bool(gs.call("is_game_mode_unlocked", GameModeRegistry.MODE_PULL_TAB)))
	assert(not bool(gs.call("is_game_mode_unlocked", GameModeRegistry.MODE_SLOT_MACHINE)))

	# 未解锁项目请求切换应被阻断
	assert(not bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))
	assert(str(gs.get("active_game_mode")) == GameModeRegistry.MODE_PULL_TAB)

	# 购买 VIP 返利卡 ($75) + 混入 3 种不同类型凭证
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_VIP_CASHOUT_CARD)))
	var t_win: TicketData = _make_opened_ticket(2001, 20)
	gs.call("register_finished_ticket", t_win)
	assert((gs.get("pending_vouchers") as Array).size() == 1)
	assert((gs.get("pending_win_tickets") as Array).size() == 1)

	gs.call("create_payout_voucher", PayoutVoucher.MODE_TABLE_GAME, PayoutVoucher.VISUAL_CASINO_CHIP, 80, 25, "红筹码", true)
	gs.call("create_payout_voucher", PayoutVoucher.MODE_SLOT_MACHINE, PayoutVoucher.VISUAL_TITO_SLIP, 100, 10, "TITO #88", true)

	assert((gs.get("pending_vouchers") as Array).size() == 3, "3 种凭证应统一进入 pending_vouchers")
	assert(int(gs.call("get_pending_win_total")) == 200, "混堆待兑现总额应为 $200")

	# 统一 cash_out_all 结算全部凭证并按当前 VIP 比例返利。
	var expected: int = 200 + ceili(200.0 * Catalog.VIP_CASHOUT_BONUS_RATE)
	var cash_before: int = int(gs.get("cash"))
	var cashed: int = int(gs.call("cash_out_all"))
	assert(cashed == expected, "混堆 VIP 兑现应实收 $%d，实际 $%d" % [expected, cashed])
	assert(int(gs.get("cash")) == cash_before + expected)
	assert((gs.get("pending_vouchers") as Array).is_empty())
	assert((gs.get("pending_win_tickets") as Array).is_empty())

	# 通过黑市执照购买解锁 slot_machine
	var slot_lic: Catalog.ShopItemData = Catalog.get_license_for_mode(GameModeRegistry.MODE_SLOT_MACHINE)
	assert(slot_lic != null)
	assert(bool(gs.call("purchase_game_mode_license", slot_lic.item_id)))
	assert(bool(gs.call("is_game_mode_unlocked", GameModeRegistry.MODE_SLOT_MACHINE)))

	# 安全守卫：出票中、旋转中或发收票动画中必须阻断切换
	gs.call("set_dispensing", true)
	assert(not bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)), "出票中必须阻断项目切换")
	gs.call("set_dispensing", false)

	gs.call("update_table_state", {"ticket_flying": true})
	assert(not bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)), "桌面动画中必须阻断项目切换")
	gs.call("update_table_state", {"ticket_flying": false})

	# 安全后允许切换并正确同步 active_game_mode / active_game_id
	assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))
	assert(str(gs.get("active_game_mode")) == GameModeRegistry.MODE_SLOT_MACHINE)
	assert(str(gs.get("active_game_id")) == GameModeRegistry.MODE_SLOT_MACHINE)

	gs.call("reset_game", 100)


func _test_cashout_tray_multi_voucher_stacking() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	assert(gs != null)
	gs.call("reset_game", 500)

	var tray_script: GDScript = ResourceLoader.load("res://scripts/table/cashout_tray.gd") as GDScript
	assert(tray_script != null)
	var tray: Node3D = tray_script.new() as Node3D
	root.add_child(tray)

	# 1) 拉片票完成：必须仅堆叠 1 次（不得因 ticket_finished + payout_voucher_added 双重堆叠）
	var t_win: TicketData = _make_opened_ticket(3001, 25)
	gs.call("register_finished_ticket", t_win)
	assert(int(tray.call("get_stacked_count")) == 1, "拉片票结算应恰好堆叠 1 个模型，实际 %d" % int(tray.call("get_stacked_count")))
	assert(int(tray.call("get_pending_total")) == 25)

	# 2) 依次追加高额筹码、TITO 条码凭条，验证同盘混堆与实时累加
	gs.call("create_payout_voucher", PayoutVoucher.MODE_TABLE_GAME, PayoutVoucher.VISUAL_CASINO_CHIP, 195, 25, "红筹码堆", true)
	gs.call("create_payout_voucher", PayoutVoucher.MODE_SLOT_MACHINE, PayoutVoucher.VISUAL_TITO_SLIP, 300, 25, "TITO-9901", true)

	assert(int(tray.call("get_stacked_count")) == 3, "3 种不同凭证应全部混堆在同一托盘，实际 %d" % int(tray.call("get_stacked_count")))
	assert(int(tray.call("get_pending_total")) == 520, "混堆总额应为 $520，实际 $%d" % int(tray.call("get_pending_total")))
	assert(str(tray.call("get_winnings_text")).contains("$520"), "VFD 显示应包含 $520，实际 %s" % str(tray.call("get_winnings_text")))

	var stack_root: Node3D = tray.get_node_or_null("WinningTicketStack") as Node3D
	assert(stack_root != null and stack_root.get_child_count() == 3)
	var kinds_seen: Dictionary = {}
	for child: Node in stack_root.get_children():
		kinds_seen[str(child.get_meta("visual_kind", ""))] = true
	assert(kinds_seen.has(PayoutVoucher.VISUAL_PULL_TAB_TICKET))
	assert(kinds_seen.has(PayoutVoucher.VISUAL_CASINO_CHIP))
	assert(kinds_seen.has(PayoutVoucher.VISUAL_TITO_SLIP))

	# 3) 高额 $520 一键兑现 -> 校验飞出钞票包含金钞层次且队列清空
	var cashed: int = int(tray.call("cash_out"))
	assert(cashed == 520)
	assert(int(tray.call("get_stacked_count")) == 0)
	assert(int(tray.call("get_pending_total")) == 0)
	var bills_root: Node3D = tray.get_node_or_null("FlyingBills") as Node3D
	assert(bills_root != null and bills_root.get_child_count() >= 10)
	var has_gold_bill: bool = false
	for b: Node in bills_root.get_children():
		if b.name.contains("_gold_"):
			has_gold_bill = true
			break
	assert(has_gold_bill, "高额兑现 ($520) 应触发金钞视觉分层")

	_free_node_tree(tray)
	gs.call("reset_game", 100)


func _test_main_scene_three_bay_round_trip_no_leaks() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	assert(gs != null)
	gs.call("reset_game", 2000)

	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	assert(packed != null)
	var main_inst: Node3D = packed.instantiate() as Node3D
	root.add_child(main_inst)

	# 1) 默认启动为 pull_tab，三槽结构与常驻设施就绪
	assert(str(gs.get("active_game_mode")) == GameModeRegistry.MODE_PULL_TAB)
	assert(main_inst.get_node_or_null("VendingMachineRoot/StaticBayBase") != null, "缺少中槽静态底座 StaticBayBase")
	assert(main_inst.get_node_or_null("VendingMachineRoot/MachineBay/ActiveMachineModule/PullTabMachineModule") != null, "缺少默认中槽模块 PullTabMachineModule")
	assert(main_inst.get_node_or_null("TearTableRoot/PityBowl") != null, "左槽回收碗应常驻不动")
	assert(main_inst.get_node_or_null("TearTableRoot/DeskLamp") != null, "左槽台灯应常驻不动")
	assert(main_inst.get_node_or_null("TearTableRoot/TableBay/ActiveTableModule/PullTabTableModule/TicketController") != null, "TicketController 应包装在 PullTabTableModule 内")
	assert(main_inst.get_node_or_null("TearTableRoot/TableBay/ActiveTableModule/PullTabTableModule/TrashPile") != null, "TrashPile 应包装在 PullTabTableModule 内")
	assert(main_inst.get_node_or_null("CashoutTrayRoot/ModeSwitcherConsole") == null, "桌面实体切换台 ModeSwitcherConsole 应已彻底移除")
	assert(main_inst.get_node_or_null("HUD/TopCenterModeMargin") == null, "顶部 2D 模式切换栏 TopCenterModeMargin 应已彻底移除")
	assert(main_inst.get_node_or_null("Room/RightShelf/LicenseRack") != null, "右侧酒架缺少项目执照陈列架 LicenseRack")

	# 2) 在 pull_tab 下制造余额、机台额度、未开票与待兑现凭证，验证切换往返全程零数据丢失
	assert(bool(gs.call("insert_bill", 50)))
	var unopened: TicketData = TicketData.new(4001, "karrots", 1)
	unopened.add_window(["tomato", "onion", "pickle"], 0, false)
	var batch: Array[TicketData] = [unopened]
	assert(bool(gs.call("add_dispensed_tickets", batch)))
	gs.call("create_payout_voucher", PayoutVoucher.MODE_PULL_TAB, PayoutVoucher.VISUAL_PULL_TAB_TICKET, 35, 1, "Karrots", true)

	var expected_cash: int = int(gs.get("cash"))
	var expected_credit: int = int(gs.get("machine_credit"))
	var expected_unopened: int = (gs.get("unopened_tickets") as Array).size()
	var expected_pending: int = int(gs.call("get_pending_win_total"))
	assert(expected_unopened == 1 and expected_pending == 35)

	# 3) 解锁 slot_machine 与 table_game，执行多次往返热切换
	assert(bool(gs.call("unlock_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))
	assert(bool(gs.call("unlock_game_mode", GameModeRegistry.MODE_TABLE_GAME)))

	var active_m_container: Node3D = main_inst.get_node("VendingMachineRoot/MachineBay/ActiveMachineModule") as Node3D
	var active_t_container: Node3D = main_inst.get_node("TearTableRoot/TableBay/ActiveTableModule") as Node3D

	var pull_m: StationModuleBase = main_inst.call("get_active_machine_module") as StationModuleBase
	var pull_t: StationModuleBase = main_inst.call("get_active_table_module") as StationModuleBase
	assert(pull_m != null and pull_m.is_mode_active and pull_m.visible)
	assert(pull_t != null and pull_t.is_mode_active and pull_t.visible)

	# 切换 pull_tab -> slot_machine -> table_game -> pull_tab
	assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))
	_finish_transitions(main_inst)
	assert(str(gs.get("active_game_mode")) == GameModeRegistry.MODE_SLOT_MACHINE)
	assert(not pull_m.visible and not pull_m.is_mode_active, "切走后 pull_tab 中槽模块应休眠隐藏")
	assert(not pull_t.visible and not pull_t.is_mode_active, "切走后 pull_tab 左槽模块应休眠隐藏")
	var slot_m: StationModuleBase = main_inst.call("get_active_machine_module") as StationModuleBase
	var slot_t: StationModuleBase = main_inst.call("get_active_table_module") as StationModuleBase
	assert(slot_m != null and slot_m.mode_id == GameModeRegistry.MODE_SLOT_MACHINE and slot_m.visible)
	assert(slot_t != null and slot_t.mode_id == GameModeRegistry.MODE_SLOT_MACHINE and slot_t.visible)
	var slot_cfg: GameModeConfig = GameModeRegistry.get_mode(GameModeRegistry.MODE_SLOT_MACHINE)
	var colors_slot: Array[Color] = main_inst.call("get_room_atmosphere_colors") as Array[Color]
	assert(colors_slot[0].is_equal_approx(slot_cfg.neon_left_color), "房间左霓虹色应同步为老虎机主题色")
	assert(colors_slot[1].is_equal_approx(slot_cfg.neon_right_color), "房间右霓虹色应同步为老虎机主题色")

	assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_TABLE_GAME)))
	_finish_transitions(main_inst)
	assert(str(gs.get("active_game_mode")) == GameModeRegistry.MODE_TABLE_GAME)
	assert(str(gs.get("current_station")) == "table", "已有筹码额度切入黑市 21 点应智能对焦左桌")
	var bj_m: StationModuleBase = main_inst.call("get_active_machine_module") as StationModuleBase
	var bj_t: StationModuleBase = main_inst.call("get_active_table_module") as StationModuleBase
	assert(bj_m != null and (bj_m.get_script() as GDScript).get_global_name() == &"BlackjackMachineModule", "table_game 中槽应挂载真实 BlackjackMachineModule")
	assert(bj_t != null and (bj_t.get_script() as GDScript).get_global_name() == &"BlackjackTableModule", "table_game 左槽应挂载真实 BlackjackTableModule")

	gs.call("request_station", "machine")
	_finish_transitions(main_inst)
	assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_PULL_TAB)))
	_finish_transitions(main_inst)
	assert(str(gs.get("active_game_mode")) == GameModeRegistry.MODE_PULL_TAB)
	assert(pull_m.visible and pull_m.is_mode_active, "切回后 pull_tab 中槽模块应恢复激活")
	assert(pull_t.visible and pull_t.is_mode_active, "切回后 pull_tab 左槽模块应恢复激活")

	var machine_children_after_first_pass: int = active_m_container.get_child_count()
	var table_children_after_first_pass: int = active_t_container.get_child_count()
	assert(machine_children_after_first_pass == 3 and table_children_after_first_pass == 3)

	# 再次执行 3 轮往返切换，严格校验零节点泄漏与零数据丢失
	for _round: int in range(3):
		assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))
		_finish_transitions(main_inst)
		assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_TABLE_GAME)))
		_finish_transitions(main_inst)
		assert(str(gs.get("current_station")) == "table")
		gs.call("request_station", "machine")
		_finish_transitions(main_inst)
		assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_PULL_TAB)))
		_finish_transitions(main_inst)

	assert(active_m_container.get_child_count() == machine_children_after_first_pass, "反复切换中槽不得泄漏节点")
	assert(active_t_container.get_child_count() == table_children_after_first_pass, "反复切换左槽不得泄漏节点")
	assert(int(main_inst.call("get_cached_machine_module_count")) == 3)
	assert(int(main_inst.call("get_cached_table_module_count")) == 3)

	assert(int(gs.get("cash")) == expected_cash, "反复切换后现金余额不得丢失")
	assert(int(gs.get("machine_credit")) == expected_credit, "反复切换后机台额度不得丢失")
	assert((gs.get("unopened_tickets") as Array).size() == expected_unopened, "反复切换后未开票队列不得丢失")
	assert(int(gs.call("get_pending_win_total")) == expected_pending, "反复切换后待兑现凭证总额不得丢失")
	assert(main_inst.get_node_or_null("TearTableRoot/PityBowl") != null, "回收碗应始终常驻")
	assert(main_inst.get_node_or_null("CashoutTrayRoot/CashoutTray") != null, "右槽兑奖台应始终常驻")

	# 释放非默认缓存模块校验
	main_inst.call("dispose_mode_modules", GameModeRegistry.MODE_SLOT_MACHINE)
	assert(int(main_inst.call("get_cached_machine_module_count")) == 2)
	assert(int(main_inst.call("get_cached_table_module_count")) == 2)

	# 用临时未实现自定义模式保留占位模块挂载覆盖率
	var temp_cfg: GameModeConfig = GameModeConfig.new(
		"stage2b_placeholder_demo",
		"占位演示项目",
		"$50 起步",
		999,
		Color("33ffaa"),
		Color("ff66cc"),
		"",
		"",
		PayoutVoucher.VISUAL_TITO_SLIP,
		"",
		"临时占位覆盖校验",
		false
	)
	GameModeRegistry.register_mode(temp_cfg)
	assert(bool(gs.call("unlock_game_mode", "stage2b_placeholder_demo")))
	assert(bool(gs.call("request_switch_game_mode", "stage2b_placeholder_demo")))
	_finish_transitions(main_inst)
	var ph_m: StationModuleBase = main_inst.call("get_active_machine_module") as StationModuleBase
	var ph_t: StationModuleBase = main_inst.call("get_active_table_module") as StationModuleBase
	assert(ph_m != null and (ph_m.get_script() as GDScript).get_global_name() == &"PlaceholderMachineModule")
	assert(ph_t != null and (ph_t.get_script() as GDScript).get_global_name() == &"PlaceholderTableModule")
	assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_PULL_TAB)))
	_finish_transitions(main_inst)
	main_inst.call("dispose_mode_modules", "stage2b_placeholder_demo")
	GameModeRegistry.unregister_mode("stage2b_placeholder_demo")

	_free_node_tree(main_inst)
	gs.call("reset_game", 100)


func _test_license_rack_and_removed_legacy_ui() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	var eb: EventBusScript = root.get_node_or_null("EventBus") as EventBusScript
	assert(gs != null and eb != null)
	gs.call("reset_game", 1000)

	# 1) VaultShop 不再包含 ContractBay，但 ShopCatalog 执照目录仍保留供 LicenseRack 复用
	var licenses: Array[Catalog.ShopItemData] = Catalog.get_license_items()
	assert(licenses.size() >= 2, "ShopCatalog 应保留至少 2 项高额项目执照目录元数据")
	var vault_script: GDScript = ResourceLoader.load("res://scripts/table/vault_shop.gd") as GDScript
	var shop: Node3D = vault_script.new() as Node3D
	shop.call("_ready")
	assert(shop.get_node_or_null("VaultInterior/ContractBay") == null, "VaultShop 应已彻底迁出 ContractBay")
	_free_node_tree(shop)

	# 2) 换台时断电与合闸各有独立音效
	var sfx_script: GDScript = ResourceLoader.load("res://scripts/audio/sfx_manager.gd") as GDScript
	var sfx: Node = sfx_script.new() as Node
	root.add_child(sfx)
	assert(bool(sfx.call("has_sfx", "power_off")), "SfxManager 缺少断电音效 power_off")
	assert(bool(sfx.call("has_sfx", "power_on")), "SfxManager 缺少合闸音效 power_on")
	root.remove_child(sfx)
	sfx.free()

	# 3) 完整加载主场景，校验 RightShelf/LicenseRack、LeftShelf 完整未毁、LicenseRackMarker 绑定与交互闭环
	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	assert(packed != null)
	var main_inst: Node3D = packed.instantiate() as Node3D
	root.add_child(main_inst)

	# 反向校验旧控件彻底移除
	assert(main_inst.get_node_or_null("HUD/TopCenterModeMargin") == null, "HUD/TopCenterModeMargin 必须已移除")
	assert(main_inst.get_node_or_null("CashoutTrayRoot/ModeSwitcherConsole") == null, "ModeSwitcherConsole 必须已移除")
	assert(main_inst.get_node_or_null("CashoutTrayRoot/VaultShop/VaultInterior/ContractBay") == null, "主场景 VaultShop/VaultInterior/ContractBay 必须已移除")

	# 校验 LicenseRackMarker 存在且 StationCamera 已绑定
	var rack_marker: Marker3D = main_inst.get_node_or_null("LicenseRackMarker") as Marker3D
	assert(rack_marker != null, "main.tscn 缺少 LicenseRackMarker")
	var cam: Node = main_inst.get_node_or_null("StationCamera")
	assert(cam != null and cam.get("license_rack_marker") == rack_marker, "StationCamera 未正确绑定 license_rack_marker")

	# 校验 LeftShelf 酒瓶未受破坏且未挂载 LicenseRack
	var left_shelf: Node3D = main_inst.get_node_or_null("Room/LeftShelf") as Node3D
	assert(left_shelf != null, "缺少 Room/LeftShelf")
	assert(left_shelf.get_node_or_null("LicenseRack") == null, "LeftShelf 不应挂载 LicenseRack")
	var left_mesh_count: int = _count_visual_instances(left_shelf)
	assert(left_mesh_count >= 12, "LeftShelf 原有钢木架与 7 瓶装饰酒瓶不应受破坏，实际可见网格节点数 %d" % left_mesh_count)

	# 校验 RightShelf/LicenseRack 3 席全项目陈列（含 pull_tab / slot_machine / table_game）与 3D AABB 零穿模安全包络
	var rack: Node3D = main_inst.get_node_or_null("Room/RightShelf/LicenseRack") as Node3D
	assert(rack != null, "缺少 Room/RightShelf/LicenseRack")
	assert(int(rack.call("get_plaque_count")) == 3, "LicenseRack 应陈列全部 3 席项目执照，实际 %d" % int(rack.call("get_plaque_count")))
	assert(str(rack.call("get_plaque_mode_id", 0)) == GameModeRegistry.MODE_PULL_TAB, "第 1 席应为初始项目 pull_tab")
	assert(str(rack.call("get_plaque_mode_id", 1)) == GameModeRegistry.MODE_SLOT_MACHINE, "第 2 席应为 slot_machine")
	assert(str(rack.call("get_plaque_mode_id", 2)) == GameModeRegistry.MODE_TABLE_GAME, "第 3 席应为 table_game")

	var plaque_aabbs: Array[AABB] = []
	for idx: int in range(int(rack.call("get_plaque_count"))):
		var p_root: Node3D = rack.call("get_plaque_root", idx) as Node3D
		assert(p_root != null, "执照牌 %d 根节点为空" % idx)
		var stats: Dictionary = {"has_aabb": false, "aabb": AABB(), "mesh_count": 0}
		_collect_mesh_aabb(p_root, Transform3D.IDENTITY, stats)
		assert(bool(stats["has_aabb"]) and int(stats["mesh_count"]) >= 10, "执照牌 %d 未生成完整程序化网格" % idx)
		var aabb: AABB = stats["aabb"] as AABB
		assert(aabb.position.x >= -0.66 and aabb.end.x <= 0.66, "执照牌 %d 横向超出右架 1.37m 宽度: [%.4f, %.4f]" % [idx, aabb.position.x, aabb.end.x])
		assert(aabb.position.y >= 0.030 and aabb.position.y <= 0.036, "执照牌 %d 底座未贴合架面 y=0.032: min_y=%.4f" % [idx, aabb.position.y])
		assert(aabb.end.y <= 0.390, "执照牌 %d 顶部侵入标题横牌净空: max_y=%.4f" % [idx, aabb.end.y])
		assert(aabb.position.z >= -0.195 and aabb.end.z <= 0.159, "执照牌 %d 纵深穿模背墙或前护栏: z=[%.4f, %.4f]" % [idx, aabb.position.z, aabb.end.z])
		plaque_aabbs.append(aabb)

	for idx: int in range(plaque_aabbs.size() - 1):
		assert(
			plaque_aabbs[idx].end.x < plaque_aabbs[idx + 1].position.x - 0.01,
			"相邻执照牌 %d 与 %d 间距过近或重叠: %.4f vs %.4f" % [idx, idx + 1, plaque_aabbs[idx].end.x, plaque_aabbs[idx + 1].position.x]
		)

	# 校验特写工位进出状态与 HUD 联动
	var hud: CanvasLayer = main_inst.get_node_or_null("HUD") as CanvasLayer
	assert(hud != null)
	var license_bar: Control = hud.find_child("LicenseRackActionBar", true, false) as Control
	var close_license_btn: Control = hud.find_child("CloseLicenseRackButton", true, false) as Control
	var open_license_btn: Control = hud.find_child("OpenLicenseRackButton", true, false) as Control
	assert(license_bar != null and close_license_btn != null and open_license_btn == null, "HUD 缺少执照架底部详情卡或开关按钮")

	eb.station_changed.emit("cashout")
	_finish_transitions(main_inst)
	assert(not bool(rack.call("is_rack_open")) and not bool(gs.get("is_license_rack_open")))
	assert(not license_bar.visible and not close_license_btn.visible)

	eb.license_rack_toggle_requested.emit(true)
	_finish_transitions(main_inst)
	assert(bool(rack.call("is_rack_open")), "请求进入执照架后 rack 应处于打开态")
	assert(bool(gs.get("is_license_rack_open")), "GameState.is_license_rack_open 应同步为 true")
	assert(str(gs.get("current_station")) == "license_rack", "工位应切换至 license_rack")
	assert(license_bar.visible and close_license_btn.visible, "进入 license_rack 后 HUD 详情卡与退出按钮应显示")

	# 校验未解锁购照（现金不足阻断 -> 现金充足购入 -> 锁扣移除 -> 再次点击切台）
	gs.set("cash", 100)
	assert(not bool(rack.call("interact_plaque", 1)), "现金不足时购入 slot_machine 执照应失败")
	assert(not bool(gs.call("is_game_mode_unlocked", GameModeRegistry.MODE_SLOT_MACHINE)))
	var plaque_1: Node3D = rack.call("get_plaque_root", 1) as Node3D
	var lock1: Node3D = plaque_1.get_node_or_null("FramePivot/LockOverlay") as Node3D
	assert(lock1 != null and lock1.visible, "未解锁态锁扣应显示")

	gs.set("cash", 1000)
	assert(bool(rack.call("interact_plaque", 1)), "现金充足时点击未解锁执照牌应成功购入")
	_finish_transitions(main_inst)
	assert(bool(gs.call("is_game_mode_unlocked", GameModeRegistry.MODE_SLOT_MACHINE)))
	assert(int(gs.get("cash")) == 700, "购入 $300 老虎机执照后余额应为 $700，实际 $%d" % int(gs.get("cash")))
	assert(not lock1.visible, "解锁后锁扣应立即移除")
	assert(str(gs.get("active_game_mode")) == GameModeRegistry.MODE_PULL_TAB, "首次购照后应停留当前项目，再次点击再切入")

	# 再次点击已解锁执照牌 -> 切换至 slot_machine
	assert(bool(rack.call("interact_plaque", 1)), "再次点击已解锁执照牌应触发热切换")
	_finish_transitions(main_inst)
	assert(str(gs.get("active_game_mode")) == GameModeRegistry.MODE_SLOT_MACHINE)
	assert(not bool(rack.call("interact_plaque", 1)), "点击当前已激活执照牌应返回 false 并提示")

	# 点击第 1 席切回 pull_tab
	assert(bool(rack.call("interact_plaque", 0)), "点击 pull_tab 执照牌应能切回撕撕乐")
	_finish_transitions(main_inst)
	assert(str(gs.get("active_game_mode")) == GameModeRegistry.MODE_PULL_TAB)

	# 退出执照架回 cashout，再打开后切至 machine 校验互斥自动退出
	eb.license_rack_toggle_requested.emit(false)
	_finish_transitions(main_inst)
	assert(not bool(rack.call("is_rack_open")) and not bool(gs.get("is_license_rack_open")))
	assert(str(gs.get("current_station")) == "cashout")
	assert(not license_bar.visible and not close_license_btn.visible)

	rack.call("open_rack")
	_finish_transitions(main_inst)
	assert(bool(rack.call("is_rack_open")))
	eb.station_changed.emit("machine")
	_finish_transitions(main_inst)
	assert(not bool(rack.call("is_rack_open")) and not bool(gs.get("is_license_rack_open")), "切换其他工位时执照架应自动退出")

	# reset_game 全状态重置校验
	rack.call("open_rack")
	_finish_transitions(main_inst)
	gs.call("reset_game", 100)
	assert(not bool(rack.call("is_rack_open")) and not bool(gs.get("is_license_rack_open")), "reset_game 应重置执照架开关态")
	assert(str(gs.get("active_game_mode")) == GameModeRegistry.MODE_PULL_TAB)
	assert(not bool(gs.call("is_game_mode_unlocked", GameModeRegistry.MODE_SLOT_MACHINE)))
	assert(lock1.visible, "reset_game 后未解锁项目锁扣应重新显示")

	_free_node_tree(main_inst)
	gs.call("reset_game", 100)


func _test_cross_mode_pity_bowl_trash_pile_sync() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	var eb: EventBusScript = root.get_node_or_null("EventBus") as EventBusScript
	assert(gs != null and eb != null)
	gs.call("reset_game", 1000)
	assert(bool(gs.call("unlock_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))

	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	assert(packed != null)
	var main_inst: Node3D = packed.instantiate() as Node3D
	root.add_child(main_inst)

	# 校验 5 个可导航区域静态代理碰撞体已挂载至专属碰撞层且不干扰 3D 控件拾取
	var nav_layer: int = int(main_inst.get("NAV_PICK_COLLISION_LAYER"))
	assert(nav_layer > 1, "导航代理应使用独立碰撞层")
	for proxy_path: String in [
		"VendingMachineRoot/NavProxy_machine",
		"TearTableRoot/NavProxy_table",
		"CashoutTrayRoot/NavProxy_cashout",
		"CashoutTrayRoot/VaultDoorLeftPivot/NavProxy_vault_door_left",
		"CashoutTrayRoot/VaultDoorRightPivot/NavProxy_vault_door_right",
		"Room/RightShelf/NavProxy_license_rack",
	]:
		var proxy: StaticBody3D = main_inst.get_node_or_null(proxy_path) as StaticBody3D
		assert(proxy != null, "缺少导航代理碰撞体: %s" % proxy_path)
		assert(proxy.collision_layer == nav_layer, "%s 碰撞层不匹配" % proxy_path)
		assert(proxy.collision_mask == 0 and not proxy.input_ray_pickable, "%s 不得干扰按钮与拉片拾取" % proxy_path)

	var trash_pile: Node3D = main_inst.get_node_or_null("TearTableRoot/TableBay/ActiveTableModule/PullTabTableModule/TrashPile") as Node3D
	var pity_bowl: Node3D = main_inst.get_node_or_null("TearTableRoot/PityBowl") as Node3D
	assert(trash_pile != null and pity_bowl != null, "缺少 TrashPile 或 PityBowl")

	# 场景 1：撕撕乐模式累计 40 张废票（含部分静态合批与部分活跃刚体）→ 切至老虎机领取保底碗 → 切回撕撕乐验证清空同步
	for i: int in range(40):
		eb.ticket_finished.emit(_make_opened_ticket(9000 + i, 0))
	var entries_40: Array = trash_pile.get("_entries") as Array
	var active_40: Array = trash_pile.get("_active_entries") as Array
	for i: int in range(20):
		trash_pile.call("_freeze_record", entries_40[i])
		active_40.erase(entries_40[i])
	assert(int(trash_pile.call("get_trash_count")) == 40, "撕撕乐应累计 40 张废票，实际 %d" % int(trash_pile.call("get_trash_count")))
	assert(int(gs.get("trash_count")) == 40, "GameState.trash_count 应为 40，实际 %d" % int(gs.get("trash_count")))
	assert(int(trash_pile.call("get_batched_instance_count")) > 0, "冻结废票应已写入 MultiMesh 合批")

	assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))
	_finish_transitions(main_inst)
	assert(not bool(trash_pile.get("_module_active")), "切入老虎机后 TrashPile 应休眠")

	var payout_1: int = int(pity_bowl.call("try_claim_rebate"))
	assert(payout_1 > 0, "老虎机模式下满 40 点应成功领取保底返现")
	assert(int(gs.get("trash_count")) == 0, "领取保底后 GameState.trash_count 应扣减为 0")

	assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_PULL_TAB)))
	_finish_transitions(main_inst)
	assert(bool(trash_pile.get("_module_active")), "切回撕撕乐后 TrashPile 应重新激活")
	assert(
		int(trash_pile.call("get_trash_count")) == int(gs.get("trash_count")),
		"切回撕撕乐后 TrashPile 废票数(%d)必须与 GameState.trash_count(%d)严格一致" % [int(trash_pile.call("get_trash_count")), int(gs.get("trash_count"))]
	)
	assert(int(trash_pile.call("get_trash_count")) == 0)
	assert(int(trash_pile.call("get_active_physics_count")) == 0)
	assert(int(trash_pile.call("get_batched_instance_count")) == 0)
	assert(int(trash_pile.call("get_static_collider_count")) == 0)

	# 场景 2：撕撕乐模式累计 45 张废票 → 切至老虎机领取 40 张保底（余 5）→ 切回撕撕乐验证余数精准对齐
	for i: int in range(45):
		eb.ticket_finished.emit(_make_opened_ticket(9100 + i, 0))
	var entries_45: Array = trash_pile.get("_entries") as Array
	var active_45: Array = trash_pile.get("_active_entries") as Array
	for i: int in range(25):
		trash_pile.call("_freeze_record", entries_45[i])
		active_45.erase(entries_45[i])
	assert(int(trash_pile.call("get_trash_count")) == 45 and int(gs.get("trash_count")) == 45)

	assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))
	_finish_transitions(main_inst)
	var payout_2: int = int(pity_bowl.call("try_claim_rebate"))
	assert(payout_2 > 0 and int(gs.get("trash_count")) == 5)

	assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_PULL_TAB)))
	_finish_transitions(main_inst)
	assert(
		int(trash_pile.call("get_trash_count")) == 5 and int(gs.get("trash_count")) == 5,
		"余数场景切回撕撕乐后废票数应严格对齐为 5，实际 trash=%d, gs=%d" % [int(trash_pile.call("get_trash_count")), int(gs.get("trash_count"))]
	)

	# 场景 3：撕撕乐模式下正常领取保底，原废票飞入黄铜碗吸入动画不受影响
	for i: int in range(35):
		eb.ticket_finished.emit(_make_opened_ticket(9200 + i, 0))
	assert(int(trash_pile.call("get_trash_count")) == 40 and int(gs.get("trash_count")) == 40)
	var payout_3: int = int(pity_bowl.call("try_claim_rebate"))
	assert(payout_3 > 0 and int(gs.get("trash_count")) == 0 and int(trash_pile.call("get_trash_count")) == 0)
	var fx_root: Node3D = trash_pile.get_node_or_null("ConsumeFxProxies") as Node3D
	assert(fx_root != null and fx_root.get_child_count() > 0, "撕撕乐模式领取保底应正常播放废票吸入黄铜碗动画")

	_free_node_tree(main_inst)
	gs.call("reset_game", 100)


func _count_visual_instances(node: Node) -> int:
	var count: int = 0
	if node is MeshInstance3D or node is MultiMeshInstance3D:
		count += 1
	for child: Node in node.get_children():
		count += _count_visual_instances(child)
	return count


func _collect_mesh_aabb(node: Node, parent_xform: Transform3D, stats: Dictionary) -> void:
	var world_xform: Transform3D = parent_xform
	if node is Node3D:
		world_xform = parent_xform * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			var local_aabb: AABB = mi.mesh.get_aabb()
			for c_idx: int in range(8):
				var corner: Vector3 = world_xform * local_aabb.get_endpoint(c_idx)
				assert(is_finite(corner.x) and is_finite(corner.y) and is_finite(corner.z))
				if not bool(stats["has_aabb"]):
					stats["aabb"] = AABB(corner, Vector3.ZERO)
					stats["has_aabb"] = true
				else:
					stats["aabb"] = (stats["aabb"] as AABB).expand(corner)
			stats["mesh_count"] = int(stats["mesh_count"]) + 1
	for child: Node in node.get_children():
		_collect_mesh_aabb(child, world_xform, stats)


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


# Graphical runs animate travel and power. Headless runs finish synchronously.
func _finish_transitions(scene: Node) -> void:
	for tween: Tween in [scene.get_node("StationCamera").get("_travel"), scene.get("_mode_switch_tween")]:
		if tween != null and tween.is_valid() and tween.is_running():
			tween.custom_step(2.0)
	assert(not bool(root.get_node("GameState").get("is_mode_switching")))
	assert(is_equal_approx(float(scene.get("_room_power_level")), 1.0))
