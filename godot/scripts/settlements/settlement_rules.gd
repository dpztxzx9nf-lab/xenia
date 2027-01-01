extends RefCounted
## How the small groups of settlement_plan.gd are doing, for a whole world: what they have left, the
## nights when infected come for them, and who of them has been hurt. Whoever runs that world's zombies
## has one of these, as with rescue_rules.gd. What they think of each player is standing.gd's.
##
## They look after themselves as well as they can: whoever can shoot does, from behind what they have
## put in the way. Left alone in a bad night that is not enough, and they lose part of what they have.
## They are never wiped out.

const Town := preload("res://scripts/settlements/settlement_plan.gd")
const Held := preload("res://scripts/coop/held_infected.gd")
const StandIn := preload("res://scripts/survivors/walk_net.gd").StandIn
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")

const THINK := 0.5
const NEAR := 170.0  # Somebody has to be this near for anything to go on there,
const STIRS := 110.0  # and this near for infected to be sent.
const SIGHT := 30.0  # From the front of their place. They shoot at what comes nearer.
const DRAIN := 100.0 / (3.5 * 3600.0)  # A full store lasts for so long.
const REACH := 3.6  # From the middle of the table.
const MOST_STOCKED := 12
const WALL := 100.0
const BITE := 0.045  # Of what a bite does to a person.
const MENDS := 0.8  # A second, when nothing is at it.
const LOSES := 25.0
const SHOT := 0.42
const SHOT_EVERY := Vector2(2.4, 3.6)
const MISSES := 0.25
const DOWN_FOR := 45.0
const NIGHT := Vector2(21.0, 4.5)
const REST := 2400.0
const FIRST := 60.0
const LASTS := 300.0
const RAISE_EVERY := 1.5
const MOST_OUT := 10

var host: Node  # As in held_infected.gd.
var zone: Node3D
var hour: Callable
var strike: Callable  # Of (zombie, how hard): a shot of theirs has hit.
var rows: Array[Dictionary] = []
var dice := RandomNumberGenerator.new()

var _think := 0.0
var _said: Array = []


func setup(world: Node, ground: Node3D, tells_hour: Callable, hits: Callable) -> void:
	host = world
	zone = ground
	hour = tells_hour
	strike = hits
	dice.randomize()
	forget()


func forget() -> void:
	for row in rows:
		if is_instance_valid(row["stand"]):
			row["stand"].queue_free()
	rows.clear()
	_said = []
	for i in Town.GROUPS.size():
		var stores: Array = []
		for k in (Town.GROUPS[i]["stores"] as Array).size():
			stores.append(dice.randf_range(22.0, 60.0))
		rows.append({"stores": stores, "trouble": false, "wall": WALL, "won": 0, "lost": 0, "out": [], "downs": (Town.GROUPS[i]["people"] as Array).map(func(_who: int) -> float: return 0.0),
			"due": [], "left": 0.0, "rest": FIRST, "raise": 0.0, "shots": [1.0, 2.0, 1.5], "foes": [], "stand": null})


## True if there is news. `spots` is where everybody is, in world metres.
func tick(delta: float, spots: Array) -> bool:
	_think -= delta
	if _think > 0.0:
		return false
	_think = THINK
	for i in rows.size():
		_mind(i, rows[i], spots)
	var told := pack()
	if told == _said:
		return false
	_said = told
	return true


func _mind(i: int, row: Dictionary, spots: Array) -> void:
	for k in row["stores"].size():
		row["stores"][k] = maxf(0.0, row["stores"][k] - DRAIN * THINK)
	for k in row["downs"].size():
		row["downs"][k] = maxf(0.0, row["downs"][k] - THINK)
	row["rest"] = maxf(0.0, row["rest"] - THINK)
	var front := Town.spot(i, "front")
	var gaps: Array = spots.map(func(spot: Vector3) -> float: return Held.flat(spot, front))
	var gap: float = gaps.min() if not gaps.is_empty() else INF
	if gap > NEAR:
		_stand_down(row)
		row["foes"] = []
		row["wall"] = WALL
		return
	_raise_stand(row, front)
	if not row["trouble"] and row["rest"] <= 0.0 and gap < STIRS and _is_night():
		start(i, gaps.filter(func(far: float) -> bool: return far < NEAR).size())
	if row["trouble"]:
		_press(i, row)
	row["foes"] = _foes(front)
	if row["foes"].is_empty():
		row["wall"] = minf(WALL, row["wall"] + MENDS * THINK)
	else:
		_shoot(i, row)


func _is_night() -> bool:
	var now: float = hour.call()
	return now > NIGHT.x or now < NIGHT.y


## Infected come down the road for them.
func start(i: int, hands := 1) -> void:
	var row := rows[i]
	row["trouble"] = true
	row["left"] = LASTS
	row["wall"] = WALL
	row["raise"] = 0.0
	row["due"] = []
	for k in mini(5 + hands * 2, MOST_OUT):
		row["due"].append(Zombie.Kind.RUNNER if k % 4 == 2 else Zombie.Kind.WALKER)


