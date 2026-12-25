extends RefCounted
## The sounds of the loot crates, made from a few struck tones and clicks when the world
## loads: the latch, lid and chime of a crate, the lid going down, and one for each pickup.

const RATE := 22050

## [start, pitch in Hz, how fast it fades, loudness] for each tone, then
## [start, how fast it fades, loudness, how dull from 0 to 1] for each click.
const CUES := {
	"open": {"long": 0.95,
		"tones": [[0.0, 1850.0, 60.0, 0.22], [0.09, 1420.0, 55.0, 0.2], [0.2, 660.0, 5.5, 0.2], [0.29, 990.0, 5.0, 0.22], [0.38, 1320.0, 4.6, 0.2], [0.38, 2640.0, 7.0, 0.05]],
		"clicks": [[0.0, 120.0, 0.55, 0.2], [0.09, 95.0, 0.5, 0.45], [0.12, 11.0, 0.13, 0.86]]},
	"close": {"long": 0.4,
		"tones": [[0.12, 165.0, 24.0, 0.45], [0.2, 1500.0, 60.0, 0.16]],
		"clicks": [[0.0, 14.0, 0.1, 0.86], [0.12, 60.0, 0.5, 0.7], [0.2, 130.0, 0.4, 0.2]]},
	"ammo": {"long": 0.42,
		"tones": [[0.0, 2350.0, 26.0, 0.16], [0.07, 2790.0, 24.0, 0.15], [0.14, 3130.0, 20.0, 0.14], [0.14, 880.0, 13.0, 0.16]],
		"clicks": [[0.0, 90.0, 0.5, 0.3], [0.07, 100.0, 0.4, 0.3], [0.14, 80.0, 0.42, 0.4]]},
	"armor": {"long": 0.55,
		"tones": [[0.0, 196.0, 17.0, 0.42], [0.05, 740.0, 9.0, 0.2], [0.14, 1109.0, 7.5, 0.2]],
		"clicks": [[0.0, 55.0, 0.5, 0.6]]},
	"med": {"long": 0.6,
		"tones": [[0.0, 784.0, 8.5, 0.28], [0.1, 1175.0, 7.0, 0.28], [0.1, 2350.0, 11.0, 0.05]],
		"clicks": [[0.0, 45.0, 0.16, 0.75]]},
	"weapon": {"long": 0.46,
		"tones": [[0.0, 310.0, 40.0, 0.3], [0.13, 420.0, 34.0, 0.32], [0.14, 1660.0, 28.0, 0.12]],
		"clicks": [[0.0, 70.0, 0.62, 0.45], [0.13, 60.0, 0.72, 0.35]]},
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
		var turn: float = TAU * tone[1] / RATE
		var fade := exp(-float(tone[2]) / RATE)
		var loud: float = tone[3]
		for i in range(first, count):
			wave[i] += sin(turn * (i - first)) * loud * minf((i - first) / 24.0, 1.0)
			loud *= fade
	var dice := RandomNumberGenerator.new()
	dice.seed = 77
	for click: Array in plan["clicks"]:
		var fade := exp(-float(click[1]) / RATE)
		var loud: float = click[2]
		var held := 0.0
		for i in range(int(click[0] * RATE), count):
			held = lerpf(dice.randf_range(-1.0, 1.0), held, click[3])
			wave[i] += held * loud
			loud *= fade
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		# The last few milliseconds go to nothing, so no cue ends on a click.
		bytes.encode_s16(i * 2, int(clampf(wave[i] * minf((count - i) / 220.0, 1.0), -1.0, 1.0) * 32000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = RATE
	made.data = bytes
	return made
