extends RefCounted
class_name PayoutVoucher

## 通用待兑现凭证：统一表达所有博彩项目（拉片票、刮刮卡、筹码桌、老虎机等）产生的待兑奖资产。

const MODE_PULL_TAB: String = "pull_tab"
const MODE_SCRATCH_OFF: String = "scratch_off"
const MODE_TABLE_GAME: String = "table_game"
const MODE_HIGH_SLOT: String = "high_slot"

const VISUAL_PULL_TAB_TICKET: String = "pull_tab_ticket"
const VISUAL_SCRATCH_CARD: String = "scratch_card"
const VISUAL_CASINO_CHIP: String = "casino_chip"
const VISUAL_TITO_SLIP: String = "tito_slip"

var voucher_id: int = 0
var source_mode: String = MODE_PULL_TAB
var visual_kind: String = VISUAL_PULL_TAB_TICKET
var payout: int = 0
var base_bet: int = 0
var display_title: String = ""
var is_big_win: bool = false
var payload: Variant = null


func _init(
	p_voucher_id: int = 0,
	p_source_mode: String = MODE_PULL_TAB,
	p_visual_kind: String = VISUAL_PULL_TAB_TICKET,
	p_payout: int = 0,
	p_base_bet: int = 0,
	p_display_title: String = "",
	p_is_big_win: bool = false,
	p_payload: Variant = null
) -> void:
	voucher_id = p_voucher_id
	source_mode = p_source_mode
	visual_kind = p_visual_kind
	payout = maxi(0, p_payout)
	base_bet = maxi(0, p_base_bet)
	display_title = p_display_title
	is_big_win = p_is_big_win
	payload = p_payload


static func from_ticket(p_voucher_id: int, ticket: TicketData) -> PayoutVoucher:
	if ticket == null:
		return PayoutVoucher.new(p_voucher_id)
	var big: bool = ticket.total_payout >= maxi(ticket.price * 10, 25)
	var title: String = ticket.theme_id
	return PayoutVoucher.new(
		p_voucher_id,
		MODE_PULL_TAB,
		VISUAL_PULL_TAB_TICKET,
		ticket.total_payout,
		ticket.price,
		title,
		big,
		ticket
	)


func get_ticket_payload() -> TicketData:
	if payload is TicketData:
		return payload as TicketData
	return null
