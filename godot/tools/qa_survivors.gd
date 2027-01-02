extends "res://tools/qa_open_world.gd"
## A survivor from the clinic to a bed: who is trapped, the infected at the door, getting them out,
## the way back on foot, being bitten and helped up, and living at a base by day and at night.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_survivors.tscn -- --no-signin
## Add --only=rules, way, bites, home, needs, raid, story or spots for one part.

const Rules := preload("res://scripts/survivors/rescue_rules.gd")
const Spots := preload("res://scripts/survivors/hiding_spots.gd")
const People := preload("res://scripts/survivors/survivor_people.gd")
const WalkNet := preload("res://scripts/survivors/walk_net.gd")
const Household := preload("res://scripts/survivors/household.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Walker := preload("res://scripts/survivors/walker.gd")
const Base := preload("res://scripts/player_bases/shared_base_rules.gd")
const BaseSave := preload("res://scripts/player_bases/player_base_save.gd")
const Save := preload("res://scripts/survivors/survivors_save.gd")

const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")

const PERSON := 4711

var folk: Node3D
var quarter := 0  # Of the places, with --quarter=
var spot := -1  # Or one of them, with --spot=


func _ready() -> void:
	Engine.max_fps = 0
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		if arg.begins_with("--spot="):
			spot = int(arg.trim_prefix("--spot="))
		if arg.begins_with("--quarter="):
			quarter = int(arg.trim_prefix("--quarter="))
	BaseSave.path = "user://qa_survivors_base.json"
	BaseSave.wipe()
	Save.path = "user://qa_survivors.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Save.path))
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(50)
	clear_all()
	folk = p.survivors
	for part: Array in [["rules", _rules], ["way", _way], ["bites", _bites], ["home", _home], ["needs", _needs], ["raid", _raid], ["story", _story], ["spots", _spots]]:
		if only in ["", part[0]] and (only != "" or part[0] != "spots"):
			await part[1].call()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


## Only this one is out there, and nobody else turns up.
func _only(person: int, at: int) -> int:
	folk.rules.forget()
	var number: int = folk.rules.put(person, at)
	folk.rules.wait = 1e9
	folk.rules.rows[number]["left"] = 1e9
	folk._hear(folk.rules.pack())
	return number


func _rules() -> void:
	ok("three people hold out somewhere from the start", folk.told.size() == 3, folk.told)
	ok("each at a place of their own", folk.told.map(func(row: Array) -> int: return Rules.spot_of(row[0])).size() == 3)
	var same := true
	for n in range(1, 400):
		same = same and People.of(n) == People.of(n) and People.of(n)["name"] in People.NAMES[People.of(n)["woman"]]
	ok("the same number is the same person", same, [People.of(PERSON)["name"], People.of(PERSON)["title"], People.of(PERSON)["past"]])
	ok("nonsense about who is trapped is thrown away", Rules.checked([[1, []], ["x", []], [64 * 5 + 60, []], [64 * 5 + 3, [1, 2]]]) == [[64 * 5 + 3, [1, 2]]])
	ok("nonsense about who walks along too", WalkNet.clean([[PERSON, 1, 2, 3, 0, 1, 9, 4], [0, 1, 2, 3, 0, 1, 0, 0], [5, INF, 0, 0, 0, 0, 0, 0]]) == [[PERSON, 1.0, 2.0, 3.0, 0.0, 1.0, 3, 4]])
	ok("and about who lives at a base", Base.clean_folk([[PERSON, 5], [PERSON, 6], ["x", 1], [-4, 1], [9, 2]]) == [[PERSON, 5, 100.0, 100.0], [9, 2, 100.0, 100.0]])
	await _words()


## A stove or a doorpost cuts nothing off their words, and nobody behind a wall is given away by them.
func _words() -> void:
	var eye := Camera3D.new()
	p.add_child(eye)
	eye.global_position = p.zone.to_global(here() + Vector3(0, 60.0, 0))
	eye.make_current()
	var body: Node3D = preload("res://scripts/survivors/folk_body.gd").new()
	body.setup(PERSON)
	p.add_child(body)
	body.global_position = eye.global_position + Vector3(0, -1.6, -4.0)
	body.says("Over here.")
	body.hold(0.3, 0.0, false)
	ok("with their face in view their words are whole", body.in_front and body._line.no_depth_test and body._name_tag.no_depth_test)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(4, 4, 0.2)
	wall.add_child(shape)
	p.add_child(wall)
	wall.global_position = eye.global_position + Vector3(0, 0, -2.0)
	await ticks(3)
	body.hold(0.3, 0.0, false)
	ok("behind a wall they stay hidden", not body.in_front and not body._line.no_depth_test and body._name_tag.render_priority == 0)
	var somebody := CharacterBody3D.new()
	somebody.add_child(shape.duplicate())
	p.add_child(somebody)
	somebody.global_position = eye.global_position + Vector3(0, 0, -1.0)
	await ticks(3)
	body.hold(0.3, 0.0, false)
	ok("also with somebody else in front of the wall", not body.in_front)
	wall.collision_layer = 0
	await ticks(3)
	body.hold(0.3, 0.0, false)
	ok("and somebody in between hides no words", body.in_front)
	for each: Node in [wall, somebody, body, eye]:
		each.queue_free()
	await ticks(2)


const STEP := 0.5


## The places to go by from here to `to`, in the scene, by feeling out all the ground between.
func _map(to: Vector3) -> Array[Vector3]:
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.2
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = shape
	ask.collision_mask = 1
	var skip: Array[RID] = [p.player.get_rid(), p._footing.get_rid()]
	for walker in folk.walkers:
		skip.append(walker.get_rid())
	for door: Node in _doors():
		for body in door.find_children("*", "CollisionObject3D", true, false):
			skip.append(body.get_rid())
		if door is CollisionObject3D:
			skip.append(door.get_rid())
	ask.exclude = skip
	var goal: Vector3 = p.zone.to_global(to)
	var key := func(at: Vector3) -> Vector3i: return Vector3i(roundi(at.x / STEP), roundi(at.y / 1.5), roundi(at.z / STEP))
	var queue: Array = [[p.player.global_position, -1]]
	var known := {key.call(p.player.global_position): true}
	var next := 0
	while next < queue.size() and next < 40000:
		var at: Vector3 = queue[next][0]
		if at.distance_to(goal) < 1.1:
			var way: Array[Vector3] = []
			while next >= 0:
				way.push_front(queue[next][0])
				next = queue[next][1]
			return way
		for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			var from := at + side * STEP + Vector3.UP * 0.5
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 1.2, 1, skip))
			if hit.is_empty() or hit["position"].y - at.y > 0.32 or known.has(key.call(hit["position"])):
				continue
			ask.transform = Transform3D(Basis.IDENTITY, hit["position"] + Vector3.UP * 1.02)
			if not space.intersect_shape(ask, 1).is_empty():
				continue
			known[key.call(hit["position"])] = true
			queue.append([hit["position"], next])
		next += 1
	var nearest: Array = queue.duplicate()
	nearest.sort_custom(func(a: Array, b: Array) -> bool: return a[0].distance_to(goal) < b[0].distance_to(goal))
	print("      felt out ", queue.size(), " spots, the nearest ", p.zone.to_local(nearest[0][0]), " for ", to)
	return []


