extends RefCounted
## Who is trapped where, for a whole world. Whoever runs that world's zombies has one of these: the
## dedicated server, on the relay the one player who does, or a game that plays by itself.
##
## There are always a few people holding out. Each of them is one number: its last part says where, see
## hiding_spots.gd, and the rest who, see survivor_people.gd. When somebody is got out, another one
## turns up elsewhere after a while. Infected hang about outside for as long as anybody is near.

const Spots := preload("res://scripts/survivors/hiding_spots.gd")
const People := preload("res://scripts/survivors/survivor_people.gd")
const Held := preload("res://scripts/coop/held_infected.gd")
const Zombie := preload("res://scripts/zombie.gd")

const AT_ONCE := 3
const THINK := 0.5
const NEXT := Vector2(360.0, 660.0)  # Seconds until somebody else is heard of.
const HOLDS_OUT := 3000.0  # And until they are not there any more, unless somebody is on the way.
const APART := 500.0  # Metres between two of them.
const WAKE := 120.0
const SLEEP := 190.0
const REACH := 3.4
const HOME := 13.0
const PACKS: Array[Array] = [
	[Zombie.Kind.WALKER, Zombie.Kind.WALKER, Zombie.Kind.WALKER],
	[Zombie.Kind.WALKER, Zombie.Kind.WALKER, Zombie.Kind.RUNNER, Zombie.Kind.WALKER],
	[Zombie.Kind.WALKER, Zombie.Kind.WALKER, Zombie.Kind.WALKER, Zombie.Kind.WALKER, Zombie.Kind.RUNNER],
]

var host: Node  # As in held_infected.gd.
var zone: Node3D
var rows: Dictionary[int, Dictionary] = {}  # number -> {left, due: kinds still to raise, out: ids}
var wanted: Callable  # Gives the numbers of those a story wants trapped, or is not there.
var dice := RandomNumberGenerator.new()
var wait := 0.0  # Until the next one.

var _think := 0.0
var _fresh := true
var _said: Array = []
var _freed: Array[Array] = []


static func spot_of(number: int) -> int:
	return number % Spots.MOST


static func person_of(number: int) -> int:
	return number / Spots.MOST


static func is_number(told: Variant) -> bool:
	return ClanPass.number(told) and int(told) > 0 and spot_of(int(told)) < Spots.ROWS.size() and People.is_one(person_of(int(told)))


func setup(world: Node, ground: Node3D) -> void:
	host = world
	zone = ground
	dice.randomize()


## True if there is news. `spots` is where everybody is, in world metres.
func tick(delta: float, spots: Array) -> bool:
	_think -= delta
	if _think > 0.0:
		return false
	_think = THINK
	wait -= THINK
	_mind_wanted()
	if rows.keys().filter(func(number: int) -> bool: return not is_named(number)).size() < AT_ONCE and wait <= 0.0:
		# At the start there are some already.
		for n in AT_ONCE if _fresh else 1:
			_add(spots)
		_fresh = false
		wait = dice.randf_range(NEXT.x, NEXT.y)
	for number: int in rows.keys():
		var row := rows[number]
		var at: Vector3 = Spots.ROWS[spot_of(number)][1]
		var gap := INF
		for spot: Vector3 in spots:
			gap = minf(gap, Held.flat(spot, at))
		row["left"] -= THINK
		if gap > SLEEP:
			_put_away(row)
			if row["left"] <= 0.0:
				rows.erase(number)
		elif gap < WAKE:
			_raise(number, row)
	var told := pack()
	if told == _said:
		return false
	_said = told
	return true


func _add(spots: Array) -> void:
	var free: Array[int] = []
	for i in Spots.ROWS.size():
		if i in Spots.KEPT:
			continue
		var at: Vector3 = Spots.ROWS[i][1]
		var near := func(other: Vector3) -> bool: return Held.flat(other, at) < APART
		# Nobody comes to be where somebody stands and looks.
		if not rows.keys().any(func(number: int) -> bool: return near.call(Spots.ROWS[spot_of(number)][1])) and not spots.any(func(spot: Vector3) -> bool: return Held.flat(spot, at) < SLEEP):
			free.append(i)
	if not free.is_empty():
		put(dice.randi_range(1, 900000), free[dice.randi_range(0, free.size() - 1)])


## Who is trapped because a story says so, for as long as somebody is after them. They come on top
## of the others, and hold out until they are got out.
func _mind_wanted() -> void:
	var asked: Array = wanted.call() if wanted.is_valid() else []
	for number: int in asked:
		if not rows.has(number):
			put(person_of(number), spot_of(number))
		rows[number]["left"] = HOLDS_OUT
	for number: int in rows:
		if is_named(number) and number not in asked:
			rows[number]["left"] = 0.0


