extends Node3D
## The people who live at one base, as everybody near it sees them. What each of them is about follows
## from who they are, what has been built and the clock of the world, so every game shows much the
## same without a word being sent, also while the owner of the base is away. The yard is felt out by
## yard_paths.gd and they walk through it, in at doors and round what stands there.

const People := preload("res://scripts/survivors/survivor_people.gd")
const Folk := preload("res://scripts/survivors/folk_body.gd")
const Paths := preload("res://scripts/survivors/yard_paths.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Rooms := preload("res://scripts/player_bases/player_base_rooms.gd")
const Look := preload("res://scripts/player_bases/player_base_mesh.gd")
const Household := preload("res://scripts/survivors/household.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Trade := People.Trade

const SHOWN := 85.0
const GONE := 105.0
const SPELL := 80.0  # Seconds that somebody stays with a thing.
const PACE := 1.35
const HURRY := 4.8
const BEDROLL := Vector3(-3.1, 0.0, 3.1)  # For the first who comes, before there is a bunkhouse.
const LYING := "LayToIdle"
const ELBOWS := 0.75  # Metres between two who hide.
const ON_BED := Vector3(-0.16, 0.03, 0)  # From the middle of it, for the head to be on the pillow.

const LIES_FOR := 60.0  # Seconds that one of the dead is still there.
const POSTS: Array[int] = [2, 4]  # The sections beside the gate, where guards look over the wall.
const EYES := 1.05  # How far below the top of the wall they stand.
const CLIMBS := 1.5  # Metres a second.
const GUN := "bolt"
const SEES := 36.0
const SHOT_EVERY := Vector2(2.3, 3.4)
const SHOT := 0.42  # A guard gets one infected in about twenty seconds. The rest is up to the player.
const MISSES := 0.25

## What there is to do at a station: how far in front of it, what they do, and whose work it is.
const WORK := {
	"generator": [1.35, "Fixing_Kneeling", Trade.MECHANIC], "garage": [1.0, "Fixing_Kneeling", Trade.MECHANIC],
	"turret": [1.3, "Fixing_Kneeling", Trade.MECHANIC], "gunsmith": [0.95, "Interact", Trade.GUARD],
	"armory": [0.1, "Interact", Trade.GUARD], "garden": [1.75, "Farm_Harvest", Trade.MEDIC],
	"greenhouse": [0.2, "Farm_Watering", Trade.MEDIC], "water": [1.5, "Interact", -1],
}


class Resident extends RefCounted:
	var number := 0
	var folk := Folk.new()
	var spell := -1
	var task: Dictionary = {}
	var way := PackedVector3Array()
	var step := 0
	var there := false
	var settled := 0.0  # How far they are into what they came for, 0 to 1.
	var looks_at := Vector3.INF
	var chats := 0.0
	var row: Array = []  # As in household.gd.
	var foe: Node3D
	var looks := 0.0
	var shot := 1.5


var base: Node3D
var life: Node3D
var people: Dictionary[int, Resident] = {}
var _paths := Paths.new()
var _tasks: Array[Dictionary] = []
var _built := "-"
var _again := 0.0
var _roll: Node3D
var _perches: Node3D
var _dead: Array[Array] = []  # [body, seconds]


func setup(manager: Node3D, home: Node3D) -> void:
	life = manager
	base = home
	name = "CampLife"


func _exit_tree() -> void:
	people.clear()


## Somebody has just come in through the gate and stays: they go on from where they stand.
func welcome(number: int, at: Vector3, yaw: float) -> void:
	_put(number, at, yaw)
	people[number].folk.says(People.line(People.HOME, number))


func tick(delta: float) -> void:
	var gap: float = life.here().distance_to(base.core_at())
	var live: bool = base._planted and not base.folk.is_empty() and is_instance_valid(base._root) and gap < (GONE if not people.is_empty() else SHOWN)
	visible = live
	for each: Array in _dead.duplicate():
		each[1] -= delta
		if each[1] <= 0.0 or not live:
			each[0].queue_free()
			_dead.erase(each)
	if not live:
		for number: int in people.keys():
			_drop(number)
		return
	_survey(delta)
	_show_roll()
	var here := {}
	for row: Array in base.folk:
		here[int(row[0])] = true
	for number: int in people.keys():
		if not here.has(number):
			_drop(number, true)
	if not _paths.ready:
		for each: Resident in people.values():
			each.folk.hold(delta, 0.0, false)
		return
	var clock: float = life.clock()
	var taken: Array[int] = []
	for i in base.folk.size():
		_mind(delta, base.folk[i], i, clock, taken)


# What is there

func _survey(delta: float) -> void:
	_again -= delta
	if _again <= 0.0:
		_again = 1.0
		var now := str([base.core_at(), base._yaw, base._bays, base.walls_tier, base.fitted, base._root.get_instance_id(), base.folk.any(_guards)])
		if now != _built:
			_built = now
			_raise_perches()
			_paths.start(life.zone, base.core_at(), base._yaw)
	if _paths.feel():
		_list_tasks()
		for each: Resident in people.values():
			each.spell = -1


func _spot(local: Vector3) -> Vector3:
	return base.core_at() + local.rotated(Vector3.UP, base._yaw)


func _add_task(kind: String, stand: Vector3, look: Vector3, clip: String, trade := -1, exact := Vector3.INF) -> void:
	var at := _paths.stand(stand)
	if at.is_finite():
		_tasks.append({"kind": kind, "at": at, "look": look, "clip": clip, "trade": trade, "exact": exact})


func _list_tasks() -> void:
	_tasks.clear()
	for i in Catalog.BAYS:
		var held: Dictionary = base.bay_of(i)
		var kind := String(held.get("kind", ""))
		var turn := Catalog.bay_turn(i)
		var middle: Vector3 = base.bay_spot(i)
		var front := func(x: float, z: float) -> Vector3: return middle + Vector3(x, 0, z).rotated(Vector3.UP, turn + base._yaw)
		if WORK.has(kind):
			_add_task(kind, front.call(0.0, WORK[kind][0]), middle, WORK[kind][1], WORK[kind][2])
		elif kind == "bunkhouse":
			for seat: float in Rooms.BENCH_SEATS:
				var on: Vector3 = front.call(seat, Rooms.BENCH.z)
				_add_task("bench", front.call(seat, Rooms.BENCH.z + 0.7), front.call(seat, 9.0), "Sitting_Idle_Loop", -1, on)
	if base.walls_tier > 0:
		for x: float in [-2.6, 2.6]:
			_add_task("gate", _spot(Vector3(x, 0, 11.4)), _spot(Vector3(x * 0.6, 0, 40.0)), "Idle_FoldArms_Loop", Trade.GUARD)
	for side: float in [-1.0, 1.0]:
		_add_task("yard", _spot(Vector3(side * 1.1, 0, 1.7)), _spot(Vector3(-side * 1.1, 0, 1.7)), "Idle_Talking_Loop" if side > 0.0 else "Idle_FoldArms_Loop")
	_add_task("yard", _spot(Vector3(0.0, 0, 7.5)), _spot(Vector3(0, 0, -4.0)), "")


## Where the one who came as number `i` sleeps: [where to stand up, the bed, which way the head is].
func bed_of(i: int) -> Array:
	if i == 0:
		var roll := _spot(BEDROLL)
		roll.y = _paths.stand(roll, 2.4).y if _paths.stand(roll, 2.4).is_finite() else base.core_at().y
		return [roll + Vector3(0, 0, 0.9).rotated(Vector3.UP, base._yaw), roll + Vector3.UP * 0.1, base._yaw + PI * 0.5]
	var bay: int = base._bay_with("bunkhouse")
	if bay < 0:
		return []
	var beds := Rooms.beds(int(base.bay_of(bay)["tier"]))
	if i - 1 >= beds.size():
		return []
	var turn: float = Catalog.bay_turn(bay) + base._yaw
	var middle: Vector3 = base.bay_spot(bay)
	return [middle + (beds[i - 1][0] as Vector3).rotated(Vector3.UP, turn), middle + (beds[i - 1][1] as Vector3).rotated(Vector3.UP, turn), turn + float(beds[i - 1][2])]


## Whoever has the bunk over somebody else's gets up on the same side of it, so they go a step further
## when both hide in there.
func _apart(number: int, wish: Vector3, at: Vector3) -> Vector3:
	var others: Array = people.keys().filter(func(who: int) -> bool: return who != number and people[who].task.get("kind") == "hide").map(func(who: int) -> Vector3: return people[who].task["at"])
	var clear := func(spot: Vector3) -> bool: return others.all(func(other: Vector3) -> bool: return other.distance_to(spot) > ELBOWS)
	if clear.call(at):
		return at
	var bay: int = base._bay_with("bunkhouse")
	var room := Transform3D(Basis(Vector3.UP, Catalog.bay_turn(bay) + base._yaw), base.bay_spot(bay)).affine_inverse() if bay >= 0 else Transform3D.IDENTITY
	for far: float in [0.9, 1.3, 1.8, 2.4]:
		for turn in 8:
			var spot := _paths.stand(wish + Vector3(far, 0, 0).rotated(Vector3.UP, turn * TAU / 8.0), 0.4)
			var inside := room * spot
			if spot.is_finite() and clear.call(spot) and (bay < 0 or maxf(absf(inside.x), absf(inside.z)) < Rooms.HALF - 0.3):
				return spot
	return at


func _show_roll() -> void:
	if _roll == null:
		_roll = Look.raise_bedroll()
		add_child(_roll)
	if _paths.ready:
		var bed := bed_of(0)
		_roll.position = bed[1] - Vector3.UP * 0.1
		_roll.rotation.y = bed[2]
	_roll.visible = _paths.ready


static func _guards(row: Array) -> bool:
	return int(People.of(row[0])["trade"]) == Trade.GUARD


## Where a guard stands in an attack: [on the ground, up there, what they look at], or nothing.
func _post(k: int) -> Array:
	if k >= POSTS.size() or base.walls_tier <= 0:
		return []
	var section := POSTS[k]
	var out := Catalog.section_out(section).rotated(Vector3.UP, base._yaw)
	var wall: Vector3 = base.part_spot("w%d" % section)
	var deck: float = base.deck_top(section)
	var up := wall - out * (Look.wall_thickness(base.walls_tier) * 0.5 + 0.62)
	up.y = deck if is_finite(deck) else base.wall_top(section) - EYES
	return [wall - out * 2.1, up, wall + out * 30.0]


## Something to stand on, unless there is a walkway.
func _raise_perches() -> void:
	if _perches:
		_perches.queue_free()
	_perches = Node3D.new()
	add_child(_perches)
	if not base.folk.any(_guards):
		return
	for k in POSTS.size():
		var post := _post(k)
		if post.is_empty() or is_finite(base.deck_top(POSTS[k])):
			continue
		var foot: float = Places.height_at(post[1].x, post[1].z)
		var perch := Look.raise_perch(snappedf(post[1].y - foot, 0.05))
		perch.position = Vector3(post[1].x, foot, post[1].z)
		perch.rotation.y = base._yaw + POSTS[k] / 7 * PI * 0.5
		_perches.add_child(perch)


# What they do

func _asleep(number: int, i: int) -> bool:
	var hour: float = life.hour()
	var late := 22.0 + float(number % 5) * 0.25
	# One who stands guard is up for half of the night.
	if int(People.of(number)["trade"]) == Trade.GUARD and i % 2 == 0:
		late = 1.5
		return hour > late and hour < 8.5
	return hour > late or hour < 6.0 + float(number % 4) * 0.3


func _mind(delta: float, row: Array, i: int, clock: float, taken: Array[int]) -> void:
	var number := int(row[0])
	var spell := int(floor((clock + number % 97) / SPELL)) * 4
	var alarm: bool = base.embattled
	if alarm:
		spell += 1
	elif _asleep(number, i):
		spell = -2
	var fresh := not people.has(number)
	if fresh:
		_put(number, Vector3.INF, 0.0)
	var each := people[number]
	each.row = row
	if row[Household.HEALTH] <= 0.0:
		if fresh:
			var bed := bed_of(i)
			each.folk.position = _paths.stand(bed[0], 2.4) if not bed.is_empty() and _paths.stand(bed[0], 2.4).is_finite() else base.core_at() + Vector3(0, 0, 2)
		each.folk.arm("")
		if not each.folk.down:
			each.folk.set_down(true)
			each.folk.says(People.line(People.FALLS, number))
			each.spell = -9
		each.folk.hold(delta, 0.0, false)
		return
	if each.folk.down:
		each.folk.set_down(false)
		each.folk.says(People.line(People.RISES, number))
	if each.spell != spell:
		each.spell = spell
		var chosen := _choose(number, i, spell, alarm, taken)
		if each.task.is_empty() or chosen["at"] != each.task["at"] or chosen["kind"] != each.task["kind"]:
			each.task = chosen
			each.there = false
			each.settled = 0.0
			if fresh:
				each.folk.position = chosen["at"]
			each.way = _paths.way(each.folk.position, chosen["at"])
			each.step = 0
	taken.append(int(each.task.get("i", -1)))
	_walk(delta, each, HURRY if alarm else PACE)


func _choose(number: int, i: int, spell: int, alarm: bool, taken: Array[int]) -> Dictionary:
	var bed := bed_of(i)
	var trade := int(People.of(number)["trade"])
	if alarm and trade == Trade.GUARD:
		var post := _post(base.folk.slice(0, i).filter(_guards).size())
		var foot := _paths.stand(post[0], 2.4) if not post.is_empty() else Vector3.INF
		if foot.is_finite():
			return {"kind": "post", "at": foot, "exact": post[1], "clip": "", "look": post[2], "i": -1}
	if spell == -2 or alarm:
		var kind := "bed" if spell == -2 else "hide"
		if not bed.is_empty():
			var at := _paths.stand(bed[0], 2.4)
			if kind == "hide" and at.is_finite():
				at = _apart(number, bed[0], at)
			if at.is_finite():
				return {"kind": kind, "at": at, "exact": bed[1] + ON_BED.rotated(Vector3.UP, bed[2]) if kind == "bed" else Vector3.INF, "turn": bed[2] + PI * 0.5, "clip": LYING if kind == "bed" else "Crouch_Idle_Loop", "look": base.core_at(), "i": -1}
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([number, spell])
	if trade == Trade.MECHANIC and not base.wear.is_empty() and Household.able(people[number].row):
		# What is worn comes first. household.gd does the sums.
		var broken: Vector3 = base.part_spot(Household.worst(base))
		var beside := _paths.stand(broken.move_toward(base.core_at(), 1.6), 3.5)
		if beside.is_finite():
			return {"kind": "repair", "at": beside, "exact": Vector3.INF, "clip": "Fixing_Kneeling", "look": broken, "i": -1}
	var own := dice.randf() < 0.6
	var free: Array[int] = []
	for n in _tasks.size():
		if n not in taken and (not own or _tasks[n]["trade"] == trade):
			free.append(n)
	if free.is_empty():
		for n in _tasks.size():
			if n not in taken:
				free.append(n)
	if free.is_empty():
		var at := _paths.stand(_spot(Vector3(1.8 - i * 0.7, 0, 8.6)), 4.0)
		return {"kind": "yard", "at": at if at.is_finite() else base.core_at(), "exact": Vector3.INF, "clip": "", "look": base.core_at(), "i": -1}
	var n := free[dice.randi_range(0, free.size() - 1)]
	return _tasks[n].merged({"i": n})


func _walk(delta: float, each: Resident, hurry: float) -> void:
	var folk := each.folk
	var gap: float = folk.position.distance_to(life.here())
	folk.thin_out(gap)
	each.chats = maxf(0.0, each.chats - delta)
	var task := each.task
	if task["kind"] == "post" and each.there:
		_stand_guard(delta, each)
		return
	each.folk.arm("")
	if not each.there and each.chats <= 0.0:
		while each.step < each.way.size() and _flat(each.way[each.step], folk.position) < 0.2:
			each.step += 1
		var goal: Vector3 = each.way[each.step] if each.step < each.way.size() else task["at"]
		var out := (goal - folk.position).slide(Vector3.UP)
		if each.step >= each.way.size() and out.length() < 0.2:
			each.there = true
		else:
			var move := minf(hurry * delta, out.length())
			folk.position += out.normalized() * move
			folk.position.y = lerpf(folk.position.y, goal.y, 1.0 - exp(-7.0 * delta))
			_turn(folk, out, delta)
			folk.hold(delta, hurry, false)
			return
	if each.chats > 0.0:
		_turn(folk, life.here() - folk.position, delta)
		folk.hold(delta, 0.0, false, true, "" if not each.there or task["clip"] in ["", "Sitting_Idle_Loop", LYING, "Crouch_Idle_Loop"] else "Idle_Talking_Loop")
		if each.there and task["clip"] in ["Sitting_Idle_Loop", LYING]:
			folk.hold(0.0, 0.0, false, true, task["clip"], task["clip"] == LYING, 0.0 if task["clip"] == LYING else 1.0)
		return
	each.settled = minf(1.0, each.settled + delta * 1.4)
	var exact: Vector3 = task.get("exact", Vector3.INF)
	if exact.is_finite():
		folk.position = folk.position.lerp(exact, 1.0 - exp(-5.0 * delta))
	if task["kind"] == "bed":
		folk.rotation.y = lerp_angle(folk.rotation.y, task["turn"], 1.0 - exp(-6.0 * delta))
		folk.hold(delta, 0.0, false, true, LYING, true, 0.0)
	else:
		_turn(folk, task["look"] - folk.position, delta)
		folk.hold(delta, 0.0, task["clip"] == "Crouch_Idle_Loop", true, task["clip"])


## Up onto the planks, and then a shot at whoever is nearest, now and again. Every game sees its own
## shots. Only those in the owner's game count.
func _stand_guard(delta: float, each: Resident) -> void:
	var folk := each.folk
	var up: Vector3 = each.task["exact"]
	if absf(folk.position.y - up.y) > 0.02:
		folk.position.y = move_toward(folk.position.y, up.y, CLIMBS * delta)
		folk.position = folk.position.lerp(Vector3(up.x, folk.position.y, up.z) - (each.task["look"] - up).normalized() * 0.75, 1.0 - exp(-5.0 * delta))
		_turn(folk, up - folk.position, delta)
		folk.hold(delta, 0.0, false, true, "Idle_Talking_Loop")
		return
	folk.position = folk.position.move_toward(up, CLIMBS * delta)
	folk.arm(GUN)
	var eye := folk.global_position + Vector3.UP * 1.5
	# They lean out over the edge, so whoever claws at the foot of the wall is not safe from them.
	var over: Vector3 = eye + (each.task["look"] - up).slide(Vector3.UP).normalized() * 1.0
	each.looks -= delta
	if each.looks <= 0.0 or not is_instance_valid(each.foe) or each.foe.dead:
		each.looks = 0.5
		each.foe = _nearest_foe(over)
	each.shot -= delta
	var pitch := 0.0
	if each.foe:
		var way := _chest(each.foe) - eye
		_turn(folk, way, delta)
		pitch = atan2(way.y, Vector2(way.x, way.z).length())
	else:
		_turn(folk, each.task["look"] - folk.position, delta)
	folk.aim(delta, pitch)
	if each.foe and each.shot <= 0.0 and Household.able(each.row):
		each.shot = randf_range(SHOT_EVERY.x, SHOT_EVERY.y)
		var hit := randf() > MISSES
		folk.shoot(_chest(each.foe) + (Vector3.ZERO if hit else Vector3(randf_range(-0.6, 0.6), -0.9, randf_range(-0.6, 0.6))))
		if hit and base.has_method(&"shoot_for_base"):
			base.shoot_for_base(each.foe, SHOT, false)


static func _chest(zombie: Node3D) -> Vector3:
	return zombie.global_position + Vector3.UP * (0.3 if zombie.crawling else 1.15)


func _nearest_foe(eye: Vector3) -> Node3D:
	var found: Array = []
	for zombie: Variant in life.world._zombies.values():
		if is_instance_valid(zombie) and not zombie.dead and not zombie.asleep and zombie.global_position.distance_to(eye) < SEES:
			found.append(zombie)
	found.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
	for zombie: Node3D in found.slice(0, 4):
		var ask := PhysicsRayQueryParameters3D.create(eye, _chest(zombie), 1)
		if zombie is CollisionObject3D:
			ask.exclude = [zombie.get_rid()]
		if get_world_3d().direct_space_state.intersect_ray(ask).is_empty():
			return zombie
	return null


func _turn(folk: Node3D, out: Vector3, delta: float) -> void:
	if Vector2(out.x, out.z).length() > 0.05:
		folk.rotation.y = lerp_angle(folk.rotation.y, atan2(-out.x, -out.z), 1.0 - exp(-7.0 * delta))


## Spoken to by somebody who stands before them.
func chat(number: int) -> void:
	var each: Resident = people.get(number)
	if each == null:
		return
	each.chats = 4.5
	life.chats += 1
	var from := People.DAY
	if base.embattled:
		from = People.ALARM
	elif each.row.size() > 2 and each.row[Household.FED] < 20.0:
		from = People.HUNGRY
	elif life.hour() > 20.5 or life.hour() < 5.5:
		from = People.NIGHT
	each.folk.says(People.line(from, number + life.chats))


func _put(number: int, at: Vector3, yaw: float) -> void:
	if people.has(number):
		return
	var each := Resident.new()
	each.number = number
	each.folk.setup(number)
	add_child(each.folk)
	each.folk.add_to_group(&"base_folk")
	if at.is_finite():
		each.folk.position = at
		each.folk.rotation.y = yaw
	people[number] = each


func _drop(number: int, lost := false) -> void:
	var folk := people[number].folk
	if lost and folk.down:
		_dead.append([folk, LIES_FOR])
		folk.remove_from_group(&"base_folk")
	else:
		folk.queue_free()
	people.erase(number)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
