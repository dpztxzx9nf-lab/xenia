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
const Trade := People.Trade

const SHOWN := 85.0
const GONE := 105.0
const SPELL := 80.0  # Seconds that somebody stays with a thing.
const PACE := 1.35
const HURRY := 4.8
const BEDROLL := Vector3(-3.1, 0.0, 3.1)  # For the first who comes, before there is a bunkhouse.
const LYING := "LayToIdle"
const ON_BED := Vector3(-0.16, 0.03, 0)  # From the middle of it, for the head to be on the pillow.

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


var base: Node3D
var life: Node3D
var people: Dictionary[int, Resident] = {}
var _paths := Paths.new()
var _tasks: Array[Dictionary] = []
var _built := "-"
var _again := 0.0
var _roll: Node3D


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
			_drop(number)
	if not _paths.ready:
		for each: Resident in people.values():
			each.folk.hold(delta, 0.0, false)
		return
	var clock: float = life.clock()
	var taken: Array[int] = []
	for i in base.folk.size():
		_mind(delta, int(base.folk[i][0]), i, clock, taken)


# What is there

func _survey(delta: float) -> void:
	_again -= delta
	if _again <= 0.0:
		_again = 1.0
		var now := str([base.core_at(), base._yaw, base._bays, base.walls_tier, base.fitted, base._root.get_instance_id()])
		if now != _built:
			_built = now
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


func _show_roll() -> void:
	if _roll == null:
		_roll = Look.raise_bedroll()
		add_child(_roll)
	if _paths.ready:
		var bed := bed_of(0)
		_roll.position = bed[1] - Vector3.UP * 0.1
		_roll.rotation.y = bed[2]
	_roll.visible = _paths.ready


# What they do

func _asleep(number: int, i: int) -> bool:
	var hour: float = life.hour()
	var late := 22.0 + float(number % 5) * 0.25
	# One who stands guard is up for half of the night.
	if int(People.of(number)["trade"]) == Trade.GUARD and i % 2 == 0:
		late = 1.5
		return hour > late and hour < 8.5
	return hour > late or hour < 6.0 + float(number % 4) * 0.3


func _mind(delta: float, number: int, i: int, clock: float, taken: Array[int]) -> void:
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
	if spell == -2 or alarm:
		var kind := "bed" if spell == -2 else "hide"
		if not bed.is_empty():
			var at := _paths.stand(bed[0], 2.4)
			if at.is_finite():
				return {"kind": kind, "at": at, "exact": bed[1] + ON_BED.rotated(Vector3.UP, bed[2]) if kind == "bed" else Vector3.INF, "turn": bed[2] + PI * 0.5, "clip": LYING if kind == "bed" else "Crouch_Idle_Loop", "look": base.core_at(), "i": -1}
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([number, spell])
	var trade := int(People.of(number)["trade"])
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


func _drop(number: int) -> void:
	people[number].folk.queue_free()
	people.erase(number)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
