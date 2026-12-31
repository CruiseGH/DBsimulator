extends RefCounted
class_name BlackjackEngine

## 黑市 21 点纯逻辑状态机（与 3D 渲染完全解耦，100% 支持无头同步推演与单元测试）。
## 规则概要：6 副牌靴（切牌剩 <= 62 张开局前洗牌）、庄家软 17 停牌（S17）、
## Natural Blackjack 默认 3:2（赌王金筹 2:1）、成对分牌（分牌后 21 点按 1:1 计）、
## 普通加倍仅限起手 2 张未分牌（赌王金筹解锁任意手牌与分牌后加倍 DAS）。

const Cfg = preload("res://scripts/core/blackjack_config.gd")

enum Phase {
	IDLE,
	PLAYER_TURN,
	DEALER_TURN,
	SETTLED,
}

var shoe: BlackjackShoe
var phase: Phase = Phase.IDLE
var player_hands: Array[BlackjackHand] = []
var dealer_hand: BlackjackHand = null
var active_hand_index: int = 0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _options: Dictionary = {}
var _round_uid: int = 0
var _round_sleeve_swaps: int = 0
var _round_magnetic_triggers: int = 0
var _dealer_drawn_cards: Array[Dictionary] = []
var _last_result: BlackjackRoundResult = null
var _magnetic_roll_override: float = -1.0


func _init(seed_value: int = -1, p_shoe: BlackjackShoe = null) -> void:
	if seed_value >= 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()
	shoe = p_shoe if p_shoe != null else BlackjackShoe.new(_rng)


func set_seed(seed_value: int) -> void:
	_rng.seed = seed_value
	shoe.set_seed(seed_value)


func set_magnetic_roll_override(roll_value: float) -> void:
	_magnetic_roll_override = roll_value


func _roll_magnetic() -> float:
	if _magnetic_roll_override >= 0.0:
		return _magnetic_roll_override
	return _rng.randf()


func reset_shoe() -> void:
	shoe.reset_and_shuffle()


func reset_engine() -> void:
	phase = Phase.IDLE
	player_hands.clear()
	dealer_hand = null
	active_hand_index = 0
	_options.clear()
	_round_sleeve_swaps = 0
	_round_magnetic_triggers = 0
	_dealer_drawn_cards.clear()
	_last_result = null
	_magnetic_roll_override = -1.0
	shoe.reset_and_shuffle()


func get_active_hand_index() -> int:
	return active_hand_index


func get_active_hand() -> BlackjackHand:
	if active_hand_index < 0 or active_hand_index >= player_hands.size():
		return null
	return player_hands[active_hand_index]


func get_last_result() -> BlackjackRoundResult:
	return _last_result


func get_dealer_drawn_cards() -> Array[Dictionary]:
	return _dealer_drawn_cards.duplicate()


func get_dealer_visible_score(reveal_hole: bool) -> String:
	if dealer_hand == null or dealer_hand.cards.is_empty():
		return "–"
	return dealer_hand.get_score_label(not reveal_hole)


func has_golden_chip() -> bool:
	return bool(_options.get("has_golden_chip", false))


func has_uv_lamp() -> bool:
	return bool(_options.get("has_uv_lamp", false))


func set_sleeve_swap_enabled(enabled: bool) -> void:
	_options["sleeve_swap_enabled"] = enabled


func set_sleeve_swap_charges(charges: int) -> void:
	_options["sleeve_swap_charges"] = maxi(0, charges)


func can_hit() -> bool:
	if phase != Phase.PLAYER_TURN:
		return false
	var hand: BlackjackHand = get_active_hand()
	return hand != null and not hand.is_stood and not hand.is_busted


func can_stand() -> bool:
	if phase != Phase.PLAYER_TURN:
		return false
	var hand: BlackjackHand = get_active_hand()
	return hand != null and not hand.is_stood and not hand.is_busted


func can_double(available_credit: int) -> bool:
	if phase != Phase.PLAYER_TURN:
		return false
	var hand: BlackjackHand = get_active_hand()
	if hand == null or hand.is_stood or hand.is_busted or hand.is_doubled:
		return false
	if available_credit < hand.bet:
		return false
	if has_golden_chip():
		return true
	return hand.cards.size() == 2 and not hand.is_split_hand


