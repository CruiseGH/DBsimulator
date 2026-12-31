extends RefCounted
class_name SlotCabinetBuilder

const AgedSurfaces = preload("res://scripts/slot/slot_aged_surfaces.gd")
const CabinetWear = preload("res://scripts/slot/slot_cabinet_wear.gd")
const Detail = preload("res://scripts/scene/machined_detail.gd")

## 100% 纯 Godot 程序化老虎机精模构建器：
## 完全复刻撕撕乐（vending_machine.gd / main.gd）的 procedural_mesh_helper.gd + procedural_textures.gd 工艺，
## 每个倒角盒、斜檐、圆角护圈、弯管、车削轮与柱面滚筒均原生携带解析平滑法线、完整 UV 与切线，
## 确保拉丝钢、喷塑、镀铬、拉丝黄铜、磨砂工程塑料、缝线皮革与防滑橡胶肋垫法线微纹理 100% 生效，
## 并自动将同型静模零件合批为 MultiMeshInstance3D 控制 Draw Call。

const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")

const REEL_CENTER_Y: float = 1.392
const ROW_PITCH: float = 0.1225
const REEL_XS: Array[float] = [-0.236, 0.0, 0.236]
const ROW_YS: Array[float] = [1.5145, 1.392, 1.2695]
const REEL_RADIUS: float = 0.320
const REEL_Z: float = 0.116
const REEL_WIDTH: float = 0.214
const REEL_OPEN_W: float = 0.720
const REEL_OPEN_H: float = 0.406
const PAYLINE_COL_X: float = 0.462
const PAYLINE_DYS: Array[float] = [0.176, 0.112, 0.0, -0.112, -0.176]
const WIN_W: float = 0.204
const WIN_H: float = 0.116
const MARQUEE_Y: float = 1.815
const BELT_Y: float = 1.002
## 中控斜台几何基准（与水平面夹角 58°，即距竖直面仅 32°，正面迎向玩家镜头大幅减少透视压扁）
const DECK_TILT_RAD: float = deg_to_rad(58.0)
const DECK_CENTER: Vector3 = Vector3(0.0, 0.786, 0.486)
const DECK_THICKNESS: float = 0.078
const DECK_SLOPE_LEN: float = 0.184

var _geo: Geometry
var _mats: Dictionary = {}


func build_cabinet(parent: Node3D, geo: Geometry, mats: Dictionary) -> Dictionary:
	_geo = geo
	_mats = mats

	var root: Node3D = Node3D.new()
	root.name = "SlotMachineRig"
	parent.add_child(root)

	# 保留全部标准逻辑分区容器节点（兼容单元测试与层次化材质/调试管理）
	var shell_node: Node3D = _group(root, "CabinetShell")
	var panels_node: Node3D = _group(root, "CabinetPanels")
	var marquee_node: Node3D = _group(root, "MarqueeHousing")
	var well_node: Node3D = _group(root, "ReelWindowWell")
	var deck_node: Node3D = _group(root, "ControlDeck")
	var hopper_node: Node3D = _group(root, "CoinHopperTray")
	var chrome_node: Node3D = _group(root, "ChromeTrim")
	var brass_node: Node3D = _group(root, "BrassTrim")
	var rails_node: Node3D = _group(root, "NeonRails")

	_build_shell_and_crown(shell_node, chrome_node, brass_node, well_node)
	_build_door_and_sides(panels_node, chrome_node, brass_node, well_node)
	_build_marquee_housing(marquee_node, chrome_node, brass_node, well_node)
	_build_3x3_reel_bay(well_node, chrome_node, brass_node)
	_build_mid_waist_housings(marquee_node, chrome_node, brass_node, well_node)
	_build_control_deck(deck_node, chrome_node, brass_node, well_node)
	_build_belly_frame_and_hopper(hopper_node, chrome_node, brass_node, well_node)
	_build_neon_rails_and_hinges(rails_node, chrome_node, brass_node, well_node)
	_build_inlaid_front(root)
	var loom: MeshInstance3D = _build_drive_loom(root)
	var bypass: Node3D = _build_bypass_board(root)
	_build_payout_fittings(hopper_node)
	CabinetWear.new().build(root, mats, DECK_CENTER, DECK_TILT_RAD, DECK_THICKNESS)

	# 三根独立 16 格无缝柱面实体滚筒（原生 SurfaceTool 柱面 UV + 车削镀铬侧轮缘）
	var drums: Array[MeshInstance3D] = []
	for i: int in range(REEL_XS.size()):
		var drum: MeshInstance3D = _build_reel_drum(i, Vector3(REEL_XS[i], REEL_CENTER_Y, REEL_Z))
		root.add_child(drum)
		drums.append(drum)

	# 右前侧机械摇杆总成（黄铜棘轮座 + 铰接轴 Pivot + 镀铬 S 型弯臂 + 高光球头）
	var lever_refs: Dictionary = _build_lever_assembly(root)

	# 机顶经典双色警报塔灯（拉丝黄铜车削底座 + 琥珀下罩 + 镀铬中环 + 绯红上罩 + 镀铬顶帽）
	var candle_refs: Dictionary = _build_topper_candle(root)

	# 将静态容器中的同型零件合批为 MultiMeshInstance3D，与撕撕乐保持同等极低 Draw Call
	for static_group: Node3D in [
		shell_node, panels_node, marquee_node, well_node,
		deck_node, hopper_node, chrome_node, brass_node, rails_node,
	]:
		# Godot 4.3's dummy renderer loses MultiMesh instance transforms.
		# Keep the original posts and feet measurable in headless geometry tests.
		if static_group != shell_node or DisplayServer.get_name() != "headless":
			_batch_static_children(static_group)

	return {
		"rig_root": root,
		"drive_loom": loom,
		"bypass": bypass,
		"reel_drums": drums,
		"lever_pivot": lever_refs["pivot"],
		"lever_knob": lever_refs["knob"],
		"candle_root": candle_refs["root"],
		"candle_amber": candle_refs["amber"],
		"candle_crimson": candle_refs["crimson"],
	}


#region Cabinet Structural Builders

## 固定件以毫米定位，按材质合并。控制金线与装饰，保留简洁工业侧饰与上箱肩部供电管线。
func _build_inlaid_front(root: Node3D) -> void:
	var d: Detail = Detail.new()
	var steel: Material = _mat(&"steel")
	var bezel: Material = _mat(&"bezel")
	var dark: Material = _mat(&"well")
	var chrome: Material = _mat(&"chrome")
	for s: int in [-1, 1]:
		var side: Basis = Basis(Vector3.UP, s * PI / 2)
		d.rim(Vector3(s * 619, 1000, -40), Vector2(590, 1460), 10, 8, 32, bezel, side)
		# 上箱略收窄后的折弯钢肩与外露霓虹供电线管（黑市改装痕迹，严控不与侧挂道具干涉）
		var sx: float = float(s)
		d.block(Vector3(sx * 594, 1700, 420), Vector3(44, 24, 58), bezel, 4)
		d.wire(PackedVector3Array([
			Vector3(sx * 615, 1692, 444),
			Vector3(sx * 604, 1724, 442),
			Vector3(sx * 584, 1742, 434),
		]), 7.5, steel)
		d.disc(Vector3(sx * 580, 1742, 434), 13, 10, chrome, Detail.ACROSS)
		d.screw(Vector3(sx * 594, 1700, 450), 5.5, chrome, dark)
	d.finish(root, "InlaidFascia")


# 私接的旁路板用两只角码固定在招牌左肩。留出下方涡轮和刹车的安装位。
func _build_bypass_board(root: Node3D) -> Node3D:
	var board: Node3D = _group(root, "BypassBoard")
	board.position = Vector3(-0.760, 1.842, 0.430)
	board.rotation.z = 0.065
	var d: Detail = Detail.new()
	var dark: Material = _mat(&"well")
	var steel: Material = _mat(&"satin")
	var copper: Material = _mat(&"champagne")
	var amber: Material = _mat(&"insulation")
	for y: int in [1764, 1882]:
		d.block(Vector3(-638, y, 353), Vector3(172, 30, 30), steel, 4)
		d.block(Vector3(-573, y, 357), Vector3(16, 63, 62), _mat(&"bezel"), 3)
		d.block(Vector3(-705, y, 380), Vector3(32, 30, 55), steel, 4)
	d.finish(root, "BypassMounts")

	# 开盖的电路板、磷光屏、散热片与焊脚。
	d.block(Vector3.ZERO, Vector3(236, 206, 48), _mat(&"bezel"), 10)
	d.block(Vector3(0, 0, 26), Vector3(222, 193, 6), _mat(&"pcb"), 5)
	d.rim(Vector3(0, 0, 24), Vector2(234, 204), 6, 15, 10, steel)
	for side: int in [-1, 1]:
		d.block(Vector3(side * 113, 9, 27), Vector3(14, 128, 20), amber, 3)
		for sy: int in [-1, 1]:
			d.screw(Vector3(side * 105, sy * 87, 32), 7, steel, dark)
	d.block(Vector3(0, 27, 37), Vector3(204, 111, 19), dark, 7)
	d.rim(Vector3(0, 27, 49), Vector2(205, 112), 7, 10, 9, _mat(&"steel"))
	d.block(Vector3(0, 27, 47), Vector3(191, 98, 3), _mat(&"screen"), 1)
	for i: int in range(8):
		var x: int = -95 + 8 * i
		d.block(Vector3(x, -61, 32), Vector3(3, 60, 4), copper)
		d.block(Vector3(x, -60, 42), Vector3(5, 33, 12), steel, 1)
	d.block(Vector3(-67, -60, 36), Vector3(67, 36, 6), dark, 2)
	for y: int in [-43, -78]:
		d.disc(Vector3(-15, y, 38), 12, 19, _mat(&"rubber"))
		d.disc(Vector3(-15, y, 48), 9, 2, steel)
		d.block(Vector3(-15, y, 50), Vector3(14, 2, 2), dark)
	for pin: int in range(7):
		d.block(Vector3(-80 + 11 * pin, 89, 31), Vector3(6, 10, 3), copper)
	d.finish(board, "ExposedCircuit")
	_build_jumpers(root, board)
	return board


