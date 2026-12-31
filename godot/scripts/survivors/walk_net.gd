extends RefCounted
## What one player's game tells the others of the survivors who walk with that player, and what the
## server makes of it. A row is [who, x, y, z, yaw, pace, how, what they last said].
##
## The game of whoever leads them thinks for them, as for dogs. But the infected are the server's, so
## it has something standing where they are for the infected to go after, and passes the bites on.

const People := preload("res://scripts/survivors/survivor_people.gd")

enum How { UP, LOW, DOWN, AWAY }  # On their feet, crouching, on the ground, or sitting in a vehicle.

const OP := "ow_walk"
const MOST_EACH := 2
const ROW := 8
const SEEN_FROM := 180.0
const LEAST_MS := 90
const FORGET := 3000
const LEASH := 260.0  # They are never this far from whoever leads them and still told of.


## Something for the infected to go after, where a survivor is.
class StandIn extends CharacterBody3D:
	var who := 0
	var how := 0
	var bitten := Callable()  # Of (who, how hard).

	func _init() -> void:
		collision_layer = 0
		collision_mask = 0

	func take_bite(damage: float) -> void:
		if how != How.DOWN:
			bitten.call(who, damage)


## Rows as they may be drawn, or none.
static func clean(list: Variant) -> Array:
	var good := []
	if list is not Array:
		return good
	for row: Variant in (list as Array).slice(0, MOST_EACH):
		if row is not Array or row.size() != ROW or not (row as Array).all(func(n: Variant) -> bool: return typeof(n) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(n)) and absf(float(n)) < 1.0e7):
			continue
		if People.is_one(row[0]):
			good.append([int(row[0]), float(row[1]), float(row[2]), float(row[3]), float(row[4]), clampf(row[5], 0.0, 12.0), clampi(int(row[6]), 0, How.size() - 1), int(row[7])])
	return good


## By the server: what is passed on to those near enough, or nothing.
static func server_accept(rec: Dictionary, data: Dictionary, now_ms: int, zone: Node3D, bitten: Callable) -> Dictionary:
	if now_ms < int(rec.get("walk_ok", 0)):
		return {}
	rec["walk_ok"] = now_ms + LEAST_MS
	var by: Vector3 = zone.to_local(rec["body"].global_position)
	var rows := clean(data.get("d")).filter(func(row: Array) -> bool: return Vector3(row[1], row[2], row[3]).distance_to(by) < LEASH)
	var had: Dictionary = rec.get_or_add("walkers", {})
	for who: int in had.keys():
		if not rows.any(func(row: Array) -> bool: return row[0] == who):
			had[who].queue_free()
			had.erase(who)
	for row: Array in rows:
		if not had.has(row[0]):
			had[row[0]] = StandIn.new()
			had[row[0]].who = row[0]
			had[row[0]].bitten = bitten
			zone.add_child(had[row[0]])
		had[row[0]].position = Vector3(row[1], row[2], row[3])
		had[row[0]].how = row[6]
	rec["walk_at"] = now_ms
	return {"op": OP, "t": OP, "id": int(rec.get("id", 0)), "d": rows}


## By the server: those the infected may go after.
static func prey(rec: Dictionary, zone: Node3D, now_ms: int) -> Array[Node3D]:
	var found: Array[Node3D] = []
	if not rec.has("walkers"):
		return found
	if now_ms - int(rec.get("walk_at", 0)) > FORGET:
		drop(rec)
		return found
	for body: StandIn in rec["walkers"].values():
		if body.how in [How.UP, How.LOW] and not zone.in_camp(body.global_position):
			found.append(body)
	return found


static func drop(rec: Dictionary) -> void:
	for body: Node in rec.get("walkers", {}).values():
		body.queue_free()
	rec.erase("walkers")
