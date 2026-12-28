extends RefCounted
## Attacks of infected on the players' bases. Whoever runs a world's zombies has one of these: the
## dedicated server, on the relay the one player who runs them, and otherwise the player's own game.
## It gives the warning, sends the waves in and tells each of them what to go for.
##
## The attackers are ordinary zombies of that world. They go for people within their reach and
## otherwise for the machines, through a gap if there is one near and through the wall if not.
## How worn everything is only the owner's game knows, so what they bite is told to it, see
## base_attack_watch.gd. That also asks for an attack when one is due, which is only ever while
## somebody is at home: a base whose owner is away or offline is left alone.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Ways := preload("res://scripts/poi_holdouts/holdout_ways.gd")

const HOME := 45.0  # Metres from the core that count as being at home.
const LEAVE := 65.0
const AWAY_FOR := 15.0  # Seconds without anybody home before they give up.
const WARNING := 40.0
const BETWEEN := 10.0
const LONGEST := 300.0  # A wave that takes any longer wanders off.
const TOLD_FOR := 4.0
const REST := 300.0  # Between two attacks on one base, whatever its owner's game asks for.
const MOST_AT_ONCE := 2
const MOST_IN_WAVE := 14
const ROOM := 40  # See holdout_rules.gd.
const THINK := 0.2
const BITES_EVERY := 0.5
const NOTICE := 90.0
const LOSE := 140.0
const PACE := {Zombie.Kind.WALKER: 2.15, Zombie.Kind.RUNNER: 3.55, Zombie.Kind.BRUTE: 1.85}
const GRABS := 11.0  # Metres to a person that it leaves the machines for.
const DETOUR := 15.0  # Metres it walks to a gap before it would rather break through.
const THROUGH := 1.3  # Metres in front of and behind a gap that it lines up on.
const RINGS: Array[float] = [33.0, 38.0, 28.0]
const STUCK := 14.0  # Seconds on one spot without a blow.

enum Phase { WARN, LIVE, BREAK, HELD, LEFT }

var host: Node  # Has _zombies and _packs, and raise_held(spot, kind, pack) and hold_ready(spot).
var zone: Node3D
var rows: Dictionary[int, Dictionary] = {}  # Whose base -> {phase, wave, waves, secs, due, held, away, side, age, seen}
var bases := func() -> Dictionary: return {}  # Whose -> player_base_compound.gd that stands.
var tell_bites := func(_whose: int, _rows: Array) -> void: pass
var warning := WARNING
var between := BETWEEN

var _wait := 0.0
var _bite_wait := 0.0
var _said := ""
var _rested: Dictionary[int, float] = {}  # Whose -> seconds until the next may come.
var _people: Array = []


func setup(world: Node, ground: Node3D) -> void:
	host = world
	zone = ground


static func waves_of(worth: int) -> int:
	return 2 if worth <= 6 else 3


## Who comes in a wave: more for a base with more in it, and a quarter more for every further player.
static func wave_of(number: int, worth: int, people: int) -> Array[int]:
	var total := mini(roundi((3 + number + worth / 4) * (1.0 + 0.25 * maxi(people - 1, 0))), MOST_IN_WAVE)
	var brutes := 0 if number < waves_of(worth) or worth < 6 else 1 if worth < 14 else 2
	var wave: Array[int] = []
	for n in total:
		wave.append(Zombie.Kind.BRUTE if n < brutes else Zombie.Kind.RUNNER if number >= 2 and n % 4 == 3 else Zombie.Kind.WALKER)
	return wave


## The owner's game says that one is due. True if it begins.
func start(whose: int, spots: Array) -> bool:
	var base: Node3D = bases.call().get(whose)
	if base == null or rows.has(whose) or rows.size() >= MOST_AT_ONCE or _rested.get(whose, 0.0) > 0.0 or base.worth() <= 0 or not _anybody(base, spots, HOME):
		return false
	rows[whose] = {"phase": Phase.WARN, "wave": 0, "waves": waves_of(base.worth()), "secs": warning, "due": [], "held": {}, "away": 0.0, "side": randf() * TAU, "age": 0.0, "seen": {}}
	base.bites.clear()
	return true


## True if there is news for everyone. `spots` are all players, in world metres.
func tick(delta: float, spots: Array) -> bool:
	if rows.is_empty() and _said == "" and _rested.is_empty():
		return false
	_people = spots
	var standing: Dictionary = bases.call()
	for whose: int in rows.keys():
		if not is_instance_valid(standing.get(whose)):
			# It went with its owner, and what came for it goes too.
			_put_away(rows[whose])
			rows.erase(whose)
	_wait -= delta
	if _wait > 0.0:
		return false
	var step := THINK - _wait
	_wait = THINK
	for whose: int in _rested.keys():
		_rested[whose] -= step
		if _rested[whose] <= 0.0:
			_rested.erase(whose)
	for whose: int in rows.keys():
		_tend(whose, standing[whose], step)
	_bite_wait -= step
	if _bite_wait <= 0.0:
		_bite_wait = BITES_EVERY
		for whose: int in rows:
			_pass_on(whose, standing[whose])
	var now := JSON.stringify(rows.keys().map(func(whose: int) -> Array: return [whose, rows[whose]["phase"], rows[whose]["wave"], left_of(whose), rows[whose]["held"].keys()])) if not rows.is_empty() else ""
	if now == _said:
		return false
	_said = now
	return true


