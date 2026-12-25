extends RefCounted
## The six weapon blueprints: what each costs, what it bolts onto, which parts of the weapon it
## takes the place of and what it does. Nothing here knows the player, so anything can ask it.
##
## `fitted` is what the player of the open world has on their weapons right now. Only
## weapon_mod_system.gd fills it, and empties it on the way out, so every other mode keeps its
## own balance.

const Sockets := preload("res://scripts/weapon_sockets.gd")

const COIL := "battery_coil"
const TORCH := "torch_edge"
const BARBS := "barbed_rig"
const DRUM := "heavy_drum"
const OPTIC := "thermal_optic"
const CAN := "suppressor_can"

const ORDER: Array[String] = [COIL, TORCH, BARBS, DRUM, OPTIC, CAN]

## `price` buys the blueprint, `craft` builds the part for one weapon. Both are [Cash, Scrap].
## `takes` are the places on the weapon it needs. Two mods cannot share one.
const SPECS := {
	COIL: {"label": "High-Voltage Battery Coil", "short": "BATTERY COIL", "tint": Color("35E0FF"), "melee": true,
		"takes": ["head"], "price": [180, 24], "craft": [70, 18],
		"blurb": "A car battery and copper wire round the head.",
		"effect": "Hits shock and stun. Recharges for each target. The zap makes noise."},
	TORCH: {"label": "Torch-Edge Igniter", "short": "TORCH EDGE", "tint": Color("FF8A22"), "melee": true,
		"takes": ["head"], "price": [200, 26], "craft": [80, 20],
		"blurb": "A propane canister that keeps the edge red hot.",
		"effect": "Hits set zombies alight for 3 seconds."},
	BARBS: {"label": "Barbed Serrated Rig", "short": "BARBED RIG", "tint": Color("FF4A3D"), "melee": true,
		"takes": ["head"], "price": [140, 30], "craft": [50, 26],
		"blurb": "Rebar teeth bolted along the striking side.",
		"effect": "Hits bleed for 5 seconds. A heavy smash staggers for longer."},
	DRUM: {"label": "Heavy Compensator & Extended Drum", "short": "COMP + DRUM", "tint": Color("F7B317"), "melee": false,
		"takes": ["muzzle", "magazine"], "price": [240, 34], "craft": [110, 28],
		"blurb": "A chunky muzzle brake and a drum magazine.",
		"effect": "+40% magazine and much less recoil. Louder."},
	OPTIC: {"label": "Thermal-Dot Tactical Optic", "short": "THERMAL DOT", "tint": Color("FF6A1F"), "melee": false,
		"takes": ["optic"], "price": [220, 28], "craft": [100, 22],
		"blurb": "A rail optic with a glowing amber hood.",
		"effect": "Aims 30% faster. +25% headshot damage."},
	CAN: {"label": "Suppressor Canister", "short": "SUPPRESSOR CAN", "tint": Color("9FB4C8"), "melee": false,
		"takes": ["muzzle"], "price": [200, 32], "craft": [90, 26],
		"blurb": "A thick can of matte steel.",
		"effect": "Zombies hear shots from only a fifth of the distance."},
}

const RECOIL := 0.78  # On top of what a compensator does.
const AIM_TIME := 0.70
const HEADSHOT := 1.25
const HUSH := 0.5  # Of what is left behind an ordinary suppressor.
const AMBER := Color(1.0, 0.36, 0.04)

## The Gunsmith part each stands in for, so that the model makes room for it.
const STANDS_FOR := {DRUM: {"muzzle": "compensator", "magazine": "standard"}, CAN: {"muzzle": "suppressor"}}
const SIGHTS: Array[String] = ["holo", "reflex", "red_dot"]

## Weapon -> the ids fitted to it.
static var fitted: Dictionary = {}


static func is_one(id: String) -> bool:
	return SPECS.has(id)


static func label_of(id: String) -> String:
	return SPECS[id]["label"]


static func tint_of(id: String) -> Color:
	return SPECS[id]["tint"]


## Whether this weapon has a place for it.
static func fits(kind: String, id: String) -> bool:
	if not is_one(id) or kind == "":
		return false
	if SPECS[id]["melee"]:
		return Weapons.is_melee(kind)
	if Weapons.is_melee(kind) or not Sockets.has(kind):
		return false
	var gun := Sockets.of(kind)
	match id:
		DRUM:
			return "muzzle" in gun["slots"] and gun.has("mag")
		CAN:
			return "muzzle" in gun["slots"]
	return sight_for(kind) != ""


## Every mod of the sort this weapon takes, whether or not this one has room for it.
static func for_weapon(kind: String) -> Array[String]:
	var made: Array[String] = []
	if kind != "" and (Weapons.is_melee(kind) or Sockets.has(kind)):
		for id in ORDER:
			if bool(SPECS[id]["melee"]) == Weapons.is_melee(kind):
				made.append(id)
	return made


static func clash(a: String, b: String) -> bool:
	return a != b and (SPECS[a]["takes"] as Array).any(func(place: String) -> bool: return place in SPECS[b]["takes"])


static func on(kind: String) -> Array:
	return fitted.get(kind, [])


static func has(kind: String, id: String) -> bool:
	return id in on(kind)


## The mod in this place of the weapon, or "".
static func holding(kind: String, place: String) -> String:
	for id: String in on(kind):
		if place in SPECS[id]["takes"]:
			return id
	return ""


## Which of the sights this weapon can carry the optic is built on, or "".
static func sight_for(kind: String) -> String:
	var takes: Array = Sockets.of(kind).get("optics", [])
	for sight in SIGHTS:
		if sight in takes:
			return sight
	return ""


## A Gunsmith build with the fitted mods in place of the parts they cover. "mods" lists them.
static func over(kind: String, build: Dictionary) -> Dictionary:
	var mods := on(kind)
	if mods.is_empty() or build.is_empty():
		return build
	var made := build.duplicate()
	made["mods"] = mods.duplicate()
	for id: String in mods:
		made.merge(STANDS_FOR.get(id, {}), true)
		if id == OPTIC:
			made["optic"] = sight_for(kind)
	return made


# What they do to a firearm

static func recoil_scale(kind: String) -> float:
	return RECOIL if has(kind, DRUM) else 1.0


static func headshot_scale(kind: String) -> float:
	return HEADSHOT if has(kind, OPTIC) else 1.0


## Share of the gunshot radius that is left, after the suppressor's own cut.
static func hush(kind: String) -> float:
	return HUSH if has(kind, CAN) else 1.0
