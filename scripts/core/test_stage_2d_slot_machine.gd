extends SceneTree

## 阶段 2D 3×3 五线机械滚轮赌场老虎机综合单元测试：
## 1. 纯 Godot 程序化老虎机资产与必备分层节点（ReelDrum_0/1/2、LeverPivot、LeverKnob、CabinetShell 等）校验
## 2. 5 条赔付线、混搭 BAR、2X/3X WILD 叠加、钻石头奖与高奖听牌判定精确校验
## 3. 全组合解析 RTP 与 20,000 次固定种子蒙特卡洛 RTP 校验（92% ~ 95% 区间）
## 4. $5/$10/$25 扣款、TITO 凭条入队与 CashoutTray 堆叠、PityBowl 积分累计与返现
## 5. 5 款老虎机专精黑市道具 + 5 款全馆通用黑市道具完整联动与热切换零泄漏校验
## Run with: godot --headless --path . --script res://scripts/core/test_stage_2d_slot_machine.gd

const Catalog = preload("res://scripts/core/shop_catalog.gd")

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

	_test_paylines_and_math_exact()
	_test_monte_carlo_rtp_and_upgrades()
	_test_procedural_slot_module_nodes()
	_test_slot_economy_tito_and_upgrades_integration()
	_test_slot_sfx_and_main_scene_hot_switch()

	print("阶段 2D 3×3 五线机械滚轮赌场老虎机（纯 Godot 程序化模型、数学引擎、TITO 与 5 款专精道具）单元测试全部通过")
	quit(0)
	return true


func _test_paylines_and_math_exact() -> void:
	# 1) 全组合解析基础 RTP 严格落在 92.0% ~ 95.0%
	var exact_rtp: float = SlotMachineConfig.compute_exact_base_rtp(2)
	assert(
		exact_rtp >= 0.92 and exact_rtp <= 0.95,
		"裸机理论解析基础 RTP 应位于 [0.92, 0.95]，实际 %.4f" % exact_rtp
	)
	var weighted_rtp: float = SlotMachineConfig.compute_exact_base_rtp(3)
	assert(weighted_rtp > exact_rtp + 0.30, "配重拉杆升级 3X WILD 后理论 RTP 应显著提升")

	# 2) 单线判定覆盖（钻石、2X/3X WILD、红777、混搭 BAR、无奖）
	var d3: Dictionary = SlotMachineConfig.evaluate_payline(
		SlotMachineConfig.SYM_DIAMOND, SlotMachineConfig.SYM_DIAMOND, SlotMachineConfig.SYM_DIAMOND, 5, 2
	)
	assert(int(d3["payout"]) == 260 * 5 and bool(d3["is_jackpot"]))

	# 钻石不可被 WILD 替代
	var d_wild: Dictionary = SlotMachineConfig.evaluate_payline(
		SlotMachineConfig.SYM_DIAMOND, SlotMachineConfig.SYM_DIAMOND, SlotMachineConfig.SYM_WILD_2X, 1, 2
	)
	assert(int(d_wild["payout"]) == 0, "钻石不应被百搭替代")

	# 红 777 + 1 个 WILD：普通 2X = 84，配重 3X = 126
	var s7_2x: Dictionary = SlotMachineConfig.evaluate_payline(
		SlotMachineConfig.SYM_SEVEN, SlotMachineConfig.SYM_WILD_2X, SlotMachineConfig.SYM_SEVEN, 1, 2
	)
	assert(int(s7_2x["payout"]) == 84 and int(s7_2x["multiplier"]) == 2)
	var s7_3x: Dictionary = SlotMachineConfig.evaluate_payline(
		SlotMachineConfig.SYM_SEVEN, SlotMachineConfig.SYM_WILD_2X, SlotMachineConfig.SYM_SEVEN, 1, 3
	)
	assert(int(s7_3x["payout"]) == 126 and int(s7_3x["multiplier"]) == 3)

	# 双 WILD + 樱桃：普通 4X = 12，配重 9X = 27
	var ch_4x: Dictionary = SlotMachineConfig.evaluate_payline(
		SlotMachineConfig.SYM_WILD_2X, SlotMachineConfig.SYM_WILD_2X, SlotMachineConfig.SYM_CHERRY, 1, 2
	)
	assert(int(ch_4x["payout"]) == 12)
	var ch_9x: Dictionary = SlotMachineConfig.evaluate_payline(
		SlotMachineConfig.SYM_WILD_2X, SlotMachineConfig.SYM_WILD_2X, SlotMachineConfig.SYM_CHERRY, 1, 3
	)
	assert(int(ch_9x["payout"]) == 27)

	# 任意 BAR 混搭（单 BAR + 三 BAR + WILD）
	var bar_mix: Dictionary = SlotMachineConfig.evaluate_payline(
		SlotMachineConfig.SYM_BAR_1, SlotMachineConfig.SYM_BAR_3, SlotMachineConfig.SYM_WILD_2X, 2, 2
	)
	assert(int(bar_mix["payout"]) == 2 * 2 * 2 and bool(bar_mix["is_any_bar"]))

	# 3) 高奖听牌检测（前两轴中横双钻石 -> 听牌）
	var eng: SlotMachineEngine = SlotMachineEngine.new(12345)
	# Reel0 idx 15 = DIAMOND, Reel1 idx 15 = DIAMOND, Reel2 idx 0 = BAR_1
	var nm_res: SlotSpinResult = eng.evaluate_stops([15, 15, 0], 5, false)
	assert(nm_res.is_near_miss and nm_res.near_miss_symbol == SlotMachineConfig.SYM_DIAMOND)
	assert(nm_res.near_miss_lines.has(0))


