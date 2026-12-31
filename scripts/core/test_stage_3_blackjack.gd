extends SceneTree

## Step 3「黑市 21 点（执照 #03 黑市筹码桌）」全栈专项单元测试：
## 1. 6 副 312 张牌靴严格守恒（正常发牌 / 磁控发牌靴择优放回 / 袖口藏牌器爆牌偷换 / Hi-Lo 真数与高牌占比）
## 2. 21 点核心规则（软硬点 / 3:2 与赌王金筹 2:1 / 庄家软 17 停牌 / 分牌及禁 Natural BJ / 普通加倍 vs 金筹 DAS / 平局不耗双倍印章）
## 3. 结算分流（<$50 自动回额度 / >=$50 筹码凭证进 CashoutTray）与全馆连携（连输保险单 + 双倍印章 + VIP 12% + 翻倍骰 + 保底碗）
## 4. 5 款黑市 21 点道具在 VaultShop 双层作用域展示、购买、Lv2 升级、充能消耗与 3D 模型挂载校验
## 5. Stage 3 ($250) / Stage 4 ($4,000 -> $500) 与无尽阶梯成长边界
## 6. 主场景 main.tscn 三项目往返热切换、切入保持中槽、机柜尺寸对齐、灯光预算守卫与 reset_game() 干净复位
## Run with: godot --headless --path . --script res://scripts/core/test_stage_3_blackjack.gd

const Catalog = preload("res://scripts/core/shop_catalog.gd")
const Stages = preload("res://scripts/core/stage_progression.gd")
const CabinetBuilder = preload("res://scripts/blackjack/blackjack_cabinet_builder.gd")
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

	_test_shoe_conservation_and_hi_lo()
	_test_blackjack_rules_and_engine()
	_test_payout_routing_and_global_synergies()
	_test_vault_shop_5_blackjack_props()
	_test_stage_3_4_unlocks_and_bet_tiers()
	_test_main_scene_hot_switch_lights_and_reset()

	print("Step 3 黑市 21 点（牌靴守恒、核心规则、筹码结算连携、5 款道具、阶段解锁与主场景集成）单元测试全部通过")
	quit(0)
	return true


func _card_signature_counts(cards: Array) -> Dictionary:
	var counts: Dictionary = {}
	for item: Variant in cards:
		var d: Dictionary = item as Dictionary
		var key: String = "%d_%d" % [int(d["rank"]), int(d["suit"])]
		counts[key] = int(counts.get(key, 0)) + 1
	return counts


func _assert_exact_6_deck_multiset(cards: Array, label: String) -> void:
	assert(cards.size() == BlackjackConfig.SHOE_CAPACITY, "%s 总张数应严格为 312，实际 %d" % [label, cards.size()])
	var counts: Dictionary = _card_signature_counts(cards)
	assert(counts.size() == 52, "%s 应包含全部 52 种花色点数" % label)
	for k: Variant in counts.keys():
		assert(int(counts[k]) == BlackjackConfig.DECK_COUNT, "%s 牌 %s 数量应为 6，实际 %d" % [label, str(k), int(counts[k])])


