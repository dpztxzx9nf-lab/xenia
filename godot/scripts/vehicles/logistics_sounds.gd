extends RefCounted
## The sounds of keeping a vehicle going, made in code like the ones in prop_sounds.gd: an engine
## missing a beat, fuel poured from a can, a ratchet on a bolt, and a lid opening and closing.

const Maker := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")

const CUES := {
	"sputter": {"long": 0.42,
		"tones": [[0.0, 96.0, 52.0, 17.0, 0.55, 0.002], [0.13, 82.0, 46.0, 20.0, 0.42, 0.002]],
		"noises": [[0.0, 24.0, 1.1, 0.88, 0.002], [0.13, 30.0, 0.8, 0.86, 0.002], [0.0, 70.0, 0.3, 0.3, 0.0]]},
	"pour": {"long": 1.5,
		"tones": [[0.05, 330.0, 420.0, 7.0, 0.12, 0.03], [0.3, 300.0, 450.0, 7.0, 0.13, 0.03], [0.56, 350.0, 500.0, 7.0, 0.12, 0.03], [0.82, 380.0, 560.0, 7.0, 0.11, 0.03], [1.06, 430.0, 640.0, 8.0, 0.1, 0.03]],
		"noises": [[0.0, 1.6, 0.3, 0.72, 0.12], [0.0, 70.0, 0.4, 0.3, 0.0]]},
	"repair": {"long": 1.1,
		"tones": [[0.0, 1480.0, 1470.0, 60.0, 0.16, 0.0], [0.86, 520.0, 512.0, 18.0, 0.24, 0.001], [0.86, 1390.0, 1385.0, 24.0, 0.12, 0.001]],
		"noises": [[0.0, 130.0, 0.4, 0.2, 0.0], [0.08, 130.0, 0.4, 0.2, 0.0], [0.16, 130.0, 0.4, 0.2, 0.0], [0.24, 130.0, 0.4, 0.2, 0.0], [0.46, 130.0, 0.4, 0.2, 0.0], [0.54, 130.0, 0.4, 0.2, 0.0], [0.62, 130.0, 0.4, 0.2, 0.0], [0.86, 60.0, 0.5, 0.5, 0.0]]},
	"trunk": {"long": 0.5,
		"tones": [[0.0, 900.0, 880.0, 60.0, 0.14, 0.0], [0.1, 142.0, 98.0, 18.0, 0.45, 0.002]],
		"noises": [[0.0, 120.0, 0.45, 0.25, 0.0], [0.1, 40.0, 0.8, 0.8, 0.002]]},
}

static var _made: Dictionary[String, AudioStreamWAV] = {}


static func cue(name: String) -> AudioStreamWAV:
	if not _made.has(name):
		_made[name] = Maker._make(CUES[name])
	return _made[name]
