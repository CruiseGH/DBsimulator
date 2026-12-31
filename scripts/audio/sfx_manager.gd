extends Node
class_name SfxManager

## 统一音频管理器：
## 1. 优先从 res://assets/audio/{sfx_name}.ogg/.wav 加载外部音频，支持零代码替换；
## 2. 若外部文件不存在，回退到内置高质感程序化音频银行（paper_rip / paper_fiber 复用真实撕纸采样）；
## 3. 音效和环境声共用 M，音乐独立使用 N。换台供电只影响两条循环轨。

const PaperSound = preload("res://scripts/ticket/paper_sound.gd")

const AUDIO_DIR: String = "res://assets/audio/"
const SAMPLE_RATE: int = 22050
const BUTTON_PRESS_TIME: float = 0.045
const LOOP_RATE: int = 12000
const AMBIENCE_DB: float = -22.0
const BGM_DB: float = -16.0
const SILENCE_DB: float = -80.0
const VOICES_PER_SOUND: int = 4
const FREQUENT_SOUNDS: Array[StringName] = [
	&"dispense_clack", &"ticket_deal", &"win_small", &"reel_tick", &"reel_stop",
	&"slot_count_tick", &"slot_near_miss_tick", &"lever_ratchet_tick", &"button_click",
]

const CANONICAL_SOUNDS: Array[StringName] = [
	&"insufficient_funds",
	&"buy_click",
	&"station_shift",
	&"turbo_switch",
	&"oil_valve",
	&"anneal_switch",
	&"stamp_thud",
	&"bailout_coins",
	&"bill_insert",
	&"dispense_clack",
	&"column_select",
	&"ticket_pickup",
	&"magazine_reload",
	&"ticket_flip",
	&"ticket_deal",
	&"win_small",
	&"win_big",
	&"trash_clear",
	&"tray_win_small",
	&"tray_win_big",
	&"cash_register",
	&"button_click",
	&"vault_unlock",
	&"vault_open",
	&"vault_close",
	&"shop_buy",
	&"shop_refresh",
	&"precision_cut",
	&"high_bill_bonus",
	&"tape_patch",
	&"insurance_claim",
	&"dice_win",
	&"dice_lose",
	&"multiplier_pop",
	&"lever_pull",
	&"reel_tick",
	&"reel_stop",
	&"reel_near_miss",
	&"slot_win_small",
	&"slot_win_big",
	&"slot_jackpot",
	&"tito_print",
	&"lucky_oil",
	&"slot_button_heavy",
	&"slot_count_tick",
	&"slot_near_miss_tick",
	&"lever_ratchet_tick",
	&"power_off",
	&"power_on",
	&"bankrupt_sting",
	&"card_slide",
	&"card_flip",
	&"chip_stack",
	&"shoe_shuffle",
	&"bj_win",
	&"bj_blackjack",
	&"bj_bust",
	&"sleeve_swap",
	&"uv_scan",
	&"mag_shoe_clamp",
]

const ESSENTIAL_STARTUP_SOUNDS: Array[StringName] = [
	&"button_click",
	&"column_select",
	&"dispense_clack",
]

const ALIASES: Dictionary = {
	&"small_win": &"win_small",
	&"big_win": &"win_big",
	&"jackpot": &"win_big",
	&"paper_tear": &"paper_rip",
	&"click": &"button_click",
	&"ui_click": &"button_click",
	&"cashout": &"cash_register",
}

class VoicePool:
	var voices: Array[AudioStreamPlayer] = []
	var cursor: int = 0

	func take() -> AudioStreamPlayer:
		var voice: AudioStreamPlayer = voices[cursor]
		cursor = (cursor + 1) % voices.size()
		return voice


var _pools: Dictionary = {}
var _sfx_bus: int
var _ambience_bus: int
var _bgm_bus: int
var _power: float = 1.0
var _sfx_gain: float = 1.0
var _bgm_gain: float = 1.0
var _sfx_fade: Tween
var _bgm_fade: Tween
var _track_fade: Tween
var _ambience_player: AudioStreamPlayer
var _bgm: AudioStreamPlayer
var _fallback_bgm: AudioStream
var _bg_sfx_task_ids: Array[int] = []
var _bg_sfx_results: Array[Array] = []
var _bg_sfx_upload_queue: Array[Array] = []
var _bg_ambience_task_id: int = -1
var _bg_ambience_pcm: PackedByteArray = PackedByteArray()
var _bg_bgm_task_id: int = -1
var _bg_bgm_pcm: PackedByteArray = PackedByteArray()
var _audio_dir_scanned: bool = false
var _audio_dir_files: Dictionary = {}


func _ready() -> void:
	_sfx_bus = _ensure_bus(&"SFX")
	_ensure_limiter(AudioServer.get_bus_index(&"Master"), -1.0)
	_ensure_limiter(_sfx_bus, -2.0)
	_bgm_bus = _ensure_bus(&"BGM")
	_ambience_bus = _ensure_bus(&"Ambience")
	_sfx_gain = 0.0 if GameState.is_muted else 1.0
	_bgm_gain = 0.0 if GameState.is_bgm_muted else 1.0
	_update_mix()
	_build_sound_bank()

	EventBus.sfx_requested.connect(_on_sfx_requested)
	EventBus.audio_mute_changed.connect(_on_audio_mute_changed)
	EventBus.bgm_mute_changed.connect(_on_bgm_mute_changed)
	EventBus.room_power_changed.connect(_on_room_power_changed)
	if DisplayServer.get_name() != "headless":
		_start_loops()
		EventBus.game_mode_changed.connect(_on_game_mode_changed)
		set_process(_has_pending_background_audio())
	else:
		set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_stop_background_audio_tasks()


func _exit_tree() -> void:
	_stop_background_audio_tasks()


func _process(_delta: float) -> void:
	# 1) 轮询环境音后台任务完成后启动渐入
	if _bg_ambience_task_id >= 0 and WorkerThreadPool.is_task_completed(_bg_ambience_task_id):
		WorkerThreadPool.wait_for_task_completion(_bg_ambience_task_id)
		_bg_ambience_task_id = -1
		if not _bg_ambience_pcm.is_empty():
			var room_stream: AudioStreamWAV = _wav_from_pcm(_bg_ambience_pcm, LOOP_RATE, true)
			_bg_ambience_pcm = PackedByteArray()
			_start_ambience_player(room_stream)

	# 2) 轮询背景音乐后台任务完成后启动渐入
	if _bg_bgm_task_id >= 0 and WorkerThreadPool.is_task_completed(_bg_bgm_task_id):
		WorkerThreadPool.wait_for_task_completion(_bg_bgm_task_id)
		_bg_bgm_task_id = -1
		if not _bg_bgm_pcm.is_empty():
			_fallback_bgm = _wav_from_pcm(_bg_bgm_pcm, LOOP_RATE, true)
			_bg_bgm_pcm = PackedByteArray()
			_start_bgm_player(_music_for_mode(GameState.active_game_mode))

	# 3) 每帧最多上传四种音效，交互时已按需加载的音效不重复建池。
	for i: int in range(_bg_sfx_task_ids.size()):
		var tid: int = _bg_sfx_task_ids[i]
		if tid >= 0 and WorkerThreadPool.is_task_completed(tid):
			WorkerThreadPool.wait_for_task_completion(tid)
			_bg_sfx_task_ids[i] = -1
			var batch: Array = _bg_sfx_results[i]
			if not batch.is_empty():
				_bg_sfx_upload_queue.append_array(batch)
				_bg_sfx_results[i] = []

	var uploaded: int = 0
	while not _bg_sfx_upload_queue.is_empty() and uploaded < 4:
		var item: Array = _bg_sfx_upload_queue.pop_back() as Array
		var kind: StringName = item[0] as StringName
		var pcm: PackedByteArray = item[1] as PackedByteArray
		if not _pools.has(kind) and not pcm.is_empty():
			var stream: AudioStreamWAV = _wav_from_pcm(pcm, SAMPLE_RATE, false)
			_register_sound(kind, stream)
		uploaded += 1

	if not _has_pending_background_audio():
		_bg_sfx_task_ids.clear()
		_bg_sfx_results.clear()
		set_process(false)


func _has_pending_background_audio() -> bool:
	if _bg_ambience_task_id >= 0 or _bg_bgm_task_id >= 0:
		return true
	if not _bg_sfx_upload_queue.is_empty():
		return true
	for tid: int in _bg_sfx_task_ids:
		if tid >= 0:
			return true
	return false


func _stop_background_audio_tasks() -> void:
	if _bg_ambience_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_bg_ambience_task_id)
		_bg_ambience_task_id = -1
	if _bg_bgm_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_bg_bgm_task_id)
		_bg_bgm_task_id = -1
	for tid: int in _bg_sfx_task_ids:
		if tid >= 0:
			WorkerThreadPool.wait_for_task_completion(tid)
	_bg_sfx_task_ids.clear()
	_bg_sfx_results.clear()
	_bg_sfx_upload_queue.clear()
	_bg_ambience_pcm = PackedByteArray()
	_bg_bgm_pcm = PackedByteArray()


func _ensure_bus(bus_name: StringName) -> int:
	var index: int = AudioServer.get_bus_index(bus_name)
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, &"Master")
	return index


