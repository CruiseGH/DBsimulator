extends RefCounted

## 撕票机外接件。静态件按材质合批，传动件独立挂轴。加工尺寸为毫米。
const Detail = preload("res://scripts/scene/machined_detail.gd")
const Aged = preload("res://scripts/slot/slot_aged_surfaces.gd")
const OUTPUT_TEETH: int = 16
const MOTOR_TEETH: int = 10

var putty: Material = Aged.serviced_metal(&"putty", 2.8)
var petrol: Material = Aged.serviced_metal(&"petrol", 2.6)
var _orange: Material = Aged.serviced_metal(&"signal", 3.2)
var _steel: Material = Aged.serviced_metal(&"steel", 3.2)
var _brass: Material = Aged.serviced_metal(&"brass", 3.4)
var _iron: Material = Aged.serviced_metal(&"gunmetal", 3.4)
var _board: Material = Aged.serviced_metal(&"jade", 3.0)
var _wire: Material = Aged.serviced_metal(&"enamel", 3.0)
var _black: Material
var _led: Material
var _output: Node3D
var _motor: Node3D
var _d: Detail = Detail.new()


func build(machine: Node3D, rubber: Material, led: Material) -> Node3D:
	_black = rubber
	_led = led
	var meter: Node3D = Node3D.new()
	meter.name = "FeedMeter"
	meter.position = Vector3(-0.867, 1.685, 0.019)
	meter.rotation = Vector3(-0.065, 0.18, 0.072)
	machine.add_child(meter)
	_monitor(meter)
	_harness(machine, meter)
	_gearbox(machine)
	return meter


func _monitor(meter: Node3D) -> void:
	_d.block(Vector3(0, 8, -49), Vector3(273, 206, 157), _iron, 21)
	_d.block(Vector3.ZERO, Vector3(318, 254, 112), putty, 17)
	_d.rim(Vector3(0, 0, 55), Vector2(307, 244), 6, 6, 16, _steel)
	_d.block(Vector3(0, 19, 60), Vector3(285, 187, 24), _black, 11)
	_d.rim(Vector3(0, 19, 74), Vector2(284, 186), 18, 23, 24, _iron)
	_d.rim(Vector3(0, 19, 76), Vector2(252, 154), 4, 6, 15, _brass)
	for side: int in [-1, 1]:
		for i: int in range(10):
			_d.block(Vector3(side * 159, 76 - i * 15, -7), Vector3(3, 7, 61), _black, 1)
		_d.screw(Vector3(143 * side, -103, 58), 6, _iron, _black)
	for i: int in range(7):
		_d.block(Vector3(-114 + i * 11, -96, 57), Vector3(6, 23, 4), _black, 1)
	_d.block(Vector3(3, -96, 58), Vector3(88, 28, 6), _iron, 3)
	_d.disc(Vector3(103, -96, 63), 19, 15, _black)
	_d.disc(Vector3(103, -96, 73), 15, 9, _steel)
	_d.block(Vector3(99, -90, 78), Vector3(4, 13, 2), _black, 0, Basis(Vector3.BACK, 0.58))
	_d.disc(Vector3(67, -96, 59), 8, 8, _iron)
	_d.disc(Vector3(67, -96, 64), 5, 4, _led)
	# 后配的绑带从顶部压住掉角的左侧外壳。
	_d.block(Vector3(-112, 115, 7), Vector3(38, 32, 126), _orange, 4)
	_d.screw(Vector3(-112, 117, 72), 7, _steel, _black)
	_d.finish(meter, "CounterHousing")


