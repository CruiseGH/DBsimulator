extends RefCounted
class_name BlackjackShoe

## 真实有限 6 副（312 张）牌靴：
## 严格保证全靴 312 张牌张守恒（包括磁控发牌靴择优放回与袖口藏牌器爆牌偷换），
## 并实时维护 Hi-Lo 真数、剩余高牌占比与切牌线自动重洗状态。

const Cfg = preload("res://scripts/core/blackjack_config.gd")
const Hand = preload("res://scripts/core/blackjack_hand.gd")

## 牌靴数组：末尾（back）为靴顶，最先发出。
var _cards: Array[Dictionary] = []
var _dealt_count: int = 0
var _running_count: int = 0
var _remaining_high_cards: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(p_rng: RandomNumberGenerator = null, seed_value: int = -1) -> void:
	if p_rng != null:
		_rng = p_rng
	elif seed_value >= 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()
	reset_and_shuffle()


func set_rng(p_rng: RandomNumberGenerator) -> void:
	if p_rng != null:
		_rng = p_rng


func set_seed(seed_value: int) -> void:
	_rng.seed = seed_value


func reset_and_shuffle() -> void:
	_cards.clear()
	for _deck: int in range(Cfg.DECK_COUNT):
		for suit: int in range(4):
			for rank: int in range(1, 14):
				_cards.append({"rank": rank, "suit": suit})
	# Fisher-Yates 洗牌
	for i: int in range(_cards.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: Dictionary = _cards[i]
		_cards[i] = _cards[j]
		_cards[j] = tmp
	_dealt_count = 0
	_running_count = 0
	_remaining_high_cards = Cfg.DECK_COUNT * 20


## 测试辅助：按「先发到后发」顺序直接指定当前剩余牌靴内容（同步重算 Hi-Lo 与高牌占比）。
func set_preset_cards_top_first(cards_top_first: Array) -> void:
	_cards.clear()
	for i: int in range(cards_top_first.size() - 1, -1, -1):
		var item: Variant = cards_top_first[i]
		if item is Dictionary:
			var d: Dictionary = item as Dictionary
			_cards.append({
				"rank": clampi(int(d.get("rank", 1)), 1, 13),
				"suit": clampi(int(d.get("suit", 0)), 0, 3),
			})
	_dealt_count = maxi(0, Cfg.SHOE_CAPACITY - _cards.size())
	_recompute_counts_from_remaining()


## 测试辅助：在保持当前完整牌靴牌张 100% 守恒的前提下，将指定牌按「先发到后发」次序移至靴顶。
func arrange_top_cards_conserving(desired_top_first: Array) -> bool:
	var extracted: Array[Dictionary] = []
	var working: Array[Dictionary] = _cards.duplicate()
	for item: Variant in desired_top_first:
		if not (item is Dictionary):
			return false
		var want_rank: int = clampi(int((item as Dictionary).get("rank", 1)), 1, 13)
		var has_suit: bool = (item as Dictionary).has("suit")
		var want_suit: int = clampi(int((item as Dictionary).get("suit", 0)), 0, 3)
		var found_idx: int = -1
		for idx: int in range(working.size() - 1, -1, -1):
			var c: Dictionary = working[idx]
			if int(c["rank"]) == want_rank and (not has_suit or int(c["suit"]) == want_suit):
				found_idx = idx
				break
		if found_idx < 0:
			return false
		extracted.append(working[found_idx])
		working.remove_at(found_idx)
	# 将 extracted 反向压回 working 末尾，使得 extracted[0] 位于靴顶最先发出
	for i: int in range(extracted.size() - 1, -1, -1):
		working.append(extracted[i])
	_cards = working
	_recompute_counts_from_remaining()
	return true


func _recompute_counts_from_remaining() -> void:
	# 任意标准 6 副牌靴全靴 Hi-Lo 之和恒为 0，因此已发牌的 running_count = -sum(剩余牌 Hi-Lo)
	var rem_hi_lo: int = 0
	var rem_high: int = 0
	for c: Dictionary in _cards:
		var r: int = int(c["rank"])
		rem_hi_lo += Cfg.get_hi_lo_value(r)
		if Cfg.is_high_card(r):
			rem_high += 1
	_running_count = -rem_hi_lo
	_remaining_high_cards = rem_high


func get_remaining_count() -> int:
	return _cards.size()


func get_dealt_count() -> int:
	return _dealt_count


func get_shoe_ratio() -> float:
	return clampf(float(_cards.size()) / float(Cfg.SHOE_CAPACITY), 0.0, 1.0)


func get_running_count() -> int:
	return _running_count


func get_true_count() -> int:
	var decks_remaining: float = maxf(0.5, float(_cards.size()) / float(Cfg.CARDS_PER_DECK))
	return roundi(float(_running_count) / decks_remaining)


func get_high_card_percent() -> int:
	if _cards.is_empty():
		return 0
	return clampi(roundi(float(_remaining_high_cards) * 100.0 / float(_cards.size())), 0, 100)


func needs_reshuffle() -> bool:
	return _cards.size() <= Cfg.CUT_CARD_REMAINING


func get_remaining_cards_snapshot() -> Array[Dictionary]:
	var snap: Array[Dictionary] = []
	for c: Dictionary in _cards:
		snap.append(c.duplicate())
	return snap


func _record_card_dealt(card: Dictionary) -> void:
	var r: int = int(card["rank"])
	_dealt_count += 1
	_running_count += Cfg.get_hi_lo_value(r)
	if Cfg.is_high_card(r):
		_remaining_high_cards = maxi(0, _remaining_high_cards - 1)


func draw_card() -> Dictionary:
	if _cards.is_empty():
		reset_and_shuffle()
	var card: Dictionary = _cards.pop_back()
	_record_card_dealt(card)
	return card.duplicate()


## 磁控发牌靴择优抽牌：
## 靴内剩 >= 2 张时窥视靴顶 2 张，对比加入 hand_cards 后的得分（不爆优先且越接近 21 越优；若均爆则取点数较小者）。
## 仅当第 2 张严格优于第 1 张时标记 triggered = true 并改发第 2 张，同时将第 1 张放回牌靴中，严格保持 312 张守恒。
func draw_magnetic_card(hand_cards: Array, custom_rng: RandomNumberGenerator = null) -> Dictionary:
	if _cards.size() < 2:
		return {"card": draw_card(), "triggered": false}

	var use_rng: RandomNumberGenerator = custom_rng if custom_rng != null else _rng
	var c1: Dictionary = _cards[_cards.size() - 1]
	var c2: Dictionary = _cards[_cards.size() - 2]
	var score1: int = _evaluate_candidate_score(hand_cards, c1)
	var score2: int = _evaluate_candidate_score(hand_cards, c2)

	if score2 > score1:
		# 发出第 2 张，将第 1 张放回牌靴（不销毁、不造牌）
		_cards.pop_back() # c1
		var chosen: Dictionary = _cards.pop_back() # c2
		var insert_idx: int = use_rng.randi_range(0, _cards.size())
		_cards.insert(insert_idx, c1)
		_record_card_dealt(chosen)
		return {"card": chosen.duplicate(), "triggered": true}

	# 第 1 张不劣于第 2 张：正常发出第 1 张，第 2 张留在靴顶
	var natural: Dictionary = _cards.pop_back()
	_record_card_dealt(natural)
	return {"card": natural.duplicate(), "triggered": false}


## 袖口藏牌器爆牌偷换：
## 当玩家刚拿到 busted_card 导致手牌 > 21 时，从剩余牌靴中搜索最佳替换牌（优先 <= 21 且最贴近 21；若全爆则取点数最小），
## 将选中牌移出牌靴并把 busted_card 塞回牌靴，同步修正 Hi-Lo 计数与高牌统计，严格守恒。
func swap_bust_card(hand_cards_before_bust: Array, busted_card: Dictionary) -> Dictionary:
	if _cards.is_empty():
		return {
			"ok": false,
			"new_card": busted_card.duplicate(),
			"rescued": false,
		}

	var best_idx: int = 0
	var best_score: int = -1000000
	for i: int in range(_cards.size()):
		var sc: int = _evaluate_candidate_score(hand_cards_before_bust, _cards[i])
		if sc > best_score:
			best_score = sc
			best_idx = i

	var new_card: Dictionary = _cards[best_idx]
	_cards.remove_at(best_idx)

	var returned_card: Dictionary = {
		"rank": clampi(int(busted_card.get("rank", 1)), 1, 13),
		"suit": clampi(int(busted_card.get("suit", 0)), 0, 3),
	}
	var insert_idx: int = _rng.randi_range(0, _cards.size())
	_cards.insert(insert_idx, returned_card)

	# 同步修正 Hi-Lo 与高牌统计（dealt_count 不变：出 1 进 1）
	var old_rank: int = int(returned_card["rank"])
	var new_rank: int = int(new_card["rank"])
	_running_count += Cfg.get_hi_lo_value(new_rank) - Cfg.get_hi_lo_value(old_rank)
	if Cfg.is_high_card(old_rank):
		_remaining_high_cards += 1
	if Cfg.is_high_card(new_rank):
		_remaining_high_cards = maxi(0, _remaining_high_cards - 1)

	var test_cards: Array = hand_cards_before_bust.duplicate()
	test_cards.append(new_card)
	var eval: Dictionary = Hand.evaluate_cards(test_cards)
	var rescued: bool = int(eval["total"]) <= 21
	return {
		"ok": true,
		"new_card": new_card.duplicate(),
		"rescued": rescued,
	}


## 候选牌评分函数（越大越优）：
## - 未爆（<= 21）：1000 + total * 10 + (1 if is_soft else 0)
## - 已爆（> 21）：-total * 10（爆得越少越优）
static func _evaluate_candidate_score(hand_cards: Array, candidate: Dictionary) -> int:
	var combined: Array = hand_cards.duplicate()
	combined.append(candidate)
	var eval: Dictionary = Hand.evaluate_cards(combined)
	var total: int = int(eval["total"])
	var soft: bool = bool(eval["is_soft"])
	if total <= 21:
		return 1000 + total * 10 + (1 if soft else 0)
	return -total * 10
