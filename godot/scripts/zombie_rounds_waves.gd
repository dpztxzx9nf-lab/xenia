extends RefCounted
## Who comes in each round of Zombie Rounds, and in what order.

const Zombie := preload("res://scripts/zombie.gd")
const Variants := preload("res://scripts/zombie_variants.gd")

## Variant, kind, first round, share of the wave, growth of that share each round after,
## and the most in one wave. Each one that is unlocked sends at least one.
const ROLES := [
	[Variants.FRESH, Zombie.Kind.RUNNER, 1, 0.34, -0.05, 8],
	[Variants.FLANKER, Zombie.Kind.WALKER, 2, 0.20, 0.0, 8],
	[Variants.LURKER, Zombie.Kind.WALKER, 2, 0.16, 0.0, 4],
	[Variants.CRAWLER, Zombie.Kind.WALKER, 3, 0.12, 0.0, 5],
	[Variants.HOWLER, Zombie.Kind.WALKER, 3, 0.07, 0.0, 3],
	[Variants.PLAIN, Zombie.Kind.BRUTE, 4, 0.08, 0.005, 5],
	[Variants.PLAIN, Zombie.Kind.RUNNER, 5, 0.08, 0.02, 14],
	[Variants.ARMORED, Zombie.Kind.WALKER, 4, 0.17, 0.02, 14],
]
const LEAST_SHARE := 0.14
const MOST_SHARE := 0.34
## At least this much of a wave is plain walkers.
const PLAIN_SHARE := 0.2
## When in the wave each sort may arrive, from 0 to 1. Lurkers have to hide before anyone looks.
const ARRIVES := {
	Variants.LURKER: Vector2(0.0, 0.3), Variants.FLANKER: Vector2(0.15, 0.95),
	Variants.HOWLER: Vector2(0.3, 0.7), Variants.ARMORED: Vector2(0.3, 1.0),
}
const BRIEFS := {
	1: "Walkers and the freshly turned. They sprint, then stagger.",
	2: "Flankers circle wide. Lurkers play dead near cover.",
	3: "Howlers rally the dead around them. Crawlers stay low.",
	4: "Armored dead. Go for the head or break the plates.",
}
const BOSS_BRIEF := "Armored Riot Commander inbound. Break the plates."
const LATER_BRIEF := "Mixed horde. More armor every round."


static func brief(round_number: int, boss: bool) -> String:
	return BOSS_BRIEF if boss else BRIEFS.get(round_number, LATER_BRIEF)


## The whole wave in order of arrival: [kind, variant] each.
static func roster(round_number: int, count: int, boss: bool) -> Array:
	var room := count - int(boss)
	var sends: Array[int] = []
	var total := 0
	for role: Array in ROLES:
		var later := round_number - int(role[2])
		var share := clampf(role[3] + role[4] * later, minf(role[3], LEAST_SHARE), MOST_SHARE)
		sends.append(clampi(roundi(room * share), 1, role[5]) if later >= 0 else 0)
		total += sends[-1]
	var most := maxi(1, floori(room * (1.0 - PLAIN_SHARE)))
	while total > most:
		# The largest group gives way first. The armored are listed last, so they keep theirs.
		sends[sends.find(sends.max())] -= 1
		total -= 1
	var line: Array = []
	for i in ROLES.size():
		for n in sends[i]:
			line.append([ROLES[i][1], ROLES[i][0]])
	while line.size() < room:
		line.append([Zombie.Kind.WALKER, Variants.PLAIN])
	if boss:
		line.append([Zombie.Kind.BOSS, Variants.ARMORED])
	var timed: Array = []
	for entry: Array in line:
		var span: Vector2 = ARRIVES.get(entry[1], Vector2(0.0, 1.0))
		if entry[0] >= Zombie.Kind.BRUTE:
			span = Vector2(0.45, 0.9)
		timed.append([randf_range(span.x, span.y), entry])
	timed.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return timed.map(func(row: Array) -> Array: return row[1])


## They come in packs with a breather between, and both tighten as rounds go by.
static func pack_size(round_number: int) -> int:
	return clampi(3 + round_number / 2, 3, 8)


static func lull(round_number: int) -> float:
	return maxf(1.0, 4.0 - 0.3 * round_number)


## How each variant differs from a walker of the same round: [toughness, pace, least pace].
static func trim(variant: int) -> Array:
	match variant:
		Variants.FLANKER: return [0.8, 1.15, 3.0]
		Variants.HOWLER: return [0.9, 1.0, 0.0]
		Variants.ARMORED: return [1.0, 0.92, 0.0]
		Variants.FRESH: return [0.9, 0.72, 0.0]
	return [1.0, 1.0, 0.0]
