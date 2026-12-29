extends RefCounted
class_name SlotMachineEngine

## 3×3 五线机械老虎机核心数学与抽样引擎（纯逻辑无头安全，支持固定种子单元测试与黑市道具优势判定）。

const Cfg = preload("res://scripts/core/slot_machine_config.gd")

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _next_spin_uid: int = 1
var _magnetic_brake_roll_override: float = -1.0
var _lucky_oil_hit_roll_override: float = -1.0
var _forced_stops: Array[int] = []


func _init(seed_value: int = -1) -> void:
	if seed_value >= 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()


func set_seed(seed_value: int) -> void:
	_rng.seed = seed_value


func set_magnetic_brake_roll_override(roll_val: float) -> void:
	_magnetic_brake_roll_override = roll_val


func set_lucky_oil_hit_roll_override(roll_val: float) -> void:
	_lucky_oil_hit_roll_override = roll_val


func set_forced_stops(stops: Array[int]) -> void:
	_forced_stops = stops.duplicate()


func clear_forced_stops() -> void:
	_forced_stops.clear()


func _roll_unit() -> float:
	return _rng.randf()


func _roll_brake_unit() -> float:
	if _magnetic_brake_roll_override >= 0.0:
		return _magnetic_brake_roll_override
	return _rng.randf()


func _roll_oil_unit() -> float:
	if _lucky_oil_hit_roll_override >= 0.0:
		return _lucky_oil_hit_roll_override
	return _rng.randf()


func _random_stops() -> Array[int]:
	if _forced_stops.size() == Cfg.REEL_COUNT:
		var forced: Array[int] = [
			posmod(_forced_stops[0], Cfg.REEL_STOP_COUNT),
			posmod(_forced_stops[1], Cfg.REEL_STOP_COUNT),
			posmod(_forced_stops[2], Cfg.REEL_STOP_COUNT),
		]
		_forced_stops.clear()
		return forced
	return [
		_rng.randi_range(0, Cfg.REEL_STOP_COUNT - 1),
		_rng.randi_range(0, Cfg.REEL_STOP_COUNT - 1),
		_rng.randi_range(0, Cfg.REEL_STOP_COUNT - 1),
	]


## 依据指定三轴停止索引构建并完整评估一次旋转结果。
func evaluate_stops(
	stops: Array[int],
	bet_amount: int,
	use_weighted_lever: bool = false
) -> SlotSpinResult:
	var uid: int = _next_spin_uid
	_next_spin_uid += 1
	var res: SlotSpinResult = SlotSpinResult.new(uid, bet_amount)
	res.used_weighted_lever = use_weighted_lever
	res.wild_multiplier_used = 3 if use_weighted_lever else 2
	res.stop_indices = [
		posmod(stops[0], Cfg.REEL_STOP_COUNT),
		posmod(stops[1], Cfg.REEL_STOP_COUNT),
		posmod(stops[2], Cfg.REEL_STOP_COUNT),
	]

	res.grid.clear()
	for r: int in range(Cfg.REEL_COUNT):
		var center_idx: int = res.stop_indices[r]
		var col: Array[String] = [
			Cfg.get_symbol_at(r, center_idx - 1),
			Cfg.get_symbol_at(r, center_idx),
			Cfg.get_symbol_at(r, center_idx + 1),
		]
		res.grid.append(col)

	var total_base: int = 0
	var any_jackpot: bool = false
	res.winning_lines.clear()
	for line_idx: int in range(Cfg.PAYLINES.size()):
		var rows: Array = Cfg.PAYLINES[line_idx]
		var s0: String = str(res.grid[0][int(rows[0])])
		var s1: String = str(res.grid[1][int(rows[1])])
		var s2: String = str(res.grid[2][int(rows[2])])
		var eval: Dictionary = Cfg.evaluate_payline(s0, s1, s2, res.line_bet, res.wild_multiplier_used)
		var pay: int = int(eval.get("payout", 0))
		if pay > 0:
			total_base += pay
			if bool(eval.get("is_jackpot", false)):
				any_jackpot = true
			res.winning_lines.append({
				"line_index": line_idx,
				"line_name": Cfg.PAYLINE_NAMES[line_idx],
				"rows": rows.duplicate(),
				"payout": pay,
				"symbol_id": str(eval.get("symbol_id", "")),
				"wild_count": int(eval.get("wild_count", 0)),
				"multiplier": int(eval.get("multiplier", 1)),
				"is_any_bar": bool(eval.get("is_any_bar", false)),
				"is_jackpot": bool(eval.get("is_jackpot", false)),
			})

	res.base_payout = total_base
	res.is_jackpot = any_jackpot or total_base >= res.bet_amount * 25
	res.recalculate_total_payout()

	# 检测前两轴高奖听牌（用于第 3 轴减速悬念与幸运润滑油触发）
	var near_info: Dictionary = detect_near_miss(res.grid)
	res.is_near_miss = bool(near_info.get("is_near_miss", false))
	var nl_raw: Array = near_info.get("lines", [])
	res.near_miss_lines.clear()
	for li: Variant in nl_raw:
		res.near_miss_lines.append(int(li))
	res.near_miss_symbol = str(near_info.get("symbol", ""))
	return res


