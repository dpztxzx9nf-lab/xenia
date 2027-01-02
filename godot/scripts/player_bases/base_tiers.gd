extends RefCounted
## How far a compound has come: Camp, Outpost, Compound, Stronghold, Fortress.
## Station tiers stay in player_base_catalog.gd. This file is the compound rank other
## lanes read: which snap slots are open, and what the next rank asks for.
##
## Rank is 1 to 5. A save from before this has no rank: `from_save` then returns LAST
## so every bay that already stands stays open. A new plant starts at CAMP.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Materials := preload("res://scripts/trade/materials.gd")

const CAMP := 1
const OUTPOST := 2
const COMPOUND := 3
const STRONGHOLD := 4
const FORTRESS := 5
const FIRST := CAMP
const LAST := FORTRESS

const IDS: Array[String] = ["camp", "outpost", "compound", "stronghold", "fortress"]
const NAMES: Array[String] = ["Camp", "Outpost", "Compound", "Stronghold", "Fortress"]

## Snap slots open at this rank. Catalog.BAYS is 16 today; a later lane may add more,
## and then LAST must open that many.
const SLOTS: Array[int] = [4, 8, 12, 14, 16]

## Which bays those slots are, in Catalog order. Camp keeps the four ring pads nearest
## the gate. Each later rank adds the next pads that already exist.
const OPEN: Array = [
	[0, 1, 6, 7],
	[0, 1, 2, 3, 4, 5, 6, 7],
	[0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11],
	[0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13],
	[0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15],
]

## Materials to reach this rank from the one before. Camp is planted, so the first
## entry is unused.
const HARDWARE: Array[int] = [0, 12, 36, 64, 100]
const SCRAP: Array[int] = [0, 28, 80, 150, 240]
## A raid at the current rank must be held before the next rank can be raised.
const RAID: Array[bool] = [false, true, true, true, true]
## How many come for a proving raid at this rank. Camp is a first fight; Stronghold is a siege.
const RAID_SIZE: Array[int] = [8, 14, 20, 26, 32]
## The opening wave of that raid. The rest hang back and come in later pushes.
const RAID_OPEN: Array[int] = [5, 6, 8, 8, 10]

## Perimeter that this rank puts up on its own. Camp has none. These match the wall
## tiers already in the catalog: scrap, plate, heavy plate.
const WALLS: Array[int] = [0, 1, 2, 2, 3]

## What the rank looks like, for the core UI and for whoever draws it.
const LOOK: Array[String] = [
	"A tent, a campfire and a stash crate. Four snap slots.",
	"Scrap walls, a generator and a workbench. Eight snap slots.",
	"Concrete walls, a gate, turrets and a garage. Twelve snap slots.",
	"Watchtowers, an armory, a radio tower and a greenhouse. Fourteen snap slots.",
	"Reinforced walls, an underground vault and a full defense grid. Sixteen snap slots.",
]

## Real fixtures and stations this rank is about. Nothing here is a stand-in prop.
const LANDMARKS: Array = [
	["tent", "campfire", "stash"],
	["scrap_walls", "generator", "workbench"],
	["concrete_walls", "gate", "turret", "garage"],
	["watchtower", "armory", "radio", "greenhouse"],
	["reinforced_walls", "vault", "defense_grid"],
]


static func clamp_rank(rank: int) -> int:
	return clampi(rank, FIRST, LAST)


static func id_of(rank: int) -> String:
	return IDS[clamp_rank(rank) - 1]


static func name_of(rank: int) -> String:
	return NAMES[clamp_rank(rank) - 1]


static func rank_of_id(id: String) -> int:
	var i := IDS.find(id)
	return FIRST if i < 0 else i + 1


static func slots(rank: int) -> int:
	return SLOTS[clamp_rank(rank) - 1]


static func bays_open(rank: int) -> Array:
	return (OPEN[clamp_rank(rank) - 1] as Array).duplicate()


