extends RefCounted

## BV15uHE6vEDT at 98.512, 199.092, 243.951 and 279.261 seconds.
## Four 240 ms mono PCM clips, 115 Hz rumble filter, edge fades and gain matching.
## Packaged as a Godot resource so playback requires no video, decoder or WAV files.
const BANK: AudioStreamWAV = preload("res://assets/audio/paper_rips.res")
const VARIANT_COUNT: int = 4
const BYTES_PER_FRAME: int = 2
# Isolate a different perforation from each take for incremental dragging.
const TEETH_MS: Array[Vector2i] = [
	Vector2i(139, 167), Vector2i(57, 85), Vector2i(136, 168), Vector2i(137, 165)
]


static func make_clip(variant: int, single: bool) -> AudioStreamWAV:
	var pcm: PackedByteArray = BANK.data
	var stride: int = floori(float(pcm.size()) / VARIANT_COUNT)
	var start: int = variant * stride
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = BANK.format
	stream.mix_rate = BANK.mix_rate
	if not single:
		stream.data = pcm.slice(start, start + stride)
		return stream

	var ms: Vector2i = TEETH_MS[variant]
	var frames_per_ms: float = stream.mix_rate / 1000.0
	var first: int = roundi(ms.x * frames_per_ms)
	var last: int = roundi(ms.y * frames_per_ms)
	var data: PackedByteArray = pcm.slice(start + first * BYTES_PER_FRAME, start + last * BYTES_PER_FRAME)
	# Avoid clicks at the new cut points and leave room for overlapping teeth.
	for i: int in range(last - first):
		var fade_in: float = smoothstep(0.0, frames_per_ms * 2.0, i)
		var fade_out: float = smoothstep(0.0, frames_per_ms * 5.0, last - first - i - 1)
		var offset: int = i * BYTES_PER_FRAME
		data.encode_s16(offset, roundi(data.decode_s16(offset) * 0.52 * fade_in * fade_out))
	stream.data = data
	return stream
