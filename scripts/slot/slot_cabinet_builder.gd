extends RefCounted
class_name SlotCabinetBuilder

## 100% 纯 Godot 程序化老虎机精模构建器：
## 完全复刻撕撕乐（vending_machine.gd / main.gd）的 procedural_mesh_helper.gd + procedural_textures.gd 工艺，
## 每个倒角盒、斜檐、圆角护圈、弯管、车削轮与柱面滚筒均原生携带解析平滑法线、完整 UV 与切线，
## 确保拉丝钢、喷塑、镀铬、拉丝黄铜、磨砂工程塑料、缝线皮革与防滑橡胶肋垫法线微纹理 100% 生效，
## 并自动将同型静模零件合批为 MultiMeshInstance3D 控制 Draw Call。

const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")

const REEL_CENTER_Y: float = 1.392
const ROW_PITCH: float = 0.134
const REEL_XS: Array[float] = [-0.236, 0.0, 0.236]
const ROW_YS: Array[float] = [1.526, 1.392, 1.258]
const REEL_RADIUS: float = 0.350
const REEL_Z: float = 0.088
const REEL_WIDTH: float = 0.184
const WIN_W: float = 0.146
const WIN_H: float = 0.112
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

	# 三根独立 16 格无缝柱面实体滚筒（原生 SurfaceTool 柱面 UV + 车削镀铬侧轮缘）
	var drums: Array[MeshInstance3D] = []
	for i: int in range(REEL_XS.size()):
		var drum: MeshInstance3D = _build_reel_drum(i, Vector3(REEL_XS[i], REEL_CENTER_Y, REEL_Z))
		root.add_child(drum)
		drums.append(drum)

	# 右前侧机械摇杆总成（黄铜棘轮座 + 铰接轴 Pivot + 镀铬 S 型弯臂 + 高光球头）
	var lever_refs: Dictionary = _build_lever_assembly(root)

	# 将静态容器中的同型零件合批为 MultiMeshInstance3D，与撕撕乐保持同等极低 Draw Call
	for static_group: Node3D in [
		shell_node, panels_node, marquee_node, well_node,
		deck_node, hopper_node, chrome_node, brass_node, rails_node,
	]:
		_batch_static_children(static_group)

	return {
		"rig_root": root,
		"reel_drums": drums,
		"lever_pivot": lever_refs["pivot"],
		"lever_knob": lever_refs["knob"],
	}


#region Cabinet Structural Builders

func _build_shell_and_crown(shell: Node3D, chrome: Node3D, brass: Node3D, well: Node3D) -> void:
	var m_shell: StandardMaterial3D = _mat(&"shell")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_brass: StandardMaterial3D = _mat(&"brass")
	var m_well: StandardMaterial3D = _mat(&"well")
	var m_rubber: StandardMaterial3D = _mat(&"rubber")

	# 主装甲箱体（宽 1.22m，深 0.76m，充分容纳 r=0.350m 大半径无畸变三轴滚筒）
	_box(shell, Vector3(0.0, 1.01, -0.05), Vector3(1.22, 1.82, 0.76), m_shell, 0.026)
	# 下半前墙板与滚轮窗四周护颊
	_box(shell, Vector3(0.0, 0.54, 0.385), Vector3(1.18, 0.96, 0.085), m_shell, 0.010)
	for sx: int in [-1, 1]:
		_box(shell, Vector3(float(sx) * 0.545, 1.388, 0.385), Vector3(0.11, 0.58, 0.095), m_shell, 0.010)
	_box(shell, Vector3(0.0, 1.662, 0.385), Vector3(1.18, 0.040, 0.095), m_shell, 0.008)
	_box(shell, Vector3(0.0, 1.110, 0.385), Vector3(1.18, 0.036, 0.095), m_shell, 0.008)

	# 底部阶梯底座 + 四角工业护柱 + 四只重工调平地脚
	_box(shell, Vector3(0.0, 0.095, 0.01), Vector3(1.25, 0.110, 0.85), m_shell, 0.014)
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			var fx: float = float(sx) * 0.505
			var fz: float = 0.01 + float(sz) * 0.325
			_rod(well, Vector3(fx, 0.0, fz), Vector3(fx, 0.032, fz), 0.052, m_well)
			_rod(chrome, Vector3(fx, 0.028, fz), Vector3(fx, 0.052, fz), 0.032, m_chrome)
			_box(shell, Vector3(float(sx) * 0.602, 1.015, 0.01 + float(sz) * 0.375), Vector3(0.054, 1.83, 0.072), m_shell, 0.011)

	# 紧凑阶梯复古冠顶（顶高严格 2.033m，与房间顶霓虹保持安全距离）
	_box(shell, Vector3(0.0, 1.985, 0.06), Vector3(1.20, 0.030, 0.74), m_shell, 0.008)
	_box(brass, Vector3(0.0, 2.012, 0.13), Vector3(0.98, 0.022, 0.56), m_brass, 0.006)
	_box(chrome, Vector3(0.0, 2.027, 0.18), Vector3(0.64, 0.012, 0.38), m_chrome, 0.004)

	# 细节 C：整圈一体铸铬前门框 + 深黑氯丁橡胶防尘密封胶条
	_frame(chrome, Vector3(0.0, 1.040, 0.432), Vector2(1.196, 1.778), Vector2(1.158, 1.744), 0.024, 0.005, m_chrome)
	_frame(shell, Vector3(0.0, 1.040, 0.418), Vector2(1.204, 1.786), Vector2(1.178, 1.760), 0.012, 0.002, m_rubber)

	# 底部黄铜踢脚饰条与镀铬护条
	_box(brass, Vector3(0.0, 0.056, 0.442), Vector3(1.22, 0.011, 0.024), m_brass, 0.002)
	_box(chrome, Vector3(0.0, 0.150, 0.442), Vector3(1.22, 0.012, 0.028), m_chrome, 0.003)


