extends Node3D
## The ring around a duel: a chalk line that lies on whatever is there, with a low wall of light standing on it.
## It is only drawn. The referee knows where it is by itself.

const PARTS := 120
const LINE := 0.3
const TALL := 1.15  # Up to the hips, so it stands out over a kerb and against bright ground.
const ROPE := 0.07  # A line along the top, for sand that has the colour of the light.
const LIFT := 0.035
const LOOK := 6.0  # How far up and down the ground is looked for.

const CHALK := Color("F4EAD0")
const GLOW := Color("FFB02E")
const WARN := Color("FF4632")
const CHALK_GLOW := 0.7
const LIGHT := 0.8

var _chalk: StandardMaterial3D
var _light: StandardMaterial3D
var _shown := 0.0
var _goal := 1.0


## `at` is in the parent's own space. `skip` are bodies that are not ground.
func lay(at: Vector3, radius: float, skip: Array[RID]) -> void:
	position = at
	var space := get_world_3d().direct_space_state
	var spots := PackedVector3Array()
	var last := 0.0
	for i in PARTS + 1:
		var out := Vector2.from_angle(TAU * (i % PARTS) / PARTS) * radius
		var from := global_position + Vector3(out.x, minf(LOOK, last + 1.6), out.y)
		var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * LOOK * 2.0, 1, skip)
		var hit := space.intersect_ray(ray)
		# Over a hole or past a wall it keeps the height that it had.
		if not hit.is_empty() and absf(hit["position"].y - global_position.y - last) < 1.6:
			last = hit["position"].y - global_position.y
		spots.append(Vector3(out.x, last + LIFT, out.y))
	var line := SurfaceTool.new()
	line.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall := SurfaceTool.new()
	wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in PARTS:
		var a := spots[i]
		var b := spots[i + 1]
		var in_a := Vector3(a.x, 0, a.z).normalized() * LINE
		var in_b := Vector3(b.x, 0, b.z).normalized() * LINE
		for spot: Vector3 in [a - in_a, b - in_b, b, a - in_a, b, a]:
			line.set_normal(Vector3.UP)
			line.add_vertex(spot)
		var up := Vector3.UP * TALL
		for corner: Array in [[a, 1.0], [b, 1.0], [b + up, 0.0], [a, 1.0], [b + up, 0.0], [a + up, 0.0]]:
			wall.set_color(Color(1, 1, 1, corner[1]))
			wall.add_vertex(corner[0])
		var rope := Vector3.UP * ROPE
		for spot: Vector3 in [a + up, b + up, b + up - rope, a + up, b + up - rope, a + up - rope]:
			line.set_normal(Vector3.UP)
			line.add_vertex(spot)
	_chalk = StandardMaterial3D.new()
	_chalk.albedo_color = CHALK
	_chalk.roughness = 1.0
	_chalk.emission_enabled = true
	_chalk.emission = GLOW
	_chalk.emission_energy_multiplier = CHALK_GLOW
	_chalk.cull_mode = BaseMaterial3D.CULL_DISABLED
	_light = StandardMaterial3D.new()
	_light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_light.cull_mode = BaseMaterial3D.CULL_DISABLED
	_light.vertex_color_use_as_albedo = true
	_light.albedo_color = Color(GLOW, 0.0)
	_light.disable_receive_shadows = true
	_add(line.commit(), _chalk)
	_add(wall.commit(), _light)


func _add(mesh: ArrayMesh, paint: Material) -> void:
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.material_override = paint
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shown)


## Red for whoever has stepped out of it.
func warn(out: bool) -> void:
	if _light == null:
		return
	var tint := WARN if out else GLOW
	_light.albedo_color = Color(tint, _light.albedo_color.a)
	_chalk.emission = tint


func fade() -> void:
	_goal = 0.0


func _process(delta: float) -> void:
	_shown = move_toward(_shown, _goal, delta * 2.0)
	if _light:
		_light.albedo_color.a = LIGHT * _shown
		_chalk.emission_energy_multiplier = CHALK_GLOW * _shown
	if _goal == 0.0 and _shown == 0.0:
		queue_free()
