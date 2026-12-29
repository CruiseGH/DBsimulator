extends SceneTree

## 阶段 2D 3×3 五线机械滚轮赌场老虎机综合单元测试：
## 1. 纯 Godot 程序化老虎机资产与必备分层节点（ReelDrum_0/1/2、LeverPivot、LeverKnob、CabinetShell 等）校验
## 2. 5 条赔付线、混搭 BAR、2X/3X WILD 叠加、钻石头奖与高奖听牌判定精确校验
## 3. 全组合解析 RTP 与 20,000 次固定种子蒙特卡洛 RTP 校验（92% ~ 95% 区间）
## 4. $5/$10/$25 扣款、TITO 凭条入队与 CashoutTray 堆叠、PityBowl 积分累计与返现
## 5. 5 款老虎机专精黑市道具 + 5 款全馆通用黑市道具完整联动与热切换零泄漏校验
## Run with: godot --headless --path . --script res://scripts/core/test_stage_2d_slot_machine.gd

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

	_test_paylines_and_math_exact()
	_test_monte_carlo_rtp_and_upgrades()
	_test_procedural_slot_module_nodes()
	_test_slot_economy_tito_and_upgrades_integration()
	_test_slot_tito_auto_credit_and_cashout()
	_test_slot_sfx_and_main_scene_hot_switch()
	_test_phase3_juice_state_machines()
	_test_slot_button_clarity_and_states()
	_test_staged_prewarm_and_teardown_isolation()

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
	var wild: String = SlotMachineConfig.SYM_WILD_2X
	var triple: Dictionary = SlotMachineConfig.evaluate_payline(wild, wild, wild, 5, 3)
	assert(int(triple["payout"]) == 115 * 5, "三枚百搭固定按每线下注的 115 倍计奖")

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
		var strip_verts: PackedVector3Array = drum.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
		assert(strip_verts.size() >= 16 * 6 * 6, "滚筒 %d 应具备高细分连续柱面几何" % i)
		assert(mod.get_node_or_null("ReelDrumDepthShade_%d" % i) != null, "滚筒 %d 缺少贴合柱面的深腔暗影罩" % i)
	assert(mod.get_node_or_null("ReelWindowGlass") != null, "滚轮窗缺少防护玻璃层")
	for line_idx: int in range(SlotMachineConfig.PAYLINE_COUNT):
		assert(mod.get_node_or_null("Payline_%d" % line_idx) != null, "缺少中奖线节点 Payline_%d" % line_idx)
	assert(mod.call("get_lever_pivot") != null)
	_check_note_and_clearance(mod)
	_free_node_tree(mod)


func _check_note_and_clearance(mod: Node3D) -> void:
	var gs: Node = root.get_node("GameState")
	gs.call("reset_game", 2000)
	mod.call("activate_mode")
	mod.call("_insert_bill", 100)
	assert(mod.get("_feeding_note") == null and gs.get("cash") == 2000)
	mod.call("_insert_bill", 20)
	var note: Node3D = mod.get("_feeding_note") as Node3D
	assert(note != null and note.visible)
	mod.call("_insert_bill", 50)
	assert(gs.get("cash") == 1980 and gs.get("machine_credit") == 20)
	mod.call("deactivate_mode")
	assert(not note.visible and mod.get("_feeding_note") == null)
	mod.call("_insert_bill", 10)
	assert(gs.get("cash") == 1980)
	mod.call("activate_mode")
	gs.call("debug_max_all_upgrades")
	mod.call("_sync_upgrades")
	var oil: Node3D = mod.get("_oil_badge_root") as Node3D
	var arm: Node3D = mod.get("_weighted_arm") as Node3D
	var drum: Node3D = mod.get("_weighted_drum") as Node3D
	var rotor: Node3D = mod.get("_weighted_drum_rotor") as Node3D
	var lbase: Node3D = (mod.call("get_rig_root") as Node3D).find_child("LeverBase", true, false) as Node3D
	assert(oil.visible and arm.visible and drum.visible and rotor != null and lbase != null)
	var base_box: AABB = _measure_vertex_aabb(lbase)
	for pose_val: float in [-0.035, 0.0, 0.25, 0.50, 0.60, 0.70, 0.85, 1.0]:
		mod.call("_set_lever_pull_ratio", pose_val)
		var sweep: AABB = _measure_visual_aabb(arm)
		assert(not sweep.intersects(_measure_visual_aabb(oil)))
		assert(not sweep.intersects(_measure_visual_aabb(drum)))
		var rotor_box: AABB = _measure_vertex_aabb(rotor)
		var gap_y: float = base_box.position.y - rotor_box.end.y
		assert(gap_y >= 0.002, "配重鼓转子与原杆基座在行程 %.3f 处垂直净距不足 2mm: %.4fm" % [pose_val, gap_y])
	for step: int in range(-2, 21):
		mod.call("_set_lever_pull_ratio", float(step) / 20.0)
		var sweep: AABB = _measure_visual_aabb(arm)
		assert(not sweep.intersects(_measure_visual_aabb(oil)))
		assert(not sweep.intersects(_measure_visual_aabb(drum)))
	gs.call("reset_game", 5)
	mod.call("_insert_bill", 10)
	assert(gs.get("cash") == 5 and mod.get("_feeding_note") == null)
	gs.call("reset_game", 2000)
	mod.call("_insert_bill", 10)
	assert(mod.get("_feeding_note") != null)
	var feed_mesh: MeshInstance3D = (mod.get("_feeding_note") as Node3D).get_child(0) as MeshInstance3D
	assert(feed_mesh.material_override is ShaderMaterial, "老虎机投钞纸币应使用平面裁剪 ShaderMaterial")
	gs.call("reset_game", 2000)
	assert(mod.get("_feeding_note") == null)
	# 验证老虎机大面额验钞模块：$50 不触发、$100 触发 0.70s 曲线与 BillReward，切模式及 reset_game 彻底隐藏复位
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_HIGH_BILL_MODULE)))
	mod.call("_sync_upgrades")
	mod.call("_insert_bill", 50)
	assert(float(mod.get("_high_bill_bonus_fx_time")) <= 0.001, "老虎机投入 $50 不应触发大面额验钞")
	mod.call("_clear_note")
	mod.call("_insert_bill", 100)
	assert(absf(float(mod.get("_high_bill_bonus_fx_time")) - 0.70) < 0.001, "老虎机投入 $100 应触发 0.70s 验钞返利")
	var reward: Node3D = mod.get("_high_bill_reward") as Node3D
	var uv_sweep: Node3D = mod.get("_high_bill_uv_sweep") as Node3D
	assert(reward != null and uv_sweep != null)
	mod.call("_update_high_bill_fx", 0.68)
	assert((reward.get_node(^"Feedback") as Node3D).visible)
	mod.call("deactivate_mode")
	assert(not (reward.get_node(^"Feedback") as Node3D).visible and not uv_sweep.visible and float(mod.get("_high_bill_bonus_fx_time")) == 0.0)
	mod.call("activate_mode")
	mod.call("_trigger_high_bill_bonus_fx")
	mod.call("_update_high_bill_fx", 0.68)
	assert((reward.get_node(^"Feedback") as Node3D).visible)
	gs.call("reset_game", 2000)
	assert(not (reward.get_node(^"Feedback") as Node3D).visible and not uv_sweep.visible and float(mod.get("_high_bill_bonus_fx_time")) == 0.0)


