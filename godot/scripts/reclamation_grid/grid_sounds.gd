extends RefCounted
## Hum, breaker throw and cascade crack for the Reclamation Grid.

static var _made: Dictionary = {}


static func cue(named: String) -> AudioStreamWAV:
	if _made.has(named):
		return _made[named]
	var wav: AudioStreamWAV
	match named:
		"hum":
			wav = _tone(0.7, 48.0, 0.16, true)
		"breaker":
			wav = _tone(0.22, 90.0, 0.45, false)
		"crack":
			wav = _tone(0.38, 36.0, 0.7, false)
		_:
			wav = _tone(0.18, 220.0, 0.2, false)
	_made[named] = wav
	return wav


static func _tone(seconds: float, freq: float, grit: float, loop: bool) -> AudioStreamWAV:
	var rate := 22050
	var samples := int(seconds * rate)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for i in samples:
		var t := float(i) / float(rate)
		var env := 1.0
		if not loop:
			env = clampf(t / 0.02, 0.0, 1.0) * clampf((seconds - t) / 0.08, 0.0, 1.0)
		var wave := sin(TAU * freq * t) * 0.55 + sin(TAU * freq * 2.07 * t) * 0.2
		wave += (rng.randf() * 2.0 - 1.0) * grit * 0.28
		var sample := int(clampf(wave * env, -1.0, 1.0) * 24000.0)
		data[i * 2] = sample & 255
		data[i * 2 + 1] = (sample >> 8) & 255
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = samples
	return wav
