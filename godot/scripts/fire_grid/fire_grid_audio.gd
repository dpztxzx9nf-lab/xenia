extends Node3D
## The sounds of spreading fire and of the substations: a few voices that play one-shot cues, and
## the loops that burn and hum. Everything is worked out from tones and noise when the world
## loads, by the same maker as the other props' sounds.

const Maker := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")
const Burning := preload("res://scripts/throwables/throwables_sounds.gd")

## Tones are [start, pitch, end pitch, how fast it fades, loudness, seconds to swell].
## Noises are [start, how fast it fades, loudness, how dull from 0 to 1, seconds to swell].
const CUES := {
	"whoosh": {"long": 0.9,
		"tones": [[0.0, 92.0, 48.0, 5.0, 0.3, 0.06]],
		"noises": [[0.0, 4.2, 0.85, 0.88, 0.12], [0.05, 9.0, 0.25, 0.4, 0.06]]},
	"arc": {"long": 0.42,
		"tones": [[0.0, 120.0, 120.0, 9.0, 0.3, 0.0], [0.0, 2400.0, 1900.0, 26.0, 0.1, 0.0]],
		"noises": [[0.0, 48.0, 0.8, 0.05, 0.0], [0.08, 60.0, 0.6, 0.08, 0.0], [0.17, 42.0, 0.55, 0.1, 0.0]]},
	"trip": {"long": 2.2,
		"tones": [[0.0, 150.0, 34.0, 4.2, 0.9, 0.001], [0.0, 68.0, 26.0, 2.8, 0.5, 0.002], [0.1, 240.0, 38.0, 2.2, 0.24, 0.02], [0.1, 480.0, 76.0, 3.0, 0.1, 0.02]],
		"noises": [[0.0, 55.0, 1.3, 0.05, 0.0], [0.0, 7.0, 1.5, 0.86, 0.002], [0.14, 14.0, 0.4, 0.15, 0.0]]},
	"power_up": {"long": 1.7,
		"tones": [[0.0, 190.0, 88.0, 32.0, 0.6, 0.0], [0.08, 40.0, 120.0, 1.7, 0.34, 0.35], [0.08, 80.0, 240.0, 2.2, 0.16, 0.4]],
		"noises": [[0.0, 90.0, 0.8, 0.4, 0.0], [0.1, 22.0, 0.3, 0.1, 0.0]]},
	"lever": {"long": 0.45,
		"tones": [[0.0, 210.0, 120.0, 28.0, 0.6, 0.0], [0.09, 640.0, 600.0, 34.0, 0.2, 0.0]],
		"noises": [[0.0, 80.0, 0.8, 0.5, 0.0], [0.09, 110.0, 0.6, 0.25, 0.0]]},
	"relay_on": {"long": 1.0,
		"tones": [[0.0, 172.0, 74.0, 24.0, 0.8, 0.0], [0.0, 96.0, 52.0, 13.0, 0.5, 0.001], [0.05, 610.0, 560.0, 40.0, 0.16, 0.0], [0.09, 100.0, 120.0, 3.6, 0.14, 0.05], [0.09, 200.0, 240.0, 4.4, 0.07, 0.05]],
		"noises": [[0.0, 85.0, 1.0, 0.45, 0.0], [0.05, 120.0, 0.5, 0.2, 0.0], [0.2, 60.0, 0.12, 0.05, 0.0], [0.34, 60.0, 0.14, 0.05, 0.0], [0.47, 60.0, 0.10, 0.05, 0.0]]},
	"relay_off": {"long": 0.8,
		"tones": [[0.0, 150.0, 48.0, 19.0, 0.95, 0.0], [0.0, 82.0, 36.0, 9.0, 0.55, 0.001], [0.03, 460.0, 390.0, 36.0, 0.18, 0.0], [0.02, 120.0, 44.0, 6.5, 0.16, 0.0]],
		"noises": [[0.0, 75.0, 1.1, 0.5, 0.0], [0.035, 110.0, 0.55, 0.25, 0.0]]},
	"mend": {"long": 0.6,
		"tones": [[0.0, 880.0, 860.0, 30.0, 0.22, 0.0], [0.16, 990.0, 970.0, 30.0, 0.22, 0.0], [0.34, 1320.0, 1318.0, 12.0, 0.2, 0.002]],
		"noises": [[0.0, 120.0, 0.45, 0.2, 0.0], [0.16, 120.0, 0.45, 0.2, 0.0]]},
}
## Loudness, how far it carries, and how large it sounds.
const VOLUMES := {
	"whoosh": [-7.0, 60.0, 9.0], "arc": [-6.0, 70.0, 8.0], "trip": [4.0, 340.0, 26.0],
	"power_up": [-1.0, 140.0, 14.0], "lever": [-3.0, 50.0, 8.0], "mend": [-7.0, 26.0, 6.0],
	"relay_on": [1.0, 120.0, 14.0], "relay_off": [2.0, 120.0, 14.0],
}
const HUM_PITCH := 60.0

