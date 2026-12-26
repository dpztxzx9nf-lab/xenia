extends "res://scripts/zone_builder.gd"

## What a supply run looks like up close: the cargo that came down, and the case to carry home.

const CHUTE_AT := Vector3(-3.1, 0, -1.2)
const CHUTE_SIZE := 2.7
const GORES := 18
const ORANGE := Color("D9601F")
const CREAM := Color("E9DEC4")
const OLIVE := Color("5F6644")
## Where the case sits on the cargo.
const CASE_SPOT := Vector3(0.25, 1.09, 0.05)


## A strapped container on a pallet, with its parachute lying where the wind left it.
## `ground` gives the height of the ground at a spot around it.
func build_cargo(ground: Callable) -> void:
	for x: float in [-0.75, 0.0, 0.75]:
		box("boards", Vector3(x, 0.06, 0), Vector3(0.12, 0.14, 1.3), Color("8A6A45"))
	for i in 7:
		box("boards", Vector3(-0.84 + i * 0.28, 0.155, 0), Vector3(0.23, 0.05, 1.36), Color("A07C52").darkened(0.06 * (i % 2)))
	bevel("metal", Vector3(0, 0.63, 0), Vector3(1.6, 0.9, 1.12), OLIVE, 0.05)
	for x: float in [-0.5, 0.5]:
		box("canvas", Vector3(x, 0.64, 0), Vector3(0.09, 0.93, 1.16), ORANGE)
	for side: float in [-1.0, 1.0]:
		box("flat", Vector3(0, 0.66, side * 0.563), Vector3(0.62, 0.36, 0.012), CREAM)
		words("SUPPLY", Vector3(0, 0.66, side * 0.572), 0.17, Color("2A2F22"), 0.0 if side > 0.0 else 180.0)
	_chute(ground)
	finish()


func _chute(ground: Callable) -> void:
	# Heights of the cloth from the middle outwards, with slack folds between the cords.
	var rings := [[0.12, 0.62], [0.45, 0.7], [0.8, 0.34], [1.0, 0.03]]
	# Every corner of the cloth is shared by four pieces, and asking for the ground is slow.
	var cloth: Dictionary[Vector2i, Vector3] = {}
	for ring_at in rings.size():
		for gore in GORES:
			cloth[Vector2i(ring_at, gore)] = _cloth(rings[ring_at], gore, ground)
	for gore in GORES:
		var tint := ORANGE if gore % 2 == 0 else CREAM
		for ring_at in rings.size() - 1:
			var corners: Array[Vector3] = []
			for step: Array in [[ring_at + 1, gore + 1], [ring_at + 1, gore], [ring_at, gore], [ring_at, gore + 1]]:
				corners.append(cloth[Vector2i(step[0], step[1] % GORES)])
			quad("canvas", corners[0], corners[1], corners[2], corners[3], tint)
	for gore in range(0, GORES, 3):
		var edge := cloth[Vector2i(rings.size() - 1, gore)] + Vector3(0, 0.03, 0)
		rod("flat", edge, Vector3(-0.78, 1.0, 0.4 if gore % 2 else -0.4), 0.012, 0.012, Color("D8CFB8"), 4, false)


func _cloth(ring_spot: Array, gore: int, ground: Callable) -> Vector3:
	var turn := TAU * float(gore % GORES) / GORES
	var out: float = ring_spot[0] * CHUTE_SIZE * (1.0 + 0.1 * sin(turn * 3.0 + 1.0))
	var spot := CHUTE_AT + Vector3(cos(turn) * out * 1.15, 0, sin(turn) * out)
	var fold := 1.0 + 0.45 * sin(turn * 5.0 + ring_spot[0] * 4.0)
	spot.y = float(ground.call(spot)) + ring_spot[1] * fold * (0.75 + 0.25 * cos(turn)) + 0.03
	return spot


## The case itself, small enough to wear on your back and still shoot.
func build_case() -> void:
	bevel("metal", Vector3(0, 0.21, 0), Vector3(0.4, 0.42, 0.22), ORANGE, 0.03)
	for x: float in [-0.13, 0.13]:
		box("canvas", Vector3(x, 0.21, 0), Vector3(0.045, 0.435, 0.24), Color("2B2A28"))
	for side: float in [-1.0, 1.0]:
		box("flat", Vector3(0, 0.23, side * 0.111), Vector3(0.18, 0.13, 0.008), CREAM)
		words("SUPPLY", Vector3(0, 0.23, side * 0.117), 0.045, Color("2A2F22"), 0.0 if side > 0.0 else 180.0)
	rod("metal", Vector3(-0.08, 0.445, 0), Vector3(0.08, 0.445, 0), 0.013, 0.013, Color("2B2A28"), 6)
	finish()