func _test_shoe_conservation_and_hi_lo() -> void:
	# 1) 完整 6 副牌靴抽空守恒 + Hi-Lo 归零 + 切牌线触发校验
	var shoe: BlackjackShoe = BlackjackShoe.new(null, 20260301)
	assert(shoe.get_remaining_count() == 312)
	assert(shoe.get_dealt_count() == 0)
	assert(shoe.get_running_count() == 0 and shoe.get_true_count() == 0)
	assert(shoe.get_high_card_percent() == 38, "满靴 120/312 高牌占比应四舍五入为 38%%，实际 %d%%" % shoe.get_high_card_percent())
	assert(not shoe.needs_reshuffle())

	var dealt_all: Array[Dictionary] = []
	for i: int in range(312):
		dealt_all.append(shoe.draw_card())
		if shoe.get_remaining_count() <= BlackjackConfig.CUT_CARD_REMAINING:
			assert(shoe.needs_reshuffle(), "剩余 <= 62 张必须触发切牌线")
	_assert_exact_6_deck_multiset(dealt_all, "正常抽空整靴")
	assert(shoe.get_remaining_count() == 0 and shoe.get_dealt_count() == 312)
	assert(shoe.get_running_count() == 0, "整靴发完后 Hi-Lo running_count 必须归零")

	# 2) Hi-Lo 真数与高牌占比准确性（连续发出 10 张 2..6 低牌 -> running_count = +10）
	shoe.reset_and_shuffle()
	var low_10: Array[Dictionary] = []
	for k: int in range(10):
		low_10.append({"rank": 2 + (k % 5), "suit": k % 4})
	assert(shoe.arrange_top_cards_conserving(low_10))
	for _k: int in range(10):
		shoe.draw_card()
	assert(shoe.get_running_count() == 10, "发出 10 张低牌后 running_count 应为 +10")
	# 剩 302 张 ≈ 5.8077 副 -> round(10 / 5.8077) = 2；高牌 120 / 302 ≈ 39.7% -> 40%
	assert(shoe.get_true_count() == 2, "真数应为 +2，实际 %d" % shoe.get_true_count())
	assert(shoe.get_high_card_percent() == 40, "高牌占比应为 40%%，实际 %d%%" % shoe.get_high_card_percent())

	# 3) 磁控发牌靴择优抽牌 + 放回严格 312 张守恒
	shoe.reset_and_shuffle()
	# 手牌 12 点（10 + 2），靴顶第 1 张 K（会爆 22），第 2 张 9（恰好 21！）-> 应择优发 9 并把 K 放回靴内
	assert(shoe.arrange_top_cards_conserving([
		{"rank": 13, "suit": 0},
		{"rank": 9, "suit": 1},
	]))
	var mag_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	mag_rng.seed = 99
	var hand_12: Array[Dictionary] = [{"rank": 10, "suit": 0}, {"rank": 2, "suit": 1}]
	var mag_res: Dictionary = shoe.draw_magnetic_card(hand_12, mag_rng)
	assert(bool(mag_res["triggered"]), "第 2 张 9 严格优于第 1 张 K，应标记 triggered = true")
	assert(int((mag_res["card"] as Dictionary)["rank"]) == 9, "磁控应改发 9 凑成 21 点")
	assert(shoe.get_remaining_count() == 311 and shoe.get_dealt_count() == 1)
	var combined_after_mag: Array[Dictionary] = shoe.get_remaining_cards_snapshot()
	combined_after_mag.append(mag_res["card"] as Dictionary)
	_assert_exact_6_deck_multiset(combined_after_mag, "磁控择优放回后")

	# 若第 1 张本就更优，则 triggered 必须为 false
	assert(shoe.arrange_top_cards_conserving([
		{"rank": 8, "suit": 2},
		{"rank": 13, "suit": 3},
	]))
	var mag_no_trig: Dictionary = shoe.draw_magnetic_card(hand_12, mag_rng)
	assert(not bool(mag_no_trig["triggered"]), "第 1 张 8 已优于第 2 张 K，不应误报 triggered")
	assert(int((mag_no_trig["card"] as Dictionary)["rank"]) == 8)

	# 4) 袖口藏牌器爆牌偷换 + 塞回爆牌严格 312 张守恒与 Hi-Lo 同步修正
	shoe.reset_and_shuffle()
	# 先发 2 张手牌 15 点（10 + 5）和一张爆牌 K（10 点 -> 25 爆牌）
	assert(shoe.arrange_top_cards_conserving([
		{"rank": 10, "suit": 0},
		{"rank": 5, "suit": 0},
		{"rank": 13, "suit": 1},
	]))
	var h0: Dictionary = shoe.draw_card()
	var h1: Dictionary = shoe.draw_card()
	var bust_k: Dictionary = shoe.draw_card()
	var swap_res: Dictionary = shoe.swap_bust_card([h0, h1], bust_k)
	assert(bool(swap_res["ok"]) and bool(swap_res["rescued"]), "袖口藏牌器应从剩余靴中找到 6 点救成 21 点")
	var rescued_card: Dictionary = swap_res["new_card"] as Dictionary
	assert(int(rescued_card["rank"]) == 6, "15 点最佳救命牌应为 6（凑成 21），实际 rank=%d" % int(rescued_card["rank"]))
	assert(shoe.get_remaining_count() == 309 and shoe.get_dealt_count() == 3, "偷换 1 进 1 出后余量与已发数守恒")
	var all_after_swap: Array[Dictionary] = shoe.get_remaining_cards_snapshot()
	all_after_swap.append(h0)
	all_after_swap.append(h1)
	all_after_swap.append(rescued_card)
	_assert_exact_6_deck_multiset(all_after_swap, "袖口藏牌偷换后")
	# 核对 Hi-Lo：已发 10(-1), 5(+1), 6(+1) => running_count 必须严格等于 +1
	assert(shoe.get_running_count() == 1, "偷换后 Hi-Lo running_count 应同步修正为 +1，实际 %d" % shoe.get_running_count())