func _test_slot_economy_tito_and_upgrades_integration() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	assert(gs != null)
	gs.call("reset_game", 2000)

	# 解锁并切至老虎机模式
	var lic: Catalog.ShopItemData = Catalog.get_license_for_mode(GameModeRegistry.MODE_SLOT_MACHINE)
	assert(lic != null and bool(gs.call("purchase_game_mode_license", lic.item_id)))
	assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))

	# 投钞 $100，按大面额验钞模块当前配置增加赠额。
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_HIGH_BILL_MODULE)))
	assert(bool(gs.call("insert_bill", 100)))
	assert(int(gs.get("machine_credit")) == 100 + Catalog.HIGH_BILL_BONUS_CREDIT)
	# 后续四次 $25 和两次 $5 共需 $110，赠额调整后需补投。
	assert(bool(gs.call("insert_bill", 10)))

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

	# 3) 退火切换不扣费，开转时两个账户须同时满足条件。
	var money: int = int(gs.get("cash"))
	var credit: int = int(gs.get("machine_credit"))
	var spent: int = int(gs.get("total_spent"))
	assert(bool(mod.call("arm_heat_anneal")))
	assert(bool(mod.call("arm_heat_anneal")))
	assert(not bool(mod.call("is_heat_anneal_armed")))
	assert(int(gs.get("cash")) == money)
	assert(bool(mod.call("arm_heat_anneal")))
	gs.set("cash", 9)
	assert(mod.call("spin_immediate") == null)
	assert(int(gs.get("machine_credit")) == credit and int(gs.get("cash")) == 9)
	gs.set("cash", money)
	gs.set("machine_credit", 0)
	assert(mod.call("spin_immediate") == null)
	assert(int(gs.get("cash")) == money and int(gs.get("total_spent")) == spent)
	gs.set("machine_credit", credit)
	assert(bool(mod.call("is_heat_anneal_armed")))
	var anneal_res: SlotSpinResult = mod.call("spin_immediate") as SlotSpinResult
	assert(anneal_res != null and anneal_res.used_heat_anneal and not bool(mod.call("is_heat_anneal_armed")))

	assert(int(gs.get("cash")) == money - 10 and int(gs.get("machine_credit")) == credit - 25)
	assert(int(gs.get("total_spent")) == spent + 35)
	assert(anneal_res.used_weighted_lever and anneal_res.wild_multiplier_used == 3)
	mod.call("_toggle_oil")
	mod.call("_toggle_speed")
	var oil_before: int = int(gs.get("slot_lucky_oil_charges"))
	eng.set_forced_stops([15, 15, 1])
	var off: SlotSpinResult = mod.call("spin_immediate") as SlotSpinResult
	assert(not off.used_lucky_oil_respin and not off.used_heat_anneal)
	assert(not bool(mod.get("_fast_spin")) and int(gs.get("slot_lucky_oil_charges")) == oil_before)
	mod.call("_toggle_speed")
	eng.set_seed(1)
	eng.set_magnetic_brake_roll_override(0.0)
	eng.set_forced_stops([2, 3, 1])
	mod.call("select_bet", 5)
	var braked: SlotSpinResult = mod.call("spin_immediate") as SlotSpinResult
	assert(braked.used_magnetic_brake and bool(mod.get("_fast_spin")))
	assert("MAG BRAKE" in (mod.get("_feedback") as Label3D).text)

	# 原速不改变超频资格，未替换结果不得标为磁刹。
	mod.call("_toggle_speed")
	eng.set_magnetic_brake_roll_override(0.99)
	gs.call("set_slot_turbo_crit_roll_override", 0.0)
	var small: Array[int] = []
	for i: int in range(256):
		var stops: Array[int] = [i / 16, i % 16, 1]
		var candidate: SlotSpinResult = eng.evaluate_stops(stops, 5, true)
		if candidate.base_payout > 0 and candidate.base_payout <= 15:
			small = stops
			break
	assert(not small.is_empty())
	eng.set_forced_stops(small)
	var boosted: SlotSpinResult = mod.call("spin_immediate") as SlotSpinResult
	assert(boosted.is_turbo_overclock and not boosted.used_magnetic_brake)
	assert("BOOST x1.5" in (mod.get("_feedback") as Label3D).text)
	gs.call("set_slot_turbo_crit_roll_override", -1.0)

	# 4) 验证 VIP 返利兑现所有 TITO 凭条
	var pending_total: int = int(gs.call("get_pending_win_total"))
	assert(pending_total >= 100)
	var expected_vip: int = pending_total + ceili(float(pending_total) * Catalog.VIP_CASHOUT_BONUS_RATE)
	var cashed: int = int(gs.call("cash_out_all"))
	assert(cashed == expected_vip, "TITO 凭条兑现应正确叠加 VIP 返利")

	_free_node_tree(mod)
	gs.call("reset_game", 100)


