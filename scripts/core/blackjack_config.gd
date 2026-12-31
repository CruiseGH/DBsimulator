extends RefCounted
class_name BlackjackConfig

## 黑市 21 点（执照 #03 黑市筹码桌）集中常量、赔付规则、保底碗积分与 Hi-Lo 算牌辅助。

const DECK_COUNT: int = 6
const CARDS_PER_DECK: int = 52
const SHOE_CAPACITY: int = DECK_COUNT * CARDS_PER_DECK # 312
const CUT_CARD_REMAINING: int = 62

const BET_TIERS: Array[int] = [25, 50, 100, 250, 500]
const DEFAULT_BET: int = 25
const DEFAULT_MAX_UNLOCKED_BET: int = 100

## 单局最终总赔付 >= $50 时，以高额赌场筹码凭证送往右槽兑奖台；< $50 或平局退注直接回滚至 machine_credit
const CASHOUT_CHIP_THRESHOLD: int = 50
const FORCE_RESHUFFLE_COST: int = 10

## Natural Blackjack 默认 3:2 净赢倍率（持有赌王金筹时升级为 2:1）
const BLACKJACK_PAYOUT_NUM: int = 3
const BLACKJACK_PAYOUT_DEN: int = 2
const BLACKJACK_GOLDEN_PAYOUT_NUM: int = 2
const BLACKJACK_GOLDEN_PAYOUT_DEN: int = 1

const RANK_LABELS: Array[String] = ["", "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const SUIT_SYMBOLS: Array[String] = ["♠", "♥", "♣", "♦"]


static func is_valid_bet(amount: int) -> bool:
	return BET_TIERS.has(amount)


## 计算 Natural Blackjack 的整数净赢额（不含返还本金）：
## - 普通 3:2：ceili(bet * 3 / 2)，例如 $25 -> 净赢 $38（总返还 $63），$50 -> 净赢 $75（总返还 $125）
## - 持有赌王金筹 2:1：bet * 2，例如 $25 -> 净赢 $50（总返还 $75）
static func get_blackjack_net_profit(bet: int, has_golden_chip: bool = false) -> int:
	var safe_bet: int = maxi(0, bet)
	if safe_bet <= 0:
		return 0
	if has_golden_chip:
		return safe_bet * BLACKJACK_GOLDEN_PAYOUT_NUM / BLACKJACK_GOLDEN_PAYOUT_DEN
	return (safe_bet * BLACKJACK_PAYOUT_NUM + BLACKJACK_PAYOUT_DEN - 1) / BLACKJACK_PAYOUT_DEN


## 全输局按本局总下注额累计保底碗积分（沿老虎机梯队向上平滑延展）
static func get_pity_points_for_bet(total_bet: int) -> int:
	if total_bet >= 500:
		return 50
	if total_bet >= 250:
		return 30
	if total_bet >= 100:
		return 15
	if total_bet >= 50:
		return 8
	return 4


## Hi-Lo 算牌权重：2..6 -> +1，7..9 -> 0，10/J/Q/K/A -> -1
static func get_hi_lo_value(rank: int) -> int:
	if rank >= 2 and rank <= 6:
		return 1
	if rank >= 7 and rank <= 9:
		return 0
	if rank == 1 or (rank >= 10 and rank <= 13):
		return -1
	return 0


static func is_high_card(rank: int) -> bool:
	return rank == 1 or (rank >= 10 and rank <= 13)


static func get_card_base_points(rank: int) -> int:
	if rank == 1:
		return 11
	if rank >= 10:
		return 10
	return clampi(rank, 2, 9)


static func format_card_short(rank: int, suit: int) -> String:
	var r: int = clampi(rank, 1, 13)
	var s: int = clampi(suit, 0, 3)
	return "%s%s" % [RANK_LABELS[r], SUIT_SYMBOLS[s]]
