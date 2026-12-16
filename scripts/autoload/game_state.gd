extends Node

var cash: int = 100
var machine_credit: int = 0
var total_spent: int = 0
var total_won: int = 0
var tickets_opened_count: int = 0
var unopened_tickets: Array[TicketData] = []
var pending_win_tickets: Array[TicketData] = []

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
