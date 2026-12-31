extends Node

signal money_changed(new_amount: int, delta: int)
signal machine_credit_changed(new_credit: int)
signal tickets_dispensed(tickets: Array)
signal ticket_window_opened(ticket: TicketData, window_index: int, window_payout: int, is_near_miss: bool)
signal ticket_finished(ticket: TicketData)
signal winning_tickets_cashed(total_amount: int, ticket_count: int)
signal deal_updated(column_index: int, remaining_tickets: int, remaining_jackpots: int)
## table, machine, cashout, vault_shop, license_rack
signal station_changed(station_name: String)
## normal, win, jackpot, meme
signal toast_requested(message: String, style: String)
signal sfx_requested(sfx_name: String, pitch_scale: float)

## 售货机状态同步
signal machine_dispensing_changed(is_dispensing: bool)
# 两种机台发出提示，HUD 统一显示。
@warning_ignore("unused_signal")
signal blackjack_trauma_requested(amount: float)
signal machine_hint_changed(hint: String)

## 撕票桌与废票堆状态同步/UI 指令
signal active_ticket_changed(has_active: bool)
signal table_state_changed(state: Dictionary)
signal quick_tear_requested()
signal flip_ticket_requested()
signal auto_tear_toggle_requested()
signal trash_clear_requested()
signal trash_count_changed(count: int)

## 废票保底回收（黄铜碗）
signal pity_rebate_requested(ticket_count: int, target_local_pos: Vector3)
signal pity_rebate_claimed(consumed_tickets: int, cash_amount: int)

## 兑奖台与全局重开
signal cashout_requested()
signal cashout_dice_requested()
signal loss_streak_changed(streak: int)
signal game_reset()

## 以下信号由 GameState 和主场景发出，在音频管理器与 HUD 中监听。
@warning_ignore("unused_signal")
signal audio_mute_changed(muted: bool)
@warning_ignore("unused_signal")
signal bgm_mute_changed(muted: bool)
@warning_ignore("unused_signal")
signal room_power_changed(level: float)

## 黑市保险柜商店与升级系统
signal active_game_changed(game_id: String)
signal vault_shop_toggled(is_open: bool)
signal vault_shop_toggle_requested(open: bool)
signal vault_shop_slots_changed(slots: Array[String], refresh_cost: int)
signal vault_shop_refresh_requested()
signal shop_item_hovered(item_id: String)
signal shop_item_purchased(item_id: String, new_level_or_charges: int, cost: int)
signal upgrade_state_changed(item_id: String, value: int)
signal force_reload_column_requested(column_index: int)

## 通用兑奖凭证与多博彩项目切换
signal payout_voucher_added(voucher: PayoutVoucher)
signal payout_vouchers_cashed(total_amount: int, voucher_count: int)
signal game_mode_unlocked(mode_id: String)
signal game_mode_switch_requested(mode_id: String)
signal game_mode_changed(mode_id: String)

## 右侧墙面项目执照陈列架
signal license_rack_toggled(is_open: bool)
signal license_rack_toggle_requested(open: bool)
signal license_rack_item_hovered(mode_id: String)

## 3×3 机械老虎机
signal slot_spin_started(bet_amount: int)
signal slot_reel_stopped(reel_index: int, is_near_miss_active: bool)
signal slot_spin_finished(result: SlotSpinResult)
signal slot_tito_auto_credited(amount: int, new_credit: int)
signal slot_state_changed(state: Dictionary)

## 黑市 21 点（执照 #03 黑市筹码桌）
signal blackjack_round_started(bet_amount: int)
signal blackjack_round_finished(result: BlackjackRoundResult)
signal blackjack_state_changed(state: Dictionary)
signal blackjack_reshuffle_requested()
signal blackjack_rules_toggle_requested()
signal blackjack_chip_auto_credited(amount: int, new_credit: int)

## normal, big_win, jackpot, near_miss
signal room_celebration_requested(tier: String)

## 隐藏测试模式状态同步
signal test_mode_changed(enabled: bool)

## 阶段场租目标与分阶段成长进度
signal stage_progressed(new_stage: int, unlock_summary: String)

signal plaque_clicked(index: int)
signal display_item_clicked(index: int)
