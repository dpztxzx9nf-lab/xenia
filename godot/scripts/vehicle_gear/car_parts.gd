extends RefCounted
## The parts that can be bolted onto a vehicle, and what each of them does. Only numbers and words live
## here, so the dedicated server can read them without loading a model or a sound.
##
## A vehicle has seven places for a part. Everything on it together is its build: one whole number with
## three bits for each place, which is what goes over the network and into the save. A part only ever
## adds something. A bare vehicle drives as it always did.
##
## Parts are big. They lie about as loot like any other thing, are carried in both hands, ride in a
## trunk, where each takes several slots, and never go into a pack.

const ITEM := "car_"  # In front of the id, wherever a part is a thing: on the ground or in a trunk.
const HELI := "helicopter"
const CARS: Array[String] = ["dune_buggy", "pickup_truck", "muscle_car"]
const WHEELED: Array[String] = ["dune_buggy", "pickup_truck", "muscle_car", "dirt_bike"]
const ALL: Array[String] = ["dune_buggy", "pickup_truck", "muscle_car", "dirt_bike", HELI]
const BIKE: Array[String] = ["dirt_bike"]
const BITS := 3
const MASK := (1 << BITS) - 1
const MOST := (1 << 21) - 1

const SLOTS: Array[String] = ["front", "armor", "roof", "tank", "engine", "tires", "exhaust"]
const SLOT_NAMES := {"front": "Front", "armor": "Armor", "roof": "Cargo", "tank": "Fuel", "engine": "Engine", "tires": "Tires", "exhaust": "Exhaust"}
## What can go in each place. Builds carry the number in this list, so only add to the end of one.
const CHOICES := {
	"front": ["push_bar", "bull_bar", "ram_plow", "crash_bars"],
	"armor": ["scrap_plates", "steel_plates", "heavy_plates"],
	"roof": ["roof_rack", "cargo_box"],
	"tank": ["jerry_rack", "long_tank"],
	"engine": ["intake", "supercharger"],
	"tires": ["mud_tires", "chains", "run_flats"],
	"exhaust": ["muffler"],
}
## scrap      what the garage makes it from, or 0 for one that has to be found
## size       slots in a trunk
## often      how often it turns up among finds, against the others
## ram, keep  how hard it hits, and how much of a blow to the front gets through
## hurt       how much of any damage gets through
## slots      more room in the trunk
## fuel       a bigger tank, as a share of the stock one
## pull, top  engine torque and top speed
## grip       on some surfaces
## flat       a blown tyre does this much less harm, from 0 to 1
## noise      how far the infected hear the engine
const PARTS := {
	"push_bar": {"label": "Push Bar", "fits": CARS, "scrap": 20, "size": 3, "often": 0.0, "ram": 1.3, "keep": 0.7},
	"bull_bar": {"label": "Bull Bar", "fits": CARS, "scrap": 0, "size": 3, "often": 3.0, "ram": 1.65, "keep": 0.5},
	"ram_plow": {"label": "Ram Plow", "fits": CARS, "scrap": 0, "size": 4, "often": 1.0, "ram": 2.1, "keep": 0.35},
	"crash_bars": {"label": "Crash Bars", "fits": BIKE, "scrap": 18, "size": 2, "often": 0.0, "ram": 2.1, "keep": 0.35},
	"scrap_plates": {"label": "Scrap Plates", "fits": WHEELED, "scrap": 30, "size": 3, "often": 0.0, "hurt": 0.8},
	"steel_plates": {"label": "Steel Plates", "fits": ALL, "scrap": 0, "size": 3, "often": 3.0, "hurt": 0.62},
	"heavy_plates": {"label": "Heavy Armor", "fits": CARS, "scrap": 0, "size": 4, "often": 1.0, "hurt": 0.48},
	"roof_rack": {"label": "Roof Rack", "fits": ALL, "scrap": 28, "size": 3, "often": 0.0, "slots": 4},
	"cargo_box": {"label": "Cargo Box", "fits": CARS, "scrap": 0, "size": 4, "often": 1.5, "slots": 7},
	"jerry_rack": {"label": "Jerry Can Rack", "fits": WHEELED, "scrap": 24, "size": 2, "often": 0.0, "fuel": 1.2},
	"long_tank": {"label": "Long Range Tank", "fits": ALL, "scrap": 0, "size": 3, "often": 2.0, "fuel": 1.4},
	"intake": {"label": "Cold Air Intake", "fits": WHEELED, "scrap": 0, "size": 2, "often": 3.0, "pull": 1.08, "top": 1.03},
	"supercharger": {"label": "Supercharger", "fits": CARS, "scrap": 0, "size": 3, "often": 1.0, "pull": 1.18, "top": 1.06},
	"mud_tires": {"label": "Mud Tires", "fits": WHEELED, "scrap": 0, "size": 3, "often": 3.0, "grip": {"dirt": 1.18, "sand": 1.18, "grass": 1.18, "rock": 1.12, "gravel": 1.1}},
	"chains": {"label": "Snow Chains", "fits": WHEELED, "scrap": 0, "size": 2, "often": 2.0, "grip": {"packed": 1.4, "snow": 1.4}},
	"run_flats": {"label": "Run-Flat Tires", "fits": WHEELED, "scrap": 0, "size": 3, "often": 1.5, "flat": 0.75},
	"muffler": {"label": "Big Muffler", "fits": WHEELED, "scrap": 0, "size": 2, "often": 2.5, "noise": 0.55},
}
## What the old garage sold, and what does at least the same now: [for cars, for a bike, for a helicopter].
const OLD := {
	"armor": {"cars": ["ram_plow", "steel_plates"], "bike": ["crash_bars", "steel_plates"], "air": ["steel_plates"]},
	"fuel": {"cars": ["long_tank"], "bike": ["long_tank"], "air": ["long_tank"]},
	"trunk": {"cars": ["roof_rack"], "bike": ["roof_rack"], "air": ["roof_rack"]},
}


