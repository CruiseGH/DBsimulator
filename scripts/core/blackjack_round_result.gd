extends RefCounted
class_name BlackjackRoundResult

## 黑市 21 点单局结算结果载体：汇总 1~2 手玩家手牌、庄家手牌、下注与基础返还、全馆黑市连携倍率与最终赔付。

var round_uid: int = 0
var player_hands: Array[BlackjackHand] = []
var dealer_hand: BlackjackHand = null

var total_bet: int = 0
var base_payout: int = 0
var total_payout: int = 0

## 全馆通用与 21 点专精连携追踪
var cold_streak_stacks: int = 0
var cold_streak_multiplier: float = 1.0
var payout_multiplier: int = 1
var golden_chip_applied: bool = false
var sleeve_swap_count: int = 0
var magnetic_trigger_count: int = 0
var uv_peek_used: bool = false
var is_registered: bool = false


func _init(p_uid: int = 0) -> void:
	round_uid = p_uid


func get_base_net_profit() -> int:
	return base_payout - total_bet


func get_net_profit() -> int:
	return total_payout - total_bet


func is_pure_win() -> bool:
	return base_payout > total_bet


func is_pure_push() -> bool:
	return total_bet > 0 and base_payout == total_bet


func is_full_loss() -> bool:
	return base_payout == 0 and total_bet > 0


func has_natural_blackjack() -> bool:
	for hand: BlackjackHand in player_hands:
		if hand != null and hand.outcome == BlackjackHand.OUTCOME_BLACKJACK:
			return true
	return false


func is_big_win() -> bool:
	if has_natural_blackjack():
		return true
	return total_payout >= maxi(total_bet * 3, 250)


## 统一按「本金不变，仅对净赢部分应用全馆连携倍率」重算最终赔付，杜绝平局或分牌对冲套利。
## - 连输加奖保险单：净赢按整数向上取整乘 (100 + stacks * 10) / 100
## - 狂热双倍印章：净赢 ×2
## - 非纯赢局（base_payout <= total_bet）：保持原返还额（平局退注 / 部分回本 / 全输 0）
func recalculate_total_payout() -> void:
	var safe_base: int = maxi(0, base_payout)
	if safe_base <= total_bet:
		total_payout = safe_base
		return

	var net: int = safe_base - total_bet
	if cold_streak_stacks > 0 and cold_streak_multiplier > 1.0:
		var pct: int = 100 + cold_streak_stacks * 10
		net = (net * pct + 99) / 100
	if payout_multiplier > 1:
		net *= payout_multiplier
	total_payout = total_bet + net


func get_display_title() -> String:
	if has_natural_blackjack():
		return "黑市 21 点 · BLACKJACK"
	if player_hands.size() >= 2:
		var win_hands: int = 0
		for hand: BlackjackHand in player_hands:
			if hand != null and (hand.outcome == BlackjackHand.OUTCOME_WIN or hand.outcome == BlackjackHand.OUTCOME_BLACKJACK):
				win_hands += 1
		if win_hands == 2:
			return "黑市 21 点 · 分牌双赢"
	if is_big_win():
		return "黑市 21 点 · 高额筹码"
	return "黑市 21 点 · 筹码赢局"
