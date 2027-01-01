extends RefCounted
## The gadgets as things: each is one item in the field pack, see ITEMS of vehicle_trunk.gd. Nobody
## has one from the start and no skill gives one. They are found or bought, take up a slot, go into
## trunks, and lie in the dropped kit of whoever dies. Only the flashlight is everybody's.
##
## What a gadget does is the business of its own system, which asks here whether there is one.

const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")

const GRAPPLE := "grapple"
const DRONE := "drone"
const WRECK := "drone_wreck"  # What is left of a drone that was shot down. Scrap makes it whole again.
const RADIO := "handset"
const ROD := "fishing_rod"
const CHUTE := "parachute"
const SIEGE := "siege_kit"
const FLARE := "road_flare"
const NOISE := "noisemaker"
const PICK := "lockpick"  # No gadget, but found in the same places. See locks/lock_work.gd.

## Said to whoever presses its key without having one: what is missing, and where there are some.
const WHERE := {
	GRAPPLE: "No grapple. Fire stations, mines and building yards keep them",
	DRONE: "No drone. Look in military crates and armories",
	RADIO: "No radio. Police, rangers and watchtowers keep them",
	ROD: "No fishing rod. Look by the water, in boathouses and tackle shops",
	CHUTE: "No parachute. Look in the hangars at the airfield",
	SIEGE: "No siege kit. Hardware stores and armories have them",
	FLARE: "No flares. Look in tool chests and gear lockers",
}
## Said once one is picked up.
const HOW := {
	GRAPPLE: "Aim at a ledge and press [U]", DRONE: "Tap [X] to launch it", WRECK: "Tap [X] to mend it", RADIO: "[N] switches it on, hold for stations",
	ROD: "Look at water to fish", CHUTE: "Jump again while falling", SIEGE: "[L] takes it out", FLARE: "Throw one from the gadget wheel", NOISE: "[`] throws it",
	PICK: "Tap the use key at a padlock or a safe",
	"painkillers": "For a limp or a fever. Use it from the backpack", "adrenaline": "Use it from the backpack or the gadget wheel", "duct_tape": "For a flat tire, a leaking tank or your armor", "poncho": "Use it beside a dead infected",
	"nails": "Use them from the backpack: through a baseball bat", "pipe": "Two, with nails and tape, make a shotgun of sorts", "soda_bottle": "Two and some tape make silencers that last a few shots",
	"banknotes": "Worth nothing now, but a wad lights a fire. Use it from the backpack",
}
const HOW_PAD := "On the gadget wheel: hold D-pad left"

