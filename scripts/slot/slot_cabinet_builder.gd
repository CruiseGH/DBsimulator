extends RefCounted
class_name SlotCabinetBuilder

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
		"reel_drums": drums,
		"lever_pivot": lever_refs["pivot"],
		"lever_knob": lever_refs["knob"],
		"candle_root": candle_refs["root"],
		"candle_amber": candle_refs["amber"],
		"candle_crimson": candle_refs["crimson"],
	}


#region Cabinet Structural Builders

func _build_shell_and_crown(shell: Node3D, chrome: Node3D, brass: Node3D, well: Node3D) -> void:
	var m_shell: StandardMaterial3D = _mat(&"shell")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_brass: StandardMaterial3D = _mat(&"brass")
	var m_well: StandardMaterial3D = _mat(&"well")
	var m_rubber: StandardMaterial3D = _mat(&"rubber")
	var m_steel: StandardMaterial3D = _mat(&"steel")

	# 主装甲箱体（宽 1.22m，深 0.76m，深蓝工业粉末涂层）
	_box(shell, Vector3(0.0, 1.01, -0.05), Vector3(1.22, 1.82, 0.76), m_shell, 0.026)
	# 下半前墙板与滚轮窗四周护颊
	_box(shell, Vector3(0.0, 0.54, 0.385), Vector3(1.18, 0.96, 0.085), m_shell, 0.010)
	for sx: int in [-1, 1]:
		_box(shell, Vector3(float(sx) * 0.545, 1.388, 0.385), Vector3(0.11, 0.58, 0.095), m_shell, 0.010)
	_box(shell, Vector3(0.0, 1.662, 0.385), Vector3(1.18, 0.040, 0.095), m_shell, 0.008)
	_box(shell, Vector3(0.0, 1.110, 0.385), Vector3(1.18, 0.036, 0.095), m_shell, 0.008)

	# 底部阶梯重工底座 + 暗缝压槽 + 四角工业护柱 + 四只调平地脚
	_box(shell, Vector3(0.0, 0.095, 0.01), Vector3(1.25, 0.110, 0.85), m_shell, 0.014)
	_box(well, Vector3(0.0, 0.151, 0.02), Vector3(1.23, 0.006, 0.84), m_well, 0.001)
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			var fx: float = float(sx) * 0.505
			var fz: float = 0.01 + float(sz) * 0.325
			_rod(shell, Vector3(fx, 0.0, fz), Vector3(fx, 0.032, fz), 0.052, m_well)
			_rod(chrome, Vector3(fx, 0.028, fz), Vector3(fx, 0.052, fz), 0.032, m_chrome)
			_box(shell, Vector3(float(sx) * 0.602, 1.015, 0.01 + float(sz) * 0.375), Vector3(0.054, 1.83, 0.072), m_shell, 0.011)

	# 紧凑阶梯复古冠顶（每层间设深黑内缩暗缝，区分烤漆机顶、拉丝黄铜檐线与缎面镀铬顶帽）
	_box(well, Vector3(0.0, 1.970, 0.06), Vector3(1.21, 0.008, 0.75), m_well, 0.001)
	_box(shell, Vector3(0.0, 1.986, 0.06), Vector3(1.20, 0.028, 0.74), m_shell, 0.007)
	_box(well, Vector3(0.0, 2.001, 0.12), Vector3(1.01, 0.005, 0.58), m_well, 0.001)
	_box(brass, Vector3(0.0, 2.013, 0.13), Vector3(0.98, 0.020, 0.56), m_brass, 0.006)
	_box(well, Vector3(0.0, 2.023, 0.18), Vector3(0.66, 0.004, 0.40), m_well, 0.001)
	_box(chrome, Vector3(0.0, 2.028, 0.18), Vector3(0.64, 0.010, 0.38), m_chrome, 0.004)
	# 冠顶正面精致金属装饰压条与沉头角铆钉
	_box(m_steel_parent(shell), Vector3(0.0, 1.986, 0.432), Vector3(1.16, 0.016, 0.012), m_steel, 0.003)

	# 整圈一体缎面铸铬前门框 + 深黑氯丁橡胶防尘密封胶条
	_frame(chrome, Vector3(0.0, 1.040, 0.432), Vector2(1.196, 1.778), Vector2(1.158, 1.744), 0.024, 0.005, m_chrome)
	_frame(shell, Vector3(0.0, 1.040, 0.418), Vector2(1.204, 1.786), Vector2(1.178, 1.760), 0.012, 0.002, m_rubber)

	# 底部拉丝黄铜踢脚饰条、暗缝与缎面金属护条
	_box(brass, Vector3(0.0, 0.056, 0.443), Vector3(1.22, 0.013, 0.024), m_brass, 0.0025)
	_box(well, Vector3(0.0, 0.143, 0.440), Vector3(1.21, 0.005, 0.022), m_well, 0.001)
	_box(chrome, Vector3(0.0, 0.151, 0.443), Vector3(1.22, 0.011, 0.028), m_chrome, 0.003)


