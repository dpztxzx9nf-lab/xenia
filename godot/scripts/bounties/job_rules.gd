extends RefCounted
## What everybody shares of the contracts that somebody has taken. Whoever runs that world's zombies
## has one: the dedicated server, on the relay the one player who does, or a game that plays by
## itself. It raises the infected with a name when somebody who is after them comes near, opens the
## lost crates, and says when a contract is done.
##
## Done is done for all who hold it, wherever they are. So a group can take the same ones and split up.

const Plan := preload("res://scripts/bounties/job_plan.gd")
const Held := preload("res://scripts/coop/held_infected.gd")
const Holdouts := preload("res://scripts/poi_holdouts/holdout_rules.gd")
const Loot := preload("res://scripts/world_gen/supply_drops/drop_loot.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")

const MOST := 3  # Contracts for one player at a time.
const THINK := 0.25
const GRACE := 8.0
const MANY := 60
const WAKE := 120.0
const SLEEP := 190.0
const REACH := 4.0
const AT_BOARD := 4.5
const TOUGH := {Zombie.Kind.BRUTE: 2.0, Zombie.Kind.RUNNER: 5.0}  # Times what others of the kind take.
const COMPANY: Array[int] = [Zombie.Kind.WALKER, Zombie.Kind.WALKER, Zombie.Kind.RUNNER]
const HOME := 16.0

var host: Node  # Has _zombies and _packs, and raise_held(spot, kind, pack) and hold_ready(spot).
var zone: Node3D
var spill: Callable  # Of (rows, from, spot), for everybody in this world.
var is_held: Callable  # Of a holdout's number: whether it has just been held to the end.

var holders: Dictionary[int, Dictionary] = {}  # contract -> {who: true}
var foes: Dictionary[int, Dictionary] = {}  # contract -> {id, share, due, company}

var _wait := 0.0
var _grace := 0.0  # Until everybody has had the time to say what they hold.
var _said := []
var _done: Array[Array] = []
var _quiet: Dictionary[int, bool] = {}  # contract -> its generator has been seen at rest.


func setup(world: Node, ground: Node3D, out: Callable, held: Callable) -> void:
	host = world
	zone = ground
	spill = out
	is_held = held


## All that somebody has taken and not done yet.
func hold(who: int, told: Variant) -> void:
	leave(who)
	if told is not Array:
		return
	for id: Variant in (told as Array).slice(0, MOST):
		if ClanPass.number(id) and Plan.is_number(int(id)):
			if not holders.has(int(id)):
				holders[int(id)] = {}
			holders[int(id)][who] = true


func leave(who: int) -> void:
	for id: int in holders.keys():
		holders[id].erase(who)
		if holders[id].is_empty():
			holders.erase(id)


func everyone() -> Array:
	var all := {}
	for id: int in holders:
		all.merge(holders[id])
	return all.keys()


## True if there is news of the named ones. `spots` is where everybody is, in world metres, by who they are.
func tick(delta: float, spots: Dictionary) -> bool:
	_wait -= delta
	if _wait > 0.0:
		return false
	_wait = THINK
	_grace -= THINK
	for id: int in holders.keys():
		var job := Plan.of(id)
		if job["kind"] == Plan.Kind.HOLDOUT:
			_watch(job)
		elif job["kind"] == Plan.Kind.TARGET:
			_tend(job, spots)
	for id: int in _quiet.keys():
		if not holders.has(id):
			_quiet.erase(id)
	for id: int in foes.keys():
		if not holders.has(id) and _grace <= 0.0:
			_let_go(id)
	var told := pack()
	if told == _said:
		return false
	_said = told
	return true


## One that was held before anybody took this does not count.
func _watch(job: Dictionary) -> void:
	var id: int = job["id"]
	var held: bool = is_held.call(job["site"])
	if held and _quiet.get(id, false):
		_quiet.erase(id)
		_finish(id)
	else:
		_quiet[id] = not held


## Everything that was done since the last time, as [contract, who held it].
func take_done() -> Array[Array]:
	var all := _done
	_done = []
	return all


## Somebody at `spot`, in world metres, opens the crate, or hands over what was asked for.
func report(who: int, id: int, spot: Vector3, slack := 0.0) -> bool:
	if not holders.get(id, {}).has(who):
		return false
	var job := Plan.of(id)
	var at: Vector3 = job["at"]
	match job["kind"]:
		Plan.Kind.CRATE:
			if not _near(spot, at, REACH + slack):
				return false
			spill.call(Plan.crate_rows(id, Loot.bonus_now()), at + Vector3.UP * 0.85, spot)
		Plan.Kind.DELIVERY:
			if not _near(spot, at, AT_BOARD + slack):
				return false
		Plan.Kind.HUNT:
			if not Plan.boards().any(func(board: Dictionary) -> bool: return _near(spot, board["at"].origin, AT_BOARD + slack)):
				return false
		_:
			return false
	_finish(id)
	return true


static func _near(a: Vector3, b: Vector3, reach: float) -> bool:
	return Held.flat(a, b) <= reach and absf(a.y - b.y) < 4.0


func _finish(id: int) -> void:
	_done.append([id, holders[id].keys()])
	holders.erase(id)
	if foes.has(id):
		_let_go(id)