func can_split(available_credit: int) -> bool:
	if phase != Phase.PLAYER_TURN:
		return false
	if player_hands.size() != 1:
		return false
	var hand: BlackjackHand = player_hands[0]
	if hand == null or hand.is_stood or hand.is_busted or hand.is_split_hand:
		return false
	return hand.is_pair() and available_credit >= hand.bet


## 开局：校验注额 -> 必要时切牌自动洗靴 -> 发 4 张初始牌（玩家 2 明，庄家 1 明 1 暗）。
## 若任意一方 Natural Blackjack，立即进入结算并封装结果（同时 resolve_dealer_and_settle 幂等返回该结果）。
func start_round(bet_amount: int, options: Dictionary = {}) -> Dictionary:
	if bet_amount <= 0:
		return {"ok": false, "reason": "invalid_bet"}
	if phase != Phase.IDLE and phase != Phase.SETTLED:
		return {"ok": false, "reason": "round_in_progress"}

	var reshuffled: bool = false
	if shoe.needs_reshuffle():
		shoe.reset_and_shuffle()
		reshuffled = true

	_round_uid += 1
	_options = options.duplicate()
	_round_sleeve_swaps = 0
	_round_magnetic_triggers = 0
	_dealer_drawn_cards.clear()
	_last_result = null

	var p_hand: BlackjackHand = BlackjackHand.new(bet_amount, false)
	dealer_hand = BlackjackHand.new(0, false)
	player_hands = [p_hand]
	active_hand_index = 0

	# 标准发牌次序：闲 1 -> 庄 1（明牌）-> 闲 2 -> 庄 2（暗牌）
	var p1: Dictionary = shoe.draw_card()
	var d1: Dictionary = shoe.draw_card()
	var p2: Dictionary = shoe.draw_card()
	var d2: Dictionary = shoe.draw_card()
	p_hand.add_card(p1)
	dealer_hand.add_card(d1)
	p_hand.add_card(p2)
	dealer_hand.add_card(d2)

	var player_bj: bool = p_hand.is_natural_blackjack()
	var dealer_bj: bool = dealer_hand.is_natural_blackjack()
	var immediate_settle: bool = player_bj or dealer_bj
	var result: BlackjackRoundResult = null

	if immediate_settle:
		p_hand.is_stood = true
		phase = Phase.DEALER_TURN
		result = resolve_dealer_and_settle()
	else:
		phase = Phase.PLAYER_TURN

	return {
		"ok": true,
		"round_uid": _round_uid,
		"reshuffled": reshuffled,
		"player_cards": [p1, p2],
		"dealer_cards": [d1, d2],
		"player_blackjack": player_bj,
		"dealer_blackjack": dealer_bj,
		"immediate_settle": immediate_settle,
		"result": result,
		"phase": phase,
	}


func hit() -> Dictionary:
	if not can_hit():
		return {"ok": false, "reason": "cannot_hit"}

	var hand_idx: int = active_hand_index
	var hand: BlackjackHand = player_hands[hand_idx]
	var draw_res: Dictionary = _draw_player_card(hand)
	var card: Dictionary = draw_res["card"] as Dictionary
	var mag_triggered: bool = bool(draw_res["magnetic_triggered"])

	hand.add_card(card)
	var swap_res: Dictionary = _try_sleeve_swap_if_bust(hand, card)
	var final_card: Dictionary = swap_res["new_card"] as Dictionary
	var total: int = hand.get_total()
	var busted: bool = total > 21
	var auto_stood: bool = false

	if busted:
		hand.is_busted = true
		hand.is_stood = true
		_advance_active_hand()
	elif total == 21:
		hand.is_stood = true
		auto_stood = true
		_advance_active_hand()

	return {
		"ok": true,
		"hand_index": hand_idx,
		"card": final_card,
		"original_card": card,
		"magnetic_triggered": mag_triggered,
		"sleeve_swapped": bool(swap_res["swapped"]),
		"sleeve_rescued": bool(swap_res["rescued"]),
		"hand_total": total,
		"busted": busted,
		"auto_stood": auto_stood,
		"phase": phase,
	}


