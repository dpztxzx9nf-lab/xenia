extends RefCounted
## The sounds of keeping a vehicle going: an engine missing a beat, fuel poured from a can, a
## ratchet on a bolt, and a lid opening and closing.

const Box := preload("res://scripts/audio/sound_box.gd")

const CUES := {
	"sputter": "sputter",
	"pour": "pour",
	"repair": "repair",
	"trunk": "trunk",
	"pop": "tire_pop",
	"rim": "rim",
	"wrench": "wrench",
}


static func cue(name: String) -> AudioStreamWAV:
	return Box.take(CUES[name])