# 三根软线跨过灯管，接入齿轮窗左端。接头以板的实际倾角定位。
func _build_jumpers(root: Node3D, board: Node3D) -> void:
	var d: Detail = Detail.new()
	var dark: Material = _mat(&"rubber")
	var steel: Material = _mat(&"satin")
	var sleeves: Array[Material] = [_mat(&"splice_red"), dark, _mat(&"insulation")]
	d.block(Vector3(-441, 1640, 461), Vector3(116, 62, 21), _mat(&"bezel"), 6)
	d.rim(Vector3(-441, 1640, 472), Vector2(116, 62), 4, 5, 6, steel)
	for i: int in range(sleeves.size()):
		var jack: Vector3 = Vector3(23 + i * 32, -60, 30)
		var start: Vector3 = board.position / Detail.MM + board.basis * jack
		var end: Vector3 = Vector3(-474 + i * 33, 1631 + i * 9, 473)
		for socket: Vector3 in [start, end]:
			d.disc(socket + Vector3.BACK * 6, 15, 12, _mat(&"brass"))
			d.disc(socket + Vector3.BACK * 16, 12, 13, dark)
			d.disc(socket + Vector3.BACK * 24, 10, 6, steel)
		var p0: Vector3 = start + Vector3.BACK * 26
		var p3: Vector3 = end + Vector3.BACK * 26
		var p1: Vector3 = p0 + Vector3(0, -123 + i * 27, 94)
		var p2: Vector3 = p3 + Vector3(-65, 46 + i * 19, 96)
		var path: PackedVector3Array = PackedVector3Array()
		for k: int in range(21):
			path.append(p0.bezier_interpolate(p1, p2, p3, float(k) / 20.0))
		d.wire(path, 9 if i == 1 else 7, sleeves[i])
		# 接线端热缩套管，沿弯曲线的切线包覆。
		d.wire(path.slice(0, 3), 11, dark)
		d.wire(path.slice(18), 10, dark)
		d.wire(path.slice(17, 19), 11, _mat(&"champagne"))
	d.finish(root, "ReelSignalTap")


# 裸机的线束占用磁力刹车安装位，改装后由线圈模块替换。
func _build_drive_loom(root: Node3D) -> MeshInstance3D:
	var d: Detail = Detail.new()
	var steel: Material = _mat(&"steel")
	var bezel: Material = _mat(&"bezel")
	for sx: float in [-1.0, 1.0]:
		for end_y: float in [1158.0, 1626.0]:
			var socket: Vector3 = Vector3(553 * sx, end_y, 441)
			d.block(socket, Vector3(49, 65, 16), bezel, 5)
			d.rim(socket + Vector3.BACK * 8, Vector2(49, 65), 3, 4, 6, steel)
			d.ring(socket + Vector3.BACK * 12, 18, 12, 10, _mat(&"brass"))
			d.disc(socket + Vector3.BACK * 11, 12, 8, _mat(&"well"))
		if sx > 0.0:
			_build_exposed_relay(d)
			continue
		for strand: int in [-1, 1]:
			var offset: float = strand * 6.0
			var cable: Material = _mat(&"rubber") if strand < 0 else steel
			d.wire(PackedVector3Array([
				Vector3(sx * (553 + offset), 1626, 451),
				Vector3(sx * (553 + offset), 1626, 473),
				Vector3(sx * (559 + offset), 1609, 485),
				Vector3(sx * (567 + offset), 1560, 476),
				Vector3(sx * (558 + offset), 1490, 451),
				Vector3(sx * (550 + offset), 1270, 451),
				Vector3(sx * (541 + offset), 1205, 474),
				Vector3(sx * (543 + offset), 1178, 483),
				Vector3(sx * (553 + offset), 1158, 475),
				Vector3(sx * (553 + offset), 1158, 451)
			]), 5.8, cable)
		for band: Vector3 in [Vector3(558 * sx, 1490, 451), Vector3(550 * sx, 1270, 451)]:
			d.block(band, Vector3(38, 13, 21), bezel, 2)
			d.block(band + Vector3.BACK * 11, Vector3(34, 5, 3), _mat(&"chrome"), 1)
	return d.finish(root, "DriveLoom")


# 右颊卸掉原线槽盖，露出焊接的转接板。磁刹升级时随线束一起拆下。
func _build_exposed_relay(d: Detail) -> void:
	var dark: Material = _mat(&"rubber")
	var copper: Material = _mat(&"champagne")
	d.block(Vector3(554, 1392, 440), Vector3(54, 253, 14), _mat(&"well"), 3)
	d.block(Vector3(554, 1392, 449), Vector3(49, 242, 5), _mat(&"pcb"), 2)
	for side: int in [-1, 1]:
		var x: float = 554 + side * 13
		d.block(Vector3(x, 1392, 452), Vector3(3, 223, 2), copper)
		var y: float = 1392 + side * 109
		d.block(Vector3(554, y, 457), Vector3(45, 19, 11), _mat(&"satin"), 2)
		for strand: int in [-1, 1]:
			var px: float = 554 + strand * 9
			var lead: PackedVector3Array = PackedVector3Array()
			var start: Vector3 = Vector3(px, y, 461)
			var end: Vector3 = Vector3(px, y + side * 125, 452)
			for step: int in range(13):
				lead.append(start.bezier_interpolate(
					start + Vector3(0, side * 37, 36), end + Vector3(-side * 20, -side * 20, 54),
					end, float(step) / 12.0))
			d.wire(lead, 6, dark if strand < 0 else _mat(&"splice_red"))
		for pin: int in range(7):
			d.block(Vector3(x, 1392 + (pin - 3) * 9, 456), Vector3(13, 4, 5), copper)
		for row: int in range(3):
			d.block(Vector3(554, 1392 + side * (52 + row * 16), 455), Vector3(27, 9, 6), _mat(&"bezel"), 1)
	d.block(Vector3(554, 1392, 458), Vector3(24, 69, 10), dark, 2)
	d.disc(Vector3(554, 1415, 464), 4, 2, _mat(&"insulation"))


func _build_payout_fittings(hopper: Node3D) -> void:
	var d: Detail = Detail.new()
	var dark: Material = _mat(&"well")
	var steel: Material = _mat(&"steel")
	var bezel: Material = _mat(&"bezel")
	var silver: Material = _mat(&"chrome")
	# 仪表带的三组枪灰钢制面板框和进出纸导口（黄铜收敛至接触件）。
	d.rim(Vector3(-445, 1004, 470), Vector2(182, 47), 5, 9, 9, bezel)
	d.rim(Vector3(360, 1028, 472), Vector2(270, 56), 4, 6, 8, steel)
	for s: int in [-1, 1]:
		d.block(Vector3(360 + s * 157, 1028, 463), Vector3(32, 52, 7), dark, 3)
		for j: int in range(3):
			d.block(Vector3(360 + s * 157, 1010 + j * 18, 468), Vector3(26, 5, 8), steel, 1, Basis(Vector3.RIGHT, 0.43))
		d.block(Vector3(-445 + s * 84, 993, 478), Vector3(12, 40, 24), steel, 3)
	# 前唇用细拉丝护板夹住暗槽，中央保留检修扣。
	d.block(Vector3(0, 238, 578), Vector3(939, 44, 10), _mat(&"panel"), 4)
	d.ring(Vector3(0, 238, 584), 26, 18, 12, _mat(&"brass"))
	d.disc(Vector3(0, 238, 584), 18, 9, steel)
	d.screw(Vector3(0, 238, 590), 12, silver, dark)
	d.rim(Vector3(0, 376, 485), Vector2(280, 47), 5, 8, 12, _mat(&"champagne"))
	for s: int in [-1, 1]:
		d.block(Vector3(s * 247, 238, 584), Vector3(405, 13, 4), dark, 2)
		d.block(Vector3(s * 247, 232, 586), Vector3(400, 3, 2), steel, 0.6)
		var slope: Basis = Basis(Vector3.RIGHT, -0.38)
		d.block(Vector3(125 * s, 300, 467), Vector3(15, 117, 19), _mat(&"satin"), 4, slope)
		var wing: Basis = Basis(Vector3.BACK, 0.30 * s)
		# 右侧外两格由撬开的检修盖替代。
		for j: int in range(3 if s < 0 else 1):
			var rib: Vector3 = Vector3(s * (226 + j * 84), 320, 450)
			d.block(rib, Vector3(36, 124, 18), _mat(&"panel"), 5, wing)
			d.block(rib + Vector3.BACK * 10, Vector3(21, 96, 3), dark, 2, wing)
			for bar: int in range(-3, 4):
				d.block(rib + wing.y * bar * 12 + Vector3.BACK * 13, Vector3(24, 5, 5), _mat(&"satin"), 1, wing)
		for z: int in [463, 553]:
			d.block(Vector3(s * 486, 376, z), Vector3(42, 24, 24), bezel, 5)
		d.block(Vector3(s * 486, 321, 576), Vector3(28, 103, 10), _mat(&"satin"), 4)
		d.screw(Vector3(s * 486, 356, 582), 6.5, silver, dark)
	d.finish(hopper, "PayoutHardware")