func _test_blackjack_rules_and_engine() -> void:
	# 1) 软硬 A 切换校验
	var h: BlackjackHand = BlackjackHand.new(25)
	h.add_card({"rank": 1, "suit": 0})
	h.add_card({"rank": 6, "suit": 1})
	assert(h.get_total() == 17 and h.is_soft(), "A + 6 应为软 17")
	h.add_card({"rank": 8, "suit": 2})
	assert(h.get_total() == 15 and not h.is_soft(), "A + 6 + 8 应转为硬 15")
	h.add_card({"rank": 1, "suit": 3})
	assert(h.get_total() == 16 and not h.is_soft(), "再加 A 应为硬 16")

	# 2) Natural Blackjack：普通 3:2 ($25 -> 净赢 $38，总返 $63) vs 赌王金筹 2:1 ($25 -> 净赢 $50，总返 $75)
	var eng: BlackjackEngine = BlackjackEngine.new(42)
	assert(eng.shoe.arrange_top_cards_conserving([
		{"rank": 1, "suit": 0},  # 闲 1: A
		{"rank": 9, "suit": 1},  # 庄 1: 9
		{"rank": 13, "suit": 2}, # 闲 2: K -> Natural BJ
		{"rank": 8, "suit": 3},  # 庄 2: 8
	]))
	var r_bj32: Dictionary = eng.start_round(25, {"has_golden_chip": false})
	assert(bool(r_bj32["ok"]) and bool(r_bj32["immediate_settle"]) and bool(r_bj32["player_blackjack"]))
	var res32: BlackjackRoundResult = r_bj32["result"] as BlackjackRoundResult
	assert(res32.base_payout == 63 and res32.get_base_net_profit() == 38, "3:2 $25 BJ 应返 $63，实际 $%d" % res32.base_payout)
	assert(not res32.golden_chip_applied)

	eng.reset_engine()
	assert(eng.shoe.arrange_top_cards_conserving([
		{"rank": 1, "suit": 0},
		{"rank": 9, "suit": 1},
		{"rank": 12, "suit": 2},
		{"rank": 7, "suit": 3},
	]))
	var r_bj21: Dictionary = eng.start_round(25, {"has_golden_chip": true})
	var res21: BlackjackRoundResult = r_bj21["result"] as BlackjackRoundResult
	assert(res21.base_payout == 75 and res21.get_base_net_profit() == 50, "赌王金筹 2:1 $25 BJ 应返 $75，实际 $%d" % res21.base_payout)
	assert(res21.golden_chip_applied)

	# 2b) 切牌线（剩 <= 62 张）开局前自动洗新靴校验
	eng.reset_engine()
	for _burn: int in range(BlackjackConfig.SHOE_CAPACITY - BlackjackConfig.CUT_CARD_REMAINING):
		eng.shoe.draw_card()
	assert(eng.shoe.needs_reshuffle() and eng.shoe.get_remaining_count() == BlackjackConfig.CUT_CARD_REMAINING)
	var r_cut: Dictionary = eng.start_round(25, {})
	assert(bool(r_cut["ok"]) and bool(r_cut["reshuffled"]), "剩余 <= 62 张开局前应自动洗新靴")
	assert(eng.shoe.get_remaining_count() == BlackjackConfig.SHOE_CAPACITY - 4)

	# 3) 庄家软 17 停牌（S17）：庄家 A+6 = 软 17 绝不再补牌！
	eng.reset_engine()
	assert(eng.shoe.arrange_top_cards_conserving([
		{"rank": 10, "suit": 0}, # 闲 1: 10
		{"rank": 1, "suit": 1},  # 庄 1: A
		{"rank": 8, "suit": 2},  # 闲 2: 8 -> 18
		{"rank": 6, "suit": 3},  # 庄 2: 6 -> 软 17
		{"rank": 4, "suit": 0},  # 若错误补牌会成 21，S17 下不得发出
	]))
	var r_s17: Dictionary = eng.start_round(50, {})
	assert(not bool(r_s17["immediate_settle"]) and eng.phase == BlackjackEngine.Phase.PLAYER_TURN)
	assert(bool(eng.stand()["ok"]))
	var res_s17: BlackjackRoundResult = eng.resolve_dealer_and_settle()
	assert(res_s17.dealer_hand.cards.size() == 2 and res_s17.dealer_hand.get_total() == 17, "庄家软 17 必须停牌不得补牌")
	assert(res_s17.player_hands[0].outcome == BlackjackHand.OUTCOME_WIN and res_s17.base_payout == 100)

	# 4) 分牌（10 点对子 K + Q）+ 分牌后 21 点按 1:1 计（非 Natural BJ）+ 普通禁止 DAS vs 赌王金筹解锁 DAS
	eng.reset_engine()
	assert(eng.shoe.arrange_top_cards_conserving([
		{"rank": 13, "suit": 0}, # 闲 1: K
		{"rank": 10, "suit": 1}, # 庄 1: 10
		{"rank": 12, "suit": 2}, # 闲 2: Q (10 点对子可分)
		{"rank": 8, "suit": 3},  # 庄 2: 8 -> 18
		{"rank": 1, "suit": 1},  # 左手补 A -> 21 (分牌手，按 1:1 计，自动停牌)
		{"rank": 6, "suit": 2},  # 右手补 6 -> 16
		{"rank": 4, "suit": 3},  # 右手加倍补 4 -> 20
	]))
	assert(bool(eng.start_round(50, {"has_golden_chip": false})["ok"]))
	assert(eng.can_split(50))
	assert(bool(eng.split(50)["ok"]))
	assert(eng.player_hands.size() == 2)
	assert(eng.player_hands[0].is_split_hand and not eng.player_hands[0].is_natural_blackjack(), "分牌后 21 点不得计为 Natural BJ")
	assert(eng.active_hand_index == 1, "左手分牌即 21 点应自动推进到右手")
	assert(not eng.can_double(50), "未持有赌王金筹时禁止分牌后加倍（DAS）")

	# 重新验证持有赌王金筹时解锁分牌后加倍（DAS）以及任意多牌手加倍
	eng.reset_engine()
	assert(eng.shoe.arrange_top_cards_conserving([
		{"rank": 13, "suit": 0},
		{"rank": 10, "suit": 1},
		{"rank": 12, "suit": 2},
		{"rank": 8, "suit": 3},
		{"rank": 1, "suit": 1},  # 左手 21 (1:1 -> 返 $100)
		{"rank": 5, "suit": 2},  # 右手 15
		{"rank": 2, "suit": 0},  # 右手要牌 -> 17 (3 张牌)
		{"rank": 4, "suit": 3},  # 右手 3 张牌仍可金筹加倍 -> 21 (注 $100 -> 返 $200)
	]))
	assert(bool(eng.start_round(50, {"has_golden_chip": true})["ok"]))
	assert(bool(eng.split(50)["ok"]))
	assert(eng.can_double(50), "持有赌王金筹应解锁分牌后加倍（DAS）")
	assert(bool(eng.hit()["ok"]))
	assert(eng.player_hands[1].cards.size() == 3)
	assert(eng.can_double(50), "持有赌王金筹应解锁 3 张牌及以上任意手牌加倍")
	assert(bool(eng.double_down(50)["ok"]))
	var res_das: BlackjackRoundResult = eng.resolve_dealer_and_settle()
	assert(res_das.total_bet == 150, "左 $50 + 右加倍 $100 总注应为 $150")
	assert(res_das.player_hands[0].outcome == BlackjackHand.OUTCOME_WIN and res_das.player_hands[0].base_return == 100, "分牌 21 应按 1:1 返 $100")
	assert(res_das.player_hands[1].outcome == BlackjackHand.OUTCOME_WIN and res_das.player_hands[1].base_return == 200)
	assert(res_das.base_payout == 300)

	# 5) 引擎内磁控发牌靴 + 袖口藏牌器爆牌救援集成
	eng.reset_engine()
	eng.shoe.arrange_top_cards_conserving([
		{"rank": 10, "suit": 0}, # 闲 1
		{"rank": 7, "suit": 0},  # 庄 1
		{"rank": 6, "suit": 1},  # 闲 2 (16 点)
		{"rank": 10, "suit": 1}, # 庄 2 (17 点)
		{"rank": 13, "suit": 2}, # 原本要到 K -> 26 爆牌，由袖口藏牌器自动偷换 5 救成 21
	])
	eng.set_magnetic_roll_override(0.99)
	assert(bool(eng.start_round(25, {"sleeve_swap_enabled": true, "sleeve_swap_charges": 2})["ok"]))
	var hit_swap: Dictionary = eng.hit()
	assert(bool(hit_swap["ok"]) and bool(hit_swap["sleeve_swapped"]) and bool(hit_swap["sleeve_rescued"]))
	assert(int(hit_swap["hand_total"]) == 21 and not bool(hit_swap["busted"]))
	var res_swap: BlackjackRoundResult = eng.resolve_dealer_and_settle()
	assert(res_swap.sleeve_swap_count == 1 and res_swap.base_payout == 50)


