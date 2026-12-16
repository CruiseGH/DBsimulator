extends Resource
class_name TicketThemeData

@export var theme_id: String = ""
@export var display_name: String = ""
@export var price: int = 0
@export var total_tickets: int = 0
@export_range(1, 5, 1) var window_count: int = 1:
	set(value):
		window_count = clampi(value, 1, 5)
@export var primary_color: Color = Color.WHITE
@export var accent_color: Color = Color.WHITE
@export var symbols: Array[String] = []
@export var prize_tiers: Array[PrizeTier] = []
