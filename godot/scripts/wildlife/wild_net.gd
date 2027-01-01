extends RefCounted
## What the games of several players tell each other of the wild animals, and what the server lets through.
## One game thinks for a herd and says how it goes: "g" holds rows of [sort x, y, z, 1 if that player is far off,
## [animals]], and an animal is [which, x, y, z, yaw, pace, how it holds itself, health, calls, snaps, coat].
## Of a dead one the pace is how much of it has been eaten, and how it holds itself the seconds until it gets
## up as one of the infected, or 0,
## and the calls how shot up it is, in hundredths.
## "h", "d", "b" and "m" in the other message are hits, bodies that were dressed, bites, and what else became
## of a body: how much of it is eaten, 1 if the infected killed it or 2 if a dog moved it, and where it is.

const Shapes := preload("res://scripts/wildlife/wild_shapes.gd")
const Birds := preload("res://scripts/wildlife/bird_body.gd")

const STATE := "ow_wild"
const DEED := "ow_wild_do"
const BITTEN := "ow_bitten"
const ROW := 11
const MOST_GROUPS := 6
const MOST_ROWS := 14
const MOST_DEEDS := 8
const HEARD_FROM := 340.0
const LEAST_MS := 60
const DEED_MS := 25
const HELD_UP_MS := 300
const BITE_MS := 330
const HARDEST_HIT := 80.0
const HARDEST_BITE := 60.0


static func _numbers(list: Variant, count: int) -> bool:
	return list is Array and list.size() == count and (list as Array).all(func(n: Variant) -> bool: return typeof(n) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(n)) and absf(float(n)) < 1.0e6)


static func clean_state(data: Dictionary) -> Array:
	var good := []
	var groups: Variant = data.get("g")
	if groups is not Array:
		return good
	for group: Variant in groups.slice(0, MOST_GROUPS):
		if group is not Array or group.size() != 5 or not _numbers(group.slice(0, 4), 4) or group[4] is not Array:
			continue
		var rows := []
		for row: Variant in group[4].slice(0, MOST_ROWS):
			if row is Array and row.size() == ROW and _numbers(row.slice(0, ROW - 1), ROW - 1) and row[ROW - 1] is String and (Shapes.known(row[ROW - 1]) or Birds.known(row[ROW - 1])):
				rows.append(row)
		good.append(group.slice(0, 4) + [rows])
	return good


## [hits, dressed, bites, marks], each as it may be used.
static func clean_deeds(data: Dictionary) -> Array:
	var made := [[], [], [], []]
	for i in 4:
		var list: Variant = data.get(["h", "d", "b", "m"][i])
		if list is Array:
			for row: Variant in list.slice(0, MOST_DEEDS):
				# The last number of a hit says where it went in, see hunt.gd. Older games leave it out.
				if _numbers(row, [8, 4, 5, 10][i]) or i == 0 and _numbers(row, 9):
					made[i].append(row)
	for hit: Array in made[0]:
		hit[4] = clampf(hit[4], 0.0, HARDEST_HIT)
	for bite: Array in made[2]:
		bite[1] = clampf(bite[1], 0.0, HARDEST_BITE)
	return made


## By the server: what to pass on to whoever is near, or nothing.
static func server_accept(rec: Dictionary, data: Dictionary, now_ms: int) -> Dictionary:
	var op := String(data.get("op", ""))
	var last := "wild_ok" if op == STATE else "wild_did"
	# A few may come at once, when the line was held up. What is held back is a flood.
	var due := maxi(int(rec.get(last, 0)), now_ms)
	if due > now_ms + HELD_UP_MS:
		return {}
	rec[last] = due + (LEAST_MS if op == STATE else DEED_MS)
	var made := {"op": op, "t": op, "id": int(rec.get("id", 0))}
	if op == STATE:
		made["g"] = clean_state(data)
		return made if not made["g"].is_empty() else {}
	var deeds := clean_deeds(data)
	made.merge({"h": deeds[0], "d": deeds[1], "b": deeds[2], "m": deeds[3]})
	return made if deeds.any(func(list: Array) -> bool: return not list.is_empty()) else {}


## How much of a bite that a player's own game reports counts, or 0. It can only ever hurt who says so.
static func server_bite(rec: Dictionary, data: Dictionary, now_ms: int) -> float:
	var harm: Variant = data.get("d")
	if typeof(harm) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(harm)) or now_ms < int(rec.get("bitten_ok", 0)):
		return 0.0
	rec["bitten_ok"] = now_ms + BITE_MS
	return clampf(float(harm), 0.0, HARDEST_BITE)
