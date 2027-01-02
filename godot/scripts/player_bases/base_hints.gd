extends RefCounted
## First-time Camp hints. Each step waits until the last one is done, then gets out of the way.

const Tiers := preload("res://scripts/player_bases/base_tiers.gd")

const CORE := 0
const BUILD := 1
const RAID := 2
const RAISE := 3
const DONE := 4

const WORDS: Array[String] = [
	"Walk to the Base Core. Tap it for status. Hold it to open the builder.",
	"Stand on an open pad and build a generator. It runs the lights and the rig.",
	"Open the builder and call the proving raid when you are ready to hold it.",
	"Hold the raid, gather hardware and scrap, then raise the Camp to an Outpost.",
]


static func clamp_step(step: int) -> int:
	return clampi(step, CORE, DONE)


static func words(step: int) -> String:
	var now := clamp_step(step)
	return "" if now >= DONE else WORDS[now]


## How far a first Camp has come. Later ranks skip the rest.
static func advance(step: int, near_core: bool, has_generator: bool, raid_going: bool, raid_held: bool, rank: int) -> int:
	var now := clamp_step(step)
	if rank > Tiers.CAMP:
		return DONE
	if now <= CORE and near_core:
		now = BUILD
	if now <= BUILD and has_generator:
		now = RAID
	if now <= RAID and (raid_going or raid_held):
		now = RAISE
	if now <= RAISE and raid_held:
		now = RAISE
	return now


## An old save with no hint step: a later rank is done, a Camp with a generator is mid-way.
static func from_save(raw: Variant, planted: bool, rank: int, has_generator: bool) -> int:
	if raw is float or raw is int:
		return clamp_step(int(raw))
	if not planted:
		return CORE
	if rank > Tiers.CAMP:
		return DONE
	return RAID if has_generator else CORE
