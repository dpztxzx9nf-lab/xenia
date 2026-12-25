extends RefCounted
## The four gadgets a player can carry: what they are called, how many fit, and what they cost.

const ORDER: Array[String] = ["molotov", "frag", "c4", "tripwire"]
const SPECS := {
	"molotov": {"label": "Molotov Cocktail", "verb": "Throw", "most": 4, "price": 14, "tint": Color("FF8A2E")},
	"frag": {"label": "Frag Grenade", "verb": "Throw", "most": 4, "price": 20, "tint": Color("A9C46A")},
	"c4": {"label": "C4 Charge", "verb": "Stick", "most": 6, "price": 30, "tint": Color("FF4A3D")},
	"tripwire": {"label": "Tripwire Flare", "verb": "Place", "most": 3, "price": 16, "tint": Color("FFC23D")},
}

## How often a container has one of these besides its usual find, and then which, by weight.
const FINDS := {
	"locker": [0.34, {"frag": 3, "tripwire": 3, "c4": 1}],
	"toolbox": [0.42, {"tripwire": 4, "c4": 3, "molotov": 1}],
	"dumpster": [0.42, {"molotov": 6, "tripwire": 1}],
	"supply": [0.35, {"frag": 3, "c4": 3, "tripwire": 2}],
	"ammo": [0.40, {"frag": 5, "c4": 2, "molotov": 2}],
}


static func is_one(id: String) -> bool:
	return SPECS.has(id)


static func label_of(id: String) -> String:
	return SPECS[id]["label"]


static func most_of(id: String) -> int:
	return SPECS[id]["most"]


static func tint_of(id: String) -> Color:
	return SPECS[id]["tint"]


## The rows the Trading Post sells them from.
static func goods() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for id in ORDER:
		rows.append({"id": id, "label": SPECS[id]["label"], "price": SPECS[id]["price"]})
	return rows


## What a container of this kind also holds this time, or "" for nothing.
static func roll(kind: String, dice: RandomNumberGenerator) -> String:
	if not FINDS.has(kind) or dice.randf() >= float(FINDS[kind][0]):
		return ""
	var weights: Dictionary = FINDS[kind][1]
	var total := 0
	for id: String in weights:
		total += int(weights[id])
	var pick := dice.randi_range(1, total)
	for id: String in weights:
		pick -= int(weights[id])
		if pick <= 0:
			return id
	return ""
