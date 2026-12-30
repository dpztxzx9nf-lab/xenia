extends RefCounted
## The ride of the pod, the air it pushes through the tube, and its door.

const Box := preload("res://scripts/audio/sound_box.gd")

const CUES := {
	"hum": "pod_ride",
	"whoosh": "pod_pass",
	"door": "pod_door",
}


static func cue(name: String) -> AudioStreamWAV:
	return Box.take(CUES[name])


static func ready_all() -> void:
	for name: String in CUES:
		cue(name)
