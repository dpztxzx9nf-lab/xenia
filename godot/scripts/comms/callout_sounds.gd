extends RefCounted
## Short radio click and tone for a tactical callout, made in code like the other world cues.

const MIX := 22050


static func click() -> AudioStreamWAV:
	return _tone(0.09, 1480.0, 920.0, 18.0, 0.55)


static func tone() -> AudioStreamWAV:
	return _tone(0.16, 740.0, 1180.0, 11.0, 0.42)


static func _tone(seconds: float, start_hz: float, end_hz: float, decay: float, gain: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int(MIX * seconds))
	for i in samples.size():
		var t := float(i) / float(MIX)
		var env := minf(t / 0.004, 1.0) * exp(-t * decay)
		var hz := lerpf(start_hz, end_hz, t / maxf(seconds, 0.001))
		var click := 1.0 if t < 0.008 else 0.0
		samples[i] = (sin(t * hz * TAU) * gain + click * 0.28) * env
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX
	wav.stereo = false
	wav.data = data
	return wav
