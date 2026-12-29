extends RefCounted
## Who rides which pod, and when it leaves. There is one of these for a whole world: on the
## dedicated server, or in the game that runs the zombies, or in a game played alone. Everybody
## else is told `pack()` many times a second and shows the pods by that.
##
## Every stop has two pods, one at each end. Whoever boards one sets both going: they change places,
## so there is a pod at every platform again after each ride, and each has a tunnel of its own.

const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Route := preload("res://scripts/tunnel_transit/transit_route.gd")

enum Phase { BOARDING, RUN }

const HOLD := 0.7  # Seconds from somebody boarding to the doors closing, at the least,
const WAIT := 5.0  # and at the most, while others on the platform have not got in.
const NEAR := 7.0  # So far from the doors somebody may still want to come.
const SWING := 0.45  # Seconds for the doors, at either end of a ride.
const SLACK := 2.5  # Someone else's place arrives a little late.

## By stop: {phase, age, ready, hub, stop}. The last two are {player: seat} for each of the pods, by
## the end that it leaves from.
var runs: Dictionary[int, Dictionary] = {}


## From the doors closing to them having opened again.
static func whole(i: int) -> float:
	return Route.time_of(i) + SWING * 2.0


## How far the pods of a run have come, by its age.
static func metres(i: int, age: float) -> float:
	return Route.gone(i, age - SWING)


## Somebody at `spot`, in world metres, wants to board the pod for this stop, or the one back from
## it. False if they cannot.
func ask(who: int, i: int, from_hub: bool, spot: Vector3) -> bool:
	if i < 0 or i >= Sites.count() or not ride_of(who).is_empty():
		return false
	var bay := Sites.bay_at(spot, SLACK)
	if bay.is_empty() or bay["i"] != i or bay["in_hub"] != from_hub:
		return false
	if not runs.has(i):
		runs[i] = {"phase": Phase.BOARDING, "age": 0.0, "ready": 0.0, "hub": {}, "stop": {}}
	elif runs[i]["phase"] == Phase.RUN:
		return false
	return _seat(runs[i], who, from_hub)


func _seat(run: Dictionary, who: int, from_hub: bool) -> bool:
	var taken: Dictionary = run["hub" if from_hub else "stop"]
	for seat in Sites.SEATS.size():
		if not seat in taken.values():
			taken[who] = seat
			run["ready"] = float(run["age"]) + HOLD
			return true
	return false


## The ride that somebody is on: {i, from_hub, seat, run}, or nothing.
func ride_of(who: int) -> Dictionary:
	return find(runs, who)


static func find(among: Dictionary[int, Dictionary], who: int) -> Dictionary:
	for i: int in among:
		for from_hub: bool in [true, false]:
			var riders: Dictionary = among[i]["hub" if from_hub else "stop"]
			if riders.has(who):
				return {"i": i, "from_hub": from_hub, "seat": int(riders[who]), "run": among[i]}
	return {}


## They got off, went down or left the game.
func leave(who: int) -> void:
	for run: Dictionary in runs.values():
		run["hub"].erase(who)
		run["stop"].erase(who)


## Where the pod has somebody who is under way, in world metres, or infinite.
func spot_of(who: int) -> Vector3:
	var ride := ride_of(who)
	return Vector3.INF if ride.is_empty() or ride["run"]["phase"] != Phase.RUN else seat_at(ride["i"], ride["from_hub"], ride["run"]["age"], ride["seat"])


static func seat_at(i: int, from_hub: bool, age: float, seat: int) -> Vector3:
	return Route.at(i, from_hub, metres(i, age)) * Sites.seat(seat)


## `people` is where everybody is who could ride: {player: place in world metres}. Returns those who
## have arrived: [player, stop, whether it was in the hub, seat].
func tick(delta: float, people: Dictionary) -> Array[Array]:
	var arrived: Array[Array] = []
	for i: int in runs.keys():
		var run := runs[i]
		run["age"] += delta
		if run["phase"] == Phase.RUN:
			if run["age"] >= whole(i):
				for from_hub: bool in [true, false]:
					var riders: Dictionary = run["hub" if from_hub else "stop"]
					for who: int in riders:
						arrived.append([who, i, not from_hub, riders[who]])
				runs.erase(i)
		elif run["hub"].is_empty() and run["stop"].is_empty():
			runs.erase(i)
		elif run["age"] >= run["ready"] and (run["age"] >= WAIT or not _awaited(i, run, people)):
			_sweep(i, run, people)
			run["phase"] = Phase.RUN
			run["age"] = 0.0
	return arrived


# Whether anybody still stands on a platform where somebody has boarded.
func _awaited(i: int, run: Dictionary, people: Dictionary) -> bool:
	for from_hub: bool in [true, false]:
		var riders: Dictionary = run["hub" if from_hub else "stop"]
		if riders.is_empty() or riders.size() >= Sites.SEATS.size():
			continue
		var out := Sites.bay_of(i, from_hub).affine_inverse()
		for who: int in people:
			var at: Vector3 = out * (people[who] as Vector3)
			if ride_of(who).is_empty() and absf(at.y) < 2.5 and at.z < Sites.POD + Sites.POD_LONG and Vector2(at.x, minf(at.z, 0.0)).length() < NEAR:
				return true
	return false


# Whoever stands inside when the doors close comes along.
func _sweep(i: int, run: Dictionary, people: Dictionary) -> void:
	for from_hub: bool in [true, false]:
		for who: int in people:
			if Sites.in_pod(i, from_hub, people[who]) and ride_of(who).is_empty():
				_seat(run, who, from_hub)


## One row for each pair of pods that somebody is in: [stop, phase, age, riders from the hub, riders
## from the stop], each list as player, seat, player, seat.
func pack() -> Array:
	var rows: Array = []
	for i: int in runs:
		var run := runs[i]
		rows.append([i, run["phase"], snappedf(run["age"], 0.01), _flat(run["hub"]), _flat(run["stop"])])
	return rows


static func _flat(riders: Dictionary) -> Array:
	var all := []
	for who: int in riders:
		all.append_array([who, riders[who]])
	return all


## The same as `runs`, from somebody else's rows. Whatever makes no sense is left out.
static func read(rows: Variant) -> Dictionary[int, Dictionary]:
	var found: Dictionary[int, Dictionary] = {}
	if not rows is Array:
		return found
	for row: Variant in rows:
		if not row is Array or row.size() != 5 or not _number(row[0]) or not _number(row[1]) or not _number(row[2]) or not row[3] is Array or not row[4] is Array:
			continue
		var i := int(row[0])
		if i < 0 or i >= Sites.count() or not int(row[1]) in Phase.values() or float(row[2]) < 0.0:
			continue
		found[i] = {"phase": int(row[1]), "age": float(row[2]), "ready": 0.0, "hub": _riders(row[3]), "stop": _riders(row[4])}
	return found


static func _riders(all: Array) -> Dictionary:
	var riders := {}
	for k in range(0, all.size() - 1, 2):
		if _number(all[k]) and _number(all[k + 1]) and riders.size() < Sites.SEATS.size():
			riders[int(all[k])] = clampi(int(all[k + 1]), 0, Sites.SEATS.size() - 1)
	return riders


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))
