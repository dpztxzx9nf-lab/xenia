extends RefCounted
## Who rides which pod, and when it leaves. There is one of these for a whole world: on the
## dedicated server, or in the game that runs the zombies, or in a game played alone. Everybody
## else is told `pack()` many times a second and shows the pods by that.
##
## Every stop has two pods, one at each end. Whoever boards one sets both going: they change places,
## so there is a pod at every platform again after each ride, and each has a tunnel of its own.
##
## When people come at the same time:
## - Both ends board the same run. A pod waits for whoever is about to get in, at either end.
## - A pod is full at seven, and does not wait any more. The rest take the next one.
## - Those who come in get out first. The next run waits for them, and does not take them back.
## - Whoever presses the key too late, or is one too many, stays on the platform.

const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Route := preload("res://scripts/tunnel_transit/transit_route.gd")

enum Phase { BOARDING, RUN }

const HOLD := 0.7  # Seconds from somebody boarding to the doors closing, at the least,
const WAIT := 5.0  # and at the most, while others on the platform have not got in.
const NEAR := 7.0  # So far from the doors somebody may still want to come.
const SWING := 0.45  # Seconds for the doors, at either end of a ride.
const SLACK := 2.5  # Someone else's place arrives a little late.
const LAND := 1.5  # Seconds that it may take until somebody who has come in is seen there.

## By stop: {phase, age, ready, hub, stop}. The last two are {player: seat} for each of the pods, by
## the end that it leaves from.
var runs: Dictionary[int, Dictionary] = {}
## Who has come in and not stepped out of the pod yet: {player: {i, in_hub, seat, age}}.
var fresh: Dictionary[int, Dictionary] = {}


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
	fresh.erase(who)
	return _seat(i, who, from_hub)


# Not where somebody still stands who has just come in, if there is another place.
func _seat(i: int, who: int, from_hub: bool) -> bool:
	var run := runs[i]
	var taken: Dictionary = run["hub" if from_hub else "stop"]
	if is_full(taken):
		return false
	var free := range(Sites.SEATS.size()).filter(func(seat: int) -> bool: return not seat in taken.values())
	var stood := fresh.values().filter(func(row: Dictionary) -> bool: return row["i"] == i and row["in_hub"] == from_hub).map(func(row: Dictionary) -> int: return row["seat"])
	var best := free.filter(func(seat: int) -> bool: return not seat in stood)
	taken[who] = (free if best.is_empty() else best)[0]
	run["ready"] = minf(float(run["age"]), WAIT) + HOLD  # One after another cannot put it off for ever.
	return true


static func is_full(riders: Dictionary) -> bool:
	return riders.size() >= Sites.SEATS.size()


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
	fresh.erase(who)
	for run: Dictionary in runs.values():
		run["hub"].erase(who)
		run["stop"].erase(who)


## Where the pod has somebody who is under way, in world metres, or infinite. `inside` is where they are
## in it, if that is known. If not they stand in their own place.
func spot_of(who: int, inside := Vector3.INF) -> Vector3:
	var ride := ride_of(who)
	if ride.is_empty() or ride["run"]["phase"] != Phase.RUN:
		return Vector3.INF
	return Route.at(ride["i"], ride["from_hub"], metres(ride["i"], ride["run"]["age"])) * (inside if inside.is_finite() else Sites.seat(ride["seat"]))


## They changed their mind, and may still be seen in the pod for a moment. The doors do not take them.
func step_off(who: int) -> void:
	var ride := ride_of(who)
	leave(who)
	if not ride.is_empty() and ride["run"]["phase"] == Phase.BOARDING:
		fresh[who] = {"i": ride["i"], "in_hub": ride["from_hub"], "seat": ride["seat"], "age": 0.0}


## Take over from another desk, with what it told and where everybody is. Who had only just come in
## was not told, so nobody who stands in a pod is taken along before they have stepped out once.
func take_over(told: Dictionary[int, Dictionary], people: Dictionary) -> void:
	runs = told.duplicate(true)
	fresh.clear()
	for who: int in people:
		if not ride_of(who).is_empty():
			continue
		for i in Sites.count():
			for in_hub: bool in [true, false]:
				if Sites.in_pod(i, in_hub, people[who]):
					fresh[who] = {"i": i, "in_hub": in_hub, "seat": 0, "age": 0.0}


