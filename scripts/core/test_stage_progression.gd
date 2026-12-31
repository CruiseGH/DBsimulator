extends SceneTree

## Block 7（修订版）阶段场租目标与分阶段成长池专项单元测试：
## 1. 数据驱动阶段配置（Stage 1~3 与 Stage 4+ 无尽阶梯公式）及动态扩展钩子校验
## 2. Stage 1 → 2 → 3 → 4 → 5（无尽阶梯）完整晋级、余额不足拦截与奖励发放校验
## 3. 老虎机 $5/$10/$25/$50/$100 档位、保底碗积分与 $25→$50→$100 动态解锁边界校验
## 4. HUD 左上角紧凑阶段场租卡、进度条与脉冲晋级按钮联动校验
## 5. reset_game() 全量复位校验
## Run with: godot --headless --path . --script res://scripts/core/test_stage_progression.gd

const Stages = preload("res://scripts/core/stage_progression.gd")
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

	_test_stage_configs_and_extensibility()
	_test_full_progression_and_insufficient_cash_guard()
	_test_slot_bet_tiers_pity_and_unlock_boundaries()
	_test_hud_stage_goal_card_and_reset()

	print("Block 7 阶段场租目标与分阶段成长池专项单元测试全部通过")
	quit(0)
	return true


func _test_stage_configs_and_extensibility() -> void:
	Stages.reset_custom_stages()

	var s1: Stages.StageTierConfig = Stages.get_stage_config(1)
	assert(s1.stage_index == 1 and s1.title == "街角试水")
	assert(s1.rent_cost == 150 and s1.reward_cash == 60 and s1.reward_double_stamps == 1)
	assert(s1.unlock_slot_max_bet == 0 and s1.recommended_mode_id == GameModeRegistry.MODE_PULL_TAB)
	assert(not s1.is_endless)

	var s2: Stages.StageTierConfig = Stages.get_stage_config(2)
	assert(s2.stage_index == 2 and s2.title == "霓虹熟客")
	assert(s2.rent_cost == 600 and s2.reward_cash == 150 and s2.reward_double_stamps == 1)
	assert(s2.unlock_slot_max_bet == 50 and s2.recommended_mode_id == GameModeRegistry.MODE_SLOT_MACHINE)
	assert(not s2.is_endless)

	var s3: Stages.StageTierConfig = Stages.get_stage_config(3)
	assert(s3.stage_index == 3 and s3.title == "金库大鳄")
	assert(s3.rent_cost == 1800 and s3.reward_cash == 350 and s3.reward_double_stamps == 2)
	assert(s3.unlock_slot_max_bet == 100 and s3.unlock_blackjack_max_bet == 250 and s3.recommended_mode_id == GameModeRegistry.MODE_SLOT_MACHINE)
	assert(not s3.is_endless)

	var s4: Stages.StageTierConfig = Stages.get_stage_config(4)
	assert(s4.stage_index == 4 and s4.title == "黑市庄家")
	assert(s4.rent_cost == 4000 and s4.reward_cash == 800 and s4.reward_double_stamps == 2)
	assert(s4.unlock_blackjack_max_bet == 500 and s4.recommended_mode_id == GameModeRegistry.MODE_TABLE_GAME)
	assert(not s4.is_endless)

	var s5: Stages.StageTierConfig = Stages.get_stage_config(5)
	var s6: Stages.StageTierConfig = Stages.get_stage_config(6)
	var s7: Stages.StageTierConfig = Stages.get_stage_config(7)
	assert(s5.is_endless and s6.is_endless and s7.is_endless)
	assert(s5.rent_cost == 6500 and s6.rent_cost == 9000 and s7.rent_cost > s6.rent_cost)
	assert(s5.reward_cash == 600 and s6.reward_cash > s5.reward_cash and s6.reward_cash < s6.rent_cost)
	assert(s5.reward_double_stamps >= 2 and s6.reward_double_stamps >= 2)
	assert(not s5.recommended_mode_id.is_empty())

	# 校验动态注册/覆盖阶段配置扩展钩子
	var custom_s5: Stages.StageTierConfig = Stages.StageTierConfig.new(
		5,
		"自定义阶梯",
		5500,
		900,
		2,
		0,
		GameModeRegistry.MODE_TABLE_GAME,
		"自定义扩展阶段",
		false
	)
	Stages.register_stage_config(custom_s5)
	var fetched_custom: Stages.StageTierConfig = Stages.get_stage_config(5)
	assert(fetched_custom.recommended_mode_id == GameModeRegistry.MODE_TABLE_GAME and fetched_custom.rent_cost == 5500)
	Stages.reset_custom_stages()
	assert(Stages.get_stage_config(5).is_endless and Stages.get_stage_config(5).rent_cost == 6500)


