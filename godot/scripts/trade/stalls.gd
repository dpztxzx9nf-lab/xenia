extends RefCounted
## Who stands behind each Black Market stall: what they say, what they are short of, what they have
## plenty of, and what is on their shelf. Each wants something else, so what one shrugs at is worth
## the way to another.

const Trader := preload("res://scripts/trade/trader.gd")

const SPECIAL := "special:"  # And the kind: boxes of it, for the guns that are carried.
## What is taken off a shelf is back after so long, and how much there is differs each time.
const REFILL := 3 * 3600

## `shelf` is the most there ever is of each.
const ALL := {
	"Vault Hub": {
		"line": "Everybody comes through here, so I take a little of everything.",
		"wants": {"food": 1.1, "good:coffee": 1.3},
		"shelf": {"hardware": 30, "mat:nails": 20, "mat:sheet_metal": 15, "mat:pipe": 10, "mat:wire": 15, "mat:electronics": 5, "mat:planks": 15, "mat:duct_tape": 10, "good:batteries": 12, "good:soap": 10, "med:bandage": 5, "food:canned_food": 6, "food:bottled_water": 6, "pack:road_flare": 4, "pack:duct_tape": 3, "pack:nails": 2, "pack:soda_bottle": 4, "pack:bundle": 2, "pack:handset": 1, "pack:fishing_rod": 1, "pack:siege_kit": 1, "ammo": 3, "special:hp": 1},
	},
	"Black Market Station": {
		"line": "Iron and brass, no questions. Bring me smokes, whiskey or something that shoots.",
		"wants": {"guns": 1.2, "ammo": 1.1, "good:smokes": 1.3, "good:whiskey": 1.3, "food": 0.6, "fish": 0.6},
		"shelf": {"ammo": 8, "gun:mp5": 1, "gun:mossberg": 1, "gun:revolver": 1, "gadget:frag": 3, "gadget:molotov": 4, "gadget:c4": 2, "gadget:smoke": 3, "pack:armor": 2, "pack:lockpick": 6, "pack:siege_kit": 1, "pack:drone": 1, "special:ap": 2, "special:sub": 2},
	},
	"Desert Rose Motel": {
		"line": "I was a nurse. I can patch anybody up, if somebody brings me antibiotics.",
		"wants": {"med:antibiotics": 1.4, "good:soap": 1.4, "good:whiskey": 1.3, "food": 1.1, "guns": 0.6},
		"shelf": {"pack:medkit": 5, "pack:painkillers": 4, "pack:adrenaline": 2, "med:bandage": 12, "food:herbal_tea": 4, "food:bottled_water": 8, "good:smokes": 8, "pack:handset": 1, "ammo": 3},
	},
	"Timber Lodge": {
		"line": "The woods feed us. What they don't grow is batteries, coffee and cartridges.",
		"wants": {"good:batteries": 1.4, "good:coffee": 1.3, "ammo": 1.3, "hides": 0.6, "food": 0.6},
		"shelf": {"food:spiced_jerky": 8, "meat:cooked": 8, "food:hearty_stew": 3, "hide:deer_hide": 4, "pack:barricade": 4, "gadget:tripwire": 3, "pack:fishing_rod": 1, "pack:grapple": 1, "ammo": 3, "special:hp": 2, "special:slug": 3},
	},
	"Kelp Bay Harbor": {
		"line": "Fish we have. Fuel for the boats is another matter.",
		"wants": {"pack:fuel_can": 1.5, "good:batteries": 1.3, "metal": 1.2, "fish": 0.5, "food": 0.7},
		"shelf": {"food:grilled_fish": 8, "food:fish_stew": 4, "good:whiskey": 5, "good:smokes": 10, "pack:marine_part": 3, "pack:road_flare": 6, "pack:fishing_rod": 2, "pack:handset": 1, "ammo": 3},
	},
	"Red Mesa Airfield": {
		"line": "Nothing swims or grows out here. Feed my crew, and bring fuel and parts.",
		"wants": {"fish": 1.6, "food": 1.4, "pack:fuel_can": 1.3, "metal": 1.2, "hides": 0.8},
		"shelf": {"pack:repair_kit": 4, "pack:duct_tape": 4, "pack:nails": 3, "pack:pipe": 4, "pack:roadblock": 4, "pack:barricade": 4, "pack:armor": 3, "pack:parachute": 1, "pack:grapple": 1, "pack:drone": 1, "good:batteries": 10, "ammo": 6, "special:ap": 2, "special:hp": 1},
	},
}


static func trader(title: String) -> Trader:
	var made := Trader.new()
	made.title = title
	if ALL.has(title):
		made.line = ALL[title]["line"]
		made.wants = ALL[title]["wants"]
	return made


static func filled_at() -> int:
	return int(Time.get_unix_time_from_system()) / REFILL


## {id, n} of what is on it. `ammo` is for the guns that are carried, and `sold` is what this player
## has taken already, see wallet.gd. `more` is what is brought out for a friend.
static func shelf(title: String, guns: Array, sold: Dictionary, more := {}) -> Array[Dictionary]:
	return stock(title, (ALL[title]["shelf"] as Dictionary).merged(more), guns, sold) if ALL.has(title) else [] as Array[Dictionary]


## The same for anybody who has a shelf: `all` is the most there ever is of each.
static func stock(title: String, all: Dictionary, guns: Array, sold: Dictionary) -> Array[Dictionary]:
	var made: Array[Dictionary] = []
	var gone := gone_from(title, sold)
	for id: String in all:
		var ids: Array = [id]
		if id == "ammo":
			# Guns that fire the same round share the spare ones, so those are offered once.
			var calibers: Array[String] = []
			ids = []
			for kind: String in guns:
				var caliber := String(Weapons.spec(kind).get("caliber", ""))
				if caliber == "" or caliber not in calibers:
					ids.append("ammo:" + kind)
					calibers.append(caliber)
		elif id.begins_with(SPECIAL):
			ids = special_for(id.trim_prefix(SPECIAL), guns)
		for each: String in ids:
			var most: int = all[id]
			if id == "ammo":
				most *= maxi(1, int(Weapons.spec(each.get_slice(":", 1)).get("mag", 1)))
			if id.begins_with(SPECIAL):
				most *= AmmoTypes.box_of(each.get_slice(":", 1))
			var share := 0.6 + 0.4 * float(absi(hash("%s %s %d" % [title, each, filled_at()])) % 1000) / 999.0
			var left := roundi(most * share) - int(gone.get(each, 0))
			if left > 0:
				made.append({"id": each, "n": left})
	return made


## Special rounds of one kind, as things for a pack.
static func special_for(kind: String, guns: Array) -> Array:
	var ids := []
	for gun: String in guns:
		var item := AmmoTypes.item_of(gun, kind)
		if item != "" and "pack:" + item not in ids:
			ids.append("pack:" + item)
	return ids


static func gone_from(title: String, sold: Dictionary) -> Dictionary:
	var told: Variant = sold.get(title)
	return told["out"] if told is Dictionary and told.get("out") is Dictionary and int(told.get("at", -1)) == filled_at() else {}


static func note_sold(title: String, id: String, n: int, sold: Dictionary) -> void:
	var gone := gone_from(title, sold)
	gone[id] = int(gone.get(id, 0)) + n
	sold[title] = {"at": filled_at(), "out": gone}
