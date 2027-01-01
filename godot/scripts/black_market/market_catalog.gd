extends RefCounted
## Everything that changes hands at a Black Market stall, and what for, in the worth of trade/goods.gd. What each thing
## is and does comes from the system it belongs to; only the prices are here.

const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")

## The pages of a stall, besides what trade/stalls.gd puts on its shelf.
const SALE := "Today Only"  # Only while the stall holds one, see flash_sale.gd.
const RARE := "Contraband"
const UNDER := "Under the Counter"  # Only for those they know, see trade/regulars.gd.
const PARTS := "Attachments"
const BLUEPRINTS := "Blueprints"
const SKINS := "Finishes"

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
## The plan alone, for every weapon it fits. Twice what a bench wants in hardware, and no scrap.
const BLUEPRINT_RATE := 20  # Worth, for each hardware.
const SKIN_PRICES := {
	"bronze": 120, "ember_pulse": 220, "tactical_black": 260, "cobalt_arc": 380,
	"titanium": 420, "verdant_volt": 560, "desert_gold": 800,
}


static func blueprint_price(id: String) -> int:
	return int(Registry.SPECS[id]["price"][0]) * BLUEPRINT_RATE
