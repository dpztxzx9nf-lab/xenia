extends Node3D
## Winch towing, ram bars and roof floodlights, on a closed yard.
## godot --headless --path godot res://tools/qa_vehicle_gear.tscn -- --no-signin

const Gear := preload("res://scripts/vehicle_gear/vehicle_gear_manager.gd")
const Winch := preload("res://scripts/vehicle_gear/winch_cable.gd")
const Parts := preload("res://scripts/vehicle_gear/car_parts.gd")
const Look := preload("res://scripts/vehicle_gear/car_part_meshes.gd")
const Flood := preload("res://scripts/vehicle_gear/roof_floodlight_bar.gd")
const MeshKit := preload("res://scripts/vehicle_gear/vehicle_gear_mesh.gd")
const Buggy := preload("res://scripts/vehicles/drivable_buggy.gd")
const Fence := preload("res://scripts/world_gen/no_fake_props/wood_fence.gd")

var fails := 0
var gear: Gear
var tug: Buggy
var tow: Buggy
var crate: RigidBody3D
var anchor: StaticBody3D
var fence: Fence
var remotes := {}


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["PASS" if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _ready() -> void:
	Engine.max_fps = 0
	WorldStimuli.reset()
	_build_stage()
	await ticks(12)
	await _check_winch()
	await _check_tow_online()
	await _check_ride_along()
	await _check_ram()
	await _check_flood()
	print("%s  qa_vehicle_gear fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(0 if fails == 0 else 1)


func _build_stage() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Yard"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	ground.add_child(shape)
	add_child(ground)
	tug = _vehicle(Vector3(0, 0.4, 0), "pickup_truck")
	tow = _vehicle(Vector3(0, 0.4, 9.5), "dune_buggy")
	crate = MeshKit.salvage_crate()
	crate.position = Vector3(6.5, 0.2, 4.0)
	add_child(crate)
	anchor = MeshKit.winch_anchor()
	anchor.position = Vector3(-7.0, 0.0, 3.0)
	add_child(anchor)
	fence = Fence.new()
	add_child(fence)
	fence.setup(&"yard", &"picket", Color("C4A46A"), Vector3(-2.2, 0, -6.5), Vector3(2.2, 0, -6.5), true)
	fence.ground(Vector3(-2.2, 0, -6.5), Vector3(2.2, 0, -6.5))
	gear = Gear.new()
	gear.listen_keys = false
	gear.setup(self, null, null)
	add_child(gear)


func _vehicle(at: Vector3, kind: String) -> Buggy:
	var craft := Buggy.new()
	craft.flat_ground = true
	craft.set_class(kind)
	add_child(craft)
	craft.global_position = at
	craft.settle()
	return craft


## A car that a friend drives: what it runs into is heard here too.
func _check_ride_along() -> void:
	var car := _vehicle(Vector3(-30, 0.4, 30), "pickup_truck")
	var body := Node3D.new()
	add_child(body)
	body.global_position = Vector3(-30, 0, 8)
	car.hunt = func() -> Array: return [body]
	var met: Array = []
	var struck: Array = []
	car.brushed.connect(func(_who: Node3D, pace: float) -> void: met.append([pace, car.global_position.z]))
	car.bumped.connect(func(_who: Node3D, pace: float) -> void: struck.append(pace))
	var frames := [0]
	car.sync.clock = func() -> float: return frames[0] / 60.0
	car.sync.local_id = 1
	car.sync.post = func(_to: int, _data: Dictionary) -> void: pass
	car.sync.go_online("qa", func(_id: int) -> Node3D: return null)
	var at := 30.0
	var pace := 0.0
	var crashes: Array[float] = []
	# Up to speed, hard on the brakes, up to speed again, and into a wall.
	for frame in 660:
		var time := frame / 60.0
		if time < 2.0:
			pace = minf(pace + 9.0 / 60.0, 16.0)
		elif time < 4.0:
			pace = maxf(pace - 11.0 / 60.0, 0.0)
		elif time < 8.0:
			pace = minf(pace + 9.0 / 60.0, 14.0)
		else:
			pace = 0.0
		at -= pace / 60.0
		if frame % 4 == 0:
			var state: Dictionary = car.get_network_state()
			state.merge({"p": [-30.0, 0.0, at], "q": [0, 0, 0, 1], "l": [0, 0, -pace], "o": [7, 0], "e": 2}, true)
			car.sync.receive(0, {"t": "vehicle", "id": "qa", "claim": 0, "n": frame + 1, "at": roundi(time * 1000.0), "state": state})
		frames[0] += 1
		await get_tree().physics_frame
		if car._crash_left > 1.15 and (crashes.is_empty() or time - crashes[-1] > 0.5):
			crashes.append(time)
	ok("a friend's car that runs into an infected is heard once", met.size() == 1 and struck.is_empty(), met)
	ok("about when it gets there", not met.is_empty() and absf(met[0][1] - 8.0) < 7.0, met)
	ok("and so is a wall, but not the brakes", crashes.size() == 1 and crashes[0] > 7.9 and crashes[0] < 8.5, crashes)
	car.queue_free()
	body.queue_free()
	await ticks(3)


## A parked vehicle that the server keeps, pulled from here, and one driven here that a friend pulls.
func _check_tow_online() -> void:
	var said: Array[Dictionary] = []
	var far := _vehicle(Vector3(20, 0.4, 0), "pickup_truck")
	var car := _vehicle(Vector3(20, 0.4, 9.5), "dune_buggy")
	await ticks(30)
	car.sync.local_id = 1
	car.sync.post = func(_to: int, data: Dictionary) -> void: said.append(data.duplicate(true))
	car.sync.go_online("qa", func(_id: int) -> Node3D: return null)
	var tell := func(count: int, driver: int, bits := 0, words := {}) -> void:
		var state: Dictionary = car.get_network_state()
		state["o"] = [driver, 0]
		state["b"] = bits
		state["k"] = 9 if bits else 0
		car.sync.receive(0, {"t": "vehicle", "id": "qa", "claim": 0, "n": count, "at": Time.get_ticks_msec(), "state": state, "fix": true}.merged(words))
	tell.call(1, 0)
	await ticks(10)
	ok("parked online, it follows the server", car.following)
	var start := car.global_position
	var cable := gear.attach_winch(far, car, false)
	# The nose looks the other way, so the cable runs past the truck. Only the pull matters here.
	far.global_position += Vector3(0, 0, -2.5)
	far.settle()
	await ticks(60)
	ok("the winch moves it all the same", car.global_position.distance_to(start) > 0.5, car.global_position.distance_to(start))
	var tows := said.filter(func(one: Dictionary) -> bool: return one["t"] == "vehicle_tow")
	ok("and the server hears where it goes, 15 times a second", tows.size() > 8 and tows.size() < 24 and not tows[0]["sure"], tows.size())
	gear.detach_winch(far)
	await ticks(330)
	var last: Dictionary = said[-1]
	var rest := car.global_position
	ok("at rest it says so for sure", last["sure"] and not car.sync.is_hauling() and car.following and Vector3(last["p"][0], last["p"][1], last["p"][2]).distance_to(rest) < 0.05, last)
	await ticks(60)
	ok("and it stays there", car.global_position.distance_to(rest) < 0.05 and rest.distance_to(start) > 0.5, car.global_position.distance_to(rest))
	said.clear()
	tell.call(2, 0, 2)
	cable = gear.attach_winch(far, car, false)
	far.global_position += Vector3(0, 0, -2.0)
	await ticks(20)
	ok("one that somebody else has locked stays", said.is_empty() and car.global_position.distance_to(rest) < 0.05, said.size())
	gear.detach_winch(far)
	tell.call(3, 0)
	cable = gear.attach_winch(far, car, false)
	far.global_position += Vector3(0, 0, -2.0)
	await ticks(20)
	ok("open again, it comes along", car.sync.is_hauling())
	# Somebody else was first, and their last state is known here already.
	var theirs: Dictionary = car.get_network_state()
	theirs["p"] = [23.0, 0.0, 6.0]
	theirs["l"] = [0, 0, 0]
	for words: Dictionary in [{}, {"halt": true}]:
		car.sync.receive(0, {"t": "vehicle", "id": "qa", "claim": 0, "n": 4, "at": Time.get_ticks_msec(), "state": theirs, "fix": true}.merged(words))
		ok("a refused tow ends" if words else "a state alone does not end it", car.sync.is_hauling() == words.is_empty())
	said.clear()
	await ticks(40)
	ok("it goes to where they have it, and is left alone", said.is_empty() and car.following and car.global_position.distance_to(Vector3(23, 0, 6)) < 0.1, [said.size(), car.global_position])
	car.sync._haul_shut = 0.0
	await ticks(3)
	ok("later it may be tried again", car.sync.is_hauling())
	tell.call(5, 7)
	said.clear()
	await ticks(20)
	ok("until somebody takes its wheel", not car.sync.is_hauling() and car.following and said.is_empty(), said.size())
	gear.detach_winch(far)
	# Two cables out: the others are told of the one that this player is at.
	var me := CharacterBody3D.new()
	add_child(me)
	gear.player = me
	for put: Array in [[tug, Vector3(0, 0.4, 0)], [tow, Vector3(0, 0.4, 9.5)], [far, Vector3(20, 0.4, 0)]]:
		put[0].global_transform = Transform3D(Basis.IDENTITY, put[1])
		put[0].settle()
	gear.attach_winch(tug, tow, false)
	gear.attach_winch(far, car, false)
	for craft: Node3D in [tug, far]:
		me.global_position = craft.global_position
		var ends: Array = gear.told()
		ok("told of the cable that one is at", ends.size() == 7 and Vector3(ends[0], ends[1], ends[2]).distance_to(gear.cable_of(craft).point_a()) < 0.02, ends)
	gear.detach_winch(tug)
	gear.detach_winch(far)
	await ticks(3)
	# The other way round: this player at the wheel, and the truck is a friend's.
	var friend := Friend.new()
	add_child(friend)
	friend.add_child(friend.cable)
	remotes = {5: friend}
	tow.enter_seat(me, 0)
	await ticks(60)
	var from := tow.global_position
	var hook := tow.global_transform * gear.hook_local(tow)
	friend.told = [hook + Vector3(0, 0, 9), hook, 6.0]
	for i in 60:
		friend.told[1] = tow.global_transform * gear.hook_local(tow)
		await ticks(1)
	ok("a friend's winch pulls the one that is driven here", tow.global_position.z - from.z > 0.4, tow.global_position - from)
	from = tow.global_position
	friend.told = [from + Vector3(6, 0.5, 9), from + Vector3(6, 0.5, 0), 2.0]
	tow.velocity = Vector3.ZERO
	await ticks(3)
	from = tow.global_position
	await ticks(20)
	ok("a cable on something else does not", tow.global_position.distance_to(from) < 0.2, tow.global_position.distance_to(from))
	remotes = {}
	tow.exit_vehicle(me)
	gear.player = null
	me.queue_free()
	friend.queue_free()
	far.queue_free()
	car.queue_free()
	await ticks(5)


class Friend extends Node3D:
	var told: Array = []
	var cable := preload("res://scripts/vehicle_gear/winch_cable.gd").new()

	func winch_told() -> Array:
		return told

	func winch_shown() -> Node3D:
		return cable


func _check_winch() -> void:
	var cable := gear.attach_winch(tug, tow, false)
	ok("winch attaches between two vehicles", cable != null and cable.attached, cable.length() if cable else -1)
	ok("winch cable mesh is visible", cable != null and cable.get_node_or_null(^"WinchCableMesh") != null and cable.get_node(^"WinchCableMesh").visible)
	var start := tow.global_position
	tug.global_position += Vector3(0, 0, -3.2)
	tug.settle()
	await ticks(2)
	for i in 36:
		tug.velocity = Vector3(0, 0, -4.5)
		cable.tick(1.0 / 60.0)
		await get_tree().physics_frame
	var moved := start.distance_to(tow.global_position)
	ok("winch pull tows the target smoothly", moved > 0.35, moved)
	ok("towed vehicle stays upright and finite", tow.global_position.is_finite() and tow.global_position.y > -0.4 and tow.global_position.y < 3.0, tow.global_position)
	ok("winch stays attached while towing", cable.attached and not cable.snapped, cable.tension)
	cable.detach()
	ok("winch detaches cleanly from the vehicle", not cable.attached)
	await ticks(2)
	var crate_cable := gear.attach_winch(tug, crate, false)
	ok("winch attaches to a salvage crate", crate_cable != null and crate_cable.attached)
	var crate_start := crate.global_position
	tug.global_position += Vector3(-2.4, 0, 0)
	tug.settle()
	for i in 28:
		crate_cable.tick(1.0 / 60.0)
		await get_tree().physics_frame
	ok("winch pull moves the salvage crate", crate_start.distance_to(crate.global_position) > 0.2, crate_start.distance_to(crate.global_position))
	crate_cable.detach()
	ok("crate winch detaches cleanly", not crate_cable.attached)
	var post := gear.attach_winch(tug, anchor, true)
	ok("winch attaches to a roadside anchor", post != null and post.attached)
	var ends: Array = gear.told()
	ok("the others are told of both its ends", ends.size() == 7 and absf(ends[6] - post.rest_length) < 0.01 and Vector3(ends[3], ends[4], ends[5]).distance_to(post.point_b()) < 0.02, ends)
	var rest := post.rest_length
	post.reel(0.4)
	ok("reel shortens the cable", post.rest_length < rest, [rest, post.rest_length])
	post.detach()
	ok("anchor winch detaches cleanly", not post.attached)
	var far := gear.attach_winch(tug, tow, false)
	if far:
		tow.global_position = tug.global_position + Vector3(0, 0, 40)
		far.tick(1.0 / 60.0)
		ok("over-tension snaps the cable", not far.attached and far.snapped)
	else:
		ok("over-tension snaps the cable", false, "no cable")


func _check_ram() -> void:
	ok("nothing is on the front to begin with", not gear.ram.fitted(tug))
	var before := gear.ram.ram_power_of(tug)
	tug.wear(Parts.build_of(["ram_plow"]))
	ok("a plow goes on", gear.ram.fitted(tug) and Look.on(tug, "ram_plow"))
	ok("and hits harder", gear.ram.ram_power_of(tug) > before * 1.4, [before, gear.ram.ram_power_of(tug)])
	tug.health = 100.0
	tug.velocity = Vector3(0, 0, 12)
	tug.apply_vehicle_damage(20.0)
	var raw := tug.health
	tug.health = 100.0
	tug.velocity = Vector3(0, 0, -12)
	tug.apply_vehicle_damage(20.0)
	ok("it takes the blow in front", tug.health > raw + 8.0, [raw, tug.health])
	var fence_health := fence.health
	tug.global_position = Vector3(0, 0.4, -4.6)
	tug.velocity = Vector3(0, 0, -10)
	tug.rotation.y = 0.0
	gear.ram._ram_breakables(tug)
	ok("and splinters a wooden fence", fence.broken or fence.health < fence_health, [fence.health, fence.broken])


func _check_flood() -> void:
	var flood := gear.flood_of(tug)
	ok("roof floodlight bar is fitted", flood != null and flood.get_node_or_null(^"RoofFloodlightBar") != null)
	ok("floodlights start off", flood.mode == Flood.Mode.OFF and flood.glow_radius() == 0.0 and not flood.spots_on())
	gear.cycle_lights(tug)
	ok("L cycles to low headlights", flood.mode == Flood.Mode.LOW and tug.lights_on and not flood.spots_on(), flood.mode)
	ok("low mode emits a modest WorldStimuli glow", flood.glow_radius() == Flood.LOW_GLOW, flood.glow_radius())
	ok("low lenses glow over AgX threshold", flood.lens_energy() > 1.2, flood.lens_energy())
	gear.cycle_lights(tug)
	await ticks(2)
	flood.tick()
	ok("L cycles to full roof floodlights", flood.mode == Flood.Mode.FLOOD and flood.spots_on(), flood.mode)
	ok("flood lenses glow over AgX threshold", flood.lens_energy() > 1.2, flood.lens_energy())
	ok("flood mode punches a farther WorldStimuli radius", flood.glow_radius() == Flood.FLOOD_GLOW and flood.glow_radius() > Flood.LOW_GLOW, flood.glow_radius())
	ok("WorldStimuli hears the flood glow", WorldStimuli.strongest(tug.global_position + Vector3(6, 0, 0)) != null)
	ok("flood beams report to WorldStimuli", WorldStimuli.has_beam(flood.get_instance_id()))
	var spots := 0
	for child in flood.get_children():
		if child is SpotLight3D and child.visible:
			spots += 1
	ok("dual SpotLight3D beams are lit", spots >= 2, spots)
	gear.cycle_lights(tug)
	flood.tick()
	ok("L cycles back to off", flood.mode == Flood.Mode.OFF and not tug.lights_on and flood.glow_radius() == 0.0 and not flood.spots_on())
	ok("off mode drops the WorldStimuli beam", not WorldStimuli.has_beam(flood.get_instance_id()))
	tug.lights_on = true
	tug.high_beam = true  # As a state from a friend's game sets them.
	flood.tick()
	ok("a friend at the wheel lights the roof here too", flood.spots_on())
	tug.lights_on = false
	tug.high_beam = false
	flood.tick()
	ok("and puts it out", not flood.spots_on() and flood.mode == Flood.Mode.OFF)