func _build_shell_and_crown(shell: Node3D, chrome: Node3D, _brass: Node3D, well: Node3D) -> void:
	var m_shell: StandardMaterial3D = _mat(&"shell")
	var m_base_steel: StandardMaterial3D = _mat_fallback(&"base_steel", &"shell")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_well: StandardMaterial3D = _mat(&"well")
	var m_rubber: StandardMaterial3D = _mat(&"rubber")
	var m_steel: StandardMaterial3D = _mat(&"steel")
	var m_bezel: StandardMaterial3D = _mat(&"bezel")

	# 分体式钢柜与收窄的招牌上箱
	_box(shell, Vector3(0.0, 0.39, -0.05), Vector3(1.22, 0.58, 0.76), m_base_steel, 0.024)
	_box(well, Vector3(0.0, 0.684, -0.03), Vector3(1.21, 0.008, 0.75), m_well, 0.002)
	_box(shell, Vector3(0.0, 1.19, -0.05), Vector3(1.22, 1.00, 0.76), m_shell, 0.026)
	# 上肩阶梯暗缝与略收窄的上箱主体（宽 1.14m，呼应参考图堆叠式模拟终端上箱）
	_box(well, Vector3(0.0, 1.696, -0.02), Vector3(1.20, 0.010, 0.74), m_well, 0.002)
	_box(shell, Vector3(0.0, 1.832, -0.04), Vector3(1.14, 0.264, 0.72), m_shell, 0.020)
	# 底座墙板与滚轮窗四周护颊
	_box(shell, Vector3(0.0, 0.37, 0.385), Vector3(1.18, 0.62, 0.085), m_base_steel, 0.010)
	_box(shell, Vector3(0.0, 0.855, 0.385), Vector3(1.18, 0.33, 0.085), m_shell, 0.010)
	for sx: int in [-1, 1]:
		_box(shell, Vector3(float(sx) * 0.545, 1.388, 0.385), Vector3(0.11, 0.58, 0.095), m_shell, 0.010)
	_box(shell, Vector3(0.0, 1.662, 0.385), Vector3(1.18, 0.040, 0.095), m_shell, 0.008)
	_box(shell, Vector3(0.0, 1.110, 0.385), Vector3(1.18, 0.036, 0.095), m_shell, 0.008)

	# 底部石墨色钢板重工底座 + 暗缝压槽 + 分体四角护柱 + 四只调平地脚
	_box(shell, Vector3(0.0, 0.095, 0.0115), Vector3(1.25, 0.110, 0.853), m_base_steel, 0.014)
	_box(well, Vector3(0.0, 0.151, 0.02), Vector3(1.23, 0.006, 0.84), m_well, 0.001)
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			var fx: float = float(sx) * 0.505
			var fz: float = 0.01 + float(sz) * 0.325
			_rod(shell, Vector3(fx, 0.0, fz), Vector3(fx, 0.032, fz), 0.052, m_well)
			_rod(chrome, Vector3(fx, 0.028, fz), Vector3(fx, 0.052, fz), 0.032, m_chrome)
			_box(shell, Vector3(float(sx) * 0.602, 0.415, 0.01 + float(sz) * 0.375), Vector3(0.054, 0.54, 0.072), m_base_steel, 0.011)
			_box(shell, Vector3(float(sx) * 0.602, 1.195, 0.01 + float(sz) * 0.375), Vector3(0.054, 1.02, 0.072), m_shell, 0.011)

	# 紧凑阶梯冠顶（深蓝上盖 + 枪灰拉丝钢檐线 + 缎面镀铬顶帽）
	_box(well, Vector3(0.0, 1.970, 0.06), Vector3(1.13, 0.008, 0.71), m_well, 0.001)
	_box(shell, Vector3(0.0, 1.986, 0.06), Vector3(1.12, 0.028, 0.70), m_shell, 0.007)
	_box(well, Vector3(0.0, 2.000, 0.12), Vector3(0.94, 0.005, 0.56), m_well, 0.001)
	_box(chrome, Vector3(0.0, 2.012, 0.13), Vector3(0.92, 0.020, 0.54), m_bezel, 0.006)
	_box(well, Vector3(0.0, 2.023, 0.18), Vector3(0.62, 0.004, 0.38), m_well, 0.001)
	_box(chrome, Vector3(0.0, 2.028, 0.18), Vector3(0.60, 0.010, 0.36), m_steel, 0.004)
	_box(m_steel_parent(shell), Vector3(0.0, 1.984, 0.412), Vector3(1.08, 0.016, 0.012), m_bezel, 0.003)

	# 主体深炭灰折弯前门框 + 深黑防尘密封胶条
	_frame(chrome, Vector3(0.0, 0.922, 0.432), Vector2(1.196, 1.546), Vector2(1.158, 1.512), 0.024, 0.005, m_bezel)
	_frame(shell, Vector3(0.0, 0.922, 0.418), Vector2(1.204, 1.554), Vector2(1.178, 1.528), 0.012, 0.002, m_rubber)

	# 底部深炭灰踢脚护条与暗缝
	_box(chrome, Vector3(0.0, 0.056, 0.443), Vector3(1.22, 0.013, 0.024), m_bezel, 0.0025)
	_box(well, Vector3(0.0, 0.143, 0.440), Vector3(1.21, 0.005, 0.022), m_well, 0.001)
	_box(chrome, Vector3(0.0, 0.151, 0.443), Vector3(1.22, 0.011, 0.028), m_steel, 0.003)


func m_steel_parent(n: Node3D) -> Node3D:
	return n


func _build_door_and_sides(panels: Node3D, chrome: Node3D, brass: Node3D, well: Node3D) -> void:
	var m_panel: StandardMaterial3D = _mat(&"panel")
	var m_base_steel: StandardMaterial3D = _mat_fallback(&"base_steel", &"panel")
	var m_steel: StandardMaterial3D = _mat(&"steel")
	var m_bezel: StandardMaterial3D = _mat(&"bezel")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_brass: StandardMaterial3D = _mat(&"brass")
	var m_well: StandardMaterial3D = _mat(&"well")

	# 左右侧分体检修门板（上部蓝灰面板 + 下部石墨色底座侧门）+ 嵌入式百叶散热窗
	for sx: int in [-1, 1]:
		var sxf: float = float(sx)
		_box(well, Vector3(sxf * 0.611, 1.18, -0.02), Vector3(0.008, 0.94, 0.584), m_well, 0.002)
		_box(panels, Vector3(sxf * 0.616, 1.18, -0.02), Vector3(0.014, 0.92, 0.56), m_panel, 0.004)
		_box(well, Vector3(sxf * 0.611, 0.46, -0.02), Vector3(0.008, 0.42, 0.584), m_well, 0.002)
		_box(panels, Vector3(sxf * 0.616, 0.46, -0.02), Vector3(0.014, 0.40, 0.56), m_base_steel, 0.004)
		for trim_y: float in [1.62, 0.30]:
			_box(panels, Vector3(sxf * 0.623, trim_y, -0.02), Vector3(0.005, 0.010, 0.52), m_bezel, 0.0015)
		for ly_center: float in [1.40, 0.46]:
			_box(panels, Vector3(sxf * 0.621, ly_center, -0.05), Vector3(0.012, 0.268, 0.368), m_bezel, 0.003)
			_box(well, Vector3(sxf * 0.624, ly_center, -0.05), Vector3(0.009, 0.242, 0.342), m_well, 0.002)
			for i: int in range(6):
				var sy: float = ly_center - 0.092 + float(i) * 0.037
				var slat: MeshInstance3D = _box(panels, Vector3(sxf * 0.627, sy, -0.05), Vector3(0.015, 0.012, 0.315), m_steel, 0.002)
				slat.rotation.z = sxf * 0.45
		_box(chrome, Vector3(sxf * 0.624, 0.94, -0.06), Vector3(0.006, 0.120, 0.218), m_bezel, 0.002)
		_box(well, Vector3(sxf * 0.627, 0.94, -0.06), Vector3(0.003, 0.100, 0.196), m_well, 0.001)

	# 右侧商用双稽核钥匙锁：上方梅花主门锁 + 管理员复位钥匙开关（y = 1.25）
	_box(chrome, Vector3(0.620, 1.25, 0.33), Vector3(0.016, 0.165, 0.072), m_chrome, 0.004)
	_box(well, Vector3(0.626, 1.25, 0.33), Vector3(0.006, 0.140, 0.050), m_well, 0.002)
	_rod(brass, Vector3(0.623, 1.288, 0.33), Vector3(0.637, 1.288, 0.33), 0.018, m_brass)
	_rod(chrome, Vector3(0.631, 1.288, 0.33), Vector3(0.641, 1.288, 0.33), 0.013, m_chrome)
	_rod(well, Vector3(0.639, 1.288, 0.33), Vector3(0.643, 1.288, 0.33), 0.0075, m_well)
	_rod(chrome, Vector3(0.640, 1.288, 0.33), Vector3(0.644, 1.288, 0.33), 0.0032, m_chrome)
	_rod(chrome, Vector3(0.624, 1.212, 0.33), Vector3(0.636, 1.212, 0.33), 0.015, m_chrome)
	_rod(brass, Vector3(0.631, 1.212, 0.33), Vector3(0.639, 1.212, 0.33), 0.011, m_brass)
	_box(well, Vector3(0.640, 1.212, 0.33), Vector3(0.004, 0.013, 0.0032), m_well, 0.0)
	for sy_s: float in [1.180, 1.320]:
		_screw(chrome, well, Vector3(0.629, sy_s, 0.33), 0.0042, Vector3.RIGHT)

	# 右侧下方钱箱 T-Handle 嵌入式安全门锁（y = 0.48）
	var lx: float = 0.620
	var ly: float = 0.48
	var lz: float = 0.33
	_box(chrome, Vector3(lx, ly, lz), Vector3(0.018, 0.165, 0.068), m_chrome, 0.004)
	_box(well, Vector3(lx + 0.006, ly, lz), Vector3(0.008, 0.132, 0.048), m_well, 0.002)
	_box(chrome, Vector3(lx + 0.011, ly + 0.016, lz), Vector3(0.012, 0.078, 0.015), m_chrome, 0.003)
	_box(chrome, Vector3(lx + 0.012, ly + 0.048, lz), Vector3(0.013, 0.015, 0.038), m_chrome, 0.003)
	_rod(brass, Vector3(lx + 0.010, ly + 0.006, lz), Vector3(lx + 0.020, ly + 0.006, lz), 0.012, m_brass)
	_rod(well, Vector3(lx + 0.018, ly + 0.006, lz), Vector3(lx + 0.022, ly + 0.006, lz), 0.006, m_well)

	# 前腹板石墨色钢板底板 + 底部踢脚百叶散热窗（含深枪灰嵌框）
	_box(panels, Vector3(0.0, 0.550, 0.425), Vector3(1.14, 0.250, 0.020), m_base_steel, 0.005)
	_box(panels, Vector3(0.0, 0.098, 0.435), Vector3(0.83, 0.080, 0.012), m_bezel, 0.0025)
	_box(well, Vector3(0.0, 0.098, 0.439), Vector3(0.80, 0.064, 0.012), m_well, 0.002)
	for i: int in range(3):
		var k_slat: MeshInstance3D = _box(panels, Vector3(0.0, 0.076 + float(i) * 0.021, 0.445), Vector3(0.76, 0.008, 0.014), m_steel, 0.001)
		k_slat.rotation.x = 0.48