## What searching a container turns up besides its usual find, as [item, chance, how many at most].
## First by the kind of container,
const BOXES := {
	&"med_cabinet": [["painkillers", 0.45, 2], ["adrenaline", 0.05, 1]],
	&"med_cart": [["painkillers", 0.35, 2], ["adrenaline", 0.22, 1]],
	&"tool_chest": [["duct_tape", 0.4, 2], ["nails", 0.5, 2], ["pipe", 0.3, 2], [FLARE, 0.34, 3], [SIEGE, 0.05, 1], [GRAPPLE, 0.03, 1], [PICK, 0.3, 3]],
	&"parts_crate": [["duct_tape", 0.3, 1], ["pipe", 0.35, 2], ["nails", 0.25, 1], [FLARE, 0.2, 2], [NOISE, 0.15, 2], [SIEGE, 0.03, 1], [PICK, 0.15, 2]],
	&"gear_locker": [["poncho", 0.14, 1], [FLARE, 0.34, 3], [RADIO, 0.1, 1], [CHUTE, 0.03, 1], [GRAPPLE, 0.04, 1]],
	&"armory_case": [["adrenaline", 0.12, 1], [DRONE, 0.06, 1], [SIEGE, 0.09, 1], [RADIO, 0.08, 1]],
	&"supply_crate": [["poncho", 0.08, 1], ["duct_tape", 0.15, 1], ["nails", 0.12, 1], [FLARE, 0.25, 3], [RADIO, 0.05, 1], [ROD, 0.04, 1]],
	&"pantry": [["soda_bottle", 0.45, 2]],
	&"cooler": [["soda_bottle", 0.55, 3]],
}
## and then by the room it stands in: the kind of container, and what the people there worked with.
const ROOMS := {
	&"station": {&"gear_locker": [[RADIO, 0.4, 1]], &"armory_case": [[SIEGE, 0.25, 1], [DRONE, 0.1, 1]]},
	&"warehouse": {&"supply_crate": [[ROD, 0.15, 1]], &"armory_case": [[DRONE, 0.15, 1]], &"tool_chest": [[GRAPPLE, 0.15, 1]]},
	&"city_police": {&"gear_locker": [[RADIO, 0.35, 1], [PICK, 0.4, 4]], &"armory_case": [[DRONE, 0.2, 1], [SIEGE, 0.2, 1]]},
	&"city_fire": {&"gear_locker": [[GRAPPLE, 0.3, 1], [RADIO, 0.2, 1]], &"tool_chest": [[SIEGE, 0.2, 1]]},
	&"city_hardware": {&"tool_chest": [[SIEGE, 0.3, 1], [GRAPPLE, 0.15, 1], [PICK, 0.6, 5]], &"supply_crate": [[NOISE, 0.5, 2]]},
	&"city_guns": {&"armory_case": [[SIEGE, 0.2, 1]], &"gear_locker": [[RADIO, 0.25, 1], [FLARE, 0.4, 3]]},
	&"city_department": {&"gear_locker": [[ROD, 0.3, 1]], &"supply_crate": [[RADIO, 0.15, 1]]},
	&"maple_ranch": {&"gear_locker": [[ROD, 0.12, 1]]},
	&"maple_colonial": {&"gear_locker": [[ROD, 0.12, 1]]},
	&"maple_bungalow": {&"gear_locker": [[ROD, 0.12, 1]]},
	&"mill_depot": {&"gear_locker": [[RADIO, 0.35, 1]]},
	&"mine_shop": {&"tool_chest": [[GRAPPLE, 0.3, 1]]},
	&"mine_change": {&"gear_locker": [[GRAPPLE, 0.15, 1], [RADIO, 0.1, 1]]},
	&"mine_office": {&"gear_locker": [[RADIO, 0.35, 1]]},
	&"mine_magazine": {&"armory_case": [[SIEGE, 0.35, 1]]},
	&"gulch_goods": {&"supply_crate": [[ROD, 0.25, 1]]},
	&"gulch_wire": {&"gear_locker": [[RADIO, 0.45, 1]]},
	&"cove_chandler": {&"tool_chest": [[GRAPPLE, 0.2, 1]], &"supply_crate": [[ROD, 0.6, 1], [FLARE, 0.5, 3]]},
	&"cove_yard": {&"tool_chest": [[ROD, 0.3, 1]]},
	&"cove_house": {&"gear_locker": [[ROD, 0.3, 1]]},
	&"cove_market": {&"supply_crate": [[ROD, 0.3, 1]]},
}


## Those on the player. A world without a field pack, as in a check, has one of each.
static func count(world: Node, id: String) -> int:
	var pack := _pack(world)
	return pack.count(id) if pack else 1


static func has(world: Node, id: String) -> bool:
	return count(world, id) > 0


## One is used up. True in a world without a field pack, where they never run out.
static func spend(world: Node, id: String) -> bool:
	var pack := _pack(world)
	if pack == null:
		return true
	if not pack.spend(id):
		return false
	world.logistics._changed()
	return true


## How many of them went in.
static func give(world: Node, id: String, n := 1) -> int:
	var pack := _pack(world)
	if pack == null:
		return 0
	var got := pack.add(id, n)
	if got > 0:
		world.logistics._changed()
	return got


## One becomes the other, in the same slot. False if there is none.
static func turn_into(world: Node, id: String, other: String) -> bool:
	var pack := _pack(world)
	if pack == null or pack.find(id) < 0:
		return false
	pack.slots[pack.find(id)] = {"id": other, "n": 1}
	world.logistics._changed()
	return true


static func _pack(world: Node) -> Trunk:
	var keeper: Variant = world.get("logistics") if is_instance_valid(world) else null
	return keeper.pack if is_instance_valid(keeper) else null


static func where(id: String) -> String:
	return WHERE.get(id, "")


static func how(id: String, pad := false) -> String:
	if not HOW.has(id):
		return ""
	return HOW_PAD if pad and id in [DRONE, WRECK, RADIO, FLARE, NOISE, GRAPPLE] else HOW[id]


## What is in there this time, as rows for loot_spill.gd. Seldom anything, and never two of a kind.
static func roll(style: StringName, room: StringName, dice: RandomNumberGenerator) -> Array[Array]:
	var odds := {}
	for row: Array in BOXES.get(style, []) + ROOMS.get(StringName(String(room).trim_suffix("_armed")), {}).get(style, []):
		if float(row[1]) > odds.get(row[0], [0.0, 0])[0]:
			odds[row[0]] = [row[1], row[2]]
	var found: Array[Array] = []
	for id: String in odds:
		if dice.randf() < odds[id][0]:
			found.append([id, dice.randi_range(1, odds[id][1]), ""])
	return found