func _test_slot_tito_auto_credit_and_cashout() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	var eb: EventBusScript = root.get_node_or_null("EventBus") as EventBusScript
	assert(gs != null and eb != null)
	gs.call("reset_game", 500)
	assert(int(gs.get("SLOT_TITO_PHYSICAL_THRESHOLD")) == 20, "小额自动折现阈值应为 $20")

	assert(bool(gs.call("insert_bill", 50)))
	assert(int(gs.get("cash")) == 450 and int(gs.get("machine_credit")) == 50)

	# 1) 验证 $15（< $20）中奖直接增加 machine_credit，不生成物理 PayoutVoucher
	var auto_events: Array[Array] = []
	var auto_cb: Callable = func(amount: int, new_credit: int) -> void:
		auto_events.append([amount, new_credit])
	eb.slot_tito_auto_credited.connect(auto_cb)

	var win15: SlotSpinResult = SlotSpinResult.new(1001, 5)
	win15.base_payout = 15
	gs.call("register_finished_slot_spin", win15)
	assert(win15.total_payout == 15)
	assert(int(gs.get("machine_credit")) == 65, "$15 小额中奖应直接折回 machine_credit（50 -> 65），实际 %d" % int(gs.get("machine_credit")))
	assert(int(gs.get("total_won")) == 15, "$15 自动折现应计入 total_won")
	assert(int(gs.get("slot_total_tito_issued")) == 15, "$15 自动折现仍应计入 slot_total_tito_issued")
	assert((gs.get("pending_vouchers") as Array).is_empty(), "$15 小额中奖不应生成去右台的物理 PayoutVoucher")
	assert(auto_events.size() == 1 and int(auto_events[0][0]) == 15 and int(auto_events[0][1]) == 65)

	# 边界校验：$19 自动折现，$20 吐物理 TITO 凭条
	var win19: SlotSpinResult = SlotSpinResult.new(1002, 5)
	win19.base_payout = 19
	gs.call("register_finished_slot_spin", win19)
	assert(int(gs.get("machine_credit")) == 84 and (gs.get("pending_vouchers") as Array).is_empty())

	var win20: SlotSpinResult = SlotSpinResult.new(1003, 5)
	win20.base_payout = 20
	gs.call("register_finished_slot_spin", win20)
	assert(int(gs.get("machine_credit")) == 84, "$20 达到阈值后不应直接加 machine_credit")
	assert((gs.get("pending_vouchers") as Array).size() == 1, "$20 达到阈值应生成 1 张物理 PayoutVoucher")

	# 2) 验证 $25（>= $20）中奖生成物理 PayoutVoucher 且不直接加 machine_credit
	var credit_before_25: int = int(gs.get("machine_credit"))
	var won_before_25: int = int(gs.get("total_won"))
	var win25: SlotSpinResult = SlotSpinResult.new(1004, 5)
	win25.base_payout = 25
	gs.call("register_finished_slot_spin", win25)
	assert(int(gs.get("machine_credit")) == credit_before_25, "$25 大额中奖不应直接增加 machine_credit")
	assert(int(gs.get("total_won")) == won_before_25, "$25 物理凭条在右台兑现前不应提前计入 total_won")
	assert((gs.get("pending_vouchers") as Array).size() == 2, "$25 中奖应新增 1 张物理 PayoutVoucher")
	var v25: PayoutVoucher = (gs.get("pending_vouchers") as Array)[1] as PayoutVoucher
	assert(v25.payout == 25 and v25.visual_kind == PayoutVoucher.VISUAL_TITO_SLIP)
	assert(int(gs.get("slot_total_tito_issued")) == 15 + 19 + 20 + 25)
	eb.slot_tito_auto_credited.disconnect(auto_cb)

	# 3) 老虎机模块联动：小额折现音效/VFD/AUTO 不断流、大额 TITO 打印、multiplier_pop 与主动退票
	gs.call("reset_game", 500)
	assert(bool(gs.call("unlock_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))
	assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))
	assert(bool(gs.call("insert_bill", 50)))

	var slot_scene: PackedScene = ResourceLoader.load("res://scenes/slot_machine.tscn") as PackedScene
	var mod: Node3D = slot_scene.instantiate() as Node3D
	root.add_child(mod)
	var eng: SlotMachineEngine = mod.call("get_engine") as SlotMachineEngine
	assert(mod.find_child("TitoSlotArea", true, false) != null, "老虎机应具备可点击的 TITO 退票槽区域 TitoSlotArea")

	var sfx_events: Array[String] = []
	var sfx_cb: Callable = func(sfx_name: String, _pitch: float) -> void:
		sfx_events.append(sfx_name)
	eb.sfx_requested.connect(sfx_cb)

	# 查找 $5 下注下纯小额（1 ~ 19 且无 WILD）、含 WILD 翻倍、以及 >= $20 的固定停点
	var small_plain_stops: Array[int] = []
	var wild_win_stops: Array[int] = []
	var big_stops: Array[int] = []
	for i0: int in range(16):
		for i1: int in range(16):
			for i2: int in range(16):
				var stops: Array[int] = [i0, i1, i2]
				var cand: SlotSpinResult = eng.evaluate_stops(stops, 5, false)
				if cand.base_payout <= 0:
					continue
				var has_w: bool = false
				for wl: Dictionary in cand.winning_lines:
					if int(wl.get("wild_count", 0)) > 0:
						has_w = true
						break
				if small_plain_stops.is_empty() and not has_w and cand.base_payout < 20:
					small_plain_stops = stops
				if wild_win_stops.is_empty() and has_w:
					wild_win_stops = stops
				if big_stops.is_empty() and not has_w and cand.base_payout >= 20:
					big_stops = stops
				if not small_plain_stops.is_empty() and not wild_win_stops.is_empty() and not big_stops.is_empty():
					break
			if not small_plain_stops.is_empty() and not wild_win_stops.is_empty() and not big_stops.is_empty():
				break
		if not small_plain_stops.is_empty() and not wild_win_stops.is_empty() and not big_stops.is_empty():
			break
	assert(not small_plain_stops.is_empty() and not wild_win_stops.is_empty() and not big_stops.is_empty())

	# 3a) 小额纯中奖：开启 AUTO 不断流、直接加机台额度、不打物理凭条、触发入账音、不误播 tito_print 与 multiplier_pop
	mod.call("select_bet", 5)
	mod.call("_toggle_auto_spin")
	assert(bool(mod.call("is_auto_spin_enabled")))
	var cred_pre: int = int(gs.get("machine_credit"))
	sfx_events.clear()
	eng.set_forced_stops(small_plain_stops)
	var s_res: SlotSpinResult = mod.call("spin_immediate") as SlotSpinResult
	assert(s_res != null and s_res.total_payout > 0 and s_res.total_payout < 20)
	assert(int(gs.get("machine_credit")) == cred_pre - 5 + s_res.total_payout)
	assert((gs.get("pending_vouchers") as Array).is_empty())
	assert(not bool(mod.get("_big_win_pause")) and bool(mod.call("is_auto_spin_enabled")), "小额自动折现不得打断 AUTO")
	assert((mod.get("_status_label") as Label3D).text == "CREDITED +$%d" % s_res.total_payout)
	assert(sfx_events.has("tray_win_small") and not sfx_events.has("tito_print") and not sfx_events.has("multiplier_pop"))

	# 3b) WILD 翻倍中奖：必须触发 multiplier_pop
	sfx_events.clear()
	eng.set_forced_stops(wild_win_stops)
	var w_res: SlotSpinResult = mod.call("spin_immediate") as SlotSpinResult
	assert(w_res != null and w_res.total_payout > 0)
	assert(sfx_events.has("multiplier_pop"), "触发 2X/3X WILD 翻倍中奖应发出 multiplier_pop 音效")

	# 3c) 大额（>= $20）中奖：生成物理 TITO 凭条并播放 tito_print，不直接加 machine_credit
	var v_count_before: int = (gs.get("pending_vouchers") as Array).size()
	var cred_before_big: int = int(gs.get("machine_credit"))
	sfx_events.clear()
	eng.set_forced_stops(big_stops)
	var b_res: SlotSpinResult = mod.call("spin_immediate") as SlotSpinResult
	assert(b_res != null and b_res.total_payout >= 20)
	assert(int(gs.get("machine_credit")) == cred_before_big - 5, "大额中奖不应直接折回 machine_credit")
	assert((gs.get("pending_vouchers") as Array).size() == v_count_before + 1)
	assert(sfx_events.has("tito_print"), "大额中奖应保留 tito_print 音效")

	# 3d) 双倍印章翻倍触发 multiplier_pop
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_DOUBLE_STAMP)))
	sfx_events.clear()
	eng.set_forced_stops(small_plain_stops)
	var ds_res: SlotSpinResult = mod.call("spin_immediate") as SlotSpinResult
	assert(ds_res != null and ds_res.payout_multiplier == 2)
	assert(sfx_events.has("multiplier_pop"), "触发双倍印章翻倍应发出 multiplier_pop 音效")

	# 3e) 主动 TITO CASHOUT（退票）：将当前 machine_credit 全部退回 cash，不重复增加 total_won
	var cash_before_co: int = int(gs.get("cash"))
	var credit_before_co: int = int(gs.get("machine_credit"))
	var won_before_co: int = int(gs.get("total_won"))
	assert(credit_before_co > 0)
	sfx_events.clear()
	var refunded: int = int(mod.call("cash_out_tito_credit"))
	assert(refunded == credit_before_co, "主动退票应完整结算全部机台额度")
	assert(int(gs.get("machine_credit")) == 0, "主动退票后机台额度应清零")
	assert(int(gs.get("cash")) == cash_before_co + credit_before_co, "主动退票应将全部额度退回手头现金")
	assert(int(gs.get("total_won")) == won_before_co, "主动退票不得重复计入 total_won")
	assert(not bool(mod.call("is_auto_spin_enabled")), "主动退票应安全关闭 AUTO")
	assert(sfx_events.has("tito_print"), "主动退票应保留 TITO 打印仪式音效")
	assert(int(mod.call("cash_out_tito_credit")) == 0, "额度为 0 时再次退票应安全返回 0")

	eb.sfx_requested.disconnect(sfx_cb)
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
		"slot_button_heavy",
		"slot_count_tick",
		"slot_near_miss_tick",
		"lever_ratchet_tick",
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
	_finish_transitions(main_inst)
	var active_m: StationModuleBase = main_inst.call("get_active_machine_module") as StationModuleBase
	var active_t: StationModuleBase = main_inst.call("get_active_table_module") as StationModuleBase
	assert(active_m != null and active_m.mode_id == GameModeRegistry.MODE_SLOT_MACHINE and active_m.has_method("spin_immediate"), "切至 slot_machine 后中槽应为 SlotMachineModule")
	assert(active_t != null and active_t.mode_id == GameModeRegistry.MODE_SLOT_MACHINE, "切至 slot_machine 后左槽应为 SlotTableModule")
	assert(active_t.get_node_or_null("PaytableStand") != null and active_t.get_node_or_null("SlotStatsPlaque") != null)

	assert(main_inst.find_child("ModeTransitionOverlay", true, false) == null)
	assert(main_inst.get_node_or_null("HUD/StationNavigation") == null)
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_SLOT_HEAT_SENSOR)))
	assert(main_inst.find_child("RackEntryClickArea", true, false) == null)
	var shell: Node3D = active_m.find_child("CabinetShell", true, false) as Node3D
	var bounds: AABB = _measure_visual_aabb(shell)
	assert(bounds.size.distance_to(Vector3(1.486156, 2, 0.962)) < 0.003, str(bounds))
	assert(bounds.position.distance_to(Vector3(-0.743078, 0, -0.36)) < 0.003, str(bounds))
	assert(active_m.get("_wild_print") == 2 and active_t.get("_wild_print") == 2)
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_SLOT_WEIGHTED_LEVER)))
	assert(active_m.get("_wild_print") == 3 and active_t.get("_wild_print") == 3)
	assert(active_m.call("_symbol_short_code", SlotMachineConfig.SYM_WILD_2X, false) == "3X WILD")
	var saved_cash: int = int(gs.get("cash"))
	assert(bool(active_m.call("arm_heat_anneal")))
	gs.call("request_station", "table")
	_finish_transitions(main_inst)
	assert(gs.get("current_station") == "table")
	gs.call("request_station", "machine")
	_finish_transitions(main_inst)
	assert(bool(active_m.call("is_heat_anneal_armed")))
	gs.call("set_slot_spinning", true)
	gs.call("request_station", "cashout")
	_finish_transitions(main_inst)
	assert(gs.get("current_station") == "machine")
	assert(not bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_PULL_TAB)), "老虎机运转中必须阻断切换项目")
	gs.call("set_slot_spinning", false)
	assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_PULL_TAB)))
	_finish_transitions(main_inst)
	assert(not bool(active_m.call("is_heat_anneal_armed")) and int(gs.get("cash")) == saved_cash)
	main_inst.call("dispose_mode_modules", GameModeRegistry.MODE_SLOT_MACHINE)
	assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))
	_finish_transitions(main_inst)
	active_m = main_inst.call("get_active_machine_module") as StationModuleBase
	active_t = main_inst.call("get_active_table_module") as StationModuleBase
	assert(active_m.get("_wild_print") == 3 and active_t.get("_wild_print") == 3)

	_free_node_tree(main_inst)
	gs.call("reset_game", 100)