func _build_door_and_sides(panels: Node3D, chrome: Node3D, brass: Node3D, well: Node3D) -> void:
	var m_panel: StandardMaterial3D = _mat(&"panel")
	var m_steel: StandardMaterial3D = _mat(&"steel")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_brass: StandardMaterial3D = _mat(&"brass")
	var m_well: StandardMaterial3D = _mat(&"well")

	# 左右侧检修门板 + 上下百叶散热格栅 + 铆接金属规格铭牌
	for sx: int in [-1, 1]:
		var sxf: float = float(sx)
		_box(panels, Vector3(sxf * 0.614, 1.00, -0.02), Vector3(0.014, 1.46, 0.56), m_panel, 0.004)
		for ly_center: float in [1.46, 0.46]:
			_box(well, Vector3(sxf * 0.618, ly_center, -0.05), Vector3(0.010, 0.24, 0.34), m_well, 0.002)
			for i: int in range(6):
				var sy: float = ly_center - 0.092 + float(i) * 0.037
				var slat: MeshInstance3D = _box(panels, Vector3(sxf * 0.624, sy, -0.05), Vector3(0.016, 0.013, 0.31), m_panel, 0.002)
				slat.rotation.z = sxf * 0.45
		_box(chrome, Vector3(sxf * 0.623, 0.96, -0.06), Vector3(0.006, 0.12, 0.22), m_chrome, 0.002)
		_box(well, Vector3(sxf * 0.626, 0.96, -0.06), Vector3(0.003, 0.105, 0.20), m_well, 0.001)

	# 细节 C 右侧商用双稽核钥匙锁：上方梅花主门锁 + 管理员复位钥匙开关（y = 1.25）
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

	# 细节 C 右侧下方钱箱 T-Handle 嵌入式安全门锁（y = 0.48，安全避让上方拉杆）
	var lx: float = 0.620
	var ly: float = 0.48
	var lz: float = 0.33
	_box(chrome, Vector3(lx, ly, lz), Vector3(0.018, 0.165, 0.068), m_chrome, 0.004)
	_box(well, Vector3(lx + 0.006, ly, lz), Vector3(0.008, 0.132, 0.048), m_well, 0.002)
	_box(chrome, Vector3(lx + 0.011, ly + 0.016, lz), Vector3(0.012, 0.078, 0.015), m_chrome, 0.003)
	_box(chrome, Vector3(lx + 0.012, ly + 0.048, lz), Vector3(0.013, 0.015, 0.038), m_chrome, 0.003)
	_rod(brass, Vector3(lx + 0.010, ly + 0.006, lz), Vector3(lx + 0.020, ly + 0.006, lz), 0.012, m_brass)
	_rod(well, Vector3(lx + 0.018, ly + 0.006, lz), Vector3(lx + 0.022, ly + 0.006, lz), 0.006, m_well)

	# 前腹板酒红烤漆底板 + 底部踢脚百叶散热窗
	_box(panels, Vector3(0.0, 0.550, 0.425), Vector3(1.14, 0.250, 0.020), m_panel, 0.005)
	_box(well, Vector3(0.0, 0.098, 0.436), Vector3(0.80, 0.068, 0.014), m_well, 0.002)
	for i: int in range(3):
		var k_slat: MeshInstance3D = _box(panels, Vector3(0.0, 0.076 + float(i) * 0.021, 0.443), Vector3(0.76, 0.008, 0.014), m_steel, 0.001)
		k_slat.rotation.x = 0.48


