extends RefCounted

## 灯管用房间的亮芯色，周围光晕保留项目的饱和色。功能指示灯另用状态色。
static func core_color(hue: Color, side: int) -> Color:
	return hue.lightened(0.12 if side < 0 else 0.14)


static func hue(mode_id: String, side: int) -> Color:
	var cfg: GameModeConfig = GameModeRegistry.get_mode(mode_id)
	return cfg.neon_left_color if side < 0 else cfg.neon_right_color


static func tube(mode_id: String, side: int, energy: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color("090811")
	mat.emission_enabled = true
	mat.emission = core_color(hue(mode_id, side), side)
	mat.emission_energy_multiplier = energy
	return mat


static func pull_tab_rail(side: int) -> StandardMaterial3D:
	return tube(GameModeRegistry.MODE_PULL_TAB, side, 1.24 if side < 0 else 1.18)
