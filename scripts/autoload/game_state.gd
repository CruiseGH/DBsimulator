extends Node

const Catalog = preload("res://scripts/core/shop_catalog.gd")
const Stages = preload("res://scripts/core/stage_progression.gd")

const DEFAULT_STARTING_CASH: int = 100
const PITY_TICKETS_REQUIRED: int = 40
const SLOT_TITO_PHYSICAL_THRESHOLD: int = 20
const STATION_TARGETS: Array[String] = ["table", "machine", "cashout", "license_rack", "vault_shop"]
const STATION_BUFFER_SECONDS: float = 0.85

var cash: int = DEFAULT_STARTING_CASH
var machine_credit: int = 0
var total_spent: int = 0
var total_won: int = 0
var tickets_opened_count: int = 0
var unopened_tickets: Array[TicketData] = []
var pending_win_tickets: Array[TicketData] = []
var pending_vouchers: Array[PayoutVoucher] = []
var _next_voucher_id: int = 1

var navigation_cancelled: bool = false
var _navigation_start: Vector2
var _navigation_target: String = ""
var is_station_moving: bool = false
var is_vault_opening: bool = false
var _pending_station: String = ""
var _station_buffer_left: float = 0.0
var current_station: String = "machine"
var has_active_ticket: bool = false
var is_dispensing: bool = false
var is_slot_spinning: bool = false
var slot_spins_count: int = 0
var slot_wins_count: int = 0
var slot_best_win: int = 0
var slot_total_tito_issued: int = 0
var slot_state: Dictionary = {}
var is_blackjack_playing: bool = false
var bj_rounds_count: int = 0
var bj_wins_count: int = 0
var bj_best_win: int = 0
var bj_total_chips_issued: int = 0
var blackjack_state: Dictionary = {}
var trash_count: int = 0
var pity_tickets_required: int = PITY_TICKETS_REQUIRED
var table_state: Dictionary = {}
var is_muted: bool = false
var is_bgm_muted: bool = false
var is_test_mode: bool = false

## 阶段场租目标与分阶段成长池状态
var current_stage: int = 1
var stages_cleared: int = 0
var max_unlocked_slot_bet: int = Stages.DEFAULT_SLOT_MAX_BET
var max_unlocked_blackjack_bet: int = Stages.DEFAULT_BLACKJACK_MAX_BET

## 多博彩项目模式管理状态
var unlocked_game_modes: Array[String] = [GameModeRegistry.MODE_PULL_TAB]
var active_game_mode: String = GameModeRegistry.MODE_PULL_TAB
var is_mode_switching: bool = false
var _mode_switch_guard: Callable = Callable()

## 黑市保险柜商店与升级状态
var active_game_id: String = Catalog.GAME_ID_PULL_TAB
var owned_upgrades: Dictionary = {}
var double_stamp_charges: int = 0
var near_miss_tape_charges: int = 0
var slot_lucky_oil_charges: int = 0
var bj_sleeve_swap_charges: int = 0
var loss_streak: int = 0
var is_vault_open: bool = false
var is_license_rack_open: bool = false
var last_cashout_bonus: int = 0
var last_cashout_dice_result: Dictionary = {}
var last_bill_bonus_credit: int = 0
var vault_shop_slots: Array[String] = []
var _vault_bottom_slots_by_mode: Dictionary = {}
var _vault_top_slots: Array[String] = []
var _vault_hovered_item_id: String = ""
var _vault_restock_pending: bool = false
var shop_refresh_count: int = 0

## 随机数发生器（支持测试覆盖概率判定）
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _speed_cutter_crit_roll_override: float = -1.0
var _near_miss_tape_roll_override: float = -1.0
var _cashout_dice_roll_override: float = -1.0
var _slot_turbo_crit_roll_override: float = -1.0


func _ready() -> void:
	set_process(false)
	rng.randomize()
	EventBus.station_changed.connect(_on_station_changed)
	EventBus.vault_shop_toggled.connect(_on_vault_shop_toggled)
	EventBus.shop_item_hovered.connect(_on_shop_item_hovered)
	EventBus.license_rack_toggled.connect(_on_license_rack_toggled)
	shop_refresh_count = 0
	_sync_vault_shop_slots()


func set_speed_cutter_crit_roll_override(roll_value: float) -> void:
	_speed_cutter_crit_roll_override = roll_value


func set_near_miss_tape_roll_override(roll_value: float) -> void:
	_near_miss_tape_roll_override = roll_value


func set_cashout_dice_roll_override(roll_value: float) -> void:
	_cashout_dice_roll_override = roll_value


func set_slot_turbo_crit_roll_override(roll_value: float) -> void:
	_slot_turbo_crit_roll_override = roll_value


func _roll_slot_turbo_crit() -> float:
	if _slot_turbo_crit_roll_override >= 0.0:
		return _slot_turbo_crit_roll_override
	return rng.randf()


func _roll_unit_float() -> float:
	if _speed_cutter_crit_roll_override >= 0.0:
		return _speed_cutter_crit_roll_override
	return rng.randf()


func _roll_near_miss_tape() -> float:
	if _near_miss_tape_roll_override >= 0.0:
		return _near_miss_tape_roll_override
	return rng.randf()


func _roll_cashout_dice() -> float:
	if _cashout_dice_roll_override >= 0.0:
		return _cashout_dice_roll_override
	return rng.randf()


# HUD 和 3D 拾取共用同一次按下，换目标、拖拽和双击均不触发导航。
func track_navigation_pointer(event: InputEvent) -> void:
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse != null and mouse.button_index == MOUSE_BUTTON_LEFT and mouse.pressed:
		_navigation_start = mouse.position
		_navigation_target = ""
		navigation_cancelled = mouse.double_click or is_station_moving or is_mode_switching
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and motion.button_mask & MOUSE_BUTTON_MASK_LEFT and motion.position.distance_to(_navigation_start) > 8.0:
		navigation_cancelled = true


func accept_navigation_click(mouse: InputEventMouseButton, target: String) -> bool:
	if mouse.pressed:
		_navigation_target = target
		return false
	var same_target: bool = _navigation_target == target
	_navigation_target = ""
	return same_target and not navigation_cancelled and mouse.position.distance_to(_navigation_start) <= 8.0


func is_navigation_animating() -> bool:
	return is_station_moving or is_vault_opening or bool(table_state.get("ticket_flying", false))


func _is_mid_blackjack_topup_nav(target: String) -> bool:
	return (
		is_blackjack_playing
		and active_game_mode == GameModeRegistry.MODE_TABLE_GAME
		and target in ["table", "machine"]
		and current_station in ["table", "machine"]
		and not bool(blackjack_state.get("is_animating", false))
	)


func can_request_station(target: String) -> bool:
	if target == current_station or target not in STATION_TARGETS:
		return false
	if is_navigation_animating() or is_mode_switching or is_slot_spinning or is_dispensing:
		return false
	if is_blackjack_playing:
		return _is_mid_blackjack_topup_nav(target)
	if _mode_switch_guard.is_valid() and not bool(_mode_switch_guard.call()):
		return false
	return true


func request_station(target: String) -> void:
	if target not in STATION_TARGETS:
		return
	# 只记最后一次意图，重按当前工位可取消。出票、转轮、牌局（除中槽补钞互切）和模式切换不排队。
	clear_station_buffer()
	if target == current_station or is_mode_switching or is_slot_spinning or is_dispensing:
		return
	if is_blackjack_playing and not _is_mid_blackjack_topup_nav(target):
		return
	if is_navigation_animating():
		_buffer_station(target)
		return
	if not can_request_station(target):
		return
	if target == "license_rack":
		EventBus.license_rack_toggle_requested.emit(true)
	elif target == "vault_shop":
		EventBus.vault_shop_toggle_requested.emit(true)
	else:
		EventBus.station_changed.emit(target)