func _test_full_progression_and_insufficient_cash_guard() -> void:
	var gs: Node = root.get_node("GameState")
	var eb: EventBusScript = root.get_node("EventBus") as EventBusScript
	gs.call("reset_game", 100)

	var progressed_events: Array[Array] = []
	var on_progressed: Callable = func(new_stage: int, unlock_summary: String) -> void:
		progressed_events.append([new_stage, unlock_summary])
	eb.stage_progressed.connect(on_progressed)

	# 初始状态检查
	assert(int(gs.get("current_stage")) == 1)
	assert(int(gs.get("stages_cleared")) == 0)
	assert(int(gs.get("max_unlocked_slot_bet")) == 25)
	assert(not bool(gs.call("can_pay_stage_rent")))
	assert(not bool(gs.call("pay_stage_rent")), "余额不足 $150 时必须拦截上缴")
	assert(int(gs.get("cash")) == 100 and int(gs.get("current_stage")) == 1 and progressed_events.is_empty())

	# 差 $1 仍拦截（不删档、不破产）
	gs.call("add_cash", 49)
	assert(int(gs.get("cash")) == 149)
	assert(not bool(gs.call("can_pay_stage_rent")))
	assert(not bool(gs.call("pay_stage_rent")))
	assert(not bool(gs.call("is_bankrupt")))

	# Stage 1 -> 2（上缴 $150 -> 回馈 $60 + 双倍印章 +1，老虎机上限仍为 $25）
	gs.call("add_cash", 1)
	assert(bool(gs.call("can_pay_stage_rent")))
	assert(bool(gs.call("pay_stage_rent")))
	assert(int(gs.get("current_stage")) == 2)
	assert(int(gs.get("stages_cleared")) == 1)
	assert(int(gs.get("cash")) == 60, "Stage 1 晋级后余额应为 $60，实际 %d" % int(gs.get("cash")))
	assert(int(gs.get("double_stamp_charges")) == 1)
	assert(int(gs.get("max_unlocked_slot_bet")) == 25)
	assert(progressed_events.size() == 1 and int(progressed_events[0][0]) == 2)

	# Stage 2 余额不足拦截（$599 < $600）
	gs.call("add_cash", 539)
	assert(int(gs.get("cash")) == 599 and not bool(gs.call("can_pay_stage_rent")))
	assert(not bool(gs.call("pay_stage_rent")))
	assert(int(gs.get("current_stage")) == 2)

	# Stage 2 -> 3（上缴 $600 -> 回馈 $150 + 印章 +1，解锁老虎机 $50 高注）
	gs.call("add_cash", 1)
	assert(bool(gs.call("pay_stage_rent")))
	assert(int(gs.get("current_stage")) == 3)
	assert(int(gs.get("stages_cleared")) == 2)
	assert(int(gs.get("cash")) == 150)
	assert(int(gs.get("double_stamp_charges")) == 2)
	assert(int(gs.get("max_unlocked_slot_bet")) == 50)
	assert(progressed_events.size() == 2 and int(progressed_events[1][0]) == 3)

	# Stage 3 余额不足拦截（$1799 < $1800）
	gs.call("add_cash", 1649)
	assert(int(gs.get("cash")) == 1799 and not bool(gs.call("pay_stage_rent")))

	# Stage 3 -> 4（上缴 $1800 -> 回馈 $350 + 印章 +2，解锁老虎机 $100 & 21 点 $250）
	gs.call("add_cash", 1)
	assert(bool(gs.call("pay_stage_rent")))
	assert(int(gs.get("current_stage")) == 4)
	assert(int(gs.get("stages_cleared")) == 3)
	assert(int(gs.get("cash")) == 350)
	assert(int(gs.get("double_stamp_charges")) == 4)
	assert(int(gs.get("max_unlocked_slot_bet")) == 100)
	assert(int(gs.get("max_unlocked_blackjack_bet")) == 250)
	assert(progressed_events.size() == 3 and int(progressed_events[2][0]) == 4)

	# Stage 4 -> 5（黑市庄家：上缴 $4,000 -> 回馈 $800 + 印章 +2，解锁 21 点 $500）
	var s4_cfg: Stages.StageTierConfig = gs.call("get_current_stage_config") as Stages.StageTierConfig
	assert(not s4_cfg.is_endless and s4_cfg.rent_cost == 4000)
	gs.call("add_cash", 3649)
	assert(int(gs.get("cash")) == 3999 and not bool(gs.call("pay_stage_rent")))
	gs.call("add_cash", 1)
	assert(bool(gs.call("pay_stage_rent")))
	assert(int(gs.get("current_stage")) == 5)
	assert(int(gs.get("stages_cleared")) == 4)
	assert(int(gs.get("cash")) == 800)
	assert(int(gs.get("double_stamp_charges")) == 6)
	assert(int(gs.get("max_unlocked_slot_bet")) == 100)
	assert(int(gs.get("max_unlocked_blackjack_bet")) == 500)
	assert(progressed_events.size() == 4 and int(progressed_events[3][0]) == 5)

	# Stage 5 -> 6（无尽阶梯 1：上缴 $6,500 -> 回馈 $600 + 印章 +2）
	var s5_cfg: Stages.StageTierConfig = gs.call("get_current_stage_config") as Stages.StageTierConfig
	assert(s5_cfg.is_endless and s5_cfg.rent_cost == 6500)
	gs.call("add_cash", 5700)
	assert(bool(gs.call("pay_stage_rent")))
	assert(int(gs.get("current_stage")) == 6)
	assert(int(gs.get("stages_cleared")) == 5)
	assert(int(gs.get("cash")) == 600)
	assert(int(gs.get("double_stamp_charges")) == 8)
	assert(progressed_events.size() == 5 and int(progressed_events[4][0]) == 6)

	eb.stage_progressed.disconnect(on_progressed)
	gs.call("reset_game", 100)


