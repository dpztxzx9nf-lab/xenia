extends RefCounted
## What a base gives away, how far that carries, and who lives near enough to notice: the one place
## for it. base_draw.gd asks while infected come one pack at a time, base_siege.gd when it counts who
## comes at night, and the build screen shows it.
##
## The more stands there, the further it is heard and seen. What that brings is decided by the place,
## because the night horde is made of the infected who really live around it. Far out there is hardly
## anybody, and whoever clears a town by day meets fewer of them at night.
##
## A base is not forgotten at once when it goes dark. `stir` is how far word of it has spread by now,
## in metres. The owner's own game keeps it, and everybody else reads it in the row of the base.

const PackLife := preload("res://scripts/world_gen/pack_life.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")

## The order is sent to other players, so only ever add to the end.
enum Cause { GENERATOR, LIGHTS, SHOTS, ENGINE, NOISE, SIEGE, COOKING, PEOPLE }

## Metres that each tier of the generator is heard, on a still night a quarter further.
const HUM: Array[float] = [190.0, 240.0, 290.0, 330.0, 370.0]
const NIGHT_AIR := 0.25
## What a wall of each tier lets through of it.
const MUFFLED: Array[float] = [1.0, 0.92, 0.85, 0.78, 0.72, 0.66]
const GLOW := 240.0  # In full darkness, for a base of middling size.
const DARK_FROM := 0.3
const LAMPS := Vector2(0.7, 1.25)  # Share of that for the smallest base and for the largest.
const LARGE := 40.0  # Tiers of all that stands there.
const SMELL := 150.0
const COOKED_FOR := 480.0  # Seconds that it hangs in the air.
const VOICES := 60.0
const EACH_VOICE := 15.0

const CATCHES_ON := 360.0  # Seconds in which word of it gets most of the way there,
const DIES_DOWN := 600.0  # and in which most of it is forgotten again.
const SHOTS_CATCH_ON := 90.0
const UNNOTICED := 110.0  # Metres of `stir` at which nobody comes for it at night.
const MOST_STIR := 900.0

const SPREADS := 1.6  # One who has noticed brings others along, so a horde gathers from further off.
const EACH_NEAR := 1.2
const EACH_TIER := 0.4  # Those who are always on the road somewhere, more of them for a larger base,
const EACH_NIGHT := 0.6  # and for one that is known.
const PLENTY := 12  # Below this it is few.
const PLENTY_MORE := 26
const KNOWN := 475.0  # Metres of `stir` at which all of those come.


## Cause -> metres, as far as that is a matter of the base itself. `absent` is one whose owner has
## left the world: there nobody cooks or talks.
static func given(base: Node3D, darkness: float, absent := false) -> Dictionary:
	var out := {}
	if base.powered():
		var hum: float = HUM[clampi(base.tier_of("generator"), 1, HUM.size()) - 1]
		if base.has_method("branch_of"):
			hum *= Catalog.generator_hum_scale(String(base.branch_of("generator")))
		out[Cause.GENERATOR] = hum * (1.0 + NIGHT_AIR * darkness) * MUFFLED[clampi(base.walls_tier, 0, MUFFLED.size() - 1)]
	if base.lamps_on() and darkness > DARK_FROM:
		out[Cause.LIGHTS] = GLOW * darkness * minf(lerpf(LAMPS.x, LAMPS.y, clampf(base.worth() / LARGE, 0.0, 1.0)), 1.0 if absent else LAMPS.y)
	if absent:
		return out
	if base.stove_on:
		out[Cause.COOKING] = SMELL
	if base.worth() > 0:
		out[Cause.PEOPLE] = VOICES + EACH_VOICE * base.folk.size()
	return out


## How far all of it together carries. Two things that can be heard and seen are noticed by more than
## either, but not by twice as many.
static func reach(out: Dictionary) -> float:
	var sum := 0.0
	for metres: float in out.values():
		sum += metres * metres
	return minf(sqrt(sum), MOST_STIR)


## What `stir` has become after so many seconds of a base giving away `toward` metres.
static func stirred(stir: float, toward: float, seconds: float, shots := false) -> float:
	var takes := DIES_DOWN if toward < stir else SHOTS_CATCH_ON if shots else CATCHES_ON
	return toward + (stir - toward) * exp(-seconds / takes)


## And what it will be in the night, in so many seconds, if everything stays switched as it is.
static func tonight(base: Node3D, seconds: float) -> float:
	var all_night := reach(given(base, 1.0))
	return all_night if base.stir < 0.0 else stirred(base.stir, all_night, maxf(seconds, 0.0))


## Who of the packs has noticed: [[pack, how many of it], ...]. Those that are up and about have
## bodies near somebody, and come or stay by their own senses.
static func near(core: Vector3, packs: Array, stir: float) -> Array:
	var found: Array = []
	var most := stir * SPREADS
	for index in packs.size():
		if not PackLife.settled(index):
			break
		if packs[index].get("awake", false):
			continue
		var at: Vector3 = packs[index]["at"]
		var gap := Vector2(at.x - core.x, at.z - core.z).length()
		if gap < most:
			var many := PackLife.living(packs[index]) * clampf(2.0 * (1.0 - gap / most), 0.0, 1.0)
			if many > 0.0:
				found.append([index, many])
	return found


## How many come in the night, before anybody says how few or how many there may be. 0 if the base
## has stayed unnoticed.
static func crowd(base: Node3D, noticed: Array, stir: float) -> float:
	if stir < UNNOTICED:
		return 0.0
	var close: float = noticed.reduce(func(sum: float, row: Array) -> float: return sum + row[1], 0.0)
	var loud := minf(stir / KNOWN, 1.0)
	# A faint hum turns few heads even where many live.
	return close * EACH_NEAR * loud * loud + (base.worth() * EACH_TIER + mini(base.nights_held, 10) * EACH_NIGHT) * loud


## Where most of them live, as the angle round the core, or INF if nobody does.
static func side(core: Vector3, packs: Array, noticed: Array) -> float:
	var sum := Vector2.ZERO
	for row: Array in noticed:
		var at: Vector3 = packs[row[0]]["at"]
		sum += Vector2(at.x - core.x, at.z - core.z).normalized() * float(row[1])
	return sum.angle() if sum.length() > 1.0 else INF


## So many set out, and are missing where they lived.
static func take(packs: Array, noticed: Array, many: float) -> void:
	var all: float = noticed.reduce(func(sum: float, row: Array) -> float: return sum + row[1], 0.0)
	for row: Array in noticed:
		PackLife.take(packs[row[0]], row[1] * minf(1.0, many / maxf(all, 0.001)))