var played: Dictionary[String, int] = {}  # How often each cue was asked for.

var _voices: Array[AudioStreamPlayer3D] = []
var _next := 0

static var _hum: AudioStreamWAV


## A set of voices for these cues, made ready so that the first one costs nothing.
func setup(cues: Array[String], voices := 5) -> void:
	name = "FireGridAudio"
	if WorldSfx.silent:
		return
	for cue in cues:
		stream_of(cue)
	for i in voices:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = WorldSfx.effects_bus()
		add_child(voice)
		_voices.append(voice)


## `at` is a place in the scene.
func play(cue: String, at: Vector3, louder := 0.0) -> void:
	played[cue] = int(played.get(cue, 0)) + 1
	if _voices.is_empty() or not CUES.has(cue):
		return
	var voice := _voices[_next]
	_next = (_next + 1) % _voices.size()
	var plan: Array = VOLUMES[cue]
	voice.stream = stream_of(cue)
	voice.global_position = at
	voice.volume_db = float(plan[0]) + louder
	voice.max_distance = plan[1]
	voice.unit_size = plan[2]
	voice.pitch_scale = randf_range(0.94, 1.06)
	voice.play()


static func stream_of(cue: String) -> AudioStreamWAV:
	var key := "fire_grid_" + cue
	if not Maker._made.has(key):
		Maker._made[key] = Maker._make(CUES[cue])
	return Maker._made[key]


## A looping voice, "crackle" or "hum", that does not play yet. Null where nothing is heard.
static func loop_voice(what: String, volume: float, carries: float, size: float) -> AudioStreamPlayer3D:
	if WorldSfx.silent:
		return null
	var voice := AudioStreamPlayer3D.new()
	voice.bus = WorldSfx.effects_bus()
	voice.stream = hum() if what == "hum" else Burning.loop("crackle")
	voice.volume_db = volume
	voice.max_distance = carries
	voice.unit_size = size
	return voice


## One second of a big transformer. Every tone fits it a whole number of times, so it has no seam.
static func hum() -> AudioStreamWAV:
	if _hum:
		return _hum
	var count := Maker.RATE
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var turn := TAU * i / count
		var wave := 0.42 * sin(turn * HUM_PITCH) + 0.34 * sin(turn * HUM_PITCH * 2.0) + 0.16 * sin(turn * HUM_PITCH * 4.0 + 0.6) + 0.07 * sin(turn * HUM_PITCH * 6.0)
		wave *= 0.86 + 0.14 * sin(turn * 3.0)
		data.encode_s16(i * 2, int(clampf(wave, -1.0, 1.0) * 26000.0))
	_hum = AudioStreamWAV.new()
	_hum.format = AudioStreamWAV.FORMAT_16_BITS
	_hum.mix_rate = Maker.RATE
	_hum.data = data
	_hum.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_hum.loop_end = count
	return _hum