static func bay_open(rank: int, bay: int) -> bool:
	return bay in OPEN[clamp_rank(rank) - 1]


static func next_rank(rank: int) -> int:
	var now := clamp_rank(rank)
	return 0 if now >= LAST else now + 1


static func cost_hardware(rank: int) -> int:
	if rank < OUTPOST or rank > LAST:
		return 0
	return HARDWARE[rank - 1]


static func cost_scrap(rank: int) -> int:
	if rank < OUTPOST or rank > LAST:
		return 0
	return SCRAP[rank - 1]


static func needs_raid(rank: int) -> bool:
	if rank < OUTPOST or rank > LAST:
		return false
	return RAID[rank - 1]


## How many infected a proving raid at this rank sends, and how many of them open it.
static func raid_size(rank: int) -> int:
	return RAID_SIZE[clamp_rank(rank) - 1]


static func raid_open(rank: int) -> int:
	return mini(RAID_OPEN[clamp_rank(rank) - 1], raid_size(rank))


## Compound and later proving raids end with a heavy infected. Fortress sends two.
static func raid_boss(rank: int) -> bool:
	return clamp_rank(rank) >= COMPOUND


static func walls_of(rank: int) -> int:
	return WALLS[clamp_rank(rank) - 1]


static func look_of(rank: int) -> String:
	return LOOK[clamp_rank(rank) - 1]


## How many trim, accent and paint colors this rank may cycle. Later ranks keep the earlier ones.
const TRIM_OPEN: Array[int] = [3, 4, 6, 7, 8]
const ACCENT_OPEN: Array[int] = [3, 4, 6, 7, 8]
const PAINT_OPEN: Array[int] = [0, 3, 6, 7, 8]


static func trim_count(rank: int) -> int:
	return TRIM_OPEN[clamp_rank(rank) - 1]


static func accent_count(rank: int) -> int:
	return ACCENT_OPEN[clamp_rank(rank) - 1]


static func paint_count(rank: int) -> int:
	return PAINT_OPEN[clamp_rank(rank) - 1]


static func lets_flag(rank: int) -> bool:
	return clamp_rank(rank) >= OUTPOST


static func lets_sign(rank: int) -> bool:
	return clamp_rank(rank) >= OUTPOST


static func lets_shape(rank: int) -> bool:
	return clamp_rank(rank) >= COMPOUND


static func lets_banner(rank: int) -> bool:
	return clamp_rank(rank) >= STRONGHOLD


## What this rank just opened, for the moment it is raised.
static func unlock_words(rank: int) -> String:
	match clamp_rank(rank):
		OUTPOST:
			return "Scrap walls stand, eight snap slots, paint, a flag and a sign."
		COMPOUND:
			return "Concrete walls, a gate, wall shapes and twelve snap slots."
		STRONGHOLD:
			return "Watch posts, a radio tower, a clan banner and fourteen snap slots."
		FORTRESS:
			return "Reinforced walls, a vault hatch, the last colors and every snap slot."
		_:
			return "A tent, a campfire and four snap slots."


static func landmarks(rank: int) -> Array:
	return (LANDMARKS[clamp_rank(rank) - 1] as Array).duplicate()


## What a save or another game said. Missing or nonsense keeps an old compound whole.
static func from_save(raw: Variant, missing := LAST) -> int:
	if raw is String and IDS.has(raw):
		return rank_of_id(raw)
	if raw is float or raw is int:
		var n := int(raw)
		if n >= FIRST and n <= LAST:
			return n
	return clamp_rank(missing)


## Rank to write for a compound that already has these bays and walls, when the save
## never stored one. A later lane may call this while migrating.
static func inferred(bays: Dictionary, walls: int) -> int:
	var highest := FIRST
	for rank in range(FIRST, LAST + 1):
		if walls >= walls_of(rank):
			highest = rank
	for key: Variant in bays:
		if not str(key).is_valid_int():
			continue
		var bay := int(key)
		var found := LAST
		for rank in range(FIRST, LAST + 1):
			if bay_open(rank, bay):
				found = rank
				break
		highest = maxi(highest, found)
	return highest


