extends RefCounted
## The small sounds of sneaking, and of what is thrown to draw somebody off.

const Box := preload("res://scripts/audio/sound_box.gd")

const CUES := {
	"prone": {"sound": "prone", "db": -8.0, "reach": 10.0},
	"crawl": {"sound": "crawl", "db": -9.0, "reach": 8.0},
	"rock": {"sound": "rock", "db": -8.0, "reach": 22.0},
	"can": {"sound": "can", "db": -6.0, "reach": 28.0},
	"tick": {"sound": "tick", "db": -10.0, "reach": 26.0},
	"wind": {"sound": "wind_up", "db": -11.0, "reach": 12.0},
	"takedown": {"sound": "takedown", "db": -4.0, "reach": 16.0},
}


static func cue(name: String) -> AudioStreamWAV:
	return Box.take(CUES[name]["sound"])


static func play(name: String, at: Vector3) -> void:
	if WorldSfx.silent or not CUES.has(name):
		return
	var plan: Dictionary = CUES[name]
	WorldSfx.play_made(cue(name), at, float(plan.get("db", -8.0)), float(plan.get("reach", 20.0)), 6.0)