func _test_payout_routing_and_global_synergies() -> void:
	var gs: Node = root.get_node("GameState")
	gs.call("reset_game", 2000)

	# 买齐全馆通用连携道具：连输保险单 + 双倍印章 + VIP 返利卡 + 黑市翻倍骰
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_COLD_STREAK_POLICY)))
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_DOUBLE_STAMP)))
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_VIP_CASHOUT_CARD)))
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_CASHOUT_DICE)))

	# 1) 纯平局退注：绝不消耗双倍印章、不动 loss_streak、直接回 machine_credit
	gs.set("loss_streak", 10)
	var push_res: BlackjackRoundResult = BlackjackRoundResult.new(1)
	push_res.total_bet = 100
	push_res.base_payout = 100
	gs.call("register_finished_blackjack_round", push_res)
	assert(int(gs.get("double_stamp_charges")) == 3, "平局退注绝不能消耗双倍印章")
	assert(int(gs.get("loss_streak")) == 10, "平局退注不应改变 loss_streak")
	assert(int(gs.get("machine_credit")) == 100, "平局退注应直接回滚至 machine_credit")
	assert(not bool(gs.call("has_pending_vouchers")), "平局退注不应生成兑奖凭证")

	# 2) 全输局：递增 loss_streak 并按注额累计保底碗积分 ($25->4, $50->8, $100->15, $250->30, $500->50)
	assert(BlackjackConfig.get_pity_points_for_bet(25) == 4)
	assert(BlackjackConfig.get_pity_points_for_bet(50) == 8)
	assert(BlackjackConfig.get_pity_points_for_bet(100) == 15)
	assert(BlackjackConfig.get_pity_points_for_bet(250) == 30)
	assert(BlackjackConfig.get_pity_points_for_bet(500) == 50)
	for i: int in range(10):
		var loss_r: BlackjackRoundResult = BlackjackRoundResult.new(10 + i)
		loss_r.total_bet = 25
		loss_r.base_payout = 0
		gs.call("register_finished_blackjack_round", loss_r)
	assert(int(gs.get("loss_streak")) == 20, "累计 20 连输 (2 层 +20%)")
	assert(int(gs.get("trash_count")) == 40, "10 局 $25 全输应累计 40 点保底碗积分")

	# 3) 纯赢局连招（bet $100, base_payout $200 => base_net $100）：
	#    2 层连输保险 (+20%): net = 120 -> 双倍印章 (×2): net = 240 -> total_payout = 100 + 240 = $340
	#    >= $50 应生成 VISUAL_CASINO_CHIP 凭证进右槽兑奖台，且此时 total_won 尚未重复记账
	var total_won_before: int = int(gs.get("total_won"))
	var win_r: BlackjackRoundResult = BlackjackRoundResult.new(30)
	win_r.total_bet = 100
	win_r.base_payout = 200
	gs.call("register_finished_blackjack_round", win_r)
	assert(win_r.cold_streak_stacks == 2 and win_r.payout_multiplier == 2)
	assert(win_r.total_payout == 340, "2层保险 + 双倍印章后总返应为 $340，实际 $%d" % win_r.total_payout)
	assert(int(gs.get("loss_streak")) == 0 and int(gs.get("double_stamp_charges")) == 2)
	assert(int(gs.get("total_won")) == total_won_before, "进右槽凭证时不得提前重复计入 total_won")
	var vouchers: Array = gs.get("pending_vouchers") as Array
	assert(vouchers.size() == 1)
	var v: PayoutVoucher = vouchers[0] as PayoutVoucher
	assert(v.source_mode == PayoutVoucher.MODE_TABLE_GAME and v.visual_kind == PayoutVoucher.VISUAL_CASINO_CHIP and v.payout == 340)

	# 叠加 VIP 12% ($340 * 0.12 = 40.8 -> $41, subtotal = $381) + 翻倍骰胜 ×1.85 = ceil(381 * 1.85) = $705
	gs.call("set_cashout_dice_roll_override", 0.10)
	var dice_res: Dictionary = gs.call("cash_out_with_dice") as Dictionary
	assert(bool(dice_res["ok"]) and bool(dice_res["won"]))
	assert(int(dice_res["vip_bonus"]) == 41 and int(dice_res["final_amount"]) == 705)
	assert(int(gs.get("total_won")) == total_won_before + 705)
	gs.call("set_cashout_dice_roll_override", -1.0)

	# 4) 小于 $50 赔付分流：自动回 machine_credit（不进 CashoutTray）
	gs.set("double_stamp_charges", 0)
	var credit_before: int = int(gs.get("machine_credit"))
	var small_win: BlackjackRoundResult = BlackjackRoundResult.new(31)
	small_win.total_bet = 20
	small_win.base_payout = 40 # < $50
	gs.call("register_finished_blackjack_round", small_win)
	assert(int(gs.get("machine_credit")) == credit_before + 40, "< $50 赢局应自动回充 machine_credit")
	assert(not bool(gs.call("has_pending_vouchers")), "< $50 不应生成右槽筹码凭证")

	# 5) 主动退筹不重复计入 total_won，牌局进行中禁止退筹与切模式
	gs.set("is_blackjack_playing", true)
	assert(int(gs.call("cash_out_blackjack_credit")) == 0, "牌局进行中禁止退筹")
	assert(not bool(gs.call("is_bankrupt")), "牌局进行中不得误判破产")
	gs.set("is_blackjack_playing", false)
	var won_before_cashout: int = int(gs.get("total_won"))
	var returned_cash: int = int(gs.call("cash_out_blackjack_credit"))
	assert(returned_cash == credit_before + 40 and int(gs.get("machine_credit")) == 0)
	assert(int(gs.get("total_won")) == won_before_cashout, "主动退筹不得重复计入 total_won")

	gs.call("reset_game", 100)


