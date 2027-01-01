extends RefCounted
## What everybody shares of the missions. Whoever runs that world's zombies has one: the dedicated
## server, on the relay the one player who does, or a game that plays by itself. It keeps the
## levers of each panel, raises who waits at a place, and says when a step is done.
##
## How far somebody has come is theirs, and kept by their own game, see stories.gd. A step that is
## done counts for everybody who was near, so friends who go together stay together.

const Plan := preload("res://scripts/missions/story_plan.gd")
const Held := preload("res://scripts/coop/held_infected.gd")
const Loot := preload("res://scripts/world_gen/supply_drops/drop_loot.gd")
const Zombie := preload("res://scripts/zombie.gd")
const People := preload("res://scripts/survivors/survivor_people.gd")
const Valves := preload("res://scripts/missions/valve_board.gd")
const Do := Plan.Do

const REYES := People.DOCTOR * Plan.Spots.MOST + Plan.Spots.CHURCH
const MOST := 8  # Missions that one player can be on.
const MANY := 60
const THINK := 0.25
const GRACE := 8.0
const REACH := 3.6
const TALL := 3.0
const WAKE := 34.0  # Metres to those who wait in a room, and
const SLEEP := 90.0
const HOLD := 45.0  # to a panel that runs, for those who hold it.
const ALONE := 25.0  # Seconds that it goes on running without anybody.
const WAVE := 13.0
const WAVE_MOST := 7  # Infected at once.
const TOUGH := {Zombie.Kind.WALKER: 6.0, Zombie.Kind.RUNNER: 5.0, Zombie.Kind.BRUTE: 2.0}  # The one with a name, times what others of the kind take.
const HOME := 9.0
const COUGH := 2.0  # Seconds between two breaths of bad air,
const AIR := 7.0  # and what each takes.
const PACE := {Zombie.Kind.WALKER: 2.15, Zombie.Kind.RUNNER: 3.6}

var host: Node  # Has _zombies and _packs, and raise_held(spot, kind, pack) and hold_ready(spot).
var zone: Node3D
var spill: Callable  # Of (rows, from, spot), for everybody in this world.
var bang: Callable  # Of a place in world metres and how far it is heard.
var choke: Callable  # Of (who, how much), for whoever breathes what they should not.

var holders: Dictionary[int, Dictionary] = {}  # leg -> {who: true}
var boards: Dictionary[int, Dictionary] = {}  # leg -> {down, left, wave, alone, sent}
var guards: Dictionary[int, Array] = {}  # leg -> [{id, share, dead}], in the order of the plan.

var _wait := 0.0
var _grace := 0.0
var _said := []
var _done: Array[Array] = []
var _spots := {}  # Who -> where, of everybody,
var _up := {}  # and of those who are on their feet.
var _breath := COUGH


func setup(world: Node, ground: Node3D, out: Callable, noise: Callable, smother: Callable) -> void:
	host = world
	zone = ground
	spill = out
	bang = noise
	choke = smother


## The step that somebody is at, of each of their missions.
func hold(who: int, told: Variant) -> void:
	leave(who)
	if told is not Array:
		return
	for leg: Variant in (told as Array).slice(0, MOST):
		if ClanPass.number(leg) and Plan.is_leg(int(leg)):
			holders.get_or_add(int(leg), {})[who] = true


func leave(who: int) -> void:
	for leg: int in holders.keys():
		holders[leg].erase(who)
		if holders[leg].is_empty():
			holders.erase(leg)


func everyone() -> Array:
	var all := {}
	for leg: int in holders:
		all.merge(holders[leg])
	return all.keys()


