extends Node

const Catalog = preload("res://scripts/core/shop_catalog.gd")

const DEFAULT_STARTING_CASH: int = 100
const PITY_TICKETS_REQUIRED: int = 40

var cash: int = DEFAULT_STARTING_CASH
var machine_credit: int = 0
var total_spent: int = 0
var total_won: int = 0
var tickets_opened_count: int = 0
var unopened_tickets: Array[TicketData] = []
var pending_win_tickets: Array[TicketData] = []

var current_station: String = "machine"
var has_active_ticket: bool = false
var is_dispensing: bool = false
var trash_count: int = 0
var pity_tickets_required: int = PITY_TICKETS_REQUIRED
var table_state: Dictionary = {}
var is_muted: bool = false

## 黑市保险柜商店与升级状态
var owned_upgrades: Dictionary = {}
var double_stamp_charges: int = 0
var is_vault_open: bool = false
var last_cashout_bonus: int = 0


func _ready() -> void:
	EventBus.station_changed.connect(_on_station_changed)
	EventBus.vault_shop_toggled.connect(_on_vault_shop_toggled)
	var master_idx: int = AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, is_muted)


func _on_station_changed(station_name: String) -> void:
	current_station = station_name


func _on_vault_shop_toggled(is_open: bool) -> void:
	is_vault_open = is_open


func add_cash(amount: int) -> void:
	if amount == 0:
		return
	cash += amount
	EventBus.money_changed.emit(cash, amount)


func insert_bill(amount: int) -> bool:
	if amount <= 0 or cash < amount:
		return false
	cash -= amount
	machine_credit += amount
	EventBus.money_changed.emit(cash, -amount)
	EventBus.machine_credit_changed.emit(machine_credit)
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


func register_finished_ticket(ticket: TicketData) -> void:
	if ticket == null or ticket.is_registered or not ticket.is_fully_opened():
		return
	ticket.is_registered = true
	tickets_opened_count += 1
	var base_payout: int = ticket.recalculate_total_payout()
	if double_stamp_charges > 0:
		double_stamp_charges -= 1
		EventBus.upgrade_state_changed.emit(Catalog.ID_DOUBLE_STAMP, double_stamp_charges)
		if base_payout > 0:
			ticket.payout_multiplier = 2
			ticket.recalculate_total_payout()
			EventBus.toast_requested.emit(
				"狂热双倍印章生效！奖金 ×2 → $%d（剩余 %d 次）" % [ticket.total_payout, double_stamp_charges],
				"jackpot"
			)
	if ticket.total_payout > 0:
		pending_win_tickets.append(ticket)
	EventBus.ticket_finished.emit(ticket)


func get_vip_cashout_bonus(base_total: int) -> int:
	if base_total < Catalog.VIP_CASHOUT_THRESHOLD:
		return 0
	if not has_upgrade(Catalog.ID_VIP_CASHOUT_CARD):
		return 0
	return ceili(float(base_total) * Catalog.VIP_CASHOUT_BONUS_RATE)


func cash_out_all() -> int:
	last_cashout_bonus = 0
	if pending_win_tickets.is_empty():
		return 0
	var base_total: int = 0
	var ticket_count: int = pending_win_tickets.size()
	for ticket: TicketData in pending_win_tickets:
		base_total += ticket.total_payout
	pending_win_tickets.clear()
	var bonus: int = get_vip_cashout_bonus(base_total)
	last_cashout_bonus = bonus
	var total_amount: int = base_total + bonus
	if total_amount > 0:
		total_won += total_amount
		add_cash(total_amount)
	EventBus.winning_tickets_cashed.emit(total_amount, ticket_count)
	return total_amount


func get_upgrade_level(item_id: String) -> int:
	if item_id == Catalog.ID_DOUBLE_STAMP:
		return double_stamp_charges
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
	var total: int = 0
	for ticket: TicketData in pending_win_tickets:
		if ticket != null and ticket.total_payout > 0:
			total += ticket.total_payout
	return total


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


func update_table_state(state: Dictionary) -> void:
	table_state = state.duplicate()
	EventBus.table_state_changed.emit(table_state)


func set_muted(muted: bool) -> void:
	var master_idx: int = AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, muted)
	if is_muted == muted:
		return
	is_muted = muted
	EventBus.audio_mute_changed.emit(is_muted)


func is_bankrupt() -> bool:
	return (
		cash <= 0
		and machine_credit <= 0
		and unopened_tickets.is_empty()
		and pending_win_tickets.is_empty()
		and not has_active_ticket
		and not is_dispensing
		and trash_count < maxi(1, pity_tickets_required)
	)


func reset_game(starting_cash: int = DEFAULT_STARTING_CASH) -> void:
	cash = maxi(1, starting_cash)
	machine_credit = 0
	total_spent = 0
	total_won = 0
	tickets_opened_count = 0
	unopened_tickets.clear()
	pending_win_tickets.clear()
	has_active_ticket = false
	is_dispensing = false
	trash_count = 0
	pity_tickets_required = PITY_TICKETS_REQUIRED
	table_state.clear()
	owned_upgrades.clear()
	double_stamp_charges = 0
	is_vault_open = false
	last_cashout_bonus = 0
	current_station = "machine"

	EventBus.game_reset.emit()
	EventBus.vault_shop_toggled.emit(false)
	for item: Catalog.ShopItemData in Catalog.get_all_items():
		EventBus.upgrade_state_changed.emit(item.item_id, 0)
	EventBus.active_ticket_changed.emit(false)
	EventBus.machine_dispensing_changed.emit(false)
	EventBus.trash_count_changed.emit(0)
	EventBus.money_changed.emit(cash, 0)
	EventBus.machine_credit_changed.emit(machine_credit)
	EventBus.station_changed.emit("machine")
	EventBus.toast_requested.emit("已满血重开！初始本金 $%d，祝你好运！" % cash, "normal")