func _test_vault_shop_5_blackjack_props() -> void:
	var gs: Node = root.get_node("GameState")
	gs.call("reset_game", 3000)

	var bj_items: Array[Catalog.ShopItemData] = Catalog.get_game_specific_items(Catalog.GAME_ID_TABLE_GAME)
	assert(bj_items.size() == 5, "黑市筹码桌专精池应恰好有 5 款道具，实际 %d" % bj_items.size())

	# 切换至 table_game，校验 VaultShop 上下层货架作用域展示
	gs.call("commit_active_game_mode", GameModeRegistry.MODE_TABLE_GAME)
	var vault_script: GDScript = ResourceLoader.load("res://scripts/table/vault_shop.gd") as GDScript
	var shop: Node3D = vault_script.new() as Node3D
	shop.call("_ready")
	assert(str(shop.call("get_upper_scope_text")).contains("全馆通用"))
	assert(str(shop.call("get_lower_scope_text")).contains("黑市筹码桌专精"))

	var slots: Array[String] = gs.get("vault_shop_slots") as Array[String]
	assert(slots.size() == 6)
	for i: int in range(3, 6):
		var item: Catalog.ShopItemData = Catalog.get_item(slots[i])
		assert(item != null and item.game_id == Catalog.GAME_ID_TABLE_GAME, "下层槽位 %d 应为黑市筹码桌专精道具" % i)

	# 校验全部 5 款 3D 展品构建与 motion 采样无报错
	var builder: Props = Props.new()
	for item: Catalog.ShopItemData in bj_items:
		var holder: Node3D = Node3D.new()
		builder.build_display(holder, item.mesh_type)
		assert(holder.get_child_count() == 1)
		var prop: Node3D = holder.get_child(0) as Node3D
		Motion.sample_shelf_idle(prop, 0.8, 0.8, 1.0)
		Motion.sample_motion(prop, 0.4, 0.8)
		_free_node_tree(holder)

	# 逐一购入 5 款道具 + Lv2 升级 + 充能消耗
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_BJ_UV_LAMP)))
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_BJ_CARD_COUNTER)))
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_BJ_GOLDEN_CHIP)))
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_BJ_SLEEVE_SWAP)))
	assert(int(gs.get("bj_sleeve_swap_charges")) == 3)
	assert(bool(gs.call("consume_bj_sleeve_swap_charge")) and int(gs.get("bj_sleeve_swap_charges")) == 2)
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_BJ_MAGNETIC_SHOE)))
	assert(is_equal_approx(float(gs.call("get_bj_magnetic_shoe_chance")), 0.18))
	assert(bool(gs.call("purchase_shop_item", Catalog.ID_BJ_MAGNETIC_SHOE)))
	assert(is_equal_approx(float(gs.call("get_bj_magnetic_shoe_chance")), 0.35))
	assert(not bool(gs.call("purchase_shop_item", Catalog.ID_BJ_MAGNETIC_SHOE)), "磁控发牌靴满级 Lv2 后不可再买")
	assert(bool(gs.call("pay_blackjack_reshuffle", 10)), "持有脉冲记牌器后应支持 $10 强制洗新靴")

	_free_node_tree(shop)
	gs.call("reset_game", 100)


