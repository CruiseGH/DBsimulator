extends Node3D

const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const BILL_VALUES: Array[int] = [10, 20, 50]
const SELECT_PITCHES: Array[float] = [0.94, 1.0, 1.08]
const BUTTON_PRESS_TIME: float = 0.045
const FEED_INTERVAL: float = 0.06
const FLIGHT_TIME: float = 0.32
const STACK_LIMIT: int = 24
const MINT: Color = Color("65ffbe")
const WARM: Color = Color("ffde87")
const NOTE_SLOT: Vector3 = Vector3(0.404, 0.715, 0.082)

var _themes: Array[TicketThemeData] = DefaultThemes.create_all()
var _pools: Array[DealPool] = []
var _stocks: Array[Label3D] = []
var _frames: Array[MeshInstance3D] = []
var _prints: Array[StandardMaterial3D] = []
var _digits: MeshInstance3D
var _status: Label3D
var _wallet: Label3D
var _chute_prompt: Label3D
var _chute_pickup: Area3D
var _chute_pickup_shape: CollisionShape3D
var _selected: int = 0
var _at_machine: bool = true
var _dispensing: bool = false
var _chute_hovered: bool = false
var _chute_count: int = 0
var _hovered: MeshInstance3D
var _stack: Array[Node3D] = []
var _sound_players: Dictionary = {}
var _geo: Geometry = Geometry.new()
var _font: SystemFont = SystemFont.new()
var _ink: StandardMaterial3D = _material(Color("0b0c18"))
var _steel: StandardMaterial3D = _material(Color("555876"))
var _metal: StandardMaterial3D = _material(Color("32314b"))
var _gold: StandardMaterial3D = _material(Color("da9750"), 0.28)
var _active: StandardMaterial3D = _material(WARM, 1.2)
var _paper: StandardMaterial3D = _material(Color("fff4cd"), 0.52)


func _ready() -> void:
	_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Arial"])
	_font.font_weight = 800
	_steel.metallic = 0.5
	_metal.metallic = 0.32
	_build_cabinet()
	for i: int in range(_themes.size()):
		_pools.append(DealPool.new(_themes[i]))
		_build_column(i, _themes[i])
	_build_controls()
	_build_chute()
	_select(0)
	_update_cash(GameState.cash, 0)
	_update_credit(GameState.machine_credit)
	EventBus.machine_credit_changed.connect(_update_credit)
	EventBus.money_changed.connect(_update_cash)
	EventBus.station_changed.connect(_change_station)
	_build_sounds()


func _material(color: Color, glow: float = 0.0) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.39
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = glow
	return mat


func _mesh(parent: Node3D, pos: Vector3, shape: Mesh, mat: StandardMaterial3D) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.position = pos
	part.mesh = shape
	part.material_override = mat
	parent.add_child(part)
	return part


func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: StandardMaterial3D, bevel: float = 0.005) -> MeshInstance3D:
	return _mesh(parent, pos, _geo.box(size, bevel), mat)


func _label(parent: Node3D, pos: Vector3, caption: String, height: float, tint: Color = Color.WHITE) -> Label3D:
	var label: Label3D = Label3D.new()
	label.position = pos
	label.font = _font
	label.font_size = 64
	label.pixel_size = height / 64.0
	label.outline_size = 0
	label.modulate = tint
	label.text = caption
	parent.add_child(label)
	return label


# 兼容渲染器也能看到灯管及按键边缘的柔光。
func _halo(pos: Vector3, size: Vector2, color: Color) -> void:
	var ramp: Gradient = Gradient.new()
	ramp.colors = PackedColorArray([Color(color, 0.55), Color(color, 0.0)])
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = ramp
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1, 0.5)
	var mat: StandardMaterial3D = _material(Color.WHITE)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = tex
	_mesh(self, pos, _geo.quad(size), mat)