func _tend(job: Dictionary, spots: Dictionary) -> void:
	var id: int = job["id"]
	if not foes.has(id):
		foes[id] = {"id": 0, "share": 1.0, "due": COMPANY.duplicate(), "company": []}
	var row := foes[id]
	if row["id"] != 0:
		var body: Node = host._zombies.get(row["id"])
		if body == null:
			_finish(id)
			return
		row["share"] = clampf(body.health / body.full_health, 0.05, 1.0)
	var gap := INF
	for who: int in holders[id]:
		if spots.has(who):
			gap = minf(gap, Held.flat(spots[who], job["at"]))
	if gap > SLEEP:
		_put_away(id)
	elif gap < WAKE:
		_raise(job, row)


## One at a time, so that nobody sees a slow frame.
func _raise(job: Dictionary, row: Dictionary) -> void:
	var first: bool = row["id"] == 0
	if not first and row["due"].is_empty():
		return
	var out := Vector2.from_angle(row["due"].size() * TAU / 4.0 + job["id"]) * (2.0 if first else 5.0)
	var spot: Vector3 = job["at"] + Vector3(out.x, 0, out.y)
	spot.y = Places.height_at(spot.x, spot.z) + 0.08
	if not Held.has_room(host, spot):
		return
	var kind: int = job["foe"] if first else row["due"].pop_back()
	var zombie := Held.raise(host, spot, kind, job["at"])
	if first:
		zombie.full_health *= TOUGH[kind]
		zombie.health = zombie.full_health * row["share"]
		row["id"] = zombie.arena_id
	else:
		row["company"].append(zombie.arena_id)
	_brief(job, zombie)


func _brief(job: Dictionary, zombie: CharacterBody3D) -> void:
	zombie.set_meta(&"on_guard", true)
	zombie.home = zone.to_global(job["at"])
	zombie.home_range = HOME


func _put_away(id: int) -> void:
	var row := foes[id]
	if row["id"] == 0 and row["company"].is_empty():
		return
	for each: int in row["company"]:
		if host._zombies.has(each):
			row["due"].append(host._zombies[each].kind)
	Held.put_away(host, row["company"] + [row["id"]])
	row["id"] = 0
	row["company"] = []


## Nobody is after them any more. Whoever is in the middle of a fight with them still is.
func _let_go(id: int) -> void:
	for each: int in foes[id]["company"] + [foes[id]["id"]]:
		if not host._zombies.has(each):
			continue
		if host._zombies[each]._chasing:
			host._zombies[each].remove_meta(&"on_guard")
		else:
			Held.put_away(host, [each])
	foes.erase(id)


## For everyone: [the named ones that are out: [contract, who of the infected it is, who is with them],
## what is taken: [contract, by whom]].
func pack() -> Array:
	return [foes.keys().filter(func(id: int) -> bool: return foes[id]["id"] != 0).map(func(id: int) -> Array: return [id, foes[id]["id"], foes[id]["company"].duplicate()]),
		holders.keys().slice(0, MANY).map(func(id: int) -> Array: return [id, holders[id].keys()])]


static func checked(told: Variant) -> Array:
	if told is not Array or (told as Array).size() != 2 or told[0] is not Array or told[1] is not Array:
		return []
	var out: Array = []
	for each: Variant in (told[0] as Array).slice(0, MANY):
		if each is Array and (each as Array).size() == 3 and ClanPass.number(each[0]) and ClanPass.number(each[1]) and each[2] is Array and Plan.is_number(int(each[0])):
			out.append([int(each[0]), int(each[1]), _whole(each[2], COMPANY.size())])
	return [out, checked_done(told[1])]


## [contract, who], of what is taken as of what is done.
static func checked_done(told: Variant) -> Array:
	var clean: Array = []
	if told is not Array:
		return clean
	for each: Variant in (told as Array).slice(0, MANY):
		if each is Array and (each as Array).size() == 2 and ClanPass.number(each[0]) and Plan.is_number(int(each[0])) and each[1] is Array:
			clean.append([int(each[0]), _whole(each[1], 64)])
	return clean


static func _whole(told: Array, most: int) -> Array:
	return told.slice(0, most).filter(ClanPass.number).map(func(id: Variant) -> int: return int(id))


## The world has a new keeper: carry on from what the last one said. The others say again what they hold.
func adopt(told: Array) -> void:
	forget()
	_grace = GRACE
	for each: Array in told:
		if not host._zombies.has(each[1]):
			continue
		var body: CharacterBody3D = host._zombies[each[1]]
		var job := Plan.of(each[0])
		# This game knew it as an ordinary one with the same share of its health left.
		body.full_health *= TOUGH.get(body.kind, 1.0)
		body.health *= TOUGH.get(body.kind, 1.0)
		var row := {"id": each[1], "share": 1.0, "due": [], "company": each[2].filter(func(id: int) -> bool: return host._zombies.has(id))}
		foes[each[0]] = row
		_brief(job, body)
		for id: int in row["company"]:
			_brief(job, host._zombies[id])


func forget() -> void:
	holders.clear()
	foes.clear()
	_done.clear()
	_said = []
	_quiet.clear()
