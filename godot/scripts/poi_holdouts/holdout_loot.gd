extends RefCounted
## High-impact holdout payouts. Nothing in here is junk: cash, scrap for the base, a fuel
## can, a barricade kit, a medkit, and a rare gunsmith blueprint when one is still unknown.

const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")

const WAVE_CASH := 90
const WAVE_STEP := 45
const FINISH_CASH := 260
const CRATE_CASH := 180
const CRATE_SCRAP := 28
## What an army checkpoint's crate holds on top.
const ARMY: Array[Array] = [["armor", 1, ""], ["rounds", 1, ""]]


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


static func filler_ids() -> Array[String]:
	return ["salvage"]