func _ensure_limiter(bus: int, ceiling_db: float) -> void:
	for i: int in range(AudioServer.get_bus_effect_count(bus)):
		if AudioServer.get_bus_effect(bus, i) is AudioEffectLimiter:
			AudioServer.set_bus_effect_enabled(bus, i, true)
			return
	var limiter: AudioEffectLimiter = AudioEffectLimiter.new()
	limiter.ceiling_db = ceiling_db
	limiter.threshold_db = 0.0
	AudioServer.add_bus_effect(bus, limiter)


func resolve_sfx_id(sfx_name: String) -> StringName:
	var key: StringName = StringName(sfx_name.strip_edges())
	if ALIASES.has(key):
		return ALIASES[key] as StringName
	return key


func has_sfx(sfx_name: String) -> bool:
	var key: StringName = resolve_sfx_id(sfx_name)
	if key == &"paper_rip":
		return true
	if key == &"paper_fiber":
		return true
	return _pools.has(key) or CANONICAL_SOUNDS.has(key)


func get_registered_sfx_names() -> Array[StringName]:
	var names: Array[StringName] = [&"paper_rip", &"paper_fiber"]
	for kind: StringName in CANONICAL_SOUNDS:
		if not names.has(kind):
			names.append(kind)
	for k: Variant in _pools:
		var sname: StringName = k as StringName
		if not names.has(sname):
			names.append(sname)
	return names


func _on_audio_mute_changed(muted: bool) -> void:
	if _sfx_fade != null:
		_sfx_fade.kill()
	_sfx_fade = create_tween()
	_sfx_fade.tween_method(_set_sfx_gain, _sfx_gain, 0.0 if muted else 1.0, 0.10)


func _on_bgm_mute_changed(muted: bool) -> void:
	if _bgm_fade != null:
		_bgm_fade.kill()
	_bgm_fade = create_tween()
	_bgm_fade.tween_method(_set_bgm_gain, _bgm_gain, 0.0 if muted else 1.0, 0.18)


func _set_sfx_gain(gain: float) -> void:
	_sfx_gain = gain
	_update_mix()


func _set_bgm_gain(gain: float) -> void:
	_bgm_gain = gain
	_update_mix()


func _on_room_power_changed(level: float) -> void:
	_power = level
	_update_mix()


func _update_mix() -> void:
	# 供电与用户增益相乘，合闸或中途重置都不会覆盖静音选择。
	_set_bus_level(_sfx_bus, _sfx_gain, 0.0)
	_set_bus_level(_ambience_bus, _sfx_gain * _power, AMBIENCE_DB)
	_set_bus_level(_bgm_bus, _bgm_gain * _power, BGM_DB)


func _set_bus_level(index: int, gain: float, base_db: float) -> void:
	AudioServer.set_bus_volume_db(index, base_db + linear_to_db(gain) if gain > 0.0 else SILENCE_DB)
	AudioServer.set_bus_mute(index, gain <= 0.0)


func _on_sfx_requested(sfx_name: String, pitch_scale: float) -> void:
	if GameState.is_muted:
		return
	var key: StringName = resolve_sfx_id(sfx_name)
	if key == &"":
		return

	var safe_pitch: float = clampf(pitch_scale, 0.25, 4.0)
	var player: AudioStreamPlayer = _pick_player(key)
	if player == null:
		return
	# 饱和时先结束最老的声音，再调音高，避免影响仍在播放的声部。
	if player.playing:
		player.stop()
	player.pitch_scale = safe_pitch
	player.play()


func _pick_player(key: StringName) -> AudioStreamPlayer:
	if not _pools.has(key):
		if key == &"paper_rip" or key == &"paper_fiber":
			_init_paper_players()
		else:
			# 后台尚未上传时按需创建，外部替换与合成音效走同一轮转路径。
			var stream: AudioStream = _load_external_stream(String(key))
			if stream == null and CANONICAL_SOUNDS.has(key):
				stream = _synthesize_stream(key)
			if stream == null:
				return null
			_register_sound(key, stream)
	var pool: VoicePool = _pools[key] as VoicePool
	# 低频音效只预建一个声部，首次重叠时再扩容，避免常驻上百个空闲播放器。
	var next: AudioStreamPlayer = pool.voices[pool.cursor]
	if next.playing and pool.voices.size() < VOICES_PER_SOUND:
		var extra: AudioStreamPlayer = _create_player(next.stream, next.volume_db)
		pool.voices.append(extra)
		return extra
	return pool.take()


func _register_sound(key: StringName, stream: AudioStream) -> void:
	var pool: VoicePool = VoicePool.new()
	var volume_db: float = _default_volume_db(key)
	var count: int = VOICES_PER_SOUND if key in FREQUENT_SOUNDS else 1
	for i: int in range(count):
		pool.voices.append(_create_player(stream, volume_db))
	_pools[key] = pool


func _init_paper_players() -> void:
	for key: StringName in [&"paper_rip", &"paper_fiber"]:
		if _pools.has(key):
			continue
		var external: AudioStream = _load_external_stream(String(key))
		var pool: VoicePool = VoicePool.new()
		for i: int in range(PaperSound.VARIANT_COUNT):
			var stream: AudioStream = external if external != null else PaperSound.make_clip(i, key == &"paper_fiber")
			pool.voices.append(_create_player(stream, 0.0))
		_pools[key] = pool


func _build_sound_bank() -> void:
	if DisplayServer.get_name() == "headless":
		# 无头单元测试中所有内置音效均按需惰性构建，避免冷启动阻塞。
		return

	# 1. 真实撕纸采样（预加载 .res 切片，耗时 < 1ms）。
	_init_paper_players()

	# 2. 外部 .ogg/.wav 优先加载；首屏必需短音效立即合成，其余迁入 WorkerThreadPool 后台并行合成。
	var deferred_kinds: Array[StringName] = []
	for kind: StringName in CANONICAL_SOUNDS:
		var stream: AudioStream = _load_external_stream(String(kind))
		if stream != null:
			_register_sound(kind, stream)
		elif ESSENTIAL_STARTUP_SOUNDS.has(kind):
			_register_sound(kind, _synthesize_stream(kind))
		else:
			deferred_kinds.append(kind)

	if not deferred_kinds.is_empty():
		var mid: int = deferred_kinds.size() / 2
		var batches: Array[Array] = []
		if mid > 0:
			batches.append(deferred_kinds.slice(0, mid))
		batches.append(deferred_kinds.slice(mid))
		_bg_sfx_results.clear()
		_bg_sfx_results.resize(batches.size())
		_bg_sfx_task_ids.clear()
		for bi: int in range(batches.size()):
			var kind_slice: Array = batches[bi]
			var slot_idx: int = bi
			var tid: int = WorkerThreadPool.add_task(func() -> void:
				var out: Array = []
				for kv: Variant in kind_slice:
					var k: StringName = kv as StringName
					out.append([k, _synthesize_pcm_static(k)])
				_bg_sfx_results[slot_idx] = out
			)
			_bg_sfx_task_ids.append(tid)


func _scan_audio_dir_once() -> void:
	if _audio_dir_scanned:
		return
	_audio_dir_scanned = true
	var dir: DirAccess = DirAccess.open(AUDIO_DIR)
	if dir == null:
		return
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while not fname.is_empty():
		if not dir.current_is_dir():
			_audio_dir_files[fname] = true
		fname = dir.get_next()
	dir.list_dir_end()


func _load_external_stream(sfx_id: String) -> AudioStream:
	_scan_audio_dir_once()
	for ext: String in [".ogg", ".wav"]:
		var fname: String = sfx_id + ext
		if _audio_dir_files.has(fname):
			var path: String = AUDIO_DIR + fname
			var loaded: Resource = load(path)
			if loaded is AudioStream:
				return loaded as AudioStream
	return null


func _create_player(stream: AudioStream, volume_db: float, bus: StringName = &"SFX") -> AudioStreamPlayer:
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.stream = stream
	player.bus = bus
	player.volume_db = volume_db
	player.max_polyphony = 1
	add_child(player)
	return player


func _start_loops() -> void:
	var room: AudioStream = _load_loop("room_ambience")
	if room != null:
		_start_ambience_player(room)
	else:
		_bg_ambience_task_id = WorkerThreadPool.add_task(func() -> void:
			_bg_ambience_pcm = _synthesize_ambience_pcm_static()
		)

	var ext_bgm: AudioStream = _load_external_music_for_mode(GameState.active_game_mode)
	if ext_bgm != null:
		_start_bgm_player(ext_bgm)
	else:
		_bg_bgm_task_id = WorkerThreadPool.add_task(func() -> void:
			_bg_bgm_pcm = _synthesize_bgm_pcm_static()
		)


func _start_ambience_player(room: AudioStream) -> void:
	if _ambience_player != null and is_instance_valid(_ambience_player):
		return
	_ambience_player = _create_player(room, SILENCE_DB, &"Ambience")
	_ambience_player.play()
	create_tween().tween_property(_ambience_player, "volume_db", 0.0, 0.35)


func _start_bgm_player(track: AudioStream) -> void:
	if track == null:
		return
	if _bgm != null and is_instance_valid(_bgm):
		_play_track(track)
		return
	_bgm = _create_player(track, SILENCE_DB, &"BGM")
	_bgm.play()
	_track_fade = create_tween()
	_track_fade.tween_property(_bgm, "volume_db", 0.0, 0.55)


func _load_external_music_for_mode(mode_id: String) -> AudioStream:
	var track: AudioStream
	match mode_id:
		GameModeRegistry.MODE_PULL_TAB:
			track = _load_loop("bgm_pull_tab")
		GameModeRegistry.MODE_SLOT_MACHINE:
			track = _load_loop("bgm_slot_machine")
		GameModeRegistry.MODE_TABLE_GAME:
			track = _load_loop("bgm_table_game")
	if track != null:
		return track
	if _fallback_bgm == null:
		_fallback_bgm = _load_loop("bgm_main")
	return _fallback_bgm