func left_of(whose: int) -> int:
	return rows[whose]["due"].size() + rows[whose]["held"].size() if rows.has(whose) else 0


func owns(id: int) -> bool:
	return rows.values().any(func(row: Dictionary) -> bool: return row["held"].has(id))


## For everyone: [whose, phase, wave, how many waves, how many are left, seconds to go, who they are].
func pack() -> Array:
	var told: Array = []
	for whose: int in rows:
		var row := rows[whose]
		told.append([whose, row["phase"], row["wave"], row["waves"], left_of(whose), snappedf(row["secs"], 0.1), row["held"].keys()])
	return told


## The world has a new keeper: carry on from what the last one said.
func adopt(told: Array) -> void:
	forget()
	var standing: Dictionary = bases.call()
	for each: Array in checked(told):
		if each[1] >= Phase.HELD or not standing.has(each[0]):
			continue
		var row := {"phase": each[1], "wave": each[2], "waves": each[3], "secs": each[5], "due": [], "held": {}, "away": 0.0, "side": randf() * TAU, "age": 0.0, "seen": {}}
		for id: int in each[6]:
			if host._zombies.has(id):
				row["held"][id] = host._zombies[id]
				_brief(standing[each[0]], host._zombies[id])
		if each[1] == Phase.LIVE:
			for n in each[4] - row["held"].size():
				row["due"].append(Zombie.Kind.WALKER)
		rows[each[0]] = row


func forget() -> void:
	for row: Dictionary in rows.values():
		for zombie: Variant in row["held"].values():
			_let_go(zombie)
	rows.clear()
	_said = ""


static func checked(told: Variant) -> Array:
	var clean: Array = []
	if told is not Array:
		return clean
	for each: Variant in (told as Array).slice(0, MOST_AT_ONCE):
		if each is not Array or (each as Array).size() != 7 or not (each as Array).slice(0, 6).all(ClanPass.number) or each[6] is not Array:
			continue
		if int(each[1]) < 0 or int(each[1]) > Phase.LEFT:
			continue
		var ids: Array = (each[6] as Array).slice(0, MOST_IN_WAVE).filter(ClanPass.number).map(func(id: Variant) -> int: return int(id))
		clean.append([int(each[0]), int(each[1]), clampi(int(each[2]), 0, 9), clampi(int(each[3]), 1, 9), clampi(int(each[4]), 0, MOST_IN_WAVE), clampf(float(each[5]), 0.0, 60.0), ids])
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
		for mark: Node3D in base.marks():
			var gap := _flat(spot, mark.position) * (0.7 if zombie.player == mark else 1.0)
			if gap < least:
				least = gap
				best = mark
	if best == null:
		best = last
	zombie.way_by = Vector3.INF
	if best and base.walls_tier > 0 and base.walls_in(zone.to_local(best.global_position)) != inside:
		zombie.way_by = _way_through(spot, inside, gaps)
	return best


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


func _tend(whose: int, base: Node3D, step: float) -> void:
	var row := rows[whose]
	row["secs"] = maxf(0.0, row["secs"] - step)
	if row["phase"] >= Phase.HELD:
		if row["secs"] <= 0.0:
			rows.erase(whose)
			_rested[whose] = REST
		return
	row["away"] = 0.0 if _anybody(base, _people, LEAVE) else row["away"] + step
	row["age"] += step
	if row["away"] > AWAY_FOR or row["phase"] == Phase.LIVE and row["age"] > LONGEST:
		_put_away(row)
		_finish(row, Phase.LEFT)
		return
	if row["phase"] != Phase.LIVE:
		if row["secs"] <= 0.0:
			row["wave"] += 1
			row["phase"] = Phase.LIVE
			row["age"] = 0.0
			row["seen"] = {}
			# From another side than the last one.
			row["side"] += PI * randf_range(0.5, 1.5)
			row["due"] = wave_of(row["wave"], base.worth(), _people.filter(func(spot: Vector3) -> bool: return _flat(spot, base.core_at()) < LEAVE).size())
		return
	for id: int in row["held"].keys():
		if host._zombies.has(id) and is_instance_valid(host._zombies[id]) and not host._zombies[id].dead:
			continue
		var body: Variant = row["held"][id]
		row["held"].erase(id)
		if is_instance_valid(body) and not body.dead:
			row["due"].append(body.kind)  # Only put away with the pack it was counted in.
	if not row["due"].is_empty() and host._zombies.size() < ROOM:
		# One at a time, so that nobody sees a slow frame.
		var spot := _way_in(base, row)
		if host.hold_ready(spot):
			_raise(base, row, spot, row["due"].pop_front())
	_free_stuck(base, row, step)
	if row["due"].is_empty() and row["held"].is_empty():
		_pass_on(whose, base)
		if row["wave"] >= row["waves"]:
			_finish(row, Phase.HELD)
		else:
			row["phase"] = Phase.BREAK
			row["secs"] = between


