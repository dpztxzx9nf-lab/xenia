extends Node
## Low, Medium and High graphics. High leaves every scene exactly as its map built it.
## The lower presets scale each light's shadow reach and each prop's own visibility range, so
## near and far versions of the same prop still meet. The horizon is never cut off.
## Low also drops the glow pass, and the colour adjustment that needs it. See world_grade.gd.
## "rain" is the share of the raindrops that weather_particles.gd draws.

const LEVELS := ["Low", "Medium", "High"]
const PRESETS := {
	"Low": {"render": 0.7, "atlas": 1024, "shadow": 0.45, "detail": 0.55, "lod": 4.0, "glow": false, "rain": 0.4},
	"Medium": {"render": 0.85, "atlas": 2048, "shadow": 0.7, "detail": 0.78, "lod": 2.0, "glow": true, "rain": 0.7},
	"High": {"render": 1.0, "atlas": 0, "shadow": 1.0, "detail": 1.0, "lod": 1.0, "glow": true, "rain": 1.0},
}
const BASE := &"_xenia_quality_base"

var level := "High"
var _waiting: Array[Node] = []


func apply(wanted: String) -> void:
	if wanted == level or not PRESETS.has(wanted):
		return
	level = wanted
	var preset: Dictionary = PRESETS[level]
	var root := get_tree().root
	root.scaling_3d_scale = preset["render"]
	root.mesh_lod_threshold = preset["lod"]
	var atlas := int(preset["atlas"])
	if atlas == 0:
		atlas = int(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/size"))
	RenderingServer.directional_shadow_atlas_set_size(atlas,
		bool(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/16_bits")))
	# New scenery only needs watching while a lower preset is on.
	var watching := get_tree().node_added.is_connected(_on_node_added)
	if level != "High" and not watching:
		get_tree().node_added.connect(_on_node_added)
	elif level == "High" and watching:
		get_tree().node_added.disconnect(_on_node_added)
	_waiting.clear()
	_tune_all(root)


func _on_node_added(node: Node) -> void:
	if node is DirectionalLight3D or node is GeometryInstance3D or node is WorldEnvironment:
		# Wait until the map has finished setting the node up.
		if _waiting.is_empty():
			_tune_waiting.call_deferred()
		_waiting.append(node)


func _tune_waiting() -> void:
	var batch := _waiting
	_waiting = []
	for node: Variant in batch:
		if is_instance_valid(node):
			_tune(node)


func _tune_all(node: Node) -> void:
	_tune(node)
	for child in node.get_children():
		_tune_all(child)


func _tune(node: Node) -> void:
	var preset: Dictionary = PRESETS[level]
	if node is DirectionalLight3D:
		if not node.has_meta(BASE):
			node.set_meta(BASE, node.directional_shadow_max_distance)
		node.directional_shadow_max_distance = float(node.get_meta(BASE)) * preset["shadow"]
	elif node is WorldEnvironment and node.environment:
		if not node.has_meta(BASE):
			if not node.environment.glow_enabled:
				return
			node.set_meta(BASE, node.environment.adjustment_enabled)
		node.environment.glow_enabled = preset["glow"]
		node.environment.adjustment_enabled = bool(node.get_meta(BASE)) and bool(preset["glow"])
	elif node is GeometryInstance3D:
		if not node.has_meta(BASE):
			if node.visibility_range_begin <= 0.0 and node.visibility_range_end <= 0.0:
				return
			node.set_meta(BASE, Vector2(node.visibility_range_begin, node.visibility_range_end))
		var reach: Vector2 = node.get_meta(BASE) * float(preset["detail"])
		node.visibility_range_begin = reach.x
		node.visibility_range_end = reach.y


## Ends the sight of a piece at `far` metres, unless it ends sooner already. The preset in use
## then scales that like any other range.
func limit_sight(piece: GeometryInstance3D, far: float, slack: float) -> void:
	var built: Vector2 = piece.get_meta(BASE, Vector2(piece.visibility_range_begin, piece.visibility_range_end))
	if built.y > 0.0 and built.y <= far:
		return
	piece.remove_meta(BASE)
	piece.visibility_range_begin = built.x
	piece.visibility_range_end = far
	piece.visibility_range_end_margin = slack
	if level != "High":
		_tune(piece)