func buffer_station_exit() -> void:
	if is_navigation_animating() and current_station in ["vault_shop", "license_rack"]:
		_buffer_station("_exit")


func _buffer_station(target: String) -> void:
	_pending_station = target
	_station_buffer_left = STATION_BUFFER_SECONDS
	set_process(true)


func clear_station_buffer() -> void:
	_pending_station = ""
	set_process(false)


func _process(delta: float) -> void:
	_station_buffer_left -= delta
	if _station_buffer_left <= 0.0 or is_mode_switching or is_slot_spinning or is_blackjack_playing or is_dispensing:
		clear_station_buffer()
	elif not is_navigation_animating():
		var target: String = _pending_station
		clear_station_buffer()
		if is_bankrupt():
			return
		if target == "_exit":
			if current_station == "license_rack":
				EventBus.license_rack_toggle_requested.emit(false)
			elif current_station == "vault_shop":
				EventBus.vault_shop_toggle_requested.emit(false)
		else:
			request_station(target)


func _on_station_changed(station_name: String) -> void:
	clear_station_buffer()
	current_station = station_name


func _on_vault_shop_toggled(is_open: bool) -> void:
	is_vault_open = is_open
	if is_open:
		_flush_vault_restock()
	else:
		_vault_hovered_item_id = ""


func _on_shop_item_hovered(item_id: String) -> void:
	if _vault_restock_pending and item_id != _vault_hovered_item_id:
		# 避免在展品的鼠标事件里重建货架。
		_flush_vault_restock.call_deferred()
	_vault_hovered_item_id = item_id


func _flush_vault_restock() -> void:
	# 关柜后不再启动展品动画，未显示的补位留到下次开柜。
	if _vault_restock_pending and is_vault_open:
		_sync_vault_shop_slots()


func _on_license_rack_toggled(is_open: bool) -> void:
	is_license_rack_open = is_open


func add_cash(amount: int) -> void:
	if amount == 0:
		return
	cash += amount
	EventBus.money_changed.emit(cash, amount)


func insert_bill(amount: int) -> bool:
	last_bill_bonus_credit = 0
	if amount <= 0 or cash < amount:
		return false
	cash -= amount
	var bonus_credit: int = 0
	if amount >= Catalog.HIGH_BILL_BONUS_THRESHOLD and has_upgrade(Catalog.ID_HIGH_BILL_MODULE):
		bonus_credit = Catalog.HIGH_BILL_BONUS_CREDIT
	last_bill_bonus_credit = bonus_credit
	var total_added: int = amount + bonus_credit
	machine_credit += total_added
	EventBus.money_changed.emit(cash, -amount)
	EventBus.machine_credit_changed.emit(machine_credit)
	if bonus_credit > 0:
		EventBus.sfx_requested.emit("high_bill_bonus", 1.0)
		EventBus.toast_requested.emit(
			"投入 $%d，到账 $%d（含赠额 $%d）" % [amount, total_added, bonus_credit],
			"win"
		)
	return true


## 投钞只转移余额，整批出票成功后才扣除机台额度并记录消费。
func add_dispensed_tickets(tickets: Array[TicketData]) -> bool:
	if tickets.is_empty():
		return false
	var cost: int = 0
	for ticket: TicketData in tickets:
		if ticket == null or ticket.price < 0 or ticket.is_registered:
			return false
		cost += ticket.price
	if cost > machine_credit:
		return false
	machine_credit -= cost
	total_spent += cost
	unopened_tickets.append_array(tickets)
	if cost > 0:
		EventBus.machine_credit_changed.emit(machine_credit)
	EventBus.tickets_dispensed.emit(tickets)
	return true


func pop_next_ticket() -> TicketData:
	if unopened_tickets.is_empty():
		return null
	return unopened_tickets.pop_front()


## 3×3 机械老虎机下注扣费（从 machine_credit 扣除并累加 total_spent）。
func spend_slot_bet(bet_amount: int, anneal: bool = false) -> bool:
	var fee: int = Catalog.SLOT_HEAT_ANNEAL_COST if anneal else 0
	if bet_amount <= 0 or machine_credit < bet_amount or cash < fee:
		return false
	if anneal and not has_upgrade(Catalog.ID_SLOT_HEAT_SENSOR):
		return false
	# 下注与退火分别取款，两个余额都更新后才通知监听器。
	machine_credit -= bet_amount
	cash -= fee
	total_spent += bet_amount + fee
	EventBus.machine_credit_changed.emit(machine_credit)
	if fee > 0:
		EventBus.money_changed.emit(cash, -fee)
	return true


## 老虎机主动 TITO 退票结算：将当前机台全部额度退回手头现金（保持净盈亏守恒，不重复计入 total_won）。
func cash_out_slot_credit() -> int:
	if machine_credit <= 0 or is_slot_spinning or is_dispensing:
		return 0
	var amount: int = machine_credit
	machine_credit = 0
	EventBus.machine_credit_changed.emit(machine_credit)
	add_cash(amount)
	return amount


func set_slot_spinning(spinning: bool) -> void:
	if is_slot_spinning == spinning:
		return
	is_slot_spinning = spinning


func update_slot_state(state: Dictionary) -> void:
	slot_state = state.duplicate()
	EventBus.slot_state_changed.emit(slot_state)


func consume_slot_lucky_oil_charge() -> bool:
	if slot_lucky_oil_charges <= 0:
		return false
	slot_lucky_oil_charges -= 1
	EventBus.upgrade_state_changed.emit(Catalog.ID_SLOT_LUCKY_OIL, slot_lucky_oil_charges)
	return true


func get_slot_magnetic_brake_chance() -> float:
	return Catalog.get_slot_magnetic_brake_chance(get_upgrade_level(Catalog.ID_SLOT_MAGNETIC_BRAKE))


## 3×3 机械老虎机单次旋转结算：涡轮超频 → 连黑保底 → 双倍印章 → TITO 条码凭条入队；未中奖则累连黑与保底碗积分。
func register_finished_slot_spin(result: SlotSpinResult) -> void:
	if result == null or result.is_registered:
		return
	result.is_registered = true
	slot_spins_count += 1

	result.is_turbo_overclock = false
	result.cold_streak_stacks = 0
	result.cold_streak_multiplier = 1.0
	result.payout_multiplier = 1
	result.recalculate_total_payout()

	if result.base_payout > 0 and result.total_payout > 0:
		slot_wins_count += 1
		# 1) 涡轮加速马达：小奖（<= bet * 3）30% 概率触发超频复算 ×1.5
		if (
			result.base_payout <= result.bet_amount * Catalog.SLOT_TURBO_MAX_BET_MULT
			and has_upgrade(Catalog.ID_SLOT_TURBO_MOTOR)
			and _roll_slot_turbo_crit() < Catalog.SLOT_TURBO_CRIT_CHANCE
		):
			result.is_turbo_overclock = true
			result.turbo_overclock_multiplier = Catalog.SLOT_TURBO_CRIT_MULTIPLIER
			result.recalculate_total_payout()
			EventBus.sfx_requested.emit("precision_cut", randf_range(0.98, 1.06))
			EventBus.toast_requested.emit(
				"涡轮马达超频复算！小奖 ×1.5 → $%d" % result.total_payout,
				"win"
			)

		# 2) 连黑保底保险单
		var prev_streak: int = loss_streak
		if has_upgrade(Catalog.ID_COLD_STREAK_POLICY):
			var stacks: int = Catalog.get_cold_streak_stacks(loss_streak)
			if stacks > 0:
				result.cold_streak_stacks = stacks
				result.cold_streak_multiplier = Catalog.get_cold_streak_multiplier(loss_streak)
				result.recalculate_total_payout()
				EventBus.sfx_requested.emit("insurance_claim", randf_range(0.98, 1.05))
				EventBus.toast_requested.emit(
					"保险赔付 %d 层，奖金加 %d%% 至 $%d" % [stacks, stacks * 10, result.total_payout],
					"jackpot" if stacks >= 5 else "win"
				)

		if prev_streak != 0:
			loss_streak = 0
			EventBus.loss_streak_changed.emit(loss_streak)

		# 3) 狂热双倍印章
		if double_stamp_charges > 0:
			double_stamp_charges -= 1
			EventBus.sfx_requested.emit("stamp_thud", 1.0)
			result.payout_multiplier = 2
			result.recalculate_total_payout()
			EventBus.upgrade_state_changed.emit(Catalog.ID_DOUBLE_STAMP, double_stamp_charges)
			EventBus.toast_requested.emit(
				"印章翻倍至 $%d，余 %d 次" % [result.total_payout, double_stamp_charges],
				"jackpot"
			)

		if result.total_payout > slot_best_win:
			slot_best_win = result.total_payout
		slot_total_tito_issued += result.total_payout

		if result.total_payout < SLOT_TITO_PHYSICAL_THRESHOLD:
			machine_credit += result.total_payout
			total_won += result.total_payout
			EventBus.machine_credit_changed.emit(machine_credit)
			EventBus.slot_tito_auto_credited.emit(result.total_payout, machine_credit)
		else:
			create_payout_voucher(
				PayoutVoucher.MODE_SLOT_MACHINE,
				PayoutVoucher.VISUAL_TITO_SLIP,
				result.total_payout,
				result.bet_amount,
				result.get_display_title(),
				result.is_big_win(),
				result
			)
	else:
		loss_streak += 1
		EventBus.loss_streak_changed.emit(loss_streak)
		var pity_pts: int = SlotMachineConfig.get_pity_points_for_bet(result.bet_amount)
		add_pity_trash_points(pity_pts)

	EventBus.slot_spin_finished.emit(result)


