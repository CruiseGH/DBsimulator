extends RefCounted

## 同类表面共用三张纹理。像素值一次性写入后在全场景共享，首次绘制前生成 mipmaps。
static var _maps: Dictionary = {}
static var _overlays: Dictionary = {}
static var _maps_ready: Dictionary = {}
static var _overlays_ready: Dictionary = {}
static var _deferred_generation: bool = false
static var _pending_startup_maps: Array[StringName] = []
static var _pending_startup_overlays: Array[Array] = []
static var _queued_startup_maps: Dictionary = {}
static var _queued_startup_overlays: Dictionary = {}

## 全局统一 SubViewport 串行烘焙队列（消除并发 glReadPixels 管线停顿）。
const BAKE_MAX_IN_FLIGHT: int = 1
const BAKE_MAX_READBACKS_PER_FRAME: int = 1
static var _bake_queue: Array[Dictionary] = []
static var _active_bakes: Array[Dictionary] = []
static var _bake_hooked: bool = false
static var _bake_delay_frames: int = 0
static var _bake_seq: int = 0
static var _ticket_cover_cache: Dictionary = {}
static var _ticket_art_gate_enabled: bool = false
static var _ticket_art_ready_themes: Dictionary = {}


static func clear_shared_cache() -> void:
	_maps.clear()
	_overlays.clear()
	_maps_ready.clear()
	_overlays_ready.clear()
	_pending_startup_maps.clear()
	_pending_startup_overlays.clear()
	_queued_startup_maps.clear()
	_queued_startup_overlays.clear()
	_ticket_cover_cache.clear()
	_ticket_art_gate_enabled = false
	_ticket_art_ready_themes.clear()


static func set_ticket_art_gate_enabled(enabled: bool) -> void:
	_ticket_art_gate_enabled = enabled
	if not enabled:
		_ticket_art_ready_themes.clear()


static func mark_ticket_art_ready(theme_id: String) -> void:
	_ticket_art_ready_themes[theme_id] = true


static func is_ticket_art_ready(theme_id: String) -> bool:
	if not _ticket_art_gate_enabled:
		return true
	return _ticket_art_ready_themes.has(theme_id)


static func cache_ticket_cover(theme_id: String, tex: Texture2D) -> void:
	if not theme_id.is_empty() and tex != null:
		_ticket_cover_cache[theme_id] = tex


static func get_cached_ticket_cover(theme_id: String) -> Texture2D:
	if _ticket_cover_cache.has(theme_id):
		return _ticket_cover_cache[theme_id] as Texture2D
	return null


static func set_deferred_generation(enabled: bool) -> void:
	_deferred_generation = enabled


static func has_pending_startup_textures() -> bool:
	return not _pending_startup_maps.is_empty() or not _pending_startup_overlays.is_empty()


static func pop_pending_startup_texture_specs() -> Dictionary:
	var maps_copy: Array[StringName] = _pending_startup_maps.duplicate()
	var overlays_copy: Array[Array] = _pending_startup_overlays.duplicate()
	_pending_startup_maps.clear()
	_pending_startup_overlays.clear()
	return {
		"maps": maps_copy,
		"overlays": overlays_copy,
	}


static func get_missing_slot_texture_specs() -> Dictionary:
	var missing_maps: Array[StringName] = []
	for kind: StringName in [
		&"slot_powder",
		&"brushed",
		&"chrome",
		&"slot_brass_fine",
		&"polymer",
		&"rubber_rib",
		&"slot_leather",
	]:
		if not _maps_ready.has(kind) and not _queued_startup_maps.has(kind):
			missing_maps.append(kind)

	var wanted_overlays: Array[Array] = [
		[&"slot_button_cap_texture_v1", Vector2i(256, 256)],
		[&"win_cell_aura", Vector2i(128, 128)],
		[&"button_under_glow", Vector2i(128, 64)],
		[&"reel_drum_depth_vignette_v1", Vector2i(256, 256)],
		[&"reel_glass_sheen_v1", Vector2i(256, 160)],
		[&"vfd_backdrop", Vector2i(512, 160)],
		[&"vfd_backdrop", Vector2i(256, 192)],
		[&"acrylic_sheen", Vector2i(256, 96), 0.11, 0.05],
		[&"acrylic_sheen", Vector2i(256, 96), 0.10, 0.06],
		[&"tito_slip_texture", Vector2i(256, 128)],
	]
	var missing_overlays: Array[Array] = []
	for key: Array in wanted_overlays:
		if not _overlays_ready.has(key) and not _queued_startup_overlays.has(key):
			missing_overlays.append(key)

	return {
		"maps": missing_maps,
		"overlays": missing_overlays,
	}


## 纯 CPU 离主线程预计算（仅生成 Image 与 mipmaps，绝不访问 RenderingServer）。
static func precompute_slot_images_cpu(specs: Dictionary) -> Dictionary:
	return precompute_images_cpu(specs)


static func precompute_images_cpu(specs: Dictionary) -> Dictionary:
	var maps_out: Array[Array] = []
	for kind_v: Variant in (specs.get("maps", []) as Array):
		var kind: StringName = kind_v as StringName
		maps_out.append([kind, _generate_images(kind)])

	var overlays_out: Array[Array] = []
	for key_v: Variant in (specs.get("overlays", []) as Array):
		var key: Array = key_v as Array
		var img: Image = _build_overlay_image_by_key(key)
		if img != null:
			img.generate_mipmaps()
			overlays_out.append([key, img])

	return {
		"maps": maps_out,
		"overlays": overlays_out,
	}


static func _build_overlay_image_by_key(key: Array) -> Image:
	if key.is_empty():
		return null
	var tag: StringName = key[0] as StringName
	match tag:
		&"slot_button_cap_texture_v1":
			return _build_slot_button_cap_image(key[1] as Vector2i)
		&"win_cell_aura":
			return _build_win_cell_aura_image(key[1] as Vector2i)
		&"button_under_glow":
			return _build_button_under_glow_image(key[1] as Vector2i)
		&"reel_drum_depth_vignette_v1":
			return _build_reel_drum_depth_vignette_image(key[1] as Vector2i)
		&"reel_glass_sheen_v1":
			return _build_reel_glass_sheen_image(key[1] as Vector2i)
		&"vfd_backdrop":
			return _build_vfd_backdrop_image(key[1] as Vector2i)
		&"acrylic_sheen":
			return _build_acrylic_sheen_image(key[1] as Vector2i, float(key[2]), float(key[3]))
		&"tito_slip_texture":
			return _build_tito_slip_image(key[1] as Vector2i)
		&"button_cap_gradient_v2":
			return _build_button_cap_gradient_image(key[1] as Vector2i)
		&"button_acrylic_lens":
			return _build_button_acrylic_lens_image(key[1] as Vector2i)
		&"chute_flap":
			return _build_chute_flap_image(key[1] as Vector2i)
		&"tray_alignment_pad":
			return _build_tray_alignment_pad_image(key[1] as Vector2i)
		&"card_fibers":
			return _build_card_fibers_image()
		&"bottle_label":
			return _build_bottle_label_image(key[1] as Color, key[2] as Color)
		&"neon_reflections":
			return _build_neon_reflections_image(key[1] as Color, key[2] as Color)
	return null


## 主线程按帧限量将预计算的 CPU Image 封装或原地更新为 ImageTexture 并写入共享缓存；全部上传完毕返回 true。
static func upload_precomputed_images(batch: Dictionary, max_items: int = -1) -> bool:
	var maps_q: Array = batch.get("maps", []) as Array
	var overlays_q: Array = batch.get("overlays", []) as Array
	var done: int = 0
	while not maps_q.is_empty() and (max_items < 0 or done < max_items):
		var entry: Array = maps_q.pop_back() as Array
		var kind: StringName = entry[0] as StringName
		var imgs: Array = entry[1] as Array
		if imgs.size() == 3:
			if _maps.has(kind):
				var existing: Array[ImageTexture] = _maps[kind]
				if existing.size() == 3:
					existing[0].set_image(imgs[0] as Image)
					existing[1].set_image(imgs[1] as Image)
					existing[2].set_image(imgs[2] as Image)
			else:
				var textures: Array[ImageTexture] = [
					ImageTexture.create_from_image(imgs[0] as Image),
					ImageTexture.create_from_image(imgs[1] as Image),
					ImageTexture.create_from_image(imgs[2] as Image),
				]
				_maps[kind] = textures
			_maps_ready[kind] = true
			_queued_startup_maps.erase(kind)
		done += 1
	while not overlays_q.is_empty() and (max_items < 0 or done < max_items):
		var entry: Array = overlays_q.pop_back() as Array
		var key: Array = entry[0] as Array
		var img: Image = entry[1] as Image
		if img != null:
			if _overlays.has(key):
				var existing_tex: ImageTexture = _overlays[key] as ImageTexture
				if existing_tex != null:
					existing_tex.set_image(img)
			else:
				_overlays[key] = ImageTexture.create_from_image(img)
			_overlays_ready[key] = true
			_queued_startup_overlays.erase(key)
		done += 1
	return maps_q.is_empty() and overlays_q.is_empty()