## Whether this rank can be raised: materials in reach, and the raid held if asked.
static func ready(rank: int, hardware: int, scrap: int, raid_held: bool) -> bool:
	var nxt := next_rank(rank)
	if nxt == 0:
		return false
	if hardware < cost_hardware(nxt) or scrap < cost_scrap(nxt):
		return false
	return raid_held or not needs_raid(nxt)


static func need_words(rank: int) -> String:
	var nxt := next_rank(rank)
	if nxt == 0:
		return "This is a Fortress. There is no further rank."
	var bits := PackedStringArray()
	bits.append("%d hardware" % cost_hardware(nxt))
	bits.append(Materials.cost_words(cost_scrap(nxt)))
	if needs_raid(nxt):
		bits.append("hold a raid at %s" % name_of(rank))
	return "Next: %s. Needs %s." % [name_of(nxt), ", ".join(bits)]


## What is still missing for the next rank, so the next goal stays in view.
static func goal_words(rank: int, hardware: int, scrap: int, raid_held: bool) -> String:
	var nxt := next_rank(rank)
	if nxt == 0:
		return "Fortress stands. Keep the walls, the yard and the vault."
	var bits := PackedStringArray()
	var need_hw := cost_hardware(nxt) - hardware
	var need_sc := cost_scrap(nxt) - scrap
	if need_hw > 0:
		bits.append("%d more hardware" % need_hw)
	if need_sc > 0:
		bits.append("%s more" % Materials.cost_words(need_sc))
	if needs_raid(nxt) and not raid_held:
		bits.append("hold the proving raid")
	if bits.is_empty():
		return "Ready to raise %s." % name_of(nxt)
	return "Next: %s. %s." % [name_of(nxt), ", ".join(bits)]


## The table is only useful if it stays in step with the catalog's sixteen bays.
static func sane() -> bool:
	if IDS.size() != LAST or NAMES.size() != LAST or SLOTS.size() != LAST:
		return false
	if OPEN.size() != LAST or HARDWARE.size() != LAST or SCRAP.size() != LAST:
		return false
	if RAID.size() != LAST or WALLS.size() != LAST or LOOK.size() != LAST or LANDMARKS.size() != LAST:
		return false
	if RAID_SIZE.size() != LAST or RAID_OPEN.size() != LAST:
		return false
	if TRIM_OPEN.size() != LAST or ACCENT_OPEN.size() != LAST or PAINT_OPEN.size() != LAST:
		return false
	if TRIM_OPEN[LAST - 1] != Catalog.TRIM.size() or ACCENT_OPEN[LAST - 1] != Catalog.ACCENT.size():
		return false
	if SLOTS[LAST - 1] != Catalog.BAYS:
		return false
	var seen := {}
	for rank in range(FIRST, LAST + 1):
		var open: Array = OPEN[rank - 1]
		if open.size() != SLOTS[rank - 1]:
			return false
		if rank > FIRST and SLOTS[rank - 1] <= SLOTS[rank - 2]:
			return false
		if rank > FIRST and (HARDWARE[rank - 1] <= 0 or SCRAP[rank - 1] <= 0 or not RAID[rank - 1]):
			return false
		if RAID_SIZE[rank - 1] < RAID_OPEN[rank - 1] or RAID_OPEN[rank - 1] < 4:
			return false
		if rank > FIRST and RAID_SIZE[rank - 1] <= RAID_SIZE[rank - 2]:
			return false
		var here := {}
		for bay: Variant in open:
			var i := int(bay)
			if i < 0 or i >= Catalog.BAYS or here.has(i):
				return false
			here[i] = true
			seen[i] = true
		if rank > FIRST:
			for bay: Variant in OPEN[rank - 2]:
				if not bay_open(rank, int(bay)):
					return false
	return seen.size() == Catalog.BAYS
