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
var _spools: Array[Node3D] = []
var _record_lamp: StandardMaterial3D
var _record_glow: StandardMaterial3D
var _tape_speed: float = 0.0


func build(rig: Node3D, pivot: Node3D, knob: Node3D, mats: Dictionary,
		lamps: Array[StandardMaterial3D], payout_light: StandardMaterial3D) -> void:
	_brass = mats[&"brass_bezel"] as Material
	_steel = mats[&"chrome"] as Material
	_dark = mats[&"well"] as Material
	var d: Detail = Detail.new()
	var gunmetal: Material = mats[&"steel"] as Material
	var bezel_steel: Material = mats[&"bezel"] as Material

	# 三组同模数传动轮共用烟色检视窗，轮轴与下方对应的滚筒相连。
	const GEAR_Y: float = 1642.0
	const PITCH_SCALE: float = 1.48
	d.block(Vector3(0, GEAR_Y, 468), Vector3(752, 75, 5), _dark, 2)
	d.rim(Vector3(0, GEAR_Y, 475), Vector2(760, 80), 5, 17, 9, bezel_steel)
	d.rim(Vector3(0, GEAR_Y, 484), Vector2(752, 72), 2, 3, 7, gunmetal)
	for dy: int in [-17, 17]:
		d.disc(Vector3(0, GEAR_Y + dy, 473), 3.2, 738, gunmetal, Detail.ACROSS)
	for bx: float in [-352.0, -118.0, 118.0, 352.0]:
		d.block(Vector3(bx, GEAR_Y, 475), Vector3(18, 68, 10), bezel_steel, 3)
		for dy: int in [-22, 22]:
			d.screw(Vector3(bx, GEAR_Y + dy, 481), 4, _steel, _dark)
	for i: int in range(Cabinet.REEL_XS.size()):
		var x: float = Cabinet.REEL_XS[i] * 1000
		var at: Vector3 = Vector3(x - 10 * PITCH_SCALE, GEAR_Y, 479)
		_wheels.append(_gear(rig, at, 16, _bronze, PITCH_SCALE))
		_pinions.append(_gear(rig, at + Vector3(30 * PITCH_SCALE, 0, 0), 8, _steel, PITCH_SCALE))
		for side: int in [-1, 1]:
			var hub: Vector3 = Vector3(x + side * 84, GEAR_Y, 475)
			d.block(hub, Vector3(37, 25, 8), gunmetal, 3)
			d.disc(hub + Vector3.BACK * 5, 10, 5, _dark)
			d.ring(hub + Vector3.BACK * 8, 8, 5, 3, _brass)
			d.disc(hub + Vector3.BACK * 9, 4, 3, lamps[(i + 1) % 3])
		var socket: Vector3 = Vector3(x, 1142, 461)
		d.block(socket, Vector3(122, 21, 5), _dark, 2)
		for j: int in range(-1, 2):
			d.disc(socket + Vector3(j * 38, 0, 4), 8, 4, bezel_steel)
			d.disc(socket + Vector3(j * 38, 0, 7), 6, 4, lamps[(i + absi(j)) % 3])
	d.rim(Vector3(0, 376, 489), Vector2(244, 30), 3, 6, 9, _dark)
	for j: int in range(-2, 3):
		d.block(Vector3(j * 44, 376, 490), Vector3(32, 10, 5), payout_light, 2)
	d.finish(rig, "ReelInspectionPorts")
	# 检视窗前嵌保护玻璃盖板（略带冷灰反光，将齿轮真实封入槽内）
	var glass_mesh: QuadMesh = QuadMesh.new()
	glass_mesh.size = Vector2(0.748, 0.068)
	var glass_mat: StandardMaterial3D = StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.18, 0.14, 0.32, 0.14)
	glass_mat.roughness = 0.12
	glass_mat.metallic = 0.15
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var glass: MeshInstance3D = MeshInstance3D.new()
	glass.name = "GearWindowGlass"
	glass.position = Vector3(0.0, GEAR_Y * Detail.MM, 0.487)
	glass.mesh = glass_mesh
	glass.material_override = glass_mat
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(glass)
	d.drum(147, 7, 5, _dark, _steel)
	_slip = d.finish(rig, "TicketFeed")
	_slip.position = Vector3(-0.445, 1.020, 0.472)
	d.drum(190, 5.5, 6, _dark, _steel)
	_note = d.finish(rig, "NoteFeed")
	_note.position = Vector3(0.360, 1.049, 0.474)
	_build_handle(pivot, knob, mats[&"leather"] as Material)


