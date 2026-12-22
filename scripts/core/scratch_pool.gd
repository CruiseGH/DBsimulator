extends RefCounted
class_name ScratchDealPool

## 有限卷筒高面额刮刮乐奖池（严格守恒 + Fisher-Yates 洗牌）：
## 对齐 DealPool 接口，支持 2A 票仓扫描仪实时读取剩余头奖/RTP 与吸金磁铁优势抽卡。

const NUMBER_MIN: int = 1
const NUMBER_MAX: int = 59
const NEAR_MISS_SPOT_CHANCE: float = 0.26
const LOSING_EMPTY_HIGH_MULT_CHANCE: float = 0.22

static var _next_card_uid: int = 1

var _theme: ScratchThemes.ScratchThemeData
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _cards: Array[ScratchCardData] = []
var _winning_tiers: Dictionary = {}
var _remaining_prizes: Dictionary = {}
var _remaining_jackpots: int = 0
var _remaining_payout_total: int = 0


func _init(theme: ScratchThemes.ScratchThemeData, seed_override: int = -1) -> void:
	_theme = theme
	if seed_override >= 0:
		_rng.seed = seed_override
	else:
		_rng.randomize()
	reset_roll()


func get_theme() -> ScratchThemes.ScratchThemeData:
	return _theme


## 仅在还需要出票且当前卷已售罄时自动换新卷，恰好售罄时保留 0 库存。
## advantage_chance > 0 时启用吸金磁铁优势抽卡：额外检视卷内 1 张余卡择高抽出，严格保持整卷守恒。
func draw_cards(count: int, advantage_chance: float = 0.0) -> Array[ScratchCardData]:
	var drawn: Array[ScratchCardData] = []
	var clamped_adv: float = clampf(advantage_chance, 0.0, 1.0)
	for _i: int in range(count):
		if _cards.is_empty():
			reset_roll()
			if _cards.is_empty():
				break
		if clamped_adv > 0.0 and _cards.size() >= 2 and (clamped_adv >= 1.0 or _rng.randf() < clamped_adv):
			var top_idx: int = _cards.size() - 1
			var peek_idx: int = _rng.randi_range(0, top_idx - 1)
			if _cards[peek_idx].total_payout > _cards[top_idx].total_payout:
				var swap_card: ScratchCardData = _cards[top_idx]
				_cards[top_idx] = _cards[peek_idx]
				_cards[peek_idx] = swap_card
		var card: ScratchCardData = _cards.pop_back()
		card.card_uid = _next_card_uid
		_next_card_uid += 1
		var tier: ScratchThemes.ScratchPrizeTier = _winning_tiers.get(card) as ScratchThemes.ScratchPrizeTier
		if tier != null:
			_remaining_prizes[tier.tier_name] = maxi(0, int(_remaining_prizes.get(tier.tier_name, 0)) - 1)
			_remaining_payout_total = maxi(0, _remaining_payout_total - tier.payout)
			if tier.is_jackpot:
				_remaining_jackpots = maxi(0, _remaining_jackpots - 1)
			_winning_tiers.erase(card)
		drawn.append(card)
	return drawn


func get_remaining_count() -> int:
	return _cards.size()


func get_remaining_jackpot_count() -> int:
	return _remaining_jackpots


func get_remaining_expected_rtp() -> float:
	if _theme == null or _cards.is_empty() or _theme.price <= 0:
		return 0.0
	var remaining_cost: float = float(_cards.size() * _theme.price)
	return (float(_remaining_payout_total) / remaining_cost) * 100.0


func get_remaining_prizes_summary() -> Dictionary:
	return _remaining_prizes.duplicate()