func m_steel_parent(n: Node3D) -> Node3D:
	return n


func _build_door_and_sides(panels: Node3D, chrome: Node3D, brass: Node3D, well: Node3D) -> void:
	var m_panel: StandardMaterial3D = _mat(&"panel")
	var m_steel: StandardMaterial3D = _mat(&"steel")
	var m_bezel: StandardMaterial3D = _mat(&"bezel")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_brass: StandardMaterial3D = _mat(&"brass")
	var m_well: StandardMaterial3D = _mat(&"well")

	# 左右侧深蓝金属烤漆检修门板 + 深黑门缝凹槽 + 枪灰镶边百叶散热窗 + 节制铆钉与铭牌
	for sx: int in [-1, 1]:
		var sxf: float = float(sx)
		# 门周暗缝凹槽框（清楚区分箱体粉末涂层与烤漆检修侧门）
		_box(well, Vector3(sxf * 0.611, 1.00, -0.02), Vector3(0.008, 1.484, 0.584), m_well, 0.002)
		_box(panels, Vector3(sxf * 0.616, 1.00, -0.02), Vector3(0.014, 1.46, 0.56), m_panel, 0.004)
		# 上下检修门板装饰压条与节制铆钉
		for trim_y: float in [1.70, 0.30]:
			_box(brass, Vector3(sxf * 0.623, trim_y, -0.02), Vector3(0.005, 0.012, 0.52), m_brass, 0.0015)
		for ry_riv: float in [1.66, 1.24, 0.72, 0.34]:
			for rz_riv: float in [-0.26, 0.22]:
				_screw(chrome, well, Vector3(sxf * 0.6235, ry_riv, rz_riv), 0.0038, Vector3(sxf, 0.0, 0.0))
		# 嵌入式百叶散热格栅（带深枪灰金属外框与清晰倒角百叶）
		for ly_center: float in [1.46, 0.46]:
			_box(panels, Vector3(sxf * 0.621, ly_center, -0.05), Vector3(0.012, 0.268, 0.368), m_bezel, 0.003)
			_box(well, Vector3(sxf * 0.624, ly_center, -0.05), Vector3(0.009, 0.242, 0.342), m_well, 0.002)
			for i: int in range(6):
				var sy: float = ly_center - 0.092 + float(i) * 0.037
				var slat: MeshInstance3D = _box(panels, Vector3(sxf * 0.627, sy, -0.05), Vector3(0.015, 0.012, 0.315), m_steel, 0.002)
				slat.rotation.z = sxf * 0.45
		# 中央金属铭牌框（拉丝黄铜外线 + 深枪灰内嵌牌）
		_box(brass, Vector3(sxf * 0.6235, 0.96, -0.06), Vector3(0.006, 0.128, 0.228), m_brass, 0.002)
		_box(chrome, Vector3(sxf * 0.6255, 0.96, -0.06), Vector3(0.005, 0.116, 0.214), m_chrome, 0.0015)
		_box(well, Vector3(sxf * 0.6278, 0.96, -0.06), Vector3(0.003, 0.100, 0.196), m_well, 0.001)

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

	# 前腹板深蓝烤漆底板 + 底部踢脚百叶散热窗（含深枪灰嵌框）
	_box(panels, Vector3(0.0, 0.550, 0.425), Vector3(1.14, 0.250, 0.020), m_panel, 0.005)
	_box(panels, Vector3(0.0, 0.098, 0.435), Vector3(0.83, 0.080, 0.012), m_bezel, 0.0025)
	_box(well, Vector3(0.0, 0.098, 0.439), Vector3(0.80, 0.064, 0.012), m_well, 0.002)
	for i: int in range(3):
		var k_slat: MeshInstance3D = _box(panels, Vector3(0.0, 0.076 + float(i) * 0.021, 0.445), Vector3(0.76, 0.008, 0.014), m_steel, 0.001)
		k_slat.rotation.x = 0.48