func _press(i: int, row: Dictionary) -> void:
	row["left"] -= THINK
	row["raise"] -= THINK
	row["out"] = row["out"].filter(func(id: int) -> bool: return host._zombies.has(id))
	if row["wall"] <= 0.0:
		for k in row["stores"].size():
			row["stores"][k] = maxf(0.0, row["stores"][k] - LOSES)
		_end(row, "lost")
	elif row["due"].is_empty() and row["out"].is_empty() or row["left"] <= 0.0:
		_end(row, "won")
	elif not row["due"].is_empty() and row["raise"] <= 0.0:
		# One at a time, so that nobody sees a slow frame.
		row["raise"] = RAISE_EVERY
		_raise(i, row)


func _end(row: Dictionary, how: String) -> void:
	row[how] += 1
	row["trouble"] = false
	row["rest"] = REST
	row["due"] = []
	row["wall"] = WALL * 0.6
	_release(row)


func _raise(i: int, row: Dictionary) -> void:
	var frame := Town.frame_of(i)
	var spot := frame * Vector3(dice.randf_range(-16.0, 26.0), 0.0, dice.randf_range(34.0, 46.0))
	spot.y = Places.height_at(spot.x, spot.z) + 0.12
	if not Held.has_room(host, spot):
		return
	var kind: int = row["due"][-1]
	var zombie := Held.raise(host, spot, kind, spot)
	row["due"].pop_back()
	_brief(i, zombie)
	row["out"].append(zombie.arena_id)


func _brief(i: int, zombie: CharacterBody3D) -> void:
	zombie.set_meta(&"on_guard", true)
	zombie.wits = null  # They know where these people are.
	zombie.notice_range = 80.0
	zombie.lose_range = 110.0
	zombie.home = zone.to_global(Town.spot(i, "front"))
	zombie.home_range = 12.0


## From here on they are like any others, and go to sleep with their pack.
func _release(row: Dictionary) -> void:
	for id: int in row["out"]:
		if host._zombies.has(id):
			host._zombies[id].remove_meta(&"on_guard")
	row["out"] = []


## Nobody is there to see it, so nothing happens there.
func _stand_down(row: Dictionary) -> void:
	if row["trouble"]:
		row["trouble"] = false
		row["due"] = []
		row["rest"] = FIRST
		Held.put_away(host, row["out"])
		row["out"] = []
	if is_instance_valid(row["stand"]):
		row["stand"].queue_free()
	row["stand"] = null


## Something for the infected to claw at, before what keeps them out.
func _raise_stand(row: Dictionary, front: Vector3) -> void:
	if is_instance_valid(row["stand"]):
		return
	var made := StandIn.new()
	made.bitten = func(_who: int, harm: float) -> void: row["wall"] = maxf(0.0, row["wall"] - harm * BITE)
	zone.add_child(made)
	made.position = front
	row["stand"] = made


## Whom else the infected may go after: only those that are close already.
func prey() -> Array[Node3D]:
	var found: Array[Node3D] = []
	for row in rows:
		if is_instance_valid(row["stand"]) and (row["trouble"] or not row["foes"].is_empty()):
			found.append(row["stand"])
	return found


func _foes(front: Vector3) -> Array:
	var found: Array = []
	for zombie: Variant in host._zombies.values():
		if is_instance_valid(zombie) and not zombie.dead and not zombie.asleep:
			var gap := Held.flat(zone.to_local(zombie.global_position), front)
			if gap < SIGHT:
				found.append([gap, zombie])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return found.map(func(each: Array) -> Node3D: return each[1])


func _shoot(i: int, row: Dictionary) -> void:
	var group := Town.GROUPS[i]
	for k in (group["guns"] as Array).size():
		row["shots"][k] -= THINK
		if row["shots"][k] > 0.0 or row["downs"][(group["people"] as Array).find(group["guns"][k])] > 0.0:
			continue
		row["shots"][k] = dice.randf_range(SHOT_EVERY.x, SHOT_EVERY.y)
		var foe := in_sight(zone, zone.to_global(Town.frame_of(i) * (group["posts"][k] as Vector3)), row["foes"])
		if foe and dice.randf() > MISSES:
			strike.call(foe, SHOT)


## The first of them that can be shot at from a post, in the scene.
static func in_sight(ground: Node3D, post: Vector3, foes: Array) -> Node3D:
	var eye := post + Vector3.UP * 1.5
	for foe: Variant in foes.slice(0, 5):
		if not is_instance_valid(foe) or foe.dead:
			continue
		var ask := PhysicsRayQueryParameters3D.create(eye, chest(foe), 1)
		ask.exclude = [foe.get_rid()]
		if ground.get_world_3d().direct_space_state.intersect_ray(ask).is_empty():
			return foe
	return null