func reset_roll() -> void:
	_cards.clear()
	_winning_tiers.clear()
	_remaining_prizes.clear()
	_remaining_jackpots = 0
	_remaining_payout_total = 0

	if _theme == null or _theme.roll_size <= 0:
		push_error("ScratchDealPool 需要有效刮刮乐主题与正数卷容量")
		return

	var total_winners: int = 0
	for tier: ScratchThemes.ScratchPrizeTier in _theme.prize_tiers:
		if tier == null or tier.card_count < 0 or tier.payout <= 0:
			push_error("ScratchDealPool 奖级配置无效")
			return
		total_winners += tier.card_count
	if total_winners > _theme.roll_size:
		push_error("ScratchDealPool 中奖卡数量超过整卷容量")
		return

	for tier: ScratchThemes.ScratchPrizeTier in _theme.prize_tiers:
		_remaining_prizes[tier.tier_name] = int(_remaining_prizes.get(tier.tier_name, 0)) + tier.card_count
		_remaining_payout_total += tier.card_count * tier.payout
		if tier.is_jackpot:
			_remaining_jackpots += tier.card_count
		for _i: int in range(tier.card_count):
			var card: ScratchCardData = _make_card(tier)
			_winning_tiers[card] = tier
			_cards.append(card)

	while _cards.size() < _theme.roll_size:
		_cards.append(_make_card(null))

	# Fisher-Yates 洗牌
	for i: int in range(_cards.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: ScratchCardData = _cards[i]
		_cards[i] = _cards[j]
		_cards[j] = tmp


func _make_card(tier: ScratchThemes.ScratchPrizeTier) -> ScratchCardData:
	var card: ScratchCardData = ScratchCardData.new(0, _theme.theme_id, _theme.display_name, _theme.price)
	card.has_bonus_zone = _theme.has_bonus_zone
	card.has_multiplier_zone = _theme.has_multiplier_zone
	card.winning_numbers = _pick_distinct_numbers(_theme.winning_number_count, {})

	var win_set: Dictionary = {}
	for wn: int in card.winning_numbers:
		win_set[wn] = true

	if tier == null:
		_populate_losing_card(card, win_set)
	else:
		_populate_winning_card(card, tier, win_set)

	card.recalculate_total_payout()
	return card


func _populate_losing_card(card: ScratchCardData, win_set: Dictionary) -> void:
	card.bonus_prize = 0
	if card.has_multiplier_zone:
		# 未中奖卡偶尔出现 2X/5X/10X 空乘数制造强烈悬念，但因为匹配为 0 实际派奖仍严格为 $0
		if _theme.multiplier_options.size() > 1 and _rng.randf() < LOSING_EMPTY_HIGH_MULT_CHANCE:
			card.multiplier_value = _theme.multiplier_options[_rng.randi_range(1, _theme.multiplier_options.size() - 1)]
		else:
			card.multiplier_value = 1
	else:
		card.multiplier_value = 1

	var used_player_nums: Dictionary = {}
	for _i: int in range(_theme.player_spot_count):
		var want_near_miss: bool = _rng.randf() < NEAR_MISS_SPOT_CHANCE
		var num: int = -1
		var is_near: bool = false
		if want_near_miss:
			num = _pick_near_miss_number(card.winning_numbers, win_set, used_player_nums)
			is_near = num >= NUMBER_MIN
		if num < NUMBER_MIN:
			num = _pick_non_winning_number(win_set, used_player_nums)
			is_near = _is_adjacent_to_any(num, card.winning_numbers)
		used_player_nums[num] = true
		var decoy_prize: int = _pick_decoy_prize(is_near)
		card.add_player_spot(num, decoy_prize, false, is_near)


func _populate_winning_card(
	card: ScratchCardData,
	tier: ScratchThemes.ScratchPrizeTier,
	win_set: Dictionary
) -> void:
	var target_payout: int = tier.payout
	var chosen_mult: int = 1
	var bonus_amount: int = 0
	var match_base_total: int = 0

	# 1) 若支持 BONUS 且本档位允许 BONUS，按一定比例采用纯 BONUS 速赢或 BONUS + 匹配混赢
	var use_bonus: bool = (
		card.has_bonus_zone
		and tier.allow_bonus
		and _rng.randf() < 0.32
	)

	if use_bonus:
		var pure_bonus: bool = target_payout <= 50 or _rng.randf() < 0.55
		if pure_bonus:
			bonus_amount = target_payout
			chosen_mult = _pick_losing_or_neutral_multiplier()
			match_base_total = 0
		else:
			var bonus_choices: Array[int] = [10, 20, 25, 50]
			var valid_bonuses: Array[int] = []
			for b: int in bonus_choices:
				if b < target_payout and (target_payout - b) >= _theme.price:
					valid_bonuses.append(b)
			if not valid_bonuses.is_empty():
				bonus_amount = valid_bonuses[_rng.randi_range(0, valid_bonuses.size() - 1)]
				var rem: int = target_payout - bonus_amount
				chosen_mult = _pick_dividing_multiplier(rem, tier.allowed_multipliers)
				match_base_total = rem / chosen_mult
			else:
				bonus_amount = target_payout
				chosen_mult = 1
				match_base_total = 0
	else:
		bonus_amount = 0
		chosen_mult = _pick_dividing_multiplier(target_payout, tier.allowed_multipliers)
		match_base_total = target_payout / chosen_mult

	card.bonus_prize = bonus_amount
	card.multiplier_value = chosen_mult if card.has_multiplier_zone else 1

	# 2) 将 match_base_total 自然拆分为 1~3 个中奖格，精确等于 match_base_total
	var split_prizes: Array[int] = _split_match_payout(match_base_total, mini(3, _theme.player_spot_count))
	var match_count: int = split_prizes.size()

	# 3) 随机选定哪些格子位置是中奖格
	var spot_indices: Array[int] = []
	for idx: int in range(_theme.player_spot_count):
		spot_indices.append(idx)
	for i: int in range(spot_indices.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: int = spot_indices[i]
		spot_indices[i] = spot_indices[j]
		spot_indices[j] = tmp

	var winning_spot_prizes: Dictionary = {}
	for k: int in range(match_count):
		winning_spot_prizes[spot_indices[k]] = split_prizes[k]

	var used_non_win_nums: Dictionary = {}
	for idx: int in range(_theme.player_spot_count):
		if winning_spot_prizes.has(idx):
			var wn: int = card.winning_numbers[_rng.randi_range(0, card.winning_numbers.size() - 1)]
			var prize_val: int = int(winning_spot_prizes[idx])
			card.add_player_spot(wn, prize_val, true, false)
		else:
			var want_near: bool = _rng.randf() < 0.22
			var num: int = -1
			var is_near: bool = false
			if want_near:
				num = _pick_near_miss_number(card.winning_numbers, win_set, used_non_win_nums)
				is_near = num >= NUMBER_MIN
			if num < NUMBER_MIN:
				num = _pick_non_winning_number(win_set, used_non_win_nums)
				is_near = _is_adjacent_to_any(num, card.winning_numbers)
			used_non_win_nums[num] = true
			card.add_player_spot(num, _pick_decoy_prize(is_near), false, is_near)


func _pick_dividing_multiplier(amount: int, allowed: Array[int]) -> int:
	if not _theme.has_multiplier_zone or amount <= 0:
		return 1
	var candidates: Array[int] = []
	for m: int in allowed:
		if m > 0 and amount % m == 0:
			var quotient: int = amount / m
			if quotient >= 5:
				candidates.append(m)
	if candidates.is_empty():
		for m: int in _theme.multiplier_options:
			if m > 0 and amount % m == 0 and (amount / m) >= 5:
				candidates.append(m)
	if candidates.is_empty():
		return 1
	# 优先略微偏向高乘数以凸显倍增王/黑金大满贯的爽感
	if candidates.size() > 1 and _rng.randf() < 0.65:
		return candidates[candidates.size() - 1]
	return candidates[_rng.randi_range(0, candidates.size() - 1)]


func _pick_losing_or_neutral_multiplier() -> int:
	if not _theme.has_multiplier_zone:
		return 1
	if _theme.multiplier_options.size() > 1 and _rng.randf() < 0.30:
		return _theme.multiplier_options[_rng.randi_range(0, _theme.multiplier_options.size() - 1)]
	return 1


func _split_match_payout(total: int, max_parts: int) -> Array[int]:
	if total <= 0:
		return []
	if max_parts <= 1 or total < 10:
		return [total]
	# 大额单格直中更有视觉震撼，中小额适度拆分 2~3 格累加
	var roll: float = _rng.randf()
	if total >= 500 or roll < 0.55:
		return [total]
	if total % 10 == 0 and total >= 20 and max_parts >= 2 and roll < 0.85:
		var half_units: int = (total / 10)
		var a_units: int = _rng.randi_range(1, half_units - 1)
		return [a_units * 10, (half_units - a_units) * 10]
	if total % 5 == 0 and total >= 15 and max_parts >= 3:
		var units: int = total / 5
		var a: int = _rng.randi_range(1, maxi(1, units - 2))
		var b: int = _rng.randi_range(1, maxi(1, units - a - 1))
		var c: int = units - a - b
		if c >= 1:
			return [a * 5, b * 5, c * 5]
	return [total]


func _pick_distinct_numbers(count: int, forbidden: Dictionary) -> Array[int]:
	var result: Array[int] = []
	var seen: Dictionary = forbidden.duplicate()
	var safety: int = 0
	while result.size() < count and safety < 256:
		safety += 1
		var candidate: int = _rng.randi_range(NUMBER_MIN, NUMBER_MAX)
		if not seen.has(candidate):
			seen[candidate] = true
			result.append(candidate)
	result.sort()
	return result


func _pick_near_miss_number(
	win_nums: Array[int],
	win_set: Dictionary,
	used_nums: Dictionary
) -> int:
	var candidates: Array[int] = []
	for wn: int in win_nums:
		for delta: int in [-1, 1]:
			var cand: int = wn + delta
			if cand >= NUMBER_MIN and cand <= NUMBER_MAX and not win_set.has(cand) and not used_nums.has(cand):
				if not candidates.has(cand):
					candidates.append(cand)
	if candidates.is_empty():
		return -1
	return candidates[_rng.randi_range(0, candidates.size() - 1)]


func _pick_non_winning_number(win_set: Dictionary, used_nums: Dictionary) -> int:
	for _attempt: int in range(128):
		var cand: int = _rng.randi_range(NUMBER_MIN, NUMBER_MAX)
		if not win_set.has(cand) and not used_nums.has(cand):
			return cand
	for cand: int in range(NUMBER_MIN, NUMBER_MAX + 1):
		if not win_set.has(cand) and not used_nums.has(cand):
			return cand
	return NUMBER_MIN


func _is_adjacent_to_any(num: int, win_nums: Array[int]) -> bool:
	for wn: int in win_nums:
		if absi(num - wn) == 1:
			return true
	return false


func _pick_decoy_prize(is_near_miss: bool) -> int:
	if _theme.decoy_prizes.is_empty():
		return _theme.price
	var size: int = _theme.decoy_prizes.size()
	if is_near_miss and size >= 3 and _rng.randf() < 0.65:
		# 擦肩号更常搭配诱人高额数字制造心跳悬念
		return _theme.decoy_prizes[_rng.randi_range(size / 2, size - 1)]
	return _theme.decoy_prizes[_rng.randi_range(0, size - 1)]
