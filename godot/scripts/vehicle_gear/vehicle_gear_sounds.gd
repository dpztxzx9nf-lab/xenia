extends RefCounted
## Winch motor, cable snap, ram crunch and the floodlight click.

const Box := preload("res://scripts/audio/sound_box.gd")

const CUES := {
	"hook": "hook",
	"reel": "reel",
	"snap": "cable_snap",
	"crunch": "car_crunch",
	"click": "click",
	"weld": "weld",
}


static func cue(name: String) -> AudioStreamWAV:
	return Box.take(CUES[name])


static func play(host: Node, name: String, at: Vector3, db := -6.0) -> void:
	if host == null or not host.is_inside_tree():
		return
	var voice := AudioStreamPlayer3D.new()
	voice.stream = cue(name)
	voice.volume_db = db
	voice.max_distance = 48.0
	voice.unit_size = 8.0
	host.add_child(voice)
	voice.global_position = at
	voice.finished.connect(voice.queue_free)
	voice.play()
	if name == "crunch" and host.get_tree() and host.get_tree().root:
		var sfx: Variant = host.get_node_or_null(^"/root/WorldSfx")
		if sfx != null and sfx.has_method("play_3d"):
			sfx.play_3d("impact_steel", at, -4.0, 56.0, 10.0)
