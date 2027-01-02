extends RefCounted
## The sounds of the kick and the smash.

const Box := preload("res://scripts/audio/sound_box.gd")

const CUES := {
	"kick_whoosh": {"sound": "kick_whoosh", "db": -9.0, "reach": 18.0},
	"kick_thud": {"sound": "kick_thud", "db": -2.2, "reach": 32.0},
	"smash_flesh": {"sound": "smash_flesh", "db": -1.2, "reach": 36.0},
	"smash_wood": {"sound": "smash_wood", "db": -1.2, "reach": 40.0},
	"smash_metal": {"sound": "smash_metal", "db": -2.2, "reach": 46.0},
	"clang": {"sound": "clang", "db": -6.0, "reach": 34.0},
	"ready": {"sound": "ready", "db": -15.0, "reach": 8.0},
	"wall_slam": {"sound": "wall_slam", "db": -2.0, "reach": 40.0},
	"crunch": {"sound": "crunch", "db": -5.0, "reach": 26.0},
	"heavy_thud": {"sound": "heavy_thud", "db": -3.5, "reach": 32.0},
}


static func cue(name: String) -> AudioStreamWAV:
	return Box.take(CUES[name]["sound"])


static func play(name: String, at: Vector3) -> void:
	if not WorldSfx.silent:
		WorldSfx.play_made(cue(name), at, CUES[name]["db"], CUES[name]["reach"], 6.0)
