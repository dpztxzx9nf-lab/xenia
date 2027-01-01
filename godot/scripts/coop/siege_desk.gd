extends RefCounted
## The planks, steel panels, breaching charges and cameras that players put up in a shared world, and
## the holes that their charges made. The world server has one of these for whoever comes later, and
## says through it what every game has to know. Places are in world metres.
##
## A piece goes by its owner and the number that it has in their game. It stands until it is taken
## down or broken, or its owner leaves.

const OP := "ow_siege"
const ALL := "ow_sieges"

enum What { PUT, BOARD, GONE, BLAST }
enum Piece { PLANKS, STEEL, CHARGE, CAMERA }
## Why a piece is gone. A camera that was shot still hangs there until its owner clears it.
enum Why { TAKEN, BROKEN }

const MOST: Array[int] = [8, 8, 3, 6]  # As in siege_tactics_manager.gd, for one player.
const SIZES: Array[Vector2] = [Vector2(3.2, 3.0), Vector2(2.5, 3.1), Vector2.ONE, Vector2.ONE]
const BOARDS := 5
const NEAR := 50.0  # Metres. A game tells of its own pieces this near, also after it was cut off...
const PUT_REACH := 60.0  # ...and the server takes them from a little further.
const HIT_REACH := 110.0
const BLAST_REACH := 400.0
const HOLES := 80
const A_PACKET := 30
const A_SECOND := 8.0  # Messages from one player.
const SPARE := 20.0

var rows: Dictionary[String, Dictionary] = {}  # "owner number" -> the message that it was put up with.
var holes: Array[Array] = []  # [x, y, z, ahead x, ahead z]

var _allowed: Dictionary[int, Array] = {}  # Player -> [messages left, when that was].


static func key_of(owner: int, number: int) -> String:
	return "%d %d" % [owner, number]


## What `data` says in clean words, or nothing if it cannot be. `from` said it.
static func checked(data: Dictionary, from: int) -> Dictionary:
	if not ["w", "n"].all(func(key: String) -> bool: return _is_number(data.get(key))):
		return {}
	var word := {"w": int(data["w"]), "o": from, "n": posmod(int(data["n"]), 1 << 24)}
	match word["w"]:
		What.PUT:
			if not _is_place(data.get("p"), 3) or not _is_place(data.get("s"), 2) or not _is_number(data.get("y")) or not _is_number(data.get("k")):
				return {}
			var kind := int(data["k"])
			if kind < 0 or kind >= Piece.size():
				return {}
			var most := SIZES[kind]
			word.merge({"k": kind, "p": _place(data["p"]), "y": snappedf(wrapf(data["y"], -PI, PI), 0.001), "s": [clampf(data["s"][0], 0.4, most.x), clampf(data["s"][1], 0.4, most.y)],
				"b": int(data["b"]) & ((1 << BOARDS) - 1) if _is_number(data.get("b")) else 0, "c": data.get("c") == true, "d": data.get("d") == true})
		What.BOARD, What.GONE:
			if not _is_number(data.get("o")) or not _is_number(data.get("i")):
				return {}
			word["o"] = int(data["o"])
			word["i"] = clampi(int(data["i"]), 0, BOARDS - 1)
			word["v"] = _place(data["v"]) if _is_place(data.get("v"), 3) else [0.0, 0.0, 0.0]
		What.BLAST:
			if not _is_place(data.get("p"), 3) or not _is_place(data.get("v"), 3):
				return {}
			word.merge({"p": _place(data["p"]), "v": _place(data["v"]), "r": clampi(int(data["r"]), 0, 2) if _is_number(data.get("r")) else 0, "h": data.get("h") == true})
		_:
			return {}
	return word


## `from` says it, and stands at `here`. Gives what the others have to hear, or nothing.
func hear(from: int, here: Vector3, data: Dictionary, now: float) -> Dictionary:
	var word := checked(data, from)
	if word.is_empty() or not _may(from, now):
		return {}
	match word["w"]:
		What.PUT:
			if here.distance_to(spot_of(word)) > PUT_REACH:
				return {}
			var key := key_of(from, word["n"])
			if not rows.has(key) and rows.values().filter(func(row: Dictionary) -> bool: return row["o"] == from and row["k"] == word["k"]).size() >= MOST[word["k"]]:
				return {}
		What.BOARD, What.GONE:
			var row: Dictionary = rows.get(key_of(word["o"], word["n"]), {})
			# By hand only its owner takes one down.
			if row.is_empty() or word["o"] != from and (here.distance_to(spot_of(row)) > HIT_REACH or word["w"] == What.GONE and word["i"] == Why.TAKEN):
				return {}
		What.BLAST:
			if here.distance_to(spot_of(word)) > BLAST_REACH or not rows.has(key_of(from, word["n"])):
				return {}
	return word if note(word) else {}


## True if that is news.
func note(word: Dictionary) -> bool:
	var key := key_of(word["o"], word["n"])
	match word["w"]:
		What.PUT:
			rows[key] = word
		What.BOARD:
			var bit := 1 << int(word["i"])
			if not rows.has(key) or rows[key]["k"] != Piece.PLANKS or rows[key]["b"] & bit:
				return false
			rows[key]["b"] |= bit
		What.GONE:
			if not rows.has(key) or rows[key]["d"] and word["i"] == Why.BROKEN:
				return false
			if rows[key]["k"] == Piece.CAMERA and word["i"] == Why.BROKEN:
				rows[key]["d"] = true
			else:
				rows.erase(key)
		What.BLAST:
			rows.erase(key)
			if word["h"]:
				if holes.size() >= HOLES:
					holes.pop_front()
				holes.append(word["p"] + [word["v"][0], word["v"][2]])
	return true


static func spot_of(row: Dictionary) -> Vector3:
	return Vector3(row["p"][0], row["p"][1], row["p"][2])


## A player has gone. Gives what the others have to hear.
func forget(who: int) -> Array[Dictionary]:
	_allowed.erase(who)
	var words: Array[Dictionary] = []
	for key: String in rows.keys():
		if rows[key]["o"] == who:
			words.append({"w": What.GONE, "o": who, "n": rows[key]["n"], "i": Why.TAKEN, "v": [0.0, 0.0, 0.0]})
			rows.erase(key)
	return words


## All of it, for somebody who has just come.
func packets() -> Array[Dictionary]:
	var told: Array[Dictionary] = []
	var all := rows.values()
	for i in range(0, all.size(), A_PACKET):
		told.append({"op": ALL, "rows": all.slice(i, i + A_PACKET)})
	if not holes.is_empty():
		told.append({"op": ALL, "holes": holes})
	return told


func _may(who: int, now: float) -> bool:
	var left: Array = _allowed.get(who, [SPARE, now])
	var has := minf(SPARE, float(left[0]) + (now - float(left[1])) * A_SECOND)
	_allowed[who] = [maxf(has - 1.0, 0.0), now]
	return has >= 1.0


static func _place(row: Array) -> Array:
	return row.map(func(value: float) -> float: return snappedf(value, 0.001))


static func _is_place(value: Variant, long: int) -> bool:
	return value is Array and value.size() == long and value.all(_is_number)


static func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and absf(value) < 1e8