## 黑市 21 点下注扣费（开局 / 加倍 / 分牌统一从 machine_credit 扣除并累加 total_spent）。
func spend_blackjack_bet(amount: int) -> bool:
	if amount <= 0 or machine_credit < amount:
		return false
	machine_credit -= amount
	total_spent += amount
	EventBus.machine_credit_changed.emit(machine_credit)
	return true


## 黑市 21 点主动退筹：将当前机台全部筹码额度退回手头现金（不重复计入 total_won，牌局进行中禁止退筹）。
func cash_out_blackjack_credit() -> int:
	if machine_credit <= 0 or is_blackjack_playing or is_slot_spinning or is_dispensing:
		return 0
	var amount: int = machine_credit
	machine_credit = 0
	EventBus.machine_credit_changed.emit(machine_credit)
	add_cash(amount)
	return amount


## 脉冲记牌器解锁的 $10 现金强制洗新靴扣费（需拥有记牌器且非牌局中）。
func pay_blackjack_reshuffle(cost: int = Catalog.BJ_FORCE_RESHUFFLE_COST) -> bool:
	if is_blackjack_playing or not has_upgrade(Catalog.ID_BJ_CARD_COUNTER):
		return false
	if cost <= 0 or cash < cost:
		return false
	cash -= cost
	total_spent += cost
	EventBus.money_changed.emit(cash, -cost)
	return true


func set_blackjack_playing(playing: bool) -> void:
	if is_blackjack_playing == playing:
		return
	is_blackjack_playing = playing


func update_blackjack_state(state: Dictionary) -> void:
	blackjack_state = state.duplicate()
	EventBus.blackjack_state_changed.emit(blackjack_state)


func consume_bj_sleeve_swap_charge() -> bool:
	if bj_sleeve_swap_charges <= 0:
		return false
	bj_sleeve_swap_charges -= 1
	EventBus.upgrade_state_changed.emit(Catalog.ID_BJ_SLEEVE_SWAP, bj_sleeve_swap_charges)
	return true


func get_bj_magnetic_shoe_chance() -> float:
	return Catalog.get_bj_magnetic_shoe_chance(get_upgrade_level(Catalog.ID_BJ_MAGNETIC_SHOE))


## 黑市 21 点单局结算：
## - 纯赢局（total_payout > total_bet）：仅对净赢部分依次施加连输加奖保险单与狂热双倍印章，
##   总赔付 >= $50 生成赌场筹码凭证送往右槽兑奖台（不在此处计入 total_won，待兑现时统一记账），
##   < $50 自动回滚至 machine_credit 并计入 total_won。
## - 纯平局（total_payout == total_bet > 0）：不消耗双倍印章、不动连输计数，直接退回本金至 machine_credit 并计入 total_won。
## - 输局（total_payout < total_bet）：分牌若有部分回本先退回 machine_credit 并计入 total_won；
##   全输（total_payout == 0）时递增 loss_streak 并按本局总下注累计保底碗积分。
func register_finished_blackjack_round(result: BlackjackRoundResult) -> void:
	if result == null or result.is_registered:
		return
	result.is_registered = true
	bj_rounds_count += 1

	result.cold_streak_stacks = 0
	result.cold_streak_multiplier = 1.0
	result.payout_multiplier = 1
	result.recalculate_total_payout()

	if result.base_payout > result.total_bet:
		bj_wins_count += 1
		# 1) 连输加奖保险单（作用于净赢部分）
		var prev_streak: int = loss_streak
		if has_upgrade(Catalog.ID_COLD_STREAK_POLICY):
			var stacks: int = Catalog.get_cold_streak_stacks(loss_streak)
			if stacks > 0:
				result.cold_streak_stacks = stacks
				result.cold_streak_multiplier = Catalog.get_cold_streak_multiplier(loss_streak)
				result.recalculate_total_payout()
				EventBus.sfx_requested.emit("insurance_claim", randf_range(0.98, 1.05))
				EventBus.toast_requested.emit(
					"保险赔付 %d 层，净赢加 %d%% 至总返 $%d" % [stacks, stacks * 10, result.total_payout],
					"jackpot" if stacks >= 5 else "win"
				)

		if prev_streak != 0:
			loss_streak = 0
			EventBus.loss_streak_changed.emit(loss_streak)

		# 2) 狂热双倍印章（作用于净赢部分 ×2，平局绝不消耗）
		if double_stamp_charges > 0:
			double_stamp_charges -= 1
			EventBus.sfx_requested.emit("stamp_thud", 1.0)
			result.payout_multiplier = 2
			result.recalculate_total_payout()
			EventBus.upgrade_state_changed.emit(Catalog.ID_DOUBLE_STAMP, double_stamp_charges)
			EventBus.toast_requested.emit(
				"印章将本局净赢翻倍，总返 $%d（余 %d 次）" % [result.total_payout, double_stamp_charges],
				"jackpot"
			)

		if result.total_payout > bj_best_win:
			bj_best_win = result.total_payout
		bj_total_chips_issued += result.total_payout

		if result.total_payout >= BlackjackConfig.CASHOUT_CHIP_THRESHOLD:
			create_payout_voucher(
				PayoutVoucher.MODE_TABLE_GAME,
				PayoutVoucher.VISUAL_CASINO_CHIP,
				result.total_payout,
				result.total_bet,
				result.get_display_title(),
				result.is_big_win(),
				result
			)
		else:
			machine_credit += result.total_payout
			total_won += result.total_payout
			EventBus.machine_credit_changed.emit(machine_credit)
			EventBus.blackjack_chip_auto_credited.emit(result.total_payout, machine_credit)
	elif result.total_payout == result.total_bet and result.total_payout > 0:
		# 纯平局退注：不消耗双倍印章，不涨也不清 loss_streak
		machine_credit += result.total_payout
		total_won += result.total_payout
		EventBus.machine_credit_changed.emit(machine_credit)
		EventBus.blackjack_chip_auto_credited.emit(result.total_payout, machine_credit)
	else:
		# 输局：分牌若有一手退注/小赢造成部分返还，退回 machine_credit 保持账目守恒
		if result.total_payout > 0:
			machine_credit += result.total_payout
			total_won += result.total_payout
			EventBus.machine_credit_changed.emit(machine_credit)
			EventBus.blackjack_chip_auto_credited.emit(result.total_payout, machine_credit)
		if result.total_payout == 0 and result.total_bet > 0:
			loss_streak += 1
			EventBus.loss_streak_changed.emit(loss_streak)
			var pity_pts: int = BlackjackConfig.get_pity_points_for_bet(result.total_bet)
			add_pity_trash_points(pity_pts)

	EventBus.blackjack_round_finished.emit(result)