func _build_marquee_housing(mq: Node3D, chrome: Node3D, brass: Node3D, well: Node3D) -> void:
	var m_steel: StandardMaterial3D = _mat(&"steel")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_brass: StandardMaterial3D = _mat(&"brass")
	var m_well: StandardMaterial3D = _mat(&"well")

	# 撕撕乐同款斜切倒角金属遮光檐口（visor 几何，自带 UV/法线）
	_mesh(mq, Vector3(0.0, 1.958, 0.442), _geo.visor(1.30, 0.034, 0.195, 0.014, 0.014), m_steel)
	_box(chrome, Vector3(0.0, 1.932, 0.536), Vector3(1.26, 0.008, 0.010), m_chrome, 0.002)
	_box(brass, Vector3(0.0, 1.924, 0.520), Vector3(1.22, 0.007, 0.016), m_brass, 0.002)

	# 空心深腔灯箱外壳（背板严控在 z <= 0.415，彻底消除对 z = 0.448 画板的任何遮挡）
	_box(mq, Vector3(0.0, MARQUEE_Y, 0.375), Vector3(1.20, 0.246, 0.080), m_steel, 0.010)
	_frame(mq, Vector3(0.0, MARQUEE_Y, 0.445), Vector2(1.21, 0.250), Vector2(1.11, 0.188), 0.062, 0.006, m_steel)
	_box(well, Vector3(0.0, MARQUEE_Y, 0.422), Vector3(1.12, 0.192, 0.014), m_well, 0.002)
	_frame(chrome, Vector3(0.0, MARQUEE_Y, 0.464), Vector2(1.17, 0.224), Vector2(1.11, 0.184), 0.022, 0.003, m_chrome)
	_frame(brass, Vector3(0.0, MARQUEE_Y, 0.456), Vector2(1.135, 0.200), Vector2(1.095, 0.176), 0.018, 0.002, m_brass)

	# 四角黄铜 L 型护片 + 镀铬角块 + 沉头十字螺丝（完全对齐撕撕乐灯箱工艺）
	for sx: int in [-1, 1]:
		for sy: int in [-1, 1]:
			var sxf: float = float(sx)
			var syf: float = float(sy)
			var cx: float = sxf * 0.586
			var cy: float = MARQUEE_Y + syf * 0.108
			_box(brass, Vector3(cx - sxf * 0.022, cy, 0.479), Vector3(0.062, 0.024, 0.009), m_brass, 0.002)
			_box(brass, Vector3(cx, cy - syf * 0.018, 0.479), Vector3(0.024, 0.052, 0.009), m_brass, 0.002)
			_box(chrome, Vector3(cx, cy, 0.481), Vector3(0.020, 0.020, 0.008), m_chrome, 0.002)
			_screw(chrome, well, Vector3(cx - sxf * 0.034, cy, 0.484), 0.0046, Vector3.BACK)
			_screw(chrome, well, Vector3(cx, cy - syf * 0.028, 0.484), 0.0046, Vector3.BACK)

	# 32 枚环绕黄铜圆灯座（自动合批为 MultiMesh）
	var cup_mesh: Mesh = _geo.cylinder(0.0070, 0.008)
	for i: int in range(13):
		var bx: float = lerpf(-0.505, 0.505, float(i) / 12.0)
		for sy: int in [-1, 1]:
			var c_h: MeshInstance3D = _mesh(brass, Vector3(bx, MARQUEE_Y + float(sy) * 0.114, 0.479), cup_mesh, m_brass)
			c_h.rotation.x = PI * 0.5
	for i: int in range(3):
		var by: float = MARQUEE_Y - 0.052 + 0.052 * float(i)
		for sx: int in [-1, 1]:
			var c_v: MeshInstance3D = _mesh(brass, Vector3(float(sx) * 0.594, by, 0.479), cup_mesh, m_brass)
			c_v.rotation.x = PI * 0.5


