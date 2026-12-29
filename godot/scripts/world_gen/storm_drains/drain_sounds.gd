extends RefCounted
## The sounds of the storm drains.

const Box := preload("res://scripts/audio/sound_box.gd")

const CUES := {
	"grate": "grate",
	"shut": "shut_iron",
	"glass": "bulb",
}


static func cue(name: String) -> AudioStreamWAV:
	return Box.loop("drain_loop") if name == "trickle" else Box.take(CUES[name])
