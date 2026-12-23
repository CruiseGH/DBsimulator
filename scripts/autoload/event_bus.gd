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

## 音频静音状态同步
signal audio_mute_changed(muted: bool)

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

## 高面额刮刮乐（阶段 2C）
signal scratch_cards_dispensed(cards: Array)
signal scratch_zone_revealed(card: ScratchCardData, zone_index: int, zone_payout: int, is_multiplier: bool, is_near_miss: bool)
signal scratch_card_finished(card: ScratchCardData)
signal active_scratch_card_changed(has_active: bool)

## 隐藏测试模式状态同步
signal test_mode_changed(enabled: bool)
