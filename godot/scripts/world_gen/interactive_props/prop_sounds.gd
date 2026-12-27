extends RefCounted
## The sounds of the interactive props, made from swept tones and dulled noise when the world
## loads: a shot drum, its leak and its blast, the fuel pump and its chime, and lamp glass.

const RATE := 22050

## Tones are [start, pitch, end pitch, how fast it fades, loudness, seconds to swell].
## Noises are [start, how fast it fades, loudness, how dull from 0 to 1, seconds to swell].
const CUES := {
	"clank": {"long": 0.5,
		"tones": [[0.0, 412.0, 404.0, 13.0, 0.34, 0.001], [0.0, 1093.0, 1088.0, 19.0, 0.2, 0.001], [0.0, 1877.0, 1870.0, 30.0, 0.13, 0.001], [0.0, 150.0, 96.0, 26.0, 0.4, 0.001]],
		"noises": [[0.0, 90.0, 0.55, 0.2, 0.0]]},
	"steel_ring": {"long": 0.9,
		"tones": [[0.0, 1480.0, 1476.0, 6.5, 0.3, 0.0], [0.0, 2715.0, 2709.0, 8.5, 0.22, 0.0], [0.0, 4390.0, 4382.0, 12.0, 0.13, 0.0], [0.0, 6120.0, 6110.0, 18.0, 0.07, 0.0], [0.0, 240.0, 170.0, 40.0, 0.3, 0.001]],
		"noises": [[0.0, 160.0, 0.6, 0.08, 0.0]]},
	"steel_ding": {"long": 1.1,
		"tones": [[0.0, 2349.0, 2347.0, 5.0, 0.36, 0.0], [0.0, 4698.0, 4692.0, 7.5, 0.18, 0.0], [0.0, 6480.0, 6470.0, 11.0, 0.12, 0.0], [0.0, 300.0, 210.0, 45.0, 0.2, 0.001]],
		"noises": [[0.0, 190.0, 0.5, 0.05, 0.0]]},
	"hiss": {"long": 1.3,
		"tones": [[0.0, 3100.0, 2300.0, 2.6, 0.025, 0.05]],
		"noises": [[0.0, 2.2, 0.26, 0.12, 0.04]]},
	"boom": {"long": 2.1,
		"tones": [[0.0, 118.0, 30.0, 2.9, 0.85, 0.002], [0.0, 62.0, 24.0, 2.1, 0.5, 0.004], [0.02, 233.0, 70.0, 14.0, 0.3, 0.001]],
		"noises": [[0.0, 42.0, 0.9, 0.25, 0.0], [0.0, 5.2, 2.2, 0.93, 0.004], [0.08, 1.9, 1.7, 0.975, 0.06]]},
	"pump": {"long": 2.1,
		"tones": [[0.0, 86.0, 104.0, 0.7, 0.2, 0.12], [0.0, 172.0, 208.0, 0.8, 0.12, 0.12], [0.0, 620.0, 930.0, 1.0, 0.03, 0.2],
			[1.3, 1318.5, 1318.5, 6.0, 0.24, 0.002], [1.45, 1568.0, 1568.0, 5.5, 0.24, 0.002], [1.6, 2093.0, 2093.0, 4.6, 0.26, 0.002], [1.6, 4186.0, 4186.0, 8.0, 0.05, 0.002]],
		"noises": [[0.0, 110.0, 0.5, 0.4, 0.0], [0.05, 1.7, 0.3, 0.8, 0.15], [1.2, 100.0, 0.45, 0.35, 0.0]]},
	"glug": {"long": 0.42,
		"tones": [[0.0, 92.0, 70.0, 8.0, 0.28, 0.01], [0.08, 148.0, 110.0, 10.0, 0.16, 0.01], [0.16, 64.0, 48.0, 9.0, 0.22, 0.008]],
		"noises": [[0.0, 18.0, 0.34, 0.55, 0.0], [0.12, 22.0, 0.22, 0.7, 0.0]]},
	"glass": {"long": 0.75,
		"tones": [[0.0, 3320.0, 3310.0, 22.0, 0.17, 0.0], [0.035, 4410.0, 4400.0, 18.0, 0.15, 0.0], [0.08, 2790.0, 2780.0, 16.0, 0.13, 0.0], [0.15, 5230.0, 5220.0, 15.0, 0.1, 0.0], [0.24, 3890.0, 3880.0, 14.0, 0.08, 0.0], [0.36, 4700.0, 4690.0, 16.0, 0.05, 0.0], [0.0, 118.0, 112.0, 11.0, 0.12, 0.01]],
		"noises": [[0.0, 34.0, 0.62, 0.05, 0.0], [0.07, 26.0, 0.26, 0.08, 0.0], [0.17, 20.0, 0.13, 0.05, 0.0]]},
}

static var _made: Dictionary[String, AudioStreamWAV] = {}


static func cue(name: String) -> AudioStreamWAV:
	if not _made.has(name):
		_made[name] = _make(CUES[name])
	return _made[name]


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
		# The pitch runs most of its way early on, as a struck or blown-out thing does.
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
	dice.seed = 41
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
		# Soft at the top, so the blast is full and never crackles, and to nothing at the end.
		bytes.encode_s16(i * 2, int(tanh(wave[i]) * minf((count - i) / 220.0, 1.0) * 31000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = RATE
	made.data = bytes
	return made