func _load_loop(track: String) -> AudioStream:
	# 仅修改副本，保留导入时已有的循环区间。
	var source: AudioStream = _load_external_stream(track)
	if source is AudioStreamOggVorbis:
		var ogg: AudioStreamOggVorbis = source.duplicate() as AudioStreamOggVorbis
		ogg.loop = true
		return ogg
	if source is AudioStreamWAV:
		var wav: AudioStreamWAV = source.duplicate() as AudioStreamWAV
		if wav.loop_mode == AudioStreamWAV.LOOP_DISABLED or wav.loop_end <= wav.loop_begin:
			wav.loop_begin = 0
			wav.loop_end = roundi(wav.get_length() * wav.mix_rate)
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		return wav
	return null


func _music_for_mode(mode_id: String) -> AudioStream:
	var track: AudioStream = _load_external_music_for_mode(mode_id)
	if track != null:
		return track
	if _fallback_bgm == null:
		_fallback_bgm = _synthesize_bgm()
	return _fallback_bgm


func _on_game_mode_changed(mode_id: String) -> void:
	if _bgm == null:
		var ext_track: AudioStream = _load_external_music_for_mode(mode_id)
		if ext_track != null:
			_start_bgm_player(ext_track)
		return
	var track: AudioStream = _music_for_mode(mode_id)
	if _track_fade != null and _track_fade.is_valid():
		_track_fade.kill()
	# 正常换台在断电静默点切轨，由供电 Tween 渐强。共用铺底时保留进度。
	if _power <= 0.0:
		_play_track(track)
		_bgm.volume_db = 0.0
		return
	# 重开或直接切换时可能仍有供电。
	_track_fade = create_tween()
	if _bgm.stream != track:
		_track_fade.tween_property(_bgm, "volume_db", SILENCE_DB, 0.14)
		_track_fade.tween_callback(_play_track.bind(track))
	_track_fade.tween_property(_bgm, "volume_db", 0.0, 0.20)


func _play_track(track: AudioStream) -> void:
	if _bgm != null and _bgm.stream != track:
		_bgm.stream = track
		_bgm.play()


func _synthesize_ambience() -> AudioStreamWAV:
	return _wav_from_pcm(_synthesize_ambience_pcm_static(), LOOP_RATE, true)


static func _synthesize_ambience_pcm_static() -> PackedByteArray:
	const FRAMES: int = 7 * LOOP_RATE
	const OVERLAP: int = int(0.25 * LOOP_RATE)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(FRAMES)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7021
	var wind: float = 0.0
	var fan: float = 0.0
	for i: int in range(FRAMES + OVERLAP):
		var t: float = float(i) / LOOP_RATE
		wind = lerpf(wind, rng.randf_range(-1.0, 1.0), 0.16)
		fan = lerpf(fan, wind, 0.23)
		var hum: float = 0.105 * sin(TAU * 100.0 * t) + 0.065 * sin(TAU * 120.0 * t)
		var sample: float = hum + fan * (0.48 + 0.06 * sin(TAU * t / 7.0))
		if i < FRAMES:
			samples[i] = sample
		else:
			# 将多合成的 250 ms 连续尾音折回起点，逐渐让位给原来的开头。
			var j: int = i - FRAMES
			samples[j] = lerpf(sample, samples[j], smoothstep(0.0, float(OVERLAP), float(j)))
	return _samples_to_pcm_static(samples)


func _synthesize_bgm() -> AudioStreamWAV:
	return _wav_from_pcm(_synthesize_bgm_pcm_static(), LOOP_RATE, true)


static func _synthesize_bgm_pcm_static() -> PackedByteArray:
	# 96 BPM，每两小节换和弦。Dm9 / Bbmaj9 / Gm9 / A7(b9)。
	const CHORDS: Array[Vector4] = [
		Vector4(220.0, 261.65, 329.65, 349.25),
		Vector4(174.60, 220.0, 261.65, 293.65),
		Vector4(174.60, 220.0, 233.10, 293.65),
		Vector4(196.0, 233.10, 277.20, 329.65),
	]
	const ROOTS: Array[float] = [73.40, 58.25, 98.0, 55.0]
	const SECTION: int = 5 * LOOP_RATE
	const RELEASE: int = int(1.25 * LOOP_RATE)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(SECTION * CHORDS.size())
	for section: int in range(CHORDS.size()):
		# 频率按 1/20 Hz 量化，所有振荡器在整段内走整数周期。
		var chord: Vector4 = CHORDS[section]
		for i: int in range(SECTION + RELEASE):
			var t: float = float(i) / LOOP_RATE
			var angle: float = TAU * t
			var drift: float = 0.24 * sin(angle * 0.4)
			var low: float = angle * chord.x + drift
			# 三角波只取前三个奇次谐波，保持高频柔和。
			var triangle: float = sin(low) - sin(3.0 * low) / 9.0 + sin(5.0 * low) / 25.0
			var pad: float = 0.11 * triangle + 0.09 * sin(angle * chord.y - drift)
			pad += 0.08 * sin(angle * chord.z) + 0.065 * sin(angle * chord.w + drift)
			var env: float = smoothstep(0.0, 1.25, t) * (1.0 - smoothstep(5.0, 6.25, t))
			# 最后一组和弦的余音与第一组叠加，循环边界无需停顿。
			var index: int = (section * SECTION + i) % samples.size()
			samples[index] += pad * env
			if i < SECTION:
				var beat: float = fmod(t, 2.5)
				var pulse: float = smoothstep(0.0, 0.055, beat) * exp(-1.9 * beat)
				pulse += 0.55 * smoothstep(1.5625, 1.62, beat) * exp(-3.6 * maxf(0.0, beat - 1.5625))
				pulse *= 1.0 - smoothstep(2.30, 2.5, beat)
				var bass: float = angle * ROOTS[section]
				samples[index] += pulse * (0.27 * sin(bass) + 0.055 * sin(2.0 * bass))
	return _samples_to_pcm_static(samples)


static func _samples_to_pcm_static(samples: PackedFloat32Array) -> PackedByteArray:
	var data: PackedByteArray = PackedByteArray()
	data.resize(samples.size() * 2)
	for i: int in range(samples.size()):
		data.encode_s16(i * 2, clampi(roundi(samples[i] * 32767.0), -32767, 32767))
	return data


static func _wav_from_pcm(data: PackedByteArray, mix_rate: int, looping: bool) -> AudioStreamWAV:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.data = data
	if looping:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = data.size() / 2
	return wav


func _default_volume_db(kind: StringName) -> float:
	match kind:
		&"station_shift":
			return -16.5
		&"buy_click":
			return -10.0
		&"insufficient_funds":
			return -7.5
		&"turbo_switch", &"oil_valve", &"anneal_switch", &"stamp_thud", &"bailout_coins":
			return -8.0
		&"bill_insert", &"dispense_clack", &"column_select", &"ticket_pickup", &"magazine_reload":
			return -2.0
		&"ticket_flip", &"ticket_deal", &"trash_clear":
			return -8.0
		&"cash_register":
			return -8.0
		&"tray_win_small", &"tray_win_big":
			return -9.0
		&"win_small":
			return -10.0
		&"win_big":
			return -8.5
		&"button_click":
			return -10.0
		&"vault_unlock":
			return -6.0
		&"vault_open", &"vault_close":
			return -5.0
		&"shop_buy":
			return -6.5
		&"shop_refresh":
			return -7.0
		&"precision_cut":
			return -7.0
		&"high_bill_bonus":
			return -6.5
		&"tape_patch":
			return -6.5
		&"insurance_claim":
			return -6.5
		&"dice_win":
			return -5.5
		&"dice_lose":
			return -6.5
		&"multiplier_pop":
			return -6.5
		&"lever_pull":
			return -6.0
		&"reel_tick":
			return -13.5
		&"reel_stop":
			return -6.0
		&"reel_near_miss":
			return -5.5
		&"slot_win_small":
			return -6.0
		&"slot_win_big":
			return -4.5
		&"slot_jackpot":
			return -3.5
		&"tito_print":
			return -8.0
		&"lucky_oil":
			return -6.0
		&"slot_button_heavy":
			return -7.5
		&"slot_count_tick":
			return -10.5
		&"slot_near_miss_tick":
			return -7.0
		&"lever_ratchet_tick":
			return -8.5
		&"power_off":
			return -5.5
		&"power_on":
			return -5.0
		&"bankrupt_sting":
			return -6.0
		&"card_slide", &"card_flip":
			return -7.5
		&"chip_stack":
			return -6.5
		&"shoe_shuffle":
			return -6.0
		&"bj_win":
			return -5.5
		&"bj_blackjack":
			return -4.0
		&"bj_bust":
			return -6.0
		&"sleeve_swap", &"uv_scan", &"mag_shoe_clamp":
			return -6.0
		_:
			return -6.0


