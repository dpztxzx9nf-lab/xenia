extends RefCounted
## The sounds of the kick and the smash, worked out from tones and noise the first time each is
## needed. The plans are written as in prop_sounds.gd, which also turns them into sound.

const Maker := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")

## Tones are [start, pitch, end pitch, how fast it fades, loudness, seconds to swell].
## Noises are [start, how fast it fades, loudness, how dull from 0 to 1, seconds to swell].
const CUES := {
	"kick_whoosh": {"long": 0.30, "db": -9.0, "reach": 18.0,
		"tones": [[0.0, 210.0, 90.0, 15.0, 0.10, 0.05]],
		"noises": [[0.0, 13.0, 0.9, 0.86, 0.07], [0.03, 20.0, 0.18, 0.4, 0.06]]},
	"kick_thud": {"long": 0.35, "db": -3.0, "reach": 30.0,
		"tones": [[0.0, 132.0, 52.0, 17.0, 0.9, 0.001], [0.0, 270.0, 150.0, 36.0, 0.3, 0.0]],
		"noises": [[0.0, 60.0, 0.9, 0.72, 0.0], [0.012, 34.0, 0.35, 0.5, 0.0]]},
	"smash_flesh": {"long": 0.50, "db": -2.0, "reach": 34.0,
		"tones": [[0.0, 112.0, 38.0, 13.0, 1.0, 0.001], [0.004, 340.0, 170.0, 40.0, 0.28, 0.0]],
		"noises": [[0.0, 46.0, 1.1, 0.62, 0.0], [0.018, 70.0, 0.8, 0.15, 0.0], [0.045, 60.0, 0.5, 0.2, 0.0], [0.06, 17.0, 0.35, 0.8, 0.01]]},
	"smash_wood": {"long": 0.55, "db": -2.0, "reach": 38.0,
		"tones": [[0.0, 186.0, 88.0, 16.0, 0.8, 0.0], [0.0, 520.0, 430.0, 30.0, 0.3, 0.0]],
		"noises": [[0.0, 55.0, 1.0, 0.35, 0.0], [0.03, 48.0, 0.7, 0.3, 0.0], [0.09, 40.0, 0.4, 0.45, 0.0]]},
	"smash_metal": {"long": 0.85, "db": -4.0, "reach": 45.0,
		"tones": [[0.0, 104.0, 60.0, 18.0, 0.7, 0.001], [0.0, 497.0, 489.0, 9.0, 0.30, 0.0], [0.0, 1318.0, 1310.0, 12.0, 0.18, 0.0], [0.0, 2741.0, 2730.0, 19.0, 0.10, 0.0]],
		"noises": [[0.0, 70.0, 0.9, 0.15, 0.0]]},
	"clang": {"long": 0.55, "db": -6.0, "reach": 34.0,
		"tones": [[0.0, 760.0, 744.0, 15.0, 0.32, 0.0], [0.0, 1887.0, 1874.0, 20.0, 0.22, 0.0], [0.0, 3420.0, 3400.0, 30.0, 0.12, 0.0], [0.0, 170.0, 90.0, 28.0, 0.4, 0.0]],
		"noises": [[0.0, 95.0, 0.7, 0.05, 0.0]]},
	"ready": {"long": 0.16, "db": -15.0, "reach": 8.0,
		"tones": [[0.0, 196.0, 262.0, 30.0, 0.4, 0.012]],
		"noises": [[0.0, 60.0, 0.4, 0.75, 0.01]]},
	"wall_slam": {"long": 0.60, "db": -2.0, "reach": 40.0,
		"tones": [[0.0, 92.0, 34.0, 11.0, 1.0, 0.001], [0.01, 210.0, 120.0, 30.0, 0.3, 0.0]],
		"noises": [[0.0, 32.0, 1.2, 0.80, 0.0], [0.03, 52.0, 0.6, 0.3, 0.0], [0.12, 12.0, 0.25, 0.7, 0.03]]},
	"crunch": {"long": 0.28, "db": -5.0, "reach": 26.0,
		"tones": [[0.0, 148.0, 62.0, 22.0, 0.7, 0.0], [0.006, 410.0, 180.0, 48.0, 0.22, 0.0]],
		"noises": [[0.0, 72.0, 1.0, 0.42, 0.0], [0.014, 90.0, 0.55, 0.18, 0.0]]},
	"heavy_thud": {"long": 0.32, "db": -3.5, "reach": 32.0,
		"tones": [[0.0, 98.0, 36.0, 14.0, 0.95, 0.001], [0.006, 240.0, 110.0, 32.0, 0.28, 0.0]],
		"noises": [[0.0, 50.0, 1.05, 0.58, 0.0], [0.016, 78.0, 0.45, 0.22, 0.0]]},
}

static var _made: Dictionary[String, AudioStreamWAV] = {}


static func cue(name: String) -> AudioStreamWAV:
	if not _made.has(name):
		_made[name] = Maker._make(CUES[name])
	return _made[name]


static func play(name: String, at: Vector3) -> void:
	if not WorldSfx.silent:
		WorldSfx.play_made(cue(name), at, CUES[name]["db"], CUES[name]["reach"], 6.0)
