extends RefCounted
## Thunder and rain. Air dulls what comes from far away, so there the crack is gone and only the
## roll is left. sound_box.gd has read them away from the main thread before any storm.

const Box := preload("res://scripts/audio/sound_box.gd")

const THUNDER := {"near": "thunder_near", "far": "thunder_far"}


static func cue(take: String) -> AudioStreamWAV:
	return Box.loop("rain_loop") if take == "rain" else Box.take(THUNDER[take])
