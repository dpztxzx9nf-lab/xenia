extends "res://tools/qa_open_world.gd"
## Passenger fire, seat swaps, helicopter fast-rope and cargo drops:
## godot --headless --path godot res://tools/qa_vehicle_passenger_rappel.tscn -- --no-signin

const Buggy := preload("res://scripts/vehicles/drivable_buggy.gd")
const Helicopter := preload("res://scripts/aircraft/helicopter.gd")
const Weapons := preload("res://scripts/weapons.gd")

const HURRY := 4

var car: Buggy
var craft: Helicopter


func _ready() -> void:
	Engine.max_fps = 0
	seed(11)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	clear_all()
	await ticks(20)
	Engine.physics_ticks_per_second = 60 * HURRY
	Engine.time_scale = HURRY
	Engine.max_physics_steps_per_frame = 8 * HURRY
	car = p.buggies["crossroads"]
	craft = p.aircraft.helicopters["airfield"]
	await _check_buggy_passenger()
	await _check_heli_passenger()
	await _check_fast_rope()
	await _check_cargo_drop()
	print("%s  qa_vehicle_passenger_rappel fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func tap(code: Key) -> void:
	var down := InputEventKey.new()
	down.physical_keycode = code
	down.keycode = code
	down.pressed = true
	Input.parse_input_event(down)
	Input.flush_buffered_events()
	await ticks(2)
	var up := InputEventKey.new()
	up.physical_keycode = code
	up.keycode = code
	up.pressed = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	await ticks(2)


func _check_buggy_passenger() -> void:
	p.player.equip_weapon("m4")
	await ticks(3)
	var held: String = p.player.weapon
	ok("the player starts armed", held == "m4", held)
	p.player.global_position = car.global_position + car.global_transform.basis.x * 1.7 + Vector3.UP * 0.2
	p.player.velocity = Vector3.ZERO
	await ticks(6)
	ok("the passenger seat takes the rider", car.enter_seat(p.player, 1))
	ok("seat 2 is the local seat", car.local_seat() == 1)
	ok("the passenger keeps the gun", p.player.weapon == held and not p.player.match_controls_locked, p.player.weapon)
	ok("the passenger ride is marked for shot skips", p.player.ride_vehicle == car)
	ok("the passenger can still tick combat", p.player.is_physics_processing())
	await tap(KEY_1)
	ok("1 swaps to the wheel", car.local_seat() == 0 and p.player.weapon == "" and p.player.match_controls_locked)
	await tap(KEY_2)
	ok("2 swaps back to the passenger seat", car.local_seat() == 1 and p.player.weapon == held and not p.player.match_controls_locked)
	car.velocity = Vector3.ZERO
	car.speed = 0.0
	await tap(KEY_C)
	ok("C swaps seats when the buggy is slow", car.local_seat() == 0)
	await tap(KEY_2)
	ok("back in the passenger seat for the shot", car.local_seat() == 1)
	await _fire_from_seat(car, "buggy")
	ok("the passenger can leave the buggy", car.exit_vehicle(p.player))
	await ticks(3)
	ok("leaving gives walking back", p.player.weapon == held and p.player.ride_vehicle == null and not p.player.match_controls_locked)


func _check_heli_passenger() -> void:
	p.player.equip_weapon("m4")
	await ticks(2)
	var held: String = p.player.weapon
	ok("the helicopter has a cabin kit", craft.cabin != null and craft.rope != null and craft.cargo != null)
	put(p.zone.to_local(craft.global_transform * Vector3(2.1, 0.3, -0.6)))
	await ticks(12)
	ok("E-range boarding still takes the pilot seat from the right", craft.board(p.player) and craft.pilot == p.player)
	ok("the pilot stays locked", p.player.match_controls_locked and p.player.weapon == "")
	ok("2 moves the solo pilot into a passenger seat", craft.cabin.swap_seat(p.player, 1) and craft.seat_of(p.player) == 1)
	ok("the helicopter passenger keeps the gun", p.player.weapon == held and not p.player.match_controls_locked, p.player.weapon)
	ok("the helicopter passenger ride is marked", p.player.ride_vehicle == craft)
	await _fire_from_seat(craft, "helicopter")
	ok("1 returns the passenger to the pilot seat", craft.cabin.swap_seat(p.player, 0) and craft.pilot == p.player)
	ok("out of the pilot seat they stand with their gun", craft.leave() and not p.player.match_controls_locked and p.player.collision_layer != 0 and p.player.weapon == held, [p.player.collision_layer, p.player.weapon])
	craft.board(p.player)
	craft.cabin.swap_seat(p.player, 1)
	ok("out of a passenger seat too", craft.cabin.leave_seat(p.player) and not p.player.match_controls_locked and p.player.collision_layer != 0 and p.player.weapon == held, [p.player.collision_layer, p.player.weapon])
	craft.board(p.player)
	ok("the cabin can put them back in a passenger seat", craft.cabin.swap_seat(p.player, 1) and craft.seat_of(p.player) == 1)


func _check_fast_rope() -> void:
	ok("a passenger is aboard for the hover", craft.seat_of(p.player) == 1)
	ok("1 takes the cyclic so the machine can climb", craft.cabin.swap_seat(p.player, 0) and craft.pilot == p.player)
	if not craft.engine_on:
		craft.engine_on = craft.fuel > 0.0
	craft.autopilot = [1.0, 0.0, 0.0, 0.0]
	var climbed := 0
	while craft.altitude < 12.0 and climbed < 900:
		await get_tree().physics_frame
		climbed += 1
	craft.autopilot = [0.0, 0.0, 0.0, 0.0]
	await ticks(90)
	ok("the helicopter is hovering in the rope band", craft.altitude >= 5.0 and craft.altitude <= 35.0 and not craft.grounded, craft.altitude)
	ok("2 puts the rider back in a passenger seat", craft.cabin.swap_seat(p.player, 1))
	ok("the hover is slow enough to drop the rope", craft.rope.can_deploy(), [craft.altitude, craft.velocity])
	ok("the fast-rope deploys", craft.rope.deploy() and craft.rope.deployed and craft.rope._rope.visible)
	var health_before: float = p.player.health
	var held: String = p.player.weapon
	ok("the passenger can grab the rope", craft.rope.rappel(p.player) and craft.rope.riding(p.player))
	await ticks(4)
	var told: Dictionary = p.player.net_state()
	ok("they hold it with both hands, in the games of friends too", p.player.weapon == "" and told.get("mt") == "fastrope" and told["fl"] == true and told["w"] == "", [p.player.weapon, told.get("mt")])
	ok("and see it from behind themselves", p.player.camera_rig.camera.current)
	var slid := 0
	while craft.rope.riding(p.player) and slid < 900:
		await get_tree().physics_frame
		slid += 1
	ok("the rappel reaches the ground", not craft.rope.riding(p.player) and craft.seat_of(p.player) < 0, [slid, p.player.global_position])
	ok("touchdown costs no health", is_equal_approx(p.player.health, health_before), [health_before, p.player.health])
	ok("with their gun in hand again", p.player.weapon == held and p.player.net_state().get("mt") != "fastrope", p.player.weapon)
	ok("the rider is walking again", p.player.is_physics_processing() and not p.player.match_controls_locked)
	var gap: float = p.player.global_position.y - float(craft.height_of.call(p.player.global_position))
	ok("the rider is standing on the ground", gap < 1.2, gap)


func _check_cargo_drop() -> void:
	put(p.zone.to_local(craft.global_transform * Vector3(2.1, 0.3, -0.6)))
	await ticks(10)
	if craft.seat_of(p.player) < 0:
		ok("the pilot boards again for the drop", craft.enter_seat(p.player, 0) or craft.board(p.player))
	if craft.pilot != p.player:
		craft.cabin.swap_seat(p.player, 0)
	ok("someone is flying for the cargo drop", craft.pilot == p.player or craft.anyone_aboard())
	if craft.grounded or craft.altitude < 8.0:
		craft.autopilot = [1.0, 0.0, 0.0, 0.0]
		var climbed := 0
		while craft.altitude < 12.0 and climbed < 900:
			await get_tree().physics_frame
			climbed += 1
		craft.autopilot = [0.0, 0.0, 0.0, 0.0]
		await ticks(60)
	ok("nothing falls out of an empty cargo bay", craft.cargo.drop() == null)
	craft.trunk.add("medkit", 1)
	craft.trunk.add("armor", 1)
	ok("the trunk holds supplies", craft.trunk.count("medkit") >= 1)
	var crate: Node3D = craft.cargo.drop()
	ok("the cargo crate leaves the belly", crate != null and is_instance_valid(crate))
	ok("the trunk is empty after the drop", craft.trunk.used() == 0, craft.trunk.used())
	var waited := 0
	while crate != null and is_instance_valid(crate) and not crate.landed and waited < 1200:
		await get_tree().physics_frame
		waited += 1
	ok("the parachute crate lands", crate != null and crate.landed, waited)
	ok("a glowing flare marks the landing", crate != null and crate.flare_lit)
	if craft.pilot == p.player and craft.can_leave():
		craft.leave()
	elif craft.seat_of(p.player) >= 0 and craft.can_leave():
		craft.leave()


func _fire_from_seat(vehicle: Node3D, label: String) -> void:
	var gun: Dictionary = Weapons.spec("m4")
	ok("%s passenger still holds a gun" % label, p.player.weapon == "m4", p.player.weapon)
	var health_before: float = vehicle.health if vehicle.get("health") != null else 100.0
	var shots_before: int = p.player.shots_fired
	WorldStimuli.reset()
	var cam := p.get_viewport().get_camera_3d()
	ok("%s passenger has a camera" % label, cam != null)
	if cam:
		# Look out the right-hand / left-hand window, away from the cabin.
		var side := vehicle.global_transform.basis.x
		cam.look_at(cam.global_position + side * 8.0 + Vector3.UP * 0.1, Vector3.UP)
	await ticks(2)
	var aim: Dictionary = p.player._aim()
	ok("%s passenger can aim" % label, not aim.is_empty())
	if not aim.is_empty():
		var from: Vector3 = aim["from"]
		var dir: Vector3 = aim["dir"]
		var hit: Dictionary = p.player._world_hit(from, dir, float(gun["range"]))
		var struck: Variant = hit.get("collider")
		ok("%s passenger shot does not strike their own vehicle" % label, struck != vehicle, struck)
	p.player._shoot(gun)
	await ticks(2)
	ok("%s passenger fired a round" % label, p.player.shots_fired == shots_before + 1, p.player.shots_fired)
	var heard := WorldStimuli.strongest(p.player.global_position)
	ok("%s passenger gunfire is a WorldStimuli noise" % label, heard != null and heard.kind == WorldStimuli.Kind.GUNSHOT, heard)
	var health_after: float = vehicle.health if vehicle.get("health") != null else 100.0
	ok("%s took no damage from its own passenger" % label, is_equal_approx(health_after, health_before), [health_before, health_after])
	Input.action_press("weapon_aim")
	await ticks(2)
	ok("%s passenger can ADS" % label, p.player.is_aiming())
	Input.action_release("weapon_aim")
	await ticks(1)
