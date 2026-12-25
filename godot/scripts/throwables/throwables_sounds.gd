extends RefCounted
## The sounds of the gadgets, worked out from tones and noise when the world loads. The plans
## are written as in prop_sounds.gd, which also turns them into sound.

const Maker := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")
const BreakCues := preload("res://scripts/world_gen/no_fake_props/break_sounds.gd")

## Tones are [start, pitch, end pitch, how fast it fades, loudness, seconds to swell].
## Noises are [start, how fast it fades, loudness, how dull from 0 to 1, seconds to swell].
const CUES := {
	"pin": {"long": 0.3,
		"tones": [[0.0, 3900.0, 3860.0, 40.0, 0.26, 0.0], [0.07, 2450.0, 2420.0, 46.0, 0.22, 0.0], [0.07, 5300.0, 5280.0, 60.0, 0.1, 0.0]],
		"noises": [[0.0, 140.0, 0.4, 0.1, 0.0], [0.07, 120.0, 0.35, 0.2, 0.0]]},
	"clink": {"long": 0.28,
		"tones": [[0.0, 1240.0, 1210.0, 26.0, 0.3, 0.0], [0.0, 2890.0, 2870.0, 38.0, 0.16, 0.0], [0.0, 210.0, 130.0, 40.0, 0.35, 0.0]],
		"noises": [[0.0, 110.0, 0.45, 0.35, 0.0]]},
	"tick": {"long": 0.09,
		"tones": [[0.0, 2150.0, 2100.0, 90.0, 0.34, 0.0], [0.0, 980.0, 960.0, 110.0, 0.2, 0.0]],
		"noises": [[0.0, 260.0, 0.3, 0.15, 0.0]]},
	"bang": {"long": 1.7,
		"tones": [[0.0, 164.0, 36.0, 4.6, 0.95, 0.001], [0.0, 74.0, 27.0, 3.0, 0.55, 0.002], [0.0, 610.0, 120.0, 26.0, 0.3, 0.0]],
		"noises": [[0.0, 60.0, 1.4, 0.05, 0.0], [0.0, 9.0, 1.9, 0.85, 0.002], [0.12, 2.8, 1.3, 0.96, 0.05]]},
	"ignite": {"long": 1.0,
		"tones": [[0.0, 96.0, 52.0, 5.0, 0.35, 0.05]],
		"noises": [[0.0, 3.6, 0.9, 0.86, 0.09], [0.03, 9.0, 0.35, 0.35, 0.05]]},
	"stick": {"long": 0.22,
		"tones": [[0.0, 190.0, 92.0, 38.0, 0.6, 0.0], [0.04, 1700.0, 1680.0, 80.0, 0.12, 0.0]],
		"noises": [[0.0, 70.0, 0.6, 0.72, 0.0]]},
	"beep": {"long": 0.13,
		"tones": [[0.0, 2349.0, 2349.0, 14.0, 0.2, 0.004], [0.0, 4698.0, 4698.0, 24.0, 0.04, 0.004]],
		"noises": []},
	"click": {"long": 0.16,
		"tones": [[0.0, 1500.0, 1450.0, 70.0, 0.3, 0.0], [0.06, 1050.0, 1020.0, 70.0, 0.26, 0.0]],
		"noises": [[0.0, 200.0, 0.4, 0.2, 0.0], [0.06, 200.0, 0.35, 0.3, 0.0]]},
	"plant": {"long": 0.45,
		"tones": [[0.0, 240.0, 150.0, 30.0, 0.5, 0.0], [0.2, 260.0, 160.0, 30.0, 0.5, 0.0], [0.33, 820.0, 1130.0, 18.0, 0.12, 0.02]],
		"noises": [[0.0, 60.0, 0.6, 0.6, 0.0], [0.2, 60.0, 0.6, 0.6, 0.0]]},
	"snap": {"long": 0.4,
		"tones": [[0.0, 1320.0, 640.0, 17.0, 0.34, 0.0], [0.0, 2710.0, 1500.0, 24.0, 0.16, 0.0]],
		"noises": [[0.0, 160.0, 0.7, 0.05, 0.0]]},
	"pop": {"long": 1.2,
		"tones": [[0.0, 240.0, 70.0, 16.0, 0.7, 0.0], [0.05, 900.0, 2300.0, 4.0, 0.08, 0.05]],
		"noises": [[0.0, 50.0, 1.1, 0.4, 0.0], [0.04, 3.2, 0.5, 0.12, 0.03]]},
	"alarm": {"long": 0.62,
		"tones": [[0.0, 988.0, 988.0, 7.0, 0.24, 0.004], [0.16, 1319.0, 1319.0, 7.0, 0.24, 0.004], [0.32, 988.0, 988.0, 7.0, 0.22, 0.004], [0.46, 1319.0, 1319.0, 9.0, 0.22, 0.004]],
		"noises": []},
}
const BORROWED := {"boom": Maker, "glass": BreakCues}
const LOOPS: Array[String] = ["crackle", "hiss"]
## Loudness, how far it carries, and how large it sounds.
const VOLUMES := {
	"pin": [-12.0, 16.0, 4.0], "clink": [-9.0, 34.0, 6.0], "tick": [-13.0, 20.0, 4.0], "bang": [3.0, 280.0, 24.0],
	"boom": [4.0, 320.0, 26.0], "glass": [-2.0, 80.0, 10.0], "ignite": [-2.0, 60.0, 10.0], "stick": [-9.0, 22.0, 5.0],
	"beep": [-20.0, 16.0, 3.5], "click": [-10.0, 16.0, 5.0], "plant": [-8.0, 26.0, 6.0], "snap": [-4.0, 60.0, 9.0], "pop": [0.0, 130.0, 14.0],
}

