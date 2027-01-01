extends RefCounted
## High-impact holdout payouts. Nothing in here is junk: cash, scrap for the base, a fuel
## can, a barricade kit, a medkit, and a rare gunsmith blueprint when one is still unknown.

const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")

const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")

const STORE_CASH := 70
const STORE_SCRAP := 14
const WAVE_CASH := 90
const WAVE_STEP := 45
const FINISH_CASH := 260
const CRATE_CASH := 180
const CRATE_SCRAP := 28
## What an army checkpoint's crate holds on top.
const ARMY: Array[Array] = [["armor", 50, ""], ["ammo", 1, ""]]


static func wave_cash(wave: int) -> int:
	return WAVE_CASH + WAVE_STEP * maxi(wave, 1)


static func crate_finds(dice: RandomNumberGenerator, known: Array) -> Array[Array]:
	var found: Array[Array] = [
		["cash", CRATE_CASH + dice.randi_range(0, 40), ""],
		["scrap", CRATE_SCRAP + dice.randi_range(0, 8), ""],
		["fuel_can", 1, ""],
		["barricade", 1, ""],
		["medkit", 1, ""],
	]
	var unknown: Array[String] = []
	for id: String in Registry.ORDER:
		if id not in known:
			unknown.append(id)
	if not unknown.is_empty() and dice.randf() < 0.72:
		found.append(["blueprint", 1, unknown[dice.randi() % unknown.size()]])
	else:
		found.append(["cash", 80, ""])
	return found


## What the steel store at a place holds. It is one heap for all who opened it: enough to get one
## person going again, and for a team its rare gun, a blueprint and plates on top.
static func store_rows(dice: RandomNumberGenerator, many: int, army := false) -> Array:
	var rows: Array = [["cash", STORE_CASH * many], ["scrap", STORE_SCRAP * many], ["ammo", mini(many + 1, 6)], ["medkit", mini(many, 4)]]
	if many < 2:
		return rows
	rows.append(["armor", 50])
	rows.append(["gun", 1, Pickup.RARE[dice.randi() % Pickup.RARE.size()], dice.randi_range(Rarity.Tier.RARE, Rarity.Tier.EPIC)])
	rows.append(["blueprint", 1, Registry.ORDER[dice.randi() % Registry.ORDER.size()]])
	if army:
		rows.append(["armor", 50])
		rows.append(["drone" if dice.randf() < 0.5 else "siege_kit", 1])
	return rows


static func filler_ids() -> Array[String]:
	return ["salvage"]