# 夹在左侧门框上的双盘机。走带仅跟随送钞与出票机构，不读写金额。
func build_recorder(unit: Node3D, mats: Dictionary, lamp: StandardMaterial3D, glow: StandardMaterial3D) -> void:
	var rig: Node3D = unit.get_parent_node_3d()
	_record_lamp = lamp
	_record_glow = glow
	_record_glow.albedo_color.a = 0.0
	var d: Detail = Detail.new()
	var paint: Material = mats[&"oxblood"] as Material
	var casing: Material = mats[&"bezel"] as Material
	var nickel: Material = mats[&"satin"] as Material
	var foil: StandardMaterial3D = (mats[&"champagne"] as StandardMaterial3D).duplicate() as StandardMaterial3D
	foil.emission_enabled = true
	foil.emission = Color("#ffbc7f")
	foil.emission_energy_multiplier = 0.24
	var tape: Material = mats[&"insulation"] as Material
	for y: int in [472, 610]:
		d.block(Vector3(-657, y, 355), Vector3(136, 27, 37), nickel, 4)
		d.block(Vector3(-706, y, 385), Vector3(40, 28, 58), casing, 3)
	d.finish(rig, "RecorderClamps")

	# 酒红冲压壳、开盖的带仓和两侧护角。
	d.block(Vector3.ZERO, Vector3(198, 216, 76), casing, 12)
	d.block(Vector3(0, 0, 39), Vector3(194, 210, 16), paint, 6)
	d.block(Vector3(0, 7, 48), Vector3(184, 128, 4), _dark, 2)
	d.rim(Vector3(0, 7, 50), Vector2(186, 131), 5, 8, 8, nickel)
	for side: int in [-1, 1]:
		d.block(Vector3(96 * side, 0, 24), Vector3(10, 164, 57), nickel, 3)
		for edge: int in [-1, 1]:
			d.screw(Vector3(side * 83, edge * 89, 48), 6, _steel, _dark)
		# 胶带从两个带盘的外侧绕过导轮和中央磁头。
		d.disc(Vector3(46 * side, 21, 53), 39, 6, _bronze)
		d.disc(Vector3(46 * side, 21, 57), 36, 3, _dark)
		d.disc(Vector3(71 * side, -33, 56), 10, 12, _steel)
		d.disc(Vector3(71 * side, -33, 63), 5, 4, _dark)
		d.wire(PackedVector3Array([Vector3(84 * side, 21, 55), Vector3(81 * side, -32, 55),
			Vector3(78 * side, -40, 55), Vector3(71 * side, -43, 55), Vector3(0, -43, 55)]), 2, foil)
	d.block(Vector3(0, -36, 57), Vector3(55, 18, 14), nickel, 2)
	d.block(Vector3(0, -37, 65), Vector3(36, 9, 3), casing, 1)
	# 歪贴的识别胶带、录制灯和散热长孔。
	d.block(Vector3(-6, 87, 49), Vector3(125, 29, 3), tape, 1, Basis(Vector3.BACK, 0.046))
	d.ring(Vector3(-62, -80, 49), 13, 9, 8, _steel)
	d.disc(Vector3(-62, -80, 52), 9, 6, lamp)
	for i: int in range(5):
		d.block(Vector3(9 + i * 12, -79, 48), Vector3(6, 23, 4), _dark, 1, Basis(Vector3.BACK, -0.23))
	d.finish(unit, "TapeTransport")

	for side: int in [-1, 1]:
		d.ring(Vector3.ZERO, 36, 29, 5, foil)
		d.disc(Vector3.ZERO, 13, 8, nickel)
		d.screw(Vector3.BACK * 5, 7, _steel, _dark)
		for j: int in range(3):
			var axis: Basis = Basis(Vector3.BACK, TAU * j / 3.0)
			d.block(axis.y * 21, Vector3(10, 21, 4), foil, 1, axis)
		d.block(Vector3(0, 30, 3), Vector3(8, 10, 2), tape, 0.5)
		var spool: Node3D = d.finish(unit, "Supply" if side < 0 else "Takeup")
		spool.position = Vector3(side * 46, 21, 62) * Detail.MM
		spool.rotation.z = side * 0.41
		_spools.append(spool)
	_build_recorder_leads(rig, unit, mats)


