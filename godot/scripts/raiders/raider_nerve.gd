extends RefCounted
## How much a raider has left to lose. Rounds that pass close keep their head down, and friends who
## fall, wounds of their own and being the last one wear on them until they run or put up their hands.

const Meshes := preload("res://scripts/raiders/raider_mesh.gd")

const GRIT := {Meshes.Role.SCOUT: 0.85, Meshes.Role.RIFLEMAN: 1.0, Meshes.Role.BREACHER: 1.2}
const STEADIES := 0.045  # A second, while nobody shoots at them.
const ALONE := 0.45  # The most that is left in the last of a squad of four.
const SHAKEN := 0.42
const BREAKS := 0.14
const PIN := 0.34  # For each round that passes close.
const PIN_EASES := 0.42  # A second.
const PINNED := 0.5
const CLOSE := 1.7  # Metres from the chest.
const COSTS := {"near": 0.018, "plate": 0.05, "wound": 0.13, "friend_down": 0.17, "friend_dead": 0.24, "leader": 0.10}
const RUNS_FOR := 13.0
const COLLECTS := 0.5  # What they have again after that.

var left := 1.0
var pin := 0.0
var grit := 1.0
var quiet := 0.0  # Seconds since anything happened to them.


func setup(role: int) -> void:
	grit = float(GRIT[role]) * randf_range(0.85, 1.15)


func lose(what: String) -> void:
	left = maxf(0.0, left - float(COSTS[what]) / grit)
	quiet = 0.0


func duck(close := 1.0) -> void:
	pin = minf(1.0, pin + PIN * close)
	lose("near")


## `share` is how many of the squad still stand.
func tick(delta: float, share: float) -> void:
	pin = maxf(0.0, pin - PIN_EASES * delta)
	quiet += delta
	if quiet > 2.5:
		var most := lerpf(ALONE, 1.0, clampf((share - 0.25) / 0.75, 0.0, 1.0))
		left = move_toward(left, maxf(most, left if left > most else 0.0), STEADIES * grit * delta)


func pinned() -> bool:
	return pin >= PINNED


func shaken() -> bool:
	return left < SHAKEN


func broken() -> bool:
	return left < BREAKS
