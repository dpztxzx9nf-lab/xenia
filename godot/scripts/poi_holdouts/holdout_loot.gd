extends RefCounted
## High-impact holdout payouts. Nothing in here is junk: goods to trade, scrap for the base, a fuel
## can, a barricade kit, a medkit, and a rare gunsmith blueprint when one is still unknown.

const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")

const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")

const STORE_WORTH := 70
const STORE_SCRAP := 14
const WAVE_PAY := 9  # Hardware, and more for every wave.
const WAVE_STEP := 4.5
const FINISH_PAY := 26
const CRATE_WORTH := 180
const CRATE_SCRAP := 28
## What an army checkpoint's crate holds on top.
const ARMY: Array[Array] = [["armor", 50, ""], ["ammo", 1, ""]]


static func wave_pay(wave: int) -> int:
	return roundi(WAVE_PAY + WAVE_STEP * maxi(wave, 1))


static func crate_finds(dice: RandomNumberGenerator, known: Array) -> Array[Array]:
	var found: Array[Array] = [
		["swap", CRATE_WORTH + dice.randi_range(0, 40), "pay"],
		["scrap", CRATE_SCRAP + dice.randi_range(0, 8), ""],
		["fuel_can", 1, ""],
		["barricade", 1, ""],
		["medkit", 1, ""],
		AmmoTypes.found(AmmoTypes.carried(), [], dice) + [""],
	]
	var unknown: Array[String] = []
	for id: String in Registry.ORDER:
		if id not in known:
			unknown.append(id)
	if not unknown.is_empty() and dice.randf() < 0.72:
		found.append(["blueprint", 1, unknown[dice.randi() % unknown.size()]])
	else:
		found.append(["swap", 80, "army"])
	return found


## What the steel store at a place holds. It is one heap for all who opened it: enough to get one
## person going again, and for a team its rare gun, a blueprint and plates on top.
static func store_rows(dice: RandomNumberGenerator, many: int, army := false) -> Array:
	var rows: Array = [["swap", STORE_WORTH * many, "workshop"], ["scrap", STORE_SCRAP * many], ["ammo", mini(many + 1, 6)], ["medkit", mini(many, 4)]]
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
