extends RefCounted
class_name BlackjackHand

## 21 点单手牌数据结构与精确点数评估（支持软硬 A 切换、Natural Blackjack 与可分对子判定）。

const Cfg = preload("res://scripts/core/blackjack_config.gd")

const OUTCOME_NONE: String = ""
const OUTCOME_BLACKJACK: String = "blackjack"
const OUTCOME_WIN: String = "win"
const OUTCOME_PUSH: String = "push"
const OUTCOME_LOSE: String = "lose"
const OUTCOME_BUST: String = "bust"

var cards: Array[Dictionary] = []
var bet: int = 0
var is_split_hand: bool = false
var is_doubled: bool = false
var is_stood: bool = false
var is_busted: bool = false
var sleeve_swapped: bool = false
var magnetic_triggered: bool = false

var outcome: String = OUTCOME_NONE
var base_return: int = 0
var net_profit: int = 0
var final_payout: int = 0


func _init(p_bet: int = 0, p_is_split: bool = false) -> void:
	bet = maxi(0, p_bet)
	is_split_hand = p_is_split


func add_card(card: Dictionary) -> void:
	cards.append({
		"rank": clampi(int(card.get("rank", 1)), 1, 13),
		"suit": clampi(int(card.get("suit", 0)), 0, 3),
	})


func duplicate_cards() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for c: Dictionary in cards:
		copy.append(c.duplicate())
	return copy


static func evaluate_cards(card_list: Array) -> Dictionary:
	var total: int = 0
	var ace_count: int = 0
	for item: Variant in card_list:
		if not (item is Dictionary):
			continue
		var rank: int = clampi(int((item as Dictionary).get("rank", 1)), 1, 13)
		if rank == 1:
			ace_count += 1
			total += 11
		elif rank >= 10:
			total += 10
		else:
			total += rank
	var soft_aces: int = ace_count
	while total > 21 and soft_aces > 0:
		total -= 10
		soft_aces -= 1
	return {
		"total": total,
		"is_soft": soft_aces > 0 and total <= 21,
	}


func get_total() -> int:
	var eval: Dictionary = evaluate_cards(cards)
	return int(eval["total"])


func is_soft() -> bool:
	var eval: Dictionary = evaluate_cards(cards)
	return bool(eval["is_soft"])


func is_bust() -> bool:
	return get_total() > 21


## Natural Blackjack 仅限未分牌起手 2 张即达 21 点；分牌后的 21 点按普通 21 点 1:1 结算。
func is_natural_blackjack() -> bool:
	return cards.size() == 2 and not is_split_hand and get_total() == 21


## 成对判定：起手两张点数相同（含同为 10 点牌如 10/J/Q/K 互配，符合赌场标准分牌规则）。
func is_pair() -> bool:
	if cards.size() != 2:
		return false
	var r0: int = int(cards[0].get("rank", 0))
	var r1: int = int(cards[1].get("rank", 0))
	if r0 == r1:
		return true
	return r0 >= 10 and r1 >= 10


func get_score_label(hide_hole: bool = false) -> String:
	if cards.is_empty():
		return "–"
	if hide_hole and cards.size() >= 2:
		var up_rank: int = int(cards[0].get("rank", 1))
		return "%d+?" % Cfg.get_card_base_points(up_rank)
	if is_natural_blackjack():
		return "BJ!"
	var total: int = get_total()
	if total > 21:
		return "BUST"
	if is_soft():
		return "S%d" % total
	return "%d" % total
