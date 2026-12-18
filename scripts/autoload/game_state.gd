extends Node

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


func _ready() -> void:
	EventBus.station_changed.connect(_on_station_changed)
	var master_idx: int = AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, is_muted)


func _on_station_changed(station_name: String) -> void:
	current_station = station_name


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
	if ticket.recalculate_total_payout() > 0:
		pending_win_tickets.append(ticket)
	EventBus.ticket_finished.emit(ticket)


func cash_out_all() -> int:
	if pending_win_tickets.is_empty():
		return 0
	var total_amount: int = 0
	var ticket_count: int = pending_win_tickets.size()
	for ticket: TicketData in pending_win_tickets:
		total_amount += ticket.total_payout
	pending_win_tickets.clear()
	if total_amount > 0:
		total_won += total_amount
		add_cash(total_amount)
	EventBus.winning_tickets_cashed.emit(total_amount, ticket_count)
	return total_amount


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
	table_state.clear()
	current_station = "machine"

	EventBus.game_reset.emit()
	EventBus.active_ticket_changed.emit(false)
	EventBus.machine_dispensing_changed.emit(false)
	EventBus.trash_count_changed.emit(0)
	EventBus.money_changed.emit(cash, 0)
	EventBus.machine_credit_changed.emit(machine_credit)
	EventBus.station_changed.emit("machine")
	EventBus.toast_requested.emit("已满血重开！初始本金 $%d，祝你好运！" % cash, "normal")