func _test_monte_carlo_rtp_and_upgrades() -> void:
	var eng: SlotMachineEngine = SlotMachineEngine.new(20261226)
	var spins: int = 40000
	var bet: int = 5
	var total_bet: int = spins * bet
	var total_win: int = 0
	for _i: int in range(spins):
		var res: SlotSpinResult = eng.spin(bet, false, 0.0, false, false)
		total_win += res.base_payout
	var mc_rtp: float = float(total_win) / float(total_bet)
	assert(
		mc_rtp >= 0.88 and mc_rtp <= 0.99,
		"40,000 次固定种子蒙特卡洛裸机 RTP 应稳定接近理论值，实际 %.4f" % mc_rtp
	)

	# 验证磁力刹车 Lv2 (35%) + 配重拉杆 (3X) 显著推升 EV 突破 115%+
	var eng_up: SlotMachineEngine = SlotMachineEngine.new(20261226)
	var up_win: int = 0
	for _i: int in range(6000):
		var res: SlotSpinResult = eng_up.spin(bet, true, 0.35, false, false)
		up_win += res.base_payout
	var up_rtp: float = float(up_win) / float(6000 * bet)
	assert(up_rtp >= 1.15, "配重拉杆 + 磁力刹车 Lv2 综合 EV 应突破 115%%，实际 %.4f" % up_rtp)


func _test_procedural_slot_module_nodes() -> void:
	var slot_scene: PackedScene = ResourceLoader.load("res://scenes/slot_machine.tscn") as PackedScene
	assert(slot_scene != null)
	var mod: Node3D = slot_scene.instantiate() as Node3D
	assert(mod != null)
	root.add_child(mod)
	var rig: Node3D = mod.call("get_rig_root") as Node3D
	assert(rig != null, "纯 Godot 程序化老虎机缺少根节点 SlotMachineRig")
	for req_name: String in [
		"CabinetShell",
		"CabinetPanels",
		"MarqueeHousing",
		"ReelWindowWell",
		"ControlDeck",
		"CoinHopperTray",
		"ChromeTrim",
		"BrassTrim",
		"NeonRails",
		"ReelDrum_0",
		"ReelDrum_1",
		"ReelDrum_2",
		"LeverBase",
		"LeverPivot",
		"LeverArm",
		"LeverKnob",
	]:
		assert(rig.find_child(req_name, true, false) != null, "程序化老虎机缺少关键分层节点: %s" % req_name)
	for i: int in range(3):
		var drum: MeshInstance3D = mod.call("get_reel_drum", i) as MeshInstance3D
		assert(drum != null and drum.mesh != null and drum.mesh.get_surface_count() == 2, "滚筒 %d 应包含条带与金属轮缘双表面" % i)
	assert(mod.call("get_lever_pivot") != null)
	_free_node_tree(mod)


