extends RefCounted
## Flyover, landing thud, latch beep and unlock hum, made from swept tones when the world loads.

const RATE := 22050

const CUES := {
	"flyover": {"long": 2.4,
		"tones": [[0.0, 78.0, 62.0, 0.55, 0.42, 0.18], [0.0, 156.0, 124.0, 0.7, 0.18, 0.2], [0.15, 410.0, 280.0, 1.1, 0.06, 0.25]],
		"noises": [[0.0, 0.85, 0.38, 0.55, 0.2]]},
	"thud": {"long": 0.7,
		"tones": [[0.0, 92.0, 38.0, 9.0, 0.72, 0.002], [0.0, 184.0, 70.0, 14.0, 0.28, 0.001]],
		"noises": [[0.0, 28.0, 0.55, 0.35, 0.0]]},
	"beep": {"long": 0.18,
		"tones": [[0.0, 1480.0, 1480.0, 18.0, 0.28, 0.002], [0.0, 2960.0, 2960.0, 22.0, 0.08, 0.002]],
		"noises": []},
	"hum": {"long": 0.55,
		"tones": [[0.0, 118.0, 132.0, 1.4, 0.22, 0.04], [0.0, 236.0, 248.0, 1.6, 0.1, 0.05]],
		"noises": [[0.0, 3.4, 0.08, 0.7, 0.04]]},
	"latch": {"long": 0.45,
		"tones": [[0.0, 220.0, 90.0, 12.0, 0.4, 0.001], [0.04, 880.0, 640.0, 16.0, 0.18, 0.001]],
		"noises": [[0.0, 40.0, 0.35, 0.25, 0.0]]},
	"flare": {"long": 0.9,
		"tones": [[0.0, 240.0, 180.0, 2.2, 0.08, 0.05]],
		"noises": [[0.0, 2.8, 0.22, 0.4, 0.06]]},
	"radio": {"long": 0.72,
		"tones": [[0.0, 920.0, 740.0, 6.0, 0.16, 0.01], [0.18, 1180.0, 860.0, 8.0, 0.12, 0.01], [0.38, 640.0, 420.0, 5.0, 0.1, 0.02]],
		"noises": [[0.0, 4.2, 0.28, 0.35, 0.02], [0.22, 6.0, 0.18, 0.4, 0.02]]},
	"crackle": {"long": 0.55,
		"tones": [[0.0, 180.0, 90.0, 4.5, 0.08, 0.02]],
		"noises": [[0.0, 5.5, 0.42, 0.22, 0.01], [0.12, 9.0, 0.28, 0.18, 0.01]]},
	"chime": {"long": 0.85,
		"tones": [[0.0, 660.0, 660.0, 3.2, 0.22, 0.01], [0.12, 880.0, 880.0, 3.0, 0.18, 0.01], [0.26, 1320.0, 990.0, 2.6, 0.14, 0.02]],
		"noises": []},
}

static var _made: Dictionary[String, AudioStreamWAV] = {}


static func cue(named: String) -> AudioStreamWAV:
	if not _made.has(named):
		_made[named] = _make(CUES[named])
	return _made[named]


static func _make(plan: Dictionary) -> AudioStreamWAV:
	var count := int(float(plan["long"]) * RATE)
	var wave := PackedFloat32Array()
	wave.resize(count)
	for tone: Array in plan["tones"]:
		var first := int(tone[0] * RATE)
		var fade := exp(-float(tone[3]) / RATE)
		var loud: float = tone[4]
		var swell := maxf(float(tone[5]) * RATE, 12.0)
		var pitch: float = tone[1]
		var slide := exp(-7.0 / RATE)
		var turn := 0.0
		for i in range(first, count):
			wave[i] += sin(turn) * loud * minf((i - first) / swell, 1.0)
			turn += TAU * pitch / RATE
			pitch = lerpf(tone[2], pitch, slide)
			loud *= fade
			if loud < 0.0004:
				break
	var dice := RandomNumberGenerator.new()
	dice.seed = 19
	for noise: Array in plan["noises"]:
		var first := int(noise[0] * RATE)
		var fade := exp(-float(noise[1]) / RATE)
		var loud: float = noise[2]
		var swell := maxf(float(noise[4]) * RATE, 1.0)
		var held := 0.0
		for i in range(first, count):
			held = lerpf(dice.randf_range(-1.0, 1.0), held, noise[3])
			wave[i] += held * loud * minf((i - first) / swell, 1.0)
			loud *= fade
			if loud < 0.0004:
				break
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		bytes.encode_s16(i * 2, int(tanh(wave[i]) * minf((count - i) / 220.0, 1.0) * 31000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = RATE
	made.data = bytes
	return made