func _trace() -> void:
	var w: Walker = folk.walkers[0]
	print("      ", here().snapped(Vector3.ONE * 0.1), " walker ", folk.to_local(w.global_position).snapped(Vector3.ONE * 0.1), " pace ", snappedf(w.pace(), 0.1), " stuck ", snappedf(w._stuck, 0.1), " straight ", w._straight, " trail ", w._trail.size(), " leads ", w._way.leads(), " apart ", snappedf(w._apart, 0.1))


func _blocks(to: Vector3) -> Array:
	var from: Vector3 = p.player.global_position
	var out := []
	for high: float in [0.15, 0.5, 1.0, 1.5]:
		var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from + Vector3.UP * high, from + (to - from).normalized() * 1.2 + Vector3.UP * high, 0xffffffff, [p.player.get_rid()]))
		if not hit.is_empty():
			out.append([high, hit["collider"].get_path(), hit["collider"].get("state"), snappedf(hit["position"].distance_to(from + Vector3.UP * high), 0.01)])
	return out


func _doors() -> Array[Node]:
	return p.find_children("*", "", true, false).filter(func(node: Node) -> bool:
		return node is Door and node.aim_center().distance_to(p.player.global_position) < 60.0)


## All the way there with the keys, through the doors on the way.
func _go(to: Vector3, seconds := 40.0) -> bool:
	var way := _map(to)
	if way.is_empty():
		print("      no way there")
		return false
	var doors := _doors()
	var i := 0
	Input.action_press("move_forward")
	for tick in int(seconds * 60.0):
		while i < way.size() and (way[i] - p.player.global_position).slide(Vector3.UP).length() < 0.35:
			i += 1
		if i >= way.size():
			break
		face((way[i] - p.player.global_position).slide(Vector3.UP))
		if tick % 90 == 89:
			doors = _doors()
		if tick % 10 == 0:
			for door: Node3D in doors:
				if door.state == Door.State.SHUT and door.aim_center().distance_to(p.player.global_position) < 2.6:
					door.open(p.player.global_position)
		if spot >= 0 and tick % 40 == 0:
			_trace()
		await get_tree().physics_frame
	Input.action_release("move_forward")
	if i < way.size():
		print("      stuck at ", here(), " before ", p.zone.to_local(way[i]), ", step ", i, " of ", way.size(), " by ", _blocks(way[i]))
	return i >= way.size()


