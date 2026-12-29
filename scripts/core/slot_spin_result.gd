extends RefCounted
class_name SlotSpinResult

## 3×3 机械老虎机单次旋转结果载体：记录三轴停止索引、3×3 矩阵、5 线中奖明细与全部黑市改机叠加结算状态。

var spin_uid: int = 0
var bet_amount: int = SlotMachineConfig.DEFAULT_BET
var line_bet: int = 1
var stop_indices: Array[int] = [0, 0, 0]
## grid[reel_index][row_index], row: 0=top, 1=mid, 2=bottom
var grid: Array[Array] = []
## 每项: {line_index, line_name, rows, payout, symbol_id, wild_count, multiplier, is_any_bar, is_jackpot}
var winning_lines: Array[Dictionary] = []

var is_near_miss: bool = false
var near_miss_lines: Array[int] = []
var near_miss_symbol: String = ""

## 黑市道具与全局增益结算追踪
var used_weighted_lever: bool = false
var wild_multiplier_used: int = 2
var used_magnetic_brake: bool = false
var used_heat_anneal: bool = false
var used_lucky_oil_respin: bool = false
var lucky_oil_original_stop_2: int = -1

var is_turbo_overclock: bool = false
var turbo_overclock_multiplier: float = 1.5
var cold_streak_stacks: int = 0
var cold_streak_multiplier: float = 1.0
var payout_multiplier: int = 1

var base_payout: int = 0
var total_payout: int = 0
var is_jackpot: bool = false
var is_registered: bool = false


func _init(p_uid: int = 0, p_bet: int = SlotMachineConfig.DEFAULT_BET) -> void:
	spin_uid = p_uid
	bet_amount = maxi(5, p_bet)
	line_bet = SlotMachineConfig.get_line_bet(bet_amount)


func has_win() -> bool:
	return total_payout > 0


func is_big_win() -> bool:
	return total_payout >= maxi(bet_amount * 10, 100) or is_jackpot


func recalculate_total_payout() -> void:
	var val: int = maxi(0, base_payout)
	if val <= 0:
		total_payout = 0
		return
	if is_turbo_overclock:
		val = ceili(float(val) * turbo_overclock_multiplier)
	if cold_streak_stacks > 0 and cold_streak_multiplier > 1.0:
		val = ceili(float(val) * cold_streak_multiplier)
	if payout_multiplier > 1:
		val *= payout_multiplier
	total_payout = val


func get_display_title() -> String:
	if is_jackpot:
		return "3×3 超级头奖"
	if winning_lines.size() >= 3:
		return "3×3 多线叠爆(%d线)" % winning_lines.size()
	if not winning_lines.is_empty():
		var best_sym: String = str(winning_lines[0].get("symbol_id", ""))
		var best_pay: int = -1
		for wl: Dictionary in winning_lines:
			var p: int = int(wl.get("payout", 0))
			if p > best_pay:
				best_pay = p
				best_sym = str(wl.get("symbol_id", ""))
		if best_sym == SlotMachineConfig.SYM_WILD_2X:
			return "老虎机·%dX百搭" % wild_multiplier_used
		return "老虎机·%s" % SlotMachineConfig.get_symbol_label(best_sym)
	return "3×3 老虎机"
