extends RefCounted
## Grounded stealth cues, worked out from tones and noise the first time each is needed.

const Maker := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")

const CUES := {
	"prone": {"long": 0.28, "db": -12.0, "reach": 10.0,
		"tones": [[0.0, 90.0, 48.0, 16.0, 0.35, 0.02]],
		"noises": [[0.0, 18.0, 0.55, 0.82, 0.04]]},
	"crawl": {"long": 0.16, "db": -16.0, "reach": 8.0,
		"tones": [],
		"noises": [[0.0, 22.0, 0.4, 0.88, 0.02]]},
	"rock": {"long": 0.22, "db": -8.0, "reach": 22.0,
		"tones": [[0.0, 240.0, 110.0, 28.0, 0.28, 0.0]],
		"noises": [[0.0, 40.0, 0.7, 0.55, 0.0]]},
	"can": {"long": 0.42, "db": -6.0, "reach": 28.0,
		"tones": [[0.0, 980.0, 740.0, 14.0, 0.32, 0.0], [0.04, 1860.0, 1420.0, 18.0, 0.18, 0.0]],
		"noises": [[0.0, 36.0, 0.55, 0.28, 0.0]]},
	"tick": {"long": 0.08, "db": -10.0, "reach": 26.0,
		"tones": [[0.0, 2100.0, 1980.0, 80.0, 0.28, 0.0]],
		"noises": [[0.0, 90.0, 0.22, 0.2, 0.0]]},
	"wind": {"long": 0.35, "db": -11.0, "reach": 12.0,
		"tones": [[0.0, 420.0, 680.0, 8.0, 0.22, 0.04]],
		"noises": [[0.0, 12.0, 0.3, 0.5, 0.05]]},
	"takedown": {"long": 0.38, "db": -4.0, "reach": 16.0,
		"tones": [[0.0, 118.0, 46.0, 14.0, 0.7, 0.0], [0.02, 260.0, 90.0, 22.0, 0.22, 0.0]],
		"noises": [[0.0, 28.0, 0.85, 0.7, 0.0], [0.03, 40.0, 0.4, 0.35, 0.0]]},
}

static var _made: Dictionary[String, AudioStreamWAV] = {}


static func cue(name: String) -> AudioStreamWAV:
	if not _made.has(name):
		_made[name] = Maker._make(CUES[name])
	return _made[name]


static func play(name: String, at: Vector3) -> void:
	if WorldSfx.silent or not CUES.has(name):
		return
	var plan: Dictionary = CUES[name]
	WorldSfx.play_made(cue(name), at, float(plan.get("db", -8.0)), float(plan.get("reach", 20.0)), 6.0)
