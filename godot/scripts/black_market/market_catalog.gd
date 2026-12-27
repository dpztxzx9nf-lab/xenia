extends RefCounted
## Everything that changes hands at a Black Market stall, and for how much Cash. What each thing
## is and does comes from the system it belongs to; only the prices are here.

const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const Goods := preload("res://scripts/wildlife/hunt_goods.gd")

const PARTS := "parts"
const BLUEPRINTS := "blueprints"
const SUPPLIES := "supplies"
const SKINS := "skins"
const SELL := "sell"
const TABS: Array[Array] = [[PARTS, "ATTACHMENTS"], [BLUEPRINTS, "BLUEPRINTS"], [SUPPLIES, "KITS"], [SKINS, "SKINS"], [SELL, "SELL"]]

## Ready built and bolted on there and then, for the weapon in hand. No bench and no Scrap.
const PART_PRICES := {
	Registry.CAN: 420, Registry.ACOG: 460, Registry.OPTIC: 440, Registry.RAIL: 320, Registry.LONG_MAG: 380, Registry.DRUM: 480,
}
## The plan alone, for every weapon it fits. Twice the Cash of a bench, and none of the Scrap.
const BLUEPRINT_RATE := 2
## For the vehicle, and for the walls of a base.
const SUPPLY_PRICES := {"fuel_can": 45, "repair_kit": 60, "barricade": 50, "roadblock": 110, "steel": 70}
const SUPPLY_WORDS := {
	"fuel_can": "Pour it into any vehicle that runs dry.",
	"repair_kit": "Mends the engine of a damaged vehicle.",
	"barricade": "A wall section to set down where you need it.",
	"roadblock": "A steel barrier for the gate of a base.",
	"steel": "Refined steel for base upgrades.",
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
