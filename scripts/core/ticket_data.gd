extends RefCounted
class_name TicketData

var ticket_uid: int = 0
var theme_id: String = ""
var price: int = 0
var windows: Array[Dictionary] = []
var total_payout: int = 0
var payout_multiplier: int = 1
var magnet_compared: bool = false
var is_near_miss_patched: bool = false
var near_miss_tape_payout: int = 0
var is_precision_cut: bool = false
var precision_cut_multiplier: float = 1.5
var cold_streak_stacks: int = 0
var cold_streak_multiplier: float = 1.0
var is_registered: bool = false

func _init(uid: int = 0, ticket_theme_id: String = "", ticket_price: int = 0) -> void:
	ticket_uid = uid
	theme_id = ticket_theme_id
	price = ticket_price

func add_window(symbols: Array[String], payout: int = 0, near_miss: bool = false) -> void:
	if symbols.size() != 3 or payout < 0 or windows.size() >= 5:
		return
	var window_symbols: Array[String] = symbols.duplicate()
	window_symbols.make_read_only()
	windows.append({
		"symbols": window_symbols,
		"payout": payout,
		"is_near_miss": near_miss,
		"is_opened": false,
	})
	total_payout += payout

func get_base_payout() -> int:
	var base_payout: int = 0
	for window: Dictionary in windows:
		base_payout += int(window.get("payout", 0))
	return base_payout

func has_near_miss() -> bool:
	for window: Dictionary in windows:
		if bool(window.get("is_near_miss", false)):
			return true
	return false

func recalculate_total_payout() -> int:
	var effective_base: int = get_base_payout()
	if effective_base == 0 and is_near_miss_patched and near_miss_tape_payout > 0:
		effective_base = near_miss_tape_payout
	if is_precision_cut and effective_base > 0:
		effective_base = ceili(float(effective_base) * precision_cut_multiplier)
	if cold_streak_stacks > 0 and effective_base > 0:
		effective_base = (effective_base * (10 + cold_streak_stacks) + 9) / 10
	total_payout = effective_base * maxi(1, payout_multiplier)
	return total_payout

func is_fully_opened() -> bool:
	if windows.is_empty():
		return false
	for window: Dictionary in windows:
		if not bool(window.get("is_opened", false)):
			return false
	return true