func _build_cabinet() -> void:
	# 前门接在主场景的金属柜体与灯箱下方，局部 z = 0 是门板表面。
	_box(self, Vector3(0, 0.90, -0.10), Vector3(1.38, 1.515, 0.20), _metal, 0.029)
	_box(self, Vector3(0, 1.313, 0.001), Vector3(1.318, 0.663, 0.029), _ink, 0.012)
	for side: int in [-1, 1]:
		var tint: Color = Color("c85bff") if side < 0 else Color("509fff")
		var rail: Vector3 = Vector3(0.686 * side, 0.91, 0)
		_box(self, rail, Vector3(0.064, 1.49, 0.076), _steel, 0.016)
		_box(self, rail + Vector3.BACK * 0.037, Vector3(0.036, 1.39, 0.014), _ink)
		_box(self, rail + Vector3.BACK * 0.046, Vector3(0.016, 1.375, 0.013), _material(tint, 1.5))
		_halo(rail + Vector3.BACK * 0.055, Vector2(0.135, 2.0), tint)
		for y: float in [0.2, 0.98, 1.618]:
			var pin: Vector3 = Vector3(rail.x, y, 0.056)
			_box(self, pin, Vector3(0.065, 0.044, 0.024), _steel)
			_mesh(self, pin + Vector3.BACK * 0.014, _geo.cylinder(0.012, 0.005), _gold).rotation.x = PI / 2
			_box(self, pin + Vector3.BACK * 0.018, Vector3(0.017, 0.004, 0.002), _ink).rotation.z = 0.65


func _build_column(index: int, theme: TicketThemeData) -> void:
	var column: Node3D = Node3D.new()
	column.name = "Column%d" % (index + 1)
	column.position.x = (index - 1) * 0.427
	add_child(column)
	_frames.append(_box(column, Vector3(0, 1.316, 0.03), Vector3(0.411, 0.627, 0.04), _steel, 0.016))
	_box(column, Vector3(0, 1.316, 0.05), Vector3(0.394, 0.609, 0.028), _ink, 0.012)
	var poster: StandardMaterial3D = _poster(index, theme.primary_color)
	_prints.append(poster)
	_mesh(column, Vector3(0, 1.445, 0.066), _geo.quad(Vector2(0.364, 0.32)), poster)
	var title: Label3D = _label(column, Vector3(0, 1.552, 0.07), theme.display_name, 0.063)
	title.outline_size = 14
	title.outline_modulate = Color("291632")
	_label(column, Vector3(-0.108, 1.236, 0.07), "$%d" % theme.price, 0.076, WARM)
	_box(column, Vector3(-0.038, 1.236, 0.068), Vector3(0.004, 0.051, 0.002), _steel)
	var stock: Label3D = _label(column, Vector3(0.075, 1.236, 0.07), "", 0.044)
	_stocks.append(stock)
	_show_stock(index)
	_button(column, "Select", Vector2(0, 1.104), Vector2(0.31, 0.104),
			"COLUMN %d" % (index + 1), 0.043, _select.bind(index, true))


