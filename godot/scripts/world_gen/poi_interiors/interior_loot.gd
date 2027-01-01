extends RefCounted
## What is in each container of poi_container.gd. All of it falls out on the floor when one is
## opened, see loot_spill.gd.

const LootCrates := preload("res://scripts/world_gen/world_loot_crates.gd")
const Worth := preload("res://scripts/world_gen/place_worth.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")

## Each find is [what, chance, least, most]. "food" is that many of whatever is in "eats". The
## first find of every row is a sure one, so nothing is ever searched for nothing.
## POI containers pay high-impact kit only: goods, scrap, fuel, barricades, medkits and rare
## gunsmith blueprints. Raw salvage is left out so a find changes the next few minutes.
const FINDS := {
	&"med_cabinet": [["bandage", 1.0, 1, 2], ["medkit", 0.55, 1, 1], ["antibiotics", 0.18, 1, 1]],
	&"med_cart": [["medkit", 1.0, 1, 1], ["bandage", 0.7, 1, 3], ["antibiotics", 0.6, 1, 1], ["swap", 0.35, 30, 60, "clinic"]],
	&"pantry": [["food", 1.0, 2, 3], ["swap", 0.7, 30, 65, "kitchen"]],
	&"cooler": [["food", 1.0, 1, 3], ["bandage", 0.25, 1, 1], ["propane", 0.25, 1, 1], ["swap", 0.3, 20, 40, "kitchen"]],
	&"tool_chest": [["scrap", 1.0, 10, 18], ["repair_kit", 0.45, 1, 1], ["fuel_can", 0.3, 1, 1], ["propane", 0.4, 1, 2], ["ammo", 0.25, 1, 1]],
	&"parts_crate": [["scrap", 1.0, 10, 18], ["fuel_can", 0.55, 1, 1], ["barricade", 0.4, 1, 1], ["swap", 0.45, 35, 80, "workshop"], ["propane", 0.35, 1, 2], ["ammo", 0.2, 1, 1]],
	&"gear_locker": [["ammo", 1.0, 1, 1], ["armor", 0.6, 25, 40], ["swap", 0.7, 40, 90, "army"], ["blueprint", 0.16, 1, 1], ["40mm", 0.12, 1, 2]],
	&"armory_case": [["ammo", 1.0, 2, 2], ["armor", 0.5, 30, 50], ["gun", 0.4, 1, 1], ["blueprint", 0.22, 1, 1], ["40mm", 0.25, 2, 3]],
	&"supply_crate": [["scrap", 1.0, 12, 22], ["barricade", 0.7, 1, 1], ["fuel_can", 0.5, 1, 1], ["swap", 0.65, 60, 130, "workshop"], ["medkit", 0.35, 1, 1], ["steel", 0.25, 1, 1]],
	# What somebody had with them who meant to live. See packed_bag.gd.
	&"survivor_pack": [["medkit", 1.0, 1, 2], ["ammo", 1.0, 2, 3], ["swap", 1.0, 90, 180, "army"], ["food", 1.0, 2, 4], ["gun", 0.7, 1, 1], ["antibiotics", 0.6, 1, 1], ["blueprint", 0.4, 1, 1], ["armor", 0.5, 40, 60]],
}
const EATS := {
	&"med_cart": ["herbal_tea", "bottled_water"], &"pantry": ["canned_food", "canned_food", "spiced_jerky", "hearty_stew", "herbal_tea", "bottled_water", "potato"],
	&"survivor_pack": ["bottled_water", "canned_food", "spiced_jerky"],
	&"cooler": ["bottled_water", "bottled_water", "fresh_berries", "greenhouse_greens", "spiced_jerky", "tomato"],
}


## This time's finds, as [what, how many, which].
static func roll(style: StringName, dice: RandomNumberGenerator) -> Array[Array]:
	var found: Array[Array] = []
	for row: Array in FINDS[style]:
		if dice.randf() > float(row[1]):
			continue
		var count := dice.randi_range(row[2], row[3])
		if row[0] != "food":
			found.append([row[0], count, ""])
			continue
		var eats: Array = EATS[style]
		var each := {}
		for i in count:
			var id: String = eats[dice.randi() % eats.size()]
			each[id] = int(each.get(id, 0)) + 1
		for id: String in each:
			found.append(["food", each[id], id])
	return found


## A gun for an armory case, and how rare it is.
static func pick_gun(player: CharacterBody3D, dice: RandomNumberGenerator, night: bool, at := Vector3.ZERO) -> Array:
	var guns := LootCrates.GUNS.filter(func(gun: String) -> bool: return gun != player.weapon)
	return [guns[dice.randi() % guns.size()], Worth.tier("poi_crate", dice, at, night)]
