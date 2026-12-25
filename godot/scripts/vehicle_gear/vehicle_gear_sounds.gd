extends RefCounted
## Winch motor, cable snap, ram crunch and the floodlight click, made in code.

const Maker := preload("res://scripts/world_gen/interactive_props/prop_sounds.gd")

const CUES := {
	"hook": {"long": 0.28,
		"tones": [[0.0, 620.0, 410.0, 18.0, 0.28, 0.001], [0.0, 180.0, 120.0, 22.0, 0.34, 0.001]],
		"noises": [[0.0, 70.0, 0.42, 0.25, 0.0]]},
	"reel": {"long": 0.55,
		"tones": [[0.0, 92.0, 118.0, 1.4, 0.22, 0.04], [0.0, 184.0, 230.0, 1.6, 0.1, 0.04]],
		"noises": [[0.0, 8.0, 0.18, 0.55, 0.02]]},
	"snap": {"long": 0.42,
		"tones": [[0.0, 880.0, 220.0, 14.0, 0.32, 0.001], [0.02, 140.0, 70.0, 16.0, 0.4, 0.001]],
		"noises": [[0.0, 48.0, 0.7, 0.18, 0.0]]},
	"crunch": {"long": 0.48,
		"tones": [[0.0, 210.0, 90.0, 12.0, 0.5, 0.001], [0.0, 740.0, 310.0, 20.0, 0.22, 0.001], [0.04, 1480.0, 900.0, 28.0, 0.12, 0.0]],
		"noises": [[0.0, 36.0, 0.85, 0.22, 0.0], [0.03, 55.0, 0.4, 0.15, 0.0]]},
	"click": {"long": 0.16,
		"tones": [[0.0, 1240.0, 980.0, 40.0, 0.18, 0.0]],
		"noises": [[0.0, 90.0, 0.22, 0.2, 0.0]]},
	"weld": {"long": 0.7,
		"tones": [[0.0, 160.0, 140.0, 4.0, 0.2, 0.02], [0.2, 980.0, 960.0, 18.0, 0.12, 0.0]],
		"noises": [[0.0, 6.0, 0.35, 0.4, 0.04], [0.18, 40.0, 0.45, 0.2, 0.0]]},
}

static var _made: Dictionary[String, AudioStreamWAV] = {}


static func cue(name: String) -> AudioStreamWAV:
	if not _made.has(name):
		_made[name] = Maker._make(CUES[name])
	return _made[name]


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
