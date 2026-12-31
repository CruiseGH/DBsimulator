extends RefCounted

## 只读取原有滚筒和拉杆的姿态，机械传动不参与停位或结算。
const Detail = preload("res://scripts/scene/machined_detail.gd")
const Cabinet = preload("res://scripts/slot/slot_cabinet_builder.gd")
var _brass: Material
var _steel: Material
var _dark: Material
var _bronze: Material = Detail.bronze()
var _wheels: Array[Node3D] = []
var _pinions: Array[Node3D] = []
var _brake_discs: Array[Node3D] = [null, null, null]
var _spring: Node3D
var _plunger: Node3D
var _note: Node3D
var _slip: Node3D
var _note_time: float = 0.0
var _slip_time: float = 0.0


func build(rig: Node3D, pivot: Node3D, knob: Node3D, mats: Dictionary,
		lamps: Array[StandardMaterial3D], payout_light: StandardMaterial3D) -> void:
	_brass = mats[&"brass_bezel"] as Material
	_steel = mats[&"chrome"] as Material
	_dark = mats[&"well"] as Material
	var d: Detail = Detail.new()
	for i: int in range(Cabinet.REEL_XS.size()):
		var x: float = Cabinet.REEL_XS[i] * 1000
		# 齿轮检视窗位于滚筒上沿外侧，齿距相同的 16 齿与 8 齿轮反向啮合。
		var at: Vector3 = Vector3(x, 1644, 461)
		d.block(at, Vector3(108, 54, 12), _dark, 6)
		_wheels.append(_gear(rig, at + Vector3(-10, 0, 11), 16, _bronze))
		_pinions.append(_gear(rig, at + Vector3(20, 0, 11), 8, _bronze))
		var socket: Vector3 = Vector3(x, 1142, 461)
		d.block(socket, Vector3(122, 21, 5), _dark, 2)
		for j: int in range(-1, 2):
			d.disc(socket + Vector3(j * 38, 0, 4), 8, 4, _bronze)
			d.disc(socket + Vector3(j * 38, 0, 7), 6, 4, lamps[(i + absi(j)) % 3])
	d.rim(Vector3(0, 376, 489), Vector2(244, 30), 3, 6, 9, _dark)
	for j: int in range(-2, 3):
		d.block(Vector3(j * 44, 376, 490), Vector3(32, 10, 5), payout_light, 2)
	d.finish(rig, "ReelInspectionPorts")
	d.drum(147, 7, 5, _dark, _steel)
	_slip = d.finish(rig, "TicketFeed")
	_slip.position = Vector3(-0.445, 1.020, 0.472)
	d.drum(190, 5.5, 6, _dark, _steel)
	_note = d.finish(rig, "NoteFeed")
	_note.position = Vector3(0.360, 1.049, 0.474)
	_build_handle(pivot, knob, mats[&"leather"] as Material)


func _gear(rig: Node3D, center: Vector3, teeth: int, metal: Material) -> Node3D:
	var d: Detail = Detail.new()
	var r: float = teeth * 1.25
	d.ring(Vector3.ZERO, r - 1.4, r - 5.0, 6, metal)
	for j: int in range(teeth):
		var axis: Basis = Basis(Vector3.BACK, TAU * j / teeth)
		d.block(axis.y * r, Vector3(3.6, 4.6, 5), metal, 0.65, axis)
		if teeth == 16 and j % 2 == 0:
			d.block(axis.y * 10, Vector3(3, 13, 4), metal, 0.6, axis)
	d.disc(Vector3.ZERO, 6, 8, _bronze)
	d.screw(Vector3.BACK * 5, 4, _steel, _dark)
	var result: Node3D = d.finish(rig, "DriveWheel" if teeth == 16 else "Pinion")
	result.position = center * Detail.MM
	return result


func _build_handle(pivot: Node3D, knob: Node3D, leather: Material) -> void:
	var d: Detail = Detail.new()
	d.disc(Vector3(41, 0, 0), 46, 43, _dark, Detail.ACROSS)
	for x: int in [21, 58]:
		d.ring(Vector3(x, 0, 0), 48, 32, 9, _brass, Detail.ACROSS)
	for j: int in range(16):
		var axis: Basis = Basis(Vector3.RIGHT, j * TAU / 16)
		d.block(Vector3.RIGHT * 40 + axis.z * 46, Vector3(28, 8, 6), _bronze, 1, axis)
	d.block(Vector3(63, 33, 14), Vector3(52, 60, 51), _bronze, 9, Basis(Vector3.BACK, -0.26))
	d.ring(Vector3(64, 30, 41), 19, 12, 7, _brass)
	d.screw(Vector3(64, 30, 43), 11, _steel, _dark)
	d.finish(pivot, "Ratchet")
	# 导杆从铰座伸向握把，压簧、滑套共用同一条倾斜轴线。
	var guide: Node3D = Node3D.new()
	guide.name = "ShockAbsorber"
	guide.position = Vector3(0.072, 0.062, 0.024)
	guide.rotation.x = 0.107
	pivot.add_child(guide)
	d.disc(Vector3.UP * 2, 29, 10, _brass, Basis.IDENTITY)
	d.disc(Vector3.UP * 51, 21, 98, _steel, Basis.IDENTITY)
	d.finish(guide, "Guide")
	var turns: PackedVector3Array = PackedVector3Array()
	for i: int in range(109):
		var angle: float = i * TAU / 18
		turns.append(Vector3(26 * cos(angle), 92 * i / 108.0, 26 * sin(angle)))
	d.wire(turns, 3.6, _bronze)
	_spring = d.finish(guide, "ReturnSpring")
	_spring.position.y = 0.007
	d.disc(Vector3.ZERO, 29, 9, _brass, Basis.IDENTITY)
	d.disc(Vector3.UP * 12, 24, 16, _dark, Basis.IDENTITY)
	_plunger = d.finish(guide, "Piston")
	set_pull(0.0)
	d.disc(Vector3(5, -106, -7), 19, 104, leather, Basis(Vector3.RIGHT, 0.09))
	for y: int in [193, 202, 282, 291]:
		d.disc(Vector3(5, y - 348, -7 + (y - 242) * 0.09), 21.5, 6, _bronze, Basis(Vector3.RIGHT, 0.09))
	d.ring(Vector3.ZERO, 43, 39, 5, _brass, Basis.IDENTITY)
	d.ring(Vector3(0, 0, 40), 14, 10, 4, _brass)
	d.block(Vector3(0, 0, 43), Vector3(8, 8, 2), _steel, 0.7, Basis(Vector3.BACK, PI / 4))
	# 握把随普通球头一同隐藏，升级款拥有单独的握把。
	d.finish(knob, "EnamelGrip")


