extends RefCounted
## How the rider of a two-wheeler moves over it: up on the pegs in the air and on rough ground,
## forward under power, back on the brakes, more upright than the bike in a bend, and down with the
## springs on landing. Hands stay on the bars and feet on the pegs, because drivable_buggy.gd
## reaches for those afterwards. Every game works it out from what it sees, so nothing is sent.

const SIT := Vector3(0, -0.08, 0.11)  # Metres. The seat is lower and further back than a car's.
const STAND := Vector3(0, 0.12, 0.04)  # Metres, right up on the pegs: hips up and back over the tail.
const FORWARD := 0.74  # Radians the back tips forward while standing.
const SEATED := 0.44  # And while sitting down.
const UPRIGHT := 0.20  # Share of the bike's lean that the rider does not follow.
const PUSH := 0.014  # Radians for each m/s2 of speeding up or braking.
const PUSH_MOST := 0.16
const LEVEL := 0.7  # How level the rider keeps their head.
const SINK := 0.030  # How hard a landing presses them down, for each metre a second.
const SINK_MOST := 0.17
const STIFF := 150.0
const DAMP := 17.0

var place := Transform3D(Basis.IDENTITY, SIT)  # In the body's own space.

var _up := 0.0
var _side := 0.0
var _tip := 0.0
var _low := 0.0
var _low_rate := 0.0


func rest() -> void:
	_up = 0.0
	_side = 0.0
	_tip = 0.0
	_low = 0.0
	_low_rate = 0.0


## How far the rider tips the head back up, to look where they are going and not at the tank.
func look(human: Node3D, up: Vector3) -> void:
	var bones: Skeleton3D = human._dst
	var head := bones.find_bone("Head")
	if head < 0:
		return
	var here := bones.global_basis.orthonormalized().inverse()
	var back := (here * human.global_basis.y).normalized()
	human._aim_bone(head, back, back.slerp((here * up).normalized(), LEVEL))


func land(speed: float) -> void:
	_low_rate += minf(speed, 11.0) * SINK * 12.0


## `hips` is where the rider sits. The back turns about them, and the legs follow by themselves. `push` is the felt acceleration.
func follow(delta: float, hips: Vector3, lean: float, pace: float, push: float, flying: bool, rough: bool) -> void:
	var want := 1.0 if flying else (0.55 * smoothstep(5.0, 11.0, pace) if rough else 0.0)
	_up = lerpf(_up, want, 1.0 - exp(-delta * (9.0 if flying else 5.0)))
	_side = lerpf(_side, lean * UPRIGHT, 1.0 - exp(-delta * 9.0))
	_tip = lerpf(_tip, clampf(-push * PUSH, -PUSH_MOST, PUSH_MOST), 1.0 - exp(-delta * 7.0))
	var left := minf(delta, 0.1)
	while left > 0.0:
		var h := minf(left, 0.01)
		left -= h
		_low_rate += (-_low * STIFF - _low_rate * DAMP) * h
		_low += _low_rate * h
	_low = clampf(_low, -0.03, SINK_MOST)
	var low := maxf(_low, 0.0)
	var turn := Basis(Vector3.BACK, _side) * Basis(Vector3.RIGHT, -_tip - lerpf(SEATED, FORWARD, _up) - low * 1.5)
	# Nobody sinks into the seat: only what they stood up by can be taken back.
	var off := STAND * _up
	off.y = maxf(off.y - _low, -0.015)
	# Leaning away from the bike moves the hips across the seat as well.
	place = Transform3D(turn, hips - turn * hips + SIT + off - Vector3(_side * 0.5, 0, 0))
