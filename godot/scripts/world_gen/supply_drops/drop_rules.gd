extends RefCounted
## The supply drops, convoys and distress flares of a shared world. Whoever runs that world's zombies
## has one of these: the dedicated server, or on the relay the one player who does. It says what is
## out there, what of it is open, and sends the infected that stand guard.
## What is opened throws its loot on the ground, one lot for everybody, see drop_loot.gd.
##
## What it looks like is the business of each player's own game, in supply_drops_manager.gd. A game that plays by itself does not need any of this.

const Schedule := preload("res://scripts/world_gen/supply_drops/drop_schedule.gd")
const Held := preload("res://scripts/coop/held_infected.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Loot := preload("res://scripts/world_gen/supply_drops/drop_loot.gd")
const Kind := Schedule.Kind

const FRESH := 60.0  # Seconds. A world that starts later than this into a slot waits for the next.
const THINK := 0.2
const WAKE := 130.0  # Metres to the nearest player when the guards come,
const SLEEP := 190.0  # and when they are put away again.
const LINGER := 90.0  # Seconds that it stays once all of it is open.
const AT_LEAST := 45.0  # And even if the next one is due.
## What can be opened: the crate, then the truck, its escort and its cargo, then the stash.
const PARTS: Array[int] = [1, 3, 1]
const REACH: Array[float] = [5.0, 9.0, 5.0]  # Metres from the middle of it.
const GUARDS: Array[Array] = [
	[Zombie.Kind.WALKER, Zombie.Kind.WALKER, Zombie.Kind.WALKER, Zombie.Kind.RUNNER, Zombie.Kind.RUNNER],
	[Zombie.Kind.WALKER, Zombie.Kind.WALKER, Zombie.Kind.WALKER, Zombie.Kind.WALKER, Zombie.Kind.RUNNER],
	[Zombie.Kind.WALKER, Zombie.Kind.WALKER, Zombie.Kind.RUNNER],
]
const RING: Array[float] = [7.2, 6.5, 5.4]
const HOME: Array[float] = [18.0, 16.0, 14.0]
const NOTICE: Array[float] = [32.0, 28.0, 26.0]
const LOSE: Array[float] = [52.0, 46.0, 42.0]

var host: Node
var zone: Node3D
var clock: Callable  # Seconds on the clock that everybody shares.
var rows: Dictionary[int, Dictionary] = {}  # kind -> {slot, at, age, ends, open, due, held}

var loot := Loot.new()  # What came out of them and nobody has picked up yet.

var _seen: Array[int] = [-1, -1, -1]
var _wait := 0.0
var _said := ""


func setup(world: Node, ground: Node3D, time: Callable) -> void:
	host = world
	zone = ground
	clock = time


## Whether the coming tick will look at where people stand, after `delta` has passed.
func due(delta := 0.0) -> bool:
	return _wait - delta <= 0.0


## True if there is news for everyone. `spots` are all players, in world metres.
func tick(delta: float, spots: Array) -> bool:
	loot.tick(delta)
	_wait -= delta
	if _wait > 0.0:
		return false
	var step := THINK - _wait
	_wait = THINK
	var now: float = clock.call()
	for kind: int in Kind.values():
		var which := Schedule.slot(kind, now)
		if not rows.has(kind) and which != _seen[kind]:
			_seen[kind] = which
			if which >= 0 and Schedule.age(kind, now) < FRESH:
				start(kind, which)
	for kind: int in rows.keys():
		_tend(kind, step, spots)
	var told := JSON.stringify(rows.keys().map(func(kind: int) -> Array: return [kind, rows[kind]["slot"], rows[kind]["open"], rows[kind]["due"].size(), rows[kind]["held"].keys()]))
	if told == _said:
		return false
	_said = told
	return true


## `ends` is counted from its own beginning, like `age`.
func start(kind: Kind, which: int) -> void:
	_seen[kind] = which
	rows[kind] = {"slot": which, "at": Schedule.site(kind, which), "age": 0.0, "open": 0, "due": _guards_of(kind, which), "held": {},
		"ends": minf(Schedule.DOWN[kind] + Schedule.LIFE[kind], Schedule.until_next(kind, clock.call()))}


## Somebody standing at `spot`, in world metres, has opened a part of it. True if that is news.
func open(kind: int, part: int, spot: Vector3, slack := 0.0) -> bool:
	if not rows.has(kind) or part < 0 or part >= PARTS[kind]:
		return false
	var row := rows[kind]
	if row["age"] < Schedule.DOWN[kind] - slack or row["open"] & 1 << part or kind == Kind.FLARE and Schedule.is_cluster(row["slot"]):
		return false
	if Held.flat(spot, row["at"]) > REACH[kind] + slack or absf(spot.y - row["at"].y) > 5.0:
		return false
	row["open"] |= 1 << part
	var from := Loot.mouth(kind, part, row["at"], Schedule.convoy_yaw(row["slot"]) if kind == Kind.CONVOY else 0.0, spot)
	loot.spill(Loot.rows_of(kind, part, loot.dice, Loot.bonus_now()), from, spot, Loot.near_of(kind))
	var left := Schedule.until_next(kind, clock.call())
	if row["open"] == (1 << PARTS[kind]) - 1 and kind != Kind.FLARE:
		row["ends"] = row["age"] + maxf(minf(LINGER, left), AT_LEAST)
	elif kind != Kind.FLARE:
		row["ends"] = maxf(row["ends"], row["age"] + AT_LEAST)
	return true


## For everyone: [kind, slot, age, what is open, how many guards have yet to come, who the others are, when it ends].
func pack() -> Array:
	return rows.keys().map(func(kind: int) -> Array:
		return [kind, rows[kind]["slot"], snappedf(rows[kind]["age"], 0.1), rows[kind]["open"], rows[kind]["due"].size(), rows[kind]["held"].keys(), snappedf(rows[kind]["ends"], 0.1)])


## The world has a new keeper: carry on from what the last one said.
func adopt(told: Array) -> void:
	forget()
	for each: Array in checked(told):
		var kind: int = each[0]
		start(kind, each[1])
		var row := rows[kind]
		row["age"] = each[2]
		row["ends"] = each[6]
		row["open"] = each[3]
		var all: Array = row["due"]
		row["due"] = all.slice(all.size() - mini(each[4], all.size()))
		for id: int in each[5]:
			if host._zombies.has(id):
				row["held"][id] = host._zombies[id]
				_brief(kind, host._zombies[id])


func forget() -> void:
	rows.clear()
	loot.forget()
	_said = ""


static func checked(told: Variant) -> Array:
	var clean: Array = []
	if told is not Array:
		return clean
	for each: Variant in (told as Array).slice(0, Kind.size()):
		if each is not Array or (each as Array).size() != 7 or not (each as Array).slice(0, 5).all(ClanPass.number) or each[5] is not Array or not ClanPass.number(each[6]):
			continue
		var kind := int(each[0])
		if kind < 0 or kind >= Kind.size() or int(each[1]) < 0 or clean.any(func(other: Array) -> bool: return other[0] == kind):
			continue
		var ids: Array = (each[5] as Array).slice(0, GUARDS[kind].size()).filter(ClanPass.number).map(func(id: Variant) -> int: return int(id))
		clean.append([kind, int(each[1]), clampf(float(each[2]), 0.0, 1000.0), int(each[3]) & (1 << PARTS[kind]) - 1, clampi(int(each[4]), 0, GUARDS[kind].size()), ids, clampf(float(each[6]), 0.0, 1000.0)])
	return clean


## Nobody is hunted in the camp, so nobody stands guard there either.
func _guards_of(kind: Kind, which: int) -> Array:
	var at := Schedule.site(kind, which)
	if kind == Kind.FLARE and not Schedule.is_cluster(which) or zone.in_camp(zone.to_global(at)):
		return []
	var due: Array = []
	for i in GUARDS[kind].size():
		var out := Vector2.from_angle(i * TAU / GUARDS[kind].size()) * RING[kind]
		var spot := at + Vector3(out.x, 0, out.y)
		spot.y = Places.height_at(spot.x, spot.z) + 0.08
		due.append([spot, GUARDS[kind][i]])
	return due


func _tend(kind: Kind, step: float, spots: Array) -> void:
	var row := rows[kind]
	row["age"] += step
	if row["age"] >= row["ends"]:
		_let_go(row)
		rows.erase(kind)
		return
	for id: int in row["held"].keys():
		if not host._zombies.has(id):
			row["held"].erase(id)  # Somebody got it.
	var gap := INF
	for spot: Vector3 in spots:
		gap = minf(gap, Held.flat(spot, row["at"]))
	if gap > SLEEP and not row["held"].is_empty():
		for body: Node3D in row["held"].values():
			row["due"].append([zone.to_local(body.global_position), body.kind])
		Held.put_away(host, row["held"].keys())
		row["held"].clear()
	elif gap < WAKE and row["age"] >= Schedule.DOWN[kind] and not row["due"].is_empty() and Held.has_room(host, row["due"][0][0]):
		# One at a time, so that nobody sees a slow frame.
		var next: Array = row["due"].pop_front()
		var zombie := Held.raise(host, next[0], next[1], row["at"])
		row["held"][zombie.arena_id] = zombie
		_brief(kind, zombie)


func _brief(kind: Kind, zombie: CharacterBody3D) -> void:
	zombie.set_meta(&"on_guard", true)
	zombie.home = zone.to_global(rows[kind]["at"])
	zombie.home_range = HOME[kind]
	zombie.notice_range = NOTICE[kind]
	zombie.lose_range = LOSE[kind]


## What is still there when the crate is gone goes too, unless somebody is in the middle of a fight with it.
func _let_go(row: Dictionary) -> void:
	for id: int in row["held"]:
		if host._zombies.has(id) and host._zombies[id]._chasing:
			host._zombies[id].remove_meta(&"on_guard")
		else:
			Held.put_away(host, [id])
