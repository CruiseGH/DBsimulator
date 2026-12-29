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

const CANONICAL_SOUNDS: Array[StringName] = [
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

var _players: Dictionary = {}
var _rip_players: Array[AudioStreamPlayer] = []
var _fiber_players: Array[AudioStreamPlayer] = []
var _rip_index: int = 0
var _fiber_index: int = 0
var _sfx_bus: int
var _ambience_bus: int
var _bgm_bus: int
var _power: float = 1.0
var _sfx_gain: float = 1.0
var _bgm_gain: float = 1.0
var _sfx_fade: Tween
var _bgm_fade: Tween
var _track_fade: Tween
var _bgm: AudioStreamPlayer
var _fallback_bgm: AudioStream


func _ready() -> void:
	_sfx_bus = _ensure_bus(&"SFX")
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


func _ensure_bus(bus_name: StringName) -> int:
	var index: int = AudioServer.get_bus_index(bus_name)
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, &"Master")
	return index


func resolve_sfx_id(sfx_name: String) -> StringName:
	var key: StringName = StringName(sfx_name.strip_edges())
	if ALIASES.has(key):
		return ALIASES[key] as StringName
	return key


func has_sfx(sfx_name: String) -> bool:
	var key: StringName = resolve_sfx_id(sfx_name)
	if key == &"paper_rip":
		return not _rip_players.is_empty() or _players.has(key)
	if key == &"paper_fiber":
		return not _fiber_players.is_empty() or _players.has(key)
	return _players.has(key)


func get_registered_sfx_names() -> Array[StringName]:
	var names: Array[StringName] = []
	if not _rip_players.is_empty() or _players.has(&"paper_rip"):
		names.append(&"paper_rip")
	if not _fiber_players.is_empty() or _players.has(&"paper_fiber"):
		names.append(&"paper_fiber")
	for k: Variant in _players.keys():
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
	player.pitch_scale = safe_pitch
	player.play()


func _pick_player(key: StringName) -> AudioStreamPlayer:
	if key == &"paper_rip" and not _rip_players.is_empty():
		var p: AudioStreamPlayer = _rip_players[_rip_index]
		_rip_index = (_rip_index + 1) % _rip_players.size()
		return p
	if key == &"paper_fiber" and not _fiber_players.is_empty():
		var p: AudioStreamPlayer = _fiber_players[_fiber_index]
		_fiber_index = (_fiber_index + 1) % _fiber_players.size()
		return p
	if _players.has(key):
		return _players[key] as AudioStreamPlayer

	# 支持热扩展：未在内置银行注册的 ID 若存在外部 .ogg/.wav 资源则按需加载并缓存。
	var ext_stream: AudioStream = _load_external_stream(String(key))
	if ext_stream != null:
		var dynamic_player: AudioStreamPlayer = _create_player(ext_stream, -6.0, 4)
		_players[key] = dynamic_player
		return dynamic_player
	return null


func _build_sound_bank() -> void:
	# 1. 真实撕纸采样（允许外部 paper_rip / paper_fiber 覆盖，否则保留 4 组变体轮询）。
	var ext_rip: AudioStream = _load_external_stream("paper_rip")
	if ext_rip != null:
		_players[&"paper_rip"] = _create_player(ext_rip, 0.0, 6)
	else:
		for i: int in range(PaperSound.VARIANT_COUNT):
			_rip_players.append(_create_player(PaperSound.make_clip(i, false), 0.0, 6))

	var ext_fiber: AudioStream = _load_external_stream("paper_fiber")
	if ext_fiber != null:
		_players[&"paper_fiber"] = _create_player(ext_fiber, 0.0, 6)
	else:
		for i: int in range(PaperSound.VARIANT_COUNT):
			_fiber_players.append(_create_player(PaperSound.make_clip(i, true), 0.0, 6))

	# 2. 其余全项目音效：外部 .ogg/.wav 优先，缺失时走内置高质量程序化合成。
	for kind: StringName in CANONICAL_SOUNDS:
		var stream: AudioStream = _load_external_stream(String(kind))
		if stream == null:
			stream = _synthesize_stream(kind)
		_players[kind] = _create_player(stream, _default_volume_db(kind), _default_polyphony(kind))


func _load_external_stream(sfx_id: String) -> AudioStream:
	for ext: String in [".ogg", ".wav"]:
		var path: String = AUDIO_DIR + sfx_id + ext
		if ResourceLoader.exists(path):
			var loaded: Resource = load(path)
			if loaded is AudioStream:
				return loaded as AudioStream
	return null


func _create_player(stream: AudioStream, volume_db: float, polyphony: int, bus: StringName = &"SFX") -> AudioStreamPlayer:
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.stream = stream
	player.bus = bus
	player.volume_db = volume_db
	player.max_polyphony = polyphony
	add_child(player)
	return player


func _start_loops() -> void:
	var room: AudioStream = _load_loop("room_ambience")
	if room == null:
		room = _synthesize_ambience()
	var ambience: AudioStreamPlayer = _create_player(room, SILENCE_DB, 1, &"Ambience")
	_bgm = _create_player(_music_for_mode(GameState.active_game_mode), SILENCE_DB, 1, &"BGM")
	ambience.play()
	_bgm.play()
	create_tween().tween_property(ambience, "volume_db", 0.0, 0.35)
	_track_fade = create_tween()
	_track_fade.tween_property(_bgm, "volume_db", 0.0, 0.55)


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
	var track: AudioStream
	match mode_id:
		GameModeRegistry.MODE_PULL_TAB:
			track = _load_loop("bgm_pull_tab")
		GameModeRegistry.MODE_SLOT_MACHINE:
			track = _load_loop("bgm_slot_machine")
	if track != null:
		return track
	if _fallback_bgm == null:
		_fallback_bgm = _load_loop("bgm_main")
		if _fallback_bgm == null:
			_fallback_bgm = _synthesize_bgm()
	return _fallback_bgm


func _on_game_mode_changed(mode_id: String) -> void:
	var track: AudioStream = _music_for_mode(mode_id)
	if _track_fade.is_valid():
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
	if _bgm.stream != track:
		_bgm.stream = track
		_bgm.play()


func _synthesize_ambience() -> AudioStreamWAV:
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
	return _loop_wav(samples)


func _synthesize_bgm() -> AudioStreamWAV:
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
	return _loop_wav(samples)


func _loop_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data: PackedByteArray = PackedByteArray()
	data.resize(samples.size() * 2)
	for i: int in range(samples.size()):
		data.encode_s16(i * 2, clampi(roundi(samples[i] * 32767.0), -32767, 32767))
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = LOOP_RATE
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = samples.size()
	return wav


func _default_volume_db(kind: StringName) -> float:
	match kind:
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
		_:
			return -6.0


func _default_polyphony(kind: StringName) -> int:
	match kind:
		&"dispense_clack", &"ticket_deal", &"win_small", &"reel_tick", &"reel_stop", &"slot_count_tick", &"slot_near_miss_tick", &"lever_ratchet_tick":
			return 6
		&"trash_clear":
			return 2
		&"magazine_reload":
			return 3
		_:
			return 4


func _sound_length(kind: StringName) -> float:
	match kind:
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
		_:
			return 0.14


func _synthesize_stream(kind: StringName) -> AudioStreamWAV:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE

	var length: float = _sound_length(kind)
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

		prev_n2 = prev_n1
		prev_n1 = n
		data.encode_s16(i * 2, clampi(roundi(gain * sample), -32767, 32767))

	wav.data = data
	return wav