func _build_marquee_housing(mq: Node3D, chrome: Node3D, _brass: Node3D, well: Node3D) -> void:
	var m_shell: StandardMaterial3D = _mat(&"shell")
	var m_panel: StandardMaterial3D = _mat(&"panel")
	var m_bezel: StandardMaterial3D = _mat(&"bezel")
	var m_liner: StandardMaterial3D = _mat_fallback(&"liner", &"well")
	var m_well: StandardMaterial3D = _mat(&"well")

	# 招牌遮光檐口 + 香槟金压条 + 下沿暗缝
	_mesh(mq, Vector3(0.0, 1.956, 0.436), _geo.visor(1.19, 0.034, 0.185, 0.014, 0.014), m_shell)
	_box(chrome, Vector3(0.0, 1.950, 0.525), Vector3(1.15, 0.007, 0.012), _mat(&"champagne"), 0.002)
	_box(chrome, Vector3(0.0, 1.943, 0.522), Vector3(1.12, 0.006, 0.014), m_well, 0.002)
	_box(well, Vector3(0.0, 1.936, 0.446), Vector3(1.12, 0.006, 0.040), m_well, 0.001)

	# 深蓝招牌壳、酒红灯座与暖金内圈
	_box(mq, Vector3(0.0, MARQUEE_Y, 0.375), Vector3(1.14, 0.244, 0.080), m_shell, 0.010)
	_frame(mq, Vector3(0.0, MARQUEE_Y, 0.445), Vector2(1.156, 0.246), Vector2(1.064, 0.186), 0.064, 0.006, _mat(&"oxblood"))
	_box(well, Vector3(0.0, MARQUEE_Y, 0.422), Vector3(1.08, 0.190, 0.014), m_well, 0.002)
	_frame(chrome, Vector3(0.0, MARQUEE_Y, 0.464), Vector2(1.132, 0.226), Vector2(1.066, 0.182), 0.024, 0.004, m_panel)
	var mq_bezel_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.019, 0.000),
		Vector2(0.015, 0.012),
		Vector2(0.005, 0.013),
		Vector2(0.001, 0.007),
	])
	_mesh(chrome, Vector3(0.0, MARQUEE_Y, 0.453), _geo.stepped_bezel_frame(Vector2(1.046, 0.174), mq_bezel_prof), _mat(&"champagne"))
	var mq_liner_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.002, 0.007),
		Vector2(0.000, 0.005),
		Vector2(0.000, -0.012),
	])
	_mesh(well, Vector3(0.0, MARQUEE_Y, 0.453), _geo.stepped_bezel_frame(Vector2(1.044, 0.172), mq_liner_prof), m_liner)
	# 灯箱下沿洗墙灯槽深色防眩遮檐
	_box(mq, Vector3(0.0, 1.685, 0.464), Vector3(1.10, 0.008, 0.026), m_bezel, 0.0015)

	# 招牌上下沿追光灯座
	var cup_mesh: Mesh = _geo.cylinder(0.0082, 0.008)
	for pos: Vector3 in marquee_sockets():
		var cup: MeshInstance3D = _mesh(chrome, pos, cup_mesh, m_bezel)
		cup.rotation.x = PI * 0.5


## 上下沿沿相反方向追光。
static func marquee_sockets() -> Array[Vector3]:
	var sockets: Array[Vector3] = []
	for side: int in [-1, 1]:
		for i: int in range(-4, 5):
			sockets.append(Vector3(float(i * side) * 0.119, MARQUEE_Y + side * 0.106, 0.478))
	return sockets


func _build_3x3_reel_bay(well: Node3D, chrome: Node3D, brass: Node3D) -> void:
	var m_well: StandardMaterial3D = _mat(&"well")
	var m_liner: StandardMaterial3D = _mat_fallback(&"liner", &"well")
	var m_panel: StandardMaterial3D = _mat(&"panel")
	var m_steel: StandardMaterial3D = _mat(&"steel")
	var m_bezel: StandardMaterial3D = _mat(&"bezel")
	var m_brass_bezel: StandardMaterial3D = _mat_fallback(&"brass_bezel", &"brass")
	var m_rubber: StandardMaterial3D = _mat(&"rubber")

	# 1) 深邃消光滚轮内腔与上下卷入暗槽（所有腔壁严格止于 z <= 0.434，绝不穿出主视窗钢框！）
	_box(well, Vector3(0.0, REEL_CENTER_Y, -0.24), Vector3(0.84, 0.72, 0.03), m_well, 0.002)
	_box(well, Vector3(0.0, REEL_CENTER_Y + 0.255, 0.115), Vector3(0.84, 0.032, 0.62), m_well, 0.002)
	_box(well, Vector3(0.0, REEL_CENTER_Y - 0.255, 0.115), Vector3(0.84, 0.032, 0.62), m_well, 0.002)
	for sx: int in [-1, 1]:
		_box(well, Vector3(float(sx) * 0.378, REEL_CENTER_Y, 0.120), Vector3(0.032, 0.47, 0.62), m_well, 0.002)

	# 上下突出窗檐暗槽挡板（紧贴滚筒曲面外缘 5mm，前缘严格止于 z = 0.440 隐于内衬暗框之后）
	for sy: int in [-1, 1]:
		var syf: float = float(sy)
		_box(well, Vector3(0.0, REEL_CENTER_Y + syf * 0.214, 0.398), Vector3(REEL_OPEN_W + 0.016, 0.024, 0.084), m_well, 0.002)
		_box(well, Vector3(0.0, REEL_CENTER_Y + syf * 0.205, 0.437), Vector3(REEL_OPEN_W + 0.004, 0.006, 0.010), m_liner, 0.001)

	# 2) 蓝灰检修面板与暗色装配缝
	_frame(well, Vector3(0.0, REEL_CENTER_Y, 0.436), Vector2(1.044, 0.548), Vector2(REEL_OPEN_W + 0.068, REEL_OPEN_H + 0.068), 0.018, 0.002, m_well)
	_frame(chrome, Vector3(0.0, REEL_CENTER_Y, 0.439), Vector2(1.032, 0.538), Vector2(REEL_OPEN_W + 0.072, REEL_OPEN_H + 0.072), 0.016, 0.003, m_bezel)
	_frame(well, Vector3(0.0, REEL_CENTER_Y, 0.440), Vector2(1.018, 0.526), Vector2(REEL_OPEN_W + 0.074, REEL_OPEN_H + 0.074), 0.016, 0.002, m_panel)
	var aperture: Vector2 = Vector2(REEL_OPEN_W, REEL_OPEN_H)
	var bezel_z: float = 0.441
	# 3a) 外圈 5mm 装配暗缝
	var outer_reveal_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.0560, 0.000),
		Vector2(0.0560, 0.0075),
		Vector2(0.0490, 0.0075),
		Vector2(0.0490, 0.000),
	])
	_mesh(well, Vector3(0.0, REEL_CENTER_Y, bezel_z), _geo.stepped_bezel_frame(aperture, outer_reveal_prof), m_well)

	# 3b) 拉丝钢斜面和暖金内唇共用截面端点，玻璃下方保留消光衬框。
	var steel_bezel_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.0500, 0.0010),
		Vector2(0.0380, 0.0220),
		Vector2(0.0330, 0.0230),
		Vector2(0.0240, 0.0190),
	])
	var lip_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.0240, 0.0190),
		Vector2(0.0210, 0.0230),
		Vector2(0.0160, 0.0230),
		Vector2(0.0098, 0.0155),
	])
	_mesh(chrome, Vector3(0.0, REEL_CENTER_Y, bezel_z), _geo.stepped_bezel_frame(aperture, steel_bezel_prof), _mat(&"satin"))
	_mesh(brass, Vector3(0.0, REEL_CENTER_Y, bezel_z), _geo.stepped_bezel_frame(aperture, lip_prof), _mat(&"champagne"))

	# 3c) 深邃哑光暗枪灰内衬框（衔接枪灰窗框内沿与深腔玻璃/滚筒）
	var inner_liner_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.0100, 0.0156),
		Vector2(0.0045, 0.0126),
		Vector2(0.0005, 0.0104),
		Vector2(0.0000, 0.0086),
		Vector2(0.0000, -0.0280),
	])
	_mesh(well, Vector3(0.0, REEL_CENTER_Y, bezel_z), _geo.stepped_bezel_frame(aperture, inner_liner_prof), m_liner)
	# 玻璃周圈哑光橡胶密封胶垫
	var gasket_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.0024, 0.0110),
		Vector2(0.0002, 0.0110),
		Vector2(0.0002, 0.0080),
	])
	_mesh(well, Vector3(0.0, REEL_CENTER_Y, bezel_z), _geo.stepped_bezel_frame(aperture, gasket_prof), m_rubber)

	# 4) 两根贴合圆柱曲面的深枪灰竖向分列隔板（嵌细枪灰脊线，干净无多余金线）
	var div_theta_lim: float = deg_to_rad(41.5)
	var div_body_mesh: Mesh = _geo.curved_divider_rail(REEL_RADIUS - 0.006, REEL_RADIUS + 0.0095, 0.0175, 0.0095, -div_theta_lim, div_theta_lim, 26)
	var div_inlay_mesh: Mesh = _geo.curved_divider_rail(REEL_RADIUS + 0.0086, REEL_RADIUS + 0.0102, 0.0024, 0.0014, -div_theta_lim + 0.04, div_theta_lim - 0.04, 24)
	for div_x: float in [-0.118, 0.118]:
		_mesh(well, Vector3(div_x, REEL_CENTER_Y, REEL_Z), div_body_mesh, m_liner)
		_mesh(chrome, Vector3(div_x, REEL_CENTER_Y, REEL_Z), div_inlay_mesh, m_steel)
		for sy: int in [-1, 1]:
			_box(well, Vector3(div_x, REEL_CENTER_Y + float(sy) * 0.203, 0.436), Vector3(0.022, 0.012, 0.026), m_liner, 0.0015)

	# 5) 左右内衬壁机械中奖基线黄铜指针（极小机械对准件，保留黄铜高光细节）
	for sx: int in [-1, 1]:
		var sxf: float = float(sx)
		_box(brass, Vector3(sxf * (REEL_OPEN_W * 0.5 - 0.004), REEL_CENTER_Y, 0.449), Vector3(0.009, 0.0042, 0.003), m_brass_bezel, 0.0008)
		for row_dy: float in [ROW_PITCH, -ROW_PITCH]:
			_box(brass, Vector3(sxf * (REEL_OPEN_W * 0.5 - 0.002), REEL_CENTER_Y + row_dy, 0.448), Vector3(0.005, 0.0024, 0.0024), m_brass_bezel, 0.0004)

	# 面板四角沉头防松螺钉（嵌入深色凹窝，精致克制）
	for sx: int in [-1, 1]:
		for sy: int in [-1, 1]:
			var sc_pos: Vector3 = Vector3(float(sx) * 0.496, REEL_CENTER_Y + float(sy) * 0.252, 0.449)
			_rod(well, sc_pos - Vector3.BACK * 0.002, sc_pos + Vector3.BACK * 0.0005, 0.0068, m_well)
			if sx < 0 or sy > 0:
				_screw(chrome, well, sc_pos, 0.0044, Vector3.BACK)

	# 6) 左右集成式嵌入式线号灯柱（暗槽底座 + 倒角金属灯盒外框 + 5 枚暗底色标灯窗）
	for side_x: float in [-PAYLINE_COL_X, PAYLINE_COL_X]:
		# 整列嵌入式暗槽与机加工深枪灰灯盒底板
		_box(well, Vector3(side_x, REEL_CENTER_Y, 0.445), Vector3(0.068, 0.464, 0.010), m_well, 0.002)
		_box(well, Vector3(side_x, REEL_CENTER_Y, 0.449), Vector3(0.062, 0.456, 0.009), m_bezel, 0.0025)
		# 5 个独立嵌入式色标灯窗槽
		for dy: float in PAYLINE_DYS:
			var by: float = REEL_CENTER_Y + dy
			_box(well, Vector3(side_x, by, 0.4545), Vector3(0.048, 0.036, 0.006), m_well, 0.0015)
			_box(well, Vector3(side_x, by, 0.4552), Vector3(0.034, 0.022, 0.003), m_well, 0.0006)