## 尝试对已全撕完的听牌未中奖票应用「老千补丁胶带」（幂等，不会重复消耗充能）。
## 供 TicketController 在收票前即时触发贴胶带演出，也可由 register_finished_ticket 兜底调用。
func try_apply_near_miss_tape(ticket: TicketData) -> bool:
	if ticket == null or ticket.is_near_miss_patched or not ticket.is_fully_opened():
		return false
	if ticket.get_base_payout() != 0 or not ticket.has_near_miss() or near_miss_tape_charges <= 0:
		return false
	near_miss_tape_charges -= 1
	var tape_crit: bool = _roll_near_miss_tape() < Catalog.NEAR_MISS_TAPE_CRIT_CHANCE
	var patched_payout: int = (
		Catalog.NEAR_MISS_TAPE_CRIT_PAYOUT if tape_crit else Catalog.NEAR_MISS_TAPE_BASE_PAYOUT
	)
	ticket.is_near_miss_patched = true
	ticket.near_miss_tape_payout = patched_payout
	ticket.recalculate_total_payout()
	EventBus.upgrade_state_changed.emit(Catalog.ID_NEAR_MISS_TAPE, near_miss_tape_charges)
	EventBus.sfx_requested.emit("tape_patch", 1.12 if tape_crit else randf_range(0.96, 1.04))
	if tape_crit:
		EventBus.toast_requested.emit(
			"胶带补出大奖 $%d，余 %d 次" % [patched_payout, near_miss_tape_charges],
			"jackpot"
		)
	else:
		EventBus.toast_requested.emit(
			"胶带补出 $%d，余 %d 次" % [patched_payout, near_miss_tape_charges],
			"win"
		)
	return true


func register_finished_ticket(ticket: TicketData) -> void:
	if ticket == null or ticket.is_registered or not ticket.is_fully_opened():
		return
	ticket.is_registered = true
	tickets_opened_count += 1

	var already_patched: bool = ticket.is_near_miss_patched and ticket.near_miss_tape_payout > 0
	if not already_patched:
		ticket.is_near_miss_patched = false
		ticket.near_miss_tape_payout = 0
	ticket.is_precision_cut = false
	ticket.cold_streak_stacks = 0
	ticket.cold_streak_multiplier = 1.0
	ticket.payout_multiplier = 1
	ticket.recalculate_total_payout()

	# 1-2) 老千补丁胶带：若未提前贴片且满足条件，在此兜底自动消耗 1 次改命
	var tape_triggered: bool = already_patched or try_apply_near_miss_tape(ticket)

	# 3) 镀金拆票刀：奖金 > 0 且 <= 25 -> 35% 概率精密切割暴击（ceili(payout * 1.5)）
	var crit_triggered: bool = false
	var current_payout: int = ticket.total_payout
	if (
		current_payout > 0
		and current_payout <= Catalog.SPEED_CUTTER_CRIT_MAX_PAYOUT
		and has_upgrade(Catalog.ID_SPEED_CUTTER)
		and _roll_unit_float() < Catalog.SPEED_CUTTER_CRIT_CHANCE
	):
		crit_triggered = true
		ticket.is_precision_cut = true
		ticket.precision_cut_multiplier = Catalog.SPEED_CUTTER_CRIT_MULTIPLIER
		ticket.recalculate_total_payout()
		EventBus.sfx_requested.emit("precision_cut", randf_range(0.98, 1.05))
		EventBus.toast_requested.emit(
			"金刀加奖至 $%d" % ticket.total_payout,
			"win"
		)

	# 4) 中奖票结算：连黑保底 -> 清零 loss_streak -> 双倍印章
	if ticket.total_payout > 0:
		var prev_streak: int = loss_streak
		if has_upgrade(Catalog.ID_COLD_STREAK_POLICY):
			var stacks: int = Catalog.get_cold_streak_stacks(loss_streak)
			if stacks > 0:
				ticket.cold_streak_stacks = stacks
				ticket.cold_streak_multiplier = Catalog.get_cold_streak_multiplier(loss_streak)
				ticket.recalculate_total_payout()
				EventBus.sfx_requested.emit("insurance_claim", randf_range(0.98, 1.05))
				EventBus.toast_requested.emit(
					"保险赔付 %d 层，奖金加 %d%% 至 $%d" % [stacks, stacks * 10, ticket.total_payout],
					"jackpot" if stacks >= 5 else "win"
				)

		if prev_streak != 0:
			loss_streak = 0
			EventBus.loss_streak_changed.emit(loss_streak)

		if double_stamp_charges > 0:
			double_stamp_charges -= 1
			EventBus.sfx_requested.emit("stamp_thud", 1.0)
			ticket.payout_multiplier = 2
			ticket.recalculate_total_payout()
			EventBus.upgrade_state_changed.emit(Catalog.ID_DOUBLE_STAMP, double_stamp_charges)
			if crit_triggered or ticket.cold_streak_stacks > 0 or tape_triggered:
				EventBus.toast_requested.emit(
					"印章叠加翻倍至 $%d，余 %d 次" % [ticket.total_payout, double_stamp_charges],
					"jackpot"
				)
			else:
				EventBus.toast_requested.emit(
					"印章翻倍至 $%d，余 %d 次" % [ticket.total_payout, double_stamp_charges],
					"jackpot"
				)

		pending_win_tickets.append(ticket)
		var voucher: PayoutVoucher = PayoutVoucher.from_ticket(_allocate_voucher_id(), ticket)
		pending_vouchers.append(voucher)
		EventBus.payout_voucher_added.emit(voucher)
	else:
		# 5) 最终奖金 == 0：连黑计数递增（不消耗双倍印章）
		loss_streak += 1
		EventBus.loss_streak_changed.emit(loss_streak)

	EventBus.ticket_finished.emit(ticket)


func _allocate_voucher_id() -> int:
	var vid: int = _next_voucher_id
	_next_voucher_id += 1
	return vid


## 通用待兑现凭证入队接口（供拉片票、刮刮卡、筹码桌、老虎机等全项目统一调用）。
func add_payout_voucher(voucher: PayoutVoucher) -> PayoutVoucher:
	if voucher == null or voucher.payout <= 0:
		return null
	if voucher.voucher_id <= 0:
		voucher.voucher_id = _allocate_voucher_id()
	pending_vouchers.append(voucher)
	var ticket_payload: TicketData = voucher.get_ticket_payload()
	if ticket_payload != null and not pending_win_tickets.has(ticket_payload):
		pending_win_tickets.append(ticket_payload)
	EventBus.payout_voucher_added.emit(voucher)
	return voucher


func create_payout_voucher(
	source_mode: String,
	visual_kind: String,
	payout: int,
	base_bet: int = 0,
	display_title: String = "",
	is_big_win: bool = false,
	payload: Variant = null
) -> PayoutVoucher:
	if payout <= 0:
		return null
	var voucher: PayoutVoucher = PayoutVoucher.new(
		_allocate_voucher_id(),
		source_mode,
		visual_kind,
		payout,
		base_bet,
		display_title,
		is_big_win,
		payload
	)
	return add_payout_voucher(voucher)