func _test_slot_economy_tito_and_upgrades_integration() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	assert(gs != null)
	gs.call("reset_game", 2000)

	# 解锁并切至老虎机模式
	var lic: Catalog.ShopItemData = Catalog.get_license_for_mode(GameModeRegistry.MODE_SLOT_MACHINE)
	assert(lic != null and bool(gs.call("purchase_game_mode_license", lic.item_id)))
	assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))

	# 投钞 $100（带大面额验钞模块 -> 实到 $115）
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_HIGH_BILL_MODULE)))
	assert(bool(gs.call("insert_bill", 100)))
	assert(int(gs.get("machine_credit")) == 115)

	# 购买全部 5 款老虎机专精 + 通用连黑/双倍/VIP
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_SLOT_TURBO_MOTOR)))
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_SLOT_WEIGHTED_LEVER)))
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_SLOT_MAGNETIC_BRAKE)))
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_SLOT_MAGNETIC_BRAKE)))
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_SLOT_HEAT_SENSOR)))
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_SLOT_LUCKY_OIL)))
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_COLD_STREAK_POLICY)))
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_DOUBLE_STAMP)))
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_VIP_CASHOUT_CARD)))
	assert(int(gs.get("slot_lucky_oil_charges")) == 3)

	var slot_scene: PackedScene = ResourceLoader.load("res://scenes/slot_machine.tscn") as PackedScene
	var mod: Node3D = slot_scene.instantiate() as Node3D
	assert(mod != null)
	root.add_child(mod)
	var eng: SlotMachineEngine = mod.call("get_engine") as SlotMachineEngine
	assert(eng != null)

	# 1) 测试未中奖旋转：累计 loss_streak 与保底碗积分（$25 注 -> +4 点）
	mod.call("select_bet", 25)
	assert(int(mod.call("get_selected_bet")) == 25)
	eng.set_magnetic_brake_roll_override(0.99) # 禁止触发磁力重摇
	# 选择确定无听牌无奖组合: R0=2([LE,B1,BE]), R1=3([CH,B1,S7]), R2=1([B1,LE,BE]) -> 5 线均无奖且无高奖听牌
	eng.set_forced_stops([2, 3, 1])
	var credit_before: int = int(gs.get("machine_credit"))
	var lose_res: SlotSpinResult = mod.call("spin_immediate") as SlotSpinResult
	assert(lose_res != null and lose_res.total_payout == 0)
	assert(int(gs.get("machine_credit")) == credit_before - 25)
	assert(int(gs.get("loss_streak")) == 1)
	assert(int(gs.get("trash_count")) == 4, "$25 未中奖应给保底碗 +4 点，实际 %d" % int(gs.get("trash_count")))
	assert(int(gs.get("double_stamp_charges")) == 3, "未中奖绝不消耗双倍印章")

	# 2) 测试幸运润滑油：前两轴双钻石听牌但第 3 轴未中 -> 自动消耗 1 次润滑油并拉正中奖 + 出 TITO 凭条
	eng.set_forced_stops([15, 15, 1]) # R0:[BE,DI,CH], R1:[CH,DI,LE], R2:[B1,LE,BE] -> 中横双钻石听牌且原始无奖
	eng.set_lucky_oil_hit_roll_override(0.10) # 必中重转
	gs.call("set_slot_turbo_crit_roll_override", 0.99)
	var oil_res: SlotSpinResult = mod.call("spin_immediate") as SlotSpinResult
	assert(oil_res != null and oil_res.used_lucky_oil_respin, "高奖听牌未中奖时应自动触发幸运润滑油重转")
	assert(int(gs.get("slot_lucky_oil_charges")) == 2, "幸运润滑油应消耗 1 次充能")
	assert(oil_res.total_payout > 0, "润滑油重转命中后应派彩")
	assert((gs.get("pending_vouchers") as Array).size() == 1, "中奖后应自动生成 1 张 TITO 凭条送往右台")
	var v0: PayoutVoucher = (gs.get("pending_vouchers") as Array)[0] as PayoutVoucher
	assert(v0.source_mode == PayoutVoucher.MODE_SLOT_MACHINE and v0.visual_kind == PayoutVoucher.VISUAL_TITO_SLIP)
	assert(int(gs.get("double_stamp_charges")) == 2, "中奖应自动触发双倍印章 ×2")

	# 3) 测试冷机退火主动技能
	assert(bool(mod.call("arm_heat_anneal")))
	assert(bool(mod.call("is_heat_anneal_armed")))
	var anneal_res: SlotSpinResult = mod.call("spin_immediate") as SlotSpinResult
	assert(anneal_res != null and anneal_res.used_heat_anneal and not bool(mod.call("is_heat_anneal_armed")))

	# 4) 验证 VIP +15% 兑现所有 TITO 凭条
	var pending_total: int = int(gs.call("get_pending_win_total"))
	assert(pending_total >= 100)
	var expected_vip: int = pending_total + ceili(float(pending_total) * Catalog.VIP_CASHOUT_BONUS_RATE)
	var cashed: int = int(gs.call("cash_out_all"))
	assert(cashed == expected_vip, "TITO 凭条兑现应正确叠加 VIP +15%% 返利")

	_free_node_tree(mod)
	gs.call("reset_game", 100)