## 检测前两轴在 5 条赔付线上是否形成高奖听牌（红777 / 2X百搭 / 钻石头奖）。
static func detect_near_miss(grid: Array[Array]) -> Dictionary:
	var lines_found: Array[int] = []
	var best_sym: String = ""
	if grid.size() < 2:
		return {"is_near_miss": false, "lines": lines_found, "symbol": ""}

	for line_idx: int in range(Cfg.PAYLINES.size()):
		var rows: Array = Cfg.PAYLINES[line_idx]
		var s0: String = str(grid[0][int(rows[0])])
		var s1: String = str(grid[1][int(rows[1])])
		var matched_sym: String = _high_pair_symbol(s0, s1)
		if not matched_sym.is_empty():
			lines_found.append(line_idx)
			if best_sym.is_empty() or _symbol_priority(matched_sym) > _symbol_priority(best_sym):
				best_sym = matched_sym

	return {
		"is_near_miss": not lines_found.is_empty(),
		"lines": lines_found,
		"symbol": best_sym,
	}


static func _high_pair_symbol(s0: String, s1: String) -> String:
	if s0 == Cfg.SYM_DIAMOND and s1 == Cfg.SYM_DIAMOND:
		return Cfg.SYM_DIAMOND
	if s0 == Cfg.SYM_WILD_2X and s1 == Cfg.SYM_WILD_2X:
		return Cfg.SYM_WILD_2X
	if s0 == Cfg.SYM_SEVEN and s1 == Cfg.SYM_SEVEN:
		return Cfg.SYM_SEVEN
	if (s0 == Cfg.SYM_SEVEN and s1 == Cfg.SYM_WILD_2X) or (s0 == Cfg.SYM_WILD_2X and s1 == Cfg.SYM_SEVEN):
		return Cfg.SYM_SEVEN
	return ""


static func _symbol_priority(sym: String) -> int:
	match sym:
		Cfg.SYM_DIAMOND:
			return 3
		Cfg.SYM_WILD_2X:
			return 2
		Cfg.SYM_SEVEN:
			return 1
		_:
			return 0


## 执行一次完整旋转抽样（集成磁力刹车优势重摇、冷机退火热机窗口与幸运润滑油第 3 轴重转判定）。
func spin(
	bet_amount: int,
	use_weighted_lever: bool = false,
	magnetic_brake_chance: float = 0.0,
	heat_anneal_active: bool = false,
	lucky_oil_available: bool = false
) -> SlotSpinResult:
	var primary: SlotSpinResult = evaluate_stops(_random_stops(), bet_amount, use_weighted_lever)

	# 1) 冷机退火（热机频谱探测仪 $10 主动技）：额外抽取 2 组独立停轴结果并择最高（保证强热机爆发窗口）
	if heat_anneal_active:
		primary.used_heat_anneal = true
		var best: SlotSpinResult = primary
		for _k: int in range(2):
			var alt: SlotSpinResult = evaluate_stops(_random_stops(), bet_amount, use_weighted_lever)
			if alt.base_payout > best.base_payout:
				best = alt
				best.used_heat_anneal = true
		primary = best

	# 2) 磁力滚轴刹车（Lv1 18% / Lv2 35% 优势抽样：额外模拟一次独立停轴并择高）
	if magnetic_brake_chance > 0.0 and _roll_brake_unit() < magnetic_brake_chance:
		var cand: SlotSpinResult = evaluate_stops(_random_stops(), bet_amount, use_weighted_lever)
		if cand.base_payout > primary.base_payout:
			cand.used_magnetic_brake = true
			cand.used_heat_anneal = primary.used_heat_anneal
			primary = cand

	# 3) 幸运润滑油（基础 $0 且高奖听牌 -> 自动触发第 3 轴免费轻推重转，72% 概率拉正听牌中奖，28% 自然再随机第 3 轴）
	if lucky_oil_available and primary.base_payout == 0 and primary.is_near_miss:
		var orig_stop_2: int = primary.stop_indices[2]
		var target_stop_2: int = orig_stop_2
		if _roll_oil_unit() < 0.72:
			var winning_stops: Array[int] = _find_winning_reel2_stops(
				primary.stop_indices[0],
				primary.stop_indices[1],
				bet_amount,
				use_weighted_lever
			)
			if not winning_stops.is_empty():
				target_stop_2 = winning_stops[_rng.randi_range(0, winning_stops.size() - 1)]
			else:
				target_stop_2 = posmod(orig_stop_2 + _rng.randi_range(1, Cfg.REEL_STOP_COUNT - 1), Cfg.REEL_STOP_COUNT)
		else:
			target_stop_2 = posmod(orig_stop_2 + _rng.randi_range(1, Cfg.REEL_STOP_COUNT - 1), Cfg.REEL_STOP_COUNT)

		var respun: SlotSpinResult = evaluate_stops(
			[primary.stop_indices[0], primary.stop_indices[1], target_stop_2],
			bet_amount,
			use_weighted_lever
		)
		respun.used_magnetic_brake = primary.used_magnetic_brake
		respun.used_heat_anneal = primary.used_heat_anneal
		respun.used_lucky_oil_respin = true
		respun.lucky_oil_original_stop_2 = orig_stop_2
		primary = respun

	return primary


func _find_winning_reel2_stops(
	stop0: int,
	stop1: int,
	bet_amount: int,
	use_weighted_lever: bool
) -> Array[int]:
	var winners: Array[int] = []
	for s2: int in range(Cfg.REEL_STOP_COUNT):
		var test_res: SlotSpinResult = evaluate_stops([stop0, stop1, s2], bet_amount, use_weighted_lever)
		if test_res.base_payout > 0:
			winners.append(s2)
	return winners
