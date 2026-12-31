extends RefCounted
## Which town substations of a shared world are down, for a world server. Each game has its own, see
## substation_grid_manager.gd, and says here what a player did to one. The others follow, and so does
## whoever comes later. Places are in world metres.

const Meshes := preload("res://scripts/fire_grid/substation_mesh.gd")
const Station := preload("res://scripts/fire_grid/town_substation.gd")

const OP := "ow_grid"
const WHYS: Array[String] = ["breaker", "coils", "blackout", "lightning"]
const SHOT_FROM := 320.0  # Metres. Coils are shot, blown up and burnt from afar...
const BOLT_SEEN := 3000.0  # ...lightning is seen from further...
const AT_HAND := 16.0  # ...and the cabinet and the lever have to be within reach.
const BOLT_AGAIN := 900.0  # Seconds until one is struck again: every game draws bolts of its own.
const AGAIN := 0.5  # Seconds between two changes of one, or every lamp would flicker.
const DARK_FOR := 1500.0  # So long after nobody was near, a crew has been there.
const NEAR := 500.0

var stations: Dictionary[String, Dictionary] = {}  # Id -> {at, on, why, hp, when, bolt, alone}.


func _init(field: WorldField) -> void:
	for yard in Meshes.yards(field):
		stations[yard["id"]] = {"at": Vector3(yard["x"], yard["y"], yard["z"]), "on": true, "why": "", "hp": _whole(), "when": -INF, "bolt": -INF, "alone": 0.0}


static func _whole() -> Array:
	var hp := []
	hp.resize(Meshes.BANKS.size())
	hp.fill(roundi(Station.COIL_HP))
	return hp


func message(id: String) -> Dictionary:
	var row := stations[id]
	return {"op": OP, "id": 0, "row": {"id": id, "on": row["on"], "why": row["why"], "hp": row["hp"]}}


## All of them, for somebody who has just come. Theirs may have been left off before they lost touch.
func packets() -> Array[Dictionary]:
	var told: Array[Dictionary] = []
	for id in stations:
		told.append(message(id))
	return told


## Somebody who stands at `here` says how one is now. True if the others have to hear of it. If not,
## whoever said it has to hear how it really is: see known().
func hear(here: Vector3, said: Variant, now: float) -> bool:
	if not known(said) or said.get("on") is not bool or said.get("hp") is not Array:
		return false
	var row := stations[said["id"]]
	var hp: Array = said["hp"]
	if hp.size() != row["hp"].size() or not hp.all(func(left: Variant) -> bool: return typeof(left) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(left))):
		return false
	hp = hp.map(func(left: Variant) -> int: return clampi(roundi(float(left)), 0, roundi(Station.COIL_HP)))
	var on: bool = said["on"]
	var changed: bool = on != row["on"]
	var mended: bool = on and hp == _whole()
	var why := ""
	var reach := AT_HAND
	if not changed and not mended:
		reach = SHOT_FROM  # As before, and more scorched.
	elif not on:
		why = said["why"] if said.get("why") is String and said["why"] in WHYS else "blackout"
		reach = BOLT_SEEN if why == "lightning" else AT_HAND if why == "breaker" else SHOT_FROM
	if here.distance_to(row["at"]) > reach or changed and now - float(row["when"]) < AGAIN:
		return false
	if why == "lightning" and changed:
		if now - float(row["bolt"]) < BOLT_AGAIN:
			return false
		row["bolt"] = now
	# What has tripped is not simply switched on again: it takes a repair, which mends the coils.
	if on and changed and row["why"] != "breaker" and not mended:
		return false
	# Several may shoot at one at once. Only a repair makes a coil any better.
	if not mended:
		for i in hp.size():
			hp[i] = mini(hp[i], row["hp"][i])
	# Each of two may have left it running, and both together not.
	if on and not _carries(hp):
		on = false
		why = "coils"
		changed = row["on"]
	if not changed and hp == row["hp"]:
		return false
	row.merge({"on": on, "hp": hp, "alone": 0.0}, true)
	if changed:
		row["when"] = now
		row["why"] = why
	return true


# As TownSubstation.can_carry() has it.
static func _carries(hp: Array) -> bool:
	return hp.min() > 0 and hp.reduce(func(sum: int, left: int) -> int: return sum + left, 0) > Station.TRIPS_AT * Station.COIL_HP * hp.size()


func known(said: Variant) -> bool:
	return said is Dictionary and said.get("id") is String and stations.has(said["id"])


## Every second or so. What has to be told: the ones that are mended while nobody is about.
func tick(delta: float, people: Array) -> Array[Dictionary]:
	var told: Array[Dictionary] = []
	for id in stations:
		var row := stations[id]
		if row["on"] and row["hp"] == _whole():
			continue
		var at: Vector3 = row["at"]
		if people.any(func(spot: Vector3) -> bool: return spot.distance_to(at) < NEAR):
			row["alone"] = 0.0
			continue
		row["alone"] += delta
		if row["alone"] >= DARK_FOR:
			row.merge({"on": true, "why": "", "hp": _whole(), "alone": 0.0}, true)
			told.append(message(id))
	return told
