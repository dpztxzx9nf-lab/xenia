extends RefCounted
## Thunder and rain. Air dulls what comes from far away, so there the crack is gone and only the
## roll is left. Reading them takes a moment, so storm_audio.gd asks for it away from the main thread.

const Box := preload("res://scripts/audio/sound_box.gd")

const THUNDER := {"near": "thunder_near", "far": "thunder_far"}

static var _read := false


static func ready() -> bool:
	return _read


## Safe on another thread: nobody asks for any of them before ready().
static func make_all() -> void:
	for take: String in THUNDER:
		Box.takes(THUNDER[take])
	Box.loop("rain_loop")
	_read = true


static func cue(take: String) -> AudioStreamWAV:
	return Box.loop("rain_loop") if take == "rain" else Box.take(THUNDER[take])
