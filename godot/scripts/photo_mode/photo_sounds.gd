extends RefCounted
## Camera shutter and a short save chime, made as PCM so photo mode needs no extra audio files.

const RATE := 22050


static func shutter() -> AudioStreamWAV:
	return _click(0.11, 0.55, 17)


static func saved() -> AudioStreamWAV:
	return _tone([660.0, 880.0, 990.0], 0.16, 0.38, 9)


static func deny() -> AudioStreamWAV:
	return _tone([180.0, 140.0], 0.12, 0.32, 3)


static func _click(seconds: float, gain: float, seed: int) -> AudioStreamWAV:
	var frames := int(RATE * seconds)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in frames:
		var t := float(i) / float(RATE)
		var env := exp(-t * 38.0)
		var sample := sin(TAU * 2100.0 * t) * 0.35 + sin(TAU * 420.0 * t) * 0.45
		sample += rng.randf_range(-0.55, 0.55)
		sample *= env * gain
		_pack(data, i, sample)
	return _stream(data)


static func _tone(hz: Array, seconds: float, gain: float, seed: int) -> AudioStreamWAV:
	var frames := int(RATE * seconds)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in frames:
		var t := float(i) / float(RATE)
		var env := sin(PI * clampf(t / seconds, 0.0, 1.0))
		var sample := 0.0
		for f: float in hz:
			sample += sin(TAU * f * t)
		sample = sample / float(hz.size()) * env * gain
		sample += rng.randf_range(-0.03, 0.03) * env
		_pack(data, i, sample)
	return _stream(data)


static func _pack(data: PackedByteArray, i: int, sample: float) -> void:
	var v := int(clampf(sample, -1.0, 1.0) * 32767.0)
	data[i * 2] = v & 0xFF
	data[i * 2 + 1] = (v >> 8) & 0xFF


static func _stream(data: PackedByteArray) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	return stream
