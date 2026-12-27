extends Node3D
## Stands between a body that moves in physics steps and the model drawn for it. The renderer
## draws the body part of the way between its last two steps, but global positions read in
## _process are those of the last step. Everything under this node sits where it is drawn, so
## feet held to the ground and hands held to a gun stay there at any frame rate.

const CATCH_UP := 15.0  # As fast as the camera's own rise, so the two climb a step together.
var _trail := Vector3.ZERO
var _last_trail := Vector3.ZERO
var _jumped := Vector3.ZERO


func _init(model: Node3D) -> void:
	name = "BodyFrame"
	process_priority = 79  # Just before mockup_human.gd poses the body.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(model)


## The body has been set down `by` away in one go. The model gets there a moment later.
func trail(by: Vector3) -> void:
	_jumped -= by


func _physics_process(delta: float) -> void:
	_last_trail = _trail
	_trail = _trail * exp(-CATCH_UP * delta) + _jumped
	_jumped = Vector3.ZERO


func _process(_delta: float) -> void:
	var body := get_parent() as Node3D
	# A seat in a vehicle carries the body itself, with nothing to smooth.
	var smooth := body.is_physics_interpolated_and_enabled()
	if top_level != smooth:
		top_level = smooth
		if not smooth:
			transform = Transform3D.IDENTITY
	if smooth:
		global_transform = body.get_global_transform_interpolated().translated(_last_trail.lerp(_trail, Engine.get_physics_interpolation_fraction()))
