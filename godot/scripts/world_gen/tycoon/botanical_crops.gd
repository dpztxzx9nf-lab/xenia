extends RefCounted
## The four plants of the island: what each is called, what it sells for, how long it takes in a
## bed and what comes out of it. The wild patches, the greenhouses and the plaza share this table.

## Handled as a bed's stage everywhere: what the soil shows.
enum Stage { EMPTY, SPROUT, LEAFY, MATURE }

const IDS: Array[String] = ["med_herb", "stamina_root", "sun_hemp", "golden_blossom"]
const STAGES: Array[String] = ["Empty", "Sprout", "Leafy", "Ready"]
const LEAFY_FROM := 0.35

## `seconds` in moist soil by plain daylight. `wild` and `yield` are the least and the most that
## comes up, and `keep` is how often a harvest gives a seed back.
const CROPS := {
	"med_herb": {"label": "Med-Herb", "price": 5, "seconds": 420.0, "wild": Vector2i(2, 3), "yield": Vector2i(2, 3), "keep": 0.7, "tint": Color("8FD18A")},
	"stamina_root": {"label": "Stamina Root", "price": 6, "seconds": 480.0, "wild": Vector2i(2, 3), "yield": Vector2i(2, 3), "keep": 0.7, "tint": Color("D9A066")},
	"sun_hemp": {"label": "Sun-Hemp", "price": 14, "seconds": 600.0, "wild": Vector2i(1, 2), "yield": Vector2i(2, 3), "keep": 0.6, "tint": Color("C9C46A")},
	"golden_blossom": {"label": "Golden Blossom", "price": 32, "seconds": 840.0, "wild": Vector2i(1, 1), "yield": Vector2i(1, 2), "keep": 0.45, "tint": Color("F2B632")},
}

const MEDKIT_HERBS := 3
const BANDAGE_HERBS := 1
const BANDAGE_HEALS := 15.0
const TONIC_ROOTS := 2
const TONIC_SECONDS := 60.0


static func label(crop: String) -> String:
	return CROPS[crop]["label"]


static func tint(crop: String) -> Color:
	return CROPS[crop]["tint"]


static func stage_of(crop: String, grown: float) -> Stage:
	if crop == "":
		return Stage.EMPTY
	if grown >= 1.0:
		return Stage.MATURE
	return Stage.LEAFY if grown >= LEAFY_FROM else Stage.SPROUT


## A number out of a save, held between two others, or what to use instead.
static func number(value: Variant, instead: float, least: float, most: float) -> float:
	return clampf(float(value), least, most) if (value is float or value is int) and is_finite(value) else instead
