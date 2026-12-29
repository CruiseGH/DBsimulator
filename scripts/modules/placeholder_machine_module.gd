extends StationModuleBase
class_name PlaceholderMachineModule

## 通用中槽占位/预览机台模块：用于新解锁的后续博彩项目（如黑市筹码桌等）及自动化测试验证热切换闭环。

const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const Surfaces = preload("res://scripts/scene/procedural_textures.gd")

var _geo: Geometry = Geometry.new()
var _surfaces: Surfaces = Surfaces.new()
var _built: bool = false
var _title_label: Label3D
var _tier_label: Label3D
var _status_label: Label3D


func _ready() -> void:
	_build_visuals()


func configure_mode(config: GameModeConfig) -> void:
	super.configure_mode(config)
	if _built:
		_refresh_labels()


func _build_visuals() -> void:
	if _built:
		return
	_built = true

	var left_col: Color = mode_config.neon_left_color if mode_config != null else Color("ff8a2b")
	var right_col: Color = mode_config.neon_right_color if mode_config != null else Color("ffd23f")

	var shell_mat: StandardMaterial3D = _make_mat("24223a", 0.42, 0.28, &"powder")
	var steel_mat: StandardMaterial3D = _make_mat("464a64", 0.34, 0.50, &"brushed")
	var brass_mat: StandardMaterial3D = _make_mat("d89950", 0.30, 0.62, &"brushed")
	var ink_mat: StandardMaterial3D = _make_mat("0d0e19", 0.78, 0.05)
	var left_lit: StandardMaterial3D = _make_lit(left_col, 1.45)
	var right_lit: StandardMaterial3D = _make_lit(right_col, 1.45)

	# 机台主箱体（原生包络 1.44 × 1.9675 × 0.808，含四只贴地调平脚，通过 cabinet_bounds() 自动对齐统一机位基准）
	_box(Vector3(0.0, 1.02, 0.0), Vector3(1.40, 1.82, 0.68), shell_mat, 0.036)
	_box(Vector3(0.0, 0.09, 0.0), Vector3(1.36, 0.09, 0.66), ink_mat, 0.014)
	_box(Vector3(0.0, 1.94, 0.0), Vector3(1.44, 0.055, 0.72), steel_mat, 0.014)
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			var fx: float = float(sx) * 0.56
			var fz: float = float(sz) * 0.25
			_box(Vector3(fx, 0.0225, fz), Vector3(0.11, 0.045, 0.11), ink_mat, 0.008)

	# 正面深腔显示幕墙与左右霓虹导轨
	_box(Vector3(0.0, 1.16, 0.35), Vector3(1.24, 1.24, 0.04), ink_mat, 0.012)
	_box(Vector3(0.0, 1.78, 0.38), Vector3(1.32, 0.24, 0.08), steel_mat, 0.012)
	_box(Vector3(0.0, 1.78, 0.424), Vector3(1.24, 0.17, 0.014), ink_mat, 0.004)
	_box(Vector3(0.0, 1.66, 0.426), Vector3(1.24, 0.010, 0.014), left_lit, 0.002)
	_box(Vector3(0.0, 0.48, 0.38), Vector3(1.28, 0.18, 0.12), steel_mat, 0.012)
	_box(Vector3(0.0, 0.56, 0.44), Vector3(1.22, 0.010, 0.016), brass_mat, 0.002)

	for side: int in [-1, 1]:
		var rail_mat: StandardMaterial3D = left_lit if side < 0 else right_lit
		_box(Vector3(side * 0.68, 1.04, 0.36), Vector3(0.055, 1.72, 0.075), steel_mat, 0.012)
		_box(Vector3(side * 0.68, 1.04, 0.402), Vector3(0.018, 1.60, 0.014), rail_mat, 0.003)

	var font: SystemFont = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Segoe UI", "Arial"])
	font.font_weight = 800

	_title_label = Label3D.new()
	_title_label.name = "ModeTitleLabel"
	_title_label.font = font
	_title_label.font_size = 72
	_title_label.pixel_size = 0.00145
	_title_label.position = Vector3(0.0, 1.78, 0.435)
	_title_label.modulate = right_col.lerp(Color.WHITE, 0.35)
	_title_label.outline_size = 10
	_title_label.outline_modulate = Color("#0c0914")
	add_child(_title_label)

	_tier_label = Label3D.new()
	_tier_label.name = "ModeTierLabel"
	_tier_label.font = font
	_tier_label.font_size = 64
	_tier_label.pixel_size = 0.00125
	_tier_label.position = Vector3(0.0, 1.28, 0.376)
	_tier_label.modulate = left_col.lerp(Color.WHITE, 0.45)
	_tier_label.outline_size = 10
	_tier_label.outline_modulate = Color("#0a0812")
	add_child(_tier_label)

	_status_label = Label3D.new()
	_status_label.name = "ModeStatusLabel"
	_status_label.font = font
	_status_label.font_size = 44
	_status_label.pixel_size = 0.00086
	_status_label.position = Vector3(0.0, 1.06, 0.376)
	_status_label.modulate = Color("#e8e2f5")
	_status_label.outline_size = 8
	_status_label.outline_modulate = Color("#0a0812")
	add_child(_status_label)

	_refresh_labels()


func _refresh_labels() -> void:
	if _title_label == null:
		return
	var title: String = mode_config.display_name if mode_config != null else mode_id
	var tier: String = mode_config.stake_tier_label if mode_config != null else ""
	_title_label.text = title
	_tier_label.text = tier if not tier.is_empty() else "MODULAR BAY"
	_status_label.text = "中槽机台模块已挂载 · 按 [Tab] 随时切回撕撕乐"


func _make_mat(hex: String, roughness: float, metallic: float, grain: StringName = &"") -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.roughness = roughness
	mat.metallic = metallic
	if grain != &"":
		_surfaces.apply(mat, grain, 0.11)
	return mat


func _make_lit(col: Color, energy: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.25
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = energy
	return mat


func _box(pos: Vector3, size: Vector3, mat: StandardMaterial3D, bevel: float = 0.006) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.position = pos
	part.mesh = _geo.box(size, bevel)
	part.material_override = mat
	add_child(part)
	return part


func cabinet_bounds() -> AABB:
	return AABB(Vector3(-0.72, 0.0, -0.36), Vector3(1.44, 1.9675, 0.808))