func _build_3x3_reel_bay(well: Node3D, chrome: Node3D, brass: Node3D) -> void:
	var m_well: StandardMaterial3D = _mat(&"well")
	var m_mask: StandardMaterial3D = _mat(&"reel_mask")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_brass: StandardMaterial3D = _mat(&"brass")
	var m_rubber: StandardMaterial3D = _mat(&"rubber")

	# 深邃消光滚轮腔（容纳 r=0.350m 大滚筒）
	_box(well, Vector3(0.0, REEL_CENTER_Y, -0.30), Vector3(0.86, 0.74, 0.03), m_well, 0.002)
	_box(well, Vector3(0.0, REEL_CENTER_Y + 0.245, 0.12), Vector3(0.86, 0.030, 0.64), m_well, 0.002)
	_box(well, Vector3(0.0, REEL_CENTER_Y - 0.245, 0.12), Vector3(0.86, 0.030, 0.64), m_well, 0.002)
	for sx: int in [-1, 1]:
		_box(well, Vector3(float(sx) * 0.415, REEL_CENTER_Y, 0.12), Vector3(0.030, 0.50, 0.64), m_well, 0.002)

	# 外层阶梯铸铬 + 橡胶密封圈 + 拉丝黄铜滚轮主视窗外框
	_frame(chrome, Vector3(0.0, REEL_CENTER_Y, 0.440), Vector2(0.995, 0.530), Vector2(0.774, 0.428), 0.056, 0.009, m_chrome)
	_frame(well, Vector3(0.0, REEL_CENTER_Y, 0.452), Vector2(0.788, 0.442), Vector2(0.766, 0.420), 0.024, 0.002, m_rubber)
	_frame(brass, Vector3(0.0, REEL_CENTER_Y, 0.458), Vector2(0.892, 0.482), Vector2(0.780, 0.434), 0.022, 0.004, m_brass)
	_box(brass, Vector3(0.0, REEL_CENTER_Y + 0.270, 0.452), Vector3(1.02, 0.013, 0.044), m_brass, 0.003)
	_box(brass, Vector3(0.0, REEL_CENTER_Y - 0.270, 0.452), Vector3(1.02, 0.013, 0.044), m_brass, 0.003)
	for sx: int in [-1, 1]:
		for sy: int in [-1, 1]:
			_screw(chrome, well, Vector3(float(sx) * 0.472, REEL_CENTER_Y + float(sy) * 0.238, 0.469), 0.0052, Vector3.BACK)

	# 丝印暗玻璃 3×3 九窗面罩（精确解析 4 行 × 4 列网格拼接，零穿模零布尔伪影）
	_build_silkscreen_3x3_mask(well, Vector3(0.0, REEL_CENTER_Y, 0.448), 0.772, 0.426, 0.010, m_mask)

	# 两条横贯左右的全宽镀铬+黄铜横梁（清晰分出上/中/下三排）
	for bar_y: float in [REEL_CENTER_Y + ROW_PITCH * 0.5, REEL_CENTER_Y - ROW_PITCH * 0.5]:
		_box(chrome, Vector3(0.0, bar_y, 0.455), Vector3(0.774, 0.010, 0.014), m_chrome, 0.0024)
		_box(brass, Vector3(0.0, bar_y, 0.461), Vector3(0.766, 0.0032, 0.004), m_brass, 0.0008)

	# 9 个独立双层金边方窗（1.30:1 方正视窗比例，每格带倒角黄铜内框 + 精细镀铬高光外唇）
	var inner_win_frame: Mesh = _geo.beveled_frame(Vector2(WIN_W + 0.015, WIN_H + 0.013), Vector2(WIN_W - 0.002, WIN_H - 0.002), 0.012, 0.0022)
	var outer_win_lip: Mesh = _geo.beveled_frame(Vector2(WIN_W + 0.021, WIN_H + 0.019), Vector2(WIN_W + 0.013, WIN_H + 0.011), 0.006, 0.0012)
	for ry: float in ROW_YS:
		for rx: float in REEL_XS:
			_mesh(brass, Vector3(rx, ry, 0.454), inner_win_frame, m_brass)
			_mesh(chrome, Vector3(rx, ry, 0.458), outer_win_lip, m_chrome)

	# 左右 1–5 线金属铭牌黄铜底座（共 10 座，背光片与数字由主模块挂载实现中奖联动）
	for side_x: float in [-0.440, 0.440]:
		for dy: float in [0.184, ROW_PITCH, 0.0, -ROW_PITCH, -0.184]:
			var by: float = REEL_CENTER_Y + dy
			_box(brass, Vector3(side_x, by, 0.469), Vector3(0.044, 0.034, 0.012), m_brass, 0.0025)
			_box(well, Vector3(side_x, by, 0.473), Vector3(0.034, 0.024, 0.005), m_well, 0.001)