func _press(ticks_long := 2) -> void:
	Input.action_press("interact")
	await ticks(ticks_long)
	Input.action_release("interact")
	await ticks(4)


func _way() -> void:
	var number := _only(PERSON, 0)
	var row: Array = Spots.ROWS[0]
	put(row[3] + Vector3(20, 0.3, 6))
	await ticks(260)
	var out: Array = folk.rules.rows[number]["out"]
	ok("infected hang about at the door", out.size() >= 3 and out.all(func(id: int) -> bool: return p._zombies.has(id)), out)
	ok("and on the ground", out.all(func(id: int) -> bool: return absf(p.zone.to_local(p._zombies[id].global_position).y - row[3].y) < 1.0), out.map(func(id: int) -> Vector3: return p.zone.to_local(p._zombies[id].global_position)))
	for id: int in out:
		p._land_hit(0, id, 90.0, 1)
	put(row[1] + Vector3(0.6, 0.2, -1.4))
	await ticks(60)
	ok("somebody sits there", folk.trapped.has(number))
	ok("and calls out", folk.trapped[number].folk.said in People.HIDING, folk.trapped[number].folk.said)
	await turn_to(folk.trapped[number].global_position + Vector3.UP * 0.6)
	ok("the key gets them out", folk.offered().contains("Out"), folk.offered())
	await _press()
	ok("they are with the player", folk.walkers.size() == 1 and folk.told.is_empty(), folk.walkers.size())
	if folk.walkers.is_empty():
		return
	var walker: Walker = folk.walkers[0]
	var there: bool = await _go(row[3])
	await ticks(150)
	ok("out of the building on foot", there, here())
	ok("and they came along by themselves", walker.global_position.distance_to(p.player.global_position) < 5.0 and folk.to_local(walker.global_position).distance_to(row[1]) > 6.0, [folk.to_local(walker.global_position), here()])
	var from := here()
	face(Vector3.RIGHT)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await ticks(420)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await ticks(150)
	ok("they keep up with somebody who runs", walker.global_position.distance_to(p.player.global_position) < 6.0, [here().distance_to(from), walker.global_position.distance_to(p.player.global_position)])
	put(here() + Vector3(0, 0, 1.9))
	await ticks(30)
	await turn_to(walker.global_position + Vector3.UP * 1.1)
	var words: String = folk.offered()
	await _press()
	ok("they can be told to wait", walker.waits and words.contains("Wait Here"), words)
	put(here() + Vector3(-30, 0.4, 0))
	await ticks(120)
	ok("and do, with a mark on the map", walker.global_position.distance_to(p.player.global_position) > 20.0 and folk.News.knows(folk._walk_id(PERSON)))
	walker.waits = false
	put(here() + Vector3(-60, 0.4, 0))
	await ticks(240)
	ok("one who has lost their guide finds them again", walker.global_position.distance_to(p.player.global_position) < 12.0, walker.global_position.distance_to(p.player.global_position))
	folk._keep()
	var kept: Dictionary = Save.read()
	ok("who walks along is on disk", kept.get("with", []).size() == 1 and int(kept["with"][0][0]) == PERSON, kept)


