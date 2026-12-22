extends Control
class_name FeedbackToast

const FONT_NAMES: Array[String] = [
	"Noto Sans SC", "Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Segoe UI", "Arial"
]
const MAX_VISIBLE_TOASTS: int = 4

const COLOR_LIME: Color = Color("#7cff9b")
const COLOR_AMBER: Color = Color("#ffbe3b")
const COLOR_AMBER_BRIGHT: Color = Color("#ffe08a")
const COLOR_MAGENTA: Color = Color("#d95bff")
const COLOR_MEME: Color = Color("#ff5cd6")

var _bold_font: SystemFont
var _reg_font: SystemFont
var _stack: VBoxContainer
var _active_toasts: Array[Control] = []


func _ready() -> void:
	name = "FeedbackToast"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_bold_font = SystemFont.new()
	_bold_font.font_names = PackedStringArray(FONT_NAMES)
	_bold_font.font_weight = 800

	_reg_font = SystemFont.new()
	_reg_font.font_names = PackedStringArray(FONT_NAMES)
	_reg_font.font_weight = 600

	var margin: MarginContainer = MarginContainer.new()
	margin.name = "ToastMargin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_top", 58)
	margin.add_theme_constant_override("margin_left", 270)
	margin.add_theme_constant_override("margin_right", 270)
	add_child(margin)

	_stack = VBoxContainer.new()
	_stack.name = "ToastStack"
	_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.add_theme_constant_override("separation", 8)
	margin.add_child(_stack)

	EventBus.toast_requested.connect(show_toast)


func show_toast(message: String, style: String = "normal") -> void:
	if message.is_empty():
		return
	while _active_toasts.size() >= MAX_VISIBLE_TOASTS:
		var oldest: Control = _active_toasts[0]
		_dismiss_toast(oldest, true)

	var entry: Control = _create_toast_entry(message, style)
	_stack.add_child(entry)
	_active_toasts.append(entry)

	var card: PanelContainer = entry.get_node("Card") as PanelContainer
	var hold_seconds: float = 2.4
	match style:
		"win":
			hold_seconds = 2.6
		"jackpot":
			hold_seconds = 3.5
		"meme":
			hold_seconds = 2.8

	entry.modulate = Color(1.0, 1.0, 1.0, 0.0)
	card.position.y = 12.0

	if style == "jackpot":
		card.scale = Vector2(0.76, 0.76)
		_center_pivot_deferred(card)

	var tw: Tween = entry.create_tween()
	tw.tween_property(entry, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(card, "position:y", 0.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if style == "jackpot":
		tw.parallel().tween_property(card, "scale", Vector2(1.06, 1.06), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_interval(hold_seconds)
	tw.tween_callback(_dismiss_toast.bind(entry, false))


func _center_pivot_deferred(card: PanelContainer) -> void:
	await get_tree().process_frame
	if is_instance_valid(card):
		card.pivot_offset = card.size * 0.5


func _dismiss_toast(entry: Control, immediate: bool) -> void:
	if not is_instance_valid(entry):
		_active_toasts.erase(entry)
		return
	if entry.get_meta("dismissing", false):
		return
	entry.set_meta("dismissing", true)
	_active_toasts.erase(entry)
	if immediate:
		entry.queue_free()
		return
	var tw: Tween = entry.create_tween()
	tw.tween_property(entry, "modulate:a", 0.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(entry.queue_free)


func _create_toast_entry(message: String, style: String) -> Control:
	var holder: CenterContainer = CenterContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var card: PanelContainer = PanelContainer.new()
	card.name = "Card"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", _make_card_style(style))
	holder.add_child(card)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 8)
	card.add_child(hbox)

	var badge: Label = Label.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_font_override("font", _bold_font)
	badge.add_theme_font_size_override("font_size", 15 if style != "jackpot" else 16)

	var text_label: Label = Label.new()
	text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_label.text = message
	text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text_label.add_theme_font_override("font", _bold_font if style == "jackpot" or style == "win" else _reg_font)
	text_label.add_theme_font_size_override("font_size", 17 if style == "jackpot" else 15)

	match style:
		"win":
			badge.text = "★"
			badge.add_theme_color_override("font_color", COLOR_AMBER)
			text_label.add_theme_color_override("font_color", COLOR_LIME)
		"jackpot":
			badge.text = "✦ JACKPOT"
			badge.add_theme_color_override("font_color", COLOR_AMBER)
			text_label.add_theme_color_override("font_color", COLOR_AMBER_BRIGHT)
		"meme":
			badge.text = "⚡"
			badge.add_theme_color_override("font_color", COLOR_MEME)
			text_label.add_theme_color_override("font_color", Color("#ffd1f5"))
		_:
			badge.text = "◈"
			badge.add_theme_color_override("font_color", COLOR_MAGENTA)
			text_label.add_theme_color_override("font_color", Color("#f5e8ff"))

	hbox.add_child(badge)
	hbox.add_child(text_label)
	return holder


func _make_card_style(style: String) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.corner_radius_top_left = 10
	box.corner_radius_top_right = 10
	box.corner_radius_bottom_left = 10
	box.corner_radius_bottom_right = 10
	box.content_margin_left = 16.0
	box.content_margin_right = 16.0
	box.content_margin_top = 8.0
	box.content_margin_bottom = 8.0

	match style:
		"win":
			box.bg_color = Color(0.05, 0.145, 0.105, 0.94)
			box.border_color = COLOR_LIME
			box.set_border_width_all(2)
			box.shadow_color = Color(0.486, 1.0, 0.608, 0.28)
			box.shadow_size = 8
		"jackpot":
			box.bg_color = Color(0.16, 0.035, 0.10, 0.97)
			box.border_color = COLOR_AMBER
			box.set_border_width_all(2)
			box.corner_radius_top_left = 12
			box.corner_radius_top_right = 12
			box.corner_radius_bottom_left = 12
			box.corner_radius_bottom_right = 12
			box.content_margin_left = 20.0
			box.content_margin_right = 20.0
			box.content_margin_top = 10.0
			box.content_margin_bottom = 10.0
			box.shadow_color = Color(1.0, 0.745, 0.23, 0.45)
			box.shadow_size = 12
		"meme":
			box.bg_color = Color(0.14, 0.04, 0.20, 0.94)
			box.border_color = COLOR_MEME
			box.set_border_width_all(2)
			box.shadow_color = Color(1.0, 0.36, 0.84, 0.30)
			box.shadow_size = 8
		_:
			box.bg_color = Color(0.086, 0.043, 0.14, 0.92)
			box.border_color = COLOR_MAGENTA
			box.set_border_width_all(1)
			box.shadow_color = Color(0.85, 0.357, 1.0, 0.22)
			box.shadow_size = 8
	return box