func _build_mid_waist_housings(panel_host: Node3D, chrome: Node3D, brass: Node3D, well: Node3D) -> void:
	var m_steel: StandardMaterial3D = _mat(&"steel")
	var m_bezel: StandardMaterial3D = _mat(&"bezel")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_brass: StandardMaterial3D = _mat(&"brass")
	var m_well: StandardMaterial3D = _mat(&"well")
	var m_polymer: StandardMaterial3D = _mat(&"polymer")

	# 中腰商业仪器带上下深炭灰封边横档、石墨底板与三大独立模块分隔暗缝
	_box(chrome, Vector3(0.0, 1.114, 0.442), Vector3(1.16, 0.011, 0.034), m_bezel, 0.003)
	_box(well, Vector3(0.0, 1.106, 0.441), Vector3(1.15, 0.005, 0.018), m_well, 0.001)
	_box(chrome, Vector3(0.0, 0.890, 0.442), Vector3(1.16, 0.011, 0.034), m_bezel, 0.003)
	_box(well, Vector3(0.0, 0.898, 0.441), Vector3(1.15, 0.005, 0.018), m_well, 0.001)
	_box(panel_host, Vector3(0.0, BELT_Y, 0.432), Vector3(1.15, 0.214, 0.020), _mat(&"base_steel"), 0.004)
	# 模块间深黑竖向接缝暗槽（分离 TITO | VFD | 验钞三大独立仪器模块）
	for sep_x: float in [-0.326, 0.151]:
		_box(well, Vector3(sep_x, BELT_Y, 0.444), Vector3(0.008, 0.194, 0.012), m_well, 0.001)

	# A) 左侧 TITO 出票打印机壳体（x = -0.445）
	var tx: float = -0.445
	_box(panel_host, Vector3(tx, BELT_Y, 0.448), Vector3(0.220, 0.184, 0.022), m_polymer, 0.006)
	_frame(chrome, Vector3(tx, BELT_Y, 0.456), Vector2(0.212, 0.174), Vector2(0.194, 0.156), 0.012, 0.003, m_chrome)
	_box(well, Vector3(tx - 0.014, BELT_Y + 0.054, 0.460), Vector3(0.148, 0.028, 0.006), m_well, 0.001)
	_rod(chrome, Vector3(tx + 0.076, BELT_Y + 0.054, 0.458), Vector3(tx + 0.076, BELT_Y + 0.054, 0.464), 0.0062, m_chrome)
	_box(well, Vector3(tx, BELT_Y + 0.002, 0.464), Vector3(0.146, 0.010, 0.010), m_well, 0.001)
	var tito_lip: MeshInstance3D = _box(chrome, Vector3(tx, BELT_Y - 0.026, 0.464), Vector3(0.154, 0.016, 0.016), m_chrome, 0.003)
	tito_lip.rotation.x = 0.35

	# B) 中央独立枪灰钢框 VFD 数码仪表窗（x = -0.088，深色玻璃后集中读数）
	var vx: float = -0.088
	_frame(chrome, Vector3(vx, BELT_Y, 0.454), Vector2(0.462, 0.184), Vector2(0.428, 0.152), 0.028, 0.004, m_steel)
	_frame(chrome, Vector3(vx, BELT_Y, 0.450), Vector2(0.434, 0.158), Vector2(0.416, 0.142), 0.018, 0.002, m_bezel)
	_box(well, Vector3(vx, BELT_Y, 0.443), Vector3(0.422, 0.148, 0.010), m_well, 0.001)
	_box(chrome, Vector3(vx, BELT_Y - 0.022, 0.450), Vector3(0.406, 0.0028, 0.0025), m_steel, 0.0)
	_box(chrome, Vector3(vx - 0.072, BELT_Y + 0.026, 0.450), Vector3(0.0028, 0.068, 0.0025), m_steel, 0.0)
	_box(chrome, Vector3(vx + 0.075, BELT_Y + 0.026, 0.450), Vector3(0.0028, 0.068, 0.0025), m_steel, 0.0)
	# VFD 顶部防眩光枪灰斜檐与前缘细亮铬唇线
	_mesh(panel_host, Vector3(vx, BELT_Y + 0.096, 0.468), _geo.visor(0.468, 0.012, 0.038, 0.0028, 0.010), m_steel)
	_box(chrome, Vector3(vx, BELT_Y + 0.093, 0.487), Vector3(0.444, 0.0030, 0.0035), m_chrome, 0.0)
	for sx_v: float in [-0.220, 0.220]:
		for sy_v: float in [-0.080, 0.080]:
			_screw(chrome, well, Vector3(vx + sx_v, BELT_Y + sy_v, 0.468), 0.0032, Vector3.BACK)

	# C) 右侧撕撕乐同款 MEI/ICT 商业纸币校验器壳体（x = +0.360）
	var bx: float = 0.360
	_box(panel_host, Vector3(bx, BELT_Y, 0.448), Vector3(0.398, 0.190, 0.024), m_polymer, 0.006)
	_frame(chrome, Vector3(bx, BELT_Y, 0.455), Vector2(0.390, 0.182), Vector2(0.374, 0.166), 0.012, 0.002, m_chrome)
	_box(well, Vector3(bx - 0.034, BELT_Y + 0.068, 0.460), Vector3(0.186, 0.023, 0.006), m_well, 0.001)
	_box(chrome, Vector3(bx - 0.034, BELT_Y + 0.0795, 0.461), Vector3(0.186, 0.002, 0.002), m_chrome, 0.0)
	var led_xs: Array[float] = [bx + 0.078, bx + 0.099, bx + 0.120]
	for li: int in range(3):
		var ring_parent: Node3D = brass if li == 2 else chrome
		var ring_mat: StandardMaterial3D = m_brass if li == 2 else m_chrome
		_rod(ring_parent, Vector3(led_xs[li], BELT_Y + 0.068, 0.458), Vector3(led_xs[li], BELT_Y + 0.068, 0.464), 0.0056, ring_mat)

	# 圆角内嵌漏斗进钞框 + 左右对称暗铬精密导颊 + 倾角承钞斜舌与定位刻度（完全复刻撕撕乐工艺）
	var funnel_y: float = BELT_Y + 0.026
	_mesh(panel_host, Vector3(bx, funnel_y, 0.464),
			_geo.rounded_bezel_frame(Vector2(0.264, 0.056), Vector2(0.244, 0.042), 0.013, 0.009, 0.005, 0.0025, 6),
			m_polymer)
	_box(well, Vector3(bx, funnel_y, 0.460), Vector3(0.246, 0.044, 0.008), m_well, 0.001)
	for side: int in [-1, 1]:
		var sf: float = float(side)
		_box(panel_host, Vector3(bx + sf * 0.116, funnel_y, 0.467), Vector3(0.010, 0.040, 0.013), m_bezel, 0.0025)
		_box(chrome, Vector3(bx + sf * 0.110, funnel_y, 0.468), Vector3(0.0024, 0.028, 0.010), m_chrome, 0.0006)
	_box(well, Vector3(bx, BELT_Y + 0.035, 0.466), Vector3(0.204, 0.010, 0.012), m_well, 0.0)
	var ramp_y: float = BELT_Y + 0.013
	var ramp_z: float = 0.470
	var ramp: MeshInstance3D = _box(panel_host, Vector3(bx, ramp_y, ramp_z), Vector3(0.216, 0.022, 0.012), m_polymer, 0.0025)
	ramp.rotation.x = 0.25
	for side: int in [-1, 1]:
		var tick: MeshInstance3D = _box(panel_host, Vector3(bx + float(side) * 0.068, ramp_y + 0.0005, ramp_z + 0.0074), Vector3(0.048, 0.0022, 0.0018), m_bezel, 0.0)
		tick.rotation.x = 0.25



