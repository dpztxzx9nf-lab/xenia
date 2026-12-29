extends RefCounted
## The sounds of a bunker: its hatch, bolts, breaker, vault door, alarm and generator.

const Box := preload("res://scripts/audio/sound_box.gd")

const CUES := {
	"breaker": "breaker",
	"hatch": "hatch",
	"klaxon": "klaxon",
	"bolt": "bolt",
	"vault": "vault",
	"trip": "trip",
}


static func cue(name: String) -> AudioStreamWAV:
	return Box.loop("engine_big_loop") if name == "hum" else Box.take(CUES[name])