static func _sound_length_static(kind: StringName) -> float:
	match kind:
		&"insufficient_funds":
			return 0.24
		&"buy_click":
			return 0.062
		&"station_shift":
			return 0.30
		&"turbo_switch":
			return 0.12
		&"oil_valve":
			return 0.21
		&"anneal_switch", &"stamp_thud":
			return 0.18
		&"bailout_coins":
			return 0.40
		&"bill_insert":
			return 0.36
		&"dispense_clack":
			return 0.078
		&"column_select":
			return 0.11
		&"ticket_pickup":
			return 0.14
		&"magazine_reload":
			return 0.48
		&"ticket_flip":
			return 0.11
		&"ticket_deal":
			return 0.095
		&"win_small":
			return 0.26
		&"win_big":
			return 0.60
		&"trash_clear":
			return 0.24
		&"tray_win_small":
			return 0.22
		&"tray_win_big":
			return 0.48
		&"cash_register":
			return 0.56
		&"button_click":
			return 0.048
		&"vault_unlock":
			return 0.48
		&"vault_open":
			return 0.54
		&"vault_close":
			return 0.44
		&"shop_buy":
			return 0.38
		&"shop_refresh":
			return 0.32
		&"precision_cut":
			return 0.24
		&"high_bill_bonus":
			return 0.34
		&"tape_patch":
			return 0.26
		&"insurance_claim":
			return 0.38
		&"dice_win":
			return 0.56
		&"dice_lose":
			return 0.44
		&"multiplier_pop":
			return 0.34
		&"lever_pull":
			return 0.24
		&"reel_tick":
			return 0.042
		&"reel_stop":
			return 0.14
		&"reel_near_miss":
			return 0.65
		&"slot_win_small":
			return 0.34
		&"slot_win_big":
			return 0.72
		&"slot_jackpot":
			return 1.15
		&"tito_print":
			return 0.26
		&"lucky_oil":
			return 0.36
		&"slot_button_heavy":
			return 0.095
		&"slot_count_tick":
			return 0.036
		&"slot_near_miss_tick":
			return 0.082
		&"lever_ratchet_tick":
			return 0.044
		&"power_off":
			return 0.26
		&"power_on":
			return 0.34
		&"bankrupt_sting":
			return 0.72
		&"card_slide":
			return 0.11
		&"card_flip":
			return 0.13
		&"chip_stack":
			return 0.15
		&"shoe_shuffle":
			return 0.42
		&"bj_win":
			return 0.36
		&"bj_blackjack":
			return 0.78
		&"bj_bust":
			return 0.34
		&"sleeve_swap":
			return 0.28
		&"uv_scan":
			return 0.30
		&"mag_shoe_clamp":
			return 0.24
		_:
			return 0.14


func _synthesize_stream(kind: StringName) -> AudioStreamWAV:
	return _wav_from_pcm(_synthesize_pcm_static(kind), SAMPLE_RATE, false)