func _build_controls() -> void:
	_box(self, Vector3(-0.25, 0.755, 0.02), Vector3(0.78, 0.414, 0.07), _ink, 0.02)
	_wallet = _label(self, Vector3(-0.45, 0.898, 0.061), "", 0.049, WARM)
	_status = _label(self, Vector3(-0.073, 0.898, 0.061), "", 0.047, MINT)
	_box(self, Vector3(-0.27, 0.899, 0.061), Vector3(0.004, 0.049, 0.005), _steel)
	_button(self, "BuyOne", Vector2(-0.493, 0.716), Vector2(0.216, 0.173), "BUY 1", 0.058, _buy.bind(false))
	_button(self, "PlayAll", Vector2(-0.128, 0.716), Vector2(0.426, 0.19), "PLAY ALL", 0.079, _buy.bind(true))
	_halo(Vector3(-0.128, 0.716, 0.112), Vector2(0.68, 0.36), Color("ff1626"))
	_box(self, Vector3(0.404, 0.755, 0.019), Vector3(0.476, 0.414, 0.078), _steel, 0.02)
	_box(self, Vector3(0.404, 0.891, 0.061), Vector3(0.437, 0.108, 0.019), _ink)
	_label(self, Vector3(0.329, 0.891, 0.074), "CREDIT: $", 0.049, MINT)
	_digits = _mesh(self, Vector3(0.529, 0.891, 0.074), _geo.quad(Vector2(1, 1)), _material(MINT))
	_digits.name = "CreditDigits"
	_label(self, Vector3(0.404, 0.791, 0.067), "INSERT BILL", 0.047, MINT)
	var slot: MeshInstance3D = _box(self, NOTE_SLOT, Vector3(0.426, 0.069, 0.04), _material(MINT, 0.74))
	slot.name = "BillSlotRim"
	_box(self, NOTE_SLOT + Vector3.BACK * 0.023, Vector3(0.398, 0.043, 0.01), _ink)
	_halo(NOTE_SLOT + Vector3.BACK * 0.03, Vector2(0.59, 0.16), MINT)
	_pickable(slot, "BillSlot", Vector2(0.43, 0.157), _insert.bind(10), 0.039)
	for i: int in range(BILL_VALUES.size()):
		var value: int = BILL_VALUES[i]
		_button(self, "Bill%d" % value, Vector2(0.404 + (i - 1) * 0.151, 0.612),
				Vector2(0.114, 0.074), "$%d" % value, 0.046, _insert.bind(value), true)


func _build_chute() -> void:
	var chute: Node3D = Node3D.new()
	chute.name = "Chute"
	add_child(chute)
	_box(chute, Vector3(0, 0.392, 0.013), Vector3(1.194, 0.256, 0.056), _steel, 0.018)
	_box(chute, Vector3(0, 0.392, 0.04), Vector3(1.158, 0.224, 0.032), _ink)
	_box(chute, Vector3(0, 0.476, 0.06), Vector3(1.06, 0.009, 0.01), _active)
	_box(chute, Vector3(0, 0.237, 0.18), Vector3(1.19, 0.042, 0.36), _metal, 0.015)
	_box(chute, Vector3(0, 0.272, 0.35), Vector3(1.19, 0.076, 0.028), _steel)
	_box(chute, Vector3(0, 0.307, 0.35), Vector3(1.18, 0.009, 0.03), _gold)
	for side: int in [-1, 1]:
		_box(chute, Vector3(side * 0.58, 0.297, 0.18), Vector3(0.036, 0.101, 0.35), _steel)
		for slope: int in [-1, 1]:
			_box(chute, Vector3(side * 0.49 + slope * 0.02, 0.406, 0.062),
					Vector3(0.052, 0.014, 0.01), _active).rotation.z = slope * 0.56
	_chute_prompt = _label(chute, Vector3(0, 0.412, 0.066), "", 0.052, WARM)
	_chute_prompt.name = "PickupHint"
	_chute_prompt.visible = false
	_chute_pickup = Area3D.new()
	_chute_pickup.name = "ChuteTickets"
	_chute_pickup.position = Vector3(0, 0.285, 0.205)
	_chute_pickup.collision_mask = 0
	_chute_pickup.input_ray_pickable = false
	var pickup_box: BoxShape3D = BoxShape3D.new()
	pickup_box.size = Vector3(0.32, 0.08, 0.24)
	_chute_pickup_shape = CollisionShape3D.new()
	_chute_pickup_shape.shape = pickup_box
	_chute_pickup_shape.disabled = true
	_chute_pickup.add_child(_chute_pickup_shape)
	chute.add_child(_chute_pickup)
	_chute_pickup.mouse_entered.connect(_hover_chute)
	_chute_pickup.mouse_exited.connect(_leave_chute)
	_chute_pickup.input_event.connect(_press_chute)