func has_pending_vouchers() -> bool:
	return not pending_vouchers.is_empty() or not pending_win_tickets.is_empty()


func _collect_pending_cashout_totals() -> Dictionary:
	var base_total: int = 0
	var count: int = 0
	if not pending_vouchers.is_empty():
		count = pending_vouchers.size()
		for voucher: PayoutVoucher in pending_vouchers:
			if voucher != null and voucher.payout > 0:
				base_total += voucher.payout
	elif not pending_win_tickets.is_empty():
		count = pending_win_tickets.size()
		for ticket: TicketData in pending_win_tickets:
			if ticket != null and ticket.total_payout > 0:
				base_total += ticket.total_payout
	return {"base_total": base_total, "count": count}


func get_vip_cashout_bonus(base_total: int) -> int:
	if base_total < Catalog.VIP_CASHOUT_THRESHOLD:
		return 0
	if not has_upgrade(Catalog.ID_VIP_CASHOUT_CARD):
		return 0
	return ceili(float(base_total) * Catalog.VIP_CASHOUT_BONUS_RATE)


func cash_out_all() -> int:
	last_cashout_bonus = 0
	last_cashout_dice_result = {}
	if not has_pending_vouchers():
		return 0
	var totals: Dictionary = _collect_pending_cashout_totals()
	var base_total: int = int(totals.get("base_total", 0))
	var voucher_count: int = int(totals.get("count", 0))
	pending_vouchers.clear()
	pending_win_tickets.clear()
	var bonus: int = get_vip_cashout_bonus(base_total)
	last_cashout_bonus = bonus
	var total_amount: int = base_total + bonus
	if total_amount > 0:
		total_won += total_amount
		add_cash(total_amount)
	EventBus.payout_vouchers_cashed.emit(total_amount, voucher_count)
	EventBus.winning_tickets_cashed.emit(total_amount, voucher_count)
	return total_amount


func cash_out_with_dice() -> Dictionary:
	last_cashout_bonus = 0
	last_cashout_dice_result = {}
	if not has_pending_vouchers() or not has_upgrade(Catalog.ID_CASHOUT_DICE):
		return {
			"ok": false,
			"won": false,
			"ticket_count": 0,
			"base_total": 0,
			"vip_bonus": 0,
			"subtotal": 0,
			"final_amount": 0,
		}
	var totals: Dictionary = _collect_pending_cashout_totals()
	var base_total: int = int(totals.get("base_total", 0))
	var voucher_count: int = int(totals.get("count", 0))
	pending_vouchers.clear()
	pending_win_tickets.clear()
	var vip_bonus: int = get_vip_cashout_bonus(base_total)
	last_cashout_bonus = vip_bonus
	var subtotal: int = base_total + vip_bonus
	var won: bool = _roll_cashout_dice() < Catalog.CASHOUT_DICE_WIN_CHANCE
	var dice_multiplier: float = (
		Catalog.CASHOUT_DICE_WIN_MULTIPLIER if won else Catalog.CASHOUT_DICE_LOSE_MULTIPLIER
	)
	var final_amount: int = (subtotal * roundi(dice_multiplier * 100.0) + 99) / 100
	if final_amount > 0:
		total_won += final_amount
		add_cash(final_amount)
	var result: Dictionary = {
		"ok": true,
		"won": won,
		"ticket_count": voucher_count,
		"base_total": base_total,
		"vip_bonus": vip_bonus,
		"subtotal": subtotal,
		"final_amount": final_amount,
	}
	last_cashout_dice_result = result
	EventBus.payout_vouchers_cashed.emit(final_amount, voucher_count)
	EventBus.winning_tickets_cashed.emit(final_amount, voucher_count)
	if won:
		EventBus.sfx_requested.emit("dice_win", randf_range(0.98, 1.05))
		if vip_bonus > 0:
			EventBus.toast_requested.emit(
				"掷骰赢了，奖金 $%d 加返利 $%d 按 ×%.2f 得 $%d" % [
					base_total, vip_bonus, Catalog.CASHOUT_DICE_WIN_MULTIPLIER, final_amount
				],
				"jackpot"
			)
		else:
			EventBus.toast_requested.emit(
				"掷骰赢了，$%d 按 ×%.2f 得 $%d" % [
					subtotal, Catalog.CASHOUT_DICE_WIN_MULTIPLIER, final_amount
				],
				"jackpot"
			)
	else:
		EventBus.sfx_requested.emit("dice_lose", randf_range(0.96, 1.04))
		EventBus.toast_requested.emit(
			"掷骰输了，$%d 按 ×%.2f 保底得 $%d" % [
				subtotal, Catalog.CASHOUT_DICE_LOSE_MULTIPLIER, final_amount
			],
			"meme"
		)
	return result


func get_lucky_magnet_advantage_chance() -> float:
	return Catalog.get_lucky_magnet_chance(get_upgrade_level(Catalog.ID_LUCKY_MAGNET))


func get_cold_streak_stacks() -> int:
	return Catalog.get_cold_streak_stacks(loss_streak)


func get_upgrade_level(item_id: String) -> int:
	if item_id == Catalog.ID_DOUBLE_STAMP:
		return double_stamp_charges
	if item_id == Catalog.ID_NEAR_MISS_TAPE:
		return near_miss_tape_charges
	if item_id == Catalog.ID_SLOT_LUCKY_OIL:
		return slot_lucky_oil_charges
	if item_id == Catalog.ID_BJ_SLEEVE_SWAP:
		return bj_sleeve_swap_charges
	return int(owned_upgrades.get(item_id, 0))


func has_upgrade(item_id: String) -> bool:
	return get_upgrade_level(item_id) > 0


func get_shop_item_price(item_id: String) -> int:
	var item: Catalog.ShopItemData = Catalog.get_item(item_id)
	if item == null:
		return -1
	return item.get_price_for_level(get_upgrade_level(item_id))


func is_shop_item_maxed(item_id: String) -> bool:
	var item: Catalog.ShopItemData = Catalog.get_item(item_id)
	if item == null:
		return true
	return item.is_maxed(get_upgrade_level(item_id))


func can_purchase_shop_item(item_id: String) -> bool:
	var item: Catalog.ShopItemData = Catalog.get_item(item_id)
	if item == null or is_shop_item_maxed(item_id):
		return false
	var cost: int = get_shop_item_price(item_id)
	return cost > 0 and cash >= cost


func purchase_shop_item(item_id: String) -> bool:
	var item: Catalog.ShopItemData = Catalog.get_item(item_id)
	if item == null:
		return false
	var current_val: int = get_upgrade_level(item_id)
	if item.is_maxed(current_val):
		return false
	var cost: int = item.get_price_for_level(current_val)
	if cost <= 0 or cash < cost:
		return false

	cash -= cost
	total_spent += cost

	var new_value: int = 0
	if item.item_type == Catalog.TYPE_CONSUMABLE:
		if item_id == Catalog.ID_DOUBLE_STAMP:
			double_stamp_charges += maxi(1, item.charge_grant)
			new_value = double_stamp_charges
		elif item_id == Catalog.ID_NEAR_MISS_TAPE:
			near_miss_tape_charges += maxi(1, item.charge_grant)
			new_value = near_miss_tape_charges
		elif item_id == Catalog.ID_SLOT_LUCKY_OIL:
			slot_lucky_oil_charges += maxi(1, item.charge_grant)
			new_value = slot_lucky_oil_charges
		elif item_id == Catalog.ID_BJ_SLEEVE_SWAP:
			bj_sleeve_swap_charges += maxi(1, item.charge_grant)
			new_value = bj_sleeve_swap_charges
		else:
			new_value = current_val + maxi(1, item.charge_grant)
			owned_upgrades[item_id] = new_value
	else:
		new_value = current_val + 1
		owned_upgrades[item_id] = new_value
		if item_id == Catalog.ID_PITY_BOWL_UPGRADE:
			var spec: Dictionary = Catalog.get_pity_bowl_spec(new_value)
			pity_tickets_required = int(spec.get("tickets_required", PITY_TICKETS_REQUIRED))

	EventBus.money_changed.emit(cash, -cost)
	EventBus.shop_item_purchased.emit(item_id, new_value, cost)
	EventBus.upgrade_state_changed.emit(item_id, new_value)
	if item.is_maxed(new_value):
		_restock_sold_out_vault_slots(item_id)
	return true