func _build_control_deck(deck: Node3D, chrome: Node3D, brass: Node3D, well: Node3D) -> void:
	var m_satin: StandardMaterial3D = _mat(&"satin")
	var m_panel: StandardMaterial3D = _mat(&"panel")
	var m_steel: StandardMaterial3D = _mat(&"steel")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_well: StandardMaterial3D = _mat(&"well")
	var m_polymer: StandardMaterial3D = _mat(&"polymer")
	var m_leather: StandardMaterial3D = _mat(&"leather")
	var m_stitch: StandardMaterial3D = _mat(&"stitch")

	# 58° 迎镜面前倾机械键盘台主体（缎面钢台面 + 蓝灰裙板）
	var tilt: float = DECK_TILT_RAD
	_box(well, Vector3(0.0, 0.882, 0.448), Vector3(1.15, 0.010, 0.028), m_well, 0.001)
	var body: MeshInstance3D = _box(deck, DECK_CENTER, Vector3(1.16, DECK_THICKNESS, DECK_SLOPE_LEN), m_satin, 0.013)
	body.rotation.x = tilt
	_box(deck, Vector3(0.0, 0.728, 0.452), Vector3(1.13, 0.082, 0.126), m_panel, 0.010)
	_box(well, Vector3(0.0, 0.684, 0.446), Vector3(1.12, 0.008, 0.024), m_well, 0.001)

	# 细节 D：加厚深酒红缝线皮质手腕靠垫 + 残余金色明线 + 两端圆弧铸铬防撞护角
	var wrist_y: float = 0.714
	var wrist_z: float = 0.560
	var profile: PackedVector2Array = AgedSurfaces.cushion_profile()
	var pad: MeshInstance3D = _mesh(deck, Vector3(0.0, wrist_y, wrist_z),
		_geo.lathe(profile, 32), AgedSurfaces.cushion_material(true))
	pad.rotation.z = -PI * 0.5
	var cushion_top: MeshInstance3D = _box(deck, Vector3(0.0, wrist_y + 0.014, wrist_z - 0.012), Vector3(1.11, 0.024, 0.038), m_leather, 0.007)
	cushion_top.rotation.x = tilt
	for si: int in range(21):
		if si in [3, 15, 16, 17, 18]:
			continue
		var sx_st: float = -0.525 + float(si) * (1.05 / 20.0)
		var ridge: float = profile[roundi((sx_st / 1.11 + 0.5) * (profile.size() - 1))].x
		_box(brass, Vector3(sx_st, wrist_y + 0.004, wrist_z + ridge - 0.0005), Vector3(0.013, 0.0025, 0.0022), m_stitch, 0.0)
	for sx: int in [-1, 1]:
		var sxf: float = float(sx)
		_rod(brass, Vector3(sxf * 0.554, wrist_y, wrist_z), Vector3(sxf * 0.570, wrist_y, wrist_z), 0.032, _mat(&"champagne"))
		var cheek: MeshInstance3D = _box(chrome, Vector3(sxf * 0.584, DECK_CENTER.y, DECK_CENTER.z + 0.002), Vector3(0.025, 0.088, DECK_SLOPE_LEN + 0.010), m_chrome, 0.007)
		cheek.rotation.x = tilt
		_rod(chrome, Vector3(sxf * 0.570, wrist_y, wrist_z), Vector3(sxf * 0.594, wrist_y, wrist_z), 0.031, m_chrome)
		_screw(chrome, well, Vector3(sxf * 0.596, wrist_y, wrist_z), 0.0052, Vector3(sxf, 0.0, 0.0))

	# 斜面上的双区暗色阳极托板 + 暗铬倒角凹框 + 中央动态微型 VFD 黄铜/暗铬双层凹框
	var normal: Vector3 = Vector3(0.0, cos(tilt), sin(tilt))
	var up_slope: Vector3 = Vector3(0.0, sin(tilt), -cos(tilt))
	var face_origin: Vector3 = DECK_CENTER + normal * (DECK_THICKNESS * 0.5)
	var face_rot_x: float = -(PI * 0.5 - tilt)
	var m_bezel: StandardMaterial3D = _mat(&"bezel")

	var clusters: Array[Array] = [[-0.330, 0.405], [0.245, 0.525]]
	for cl: Array in clusters:
		var cx_p: float = float(cl[0])
		var pw: float = float(cl[1])
		var pp: Vector3 = face_origin + Vector3(cx_p, 0.0, 0.0) + up_slope * 0.002 + normal * 0.0015
		var plate: MeshInstance3D = _box(deck, pp, Vector3(pw, 0.004, 0.130), m_polymer, 0.002)
		plate.rotation.x = tilt
		var cluster_frame: MeshInstance3D = _frame(
			deck,
			pp + normal * 0.0022,
			Vector2(pw + 0.006, 0.136),
			Vector2(pw - 0.006, 0.124),
			0.006,
			0.0016,
			m_bezel
		)
		cluster_frame.rotation.x = face_rot_x

	# 皮质手腕垫与拉丝中控斜台衔接处的金属收口压条
	var lip_p: Vector3 = face_origin - up_slope * (DECK_SLOPE_LEN * 0.5 - 0.005) + normal * 0.0025
	var lip_bar: MeshInstance3D = _box(chrome, lip_p, Vector3(1.11, 0.005, 0.009), _mat(&"champagne"), 0.0015)
	lip_bar.rotation.x = tilt

	# 中央动态微型 VFD 副屏：枪灰钢外斜框 + 暗钢内凹框 + 消光背槽（对齐 face_rot_x 零穿模）
	var crest_p: Vector3 = face_origin + Vector3(-0.072, 0.0, 0.0) + up_slope * 0.002 + normal * 0.0052
	var crest_outer: MeshInstance3D = _frame(chrome, crest_p, Vector2(0.096, 0.086), Vector2(0.082, 0.072), 0.010, 0.0026, m_steel)
	crest_outer.rotation.x = face_rot_x
	var crest_inner: MeshInstance3D = _frame(deck, crest_p + normal * 0.0012, Vector2(0.084, 0.074), Vector2(0.076, 0.066), 0.008, 0.0018, m_bezel)
	crest_inner.rotation.x = face_rot_x
	var crest_well: MeshInstance3D = _box(well, crest_p - normal * 0.0014, Vector3(0.078, 0.004, 0.068), m_well, 0.001)
	crest_well.rotation.x = tilt


func _build_belly_frame_and_hopper(hopper: Node3D, chrome: Node3D, _brass: Node3D, well: Node3D) -> void:
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_steel: StandardMaterial3D = _mat(&"steel")
	var m_bezel: StandardMaterial3D = _mat(&"bezel")
	var m_liner: StandardMaterial3D = _mat_fallback(&"liner", &"well")
	var m_well: StandardMaterial3D = _mat(&"well")
	var m_rubber: StandardMaterial3D = _mat(&"rubber")

	# 赔率板的酒红外框与招牌呼应。
	_frame(well, Vector3(0.0, 0.556, 0.435), Vector2(1.072, 0.240), Vector2(1.052, 0.220), 0.016, 0.002, m_well)
	_frame(chrome, Vector3(0.0, 0.556, 0.438), Vector2(1.060, 0.228), Vector2(0.972, 0.176), 0.026, 0.005, _mat(&"oxblood"))
	var belly_steel_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.018, 0.000),
		Vector2(0.014, 0.012),
		Vector2(0.005, 0.013),
		Vector2(0.001, 0.007),
	])
	_mesh(chrome, Vector3(0.0, 0.556, 0.440), _geo.stepped_bezel_frame(Vector2(0.960, 0.168), belly_steel_prof), _mat(&"champagne"))
	var belly_liner_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.002, 0.007),
		Vector2(0.000, 0.005),
		Vector2(0.000, -0.012),
	])
	_mesh(well, Vector3(0.0, 0.556, 0.440), _geo.stepped_bezel_frame(Vector2(0.958, 0.166), belly_liner_prof), m_liner)
	_box(well, Vector3(0.0, 0.556, 0.428), Vector3(0.968, 0.174, 0.008), m_well, 0.001)

	# 精雕出币斗（外圈深暗缝 + 暗枪灰内壁 + 缎面钢导流肋与防撞唇）
	_box(well, Vector3(0.0, 0.305, 0.418), Vector3(1.01, 0.228, 0.018), m_well, 0.003)
	_box(hopper, Vector3(0.0, 0.305, 0.422), Vector3(0.98, 0.215, 0.028), m_bezel, 0.006)
	_box(well, Vector3(0.0, 0.308, 0.432), Vector3(0.92, 0.182, 0.016), m_well, 0.002)
	_box(chrome, Vector3(0.0, 0.410, 0.442), Vector3(0.99, 0.014, 0.032), m_steel, 0.003)
	_box(hopper, Vector3(0.0, 0.376, 0.458), Vector3(0.28, 0.044, 0.052), m_bezel, 0.006)
	_box(well, Vector3(0.0, 0.357, 0.464), Vector3(0.24, 0.018, 0.038), m_well, 0.002)

	var floor_slab: MeshInstance3D = _box(hopper, Vector3(0.0, 0.195, 0.495), Vector3(0.98, 0.028, 0.165), m_steel, 0.006)
	floor_slab.rotation.x = 0.10
	var rubber_mat: MeshInstance3D = _box(hopper, Vector3(0.0, 0.212, 0.494), Vector3(0.89, 0.007, 0.125), m_rubber, 0.002)
	rubber_mat.rotation.x = 0.10
	for ri: int in range(6):
		var rz: float = 0.448 + float(ri) * 0.018
		_box(well, Vector3(0.0, 0.216 - float(ri) * 0.0018, rz), Vector3(0.86, 0.003, 0.005), m_well, 0.0)

	var front_lip: MeshInstance3D = _box(hopper, Vector3(0.0, 0.234, 0.562), Vector3(0.99, 0.072, 0.026), _mat(&"satin"), 0.007)
	front_lip.rotation.x = -0.22
	_box(chrome, Vector3(0.0, 0.268, 0.556), Vector3(0.985, 0.010, 0.028),
		AgedSurfaces.polished_contact(_mat(&"champagne")), 0.003)
	_box(chrome, Vector3(0.0, 0.208, 0.576), Vector3(0.965, 0.011, 0.008), m_steel, 0.002)

	for sx: int in [-1, 1]:
		var sxf: float = float(sx)
		_box(hopper, Vector3(sxf * 0.486, 0.285, 0.498), Vector3(0.032, 0.185, 0.155), m_steel, 0.007)
		_box(chrome, Vector3(sxf * 0.486, 0.378, 0.498), Vector3(0.035, 0.010, 0.156), m_chrome, 0.003)
		_box(chrome, Vector3(sxf * 0.488, 0.264, 0.564), Vector3(0.038, 0.028, 0.032), m_chrome, 0.004)
		_screw(chrome, well, Vector3(sxf * 0.488, 0.264, 0.581), 0.0045, Vector3.BACK)