## True if there is news for everybody. `people` is who -> [where, in world metres, whether they stand].
func tick(delta: float, people: Dictionary) -> bool:
	_spots.clear()
	_up.clear()
	for who: int in people:
		_spots[who] = people[who][0]
		if people[who][1]:
			_up[who] = people[who][0]
	_wait -= delta
	if _wait > 0.0:
		return false
	var step := THINK - _wait
	_wait = THINK
	_grace -= step
	_breath -= step
	if _breath <= 0.0:
		_breath = COUGH
		_smother()
	for leg: int in boards.keys():
		_run(leg, step)
	for leg: int in holders.keys():
		if Plan.step_of(leg).has("guards"):
			_tend(leg)
	for leg: int in guards.keys():
		if not holders.has(leg) and _grace <= 0.0:
			_let_go(leg)
	var told := pack()
	var whole := told.duplicate(true)
	for row: Array in whole[0]:
		row[2] = ceilf(row[2] / 5.0)  # Every game counts the seconds by itself.
	if whole == _said:
		return false
	_said = whole
	return true


## Every step that was done since the last time, as [leg, who was there].
func take_done() -> Array[Array]:
	var all := _done
	_done = []
	return all


## Somebody at `spot`, in world metres, does what there is to do. `part` is which lever, or the
## number that a lock was set to.
func report(who: int, leg: int, part: int, spot: Vector3, slack := 0.0) -> bool:
	if not Plan.is_leg(leg):
		return false
	var step := Plan.step_of(leg)
	if not _near(spot, Plan.at_of(leg).origin, float(step.get("reach", REACH)) + slack):
		return false
	match step["do"]:
		Do.FIND when not step.has("pays"):  # Those that pay are for whoever is at them.
			_finish(leg, who)
		Do.FIND, Do.FETCH, Do.DELIVER, Do.BEARING, Do.STAY, Do.LOCK, Do.USE, Do.ASK:
			if not holders.get(leg, {}).has(who) or step["do"] == Do.LOCK and part != step["code"]:
				return false
			_finish(leg, who)
		Do.BOARD, Do.SIGNAL, Do.BEACON:
			return _throw(leg, part)
		Do.VALVES:
			return _turn(leg, part)
		Do.DIG:
			return holders.get(leg, {}).has(who) and _dig(leg, who)
		_:
			return false
	return true


## For the steps that another system looks after: what was to be done at `spot` is done.
func finish_other(leg: int, spot: Vector3) -> void:
	if Plan.is_leg(leg) and Plan.step_of(leg)["do"] == Do.OTHER and holders.has(leg):
		_finish(leg, 0, spot)


## Who has to be trapped somewhere for the sake of a mission, as rescue_rules.gd counts them.
func wanted() -> Array:
	return named_in(holders.keys())


static func named_in(legs: Array) -> Array:
	return [REYES] if Plan.REYES in legs else []


## Somebody was got out, see rescue_rules.gd.
func got_out(number: int) -> void:
	if number == REYES:
		finish_other(Plan.REYES, Plan.at_of(Plan.REYES).origin)


static func _near(a: Vector3, b: Vector3, reach: float) -> bool:
	return Held.flat(a, b) <= reach and absf(a.y - b.y) < TALL


func _finish(leg: int, who: int, at := Vector3.INF) -> void:
	var step := Plan.step_of(leg)
	var spot := at if at.is_finite() else Plan.at_of(leg).origin
	var there := _spots.keys().filter(func(id: int) -> bool: return Held.flat(_spots[id], spot) <= Plan.NEAR)
	if who not in there and (who != 0 or _spots.has(0)):
		there.append(who)
	_done.append([leg, there])
	if step.has("pays"):
		var front := Plan.at_of(leg)
		spill.call(step["pays"], front * Vector3(0, 1.0, 0.35), front * Vector3(0, 0, 2.0))
	for id: int in there:
		if holders.has(leg):
			holders[leg].erase(id)
	if holders.has(leg) and holders[leg].is_empty():
		holders.erase(leg)
	if boards.has(leg):
		_release(boards[leg]["sent"])
		boards.erase(leg)
	if guards.has(leg):
		_let_go(leg)


# A panel of levers