func _test_phase3_juice_state_machines() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	var eb: EventBusScript = root.get_node_or_null("EventBus") as EventBusScript
	assert(gs != null and eb != null)
	gs.call("reset_game", 1000)

	var main_packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var main_inst: Node3D = main_packed.instantiate() as Node3D
	root.add_child(main_inst)
	assert(bool(gs.call("unlock_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))
	assert(bool(main_inst.call("switch_game_mode_immediate", GameModeRegistry.MODE_SLOT_MACHINE)))
	var mod: Node3D = main_inst.call("get_active_machine_module") as Node3D
	var cam: Camera3D = main_inst.get_node("StationCamera") as Camera3D
	assert(mod != null and cam != null)

	# 1) 听牌 FOV 微聚焦与切换工位强制复位验证
	var base_fov: float = float(cam.call("get_base_fov"))
	assert(is_equal_approx(cam.fov, base_fov))
	cam.call("set_focus_fov_offset", -1.8, 0.0)
	assert(is_equal_approx(cam.fov, base_fov - 1.8), "听牌 FOV 应微收 -1.8°")
	eb.station_changed.emit("table")
	_finish_transitions(main_inst)
	assert(is_equal_approx(cam.fov, base_fov), "切换至桌面工位后相机 FOV 必须强制复位")
	eb.station_changed.emit("machine")
	_finish_transitions(main_inst)

	# 2) 赢钱数字滚动与一键跳过状态机验证
	assert(not bool(mod.call("is_win_countup_active")))
	assert(not bool(mod.call("skip_win_countup")), "未滚动时跳过应返回 false")
	mod.call("start_win_countup", 125, true, false)
	assert(bool(mod.call("is_win_countup_active")), "启动滚动后应进入 countup 活跃态")
	assert(int(mod.call("get_displayed_win_amount")) == 0, "滚动初始显示应为 $0")
	assert(bool(mod.call("skip_win_countup")), "滚动中跳过应成功返回 true")
	assert(not bool(mod.call("is_win_countup_active")), "跳过后应立即结束滚动态")
	assert(int(mod.call("get_displayed_win_amount")) == 125, "跳过后显示金额应直接定格终值 $125")

	# 3) 急停（Slam Stop）守卫与跨格角度 tick 触发验证
	assert(not bool(mod.call("is_slam_stop_armed")))
	assert(not bool(mod.call("trigger_slam_stop")), "未旋转时急停必须安全拒绝")

	var tick_events: Array[String] = []
	var sfx_cb: Callable = func(sfx_name: String, _pitch: float) -> void:
		tick_events.append(sfx_name)
	eb.sfx_requested.connect(sfx_cb)
	mod.set("_last_reel_tick_sfx_sec", -10.0)
	mod.set("_reel_last_tick_step", [0, 0, 0])
	mod.set("_near_miss_active", false)
	mod.call("_set_reel_angle_and_tick", 0, TAU / 16.0 + 0.05)
	assert(tick_events.has("reel_tick"), "正常跨过 STEP_ANGLE 应触发角度同步 reel_tick")

	tick_events.clear()
	mod.set("_last_reel_tick_sfx_sec", -10.0)
	mod.set("_near_miss_active", true)
	mod.call("_set_reel_angle_and_tick", 2, TAU / 16.0 + 0.05)
	assert(tick_events.has("slot_near_miss_tick"), "听牌期间第 3 轴跨格应触发 slot_near_miss_tick")
	eb.sfx_requested.disconnect(sfx_cb)

	# 手动急停不启动磁钳动画。图形模式下也检查 Tween，避免与真实换奖混淆。
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_SLOT_MAGNETIC_BRAKE)))
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_SLOT_MAGNETIC_BRAKE)))
	mod.set("_is_spinning", true)
	mod.set("_slam_stop_armed", true)
	assert(bool(mod.call("trigger_slam_stop")))
	assert(mod.get("_brake_tween") == null)
	for jaw_v: Variant in (mod.get("_jaws") as Array):
		var jaw: Node3D = jaw_v as Node3D
		assert(is_equal_approx(absf(jaw.position.x), 6.0), "手动急停不得驱动磁刹磁钳夹紧")
	assert(not "MAG BRAKE" in (mod.get("_feedback") as Label3D).text)

	# 4) 重置清场与 FOV 复位校验
	mod.call("_on_game_reset")
	assert(not bool(mod.call("is_win_countup_active")) and not bool(mod.call("is_slam_stop_armed")))
	assert(is_equal_approx(cam.fov, base_fov))

	# 每十局开始下一档，封顶后保持满条。中奖结算和 HUD 同时清零。
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_COLD_STREAK_POLICY)))
	var hud: CanvasLayer = main_inst.get_node("HUD") as CanvasLayer
	var meter: ProgressBar = hud.get("_policy_meter") as ProgressBar
	var label: Label = hud.get("_cold_streak_label") as Label
	assert(meter.value == 0.0 and int(meter.max_value) == 10 and label.text == "连输加奖 +0% · 下档 0/10")
	for losses: int in range(1, 102):
		gs.call("register_finished_slot_spin", SlotSpinResult.new(losses, 5))
		if losses in [9, 10, 11, 19, 20, 99, 100, 101]:
			var progress: int = 10 if losses >= 100 else losses % 10
			assert(int(meter.value) == progress and int(meter.max_value) == 10)
			var expected: String = "连输加奖 +100% · 已封顶" if losses >= 100 else "连输加奖 +%d%% · 下档 %d/10" % [losses - progress, progress]
			assert(label.text == expected, label.text)
	var win: SlotSpinResult = SlotSpinResult.new(102, 5)
	win.base_payout = 10
	gs.call("register_finished_slot_spin", win)
	assert(win.total_payout == 20 and int(gs.get("loss_streak")) == 0)
	assert(meter.value == 0.0 and label.text == "连输加奖 +0% · 下档 0/10")

	_free_node_tree(main_inst)
	gs.call("reset_game", 100)


