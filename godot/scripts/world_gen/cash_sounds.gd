extends RefCounted
## The cash drawer and the wall safe.

const Box := preload("res://scripts/audio/sound_box.gd")

const CUES := {
	"cash_drawer": "cash_drawer",
	"safe_crack": "safe",
}


static func cue(name: String) -> AudioStreamWAV:
	return Box.take(CUES[name])
