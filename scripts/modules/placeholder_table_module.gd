extends StationModuleBase
class_name PlaceholderTableModule

## 通用左槽桌面占位/预览玩法模块：保留常驻胡桃木桌体、台灯与回收碗不动，仅在绿绒桌垫上方挂载对应项目的模块化桌面铭牌与边界框。

const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")

var _geo: Geometry = Geometry.new()
var _built: bool = false
var _title_label: Label3D
var _hint_label: Label3D


func _ready() -> void:
	_build_visuals()


func configure_mode(config: GameModeConfig) -> void:
	super.configure_mode(config)
	if _built:
		_refresh_labels()


func _on_mode_activated() -> void:
	GameState.update_table_state({
		"has_active": false,
		"theme_id": "",
		"title": mode_config.display_name if mode_config != null else mode_id,
		"price": 0,
		"total_payout": 0,
		"ticket_flying": false,
		"ready_to_settle": false,
		"big_win_pause": false,
		"has_available_strip": false,
		"auto_tear": false,
		"unopened_count": 0,
	})


func _build_visuals() -> void:
	if _built:
		return
	_built = true

	var accent_l: Color = mode_config.neon_left_color if mode_config != null else Color("ff8a2b")
	var accent_r: Color = mode_config.neon_right_color if mode_config != null else Color("ffd23f")

	var brass_mat: StandardMaterial3D = StandardMaterial3D.new()
	brass_mat.albedo_color = Color("d89950")
	brass_mat.metallic = 0.62
	brass_mat.roughness = 0.30

	var mat_overlay: StandardMaterial3D = StandardMaterial3D.new()
	mat_overlay.albedo_color = accent_l.darkened(0.72)
	mat_overlay.roughness = 0.92

	var neon_mat: StandardMaterial3D = StandardMaterial3D.new()
	neon_mat.albedo_color = accent_r
	neon_mat.emission_enabled = true
	neon_mat.emission = accent_r
	neon_mat.emission_energy_multiplier = 1.15

	# 桌面模块薄型垫板（紧贴 y = 0.002，完全不遮挡外侧黄铜回收碗与台灯）
	_add_box(Vector3(0.0, 0.0018, 0.025), Vector3(0.84, 0.0032, 0.50), mat_overlay, 0.001)
	for side: int in [-1, 1]:
		_add_box(Vector3(0.0, 0.0036, 0.025 + side * 0.252), Vector3(0.848, 0.0032, 0.008), neon_mat, 0.001)
		_add_box(Vector3(side * 0.422, 0.0036, 0.025), Vector3(0.008, 0.0032, 0.512), brass_mat, 0.001)

	var font: SystemFont = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "Segoe UI", "Arial"])
	font.font_weight = 800

	_title_label = Label3D.new()
	_title_label.name = "TableModeTitle"
	_title_label.font = font
	_title_label.font_size = 56
	_title_label.pixel_size = 0.00086
	_title_label.position = Vector3(0.0, 0.006, -0.02)
	_title_label.rotation.x = -PI * 0.5
	_title_label.modulate = accent_r.lerp(Color.WHITE, 0.32)
	_title_label.outline_size = 10
	_title_label.outline_modulate = Color("#120d16")
	add_child(_title_label)

	_hint_label = Label3D.new()
	_hint_label.name = "TableModeHint"
	_hint_label.font = font
	_hint_label.font_size = 38
	_hint_label.pixel_size = 0.00056
	_hint_label.position = Vector3(0.0, 0.006, 0.08)
	_hint_label.rotation.x = -PI * 0.5
	_hint_label.modulate = Color("#eae2f8")
	_hint_label.outline_size = 8
	_hint_label.outline_modulate = Color("#120d16")
	add_child(_hint_label)

	_refresh_labels()


func _refresh_labels() -> void:
	if _title_label == null:
		return
	var title: String = mode_config.display_name if mode_config != null else mode_id
	var tier: String = mode_config.stake_tier_label if mode_config != null else ""
	_title_label.text = "%s · %s" % [title, tier] if not tier.is_empty() else title
	_hint_label.text = "左槽桌面玩法模块已就绪 · 原胡桃木桌与回收碗常驻"


func _add_box(pos: Vector3, size: Vector3, mat: StandardMaterial3D, bevel: float = 0.002) -> MeshInstance3D:
	var m: MeshInstance3D = MeshInstance3D.new()
	m.position = pos
	m.mesh = _geo.box(size, bevel)
	m.material_override = mat
	add_child(m)
	return m
