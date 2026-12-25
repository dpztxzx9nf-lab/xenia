extends RefCounted
## What comes out of each container of poi_container.gd, and how the player gets it: straight
## into their stores, as from a wreck. Scrap and Cash go to the trading post, ammo to the gun in
## hand, food and bandages to the survival satchel, and the rest to the field pack.

const Satchel := preload("res://scripts/survival/food_catalog.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const LootCrates := preload("res://scripts/world_gen/world_loot_crates.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")

const TINT := Color("8FE3C8")
const HEAL := 35.0
## What a thing is worth in Scrap when there is no room for it.
const SCRAP_FOR := {"ammo": 4, "armor": 4, "medkit": 6, "fuel_can": 5, "repair_kit": 6, "barricade": 5, "salvage": 2, "steel": 6}

## Each find is [what, chance, least, most]. "food" is that many of whatever is in "eats". The
## first find of every row is a sure one, so nothing is ever searched for nothing.
const FINDS := {
	&"med_cabinet": [["bandage", 1.0, 1, 2], ["medkit", 0.45, 1, 1]],
	&"med_cart": [["medkit", 1.0, 1, 1], ["bandage", 0.7, 1, 3], ["food", 0.3, 1, 1]],
	&"pantry": [["food", 1.0, 2, 3], ["cash", 0.35, 4, 12]],
	&"cooler": [["food", 1.0, 1, 3], ["bandage", 0.15, 1, 1]],
	&"tool_chest": [["scrap", 1.0, 6, 14], ["repair_kit", 0.35, 1, 1], ["ammo", 0.25, 1, 1]],
	&"parts_crate": [["scrap", 1.0, 5, 12], ["fuel_can", 0.4, 1, 1], ["salvage", 0.45, 1, 3], ["ammo", 0.2, 1, 1]],
	&"gear_locker": [["ammo", 1.0, 1, 1], ["armor", 0.6, 25, 40], ["cash", 0.4, 8, 22], ["bandage", 0.35, 1, 1]],
	&"armory_case": [["ammo", 1.0, 2, 2], ["armor", 0.5, 30, 50], ["gun", 0.4, 1, 1]],
	&"supply_crate": [["scrap", 1.0, 4, 10], ["barricade", 0.5, 1, 1], ["salvage", 0.5, 2, 4], ["ammo", 0.4, 1, 1], ["steel", 0.2, 1, 1]],
}
const EATS := {
	&"med_cart": ["herbal_tea"], &"pantry": ["spiced_jerky", "hearty_stew", "herbal_tea"],
	&"cooler": ["fresh_berries", "greenhouse_greens", "spiced_jerky"],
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


## Give the player all of it and say so on the screen. `drop` is called for a weapon, which
## lies on the floor instead. Returns what was really given: {what: how many}.
static func give(found: Array[Array], world: Node, player: CharacterBody3D, drop: Callable) -> Dictionary:
	var got := {}
	var words := PackedStringArray()
	var trading: Variant = world.get("trading")
	var survival: Variant = world.get("survival")
	var logistics: Variant = world.get("logistics")
	var scrap := 0
	var cash := 0
	var packed := false
	for row in found:
		var what: String = row[0]
		var count: int = row[1]
		var given := 0
		match what:
			"scrap":
				scrap += count
				given = count
			"cash":
				cash += count
				given = count
			"ammo":
				var name := ""
				for i in count:
					var more: Dictionary = player.add_ammo()
					given += int(more["amount"])
					name = LootCrates.ammo_name(more["weapon"])
				if given > 0:
					words.append("+%d %s" % [given, name])
			"armor":
				# A server keeps everyone's health, so there a plate is only worth its Scrap.
				if not Net.using_dedicated:
					given = ceili(player.add_armor(count))
				if given > 0:
					words.append("+%d Armor" % given)
			"bandage":
				if survival:
					survival.grant_bandage(count)
					given = count
					words.append("+%d Field Bandage" % count)
			"food":
				if survival:
					survival.grant(row[2], count)
					given = count
					words.append("+%d %s" % [count, Satchel.label(row[2])])
			"gun":
				given = count
				drop.call()
			_:
				if logistics:
					given = logistics.pack.add(what, count)
				if given > 0:
					packed = true
					words.append("+%d %s" % [given, Trunk.ITEMS[what]["label"]])
				elif what == "medkit" and not Net.using_dedicated:
					given = ceili(player.heal(HEAL))
					if given > 0:
						words.append("+%d Health" % given)
		if given == 0 and SCRAP_FOR.has(what):
			scrap += int(SCRAP_FOR[what])
			got["scrap"] = int(got.get("scrap", 0)) + int(SCRAP_FOR[what])
		elif given > 0:
			got[what] = int(got.get(what, 0)) + given
	if packed:
		logistics._changed()
	if survival and (got.has("bandage") or got.has("food")):
		survival.save()
	if trading:
		# The bounties count it as they count any other box.
		trading.note_loot()
		trading.add_scrap(scrap, "Searched")
		trading.add_cash(cash, "Searched")
		if not words.is_empty():
			trading.prompt.toast("  ·  ".join(words), TINT)
	var skills: Variant = world.get("skill_trees")
	if skills:
		skills.award("loot")
	return got


## A gun for an armory case, and how rare it is.
static func pick_gun(player: CharacterBody3D, dice: RandomNumberGenerator, night: bool) -> Array:
	var guns := LootCrates.GUNS.filter(func(gun: String) -> bool: return gun != player.weapon)
	return [guns[dice.randi() % guns.size()], Rarity.roll("poi_crate", dice, night)]
