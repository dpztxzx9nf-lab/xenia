extends RefCounted
## The holdouts of a shared world. Whoever runs that world's zombies has one of these: the
## dedicated server, or on the relay the one player who runs them. It fires up the generators,
## sends the waves and says how far each one is. The waves are ordinary zombies of that world, so
## everybody sees them, is hunted by them and can shoot them.
##
## What a player earns, the banners and the crate are the business of their own game, in
## poi_holdouts_manager.gd. A game that plays by itself does not need any of this.

const Sites := preload("res://scripts/poi_holdouts/holdout_sites.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Ways := preload("res://scripts/poi_holdouts/holdout_ways.gd")

const REACH := 3.4
const HOLD_RANGE := 38.0
const LEAVE_RANGE := 52.0
const BETWEEN := 8.0
const WAVES := 4
const MOST_IN_WAVE := 14
const DONE_FOR := 3.0  # Long enough for everyone to hear it.
const AWAY_FOR := 1.5
const THINK := 0.2
## An update with more zombies than this is thrown away by the other games.
const ROOM := 40
const NOTICE := 42.0
const LOSE := 64.0
const PACE := {Zombie.Kind.WALKER: 2.15, Zombie.Kind.RUNNER: 3.55, Zombie.Kind.BRUTE: 1.85}

enum Phase { IDLE, LIVE, BREAK, DONE }

var host: Node  # Has _zombies and _packs, and raise_held(spot, kind, pack) and hold_ready(spot).
var zone: Node3D
var rows: Dictionary[int, Dictionary] = {}  # site -> {phase, wave, secs, due, held, away}
var between := BETWEEN

var _wait := 0.0
var _spots: Array = []  # Where everybody was a moment ago.
var _said := ""


func setup(world: Node, ground: Node3D) -> void:
	host = world
	zone = ground


## Somebody standing at `spot`, in world metres, wants the generator of a site going.
func start(i: int, spot: Vector3, slack := 0.0) -> bool:
	if i < 0 or i >= Sites.count() or rows.has(i) and rows[i]["phase"] != Phase.DONE:
		return false
	if _flat(spot, Sites.stand_of(i)) > REACH + slack or absf(spot.y - Sites.stand_of(i).y) > 4.0:
		return false
	rows[i] = {"phase": Phase.LIVE, "wave": 0, "secs": 0.0, "due": [], "held": {}, "away": 0.0, "ways": Ways.new()}
	_send_wave(i, 1, _spots)
	return true


## True if there is news for everyone. `spots` are all players, in world metres.
func tick(delta: float, spots: Array) -> bool:
	_wait -= delta
	_spots = spots
	if _wait > 0.0 or rows.is_empty() and _said == "":
		return false
	var step := THINK - _wait
	_wait = THINK
	for i: int in rows.keys():
		_tend(i, step, spots)
	# Who they are counts as news too, for whoever may have to carry on from here.
	var now := JSON.stringify(rows.keys().map(func(i: int) -> Array: return [i, rows[i]["phase"], rows[i]["wave"], left_of(i), rows[i]["held"].keys()]))
	if rows.is_empty():
		now = ""
	if now == _said:
		return false
	_said = now
	return true


func left_of(i: int) -> int:
	return rows[i]["due"].size() + rows[i]["held"].size() if rows.has(i) else 0


func owns(id: int) -> bool:
	for row: Dictionary in rows.values():
		if row["held"].has(id):
			return true
	return false


## Whether a wave may go for somebody here, even in the safety of the camp.
func presses(spot: Vector3) -> bool:
	for i: int in rows:
		if rows[i]["phase"] == Phase.LIVE and _flat(spot, Sites.stand_of(i)) <= HOLD_RANGE:
			return true
	return false


## For everyone: [site, phase, wave, how many are left, seconds until the next wave, who they are].
func pack() -> Array:
	var told: Array = []
	for i: int in rows:
		var row := rows[i]
		told.append([i, row["phase"], row["wave"], left_of(i), snappedf(row["secs"], 0.1), row["held"].keys()])
	return told


## The world has a new keeper: carry on from what the last one said.
func adopt(told: Array) -> void:
	forget()
	for each: Array in checked(told):
		if each[1] == Phase.DONE:
			continue
		var row := {"phase": each[1], "wave": each[2], "secs": each[4], "due": [], "held": {}, "away": 0.0, "ways": Ways.new()}
		for id: int in each[5]:
			if host._zombies.has(id):
				row["held"][id] = host._zombies[id]
				_brief(each[0], host._zombies[id])
		if each[1] == Phase.LIVE:
			for n in each[3] - row["held"].size():
				row["due"].append([Sites.way_in(each[0], n, each[3]), Zombie.Kind.WALKER])
		rows[each[0]] = row


func forget() -> void:
	rows.clear()
	_said = ""


static func checked(told: Variant) -> Array:
	var clean: Array = []
	if told is not Array:
		return clean
	for each: Variant in (told as Array).slice(0, Sites.count()):
		if each is not Array or (each as Array).size() != 6 or not (each as Array).slice(0, 5).all(ClanPass.number) or each[5] is not Array:
			continue
		if int(each[0]) < 0 or int(each[0]) >= Sites.count() or int(each[1]) < 0 or int(each[1]) > Phase.DONE:
			continue
		var ids: Array = (each[5] as Array).slice(0, MOST_IN_WAVE).filter(ClanPass.number).map(func(id: Variant) -> int: return int(id))
		clean.append([int(each[0]), int(each[1]), clampi(int(each[2]), 0, WAVES), clampi(int(each[3]), 0, MOST_IN_WAVE), clampf(float(each[4]), 0.0, 60.0), ids])
	return clean


## The same waves as somebody playing alone gets, and a quarter more for each further player, as
## everywhere else in the shared world. A runner comes in place of each hound, because every game
## keeps animals of its own.
static func wave_of(i: int, number: int, people: int) -> Array:
	var count := mini(3 + number, 8)
	var hounds := 0 if number < 2 else (1 if number < 3 else 2)
	var total := mini(roundi((count + hounds) * (1.0 + 0.25 * maxi(people - 1, 0))), MOST_IN_WAVE)
	var wave: Array = []
	for n in total:
		var kind := Zombie.Kind.WALKER
		if number >= 4 and n == 0:
			kind = Zombie.Kind.BRUTE
		elif n >= total - hounds or n % 3 == 0 and number >= 2:
			kind = Zombie.Kind.RUNNER
		wave.append([Sites.way_in(i, n, total), kind])
	return wave


func _send_wave(i: int, number: int, spots: Array) -> void:
	var people := spots.filter(func(spot: Vector3) -> bool: return _flat(spot, Sites.stand_of(i)) <= LEAVE_RANGE).size()
	var row := rows[i]
	row["phase"] = Phase.LIVE
	row["wave"] = number
	row["secs"] = 0.0
	row["due"] = wave_of(i, number, people)
	row["held"] = {}


func _tend(i: int, step: float, spots: Array) -> void:
	var row := rows[i]
	var at := Sites.stand_of(i)
	if row["phase"] == Phase.DONE:
		row["secs"] -= step
		if row["secs"] <= 0.0:
			rows.erase(i)
		return
	row["away"] = 0.0 if spots.any(func(spot: Vector3) -> bool: return _flat(spot, at) <= LEAVE_RANGE) else row["away"] + step
	if row["away"] > AWAY_FOR:
		_put_away(row)
		rows.erase(i)
		return
	if row["phase"] == Phase.BREAK:
		row["secs"] -= step
		if row["secs"] <= 0.0:
			_send_wave(i, row["wave"] + 1, spots)
		return
	for id: int in row["held"].keys():
		if host._zombies.has(id):
			continue
		var body: Variant = row["held"][id]
		row["held"].erase(id)
		if is_instance_valid(body) and not body.dead:
			# Only put away with the pack it was counted in. The wave still has to face it.
			row["due"].append([Sites.way_in(i, id, MOST_IN_WAVE), body.kind])
	if not row["due"].is_empty():
		# One at a time, so that nobody sees a slow frame.
		if host._zombies.size() < ROOM and host.hold_ready(row["due"][0][0]):
			var next: Array = row["due"].pop_front()
			var pack := _pack_near(at)
			var others: Array = row["held"].values().map(func(other: Node3D) -> Vector3: return zone.to_local(other.global_position))
			var zombie: CharacterBody3D = host.raise_held(Ways.open(i, next[0], zone, others), next[1], pack)
			host._packs[pack]["left"] += 1
			row["held"][zombie.arena_id] = zombie
			_brief(i, zombie)
		return
	if not row["held"].is_empty():
		row["ways"].tend(step, i, row["held"].values(), spots, zone)
		return
	if row["wave"] >= WAVES:
		row["phase"] = Phase.DONE
		row["secs"] = DONE_FOR
	else:
		row["phase"] = Phase.BREAK
		row["secs"] = between


func _brief(i: int, zombie: CharacterBody3D) -> void:
	zombie.chase_speed = PACE.get(zombie.kind, 2.15)
	zombie.wits = null  # A wave comes for whoever holds the place, seen or not.
	zombie.notice_range = NOTICE
	zombie.lose_range = LOSE
	zombie.home = zone.to_global(Sites.stand_of(i))
	zombie.home_range = HOLD_RANGE


func _put_away(row: Dictionary) -> void:
	for id: int in row["held"]:
		var gone: Node = host._zombies.get(id)
		if gone == null:
			continue
		host._zombies.erase(id)
		var pack := int(gone.get_meta("pack"))
		host._packs[pack]["left"] = maxi(0, int(host._packs[pack]["left"]) - 1)
		gone.remove_from_group("zombies")
		gone.queue_free()


## Every zombie is counted in one of the world's packs. The nearest will do, as for the bunkers.
func _pack_near(at: Vector3) -> int:
	var best := 0
	for k in mini(Places.packs().size(), host._packs.size()):
		if _flat(host._packs[k]["at"], at) < _flat(host._packs[best]["at"], at):
			best = k
	return best


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