func _test_slot_button_clarity_and_states() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	assert(gs != null)
	gs.call("reset_game", 500)
	assert(bool(gs.call("unlock_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))

	var slot_scene: PackedScene = ResourceLoader.load("res://scenes/slot_machine.tscn") as PackedScene
	var mod: Node3D = slot_scene.instantiate() as Node3D
	assert(mod != null)
	root.add_child(mod)

	# 1) 校验全部 11 个老虎机按钮的键帽、MSDF 描边字标、行程与 Area3D 点击盒对齐
	var rest_map: Dictionary = mod.get("_cap_rest_z") as Dictionary
	var press_map: Dictionary = mod.get("_cap_press_z") as Dictionary
	assert(mod.find_child("*CoinReject*", true, false) == null)
	for btn_name: String in [
		"BetCycleBtn", "BetMaxBtn", "AutoSpinBtn", "SpinBtn",
		"Bill_10", "Bill_20", "Bill_50", "Bill_100", "HeatAnnealBtn", "SpeedSwitch", "OilValveBtn",
	]:
		var btn_root: Node3D = mod.find_child(btn_name, true, false) as Node3D
		assert(btn_root != null, "缺少老虎机按钮节点: %s" % btn_name)
		var cap: MeshInstance3D = btn_root.get_node_or_null("%sCap" % btn_name) as MeshInstance3D
		var area: Area3D = btn_root.get_node_or_null("%sArea" % btn_name) as Area3D
		assert(cap != null and area != null, "按钮 %s 缺少 Cap 或 Area3D" % btn_name)
		assert(rest_map.has(cap) and press_map.has(cap), "按钮 %s 缺少按压行程配置" % btn_name)
		assert(float(press_map[cap]) < float(rest_map[cap]), "按钮 %s 按压终点应深于常态位置" % btn_name)
		var main_lbl: Label3D = cap.get_node_or_null("MainCaption") as Label3D
		assert(main_lbl != null and not main_lbl.text.is_empty(), "按钮 %s 缺少 MainCaption" % btn_name)
		var sys_font: SystemFont = main_lbl.font as SystemFont
		assert(sys_font != null and sys_font.multichannel_signed_distance_field, "按钮 %s 应启用 MSDF 字体渲染" % btn_name)
		assert(main_lbl.outline_size >= 10, "按钮 %s 应配置高对比度描边" % btn_name)
		assert(cap.get_node_or_null("AcrylicLens") == null, "按钮 %s 不应再叠加遮挡字标的发白护片" % btn_name)
		var cs: CollisionShape3D = area.get_child(0) as CollisionShape3D
		var bshape: BoxShape3D = cs.shape as BoxShape3D if cs != null else null
		assert(bshape != null and bshape.size.x > 0.03 and bshape.size.y > 0.02, "按钮 %s 碰撞盒尺寸异常" % btn_name)
		assert(absf(area.position.x - cap.position.x) < 0.002 and absf(area.position.y - cap.position.y) < 0.002, "按钮 %s 点击盒中心未与键帽对齐" % btn_name)

	# 2) 校验 2×2 验钞面额键上下行碰撞盒严格无重叠
	var b10: Node3D = mod.find_child("Bill_10", true, false) as Node3D
	var b50: Node3D = mod.find_child("Bill_50", true, false) as Node3D
	var b10_box: BoxShape3D = ((b10.get_node("Bill_10Area") as Area3D).get_child(0) as CollisionShape3D).shape as BoxShape3D
	var b50_box: BoxShape3D = ((b50.get_node("Bill_50Area") as Area3D).get_child(0) as CollisionShape3D).shape as BoxShape3D
	var b20: Node3D = mod.find_child("Bill_20", true, false) as Node3D
	assert(b20.position.x - b10.position.x > b10_box.size.x)
	var row_gap: float = absf(b10.position.y - b50.position.y) - (b10_box.size.y + b50_box.size.y) * 0.5
	assert(row_gap > 0.001, "验钞上下行按钮碰撞盒存在重叠，实际间距 %.4f" % row_gap)

	# 3) 校验按钮交互状态切换（常态 / AUTO ON / 急停 STOP / 低额度压暗与悬停一致性）
	var eb: EventBusScript = root.get_node_or_null("EventBus") as EventBusScript
	assert(eb != null)
	var auto_sub: Label3D = mod.get("_auto_btn_sub_label") as Label3D
	var spin_lbl: Label3D = mod.get("_spin_btn_main_label") as Label3D
	var spin_cap: MeshInstance3D = mod.get("_spin_btn_cap") as MeshInstance3D
	var max_cap: MeshInstance3D = mod.get("_bet_max_btn_cap") as MeshInstance3D
	var spin_mat: StandardMaterial3D = spin_cap.material_override as StandardMaterial3D
	var max_mat: StandardMaterial3D = max_cap.material_override as StandardMaterial3D
	assert(spin_mat != null and max_mat != null)
	var spin_base_glow: float = float((mod.get("_cap_base_glow") as Dictionary)[spin_cap])
	var spin_hover_glow: float = float((mod.get("_cap_hover_glow") as Dictionary)[spin_cap])
	var max_base_glow: float = float((mod.get("_cap_base_glow") as Dictionary)[max_cap])
	var max_hover_glow: float = float((mod.get("_cap_hover_glow") as Dictionary)[max_cap])

	assert(auto_sub != null and auto_sub.text == "OFF")
	mod.call("_toggle_auto_spin")
	assert(auto_sub.text == "● ON")
	mod.call("_toggle_auto_spin")
	assert(auto_sub.text == "OFF")

	# 3a) $0 余额：悬停/移出 SPIN 保持暗态 0.16，且点击仍保留音效与余额不足提示
	assert(int(gs.get("machine_credit")) == 0)
	assert(is_equal_approx(spin_mat.emission_energy_multiplier, 0.16), "$0 余额时 SPIN 常态应为暗态 0.16")
	assert(is_equal_approx(max_mat.emission_energy_multiplier, 0.16), "$0 余额时 MAX 常态应为暗态 0.16")
	mod.call("_set_hovered_cap", spin_cap)
	_finish_hover(mod)
	assert(is_equal_approx(spin_mat.emission_energy_multiplier, 0.16), "$0 余额悬停 SPIN 不得误亮，实际 %.3f" % spin_mat.emission_energy_multiplier)
	mod.call("_clear_hover")
	_finish_hover(mod)
	assert(is_equal_approx(spin_mat.emission_energy_multiplier, 0.16), "$0 余额移出 SPIN 应维持暗态 0.16")

	var low_credit_toasts: Array[String] = []
	var low_credit_sfx: Array[String] = []
	var toast_cb: Callable = func(msg: String, _kind: String) -> void:
		low_credit_toasts.append(msg)
	var low_sfx_cb: Callable = func(sname: String, _pitch: float) -> void:
		low_credit_sfx.append(sname)
	eb.toast_requested.connect(toast_cb)
	eb.sfx_requested.connect(low_sfx_cb)
	mod.call("_trigger_spin_from_button")
	eb.toast_requested.disconnect(toast_cb)
	eb.sfx_requested.disconnect(low_sfx_cb)
	assert(low_credit_sfx.has("slot_button_heavy"), "$0 点击 SPIN 应保留按键音效反馈")
	assert(not low_credit_toasts.is_empty(), "$0 点击 SPIN 应保留机台额度不足提示")
	assert(is_equal_approx(spin_mat.emission_energy_multiplier, 0.16), "$0 点击 SPIN 后应维持暗态 0.16")

	# 3b) 悬停在暗态 SPIN 上时余额增至 $10 -> 立即切为可用悬停高亮；余额不足 $25 时悬停/移出 MAX 保持暗态
	mod.call("_set_hovered_cap", spin_cap)
	_finish_hover(mod)
	assert(is_equal_approx(spin_mat.emission_energy_multiplier, 0.16))
	assert(bool(gs.call("insert_bill", 10)))
	assert(is_equal_approx(spin_mat.emission_energy_multiplier, spin_hover_glow), "悬停期间余额增至充足时 SPIN 应切为悬停高亮 %.2f，实际 %.3f" % [spin_hover_glow, spin_mat.emission_energy_multiplier])
	mod.call("_clear_hover")
	_finish_hover(mod)
	assert(is_equal_approx(spin_mat.emission_energy_multiplier, spin_base_glow), "移出可用 SPIN 后应回到常态发光 %.2f" % spin_base_glow)

	assert(is_equal_approx(max_mat.emission_energy_multiplier, 0.16), "$10 余额（<$25）时 MAX 应保持暗态 0.16")
	mod.call("_set_hovered_cap", max_cap)
	_finish_hover(mod)
	assert(is_equal_approx(max_mat.emission_energy_multiplier, 0.16), "$10 余额悬停 MAX 不得误亮，实际 %.3f" % max_mat.emission_energy_multiplier)
	mod.call("_clear_hover")
	_finish_hover(mod)
	assert(is_equal_approx(max_mat.emission_energy_multiplier, 0.16), "$10 余额移出 MAX 应维持暗态 0.16")

	# 3c) 悬停在暗态 MAX 上时余额增至 $30 -> 立即切为可用悬停高亮；随后余额降回 $10 -> 立即切回暗态且不残留高亮
	mod.call("_set_hovered_cap", max_cap)
	_finish_hover(mod)
	assert(is_equal_approx(max_mat.emission_energy_multiplier, 0.16))
	assert(bool(gs.call("insert_bill", 20)))
	assert(int(gs.get("machine_credit")) == 30)
	assert(is_equal_approx(max_mat.emission_energy_multiplier, max_hover_glow), "悬停期间余额增至 $30 时 MAX 应切为悬停高亮 %.2f，实际 %.3f" % [max_hover_glow, max_mat.emission_energy_multiplier])

	assert(bool(gs.call("spend_slot_bet", 20)))
	assert(int(gs.get("machine_credit")) == 10)
	assert(is_equal_approx(max_mat.emission_energy_multiplier, 0.16), "悬停期间余额降至 $10 时 MAX 应立即切回暗态 0.16，实际 %.3f" % max_mat.emission_energy_multiplier)
	mod.call("_clear_hover")
	_finish_hover(mod)
	assert(is_equal_approx(max_mat.emission_energy_multiplier, 0.16), "移出降额后的 MAX 应维持暗态 0.16")

	# 3d) 悬停在可用 SPIN 上时余额降至 $0 -> 立即切回暗态；恢复充足余额后 SPIN/MAX 均正常悬停高亮
	mod.call("_set_hovered_cap", spin_cap)
	_finish_hover(mod)
	assert(is_equal_approx(spin_mat.emission_energy_multiplier, spin_hover_glow))
	assert(bool(gs.call("spend_slot_bet", 10)))
	assert(int(gs.get("machine_credit")) == 0)
	assert(is_equal_approx(spin_mat.emission_energy_multiplier, 0.16), "悬停期间余额降至 $0 时 SPIN 应立即切回暗态 0.16，实际 %.3f" % spin_mat.emission_energy_multiplier)
	mod.call("_clear_hover")
	_finish_hover(mod)
	assert(is_equal_approx(spin_mat.emission_energy_multiplier, 0.16))

	assert(bool(gs.call("insert_bill", 50)))
	assert(is_equal_approx(spin_mat.emission_energy_multiplier, spin_base_glow))
	assert(is_equal_approx(max_mat.emission_energy_multiplier, max_base_glow))
	mod.call("_set_hovered_cap", max_cap)
	_finish_hover(mod)
	assert(is_equal_approx(max_mat.emission_energy_multiplier, max_hover_glow), "余额恢复 $50 后悬停 MAX 应正常高亮")
	mod.call("_set_hovered_cap", spin_cap)
	_finish_hover(mod)
	assert(is_equal_approx(max_mat.emission_energy_multiplier, max_base_glow), "切走悬停后可用 MAX 应回到常态发光")
	assert(is_equal_approx(spin_mat.emission_energy_multiplier, spin_hover_glow), "余额恢复 $50 后悬停 SPIN 应正常高亮")
	mod.call("_clear_hover")
	_finish_hover(mod)
	assert(is_equal_approx(spin_mat.emission_energy_multiplier, spin_base_glow))

	# 3e) 急停 SPIN / STOP 状态切换与悬停高亮仍正常
	assert(spin_lbl != null and spin_lbl.text == "SPIN")
	mod.set("_is_spinning", true)
	mod.set("_slam_stop_armed", true)
	mod.set("_slam_stop_triggered", false)
	mod.call("_refresh_button_states")
	assert(spin_lbl.text == "STOP", "可急停态下主按钮文案应切换为 STOP")
	mod.call("_set_hovered_cap", spin_cap)
	_finish_hover(mod)
	assert(is_equal_approx(spin_mat.emission_energy_multiplier, spin_hover_glow), "可急停 STOP 悬停应正常高亮")
	mod.call("_clear_hover")
	_finish_hover(mod)
	assert(is_equal_approx(spin_mat.emission_energy_multiplier, spin_base_glow))
	mod.set("_is_spinning", false)
	mod.set("_slam_stop_armed", false)
	mod.call("_refresh_button_states")
	assert(spin_lbl.text == "SPIN", "恢复常态后主按钮文案应复位为 SPIN")

	_free_node_tree(mod)
	gs.call("reset_game", 100)


func _test_staged_prewarm_and_teardown_isolation() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	assert(gs != null)
	gs.call("reset_game", 1200)
	assert(str(gs.get("active_game_mode")) == GameModeRegistry.MODE_PULL_TAB)

	var slot_cfg: GameModeConfig = GameModeRegistry.get_mode(GameModeRegistry.MODE_SLOT_MACHINE)
	var slot_scene: PackedScene = ResourceLoader.load(slot_cfg.machine_scene_path) as PackedScene
	assert(slot_scene != null)

	# 1) 分帧预热期间处于隐藏与输入隔离态，且不污染 pull_tab 的 GameState.slot_state
	var staged: StationModuleBase = slot_scene.instantiate() as StationModuleBase
	staged.set("defer_staged_build", true)
	staged.configure_mode(slot_cfg)
	staged.visible = false
	root.add_child(staged)
	assert(not bool(staged.call("is_build_complete")), "defer_staged_build 启用后 _ready 不应同步全量构建")

	var steps: int = 0
	while not bool(staged.call("is_build_complete")):
		staged.call("advance_build_step")
		steps += 1
		assert(steps <= 16, "分帧构建步数超出上限")
	assert(steps >= 5, "分帧构建应拆分为多步执行，实际 %d 步" % steps)
	assert(not staged.visible and not staged.is_mode_active, "预热完成后模块应保持隐藏休眠")
	assert((gs.get("slot_state") as Dictionary).is_empty(), "隐藏预热模块不得向当前 pull_tab 会话覆盖发布 slot_state")
	for area: Node in staged.find_children("*", "Area3D", true, false):
		assert(not (area as Area3D).input_ray_pickable, "隐藏预热模块的所有 Area3D 必须禁止拾取穿透")

	# 2) 隐藏期间发生 reset_game 与道具购买（含 2X->3X WILD 切换）均不泄露拾取态，激活后准确恢复
	gs.call("reset_game", 1200)
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_SLOT_WEIGHTED_LEVER)))
	assert(int(staged.get("_wild_print")) == 3, "隐藏预热态购入配重拉杆后应同步刷新为 3X WILD")
	for area: Node in staged.find_children("*", "Area3D", true, false):
		assert(not (area as Area3D).input_ray_pickable, "隐藏态刷新升级后 Area3D 仍须保持不可拾取")

	staged.activate_mode()
	assert(staged.visible and staged.is_mode_active)
	assert(int((gs.get("slot_state") as Dictionary).get("bet", 0)) == SlotMachineConfig.DEFAULT_BET)
	var spin_area: Area3D = staged.find_child("SpinBtnArea", true, false) as Area3D
	assert(spin_area != null and spin_area.input_ray_pickable, "激活后主控按钮区域必须恢复可拾取")

	_free_node_tree(staged)

	# 3) 中途未完成分帧即触发 finish_build_now()（模拟极速秒切）及未切入即退出释放均安全无错
	var quick: StationModuleBase = slot_scene.instantiate() as StationModuleBase
	quick.set("defer_staged_build", true)
	quick.configure_mode(slot_cfg)
	quick.visible = false
	root.add_child(quick)
	quick.call("advance_build_step")
	quick.call("advance_build_step")
	assert(not bool(quick.call("is_build_complete")))
	quick.call("finish_build_now")
	assert(bool(quick.call("is_build_complete")) and quick.call("get_rig_root") != null)
	_free_node_tree(quick)

	# 4) 未完成构建直接卸载释放零异常
	var aborted: StationModuleBase = slot_scene.instantiate() as StationModuleBase
	aborted.set("defer_staged_build", true)
	aborted.configure_mode(slot_cfg)
	aborted.visible = false
	root.add_child(aborted)
	aborted.call("advance_build_step")
	_free_node_tree(aborted)

	gs.call("reset_game", 100)


