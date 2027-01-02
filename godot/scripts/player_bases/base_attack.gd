extends RefCounted
## Infected that come for the players' bases. Whoever runs a world's zombies has one of these: the
## dedicated server, on the relay the one player who runs them, and otherwise the player's own game.
##
## Nothing here goes by a clock. base_draw.gd says who has heard or seen a base and sets out for it.
## They walk there from where they live, and once they are near, each is told what to go for: people
## within its reach, and otherwise the machines, through a gap if there is one near, through a
## section that is already giving way, or else straight through the wall.
## How worn everything is only the owner's game knows, so what they bite is told to it, see
## base_attack_watch.gd. A base whose owner is only elsewhere in the world is left alone. One whose
## owner has left the world is not: with nobody near to see it, what a group does to it is reckoned
## up in one go, see `_ravage`.
##
## The hordes of the night are different: base_siege.gd sends them, they come whether anybody is home
## or not, and nothing but the end of that night makes them leave. While nobody is near they take
## their time over the walls, see `_chew`, so whoever hurries home still finds something to defend.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Ways := preload("res://scripts/poi_holdouts/holdout_ways.gd")
const Draw := preload("res://scripts/player_bases/base_draw.gd")
const Siege := preload("res://scripts/player_bases/base_siege.gd")
const Tactics := preload("res://scripts/player_bases/night_tactics.gd")
const Works := preload("res://scripts/player_bases/base_works.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const Yard := preload("res://scripts/player_bases/base_yard.gd")

const HOME := 45.0  # Metres from the core that count as being at home.
const LEAVE := 65.0
const AWAY_FOR := 15.0  # Seconds without anybody home before they give up.
const NEAR := 120.0  # Metres at which those on their way are noticed.
const APPEAR := 84.0  # And at which they are bodies, and not only on their way.
const AT_IT := 36.0
const LOSES_IT := 30.0  # Seconds without a sound, a light or a person before they wander off.
const SMELLS := 25.0  # Metres at which a person is reason enough to stay.
const TOLD_FOR := 4.0
const MOST_AT_ONCE := 2
const MOST_COMING := 14
const MOST_ROWS := 6  # With those that were sent.
const ROOM := 40  # See holdout_rules.gd.
const THINK := 0.2
const BITES_EVERY := 0.5
const NOTICE := 260.0  # They know where the noise is, in any weather.
const LOSE := 300.0
const PACE := {Zombie.Kind.WALKER: 2.15, Zombie.Kind.RUNNER: 3.55, Zombie.Kind.BRUTE: 1.85}
const GRABS := 11.0  # Metres to a person that it leaves the machines for.
const DETOUR := 15.0  # Metres it walks to a gap before it would rather break through.
const GIVING := 15.0  # Percent worn from which they feel that a section gives way.
const THROUGH := 1.3  # Metres in front of and behind a gap that it lines up on.
const RINGS: Array[float] = [APPEAR, 66.0, 50.0, 38.0, 33.0, 28.0]
const STUCK := 14.0  # Seconds on one spot without a blow.
const SEEN := 170.0  # Metres to the nearest player within which an attack is fought out by bodies.
const FELLED := 3  # Of a group, by each tier of a turret that has power.
const RAVAGE := 90.0  # What each of the others does before it wanders off, in blows meant for a person.
const ABSENT_EVERY := 2.0  # Seconds between two looks at a base that nobody is near.
const CHEWS := 1.1  # Of a blow meant for a person, by each of them in a second, while nobody is near.
const FELL_EVERY := 24.0  # Seconds in which each tier of a turret fells one of those.
const WIRE := Vector2(15.6, 17.3)  # Metres from the core, square, where the wire lies.
const WIRE_EVERY := 0.7
const WIRE_CUTS: Array[float] = [0.35, 0.6]
const WIRE_SLOWS: Array[float] = [0.5, 0.35]
const STRAY_SEEN := 110.0  # Metres to the nearest player before one that gave up is put away.

enum Phase { WARN, LIVE, BREAK, HELD, LEFT }  # On their way, at it, more on their way, over, gone.

var host: Node  # Has _zombies and _packs, and raise_held(spot, kind, pack) and hold_ready(spot).
var zone: Node3D
var draw := Draw.new()
var rows: Dictionary[int, Dictionary] = {}  # Whose base -> {phase, cause, side, near, came, secs, due, held, away, quiet, seen}
var bases := func() -> Dictionary: return {}  # Whose -> player_base_compound.gd that stands.
var owner_spot := func(_whose: int) -> Vector3: return Vector3.INF  # In world metres, if they are up.
var absent := func(_whose: int) -> bool: return false  # Whether its owner has left the world.
var tell_bites := func(_whose: int, _rows: Array) -> void: pass
var wound := func(_zombie: CharacterBody3D, _amount: float) -> void: pass  # Hurts one, for nobody's credit.
var siege := Siege.new()

var _wait := 0.0
var _bite_wait := 0.0
var _said := ""
var _people: Array = []
var _cores: Dictionary[int, Vector3] = {}  # Where each base stood when it was last looked at.
var _strays: Dictionary[int, CharacterBody3D] = {}
var _slept: Dictionary[int, float] = {}  # Bases nobody is near -> how long since they were looked at.


func setup(world: Node, ground: Node3D) -> void:
	host = world
	zone = ground
	siege.attacks = self


## True if there is news for everyone. `spots` are all players, in world metres.
func tick(delta: float, spots: Array) -> bool:
	_people = spots
	var standing: Dictionary = bases.call()
	for whose: int in rows.keys() + draw.heed.keys():
		if not is_instance_valid(standing.get(whose)):
			# It went with its owner.
			_give_up(whose)
	for whose: int in _cores.keys():
		if not is_instance_valid(standing.get(whose)):
			_cores.erase(whose)
	for whose: int in standing:
		var core: Vector3 = standing[whose].core_at()
		if _flat(_cores.get(whose, core), core) > 1.0:
			# Its owner has moved it. Whoever was after it stands before an empty place.
			_give_up(whose)
			standing[whose].bites.clear()
		_cores[whose] = core
	_wait -= delta
	if _wait > 0.0:
		return false
	var step := THINK - _wait
	_wait = THINK
	draw.packs = host._packs
	siege.tick(step, _people)
	_hear(standing)
	for whose: int in standing:
		var since := step
		if absent.call(whose) and not rows.has(whose) and not _anybody(standing[whose], _people, SEEN):
			_slept[whose] = float(_slept.get(whose, randf() * ABSENT_EVERY)) + step
			if _slept[whose] < ABSENT_EVERY:
				continue
			since = _slept[whose]
		_slept.erase(whose)
		_draw_in(whose, standing[whose], since)
		if rows.has(whose):
			_tend(whose, standing[whose], step)
	_tend_strays()
	_bite_wait -= step
	if _bite_wait <= 0.0:
		_bite_wait = BITES_EVERY
		for whose: int in rows:
			_pass_on(whose, standing[whose])
	var now := JSON.stringify(rows.keys().map(func(whose: int) -> Array: return [whose, rows[whose]["phase"], rows[whose]["cause"], left_of(whose), snappedf(rows[whose]["near"], 10.0), rows[whose]["held"].keys()])) if not rows.is_empty() else ""
	if now == _said:
		return false
	_said = now
	return true


## The same base goes by another number, because its owner has come or gone. The attack goes on.
func renamed(from: int, to: int) -> void:
	siege.renamed(from, to)
	for kept: Dictionary in [rows, _cores, _slept, draw.heed, draw._noises]:
		if kept.has(from):
			kept[to] = kept[from]
			kept.erase(from)
	for group in draw.groups:
		if group["whose"] == from:
			group["whose"] = to


func _give_up(whose: int) -> void:
	siege.call_off(whose)
	if rows.has(whose):
		_scatter(rows[whose])
		rows.erase(whose)
	draw.forget(whose)


## Everything loud that happens at somebody's base.
func _hear(standing: Dictionary) -> void:
	if standing.is_empty():
		return
	var time := WorldStimuli.now()
	for what: WorldStimuli.Stimulus in WorldStimuli.listed_sounds():
		if what.until <= time or not Draw.HEARD.has(what.kind):
			continue
		var spot := zone.to_local(what.position)
		for whose: int in standing:
			if _flat(spot, standing[whose].core_at()) < HOME:
				draw.noise(whose, Draw.HEARD[what.kind], what.radius)
	for whose: int in rows:
		var base: Node3D = standing[whose]
		if base.powered() and base.works("turret"):
			var reach := Catalog.tier_stat("turret", "range", base.tier_of("turret"))
			if rows[whose]["held"].values().any(func(body: Variant) -> bool: return is_instance_valid(body) and _flat(zone.to_local(body.global_position), base.core_at()) < reach):
				draw.noise(whose, Draw.Cause.SHOTS, Draw.TURRET)


func home(whose: int, base: Node3D, reach := HOME) -> bool:
	if absent.call(whose) or siege.on(whose):
		return true
	var spot: Vector3 = owner_spot.call(whose)
	return spot.is_finite() and _anybody(base, [spot], reach)


## Who has had enough of the noise sets out, and those on their way come nearer.
func _draw_in(whose: int, base: Node3D, step: float) -> void:
	var row: Dictionary = rows.get(whose, {})
	var over: bool = not row.is_empty() and row["phase"] >= Phase.HELD
	var open: bool = base.worth() > 0 and not siege.on(whose) and not over and (rows.has(whose) or rows.size() < MOST_AT_ONCE) and home(whose, base)
	var room := MOST_COMING - draw.coming(whose) - left_of(whose)
	for going in draw.listen(whose, base, step, open, room):
		_set_out(whose, base, going)
	var here := home(whose, base, LEAVE)
	draw.walk(whose, base, step, here)
	for group: Dictionary in draw.groups.duplicate():
		if group["whose"] != whose or group["gap"] > NEAR or over or not here:
			continue
		if group["cause"] == Draw.Cause.SIEGE and not _anybody(base, _people, SEEN):
			if group["gap"] <= AT_IT:
				_chew(whose, base, group, step)
			continue
		if not rows.has(whose) and absent.call(whose) and not _anybody(base, _people, SEEN):
			if group["gap"] <= AT_IT:
				_ravage(whose, base, group)
			continue
		if not rows.has(whose):
			if rows.size() >= MOST_AT_ONCE and group["cause"] != Draw.Cause.SIEGE:
				continue
			rows[whose] = _row(group["cause"], group["side"], group["gap"])
			base.bites.clear()
		elif group["cause"] == Draw.Cause.SIEGE:
			rows[whose]["cause"] = Draw.Cause.SIEGE
		if group["gap"] <= APPEAR:
			var who: Array = group.get("who", [])
			for n in group["n"]:
				rows[whose]["due"].append([who[n][0], group["side"], who[n][1]] if n < who.size() else [Draw.any_kind(), group["side"], Variants.PLAIN])
			rows[whose]["came"] += group["n"]
			draw.groups.erase(group)


## Nobody is near to see it. The guns take their share, and the rest beat at the wall on the side
## they came from until it gives, and then at the machines, the one that they heard first.
func _ravage(whose: int, base: Node3D, group: Dictionary) -> void:
	var down := 0
	for bay: int in base.live_turrets():
		down += FELLED * int(base.bay_of(bay)["tier"])
	if base.powered():
		for row: Dictionary in base.yard:
			if String(row.get("kind", "")) == "turret" and int(row.get("worn", 0)) < 100:
				down += FELLED
	var many := maxi(0, int(group["n"]) - down)
	var left: float = many * RAVAGE
	_beat(whose, base, _on_the_way(base, group["side"]), left)
	group["took"] = minf(group["took"], many)
	draw.send_home(group)


## What they come to one after the other: a section on the side they are on, and then the machines.
func _on_the_way(base: Node3D, from: float) -> Array[String]:
	var order: Array[String] = []
	if base.walls_tier > 0 and base.gaps().is_empty():
		var side := Vector3(cos(from), 0.0, sin(from))
		var nearest: int = range(Catalog.SECTIONS).reduce(func(a: int, b: int) -> int:
			return a if Catalog.section_offset(a).rotated(Vector3.UP, base._yaw).dot(side) >= Catalog.section_offset(b).rotated(Vector3.UP, base._yaw).dot(side) else b)
		order.append("w%d" % nearest)
	if base.has_method("yard_bars"):
		for bar: Array in base.yard_bars():
			order.append(String(bar[2]))
	for kind: String in ["generator", "turret", "vault", "garage", "gunsmith", "armory", "home", "bunkhouse", "tower", "greenhouse", "water", "garden"]:
		for bay in Catalog.BAYS:
			if String(base.bay_of(bay).get("kind", "")) == kind and base.stage_of("b%d" % bay) < 2:
				order.append("b%d" % bay)
	return order


## So many blows, on one thing until it breaks and then on the next.
func _beat(whose: int, base: Node3D, order: Array[String], left: float) -> void:
	var told: Array = []
	for part in order:
		var whole: float = base.part_hp(part) * (1.0 - float(base.wear.get(part, 0.0)) / 100.0) / Catalog.BITE
		var spent := minf(left, whole + 0.5)
		if spent > 0.0:
			told.append([part, spent])
		left -= spent
		if left <= 0.0:
			break
	if not told.is_empty():
		tell_bites.call(whose, told)


## Those of a night's horde at a base that nobody is near. They get through it bit by bit, and what
## guns still have power thin them out.
func _chew(whose: int, base: Node3D, group: Dictionary, step: float) -> void:
	var guns := 0
	for bay: int in base.live_turrets():
		guns += int(base.bay_of(bay)["tier"])
	if base.powered():
		for row: Dictionary in base.yard:
			if String(row.get("kind", "")) == "turret" and int(row.get("worn", 0)) < 100:
				guns += 1
	group["felled"] = float(group.get("felled", 0.0)) + guns * step / FELL_EVERY
	while group["felled"] >= 1.0 and group["n"] > 0:
		group["felled"] -= 1.0
		group["n"] -= 1
	group["took"] = minf(group["took"], group["n"])
	if group["n"] <= 0:
		draw.groups.erase(group)
		return
	group["blows"] = float(group.get("blows", 0.0)) + group["n"] * CHEWS * step
	group["beats"] = float(group.get("beats", 0.0)) + step
	if group["beats"] >= ABSENT_EVERY:
		_beat(whose, base, _on_the_way(base, group["side"]), group["blows"])
		group["beats"] = 0.0
		group["blows"] = 0.0


static func _row(cause: int, side: float, near: float) -> Dictionary:
	return {"phase": Phase.WARN, "cause": cause, "side": side, "near": near, "came": 0, "secs": 0.0, "due": [], "held": {}, "away": 0.0, "quiet": 0.0, "seen": {}, "press": {}}


## Those who are up walk there on their own feet. A pack that nobody is near goes as a group.
func _set_out(whose: int, base: Node3D, going: Dictionary) -> void:
	var pack: Dictionary = host._packs[going["pack"]]
	if not pack["awake"]:
		var here := _people.filter(func(spot: Vector3) -> bool: return _flat(spot, base.core_at()) < LEAVE).size()
		draw.set_out(whose, base, going, mini(roundi(going["n"] * (1.0 + 0.25 * maxi(here - 1, 0))), MOST_COMING))
		return
	for id: int in host._zombies:
		var zombie: CharacterBody3D = host._zombies[id]
		if going["n"] <= 0:
			return
		if int(zombie.get_meta("pack")) != going["pack"] or zombie.dead or zombie.asleep or zombie.siege != null or zombie.awareness() == 2 and going["cause"] != Draw.Cause.SIEGE:
			continue
		var off := zone.to_local(zombie.global_position) - (base.core_at() as Vector3)
		if not rows.has(whose):
			rows[whose] = _row(going["cause"], atan2(off.z, off.x), Vector2(off.x, off.z).length())
			base.bites.clear()
		rows[whose]["held"][id] = zombie
		rows[whose]["came"] += 1
		going["n"] -= 1
		_brief(base, zombie)


## The bases that a horde may come upon now, and how many more can go for each.
func open_bases() -> Array:
	var found: Array = []
	var standing: Dictionary = bases.call()
	for whose: int in standing:
		var base: Node3D = standing[whose]
		var given := draw.signals(whose, base)
		if given.is_empty() or base.worth() <= 0 or not home(whose, base) or rows.has(whose) and rows[whose]["phase"] >= Phase.HELD or not rows.has(whose) and rows.size() >= MOST_AT_ONCE:
			continue
		var loudest: int = given.keys().reduce(func(a: int, b: int) -> int: return a if given[a] >= given[b] else b)
		found.append({"whose": whose, "at": base.core_at(), "reach": given[loudest], "why": loudest, "room": MOST_COMING - draw.coming(whose) - left_of(whose)})
	return found


## So many of a horde leave it for this base. Returns how many did.
func join(whose: int, index: int, many: int, cause: int) -> int:
	var base: Node3D = bases.call().get(whose)
	if not is_instance_valid(base):
		return 0
	var horde: Dictionary = host._packs[index]
	# From now on they belong to whoever lives nearest, where those who give up will stay.
	var home_pack := _pack_near(base.core_at())
	if horde["awake"]:
		var before: Array = rows[whose]["held"].keys() if rows.has(whose) else []
		_set_out(whose, base, {"pack": index, "cause": cause, "n": many})
		var went: Array = rows[whose]["held"].keys().filter(func(id: int) -> bool: return id not in before) if rows.has(whose) else []
		for id: int in went:
			host._zombies[id].set_meta("pack", home_pack)
			if host._zombies[id].wits:
				host._zombies[id].wits.march_to = Vector3.INF
		horde["left"] -= went.size()
		if cause == Draw.Cause.SIEGE and siege.on(whose):
			# If only a few of them were up by then, others come right behind them.
			var more := maxi(0, Tactics.next_push(went.size() + int(horde["due"]), many) - went.size())
			siege.hold_back(whose, int(horde["due"]) - more)
			horde["due"] = 0
			if more > 0:
				var way: Vector3 = horde["at"] - base.core_at()
				draw.packs = host._packs
				send(whose, base, atan2(way.z, way.x), Tactics.crowd(more, base.nights_held, 0, false, siege.dice, siege.raid_rank(whose)), Vector2(way.x, way.z).length())
		host._packs[home_pack]["left"] += went.size()
		return went.size()
	var off: Vector3 = horde["at"] - base.core_at()
	draw.packs = host._packs
	if cause == Draw.Cause.SIEGE and siege.on(whose):
		# The first of them, and the others hang back.
		var first := Tactics.next_push(horde["count"], many)
		siege.hold_back(whose, int(horde["count"]) - first)
		send(whose, base, atan2(off.z, off.x), Tactics.crowd(first, base.nights_held, 0, false, siege.dice, siege.raid_rank(whose)), Vector2(off.x, off.z).length())
		return horde["count"]
	draw.groups.append({"whose": whose, "pack": home_pack, "cause": cause, "n": many, "took": many, "gap": Vector2(off.x, off.z).length(), "side": atan2(off.z, off.x), "lost": 0.0})
	return many


func left_of(whose: int) -> int:
	return left_in(rows[whose]) if rows.has(whose) else 0


static func left_in(row: Dictionary) -> int:
	return row["due"].size() + row["held"].size()


func owns(id: int) -> bool:
	return rows.values().any(func(row: Dictionary) -> bool: return row["held"].has(id))


# For base_siege.gd

## How many of the night's horde are at this base by now, or nearly.
func at_walls(whose: int) -> int:
	return draw.coming(whose) + (left_of(whose) if rows.has(whose) and rows[whose]["phase"] < Phase.HELD else 0)


## What hordes.gd has to know of a base that it was sent for.
func besieged(whose: int) -> Dictionary:
	var base: Node3D = bases.call().get(whose)
	if not siege.on(whose) or not is_instance_valid(base):
		return {}
	var busy: bool = rows.has(whose) and rows[whose]["phase"] >= Phase.HELD
	return {"at": base.core_at(), "why": Draw.Cause.SIEGE, "room": 0 if busy else MOST_COMING - at_walls(whose)}


## Whether anybody is near enough to see what goes on there.
func watched(base: Node3D) -> bool:
	return _anybody(base, _people, SEEN)


## More of the night's horde come from this side. `who` they are is [kind, variant] of each.
func send(whose: int, base: Node3D, side: float, who: Array, gap := APPEAR + Tactics.WALK_ROUND) -> void:
	draw.groups.append({"whose": whose, "pack": _pack_near(base.core_at()), "cause": Draw.Cause.SIEGE, "n": who.size(), "took": who.size(), "gap": gap, "side": side, "lost": 0.0, "who": who})


## The night is over. Whoever is left wanders off.
func stand_down(whose: int, won: bool) -> void:
	if rows.has(whose) and rows[whose]["phase"] < Phase.HELD:
		_pass_on(whose, bases.call()[whose])
		_scatter(rows[whose])
		_finish(rows[whose], Phase.HELD if won else Phase.LEFT)
	for group: Dictionary in draw.groups.duplicate():
		if group["whose"] == whose:
			draw.send_home(group)


## Whether something of somebody's stands at a place in world metres.
func host_built(spot: Vector3) -> bool:
	return bases.call().values().any(func(any: Node3D) -> bool: return any.at_home(spot))


## Nobody of theirs is left to see it, so they are only a number again.
func _withdraw(whose: int, base: Node3D) -> void:
	var row := rows[whose]
	var many := left_in(row)
	_pass_on(whose, base)
	for id: int in row["held"].keys():
		var zombie: Variant = row["held"][id]
		if is_instance_valid(zombie):
			var pack: Dictionary = host._packs[int(zombie.get_meta("pack"))]
			pack["left"] = maxi(0, int(pack["left"]) - 1)
			host._zombies.erase(id)
			zombie.remove_from_group("zombies")
			zombie.queue_free()
	draw.groups.append({"whose": whose, "pack": _pack_near(base.core_at()), "cause": Draw.Cause.SIEGE, "n": many, "took": many, "gap": minf(row["near"], AT_IT), "side": row["side"], "lost": 0.0})
	rows.erase(whose)


## Coils of wire round the wall hold them up and cut them.
func _wire(base: Node3D, zombie: CharacterBody3D, step: float) -> void:
	var tier: int = base.tier_of("wire")
	var pace: float = zombie.chase_speed
	if tier <= 0:
		return
	var off: Vector3 = (zone.to_local(zombie.global_position) - (base.core_at() as Vector3)).rotated(Vector3.UP, -base._yaw)
	var out := maxf(absf(off.x), absf(off.z))
	var gate_off := off.rotated(Vector3.UP, -base.gate_side * PI * 0.5)
	if out < WIRE.x or out > WIRE.y or gate_off.z > 0.0 and absf(gate_off.x) < Catalog.WIRE_GAP:
		return
	zombie.chase_speed = pace * WIRE_SLOWS[tier - 1]
	var wait := float(zombie.get_meta(&"wire", 0.0)) - step
	if wait <= 0.0:
		wait = WIRE_EVERY
		wound.call(zombie, WIRE_CUTS[tier - 1])
	zombie.set_meta(&"wire", wait)


## Spike strips, barbed wire and propane tanks that the owner put down. Layout decides who walks into them.
func _yard_traps(base: Node3D, zombie: CharacterBody3D, step: float) -> void:
	if base.yard.is_empty():
		return
	var off: Vector3 = (zone.to_local(zombie.global_position) - (base.core_at() as Vector3)).rotated(Vector3.UP, -base._yaw)
	for i in base.yard.size():
		var row: Dictionary = base.yard[i]
		var kind := String(row.get("kind", ""))
		if kind not in Yard.TRAPS or int(row.get("worn", 0)) >= 100:
			continue
		var slot: Array = Yard.slot_at(int(row["slot"]))
		if off.distance_to(slot[0]) > (1.5 if kind != "propane" else 1.8):
			continue
		if kind == "propane":
			zombie.set_meta(&"propane", float(zombie.get_meta(&"propane", 0.0)) + step)
			if float(zombie.get_meta(&"propane", 0.0)) > 1.4:
				wound.call(zombie, 4.5)
				base.take_bite(Yard.part_of(i), 80.0)
				zombie.set_meta(&"propane", 0.0)
			continue
		zombie.chase_speed *= 0.45 if kind == "wire" else 0.55
		var wait := float(zombie.get_meta(&"trap", 0.0)) - step
		if wait <= 0.0:
			wait = 0.7
			wound.call(zombie, 0.45 if kind == "spikes" else 0.35)
			base.take_bite(Yard.part_of(i), 2.0)
		zombie.set_meta(&"trap", wait)


## Whoever goes through the fire in the trench burns, and for a while after.
func _sear(whose: int, base: Node3D, zombie: CharacterBody3D, step: float) -> void:
	var side: int = base.burning_side() if not absent.call(whose) else -1
	if side >= 0 and Works.in_ditch((zone.to_local(zombie.global_position) - (base.core_at() as Vector3)).rotated(Vector3.UP, -base._yaw), side, base.gate_side):
		zombie.set_meta(&"sears", Works.AFTER)
	var left := float(zombie.get_meta(&"sears", 0.0))
	if left <= 0.0:
		return
	zombie.set_meta(&"sears", left - step)
	# A beat of its own: they burn no faster for standing in it.
	var wait := float(zombie.get_meta(&"sear_wait", 0.0)) - step
	if wait <= 0.0:
		wait = Works.SEAR_EVERY
		wound.call(zombie, Works.SEARS)
	zombie.set_meta(&"sear_wait", wait)


## For everyone: [whose, phase, what drew them, which way they come from in eighths of a turn from the
## east, how many are left, how near they are or in the end how many came, who they are].
func pack() -> Array:
	var told: Array = []
	for whose: int in rows:
		var row := rows[whose]
		told.append([whose, row["phase"], row["cause"], posmod(roundi(float(row["side"]) / TAU * 8.0), 8), left_of(whose), roundi(row["near"]) if row["phase"] < Phase.HELD else int(row["came"]), row["held"].keys()])
	return told


## The world has a new keeper: carry on from what the last one said, also of those still `walking`.
func adopt(told: Array, walking: Variant = []) -> void:
	forget()
	var standing: Dictionary = bases.call()
	for each: Array in checked(told):
		if each[1] >= Phase.HELD or not standing.has(each[0]):
			continue
		var row := _row(each[2], each[3] / 8.0 * TAU, each[5])
		row["phase"] = each[1]
		for id: int in each[6]:
			if host._zombies.has(id):
				row["held"][id] = host._zombies[id]
				_brief(standing[each[0]], host._zombies[id])
		for n in each[4] - row["held"].size():
			row["due"].append([Zombie.Kind.WALKER, row["side"], Variants.PLAIN])
		row["came"] = left_in(row)
		rows[each[0]] = row
	draw.packs = host._packs
	draw.adopt(walking, standing)


func forget() -> void:
	for row: Dictionary in rows.values():
		for zombie: Variant in row["held"].values():
			_let_go(zombie)
	rows.clear()
	_strays.clear()
	draw = Draw.new()
	siege.forget()
	_said = ""


static func checked(told: Variant) -> Array:
	var clean: Array = []
	if told is not Array:
		return clean
	for each: Variant in (told as Array).slice(0, MOST_ROWS):
		if each is not Array or (each as Array).size() != 7 or not (each as Array).slice(0, 6).all(ClanPass.number) or each[6] is not Array:
			continue
		if int(each[1]) < 0 or int(each[1]) > Phase.LEFT:
			continue
		var ids: Array = (each[6] as Array).slice(0, MOST_COMING).filter(ClanPass.number).map(func(id: Variant) -> int: return int(id))
		clean.append([int(each[0]), int(each[1]), clampi(int(each[2]), 0, Draw.Cause.size() - 1), clampi(int(each[3]), 0, 7), clampi(int(each[4]), 0, MOST_COMING), clampi(int(each[5]), 0, 999), ids])
	return clean


## What an attacker is after now. `people` are the bodies that may be hunted.
func aim(zombie: CharacterBody3D, people: Array[Node3D]) -> Node3D:
	var base: Node3D = zombie.siege
	if not is_instance_valid(base):
		zombie.way_by = Vector3.INF
		return null
	var spot := zone.to_local(zombie.global_position)
	var inside: bool = base.walls_in(spot)
	var gaps: Array = base.gaps()
	var best: Node3D = null
	var least := INF
	var last: Node3D = null  # Whom it goes for once there is nothing left to break.
	var far := INF
	for body in people:
		var at := zone.to_local(body.global_position)
		var gap := spot.distance_to(at)
		if _flat(at, base.core_at()) > LEAVE:
			continue
		if gap < far:
			far = gap
			last = body
		if gap < GRABS and gap < least and (base.walls_tier <= 0 or base.walls_in(at) == inside):
			least = gap
			best = body
	if best == null:
		var hums: bool = base.powered()
		for mark: Node3D in base.marks():
			var gap := _flat(spot, mark.position) * (0.7 if zombie.player == mark else 1.0)
			if hums and String(base.bay_of(int(mark.key)).get("kind", "")) == "generator":
				gap *= Tactics.HUM_PULL
			if gap < least:
				least = gap
				best = mark
	if best == null:
		best = last
	zombie.way_by = Vector3.INF
	zombie.holds = false
	if zombie.variant == Variants.HOWLER and not zombie.crawling and not inside and least > Tactics.TURNS_ON and not zombie.get_meta(&"alone", false):
		return _stand_off(base, zombie, spot, last if last else best)
	if best and base.walls_tier > 0 and base.walls_in(zone.to_local(best.global_position)) != inside:
		zombie.way_by = _way_through(spot, inside, gaps)
		if not zombie.way_by.is_finite() and zombie.kind == Zombie.Kind.BRUTE and not inside:
			zombie.way_by = _at_gate(base)
		if not zombie.way_by.is_finite():
			zombie.way_by = _weak_spot(base, spot, inside)
	var goal: Vector3 = zone.to_local(zombie.way_by) if zombie.way_by.is_finite() else (zone.to_local(best.global_position) if best else spot)
	var around := _yard_way(base, spot, goal)
	if around.is_finite():
		zombie.way_by = around
	elif least > GRABS:
		var clear := _trap_way(base, spot, goal)
		if clear.is_finite():
			zombie.way_by = clear
	return best


## One that screams keeps its distance, in plain sight, and looks at whoever it screams about.
func _stand_off(base: Node3D, zombie: CharacterBody3D, spot: Vector3, about: Node3D) -> Node3D:
	var core: Vector3 = base.core_at()
	var way := (spot - core).slide(Vector3.UP).normalized()
	var post := core + way * Tactics.STANDS_OFF
	if _flat(spot, post) < Tactics.POST_NEAR:
		zombie.holds = true
		if zombie._howl_wait <= 0.0 and zombie._howl_left <= 0.0:
			zombie._howl_due = true
	else:
		post.y = Places.height_at(post.x, post.z)
		zombie.way_by = zone.to_global(post)
	return about


## The heavy ones go at the gate. Just behind it, so that they beat at it on their way.
func _at_gate(base: Node3D) -> Vector3:
	var at: Vector3 = base.part_spot("w%d" % base.gate_at()) - Catalog.section_out(base.gate_at()).rotated(Vector3.UP, base._yaw) * THROUGH
	at.y = Places.height_at(at.x, at.z)
	return zone.to_global(at)


## What a scream does: those who hear it go at it harder for a while, and a few more come.
func _rally(whose: int, row: Dictionary, step: float) -> void:
	row["rage"] = maxf(0.0, float(row.get("rage", 0.0)) - step)
	# With nobody left to drive on they come themselves, or the night would never end.
	var alone: bool = row["due"].is_empty() and draw.coming(whose) + siege.behind(whose) == 0 and row["held"].values().all(func(each: CharacterBody3D) -> bool: return each.variant == Variants.HOWLER)
	for zombie: CharacterBody3D in row["held"].values():
		if zombie.variant != Variants.HOWLER:
			continue
		zombie.set_meta(&"alone", alone)
		var screams: bool = zombie._howl_left > 0.0 and zombie._howl_heard
		if screams and not zombie.get_meta(&"rallied", false):
			row["rage"] = Tactics.RAGE
			siege.called(whose)
		zombie.set_meta(&"rallied", screams)
	for zombie: CharacterBody3D in row["held"].values():
		zombie.chase_speed = float(Variants.PACE.get(zombie.variant, PACE.get(zombie.kind, 2.15))) * (Tactics.RAGE_PACE if row["rage"] > 0.0 and zombie.kind < Zombie.Kind.BRUTE else 1.0)


## Where enough of them lean on a section that still stands, one after the other goes over it.
func _scale(base: Node3D, row: Dictionary, step: float) -> void:
	var press: Dictionary = row["press"]
	if base.walls_tier <= 0:
		press.clear()
		return
	var at: Dictionary[int, Array] = {}
	for zombie: CharacterBody3D in row["held"].values():
		if zombie.breaking <= 0.0 and not zombie.climbing():
			continue
		var off: Vector3 = (zone.to_local(zombie.global_position) - (base.core_at() as Vector3)).rotated(Vector3.UP, -base._yaw)
		var out := maxf(absf(off.x), absf(off.z)) - Catalog.COMPOUND
		if zombie.climbing() or out > 0.0 and out < Tactics.GRIPS:
			at.get_or_add(Tactics.section_at(off), []).append(zombie)
	for section: int in press.keys():
		if not at.has(section):
			press.erase(section)
	for section in at:
		var part := "w%d" % section
		var there: Array = at[section]
		if there.size() < Tactics.CROWD[clampi(base.walls_tier, 1, Tactics.CROWD.size()) - 1] or base.stage_of(part) == 2 or not Tactics.can_land(base, section) or there.any(func(one: CharacterBody3D) -> bool: return one.climbing()):
			continue
		press[section] = float(press.get(section, 0.0)) + step
		if press[section] < Tactics.PRESS:
			continue
		var able := there.filter(Tactics.climbs)
		if able.is_empty():
			continue
		able.sort_custom(func(a: CharacterBody3D, b: CharacterBody3D) -> bool: return a.kind > b.kind)
		press[section] = 0.0
		_send_over(base, able[0], section)


func _send_over(base: Node3D, zombie: CharacterBody3D, section: int) -> void:
	if base.walls_tier > 2:
		# Before it has a hold, because a hit takes one off the wall.
		wound.call(zombie, Tactics.SPIKES)
		if zombie.dead or zombie.crawling:
			return
	var out := Catalog.section_out(section).rotated(Vector3.UP, base._yaw)
	var from := zone.to_local(zombie.global_position)
	var wall: Vector3 = base.part_spot("w%d" % section)
	var to := from - out * ((from - wall).dot(out) + Tactics.LANDS)
	var planks: float = base.deck_top(section)
	to.y = (planks if is_finite(planks) else Places.height_at(to.x, to.z)) + 0.05
	zombie.climb(zone.to_global(to), base.wall_top(section) - from.y)


## The section that gives way the most, if it is worth going there: just behind it, so that they
## beat at it on their way. INF if the wall is sound.
func _weak_spot(base: Node3D, spot: Vector3, inside: bool) -> Vector3:
	var best := Vector3.INF
	var most := 0.0
	for i in Catalog.SECTIONS:
		var worn := float(base.wear.get("w%d" % i, 0.0))
		if worn < GIVING:
			continue
		var at: Vector3 = base.part_spot("w%d" % i)
		var pull := DETOUR * (0.5 + worn / 100.0) - _flat(spot, at)
		if pull > most:
			most = pull
			best = at + Catalog.section_out(i).rotated(Vector3.UP, base._yaw) * (THROUGH if inside else -THROUGH)
	if not best.is_finite():
		return best
	best.y = Places.height_at(best.x, best.z)
	return zone.to_global(best)


## The next step on the way through the nearest gap, in the scene's metres, or Vector3.INF if there
## is none worth the walk.
func _way_through(spot: Vector3, inside: bool, gaps: Array) -> Vector3:
	var best: Array = []
	var least := DETOUR
	for gap: Array in gaps:
		if _flat(spot, gap[0]) < least:
			least = _flat(spot, gap[0])
			best = gap
	if best.is_empty():
		return Vector3.INF
	var out: Vector3 = best[1]
	var off := spot - (best[0] as Vector3)
	var near := out * (-THROUGH if inside else THROUGH)
	# Straight at it, once it stands in front of it.
	var lined_up := absf(off.dot(out.cross(Vector3.UP))) < 1.1
	var to: Vector3 = best[0] + (-near if lined_up else near)
	to.y = Places.height_at(to.x, to.z)
	return zone.to_global(to)


## A standing yard panel in the way: walk to the nearer end of it, or beat at it if it is close.
func _yard_way(base: Node3D, spot: Vector3, goal: Vector3) -> Vector3:
	if not base.has_method("yard_bars"):
		return Vector3.INF
	var walk := goal - spot
	walk.y = 0.0
	if walk.length() < 0.4:
		return Vector3.INF
	var along := walk.normalized()
	for bar: Array in base.yard_bars():
		var at: Vector3 = bar[0]
		var face := Vector3(sin(float(bar[1])), 0.0, cos(float(bar[1])))
		var side := face.cross(Vector3.UP)
		var off := at - spot
		off.y = 0.0
		var hit := off.dot(along)
		if hit < 0.4 or hit > walk.length() + 0.6:
			continue
		if absf(off.dot(side)) > 1.9:
			continue
		if _flat(spot, at) < 1.6:
			var stand := at - along * 1.1
			stand.y = Places.height_at(stand.x, stand.z)
			return zone.to_global(stand)
		var left: Vector3 = at + side * 2.3
		var right: Vector3 = at - side * 2.3
		var pick: Vector3 = left if _flat(spot, left) + _flat(left, goal) <= _flat(spot, right) + _flat(right, goal) else right
		pick.y = Places.height_at(pick.x, pick.z)
		return zone.to_global(pick)
	return Vector3.INF


## Spikes, wire and propane on the way: step round them unless somebody is already close.
func _trap_way(base: Node3D, spot: Vector3, goal: Vector3) -> Vector3:
	if base.yard.is_empty():
		return Vector3.INF
	var walk := goal - spot
	walk.y = 0.0
	if walk.length() < 0.6:
		return Vector3.INF
	var along := walk.normalized()
	var side := along.cross(Vector3.UP)
	for i in base.yard.size():
		var row: Dictionary = base.yard[i]
		var kind := String(row.get("kind", ""))
		if kind not in Yard.TRAPS or int(row.get("worn", 0)) >= 100:
			continue
		var trap: Vector3 = (base.core_at() as Vector3) + (Yard.slot_at(int(row["slot"]))[0] as Vector3).rotated(Vector3.UP, base._yaw)
		var to := trap - spot
		to.y = 0.0
		var hit := to.dot(along)
		if hit < 0.4 or hit > walk.length() + 0.4:
			continue
		if absf(to.dot(side)) > 1.35:
			continue
		var left: Vector3 = trap + side * 2.1
		var right: Vector3 = trap - side * 2.1
		var pick: Vector3 = left if _flat(spot, left) + _flat(left, goal) <= _flat(spot, right) + _flat(right, goal) else right
		pick.y = Places.height_at(pick.x, pick.z)
		return zone.to_global(pick)
	return Vector3.INF


func _tend(whose: int, base: Node3D, step: float) -> void:
	var row := rows[whose]
	row["secs"] = maxf(0.0, row["secs"] - step)
	if row["phase"] >= Phase.HELD:
		if row["secs"] <= 0.0:
			rows.erase(whose)
		return
	for id: int in row["held"].keys():
		if not host._zombies.has(id) or not is_instance_valid(host._zombies[id]) or host._zombies[id].dead:
			row["held"].erase(id)
	var sent := siege.on(whose)
	row["away"] = 0.0 if _anybody(base, _people, SEEN if sent else LEAVE) else row["away"] + step
	if sent and row["away"] > AWAY_FOR and left_in(row) > 0:
		_withdraw(whose, base)
		return
	row["quiet"] = 0.0 if not draw.quiet(whose, base) or _smells(base, row) else row["quiet"] + step
	if not sent and (row["away"] > AWAY_FOR or row["quiet"] > LOSES_IT):
		_pass_on(whose, base)
		_scatter(row)
		for group: Dictionary in draw.groups.duplicate():
			if group["whose"] == whose:
				draw.send_home(group)
		_finish(row, Phase.LEFT)
		return
	if not row["due"].is_empty() and host._zombies.size() < ROOM:
		# One at a time, so that nobody sees a slow frame.
		var spot := _way_in(base, row, row["due"][0][1])
		if spot.is_finite():
			var next: Array = row["due"].pop_front()
			_raise(base, row, spot, next[0], next[2])
	_free_stuck(base, row, step)
	_rally(whose, row, step)
	for zombie: CharacterBody3D in row["held"].values():
		_wire(base, zombie, step)
		_sear(whose, base, zombie, step)
		_yard_traps(base, zombie, step)
	_scale(base, row, step)
	var near := INF
	for zombie: CharacterBody3D in row["held"].values():
		var off := zone.to_local(zombie.global_position) - (base.core_at() as Vector3)
		if Vector2(off.x, off.z).length() < near:
			near = Vector2(off.x, off.z).length()
			if row["phase"] == Phase.WARN:
				row["side"] = atan2(off.z, off.x)
	for group in draw.groups:
		if group["whose"] == whose:
			near = minf(near, group["gap"])
	row["near"] = near if is_finite(near) else row["near"]
	if row["held"].values().any(func(body: Node3D) -> bool: return _flat(zone.to_local(body.global_position), base.core_at()) < AT_IT):
		row["phase"] = Phase.LIVE
	elif left_in(row) == 0:
		if draw.coming(whose) > 0 or siege.behind(whose) > 0:
			row["phase"] = Phase.BREAK if row["came"] > 0 else Phase.WARN
		elif row["came"] > 0:
			_pass_on(whose, base)
			_finish(row, Phase.HELD)
		else:
			_finish(row, Phase.LEFT)


## Whether one of them has a person near enough to stay for.
func _smells(base: Node3D, row: Dictionary) -> bool:
	return row["held"].values().any(func(body: Node3D) -> bool:
		var at := zone.to_local(body.global_position)
		return _people.any(func(spot: Vector3) -> bool: return at.distance_to(spot) < SMELLS and base.walls_in(at) == base.walls_in(spot)))


func _finish(row: Dictionary, how: Phase) -> void:
	row["phase"] = how
	row["secs"] = TOLD_FOR


func _raise(base: Node3D, row: Dictionary, spot: Vector3, kind: int, variant := Variants.PLAIN) -> void:
	var pack := _pack_near(spot)
	var zombie: CharacterBody3D = host.raise_held(spot, kind, pack, Variants.first_state(variant))
	host._packs[pack]["left"] += 1
	row["held"][zombie.arena_id] = zombie
	_brief(base, zombie)


func _pack_near(spot: Vector3) -> int:
	var pack := 0
	for k in mini(Places.pack_count(), host._packs.size()):
		if _flat(host._packs[k]["at"], spot) < _flat(host._packs[pack]["at"], spot):
			pack = k
	return pack


func _brief(base: Node3D, zombie: CharacterBody3D) -> void:
	zombie.siege = base
	zombie.chase_speed = float(Variants.PACE.get(zombie.variant, PACE.get(zombie.kind, 2.15)))
	zombie.notice_range = NOTICE
	zombie.lose_range = LOSE
	zombie.home = zone.to_global(base.core_at())
	zombie.home_range = 33.0


## Open ground on the side they come from, as far out as there is any, with a clear way to the wall
## if there is such a place. INF while there is no ground there yet.
func _way_in(base: Node3D, row: Dictionary, from: float, furthest := APPEAR) -> Vector3:
	var core: Vector3 = base.core_at()
	var others: Array = row["held"].values().filter(func(body: Variant) -> bool: return is_instance_valid(body)).map(func(body: Node3D) -> Vector3: return zone.to_local(body.global_position))
	var side := from + randf_range(-0.12, 0.12)
	for ring in RINGS:
		if ring > furthest:
			continue
		var second := Vector3.INF
		var clear_of := 30.0 if ring > 45.0 else 9.0
		for n in 9:
			var way := Vector2.from_angle(side + TAU / 24.0 * ceilf(n * 0.5) * (1.0 if n % 2 else -1.0)) * ring
			var spot := core + Vector3(way.x, 0.0, way.y)
			if not host.hold_ready(spot):
				continue
			if others.any(func(other: Vector3) -> bool: return _flat(other, spot) < Ways.APART) or _people.any(func(other: Vector3) -> bool: return _flat(other, spot) < clear_of):
				continue
			spot = Ways._ground(spot, zone)
			if not spot.is_finite() or bases.call().values().any(func(any: Node3D) -> bool: return any.walls_in(spot)):
				continue
			if Ways._lane(spot, base.just_outside(spot, 1.4), 0.4, zone):
				return spot
			second = spot if second == Vector3.INF else second
		if second.is_finite():
			return second
	return Vector3.INF


## One that has stood in one place for a while and hit nothing comes in again from elsewhere, so
## that an attack can always be fought to its end.
func _free_stuck(base: Node3D, row: Dictionary, step: float) -> void:
	for id: int in row["held"]:
		var zombie: CharacterBody3D = row["held"][id]
		var was: Array = row["seen"].get(id, [zombie.global_position, 0.0])
		if zombie.global_position.distance_to(was[0]) > 1.2 or zombie.breaking > 0.0 or zombie._swing_in >= 0.0 or zombie.holds or zombie.climbing():
			was = [zombie.global_position, 0.0]
		was[1] += step
		row["seen"][id] = was
		if was[1] > STUCK:
			row["seen"].erase(id)
			var off := zone.to_local(zombie.global_position) - (base.core_at() as Vector3)
			var spot := _way_in(base, row, atan2(off.z, off.x) + randf_range(-0.8, 0.8), maxf(RINGS[-1], Vector2(off.x, off.z).length() * 0.85))
			if not spot.is_finite():
				return
			zombie.global_position = zone.to_global(spot)
			zombie.velocity = Vector3.ZERO
			zombie.reset_physics_interpolation()
			return


func _pass_on(whose: int, base: Node3D) -> void:
	if base.bites.is_empty():
		return
	var told: Array = []
	for part: String in base.bites:
		told.append([part, snappedf(base.bites[part], 0.1)])
	base.bites.clear()
	tell_bites.call(whose, told)


## They have lost interest, and are like any other infected again. Nobody sees them vanish.
func _scatter(row: Dictionary) -> void:
	for id: int in row["held"]:
		_let_go(row["held"][id])
		if is_instance_valid(row["held"][id]):
			_strays[id] = row["held"][id]
	row["held"] = {}
	row["due"] = []


func _tend_strays() -> void:
	for id: int in _strays.keys():
		var zombie: Variant = _strays[id]
		if not is_instance_valid(zombie) or zombie.dead or host._zombies.get(id) != zombie or zombie.siege != null:
			_strays.erase(id)
			continue
		var at := zone.to_local(zombie.global_position)
		if _people.any(func(spot: Vector3) -> bool: return _flat(spot, at) < STRAY_SEEN):
			continue
		_strays.erase(id)
		host._zombies.erase(id)
		var pack: Dictionary = host._packs[int(zombie.get_meta("pack"))]
		pack["left"] = maxi(0, int(pack["left"]) - 1)
		zombie.remove_from_group("zombies")
		zombie.queue_free()


static func _let_go(zombie: Variant) -> void:
	if is_instance_valid(zombie):
		zombie.siege = null
		zombie.holds = false
		zombie.way_by = Vector3.INF
		zombie.player = null
		zombie.notice_range = 26.0
		zombie.lose_range = 48.0
		zombie.home = zombie.global_position
		zombie.home_range = 30.0


static func _anybody(base: Node3D, spots: Array, reach: float) -> bool:
	return spots.any(func(spot: Vector3) -> bool: return _flat(spot, base.core_at()) <= reach and absf(spot.y - base.core_at().y) < 25.0)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
