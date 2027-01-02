extends RefCounted
## The night hordes. Every night one sets out for each base that has something to lose and whose
## owner is in the world. It really walks there, as one of hordes.gd, so it can be seen coming, shot
## at on the road and led astray. When it comes is known long before: each place has its own hour, the
## same in every game, see `arrives`.
##
## Whoever runs a world's zombies has one of these, next to its base_attack.gd, which fights out what
## happens at the walls. The night is won once nobody is left or the day comes. It is lost once they
## have broken open what the base keeps its things in. Then they have what they came for and leave.
##
## How many come is no fixed number. They are the infected who live near enough to have noticed the
## base, see base_pull.gd, and some off the roads. To one that nobody has noticed nobody comes.
##
## On some nights it is no horde but people in a truck, see base_crew.gd. A row stands for either.
##
## After a night that was held a plane drops a crate beside the base, for whoever is there.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Hordes := preload("res://scripts/world_gen/hordes/hordes.gd")
const Draw := preload("res://scripts/player_bases/base_draw.gd")
const Pull := preload("res://scripts/player_bases/base_pull.gd")
const Loot := preload("res://scripts/world_gen/supply_drops/drop_loot.gd")
const Schedule := preload("res://scripts/world_gen/supply_drops/drop_schedule.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Tactics := preload("res://scripts/player_bases/night_tactics.gd")
const Crew := preload("res://scripts/player_bases/base_crew.gd")
const Tiers := preload("res://scripts/player_bases/base_tiers.gd")

## The order is sent to other players, so only ever add to the end.
enum Phase { COMING, HERE, HELD, LOST }

const DAY := 24.0
const HOURS: Array[float] = [21.0, 21.75, 22.5, 23.25]  # So that not everybody's comes at once.
const DAWN := 5.5
const WORTH := 3  # Tiers of anything that stand there. Whoever has only begun is let be.
const LEAD := 240.0  # Seconds from the warning until they are there,
const SIREN := 120.0  # and how much sooner a siren on a mast gives it.
const LATE := 20.0  # A world that comes to it later than this waits for the next night.
const LEAST := 6
const MOST_CAME := 40
const EACH_HAND := 4.0  # For everybody of the clan who is in the world, after the first.
const TOWARD := 3.0  # How much worse a way is, at the most, that does not come from where they live.
const COUNTS := 20.0  # Seconds between two looks at who would come next.
const BEARINGS := 12
const STRIDE := 28.0  # Metres between two looks at the ground on the way.
const CLEAR := 170.0  # Metres that nobody may be near to where they set out.
const TOLD_FOR := 10.0
const MOST_DUE := 400
const MOST := 40  # Of either, in what another game says. A crate lies for a quarter of an hour.

## The number of the push goes above the side in one number, which games from before it can read too.
const PUSH_SHIFT := 3
const CALLED_SHIFT := 6
const CREW_BIT := 9  # Set if it is a crew.
const RANK_BIT := 10  # Set if this is a proving raid for the next compound rank.
const SIDE_MOST := 2047
const BY_ROAD := -3  # In place of the number of a horde.

const PLANE_AFTER := 12.0
const DOWN := Schedule.FLY + Schedule.FALL
const LIES := 900.0
const LINGER := 60.0
const CRATE_REACH := 5.0
const CRATE_SPOTS: Array[Vector2] = [Vector2(7.0, 24.0), Vector2(-7.0, 24.0), Vector2(0.0, 27.0), Vector2(24.0, 7.0), Vector2(-24.0, 7.0), Vector2(0.0, -25.0)]
const HAUL := Vector2i(120, 25)  # And for each of them that came.
const SCRAP := Vector2i(60, 8)

var attacks: RefCounted  # base_attack.gd
var hordes: Hordes
var raiders: Node3D  # raider_manager.gd, or how the server runs them.
var clock := func() -> float: return 0.0
var day := func() -> float: return 2880.0
var hands := func(_whose: int) -> int: return 1  # How many of its clan are in the world.
var spill := func(_rows: Array, _from: Vector3, _spot: Vector3) -> void: pass
## Whose base -> {phase, night, size, left, side, eta, prize, slot, secs, look, best, rest, push, called}.
## `rest` are those who are neither on the road nor at the walls yet, see `_press_on`.
var rows: Dictionary[int, Dictionary] = {}
var crews: Array[Crew] = []
var crates: Array[Dictionary] = []  # {id, whose, at, age, open, rows}
var dice := RandomNumberGenerator.new()

var _seen: Dictionary[int, int] = {}  # Whose base -> the last night that was seen to.
var _next := 1
var due: Dictionary[int, int] = {}  # Whose base -> how many would come next, if all stays as it is.
var _count := 0.0
var _said := ""
var news := false  # Until whoever tells the others has seen to it.


# When

## What the hour of a place is worked out from, so that nobody has to be told.
static func hour_of(core: Vector3) -> float:
	return HOURS[posmod(roundi(core.x / 8.0) * 7 + roundi(core.z / 8.0) * 3, HOURS.size())]


## On the clock that everybody shares, when the horde of this night is at a base.
static func arrives(core: Vector3, night: int, day_long: float) -> float:
	return (night + hour_of(core) / DAY) * day_long


## The next one that is still to come.
static func next_at(core: Vector3, now: float, day_long: float) -> float:
	var night := floori(now / day_long)
	return arrives(core, night if arrives(core, night, day_long) > now else night + 1, day_long)


static func wanted(base: Node3D) -> bool:
	return base.worth() >= WORTH


static func lead_of(base: Node3D) -> float:
	return LEAD + (SIREN if base.tier_of("siren") > 0 else 0.0)


## So many of them, and 0 if word of it has not spread far enough. `hands_on` are those of the clan who
## are in the world, and `packs` is where infected live.
static func size_for(base: Node3D, hands_on: int, packs: Array, stir: float) -> int:
	if stir < Pull.UNNOTICED:
		return 0
	var many := Pull.crowd(base, Pull.near(base.core_at(), packs, stir), stir) + maxi(hands_on - 1, 0) * EACH_HAND
	return clampi(roundi(many), LEAST, MOST_CAME)


static func stir_of(base: Node3D) -> float:
	return base.stir if base.stir >= 0.0 else Pull.tonight(base, 0.0)


## Who would come next to each base, for whoever lives there.
func _count_due(standing: Dictionary, now: float) -> void:
	due.clear()
	for whose: int in standing:
		var base: Node3D = standing[whose]
		if on(whose) or not wanted(base) or attacks.absent.call(whose):
			continue
		var day_long: float = day.call()
		var at := next_at(base.core_at(), now, day_long)
		if at - now < lead_of(base):
			at += day_long  # That one has been seen to already.
		var wait := at - lead_of(base) - now
		var stir := Pull.tonight(base, wait)
		if Crew.comes(base.core_at(), floori(at / day_long), base.nights_held):
			due[whose] = Crew.size_for(base.nights_held, hands.call(whose), base.worth()) if stir >= Pull.UNNOTICED else 0
		else:
			due[whose] = size_for(base, hands.call(whose), attacks.host._packs, stir)


## What they are after: where things are kept, or else what earns, or else whatever there is.
static func prize_of(base: Node3D) -> String:
	for kind: String in ["vault", "generator", "home"]:
		for i in Catalog.BAYS:
			if String(base.bay_of(i).get("kind", "")) == kind and base.stage_of("b%d" % i) < 2:
				return "b%d" % i
	for i in Catalog.BAYS:
		if not base.bay_of(i).is_empty() and base.stage_of("b%d" % i) < 2:
			return "b%d" % i
	return ""


# The night

func on(whose: int) -> bool:
	return rows.has(whose) and rows[whose]["phase"] <= Phase.HERE and rows[whose]["slot"] != -2


## Those who have not yet reached the walls.
func behind(whose: int) -> int:
	if not on(whose):
		return 0
	return int(rows[whose]["rest"]) + (hordes.size_of(rows[whose]["slot"]) if _band(whose) != {} else 0)


## True if there is news for everyone. `people` are all players, in world metres.
func tick(step: float, people: Array) -> bool:
	if hordes == null:
		return false
	var standing: Dictionary = attacks.bases.call()
	var now: float = clock.call()
	for whose: int in standing:
		if not rows.has(whose) and _due(whose, standing[whose], now):
			var night := floori(now / float(day.call()))
			if Crew.comes(standing[whose].core_at(), night, standing[whose].nights_held) and raiders and raiders.spare_crew():
				begin_crew(whose, night)
			else:
				_begin(whose, night)
	for whose: int in rows.keys():
		if not is_instance_valid(standing.get(whose)):
			_call_off(whose)
		elif rows[whose]["phase"] >= Phase.HELD:
			_tend(whose, standing[whose], step, now)
		elif rows[whose]["slot"] == -2:
			_look(whose, standing[whose], people)
		else:
			_tend(whose, standing[whose], step, now)
	_tend_crates(step)
	_tend_crews(standing, step, people)
	_count -= step
	if _count <= 0.0 or due.keys().any(func(whose: int) -> bool: return not standing.has(whose)):
		_count = COUNTS
		_count_due(standing, now)
	var words := JSON.stringify([rows.keys().map(func(whose: int) -> Array: return [whose, rows[whose]["phase"], rows[whose]["left"], roundi(rows[whose]["eta"] / 5.0)]), crates.map(func(crate: Dictionary) -> Array: return [crate["id"], crate["open"]]), crews.map(func(crew: Crew) -> int: return crew.id), due])
	if words == _said and not crews.any(func(crew: Crew) -> bool: return crew.news):
		return false
	for crew in crews:
		crew.news = false
	_said = words
	news = true
	return true


func _due(whose: int, base: Node3D, now: float) -> bool:
	var day_long: float = day.call()
	var night := floori(now / day_long)
	var late := now - (arrives(base.core_at(), night, day_long) - lead_of(base))
	if late < 0.0 or late > LATE or _seen.get(whose, -1) == night:
		return false
	return wanted(base) and not attacks.absent.call(whose) and stir_of(base) >= Pull.UNNOTICED


## A rank-up raid, called from the core. The usual night warning follows once they set out.
func call_rank_raid(whose: int) -> bool:
	if on(whose) or rows.has(whose) or hordes == null:
		return false
	var standing: Dictionary = attacks.bases.call()
	if not standing.has(whose):
		return false
	var night := floori(clock.call() / float(day.call()))
	_begin(whose, night)
	rows[whose]["rank"] = true
	rows[whose]["rank_n"] = Tiers.clamp_rank(int(standing[whose].rank))
	news = true
	return true


## Also for checks, which cannot wait for the night.
func _begin(whose: int, night: int) -> void:
	_seen[whose] = night
	rows[whose] = {"phase": Phase.COMING, "night": night, "size": 0, "left": 0, "side": 0.0, "eta": 0.0, "prize": "", "slot": -2, "secs": 0.0, "look": 0, "best": {}, "rest": 0, "push": 0, "called": 0, "from": dice.randf() * TAU, "toward": INF}


## People come this time. Also for checks.
func begin_crew(whose: int, night: int, from := INF, number := -1) -> Crew:
	var base: Node3D = attacks.bases.call()[whose]
	_begin(whose, night)
	var crew := Crew.new()
	crew.id = _next
	_next += 1
	crew.setup(self, base, whose, night, hands.call(whose), number)
	crew.side = _dry_side(base) if from == INF else from
	crews.append(crew)
	rows[whose].merge({"slot": BY_ROAD, "crew": crew, "size": crew.size, "left": crew.size, "side": crew.side, "eta": lead_of(base), "prize": prize_of(base)}, true)
	return crew


## Where the land is flat and dry enough to drive over.
func _dry_side(base: Node3D) -> float:
	var core: Vector3 = base.core_at()
	var best := 0.0
	var least := INF
	var from := dice.randf() * TAU
	for n in BEARINGS:
		var side := from + n * TAU / BEARINGS
		var bad := n * 0.05
		var before := core.y
		for far in range(1, 8):
			var high := Places.height_at(core.x + cos(side) * far * 25.0, core.z + sin(side) * far * 25.0)
			bad += (8.0 if high < Hordes.SHORE else 0.0) + maxf(0.0, absf(high - before) - 3.0) * 0.4
			before = high
		if bad < least:
			least = bad
			best = side
	return best


func _tend_crews(standing: Dictionary, step: float, people: Array) -> void:
	for crew: Crew in crews.duplicate():
		var row: Dictionary = rows.get(crew.whose, {})
		var on_it: bool = row.get("crew") == crew and row["phase"] <= Phase.HERE
		if is_instance_valid(standing.get(crew.whose)):
			crew.tick(standing[crew.whose], step, people, row["eta"] if on_it else 0.0)
		else:
			crew.quit()
		if crew.over:
			crews.erase(crew)


func crew_at(whose: int) -> Crew:
	return rows[whose].get("crew") if rows.has(whose) else null


## Compound rank of a proving raid, or 0 for an ordinary night.
func raid_rank(whose: int) -> int:
	if not rows.has(whose) or rows[whose].get("rank") != true:
		return 0
	return Tiers.clamp_rank(int(rows[whose].get("rank_n", Tiers.CAMP)))


## Somebody at `spot` wants to pull the charge off their wall, to have the bag back, or to search the
## truck that was left.
func meddle(id: int, what: String, spot: Vector3, slack := 0.0) -> bool:
	for crew in crews:
		if crew.id == id:
			var base: Node3D = attacks.bases.call().get(crew.whose)
			var did := false
			match what:
				"search":
					did = crew.search(spot, slack)
				"bag":
					did = crew.give_back(spot, slack)
				"pull":
					did = is_instance_valid(base) and crew.pull(base, spot, slack)
			crew.news = crew.news or did
			return did
	return false


func gun() -> Array:
	return Loot._gun(Pickup.HEAVY, dice, true)


## One way at a time, because asking for the ground is slow. They come over land, and set out where
## nobody is.
func _look(whose: int, base: Node3D, people: Array) -> void:
	var row := rows[whose]
	if row["phase"] >= Phase.HELD:
		return
	var core: Vector3 = base.core_at()
	var far: float = lead_of(base) * Hordes.PACE + attacks.APPEAR  # From where they are bodies they run.
	var side: float = row["from"] + row["look"] * TAU / BEARINGS
	var way := Vector2.from_angle(side)
	var bad := 0.0
	var steps := ceili(far / STRIDE)
	var before := core.y
	for n in range(1, steps + 1):
		var spot := Vector2(core.x, core.z) + way * minf(n * STRIDE, far)
		var high := Places.height_at(spot.x, spot.y)
		if high < Hordes.SHORE:
			bad += 6.0 if n == steps else 2.0
		elif absf(high - before) > STRIDE * Hordes.STEEP:
			bad += 1.0
		before = high
	var at := Vector3(core.x + way.x * far, before, core.z + way.y * far)
	for who: Vector3 in people:
		if Vector2(who.x - at.x, who.z - at.z).length() < CLEAR:
			bad += 3.0
	if row["look"] == 0:
		row["toward"] = Pull.side(core, attacks.host._packs, Pull.near(core, attacks.host._packs, stir_of(base)))
	if row["toward"] != INF:
		bad += absf(angle_difference(side, row["toward"])) / PI * TOWARD
	if row["best"].is_empty() or bad < row["best"]["bad"]:
		row["best"] = {"bad": bad, "at": at, "side": side}
	row["look"] += 1
	if row["look"] < BEARINGS:
		return
	var stir := stir_of(base)
	row["size"] = size_for(base, hands.call(whose), attacks.host._packs, stir)
	var opening := mini(row["size"], Hordes.MOST)
	if row.get("rank") == true:
		var rank_n := Tiers.clamp_rank(int(row.get("rank_n", base.rank)))
		row["rank_n"] = rank_n
		row["size"] = maxi(row["size"], Tiers.raid_size(rank_n))
		opening = mini(Tiers.raid_open(rank_n), row["size"])
	if row["size"] <= 0:
		rows.erase(whose)  # It has gone dark just in time.
		return
	row["slot"] = hordes.send(whose, row["best"]["at"], core, mini(opening, Hordes.MOST), people)
	if row["slot"] < 0:
		rows.erase(whose)  # The roads are full of them already.
		return
	Pull.take(attacks.host._packs, Pull.near(core, attacks.host._packs, stir), row["size"])
	row["rest"] = maxi(0, row["size"] - opening)
	row["prize"] = prize_of(base)
	row["side"] = row["best"]["side"]
	row["left"] = row["size"]
	row["eta"] = lead_of(base)


func _band(whose: int) -> Dictionary:
	var band: Dictionary = hordes.bands.get(rows[whose]["slot"], {})
	return band if band.get("siege") == whose else {}


func _tend(whose: int, base: Node3D, step: float, now: float) -> void:
	var row := rows[whose]
	if row["phase"] >= Phase.HELD:
		row["secs"] -= step
		if row["secs"] <= 0.0:
			rows.erase(whose)
		return
	if row.has("crew"):
		_tend_crew_row(whose, row, step, now)
		return
	var core: Vector3 = base.core_at()
	_press_on(whose, base)
	var there: int = attacks.at_walls(whose)
	row["left"] = there + behind(whose)
	if _band(whose) != {}:
		var off: Vector3 = hordes.row(row["slot"])["at"] - core
		row["eta"] = maxf(0.0, Vector2(off.x, off.z).length() - attacks.APPEAR) / Hordes.PACE
		row["side"] = atan2(off.z, off.x)
	if there > 0:
		row["phase"] = Phase.HERE
		row["eta"] = 0.0
	var day_long: float = day.call()
	if row["prize"] != "" and base.stage_of(row["prize"]) == 2:
		_end(whose, Phase.LOST)
	elif row["left"] <= 0:
		_end(whose, Phase.HELD)
		_send_plane(whose, base, row["size"])
	elif now > (int(row["night"]) + 1 + DAWN / DAY) * day_long:
		_end(whose, Phase.HELD)
		if there > 0:
			_send_plane(whose, base, row["size"])


func _tend_crew_row(whose: int, row: Dictionary, step: float, now: float) -> void:
	var crew: Crew = row["crew"]
	row["eta"] = maxf(0.0, row["eta"] - step)
	row["side"] = crew.side
	row["left"] = crew.left()
	match crew.stage:
		Crew.Stage.WORK:
			row["phase"] = Phase.HERE
			if now > (int(row["night"]) + 1 + DAWN / DAY) * float(day.call()):
				crew.age = maxf(crew.age, Crew.MOST_TIME)
		Crew.Stage.OFF:
			_end(whose, Phase.LOST if crew.loot else Phase.HELD)
		Crew.Stage.STAYS:
			_end(whose, Phase.HELD)
	if crew.over and row["phase"] <= Phase.HERE:
		_call_off(whose)


## Those who have hung back come round from the other sides once most of the ones before them are down.
## With nobody near to see it they all go at it together.
func _press_on(whose: int, base: Node3D) -> void:
	var row := rows[whose]
	var there: int = attacks.at_walls(whose)
	if row["rest"] <= 0 or _band(whose) != {}:
		return
	var watched: bool = attacks.watched(base)
	if watched and there > Tactics.FEW_LEFT:
		return
	var many := Tactics.next_push(row["rest"], attacks.MOST_COMING - there)
	if many <= 0:
		return
	row["push"] += 1 if watched else 0
	row["rest"] -= many
	var lit: int = base.lit_side()
	if lit >= 0:
		# All of them come to the light. Every third push is one from a single side, see Tactics.sides.
		var out := Catalog.section_out(lit * 7).rotated(Vector3.UP, base._yaw)
		row["side"] = atan2(out.z, out.x)
		row["push"] = mini(ceili(row["push"] / 3.0) * 3, 6)
	var from := Tactics.sides(row["push"], row["side"])
	var crowd := Tactics.crowd(many, base.nights_held, row["push"], row["rest"] <= 0, dice, raid_rank(whose))
	for i in from.size():
		var part: Array = []
		for n in crowd.size():
			if n % from.size() == i:
				part.append(crowd[n])
		if not part.is_empty():
			attacks.send(whose, base, from[i], part)


## Those at the base have been counted, and the rest of their horde keeps back.
func hold_back(whose: int, many: int) -> void:
	rows[whose]["rest"] += many


## One of them screams, and a few more hear it. Returns how many.
func called(whose: int) -> int:
	if not on(whose):
		return 0
	var row := rows[whose]
	var more := clampi(Tactics.CALLED_MOST - int(row["called"]), 0, Tactics.CALLS)
	row["called"] += more
	row["size"] += more
	row["rest"] += more
	return more


func _end(whose: int, how: Phase) -> void:
	var row := rows[whose]
	attacks.stand_down(whose, how == Phase.HELD)
	hordes.dismiss(whose)
	row["phase"] = how
	row["secs"] = TOLD_FOR
	row["left"] = 0
	news = true


## The base is gone, or stands elsewhere now.
func _call_off(whose: int) -> void:
	hordes.dismiss(whose)
	if rows[whose].has("crew"):
		rows[whose]["crew"].quit()
	rows.erase(whose)


func call_off(whose: int) -> void:
	if rows.has(whose) and rows[whose]["phase"] <= Phase.HERE:
		_call_off(whose)


func renamed(from: int, to: int) -> void:
	for kept: Dictionary in [rows, _seen, due]:
		if kept.has(from):
			kept[to] = kept[from]
			kept.erase(from)
	if hordes:
		for band: Dictionary in hordes.bands.values():
			if band.get("siege") == from:
				band["siege"] = to
	for crew in crews:
		if crew.whose == from:
			crew.whose = to
	for crate in crates:
		if crate["whose"] == from:
			crate["whose"] = to


# The crate

func _send_plane(whose: int, base: Node3D, came: int) -> void:
	var core: Vector3 = base.core_at()
	var best := Vector3.INF
	var least := INF
	for off in CRATE_SPOTS:
		var at := core + Vector3(off.x, 0.0, off.y).rotated(Vector3.UP, base._yaw)
		at.y = Places.height_at(at.x, at.z)
		var lean := absf(Places.height_at(at.x + 1.5, at.z) - Places.height_at(at.x - 1.5, at.z)) + absf(Places.height_at(at.x, at.z + 1.5) - Places.height_at(at.x, at.z - 1.5))
		var bad := lean + (50.0 if at.y < Hordes.SHORE or attacks.host_built(at) else 0.0)
		if bad < least - 0.5:
			least = bad
			best = at
	var nights := mini(base.nights_held + 1, 99)  # With this one, which its owner's game has yet to count.
	crates.append({"id": _next, "whose": whose, "at": best, "age": -PLANE_AFTER, "open": false, "left": LIES, "for": [came, nights, mini(hands.call(whose), 4)], "rows": rows_for(came, nights, mini(hands.call(whose), 4), dice)})
	_next += 1


## Plate and parts for the walls, rounds, something to patch up with, and plans or a gun. More if
## more of them came, and enough guns for all who live there.
static func rows_for(came: int, nights: int, many_hands: int, roll: RandomNumberGenerator) -> Array:
	var night := true
	# A base that has come through many nights gets more of what it cannot buy.
	var found := [["swap", HAUL.x + HAUL.y * came, "pay"], ["scrap", SCRAP.x + SCRAP.y * came], ["ammo", 2 + many_hands + mini(nights / 3, 3)], ["medkit", 1 + many_hands], ["armor", 50 if nights < 5 else 100], ["blueprint", clampi(1 + nights / 5, 1, 3)]]
	for i in many_hands:
		found.append(Loot._gun(Pickup.HEAVY if nights >= 3 else Pickup.RARE, roll, night))
	return found


func _tend_crates(step: float) -> void:
	for crate: Dictionary in crates.duplicate():
		crate["age"] += step
		crate["left"] -= step
		if crate["left"] <= 0.0:
			crates.erase(crate)


## Somebody standing at `spot`, in world metres, has got the lid off. True if that is news.
func open(id: int, spot: Vector3, slack := 0.0) -> bool:
	for crate in crates:
		var at: Vector3 = crate["at"]
		if crate["id"] != id or crate["open"] or crate["age"] < DOWN - slack or Vector2(at.x - spot.x, at.z - spot.z).length() > CRATE_REACH + slack or absf(at.y - spot.y) > 5.0:
			continue
		crate["open"] = true
		crate["left"] = LINGER
		spill.call(crate["rows"], at + Vector3.UP * 0.85, spot)
		return true
	return false


# For the others

## [[whose, phase, night, from where in eighths of a turn, how many are left, seconds until they are
## there, how many came, which of the hordes it is], ...] and [[id, whose, x, y, z, age, open, and what the crate is for: how
## many came, the nights held and how many live there], ...]
func pack() -> Dictionary:
	var told: Array = []
	for whose: int in rows:
		var row := rows[whose]
		if row["slot"] != -2:
			told.append([whose, row["phase"], row["night"], posmod(roundi(float(row["side"]) / TAU * 8.0), 8) | mini(row["push"], 7) << PUSH_SHIFT | mini(row["called"], 7) << CALLED_SHIFT | int(row.has("crew")) << CREW_BIT | int(row.get("rank") == true) << RANK_BIT, row["left"], roundi(row["eta"]), row["size"], row["slot"] if _band(whose) != {} else -1])
	return {"rows": told, "crates": crates.map(func(crate: Dictionary) -> Array: return [crate["id"], crate["whose"], snappedf(crate["at"].x, 0.01), snappedf(crate["at"].y, 0.01), snappedf(crate["at"].z, 0.01), snappedf(crate["age"], 0.1), int(crate["open"])] + crate["for"]), "crews": crews.map(func(crew: Crew) -> Array: return crew.pack()), "due": due.keys().map(func(whose: int) -> Array: return [whose, due[whose]])}


## Which way they came from, in eighths of a turn, which push this is, and how many a screamer has
## brought so far, as `pack` tells it.
static func side_of(row: Array) -> int:
	return int(row[3]) & 7


static func push_of(row: Array) -> int:
	return int(row[3]) >> PUSH_SHIFT & 7


static func called_of(row: Array) -> int:
	return int(row[3]) >> CALLED_SHIFT & 7


static func by_road(row: Array) -> bool:
	return int(row[3]) >> CREW_BIT & 1 == 1


static func proving(row: Array) -> bool:
	return int(row[3]) >> RANK_BIT & 1 == 1


static func checked(told: Variant) -> Array:
	if told is not Array:
		return []
	return (told as Array).slice(0, MOST).filter(func(each: Variant) -> bool:
		return each is Array and each.size() == 8 and each.all(ClanPass.number) and int(each[1]) >= 0 and int(each[1]) < Phase.size()).map(func(each: Array) -> Array:
			return [int(each[0]), int(each[1]), int(each[2]), clampi(int(each[3]), 0, SIDE_MOST), clampi(int(each[4]), 0, 99), clampi(int(each[5]), 0, 999), clampi(int(each[6]), 0, 99), clampi(int(each[7]), -1, Hordes.SLOTS - 1)])


static func checked_due(told: Variant) -> Dictionary:
	var found := {}
	if told is Array:
		for each: Variant in (told as Array).slice(0, MOST_DUE):
			if each is Array and each.size() == 2 and each.all(ClanPass.number):
				found[int(each[0])] = clampi(int(each[1]), 0, MOST_CAME)
	return found


static func checked_crates(told: Variant) -> Array:
	if told is not Array:
		return []
	return (told as Array).slice(0, MOST).filter(func(each: Variant) -> bool:
		return each is Array and each.size() == 10 and each.all(ClanPass.number) and absf(each[2]) < 20000.0 and absf(each[4]) < 20000.0 and int(each[7]) in range(100) and int(each[8]) in range(100) and int(each[9]) in range(1, 5))


## This game runs the zombies from now on, and this is what the last one said.
func adopt(told: Array, lying: Array, gone: float, by_truck: Array = []) -> void:
	forget()
	var standing: Dictionary = attacks.bases.call()
	for each: Array in checked(told):
		var whose: int = each[0]
		_seen[whose] = each[2]
		if each[1] > Phase.HERE or not standing.has(whose):
			continue
		if by_road(each):
			_take_on_crew(each, standing[whose], by_truck, gone)
			continue
		_begin(whose, each[2])
		rows[whose].merge({"phase": each[1], "size": each[6], "left": each[4], "side": side_of(each) / 8.0 * TAU, "push": push_of(each), "called": called_of(each), "eta": float(each[5]), "slot": hordes.own_again(whose, each[7]), "prize": prize_of(standing[whose]), "rank": proving(each), "rank_n": Tiers.clamp_rank(int(standing[whose].rank))}, true)
		rows[whose]["rest"] = maxi(0, each[4] - attacks.at_walls(whose) - behind(whose))
	# A truck that was left there outlasts its night.
	for each: Array in Crew.checked(by_truck):
		if int(each[2]) in [Crew.Stage.OFF, Crew.Stage.STAYS] and standing.has(int(each[1])) and not crews.any(func(crew: Crew) -> bool: return crew.id == int(each[0])):
			crews.append(Crew.left_behind(self, each, gone))
			_next = maxi(_next, int(each[0]) + 1)
	for each: Array in checked_crates(lying):
		crates.append({"id": int(each[0]), "whose": int(each[1]), "at": Vector3(each[2], each[3], each[4]), "age": float(each[5]) + gone, "open": each[6] != 0, "left": LINGER if each[6] != 0 else LIES - PLANE_AFTER - float(each[5]) - gone, "for": [int(each[7]), int(each[8]), int(each[9])], "rows": rows_for(int(each[7]), int(each[8]), int(each[9]), dice)})
		_next = maxi(_next, int(each[0]) + 1)


func _take_on_crew(each: Array, base: Node3D, by_truck: Array, gone: float) -> void:
	var told := Crew.checked(by_truck).filter(func(row: Array) -> bool: return int(row[1]) == each[0])
	if told.is_empty() or raiders == null or raiders.spare_crew(int(told[-1][19])) == null:
		return
	var crew := begin_crew(each[0], each[2], side_of(each) / 8.0 * TAU, int(told[-1][19]))
	crew.adopt(told[-1], gone)
	_next = maxi(_next, crew.id + 1)
	rows[each[0]].merge({"phase": each[1], "size": each[6], "left": each[4], "side": crew.side, "eta": maxf(0.0, float(each[5]) - gone), "prize": prize_of(base)}, true)


func forget() -> void:
	for crew in crews:
		crew.quit()
	crews.clear()
	rows.clear()
	due.clear()
	_count = 0.0
	crates.clear()
	_said = ""