## Only these are still in the game.
func keep_only(who: Array) -> void:
	for run: Dictionary in runs.values():
		for rider: int in run["hub"].keys() + run["stop"].keys():
			if not rider in who:
				leave(rider)


static func seat_at(i: int, from_hub: bool, age: float, seat: int) -> Vector3:
	return Route.at(i, from_hub, metres(i, age)) * Sites.seat(seat)


## `people` is where everybody is who could ride: {player: place in world metres}. Returns those who
## have arrived: [player, stop, whether it was in the hub, seat].
func tick(delta: float, people: Dictionary) -> Array[Array]:
	var arrived: Array[Array] = []
	for who: int in fresh.keys():
		var row := fresh[who]
		row["age"] += delta
		if not people.has(who) or row["age"] > LAND and not Sites.in_pod(row["i"], row["in_hub"], people[who]):
			fresh.erase(who)
	for i: int in runs.keys():
		var run := runs[i]
		run["age"] += delta
		if run["phase"] == Phase.RUN:
			if run["age"] >= whole(i):
				for from_hub: bool in [true, false]:
					var riders: Dictionary = run["hub" if from_hub else "stop"]
					for who: int in riders:
						arrived.append([who, i, not from_hub, riders[who]])
						fresh[who] = {"i": i, "in_hub": not from_hub, "seat": riders[who], "age": 0.0}
				runs.erase(i)
		elif run["hub"].is_empty() and run["stop"].is_empty():
			runs.erase(i)
		elif run["age"] >= run["ready"] and (run["age"] >= WAIT or not _awaited(i, run, people)):
			_sweep(i, people)
			run["phase"] = Phase.RUN
			run["age"] = 0.0
	return arrived


# Whether anybody is still about to get in, or out, at either end.
func _awaited(i: int, run: Dictionary, people: Dictionary) -> bool:
	for who: int in people:
		if not ride_of(who).is_empty():
			continue
		for from_hub: bool in [true, false]:
			var riders: Dictionary = run["hub" if from_hub else "stop"]
			if fresh.has(who) and Sites.in_pod(i, from_hub, people[who]):
				return true
			if not is_full(riders) and is_coming(i, from_hub, people[who], not riders.is_empty()):
				return true
	return false


## Whether somebody at `spot` looks like they want to come too. Where somebody has boarded already
## that is all of the platform before this bay. At the other end it is only right at the doors.
static func is_coming(i: int, from_hub: bool, spot: Vector3, company: bool) -> bool:
	if Sites.in_pod(i, from_hub, spot):
		return false  # They come along anyway.
	if not company:
		var bay := Sites.bay_at(spot)
		return not bay.is_empty() and bay["i"] == i and bay["in_hub"] == from_hub
	var gap := _gap(i, from_hub, spot)
	if gap > NEAR:
		return false
	# In the hub the bays lie side by side.
	return not from_hub or range(Sites.count()).all(func(other: int) -> bool: return other == i or _gap(other, true, spot) >= gap)


# From the doors, on the platform.
static func _gap(i: int, from_hub: bool, spot: Vector3) -> float:
	var at := Sites.bay_of(i, from_hub).affine_inverse() * spot
	return INF if absf(at.y) > 2.5 or at.z > Sites.POD + Sites.POD_LONG else Vector2(at.x, minf(at.z, 0.0)).length()


# Whoever stands inside when the doors close comes along, but not those who have only just come in.
func _sweep(i: int, people: Dictionary) -> void:
	for from_hub: bool in [true, false]:
		for who: int in people:
			if Sites.in_pod(i, from_hub, people[who]) and ride_of(who).is_empty() and not fresh.has(who):
				_seat(i, who, from_hub)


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
		if _number(all[k]) and _number(all[k + 1]) and not is_full(riders):
			riders[int(all[k])] = clampi(int(all[k + 1]), 0, Sites.SEATS.size() - 1)
	return riders


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))