func _build_silkscreen_3x3_mask(parent: Node3D, center: Vector3, outer_w: float, outer_h: float, thickness: float, mat: StandardMaterial3D) -> void:
	var x_min: float = center.x - outer_w * 0.5
	var x_max: float = center.x + outer_w * 0.5
	var y_min: float = center.y - outer_h * 0.5
	var y_max: float = center.y + outer_h * 0.5

	var y_edges: Array[float] = [
		y_min,
		ROW_YS[2] - WIN_H * 0.5, ROW_YS[2] + WIN_H * 0.5,
		ROW_YS[1] - WIN_H * 0.5, ROW_YS[1] + WIN_H * 0.5,
		ROW_YS[0] - WIN_H * 0.5, ROW_YS[0] + WIN_H * 0.5,
		y_max,
	]
	for k: int in range(0, y_edges.size(), 2):
		var ya: float = y_edges[k]
		var yb: float = y_edges[k + 1]
		if yb - ya > 0.0005:
			_box(parent, Vector3(center.x, (ya + yb) * 0.5, center.z), Vector3(outer_w, yb - ya, thickness), mat, 0.0008)

	var x_edges: Array[float] = [
		x_min,
		REEL_XS[0] - WIN_W * 0.5, REEL_XS[0] + WIN_W * 0.5,
		REEL_XS[1] - WIN_W * 0.5, REEL_XS[1] + WIN_W * 0.5,
		REEL_XS[2] - WIN_W * 0.5, REEL_XS[2] + WIN_W * 0.5,
		x_max,
	]
	for ry: float in ROW_YS:
		for k: int in range(0, x_edges.size(), 2):
			var xa: float = x_edges[k]
			var xb: float = x_edges[k + 1]
			if xb - xa > 0.0005:
				_box(parent, Vector3((xa + xb) * 0.5, ry, center.z), Vector3(xb - xa, WIN_H + 0.001, thickness), mat, 0.0008)


func _build_mid_waist_housings(panel_host: Node3D, chrome: Node3D, brass: Node3D, well: Node3D) -> void:
	var m_steel: StandardMaterial3D = _mat(&"steel")
	var m_bezel: StandardMaterial3D = _mat(&"bezel")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_brass: StandardMaterial3D = _mat(&"brass")
	var m_well: StandardMaterial3D = _mat(&"well")
	var m_polymer: StandardMaterial3D = _mat(&"polymer")

	# 中腰商业仪器带上下镀铬封边横档与底板
	_box(chrome, Vector3(0.0, 1.114, 0.442), Vector3(1.16, 0.011, 0.034), m_chrome, 0.003)
	_box(chrome, Vector3(0.0, 0.890, 0.442), Vector3(1.16, 0.011, 0.034), m_chrome, 0.003)
	_box(panel_host, Vector3(0.0, BELT_Y, 0.432), Vector3(1.15, 0.214, 0.020), m_steel, 0.004)

	# A) 左侧 TITO 出票打印机壳体（x = -0.445）
	var tx: float = -0.445
	_box(panel_host, Vector3(tx, BELT_Y, 0.448), Vector3(0.220, 0.184, 0.022), m_polymer, 0.006)
	_frame(chrome, Vector3(tx, BELT_Y, 0.456), Vector2(0.212, 0.174), Vector2(0.194, 0.156), 0.012, 0.003, m_chrome)
	_box(well, Vector3(tx - 0.014, BELT_Y + 0.054, 0.460), Vector3(0.148, 0.028, 0.006), m_well, 0.001)
	_rod(chrome, Vector3(tx + 0.076, BELT_Y + 0.054, 0.458), Vector3(tx + 0.076, BELT_Y + 0.054, 0.464), 0.0062, m_chrome)
	_box(well, Vector3(tx, BELT_Y + 0.002, 0.464), Vector3(0.146, 0.010, 0.010), m_well, 0.001)
	var tito_lip: MeshInstance3D = _box(chrome, Vector3(tx, BELT_Y - 0.026, 0.464), Vector3(0.154, 0.016, 0.016), m_chrome, 0.003)
	tito_lip.rotation.x = 0.35

	# B) 中央独立镀铬+黄铜框 VFD 数码仪表窗（x = -0.088）
	var vx: float = -0.088
	_frame(chrome, Vector3(vx, BELT_Y, 0.454), Vector2(0.462, 0.184), Vector2(0.428, 0.152), 0.026, 0.004, m_chrome)
	_frame(brass, Vector3(vx, BELT_Y, 0.450), Vector2(0.434, 0.158), Vector2(0.416, 0.142), 0.018, 0.002, m_brass)
	_box(well, Vector3(vx, BELT_Y, 0.443), Vector3(0.422, 0.148, 0.010), m_well, 0.001)
	_box(chrome, Vector3(vx, BELT_Y - 0.022, 0.449), Vector3(0.406, 0.003, 0.003), m_chrome, 0.0)
	_box(chrome, Vector3(vx - 0.072, BELT_Y + 0.026, 0.449), Vector3(0.003, 0.070, 0.003), m_chrome, 0.0)
	_box(chrome, Vector3(vx + 0.075, BELT_Y + 0.026, 0.449), Vector3(0.003, 0.070, 0.003), m_chrome, 0.0)

	# C) 右侧撕撕乐同款 MEI/ICT 商业纸币校验器壳体（x = +0.312）
	var bx: float = 0.312
	_box(panel_host, Vector3(bx, BELT_Y, 0.448), Vector3(0.302, 0.190, 0.024), m_polymer, 0.006)
	_frame(chrome, Vector3(bx, BELT_Y, 0.455), Vector2(0.294, 0.182), Vector2(0.278, 0.166), 0.012, 0.002, m_chrome)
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

	# D) 细节 B：最右立式镀铬 $1 投币头与退币键护框（x = +0.520）
	var cx_coin: float = 0.520
	_box(chrome, Vector3(cx_coin, BELT_Y, 0.450), Vector3(0.088, 0.184, 0.022), m_chrome, 0.005)
	_box(well, Vector3(cx_coin, BELT_Y, 0.459), Vector3(0.068, 0.160, 0.008), m_well, 0.002)
	_box(chrome, Vector3(cx_coin, BELT_Y + 0.032, 0.474), Vector3(0.048, 0.072, 0.032), m_chrome, 0.007)
	_box(brass, Vector3(cx_coin, BELT_Y + 0.032, 0.490), Vector3(0.032, 0.054, 0.006), m_brass, 0.002)
	_box(well, Vector3(cx_coin, BELT_Y + 0.032, 0.493), Vector3(0.0055, 0.040, 0.010), m_well, 0.0)
	_frame(chrome, Vector3(cx_coin, BELT_Y - 0.044, 0.466), Vector2(0.048, 0.042), Vector2(0.036, 0.030), 0.012, 0.0025, m_chrome)
	for sy_c: float in [BELT_Y - 0.084, BELT_Y + 0.087]:
		_screw(chrome, well, Vector3(cx_coin, sy_c, 0.462), 0.0035, Vector3.BACK)


