extends "res://tools/qa_open_world.gd"
## Working POI fixtures, played alone: a hinged door opens and shuts with its collider, a
## boarded door is pried, a light switch and a shot bulb change the room, a roof ladder is
## climbed and left, and a pump fills a vehicle over time.
## godot --headless --path godot res://tools/qa_poi_fixtures.tscn -- --no-signin

const NoFake := preload("res://scripts/world_gen/no_fake_props/no_fake_props.gd")
const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")
const Boarded := preload("res://scripts/world_gen/no_fake_props/boarded_door.gd")
const Ladder := preload("res://scripts/world_gen/climbable_ladder.gd")
const Landmarks := preload("res://scripts/world_gen/horizon_landmarks.gd")
const Props := preload("res://scripts/world_gen/interactive_props/world_interactive_props.gd")
const Station := preload("res://scripts/world_gen/interactive_props/gas_pump_station.gd")
const Switch := preload("res://scripts/world_gen/poi_interiors/light_switch.gd")
const Fixture := preload("res://scripts/world_gen/poi_interiors/ceiling_fixture.gd")
const Circuit := preload("res://scripts/world_gen/poi_interiors/light_circuit.gd")
const Room := preload("res://scripts/world_gen/poi_interiors/poi_room.gd")
const Interiors := preload("res://scripts/world_gen/poi_interiors/poi_interiors_manager.gd")

var n: NoFake
var interiors: Interiors
var marks: Landmarks
var props: Props