func _build_neon_rails_and_hinges(rails: Node3D, chrome: Node3D, brass: Node3D, well: Node3D) -> void:
	var m_steel: StandardMaterial3D = _mat(&"steel")
	var m_bezel: StandardMaterial3D = _mat(&"bezel")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_brass: StandardMaterial3D = _mat(&"brass")
	var m_well: StandardMaterial3D = _mat(&"well")

	# 连续玻璃管只在结构接缝处固定，背面为嵌入式灯槽。
	for sx: int in [-1, 1]:
		var rx: float = float(sx) * 0.615
		_box(well, Vector3(rx - float(sx) * 0.026, 0.945, 0.415), Vector3(0.008, 1.56, 0.072), m_well, 0.001)
		_box(rails, Vector3(rx, 0.945, 0.415), Vector3(0.054, 1.55, 0.068), m_bezel, 0.011)
		_box(well, Vector3(rx, 0.945, 0.448), Vector3(0.028, 1.50, 0.012), m_well, 0.002)
		# 上段外挂悬挑工业管夹（连接收窄上箱与灯管顶端）
		_box(rails, Vector3(float(sx) * 0.594, 1.882, 0.444), Vector3(0.054, 0.024, 0.028), m_bezel, 0.004)
		for cy: float in [0.19, 0.68, 1.11, 1.69, 1.882]:
			_box(chrome, Vector3(rx, cy, 0.455), Vector3(0.058, 0.026, 0.026), m_bezel, 0.004)
			_box(brass, Vector3(rx, cy, 0.470), Vector3(0.048, 0.009, 0.006), m_brass, 0.001)

	# 左侧三组重型多节筒式门轴铰链（镀铬/钢交错轴套 + 黄铜销帽，完全复刻撕撕乐）
	for hy: float in [0.34, 0.96, 1.54]:
		_box(rails, Vector3(-0.638, hy, 0.398), Vector3(0.022, 0.115, 0.040), m_steel, 0.003)
		for k: int in range(-1, 2):
			var kn_parent: Node3D = chrome if k == 0 else rails
			var kn_mat: StandardMaterial3D = m_chrome if k == 0 else m_steel
			_rod(kn_parent, Vector3(-0.650, hy + float(k) * 0.036 - 0.016, 0.416),
					Vector3(-0.650, hy + float(k) * 0.036 + 0.016, 0.416), 0.013, kn_mat)
		for cs: int in [-1, 1]:
			var csf: float = float(cs)
			_rod(brass, Vector3(-0.650, hy + csf * 0.0535, 0.416),
					Vector3(-0.650, hy + csf * 0.0625, 0.416), 0.010, m_brass)


#endregion


#region Native SurfaceTool 16-Stop Reel Drums & Mechanical S-Arm Lever

## 使用 Godot 原生 SurfaceTool 构建 16 格高细分无缝柱面机械滚筒（Surface 0 = 连续符号条带，Surface 1 = 深枪灰金属轮缘）
func _build_reel_drum(index: int, center: Vector3) -> MeshInstance3D:
	var stop_count: int = SlotMachineConfig.REEL_STOP_COUNT
	var sub_per_stop: int = 6
	var total_segs: int = stop_count * sub_per_stop
	var half_w: float = REEL_WIDTH * 0.5
	var step_angle: float = TAU / float(stop_count)

	# Surface 0: 高平滑圆柱符号条带（96 段圆周细分，消除多边形棱角，v 精准对应 16 格）
	var st_strip: SurfaceTool = SurfaceTool.new()
	st_strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: int in range(total_segs):
		var v0: float = float(s) / float(total_segs)
		var v1: float = float(s + 1) / float(total_segs)
		var th0: float = 0.5 * step_angle - v0 * TAU
		var th1: float = 0.5 * step_angle - v1 * TAU

		var n0: Vector3 = Vector3(0.0, sin(th0), cos(th0))
		var n1: Vector3 = Vector3(0.0, sin(th1), cos(th1))
		var p_l0: Vector3 = Vector3(-half_w, REEL_RADIUS * n0.y, REEL_RADIUS * n0.z)
		var p_r0: Vector3 = Vector3(half_w, REEL_RADIUS * n0.y, REEL_RADIUS * n0.z)
		var p_l1: Vector3 = Vector3(-half_w, REEL_RADIUS * n1.y, REEL_RADIUS * n1.z)
		var p_r1: Vector3 = Vector3(half_w, REEL_RADIUS * n1.y, REEL_RADIUS * n1.z)

		# Godot 正面朝向 +Z（从 +Z 视角看顺时针缠绕 -> 法线朝外）
		st_strip.set_normal(n0)
		st_strip.set_uv(Vector2(0.0, v0))
		st_strip.add_vertex(p_l0)
		st_strip.set_normal(n0)
		st_strip.set_uv(Vector2(1.0, v0))
		st_strip.add_vertex(p_r0)
		st_strip.set_normal(n1)
		st_strip.set_uv(Vector2(1.0, v1))
		st_strip.add_vertex(p_r1)

		st_strip.set_normal(n0)
		st_strip.set_uv(Vector2(0.0, v0))
		st_strip.add_vertex(p_l0)
		st_strip.set_normal(n1)
		st_strip.set_uv(Vector2(1.0, v1))
		st_strip.add_vertex(p_r1)
		st_strip.set_normal(n1)
		st_strip.set_uv(Vector2(0.0, v1))
		st_strip.add_vertex(p_l1)

	st_strip.generate_tangents()
	var mesh: ArrayMesh = st_strip.commit()

	# Surface 1: 左右内收式暗金属机械法兰轮缘（外径略小于滚筒带面，避免边缘高光渗出）
	var st_hub: SurfaceTool = SurfaceTool.new()
	st_hub.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hub_r: float = REEL_RADIUS * 0.996
	for side: int in [-1, 1]:
		var sf: float = float(side)
		var x_in: float = sf * half_w
		var x_out: float = sf * (half_w + 0.003)
		var c_pt: Vector3 = Vector3(x_out + sf * 0.002, 0.0, 0.0)
		var cap_n: Vector3 = Vector3(sf, 0.0, 0.0)
		for s: int in range(total_segs):
			var a0: float = TAU * float(s) / float(total_segs)
			var a1: float = TAU * float(s + 1) / float(total_segs)
			var d0: Vector3 = Vector3(0.0, sin(a0), cos(a0))
			var d1: Vector3 = Vector3(0.0, sin(a1), cos(a1))
			var in0: Vector3 = Vector3(x_in, hub_r * d0.y, hub_r * d0.z)
			var in1: Vector3 = Vector3(x_in, hub_r * d1.y, hub_r * d1.z)
			var out0: Vector3 = Vector3(x_out, hub_r * 0.93 * d0.y, hub_r * 0.93 * d0.z)
			var out1: Vector3 = Vector3(x_out, hub_r * 0.93 * d1.y, hub_r * 0.93 * d1.z)
			if side > 0:
				_add_tri(st_hub, in0, out0, out1, d0)
				_add_tri(st_hub, in0, out1, in1, d1)
				_add_tri(st_hub, out0, c_pt, out1, cap_n)
			else:
				_add_tri(st_hub, in0, out1, out0, d0)
				_add_tri(st_hub, in0, in1, out1, d1)
				_add_tri(st_hub, out0, out1, c_pt, cap_n)
	st_hub.generate_tangents()
	st_hub.commit(mesh)

	var drum: MeshInstance3D = MeshInstance3D.new()
	drum.name = "ReelDrum_%d" % index
	drum.position = center
	drum.mesh = mesh
	return drum