func _throw(leg: int, part: int) -> bool:
	var step := Plan.step_of(leg)
	var order: Array = step["order"]
	var row: Dictionary = boards.get_or_add(leg, _idle())
	# A flash can come twice, and a lever is over or not.
	if part < 0 or part > order.max() or row["left"] > 0.0 or step["do"] == Do.BOARD and part in row["down"]:
		return false
	var at := Plan.at_of(leg).origin
	if order[row["down"].size()] != part:
		row["down"] = []
		row["trips"] += 1
		if step["do"] == Do.BOARD:
			bang.call(at, 60.0)
		return true
	row["down"].append(part)
	if row["down"].size() == order.size():
		row["left"] = float(step["runs"])
		row["wave"] = 6.0
		bang.call(at, 90.0)  # The noise of the engine, or a light that is seen from all over the point.
	return true


## One of the wheels goes a quarter further. Once all of them stand as they should, the water runs.
func _turn(leg: int, part: int) -> bool:
	var step := Plan.step_of(leg)
	var goal: Array = step["sets"]
	var row: Dictionary = boards.get_or_add(leg, _idle())
	if part < 0 or part >= goal.size() or row["left"] > 0.0:
		return false
	if row["down"].size() != goal.size():
		row["down"] = goal.map(func(_each: int) -> int: return 0)
	row["down"][part] = (int(row["down"][part]) + 1) % Valves.TURNS
	bang.call(Plan.at_of(leg).origin, 18.0)
	if row["down"] == goal:
		row["left"] = float(step["runs"])
		row["wave"] = 6.0
		bang.call(Plan.at_of(leg).origin, 90.0)
	return true


## One spit of earth, which is heard. Whoever helps digs at the same hole.
func _dig(leg: int, who: int) -> bool:
	var row: Dictionary = boards.get_or_add(leg, _idle())
	row["down"].append(0)
	bang.call(Plan.at_of(leg).origin, 24.0)
	if row["down"].size() >= int(Plan.step_of(leg)["spits"]):
		_finish(leg, who)
	return true


static func _idle() -> Dictionary:
	return {"down": [], "left": 0.0, "wave": 0.0, "alone": 0.0, "sent": [], "trips": 0, "n": 0}


func _run(leg: int, delta: float) -> void:
	var row := boards[leg]
	var at := Plan.at_of(leg).origin
	var there := _up.keys().filter(func(id: int) -> bool: return Held.flat(_up[id], at) <= HOLD)
	row["alone"] = 0.0 if not there.is_empty() else row["alone"] + delta
	if row["alone"] > ALONE:
		Held.put_away(host, row["sent"])
		boards.erase(leg)
		return
	if row["left"] <= 0.0:
		return
	if there.is_empty():
		return  # It idles until somebody is back.
	row["left"] -= delta
	row["wave"] -= delta
	row["sent"] = row["sent"].filter(func(id: int) -> bool: return host._zombies.has(id))
	if row["left"] <= 0.0:
		_finish(leg, there[0])
		return
	if row["wave"] <= 0.0 and row["sent"].size() < WAVE_MOST and row["left"] > 6.0:
		# One at a time, so that nobody sees a slow frame.
		if _send(leg, row):
			row["n"] += 1
			row["wave"] = WAVE / float(1 + there.size()) if row["n"] % 3 else WAVE


func _send(leg: int, row: Dictionary) -> bool:
	var ways: Array = Plan.step_of(leg)["ways"]
	var spot := Plan.way_in(ways[(row["n"] * 2) % ways.size()]) + Vector3.UP * 0.08
	if not Held.has_room(host, spot):
		return false
	var kind := Zombie.Kind.RUNNER if row["n"] % 4 == 3 else Zombie.Kind.WALKER
	var zombie := Held.raise(host, spot, kind, spot)
	zombie.set_meta(&"on_guard", true)
	zombie.wits = null  # They come for whoever stands by the noise, seen or not.
	zombie.chase_speed = PACE[kind]
	zombie.notice_range = 70.0
	zombie.lose_range = 90.0
	zombie.home = zone.to_global(Plan.at_of(leg).origin)
	zombie.home_range = HOLD
	row["sent"].append(zombie.arena_id)
	return true


