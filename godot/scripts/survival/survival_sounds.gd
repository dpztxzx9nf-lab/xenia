extends RefCounted
## Short eating, cooking and wrapping cues, made as PCM so the kit needs no extra audio files.

const RATE := 22050


static func eat() -> AudioStreamWAV:
	return _tone([420.0, 640.0, 510.0], 0.16, 0.42, 11)


static func drink() -> AudioStreamWAV:
	return _tone([280.0, 360.0, 240.0], 0.22, 0.38, 19)


static func cook() -> AudioStreamWAV:
	return _crackle(0.28, 23)


static func wrap() -> AudioStreamWAV:
	return _rustle(0.18, 31)


static func wrap_done() -> AudioStreamWAV:
	return _tone([520.0, 780.0], 0.14, 0.4, 7)


static func deny() -> AudioStreamWAV:
	return _tone([180.0, 140.0], 0.12, 0.35, 3)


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
		sample += rng.randf_range(-0.04, 0.04) * env
		_pack(data, i, sample)
	return _stream(data)


static func _crackle(seconds: float, seed: int) -> AudioStreamWAV:
	var frames := int(RATE * seconds)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var hold := 0.0
	for i in frames:
		var env := 1.0 - float(i) / float(frames)
		hold = hold * 0.82 + rng.randf_range(-1.0, 1.0) * 0.18
		var pop := rng.randf_range(-0.8, 0.9) if rng.randf() < 0.04 else 0.0
		_pack(data, i, clampf((hold * 0.28 + pop) * env, -1.0, 1.0) * 0.55)
	return _stream(data)


static func _rustle(seconds: float, seed: int) -> AudioStreamWAV:
	var frames := int(RATE * seconds)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var hold := 0.0
	for i in frames:
		var env := sin(PI * float(i) / float(frames))
		hold = hold * 0.7 + rng.randf_range(-1.0, 1.0) * 0.3
		_pack(data, i, hold * env * 0.4)
	return _stream(data)


static func _pack(data: PackedByteArray, i: int, sample: float) -> void:
	var packed := int(clampf(sample, -1.0, 1.0) * 28000.0)
	data[i * 2] = packed & 255
	data[i * 2 + 1] = (packed >> 8) & 255


static func _stream(data: PackedByteArray) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	return stream