func _test_stage_3_4_unlocks_and_bet_tiers() -> void:
	Stages.reset_custom_stages()
	var gs: Node = root.get_node("GameState")
	gs.call("reset_game", 10000)

	assert(int(gs.get("max_unlocked_blackjack_bet")) == 100)
	assert(gs.call("get_unlocked_blackjack_bet_tiers") == [25, 50, 100])
	assert(not bool(gs.call("is_blackjack_bet_unlocked", 250)))

	# 通过 Stage 1 -> 2 -> 3（通关 Stage 3 解锁 21 点 $250 & 老虎机 $100）
	assert(bool(gs.call("pay_stage_rent"))) # 1 -> 2
	assert(int(gs.get("max_unlocked_blackjack_bet")) == 100)
	assert(bool(gs.call("pay_stage_rent"))) # 2 -> 3
	assert(int(gs.get("max_unlocked_blackjack_bet")) == 100)
	assert(bool(gs.call("pay_stage_rent"))) # 3 -> 4
	assert(int(gs.get("current_stage")) == 4)
	assert(int(gs.get("max_unlocked_blackjack_bet")) == 250, "通关 Stage 3 应解锁 21 点 $250")
	assert(int(gs.get("max_unlocked_slot_bet")) == 100)
	assert(gs.call("get_unlocked_blackjack_bet_tiers") == [25, 50, 100, 250])

	# Stage 4（$4,000「黑市庄家」）：通关后解锁 21 点 $500 VIP 筹码，进入 Stage 5 无尽阶梯
	var s4: Stages.StageTierConfig = gs.call("get_current_stage_config") as Stages.StageTierConfig
	assert(not s4.is_endless and s4.rent_cost == 4000 and s4.reward_cash == 800 and s4.unlock_blackjack_max_bet == 500)
	assert(bool(gs.call("pay_stage_rent"))) # 4 -> 5
	assert(int(gs.get("current_stage")) == 5)
	assert(int(gs.get("max_unlocked_blackjack_bet")) == 500, "通关 Stage 4 应解锁 21 点 $500")
	assert(gs.call("get_unlocked_blackjack_bet_tiers") == [25, 50, 100, 250, 500])

	var s5: Stages.StageTierConfig = gs.call("get_current_stage_config") as Stages.StageTierConfig
	assert(s5.is_endless and s5.rent_cost == 6500)
	assert(Stages.get_unlocked_blackjack_max_bet_for_stage(4) == 250)
	assert(Stages.get_unlocked_blackjack_max_bet_for_stage(5) == 500)

	gs.call("reset_game", 100)