func _test_slot_bet_tiers_pity_and_unlock_boundaries() -> void:
	# 1) 静态档位与保底碗积分映射校验
	assert(SlotMachineConfig.BET_TIERS == [5, 10, 25, 50, 100], "BET_TIERS 应为 [5, 10, 25, 50, 100]")
	assert(SlotMachineConfig.get_pity_points_for_bet(5) == 1)
	assert(SlotMachineConfig.get_pity_points_for_bet(10) == 2)
	assert(SlotMachineConfig.get_pity_points_for_bet(25) == 4)
	assert(SlotMachineConfig.get_pity_points_for_bet(50) == 8)
	assert(SlotMachineConfig.get_pity_points_for_bet(100) == 15)

	var gs: Node = root.get_node("GameState")
	gs.call("reset_game", 5000)
	assert(bool(gs.call("unlock_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))
	assert(bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))

	var slot_scene: PackedScene = ResourceLoader.load("res://scenes/slot_machine.tscn") as PackedScene
	var mod: Node3D = slot_scene.instantiate() as Node3D
	root.add_child(mod)
	var eng: SlotMachineEngine = mod.call("get_engine") as SlotMachineEngine

	# Stage 1：最高 $25
	assert(int(mod.call("get_max_unlocked_bet")) == 25)
	assert(str(mod.call("get_max_bet_button_text")) == "MAX $25")
	assert(int(mod.call("get_selected_bet")) == 5)
	mod.call("_cycle_bet")
	assert(int(mod.call("get_selected_bet")) == 10)
	mod.call("_cycle_bet")
	assert(int(mod.call("get_selected_bet")) == 25)
	mod.call("_cycle_bet")
	assert(int(mod.call("get_selected_bet")) == 5, "Stage 1 切注循环应在 $25 后折返至 $5")
	mod.call("select_bet", 50)
	assert(int(mod.call("get_selected_bet")) == 5, "Stage 1 不得选择未解锁的 $50 档")
	mod.call("select_bet", 100)
	assert(int(mod.call("get_selected_bet")) == 5, "Stage 1 不得选择未解锁的 $100 档")
	mod.call("_on_bet_max_pressed")
	assert(int(mod.call("get_selected_bet")) == 25, "Stage 1 按 MAX 应选中 $25")

	# 晋级 Stage 2：仍为 $25 上限
	assert(bool(gs.call("pay_stage_rent")))
	assert(int(gs.get("current_stage")) == 2 and int(gs.get("max_unlocked_slot_bet")) == 25)
	assert(str(mod.call("get_max_bet_button_text")) == "MAX $25")
	mod.call("select_bet", 50)
	assert(int(mod.call("get_selected_bet")) == 25, "Stage 2 仍不得选择未解锁的 $50 档")

	# 晋级 Stage 3：解锁 $50 高注档，MAX 文案自动刷新为 MAX $50
	assert(bool(gs.call("pay_stage_rent")))
	assert(int(gs.get("current_stage")) == 3 and int(gs.get("max_unlocked_slot_bet")) == 50)
	assert(int(mod.call("get_max_unlocked_bet")) == 50)
	assert(str(mod.call("get_max_bet_button_text")) == "MAX $50")
	mod.call("select_bet", 5)
	mod.call("_cycle_bet") # 10
	mod.call("_cycle_bet") # 25
	mod.call("_cycle_bet") # 50
	assert(int(mod.call("get_selected_bet")) == 50, "Stage 3 切注循环应包含 $50")
	mod.call("_cycle_bet") # 5
	assert(int(mod.call("get_selected_bet")) == 5, "Stage 3 切注循环应在 $50 后折返至 $5")
	mod.call("select_bet", 100)
	assert(int(mod.call("get_selected_bet")) == 5, "Stage 3 不得选择未解锁的 $100 档")
	mod.call("_on_bet_max_pressed")
	assert(int(mod.call("get_selected_bet")) == 50, "Stage 3 按 MAX 应选中 $50")

	# 验证 $50 未中奖扣费与保底碗 +8 点
	assert(bool(gs.call("insert_bill", 100)))
	eng.set_magnetic_brake_roll_override(0.99)
	eng.set_forced_stops([2, 3, 1]) # 确定无奖无听牌
	var trash_before_50: int = int(gs.get("trash_count"))
	var res50: SlotSpinResult = mod.call("spin_immediate") as SlotSpinResult
	assert(res50 != null and res50.bet_amount == 50 and res50.total_payout == 0)
	assert(int(gs.get("trash_count")) == trash_before_50 + 8, "$50 未中奖应累 +8 保底积分")

	# 晋级 Stage 4：解锁 $100 尊享高注档，MAX 文案自动刷新为 MAX $100
	assert(bool(gs.call("pay_stage_rent")))
	assert(int(gs.get("current_stage")) == 4 and int(gs.get("max_unlocked_slot_bet")) == 100)
	assert(int(mod.call("get_max_unlocked_bet")) == 100)
	assert(str(mod.call("get_max_bet_button_text")) == "MAX $100")
	mod.call("select_bet", 50)
	mod.call("_cycle_bet") # 100
	assert(int(mod.call("get_selected_bet")) == 100, "Stage 4 切注循环应包含 $100")
	mod.call("_cycle_bet") # 5
	assert(int(mod.call("get_selected_bet")) == 5)
	mod.call("_on_bet_max_pressed")
	assert(int(mod.call("get_selected_bet")) == 100, "Stage 4 按 MAX 应选中 $100")

	# 验证 $100 未中奖扣费与保底碗 +15 点
	assert(bool(gs.call("insert_bill", 100)))
	eng.set_forced_stops([2, 3, 1])
	var trash_before_100: int = int(gs.get("trash_count"))
	var res100: SlotSpinResult = mod.call("spin_immediate") as SlotSpinResult
	assert(res100 != null and res100.bet_amount == 100 and res100.total_payout == 0)
	assert(int(gs.get("trash_count")) == trash_before_100 + 15, "$100 未中奖应累 +15 保底积分")

	# reset_game() 复位：老虎机注额与 MAX 按钮文案必须全部回到 $5 / MAX $25
	gs.call("reset_game", 100)
	assert(int(gs.get("current_stage")) == 1)
	assert(int(gs.get("stages_cleared")) == 0)
	assert(int(gs.get("max_unlocked_slot_bet")) == 25)
	assert(int(mod.call("get_selected_bet")) == 5)
	assert(str(mod.call("get_max_bet_button_text")) == "MAX $25")

	_free_node_tree(mod)


func _test_hud_stage_goal_card_and_reset() -> void:
	var gs: Node = root.get_node("GameState")
	var eb: EventBusScript = root.get_node("EventBus") as EventBusScript
	gs.call("reset_game", 100)

	var hud_script: GDScript = ResourceLoader.load("res://scripts/ui/hud.gd") as GDScript
	assert(hud_script != null)
	var hud: CanvasLayer = hud_script.new() as CanvasLayer
	root.add_child(hud)

	assert(hud.get_node_or_null("StationNavigation") == null, "本块不应新增全局导航 HUD")
	var stage_card: PanelContainer = hud.find_child("StageGoalCard", true, false) as PanelContainer
	var progress_bar: ProgressBar = hud.find_child("StageRentProgressBar", true, false) as ProgressBar
	var pay_btn: Button = hud.find_child("StagePayRentButton", true, false) as Button
	assert(stage_card != null and stage_card.visible, "左上角应展示紧凑阶段场租卡 StageGoalCard")
	assert(progress_bar != null and is_equal_approx(progress_bar.value, 100.0) and is_equal_approx(progress_bar.max_value, 150.0))
	assert(pay_btn != null and not pay_btn.visible, "现金未达 $150 时晋级按钮必须隐藏")

	# 现金达到 $150 时晋级按钮亮起，并验证脉冲动画更新无异常
	gs.call("add_cash", 50)
	assert(is_equal_approx(progress_bar.value, 150.0))
	assert(pay_btn.visible and pay_btn.text == "上缴 $150 晋级")
	hud._process(0.1)

	# 点击晋级按钮：结算晋级、播放庆祝 Toast 与音效、卡片刷新为阶段 2
	var toasts: Array[Array] = []
	var sfx_list: Array[String] = []
	var toast_cb: Callable = func(msg: String, style: String) -> void:
		toasts.append([msg, style])
	var sfx_cb: Callable = func(sname: String, _pitch: float) -> void:
		sfx_list.append(sname)
	eb.toast_requested.connect(toast_cb)
	eb.sfx_requested.connect(sfx_cb)

	pay_btn.pressed.emit()

	eb.toast_requested.disconnect(toast_cb)
	eb.sfx_requested.disconnect(sfx_cb)

	assert(int(gs.get("current_stage")) == 2 and int(gs.get("stages_cleared")) == 1)
	assert(int(gs.get("cash")) == 60 and int(gs.get("double_stamp_charges")) == 1)
	assert(sfx_list.has("cash_register") and sfx_list.has("win_big"), "点击晋级按钮应触发庆祝音效")
	var has_jackpot_toast: bool = false
	for item: Array in toasts:
		if str(item[1]) == "jackpot" and "阶段 2" in str(item[0]):
			has_jackpot_toast = true
			break
	assert(has_jackpot_toast, "点击晋级按钮应触发阶段晋级庆祝 Toast")
	assert(is_equal_approx(progress_bar.max_value, 600.0) and is_equal_approx(progress_bar.value, 60.0))
	assert(not pay_btn.visible, "晋级后余额 $60 < $600，按钮应自动隐藏")

	# 验证 HUD 在 reset_game() 后完整复位回阶段 1
	gs.call("reset_game", 100)
	assert(is_equal_approx(progress_bar.max_value, 150.0) and is_equal_approx(progress_bar.value, 100.0))
	assert(not pay_btn.visible)

	_free_node_tree(hud)


func _free_node_tree(node: Node) -> void:
	_detach_geometry_bases(node)
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.free()


func _detach_geometry_bases(node: Node) -> void:
	if node is Label3D:
		(node as VisualInstance3D).set_base(RID())
	for child: Node in node.get_children():
		_detach_geometry_bases(child)