func _build_control_deck(deck: Node3D, chrome: Node3D, brass: Node3D, well: Node3D) -> void:
	var m_steel: StandardMaterial3D = _mat(&"steel")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_brass: StandardMaterial3D = _mat(&"brass")
	var m_well: StandardMaterial3D = _mat(&"well")
	var m_polymer: StandardMaterial3D = _mat(&"polymer")
	var m_leather: StandardMaterial3D = _mat(&"leather")
	var m_stitch: StandardMaterial3D = _mat(&"stitch")

	# 58° 迎镜面精巧前倾中控台主体（距竖直 32°，按钮字标正对镜头不压扁）与下支撑裙板
	var tilt: float = DECK_TILT_RAD
	var body: MeshInstance3D = _box(deck, DECK_CENTER, Vector3(1.16, DECK_THICKNESS, DECK_SLOPE_LEN), m_steel, 0.013)
	body.rotation.x = tilt
	_box(deck, Vector3(0.0, 0.728, 0.452), Vector3(1.13, 0.082, 0.126), m_steel, 0.010)

	# 细节 D：加厚深酒红缝线皮质手腕靠垫 + 37 道金色明线缝线 + 两端圆弧铸铬防撞护角
	var wrist_y: float = 0.714
	var wrist_z: float = 0.560
	_rod(deck, Vector3(-0.555, wrist_y, wrist_z), Vector3(0.555, wrist_y, wrist_z), 0.030, m_leather)
	var cushion_top: MeshInstance3D = _box(deck, Vector3(0.0, wrist_y + 0.014, wrist_z - 0.012), Vector3(1.11, 0.024, 0.038), m_leather, 0.007)
	cushion_top.rotation.x = tilt
	for si: int in range(37):
		var sx_st: float = -0.525 + float(si) * (1.05 / 36.0)
		_box(brass, Vector3(sx_st, wrist_y + 0.028, wrist_z + 0.007), Vector3(0.013, 0.0022, 0.0025), m_stitch, 0.0)
		_box(brass, Vector3(sx_st, wrist_y + 0.004, wrist_z + 0.0295), Vector3(0.013, 0.0025, 0.0022), m_stitch, 0.0)
	for sx: int in [-1, 1]:
		var sxf: float = float(sx)
		_rod(brass, Vector3(sxf * 0.554, wrist_y, wrist_z), Vector3(sxf * 0.570, wrist_y, wrist_z), 0.032, m_brass)
		var cheek: MeshInstance3D = _box(chrome, Vector3(sxf * 0.584, DECK_CENTER.y, DECK_CENTER.z + 0.002), Vector3(0.025, 0.088, DECK_SLOPE_LEN + 0.010), m_chrome, 0.007)
		cheek.rotation.x = tilt
		_rod(chrome, Vector3(sxf * 0.570, wrist_y, wrist_z), Vector3(sxf * 0.594, wrist_y, wrist_z), 0.031, m_chrome)
		_screw(chrome, well, Vector3(sxf * 0.596, wrist_y, wrist_z), 0.0052, Vector3(sxf, 0.0, 0.0))

	# 斜面上的双区暗色阳极托板 + 黄铜嵌线 + 中央 777 黄铜铭牌底座
	var normal: Vector3 = Vector3(0.0, cos(tilt), sin(tilt))
	var up_slope: Vector3 = Vector3(0.0, sin(tilt), -cos(tilt))
	var face_origin: Vector3 = DECK_CENTER + normal * (DECK_THICKNESS * 0.5)

	var clusters: Array[Array] = [[-0.330, 0.405], [0.245, 0.525]]
	for cl: Array in clusters:
		var cx_p: float = float(cl[0])
		var pw: float = float(cl[1])
		var pp: Vector3 = face_origin + Vector3(cx_p, 0.0, 0.0) + up_slope * 0.002 + normal * 0.0015
		var plate: MeshInstance3D = _box(deck, pp, Vector3(pw, 0.004, 0.128), m_polymer, 0.002)
		plate.rotation.x = tilt
		for sy_b: float in [-0.062, 0.062]:
			var bp: Vector3 = pp + up_slope * sy_b + normal * 0.002
			var bar: MeshInstance3D = _box(brass, bp, Vector3(pw - 0.012, 0.0025, 0.0035), m_brass, 0.0005)
			bar.rotation.x = tilt

	var crest_p: Vector3 = face_origin + Vector3(-0.072, 0.0, 0.0) + up_slope * 0.002 + normal * 0.0035
	var crest_b: MeshInstance3D = _box(brass, crest_p, Vector3(0.078, 0.006, 0.074), m_brass, 0.002)
	crest_b.rotation.x = tilt
	var crest_w: MeshInstance3D = _box(well, crest_p + normal * 0.0028, Vector3(0.066, 0.004, 0.060), m_well, 0.001)
	crest_w.rotation.x = tilt


