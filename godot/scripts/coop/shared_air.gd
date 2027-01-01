extends RefCounted
## What a player has in the air, told to everybody near enough to see it: the parachute they hang from
## and the recon drone they fly. Each of them shows it (see aerial_gear/friends_air.gd) and it does
## nothing there. Places are world metres of WorldNet.

const OP := "ow_fly"
const EVERY := 0.1  # Seconds between two messages.
const SHOWN := 320.0  # Metres. Whoever is further off than this is not told.
const TETHER := 260.0  # Metres that a drone can be away from its pilot, with some to spare.
const A_SECOND := 14.0  # Messages from one player.
const SPARE := 20.0

var _allowed: Dictionary[int, Array] = {}  # Player -> [messages left, when that was].


## What `data` says in clean words: "c" is a canopy [how full, how it banks, how it pitches] and "d" a
## drone [x, y, z, which way it looks, how far down]. With neither, all of it is gone. `body` is where
## the player stands.
static func checked(data: Dictionary, body: Vector3) -> Dictionary:
	var good := {}
	var canopy: Variant = data.get("c")
	if _are_numbers(canopy, 3):
		good["c"] = [snappedf(clampf(canopy[0], 0.0, 1.0), 0.01), snappedf(clampf(canopy[1], -1.5, 1.5), 0.01), snappedf(clampf(canopy[2], -1.5, 1.5), 0.01)]
	var drone: Variant = data.get("d")
	if _are_numbers(drone, 5) and Vector3(drone[0], drone[1], drone[2]).distance_to(body) < TETHER:
		good["d"] = WorldNet.pack_vec3(Vector3(drone[0], drone[1], drone[2])) + [snappedf(wrapf(drone[3], -PI, PI), 0.01), snappedf(clampf(drone[4], -1.6, 1.6), 0.01)]
	return good


## Whether this player may say one more thing now.
func may(who: int) -> bool:
	var time := Time.get_ticks_msec() * 0.001
	var left: Array = _allowed.get(who, [SPARE, time])
	var now := minf(SPARE, float(left[0]) + (time - float(left[1])) * A_SECOND)
	_allowed[who] = [maxf(now - 1.0, 0.0), time]
	return now >= 1.0


func forget(who: int) -> void:
	_allowed.erase(who)


static func _are_numbers(row: Variant, many: int) -> bool:
	return row is Array and row.size() == many and row.all(func(value: Variant) -> bool: return (value is float or value is int) and is_finite(value))