func stand() -> Dictionary:
	if not can_stand():
		return {"ok": false, "reason": "cannot_stand"}
	var hand_idx: int = active_hand_index
	var hand: BlackjackHand = player_hands[hand_idx]
	hand.is_stood = true
	_advance_active_hand()
	return {
		"ok": true,
		"hand_index": hand_idx,
		"phase": phase,
	}


func double_down(available_credit: int = 999999999) -> Dictionary:
	if not can_double(available_credit):
		return {"ok": false, "reason": "cannot_double"}

	var hand_idx: int = active_hand_index
	var hand: BlackjackHand = player_hands[hand_idx]
	var extra_bet: int = hand.bet
	hand.bet += extra_bet
	hand.is_doubled = true

	var draw_res: Dictionary = _draw_player_card(hand)
	var card: Dictionary = draw_res["card"] as Dictionary
	var mag_triggered: bool = bool(draw_res["magnetic_triggered"])

	hand.add_card(card)
	var swap_res: Dictionary = _try_sleeve_swap_if_bust(hand, card)
	var final_card: Dictionary = swap_res["new_card"] as Dictionary
	var total: int = hand.get_total()
	var busted: bool = total > 21
	if busted:
		hand.is_busted = true
	hand.is_stood = true
	_advance_active_hand()

	return {
		"ok": true,
		"hand_index": hand_idx,
		"extra_bet": extra_bet,
		"card": final_card,
		"original_card": card,
		"magnetic_triggered": mag_triggered,
		"sleeve_swapped": bool(swap_res["swapped"]),
		"sleeve_rescued": bool(swap_res["rescued"]),
		"hand_total": total,
		"busted": busted,
		"phase": phase,
	}


func split(available_credit: int = 999999999) -> Dictionary:
	if not can_split(available_credit):
		return {"ok": false, "reason": "cannot_split"}

	var orig: BlackjackHand = player_hands[0]
	var extra_bet: int = orig.bet
	var left_hand: BlackjackHand = BlackjackHand.new(orig.bet, true)
	var right_hand: BlackjackHand = BlackjackHand.new(orig.bet, true)
	left_hand.add_card(orig.cards[0])
	right_hand.add_card(orig.cards[1])

	var left_new: Dictionary = shoe.draw_card()
	var right_new: Dictionary = shoe.draw_card()
	left_hand.add_card(left_new)
	right_hand.add_card(right_new)

	player_hands = [left_hand, right_hand]
	active_hand_index = 0

	# 分牌后若刚好 21 点，按普通 21 点自动停牌推进（不计 Natural Blackjack）
	if left_hand.get_total() == 21:
		left_hand.is_stood = true
		active_hand_index = 1
	if right_hand.get_total() == 21:
		right_hand.is_stood = true
		if left_hand.is_stood:
			phase = Phase.DEALER_TURN

	return {
		"ok": true,
		"extra_bet": extra_bet,
		"left_card": left_new,
		"right_card": right_new,
		"phase": phase,
	}


