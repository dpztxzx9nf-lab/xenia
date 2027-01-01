extends RefCounted
## The one between two players who trade. It runs where the zombies do: on the dedicated server, or
## in the game of whoever keeps a relay world. It knows who sits at a table with whom, what each has
## laid down, and that both said yes to the very same two piles. Then it tells both at once, and
## their own games hand over and take (see swaps.gd). What anybody lays down, it never changes: a
## new pile takes back what both had said.
##
##   where   id -> Vector3 in world metres, or Vector3.INF for somebody who cannot trade now
##   tell    (id, words) for one player
##   busy    id -> whether they are in a match

const REACH := 5.0  # To ask. Poses arrive a moment late,
const LET_GO := 8.0  # and nobody has to stand still.
const ASK_TIME := 15.0
const MOST_ROWS := 40
const MOST_OF_ONE := 99999
const BEAT := 0.25

var where: Callable
var tell: Callable
var busy: Callable
## By number: {who: [a, b], piles: [[], []], rev, laid: [0, 0], yes: [false, false]}.
var tables: Dictionary[int, Dictionary] = {}
var asked: Dictionary[Array, float] = {}  # [from, to] -> how long that still stands.

var _next := randi_range(1, 1 << 29)
var _since := 0.0


func forget() -> void:
	tables.clear()
	asked.clear()


func table_of(id: int) -> int:
	for n in tables:
		if id in tables[n]["who"]:
			return n
	return 0


func handle(from: int, data: Dictionary) -> void:
	match data.get("do"):
		"hello":
			tell.call(from, {"do": "here"})
		"ask":
			_ask(from, int(data["to"]) if ClanPass.number(data.get("to")) else 0)
		"lay":
			_lay(from, data)
		"yes":
			_agree(from, data)
		"off":
			if ClanPass.number(data.get("n")) and table_of(from) == int(data["n"]):
				_shut(table_of(from), "left", from)


func _ask(from: int, to: int) -> void:
	var why := ""
	if to == from or to == 0 or not _near(from, to, REACH):
		why = "far"
	elif table_of(from) != 0 or table_of(to) != 0 or _fights(from) or _fights(to):
		why = "busy"
	if why != "":
		tell.call(from, {"do": "no", "why": why})
		return
	if not asked.has([to, from]):
		if not asked.has([from, to]):
			tell.call(to, {"do": "asked", "by": from, "s": ASK_TIME})
		asked[[from, to]] = ASK_TIME
		tell.call(from, {"do": "sent", "to": to})
		return
	# They had asked already, so that is a yes.
	for pair: Array in asked.keys():
		if from in pair or to in pair:
			asked.erase(pair)
	_next += 1
	tables[_next] = {"who": [to, from], "piles": [[], []], "rev": 0, "laid": [0, 0], "yes": [false, false]}
	for i in 2:
		tell.call(tables[_next]["who"][i], {"do": "open", "n": _next, "with": tables[_next]["who"][1 - i]})


func _lay(from: int, data: Dictionary) -> void:
	var n := table_of(from)
	if n == 0 or not ClanPass.number(data.get("n")) or int(data["n"]) != n:
		return
	var table := tables[n]
	table["piles"][table["who"].find(from)] = clean(data.get("rows"))
	# Said back to them, so that they know that this one has arrived.
	table["laid"][table["who"].find(from)] = clampi(int(data["k"]), 0, 1 << 30) if ClanPass.number(data.get("k")) else 0
	table["rev"] += 1
	table["yes"] = [false, false]
	_say(n)


func _agree(from: int, data: Dictionary) -> void:
	var n := table_of(from)
	if n == 0 or not ClanPass.number(data.get("n")) or int(data["n"]) != n or not ClanPass.number(data.get("rev")):
		return
	var table := tables[n]
	# What they said yes to is not what lies there any more.
	if int(data["rev"]) != table["rev"] or table["piles"] == [[], []]:
		_say(n)
		return
	table["yes"][table["who"].find(from)] = data.get("ok", true) == true
	if table["yes"] != [true, true]:
		_say(n)
		return
	tables.erase(n)
	for id: int in table["who"]:
		tell.call(id, {"do": "done", "n": n, "rev": table["rev"]})


## How it lies there, for both, each from their own side.
func _say(n: int) -> void:
	var table := tables[n]
	for i in 2:
		tell.call(table["who"][i], {"do": "lies", "n": n, "rev": table["rev"], "k": table["laid"][i], "rows": table["piles"][1 - i], "yes": table["yes"][1 - i], "me": table["yes"][i]})


func _shut(n: int, why: String, by := 0) -> void:
	var who: Array = tables[n]["who"]
	tables.erase(n)
	for id: int in who:
		tell.call(id, {"do": "shut", "n": n, "why": why if id != by else ""})


## Somebody has left the world.
func gone(id: int) -> void:
	if table_of(id) != 0:
		_shut(table_of(id), "left", id)
	for pair: Array in asked.keys():
		if id in pair:
			asked.erase(pair)


func tick(delta: float) -> void:
	_since += delta
	if _since < BEAT:
		return
	for pair: Array in asked.keys():
		asked[pair] -= _since
		if asked[pair] <= 0.0:
			asked.erase(pair)
	_since = 0.0
	for n: int in tables.keys():
		var who: Array = tables[n]["who"]
		if not _near(who[0], who[1], LET_GO) or _fights(who[0]) or _fights(who[1]):
			_shut(n, "far")


func _near(one: int, two: int, reach: float) -> bool:
	var a: Vector3 = where.call(one)
	var b: Vector3 = where.call(two)
	return a.is_finite() and b.is_finite() and a.distance_to(b) <= reach


func _fights(id: int) -> bool:
	return busy.is_valid() and busy.call(id)


## A pile as it may be passed on: [id, how many, what there is to say of it]. Whether there is such
## a thing, and what it is worth, each game finds out for itself.
static func clean(raw: Variant) -> Array:
	var made := []
	var seen := {}
	if raw is Array:
		for row: Variant in raw.slice(0, MOST_ROWS):
			if row is not Array or row.size() < 2 or row[0] is not String or row[0] == "" or row[0].length() > 48 or seen.has(row[0]):
				continue
			if not ClanPass.number(row[1]) or int(row[1]) < 1 or int(row[1]) > MOST_OF_ONE:
				continue
			seen[row[0]] = true
			made.append([row[0], int(row[1]), _more(row[2] if row.size() > 2 else null)])
	return made


static func _more(raw: Variant) -> Dictionary:
	var made := {}
	if raw is not Dictionary:
		return made
	for key: String in ["tier", "dirt", "mag", "spare", "kg"]:
		if ClanPass.number(raw.get(key)):
			made[key] = clampf(float(raw[key]), 0.0, 9999.0)
	for key: String in ["fish", "legend"]:
		if raw.get(key) is String and raw[key].length() <= 48:
			made[key] = raw[key]
	if raw.get("sick") == true:
		made["sick"] = true
	if raw.get("parts") is Array:
		made["parts"] = raw["parts"].slice(0, 10).filter(func(part: Variant) -> bool: return part is String and part.length() <= 48)
	return made