static func _make_placeholder_map_set(kind: StringName) -> Array[ImageTexture]:
	var albedo_col: Color = Color(0.88, 0.88, 0.88)
	var rough_val: float = 0.85
	match kind:
		&"felt":
			albedo_col = Color("263a3e")
			rough_val = 0.97
		&"walnut", &"floor":
			albedo_col = Color(0.68, 0.68, 0.68)
			rough_val = 0.81
		&"chrome":
			albedo_col = Color(0.95, 0.95, 0.95)
			rough_val = 0.28
		&"brushed", &"slot_brass_fine":
			albedo_col = Color(0.90, 0.90, 0.90)
			rough_val = 0.78
		&"brick":
			albedo_col = Color(0.90, 0.90, 0.90)
			rough_val = 0.90
		&"rubber_rib":
			albedo_col = Color(0.75, 0.75, 0.75)
			rough_val = 0.84
	var c_img: Image = Image.create(4, 4, false, Image.FORMAT_RGB8)
	c_img.fill(albedo_col)
	c_img.generate_mipmaps()
	var n_img: Image = Image.create(4, 4, false, Image.FORMAT_RGB8)
	n_img.fill(Color(0.5, 0.5, 1.0))
	n_img.generate_mipmaps()
	var r_img: Image = Image.create(4, 4, false, Image.FORMAT_L8)
	r_img.fill(Color(rough_val, rough_val, rough_val))
	r_img.generate_mipmaps()
	return [
		ImageTexture.create_from_image(c_img),
		ImageTexture.create_from_image(n_img),
		ImageTexture.create_from_image(r_img),
	]


static func _make_placeholder_overlay(key: Array, color: Color, has_alpha: bool) -> ImageTexture:
	var fmt: Image.Format = Image.FORMAT_RGBA8 if has_alpha else Image.FORMAT_RGB8
	var img: Image = Image.create(4, 4, false, fmt)
	img.fill(color)
	img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_overlays[key] = tex
	if not _queued_startup_overlays.has(key):
		_queued_startup_overlays[key] = true
		_pending_startup_overlays.append(key)
	return tex


static func enqueue_viewport_bake(
	owner: Node,
	resolution: Vector2i,
	canvas_factory: Callable,
	on_baked: Callable,
	priority: int = 1,
	generate_mips: bool = true,
	ready_check: Callable = Callable()
) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if owner == null or not is_instance_valid(owner):
		return
	_bake_seq += 1
	var job: Dictionary = {
		"seq": _bake_seq,
		"owner_id": owner.get_instance_id(),
		"size": resolution,
		"pixels": resolution.x * resolution.y,
		"canvas_factory": canvas_factory,
		"on_baked": on_baked,
		"priority": priority,
		"generate_mips": generate_mips,
		"ready_check": ready_check,
	}
	var insert_at: int = _bake_queue.size()
	for i: int in range(_bake_queue.size()):
		var existing: Dictionary = _bake_queue[i]
		if priority < int(existing["priority"]):
			insert_at = i
			break
	_bake_queue.insert(insert_at, job)
	_ensure_bake_hooked()


static func delay_bakes_for_frames(frames: int) -> void:
	_bake_delay_frames = maxi(_bake_delay_frames, frames)


static func is_bake_queue_idle() -> bool:
	return _bake_queue.is_empty() and _active_bakes.is_empty()


static func cancel_bakes_for_owner(owner: Node) -> void:
	if owner == null:
		return
	var oid: int = owner.get_instance_id()
	var qi: int = _bake_queue.size() - 1
	while qi >= 0:
		if int(_bake_queue[qi]["owner_id"]) == oid:
			_bake_queue.remove_at(qi)
		qi -= 1
	var ai: int = _active_bakes.size() - 1
	while ai >= 0:
		if int(_active_bakes[ai]["owner_id"]) == oid:
			var vp: SubViewport = _active_bakes[ai].get("vp") as SubViewport
			if is_instance_valid(vp):
				vp.queue_free()
			_active_bakes.remove_at(ai)
		ai -= 1
	if _bake_queue.is_empty() and _active_bakes.is_empty():
		_unhook_bake_loop()


static func _ensure_bake_hooked() -> void:
	if _bake_hooked:
		return
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	if not tree.process_frame.is_connected(_on_bake_process_frame):
		tree.process_frame.connect(_on_bake_process_frame)
	_bake_hooked = true


static func _unhook_bake_loop() -> void:
	if not _bake_hooked:
		return
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.process_frame.is_connected(_on_bake_process_frame):
		tree.process_frame.disconnect(_on_bake_process_frame)
	_bake_hooked = false


static func _on_bake_process_frame() -> void:
	if _bake_delay_frames > 0:
		_bake_delay_frames -= 1
		return

	# Phase 1: Strictly at most 1 SubViewport glReadPixels readback per frame.
	var readbacks_done: int = 0
	var idx: int = 0
	while idx < _active_bakes.size():
		var entry: Dictionary = _active_bakes[idx]
		var vp: SubViewport = entry.get("vp") as SubViewport
		var owner_obj: Object = instance_from_id(int(entry["owner_id"]))
		if not is_instance_valid(vp) or owner_obj == null or not is_instance_valid(owner_obj):
			if is_instance_valid(vp):
				vp.queue_free()
			_active_bakes.remove_at(idx)
			continue
		var frames: int = int(entry["frames"]) + 1
		entry["frames"] = frames
		if frames >= 2 and readbacks_done < BAKE_MAX_READBACKS_PER_FRAME:
			var vtex: ViewportTexture = vp.get_texture()
			if vtex != null:
				var img: Image = vtex.get_image()
				if img != null and not img.is_empty():
					if bool(entry["generate_mips"]):
						img.generate_mipmaps()
					var baked: ImageTexture = ImageTexture.create_from_image(img)
					var cb: Callable = entry["on_baked"] as Callable
					if cb.is_valid():
						cb.call(baked)
			vp.queue_free()
			_active_bakes.remove_at(idx)
			readbacks_done += 1
			continue
		idx += 1

	# Phase 2: Do not launch a new SubViewport on the same frame as a readback,
	# keeping draw and readback cleanly separated so frame spikes stay < 25ms.
	if readbacks_done == 0:
		while _active_bakes.size() < BAKE_MAX_IN_FLIGHT and not _bake_queue.is_empty():
			var pick_idx: int = -1
			for qi: int in range(_bake_queue.size()):
				var cand: Dictionary = _bake_queue[qi]
				var rc: Callable = cand.get("ready_check", Callable()) as Callable
				if not rc.is_valid() or bool(rc.call()):
					pick_idx = qi
					break
			if pick_idx < 0:
				break
			var next_job: Dictionary = _bake_queue[pick_idx]
			_bake_queue.remove_at(pick_idx)
			var owner_node: Node = instance_from_id(int(next_job["owner_id"])) as Node
			if owner_node == null or not is_instance_valid(owner_node) or not owner_node.is_inside_tree():
				continue
			var factory: Callable = next_job["canvas_factory"] as Callable
			if not factory.is_valid():
				continue
			var canvas: Control = factory.call() as Control
			if canvas == null:
				continue
			var res: Vector2i = next_job["size"] as Vector2i
			var vp: SubViewport = SubViewport.new()
			vp.size = res
			vp.transparent_bg = false
			vp.disable_3d = true
			vp.gui_disable_input = true
			vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			canvas.position = Vector2.ZERO
			canvas.size = Vector2(res)
			vp.add_child(canvas)
			owner_node.add_child(vp)
			_active_bakes.append({
				"vp": vp,
				"owner_id": int(next_job["owner_id"]),
				"pixels": int(next_job["pixels"]),
				"on_baked": next_job["on_baked"],
				"generate_mips": bool(next_job["generate_mips"]),
				"frames": 0,
			})

	if _bake_queue.is_empty() and _active_bakes.is_empty():
		_unhook_bake_loop()