func _build_marquee_housing(mq: Node3D, chrome: Node3D, brass: Node3D, well: Node3D) -> void:
	var m_steel: StandardMaterial3D = _mat(&"steel")
	var m_panel: StandardMaterial3D = _mat(&"panel")
	var m_bezel: StandardMaterial3D = _mat(&"bezel")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_brass: StandardMaterial3D = _mat(&"brass")
	var m_brass_bezel: StandardMaterial3D = _mat_fallback(&"brass_bezel", &"brass")
	var m_liner: StandardMaterial3D = _mat_fallback(&"liner", &"well")
	var m_well: StandardMaterial3D = _mat(&"well")

	# 斜切倒角深蓝金属遮光檐口 + 拉丝黄铜前唇压条 + 下沿暗缝
	_mesh(mq, Vector3(0.0, 1.958, 0.442), _geo.visor(1.30, 0.034, 0.195, 0.014, 0.014), m_panel)
	_box(chrome, Vector3(0.0, 1.933, 0.535), Vector3(1.26, 0.007, 0.011), m_chrome, 0.002)
	_box(brass, Vector3(0.0, 1.925, 0.518), Vector3(1.22, 0.008, 0.018), m_brass, 0.002)
	_box(well, Vector3(0.0, 1.938, 0.448), Vector3(1.20, 0.006, 0.040), m_well, 0.001)

	# 空心深腔灯箱外壳（深蓝烤漆主框 + 外暗缝 + 多级倒角拉丝黄铜内框 + 深色内衬暗框）
	_box(mq, Vector3(0.0, MARQUEE_Y, 0.375), Vector3(1.20, 0.246, 0.080), m_panel, 0.010)
	_frame(mq, Vector3(0.0, MARQUEE_Y, 0.445), Vector2(1.21, 0.250), Vector2(1.11, 0.188), 0.062, 0.006, m_steel)
	_box(well, Vector3(0.0, MARQUEE_Y, 0.422), Vector3(1.12, 0.192, 0.014), m_well, 0.002)
	# 阶梯倒角灯箱镀铬外框 + 拉丝黄铜内斜框 + 深黑内衬防漏光收口
	_frame(chrome, Vector3(0.0, MARQUEE_Y, 0.464), Vector2(1.174, 0.228), Vector2(1.112, 0.186), 0.022, 0.004, m_bezel)
	var mq_brass_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.018, 0.000),
		Vector2(0.014, 0.011),
		Vector2(0.005, 0.012),
		Vector2(0.001, 0.007),
	])
	_mesh(brass, Vector3(0.0, MARQUEE_Y, 0.453), _geo.stepped_bezel_frame(Vector2(1.098, 0.176), mq_brass_prof), m_brass_bezel)
	var mq_liner_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.002, 0.007),
		Vector2(0.000, 0.005),
		Vector2(0.000, -0.012),
	])
	_mesh(well, Vector3(0.0, MARQUEE_Y, 0.453), _geo.stepped_bezel_frame(Vector2(1.096, 0.174), mq_liner_prof), m_liner)
	# 灯箱下沿洗墙灯槽深色防眩遮檐（避免强黄光条直接直射下方滚轮金框产生过曝反光）
	_box(mq, Vector3(0.0, 1.685, 0.464), Vector3(1.14, 0.007, 0.024), m_bezel, 0.0015)

	# 四角黄铜 L 型护片 + 镀铬角块 + 沉头十字螺丝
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
	var m_liner: StandardMaterial3D = _mat_fallback(&"liner", &"well")
	var m_panel: StandardMaterial3D = _mat(&"panel")
	var m_bezel: StandardMaterial3D = _mat(&"bezel")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_brass: StandardMaterial3D = _mat(&"brass")
	var m_brass_bezel: StandardMaterial3D = _mat_fallback(&"brass_bezel", &"brass")
	var m_rubber: StandardMaterial3D = _mat(&"rubber")

	# 1) 深邃消光滚轮内腔与上下卷入暗槽（所有腔壁严格止于 z <= 0.434，绝不穿出主视窗金框！）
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

	# 2) 深蓝金属烤漆滚轮面板护板 + 外圈深黑接缝暗槽 + 枪灰精密外框（内孔紧贴金框之下，零接缝缺口）
	_frame(well, Vector3(0.0, REEL_CENTER_Y, 0.436), Vector2(1.044, 0.548), Vector2(REEL_OPEN_W + 0.068, REEL_OPEN_H + 0.068), 0.018, 0.002, m_well)
	_frame(chrome, Vector3(0.0, REEL_CENTER_Y, 0.439), Vector2(1.032, 0.538), Vector2(REEL_OPEN_W + 0.072, REEL_OPEN_H + 0.072), 0.016, 0.003, m_bezel)
	_frame(well, Vector3(0.0, REEL_CENTER_Y, 0.440), Vector2(1.018, 0.526), Vector2(REEL_OPEN_W + 0.074, REEL_OPEN_H + 0.074), 0.016, 0.002, m_panel)
	# 上下收口拉丝黄铜压线与精致暗缝（严格位于面板外缘 y = ±0.273，不切入螺钉或灯柱）
	_box(well, Vector3(0.0, REEL_CENTER_Y + 0.270, 0.442), Vector3(1.038, 0.004, 0.014), m_well, 0.001)
	_box(well, Vector3(0.0, REEL_CENTER_Y - 0.270, 0.442), Vector3(1.038, 0.004, 0.014), m_well, 0.001)
	_box(brass, Vector3(0.0, REEL_CENTER_Y + 0.276, 0.448), Vector3(1.042, 0.010, 0.032), m_brass_bezel, 0.0025)
	_box(brass, Vector3(0.0, REEL_CENTER_Y - 0.276, 0.448), Vector3(1.042, 0.010, 0.032), m_brass_bezel, 0.0025)

	# 3) 多级真实倒角拉丝黄铜主视窗外框 + 外暗缝 + 深色内衬暗腔（正面宽平拉丝冠面 + 紧凑 45° 双级倒角，四边受光完全均匀不过曝）
	var aperture: Vector2 = Vector2(REEL_OPEN_W, REEL_OPEN_H)
	var bezel_z: float = 0.441
	# 3a) 外圈 4.5mm 装配暗缝（shadow reveal，清晰分离深蓝面板与黄铜框）
	var outer_reveal_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.0545, 0.000),
		Vector2(0.0545, 0.0065),
		Vector2(0.0480, 0.0065),
		Vector2(0.0480, 0.000),
	])
	_mesh(well, Vector3(0.0, REEL_CENTER_Y, bezel_z), _geo.stepped_bezel_frame(aperture, outer_reveal_prof), m_well)

	# 3b) 多级建筑感拉丝黄铜主框：紧凑外斜倒角 -> 阶梯平肩 -> 宽阔正向拉丝主冠面（法线纯 +Z，四边亮度完全均匀！）-> 柔和内倒角
	var brass_bezel_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.0490, 0.0010),
		Vector2(0.0455, 0.0110),
		Vector2(0.0390, 0.0110),
		Vector2(0.0360, 0.0175),
		Vector2(0.0145, 0.0175),
		Vector2(0.0095, 0.0135),
	])
	_mesh(brass, Vector3(0.0, REEL_CENTER_Y, bezel_z), _geo.stepped_bezel_frame(aperture, brass_bezel_prof), m_brass_bezel)

	# 3c) 深邃哑光暗枪灰内衬框（dark inner liner，衔接黄铜内沿与深腔玻璃/滚筒，彻底杜绝内沿白边）
	var inner_liner_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.0098, 0.0137),
		Vector2(0.0045, 0.0122),
		Vector2(0.0005, 0.0104),
		Vector2(0.0000, 0.0086),
		Vector2(0.0000, -0.0280),
	])
	_mesh(well, Vector3(0.0, REEL_CENTER_Y, bezel_z), _geo.stepped_bezel_frame(aperture, inner_liner_prof), m_liner)
	# 玻璃周圈极细哑光密封胶垫
	var gasket_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.0022, 0.0108),
		Vector2(0.0002, 0.0108),
		Vector2(0.0002, 0.0080),
	])
	_mesh(well, Vector3(0.0, REEL_CENTER_Y, bezel_z), _geo.stepped_bezel_frame(aperture, gasket_prof), m_rubber)

	# 4) 两根贴合圆柱曲面的深枪灰微倒角竖向分列隔板（克制嵌细暗金脊线，无刺眼白线、无底部漏点）
	var div_theta_lim: float = deg_to_rad(41.5)
	var div_body_mesh: Mesh = _geo.curved_divider_rail(REEL_RADIUS - 0.006, REEL_RADIUS + 0.0095, 0.0175, 0.0095, -div_theta_lim, div_theta_lim, 26)
	var div_inlay_mesh: Mesh = _geo.curved_divider_rail(REEL_RADIUS + 0.0086, REEL_RADIUS + 0.0102, 0.0024, 0.0014, -div_theta_lim + 0.04, div_theta_lim - 0.04, 24)
	for div_x: float in [-0.118, 0.118]:
		_mesh(well, Vector3(div_x, REEL_CENTER_Y, REEL_Z), div_body_mesh, m_liner)
		_mesh(brass, Vector3(div_x, REEL_CENTER_Y, REEL_Z), div_inlay_mesh, m_brass_bezel)
		for sy: int in [-1, 1]:
			_box(well, Vector3(div_x, REEL_CENTER_Y + float(sy) * 0.203, 0.436), Vector3(0.022, 0.012, 0.026), m_liner, 0.0015)

	# 5) 左右内衬壁极克制的中心中奖基线微铜指针与上下行微刻度（不横切滚轮曲面，辅助目视对齐）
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
			_screw(chrome, well, sc_pos, 0.0044, Vector3.BACK)

	# 6) 左右集成式嵌入式线号灯柱（暗槽底座 + 倒角金属灯盒外框 + 5 枚独立深嵌铜环灯窗）
	for side_x: float in [-PAYLINE_COL_X, PAYLINE_COL_X]:
		# 整列嵌入式暗槽与机加工深枪灰灯盒底板
		_box(well, Vector3(side_x, REEL_CENTER_Y, 0.445), Vector3(0.068, 0.464, 0.010), m_well, 0.002)
		_box(well, Vector3(side_x, REEL_CENTER_Y, 0.449), Vector3(0.062, 0.456, 0.009), m_bezel, 0.0025)
		# 灯柱上下拉丝黄铜收口压条 + 微型沉头铆钉
		for sy_cap: float in [-0.224, 0.224]:
			_box(brass, Vector3(side_x, REEL_CENTER_Y + sy_cap, 0.454), Vector3(0.058, 0.006, 0.005), m_brass_bezel, 0.0012)
			_screw(chrome, well, Vector3(side_x, REEL_CENTER_Y + sy_cap * 0.945, 0.4545), 0.0026, Vector3.BACK)
		# 5 个独立嵌入式色标灯窗槽
		for dy: float in PAYLINE_DYS:
			var by: float = REEL_CENTER_Y + dy
			_box(well, Vector3(side_x, by, 0.4545), Vector3(0.048, 0.036, 0.006), m_well, 0.0015)
			var plaque_prof: PackedVector2Array = PackedVector2Array([
				Vector2(0.0055, 0.000),
				Vector2(0.0040, 0.0045),
				Vector2(0.0012, 0.0050),
				Vector2(0.0000, 0.0032),
				Vector2(0.0000, -0.0020),
			])
			_mesh(brass, Vector3(side_x, by, 0.4550), _geo.stepped_bezel_frame(Vector2(0.034, 0.022), plaque_prof), m_brass_bezel)
			_box(well, Vector3(side_x, by, 0.4552), Vector3(0.034, 0.022, 0.003), m_well, 0.0006)


