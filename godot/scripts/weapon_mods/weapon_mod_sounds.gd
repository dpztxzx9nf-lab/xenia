extends RefCounted
## The sounds of the weapon mods, worked out from tones and noise the first time each is needed.
## The plans are written as in prop_sounds.gd, which also turns them into sound.

const Maker := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")

## Tones are [start, pitch, end pitch, how fast it fades, loudness, seconds to swell].
## Noises are [start, how fast it fades, loudness, how dull from 0 to 1, seconds to swell].
const CUES := {
	"zap": {"long": 0.42, "db": -5.0, "reach": 40.0,
		"tones": [[0.0, 118.0, 104.0, 9.0, 0.45, 0.0], [0.0, 1760.0, 420.0, 26.0, 0.26, 0.0], [0.06, 2900.0, 700.0, 34.0, 0.18, 0.0], [0.13, 2300.0, 600.0, 38.0, 0.14, 0.0]],
		"noises": [[0.0, 58.0, 1.0, 0.05, 0.0], [0.06, 70.0, 0.8, 0.08, 0.0], [0.13, 60.0, 0.6, 0.1, 0.0]]},
	"ignite": {"long": 0.6, "db": -6.0, "reach": 34.0,
		"tones": [[0.0, 104.0, 58.0, 8.0, 0.35, 0.03]],
		"noises": [[0.0, 6.5, 0.9, 0.84, 0.05], [0.02, 14.0, 0.35, 0.35, 0.03]]},
	"tear": {"long": 0.32, "db": -7.0, "reach": 24.0,
		"tones": [[0.0, 180.0, 90.0, 26.0, 0.3, 0.0], [0.0, 1420.0, 1180.0, 34.0, 0.12, 0.0]],
		"noises": [[0.0, 24.0, 0.7, 0.4, 0.02], [0.07, 34.0, 0.6, 0.3, 0.01]]},
	"build": {"long": 0.62, "db": -7.0, "reach": 18.0,
		"tones": [[0.0, 1240.0, 1210.0, 30.0, 0.3, 0.0], [0.2, 1480.0, 1450.0, 30.0, 0.28, 0.0], [0.4, 860.0, 840.0, 20.0, 0.3, 0.0]],
		"noises": [[0.0, 90.0, 0.6, 0.3, 0.0], [0.2, 90.0, 0.6, 0.3, 0.0], [0.4, 60.0, 0.8, 0.4, 0.0]]},
	"unroll": {"long": 0.5, "db": -8.0, "reach": 14.0,
		"tones": [[0.24, 660.0, 660.0, 9.0, 0.16, 0.01], [0.32, 990.0, 990.0, 9.0, 0.16, 0.01]],
		"noises": [[0.0, 9.0, 0.5, 0.3, 0.08], [0.1, 18.0, 0.35, 0.15, 0.03]]},
}

static var _made: Dictionary[String, AudioStreamWAV] = {}


static func cue(name: String) -> AudioStreamWAV:
	if not _made.has(name):
		_made[name] = Maker._make(CUES[name])
	return _made[name]


static func play(name: String, at: Vector3) -> void:
	if not WorldSfx.silent:
		WorldSfx.play_made(cue(name), at, CUES[name]["db"], CUES[name]["reach"], 6.0)