func _button(parent: Node3D, id: String, center: Vector2, size: Vector2, caption: String,
		height: float, action: Callable, bill: bool = false) -> void:
	var pos: Vector3 = Vector3(center.x, center.y, 0.071)
	_box(parent, pos, Vector3(size.x + 0.035, size.y + 0.035, 0.03), _gold if id == "PlayAll" else _steel, 0.014)
	_box(parent, pos + Vector3.BACK * 0.014, Vector3(size.x + 0.015, size.y + 0.015, 0.018), _ink, 0.008)
	var mat: StandardMaterial3D = _material(Color("156459") if bill else Color("e41229"), 0.74)
	var cap: MeshInstance3D = _box(parent, pos + Vector3.BACK * 0.037, Vector3(size.x, size.y, 0.044), mat, 0.019)
	cap.name = id + "Cap"
	_label(cap, Vector3(0, 0, 0.025), caption, height)
	_pickable(cap, id, size + Vector2(0.03, 0.03), action)

# 票面与飞出票共用同一套印花。字符只描述图案，价格和库存由票池提供。
const ART: Array = [
	[
		"      ###  ##    ",
		"    ##gg###gg#   ",
		"    #gGgg#gGg### ",
		"     #gGGGggGgg# ",
		"    ###ggGgg###  ",
		"   #woooor##     ",
		"  #woooooooo#    ",
		"  #o#ooo#ooor#   ",
		"  #o#ooo#ooor#   ",
		"  #oo###ooorr#   ",
		"  #ooooooorr#    ",
		"  #rrooorr##     ",
		"  #oooorr#       ",
		"  #orr###        ",
		"  ###            ",
	], [
		"      #####      ",
		"     #wwyyy#     ",
		"    #yyyyyyo#    ",
		"   #wwwwwwwoo#   ",
		"   #yyyyyyyoO#   ",
		"   #oooooooOO#   ",
		"  #############  ",
		" #wwyyyy#wwyyyy# ",
		"#yyyyyo#yyyyyyo# ",
		"#wwwww#wwwwwwooO#",
		"#yyyyy#yyyyyyoOO#",
		"#ooooo#ooooooOOO#",
		"#################",
	], [
		"       ###       ",
		"      #wyyo#     ",
		"       #yo#      ",
		"###    #y#    ###",
		"#wy#  #wyO#  #wy#",
		"#yy#  #yyy#  #yo#",
		"#wyy##wywyy##yyo#",
		" #yyooywrwyoyyo# ",
		" #wyyywrrrwyoyo# ",
		" #oybyywryyybyo# ",
		" #oyyyyywyyyyoo# ",
		"  #ooooooooooo#  ",
		"  #wwyyyyyyyyy#  ",
		"  #ooooooooooo#  ",
		"   ###########   ",
	]
]


func _poster(index: int, primary: Color) -> StandardMaterial3D:
	var art: Array = ART[index]
	var palette: Dictionary = {"#": "301831", "G": "459631", "g": "a7ed42", "w": "fffbd7",
			"o": "ff951a", "r": "ed3635", "y": "ffdf39", "O": "b25a17", "b": "40edff"}
	var image: Image = Image.create(128, 112, false, Image.FORMAT_RGB8)
	var base: Color = primary.lerp(Color("3f129d"), 0.22)
	for y: int in range(112):
		for x: int in range(128):
			var v: Vector2 = Vector2(x - 64, y - 67)
			var ray: float = 0.12 if sin(v.angle() * 16.0) > 0 else 0.0
			image.set_pixel(x, y, base.lightened(ray + 0.5 * exp(-v.length_squared() / 1800.0)))
	for row: int in range(art.size()):
		var line: String = art[row]
		for col: int in range(line.length()):
			if line[col] != " ":
				image.fill_rect(Rect2i(30 + col * 4, 38 + row * 4, 4, 4), Color(palette[line[col]]))
	for star: Vector2i in [Vector2i(15, 53), Vector2i(108, 79), Vector2i(101, 40), Vector2i(30, 93)]:
		image.fill_rect(Rect2i(star - Vector2i(5, 1), Vector2i(12, 3)), WARM)
		image.fill_rect(Rect2i(star - Vector2i(1, 6), Vector2i(3, 14)), Color.WHITE)
	var mat: StandardMaterial3D = _material(Color.WHITE)
	mat.albedo_texture = ImageTexture.create_from_image(image)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat

# Viewport 会对可拾取的 Area3D 发出鼠标射线，命中范围固定，不随按键回弹。
func _pickable(cap: MeshInstance3D, id: String, size: Vector2, action: Callable, offset: float = 0.0) -> void:
	var area: Area3D = Area3D.new()
	area.name = id
	area.position = cap.position + Vector3.UP * offset
	area.collision_mask = 0
	area.input_ray_pickable = true
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(size.x, size.y, 0.054)
	var hit: CollisionShape3D = CollisionShape3D.new()
	hit.shape = shape
	area.add_child(hit)
	cap.get_parent().add_child(area)
	area.mouse_entered.connect(_hover.bind(cap))
	area.mouse_exited.connect(_leave.bind(cap))
	area.input_event.connect(_press.bind(cap, action))


func _hover(cap: MeshInstance3D) -> void:
	if not _at_machine or _dispensing:
		return
	_leave(_hovered)
	_leave_chute()
	_hovered = cap
	(cap.material_override as StandardMaterial3D).emission_energy_multiplier = 1.26
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)


func _leave(cap: MeshInstance3D) -> void:
	if cap != null and cap == _hovered:
		(cap.material_override as StandardMaterial3D).emission_energy_multiplier = 0.74
		_hovered = null
		if not _chute_hovered:
			Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _hover_chute() -> void:
	if not _at_machine or _dispensing or _stack.is_empty():
		return
	_leave(_hovered)
	_chute_hovered = true
	_paper.emission_energy_multiplier = 1.15
	_chute_prompt.modulate = MINT
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)


func _leave_chute() -> void:
	if not _chute_hovered:
		return
	_chute_hovered = false
	_paper.emission_energy_multiplier = 0.52
	_chute_prompt.modulate = WARM
	if _hovered == null:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _press_chute(_camera: Node, event: InputEvent, _point: Vector3, _normal: Vector3, _shape: int) -> void:
	if not _at_machine or _dispensing or _stack.is_empty():
		return
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse == null or not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	_collect_chute_tickets()


func _exit_tree() -> void:
	if _hovered != null or _chute_hovered:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _press(_camera: Node, event: InputEvent, _point: Vector3, _normal: Vector3, _shape: int,
		cap: MeshInstance3D, action: Callable) -> void:
	if not _at_machine or _dispensing:
		return
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse == null or not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	if cap.name != &"BillSlotRim":
		var push: Tween = cap.create_tween()
		push.tween_property(cap, "position:z", 0.096, BUTTON_PRESS_TIME)
		push.tween_property(cap, "position:z", 0.108, 0.09)
	action.call()


func _change_station(station: String) -> void:
	_at_machine = station == "machine"
	if not _at_machine:
		_leave(_hovered)
		_leave_chute()
	elif not _dispensing and not _stack.is_empty() and GameState.unopened_tickets.is_empty():
		_clear_stack_immediately()
		_chute_count = 0
		_sync_chute_pickup()
		_refresh_affordable()


func _select(index: int, play_sfx: bool = false) -> void:
	_selected = index
	for i: int in range(_frames.size()):
		_frames[i].material_override = _active if i == index else _steel
	if play_sfx:
		var pitch: float = SELECT_PITCHES[index] if index < SELECT_PITCHES.size() else 1.0
		EventBus.sfx_requested.emit("column_select", pitch)
	_refresh_affordable()


func _show_stock(index: int) -> void:
	_stocks[index].text = "余 %d 张" % _pools[index].get_remaining_count()


func _update_cash(cash: int, _delta: int) -> void:
	_wallet.text = "现金 $%d" % cash