func _build_lever_assembly(root: Node3D) -> Dictionary:
	var m_brass: StandardMaterial3D = _mat(&"brass")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_knob: StandardMaterial3D = _mat(&"knob_red")

	# LeverBase：前移至右前腰部（y = 0.850, z = 0.395），球头严格低于背景墙压力表
	var lbase: Node3D = _group(root, "LeverBase")
	_rod(lbase, Vector3(0.612, 0.850, 0.395), Vector3(0.644, 0.850, 0.395), 0.082, m_brass)
	_rod(lbase, Vector3(0.633, 0.850, 0.395), Vector3(0.675, 0.850, 0.395), 0.056, m_brass)
	_box(lbase, Vector3(0.642, 0.875, 0.425), Vector3(0.042, 0.105, 0.068), m_brass, 0.008)
	for i: int in range(6):
		var a: float = TAU * float(i) / 6.0
		var bp: Vector3 = Vector3(0.644, 0.850 + 0.068 * sin(a), 0.395 + 0.068 * cos(a))
		var bolt: MeshInstance3D = _mesh(lbase, bp, _geo.hex_prism(0.0048, 0.008), m_chrome)
		bolt.rotation.z = PI * 0.5

	# LeverPivot：拉杆旋转铰点（局部原点即轴心）
	var lpivot: Node3D = _group(root, "LeverPivot")
	lpivot.position = Vector3(0.665, 0.850, 0.395)

	# LeverArm：铰链套筒 + 优雅 S 型镀铬弯管 + 球头下颈环
	var larm: Node3D = _group(lpivot, "LeverArm")
	_rod(larm, Vector3(-0.005, 0.0, 0.0), Vector3(0.041, 0.0, 0.0), 0.036, m_chrome)
	var arm_pts: PackedVector3Array = PackedVector3Array([
		Vector3(0.022, 0.000, 0.000),
		Vector3(0.056, 0.018, 0.012),
		Vector3(0.072, 0.080, 0.026),
		Vector3(0.074, 0.175, 0.038),
		Vector3(0.070, 0.265, 0.045),
		Vector3(0.065, 0.318, 0.049),
	])
	_mesh(larm, Vector3.ZERO, _geo.tube(arm_pts, 0.0132), AgedSurfaces.polished_contact(m_chrome))
	_rod(larm, Vector3(0.065, 0.298, 0.049), Vector3(0.065, 0.318, 0.049), 0.021, m_chrome)

	# LeverKnob：高光清漆赌城球头（支持购买配重拉杆后动态切换鎏金球头材质）
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = 0.042
	sphere.height = 0.084
	sphere.radial_segments = 32
	sphere.rings = 18
	var lknob: MeshInstance3D = _mesh(lpivot, Vector3(0.065, 0.348, 0.050), sphere, m_knob)
	lknob.name = "LeverKnob"

	return {"pivot": lpivot, "knob": lknob}


## 机顶经典双色赌场警报塔灯（底座严格坐于 y = 2.033 镀铬冠顶，顶高 y = 2.142，距顶霓虹 y = 2.21 留出安全空间）
func _build_topper_candle(root: Node3D) -> Dictionary:
	var m_steel: StandardMaterial3D = _mat(&"steel")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_well: StandardMaterial3D = _mat(&"well")

	var candle: Node3D = _group(root, "TopperCandle")
	candle.position = Vector3(0.0, 2.033, 0.12)
	candle.scale.y = 0.80

	# 1) 车削枪灰钢喇叭底座（h = 0.022m）+ 四向镀铬锚固螺钉
	var ped_profile: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(0.048, 0.0),
		Vector2(0.048, 0.0045),
		Vector2(0.043, 0.0070),
		Vector2(0.036, 0.0125),
		Vector2(0.034, 0.0190),
		Vector2(0.036, 0.0215),
		Vector2(0.031, 0.0220),
		Vector2(0.0, 0.0220),
	])
	_mesh(candle, Vector3.ZERO, _geo.lathe(ped_profile, 32), m_steel)
	for i: int in range(4):
		var a: float = PI * 0.25 + TAU * float(i) * 0.25
		var bx: float = cos(a) * 0.041
		var bz: float = sin(a) * 0.041
		_rod(candle, Vector3(bx, 0.004, bz), Vector3(bx, 0.0075, bz), 0.0028, m_chrome)

	# 2) 下层琥珀色微弧透光灯罩（y = 0.022 .. 0.054）
	var lower_profile: PackedVector2Array = PackedVector2Array([
		Vector2(0.0300, 0.0),
		Vector2(0.0315, 0.005),
		Vector2(0.0324, 0.016),
		Vector2(0.0315, 0.027),
		Vector2(0.0298, 0.032),
	])
	var amber_lens: MeshInstance3D = _mesh(candle, Vector3(0.0, 0.022, 0.0), _geo.lathe(lower_profile, 32), m_well)
	amber_lens.name = "CandleAmberLens"

	# 3) 中央镀铬倒角分色隔环（y = 0.054 .. 0.062）
	var collar_profile: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(0.0325, 0.0),
		Vector2(0.0352, 0.0022),
		Vector2(0.0352, 0.0058),
		Vector2(0.0320, 0.0080),
		Vector2(0.0, 0.0080),
	])
	_mesh(candle, Vector3(0.0, 0.054, 0.0), _geo.lathe(collar_profile, 32), m_chrome)

	# 4) 上层绯红色微弧透光灯罩（y = 0.062 .. 0.092）
	var upper_profile: PackedVector2Array = PackedVector2Array([
		Vector2(0.0292, 0.0),
		Vector2(0.0302, 0.006),
		Vector2(0.0304, 0.015),
		Vector2(0.0286, 0.025),
		Vector2(0.0260, 0.030),
	])
	var crimson_lens: MeshInstance3D = _mesh(candle, Vector3(0.0, 0.062, 0.0), _geo.lathe(upper_profile, 32), m_well)
	crimson_lens.name = "CandleCrimsonLens"

	# 5) 镀铬车削圆穹顶帽 + 迷你黄铜顶珠（y = 0.092 .. 0.109，总高 y = 2.142m）
	var cap_profile: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(0.0298, 0.0),
		Vector2(0.0308, 0.0028),
		Vector2(0.0278, 0.0065),
		Vector2(0.0190, 0.0112),
		Vector2(0.0085, 0.0135),
		Vector2(0.0, 0.0142),
	])
	_mesh(candle, Vector3(0.0, 0.092, 0.0), _geo.lathe(cap_profile, 32), m_chrome)
	_mesh(candle, Vector3(0.0, 0.1055, 0.0), _geo.dome(0.0052, 0.0042, 14, 5), m_steel)

	return {
		"root": candle,
		"amber": amber_lens,
		"crimson": crimson_lens,
	}

#endregion


#region Low-Level Geometry & Batching Helpers

func _mat(key: StringName) -> StandardMaterial3D:
	return _mats.get(key) as StandardMaterial3D


func _mat_fallback(primary: StringName, fallback: StringName) -> StandardMaterial3D:
	if _mats.has(primary) and _mats[primary] != null:
		return _mats[primary] as StandardMaterial3D
	return _mats.get(fallback) as StandardMaterial3D


func _group(parent: Node3D, node_name: String) -> Node3D:
	var n: Node3D = Node3D.new()
	n.name = node_name
	parent.add_child(n)
	return n


func _mesh(parent: Node3D, pos: Vector3, shape: Mesh, mat: StandardMaterial3D) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.position = pos
	part.mesh = shape
	part.material_override = mat
	parent.add_child(part)
	return part


func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: StandardMaterial3D, bevel: float = 0.004) -> MeshInstance3D:
	return _mesh(parent, pos, _geo.box(size, bevel), mat)


func _frame(parent: Node3D, pos: Vector3, outer: Vector2, inner: Vector2, depth: float, inset: float, mat: StandardMaterial3D) -> MeshInstance3D:
	return _mesh(parent, pos, _geo.beveled_frame(outer, inner, depth, inset), mat)


func _rod(parent: Node3D, a: Vector3, b: Vector3, radius: float, mat: StandardMaterial3D) -> MeshInstance3D:
	var delta: Vector3 = b - a
	var length: float = delta.length()
	if length <= 0.0001:
		return null
	var part: MeshInstance3D = _mesh(parent, (a + b) * 0.5, _geo.cylinder(radius, snappedf(length, 0.00001)), mat)
	var dir: Vector3 = delta / length
	if absf(dir.dot(Vector3.UP)) > 0.999:
		if dir.y < 0.0:
			part.rotation.x = PI
	else:
		part.quaternion = Quaternion(Vector3.UP, dir)
	return part


func _screw(chrome_parent: Node3D, well_parent: Node3D, pos: Vector3, radius: float, axis: Vector3) -> void:
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_well: StandardMaterial3D = _mat(&"well")
	var dir: Vector3 = axis.normalized()
	_rod(chrome_parent, pos - dir * 0.0012, pos + dir * 0.0024, radius, m_chrome)
	var rot: Quaternion = Quaternion(Vector3.BACK, dir)
	var sa: MeshInstance3D = _box(well_parent, pos + dir * 0.0026, Vector3(radius * 1.12, radius * 0.24, 0.0012), m_well, 0.0)
	sa.quaternion = rot * Quaternion(Vector3.BACK, 0.4)
	var sb: MeshInstance3D = _box(well_parent, pos + dir * 0.0026, Vector3(radius * 0.24, radius * 1.12, 0.0012), m_well, 0.0)
	sb.quaternion = rot * Quaternion(Vector3.BACK, 0.4)


func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	st.set_normal(normal)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(a)
	st.set_normal(normal)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(b)
	st.set_normal(normal)
	st.set_uv(Vector2(0.5, 1.0))
	st.add_vertex(c)


func _batch_static_children(container: Node3D) -> void:
	var groups: Dictionary = {}
	for child: Node in container.get_children():
		var part: MeshInstance3D = child as MeshInstance3D
		if part == null or part.get_child_count() != 0:
			continue
		var mat: StandardMaterial3D = part.material_override as StandardMaterial3D
		if mat == null or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var key: Array = [part.mesh, mat]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(part)
	for key: Array in groups:
		var copies: Array = groups[key]
		if copies.size() < 3:
			continue
		var batch: MultiMesh = MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = key[0] as Mesh
		batch.instance_count = copies.size()
		for i: int in range(copies.size()):
			var p: MeshInstance3D = copies[i] as MeshInstance3D
			batch.set_instance_transform(i, p.transform)
			p.free()
		var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
		inst.name = "Batch_%d" % container.get_child_count()
		inst.multimesh = batch
		inst.material_override = key[1] as StandardMaterial3D
		container.add_child(inst)

#endregion
