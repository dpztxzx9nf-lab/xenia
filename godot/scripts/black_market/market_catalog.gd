extends RefCounted
## Everything that changes hands at a Black Market stall, and for how much Cash. What each thing
## is and does comes from the system it belongs to; only the prices are here.

const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const Goods := preload("res://scripts/wildlife/hunt_goods.gd")

const SALE := "sale"  # Only while the stall holds one, see flash_sale.gd.
const RARE := "rare"
const PARTS := "parts"
const BLUEPRINTS := "blueprints"
const SUPPLIES := "supplies"
const SKINS := "skins"
const SELL := "sell"
const TABS: Array[Array] = [[SALE, "FLASH SALE"], [RARE, "CONTRABAND"], [PARTS, "ATTACHMENTS"], [BLUEPRINTS, "BLUEPRINTS"], [SUPPLIES, "KITS"], [SKINS, "SKINS"], [SELL, "SELL"]]

## Guns of a quality that is found nowhere, with their parts on. Each is sold at one stall only,
## and the further out and the more dangerous its place, the more it is worth the way there. Whoever
## dies with one drops it like any other. "place" is what market_sites.gd calls the stall.
const CONTRABAND := {
	"mpx": {"place": "Black Market Station", "price": 1600, "parts": [Registry.CAN, Registry.LONG_MAG]},
	"glock": {"place": "Black Market Station", "price": 900, "parts": [Registry.OPTIC]},
	"deagle": {"place": "Desert Rose Motel", "price": 1900, "parts": [Registry.OPTIC]},
	"sawed_off": {"place": "Desert Rose Motel", "price": 1500, "parts": []},
	"mossberg": {"place": "Timber Lodge", "price": 1800, "parts": []},
	"bolt": {"place": "Timber Lodge", "price": 2800, "parts": [Registry.CAN]},
	"uzi": {"place": "Kelp Bay Harbor", "price": 2000, "parts": [Registry.DRUM]},
	"ak": {"place": "Kelp Bay Harbor", "price": 3200, "parts": [Registry.OPTIC, Registry.LONG_MAG]},
	"m4": {"place": "Red Mesa Airfield", "price": 3600, "parts": [Registry.CAN, Registry.ACOG, Registry.LONG_MAG]},
	"scar": {"place": "Red Mesa Airfield", "price": 4400, "parts": [Registry.ACOG, Registry.LONG_MAG, Registry.RAIL]},
	"cal50": {"place": "Red Mesa Airfield", "price": 6500, "parts": []},
	"mgl": {"place": "Red Mesa Airfield", "price": 7500, "parts": []},
	"lmg_tan": {"place": "Red Mesa Airfield", "price": 5500, "parts": [Registry.OPTIC]},
}
## Ready built and bolted on there and then, for the weapon in hand. No bench and no Scrap.
const PART_PRICES := {
	Registry.CAN: 420, Registry.ACOG: 460, Registry.OPTIC: 440, Registry.RAIL: 320, Registry.LONG_MAG: 380, Registry.DRUM: 480,
}
## The plan alone, for every weapon it fits. Twice the Cash of a bench, and none of the Scrap.
const BLUEPRINT_RATE := 2
## For the vehicle, and for the walls of a base.
const SUPPLY_PRICES := {"fuel_can": 45, "repair_kit": 60, "barricade": 50, "roadblock": 110,
	"road_flare": 20, "fishing_rod": 90, "handset": 120, "siege_kit": 260, "parachute": 300, "grapple": 650, "drone": 900}
const SUPPLY_WORDS := {
	"fuel_can": "Pour it into any vehicle that runs dry.",
	"repair_kit": "Mends the engine of a damaged vehicle.",
	"barricade": "A wall section to set down where you need it.",
	"roadblock": "A steel barrier for the gate of a base.",
	"road_flare": "Light to see by, and the infected go to it.",
	"fishing_rod": "For anywhere there is water.",
	"handset": "Music, weather, distress calls and your squad.",
	"siege_kit": "Tools for planks, steel, breaching charges and cameras.",
	"parachute": "Opens when you fall a long way.",
	"grapple": "A hook on a cable that pulls you up.",
	"drone": "Flies ahead and marks what it sees.",
}
const SKIN_PRICES := {
	"bronze": 120, "ember_pulse": 220, "tactical_black": 260, "cobalt_arc": 380,
	"titanium": 420, "verdant_volt": 560, "desert_gold": 800,
}


static func blueprint_price(id: String) -> int:
	return int(Registry.SPECS[id]["price"][0]) * BLUEPRINT_RATE


## What the stall pays for one of these.
static func worth(id: String) -> int:
	match id:
		"raw":
			return Goods.RAW_MEAT_CASH
		"cooked":
			return Goods.COOKED_MEAT_CASH
	return int(Goods.PELTS[id]["cash"])
