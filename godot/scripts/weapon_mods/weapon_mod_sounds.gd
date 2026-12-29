extends RefCounted
## The sounds of the weapon mods and of fitting them.

const Box := preload("res://scripts/audio/sound_box.gd")

const CUES := {
	"zap": {"sound": "zap", "db": -5.0, "reach": 40.0},
	"ignite": {"sound": "ignite", "db": -6.0, "reach": 34.0},
	"tear": {"sound": "tear", "db": -7.0, "reach": 24.0},
	"build": {"sound": "build", "db": -7.0, "reach": 18.0},
	"unroll": {"sound": "unroll", "db": -8.0, "reach": 14.0},
}


static func cue(name: String) -> AudioStreamWAV:
	return Box.take(CUES[name]["sound"])


static func play(name: String, at: Vector3) -> void:
	if not WorldSfx.silent:
		WorldSfx.play_made(cue(name), at, CUES[name]["db"], CUES[name]["reach"], 6.0)
