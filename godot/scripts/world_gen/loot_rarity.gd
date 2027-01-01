extends RefCounted
const Weekly := preload("res://scripts/world_gen/weekly_modifiers.gd")
## The condition of a gun in the open world, in six steps from beat up to like new and beyond: the
## colour that stands for each, what it does to the gun, and the weighted tables that wrecks, POI
## crates, hotspots and supply drops roll from. What shooting does to it is in gun_wear.gd.
##
## A better kept gun hits a little harder, holds more, reloads quicker and is steadier.

## The steps keep the names they were saved and sent under. Players read NAMES.
## CONTRABAND is only ever sold, at the stalls of the Black Market: no table here has it.
enum Tier { COMMON, UNCOMMON, RARE, EPIC, LEGENDARY, CONTRABAND }

const NAMES: Array[String] = ["BEAT UP", "WORN", "GOOD", "WELL KEPT", "LIKE NEW", "MATCH GRADE"]
## Red, white, green, blue, gold and violet: no two of them alike, and gold is only for Like New.
const COLORS: Array[Color] = [
	Color("E0302B"), Color("E6EBF2"), Color("35CC5E"), Color("2F8CFF"), Color("FFB81F"), Color("B94DFF"),
]

## Damage, magazine, reload time, recoil and spread. Reload, recoil and spread shrink.
const DAMAGE: Array[float] = [1.00, 1.05, 1.08, 1.12, 1.15, 1.22]
const MAG: Array[float] = [1.00, 1.15, 1.22, 1.28, 1.35, 1.45]
const RELOAD: Array[float] = [1.00, 0.96, 0.93, 0.90, 0.86, 0.80]
const RECOIL: Array[float] = [1.00, 0.96, 0.93, 0.90, 0.86, 0.80]
const SPREAD: Array[float] = [1.00, 0.96, 0.93, 0.90, 0.86, 0.80]

## Weights for COMMON through LEGENDARY. Night uses the matching *_night tables, or night_bonus
## when a source has none of its own.
const TABLES := {
	"wreck": [72, 22, 5, 1, 0],
	"wreck_night": [58, 28, 11, 3, 0],
	"poi_crate": [28, 46, 20, 5, 1],
	"poi_crate_night": [16, 38, 30, 13, 3],
	"hotspot": [8, 22, 42, 22, 6],
	"hotspot_night": [4, 14, 38, 32, 12],
	"supply_drop": [0, 0, 62, 30, 8],
	"supply_drop_night": [0, 0, 38, 42, 20],
	"night_bonus": [10, 28, 36, 20, 6],
}

const SOURCES: Array[String] = ["wreck", "poi_crate", "hotspot", "supply_drop", "night_bonus"]


static func clamp_tier(tier: int) -> int:
	return clampi(tier, Tier.COMMON, Tier.CONTRABAND)


static func tier_name(tier: int) -> String:
	return NAMES[clamp_tier(tier)]


static func color_of(tier: int) -> Color:
	return COLORS[clamp_tier(tier)]


## The same colour for words: light enough to be read on grass, asphalt and the night.
static func word_of(tier: int) -> Color:
	var tint := color_of(tier)
	var lit := tint.get_luminance()
	return tint if lit >= 0.62 else tint.lerp(Color.WHITE, (0.62 - lit) / (1.0 - lit))


static func damage_scale(tier: int) -> float:
	return DAMAGE[clamp_tier(tier)]


static func mag_scale(tier: int) -> float:
	return MAG[clamp_tier(tier)]


static func reload_scale(tier: int) -> float:
	return RELOAD[clamp_tier(tier)]


static func recoil_scale(tier: int) -> float:
	return RECOIL[clamp_tier(tier)]


static func spread_scale(tier: int) -> float:
	return SPREAD[clamp_tier(tier)]


static func mag_size(base: int, tier: int) -> int:
	return maxi(1, int(round(float(base) * mag_scale(tier))))


## Short handling line for a pickup card: Damage, Mag, Handling.
static func highlights(tier: int) -> String:
	var t := clamp_tier(tier)
	if t == Tier.COMMON:
		return "Seen better days, but it shoots"
	var dmg := int(round((DAMAGE[t] - 1.0) * 100.0))
	var mag := int(round((MAG[t] - 1.0) * 100.0))
	var handling := int(round((1.0 - RELOAD[t]) * 100.0))
	return "Damage +%d%%   Mag +%d%%   Handling +%d%%" % [dmg, mag, handling]


static func weights_for(source: String, night := false) -> Array:
	var key := source
	if night:
		var night_key := source + "_night"
		if TABLES.has(night_key):
			key = night_key
		elif source != "night_bonus":
			key = "night_bonus"
	if not TABLES.has(key):
		key = "poi_crate"
	return TABLES[key]


static func roll(source: String, dice: RandomNumberGenerator, night := false) -> int:
	var weights: Array = weights_for(source, night)
	var total := 0
	for w in weights:
		total += int(w)
	if total <= 0:
		return Tier.COMMON
	var pick := dice.randi_range(1, total)
	var walk := 0
	for i in weights.size():
		walk += int(weights[i])
		if pick <= walk:
			var tier := i
			if dice.randf() < Weekly.rare_salvage_chance():
				tier = mini(tier + 1, Tier.LEGENDARY)
			return tier
	return weights.size() - 1


## Count how often each tier comes up. Used by the headless check.
static func tally(source: String, dice: RandomNumberGenerator, rolls: int, night := false) -> Array[int]:
	var counts: Array[int] = [0, 0, 0, 0, 0]
	for i in rolls:
		counts[roll(source, dice, night)] += 1
	return counts


static func source_for_crate(kind: int, hotspot: bool) -> String:
	if hotspot:
		return "hotspot"
	# Supply crates at a POI are the better-kept boxes; med and ammo stay standard.
	if kind == 0:
		return "poi_crate"
	return "poi_crate"