static func _synthesize_pcm_static(kind: StringName) -> PackedByteArray:
	if kind == &"station_shift":
		return _synthesize_station_shift_pcm_static()
	if kind == &"insufficient_funds":
		return _synthesize_insufficient_funds_pcm_static()

	var length: float = _sound_length_static(kind)
	var sample_count: int = maxi(1, roundi(float(SAMPLE_RATE) * length))
	var data: PackedByteArray = PackedByteArray()
	data.resize(sample_count * 2)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4201 + kind.hash()
	var prev_n1: float = 0.0
	var prev_n2: float = 0.0
	var gain: float = 22000.0 if kind == &"trash_clear" else 24000.0

	for i: int in range(sample_count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = clampf(t / length, 0.0, 1.0)
		var n: float = rng.randf_range(-1.0, 1.0)
		var hp_fast: float = n - 0.85 * prev_n1
		var hp_mid: float = n - 0.78 * prev_n1
		var hp_half: float = (n - prev_n1) * 0.5
		var bp: float = (n - prev_n2) * 0.5
		var sample: float = 0.0

		match kind:
			&"buy_click", &"turbo_switch", &"anneal_switch":
				# 微动开关、涡轮拨杆、退火继电器依次加重，回弹更迟。
				var weight: float = 0.0 if kind == &"buy_click" else (1.0 if kind == &"turbo_switch" else 2.0)
				var freq: float = 820.0 / (1.0 + weight)
				sample = exp(-190.0 * t) * (0.32 * hp_fast + 0.27 * sin(TAU * 2630.0 * t))
				sample += exp(-125.0 * t / (1.0 + weight)) * 0.46 * sin(TAU * freq * t)
				var dt: float = t - (0.021 + weight * 0.025)
				if dt > 0.0:
					sample += exp(-124.0 * dt) * (0.26 * n + 0.30 * sin(TAU * freq * 1.58 * dt))

			&"oil_valve":
				var tooth: float = fmod(t, 0.033)
				sample = sin(PI * u) * (0.19 * hp_half + 0.42 * exp(-122.0 * tooth) * sin(TAU * 980.0 * tooth))
				if t >= 0.145:
					var dt: float = t - 0.145
					sample += exp(-76.0 * dt) * (0.52 * sin(TAU * 285.0 * dt) + 0.24 * n)

			&"stamp_thud":
				sample = 0.72 * exp(-33.0 * t) * sin(TAU * (158.0 - 310.0 * t) * t)
				sample += exp(-92.0 * t) * (0.42 * n + 0.20 * sin(TAU * 460.0 * t))

			&"bailout_coins":
				for coin: int in range(3):
					var dt: float = t - coin * 0.066
					if dt >= 0.0:
						var phase: float = TAU * (1460.0 + coin * 348.0) * dt
						sample += exp(-21.0 * dt) * (0.38 * sin(phase) + 0.18 * sin(phase * 2.37)) + 0.22 * exp(-250.0 * dt) * hp_half

			&"bill_insert":
				var buzz: float = sin(TAU * (215.0 + 180.0 * t) * t)
				sample = sin(PI * u) * (0.16 * buzz + 0.34 * n * absf(sin(95.0 * t)))

			&"dispense_clack":
				sample = exp(-85.0 * t) * (0.50 * n + 0.38 * sin(4200.0 * t))
				if t > 0.023:
					sample += exp(-105.0 * (t - 0.023)) * (0.28 * n + 0.43 * sin(1610.0 * t))

			&"column_select":
				var snap: float = 0.21 * (n - prev_n1) + 0.24 * sin(TAU * 2460.0 * t)
				sample = exp(-375.0 * t) * snap
				sample += 0.28 * exp(-170.0 * t) * sin(TAU * 765.0 * t)
				var phase: float = 235.0 * t + 0.65 * (1.0 - exp(-260.0 * t))
				sample += 0.44 * exp(-84.0 * t) * sin(TAU * phase)
				if t > BUTTON_PRESS_TIME:
					var dt: float = t - BUTTON_PRESS_TIME
					sample += exp(-310.0 * dt) * (0.22 * n + 0.16 * sin(TAU * 1530.0 * dt))
					sample += 0.21 * exp(-105.0 * dt) * sin(TAU * 510.0 * dt)

			&"ticket_pickup":
				var env: float = sin(PI * u) * (0.68 + 0.32 * sin(TAU * 15.0 * t))
				sample = env * (0.52 * hp_half + 0.18 * exp(-24.0 * t) * sin(TAU * (480.0 + 360.0 * u) * t))

			&"magazine_reload":
				var slide_env: float = sin(PI * clampf(t / 0.36, 0.0, 1.0)) if t < 0.36 else 0.0
				sample = slide_env * (0.24 * hp_half + 0.09 * sin(TAU * (180.0 - 55.0 * t) * t))
				if t >= 0.34:
					var dt: float = t - 0.34
					sample += exp(-36.0 * dt) * (0.42 * sin(TAU * 128.0 * dt) + 0.25 * n)
				if t >= 0.39:
					var lt: float = t - 0.39
					sample += exp(-85.0 * lt) * (0.34 * sin(TAU * 1950.0 * lt) + 0.28 * hp_half)

			&"ticket_flip":
				var env: float = sin(PI * u)
				sample = env * (0.34 * bp + 0.14 * sin(TAU * (310.0 + 180.0 * u) * t))

			&"ticket_deal":
				var env: float = exp(-16.0 * t) * sin(PI * u)
				sample = env * (0.42 * hp_fast + 0.15 * sin(TAU * 420.0 * t))

			&"win_small":
				var f1: float = 880.0 if t < 0.09 else 1318.51
				var dt: float = t if t < 0.09 else (t - 0.09)
				var shimmer: float = 0.07 * sin(TAU * f1 * 3.0 * t) * exp(-18.0 * dt)
				sample = exp(-10.5 * dt) * (0.36 * sin(TAU * f1 * t) + 0.15 * sin(TAU * f1 * 2.0 * t)) + shimmer

			&"win_big":
				var notes: Array[float] = [523.25, 659.25, 783.99, 1046.50, 1318.51]
				var idx: int = mini(int(t / 0.085), notes.size() - 1)
				var dt: float = maxf(0.0, t - float(idx) * 0.085)
				var freq: float = notes[idx]
				var chord_bed: float = 0.0
				if t >= 0.34:
					var ct: float = t - 0.34
					chord_bed = exp(-4.8 * ct) * (
						0.16 * sin(TAU * 523.25 * t)
						+ 0.14 * sin(TAU * 783.99 * t)
						+ 0.12 * sin(TAU * 1567.98 * t)
					)
				sample = exp(-6.2 * dt) * (
					0.36 * sin(TAU * freq * t)
					+ 0.16 * sin(TAU * freq * 2.0 * t)
					+ 0.08 * sin(TAU * freq * 3.0 * t)
				) + chord_bed

			&"trash_clear":
				var env: float = sin(PI * u) * exp(-2.2 * u)
				sample = env * (0.48 * hp_mid + 0.12 * sin(TAU * (260.0 + 340.0 * u) * t))

			&"tray_win_small":
				var click: float = exp(-70.0 * t) * 0.25 * (n - 0.82 * prev_n1)
				var tone: float = exp(-12.0 * t) * (0.34 * sin(TAU * 1046.5 * t) + 0.16 * sin(TAU * 1567.98 * t))
				sample = click + tone

			&"tray_win_big":
				var chord: Array[float] = [783.99, 1046.5, 1318.5, 1567.98]
				var idx: int = mini(int(t / 0.065), chord.size() - 1)
				var dt: float = maxf(0.0, t - float(idx) * 0.065)
				var f: float = chord[idx]
				sample = exp(-7.5 * dt) * (0.36 * sin(TAU * f * t) + 0.18 * sin(TAU * f * 2.0 * t))

			&"cash_register":
				var hp_reg: float = n - 0.82 * prev_n1
				var drawer: float = 0.0
				if t < 0.11:
					drawer = exp(-28.0 * t) * (0.36 * hp_reg + 0.22 * sin(TAU * 360.0 * t))
				var bell: float = 0.0
				if t >= 0.09:
					var bt: float = t - 0.09
					bell = exp(-6.2 * bt) * (
						0.36 * sin(TAU * 2093.0 * bt)
						+ 0.24 * sin(TAU * 2637.0 * bt)
						+ 0.14 * sin(TAU * 4186.0 * bt)
					)
				var paper_rustle: float = 0.0
				if t >= 0.16 and t < 0.42:
					var pu: float = (t - 0.16) / 0.26
					paper_rustle = sin(PI * pu) * 0.18 * hp_reg
				sample = drawer + bell + paper_rustle

			&"button_click":
				# 清脆利落的微动开关短音
				var snap: float = exp(-340.0 * t) * (0.34 * hp_fast + 0.30 * sin(TAU * 2240.0 * t))
				var body: float = exp(-135.0 * t) * (0.28 * sin(TAU * 720.0 * t) + 0.10 * sin(TAU * 1440.0 * t))
				sample = snap + body

			&"vault_unlock":
				# 电子密码锁三连确认滴声 + 重型电磁锁舌弹开厚重金属撞击
				if t < 0.24:
					var beep_idx: int = mini(int(t / 0.078), 2)
					var bt: float = t - float(beep_idx) * 0.078
					if bt < 0.052:
						var freqs: Array[float] = [1480.0, 1760.0, 2217.46]
						var bf: float = freqs[beep_idx]
						var benv: float = smoothstep(0.0, 0.004, bt) * (1.0 - smoothstep(0.036, 0.052, bt))
						sample = benv * (0.32 * sin(TAU * bf * bt) + 0.08 * sin(TAU * bf * 2.0 * bt))
				if t >= 0.24:
					var lt: float = t - 0.24
					# 重型钢锁舌机械弹开（低频金属震动 + 脆响卡扣）
					var thud: float = exp(-26.0 * lt) * (0.48 * sin(TAU * (145.0 - 40.0 * minf(lt * 4.0, 1.0)) * lt) + 0.30 * n)
					var metallic: float = exp(-68.0 * lt) * (0.28 * sin(TAU * 1840.0 * lt) + 0.20 * hp_fast)
					var secondary: float = 0.0
					if lt >= 0.075:
						var st: float = lt - 0.075
						secondary = exp(-90.0 * st) * (0.26 * sin(TAU * 1120.0 * st) + 0.22 * hp_mid)
					sample += thud + metallic + secondary

			&"vault_open":
				# 厚重装甲门轴低沉摩擦与钢门向外旋转的气流共振
				var swing_env: float = sin(PI * u)
				var hinge_groan: float = swing_env * (
					0.16 * sin(TAU * (112.0 + 38.0 * u) * t)
					+ 0.11 * sin(TAU * (238.0 + 54.0 * sin(PI * u)) * t)
					+ 0.18 * bp
				)
				var oil_hiss: float = swing_env * 0.16 * hp_half
				var latch_stop: float = 0.0
				if t >= 0.40:
					var dt: float = t - 0.40
					latch_stop = exp(-42.0 * dt) * (0.34 * sin(TAU * 185.0 * dt) + 0.18 * n)
				sample = hinge_groan + oil_hiss + latch_stop

			&"vault_close":
				# 装甲门合拢扫风 + 沉重钢门落位撞击 + 锁舌回扣
				var whoosh: float = 0.0
				if t < 0.22:
					var wu: float = t / 0.22
					whoosh = sin(PI * wu) * (0.20 * bp + 0.12 * sin(TAU * (150.0 - 50.0 * wu) * t))
				var slam: float = 0.0
				if t >= 0.19:
					var st: float = t - 0.19
					slam = exp(-22.0 * st) * (
						0.58 * sin(TAU * (98.0 - 28.0 * minf(st * 5.0, 1.0)) * st)
						+ 0.34 * n
						+ 0.20 * sin(TAU * 620.0 * st) * exp(-40.0 * st)
					)
				var lock_click: float = 0.0
				if t >= 0.31:
					var ct: float = t - 0.31
					lock_click = exp(-110.0 * ct) * (0.30 * sin(TAU * 1960.0 * ct) + 0.24 * hp_fast)
				sample = whoosh + slam + lock_click

			&"shop_buy":
				# 黑市成交音效：黄铜硬币脆响 + 上扬霓虹三和弦
				var notes: Array[float] = [659.25, 880.0, 1318.51]
				var idx: int = mini(int(t / 0.075), notes.size() - 1)
				var dt: float = maxf(0.0, t - float(idx) * 0.075)
				var freq: float = notes[idx]
				var coin_ping: float = exp(-55.0 * t) * (0.28 * sin(TAU * 3135.96 * t) + 0.16 * hp_fast)
				var chime: float = exp(-9.2 * dt) * (
					0.34 * sin(TAU * freq * t)
					+ 0.16 * sin(TAU * freq * 2.0 * t)
					+ 0.08 * sin(TAU * freq * 3.0 * t)
				)
				sample = coin_ping + chime

			&"shop_refresh":
				# 货架机械轮盘卡齿快转 + 落位清脆锁定音
				var ticks: float = 0.0
				if t < 0.22:
					var step_idx: int = int(t / 0.036)
					var st: float = fmod(t, 0.036)
					var tick_freq: float = 1150.0 + float(step_idx) * 185.0
					ticks = exp(-140.0 * st) * (0.28 * sin(TAU * tick_freq * st) + 0.24 * hp_fast)
				var settle: float = 0.0
				if t >= 0.21:
					var lt: float = t - 0.21
					settle = exp(-28.0 * lt) * (
						0.34 * sin(TAU * 1567.98 * lt)
						+ 0.22 * sin(TAU * 2349.32 * lt)
						+ 0.18 * hp_mid
					)
				sample = ticks + settle

			&"precision_cut":
				# 金刃精密切割：利落钢刃划切瞬态 + 高频金色泛音清鸣
				var slice: float = exp(-52.0 * t) * (0.36 * hp_fast + 0.26 * sin(TAU * (2400.0 + 1800.0 * u) * t))
				var ring_t: float = maxf(0.0, t - 0.018)
				var ring: float = 0.0
				if t >= 0.018:
					ring = exp(-12.5 * ring_t) * (
						0.32 * sin(TAU * 2637.02 * ring_t)
						+ 0.22 * sin(TAU * 3951.07 * ring_t)
						+ 0.10 * sin(TAU * 5274.04 * ring_t)
					)
				sample = slice + ring

			&"high_bill_bonus":
				# 黑市验钞改机赠额：三音阶电子脉冲 + 金币叮当回响
				var notes: Array[float] = [880.0, 1174.66, 1760.0]
				var idx: int = mini(int(t / 0.070), notes.size() - 1)
				var dt: float = maxf(0.0, t - float(idx) * 0.070)
				var freq: float = notes[idx]
				var pulse: float = exp(-11.0 * dt) * (
					0.34 * sin(TAU * freq * t)
					+ 0.15 * sin(TAU * freq * 2.0 * t)
					+ 0.09 * sin(TAU * freq * 3.0 * t)
				)
				var sparkle: float = 0.0
				if t >= 0.14:
					var st: float = t - 0.14
					sparkle = exp(-10.0 * st) * 0.24 * sin(TAU * 3520.0 * st)
				sample = pulse + sparkle

			&"tape_patch":
				# 胶带拉扯嘶响 + 干脆拍贴瞬态 + 俏皮双音上扬
				var peel: float = 0.0
				if t < 0.09:
					var pu: float = t / 0.09
					peel = sin(PI * pu) * (0.44 * hp_fast + 0.12 * sin(TAU * (1200.0 + 900.0 * pu) * t))
				var slap: float = 0.0
				if t >= 0.085:
					var st: float = t - 0.085
					slap = exp(-58.0 * st) * (0.36 * n + 0.28 * sin(TAU * 420.0 * st))
				var chime: float = 0.0
				if t >= 0.10:
					var ct: float = t - 0.10
					var f_t: float = 1046.5 if ct < 0.07 else 1567.98
					var dt_c: float = ct if ct < 0.07 else (ct - 0.07)
					chime = exp(-14.0 * dt_c) * (0.30 * sin(TAU * f_t * ct) + 0.12 * sin(TAU * f_t * 2.0 * ct))
				sample = peel + slap + chime

			&"insurance_claim":
				# 保险单理赔印章落印闷响 + 暖金三和弦补偿铃
				var stamp_thud: float = 0.0
				if t < 0.10:
					stamp_thud = exp(-34.0 * t) * (0.46 * sin(TAU * 165.0 * t) + 0.26 * hp_mid)
				var notes: Array[float] = [587.33, 880.0, 1174.66]
				var bell: float = 0.0
				if t >= 0.06:
					var bt: float = t - 0.06
					var idx: int = mini(int(bt / 0.075), notes.size() - 1)
					var dt_b: float = maxf(0.0, bt - float(idx) * 0.075)
					var f_b: float = notes[idx]
					bell = exp(-8.5 * dt_b) * (
						0.34 * sin(TAU * f_b * bt)
						+ 0.16 * sin(TAU * f_b * 2.0 * bt)
						+ 0.08 * sin(TAU * f_b * 3.0 * bt)
					)
				sample = stamp_thud + bell

			&"dice_win":
				# 骰子短促清脆连跳 + 赌场翻倍大胜明亮上行号角和弦
				var rattle: float = 0.0
				if t < 0.18:
					var hit_idx: int = int(t / 0.045)
					var rt: float = fmod(t, 0.045)
					var rf: float = 1420.0 + float(hit_idx) * 260.0
					rattle = exp(-130.0 * rt) * (0.32 * sin(TAU * rf * rt) + 0.24 * hp_fast)
				var fanfare: float = 0.0
				if t >= 0.17:
					var ft: float = t - 0.17
					var notes: Array[float] = [523.25, 659.25, 783.99, 1046.50, 1567.98]
					var idx: int = mini(int(ft / 0.068), notes.size() - 1)
					var dt_f: float = maxf(0.0, ft - float(idx) * 0.068)
					var f_f: float = notes[idx]
					fanfare = exp(-7.2 * dt_f) * (
						0.36 * sin(TAU * f_f * ft)
						+ 0.18 * sin(TAU * f_f * 2.0 * ft)
						+ 0.10 * sin(TAU * f_f * 3.0 * ft)
					)
				sample = rattle + fanfare

			&"dice_lose":
				# 骰子连跳 + 失手保底回落滑音（俏皮克制不刺耳）
				var rattle: float = 0.0
				if t < 0.18:
					var hit_idx: int = int(t / 0.045)
					var rt: float = fmod(t, 0.045)
					var rf: float = 1280.0 - float(hit_idx) * 140.0
					rattle = exp(-125.0 * rt) * (0.30 * sin(TAU * rf * rt) + 0.22 * hp_fast)
				var wah: float = 0.0
				if t >= 0.17:
					var wt: float = t - 0.17
					var wu: float = clampf(wt / (length - 0.17), 0.0, 1.0)
					var f_drop: float = lerpf(493.88, 311.13, wu)
					wah = exp(-6.8 * wt) * (
						0.34 * sin(TAU * f_drop * wt)
						+ 0.14 * sin(TAU * f_drop * 1.5 * wt)
					)
				sample = rattle + wah

			&"multiplier_pop":
				# 乘数区或百搭爆奖上扬爆发音
				var pop_notes: Array[float] = [659.25, 987.77, 1318.51, 1975.53]
				var p_idx: int = mini(int(t / 0.058), pop_notes.size() - 1)
				var p_dt: float = maxf(0.0, t - float(p_idx) * 0.058)
				var p_freq: float = pop_notes[p_idx]
				var pop_burst: float = exp(-9.0 * p_dt) * (
					0.36 * sin(TAU * p_freq * t)
					+ 0.18 * sin(TAU * p_freq * 2.0 * t)
					+ 0.09 * sin(TAU * p_freq * 3.0 * t)
				)
				var coin_snap: float = exp(-65.0 * t) * (0.24 * sin(TAU * 2793.83 * t) + 0.18 * hp_fast)
				sample = pop_burst + coin_snap

			&"lever_pull":
				# 老虎机机械摇杆棘轮咔嗒 + 弹簧张力低鸣
				var r_pulse: float = pow(maxf(0.0, sin(TAU * 28.0 * t)), 6.0)
				var ratchet: float = exp(-9.0 * t) * r_pulse * (0.34 * hp_fast + 0.26 * sin(TAU * 720.0 * t))
				var spring_tone: float = exp(-11.0 * t) * 0.24 * sin(TAU * lerpf(160.0, 290.0, u) * t)
				var latch: float = 0.0
				if t >= 0.14:
					var lt2: float = t - 0.14
					latch = exp(-42.0 * lt2) * (0.42 * sin(TAU * 195.0 * lt2) + 0.22 * bp)
				sample = ratchet + spring_tone + latch

			&"reel_tick":
				# 机械滚筒高速运转微弱嗒声
				sample = exp(-85.0 * t) * (0.36 * sin(TAU * 420.0 * t) + 0.28 * bp)

			&"reel_stop":
				# 重型金属滚轮卡位撞击 + 刹停闷响
				var thud: float = exp(-34.0 * t) * (0.52 * sin(TAU * lerpf(145.0, 82.0, u) * t) + 0.18 * n)
				var click_hi: float = exp(-110.0 * t) * (0.28 * sin(TAU * 1620.0 * t) + 0.20 * hp_fast)
				sample = thud + click_hi

			&"reel_near_miss":
				# 第 3 轴听牌悬念：快速上扬脉冲与心跳高频颤音
				var pulse_rate: float = lerpf(8.0, 22.0, u)
				var env_nm: float = sin(PI * u)
				var carrier: float = sin(TAU * lerpf(380.0, 960.0, u) * t)
				var pulse_mod: float = 0.45 + 0.55 * maxf(0.0, sin(TAU * pulse_rate * t))
				sample = env_nm * pulse_mod * (0.38 * carrier + 0.14 * sin(TAU * lerpf(760.0, 1920.0, u) * t))

			&"slot_win_small":
				# 清脆赌场电子铃三连音
				var sw_notes: Array[float] = [783.99, 987.77, 1318.51]
				var sw_idx: int = mini(int(t / 0.085), sw_notes.size() - 1)
				var sw_dt: float = maxf(0.0, t - float(sw_idx) * 0.085)
				var sw_f: float = sw_notes[sw_idx]
				sample = exp(-10.0 * sw_dt) * (0.38 * sin(TAU * sw_f * t) + 0.18 * sin(TAU * sw_f * 2.0 * t))

			&"slot_win_big":
				# 赌场大奖上行号角 + 金属硬币叮当声
				var bw_notes: Array[float] = [523.25, 659.25, 783.99, 1046.5, 1318.51, 1567.98]
				var bw_idx: int = mini(int(t / 0.095), bw_notes.size() - 1)
				var bw_dt: float = maxf(0.0, t - float(bw_idx) * 0.095)
				var bw_f: float = bw_notes[bw_idx]
				var horn: float = exp(-6.5 * bw_dt) * (0.34 * sin(TAU * bw_f * t) + 0.18 * sin(TAU * bw_f * 2.0 * t))
				var coin_ring: float = pow(maxf(0.0, sin(TAU * 16.0 * t)), 8.0) * 0.22 * sin(TAU * 3680.0 * t) * (1.0 - 0.5 * u)
				sample = horn + coin_ring

			&"slot_jackpot":
				# 超级头奖：经典老虎机警报钟声 + 密集硬币落斗
				var bell_phase: float = fmod(t, 0.11)
				var bell_hit: float = exp(-14.0 * bell_phase) * (
					0.36 * sin(TAU * 1760.0 * t)
					+ 0.22 * sin(TAU * 2637.02 * t)
					+ 0.14 * sin(TAU * 3520.0 * t)
				)
				var fanfare_f: float = 1046.5 if int(t * 5.0) % 2 == 0 else 1318.51
				var fanfare: float = (1.0 - 0.35 * u) * 0.24 * sin(TAU * fanfare_f * t)
				var coins: float = pow(maxf(0.0, sin(TAU * 24.0 * t)), 6.0) * 0.18 * hp_fast
				sample = bell_hit + fanfare + coins

			&"tito_print":
				# 热敏票据打印机步进马达滋滋声 + 切纸咔嚓
				var motor: float = 0.0
				if t < 0.19:
					motor = sin(PI * (t / 0.19)) * (0.24 * bp + 0.16 * sin(TAU * 540.0 * t) * (0.6 + 0.4 * sin(TAU * 48.0 * t)))
				var cut: float = 0.0
				if t >= 0.19:
					var ct: float = t - 0.19
					cut = exp(-55.0 * ct) * (0.38 * hp_fast + 0.24 * sin(TAU * 1420.0 * ct))
				sample = motor + cut

			&"lucky_oil":
				# 润滑油轻推重转：顺滑金属滑动 + 清亮改命提示音
				var glide: float = sin(PI * u) * 0.22 * sin(TAU * lerpf(320.0, 920.0, u) * t)
				var chime: float = 0.0
				if t >= 0.12:
					var ct2: float = t - 0.12
					chime = exp(-9.0 * ct2) * (0.34 * sin(TAU * 1174.66 * ct2) + 0.22 * sin(TAU * 1760.0 * ct2))
				sample = glide + chime

			&"slot_button_heavy":
				# 重型街机微动开关双段机械声：按压清脆击发 + 工程塑料腔共振 + 回弹释锁咔嗒
				var hit_snap: float = exp(-310.0 * t) * (0.34 * hp_fast + 0.28 * sin(TAU * 2180.0 * t))
				var body_thump: float = exp(-72.0 * t) * (0.42 * sin(TAU * lerpf(310.0, 185.0, u) * t) + 0.14 * bp)
				var release_click: float = 0.0
				if t >= BUTTON_PRESS_TIME:
					var rt: float = t - BUTTON_PRESS_TIME
					release_click = exp(-260.0 * rt) * (0.24 * hp_mid + 0.22 * sin(TAU * 1640.0 * rt))
					release_click += exp(-95.0 * rt) * 0.18 * sin(TAU * 480.0 * rt)
				sample = hit_snap + body_thump + release_click

			&"slot_count_tick":
				# VFD 赢钱数字滚动计分音：清脆玻璃感电子短鸣（配合递增 pitch）
				var env_c: float = smoothstep(0.0, 0.0025, t) * exp(-92.0 * t)
				sample = env_c * (0.44 * sin(TAU * 1180.0 * t) + 0.22 * sin(TAU * 2360.0 * t) + 0.10 * hp_fast)

			&"slot_near_miss_tick":
				# 第 3 轴听牌跨格心跳张力滴答：低频沉稳心跳 + 清亮上扬悬念鸣响
				var heart: float = exp(-38.0 * t) * 0.46 * sin(TAU * lerpf(96.0, 56.0, u) * t)
				var ping: float = exp(-48.0 * t) * (0.30 * sin(TAU * 780.0 * t) + 0.16 * sin(TAU * 1560.0 * t) + 0.14 * hp_fast)
				sample = heart + ping

			&"lever_ratchet_tick":
				# 机械摇杆多档棘轮过齿咔嗒声
				var tooth: float = exp(-220.0 * t) * (0.36 * hp_fast + 0.30 * sin(TAU * 2120.0 * t))
				var brass_ring: float = exp(-95.0 * t) * (0.24 * sin(TAU * 580.0 * t) + 0.10 * sin(TAU * 1160.0 * t))
				sample = tooth + brass_ring

			&"bankrupt_sting":
				# 低音下坠，叠加短暂的金属余响。
				var phase: float = TAU * (65.0 * t + 4.5 * (1.0 - exp(-14.0 * t)))
				var env: float = smoothstep(0.0, 0.008, t) * exp(-4.8 * t) * (1.0 - smoothstep(0.55, length, t))
				sample = env * (0.58 * sin(phase) + 0.26 * sin(2.0 * phase) + 0.14 * sin(TAU * 196.0 * t) * exp(-8.0 * t))

			&"power_off":
				# 电闸断电咔哒 + 房间霓虹镇流器短促失电低频衰减
				var breaker_cut: float = exp(-195.0 * t) * (0.48 * hp_fast + 0.32 * sin(TAU * 1350.0 * t))
				var relay_thud: float = exp(-54.0 * t) * 0.42 * sin(TAU * lerpf(160.0, 52.0, u) * t)
				var power_down: float = exp(-11.0 * t) * 0.16 * sin(TAU * lerpf(120.0, 48.0, u) * t)
				sample = breaker_cut + relay_thud + power_down

			&"power_on":
				# 电闸合闸重脆落锁 + 霓虹/日光灯启辉双闪点火嗡鸣
				var breaker_in: float = exp(-180.0 * t) * (0.46 * hp_fast + 0.34 * sin(TAU * 1680.0 * t))
				var thud_in: float = exp(-48.0 * t) * 0.38 * sin(TAU * lerpf(110.0, 175.0, minf(1.0, u * 3.0)) * t)
				var spark: float = 0.0
				if t >= 0.055 and t <= 0.135:
					var st: float = t - 0.055
					spark = exp(-68.0 * st) * (0.26 * hp_mid + 0.22 * sin(TAU * 2420.0 * st))
				var hum: float = smoothstep(0.04, 0.14, t) * exp(-5.2 * maxf(0.0, t - 0.10)) * (0.20 * sin(TAU * 120.0 * t) + 0.10 * sin(TAU * 240.0 * t))
				sample = breaker_in + thud_in + spark + hum

			&"card_slide":
				# 扑克牌贴着台呢顺滑滑出：短促柔和纸面摩擦与轻微前缘轻触
				var slide_env: float = sin(PI * u) * exp(-3.0 * u)
				sample = slide_env * (0.42 * hp_fast + 0.18 * bp + 0.08 * sin(TAU * (460.0 + 320.0 * u) * t))

			&"card_flip":
				# 翻牌轻弹：纸片弯弹瞬态 + 柔和落桌轻拍
				var snap_f: float = exp(-140.0 * t) * (0.34 * hp_fast + 0.20 * sin(TAU * 1450.0 * t))
				var flap_f: float = sin(PI * u) * 0.26 * bp
				var land_f: float = 0.0
				if t >= 0.065:
					var lt: float = t - 0.065
					land_f = exp(-85.0 * lt) * (0.28 * sin(TAU * 260.0 * lt) + 0.22 * hp_mid)
				sample = snap_f + flap_f + land_f

			&"chip_stack":
				# 赌场陶瓷筹码清脆碰撞叠加声（双拍高频瓷响）
				var hit1: float = exp(-72.0 * t) * (
					0.36 * sin(TAU * 2680.0 * t)
					+ 0.22 * sin(TAU * 4210.0 * t)
					+ 0.18 * hp_fast
				)
				var hit2: float = 0.0
				if t >= 0.042:
					var ct: float = t - 0.042
					hit2 = exp(-66.0 * ct) * (
						0.32 * sin(TAU * 2940.0 * ct)
						+ 0.18 * sin(TAU * 4680.0 * ct)
						+ 0.16 * hp_fast
					)
				sample = hit1 + hit2

			&"shoe_shuffle":
				# 机械洗牌机 6 副牌连续唰唰交错落牌声
				var step_t: float = fmod(t, 0.026)
				var riffle_env: float = sin(PI * u)
				var card_tick: float = exp(-130.0 * step_t) * (0.34 * hp_fast + 0.22 * bp)
				var motor_bed: float = 0.10 * sin(TAU * 185.0 * t)
				sample = riffle_env * (card_tick + motor_bed)

			&"bj_win":
				# 黑市赌桌赢局：清亮爵士大三和弦上扬铃音
				var bj_notes: Array[float] = [659.25, 830.61, 987.77, 1318.51]
				var bj_idx: int = mini(int(t / 0.072), bj_notes.size() - 1)
				var bj_dt: float = maxf(0.0, t - float(bj_idx) * 0.072)
				var bj_f: float = bj_notes[bj_idx]
				sample = exp(-8.8 * bj_dt) * (
					0.36 * sin(TAU * bj_f * t)
					+ 0.16 * sin(TAU * bj_f * 2.0 * t)
					+ 0.08 * sin(TAU * bj_f * 3.0 * t)
				)

			&"bj_blackjack":
				# Natural Blackjack 天牌礼赞：金筹清脆落桌 + 辉煌五音上行和弦
				var jk_notes: Array[float] = [523.25, 659.25, 783.99, 1046.5, 1318.51, 1567.98]
				var jk_idx: int = mini(int(t / 0.082), jk_notes.size() - 1)
				var jk_dt: float = maxf(0.0, t - float(jk_idx) * 0.082)
				var jk_f: float = jk_notes[jk_idx]
				var fanfare_bj: float = exp(-5.8 * jk_dt) * (
					0.36 * sin(TAU * jk_f * t)
					+ 0.18 * sin(TAU * jk_f * 2.0 * t)
					+ 0.09 * sin(TAU * jk_f * 3.0 * t)
				)
				var chip_glint: float = exp(-55.0 * t) * 0.24 * sin(TAU * 3135.96 * t)
				sample = fanfare_bj + chip_glint

			&"bj_bust":
				# 爆牌/输局：克制沉稳的下行双音提示
				var bust_f: float = 329.63 if t < 0.14 else 246.94
				var bust_dt: float = t if t < 0.14 else (t - 0.14)
				sample = exp(-10.5 * bust_dt) * (
					0.38 * sin(TAU * bust_f * bust_dt)
					+ 0.14 * sin(TAU * bust_f * 1.5 * bust_dt)
				)

			&"sleeve_swap":
				# 袖口藏牌器：弹簧滑轨弹射咔哒 + 牌面疾掠 + 神秘高音点亮
				var spring_s: float = exp(-160.0 * t) * (0.36 * hp_fast + 0.28 * sin(TAU * 1880.0 * t))
				var swish_s: float = sin(PI * clampf(t / 0.16, 0.0, 1.0)) * 0.30 * bp if t < 0.16 else 0.0
				var spark_s: float = 0.0
				if t >= 0.09:
					var st2: float = t - 0.09
					spark_s = exp(-12.0 * st2) * (0.30 * sin(TAU * 1174.66 * st2) + 0.18 * sin(TAU * 1760.0 * st2))
				sample = spring_s + swish_s + spark_s

			&"uv_scan":
				# UV 透视灯紫光开启：轻柔高频镇流器起辉与紫光扫掠
				var uv_env: float = smoothstep(0.0, 0.03, t) * (1.0 - smoothstep(0.18, length, t))
				var uv_sweep: float = lerpf(820.0, 1640.0, u)
				sample = uv_env * (0.24 * sin(TAU * uv_sweep * t) + 0.12 * sin(TAU * uv_sweep * 2.0 * t) + 0.08 * hp_fast)

			&"mag_shoe_clamp":
				# 磁控发牌靴卡爪择优夹紧：电磁脉冲嗡鸣 + 金属微爪落位脆响
				var coil_hum: float = exp(-14.0 * t) * (0.32 * sin(TAU * lerpf(280.0, 620.0, u) * t) + 0.14 * sin(TAU * 1240.0 * t))
				var clamp_hit: float = 0.0
				if t >= 0.07:
					var mt: float = t - 0.07
					clamp_hit = exp(-95.0 * mt) * (0.36 * hp_fast + 0.26 * sin(TAU * 2120.0 * mt))
				sample = coil_hum + clamp_hit

		prev_n2 = prev_n1
		prev_n1 = n
		data.encode_s16(i * 2, clampi(roundi(gain * sample), -32767, 32767))

	return data


## 切换工位/场景的轻柔空间空气拟音：
## 极轻、丝滑的暖色低通气流掠动（无低频闷撞、无高频沙沙声、无任何电子音高），
## 仅以柔和呼吸感陪伴镜头平顺切换，不打扰音乐与机台操作音。
static func _synthesize_station_shift_pcm_static() -> PackedByteArray:
	var length: float = _sound_length_static(&"station_shift")
	var sample_count: int = maxi(1, roundi(float(SAMPLE_RATE) * length))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(sample_count)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 91873

	# 暖色棕-粉混合噪声状态（天然无刺耳高频）
	var p0: float = 0.0
	var p1: float = 0.0
	var p2: float = 0.0
	# 单路超宽、无尖峰共振的 2 阶 SVF（平滑气流呼吸）
	var air_lp: float = 0.0
	var air_bp: float = 0.0
	# 二级柔顺低通与隔直，彻底抹除沙粒感
	var smooth_1: float = 0.0
	var smooth_2: float = 0.0
	var dc_x: float = 0.0
	var dc_y: float = 0.0

	var peak: float = 0.0001
	for i: int in range(sample_count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = clampf(t / length, 0.0, 1.0)
		var white: float = rng.randf_range(-1.0, 1.0)

		p0 = 0.996 * p0 + white * 0.024
		p1 = 0.976 * p1 + white * 0.028
		p2 = 0.920 * p2 + white * 0.032
		var warm_noise: float = p0 + p1 + p2

		# 对应镜头平缓起势与丝滑落位：柔和单峰包络（55ms 柔起，120ms 柔散）
		var env: float = smoothstep(0.0, 0.058, t) * pow(maxf(0.0, 1.0 - u), 1.65)
		env *= 1.0 - smoothstep(length - 0.065, length, t)

		var fc: float = lerpf(135.0, 325.0, clampf(env * 1.6, 0.0, 1.0))
		var f_cut: float = minf(0.55, 2.0 * sin(PI * fc / float(SAMPLE_RATE)))
		var air_hp: float = warm_noise - air_lp - 1.38 * air_bp
		air_bp += f_cut * air_hp
		air_lp += f_cut * air_bp

		var raw: float = env * (0.78 * air_bp + 0.52 * air_lp)
		smooth_1 = lerpf(smooth_1, raw, 0.24)
		smooth_2 = lerpf(smooth_2, smooth_1, 0.28)
		var clean: float = smooth_2 - dc_x + 0.995 * dc_y
		dc_x = smooth_2
		dc_y = clean

		samples[i] = clean
		peak = maxf(peak, absf(clean))

	var norm: float = 0.48 / peak
	var data: PackedByteArray = PackedByteArray()
	data.resize(sample_count * 2)
	for i: int in range(sample_count):
		data.encode_s16(i * 2, clampi(roundi(samples[i] * norm * 32767.0), -32767, 32767))
	return data


## 余额不足按键的真实物理终端拒付拟音（参考现实中 POS 刷卡机 / ATM / 实体自动售货机与赌场机台）：
## 1) 0ms 真实按键微动轻触；
## 2) 机柜内部微型扬声器发出的短促双拍下行阻尼提示音（Bb4 466Hz -> F4 349Hz，快速自然声学衰减，绝非廉价平顶方波）；
## 3) 经 28mm 机内小喇叭带通滤波 + 金属机柜内腔短反射（2.8ms / 6.1ms 梳状早反射）塑形，还原真实硬件现场录音质感。
static func _synthesize_insufficient_funds_pcm_static() -> PackedByteArray:
	var length: float = _sound_length_static(&"insufficient_funds")
	var sample_count: int = maxi(1, roundi(float(SAMPLE_RATE) * length))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(sample_count)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 54129

	# 金属机柜内腔微型早反射延迟线（约 10ms 环缓冲）
	const DELAY_LEN: int = 256
	const TAP_1: int = 62   # ~2.8ms 机壳前板反射
	const TAP_2: int = 135  # ~6.1ms 机柜内壁反射
	var delay_buf: PackedFloat32Array = PackedFloat32Array()
	delay_buf.resize(DELAY_LEN)
	var delay_idx: int = 0

	# 机内 28mm 小扬声器频响滤波状态：低切（~310Hz）+ 纸盆中频共振 + 高切（~2.2kHz）
	var hp_lp: float = 0.0
	var spk_lp: float = 0.0
	var spk_bp: float = 0.0
	var click_lp: float = 0.0
	var click_bp: float = 0.0
	var post_lp: float = 0.0
	var dc_x: float = 0.0
	var dc_y: float = 0.0

	var f_spk: float = minf(0.75, 2.0 * sin(PI * 1120.0 / float(SAMPLE_RATE)))
	var f_click: float = minf(0.75, 2.0 * sin(PI * 1950.0 / float(SAMPLE_RATE)))

	var peak: float = 0.0001
	for i: int in range(sample_count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var white: float = rng.randf_range(-1.0, 1.0)

		# 1) 0ms 真实微动开关轻触（把提示音锚定在手指按下的物理按键上）
		var c_hp: float = white - click_lp - 0.85 * click_bp
		click_bp += f_click * c_hp
		click_lp += f_click * click_bp
		var key_click: float = smoothstep(0.0, 0.0012, t) * exp(-260.0 * t) * (
			0.34 * click_bp + 0.14 * sin(TAU * 680.0 * t)
		)

		# 2) 真实终端机内小喇叭双拍下行阻尼拒付音（t1 = 10ms, t2 = 96ms，中间留出利落停顿）
		var speaker_drive: float = 0.0
		if t >= 0.010 and t < 0.082:
			var dt1: float = t - 0.010
			var env1: float = smoothstep(0.0, 0.0025, dt1) * exp(-30.0 * dt1) * (1.0 - smoothstep(0.056, 0.072, dt1))
			# 轻微扬声器纸盆起振微冲 + 温暖基频与受控低幅偶次/三次泛音（模拟真实物理扬声器非理想膜片）
			var f1: float = 466.16
			var tone1: float = (
				0.74 * sin(TAU * f1 * dt1)
				+ 0.16 * sin(TAU * f1 * 2.0 * dt1 + 0.35) * exp(-18.0 * dt1)
				+ 0.07 * sin(TAU * f1 * 3.0 * dt1) * exp(-35.0 * dt1)
				+ 0.05 * white * exp(-160.0 * dt1)
			)
			speaker_drive += env1 * tone1

		if t >= 0.096:
			var dt2: float = t - 0.096
			var env2: float = smoothstep(0.0, 0.0028, dt2) * exp(-24.0 * dt2) * (1.0 - smoothstep(0.088, 0.132, dt2))
			var f2: float = 349.23
			var tone2: float = (
				0.78 * sin(TAU * f2 * dt2)
				+ 0.15 * sin(TAU * f2 * 2.0 * dt2 + 0.28) * exp(-16.0 * dt2)
				+ 0.06 * sin(TAU * f2 * 3.0 * dt2) * exp(-32.0 * dt2)
				+ 0.04 * white * exp(-150.0 * dt2)
			)
			speaker_drive += env2 * tone2

		# 3) 真实小喇叭物理频响 + 金属机柜内腔短反射
		hp_lp = lerpf(hp_lp, speaker_drive, 0.085)
		var spk_hp_out: float = speaker_drive - hp_lp
		var spk_hp: float = spk_hp_out - spk_lp - 1.18 * spk_bp
		spk_bp += f_spk * spk_hp
		spk_lp += f_spk * spk_bp
		var spk_body: float = 0.62 * spk_lp + 0.44 * spk_bp

		var ref1: float = delay_buf[(delay_idx - TAP_1 + DELAY_LEN) % DELAY_LEN]
		var ref2: float = delay_buf[(delay_idx - TAP_2 + DELAY_LEN) % DELAY_LEN]
		delay_buf[delay_idx] = spk_body
		delay_idx = (delay_idx + 1) % DELAY_LEN

		var cabinet_sound: float = spk_body + 0.21 * ref1 - 0.13 * ref2
		var mixed: float = key_click + cabinet_sound

		# 温和防刺耳高频滚降 + 隔直 + 轻柔模拟饱和
		post_lp = lerpf(post_lp, mixed, 0.56)
		var clean: float = post_lp - dc_x + 0.995 * dc_y
		dc_x = post_lp
		dc_y = clean

		var fade_out: float = 1.0 - smoothstep(length - 0.028, length, t)
		var val: float = tanh(clean * 1.12) * fade_out
		samples[i] = val
		peak = maxf(peak, absf(val))

	var norm: float = 0.78 / peak
	var data: PackedByteArray = PackedByteArray()
	data.resize(sample_count * 2)
	for i: int in range(sample_count):
		data.encode_s16(i * 2, clampi(roundi(samples[i] * norm * 32767.0), -32767, 32767))
	return data