func _update_credit(credit: int) -> void:
	# 七段数码管，按个位、十位……动态拓宽，至少保留两位。
	const SEGMENTS: Array[int] = [0x3f, 0x06, 0x5b, 0x4f, 0x66, 0x6d, 0x7d, 0x07, 0x7f, 0x6f]
	const BARS: Array[Rect2i] = [
		Rect2i(2, 0, 7, 2), Rect2i(9, 2, 2, 7), Rect2i(9, 11, 2, 7),
		Rect2i(2, 18, 7, 2), Rect2i(0, 11, 2, 7), Rect2i(0, 2, 2, 7), Rect2i(2, 9, 7, 2)
	]
	var digits: String = "%02d" % credit
	var panel: Image = Image.create(14 * digits.length(), 20, false, Image.FORMAT_RGB8)
	panel.fill(Color("080912"))
	for i: int in range(digits.length()):
		var mask: int = SEGMENTS[int(digits[i])]
		for j: int in range(BARS.size()):
			var bar: Rect2i = BARS[j]
			bar.position.x += i * 14 + 1
			panel.fill_rect(bar, MINT if (mask & (1 << j)) != 0 else Color("112722"))
	var mat: StandardMaterial3D = _digits.material_override as StandardMaterial3D
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = ImageTexture.create_from_image(panel)
	_digits.scale = Vector3(minf(0.148, 0.045 * digits.length()), 0.064, 1)
	_refresh_affordable()


func _refresh_affordable() -> void:
	if _dispensing:
		return
	var count: int = _affordable_count()
	if count > 0:
		_status.text = "可购 %d 张" % count
	elif _chute_count > 0:
		_status.text = "点击取票"
	else:
		_status.text = "请投钞"


func _affordable_count() -> int:
	return floori(float(GameState.machine_credit) / _themes[_selected].price)


func _insert(amount: int) -> void:
	if not GameState.insert_bill(amount):
		_status.text = "现金不足"
		EventBus.toast_requested.emit("现金不足，无法投入 $%d" % amount, "normal")
		return
	EventBus.sfx_requested.emit("bill_insert", 1.0)
	var bill: MeshInstance3D = _box(self, NOTE_SLOT + Vector3(0, -0.046, 0.27),
			Vector3(0.337, 0.002, 0.155), _material(Color("96da86"), 0.54), 0)
	bill.rotation.x = 0.32
	var ink: StandardMaterial3D = _material(Color("185539"))
	_box(bill, Vector3(0, 0.002, 0), Vector3(0.303, 0.001, 0.124), ink, 0)
	_box(bill, Vector3(0, 0.003, 0), Vector3(0.293, 0.001, 0.113), bill.material_override as StandardMaterial3D, 0)
	_mesh(bill, Vector3(0, 0.006, 0), _geo.lettering("$%d" % amount, 0.09), ink).rotation.x = -PI / 2
	var slide: Tween = bill.create_tween()
	slide.tween_property(bill, "position", NOTE_SLOT + Vector3.BACK * 0.107, 0.19)
	slide.parallel().tween_property(bill, "rotation:x", 0.0, 0.19)
	slide.tween_property(bill, "position:z", 0.017, 0.18)
	slide.tween_callback(bill.queue_free)


func _buy(all_credit: bool) -> void:
	if not _at_machine or _dispensing:
		return
	var affordable: int = _affordable_count()
	if affordable == 0:
		_status.text = "余额不足"
		EventBus.toast_requested.emit("请先投钞或选择较低单价的票", "normal")
		return
	_dispensing = true
	_leave(_hovered)
	_leave_chute()
	_set_chute_pickable(false)
	_chute_prompt.visible = false
	var pool: DealPool = _pools[_selected]
	var drawn: Array[TicketData] = pool.draw_tickets(affordable if all_credit else 1)
	# 同一条时间线避免每张票等待下一帧造成累计误差，最后一张落定再整批结算。
	var feed: Tween = create_tween()
	for i: int in range(drawn.size()):
		if i > 0:
			feed.tween_interval(FEED_INTERVAL)
		feed.tween_callback(_eject.bind(i, drawn.size()))
	feed.tween_interval(FLIGHT_TIME + 0.12)
	await feed.finished
	_dispensing = false
	if GameState.add_dispensed_tickets(drawn):
		_chute_count += drawn.size()
		_show_stock(_selected)
		EventBus.deal_updated.emit(_selected, pool.get_remaining_count(), pool.get_remaining_jackpot_count())
		_sync_chute_pickup()
		_refresh_affordable()
	else:
		_status.text = "出票失败"
		if _chute_count == 0:
			_clear_stack_immediately()
		_sync_chute_pickup()


