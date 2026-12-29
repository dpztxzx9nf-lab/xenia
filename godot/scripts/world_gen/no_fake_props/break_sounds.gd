extends RefCounted
## The sounds of doors, glass, fences and lids.

const Box := preload("res://scripts/audio/sound_box.gd")

const CUES := {
	"door_open": "door_open",
	"door_shut": "door_shut",
	"door_bash": "door_bash",
	"door_burst": "door_burst",
	"glass": "glass",
	"splinter": "splinter",
	"knock": "knock",
	"locker": "locker",
	"toolbox": "toolbox",
	"dumpster": "dumpster",
	"flap": "flap",
	"switch": "switch",
	"bulb": "bulb",
}


static func cue(name: String) -> AudioStreamWAV:
	return Box.take(CUES[name])