static func known(id: String) -> bool:
	return PARTS.has(id)


static func is_item(item: String) -> bool:
	return item.begins_with(ITEM) and PARTS.has(item.substr(ITEM.length()))


static func of_item(item: String) -> String:
	return item.substr(ITEM.length()) if is_item(item) else ""


static func label_of(id: String) -> String:
	return PARTS[id]["label"]


static func slot_of(id: String) -> String:
	for slot: String in CHOICES:
		if id in CHOICES[slot]:
			return slot
	return ""


static func fits(id: String, kind: String) -> bool:
	return PARTS.has(id) and kind in PARTS[id]["fits"]


## The places that a class of vehicle has, and only those.
static func slots_of(kind: String) -> Array[String]:
	return SLOTS.filter(func(slot: String) -> bool: return not choices_of(slot, kind).is_empty())


static func choices_of(slot: String, kind: String) -> Array:
	return (CHOICES[slot] as Array).filter(func(id: String) -> bool: return fits(id, kind))


# Builds

## The part in one place, or "".
static func at(build: int, slot: String) -> String:
	var n := build >> SLOTS.find(slot) * BITS & MASK
	return CHOICES[slot][n - 1] if n > 0 and n <= (CHOICES[slot] as Array).size() else ""


static func with(build: int, id: String) -> int:
	var slot := slot_of(id)
	if slot == "":
		return build
	return without(build, slot) | (CHOICES[slot] as Array).find(id) + 1 << SLOTS.find(slot) * BITS


static func without(build: int, slot: String) -> int:
	return build & ~(MASK << SLOTS.find(slot) * BITS)


## Everything of `first`, and what `second` has in the places that are left.
static func over(first: int, second: int) -> int:
	var made := first
	for i in SLOTS.size():
		if made >> i * BITS & MASK == 0:
			made |= second & MASK << i * BITS
	return made