func _build_mid_waist_housings(panel_host: Node3D, chrome: Node3D, brass: Node3D, well: Node3D) -> void:
	var m_steel: StandardMaterial3D = _mat(&"steel")
	var m_bezel: StandardMaterial3D = _mat(&"bezel")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_brass: StandardMaterial3D = _mat(&"brass")
	var m_well: StandardMaterial3D = _mat(&"well")
	var m_polymer: StandardMaterial3D = _mat(&"polymer")

	# 中腰商业仪器带上下镀铬封边横档、底板与四模块清晰分隔暗缝
	_box(chrome, Vector3(0.0, 1.114, 0.442), Vector3(1.16, 0.011, 0.034), m_chrome, 0.003)
	_box(well, Vector3(0.0, 1.106, 0.441), Vector3(1.15, 0.005, 0.018), m_well, 0.001)
	_box(chrome, Vector3(0.0, 0.890, 0.442), Vector3(1.16, 0.011, 0.034), m_chrome, 0.003)
	_box(well, Vector3(0.0, 0.898, 0.441), Vector3(1.15, 0.005, 0.018), m_well, 0.001)
	_box(panel_host, Vector3(0.0, BELT_Y, 0.432), Vector3(1.15, 0.214, 0.020), m_steel, 0.004)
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

	# B) 中央独立镀铬+黄铜框 VFD 数码仪表窗（x = -0.088，对齐兑奖台防眩光遮光罩与精密微刻度工艺）
	var vx: float = -0.088
	_frame(chrome, Vector3(vx, BELT_Y, 0.454), Vector2(0.462, 0.184), Vector2(0.428, 0.152), 0.026, 0.004, m_chrome)
	_frame(brass, Vector3(vx, BELT_Y, 0.450), Vector2(0.434, 0.158), Vector2(0.416, 0.142), 0.018, 0.002, m_brass)
	_box(well, Vector3(vx, BELT_Y, 0.443), Vector3(0.422, 0.148, 0.010), m_well, 0.001)
	_box(chrome, Vector3(vx, BELT_Y - 0.022, 0.450), Vector3(0.406, 0.0028, 0.0025), m_chrome, 0.0)
	_box(chrome, Vector3(vx - 0.072, BELT_Y + 0.026, 0.450), Vector3(0.0028, 0.068, 0.0025), m_chrome, 0.0)
	_box(chrome, Vector3(vx + 0.075, BELT_Y + 0.026, 0.450), Vector3(0.0028, 0.068, 0.0025), m_chrome, 0.0)
	# VFD 顶部微型防眩光斜檐与前缘亮铬唇线（严格位于 BELT_Y + 0.095，绝不遮挡三栏数字）
	_mesh(panel_host, Vector3(vx, BELT_Y + 0.096, 0.468), _geo.visor(0.468, 0.011, 0.036, 0.0028, 0.010), m_steel)
	_box(chrome, Vector3(vx, BELT_Y + 0.093, 0.486), Vector3(0.444, 0.0030, 0.0035), m_chrome, 0.0)
	for sx_v: float in [-0.220, 0.220]:
		for sy_v: float in [-0.080, 0.080]:
			_screw(chrome, well, Vector3(vx + sx_v, BELT_Y + sy_v, 0.467), 0.0032, Vector3.BACK)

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
	var m_steel: StandardMaterial3D = _mat(&"steel")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_brass: StandardMaterial3D = _mat(&"brass")
	var m_well: StandardMaterial3D = _mat(&"well")
	var m_polymer: StandardMaterial3D = _mat(&"polymer")
	var m_leather: StandardMaterial3D = _mat(&"leather")
	var m_stitch: StandardMaterial3D = _mat(&"stitch")

	# 58° 迎镜面精巧前倾中控台主体 + 机箱衔接暗缝 + 下支撑裙板
	var tilt: float = DECK_TILT_RAD
	_box(well, Vector3(0.0, 0.882, 0.448), Vector3(1.15, 0.010, 0.028), m_well, 0.001)
	var body: MeshInstance3D = _box(deck, DECK_CENTER, Vector3(1.16, DECK_THICKNESS, DECK_SLOPE_LEN), m_steel, 0.013)
	body.rotation.x = tilt
	_box(deck, Vector3(0.0, 0.728, 0.452), Vector3(1.13, 0.082, 0.126), m_steel, 0.010)
	_box(well, Vector3(0.0, 0.684, 0.446), Vector3(1.12, 0.008, 0.024), m_well, 0.001)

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

	# 斜面上的双区暗色阳极托板 + 暗铬倒角凹框 + 黄铜嵌线 + 中央动态微型 VFD 黄铜/暗铬双层凹框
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
		for sy_b: float in [-0.063, 0.063]:
			var bp: Vector3 = pp + up_slope * sy_b + normal * 0.0026
			var bar: MeshInstance3D = _box(brass, bp, Vector3(pw - 0.010, 0.0024, 0.0036), m_brass, 0.0005)
			bar.rotation.x = tilt
		for sx_s: float in [-pw * 0.5 + 0.011, pw * 0.5 - 0.011]:
			for sy_s: float in [-0.054, 0.054]:
				var sp: Vector3 = pp + Vector3(sx_s, 0.0, 0.0) + up_slope * sy_s + normal * 0.0026
				_screw(chrome, well, sp, 0.0032, normal)

	# 皮质手腕垫与拉丝中控斜台衔接处的金属收口压条
	var lip_p: Vector3 = face_origin - up_slope * (DECK_SLOPE_LEN * 0.5 - 0.005) + normal * 0.0025
	var lip_bar: MeshInstance3D = _box(chrome, lip_p, Vector3(1.11, 0.005, 0.009), m_chrome, 0.0015)
	lip_bar.rotation.x = tilt
	var lip_brass: MeshInstance3D = _box(brass, lip_p + up_slope * 0.0075 + normal * 0.0012, Vector3(1.10, 0.0022, 0.0032), m_brass, 0.0004)
	lip_brass.rotation.x = tilt

	# 中央动态微型 VFD 副屏：黄铜外斜框 + 暗铬内凹框 + 消光背槽（对齐 face_rot_x 零穿模）
	var crest_p: Vector3 = face_origin + Vector3(-0.072, 0.0, 0.0) + up_slope * 0.002 + normal * 0.0052
	var crest_outer: MeshInstance3D = _frame(brass, crest_p, Vector2(0.096, 0.086), Vector2(0.082, 0.072), 0.010, 0.0026, m_brass)
	crest_outer.rotation.x = face_rot_x
	var crest_inner: MeshInstance3D = _frame(deck, crest_p + normal * 0.0012, Vector2(0.084, 0.074), Vector2(0.076, 0.066), 0.008, 0.0018, m_bezel)
	crest_inner.rotation.x = face_rot_x
	var crest_well: MeshInstance3D = _box(well, crest_p - normal * 0.0014, Vector3(0.078, 0.004, 0.068), m_well, 0.001)
	crest_well.rotation.x = tilt
	for sy_r: float in [-0.048, 0.048]:
		_screw(chrome, well, face_origin + Vector3(-0.072, 0.0, 0.0) + up_slope * (0.002 + sy_r) + normal * 0.0016, 0.0026, normal)