func _test_main_scene_hot_switch_lights_and_reset() -> void:
	var gs: Node = root.get_node("GameState")
	gs.call("reset_game", 5000)

	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	assert(packed != null)
	var main_inst: Node3D = packed.instantiate() as Node3D
	root.add_child(main_inst)

	# 验证 10 个 21 点程序化音效均已注册
	var sfx: Node = main_inst.find_child("SfxManager", true, false)
	assert(sfx != null)
	for sfx_name: String in [
		"card_slide", "card_flip", "chip_stack", "shoe_shuffle",
		"bj_win", "bj_blackjack", "bj_bust", "sleeve_swap", "uv_scan", "mag_shoe_clamp",
	]:
		assert(bool(sfx.call("has_sfx", sfx_name)), "SfxManager 缺少 21 点音效: %s" % sfx_name)

	assert(bool(gs.call("unlock_game_mode", GameModeRegistry.MODE_SLOT_MACHINE)))
	assert(bool(gs.call("unlock_game_mode", GameModeRegistry.MODE_TABLE_GAME)))

	# 1) pull_tab -> table_game：自动对焦左桌、真实模块挂载、cabinet_bounds 对齐、灯光预算合规
	assert(str(gs.get("current_station")) == "machine")
	assert(bool(main_inst.call("switch_game_mode_immediate", GameModeRegistry.MODE_TABLE_GAME)))
	assert(str(gs.get("active_game_mode")) == GameModeRegistry.MODE_TABLE_GAME)
	assert(str(gs.get("current_station")) == "machine", "切入黑市 21 点应停留在中槽")

	var bj_m: StationModuleBase = main_inst.call("get_active_machine_module") as StationModuleBase
	var bj_t: StationModuleBase = main_inst.call("get_active_table_module") as StationModuleBase
	assert(bj_m != null and (bj_m.get_script() as GDScript).get_global_name() == &"BlackjackMachineModule", "中槽应挂载真实 BlackjackMachineModule")
	assert(bj_t != null and (bj_t.get_script() as GDScript).get_global_name() == &"BlackjackTableModule", "左槽应挂载真实 BlackjackTableModule")
	assert((bj_m.call("cabinet_bounds") as AABB).is_equal_approx(CabinetBuilder.BOUNDS), "中槽 cabinet_bounds 应严格等于 BlackjackCabinetBuilder.BOUNDS")

	assert(bj_m.scale.is_equal_approx(Vector3.ONE))
	assert(_count_visible_omni_lights(bj_m) == 1)
	var m_refs: Dictionary = bj_m.call("get_refs") as Dictionary
	_check_cabinet_geometry(m_refs)
	var follower: Node3D = m_refs["followers"][0]
	var empty_y: float = follower.position.y
	var showcase_light: OmniLight3D = m_refs["ShowcaseLight"] as OmniLight3D
	assert(showcase_light != null and showcase_light.visible, "激活 21 点后中槽 ShowcaseLight 应打开")
	assert(_count_visible_omni_lights(main_inst) <= int(main_inst.get("OMNI_LIGHT_BUDGET")), "活跃 OmniLight3D 数量不得超过房间预算 7")

	# 2) 在主场景内打完一局 21 点（买全道具 -> 投钞 -> 发牌 -> 停牌 -> 结算）
	gs.call("debug_max_all_upgrades", 5)
	assert(bool(bj_m.call("insert_bill", 100)))
	assert(gs.get("current_station") == "machine")
	assert(follower.position.y > empty_y)
	assert(_count_visible_omni_lights(main_inst) <= 7 and _count_visible_omni_lights(bj_m) == 1)
	assert(int(bj_m.call("cash_out_chips")) == 108)
	assert(is_equal_approx(follower.position.y, empty_y))
	assert(gs.get("current_station") == "machine")
	assert(bool(bj_m.call("request_force_reshuffle")))
	assert(gs.get("current_station") == "machine")
	assert(bool(bj_m.call("insert_bill", 100)))
	bj_m.call("toggle_rules_display")
	assert("BLACKJACK" in (m_refs["VfdChipsLabel"] as Label3D).text)
	bj_m.call("toggle_rules_display")
	assert((m_refs["VfdChipsLabel"] as Label3D).text == "CHIPS: $108")
	gs.call("request_station", "table")
	assert(gs.get("current_station") == "table")
	assert(_count_visible_omni_lights(main_inst) <= 7)
	var hud: CanvasLayer = main_inst.get_node("HUD") as CanvasLayer
	var sleeve_badge: Control = hud.find_child("BjSleeveSwapBadge", true, false) as Control
	var bj_hint: Control = hud.find_child("BlackjackTableHintBar", true, false) as Control
	assert(sleeve_badge != null and sleeve_badge.visible, "HUD 应显示袖口藏牌器徽章")
	assert(bj_hint != null and bj_hint.visible, "HUD 在 21 点左桌视角应显示快捷键提示栏")

	var eng: BlackjackEngine = bj_t.call("get_engine") as BlackjackEngine
	eng.shoe.arrange_top_cards_conserving([
		{"rank": 10, "suit": 0}, # 闲 1
		{"rank": 9, "suit": 1},  # 庄 1
		{"rank": 10, "suit": 2}, # 闲 2 -> 20
		{"rank": 8, "suit": 3},  # 庄 2 -> 17
	])
	assert(bool((bj_t.call("start_round_immediate") as Dictionary)["ok"]))
	assert(bool(gs.get("is_blackjack_playing")))
	assert(not bool(gs.call("request_switch_game_mode", GameModeRegistry.MODE_PULL_TAB)), "牌局进行中必须阻断模式切换")
	assert(bool(gs.call("can_request_station", "machine")), "牌局进行中应允许切回中槽投钞补筹")
	assert(not bool(gs.call("can_request_station", "vault_shop")), "牌局进行中仍应禁止进入黑市保险柜")
	assert(bool(bj_m.call("insert_bill", 50)), "牌局进行中应允许中槽补钞")
	assert(int(bj_m.call("cash_out_chips")) == 0, "牌局进行中仍应禁止退筹")
	assert(not bool(bj_m.call("request_force_reshuffle")), "牌局进行中仍应禁止洗牌")
	assert(bool((bj_t.call("stand_immediate") as Dictionary)["ok"]))
	assert(not bool(gs.get("is_blackjack_playing")))
	assert(int(gs.get("bj_rounds_count")) == 1 and int(gs.get("bj_wins_count")) == 1)

	# 验证有筹码切入 21 点时自动智能对焦左桌
	assert(bool(main_inst.call("switch_game_mode_immediate", GameModeRegistry.MODE_SLOT_MACHINE)))
	assert(not showcase_light.visible, "离开 21 点模块后中槽 ShowcaseLight 必须关闭")
	assert(_count_visible_omni_lights(main_inst) <= int(main_inst.get("OMNI_LIGHT_BUDGET")))
	assert(bool(main_inst.call("switch_game_mode_immediate", GameModeRegistry.MODE_TABLE_GAME)))
	assert(str(gs.get("current_station")) == "table", "持有筹码切入黑市 21 点应智能对焦左桌")

	assert(bool(main_inst.call("switch_game_mode_immediate", GameModeRegistry.MODE_PULL_TAB)))
	assert(not showcase_light.visible)
	assert(not bj_m.is_visible_in_tree() and not bj_t.is_visible_in_tree())
	assert(not bj_m.is_processing() and not bj_t.is_processing())
	assert(_count_visible_omni_lights(main_inst) <= 7)
	assert(not sleeve_badge.visible and not bj_hint.visible)
	for area: Area3D in bj_m.find_children("*", "Area3D", true, false):
		assert(not area.input_ray_pickable)
	assert(not (m_refs["scanner"] as Node3D).visible)
	for drop: Node3D in m_refs["drops"]:
		assert(not drop.visible)

	# 4) reset_game() 干净复位全部 21 点字段
	gs.call("reset_game", 100)
	assert(int(gs.get("bj_rounds_count")) == 0 and int(gs.get("bj_wins_count")) == 0)
	assert(int(gs.get("bj_best_win")) == 0 and int(gs.get("bj_sleeve_swap_charges")) == 0)
	assert(int(gs.get("max_unlocked_blackjack_bet")) == 100)
	assert(not bool(gs.get("is_blackjack_playing")))

	_free_node_tree(main_inst)


