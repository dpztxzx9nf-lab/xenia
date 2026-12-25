extends RefCounted
## The cash-drawer chime and the wall-safe crack, worked out from tones when the world loads.

const Maker := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")

const CUES := {
	"cash_drawer": {"long": 0.55,
		"tones": [[0.0, 1860.0, 1840.0, 28.0, 0.22, 0.0], [0.04, 2480.0, 2460.0, 32.0, 0.16, 0.0], [0.09, 1320.0, 1180.0, 14.0, 0.18, 0.0], [0.16, 420.0, 280.0, 18.0, 0.28, 0.001]],
		"noises": [[0.0, 70.0, 0.35, 0.25, 0.0], [0.12, 40.0, 0.45, 0.45, 0.0]]},
	"safe_crack": {"long": 0.7,
		"tones": [[0.0, 210.0, 140.0, 16.0, 0.45, 0.001], [0.08, 980.0, 960.0, 22.0, 0.14, 0.0], [0.18, 1640.0, 1620.0, 26.0, 0.12, 0.0], [0.28, 520.0, 360.0, 12.0, 0.2, 0.0]],
		"noises": [[0.0, 50.0, 0.55, 0.35, 0.0], [0.22, 28.0, 0.4, 0.55, 0.0]]},
}

static var _made: Dictionary[String, AudioStreamWAV] = {}


static func cue(name: String) -> AudioStreamWAV:
	if not _made.has(name):
		_made[name] = Maker._make(CUES[name])
	return _made[name]
