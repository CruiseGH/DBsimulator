extends SceneTree

## 隐藏测试模式（Ctrl + Shift + D）状态机、快捷键防误触与 HUD 调试面板单元测试
## Run with: godot --headless --path . --script res://scripts/core/test_hidden_test_mode.gd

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

	_test_game_state_debug_api()
	_test_hud_hidden_panel_and_shortcut()

	print("隐藏测试模式（状态接口、快捷键防误触与 HUD 调试面板）单元测试全部通过")
	quit(0)
	return true


func _make_key_event(
	keycode: Key,
	ctrl: bool = false,
	shift: bool = false,
	alt: bool = false,
	echo: bool = false,
	pressed: bool = true
) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = keycode
	ev.ctrl_pressed = ctrl
	ev.shift_pressed = shift
	ev.alt_pressed = alt
	ev.echo = echo
	ev.pressed = pressed
	return ev


func _test_game_state_debug_api() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	var eb: Node = root.get_node_or_null("EventBus")
	assert(gs != null and eb != null, "GameState / EventBus 自动加载节点应存在")

	gs.call("reset_game", 100)
	assert(not bool(gs.get("is_test_mode")), "默认启动应关闭隐藏测试模式")
	assert(int(gs.get("cash")) == 100)

	# 1) 开关信号校验
	var toggle_events: Array[bool] = []
	var on_toggle: Callable = func(enabled: bool) -> void:
		toggle_events.append(enabled)
	var test_mode_sig: Signal = Signal(eb, &"test_mode_changed")
	test_mode_sig.connect(on_toggle)

	assert(bool(gs.call("toggle_test_mode")) == true)
	assert(bool(gs.get("is_test_mode")))
	gs.call("set_test_mode", true)
	assert(toggle_events.size() == 1, "重复设置相同状态不应重复发射信号")
	assert(bool(gs.call("toggle_test_mode")) == false)
	assert(not bool(gs.get("is_test_mode")))
	assert(toggle_events == [true, false])
	test_mode_sig.disconnect(on_toggle)

	# 2) 大额现金注入（不污染累计投入/赢回统计）
	gs.call("debug_add_cash", 0)
	gs.call("debug_add_cash", -500)
	assert(int(gs.get("cash")) == 100, "非正数金额不应修改现金")
	gs.call("debug_add_cash", 1000)
	assert(int(gs.get("cash")) == 1100)
	gs.call("debug_add_cash", 10000)
	assert(int(gs.get("cash")) == 11100)
	assert(int(gs.get("total_spent")) == 0 and int(gs.get("total_won")) == 0, "测试加钱不应污染正常盈亏统计")

	# 3) 一键解锁全部项目执照（支持立即测试高消费项目）
	var total_modes: int = GameModeRegistry.get_all_modes().size()
	assert(total_modes >= 3)
	var unlocked_now: int = int(gs.call("debug_unlock_all_game_modes"))
	assert(unlocked_now == total_modes - 1, "应解锁除默认撕撕乐外的全部 %d 个项目" % (total_modes - 1))
	for cfg: GameModeConfig in GameModeRegistry.get_all_modes():
		assert(bool(gs.call("is_game_mode_unlocked", cfg.mode_id)), "项目 %s 应已解锁" % cfg.mode_id)
	assert(int(gs.call("debug_unlock_all_game_modes")) == 0, "重复解锁全部执照应幂等返回 0")

	# 4) 一键满级全部黑市道具与消耗品充能
	var upgraded_count: int = int(gs.call("debug_max_all_upgrades", 10))
	assert(upgraded_count == Catalog.get_all_items().size(), "应将全部 10 款黑市道具拉满或补足充能")
	for item: Catalog.ShopItemData in Catalog.get_all_items():
		if item.item_type == Catalog.TYPE_CONSUMABLE:
			assert(int(gs.call("get_upgrade_level", item.item_id)) >= 10, "消耗品 %s 充能应 >= 10" % item.item_id)
		else:
			assert(bool(gs.call("is_shop_item_maxed", item.item_id)), "道具 %s 应已满级" % item.item_id)
	var max_bowl: Dictionary = Catalog.get_pity_bowl_spec(Catalog.get_item(Catalog.ID_PITY_BOWL_UPGRADE).max_level)
	assert(int(gs.get("pity_tickets_required")) == int(max_bowl["tickets_required"]), "回收碗门槛应同步至满级配置")
	assert(int(gs.call("debug_max_all_upgrades", 10)) == 0, "全部满级且充能充足时再次调用应返回 0")

	# 消耗部分充能后再次调用应补足至 10
	gs.set("double_stamp_charges", 2)
	assert(int(gs.call("debug_max_all_upgrades", 10)) == 1)
	assert(int(gs.get("double_stamp_charges")) == 10)

	# 5) 清空现金与机台额度以测试破产判定
	assert(bool(gs.call("insert_bill", 100)), "应能正常投钞")
	assert(int(gs.get("machine_credit")) > 0)
	gs.call("debug_clear_cash", true)
	assert(int(gs.get("cash")) == 0 and int(gs.get("machine_credit")) == 0)
	assert(bool(gs.call("is_bankrupt")), "清空现金与机台额度且无票无奖时应触发破产状态")

	# 6) 恢复正常重开应退出测试模式并还原所有状态
	gs.call("set_test_mode", true)
	gs.call("reset_game", 100)
	assert(not bool(gs.get("is_test_mode")), "reset_game 应退出测试模式")
	assert(int(gs.get("cash")) == 100)
	assert((gs.get("unlocked_game_modes") as Array).size() == 1)
	assert(not bool(gs.call("has_upgrade", Catalog.ID_HIGH_BILL_MODULE)))
	assert(int(gs.get("double_stamp_charges")) == 0 and int(gs.get("near_miss_tape_charges")) == 0)


