extends RefCounted
## How those who come for a base go about it. A night's horde does not all come at one wall: once most
## of the first have fallen the next come round from the other sides. The more nights a base has come
## through, the more of them are quick, armored or heavy. Enough of them at one sound section climb it
## over each other's backs. One that screams hangs back, drives the others on and brings more.
##
## Only rules and numbers. base_siege.gd counts who has yet to come, base_attack.gd moves them.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Variants := preload("res://scripts/zombie_variants.gd")

const PUSH := 11  # About so many come together, and never more than base_attack.gd lets stand there.
const FEW_LEFT := 2  # Of those before them, when the next set out round the base.
const WALK_ROUND := 40.0  # Metres further out than where they are bodies. What that takes is the lull.

const PRESS := 4.5  # Seconds that a crowd leans on a section before one goes over it.
const CROWD: Array[int] = [2, 3, 4, 5, 6]  # How many that takes, by the tier of the wall.
const LANDS := 0.8  # Metres behind the wall where one comes down.
const GRIPS := 2.3  # From the middle of the wall to those who press against it.
const SPIKES := 1.0  # Harm to one that climbs over the spikes of the best wall.

const STANDS_OFF := 28.0  # Metres from the core to one that screams.
const POST_NEAR := 2.5
const TURNS_ON := 9.0  # Metres at which somebody who comes for it is worth more.
const RAGE := 8.0  # Seconds.
const RAGE_PACE := 1.35
const CALLS := 2  # More of them, by each scream,
const CALLED_MOST := 6  # in one night.
const HUM_PULL := 0.6  # How near the generator seems to those who come from the sides, while it runs.


## From where the push of this number comes, for a horde that came from `main`.
static func sides(push: int, main: float) -> Array[float]:
	match push % 3:
		1:
			return [main + PI * 0.5, main - PI * 0.5]
		2:
			return [main + PI, main]
	return [main]


## How many come next, of those who are left.
static func next_push(left: int, room: int) -> int:
	return clampi(ceili(left / maxf(1.0, ceilf(left / float(PUSH)))), 0, room)


## [kind, variant] of each of them. `last` is for the final push of the night.
## `rank` is the compound rank of a proving raid, or 0 for an ordinary night.
static func crowd(many: int, nights: int, push: int, last: bool, dice: RandomNumberGenerator, rank := 0) -> Array:
	var hard := mini(nights, 12)
	var made: Array = []
	if last and hard >= 2:
		for i in mini(1 + (hard - 2) / 4, 3):
			made.append([Zombie.Kind.BRUTE, Variants.PLAIN])
	if last and rank >= 3:
		made.append([Zombie.Kind.BRUTE, Variants.PLAIN])
	if last and rank >= 5:
		made.append([Zombie.Kind.BRUTE, Variants.ARMORED])
	if push > 0 and hard >= 1:
		made.append([Zombie.Kind.WALKER, Variants.HOWLER])
	if last and rank >= 4:
		made.append([Zombie.Kind.WALKER, Variants.HOWLER])
	if last and hard >= 3:
		made.append([Zombie.Kind.WALKER, Variants.BLOATER])
	if last and hard >= 6:
		made.append([Zombie.Kind.WALKER, Variants.HOWLER])
	var quick := 0.12 + 0.03 * hard
	var plated := 0.025 * hard
	var swollen := 0.02 * maxi(hard - 2, 0)
	while made.size() < many:
		var roll := dice.randf()
		if roll < quick:
			made.append([Zombie.Kind.RUNNER, Variants.FRESH if dice.randf() < 0.5 else Variants.PLAIN])
		elif roll < quick + plated:
			made.append([Zombie.Kind.WALKER, Variants.ARMORED])
		elif roll < quick + plated + swollen:
			made.append([Zombie.Kind.WALKER, Variants.BLOATER])
		elif roll > 0.94:
			made.append([Zombie.Kind.WALKER, Variants.CRAWLER])
		else:
			made.append([Zombie.Kind.WALKER, Variants.PLAIN])
	made.resize(many)
	# The heavy ones are slow, so they set out first. The one that screams comes last.
	return made


## The section of the wall that somebody at `off` from the core stands at, in the base's own space.
static func section_at(off: Vector3) -> int:
	var side := 0
	var most := -INF
	for s in 4:
		var out := off.rotated(Vector3.UP, -s * PI * 0.5).z
		if out > most:
			most = out
			side = s
	return side * 7 + clampi(floori((off.rotated(Vector3.UP, -side * PI * 0.5).x + Catalog.COMPOUND) / Catalog.COMPOUND * 3.5), 0, 6)


## Whether there is room behind a section to come down in: not where a house stands in the corner.
static func can_land(base: Node3D, section: int) -> bool:
	var k := section % 7
	if k == 0 or k == 6:
		return false
	if k == 1 or k == 5:
		var spot := Catalog.section_offset(section)
		for lot in range(Catalog.RING, Catalog.PLOTS):
			if not base.bay_of(lot).is_empty() and Catalog.bay_offset(lot).distance_to(spot) < 6.0:
				return false
	return true


static func climbs(zombie: CharacterBody3D) -> bool:
	return zombie.kind < Zombie.Kind.BRUTE and not zombie.crawling and not zombie.climbing() and zombie.variant != Variants.HOWLER and zombie.variant != Variants.BLOATER and zombie._hands() > 1
