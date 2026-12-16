extends Node

signal money_changed(new_amount: int, delta: int)
signal machine_credit_changed(new_credit: int)
signal tickets_dispensed(tickets: Array)
signal ticket_window_opened(ticket: TicketData, window_index: int, window_payout: int, is_near_miss: bool)
signal ticket_finished(ticket: TicketData)
signal winning_tickets_cashed(total_amount: int, ticket_count: int)
signal deal_updated(column_index: int, remaining_tickets: int, remaining_jackpots: int)
## table, machine, cashout
signal station_changed(station_name: String)
## normal, win, jackpot, meme
signal toast_requested(message: String, style: String)
signal sfx_requested(sfx_name: String, pitch_scale: float)