## What of a build makes sense on this class. Anything else, from a later game or a broken one, is left out.
static func checked(build: int, kind: String) -> int:
	var made := 0
	if build <= 0 or build > MOST:
		return 0
	for slot in SLOTS:
		var id := at(build, slot)
		if id != "" and fits(id, kind):
			made = with(made, id)
	return made


static func parts_of(build: int) -> Array[String]:
	var found: Array[String] = []
	for slot in SLOTS:
		var id := at(build, slot)
		if id != "":
			found.append(id)
	return found


static func build_of(ids: Array) -> int:
	return ids.reduce(func(sum: int, id: String) -> int: return with(sum, id), 0)


## One number of a build: those of its parts multiplied, or added for "slots".
static func scale(build: int, what: String) -> float:
	var all := 1.0
	for id in parts_of(build):
		all *= float(PARTS[id].get(what, 1.0))
	return all


static func more_slots(build: int) -> int:
	return parts_of(build).reduce(func(sum: int, id: String) -> int: return sum + int(PARTS[id].get("slots", 0)), 0)


static func grip_of(build: int) -> Dictionary:
	var id := at(build, "tires")
	return PARTS[id].get("grip", {}) if id != "" else {}


static func flat_of(build: int) -> float:
	var id := at(build, "tires")
	return float(PARTS[id].get("flat", 0.0)) if id != "" else 0.0


## What the old garage had fitted, as a build that does at least as much.
static func from_old(fit: Dictionary, kind: String) -> int:
	var made := 0
	for what: String in OLD:
		if fit.get(what) == true:
			for id: String in OLD[what]["air" if kind == HELI else "bike" if kind == "dirt_bike" else "cars"]:
				made = with(made, id)
	return made


# For people

## What a part does, a few words each.
static func good_of(id: String) -> PackedStringArray:
	var said := PackedStringArray()
	var part: Dictionary = PARTS[id]
	if part.has("ram"):
		said.append("Hits %d%% harder" % roundi((part["ram"] - 1.0) * 100.0))
		said.append("%d%% less damage head on" % roundi((1.0 - part["keep"]) * 100.0))
	if part.has("hurt"):
		said.append("%d%% less damage" % roundi((1.0 - part["hurt"]) * 100.0))
	if part.has("slots"):
		said.append("%d more trunk slots" % part["slots"])
	if part.has("fuel"):
		said.append("%d%% more fuel" % roundi((part["fuel"] - 1.0) * 100.0))
	if part.has("pull"):
		said.append("%d%% more pull" % roundi((part["pull"] - 1.0) * 100.0))
		said.append("%d%% higher top speed" % roundi((part["top"] - 1.0) * 100.0))
	if part.has("grip"):
		said.append("%d%% more grip %s" % [roundi(((part["grip"] as Dictionary).values().max() - 1.0) * 100.0), "on snow" if part["grip"].has("snow") else "off the road"])
	if part.has("flat"):
		said.append("Keeps rolling on a flat")
	if part.has("noise"):
		said.append("Infected hear it from %d%% less far" % roundi((1.0 - part["noise"]) * 100.0))
	return said


static func words_of(id: String) -> String:
	return "   ·   ".join(good_of(id))


## One number for a part that somebody carries, for the others. 1 and 2 are tanks of propane there.
static func word_of(id: String) -> int:
	var slot := slot_of(id)
	return 3 + SLOTS.find(slot) * 8 + (CHOICES[slot] as Array).find(id)


static func of_word(word: int) -> String:
	@warning_ignore("integer_division")
	var slot := (word - 3) / 8
	if word < 3 or slot >= SLOTS.size():
		return ""
	var all: Array = CHOICES[SLOTS[slot]]
	return all[(word - 3) % 8] if (word - 3) % 8 < all.size() else ""


# Finding them

## One that somebody finds. `roll` is the dice.
static func find(roll: RandomNumberGenerator) -> String:
	var all := 0.0
	for id: String in PARTS:
		all += PARTS[id]["often"]
	var left := roll.randf() * all
	for id: String in PARTS:
		left -= PARTS[id]["often"]
		if left < 0.0:
			return id
	return "bull_bar"