func _build_belly_frame_and_hopper(hopper: Node3D, chrome: Node3D, brass: Node3D, well: Node3D) -> void:
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_brass: StandardMaterial3D = _mat(&"brass")
	var m_brass_bezel: StandardMaterial3D = _mat_fallback(&"brass_bezel", &"brass")
	var m_bezel: StandardMaterial3D = _mat(&"bezel")
	var m_liner: StandardMaterial3D = _mat_fallback(&"liner", &"well")
	var m_well: StandardMaterial3D = _mat(&"well")
	var m_rubber: StandardMaterial3D = _mat(&"rubber")

	# 全宽复古背光腹板双层阶梯画框（外暗缝 + 枪灰外框 + 拉丝黄铜斜框 + 深色内衬）+ 四角十字螺丝
	_frame(well, Vector3(0.0, 0.556, 0.435), Vector2(1.072, 0.240), Vector2(1.052, 0.220), 0.016, 0.002, m_well)
	_frame(chrome, Vector3(0.0, 0.556, 0.438), Vector2(1.060, 0.228), Vector2(0.972, 0.176), 0.026, 0.005, m_bezel)
	var belly_brass_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.018, 0.000),
		Vector2(0.014, 0.011),
		Vector2(0.005, 0.012),
		Vector2(0.001, 0.007),
	])
	_mesh(brass, Vector3(0.0, 0.556, 0.440), _geo.stepped_bezel_frame(Vector2(0.960, 0.168), belly_brass_prof), m_brass_bezel)
	var belly_liner_prof: PackedVector2Array = PackedVector2Array([
		Vector2(0.002, 0.007),
		Vector2(0.000, 0.005),
		Vector2(0.000, -0.012),
	])
	_mesh(well, Vector3(0.0, 0.556, 0.440), _geo.stepped_bezel_frame(Vector2(0.958, 0.166), belly_liner_prof), m_liner)
	_box(well, Vector3(0.0, 0.556, 0.428), Vector3(0.968, 0.174, 0.008), m_well, 0.001)
	for sx: int in [-1, 1]:
		for sy: int in [-1, 1]:
			_screw(chrome, well, Vector3(float(sx) * 0.510, 0.556 + float(sy) * 0.096, 0.452), 0.0045, Vector3.BACK)

	# 精雕出币斗（外圈深暗缝 + 暗枪灰内壁 + 缎面不锈钢导流肋与防撞唇 + 拉丝黄铜顶沿）
	_box(well, Vector3(0.0, 0.305, 0.418), Vector3(1.01, 0.228, 0.018), m_well, 0.003)
	_box(hopper, Vector3(0.0, 0.305, 0.422), Vector3(0.98, 0.215, 0.028), m_bezel, 0.006)
	_box(well, Vector3(0.0, 0.308, 0.432), Vector3(0.92, 0.182, 0.016), m_well, 0.002)
	_box(chrome, Vector3(0.0, 0.410, 0.442), Vector3(0.99, 0.014, 0.032), m_chrome, 0.003)
	for i: int in range(6):
		var rx: float = lerpf(-0.36, 0.36, float(i) / 5.0)
		_box(hopper, Vector3(rx, 0.302, 0.440), Vector3(0.010, 0.155, 0.009), m_chrome, 0.002)
	_box(hopper, Vector3(0.0, 0.376, 0.458), Vector3(0.28, 0.044, 0.052), m_bezel, 0.006)
	_box(well, Vector3(0.0, 0.357, 0.464), Vector3(0.24, 0.018, 0.038), m_well, 0.002)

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
		_box(well, Vector3(rx - float(sx) * 0.026, 1.045, 0.415), Vector3(0.008, 1.79, 0.072), m_well, 0.001)
		_box(rails, Vector3(rx, 1.045, 0.415), Vector3(0.054, 1.78, 0.068), m_steel, 0.011)
		_box(well, Vector3(rx, 1.045, 0.448), Vector3(0.028, 1.72, 0.012), m_well, 0.002)
		for cy: float in [0.19, 0.68, 1.11, 1.67, 1.91]:
			_box(chrome, Vector3(rx, cy, 0.454), Vector3(0.058, 0.030, 0.024), m_chrome, 0.004)
			_box(brass, Vector3(rx, cy + 0.017, 0.453), Vector3(0.054, 0.004, 0.020), m_brass, 0.001)
			_box(brass, Vector3(rx, cy - 0.017, 0.453), Vector3(0.054, 0.004, 0.020), m_brass, 0.001)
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


## 机顶经典双色赌场警报塔灯（底座严格坐于 y = 2.033 镀铬冠顶，顶高 y = 2.142，距顶霓虹 y = 2.21 留出安全空间）
func _build_topper_candle(root: Node3D) -> Dictionary:
	var m_brass: StandardMaterial3D = _mat(&"brass")
	var m_chrome: StandardMaterial3D = _mat(&"chrome")
	var m_well: StandardMaterial3D = _mat(&"well")

	var candle: Node3D = _group(root, "TopperCandle")
	candle.position = Vector3(0.0, 2.033, 0.12)
	candle.scale.y = 0.80

	# 1) 车削拉丝黄铜喇叭底座（h = 0.022m）+ 四向镀铬锚固螺钉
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
	_mesh(candle, Vector3.ZERO, _geo.lathe(ped_profile, 32), m_brass)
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
	_mesh(candle, Vector3(0.0, 0.1055, 0.0), _geo.dome(0.0052, 0.0042, 14, 5), m_brass)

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