func apply(material: StandardMaterial3D, kind: StringName, strength: float) -> void:
	if not _maps.has(kind):
		if _deferred_generation:
			_maps[kind] = _make_placeholder_map_set(kind)
			if not _queued_startup_maps.has(kind):
				_queued_startup_maps[kind] = true
				_pending_startup_maps.append(kind)
		else:
			_maps[kind] = _generate(kind)
			_maps_ready[kind] = true
	var maps: Array[ImageTexture] = _maps[kind]
	material.albedo_texture = maps[0]
	material.normal_enabled = true
	material.normal_texture = maps[1]
	material.normal_scale = strength
	material.roughness_texture = maps[2]
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	if kind == &"felt":
		# 底色与黄铜嵌线已合成到同一张图，避免在操作面上叠放几何体。
		material.albedo_color = Color.WHITE


## 天空上半球的横向灯带只供金属和玻璃反射，随房间主题换色。
func neon_reflections(left: Color, right: Color) -> ImageTexture:
	var key: Array = [&"neon_reflections", left, right]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	var tex: ImageTexture = _texture(_build_neon_reflections_image(left, right))
	_overlays[key] = tex
	_overlays_ready[key] = true
	return tex


static func _build_neon_reflections_image(left: Color, right: Color) -> Image:
	var image: Image = Image.create(256, 128, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	for i: int in range(4):
		var tint: Color = left if i % 2 == 0 else right
		for dy: int in range(-6, 7):
			var strength: float = 0.75 * exp(-0.44 * dy * dy) + 0.15 * exp(-0.09 * dy * dy)
			image.fill_rect(Rect2i(64 * i + 4, 46 + dy, 56, 1), Color(tint, strength))
	return image


func card_fibers() -> ImageTexture:
	var key: Array = [&"card_fibers", Vector2i(96, 128)]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	if _deferred_generation:
		return _make_placeholder_overlay(key, Color(0.92, 0.92, 0.92), false)
	var tex: ImageTexture = _texture(_build_card_fibers_image())
	_overlays[key] = tex
	_overlays_ready[key] = true
	return tex


static func _build_card_fibers_image() -> Image:
	var image: Image = Image.create(96, 128, false, Image.FORMAT_RGB8)
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.frequency = 0.38
	for x: int in range(image.get_width()):
		var crease: float = 0.25 * exp(-0.16 * x)
		for y: int in range(image.get_height()):
			var pulp: float = noise.get_noise_2d(x * 0.4, y) * 0.09 + noise.get_noise_2d(x, y * 2.5) * 0.08
			var value: float = 0.92 + pulp - crease
			image.set_pixel(x, y, Color(value, value, value))
	return image


## 旋转体朝 +Z 的位置在 U=0.25。用双金线、菱形印章与星芒组成环绕酒标。
func bottle_label(stock: Color, ink: Color) -> ImageTexture:
	var key: Array = [&"bottle_label", stock, ink]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	if _deferred_generation:
		return _make_placeholder_overlay(key, stock, false)
	var tex: ImageTexture = _texture(_build_bottle_label_image(stock, ink))
	_overlays[key] = tex
	_overlays_ready[key] = true
	return tex


static func _build_bottle_label_image(stock: Color, ink: Color) -> Image:
	var image: Image = Image.create(256, 64, false, Image.FORMAT_RGB8)
	var gold: Color = Color("e7b55e")
	image.fill(stock)
	for y: int in range(64):
		var dy: int = absi(y - 32)
		if dy >= 25:
			image.fill_rect(Rect2i(0, y, 256, 1), gold if dy in [26, 30, 31] else ink)
		else:
			if dy <= 5 or dy == 9:
				image.fill_rect(Rect2i(0, y, 256, 1), ink)
			var span: int = 32 - dy
			image.fill_rect(Rect2i(64 - span, y, span * 2, 1), gold)
			if dy < 22:
				image.fill_rect(Rect2i(68 - span, y, (span - 4) * 2, 1), ink)
			if dy < 16:
				var star: int = maxi(1, roundi(16.0 * pow(1.0 - dy / 16.0, 3.0)))
				image.fill_rect(Rect2i(64 - star, y, 2 * star, 1), stock)
	return image


func acrylic_sheen(size: Vector2i = Vector2i(128, 256), diagonal_strength: float = 0.17, edge_bevel: float = 0.14) -> ImageTexture:
	var key: Array = [&"acrylic_sheen", size, diagonal_strength, edge_bevel]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	if _deferred_generation:
		return _make_placeholder_overlay(key, Color(0.88, 0.94, 1.0, 0.08), true)
	var tex: ImageTexture = _texture(_build_acrylic_sheen_image(size, diagonal_strength, edge_bevel))
	_overlays[key] = tex
	_overlays_ready[key] = true
	return tex


static func _build_acrylic_sheen_image(size: Vector2i, diagonal_strength: float, edge_bevel: float) -> Image:
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var inv_x: float = 1.0 / float(maxi(1, size.x - 1))
	var inv_y: float = 1.0 / float(maxi(1, size.y - 1))
	for y: int in range(size.y):
		var v: float = float(y) * inv_y
		for x: int in range(size.x):
			var u: float = float(x) * inv_x
			var band_a: float = exp(-pow((u * 0.92 - v * 0.44 - 0.04) * 7.2, 2.0)) * diagonal_strength
			var band_b: float = exp(-pow((u * 0.92 - v * 0.44 - 0.24) * 14.0, 2.0)) * (diagonal_strength * 0.58)
			var band_c: float = exp(-pow((u * 0.92 - v * 0.44 + 0.22) * 12.0, 2.0)) * (diagonal_strength * 0.35)
			var edge_x: float = (1.0 - smoothstep(0.0, 0.055, u)) + (1.0 - smoothstep(0.0, 0.055, 1.0 - u))
			var edge_y: float = (1.0 - smoothstep(0.0, 0.045, v)) + (1.0 - smoothstep(0.0, 0.045, 1.0 - v))
			var edge_hi: float = minf(1.0, edge_x + edge_y * 0.7) * edge_bevel
			var top_glare: float = exp(-v * 9.0) * 0.06
			var alpha: float = clampf(0.045 + band_a + band_b + band_c + edge_hi + top_glare, 0.0, 0.34)
			img.set_pixel(x, y, Color(0.88, 0.94, 1.0, alpha))
	return img


## 复古街机透光亚克力按帽纹理（双区防拉伸布局）：
## - 上方正面区 v ∈ [0.0, 0.875]：内部暖亮 LED 中心径向漫射 + 圆角通透压暗 + 柔和圆角内沿高光 + 弧形表层清漆反光带；
## - 底部侧壁区 v ∈ [0.875, 1.0]：独立透光亚克力侧壁垂向渐变，与正面完全隔离，杜绝倒角与侧壁拉出黑边。
func button_cap_gradient(size: Vector2i = Vector2i(256, 256)) -> ImageTexture:
	var key: Array = [&"button_cap_gradient_v2", size]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	if _deferred_generation:
		return _make_placeholder_overlay(key, Color(0.76, 0.76, 0.76), false)
	var tex: ImageTexture = _texture(_build_button_cap_gradient_image(size))
	_overlays[key] = tex
	_overlays_ready[key] = true
	return tex


static func _build_button_cap_gradient_image(size: Vector2i) -> Image:
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	var inv_x: float = 1.0 / float(maxi(1, size.x - 1))
	var inv_y: float = 1.0 / float(maxi(1, size.y - 1))
	for y: int in range(size.y):
		var v_tex: float = float(y) * inv_y
		if v_tex >= 0.875:
			# 专用透光侧壁带：上部受内部背光透亮、下部随深入沉孔自然压暗
			var t_wall: float = clampf((v_tex - 0.895) / 0.090, 0.0, 1.0)
			var wall_grad: float = lerpf(0.76, 0.44, smoothstep(0.0, 1.0, t_wall))
			var shoulder_catch: float = exp(-pow((t_wall - 0.06) * 12.0, 2.0)) * 0.07
			var w_val: float = clampf(wall_grad + shoulder_catch, 0.38, 0.90)
			var wall_col: Color = Color(w_val * 0.99, w_val * 0.96, w_val * 0.96)
			for x: int in range(size.x):
				img.set_pixel(x, y, wall_col)
			continue

		var v: float = clampf((v_tex - 0.015) / 0.840, 0.0, 1.0)
		var dy: float = (v - 0.5) * 2.0
		var dy_bulb: float = dy + 0.07
		for x: int in range(size.x):
			var u_tex: float = float(x) * inv_x
			var u: float = clampf((u_tex - 0.015) / 0.970, 0.0, 1.0)
			var dx: float = (u - 0.5) * 2.0

			# 1) 内部 LED 灯泡中心暖亮径向漫射（偏上微聚光 + 宽域亚克力散射）
			var r2: float = dx * dx * 0.62 + dy_bulb * dy_bulb * 0.90
			var bulb_core: float = exp(-r2 * 1.65) * 0.24
			var bulb_scatter: float = exp(-r2 * 0.45) * 0.16

			# 2) 平滑圆角矩形 SDF 距离场（避免生硬直角黑框，保留饱满透光边缘压暗）
			var qx: float = maxf(absf(dx) - 0.70, 0.0)
			var qy: float = maxf(absf(dy) - 0.70, 0.0)
			var round_dist: float = clampf(sqrt(qx * qx + qy * qy) / 0.30, 0.0, 1.15)
			var radial_edge: float = smoothstep(0.32, 1.02, round_dist)
			var translucent_rim_shade: float = radial_edge * 0.27

			# 3) 柔和的圆角内沿折射高光（贴合倒角肩部，上方受顶灯照射更亮）
			var inner_rim_catch: float = exp(-pow((round_dist - 0.78) * 7.2, 2.0)) * 0.085
			inner_rim_catch *= 1.0 + clampf(-dy, 0.0, 1.0) * 0.65

			# 4) 顶部偏上自然弧形清漆反光带（Clearcoat Specular Sweep）
			var arch_v: float = 0.21 + dx * dx * 0.075
			var sweep_mask: float = smoothstep(0.94, 0.50, round_dist)
			var top_sweep: float = exp(-pow((v - arch_v) * 10.5, 2.0)) * sweep_mask * 0.15

			# 5) 底部柔和垂向压暗，增强立体厚度感
			var bottom_shade: float = smoothstep(0.42, 1.0, v) * 0.095

			var lum: float = clampf(
				0.74 + bulb_core + bulb_scatter - translucent_rim_shade + inner_rim_catch + top_sweep - bottom_shade,
				0.48, 1.0
			)
			# 中心灯泡处带极轻暖色高光偏移，边缘保持纯净通透饱和色
			var warm_shift: float = bulb_core * 0.22
			var cool_edge: float = radial_edge * 0.03
			var r_ch: float = clampf(lum + warm_shift - cool_edge * 0.4, 0.0, 1.0)
			var g_ch: float = clampf(lum + warm_shift * 0.72 - cool_edge * 0.2, 0.0, 1.0)
			var b_ch: float = clampf(lum + top_sweep * 0.12 + cool_edge * 0.25, 0.0, 1.0)
			img.set_pixel(x, y, Color(r_ch, g_ch, b_ch))
	return img


## 老虎机专用高清晰度透光街机按帽纹理（双区防拉伸布局）：
## - 正面区 v ∈ [0.0, 0.875]：均匀饱满的中心字符底色（消除过曝白斑）、清晰的顶/左内倒角高光棱线、
##   底部微压暗立体深度与微距内嵌刻度框线，保证 720p/1080p 正常游玩视角下字标与键帽倒角轮廓同时锐利；
## - 侧壁区 v ∈ [0.875, 1.0]：独立透光侧壁垂向渐变，顶肩抓光、底座沉入暗槽，强化键帽 3D 凸起层次。
func slot_button_cap_texture(size: Vector2i = Vector2i(256, 256)) -> ImageTexture:
	var key: Array = [&"slot_button_cap_texture_v1", size]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	var tex: ImageTexture = _texture(_build_slot_button_cap_image(size))
	_overlays[key] = tex
	return tex


static func _build_slot_button_cap_image(size: Vector2i) -> Image:
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	var inv_x: float = 1.0 / float(maxi(1, size.x - 1))
	var inv_y: float = 1.0 / float(maxi(1, size.y - 1))
	for y: int in range(size.y):
		var v_tex: float = float(y) * inv_y
		if v_tex >= 0.875:
			var t_wall: float = clampf((v_tex - 0.895) / 0.090, 0.0, 1.0)
			var wall_grad: float = lerpf(0.84, 0.36, smoothstep(0.0, 1.0, t_wall))
			var shoulder_hi: float = exp(-pow((t_wall - 0.05) * 18.0, 2.0)) * 0.14
			var w_val: float = clampf(wall_grad + shoulder_hi, 0.34, 0.98)
			var wall_col: Color = Color(w_val, w_val * 0.98, w_val * 0.98)
			for x: int in range(size.x):
				img.set_pixel(x, y, wall_col)
			continue

		var v: float = clampf((v_tex - 0.015) / 0.840, 0.0, 1.0)
		var dy: float = (v - 0.5) * 2.0
		for x: int in range(size.x):
			var u_tex: float = float(x) * inv_x
			var u: float = clampf((u_tex - 0.015) / 0.970, 0.0, 1.0)
			var dx: float = (u - 0.5) * 2.0

			# 圆角矩形 SDF（与键帽紧致圆角同步，精确描绘顶面平台与斜倒角肩线）
			var qx: float = maxf(absf(dx) - 0.76, 0.0)
			var qy: float = maxf(absf(dy) - 0.74, 0.0)
			var rdist: float = clampf(sqrt(qx * qx + qy * qy) / 0.24, 0.0, 1.15)

			# 1) 均匀饱和的中心发光字符承托面（微弱中心聚光，彻底杜绝上沿白斑冲淡白字）
			var center_glow: float = exp(-(dx * dx * 0.45 + dy * dy * 0.60) * 0.95) * 0.12
			var vert_form: float = lerpf(0.05, -0.10, smoothstep(0.08, 0.94, v))

			# 2) 清晰的内倒角肩部棱线：上沿受顶光抓出锐利高光线，下沿压暗增强立体切面
			var shoulder_band: float = exp(-pow((rdist - 0.78) * 14.0, 2.0))
			var top_lit: float = clampf(0.55 - dy * 0.72, 0.0, 1.25)
			var bot_shade: float = clampf(dy * 0.85 - 0.15, 0.0, 1.0)
			var bevel_hi: float = shoulder_band * (0.24 * top_lit - 0.14 * bot_shade)

			# 3) 极细微的内凹压痕线（位于平台边缘 rdist ≈ 0.66，勾勒清晰工业键帽内框）
			var groove_line: float = exp(-pow((rdist - 0.66) * 22.0, 2.0)) * 0.08

			# 4) 外倒角折向侧壁的利落明暗收边（避免大面积发糊暗圈）
			var outer_roll: float = smoothstep(0.84, 1.04, rdist) * (0.14 + 0.12 * clampf(dy, 0.0, 1.0))

			var lum: float = clampf(
				0.76 + center_glow + vert_form + bevel_hi - groove_line - outer_roll,
				0.42, 0.98
			)
			img.set_pixel(x, y, Color(lum, lum * 0.99, lum * 0.99))
	return img


## 透明亚克力按帽表层清漆高光护片（叠在 Label3D 字标前方，营造字标丝印于亚克力罩内侧的封装质感）。
func button_acrylic_lens(size: Vector2i = Vector2i(128, 128)) -> ImageTexture:
	var key: Array = [&"button_acrylic_lens", size]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	if _deferred_generation:
		return _make_placeholder_overlay(key, Color(0.97, 0.98, 1.0, 0.04), true)
	var tex: ImageTexture = _texture(_build_button_acrylic_lens_image(size))
	_overlays[key] = tex
	_overlays_ready[key] = true
	return tex


static func _build_button_acrylic_lens_image(size: Vector2i) -> Image:
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var inv_x: float = 1.0 / float(maxi(1, size.x - 1))
	var inv_y: float = 1.0 / float(maxi(1, size.y - 1))
	for y: int in range(size.y):
		var v: float = float(y) * inv_y
		var dy: float = (v - 0.5) * 2.0
		for x: int in range(size.x):
			var u: float = float(x) * inv_x
			var dx: float = (u - 0.5) * 2.0
			var qx: float = maxf(absf(dx) - 0.68, 0.0)
			var qy: float = maxf(absf(dy) - 0.68, 0.0)
			var round_dist: float = sqrt(qx * qx + qy * qy) / 0.32
			# 外沿平滑衰减至完全透明，避免出现任何可见矩形边线
			var edge_fade: float = 1.0 - smoothstep(0.76, 1.02, round_dist)
			# 顶部弧形清漆反光带（自然掠过字标上半部分，增强亚克力封装感）
			var arch_v: float = 0.24 + dx * dx * 0.085
			var main_sweep: float = exp(-pow((v - arch_v) * 10.0, 2.0)) * 0.23
			# 细微上沿微镜面反光与轻柔斜向光泽
			var top_lip: float = exp(-pow((v - 0.08) * 16.0, 2.0)) * (1.0 - smoothstep(0.60, 0.98, absf(dx))) * 0.14
			var soft_sheen: float = exp(-pow((u * 0.72 - v * 0.48 - 0.08) * 5.8, 2.0)) * 0.065
			var base_coat: float = 0.028 * (1.0 - smoothstep(0.15, 0.95, v))
			var alpha: float = clampf((base_coat + main_sweep + top_lip + soft_sheen) * edge_fade, 0.0, 0.30)
			img.set_pixel(x, y, Color(0.97, 0.98, 1.0, alpha))
	return img


## 出票口半透明防盗内翻挡板：细腻熏黑聚碳酸酯质感 + 柔和加强筋与斜向反光。
func chute_flap_texture(size: Vector2i = Vector2i(256, 64)) -> ImageTexture:
	var key: Array = [&"chute_flap", size]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	if _deferred_generation:
		return _make_placeholder_overlay(key, Color(0.18, 0.20, 0.24, 0.32), true)
	var tex: ImageTexture = _texture(_build_chute_flap_image(size))
	_overlays[key] = tex
	_overlays_ready[key] = true
	return tex


static func _build_chute_flap_image(size: Vector2i) -> Image:
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var inv_x: float = 1.0 / float(maxi(1, size.x - 1))
	var inv_y: float = 1.0 / float(maxi(1, size.y - 1))
	for y: int in range(size.y):
		var v: float = float(y) * inv_y
		for x: int in range(size.x):
			var u: float = float(x) * inv_x
			var rib: float = pow(absf(sin(u * PI * 18.0)), 10.0)
			var sheen_a: float = exp(-pow((u * 0.85 - v * 0.45 - 0.12) * 8.0, 2.0)) * 0.18
			var sheen_b: float = exp(-pow((v - 0.18) * 9.0, 2.0)) * 0.12
			var edge_band: float = (1.0 - smoothstep(0.0, 0.08, v)) * 0.16 + (1.0 - smoothstep(0.0, 0.10, 1.0 - v)) * 0.22
			var alpha: float = clampf(0.28 + rib * 0.08 + sheen_a + sheen_b + edge_band, 0.20, 0.56)
			var lum: float = clampf(0.16 + rib * 0.12 + sheen_a * 1.65 + sheen_b * 1.2, 0.12, 0.72)
			img.set_pixel(x, y, Color(lum * 0.78, lum * 0.86, lum * 1.04, alpha))
	return img


## 嵌入式 VFD/LED 荧光数码屏暗底玻璃衬板纹理：精细扫描线、微点阵网格、四角校准标与边缘暗角。
func vfd_backdrop(size: Vector2i = Vector2i(512, 128)) -> ImageTexture:
	var key: Array = [&"vfd_backdrop", size]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	if _deferred_generation:
		return _make_placeholder_overlay(key, Color(0.025, 0.068, 0.078), false)
	var tex: ImageTexture = _texture(_build_vfd_backdrop_image(size))
	_overlays[key] = tex
	_overlays_ready[key] = true
	return tex


static func _build_vfd_backdrop_image(size: Vector2i) -> Image:
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	var inv_x: float = 1.0 / float(maxi(1, size.x - 1))
	var inv_y: float = 1.0 / float(maxi(1, size.y - 1))
	for y: int in range(size.y):
		var v: float = float(y) * inv_y
		var dy: float = (v - 0.5) * 2.0
		var scanline: float = 1.0 if (y % 4 == 0) else (0.72 if (y % 4 == 2) else 0.86)
		for x: int in range(size.x):
			var u: float = float(x) * inv_x
			var dx: float = (u - 0.5) * 2.0
			var radial: float = exp(-(dx * dx * 0.45 + dy * dy * 0.95) * 1.15)
			var cell_grid: float = 0.045 if (x % 8 == 0 or y % 8 == 0) else 0.0
			var edge_x: float = smoothstep(0.0, 0.06, u) * smoothstep(0.0, 0.06, 1.0 - u)
			var edge_y: float = smoothstep(0.0, 0.12, v) * smoothstep(0.0, 0.12, 1.0 - v)
			var vig: float = 0.38 + 0.62 * edge_x * edge_y
			var r: float = (0.018 + radial * 0.020 + cell_grid * 0.25) * scanline * vig
			var g: float = (0.048 + radial * 0.062 + cell_grid * 0.85) * scanline * vig
			var b: float = (0.056 + radial * 0.068 + cell_grid * 0.78) * scanline * vig

			# 四角精密校准 L 标与上下微刻度线
			var near_lx: bool = x >= 12 and x <= 34
			var near_rx: bool = x >= size.x - 35 and x <= size.x - 13
			var near_ty: bool = y >= 10 and y <= 28
			var near_by: bool = y >= size.y - 29 and y <= size.y - 11
			var is_corner_h: bool = (near_lx or near_rx) and (y == 10 or y == 11 or y == size.y - 11 or y == size.y - 12)
			var is_corner_v: bool = (near_ty or near_by) and (x == 12 or x == 13 or x == size.x - 13 or x == size.x - 14)
			var is_tick: bool = (y >= 6 and y <= 9 or y >= size.y - 10 and y <= size.y - 7) and (x >= 44 and x <= size.x - 45) and (x % 24 == 0)
			if is_corner_h or is_corner_v:
				r += 0.09
				g += 0.34
				b += 0.30
			elif is_tick:
				r += 0.04
				g += 0.16
				b += 0.15
			img.set_pixel(x, y, Color(clampf(r, 0.0, 1.0), clampf(g, 0.0, 1.0), clampf(b, 0.0, 1.0)))
	return img


## 兑奖托盘光学对位垫贴图（灰度亮度掩码，配合 emission 随薄荷绿/金色动态变色）。
func tray_alignment_pad(size: Vector2i = Vector2i(512, 384)) -> ImageTexture:
	var key: Array = [&"tray_alignment_pad", size]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	if _deferred_generation:
		return _make_placeholder_overlay(key, Color(0.32, 0.32, 0.32), false)
	var tex: ImageTexture = _texture(_build_tray_alignment_pad_image(size))
	_overlays[key] = tex
	_overlays_ready[key] = true
	return tex


static func _build_tray_alignment_pad_image(size: Vector2i) -> Image:
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	var inv_x: float = 1.0 / float(maxi(1, size.x - 1))
	var inv_y: float = 1.0 / float(maxi(1, size.y - 1))
	for y: int in range(size.y):
		var v: float = float(y) * inv_y
		var ay: float = absf(v - 0.5)
		for x: int in range(size.x):
			var u: float = float(x) * inv_x
			var ax: float = absf(u - 0.5)
			# 柔和磨砂底光 + 细微防滑点阵格纹
			var center_falloff: float = exp(-(ax * ax * 2.8 + ay * ay * 3.0))
			var micro_grid: float = 0.08 if ((x % 16 == 0) or (y % 16 == 0)) else 0.0
			var edge_dist: float = minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
			var edge_glow: float = (1.0 - smoothstep(0.0, 0.065, edge_dist)) * 0.42
			var val: float = 0.24 + center_falloff * 0.22 + micro_grid + edge_glow

			# 外圈细导光线
			var outer_box_x: bool = absf(ax - 0.445) < 0.0055 and ay <= 0.435
			var outer_box_y: bool = absf(ay - 0.430) < 0.007 and ax <= 0.450
			if outer_box_x or outer_box_y:
				val = maxf(val, 0.62)

			# 中心中奖票放置区四角高精度定位框（[  ]）
			var bx: float = 0.205
			var by: float = 0.340
			var arm_x: float = 0.065
			var arm_y: float = 0.090
			var corner_h: bool = absf(ay - by) < 0.009 and ax >= (bx - arm_x) and ax <= (bx + 0.006)
			var corner_v: bool = absf(ax - bx) < 0.007 and ay >= (by - arm_y) and ay <= (by + 0.008)
			if corner_h or corner_v:
				val = 1.0

			# 左右对称光学定位刻度与居中引导短线
			var side_tick: bool = absf(ax - 0.325) < 0.005 and ay < 0.24 and (y % 22 < 6)
			var center_tick_h: bool = ay < 0.0055 and ax >= 0.225 and ax <= 0.275
			var center_tick_v: bool = ax < 0.0045 and ay >= 0.360 and ay <= 0.405
			if side_tick or center_tick_h or center_tick_v:
				val = maxf(val, 0.78)

			val = clampf(val, 0.16, 1.0)
			img.set_pixel(x, y, Color(val, val, val))
	return img


## 老虎机滚轮柱面深度遮暗贴图：精准模拟实体滚筒上下卷入机柜暗槽的曲率明暗与两侧轻微环境光遮蔽，
## 中部符号阅读区 100% 澄澈透明，上下边缘自然过渡进深邃暗腔。
func reel_drum_depth_vignette(size: Vector2i = Vector2i(256, 256)) -> ImageTexture:
	var key: Array = [&"reel_drum_depth_vignette_v1", size]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	var tex: ImageTexture = _texture(_build_reel_drum_depth_vignette_image(size))
	_overlays[key] = tex
	return tex


static func _build_reel_drum_depth_vignette_image(size: Vector2i) -> Image:
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var inv_x: float = 1.0 / float(maxi(1, size.x - 1))
	var inv_y: float = 1.0 / float(maxi(1, size.y - 1))
	for y: int in range(size.y):
		var v: float = float(y) * inv_y
		var dy: float = absf(v - 0.5) * 2.0 # 0 at drum belly, 1 at top/bottom recessed slot
		# 物理圆柱曲率渐暗 + 上下窗檐投影急收：中部 0..0.34 全透，外缘 0.52..1.0 平滑收暗入槽，最末 12% 彻底沉入暗腔
		var curve_ao: float = pow(smoothstep(0.30, 1.0, dy), 1.55) * 0.74
		var slot_lip: float = pow(smoothstep(0.72, 1.0, dy), 1.9) * 0.28
		var top_extra: float = (1.0 - smoothstep(0.0, 0.16, v)) * 0.08 # 上檐受顶光投影略深
		var vert_alpha: float = clampf(curve_ao + slot_lip + top_extra, 0.0, 0.96)
		for x: int in range(size.x):
			var u: float = float(x) * inv_x
			var side_d: float = minf(u, 1.0 - u)
			var side_ao: float = pow(1.0 - smoothstep(0.0, 0.10, side_d), 1.75) * 0.34
			var alpha: float = clampf(vert_alpha + side_ao * (1.0 - vert_alpha * 0.70), 0.0, 0.97)
			img.set_pixel(x, y, Color(0.014, 0.018, 0.044, alpha))
	return img


## 高度克制的滚轮窗防护玻璃微反光/边缘微折射贴图（无发灰发雾、无刺眼白斑、绝不遮挡图标清晰度）。
func reel_glass_sheen(size: Vector2i = Vector2i(256, 160)) -> ImageTexture:
	var key: Array = [&"reel_glass_sheen_v1", size]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	var tex: ImageTexture = _texture(_build_reel_glass_sheen_image(size))
	_overlays[key] = tex
	return tex


static func _build_reel_glass_sheen_image(size: Vector2i) -> Image:
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var inv_x: float = 1.0 / float(maxi(1, size.x - 1))
	var inv_y: float = 1.0 / float(maxi(1, size.y - 1))
	for y: int in range(size.y):
		var v: float = float(y) * inv_y
		for x: int in range(size.x):
			var u: float = float(x) * inv_x
			# 极轻柔的斜向光学玻璃掠光带（避开中心主图标区，只做若有若无的质感提示）
			var band_a: float = exp(-pow((u * 0.88 - v * 0.48 - 0.16) * 9.5, 2.0)) * 0.075
			var band_b: float = exp(-pow((u * 0.88 - v * 0.48 + 0.28) * 14.0, 2.0)) * 0.042
			# 四周微弱边缘折射亮边（模拟厚光学玻璃内倒角）
			var ex: float = (1.0 - smoothstep(0.0, 0.028, u)) + (1.0 - smoothstep(0.0, 0.028, 1.0 - u))
			var ey: float = (1.0 - smoothstep(0.0, 0.032, v)) + (1.0 - smoothstep(0.0, 0.032, 1.0 - v))
			var rim_refract: float = minf(1.0, ex + ey * 0.85) * 0.105
			var top_kiss: float = exp(-v * 18.0) * 0.055
			var alpha: float = clampf(band_a + band_b + rim_refract + top_kiss, 0.0, 0.22)
			img.set_pixel(x, y, Color(0.84, 0.91, 1.0, alpha))
	return img


## 霓虹街机视频屏视窗上下/四周嵌入式深腔暗角渐晕贴图（中部完全透明，边缘自然深蓝黑收暗）。
func reel_screen_vignette(size: Vector2i = Vector2i(256, 256)) -> ImageTexture:
	var key: Array = [&"reel_screen_vignette", size]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var inv_x: float = 1.0 / float(maxi(1, size.x - 1))
	var inv_y: float = 1.0 / float(maxi(1, size.y - 1))
	for y: int in range(size.y):
		var v: float = float(y) * inv_y
		var top_fade: float = 1.0 - smoothstep(0.0, 0.21, v)
		var bot_fade: float = 1.0 - smoothstep(0.0, 0.21, 1.0 - v)
		var vert_shade: float = maxf(top_fade, bot_fade)
		for x: int in range(size.x):
			var u: float = float(x) * inv_x
			var side_fade: float = maxf(1.0 - smoothstep(0.0, 0.08, u), 1.0 - smoothstep(0.0, 0.08, 1.0 - u))
			var alpha: float = clampf(vert_shade * 0.44 + side_fade * 0.20, 0.0, 0.56)
			img.set_pixel(x, y, Color(0.025, 0.015, 0.065, alpha))
	var tex: ImageTexture = _texture(img)
	_overlays[key] = tex
	return tex


## 中奖格空心圆角外溢柔光贴图（中心通透绝不遮白图标，边缘自然衰减零矩形断边）。
func win_cell_aura(size: Vector2i = Vector2i(128, 128)) -> ImageTexture:
	var key: Array = [&"win_cell_aura", size]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	var tex: ImageTexture = _texture(_build_win_cell_aura_image(size))
	_overlays[key] = tex
	return tex


static func _build_win_cell_aura_image(size: Vector2i) -> Image:
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var inv_x: float = 1.0 / float(maxi(1, size.x - 1))
	var inv_y: float = 1.0 / float(maxi(1, size.y - 1))
	for y: int in range(size.y):
		var dy: float = (float(y) * inv_y - 0.5) * 2.0
		for x: int in range(size.x):
			var dx: float = (float(x) * inv_x - 0.5) * 2.0
			var qx: float = maxf(absf(dx) - 0.60, 0.0)
			var qy: float = maxf(absf(dy) - 0.60, 0.0)
			var rdist: float = sqrt(qx * qx + qy * qy) / 0.40
			var ring: float = exp(-pow((rdist - 0.68) * 4.4, 2.0))
			var outer_fade: float = 1.0 - smoothstep(0.76, 1.02, rdist)
			var inner_cut: float = smoothstep(0.32, 0.62, rdist)
			var alpha: float = clampf(ring * outer_fade * inner_cut * 0.85, 0.0, 0.85)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	return img


## 街机主键底部面板柔和外溢光环（置于护圈与面板交界处，中心无穿模，边缘自然过渡至透明）。
func button_under_glow(size: Vector2i = Vector2i(128, 64)) -> ImageTexture:
	var key: Array = [&"button_under_glow", size]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	var tex: ImageTexture = _texture(_build_button_under_glow_image(size))
	_overlays[key] = tex
	return tex


static func _build_button_under_glow_image(size: Vector2i) -> Image:
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var inv_x: float = 1.0 / float(maxi(1, size.x - 1))
	var inv_y: float = 1.0 / float(maxi(1, size.y - 1))
	for y: int in range(size.y):
		var dy: float = (float(y) * inv_y - 0.5) * 2.0
		for x: int in range(size.x):
			var dx: float = (float(x) * inv_x - 0.5) * 2.0
			var qx: float = maxf(absf(dx) - 0.56, 0.0)
			var qy: float = maxf(absf(dy) - 0.42, 0.0)
			var rdist: float = sqrt((qx / 0.44) * (qx / 0.44) + (qy / 0.58) * (qy / 0.58))
			var glow: float = (1.0 - smoothstep(0.35, 1.0, rdist))
			var alpha: float = clampf(pow(glow, 1.65) * 0.72, 0.0, 0.72)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	return img


## 热敏 TITO 条码兑奖凭条程序化贴图（用于老虎机中奖出票实体短片动效）。
func tito_slip_texture(size: Vector2i = Vector2i(256, 128)) -> ImageTexture:
	var key: Array = [&"tito_slip_texture", size]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	if _deferred_generation:
		return _make_placeholder_overlay(key, Color("#f6eed8"), false)
	var tex: ImageTexture = _texture(_build_tito_slip_image(size))
	_overlays[key] = tex
	_overlays_ready[key] = true
	return tex


static func _build_tito_slip_image(size: Vector2i) -> Image:
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	var paper: Color = Color("#f6eed8")
	var border_gold: Color = Color("#d89a38")
	var ink: Color = Color("#181422")
	var accent_red: Color = Color("#c8264f")
	img.fill(paper)

	# 顶部热敏标题彩带与金色边线
	for y: int in range(size.y):
		for x: int in range(size.x):
			if x < 5 or x >= size.x - 5 or y < 5 or y >= size.y - 5:
				img.set_pixel(x, y, border_gold)
			elif y >= 8 and y < 28 and x >= 10 and x < size.x - 10:
				img.set_pixel(x, y, accent_red if (y < 24) else border_gold)
			elif y >= 36 and y < 44 and x >= 22 and x < size.x - 22 and ((x / 6) % 2 == 0):
				img.set_pixel(x, y, ink)
			elif y >= 54 and y < 104 and x >= 26 and x < size.x - 26:
				# 模拟高密度 TITO 竖向条码纹
				var bar_id: int = (x - 26) / 3
				var hash_v: int = (bar_id * 37 + 13) % 11
				if hash_v < 5 or bar_id == 0 or bar_id == 2 or bar_id == 65 or bar_id == 67:
					img.set_pixel(x, y, ink)
			elif y >= 110 and y < 116 and x >= 44 and x < size.x - 44 and ((x / 8) % 2 == 0):
				img.set_pixel(x, y, ink)

	return img


## 押注圈贴面柔和暖金光晕（中心柔亮、边缘平滑衰减至零，平贴 21 点绒布不悬浮）。
func bet_spot_glow(size: Vector2i = Vector2i(128, 128)) -> ImageTexture:
	var key: Array = [&"bet_spot_glow", size]
	if _overlays.has(key):
		return _overlays[key] as ImageTexture
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var inv_x: float = 1.0 / float(maxi(1, size.x - 1))
	var inv_y: float = 1.0 / float(maxi(1, size.y - 1))
	for y: int in range(size.y):
		var dy: float = (float(y) * inv_y - 0.5) * 2.0
		for x: int in range(size.x):
			var dx: float = (float(x) * inv_x - 0.5) * 2.0
			var dist: float = sqrt(dx * dx + dy * dy)
			var soft_pool: float = pow(clampf(1.0 - dist * 1.05, 0.0, 1.0), 1.75) * 0.48
			var rim_kiss: float = exp(-pow((dist - 0.72) * 7.5, 2.0)) * 0.62
			var edge_cut: float = 1.0 - smoothstep(0.84, 1.0, dist)
			var alpha: float = clampf((soft_pool + rim_kiss) * edge_cut, 0.0, 0.88)
			img.set_pixel(x, y, Color(1.0, 0.88, 0.52, alpha))
	var tex: ImageTexture = _texture(img)
	_overlays[key] = tex
	return tex


func _texture(image: Image) -> ImageTexture:
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _generate(kind: StringName) -> Array[ImageTexture]:
	var imgs: Array[Image] = _generate_images(kind)
	return [
		ImageTexture.create_from_image(imgs[0]),
		ImageTexture.create_from_image(imgs[1]),
		ImageTexture.create_from_image(imgs[2]),
	]


static func _generate_images(kind: StringName) -> Array[Image]:
	var size: Vector2i = Vector2i(192, 192)
	if kind == &"felt":
		size = Vector2i(780, 510)
	elif kind == &"baize":
		size = Vector2i(768, 512)
	elif kind == &"marble_glaze":
		size = Vector2i(256, 256)
	elif kind == &"walnut" or kind == &"floor":
		size = Vector2i(512, 320)
	var color: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	var height: Image = Image.create(size.x, size.y, false, Image.FORMAT_L8)
	var rough: Image = Image.create(size.x, size.y, false, Image.FORMAT_L8)
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.frequency = 0.11
	noise.fractal_octaves = 3
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 8603
	for y: int in range(size.y):
		for x: int in range(size.x):
			var grit: float = rng.randf() - 0.5
			var h: float = 0.5 + grit * 0.45
			var value: float = 0.95 + grit * 0.09
			var shine: float = 0.9 + grit * 0.18
			match kind:
				&"walnut", &"floor":
					var grain: float = noise.get_noise_2d(x * 0.15, y * 1.9)
					var rings: float = sin(y * 1.7 + noise.get_noise_2d(x * 0.23, y * 0.35) * 6.0)
					var floorboard: bool = kind == &"floor"
					var pitch: int = 32 if floorboard else 64
					var seam: bool = y % pitch == 0 or (floorboard and (x + floori(float(y) / pitch) * 71) % 171 == 0)
					h = 0.1 if seam else 0.5 + grain * 0.29 + rings * 0.06 + grit * 0.11
					value = 0.34 if seam else 0.68 + grain * 0.31 + grit * 0.07 + rings * 0.045
					shine = 0.99 if seam else 0.81 + grain * 0.17
				&"brick":
					h += noise.get_noise_2d(x, y) * 0.3
					value = 0.82 + h * 0.18
				&"brushed":
					h += noise.get_noise_2d(x * 0.04, y * 5.0) * 0.3
					value = 0.83 + h * 0.17
					shine = 0.68 + h * 0.31
				&"chrome":
					h = 0.5 + noise.get_noise_2d(x * 0.03, y * 6.5) * 0.12 + grit * 0.06
					value = 0.92 + h * 0.08
					shine = 0.24 + absf(noise.get_noise_2d(x * 0.05, y * 4.5)) * 0.18
				&"polymer":
					var pebble: float = noise.get_noise_2d(x * 1.45, y * 1.45)
					h = 0.5 + pebble * 0.38 + grit * 0.28
					value = 0.84 + pebble * 0.12 + grit * 0.06
					shine = 0.78 + pebble * 0.14 + grit * 0.08
				&"slot_powder":
					var fine_peel: float = noise.get_noise_2d(x * 0.85, y * 0.85)
					var micro_peel: float = noise.get_noise_2d(x * 2.4, y * 2.4)
					h = 0.5 + fine_peel * 0.18 + micro_peel * 0.14 + grit * 0.10
					value = 0.90 + fine_peel * 0.06 + grit * 0.03
					shine = 0.72 + fine_peel * 0.10 + micro_peel * 0.06
				&"slot_brass_fine":
					# 超细腻均匀拉丝黄铜纹理：高频细丝、低振幅防斑驳，保证窗框四周高光丝滑均匀不过曝
					var streak: float = noise.get_noise_2d(x * 0.14, y * 8.5)
					var fine_streak: float = sin(float(y) * 1.85 + noise.get_noise_2d(x * 0.2, y * 0.4) * 2.2) * 0.08
					h = clampf(0.5 + streak * 0.14 + fine_streak + grit * 0.05, 0.15, 0.85)
					value = 0.92 + streak * 0.05 + fine_streak * 0.15
					shine = 0.78 + streak * 0.07 + grit * 0.04
				&"slot_leather":
					var grain_a: float = noise.get_noise_2d(x * 0.95, y * 1.10)
					var grain_b: float = noise.get_noise_2d(x * 2.6, y * 2.2)
					var crease: float = absf(grain_a)
					h = clampf(0.32 + crease * 0.42 + grain_b * 0.16 + grit * 0.08, 0.08, 0.96)
					value = 0.80 + crease * 0.16 + grit * 0.04
					shine = 0.86 - crease * 0.18 + grit * 0.04
				&"rubber_rib":
					var rib_phase: float = float(y % 12) / 12.0
					var groove: float = 0.18 if rib_phase < 0.36 else 0.78
					var diamond_knurl: float = 0.06 * sin(float(x) * 0.7) * sin(float(y) * 0.7)
					h = clampf(groove + grit * 0.10 + diamond_knurl, 0.05, 0.98)
					value = 0.55 + groove * 0.35 + grit * 0.05
					shine = 0.92 - groove * 0.16 + grit * 0.05
				&"marquee":
					value = 0.98 - 0.45 * absf(y / 96.0 - 1.0) + sin((x + y) * 0.53) * 0.042
				&"baize":
					# 经典赌场哑光羊毛绒布（无边框无格纹）：多尺度细纤维绒毛微凹凸 + 极高粗糙度
					var nap_a: float = noise.get_noise_2d(x * 1.85, y * 1.85)
					var nap_b: float = noise.get_noise_2d(x * 4.4, y * 4.4)
					var weave: float = 0.06 * sin(float(x + y) * 1.57) * sin(float(x - y) * 1.57)
					h = clampf(0.5 + nap_a * 0.24 + nap_b * 0.16 + grit * 0.28 + weave, 0.04, 0.96)
					value = clampf(0.95 + nap_a * 0.05 + grit * 0.06, 0.82, 1.0)
					shine = clampf(0.96 + nap_b * 0.03 + grit * 0.03, 0.90, 1.0)
				&"velvet_pad":
					# 碗内哑光丝绒衬垫：各向同性细腻绒毛 + 径向凹陷环境光遮蔽（AO），彻底消除“平涂纯色圆片”感
					var u_v: float = (float(x) / float(maxi(1, size.x - 1)) - 0.5) * 2.0
					var v_v: float = (float(y) / float(maxi(1, size.y - 1)) - 0.5) * 2.0
					var r_v: float = sqrt(u_v * u_v + v_v * v_v)
					var fuzz: float = noise.get_noise_2d(x * 2.4, y * 2.4)
					var nap: float = noise.get_noise_2d(x * 0.45, y * 0.45)
					var ao: float = 1.0 - smoothstep(0.45, 0.98, r_v) * 0.52
					var stitch_r: float = exp(-pow((r_v - 0.87) * 34.0, 2.0)) * 0.14
					h = clampf(0.5 + fuzz * 0.28 + grit * 0.22 - stitch_r * 1.4, 0.06, 0.94)
					value = clampf((0.98 + nap * 0.08 + fuzz * 0.06 + grit * 0.05) * ao - stitch_r * 0.35, 0.32, 1.0)
					shine = clampf(0.95 + grit * 0.04, 0.89, 1.0)
				&"coin_relief":
					# 碗内立体金币微雕压纹：外圈滚珠压边 + 内凹环槽 + 中心四角星芒浮雕，金属高光层次鲜明
					var u_c: float = (float(x) / float(maxi(1, size.x - 1)) - 0.5) * 2.0
					var v_c: float = (float(y) / float(maxi(1, size.y - 1)) - 0.5) * 2.0
					var r_c: float = sqrt(u_c * u_c + v_c * v_c)
					var ang: float = atan2(v_c, u_c)
					var rim_ridge: float = exp(-pow((r_c - 0.86) * 18.0, 2.0))
					var bead: float = exp(-pow((r_c - 0.76) * 26.0, 2.0)) * (0.5 + 0.5 * cos(ang * 24.0))
					var inner_ring: float = exp(-pow((r_c - 0.56) * 28.0, 2.0))
					var star_d: float = pow(absf(u_c), 0.72) + pow(absf(v_c), 0.72)
					var star: float = (1.0 - smoothstep(0.32, 0.44, star_d)) * 0.85
					var relief: float = clampf(rim_ridge * 0.55 + bead * 0.35 + inner_ring * 0.38 + star * 0.48, 0.0, 1.0)
					h = clampf(0.32 + relief * 0.58 + grit * 0.04, 0.08, 0.96)
					value = clampf(0.84 + relief * 0.16 + grit * 0.03, 0.74, 1.0)
					shine = clampf(0.34 - relief * 0.14 + grit * 0.04, 0.14, 0.46)
				&"marble_glaze":
					# 老虎机执照保底碗用温润大理石釉面：低频柔和云纹 + 细腻陶瓷釉泽，无拉伸刷痕
					var warp_x: float = noise.get_noise_2d(x * 0.35 + 17.0, y * 0.35 + 5.0) * 18.0
					var warp_y: float = noise.get_noise_2d(x * 0.35 + 41.0, y * 0.35 + 29.0) * 18.0
					var cloud: float = noise.get_noise_2d((x + warp_x) * 0.22, (y + warp_y) * 0.22)
					var vein: float = pow(1.0 - clampf(absf(sin((x * 0.035 + y * 0.025) + cloud * 3.8)), 0.0, 1.0), 5.0)
					h = clampf(0.5 + cloud * 0.07 - vein * 0.08 + grit * 0.03, 0.25, 0.75)
					value = clampf(0.94 + cloud * 0.05 - vein * 0.22, 0.62, 1.0)
					shine = clampf(0.30 + vein * 0.14 + grit * 0.03, 0.22, 0.52)
				&"felt":
					var thread: float = 1.0 if (x + y * 2) % 4 < 2 else -1.0
					h += thread * 0.14
					shine = 0.98 + grit * 0.04
					color.set_pixel(x, y, _felt_pixel(mini(x, size.x - 1 - x), mini(y, size.y - 1 - y), h))
			if kind != &"felt":
				color.set_pixel(x, y, Color(value, value, value))
			height.set_pixel(x, y, Color(h, h, h))
			rough.set_pixel(x, y, Color(shine, shine, shine))
	height.bump_map_to_normal_map(1.3)
	color.generate_mipmaps()
	height.generate_mipmaps()
	rough.generate_mipmaps()
	return [color, height, rough]


static func _felt_pixel(x: int, y: int, grain: float) -> Color:
	var edge: int = mini(x, y)
	var diamond: int = absi(x - 25) + absi(y - 25)
	var stitch: bool = (edge == 7 or edge == 8) and maxi(x, y) % 9 < 5
	if diamond <= 16:
		if diamond >= 14 or diamond <= 7:
			return Color("d89950")
	elif stitch or edge == 24 or edge == 25 or edge == 31:
		return Color("b48148") if edge != 31 else Color("7d623d")
	return Color("263a3e") * (0.79 + grain * 0.42)
