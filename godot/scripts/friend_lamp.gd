extends Node3D
## The flashlight of somebody who plays elsewhere, in the hand or on the gun, as it looks from
## here: a pool of light where they look, the beam in the air, and a bright lens when it points
## this way, which is how one finds the others in the dark. remote_player.gd makes one the first
## time a friend has a light on.

const Own := preload("res://scripts/tactical_flashlight.gd")
const GLOW := preload("res://scripts/world_gen/lamp_glow.gdshader")

const MOST := 3  # Only the nearest few throw light. Of the others the beam and the lens are seen.
const THROWS := 70.0  # Metres from the camera to where the light still falls on things.
const SEEN := 260.0
const HAND := Vector3(0.24, 1.38, 0.45)  # To the right, up and ahead. See _follow() of the player's own.
const LOOK := 0.2  # Seconds from one look for walls to the next.
const PAST := 1.5  # Metres that it reaches behind the front of a wall.
const LEVEL := 0.6  # Steeper than this is ground, which does not stop a beam.
const LENS := 0.16  # Metres across,
const LENS_LEAST := 0.005  # and at least this for each metre away.

static var _lit: Array[Node3D] = []

var spot := SpotLight3D.new()
var reach := Own.REACH

var _haze: MeshInstance3D
var _lens := MeshInstance3D.new()
var _wait := 0.0
var _room := Own.REACH
var _ray := PhysicsRayQueryParameters3D.new()


func _init() -> void:
	name = "FriendLamp"
	top_level = true
	visible = false
	spot.light_color = Own.WARM
	spot.light_specular = 0.3
	spot.spot_range = Own.REACH
	spot.spot_angle = Own.CONE
	spot.spot_attenuation = 0.4  # Between the wide lamp and the bright middle of the player's own.
	spot.spot_angle_attenuation = 1.1
	spot.distance_fade_enabled = true
	spot.distance_fade_begin = THROWS * 0.7
	spot.distance_fade_length = THROWS * 0.3
	add_child(spot)
	_haze = Own.make_haze(0.03, 2.1, Own.HAZE_LONG, Own.HAZE)
	add_child(_haze)
	var quad := QuadMesh.new()
	var paint := ShaderMaterial.new()
	paint.shader = GLOW
	paint.set_shader_parameter("facing", true)
	paint.set_shader_parameter("tint", Own.CORE)
	_lens.mesh = quad
	_lens.material_override = paint
	_lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lens)
	_ray.collision_mask = 1


func _exit_tree() -> void:
	_lit.erase(self)


func put_out() -> void:
	visible = false
	_lit.erase(self)


## `muzzle` is where it sits on the gun, or nothing for one in the hand.
func shine(delta: float, body: Node3D, pitch: float, muzzle: Variant = null) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or camera.global_position.distance_to(body.global_position) > SEEN:
		put_out()
		return
	var fresh := not visible
	visible = true
	if self not in _lit:
		_lit.append(self)
	var turn := body.global_basis.orthonormalized() * Basis(Vector3.RIGHT, clampf(pitch, -1.5, 1.5))
	var aim := -turn.z
	var from: Vector3 = muzzle if muzzle is Vector3 else body.global_transform * Vector3(HAND.x, HAND.y, 0.0) + aim * HAND.z
	global_transform = Transform3D(turn, from)
	_wait -= delta
	if fresh or _wait <= 0.0:
		_wait = LOOK
		_look(body, from, aim)
	reach = _room if fresh else lerpf(reach, _room, 1.0 - exp(-12.0 * delta))
	var gloom := WorldStimuli.gloom_at(from)
	spot.visible = _among_nearest(camera.global_position)
	spot.spot_range = reach
	spot.light_energy = lerpf(Own.DAY_ENERGY, Own.ENERGY + Own.SPOT_ENERGY * 0.5, gloom)
	var gap := camera.global_position - from
	# A beam that ends at a wall hangs in the air no further than that.
	_haze.scale.y = minf(1.0, reach / Own.HAZE_LONG)
	_haze.position.z = -Own.HAZE_LONG * 0.5 * _haze.scale.y
	Own.set_haze(_haze, lerpf(Own.DAY_HAZE, Own.HAZE, gloom) * 0.7)
	var toward := maxf(0.0, aim.dot(gap.normalized()))
	_lens.scale = Vector3.ONE * maxf(LENS, gap.length() * LENS_LEAST) * lerpf(1.0, 5.0, pow(toward, 12.0))
	(_lens.material_override as ShaderMaterial).set_shader_parameter("power", lerpf(0.35, 1.0, gloom) * lerpf(0.5, 1.8, pow(toward, 4.0)) * smoothstep(-0.25, 0.2, aim.dot(gap.normalized())))


## The light casts no shadow, so it would come out on the far side of a wall.
func _look(body: Node3D, from: Vector3, aim: Vector3) -> void:
	_ray.from = from - aim * HAND.z
	_ray.to = from + aim * Own.REACH
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	_room = Own.REACH
	if not hit.is_empty() and absf((hit["normal"] as Vector3).dot(body.global_basis.y.normalized())) < LEVEL:
		_room = minf(Own.REACH, from.distance_to(hit["position"]) + PAST)


func _among_nearest(eye: Vector3) -> bool:
	var mine := eye.distance_squared_to(global_position)
	var nearer := 0
	for lamp in _lit:
		if lamp != self and eye.distance_squared_to(lamp.global_position) < mine:
			nearer += 1
	return nearer < MOST
