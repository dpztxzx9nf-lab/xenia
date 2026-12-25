extends Node
## Standalone, offline checkpoint course on the standard range floor.
const GATE := preload("res://scripts/challenge_gate.gd")
const SPOTS: Array[Vector3] = [
	Vector3(0.0, 0.0, -3.0),
	Vector3(5.6, 0.0, -7.0),
	Vector3(-5.5, 0.0, -11.7),
	Vector3(-5.0, 0.0, -17.0),
	Vector3(5.3, 0.0, -21.3),
	Vector3(0.0, 0.0, -26.1),
]
const TOTAL := 6
const GATE_HALF_WIDTH := 1.46
const GATE_HALF_DEPTH := 1.10

var reached := 0
var gates: Array[GATE] = []
var _paused_for_plate := false
var _forwards: Array[Vector3] = []


func build(arena: Node3D) -> void:
	assert(SPOTS.size() == TOTAL)
	var previous := Vector3(0, 0, 1)
	for i in TOTAL:
		var point := SPOTS[i]
		var forward := (point - previous).normalized()
		_forwards.append(forward)
		var last := i == TOTAL - 1
		var gate := GATE.new()
		gate.name = "Gate%02d" % (i + 1)
		gate.kind = "finish" if last else "gate"
		gate.title = "FINISH" if last else str(i + 1)
		gate.half = 1.76 if last else 1.68
		gate.clear_height = 2.9 if last else 2.62
		if not last:
			# The header points toward the next gate as the runner arrives.
			var side := (SPOTS[i + 1] - point).normalized().dot(Vector3(-forward.z, 0, forward.x))
			gate.turn = 0 if absf(side) < 0.35 else int(signf(side))
		gate.position = point + Vector3.UP * Boot.PLANET_RADIUS
		gate.rotation.y = atan2(-forward.x, -forward.z)
		arena.add_child(gate)
		gates.append(gate)
		_paint_leg(gate, previous.distance_to(point))
		previous = point
	_refresh()


## Floor chevrons along the leg that ends at this gate, plus its threshold bar.
func _paint_leg(gate: GATE, length: float) -> void:
	var kit := GATE.Kit.new()
	kit.ground_shade = false
	var back := 1.3
	while back < length - 0.9:
		GATE.chevron(kit, Vector3(0, 0.03, back), Vector3.FORWARD, Vector3.UP, 0.42, 0.30)
		back += 1.25
	kit.quad(Vector3(-1.46, 0.031, -0.13), Vector3(1.46, 0.031, -0.13), Vector3(1.46, 0.031, 0.13), Vector3(-1.46, 0.031, 0.13), Vector3.UP, Color.WHITE)
	gate.add_arrows(kit.commit(gate, GATE.tint(Color.WHITE), ["main"]))


func update_runner(local_position: Vector3) -> bool:
	if reached >= TOTAL or _forwards.size() != TOTAL:
		return false
	var offset := local_position - SPOTS[reached]
	# Foot position at the course floor, plus room for a normal running jump.
	if offset.y < -0.25 or offset.y > 2.50:
		return false
	var forward := _forwards[reached]
	var right := Vector3(-forward.z, 0, forward.x)
	if absf(offset.dot(forward)) > GATE_HALF_DEPTH or absf(offset.dot(right)) > GATE_HALF_WIDTH:
		return false
	reached += 1
	_refresh()
	return reached == TOTAL


func set_plate_pending(pending: bool) -> void:
	_paused_for_plate = pending
	_refresh()


## Back to the first gate for another run.
func restart() -> void:
	reached = 0
	_paused_for_plate = false
	_refresh()


func _refresh() -> void:
	for i in TOTAL:
		var active := i == reached and not _paused_for_plate
		gates[i].set_state(GATE.ACTIVE if active else (GATE.CLEARED if i < reached else GATE.WAITING))
	gates[-1].light(3 if reached >= TOTAL - 1 else 0, GATE.GO if reached == TOTAL else GATE.STATE_TINTS[GATE.ACTIVE])
