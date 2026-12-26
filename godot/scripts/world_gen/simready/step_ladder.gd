extends "res://scripts/world_gen/climbable_ladder.gd"
## The aluminium step ladder. It is climbed as every other ladder is, up its sloping front, and
## the climber ends standing on its top. Set down like the others: its foot is where the front
## rails meet the floor, and its own space leans with them.

const Models := preload("res://scripts/world_gen/simready/simready_models.gd")

const TALL := 1.433
const FRONT := 0.364  # From the middle of it to the foot of the front rails.
const SLOPE := 0.361  # Radians the front rails lean.
const TOP := Vector3(0, TALL, -0.2)  # The middle of the top step, in the model's space.
## How high the steps are, along the rails.
const STEPS: Array[float] = [0.0, 0.22, 0.47, 0.68, 1.12, 1.53]


## `stand` is the middle of the ladder on the floor, front to +z.
func plant(stand: Transform3D) -> void:
	var foot := stand * _lean()
	setup(foot, TALL / cos(SLOPE), _lean().affine_inverse() * TOP)


static func _lean() -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, -SLOPE), Vector3(0, 0, FRONT))


func title() -> String:
	return "Climb Ladder"


func _build() -> void:
	var upright := Node3D.new()
	upright.name = "Upright"
	upright.transform = _lean().affine_inverse()
	add_child(upright)
	Models.show_all(upright, &"ladder")
	var body := StaticBody3D.new()
	body.name = "Ladder"
	body.set_meta(&"surface", "metal")
	body.add_to_group(&"step_metal")
	upright.add_child(body)
	# The front with its steps, the legs behind, and the top to stand on.
	for row: Array in [
		[Transform3D(Basis(Vector3.RIGHT, -SLOPE), _lean() * Vector3(0, height * 0.46, -0.06)), Vector3(0.47, height * 0.92, 0.1)],
		[Transform3D(Basis(Vector3.RIGHT, 0.27), Vector3(0, 0.53, -0.21)), Vector3(0.48, 1.08, 0.06)],
		[Transform3D(Basis.IDENTITY, Vector3(0, TALL - 0.05, -0.2)), Vector3(0.47, 0.1, 0.3)],
	]:
		var shape := CollisionShape3D.new()
		var block := BoxShape3D.new()
		block.size = row[1]
		shape.shape = block
		shape.transform = row[0]
		body.add_child(shape)


## Nothing to hold on to above the top.
func _hand_rung(side: int) -> float:
	var at := super(side)
	return minf(at, height) if climbed + 0.75 < height else INF


func _foot_rung(side: int) -> float:
	var want := climbed + (0.16 if side == 0 else 0.02)
	var best := STEPS[0]
	for step in STEPS:
		if absf(step - want) < absf(best - want):
			best = step
	return best
