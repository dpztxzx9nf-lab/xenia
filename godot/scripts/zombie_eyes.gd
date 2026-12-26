extends BoneAttachment3D
## The dim catchlight in a zombie's eyes. Only in the dark, and only while a flashlight, a
## headlight or a fire really reaches its face: like a deer's at the roadside, brightest for
## whoever stands beside the lamp. By day and from far off it is not drawn and costs nothing.

const Fire := preload("res://scripts/fire_glow.gd")
const Paint := preload("res://shaders/zombie_eye_glint.gdshader")

## The middle of the left eyeball in the space of the head bone, by zombie_human.gd's Look:
## shambler, runner, brute, boss, woman, office and jogger. The right one mirrors it.
const EYES: Array[Vector3] = [
	Vector3(0.0294, 0.0389, 0.0873), Vector3(0.0301, 0.0402, 0.0869), Vector3(0.0321, 0.0425, 0.0960),
	Vector3(0.0327, 0.0423, 0.1020), Vector3(0.0298, 0.0384, 0.0769), Vector3(0.0293, 0.0408, 0.0894),
	Vector3(0.0300, 0.0387, 0.0772),
]
const SEEN_FROM := 45.0
const DARK_FROM := 0.15
const FIRE_REACH := 14.0
const MOST := 0.85  # Under where world_grade.gd starts to bloom: a glint, not a lamp.
const FIRE_SHARE := 0.6
const LOOK_EVERY := 0.12
const REST_EVERY := 0.5
const RISE := 5.0  # A second, when light falls on it...
const FALL := 3.2  # ...and when it leaves.
const DEATH_FADE := 0.55

var shine := 0.0
var glint := MeshInstance3D.new()

var _middle := Vector3.ZERO
var _want := 0.0
var _wait := randf() * REST_EVERY
var _shut := false
var _ray := PhysicsRayQueryParameters3D.new()

static var _paint: ShaderMaterial
static var _meshes: Dictionary[int, ArrayMesh] = {}


func setup(look: int) -> void:
	name = "Eyes"
	bone_name = "Head"
	_middle = Vector3(0.0, EYES[look].y, EYES[look].z)
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = Paint
	if not _meshes.has(look):
		_meshes[look] = _pair(EYES[look])
	glint.mesh = _meshes[look]
	glint.material_override = _paint
	glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glint.visible = false
	add_child(glint)
	_ray.collision_mask = 1
	set_process(false)


static func _pair(eye: Vector3) -> ArrayMesh:
	var spots := PackedVector3Array()
	var corners := PackedVector2Array()
	var order := PackedInt32Array()
	for side: float in [1.0, -1.0]:
		var first := spots.size()
		for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
			spots.append(Vector3(eye.x * side, eye.y, eye.z))
			corners.append(corner)
		for k: int in [0, 1, 2, 0, 2, 3]:
			order.append(first + k)
	var parts := []
	parts.resize(Mesh.ARRAY_MAX)
	parts[Mesh.ARRAY_VERTEX] = spots
	parts[Mesh.ARRAY_TEX_UV] = corners
	parts[Mesh.ARRAY_INDEX] = order
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	# The corners are spread by the shader, so it has no size of its own.
	made.custom_aabb = AABB(Vector3(-0.15, -0.1, -0.1), Vector3(0.3, 0.3, 0.35))
	return made


## Where they look from, in the scene.
func place() -> Vector3:
	return global_transform * _middle


## Every step while it lives. `closed` is one that plays dead: it must not give itself away.
func tick(delta: float, closed: bool) -> void:
	if _shut:
		return
	_wait -= delta
	if _wait > 0.0:
		return
	var camera := get_viewport().get_camera_3d()
	if closed or camera == null or camera.global_position.distance_squared_to(global_position) > SEEN_FROM * SEEN_FROM or WorldStimuli.gloom_at(global_position) < DARK_FROM:
		_want = 0.0
		_wait = REST_EVERY
	else:
		_want = caught(camera.global_position)
		_wait = LOOK_EVERY
	if _want > 0.0 or shine > 0.0:
		set_process(true)


## How much light the eyes throw back at someone here, from 0 to 1.
func caught(viewer: Vector3) -> float:
	var at := place()
	var ahead := global_basis.z.normalized()
	var night := smoothstep(DARK_FROM, 0.6, WorldStimuli.gloom_at(at))
	var skip: Array[RID] = []
	var from := Vector3.INF
	var strength := 0.0
	var beam := WorldStimuli.beam_on(at)
	if beam:
		from = beam.origin
		skip = beam.exclude
		strength = 1.0 - 0.55 * from.distance_to(at) / beam.reach
	else:
		var gap := FIRE_REACH
		for fire in Fire.lights:
			if fire.is_inside_tree() and fire.is_visible_in_tree() and fire.global_position.distance_to(at) < gap:
				gap = fire.global_position.distance_to(at)
				from = fire.global_position
		strength = FIRE_SHARE * (1.0 - gap / FIRE_REACH)
	if strength <= 0.0 or ahead.dot((from - at).normalized()) < 0.1:
		return 0.0
	# It goes back the way it came, so it is bright from beside the lamp and faint from aside.
	var back := (from - at).normalized().dot((viewer - at).normalized())
	strength *= lerpf(0.3, 1.0, smoothstep(0.55, 0.97, back))
	_ray.from = from
	_ray.to = at
	_ray.exclude = skip
	if not get_world_3d().direct_space_state.intersect_ray(_ray).is_empty():
		return 0.0
	return clampf(strength * night, 0.0, 1.0)


## It is dead: what light there was goes out of them.
func close() -> void:
	if _shut:
		return
	_shut = true
	_want = 0.0
	set_process(shine > 0.0)


## The head is gone, and the eyes with it.
func lose() -> void:
	_shut = true
	_want = 0.0
	_show(0.0)
	set_process(false)


func _process(delta: float) -> void:
	_show(move_toward(shine, _want, delta * (1.0 / DEATH_FADE if _shut else (RISE if _want > shine else FALL))))
	if shine <= 0.0 and _want <= 0.0:
		set_process(false)


func _show(value: float) -> void:
	shine = value
	glint.visible = value > 0.01
	if glint.visible:
		glint.set_instance_shader_parameter(&"shine", value * MOST)
