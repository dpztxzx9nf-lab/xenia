extends RefCounted
## The sounds of the loot crates: latches and lid, the lid going down, and what each kind of find
## sounds like as it goes into a pocket, a pouch or over a shoulder.

const Box := preload("res://scripts/audio/sound_box.gd")

const CUES := {
	"open": "crate_open",
	"close": "crate_close",
	"ammo": "got_ammo",
	"armor": "got_armor",
	"med": "got_med",
	"weapon": "got_weapon",
}


static func cue(name: String) -> AudioStreamWAV:
	return Box.take(CUES[name])