func _free_node_tree(node: Node) -> void:
	_detach_geometry_bases(node)
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.free()


func _measure_visual_aabb(root_node: Node3D) -> AABB:
	var bounds: AABB = AABB()
	var first: bool = true
	for child: Node in root_node.find_children("*", "VisualInstance3D", true, false):
		if child is MeshInstance3D:
			var mi: MeshInstance3D = child as MeshInstance3D
			if mi.mesh == null:
				continue
			var part: AABB = mi.global_transform * mi.mesh.get_aabb()
			bounds = part if first else bounds.merge(part)
			first = false
		elif child is MultiMeshInstance3D:
			var mmi: MultiMeshInstance3D = child as MultiMeshInstance3D
			if mmi.multimesh == null or mmi.multimesh.mesh == null:
				continue
			var base_aabb: AABB = mmi.multimesh.mesh.get_aabb()
			for i: int in range(mmi.multimesh.instance_count):
				var part: AABB = (mmi.global_transform * mmi.multimesh.get_instance_transform(i)) * base_aabb
				bounds = part if first else bounds.merge(part)
				first = false
	return bounds


func _measure_vertex_aabb(root_node: Node3D) -> AABB:
	var bounds: AABB = AABB()
	var first: bool = true
	for child: Node in root_node.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = child as MeshInstance3D
		if mi.mesh == null or not mi.visible:
			continue
		var xf: Transform3D = mi.global_transform
		for v: Vector3 in mi.mesh.get_faces():
			var wp: Vector3 = xf * v
			bounds = AABB(wp, Vector3.ZERO) if first else bounds.expand(wp)
			first = false
	return bounds


func _detach_geometry_bases(node: Node) -> void:
	if node is Label3D:
		(node as VisualInstance3D).set_base(RID())
	for child: Node in node.get_children():
		_detach_geometry_bases(child)


# Graphical runs animate travel and power. Headless runs finish synchronously.
func _finish_transitions(scene: Node) -> void:
	for tween: Tween in [scene.get_node("StationCamera").get("_fov_tween"), scene.get_node("StationCamera").get("_travel"), scene.get("_mode_switch_tween")]:
		if tween != null and tween.is_valid() and tween.is_running():
			tween.custom_step(2.0)
	assert(not bool(root.get_node("GameState").get("is_mode_switching")))
	assert(is_equal_approx(float(scene.get("_room_power_level")), 1.0))


func _finish_hover(module: Node) -> void:
	var fades: Dictionary = module.get("_cap_glow_tweens")
	for fade: Tween in fades.values():
		if fade != null and fade.is_valid() and fade.is_running():
			fade.custom_step(0.5)