func build_counterweight(arm: Node3D, drum: Node3D, leather: Material) -> void:
	var d: Detail = Detail.new()
	var axes: Basis = Basis(Vector3.RIGHT, 0.092)
	var grip: Vector3 = Vector3(66, 258, 44)
	d.disc(grip, 23, 78, leather, axes)
	for side: int in [-1, 1]:
		d.disc(grip + axes.y * (side * 36), 25, 5, _bronze, axes)
	d.finish(arm, "LeatherGrip")
	d.ring(Vector3.BACK * 21, 44, 40, 4, _bronze)
	d.ring(Vector3.BACK * 16, 72, 63, 5, _dark)
	for i: int in range(8):
		var radial: Basis = Basis(Vector3.BACK, TAU * i / 8)
		d.block(Vector3.BACK * 19 + radial.y * 67, Vector3(3, 7, 3), _brass, 0.5, radial)
	d.finish(drum, "GraduatedRim")


func build_brake_disc(coil: Node3D, side: int) -> void:
	# 安装点在左右电磁铁下方，局部坐标以毫米计。
	var d: Detail = Detail.new()
	d.disc(Vector3(0, -154, 6), 35, 13, _dark)
	d.ring(Vector3(0, -154, 14), 35, 30, 8, _bronze)
	d.block(Vector3(0, -127, 20), Vector3(23, 27, 12), _brass, 4)
	d.finish(coil, "CaliperMount", true)
	d.disc(Vector3.ZERO, 29, 5, _steel)
	d.disc(Vector3.BACK * 4, 14, 5, _bronze)
	d.screw(Vector3.BACK * 7, 8, _brass, _dark)
	for i: int in range(5):
		var axis: Basis = Basis(Vector3.BACK, TAU * i / 5)
		d.block(axis.y * 21 + Vector3.BACK * 3, Vector3(4, 10, 2), _dark, 0.7, axis * Basis(Vector3.BACK, 0.4))
	var rotor: Node3D = d.finish(coil, "BrakeDisc", true)
	rotor.position = Vector3(0, -154, 13)
	_brake_discs[0 if side < 0 else 2] = rotor


func build_conduit(parent: Node3D, side: int, start: int, height: int) -> void:
	var d: Detail = Detail.new()
	var from: Vector3 = Vector3(side * start, height, 32)
	var to: Vector3 = Vector3(side * 161, height - 24, 32)
	d.wire(PackedVector3Array([from, from + Vector3(side * 13, 0, 0),
		to - Vector3(side * 11, 0, 0), to]), 8, _bronze)
	d.disc(from, 11, 15, _steel, Detail.ACROSS)
	d.disc(to, 11, 14, _brass, Detail.ACROSS)
	d.finish(parent, "CabinetConnections")


func set_pull(ratio: float) -> void:
	if _spring != null:
		_spring.scale.y = 1.0 - 0.38 * ratio
		_plunger.position.y = _spring.position.y + 0.092 * _spring.scale.y


func feed_bill() -> void:
	_note_time = 0.38


func feed_ticket() -> void:
	_slip_time = 0.34


func sync_reel(i: int, angle: float) -> void:
	_wheels[i].rotation.z = -angle
	_pinions[i].rotation.z = 2.0 * angle + PI / 8.0
	if _brake_discs[i] != null:
		_brake_discs[i].rotation.z = -angle if i == 0 else angle


func reset_feeds() -> void:
	_note_time = 0.0
	_slip_time = 0.0


func advance_feeds(delta: float) -> void:
	if _note_time > 0:
		var step: float = minf(_note_time, delta)
		_note.rotation.x -= step * 27
		_note_time -= step
	if _slip_time > 0:
		var step: float = minf(_slip_time, delta)
		_slip.rotation.x += step * 22
		_slip_time -= step
