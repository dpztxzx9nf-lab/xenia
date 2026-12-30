extends RefCounted
## Generator hum and start crank, crate latch, and the alarm and horn of a wave.

const Box := preload("res://scripts/audio/sound_box.gd")

const CUES := {
	"crank": "engine_start",
	"sting": "wave",
	"clear": "call_good",
	"latch": "latch",
	"alarm": "far_alarm",
	"reset": "engine_stop",
	"breaker": "breaker",
	"lift": "haul_up",
	"set_down": "heavy_thud",
	"pry": "steel",
	"burst": "shut_iron",
}


static func cue(named: String) -> AudioStreamWAV:
	return Box.loop("engine_loop") if named == "hum" else Box.take(CUES[named])