func _finish(row: Dictionary, how: Phase) -> void:
	row["phase"] = how
	row["secs"] = TOLD_FOR


func _raise(base: Node3D, row: Dictionary, spot: Vector3, kind: int) -> void:
	var pack := 0
	for k in mini(Places.packs().size(), host._packs.size()):
		if _flat(host._packs[k]["at"], spot) < _flat(host._packs[pack]["at"], spot):
			pack = k
	var zombie: CharacterBody3D = host.raise_held(spot, kind, pack)
	host._packs[pack]["left"] += 1
	row["held"][zombie.arena_id] = zombie
	_brief(base, zombie)


func _brief(base: Node3D, zombie: CharacterBody3D) -> void:
	zombie.siege = base
	zombie.chase_speed = PACE.get(zombie.kind, 2.15)
	zombie.notice_range = NOTICE
	zombie.lose_range = LOSE
	zombie.home = zone.to_global(base.core_at())
	zombie.home_range = RINGS[0]


## Open ground outside, with a clear way to the wall if there is such a place.
func _way_in(base: Node3D, row: Dictionary) -> Vector3:
	var core: Vector3 = base.core_at()
	var others: Array = row["held"].values().filter(func(body: Variant) -> bool: return is_instance_valid(body)).map(func(body: Node3D) -> Vector3: return zone.to_local(body.global_position))
	var side: float = row["side"] + randf_range(-0.6, 0.6)
	var second := Vector3.INF
	for ring in RINGS:
		for n in 16:
			var way := Vector2.from_angle(side + TAU / 16.0 * ceilf(n * 0.5) * (1.0 if n % 2 else -1.0)) * ring
			var spot := core + Vector3(way.x, 0.0, way.y)
			if others.any(func(other: Vector3) -> bool: return _flat(other, spot) < Ways.APART) or _people.any(func(other: Vector3) -> bool: return _flat(other, spot) < 9.0):
				continue
			spot = Ways._ground(spot, zone)
			if not spot.is_finite() or bases.call().values().any(func(any: Node3D) -> bool: return any.walls_in(spot)):
				continue
			if Ways._lane(spot, base.just_outside(spot, 1.4), 0.4, zone):
				return spot
			second = spot if second == Vector3.INF else second
	if second.is_finite():
		return second
	var last := core + Vector3(cos(side), 0.0, sin(side)) * RINGS[0]
	last.y = Places.height_at(last.x, last.z) + 0.05
	return last


## One that has stood in one place for a while and hit nothing comes in again from elsewhere, so
## that an attack can always be fought to its end.
func _free_stuck(base: Node3D, row: Dictionary, step: float) -> void:
	for id: int in row["held"]:
		var zombie: CharacterBody3D = row["held"][id]
		var was: Array = row["seen"].get(id, [zombie.global_position, 0.0])
		if zombie.global_position.distance_to(was[0]) > 1.2 or zombie.breaking > 0.0 or zombie._swing_in >= 0.0:
			was = [zombie.global_position, 0.0]
		was[1] += step
		row["seen"][id] = was
		if was[1] > STUCK:
			row["seen"].erase(id)
			zombie.global_position = zone.to_global(_way_in(base, row))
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


func _put_away(row: Dictionary) -> void:
	for id: int in row["held"]:
		_let_go(row["held"][id])
		var gone: Node = host._zombies.get(id)
		if gone == null or not is_instance_valid(gone):
			continue
		host._zombies.erase(id)
		var pack := int(gone.get_meta("pack"))
		host._packs[pack]["left"] = maxi(0, int(host._packs[pack]["left"]) - 1)
		gone.remove_from_group("zombies")
		gone.queue_free()
	row["held"] = {}
	row["due"] = []


static func _let_go(zombie: Variant) -> void:
	if is_instance_valid(zombie):
		zombie.siege = null
		zombie.way_by = Vector3.INF
		zombie.player = null


static func _anybody(base: Node3D, spots: Array, reach: float) -> bool:
	return spots.any(func(spot: Vector3) -> bool: return _flat(spot, base.core_at()) <= reach and absf(spot.y - base.core_at().y) < 25.0)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