static var _loops: Dictionary[String, AudioStreamWAV] = {}


static func cue(name: String) -> AudioStreamWAV:
	if BORROWED.has(name):
		return BORROWED[name].cue(name)
	if not Maker._made.has("gadget_" + name):
		Maker._made["gadget_" + name] = Maker._make(CUES[name])
	return Maker._made["gadget_" + name]


## A second and a half of burning, without a seam: a low roar with snaps in it, or a flare's hiss.
static func loop(name: String) -> AudioStreamWAV:
	if _loops.has(name):
		return _loops[name]
	var count := int(Maker.RATE * 1.5)
	var lap := 2200
	var dice := RandomNumberGenerator.new()
	dice.seed = 23
	var fire := name == "crackle"
	var raw := PackedFloat32Array()
	raw.resize(count + lap)
	var low := 0.0
	var snap := 0.0
	for i in raw.size():
		var noise := dice.randf_range(-1.0, 1.0)
		low = lerpf(noise, low, 0.965 if fire else 0.82)
		if dice.randf() < (0.0011 if fire else 0.0004):
			snap = dice.randf_range(0.35, 0.95)
		snap *= 0.985
		raw[i] = low * (1.5 if fire else 0.0) + (noise - low) * (0.02 if fire else 0.34) + noise * snap * 0.55
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		var value := raw[i] if i >= lap else lerpf(raw[count + i], raw[i], float(i) / lap)
		bytes.encode_s16(i * 2, int(tanh(value) * 30000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = Maker.RATE
	made.data = bytes
	made.loop_mode = AudioStreamWAV.LOOP_FORWARD
	made.loop_end = count
	_loops[name] = made
	return made


## A voice that keeps going for as long as something burns, or null where there is no sound.
static func burning(name: String, loud: float, reach: float) -> AudioStreamPlayer3D:
	if WorldSfx.silent:
		return null
	var voice := AudioStreamPlayer3D.new()
	voice.stream = loop(name)
	voice.bus = WorldSfx.effects_bus()
	voice.volume_db = loud
	voice.max_distance = reach
	voice.unit_size = 7.0
	voice.autoplay = true
	return voice