func _test_hud_hidden_panel_and_shortcut() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	assert(gs != null)
	gs.call("reset_game", 100)

	var hud_scene: PackedScene = ResourceLoader.load("res://scenes/ui/hud.tscn") as PackedScene
	assert(hud_scene != null, "HUD 场景加载失败")
	var hud: CanvasLayer = hud_scene.instantiate() as CanvasLayer
	assert(hud != null, "HUD 场景实例化失败")
	root.add_child(hud)

	var panel: PanelContainer = hud.find_child("HiddenTestModePanel", true, false) as PanelContainer
	assert(panel != null, "HUD 应包含 HiddenTestModePanel")
	assert(not panel.visible, "默认情况下隐藏测试面板必须不可见")

	# 误触按键不应开启测试模式
	hud.call("_input", _make_key_event(KEY_D, false, false, false))
	assert(not bool(gs.get("is_test_mode")) and not panel.visible, "单按 D 不应开启测试模式")
	hud.call("_input", _make_key_event(KEY_D, true, false, false))
	assert(not bool(gs.get("is_test_mode")) and not panel.visible, "Ctrl + D 不应开启测试模式")
	hud.call("_input", _make_key_event(KEY_D, false, true, false))
	assert(not bool(gs.get("is_test_mode")) and not panel.visible, "Shift + D 不应开启测试模式")
	hud.call("_input", _make_key_event(KEY_D, true, true, true))
	assert(not bool(gs.get("is_test_mode")) and not panel.visible, "Ctrl + Shift + Alt + D 不应开启测试模式")
	hud.call("_input", _make_key_event(KEY_D, true, true, false, true))
	assert(not bool(gs.get("is_test_mode")) and not panel.visible, "长按回声事件不应开启测试模式")

	# Ctrl + Shift + D 开启测试模式
	hud.call("_input", _make_key_event(KEY_D, true, true, false))
	assert(bool(gs.get("is_test_mode")) and panel.visible, "Ctrl + Shift + D 应开启隐藏测试模式面板")

	# 逐个验证面板按钮动作
	var btn_1k: Button = hud.find_child("TestAddCash1kButton", true, false) as Button
	var btn_10k: Button = hud.find_child("TestAddCash10kButton", true, false) as Button
	var btn_unlock: Button = hud.find_child("TestUnlockAllLicensesButton", true, false) as Button
	var btn_max: Button = hud.find_child("TestMaxUpgradesButton", true, false) as Button
	var btn_clear: Button = hud.find_child("TestClearCashButton", true, false) as Button
	var btn_hide: Button = hud.find_child("TestHideButton", true, false) as Button
	var btn_reset: Button = hud.find_child("TestResetNormalButton", true, false) as Button
	assert(
		btn_1k != null
		and btn_10k != null
		and btn_unlock != null
		and btn_max != null
		and btn_clear != null
		and btn_hide != null
		and btn_reset != null
	)

	btn_1k.pressed.emit()
	assert(int(gs.get("cash")) == 1100)
	btn_10k.pressed.emit()
	assert(int(gs.get("cash")) == 11100)

	btn_unlock.pressed.emit()
	assert(bool(gs.call("is_game_mode_unlocked", GameModeRegistry.MODE_SLOT_MACHINE)))
	assert(bool(gs.call("is_game_mode_unlocked", GameModeRegistry.MODE_TABLE_GAME)))
	assert("已解锁" in btn_unlock.text)

	btn_max.pressed.emit()
	assert(bool(gs.call("has_upgrade", Catalog.ID_HIGH_BILL_MODULE)))
	assert(int(gs.get("double_stamp_charges")) == 10)
	assert("已满级" in btn_max.text)

	# 关闭按钮仅隐藏面板，不清除已注入的测试资产
	btn_hide.pressed.emit()
	assert(not bool(gs.get("is_test_mode")) and not panel.visible)
	assert(int(gs.get("cash")) == 11100, "隐藏面板不应清空当前测试资产")

	# 再次 Ctrl + Shift + D 重新唤出，测试清空现金与恢复正常重开
	hud.call("_input", _make_key_event(KEY_D, true, true, false))
	assert(bool(gs.get("is_test_mode")) and panel.visible)

	btn_clear.pressed.emit()
	assert(int(gs.get("cash")) == 0 and bool(gs.call("is_bankrupt")))

	btn_reset.pressed.emit()
	assert(not bool(gs.get("is_test_mode")) and not panel.visible, "恢复正常重开后应自动隐藏测试面板")
	assert(int(gs.get("cash")) == 100)
	assert(not bool(gs.call("is_bankrupt")))

	root.remove_child(hud)
	hud.free()
