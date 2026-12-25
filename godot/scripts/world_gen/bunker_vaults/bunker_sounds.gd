extends RefCounted
## The sounds of a bunker, worked out from tones and noise as in break_sounds.gd.

const Maker := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")

const CUES := {
	"breaker": {"long": 1.1,
		"tones": [[0.0, 96.0, 58.0, 13.0, 0.95, 0.001], [0.0, 640.0, 590.0, 32.0, 0.3, 0.001], [0.03, 1850.0, 1800.0, 60.0, 0.2, 0.001], [0.05, 100.0, 100.0, 3.2, 0.36, 0.06], [0.05, 200.0, 200.0, 3.6, 0.18, 0.06], [0.05, 300.0, 300.0, 5.0, 0.08, 0.06]],
		"noises": [[0.0, 60.0, 1.0, 0.45, 0.0], [0.02, 26.0, 0.4, 0.05, 0.0]]},
	"hatch": {"long": 1.3,
		"tones": [[0.0, 70.0, 92.0, 2.4, 0.4, 0.12], [0.0, 212.0, 260.0, 3.2, 0.13, 0.1], [0.92, 84.0, 52.0, 14.0, 0.9, 0.001]],
		"noises": [[0.0, 2.6, 0.24, 0.75, 0.1], [0.92, 34.0, 0.8, 0.65, 0.0]]},
	"klaxon": {"long": 0.78,
		"tones": [[0.0, 392.0, 415.0, 0.6, 0.42, 0.03], [0.0, 784.0, 830.0, 0.8, 0.27, 0.03], [0.0, 1176.0, 1245.0, 1.0, 0.16, 0.03], [0.0, 398.0, 421.0, 0.6, 0.3, 0.03]],
		"noises": [[0.0, 1.5, 0.05, 0.4, 0.05]]},
	"bolt": {"long": 0.7,
		"tones": [[0.0, 74.0, 60.0, 9.0, 0.6, 0.02], [0.3, 132.0, 72.0, 16.0, 0.8, 0.001], [0.3, 905.0, 890.0, 26.0, 0.16, 0.001]],
		"noises": [[0.0, 5.0, 0.35, 0.3, 0.05], [0.3, 42.0, 0.7, 0.6, 0.0]]},
	"vault": {"long": 3.0,
		"tones": [[0.0, 44.0, 52.0, 0.7, 0.55, 0.3], [0.0, 88.0, 101.0, 0.9, 0.25, 0.3], [2.55, 62.0, 36.0, 7.0, 1.0, 0.001], [2.55, 330.0, 318.0, 11.0, 0.18, 0.001]],
		"noises": [[0.0, 0.7, 0.3, 0.82, 0.3], [0.0, 3.4, 0.4, 0.15, 0.02], [2.55, 20.0, 0.9, 0.7, 0.0]]},
	"trip": {"long": 0.9,
		"tones": [[0.0, 210.0, 60.0, 5.0, 0.5, 0.001], [0.0, 100.0, 34.0, 3.0, 0.5, 0.001]],
		"noises": [[0.0, 40.0, 0.7, 0.4, 0.0]]},
}

static var _made: Dictionary[String, AudioStreamWAV] = {}


static func cue(name: String) -> AudioStreamWAV:
	if not _made.has(name):
		_made[name] = _loop_hum() if name == "hum" else Maker._make(CUES[name])
	return _made[name]


## A generator turning over, a whole number of waves long so that it never clicks.
static func _loop_hum() -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	data.resize(rate * 2)
	for i in rate:
		var t := float(i) / rate
		var wave := sin(TAU * 50.0 * t) * 0.4 + sin(TAU * 100.0 * t) * 0.24 + sin(TAU * 149.0 * t) * 0.1
		wave *= 0.86 + 0.14 * sin(TAU * 12.0 * t)
		data.encode_s16(i * 2, int(wave * 24000.0))
	var hum := AudioStreamWAV.new()
	hum.format = AudioStreamWAV.FORMAT_16_BITS
	hum.mix_rate = rate
	hum.data = data
	hum.loop_mode = AudioStreamWAV.LOOP_FORWARD
	hum.loop_end = rate
	return hum
