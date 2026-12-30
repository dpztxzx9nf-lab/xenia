extends RefCounted
## What a Black Market stall lets go for less, for the length of one world event. Everybody's game
## works it out from the number of the event alone, so all of them see the same prices.

const Catalog := preload("res://scripts/black_market/market_catalog.gd")
const Sites := preload("res://scripts/black_market/market_sites.gd")

const GUN_OFF := 0.25
const REST_OFF := 0.4
const PARTS := 2
## The stalls that hold one, and the dispatcher's line for each. The hub has nothing of its own.
const STALLS := {
	"Black Market Station": "sale_station", "Desert Rose Motel": "sale_desert_rose_motel", "Timber Lodge": "sale_timber_lodge",
	"Kelp Bay Harbor": "sale_kelp_bay_port", "Red Mesa Airfield": "sale_airfield",
}


## {place, voice, gun, deals}, where `deals` has the price of each thing that costs less.
static func of(which: int) -> Dictionary:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash("flash sale %d" % which)
	# One after the other, so that none is left out for long.
	var place: String = STALLS.keys()[posmod(which / 4, STALLS.size())]
	var guns: Array = Catalog.CONTRABAND.keys().filter(func(kind: String) -> bool: return Catalog.CONTRABAND[kind]["place"] == place)
	var gun: String = guns[dice.randi() % guns.size()]
	var deals: Dictionary[String, int] = {"rare:" + gun: _less(Catalog.CONTRABAND[gun]["price"], GUN_OFF)}
	var parts: Array = Catalog.PART_PRICES.keys()
	for i in PARTS:
		var id: String = parts.pop_at(dice.randi() % parts.size())
		deals["part:" + id] = _less(Catalog.PART_PRICES[id], REST_OFF)
	var plan: String = Catalog.Registry.ORDER[dice.randi() % Catalog.Registry.ORDER.size()]
	deals["blueprint:" + plan] = _less(Catalog.blueprint_price(plan), REST_OFF)
	return {"place": place, "voice": STALLS[place], "gun": gun, "deals": deals}


## In world metres.
static func spot_of(place: String) -> Vector3:
	for row in Sites.all():
		if row["name"] == place:
			return (row["at"] as Transform3D).origin
	return Vector3.ZERO


static func _less(price: int, off: float) -> int:
	return roundi(price * (1.0 - off) / 10.0) * 10