func _build_belly_frame_and_hopper(hopper: Node3D, chrome: Node3D, brass: Node3D, well: Node3D) -> void:
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_brass: StandardMaterial3D = _mat(&"brass")
	var m_well: StandardMaterial3D = _mat(&"well")
	var m_rubber: StandardMaterial3D = _mat(&"rubber")

	# 全宽复古背光腹板双层画框（y = 0.556）+ 四角十字螺丝
	_frame(chrome, Vector3(0.0, 0.556, 0.438), Vector2(1.060, 0.228), Vector2(0.972, 0.176), 0.026, 0.005, m_chrome)
	_frame(brass, Vector3(0.0, 0.556, 0.444), Vector2(0.996, 0.194), Vector2(0.960, 0.168), 0.016, 0.002, m_brass)
	_box(well, Vector3(0.0, 0.556, 0.428), Vector3(0.968, 0.174, 0.008), m_well, 0.001)
	for sx: int in [-1, 1]:
		for sy: int in [-1, 1]:
			_screw(chrome, well, Vector3(float(sx) * 0.510, 0.556 + float(sy) * 0.096, 0.452), 0.0045, Vector3.BACK)

	# 精雕不锈钢落币/出票盆（含 6 道竖向导流肋、出币挡舌、防滑橡胶肋垫、黄铜防刮唇与护角）
	_box(hopper, Vector3(0.0, 0.305, 0.422), Vector3(0.98, 0.215, 0.028), m_chrome, 0.006)
	_box(well, Vector3(0.0, 0.308, 0.432), Vector3(0.92, 0.180, 0.016), m_well, 0.002)
	_box(chrome, Vector3(0.0, 0.410, 0.442), Vector3(0.99, 0.014, 0.032), m_chrome, 0.003)
	for i: int in range(6):
		var rx: float = lerpf(-0.36, 0.36, float(i) / 5.0)
		_box(hopper, Vector3(rx, 0.302, 0.440), Vector3(0.010, 0.155, 0.009), m_chrome, 0.002)
	_box(hopper, Vector3(0.0, 0.376, 0.458), Vector3(0.28, 0.044, 0.052), m_chrome, 0.006)

	var floor_slab: MeshInstance3D = _box(hopper, Vector3(0.0, 0.195, 0.495), Vector3(0.98, 0.028, 0.165), m_chrome, 0.006)
	floor_slab.rotation.x = 0.10
	var rubber_mat: MeshInstance3D = _box(hopper, Vector3(0.0, 0.212, 0.494), Vector3(0.89, 0.007, 0.125), m_rubber, 0.002)
	rubber_mat.rotation.x = 0.10
	for ri: int in range(6):
		var rz: float = 0.448 + float(ri) * 0.018
		_box(well, Vector3(0.0, 0.216 - float(ri) * 0.0018, rz), Vector3(0.86, 0.003, 0.005), m_well, 0.0)

	var front_lip: MeshInstance3D = _box(hopper, Vector3(0.0, 0.234, 0.562), Vector3(0.99, 0.072, 0.026), m_chrome, 0.007)
	front_lip.rotation.x = -0.22
	_box(brass, Vector3(0.0, 0.268, 0.556), Vector3(0.985, 0.010, 0.028), m_brass, 0.003)
	_box(chrome, Vector3(0.0, 0.208, 0.576), Vector3(0.965, 0.011, 0.008), m_chrome, 0.002)

	for sx: int in [-1, 1]:
		var sxf: float = float(sx)
		_box(hopper, Vector3(sxf * 0.486, 0.285, 0.498), Vector3(0.032, 0.185, 0.155), m_chrome, 0.007)
		_box(chrome, Vector3(sxf * 0.486, 0.378, 0.498), Vector3(0.035, 0.010, 0.156), m_chrome, 0.003)
		_box(chrome, Vector3(sxf * 0.488, 0.264, 0.564), Vector3(0.038, 0.028, 0.032), m_chrome, 0.004)
		_screw(chrome, well, Vector3(sxf * 0.488, 0.264, 0.581), 0.0045, Vector3.BACK)