func _set_chute_pickable(enabled: bool) -> void:
	_chute_pickup.input_ray_pickable = enabled
	_chute_pickup_shape.disabled = not enabled


func _sync_chute_pickup() -> void:
	if _dispensing or _stack.is_empty():
		_set_chute_pickable(false)
		_chute_prompt.visible = false
		return
	var min_x: float = INF
	var max_x: float = -INF
	var min_y: float = INF
	var max_y: float = -INF
	var min_z: float = INF
	var max_z: float = -INF
	const HALF_EXTENTS: Vector3 = Vector3(0.145, 0.005, 0.114)
	for ticket: Node3D in _stack:
		var p: Vector3 = ticket.position
		min_x = minf(min_x, p.x - HALF_EXTENTS.x)
		max_x = maxf(max_x, p.x + HALF_EXTENTS.x)
		min_y = minf(min_y, p.y - HALF_EXTENTS.y)
		max_y = maxf(max_y, p.y + HALF_EXTENTS.y)
		min_z = minf(min_z, p.z - HALF_EXTENTS.z)
		max_z = maxf(max_z, p.z + HALF_EXTENTS.z)
	_chute_pickup.position = Vector3((min_x + max_x) * 0.5, (min_y + max_y) * 0.5 + 0.02, (min_z + max_z) * 0.5)
	(_chute_pickup_shape.shape as BoxShape3D).size = Vector3((max_x - min_x) + 0.04, maxf(0.07, (max_y - min_y) + 0.05), (max_z - min_z) + 0.04)
	_chute_prompt.text = "点击取票 (%d张)" % _chute_count
	_chute_prompt.modulate = MINT if _chute_hovered else WARM
	_chute_prompt.visible = true
	_set_chute_pickable(true)


func _clear_stack_immediately() -> void:
	for ticket: Node3D in _stack:
		ticket.queue_free()
	_stack.clear()


func _collect_chute_tickets() -> void:
	if not _at_machine or _dispensing or _stack.is_empty():
		return
	_leave_chute()
	_set_chute_pickable(false)
	_chute_prompt.visible = false
	var collected: Array[Node3D] = _stack.duplicate()
	_stack.clear()
	_chute_count = 0
	EventBus.sfx_requested.emit("ticket_pickup", 1.0)
	for ticket: Node3D in collected:
		var lift: Tween = ticket.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		lift.tween_property(ticket, "position", ticket.position + Vector3(0.0, 0.14, 0.12), 0.22)
		lift.parallel().tween_property(ticket, "rotation:x", -0.35, 0.22)
		lift.tween_callback(ticket.queue_free)
	_refresh_affordable()
	EventBus.station_changed.emit("table")


func _eject(index: int, count: int) -> void:
	_status.text = "出票 %d/%d" % [index + 1, count]
	EventBus.sfx_requested.emit("dispense_clack", randf_range(0.95, 1.05))
	# 只保留可见的上层纸片。大额购买时循环使用已经被盖住的票。
	var ticket: Node3D
	if _stack.size() < STACK_LIMIT:
		ticket = _box(self, Vector3.ZERO, Vector3(0.256, 0.003, 0.171), _paper, 0)
		var print_face: MeshInstance3D = _mesh(ticket, Vector3(-0.037, 0.002, 0),
				_geo.plane(Vector2(0.156, 0.147)), _prints[_selected])
		print_face.name = "Artwork"
		for j: int in range(4):
			_box(ticket, Vector3(0.078, 0.002, (j - 1.5) * 0.029), Vector3(0.048, 0.001, 0.012), _ink, 0)
	else:
		ticket = _stack.pop_front()
		(ticket.get_node("Artwork") as MeshInstance3D).material_override = _prints[_selected]
		for old: Node3D in _stack:
			old.position.y -= 0.004
	var landing: Vector2 = Vector2(randf_range(-0.174, 0.174), randf_range(0.187, 0.223))
	var yaw: float = randf_range(-0.24, 0.24)
	ticket.position = Vector3(0, 0.412, -0.02)
	ticket.rotation = Vector3.ZERO
	# 用当前纸堆中的次序决定落点，连发超过堆高时，空中的几张也能逐层叠放。
	_stack.append(ticket)
	ticket.create_tween().tween_method(_flight.bind(ticket, landing, yaw), 0.0, 1.0, FLIGHT_TIME)


