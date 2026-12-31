extends Node3D
class_name BlackjackCard3D

## 节点原点在牌底；发牌坐标相对父节点，偏航角以弧度表示。
const Geometry = preload("res://scripts/scene/procedural_mesh_helper.gd")
const Print = preload("res://scripts/blackjack/card_print.gd")
const SIZE: Vector2 = Vector2(0.068, 0.095)
const HALF: float = 0.0006
const HIGHLIGHTS: Dictionary = {
	"active": Color("#ffd54f"), "win": Color("#55ffba"), "blackjack": Color("#fff2ad"),
	"bust": Color("#e6294a"), "swapped": Color("#b86bff"),
}

var _pivot: Node3D
var _face: StandardMaterial3D
var _peek: MeshInstance3D
var _peek_mat: StandardMaterial3D
var _rim: StandardMaterial3D
var _rank: int = 1
var _suit: int = 0
var _up: bool = true
var _show_peek: bool = false
var _flip: Tween
var _deal: Tween
var _phase: float = 0.0


func _init() -> void:
	var geo: Geometry = Geometry.new()
	_pivot = Node3D.new()
	_pivot.name = "FlipPivot"
	_pivot.position.y = HALF
	add_child(_pivot)
	_rim = StandardMaterial3D.new()
	_rim.roughness = 0.86
	set_highlight_state("none")
	# 白色纸芯上下压合两片带圆肩的覆纸，顶层印刷面单独保留锐利 UV。
	var sheet: Mesh = geo.arcade_button_cap(SIZE, 0.003, 0.004, 0.001, 0.0)
	var core: MeshInstance3D = _layer("CardCore", sheet, _rim, 0.0)
	core.scale.z = 0.20
	for side: int in [-1, 1]:
		var skin: MeshInstance3D = _layer("FaceStock" if side > 0 else "BackStock",
			sheet, _rim, side * 0.00042)
		skin.scale.z = 0.093
	var print_mesh: Mesh = geo.rounded_disc(SIZE - Vector2.ONE * 0.00125, 0.0035, 9)
	_face = _stock()
	_layer("CardFace", print_mesh, _face, HALF)
	var back: StandardMaterial3D = _stock()
	back.albedo_texture = Print.get_card_back_texture()
	_layer("CardBack", print_mesh, back, -HALF)
	_peek_mat = StandardMaterial3D.new()
	_peek_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_peek_mat.emission_enabled = true
	_peek_mat.emission = Color.WHITE
	_peek_mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_peek = _layer("UVPeekOverlay", print_mesh, _peek_mat, -0.00078)
	_sync_peek()


func _stock() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	# 高对比印刷层不受常驻台灯过曝影响，层压纸边保留 PBR 反射。
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


func _layer(id: String, mesh: Mesh, mat: StandardMaterial3D, height: float) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.name = id
	part.mesh = mesh
	part.material_override = mat
	part.position.y = height
	part.rotation.x = -PI * 0.5
	if height < 0.0:
		part.rotate(Vector3.BACK, PI)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot.add_child(part)
	return part


func setup_card(rank: int, suit: int, face_up: bool = true) -> void:
	if _deal != null:
		_deal.kill()
	_rank = rank
	_suit = suit
	_face.albedo_texture = Print.get_card_face_texture(rank, suit)
	_show_peek = false
	set_highlight_state("none")
	set_face_up(face_up, false)


func set_face_up(face_up: bool, animate: bool = true, duration: float = 0.24) -> void:
	if _flip != null:
		_flip.kill()
	_up = face_up
	if _up:
		_show_peek = false
	_sync_peek()
	var angle: float = 0.0 if face_up else PI
	var start: float = clampf(absf(_pivot.rotation.z), 0.0, PI)
	if not animate or not is_inside_tree() or duration <= 0.0 or is_equal_approx(start, angle):
		_turn(angle)
		return
	_flip = create_tween()
	_flip.tween_method(_turn, start, angle, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _turn(angle: float) -> void:
	_pivot.rotation.z = angle
	# 抬起高度覆盖横向半宽在 Y 轴的投影，反向打断也不会切入台面。
	_pivot.position.y = HALF + 0.044 * absf(sin(angle))
	if _show_peek and not _peek.visible and angle >= PI * 0.5:
		_sync_peek()


func set_uv_peek_visible(visible_peek: bool) -> void:
	_show_peek = visible_peek and not _up
	_sync_peek()


func _sync_peek() -> void:
	var exposed: bool = _show_peek and absf(_pivot.rotation.z) >= PI * 0.5
	if exposed:
		_peek_mat.albedo_texture = Print.get_uv_peek_overlay_texture(_rank, _suit)
		_peek_mat.emission_energy_multiplier = 0.75
	_peek.visible = exposed
	_peek.position.y = -0.00078 if exposed else 0.0
	set_process(exposed)


func _process(delta: float) -> void:
	_phase = fmod(_phase + delta * 3.4, TAU)
	_peek_mat.emission_energy_multiplier = 0.75 + 0.22 * sin(_phase)


func set_highlight_state(state: String) -> void:
	var tint: Color = HIGHLIGHTS.get(state, Color("#fcfcfa"))
	_rim.albedo_color = tint
	_rim.emission_enabled = true
	_rim.emission = tint
	_rim.emission_energy_multiplier = 2.2 if state == "blackjack" else (1.15 if HIGHLIGHTS.has(state) else 0.35)


func deal_from_to(start_pos: Vector3, target_pos: Vector3, target_yaw: float,
		face_up: bool, duration: float = 0.26) -> void:
	if _deal != null:
		_deal.kill()
	set_face_up(face_up, false)
	if not is_inside_tree() or duration <= 0.0:
		_slide(1.0, start_pos, target_pos, target_yaw)
		return
	_slide(0.0, start_pos, target_pos, target_yaw)
	_deal = create_tween()
	_deal.tween_method(_slide.bind(start_pos, target_pos, target_yaw), 0.0, 1.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _slide(t: float, start: Vector3, target: Vector3, yaw: float) -> void:
	position = start.lerp(target, t) + Vector3.UP * (0.18 * t * (1.0 - t))
	rotation.y = yaw - 0.16 * (1.0 - t)
