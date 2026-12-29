extends RefCounted
class_name DealPool

const NEAR_MISS_CHANCE: float = 0.28

static var _next_ticket_uid: int = 1

var _theme: TicketThemeData
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _tickets: Array[TicketData] = []
var _winning_tiers: Dictionary = {}
var _remaining_prizes: Dictionary = {}
var _remaining_jackpots: int = 0
var _remaining_payout_total: int = 0
var _symbols: Array[String] = []
var _high_symbol_index: int = 0

func _init(theme: TicketThemeData) -> void:
	_theme = theme
	reset_box()

## 仅在还需要出票时补盒，恰好售罄时保留零库存。
## advantage_chance > 0 时启用吸金磁铁优势抽牌：额外检视盒内 1 张余票并择高抽出，严格保持票盒守恒。
func draw_tickets(count: int, advantage_chance: float = 0.0) -> Array[TicketData]:
	var drawn: Array[TicketData] = []
	var clamped_adv: float = clampf(advantage_chance, 0.0, 1.0)
	for _i: int in range(count):
		if _tickets.is_empty():
			reset_box()
			if _tickets.is_empty():
				break
		var compared: bool = clamped_adv > 0.0 and _tickets.size() >= 2 and (clamped_adv >= 1.0 or _rng.randf() < clamped_adv)
		if compared:
			var top_idx: int = _tickets.size() - 1
			var peek_idx: int = _rng.randi_range(0, top_idx - 1)
			if _tickets[peek_idx].total_payout > _tickets[top_idx].total_payout:
				var swapped: TicketData = _tickets[top_idx]
				_tickets[top_idx] = _tickets[peek_idx]
				_tickets[peek_idx] = swapped
		var ticket: TicketData = _tickets.pop_back()
		ticket.magnet_compared = compared
		# 按出票顺序编号，避免编号泄露洗牌前的奖级。
		ticket.ticket_uid = _next_ticket_uid
		_next_ticket_uid += 1
		var tier: PrizeTier = _winning_tiers.get(ticket)
		if tier != null:
			_remaining_prizes[_tier_key(tier)] -= 1
			_remaining_payout_total = maxi(0, _remaining_payout_total - tier.payout)
			if tier.is_jackpot:
				_remaining_jackpots -= 1
			_winning_tiers.erase(ticket)
		drawn.append(ticket)
	return drawn

func get_remaining_count() -> int:
	return _tickets.size()

## 键为奖项名称（未命名时用符号 ID），售罄的奖项保留为 0。
func get_remaining_prizes_summary() -> Dictionary:
	return _remaining_prizes.duplicate()

func get_remaining_jackpot_count() -> int:
	return _remaining_jackpots

## 返回当前票盒剩余票的实时理论返还率百分比（如 95.0 表示 95.0%）。
func get_remaining_expected_rtp() -> float:
	if _theme == null or _tickets.is_empty() or _theme.price <= 0:
		return 0.0
	var remaining_cost: float = float(_tickets.size() * _theme.price)
	return (float(_remaining_payout_total) / remaining_cost) * 100.0

func reset_box() -> void:
	_tickets.clear()
	_winning_tiers.clear()
	_remaining_prizes.clear()
	_remaining_jackpots = 0
	_remaining_payout_total = 0
	if not _prepare_theme():
		return

	for tier: PrizeTier in _theme.prize_tiers:
		var key: String = _tier_key(tier)
		_remaining_prizes[key] = int(_remaining_prizes.get(key, 0)) + tier.ticket_count
		_remaining_payout_total += tier.ticket_count * tier.payout
		if tier.is_jackpot:
			_remaining_jackpots += tier.ticket_count
		for _i: int in range(tier.ticket_count):
			var ticket: TicketData = _make_ticket(tier)
			_winning_tiers[ticket] = tier
			_tickets.append(ticket)
	while _tickets.size() < _theme.total_tickets:
		_tickets.append(_make_ticket(null))

	# Fisher-Yates，每次从尚未固定的区间等概率选一张。
	for i: int in range(_tickets.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var swap: TicketData = _tickets[i]
		_tickets[i] = _tickets[j]
		_tickets[j] = swap

func _tier_key(tier: PrizeTier) -> String:
	return tier.tier_name if not tier.tier_name.is_empty() else tier.symbol_id

func _prepare_theme() -> bool:
	if _theme == null or _theme.total_tickets <= 0:
		push_error("DealPool 需要有效票种和正数票量")
		return false
	_symbols.clear()
	for symbol: String in _theme.symbols:
		if not symbol.is_empty() and not _symbols.has(symbol):
			_symbols.append(symbol)
	_high_symbol_index = 0
	var highest: int = 0
	var winners: int = 0
	for tier: PrizeTier in _theme.prize_tiers:
		if tier == null or tier.ticket_count < 0 or tier.payout <= 0 or not _symbols.has(tier.symbol_id):
			push_error("DealPool 奖项的张数、金额或符号无效")
			return false
		winners += tier.ticket_count
		if tier.payout > highest:
			highest = tier.payout
			_high_symbol_index = _symbols.find(tier.symbol_id)
	if winners > _theme.total_tickets:
		push_error("DealPool 中奖张数超过整盒票量")
		return false
	if _symbols.size() < 2 and winners < _theme.total_tickets * _theme.window_count:
		push_error("DealPool 未中奖窗口至少需要两种不同符号")
		return false
	return true

func _make_ticket(tier: PrizeTier) -> TicketData:
	var ticket: TicketData = TicketData.new(0, _theme.theme_id, _theme.price)
	var winning_index: int = -1
	if tier != null:
		winning_index = _rng.randi_range(0, _theme.window_count - 1)
	for i: int in range(_theme.window_count):
		if i == winning_index:
			var symbol: String = tier.symbol_id
			ticket.add_window([symbol, symbol, symbol], tier.payout)
		else:
			_add_losing_window(ticket)
	return ticket

func _add_losing_window(ticket: TicketData) -> void:
	var size: int = _symbols.size()
	var near_miss: bool = _rng.randf() < NEAR_MISS_CHANCE
	var first: int = _high_symbol_index if near_miss else _rng.randi_range(0, size - 1)
	# 用非零偏移选出不同符号，普通行的前两列也不会意外形成听牌。
	var other: int = (first + _rng.randi_range(1, size - 1)) % size
	var second: int = first if near_miss else other
	var third: int = other if near_miss else _rng.randi_range(0, size - 1)
	ticket.add_window([_symbols[first], _symbols[second], _symbols[third]], 0, near_miss)