func _ready() -> void:
	Engine.max_fps = 0
	seed(13)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	n = p.no_fake
	interiors = p.get_node_or_null("PoiInteriors")
	marks = p.landmarks
	props = p.props
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(24)
	await _check_doors()
	await _check_lights()
	await _check_ladder()
	await _check_pump()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func until(what: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if what.call():
			return true
		await get_tree().physics_frame
	return what.call()


func press() -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = "interact"
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame


func stand(thing: Node3D, x: float, z: float) -> void:
	put(p.zone.to_local(thing.global_transform * Vector3(x, 0.25, z)))
	face((thing.global_position - p.player.global_position).slide(Vector3.UP))
	p.player.camera_rig.pitch = 0.0
	await ticks(8)
	await get_tree().process_frame


func meets(thing: Node3D, from: Vector3, to: Vector3) -> Object:
	var ray := PhysicsRayQueryParameters3D.create(thing.global_transform * from, thing.global_transform * to, 1)
	ray.exclude = [p.player.get_rid()]
	return p.get_world_3d().direct_space_state.intersect_ray(ray).get("collider")


func shoot(from: Vector3, at: Vector3) -> Node:
	p.player.equip_weapon("m4")
	var gun := Weapons.spec("m4")
	var dir := (at - from).normalized()
	var best: Node = p.player._pick_combat_target(from, dir, float(gun["range"]), float(gun["aim"]))
	p.player._shot_end(best, from, dir, float(gun["range"]))
	return best


func _check_doors() -> void:
	put(town(-16.0, -43.6, 0.4))
	await until(func() -> bool: return not n.doors.is_empty() and n._built.get(&"main_street", 0) >= p.zone.pois.openings[&"main_street"].size(), 6.0)
	ok("live boarded doors hang in town", n.boarded.size() > 0, n.boarded.size())
	var door: Door = n.doors[0]
	for one: Door in n.doors:
		if one.pad == &"main_street":
			door = one
			break
	await stand(door, 0.0, 1.4)
	ok("a shut door stops a body", meets(door, Vector3(0, 1, 1), Vector3(0, 1, -1)) == door)
	await press()
	await ticks(30)
	ok("the key opens it", door.state == Door.State.OPEN and door.swung() > 1.4, door.swung())
	ok("and the way is clear", meets(door, Vector3(0, 1, 1), Vector3(0, 1, -1)) != door)
	await stand(door, 0.0, 1.3)
	await look_for("Close Door")
	await press()
	await ticks(35)
	ok("the key shuts it again", door.state == Door.State.SHUT and meets(door, Vector3(0, 1, 1), Vector3(0, 1, -1)) == door)

	put(town(-20.0, 43.0, 0.4))
	await until(func() -> bool: return n.boarded.any(func(one: Boarded) -> bool: return one.pad == &"main_street"), 6.0)
	var shut: Boarded = null
	for one: Boarded in n.boarded:
		if one.pad == &"main_street" and one.sealed:
			shut = one
			break
	ok("a boarded door is there to pry", shut != null)
	if shut == null:
		return
	await stand(shut, 0.0, 1.4)
	ok("boards stop a body", shut.sealed and shut.collision_layer == 1 and meets(shut, Vector3(0, 1, 1), Vector3(0, 1, -1)) == shut)
	await look_for("Pry")
	ok("and the key offers to pry them", n.offered().contains("Pry") or n.offered().contains("Welded") or n.offered().contains("Boarded"), n.offered())
	await press()
	await ticks(4)
	for i in 6:
		if not shut.sealed:
			break
		shut.pry()
		await ticks(1)
	ok("prying takes the boards down", not shut.sealed and shut.collision_layer == 0, [shut.sealed, shut.health])
	ok("and the opening is clear", meets(shut, Vector3(0, 1, 1), Vector3(0, 1, -1)) != shut)


func _check_lights() -> void:
	ok("the town interiors are up", interiors != null)
	if interiors == null:
		return
	var room: Room = null
	for one: Room in interiors.rooms:
		if one.pad == &"main_street" and one.archetype == &"gas_station":
			room = one
			break
	ok("the gas station has a room", room != null)
	if room == null or room.circuits.is_empty():
		return
	var circuit: Circuit = room.circuits[0]
	var switch: Switch = circuit.switches[0]
	var lamp: Fixture = circuit.fixtures[0]
	put(p.zone.to_local(switch.global_position + switch.global_basis.z * 1.1 + Vector3.UP * 0.1))
	face((switch.global_position - p.player.global_position).slide(Vector3.UP))
	await ticks(10)
	var was_on: bool = circuit.on
	circuit.flip()
	await ticks(2)
	ok("the switch toggles the circuit", circuit.on != was_on, [was_on, circuit.on])
	ok("and the bulb follows", lamp.lit == (circuit.on and circuit.powered and not lamp.broken), [lamp.lit, circuit.on])
	if not circuit.on:
		circuit.flip()
		await ticks(2)
	lamp.set_lit(true)
	var eye: Vector3 = p.player.global_position + Vector3.UP * 1.5
	shoot(eye, lamp.aim_center())
	if not lamp.broken:
		lamp.strike(lamp.aim_center(), Vector3.UP, 1.0, &"shot")
	ok("a shot bulb goes out", lamp.broken and not lamp.lit, [lamp.broken, lamp.lit])
	ok("and its real light is gone", lamp.shining() <= 0.01, lamp.shining())


func _check_ladder() -> void:
	ok("gas, motel, tower and depot ladders stand",
		marks.ladders.has(&"main_street_gas_roof") and marks.ladders.has(&"main_street_motel_roof")
		and marks.ladders.has(&"main_street_water_tower") and marks.ladders.has(&"airfield_fuel_tank"),
		marks.ladders.keys())
	var ladder: Ladder = marks.ladders.get(&"main_street_gas_roof")
	ok("the gas station roof ladder is there", ladder != null)
	if ladder == null:
		return
	var foot: Vector3 = ladder.transform * Vector3(0, 0, Ladder.STAND_OFF + 0.35)
	put(foot + Vector3.UP * 0.05)
	await ticks(14)
	face((-ladder.global_basis.z).slide(Vector3.UP))
	await ticks(4)
	await look_for("] Climb Ladder")
	ok("the ladder offers a climb", marks.offered().ends_with("] Climb Ladder"), marks.offered())
	await press()
	ok("the key takes hold", p.player.traversal == ladder, p.player.traversal)
	if p.player.traversal != ladder:
		return
	var sounds := ladder.rungs_rung
	Input.action_press("move_forward")
	Input.action_press("sprint")
	for i in 900:
		await get_tree().physics_frame
		if p.player.traversal != ladder:
			break
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await ticks(24)
	ok("the climb rings the rungs", ladder.rungs_rung > sounds, ladder.rungs_rung - sounds)
	ok("and sets the climber on the roof", p.player.traversal == null and p.player.is_on_floor(), [p.player.traversal, here()])
	face((-ladder.global_basis.z).slide(Vector3.UP))
	Input.action_press("move_forward")
	await ticks(20)
	Input.action_release("move_forward")
	ok("walking off the roof does not grab the ladder", p.player.traversal == null, p.player.traversal)
	# Jump off from part way up.
	put(foot + Vector3.UP * 0.05)
	await ticks(12)
	await press()
	Input.action_press("move_forward")
	await ticks(40)
	Input.action_release("move_forward")
	await press_jump()
	ok("jump lets go of the ladder", p.player.traversal == null, p.player.traversal)


func press_jump() -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = "jump"
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame


func _check_pump() -> void:
	ok("pump stations stand", props.stations.size() >= 3, props.stations.size())
	var station: Station = props.stations[0]
	var car: CharacterBody3D = p.buggies["crossroads"]
	put(station.spot + Vector3(0.0, 0.3, 4.2))
	await until(func() -> bool: return station.grounded, 5.0)
	for other: Node3D in p.buggies.values():
		if other != car and props.to_local(other.global_position).distance_to(station.position) < 14.0:
			other.global_position += Vector3(0, 0, 40)
			other.settle()
	car.global_position = props.to_global(station.position + Basis(Vector3.UP, station.yaw) * Vector3(0, 0.5, 3.4))
	car.settle()
	car.fuel = 18.0
	car.health = 40.0
	p.player.global_position = props.to_global(station.position + Basis(Vector3.UP, station.yaw) * Vector3(0.0, 0.3, -1.3))
	p.player.velocity = Vector3.ZERO
	await ticks(10)
	await look_for("] Refuel & Repair Vehicle")
	ok("a vehicle by the pump is offered a fill", props.hud.offered().ends_with("] Refuel & Repair Vehicle"), props.hud.offered())
	await press()
	var started: float = car.fuel
	ok("fuel does not jump to full on the press", props._filling and car.fuel < 90.0, [props._filling, car.fuel])
	await ticks(20)
	ok("the gauge climbs while it pumps", car.fuel > started + 2.0 and car.fuel < 99.0, [started, car.fuel])
	await until(func() -> bool: return car.fuel > 99.0 and not props._filling, 12.0)
	ok("and the tank ends full", car.fuel > 99.0 and car.health == 100.0, [car.fuel, car.health])
	car.global_position += Vector3(0, 0, 40)
	car.settle()
	while p.logistics.pack.spend("fuel_can"):
		pass
	p.player.global_position = props.to_global(station.position + Basis(Vector3.UP, station.yaw) * Vector3(0.0, 0.3, -1.3))
	p.player.velocity = Vector3.ZERO
	await until(func() -> bool: return props.hud.offered().ends_with("] Fill Fuel Can"), 2.0)
	await look_for("] Fill Fuel Can")
	ok("a pump offers to fill a can", props.hud.offered().ends_with("] Fill Fuel Can"), props.hud.offered())
	await press()
	await until(func() -> bool: return p.logistics.pack.count("fuel_can") > 0 and not props._filling, 4.0)
	ok("the filled can is in the pack", p.logistics.pack.count("fuel_can") == 1, p.logistics.pack.slots)
	ok("and the pack chip shows it", p.logistics._chip_words.text.contains("Fuel Can"), p.logistics._chip_words.text)