func _build_recorder_leads(rig: Node3D, unit: Node3D, mats: Dictionary) -> void:
	var d: Detail = Detail.new()
	var rubber: Material = mats[&"rubber"] as Material
	var red: Material = mats[&"splice_red"] as Material
	# 两芯线接在出票器左侧窄边，绕开按键和出纸路径。
	d.block(Vector3(-566, 952, 459), Vector3(38, 74, 24), rubber, 4)
	for side: int in [-1, 1]:
		var port: Vector3 = Vector3(-566, 952 - 16 * side, 473)
		var jack: Vector3 = unit.position / Detail.MM + unit.basis * Vector3(35 + 28 * side, 107, 5)
		d.disc(port, 14, 9, _brass)
		d.disc(port + Vector3.BACK * 9, 10, 12, rubber)
		d.disc(jack + Vector3.UP * 9, 11, 23, _steel, Basis.IDENTITY)
		var path: PackedVector3Array = PackedVector3Array()
		for k: int in range(25):
			path.append((jack + Vector3.UP * 19).bezier_interpolate(
				jack + Vector3(-10, 204, 90), port + Vector3(-178 + 17 * side, -44, 76),
				port + Vector3.BACK * 13, float(k) / 24.0))
		d.wire(path, 7, red if side < 0 else rubber)
		d.wire(path.slice(0, 3), 10, rubber)
		d.wire(path.slice(22), 10, rubber)
		d.wire(path.slice(21, 23), 11, _bronze)
	d.finish(rig, "PrinterLeads")


func _gear(rig: Node3D, center: Vector3, teeth: int, metal: Material, pitch_scale: float = 1.0) -> Node3D:
	var d: Detail = Detail.new()
	var r: float = teeth * 1.25 * pitch_scale
	d.ring(Vector3.ZERO, r - 2.1 * pitch_scale, r - 4.4 * pitch_scale, 4.5, metal)
	for j: int in range(teeth):
		var axis: Basis = Basis(Vector3.BACK, TAU * j / teeth)
		d.block(axis.y * (r - 0.4 * pitch_scale), Vector3(3.2 * pitch_scale, 4.2 * pitch_scale, 4.0), metal, 0.55 * pitch_scale, axis)
		if teeth == 16 and j % 2 == 0:
			d.block(axis.y * (10.0 * pitch_scale), Vector3(3.1 * pitch_scale, 13.0 * pitch_scale, 3.2), metal, 0.5 * pitch_scale, axis)
	d.disc(Vector3.ZERO, 4.8 * pitch_scale, 5.8, _bronze)
	d.screw(Vector3.BACK * 3.4, 3.0 * pitch_scale, _steel, _dark)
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
	_tape_speed = 0.0
	_record_lamp.emission_energy_multiplier = 0.06
	_record_glow.albedo_color.a = 0.0


func advance_feeds(delta: float) -> void:
	var running: bool = _note_time > 0.0 or _slip_time > 0.0
	if running or _tape_speed > 0.0:
		_tape_speed = move_toward(_tape_speed, 12.0 if running else 0.0, delta * (110.0 if running else 48.0))
		for spool: Node3D in _spools:
			spool.rotation.z += _tape_speed * delta
		_record_lamp.emission_energy_multiplier = 0.06 + _tape_speed * 0.22
		_record_glow.albedo_color.a = _tape_speed / 12.0
	if _note_time > 0:
		var step: float = minf(_note_time, delta)
		_note.rotation.x -= step * 27
		_note_time -= step
	if _slip_time > 0:
		var step: float = minf(_slip_time, delta)
		_slip.rotation.x += step * 22
		_slip_time -= step
