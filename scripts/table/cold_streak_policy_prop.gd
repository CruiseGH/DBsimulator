extends Node3D
class_name ColdStreakPolicyProp

## 桌面常驻 3D「连输加奖保险单」实体道具（挂于 TearTableRoot 右侧胡桃木沿，双模式常驻可见）：
## - 常态随真实连输层数逐级变色与点亮 10 格刻度灯条（0 层冷灰蓝 -> 10-40 层暖琥珀 -> 50-100 层炽热红金）
## - 底部红火漆印章随层数增亮并加快脉动，高倍率时外圈警示光环呼吸
## - 带连输层数中奖赔付时，爆出火漆金焰脉冲 + 保单整幅高亮流光横扫 + 升腾赔付金粒，随后平滑冷却回冷态

const Props = preload("res://scripts/scene/shop_prop_builder.gd")
const Catalog = preload("res://scripts/core/shop_catalog.gd")

const DEFAULT_TABLE_POS: Vector3 = Vector3(0.642, -0.004, 0.088)
const DEFAULT_TABLE_ROT_Y: float = -0.34
const DEFAULT_TABLE_SCALE: float = 0.78

var _policy_root: Node3D
var _claim_light: OmniLight3D
var _time: float = 0.0
var _target_stacks: int = 0
var _claim_fx_time: float = 0.0
var _claim_burst_stacks: int = 0


func _ready() -> void:
	_build_visuals()

	EventBus.upgrade_state_changed.connect(_on_upgrade_state_changed)
	EventBus.loss_streak_changed.connect(_on_loss_streak_changed)
	EventBus.ticket_finished.connect(_on_ticket_finished)
	EventBus.slot_spin_finished.connect(_on_slot_spin_finished)
	EventBus.game_reset.connect(_on_game_reset)
	EventBus.game_mode_changed.connect(_on_mode_changed)

	_sync_visibility_and_state()


func _exit_tree() -> void:
	_stop_claim_fx()


func is_claim_fx_active() -> bool:
	return _claim_fx_time > 0.001


func get_display_stacks() -> int:
	return _target_stacks


func _build_visuals() -> void:
	var props: Props = Props.new()
	_policy_root = props.build_policy(self, false)
	# 局部火漆/赔付点光源（零阴影，轻量柔和）
	_claim_light = OmniLight3D.new()
	_claim_light.name = "PolicyGlowLight"
	_claim_light.position = Vector3(0.036, 0.095, 0.068)
	_claim_light.light_color = Color("ffae2b")
	_claim_light.light_energy = 0.0
	_claim_light.visible = false
	_claim_light.omni_range = 0.42
	_claim_light.shadow_enabled = false
	add_child(_claim_light)


func _sync_visibility_and_state() -> void:
	var owned: bool = GameState.has_upgrade(Catalog.ID_COLD_STREAK_POLICY)
	visible = owned
	_target_stacks = Catalog.get_cold_streak_stacks(GameState.loss_streak) if owned else 0
	if not owned:
		_stop_claim_fx()
	_apply_visual_state()


func _on_upgrade_state_changed(item_id: String, _value: int) -> void:
	if item_id == Catalog.ID_COLD_STREAK_POLICY:
		_sync_visibility_and_state()


func _on_loss_streak_changed(streak: int) -> void:
	if not visible:
		return
	_target_stacks = Catalog.get_cold_streak_stacks(streak)
	if DisplayServer.get_name() == "headless":
		_apply_visual_state()


func _on_ticket_finished(ticket: TicketData) -> void:
	if not visible or ticket == null:
		return
	if ticket.cold_streak_stacks > 0 and ticket.total_payout > 0:
		trigger_claim_fx(ticket.cold_streak_stacks)


func _on_slot_spin_finished(result: SlotSpinResult) -> void:
	if not visible or result == null:
		return
	if result.cold_streak_stacks > 0 and result.total_payout > 0:
		trigger_claim_fx(result.cold_streak_stacks)


func _on_game_reset() -> void:
	_stop_claim_fx()
	_target_stacks = 0
	_sync_visibility_and_state()


func trigger_claim_fx(claimed_stacks: int) -> void:
	if claimed_stacks <= 0 or not visible:
		return
	_claim_burst_stacks = clampi(claimed_stacks, 1, Catalog.COLD_STREAK_MAX_STACKS)
	_claim_fx_time = 0.80
	_apply_visual_state()


func _on_mode_changed(_mode: String) -> void:
	_stop_claim_fx()
	_sync_visibility_and_state()


func _stop_claim_fx() -> void:
	_claim_fx_time = 0.0
	_claim_burst_stacks = 0
	if _policy_root != null:
		Props.policy_pose(_policy_root, 0, 0, 0, true)
	if _claim_light != null:
		_claim_light.light_energy = 0.0
		_claim_light.visible = false


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_claim_fx_time = maxf(0, _claim_fx_time - delta)
	_apply_visual_state()


func _apply_visual_state() -> void:
	# Preserve the paid tier for 90 ms even if the loss counter already reset.
	var elapsed: float = 0.80 - _claim_fx_time
	var phase: float = clampf((elapsed - 0.09) / 0.71, 0, 1) if _claim_fx_time > 0 else 0.0
	var showing_claim: bool = _claim_fx_time > 0 and phase < 0.61
	var count: int = _claim_burst_stacks if showing_claim else _target_stacks
	var partial: float = 0.0
	if visible and not showing_claim and count < Catalog.COLD_STREAK_MAX_STACKS:
		partial = float(GameState.loss_streak % Catalog.COLD_STREAK_STEP) / Catalog.COLD_STREAK_STEP
	Props.policy_pose(_policy_root, count, phase, _time, true, partial)
	_claim_light.visible = visible and _claim_fx_time > 0.0
	_claim_light.light_energy = 0.016 + count * 0.004 + 0.08 * sin(PI * phase) if _claim_light.visible else 0.0