## 庄家翻暗牌 + 软 17 停牌（S17）补牌 + 逐手比点结算。已结算时幂等返回结果。
func resolve_dealer_and_settle() -> BlackjackRoundResult:
	if phase == Phase.SETTLED and _last_result != null:
		return _last_result
	if dealer_hand == null or player_hands.is_empty():
		return null

	var all_busted: bool = true
	for hand: BlackjackHand in player_hands:
		if not hand.is_bust():
			all_busted = false
			break

	var single_natural_bj: bool = player_hands.size() == 1 and player_hands[0].is_natural_blackjack()
	var dealer_natural_bj: bool = dealer_hand.is_natural_blackjack()

	_dealer_drawn_cards.clear()
	if not all_busted and not single_natural_bj and not dealer_natural_bj:
		# 庄家软 17 停牌（S17）：只要点数 < 17 就持续补牌，>= 17（含软 17）即停牌
		while dealer_hand.get_total() < 17:
			var drawn: Dictionary = shoe.draw_card()
			dealer_hand.add_card(drawn)
			_dealer_drawn_cards.append(drawn)

	var d_total: int = dealer_hand.get_total()
	var d_bust: bool = d_total > 21
	var golden_owned: bool = has_golden_chip()

	var result: BlackjackRoundResult = BlackjackRoundResult.new(_round_uid)
	result.dealer_hand = dealer_hand
	result.player_hands = player_hands.duplicate()
	result.sleeve_swap_count = _round_sleeve_swaps
	result.magnetic_trigger_count = _round_magnetic_triggers
	result.uv_peek_used = has_uv_lamp()

	var sum_bet: int = 0
	var sum_base_return: int = 0
	for hand: BlackjackHand in player_hands:
		sum_bet += hand.bet
		var p_total: int = hand.get_total()
		var p_bust: bool = p_total > 21
		var p_bj: bool = hand.is_natural_blackjack()

		if p_bust:
			hand.outcome = BlackjackHand.OUTCOME_BUST
			hand.base_return = 0
		elif p_bj and dealer_natural_bj:
			hand.outcome = BlackjackHand.OUTCOME_PUSH
			hand.base_return = hand.bet
		elif p_bj:
			hand.outcome = BlackjackHand.OUTCOME_BLACKJACK
			var bj_net: int = Cfg.get_blackjack_net_profit(hand.bet, golden_owned)
			hand.base_return = hand.bet + bj_net
			if golden_owned:
				result.golden_chip_applied = true
		elif dealer_natural_bj:
			hand.outcome = BlackjackHand.OUTCOME_LOSE
			hand.base_return = 0
		elif d_bust or p_total > d_total:
			hand.outcome = BlackjackHand.OUTCOME_WIN
			hand.base_return = hand.bet * 2
		elif p_total == d_total:
			hand.outcome = BlackjackHand.OUTCOME_PUSH
			hand.base_return = hand.bet
		else:
			hand.outcome = BlackjackHand.OUTCOME_LOSE
			hand.base_return = 0

		hand.final_payout = hand.base_return
		hand.net_profit = hand.base_return - hand.bet
		sum_base_return += hand.base_return

	result.total_bet = sum_bet
	result.base_payout = sum_base_return
	result.recalculate_total_payout()

	_last_result = result
	phase = Phase.SETTLED
	return result


func _draw_player_card(hand: BlackjackHand) -> Dictionary:
	var mag_chance: float = float(_options.get("magnetic_chance", 0.0))
	if mag_chance > 0.0 and _roll_magnetic() < mag_chance:
		var mag_res: Dictionary = shoe.draw_magnetic_card(hand.cards, _rng)
		var triggered: bool = bool(mag_res.get("triggered", false))
		if triggered:
			hand.magnetic_triggered = true
			_round_magnetic_triggers += 1
		return {
			"card": mag_res["card"] as Dictionary,
			"magnetic_triggered": triggered,
		}
	return {
		"card": shoe.draw_card(),
		"magnetic_triggered": false,
	}


func _try_sleeve_swap_if_bust(hand: BlackjackHand, drawn_card: Dictionary) -> Dictionary:
	if not hand.is_bust():
		return {"swapped": false, "new_card": drawn_card, "rescued": false}
	var enabled: bool = bool(_options.get("sleeve_swap_enabled", false))
	var charges: int = int(_options.get("sleeve_swap_charges", 0))
	if not enabled or charges <= 0:
		return {"swapped": false, "new_card": drawn_card, "rescued": false}

	var before_bust: Array[Dictionary] = hand.cards.slice(0, hand.cards.size() - 1)
	var swap_res: Dictionary = shoe.swap_bust_card(before_bust, drawn_card)
	if not bool(swap_res.get("ok", false)):
		return {"swapped": false, "new_card": drawn_card, "rescued": false}

	var new_card: Dictionary = swap_res["new_card"] as Dictionary
	hand.cards[hand.cards.size() - 1] = new_card.duplicate()
	_options["sleeve_swap_charges"] = charges - 1
	hand.sleeve_swapped = true
	_round_sleeve_swaps += 1
	return {
		"swapped": true,
		"new_card": new_card,
		"rescued": bool(swap_res.get("rescued", false)),
	}


func _advance_active_hand() -> void:
	for idx: int in range(active_hand_index + 1, player_hands.size()):
		if not player_hands[idx].is_stood and not player_hands[idx].is_busted:
			active_hand_index = idx
			return
	phase = Phase.DEALER_TURN