func _bites() -> void:
	if folk.walkers.is_empty():
		put(Places.stand([&"main_street", 40.0, 0.0]) + Vector3.UP * 0.3)
		await ticks(20)
		folk._lead(PERSON, here() + Vector3(1, 0, 1), 0.0)
	await ticks(20)
	var walker: Walker = folk.walkers[0]
	walker.waits = true
	put(here() + Vector3(24, 0.4, 0))
	await ticks(20)
	var zombie: CharacterBody3D = p._make_zombie(9001, walker.global_position + Vector3(-4, 0.1, 0), false, 0, false, 0)
	zombie.wits.told(walker)
	zombie._chasing = true
	var t := 0
	while not walker.down and t < 3600:
		t += 1
		await ticks(1)
	ok("infected go after them and get them down", walker.down, "%.1f s" % (t / 60.0))
	ok("that is urgent news", folk.News.knows(folk._walk_id(PERSON)))
	await ticks(60)
	ok("and then leave them be", zombie.player != walker, zombie.player)
	p._land_hit(0, 9001, 90.0, 1)
	put(folk.to_local(walker.global_position) + Vector3(1.2, 0.2, 0))
	await ticks(20)
	await turn_to(walker.global_position + Vector3.UP * 0.25)
	ok("somebody can help them up", folk.offered().contains("Up"), folk.offered())
	await _press(30)
	ok("not with a short press", walker.down)
	await _press(130)
	ok("but by holding the key", not walker.down and walker.health >= Walker.HELPED, walker.health)
	walker.take_bite(500.0)
	walker.bleeds = 0.5
	await ticks(60)
	ok("who is left on the ground dies", walker.dead and folk.walkers.is_empty() and not folk.News.knows(folk._walk_id(PERSON)))