func _flight(t: float, sheet: Node3D, landing: Vector2, yaw: float) -> void:
	var progress: float = 1.0 - (1.0 - t) * (1.0 - t)
	var height: float = 0.262 + _stack.find(sheet) * 0.004
	sheet.position = Vector3(landing.x * progress, lerpf(0.412, height, t * t), lerpf(-0.02, landing.y, progress))
	sheet.rotation = Vector3(0.74 * sin(PI * t), yaw * progress, yaw * sin(TAU * t))


# 直接合成进钞、选槽、出票与取票短音，复用音频缓冲区。
func _build_sounds() -> void:
	for kind: StringName in [&"bill_insert", &"dispense_clack", &"column_select", &"ticket_pickup"]:
		_sound_players[kind] = _make_sound(kind)
	EventBus.sfx_requested.connect(_on_sfx_requested)


func _on_sfx_requested(id: String, pitch: float) -> void:
	var key: StringName = StringName(id)
	if not _sound_players.has(key):
		return
	var player: AudioStreamPlayer = _sound_players[key] as AudioStreamPlayer
	player.pitch_scale = pitch
	player.play()


func _make_sound(kind: StringName) -> AudioStreamPlayer:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var data: PackedByteArray = PackedByteArray()
	var length: float = 0.078
	match kind:
		&"bill_insert":
			length = 0.36
		&"column_select":
			length = 0.11
		&"ticket_pickup":
			length = 0.14
	data.resize(2 * roundi(wav.mix_rate * length))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 42
	var prev_noise: float = 0.0
	for i: int in range(data.size() >> 1):
		var t: float = float(i) / wav.mix_rate
		var noise: float = rng.randf_range(-1, 1)
		var sample: float = 0.0
		match kind:
			&"bill_insert":
				var buzz: float = sin(TAU * (215.0 + 180.0 * t) * t)
				sample = sin(PI * t / length) * (0.16 * buzz + 0.34 * noise * absf(sin(95.0 * t)))
			&"dispense_clack":
				sample = exp(-85.0 * t) * (0.5 * noise + 0.38 * sin(4200.0 * t))
				if t > 0.023:
					sample += exp(-105.0 * (t - 0.023)) * (0.28 * noise + 0.43 * sin(1610.0 * t))
			&"column_select":
				# 微动开关先咬合，键帽触底时再传出较轻的空腔声。
				var snap: float = 0.21 * (noise - prev_noise) + 0.24 * sin(TAU * 2460.0 * t)
				sample = exp(-375.0 * t) * snap
				sample += 0.28 * exp(-170.0 * t) * sin(TAU * 765.0 * t)
				var phase: float = 235.0 * t + 0.65 * (1.0 - exp(-260.0 * t))
				sample += 0.44 * exp(-84.0 * t) * sin(TAU * phase)
				if t > BUTTON_PRESS_TIME:
					var dt: float = t - BUTTON_PRESS_TIME
					sample += exp(-310.0 * dt) * (0.22 * noise + 0.16 * sin(TAU * 1530.0 * dt))
					sample += 0.21 * exp(-105.0 * dt) * sin(TAU * 510.0 * dt)
			&"ticket_pickup":
				var hp: float = (noise - prev_noise) * 0.5
				var env: float = sin(PI * t / length) * (0.68 + 0.32 * sin(TAU * 15.0 * t))
				sample = env * (0.52 * hp + 0.18 * exp(-24.0 * t) * sin(TAU * (480.0 + 360.0 * t / length) * t))
		prev_noise = noise
		data.encode_s16(i * 2, clampi(roundi(24000.0 * sample), -32767, 32767))
	wav.data = data
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.stream = wav
	player.max_polyphony = 4
	add_child(player)
	return player
