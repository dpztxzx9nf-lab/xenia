extends Node
## What one game does to doors, glass, fences and walls is done to the same ones in another.
## godot --headless --fixed-fps 60 --path godot res://tools/qa_shared_props.tscn -- --no-signin

const Desk := preload("res://scripts/coop/prop_desk.gd")
const Shared := preload("res://scripts/coop/shared_props.gd")
const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")

var p: Node
var fails := 0


func ok(what: String, good: bool, seen: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", seen)
	fails += int(not good)


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _ready() -> void:
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(40)
	var shared: Shared = p.shared_props
	var kit: Node = p.no_fake
	var pad: Dictionary = p.zone.field.poi(&"main_street")
	p.player.global_position = p.zone.to_global(Vector3(pad["x"], pad["height"] + 1.0, pad["z"]))
	for i in 60:
		await ticks(10)
		if kit.doors.size() > 5 and kit.panes.size() > 20:
			break
	await ticks(60)
	var said: Array = []
	kit.told = func(thing: Node3D, kind: int, state: int) -> void:
		said.append([kind, state])
		shared.say(thing, kind, state)
	# Every one of them is told from every other by where it is.
	for kind: int in Desk.LASTS:
		var all: Array = []
		for list: Array in shared._of(kind):
			all.append_array(list.filter(func(thing: Node3D) -> bool: return thing.is_inside_tree()))
		var lost: Array = all.filter(func(thing: Node3D) -> bool: return shared._find(kind, shared.spot_of(thing)) != thing)
		ok("%s: %d, and each is found again by its place" % [Desk.Kind.keys()[kind], all.size()], lost.is_empty() and all.size() > 0, lost.slice(0, 4).map(func(thing: Node3D) -> Array: return [thing.get("pad"), shared.spot_of(thing)]))
		var keys := {}
		for thing: Node3D in all:
			keys[Desk.key_of(kind, shared.spot_of(thing))] = true
		ok("and no two are taken for one", keys.size() == all.size(), [keys.size(), all.size()])
	var door: Door = kit.doors[0]
	var at := shared.spot_of(door)
	door.open(door.global_transform * Vector3(0, 0, 2))
	ok("a door that opens is told, and which way", said == [[Desk.Kind.DOOR, Desk.State.OPEN_IN]], said)
	door.close()
	ok("and that it shuts", said[-1] == [Desk.Kind.DOOR, Desk.State.WHOLE], said)
	shared._do(Desk.Kind.DOOR, at + Vector3(0.05, 0.1, 0.0), Desk.State.OPEN_OUT, 0.0, false)
	await ticks(40)
	ok("a friend opens it here too, the same way", door.state == Door.State.OPEN and door._hinges[0].rotation.y < -1.0, door._hinges[0].rotation.y)
	shared._do(Desk.Kind.DOOR, at, Desk.State.BROKEN, 100.0, false)
	ok("and breaks it, for as long as it was theirs", door.state == Door.State.BROKEN and absf(door.left - 200.0) < 1.0, door.left)
	var pane: Node3D = kit.panes[0]
	shared.desk.note(Desk.Kind.PANE, shared.spot_of(pane), Desk.State.BROKEN, Shared._now() - 60.0)
	var pieces: int = kit.debris.get_child_count()
	shared._count = -1
	shared._wait = 0.0
	await ticks(3)
	ok("what broke before anybody came is broken, without a sound", pane.broken and absf(pane.left - 240.0) < 2.0 and kit.debris.get_child_count() == pieces, pane.left)
	shared._count = -1
	shared._wait = 0.0
	await ticks(3)
	ok("more places being built takes no more of its time", pane.left > 237.0, pane.left)
	# With a world server, that says when something is whole again.
	Net.using_dedicated = true
	var old: Node3D = kit.panes[1]
	var spot := shared.spot_of(old)
	shared._hear(0, {"t": Desk.ALL, "rows": [[Desk.Kind.PANE, spot.x, spot.y, spot.z, Desk.State.BROKEN, 900]]})
	shared._wait = 0.0
	await ticks(3)
	ok("what broke long ago and is still broken for others, is for a newcomer", old.broken, shared.desk.rows.size())
	var home: Vector3 = p.player.global_position
	p.player.global_position += Vector3(0, 400, 0)
	old.left = 0.0
	for i in 12:
		p.player.global_position = home + Vector3(0, 400, 0)
		await ticks(10)
	ok("and stays so while the server says it", old.broken)
	shared._hear(0, {"t": Desk.OP, "id": 0, "k": Desk.Kind.PANE, "p": [spot.x, spot.y, spot.z], "s": Desk.State.WHOLE})
	for i in 12:
		p.player.global_position = home + Vector3(0, 400, 0)
		await ticks(10)
	ok("until the server says that it is whole", not old.broken, old.left)
	var inner: Node3D = p.get_node(^"PoiInteriors").buildings[0].panes[0]
	var in_at := shared.spot_of(inner)
	shared._hear(0, {"t": Desk.OP, "id": 0, "k": Desk.Kind.PANE, "p": [in_at.x, in_at.y, in_at.z], "s": Desk.State.BROKEN})
	ok("a window of a town house breaks too", inner.broken)
	inner.left = 0.0
	for i in 12:
		p.player.global_position = home + Vector3(0, 400, 0)
		await ticks(10)
	ok("and waits for the server as well", inner.broken)
	p.player.global_position = home
	Net.using_dedicated = false
	ok("a player cannot say that of glass", Desk.checked({"k": Desk.Kind.PANE, "p": [0, 0, 0], "s": Desk.State.WHOLE}).is_empty())
	var walls: Node = p.get_node(^"WorldDestruction").walls
	var wall: Node3D = walls.panels[0]
	shared._do(Desk.Kind.WALL, shared.spot_of(wall), Desk.State.BROKEN, 0.0, false)
	ok("a wall that a friend blew open is open", wall.breached)
	shared._do(Desk.Kind.WALL, shared.spot_of(wall), Desk.State.WHOLE, 0.0, false)
	ok("and solid again once the server says so", not wall.breached and wall.collision_layer == 1)
	for thing: Node3D in [kit.fences.filter(func(each: Node3D) -> bool: return each.grounded)[0]]:
		shared._do(Desk.Kind.FENCE, shared.spot_of(thing), Desk.State.BROKEN, 0.0, false)
		ok("a fence too", thing.broken)
	var late: Node3D = kit.fences.filter(func(each: Node3D) -> bool: return each.grounded and not each.broken)[0]
	late.grounded = false
	shared._wait = 0.0
	await ticks(3)
	shared.desk.note(Desk.Kind.FENCE, shared.spot_of(late), Desk.State.BROKEN, Shared._now())
	shared._do(Desk.Kind.FENCE, shared.spot_of(late), Desk.State.BROKEN, 0.0, false)
	var whole: bool = not late.broken
	late.grounded = true
	shared._wait = 0.0
	await ticks(3)
	ok("one that was not on the ground yet breaks as soon as it is", whole and late.broken, [whole, late.broken])
	var fine: Array[Node3D] = [kit.panes.filter(func(each: Node3D) -> bool: return not each.broken)[0], walls.panels[1]]
	shared._do(Desk.Kind.PANE, shared.spot_of(fine[0]), Desk.State.WHOLE, 0.0, false)
	shared._do(Desk.Kind.WALL, shared.spot_of(fine[1]), Desk.State.WHOLE, 0.0, false)
	ok("what is whole stays whole when the server says so", not fine[0].broken and not fine[1].breached)
	await _drums()
	_lights()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


## A friend sets off a fuel drum or shoots a lamp out.
func _drums() -> void:
	var shared: Shared = p.shared_props
	var drum: Node3D = p.props.barrels.filter(func(each: Node3D) -> bool: return each.grounded and each.pad == &"main_street")[0]
	var others: Array = p.props.barrels.filter(func(each: Node3D) -> bool: return each != drum and each.grounded and each.global_position.distance_to(drum.global_position) < 6.0)
	var told := []
	p.props.told = func(thing: Node3D, kind: int, _state: int) -> void: told.append([thing, kind])
	p.player.global_position = drum.global_position + Vector3(3, 0.5, 0)
	await ticks(3)
	var health: float = p.player.health
	shared._do(Desk.Kind.DRUM, shared.spot_of(drum), Desk.State.BROKEN, 0.0, false)
	await ticks(30)
	ok("a drum that a friend sets off burns here", drum.dead and drum._husk.visible and p.props._blasts.any(func(blast: Node3D) -> bool: return blast.busy))
	ok("it does nothing here that the friend's game settles", told.is_empty() and p.player.health >= health and others.all(func(each: Node3D) -> bool: return not each.dead), [told.size(), others.size()])
	shared._do(Desk.Kind.DRUM, shared.spot_of(drum), Desk.State.WHOLE, 0.0, false)
	p.player.global_position += Vector3(8, 0, 0)
	await ticks(20)
	ok("and a new one stands there once the server says so", not drum.dead)
	var lamp: Node3D = p.props.lamps.filter(func(each: Node3D) -> bool: return each.pad == &"main_street" and each.grounded)[0]
	shared._do(Desk.Kind.LAMP, shared.spot_of(lamp), Desk.State.BROKEN, 30.0, true)
	ok("a lamp shot out before anybody came is dark, for the time that is left", lamp.broken and absf(lamp.left - 150.0) < 1.0 and told.is_empty(), lamp.left)
	drum.light(0.0)
	await ticks(60)
	var mine := told.filter(func(row: Array) -> bool: return row[1] == Desk.Kind.DRUM).map(func(row: Array) -> Node3D: return row[0])
	ok("one that goes up here is told, and those it takes with it", drum in mine and others.all(func(each: Node3D) -> bool: return each in mine), [mine.size(), others.size() + 1])


## A friend sees to the lights of a room, or breaks one.
func _lights() -> void:
	var shared: Shared = p.shared_props
	var inside: Node = p.get_node(^"PoiInteriors")
	var circuit: Node3D = inside.rooms[0].circuits[0]
	var at := shared.spot_of(circuit)
	var told := []
	p.no_fake.told = func(thing: Node3D, kind: int, state: int) -> void:
		told.append([thing, kind, state])
		shared.say(thing, kind, state)
	var was: bool = circuit.on
	shared._do(Desk.Kind.SWITCH, at, Desk.OFF if was else Desk.ON, 0.0, false)
	ok("a friend at the light switch turns the light here too", circuit.on != was and told.is_empty())
	shared._do(Desk.Kind.SWITCH, at, Desk.State.WHOLE, 0.0, false)
	ok("long after everybody has left it is as it was at first", circuit.on == circuit.at_first)
	circuit.turn(not was)
	circuit.flip()
	ok("and what is switched here is told", circuit.on == was and told == [[circuit, Desk.Kind.SWITCH, Desk.ON if was else Desk.OFF]], told.size())
	var bulb: Node3D = circuit.fixtures[0]
	shared._do(Desk.Kind.BULB, shared.spot_of(bulb), Desk.State.BROKEN, 100.0, false)
	ok("a light that a friend breaks is broken here, for as long as theirs", bulb.broken and absf(bulb.left - 200.0) < 1.0, bulb.left)
	var second: Node3D = circuit.fixtures[1] if circuit.fixtures.size() > 1 else inside.rooms[1].circuits[0].fixtures[0]
	var heard := [0]
	var count := func(_fixture: Node3D, _where: Vector3) -> void: heard[0] += 1
	second.burst.connect(count)
	shared._do(Desk.Kind.BULB, shared.spot_of(second), Desk.State.BROKEN, 100.0, true)
	ok("one that broke before I came is dark without a crash", second.broken and not second.shining() > 0.0 and heard[0] == 0 and absf(second.left - 200.0) < 1.0, [heard[0], second.left])
	second.burst.disconnect(count)
	var kept := Desk.new()
	ok("the desk takes on and off, and nothing else for a switch", kept.note(Desk.Kind.SWITCH, at, Desk.ON, 0.0) and kept.note(Desk.Kind.SWITCH, at, Desk.OFF, 1.0) and Desk.checked({"k": Desk.Kind.SWITCH, "p": [1, 2, 3], "s": Desk.State.BROKEN}).is_empty() and Desk.checked({"k": Desk.Kind.LAMP, "p": [1, 2, 3], "s": Desk.ON}).is_empty() and Desk.checked({"k": Desk.Kind.SWITCH, "p": [1, 2, 3], "s": Desk.OFF}).size() == 3)
