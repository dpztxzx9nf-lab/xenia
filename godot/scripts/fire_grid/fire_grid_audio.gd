extends Node3D
## The sounds of spreading fire and of the substations: a few voices that play one-shot cues, and
## the loops that burn and hum.

const Box := preload("res://scripts/audio/sound_box.gd")
const Burning := preload("res://scripts/throwables/throwables_sounds.gd")

const CUES := {
	"whoosh": "ignite",
	"arc": "arc",
	"trip": "trip",
	"power_up": "power_up",
	"lever": "lever",
	"relay_on": "relay_on",
	"relay_off": "relay_off",
	"mend": "mend",
}
## Loudness, how far it carries, and how large it sounds.
const VOLUMES := {
	"whoosh": [-7.0, 60.0, 9.0], "arc": [-6.0, 70.0, 8.0], "trip": [4.0, 340.0, 26.0],
	"power_up": [-1.0, 140.0, 14.0], "lever": [-3.0, 50.0, 8.0], "mend": [-7.0, 26.0, 6.0],
	"relay_on": [1.0, 120.0, 14.0], "relay_off": [2.0, 120.0, 14.0],
}

var played: Dictionary[String, int] = {}  # How often each cue was asked for.

var _voices: Array[AudioStreamPlayer3D] = []
var _next := 0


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
	return Box.take(CUES[cue])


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


## A big transformer.
static func hum() -> AudioStreamWAV:
	return Box.loop("mains_loop")
