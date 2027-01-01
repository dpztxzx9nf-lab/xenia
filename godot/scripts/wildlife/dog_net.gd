extends RefCounted
## What one player's game tells the others of its dogs, and what the server lets through.
## `st` is a stick that lies or flies about: [x, y, z, yaw]. `ask` is what they want of a dog of somebody else:
## [whose, which Ask, x, y, z, yaw, a number that tells one ask from the next].
## A row is [breed:fur, x, y, z, yaw, pace, pose, bits, barks]. dog_guests.gd draws them.

const Breeds := preload("res://scripts/wildlife/dog_breeds.gd")
const Body := preload("res://scripts/wildlife/dog_body.gd")

const MOST_EACH := 4  # As many as walk with one player.
const ROW := 9
const SEEN_FROM := 220.0
const LEAST_MS := 100
const STICK_BIT := 16
const CAB_BIT := 32  # The place and the yaw are in the space of the pod that its person rides in.
const LOAD_SHIFT := 8  # From here on up the bits say what it carries: one more than its Pickup.Kind.

enum Ask { PET, THROW }


## Rows as they may be drawn, or none. The server asks this as well.
static func clean(list: Variant) -> Array:
	var good := []
	if list is not Array:
		return good
	for row: Variant in list.slice(0, MOST_EACH):
		if row is not Array or row.size() != ROW or row[0] is not String:
			continue
		if not (row as Array).slice(1).all(func(n: Variant) -> bool: return typeof(n) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(n)) and absf(float(n)) < 1.0e6):
			continue
		var breed := String(row[0]).get_slice(":", 0)
		if not Breeds.known(breed) or String(row[0]).length() > 40:
			continue
		var fur := String(row[0]).get_slice(":", 1) if ":" in row[0] else ""
		good.append(["%s:%s" % [breed, Body.coat_of(breed, fur)]] + row.slice(1))
	return good


## By the server: what one player's game says of its dogs, for those near enough to see them.
static func server_accept(rec: Dictionary, data: Dictionary, now_ms: int) -> Dictionary:
	if now_ms < int(rec.get("dogs_ok", 0)):
		return {}
	rec["dogs_ok"] = now_ms + LEAST_MS
	var packet := {"op": "ow_dogs", "t": "ow_dogs", "id": int(rec.get("id", 0)), "d": clean(data.get("d"))}
	for key: String in ["st", "ask"]:
		var row := numbers(data.get(key), 4 if key == "st" else 7)
		if not row.is_empty():
			packet[key] = row
	return packet


## That many plain numbers, or none.
static func numbers(list: Variant, long: int) -> Array:
	if list is not Array or list.size() != long or not (list as Array).all(func(n: Variant) -> bool: return typeof(n) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(n)) and absf(float(n)) < 1.0e9):
		return []
	return list
