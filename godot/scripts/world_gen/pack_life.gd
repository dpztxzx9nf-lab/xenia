extends RefCounted
## How many infected live in each of the world's packs. One that is killed, or that has walked off
## somewhere, is missing there until others drift in from further away. Both games that can run the
## open world share this: a player's own and the dedicated server.
##
## Only the packs of Places.packs() have such a population. The rest belong to events, which come
## and go as a whole.

const Places := preload("res://scripts/world_gen/live_places.gd")

const DRIFT := 150.0  # Seconds until one more has found its way there.
const FEWEST := 2.0  # Nobody meets a pack smaller than this.
const UNSEEN := 80.0  # Metres to the nearest player, so nobody sees a cleared place fill up again.

static var _settled := -1


static func settled(index: int) -> bool:
	if _settled < 0:
		_settled = Places.packs().size()
	return index < _settled


static func living(pack: Dictionary) -> float:
	return maxf(0.0, float(pack["count"]) - float(pack.get("gone", 0.0)))


static func take(pack: Dictionary, many: float) -> void:
	pack["gone"] = clampf(float(pack.get("gone", 0.0)) + many, 0.0, float(pack["count"]))


static func give_back(pack: Dictionary, many: float) -> void:
	pack["gone"] = maxf(0.0, float(pack.get("gone", 0.0)) - many)


static func drift(pack: Dictionary, step: float) -> void:
	give_back(pack, step / DRIFT)


## For whoever runs the zombies next: how many are missing, came out, and were there then.
static func packed(pack: Dictionary) -> Array:
	return [snappedf(float(pack.get("gone", 0.0)), 0.01), int(pack.get("woke", 0)), snappedf(float(pack.get("had", pack["count"])), 0.01)]


static func unpack(pack: Dictionary, told: Array) -> void:
	pack["gone"] = clampf(float(told[0]), 0.0, float(pack["count"]))
	pack["woke"] = clampi(int(told[1]), 0, 99)
	pack["had"] = clampf(float(told[2]), 0.0, float(pack["count"]))


static func may_wake(pack: Dictionary) -> bool:
	return living(pack) >= minf(FEWEST, float(pack["count"]))


## How many come out for this many players.
static func wake(pack: Dictionary, players: int) -> int:
	var due := roundi(floorf(living(pack) + 0.001) * (1.0 + 0.25 * maxi(players - 1, 0)))
	pack["woke"] = due
	pack["had"] = living(pack)
	return due


## Those of it that nobody has met any more are still there. The rest are missing now.
static func settle(pack: Dictionary, remaining: int) -> void:
	var woke := int(pack.get("woke", 0))
	if woke <= 0:
		return
	var left := float(pack.get("had", pack["count"])) * clampf(float(remaining) / woke, 0.0, 1.0)
	pack["gone"] = clampf(float(pack["count"]) - left, 0.0, float(pack["count"]))
	pack["woke"] = 0