## Until the fan has run, nobody who is after what lies behind it can stay there.
func _smother() -> void:
	for who: int in _up:
		for leg: int in holders:
			if holders[leg].has(who) and is_bad(leg, _up[who]):
				choke.call(who, AIR)


## Whether the air at `spot` is still bad for somebody who is at this step.
static func is_bad(leg: int, spot: Vector3) -> bool:
	for step in range(leg % Plan.STEPS, Plan.count_of(leg / Plan.STEPS)):
		var air: Array = Plan.MISSIONS[leg / Plan.STEPS]["steps"][step].get("air", [])
		if not air.is_empty():
			var at := Plan.frame_of(air[0]).origin
			return absf(spot.y - at.y) < TALL and Held.flat(spot, at) < float(air[1])
	return false


# Those who wait

func _tend(leg: int) -> void:
	var step := Plan.step_of(leg)
	var at := Plan.at_of(leg).origin
	var gap := INF
	for who: int in holders[leg]:
		if _spots.has(who) and absf(_spots[who].y - at.y) < 14.0:
			gap = minf(gap, Held.flat(_spots[who], at))
	var wake: float = step.get("wake", WAKE)
	if not guards.has(leg):
		if gap > wake:
			return
		guards[leg] = (step["guards"] as Array).map(func(_row: Array) -> Dictionary: return {"id": 0, "share": 1.0, "dead": false})
	var rows := guards[leg]
	for row: Dictionary in rows:
		if row["id"] == 0:
			continue
		var body: Node = host._zombies.get(row["id"])
		if body == null:
			row["dead"] = true
			row["id"] = 0
		else:
			row["share"] = clampf(body.health / body.full_health, 0.05, 1.0)
	if rows.all(func(row: Dictionary) -> bool: return row["dead"]):
		if step["do"] == Do.CLEAR:
			_finish(leg, holders[leg].keys()[0])
		return
	if gap > maxf(SLEEP, wake + 30.0):
		for row: Dictionary in rows:
			if row["id"] != 0:
				Held.put_away(host, [row["id"]])
				row["id"] = 0
	elif gap < wake:
		for i in rows.size():
			if rows[i]["id"] == 0 and not rows[i]["dead"]:
				_raise(leg, i)
				return  # One at a time.


func _raise(leg: int, i: int) -> void:
	var step := Plan.step_of(leg)
	var who: Array = step["guards"][i]
	var frame := Plan.frame_of(who[1])
	if not Held.has_room(host, frame.origin):
		return
	_pass_on(who)
	var zombie := Held.raise(host, frame.origin + Vector3.UP * 0.05, who[0], frame.origin, Zombie.Variants.first_state(who[2]))
	if i == 0 and step.has("who"):
		zombie.full_health *= TOUGH.get(who[0], 1.0)
	zombie.health = zombie.full_health * guards[leg][i]["share"]
	zombie.rotation.y = frame.basis.get_euler().y
	_brief(zombie, frame.origin)
	guards[leg][i]["id"] = zombie.arena_id


## The number of an infected says who it was. The ones that are nobody of the kind asked for are left out.
func _pass_on(who: Array) -> void:
	var next := &"_next_zombie" if &"_next_zombie" in host else &"_next_id"
	for n in 40:
		if who[3] == "" or Zombie.look_for(who[0], host.get(next), who[2]) == Zombie.Humanoid.Look[who[3]]:
			return
		host.set(next, int(host.get(next)) + 1)


func _brief(zombie: CharacterBody3D, at: Vector3) -> void:
	zombie.set_meta(&"on_guard", true)
	zombie.home = zone.to_global(at)
	zombie.home_range = HOME


## Nobody is after them any more. Whoever is in the middle of a fight with them still is.
func _let_go(leg: int) -> void:
	_release(guards[leg].map(func(row: Dictionary) -> int: return row["id"]))
	guards.erase(leg)