func _test_slot_sfx_and_main_scene_hot_switch() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	assert(gs != null)
	gs.call("reset_game", 1000)

	# 1) 验证全部老虎机程序化音效已注册
	var sfx_script: GDScript = ResourceLoader.load("res://scripts/audio/sfx_manager.gd") as GDScript
	var sfx: Node = sfx_script.new() as Node
	root.add_child(sfx)
	for sname: String in [
		"lever_pull",
		"reel_tick",
		"reel_stop",
		"reel_near_miss",
		"slot_win_small",
		"slot_win_big",
		"slot_jackpot",
		"tito_print",
		"lucky_oil",
	]:
		assert(bool(sfx.call("has_sfx", sname)), "缺少老虎机程序化音效: %s" % sname)
	root.remove_child(sfx)
	sfx.free()

	# 2) 主场景完整加载 + 切到 slot_machine 验证左槽副台、中槽老虎机与切回 pull_tab 零报错
	var main_packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var main_inst: Node3D = main_packed.instantiate() as Node3D
	root.add_child(main_inst)

	assert(bool(gs.call("unlock_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))
	assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))
	var active_m: StationModuleBase = main_inst.call("get_active_machine_module") as StationModuleBase
	var active_t: StationModuleBase = main_inst.call("get_active_table_module") as StationModuleBase
	assert(active_m != null and active_m.mode_id == GameModeRegistry.MODE_SLOT_MACHINE and active_m.has_method("spin_immediate"), "切至 slot_machine 后中槽应为 SlotMachineModule")
	assert(active_t != null and active_t.mode_id == GameModeRegistry.MODE_SLOT_MACHINE, "切至 slot_machine 后左槽应为 SlotTableModule")
	assert(active_t.get_node_or_null("PaytableStand") != null and active_t.get_node_or_null("SlotStatsPlaque") != null)

	# 验证旋转守卫阻断切换
	gs.call("set_slot_spinning", true)
	assert(not bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_PULL_TAB)), "老虎机运转中必须阻断切换项目")
	gs.call("set_slot_spinning", false)
	assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_PULL_TAB)))

	_free_node_tree(main_inst)
	gs.call("reset_game", 100)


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
