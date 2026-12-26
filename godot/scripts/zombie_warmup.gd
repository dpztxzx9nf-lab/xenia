extends SubViewport
## Draws every zombie look once, out of sight, while a survival match loads. Their
## textures, shaders and meshes are then ready, so the first of each kind to walk in
## no longer stalls a frame. Nothing here can be seen, heard, hit or counted.

const HUMAN := preload("res://scripts/zombie_human.gd")
const GEAR := preload("res://scripts/zombie_gear.gd")
const RUNNERS := [HUMAN.Look.OFFICE, HUMAN.Look.JOGGER, HUMAN.Look.RUNNER, HUMAN.Look.WOMAN]
const BELOW := 400.0

var raiders := false  # Whether raiders walk this world too.
var _frames := 0


func _ready() -> void:
	size = Vector2i(64, 64)
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	process_priority = 100
	var under := Vector3.UP * (Boot.PLANET_RADIUS - BELOW)
	var eye := Camera3D.new()
	add_child(eye)
	eye.global_position = under + Vector3(0, 1.0, 10.0)
	eye.far = 30.0  # Only the bodies here, not the whole world above them once more.
	eye.current = true
	for look: int in HUMAN.Look.values():
		var body := Node3D.new()
		body.set_script(HUMAN)
		add_child(body)
		body.global_position = under + Vector3(look * 1.5 - (HUMAN.Look.size() - 1) * 0.75, 0, 0)
		body.setup(look, look, true)
		if look == 0:
			body.lose_head()
	# The same bodies again in their gear.
	var wearers: Dictionary = GEAR.LOOKS.merged(GEAR.CLOTHES)
	for outfit: int in wearers:
		var people: Array = wearers[outfit]
		for i in people.size():
			var body := Node3D.new()
			body.set_script(HUMAN)
			add_child(body)
			body.global_position = under + Vector3((outfit - 2) * 1.5 + i * 0.7, 2.2, 0)
			body.setup(HUMAN.Look[(people[i] as String).to_upper()], outfit, true)
			body.wear(outfit)
	# And whoever may carry a day pack, which is cut to fit each of them.
	for look: int in RUNNERS:
		var body := Node3D.new()
		body.set_script(HUMAN)
		add_child(body)
		body.global_position = under + Vector3((look - 3) * 1.5, -2.2, 0)
		body.setup(look, look, true)
		GEAR.strap_pack(body._dst, look, true)
	if raiders:
		preload("res://scripts/raiders/raider_mesh.gd").warm_up(self, under + Vector3(-3.0, -2.2, -3.0))


func _process(_delta: float) -> void:
	_frames += 1
	if _frames > 4:
		queue_free()
