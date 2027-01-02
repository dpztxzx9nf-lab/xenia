extends RefCounted
## The food that is stored in the home of a base: in the pantry what was picked or found, in the
## fridge meat, fish and cooked meals. It is plain data, {food: how many}, saved with the base. Changes
## go through act() on the game of whoever owns the base, and the clan ask for them.
##
## Whoever else eats at a base (people who live there) takes a meal with player_bases_manager.gd's
## serve(), or asks meal() first what there would be.

const Food := preload("res://scripts/survival/food_catalog.gd")

const PANTRY := "pantry"
const FRIDGE := "fridge"
const TITLES := {PANTRY: "Pantry", FRIDGE: "Fridge"}
## What keeps only in a fridge. All the rest goes on the shelves.
const COLD: Array[String] = [
	Food.RAW, Food.MEAT, Food.FISH, "hearty_stew", "meat_potatoes", "vegetable_soup", "roast_corn", "baked_potato",
	"fish_potatoes", "fish_stew", "grilled_fish",
]
## In pounds, for each tier of the home. The kitchen, and the fridge in it, come with the second.
const ROOM := {PANTRY: [100.0, 160.0, 240.0, 300.0, 360.0], FRIDGE: [0.0, 120.0, 200.0, 260.0, 320.0]}
const MOST := 999


static func keeps(id: String) -> bool:
	return id != "canteen" and (id in Food.IDS or id in COLD)


static func place_of(id: String) -> String:
	return FRIDGE if id in COLD else PANTRY


static func room(where: String, tier: int) -> float:
	return ROOM[where][clampi(tier, 1, (ROOM[where] as Array).size()) - 1] if tier > 0 else 0.0


static func pounds(stock: Dictionary, where: String) -> float:
	var sum := 0.0
	for id: String in stock:
		if place_of(id) == where:
			sum += Food.pounds(id) * int(stock[id])
	return sum


## How many more of something fit in.
static func fits(stock: Dictionary, tier: int, id: String) -> int:
	if not keeps(id):
		return 0
	var where := place_of(id)
	var free := room(where, tier) - pounds(stock, where)
	return clampi(floori(free / Food.pounds(id) + 0.001), 0, MOST - int(stock.get(id, 0)))


## 0 to 4: how full it looks. Anything at all shows.
static func level(stock: Dictionary, tier: int, where: String) -> int:
	var most := room(where, tier)
	return clampi(ceili(pounds(stock, where) / most * 4.0 - 0.001), 0, 4) if most > 0.0 else 0


## `wants` says how many of each go in, or come out for less than nothing. It does as much of that as
## can be done, and says how many it was of each.
static func act(stock: Dictionary, tier: int, wants: Dictionary) -> Dictionary:
	var moved := {}
	for id: String in wants:
		if not keeps(id) or tier <= 0:
			continue
		var there := int(stock.get(id, 0))
		var n := clampi(int(wants[id]), -there, fits(stock, tier, id))
		if n == 0:
			continue
		moved[id] = n
		if there + n > 0:
			stock[id] = there + n
		else:
			stock.erase(id)
	return moved


## What somebody would be served who lives there and is hungry or thirsty, or "": the least of what is
## ready to eat, so that the good meals are left for the player. Meat and fish are eaten cooked.
static func meal(stock: Dictionary, thirsty := false) -> String:
	var best := ""
	var least := INF
	for id: String in stock:
		var fills := Food.fills(id)
		var helps := fills.y if thirsty else fills.x
		if int(stock[id]) > 0 and helps >= (20.0 if thirsty else 8.0) and fills.x + fills.y + Food.seconds(id) < least:
			least = fills.x + fills.y + Food.seconds(id)
			best = id
	return best


## From a save or from the network. Older bases have none.
static func clean(raw: Variant, least := 0) -> Dictionary:
	var found := {}
	if raw is Dictionary:
		for id: Variant in raw:
			if id is String and keeps(id) and (raw[id] is int or raw[id] is float) and is_finite(raw[id]):
				var n := clampi(int(raw[id]), least, MOST)
				if n != 0:
					found[id] = n
	return found
