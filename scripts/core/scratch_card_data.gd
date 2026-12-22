extends RefCounted
class_name ScratchCardData

## 单张高面额刮刮卡数据结构：存储中奖号码、我的号码格、BONUS 速赢区、乘数区及全局道具结算状态。

var card_uid: int = 0
var theme_id: String = ""
var display_title: String = ""
var price: int = 5

var winning_numbers: Array[int] = []
var winning_numbers_revealed: bool = false

## 每格格式：{ "number": int, "prize": int, "is_match": bool, "is_near_miss": bool, "is_revealed": bool }
var player_spots: Array[Dictionary] = []

var has_bonus_zone: bool = false
var bonus_prize: int = 0
var bonus_revealed: bool = false

var has_multiplier_zone: bool = false
var multiplier_value: int = 1
var multiplier_revealed: bool = false

var base_payout: int = 0
var cold_streak_stacks: int = 0
var cold_streak_multiplier: float = 1.0
var payout_multiplier: int = 1
var total_payout: int = 0
var is_registered: bool = false


func _init(
	p_uid: int = 0,
	p_theme_id: String = "",
	p_display_title: String = "",
	p_price: int = 5
) -> void:
	card_uid = p_uid
	theme_id = p_theme_id
	display_title = p_display_title
	price = maxi(1, p_price)


func add_player_spot(
	number: int,
	prize: int,
	is_match: bool,
	is_near_miss: bool = false
) -> void:
	player_spots.append({
		"number": number,
		"prize": maxi(0, prize),
		"is_match": is_match,
		"is_near_miss": is_near_miss,
		"is_revealed": false,
	})


## 按卡面真实匹配结果 + BONUS 速赢区 + 乘数区计算基础奖金。
## 规则：所有与顶部中奖号码匹配的「我的号码」格奖金之和 × 乘数区倍率 + BONUS 速赢区奖金。
func compute_base_payout() -> int:
	var match_sum: int = 0
	for spot: Dictionary in player_spots:
		if bool(spot.get("is_match", false)):
			match_sum += maxi(0, int(spot.get("prize", 0)))
	var mult: int = maxi(1, multiplier_value) if has_multiplier_zone else 1
	var bonus: int = maxi(0, bonus_prize) if has_bonus_zone else 0
	base_payout = match_sum * mult + bonus
	return base_payout


func recalculate_total_payout() -> int:
	var effective: int = compute_base_payout()
	if cold_streak_stacks > 0 and effective > 0:
		effective = (effective * (10 + cold_streak_stacks) + 9) / 10
	total_payout = effective * maxi(1, payout_multiplier)
	return total_payout


func get_matched_spot_count() -> int:
	var count: int = 0
	for spot: Dictionary in player_spots:
		if bool(spot.get("is_match", false)):
			count += 1
	return count


func has_near_miss() -> bool:
	for spot: Dictionary in player_spots:
		if bool(spot.get("is_near_miss", false)):
			return true
	return false


func is_fully_revealed() -> bool:
	if not winning_numbers_revealed:
		return false
	for spot: Dictionary in player_spots:
		if not bool(spot.get("is_revealed", false)):
			return false
	if has_bonus_zone and not bonus_revealed:
		return false
	if has_multiplier_zone and not multiplier_revealed:
		return false
	return true


func mark_all_revealed() -> void:
	winning_numbers_revealed = true
	for spot: Dictionary in player_spots:
		spot["is_revealed"] = true
	if has_bonus_zone:
		bonus_revealed = true
	if has_multiplier_zone:
		multiplier_revealed = true


func get_pity_points() -> int:
	if price >= 20:
		return 5
	if price >= 10:
		return 3
	if price >= 5:
		return 2
	return 1


func is_big_win() -> bool:
	return total_payout >= maxi(100, price * 10)


func is_mega_jackpot() -> bool:
	return total_payout >= 1000
