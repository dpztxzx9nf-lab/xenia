extends RefCounted
## Generator hum, start crank, wave sting and crate latch, made from swept tones.

const RATE := 22050

const CUES := {
	"crank": {"long": 0.55,
		"tones": [[0.0, 42.0, 78.0, 2.4, 0.55, 0.04], [0.08, 90.0, 140.0, 3.2, 0.22, 0.03]],
		"noises": [[0.0, 6.0, 0.35, 0.28, 0.02]]},
	"hum": {"long": 0.7,
		"tones": [[0.0, 48.0, 52.0, 0.6, 0.28, 0.08], [0.0, 96.0, 102.0, 0.7, 0.1, 0.08]],
		"noises": [[0.0, 2.2, 0.08, 0.55, 0.06]]},
	"sting": {"long": 0.85,
		"tones": [[0.0, 110.0, 82.0, 3.4, 0.42, 0.01], [0.12, 220.0, 164.0, 4.0, 0.22, 0.02], [0.28, 330.0, 196.0, 5.0, 0.12, 0.02]],
		"noises": [[0.0, 8.0, 0.22, 0.2, 0.01]]},
	"clear": {"long": 0.7,
		"tones": [[0.0, 392.0, 392.0, 4.0, 0.22, 0.01], [0.12, 523.0, 523.0, 3.6, 0.18, 0.01], [0.24, 659.0, 587.0, 3.2, 0.14, 0.02]],
		"noises": []},
	"latch": {"long": 0.4,
		"tones": [[0.0, 180.0, 90.0, 12.0, 0.38, 0.001], [0.05, 720.0, 480.0, 14.0, 0.16, 0.001]],
		"noises": [[0.0, 32.0, 0.28, 0.22, 0.0]]},
	"alarm": {"long": 2.4,
		"tones": [[0.0, 330.0, 520.0, 0.5, 0.3, 1.6], [0.0, 332.0, 524.0, 0.5, 0.22, 1.6]],
		"noises": [[0.0, 3.0, 0.08, 0.3, 0.02]]},
	"reset": {"long": 0.45,
		"tones": [[0.0, 160.0, 70.0, 6.0, 0.28, 0.01]],
		"noises": [[0.0, 10.0, 0.18, 0.16, 0.01]]},
}

static var _made: Dictionary[String, AudioStreamWAV] = {}


static func cue(named: String) -> AudioStreamWAV:
	if not _made.has(named):
		_made[named] = _bake(CUES[named])
	return _made[named]


static func _bake(spec: Dictionary) -> AudioStreamWAV:
	var frames := int(RATE * float(spec["long"]))
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / float(RATE)
		var sample := 0.0
		for tone: Array in spec["tones"]:
			var start := float(tone[0])
			if t < start:
				continue
			var u := t - start
			var hz := lerpf(float(tone[1]), float(tone[2]), clampf(u / maxf(float(spec["long"]) - start, 0.001), 0.0, 1.0))
			var env := exp(-u * float(tone[3])) * float(tone[4])
			if float(tone[5]) > 0.0:
				env *= 0.55 + 0.45 * sin(TAU * float(tone[5]) * t)
			sample += sin(TAU * hz * u) * env
		for noise: Array in spec["noises"]:
			var start := float(noise[0])
			if t < start:
				continue
			var u := t - start
			var env := exp(-u * float(noise[1])) * float(noise[2])
			sample += (randf() * 2.0 - 1.0) * env * float(noise[3])
		var packed := int(clampf(sample, -1.0, 1.0) * 32767.0)
		data[i * 2] = packed & 255
		data[i * 2 + 1] = (packed >> 8) & 255
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	return stream