func _harness(machine: Node3D, meter: Node3D) -> void:
	for y: int in [1616, 1755]:
		_d.block(Vector3(-735, y, -33), Vector3(222, 41, 45), _steel, 6)
		_d.disc(Vector3(-690, y, -8), 17, 18, _brass)
		_d.screw(Vector3(-690, y, 4), 11, _iron, _black)
	# 两根短横梁将拆去盖板的转接盒固定在门外，避开门轴。
	for y: int in [1120, 1350]:
		_d.block(Vector3(-744, y, -19), Vector3(166, 27, 30), _steel, 4)
	_d.block(Vector3(-791, 1235, 7), Vector3(133, 329, 52), _iron, 9)
	_d.block(Vector3(-791, 1235, 35), Vector3(114, 306, 9), _board, 3)
	_d.rim(Vector3(-791, 1235, 41), Vector2(131, 327), 6, 23, 8, _steel)
	for i: int in range(3):
		var y: int = 1307 - i * 56
		_d.block(Vector3(-807, y, 48), Vector3(57, 35, 17), _black, 3)
		for k: int in range(6):
			for side: int in [-1, 1]:
				_d.block(Vector3(-827 + 8 * k, y + 19 * side, 45), Vector3(4, 10, 9), _steel)
		_d.disc(Vector3(-760, y, 55), 11, 32, petrol)
		_d.disc(Vector3(-760, y, 71), 9, 3, _steel)
	# 铜箔沿板边引到接线柱，避开芯片针脚。
	for i: int in range(3):
		var x: int = -772 + 7 * i
		var y: int = 1281 - i * 56
		_d.block(Vector3(x, y, 40), Vector3(4, 30, 2), _brass)
		_d.block(Vector3(x - 13, y - 15, 40), Vector3(28, 3, 2), _brass)
		_d.block(Vector3(-824 + i * 15, 1170, 43), Vector3(9, 6, 6), _led if i == 0 else _brass)
	for y: int in [1114, 1348]:
		_d.screw(Vector3(-851, y, 54), 6, _brass, _black)
		_d.screw(Vector3(-731, y, 54), 6, _brass, _black)
	_d.block(Vector3(-791, 1136, 46), Vector3(89, 34, 16), _orange, 3)
	for i: int in range(4):
		_d.screw(Vector3(-821 + i * 20, 1136, 56), 7, _steel, _black)
	for i: int in range(3):
		var a: Vector3 = (meter.transform * Vector3(-0.102 + 0.087 * i, -0.127, 0.011)) * 1000
		var b: Vector3 = Vector3(-827 + 36 * i, 1364, 55)
		_d.disc(a, 17, 33, _brass, Basis.IDENTITY)
		_d.ring(b, 16, 10, 25, _brass)
		_d.cable(PackedVector3Array([a, a + Vector3(0, -58, 0),
			Vector3(a.x + 7, 1410 + i * 18, 94), b + Vector3(-23, 0, 61), b + Vector3(0, 0, 33), b]),
			11 if i == 0 else 8, [_black, _wire, _orange][i])
	for i: int in range(2):
		var x: int = -820 + 55 * i
		var y: int = 828 + 43 * i
		_d.disc(Vector3(x, 1075, 32), 15, 39, _brass, Basis.IDENTITY)
		_d.cable(PackedVector3Array([Vector3(x, 1075, 32), Vector3(x, 988, 42),
			Vector3(x + 32, y + 39, 77), Vector3(-736 + i * 28, y, 88),
			Vector3(-662, y, 88), Vector3(-648, y, 44)]), 10 if i == 0 else 8, _black if i == 0 else _wire)
		_d.disc(Vector3(-648, y, 42), 18, 18, _steel)
		_d.ring(Vector3(-648, y, 56), 17, 10, 12, _brass)
	_d.block(Vector3(-786, 986, 44), Vector3(96, 18, 32), _steel, 6)
	_d.screw(Vector3(-786, 986, 62), 6, _iron, _black)
	_d.finish(machine, "FeedHarness")


func _gear(teeth: int, metal: Material) -> void:
	var pitch: float = teeth * 4.0
	_d.ring(Vector3.ZERO, pitch - 5, pitch - 15, 17, metal)
	for i: int in range(teeth):
		var axis: Basis = Basis(Vector3.BACK, TAU * i / teeth)
		_d.block(axis.y * pitch, Vector3(11, 13, 16), metal, 1.4, axis)
	for i: int in range(5):
		var axis: Basis = Basis(Vector3.BACK, TAU * i / 5.0)
		_d.block(axis.y * (pitch * 0.5 - 3), Vector3(11, pitch - 20, 12), metal, 2, axis)
	_d.disc(Vector3.ZERO, 17, 24, metal)
	_d.screw(Vector3(0, 0, 14), 11, _steel, _black)
	_d.block(Vector3(0, pitch - 10, 9), Vector3(7, 9, 2), putty)