func set_active_game(game_id: String) -> void:
	var normalized: String = game_id.strip_edges()
	if normalized.is_empty():
		normalized = Catalog.GAME_ID_PULL_TAB
	if active_game_id == normalized and active_game_mode == normalized:
		return
	active_game_id = normalized
	active_game_mode = normalized
	EventBus.active_game_changed.emit(active_game_id)
	_sync_vault_shop_slots()


func set_mode_switch_guard(guard: Callable) -> void:
	_mode_switch_guard = guard


func is_game_mode_unlocked(mode_id: String) -> bool:
	return unlocked_game_modes.has(mode_id)


func unlock_game_mode(mode_id: String) -> bool:
	var normalized: String = mode_id.strip_edges()
	if normalized.is_empty() or not GameModeRegistry.has_mode(normalized):
		return false
	if unlocked_game_modes.has(normalized):
		return false
	unlocked_game_modes.append(normalized)
	EventBus.game_mode_unlocked.emit(normalized)
	return true


func purchase_game_mode_license(item_id: String) -> bool:
	var lic: Catalog.ShopItemData = Catalog.get_license_item(item_id)
	if lic == null:
		return false
	var mode_id: String = lic.game_id
	if is_game_mode_unlocked(mode_id):
		return false
	var cost: int = lic.get_price_for_level(0)
	if cost <= 0 or cash < cost:
		return false
	cash -= cost
	total_spent += cost
	EventBus.money_changed.emit(cash, -cost)
	unlock_game_mode(mode_id)
	EventBus.shop_item_purchased.emit(item_id, 1, cost)
	return true


func check_switch_game_mode(mode_id: String) -> Dictionary:
	var normalized: String = mode_id.strip_edges()
	if normalized.is_empty() or not GameModeRegistry.has_mode(normalized):
		return {"ok": false, "reason": "未知的博彩项目"}
	if normalized == active_game_mode:
		return {"ok": false, "reason": ""}
	if is_mode_switching or is_station_moving:
		return {"ok": false, "reason": "正在切换项目中，请稍候"}
	if not is_game_mode_unlocked(normalized):
		var cfg: GameModeConfig = GameModeRegistry.get_mode(normalized)
		var price_text: String = "$%d" % cfg.unlock_price if cfg != null else ""
		return {"ok": false, "reason": "该项目尚未解锁，请前往右侧墙面项目执照架（[L]）解锁执照（%s）" % price_text}
	if is_dispensing or is_slot_spinning or is_blackjack_playing:
		return {"ok": false, "reason": "当前牌局或机台运转中，请等待本局完成后再切换项目"}
	if bool(table_state.get("ticket_flying", false)):
		return {"ok": false, "reason": "桌面发收票动画进行中，请稍候再切换项目"}
	if _mode_switch_guard.is_valid() and not bool(_mode_switch_guard.call()):
		return {"ok": false, "reason": "当前机台或桌面有未完成的操作动画，请完成后再切换"}
	return {"ok": true, "reason": ""}


func request_switch_game_mode(mode_id: String) -> bool:
	var normalized: String = mode_id.strip_edges()
	if normalized == active_game_mode:
		return false
	var check: Dictionary = check_switch_game_mode(normalized)
	if not bool(check.get("ok", false)):
		var reason: String = str(check.get("reason", ""))
		if not reason.is_empty():
			EventBus.toast_requested.emit(reason, "normal")
		return false
	EventBus.game_mode_switch_requested.emit(normalized)
	if EventBus.game_mode_switch_requested.get_connections().is_empty():
		commit_active_game_mode(normalized)
	return true


func request_cycle_game_mode() -> bool:
	if unlocked_game_modes.size() <= 1:
		EventBus.toast_requested.emit("当前仅解锁「%s」，可前往右侧墙面项目执照架（[L]）解锁执照" % GameModeRegistry.get_display_name(active_game_mode), "normal")
		return false
	var ordered: Array[String] = []
	for cfg: GameModeConfig in GameModeRegistry.get_all_modes():
		if is_game_mode_unlocked(cfg.mode_id):
			ordered.append(cfg.mode_id)
	for mid: String in unlocked_game_modes:
		if not ordered.has(mid):
			ordered.append(mid)
	if ordered.size() <= 1:
		return false
	var idx: int = ordered.find(active_game_mode)
	var next_mode: String = ordered[(idx + 1) % ordered.size()]
	return request_switch_game_mode(next_mode)


func commit_active_game_mode(mode_id: String) -> void:
	var normalized: String = mode_id.strip_edges()
	if normalized.is_empty():
		normalized = GameModeRegistry.MODE_PULL_TAB
	var changed: bool = active_game_mode != normalized or active_game_id != normalized
	active_game_mode = normalized
	active_game_id = normalized
	if changed:
		EventBus.active_game_changed.emit(active_game_id)
		_sync_vault_shop_slots()
		EventBus.game_mode_changed.emit(active_game_mode)


func get_shop_refresh_cost() -> int:
	return mini(
		Catalog.SHOP_REFRESH_MAX_COST,
		Catalog.SHOP_REFRESH_BASE_COST + shop_refresh_count * Catalog.SHOP_REFRESH_STEP_COST
	)


func get_available_global_shop_candidates() -> Array[String]:
	var candidates: Array[String] = []
	for item: Catalog.ShopItemData in Catalog.get_global_items():
		if not is_shop_item_maxed(item.item_id):
			candidates.append(item.item_id)
	return candidates


func get_available_game_shop_candidates(game_id: String = "") -> Array[String]:
	var target_game_id: String = active_game_id if game_id.is_empty() else game_id
	var candidates: Array[String] = []
	for item: Catalog.ShopItemData in Catalog.get_game_specific_items(target_game_id):
		if not is_shop_item_maxed(item.item_id):
			candidates.append(item.item_id)
	return candidates


func get_available_shop_candidates() -> Array[String]:
	var candidates: Array[String] = get_available_global_shop_candidates()
	candidates.append_array(get_available_game_shop_candidates(active_game_id))
	return candidates


func can_refresh_vault_shop() -> bool:
	var cost: int = get_shop_refresh_cost()
	return cash >= cost and not get_available_shop_candidates().is_empty()


func _shuffle_strings(arr: Array[String]) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: String = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _roll_row_slots(
	candidates: Array[String],
	prev_row: Array[String],
	slot_count: int,
	prefer_different: bool
) -> Array[String]:
	var pool: Array[String] = candidates.duplicate()
	var chosen: Array[String] = []

	if pool.size() > slot_count and prefer_different:
		var prev_set: Dictionary = {}
		for sid: String in prev_row:
			if not sid.is_empty():
				prev_set[sid] = true
		var fresh: Array[String] = []
		var repeated: Array[String] = []
		for cid: String in pool:
			if prev_set.has(cid):
				repeated.append(cid)
			else:
				fresh.append(cid)
		_shuffle_strings(fresh)
		_shuffle_strings(repeated)
		for cid: String in fresh:
			if chosen.size() >= slot_count:
				break
			chosen.append(cid)
		for cid: String in repeated:
			if chosen.size() >= slot_count:
				break
			chosen.append(cid)
		_shuffle_strings(chosen)
	else:
		_shuffle_strings(pool)
		if prefer_different and pool.size() > 1:
			var same_order: bool = true
			for i: int in range(pool.size()):
				if i >= prev_row.size() or prev_row[i] != pool[i]:
					same_order = false
					break
			if same_order:
				var first_id: String = pool[0]
				pool.remove_at(0)
				pool.append(first_id)
		var take_count: int = mini(slot_count, pool.size())
		for i: int in range(take_count):
			chosen.append(pool[i])

	var row: Array[String] = []
	for i: int in range(slot_count):
		if i < chosen.size():
			row.append(chosen[i])
		else:
			row.append("")
	return row