func _check_cabinet_geometry(refs: Dictionary) -> void:
	# 验收真实网格包围盒，避免只改逻辑 BOUNDS 时测试也通过。
	var shell: Node3D = refs["CabinetShell"]
	var crown: Node3D = refs["CrownMarquee"]
	var back: MeshInstance3D = shell.get_node("Back")
	var door: MeshInstance3D = shell.get_node("Door")
	var visor: MeshInstance3D = crown.get_node("Cornice")
	var cap: MeshInstance3D = crown.get_node("Cap")
	var rail: MeshInstance3D = shell.get_node("Rail/Channel")
	assert(is_equal_approx(back.mesh.get_aabb().size.x, 1.43))
	assert(is_equal_approx(back.position.z + back.mesh.get_aabb().position.z, -0.36))
	assert(is_equal_approx(door.mesh.get_aabb().size.x, 1.38))
	assert(is_equal_approx(door.position.z + door.mesh.get_aabb().end.z, 0.55))
	assert(is_equal_approx(visor.position.z + visor.mesh.get_aabb().end.z, 0.60))
	assert(is_equal_approx(cap.position.y + cap.mesh.get_aabb().end.y, 2.0))
	assert(crown.get_node_or_null("Tower") == null, "机顶警示塔灯应已撤除")
	assert(is_equal_approx(rail.mesh.get_aabb().size.x, 0.068))
	assert((refs["columns"] as Array).size() == 9)
	assert((refs["followers"] as Array).size() == 9)
	assert((refs["MarqueePhaseMats"] as Array).size() == 3)


func _count_visible_omni_lights(node: Node) -> int:
	var count: int = 0
	for child: Node in node.find_children("*", "OmniLight3D", true, false):
		var lamp: OmniLight3D = child as OmniLight3D
		if lamp != null and lamp.is_visible_in_tree():
			count += 1
	return count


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
