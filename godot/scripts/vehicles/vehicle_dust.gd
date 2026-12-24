extends Node3D
## Dust and grit thrown up behind the rear wheels: a few soft, flat puffs that swell and fade.
## A car sliding on pavement leaves white tyre smoke instead.

## What the ground gives off, by the region's buggy variant: tint, puff size, lift and fall.
const GROUND := {
	"town_patrol": {"tint": Color("85827F"), "size": 0.65, "rise": 0.5, "fall": -0.4},
	"mountain_trail": {"tint": Color("8A7355"), "size": 0.9, "rise": 1.3, "fall": -3.6},
	"desert_baja": {"tint": Color("C08A58"), "size": 1.35, "rise": 1.0, "fall": 0.3},
	"harbor_utility": {"tint": Color("B9C7CC"), "size": 0.7, "rise": 1.5, "fall": -4.5},
}
const SMOKE := {"tint": Color("E9EAEE"), "size": 1.7, "rise": 0.9, "fall": 1.1}
const PUFFS := 20  # For each wheel.
const FAST := 13.0
const SLIDING := 2.6
const FAR := 95.0
const DRAGGED := 0.45  # How much of the buggy's speed the dust is carried along at.

var ground := ""
var _trails: Array[CPUParticles3D] = []
var _paint: StandardMaterial3D


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_paint = Boot.matte(Color.WHITE)
	_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_paint.vertex_color_use_as_albedo = true  # The fade.
	var bit := SphereMesh.new()
	bit.radius = 0.19
	bit.height = 0.38
	bit.radial_segments = 14
	bit.rings = 7
	bit.material = _paint
	var swell := Curve.new()
	swell.max_value = 1.4
	swell.add_point(Vector2(0.0, 0.45))
	swell.add_point(Vector2(0.28, 1.0))
	swell.add_point(Vector2(1.0, 1.35))
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.50))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	for i in 2:
		var trail := CPUParticles3D.new()
		trail.emitting = false
		trail.mesh = bit
		trail.amount = PUFFS
		trail.lifetime = 0.6
		trail.spread = 13.0
		trail.scale_amount_curve = swell
		trail.color_ramp = fade
		trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		trail.emission_sphere_radius = 0.14
		trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(trail)
		_trails.append(trail)


func follow(buggy: Node3D) -> void:
	if _trails.is_empty():
		return
	var pace := absf(buggy.speed)
	var sliding: bool = absf(buggy.slip) > SLIDING or buggy.drifting()
	var going: bool = buggy.grounded() and pace > 2.0 and (sliding or pace > FAST or (buggy.boosting and pace > 3.0))
	if going:
		var eye := get_viewport().get_camera_3d()
		going = eye != null and eye.global_position.distance_to(global_position) < FAR
	for trail in _trails:
		if trail.emitting != going:
			trail.emitting = going
	if not going:
		return
	var smoking: bool = buggy.paved and buggy.drifting() and buggy.seat_count() > 1
	var kind: String = "smoke" if smoking else buggy.ground_kind()
	var look: Dictionary = SMOKE if smoking else GROUND.get(kind, GROUND["town_patrol"])
	if kind != ground:
		ground = kind
		_paint.albedo_color = look["tint"]
	# Thin on pavement, thick on dirt or in a slide.
	var thick: float = look["size"] * (1.0 if sliding or buggy.boosting else 0.7) * (0.75 if buggy.paved and not smoking else 1.0)
	var up: Vector3 = buggy.up_way()
	var wheels: Array[Vector3] = buggy.model.wheels
	for i in 2:
		var trail := _trails[i]
		# A bike has one rear wheel for both.
		var wheel := maxi(wheels.size() - 2 + i, wheels.size() / 2)
		trail.position = wheels[wheel] * Vector3(1, 0, 1) + Vector3(0, buggy.wheel_heights[wheel] + 0.08, 0.30)
		# Directions are in the buggy's own space; the pull is in the world's.
		var throw := Vector3(buggy.slip * DRAGGED, look["rise"] * 1.6, 1.6 - pace * DRAGGED)
		trail.direction = throw.normalized()
		trail.initial_velocity_min = throw.length() * 0.75
		trail.initial_velocity_max = throw.length() * 1.15
		trail.scale_amount_min = thick * 0.6
		trail.scale_amount_max = thick * 1.4
		trail.gravity = up * look["fall"]