## From here on they are like any others, and go to sleep with their pack.
func _release(ids: Array) -> void:
	for id: int in ids:
		if not host._zombies.has(id):
			continue
		if host._zombies[id]._chasing:
			host._zombies[id].remove_meta(&"on_guard")
		else:
			Held.put_away(host, [id])


# Between games

## For everyone: [the panels: [leg, which levers are down, seconds it has left to run, how often it tripped],
## who waits: [leg, [[who of the infected it is, 1 if down]]], who is where: [leg, who]].
func pack() -> Array:
	return [
		boards.keys().map(func(leg: int) -> Array: return [leg, boards[leg]["down"].duplicate(), snappedf(maxf(boards[leg]["left"], 0.0), 0.1), boards[leg]["trips"]]),
		guards.keys().map(func(leg: int) -> Array: return [leg, guards[leg].map(func(row: Dictionary) -> Array: return [row["id"], int(row["dead"])])]),
		holders.keys().slice(0, MANY).map(func(leg: int) -> Array: return [leg, holders[leg].keys()]),
	]


## The same as another game told it, without anything that makes no sense, or [].
static func checked(told: Variant) -> Array:
	if told is not Array or (told as Array).size() != 3 or not (told as Array).all(func(part: Variant) -> bool: return part is Array):
		return []
	var out: Array = [[], [], checked_done(told[2])]
	for each: Variant in (told[0] as Array).slice(0, MANY):
		if each is Array and (each as Array).size() == 4 and _leg_in(each) and each[1] is Array and ClanPass.number(each[2]) and ClanPass.number(each[3]):
			out[0].append([int(each[0]), _whole(each[1], 8), clampf(float(each[2]), 0.0, 600.0), int(each[3])])
	for each: Variant in (told[1] as Array).slice(0, MANY):
		if each is Array and (each as Array).size() == 2 and _leg_in(each) and each[1] is Array:
			var rows: Array = []
			for row: Variant in (each[1] as Array).slice(0, 12):
				if row is Array and (row as Array).size() == 2 and (row as Array).all(ClanPass.number):
					rows.append([int(row[0]), int(row[1])])
			out[1].append([int(each[0]), rows])
	return out


## [leg, who], of what is held as of what is done.
static func checked_done(told: Variant) -> Array:
	var clean: Array = []
	if told is Array:
		for each: Variant in (told as Array).slice(0, MANY):
			if each is Array and (each as Array).size() == 2 and _leg_in(each) and each[1] is Array:
				clean.append([int(each[0]), _whole(each[1], 64)])
	return clean


static func _leg_in(row: Array) -> bool:
	return ClanPass.number(row[0]) and Plan.is_leg(int(row[0]))


static func _whole(told: Array, most: int) -> Array:
	return told.slice(0, most).filter(ClanPass.number).map(func(id: Variant) -> int: return int(id))


## The world has a new keeper: carry on from what the last one said. The others say again where they are.
func adopt(told: Array) -> void:
	forget()
	_grace = GRACE
	if told.is_empty():
		return
	for each: Array in told[0]:
		var row := _idle()
		row.merge({"down": each[1].duplicate(), "left": each[2], "trips": each[3], "wave": WAVE}, true)
		boards[each[0]] = row
	for each: Array in told[1]:
		var step := Plan.step_of(each[0])
		if not step.has("guards") or each[1].size() != step["guards"].size():
			continue
		var rows: Array = []
		for i: int in each[1].size():
			var id: int = each[1][i][0]
			var here: bool = host._zombies.has(id)
			rows.append({"id": id if here else 0, "share": 1.0, "dead": each[1][i][1] == 1})
			if here:
				var body: CharacterBody3D = host._zombies[id]
				if i == 0 and step.has("who"):
					# This game knew it as an ordinary one with the same share of its health left.
					body.full_health *= TOUGH.get(body.kind, 1.0)
					body.health *= TOUGH.get(body.kind, 1.0)
				_brief(body, Plan.frame_of(step["guards"][i][1]).origin)
		guards[each[0]] = rows


func forget() -> void:
	holders.clear()
	boards.clear()
	guards.clear()
	_done.clear()
	_said = []