func _sync_vault_shop_slots(paid_refresh: bool = false) -> void:
	_vault_restock_pending = false
	if paid_refresh or _vault_top_slots.is_empty():
		_vault_top_slots = _roll_row_slots(
			get_available_global_shop_candidates(), _vault_top_slots, Catalog.SHOP_TOP_SLOT_COUNT, paid_refresh
		)
	var bottom_row: Array[String] = []
	bottom_row = _vault_bottom_slots_by_mode.get(active_game_id, bottom_row)
	if paid_refresh or bottom_row.is_empty():
		bottom_row = _roll_row_slots(
			get_available_game_shop_candidates(active_game_id), bottom_row, Catalog.SHOP_BOTTOM_SLOT_COUNT, paid_refresh
		)
		_vault_bottom_slots_by_mode[active_game_id] = bottom_row

	vault_shop_slots.clear()
	vault_shop_slots.append_array(_vault_top_slots)
	vault_shop_slots.append_array(bottom_row)
	EventBus.vault_shop_slots_changed.emit(vault_shop_slots.duplicate(), get_shop_refresh_cost())


func _restock_sold_out_vault_slots(purchased_id: String = "") -> void:
	var visible_changed: bool = _restock_vault_row(_vault_top_slots, get_available_global_shop_candidates())
	for mode_id: String in _vault_bottom_slots_by_mode:
		var row: Array[String] = _vault_bottom_slots_by_mode[mode_id]
		if _restock_vault_row(row, get_available_game_shop_candidates(mode_id)) and mode_id == active_game_id:
			visible_changed = true
	if not visible_changed:
		return
	# 立即更新缓存，等鼠标移开再替换展品，保留购买动画并防止连点买到新商品。
	if not purchased_id.is_empty() and purchased_id == _vault_hovered_item_id:
		_vault_restock_pending = true
	else:
		_sync_vault_shop_slots()


func _restock_vault_row(row: Array[String], candidates: Array[String]) -> bool:
	for item_id: String in row:
		candidates.erase(item_id)
	var changed: bool = false
	for i: int in range(row.size()):
		if row[i].is_empty() or not is_shop_item_maxed(row[i]):
			continue
		changed = true
		if candidates.is_empty():
			row[i] = ""
		else:
			var index: int = rng.randi_range(0, candidates.size() - 1)
			row[i] = candidates[index]
			candidates.remove_at(index)
	return changed


func refresh_vault_shop() -> bool:
	var candidates: Array[String] = get_available_shop_candidates()
	if candidates.is_empty():
		return false
	var cost: int = get_shop_refresh_cost()
	if cost < 0 or cash < cost:
		return false
	cash -= cost
	total_spent += cost
	shop_refresh_count += 1
	EventBus.money_changed.emit(cash, -cost)
	_sync_vault_shop_slots(true)
	return true


func pay_force_reload(cost: int = Catalog.FORCE_RELOAD_COST) -> bool:
	if cost <= 0 or cash < cost:
		return false
	cash -= cost
	total_spent += cost
	EventBus.money_changed.emit(cash, -cost)
	return true


func claim_bailout(amount: int = 20) -> void:
	if amount > 0:
		add_cash(amount)


func claim_pity_rebate(cash_amount: int, consumed_tickets: int) -> void:
	if cash_amount <= 0 or consumed_tickets <= 0:
		return
	total_won += cash_amount
	add_cash(cash_amount)
	EventBus.pity_rebate_claimed.emit(consumed_tickets, cash_amount)


func get_net_profit() -> int:
	return total_won - total_spent


func get_pending_win_total() -> int:
	return int(_collect_pending_cashout_totals().get("base_total", 0))


func get_pending_payout_total() -> int:
	return get_pending_win_total()


func get_unsettled_ticket_count() -> int:
	return unopened_tickets.size() + (1 if has_active_ticket else 0)


func set_has_active_ticket(active: bool) -> void:
	if has_active_ticket == active:
		return
	has_active_ticket = active
	EventBus.active_ticket_changed.emit(has_active_ticket)


func set_dispensing(dispensing: bool) -> void:
	if is_dispensing == dispensing:
		return
	is_dispensing = dispensing
	EventBus.machine_dispensing_changed.emit(is_dispensing)


func set_trash_count(count: int) -> void:
	var clamped: int = maxi(0, count)
	if trash_count == clamped:
		return
	trash_count = clamped
	EventBus.trash_count_changed.emit(trash_count)


func add_pity_trash_points(points: int) -> void:
	if points <= 0:
		return
	set_trash_count(trash_count + points)


func consume_pity_trash_points(points: int) -> int:
	if points <= 0 or trash_count <= 0:
		return 0
	var consumed: int = mini(points, trash_count)
	set_trash_count(trash_count - consumed)
	return consumed


func update_table_state(state: Dictionary) -> void:
	table_state = state.duplicate()
	EventBus.table_state_changed.emit(table_state)


func set_muted(muted: bool) -> void:
	if is_muted == muted:
		return
	is_muted = muted
	EventBus.audio_mute_changed.emit(is_muted)


func set_bgm_muted(muted: bool) -> void:
	if is_bgm_muted == muted:
		return
	is_bgm_muted = muted
	EventBus.bgm_mute_changed.emit(is_bgm_muted)


func set_test_mode(enabled: bool) -> void:
	if is_test_mode == enabled:
		return
	is_test_mode = enabled
	EventBus.test_mode_changed.emit(is_test_mode)


func toggle_test_mode() -> bool:
	set_test_mode(not is_test_mode)
	return is_test_mode


func debug_add_cash(amount: int) -> void:
	if amount <= 0:
		return
	add_cash(amount)


func debug_clear_cash(include_machine_credit: bool = true) -> void:
	if cash != 0:
		var delta: int = -cash
		cash = 0
		EventBus.money_changed.emit(cash, delta)
	if include_machine_credit and machine_credit != 0:
		machine_credit = 0
		EventBus.machine_credit_changed.emit(machine_credit)


func debug_unlock_all_game_modes() -> int:
	var newly_unlocked: int = 0
	for cfg: GameModeConfig in GameModeRegistry.get_all_modes():
		if cfg != null and unlock_game_mode(cfg.mode_id):
			newly_unlocked += 1
	return newly_unlocked


