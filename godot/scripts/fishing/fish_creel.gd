extends RefCounted
## The fish that the player carries, and the log of all they ever landed. Kept on this computer by
## the signed-in name, as the meat of a hunt is.

signal changed

const Catalog := preload("res://scripts/fishing/fish_catalog.gd")
const Keep := preload("res://scripts/wildlife/wildlife_save.gd")
const QuietSave := preload("res://scripts/quiet_save.gd")

const PATH := "user://xenia_fishing.json"
const VERSION := 1
const ROOM := 12
const LEARNS := 0.011  # How much more line each kind in the log is good for.

static var path := PATH

var fish: Array[Dictionary] = []  # {"id", "kg", "sick", "legend"}
var fillets := 0  # Meals that are left of a fish that was cut up.
var log: Dictionary[String, Dictionary] = {}  # Species -> {"n", "best", "sick"}
var legends: Dictionary[String, int] = {}
var owner := ""


func _init() -> void:
	owner = Keep.owner_key()
	_read()


## A run without a screen is a test or a server, and never touches the file of a player.
static func allowed() -> bool:
	return path != PATH or DisplayServer.get_name() != "headless"


# What is carried

## Puts it in and writes it down. Says {"first", "record", "let_go"}: a new kind, the best one so far,
## and the name of what had to go back into the water for it.
func land(id: String, kilos: float, sick := false, legend := "") -> Dictionary:
	var told := {"first": not log.has(id), "record": false, "let_go": ""}
	var line: Dictionary = log.get(id, {"n": 0, "best": 0.0, "sick": 0})
	told["record"] = not told["first"] and kilos > float(line["best"])
	line["n"] += 1
	line["best"] = maxf(line["best"], kilos)
	line["sick"] += 1 if sick else 0
	log[id] = line
	if legend != "":
		legends[legend] = legends.get(legend, 0) + 1
	fish.append({"id": id, "kg": kilos, "sick": sick, "legend": legend})
	if fish.size() > ROOM:
		var least := 0
		for i in fish.size():
			if worth(i) < worth(least):
				least = i
		told["let_go"] = Catalog.name_of(fish[least]["id"], fish[least]["sick"], fish[least]["legend"])
		fish.remove_at(least)
	save()
	changed.emit()
	return told


func worth(i: int) -> int:
	return Catalog.worth(fish[i]["id"], fish[i]["kg"], fish[i]["sick"], fish[i]["legend"])


func title(i: int) -> String:
	return Catalog.name_of(fish[i]["id"], fish[i]["sick"], fish[i]["legend"])


func label(i: int) -> String:
	return "%s, %s" % [title(i), Catalog.weight_words(fish[i]["kg"])]


## Hands one over for good, and says what it was.
func give(i: int) -> Dictionary:
	if i < 0 or i >= fish.size():
		return {}
	var gone := fish[i]
	fish.remove_at(i)
	save()
	changed.emit()
	return gone


## How much more the line takes than that of somebody who has never fished.
func line_grade() -> float:
	return 1.0 + LEARNS * log.size() + 0.03 * legends.size()


# Food

## Nobody eats an infected one, and nobody cuts up a legend.
func _edible(i: int) -> bool:
	return not fish[i]["sick"] and fish[i]["legend"] == ""


func meals() -> int:
	var all := fillets
	for i in fish.size():
		if _edible(i):
			all += Catalog.meals(fish[i]["kg"])
	return all


## Takes enough for one meal. The smallest is cut up first.
func take_meal() -> bool:
	if fillets < 1:
		var least := _smallest(func(i: int) -> bool: return _edible(i))
		if least < 0:
			return false
		fillets += Catalog.meals(fish[least]["kg"])
		fish.remove_at(least)
	fillets -= 1
	save()
	changed.emit()
	return true


# Bait

func small_ones() -> int:
	var count := 0
	for i in fish.size():
		if _baitable(i):
			count += 1
	return count


func take_small() -> bool:
	var least := _smallest(_baitable)
	if least < 0:
		return false
	give(least)
	return true


func _baitable(i: int) -> bool:
	return _edible(i) and (Catalog.FISH[fish[i]["id"]].has("small") or fish[i]["kg"] < 0.35)


func _smallest(fits: Callable) -> int:
	var least := -1
	for i in fish.size():
		if fits.call(i) and (least < 0 or fish[i]["kg"] < fish[least]["kg"]):
			least = i
	return least


# The file

func save() -> void:
	if not allowed():
		return
	var all := _all()
	var owners: Dictionary = all["owners"] if all.get("owners") is Dictionary else {}
	owners[owner] = {"fish": fish, "fillets": fillets, "log": log, "legends": legends}
	all["version"] = VERSION
	all["owners"] = owners
	QuietSave.put(path, JSON.stringify(all, "\t"))


func _all() -> Dictionary:
	if not allowed() or not FileAccess.file_exists(path):
		return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK or parser.data is not Dictionary:
		return {}
	return parser.data


## Anybody could have edited the file, so nothing in it is taken as it is.
func _read() -> void:
	var owners: Variant = _all().get("owners")
	var mine: Variant = owners.get(owner) if owners is Dictionary else null
	if mine is not Dictionary:
		return
	fillets = int(Keep.number(mine.get("fillets"), 0.0, 0.0, 999.0))
	if mine.get("fish") is Array:
		for row: Variant in mine["fish"]:
			if row is Dictionary and row.get("id") is String and Catalog.known(row["id"]) and fish.size() < ROOM:
				var legend: Variant = row.get("legend")
				fish.append({"id": row["id"], "kg": _weight(row["id"], row.get("kg")), "sick": row.get("sick") == true,
					"legend": legend if legend is String and Catalog.LEGENDS.has(legend) and Catalog.LEGENDS[legend]["fish"] == row["id"] else ""})
	if mine.get("log") is Dictionary:
		for id: Variant in mine["log"]:
			var row: Variant = mine["log"][id]
			if id is String and Catalog.known(id) and row is Dictionary:
				log[id] = {"n": int(Keep.number(row.get("n"), 1.0, 1.0, 1e6)), "best": _weight(id, row.get("best")), "sick": int(Keep.number(row.get("sick"), 0.0, 0.0, 1e6))}
	if mine.get("legends") is Dictionary:
		for id: Variant in mine["legends"]:
			if id is String and Catalog.LEGENDS.has(id):
				legends[id] = int(Keep.number(mine["legends"][id], 1.0, 1.0, 1e6))


static func _weight(id: String, value: Variant) -> float:
	var kg: Array = Catalog.FISH[id]["kg"]
	return Keep.number(value, kg[1], kg[0], maxf(float(kg[2]) * 1.7, 1.0))