static func chest(zombie: Node3D) -> Vector3:
	return zombie.global_position + Vector3.UP * (0.3 if zombie.crawling else 1.15)


# What players do

## Somebody at `spot`, in world metres, puts something on their table.
func give(i: int, store: int, what: String, spot: Vector3, slack := 0.0) -> bool:
	if i < 0 or i >= rows.size() or store < 0 or store >= rows[i]["stores"].size():
		return false
	var worth := float((Town.GROUPS[i]["stores"][store]["takes"] as Dictionary).get(what, 0.0))
	if worth <= 0.0 or rows[i]["stores"][store] >= Town.FULL or spot.distance_to(Town.spot(i, "table")) > REACH + slack:
		return false
	rows[i]["stores"][store] = minf(100.0, rows[i]["stores"][store] + worth)
	return true


## What was traded to them goes into the store as well, `count` of it. More than they can use is no
## reason to turn it down, because it is theirs already.
func stock(i: int, store: int, what: String, count: int, spot: Vector3, slack := 0.0) -> bool:
	if i < 0 or i >= rows.size() or store < 0 or store >= rows[i]["stores"].size() or spot.distance_to(Town.spot(i, "table")) > REACH + slack:
		return false
	var worth := float((Town.GROUPS[i]["stores"][store]["takes"] as Dictionary).get(what, 0.0)) * clampi(count, 0, MOST_STOCKED)
	if worth <= 0.0:
		return false
	rows[i]["stores"][store] = minf(100.0, rows[i]["stores"][store] + worth)
	return true


## One of them was shot. They lie there for a while, and the others see to them.
func hurt(i: int, k: int, spot: Vector3) -> bool:
	if i < 0 or i >= rows.size() or k < 0 or k >= rows[i]["downs"].size() or Held.flat(spot, Town.spot(i, "front")) > 400.0:
		return false
	rows[i]["downs"][k] = DOWN_FOR
	return true


## The same three as they come over the line.
func asked(data: Dictionary, spot: Vector3, slack: float) -> bool:
	if not Town.number(data.get("i")):
		return false
	match data.get("do"):
		"give":
			return ClanPass.number(data.get("store")) and data.get("what") is String and give(int(data["i"]), int(data["store"]), data["what"], spot, slack)
		"stock":
			return ClanPass.number(data.get("store")) and ClanPass.number(data.get("count")) and data.get("what") is String and stock(int(data["i"]), int(data["store"]), data["what"], int(data["count"]), spot, slack)
		"hurt":
			return ClanPass.number(data.get("k")) and hurt(int(data["i"]), int(data["k"]), spot)
	return false


# Between games

## [stores, trouble, wall, won, lost, ids of those who came, who is down], for each group.
func pack() -> Array:
	return rows.map(func(row: Dictionary) -> Array:
		return [row["stores"].map(func(much: float) -> int: return roundi(much)), int(row["trouble"]), ceili(row["wall"] / 5.0) * 5, row["won"], row["lost"], row["out"].duplicate(), row["downs"].map(func(left: float) -> int: return int(left > 0.0))])


static func checked(told: Variant) -> Array:
	var clean: Array = []
	if told is not Array:
		return clean
	for i in mini(told.size(), Town.GROUPS.size()):
		var row: Variant = told[i]
		if row is not Array or row.size() != 7 or not _numbers(row[0], Town.GROUPS[i]["stores"].size()) or not _numbers(row.slice(1, 5), 4) or not _numbers(row[6], Town.GROUPS[i]["people"].size()) or row[5] is not Array:
			return []
		clean.append([row[0].map(func(n: Variant) -> int: return clampi(int(n), 0, 100)), clampi(int(row[1]), 0, 1), clampi(int(row[2]), 0, 100), int(row[3]), int(row[4]), (row[5] as Array).slice(0, 16).filter(ClanPass.number).map(func(id: Variant) -> int: return int(id)), row[6].map(func(n: Variant) -> int: return clampi(int(n), 0, 1))])
	return clean


static func _numbers(told: Variant, count: int) -> bool:
	return told is Array and told.size() == count and told.all(ClanPass.number)


## The world has a new keeper, or a player who was alone comes back: carry on from what was said last.
func adopt(told: Array) -> void:
	forget()
	for i in mini(told.size(), rows.size()):
		var row := rows[i]
		row["stores"] = told[i][0].map(func(n: int) -> float: return float(n))
		row["wall"] = float(told[i][2])
		row["won"] = told[i][3]
		row["lost"] = told[i][4]
		row["downs"] = told[i][6].map(func(n: int) -> float: return n * DOWN_FOR)
		row["out"] = told[i][5].filter(func(id: int) -> bool: return host._zombies.has(id))
		row["trouble"] = told[i][1] == 1
		row["left"] = LASTS if row["trouble"] else 0.0
		for id: int in row["out"]:
			_brief(i, host._zombies[id])