func debug_max_all_upgrades(consumable_charges: int = 10) -> int:
	var target_charges: int = maxi(1, consumable_charges)
	var changed_count: int = 0
	for item: Catalog.ShopItemData in Catalog.get_all_items():
		if item == null:
			continue
		if item.item_type == Catalog.TYPE_CONSUMABLE:
			if item.item_id == Catalog.ID_DOUBLE_STAMP:
				if double_stamp_charges < target_charges:
					double_stamp_charges = target_charges
					changed_count += 1
					EventBus.upgrade_state_changed.emit(item.item_id, double_stamp_charges)
			elif item.item_id == Catalog.ID_NEAR_MISS_TAPE:
				if near_miss_tape_charges < target_charges:
					near_miss_tape_charges = target_charges
					changed_count += 1
					EventBus.upgrade_state_changed.emit(item.item_id, near_miss_tape_charges)
			elif item.item_id == Catalog.ID_SLOT_LUCKY_OIL:
				if slot_lucky_oil_charges < target_charges:
					slot_lucky_oil_charges = target_charges
					changed_count += 1
					EventBus.upgrade_state_changed.emit(item.item_id, slot_lucky_oil_charges)
			elif item.item_id == Catalog.ID_BJ_SLEEVE_SWAP:
				if bj_sleeve_swap_charges < target_charges:
					bj_sleeve_swap_charges = target_charges
					changed_count += 1
					EventBus.upgrade_state_changed.emit(item.item_id, bj_sleeve_swap_charges)
			else:
				var cur_val: int = get_upgrade_level(item.item_id)
				if cur_val < target_charges:
					owned_upgrades[item.item_id] = target_charges
					changed_count += 1
					EventBus.upgrade_state_changed.emit(item.item_id, target_charges)
		else:
			var cur_lv: int = get_upgrade_level(item.item_id)
			if cur_lv < item.max_level:
				owned_upgrades[item.item_id] = item.max_level
				if item.item_id == Catalog.ID_PITY_BOWL_UPGRADE:
					var spec: Dictionary = Catalog.get_pity_bowl_spec(item.max_level)
					pity_tickets_required = int(spec.get("tickets_required", PITY_TICKETS_REQUIRED))
				changed_count += 1
				EventBus.upgrade_state_changed.emit(item.item_id, item.max_level)
	if changed_count > 0:
		_restock_sold_out_vault_slots()
	return changed_count


func get_current_stage_config() -> Stages.StageTierConfig:
	return Stages.get_stage_config(current_stage)


func can_pay_stage_rent() -> bool:
	var cfg: Stages.StageTierConfig = get_current_stage_config()
	if cfg == null or cfg.rent_cost <= 0:
		return false
	return cash >= cfg.rent_cost


func pay_stage_rent() -> bool:
	if not can_pay_stage_rent():
		return false
	var cfg: Stages.StageTierConfig = get_current_stage_config()
	var net_delta: int = cfg.reward_cash - cfg.rent_cost
	cash += net_delta
	total_spent += cfg.rent_cost
	if cfg.reward_cash > 0:
		total_won += cfg.reward_cash
	if cfg.reward_double_stamps > 0:
		double_stamp_charges += cfg.reward_double_stamps
	if cfg.unlock_slot_max_bet > max_unlocked_slot_bet:
		max_unlocked_slot_bet = cfg.unlock_slot_max_bet
	if cfg.unlock_blackjack_max_bet > max_unlocked_blackjack_bet:
		max_unlocked_blackjack_bet = cfg.unlock_blackjack_max_bet
	stages_cleared += 1
	current_stage += 1

	EventBus.money_changed.emit(cash, net_delta)
	if cfg.reward_double_stamps > 0:
		EventBus.upgrade_state_changed.emit(Catalog.ID_DOUBLE_STAMP, double_stamp_charges)
	EventBus.stage_progressed.emit(current_stage, cfg.unlock_summary)
	return true


func get_unlocked_slot_bet_tiers() -> Array[int]:
	var tiers: Array[int] = []
	for tier: int in SlotMachineConfig.BET_TIERS:
		if tier <= max_unlocked_slot_bet:
			tiers.append(tier)
	if tiers.is_empty():
		tiers.append(SlotMachineConfig.DEFAULT_BET)
	return tiers


func is_slot_bet_unlocked(bet_amount: int) -> bool:
	return SlotMachineConfig.is_valid_bet(bet_amount) and bet_amount <= max_unlocked_slot_bet


func get_unlocked_blackjack_bet_tiers() -> Array[int]:
	var tiers: Array[int] = []
	for tier: int in BlackjackConfig.BET_TIERS:
		if tier <= max_unlocked_blackjack_bet:
			tiers.append(tier)
	if tiers.is_empty():
		tiers.append(BlackjackConfig.DEFAULT_BET)
	return tiers


func is_blackjack_bet_unlocked(bet_amount: int) -> bool:
	return BlackjackConfig.is_valid_bet(bet_amount) and bet_amount <= max_unlocked_blackjack_bet


func get_min_playable_bet_for_active_mode() -> int:
	if active_game_mode == GameModeRegistry.MODE_SLOT_MACHINE:
		return SlotMachineConfig.BET_TIERS[0]
	if active_game_mode == GameModeRegistry.MODE_TABLE_GAME:
		return BlackjackConfig.BET_TIERS[0]
	return 1


func is_bankrupt() -> bool:
	if not unopened_tickets.is_empty() or has_active_ticket or is_dispensing or is_slot_spinning or is_blackjack_playing:
		return false
	if has_pending_vouchers() or trash_count >= pity_tickets_required:
		return false
	if machine_credit >= get_min_playable_bet_for_active_mode():
		return false
	return cash < 10


func reset_game(starting_cash: int = DEFAULT_STARTING_CASH) -> void:
	clear_station_buffer()
	is_vault_opening = false
	cash = maxi(1, starting_cash)
	machine_credit = 0
	total_spent = 0
	total_won = 0
	tickets_opened_count = 0
	unopened_tickets.clear()
	pending_win_tickets.clear()
	pending_vouchers.clear()
	_next_voucher_id = 1
	has_active_ticket = false
	is_dispensing = false
	is_slot_spinning = false
	slot_spins_count = 0
	slot_wins_count = 0
	slot_best_win = 0
	slot_total_tito_issued = 0
	slot_state.clear()
	is_blackjack_playing = false
	bj_rounds_count = 0
	bj_wins_count = 0
	bj_best_win = 0
	bj_total_chips_issued = 0
	blackjack_state.clear()
	trash_count = 0
	pity_tickets_required = PITY_TICKETS_REQUIRED
	table_state.clear()
	unlocked_game_modes = [GameModeRegistry.MODE_PULL_TAB]
	active_game_mode = GameModeRegistry.MODE_PULL_TAB
	is_mode_switching = false
	active_game_id = Catalog.GAME_ID_PULL_TAB
	owned_upgrades.clear()
	double_stamp_charges = 0
	near_miss_tape_charges = 0
	slot_lucky_oil_charges = 0
	bj_sleeve_swap_charges = 0
	loss_streak = 0
	is_vault_open = false
	is_license_rack_open = false
	is_test_mode = false
	current_stage = 1
	stages_cleared = 0
	max_unlocked_slot_bet = Stages.DEFAULT_SLOT_MAX_BET
	max_unlocked_blackjack_bet = Stages.DEFAULT_BLACKJACK_MAX_BET
	last_cashout_bonus = 0
	last_cashout_dice_result.clear()
	last_bill_bonus_credit = 0
	_vault_bottom_slots_by_mode.clear()
	_vault_top_slots.clear()
	_vault_hovered_item_id = ""
	_vault_restock_pending = false
	shop_refresh_count = 0
	_speed_cutter_crit_roll_override = -1.0
	_near_miss_tape_roll_override = -1.0
	_cashout_dice_roll_override = -1.0
	_slot_turbo_crit_roll_override = -1.0
	current_station = "machine"

	EventBus.game_reset.emit()
	EventBus.test_mode_changed.emit(false)
	EventBus.vault_shop_toggled.emit(false)
	EventBus.license_rack_toggled.emit(false)
	for item: Catalog.ShopItemData in Catalog.get_all_items():
		EventBus.upgrade_state_changed.emit(item.item_id, 0)
	EventBus.loss_streak_changed.emit(0)
	EventBus.active_game_changed.emit(active_game_id)
	EventBus.game_mode_changed.emit(active_game_mode)
	_sync_vault_shop_slots()
	EventBus.active_ticket_changed.emit(false)
	EventBus.machine_dispensing_changed.emit(false)
	EventBus.trash_count_changed.emit(0)
	EventBus.money_changed.emit(cash, 0)
	EventBus.machine_credit_changed.emit(machine_credit)
	EventBus.station_changed.emit("machine")
	EventBus.toast_requested.emit("已满血重开！初始本金 $%d，祝你好运！" % cash, "normal")