static func is_named(number: int) -> bool:
	return People.NAMED.has(person_of(number))


## This person holds out there from now on.
func put(person: int, spot: int) -> int:
	var number := person * Spots.MOST + spot
	rows[number] = {"left": HOLDS_OUT, "due": PACKS[person % PACKS.size()].duplicate(), "out": []}
	return number


## Somebody at `spot`, in world metres, gets them out.
func get_out(who: int, number: int, spot: Vector3, slack := 0.0) -> bool:
	if not rows.has(number):
		return false
	var at: Vector3 = Spots.ROWS[spot_of(number)][1]
	if Held.flat(spot, at) > REACH + slack or absf(spot.y - at.y) > 2.5:
		return false
	# Whoever is still out there has nothing to wait for any more.
	for id: int in rows[number]["out"]:
		if host._zombies.has(id):
			host._zombies[id].remove_meta(&"on_guard")
	rows.erase(number)
	wait = maxf(wait, dice.randf_range(NEXT.x, NEXT.y))
	_freed.append([number, who])
	return true


## Everybody who was got out since the last time, as [number, by whom].
func take_freed() -> Array[Array]:
	var all := _freed
	_freed = []
	return all


## One at a time, so that nobody sees a slow frame.
func _raise(number: int, row: Dictionary) -> void:
	if row["due"].is_empty():
		return
	var out: Vector3 = Spots.ROWS[spot_of(number)][3]
	var spot := out + Vector3.UP * 0.12
	for k in 8:
		var far := out + Vector3(dice.randf_range(1.0, 4.5), 0.12, 0).rotated(Vector3.UP, dice.randf() * TAU)
		if _open(far):
			spot = far
			break
	if not Held.has_room(host, spot):
		return
	var zombie := Held.raise(host, spot, row["due"].pop_back(), out)
	zombie.set_meta(&"on_guard", true)
	zombie.home = zone.to_global(out)
	zombie.home_range = HOME
	row["out"].append(zombie.arena_id)


## Room to stand there, on ground that is level with the way out.
func _open(at: Vector3) -> bool:
	var ask := PhysicsShapeQueryParameters3D.new()
	var body := CapsuleShape3D.new()
	body.radius = 0.4
	body.height = 1.5
	ask.shape = body
	ask.collision_mask = 1
	ask.transform = Transform3D(Basis.IDENTITY, zone.to_global(at) + Vector3.UP * 1.1)
	var space := zone.get_world_3d().direct_space_state
	if not space.intersect_shape(ask, 1).is_empty():
		return false
	var from := zone.to_global(at) + Vector3.UP * 0.5
	return not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 1.5, 1)).is_empty()


func _put_away(row: Dictionary) -> void:
	if row["out"].is_empty():
		return
	for id: int in row["out"]:
		if host._zombies.has(id):
			row["due"].append(host._zombies[id].kind)
	Held.put_away(host, row["out"])
	row["out"] = []


func pack() -> Array:
	return rows.keys().map(func(number: int) -> Array: return [number, rows[number]["out"].duplicate()])


static func checked(told: Variant) -> Array:
	var clean: Array = []
	if told is Array:
		for row: Variant in (told as Array).slice(0, 12):
			if row is Array and (row as Array).size() == 2 and is_number(row[0]) and row[1] is Array:
				clean.append([int(row[0]), (row[1] as Array).slice(0, 8).filter(ClanPass.number).map(func(id: Variant) -> int: return int(id))])
	return clean


## [number, by whom]
static func checked_freed(told: Variant) -> Array:
	var clean: Array = []
	if told is Array:
		for row: Variant in (told as Array).slice(0, 12):
			if row is Array and (row as Array).size() == 2 and is_number(row[0]) and ClanPass.number(row[1]):
				clean.append([int(row[0]), int(row[1])])
	return clean


## The world has a new keeper: carry on from what the last one said.
func adopt(told: Array) -> void:
	forget()
	for each: Array in told:
		put(person_of(each[0]), spot_of(each[0]))
		var row := rows[each[0]]
		row["out"] = each[1].filter(func(id: int) -> bool: return host._zombies.has(id))
		if not row["out"].is_empty():
			row["due"] = []
		for id: int in row["out"]:
			host._zombies[id].set_meta(&"on_guard", true)
			host._zombies[id].home = zone.to_global(Spots.ROWS[spot_of(each[0])][3])
			host._zombies[id].home_range = HOME
	_fresh = told.is_empty()
	wait = 0.0 if _fresh else dice.randf_range(NEXT.x, NEXT.y)


func forget() -> void:
	rows.clear()
	_freed.clear()
	_said = []
	_fresh = true
	wait = 0.0