func _build_neon_rails_and_hinges(rails: Node3D, chrome: Node3D, brass: Node3D, well: Node3D) -> void:
	var m_steel: StandardMaterial3D = _mat(&"steel")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_brass: StandardMaterial3D = _mat(&"brass")
	var m_well: StandardMaterial3D = _mat(&"well")

	for sx: int in [-1, 1]:
		var rx: float = float(sx) * 0.615
		_box(rails, Vector3(rx, 1.045, 0.415), Vector3(0.054, 1.78, 0.068), m_steel, 0.011)
		_box(well, Vector3(rx, 1.045, 0.448), Vector3(0.028, 1.72, 0.012), m_well, 0.002)
		for cy: float in [0.19, 0.68, 1.11, 1.67, 1.91]:
			_box(chrome, Vector3(rx, cy, 0.454), Vector3(0.058, 0.032, 0.024), m_chrome, 0.004)
			_screw(chrome, well, Vector3(rx, cy, 0.467), 0.0052, Vector3.BACK)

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

## 使用 Godot 原生 SurfaceTool 构建 16 格无缝柱面机械滚筒（Surface 0 = 符号条带，Surface 1 = 镀铬金属轮缘）
func _build_reel_drum(index: int, center: Vector3) -> MeshInstance3D:
	var stop_count: int = SlotMachineConfig.REEL_STOP_COUNT
	var sub_per_stop: int = 3
	var total_segs: int = stop_count * sub_per_stop
	var half_w: float = REEL_WIDTH * 0.5
	var step_angle: float = TAU / float(stop_count)

	# Surface 0: 圆柱符号条带（v = (stop + 0.5) / 16 精确对应 theta = -stop * step_angle，零接缝拉伸）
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
		# 三角形 1: L0 -> R0 -> R1
		st_strip.set_normal(n0)
		st_strip.set_uv(Vector2(0.0, v0))
		st_strip.add_vertex(p_l0)
		st_strip.set_normal(n0)
		st_strip.set_uv(Vector2(1.0, v0))
		st_strip.add_vertex(p_r0)
		st_strip.set_normal(n1)
		st_strip.set_uv(Vector2(1.0, v1))
		st_strip.add_vertex(p_r1)
		# 三角形 2: L0 -> R1 -> L1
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

	# Surface 1: 左右机械金属法兰轮缘
	var st_hub: SurfaceTool = SurfaceTool.new()
	st_hub.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hub_r: float = REEL_RADIUS * 1.005
	for side: int in [-1, 1]:
		var sf: float = float(side)
		var x_in: float = sf * half_w
		var x_out: float = sf * (half_w + 0.006)
		var c_pt: Vector3 = Vector3(x_out + sf * 0.003, 0.0, 0.0)
		var cap_n: Vector3 = Vector3(sf, 0.0, 0.0)
		for s: int in range(total_segs):
			var a0: float = TAU * float(s) / float(total_segs)
			var a1: float = TAU * float(s + 1) / float(total_segs)
			var d0: Vector3 = Vector3(0.0, sin(a0), cos(a0))
			var d1: Vector3 = Vector3(0.0, sin(a1), cos(a1))
			var in0: Vector3 = Vector3(x_in, REEL_RADIUS * d0.y, REEL_RADIUS * d0.z)
			var in1: Vector3 = Vector3(x_in, REEL_RADIUS * d1.y, REEL_RADIUS * d1.z)
			var out0: Vector3 = Vector3(x_out, hub_r * 0.94 * d0.y, hub_r * 0.94 * d0.z)
			var out1: Vector3 = Vector3(x_out, hub_r * 0.94 * d1.y, hub_r * 0.94 * d1.z)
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
	_mesh(larm, Vector3.ZERO, _geo.tube(arm_pts, 0.0132), m_chrome)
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

#endregion


#region Low-Level Geometry & Batching Helpers

func _mat(key: StringName) -> StandardMaterial3D:
	return _mats.get(key) as StandardMaterial3D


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