func _home() -> void:
	var bases: Node3D = p.player_bases
	var at := Vector3.INF
	for guess: Vector3 in [Places.stand([&"camp", 48.0, 36.0]), Places.stand([&"main_street", 70.0, 55.0]), Vector3(90, 0, 70), Vector3(120, 0, -40)]:
		if bases.valid_surface(guess)["ok"]:
			at = guess
			break
	put(at + Vector3(0, 0.2, 3.4))
	await ticks(30)
	ok("a base to bring them to", bases.plant_core(at), bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	bases._yaw = 0.0
	for row: Array in [["walls", -1], ["generator", 1], ["home", 8]]:
		bases._set_station(row[0], row[1], 2)
	bases._raise()
	await ticks(20)
	folk.walkers.clear()
	folk._lead(PERSON, here() + Vector3(1, 0, 1), 0.0)
	folk._lead(PERSON + 1, here() + Vector3(-1, 0, 1), 0.0)
	await ticks(60)
	ok("the first moves in, onto a bedroll", bases.folk.size() == 1 and folk.walkers.size() == 1, bases.folk)
	ok("for the second there is no bed", folk.prompt.toasts().size() > 0 and "bunkhouse" in " ".join(folk.prompt.toasts()), folk.prompt.toasts())
	bases._set_station("bunkhouse", 10, 1)
	await ticks(60)
	ok("in a bunkhouse there is", bases.folk.size() == 2 and folk.walkers.is_empty(), bases.folk)
	ok("others are told of them", bases.pack()["folk"].size() == 2, bases.pack()["folk"])
	bases.save_state()
	bases.folk = []
	bases.load_state()
	ok("and they are on disk", bases.folk.size() == 2, bases.folk)
	bases._raise()
	await ticks(120)
	var life: Node3D = folk.lives.values()[0]
	ok("the yard is felt out", life._paths.ready and life._paths._net.get_point_count() > 500, life._paths._net.get_point_count())
	ok("there is something to do", life._tasks.size() >= 5, life._tasks.map(func(task: Dictionary) -> String: return task["kind"]))
	ok("both are there", life.people.size() == 2, life.people.keys())
	var been := {}
	p.zone.atmosphere.time_of_day = 10.0
	for spell in 8:
		p.zone.atmosphere._seconds += life.SPELL
		await ticks(700)
		for each: Object in life.people.values():
			been["%s %s" % [each.task["kind"], "there" if each.there else "on the way"]] = true
			if not base_floor(each.folk.position, bases):
				ok("nobody sinks or floats", false, each.folk.position)
	ok("they go from one thing to the next", been.size() >= 3 and not been.keys().all(func(what: String) -> bool: return what.ends_with("way")), been.keys())
	p.zone.atmosphere.time_of_day = 23.8
	for i in 1500:
		p.zone.atmosphere.time_of_day = 23.8
		await get_tree().physics_frame
	var beds: Array = life.people.values().map(func(each: Object) -> Array: return [each.task["kind"], each.there, each.folk.position])
	ok("at night they lie in bed", beds.all(func(row: Array) -> bool: return row[0] == "bed" and row[1]), beds)
	p.zone.atmosphere.time_of_day = 13.0
	await ticks(300)
	var each: Object = life.people.values()[0]
	put(each.folk.position + Vector3(0, 0.2, 1.5))
	await ticks(20)
	await turn_to(each.folk.global_position + Vector3.UP * 1.0)
	var words: String = p.survivors.offered()
	await _press()
	ok("and talk to whoever comes by", (words.contains("Talk") or words.contains("Teach")) and each.folk.said != "", [words, each.folk.said])


func base_floor(at: Vector3, base: Node3D) -> bool:
	return absf(at.y - Places.height_at(at.x, at.z)) < 1.4


## Out of every place on foot, for somebody who follows. This takes long.
func _spots() -> void:
	for i in Spots.ROWS.size():
		if i % 4 != quarter if spot < 0 else i != spot:
			continue
		var row: Array = Spots.ROWS[i]
		for walker in folk.walkers:
			walker.queue_free()
		folk.walkers.clear()
		_only(PERSON, i)
		folk.rules.forget()
		folk.rules.wait = 1e9
		put(row[1] + Vector3(0, 0.2, 0))
		await ticks(200)  # The doors are hung a few at a time.
		var stood := here()
		var walker: Walker = folk._lead(PERSON, row[1], 0.0)
		var there: bool = await _go(row[3], 60.0)
		for k in 5:
			await ticks(40)
			if spot >= 0:
				_trace()
		ok(row[4], stood.distance_to(row[1]) < 0.8 and there and walker.global_position.distance_to(p.player.global_position) < 6.0, [stood.distance_to(row[1]), there, here(), walker.global_position.distance_to(p.player.global_position)])


## A base that stands in for one with a pantry.
class Larder extends RefCounted:
	const BAD := Color.RED
	const AMBER := Color.ORANGE
	var folk: Array = []
	var wear: Dictionary = {}
	var embattled := false
	var meals := 0
	var far := 0.0
	var prompt: RefCounted = self
	var said: Array[String] = []

	func serve(_thirsty := false) -> String:
		meals -= 1
		return "hearty_stew" if meals >= 0 else ""

	func toast(words: String, _tint: Color) -> void:
		said.append(words)

	func save_state() -> void:
		pass

	func _away_from_home() -> float:
		return far


## The nearest number from here on of that trade.
func _one_of(trade: int, from := 4711) -> int:
	while int(People.of(from)["trade"]) != trade:
		from += 1
	return from


func _needs() -> void:
	var larder := Larder.new()
	var house := Household.new(null)
	house.base = larder
	larder.folk = [[PERSON, 1, 60.0, 50.0]]
	larder.meals = 2
	for i in 1200:
		house.tick(1.0)
	ok("they eat when they are half empty", larder.meals == 1 and larder.folk[0][2] > 60.0, larder.folk)
	ok("and heal", larder.folk[0][3] == 100.0)
	for i in 9000:
		house.tick(1.0)
	ok("without food they say so", larder.said.any(func(line: String) -> bool: return line.contains("hungry")) and larder.folk[0][2] <= 0.0, larder.said)
	ok("but nobody goes while their host is there", larder.folk.size() == 1)
	larder.far = 500.0
	for i in 60:
		house.tick(1.0)
	ok("and then they leave", larder.folk.is_empty() and larder.said[-1].contains("left your base"), larder.said[-1])


func _settle(rows: Array) -> bool:
	var bases: Node3D = p.player_bases
	var at := Vector3.INF
	for guess: Vector3 in [Places.stand([&"camp", 48.0, 36.0]), Places.stand([&"main_street", 70.0, 55.0]), Vector3(90, 0, 70), Vector3(120, 0, -40)]:
		if bases.valid_surface(guess)["ok"]:
			at = guess
			break
		print("no base at %s: %s" % [guess, bases.valid_surface(guess)])
	if not at.is_finite():
		return false
	put(at + Vector3(0, 0.2, 3.4))
	await ticks(30)
	if not bases.plant_core(at):
		return false
	bases.rank = 5  # Older checks still fill every bay.
	bases._yaw = 0.0
	for row: Array in rows:
		bases._set_station(row[0], row[1], row[2])
	bases._raise()
	await ticks(20)
	return true


func _raid() -> void:
	var bases: Node3D = p.player_bases
	ok("a base", await _settle([["walls", -1, 1], ["generator", 1, 1], ["bunkhouse", 10, 2]]))
	var medic := _one_of(People.Trade.MEDIC)
	var mechanic := _one_of(People.Trade.MECHANIC)
	var guard := _one_of(People.Trade.GUARD)
	for who: int in [medic, mechanic, guard]:
		bases.take_in(who)
	p.zone.atmosphere.time_of_day = 11.0
	put(bases.core_at() + Vector3(0, 0.3, 5.0))
	await ticks(200)
	var life: Node3D = folk.lives.values()[0]
	ok("all three are about", life.people.size() == 3)

	# The mechanic.
	bases.wear = {"b1": 40.0, "w3": 12.0}
	await ticks(60 * 45)
	ok("a mechanic mends what is worn most", bases.wear["b1"] <= 30.0 and bases.wear["w3"] == 12.0, bases.wear)
	bases.wear = {}

	# The medic.
	p.player.health = 40.0
	p.survival.bleeding = true
	p.survival.wounds.bite = 0.2
	p.survival.satchel.antibiotics = 0
	var each: Object = life.people[medic]
	put(each.folk.position + Vector3(0, 0.3, 1.2))
	await ticks(10)
	await turn_to(each.folk.global_position + Vector3.UP * 1.1)
	ok("a medic offers to treat somebody who is hurt", folk.offered().contains("Treat You"), folk.offered())
	await _press(130)
	ok("the wound is closed and they are better", not p.survival.bleeding and p.player.health > 80.0, p.player.health)
	ok("but not the bite, without antibiotics", p.survival.injuries() == ["bite"] and each.folk.said in People.NO_CURE, [p.survival.injuries(), each.folk.said])
	p.survival.satchel.add_antibiotics(1)
	await turn_to(each.folk.global_position + Vector3.UP * 1.1)
	await _press(130)
	ok("with them it is cured", p.survival.injuries().is_empty() and p.survival.satchel.antibiotics == 0, p.survival.injuries())

	# An attack at the gate.
	put(bases.core_at() + Vector3(0, 0.3, -5.0))
	var attacks: RefCounted = bases.watch.attacks
	attacks.send(0, bases, PI * 0.5, [[Zombie.Kind.WALKER, 0], [Zombie.Kind.WALKER, 0], [Zombie.Kind.WALKER, 0], [Zombie.Kind.WALKER, 0]], 50.0)
	var t := 0
	while not bases.embattled and t < 2400:
		t += 1
		p.player.health = 100.0
		await ticks(1)
	ok("an attack", bases.embattled, t)
	var fewest := 99
	var fired := false
	var hidden := false
	for i in 60 * 40:
		p.player.health = 100.0
		bases.wear = {}
		await ticks(1)
		fired = fired or life.people[guard].folk._gun != ""
		hidden = hidden or life.people[medic].task["kind"] == "hide" and life.people[medic].there
		fewest = mini(fewest, attacks.rows[0]["held"].size() if attacks.rows.has(0) else 0)
	ok("the guard goes up to the wall with a gun", fired, life.people[guard].folk.position - bases.core_at())
	ok("the others hide", hidden, life.people[medic].task)
	ok("not one inside the other", life.people[medic].task["at"].distance_to(life.people[mechanic].task["at"]) > 0.7, [life.people[medic].task["at"], life.people[mechanic].task["at"]])
	# Whom the shots hit is up to chance, so what counts is the harm done: a dead one counts whole.
	var harm := (4.0 - fewest) * 3.0
	for zombie: Variant in p._zombies.values():
		if is_instance_valid(zombie) and not zombie.dead and zombie.health < 3.0:
			harm += 3.0 - zombie.health
	ok("and hurts them, slowly", harm > 1.0 and fewest > 0, [harm, fewest, p._zombies.values().map(func(z: Node3D) -> Array: return [p.zone.to_local(z.global_position) - bases.core_at(), z.health])])
	for zombie: Variant in p._zombies.values():
		if is_instance_valid(zombie) and not zombie.dead:
			p._land_hit(0, zombie.arena_id, 90.0, 1)
	await ticks(60)

	# What is broken open.
	var part := Household.shelter(bases)
	ok("nobody gets at them while the bunkhouse stands", Household.exposed(bases) == "")
	bases.suffer([[part, 400.0]])
	var before: float = Household.new(bases).row_of(medic)[3]
	bases.wear[part] = 100.0
	ok("broken open it is what infected go for", Household.exposed(bases) == part and bases.marks().any(func(mark: Node3D) -> bool: return mark.key == part))
	for i in 60:
		bases.suffer([[part, 12.0]])
	var low: Array = bases.folk.filter(func(row: Array) -> bool: return row[3] <= 0.0)
	ok("and those inside go down, not the guard", low.size() == 2 and before == 100.0, bases.folk)
	ok("then there is nothing more in there for them", Household.exposed(bases) == "")
	await ticks(90)
	each = life.people[medic]
	ok("they lie there", each.folk.down)
	put(each.folk.position.move_toward(bases.bay_spot(10), 0.9) + Vector3.UP * 0.2)
	await ticks(20)
	await turn_to(each.folk.global_position + Vector3.UP * 0.25)
	ok("somebody can help them up", folk.offered().contains("Up"), folk.offered())
	await _press(130)
	ok("which works", not each.folk.down and bases.household.row_of(medic)[3] >= 45.0, bases.folk)
	bases.household.down[mechanic] = 0.5
	await ticks(100)
	ok("who is left dies, and is seen lying there", bases.folk.size() == 2 and life._dead.size() == 1 and not life.people.has(mechanic), bases.folk)
	ok("the others hear how they are", bases.pack()["folk"].size() == 2 and bases.pack()["folk"][0].size() == 4, bases.pack()["folk"])


## The doctor from the first mission, who calls once that is over.
func _story() -> void:
	const Plan := preload("res://scripts/missions/story_plan.gd")
	if is_instance_valid(p.first_steps):
		p.first_steps.queue_free()
		p.first_steps = null
	folk.rules.forget()
	folk.rules.adopt([[_only(PERSON, 0), []]])
	folk.rules.wait = 1e9
	var number: int = People.DOCTOR * Spots.MOST + Spots.CHURCH
	await ticks(60)
	ok("nobody waits there before she calls", not folk.rules.rows.has(number))
	p.stories.steps[0] = Plan.count_of(0) - 1
	p.stories._quiet = 1e6
	await ticks(90)
	ok("nor while the first mission is not over", not p.stories.is_started(1))
	# A friend's mission puts her there. This player is on another one, and sees her like anybody else.
	p.stories.rules.holders[Plan.REYES] = {99: true}
	folk.rules.tick(1.0, [])
	folk._hear(folk.rules.pack())
	ok("a friend's mission shows as somebody trapped", folk.rules.rows.has(number) and folk.News.knows(folk._news_id(number)), folk.told)
	p.stories.steps[0] = Plan.count_of(0)
	for i in 600:
		p.stories._quiet = 1e6
		await ticks(1)
		if p.stories.is_started(1):
			break
	await ticks(90)
	ok("she calls over the radio", "reyes_call" in p.stories.voice.spoken, p.stories.voice.spoken)
	ok("then she does, on top of the others", folk.rules.rows.has(number) and folk.rules.rows.size() == 2, folk.told)
	var marks: Array = folk.News.rows().filter(func(row: Dictionary) -> bool: return row["at"] is Vector3 and row["at"].distance_to(Spots.ROWS[Spots.CHURCH][1]) < 5.0)
	ok("with one mark on the map", marks.size() == 1 and marks[0]["title"] == "Get Dr. Reyes out", marks)
	var row: Array = Spots.ROWS[Spots.CHURCH]
	put(row[3] + Vector3(0, 0.3, 12))
	await ticks(260)
	for id: int in folk.rules.rows[number]["out"]:
		p._land_hit(0, id, 90.0, 1)
	put(row[1] + Vector3(0, 0.2, -1.4).rotated(Vector3.UP, row[2]))
	p.player.health = 100.0
	await ticks(60)
	await turn_to(folk.trapped[number].global_position + Vector3.UP * 0.6)
	ok("the key gets her out", folk.offered().contains("Dr. Reyes Out"), folk.offered())
	await _press()
	await ticks(40)
	ok("the mission is done, and she comes along", p.stories.is_done(1) and folk.walkers.size() == 1 and folk.walkers[0].folk.person["title"] == "Doctor" and not folk.rules.rows.has(number), [p.stories.steps, folk.walkers.size()])
	ok("she knows who brought the case", folk.walkers[0].folk.said == People.of(People.DOCTOR)["freed"], folk.walkers[0].folk.said)
	await ticks(90)
	ok("and nobody takes her place", not folk.rules.rows.has(number), folk.told)
	ok("she is kept like anybody else", Base.clean_folk([[People.DOCTOR, 5]]).size() == 1 and WalkNet.clean([[People.DOCTOR, 1, 2, 3, 0, 1, 0, 0]]).size() == 1)