func _gearbox(machine: Node3D) -> void:
	# 水平送纸轴接直角减速箱。拆除下半截护罩后保留翻起的上盖和安装耳。
	_d.disc(Vector3(632, 376, 74), 19, 183, _steel, Detail.ACROSS)
	for x: int in [584, 606, 673]:
		_d.disc(Vector3(x, 376, 74), 28, 15, _brass, Detail.ACROSS)
	_d.block(Vector3(735, 398, 72), Vector3(169, 141, 116), petrol, 14)
	_d.block(Vector3(764, 449, 130), Vector3(180, 307, 42), _iron, 17)
	_d.rim(Vector3(764, 449, 152), Vector2(180, 307), 8, 14, 17, _steel)
	for y: int in [376, 480]:
		_d.disc(Vector3(764, y, 163), 24, 24, _steel)
	_d.disc(Vector3(764, 480, 65), 67, 159, _steel)
	_d.ring(Vector3(764, 376, 155), 73, 69, 6, petrol)
	_d.ring(Vector3(764, 480, 155), 48, 44, 6, _brass)
	for s: int in [-1, 1]:
		_d.screw(Vector3(764 + s * 69, 319, 155), 8, _brass, _black)
	_d.cable(PackedVector3Array([Vector3(794, 515, 73), Vector3(883, 534, 78),
		Vector3(866, 647, 81), Vector3(750, 690, 103), Vector3(690, 698, 52)]), 10, _wire)
	_d.disc(Vector3(690, 698, 42), 19, 28, _brass)
	_d.block(Vector3(721, 683, 22), Vector3(106, 70, 34), _steel, 8)
	_d.screw(Vector3(756, 680, 41), 8, _iron, _black)
	var tilt: Basis = Basis(Vector3.BACK, -0.105)
	var cap: Vector3 = Vector3(768, 579, 134)
	_d.block(cap, Vector3(205, 95, 141), _orange, 10, tilt)
	for i: int in range(7):
		var slit: Basis = tilt * Basis(Vector3.BACK, -0.31)
		_d.block(cap + tilt * Vector3((i - 3) * 17, 5, 71), Vector3(9, 49, 5), _black, 2, slit)
	for s: int in [-1, 1]:
		_d.screw(cap + tilt * Vector3(s * 83, 7, 72), 9, _steel, _black)
	# 取票口换过的包角压住原有橡胶，黄黑斜纹只保留在两端。
	for side: int in [-1, 1]:
		var guard: Material = _orange if side < 0 else _steel
		_d.block(Vector3(side * 552, 231, 377), Vector3(106, 54, 13), guard, 5)
		for x: int in [518, 583]:
			_d.screw(Vector3(side * x, 231, 385), 7, _iron, _black)
		for j: int in range(6):
			_d.block(Vector3(side * (477 - j * 24), 232, 375), Vector3(13, 27, 3),
				_brass, 1, Basis(Vector3.BACK, -side * 0.5))
	_d.finish(machine, "ReductionCase")
	_gear(OUTPUT_TEETH, _brass)
	_output = _d.finish(machine, "DeliveryGear")
	_output.position = Vector3(0.764, 0.376, 0.183)
	_gear(MOTOR_TEETH, _steel)
	_motor = _d.finish(machine, "MotorPinion")
	_motor.position = Vector3(0.764, 0.480, 0.183)
	_motor.rotation.z = PI / MOTOR_TEETH


func advance_drive(angle: float) -> void:
	_output.rotation.z -= angle
	_motor.rotation.z += angle * OUTPUT_TEETH / MOTOR_TEETH


func cartridge(d: Detail, width: float, index: int) -> void:
	var paint: Material = [petrol, putty, _steel][index]
	var clamp: Material = [_steel, _iron, _orange][index]
	d.rim(Vector3(0, 1235, 66), Vector2(396, 791), 7, 10, 17, paint)
	d.block(Vector3(0, 899, 66), Vector3(377, 96, 7), paint, 3)
	for side: int in [-1, 1]:
		var span: float = 183.0 - width * 0.5
		var x: float = side * (189.0 - span * 0.5)
		var panel: Material = petrol if index == 2 and side < 0 else paint
		d.block(Vector3(x, 1455, 71), Vector3(span - 4, 327, 16), panel, 6)
		d.screw(Vector3(side * 171, 899, 71), 7, _steel, _black)
		d.rim(Vector3(side * 158, 1141, 69), Vector2(66, 247), 5, 11, 10, panel)
		if span < 46:
			continue
		for y: int in [1328, 1602]:
			d.screw(Vector3(x, y, 81), 6, _brass, _black)
		if side == -1 or index == 0:
			for j: int in range(6):
				var y: int = 1361 + 15 * j
				d.block(Vector3(x, y, 79), Vector3(span - 24, 9, 4), _black, 2)
				d.block(Vector3(x, y + 4, 82), Vector3(span - 22, 4, 7), clamp, 1)
		else:
			d.block(Vector3(x, 1403, 83), Vector3(42, 115, 11), _iron, 5)
			d.disc(Vector3(x, 1434, 96), 8, 54, _steel, Detail.ACROSS)
			d.block(Vector3(x, 1395, 95), Vector3(30, 74, 10), _orange, 4)
			d.block(Vector3(x, 1366, 102), Vector3(41, 17, 15), _brass, 4)
		d.block(Vector3(x, 1526, 82), Vector3(span - 11, 80, 7), clamp, 3)
		if side > 0:
			for j: int in range(3):
				d.block(Vector3(x, 1505 + j * 21, 86), Vector3(span - 28, 8, 3), _black, 1)
