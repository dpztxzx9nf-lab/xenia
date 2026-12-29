extends RefCounted
## The sounds of the interactive props: a shot drum, its leak and its blast, the fuel pump, range
## steel and lamp glass.

const Box := preload("res://scripts/audio/sound_box.gd")

const CUES := {
	"clank": "clang",
	"steel_ring": "plate_ring",
	"steel_ding": "plate_ding",
	"hiss": "hiss",
	"boom": "boom",
	"pump": "pump",
	"glug": "glug",
	"glass": "bulb",
}


static func cue(name: String) -> AudioStreamWAV:
	return Box.take(CUES[name])
